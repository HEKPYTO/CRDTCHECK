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
| `ex_unit_layer_test.exs` | `use Crdtcheck` generated test. |

Tests use fixed seeds. The flagship test disables compress generation because
`delta_crdt` 0.6.5 raises when `compress_dots/1` is called on an
already-compressed state. Compress-aware random traces are covered by the kit
fixture.
