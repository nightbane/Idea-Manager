defmodule ProjectTracker.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [ProjectTracker.Repo | server_children()]

    Supervisor.start_link(children, strategy: :one_for_one, name: ProjectTracker.Supervisor)
  end

  defp server_children do
    config = Application.fetch_env!(:project_tracker, ProjectTracker.Router)

    if config[:server] do
      [
        {Plug.Cowboy,
         scheme: :http,
         plug: ProjectTracker.Router,
         options: [
           ip: config[:ip],
           port: config[:port],
           # HTTP/2 is not needed here, and the locked cowlib has an open
           # HTTP/2 advisory (CVE-2026-113431).
           protocol_options: [protocols: [:http]]
         ]}
      ]
    else
      []
    end
  end
end
