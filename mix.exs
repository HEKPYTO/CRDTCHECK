defmodule Crdtcheck.MixProject do
  use Mix.Project

  def project do
    [
      app: :crdtcheck,
      version: "0.1.0",
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      description: "Multi-replica conformance tester for Elixir CRDTs: generated faulty-network traces, spec-oracle expected-state checking, shrinking counterexamples.",
      package: package(),
      deps: deps()
    ]
  end

  defp package do
    [
      licences: ["MIT"],
      files: ["lib", ".formatter.exs", "mix.exs", "README*", "LICENSE*", "CHANGELOG*"]
    ]
  end

  # Run "mix help compile.app" to learn about applications.
  def application do
    [
      extra_applications: [:logger]
    ]
  end

  # Run "mix help deps" to learn about dependencies.
  defp deps do
    [
      # {:dep_from_hexpm, "~> 0.3.0"},
      # {:dep_from_git, git: "https://github.com/elixir-lang/my_dep.git", tag: "0.1.0"}
    ]
  end
end
