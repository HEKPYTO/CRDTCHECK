defmodule Crdtcheck.TestSupport.AwlwwFixture do
  @moduledoc """
  Minimal unmutated AW-LWW map implementing the duck interface, for Phase 1
  fixture tests. Not shipped semantics: a test fixture only.

  State: active element dots, causal context (all dots ever seen), and
  entries `%{key => [%{dot, value, ts}]}`. `compress_dots/1` keeps only the
  winner entry per key and drops losing dots from the active set (context
  keeps them, so losers cannot resurrect through a later join).
  """

  defstruct [:dots, :context, :entries]

  def new, do: %__MODULE__{dots: MapSet.new(), context: MapSet.new(), entries: %{}}

  def add(key, value, node_id, %__MODULE__{} = state) do
    dot = {node_id, next_counter(state, node_id)}
    entry = %{dot: dot, value: value, ts: :erlang.unique_integer([:monotonic, :positive])}

    %__MODULE__{
      dots: MapSet.put(state.dots, dot),
      context: MapSet.put(state.context, dot),
      entries: Map.update(state.entries, key, [entry], &[entry | &1])
    }
  end

  def remove(key, _node_id, %__MODULE__{} = state) do
    removed = state.entries |> Map.get(key, []) |> Enum.map(& &1.dot) |> MapSet.new()

    %__MODULE__{
      dots: MapSet.difference(state.dots, removed),
      context: state.context,
      entries: Map.delete(state.entries, key)
    }
  end

  def join(%__MODULE__{} = a, %__MODULE__{} = b, _keys) do
    context = MapSet.union(a.context, b.context)

    dots =
      a.dots
      |> MapSet.intersection(b.dots)
      |> MapSet.union(MapSet.difference(a.dots, b.context))
      |> MapSet.union(MapSet.difference(b.dots, a.context))

    entries =
      (Map.keys(a.entries) ++ Map.keys(b.entries))
      |> Enum.uniq()
      |> Map.new(fn key ->
        merged =
          (Map.get(a.entries, key, []) ++ Map.get(b.entries, key, []))
          |> Enum.filter(fn entry -> MapSet.member?(dots, entry.dot) end)
          |> Enum.uniq_by(& &1.dot)

        {key, merged}
      end)
      |> Enum.reject(fn {_key, entries} -> entries == [] end)
      |> Map.new()

    %__MODULE__{dots: dots, context: context, entries: entries}
  end

  def compress_dots(%__MODULE__{} = state) do
    entries =
      Map.new(state.entries, fn {key, per_key} ->
        {key, [Enum.max_by(per_key, & &1.ts)]}
      end)

    dots =
      entries
      |> Map.values()
      |> List.flatten()
      |> Enum.map(& &1.dot)
      |> MapSet.new()

    %__MODULE__{state | entries: entries, dots: dots}
  end

  def read(%__MODULE__{} = state) do
    Map.new(state.entries, fn {key, per_key} ->
      {key, Enum.max_by(per_key, & &1.ts).value}
    end)
  end

  def read(%__MODULE__{} = state, key) do
    case Map.get(state.entries, key) do
      [] -> nil
      nil -> nil
      per_key -> Enum.max_by(per_key, & &1.ts).value
    end
  end

  def node_ids_in_use(%__MODULE__{} = state) do
    state.context
    |> MapSet.union(state.dots)
    |> Enum.map(fn {node_id, _counter} -> node_id end)
    |> MapSet.new()
  end

  defp next_counter(state, node_id) do
    counters =
      state.context
      |> MapSet.union(state.dots)
      |> Enum.filter(fn {node, _counter} -> node == node_id end)
      |> Enum.map(fn {_node, counter} -> counter end)

    case counters do
      [] -> 1
      _ -> Enum.max(counters) + 1
    end
  end
end

defmodule Crdtcheck.TestSupport.NoCompressFixture do
  @moduledoc "AWLWWMap fixture whose compress_dots/1 raises; asserts compress options are forwarded."
  alias Crdtcheck.TestSupport.AwlwwFixture

  defdelegate new, to: AwlwwFixture
  defdelegate add(key, value, node_id, state), to: AwlwwFixture
  defdelegate remove(key, node_id, state), to: AwlwwFixture
  defdelegate join(a, b, keys), to: AwlwwFixture
  defdelegate read(state), to: AwlwwFixture
  defdelegate read(state, key), to: AwlwwFixture

  def compress_dots(_state), do: raise("compress_dots must not be called")
end

defmodule Crdtcheck.TestSupport.MissingStub do
  @moduledoc "Only `new/0`; used to assert the exact missing-callback list."
  def new, do: %{}
end

defmodule Crdtcheck.TestSupport.MutantRemove do
  @moduledoc "M1 class: remove does not invalidate dots (returns state unchanged)."
  alias Crdtcheck.TestSupport.AwlwwFixture

  defdelegate new, to: AwlwwFixture
  defdelegate add(key, value, node_id, state), to: AwlwwFixture
  defdelegate join(a, b, keys), to: AwlwwFixture
  defdelegate compress_dots(state), to: AwlwwFixture
  defdelegate read(state), to: AwlwwFixture
  defdelegate read(state, key), to: AwlwwFixture
  defdelegate node_ids_in_use(state), to: AwlwwFixture

  def remove(_key, _node_id, state), do: state
end

defmodule Crdtcheck.TestSupport.MutantJoin do
  @moduledoc "M4 class: join drops the intersection of active dots."
  alias Crdtcheck.TestSupport.AwlwwFixture

  defdelegate new, to: AwlwwFixture
  defdelegate add(key, value, node_id, state), to: AwlwwFixture
  defdelegate remove(key, node_id, state), to: AwlwwFixture
  defdelegate compress_dots(state), to: AwlwwFixture
  defdelegate read(state), to: AwlwwFixture
  defdelegate read(state, key), to: AwlwwFixture
  defdelegate node_ids_in_use(state), to: AwlwwFixture

  def join(%AwlwwFixture{} = a, %AwlwwFixture{} = b, _keys) do
    context = MapSet.union(a.context, b.context)

    dots =
      a.dots
      |> MapSet.difference(b.context)
      |> MapSet.union(MapSet.difference(b.dots, a.context))

    entries =
      (Map.keys(a.entries) ++ Map.keys(b.entries))
      |> Enum.uniq()
      |> Map.new(fn key ->
        merged =
          (Map.get(a.entries, key, []) ++ Map.get(b.entries, key, []))
          |> Enum.filter(fn entry -> MapSet.member?(dots, entry.dot) end)
          |> Enum.uniq_by(& &1.dot)

        {key, merged}
      end)
      |> Enum.reject(fn {_key, entries} -> entries == [] end)
      |> Map.new()

    %AwlwwFixture{dots: dots, context: context, entries: entries}
  end
end

defmodule Crdtcheck.TestSupport.MutantCompress do
  @moduledoc "M5 class: compress keeps the minimum-timestamp entry per key instead of the winner."
  alias Crdtcheck.TestSupport.AwlwwFixture

  defdelegate new, to: AwlwwFixture
  defdelegate add(key, value, node_id, state), to: AwlwwFixture
  defdelegate remove(key, node_id, state), to: AwlwwFixture
  defdelegate join(a, b, keys), to: AwlwwFixture
  defdelegate read(state), to: AwlwwFixture
  defdelegate read(state, key), to: AwlwwFixture
  defdelegate node_ids_in_use(state), to: AwlwwFixture

  def compress_dots(%AwlwwFixture{} = state) do
    entries =
      Map.new(state.entries, fn {key, per_key} ->
        {key, [Enum.min_by(per_key, & &1.ts)]}
      end)

    dots =
      entries
      |> Map.values()
      |> List.flatten()
      |> Enum.map(& &1.dot)
      |> MapSet.new()

    %AwlwwFixture{state | entries: entries, dots: dots}
  end
end

defmodule Crdtcheck.TestSupport.MutantJoinTruncation do
  @moduledoc "M2 class: join truncates the causal context to the left operand's context."
  alias Crdtcheck.TestSupport.AwlwwFixture

  defdelegate new, to: AwlwwFixture
  defdelegate add(key, value, node_id, state), to: AwlwwFixture
  defdelegate remove(key, node_id, state), to: AwlwwFixture
  defdelegate compress_dots(state), to: AwlwwFixture
  defdelegate read(state), to: AwlwwFixture
  defdelegate read(state, key), to: AwlwwFixture
  defdelegate node_ids_in_use(state), to: AwlwwFixture

  def join(%AwlwwFixture{} = a, %AwlwwFixture{} = b, keys) do
    joined = AwlwwFixture.join(a, b, keys)
    %AwlwwFixture{joined | context: a.context}
  end
end

defmodule Crdtcheck.TestSupport.SmokeEmptyJoin do
  @moduledoc "Smoke stub: join always returns the empty map (not idempotent)."
  def new, do: %{}
  def read(state), do: state
  def join(_a, _b, _keys), do: %{}
end

defmodule Crdtcheck.TestSupport.SmokeLeftJoin do
  @moduledoc "Smoke stub: join returns its left operand (idempotent, not commutative)."
  def new, do: %{}
  def read(state), do: state
  def join(a, _b, _keys), do: a
end
