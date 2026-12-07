# lib/crdtcheck/models

Reference fixtures. They are not production CRDTs and are not intended for
use outside the kit.

| Model | Semantics at quiescence |
|---|---|
| `Crdtcheck.Models.GCounter` | Total of per-node increment counts. |
| `Crdtcheck.Models.PNCounter` | Algebraic sum of increments and decrements, negatives kept. |
| `Crdtcheck.Models.ORSet` | Observed-remove set with add-wins concurrent adds. |
| `Crdtcheck.Models.LWWRegister` | Value with the maximum `{timestamp, node_id}`. |

Each model exposes `new/0`, `join/3`, `read/1`, `read/2`, `compress_dots/1`,
and `node_ids_in_use/1`. They are reference semantics for unit tests and
mutant bases, not full duck-interface modules for generated map traces.

Mutant versions live in `test/support` so they are not shipped in the Hex
package.
