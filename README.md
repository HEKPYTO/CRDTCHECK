# CRDTCHECK — multi-replica conformance tester for Elixir CRDTs

A Hex test library that generates multi-replica operation traces over faulty networks (reorder, duplicate, drop, partition) and checks CRDTs against an independent spec oracle — convergence plus expected-state equality, with shrinking replayable counterexamples.

**Status:** Phase 0 spike PASS (narrow) recorded 2026-12-07. Phase 1 provides the duck-interface validator, trace/schedule generators, pure rounds harness, and independent spec oracle, with fixture and mutant tests.

Consumers add it test-scoped: `{:crdtcheck, "~> 0.1", only: [:test, :dev]}`.

Licence: MIT (see `LICENSE`).
