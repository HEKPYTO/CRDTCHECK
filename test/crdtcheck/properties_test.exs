defmodule Crdtcheck.PropertiesTest do
  use ExUnit.Case, async: true

  alias Crdtcheck.Properties
  alias Crdtcheck.TestSupport.{AwlwwFixture, MutantJoin, MutantRemove}

  @full %{partition_groups: :full, heal_after_rounds: 0}
  @partitioned %{partition_groups: [[1], [2]], heal_after_rounds: 1}

  test "spec passes on the correct fixture" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}, {:add, 1, :a, 2}, {:compress, 1}]}

    assert {:ok, %{property: :spec}} = Properties.run_property(AwlwwFixture, :spec, trace, @full)
  end

  test "convergence passes where spec fails on M4-class mutant (uniformly wrong states converge)" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}]}

    assert {:ok, _info} = Properties.run_property(MutantJoin, :convergence, trace, @full)
    assert {:error, %{property: :spec}} = Properties.run_property(MutantJoin, :spec, trace, @full)
  end

  test "heal equivalence holds on the correct fixture" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}, {:add, 2, :b, 2}]}

    assert {:ok, _info} =
             Properties.run_property(AwlwwFixture, :heal_equivalence, trace, @partitioned)
  end

  test "idempotence fails on M4-class mutant and passes on the correct fixture" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}]}

    assert {:error, %{property: :idempotence, self_join_stable: false}} =
             Properties.run_property(MutantJoin, :idempotence, trace, @full)

    assert {:ok, _info} = Properties.run_property(AwlwwFixture, :idempotence, trace, @full)
  end

  test "no resurrection: stale pre-remove snapshot cannot resurrect a removed key" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}, {:remove, 1, :a}]}

    assert {:ok, %{property: :no_resurrection, resurrected_in: []}} =
             Properties.run_property(AwlwwFixture, :no_resurrection, trace, @full)
  end

  test "no resurrection skips traces without a remove" do
    trace = %{replicas: [1], ops: [{:add, 1, :a, 1}]}

    assert Properties.run_property(AwlwwFixture, :no_resurrection, trace, @full) == :skip
  end

  test "check_all spec passes on the correct fixture at a fixed seed" do
    assert {:ok, %{property: :spec, seed: {5, 6, 7}, runs: 25}} =
             Properties.check_all(AwlwwFixture, :spec, initial_seed: {5, 6, 7}, max_runs: 25)
  end

  test "check_all spec fails on M1-class mutant at a fixed seed" do
    assert {:error, %{shrunk_failure: failure, seed: {5, 6, 7}}} =
             Properties.check_all(MutantRemove, :spec, initial_seed: {5, 6, 7}, max_runs: 25)

    assert failure.module == MutantRemove
    assert failure.property_result.property == :spec
    assert failure.property_result.oracle_diff != %{}
  end
end
