defmodule Crdtcheck.MixProject do
  use Mix.Project

  def project do
    [
      app: :crdtcheck,
      version: "0.1.0",
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      description:
        "Multi-replica conformance tester for Elixir CRDTs: generated faulty-network traces, spec-oracle expected-state checking, shrinking counterexamples.",
      package: package(),
      elixirc_paths: elixirc_paths(Mix.env()),
      deps: deps()
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp package do
    [
      licenses: ["MIT"],
      links: %{"GitHub" => "https://github.com/HEKPYTO/CRDTCHECK"},
      files: ["lib", ".formatter.exs", "mix.exs", "README*", "LICENSE*"]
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
      {:stream_data, "~> 1.0", only: [:test, :dev]},
      {:delta_crdt, "~> 0.6.5", only: [:test]}
    ]
  end
end
