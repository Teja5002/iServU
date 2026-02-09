defmodule :"Elixir.iSupayX.Repo" do
  @moduledoc """
  Minimal Ecto Repo configured to use SQLite3.

  Tests assert that `__adapter__/0` returns `Ecto.Adapters.SQLite3`.
  """

  use Ecto.Repo,
    otp_app: :isupayx,
    adapter: Ecto.Adapters.SQLite3
end

