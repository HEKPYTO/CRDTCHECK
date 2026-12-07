defmodule Crdtcheck.Oracle do
  @moduledoc """
  Independent spec oracle (architecture §3.4, normative).

  Abstract id-set model of add-wins / observed-remove semantics, executed in
  lockstep with the harness: an add mints id = its op index, a remove records
  the author's currently seen element ids for the key, a compress is a no-op,
  and sync rounds use the abstract join
  `(A∩B) ∪ (A\\ctxB) ∪ (B\\ctxA)` on id sets per key. Expected read per key is
  the surviving element with max add order (op index).

  This module never calls CRDT module code. Divergence between oracle reads
  and real reads is a property failure; on unmutated code it indicts the
  oracle first.
  """

  @default_schedule %{partition_groups: :full, heal_after_rounds: 0}

  @doc """
  Expected reads for a trace and schedule: `%{replica_id => %{key => value}}`.
  """
  def run(%{replicas: replicas, ops: ops}, schedule \\ @default_schedule) do
    states = Map.new(replicas, fn replica -> {replica, empty()} end)

    states =
      ops
      |> Enum.with_index()
      |> Enum.reduce(states, fn {op, index}, acc -> apply_op(acc, op, index) end)

    states = partitioned_rounds(states, schedule)
    states = Enum.reduce(1..2, states, fn _, acc -> sync_round(acc, Map.keys(acc)) end)
    Map.new(states, fn {replica, state} -> {replica, read(state)} end)
  end

  defp empty, do: %{context: MapSet.new(), entries: %{}}

  defp apply_op(states, {:add, replica, key, value}, index) do
    Map.update!(states, replica, fn state ->
      entries =
        Map.update(state.entries, key, %{index => {value, index}}, fn per_key ->
          Map.put(per_key, index, {value, index})
        end)

      %{context: MapSet.put(state.context, index), entries: entries}
    end)
  end

  defp apply_op(states, {:remove, replica, key}, _index) do
    Map.update!(states, replica, fn state ->
      %{state | entries: Map.delete(state.entries, key)}
    end)
  end

  defp apply_op(states, {:compress, _replica}, _index), do: states

  defp partitioned_rounds(states, %{partition_groups: :full}), do: states

  defp partitioned_rounds(states, %{partition_groups: groups, heal_after_rounds: rounds}) do
    Enum.reduce(List.duplicate(:round, rounds), states, fn _, current ->
      Enum.reduce(groups, current, fn group, acc -> sync_round(acc, group) end)
    end)
  end

  defp sync_round(states, group) do
    snapshot = states

    joined =
      Map.new(group, fn replica ->
        state =
          Enum.reduce(group, snapshot[replica], fn other, acc ->
            join(acc, snapshot[other])
          end)

        {replica, state}
      end)

    Map.merge(states, joined)
  end

  defp join(a, b) do
    keys = MapSet.union(MapSet.new(Map.keys(a.entries)), MapSet.new(Map.keys(b.entries)))

    entries =
      Map.new(keys, fn key ->
        ids_a = a.entries |> Map.get(key, %{}) |> Map.keys() |> MapSet.new()
        ids_b = b.entries |> Map.get(key, %{}) |> Map.keys() |> MapSet.new()

        surviving =
          ids_a
          |> MapSet.intersection(ids_b)
          |> MapSet.union(MapSet.difference(ids_a, b.context))
          |> MapSet.union(MapSet.difference(ids_b, a.context))

        per_key =
          surviving
          |> MapSet.to_list()
          |> Map.new(fn id ->
            {id, Map.get(a.entries[key] || %{}, id) || Map.get(b.entries[key] || %{}, id)}
          end)

        {key, per_key}
      end)
      |> Enum.reject(fn {_key, per_key} -> map_size(per_key) == 0 end)
      |> Map.new()

    %{context: MapSet.union(a.context, b.context), entries: entries}
  end

  defp read(state) do
    Map.new(state.entries, fn {key, per_key} ->
      {value, _order} =
        Enum.max_by(per_key, fn {id, {_value, order}} -> {order, id} end) |> elem(1)

      {key, value}
    end)
  end
end
