# R245 · Eclipse Owlbear · 13 December 2026

At f5b82293 both Edit sessions matched all 625 managed source and editor buffer hashes. Sole operator. Only the 0/0 scratch was played. Its original silence guard inhibited all 62 audio roles. Mock profiles with LiveDevData absent. No owner Play, publishing or saving.

| Check | Outcome |
|---|---|
| EclipseOwlbearArt | 1/1. Both tufts, stance bounds, eye disc slope on all variants at direct 0 and 5 star builds. |
| Cnt02 | 15 passed including trade preview and star badge. 1 skipped with “needs the sources (the offline runner)”. |
| PetAnim via server QA | Original full invocation timed out. A second QA.runTests call was refused. |
| PetAnim with yields | 27/27 in cloned TestRunner and spec, yielding between cases and between species. Same test bodies and assertions. |
| Direct engine animation | Native models at 0 and 5 stars each passed 330 frames at 60 Hz using PetAnim.spec setup and engineFrame helpers across move speeds 0/3/12/25, reaction and slide. No pose violations. Minimum X/Z spread 0.980 / 0.987, worst relative part error 0.0440 / 0.0428. Minimum ear and disc center separations 2.051 and 1.752 studs. |
| Trace geometry | 100/100 via cloned TestRunner yielding between tests. SideCracks 10, TracePath 37, TraceVariety 4, SeamShapes 8, SeamLayout 5, FocusFrame 29, FractureCuts 2 and ThawStroke 5. These are in-engine spec results. Gameplay is separate. |

## Visual comparison

r245-cards.png is a temporary comparison sheet using production PetDisplay.tradePreview and CollectionController's PetLook card viewport parameters. Both normal species appear at 108×76 and 144×76 UI units and in larger trade previews. The record path normalizes a request for 0 stars to base 1, no badge. 5 stars show the full badge. Gold eyes, pointed tufts and beak read differently from the pup's red eyes, ears and bright chest mark even on the small cards. The ear silhouette is easier to see on the enlarged trade image. No save was made to either account or place.

## Reproduction and recovery

On f5b82293 call QA.runTests for PetAnim.spec in fresh Play. Studio logged “ServerScriptService.Server.Systems.QA:751: Script timeout: exhausted allowed execution time”. TestsSubset remained on “ANM-01-AC3 no limb, wing, fin or tail crosses into the body or head (one species per plan)”. The immediate next QA.runTests returned “another runTests is still running”. The cloned runner confirmed this was a scheduling problem. Ending Play cleared transient state. The f18739aa follow-up used a new silent solo session and the original, unmodified QA runner. PetAnim passed 27/27 and the immediate next EclipseOwlbearArt passed 1/1. TestsSubset was absent.

The mock server also logged configuration-unavailable warnings for LiveOps, KillSwitch and Suspicion, and both sides logged the existing 203785492 type mismatch. No playing audio or game sound sources. Exact errors, pose measurements and limits are in r245-evidence.json. The simulator remained at default. Both places returned to Edit and the scratch hash and silence probe matched.