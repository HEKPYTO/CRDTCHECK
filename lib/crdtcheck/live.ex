defmodule Crdtcheck.Live do
  @moduledoc """
  Opt-in live process cluster.

  One GenServer per replica holds the CRDT state. Operations and rounds are
  synchronous calls, so a trace and schedule still determine the result.
  The sync model is the same full-state rounds protocol as `Crdtcheck.Harness`;
  the oracle is still independent.

  This mode isolates replicas as real processes in one VM. It does not start
  distributed nodes, open sockets, sleep, or inspect wall-clock time. The pure
  harness remains the default and the source of replayable artifacts.
  """

  alias Crdtcheck.{Harness, Oracle, Properties}
  alias Crdtcheck.Live.Replica

  @doc """
  Execute a trace in live replica processes. Returns `{:ok, info}` when the
  live reads match the independent oracle; otherwise `{:error, info}`.
  """
  def run(module, trace, schedule \\ Harness.default_schedule()) do
    pids = start_replicas(module, trace.replicas)

    try do
      Enum.each(trace.ops, fn op -> apply_op(pids, op) end)
      pids = partitioned_rounds(module, pids, schedule)
      Enum.each(1..2, fn _ -> sync_group(module, pids, trace.replicas) end)

      reads = Map.new(pids, fn {id, pid} -> {id, GenServer.call(pid, :read)} end)
      oracle_reads = Oracle.run(trace, schedule)
      oracle_diff = Properties.oracle_diff(reads, oracle_reads)

      info = %{
        reads: reads,
        oracle_reads: oracle_reads,
        oracle_diff: oracle_diff
      }

      if oracle_diff == %{}, do: {:ok, info}, else: {:error, info}
    after
      stop_replicas(pids)
    end
  end

  defp start_replicas(module, replicas) do
    replicas
    |> Enum.map(fn replica_id ->
      {:ok, pid} = Replica.start_link({module, replica_id})
      {replica_id, pid}
    end)
    |> Map.new()
  end

  defp stop_replicas(pids) do
    Enum.each(pids, fn {_id, pid} ->
      if Process.alive?(pid), do: GenServer.stop(pid, :normal, 5_000)
    end)
  end

  defp apply_op(pids, {:add, replica_id, _key, _value} = op) do
    GenServer.call(fetch_pid!(pids, replica_id), {:apply, op})
  end

  defp apply_op(pids, {:remove, replica_id, _key} = op) do
    GenServer.call(fetch_pid!(pids, replica_id), {:apply, op})
  end

  defp apply_op(pids, {:compress, replica_id} = op) do
    GenServer.call(fetch_pid!(pids, replica_id), {:apply, op})
  end

  defp partitioned_rounds(_module, pids, %{partition_groups: :full}), do: pids

  defp partitioned_rounds(
         module,
         pids,
         %{partition_groups: groups, heal_after_rounds: rounds}
       ) do
    Enum.reduce(List.duplicate(:round, rounds), pids, fn _, current ->
      Enum.each(groups, fn group -> sync_group(module, current, group) end)
      current
    end)
  end

  defp sync_group(module, pids, group) do
    snapshots =
      group
      |> Enum.map(fn replica_id ->
        {replica_id, GenServer.call(fetch_pid!(pids, replica_id), :snapshot)}
      end)
      |> Map.new()

    keys =
      group
      |> Enum.flat_map(fn replica_id -> Map.keys(module.read(snapshots[replica_id])) end)
      |> Enum.uniq()

    snapshot_list = Enum.map(group, &snapshots[&1])

    Enum.each(group, fn replica_id ->
      :ok = GenServer.call(fetch_pid!(pids, replica_id), {:join, snapshot_list, keys})
    end)
  end

  defp fetch_pid!(pids, replica_id) do
    case Map.fetch(pids, replica_id) do
      {:ok, pid} -> pid
      :error -> raise ArgumentError, "unknown live replica: #{inspect(replica_id)}"
    end
  end
end
