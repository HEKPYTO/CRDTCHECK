defmodule Crdtcheck.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :crdtcheck,
      version: @version,
      source_url: "https://github.com/HEKPYTO/CRDTCHECK",
      elixir: "~> 1.20",
      start_permanent: Mix.env() == :prod,
      description:
        "Multi-replica conformance tester for Elixir CRDTs: generated partition/heal traces, spec-oracle expected-state checking, shrinking counterexamples.",
      package: package(),
      docs: docs(),
      elixirc_paths: elixirc_paths(Mix.env()),
      test_coverage: [ignore_modules: [~r/^Crdtcheck\.TestSupport\./]],
      deps: deps()
    ]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp package do
    [
      licenses: ["Apache-2.0"],
      links: %{"GitHub" => "https://github.com/HEKPYTO/CRDTCHECK"},
      files: ["lib", ".formatter.exs", "mix.exs", "README*", "LICENSE*"]
    ]
  end

  defp docs do
    [
      main: "readme",
      extras: [
        "README.md",
        "LICENSE",
        "lib/README.md",
        "lib/crdtcheck/README.md",
        "lib/crdtcheck/models/README.md",
        "test/README.md",
        "test/crdtcheck/README.md",
        "test/support/README.md"
      ],
      source_ref: "v#{@version}"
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
      {:stream_data, "~> 1.0", runtime: false},
      {:delta_crdt, "~> 0.6.5", only: [:test]},
      {:ex_doc, "~> 0.40", only: :dev, runtime: false}
    ]
  end
end
