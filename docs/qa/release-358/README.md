# R358 • 13 December 2026 • SAFE-03, SAFE-05 and assisted pursuit

**Partial.** Solo scratch Play on Rojo snapshot announced as `9c2b9cd1`. Before and after Play, 681/681 managed sources and editor buffers matched. No other place was driven. The existing 0/0 scratch used Dev Mock, replacement character audio and ScratchSilence. Client and server logged zero MessageErrors and zero game audio objects. Both sessions returned to Edit, default viewport 1967 × 1124 restored. [Measurements, warnings and per-test results](results.json).

## Engine coverage

Ran `ServerStorage.QA:Invoke("runTests", player.UserId, "<suite>.spec")` once per named suite. Studio only, no new builds or static gate claims.

| Suite | Passed | Skipped | Notes |
| --- | ---: | ---: | --- |
| SuspicionEngine | 0 | 6 | “needs an isolated Studio server with exactly both named players” |
| KillSwitchEngine | 0 | 5 | “needs a Studio test server with 2 players” |
| Heaters | 8 | 0 | Includes light, world raycasts, grips, equip and replacement. Both offline problem areas passed in Play. |
| FollowerContinuity | 5 | 0 | Current build |
| CrowdBudget | 4 | 0 | Current build |

**SAFE-03 AC2, solo subset.** Suspicion ran in Studio memory mode with enforcement false. After real placement grace expired, a client Humanoid.MoveTo walk reached 4/4 waypoints at WalkSpeed 16. Score stayed 0. Read live ping and Pending device trust. The separate replay advanced test clocks 1 s per alternating 16-stud step and called actual Movement.check and Suspicion.step in the same server VM. 300/300 accepted, no net displacement, final score 0, tier none. Restored clocks and placement. This was a 300-second logical replay. No real-time 30-minute run, injected lag, forced server hitch, moderation action, or cross-session review case. AC3 paired tests remain open.

**SAFE-05 AC3, solo subset.** Followed KillSwitchEngine’s read-loop case with transient record, mirror and config callbacks on the actual Mock server. Restored original ports and known state. No admin writes, external messages, purchases or trade partners. Elapsed mirror read times from the fixture start were 0.267, 8.383, 16.498 and 24.614 seconds.

1. All three reads failed on startup. Trade returned `starting` while flight and stun remained off. Wallet credited 5 Catch coins and Pets.grant added a Birch Fawn owned in the profile.
2. Only mirror returned rev 5000. Ready in 5.382 s. The next failure preserved the known clear state.
3. Without a ping, mirror rev 5001 paused trade in 4.200 s, inside the 10 s bound. After cleanup, original ports returned rev 0 with no switches on.

**SAFE-05 AC2, income subset.** Used the existing Studio test pattern with disposable records and a notification counter in the mock VM. For each of Catch, Income, CoreIce, GreatIce, Comet, Milestone and VipDaily, two held credits changed neither wallet nor earned stats. Journal held 14 through 20 respectively, exactly one income notice each. All 42 alternate-source credits paid 4, all seven resumed at +2. Total +182 in the disposable session. Original ports and callback restored, score 0. Unverified here are the staff-only refusal display, real invite toast, paired commit interruption, receipt behavior and published two-server propagation.

**Follower drift check.** FollowerQA.bots created 15 synthetic owners with five followers each. 550 RenderStepped budget observations, zero over cap. Maximum 20 full + 25 silhouettes normally and 10 + 35 in low mode. No followers remained after cleanup. The distance transition did not hold a stationary camera. No 16-client timing claim.

## CAT-03 assisted phone samples

Common pool by Config.Archetypes.forSpecies had runners and jumpers in Birch, plus tricksters in Amber. Used the iPhone 7 preset at 666 × 374, QA setZone/setUpgrade/teleport, QA.catchNear and client Humanoid.MoveTo following the rendered pet after 0.04 s. Requested jumps every 1.12 s when grounded except Moss Bun. Release positions were (45, 4, −344) and (45, 4, −750). Timings are actual server run.inRangeFor against reciprocal fillRate at Boots/Net 0/0 and 5/3.

| Phone chase | Total s | In range s | Target s | Server observation |
| --- | ---: | ---: | ---: | --- |
| [Birch Fawn](r358birch.jpg) | 3.600 | 3.084 | 3.000 | Runner burst 22.49 studs/s |
| [Moss Bun](r358moss.jpg) | 3.383 | 3.002 | 3.000 | Jumper peak hop 1.59 |
| [Dusty Mole](r358dusty.jpg) | 6.566 | 6.185 | 4.597 | Runner burst 27.24 and dig |
| [Lookout Meerkat](r358meerkat.jpg) | 5.784 | 4.620 | 4.597 | Jumper vault 24.8, peak hop 3.57 |
| [Wiggle Grub](r358grub.jpg) | 5.749 | 5.035 | 4.924 | Trickster cut 28.8 |

**AC3 and AC7 partial.** Five successful phone representatives, median actual-to-target ratio 1.023, individual ratios 1.001–1.345. All normal running samples were at or below 16 in Birch and 20.8 in Amber. Zero observations below 0.05 studs/s in running state. No manual keyboard, human phone, all-tricks or sustained visual smoothness claim. An [earlier automation attempt](r358fawn.jpg) started at (45, 4, −286) near a prop and waited 1 s before pursuing. Its direct MoveTo path lost the runner and it refroze at 27.803 s, no grant. This failed route is separate from the five catches above.

**AC8 remains open.** In the first Amber Grub run, one of 74 server Heartbeats and seven of 193 rendered samples were geometrically within 0.8 × radius horizontally for over 0.2 s without InRange. This comparison sampled between server updates and omitted ground height. After adding a separate measurement keyed to each new authoritative trail timestamp and Movement.lastValid position, two further jumping trials caught the grub at 5.018 s held on desktop and 5.002 s on phone. No misses on 17 qualifying distinct server stamps or 366 qualifying client frames in those trials. The first mismatch remains unclassified. Local ping gave roughly 0.30 s rewind. No jitter profile was applied.

Expected fixture warnings included explicitly failed reads. Startup also logged unavailable local experience config and the existing 203785492 asset type mismatch. No changes to gameplay sources or persistent places.
