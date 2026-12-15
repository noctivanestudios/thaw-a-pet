# R255 · SAFE-06 live trade review · 2026-12-13

**Result** — 70 solo cases passed with zero skips or failures. Two Mock v7 players also passed the ready-offer review and timed trade block checks. The complete SAFE-06 gate remains open.

## Setup and checks

- Studio MCP solo Play on an existing disposable local scratch, place and universe 0/0, Mock memory, profile v7 with sec initialized. Source and editor hashes matched all 637 managed scripts on `faa53621` at launch. The two additional scripts were ScratchSilence and the character audio stub.
- Invoked `ServerStorage.QA:Invoke("runTests", mockId, suite)` separately for Freeze (4), TradeJournal (31), Vouchers (10), Achievements (20) and AchievementsEngine (5), all with the `.spec` suffix. Used the normal server VM, no edits to game code.
- Six unrelated files changed on the serving tree between solo preflight and multiplayer. The shared Archetypes, Pets, Features and Fx files and the Encounter and FollowFormation specs explain the entire difference. All 637 source and editor hashes matched the serving files before and after multiplayer. The six hashes are in [results.json](results.json).
- Advanced QA MCP ran a scoped pair of temporary guests. Both reported the scratch marker, 0/0, zero game audio sources and zero playing. The group ended, the temporary silent module was removed, and the original source and buffer both hashed to 1053756795. The final inventory had two existing Edit sessions and zero temporary groups. No new place files, saves, purchases, publishing, live account actions or owner session evaluation.

## Acceptance evidence

| Check | Result | Evidence |
| --- | --- | --- |
| AC1 schema and restrictions | Partial | Freeze passed v6 backfill, corrupt security state, trade-only versus hold, expiry, mixed release, both evolve positions, offer, follow, display and income. On the active solo profile, three-character freeze and clearance reasons failed. The frozen fawn remained owned, server release refused and follow succeeded. No previous-server compatibility run here. |
| AC2 open offer | Pass | Ready revision 2 had one fawn each. A valid pet review removed only A's fawn, reset both Ready flags and advanced to revision 3. Both clients showed one fawn. Stale Ready returned `changed`, reoffer returned `locked`, clearance under another case returned `case changed`. The correct clearance allowed revision 4 and both players ready again. |
| AC2 recovery | Partial | All 31 TradeJournal fixtures passed. This pair did not confirm a trade or inject a freeze after a pending save. Each player retained the original pet, zero trades and zero coins. |
| AC3 online application | Partial | Direct `AdminInbox.apply` exercised a loaded Mock profile. An eight-second account trade block closed the active session. Both clients showed “Trade cancelled” and disabled the prompt. Both invite directions returned `trade policy`. By the recorded deadline both prompts returned and B sent one valid invite to A before administrative clearance. No offline inbox, hard-signal transport or durable audit verification. |
| AC4 panel | Partial | The [desktop capture](reviewed.png) shows the card lock, “Under review” text that fit, grey Evolve and Release. The status cleared after valid clearance. The affected client received only a boolean review flag. Neither client exposed provenance or a security table in ProfileController. The trade windows and prompts were checked by reading visible widgets. The trade picker badge was not visually inspected. |
| AC5 independent audit | Open | This is a runtime QA report. Independent review of correctness and coverage remains a separate gate. |

## Reproduction

1. On the two fresh Studio guests (-2 as A, -1 as B), use the TradeEngine setup. Mark both QA, enable trade requests, apply the Studio paid-trading policy fixture and place B six studs from A. Grant one normal Birchling Fawn to each and use Trade.invite, respond, setOffer and setReady. Do not confirm.
2. Call AdminInbox.apply on A with k freeze, scope pet, the offered ID, on true and a fixed QA case. Try “bad” and then “QA pet review”. Verify each client after 560 ms. Try the old revision, reoffer and clear under the wrong case before using the correct case and a valid reason. Reoffer and ready both.
3. Apply an account trade block with a past deadline first, then a deadline of os.time() + 8. Try inviting each way. Allow natural expiry, sample both clients again and send B's invite. Clear the expired record and test sessions. See stages 0–5 in the JSON for results. These were server method calls and client reads, not pointer input.

## Findings and limits

- **Low, misleading action guidance.** Open a staff-reviewed fawn in Pets. Alongside “Under review”, Evolve reads “Locked pets can't evolve. Unlock it first.” The PetsQA release action selects no pets and says “Locked pets stay. Unlock it first.” PetLogic maps both personal and review locks to the same reason. A personal unlock cannot clear a staff review. There was no observed bypass.
- **Test isolation.** After the solo suites and fawn grant a “Synergy unlocked” Tide Pool modal covered the panel, despite empty restored huddles. The screenshot temporarily hid only that unrelated client overlay and restored it immediately after the probe. The exact triggering frame was not isolated.
- **Logs.** The local solo run reported unavailable ConfigService for Suspicion, LiveOps and KillSwitch, the deliberate Wallet refusal and the recurring asset 203785492 type mismatch. The two-player server counted zero errors. Both guests counted ten errors each. All four retained samples on each reported Roblox BlockPlayerPrompt:132 “GetBlockedUserIds can not be called for guests!” Remaining messages were counted only. One warning per peer was counted. No claim of a clean console.
- This targeted engine run did not repeat the complete build pipeline, a fresh device funnel or live service tests.
