# ACH-01 / ZON-03 notes: achievements core (part A: server, data, logic)

Spec rev 111 (R28, R23, §3 Achievements, secrets and style, §4 Achievements, §5 `achievements` /
`style`, §12 AchievementDone / SecretStep / StyleSnapshot); content `design/ACHIEVEMENTS.md`. Built
offline in the worktree branch `worktree-agent-ad356bffad103ec69`; nothing ran in Studio. Feature
status is unchanged (the coordinator runs `game-plan`). Choices: `design/DECISIONS.md` "ACH-01 core
build". Part B (ACH-02 panel and toast, STY-01 wardrobe and drawing) reads the contract below.

## Modules

| Module | Side | What |
|---|---|---|
| `Config/Achievements` | shared | 61 zone rows (6/7/7/7/8/8/9/9), 26 general rows (53 tiers), `MECHANICS`, rule and reward types |
| `Config/Style` | shared | 16 beam looks (Fern and Smoke Quartz removed, owner 2026-12-09), 6 decor slots, 12 decor items (ids saved; STY-01 adds fields, never renames) |
| `Logic/AchievementLogic` | shared, pure | rules, `collect` / `due`, marks, rewards, `view`, `describe`, `migrateNotes`, `repair` |
| `Logic/StyleLogic` | shared, pure | `style` table: `grant`, `repair`, `snapshot`, `ownsLook` / `ownsItem` (STY-01 adds equip rules) |
| `Secrets/Catalogue` | server only | 14 secrets (ids, names, rewards, chain steps, `built`); never replicated |
| `Systems/Achievements` | server | events, completion, rewards, toast, analytics, state view, QA; replaces `Systems/Notes` |

`Config/Notes`, `Logic/NoteLogic`, `Logic/NotesLayout` and `Controllers/NotesController` stay as the
old client panel until ACH-02 replaces them; the server keeps sending `state.notes` /
`state.noteCounts` (derived from `achievements`, `AchievementLogic.legacyNotes`) for that panel only.
ACH-02 removes those two keys, the legacy modules and `UiText.notes` together.

## Contract for part B (ACH-02, STY-01)

State snapshot keys (in every state message, `Logic/StateMirror` replaces the whole state):

- `state.achievements: AchievementLogic.View`
- `state.style: StyleLogic.StyleData` = `{ beams: {[lookId]: true}, beam: lookId | "", decor: {[itemId]: true}, shown: {[slotId]: itemId} }`
- `state.notes`, `state.noteCounts`: legacy (old panel only; remove with it)

```luau
-- Logic/AchievementLogic (exported types)
export type RewardView = {
	kind: string, -- "coins" | "beam" | "decor" | "title" | "ember" | "boost"
	id: string?, -- look, item or title id
	name: string?, -- the look's, item's or title's name; the zone's name for a zone-bound Ember
	coins: number?,
	zone: string?, -- ember: the zone it binds to (nil for the newest-zone Ember until granted)
	minutes: number?, -- boost
}
export type RowView = {
	id: string?, -- nil only for a hidden row
	hidden: boolean?, -- a secret general row not done: draw "?" and nothing else
	tiers: number?, done: number?, pips: { boolean }?, -- pips[t] = tier t done (title rows may skip)
	tier: number?, -- the next open tier (nil = every tier done: draw the tick)
	have: number?, need: number?, -- progress of the next open tier ("3 / 5")
}
export type ZoneView = { zone: string, open: boolean, count: number, done: number?, rows: { RowView }? }
-- a locked zone: { zone, open = false, count } only -> `count` rows of "??????"
export type SecretView = { found: boolean, name: string?, reward: RewardView? }
export type View = { zones: { ZoneView }, general: { RowView }, secrets: { SecretView } }
-- `secrets` is empty while MECHANICS.secrets is false; unbuilt secrets are not listed
export type Item = { id: string?, tier: number, scope: string, zone: string?, name: string, reward: RewardView }
```

- Row text: `AchievementLogic.describe(id, tier) -> { name, how, reward: RewardView }?` (name and
  how-to from `UiText.achievements.names` / `.how`; a title tier's how-to is `UiText.titleHow`). Zone
  rows are listed in `View.zones[i].rows` in catalogue order; the panel draws zones in `Biomes.list`
  order (8 chips) and general rows in list order. Panel strings: `UiText.achievements` (title,
  caption "Trophies", segments, `locked = "??????"`, `hidden = "?"`, reward formats).
- Toast: `Notify("achievement", { items = { Item }, test = true? })`. All completions of one server
  frame arrive in one payload (merge into "N achievements" when more than one). `test` = a Studio
  fixture caused it: show nothing. A secret's item has no `id` (`scope = "secret"`, `name` = the
  secret's name). A title is announced only here: `Systems/Titles` no longer fires `Notify("title")`
  while Systems/Achievements runs (`Titles.announceVia`); its item has `reward.kind = "title"`.
- Server hooks for STY-01: `Achievements.onGranted(fn(player, items))` (also for quiet load grants)
  to redraw the beam and the pen decor; `StyleLogic.grant` already wears a first look on a player
  still on `""` and shows an item whose home slot is empty.
- Until ACH-02 lands, the client has no handler for `"achievement"`: no achievement or title toast
  shows (the old "note" toast is gone with Systems/Notes).

## API for other agents (renames from Systems/Notes)

- `Notes.record(player, event)` -> `Achievements.record(player, event)` (same event table; adds
  `mode` and `peak` on catch events through the readers below).
- `Notes.catchFlags` -> `Achievements.catchFlags`: readers `(prize) -> { shell?, warm?, rite?, slick?:
  boolean, mode?: "low" | "normal" | "overdrive", peak?: number 0..1 }?`. OVH-01 adds a reader with
  `peak` (the attempt's peak overheat share) and flips `MECHANICS.overheat`; OVH-02 adds `mode` and
  flips `MECHANICS.modes`. `Systems/Power.burst` and `Systems/Vents` already call
  `Achievements.record` / `Achievements.catchFlags` (rewired at the main merge). OVH-02 part A, when
  it calls `Power.burst`, flips `Achievements.MECHANICS.overdrive` (false since rev 109) together with
  `Config/Notes`' flag (the old panel reads that one until ACH-02).
- `NoteLogic.isDone(profile, id)` -> `AchievementLogic.isDone(profile, id)`.
- SEC-01: `Achievements.secretFound(player, id)` and `Achievements.secretStep(player, id, step)`
  (ordered 1..steps; the last step finds it; SecretStep fires per step). Flip `built` per secret in
  `Secrets/Catalogue`, and `MECHANICS.secrets` together with `Titles.LIVE.secrets` (a spec asserts
  they are equal).
- Hooks added for this feature: `Titles.onGranted`, `Titles.announceVia`, `Daily.onClaimed`
  (and `stats.dailyClaims += 1` in `Daily.claim`), `Upgrades.onBought`.

## Evidence lines (offline ACs)

Ready to paste for `node tools/game-plan.mjs done` (the coordinator runs it; branch
`worktree-agent-ad356bffad103ec69`). ZON-03-AC2 and ACH-01-AC3 are engine ACs: see the checklist.

```
--evidence "ZON-03-AC1=tests/Achievements.spec (lune run tools/sim/run_specs.luau Achievements.spec, passed 16/0): 61 zone rows in the ACHIEVEMENTS.md order, 6/7/7/7/8/8/9/9; the 36 Field Notes ids keep Config/Notes' rules and pay notes.share x next unlock, 2 sig. digits (Birch 30, Polar 12B, Sanctuary 370B) through Milestone sku = id; every row done exactly at its rule, never one below, once; nothing before its zone unlocks; unbuilt-mechanic rows hidden until the flag; look/item/Ember rewards"
--evidence "ZON-03-AC3=node tools/sim/economy_sim.mjs --check: check PASSED, gate failures none, G3 notes over limit none; node --test tools/sim/economy_model.test.mjs pass 30 fail 0 incl. notes_match (sim NOTES ids = the 36 Coins-paying zone achievement ids of Config/Achievements.luau, same order and zones; Coins per zone 90 / 2,160 / 60K / 1.92M / 90M / 2.6B / 72B / 2.22T)"
--evidence "ACH-01-AC1=tests/Achievements.spec (passed 16/0): ids unique and <= 40; one rule and one reward per tier; 26 general rows, 53 tiers; each of the 50 titles rewards exactly one tier; a title tier is done exactly when the title is owned; counter tiers cascade once each; Week of Thaws (stats.dailyClaims), Full Gallery (10 on show), Pack Leader (5 follow slots), huddle and research tiers one below and at"
--evidence "ACH-01-AC2=tests/Achievements.spec (passed 16/0) + tests/Data.spec: 7 version 3 fixtures (no notes, done notes with open counts, all 46 titles owned, unknown note id, malformed noteCounts, ...) migrate to version 4, pass sanitize and load twice: done notes at tier 1, open counts kept, notes/noteCounts gone, unknown ids and bad counts dropped, titles kept, style and stats.dailyClaims from the template; Migrate.supported refuses version 5 on a version 4 server (and a version 3 server's CURRENT refuses 4); backfill once, quiet, each met state tier once, never Coins"
--evidence "ACH-01-AC4=node tools/sim/economy_sim.mjs --check: check PASSED, G1-G6 OK with the three Income Rush grants in the gate run (g) (Full Gallery 10 min at 10 on show, Pack Leader 15 min at the 5th follow slot, Week of Thaws 15 min at 6 h); the report's Achievements section lists the catalogue Coins per zone (unchanged) beside the boosts' extra Coins (Forge 227M, Polar 150B, others 0, median run); no boost shortened"
```

## Studio checklist

Studio was not used on this branch. In Play (one player, Studio, QA allowlist):

1. `QA:Invoke("runTests", uid, "AchievementsEngine")`: 4 tests (no remote reaches achievements or
   secrets; ZON-03-AC2 version 3 profile reload, partial counts continue, paid once; ACH-01-AC3 Coins
   via Milestone sku = id, title, Ember to its zone, decor, Income Rush from the later end; ACH-01-AC3
   Wallet refusal leaves the row one short, a rejoin completes nothing again). All must pass.
2. `QA:Invoke("runTests", uid, "Arc01")`: the arc payouts now read `Achievements.paid`; must pass
   (offline it stops at "CollectionService not emulated", an environment limit).
3. Full `QA:Invoke("runTests")`: compare with the last Studio run; `Notes.spec` and `NotesEngine.spec`
   are deleted on purpose (replaced by `Achievements.spec` / `AchievementsEngine.spec`).
4. ZON-03-AC2 by hand: `achReset(uid)`, then catch 5 in Birch: one `AchievementDone` (`birch.catch5`),
   +30 Coins with source Milestone and sku `birch.catch5`; `ach(uid)` shows it done; no console errors.
5. Old Field Notes panel (until ACH-02): opens and shows done notes from `state.notes`; no "title" or
   "note" toast appears (expected until ACH-02 handles `Notify("achievement")`).
6. `reload(uid)` after step 4: nothing pays again, titles kept, `ach(uid)` reports `backfilled = true`.

## Specs deleted (not regressions)

- `tests/Notes.spec.luau`, `tests/NotesEngine.spec.luau`: Systems/Notes is removed; their cases are
  covered by `tests/Achievements.spec.luau` (36 carried rows, rules, Coins, migration) and
  `tests/AchievementsEngine.spec.luau` (engine).
