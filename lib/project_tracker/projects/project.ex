defmodule ProjectTracker.Projects.Project do
  @moduledoc """
  A project, optionally attached to a top-level parent project.

  The rules that need other rows (the parent exists, nesting stays one level
  deep) are checked in `ProjectTracker.Projects`.
  """

  use Ecto.Schema
  import Ecto.Changeset

  @statuses ~w(active on_hold completed)
  @max_id 9_223_372_036_854_775_807

  @timestamps_opts [type: :utc_datetime_usec]
  schema "projects" do
    field :title, :string
    field :priority, :integer
    field :category, :string
    field :status, :string, default: "active"
    field :last_touched_at, :utc_datetime_usec

    belongs_to :parent, __MODULE__
    has_many :sub_projects, __MODULE__, foreign_key: :parent_id
    has_many :tasks, ProjectTracker.Tasks.Task

    timestamps()
  end

  def statuses, do: @statuses

  def changeset(project, attrs) do
    project
    |> cast(attrs, [:title, :priority, :category, :parent_id, :status])
    |> validate_required([:title, :priority, :status])
    |> validate_number(:priority, greater_than_or_equal_to: 1, less_than_or_equal_to: 10)
    |> validate_number(:parent_id, greater_than: 0, less_than_or_equal_to: @max_id)
    |> validate_inclusion(:status, @statuses,
      message: "must be one of: #{Enum.join(@statuses, ", ")}"
    )
    |> touch()
  end

  # An update that changes nothing should not count as activity.
  defp touch(%{data: %{id: id}, changes: changes} = changeset)
       when id != nil and changes == %{},
       do: changeset

  defp touch(changeset), do: put_change(changeset, :last_touched_at, DateTime.utc_now())
end
