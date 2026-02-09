defmodule Isupayx.MixProject do
  use Mix.Project

  def project do
    [
      app: :isupayx,
      version: "0.1.0",
      elixir: "~> 1.14",
      start_permanent: Mix.env() == :prod,
      deps: deps()
    ]
  end

  def application do
    [
      mod: {:"Elixir.iSupayX.Application", []},
      extra_applications: [:logger, :crypto]
    ]
  end

  defp deps do
    [
      {:plug, "~> 1.15"},
      {:plug_cowboy, "~> 2.0"},
      {:jason, "~> 1.4"},
      {:ecto, "~> 3.10"},
      {:ecto_sql, "~> 3.10"},
      {:ecto_sqlite3, "~> 0.16"},
      {:phoenix_pubsub, "~> 2.1"}
    ]
  end
end

