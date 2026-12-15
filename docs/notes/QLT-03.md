# QLT-03 notes: Spark in trades and paid grants (code and offline tests; Studio pending)

> **Spec rev 128 (2026-12-06, owner: "we will not sell pets").** The Starter Pack and Thaw Charge described below are removed; their receipts resolve with nothing granted (`Products.retired`, `Systems/Receipts`). See `design/DECISIONS.md` "spec revision 128". The text below is the history.

GAME_SPEC §3 Spark (R26), rev 45 (grade on every trade card), §11 policy, MONETIZATION_POLICY R1, R3,
R4, R6. No spec revision.

## What holds

- Trades: the grade travels unchanged in the trade window cards (`TradeLogic.card`), the ledger (full
  records), the received record (`TradeLogic.received`; only `nk` is dropped) and the history entry
  (`TradeLogic.historyPet`: sp, va, stars, sk). Recovery applies the ledger's records, so a recovered
  trade keeps the grade too. The receiver's album best grade is raised (`SparkLogic.noteBest`).
- Paid prizes: bound pets (`bd`, Starter Pack and Thaw Charge) never enter an offer ("trade bound").
- Starter Pack: `Pets.grant` without a rolled grade → `SparkLogic.sanitize(nil)` = 5 (C+); the Shop
  card shows "Spark C+" (SHP-02 `ShopLogic.card`, checked against the granted grade in Qlt03.spec).
- Thaw Charge: the receipt stores a token (`charges + 1`, idempotent by PurchaseId). The use step is
  built (round 2026-12-05, Overdrive agent; `Purchases.CHARGE_READY = true`): in Thaw focus the Charge
  button sends `ShopAction("chargeLook", blockId)`; the server checks the token and `Ice.canCharge`
  (live block; `Ice.chargeAllowed`, the one co-thaw rule since integration pass 2: not Core Ice, no
  helpers on it, not reserved by anyone else; then not another player's personal block, no runner out,
  no trade, the player's Heat, an unlocked zone, reach without slack, sight) and shows that
  player the block's grade (`Notify "chargeLook"`); within 60 s `ShopAction("charge", blockId)` re-checks
  all of it, spends the token and cracks the block through `Ice.crack(player, block, "charge", true)`:
  the pet keeps the block's grade (A = sk 7), is Bound (`bd`, R15, also a re-frozen block's prize) and
  `paid` (no Field Note, R28); the chase still happens. A refused or failed crack gives the token back.
  Pure gating: `Logic/ChargeLogic` (`tests/Charge.spec`); the sk 7 engine case is in `Qlt03Engine`.
- AC3 review: DECISIONS "2026-12-04 — TRD-01, TRD-02, QLT-03 build calls", item QLT-03-AC3.

## Offline evidence

- `tests/Qlt03.spec` 4 pass (starter grade C+; bound pets never offered at any grade; every product
  grant kind is a reviewed kind; the Starter card text equals the granted grade).
- `tests/Trade.spec` QLT-03 card/received, `tests/TradeJournal.spec` (sk kept after every crash and
  recovery, history carries sk).

## Studio checklist

In the TRD-01 slot: `QA:Invoke("runTests", nil, "TradeEngine")` (AC1 case trades an S and a D pet;
the crash-and-reload case recovers an S/D trade from pendingTrade) and
`QA:Invoke("runTests", nil, "Qlt03Engine")` (starter sk 5 and repeat; charge token and repeat; the
sk 7 use case: no use without the look, look then use gives a Bound sk 7 pet with src "charge", the
token spent once, the cracked block refuses a second look; it skips with the reason when the QA player's
spot refuses a charge: Heat, reach, sight or zone). In the window, look at every card: the Spark plate is
on all six cells both sides. Thaw Charge by hand: `QA:Invoke("receipt", nil, "charge")`, enter Thaw
focus on a block: the Charge button (crystal) shows left of Overdrive (or alone bottom-right); press it:
a card "Use Thaw Charge?" with the Spark plate and Use, clear of EXIT and the buttons on desktop and the
667x375 phone; Use cracks the block and the chase starts; the pet shows Bound in Pets.

## Evidence lines

- `--evidence "QLT-03-AC1=TradeEngine.spec [Studio]: S and D keep sk 8/2 on the new owner after a normal commit and after pendingTrade recovery on load; ledger and history carry sk; window shows the plate on every card [screen]"`
- `--evidence "QLT-03-AC2=Qlt03.spec + Charge.spec (offline) + Qlt03Engine.spec [Studio]: starter pet sk 5, card text Spark C+, repeated receipt grants nothing; charge token idempotent; a charge on a grade A block gives a Bound sk 7 pet, no use without the shown grade, token spent once"`
- `--evidence "QLT-03-AC3=review in DECISIONS 2026-12-04 (TRD-01, TRD-02, QLT-03 build calls): no product, pass or Coins sink rerolls, raises or changes a grade's odds; R16 unchanged; Qlt03.spec locks the grant kinds"`
