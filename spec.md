## spec.md  

### 1️⃣ High‑level Goal  

Create a **single‑user “Project Tracker” web app** that runs inside a Docker container and is reachable **only via `localhost`** on the host machine (the host may expose the port through Tailscale or any other VPN, but the container itself must **not** listen on any external interface).  

The app must let the user:

* Define **projects** with:
  * `title` (string, required)  
  * `priority` (integer 1‑10)  
  * optional `category` (string)  
  * optional **parent project** – **only one level of nesting** is allowed (a sub‑project cannot have its own children).  
  * **status** – one of `active`, `on_hold`, `completed` (default `active`).  
* Add **tasks** (simple string description) that belong to a project.  
* View a list of projects, filter/sort them, and see the tasks belonging to each project.  
* Change a project’s status, add sub‑projects, and mark tasks as done.  

All data is persisted locally in a **SQLite** file (via Ecto). The UI is a **single static HTML page** with **vanilla JavaScript**; no front‑end framework is required.

### 2️⃣ Technology Stack  

| Layer | Technology |
|-------|------------|
| **Backend** | Elixir ≥ 1.16, Plug + Cowboy, Ecto + SQLite (`ecto_sqlite3` adapter) |
| **Frontend** | serveral `.html` + `.js` (vanilla JS, fetch API) |
| **Containerisation** | Multi‑stage Docker build (Elixir build → minimal Alpine runtime). Container runs on port 4000 bound to `127.0.0.1`. |
| **Optional host‑side VPN** | Tailscale (or any other VPN) runs on the host, not inside Docker. |

### 3️⃣ Database Schema  

| Table | Columns | Description |
|-------|---------|-------------|
| **projects** | `id PK` (auto), `title TEXT NOT NULL`, `priority INTEGER NOT NULL CHECK (priority BETWEEN 1 AND 10)`, `category TEXT`, `parent_id INTEGER NULL REFERENCES projects(id) ON DELETE CASCADE`, `status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active','on_hold','completed'))`, `last_touched_at UTC DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP`, `inserted_at`, `updated_at` | Represents a project. `parent_id` enables a **single‑level** hierarchy. |
| **tasks** | `id PK`, `project_id INTEGER NOT NULL REFERENCES projects(id) ON DELETE CASCADE`, `description TEXT NOT NULL`, `status TEXT NOT NULL DEFAULT 'todo' CHECK (status IN ('todo','in_progress','done'))`, `inserted_at`, `updated_at` | One‑line tasks belonging to a project. |
| **settings** (optional) | `key TEXT PK`, `value TEXT` | Simple key/value store for UI preferences (e.g., default priority filter). |

#### 3.1 Depth‑constraint trigger  

A SQLite trigger must **reject** any `INSERT` or `UPDATE` that would create a sub‑project whose parent already has a parent:

```sql
CREATE TRIGGER enforce_one_level_subproject
BEFORE INSERT OR UPDATE ON projects
FOR EACH ROW
WHEN (NEW.parent_id IS NOT NULL)
BEGIN
  SELECT RAISE(ABORT, 'Sub‑projects may only attach to top‑level projects')
  FROM projects AS p
  WHERE p.id = NEW.parent_id AND p.parent_id IS NOT NULL;
END;
```

### 4️⃣ API Specification  

All endpoints live under `/api/` and exchange **JSON** (`application/json`). CORS headers are permissive because the UI is served from the same origin.

| Method | Path | Purpose | Request Body | Response |
|--------|------|---------|--------------|----------|
| **GET** | `/api/projects` | List projects. Supports optional query parameters: `sort` (`priority` | `category` | `updated_at`), `dir` (`asc` | `desc`), `minPriority` (int), `status` (`active` | `on_hold` | `completed`). | – | `{projects: [{id,…}]}` |
| **POST** | `/api/projects` | Create a project. Accepts `title`, `priority`, optional `category`, optional `parent_id`, optional `status`. | JSON | `201` `{project: {...}}` |
| **GET** | `/api/projects/:id` | Retrieve a single project, including its immediate sub‑projects and tasks. Supports optional `depth` (0 = no sub‑projects, 1 = one level). | – | `{project: {...}, sub_projects: [...], tasks: [...]}` |
| **PATCH** | `/api/projects/:id` | Update any mutable fields (`title`, `priority`, `category`, `parent_id`, `status`). | JSON | `200` `{project: {...}}` |
| **DELETE** | `/api/projects/:id` | Delete a project (cascades to its sub‑projects and tasks). | – | `204 No Content` |
| **GET** | `/api/projects/:id/tasks` | List tasks belonging to a project. Supports optional `status` filter. | – | `{tasks: [{...}]}` |
| **POST** | `/api/projects/:id/tasks` | Add a new task to a project (`description`). | JSON | `201` `{task: {...}}` |
| **PATCH** | `/api/tasks/:task_id` | Update a task (`description`, `status`). | JSON | `200` `{task: {...}}` |
| **DELETE** | `/api/tasks/:task_id` | Delete a task. | – | `204` |

All other HTTP verbs return `405 Method Not Allowed`. Errors return `{error: "message"}` with appropriate status codes.

### 5️⃣ Front‑End UI Requirements  

1. **Header bar** with:
   * **Priority filter slider** (1‑10) – updates project list in real time.  
   * **Status filter dropdown** (All / Active / On Hold / Completed).  
   * **Sort selector** (Priority, Category, Last touched).  

2. **Project list** – each project displayed as a card:
   * **Priority badge** (color‑coded).  
   * **Status badge** (green = active, orange = on‑hold, gray = completed).  
   * **Title** and optional **category**.  
   * **Buttons**: “Add Sub‑project”, “Add Task”, “Toggle Tasks”.  
   * **Status dropdown** inside the card to change status instantly (PATCH request).  

3. **Task list** (collapsed/expandable per project):
   * Checkbox to toggle task status (`todo` ↔ `done`).  
   * Inline edit on double‑click (optional, not required for MVP).  

4. **Modals / prompts**:
   * “Create Project” modal includes fields for title, priority, category, optional parent selector (only shows top‑level projects), optional status dropdown (default active).  
   * “Create Task” prompt (simple `prompt()` is acceptable for MVP).  

5. **Styling** – minimal CSS, responsive layout, badge colors as defined in the spec. No external CSS framework required.

### 6️⃣ Docker & Deployment  

* **Dockerfile** – multi‑stage build:
  1. **Builder stage** (`elixir:1.16-alpine`) installs deps, compiles the release.
  2. **Runtime stage** (`alpine:3.20`) copies the release, installs only `sqlite-libs` and `libstdc++`.  
  3. **Entrypoint** runs migrations (`mix ecto.migrate`) and then starts the release (`bin/project_tracker start`).  

* **Port binding** – the container must expose **only** `127.0.0.1:4000` (host side). In `docker‑compose.yml`:

```yaml
services:
  tracker:
    build: .
    ports:
      - "127.0.0.1:4000:4000"
    volumes:
      - tracker-data:/data   # persists the SQLite file
    environment:
      - DATABASE_PATH=/data/project_tracker.db
volumes:
  tracker-data:
```

* The host will run Tailscale (or another VPN) and forward the local port `4000` to the remote device. No Tailscale inside the container.

### 7️⃣ Testing  

* **Unit tests** (`test/project_tracker/*_test.exs`) using `ExUnit` and the sandboxed `Repo`. Required test cases:
  1. Creating a project without a status sets it to `"active"`.  
  2. Attempting to create a sub‑project whose parent already has a parent **fails** (returns error).  
  3. API `GET /api/projects?status=completed` returns only completed projects.  
  4. Updating a project’s status via `PATCH` persists the change.  
  5. Deleting a project cascades to its sub‑projects and tasks.  

* **Integration tests** can be simple `Plug.Test` requests against the router.

### 8️⃣ Documentation  

* **README.md** – should contain:
  * Project description and architecture diagram.  
  * Build/run instructions (`docker compose build && docker compose up -d`).  
  * How to access the UI (`http://localhost:4000`).  
  * Note about the one‑level sub‑project rule and status field.  

* **API documentation** – a short markdown table (as in Section 4) included in the README.

### 9️⃣ Deliverables  

| Item | Path / Description |
|------|--------------------|
| **Elixir app** | `mix.exs`, `config/config.exs`, `lib/project_tracker/application.ex`, `lib/project_tracker/repo.ex`, `lib/project_tracker/router.ex`, `lib/project_tracker/projects/project.ex`, `lib/project_tracker/projects/projects.ex`, `lib/project_tracker/tasks/task.ex`, `lib/project_tracker/tasks/tasks.ex` |
| **Migrations** | `priv/repo/migrations/2024xxxxxx_create_projects.exs`, `priv/repo/migrations/2024xxxxxx_create_tasks.exs`, `priv/repo/migrations/2024xxxxxx_add_status_and_depth_constraint_to_projects.exs` |
| **Static UI** | `priv/static/index.html`, `priv/static/app.js`, optional `priv/static/style.css` |
| **Docker** | `Dockerfile`, `docker-compose.yml` |
| **Tests** | `test/project_tracker/projects_test.exs`, `test/project_tracker/router_test.exs` (optional) |
| **Docs** | `README.md` |
| **Gitignore** | standard Elixir + Docker ignores (`_build/`, `deps/`, `*.beam`, `priv/repo/*.db`) |

All code must compile with `mix test` and the Docker image must start without errors, automatically running migrations and serving the UI on `http://localhost:4000`.

