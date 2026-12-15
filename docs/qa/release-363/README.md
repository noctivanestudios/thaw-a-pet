# R363 · Comet claim and follower wake

2026-12-13. Serving f72027ca, existing silent scratch only, desktop 1967 × 1124, 0/0 dev Mock. 691/691 source and editor hashes matched before and after, with only the two mute guards extra. Play stopped with both Studios in Edit. No new windows, account actions or device changes. [Results and frame records](results.json).

| Check | Result | Evidence |
| --- | --- | --- |
| Studio QA runTests | 84 passed, 0 failed, 1 source-only skip | Soc02 15, GreatIceEngine 2, Catch 59, CompanionWake 2, Companion 4 and EventGate 2. |
| EventGate offline | 3/3 passed | `lune run tools/sim/run_specs.luau EventGate.spec` included RV158-AC3, which needs source access. |
| Comet | One claim and one grant | [Focus](r363comet.jpg), [second layer](r363layer2.jpg), [live chase](r363chase.jpg), [after grant](r363reveal.jpg). |
| Follower release | Three species passed from both sitting and sleeping | [Initial](r363idle.jpg), [sit](r363sit.jpg), [sleep indicators](r363sleep.jpg), [awake](r363awake.jpg), [all three sleeping from a wider test camera](r363trio.jpg). The close default camera crops the nearest pet. |

## Reproduction

After the suites, start from no pets and zero catches. In Birch, QA set heater 3 (100 for Large 50), left net and boots at 0 and summoned a Comet. Teleport to its first computed stand. Use BeamQA enter then drive the remaining seam polyline every rendered frame. Five attempts cleared both layers. Track the drawn prize with Humanoid MoveTo and request a jump when grounded at intervals of at least 1.35 s. These are assisted inputs.

The prior suites had emitted four Comet notices. The new cycle appended falling, landed and claimed once. Reserved at age 21.347 s. During flight the claim had already fired, stats.comets remained 0 and ring was 0.27245 for 3.1332 s held at 0.0869565/s. On catch the runner disappeared, comets and freed were 1 each, the roster held one Starfall Honey Queen with Spark 4 and wallet balance was 675. No conclusion about multiplayer contention or per-source coin breakdown.

Use QA fixtures to equip Dusty Mole, Dambuilder and Eclipse Owlbear, remain still until sit or sleep reaches 1 and request 8 studs of movement with MoveTo. Read FollowerController.companion every RenderStepped. Frame columns in results are wall seconds, phase, wake seconds remaining, sit, sleep and scale. All three entered wake by 32 ms, released to zero by 0.40025 s of wake, returned to alert by 0.882 s wall time and had zero upward reversals. Maximum deviation from the 0.4 s cubic smoothstep envelope was below 3e-17 from either state.

## Diagnostics

No MessageError entries. Server and client each had zero game Sound or AudioPlayer objects at inspection. Local ConfigService failed for LiveOps, Suspicion and KillSwitch. Asset 203785492 reported a content type mismatch on both sides. The Studio MCP also reported restoring the camera mode. The two test views restored Custom before stopping. No proof of physical mobile performance, sound playback or live services.
