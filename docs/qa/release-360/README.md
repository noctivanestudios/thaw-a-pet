# R360 · Solo release checks

**0bb38b47** on the existing local scratch with one fresh dev Mock profile. The 690 managed sources and editor buffers matched the serving tree before and after Play. Only ScratchSilence and RbxCharacterSounds were additional. The local place and universe IDs were both 0. There were no game audio sources on either peer at teardown. The simulator returned to default 1967×1124, Play stopped, both windows in Edit. No cloud, account, live data, purchase or owner-place operations.

## Engine checks

The server invoked `game.ServerStorage.QA:Invoke("runTests", uid, "<suite>.spec")` after the two starter catches. [Results](results.json) contain the counts, state, clocks and console samples.

| Suite | Passed | Failed | Skipped |
| --- | ---: | ---: | ---: |
| Lighting | 6 | 0 | 0 |
| QA | 4 | 1 | 0 |
| FollowFormation | 11 | 0 | 0 |
| Qlt02 | 13 | 0 | 0 |
| QuickFollow | 6 | 0 | 0 |
| PetFollow | 2 | 0 | 0 |

**Test failure, stale text.** QA.spec > audit 05c #3 engine: runTests refuses an unknown or unlisted target and a second run returned `expected true, got false`. Reproduce in solo with QA.spec inside runTests. Its first invalid target 987654321 expected a substring “not in the server”. The log instead recorded `[QA] runTests refused: each tester must be distinct, in the server and on the QA allowlist`. The request was rejected. This early assertion prevented the subsequent checks in the same case. Separate commit 0689de12 asserts exact current invalid and missing target messages and adds a repeated partner. StyLua check, Selene and diff check passed. R360 did not run this patch in Play.

## Assisted starter route

An ordinary Heat 10 starter moved via PathfindingService and Humanoid MoveTo. The scoped Studio virtual pointer clicked the displayed targets. BeamQA drove seam samples in focus and movement followed the runner. These times are observed snapshots from handoff, including control pauses and the device switch. They do not establish unassisted timing or physical touch behavior.

| Elapsed | Evidence |
| --- | --- |
| 3.81 s | Follow the arrows from the pen, target 170.78 studs away. |
| 25.01–28.26 s | [Desktop pointer](r360tap1.jpg) at 922,528 opened [Mossbun focus](r360trace1.jpg). Confirmed layer 1 with two cold seams. Hand gone by 36.13 s during work. |
| 45.21–50.84 s | “Nice! Your pet follows you. Catch another!” followed by the renewed second-pet trail. |
| 56.36–58.88 s | [Phone pointer](r360tap2.jpg) at 348,106 opened [Puddlehop focus](r360trace2.jpg), two cold seams and a separate finger dot. The orange ring sits against the avatar hairline in this view. The exact target succeeded. Hand gone by 69.83 s. |
| 77.58–92.11 s | [Second catch](r360catch2.jpg), [Pets 1/6](r360tour.jpg), [Upgrades 3/6](r360tourB.jpg) then virtual Skip. [Amber goal](r360skipped.jpg) showed 2/4 species and 51/1000 Coins. |

## FOL-05 and QLT-02

After onboarding and the suites, invoke followSlots with 2 and grantPet for Mossbun size 1, default normal variant, grades 9,8,7,6,5,4,3,2,1,4,4. The player now had twelve Mossbuns and one Puddlehop. The grade numbers below identify the two displayed slots.

* **FOL-05-AC5 partial.** The iPhone 7 simulator rendered at 666×374. The strip tiles were 48×48 at (49,136) and (109,136). The grid began 12 px below the strip. Toggle targets measured 48×48. [Swap mode](r360pick.jpg) and [cancel by tapping away](r360cancel.jpg) retained 6,9. [Tile replacement](r360repl.jpg) produced 2,9. Removing slot two left 2, adding grade 3 yielded 2,3, and [lit toggle](r360lit.jpg) returned to 2. With one slot, [direct replacement](r360one.jpg) yielded 3.
* The Play-only observer logged Activated elapsed milliseconds, icon presence, visible paw colors and FollowerQA budget own count. The five respective final UI state delays were 236, 218, 235, 218 and 236 ms. The two swaps showed a one-frame dip in the draw count. Counts settled in 66–83 ms. This measured count and UI, not per-model identity latency. The server confirmed grades independently.
* Desktop retained a 60 px scroll offset from the phone capture. Two initial automated taps targeted clipped controls above the list and left the selection unchanged ([detail](r360deskSwap.jpg)). After emptying the strip, two visible row toggles gave 4,4. [Desktop swap](r360swapping.jpg) and first tile gave 5,4.
* **QLT-02 partial.** All nine grades were present at TextSize 18 in the [phone release list](r360spark.jpg) and [desktop release list](r360desktop.jpg). The narrow release row shortened Normal to No. [Phone detail](r360details.jpg) showed Spark C- with −4% income. [Keep 3](r360kk.jpg) proposed 8 releases, [Keep 6](r360keep6.jpg) proposed 5, [Keep 1](r360keep1.jpg) proposed 9, and [Include S and S+](r360include.jpg) increased the last to 10. [Warning](r360confirm.jpg) correctly counted one S or S+ and Keep canceled the action. Inventory remained 13.
* Still open on this pass are traded-pet and gamepad behavior, physical devices and laptop, isolated lifetime Spark records, mixed rarities and locks in the UI, full 16-player effects cost and any claims beyond the exact cases above.

No game-script errors were recorded. A probe raised `AssistantCommand:13: attempt to index nil with 'PrimaryPart'` once. The subsequent controller and server checks completed. The local mock emitted ConfigService unavailable warnings for Suspicion, KillSwitch and LiveOps. Both histories included `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type`. Its origin remains unassigned.
