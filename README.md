# CRDTCHECK — multi-replica conformance tester for Elixir CRDTs

A Hex test library that generates multi-replica operation traces over faulty
networks (reorder, duplicate, drop, partition) and checks CRDTs against an
independent spec oracle: convergence plus expected-state equality, with
shrinking replayable counterexamples.

**Status:** Phases 1–4 complete and measured (see below); not yet published.
Duck-interface validator, trace/schedule generators (including
compress-aware traces), pure rounds harness, independent spec oracle,
normative properties, reference models, flagship validation against the
real `DeltaCrdt.AWLWWMap`, and the ExUnit layer below. Results are
evidence within the stated seeds and budgets, never proof that a CRDT is
correct.

## Quick start

Consumers add it test-scoped: `{:crdtcheck, "~> 0.1", only: [:test, :dev]}`.

```elixir
defmodule MyCrdtTest do
  use Crdtcheck

  check_crdt MyCrdt, initial_seed: {1, 2, 3}, max_runs: 50
end
```

`check_crdt/2` runs the `:spec` property (oracle reads == real reads at
quiescence) over generated traces and schedules. On failure the test raises
with the shrunk artifact (seed, trace, schedule, diff) as its message;
`Crdtcheck.replay/1` recomputes it from the artifact alone.

## Measured (fixed seeds, recorded budgets)

Seeded `:spec` runs (`max_runs: 100`, seeds `{1, 2, 3}` and `{10, 20, 30}`):
spike mutants M1 (remove keeps dots), M2 (join context truncation),
M4 (join drops intersection), and M5 (compress keeps min) are each killed
within 24 successful runs; the unmutated fixture and the real
`DeltaCrdt.AWLWWMap` (delta_crdt 0.6.5) survive 50-run budgets at the same
seeds. The normative-8 mutant suite is killed 8/8 on its recorded traces.
Shipped top-level `lib/` modules are 92–100% covered (nested exception
module 67%; test-support excluded).
Known upstream limit: delta_crdt 0.6.5 `compress_dots/1` raises on an
already-compressed state, so flagship random traces exclude compress ops
(compress-aware random coverage runs against the kit fixture).

## Development

```sh
mix deps.get
mix format --check-formatted
mix test
```

## Changelog

0.1.0 (unreleased): interface validation, generators, rounds harness,
spec oracle, properties and reporter, reference models (GCounter,
PNCounter, ORSet, LWWRegister), normative mutant suite, ExUnit sugar.

Licence: MIT (see `LICENSE`).
