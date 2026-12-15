# Studio startup and two local clients | 12 December 2026

Two disposable mock profiles on one local server. No production writes. JSON files contain decoded result payloads from the QA bridge. [Studio spec results](specs.json) from a separate session cover ZoneGate 9/9, Titles 10/10, Flight 25 passed and one offline-only check. Other suites are excluded. The level 4 research fixture failed in that session. After isolating the fixture from previously earned research, [a fresh Play](desktop-tests.json) passed AchievementsEngine 4/4, including the level 4 profile.

## ZON-10

* [Side by side](gate-34928-sheet.jpg), Player1 sees 2/4, Player2 sees 4/4. See gate-initial1.json and gate-initial2.json. [Both shortfalls](both-35628-sheet.jpg) and [species alone](species-35628-sheet.jpg) match short-both.json and short-species.json.
* Player1 reaches [3](gate-client3.json), [4](gate-client4.json), then [5](gate-client5.json) species. The ice stops counting at four. [After opening](open-34928-sheet.jpg), only the paying player loses the count and collision. See gate-final1.json and gate-final2.json.
* Independent GPT-6.3 Astra assessment out of five for the barrier was legibility 5, clarity 4, consistency 5. The shortfall wraps without clipping.

## JOIN-01

The initial desktop, phone, tablet and TV Studio cameras all showed the cover at the first sampled render. DisplayOrder 100 was above 20, with the title and snowflake clear. See [TV](tv-start-sheet.jpg), [phone](phone-start-sheet.jpg) and the matching timing files. The first tablet run had an abrupt transition. Seven ms after lift, the first observed opacity was zero. Its tween had consumed the prior frame hitch. Commit 6173afc7 applies the same quadratic curve to elapsed time since lift. [Tests](desktop2-tests.json) and offline timelines passed 6/6 including Reduced Motion, early readiness, HUD settling, late startup, the 15 s deadline and the observed hitch.

| Studio repeat | Lift s | Gone s | Difference ms | First fade alpha | First balance |
|---|---:|---:|---:|---:|---|
| [Tablet](tablet2-start-sheet.jpg) | 15.006 | 15.413 | 407 | .075 | 0, profile present |
| [Phone](phone2-start-sheet.jpg) | 15.016 | 15.418 | 402 | .081 | 0, profile present |
| [Desktop](desktop2-start-sheet.jpg) | 15.008 | 15.419 | 411 | .081 | empty and hidden |

The matching *2-timing.json and *2-console.json files contain the samples and the reason for each timeout. The desktop mock deliberately held the snapshot reply until 17.841 s. The cover lifted once and bootstrap reported the four missing conditions. Profile and character arrived later. Studio world generation can outlast the deadline and expose sky briefly. Timings are frame-quantized. Home and Settings stayed in the top strip. Two unloaded controller symbols were hidden. TV used the original fade, only its composition was evaluated. GPT-6.3 Astra scored cover composition 5, contrast 5 and motion 4. The first HUD scored strip 5, coin integrity 5 and transition 3 before the fix, 4 afterwards.

## TTL-01

* [Titles.spec](specs.json) passed all ten cases including threshold checks, retention after release, sanitize, analytic event count, the rejoin load step and Epic Eye colour across title surfaces. A fresh normal thaw on a QA block delivered [one First Thaw achievement](thaw2-settled.json). [Mock reload](reload2.json) released the profile and ran the join load path again with one owned and one announced title. This tests the server lifecycle in the same Studio session. It does not exercise a real network reconnect.
* The other peer earned Frostbitten in the same action. The previous combined toast hid First Thaw. After 44744c1, replaying [that payload](thaw-event.json) through Notify produced [one named toast](phone-combined.jpg). Both item orders are tested in AchievementsUi.spec.
* [Second client](tag2.json) saw the equipped attribute, name and overhead in #B9C4CF. [Malformed and unowned calls](reject.json) left the title unchanged. [Ten more calls](burst-final.json) gave four ownership and six rate refusals. No chat was sent outside the test.
* [Desktop](title-34928-sheet.jpg) and [equipped](worn-34928-sheet.jpg), [phone](phone-style.jpg) and [phone measurements](phone-title-layout.json). Only owned titles, 104 x 48 actions, 12 px gaps, title 20 and action 18. Independent Astra scores on desktop were overhead 4, hierarchy 5, actions 5. Phone legibility 5, spacing 5, colour 4.

## RAR-01

[Rar01.spec](desktop2-tests.json) passed 11/11 in fresh Studio Play. In the two-player visual fixture four existing shared blocks per zone temporarily had the target rarity. Both players saw the nearest three, without any text about rest times. The first pass at 150 studs had a 4.5 stud Low column, as wide as the full base and wider than its 2.7 stud tip. After 442cccbc, the phone visibility floor is intact and the full column tapers from 6 to 4.8 next to a static 4.5 Low column at 150. [Pine entrance](pine-entry-41796-sheet.jpg), [Pine 150](pine-150-41796-sheet.jpg), [Forge entrance](forge-entry-41796-sheet.jpg), [Forge 150](forge-150-41796-sheet.jpg). Left is Low, right is full. Compare corresponding JSON arrays by block number, not list position. 1 is full and 2 is Low. GPT-6.3 Astra visibility 4 (a tree hides the foot of one Forge column), colours 5 and differentiation 5.

The two clients also exercised JOIN-01 on its normal ready path. See [peer one](join-peer1.json) and [peer two](join-peer2.json) for ready signals at 11.797 and 11.846 seconds and lifts at 11.801 and 11.849.

## JUI-01

Two Studio players with local mock data. Player 1 focused and cracked personal QA blocks. See [first Common](common-peer1.json) at 1.52 s, [first Divine](divine-peer1.json) at 3.33 s and [repeat Divine](repeat-peer1.json) after Q at 2.28 s. Only the repeat was skippable. Both [owner](mythic-peer1.json) and [observer](mythic-peer2.json) received the same three distinct rareFind IDs in order, two Divine and one Mythic. [Mythic capture](mythic-41796-sheet.jpg). No Common announcement. On the owner a previous Divine frame was reconstructed under the same key when resuming after pause. RareFindController.stepBanner rebuilds the frame if its layout or top changed. The queue received that event just once. No duplicate Mythic frame.

Offline Jui01 13 passed with two engine cases skipped. In [Play](desktop2-tests.json) both engine cases passed, 13 total passed and the two offline source checks skipped. Reveal passed 4/4.

### Title follow-up in the final two-player session

[Real first Frost Moss Bun](frost-toast.json) gave [one combined toast](frost-41796-sheet.jpg) naming First Thaw. Both titles stayed owned and announced after [release and reload](frost-reload.json). [The recorded event list](frost-reload-events.json) still held only one item. Leaving the session and adding another client assigned a different test identity, so that additional run cannot establish same-ID network persistence.

The chat callback property is write-only. Player 2 evaluated the exact callback from synced TitleController against a local message fixture and Player 1's replicated title. [Callback result](callback.json) returned the coloured First Thaw prefix and ignored an absent source. No live chat delivery was attempted. [Cleanup](final-clean.json) records the original Edit state after this multiplayer run.
