Mix.Task.run("app.start")

{opts, rest, invalid} =
  OptionParser.parse(System.argv(),
    strict: [target: :string, ops: :integer, replicas: :integer, mode: :string]
  )

if invalid != [] or rest != [] do
  IO.puts(:stderr, "usage: mix run bench/scale.exs --target Module --ops N --replicas N --mode pure|live")
  System.halt(2)
end

target = Module.concat([opts[:target] || "DeltaCrdt.AWLWWMap"])
ops_count = opts[:ops] || 10_000
replicas_count = opts[:replicas] || 3
mode = opts[:mode] || "pure"

unless mode in ["pure", "live"] do
  IO.puts(:stderr, "mode must be pure or live")
  System.halt(2)
end

unless Code.ensure_loaded?(target) do
  IO.puts(:stderr, "target module not loaded: #{inspect(target)}")
  System.halt(2)
end

:rand.seed(:exsss, {1, 2, 3})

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
memory_before = :erlang.memory(:total)

{time_us, result} =
  :timer.tc(fn ->
    case mode do
      "live" -> Crdtcheck.Live.run(target, trace, schedule)
      _ -> Crdtcheck.Harness.run(target, trace, schedule)
    end
  end)

memory_after = :erlang.memory(:total)

reads =
  case result do
    %{} = states -> Crdtcheck.Harness.reads(target, states)
    {:ok, info} -> info.reads
    {:error, info} -> info.reads
  end

report = %{
  target: target,
  mode: mode,
  replicas: replicas_count,
  ops: ops_count,
  duration_ms: div(time_us, 1_000),
  ops_per_second: ops_count * 1_000_000 / max(time_us, 1),
  memory_delta_bytes: memory_after - memory_before,
  reads: reads
}

IO.puts(Crdtcheck.Report.encode(report))
