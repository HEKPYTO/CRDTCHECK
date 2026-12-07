defmodule Crdtcheck.Properties do
  @moduledoc """
  Normative properties, each a pure check over a module, trace, and schedule
  returning `{:ok, info}`, `{:error, info}`, or `:skip`.

  0. `:spec` - oracle reads == real reads at quiescence (load-bearing).
  1. `:convergence` - read projections equal across replicas at quiescence.
  2. `:heal_equivalence` - partitioned rounds then heal ≡ full rounds.
  3. `:idempotence` - `join(s, s)` read-stable; a duplicate sync round is read-stable.
  4. `:no_resurrection` - joining a stale pre-remove snapshot after
     quiescence does not resurrect an absent key.

  Convergence alone proves almost nothing (uniformly wrong states converge);
  `:spec` is the property that catches semantics mutants.
  """

  alias Crdtcheck.{Gen, Harness, Interface, Oracle}

  @properties [:spec, :convergence, :heal_equivalence, :idempotence, :no_resurrection]

  @doc "All property names, in normative order."
  def properties, do: @properties

  @doc "Run one property. Returns `{:ok, info}`, `{:error, info}`, or `:skip`."
  def run_property(module, property, trace, schedule)

  def run_property(module, :spec, trace, schedule) do
    reads = run_reads(module, trace, schedule)
    oracle_reads = Oracle.run(trace, schedule)
    diff = oracle_diff(reads, oracle_reads)
    info = %{property: :spec, reads: reads, oracle_reads: oracle_reads, oracle_diff: diff}
    if diff == %{}, do: {:ok, info}, else: {:error, info}
  end

  def run_property(module, :convergence, trace, schedule) do
    reads = run_reads(module, trace, schedule)
    info = %{property: :convergence, reads: reads}

    if reads |> Map.values() |> Enum.uniq() |> length() <= 1 do
      {:ok, info}
    else
      {:error, info}
    end
  end

  def run_property(module, :heal_equivalence, trace, schedule) do
    partitioned = run_reads(module, trace, schedule)
    full = run_reads(module, trace, %{partition_groups: :full, heal_after_rounds: 0})
    info = %{property: :heal_equivalence, partitioned_reads: partitioned, full_reads: full}
    if partitioned == full, do: {:ok, info}, else: {:error, info}
  end

  def run_property(module, :idempotence, trace, schedule) do
    states = Harness.run(module, trace, schedule)
    reads = Harness.reads(module, states)
    executed = Harness.execute(module, trace)

    self_join_stable? =
      Enum.all?(executed, fn {_replica, state} ->
        module.read(module.join(state, state, [])) == module.read(state)
      end)

    group = Map.keys(states)
    twice = Harness.sync_round(module, Harness.sync_round(module, states, group), group)
    duplicate_stable? = Harness.reads(module, twice) == reads

    info = %{
      property: :idempotence,
      reads: reads,
      self_join_stable: self_join_stable?,
      duplicate_round_stable: duplicate_stable?
    }

    if self_join_stable? and duplicate_stable?, do: {:ok, info}, else: {:error, info}
  end

  def run_property(module, :no_resurrection, trace, schedule) do
    case stale_snapshot(module, trace) do
      nil ->
        :skip

      {key, stale} ->
        states = Harness.run(module, trace, schedule)
        reads = Harness.reads(module, states)

        if map_reads?(reads) do
          resurrected =
            Enum.filter(states, fn {replica, state} ->
              key not in Map.keys(reads[replica]) and
                key in Map.keys(module.read(module.join(state, stale, [key])))
            end)
            |> Enum.map(fn {replica, _state} -> replica end)

          info = %{
            property: :no_resurrection,
            key: key,
            reads: reads,
            resurrected_in: resurrected
          }

          if resurrected == [], do: {:ok, info}, else: {:error, info}
        else
          :skip
        end
    end
  end

  @doc """
  Seeded property run over generated compress-aware traces and schedules
  (`StreamData.check_all/3`). Options: `:initial_seed` (required 3-int
  tuple), `:max_runs` (default 50), `:compress_aware` (default true).

  Returns `{:ok, %{property, seed, runs}}` or
  `{:error, %{shrunk_failure, seed, nodes_visited, successful_runs}}` where
  `shrunk_failure` is `%{module, trace, schedule, property_result}` for the
  smallest failing input found. Raises `Crdtcheck.Interface.MissingCallbacks`
  when the module misses a required callback.
  """
  def check_all(module, property \\ :spec, opts \\ []) do
    Interface.validate!(module)
    seed = Keyword.fetch!(opts, :initial_seed)
    max_runs = Keyword.get(opts, :max_runs, 50)
    compress_aware = Keyword.get(opts, :compress_aware, true)
    include_compress = Keyword.get(opts, :include_compress, true)

    generator =
      StreamData.bind(
        Gen.trace_generator(compress_aware: compress_aware, include_compress: include_compress),
        fn trace ->
          StreamData.map(Gen.schedule_generator(trace.replicas), fn schedule ->
            {trace, schedule}
          end)
        end
      )

    check = fn {trace, schedule} ->
      case run_property(module, property, trace, schedule) do
        {:ok, info} ->
          {:ok, info}

        :skip ->
          {:ok, %{property: property, skipped: true}}

        {:error, info} ->
          {:error, %{module: module, trace: trace, schedule: schedule, property_result: info}}
      end
    end

    case StreamData.check_all(generator, [initial_seed: seed, max_runs: max_runs], check) do
      {:ok, _metadata} ->
        {:ok, %{property: property, seed: seed, runs: max_runs}}

      {:error, metadata} ->
        {:error,
         %{
           shrunk_failure: metadata.shrunk_failure,
           seed: seed,
           nodes_visited: metadata.nodes_visited,
           successful_runs: metadata.successful_runs
         }}
    end
  end

  @doc """
  Per-replica, per-key diff between real and oracle reads:
  `%{replica => %{key => %{expected, actual}}}` (empty when they agree).
  """
  def oracle_diff(reads, oracle_reads) do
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

  defp run_reads(module, trace, schedule) do
    module |> Harness.run(trace, schedule) |> then(&Harness.reads(module, &1))
  end

  defp map_reads?(reads), do: Enum.all?(reads, fn {_replica, read} -> is_map(read) end)

  defp stale_snapshot(module, %{ops: ops} = trace) do
    case Enum.find_index(ops, fn
           {:remove, _replica, _key} -> true
           _other -> false
         end) do
      nil ->
        nil

      index ->
        {:remove, replica, key} = Enum.at(ops, index)
        prefix = %{trace | ops: Enum.take(ops, index)}
        {key, Harness.execute(module, prefix)[replica]}
    end
  end
end
