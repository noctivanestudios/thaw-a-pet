# AUD-01 notes: other players' beams and the event theme (Hooks agent, 2026-12-05; Studio pending)

GAME_SPEC §4 Audio ("own beam loop has priority (other players' beams at 25 % and max 3 audible)"),
§13 ("beam replication 10 Hz unreliable", "<= 10 beams"). No spec revision for AUD-01. The feel layer
(action sounds, area music, footsteps, pet voices) is in `docs/notes/FEEL.md`; its Studio checklist
still applies. Calls are in DECISIONS "2026-12-05 — spec revision 96 ... AUD-01 and ECO-01 build calls".

## What was built

| File | What |
| --- | --- |
| `src/shared/Logic/BeamSyncLogic.luau` | Pure: the last accepted sample's spot (a LIFT turns it off), 0.01 rounding, relay state, change-only collect, STALE 0.4 s, batches of 4 beams, payload read (forgeries skipped), the draw / hear choice, the ease |
| `src/server/Systems/BeamRelay.luau` | Relay: `publish(player, blockId, samples, hot)`, a 10 Hz loop firing `BeamSync` (unreliable) to all clients, off on leave, `stats()` for QA |
| `src/server/Systems/Ice.luau` | One hook line in `onUpdate` after the replay (only accepted reports with samples) and its require |
| `src/server/init.server.luau` | `start("BeamRelay", ...)` |
| `src/client/Controllers/OtherBeamsController.luau` | Draws the nearest 9 other beams within 160 studs from the other's heater tip (BeamLogic.source: their colours and widths; "hot" look while melting, the faint "aim" guide otherwise; hit glow off with Low effects) to the spot on the block's trace face (FocusFrame), eased between updates; the thaw sizzle for the nearest 3 melting beams within 60 studs, 3D, at 25 % of the bank volume; `state()` for QA |
| `src/shared/Config/FeedbackBank.luau` | `music.events` (`coreIce`, `comet` -> `music_event`) and `music.eventOrder` |
| `src/shared/Logic/FeedbackLogic.luau` | `eventMusic`: the first live event's track where it plays, else nil (area music) |
| `src/client/Controllers/FeedbackMusicController.luau` | `setEvent(kind, on, area?)`: a live event's theme replaces the area track (same crossfade) |
| `src/shared/Config/SoundBank.luau` | `music_event` (top candidate, `verified = false`: silent until the probe) |
| `art/audio/build_feel_candidates.py`, `art/audio/add_feel_role.py` | the role's queries; a one-role search that keeps every role's candidates disjoint |
| `art/audio/apply_feel_bank.py` | manifest mode keeps a candidate role with no proven pick (here `music_event`) as its top candidate, `verified = false`, so a rerun never drops its key (rerun on the merged tree reproduces the bank byte for byte) |
| `art/audio/feel_sfx_candidates.json`, `art/audio/feel_probe/probe.lua` | 5 candidates for `music_event` (all DistrokidOfficial); probe now 294 sounds, 52 roles |
| `tests/Aud01.spec.luau` (Lune, 6 pass), `tests/Aud01Engine.spec.luau` (Studio) | |

`BeamController` is untouched (the own beam, its sizzle at full bank volume, is the priority).

## Hooks for other agents (one line each, when their system lands)

- COR-01 (Co-thaw), the Core Ice client driver: `FeedbackMusicController.setEvent("coreIce", true, "hub")`
  when the event block appears, `setEvent("coreIce", false)` when it cracks or fades.
- SOC-02 (Spawns), on the comet announcement: `FeedbackMusicController.setEvent("comet", true, <zone id>)`
  (or `nil` area for everywhere), `false` when the comet block is claimed or fades.

## Studio checklist (coordinator slot; after the merge)

1. Prereq: the FEEL probe ran on 2026-12-05 for the other 51 roles (FEEL.md "Studio results"); only
   `music_event` (added after it) is unproven. Run FEEL.md steps 1-5 again (`probe.lua` now holds 294
   sounds, 52 roles; only the 5 `music_event` candidates are new) so `pick.py` adds its pick to
   `feel_manifest.json`, then FEEL.md step 7 (`apply_feel_bank.py manifest ... --loudness ...`). Without
   a pick, the generator keeps `music_event` as its top candidate with `verified = false` (silent).
   Log the pick in `docs/ASSET_LOG.md`.
2. Test > Clients and Servers, 3 players (more if the machine allows; AC2 asks for 10 beams). Server:
   `game.ServerStorage.QA:Invoke("runTests", nil, "Aud01Engine")` -> 1 pass.
3. P2 and P3 thaw blocks near P1. On P1 (client command bar):
   `require(game.Players.LocalPlayer.PlayerScripts.Client.Controllers.OtherBeamsController).state()`
   -> one entry per other beam: `drawn = true`; while they melt `heard = true` for at most 3, `volume`
   = 0.25 x 0.22 = 0.055. Look: each other beam runs from their heater tip to the spot they trace, in
   their heater's colour, and follows smoothly; it vanishes within about 0.5 s of their release, of a
   crack and when they leave. Desktop and a 667 x 375 phone: nothing of it covers the HUD; FPS steady.
4. AC2 (10 beams): with as many clients as the machine allows (the 10-beam choice itself is pinned
   offline in Aud01.spec), every other client traces while P1 traces: own sizzle at full volume,
   `state()` shows at most 3 `heard`, all at 0.055. Network: the
   Developer Console's network stats show `BeamSync` at about 10 events a second per 4 beams; no
   "payload too large" in Output.
5. Event theme: Client command bar
   `require(...Controllers.FeedbackMusicController).setEvent("coreIce", true, "hub")` in the hub ->
   `current()` is `music_event` after the crossfade (if verified) or stays the hub track (unverified);
   walk into Birch -> the Birch track; `setEvent("coreIce", false)` -> back to the hub track.

## Evidence lines (paste after the Studio run; fill the bracketed parts)

- `--evidence "AUD-01-AC2=Studio [date] [n] clients: OtherBeamsController.state() at most 3 heard at 0.055 (25 % of thaw_sizzle 0.22), own loop full; others drawn tip to spot; tests/Aud01.spec 6 pass (Lune: 10 beams -> 9 drawn, 3 heard at 25 %); Aud01Engine 1 pass"`
- AUD-01-AC1 is FEEL.md's evidence line, now with `music_event` among the 52 roles.
