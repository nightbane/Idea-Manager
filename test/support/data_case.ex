defmodule ProjectTracker.DataCase do
  @moduledoc """
  Runs each test in a transaction that is rolled back afterwards.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      import ProjectTracker.DataCase

      alias ProjectTracker.Projects
      alias ProjectTracker.Projects.Project
      alias ProjectTracker.Repo
      alias ProjectTracker.Tasks
      alias ProjectTracker.Tasks.Task
    end
  end

  setup do
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(ProjectTracker.Repo)
  end

  def project_fixture(attrs \\ %{}) do
    {:ok, project} =
      %{title: "A project", priority: 5}
      |> Map.merge(attrs)
      |> ProjectTracker.Projects.create_project()

    project
  end

  def task_fixture(project, attrs \\ %{}) do
    {:ok, task} =
      ProjectTracker.Tasks.create_task(project, Map.merge(%{description: "A task"}, attrs))

    task
  end
end
