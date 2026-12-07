defmodule Crdtcheck.ExUnitLayerTest do
  use Crdtcheck

  alias Crdtcheck.TestSupport.AwlwwFixture

  check_crdt(AwlwwFixture, initial_seed: {42, 43, 44}, max_runs: 15)
end
