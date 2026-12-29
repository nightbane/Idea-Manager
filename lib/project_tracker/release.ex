defmodule ProjectTracker.Release do
  @moduledoc """
  Tasks that run inside a release, where Mix is not available.
  """

  @app :project_tracker

  @doc "Runs all pending migrations."
  def migrate do
    Application.load(@app)

    for repo <- Application.fetch_env!(@app, :ecto_repos) do
      {:ok, _, _} = Ecto.Migrator.with_repo(repo, &Ecto.Migrator.run(&1, :up, all: true))
    end

    :ok
  end
end
