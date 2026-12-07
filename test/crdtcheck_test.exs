defmodule CrdtcheckTest do
  use ExUnit.Case, async: true

  alias Crdtcheck.Report
  alias Crdtcheck.TestSupport.{AwlwwFixture, MutantJoin}

  @full %{partition_groups: :full, heal_after_rounds: 0}

  test "artifact encoding is byte-stable with sorted keys" do
    assert Report.encode(%{b: 1, a: [2, %{d: true, c: nil}]}) ==
             ~s({"a":[2,{"c":null,"d":true}],"b":1})
  end

  test "same artifact encodes identically on recomputation" do
    trace = %{replicas: [1], ops: [{:add, 1, :a, 1}, {:compress, 1}]}

    first = Report.artifact(AwlwwFixture, trace, @full)
    second = Report.artifact(AwlwwFixture, trace, @full)

    assert Report.encode(first) == Report.encode(second)
    assert first.oracle_diff == %{}
  end

  test "replay of a passing artifact returns ok reads" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}, {:add, 2, :b, 2}]}
    artifact = Report.artifact(AwlwwFixture, trace, @full)

    assert {:ok, reads} = Crdtcheck.replay(artifact)
    assert reads == %{1 => %{a: 1, b: 2}, 2 => %{a: 1, b: 2}}
  end

  test "replay of a mutant artifact reproduces the same failure artifact" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}]}
    artifact = Report.artifact(MutantJoin, trace, @full)

    assert artifact.oracle_diff != %{}
    assert {:error, recomputed} = Crdtcheck.replay(artifact)
    assert Report.encode(recomputed) == Report.encode(artifact)
  end
end
