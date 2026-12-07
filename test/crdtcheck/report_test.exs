defmodule Crdtcheck.ReportTest do
  use ExUnit.Case, async: true

  alias Crdtcheck.{Properties, Report}
  alias Crdtcheck.TestSupport.{AwlwwFixture, MutantRemove}

  @full %{partition_groups: :full, heal_after_rounds: 0}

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

  test "replay of an unmutated-fixture artifact is ok" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}, {:compress, 1}]}
    schedule = %{partition_groups: [[1], [2]], heal_after_rounds: 1}
    artifact = Report.artifact(AwlwwFixture, trace, schedule, :convergence, {9, 9, 9})

    assert {:ok, reads} = Report.replay(artifact)
    assert reads == %{1 => %{a: 1}, 2 => %{a: 1}}
  end

  test "failure artifact encodes as valid JSON" do
    trace = %{replicas: [1], ops: [{:add, 1, :a, 1}, {:remove, 1, :a}]}
    artifact = Report.artifact(MutantRemove, trace, @full, :spec, {1, 2, 3})

    assert %{"module" => "Crdtcheck.TestSupport.MutantRemove", "property" => "spec"} =
             :json.decode(Report.encode(artifact))
  end

  test "artifact records a skipped property and still replays" do
    trace = %{replicas: [1], ops: [{:add, 1, :a, 1}]}
    artifact = Report.artifact(AwlwwFixture, trace, @full, :no_resurrection, {1, 2, 3})

    assert artifact.result.status == :skip
    assert {:ok, _reads} = Report.replay(artifact)
  end

  test "encode emits valid JSON for strings and booleans" do
    string = "a\nb\"c\td\re\ff\\g\bh\0i"
    encoded = Report.encode(%{s: string, f: false, n: nil, raw: <<0xFF>>})

    assert :json.decode(encoded) == %{
             "f" => false,
             "n" => :null,
             "raw" => "ÿ",
             "s" => string
           }
  end
end
