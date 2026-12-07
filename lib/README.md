# lib

Shipped CRDTCHECK code. Everything here is included in the Hex package.

## Modules

| Module | Role |
|---|---|
| `Crdtcheck` | Public entry point and ExUnit `check_crdt/1,2` sugar. |
| `Crdtcheck.Interface` | Duck-interface validation and read-level smoke checks. |
| `Crdtcheck.Gen` | StreamData generators for traces and schedules. |
| `Crdtcheck.Harness` | Pure local execution and rounds-protocol sync. |
| `Crdtcheck.Oracle` | Independent abstract id-set spec oracle. |
| `Crdtcheck.Properties` | Normative property checks and seeded `check_all/3`. |
| `Crdtcheck.Report` | Deterministic artifacts, JSON encoding, and replay. |
| `Crdtcheck.CI` | Headless target runner with JSON and JUnit output. |
| `Crdtcheck.Live` | Opt-in GenServer replica cluster using the same rounds protocol. |
| `Crdtcheck.Live.Distributed` | Peer-node cluster with drop, duplicate, reorder, and restart faults. |
| `Crdtcheck.Target` | Behaviour for a state-based target with its own generator and oracle. |
| `Crdtcheck.Target.Duck` | One-line adapter for a map-shaped duck CRDT. |
| `Crdtcheck.TargetRunner` | Generic seeded rounds runner for target modules. |
| `Mix.Tasks.Crdtcheck` | `mix crdtcheck` CI entry point. |
| `Crdtcheck.Models.*` | Reference fixtures, not production CRDTs. |

See [`crdtcheck/README.md`](crdtcheck/README.md) for the core seam contracts
and [`crdtcheck/models/README.md`](crdtcheck/models/README.md) for the
reference fixtures.

## Contract

A duck-interface module provides `new/0`, `add/4`, `remove/3`,
`compress_dots/1`, `join/3`, `read/1`, and `read/2`. Operations are applied as
`apply(module, fun, [key | rest] ++ [node_id, state])` and merged with
`join(state, delta, [key])`.

The default harness is pure. Sync uses repeated current-full-state exchange
rounds. It never distributes messages, starts processes, sleeps, or reads the
wall clock. `Crdtcheck.Live` is opt-in and starts one local GenServer per
replica with the same synchronous protocol. `Crdtcheck.Live.Distributed` is
opt-in and starts peer nodes. The oracle is independent code and never calls
the module under test.

## Checks

```sh
mix test
mix test --cover
mix format --check-formatted
MIX_ENV=test mix compile --warnings-as-errors
mix hex.build
```

Passing tests are evidence within the recorded seeds and budgets, not a proof
of CRDT correctness.
