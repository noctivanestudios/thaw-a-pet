# R246 · f18739aa · 13 December 2026

Both Edit sessions matched 625 source and editor buffers. Only the silent local 0/0 scratch entered Play. The unmodified server QA.runTests runner passed PetAnim 27/27, then EclipseOwlbearArt 1/1 with no lock or TestsSubset left behind. TracePath 37, SideCracks 10, TraceVariety 4 and FractureCuts 2 also passed. 81 total passes, zero skips or failures.

## TRC-05 gameplay

Actual ordinary Small biome blocks in seven zones. A local test profile used server QA teleport, zone access, explicit Heartwood opening for the Peak and the matching base heater for each block. No heat above the required value. Assisted desktop pointer input used BeamQA enter, seams, drive, paint, probe and state. Each stroke followed the measured outline at 1.35 × SPOT divided by the required dwell time, delta-t sampled per render frame. Longer paths used two passes with a deliberate lift. No synthetic melt, timing advance, forced crack or auto-grant. The counts below are local BeamQA observations. Final block disappearance does not establish a subsequent chase or catch.

| Zone | Heat | Shape | Samples | Peak side cracks |
|---|---:|---|---|---|
| birch | 10 | triangle + triangle | 36 + 34 | 6 + 4 |
| amber | 30 | hexagon + star | 44 + 46 | 8 + 8 |
| amber | 30 | square + diamond | 49 + 41 | 9 + 7 |
| amber | 30 | gem | 84 | 15 |
| coral | 100 | circle + shield | 36 + 38 | 6 + 6 |
| coral | 100 | drop | 67 | 11 |
| pine | 300 | square + oval | 45 + 41 | 8 + 7 |
| forge | 1000 | arrow | 69 | 12 |
| grotto | 3000 | pine | 97 | 17 |
| grotto | 3000 | heart | 90 | 16 |
| sanctum | 30000 | peak | 100 | 19 |
| sanctum | 30000 | crown | 107 | 20 |

All 17 closed outlines across 15 unique shapes reached 100%, with identical first and last seam point and no stuck sample. Zero reported off-line melts. The Birch first triangle was released after 65.3% server progress on that line. Four side cracks had appeared and 14/36 bright core samples remained. A crack piece grew from 0.0033 to 0.185 studs. Resuming closed the line, removed its cores and detached its chunk. The second line stayed intact. Full and Low effects on the unbroken face gave 13 versus 7 side cracks and 13 versus 0 glints. Low on the second line showed four static cracks. See r246-birch.png, r246-partial.png and r246-closed.png.

On Amber a 36-frame hold inside the hexagon grew the meter from 0 to 24.10 of 212.5 px without any server melt. See r246-miss.png. The subsequent on-outline star had 257/257 on-line frames, and the meter never exceeded its starting 3.16 px. On both measured breaks the live legacy controls re-enabled in the same observed frame that the camera returned to Custom. Held fade peaked at 0.85 and no character parts retained local fade on exit. The live scan found 259 gold question-mark labels, color #FFC93C. See r246-crown.png for a late unlock.

## Limits and diagnostics

All 19 kinds, including butterfly, moon, spark and parasol, were verified separately through real IceLogic.layout, TraceLogic.state, sample and replay in Studio using TraceHand. Holding the first point closed both sides of the join without completing any whole seam. Every generated 60 Hz hand finished and the report replay matched all samples. These isolated cases did not display the missing live shapes. Physical mouse, phone, real Reduced Motion, live shell and full event cases were outside this run. The first Peak staging attempt returned to the prior gate before Heartwood QA access was opened. After opening, the actual loop passed.

One QA inventory command logged “AssistantCommand:2: attempt to call a nil value” due to missing whitespace in my command. The corrected query succeeded. Studio Assistant logged camera resets on the 12 focus transitions. Mock configuration warnings and asset 203785492 mismatch remained. No gameplay errors. All exact details are in r246-evidence.json. Test hooks removed, heater and Low effects reset, server/client zero game audio sources and zero playing sounds, Play ended, both Edit. Scratch hashes and 62 inhibited guard probes confirmed.