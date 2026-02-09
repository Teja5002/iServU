defmodule :"Elixir.iSupayX.Schemas.Transaction" do
  @moduledoc """
  Transaction schema stub.

  Primarily for diagnostics and potential future persistence.
  """

  use Ecto.Schema
  import Ecto.Changeset

  schema "transactions" do
    field :transaction_id, :string
    field :amount, :decimal
    field :currency, :string
    field :status, :string
    field :reference_id, :string
    field :customer_email, :string
    field :customer_phone, :string
    timestamps()
  end
  @type t :: %__MODULE__{
    id: integer() | nil,
    transaction_id: String.t() | nil,
    amount: Decimal.t() | nil,
    currency: String.t() | nil,
    status: String.t() | nil,
    reference_id: String.t() | nil,
    customer_email: String.t() | nil,
    customer_phone: String.t() | nil,
    inserted_at: NaiveDateTime.t() | nil,
    updated_at: NaiveDateTime.t() | nil
  }

  @doc """
  Basic changeset mirroring the test data seeder.
  """
  @spec changeset(t(), map()) :: Ecto.Changeset.t()
  def changeset(struct, attrs) do
    struct
    |> cast(attrs, [
      :transaction_id,
      :amount,
      :currency,
      :status,
      :reference_id,
      :customer_email,
      :customer_phone
    ])
    |> validate_required([:transaction_id, :amount, :currency, :status])
  end
end
