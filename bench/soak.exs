Mix.Task.run("app.start")
Logger.configure(level: :error)

{opts, rest, invalid} =
  OptionParser.parse(System.argv(),
    strict: [target: :string, ops: :integer, replicas: :integer, seconds: :integer]
  )

if invalid != [] or rest != [] do
  IO.puts(:stderr, "usage: mix run bench/soak.exs --target Module --ops N --replicas N --seconds N")
  System.halt(2)
end

target = Module.concat([opts[:target] || "DeltaCrdt.AWLWWMap"])
ops_count = opts[:ops] || 1_000
replicas_count = opts[:replicas] || 3
seconds = opts[:seconds] || 10

:rand.seed(:exsss, {1, 2, 3})
started_at = DateTime.utc_now() |> DateTime.to_iso8601()
{uname, _status} = System.cmd("uname", ["-srm"])
{commit, _status} = System.cmd("git", ["rev-parse", "HEAD"], stderr_to_stdout: true)
command = "MIX_ENV=test mix run --no-compile bench/soak.exs " <> Enum.join(System.argv(), " ")
replicas = Enum.to_list(1..replicas_count)
keys = [:a, :b, :c, :d, :e]

ops =
  for _ <- 1..ops_count do
    replica = Enum.random(replicas)

    if :rand.uniform(4) == 1 do
      {:remove, replica, Enum.random(keys)}
    else
      {:add, replica, Enum.random(keys), :rand.uniform(1_000)}
    end
  end

trace = %{replicas: replicas, ops: ops}
schedule = %{partition_groups: :full, heal_after_rounds: 0}
deadline = System.monotonic_time(:millisecond) + seconds * 1_000
memory_before = :erlang.memory(:total)

loop = fn loop, iterations, applied ->
  if System.monotonic_time(:millisecond) >= deadline do
    {iterations, applied}
  else
    Crdtcheck.Harness.run(target, trace, schedule)
    loop.(loop, iterations + 1, applied + ops_count)
  end
end

{time_us, {iterations, applied}} = :timer.tc(fn -> loop.(loop, 0, 0) end)
memory_after = :erlang.memory(:total)

report = %{
  target: target,
  mode: "pure",
  replicas: replicas_count,
  iterations: iterations,
  ops: applied,
  duration_ms: div(time_us, 1_000),
  ops_per_second: applied * 1_000_000 / max(time_us, 1),
  memory_delta_bytes: memory_after - memory_before,
  seed: {1, 2, 3},
  command: command,
  started_at: started_at,
  commit: String.trim(commit),
  host: %{
    system: String.trim(uname),
    elixir: System.version(),
    otp: System.otp_release()
  }
}

IO.puts(Crdtcheck.Report.encode(report))
