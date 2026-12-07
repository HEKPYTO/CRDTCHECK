defmodule Crdtcheck.Live.Distributed do
  @moduledoc """
  Multi-node live conformance runner.

  Starts one `:peer` node per replica, loads the project code path into each
  peer, starts one `Crdtcheck.Live.Replica` on each peer, and executes the same
  synchronous rounds protocol as the local live mode. The pure harness remains
  the default.

  The main VM must be distributable. If the caller is not distributed, this
  module starts a local long-names node with a private cookie. Peers are
  stopped after the run.

  An optional fault map supports `:sync` entries by heal round (drop,
  duplicate, reorder) and `:restart` entries after a heal round. Faults are
  applied only in this live mode; the pure harness remains fault-free.
  """

  alias Crdtcheck.{Harness, Live}
  alias Crdtcheck.Live.Replica

  @cookie :crdtcheck_peer_cookie

  @doc """
  Run a trace on distributed peer nodes. Returns the same shape as
  `Crdtcheck.Live.run/3`.
  """
  def run(module, trace, schedule \\ Harness.default_schedule(), faults \\ %{}) do
    ensure_distribution()
    peers = start_peers(trace.replicas)
    pids = start_remote_replicas(module, peers)

    restart_fun = fn replica_id ->
      {_peer, node} = Map.fetch!(peers, replica_id)
      :erpc.call(node, Replica, :start, [{module, replica_id}], 30_000)
    end

    try do
      Live.run_pids(module, trace, schedule, pids, faults, restart_fun)
    after
      stop_remote_replicas(pids, peers)
    end
  end

  defp ensure_distribution do
    unless Node.alive?() do
      name = :"crdtcheck_main_#{System.unique_integer([:positive])}@127.0.0.1"
      {:ok, _pid} = Node.start(name, :longnames)
    end

    Node.set_cookie(@cookie)
    :ok
  end

  defp start_peers(replicas) do
    replicas
    |> Enum.map(fn replica_id ->
      name = :"crdtcheck_peer_#{replica_id}_#{System.unique_integer([:positive])}"

      args =
        [~c"-setcookie", Atom.to_charlist(@cookie)] ++ code_path_args()

      case :peer.start(%{name: name, host: ~c"127.0.0.1", args: args}) do
        {:ok, peer, node} ->
          {replica_id, {peer, node}}

        other ->
          raise "failed to start peer for replica #{inspect(replica_id)}: #{inspect(other)}"
      end
    end)
    |> Map.new()
  end

  defp start_remote_replicas(module, peers) do
    peers
    |> Enum.map(fn {replica_id, {_peer, node}} ->
      case :erpc.call(node, Replica, :start, [{module, replica_id}], 30_000) do
        {:ok, pid} -> {replica_id, pid}
        other -> raise "failed to start replica #{inspect(replica_id)}: #{inspect(other)}"
      end
    end)
    |> Map.new()
  end

  defp stop_remote_replicas(pids, peers) do
    Enum.each(pids, fn {_replica_id, pid} ->
      try do
        if Process.alive?(pid), do: GenServer.stop(pid, :normal, 5_000)
      catch
        _kind, _reason -> :ok
      end
    end)

    Enum.each(peers, fn {_replica_id, {peer, _node}} ->
      :peer.stop(peer)
    end)
  end

  defp code_path_args do
    :code.get_path()
    |> Enum.map(&to_charlist/1)
    |> Enum.flat_map(fn path -> [~c"-pa", path] end)
  end
end
