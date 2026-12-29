defmodule ProjectTracker.Repo.Migrations.CreateProjects do
  use Ecto.Migration

  def change do
    create table(:projects) do
      add :title, :text, null: false

      add :priority, :integer, null: false

      add :category, :text
      add :parent_id, references(:projects, on_delete: :delete_all)

      add :last_touched_at, :utc_datetime_usec,
        null: false,
        default: fragment("CURRENT_TIMESTAMP")

      timestamps(type: :utc_datetime_usec)
    end

    create constraint(:projects, :priority_range, check: "priority BETWEEN 1 AND 10")
    create index(:projects, [:parent_id])
  end
end
