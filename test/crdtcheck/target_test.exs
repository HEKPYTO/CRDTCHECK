defmodule Crdtcheck.TargetTest do
  use ExUnit.Case, async: true

  alias Crdtcheck.TargetRunner
  alias Crdtcheck.TestSupport.{BadMapTarget, DeltaTarget, MapTarget}

  test "duck adapter runs the maintained real target" do
    assert {:ok, %{property: :spec, runs: 5}} =
             TargetRunner.check_all(DeltaTarget, initial_seed: {1, 2, 3}, max_runs: 5)
  end

  test "target runner passes a valid target" do
    assert {:ok, %{property: :spec, runs: 5}} =
             TargetRunner.check_all(MapTarget, initial_seed: {1, 2, 3}, max_runs: 5)
  end

  test "target runner fails a wrong oracle" do
    assert {:error, failure} =
             TargetRunner.check_all(BadMapTarget, initial_seed: {1, 2, 3}, max_runs: 5)

    assert failure.message =~ "property :spec failed"
    assert %{trace: _, schedule: _} = failure.shrunk_failure
    assert {:error, _} = Crdtcheck.replay(failure)
    assert {:error, _} = Crdtcheck.replay(failure.shrunk_failure)
  end

  test "target runner rejects unsupported no-resurrection" do
    assert {:error, failure} =
             TargetRunner.check_all(MapTarget,
               property: :no_resurrection,
               initial_seed: {1, 2, 3},
               max_runs: 1
             )

    assert failure.message =~ "not supported"
  end

  test "target runner supports convergence and idempotence" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}, {:add, 2, :b, 2}]}
    full = %{partition_groups: :full, heal_after_rounds: 0}

    assert {:ok, _} = TargetRunner.run_property(MapTarget, :convergence, trace, full)
    assert {:ok, _} = TargetRunner.run_property(MapTarget, :idempotence, trace, full)
    assert :skip = TargetRunner.run_property(MapTarget, :no_resurrection, trace, full)
  end

  test "target runner lists properties and checks heal equivalence" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}, {:add, 2, :b, 2}]}
    partitioned = %{partition_groups: [[1], [2]], heal_after_rounds: 1}

    assert :heal_equivalence in TargetRunner.properties()
    assert {:ok, _} = TargetRunner.run_property(MapTarget, :heal_equivalence, trace, partitioned)
  end

  test "target replay accepts list and tuple inputs and rejects unknown input" do
    trace = %{replicas: [1], ops: [{:add, 1, :a, 1}]}
    full = %{partition_groups: :full, heal_after_rounds: 0}
    artifact = %{target: MapTarget, property: :spec}

    assert {:ok, _} = TargetRunner.replay(Map.put(artifact, :shrunk_failure, [trace, full]))
    assert {:ok, _} = TargetRunner.replay(Map.put(artifact, :shrunk_failure, {trace, full}))

    assert_raise RuntimeError, ~r/no replay input/, fn ->
      TargetRunner.replay(Map.put(artifact, :shrunk_failure, :bad))
    end
  end

  test "duck apply_op returns state when compress is unavailable" do
    assert :state = Crdtcheck.Target.Duck.apply_op(MapTarget, :state, {:compress, 1})
  end

  test "target check_all requires a seed" do
    assert_raise KeyError, fn -> TargetRunner.check_all(MapTarget) end
  end
end
