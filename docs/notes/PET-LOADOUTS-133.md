# FOL-06 pet builds (sorting updated in revision 210)

Owner (2026-12-08, `design/owner-input/2026-12-08-sounds-loadouts-forge-rail.md` item 2): quick builds for the pets
that follow you and the ones on the base, so you don't scroll the inventory and pick every time; and an option to
show the followers and the pets on the base at the top of the inventory. Built offline by the loadouts agent
(branch `worktree-agent-a75fa4a2740debcf5`, no Studio). Status: todo until the Studio items below pass; the
coordinator sequences `game-plan done`.

## What the player gets

- **Builds** button in the Pets panel header (single mode: Builds, Sort, Show best; Trades first when a trade is
  saved). It opens a step over the panel body:
  - "Follow": builds 1, 2, 3, a Save under each. "Base": the same.
  - Close.
- **Tap a number**: the server puts that build in place in one request; the step closes; the status line reads
  "Follow build 2 is on" (", 1 left out" when pets are gone, in a trade or beyond the slots).
- **Save**: stores what follows / is on show now (replaces the build, no confirm). The build in place is recessed
  with an ice outline and inert; a build with no pet left is dimmed; Save is dimmed while nothing is in place.
- **Sorting** follows the selected mode. Applying a build keeps that mode.

## Rules (server, `Logic/LoadoutLogic`, `Systems/Loadouts`)

- `PetLoadout(action, kind, index)`: "save" | "apply", "follow" | "base", whole 1..3, nothing more; 2/s, burst 4.
  The client never sends uids.
- Apply: gone pets skipped; pets offered in a trade (and the slots they hold) untouched; more pets than slots: the
  build's order decides; other pets move only to make room (Follow: longest-following first; Base: a free active
  slot, then the lowest earner outside the build). R40 moves: a follower in a Base build stops following, a pet on
  show in a Follow build leaves its slot (which stays empty).
- Refusals: "build none" (Save with nothing in place), "build empty" (no pet of the build can go), "stale" (no
  profile, or a Base build before a base is assigned), "args", rate drops. A refusal changes nothing.
- One apply = one `Exhibit.refresh` = one client state change = one pet voice. `LoadoutApplied` analytics.
- Data: additive fields on schema version 4 (`loadouts`, `settings.pinActive`; Integration 9 review dropped the bump to keep rollbacks safe); repairs keep saved uids.

## Code map

| Part | File |
|---|---|
| Rules (pure) | `src/shared/Logic/LoadoutLogic.luau` |
| Server | `src/server/Systems/Loadouts.luau` (started in `src/server/init.server.luau`) |
| Data | `src/server/Data/Template.luau`, `src/server/Data/Migrate.luau` (sanitize; no migration step) |
| Sort | `src/shared/Logic/PetSort.luau` `sort` |
| Layout (pure) | `src/shared/Logic/CollectionLayout.luau` `builds`, `SINGLE_ACTIONS = 3` |
| Client | `src/client/Controllers/CollectionController.luau` (Builds button and step, pin, Notify "loadout") |
| Text | `UiText.collection.builds / buildSave /  buildDone / buildLeft`, `UiText.reason["build none" / "build empty"]` |
| Remote | `src/shared/Net.luau` `PetLoadout` |
| Analytics | `src/server/Analytics.luau` `LoadoutApplied` |
| Tests | `tests/Loadouts.spec.luau` (AC1-AC3 offline, AC4 engine in Play) |

## Measured layout (offline, `tests/Loadouts.spec`)

| Frame | Body | Builds step form | Build button |
|---|---|---|---|
| HD 1080 | 661 x 510 | column (one centred 420 px column) | 132 px |
| Average Windows laptop | 582 x 431 | column | 132 px |
| 667 x 375 phone | 568 x 220 | row (Follow and Base side by side) | 80 px |
| Galaxy A06 / A16 (184 px bodies) | 568 x 184 | wide (side column: Close) | 57 px |

All buttons 48 px tall, 12 px apart, no scrolling on any HUD frame. Header: one row on HD 1080 (two with the Trades
button), two rows on the laptop and the phone (the phone's scroll with the cards).

## Studio checklist (FOL-06-AC4 and AC5)

Setup: Play, QA grant of at least 10 pets, 2 owned follow slots (`QA followSlots(userId, 2)`), at least 3 active
exhibit slots, one pet offered in a trade (a second test player, or `Pets.setTradeLocked` from the server command
bar). Client hook: `Players.LocalPlayer.PlayerScripts.PetsQA:Invoke(cmd, arg)` with `"builds"` (open the step),
`"build", {kind, n}` (kind 1 Follow, 2 Base), `"saveBuild", {kind, n}`, `"pin"`, `"closeBuilds"`, `"state"`; the
reply's `builds` has each button's text, `on`, `current` and rect, the Close rect. The step ignores taps
for 0.35 s after it opens (a double tap guard): wait before `build` / `saveBuild` / `pin`.

### Desktop first (HD 1080, then the Average Windows laptop)

1. Run `tests/Loadouts.spec` in Play: the engine test passes (save, apply, missing, trade, "args" x8, rate 6).
2. **Save**: follow pets A and B, open Builds, Save under Follow 1: Follow 1 turns recessed with the outline; the
   other builds stay dimmed. Put C, D, E on show, Save under Base 1.
3. **Apply**: follow C instead (C leaves its slot), open Builds, tap Follow 1: A and B follow again within 1 s
   (strip, toggles, world models), C is stored, the step closes, the status line reads "Follow build 1 is on".
   Tap Base 1: C back on show, D and E unchanged. **One pet voice per apply** (not one per pet).
4. **Missing pet**: release B, apply Follow 1: A follows, status "Follow build 1 is on, 1 left out"; Follow 1 is
   still enabled while A exists.
5. **Over capacity**: set follow slots to 1, apply Follow 1 (A, B): A follows, ", 1 left out". Base: save a Base
   build with 3 pets, then reduce active slots (or use a build saved with more) and apply: the first pets in slot
   order go in.
6. **Trade**: offer A in a trade, apply a build holding A: A stays where it is ("left out"); a build holding only A
   toasts "None of that build's pets can go there now." and the step closes.
7. **Nothing to save**: unfollow everything, Save under Follow 2: toast "Nothing there to save yet."
8. **Manual sorting**. Select Newest, apply a build and confirm the grid keeps its order. Switch to Follow and then Base. Each promotes only its own group.
9. **Persistence across rejoin**. Leave and rejoin with the same test account. Verify the saved builds, outlines and dimming.
10. **Spacing**: screenshot the open step and the header on HD 1080 and the laptop: no overlap, 48 px targets, 12 px
    gaps between every two buttons and rows; the Builds / Sort / Show best gaps match the filters'. With a saved
    trade the HD 1080 header wraps to two rows (expected).
11. **Mode changes**: open Builds, then release mode (Release in a detail) is not reachable while the step is open;
    Close, enter release mode: Builds is hidden; close the panel with the step open, reopen: the step is closed.
12. **Console**: no errors or warnings from CollectionController, Loadouts or Settings during all of the above.

### Deferred: phone and gamepad (owner 2026-12-08: phone testing is lower priority)

13. **667 x 375 phone** (Device Simulator, landscape): the step in the row form (Follow left, Base right, Close under Base); the header on two rows scrolls with the cards; screenshot.
14. **Galaxy A06 / A16** (184 px body): the wide form (Close in a side column), no scrolling; screenshot.
15. **Gamepad only**: Builds opens on the first build that can be applied (else Close); D-pad reaches every build,
    Save and Close; Close returns the selection to Builds; applying closes the step.

## Open points for the owner

- Builds are numbered 1-3, no names, no pet counts (minimal text). Names could come later if the owner wants.
- Save replaces a build without a confirm (one tap to restore the previous state is not possible once saved).
- Applying never empties a slot: a build smaller than the slots swaps only as many pets as it has.
- Legacy settings.pinActive values do not affect sorting.
- The extra header button wraps the header to two rows on the laptop and phones (and on HD 1080 with a saved trade).

## Integration note (rev 132, pet sounds)

PetVoiceController and FeedbackAudio are untouched here. Rev 132 keeps one default sound for Follow and one for
Base: the merge must keep one sound per apply (the build arrives in one state change), not one per pet.
