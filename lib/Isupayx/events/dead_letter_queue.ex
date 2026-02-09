defmodule :"Elixir.iSupayX.Events.DeadLetterQueue" do
  @moduledoc """
  Simple in-memory dead letter queue for failed events.

  Satisfies EC09 by exposing `list_dead_letters/0`.
  """

  use Agent

  @doc false
  def start_link(_opts) do
    Agent.start_link(fn -> [] end, name: __MODULE__)
  end

  @doc """
  Returns all dead-lettered events.
  """
  @spec list_dead_letters() :: list()
  def list_dead_letters do
    Agent.get(__MODULE__, & &1)
  end

  @doc """
  Adds an event to the dead letter queue.
  """
  @spec push(term()) :: :ok
  def push(event) do
    Agent.update(__MODULE__, &[event | &1])
  end
end

