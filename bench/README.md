# bench

Deterministic scale and duration probes. These are measurements, not
certification and not part of the test suite.

`DeltaCrdt.AWLWWMap` is a test-only dependency, so run in the test env:

```sh
MIX_ENV=test mix run bench/scale.exs --target DeltaCrdt.AWLWWMap --ops 50000 --replicas 3 --mode pure
MIX_ENV=test mix run bench/soak.exs --target DeltaCrdt.AWLWWMap --ops 1000 --replicas 3 --seconds 10
```

`--mode live` runs the same scale trace through `Crdtcheck.Live` GenServer
replicas. `scale.exs` emits one JSON record with duration, throughput, memory
delta, and reads. `soak.exs` repeats a fixed trace until the duration elapses
and records the seed, exact command, commit, start time, and host OS, kernel,
architecture, Elixir, and OTP versions. Hostnames are deliberately omitted.

Results depend on hardware and VM settings. Record the host and the exact
command with any published number.

Compile first, then use `mix run --no-compile` when capturing JSON. The soak
script silences logger warnings so stdout is one JSON record.

## Recorded sample

2026-12-07, darwin arm64, Elixir 1.20.5, OTP 29, `DeltaCrdt.AWLWWMap`,
three replicas:

| Probe | Command | Result |
|---|---|---|
| scale pure | `--ops 100000 --mode pure` | 29,321 ms, 3,410 ops/s, +9.6 MB |
| scale live | `--ops 10000 --mode live` | 378 ms, 26,392 ops/s, +10.2 MB |
| soak | `--ops 1000 --seconds 10` | 1,208,000 ops, 120,741 ops/s, +0.4 MB |
| soak 2 h | `--ops 1000 --seconds 7200` | 1,407,770,000 ops, 195,524 ops/s, +0.3 MB |

The 100k pure case exposes full-state join cost. This is not an industrial
certification and does not cover distributed nodes.
