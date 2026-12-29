defmodule ProjectTracker.RouterTest do
  use ProjectTracker.DataCase

  import Plug.Conn
  import Plug.Test

  alias ProjectTracker.Router

  defp request(method, path, body \\ nil) do
    conn = conn(method, path, body && Jason.encode!(body))
    conn = if body, do: put_req_header(conn, "content-type", "application/json"), else: conn
    conn = Router.call(conn, Router.init([]))
    {conn.status, conn.resp_body != "" && Jason.decode!(conn.resp_body)}
  end

  describe "projects" do
    test "POST creates a project" do
      assert {201, %{"project" => project}} =
               request(:post, "/api/projects", %{
                 title: "New",
                 priority: 7,
                 categories: ["Home", "Work"]
               })

      assert %{"title" => "New", "priority" => 7, "categories" => ["Home", "Work"]} = project
      assert %{"status" => "active", "parent_id" => nil} = project
      assert is_binary(project["last_touched_at"])
    end

    test "POST reports validation errors" do
      assert {422, %{"error" => error}} = request(:post, "/api/projects", %{priority: 11})
      assert error =~ "title can't be blank"
      assert error =~ "priority must be less than or equal to 10"
    end

    test "POST rejects a second level of nesting" do
      child = project_fixture(%{parent_id: project_fixture().id})

      assert {422, %{"error" => error}} =
               request(:post, "/api/projects", %{title: "x", priority: 1, parent_id: child.id})

      assert error == Projects.depth_error()
    end

    test "GET ?status= returns only matching projects" do
      project_fixture()
      project_fixture(%{status: "on_hold"})
      done = project_fixture(%{status: "completed"})

      assert {200, %{"projects" => [project]}} = request(:get, "/api/projects?status=completed")
      assert project["id"] == done.id
    end

    test "GET ?minPriority= combines with sort and dir" do
      for priority <- [3, 8, 6], do: project_fixture(%{priority: priority})

      assert {200, %{"projects" => projects}} =
               request(:get, "/api/projects?minPriority=6&sort=priority&dir=asc")

      assert Enum.map(projects, & &1["priority"]) == [6, 8]
    end

    test "GET rejects invalid query parameters" do
      for query <- ["sort=title", "dir=up", "status=paused", "minPriority=high", "sort[]=x"] do
        assert {400, %{"error" => _}} = request(:get, "/api/projects?" <> query)
      end
    end

    test "GET /:id includes sub-projects and tasks" do
      parent = project_fixture()
      child = project_fixture(%{parent_id: parent.id})
      task = task_fixture(parent)

      assert {200, body} = request(:get, "/api/projects/#{parent.id}")
      assert body["project"]["id"] == parent.id
      assert Enum.map(body["sub_projects"], & &1["id"]) == [child.id]
      assert Enum.map(body["tasks"], & &1["id"]) == [task.id]

      assert {200, %{"sub_projects" => []}} = request(:get, "/api/projects/#{parent.id}?depth=0")
      assert {400, _} = request(:get, "/api/projects/#{parent.id}?depth=2")
    end

    test "PATCH persists a status change" do
      project = project_fixture()

      assert {200, %{"project" => %{"status" => "on_hold"}}} =
               request(:patch, "/api/projects/#{project.id}", %{status: "on_hold"})

      assert Projects.get_project(project.id).status == "on_hold"
      assert {422, _} = request(:patch, "/api/projects/#{project.id}", %{status: nil})
    end

    test "DELETE removes a project" do
      project = project_fixture()
      assert {204, false} = request(:delete, "/api/projects/#{project.id}")
      assert {404, _} = request(:get, "/api/projects/#{project.id}")
    end
  end

  describe "tasks" do
    test "can be created, listed, filtered, updated and deleted" do
      project = project_fixture()
      path = "/api/projects/#{project.id}/tasks"

      assert {201, %{"task" => task}} = request(:post, path, %{description: "Write tests"})
      assert %{"status" => "todo", "description" => "Write tests"} = task

      assert {200, %{"task" => %{"status" => "done"}}} =
               request(:patch, "/api/tasks/#{task["id"]}", %{status: "done"})

      assert {200, %{"tasks" => [_]}} = request(:get, path)
      assert {200, %{"tasks" => [_]}} = request(:get, path <> "?status=done")
      assert {200, %{"tasks" => []}} = request(:get, path <> "?status=todo")
      assert {400, _} = request(:get, path <> "?status=nope")

      assert {204, false} = request(:delete, "/api/tasks/#{task["id"]}")
      assert {200, %{"tasks" => []}} = request(:get, path)
    end

    test "are validated" do
      project = project_fixture()
      task = task_fixture(project)

      assert {422, _} = request(:post, "/api/projects/#{project.id}/tasks", %{description: ""})
      assert {422, _} = request(:patch, "/api/tasks/#{task.id}", %{status: "nope"})
    end
  end

  describe "errors" do
    test "unknown ids and paths return 404" do
      for path <- ~w(/api/projects/0 /api/projects/abc /api/projects/99999999999999999999
                     /api/projects/999999/tasks /api/nope /nope) do
        assert {404, %{"error" => _}} = request(:get, path)
      end

      assert {404, _} = request(:patch, "/api/tasks/999999", %{status: "done"})
    end

    test "unsupported methods return 405" do
      for path <- ~w(/api/projects /api/projects/1 /api/projects/1/tasks /api/tasks/1) do
        assert {405, %{"error" => _}} = request(:put, path, %{})
      end
    end

    test "malformed JSON returns 400 as JSON" do
      conn =
        conn(:post, "/api/projects", "{nope")
        |> put_req_header("content-type", "application/json")

      # Plug.ErrorHandler re-raises after responding.
      assert_raise Plug.Parsers.ParseError, fn -> Router.call(conn, Router.init([])) end

      assert {400, _headers, body} = sent_resp(conn)
      assert Jason.decode!(body) == %{"error" => "Bad Request"}
    end
  end

  test "other sites are not granted access to the API" do
    for {method, status} <- [get: 200, options: 405] do
      conn =
        conn(method, "/api/projects")
        |> put_req_header("origin", "https://example.com")
        |> Router.call(Router.init([]))

      assert conn.status == status
      assert get_resp_header(conn, "access-control-allow-origin") == []
    end
  end

  test "serves the UI" do
    for path <- ~w(/ /projects/1 /common.js /index.js /project.js /style.css) do
      assert %{status: 200} = conn(:get, path) |> Router.call(Router.init([]))
    end

    conn = conn(:get, "/") |> Router.call(Router.init([]))
    assert ["text/html" <> _] = get_resp_header(conn, "content-type")
  end
end
