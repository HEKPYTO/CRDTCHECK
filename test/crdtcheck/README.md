# test/crdtcheck

Seam and integration tests.

| File | Coverage |
|---|---|
| `interface_test.exs` | Required callbacks, typed errors, smoke checks. |
| `gen_test.exs` | Trace shape, compress-aware traces, schedules. |
| `harness_test.exs` | Add-wins, partition heal, remove, determinism. |
| `oracle_test.exs` | Oracle agreement and M1, M4, M5 divergences. |
| `properties_test.exs` | Each property, validation, seeded runs. |
| `report_test.exs` | Artifacts, JSON, replay, skipped properties. |
| `models_test.exs` | Reference model semantics. |
| `mutants_test.exs` | Eight normative mutants and spike mutants. |
| `flagship_test.exs` | Real `DeltaCrdt.AWLWWMap` integration. |
| `ci_test.exs` | Headless target runner, JSON, JUnit, pass and fail paths. |
| `live_test.exs` | GenServer replicas, rounds, mutant detection, real target. |
| `distributed_test.exs` | Peer nodes, partitions, drop, duplicate, reorder, restart. |
| `target_test.exs` | Target behaviour, generic rounds runner, pass and fail. |
| `riak_or_set_target_test.exs` | Legacy `riak_dt` ORSet target against the independent oracle. |
| `task_test.exs` | `mix crdtcheck` pass, fail, config, and option paths. |
| `ex_unit_layer_test.exs` | `use Crdtcheck` generated test. |

Tests use fixed seeds. The flagship test disables compress generation because
`delta_crdt` 0.6.5 raises when `compress_dots/1` is called on an
already-compressed state. Compress-aware random traces are covered by the kit
fixture.
