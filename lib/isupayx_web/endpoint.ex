defmodule :"Elixir.iSupayXWeb.Endpoint" do
  @moduledoc """
  Plug-based endpoint.

  Used in tests as `@endpoint iSupayXWeb.Endpoint` and invoked via `call/2`.
  """

  use Plug.Builder

  plug Plug.Parsers,
    parsers: [:json],
    pass: ["*/*"],
    json_decoder: Jason

  plug :"Elixir.iSupayXWeb.Router"
end

