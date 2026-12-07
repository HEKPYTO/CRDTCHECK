# CRDTCHECK

[![Elixir](https://img.shields.io/badge/elixir-1.20-purple.svg)](https://elixir-lang.org)
[![License](https://img.shields.io/badge/license-Apache%202.0-blue.svg)](LICENSE)

**Status:** narrow v0.1.0 release candidate, not published to Hex.

**Production status:** not industrial-grade yet. The current evidence is
budgeted testing on two real targets: maintained `DeltaCrdt.AWLWWMap` and a
legacy `riak_dt` ORSet, plus reference fixtures. The maintained target and the
legacy target both run through `Crdtcheck.Target` in the CI gate. A distributed
peer mode exists with seeded randomized drop, duplicate, reorder, and restart
fault schedules. A two-hour soak is recorded. A second distinct maintained
target, formal external security review, and external adoption are still open.
A read-only independent security review
found no remaining direct-entry bypass. Do not use this as a CRDT certification or
heavy-load guarantee. The industrial hardening track is in progress.

CRDTCHECK is a Hex test library for Elixir CRDTs. It generates seeded
multi-replica operation traces, applies partition and heal schedules, runs a
pure rounds-based sync harness, and checks every replica against an independent
spec oracle. Failures shrink to a replayable JSON artifact. Passing is evidence
within the stated seeds and budgets, never a proof that a CRDT is correct.

## Features

- Duck-interface validation for modules with `new/0`, `add/4`, `remove/3`,
  `compress_dots/1`, `join/3`, `read/1`, and `read/2`.
- StreamData trace and schedule generators, including compress-aware traces.
- Pure harness with no processes, timers, distribution, sleeps, or wall-clock
  assertions.
- Opt-in live-process mode with one GenServer per replica and the same
  synchronous rounds protocol.
- Distributed peer mode with one peer node per replica and seeded randomized
  drop, duplicate, reorder, and restart fault schedules in the heal rounds.
- Rounds-protocol sync: repeated current-full-state exchange, matching Merkle
  anti-entropy. One-shot historical payload delivery is not used.
- Independent abstract id-set oracle for add-wins and observed-remove map
  semantics. The oracle never calls the module under test.
- Normative properties: spec, convergence, heal-equivalence, idempotence, and
  no-resurrection.
- Deterministic artifacts with sorted keys, JSON encoding, shrinking, and
  replay from the artifact alone.
- Headless CI gate: `mix crdtcheck` runs configured targets, writes JSON or
  JUnit, and fails the build on a property failure.
- `Crdtcheck.Target` and `Crdtcheck.TargetRunner`: a state-based target
  adapter API with a target-owned generator and independent oracle.
- `Crdtcheck.Target.Duck`: one-line adapter for a map-shaped maintained CRDT.
- Real target adapters: maintained `DeltaCrdt.AWLWWMap` and legacy
  `riak_dt` ORSet.
- Scale and duration scripts for throughput, memory, and soak probes.
- Reference fixtures for GCounter, PNCounter, ORSet, and LWWRegister, plus
  eight normative mutant classes and the M1, M2, M4, and M5 spike classes.

## Prerequisites

- Elixir 1.20 or newer.
- Erlang/OTP 28 or newer.
- Hex (`mix local.hex`).

## Quick start

Add CRDTCHECK as a test dependency:

```elixir
def deps do
  [
    {:crdtcheck, "~> 0.1", only: [:test, :dev]}
  ]
end
```

Run `mix deps.get`.

Define a test:

```elixir
defmodule MyCrdtTest do
  use Crdtcheck

  check_crdt MyCrdt, initial_seed: {1, 2, 3}, max_runs: 50
end
```

`check_crdt/2` runs the spec property over seeded compress-aware traces and
schedules. A failure raises with the shrunk artifact. Recompute it with
`Crdtcheck.replay/1`.

For modules whose `compress_dots/1` cannot tolerate repeated calls, disable
compress generation:

```elixir
check_crdt DeltaCrdt.AWLWWMap,
  initial_seed: {1, 2, 3},
  max_runs: 50,
  compress_aware: false,
  include_compress: false
```

The current `delta_crdt` 0.6.5 `compress_dots/1` raises when called on an
already-compressed state. The kit fixture still covers compress-aware traces.

## Bring your own target

A map-shaped duck CRDT plugs into `Crdtcheck.TargetRunner` with one line:

```elixir
defmodule MyApp.CrdtcheckTarget do
  use Crdtcheck.Target.Duck, module: MyApp.CRDT
end
```

The module must export `new/0`, `add/4`, `remove/3`, `join/3`, and `read/1`.
`compress_dots/1` is optional. The adapter uses the kit trace generator and the
independent map oracle. Add the target module to `crdtcheck.exs` with
`target: MyApp.CrdtcheckTarget` to run it in CI.

A custom CRDT shape implements `Crdtcheck.Target` directly and owns its trace
generator and oracle.

## Evidence

The ExUnit suite uses fixed seeds and recorded budgets.

| Target | Evidence |
|---|---|
| Kit AWLWWMap fixture | spec oracle agreement at three fixed seed sets with compress-aware traces |
| `DeltaCrdt.AWLWWMap` 0.6.5 | spec oracle agreement at two fixed seed sets with compress disabled |
| `DeltaCrdt` via `Crdtcheck.Target` | 50-run spec pass in the CI gate with the duck adapter |
| `riak_dt` ORSet via `Crdtcheck.Target` | 50-run spec pass in the CI gate; vendored legacy/EOL source |
| M1, M2, M4 classes | hand traces distinguish each mutant from its reference behavior |
| M5 class | generated compress-aware runs catch MutantCompress |
| Eight normative mutants | hand traces distinguish each mutant from its reference model |

- Manual 100-run spec checks on the real library pass at seeds `{1, 2, 3}`
  and `{10, 20, 30}` with compress disabled.
- `mix test`: 116 tests.
- `mix test --cover`: 96.10 percent total; test support excluded.
- `MIX_ENV=test mix crdtcheck`: pass on three CI paths: legacy module,
  maintained `DeltaCrdt` target, and legacy `riak_dt` target.
- The real library integrations use `delta_crdt` 0.6.5 and a test-only
  vendored `riak_dt` source from commit
  `c2a3e1b8e3bc6f586f181558396683137ebe8c87`.
- Results are evidence within the recorded seeds and budgets, never proof.

## Scale evidence

Local sample, 2026-12-07, darwin arm64, Elixir 1.20.5, OTP 29, three
replicas, `DeltaCrdt.AWLWWMap`:

| Probe | Result |
|---|---|
| 100,000 pure ops | 29,321 ms, 3,410 ops/s, +9.6 MB |
| 10,000 live-process ops | 378 ms, 26,392 ops/s, +10.2 MB |
| 10 s soak, 1,000-op trace | 1,208,000 ops, 120,741 ops/s, +0.4 MB |
| 2 h soak, 1,000-op trace | 1,407,770,000 ops, 195,524 ops/s, +0.3 MB |

These numbers are a local probe, not an industrial certification. The 100k
pure case exposes full-state join cost. Randomized distributed fault coverage
is recorded separately from the soak.

## Development

```sh
mix deps.get
mix format --check-formatted
MIX_ENV=test mix compile --warnings-as-errors
mix test
mix test --cover
MIX_ENV=test mix crdtcheck --config crdtcheck.exs --format junit --output crdtcheck-junit.xml
MIX_ENV=test mix run bench/scale.exs --target DeltaCrdt.AWLWWMap --ops 50000 --replicas 3
MIX_ENV=test mix run bench/soak.exs --target DeltaCrdt.AWLWWMap --ops 1000 --seconds 10
mix hex.audit
mix hex.build
mix docs
```

The pure harness and kit runs are seeded. The real-library fixture runs
sequentially because `AWLWWMap.add` timestamps come from the runtime clock.
The pure mode uses no sleeps, processes, timers, distribution, or wall-clock
assertions. The live mode starts local GenServer replicas only; it does not
start distributed nodes or open sockets.

## Security

The pure harness is test code. It opens no sockets, starts no worker processes,
and stores no secrets. The opt-in live mode starts local GenServer replicas and
does not open sockets or distributed nodes. Distributed mode uses a per-VM
random cookie, preserves an existing VM cookie, and stops peers and
distribution it started. The package declares StreamData as a dependency with
`runtime: false`; `delta_crdt` and `riak_dt` stay test-only. Report
vulnerabilities through GitHub security advisories on the repository.
Dependabot keeps dependencies current. The release checklist runs
`mix hex.audit` after Hex authentication.

Property engine: StreamData. PropCheck is not a dependency because StreamData
already provides shrinking and seed replay for this harness; a counterexample
file backend is not needed. Revisit if artifact storage must move to PropCheck.

Dependency audit on 2026-12-07: `mix hex.audit` reports no retired or security
advisory packages. Runtime dependencies: StreamData only, `runtime: false`.
Test dependencies: `delta_crdt` (Hex) and a test-only vendored `riak_dt`
source under `test/support/riak_dt` (Apache-2.0, rebar plugin removed). Dev
dependency: `ex_doc` only. `mix hex.audit` does not audit path dependencies.

## Maintenance

CI runs formatting, compile warnings as errors, tests, coverage, the
`mix crdtcheck` gate, `mix hex.audit`, package build, docs, and the markdown
policy on every push and pull request. Dependabot checks Mix dependencies weekly
and GitHub Actions monthly. Release notes are prepared locally for each tag.
The release checklist runs `mix hex.audit` after Hex authentication. No tests
run in pre-commit.

## Support

Elixir 1.20 or newer and Erlang/OTP 28 or newer. The 0.1.x series is the
initial public line.

## Documentation

- [`lib/README.md`](https://github.com/HEKPYTO/CRDTCHECK/blob/main/lib/README.md): shipped modules and contracts.
- [`lib/crdtcheck/README.md`](https://github.com/HEKPYTO/CRDTCHECK/blob/main/lib/crdtcheck/README.md): core seams.
- [`lib/crdtcheck/models/README.md`](https://github.com/HEKPYTO/CRDTCHECK/blob/main/lib/crdtcheck/models/README.md): reference fixtures.
- [`test/README.md`](https://github.com/HEKPYTO/CRDTCHECK/blob/main/test/README.md): test layout and commands.
- [`test/crdtcheck/README.md`](https://github.com/HEKPYTO/CRDTCHECK/blob/main/test/crdtcheck/README.md): test file index.
- [`test/support/README.md`](https://github.com/HEKPYTO/CRDTCHECK/blob/main/test/support/README.md): fixtures and mutants.
- [`bench/README.md`](https://github.com/HEKPYTO/CRDTCHECK/blob/main/bench/README.md): scale and duration probes.
- HexDocs: generated from these modules and README files and published with
  the Hex package.

## Changelog

0.1.0 (unreleased): interface validation, generators, rounds harness, spec
oracle, properties and reporter, reference models, normative mutants, and
ExUnit sugar.

## License

Apache License 2.0. See [LICENSE](LICENSE).
