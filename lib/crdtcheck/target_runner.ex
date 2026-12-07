defmodule Crdtcheck.TargetRunner do
  @moduledoc """
  Seeded rounds runner for `Crdtcheck.Target` modules.

  Supports `:spec`, `:convergence`, `:heal_equivalence`, and `:idempotence`.
  `:no_resurrection` is target-specific; `run_property/4` returns `:skip` for
  it, and `check_all/2` reports it as an unsupported failure. The target owns
  its trace generator and independent oracle; this runner owns the partition
  rounds and two full heal rounds.
  """

  alias Crdtcheck.Gen

  @properties [:spec, :convergence, :heal_equivalence, :idempotence, :no_resurrection]

  @doc "Supported property names."
  def properties, do: @properties

  @doc "Run one property over a trace and schedule."
  def run_property(target, property, trace, schedule)

  def run_property(target, :spec, trace, schedule) do
    reads = target |> run(trace, schedule) |> reads_for(target)
    expected = target.oracle(trace, schedule)
    diff = diff(reads, expected)
    info = %{property: :spec, reads: reads, oracle_reads: expected, oracle_diff: diff}
    if diff == %{}, do: {:ok, info}, else: {:error, info}
  end

  def run_property(target, :convergence, trace, schedule) do
    reads = target |> run(trace, schedule) |> reads_for(target)
    info = %{property: :convergence, reads: reads}

    if reads |> Map.values() |> Enum.uniq() |> length() <= 1 do
      {:ok, info}
    else
      {:error, info}
    end
  end

  def run_property(target, :heal_equivalence, trace, schedule) do
    partitioned = target |> run(trace, schedule) |> reads_for(target)

    full =
      target |> run(trace, %{partition_groups: :full, heal_after_rounds: 0}) |> reads_for(target)

    info = %{property: :heal_equivalence, partitioned_reads: partitioned, full_reads: full}
    if partitioned == full, do: {:ok, info}, else: {:error, info}
  end

  def run_property(target, :idempotence, trace, schedule) do
    states = run(target, trace, schedule)
    reads = reads_for(states, target)
    executed = execute(target, trace)

    self_join_stable? =
      Enum.all?(executed, fn {_replica, state} ->
        target.read(target.join(state, state)) == target.read(state)
      end)

    group = Map.keys(states)
    twice = sync_round(target, sync_round(target, states, group), group)
    duplicate_stable? = reads_for(twice, target) == reads

    info = %{
      property: :idempotence,
      reads: reads,
      self_join_stable: self_join_stable?,
      duplicate_round_stable: duplicate_stable?
    }

    if self_join_stable? and duplicate_stable?, do: {:ok, info}, else: {:error, info}
  end

  def run_property(_target, :no_resurrection, _trace, _schedule), do: :skip

  @doc """
  Seeded property run with a target-owned trace generator and the shared
  schedule generator. Returns the same result shape as
  `Crdtcheck.Properties.check_all/3`.
  """
  def check_all(target, opts \\ []) do
    seed = Keyword.fetch!(opts, :initial_seed)
    property = Keyword.get(opts, :property, :spec)
    max_runs = Keyword.get(opts, :max_runs, 50)

    if property == :no_resurrection do
      {:error,
       %{
         target: target,
         property: property,
         seed: seed,
         message:
           "target #{inspect(target)} property :no_resurrection is not supported; returning a failing result"
       }}
    else
      do_check_all(target, property, seed, max_runs, opts)
    end
  end

  @doc "Replay a target failure from its shrunk trace and schedule."
  def replay(%{target: target, property: property, trace: trace, schedule: schedule}) do
    run_property(target, property, trace, schedule)
  end

  def replay(%{target: target, property: property, shrunk_failure: failure}) do
    {trace, schedule} = replay_input(failure)
    run_property(target, property, trace, schedule)
  end

  defp do_check_all(target, property, seed, max_runs, opts) do
    generator =
      StreamData.bind(target.trace_generator(opts), fn trace ->
        StreamData.map(Gen.schedule_generator(trace.replicas), fn schedule ->
          {trace, schedule}
        end)
      end)

    check = fn {trace, schedule} ->
      case run_property(target, property, trace, schedule) do
        {:ok, info} ->
          {:ok, info}

        :skip ->
          {:ok, %{property: property, skipped: true}}

        {:error, info} ->
          message =
            "target #{inspect(target)} property #{inspect(property)} failed (seed #{inspect(seed)})"

          {:error,
           %{
             target: target,
             trace: trace,
             schedule: schedule,
             property: property,
             property_result: info,
             message: message
           }}
      end
    end

    case StreamData.check_all(generator, [initial_seed: seed, max_runs: max_runs], check) do
      {:ok, _metadata} ->
        {:ok, %{property: property, seed: seed, runs: max_runs}}

      {:error, metadata} ->
        {:error,
         %{
           target: target,
           seed: seed,
           property: property,
           shrunk_failure: normalize_failure(metadata.shrunk_failure),
           nodes_visited: metadata.nodes_visited,
           successful_runs: metadata.successful_runs,
           message:
             "target #{inspect(target)} property #{inspect(property)} failed (seed #{inspect(seed)})"
         }}
    end
  end

  defp normalize_failure({trace, schedule}), do: %{trace: trace, schedule: schedule}
  defp normalize_failure(other), do: other

  defp replay_input(%{trace: trace, schedule: schedule}), do: {trace, schedule}
  defp replay_input([trace, schedule]), do: {trace, schedule}
  defp replay_input({trace, schedule}), do: {trace, schedule}
  defp replay_input(other), do: raise("target failure has no replay input: #{inspect(other)}")

  @doc "Execute a trace and schedule to quiescence."
  def run(target, trace, schedule) do
    states = execute(target, trace)
    states = partitioned_rounds(target, states, schedule)
    Enum.reduce(1..2, states, fn _, current -> sync_round(target, current, Map.keys(current)) end)
  end

  @doc "Execute operations without synchronization."
  def execute(target, trace) do
    initial = Map.new(trace.replicas, fn replica -> {replica, target.new()} end)

    Enum.reduce(trace.ops, initial, fn op, states ->
      replica = target.op_replica(op)
      Map.update!(states, replica, fn state -> target.apply_op(state, op) end)
    end)
  end

  @doc "One full-state sync round over a group."
  def sync_round(target, states, group) do
    snapshot = states

    Map.new(group, fn replica ->
      joined =
        Enum.reduce(group, snapshot[replica], fn other, state ->
          target.join(state, snapshot[other])
        end)

      {replica, joined}
    end)
    |> then(fn joined_group -> Map.merge(states, joined_group) end)
  end

  defp partitioned_rounds(_target, states, %{partition_groups: :full}), do: states

  defp partitioned_rounds(target, states, %{partition_groups: groups, heal_after_rounds: rounds}) do
    Enum.reduce(List.duplicate(:round, rounds), states, fn _, current ->
      Enum.reduce(groups, current, fn group, acc -> sync_round(target, acc, group) end)
    end)
  end

  defp reads_for(states, target) do
    Map.new(states, fn {replica, state} -> {replica, target.read(state)} end)
  end

  defp diff(reads, expected) do
    Map.new(reads, fn {replica, actual} ->
      {replica, %{expected: Map.get(expected, replica), actual: actual}}
    end)
    |> Enum.reject(fn {_replica, %{expected: expected, actual: actual}} -> expected == actual end)
    |> Map.new()
  end
end
