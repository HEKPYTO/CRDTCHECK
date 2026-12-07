defmodule Crdtcheck.CI do
  @moduledoc """
  Headless conformance gate for CI.

  A config is a map or keyword list with a `:targets` list. Each target is a
  map or keyword list:

      %{
        module: MyCrdt,
        property: :spec,
        initial_seed: {1, 2, 3},
        max_runs: 50,
        compress_aware: true,
        include_compress: true
      }

  `run/1` executes every target with the seeded property runner and returns a
  report map. `write_json/2` and `write_junit/2` persist artifacts. A non-pass
  report must make the caller fail; `mix crdtcheck` does that.
  """

  alias Crdtcheck.{Properties, Report}

  @defaults %{
    property: :spec,
    max_runs: 50,
    compress_aware: true,
    include_compress: true
  }

  @doc """
  Run every configured target. Returns a report with `:status` (`:pass` or
  `:fail`), `:targets`, `:failures`, and `:duration_ms`.
  """
  def run(config) do
    targets = config |> config_get(:targets, []) |> List.wrap()
    started = System.monotonic_time(:millisecond)
    results = Enum.map(targets, &run_target/1)
    failures = Enum.count(results, &(&1.status != :pass))

    %{
      status: if(failures == 0 and results != [], do: :pass, else: :fail),
      targets: results,
      failures: failures,
      error: if(results == [], do: "no targets configured", else: nil),
      duration_ms: System.monotonic_time(:millisecond) - started
    }
  end

  @doc "Write a sorted-key JSON report. Timing fields vary between runs."
  def write_json(report, path) do
    ensure_dir(path)
    File.write!(path, Report.encode(report) <> "\n")
  end

  @doc "Write a JUnit XML report with one testcase per target."
  def write_junit(report, path) do
    ensure_dir(path)
    tests = length(report.targets)

    cases =
      report.targets
      |> Enum.map_join("\n", &junit_case/1)

    xml = """
    <?xml version="1.0" encoding="UTF-8"?>
    <testsuite name="crdtcheck" tests="#{tests}" failures="#{report.failures}" errors="0" time="#{seconds(report.duration_ms)}">
    #{cases}
    </testsuite>
    """

    File.write!(path, xml)
  end

  defp run_target(target) do
    started = System.monotonic_time(:millisecond)
    target = if is_list(target), do: Map.new(target), else: target
    target_mod = get(target, :target, nil)
    module = target_mod || target_module(target)
    property = target_property(target)

    try do
      initial_seed = fetch!(target, :initial_seed)
      max_runs = get(target, :max_runs, @defaults.max_runs)

      if target_mod do
        opts = [
          initial_seed: initial_seed,
          max_runs: max_runs,
          property: property,
          compress_aware: get(target, :compress_aware, @defaults.compress_aware),
          include_compress: get(target, :include_compress, @defaults.include_compress)
        ]

        case target_mod.check_all(opts) do
          {:ok, summary} ->
            %{
              module: target_mod,
              property: property,
              status: :pass,
              summary: summary,
              duration_ms: elapsed(started)
            }

          {:error, failure} ->
            failure_result(target_mod, property, failure, started)
        end
      else
        module = fetch!(target, :module)

        opts = [
          initial_seed: initial_seed,
          max_runs: max_runs,
          compress_aware: get(target, :compress_aware, @defaults.compress_aware),
          include_compress: get(target, :include_compress, @defaults.include_compress)
        ]

        case Properties.check_all(module, property, opts) do
          {:ok, summary} ->
            %{
              module: module,
              property: property,
              status: :pass,
              summary: summary,
              duration_ms: elapsed(started)
            }

          {:error, failure} ->
            failure_result(module, property, failure, started)
        end
      end
    rescue
      error ->
        failure_result(module, property, Exception.format(:error, error, __STACKTRACE__), started)
    catch
      kind, reason ->
        failure_result(module, property, Exception.format(kind, reason, __STACKTRACE__), started)
    end
  end

  defp failure_result(module, property, failure, started) when is_map(failure) do
    %{
      module: module,
      property: property,
      status: :fail,
      message: failure_message(failure),
      seed: Map.get(failure, :seed),
      shrunk_failure: normalize_failure(Map.get(failure, :shrunk_failure)),
      target: Map.get(failure, :target),
      duration_ms: elapsed(started)
    }
  end

  defp failure_result(module, property, message, started) when is_binary(message) do
    %{
      module: module,
      property: property,
      status: :fail,
      message: message,
      duration_ms: elapsed(started)
    }
  end

  defp normalize_failure({trace, schedule}), do: %{trace: trace, schedule: schedule}
  defp normalize_failure(other), do: other

  defp failure_message(%{message: message}), do: message

  defp failure_message(%{shrunk_failure: shrunk, seed: seed}) do
    try do
      Report.failure(shrunk, seed).message
    rescue
      _ -> inspect(shrunk)
    end
  end

  defp target_module(target) when is_map(target), do: Map.get(target, :module)
  defp target_module(target) when is_list(target), do: Keyword.get(target, :module)

  defp target_property(target) when is_map(target),
    do: Map.get(target, :property, @defaults.property)

  defp target_property(target) when is_list(target),
    do: Keyword.get(target, :property, @defaults.property)

  defp config_get(config, key, default) when is_map(config), do: Map.get(config, key, default)

  defp config_get(config, key, default) when is_list(config),
    do: Keyword.get(config, key, default)

  defp config_get(_config, _key, default), do: default

  defp get(config, key, default) when is_map(config), do: Map.get(config, key, default)
  defp get(config, key, default) when is_list(config), do: Keyword.get(config, key, default)

  defp fetch!(config, key) do
    case get(config, key, :__missing__) do
      :__missing__ -> raise ArgumentError, "target is missing #{inspect(key)}"
      value -> value
    end
  end

  defp ensure_dir(path) do
    path |> Path.dirname() |> File.mkdir_p!()
  end

  defp elapsed(started), do: System.monotonic_time(:millisecond) - started

  defp seconds(ms), do: :erlang.float_to_binary(ms / 1000, [:compact, decimals: 3])

  defp junit_case(%{status: :pass} = target) do
    ~s(<testcase classname="#{classname(target)}" name="#{testname(target)}" time="#{seconds(target.duration_ms)}"/>)
  end

  defp junit_case(target) do
    message = target[:message] || "crdtcheck target failed"

    detail =
      case target[:shrunk_failure] do
        nil -> message
        shrunk -> message <> "\n" <> Crdtcheck.Report.encode(shrunk)
      end

    ~s(<testcase classname="#{classname(target)}" name="#{testname(target)}" time="#{seconds(target.duration_ms)}"><failure message="#{xml_escape(message)}">#{xml_escape(detail)}</failure></testcase>)
  end

  defp classname(target), do: target[:module] |> inspect() |> xml_escape()
  defp testname(target), do: "#{inspect(target[:property] || :spec)}" |> xml_escape()

  @xml_limit 65_536

  defp xml_escape(value) do
    value
    |> to_string()
    |> truncate_xml()
    |> sanitize_utf8()
    |> String.replace(~r/[\x00-\x08\x0B\x0C\x0E-\x1F]/, "")
    |> String.replace(<<0xEF, 0xBF, 0xBE>>, "")
    |> String.replace(<<0xEF, 0xBF, 0xBF>>, "")
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
    |> String.replace("'", "&apos;")
  end

  defp truncate_xml(binary) when byte_size(binary) > @xml_limit,
    do: binary_part(binary, 0, @xml_limit)

  defp truncate_xml(binary), do: binary

  defp sanitize_utf8(binary), do: sanitize_utf8(binary, [])

  defp sanitize_utf8(<<>>, acc), do: IO.iodata_to_binary(Enum.reverse(acc))

  defp sanitize_utf8(binary, acc) do
    case :unicode.characters_to_binary(binary, :utf8, :utf8) do
      valid when is_binary(valid) ->
        IO.iodata_to_binary(Enum.reverse([valid | acc]))

      {:error, converted, rest} ->
        sanitize_utf8(drop_invalid(rest), [<<"\uFFFD">>, converted | acc])

      {:incomplete, converted, rest} ->
        sanitize_utf8(drop_invalid(rest), [<<"\uFFFD">>, converted | acc])
    end
  end

  defp drop_invalid(<<_byte, rest::binary>>), do: rest
  defp drop_invalid(<<>>), do: <<>>
end
