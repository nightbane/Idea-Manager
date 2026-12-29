defmodule ProjectTracker.MixProject do
  use Mix.Project

  def project do
    [
      app: :project_tracker,
      version: "0.1.0",
      elixir: "~> 1.16",
      start_permanent: Mix.env() == :prod,
      elixirc_paths: elixirc_paths(Mix.env()),
      aliases: aliases(),
      deps: deps(),
      releases: [project_tracker: [include_executables_for: [:unix]]]
    ]
  end

  def application do
    [
      extra_applications: [:logger],
      mod: {ProjectTracker.Application, []}
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  # mix.lock holds cowboy, cowlib and ranch back because their latest releases do
  # not compile on OTP 26, which elixir:1.16-alpine ships. cowboy stays at 2.17
  # because 2.18 to 2.20 have CVE-2026-115701. Move to a newer Elixir image
  # before running `mix deps.update` on them.
  defp deps do
    [
      {:plug_cowboy, "~> 2.7"},
      {:jason, "~> 1.4"},
      {:ecto_sql, "~> 3.13"},
      {:ecto_sqlite3, "~> 0.17"}
    ]
  end

  defp aliases do
    [test: ["ecto.create --quiet", "ecto.migrate --quiet", "test"]]
  end
end
