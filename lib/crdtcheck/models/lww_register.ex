defmodule Crdtcheck.Models.LWWRegister do
  @moduledoc """
  Reference last-write-wins register fixture. Not for production.

  Writes carry an explicit timestamp and node id; join keeps the entry
  with the maximum `{timestamp, node}` pair. Specification at quiescence:
  that winning entry's value.
  """

  defstruct [:entry]

  def new, do: %__MODULE__{entry: nil}

  def write(value, timestamp, node_id, %__MODULE__{} = _state) do
    %__MODULE__{entry: %{value: value, timestamp: timestamp, node_id: node_id}}
  end

  def join(%__MODULE__{} = a, %__MODULE__{} = b, _keys) do
    entry =
      [a.entry, b.entry]
      |> Enum.reject(&is_nil/1)
      |> Enum.max_by(fn entry -> {entry.timestamp, entry.node_id} end, fn -> nil end)

    %__MODULE__{entry: entry}
  end

  def compress_dots(%__MODULE__{} = state), do: state

  def read(%__MODULE__{} = state), do: state.entry && state.entry.value
  def read(state, _key), do: read(state)

  def node_ids_in_use(%__MODULE__{} = state) do
    if state.entry, do: MapSet.new([state.entry.node_id]), else: MapSet.new()
  end
end
