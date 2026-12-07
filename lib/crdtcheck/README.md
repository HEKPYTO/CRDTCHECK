# lib/crdtcheck

Core seam implementations. Each module owns one concern.

## Interface

`Crdtcheck.Interface` validates the duck contract: `new/0`, `add/4`,
`remove/3`, `compress_dots/1`, `join/3`, `read/1`, and `read/2`.
`validate/1` returns `:ok` or a typed `MissingCallbacks` error listing every
missing function and arity. `smoke/2` checks read-level join idempotence and
commutativity on generated states.

## Generators

`Crdtcheck.Gen` produces:

- Traces `%{replicas: [id], ops: [op]}` where ops are `{:add, replica, key,
  value}`, `{:remove, replica, key}`, or `{:compress, replica}`.
- Schedules `%{partition_groups: :full | [[id]], heal_after_rounds: n}`.
- Fault maps for distributed mode with seeded round-1 `drop`, `duplicate`,
  `reorder`, and optional `restart` entries.
- A compress-aware trace variant that always inserts at least one compress op.

All randomness comes from the StreamData seed. The default trace has one to
three replicas and at most twelve operations.

## Harness

`Crdtcheck.Harness` executes a trace locally, then applies partition rounds
and two full heal rounds. A sync round uses a snapshot of current states and
joins every replica in the group against every other replica's current full
state. This mirrors Merkle anti-entropy. The harness never delivers historical
payloads one shot.

## Oracle

`Crdtcheck.Oracle` is an independent abstract model. An add mints an id from
its operation index. A remove records the author's seen ids by keeping them in
the causal context while dropping the key's active entries. Join is:

```text
(A intersect B) union (A minus ctxB) union (B minus ctxA)
```

The read is the surviving element with the greatest add order. The oracle
never calls the module under test.

## Properties

`Crdtcheck.Properties` exposes five properties:

- `:spec`: real reads equal oracle reads at quiescence.
- `:convergence`: read projections agree across replicas.
- `:heal_equivalence`: partitioned rounds then heal match full rounds.
- `:idempotence`: self-join and duplicate rounds are read-stable.
- `:no_resurrection`: a stale pre-remove snapshot cannot resurrect an absent
  key.

`check_all/3` validates the interface first, then runs StreamData with an
explicit seed and budget. Failures carry the shrunk trace, schedule, and
property result.

## Reporter

`Crdtcheck.Report` builds a deterministic artifact from a run. `encode/1`
produces valid JSON with sorted keys. `replay/1` recomputes an artifact from
its module, trace, schedule, property, and seed alone.

## CI gate

`Crdtcheck.CI` runs a target list with explicit seeds, returns a report map,
and writes JSON or JUnit. `mix crdtcheck` evaluates `crdtcheck.exs`, writes
the report before failing, and exits nonzero on any target failure. The gate
is packaged in `lib/` and runs in CI with `MIX_ENV=test`.

## Live mode

`Crdtcheck.Live` starts one GenServer per replica and applies operations,
partition rounds, and two heal rounds through synchronous calls.
`Crdtcheck.Live.Distributed` starts one peer node per replica and supports
fixed drop, duplicate, reorder, and restart faults in the heal rounds. The pure
harness remains the default and the source of replayable artifacts. Peers use
Erlang distribution on localhost and are stopped after the run.

## Target modules

`Crdtcheck.Target` lets a target own its operation shape, state join, trace
generator, and independent oracle. A map-shaped duck CRDT plugs in with one
line:

```elixir
defmodule MyApp.CrdtcheckTarget do
  use Crdtcheck.Target.Duck, module: MyApp.CRDT
end
```

The duck module must export `new/0`, `add/4`, `remove/3`, `join/3`, and
`read/1`. `Crdtcheck.TargetRunner` runs the same partition and heal rounds over
those callbacks and supports spec, convergence, heal-equivalence, and
idempotence. `:no_resurrection` is target-specific and returns `:skip`.
`Crdtcheck.CI` accepts a `:target` module in addition to the legacy duck
`:module`.

## Determinism

- Explicit three-integer `:initial_seed` for every kit-internal run.
- No sleeps, distribution, or wall-clock values in the pure mode.
- Live mode uses synchronous process calls and no sleeps.
- Failure artifacts replay from the artifact alone.
