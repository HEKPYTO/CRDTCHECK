defmodule Crdtcheck.Target do
  @moduledoc """
  Behaviour for a state-based target with its own trace generator and oracle.

  A target owns three things that the map-specific `Crdtcheck.Properties` path
  cannot infer: its operation shape, its state join, and its independent
  expected-state model. `Crdtcheck.TargetRunner` runs the shared rounds
  protocol over these callbacks.

  The oracle callback must not call the target library. Keep the model
  independent, as with `Crdtcheck.Oracle`.
  """

  @callback new() :: term
  @callback op_replica(term) :: term
  @callback apply_op(term, term) :: term
  @callback join(term, term) :: term
  @callback read(term) :: term
  @callback trace_generator(keyword) :: term
  @callback oracle(map, map) :: term
  @callback check_all(keyword) :: {:ok, map} | {:error, map}
end
