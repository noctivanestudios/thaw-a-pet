# CAT-03 through CAT-07 • Studio baseline

13 December 2026 · [Measurements and server diagnostics](results.json) · Serving checkout at 1b2c4277 with preserved CatchLogic edits

The existing silent local 0/0 dev mock started and ended with 673/673 Rojo sources and buffers matched. The only additional scripts were the two local audio guards. Both contexts had zero game audio sources. Play stopped before the next sync. The owner’s window stayed in Edit.

## Studio results

Run `ServerStorage.QA:Invoke("runTests", player.UserId, "<suite>.spec")` in solo Play after the character appears. The unchanged TestRunner returned **144 passed, 3 failed and 2 offline-only skips**.

| Suite | Pass | Fail | Skip |
| --- | ---: | ---: | ---: |
| CatchEngine | 11 | 2 | 0 |
| Catch | 55 | 1 | 0 |
| CatchLag | 8 | 0 | 0 |
| Flight | 47 | 0 | 1 |
| Stun | 6 | 0 | 0 |
| EncounterEngine | 1 | 0 | 0 |
| Encounter | 8 | 0 | 0 |
| Movement | 6 | 0 | 0 |
| RunnerGround | 2 | 0 | 1 |

### CAT-03-AC2 and CAT-04-AC3 • High priority, physical collisions

The built Birch raycast test ran 16 synthetic runners over ten warm-up ticks and 60 measured ticks. Median **0.980 ms**, p95 1.296, maximum 1.349 and mean 1.019 were within 1.6 ms. The assertion `expected 0, got 2` was correct. All 16 starting positions were clear with seed 31. Two independent replays of the fixture in transient test code found the same two hits. No geometry was changed for the measurements.

| Runner | Tick | Collider | Nearest distance to block | Swept sphere hit / segment length |
| --- | ---: | --- | ---: | ---: |
| 8 heavy | 9 | Landmark.Reeds4.Stalk1 | 0.14948 | 1.85334 / 2.19920 |
| 14 trickster | 53 | Dressing.Cluster13.Hero.Trunk | 0.19124 | 0.37672 / 0.77000 |

Reproduce with the 16-runner case in `tests/CatchEngine.spec.luau`. Record each position before and after steering, including hop. Use the existing 0.4-stud cube centered 1.5 studs above the ground, RespectCanCollide true and characters and World.Runners excluded. For each hit, transform the body center into collider space, clamp each component to ±half-size and measure the distance. Both colliders were queryable, collidable rectangular solids. Both distances were below the inscribed sphere radius of 0.2. A ray along the center segment missed both, whereas sweeping that sphere and the test cube separately against each collider hit both. The normal server movement probe uses knee height 1 and excludes runner ground as well. Retest swept movement on this seed without changing the assertion or the world.

### CAT-03 • Two other test failures

- **Leash and zone turn** returned `expected 0, got 2`. Repeat the pure test with Random.new(9), owner starting −6 on X and advancing 1.6 per tick. The runner stayed in bounds, but on steps 53/54 the speed reached 6.992 and 7.332, below half its 15 top speed. Burst rest had 0.2 and 0.1 seconds left and both steps had a hairpin turn. This test has a stricter threshold than the 40% movement floor.
- **Fresh breakout** returned `expected beat: moved 0 ring true, got beat: moved 0 ring false`. In nine reruns preserving the start and sampling loop, two observed zero ring at the assertion (0.46667 and 0.46511 s). Those first observed a positive ring at 0.48341 and 0.49875 s. Every run had zero movement at the assertion, then positive progress by 0.64 s. The 10 Hz server may not yet have applied a beat tick when the loop exits at hold minus 0.05 s, only 0.07 s after the 0.38 s break. Test progress at a known processed beat boundary.

## Remaining scope

The built-world checks passed the fence/block vault and wall refusal, ground, re-freeze positioning, parked fallback, and replication-focus cleanup. The lag suite used its jitter model, with no Studio network preference changes. Flight and RunnerGround each deferred a source scan to Lune. The encounter adapter used a stationary player and scripted checked positions. It verified telegraphing, lockout and post-dodge recovery for all three size actions. No real bystander collision was tested.

The 16 simulated runners measure steering. A 16-player live Catch.tickCost, true network latency, player-paced desktop and phone chases, and camera-visible hit effects remain separate. Logs include intentional re-freeze retries, unavailable local ConfigService reads and an asset-type warning for 203785492.
