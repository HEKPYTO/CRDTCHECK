defmodule Crdtcheck.TestSupport.MutantGCounterSumJoin do
  @moduledoc "Normative mutant 2: GCounter join sums per-node counts instead of taking max."
  alias Crdtcheck.Models.GCounter

  defdelegate new, to: GCounter
  defdelegate increment(node_id, state), to: GCounter
  defdelegate compress_dots(state), to: GCounter
  defdelegate read(state), to: GCounter
  defdelegate read(state, key), to: GCounter
  defdelegate node_ids_in_use(state), to: GCounter

  def join(%GCounter{} = a, %GCounter{} = b, _keys) do
    %GCounter{counts: Map.merge(a.counts, b.counts, fn _node, x, y -> x + y end)}
  end
end

defmodule Crdtcheck.TestSupport.MutantGCounterMaxTotalJoin do
  @moduledoc "Normative mutant 3: GCounter join keeps only the whole vector with the larger total."
  alias Crdtcheck.Models.GCounter

  defdelegate new, to: GCounter
  defdelegate increment(node_id, state), to: GCounter
  defdelegate compress_dots(state), to: GCounter
  defdelegate read(state), to: GCounter
  defdelegate read(state, key), to: GCounter
  defdelegate node_ids_in_use(state), to: GCounter

  def join(%GCounter{} = a, %GCounter{} = b, _keys) do
    if Enum.sum(Map.values(a.counts)) >= Enum.sum(Map.values(b.counts)), do: a, else: b
  end
end

defmodule Crdtcheck.TestSupport.MutantORSetPartialRemove do
  @moduledoc "Normative mutant 4: ORSet remove drops only one dot for the element."
  alias Crdtcheck.Models.ORSet

  defdelegate new, to: ORSet
  defdelegate add(element, node_id, state), to: ORSet
  defdelegate join(a, b, keys), to: ORSet
  defdelegate compress_dots(state), to: ORSet
  defdelegate read(state), to: ORSet
  defdelegate read(state, element), to: ORSet
  defdelegate node_ids_in_use(state), to: ORSet

  def remove(element, _node_id, %ORSet{} = state) do
    dots =
      case Enum.filter(state.dots, fn {elem, _tag} -> elem == element end) do
        [] -> state.dots
        [first | _rest] -> MapSet.delete(state.dots, first)
      end

    %ORSet{state | dots: dots}
  end
end

defmodule Crdtcheck.TestSupport.MutantORSetTagReuse do
  @moduledoc "Normative mutant 5: ORSet add always reuses tag seq 1 per node."
  alias Crdtcheck.Models.ORSet

  defdelegate new, to: ORSet
  defdelegate remove(element, node_id, state), to: ORSet
  defdelegate join(a, b, keys), to: ORSet
  defdelegate compress_dots(state), to: ORSet
  defdelegate read(state), to: ORSet
  defdelegate read(state, element), to: ORSet
  defdelegate node_ids_in_use(state), to: ORSet

  def add(element, node_id, %ORSet{} = state) do
    dot = {element, {node_id, 1}}
    %ORSet{dots: MapSet.put(state.dots, dot), context: MapSet.put(state.context, dot)}
  end
end

defmodule Crdtcheck.TestSupport.MutantLWWInverted do
  @moduledoc "Normative mutant 6: LWWRegister tie-break inverted (minimum wins)."
  alias Crdtcheck.Models.LWWRegister

  defdelegate new, to: LWWRegister
  defdelegate write(value, timestamp, node_id, state), to: LWWRegister
  defdelegate compress_dots(state), to: LWWRegister
  defdelegate read(state), to: LWWRegister
  defdelegate read(state, key), to: LWWRegister
  defdelegate node_ids_in_use(state), to: LWWRegister

  def join(%LWWRegister{} = a, %LWWRegister{} = b, _keys) do
    entry =
      [a.entry, b.entry]
      |> Enum.reject(&is_nil/1)
      |> Enum.min_by(fn entry -> {entry.timestamp, entry.node_id} end, fn -> nil end)

    %LWWRegister{entry: entry}
  end
end

defmodule Crdtcheck.TestSupport.MutantPNClamp do
  @moduledoc "Normative mutant 8: PN-Counter decrement is clamped away at zero."
  alias Crdtcheck.Models.PNCounter

  defdelegate new, to: PNCounter
  defdelegate increment(node_id, state), to: PNCounter
  defdelegate join(a, b, keys), to: PNCounter
  defdelegate compress_dots(state), to: PNCounter
  defdelegate read(state), to: PNCounter
  defdelegate read(state, key), to: PNCounter
  defdelegate node_ids_in_use(state), to: PNCounter

  def decrement(node_id, %PNCounter{} = state) do
    if PNCounter.read(state) <= 0, do: state, else: PNCounter.decrement(node_id, state)
  end
end
