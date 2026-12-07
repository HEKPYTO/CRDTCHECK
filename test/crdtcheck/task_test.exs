defmodule Crdtcheck.TaskTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Crdtcheck.TestSupport.{AwlwwFixture, MutantJoin}

  setup do
    dir = Path.join(System.tmp_dir!(), "crdtcheck-task-#{System.unique_integer([:positive])}")
    File.mkdir_p!(dir)
    on_exit(fn -> File.rm_rf!(dir) end)
    %{dir: dir}
  end

  test "runs a passing config and writes a report", %{dir: dir} do
    config = write_config(dir, AwlwwFixture)
    output = Path.join(dir, "report.json")

    assert capture_io(fn ->
             Mix.Tasks.Crdtcheck.run([
               "--config",
               config,
               "--format",
               "json",
               "--output",
               output
             ])
           end) =~ "crdtcheck pass"

    assert File.read!(output) =~ "\"status\":\"pass\""
  end

  test "writes a failing report before raising", %{dir: dir} do
    config = write_config(dir, MutantJoin)
    output = Path.join(dir, "report.json")

    assert_raise Mix.Error, fn ->
      Mix.Tasks.Crdtcheck.run([
        "--config",
        config,
        "--format",
        "json",
        "--output",
        output
      ])
    end

    assert File.read!(output) =~ "\"status\":\"fail\""
  end

  test "rejects a missing config" do
    assert_raise Mix.Error, fn ->
      Mix.Tasks.Crdtcheck.run(["--config", "/nonexistent/crdtcheck.exs"])
    end
  end

  test "rejects a non-map config", %{dir: dir} do
    config = Path.join(dir, "bad.exs")
    File.write!(config, ":not_a_config")

    assert_raise Mix.Error, fn -> Mix.Tasks.Crdtcheck.run(["--config", config]) end
  end

  test "rejects an unknown format", %{dir: dir} do
    config = write_config(dir, AwlwwFixture)

    assert_raise Mix.Error, fn ->
      Mix.Tasks.Crdtcheck.run(["--config", config, "--format", "yaml"])
    end
  end

  test "rejects invalid options" do
    assert_raise Mix.Error, fn -> Mix.Tasks.Crdtcheck.run(["--bogus"]) end
  end

  defp write_config(dir, module) do
    path = Path.join(dir, "crdtcheck.exs")

    File.write!(path, """
    %{
      targets: [
        %{
          module: #{inspect(module)},
          property: :spec,
          initial_seed: {1, 2, 3},
          max_runs: 5,
          compress_aware: false,
          include_compress: false
        }
      ]
    }
    """)

    path
  end
end
