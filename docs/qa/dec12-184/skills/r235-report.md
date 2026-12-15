# R235 · Pets, skills, heat and co-thaw

Local Studio 0/0 with mock profiles. Solo f110e325, updated server tests on 983b3a2e. Each sync matched all 617 scripts and editor buffers on both windows. Owner stayed in Edit. No saves. All four multiplayer runtimes reported zero game audio sources and zero playing.

## Fast tap

HudQA.open then PetsQA.tap on four fresh QA grants, monitored for 17 heartbeats. Studio simulated touch at 666×374 and desktop keyboard and mouse at 1967×1124. No physical taps. Phone passed 20/20 at 35–317 ms, including all 7 at 67–85 ms. The earlier defect reproduced in five of seven valid early taps. Desktop passed 10/10, switching between Howl Wolf and Snow Hare, including six at 67–84 ms. Correct model, camera, focus and visible detail retained. Builds returned to Pets, rarity selection and clearing showed 4 → 3 → 1 → 4 cards, and Snow Hare opened again. Its 25-part preview rotated at both 100×100 and 180×180. See r235-hare.png on phone and r235-taps.json for both sets of measurements. Desktop screenshot unavailable. Solo HareTortoiseArt 2/2 and PetsPanel 16/16.

## Three clients

Three explicit local testers. Closed HUD panels, no chase, attempts or Magnet, mock profiles required. QA.runTests sampled 450 ms after every returned result. No drift in the recorded fields. Full snapshots and exact skip reasons in r235-multi.json. Repeated suite runs count separately.

| Suite | Passed | Failed | Skipped |
|---|---:|---:|---:|
| PetMetaEngine | 12 | 0 | 0 |
| OverheatEngine | 8 | 0 | 0 |
| CoThawEngine | 1 | 1 | 0 |
| Ice02 | 10 | 0 | 0 |
| CoThawEngine | 2 | 0 | 0 |
| Ice02 | 10 | 0 | 0 |
| CoreIceEngine | 3 | 0 | 0 |
| Soc02 | 15 | 0 | 0 |
| Ovh03 | 12 | 0 | 2 |
| Stun | 6 | 0 | 0 |
| SkillFx | 15 | 0 | 6 |
| HareTortoiseArt | 2 | 0 | 0 |
| PetsPanel | 16 | 0 | 0 |
| Cnt02 | 15 | 0 | 1 |
| Total | 127 | 1 | 9 |

CoThawEngine first run failed the Grotto helper with “expected true, got false”. Retry passed. See R236 for seeded reproduction. Nine source checks require Edit or offline context. CatchEngine exceeded the 30-second request window with result unknown in this group, rerun asynchronously in R236. Solo logs included ConfigService errors and 203785492 asset type mismatch. Multiplayer clients showed Roblox CoreGui guest and CreatorType errors. Group ended and original silent guard restored.
