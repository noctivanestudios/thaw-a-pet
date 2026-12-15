# December 13 | Pet silhouettes and gameplay regressions

## Card readability

[Original cards](r205/baseline.png) | [Revised cards](r205/after.png) | [Closest pairs in color](r205/pairs.png) | [Audit](r205/summary.json)

50a3d54f raises Forge Golem Pup's muzzle above its chest core, enlarges Prismquill's crystal fan and lowers its head, and gives Puffin Scout a bright eye mask, swept wings and wider feet. The three comparisons against Polar Cub, Barkquill and Moon Owl moved from 0.8006 to 0.7699, 0.8071 to 0.7717 and 0.8180 to 0.7307 respectively.

The 156-species export completed all 936 variants, up to 40 parts. Independently fitted 64 px masks in front, three-quarter and side views yielded 12,090 normal-variant pairs. Four averaged at least 0.80. The highest was Aurora Princess with Princess Boris (internal ID sir_briar) at 0.8114. These are geometric comparisons. They cannot establish recognition by players. The three changed models passed geometry checks at 0 and 5 stars, and 153 motion checks across 17 states at 10, 30 and 60 Hz. Studio PetAnim passed 27 cases and PetBuilder passed 29.

## Pursuit test

7546679a rejects simulated pursuit waypoints inside props beside expanded hazard corners. In the Forge flight-off run with seed 63007 the controller had been trying to reach a point inside a tree until it lost the runner at 34.8 s. Removing the check reproduces the failure. This change only affects the simulation.

Run `lune run tools/sim/catch_sim.luau --runs 30 --cover`. The [full comparison](r205/flight.md) still exits 1. All 1,320 pursuits in each arm ended in catches. The flight arm had 563 flights with no landing or arc faults, no stuck cases, no ticks inside obstacles and no out-of-bounds ticks. Kilncoil flew in 42% of chases with median path gain 7.1 studs. Targets remain 50% and 10 studs. Repeated loops and orbits still exceed limits. Two experimental steering changes worsened gain or orbits and were discarded.

### Turn direction and cover queries

In one more experiment a runner reversing by at least 150 degrees preferred a clear swing opposite its previous bend. The base loop check passed both ways. In the full cover test both versions had 46 failed path checks. Kilncoil still flew in 42 percent of chases and its median path gain fell from 7.1 to 7.0 studs. The steering change was discarded.

The offline pathfinder now reuses the fixed cover rectangles, reachable corners and directed visibility between those corners for one chase. It still tests the moving owner and pet on every call. Both complete 2,640-chase reports before and after e66be2db had 13,054 bytes and the same SHA-256 prefix `2a367c467a`. An independent one-seed comparison also matched byte for byte. The remaining failures are unchanged.

## First thaw

9714451c bases the initial hint dismissal on replay of local samples against the confirmed layer. An early predicted melt on a stale layer cannot retire the hand. A replay that actually melts ice retires it even if prediction had no effect. Later snapshots do not revive it. Offline Beam, Guide and Ftu01 passed 46 with one skip. Studio ran four detached Beam cases with 5,655 assertions. Eight 40 ms inputs on stale ice predicted 0.24 but left the confirmed 50% unchanged and the hand visible. Inputs on the correct layer moved it to 56% and hid the hand. Focus and contact were mocked. The real touch path remains open.

## Shared events

3b3908d1 counts only players with positive work who are still in the server. Lifting the beam keeps their contribution. If everyone leaves, the outcome reports zero remaining participants. The regression observed 2, 2, 1 and 0 with both work records preserved. No difficulty or reward change. Offline CoThaw, CoreIce, EventPace, GreatIce, Cor03 and both engine suites passed 65 with five Play-only skips. Studio detached CoThaw passed 14 of 14.

At 3b3908d1 all 604 Studio Edit sources and 604 drafts matched Rojo. The local build passed formatting, lint, type checks and compilation. These checks used no live profile or new Play instance. The [evolution pacing and UI checks](rev204.md) still apply.

## Visible hand and controller input

At fae3fd5f a visible tutorial hand wins the no-pointer F and R2 fallback. The guide measures surface distance, so a wide block may be closer than a narrow block whose centre wins the normal forward-biased score. A pointer hit still wins. A changed reservation, lost heat, a crack or a cooldown removes an invalid suggestion and hides an obsolete Keen Nose marker without waiting for the next server scan. With no usable choice, pressing thaw still gives the original refusal cue.

Independent review found a full co-thaw block could win over usable ice. b78279bb reuses the server's join rule against replicated helper IDs. It preserves re-entry and the event exception. The holder's private setting and final validation stay on the server. For player 7, helpers 3 and 17 gave the alternative target. Helpers 3 and 7 allowed re-entry. Core Ice with helpers 3 and 4 stayed available.

Six offline suites passed 103 tests with one Play-only skip. The 600-file build passed. At b78279bb all 604 Rojo scripts and all 604 editor drafts matched. Detached Studio Guide tests passed 11 of 11. An additional 11 controller scenarios at fae3fd5f exercised the hand, pointer priority, reservation changes and Keen. They used simulated inputs, camera and drawing. Real controller and touch runs remain open.
