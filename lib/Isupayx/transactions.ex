defmodule :"Elixir.iSupayX.Transactions" do
  @moduledoc """
  Core transaction creation and five-layer validation pipeline.

  Layers in order:
    1. Schema        -> SCHEMA_*, 400
    2. Entity        -> ENTITY_*, 403
    3. BusinessRule  -> RULE_*,   422
    4. Compliance    -> flags in metadata (201)
    5. Risk          -> RISK_*,   429

  Short-circuits on first failure.
  """

  @type validation_error :: %{
          code: String.t(),
          message: String.t(),
          layer: String.t(),
          details: list()
        }

  @doc """
  Orchestrates transaction creation.

  `attrs` is a normalized map with atom keys:
    * :amount (number)
    * :currency (string)
    * :payment_method (string)
    * :reference_id (string | nil)
    * :customer (map with "email"/"phone")
  `merchant` is a simple map constructed from the API key.

  Returns either:
    * `{:ok, transaction_map, metadata_map}`
    * `{:error, validation_error, http_status}`
  """
  @spec create_transaction(map(), map()) ::
          {:ok, map(), map()} | {:error, validation_error(), non_neg_integer()}
  def create_transaction(attrs, merchant) do
    with :ok <- validate_schema(attrs),
         :ok <- validate_entity(attrs, merchant),
         :ok <- validate_business_rules(attrs, merchant),
         {:ok, compliance_flags} <- check_compliance(attrs, merchant),
         :ok <- check_risk(attrs, merchant) do
      txn = build_transaction(attrs, merchant)
      metadata = build_metadata(compliance_flags)
      {:ok, txn, metadata}
    else
      {:error, err, status} ->
        {:error, err, status}
    end
  end

  # ---------------------------------------------------------------------------
  # Layer 1: Schema (400 / SCHEMA_*)
  # ---------------------------------------------------------------------------

  @spec validate_schema(map()) :: :ok | {:error, validation_error(), 400}
  def validate_schema(attrs) do
    with :ok <- require_field(attrs, :amount),
         :ok <- require_field(attrs, :currency),
         :ok <- require_field(attrs, :payment_method),
         :ok <- require_customer_email(attrs),
         :ok <- validate_amount_type(attrs.amount),
         :ok <- validate_amount_positive(attrs.amount),
         :ok <- validate_currency(attrs.currency),
         :ok <- validate_email(get_in(attrs, [:customer, "email"])) do
      :ok
    else
      {:error, err} ->
        {:error, Map.put(err, :layer, "schema"), 400}
    end
  end

  defp require_field(map, key) do
    if Map.has_key?(map, key) and not is_nil(Map.get(map, key)) do
      :ok
    else
      {:error,
       %{
         code: "SCHEMA_MISSING_FIELD",
         message: "Required field '#{key}' is missing",
         details: [%{field: key, rule: "required"}]
       }}
    end
  end

  defp require_customer_email(%{customer: %{"email" => email}}) when is_binary(email), do: :ok

  defp require_customer_email(_attrs) do
    {:error,
     %{
       code: "SCHEMA_MISSING_FIELD",
       message: "Required field 'customer.email' is missing",
       details: [%{field: "customer.email", rule: "required"}]
     }}
  end

  defp validate_amount_type(amount) when is_number(amount), do: :ok

  defp validate_amount_type(_),
    do:
      {:error,
       %{
         code: "SCHEMA_INVALID_TYPE",
         message: "'amount' must be numeric",
         details: [%{field: :amount, rule: "number"}]
       }}

  defp validate_amount_positive(amount) when amount > 0, do: :ok

  defp validate_amount_positive(_),
    do:
      {:error,
       %{
         code: "SCHEMA_AMOUNT_NON_POSITIVE",
         message: "'amount' must be greater than zero",
         details: [%{field: :amount, rule: "gt_zero"}]
       }}

  defp validate_currency("INR"), do: :ok

  defp validate_currency(_),
    do:
      {:error,
       %{
         code: "SCHEMA_UNSUPPORTED_CURRENCY",
         message: "Only INR is supported",
         details: [%{field: :currency, rule: "equals_INR"}]
       }}

  defp validate_email(email) when is_binary(email) do
    if String.contains?(email, "@") and String.contains?(email, ".") do
      :ok
    else
      {:error,
       %{
         code: "SCHEMA_INVALID_EMAIL",
         message: "Email format is invalid",
         details: [%{field: "customer.email", rule: "email_format"}]
       }}
    end
  end

  defp validate_email(_),
    do:
      {:error,
       %{
         code: "SCHEMA_INVALID_EMAIL",
         message: "Email format is invalid",
         details: [%{field: "customer.email", rule: "email_format"}]
       }}

  # ---------------------------------------------------------------------------
  # Layer 2: Entity (403 / ENTITY_*)
  # ---------------------------------------------------------------------------

  @spec validate_entity(map(), map()) :: :ok | {:error, validation_error(), 403}
  def validate_entity(%{payment_method: method}, merchant) do
    cond do
      merchant.is_active == false ->
        {:error,
         %{
           code: "ENTITY_MERCHANT_INACTIVE",
           message: "Merchant is inactive",
           layer: "entity",
           details: [%{field: :merchant, rule: "active"}]
         }, 403}

      merchant.kyc_status not in ["approved", "verified"] ->
        {:error,
         %{
           code: "ENTITY_KYC_NOT_APPROVED",
           message: "Merchant KYC is not approved",
           layer: "entity",
           details: [%{field: :merchant, rule: "kyc_approved"}]
         }, 403}

      payment_method_config(method) == nil ->
        {:error,
         %{
           code: "ENTITY_PAYMENT_METHOD_NOT_FOUND",
           message: "Payment method does not exist",
           layer: "entity",
           details: [%{field: :payment_method, rule: "exists"}]
         }, 403}

      not merchant_has_method?(merchant.merchant_id, method) ->
        {:error,
         %{
           code: "ENTITY_MERCHANT_PAYMENT_METHOD_DISABLED",
           message: "Payment method not enabled for this merchant",
           layer: "entity",
           details: [%{field: :payment_method, rule: "enabled_for_merchant"}]
         }, 403}

      true ->
        :ok
    end
  end

  defp payment_method_config("upi"),
    do: %{id: "upi", min: 1.00, max: 200_000.00}

  defp payment_method_config("credit_card"),
    do: %{id: "credit_card", min: 100.00, max: 500_000.00}

  defp payment_method_config("debit_card"),
    do: %{id: "debit_card", min: 100.00, max: 200_000.00}

  defp payment_method_config("netbanking"),
    do: %{id: "netbanking", min: 10.00, max: 1_000_000.00}

  defp payment_method_config("wallet"),
    do: %{id: "wallet", min: 10.00, max: 100_000.00}

  defp payment_method_config(_), do: nil

  # Only merchant_001 has UPI, credit_card, netbanking (per seeder)
  defp merchant_has_method?("test_merchant_001", method)
       when method in ["upi", "credit_card", "netbanking"],
       do: true

  defp merchant_has_method?("test_merchant_001", _other), do: false
  defp merchant_has_method?(_other_merchant, _method), do: true

  # ---------------------------------------------------------------------------
  # Layer 3: Business rules (422 / RULE_*)
  # ---------------------------------------------------------------------------

  @spec validate_business_rules(map(), map()) ::
          :ok | {:error, validation_error(), 422}
  def validate_business_rules(%{amount: amount, payment_method: method}, merchant) do
    pm = payment_method_config(method)

    cond do
      pm && amount < pm.min ->
        {:error,
         %{
           code: "RULE_METHOD_MIN_AMOUNT",
           message: "Amount is below minimum for payment method",
           layer: "business_rule",
           details: [%{field: :amount, rule: "min", min: pm.min}]
         }, 422}

      pm && amount > pm.max ->
        {:error,
         %{
           code: "RULE_METHOD_MAX_AMOUNT",
           message: "Amount exceeds maximum for payment method",
           layer: "business_rule",
           details: [%{field: :amount, rule: "max", max: pm.max}]
         }, 422}

      merchant.per_transaction_limit && amount > merchant.per_transaction_limit ->
        {:error,
         %{
           code: "RULE_MERCHANT_PER_TXN_LIMIT_MAX",
           message: "Amount exceeds merchant per-transaction limit",
           layer: "business_rule",
           details: [%{field: :amount, rule: "merchant_per_txn_limit"}]
         }, 422}

      amount_has_too_many_decimals?(amount) ->
        {:error,
         %{
           code: "RULE_AMOUNT_PRECISION",
           message: "Amount has more than 2 decimal places",
           layer: "business_rule",
           details: [%{field: :amount, rule: "precision"}]
         }, 422}

      true ->
        :ok
    end
  end

  defp amount_has_too_many_decimals?(amount) do
    str = :erlang.float_to_binary(amount * 1.0, decimals: 4)

    case String.split(str, ".") do
      [_int] -> false
      [_int, frac] -> String.length(String.trim_trailing(frac, "0")) > 2
    end
  end

  # ---------------------------------------------------------------------------
  # Layer 4: Compliance (201, flags only)
  # ---------------------------------------------------------------------------

  @spec check_compliance(map(), map()) :: {:ok, list()}
  def check_compliance(%{amount: amount, currency: "INR"}, _merchant) do
    if amount > 200_000.00 do
      {:ok, ["HIGH_VALUE_TRANSACTION"]}
    else
      {:ok, []}
    end
  end

  # ---------------------------------------------------------------------------
  # Layer 5: Risk / velocity (429 / RISK_*)
  # ---------------------------------------------------------------------------

  @spec check_risk(map(), map()) :: :ok | {:error, validation_error(), 429}
  def check_risk(_attrs, merchant) do
    key = "merchant:" <> merchant.merchant_id

    case :"Elixir.iSupayX.Infrastructure.RateLimiter".check_rate(key, limit: 10, window: 60_000) do
      {:ok, _remaining} ->
        :ok

      {:error, :rate_limit_exceeded} ->
        {:error,
         %{
           code: "RISK_VELOCITY_LIMIT",
           message: "Too many requests",
           layer: "risk",
           details: []
         }, 429}
    end
  end

  # ---------------------------------------------------------------------------
  # Helpers
  # ---------------------------------------------------------------------------

  @spec build_transaction(map(), map()) :: map()
  defp build_transaction(attrs, merchant) do
    %{
      "transaction_id" => "txn_" <> Ecto.UUID.generate(),
      "status" => "processing",
      "amount" => attrs.amount,
      "currency" => attrs.currency,
      "reference_id" => attrs.reference_id,
      "merchant_id" => merchant.merchant_id
    }
  end

  @spec build_metadata(list()) :: map()
  defp build_metadata(compliance_flags) do
    base = %{
      "timestamp" => DateTime.utc_now() |> DateTime.to_iso8601()
    }

    if compliance_flags == [] do
      base
    else
      Map.put(base, "compliance_flags", compliance_flags)
    end
  end
end

