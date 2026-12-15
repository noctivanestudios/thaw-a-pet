# R237 · Core Ice, Pets art and co-thaw · 65bbdd7a

Studio mock at place/universe 0/0. Seven changed files compared to 3d7553e4, both Edit sessions matched 618/618 managed scripts and editor buffers. No owner Play. Temporary runtime and scratch-only guard restored, no extra groups or clients. All peers reported zero game audio sources and zero playing.

## COR-02 · corrected HUD

Two real local Studio clients used tools/studio/core-pair.luau with side 1 and 2, via BeamQA at about 15 fps. Server QA placed them at X ±12, Z −72 with a third observer 23 studs south. Fresh accounts, default rate, no clock changes during the shared event. The 687×660 client naturally reproduced zero inset after a Roblox TopBar failure. No multiplayer UI override.

| Client | Core and Weather vertical range | Coins top | Layers 1, 2, 3 seam projections | Chip hits |
|---|---|---:|---:|---:|
| Player1 · face 2 · 1967×1124 | 5–53 | 68 | 493, 1207, 442 | 0 |
| Player3 · face 4 · 687×660 | 5–53 | 66 | 493, 1207, 442 | 0 |

On the zero-inset client, Core x=556–675 and Weather x=404–544 at each layer. An additional 24 paired readings covered 34,272 projected samples including shared endpoints. All overlap areas were zero, including the enclosing boxes of the seams and 13 reactor parts, wallet and both chips. Minimum vertical clearance below the chips was 13 px for Coins, 188 px for seams and 214 px for the reactor. Chrrxs screenshots returned a 24-pixel placeholder. In the separate solo phone run, 666×374 simulated Touch, the screenshots show the actual focus first normally and then with Hud and HudTop temporarily set to None in the client. Restored original inset modes and desktop.

- [Phone focus](r237-core-phone.png) and [phone with both inset modes disabled](r237-core-zero.png)
- [Core timing and geometry](r237-core.json) and [repeated measurements](r237-samples.json)

## Clock and rewards

Each client received one rising toast and Soon chip. The server rose after 20.187 seconds, and the single 300.000 s deadline began 1.296 seconds later. Both tracing clients first displayed 5:00. The server recorded 454 progress updates including 0 and 1 with no decreases and minimum 0.250066 seconds between interior updates. Three IceBreak effects and 24/24 lit ring segments per peer. Maximum chip fill sampled at 100%, 99% and 99.9% respectively. One CoreIceEnd, value 122, fields 2,cracked. Actual duration 122.425 s.

| Player | Work share | Core reward | Wallet after pet | Pet | Core Warmth first seen after crack |
|---|---:|---:|---:|---:|---:|
| Player1 | 50.404% | 201 | 246 | 1 | 307 ms |
| Player3 | 49.596% | 198 | 218 | 1 | 236 ms |
| Player2, observer | 0% | 0 | 0 | 0 | None |

## Regression suites

After Core, CoThawEngine passed 5/5 twice. Includes random Grotto, known single-line seeds 966583309, 670360096 and 772825375, and the shared Core case. The fixture checks lock expiry and advances only the test lock. All three 17-field snapshots were identical 450 ms after both tests. Existing wallets, pet counts, warmth, Core cooldown stamps and idle state were preserved.

Solo DiggingMammalsArt 1/1, JoinCover 7/7, Cnt02 15 passed and one offline-only source check skipped. Engine trade previews for Dambuilder and Dusty Mole fit a square camera at base and five stars. All visible part corners were in front of the camera and within 76% of half-frame extent. Base 0 normalized to one star and no badge, five-star badge read 5 above the viewport. [Test and runtime evidence](r237-tests.json).

## Limits and diagnostics

The 687×660 guest logged CreatorType, TopBar and PlayerListManager startup failures and a HUD join timeout before the corrected fallback appeared. Guest CoreGui warnings and asset 203785492 type mismatch remain. Solo also logged ConfigService, camera restoration and two early QA hook errors from querying before startup. Retrying after initialization succeeded. No timeout, expiry or physical touch inputs retested here.
