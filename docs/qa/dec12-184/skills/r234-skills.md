# R234 · SKL-01 phone · fd9bc253

One Studio local 0/0 solo mock, original silent guard. Studio simulated iPhone 7, landscape 666×374, PreferredInput Touch. QA server grants and follower selection, HUD open + PetsQA card tap, no hardware gestures. Each follower was active for the visible detail observation, 60.2 seconds or more. The valid runs totalled 68,652 RenderStepped samples over 1,144.05 seconds. No visibility loss, text changes, clipping or observed movement and radius attribute drift during valid runs. These are caption and persistence checks. Individual skill effects were sampled separately below.

| Follower | Actual line | Pixels used / available | Frames | Hidden / clipped |
|---|---|---|---:|---:|
| longsnout | Following: Magnet, every 12 min | 228×18 / 234×20 | 3613 | 0 / 0 |
| golden_monkey | Following: Magnet, every 4 min | 222×18 / 234×20 | 3614 | 0 / 0 |
| silverbirch_stag | Following: Sure-foot, walk +3% | 218×18 / 234×20 | 3613 | 0 / 0 |
| snow_hare | Following: Sure-foot, walk +3% | 218×18 / 234×20 | 3614 | 0 / 0 |
| mist_steed | Following: Sure-foot, walk +6% | 218×18 / 234×20 | 3613 | 0 / 0 |
| manta_glider | Following: Wide net, net +5% | 205×18 / 234×20 | 3613 | 0 / 0 |
| cloud_crane | Following: Wide net, net +10% | 212×18 / 234×20 | 3614 | 0 / 0 |
| cloud_courier | Following: Wide net, net +20% | 215×18 / 234×20 | 3613 | 0 / 0 |
| flare_fennec | Following: Hearth, thaw +3% | 203×18 / 234×20 | 3614 | 0 / 0 |
| solar_phoenix | Following: Hearth, thaw +12% | 209×18 / 234×20 | 3613 | 0 / 0 |
| aurora_princess | Following: Hearth, thaw +12% | 209×18 / 234×20 | 3613 | 0 / 0 |
| howl_wolf | Following: Keen nose, 100 studs | 225×18 / 234×20 | 3613 | 0 / 0 |
| nightveil_kitsune | Following: Keen nose, 140 studs | 224×18 / 234×20 | 3613 | 0 / 0 |
| moon_maid | Following: Keen nose, 160 studs | 224×18 / 234×20 | 3613 | 0 / 0 |
| kiln_tortoise | Following: Steady, drain -15% | 207×18 / 234×20 | 3613 | 0 / 0 |
| radiant_sentinel | Following: Steady, drain -15% | 207×18 / 234×20 | 3614 | 0 / 0 |
| walrus_pup | Following: Frost aura, cooling +4% | 208×36 / 234×38 | 3613 | 0 / 0 |
| beluga | Following: Frost aura, cooling +8% | 208×36 / 234×38 | 3613 | 0 / 0 |
| sir_briar | Following: Frost aura, cooling +8% | 208×36 / 234×38 | 3613 | 0 / 0 |

## Reproduction and additional observations

- The first Cloud Crane attempt returned a cached label hidden for 3,613 frames. A second tap worked. In separate open and close cycles 5 of 7 valid fast taps at 66–85 ms opened detail and lost it at 101–135 ms. All 7 slow taps at 233–318 ms stayed open. See r234-taps.json, r234-crane.png and r234-crane-details.png. The 20 attempts are in r234-rotations.jsonl.
- Longsnout remained the only active Magnet through the natural deadline. Other skills used the second slot. At Forge, 2,290.3 studs from the collector, one magnet collection arrived 721.152 s after activation. Wallet 986 → 40,940, collected 39,954. Stored 39,826.07 at 716.29 s and 51.12 at 723.89 s, refilling to 179.20 at 729.19 s with 25.2803/s income. No time override. Actual world coordinates place the character at Forge despite a stale hub label in the state summary. Sixteen gold dots moved toward the wallet over 56 observed frames with no toast. See r234-magnet.json and r234-magnet-pop.png.
- Howl Wolf selected natural Pebbleback. Four parts, a Highlight and SelectionBox. Viewed over snow and a temporary dark contrast surface at camera distances 20, 50, 90 and 150, character within range. Arrow projected heights about 36, 19, 19 and 19 px. Normal bob and pulse, Low outline transparency fixed 0.05. Focus hid the marker within 15 ms, exit restored by 16 ms. Server retarget after QA reposition took 582 ms and client marker 599 ms. Storing the follower removed the marker in 33 ms. See r234-keen.json, r234-keen-low.png and r234-{snow,dark}-{twenty,fifty,ninety,far}.png.
- Hearth reach ring measured radius 20. See r234-hearth.png. Separate engine and tree checks are in r234-stance-low.md.
- The session recorded no playing or game audio sources. Studio logged ConfigService load failures and asset 203785492 type mismatch. Simulation restored, Play stopped, both Edit sessions matched 616 sources and editor buffers.
