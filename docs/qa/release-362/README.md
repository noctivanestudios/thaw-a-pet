# R362 · Returning trace hand and follower bounds

**70/70 passed** via server QA runTests in solo Play. Guide 16, Beam 26 and PetAnim 28. [Frame observations, script checksums, timings and bounds](results.json). Existing isolated silent scratch, one fresh dev Mock profile, no owner-place actions. Both 690-source and editor-buffer checks matched the respective serving snapshots. HubLayout, Hub, FollowFormation, FollowerController, SpotlightController, HubGround.spec and Wildlife.spec changed externally between checks. The trace and PetAnimController sources stayed unchanged. No game script errors, audio players or sound sources. ConfigService unavailable in this local fixture, asset 203785492 type mismatch and a Studio assistant camera restoration warning remain in the logs. Restored the default simulator, stopped scratch Play and verified both sessions in Edit.

## First thaw

Walk to FtueQA's target with the starter heater. Send the scoped Studio pointer to guideAim in HUD coordinates. Use guideTouchOffset for the touch dot. The iPhone 7 simulator rendered at 666×374 and produced TouchStarted and TouchEnded. Desktop was 1967×1124. No physical device input. A RenderStepped observer read the actual FtueQA and BeamQA hooks. For geometric checks, add the 58 px GUI inset to the ring Y and project the fitted seam polyline through BeamQA faceToScreen. Distances below are pixels to the nearest segment, with time measured from the first non-heating sample on desktop and TouchEnded on phone.

| Case | Input | Progress after lift | Returning hand | Time | Error |
| --- | --- | --- | --- | ---: | ---: |
| [Desktop initial](r362startD.jpg) | 1217,473 | 4.836% | [1199,494](r362afterD.jpg) | 1.266 s | 0.48 |
| Desktop resumed | 1199,494 | 8.059% | [1178,510](r362afterD2.jpg) | 1.264 s | 0.44 |
| [Phone after screen switch](r362startP.jpg) | 397,192 then 389,194 | 11.283% then 14.507% | [393,142](r362afterP2.jpg) | 1.266 s on second hold | 0.07 |
| [Phone initial on re-entry](r362startP1.jpg) | 409,189 | 4.836% from zero | [404,133](r362afterP1.jpg) | 1.267 s | 0.29 |

[Desktop entry](r362tapD.jpg) succeeded at 835,537. On [phone re-entry](r362tapP1.jpg) the target at 303,131 was close to the avatar's hair and arm. A center ray hit that ice at 16.18 studs and no queried visible avatar part. Nearby rays within 18 pixels intersected the arm, torso and accessory handle. The exact tap opened the right ice. Re-entry had zero melt. The earlier direct screen switch retained the interrupted work.

The initial hand remained until the first melt, about 165 ms after press. The monitor observed one transition frame with positive progress and the hand before the hide update. On resuming, the cue retired at the next frame, approximately 16 ms after contact. No cue returned during sustained heating. Retry text read “Hold and trace the gap” and “Drag from the dot over the gap”. The first screen-switch monitor used the mouse heating flag alone. Its phone touch times are intentionally omitted. Later touch readings additionally watched UserInputService.

Finished first thaw via two BeamQA seam sweeps and followed the first prize using Humanoid MoveTo. On the next block, the [second phone entry](r362tapSecond.jpg) showed [initial guidance](r362startSecond.jpg). At 2.113% progress the [phone retry stayed hidden](r362afterSecond.jpg). On desktop [initial guidance](r362startSecondD.jpg) also retired at 1.726% with [no returning hand](r362afterSecondD.jpg). Both checks observed over 1.7 s after lift. No second catch or chase balance claim.

## ANM-01 live bounds subset

Cloned the actual first Puddlehop follower into the client's Followers folder for the real animator to track. Disabled collisions and queries on the disposable copy. Positioned it at camera depth 20, then at X equal to 20 times the horizontal half-FOV tangent plus 1.45 studs. Kept the camera still. Allowed 0.53 s for ranking and sampled 14 render frames per position. No manual change to the controller's internal scale, slot or visibility. Destroyed and verified removal on each device.

| Case | Phone | Desktop |
| --- | --- | --- |
| Center | tier 2 | tier 2 |
| Edge, scale 1 | tier 0, nearest corner 4.0 px outside | tier 0, 12.3 px outside |
| Same pivot, scale 2.6 | tier 2, 56 corners visible, 20.2 px inside | tier 2, 56 corners visible, 60.4 px inside |
| Shrink to 1 | tier 0 | tier 0 |
| Center at 85, 132 then 20 studs | tiers 1, 0, 2 | tiers 1, 0, 2 |

The sampled part moved in each reactivated tier and stayed still when culled. This is the offscreen resize regression only. Full family video coverage, real 16-player stress, physical mobile performance and later unrelated follower changes are unverified here.
