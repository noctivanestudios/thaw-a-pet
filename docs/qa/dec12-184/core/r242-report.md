# R242 · 5c98213c · Great Ice

Same local 0/0 mock group as R240–241. GreatIceEngine 2/2 passed before the real run. Includes the outside-court refusal, expiry/sink, one-end and idempotency checks, plus the zone 8 cursor pace retaining Twin Beam. In the real run the two tracers did not have Twin Beam. QA opened both Heartwoods and set 600 s presence for each. The third player stayed locked. Only QA announcement, position and profile fixtures and the standard BeamQA two-side pointer driver were used. No clock overrides in the live clear.

## SCAR-06-AC5 and AC8

The announcement was scheduled exactly 45 seconds ahead, observed live 45.314 s later on Player1. Both eligible players saw “The Great Ice is rising” once and a crown pulse. Two eligible players, initial n=1, 8 lines × 3. Before melting there was no deadline. Server samples then shared one fixed expiry of 1797171029.402088. Both saw 9:40. Player3 exited focus to the regular status, stopped for about four seconds and re-entered at 9:34. Work resumed, the timer did not restart. Players were not disconnected. Each saw three bursts. Root veins lit 127 parts, buds raised this to 156, and the crown raised it to 187. Both then returned to 0 lit. Locked Player2 received zero Great views, no announcement, no tree reaction, card or reward.

Actual clear in 312.180 s, including assisted repeated passes and release/re-entry at about 15 fps. This single run exceeded four minutes and is not a median measurement. Studio analytics recorded one GreatIceRise, two GreatIceReward and one GreatIceEnd with 2,3,cracked. Each rewarded profile recorded exactly one today and one lifetime. GreatIceLogic.coins matched both amounts using the last pre-reward income. Post-reward income changes, Catch and Milestone credits are reported separately.

| Player | Reports | Lines | Work | Event Coins | Radiant pet |
|---|---:|---:|---:|---:|---|
| Player1, heater 1 | 1,473 | 12 | 51.5257% | 2,473,231,200 | Aurora Princess |
| Player3, heater 12 | 1,390 | 12 | 48.4743% | 2,696,143,347 | Star Koi Dragon |

**Failed SCAR-06-AC8 on both eligible clients.** Each real reveal showed the model for 47 sampled frames, with the correct species and Celestial text. No Radiant identifier or swatch was present in the card GUI descendants, background colors or gradient stops. RevealController.luau lines 545–549 use the variant when building the pet. The card creates no swatch with the #D2A452 Radiant palette. The two real client viewports were 1967×1124 and 687×660. Chrrxs screenshot returned a placeholder, so this result covers the rendered hierarchy, with screenshot review outstanding.

[Server, tree, cards and analytics](r242-great.json) · [Runtime messages](r242-console.json). The three-client group reported no server errors, and warnings for ConfigService and asset 203785492. Guest clients had Roblox CoreGui CreatorType, TopBar, PlayerList and guest block-list errors. The two missing the TopBar warned about HUD join cover timeout and provisional dimensions. Zero playing or game audio sources. Removed all measurement hooks, ended the scoped group, verified both Edit sessions remained and no extra peers. Restored the original SilentSession module and checked 619 managed sources and buffers and the 62-role zero-call silent guard.