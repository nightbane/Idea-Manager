defmodule ProjectTracker.Repo.Migrations.ReplaceCategoryWithCategories do
  use Ecto.Migration

  # `categories` holds a JSON array of names.
  def up do
    alter table(:projects) do
      add :categories, :text, null: false, default: "[]"
    end

    execute("""
    UPDATE projects SET categories = json_array(trim(category))
    WHERE trim(coalesce(category, '')) <> ''
    """)

    alter table(:projects) do
      remove :category
    end
  end

  # Only the first category survives going back.
  def down do
    alter table(:projects) do
      add :category, :text
    end

    execute("UPDATE projects SET category = json_extract(categories, '$[0]')")

    alter table(:projects) do
      remove :categories
    end
  end
end
