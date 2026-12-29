import Config

if config_env() == :prod do
  config :project_tracker, ProjectTracker.Repo,
    database: System.get_env("DATABASE_PATH", "/data/project_tracker.db")

  # Loopback unless told otherwise. The Docker image sets BIND_IP=0.0.0.0
  # because a published port cannot reach the container's own loopback;
  # docker-compose.yml then limits the host side to 127.0.0.1.
  {:ok, ip} =
    "BIND_IP"
    |> System.get_env("127.0.0.1")
    |> String.to_charlist()
    |> :inet.parse_address()

  config :project_tracker, ProjectTracker.Router, ip: ip
end
