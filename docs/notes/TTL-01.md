# TTL-01 notes: Titles, earn, equip and show (code and unit tests; Studio checks pending)

Spec rev 46 (R23, §4 Titles, §5, §8 Collection, §12 TitleUnlocked). Choices: `design/DECISIONS.md`
"spec revision 46". Feature status in `design/features.json` is unchanged (the lead runs
`game-plan`). Built offline; nothing was run in Studio.

## What exists now

- `Config/Titles`: 46 titles (Common 6, Uncommon 10, Rare 11, Epic 11, Legendary 8; 3 secret; spec rev 171:
  Epic Eye is Epic, so Rare 10, Epic 12) over
  16 rule kinds. Names and how-to lines in `UiText.titleName` / `UiText.titleHow`. `Titles.LIVE`
  keeps the titles of systems that are not built yet (trade, core, comet, cothaw) out of the tab
  until earned.
- `Logic/TitleLogic` (pure): `quantity` / `progress` / `earned` per rule, `newlyEarned`, `canEquip`
  (reasons `args`, `unknown title`, `not earned`), `countCatch` (rarity, variant, weather on every
  catch), `repairProfile` (raises counters only, once per profile: `titles.backfilled`; never
  removes an owned title), `view` (the tab's
  cards), `chatPrefix` / `escape` / `hex`.
- `Logic/TitlesLayout` (pure): the Pets | Titles tabs and the Titles grid for a body size.
- Profile (additive, version 2): `stats.comets`, `helped`, `byRarity`, `byVariant`, `weatherFreed`,
  `star5` (new, rev 46) and `titles = { owned, equipped }`. `Migrate.sanitize` runs the title repair.
- Server `Systems/Titles`: checks on profile load (quiet), after every granted catch or pet (not
  for bound, paid-provenance grants), zone unlock and heater purchase. Grants once into
  `titles.owned`, fires TitleUnlocked once per grant, toasts through `Notify("title", { ids })`.
  `TitleEquip` (Guard: rate 2/s, burst 4, one string up to 40 bytes, "" clears; then ownership).
  The equipped id is the Player attribute `Title`; the owner's state carries `titles`.
  `Guard.dispatch` runs a remote's full pipeline from the server (QA, engine tests).
- Writers: `Rewards.grant` counts rarity, variant and weather (not for bound, paid prizes); `Pets`
  evolve counts `star5`.
- Client `TitleController`: the Titles panel (tab in the Collection card header through
  `HudController.setTabs`), the unlock toast, the overhead `TitleTag` on every character's Head
  (MaxDistance 60, respawn and stream-in safe; default name display off while shown) and the chat
  prefix (`TextChatService.OnIncomingMessage`, rich text escaped).
- QA commands (Studio, allowlisted): `titles(uid)`, `titleGrant(uid, id|'all')`, `titleCheck(uid)`,
  `titleEquip(uid, value)`.

## Evidence (offline, Lune and the project check)

- `lune run tools/sim/run_specs.luau Titles.spec`: 5 passed, 0 failed, 2 skipped (engine AC2, AC3
  need Play). Covers the catalogue, AC1 for every title one step below and at its threshold, release
  / sanitize / repair never removing an owned title, catch counters, equip reasons, the tab view,
  the chat prefix and the layout on the 13 HUD frames.
- Mutation checks (reverted): a strict `>` threshold, a repair that drops truthy non-`true` owned
  values, and an overlapping card row each fail Titles.spec.
- Related specs (Qlt02, Ui, PetsPanel, Data, Spark, Album) pass; Data.spec now also expects the
  `titles` field.
- `node tools/rbx-check.mjs`: PASS (StyLua, selene, luau-lsp strict, Rojo build).

## Needs Studio (coordinator)

QA calls below are `game.ServerStorage.QA:Invoke(<command>, uid, ...)` in Play.

1. Engine tests: `QA:Invoke("runTests", uid)`; expect Titles.spec AC2 and AC3 to pass and no other
   spec to regress (the AC2 test restores pets, album, stats, titles and coins; AC3 restores titles).
2. AC2 by hand: `reset(uid)`, then catch one pet (`catchNear(uid, "birch_fawn")` and catch it):
   one "Title unlocked: First Thaw" toast, one console line `[titles] <name> earned firstThaw`,
   `titles(uid)` shows `owned` with firstThaw and `announced` = { firstThaw }. A second catch: no
   toast. `reload(uid)`: still owned, no toast, `announced` unchanged. Stop and Play again: no toast.
3. Several at once: `set(uid, "heater", 12)` then `titleCheck(uid)`: one toast "N titles unlocked".
4. AC3 by hand: `titleEquip(uid, "firstThaw")` -> equipped firstThaw; `titleEquip(uid, "sunkeeper")`
   (not owned) -> reason `not earned`; a 41-character string -> `args`; `5` -> `args`; the equipped
   title stays; console shows `ActionRejected TitleEquip ...` lines (rate ones at most 1/s, then one
   "xN in 1 s" summary).
5. AC4, two clients (Test > Clients and Servers, 2 players): player 1 `titleGrant(uid, "all")` and
   wears Sunkeeper from Collection -> Titles. On player 2: the tag over player 1 (name, title in
   the Legendary colour) within 60 studs, gone beyond it; reset player 1's character: the tag comes
   back; player 1 chats: both clients show `[Sunkeeper]` in colour before the name; Take off removes
   tag and prefix and the default name returns.
6. Screenshots (Device Simulator: iPhone 17 Pro, Galaxy A06, HD 1080) of Collection -> Titles with 0
   earned (after `reset`), a few, and all (`titleGrant all`), plus Wear / Take off and the toast.
   Check: tabs clear of Close with a 12 px gap, the Pets tab still opens the Pets view, 18 px text,
   12 px gaps between cards, no clipped name or how-to line, unearned names not shown, secret titles
   absent until earned. The first open of the tab after joining shows the cards (not an empty body).

## Review

roblox-reviewer (read-only, 2026-12-04): no Critical or High. Fixed M1 (bound prizes count toward
no title counter), M2 (the backfill runs once), L1, L2, L4, L5, L6 and the first-open ordering;
accepted L3 (secret titles are readable in the shared config; cosmetic only). Details in DECISIONS.

## Open

- TRD-01, COR-01, SOC-02 and ZON-07 must increment `stats.trades`, `coresJoined`, `comets`,
  `helped`, call `Titles.check(player, { kind = ... })` after it and set their `Titles.LIVE` key.
  Until then such titles are hidden and would only be granted at the next catch or load.
- HudController (tabs, `onOpen`) and UiText have small additive edits; merge with JUI-01 and CNT-02.
- Title rarities, names and thresholds await the owner.
