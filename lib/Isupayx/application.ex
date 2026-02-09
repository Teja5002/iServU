defmodule :"Elixir.ISupayX.Application" do
  @moduledoc """
  OTP application for the iSupayX assessment.

  Starts:
    * `iSupayX.Repo` (SQLite adapter)
    * PubSub
    * Rate limiter, idempotency cache, distributed locks
    * Dead letter queue
    * HTTP endpoint (Plug-based) used by tests
  """

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      :"Elixir.iSupayX.Repo",
      {Phoenix.PubSub, name: :"Elixir.iSupayX.PubSub"},
      :"Elixir.iSupayX.Infrastructure.RateLimiter",
      :"Elixir.iSupayX.Infrastructure.IdempotencyCache",
      :"Elixir.iSupayX.Infrastructure.DistributedLock",
      :"Elixir.iSupayX.Events.DeadLetterQueue"
    ]


    opts = [strategy: :one_for_one, name: :"Elixir.iSupayX.Supervisor"]
    Supervisor.start_link(children, opts)
  end
end
