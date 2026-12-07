defmodule Crdtcheck.TestSupport.RiakOrSetTarget do
  @moduledoc """
  Test-only target adapter for the real `riak_dt` ORSet (`:riak_dt_orset`).

  Ops are `{:add, replica, element}` and `{:remove, replica, element}`.
  The oracle below is independent: it runs the same trace and schedule
  through `Crdtcheck.Models.ORSet` and never calls the Riak module.

  Riak quirk handled here: removing an element the replica has not seen
  returns `{:error, {:precondition, {:not_present, element}}}` instead of
  succeeding, so that case is mapped to a no-op. `riak_dt` mints a fresh
  random token per add and ignores the actor, so replica identity is only
  carried for API shape.
  """
  @behaviour Crdtcheck.Target

  alias Crdtcheck.Models.ORSet
  alias Crdtcheck.TargetRunner

  @elements [:a, :b, :c]

  def new, do: :riak_dt_orset.new()

  def op_replica({:add, replica, _element}), do: replica
  def op_replica({:remove, replica, _element}), do: replica

  def apply_op(state, {:add, replica, element}) do
    {:ok, next} = :riak_dt_orset.update({:add, element}, actor(replica), state)
    next
  end

  def apply_op(state, {:remove, replica, element}) do
    case :riak_dt_orset.update({:remove, element}, actor(replica), state) do
      {:ok, next} -> next
      {:error, {:precondition, {:not_present, ^element}}} -> state
    end
  end

  def join(a, b), do: :riak_dt_orset.merge(a, b)

  def read(state), do: state |> :riak_dt_orset.value() |> MapSet.new()

  @doc "StreamData generator of ORSet traces: `%{replicas: ids, ops: ops}`."
  def trace_generator(opts \\ []) do
    max_replicas = Keyword.get(opts, :max_replicas, 3)

    unless is_integer(max_replicas) and max_replicas > 0 do
      raise ArgumentError, "max_replicas must be a positive integer"
    end

    StreamData.bind(StreamData.integer(1..max_replicas), fn n ->
      replicas = Enum.to_list(1..n)
      StreamData.map(op_list_generator(replicas), fn ops -> %{replicas: replicas, ops: ops} end)
    end)
  end

  @doc """
  Independent expected reads: run the trace and schedule through
  `Crdtcheck.Models.ORSet` in lockstep with the harness rounds protocol.
  Returns `%{replica_id => MapSet.t(element)}`.
  """
  def oracle(%{replicas: replicas, ops: ops}, schedule) do
    states = Map.new(replicas, fn replica -> {replica, ORSet.new()} end)

    states =
      Enum.reduce(ops, states, fn op, acc ->
        replica = op_replica(op)
        Map.update!(acc, replica, fn state -> apply_oracle_op(state, op) end)
      end)

    states = partitioned_rounds(states, schedule)
    states = Enum.reduce(1..2, states, fn _, acc -> sync_round(acc, Map.keys(acc)) end)
    Map.new(states, fn {replica, state} -> {replica, ORSet.read(state)} end)
  end

  def check_all(opts), do: TargetRunner.check_all(__MODULE__, opts)

  defp actor(replica), do: "replica-#{replica}"

  defp apply_oracle_op(state, {:add, replica, element}), do: ORSet.add(element, replica, state)

  defp apply_oracle_op(state, {:remove, replica, element}),
    do: ORSet.remove(element, replica, state)

  defp op_list_generator(replicas) do
    StreamData.list_of(op_generator(replicas), min_length: 1, max_length: 12)
  end

  defp op_generator(replicas) do
    add =
      {5,
       StreamData.bind(StreamData.member_of(replicas), fn replica ->
         StreamData.map(StreamData.member_of(@elements), fn element ->
           {:add, replica, element}
         end)
       end)}

    remove =
      {2,
       StreamData.bind(StreamData.member_of(replicas), fn replica ->
         StreamData.map(StreamData.member_of(@elements), fn element ->
           {:remove, replica, element}
         end)
       end)}

    StreamData.frequency([add, remove])
  end

  defp partitioned_rounds(states, %{partition_groups: :full}), do: states

  defp partitioned_rounds(states, %{partition_groups: groups, heal_after_rounds: rounds}) do
    Enum.reduce(List.duplicate(:round, rounds), states, fn _, current ->
      Enum.reduce(groups, current, fn group, acc -> sync_round(acc, group) end)
    end)
  end

  defp sync_round(states, group) do
    snapshot = states

    group
    |> Enum.map(fn replica ->
      joined =
        Enum.reduce(group, snapshot[replica], fn other, state ->
          ORSet.join(state, snapshot[other], [])
        end)

      {replica, joined}
    end)
    |> Map.new()
    |> then(fn joined_group -> Map.merge(states, joined_group) end)
  end
end
