# First thaw, pursuit and base income | 13 December 2026

## First two pets

The desktop picker could select through the avatar. The old guide used that same hit even when the visible pointer landed on hair. 01af0248 checks avatar cover and probes extra points on the rotated block. a4c6a4ae also turns the palm sideways on small screens. After independent review, 8e2b6b5b filters out transparent rig parts before probing, so they cannot mask an opaque hat. When all palm positions are covered, only the ring remains. Neither change moves the tap, the drag offset or the real input ray.

| Muted isolated Studio test | Before | Visible target | After input |
| --- | --- | --- | --- |
| Desktop | [head](r205-d-tap1-small.jpg) | [beside head](r206-d-tap-small.jpg) | [seam](r206-d-focus-small.jpg) |
| 666 x 374 phone | [palm over face](r206-p-tap.jpg) | [side approach](r208-p-tap.jpg) | [trace control](r208-p-focus.jpg) |

The desktop centre (983.5, 549.9) hit an accessory. A click at (913, 547) opened the intended block. In the 8e2b6b5b phone retest the ring (356, 184) and palm (380, 184) both projected onto the target. The input event arrived at (356, 126) in the inset coordinate system, then the intended ice entered focus. On the earlier two-catch tests the desktop seam error was 0.19 and 0.56 px. The phone errors were 1.01 and 0.83 px. The finger indicates the lower drag control on a phone. The ring marks its effect on the ice.

Times below are seconds after handoff. The routes used fresh mock profiles, scripted movement, camera and pursuit, with pointer or simulated touch input. They include capture and test delays. These are assisted runs, not a human timing study.

| Run | Target | Trace starts | Ice clears | First catch | Second | Heat Gun |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Desktop 33d6edac | 18.1 | 21.1 | 40.2 | 54.1 | 107.9 | - |
| Phone 33d6edac | 18.0 | 20.8 | 29.6 | 33.1 | 63.0 | - |
| Phone Blizzard retake | 18.2 | 20.1 | 32.8 | 36.7 | - | - |
| Phone e4a53494 | 17.7 | 20.3 | 31.6 | 35.2 | 73.1 | 119.5 |
| Desktop b6752e9a | 17.8 | 19.7 | 30.1 | 33.5 | 65.5 | 166.6 |

Two of these five attempts met 15-35 s. The desktop driver repeated a complete sweep after reaching 99.5227%. Ice correctly required the last white samples. The guide retired on first gain. The later phone run missed the upper bound by 0.2 s and the upgrade window by 9.5 s. In the final desktop test, a short touch-up of the last visible fragment finished the trace. The return to the hub stalled during the assisted walk. The upgrade exceeded the model window by 56.6 s.

Independent Astra visual review confirmed the first [praise and follower](r205-p2-alt.jpg), [second trail](r205-p2-arrows.jpg), [income message](r205-p-praise2.jpg) and six skippable menu tips. Compare the [desktop follower](r205-d-praise1-small.jpg), [trail](r205-d-trail-small.jpg) and [second praise](r205-d-praise2-small.jpg). A phone touch on [Skip](r207-p-skip.jpg) at 82.626 s dismissed the tour [without opening a menu](r207-p-afterSkip.jpg). Normal collection paid for the [upgrade](r207-p-owned.jpg). The [phone pen](r207-p-pen.jpg) and a [desktop camera on a phone profile](r205-d-pen-from-phone-small.jpg) show slot 1.

The [phone funnel](r207-p-analytics.json) through FirstUpgrade contains seven ordered steps for the reset profile. The combined console also includes Spawned from the original profile before reset. In isolated Play [Ftu01](r207-Ftu01.json), [Analytics](r207-Analytics.json) and [Zones](r207-Zones.json) passed 11, 5 and 12 tests with no skips, including three grants, the real Studio service and Amber debit. This is separate from walking through Amber. 8d38dc5e makes the real service test skip explicitly when no player exists. Lune uses the recorder backend and raises on access to real service methods. Known warnings were the engine asset 203785492, unavailable mock ConfigService, Studio camera reset and deliberate negative tests. No gameplay errors observed.

### Through Amber on the final desktop run

[First](r209-d-first.json) is the only follower, with an empty base and zero income. [Second](r209-d-second.json) takes slot 1 and brings in 1.35 Coins/s. With four catches, [collection](r209-collected.json) left the wallet at 1,108. Holding E at the [Amber gate](r209-amber-closer-small.jpg) spent 1,000 Coins through the normal prompt. It was [enabled](r209-amber-before.json) at 8.51 studs. The engine prompt overlay itself is missing from the camera shot. [After](r209-amber-after-small.jpg), the [profile](r209-d-complete.json) has 108 Coins, Amber, slots 1 to 3 and the same single follower. No pet occupies two places.

The [server timeline](r209-d-handoff-analytics.json) includes one Spawned at -6.700 s from the original mock. On the fresh profile it backfilled Spawned with IceTargeted at +17.795 s, then TraceStarted, TraceCompleted, FirstPet, SecondPet, FirstUpgrade and SecondZone at +523.575 s. Each appeared once on that profile. Capture and driving pauses affect this run, especially after the upgrade. This verifies event order. Use the 200-run table for progression medians.

Owner Edit at c1bba114 matched all 604 sources and all 604 editor buffers, verified read-only.

## Short route

In the second walk between 40.79 and 42.81 s, 12 samples said follow arrows with an active route and zero rendered chevrons. A [400-phase probe](r207-short-distance.json) found that a path ending six studs before the solid target left 4.94 studs. The endpoint gaps alone require five. The actual routing attempt was not logged. b6752e9a now tests the drawn count directly. While a block is known the chip asks the player to approach it and keeps the frozen preview. Without a block it suggests exploring. Home guidance keeps priority. The previous code failed the new 10.94-stud regression.

On desktop b6752e9a, compare the [initial trail](r209-d-walk-small.jpg), [Mossbun and praise](r209-d-cam-small.jpg), [short walk with portrait](r209-d-alt.jpg) and [second trail](r209-d-trail-small.jpg). The [second praise](r209-d-praise2-small.jpg), [pen](r209-d-pen-small.jpg), [upgrade](r209-d-owned-small.jpg) and [timings](r209-d-analytics.json) are from the same profile. Independent Astra assessed the screenshots at clarity 4, layout 4 and consistency 5 in round 3. Ice partly occludes the second trail on desktop. The HUD clips the pen name in the phone shot.

A second natural route confirmed the switch on one block. At [11.03 studs](r209-short-small.jpg), [two](r209-short.json) [samples](r209-short2.json) found zero arrows and the walk-up prompt. At [37.20 studs](r209-back38-small.jpg), [four arrows](r209-back38.json) appeared and the text changed to match. The same frozen 85 by 85 preview remained visible at both distances.

## Flight

Run `lune run tools/sim/catch_sim.luau --cover --runs 30`. The four simulated chasers use the same 30 starts for each of 11 species with flight on and off. In every comparison all 2,640 chases ended in catches. Each test exited 1.

| Change | Flights | Path failures | Total failures | Kilncoil flies | Median extra path at landing |
| --- | ---: | ---: | ---: | ---: | ---: |
| [Before](../r210/flight.md) | 634 | 37 | 55 | 55.00% | 8.006 studs |
| [Swoop check](swoop.md) | 663 | 19 | 38 | 48.33% | 4.898 studs |
| [Reserve run-up](flight.md) | 656 | 17 | 34 | 51.67% | 5.516 studs |

c5a844e5 evaluates both cuts against the actual turn when wind exceeds 30 degrees. The mirror tests cover either wall and a fresh reversal. The runner can swoop again as soon as a lane opens. e4a53494 prevents a close owner from consuming a reserved first flight with a sideways cut. At four studs from the owner and thirteen from a ridge the test used to produce cutTell. Now the next tick launches. There is no extra decision or extension of the hold. Compared with the original, Kilncoil loses separation despite fewer overall misses. It still needs ten studs. No landing, arc, sticking, penetration or boundary faults occurred. Up to two crossings per span. CAT-05 remains open.

### How much of the gap comes from standing further away?

f667a216 adds an isolated diagnostic. Run `lune run tools/sim/catch_sim.luau --stance --cover --focus kilncoil --runs 30`, then repeat for aurora_princess. Only the initial distance changes to the front focus spot on nominal ice. The same seed controls the bearing, with a rotated fallback for blocked spots. The release check retains its original 10-26 stud starts and cannot accept this flag.

| Pet | Nominal distance | Chases with flight, standard / close | Median gain in studs, standard / close |
| --- | ---: | ---: | ---: |
| Kilncoil | 8.606 | 51.67% / 51.67% | 5.516 / 7.065 |
| Aurora Princess | 6.769 | 21.67% / 27.50% | 1.561 / 0.062 |

Both probes exited 1. Closer starts do not explain the missed targets. In the Aurora run, 99% of 4,898 decisions included a direction without a span. Inspect the approach and the pursuer's route on the rare successful jumps before increasing any movement speeds. The negative test rejected --stance without --cover and --focus.

## Base income and optional rewards

a97522e4 aligns simulated instant Core rewards with the real first follower. Seed 1103 now places that first pet at 154.68 s with no premature income. For seed 1002 a Core reward excluded from discoveries no longer paid a 7,553,855 Coin milestone at 3251.09 s. Independent replay confirmed 92 discoveries and no claim at excluded Core grants.

Run `node tools/sim/biome_pacing.mjs 200 1000 --sources`. Each row is a free solo profile with novice tracing, gear, optimal display selection and immediate activation of earned items. Claims are Bestiary milestones. Merges take three seconds each. Core means every Core Ice, without comets. The medians below are minutes since handoff. Each of the 1,600 simulations reached Sanctuary within 14 hours.

| Enabled | Forge | Grotto | Polar | Sanctuary |
| --- | ---: | ---: | ---: | ---: |
| Baseline | 60.8 | 123.6 | 245.4 | 520.9 |
| Claims | 56.8 | 113.4 | 227.0 | 467.6 |
| Merges | 56.8 | 106.6 | 205.8 | 449.5 |
| Core | 58.7 | 110.2 | 225.9 | 478.3 |
| Merges + Core | 55.2 | 102.1 | 201.8 | 430.8 |
| Claims + Core | 56.2 | 104.2 | 208.1 | 432.9 |
| Claims + merges | 54.4 | 101.3 | 191.4 | 409.3 |
| All three | 54.3 | 95.2 | 184.7 | 387.4 |
| Target range | 55-80 | 108-156 | 216-300 | 420-570 |

Merging alone moved the median Sanctuary unlock forward by 71.4 minutes. The combined reduction was 133.5 minutes. These comparisons include changed routes and rolls after each decision. They do not predict actual player frequencies.

A scratch trial with 825, 5500, 60000 and 900000 base rates passed the old standard economy check. It missed two timing windows on 400 separate starts at seed 2000. Worse, the weakest Forge Epic earned 210,375 against a Grotto Rare earning 225,000. A Grotto Epic earned 2,295,000 against a Polar Rare earning 3,375,000. The new R136 check rejects both inversions. Current equal-star rates pass. No production income, prices, odds or boost rules were changed in this trial.

The 14-hour stress command `node tools/sim/evolution_pacing.mjs 200 2 3 1000 --album --events=core` exited 1. Neither the free nor the all-pass arm reached the wallet ceiling in 400 runs. The artificial 24x arm reached it at seed 1198. Free players reached Sanctuary before any Legendary or better, including grants, in 113 of 200 runs.


Two milder Forge to Sanctuary rate trials (800 / 8075 / 82000 / 835000 and 825 / 8400 / 85500 / 870000) still put the full combination at 388.0 and 382.5 minutes to Sanctuary. Neither was applied.

### First follower economy

`node tools/sim/economy_sim.mjs --check` exited 0 on 200 starts. The rev 63 table and the full bonus column passed every first-follower window. Independent Astra checked the log. The second pet median was 52 s. The isolated Studio times above are individual assisted runs.

| Milestone | Rev 51 | First follows | Full bonuses | Required median |
| --- | ---: | ---: | ---: | ---: |
| First pet | 27 s | 30 s | 30 s | 15-35 s |
| Heat Gun | 49 s | 72 s | 69 s | 45-110 s |
| Four exhibits | 72 s | 118 s | 117 s | 30-240 s |
| Amber | 5.9 min | 5.0 min | 5.2 min | 4-6 min |

`node --test tools/sim/ tools/rbx-cloud.test.mjs` passed 96 tests. The targeted offline suite passed 143 tests and skipped 6 Play cases. After c1bba114 locked the event order and retired alias, 36 offline tests passed with 6 Play skips. `node tools/rbx-check.mjs` passed formatting, lint, types, 600 compilation checks and the Rojo build.
