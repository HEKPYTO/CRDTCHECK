defmodule Crdtcheck.OracleTest do
  use ExUnit.Case, async: true

  alias Crdtcheck.{Gen, Harness, Oracle}
  alias Crdtcheck.TestSupport.{AwlwwFixture, MutantCompress, MutantJoin, MutantRemove}

  @full %{partition_groups: :full, heal_after_rounds: 0}

  defp combined do
    StreamData.bind(Gen.trace_generator(compress_aware: true), fn trace ->
      StreamData.map(Gen.schedule_generator(trace.replicas), fn schedule ->
        {trace, schedule}
      end)
    end)
  end

  defp agrees?({trace, schedule} = input) do
    reads =
      AwlwwFixture
      |> Harness.run(trace, schedule)
      |> then(&Harness.reads(AwlwwFixture, &1))

    oracle_reads = Oracle.run(trace, schedule)

    if reads == oracle_reads do
      {:ok, input}
    else
      {:error, %{input: input, reads: reads, oracle_reads: oracle_reads}}
    end
  end

  test "oracle defaults to the full schedule" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}, {:add, 2, :b, 2}]}

    assert Oracle.run(trace) == Oracle.run(trace, @full)
  end

  test "oracle agrees with unmutated fixture, seed set A" do
    assert {:ok, _metadata} =
             StreamData.check_all(
               combined(),
               [initial_seed: {1, 2, 3}, max_runs: 25],
               &agrees?/1
             )
  end

  test "oracle agrees with unmutated fixture, seed set B" do
    assert {:ok, _metadata} =
             StreamData.check_all(
               combined(),
               [initial_seed: {10, 20, 30}, max_runs: 25],
               &agrees?/1
             )
  end

  test "oracle agrees with unmutated fixture, seed set C" do
    assert {:ok, _metadata} =
             StreamData.check_all(
               combined(),
               [initial_seed: {99, 88, 77}, max_runs: 25],
               &agrees?/1
             )
  end

  test "M1 class mutant (remove keeps dots) diverges from oracle" do
    trace = %{replicas: [1], ops: [{:add, 1, :a, 1}, {:remove, 1, :a}]}

    reads =
      MutantRemove |> Harness.run(trace, @full) |> then(&Harness.reads(MutantRemove, &1))

    assert reads == %{1 => %{a: 1}}
    assert Oracle.run(trace, @full) == %{1 => %{}}
  end

  test "M4 class mutant (join drops intersection) diverges from oracle" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}]}

    reads = MutantJoin |> Harness.run(trace, @full) |> then(&Harness.reads(MutantJoin, &1))

    assert reads == %{1 => %{}, 2 => %{}}
    assert Oracle.run(trace, @full) == %{1 => %{a: 1}, 2 => %{a: 1}}
  end

  test "M5 class mutant (compress keeps min) diverges from oracle via compress-aware trace" do
    trace = %{
      replicas: [1, 2],
      ops: [{:add, 1, :a, 1}, {:add, 1, :a, 2}, {:compress, 1}]
    }

    reads =
      MutantCompress
      |> Harness.run(trace, @full)
      |> then(&Harness.reads(MutantCompress, &1))

    assert reads == %{1 => %{a: 1}, 2 => %{a: 1}}
    assert Oracle.run(trace, @full) == %{1 => %{a: 2}, 2 => %{a: 2}}
  end

  test "unmutated fixture compress keeps the winner (M5 control)" do
    trace = %{
      replicas: [1, 2],
      ops: [{:add, 1, :a, 1}, {:add, 1, :a, 2}, {:compress, 1}]
    }

    reads =
      AwlwwFixture |> Harness.run(trace, @full) |> then(&Harness.reads(AwlwwFixture, &1))

    assert reads == Oracle.run(trace, @full)
  end
end
