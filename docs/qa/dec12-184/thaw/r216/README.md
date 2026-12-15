# Shared thaw, net pacing and pet recognition | 2026-12-13

## Keeping the beam on its mark

Changing participant count on Core or Great Ice used to change the value of heat already applied during warm-up. The failing case preserved 80 ms across a factor-of-two change in required work, so a pending spot could double or halve its progress. At 33d3799d the amount pending on each spot scales with the new requirement. Warm-up time, earned progress and deadlines stay intact. Two workers and Twin Beam retained all 54 samples in an independent offline replay.

Studio Edit exposed a separate error on all 510 updates. The state described the line under the beam but omitted the distance along it. A restored client showed 0% on the wrong point instead of 8%, until another input arrived. At d7248161 the server sends the distance, and older payloads can use the last position projected onto the same line. On lift the previous contact clears.

In detached Edit, the real Ice.setThawFactor, helper attach/detach and sendSync ran against an in-memory recorder. Both event types moved from one participant to 16 and back one helper at a time. All 510 updates matched for fresh and reused cursors, before input and after 50 ms of replay. The repro stayed at arc 1.44 and 8%, then reached 13%. The five EventPace tests passed. Lune passed 154 cases across EventPace, CoThaw, CoreIce, GreatIce, TracePath, TraceVariety, Beam and Overheat. No change to the first-pass gates or to required local contact. Actual network timing and drawing in Play still need verification.

## How much does contact loss affect the economy forecast?

At c4d16cab, run `node tools/sim/biome_pacing.mjs 200 1000` or `400 2000`, then repeat with `--perfect-contact`. The standard comparison discounts elapsed time for avoiding misses with Wide Net or Steady. For example, a discounted estimate of 0.955 seconds can be less than the actual 1.074 s minimum continuous hold. The new sensitivity run excludes both discounts and their follower priority. It still applies Catch speed, equipment and the server's soft limit. Both skill types were verified on an active first follower. For actual minimum hold checks use `lune run tools/sim/catch_stack.luau`. No changes to live odds, payouts or catch speed in this comparison.

Median minutes to Sanctuary. Each pair gives standard then continuous contact. Arrivals out of the same seed count were equal in both arms.

| Seeds | Free | With album | Album, Core and merges | Arrivals by 14 h in each group |
| --- | ---: | ---: | ---: | --- |
| 1000-1199 | 555.6 / 556.4 | 533.7 / 535.8 | 433.5 / 441.1 | 200, 200, 200 |
| 2000-2399 | 565.2 / 566.2 | 524.4 / 525.2 | 434.6 / 434.9 | 398, 397, 400 |

86 economy model tests passed. Both medians remain within the 420-570 minute target in every group. This is a seeded simulation. A few simulated players still took longer than 14 hours. Check actual players before treating the tails as representative.

## Flight and stun paths

[Full check](chase.md) from `lune run tools/sim/catch_sim.luau --check` exited 1. Of 12,640 regular chases there were no stuck, obstacle or zone violations. The 11 flyers caught in all 1,320 chases and all 1,320 paired controls. 945 chases included at least one flight, with 1,157 flights, zero landing or arc faults. Kilncoil flew in 92/120 runs and had a median 13.903 stud gap gain. The same focused 30-seed run confirmed this. Cloud Crane is at 60/120. Keep the current baseline separate from r214, where the results differed slightly. Fifteen flight path checks still fail.

A dry-turn braking trial improved four small samples but Cloud Crane fell to 58/120 and 16 checks failed in the full run. Pivot and sharp-bend trials also regressed, including stuck ticks. None shipped. Thirty-four stun path checks fail. Dodging Beluga avoided 86/86 strikes, yet took 54.8 s versus 48.5 s with stun disabled. At 100 seeds per chaser, all 1,200 paired chases ended in catches. The dodge median was 49.9 s against 44.0 s, above the +10% limit. Investigate repeated turns around the owner after a warning. Preserve stun fairness, heading continuity, turn room, terrain and warning checks.

## Six more visual identities

[Newt, lantern, hellbender at 64 px](salamanders-panel.png) | [Views](salamanders-comparison.png) | [Five stars](salamanders-fiveviews.png) | [Measurements](salamanders-summary.json)

At b1fea7b9 Glow Newt curls its tail and carries glowing cheeks, Lantern Salamander has a raised lantern and Gilled Hellbender fans its gills. The evolved newt's eye highlight now follows the slide transition. The evolved hellbender's tail and fin stay joined without crossing the torso. Lantern and Hellbender overlap fell from 0.7443 to 0.7099 on the card, but their three-view average increased from 0.6236 to 0.6257. The number of close pairs stayed at 13. The 37 PetBuilder and PetAnimAudit cases passed including the deliberate chained-tail regression. Studio Edit passed both SalamanderArt and all three EmberSalamanderArt cases.

[Magma Slime, Jarling, Puff Blowfish at 64 px](jar-panel.png) | [Views](jar-comparison.png) | [Five stars](jar-fiveviews.png) | [Measurements](jar-summary.json)

At 102b559b the lava dome, broad jar lip and fanned outer spines reduced pairs above or equal to 0.80 card IoU from 13 to 10. No new pair crossed that threshold in 12,090 pairs across 156 species. All three-view means remained below 0.80. Puff Blowfish vs Cheeky Gopher still overlaps at 0.8026, up from 0.8018. The penguin change was rejected because it introduced a new three-view match with Capling. Each batch checked 936 exports, 36 geometry cases and 294 motion cases. This measures silhouettes, not player recognition.

At 102b559b formatting, lint, types, 607 compiles and Rojo build passed. 25 focused art cases passed offline with one engine skip. All 611 Edit sources and editor buffers matched Rojo. CardProfilesArt checked 36 models. Cnt02 passed 15 engine cases including trade callbacks, skipping one offline source scan. All 12 detached trade previews across the six species at 0 and 5 stars fit, with the farthest corner at 86.1% of the half-frame. All six five-star count badges and no base badges were visible. No live remotes, Play, audio, publishing or new places. Signoffs are unchanged.

## Bear, puffin and grub

[64 px cards](animals-panel.png) | [Multiple views](animals-comparison.png) | [Five stars](animals-fiveviews.png) | [Measurements](animals-summary.json)

At 5647895a Elderbark Bear has distinct forepaws, a dark nose and a wider birch crown. Puffin Scout has a broad striped bill and webbed feet. Wiggle Grub's legs now show below the arched body. Card pairs at or above 0.80 dropped from 10 to 8. Puffin vs Seraph Owl dropped from 0.8181 to 0.7872 and Grub vs Snow Penguin from 0.8036 to 0.7958. Bear vs Snow Penguin remains close at 0.8143. Grub and penguin three-view overlap rose slightly to 0.7304. A larger bear paw popped by 0.086 studs during the 10 Hz stop transition and was discarded. The integrated profiles kept 0 and 5 star bounds and passed 36 geometry and 294 movement checks.

## Silent scratch Play and the first thaw

At 61341783 the local QA flag is read before creating any playback source. It requires Studio, zero PlaceId and GameId, and the ScratchSilence opt-in in ReplicatedFirst. The ordinary owner place returned false, local QA returned true. The isolated character replacement stayed in the disposable fixture. No sound preference or OS setting changed. Offline `lune run tools/sim/silent_session.luau` passed all 32 combinations. The Studio probe covered 62 roles with zero audio sources created.

Both sessions matched 613 source and editor buffers. The existing local QA place used mock profiles. All 110 solo Play cases passed without skips, comprising CatchEngine 13, Ftu01 11, Guide 15, Beam 25, TracePath 37, TraceVariety 4 and EventPace 5. The two AnimalProfilesArt cases passed in Edit with 146 assertions. No game sounds or playing audio, three idle engine sounds, local client groups muted. No runtime errors. Eight expected fixture warnings about re-freezing, three unavailable Studio configuration reads and the [previously recorded](../../../STUDIO-BATCH-B3-2026-12-09.md) asset type mismatch on 203785492 remained. No game asset reference found. QA stopped Play and verified parity. Owner stayed in Edit. No new window, place file or save.

Independent review found a stale cue when another worker burst a layer. With 80 ms of warm-up on line 1, a helper could retain the index and distance on a different, out-of-reach seam of the next layer. The new CoThaw reproduction failed before d96eddbe. Both local and shared advances now clear the index and arc. Only the active burst grants the existing grace. No melt transferred in either case. All 155 focused trace cases passed.

## Aurora Leviathan, Templeback and Halo Unicorn

[64 px cards](legend-panel.png) | [Multiple views](legend-comparison.png) | [Five stars](legend-fiveviews.png) | [Measurements](legend-summary.json)

At 2b9c2e31 the leviathan's flowing ribbon fins, Templeback's eaves and the unicorn's falling mane and tail distinguish three more pairs. Against Amberheart Wyrm, Kiln Tortoise and Dawnmane Qilin respectively, overlap went from 0.8188 to 0.7463, 0.8139 to 0.7593 and 0.8003 to 0.7247. Five pairs remain at 0.80 or above. No new threshold crossings, part increases or bounds changes in this batch. Forge and Sanctum are still close to the 1,250 ceiling at 1,249.20 and 1,249.33.
