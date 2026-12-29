"use strict";

const projectId = location.pathname.split("/").pop();
const projectPath = `/projects/${projectId}`;

let project;
let allProjects = [];

async function refresh() {
  try {
    const [details, all] = await Promise.all([api("GET", projectPath), api("GET", "/projects")]);
    project = details.project;
    allProjects = all.projects;
    showError($("error"), "");
    render(details);
  } catch (error) {
    if (error.status === 404) $("project").hidden = true;
    showError($("error"), error.status === 404 ? "This project does not exist." : error.message);
  }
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
  return !message;
}

function render({ sub_projects: subProjects, tasks }) {
  document.title = `${project.title} · Idea Manager`;
  $("title").textContent = project.title;
  $("badges").replaceChildren(...projectBadges(project));

  const parent = allProjects.find((other) => other.id === project.parent_id);
  $("parent").hidden = !parent;
  $("parent").replaceChildren(
    ...(parent ? ["Part of ", el("a", { href: `/projects/${parent.id}` }, parent.title)] : []),
  );

  // Redrawing would otherwise drop keyboard focus from a task's checkbox.
  const focusKey = document.activeElement?.dataset?.key;
  $("tasks").replaceChildren(
    ...(tasks.length
      ? tasks.map(taskRow)
      : [el("li", { className: "meta" }, "No tasks yet.")]),
  );
  if (focusKey) document.querySelector(`[data-key="${focusKey}"]`)?.focus();

  // Only one level of nesting is allowed.
  $("sub-projects-section").hidden = project.parent_id !== null;
  $("sub-projects").replaceChildren(...subProjects.map((child) => projectRow(child)));
  $("no-sub-projects").hidden = subProjects.length > 0;

  $("project").hidden = false;
}

function taskRow(task) {
  const { id, description } = task;
  const done = task.status === "done";

  const checkbox = el("input", {
    type: "checkbox",
    checked: done,
    onchange: () =>
      change(() => api("PATCH", `/tasks/${id}`, { status: checkbox.checked ? "done" : "todo" })),
  });
  checkbox.dataset.key = `task-${id}`;

  const edit = el("button", { type: "button", onclick: () => editTask(task) }, "Edit");
  edit.setAttribute("aria-label", `Edit task ${description}`);
  const remove = el(
    "button",
    { type: "button", className: "danger", onclick: () => deleteTask(task) },
    "Delete",
  );
  remove.setAttribute("aria-label", `Delete task ${description}`);

  const text = el("span", { className: done ? "done" : "" }, description);
  return el("li", {}, el("label", {}, checkbox, text), edit, remove);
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

async function deleteProject() {
  const count = allProjects.filter((other) => other.parent_id === project.id).length;
  const contents = count
    ? `its tasks and ${count} sub-project${count === 1 ? "" : "s"}`
    : "its tasks";
  if (!confirm(`Delete “${project.title}”, including ${contents}? This cannot be undone.`)) return;

  try {
    await api("DELETE", projectPath);
    location.replace(project.parent_id ? `/projects/${project.parent_id}` : "/");
  } catch (error) {
    showError($("error"), error.message);
  }
}

$("task-form").addEventListener("submit", async (event) => {
  event.preventDefault();
  const input = event.target.elements.description;
  const description = input.value.trim();
  if (!description) return;

  input.value = "";
  const saved = await change(() => api("POST", `${projectPath}/tasks`, { description }));
  if (!saved && !input.value) input.value = description; // nothing typed is lost
});
$("edit").addEventListener("click", () =>
  openProjectDialog({ project, allProjects, onSaved: refresh }),
);
$("delete").addEventListener("click", deleteProject);
$("add-sub-project").addEventListener("click", () =>
  openProjectDialog({ parentId: project.id, allProjects, onSaved: refresh }),
);

refresh();
