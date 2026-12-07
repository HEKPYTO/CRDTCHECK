defmodule Crdtcheck.Live.Replica do
  @moduledoc """
  Live replica process for `Crdtcheck.Live`.

  Each process owns one CRDT state and applies operations and rounds through
  synchronous calls. It never sleeps, times, or distributes messages.
  """

  use GenServer

  @doc false
  def start({module, replica_id}) do
    GenServer.start(__MODULE__, {module, replica_id})
  end

  @doc false
  def start_link({module, replica_id}) do
    GenServer.start_link(__MODULE__, {module, replica_id})
  end

  @impl true
  def init({module, replica_id}) do
    {:ok, %{module: module, replica_id: replica_id, state: module.new()}}
  end

  @impl true
  def handle_call({:apply, op}, _from, data) do
    {:reply, :ok, %{data | state: apply_op(data, op)}}
  end

  def handle_call(:snapshot, _from, data) do
    {:reply, data.state, data}
  end

  def handle_call({:join, snapshots, keys}, _from, data) do
    state =
      Enum.reduce(snapshots, data.state, fn snapshot, acc ->
        data.module.join(acc, snapshot, keys)
      end)

    {:reply, :ok, %{data | state: state}}
  end

  def handle_call(:read, _from, data) do
    {:reply, data.module.read(data.state), data}
  end

  defp apply_op(%{module: module, replica_id: replica_id, state: state}, op) do
    case op do
      {:add, ^replica_id, key, value} ->
        delta = apply(module, :add, [key, value, replica_id, state])
        module.join(state, delta, [key])

      {:remove, ^replica_id, key} ->
        delta = apply(module, :remove, [key, replica_id, state])
        module.join(state, delta, [key])

      {:compress, ^replica_id} ->
        module.compress_dots(state)

      other ->
        raise ArgumentError, "unknown live operation: #{inspect(other)}"
    end
  end
end
