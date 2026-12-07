# test/support

Test-only fixtures. This directory is outside the Hex package.

## Fixtures

- `AwlwwFixture`: minimal unmutated add-wins observed-remove map implementing
  the full duck interface.
- `NoCompressFixture`: AWLWWMap fixture whose `compress_dots/1` raises, used
  to assert that compress options are forwarded.
- `MissingStub`: only `new/0`, used to assert the exact missing-callback list.
- `SmokeEmptyJoin` and `SmokeLeftJoin`: invalid joins for smoke checks.

## Target adapters

- `Targets`: kit map target and maintained `DeltaCrdt` duck target.
- `RiakOrSetTarget`: legacy `riak_dt` ORSet target with an independent
  `Crdtcheck.Models.ORSet` oracle.

Target adapters are test-only and are not shipped.

The legacy `riak_dt` source is vendored under `riak_dt/` from commit
`c2a3e1b8e3bc6f586f181558396683137ebe8c87` under Apache-2.0. Its rebar plugin
entry is removed; it is test-only and excluded from the Hex package.

## Mutants

- `MutantRemove`: remove leaves dots intact (M1).
- `MutantJoin`: join drops the intersection (M4).
- `MutantCompress`: compress keeps the minimum timestamp (M5).
- `MutantJoinTruncation`: join truncates context (M2).
- `MutantGCounterSumJoin`: GCounter join sums instead of taking the maximum.
- `MutantGCounterMaxTotalJoin`: GCounter keeps the vector with the larger
  total.
- `MutantORSetPartialRemove`: remove drops one dot.
- `MutantORSetTagReuse`: add reuses tag sequence 1.
- `MutantLWWInverted`: LWW tie-break chooses the minimum.
- `MutantPNClamp`: PN-Counter clamps at zero.

Mutants are test fixtures only. They are not shipped.
