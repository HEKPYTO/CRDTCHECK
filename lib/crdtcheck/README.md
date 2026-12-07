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

## Determinism

- Explicit three-integer `:initial_seed` for every kit-internal run.
- No sleeps, processes, distribution, or wall-clock values.
- Failure artifacts replay from the artifact alone.
