defmodule ProjectTracker.Repo.Migrations.CreateTasks do
  use Ecto.Migration

  def change do
    create table(:tasks) do
      add :project_id, references(:projects, on_delete: :delete_all), null: false
      add :description, :text, null: false

      add :status, :text, null: false, default: "todo"

      timestamps(type: :utc_datetime_usec)
    end

    create constraint(:tasks, :task_status, check: "status IN ('todo','in_progress','done')")
    create index(:tasks, [:project_id])
  end
end
