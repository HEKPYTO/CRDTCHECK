defmodule Crdtcheck.MutantsTest do
  use ExUnit.Case, async: true

  alias Crdtcheck.Models.{GCounter, LWWRegister, ORSet, PNCounter}

  alias Crdtcheck.TestSupport.{
    MutantGCounterMaxTotalJoin,
    MutantGCounterSumJoin,
    MutantJoin,
    MutantJoinTruncation,
    MutantLWWInverted,
    MutantORSetPartialRemove,
    MutantORSetTagReuse,
    MutantPNClamp,
    MutantRemove
  }

  @full %{partition_groups: :full, heal_after_rounds: 0}

  test "normative 1: AWLWWMap remove does not invalidate dots is killed" do
    trace = %{replicas: [1], ops: [{:add, 1, :a, 1}, {:remove, 1, :a}]}

    reads = MutantRemove |> oracle_reads(trace)

    assert reads == %{1 => %{a: 1}}
  end

  test "normative 2: GCounter join=sum not max is killed" do
    build = fn module ->
      r1 = module.increment(1, module.increment(1, module.new()))
      r2 = module.increment(2, module.new())
      module.join(module.join(r1, r2, []), r1, [])
    end

    assert GCounter.read(build.(GCounter)) == 3
    assert MutantGCounterSumJoin.read(build.(MutantGCounterSumJoin)) == 5
  end

  test "normative 3: GCounter join=max-total-vector not sum is killed" do
    build = fn module ->
      r1 = module.increment(1, module.increment(1, module.new()))
      r2 = module.increment(2, module.new())
      module.join(r1, r2, [])
    end

    assert GCounter.read(build.(GCounter)) == 3
    assert MutantGCounterMaxTotalJoin.read(build.(MutantGCounterMaxTotalJoin)) == 2
  end

  test "normative 4: ORSet partial-dots remove is killed" do
    build = fn module ->
      r1 = module.add(:x, 1, module.add(:x, 1, module.new()))
      r2 = module.join(module.new(), r1, [])
      module.remove(:x, 2, r2)
    end

    assert ORSet.read(build.(ORSet)) == MapSet.new()
    assert ORSet.read(build.(MutantORSetPartialRemove)) == MapSet.new([:x])
  end

  test "normative 5: ORSet tag reuse is killed" do
    build = fn module ->
      r1 = module.add(:x, 1, module.new())
      r2 = module.join(module.new(), r1, [])
      removed = module.remove(:x, 2, r2)
      r1_synced = module.join(r1, removed, [])
      readded = module.add(:x, 1, r1_synced)
      module.join(readded, removed, [])
    end

    assert ORSet.read(build.(ORSet)) == MapSet.new([:x])
    assert ORSet.read(build.(MutantORSetTagReuse)) == MapSet.new()
  end

  test "normative 6: LWWRegister tie-break inverted is killed" do
    build = fn module ->
      r1 = module.write(:v1, 5, 2, module.new())
      r2 = module.write(:v2, 5, 1, module.new())
      module.join(r1, r2, [])
    end

    assert LWWRegister.read(build.(LWWRegister)) == :v1
    assert MutantLWWInverted.read(build.(MutantLWWInverted)) == :v2
  end

  test "normative 7: join drops causal dots (resurrection class) is killed" do
    trace = %{replicas: [1, 2], ops: [{:add, 1, :a, 1}]}

    reads = MutantJoin |> oracle_reads(trace)

    assert reads == %{1 => %{}, 2 => %{}}
  end

  test "normative 8: PN-counter clamp at 0 is killed" do
    build = fn module ->
      module.increment(1, module.decrement(1, module.decrement(1, module.new())))
    end

    assert PNCounter.read(build.(PNCounter)) == -1
    assert MutantPNClamp.read(build.(MutantPNClamp)) == 1
  end

  test "spike M2: join context truncation resurrects a removed key is killed" do
    alias Crdtcheck.TestSupport.AwlwwFixture

    chain = fn join_module ->
      added = AwlwwFixture.add(:a, 1, 1, AwlwwFixture.new())
      removed = AwlwwFixture.remove(:a, 1, added)
      AwlwwFixture.join(join_module.join(AwlwwFixture.new(), removed, []), added, [])
    end

    assert AwlwwFixture.read(chain.(AwlwwFixture)) == %{}
    assert AwlwwFixture.read(chain.(MutantJoinTruncation)) == %{a: 1}
  end

  defp oracle_reads(module, trace) do
    module
    |> Crdtcheck.Harness.run(trace, @full)
    |> then(&Crdtcheck.Harness.reads(module, &1))
  end
end
