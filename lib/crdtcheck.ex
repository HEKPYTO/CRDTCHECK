defmodule Crdtcheck do
  @moduledoc """
  Multi-replica conformance tester for Elixir CRDTs.

  Surface: duck-interface validation (`Crdtcheck.Interface`), trace/schedule
  generators (`Crdtcheck.Gen`), the pure rounds harness
  (`Crdtcheck.Harness`), the independent spec oracle (`Crdtcheck.Oracle`),
  normative properties (`Crdtcheck.Properties`), reference models
  (`Crdtcheck.Models.*`), and counterexample artifacts with deterministic
  replay (`Crdtcheck.Report`, re-exported here as `replay/1`).

  ## ExUnit sugar

      defmodule MyCrdtTest do
        use Crdtcheck

        check_crdt MyCrdt, initial_seed: {1, 2, 3}, max_runs: 50
      end

  generates a seeded spec-oracle test. A failure raises with the shrunk,
  replayable artifact as its message. Results are evidence within the
  stated seed and budget, never proof of correctness.
  """

  defmacro __using__(_opts) do
    quote do
      use ExUnit.Case
      import Crdtcheck, only: [check_crdt: 1, check_crdt: 2]
    end
  end

  @doc """
  Generate a seeded property test for `module`. Options are passed to
  `Crdtcheck.Properties.check_all/3`: `:initial_seed` (required 3-int
  tuple), `:property` (default `:spec`), `:max_runs` (default 50),
  `:compress_aware` (default true), and `:include_compress` (default true).
  Pass `compress_aware: false, include_compress: false` for modules whose
  `compress_dots/1` cannot tolerate repeated calls.
  """
  defmacro check_crdt(module, opts \\ []) do
    test_name = "crdtcheck " <> Macro.to_string(module)

    quote do
      test unquote(test_name) do
        Crdtcheck.__run_check__(unquote(module), unquote(opts))
      end
    end
  end

  @doc false
  def __run_check__(module, opts) do
    property = Keyword.get(opts, :property, :spec)
    seed = Keyword.fetch!(opts, :initial_seed)
    max_runs = Keyword.get(opts, :max_runs, 50)

    check_opts =
      [initial_seed: seed, max_runs: max_runs] ++
        Keyword.take(opts, [:compress_aware, :include_compress])

    case Crdtcheck.Properties.check_all(module, property, check_opts) do
      {:ok, _summary} ->
        :ok

      {:error, failure} ->
        %{message: message} = Crdtcheck.Report.failure(failure.shrunk_failure, seed)
        raise ExUnit.AssertionError, message: message
    end
  end

  @doc """
  Replay an artifact from its `:module`, `:trace`, `:schedule`, and
  `:property` alone. Target failures dispatch to
  `Crdtcheck.TargetRunner.replay/1`; map-path CI failures use their retained
  shrunk failure.
  """
  def replay(%{target: target} = artifact) when is_atom(target) and not is_nil(target),
    do: Crdtcheck.TargetRunner.replay(artifact)

  def replay(%{module: module, shrunk_failure: %{trace: trace, schedule: schedule}} = artifact) do
    Crdtcheck.Report.replay(%{
      module: module,
      trace: trace,
      schedule: schedule,
      property: Map.get(artifact, :property, :spec),
      seed: Map.get(artifact, :seed)
    })
  end

  def replay(artifact), do: Crdtcheck.Report.replay(artifact)
end
