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
      run_pids(module, trace, schedule, pids)
    after
      stop_replicas(pids)
    end
  end

  @doc false
  def run_pids(module, trace, schedule, pids, faults \\ %{}, restart_fun \\ nil) do
    faults = faults || %{}
    Enum.each(trace.ops, fn op -> apply_op(pids, op) end)
    pids = partitioned_rounds(module, pids, schedule)
    sync_faults = Map.get(faults, :sync, %{})
    restart = Map.get(faults, :restart)

    pids =
      Enum.reduce(1..2, pids, fn round, current ->
        sync_group(module, current, trace.replicas, Map.get(sync_faults, round, %{}))
        restart_replicas(current, restart, round, restart_fun)
      end)

    reads = Map.new(pids, fn {id, pid} -> {id, GenServer.call(pid, :read)} end)
    oracle_reads = Oracle.run(trace, schedule)
    oracle_diff = Properties.oracle_diff(reads, oracle_reads)

    info = %{
      reads: reads,
      oracle_reads: oracle_reads,
      oracle_diff: oracle_diff
    }

    if oracle_diff == %{}, do: {:ok, info}, else: {:error, info}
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

  defp sync_group(module, pids, group, faults \\ %{}) do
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
    snapshot_list = if faults[:reorder], do: Enum.reverse(snapshot_list), else: snapshot_list
    drop = Map.get(faults, :drop, [])
    duplicate = Map.get(faults, :duplicate, [])

    Enum.each(group, fn replica_id ->
      unless replica_id in drop do
        join = fn ->
          :ok = GenServer.call(fetch_pid!(pids, replica_id), {:join, snapshot_list, keys})
        end

        join.()
        if replica_id in duplicate, do: join.()
      end
    end)
  end

  defp restart_replicas(pids, %{round: round, replicas: replicas}, round, fun)
       when is_function(fun) do
    Enum.reduce(replicas, pids, fn replica_id, current ->
      old = fetch_pid!(current, replica_id)

      try do
        if Process.alive?(old), do: GenServer.stop(old, :normal, 5_000)
      catch
        _kind, _reason -> :ok
      end

      case fun.(replica_id) do
        {:ok, pid} -> Map.put(current, replica_id, pid)
        other -> raise "failed to restart replica #{inspect(replica_id)}: #{inspect(other)}"
      end
    end)
  end

  defp restart_replicas(pids, _fault, _round, _fun), do: pids

  defp fetch_pid!(pids, replica_id) do
    case Map.fetch(pids, replica_id) do
      {:ok, pid} -> pid
      :error -> raise ArgumentError, "unknown live replica: #{inspect(replica_id)}"
    end
  end
end
