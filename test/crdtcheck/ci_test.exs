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
    assert [%{status: :fail, message: message}] = report.targets
    assert message =~ "property :spec failed"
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
    assert [%{status: :fail, message: message}] = report.targets
    assert message =~ "property :spec failed"
    assert %{trace: _, schedule: _} = shrunk
    assert target == BadMapTarget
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
end
