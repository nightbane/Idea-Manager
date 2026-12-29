import Config

config :project_tracker, ecto_repos: [ProjectTracker.Repo]

# One connection serialises every transaction, so the checks made while
# validating a change still hold when the row is written.
config :project_tracker, ProjectTracker.Repo, pool_size: 1

config :project_tracker, ProjectTracker.Router,
  server: true,
  ip: {127, 0, 0, 1},
  port: 4000

import_config "#{config_env()}.exs"
