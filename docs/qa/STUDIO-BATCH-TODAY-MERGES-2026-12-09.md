# Studio batch: today's merges, 2026-12-09

Branch integration-10 at 008d148 (World.BUILD_VERSION 29), Studio "Thaw a Pet!" (id 064bdd7d), desktop only. Edit rebuild via `tools/studio/rebuild-edit-world.luau` (the call returned "Target is not reachable" but the world had rebuilt; v29 confirmed by attribute). Play checks through the QA MCP (solo playtest, live client and server VMs); Edit captures through the primary Studio MCP. One MCP at a time. Dev profile only (`ThawPet_dev_v1`, QA changes are dropped on stop: heater 6 and 2,657,647 coins confirmed on the next start). Nothing saved or published; Studio left in Edit.

## Result

| Part | Result | Note |
| --- | --- | --- |
| 1 World look (Grotto, Radiant Scar, Polar wall face) | PASS with 1 Low | PlacementLint and SpatialAudit run in Studio; see F-1 |
| 2 Thaw feel (shapes, side cracks, shake, step aside) | PASS | see F-3, F-4 (Info) |
| 3 Catch (stand, glance, bolt; control lock) | PASS | CatchEngine.spec 12/0, Jui01 13 passed 1 skipped 0 failed; timing below |
| 4 Pets in the world | NOT VERIFIED VISUALLY | Studio 3D viewport stopped rendering (F-2); structural checks only |
| Plan closure | NONE CLOSED | phone ACs (TRC-03/04) are deferred by the owner; no feature has every AC proven in this batch |

## Part 3 timing (live, client VM sampler, 14.8 fps client)

| Check | Result | Evidence |
| --- | --- | --- |
| Pet stands through the break | PASS | Common sproutling, player 70 studs away: state "breakout", position unchanged (mv 0.0) from 0.07 s to about 1.0 s |
| Glance | PASS | yaw turns 50 degrees at about 1.0 s (first turn over 20 degrees at 1.00 s) |
| Bolt | PASS | state "running" and first movement at 1.27 s (design about 1.15 s plus frame granularity), 27 studs in 4.2 s, then "freezing" |
| Controls locked until the bolt, free right after | PASS | natural Birch block: ControlModule.Enabled false during focus, true 1.196 s after the crack (162b design) |
| Instant QA block gives controls back within 0.3 s | PASS with Info | medium QA block: controls on 0.328 s after focus end (0.398 s after last progress); BOLT_FIND is 0.3 s, the extra 0.03 s is one 68 ms frame at 14.8 fps |

## Findings

- F-1 Low: Polar wall face clumps near the gate may still read as beige patches from the player's eye. Owner call (art direction), not a defect in logic.
- F-2 Medium (tooling, not game): after the Part 3 playtests the Studio 3D viewport rendered nothing in both Play and Edit (only the GUI and the axis gizmo; `screen_capture` of a known world location was blank; no overlay GUI, camera and 13,251 parts present, 60 physics fps). Repro: stop the QA playtest, start Play through the primary MCP, `screen_capture`. Likely the Studio window lost its render surface; needs a Studio restart. Because of it Part 4 could not be judged by eye.
- F-3 Info: a Common sproutling was caught inside the standing beat when the player stood adjacent with boosted dev gear (heater 8 to 12, 720B coins). Decision 162b says a full catch inside the beat needs a ring under 0.25 s, which no shipped rarity, zone and net reaches. Not reproduced with the player far away (pet bolts at 1.27 s). Re-check with normal gear on a normal profile.
- F-4 Info: Reduced Motion proven by logic (`ShakeLogic.wanted`) only; `GuiService.ReducedMotionEnabled` is read-only in a playtest. Also: the heater overlaps the block's near edge on Small; instant (weak) ice completes on a single flick with a high heater (test gear).
- F-5 Info: running specs by hand in Edit through `TestRunner.run` on an ad-hoc folder printed "Requested module experienced an error while loading" for many specs (Achievements.luau line 432 "attempt to call a nil value") and `PetBuilder.spec:21` nil length. The same code loads in Play (server "ready (41 systems)", client "ready (51 controllers)"), so this is a harness context problem, not reproduced in the game. Not investigated further.
- Info: Sanctum default plastic 78 percent warning (LogicLint, pre-existing).

## Part 4 (pets): what was and was not done

- Granted through the QA bus and followed: honey_queen, night_moth, starlight_moth, shieldhorn, pearl_leviathan; all five follow (5 of 5 slots). PetBuilder builds all five in Edit: honey_queen 37 parts, night_moth 33, starlight_moth 38, shieldhorn 32, pearl_leviathan 29 (matches DECISIONS: Leviathan 29, Shieldhorn 32).
- Wings in flight, the Leviathan's closed face and the Shieldhorn frill were not looked at (F-2). Offline evidence only: DECISIONS lists PetAnimAudit AUD-6 for the wings. The live PetAnimAudit in this Edit run reported worst crossing 0.035 of height (amber_beetle) and motion offsets for honey_queen, with no AUD-6 failure line seen; the full output was not captured.

## Not tested

Phone and tablet layouts (deferred), console, Reduced Motion live, Low-effects catch timing, multi-client, a visual verdict for Part 4, a second pass of Part 1 after F-2.

## Next

Restart Studio, then re-run the Part 4 captures (honey_queen and both moths in flight, pearl_leviathan face, shieldhorn) with one visual-review subagent; re-check F-3 with normal gear.
