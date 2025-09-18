defmodule GlobalsTest do
  use ExUnit.Case
  doctest Globals

  test "subscribe before set" do
    Globals.subscribe(:key)
    Globals.push(:key, "value")

    receive do
      {:update, :key, "value"} -> :ok
    end

    :ok
  end
end
