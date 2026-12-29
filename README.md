# Idea Manager

A single-user web app for keeping track of ideas and projects, their sub-projects
and tasks. It runs in one Docker container, stores everything in a SQLite file, and is
reachable only from the machine it runs on.

```
 Browser ── http://localhost:4000
    │
    │  host port, published on 127.0.0.1 only
    ▼
┌─ Docker container ────────────────────────────┐
│  Plug + Cowboy                                │
│    /      static UI (HTML, CSS, vanilla JS)   │
│    /api   JSON API ── Ecto ── SQLite          │
└──────────────────────────────────│────────────┘
                                   ▼
             volume tracker-data: /data/project_tracker.db
```

## Run

```sh
docker compose build && docker compose up -d
```

Open <http://localhost:4000>. Migrations run automatically at startup.

The app starts again after a reboot, as long as Docker itself starts at boot.
`docker compose down` stops the app and keeps your data. Adding `-v` deletes the
data too.

To reach it from other devices, forward the port with a VPN running on the host.
With Tailscale:

```sh
tailscale serve --bg --https=4000 4000
```

This serves the app at `https://<machine>.<tailnet>.ts.net:4000`, to your tailnet
only. Keep `--https=4000`: without it, Tailscale uses port 443 and replaces
whatever is already served there.

The app has no login, so anyone who can reach it can change everything. Do not
put it on a public network. The API sends no CORS headers, so browsers do not let
other websites use it.

## Pages

- `/` lists all projects, with a selector to show one category.
- `/projects/:id` is one project: edit or delete it, and manage its tasks and
  sub-projects.

## Rules

- **Nesting is one level deep.** A sub-project cannot have sub-projects, and a
  project that has sub-projects cannot be given a parent. Both the app and
  SQLite triggers enforce this.
- **Project status** is `active` (default), `on_hold` or `completed`.
- **Categories** are optional, and a project can have several.
- **Priority** is 1 to 10, where 10 is the highest.
- **Last touched** changes when a project or any of its tasks changes.

## API

Requests and responses are JSON. Errors look like `{"error": "message"}`.

| Method | Path | Purpose | Success |
|--------|------|---------|---------|
| GET | `/api/projects` | List projects. Query: `sort` (`priority`, `category`, `updated_at`), `dir` (`asc`, `desc`), `minPriority`, `status` | `200 {projects}` |
| POST | `/api/projects` | Create: `title`, `priority`, optional `categories` (list of names), `parent_id`, `status` | `201 {project}` |
| GET | `/api/projects/:id` | One project with its sub-projects and tasks. Query: `depth` (`0` leaves out sub-projects) | `200 {project, sub_projects, tasks}` |
| PATCH | `/api/projects/:id` | Update any of the fields above | `200 {project}` |
| DELETE | `/api/projects/:id` | Delete, including sub-projects and tasks | `204` |
| GET | `/api/projects/:id/tasks` | List tasks. Query: `status` (`todo`, `in_progress`, `done`) | `200 {tasks}` |
| POST | `/api/projects/:id/tasks` | Create: `description` | `201 {task}` |
| PATCH | `/api/tasks/:task_id` | Update `description` or `status` | `200 {task}` |
| DELETE | `/api/tasks/:task_id` | Delete | `204` |

`category` sorts by a project's first category. Without `dir` it sorts ascending
and the others descending.

Error statuses: `400` malformed JSON or query parameter, `404` not found, `405`
wrong method, `415` body is not JSON, `422` validation failed.

## Develop

With Elixir 1.16 on OTP 26 (the versions in the Docker image):

```sh
mix deps.get
mix ecto.migrate
mix run --no-halt   # http://localhost:4000
mix test
```

Or run the tests without installing Elixir:

```sh
docker build --target test -t tracker-test . && docker run --rm tracker-test
```
