# PET-02 Evolution of duplicates — phase 1 notes

Phase 1 = code and unit tests on branch `pet-02` (rebased onto `main` 74a7d1a, which already holds
PET-01, UPG-01 and CNT-01), no Studio. Phase 2 = the Studio steps at the end.

Frozen acceptance (features.json, not edited): **PET-02-AC1** given 3 identical ★1 pets, one locked,
when evolve is requested, then it is rejected; after unlocking, evolve gives 1 ★2 pet with a new id
and the largest size of the three, and removes the 3 (verify: unit, engine).

## What was built

- `src/shared/Logic/PetLogic.luau` (pure): `EVOLVE_INPUTS` (EconomyData `evolution.inputs` = 3),
  `MAX_STAR` (Economy, 5), `evolveKey`, `evolveBlock`, `parseEvolve`, `planEvolve` (the server's
  plan) and `evolvePicks` (the set the panel proposes).
- `src/server/Systems/Pets.luau`: `Pets.evolve(player, uids)`; `handleAction("evolve", { uid x3 })`
  with its own rate bucket; a local `newRecord` is the one place a pet record is made and
  `announce` the one place it is synced (`grant` and `evolve` both use them). `Pets.fuse` is removed
  (see "Fuse retired").
- `src/server/Systems/QA.luau`: `grantPet(userId, sp, sz?, variant?, stars?)`; `pet` help lists
  `evolve`.
- `src/client/Controllers/CollectionController.luau`: stars badge, the Evolve button on the chosen
  card, the evolve confirm step, focus on the result.
- `src/shared/Config/UiText.luau`: `collection.evolve*` lines and reasons `bound`, `no match`,
  `max stars`. `src/shared/Net.luau`: the PetAction comment.
- `tests/Pets02.spec.luau`: 6 unit tests + 1 engine test (skips outside Play).

## Fuse retired

`Pets.fuse` (pre-CORE) merged three identical pets into one of size + 1 (max 3), which contradicts
R9 and §5 (stars ★1→★5, size kept). Every caller was checked: the only path was the `"fuse"` branch
of `Pets.handleAction`; no client sent it (the Collection panel of PET-01 had no evolve control), no
test used it, QA did not list it, `Net.luau` named it in a comment. It is replaced by `"evolve"`;
a `"fuse"` request is now refused as `args`. `profile.stats.fused` (§5 field name) stays and counts
evolutions; new records use `src = "evolve"` (§5) instead of `"fuse"`.

## Decisions (inside the spec, not asked)

1. **The client names the exact three pets.** `PetAction("evolve", { uid, uid, uid })` instead of
   §4's `PetEvolve(uid)` with a server-side pick: the player confirms exactly what is consumed and the
   server never chooses which of the player's pets disappear. The panel proposes the set with the
   shared pure `PetLogic.evolvePicks`: the chosen pet plus the two smallest usable matches (oldest
   first on equal size), so the result keeps the chosen pet's size or a larger one and the bigger
   duplicates stay for the next evolution. The server re-checks the whole set.
2. **All or nothing.** `planEvolve` rejects the request with nothing changed and no save when it is
   not a plain array of exactly 3 distinct uid strings (`args` / `duplicate`), names a pet the player
   does not own (`not owned`), a locked (`locked`, R10), bound (`bound`, R15) or trade-offered
   (`in trade`) pet, pets that differ in species, variant or star (`no match`), or ★5 pets
   (`max stars`).
3. **Result.** Same species and variant, star + 1, the largest size of the three, a new GUID (checked
   unique in the collection), `lk = false`, `bd = false`, `src = "evolve"`, `at = os.time()`. A stamp
   (`st`) is kept when any input carries one (R9 is silent; like keeping the largest size). With
   different stamps the lowest stamp id wins, so the request order the client sends never decides the
   result. **Owner decision pending** if stamps get distinct effects later.
4. **Exhibited and following pets may evolve** (R9 excludes only locked, trade and bound). The result
   takes the lowest exhibit slot an input held and becomes the follower if an input was; the other
   freed slots are refilled by `Exhibit.autoFill` as after a catch, so an evolution never empties a
   pedestal. (Release, R7, keeps exhibited and following pets; evolution has no loss, so it does
   not need that protection.)
5. **One step, one save.** The result record is built first; then removal, insert, slot and follower
   inheritance, album, `stats.fused`, refill and republish run without yielding or anything that can
   throw (`discover` repairs an album entry saved without its variant set); then one
   `PlayerData.save`, one `removeMany` + one `add` PetsSync op (the `add` and the granted hooks come
   after the slot and follower moved), one StateSync, Notify `petEvolve { id, stars }`. Rate limit: bucket `PetEvolve`
   0.5/s, burst 3 (`Pets.EVOLVE_RATE/BURST`) on top of the PetAction bucket (6/s, burst 10); with
   release, at most about one profile write per second per player (default server write budget
   60 + 40 x players per minute, Creator Docs "Data store error codes and limits").
6. **Income** is derived: `EconomyLogic.petIncome` already multiplies by 2.5^(stars - 1);
   `Exhibit.refresh` republishes `IncomePerSec`, the pedestal descriptors and the follower.
7. **Free**: no `Wallet` call. **Analytics**: `EvolveDone` (§12) once per evolution, value = the new
   star count, fields species id and variant.
8. **Pets requires Exhibit** (refill and republish). Exhibit must never require Pets (cycle);
   Rewards already requires both.
9. **UI.** The action column cannot take a fourth 48 px button on the phone body (3 x 48 + 2 x 12 =
   168 of 184 px). One shared Evolve button (120 x 48) sits on the chosen card over its name lines,
   clear of the badges and the 3D icon: "Evolve 2/3", grey when not ready; a tap then says why (needs
   3 of the same pet, variant and stars / "Matching pets locked: N" / the chosen pet's own block).
   Ready, it opens the confirm step: "Evolve to N stars?", "3 <name> become one: income x2.5, the
   largest size stays.", plus a line when the result takes an exhibit slot or follows. R9 asks no
   confirmation; it is added because three pets are consumed and the button appears where the finger
   just was (the confirm buttons also ignore taps for 0.35 s after opening). After success the
   result's card is chosen, ready for the next evolution; when a gamepad confirmed, its selection
   moves to the result card (the input card it sat on is destroyed). No new rail button.
10. **Stars on cards**: a gold badge (drawn eight-point star + count) first in the badge row, for ★2
    and up, built only for cards that need it. The ★ glyph is not used in UI strings (glyph lint);
    text says "stars". CNT-02 owns the final star badge and the ★3 aura on every model view.

## Spec gaps found

- §4 `PetEvolve(uid)` vs the single `PetAction` remote with an explicit triple (decision 1).
- R9 is silent on stamps (decision 3) and on exhibited / following inputs (decision 4).
- R9 / §3 "star badge, aura from ★3" on exhibit pedestals and followers is not built here (CNT-02
  "Visible variant treatment ... star badge/aura on every model view"); pedestals and followers do
  not show stars yet.
- R23 titles count "★5 evolutions"; `stats.fused` counts all evolutions. TTL-01 can count ★5 pets
  or add a field (additive Reconcile); nothing added here.
- R10 says a locked pet cannot be "fused": read as "evolved".
- The panel does not scroll to the result's card; it sorts beside its inputs (same species).

## Verified in phase 1

- `node tools/rbx-check.mjs --fix`: PASS, rc 0 (StyLua, selene 0 warnings, luau-lsp strict 0 errors,
  Rojo build).
- Specs under Lune 0.11 on the Rojo-built place (harness in the session scratchpad, not in the repo;
  stubs only WaitForChild, GenerateGUID, RunService queries, Players:GetPlayers, Random):
  `Pets02.spec` 6 passed, 1 skipped (the engine test, needs Play). Re-run after the review fixes
  (commit 05c9dff): same counts on both branches.
- Same 16 specs on `main` and on this branch: main 69 passed / 2 failed / 7 skipped, pet-02 75 / 2 /
  8. The difference is exactly the 6 new PET-02 passes and its engine skip; the 2 failures are the
  same on main (harness limits: Lune has no `Players.PlayerRemoving` and no `game.PlaceId`).
- Mutation checks: making the result keep the smallest size and ignoring locks fails 4 of the 6 unit
  tests; keeping the first stamp in request order instead of the lowest id fails the matching-rules
  test (`expected s1, got s2`).
- Nothing ran in Studio; no screenshot exists.

## Phase 2 (Studio) steps

1. **Suite.** Rojo sync, Play (Server + 1 client). Server: `ServerStorage.QA:Invoke("runTests")`.
   Expect `PET-02-AC1 engine` to PASS (not skip) and the rest unchanged.
2. **AC1 by hand (server half).** `u` = the player's UserId, `sp = "birch_fawn"`.
   `a = QA:Invoke("grantPet", u, sp, 0.9)`, `b = QA:Invoke("grantPet", u, sp, 1.4)`,
   `c = QA:Invoke("grantPet", u, sp, 1.1)`; `QA:Invoke("pet", u, "lock", b, true)`;
   `QA:Invoke("pet", u, "evolve", { a, b, c })` -> `{ ok = false, reason = "locked" }`, the three
   still in `profile.pets`, `PlayerData.saveRequests` unchanged. `QA:Invoke("pet", u, "lock", b,
   false)`; evolve again -> `ok = true`; exactly one new record with `stars == 2`, `sz == 1.4`, an id
   that is none of a/b/c; a/b/c gone; one more save request; console `[analytics] custom EvolveDone
   value=2`.
3. **AC1 in the panel (client half).** Repeat the grants, lock one, open Pets, tap an unlocked one:
   the card shows "Evolve 2/3" (grey); tap it -> status "Matching pets locked: 1. Unlock them to
   evolve."; tap the locked card -> "Evolve 2/3", tap -> "Locked pets can't evolve. Unlock it first."
   Unlock it (Lock button), tap a card -> "Evolve 3/3" (green) -> confirm "Evolve to 2 stars?" ->
   Evolve -> status "Evolved! Now 2 stars.", one card with the gold "2" badge, chosen; count -2.
   Also check a fast double tap on the card does not confirm by itself, and Keep closes the step.
4. **Inheritance.** Put one input on a pedestal and make another the follower before evolving: the
   pedestal shows the result (base attribute `Exhibit`), `IncomePerSec` rises by x2.5 for that slot,
   `Follower` attribute stars field is 2; a third exhibited input's slot is refilled. The engine
   test covers the same through `handleAction` (two exhibited inputs: lower slot kept, the other
   refilled, no slot points at a removed pet).
5. **Chain and limits.** `grantPet(u, sp, 1, "normal", 4)` x3 -> evolve -> ★5; with a ★5 chosen no
   Evolve button shows; three ★5 through `QA:Invoke("pet", u, "evolve", {...})` -> `max stars`.
   Rate limit: four `QA:Invoke("pet", u, "evolve", ...)` calls in a row (QA goes through
   `handleAction`) -> the fourth answers `cooldown` (toast text "Wait a moment and try again.").
6. **Input check.** The Evolve button is a child button of the card button: confirm in Studio that a
   tap on it fires only the Evolve action (the card does not also toggle focus) on touch, mouse and
   gamepad (D-pad reaches it from the card).
7. **UI.** Device Simulator Galaxy A06, iPhone 17 Pro, iPad 10th gen, HD 1080 with a chosen card
   showing the Evolve button, a card with all four badges (★2, locked, following, on show) and the
   evolve confirm step: screenshots + the ui_device_check sweep (no target under 48 px, gaps
   >= 12 px, nothing outside the card, confirm body on two lines for "Starlight Axolotl King").
8. **Gamepad.** Evolve with a controller: after confirming, the selection lands on the result card,
   not on nothing.

## Review findings and resolution

Independent read-only review (roblox-reviewer agent) of commit 3184b53. No Critical or High findings.

| Severity | Finding | Resolution |
|---|---|---|
| Medium | Engine test never ran. | Open: phase 2 step 1 (Studio was out of scope for phase 1). |
| Low | The result was created after the inputs were deleted (a throw in `discover` on a malformed album entry would lose them); granted hooks fired before slot/follower moved. | Fixed in 05c9dff: record built first, `discover` repairs `v`, `announce` after inheritance. |
| Low | One forced save per evolution against the write budget. | Kept: the `PetEvolve` bucket (0.5/s, burst 3) bounds it to the same order as release (decision 5). |
| Low | Comment said "best of three" for stamps; code took the first stamped input in request order. | Fixed in 05c9dff: lowest stamp id, order-independent, unit-tested (decision 3). |
| Low (latent) | The client's `evolvePicks` passes no trade set, so it may propose a trade-offered pet. | Open for TRD-01: the server refuses with `in trade` and the panel shows the reason; the client needs the trade set once trades exist. |
| Low | StateSync throttle: exhibit/follower badges can lag the `add` by about 150 ms. | Accepted: cosmetic, corrects itself on the next StateSync. |
| Low | The Evolve button covers the lower 54 px of the chosen card; gamepad selection was lost when the input card was destroyed. | Cover accepted (decision 9); gamepad fixed in 05c9dff. |
| Nit | The base is republished up to three times per evolution. | Accepted: at most one evolution per 2 s sustained; not worth a special path. |
| Typing | No load-time check of `EVOLVE_INPUTS`; `tapEvolve` callable before the panel is built. | Fixed in 05c9dff: assert at load; `built` guard. |
| QA | `grantPet` accepted any `sz` (pre-existing). | Fixed in 05c9dff: a number with 0 < sz <= 10. |
| Tests | Success path not through `handleAction`; refill branch not exercised; no client test. | Engine test extended in 05c9dff (handler success, two exhibited inputs, refill). Client UI: phase 2 steps 3, 7, 8. |
