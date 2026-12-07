# CRDTCHECK — multi-replica conformance tester for Elixir CRDTs

A Hex test library that generates multi-replica operation traces over faulty networks (reorder, duplicate, drop, partition) and checks CRDTs against an independent spec oracle — convergence plus expected-state equality, with shrinking replayable counterexamples.

**Status:** Design approved, Phase 0 spike PASS (narrow) recorded 2026-12-07, repo recreated same day (first incarnation lost to external deletion). Skeleton only; Phase 1 (oracle-first build) next on owner approval — see `docs/roadmap.md`.

Design, architecture, roadmap, testing gates, and publication plan live in [`docs/`](docs/README.md) (source of truth; RESEARCH workspace copy is a pointer stub).

Consumers add it test-scoped: `{:crdtcheck, "~> 0.1", only: [:test, :dev]}`.

Licence: MIT (see `LICENSE`).
