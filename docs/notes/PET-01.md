# PET-01 Collection, lock, release and follower — phase 1 notes

Phase 1 = code and unit tests on branch `pet-01` (from `ice-01`), no Studio. Phase 2 = the Studio
checks listed at the end.

## What was built

- `src/shared/Logic/PetLogic.luau` (pure): `checkLock`, `checkFollow`, `parseUids`, `planRelease`,
  `releaseBlock`, `guards`, `preciousCount`, `sortIds`, and the follower motion `followTarget`,
  `followStep`, `leash`.
- `src/server/Systems/Pets.luau`: `Pets.release(player, uids)`; `handleAction` gains `release` and
  routes `lock` / `follow` through PetLogic.
- `src/server/Data/PlayerData.luau`: `save(player)` (non-blocking `Profile:Save()`) and
  `saveRequests(player)` (counter the engine test reads).
- `src/server/Systems/Sync.luau` + `src/client/Controllers/ProfileController.luau`: PetsSync op
  `removeMany` (one event per bulk release).
- `src/server/Systems/QA.luau`: `pet(userId, action, a, b)` runs a PetAction as the player.
- `src/client/UI/PetModel.luau`: the only place that makes a pet model (adapter, see below).
- `src/client/Controllers/CollectionController.luau`: the panel behind the rail's existing Pets
  button (`HudController.registerPanel("Collection", ...)`; no HudController edit was needed).
- `src/client/Controllers/FollowerController.luau`: draws every player's follower on every client.
- `src/shared/Config/UiText.luau`: `UiText.collection` and five reason codes.
- `tests/Pets01.spec.luau`: 6 unit tests + 1 engine test (skips outside Play).

## Decisions (not asked; inside the spec)

1. **One remote.** GAME_SPEC §4 names `PetLock`, `PetEvolve`, `PetRelease`, `PetSetFollower`. The code
   already had `PetAction(action, a, b)` (CORE-03) with `lock` / `follow` / `fuse`; release is added
   as `PetAction("release", { uid })` rather than a second remote. Same validation per action.
2. **Release is all or nothing on the request, partial on protection.** A request that is not a plain
   array of 1..100 distinct uid strings, or that names any uid the player does not own (another
   player's, forged, already released), is rejected whole with nothing changed and no save.
   Inside a valid request, locked (R10), exhibited, following and trade-offered pets are kept and
   counted (`kept`), the rest go. A valid request whose pets are all protected is rejected
   (`nothing to release`), so it never saves. This is exactly AC3's three requests.
3. **"Saves once"** = one `Profile:Save()` request per accepted release (counted by
   `PlayerData.saveRequests`), after all removals, plus one `removeMany` sync and one state sync.
   ProfileStore queues UpdateAsync per key; release is rate limited to 1 per 2 s, burst 2
   (`Pets.RELEASE_RATE/BURST`), on top of the PetAction bucket (6/s, burst 10). A limited call
   answers `cooldown` (has a toast) rather than the quiet `rate`.
4. **Release pays nothing** (R7: "release gives nothing back"), so there is no `Wallet.add` call and
   no analytics event (§12 has no release event; the custom-event allowlist was left alone).
5. **Confirm step for every release**, with an extra line when the selection holds Epic or rarer
   (R7 asks confirmation for Epic and above; confirming always is the stricter reading).
6. **Exhibited pets may also follow.** The spec does not forbid it; the follower is cosmetic. A pet
   that is on the exhibit or following cannot be released until it is taken off.
7. **Follower replication** reuses the existing player attribute `Follower` written by
   `Exhibit.publishFollower` (descriptor `species:size:variant:stars:stamp`, "" = none); the uid stays
   in the profile (`profile.follower`) and the owner's StateSync. Clients draw an anchored,
   non-colliding model moved every frame (no physics, no network ownership); slot 2.6 right and 2.4
   behind the owner, exponential smoothing (8/s), hard horizontal leash 4.5 studs and a final 3D
   guard of 5.8 studs from the root (AC1 bound 6); snaps to the slot after a jump over 40 studs.
   Ground height by a downward raycast, clamped to the owner's feet level ±2. Other players'
   followers are hidden beyond 120 studs from the camera (§13). Rebuilt on respawn, removed on
   unequip and leave. Scale `0.32 × size`, clamped 0.26..0.6.
8. **PetBuilder adapter.** `PetModel.raw(speciesId, variant)` returns the Silhouette placeholder
   tinted by species colour and variant. Switching to the canonical builder is the one line in
   `raw` (`return PetBuilder.build(speciesId, variant)`) plus its require. Assumed contract: a Model
   at scale 1, pivot at the bottom centre, facing -Z, unparented; callers scale with `Model:ScaleTo`.
9. **Panel layout** fits the smallest card body (about 568 × 184 px on a 280 px tall phone safe
   frame): grid of 132 × 112 cards (3 per row on phones) beside a fixed column of three 120 × 48
   actions, 12 px gaps, text ≥ 18 px. The host's ScrollingFrame is made non-scrolling and the grid
   gets its own scroller so the actions never scroll away. Filters (rarity, zone, cycling buttons
   that skip values with no pets) and the count scroll with the grid. 3D icons are built only for
   cards within 1.5 windows of the view and dropped beyond 4 (500 viewports would be too heavy on
   phones). Feedback shows in an in-panel status line, because HUD toasts sit under the panel dim.
10. **Cards show** the 3D icon, name, rarity word in the rarity colour, a rarity rim (Divine: gold rim)
    and badges for locked / following / on exhibit. Variant and stars have no text yet (★ is outside
    the glyph lint; the variant shows as a tint until PetBuilder).

## Spec gaps found

- §4 remote names vs the existing `PetAction` contract (decision 1).
- `Pets.fuse` (pre-existing) fuses by size (`sz + 1`, max 3) while R9 and §5 say stars ★1→★5; the
  evolution feature should reconcile it. Not touched here.
- §8 lists "place, evolve" and a Titles tab on the Collection screen; those belong to other features.
- R7's "filter by rarity/zone" is a filter on the grid, not a "release all Commons" shortcut;
  "Select all" selects every releasable pet in the current filter (up to 100).

## Verified in phase 1

- `node tools/rbx-check.mjs`: PASS (StyLua, selene, luau-lsp strict, Rojo build).
- `tests/Pets01.spec.luau` run under Lune 0.11 on the Rojo-built place (harness in the session
  scratchpad, stubbing only WaitForChild, GenerateGUID, Players, RunService, Random): 6 passed,
  0 failed, 1 skipped (the engine test, needs Play). `Ui.spec` (glyph lint over the new strings) and
  `Guard.spec` also pass there. Nothing ran in Studio.

## Phase 2 (Studio) steps

1. Rojo sync, Play (Server + 2 clients). `ServerStorage.QA:Invoke("runTests")` — expect the
   `PET-01-AC2/AC3 engine` test to pass (not skip) and the rest of the suite unchanged.
2. AC1: grant 5 pets to player 1 (`grantPet`), open Pets on client 1, tap pet A → Lock, pet B →
   Follow. Server: `profile.pets[A].lk == true`, `profile.follower == B`, player attribute
   `Follower` set. On both clients, `workspace.Followers["Follower_<userId>"]` exists; sample
   `(model:GetPivot().Position - HumanoidRootPart.Position).Magnitude` for 5 s while player 1 walks
   and sprints: every sample ≤ 6. Screenshot from client 2. Respawn player 1 (model rebuilt), Unfollow
   (model gone on both clients), player 1 leaves (model gone on client 2).
3. AC3 by hand: build the AC3 collection with `grantPet` + `pet(userId, "lock"/"follow", ...)` + an
   exhibit slot, Release → select all → confirm (Epic warning shows only if an Epic is selected) →
   status "Released 5. Kept 3."; the cards and the exhibit stay right.
4. UI: Device Simulator Galaxy A06, iPhone 17 Pro, iPad 10th gen, HD 1080 with the panel open, the
   multi-select state and the confirm step: screenshots + the ui_device_check sweep (no button under
   48 px, gaps ≥ 12 px, nothing outside the card). Gamepad: D-pad reaches cards and actions.
5. Phone performance: open the panel with 500 pets (`grantPet` loop) and scroll; watch frame time and
   that only nearby cards hold viewports.

## Pets panel grid and detail view (2026-12-04, spec rev 37)

Owner: "the button layout here is skewed" and "I can't see the stats of caught pets". The panel now
lays out from `src/shared/Logic/CollectionLayout.luau` (pure) and describes a pet with
`src/shared/Logic/PetInfo.luau` (pure); `tests/PetsPanel.spec.luau` pins both.

- Header: rarity and zone filters left, Best pets right (release mode: Select all, Cancel, Release N),
  wrapping onto one column grid when the groups do not fit one row. Count line under it on one line.
- Cards 160 px tall with an income line; narrow bodies stretch them to fill the row.
- Detail of the chosen pet: side pane (body >= 540 x 320 logical px) or a page with Back (phones).
  Turning model, name, rarity / variant / stars chips, size, income (own; on show x IncomeMult),
  zone (`zn` for new catches, else the species' home zone), date caught or evolved, evolve
  progress, state; the
  actions Show / Lock / Follow / Evolve / Release along the bottom.
- Server: `Pets.grant(player, roll, src, bound, zone?)` saves `zn` when `zone` is a biome id
  (Rewards passes the prize's biome); evolution keeps the chosen pet's `zn`.
- Verified offline: rbx-check PASS; Lune `tests/PetsPanel.spec.luau` 2 passed, 1 engine test skipped;
  5 mutants (gap, pane top, action row, income multiplier, wrap width) each fail it. Not yet in
  Studio. The engine test (zone saved, forged zone dropped) runs with Play.

Studio checks still to do: Device Simulator Galaxy A06, iPhone 17 Pro, iPad 10th gen, HD 1080 with
the panel in single mode, release mode, the phone page and the pane; gamepad reaches the header,
cards, Back and the five actions; the model turns; a new catch shows its zone and date.
