defmodule Crdtcheck.Models.GCounter do
  @moduledoc """
  Reference G-Counter fixture. Not for production.

  Per-node counts; join takes the per-node maximum (idempotent under
  duplicate delivery). Specification at quiescence: total increments.
  """

  defstruct [:counts]

  def new, do: %__MODULE__{counts: %{}}

  def increment(node_id, %__MODULE__{} = state) do
    %__MODULE__{counts: Map.update(state.counts, node_id, 1, &(&1 + 1))}
  end

  def join(%__MODULE__{} = a, %__MODULE__{} = b, _keys) do
    counts = Map.merge(a.counts, b.counts, fn _node, x, y -> max(x, y) end)
    %__MODULE__{counts: counts}
  end

  def compress_dots(%__MODULE__{} = state) do
    %__MODULE__{counts: Map.reject(state.counts, fn {_node, count} -> count == 0 end)}
  end

  def read(%__MODULE__{} = state), do: state.counts |> Map.values() |> Enum.sum()
  def read(state, _key), do: read(state)

  def node_ids_in_use(%__MODULE__{} = state), do: state.counts |> Map.keys() |> MapSet.new()
end
