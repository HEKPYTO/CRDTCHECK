defmodule Crdtcheck.Models.ORSet do
  @moduledoc """
  Reference observed-remove set fixture. Not for production.

  Each add mints a fresh dot `{element, {node, seq}}`; remove drops the
  dots the remover has seen. Join is the add-wins formula
  `(A∩B) ∪ (A\\ctxB) ∪ (B\\ctxA)` over dots. Specification at quiescence:
  an element is present iff some add dot survives every observed remove.
  """

  defstruct [:dots, :context]

  def new, do: %__MODULE__{dots: MapSet.new(), context: MapSet.new()}

  def add(element, node_id, %__MODULE__{} = state) do
    dot = {element, {node_id, next_seq(state, node_id)}}

    %__MODULE__{
      dots: MapSet.put(state.dots, dot),
      context: MapSet.put(state.context, dot)
    }
  end

  def remove(element, _node_id, %__MODULE__{} = state) do
    dots = state.dots |> Enum.reject(fn {elem, _tag} -> elem == element end) |> MapSet.new()
    %__MODULE__{state | dots: dots}
  end

  def join(%__MODULE__{} = a, %__MODULE__{} = b, _keys) do
    dots =
      a.dots
      |> MapSet.intersection(b.dots)
      |> MapSet.union(MapSet.difference(a.dots, b.context))
      |> MapSet.union(MapSet.difference(b.dots, a.context))

    %__MODULE__{dots: dots, context: MapSet.union(a.context, b.context)}
  end

  def compress_dots(%__MODULE__{} = state), do: state

  def read(%__MODULE__{} = state) do
    state.dots |> Enum.map(fn {elem, _tag} -> elem end) |> MapSet.new()
  end

  def read(%__MODULE__{} = state, element), do: element in read(state)

  def node_ids_in_use(%__MODULE__{} = state) do
    state.context
    |> Enum.map(fn {_elem, {node_id, _seq}} -> node_id end)
    |> MapSet.new()
  end

  defp next_seq(state, node_id) do
    seqs =
      state.context
      |> Enum.filter(fn {_elem, {node, _seq}} -> node == node_id end)
      |> Enum.map(fn {_elem, {_node, seq}} -> seq end)

    case seqs do
      [] -> 1
      _ -> Enum.max(seqs) + 1
    end
  end
end
