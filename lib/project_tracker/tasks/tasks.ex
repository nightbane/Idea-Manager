defmodule ProjectTracker.Tasks do
  @moduledoc """
  Listing, creating, changing and deleting tasks.

  Every change to a task also counts as activity on its project.
  """

  import Ecto.Query

  alias ProjectTracker.Projects
  alias ProjectTracker.Projects.Project
  alias ProjectTracker.Repo
  alias ProjectTracker.Tasks.Task

  @doc "Lists a project's tasks, oldest first. Accepts a `:status` option."
  def list_tasks(%Project{id: project_id}, opts \\ []) do
    Task
    |> where(project_id: ^project_id)
    |> filter_status(opts[:status])
    |> order_by(:id)
    |> Repo.all()
  end

  def get_task(id), do: Repo.get(Task, id)

  def create_task(%Project{id: project_id}, attrs) do
    save(Task.changeset(%Task{project_id: project_id}, attrs), &Repo.insert/1)
  end

  def update_task(%Task{} = task, attrs) do
    case Task.changeset(task, attrs) do
      %{valid?: true, changes: changes} when changes == %{} -> {:ok, task}
      changeset -> save(changeset, &Repo.update/1)
    end
  end

  def delete_task(%Task{} = task), do: save(task, &Repo.delete(&1, allow_stale: true))

  defp save(change, operation) do
    Repo.transact(fn ->
      with {:ok, task} <- operation.(change) do
        Projects.touch_project(task.project_id)
        {:ok, task}
      end
    end)
  end

  defp filter_status(query, nil), do: query
  defp filter_status(query, status), do: where(query, status: ^status)
end
