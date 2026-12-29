```
You are a software engineer tasked with extending an existing Elixir + Plug project‑tracker application.

The repository layout is:

- mix.exs, config/, lib/project_tracker/
  - application.ex
  - repo.ex
  - router.ex
  - projects/
      - project.ex
      - projects.ex
  - tasks/
      - task.ex
      - tasks.ex
- priv/repo/migrations/ (existing migrations)
- priv/static/
  - index.html
  - app.js
- Dockerfile (multi‑stage)
- tailscale-compose.yml

Current functionality:
* Projects have title, category, priority (1‑10), optional parent_id (sub‑project), timestamps.
* Tasks belong to a project.
* Simple CRUD API under /api/*.
* Front‑end lists projects, filters by priority, can add tasks, toggle task status.
* Docker container runs the server and a Tailscale side‑car.

**New requirements** (see spec.md for full description):
1. Add a `status` column to the `projects` table. Allowed values: `"active"`, `"on_hold"`, `"completed"`. Default `"active"`.
2. Enforce *one‑level* sub‑project nesting: a project may have sub‑projects, but a sub‑project cannot itself have children.
3. Expose the status field through the API (create, patch, list, filter).
4. Update the front‑end to display a status badge, allow changing status via a dropdown, and add a global status filter control.
5. Add a parent selector that only lists top‑level projects when creating a sub‑project.
6. Add unit/integration tests for the new behavior.
7. Ensure the Docker image runs the new migration automatically (no code change needed beyond the migration file).

**Your task** is to generate **all code changes** needed to satisfy the above, including:

- A new migration file implementing the column addition and the trigger enforcing one‑level depth.
- Updates to `ProjectTracker.Projects.Project` schema and changeset (add `status`, validation).
- Updates to `ProjectTracker.Projects` context: status filter in `list_projects/1`.
- Updates to `ProjectTracker.Router` to accept `status` query param on GET, and to permit `status` in POST/PATCH bodies.
- Front‑end changes:
  * `index.html` – add status badge markup, status filter dropdown, parent selector UI.
  * `app.js` – modify `loadProjects` to include status filter, add listener for `.status-select`, render status badge with appropriate CSS class, populate parent selector with only top‑level projects.
  * Add minimal CSS classes for badge colors.
- Add a test file `test/project_tracker/projects_test.exs` covering:
  * Creating a project with default status.
  * Rejecting an illegal sub‑project nesting.
  * Filtering by status via API.
  * Updating status.
- Update `README.md` (if present) with a brief note about the new field and rule.
- Ensure the Dockerfile does **not** need modification (migration runs automatically).

**Constraints & style guidelines**:
* Follow existing code style (snake_case, Ecto conventions, Plug routing pattern).
* Use `Jason` for JSON encoding/decoding (already in the project).
* Keep the trigger SQL as shown in the spec (abort with a clear message).
* Do not introduce any new dependencies.
* All new files must be added to the appropriate directories so `mix test` and `docker compose up -d` succeed.
* Write tests using `ExUnit` and `ProjectTracker.Repo` with the sandbox mode.

**Output format**:  
Provide a **patch** (diff) for each modified file, prefixed with the file path, e.g.:

```
--- a/lib/project_tracker/projects/project.ex
+++ b/lib/project_tracker/projects/project.ex
@@
...
```

Also include the **full content** of any new file (migration, test, CSS snippet).  
At the end, output a short **summary** of the steps a developer should run to verify the changes:

```
# Commands
mix deps.get
mix ecto.migrate
mix test
docker compose build && docker compose up -d
```

Proceed to generate the patches. 
```