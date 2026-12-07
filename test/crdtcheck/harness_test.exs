defmodule Crdtcheck.HarnessTest do
  use ExUnit.Case, async: true

  alias Crdtcheck.Harness
  alias Crdtcheck.TestSupport.AwlwwFixture

  @full %{partition_groups: :full, heal_after_rounds: 0}

  test "add wins over a concurrent remove of an unseen add" do
    trace = %{
      replicas: [1, 2],
      ops: [{:add, 1, :a, 1}, {:remove, 2, :a}, {:add, 2, :a, 2}]
    }

    reads = AwlwwFixture |> Harness.run(trace, @full) |> then(&Harness.reads(AwlwwFixture, &1))

    assert reads == %{1 => %{a: 2}, 2 => %{a: 2}}
  end

  test "sync after partition converges both replicas" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}, {:add, 2, :b, 2}]}
    schedule = %{partition_groups: [[1], [2]], heal_after_rounds: 1}

    reads =
      AwlwwFixture
      |> Harness.run(trace, schedule)
      |> then(&Harness.reads(AwlwwFixture, &1))

    assert reads == %{1 => %{a: 1, b: 2}, 2 => %{a: 1, b: 2}}
  end

  test "observed remove: a synced remove deletes the key everywhere" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}, {:remove, 1, :a}]}

    reads = AwlwwFixture |> Harness.run(trace, @full) |> then(&Harness.reads(AwlwwFixture, &1))

    assert reads == %{1 => %{}, 2 => %{}}
  end

  test "default schedule syncs all replicas" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}, {:add, 2, :b, 2}]}

    reads =
      AwlwwFixture
      |> Harness.run(trace)
      |> then(&Harness.reads(AwlwwFixture, &1))

    assert Harness.default_schedule() == @full
    assert reads == %{1 => %{a: 1, b: 2}, 2 => %{a: 1, b: 2}}
  end

  test "same trace and schedule execute identically twice" do
    trace = %{
      replicas: [1, 2],
      ops: [{:add, 1, :a, 1}, {:add, 1, :a, 2}, {:compress, 1}, {:remove, 2, :a}]
    }

    first = AwlwwFixture |> Harness.run(trace, @full) |> then(&Harness.reads(AwlwwFixture, &1))
    second = AwlwwFixture |> Harness.run(trace, @full) |> then(&Harness.reads(AwlwwFixture, &1))

    assert first == second
  end
end
