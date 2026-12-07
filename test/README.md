# test

ExUnit suite for CRDTCHECK.

## Layout

- `test/crdtcheck_test.exs`: public entry point, artifact encoding, replay,
  and ExUnit sugar.
- `test/crdtcheck/`: seam tests, CI, live, distributed, target, and
  integration tests.
- `test/support/`: target adapters, fixtures, and mutants used only by tests.

See [`crdtcheck/README.md`](crdtcheck/README.md) for the test file index and
[`support/README.md`](support/README.md) for fixtures.

## Commands

```sh
epmd -daemon
mix test
mix test --cover
MIX_ENV=test mix crdtcheck --config crdtcheck.exs --format junit
mix format --check-formatted
MIX_ENV=test mix compile --warnings-as-errors
```

The pure harness and kit tests are seeded. The real-library fixture runs
sequentially because its timestamps come from the runtime clock. Live and
distributed tests start local processes, and distributed tests require EPMD;
run `epmd -daemon` when it is not running. Test-support modules are excluded
from the coverage threshold.

## Gates

Pre-commit runs formatting and compile-warning checks. CI runs formatting,
compilation with warnings as errors, the test suite, coverage, `mix crdtcheck`,
the markdown policy check, docs, and `mix hex.build`. No tests run in
pre-commit.
