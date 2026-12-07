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
end
