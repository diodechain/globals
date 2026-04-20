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

  test "unsubscribe" do
    Globals.subscribe(:unsub_key)
    assert Globals.subscribed?(:unsub_key) == true
    Globals.unsubscribe(:unsub_key)
    assert Globals.subscribed?(:unsub_key) == false
  end

  test "Await race" do
    a = Task.async(fn -> Globals.await(:b) end)
    b = Task.async(fn -> Globals.await(:b) end)
    c = Task.async(fn -> Globals.await(:b) end)
    d = Task.async(fn -> Globals.await(:b) end)

    Globals.put(:b, 2)
    assert [2, 2, 2, 2] = Task.await_many([a, b, c, d])
  end

  test "Await update race" do
    Globals.register(:c, fn ->
      Process.sleep(1_000)
      3
    end)

    a = Task.async(fn -> Globals.update_await(:c) end)
    b = Task.async(fn -> Globals.update_await(:c) end)
    c = Task.async(fn -> Globals.update_await(:c) end)
    d = Task.async(fn -> Globals.update_await(:c) end)

    assert [3, 3, 3, 3] = Task.await_many([a, b, c, d])
  end

  test "Increment" do
    Globals.put(:d, 1)
    assert Globals.incr(:d) == 1
    assert Globals.incr(:d) == 2
    assert Globals.incr(:d) == 3
    assert Globals.incr(:d) == 4
  end
end
