defmodule Crdtcheck.TestSupport.ThrowingTarget do
  def check_all(_opts), do: throw(:ci_boom)
end

defmodule Crdtcheck.TestSupport.TupleFailureTarget do
  def check_all(_opts) do
    {:error,
     %{
       seed: {1, 2, 3},
       target: __MODULE__,
       shrunk_failure:
         {%{replicas: [1], ops: []}, %{partition_groups: :full, heal_after_rounds: 0}}
     }}
  end
end

defmodule Crdtcheck.CITest do
  use ExUnit.Case, async: true

  alias Crdtcheck.CI
  alias Crdtcheck.TestSupport.{AwlwwFixture, BadMapTarget, MapTarget, MutantJoin}

  @pass_target %{
    module: AwlwwFixture,
    property: :spec,
    initial_seed: {1, 2, 3},
    max_runs: 5,
    compress_aware: false,
    include_compress: false
  }

  test "passes a seeded target" do
    report = CI.run(%{targets: [@pass_target]})

    assert report.status == :pass
    assert report.failures == 0
    assert [%{module: AwlwwFixture, status: :pass}] = report.targets
  end

  test "fails a semantics mutant" do
    target = %{@pass_target | module: MutantJoin}
    report = CI.run(%{targets: [target]})

    assert report.status == :fail
    assert report.failures == 1
    assert [failure] = report.targets
    assert failure.status == :fail
    assert failure.message =~ "property :spec failed"
    assert {:error, _} = Crdtcheck.replay(failure)
  end

  test "passes a target module" do
    target = %{target: MapTarget, property: :spec, initial_seed: {1, 2, 3}, max_runs: 5}
    report = CI.run(%{targets: [target]})

    assert report.status == :pass
    assert [%{module: MapTarget, status: :pass}] = report.targets
  end

  test "fails a target module with a wrong oracle" do
    target = %{target: BadMapTarget, property: :spec, initial_seed: {1, 2, 3}, max_runs: 5}
    report = CI.run(%{targets: [target]})

    assert report.status == :fail

    assert [%{status: :fail, message: message, shrunk_failure: shrunk, target: target}] =
             report.targets

    assert message =~ "property :spec failed"
    assert %{trace: _, schedule: _} = shrunk
    assert target == BadMapTarget

    path =
      Path.join(System.tmp_dir!(), "crdtcheck-target-#{System.unique_integer([:positive])}.xml")

    CI.write_junit(report, path)
    xml = File.read!(path)
    assert xml =~ "trace"
    assert xml =~ "schedule"
    File.rm!(path)
  end

  test "JUnit strips invalid XML control characters" do
    path =
      Path.join(System.tmp_dir!(), "crdtcheck-junit-#{System.unique_integer([:positive])}.xml")

    report = %{
      targets: [
        %{
          module: String,
          property: :spec,
          status: :fail,
          message: <<0, 1, "bad", 0x0B, 0xEF, 0xBF, 0xBE, 0xEF, 0xBF, 0xBF, 0xFF, "tail">>,
          duration_ms: 0
        }
      ],
      failures: 1,
      duration_ms: 0
    }

    CI.write_junit(report, path)
    xml = File.read!(path)
    File.rm!(path)

    refute String.contains?(xml, <<0>>)
    refute String.contains?(xml, <<0x0B>>)
    refute String.contains?(xml, <<0xEF, 0xBF, 0xBE>>)
    refute String.contains?(xml, <<0xEF, 0xBF, 0xBF>>)
    assert String.contains?(xml, "bad")
    assert String.contains?(xml, "tail")
  end

  test "fails when no targets are configured" do
    report = CI.run(%{targets: []})

    assert report.status == :fail
    assert report.error == "no targets configured"
  end

  test "writes JSON and JUnit reports" do
    dir = Path.join(System.tmp_dir!(), "crdtcheck-ci-#{System.unique_integer([:positive])}")
    json_path = Path.join(dir, "report.json")
    junit_path = Path.join(dir, "report.xml")

    try do
      report = CI.run(%{targets: [@pass_target]})
      CI.write_json(report, json_path)
      CI.write_junit(report, junit_path)

      assert File.read!(json_path) =~ "\"status\":\"pass\""
      assert File.read!(junit_path) =~ ~s(<testsuite name="crdtcheck")
      assert File.read!(junit_path) =~ ~s(<testcase)
    after
      File.rm_rf!(dir)
    end
  end

  test "JUnit marks failures" do
    dir = Path.join(System.tmp_dir!(), "crdtcheck-ci-fail-#{System.unique_integer([:positive])}")
    junit_path = Path.join(dir, "report.xml")

    try do
      report = CI.run(%{targets: [%{@pass_target | module: MutantJoin}]})
      CI.write_junit(report, junit_path)
      assert File.read!(junit_path) =~ "<failure"
    after
      File.rm_rf!(dir)
    end
  end

  test "accepts list configs and non-map configs" do
    assert %{status: :fail, error: "no targets configured"} = CI.run(targets: [])
    assert %{status: :fail, error: "no targets configured"} = CI.run(:not_a_config)
  end

  test "missing seed becomes a failure" do
    report = CI.run(%{targets: [%{module: AwlwwFixture, property: :spec}]})

    assert [%{status: :fail, message: message}] = report.targets
    assert message =~ "initial_seed"
  end

  test "thrown target failure and tuple shrunk failure are retained" do
    thrown =
      CI.run(%{
        targets: [
          %{
            target: Crdtcheck.TestSupport.ThrowingTarget,
            initial_seed: {1, 2, 3},
            max_runs: 1
          }
        ]
      })

    assert [%{status: :fail, message: message}] = thrown.targets
    assert message =~ "ci_boom"

    tuple =
      CI.run(%{
        targets: [
          %{
            target: Crdtcheck.TestSupport.TupleFailureTarget,
            initial_seed: {1, 2, 3},
            max_runs: 1
          }
        ]
      })

    assert [%{status: :fail, shrunk_failure: %{trace: _, schedule: _}}] = tuple.targets
  end

  test "JUnit handles empty, long, and incomplete messages" do
    path =
      Path.join(
        System.tmp_dir!(),
        "crdtcheck-junit-edge-#{System.unique_integer([:positive])}.xml"
      )

    report = %{
      targets: [
        %{
          module: String,
          property: :spec,
          status: :fail,
          message: "",
          duration_ms: 0
        },
        %{
          module: String,
          property: :spec,
          status: :fail,
          message: String.duplicate("x", 70_000),
          duration_ms: 0
        },
        %{
          module: String,
          property: :spec,
          status: :fail,
          message: <<0xC3>>,
          duration_ms: 0
        }
      ],
      failures: 3,
      duration_ms: 0
    }

    CI.write_junit(report, path)
    xml = File.read!(path)
    File.rm!(path)

    assert String.contains?(xml, "x")
    assert String.contains?(xml, "�")
  end
end
