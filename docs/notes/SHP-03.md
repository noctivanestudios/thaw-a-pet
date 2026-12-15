# SHP-03 notes: server festival and VIP daily (code and offline tests; Studio pending)

Branch `worktree-agent-a554689e48d1f2241` (Shop agent). Shop UI and the shared Studio setup:
`docs/notes/SHP-02.md`. No product or price changed; the VIP and festival ids are still placeholders.

## Festival (§4 Festival, §10, policy §5)

Already in SHP-01: the festival receipt's `after` step calls `Perks.extendFestival(15 min, buyer's
DisplayName)` (extends, max 2 h, `PurchaseLogic.extendUntil`), fires `WorldFx("festival", {userId,
name})` and re-syncs everyone; `Modifiers` "festival" is coinMult x2 for every player (thaw coins via
`Rewards`, exhibit income via `Exhibit.incomeMult`). New here:

- **Banner (client, `FestivalController`):** the boost chip under the Coins pill reads "Festival by
  <name> 14:59" for every player in the server, from the synced `festivalUntil` / `festivalBy`
  against `Workspace:GetServerTimeNow()` (late joiners see it too); names over 10 characters end in
  "...". A start toast on every client: "<name> started a Festival: x2 Coins for everyone!". Heat Rush
  and Income Rush get chips the same way ("Heat Rush 9:12"). `FestivalController` is the only caller
  of `HudController.setBoostChips`.
- **End:** `Perks.extendFestival` schedules a wake-up at the end time; the last one fires
  `Perks.onChanged(nil)` so every client re-syncs (perk flag off, chip gone). Exhibit's 1 Hz tick
  already drops the income multiplier by the clock.
- **Shop card:** "Festival by Alex: 14:59 left" while one runs; "Max" at the 2 h cap.
- **QA:** `QA:Invoke("festivalEnd")` ends it now; `Perks.resetFestivalForQA` for the engine test.
- **Shutdown mid-festival:** not stored (decision below): the festival belongs to the server where it
  was granted (product text "for everyone in this server"); a server that closes ends it.

## VIP daily (§10 VIP, §11)

`src/server/Systems/VipDaily.luau`, started by `Purchases.start` (no change to `init.server`).

- Amount: `ShopLogic.vipAmount(Daily.income(player))` = max(500, 20 min of the steady income rounded
  half up to 2 significant digits). The steady income is the HUD IncomePerSec without timed boosts
  (Income Rush, festival), computed on the server (`Systems/Daily.income`).
- Claim: `ShopAction("vipDaily")` (no other argument: an extra one is refused by Guard or the handler),
  rate 1/s burst 3 shared with buy. Checks: profile loaded, not claimed this UTC day
  (`profile.vip.lastDaily`, existing Template field), VIP owned (`Perks.ownsPass`), then real
  ownership (bought, not a free trial: `GetPassOwnershipAsync(player, id).Owned`; when the engine
  lacks the method (checked once) or a call errors or answers without a boolean `Owned`, it asks
  `UserOwnsGamePassAsync`; if that fails too the claim is refused and nothing is written). At the
  2^53 Coin cap the credit is capped and the day still counts (accepted: unreachable in play). One claim at a time per player (the check yields); the day is checked again after it.
  Paid through `Wallet.add(player, n, "VipDaily", "vip")` (allowlisted source), then `lastDaily` is
  set, Sync, Notify `vipDaily {amount}`.
- Shown exactly: the Sync provider sends `state.vipDaily` (only to VIP owners) and remembers it for
  10 minutes; a claim pays max(now, the amount sent). The client shows it on the VIP card with a green
  Claim button and a dot on the Shop rail button while claimable.
- QA: `QA:Invoke("vipClaim", uid)`, `QA:Invoke("vipReset", uid)` (marks the profile QA).

## Evidence (offline)

- `Shop.spec`: "SHP-03 VIP card", "SHP-03 VIP amount" (300 random incomes shown exactly), "SHP-03
  banner" (the chip names the buyer; 30:00 after a second purchase), all PASS under Lune.
- `ShopEngine.spec` (Play only): "SHP-03-AC1 festival receipt", "SHP-03 VIP daily" x2.

Ready-to-paste plan evidence (after the Studio steps pass):

```
--evidence "SHP-03-AC1=ShopEngine 'SHP-03-AC1 festival receipt' PASS in Play (<n> players: festival on for all, coinMult x2, income x2, festivalUntil = grant + 900 s, festivalBy = buyer; second receipt -> + 1800 s); Studio <date> two clients: both show 'Festival by Player1 15:00' and the start toast, second receipt -> 30:00 on both, Player2's catch Coins and IncomePerSec doubled; Shop.spec 'SHP-03 banner' PASS"
```

## Studio steps (two clients for the festival)

1. Test > Clients and Servers, 2 players. Server: `QA:Invoke("runTests")` -> ShopEngine.spec 4 PASS.
2. Server: `QA:Invoke("receipt", <Player1 uid>, "festival")`. Both clients: toast "Player1 started a
   Festival: x2 Coins for everyone!", chip "Festival by Player1 15:00" counting down; Player2's
   `IncomeMult` / `IncomePerSec` attributes doubled; a catch by Player2 pays twice the Coins of one
   before (same species and stars).
3. Second `receipt ... "festival"` (new purchaseId): both chips near 30:00; Shop festival card "Festival
   by Player1: 29:5x left". A third client joining now sees the chip at once.
4. `QA:Invoke("festivalEnd")`: chips vanish on both clients within about 1 s; IncomeMult back.
5. VIP: `QA:Invoke("setPass", -1, "vip", true)` -> Shop dot on; VIP card "Daily reward: X Coins",
   green Claim -> toast "VIP reward: +X Coins", Coins up by exactly X, card "Claimed / Next reward in
   ...", dot off. `QA:Invoke("vipClaim", -1)` -> `{ok = false, reason = "vip claimed"}`;
   `QA:Invoke("vipReset", -1)` -> claimable again.
