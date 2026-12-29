defmodule ProjectTracker.Tasks.Task do
  @moduledoc """
  A one-line task belonging to a project.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @statuses ~w(todo in_progress done)

  @timestamps_opts [type: :utc_datetime_usec]
  schema "tasks" do
    field :description, :string
    field :status, :string, default: "todo"

    belongs_to :project, ProjectTracker.Projects.Project

    timestamps()
  end

  def statuses, do: @statuses

  def changeset(task, attrs) do
    task
    |> cast(attrs, [:description, :status])
    |> validate_required([:description, :status])
    |> validate_inclusion(:status, @statuses,
      message: "must be one of: #{Enum.join(@statuses, ", ")}"
    )
  end
end
