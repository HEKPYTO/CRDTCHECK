defmodule Crdtcheck.Interface do
  @moduledoc """
  Duck-interface validator for CRDT modules.

  Required callbacks: `new/0`, `add/4`, `remove/3`, `compress_dots/1`,
  `join/3`, `read/1`, and `read/2`. These are the callbacks the harness and
  the delta_crdt_ex 0.6.5 engine invoke. `node_ids_in_use/1` is optional
  because the engine does not call it. Ops are applied by the harness as
  `apply(module, fun, [key | rest] ++ [node_id, state])` and merged via
  `join(state, delta, [key])`.
  """

  defmodule MissingCallbacks do
    @moduledoc "Typed error listing the exact missing callbacks."
    defexception [:module, :missing]

    @impl true
    def message(%__MODULE__{module: module, missing: missing}) do
      list = missing |> Enum.map(fn {fun, arity} -> "#{fun}/#{arity}" end) |> Enum.join(", ")
      "#{inspect(module)} is missing callbacks: #{list}"
    end
  end

  @required [
    {:new, 0},
    {:add, 4},
    {:remove, 3},
    {:compress_dots, 1},
    {:join, 3},
    {:read, 1},
    {:read, 2}
  ]

  @doc "Required `{function, arity}` pairs, in validation order."
  def required, do: @required

  @doc "Returns `:ok`, or `{:error, %MissingCallbacks{}}` listing exactly the missing callbacks."
  def validate(module) when is_atom(module) do
    missing =
      if Code.ensure_loaded?(module) do
        Enum.reject(@required, fn {fun, arity} -> function_exported?(module, fun, arity) end)
      else
        @required
      end

    case missing do
      [] -> :ok
      _ -> {:error, %MissingCallbacks{module: module, missing: missing}}
    end
  end

  @doc "Like `validate/1`, but raises `Crdtcheck.Interface.MissingCallbacks`."
  def validate!(module) when is_atom(module) do
    case validate(module) do
      :ok -> :ok
      {:error, error} -> raise error
    end
  end

  @doc """
  Read-level smoke checks on generated states: `join(s, s)` is read-idempotent
  and `join(a, b)` is read-commutative. Full state equality is not required.
  """
  def smoke(module, states) do
    states
    |> Enum.with_index()
    |> Enum.find_value(:ok, fn {state, index} ->
      if module.read(module.join(state, state, [])) == module.read(state) do
        nil
      else
        {:error, {:not_idempotent, index}}
      end
    end)
    |> case do
      :ok -> commutativity(module, states)
      error -> error
    end
  end

  defp commutativity(module, states) do
    for a <- states, b <- states, reduce: :ok do
      :ok ->
        if module.read(module.join(a, b, [])) == module.read(module.join(b, a, [])) do
          :ok
        else
          {:error, :not_commutative}
        end

      error ->
        error
    end
  end
end
