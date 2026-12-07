defmodule Crdtcheck.DistributedTest do
  use ExUnit.Case, async: false

  alias Crdtcheck.Live.Distributed

  @trace %{
    replicas: [1, 2],
    ops: [
      {:add, 1, :a, 1},
      {:add, 2, :b, 2},
      {:remove, 1, :a},
      {:add, 1, :a, 3}
    ]
  }

  @partitioned %{partition_groups: [[1], [2]], heal_after_rounds: 1}

  @tag :distributed
  test "rejects duplicate replica IDs before starting nodes" do
    trace = %{replicas: [1, 1], ops: []}

    assert_raise ArgumentError, "replica IDs must be unique", fn ->
      Distributed.run(DeltaCrdt.AWLWWMap, trace)
    end
  end

  @tag :distributed
  test "distributed peer replicas agree with the independent oracle" do
    assert {:ok, info} = Distributed.run(DeltaCrdt.AWLWWMap, @trace, @partitioned)
    assert info.oracle_diff == %{}
  end

  @tag :distributed
  test "distributed peers survive drop, duplicate, reorder, and restart faults" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}, {:add, 2, :b, 2}]}
    full = %{partition_groups: :full, heal_after_rounds: 0}

    faults = %{
      sync: %{1 => %{drop: [1], duplicate: [2], reorder: true}},
      restart: %{round: 1, replicas: [1]}
    }

    assert {:ok, info} = Distributed.run(DeltaCrdt.AWLWWMap, trace, full, faults)
    assert info.oracle_diff == %{}
  end

  @tag :distributed
  test "randomized fault schedules converge on distributed peers" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}, {:add, 2, :b, 2}]}
    schedule = %{partition_groups: :full, heal_after_rounds: 0}

    assert {:ok, _metadata} =
             StreamData.check_all(
               Crdtcheck.Gen.fault_generator(trace.replicas),
               [initial_seed: {3, 4, 5}, max_runs: 2],
               fn faults ->
                 case Distributed.run(DeltaCrdt.AWLWWMap, trace, schedule, faults) do
                   {:ok, %{oracle_diff: diff}} when diff == %{} ->
                     {:ok, diff}

                   other ->
                     raise "randomized fault run failed: #{inspect(other)}"
                 end
               end
             )
  end

  @tag :distributed
  test "rejects too many replicas before starting nodes" do
    trace = %{replicas: Enum.to_list(1..33), ops: []}

    assert_raise ArgumentError, ~r/at most 32/, fn ->
      Distributed.run(DeltaCrdt.AWLWWMap, trace)
    end
  end

  @tag :distributed
  test "rejects non-list replicas" do
    assert_raise ArgumentError, "replicas must be a list", fn ->
      Distributed.run(DeltaCrdt.AWLWWMap, %{replicas: :bad, ops: []})
    end
  end

  @tag :distributed
  test "re-raises an invalid operation from the coordinated run" do
    trace = %{replicas: [1], ops: [{:bad, 1}]}

    assert_raise FunctionClauseError, fn ->
      Distributed.run(DeltaCrdt.AWLWWMap, trace)
    end
  end
end
