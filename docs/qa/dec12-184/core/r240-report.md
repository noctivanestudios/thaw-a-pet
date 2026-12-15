# R240 · 5c98213c · Core, fresh spawn, art

Both Edit sessions matched 619 managed sources and editor buffers. The only extras in the local 0/0 QA place were ScratchSilence and the replacement RbxCharacterSounds. Solo used the standard guard. The three-player group used the temporary unconditional local guard, mock profiles and the existing Studio-only BeamQA pointer hook at roughly 15 fps. No owner Play. [Measurements](r240-core.json).

## SRV-01 spawn defect

Fresh solo base 1 and three simultaneous new local players assigned 1, 6 and 2 remained at the zero-coordinate LobbySpawn. Checked mock group server positions about 14 seconds after HandoffAt, before any move or grant. Player1 was at (0,7.63,0.18) above the others. Expected pen fronts (−140,3,−104), (140,3,−104), (−140,3,−52). See src/server/init.server.luau placeCharacter around CharacterAdded and LoadCharacterAsync. The timing of final placement needs further investigation. The [real default view](r240-join.png) looks toward −Z with a clear route. The r239-spawn.png camera test pointed +Z at HeatTower.Body.Step2, 8.4 studs from the eye. The fixed C1 is [r239-plaza.png](r239-plaza.png).

## COR-02

Studio QA announced a Core after 11 s, then two fresh starter players traced opposite sides via tools/studio/core-pair.luau. Both saw 5:00 on first melt, the observer saw Now. Server reported one fixed deadline across all 37 paired samples and a clear 127.091 s after rise. Seven lines per phase. Effective workers alternated between one and two. Both phase transitions recorded one worker. All three clients saw three bursts, 24 neon segments and a full Cracked! bar on every sampled terminal frame.

| Role | Reports / lines | Work | Event + catch coins | Full terminal frames | Core Warmth |
|---|---|---|---|---|---|
| Player1, face 2 | 737 / 12 | 55.38% | 221 + 22 | 19 / 19 | Yes |
| Player3, face 4 | 570 / 9 | 44.62% | 178 + 22 | 26 / 26 | Yes |
| Observer | 0 | 0 | 0 | 26 / 26 | No |

Both got a pet and one coresJoined increment. Zero hits on 64,906 projected seam samples or overlap area for the chip pair, seams, visible reactor or wallet on 1967×1124 with 58 px inset and 687×660 with no inset. Chrrxs returned a tiny placeholder, so [the Core shot](r240-focus.png) is a separate solo desktop capture. EventPaceEngine 1/1 included late join and late update refused before cleanup on both Core and Great. CoreIce 13/13, QuarryProfilesArt 1/1, Cnt02 15 passed and GreatIce 22 passed. Cnt02 and GreatIce each skipped one offline source check. The initial probe attempted to read QA before the server finished startup and reported “QA is not a valid member of ServerStorage”. The retry waited for the hook. Studio also logged ConfigService unavailable, asset 203785492 type mismatch and camera restoration. See final group report for teardown and runtime diagnostics.