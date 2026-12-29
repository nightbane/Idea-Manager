"use strict";

let allProjects = [];

async function refresh() {
  try {
    allProjects = (await api("GET", "/projects")).projects;
    showError($("error"), "");
    render();
  } catch (error) {
    showError($("error"), error.message);
  }
}

// The chosen category lives in the URL, so it survives opening a project and
// coming back.
function selectedCategory() {
  return new URLSearchParams(location.search).get("category") ?? "";
}

function render() {
  const key = (name) => name.toLowerCase();

  // "home" and "Home" are one category.
  const names = new Map();
  for (const name of allProjects.flatMap((project) => project.categories)) {
    if (!names.has(key(name))) names.set(key(name), name);
  }
  const selected = names.has(key(selectedCategory())) ? key(selectedCategory()) : "";

  $("category").replaceChildren(
    el("option", { value: "" }, "All"),
    ...[...names.values()]
      .sort((a, b) => a.localeCompare(b))
      .map((name) => el("option", { value: name, selected: key(name) === selected }, name)),
  );

  const projects = allProjects.filter(
    (project) => !selected || project.categories.some((name) => key(name) === selected),
  );
  const visible = new Set(projects.map((project) => project.id));
  const rows = [];

  for (const project of projects) {
    // Listed under its parent below, unless the filter hides that parent.
    if (visible.has(project.parent_id)) continue;

    const parent = allProjects.find((other) => other.id === project.parent_id);
    rows.push(projectRow(project, parent && `Part of ${parent.title}`));

    for (const child of projects.filter((other) => other.parent_id === project.id)) {
      const row = projectRow(child);
      row.className = "sub-project";
      rows.push(row);
    }
  }

  $("projects").replaceChildren(...rows);
  $("empty").textContent = "No projects yet. Create one to get started.";
  $("empty").hidden = rows.length > 0;
}

$("category").addEventListener("change", (event) => {
  const { value } = event.target;
  history.replaceState(null, "", value ? `/?${new URLSearchParams({ category: value })}` : "/");
  render();
});

$("new-project").addEventListener("click", () =>
  openProjectDialog({
    allProjects,
    onSaved: ({ id }) => location.assign(`/projects/${id}`),
  }),
);

refresh();
