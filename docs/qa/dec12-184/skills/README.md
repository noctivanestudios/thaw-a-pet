# Follower effects and Spark | 13 December 2026

## Three-session offline probe | R206

Run `lune run tools/sim/skill_cohort.luau`. The actual server Bonuses module starts its loop with three synthetic profiles and a controlled clock. Deferred roster updates run before the next tick. It uses the real species, skill and stat logic. The test replaces remotes, validated positions, the collector, cooldown lookup, huddles and session services.

The stronger aura reached the third player exactly at 20 studs. At 20.01 only the weaker owner was in reach. With neither nearby, both effects ended. Removing a valid position, offering the strongest pet, storing it and removing the other player all removed the corresponding bonus. Sure-foot handed off from Stag to Snow Hare. Wide Net expanded the server attribute and restored the prior radius. Magnet requested exactly one collection at the deadline and none after Store. Two Keen Nose owners received different targets for personal cooldown and reservation. Loss of the validated position, an unthawable target and removing the follower cleared the right markers.

PetMeta, SkillFx and Ovh03 passed 55 checks with two skips. This exercises server integration only. Actual transfer and replication, timing on live peers and three-player visuals still require a muted Studio multiplayer check.

## Rojo follow-up | 251d82aa

Keen Nose ignores personal cooling both when choosing a server target and when displaying it after focus. A second player can still see the same block. A missing or replaced character root invalidates the last verified position until movement supplies a new one. A local probe against the real Movement module with mocked characters passed 200 respawn cycles.

Hearth recomputes on the shared one-second tick and keeps the strongest nearby bonus. The three-player engine check uses explicitly named mock participants, two Hearth strengths and positions at 15, 17 and 25 studs. It checks the 15% cap, the individual 12% and 3% widths and unchanged Heat. Frost and Hearth fixtures refuse bystanders. The three-player run is pending. No live profiles were modified.

Independent review reproduced the target, root and simulator fixes. The owner's Studio Edit matched all 603 script sources and editor drafts after 251d82aa. This verifies sync only.

## Keen nose

Studio r34, muted iPhone 7 emulation with 666 x 374 viewport, standard follow pitch. Howl Wolf selected a real block on the server. The transparent sides were missing from Highlight, so the client now reuses one outline around the rendered ice. It does not change the server hitbox. Distances below are camera distances. The dark paving is a controlled contrast check. At 90 studs the frontal view had another block's chip in the way. The lateral views keep the same range and pitch.

| Studs | Snow | Dark | Arrow height | Edge width in studs |
| --- | --- | --- | --- | --- |
| 20 | [snow](snow-20.jpg) | [dark](dark-20.jpg) | 40 px | 0.035 |
| 50 | [snow](snow-50.jpg) | [dark](dark-50.jpg) | 20 px | 0.075 |
| 90 | [snow](snow-90-side.jpg) | [dark](dark-90-side.jpg) | 17.6 px | 0.14 |
| 150 | [snow](snow-150.jpg) | [dark](dark-150.jpg) | 17.2 px | 0.14 |

The four arrow parts, both outlines and Hearth ring disappear on the first render in [focus](focus-enter.jpg) and return on the first render after [exit](focus-leave.jpg). The [enter](r34-focus-enter.json) and [leave](r34-focus-leave.json) logs include the state before rendering at k=0. Compare [deep](pulse-deep.jpg), [light](pulse-light.jpg) and [Low](keen-low.jpg). The [normal](r34-pulse-normal.json) and [Low](r34-pulse-low.json) samples show that Low stops the bob and pulse. [Hearth](hearth-wide.jpg) is visible on snow. The [original Wolf page](info-wolf.jpg) shows an unrelated clipped Details button.

SkillFx passed 21 of 21 in Play. Full timed follower rotations and multiplayer aura distance are still open. No hardware performance result inferred from the emulator.

## Spark

[Live pick](r34-glint.json) shows a single emitter when re-registering one S model as S+, changing its rate from 0.8 to 1.2. The nearest 20 of 25 were enabled, [Low](r34-glint-low.json) enabled zero and [cleanup](r34-glint-clean.json) left zero. Lune spark_glints.luau checked 40 models and 100 camera reversals with simulated particles retained until cleared. Physical phone frame cost remains open.

[QLT-02 in Studio](r35-Qlt02.json) passed 13 of 13. The original fixture leaked deferred onboarding events after restoring its profile, advancing the cursor from 1 to 6. It now lets the grant hooks finish under the test analytics backend and restores progress and timing attributes. Compare [fresh](r35-fields-before.json) and [after waiting](r35-fields-later.json). The cursor stayed at 1, firstPetAt at zero and both timing attributes absent. Only the collector clock moved. No live player data was used.

## Phone skill rotation at fd9bc253

[Timed lines](r234-skills.md) | [Every attempt](r234-rotations.jsonl) | [Fast taps before fix](r234-taps.json) | [Cloud Crane after a second tap](r234-crane-details.png)

Astra reviewed the 666 by 374 Studio phone captures and rated readability, composition and contrast 4/5 each. There were 19 distinct passing runs of 60.21 seconds or longer with 68,652 visible frames. The first Crane run had 3,613 hidden frames. Repeating the tap confirmed an open and reset race that 33c830f9 addresses. The rotations show followers and stable text. They do not prove the arithmetic of each effect or native device performance.

[Keen nose samples](r234-keen.json) | [Snow 20](r234-snow-twenty.png) | [Snow 150](r234-snow-far.png) | [Dark 90](r234-dark-ninety.png) | [Low](r234-keen-low.png) | [Hearth](r234-hearth.png)

Keen nose remained at least 19 px tall at the four distances. It cleared by the first focus frame, returned within 16 ms, retargeted in 599 ms and cleared on Store within 33 ms. The pink arrow lost contrast in fog and the Hearth ring was faint on snow.

[Magnet log](r234-magnet.json) | [Payout](r234-magnet-pop.png)

Longsnout ran on the real server timer for 721.152 seconds at a distance of 2,290.3 studs. One payment took the mock wallet from 986 to 40,940 coins. The collector had already refilled to 51.12 by the next sample. Sixteen coin dots moved toward the wallet with no toast. Golden Monkey had a timed caption run only. All tests used silent Studio mock sessions.

## Fast tap retest and server integration

[Snow Hare](r235-hare.png) | [Tap timings](r235-taps.json)

At f110e325, 20 of 20 phone taps retained the correct preview for 17 frames, including all seven at 67 to 85 ms. All 10 desktop taps kept the correct Snow Hare or Wolf, including six at 67 to 84 ms. Builds to Pets, filtering 4 to 3 to 1 to 4 and selecting Hare worked. Hare rotated in both 100 and 180 px preview windows. PetsPanel passed 16/16 and HareTortoiseArt 2/2.

At 983b3a2e on three isolated, silent mock clients, PetMetaEngine passed 12/12. The live chase probe reduces one test runner's walk speed to 0.025 studs/s. The owner is positioned at 102.5% of the original radius, then 120%, then back to 102.5% with the followers removed. The real server filled the extra band, held progress through 1.2 seconds out, drained at 0.085/s after 1.5 seconds and excluded the old band after Store. This test does not estimate normal catch duration. The R21 check uses the measured budget. Slick compares actual drift. Hearth tests accepted reports with owners 15 and 19 studs away, then with both out of range, and does not change Heat. The test fixes the probe heater at tier one and rejects a non-fair band to avoid shattering the probe on contact. Magnet confirms one Income transaction with sku magnet and no repeat after immediate refill. Keen nose exercises live reservations, personal ownership, Heat and all rarity tiers.
