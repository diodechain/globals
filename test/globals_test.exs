defmodule GlobalsTest do
  use ExUnit.Case

  test "subscribe before set" do
    Globals.subscribe(:key)
    Globals.push(:key, "value")

    receive do
      {:update, :key, "value"} -> :ok
    end

    :ok
  end

  describe "get" do
    test "returns stored value" do
      key = {:get_stored, System.unique_integer([:positive])}
      Globals.put(key, "stored")
      assert Globals.get(key) == "stored"
    end

    test "returns default for nonexistent key" do
      key = {:get_nonexistent, System.unique_integer([:positive])}
      assert Globals.get(key) == nil
      assert Globals.get(key, :my_default) == :my_default
    end

    test "returns value over default when key exists" do
      key = {:get_value_over_default, System.unique_integer([:positive])}
      Globals.put(key, "actual")
      assert Globals.get(key, "fallback") == "actual"
    end
  end

  describe "put" do
    test "returns old value on first put (nil for new key)" do
      key = {:put_first, System.unique_integer([:positive])}
      assert Globals.put(key, "first") == nil
      assert Globals.get(key) == "first"
    end

    test "returns old value on subsequent put" do
      key = {:put_subsequent, System.unique_integer([:positive])}
      Globals.put(key, "old")
      assert Globals.put(key, "new") == "old"
      assert Globals.get(key) == "new"
    end
  end

  describe "register" do
    test "stores refresher and update runs it" do
      prev = Globals.update_timeout()
      Globals.set_update_timeout(50)

      key = {:register_refresher, System.unique_integer([:positive])}
      Globals.register(key, fn -> "registered_value" end)
      Globals.update(key)
      Process.sleep(100)
      assert Globals.get(key) == "registered_value"

      Globals.set_update_timeout(prev)
    end

    test "overwrite uses new function on next update" do
      prev = Globals.update_timeout()
      Globals.set_update_timeout(50)

      key = {:register_overwrite_new, System.unique_integer([:positive])}
      Globals.register(key, fn -> "first" end)
      Globals.update(key)
      Process.sleep(100)
      assert Globals.get(key) == "first"

      Globals.register(key, fn -> "second" end)
      Globals.update(key)
      Process.sleep(100)
      assert Globals.get(key) == "second"

      Globals.set_update_timeout(prev)
    end

    test "with await opts runs initial update and awaits" do
      prev = Globals.update_timeout()
      Globals.set_update_timeout(50)

      key = {:register_await, System.unique_integer([:positive])}
      result = Globals.register(key, fn -> "awaited" end, await: true)
      assert result == "awaited"
      assert Globals.get(key) == "awaited"

      Globals.set_update_timeout(prev)
    end
  end

  describe "get_g" do
    test "returns value and generation for existing key" do
      key = {:get_g_existing, System.unique_integer([:positive])}
      Globals.put(key, "val")
      {value, gen} = Globals.get_g(key)
      assert value == "val"
      assert is_integer(gen)
    end

    test "returns {nil, generation} for nonexistent key" do
      key = {:get_g_missing, System.unique_integer([:positive])}
      {value, gen} = Globals.get_g(key)
      assert value == nil
      assert is_integer(gen)
    end

    test "returns {default, generation} for nonexistent key with default" do
      key = {:get_g_default, System.unique_integer([:positive])}
      {value, gen} = Globals.get_g(key, :default_val)
      assert value == :default_val
      assert is_integer(gen)
    end

    test "generation increments after put" do
      key = {:get_g_gen_incr, System.unique_integer([:positive])}
      {_, gen_before} = Globals.get_g(key)
      Globals.put(key, "x")
      {_, gen_after} = Globals.get_g(key)
      assert gen_after >= gen_before
    end
  end

  test "Basic" do
    Globals.put(:a, 1)
    assert Globals.get(:a) == 1
  end

  test "get with default" do
    Globals.put(:key_default, "value")
    assert Globals.get(:key_default, "default") == "value"
    assert Globals.get(:nonexistent_key, "default") == "default"
    assert Globals.get(:nonexistent_key) == nil
  end

  test "get_lazy" do
    Globals.put(:lazy_key, "existing")
    assert Globals.get_lazy(:lazy_key, fn -> "computed" end) == "existing"
    assert Globals.get_lazy(:lazy_nonexistent, fn -> "computed" end) == "computed"
  end

  test "set returns new value" do
    assert Globals.set(:set_key, "first") == "first"
    assert Globals.set(:set_key, "second") == "second"
    assert Globals.get(:set_key) == "second"
  end

  test "pop returns value and removes key" do
    Globals.put(:pop_key, "to_pop")
    assert Globals.pop(:pop_key) == "to_pop"
    assert Globals.get(:pop_key) == nil
    assert Globals.pop(:pop_nonexistent, "default") == "default"
  end

  test "put_new" do
    assert Globals.put_new(:putnew_key, "first") == true
    assert Globals.put_new(:putnew_key, "second") == false
    assert Globals.get(:putnew_key) == "first"
  end

  test "subscribe and push" do
    Globals.subscribe(:sub_key)
    Globals.push(:sub_key, "pushed")
    assert_receive {:update, :sub_key, "pushed"}, 1000
    assert Globals.get(:sub_key) == nil
  end

  test "subscribed?" do
    Globals.subscribe(:sub_check)
    assert Globals.subscribed?(:sub_check) == true
    assert Globals.subscribed?(:not_subscribed) == false
  end

  test "cache" do
    called = :counters.new(1, [])

    fun = fn ->
      :counters.add(called, 1, 1)
      "cached_value"
    end

    assert Globals.cache(:cache_key2, fun) == "cached_value"
    assert Globals.cache(:cache_key2, fun) == "cached_value"
    assert :counters.get(called, 1) == 1
  end

  test "update with fun" do
    prev = Globals.update_timeout()
    Globals.set_update_timeout(50)

    key = {:update_test, System.unique_integer([:positive])}
    Globals.put(key, "old")
    Globals.update(key, fn _ -> "updated" end)
    Process.sleep(100)
    assert Globals.get(key) == "updated"

    Globals.set_update_timeout(prev)
  end

  test "update_timeout" do
    assert is_integer(Globals.update_timeout())
    prev = Globals.update_timeout()
    Globals.set_update_timeout(2000)
    assert Globals.update_timeout() == 2000
    Globals.set_update_timeout(prev)
  end

  test "locked executes function with lock" do
    result = Globals.locked(:test_lock, fn -> "locked_value" end)
    assert result == "locked_value"
  end

  test "locked serializes concurrent callers sharing the same lockname" do
    lockname = {:locked_mutex_test, System.unique_integer([:positive])}
    parent = self()

    holder =
      spawn_link(fn ->
        Globals.locked(lockname, fn ->
          send(parent, {:holder_acquired, self()})

          receive do
            :holder_release -> :ok
          end
        end)
      end)

    assert_receive {:holder_acquired, ^holder}, 1_000

    contender =
      spawn_link(fn ->
        Globals.locked(lockname, fn ->
          send(parent, {:contender_acquired, self()})
        end)
      end)

    refute_receive {:contender_acquired, ^contender}, 200

    send(holder, :holder_release)

    assert_receive {:contender_acquired, ^contender}, 1_000
  end

  test "locked allows max_locks concurrent owners for the same lockname" do
    lockname = {:locked_max_locks_test, System.unique_integer([:positive])}
    parent = self()

    holder1 = spawn_max_lock_holder(lockname, parent, :holder1_acquired)
    holder2 = spawn_max_lock_holder(lockname, parent, :holder2_acquired)

    assert_receive :holder1_acquired, 1_000
    assert_receive :holder2_acquired, 1_000
    assert lock_owner_count(lockname) == 2

    holder3 = spawn_max_lock_holder(lockname, parent, :holder3_acquired)

    refute_receive :holder3_acquired, 200

    send(holder1, :release)
    assert_receive :holder3_acquired, 1_000
    assert lock_owner_count(lockname) == 2

    send(holder2, :release)
    send(holder3, :release)
    assert wait_lock_queue_eq!(lockname, 0) == :ok
    assert_lock_maps_empty()
  end

  test "locked recursive calls from the same process do not increase owner count" do
    lockname = {:locked_recursive_test, System.unique_integer([:positive])}
    parent = self()

    holder =
      spawn_link(fn ->
        Globals.locked(lockname, fn ->
          send(parent, :outer_acquired)
          assert lock_owner_count(lockname) == 1

          Globals.locked(lockname, fn ->
            send(parent, :inner_acquired)
            assert lock_owner_count(lockname) == 1
          end)

          assert lock_owner_count(lockname) == 1

          receive do
            :release -> :ok
          end
        end)
      end)

    assert_receive :outer_acquired, 1_000
    assert_receive :inner_acquired, 1_000

    contender =
      spawn_link(fn ->
        Globals.locked(lockname, fn ->
          send(parent, :contender_acquired)
        end)
      end)

    refute_receive :contender_acquired, 200

    send(holder, :release)
    assert_receive :contender_acquired, 1_000
    _ = contender
    assert wait_lock_queue_eq!(lockname, 0) == :ok
    assert_lock_maps_empty()
  end

  test "locked does not serialize callers using different locknames" do
    parent = self()
    suffix = System.unique_integer([:positive])
    lock_a = {:locked_independent_a, suffix}
    lock_b = {:locked_independent_b, suffix}

    holder =
      spawn_link(fn ->
        Globals.locked(lock_a, fn ->
          send(parent, :a_held)

          receive do
            :a_release -> :ok
          end
        end)
      end)

    assert_receive :a_held, 1_000

    other =
      spawn_link(fn ->
        Globals.locked(lock_b, fn ->
          send(parent, :b_acquired)
        end)
      end)

    assert_receive :b_acquired, 1_000

    send(holder, :a_release)
    _ = other
  end

  test "locked leaves no state in locks or lock_monitors after many create/delete and reuse cycles" do
    for i <- 1..25 do
      k = {:lock_lifecycle, i, System.unique_integer([:positive])}
      assert :ok = Globals.locked(k, fn -> :ok end)
    end

    for _ <- 1..30 do
      k = {:lock_reuse_single, System.unique_integer([:positive])}

      for _ <- 1..5 do
        assert :ok = Globals.locked(k, fn -> :ok end)
      end
    end

    assert_lock_maps_empty()
  end

  test "killing a mid-queue waiter does not block later waiters for the same lock" do
    lockname = {:dead_waiter, System.unique_integer([:positive])}
    parent = self()

    holder =
      spawn_link(fn ->
        Globals.locked(lockname, fn ->
          send(parent, :holder_in)

          receive do
            :release -> :ok
          end
        end)
      end)

    assert_receive :holder_in, 1_000

    w1 =
      spawn(fn ->
        Globals.locked(lockname, fn -> send(parent, :w1_should_never_run) end)
      end)

    _w2 =
      spawn_link(fn ->
        Globals.locked(lockname, fn ->
          send(parent, :w2_in)
        end)
      end)

    # Wait until holder, w1, and w2 are all in the queue (order: head + two waiters)
    assert wait_lock_queue_at_least!(lockname, 3) == :ok
    assert lock_queue_len(lockname) == 3

    Process.exit(w1, :kill)
    # DOWN removes the dead mid-queue waiter; holder + w2 remain
    assert wait_lock_queue_eq!(lockname, 2) == :ok

    send(holder, :release)
    assert_receive :w2_in, 1_000
    refute_receive :w1_should_never_run, 200
    assert_lock_maps_empty()
  end

  describe "locked releases lock across callback failure modes" do
    test "raise propagates and follow-up acquires" do
      lockname = {:locked_fail_raise, System.unique_integer([:positive])}

      assert_raise RuntimeError, ~r/intentional raise/, fn ->
        Globals.locked(lockname, fn -> raise "intentional raise" end)
      end

      assert_follow_up_locked_acquires(lockname)
    end

    test "throw propagates and follow-up acquires" do
      lockname = {:locked_fail_throw, System.unique_integer([:positive])}

      assert catch_throw(Globals.locked(lockname, fn -> throw(:intentional_throw) end)) ==
               :intentional_throw

      assert_follow_up_locked_acquires(lockname)
    end

    test "exit propagates and follow-up acquires" do
      lockname = {:locked_fail_exit, System.unique_integer([:positive])}

      assert catch_exit(Globals.locked(lockname, fn -> exit({:intentional_exit, :test}) end)) ==
               {:intentional_exit, :test}

      assert_follow_up_locked_acquires(lockname)
    end
  end

  test "unsubscribe" do
    Globals.subscribe(:unsub_key)
    assert Globals.subscribed?(:unsub_key) == true
    Globals.unsubscribe(:unsub_key)
    assert Globals.subscribed?(:unsub_key) == false
  end

  test "Await race" do
    key = {:await_race, System.unique_integer([:positive])}
    a = Task.async(fn -> Globals.await(key) end)
    b = Task.async(fn -> Globals.await(key) end)
    c = Task.async(fn -> Globals.await(key) end)
    d = Task.async(fn -> Globals.await(key) end)

    Globals.put(key, 2)
    assert [2, 2, 2, 2] = Task.await_many([a, b, c, d])
  end

  test "Await update race" do
    key = {:await_update_race, System.unique_integer([:positive])}

    Globals.register(key, fn ->
      Process.sleep(1_000)
      3
    end)

    a = Task.async(fn -> Globals.update_await(key) end)
    b = Task.async(fn -> Globals.update_await(key) end)
    c = Task.async(fn -> Globals.update_await(key) end)
    d = Task.async(fn -> Globals.update_await(key) end)

    assert [3, 3, 3, 3] = Task.await_many([a, b, c, d])
  end

  test "Increment" do
    Globals.put(:d, 1)
    assert Globals.incr(:d) == 1
    assert Globals.incr(:d) == 2
    assert Globals.incr(:d) == 3
    assert Globals.incr(:d) == 4
  end

  describe "publish debouncing" do
    test "put with no subscribers does not schedule a Debouncer event" do
      key = {:publish_no_subs, System.unique_integer([:positive])}
      Globals.put(key, String.duplicate("x", 1024))
      _ = :sys.get_state(Globals)

      events = Debouncer.events()

      assert Enum.find(events, fn
               {Globals, :publish, ^key} -> true
               {Globals, :publish, ^key, _} -> true
               _ -> false
             end) == nil
    end

    test "rapid put calls coalesce on key without embedding value in Debouncer key" do
      key = {:publish_coalesce, System.unique_integer([:positive])}
      Globals.subscribe(key)

      large1 = String.duplicate("a", 512)
      large2 = String.duplicate("b", 512)
      large3 = String.duplicate("c", 512)

      Globals.put(key, large1)
      assert_receive {:update, ^key, ^large1}, 1_000

      Globals.put(key, large2)
      Globals.put(key, large3)
      _ = :sys.get_state(Globals)

      matching_keys =
        Enum.filter(Debouncer.events(), fn
          {Globals, :publish, ^key} -> true
          {Globals, :publish, ^key, _} -> true
          _ -> false
        end)

      assert [{Globals, :publish, ^key}] = matching_keys

      assert_receive {:update, ^key, ^large3}, 1_000
      refute_receive {:update, ^key, ^large2}, 200
    end

    test "push delivers distinct events, dedups identical ones, and hashes large payloads" do
      key = {:publish_push, System.unique_integer([:positive])}
      Globals.subscribe(key)

      Globals.push(key, :ev1)
      Globals.push(key, :ev2)
      Globals.push(key, :ev1)

      assert_receive {:update, ^key, :ev1}, 1_000
      assert_receive {:update, ^key, :ev2}, 1_000

      large = %{payload: String.duplicate("z", 1024)}
      Globals.push(key, large)
      assert_receive {:update, ^key, ^large}, 1_000

      expected_hash = :crypto.hash(:sha256, :erlang.term_to_binary(large))

      matching_keys =
        Enum.filter(Debouncer.events(), fn
          {Globals, :push, ^key, _} -> true
          _ -> false
        end)

      assert Enum.any?(matching_keys, fn {Globals, :push, ^key, token} ->
               token == expected_hash
             end)
    end

    test "pop cancels a delayed put notification so subscribers do not receive stale values" do
      key = {:publish_pop_cancel, System.unique_integer([:positive])}
      Globals.subscribe(key)

      Globals.put(key, :first)
      assert_receive {:update, ^key, :first}, 1_000

      Globals.put(key, :stale)
      assert Globals.pop(key) == :stale

      refute_receive {:update, ^key, :stale}, 700
    end

    test "push cancels a delayed put notification so earlier values do not arrive after push" do
      key = {:publish_push_cancel, System.unique_integer([:positive])}
      Globals.subscribe(key)

      Globals.put(key, :first)
      assert_receive {:update, ^key, :first}, 1_000

      Globals.put(key, :stale)
      Globals.push(key, :pushed)

      assert_receive {:update, ^key, :pushed}, 1_000
      refute_receive {:update, ^key, :stale}, 700
    end

    test "pop cast does not cancel a concurrent later put when ETS has a new value" do
      key = {:publish_pop_race, System.unique_integer([:positive])}
      Globals.subscribe(key)

      Globals.put(key, :first)
      assert_receive {:update, ^key, :first}, 1_000

      # Simulate a concurrent put restoring ETS before the {:pop, key} cast is processed
      :ets.insert(Globals, {key, :second})
      GenServer.cast(Globals, {:put, key, :first, :second, nil})
      GenServer.cast(Globals, {:pop, key})

      assert_receive {:update, ^key, :second}, 1_000
    end

    test "superseded put cast does not produce duplicate updates of newer ETS value" do
      key = {:publish_superseded, System.unique_integer([:positive])}
      Globals.subscribe(key)

      # ETS already contains :newer before the :older cast is processed
      :ets.insert(Globals, {key, :newer})
      GenServer.cast(Globals, {:put, key, nil, :older, nil})
      GenServer.cast(Globals, {:put, key, :older, :newer, nil})

      assert_receive {:update, ^key, :newer}, 1_000
      refute_receive {:update, ^key, :newer}, 700
    end
  end

  # If :global.trans leaked the mutex on failure, Task.await/2 would time out.
  defp assert_follow_up_locked_acquires(lockname) do
    assert Task.await(
             Task.async(fn -> Globals.locked(lockname, fn -> :after_failure end) end),
             2_000
           ) == :after_failure
  end

  defp assert_lock_maps_empty do
    %Globals{locks: locks, lock_monitors: mons} = :sys.get_state(Globals)
    assert locks == %{}
    assert mons == %{}
  end

  defp lock_queue_len(lockname) do
    %Globals{locks: locks} = :sys.get_state(Globals)

    case Map.get(locks, lockname) do
      nil -> 0
      lock -> map_size(lock.owners) + :queue.len(lock.waiters)
    end
  end

  defp lock_owner_count(lockname) do
    %Globals{locks: locks} = :sys.get_state(Globals)

    case Map.get(locks, lockname) do
      nil -> 0
      lock -> map_size(lock.owners)
    end
  end

  defp spawn_max_lock_holder(lockname, parent, acquired_message) do
    spawn_link(fn ->
      Globals.locked(
        lockname,
        fn ->
          send(parent, acquired_message)

          receive do
            :release -> :ok
          end
        end,
        max_locks: 2
      )
    end)
  end

  defp wait_lock_queue_at_least!(lockname, min_len) do
    found? =
      Enum.find_value(1..200, fn _ ->
        if lock_queue_len(lockname) >= min_len do
          true
        else
          Process.sleep(5)
          false
        end
      end)

    if found? do
      :ok
    else
      flunk(
        "expected lock queue for #{inspect(lockname)} to reach len >= #{min_len}, last len was #{lock_queue_len(lockname)}"
      )
    end
  end

  defp wait_lock_queue_eq!(lockname, expected_len) do
    found? =
      Enum.find_value(1..200, fn _ ->
        if lock_queue_len(lockname) == expected_len do
          true
        else
          Process.sleep(5)
          false
        end
      end)

    if found? do
      :ok
    else
      flunk(
        "expected lock queue for #{inspect(lockname)} to have len == #{expected_len}, last was #{lock_queue_len(lockname)}"
      )
    end
  end
end
