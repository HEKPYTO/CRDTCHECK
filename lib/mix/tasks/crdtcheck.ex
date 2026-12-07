defmodule Mix.Tasks.Crdtcheck do
  use Mix.Task

  @shortdoc "Run seeded CRDT conformance checks"
  @moduledoc """
  Run the seeded CRDT conformance gate in CI.

      mix crdtcheck --config crdtcheck.exs --format junit --output crdtcheck-junit.xml

  The config is evaluated Elixir returning a map with `:targets`. Each target
  must provide `:module` and `:initial_seed`; `:property`, `:max_runs`,
  `:compress_aware`, and `:include_compress` are optional.

  The task writes the report before failing, so CI can upload the artifact.
  """

  @requirements ["compile"]

  @impl Mix.Task
  def run(args) do
    {opts, rest, invalid} =
      OptionParser.parse(args,
        strict: [config: :string, format: :string, output: :string]
      )

    if invalid != [] or rest != [] do
      Mix.raise("invalid crdtcheck options: #{inspect(invalid ++ rest)}")
    end

    config_path = opts[:config] || "crdtcheck.exs"

    unless File.exists?(config_path) do
      Mix.raise("crdtcheck config not found: #{config_path}")
    end

    {config, _binding} = Code.eval_file(config_path)

    unless is_map(config) or is_list(config) do
      Mix.raise("crdtcheck config must return a map or keyword list")
    end

    report = Crdtcheck.CI.run(config)
    format = opts[:format] || "json"
    output = opts[:output] || default_output(format)

    case format do
      "json" -> Crdtcheck.CI.write_json(report, output)
      "junit" -> Crdtcheck.CI.write_junit(report, output)
      other -> Mix.raise("unknown crdtcheck format: #{inspect(other)}")
    end

    summary = "#{report.status}: #{length(report.targets)} targets, #{report.duration_ms}ms"

    case report.status do
      :pass ->
        Mix.shell().info("crdtcheck #{summary}; report: #{output}")

      :fail ->
        Mix.raise("crdtcheck #{summary}; report: #{output}")
    end
  end

  defp default_output("junit"), do: "crdtcheck-junit.xml"
  defp default_output(_format), do: "crdtcheck-report.json"
end
