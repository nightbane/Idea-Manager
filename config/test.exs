import Config

config :project_tracker, ProjectTracker.Repo,
  database: Path.expand("../priv/repo/project_tracker_test.db", __DIR__),
  pool: Ecto.Adapters.SQL.Sandbox

config :project_tracker, ProjectTracker.Router, server: false

config :logger, level: :warning
