defmodule ProjectTracker.Repo.Migrations.AddStatusAndDepthConstraintToProjects do
  use Ecto.Migration

  def up do
    alter table(:projects) do
      add :status, :text, null: false, default: "active"
    end

    create constraint(:projects, :project_status,
             check: "status IN ('active','on_hold','completed')"
           )

    # SQLite has no `BEFORE INSERT OR UPDATE`, so the rule needs one trigger per event.
    for event <- ["INSERT", "UPDATE"] do
      execute("""
      CREATE TRIGGER enforce_one_level_subproject_#{String.downcase(event)}
      BEFORE #{event} ON projects
      FOR EACH ROW
      WHEN (NEW.parent_id IS NOT NULL)
      BEGIN
        SELECT RAISE(ABORT, 'Sub‑projects may only attach to top‑level projects')
        FROM projects AS p
        WHERE p.id = NEW.parent_id AND p.parent_id IS NOT NULL;
      END;
      """)
    end

    # The other way to reach two levels: giving a parent to a project that
    # already has sub-projects.
    execute("""
    CREATE TRIGGER enforce_one_level_subproject_has_children
    BEFORE UPDATE ON projects
    FOR EACH ROW
    WHEN (NEW.parent_id IS NOT NULL)
    BEGIN
      SELECT RAISE(ABORT, 'Sub‑projects may only attach to top‑level projects')
      FROM projects AS c
      WHERE c.parent_id = NEW.id;
    END;
    """)
  end

  def down do
    execute("DROP TRIGGER enforce_one_level_subproject_has_children")
    execute("DROP TRIGGER enforce_one_level_subproject_update")
    execute("DROP TRIGGER enforce_one_level_subproject_insert")

    drop constraint(:projects, :project_status)

    alter table(:projects) do
      remove :status
    end
  end
end
