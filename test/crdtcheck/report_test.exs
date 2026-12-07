defmodule Crdtcheck.ReportTest do
  use ExUnit.Case, async: true

  alias Crdtcheck.{Properties, Report}
  alias Crdtcheck.TestSupport.{AwlwwFixture, MutantRemove}

  test "failure message carries property, seed, and the encoded artifact" do
    trace = %{replicas: [1], ops: [{:add, 1, :a, 1}, {:remove, 1, :a}]}
    schedule = %{partition_groups: :full, heal_after_rounds: 0}
    artifact = Report.artifact(MutantRemove, trace, schedule, :spec, {1, 2, 3})

    assert Report.format_failure(artifact) ==
             "property :spec failed (seed {1, 2, 3})\n" <> Report.encode(artifact)
  end

  test "shrunk failure from check_all replays to the identical encoded artifact" do
    assert {:error, %{shrunk_failure: shrunk, seed: seed}} =
             Properties.check_all(MutantRemove, :spec, initial_seed: {11, 22, 33}, max_runs: 50)

    failure = Report.failure(shrunk, seed)
    assert failure.message =~ "property :spec failed"

    assert {:error, recomputed} = Report.replay(failure.artifact)
    assert Report.encode(recomputed) == Report.encode(failure.artifact)
  end

  test "replay of a correct-fixture artifact is ok" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}, {:compress, 1}]}
    schedule = %{partition_groups: [[1], [2]], heal_after_rounds: 1}
    artifact = Report.artifact(AwlwwFixture, trace, schedule, :convergence, {9, 9, 9})

    assert {:ok, reads} = Report.replay(artifact)
    assert reads == %{1 => %{a: 1}, 2 => %{a: 1}}
  end
end
