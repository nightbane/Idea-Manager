defmodule ProjectTracker.JSON do
  @moduledoc """
  The API's JSON representation of projects, tasks and validation errors.
  """

  alias ProjectTracker.Projects.Project
  alias ProjectTracker.Tasks.Task

  def project(%Project{} = project) do
    Map.take(project, [
      :id,
      :title,
      :priority,
      :categories,
      :parent_id,
      :status,
      :last_touched_at,
      :inserted_at,
      :updated_at
    ])
  end

  def task(%Task{} = task) do
    Map.take(task, [:id, :project_id, :description, :status, :inserted_at, :updated_at])
  end

  @doc "Flattens changeset errors into one readable sentence."
  def error_message(%Ecto.Changeset{} = changeset) do
    changeset
    |> Ecto.Changeset.traverse_errors(fn {message, opts} ->
      Enum.reduce(opts, message, fn {key, value}, acc ->
        String.replace(acc, "%{#{key}}", fn _ -> to_string(value) end)
      end)
    end)
    |> Enum.flat_map(fn
      {:base, messages} -> messages
      {field, messages} -> Enum.map(messages, &"#{field} #{&1}")
    end)
    |> Enum.join("; ")
  end
end
