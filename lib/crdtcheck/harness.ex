defmodule Crdtcheck.Harness do
  @moduledoc """
  Pure replica harness (architecture §3.3).

  Local execution applies each op exactly as the engine does
  (`delta = apply(module, fun, [key | rest] ++ [node_id, state])`, then
  `state' = join(state, delta, [key])`); no delivery happens during
  execution. Sync is the rounds protocol only: in each round every replica
  joins every other's **current full state** (snapshot semantics), mirroring
  engine Merkle anti-entropy. `run/3` executes, runs any partitioned rounds,
  then heals with two full rounds (quiescence). Same trace and schedule
  always produce the same states.
  """

  @default_schedule %{partition_groups: :full, heal_after_rounds: 0}

  @doc "Default schedule: full sync, no partitioned prefix."
  def default_schedule, do: @default_schedule

  @doc "Execute a trace locally. Returns `%{replica_id => state}`."
  def execute(module, %{replicas: replicas, ops: ops}) do
    initial = Map.new(replicas, fn replica -> {replica, module.new()} end)

    Enum.reduce(ops, initial, fn op, states -> apply_op(module, states, op) end)
  end

  @doc """
  Run a trace and a schedule to quiescence. Returns `%{replica_id => state}`.
  Partitioned rounds (if the schedule has groups) run first, then two full
  rounds heal every partition.
  """
  def run(module, trace, schedule \\ @default_schedule) do
    replicas = execute(module, trace)
    replicas = partitioned_rounds(module, replicas, schedule)
    Enum.reduce(1..2, replicas, fn _, states -> sync_round(module, states, Map.keys(states)) end)
  end

  @doc "One sync round over one group of replicas, from a snapshot of current states."
  def sync_round(module, states, group) do
    snapshot = states
    keys = all_keys(module, snapshot, group)

    Map.new(group, fn replica ->
      joined =
        Enum.reduce(group, snapshot[replica], fn other, state ->
          module.join(state, snapshot[other], keys)
        end)

      {replica, joined}
    end)
    |> then(fn joined_group -> Map.merge(states, joined_group) end)
  end

  @doc "Read projections: `%{replica_id => read}`."
  def reads(module, states) do
    Map.new(states, fn {replica, state} -> {replica, module.read(state)} end)
  end

  defp apply_op(module, states, {:add, replica, key, value}) do
    state = states[replica]
    delta = apply(module, :add, [key, value, replica, state])
    Map.put(states, replica, module.join(state, delta, [key]))
  end

  defp apply_op(module, states, {:remove, replica, key}) do
    state = states[replica]
    delta = apply(module, :remove, [key, replica, state])
    Map.put(states, replica, module.join(state, delta, [key]))
  end

  defp apply_op(module, states, {:compress, replica}) do
    Map.update!(states, replica, fn state -> module.compress_dots(state) end)
  end

  defp partitioned_rounds(_module, states, %{partition_groups: :full}), do: states

  defp partitioned_rounds(module, states, %{
         partition_groups: groups,
         heal_after_rounds: rounds
       }) do
    Enum.reduce(List.duplicate(:round, rounds), states, fn _, current ->
      Enum.reduce(groups, current, fn group, acc ->
        sync_round(module, acc, group)
      end)
    end)
  end

  defp all_keys(module, states, group) do
    group
    |> Enum.flat_map(fn replica -> Map.keys(module.read(states[replica])) end)
    |> Enum.uniq()
  end
end
