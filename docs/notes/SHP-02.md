# SHP-02 notes: shop screens and contextual offers (code and offline tests; Studio pending)

> **Spec rev 128 (2026-12-06, owner: "we will not sell pets").** The Starter Pack and Thaw Charge described below are removed; their receipts resolve with nothing granted (`Products.retired`, `Systems/Receipts`). See `design/DECISIONS.md` "spec revision 128". The text below is the history.

Branch `worktree-agent-a554689e48d1f2241` (Shop agent, parallel build 2026-12-04). Plan status unchanged
(the coordinator runs `game-plan.mjs`). No pass or product was created, priced or changed on Roblox:
every id in `src/shared/Products.luau` is still the placeholder 0, and no price is typed in the UI.
SHP-03 (festival, VIP daily) is in `docs/notes/SHP-03.md`; one Studio checklist for both is below.

## What exists

- `src/shared/Logic/ShopLogic.luau` (pure): shop order (`SECTIONS`: Starter Pack, Passes, Boosts,
  Coins), one `card(offer, ctx)` per offer (title = offer name, line = the exact `effect` text, a
  state line, one button or none), `rows`, the lock pedestal offers (`LOCK_OFFER`), the chip rules
  (`OFFER`, `offerNow`, `firstUnlock`), the chip rect (`chipRect`), boost chips (`boostChips`), VIP
  amount (`vipAmount`).
- `src/client/Controllers/ShopController.luau`: the Shop panel (rail button "Shop",
  `HudController.registerPanel`), live prices, buy and claim buttons, the
  Starter Pack chip, festival kiosk prompts, a Studio-only `PlayerGui.ShopQA` BindableFunction.
- `src/client/Controllers/FestivalController.luau`: boost chips and the festival banner (SHP-03).
- `UiText.shop` (new block) and two reasons (`vip claimed`, `not vip`).
- `Purchases`: ShopAction takes `"vipDaily"` too; Sync gets `chargeReady`; coin packs read the steady
  income and are rounded so the shown number is exact (see Decisions).
- Tests: `tests/Shop.spec.luau` (12 offline tests), `tests/ShopEngine.spec.luau` (4 Play tests).

## Card states (what the player sees, in check order)

| State | Button | Line under the effect |
|---|---|---|
| rate boost and restricted (R16, also while the policy is unknown) | none | "Not available for your account" |
| pass owned | "Owned" (grey) | - |
| VIP owned | "Claim" (green) / "Claimed" | "Daily reward: 12K Coins" / "Next reward in 5h 03m" |
| no Roblox id yet, not for sale, Thaw Charge without its use path | "Soon" (grey) | per kind |
| Starter Pack bought | card hidden | - |
| waiting for the server | "..." | - |
| Heat Rush / Income Rush / festival at its cap | "Max" | "Active: 3h 50m left" / "Festival by Alex: 14:59 left" |
| buyable | "R$ 79" (live price) or "Buy" until it arrives (blue) | coin packs "Gives 41K Coins", Starter "Spark C+", charge "You have 2" |

Robux buttons are blue with "R$"; Coin buttons elsewhere are green with the coin icon, so the two
currencies never look alike. A press only sends `ShopAction("buy", key)` (or `"vipDaily"`); the
server re-checks everything in `Purchases.prompt` and opens the Roblox prompt itself. A card with no
button or a disabled one sends nothing.

## Contextual offers (polite and rare)

- **Never inside another panel (owner, 2026-12-04).** On the "Faster thawing" section under Beam
  Width ("Wide Beam ... Soon", "Double Heat ... Soon") the owner asked: "що це за wide beam і double
  heat? нахрена це тут." (what are these, why the hell are they here). The Upgrades offer card was
  removed; Upgrades shows only the Coin upgrades and passes are in the Shop panel only. The surfaces
  below are the only contextual ones.
- **Locked pedestals:** on the player's own pen the "Exhibit Pass" and "VIP slot" lock cubes have a
  "Shop" prompt that opens the Shop at that pass (`ShopLogic.LOCK_OFFER`, `ExhibitController`).
- **Starter Pack chip:** after the first zone unlock (zones 1 -> 2 in this session, §9), at most once
  per session, never in the first 60 s, only after 4 calm seconds (no thaw focus, chase, reveal or
  open panel), gone after 15 s or when something busy starts, dropped if no calm moment comes in 5
  minutes, never for a player who cannot buy it (restricted, bought, no id). The chip is the button
  that opens the Shop at the Starter Pack, with a 48 px close button; it sits centred under the top
  band (`ShopLogic.chipRect`: one gap from the rail and the touch controls; toasts go under it through
  `setTopReserve`).
- **Festival kiosk:** any part or model tagged `FestivalKiosk` gets a client prompt "Shop / Festival"
  that opens the Shop at the festival card. No kiosk exists yet (world builders belong to the Assets
  agent).
- No fake timers (every timer is a synced end time against `Workspace:GetServerTimeNow()`), no
  countdown offers, no red dots for offers (the Shop dot means only "your VIP reward is ready"), no
  shop window opening by itself.

## Decisions (recorded in design/DECISIONS.md, 2026-12-04 SHP-02/SHP-03)

1. Thaw Charge stays visible as "Soon" until `Purchases.CHARGE_READY` (AC1 lists it among the six).
   2026-12-05: `CHARGE_READY` is true (the use path exists); "Soon" now only while its id is 0.
2. Coin pack income term rounded half up to 2 significant digits (`DailyLogic.nice`, as the daily
   reward) so "Gives 41K Coins" is exactly what is paid; packs read the steady income (§2 rev 55).
3. No shop offer inside the Upgrades panel or any other panel (owner, 2026-12-04; see above).
4. One chip kind (Starter Pack); everything else is passive (cards the player opens).
5. Starter Pack card shows "Spark C+" (§10 rev 39); the talent line (rev 55) waits for TAL-01.
6. Prices: `GetProductInfoAsync` per registered offer when a shop view opens, cached 5 min; no price
   before the lookup ("Buy": Roblox's prompt shows the price).

## Hooks

- Done on this branch: the "Shop" prompt on the pass / VIP lock cubes (`ExhibitController`); Upgrades
  card orders i x 10 (kept, harmless). The Upgrades offer card was removed again (owner). Shop.spec
  "SHP-02 owner 2026-12-04: no shop offer inside the Upgrades panel" asserts it.
- Assets agent: a festival kiosk prop in the lobby tagged `FestivalKiosk` (multi-part model with a
  PrimaryPart; the prompt is added by the client).
- Thaw Charge use path (build round 2026-12-05, Overdrive agent): `Purchases.CHARGE_READY = true`, so
  the charge card shows "Soon" only while its product id is the placeholder 0 (ids and prices
  unchanged; nothing on Roblox changed). `ShopAction` now takes `"chargeLook"` and `"charge"` with a
  block id (spec `string` <= `Ice.MAX_BLOCK_ID`; a `buy` key is checked against `Products.byKey` in the
  handler, still "args"). The use step, its checks and the confirm card are in `docs/notes/QLT-03.md`;
  restricted accounts cannot buy a charge (R16) but may use a token they already hold. Shop.spec's
  "Soon until its use path exists" cases still hold (they pass `chargeReady` themselves).

## Evidence (offline, this branch)

- `node tools/rbx-check.mjs`: PASS (format, lint/types 0/0, rojo build).
- `lune run tools/sim/run_specs.luau Shop.spec Purchases.spec`: passed 35, failed 0 (Shop 12,
  Purchases 23 incl. the rounding change). The harness failed on real defects while writing the spec
  (name truncation, clock, busy flag), so it can fail.
- `ShopEngine.spec` skips offline (4 skipped, "needs Play").

Ready-to-paste plan evidence (after the Studio steps pass; AC2's real-id part waits for SHP-01-AC2):

```
--evidence "SHP-02-AC1=Shop.spec 'SHP-02-AC1 restricted' PASS (6 offers: note 'Not available for your account', no button, no action; placeholder and registered ids); ShopEngine 'SHP-02-AC2 engine' restricted loop: 0 prompts; Studio <date>: setPolicy(-1,true) -> ShopQA cards show the six with button=nil, press sends nothing; Player Emulator UK + Australia same"
--evidence "SHP-02-AC2=Shop.spec 'SHP-02-AC2 unit' PASS (14 buttons, each its own offer and id); ShopEngine 'SHP-02-AC2 engine' PASS (ShopAction buy -> prompt backend got each offer's kind and id); Studio <date> with the owner's ids: each button -> the Studio test purchase dialog of that item"
```

## Studio checklist (SHP-02 and SHP-03; one agent drives Studio)

Setup: `rojo serve` on main after the merge, Play. QA commands from the server command bar:
`local QA = game.ServerStorage.QA` (uid `-1` in a local test server). Client checks through
`game.Players.LocalPlayer.PlayerGui.ShopQA:Invoke(cmd, arg)` on the client.

1. Tests: Edit `require(game.ServerStorage.Tests.TestRunner).run(game.ServerStorage.Tests)` -> Shop.spec
   12 PASS; Play `QA:Invoke("runTests")` -> ShopEngine.spec 4 PASS, none skipped; Purchases,
   PurchasesEngine, Daily still PASS.
2. Shop panel look (desktop 1920x1080, 667x375 phone, iPhone SE portrait 320 wide, iPad, Console
   1080 Large): every card readable, buttons 48+ px with 12 px gaps, button under the text on
   portrait, scrolls, gamepad D-pad reaches every enabled button. Screenshots judged by an
   opus/high visual subagent (defect, location, severity per view).
3. AC1: `QA:Invoke("setPolicy", -1, true, false)`, reopen Shop: Wide Beam, Double Heat, Twin Beam,
   Heat Rush, Thaw Charge, Starter Pack read "Not available for your account" with no button;
   `ShopQA:Invoke("cards")` shows `button = nil` for those six; `ShopQA:Invoke("press", "wideBeam")`
   -> no `ActionRejected ShopAction` line and no dialog. Then Player Emulator (Region UK, Australia).
4. AC2 with placeholders: every button reads "Soon"; ShopEngine "SHP-02-AC2 engine" PASS. With the
   owner's ids: press each button -> Studio's test purchase dialog names that item; buy Income Rush ->
   toast "Income Rush is yours!", chip "Income Rush 30:00", card "Active: 29:59 left".
5. Receipts idempotent: SHP-01 steps 3-4 (`QA:Invoke("receipt", -1, "charge", "manual-1")` twice ->
   `granted`, then `duplicate`).
6. Upgrades: open it -> only the Coin upgrade cards; no "Faster thawing" heading, no pass card and no
   `ShopOffers` frame in the Upgrades body (normal and restricted account, all Coin slots bought).
7. Starter chip: `ShopQA:Invoke("offer")` -> within about 5 s a "Starter Pack" chip under the Coins
   pill (desktop and phone), clear of the rail and the thumbstick; enter Thaw focus -> it hides and does
   not return; again `offer`, tap it -> Shop opens at the Starter Pack card; X closes it. Real trigger:
   after 60 s of play, unlock Amber Quarry (`QA:Invoke("setZone", -1, "amber", true)`).
8. Locked pedestals: own pen, walk to the "Exhibit Pass" cube -> prompt "Shop" -> Shop opens at Exhibit +3;
   the "VIP slot" cube -> VIP card; another player's pen has no such prompt.
9. Kiosk: on the server tag a lobby part `game.CollectionService:AddTag(part, "FestivalKiosk")` ->
   walk up, prompt "Shop / Festival" -> Shop opens at the festival card.
10. Festival and VIP daily: `docs/notes/SHP-03.md` steps (two clients).

## Review (roblox-reviewer, read-only, 2026-12-04)

No critical or high findings (double VIP claim across the yield, client amounts, Wallet failure, R16,
QA gating, analytics allowlist and placeholder ids checked clean). Resolutions:

| # | Sev | Finding | Resolution |
|---|---|---|---|
| 1 | Medium | VIP lookup fell back only on "not a valid member" and retried a permanent error (3 s) | Fixed: method checked once; error or no boolean `Owned` -> `UserOwnsGamePassAsync` (no retry of the new call) |
| 2 | Medium | Festival cap checked per player: two buyers near 2 h both pay, one is cut | Fixed: `festivalPending` (other players' open festival prompts) in `promptRefusal`; Purchases.spec case fails on the old code |
| 3 | Low | Streamed kiosk Model without parts never bound | Fixed: bind on the first `BasePart` descendant |
| 4 | Low | Upgrades offer card visible in the first 60 s | Moot: the card was removed (owner, 2026-12-04) |
| 5 | Low | VIP claim at the 2^53 Coin cap uses the day | Accepted, documented (unreachable) |
| 6 | Low | Income computed 4x per snapshot; all cards redrawn on every sync | Fixed: income once per snapshot; only the open view redraws |
| 7 | Low | Snapshot after leave re-adds `sent[player]` | Fixed: provider skips players no longer in `Players` |
| 8 | Low | Engine test sets the shared VIP id during runTests | Accepted: Studio-only test server, restored in all paths (PurchasesEngine does the same) |
| 9 | Low | `FindFirstChild("Root") :: Frame` without a nil check | Fixed |
