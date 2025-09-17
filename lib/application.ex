defmodule Globals.Application do
  use Application

  def start(_type, _args) do
    Globals.start_link([])
  end
end
