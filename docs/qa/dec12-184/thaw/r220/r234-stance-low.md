# First stance and Amber Low · fd9bc253 · Studio QA

Local 0/0 Studio mock. Original ScratchSilence enabled, silent RbxCharacterSounds, no game audio present. The original SilentSession guard prevented constructor calls for 62 audio roles before Play. Both Edit sessions matched all 616 scripts and editor buffers at preflight.

## Cluster21.Hero

QA.teleport to (10, 4, −312), tier 7, QA.thawBlock Birch Small nine studs forward. BeamQA.enter followed by the normal automatic walk. Matched server Ice.canSee filters, sampling the face center offset and the top. Compared to the previous eye on the same current roll. Chosen class and spawn were held fixed, but the QA roll changed species and height.

| Position | Center | Top | Outcome |
|---|---|---|---|
| Old eye (5.22, 4.49, −317.00) | Hero.Mark1 | Hero.Trunk | Both blocked. Prior server rejected sight. |
| New eye (14.76, 4.50, −317.05) | Clear | Clear | Two Heartbeats to Shatter, zero sight rejects, 1 Mossbun granted |
| Nearest natural Birch Small, 52.25 studs from fixture | Clear | Clear | Two Heartbeats to Shatter, Hootlet broke out, ran and was caught using QA-assisted positioning |

[R234 stance](r234-tree-ready.png) · [Reward](r234-tree-break.png). Center was held through BeamQA.drive. For the natural runner QA.teleport followed the runner until the server granted one additional pet.

## Amber brittle Low

QA.setUpgrade heater 7 and QA.unlockAll, then QA.thawBlock Amber Small (Heat 30). PowerSet fired using PowerLogic.toWire("low") in the local client. Both runs started the selection with Normal highlighted. Server settings.power became low, Power_low.Rim enabled and the Normal and Overdrive rims disabled. No physical button press. A deliberate miss held the farthest sampled clear point on the face through 39 BeamQA.drive frames. Followed the fitted paths to a partial break and then completion.

| Viewport | Fill at start | Fill after miss | Progress after miss | Partial break | Result |
|---|---:|---:|---:|---:|---|
| Desktop 1967×1124 | 0 | 5.86% | 0 | 42.52% | +1 Dusty Mole |
| iPhone 7 simulator 666×374 | 0 | 5.60% | 0 | 59.35% | +1 Cheeky Gopher |

[Desktop Low](r234-d-low.png) · [Partial](r234-d-partial.png) · [Reveal](r234-d-break.png) · [Phone Low](r234-p-low.png) · [Partial](r234-p-partial.png) · [Reveal](r234-p-break.png)

Phone upper seam and surrounding ice broke away. The lower loop remained visible, with no control or meter overlap. Desktop showed the melted segment and radiating fractures. The visible fill returned to zero on the controlled trace.

## Engine suites

ThawFeel 11/11, AnimalIdentityArt 1/1, Ice02 10/10 and OverheatEngine 7 passed, 1 multiplayer-only skip. Repeated Ice02 left +1 pet, +1 freed and +16 coins in the scratch profile after 450 ms. A6 at tests/Ice02.spec.luau:556–607 performs a QA crack. Repeated OverheatEngine produced no additional delta in those fields.
