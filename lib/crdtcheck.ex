defmodule Crdtcheck do
  @moduledoc """
  Multi-replica conformance tester for Elixir CRDTs.

  Surface: duck-interface validation (`Crdtcheck.Interface`), trace/schedule
  generators (`Crdtcheck.Gen`), the pure rounds harness
  (`Crdtcheck.Harness`), the independent spec oracle (`Crdtcheck.Oracle`),
  normative properties (`Crdtcheck.Properties`), and counterexample
  artifacts with deterministic replay (`Crdtcheck.Report`, re-exported here
  as `replay/1`).
  """

  @doc """
  Replay an artifact from its `:module`, `:trace`, `:schedule`, and
  `:property` alone. See `Crdtcheck.Report.replay/1`.
  """
  def replay(artifact), do: Crdtcheck.Report.replay(artifact)
end
