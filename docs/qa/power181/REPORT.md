# OVH-04 AC3 | 2026-12-12
Studio 91425961797923, single local mock, no production data. Real heater tier 7 in Birch and Amber via QA.setUpgrade, QA.thawBlock 9 studs away, BeamQA.enter then wait for settled and confirmed. Drove held coordinates through BeamQA.drive. Timings are client Heartbeat from the first instruction after settling to complete. They exclude the walk, aim, reservation and intro. iPhone 7 preset landscape 667×375 reported 666×374, desktop 1967×1124, both emulated in Studio on PC.

| Zone/class | Desktop seconds | Phone seconds | Result |
|---|---:|---:|---|
| Birch S | 0.017 | 0.032 | Shatter at centre press, frames 1 and 2 |
| Birch M | 0.132 | 0.466 | Brittle, single stroke |
| Birch L | 0.466 | 0.464 | Brittle, single stroke |
| Amber S | 0.466 | 0.148 | Brittle, single stroke |
| Amber M | 0.299 | 0.297 | Brittle, single stroke |
| Amber L | 1.232 more | 6.598 more | Fair, required drawing the arcs and normal heat UI |

No bar frames in any shatter/brittle run. The touch fixture held ten samples near each brittle seam midpoint in one stroke. The fair block was a control. Repeatedly jumping directly between its path vertices left 84.8% on desktop, 41.3% on phone. Recovery included 80 and 404 visible bar frames respectively. Additional desktop fast-only retry ended at 80.9%. A vertex jump does not traverse all of a long seam. See *-fixture.json, *-state.json, *-timing.json (especially *-recovery), *-post.json, *-ready.jpg and *-break.jpg. Each entry progressed through break to reward, including duplicate and new reveals. These QA blocks directly grant their pet. Catch was exercised separately via a real QA comet and an assisted runner in qa-180-variants. No claim of an unassisted human gesture, isolated sound quality or guaranteed natural catch timing.

Visual review, 1–5. Responsiveness 5, clarity 4, reveal readability 5. Centre press completion was immediate and progress snapped on brittle seam contacts. A short onboarding toast overlapped two seams in phone-birch-large-ready.jpg. No persistent overlap on the reward cards. Full transient particles were not recorded at video frame rate.

Engine. Prior OverheatEngine shatter fixture failed "expected face, got nil" within allowed lag slack. Corrected fixture at 7 studs offset, 24856 bytes, fresh mock desktop-new-OverheatEngine.spec.json passed 7 with the 2-player case skipped. Ice02 passed 10/10. No local QA source edits.