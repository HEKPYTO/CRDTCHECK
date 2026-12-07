defmodule Crdtcheck.FlagshipTest do
  use ExUnit.Case, async: true

  alias Crdtcheck.{Interface, Properties, Report}

  @moduledoc """
  Flagship integration: real `DeltaCrdt.AWLWWMap` (delta_crdt 0.6.5) under
  the rounds harness and spec oracle at fixed seeds. Green here is evidence
  within these seeds and budgets, never proof.

  Recorded upstream limitation: in 0.6.5, `compress_dots/1` raises on an
  already-compressed (map-shaped) dots state, so random traces here run
  without compress ops; compress is exercised once on a fresh state in the
  hand trace. Compress-aware random coverage stays on the kit fixture.
  """

  @full %{partition_groups: :full, heal_after_rounds: 0}

  test "real AWLWWMap satisfies the duck interface" do
    assert Interface.validate(DeltaCrdt.AWLWWMap) == :ok
  end

  test "oracle agrees with real AWLWWMap on a hand trace with compress" do
    trace = %{
      replicas: [1, 2],
      ops: [
        {:compress, 1},
        {:add, 1, :a, 1},
        {:add, 1, :a, 2},
        {:add, 2, :b, 3},
        {:remove, 1, :a}
      ]
    }

    artifact = Report.artifact(DeltaCrdt.AWLWWMap, trace, @full)

    assert artifact.oracle_diff == %{}
    assert artifact.reads == %{1 => %{b: 3}, 2 => %{b: 3}}
  end

  test "spec property agrees with real AWLWWMap at fixed seed A" do
    assert {:ok, %{property: :spec, seed: {1, 2, 3}}} =
             Properties.check_all(DeltaCrdt.AWLWWMap, :spec,
               initial_seed: {1, 2, 3},
               max_runs: 25,
               compress_aware: false,
               include_compress: false
             )
  end

  test "convergence, heal, idempotence, and no-resurrection hold on real AWLWWMap hand traces" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}, {:add, 2, :b, 2}]}
    partitioned = %{partition_groups: [[1], [2]], heal_after_rounds: 1}
    removed = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}, {:remove, 1, :a}]}

    assert {:ok, _} = Properties.run_property(DeltaCrdt.AWLWWMap, :convergence, trace, @full)

    assert {:ok, _} =
             Properties.run_property(DeltaCrdt.AWLWWMap, :heal_equivalence, trace, partitioned)

    assert {:ok, _} = Properties.run_property(DeltaCrdt.AWLWWMap, :idempotence, trace, @full)

    assert {:ok, %{resurrected_in: []}} =
             Properties.run_property(DeltaCrdt.AWLWWMap, :no_resurrection, removed, @full)
  end

  test "spec property agrees with real AWLWWMap at fixed seed B" do
    assert {:ok, %{property: :spec, seed: {10, 20, 30}}} =
             Properties.check_all(DeltaCrdt.AWLWWMap, :spec,
               initial_seed: {10, 20, 30},
               max_runs: 25,
               compress_aware: false,
               include_compress: false
             )
  end
end
