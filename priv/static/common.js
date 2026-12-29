"use strict";

// Shared by both pages: API access, rendering helpers and the project form.

const STATUS_LABELS = { active: "Active", on_hold: "On Hold", completed: "Completed" };

const $ = (id) => document.getElementById(id);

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
  if (!response.ok) {
    const error = new Error(data.error || `Request failed (${response.status})`);
    error.status = response.status;
    throw error;
  }
  return data;
}

function showError(element, message) {
  element.textContent = message || "";
  element.hidden = !message;
}

function el(tag, props = {}, ...children) {
  const node = Object.assign(document.createElement(tag), props);
  node.append(...children);
  return node;
}

function projectBadges({ priority, status, categories }) {
  const level = priority >= 8 ? "high" : priority >= 4 ? "medium" : "low";
  return [
    el("span", { className: `badge priority-${level}` }, `Priority ${priority}`),
    el("span", { className: `badge status-${status}` }, STATUS_LABELS[status]),
    ...categories.map((name) => el("span", { className: "badge category" }, name)),
  ];
}

// A list row that links to the project's page.
function projectRow(project, note) {
  const title = el("span", { className: "row-title" }, project.title);
  if (note) title.append(" ", el("span", { className: "meta" }, note));

  return el(
    "li",
    {},
    el(
      "a",
      { href: `/projects/${project.id}` },
      title,
      el("span", { className: "badges" }, ...projectBadges(project)),
    ),
  );
}

// --- Project form ------------------------------------------------------

const DIALOG_HTML = `
  <form>
    <h2 id="dialog-title"></h2>
    <label>Title <input name="title" required autocomplete="off"></label>
    <label>Priority (1–10) <input name="priority" type="number" min="1" max="10" value="5" required></label>
    <label>
      Categories
      <input name="categories" placeholder="Separate with commas, e.g. Home, Work" autocomplete="off">
    </label>
    <label>Parent project <select name="parent_id"></select></label>
    <label>
      Status
      <select name="status">
        <option value="active">Active</option>
        <option value="on_hold">On Hold</option>
        <option value="completed">Completed</option>
      </select>
    </label>
    <p id="form-error" role="alert" hidden></p>
    <div class="buttons">
      <button type="button" name="cancel">Cancel</button>
      <button type="submit" name="save" class="primary"></button>
    </div>
  </form>`;

// Opens the form to edit `project`, or to create one (under `parentId` if given).
// `allProjects` fills the parent selector. Calls `onSaved` with the result.
function openProjectDialog({ project = null, parentId = null, allProjects, onSaved }) {
  const dialog = el("dialog", { innerHTML: DIALOG_HTML });
  dialog.setAttribute("aria-labelledby", "dialog-title");
  document.body.append(dialog);
  dialog.addEventListener("close", () => dialog.remove());

  const form = dialog.querySelector("form");
  const { title, priority, categories, parent_id, status, cancel, save } = form.elements;
  const selectedParent = project ? project.parent_id : parentId;

  $("dialog-title").textContent = project
    ? "Edit Project"
    : parentId
      ? "New Sub-project"
      : "New Project";
  save.textContent = project ? "Save" : "Create";

  const parents = allProjects
    .filter((other) => other.parent_id === null && other.id !== project?.id)
    .sort((a, b) => a.title.localeCompare(b.title));
  parent_id.append(
    el("option", { value: "" }, "None (top level)"),
    ...parents.map((parent) =>
      el("option", { value: parent.id, selected: parent.id === selectedParent }, parent.title),
    ),
  );
  // A project with sub-projects has to stay at the top level.
  parent_id.disabled =
    project !== null && allProjects.some((other) => other.parent_id === project.id);

  if (project) {
    title.value = project.title;
    priority.value = project.priority;
    categories.value = project.categories.join(", ");
    status.value = project.status;
  }

  cancel.addEventListener("click", () => dialog.close());
  form.addEventListener("submit", async (event) => {
    event.preventDefault();
    save.disabled = true; // a double click must not create two projects
    try {
      const saved = await api(
        project ? "PATCH" : "POST",
        project ? `/projects/${project.id}` : "/projects",
        {
          title: title.value.trim(),
          priority: Number(priority.value),
          categories: categories.value.split(","), // the server tidies the names
          parent_id: parent_id.value ? Number(parent_id.value) : null,
          status: status.value,
        },
      );
      dialog.close();
      onSaved(saved.project);
    } catch (error) {
      showError($("form-error"), error.message);
      save.disabled = false;
    }
  });

  dialog.showModal();
}

// Going back can restore a page as it was left; bring it up to date.
window.addEventListener("pageshow", (event) => {
  if (event.persisted) refresh();
});
