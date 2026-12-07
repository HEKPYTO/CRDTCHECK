defmodule Crdtcheck.Models.PNCounter do
  @moduledoc """
  Reference PN-Counter fixture. Not for production.

  Separate per-node increment and decrement vectors, joined per-node by
  maximum. Specification at quiescence: algebraic sum, which may be
  negative (decrements below zero are not clamped away).
  """

  defstruct [:p, :n]

  def new, do: %__MODULE__{p: %{}, n: %{}}

  def increment(node_id, %__MODULE__{} = state) do
    %__MODULE__{state | p: Map.update(state.p, node_id, 1, &(&1 + 1))}
  end

  def decrement(node_id, %__MODULE__{} = state) do
    %__MODULE__{state | n: Map.update(state.n, node_id, 1, &(&1 + 1))}
  end

  def join(%__MODULE__{} = a, %__MODULE__{} = b, _keys) do
    join_max = fn x, y -> Map.merge(x, y, fn _node, u, v -> max(u, v) end) end
    %__MODULE__{p: join_max.(a.p, b.p), n: join_max.(a.n, b.n)}
  end

  def compress_dots(%__MODULE__{} = state) do
    prune = fn counts -> Map.reject(counts, fn {_node, count} -> count == 0 end) end
    %__MODULE__{p: prune.(state.p), n: prune.(state.n)}
  end

  def read(%__MODULE__{} = state) do
    Enum.sum(Map.values(state.p)) - Enum.sum(Map.values(state.n))
  end

  def read(state, _key), do: read(state)

  def node_ids_in_use(%__MODULE__{} = state) do
    MapSet.union(MapSet.new(Map.keys(state.p)), MapSet.new(Map.keys(state.n)))
  end
end
