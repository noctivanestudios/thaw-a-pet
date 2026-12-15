# First ice, flight paths and peak balances | December 13

## First thaw

28790f50 tests the projected centre and up to six inset points on the rotated block against the real ice picker. Only the first tap uses this search. The hand in tracing mode still points at the seam. Independent review found three more ways to offer a tap that could not start a thaw. 48a3b45a checks the two character sight lines while ranking blocks in reach, rejects pixels covered by active HUD buttons, and suppresses the tap prompt while the visual is still loading. The server remains authoritative. ae403a29 asks the player to centre the ice when no probe succeeds, including when the entire target is behind controls.

Guide, Beam and TracePath passed 73 offline cases. In Studio at 48a3b45a all 604 Edit sources and drafts matched Rojo. Detached Guide passed 12/12 and 13 controller probes passed. Blocking both rays selected an alternative, and either open ray retained the target. Active controls moved the aim 47 px in the test layout. Hidden controls left it centred. At ae403a29 all 604 sources and drafts matched again. All 15 detached probes passed. Fully covered and off-screen ice hid the hand and displayed "Center the ice on screen". The tap prompt and hand returned when the target became visible. The probes used real camera projection and GUI objects with simulated intersections. No live touch, rendered hand alignment or Play session was tested.

## Flight

724b9994 caps the final gap sample at 12 studs. A trench beginning at 12.1 no longer triggers a flight while one at 11.9 does. Independent review led to 62980cb4. A second tall wall no longer costs a second body radius after the landing check, and the last of three attempts can try a shorter viable landing. The two reproduced cases land at 18.8995 and 16 studs respectively. 8191766e keeps the first decision available for sensed cover about to come into range. It never holds for more than one retry. Flight passed 39/39 offline and 38/38 detached Studio cases with one offline-only source check. Catch, Flight, CatchLag, Encounter and Slick passed 102 cases offline.

Run `lune run tools/sim/catch_sim.luau --cover --runs 30`. The [paired report](flight.md) exits 1. Compared with [the previous run](../r205/flight.md), all 1,320 chases in each arm still ended in catches. Flights increased from 563 to 635, with no stuck, landing or arc failures. Kilncoil flew in 47% of chases, up from 42%. Cloud Courier moved from 19% to 28%. Aurora Princess rose from 10% to 21% but median gain fell from 2.6 to 0.3 studs. Seven species miss 50% flight share and all eleven miss 10 studs of gain. Manta Glider's rounded 10.0 was 9.968. Path failures rose from 46 to 48, for 66 failed checks in total. CAT-05 remains open.

9b7e4f80 adds an optional shadow check for missed take-offs during retries and displays more precise gate misses. Use `--windows --cover --focus manta_glider --runs 30 --felt` for diagnostics. A focused run does not replace the paired gate.

## Economy

09e4b00b measures the collector peak through the requested cutoff even when a trace or walk continues beyond it. The entire action still accrues income. Seed 21 at 60 seconds measured 15.3 instead of 51.6. Regression cases include active boosts. All 90 Node tests and the 200-seed standard economy check passed. Zones 1–3 reported 87 seconds, 2.6 minutes and 3.4 minutes against the four-minute threshold. No production payout changed in this pass. The [separate extreme case](../joint204.md) still needs investigation.

The final local build passed formatting, lint, types, compilation of 600 files and Rojo build. No release checks were signed from simulated input.
