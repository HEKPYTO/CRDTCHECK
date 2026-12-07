defmodule Crdtcheck.LiveTest do
  use ExUnit.Case, async: false

  alias Crdtcheck.{Harness, Live}
  alias Crdtcheck.TestSupport.{AwlwwFixture, MutantJoin}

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
  @full %{partition_groups: :full, heal_after_rounds: 0}

  test "live process cluster matches the pure harness and oracle" do
    assert {:ok, info} = Live.run(AwlwwFixture, @trace, @partitioned)
    pure = Harness.reads(AwlwwFixture, Harness.run(AwlwwFixture, @trace, @partitioned))

    assert info.reads == pure
    assert info.oracle_diff == %{}
  end

  test "live process cluster catches a join mutant" do
    assert {:error, info} = Live.run(MutantJoin, @trace, @partitioned)
    assert info.oracle_diff != %{}
  end

  test "real AWLWWMap runs in live processes" do
    trace = %{
      replicas: [1, 2],
      ops: [
        {:add, 1, :a, 1},
        {:add, 2, :b, 2},
        {:remove, 1, :a}
      ]
    }

    assert {:ok, %{oracle_diff: %{}}} = Live.run(DeltaCrdt.AWLWWMap, trace, @full)
  end

  test "live processes apply compress operations" do
    trace = %{
      replicas: [1, 2],
      ops: [{:add, 1, :a, 1}, {:compress, 1}, {:add, 2, :b, 2}]
    }

    assert {:ok, %{oracle_diff: %{}}} = Live.run(AwlwwFixture, trace, @full)
  end

  test "live process cluster rejects an unknown replica" do
    trace = %{replicas: [1], ops: [{:add, 2, :a, 1}]}

    assert_raise ArgumentError, ~r/unknown live replica/, fn ->
      Live.run(AwlwwFixture, trace, @full)
    end
  end

  test "live run uses the default full schedule" do
    assert {:ok, %{oracle_diff: %{}}} =
             Live.run(AwlwwFixture, %{replicas: [1], ops: [{:add, 1, :a, 1}]})
  end

  test "replica start and unknown operation" do
    assert {:ok, pid} = Crdtcheck.Live.Replica.start({AwlwwFixture, 1})
    assert catch_exit(GenServer.call(pid, {:apply, {:unknown, 1}}))
    refute Process.alive?(pid)
  end
end
