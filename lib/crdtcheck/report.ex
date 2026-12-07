defmodule Crdtcheck.Report do
  @moduledoc """
  Counterexample reporter.

  An artifact bundles one run: `%{module, trace, schedule, property, seed,
  reads, oracle_reads, oracle_diff, result}`. It replays from those fields
  alone. `encode/1` renders plain data as byte-stable JSON (sorted map keys),
  so equal artifacts encode to identical bytes.
  """

  alias Crdtcheck.{Harness, Oracle, Properties}

  @doc "Build the artifact for one property run."
  def artifact(module, trace, schedule, property \\ :spec, seed \\ nil) do
    reads = module |> Harness.run(trace, schedule) |> then(&Harness.reads(module, &1))
    oracle_reads = Oracle.run(trace, schedule)
    result = normalize_result(Properties.run_property(module, property, trace, schedule))

    %{
      module: module,
      trace: trace,
      schedule: schedule,
      property: property,
      seed: seed,
      reads: reads,
      oracle_reads: oracle_reads,
      oracle_diff: Properties.oracle_diff(reads, oracle_reads),
      result: result
    }
  end

  @doc """
  Build a failure artifact with an ExUnit-ready message from a shrunk
  failure term (`%{module, trace, schedule, property_result}`) and metadata
  carrying the `:seed`.
  """
  def failure(%{module: module, trace: trace, schedule: schedule, property_result: info}, seed) do
    artifact = artifact(module, trace, schedule, info.property, seed)
    %{artifact: artifact, message: format_failure(artifact)}
  end

  @doc "Deterministic failure message: property and seed line, then the encoded artifact."
  def format_failure(artifact) do
    "property #{inspect(artifact.property)} failed (seed #{inspect(artifact.seed)})\n" <>
      encode(artifact)
  end

  @doc """
  Recompute an artifact from its `:module`, `:trace`, `:schedule`, and
  `:property` alone. Returns `{:ok, reads}` when the property passes on
  recomputation, else `{:error, recomputed_artifact}`.
  """
  def replay(%{module: module, trace: trace, schedule: schedule} = artifact) do
    recomputed =
      artifact(
        module,
        trace,
        schedule,
        Map.get(artifact, :property, :spec),
        Map.get(artifact, :seed)
      )

    case recomputed.result.status do
      :error -> {:error, recomputed}
      _status -> {:ok, recomputed.reads}
    end
  end

  @doc """
  Byte-stable JSON encoding of plain data (maps with atom, string, or integer
  keys; lists; tuples as arrays; atoms; integers; floats; strings; booleans;
  `nil`). Map keys are sorted, so equal values encode to identical bytes.
  """
  def encode(value), do: do_encode(value)

  defp normalize_result({:ok, info}), do: %{status: :ok, info: info}
  defp normalize_result({:error, info}), do: %{status: :error, info: info}
  defp normalize_result(:skip), do: %{status: :skip, info: %{}}

  defp do_encode(map) when is_map(map) do
    entries =
      map
      |> Enum.map(fn {key, value} -> {key_to_string(key), value} end)
      |> Enum.sort_by(fn {key, _value} -> key end)
      |> Enum.map(fn {key, value} -> do_encode(key) <> ":" <> do_encode(value) end)

    "{" <> Enum.join(entries, ",") <> "}"
  end

  defp do_encode(list) when is_list(list) do
    "[" <> (list |> Enum.map(&do_encode/1) |> Enum.join(",")) <> "]"
  end

  defp do_encode(tuple) when is_tuple(tuple), do: tuple |> Tuple.to_list() |> do_encode()
  defp do_encode(nil), do: "null"
  defp do_encode(true), do: "true"
  defp do_encode(false), do: "false"

  defp do_encode(value) when is_atom(value) do
    name = Atom.to_string(value)
    do_encode(if String.starts_with?(name, "Elixir."), do: inspect(value), else: name)
  end

  defp do_encode(value) when is_integer(value), do: Integer.to_string(value)

  defp do_encode(value) when is_binary(value) do
    "\"" <> escape(value) <> "\""
  end

  defp do_encode(value) when is_float(value), do: inspect(value)

  defp escape(<<>>), do: ""

  defp escape(<<char::utf8, rest::binary>>) do
    escaped =
      case char do
        ?" ->
          "\\\""

        ?\\ ->
          "\\\\"

        ?\b ->
          "\\b"

        ?\f ->
          "\\f"

        ?\n ->
          "\\n"

        ?\r ->
          "\\r"

        ?\t ->
          "\\t"

        char when char < 0x20 ->
          "\\u" <> String.pad_leading(Integer.to_string(char, 16), 4, "0")

        char ->
          <<char::utf8>>
      end

    escaped <> escape(rest)
  end

  defp escape(<<byte, rest::binary>>) do
    "\\u00" <> Base.encode16(<<byte>>, case: :lower) <> escape(rest)
  end

  defp key_to_string(key) when is_atom(key), do: Atom.to_string(key)
  defp key_to_string(key) when is_binary(key), do: key
  defp key_to_string(key) when is_integer(key), do: Integer.to_string(key)
end
