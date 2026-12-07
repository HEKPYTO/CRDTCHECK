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
end
