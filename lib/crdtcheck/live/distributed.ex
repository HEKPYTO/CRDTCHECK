defmodule Crdtcheck.Live.Distributed do
  @moduledoc """
  Multi-node live conformance runner.

  Starts one `:peer` node per replica, loads the project code path into each
  peer, starts one `Crdtcheck.Live.Replica` on each peer, and executes the same
  synchronous rounds protocol as the local live mode. The pure harness remains
  the default.

  If the caller is not distributed, this module starts a local long-names node
  with a per-VM random cookie. If the caller is already distributed, the
  existing cookie is used and never overwritten. The cookie reaches peers
  through a mode-0600 args file inside a private 0700 directory, not argv; the
  directory is removed after the run. A node started by this module is stopped
  after the run. Peers are always stopped, including on startup failure.

  The full distribution lifecycle runs inside one serialized GenServer call.
  Peer node names include a fresh suffix per run so stale peers from a failed
  run cannot collide. No trace values are used in node names. The coordinator
  name also uses a fresh suffix per start so an immediate restart after
  `:net_kernel.stop/0` does not race EPMD name cleanup.

  An optional fault map supports `:sync` entries by heal round (drop,
  duplicate, reorder) and `:restart` entries after a heal round. Faults are
  applied only in this live mode; the pure harness remains fault-free.
  """

  use GenServer

  alias Crdtcheck.{Harness, Live}
  alias Crdtcheck.Live.Replica

  @max_peers 32

  @doc """
  Run a trace on distributed peer nodes. Returns the same shape as
  `Crdtcheck.Live.run/3`.
  """
  def run(module, trace, schedule \\ Harness.default_schedule(), faults \\ %{}) do
    validate_replicas(trace.replicas)
    pid = ensure_coordinator()

    case GenServer.call(pid, {:run, module, trace, schedule, faults}, :infinity) do
      {:ok, result} -> result
      {:error, kind, reason, stacktrace} -> :erlang.raise(kind, reason, stacktrace)
    end
  end

  @impl true
  def init(_args), do: {:ok, %{}}

  @impl true
  def handle_call({:run, module, trace, schedule, faults}, _from, state) do
    result =
      try do
        validate_replicas(trace.replicas)
        {:ok, run_lifecycle(module, trace, schedule, faults)}
      catch
        kind, reason -> {:error, kind, reason, __STACKTRACE__}
      end

    {:reply, result, state}
  end

  defp ensure_coordinator do
    case GenServer.start(__MODULE__, [], name: __MODULE__) do
      {:ok, pid} -> pid
      {:error, {:already_started, pid}} -> pid
      {:error, reason} -> raise "failed to start distributed coordinator: #{inspect(reason)}"
    end
  end

  defp run_lifecycle(module, trace, schedule, faults) do
    {cookie, started?} = ensure_distribution()

    try do
      do_run(module, trace, schedule, faults, cookie)
    after
      if started?, do: stop_distribution()
    end
  end

  defp do_run(module, trace, schedule, faults, cookie) do
    args_dir = create_args_dir()

    try do
      peers = start_peers(trace.replicas, cookie, args_dir)

      try do
        pids = start_remote_replicas(module, peers)

        restart_fun = fn replica_id ->
          {_peer, node} = Map.fetch!(peers, replica_id)
          :erpc.call(node, Replica, :start, [{module, replica_id}], 30_000)
        end

        try do
          Live.run_pids(module, trace, schedule, pids, faults, restart_fun)
        after
          stop_remote_replicas(pids)
        end
      after
        stop_peers(peers)
      end
    after
      File.rm_rf(args_dir)
    end
  end

  defp validate_replicas(replicas) when is_list(replicas) do
    if length(replicas) > @max_peers do
      raise ArgumentError, "at most #{@max_peers} distributed replicas are supported"
    end

    if length(replicas) != length(Enum.uniq(replicas)) do
      raise ArgumentError, "replica IDs must be unique"
    end

    :ok
  end

  defp validate_replicas(_replicas) do
    raise ArgumentError, "replicas must be a list"
  end

  defp ensure_distribution do
    if Node.alive?() do
      {Node.get_cookie(), false}
    else
      cookie = vm_cookie()
      name = coordinator_name()

      case Node.start(name, :longnames) do
        {:ok, _pid} ->
          Node.set_cookie(cookie)
          {cookie, true}

        other ->
          raise "failed to start local distribution: #{inspect(other)}"
      end
    end
  end

  defp coordinator_name do
    :"crdtcheck_main_#{vm_suffix()}_#{System.unique_integer([:positive])}@127.0.0.1"
  end

  defp vm_suffix do
    key = {__MODULE__, :suffix}

    case :persistent_term.get(key, nil) do
      nil ->
        suffix = "#{System.pid()}_#{System.unique_integer([:positive])}"
        :persistent_term.put(key, suffix)
        suffix

      suffix ->
        suffix
    end
  end

  defp vm_cookie do
    key = {__MODULE__, :cookie}

    case :persistent_term.get(key, nil) do
      nil ->
        cookie =
          :crypto.strong_rand_bytes(32)
          |> Base.url_encode64(padding: false)
          |> String.to_atom()

        :persistent_term.put(key, cookie)
        cookie

      cookie ->
        cookie
    end
  end

  defp create_args_dir do
    dir =
      Path.join(
        System.tmp_dir!(),
        "crdtcheck-peer-args-#{vm_suffix()}-#{System.unique_integer([:positive])}"
      )

    case File.mkdir(dir) do
      :ok ->
        try do
          File.chmod!(dir, 0o700)
          dir
        rescue
          error ->
            File.rm_rf(dir)
            reraise(error, __STACKTRACE__)
        end

      {:error, reason} ->
        raise "failed to create private peer args directory: #{inspect(reason)}"
    end
  end

  defp start_peers(replicas, cookie, args_dir) do
    suffix = "#{vm_suffix()}_#{System.unique_integer([:positive])}"

    result =
      replicas
      |> Enum.with_index(1)
      |> Enum.reduce_while({:ok, %{}}, fn {replica_id, index}, {:ok, acc} ->
        case start_peer(index, suffix, cookie, args_dir, acc) do
          {:ok, peer, node} ->
            {:cont, {:ok, Map.put(acc, replica_id, {peer, node})}}

          {:error, other} ->
            stop_peers(acc)
            {:halt, {:error, other, replica_id}}
        end
      end)

    case result do
      {:ok, peers} ->
        peers

      {:error, other, replica_id} ->
        raise "failed to start peer for replica #{inspect(replica_id)}: #{inspect(other)}"
    end
  end

  defp start_peer(index, suffix, cookie, args_dir, acc) do
    name = :"crdtcheck_peer_#{suffix}_#{index}"
    args_file = Path.join(args_dir, "args-#{index}")

    try do
      {:ok, fd} =
        :file.open(String.to_charlist(args_file), [:write, :exclusive, :binary])

      try do
        File.chmod!(args_file, 0o600)
        :ok = :file.write(fd, "-setcookie #{cookie}\n")
      after
        :file.close(fd)
      end

      args = [~c"-args_file", String.to_charlist(args_file)] ++ code_path_args()

      case :peer.start(%{name: name, host: ~c"127.0.0.1", args: args}) do
        {:ok, peer, node} -> {:ok, peer, node}
        other -> {:error, other}
      end
    rescue
      error ->
        stop_peers(acc)
        reraise(error, __STACKTRACE__)
    catch
      kind, reason ->
        stop_peers(acc)
        :erlang.raise(kind, reason, __STACKTRACE__)
    end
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

  defp stop_remote_replicas(pids) do
    Enum.each(pids, fn {_replica_id, pid} ->
      try do
        if Process.alive?(pid), do: GenServer.stop(pid, :normal, 5_000)
      catch
        _kind, _reason -> :ok
      end
    end)
  end

  defp stop_peers(peers) do
    Enum.each(peers, fn {_replica_id, {peer, _node}} ->
      try do
        :peer.stop(peer)
      catch
        _kind, _reason -> :ok
      end
    end)
  end

  defp stop_distribution do
    try do
      :net_kernel.stop()
    catch
      _kind, _reason -> :ok
    end
  end

  defp code_path_args do
    :code.get_path()
    |> Enum.map(&to_charlist/1)
    |> Enum.flat_map(fn path -> [~c"-pa", path] end)
  end
end
