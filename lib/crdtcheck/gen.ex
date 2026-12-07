defmodule Crdtcheck.Gen do
  @moduledoc """
  Trace and schedule generators.

  A trace is `%{replicas: [id], ops: [op]}` where an op is
  `{:add, replica, key, value}`, `{:remove, replica, key}`, or
  `{:compress, replica}`. A schedule is
  `%{partition_groups: :full | [[id]], heal_after_rounds: non_neg_integer}`:
  `heal_after_rounds` rounds run inside each partition group, then the
  harness heals with full rounds.

  With `compress_aware: true`, at least one `{:compress, _}` op is inserted
  (the M5 blind-spot class).
  """

  alias StreamData

  @keys [:a, :b]
  @values [1, 2, 3]

  @doc "Generator of traces over 1 to `max_replicas` replicas (default 3)."
  def trace_generator(opts \\ []) do
    max_replicas = Keyword.get(opts, :max_replicas, 3)

    unless is_integer(max_replicas) and max_replicas > 0 do
      raise ArgumentError, "max_replicas must be a positive integer"
    end

    compress_aware = Keyword.get(opts, :compress_aware, false)
    include_compress = Keyword.get(opts, :include_compress, true)

    StreamData.bind(StreamData.integer(1..max_replicas), fn n ->
      replicas = Enum.to_list(1..n)

      StreamData.bind(
        StreamData.list_of(op_generator(replicas, include_compress),
          min_length: 1,
          max_length: 12
        ),
        fn ops ->
          if compress_aware do
            StreamData.map(StreamData.integer(0..length(ops)), fn position ->
              compress = {:compress, hd(replicas)}
              %{replicas: replicas, ops: List.insert_at(ops, position, compress)}
            end)
          else
            StreamData.constant(%{replicas: replicas, ops: ops})
          end
        end
      )
    end)
  end

  @doc "Generator of single ops over the given replicas."
  def op_generator(replicas, include_compress \\ true) do
    add =
      {5,
       StreamData.bind(StreamData.member_of(replicas), fn replica ->
         StreamData.bind(StreamData.member_of(@keys), fn key ->
           StreamData.map(StreamData.member_of(@values), fn value ->
             {:add, replica, key, value}
           end)
         end)
       end)}

    remove =
      {2,
       StreamData.bind(StreamData.member_of(replicas), fn replica ->
         StreamData.map(StreamData.member_of(@keys), fn key ->
           {:remove, replica, key}
         end)
       end)}

    compress =
      {1,
       StreamData.map(StreamData.member_of(replicas), fn replica ->
         {:compress, replica}
       end)}

    StreamData.frequency(if include_compress, do: [add, remove, compress], else: [add, remove])
  end

  @doc """
  Generator of round-1 distributed fault maps over the given replicas.

  Faults are `drop`, `duplicate`, and `reorder` for the first heal round, plus
  an optional restart after that round. Round 2 is left fault-free so the
  replicas can heal. Use with an explicit `:initial_seed` for replay.
  """
  def fault_generator(replicas) do
    replicas = Enum.uniq(replicas)
    count = length(replicas)

    flags = fn ->
      StreamData.list_of(StreamData.member_of([true, false]),
        min_length: count,
        max_length: count
      )
    end

    StreamData.bind(flags.(), fn drop_flags ->
      StreamData.bind(flags.(), fn duplicate_flags ->
        StreamData.bind(StreamData.member_of([true, false]), fn reorder ->
          StreamData.bind(flags.(), fn restart_flags ->
            StreamData.map(StreamData.member_of([true, false]), fn restart? ->
              drop = pick(drop_flags, replicas)

              restart_ids =
                case replicas -- drop do
                  [] ->
                    []

                  [survivor | _] ->
                    if restart? do
                      restart_flags
                      |> pick(replicas)
                      |> Enum.reject(&(&1 == survivor))
                    else
                      []
                    end
                end

              %{
                sync: %{
                  1 => %{
                    drop: drop,
                    duplicate: pick(duplicate_flags, replicas),
                    reorder: reorder
                  }
                },
                restart:
                  if(restart_ids == [],
                    do: nil,
                    else: %{round: 1, replicas: restart_ids}
                  )
              }
            end)
          end)
        end)
      end)
    end)
  end

  defp pick(flags, replicas) do
    replicas
    |> Enum.zip(flags)
    |> Enum.flat_map(fn
      {replica, true} -> [replica]
      _ -> []
    end)
  end

  @doc "Generator of schedules over the given replicas (full sync or one partition split)."
  def schedule_generator(replicas) do
    StreamData.bind(StreamData.integer(0..2), fn heal_after ->
      case replicas do
        [] ->
          StreamData.constant(%{partition_groups: :full, heal_after_rounds: heal_after})

        [_single] ->
          StreamData.constant(%{partition_groups: :full, heal_after_rounds: heal_after})

        _ ->
          StreamData.one_of([
            StreamData.constant(%{partition_groups: :full, heal_after_rounds: heal_after}),
            StreamData.map(StreamData.member_of(replicas), fn first ->
              %{
                partition_groups: [[first], replicas -- [first]],
                heal_after_rounds: heal_after
              }
            end)
          ])
      end
    end)
  end
end
