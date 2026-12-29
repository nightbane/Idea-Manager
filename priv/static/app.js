"use strict";

const STATUS_LABELS = { active: "Active", on_hold: "On Hold", completed: "Completed" };

const $ = (id) => document.getElementById(id);

// Projects whose task list is open. Kept here because cards are rebuilt on refresh.
const expanded = new Set();
let allProjects = [];
let editing = null; // the project open in the dialog, or null when creating
let latestRefresh = 0;

// --- API ---------------------------------------------------------------

async function api(method, path, body) {
  const options = { method };
  if (body) {
    options.headers = { "content-type": "application/json" };
    options.body = JSON.stringify(body);
  }

  let response;
  try {
    response = await fetch(`/api${path}`, options);
  } catch {
    throw new Error("Could not reach the server.");
  }

  const data = await response.json().catch(() => ({}));
  if (!response.ok) throw new Error(data.error || `Request failed (${response.status})`);
  return data;
}

function showError(element, message) {
  element.textContent = message || "";
  element.hidden = !message;
}

// Runs a change, then redraws. The redraw also happens after a failure, so
// controls go back to what is really saved.
async function change(action) {
  let message = "";
  try {
    await action();
  } catch (error) {
    message = error.message;
  }
  await refresh();
  if (message) showError($("error"), message);
}

// --- Rendering ---------------------------------------------------------

function el(tag, props = {}, ...children) {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...children);
  return node;
}

async function refresh() {
  const ticket = ++latestRefresh;
  const query = new URLSearchParams({
    sort: $("sort").value,
    minPriority: $("priority-filter").value,
  });
  if ($("status-filter").value) query.set("status", $("status-filter").value);

  try {
    // The unfiltered list supplies parent names and the parent selector.
    const [filtered, all] = await Promise.all([
      api("GET", `/projects?${query}`),
      api("GET", "/projects"),
    ]);

    const open = filtered.projects.filter((project) => expanded.has(project.id));
    const tasks = new Map(
      await Promise.all(
        open.map(async ({ id }) => [id, (await api("GET", `/projects/${id}/tasks`)).tasks]),
      ),
    );

    if (ticket !== latestRefresh) return; // a newer refresh has started

    allProjects = all.projects;
    render(filtered.projects, tasks);
    showError($("error"), "");
  } catch (error) {
    if (ticket === latestRefresh) showError($("error"), error.message);
  }
}

function render(projects, tasks) {
  const visible = new Set(projects.map((project) => project.id));
  const nodes = [];

  for (const project of projects) {
    // Shown under its parent below, unless the filters hide that parent.
    if (visible.has(project.parent_id)) continue;

    nodes.push(projectCard(project, tasks.get(project.id), project.parent_id !== null));

    const children = projects.filter((child) => child.parent_id === project.id);
    if (children.length) {
      const cards = children.map((child) => projectCard(child, tasks.get(child.id), false));
      nodes.push(el("div", { className: "sub-projects" }, ...cards));
    }
  }

  // Rebuilding the cards would otherwise drop keyboard focus.
  const focusKey = document.activeElement?.dataset?.key;
  $("projects").replaceChildren(...nodes);
  if (focusKey) document.querySelector(`[data-key="${focusKey}"]`)?.focus();

  $("empty").hidden = projects.length > 0;
  $("empty").textContent = allProjects.length
    ? "No projects match these filters."
    : "No projects yet. Create one to get started.";
}

function projectCard(project, tasks, showParent) {
  const { id, title, priority, category, status } = project;
  const level = priority >= 8 ? "high" : priority >= 4 ? "medium" : "low";

  const head = el(
    "div",
    { className: "card-head" },
    el("span", { className: `badge priority-${level}` }, `Priority ${priority}`),
    el("span", { className: `badge status-${status}` }, STATUS_LABELS[status]),
    el("h2", {}, title),
  );
  if (category) head.append(el("span", { className: "meta" }, category));
  if (showParent) {
    const parent = allProjects.find((other) => other.id === project.parent_id);
    if (parent) head.append(el("span", { className: "meta" }, `Part of ${parent.title}`));
  }

  const statusSelect = el(
    "select",
    { onchange: () => change(() => api("PATCH", `/projects/${id}`, { status: statusSelect.value })) },
    ...Object.entries(STATUS_LABELS).map(([value, label]) =>
      el("option", { value, selected: value === status }, label),
    ),
  );
  statusSelect.dataset.key = `status-${id}`;
  statusSelect.setAttribute("aria-label", `Status of ${title}`);

  const toggle = button("Toggle Tasks", `toggle-${id}`, () => {
    if (!expanded.delete(id)) expanded.add(id);
    refresh();
  });
  toggle.setAttribute("aria-expanded", String(Boolean(tasks)));

  const actions = el("div", { className: "actions" }, statusSelect);
  if (project.parent_id === null) {
    actions.append(button("Add Sub-project", `sub-${id}`, () => openProjectDialog({ parentId: id })));
  }
  actions.append(
    button("Add Task", `task-${id}`, () => addTask(project)),
    toggle,
    button("Edit", `edit-${id}`, () => openProjectDialog({ project })),
    button("Delete", `delete-${id}`, () => deleteProject(project), "danger"),
  );

  const card = el("article", { className: "card" }, head, actions);
  if (tasks) card.append(taskList(tasks));
  return card;
}

function button(label, key, onclick, className = "") {
  const node = el("button", { type: "button", onclick, className }, label);
  node.dataset.key = key;
  return node;
}

function taskList(tasks) {
  if (!tasks.length) {
    return el("ul", { className: "tasks" }, el("li", { className: "meta" }, "No tasks yet."));
  }

  return el(
    "ul",
    { className: "tasks" },
    ...tasks.map((task) => {
      const done = task.status === "done";
      const checkbox = el("input", {
        type: "checkbox",
        checked: done,
        onchange: () =>
          change(() =>
            api("PATCH", `/tasks/${task.id}`, { status: checkbox.checked ? "done" : "todo" }),
          ),
      });
      checkbox.dataset.key = `check-${task.id}`;
      const text = el("span", { className: done ? "done" : "" }, task.description);
      const edit = button("Edit", `edit-task-${task.id}`, () => editTask(task));
      const remove = button("Delete", `delete-task-${task.id}`, () => deleteTask(task), "danger");
      edit.setAttribute("aria-label", `Edit task ${task.description}`);
      remove.setAttribute("aria-label", `Delete task ${task.description}`);
      return el("li", {}, el("label", {}, checkbox, text), edit, remove);
    }),
  );
}

// --- Creating, editing and deleting ----------------------------------------------------------

function addTask(project) {
  const description = prompt(`New task for “${project.title}”`)?.trim();
  if (!description) return;

  expanded.add(project.id);
  change(() => api("POST", `/projects/${project.id}/tasks`, { description }));
}

function editTask(task) {
  const description = prompt("Edit task", task.description)?.trim();
  if (!description || description === task.description) return;

  change(() => api("PATCH", `/tasks/${task.id}`, { description }));
}

function deleteTask(task) {
  if (confirm(`Delete the task “${task.description}”?`)) {
    change(() => api("DELETE", `/tasks/${task.id}`));
  }
}

function deleteProject({ id, title }) {
  const count = allProjects.filter((project) => project.parent_id === id).length;
  const contents = count
    ? `its tasks and ${count} sub-project${count === 1 ? "" : "s"}`
    : "its tasks";
  if (confirm(`Delete “${title}”, including ${contents}? This cannot be undone.`)) {
    change(() => api("DELETE", `/projects/${id}`));
  }
}

function openProjectDialog({ project = null, parentId = project?.parent_id ?? null } = {}) {
  editing = project;
  const form = $("project-form");
  form.reset();
  showError($("form-error"), "");
  $("dialog-title").textContent = project
    ? "Edit Project"
    : parentId
      ? "Create Sub-project"
      : "Create Project";
  $("save-project").textContent = project ? "Save" : "Create";

  const parents = allProjects
    .filter((other) => other.parent_id === null && other.id !== project?.id)
    .sort((a, b) => a.title.localeCompare(b.title));
  form.elements.parent_id.replaceChildren(
    el("option", { value: "" }, "None (top level)"),
    ...parents.map(({ id, title }) =>
      el("option", { value: id, selected: id === parentId }, title),
    ),
  );

  // A project with sub-projects has to stay at the top level.
  form.elements.parent_id.disabled =
    project !== null && allProjects.some((other) => other.parent_id === project.id);

  if (project) {
    form.elements.title.value = project.title;
    form.elements.priority.value = project.priority;
    form.elements.category.value = project.category ?? "";
    form.elements.status.value = project.status;
  }

  $("project-dialog").showModal();
}

async function submitProject(event) {
  event.preventDefault();
  const form = event.target;
  const submit = event.submitter ?? form.querySelector("[type=submit]");
  const fields = Object.fromEntries(new FormData(form));

  submit.disabled = true; // a double click must not create two projects
  try {
    await api(editing ? "PATCH" : "POST", editing ? `/projects/${editing.id}` : "/projects", {
      title: fields.title.trim(),
      priority: Number(fields.priority),
      category: fields.category.trim() || null,
      parent_id: fields.parent_id ? Number(fields.parent_id) : null,
      status: fields.status,
    });
    $("project-dialog").close();
    refresh();
  } catch (error) {
    showError($("form-error"), error.message);
  } finally {
    submit.disabled = false;
  }
}

// --- Wiring ------------------------------------------------------------

let sliderTimer;
$("priority-filter").addEventListener("input", (event) => {
  $("priority-value").textContent = event.target.value;
  clearTimeout(sliderTimer);
  sliderTimer = setTimeout(refresh, 80);
});
$("status-filter").addEventListener("change", refresh);
$("sort").addEventListener("change", refresh);
$("new-project").addEventListener("click", () => openProjectDialog());
$("cancel-project").addEventListener("click", () => $("project-dialog").close());
$("project-form").addEventListener("submit", submitProject);

refresh();
