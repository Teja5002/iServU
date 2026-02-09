defmodule :"Elixir.iSupayX.Schemas.Merchant" do
  @moduledoc """
  Merchant schema stub, aligned with `test_data_seeder.exs`.

  Satisfies diagnostic tests and can be used if you later wire real DB logic.
  """

  use Ecto.Schema
  import Ecto.Changeset

  schema "merchants" do
    field :merchant_id, :string
    field :api_key, :string
    field :name, :string
    field :email, :string
    field :onboarding_status, :string
    field :kyc_status, :string
    field :daily_transaction_limit, :decimal
    field :per_transaction_limit, :decimal
    field :is_active, :boolean, default: true
    timestamps()
  end
  @type t :: %__MODULE__{
    id: integer() | nil,
    name: String.t() | nil,
    email: String.t() | nil,
    inserted_at: NaiveDateTime.t() | nil,
    updated_at: NaiveDateTime.t() | nil
  }

  @doc """
  Basic changeset mirroring the seeder attributes.
  """
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(struct, attrs) do
    struct
    |> cast(attrs, [
      :merchant_id,
      :api_key,
      :name,
      :email,
      :onboarding_status,
      :kyc_status,
      :daily_transaction_limit,
      :per_transaction_limit,
      :is_active
    ])
    |> validate_required([:merchant_id, :api_key, :name])
  end
end
