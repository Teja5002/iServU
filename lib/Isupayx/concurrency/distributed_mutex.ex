defmodule :"Elixir.iSupayX.Concurrency.DistributedMutex" do
  @moduledoc """
  Thin wrapper over `iSupayX.Infrastructure.DistributedLock` to satisfy EC10.

  Provides `acquire/3` used by tests to check basic lock semantics.
  """

  @doc """
  Acquire a distributed mutex for a given resource.

  Returns `{:ok, lock_ref}` or `{:error, :lock_held}`.
  """
  @spec acquire(String.t(), atom(), keyword()) :: {:ok, reference()} | {:error, :lock_held}
  def acquire(resource, _scope, opts \\ []) do
    :"Elixir.iSupayX.Infrastructure.DistributedLock".acquire(resource, opts)
  end
end

