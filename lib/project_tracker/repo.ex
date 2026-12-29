defmodule ProjectTracker.Repo do
  use Ecto.Repo,
    otp_app: :project_tracker,
    adapter: Ecto.Adapters.SQLite3
end
