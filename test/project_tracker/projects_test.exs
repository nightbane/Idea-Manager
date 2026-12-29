defmodule ProjectTracker.ProjectsTest do
  use ProjectTracker.DataCase

  alias ProjectTracker.JSON

  describe "create_project/1" do
    test "defaults the status to active" do
      assert {:ok, project} = Projects.create_project(%{title: "New", priority: 3})
      assert project.status == "active"
      assert Repo.get!(Project, project.id).status == "active"
    end

    test "requires a title and a priority" do
      assert {:error, changeset} = Projects.create_project(%{title: "  "})
      assert Keyword.keys(changeset.errors) |> Enum.sort() == [:priority, :title]
    end

    test "limits the priority to 1..10" do
      for priority <- [0, 11] do
        assert {:error, _} = Projects.create_project(%{title: "New", priority: priority})
      end

      for priority <- [1, 10] do
        assert {:ok, _} = Projects.create_project(%{title: "New", priority: priority})
      end
    end

    test "rejects unknown statuses" do
      assert {:error, changeset} =
               Projects.create_project(%{title: "New", priority: 1, status: "paused"})

      assert JSON.error_message(changeset) ==
               "status must be one of: active, on_hold, completed"
    end

    test "rejects a parent that does not exist" do
      assert {:error, changeset} =
               Projects.create_project(%{title: "New", priority: 1, parent_id: 999_999})

      assert JSON.error_message(changeset) == "parent_id does not exist"
    end
  end

  describe "categories" do
    test "default to none and are saved in order" do
      assert project_fixture().categories == []

      project = project_fixture(%{categories: ["Work", "Home"]})
      assert Projects.get_project(project.id).categories == ["Work", "Home"]
    end

    test "are trimmed, split on commas and stripped of blanks and repeats" do
      project = project_fixture(%{categories: [" Work ", "", "work", "Home, Garden", nil]})
      assert project.categories == ["Work", "Home", "Garden"]
    end

    test "can be cleared" do
      project = project_fixture(%{categories: ["Work"]})
      assert {:ok, %{categories: []}} = Projects.update_project(project, %{categories: []})
      assert Projects.get_project(project.id).categories == []
    end

    test "must be a list" do
      assert {:error, _} = Projects.update_project(project_fixture(), %{categories: "Work"})
    end
  end

  describe "one-level nesting" do
    setup do
      parent = project_fixture()
      %{parent: parent, child: project_fixture(%{parent_id: parent.id})}
    end

    test "rejects a sub-project of a sub-project", %{child: child} do
      assert {:error, changeset} =
               Projects.create_project(%{title: "Grandchild", priority: 1, parent_id: child.id})

      assert JSON.error_message(changeset) == Projects.depth_error()
    end

    test "rejects moving a project under a sub-project", %{child: child} do
      assert {:error, changeset} =
               Projects.update_project(project_fixture(), %{parent_id: child.id})

      assert JSON.error_message(changeset) == Projects.depth_error()
    end

    test "rejects giving a parent to a project with sub-projects", %{parent: parent} do
      assert {:error, changeset} =
               Projects.update_project(parent, %{parent_id: project_fixture().id})

      assert JSON.error_message(changeset) == Projects.depth_error()
    end

    test "rejects a project as its own parent" do
      project = project_fixture()
      assert {:error, _} = Projects.update_project(project, %{parent_id: project.id})
    end

    test "allows promoting a sub-project to top level", %{child: child} do
      assert {:ok, %{parent_id: nil}} = Projects.update_project(child, %{parent_id: nil})
    end

    # These bypass the changeset to exercise the database itself.
    test "the insert trigger aborts", %{child: child} do
      now = DateTime.utc_now()
      row = %{title: "x", priority: 1, parent_id: child.id, inserted_at: now, updated_at: now}

      assert_raise Exqlite.Error, ~r/#{Projects.depth_error()}/, fn ->
        Repo.insert_all("projects", [row])
      end
    end

    test "the update triggers abort", %{parent: parent, child: child} do
      other = project_fixture()

      for {id, parent_id} <- [{other.id, child.id}, {parent.id, other.id}] do
        assert_raise Exqlite.Error, ~r/#{Projects.depth_error()}/, fn ->
          Repo.query!("UPDATE projects SET parent_id = ? WHERE id = ?", [parent_id, id])
        end
      end
    end
  end

  test "the database checks priority and status" do
    project = project_fixture()

    for set <- ["priority = 11", "status = 'paused'"] do
      assert_raise Exqlite.Error, ~r/CHECK constraint failed/, fn ->
        Repo.query!("UPDATE projects SET #{set} WHERE id = ?", [project.id])
      end
    end
  end

  test "deleting a project cascades to its sub-projects and tasks" do
    parent = project_fixture()
    child = project_fixture(%{parent_id: parent.id})
    task = task_fixture(parent)
    child_task = task_fixture(child)
    unrelated = project_fixture()

    assert {:ok, _} = Projects.delete_project(parent)

    assert Projects.get_project(child.id) == nil
    assert Tasks.get_task(task.id) == nil
    assert Tasks.get_task(child_task.id) == nil
    assert Projects.get_project(unrelated.id)
  end

  describe "list_projects/1" do
    test "sorts by priority, highest first, by default" do
      for priority <- [2, 9, 5], do: project_fixture(%{priority: priority})
      assert Enum.map(Projects.list_projects(), & &1.priority) == [9, 5, 2]
      assert Enum.map(Projects.list_projects(dir: :asc), & &1.priority) == [2, 5, 9]
    end

    test "sorts by first category ignoring case, with uncategorised projects last" do
      for categories <- [[], ["work", "Admin"], ["Home"]] do
        project_fixture(%{categories: categories})
      end

      list = fn opts -> Enum.map(Projects.list_projects(opts), & &1.categories) end
      assert list.(sort: :category) == [["Home"], ["work", "Admin"], []]
      assert list.(sort: :category, dir: :desc) == [["work", "Admin"], ["Home"], []]
    end

    test "changing a task moves its project to the front of the updated_at sort" do
      first = project_fixture()
      second = project_fixture()
      assert ids(sort: :updated_at) == [second.id, first.id]

      task = task_fixture(first)
      assert ids(sort: :updated_at) == [first.id, second.id]

      {:ok, _} = Projects.update_project(second, %{title: "Renamed"})
      assert ids(sort: :updated_at) == [second.id, first.id]

      {:ok, _} = Tasks.update_task(task, %{status: "done"})
      assert ids(sort: :updated_at) == [first.id, second.id]
    end

    test "an update without changes is not activity" do
      project = project_fixture()
      assert {:ok, same} = Projects.update_project(project, %{title: project.title})
      assert same.last_touched_at == project.last_touched_at
    end
  end

  defp ids(opts), do: opts |> Projects.list_projects() |> Enum.map(& &1.id)
end
