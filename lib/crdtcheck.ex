defmodule Crdtcheck do
  @moduledoc """
  Multi-replica conformance tester for Elixir CRDTs.

  Phase 1 surface: duck-interface validation (`Crdtcheck.Interface`),
  trace/schedule generators (`Crdtcheck.Gen`), the pure rounds harness
  (`Crdtcheck.Harness`), and the independent spec oracle
  (`Crdtcheck.Oracle`). `artifact/3` bundles one run (module, trace,
  schedule, real reads, oracle reads, diff) and `replay/1` recomputes it
  from the artifact alone (architecture §3.6 precursor; the full reporter
  lands in Phase 2).
  """

  alias Crdtcheck.Harness
  alias Crdtcheck.Oracle

  @doc """
  Run `module` over `trace` and `schedule`, returning an artifact map with
  `:module`, `:trace`, `:schedule`, `:reads`, `:oracle_reads`, and
  `:oracle_diff` (`%{replica => %{key => %{expected, actual}}}`; empty when
  oracle and real reads agree).
  """
  def artifact(module, trace, schedule \\ Harness.default_schedule()) do
    reads = module |> Harness.run(trace, schedule) |> then(&Harness.reads(module, &1))
    oracle_reads = Oracle.run(trace, schedule)

    %{
      module: module,
      trace: trace,
      schedule: schedule,
      reads: reads,
      oracle_reads: oracle_reads,
      oracle_diff: diff(reads, oracle_reads)
    }
  end

  @doc """
  Recompute an artifact from its `:module`, `:trace`, and `:schedule` alone.
  Returns `{:ok, reads}` when the recomputed diff is empty, else
  `{:error, diff}`. A failure that does not replay is a kit bug.
  """
  def replay(%{module: module, trace: trace, schedule: schedule}) do
    %{reads: reads, oracle_diff: oracle_diff} = artifact(module, trace, schedule)

    case oracle_diff do
      diff when map_size(diff) == 0 -> {:ok, reads}
      _ -> {:error, oracle_diff}
    end
  end

  @doc """
  Byte-stable JSON encoding of plain data (maps with atom/string keys,
  lists, tuples as arrays, atoms, integers, strings, booleans, `nil`).
  Map keys are sorted, so equal values encode to identical bytes.
  """
  def encode_artifact(value), do: encode(value)

  defp encode(map) when is_map(map) do
    entries =
      map
      |> Enum.map(fn {key, value} -> {key_to_string(key), value} end)
      |> Enum.sort_by(fn {key, _value} -> key end)
      |> Enum.map(fn {key, value} -> encode(key) <> ":" <> encode(value) end)

    "{" <> Enum.join(entries, ",") <> "}"
  end

  defp encode(list) when is_list(list) do
    "[" <> (list |> Enum.map(&encode/1) |> Enum.join(",")) <> "]"
  end

  defp encode(tuple) when is_tuple(tuple), do: tuple |> Tuple.to_list() |> encode()
  defp encode(nil), do: "null"
  defp encode(true), do: "true"
  defp encode(false), do: "false"
  defp encode(value) when is_atom(value), do: encode(inspect(value))
  defp encode(value) when is_integer(value), do: Integer.to_string(value)
  defp encode(value) when is_binary(value), do: inspect(value)
  defp encode(value) when is_float(value), do: inspect(value)

  defp key_to_string(key) when is_atom(key), do: Atom.to_string(key)
  defp key_to_string(key) when is_binary(key), do: key
  defp key_to_string(key) when is_integer(key), do: Integer.to_string(key)

  defp diff(reads, oracle_reads) do
    replicas = MapSet.union(MapSet.new(Map.keys(reads)), MapSet.new(Map.keys(oracle_reads)))

    replicas
    |> Enum.map(fn replica ->
      actual = Map.get(reads, replica, %{})
      expected = Map.get(oracle_reads, replica, %{})

      per_key =
        (Map.keys(actual) ++ Map.keys(expected))
        |> Enum.uniq()
        |> Map.new(fn key ->
          {key, %{expected: Map.get(expected, key), actual: Map.get(actual, key)}}
        end)
        |> Enum.reject(fn {_key, %{expected: expected, actual: actual}} -> expected == actual end)
        |> Map.new()

      {replica, per_key}
    end)
    |> Enum.reject(fn {_replica, per_key} -> map_size(per_key) == 0 end)
    |> Map.new()
  end
end
