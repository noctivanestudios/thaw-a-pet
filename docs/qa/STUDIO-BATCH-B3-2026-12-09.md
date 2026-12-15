# Studio batch B3: 2026-12-09

Branch integration-10, Studio place "Thaw a Pet!" (Rojo-synced, Studio id 064bdd7d), desktop only (phone and gamepad deferred by owner 2026-12-08). Primary Studio MCP for solo Play (thaw matrix, overheat, OVH-04, sound probe, engine tests); then the QA MCP (`multiplayer_playtest`, 7 clients) for the 2+ player engine test, AUD-01-AC2 and the PSND-01 click-through, because the primary MCP's `require` cannot reach the live client VM. One MCP at a time. Place not saved, nothing published, Studio left in Edit mode. Test data only (NoctivaneDev test profile; multi-client players are the local Player1..Player7 with negative UserIds).
Media: `C:/Noctivane/Sandbox/thaw-a-pet/batch-b3/` (7 screenshots 01-07; screenshot 09 of the brittle zone-7 stroke was taken in the session and not filed).

## Result

| Feature | Result | Missing |
| --- | --- | --- |
| TRC-03 | closed | none (phone and gamepad parts: "phone deferred by owner (2026-12-08)") |
| TRC-04 | closed | none (phone view deferred) |
| TRC-05 | closed | none (AC8 proven in REV160B-161; AC1-AC7 offline) |
| OVH-01 | closed | none (every zone x mode matrix measured; 2+ player engine test run with 3 players) |
| OVH-04 | closed | none (phone deferred) |
| AUD-01 | OPEN | AC1: `comet_whoosh` and `seam_click` have no candidate inside their length band. AC2 only partly provable in Studio (see F-2) |
| PSND-01 | open in the plan only | every AC is proven (AC1, AC2 offline, AC3 steps 1-11 run; F-5 first-click anomaly recorded, not reproduced). `game-plan done` refuses it because its dependency AUD-01 is still todo; close it right after AUD-01 |

Closing note on unit ACs: most unit ACs of TRC-03/04/05 and OVH-01/04 are not named by id in the specs (only TRC-04-AC2..4, OVH-01-AC1/2/6, OVH-04-AC1, PSND-01-AC1/2 are). Their evidence is that the whole related spec suite passed offline (counts below), not a one-to-one AC-tagged test. A reviewer who wants strict AC tagging should add ids to the specs.

## Commands and results

| Command | Result |
| --- | --- |
| `lune run tools/sim/run_specs.luau <Spec>.spec` for TracePath, FocusFrame, Thaw, Seams, SeamLayout, SeamShapes, SideCracks, Beam, ThawFeel, Overheat, PetSounds, Feedback, Aud01 | PASS: 36, 29, 3 (+1 Play-only skip), 6 (+1 skip), 5, 4, 3, 21, 8, 32, 4, 14, 6 passed; 0 failed |
| `QA runTests` OverheatEngine, solo Play, fresh session | PASS: 4 passed, OVH-05-AC1 skipped (needs 2+ players) |
| `QA runTests` OverheatEngine, 3 players | PASS (1 flake, F-1): 5/5 on 4 consecutive runs; the first run failed one test (`no clear row on the face`) |
| `QA runTests` Aud01Engine | PASS: 1 passed |
| Trace sims (`trace_sim --check`, `--overheat`, `--only pipe --check`, `--only shapes`) | PASS, see "Offline sims" |

## TRC-03 and TRC-04 (desktop, honest pace)

Real mouse for the entry click, hold and input-path checks; the honest-pace driver (`step = 0.7 x width / need / 60`, capped 0.1) for traces, because MCP blocking makes real-mouse pacing bursty (see Info I-3).

| AC | Result | Evidence |
| --- | --- | --- |
| TRC-03-AC5 mouse | PASS | honest traces crack Birch and Amber blocks of every size and Core with the server agreeing (no scaled reports; one "too far" reject in an 82 s Core trace); beside the line (58 frames, 119 px per unit) melted 0 and no dwell; on a line ahead of the melt only its spot closes (one spot closed by a 0.134 s click, spec: a spot closes after max(warm-up, need) of contact); slips under 0.25 s keep the warm-up; instant layers (P >= 30, dwell under 1 s) show no dwell bar and open as the beam passes; touch and gamepad: phone deferred by owner (2026-12-08) |
| TRC-03-AC6 visual | PASS (own verdict) | screenshots 02, 03, 04, 06: lines clearly wide and equal on a layer, melted parts narrow and fade and the gap stays visible (03), no dwell bar on an instant layer; gamepad cursor deferred |
| TRC-03-AC9 | PASS | BEAM-MODES: Low, Normal, Overdrive each keep one width and look on and off the seams; a 10 s hold on a seam overheats Normal and Overdrive in zone 2+ by design (rev 149 counts cleared ice as a miss, F-3), so Low ran the full 10 s and Normal and Overdrive 3 s; no fresh seam shows a gap: `paint` samples equal cores on 10 fresh blocks (Birch and Amber, Small to Core, 28-110 samples each, melted 0.000); selector centred at the bottom, three 56 px buttons with 12 px gaps, clear of EXIT and toasts (screenshots 02, 03) |
| TRC-04-AC6 | PASS (own verdict) | thin lines in scale, bends join as one rounded outline (06: zig-zag and the Y-fork), no line touches another or itself on 3-line and 4-line layouts, several layers advance (Birch Titan 2, Core 3), head, hat and glasses fade together (02, 03: the whole head group is a translucent ghost) |

Visual verdict, one reviewer: the visual-review subagent (`screen_capture` type) cannot read image files, so the verdict is mine (QA engineer), not an independent judge. Rubric (1-5, my scores): lines-wide-and-equal 4, melt-fade-and-gaps 4, bend-joins 4, head-fade 3 (the ghost head and arm cover about a quarter of the face on angled desktop views, 02 and 03: known clarity debt, FOL-04), no-dwell-bar-on-instant 5. Screenshot 04 (Large Epic): a solid wooden scaffold prop sits in the foreground and hides half the face (Info I-1).

## OVH-01

Matrix (client harness, honest pace, each zone x each mode, Small block): 21 of 21 overheat times measured against the model (`OverheatLogic` cost curve: free 0.15 s, 2/s to 0.35 s, then 4/s; mode factors Low 0.4, Normal 1, Overdrive 2; capacities by zone; cooldown 4 s) and all fell within +0.1 to +0.2 s of it (report rate and network); bar fill at overheat 0.88-1.00, cut count on the bar equals capacity - 1 in every zone.

| AC | Result | Evidence |
| --- | --- | --- |
| OVH-01-AC3 engine and playtest | PASS | QA `heat` 95 % (9.50 / 10.00) on an Amber Medium, 1 s sweep off the lines: Overheated overheats in 0.26-0.61 s; player attribute `Overheated` set; block attribute `Restored` set, `Progress` 0 and `ReservedBy` 0 (block whole, ring gone); A's Thaw focus ends; `ov` shows `cooldowns=<block>:3.9`; another block entered at once (confirmed 0.68 s after the overheat); the overheated block refused within 4 s and accepted after 5.6 s; zone 1 and brittle blocks keep no meter (OverheatEngine test 2); Coins, prize unchanged (engine test 1) |
| OVH-01-AC4 | PASS | Thermal Recovery 0.4 (`stats`) and an overheat at 34.9 % melt: after 20 s the next begin starts at 13.98 % = 0.400 x 34.95 % (+/- 1 % met); after 61 s a begin starts from whole ice (0); B-first and "without the stat nothing is kept" are covered by OverheatEngine test 1 (passed solo and with 3 players). One earlier run showed 0.08, taken with the stat not yet applied (the `stats` call came before the spawn reset it): see F-4 |
| OVH-01-AC5 | PASS | OverheatEngine test 3 (malformed heat or power refused, a lower client heat never lowers the meter) passed in every run |
| OVH-01-AC7 playtest | PASS | bar eases down while tracing and holds when holding or releasing; fill 0.88-1.00 at overheat; no bar in Birch, brittle or shatter (barVisible false on Birch Small, Medium, Large, Amber Small and Medium at heater 7) and a bar on a fair Amber Large (barVisible true); Core Ice tracer has no meter (OverheatEngine test 5, rev 157) |

## OVH-04 (zone-7 heater, desktop)

| Block (heater 7 furnace) | Band | Observed |
| --- | --- | --- |
| Birch Small (P 1000) | shatter | first press cracks at 0.03 s, no bar |
| Birch Medium (P 333) | brittle | lines close whole at the first stroke, press 0.15 s, no bar |
| Birch Large (P 100) | brittle | 2 layers, one layer per stroke set, no bar |
| Amber Small (P 333), Medium (P 111) | brittle | line 1 closed by one press of 0.35 s (melted 1.00), lines 2 and 3 untouched and closed by one stroke each (1.2 s and 0.26 s), focus ends whole; no bar |
| Amber Large (P 33) | fair | normal melt (21.5 s), bar shown |

OVH-04-AC2: OverheatEngine test 2 (band follows the server's Heat) passed in every run; Overheat.spec 32 passed. AC3 reveal and catch unchanged: Reveal gui opens after each crack in the matrix. Visual (own verdict): screenshot 09, taken in the session but not filed (brittle Amber Medium after one press): one closed line, two untouched lines, no overheat bar, clear readable result. The "punchy break" of a shatter crack was not judged by eye (a crack ends the focus within 0.03 s; no sound listened to).

## AUD-01

| AC | Result | Evidence |
| --- | --- | --- |
| AUD-01-AC1 | FAIL | probe in Play: all 62 roles load; 54 verified roles match their bank length; of the 8 unverified roles `comet_whoosh` (5.440 s, band 1.5-3.5) and `seam_click` (2.837 s and alt 2.731 s, band 0.05-1.5) have no candidate in band. All five `music_event` candidates load and are in band (123.994 s to 324.960 s). Details in `docs/ASSET_LOG.md` "AUD-01 probe in Play, Studio batch B3" |
| AUD-01-AC2 | PARTIAL | Studio local test players have negative UserIds and `BeamSyncLogic.read` drops `userId <= 0`, so in a Studio multi-client test the other beams are never drawn or heard (F-2). The relay itself works: client-1 received 6 distinct other players' beams at about 45 beams/s. With 7 test beams published through `BeamRelay.publish` under positive ids on client-1's block while it traced: `OtherBeamsController.state()` shows 7 others, exactly 3 heard, all at 0.055, 7 rigs; own sizzle 0.056-0.170 (own loop live). "Drawn" stays false for those fakes (no character, no heater tip), so the beam tip-to-spot drawing is not verified in Studio; offline `Aud01.spec` (6 passed: 10 beams -> 9 drawn, 3 heard at 25 %) covers it |

## PSND-01-AC3 (QA MCP, client-1, real clicks through `simulate_mouse_input`, `FeedbackController.log`)

| Step | Result | Evidence |
| --- | --- | --- |
| 1 Follow from the Pets detail | PASS | one `pet_follow` heard (plus ui_tap x2); a first Follow of the session logged only ui_tap although the pet followed (F-5) |
| 2 card follow toggle | PASS | one `pet_follow` heard |
| 3 quick-follow swap (slots full) | PASS | one `pet_follow` heard, `pet_store` muted |
| 4 Follow them (Pond Pals) | PASS | one `pet_follow` heard for the set, replaced follower's `pet_store` muted |
| 5 Unfollow from a strip tile | PASS | one `pet_store` heard |
| 6 Put on Base from the detail and the pedestal | PASS | detail: one `pet_show` heard (+ one muted for the delayed effect). The world pedestal has no place prompt of its own in this build (only BuySlot, ShopPrompt and collect pads, ExhibitController); its placement is the same server `exhibit place` action: remove then place on slot 1 gave `pet_unshow` then one unmuted `pet_show` (QA run, Play via QA MCP) |
| 7 Show best | PASS | one `pet_show` heard |
| 8 Put on base (Tide Pool) | PASS | one `pet_show` heard for the set |
| 9 no pet voices | PASS | five taps on the detail preview and 122 s standing with 3 followers: log shows only `ui_toast`; `SoundService.SFX` has no PetVoices, no Sound named *voice*, no PetVoiceController. Runner bolt (`catchNear` in Amber): `chase_start`, one unmuted `runner_bolt`, `catch_lock`, `catch_tick`, `runner_refreeze`, only Fb_* cue sounds playing (SFX/UI groups). Catch reveal (a caught otter): `catch_tick` x3, `catch_success`, `reveal_world`, `title_unlock`, `reveal_build`, `reveal_new`, `ui_toast`; playing sounds were Fb_catch_pop, Fb_reveal_build/new/t2, Fb_title_unlock, Fb_chase_start only: no pet voice |
| 10 mixing | PASS | SFX 50 %: group volume 0.5; SFX 0 %: group volume 0 and the `pet_follow` Sound (vol 0.40) sits in group SFX, so it is silent |
| 11 console | PASS | no error or warning from FeedbackController, FeedbackAudio, Exhibit or Bonuses in the client and server logs of the 7-client session |

## Console

Primary Play: only the pre-existing `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type` x3 at startup (Info I-2), plus `AssistantCommand` stack traces that come from the Studio Assistant plugin's own command script, not the game. Multi-client session: no errors captured on server or clients.

## Findings

| ID | Severity | Finding | Repro |
| --- | --- | --- | --- |
| F-1 | Low | `OverheatEngine.spec` test "OVH-01-AC3 / OVH-04-AC2 engine: no meter in zone 1 or on brittle ice" can fail with `tests/OverheatEngine.spec.luau:146: no clear row on the face` (`offRow` finds no row clear of every line's corridor when a random layout is dense). 1 failure in 6 runs with 3 players; solo and 4 further runs passed | Play with 3 players, `QA:Invoke("runTests", id, "OverheatEngine")` repeatedly |
| F-2 | Low (test limit, not a game defect) | Studio local-test players have negative UserIds; `BeamSyncLogic.read` requires `userId > 0`, so the AUD-01 checklist step 3 ("P2 and P3 thaw blocks near P1 ... `OtherBeamsController.state()`") shows no other beams in Studio Test > Clients and Servers. Real players are unaffected. Use `BeamRelay.publish` with positive fake ids (done here) or update the checklist | 3 clients, trace on clients 2 and 3, read `state()` on client 1: empty while `BeamSync` events arrive |
| F-3 | Info | `docs/notes/BEAM-MODES.md` step 1 (10 s on a seam) predates rev 149 and overheats Normal and Overdrive in zone 2+ (cleared ice counts as a miss); checklist wording only | hold the beam 10 s on a cleared seam in Amber, Normal |
| F-4 | Info | QA `stats` set before a block spawn is not applied to the next begin (the first recovery run showed 0.08 instead of 0.4); set it after the spawn | `stats|recovery=0.4`, spawn, overheat, return after 20 s |
| F-5 | Low | The first Follow click of a fresh multi-client profile (Pets detail, Acorn Squeak) logged no `pet_follow` although the pet followed; the same click on later pets logged one. Not reproduced on 3 further Follow clicks | fresh profile, open Pets, select the first card, press Follow, read `FeedbackController.log()` |
| F-6 | Medium | AUD-01-AC1: `comet_whoosh` and `seam_click` have no candidate inside their length band (see AUD-01) | Play probe of 9114428748, 9114619224 and alternates |
| I-1 | Info | A solid wooden scaffold prop stands in the foreground of the focus view of a Large block in Amber and hides half the face | enter an Amber Large block from the scaffold side (screenshot 04) |
| I-2 | Info | startup warning `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type` x3 | Play, read the output |
| I-3 | Info | real-mouse pacing through the MCP is bursty (frames stall during a call); honest-pace results come from the frame driver | n/a |
| I-4 | Info | overheat times measured 0.1-0.2 s later than the model (report rate and network) | the matrix |
| I-6 | Info | the world pedestal has no place prompt of its own; the checklist's "from a world pedestal" is the same server action as the Pets detail Base | read ExhibitController prompts |
| I-5 | Info | unidentified round white sphere near the heater tip in screenshot 07 | screenshot 07 |

## Untested areas

AUD-01-AC2 beam drawing (tip to spot) for other players in a live multi-client Studio run; a listening check of any sound (no audio output in the QA run); phone, tablet and gamepad (deferred); forced all-lines layouts (`SeamShapes.force`, QA MCP only).

## Offline sims

`lune run tools/sim/trace_sim.luau --check`: PASS every gate (pipe honest 31/120 overheat with 0 without the bar at 90 % first; 0 server holds; divergent client held 15/60; untaken reports 549 dropped, 506 re-syncs, client melt above the server's by 0.0000 on 50 settled runs). `--overheat` and `--only pipe --check`: same pipeline gates PASS. `--only shapes`: cluster:square small to core within target +-15 % (active medians 6.25, 10.42, 14.33, 18.53, 24.34 s), exit 0.
