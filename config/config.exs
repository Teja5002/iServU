import Config

config :isupayx, ecto_repos: [:"Elixir.iSupayX.Repo"]

config :isupayx, :"Elixir.iSupayX.Repo",
  database: "isupayx_test.sqlite3",
  pool_size: 5

config :logger, level: :warning

