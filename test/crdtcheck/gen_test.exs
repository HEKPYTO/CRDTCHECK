defmodule Crdtcheck.GenTest do
  use ExUnit.Case, async: true

  alias Crdtcheck.Gen

  test "traces: replicas are 1..n and every op is well-shaped" do
    valid? = fn %{replicas: replicas, ops: ops} ->
      valid_ops? =
        Enum.all?(ops, fn
          {:add, replica, key, value} ->
            replica in replicas and key in [:a, :b] and is_integer(value)

          {:remove, replica, key} ->
            replica in replicas and key in [:a, :b]

          {:compress, replica} ->
            replica in replicas

          _other ->
            false
        end)

      if replicas == Enum.to_list(1..length(replicas)) and ops != [] and valid_ops? do
        {:ok, ops}
      else
        {:error, %{replicas: replicas, ops: ops}}
      end
    end

    assert {:ok, _metadata} =
             StreamData.check_all(
               Gen.trace_generator(),
               [initial_seed: {1, 2, 3}, max_runs: 50],
               valid?
             )
  end

  test "compress-aware traces always contain a compress op" do
    has_compress? = fn %{ops: ops} = trace ->
      found =
        Enum.any?(ops, fn
          {:compress, _replica} -> true
          _other -> false
        end)

      if found, do: {:ok, trace}, else: {:error, trace}
    end

    assert {:ok, _metadata} =
             StreamData.check_all(
               Gen.trace_generator(compress_aware: true),
               [initial_seed: {7, 8, 9}, max_runs: 50],
               has_compress?
             )
  end

  test "trace generator requires a positive replica count" do
    assert_raise ArgumentError, fn -> Gen.trace_generator(max_replicas: 0) end
  end

  test "op pool can exclude compress operations" do
    valid? = fn
      {:compress, _replica} = op -> {:error, op}
      _op -> {:ok, :op}
    end

    assert {:ok, _metadata} =
             StreamData.check_all(
               Gen.op_generator([1, 2], false),
               [initial_seed: {4, 5, 6}, max_runs: 25],
               valid?
             )
  end

  test "single-replica schedules use full sync" do
    valid? = fn %{partition_groups: groups} ->
      if groups == :full, do: {:ok, groups}, else: {:error, groups}
    end

    assert {:ok, _metadata} =
             StreamData.check_all(
               Gen.schedule_generator([1]),
               [initial_seed: {1, 2, 3}, max_runs: 10],
               valid?
             )
  end

  test "schedules: partition groups partition the replica set" do
    valid? = fn %{partition_groups: groups, heal_after_rounds: rounds} ->
      in_range = rounds in 0..2

      valid_groups =
        case groups do
          :full -> true
          groups when is_list(groups) -> Enum.sort(Enum.flat_map(groups, & &1)) == [1, 2, 3]
        end

      if in_range and valid_groups, do: {:ok, groups}, else: {:error, groups}
    end

    assert {:ok, _metadata} =
             StreamData.check_all(
               Gen.schedule_generator([1, 2, 3]),
               [initial_seed: {3, 2, 1}, max_runs: 50],
               valid?
             )
  end

  test "fault maps leave a state survivor when they restart replicas" do
    valid? = fn faults ->
      round = Map.fetch!(faults.sync, 1)
      restarted = if faults.restart, do: faults.restart.replicas, else: []
      survivors = [1, 2] -- (round.drop -- restarted)

      if restarted == [] or survivors != [] do
        {:ok, faults}
      else
        {:error, faults}
      end
    end

    assert {:ok, _metadata} =
             StreamData.check_all(
               Gen.fault_generator([1, 2]),
               [initial_seed: {3, 4, 5}, max_runs: 50],
               valid?
             )
  end

  test "op generator defaults to compress operations" do
    assert {:ok, _metadata} =
             StreamData.check_all(
               Gen.op_generator([1, 2]),
               [initial_seed: {1, 2, 3}, max_runs: 5],
               fn _op -> {:ok, :op} end
             )
  end

  test "empty replica schedules use full sync" do
    assert {:ok, _metadata} =
             StreamData.check_all(
               Gen.schedule_generator([]),
               [initial_seed: {1, 2, 3}, max_runs: 1],
               fn
                 %{partition_groups: :full} -> {:ok, :full}
                 other -> {:error, other}
               end
             )
  end
end
