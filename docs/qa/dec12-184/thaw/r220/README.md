# First guidance, animal recognition and the start of a loop

## Card comparisons

The [64 px cards](panel.png) put the previous pair on the left, the revised pair on the right. See the [multi-angle comparison](comparison.png), [five views](fiveviews.png) and [measurements](summary.json). Assets from 6dc06ab0 were integrated at 5d931685. On the 156-species roster, 1 of 12,090 card silhouette pairs still scored at least 0.80, down from 5. Elderbark Bear and Snow Penguin still score 0.81427. No part counts increased. A low silhouette overlap alone cannot establish that someone recognizes the species.

| Pair | Card before | Card after |
|---|---:|---:|
| Shardling and Polar Cub | 0.80709 | 0.77606 |
| Dream Tapir and Rollshell | 0.80544 | 0.75527 |
| Midnight Puma and Dambuilder | 0.80394 | 0.77329 |
| Cheeky Gopher and Puff Blowfish | 0.80263 | 0.78814 |

The puma lifts the tip of its tail, Shardling has a wider split crest and the gopher has fuller cheeks. Gopher versus Blowfish worsened from 0.6249 to 0.6365 across three views. The tapir change moves dream bubbles, so the next recognition review discounts floating effects. At 5d931685 the focused offline art and ice run passed 28 with the Studio-only case skipped. PetAnimAudit and PetBuilder passed all 37. At 4c1493b8 Studio passed ForestProfilesArt and 15 Cnt02 cases, skipping the offline-only case.

## Guide in the existing local Studio fixture

At 2b9c2e31 Astra used a mock profile with Heat 10, QA positioning and BeamQA, at 1967 x 1124. These captures are 1890 x 1080. [Before the tap](r231-click.png), [in focus](r231-focus.png), [first melt](r231-post-melt.png). The first eligible point projected to (1451.466, 658.046). After allowing for the 58 px inset the centre of the ring was (1451, 658), an error of 0.47 px. The emoji fingertip sits about 5 px below that centre, inside the ring. Error on retarget was 1.11 px. The first line gained 3.8% and the next stayed at zero. These are scripted inputs. A physical phone still needs a check.

The old click text lasted one focus frame twice. At 0bda2a7e the existing HUD mode callback retires the prompt as focus starts. At 4c1493b8, 615/615 sources and editor buffers matched in each window. On two separate entries neither text nor hand appeared at entry or in frames 1-4. Sync was at 69 and 71 ms, guide at 82 and 84 ms, first melt at 167 ms, hand and chip gone at 183 ms. No obsolete click frame.

At 2b9c2e31 CoThaw, EventPace, OverheatEngine, CoThawEngine, LegendProfilesArt and Cnt02 passed 43 with three multiplayer and one offline case skipped. No game audio or runtime errors. Studio logged asset type mismatch 203785492, camera resets and local configuration warnings. The owner stayed in Edit.

## Why chases can look circular

Run `lune run tools/sim/catch_sim.luau --twist stun --windows --focus howl_wolf --runs 20`. These probes intentionally retain failing path checks. The paired run without the twist uses the same seeds. The first loop means a full turn in accumulated heading measured by the existing validator. A warning is 0.7 s. The post-tell window is one second after that warning, independent of hit rewind and strike cancellation.

| Species, leading bot | Loop with stun | Without | Before first warning | During warning | Post-tell 1 s | Later |
|---|---:|---:|---:|---:|---:|---:|
| Bellows Beetle | 16/20 | 7 | 0 | 4 | 0 | 12 |
| Howl Wolf | 19/20 | 8 | 0 | 13 | 0 | 6 |
| Beluga | 20/20 | 15 | 0 | 10 | 0 | 10 |

Howl Wolf with and without diagnostic output produces identical rows and failures after stripping only the diagnostic lines. A conflicting cover/stun request now exits with an explicit error. A simple backward step was discarded. It took the beetle from 16 to 7 looping chases, but all 48 strikes missed a straight pursuer. The normal pass conditions remain in place.

## Reading the species without particles

At 16fcd9c9 and 018640ee the Golden Monkey, Arctic Fox Kit and Gorge Possum have distinct tails and ears. Cinder Griffin has a hooked beak and a different wing shape. The monkey retains its original arm pose after a five-star movement check exposed a jerk. See [the full roster](identity-indexed-final.png), [similar animals](identity-focus-final.png), [before and after](identity-panel.png), [multiple angles](identity-comparison.png) and [measurements](identity-summary.json). The audit covered 48 models and 392 movement cases. The one remaining 0.80 pair is unchanged.

## Play evidence

* [Twelve thaw cases and two assisted natural chases](r232-report.md) at 4c1493b8. [Desktop Birch](r232-dbs-break.png), [desktop Amber](r232-dam-ready.png), [phone before](r232-pbs-ready.png), [phone after](r232-pbs-break.png), [phone brittle](r232-pam-ready.png), [phone large](r232-pbl-ready.png), [fair reveal](r232-pal-reveal.png), [Birch catch](r232-catch-birch.png) and [Amber catch](r232-catch-amber.png). The independent Astra review rated readability, composition and contrast 4/5 on both. Background labels overlap on desktop and meter subdivisions are faint on phone.
* [Tree regression and Low control](r234-stance-low.md) at fd9bc253. A custom spawn first exposed a stance behind a tree. Predicting head sight before stepping kept both rays clear at the reproduction site and allowed the first sample to break the ice. The nearest natural target also worked. A deliberate miss in Low raised heat on desktop and simulated phone without melting the ice.
* [First three-player pass](r233-multiplayer.md) at e92f7acf. All 38 assertions passed but a separate state check caught two mock profiles retaining co-thaw rewards. A later solo run found a separate grant in the collection-full retry test. Changes 395675fc and c277dc68 restore reward fields after deferred work, and add checks for a rejected movement and server progress when the displayed meter is inflated. Offline, 46 passed with 16 engine skips and the build passed on 612 files. Repeat Play before signing off.

## Hares and tortoises at 589d00e9

[Pairs on cards](hare-panel.png) | [Eight angles](hare-comparison.png) | [Five stars](hare-fiveviews.png) | [156 labels](hare-indexed-final.png) | [Report](hare-summary.json)

Snow Hare folds its forepaws under its chin. Moon Rabbit shows gold ear accents and a crescent from the side. Pair overlap fell from 0.695 to 0.613. Pebbleback crouches under river stones. Fungus Tortoise raises its head and carries spaced mushrooms. Colour separation increased from 0.180 to 0.205 while silhouette overlap increased from 0.749 to 0.775. No new pair crossed 0.80. The isolated review covered 48 models and 392 movement cases. Snow Hare added four parts. At five stars the original 0.024 stud separation at the Pebbleback tail was restored.

## Multiplayer retest at 983b3a2e

Muted Studio scratch group with three idle mock accounts. OverheatEngine passed 8/8 including a same-seed comparison between honest and exaggerated client values, the server movement budget, the untouched roll after a legal Shatter, and two distinct three-tracer overheat scenarios. The helper used a six-error limit and the reserver used five. Helper failure preserved the third tracer's work, prevented re-entry on that block for four seconds and allowed a different block. On that fresh block the reserver overheated with both helpers active and a new reservation started from zero. Three Core tracers requested different power modes. All three used Normal and recorded partial credit only after accepted contact.

Ice02 passed twice at 10/10. CoThawEngine initially failed one Grotto Titan assertion, then passed 2/2. No observed 450 ms profile drift after the reward rollback fixes. The unlocated intermittent failure remains open. CatchEngine timed out and has no pass result. The r236 offline run passed 110 checks, skipping 20 Studio cases. Formatting, lint, type analysis, compilation of 613 files and Rojo build passed.

The 30-run per cell paired stun simulation at 0ba7a270 passed the catch and dodge checks across eight species, but still failed 22 path rows. Both Beluga dodge bots escaped all 174 strikes. A wider pivot experiment regressed Beluga catch fairness and was discarded. CAT-03 stays open.

## Four additional animal profiles

- At d0218e21 Dambuilder Beaver has a broad paddle and separate incisors. Dusty Mole spreads its digging claws. At 64 px the Beaver and Ripple Otter silhouette IoU fell from 0.714 to 0.687 at base and 0.701 to 0.643 at five stars. Mole and Coal Piglet went from 0.791 to 0.739 and 0.734 to 0.664. Beaver and Mole rose from 0.657 to 0.756, with greater colour separation. No exposed tail joint remains in the five-star motion check. [Before and after](mammal-comparison.png), [poses](mammal-fiveviews.png), [64 px](mammal-panel.png), [five stars](mammal-panel5.png), [nearest](mammal-nearest.png), [data](mammal-summary.json). Studio also verified square camera fit on the [trade panel](../../core/r237-report.md).
- At a03fba72 Longsnout Aardvark has a downward muzzle and pronounced ears. Quarry Shrew has a lifted nose, whiskers and a curved tail. Longsnout and Rollshell went from 0.795 to 0.770 and 0.724 to 0.698 at five stars. Shrew and Rollshell dropped from 0.739 to 0.720. Shrew and Scaleroll increased from 0.661 to 0.706 on the card, although three-view overlap decreased from 0.609 to 0.601. [Before and after](quarry-comparison.png), [poses](quarry-fiveviews.png), [64 px](quarry-panel.png), [five stars](quarry-panel5.png), [data](quarry-summary.json).
- Both passes covered 12,090 pairs at each stage, 24 geometry fixtures and 196 motion checks per pass. No new pairs reach 0.80. [Remaining pairs](quarry-above.png) are Elderbark Bear and Snow Penguin at base, then Magma and Crowned Slimes, Forge Golem Pup and Polar Cub, and Polar Cub and Shardling at five stars. Their colours and details still read separately. These are card comparisons, not player recognition measurements.

## Pursuit checks

The full r232 run at 0ba7a270 failed 15 flight path checks and 22 stun path checks. The separate 13 CatchEngine checks passed in [R236](../../core/r236-report.md). Experiments increasing turn memory, forcing tighter hairpins and forcing counterturns still produced loops on Moon Maid and sometimes made runners hug the edge. Those experiments stayed in the isolated benchmark worktree.

## Crowned Slime at bfd45ec9

On a 64 px card, the old crown lost its raised tips against the five-star band. The side spires and middle diamond now stand above two lower points. Only Crowned Slime changed. Its part count and evolution scaling are unchanged. See the [paired thumbnails](crown-pair.png), [before and after](crown-comparison.png), [five views](crown-fiveviews.png), [base neighbours](crown-panel.png), [five-star neighbours](crown-panel5.png) and [measurements](crown-summary.json).

Across 12,090 pairs per stage no new pair reaches 0.80. Magma and Crowned went from 0.791 to 0.753 at base and from 0.836 to 0.784 at five stars. Three-view overlap dropped from 0.756 to 0.708. Across all 155 Crowned pairs mean card overlap increased from 0.490 to 0.504 and from 0.470 to 0.480 respectively. The targeted improvement is the readable crown. The checks cover 24 geometry and 196 animation cases. Studio passed CrownedSlimeArt for all looks at both stages and 15 Cnt02 checks including trade preview. One Cnt02 source check runs offline.

## Eclipse Owlbear at f5b82293

The two ear tufts now separate above the eyes. Pale feather discs and a wider curved beak distinguish the face from Forge Golem Pup. In the [card comparison](owlbear-pair.png) each row shows the old pair on the left and the new pair on the right. [Detail](owlbear-detail.png) | [0 stars](owlbear-comparison.png) | [5 stars](owlbear-fiveviews.png) | [Measurements](owlbear-summary.json) | [Removed contacts](owlbear-sat.json)

On 64 px cards the pair overlap moved from 0.792 to 0.776 at base and from 0.772 to 0.745 at five stars. The mean among the other 155 species rose slightly at base (0.540 to 0.541) and fell at five stars (0.537 to 0.536). The six colors retain 27 parts and the same bounds to 0.000002 studs. The static intersection comparison found no new contacts involving the modified parts and removed ear to ear and both ear to shoulder intersections at five stars. The motion pass covered 196 cases across the two stages.

Integration R281 passed 59 of 59 offline checks with EclipseOwlbearArt, CrownedSlimeArt, Cnt02, PetBuilder, PetAnimAudit and IceSilhouette. The audit's chained kitsune warning is a deliberate negative fixture. Format, lint, types, 621 compiles and Rojo build passed. The three changed files matched the serving worktree.

## Studio sessions R245 through R247

* [R245 Owlbear](r245-report.md) | [cards](r245-cards.png). At f5b82293 both editors matched 625 source and buffer hashes. Direct native builds at 0 and 5 stars each passed 330 motion frames. PetAnim originally timed out during fixture creation and the next run was blocked. f18739aa allows a cooperative yield between fixtures, outside timed motion. A fresh Play passed PetAnim 27/27 immediately followed by EclipseOwlbearArt 1/1 with no stale lock. The offline suite passed 27/27 too.
* [R246 live and generated shapes](r246-report.md) | [65.3% release](r246-partial.png) | [after resuming](r246-closed.png) | [Amber miss](r246-miss.png). On 12 Small blocks in seven zones all 17 outlines across 15 kinds closed. Low effects kept 7 of 13 side cracks. A 36-frame hold inside the outline produced overheat and no melt. Above the face two background labels overlap. All 19 generated shapes passed the separate join and replay check.
* [R247 Cub and Coral shell](r247-report.md) | [outer](r247-shell.png) | [inner](r247-inner.png). ae95df02 matched 626 source and buffer hashes per editor. The additional live Butterfly, Spark and Moon bring ordinary coverage to 18 kinds across eight zones. The live Coral shell opened only after both outer seams, and the inner still had one open sample at 99.57%. Overheat 36/36. Parasol was checked only with a seeded layout. Scripted input, no real mouse, mobile or live Reduced Motion signoff.

## Polar Bear Cub and the final two high-overlap pairs

The [cub comparison](cub-pair.png) and [views](cub-fiveviews.png) show separated ears and a raised striped scarf. In [Studio](r247-cub.png) the raised end can read as a striped tail at small size. The [measurements](cub-summary.json) cover 12 color and stage combinations each for the Cub and Shardling. The separate [contact comparison](cub-sat.json) compares the Cub before and after. With Shardling, 64 px overlap moved from 0.77606 to 0.74930 at base and 0.82117 to 0.79704 at five stars. Integration R293 passed 60 offline tests. Studio passed PolarCubArt, all 15 engine Cnt02 cases and 330 motion frames at each stage. The source-only Cnt02 case ran offline.

At 4d0828ac [Snow Penguin and Forge Golem Pup](penguin-pair.png) have a wider foot stance and folded ears respectively. Snow Penguin vs Elderbark Bear at base moved from 0.81427 to 0.76180. Forge Golem Pup vs Polar Bear Cub at five stars moved from 0.81672 to 0.79217. [Side views](penguin-fiveviews.png) | [measurements](penguin-summary.json) | [contacts](penguin-sat.json). The pass removed two ear contacts with the eye frame. R297 passed 61 offline tests including ForgePenguinArt, Cnt02, PetBuilder, IceSilhouette and PetAnimAudit. Formatting, lint, types, compilation of 623 files and Rojo build passed.

At 4d0828ac comparing all 12,090 pairs per stage at this one 64 px angle gave maximum overlap 0.79796 and 0.79924 respectively. Color, facial expression and recognizability still require inspection, particularly both light stags and the two gray golems. These are offline renders.

## Chase and trace gates still open

67567130 tests a straight pass through the three-stud bearing exclusion zone and a real revolution, and checks tell duration at four start ticks. The previous floating-point edge could add one tick to a 0.7 second tell. The ground-only diagnostic measures 30,720 steps, with 256 turns above 90 degrees and none above 165. In a separate flight run with cover, windows, moon_maid and 30 runs per chaser, 89 of 120 chases had a first loop. 66 started and ended that step on the ground in normal run. No landing or arc faults in 140 flights. The stun simulation still fails 22 path checks. Neither experimental steering nor experimental extra sweep heat entered the game. On 1,176 nominal strokes a 22% sweep boost increased the number with only slivers left to 206 mouse and 187 touch. Every open spot still needs local heat.

## Background labels and collection R248

[Report](r248-report.md) | [before](r246-miss.png) | [focus](r248-miss.png) | [streaming](r248-inserted.png) | [second target](r248-second.png) | [exit](r248-exit.png) | [inventory](r248-inventory.png). At 66093a32 BandClear retains its existing per-player registry, and also hides inventory chips on other blocks during focus. The selected block follows the normal framing rules. 98/98 background chips hidden initially, 109/109 after streaming, 111/111 on the follow-up and zero after exit. R299 Beam and FocusFrame passed 54 offline tests. BandClear initially failed to load because the offline runner has no StarterPlayer. Its Studio-only services now load after checking the environment. R302 Beam passed 25 and skipped the engine fixture. Studio passed BandClear, ForgePenguinArt and the 15 applicable Cnt02 cases. 1,320 native frames across both animals and both stages had no shape errors. The Studio console still has the mock configuration and asset 203785492 warnings.

## Recognition in mixed inventories

At c48e09f5 [Gildhorn Stag and Cobble Golem](stag-pair.png) distinguish themselves through wider legs and splayed ears on the stag and a taller smiling face above a shorter torso on the golem. 64 px overlap with Silverbirch fell from 0.721 to 0.692, and with Ironclad from 0.760 to 0.723. [Five views](stag-fiveviews.png) | [metrics](stag-summary.json). 63 tests passed in R303, all 628 scripts and buffers matched in both editors.

At a5856ae0 [Myco Basilisk and Lantern Salamander](grotto-pair.png) use a tall spotted crest and a bright eye mask. [Contours](grotto-overlay.png) | [palette variants](grotto-variants.png) | [metrics](grotto-summary.json). The Myco versus Glow Newt five-star silhouettes moved closer (0.709 to 0.725), though color separation improved. The salamander vs Gilled Hellbender improved on both measures. R307 passed 65 offline tests. Both revisions passed format, lint, types, compilation and Rojo build.

[0 stars](catalog-base.png) | [5 stars](catalog-max.png) | [index](catalog-index.json) | [render verification](catalog-verified.json) | [numeric comparison](mixed.json). The sheets use 312 fresh normal color renders from 0427dedb, equivalent to integration a5856ae0. Color comparisons use RGB differences over the combined silhouette on #4A7FA8. An extra grayscale ranking averages each 4 by 4 area to reduce the impact of tiny accents. The alpha masks here include translucent details according to their actual alpha, which can change the score compared with solid geometry passes.

Run tools/pet-audit/card_pairs.py with the Creative Python interpreter, a matching successful species export, --base and --maxed pointing at the respective renders directories, and --limit 12. R311 found zero exact matches and zero pairs at or above 0.80 overlap within each stage. Between stages, seven of 24,180 different-species pairs reached 0.80. Same-species evolution comparisons are separate. Inspect color and anatomy before choosing changes. The separate test_card_pairs.py suite passed 3/3 including group membership and input validation. These numbers describe a single camera and background.
