defmodule Crdtcheck.RiakOrSetTargetTest do
  use ExUnit.Case, async: true

  alias Crdtcheck.TargetRunner
  alias Crdtcheck.TestSupport.RiakOrSetTarget

  test "real riak_dt ORSet matches the independent oracle" do
    assert {:ok, %{property: :spec, runs: 10}} =
             TargetRunner.check_all(RiakOrSetTarget, initial_seed: {1, 2, 3}, max_runs: 10)
  end
end
