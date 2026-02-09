defmodule :"Elixir.iSupayXWeb.Router" do
  @moduledoc """
  Minimal router for the assessment.

  Routes:
    * POST /api/v1/transactions -> `TransactionController.create/2`
  """

  use Plug.Router

  plug :match
  plug :dispatch

  post "/api/v1/transactions" do
    :"Elixir.iSupayXWeb.TransactionController".create(conn, %{})
  end

  match _ do
    Plug.Conn.send_resp(conn, 404, "not found")
  end
end

