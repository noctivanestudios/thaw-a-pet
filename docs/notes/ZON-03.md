# ZON-03 notes: Field Notes (code and unit tests; Studio checks pending)

Spec rev 39 / 43 / 44 (R28, §3 Zone pacing, §5 `notes`, §8 zone card and Collection -> Notes, §12
FieldNoteDone), plan `spec_revision` 71. Choices: `design/DECISIONS.md` "ZON-03 and ZON-04 build".
Feature status is unchanged (the coordinator runs `game-plan`). Built offline; nothing ran in Studio.

## What exists now

- `Config/Notes`: the 36 notes of §3 with the sim's ids (`tools/sim/economy_model.mjs` NOTES), zones
  3/3/4/4/5/5/6/6, plain ASCII texts (no star glyph: "Evolve a pet to 2 stars"). `Notes.MECHANICS`
  keeps 8 notes hidden until their feature ships: `amber.dig` and `polar.slide` (twist, ZON-02/08),
  `coral.shell` (ZON-05), `forge.overdrive`, `forge.warm` (ZON-06), `polar.slick` (ZON-08),
  `sanctum.rite`, `sanctum.ray` (ZON-09). Flip the flag when the feature lands.
- `Logic/NoteLogic` (pure): `counts` (one event vs one note), `apply` (marks done, drops the count),
  `reward` = `DailyLogic.nice(Economy.NOTE_SHARE x next zone's unlock)`, the Sanctuary
  `own unlock x NOTE_LAST_STEP` (rev 44, same as the sim's `notesReward`), `view` / `openIn` (only
  unlocked zones, only live notes), `repair` (drops unknown ids, clamps counts).
- Profile (additive, no version bump; §5 since spec rev 79): `notes` (id -> true) and `noteCounts`
  (id -> count, the open multi-step notes). Reconcile fills both with {}; `Migrate.sanitize` runs
  `NoteLogic.repair` on the load copy (review item 3).
- `Systems/Notes` (no remote): listens to `Rewards.onGranted` (catch and thaw: zone = the block's
  biome, class, rarity, Spark grade, variant, night from `SpeciesConditions.live()`; bound prizes and
  paid cracks do not count) and `Pets.onGranted` (`src == "evolve"`: stars). `NoteLogic.collect`
  returns the notes an event completes without marking them; each is marked and paid together through
  `Wallet.add(player, coins, "Milestone", noteId)`, and a refused pay undoes the mark (the note stays
  open one event short, a warning is logged). Then `FieldNoteDone` (value = zone index, field 1 = note
  id), the toast through `Notify("note", { ids })`, and a save. A note counts only while
  its zone is unlocked. State snapshot carries `notes` and `noteCounts`.
- Client `NotesController` (order 33). Rev 85 (owner: no centred card, a menu of its own): the Field
  Notes panel opens from the Notes rail button (no longer a Pets card tab) and lists each unlocked zone
  (newest first) with drawn tick boxes, the reward ("+30") and "3 / 5" progress; the Notes button
  carries no count badge (rev 107, owner: "remove that red count"; rev 85 had one with a pulse); the
  zone card is gone; the done toast
  ("Thaw a Medium block: +30 Coins", several at once: "2 Field Notes done: +60 Coins").
  Layout: `Logic/NotesLayout`, text measured with the labels' FontFace (`GetTextBoundsAsync`, cached).
- QA (Studio, allowlisted): `notes(uid)`, `notesReset(uid)`; engine spec `tests/NotesEngine.spec`.

## Hooks other agents own

- **Paid cracks (P0 thaw, expected):** a prize released by a paid crack (Thaw Charge, or any crack
  bought with Robux) carries `prize.paid = true` (field on `Rewards.Prize`), set by Systems/Ice before
  `Rewards.grant`. Systems/Notes then counts that catch and thaw for no note. Until Ice sets it, a Thaw
  Charge crack counts like any other.

- Mechanic notes: when ZON-02/05/06/08/09 ship, set `Notes.MECHANICS.<flag> = true` and feed the
  event from the owning system. Overdrive and Sun Gate are not catches:
  `Notes.record(player, { kind = "overdrive" | "ray", zone = biomeId })`. Shell, warm, rite and slick
  are catches with a flag: append a reader to `Notes.catchFlags` that returns `{ shell = true }`
  (or `warm`, `rite`, `slick`) for a prize that qualifies. Dig and Slide need `twist = "dig" |
  "slide"` on the species in Config/Pets.
- The Collection tab group is one list: an agent adding a fourth tab calls `setTabs` with all four.

## Evidence (offline)

- `lune run tools/sim/run_specs.luau Notes.spec`: 9 passed (review fixes 2026-12-04:
  `docs/reviews/2026-12-04-notes-review.md`). AC1: 36 notes, zone counts, sim ids,
  ASCII texts; every live note done exactly at its rule (one below: not done; at: done), retry and
  rejoin pay nothing; zone gating; rewards Birch 30, Polar 12e9, Sanctuary 370e9 equal to the
  formula; the 8 hidden notes are never listed and never progress, and become live when their flag
  flips. AC2 (pure part): a pre-rev-39 profile through Migrate, sanitize, Reconcile, repair -> {}.
  AC3 (layout part): Notes tab, three tabs and the zone card on the 13 HUD frames.
- `NotesEngine.spec`: 4 skipped offline (needs Play).
- `node tools/rbx-check.mjs`: PASS. `node tools/sim/economy_sim.mjs --check`: check PASSED (no
  Economy or EconomyData change).
- Known limit: on the 320 px portrait frame the three tab labels do not fit (the Titles label needs
  a 354 px card); the tabs stay 48 px and one gap apart. Every other frame fits.

## Studio checklist (coordinator)

QA calls are `game.ServerStorage.QA:Invoke(<command>, uid, ...)` in Play.

1. Engine tests: `QA:Invoke("runTests", uid, "NotesEngine")`: 4 pass (load and reload, one-time pay
   and FieldNoteDone, evolve to 2 stars, review items: failed pay, paid crack, QA uid and reset);
   then the full suite for regressions.
2. AC2 by hand: `notesReset(uid)`, `catchNear(uid, "birch_fawn")` and catch it on a Medium block:
   toast "Thaw a Medium block: +30 Coins", console `[notes] ... birch.medium`, `notes(uid)` shows it
   done and `birch.catch5` at 1. Repeat: no second toast. `reload(uid)`: still done, no toast.
3. No badge (rev 107): Play on desktop (1365x710 window) and Device Simulator iPhone 17 Pro, Galaxy
   A06, iPad, 667x375: walk from the pen into Birch: no card anywhere, no red count or pulse on the
   Notes button, its clipboard centred in the button; the Notes button has no `Count` child.
   Tapping it opens Field Notes (`NotesController.debugState().open` true); tapping again closes it.
4. Field Notes panel: tap Notes on the same devices after `setZone` for 3-4 zones and some done
   notes: title "Field Notes", ticks, rewards in gold, "3 / 5" under open counts, 12 px between rows
   and cards, text not clipped; the Pets card shows Pets | Titles (Pets | Huddles | Titles once a
   huddle is revealed), never Notes. Screenshots in a visual-review subagent.

## Ready-to-paste evidence (after the Studio runs above)

- `--evidence "ZON-03-AC1=Notes.spec 9 passed (lune, <commit>): 36 notes 3/3/4/4/5/5/6/6, each done exactly at its rule, reward = nice(0.02 x next unlock) (Sanctuary x30), once via Milestone; 8 unbuilt-mechanic notes hidden"`
- `--evidence "ZON-03-AC2=NotesEngine.spec 4 passed in Play (<commit>): reload without notes -> {}; catches complete birch.medium and birch.sparkB once, Milestone and FieldNoteDone once each; evolve -> amber.star2; no remote"`
- `--evidence "ZON-03-AC3=Notes.spec layout on 13 HUD frames; Studio <devices>: no zone card, Notes rail button with the zone's open count, Field Notes panel ticks and rewards, 18 px text, 12 px gaps (screenshots <paths>)"`
