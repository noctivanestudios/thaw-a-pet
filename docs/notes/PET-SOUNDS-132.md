# Pet sounds (spec rev 132, PSND-01)

Owner 2026-12-08 (`design/owner-input/2026-12-08-sounds-loadouts-forge-rail.md` item 1): remove the pets' own
sounds; keep only the default sound when a pet is set to Follow and when it is put on Base. Built offline on
branch `worktree-agent-a3c38e867a5997560` (from main d7c4398); no Studio run yet. Rules: GAME_SPEC §4 Pet sounds;
reasons: `design/DECISIONS.md` "spec revision 132".

## What changed

| Area | Change |
| --- | --- |
| Deleted | `Controllers/PetVoiceController`, `Config/PetVoices` (62 clips), `Logic/PetVoiceLogic`, `tests/PetVoices.spec`; voice tooling `art/audio/voice_candidates.json`, `voice_manifest.json`, `voice_probe/`, `requery_voices.py`, `loudness_probe.lua`, `loudness_report.lua` |
| `Effects/FeedbackAudio` | Plays SoundBank roles only: no voice source, no `PetVoices` SoundGroup, no voice volume cap (a play's volume is the bank volume x 0..2) |
| `Logic/FeedbackLogic.followCue` | One follower change -> at most one follow cue (first new follower) and one puff, quiet with a follow in the same change or a base sound under 0.6 s before |
| `Controllers/FeedbackController` | Follower diff through `followCue` (one `pet_follow` per change); Notify `exhibit` action `set` plays the base sound like `auto`; `log()` entries carry `muted` |
| `Systems/Exhibit.tellSet`, `Systems/Bonuses.base` | Put on base (`HuddleBase`) sends one `Notify("exhibit", { action = "set" })` after the set is applied |
| `art/audio` | `apply_feel_bank.py manifest FEEL [--feel-loudness FILE]` (no voice manifest; regenerates the SoundBank feel block byte for byte), `build_feel_candidates.py`, `add_feel_role.py`, `feel_tour.lua` keep the feel half |
| Docs | GAME_SPEC rev 132, PSND-01 rewritten (3 ACs), LAUNCH-02 without voices, `docs/AUDIO_INVENTORY.md`, `docs/ASSET_LOG.md` (voice rows marked removed), `docs/notes/FEEL.md` |

The two sounds (both AUD-01 feel roles, `verified = true` since the 2026-12-05 Studio probe, inside the
loudness band):

| Event | FeedbackBank action | SoundBank role | Asset id | Clip | Length |
| --- | --- | --- | --- | --- | --- |
| Set to Follow | `pet_follow` (SFX, 2D, cooldown 0.2 s, ±5 % pitch jitter) | `pet_follow` | 127044427614984 | cute-pop-jue-ding-botanwoya-su-45 (1), zwezyx | 1.008 s |
| Put on Base | `pet_show` (SFX, 2D, key `pet_show_sound`, cooldown 0.2 s) | `pet_show` | 9114175929 | Drip Plop Series Of Dribbles 5 (SFX), ProSoundEffects | 0.536 s |

Unchanged action sounds (not pet voices, the same for every pet): unfollow puff `pet_store`, take off the base
`pet_unshow`, evolve, release, rename, lock, runner escape whoosh and tired puff, catch ticks, reveal stings.

## For the rev 133 loadouts integrator

A loadout that applies a follow set needs nothing: the follower diff plays one follow sound per state change.
A loadout that applies a base set should call `Exhibit.tellSet(player)` once after applying it (as
`Bonuses.base` does), so the base sound plays once; without it the base set is silent (an `Exhibit.autoFill`
style change sends no Notify).

## Offline checks (this branch)

- `node tools/rbx-check.mjs`: PASS (format ok, 0 errors, 0 warnings, rojo build ok).
- Focused (`--dom`): PetSounds, Feedback, Aud01, Huddles, QuickFollow, PetFollow, PlaceLogic, PetMeta, PetsPanel:
  71 passed, 0 failed, 2 skipped (engine cases that need Play).
- Every spec (`--dom`): 894 passed, 38 failed, 132 skipped. Integration 8 was 902 / 38 / 132; the difference is
  the 12 deleted PetVoices tests and the 4 new PetSounds tests. New vs `dom-baseline-625f26a.txt`: only the two
  known `PetBuilder.spec` edge-contact cases (also new in Integration 8).
- `apply_feel_bank.py manifest art/audio/feel_manifest.json`: no diff in `Config/SoundBank`.
- `node tools/game-plan.mjs validate`: ok, 102 features; `guard --base main`: 131 -> 132.

## Studio checklist (PSND-01-AC3; QA engineer, one Play session)

Setup: Rojo sync of this branch into the test place; Play (solo). Server command bar QA (Studio only):
`local QA = game.ServerStorage.QA; local id = game.Players:GetPlayers()[1].UserId`.
- `QA:Invoke("followSlots", id, 3)`; grant 6 pets, e.g. `QA:Invoke("grantPet", id, "birch_fawn")` (any ids from
  `Config/Pets`), plus the members of one follow huddle, Pond Pals (`puddlehop`, `lilynewt`), and one base
  huddle, Tide Pool (`pinch_crab`, `tidestar`, `shell_hermit`); `src/server/PetMeta/Huddles.luau` lists them.
- Client log reader (client command bar):
  `local L = require(game.Players.LocalPlayer.PlayerScripts.Client.Controllers.FeedbackController).log()`
  then print the entries after a mark: `for _, e in L do if e.t > MARK then print(e.t, e.name, e.muted) end end`
  (set `MARK = os.clock()` before each step). A heard sound is an entry with `muted = false`.

Steps (after each, read the log; "once" = exactly one unmuted entry of that name):

1. **Follow from the Pets detail** (place control): `pet_follow` once; no `pet_store` unless a follower was
   replaced, and then muted.
2. **Follow from a card's follow toggle** (normal mode, a free slot): `pet_follow` once.
3. **Quick-follow swap** (slots full, tap a third card's toggle, then a strip tile): `pet_follow` once and
   `pet_store` muted (one audible sound for the swap).
4. **Follow them** on Pond Pals (Synergies tab; neither member following): `pet_follow` once for the whole set;
   any replaced follower's `pet_store` muted.
5. **Unfollow** from a strip tile: `pet_store` once, unmuted (the unfollow puff stays, by design).
6. **Put on Base** from the Pets detail and from a world pedestal: `pet_show` once each (the delayed effect fire
   is muted); a follower moved to the Base gives a muted `pet_store`.
7. **Show best**: `pet_show` once.
8. **Put on base** (Synergies, Tide Pool, members owned): `pet_show` once for the whole set; followers moved to
   the Base give one muted `pet_store`.
9. **No pet voices**: catch a pet (reveal card plays only the reveal stings: `reveal_*`, `catch_*`), tap the
   model in the Pets detail and in the Bestiary preview 5 times, stand 2 min with 3 followers, let a runner
   bolt (only `runner_bolt` with its whoosh). Nothing new in the log for the taps and the standing; no Sound
   plays from a pet model (`SoundService` has no `Fb_voice_*` Sound; `SoundService.SFX:FindFirstChild("PetVoices")`
   is nil).
10. **Mixing**: Settings SFX to 50 % and repeat step 1 (quieter), then 0 % (silent); restore.
11. **Console**: no errors or warnings from FeedbackController, FeedbackAudio, Exhibit or Bonuses during all of
    the above (and no "PetVoiceController" anywhere).

Evidence line when it passes:

```
--evidence "PSND-01-AC3=Studio [date]: FeedbackController.log one unmuted pet_follow per Follow / toggle / swap / Follow them, one unmuted pet_show per Base / pedestal / Show best / Put on base, swap and moved-to-Base puffs muted; no voice on reveal, taps, idle 2 min, runner; no SFX.PetVoices; SFX 0 mutes; console clean"
--evidence "PSND-01-AC1=tests/PetSounds.spec under Lune: [n] passed"
--evidence "PSND-01-AC2=tests/PetSounds.spec under Lune (followCue, Put on base tellSet): [n] passed"
```
