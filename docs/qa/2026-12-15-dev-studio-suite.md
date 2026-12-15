# Studio suite, branch dev @ efa4ef4f (thaw-qa.rbxl, PlaceId 0, ScratchSilence=true)

Method: per-spec `QA:Invoke("runTests", 12094198501, "<Name>.spec")` from a server-side loop, three Play sessions (restarts needed after each timeout, because `testsRunning` stays true). Results de-duplicated by full test name (substring collisions such as Ui/AchievementsUi re-run other specs).

## Totals (253 of 256 specs completed)
Passed 2008, failed 17, skipped 173 (skips are "needs Lune/offline runner" or "needs 2+ players"; not verified here).

## Failures (spec > test: first error line)
- EmberSalamanderArt > keeps its raised rudder and flame sail in every finish and evolution: expected true, got false
- GeodeArt > Geode Tortoise keeps a swept crystal fan wider than the shell rim in every coat: expected true, got false
- MoonOwlArt > wide crescent silhouette and both upturned tips move with their wings: expected true, got false
- SalamanderArt > evolved newt eases into a slide and hellbender carries its fin...: expected 0, got 27
- LegendProfilesArt > aurora crests, temple eaves and unicorn plume keep distinct profiles: LegendProfilesArt.spec:7 aurora_leviathan: missing AuroraFin
- Hazard > rev 182: pool and scorched bank burn, rim and secrets are safe: expected 1, got 0
- Heartwood > SCAR-04-AC1 the Overworld set and its target: expected 152, got 165
- Heartwood > Kilncoil never relocks Heartwood for a player stamped at 106 finds: expected true, got false
- Ovh03 > OVH-03-AC3 rev 106 config: expected pale_crown_wyrm nil, got pale_crown_wyrm emergency
- PetMetaEngine > SKL-01-AC3 chase gains/loses Wide net and Steady: PetMetaEngine.spec:576 expected rate 0.35, got 0.34920634920634913 (float tolerance)
- SeamLayout > TRC-04-AC2 layouts: no line crosses...: "birch: face scale 0.53035289, 1 under the metric"
- SeamLayout > TRC-04-AC2 straightened layouts: "birch eased layer 1 ...: seam 1 runs onto itself (segments 2, 4: 0.2194 < 0.225)"
- SecurityFuzz x5 (SAFE-01-AC2 x3, AC3, "requires executed cases"): "name both QA participants in an isolated two-player run" (needs a 2nd player; environment, not a product defect)

## Not completed: CPU time-out, not an infinite hang
`QA:751: Script timeout: exhausted allowed execution time` after about 10 s of non-yielding CPU in one spec; the run never returns and blocks further runs until Play restarts.
- FocusFrame (2 runs, last test marker differs: "rev 115 thin cracks..." then "the nozzle stays LIVE_CLEAR out through a swaying trace...")
- PetBuilder (marker "every fx id adds visible parts"; last log line before it: `PetBuilder parts: min 14 median 30 max 40`)
- SkyKeepClear (marker "5. no aurora pillar stands in the tree or shows in front of it..."; last log line before it: `rev 161h: rollback hid 155 cracks, kept 217, ...`)
The spec's total synchronous time exceeds the limit, so they need `task.wait()` between tests or a split. ExhibitSize, the owner's earlier "hang", passed here; the earlier stall was most likely FocusFrame. Slow but passing: Materials about 20 s, PetAnim about 30 s, World about 40 s.

## Server start (this session)
- W ContentId rbxassetid://203785492: asset type does not match requested type
- W [KillSwitch], [Suspicion], [LiveOps] ConfigService: Failed to load config (expected for PlaceId 0)
- E "Unable to parse settings file for plugin" x9 (Studio environment noise, first session only)

## Audio (0 audible sources verified before every run: 127 Sound/AudioPlayer, Volume 0)
Leak sources, all zeroed by the guard:
- SoundService.Music_music_hub: hub music, volume re-set above 0 repeatedly (34 resets in about 15 s, 151 by the first batch); it plays at Volume 0 under the guard.
- SoundService.Fb_* (about 120 fallback SFX): created at 0, raised once by game or tests on use (e.g. Fb_ui_toast_1, Fb_pet_follow_*, Fb_reveal_*).
- Workspace.<player>.HumanoidRootPart default character sounds (Running, Jumping, Splash, Landing, ...): created at 0.65.
- CoreGui VolumeChangeSound, ShutterSound x2: not playing.
A few seconds pass between Play start and the guard attaching, so a brief leak is possible. ScratchSilence does not cover the music or the character sounds.

## Untested
FocusFrame, PetBuilder and SkyKeepClear; skipped offline/Lune and multi-player specs (TradeEngine 19, Recovery 26, SecurityContract 15, SuspicionEngine 6, SecurityFuzz two-player cases).

State: Play stopped, QA place open in Edit, no source changes.

## Resolutions (branch `fix/studio-suite-1215`)

Root-cause classes: (a) regression from the 2026-12-15 reconcile, (b) stale expectation after a legitimate change, (c) real bug. None is (a): every art failure already fails on the baseline `d7ba83c8`, and the reconcile changed no tested pet geometry, world or logic module behind these specs.

| Failure | Class | Cause | Resolution |
|---|---|---|---|
| EmberSalamanderArt, GeodeArt | b | Five-star forms (AscendedWild, `a3b6fa6f`, 2026-12-14) add head fins / shell forks: 35 and 31 parts at 5 stars | The wild form keeps its 23-part budget; the 5-star form is held to `PetBuilder.MAX_PARTS` (40) |
| MoonOwlArt | b | 5-star covert plumes (`a3b6fa6f`) widen the owl to 7.73; the plume stroke (`bd8175b2`) opens each wing 39 degrees, so the tips sit 0.14 under the head's centre line (0.83 above their own covert) | Width cap 6.5 kept for the wild form, 5-star must be at least as wide; at 5 stars a tip must turn up over its own wing's covert. Owner may want to look at the 5-star stroke |
| LegendProfilesArt | b | AscendedApex (`907b1e80`) retires the "Belly Fluke AuroraFin" ribbon at 5 stars for a rear stream fan | Ribbon checks at 0 stars; at 5 stars: no AuroraFin part, Stream parts behind the body, equal per side (at least 3), peak above the body |
| SalamanderArt | c | The 5-star frill fan makes the evolved newt 1.33x taller (1.31 to 1.75), so its walking bob met the second 10 Hz step of the slide: 27 parts popped | `PetAnim` glow_newt slide ease exponent 2.25 to 2.36 (2.34 to 2.38 pass both forms; 2.32 and 2.40 fail). Motion only, no geometry change |
| Hazard rev 182 | b | Location secrets are shelved for launch (`SecretLogic.ENABLED = false`, `5512f9b3`, pinned by Secrets.spec); no lantern is built | Expect `if SecretLogic.ENABLED then 1 else 0` lanterns |
| Heartwood SCAR-04-AC1 | b | Rev 211 (`9e4f8864`) adds 13 guardians (#157-#169) in chain zones: set 152 to 165, target 107 to 116 | Pins 165 / 116. Owner-visible: the Heartwood unlock now needs 116 finds |
| Heartwood Kilncoil relock | b | Same growth: "stamped at 106" was the old target without Kilncoil | The test derives the target without Kilncoil (115) and checks it is today's minus one |
| Ovh03 OVH-03-AC3 | b | Rev 211 (`e421f490`) gives seven guardians tool talents | Table lists them; tool-talent count 17 to 24 |
| PetMetaEngine SKL-01-AC3 | b | The soft-contact knee moved to 3 s (`f72027ca`) after the test; `fillRate` tapers the boosted rate (0.3492 = taper of 0.35) | The boosted rate is computed through `CatchLogic.fillRate` from the run's inputs (asserted equal to the base rate at x1 and above it when boosted) |
| FocusFrame, PetBuilder, SkyKeepClear timeouts | c (test harness) | Each spec ran 30-40 s without yielding; Studio stops a thread after about 10 s | `tests/Breath.luau`: one frame yield after every 50 ms of work at the start of every test and in the long loops. No check changed |
| SkyKeepClear 1 (hidden behind the timeout) | c | In the engine build the crown's invisible glint volume (AuraCrown) reaches 334.8 out at a corner, past the 320 envelope; visible parts reach 298.9, offline build 317.1 | `HeartwoodLayout.TREE_REACH` 320 to 336, as the layout's own rule says (the envelope follows the tree). Sky effect: clouds and pillars keep clear 16 studs further out; the tree is unchanged |
| SeamLayout TRC-04-AC2 x2 | c, open | `PetLogic.WORLD_SCALE` 1 to 1.5 (`5512f9b3`) grows blocks to the pet outline, so every zone has narrow faces under `Trace.SEAM_METRIC` (birch x 0.443, coral y 0.450, polar x 0.364, ...); real lines come closer than `SEAM_GAP` | Not fixed, test unchanged. Needs an owner decision (below) |
| Silent QA leak | c | The `ScratchSilence` attribute on ReplicatedFirst does not replicate (Studio check: server true, client nil), so the client never went silent | Server (`init.server`) mirrors it as a `ScratchSilence` child in a Studio file place only (PlaceId and GameId 0, IsStudio); the client requires `Effects/SilentSession` before any controller, waits for the load, then holds every Sound/AudioPlayer at Volume 0 (existing, added and raised later). Published places: the guard returns false before touching anything |
| SecurityFuzz x5 | environment | needs a second player | unchanged |

SeamLayout options for the owner: (1) re-derive `SEAM_METRIC` per zone: changes every crack layout and fails TRC-04-AC3 (amber core mythic seed 628535); (2) widen the narrow blocks: 46 species, up to 1.9x volume (large visual change); (3) recommended: a per-block metric, `min(zone metric, block face scale)`, threaded through the five `IceLogic.layout`/thaw call sites (Systems/Ice x3, CoreIce, GreatIce). Changes crack spacing on narrow blocks only, so it is a gameplay change for approval.

## Verification after the fixes
- Offline (`lune run tools/sim/run_specs.luau`): art + Hazard `--dom` 14/0; Heartwood, Ovh03, PetMetaEngine, SeamLayout 29 passed / 2 failed (the two SeamLayout cases, open) / 17 skipped; PetAnim + PetAnimAudit `--dom` 42/0; FocusFrame, PetBuilder, SkyKeepClear `--dom` 64/0, SkyKeepClear again after the reach change 6/0; `tools/sim/silent_session.luau` PASS (32 session cases, client mute holds, published place and no-flag cases untouched).
- `node tools/rbx-check.mjs`: format, lint, types, 715 compiles, Rojo build PASS.
- Studio, thaw-qa.rbxl, test-only spec changes patched into the open QA place (no rebuild), Client volume guard on, 0 playing audible sources: EmberSalamanderArt 3/0, GeodeArt 1/0, MoonOwlArt 1/0, LegendProfilesArt 1/0, Hazard 6/0, Heartwood 17/0, Ovh03 11/0 (3 skipped), PetMetaEngine 9/0 (3 skipped), PetBuilder 29/0 (16.9 s), FocusFrame 29/0 (17.5 s), SkyKeepClear 5/1 (11.9 s; the one failure is check 1, fixed by the source change above).
- Studio re-run pending (source changes, not run in the QA place): SalamanderArt (`PetAnim`), SkyKeepClear check 1 (`HeartwoodLayout`), and the silent session (`SilentSession`, `init.server`, `init.client`) from a fresh QA build. The QA place can keep the `ScratchSilence` attribute; the server now adds the child itself.
