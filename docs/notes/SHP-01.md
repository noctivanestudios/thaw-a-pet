# SHP-01 notes (phase 1: code and unit tests, no Studio)

> **Spec rev 128 (2026-12-06, owner: "we will not sell pets").** The Starter Pack and Thaw Charge described below are removed; their receipts resolve with nothing granted (`Products.retired`, `Systems/Receipts`). See `design/DECISIONS.md` "spec revision 128". The text below is the history.

Branch `shp-01` (from `main` at 0e0c8de). Feature status in `design/features.json` is unchanged (the
lead runs `game-plan.mjs`). No pass or developer product was created, priced or changed on Roblox.

## What exists

- `src/shared/Products.luau`: the 14 offers of GAME_SPEC §10 (key, kind, price, effect text, R16
  `rateBoost`, grant kind, minutes, one-time). **Every id is a placeholder (0)**; `isPlaceholder`,
  `placeholders()`, `offerForProduct` / `offerForPass` (placeholders never resolve).
- `src/shared/Logic/PurchaseLogic.luau` (pure): receipt shape check, ledger (`record`, `unrecord`,
  `prune`, `pendingIds`), boost and festival extension with caps, coin pack amount, best zone base,
  `promptRefusal` (UiText reason keys), `retry` (pcall + retry).
- `src/server/Systems/Receipts.luau`: the receipt router with an injected environment (tests pass
  fakes) and `recover` for pending grants at load.
- `src/server/Systems/Purchases.luau`: sets `MarketplaceService.ProcessReceipt` (only place), the grant
  handlers, the server prompt path (`ShopAction("buy", key)`), the Sync fields `charges` and
  `coinPacks`, Studio QA commands.
- `src/server/Systems/Perks.luau`: pass checks and the policy lookup now retry (1 s, 2 s, 4 s) and
  `checkPassAsync` never asks about a placeholder id; the festival cap uses PurchaseLogic.
- `src/server/Data/PlayerData.luau`: `saveConfirmed(player, timeout, confirm)` and
  `failNextSaveForQA(userId)`. `Template`: `pendingGrants = {}`, `charges = 0`. `Migrate.sanitize`
  drops malformed ledger entries.
- `UiText.reason`: `restricted` ("Not available for your account", R16), `owned`, `unavailable`,
  `collection full`, `boost full`, `starter waiting`, `grant waiting`, `in progress`. `Net`:
  `ShopAction` comment.
- Tests: `tests/Purchases.spec.luau` (23 unit tests), `tests/PurchasesEngine.spec.luau` (6 engine
  tests, skip without Play), `tests/Products.spec.luau` (AC2 release check + 1 unit test).

## The receipt path

```
ProcessReceipt(info) -> Receipts.process(info, Purchases.env)
  invalid shape / unknown or placeholder ProductId / buyer not here / no profile -> NotProcessedYet
  per-player lock (one receipt of a player at a time; recover takes the same lock)
  purchases[PurchaseId] exists                -> PurchaseGranted ("duplicate"), nothing granted
  handler.check refuses (optional; no shipped handler has one) -> NotProcessedYet, nothing recorded
  record purchases[id] = now + pendingGrants[id] = { k, at, n? }      (n = coin pack amount)
  PlayerData.saveConfirmed: wait for a finished write whose stored data holds purchases[id]
    failed / timed out (45 s) / session ended -> unrecord both in memory, NotProcessedYet
  apply pending grant (all-or-nothing profile change, no yield) -> remove pending -> runtime effects
    -> PurchaseGranted ("granted"); cannot apply yet -> PurchaseGranted ("pending"), player told
PlayerData.onLoaded -> Receipts.recover: applies pending grants (crash between save and grant)
every 15 s -> Purchases.retryPending: applies grants that could not apply yet (no log spam)
```

Goods are applied only after the save, so no rollback of Coins, pets or analytics is ever needed.
Because the receipt and its pending grant are stored together, every crash point is consistent:
before the save nothing is stored (the receipt is redelivered and granted); after the save the next
load applies the pending grant and the redelivery is acknowledged as a duplicate.

NotProcessedYet means "not granted", not "not in the store": a write that lands after the router
gave up (late write, ProfileStore force-load path) can store the receipt with its pending grant. That
is still one grant: the next load applies the pending grant and the redelivery is a duplicate (unit
test "a write that lands after the save gave up ..."). If the session continues instead, the next
save drops the entry again and the redelivery grants once.

## Decisions (not in the spec)

1. **Two-phase grant with a pending entry.** The lead's rule "save failure grants nothing durable"
   plus "PurchaseGranted only after save" are met by saving the receipt with a pending grant first
   and applying goods after the confirmed save. The ProfileStore example applies goods before the
   save; that would let a player spend coin-pack Coins during the save wait and keep them after a
   rollback.
2. **Save confirmation by content.** `OnAfterSave` hands over the data that was written, so
   `saveConfirmed` waits for a write that contains the PurchaseId. `forceSave` (used by nothing yet,
   planned for Trade) would also be confirmed by an auto-save that started before the change; Trade
   should use `saveConfirmed` with its own check.
3. **Ledger bounds.** `purchases` keeps receipts for 90 days (§4 Shop) and at most 300 (AC1 needs a
   receipt to survive 150 newer ones); the oldest go first and a receipt with a pending grant is never
   dropped. Roblox redelivers only unresolved receipts, so an entry is needed only until Roblox has
   recorded the PurchaseGranted.
4. **Restricted users (R16).** Rate-boost offers (Wide Beam, Double Heat, Twin Beam, Heat Rush, Thaw
   Charge, Starter Pack) are refused at the prompt while `ArePaidRandomItemsRestricted` is true or
   unknown. A receipt that still arrives (bought on a Roblox surface outside the game, or the policy
   changed mid-session) **is granted**: Roblox does not refund unresolved receipts ("Unresolved
   developer product purchases are not removed or refunded after the escrow period expires",
   MarketplaceService reference, 2026-12-03), and taking Robux without delivering is worse than the
   conservative R16 reading (policy research: rate boosts are a grey zone, UNVERIFIED). Owned passes
   bought outside the game also apply. **Owner to confirm**; the owner list below keeps rate-boost
   products off store surfaces outside the game to make this case rare.
5. **One purchase of a product at a time.** A product prompt holds its offer while it is open (up
   to 300 s) and, once `PromptProductPurchaseFinished` reports it bought, until its receipt is
   granted (up to 90 s); another prompt of that offer is refused as `in progress`. The event gates
   prompts only and never grants (MarketplaceService reference). This stops paying twice for the
   one-time Starter Pack and checks boost caps against the settled end time. A one-time purchase
   whose grant is still pending also counts as bought. A second Starter Pack receipt that still
   arrives (bought outside the game) grants again, warned in the log, for the same reason as 4.
6. **Starter Pack with a full collection:** the prompt refuses (`collection full`). A receipt that
   arrives anyway is saved and acknowledged; its grant stays pending and the player is told ("Make
   room in your collection to get your Starter Pack."). `retryPending` applies it within 15 s of a
   free slot, or the next load does. The handler checks the pet count around `Pets.grant`, so an
   error after the pet was written cannot grant it twice (the apply contract is all or nothing).
7. **Thaw Charge** grants a stored token (`profile.charges`). Using it on the aimed block needs Ice's
   trace checks (heat R18, range, reservation, owner), which are local to `Systems/Ice` (not touched
   here). Until that path exists the prompt is refused as `unavailable` (`Purchases.CHARGE_READY`).
8. **Coin packs:** the amount the shop shows is fixed by `Purchases.quote` when the prompt opens,
   saved with the receipt (`n`) and granted exactly if the receipt arrives within 10 minutes; later
   receipts use the amount at grant time. The quote is used up only when the grant is applied, so a
   redelivery after a failed save pays the same amount. Sync sends `coinPacks` (current amounts) for the UI. Source `CoinPack`,
   sku = offer key.
9. **Boost caps:** Heat Rush / Income Rush extend up to 4 h stored (R14), the festival up to 2 h. The
   prompt refuses a purchase that the cap would cut (`boost full`); a receipt that still arrives
   extends to the cap.
10. **Festival** runs on the server where the buyer is when the grant runs (policy §5); only the
    receipt is saved. Not gated by R16 (Coins only).
11. **Passes:** `UserOwnsGamePassAsync` at join and after `PromptGamePassPurchaseFinished` (the event
    refreshes the ownership cache), pcall + retry (1, 2, 4 s), denied while the lookup fails and
    asked again 30, 60 and 120 s later, applied at runtime only. A free
    trial (live since 2026-12-02, off by default) also reports ownership: only runtime benefits are
    given, but the VIP daily Coin reward must check real ownership before trials are enabled
    (`GetPassOwnershipAsync` is in the passes guide but not in the API reference: UNVERIFIED).
12. **`ProcessReceipt`, not `BindReceiptHandler`:** §4 names one `ProcessReceipt` router; both are
    current. A bound handler would take precedence, so none is registered anywhere.
13. **No schema version bump:** `purchases` keeps its §5 shape; `pendingGrants` and `charges` are
    additive Template fields filled by Reconcile (ARCHITECTURE "Limits"). §5 needs the two fields in a
    spec revision.
14. **Starter Pack text** said "+3 Heat levels"; §10 says Sunpatch Lynx + Heat Gun. Fixed to §10:
    `STARTER_HEATER = 2` (the Heat Gun tier, `heater = max(heater, 2)`), pet size 1.0 (the spec gives
    none), normal variant, Bound.
15. **QA test ids:** `Purchases.testProductIdForQA(key)` maps ids from 9000000001 to an offer in Studio
    only (`RunService:IsStudio()` is checked when the id is resolved and when it is created); QA
    receipts mark the profile as QA, so they are rolled back at the end of the session. The Perks QA
    setters (`setPassForQA`, `setPolicyForQA`) assert Studio as well.
16. **Save repair:** `Migrate.sanitize` resets a non-table `pendingGrants`, drops malformed ledger
    entries and gives every kept pending grant its receipt (from `at`), so a repaired save never
    applies a grant whose redelivery would then be granted again.

## Current product registration

The owner withdrew Coin Pouch, Coin Chest and Coin Vault on 2026-12-12. Keep their keys only for outstanding receipts and existing voucher balances. The current shop has nine developer products, all delivering vouchers. Use the registration list in [VOUCHERS-163](VOUCHERS-163.md) and `Products.placeholders()`. The earlier game pass plan and the charge and starter offers have been superseded. No cloud configuration changed.

## Studio steps per acceptance criterion

Setup: `rojo serve` from the repo root, Studio connected to the place, Play with one player. Run the
tests inside the live server (they share its module state):
`game:GetService("ServerStorage").QA:Invoke("runTests")` from the server command bar (or
`execute_luau` on the server datamodel). QA commands take the tester's UserId (`-1` in a local test
server, or the allowlisted account).

**SHP-01-AC1** (unit + engine): "same PurchaseId twice and once after 150 newer receipts: goods
granted once; PurchaseGranted only after save".
1. Edit or Play: `require(game.ServerStorage.Tests.TestRunner).run(game.ServerStorage.Tests)`;
   expect every `Purchases.spec` test PASS (23).
2. Play: `QA:Invoke("runTests")`; expect `PurchasesEngine.spec` 6 PASS, none skipped. The AC1 engine
   test runs 152 receipts through the real router and ProfileStore (about 10-20 s).
3. Manual: `QA:Invoke("receipt", uid, "charge", "manual-1")` -> `{decision = "PurchaseGranted",
   reason = "granted"}`; again with "manual-1" -> `reason = "duplicate"`;
   `QA:Invoke("purchases", uid).charges` went up by exactly 1 and `pending` is empty. (QA receipts
   call the router directly, so the `[Purchases] receipt ...` console line appears only for real
   ProcessReceipt deliveries, e.g. AC2 step 2.)
4. Save failure: `QA:Invoke("failNextSave", uid)` then `QA:Invoke("receipt", uid, "charge",
   "manual-2")` -> `NotProcessedYet`, `reason = "save failed"`, charges unchanged; repeat the receipt
   -> granted once.

**SHP-01-AC2** (engine, blocked on the owner list above): "every id > 0 and GetProductInfoAsync
returns the matching type and IsForSale".
1. After the ids are in `Products.luau`: set `Workspace` attribute `ReleaseCheck = true` (Edit), run
   the tests; `Products.spec > SHP-01-AC2 ...` must PASS (with placeholders it fails under
   ReleaseCheck and is skipped as "RELEASE BLOCKER" otherwise).
2. Play: `QA:Invoke("promptOffer", uid, key)` for each product -> Studio's test purchase dialog;
   buy -> console `granted`; for each pass the pass dialog, then `Perks` marks it owned.

**R16 restricted users** (feeds SHP-02-AC1): `QA:Invoke("setPolicy", uid, true, false)`, then
`QA:Invoke("promptOffer", uid, "heatRush")` -> `{ok = false, reason = "restricted"}` once ids exist
(`"unavailable"` while they are placeholders; the engine test checks `restricted` with a registered
copy). Also Player Emulator, Region = United Kingdom and Australia (policy research §7).

## Hooks for later features

- **SHP-02 (shop UI):** send `ShopAction("buy", key)`; refusals arrive as `Notify("reject",
  {remote = "ShopAction", reason})` with `UiText.reason` texts; a grant sends `Notify("purchase",
  {key})` (also when a waiting grant is applied later); a saved grant that waits sends
  `Notify("reject", {remote = "Purchase", reason = "starter waiting" | "grant waiting"})`. State has `policy.restrictedRandom`, `charges`, `coinPacks`, `boosts`, `festivalUntil`,
  `perks`, `oneTime`. Live prices: `GetProductInfoAsync` on the client.
- **Thaw Charge use:** Ice exports its trace check (e.g. `Ice.canCharge(player, block)` = canTrace
  without the range slack), then `Purchases.useCharge(player, blockId)`: check -> `charges -= 1` ->
  `Ice.crack(player, block, "charge", true)`; set `CHARGE_READY = true`.
- **VIP daily:** check real ownership before granting Coins if pass trials are ever enabled.
- **Trade:** use `PlayerData.saveConfirmed` with a content check (decision 2).

## Spec gaps and mismatches

- §5 Profile lacks `pendingGrants` and `charges` (additive, decision 13).
- §10 / R16 do not say what happens to a restricted user's receipt or an owned pass bought outside
  the game (decision 4).
- AC2 cannot pass until the owner registers the offers; the test reports it as a release blocker.
- Thaw Charge needs an Ice change to be usable (decision 7).

## Review (roblox-reviewer, read-only, 2026-12-03)

No critical or high findings. All eight findings were fixed; each fix has a unit test that fails
when the fix is removed (checked by breaking the code in a scratch copy), except 7 and 8.

| # | Sev | Finding | Resolution |
|---|---|---|---|
| 1 | Med | prompts ignored purchases in flight: Starter Pack payable twice, second boost cut by the cap | one product purchase at a time (`in progress`, decision 5); pending one-time counts as bought |
| 2 | Med | a grant that cannot apply after the save waited for the next load; client told "purchase" | starter waits for room with an in-session retry every 15 s; `onGranted(applied)` sends "waiting" instead |
| 3 | Low | `apply` not atomic (`Pets.grant` fires a remote after writing) | apply contract is all or nothing; starter handler checks the pet count around `Pets.grant` |
| 4 | Low | coin quote used up at stage time, before the save result | used up only when the grant is applied; set only when a prompt opens |
| 5 | Low | "a failed save leaves nothing durable" not guaranteed (late write, force-load) | wording fixed in code, notes and tests; late-write test proves it is still one grant |
| 6 | Low | non-table `pendingGrants` never repaired; pending grant kept without its receipt | `Migrate.sanitize` resets it and restores the receipt from `at` |
| 7 | Low | a failed join-time pass check denied the pass all session | asked again 30, 60, 120 s later (no unit test: needs the platform call) |
| 8 | Low | Perks QA setters lacked the Studio assert | asserts added |
