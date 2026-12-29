defmodule ProjectTracker.Router do
  @moduledoc """
  Serves the static UI at `/` and the JSON API under `/api`.
  """

  use Plug.Router
  use Plug.ErrorHandler

  alias ProjectTracker.JSON
  alias ProjectTracker.Projects
  alias ProjectTracker.Projects.Project
  alias ProjectTracker.Tasks
  alias ProjectTracker.Tasks.Task

  @max_id 9_223_372_036_854_775_807

  plug Plug.Static,
    at: "/",
    from: {:project_tracker, "priv/static"},
    only: ~w(index.html project.html common.js index.js project.js style.css)

  plug Plug.Logger, log: :debug
  plug :match
  plug Plug.Parsers, parsers: [:json], json_decoder: Jason
  plug :dispatch

  get "/" do
    page(conn, "index.html")
  end

  # The page itself loads the project and reports an unknown id.
  get "/projects/:_id" do
    page(conn, "project.html")
  end

  get "/api/projects" do
    params = conn.query_params

    with {:ok, sort} <- enum_param(params, "sort", ~w(priority category updated_at)),
         {:ok, dir} <- enum_param(params, "dir", ~w(asc desc)),
         {:ok, status} <- enum_param(params, "status", Project.statuses()),
         {:ok, min_priority} <- integer_param(params, "minPriority") do
      filters = [
        sort: sort && String.to_existing_atom(sort),
        dir: dir && String.to_existing_atom(dir),
        status: status,
        min_priority: min_priority
      ]

      projects = filters |> Keyword.reject(fn {_, v} -> is_nil(v) end) |> Projects.list_projects()
      json(conn, 200, %{projects: Enum.map(projects, &JSON.project/1)})
    else
      {:error, message} -> error(conn, 400, message)
    end
  end

  post "/api/projects" do
    respond(conn, 201, Projects.create_project(conn.body_params))
  end

  match "/api/projects" do
    method_not_allowed(conn, "GET, POST")
  end

  get "/api/projects/:id" do
    with_project(conn, id, fn project ->
      case enum_param(conn.query_params, "depth", ~w(0 1)) do
        {:ok, depth} ->
          sub_projects = if depth == "0", do: [], else: Projects.list_sub_projects(project)

          json(conn, 200, %{
            project: JSON.project(project),
            sub_projects: Enum.map(sub_projects, &JSON.project/1),
            tasks: project |> Tasks.list_tasks() |> Enum.map(&JSON.task/1)
          })

        {:error, message} ->
          error(conn, 400, message)
      end
    end)
  end

  patch "/api/projects/:id" do
    with_project(conn, id, fn project ->
      respond(conn, 200, Projects.update_project(project, conn.body_params))
    end)
  end

  delete "/api/projects/:id" do
    with_project(conn, id, fn project ->
      {:ok, _} = Projects.delete_project(project)
      send_resp(conn, 204, "")
    end)
  end

  match "/api/projects/:_id" do
    method_not_allowed(conn, "GET, PATCH, DELETE")
  end

  get "/api/projects/:id/tasks" do
    with_project(conn, id, fn project ->
      case enum_param(conn.query_params, "status", Task.statuses()) do
        {:ok, status} ->
          tasks = Tasks.list_tasks(project, status: status)
          json(conn, 200, %{tasks: Enum.map(tasks, &JSON.task/1)})

        {:error, message} ->
          error(conn, 400, message)
      end
    end)
  end

  post "/api/projects/:id/tasks" do
    with_project(conn, id, fn project ->
      respond(conn, 201, Tasks.create_task(project, conn.body_params))
    end)
  end

  match "/api/projects/:_id/tasks" do
    method_not_allowed(conn, "GET, POST")
  end

  patch "/api/tasks/:task_id" do
    with_task(conn, task_id, fn task ->
      respond(conn, 200, Tasks.update_task(task, conn.body_params))
    end)
  end

  delete "/api/tasks/:task_id" do
    with_task(conn, task_id, fn task ->
      {:ok, _} = Tasks.delete_task(task)
      send_resp(conn, 204, "")
    end)
  end

  match "/api/tasks/:_task_id" do
    method_not_allowed(conn, "PATCH, DELETE")
  end

  match _ do
    error(conn, 404, "Not found")
  end

  # Reached for malformed JSON (400), unsupported content types (415), oversized
  # bodies (413) and unexpected crashes (500).
  @impl Plug.ErrorHandler
  def handle_errors(conn, _assigns) do
    error(conn, conn.status, Plug.Conn.Status.reason_phrase(conn.status))
  end

  defp page(conn, file) do
    conn
    |> put_resp_content_type("text/html")
    |> send_file(200, Application.app_dir(:project_tracker, "priv/static/" <> file))
  end

  defp respond(conn, status, {:ok, %Project{} = project}),
    do: json(conn, status, %{project: JSON.project(project)})

  defp respond(conn, status, {:ok, %Task{} = task}),
    do: json(conn, status, %{task: JSON.task(task)})

  defp respond(conn, _status, {:error, %Ecto.Changeset{} = changeset}),
    do: error(conn, 422, JSON.error_message(changeset))

  defp with_project(conn, id, fun), do: with_record(conn, id, &Projects.get_project/1, fun)
  defp with_task(conn, id, fun), do: with_record(conn, id, &Tasks.get_task/1, fun)

  defp with_record(conn, id, fetch, fun) do
    with {id, ""} when id in 1..@max_id <- Integer.parse(id),
         record when record != nil <- fetch.(id) do
      fun.(record)
    else
      _ -> error(conn, 404, "Not found")
    end
  end

  defp enum_param(params, name, allowed) do
    value = params[name]

    if value == nil or value in allowed,
      do: {:ok, value},
      else: {:error, "#{name} must be one of: #{Enum.join(allowed, ", ")}"}
  end

  defp integer_param(params, name) do
    with value when is_binary(value) <- params[name],
         {integer, ""} when integer in -@max_id..@max_id <- Integer.parse(value) do
      {:ok, integer}
    else
      nil -> {:ok, nil}
      _ -> {:error, "#{name} must be an integer"}
    end
  end

  defp method_not_allowed(conn, allow) do
    conn |> put_resp_header("allow", allow) |> error(405, "Method not allowed")
  end

  defp error(conn, status, message), do: json(conn, status, %{error: message})

  defp json(conn, status, body) do
    conn |> put_resp_content_type("application/json") |> send_resp(status, Jason.encode!(body))
  end
end
