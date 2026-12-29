import Config

config :project_tracker, ProjectTracker.Repo,
  database: Path.expand("../priv/repo/project_tracker_dev.db", __DIR__)
