defmodule ProjectTracker.Projects do
  @moduledoc """
  Listing, creating, changing and deleting projects.
  """

  import Ecto.Query

  alias Ecto.Changeset
  alias ProjectTracker.Projects.Project
  alias ProjectTracker.Repo

  # Same text as the SQLite trigger, including its non-breaking hyphens.
  @depth_error "Sub‑projects may only attach to top‑level projects"

  def depth_error, do: @depth_error

  @doc """
  Lists projects.

  Options: `:status`, `:min_priority`, `:sort` (`:priority`, `:category` or
  `:updated_at`) and `:dir` (`:asc` or `:desc`).
  """
  def list_projects(opts \\ []) do
    sort = Keyword.get(opts, :sort, :priority)
    dir = Keyword.get(opts, :dir, default_dir(sort))

    Project
    |> filter_status(opts[:status])
    |> filter_min_priority(opts[:min_priority])
    |> sort_by(sort, dir)
    |> Repo.all()
  end

  def get_project(id), do: Repo.get(Project, id)

  def list_sub_projects(%Project{id: id}) do
    Project
    |> where(parent_id: ^id)
    |> sort_by(:priority, :desc)
    |> Repo.all()
  end

  def create_project(attrs) do
    Repo.transact(fn ->
      %Project{} |> Project.changeset(attrs) |> validate_parent() |> Repo.insert()
    end)
  end

  def update_project(%Project{} = project, attrs) do
    Repo.transact(fn ->
      project |> Project.changeset(attrs) |> validate_parent() |> Repo.update()
    end)
  end

  @doc "Deletes a project; the database cascades to its sub-projects and tasks."
  def delete_project(%Project{} = project), do: Repo.delete(project, allow_stale: true)

  @doc "Records activity on a project, such as a change to one of its tasks."
  def touch_project(id) do
    now = DateTime.utc_now()
    Repo.update_all(where(Project, id: ^id), set: [last_touched_at: now, updated_at: now])
    :ok
  end

  defp validate_parent(%Changeset{valid?: true, changes: %{parent_id: parent_id}} = changeset)
       when parent_id != nil do
    id = changeset.data.id

    cond do
      parent_id == id ->
        Changeset.add_error(changeset, :parent_id, "can't be the project itself")

      id != nil and Repo.exists?(where(Project, parent_id: ^id)) ->
        Changeset.add_error(changeset, :base, @depth_error)

      true ->
        case get_project(parent_id) do
          nil -> Changeset.add_error(changeset, :parent_id, "does not exist")
          %Project{parent_id: nil} -> changeset
          %Project{} -> Changeset.add_error(changeset, :base, @depth_error)
        end
    end
  end

  defp validate_parent(changeset), do: changeset

  defp filter_status(query, nil), do: query
  defp filter_status(query, status), do: where(query, status: ^status)

  defp filter_min_priority(query, nil), do: query
  defp filter_min_priority(query, min), do: where(query, [p], p.priority >= ^min)

  defp default_dir(:category), do: :asc
  defp default_dir(_sort), do: :desc

  # Sorts by first category. Projects without one go last in either direction.
  defp sort_by(query, :category, dir) do
    order_by(query, [p], [
      {:asc, p.categories == ^[]},
      {^dir, fragment("lower(json_extract(?, '$[0]'))", p.categories)},
      {:desc, p.priority},
      {:asc, p.id}
    ])
  end

  defp sort_by(query, field, dir) do
    order_by(query, [p], [{^dir, field(p, ^field)}, {:asc, p.id}])
  end
end
