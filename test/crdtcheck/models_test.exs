defmodule Crdtcheck.ModelsTest do
  use ExUnit.Case, async: true

  alias Crdtcheck.Interface
  alias Crdtcheck.Models.{GCounter, LWWRegister, ORSet, PNCounter}

  test "all reference models satisfy the duck interface" do
    assert Interface.validate(GCounter) == :ok
    assert Interface.validate(PNCounter) == :ok
    assert Interface.validate(ORSet) == :ok
    assert Interface.validate(LWWRegister) == :ok
  end

  test "GCounter: quiescent read is the total increment count" do
    r1 = GCounter.increment(1, GCounter.increment(1, GCounter.new()))
    r2 = GCounter.increment(2, GCounter.new())
    merged = GCounter.join(r1, r2, []) |> GCounter.join(r1, [])

    assert GCounter.read(merged) == 3
  end

  test "PNCounter: quiescent read is the algebraic sum, negatives kept" do
    state =
      PNCounter.increment(1, PNCounter.decrement(1, PNCounter.decrement(1, PNCounter.new())))

    assert PNCounter.read(state) == -1
  end

  test "ORSet: observed remove deletes; concurrent unseen add survives" do
    r1 = ORSet.add(:x, 1, ORSet.new())
    r2 = ORSet.join(ORSet.new(), r1, [])

    removed = ORSet.remove(:x, 2, r2)
    concurrent = ORSet.add(:x, 1, r1)

    assert ORSet.read(ORSet.join(removed, concurrent, [])) == MapSet.new([:x])
    assert ORSet.read(ORSet.join(removed, r1, [])) == MapSet.new()
  end

  test "LWWRegister: winner is max {timestamp, node}" do
    r1 = LWWRegister.write(:v1, 5, 2, LWWRegister.new())
    r2 = LWWRegister.write(:v2, 5, 1, LWWRegister.new())
    r3 = LWWRegister.write(:v3, 4, 9, LWWRegister.new())

    assert LWWRegister.read(LWWRegister.join(r1, r2, [])) == :v1
    assert LWWRegister.read(LWWRegister.join(r2, r3, [])) == :v2
  end

  test "model auxiliary callbacks: compress, node_ids_in_use, read/2" do
    gc = GCounter.increment(3, GCounter.new())
    assert GCounter.read(GCounter.compress_dots(gc), :ignored) == 1
    assert GCounter.node_ids_in_use(gc) == MapSet.new([3])
    assert GCounter.read(GCounter.join(GCounter.new(), GCounter.new(), [])) == 0

    pn =
      PNCounter.new()
      |> then(&PNCounter.increment(2, &1))
      |> then(&PNCounter.decrement(2, &1))

    pn_other = PNCounter.increment(2, PNCounter.new())
    assert PNCounter.read(PNCounter.compress_dots(pn)) == 0
    assert PNCounter.read(PNCounter.join(pn, pn_other, []), :ignored) == 0
    assert PNCounter.node_ids_in_use(pn) == MapSet.new([2])

    set = ORSet.add(:x, 4, ORSet.new())
    assert ORSet.compress_dots(set) == set
    assert ORSet.read(set, :x)
    refute ORSet.read(set, :y)
    assert ORSet.node_ids_in_use(set) == MapSet.new([4])

    assert LWWRegister.read(LWWRegister.new()) == nil
    assert LWWRegister.node_ids_in_use(LWWRegister.new()) == MapSet.new()
    assert LWWRegister.read(LWWRegister.join(LWWRegister.new(), LWWRegister.new(), [])) == nil

    reg = LWWRegister.write(:v, 1, 9, LWWRegister.new())
    assert LWWRegister.compress_dots(reg) == reg
    assert LWWRegister.read(reg, :ignored) == :v
    assert LWWRegister.node_ids_in_use(reg) == MapSet.new([9])
  end
end
