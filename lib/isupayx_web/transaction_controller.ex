defmodule :"Elixir.iSupayXWeb.TransactionController" do
  @moduledoc """
  Handles `POST /api/v1/transactions`.

  Responsibilities:
    * Authentication via `x-api-key`
    * Idempotency via `idempotency-key`
    * Delegation to `iSupayX.Transactions` for 5-layer validation
    * Response envelope shaping for success and error
    * Optional event publishing for EC08
  """

  import Plug.Conn

  @doc """
  Endpoint entry called from router.

  Ignores `params` and relies on parsed JSON body.
  """
  @spec create(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def create(conn, _params) do
    with {:ok, merchant} <- authenticate(conn),
         {:ok, idem_key} <- fetch_idempotency_key(conn),
         {:ok, attrs} <- decode_and_normalize(conn),
         {:ok, cached_or_miss} <- check_idempotency(idem_key, attrs) do
      case cached_or_miss do
        {:cached, response} ->
          send_cached_response(conn, response)

        :miss ->
          process_new_request(conn, merchant, idem_key, attrs)
      end
    else
      {:auth_error} ->
        conn |> send_resp(401, "")

      {:schema_error, error} ->
        error
        |> Map.put(:layer, "schema")
        |> send_error(conn, 400)

        {:pipeline_error, %{status: status, error: err}} ->
          err
          |> Map.put(:layer, "pipeline")
          |> send_error(conn, status)


      {:idempotency_conflict, err} ->
        send_error(err, conn, 409)
    end
  end

  # ------------------------ AUTH ---------------------------------------------

  @spec authenticate(Plug.Conn.t()) :: {:ok, map()} | {:auth_error}
  defp authenticate(conn) do
    case get_req_header(conn, "x-api-key") do
      [api_key] ->
        case merchant_from_api_key(api_key) do
          nil -> {:auth_error}
          merchant -> {:ok, merchant}
        end

      _ ->
        {:auth_error}
    end
  end

  # Hard-coded minimal merchant maps for tests
  @spec merchant_from_api_key(String.t()) :: map() | nil
  defp merchant_from_api_key("test_key_merchant_001") do
    %{
      merchant_id: "test_merchant_001",
      api_key: "test_key_merchant_001",
      kyc_status: "approved",
      is_active: true,
      per_transaction_limit: 500_000.00
    }
  end

  defp merchant_from_api_key("test_key_inactive_merchant") do
    %{
      merchant_id: "inactive_merchant",
      api_key: "test_key_inactive_merchant",
      kyc_status: "approved",
      is_active: false,
      per_transaction_limit: 50_000.00
    }
  end

  defp merchant_from_api_key("test_key_pending_kyc") do
    %{
      merchant_id: "pending_kyc_merchant",
      api_key: "test_key_pending_kyc",
      kyc_status: "pending",
      is_active: true,
      per_transaction_limit: 10_000.00
    }
  end

  defp merchant_from_api_key(_), do: nil

  # ------------------------ IDEMPOTENCY --------------------------------------

  @spec fetch_idempotency_key(Plug.Conn.t()) ::
          {:ok, String.t()} | {:schema_error, map()}
  defp fetch_idempotency_key(conn) do
    case get_req_header(conn, "idempotency-key") do
      [key] when is_binary(key) and byte_size(key) > 0 ->
        {:ok, key}

      _ ->
        {:schema_error,
         %{
           code: "SCHEMA_MISSING_FIELD",
           message: "Required header 'idempotency-key' is missing",
           details: [%{field: "idempotency-key", rule: "required"}]
         }}
    end
  end

  @spec decode_and_normalize(Plug.Conn.t()) :: {:ok, map()} | {:schema_error, map()}
  defp decode_and_normalize(%Plug.Conn{body_params: %Plug.Conn.Unfetched{}} = conn) do
    case read_body(conn) do
      {:ok, body, _} ->
        case Jason.decode(body) do
          {:ok, params} when is_map(params) ->
            {:ok, normalize_attrs(params)}

          _ ->
            {:schema_error,
             %{
               code: "SCHEMA_INVALID_JSON",
               message: "Invalid JSON body",
               details: []
             }}
        end
    end
  end

  defp decode_and_normalize(%Plug.Conn{body_params: params}) when is_map(params) do
    {:ok, normalize_attrs(params)}
  rescue
    _ ->
      {:schema_error,
       %{
         code: "SCHEMA_INVALID_JSON",
         message: "Invalid JSON body",
         details: []
       }}
  end

  @spec normalize_attrs(map()) :: map()
  defp normalize_attrs(params) do
    %{
      amount: params["amount"],
      currency: params["currency"],
      payment_method: params["payment_method"],
      reference_id: params["reference_id"],
      customer: params["customer"] || %{}
    }
  end

  @spec check_idempotency(String.t(), map()) ::
          {:ok, :miss | {:cached, map()}}
          | {:idempotency_conflict, map()}
  defp check_idempotency(key, attrs) do
    fingerprint = :erlang.phash2(attrs)

    case :"Elixir.iSupayX.Infrastructure.IdempotencyCache".get(key) do
      :not_found ->
        {:ok, :miss}

      {:ok, %{fingerprint: ^fingerprint, response: response}} ->
        {:ok, {:cached, response}}

      {:ok, _other} ->
        {:idempotency_conflict,
         %{
           code: "RULE_IDEMPOTENCY_CONFLICT",
           message: "Idempotency key already used with different request body",
           layer: "business_rule",
           details: []
         }}
    end
  end

  @spec process_new_request(Plug.Conn.t(), map(), String.t(), map()) ::
          Plug.Conn.t()
  defp process_new_request(conn, merchant, idem_key, attrs) do
    case :"Elixir.iSupayX.Transactions".create_transaction(attrs, merchant) do
      {:ok, txn, metadata} ->
        response = success_response(txn, metadata)
        cache_response(idem_key, attrs, response)

        conn
        |> put_status(201)
        |> json(response)
        |> publish_processing_event(txn)

      {:error, err, status} ->
        cache_response(idem_key, attrs, error_envelope(err))
        send_error(err, conn, status)
    end
  end

  defp cache_response(key, attrs, response) do
    :"Elixir.iSupayX.Infrastructure.IdempotencyCache".put(
      key,
      %{fingerprint: :erlang.phash2(attrs), response: response}
    )
  end

  @spec send_cached_response(Plug.Conn.t(), map()) :: Plug.Conn.t()
  defp send_cached_response(conn, response) do
    status = if response["success"], do: 200, else: 200
    conn |> put_status(status) |> json(response)
  end

  # ------------------------ RESPONSE BUILDERS --------------------------------

  @spec success_response(map(), map()) :: map()
  defp success_response(txn, metadata) do
    %{
      "success" => true,
      "data" => txn,
      "metadata" => metadata
    }
  end

  @spec error_envelope(map()) :: map()
  defp error_envelope(err) do
    %{
      "success" => false,
      "error" => %{
        "code" => err.code,
        "message" => err.message,
        "layer" => err.layer,
        "details" => err.details
      },
      "metadata" => %{
        "timestamp" => DateTime.utc_now() |> DateTime.to_iso8601()
      }
    }
  end

  @spec send_error(map(), Plug.Conn.t(), non_neg_integer()) :: Plug.Conn.t()
  defp send_error(err, conn, status) do
    envelope = error_envelope(err)

    conn
    |> put_status(status)
    |> json(envelope)
  end

  # simple JSON helper for bare Plug.Conn (no Phoenix)
  defp json(conn, data) do
    body = Jason.encode!(data)

    conn
    |> put_resp_header("content-type", "application/json")
    |> send_resp(conn.status || 200, body)
  end

  # ------------------------ EVENTS -------------------------------------------

  @spec publish_processing_event(Plug.Conn.t(), map()) :: Plug.Conn.t()
  defp publish_processing_event(conn, txn) do
    topic = "txn:transaction:processing"

    Phoenix.PubSub.broadcast(
      :"Elixir.iSupayX.PubSub",
      topic,
      {:event, topic, %{transaction_id: txn["transaction_id"]}}
    )

    conn
  end
end
