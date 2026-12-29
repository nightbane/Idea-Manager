
```
You are a full‑stack software engineer. Your job is to create a **complete, production‑ready codebase** for the “Project Tracker” web app described in the attached `spec.md`. The repository does not exist yet – you must generate **all files** (Elixir source, migrations, static HTML/JS, Dockerfile, docker‑compose.yml, README, tests, etc.) so that a developer can:

1. Run `docker compose build && docker compose up -d` and have the service listening on **127.0.0.1:4000** (the host can expose it via Tailscale or any VPN).  
2. Open `http://localhost:4000` in a browser and see the UI.  
3. Use the UI to create projects, sub‑projects (only one level deep), tasks, change status, filter/sort, etc.  
4. Run `mix test` inside the container (or locally) and see all tests pass.

### Requirements (must be satisfied)

* **Backend** – Elixir ≥ 1.16, Plug + Cowboy, Ecto with the `ecto_sqlite3` adapter.  
* **Database** – SQLite file stored under a Docker volume (`/data/project_tracker.db`). Implement the schema and the depth‑constraint trigger exactly as described in `spec.md`.  
* **API** – All endpoints under `/api/` must follow the table in `spec.md`, return JSON, include proper CORS headers, and use appropriate HTTP status codes. Validation rules (priority range, status enum, one‑level nesting) must be enforced both in Ecto changesets and the SQLite trigger.  
* **Frontend** – Several static HTML pages plus a JS files. Use only vanilla JavaScript and the Fetch API. Implement:
  * Header with priority slider, status filter dropdown, sort selector.  
  * Project cards with priority badge, status badge, title, category, “Add Sub‑project”, “Add Task”, “Toggle Tasks”.  
  * Inline status‑change dropdown that PATCHes the project.  
  * Parent selector when creating a sub‑project (lists only top‑level projects).  
  * Minimal CSS for badge colors (green = active, orange = on_hold, gray = completed).  
* **Docker** – Multi‑stage build:
  * Stage 1: `elixir:1.16-alpine` → compile the release.  
  * Stage 2: `alpine:3.20` → copy the release, install `sqlite-libs` and `libstdc++`.  
  * Container must run migrations automatically before starting the server.  
  * Expose only `127.0.0.1:4000` (see `docker-compose.yml` example in the spec).  
* **Testing** – Provide `ExUnit` tests covering the four mandatory cases listed in the spec (default status, depth constraint, status filter, status update). Tests must run with the default `mix test` command.  
* **Documentation** – A `README.md` with build/run instructions, UI URL, brief API description, and a note about the one‑level sub‑project rule.  

### Constraints & Style Guidelines  

* **No new dependencies** beyond what is already listed in the spec (`plug_cowboy`, `jason`, `ecto_sql`, `ecto_sqlite3`).  
* Follow standard Elixir conventions (snake_case, module naming, `mix format`).  
* All JSON keys must be **snake_case** (e.g., `last_touched_at`).  
* The SQLite trigger must use the exact SQL shown in the spec (abort with message *“Sub‑projects may only attach to top‑level projects”*).  
* Do **not** expose any additional ports or network interfaces.  
* The Dockerfile must be **multi‑stage** and **as small as possible** (≈ 30 MB runtime).  
* The front‑end must be a **single static page**; do not use a bundler, React, Vue, etc.  
* All code must be **self‑contained** – a developer should be able to clone the repo, run the two commands below, and have a working app.  

### Output Format  

Provide **git‑style patches** for every file you create or modify. For each new file, include the full content. Use the following header format for each file:

```
--- /dev/null
+++ b/<path/to/file>
@@
<file contents>
```

For modified existing files (if any), use the classic diff header:

```
--- a/<path/to/file>
+++ b/<path/to/file>
@@
<diff hunks>
```

After all patches, include a **short “Next steps”** block that a developer can copy‑paste to verify the implementation, e.g.:

```
# Verify
mix deps.get
mix ecto.migrate
mix test
docker compose build && docker compose up -d   # binds to 127.0.0.1:4000
```

### Deliverable  

Generate the full set of patches and the “Next steps” block in a single response. Do not include any explanatory prose outside the required sections. The response must be ready for a developer to apply (e.g., using `git apply`) and then run the verification commands.  

Proceed to generate the complete codebase. 
```
