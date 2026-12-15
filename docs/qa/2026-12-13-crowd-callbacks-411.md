# SRV-01 / QLT-02 / ANM-01 callback audit

Tested locally against `f72027ca` and `ac737a26` with a follow-up on `2369ffdb` on 2026-12-13. This is an offline client simulation, with neither a Studio connection nor device performance evidence.

| Contract | Result on f72027ca | Evidence |
| --- | --- | --- |
| SRV-01 AC4 | Unit pass, transient allocation issue | 21 targeted tests passed across three specs. Six pens and 84 models after every callback during 16 swaps. Up to 140 live allocations within one callback. |
| QLT-02 AC5 | Stable states pass, transition fails | 20 normal and 0 Low at the next pick. Seven intervening frames with active emitters at 30 Hz. |
| ANM-01 AC5 | Body write caps pass, exhibit turns fail | All PetAnim writes ceased on camera reversal. A separate ExhibitController continued 360 pivots/s behind the camera. |
| SRV-01 AC5, QLT-02 AC5, ANM-01 AC5, LAUNCH-02 | Engine checks open | Need MaxPlayers, real clients and slots, device profiling over the planned route and duration, visual and replication checks. |

## Findings on f72027ca

1. **Medium. Offscreen exhibit work.** Run `lune run tools/sim/crowd_heartbeat.luau --strict`. Start at (70, 8, 110), looking towards −Z. Twelve nearby models behind the camera changed yaw on all 30 render callbacks in each of Normal, Low and Reduced Motion. All measured pivots were over five studs behind the camera plane. Facing the models produced 360 pivots/s, 359 with changed yaw. `ExhibitController.rebuildAnimated` only considered distance, and `animate` used the cached selection without visibility or settings checks. These calls happen outside the PetAnim profiler label.
2. **Medium. Low effects transition.** In the same probe switch Low immediately after a normal selection. Fifteen still-attached models had enabled emitters during the next seven callbacks. Without CurrentCamera, 20 remained enabled (15 attached) after 32 callbacks despite the Low badge flag. `GlintController.start` sampled settings only on its 0.25 s timer and skipped even clearing if the camera was missing. Enabled state is measured, not visible particle count. The strict assertion failed with `Low lag=7 stranded=20 offscreen=1080`.
3. **Low. Swap allocations.** Alternate x from +70 to −70 between pen syncs 16 times. `ExhibitController` built and retired in one iteration over unordered owners. Two runs peaked at 112 and 140 concurrently allocated models. The final 84 drawn remained within budget. No excess rendered frame was observed.

The heartbeat test executes production pen selection, descriptors, sync, stream presence, model registration, GlintController scheduling and ExhibitController animation. It replaces UI and streamed-part lookup in memory, uses fake signals and model/particle objects, simulates all 16 owners with 14 S/S+ slots, and pre-ranks 80 follower candidates via CrowdBudget. The probe counts active full followers (25 normal or 15 Low). The baseline test commit `3878e8fb` requires `--strict` to fail on transitions. The follow-up test makes those checks mandatory.

## ac737a26 follow-up

Replayed the identical strict test at `ac737a26` and repeated with four added transitions. The omitted UI calls remain stubs. Real `PetVisibility` read the controlled camera dimensions and settings. `GuiService.ReducedMotionEnabled` and `SettingsController.shown` were independent fixtures. No gameplay files were edited for this review.

| Check | Baseline | After |
| --- | ---: | ---: |
| Frames with active emitters after Low | 7 | 0 |
| Emitters enabled after 32 camera-less Low frames | 20 | 0 |
| Rear pivots/s per mode | 360 | 0 |
| Facing pivots/s in Normal | 360 | 360 |
| Peak concurrent allocations in 16 switches | 112–140 | 84 |

`lune run tools/sim/crowd_heartbeat.luau` passed. With the galleries in front, each one-frame interruption by camera reversal, camera loss, Low effects or Reduced Motion stopped all cached yaw pivots immediately. Each state stayed suppressed through a rerank. On return, normal glints were available on the first callback and visible turning by callback eight. This verifies all three fixes offline.

**Shared animation cap before 2369ffdb, medium severity.** Run `lune run tools/sim/crowd_heartbeat.luau --shared-cap` on `ac737a26`. The added assertion failed with `24 full-rate poses plus 12 slow slots turning every frame`. At (70, 8, 110) facing +Z, place 25 normal full follower candidates closer than the gallery. The production PetVisibility and PetAnim.rank functions put 24 in the full tier, even assuming 40 parts each. Twelve *different* exhibit models ranked at tier 1 received a PivotTo in every one of the next 30 callbacks. That gives 36 distinct pets with per-frame work at 30 Hz. This is a joint rank-and-pivot simulation. It uses fixed bounds, synthetic follower positions and actual HubLayout pedestal positions, with no competing runners. The two controllers are measured separately, so a Studio check is still needed. Consider sharing the body tier and cadence with exhibit turning, preserving nearby visible yaw. Limit tier 1 turning to 10 Hz and hold tier 0.

## 2369ffdb shared-tier follow-up

`lune run tools/sim/crowd_heartbeat.luau` passed all prior checks with the new tier accessor. The full-rate cap is now mandatory in the default test. Twenty-four body slots plus zero extra full-rate yaw slots replaced the original 36. All twelve slower pets still turned ten times each. Tier 0 and untracked models had no pivots. Restoring tier 2 restored 360/s.

The final phase clears the injected ranking records, attaches PetBuilder Reedling geometry to 84 exhibits and 25 followers, and starts PetAnimController. Both real RenderStepped callbacks run in controller order, with a deterministic clock for rig construction. The test counts both body bulk moves and model pivots, then computes their union per model per frame. After all 109 models registered and prepared, the twelve visible exhibit pets each had 10 pose and 10 yaw writes in 30 callbacks, with 24 distinct pets receiving work every frame. Moving the followers out of view promoted the nearby exhibits. Sixteen pets then received work every frame, including all twelve turning exhibits, each with 30 pose and 30 yaw writes. This preserves yaw in the offline controller path. Actual appearance and timing in Studio remain untested.

**Cadence issue before b00adf37.** Run `lune run tools/sim/crowd_heartbeat.luau --shared-cadence`. The stricter combined-frame check failed with `20 distinct change frames, expected 10`. Both channels run at 10 Hz separately, but the animator uses a per-model stagger and the exhibit uses its independent idle phase. Five and seven of the twelve slow pets in two runs received pose and yaw on different frames. The maximum number of callbacks with either change was 20 per second. Sharing one due-frame decision would hold the combined count to ten. The number of affected slots varies with registration order.

`crowd_cost.luau` also checked the real accessor against every measured body for 125 / 115 pets and passed. Visible normal / Low median and P95 on the host were 8.146 / 11.937 and 2.874 / 4.697 ms. Counts matched the original recurring-species table. StyLua and Selene passed for both probes. Luau analysis exited zero with the same file-watcher warning. During paired harness setup PetBuilder reported `attempt to index nil with 'new'` until the test initialized the Lune Instance binding before loading shared modules.

## Shared callback and variable frame times

On `b00adf37`, `lune run tools/sim/crowd_heartbeat.luau --shared-cadence` passed. The production binding runs both operations from the same animator callback. All twelve slow exhibits used ten distinct frames per second, down from twenty. No separate pose and yaw frames remained. `lune run tools/pet-audit/crowd_cost.luau` repeated the original write counts and tier limits.

The first variable-rate run exposed a remaining defect in the nearby turn timer. Clearing the entire accumulator when it reached 1/30 discarded fractional time and halved the count under 30 Hz jitter. Applying `b8e1e537` and `1bbaff07` together resolved that defect. The table reports the number of yaw writes per nearby model in one second. Jitter at 30 Hz alternates 1/30 minus and plus 1 ms. Jitter at 60 Hz repeats 15, 16 and 19 ms.

| Render schedule | b00adf37 | Both fixes | Longest observed gap after fixes |
| --- | ---: | ---: | ---: |
| 10 Hz | 10 | 10 | 100 ms |
| 30, 60 or 120 Hz | 30 | 30 | 33.33 ms |
| 30 Hz with jitter | 15 | 30 | 34.33 ms |
| 60 Hz with jitter | 21 | 30 | 35.00 ms |
| 31 Hz | 16 | 30 | 64.52 ms |
| 61 Hz | 21 | 30 | 49.18 ms |

`lune run tools/sim/crowd_heartbeat.luau --cadence-matrix` passed on the combined revision with the count and shared-frame assertions enforced. Each profile measured twelve turning exhibits at near and slow tiers. All slow models turned ten times, always paired with a body write on the same callback. The full tier stayed within 24. At a 10 Hz render rate, a 10 Hz slow model necessarily moves on every frame. The 24 limit describes full-tier admission in that case. At 31 and 61 Hz, differing render and target periods produce occasional longer gaps despite the correct one-second total. No on-device smoothness is inferred.

The matrix also withheld all 84 exhibits until after the 25 follower models registered. It fired the real folder listener, with a controlled clock forcing build-budget yields. Preparation took seven callbacks. No unregistered or pending rig received a yaw write. The first turn appeared on callback one or two depending on registration order. All twelve visible turns resumed after preparation. This checks scheduling, not engine timing.

In all fixed-rate profiles, looking up removed all body writes and yaw immediately. Low effects and Reduced Motion independently stopped yaw and retained body animation. The first visible turn after camera return came in 180–300 ms and after restoring normal settings in 17–262 ms. Selection runs periodically, so recovery need not be on the first frame. No stale or permanently idle visible slot was found in these cases. These controlled fixtures omit rendering, real streaming and Roblox device timings. Visual stutter, frame budgets and the planned three-minute Studio route remain unverified.

The combined revision passed StyLua and Selene for the two changed controllers and the heartbeat probe. Luau analysis on src, tests and world passed with the previously recorded file-watcher warning.

## Distance-crossing edge after 1bbaff07, resolved in 00e54767

**Low severity.** `lune run tools/sim/crowd_heartbeat.luau --distance-crossing` failed with `16 of 24 boundary crossings turned without posing`. The test keeps the camera facing +Z at 30 Hz, waits nine frames near a visible turning exhibit, then moves directly out along the view ray to 60.5 studs from that model's rig center for one frame. It repeats 24 times, checking both yaw and batched body moves with the actual controller callbacks.

At that boundary the slot is still within the exhibit visibility check's extra radius. The yaw callback can read the previous full tier before `PetAnimController.update` demotes the same model during that frame. Body animation defers to the 10 Hz stagger, leaving a single unmatched yaw. This is distinct from steady-state cadence and was reproduced without simulating any loss of camera, model or rig. A common current-frame eligibility decision before both writes would prevent it. The diagnostic's exact count can vary with registration order and stagger. Selene's initial `shadowing variable extra` warning was fixed by renaming the local count.

Replaying the same `--distance-crossing` diagnostic with `00e54767` yielded zero turns and zero unmatched writes at 60.5 studs on all 24 crossings. The full `--cadence-matrix` rerun also passed. All eight schedules retained the counts above, including all twelve active visible slots after delayed rig setup. StyLua and Selene passed for the probe and changed exhibit controller. No additional gameplay edits were made in this QA lane.

## Body-animation work

`lune run tools/pet-audit/crowd_cost.luau` loaded the client PetAnimController, actual PetBuilder parts, PetLook scales and twelve recurring species. The probe compressed all drawn slots into one synthetic frustum, then turned the camera away. It supplied 50 followers including silhouettes, 84 exhibits and 16 runners. A bulk-move spy counted actual arrays and body writes for 300 callbacks at a simulated 30 Hz per window after warm-up.

| Mode | Every frame (parts) | 10 Hz | Total parts written | Peak per frame | Lune median / P95 ms |
| --- | ---: | ---: | ---: | ---: | ---: |
| Normal | 24 (672) | 101 | 483,100 | 1,656 | 8.006 / 11.919 |
| Low | 24 (666) | 91 | 453,200 | 1,556 | 3.157 / 4.889 |
| Normal reversed | 0 | 0 | 0 | 0 | 0.008 / 0.528 |
| Low reversed | 0 | 0 | 0 | 0 | 0.013 / 0.676 |

The 960-part limit applies to full-rate slots. The peak column includes staggered slow slots. Both offscreen windows had zero bulk moves from the first frame. Timings include Lune datatype and stub overhead and omit engine physics, rendering, GPU work and the separate exhibit pivots. No inference about Roblox phone frame times is valid. The initial 125-distinct-species fixture reached the original 3,000-callback guard with `rig preparation stalled`. A follow-up `--distinct` run with a raised guard succeeded. Normal prepared all 125 distinct rigs by callback 3,880 and Low prepared all 115 by 3,573. The visible windows had 24 full-rate poses, 101 / 91 slow, 474,400 / 439,500 part writes and 1,666 / 1,506 peak parts respectively. Both reversed cameras had zero writes. On `ac737a26` the twelve-species run repeated all exact part counts from the table, with visible host medians / P95 of 8.472 / 12.291 ms normal and 3.123 / 4.766 ms Low. These are host diagnostics only.

## Other checks

- `lune run tools/sim/run_specs.luau CrowdBudget.spec Players16.spec Qlt02.spec` passed 21, failed 0, skipped 2. The QLT-02 AC2 and AC3 cases require Play with a player.
- `stylua --check` and `selene` on both probes passed. The initial Selene run flagged 17 missing assertion messages. All were added.
- `rojo sourcemap default.project.json --output sourcemap.json --include-non-scripts` passed. Pinned `luau-lsp analyze` on src, tests and world with local definitions and the map exited 0 with `client does not allow didChangeWatchedFiles registration - automatic updating on sourcemap changes disabled`.
- During fixture bring-up the harness reported `attempt to index nil with 'new'` and `wrong number of arguments to 'insert'`. Explicit datatype bindings and connection stubs fixed both.
- No place build, Studio, discovery gate, publishing, account or gameplay changes in this QA lane.