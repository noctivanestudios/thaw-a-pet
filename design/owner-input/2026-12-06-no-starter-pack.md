# Owner input 2026-12-06: remove the Starter Pack; we do not sell pets

## Verbatim

> Прибери цей пак. Не будемо продавати петів

Context: the rarity rebalance proposal (Epic+ income x3.75) would have made the Starter Pack's pet
(99 R$, Sunpatch Lynx, Amber Epic, Bound, Spark C+) earn ~463/s instead of ~124/s.

## Decision

- The Starter Pack is removed from the game: no Shop card, no chip after the first zone unlock, no offer
  anywhere, no grant path. The developer product on Roblox is not deleted by agents (an external write;
  owner may archive it in the Creator Dashboard). ProcessReceipt for its old id stays safe and idempotent
  (no pet granted for new receipts; existing test profiles keep pets they own).
- Principle: no offer sells a pet. Open question to the owner: Thaw Charge (a paid instant crack whose
  result is the aimed block's pet, Bound) — keep or remove under this principle.
- Sunpatch Lynx stays a normal catchable Amber Epic (its Catch speed talent stays).

## Follow-up (verbatim)

Coordinator asked whether Thaw Charge (paid instant crack; the result is the aimed block's pet, Bound) goes
too. Owner:

> та

Decision: Thaw Charge is removed as well (same rev 128). No offer sells a pet or a pet outcome.
