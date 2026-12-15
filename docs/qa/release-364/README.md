# R364 · Matching close-range frames to server decisions

2026-12-13. **Eight grants in eight live chases.** The local screen showed the pet horizontally close while the server reported out of range in 38 of 2,562 qualifying frames. All 38 matched six decisions during elevated movement. Each decision accepted the owner movement, found no compatible runner sample in its rewind window and had a vertical separation above the 6-stud allowance at the current server position. This reproduces a player-facing mismatch. It does not establish a rejected valid same-height contact.

| Trial | Client frames | Server decisions | Within threshold | False near | Sequences | Grant time s |
| --- | ---: | ---: | ---: | ---: | --- | ---: |
| [PRepeat](PRepeat.json) | 388 | 54 | 344 | 0 | — | 6.47 |
| [PMeerkat](PMeerkat.json) | 323 | 43 | 278 | 21 | 86, 87, 88 | 5.40 |
| [PGround](PGround.json) | 389 | 54 | 346 | 0 | — | 6.50 |
| [PRepeat2](PRepeat2.json) | 345 | 47 | 286 | 0 | — | 5.77 |
| [PRepeat3](PRepeat3.json) | 349 | 48 | 288 | 0 | — | 5.83 |
| [PRepeat4](PRepeat4.json) | 388 | 54 | 345 | 0 | — | 6.48 |
| [PRepeat5](PRepeat5.json) | 406 | 57 | 364 | 13 | 363, 364 | 6.78 |
| [KGrub](KGrub.json) | 1301 | 190 | 311 | 4 | 553 | 21.70 |

## Reproduce

Use an unpublished, silent solo Studio dev Mock with the built world. The starting Rojo matched 691 source and editor buffers. PetLogic and three test modules differed from the earlier f72027ca run. [Checksums, counts, warnings and teardown](results.json). On teardown six unrelated files had updated. Refresh matched 691/691, with unchanged runner logic.

1. Use QA setZone Amber, setUpgrade boots 5 and net 3, teleport to (45,4,-750) yaw 0, trigger catchNear with the requested species. This starts an actual moving runner and skips thaw. Start the temporary R364 server observation harness before catchNear. The harness observes the original results and does not change reach, timing or rewards.
2. P uses the Studio iPhone 7 preset at 666 × 374 with Humanoid MoveTo tracking the drawn model every RenderStepped after 40 ms. Request jumps when grounded after 750 ms, spaced by at least 1.12 s. PRepeat cases use Dusty Mole, PGround uses the same pet without jump requests, PMeerkat uses Lookout Meerkat. KGrub uses Wiggle Grub on desktop 1967 × 1124 with camera steering and up to seven two-second virtual W intervals separated by polls. No jump commands. The character was airborne for 111 frames. The field jumping reports FloorMaterial Air.
3. Client rows record raw Pose and its decoded stamp, synchronized time, state, runner part, rendered pivot, local root, LocalTransparencyModifier extrema for drawable parts, Ring and InRange. Server rows include trail record, decision or partial step, validation, current and matched positions, ray ground, adjusted owner, dt and ring. Join within one trial by identical raw pose with server status decision. There are 3,641 exact matches among 3,889 render samples. A screen threshold means horizontal distance below 80% of radius 7.9 for more than 200 ms after breakout. It omits height by design. All 38 false samples had an on-screen model and modifier 0. This cannot rule out geometry occlusion.
4. Repeat the downward query from server root using Catch.flightWorld.ray with its real sight params. Confirm the instance against a direct 11-stud ray excluding the runner folder, characters and runner-ground models with RespectCanCollide. [Ground replays](rays.json) show the extended 22-stud hit where the actual ray missed.

## Findings

- PMeerkat 86 hit Amber Dressing.Cluster32.Hero.Frost at 4.7062, making standing Y 7.7062. At 87 and 88 the roots at 13.3312 and 12.5328 had no floor within 11. Runner Y was 0. At 89 the ground adjustment returned Y 3 and matching resumed.
- PRepeat5 363 and 364 were just above the cutoff at 11.2962 and 11.1565. The ring stayed at 0.48313 through both decisions.
- KGrub 551 hit the collidable Hero.Heap at Y 2.51785. At 553 the owner's root at Y 11.03963 narrowly missed Ground.Base. The same Pose appeared in four close client frames with distances 2.48 to 1.96. The server ring drained from 0.57369 to 0.56213 after 2.58 s outside. This can happen with ordinary forward input near the raised prop. Review visual feedback at terrain boundaries before changing range rules.
- Dusty Mole showed 470 dig-state frames including 440 fully hidden, zero false flags. All 70 dig decisions paused ring advancement and preserved the current value.

## Boundaries

The phone was a preset, the keyboard was virtual and no latency changes were made. No physical device or multiplayer result. No MessageError or game audio objects. Unavailable local ConfigService and asset 203785492 type mismatch warnings persisted. The observer returned all 588 server records, cleared its hooks without conflicts and no runner remained. Studio reset to default viewport. Both existing sessions ended in Edit.
