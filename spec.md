## spec.md  

### 1️⃣ Project Overview  
We are building a **single‑user personal project tracker** that runs in a Docker container, is reachable via Tailscale, and uses:

| Layer | Technology |
|-------|------------|
| **Backend** | Elixir + Plug + Cowboy, Ecto ORM, SQLite (file‑based) |
| **Frontend** | Static `.html` pages + vanilla JavaScript (`app.js`) |
| **Deployment** | Multi‑stage Docker image |

The app is access through Tailscale. The docker port is bound only to localhost and the tailscale port on the host. No local network access and no tailscale in the docker deployment

The **new requirement** adds:

1. **Project status** – each project can be **`active`**, **`on_hold`**, or **`completed`**.  
2. **One‑level sub‑projects only** – a project may have *sub‑projects*, but sub‑projects cannot themselves have children.  

All existing functionality (priority, category, tasks, basic CRUD) stays unchanged.

---

### 2️⃣ Data Model Changes  

| Table | New / Modified Columns |
|-------|------------------------|
| **projects** | `status :string` (default `"active"`; allowed values `"active"`, `"on_hold"`, `"completed"`). |
| **projects** | Add a **CHECK constraint** that enforces one‑level nesting: `parent_id` may be set **only** if the referenced parent has `parent_id IS NULL`. |
| **tasks** | No change. |

#### 2.1 Migration  

```elixir
defmodule ProjectTracker.Repo.Migrations.AddStatusAndDepthConstraintToProjects do
  use Ecto.Migration

  def change do
    alter table(:projects) do
      add :status, :text, default: "active", null: false
    end

    # Index for fast status filtering
    create index(:projects, [:status])

    # Enforce one‑level sub‑projects
    execute """
    CREATE TRIGGER enforce_one_level_subproject
    BEFORE INSERT OR UPDATE ON projects
    FOR EACH ROW
    WHEN (NEW.parent_id IS NOT NULL)
    BEGIN
      SELECT RAISE(ABORT, 'Sub‑projects may only attach to top‑level projects')
      FROM projects AS p
      WHERE p.id = NEW.parent_id AND p.parent_id IS NOT NULL;
    END;
    """
  end
end
```

*The trigger aborts any `INSERT` or `UPDATE` that would create a sub‑project whose parent already has a parent.*

---

### 3️⃣ Backend API Extensions  

| Method | Path | Description | Request Body (JSON) | Response |
|--------|------|-------------|---------------------|----------|
| **GET** | `/api/projects` | Add optional `status` filter (`?status=active|on_hold|completed`). | – | `{projects: [...]}` |
| **POST** | `/api/projects` | Accept `status` field; validate allowed values. | `{title, priority, category?, parent_id?, status?}` | `201` `{project: …}` |
| **PATCH** | `/api/projects/:id` | Allow changing `status`. | `{title?, priority?, category?, parent_id?, status?}` | `200` `{project: …}` |
| **GET** | `/api/projects/:id` | Return `status` in the payload (already covered by existing endpoint). | – | `{project: …}` |

All other endpoints (`tasks`) stay unchanged.

#### 3.1 Validation  

* In `Project.changeset/2` add:  

```elixir
|> validate_inclusion(:status, ["active", "on_hold", "completed"])
```

* In `Projects.update_project/2` and `create_project/1` the same changeset is used, so validation is automatic.

#### 3.2 Query Helpers  

Add optional `status` filter in `list_projects/1`:

```elixir
query =
  from p in Project,
    where: p.priority >= ^min_pr,
    where: ^(Map.has_key?(opts, :status) && p.status == ^opts.status),
    order_by: [{^dir, field(p, ^sort)}],
    preload: [:parent]
```

---

### 4️⃣ Front‑End Adjustments  

#### 4.1 UI – Project Card  

* Show a **status badge** (colored: green = active, orange = on‑hold, gray = completed).  
* Add a **dropdown** next to the title for quick status change.  

```html
<span class="status-badge" data-id="{{id}}">{{status}}</span>
<select class="status-select" data-id="{{id}}">
  <option value="active">Active</option>
  <option value="on_hold">On Hold</option>
  <option value="completed">Completed</option>
</select>
```

* When the user selects a new status, fire a `PATCH /api/projects/:id` with `{status: "new_value"}` and update the UI optimistically.

#### 4.2 Filter Controls  

* Extend the header filter bar with a **status dropdown**:

```html
<label>Status:
  <select id="statusFilter">
    <option value="">All</option>
    <option value="active">Active</option>
    <option value="on_hold">On Hold</option>
    <option value="completed">Completed</option>
  </select>
</label>
```

* Append `&status=${selected}` to the API call in `loadProjects()`.

#### 4.3 Sub‑Project Creation UI  

* In the “Add Project” modal (or prompt) add a **parent selector** that lists only *top‑level* projects (those with `parent_id = null`).  
* The backend will reject illegal nesting; the UI can also hide any project that already has a parent.

#### 4.4 JavaScript Changes (`app.js`)  

* Add `statusFilter` handling in `loadProjects()`.  
* Add an event listener for `.status-select` change → `PATCH`.  
* When rendering a project, include `status` in the HTML and set the appropriate badge color (e.g., via CSS classes `.status-active`, `.status-on_hold`, `.status-completed`).

---

### 5️⃣ Docker / Deployment  

No changes to the Dockerfile are required; the migration will run automatically on container start (the same command that runs all migrations).  

**Note:** If you change the SQLite file location, keep the same volume (`tracker-data`) – data persists across restarts.

---

### 6️⃣ Testing (Manual & Automated)  

| Test | Goal |
|------|------|
| **Unit** (`ProjectTracker.Projects`) | Verify `create_project/1` rejects a sub‑project whose parent already has a parent; verify status defaults to `"active"` and validates allowed values. |
| **Integration** (API) | `GET /api/projects?status=completed` returns only completed projects. `PATCH /api/projects/:id` updates status and persists. |
| **UI** (manual) | Status badge reflects backend value; changing status via dropdown updates the badge instantly; sub‑project creation only offers top‑level parents. |
| **End‑to‑End** (optional) | Spin up the Docker compose stack, create a hierarchy, attempt illegal nesting → 400 error, verify UI shows an alert. |

Add a test file `test/project_tracker/projects_test.exs` with the relevant cases.

---

### 7️⃣ Migration & Roll‑back Plan  

1. **Deploy new image** (Docker will start the container).  
2. Migration runs automatically; if it fails, container exits with an error – you can roll back by redeploying the previous image.  
3. Data loss is **unlikely** because the migration only adds a column with a default value and a trigger; existing rows get `"active"` automatically.  

---

### 8️⃣ Summary of Deliverables  

| Area | File(s) to modify / add |
|------|--------------------------|
| **Schema** | `lib/project_tracker/projects/project.ex` (add `:status` field & validation) |
| **Migrations** | New migration file `priv/repo/migrations/*_add_status_and_depth_constraint_to_projects.exs` |
| **Context** | `lib/project_tracker/projects/projects.ex` (status filter in `list_projects/1`) |
| **Router** | `lib/project_tracker/router.ex` (handle `status` query param, allow `status` in create/patch) |
| **Frontend HTML** | `priv/static/index.html` (status badge, status filter, parent selector) |
| **Frontend JS** | `priv/static/app.js` (loadProjects status param, status‑select listener, UI rendering) |
| **CSS** (optional) | Add classes for badge colors (`.status-active`, `.status-on_hold`, `.status-completed`) |
| **Tests** | `test/project_tracker/projects_test.exs` (new unit/integration tests) |
| **Documentation** | Update README with new status field and sub‑project rule. |


