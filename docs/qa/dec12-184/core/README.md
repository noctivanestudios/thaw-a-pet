# Core Ice | 2026-12-13

Two entrants on opposite faces and one non-tracing observer. Local 0/0 Studio with mock profiles, silent audio and real BeamQA cursor reports. The test driver supplies positions. No synthetic work or reward injection. Multiplayer recordings are instrumented measurements. The pictures come from solo Studio.

| Round | What the run establishes |
| --- | --- |
| [236](r236-report.md) | 20.197 s notice, one toast each, monotonic bar, one 300 s deadline, interval >= 250 ms. Zero-inset HUD and final-frame failures reproduced. |
| [237](r237-report.md) | 65bbdd7a clears the HUD overlap. Paired rewards and Warmth on both. Full bar still too brief. |
| [238](r238-report.md) | Great Ice retains its timer during a Core announcement. Real notice and an independent replay. |
| [239](r239-report.md) | Terminal hold reaches 97/97 full frames solo. Also documents the pen promenade. A wrong spawn position remains here. |
| [240](r240-report.md) | 5c98213c. Three full bars, three phase effects each, zero intersections in 64,906 projections. 55.38% and 44.62% pay 221 and 178 Core Coins. No observer payout. |
| [241](r241-report.md) | 42/42 paired samples agree for heaters 1 and 12. Rested player earns nothing and receives one notice. Separated Core, Catch and milestone income. |

The [phone](r237-core-phone.png) and [inset-free](r237-core-zero.png) pictures scored 4/5 each for readability, contrast and composition in independent Astra review. [Great Ice during notice](r238-great-toast.png) scored 5/4/4 and [terminal](r239-terminal.png) scored 5/5/4. These are simulated viewport checks.

## Reproduce

- Run `lune run tools/sim/core_ice_probe.luau 48`. [All 1,872 layers](core-probe.txt) meet the count for overrides 7 through 19. The 720 dense test layers also cover 20. Normal production stays at 7 Core and 8 Great.
- Run `lune run tools/sim/run_specs.luau --dom CoreIce.spec GreatIce.spec CoThaw.spec EventPace.spec Cor03.spec JoinCover.spec Rar01.spec`. 84 pass, four Rar01 require Play. Includes 16-way shares, rate, warmth, expiry, persisted stamp repair and tier sampling.
- Run `node tools/sim/core_ice_hop_sim.mjs --check` and `node --test tools/sim/core_ice_hop_sim.test.mjs`. Both tests pass. Staying averages four per hour. No simulated hop strategy beats it.
- Use tools/studio/core-pair.luau from two local clients. Compare the work log and wallets before clearing the cooldown via QA. See the linked reports for the exact experiments, failures and warnings.

The R240 join measurement exposes an unrelated character placement race. 303a5350 changes spawn ordering. These captures predate that change.

## Great Ice and the three joins

[Round 242](r242-report.md) exposed a missing Radiant marker. The two granted pets carried the right variant. Neither card identified it. In 4aadcfeb the Great Ice reward row uses the Bestiary's pearl and gold gradient with the label Radiant. Both stay hidden until the rarity reveal. Non-Radiant cards keep their existing row.

[Round 243](r243-report.md) repeated the event from announcement to payment with two active mock players and one locked observer. The event clock was stable across 86 samples and an exit from focus. Both tracers received the expected shares and saw the complete swatch in every visible frame. The same run verified [three joins, a death and fresh join](r243-spawn.json). Their horizontal offsets from their assigned pens were zero. This does not establish a 16-player server size.

The additional EventPace fixture in 5d5d44cb uses the production factor for each event and switches between two, one and two workers in one layer. Their historical work remains. EventPace, CoreIce, GreatIce and Reveal passed all 46 checks.

## R244 | Great Ice solo and Radiant card review

[Report](r244-report.md) | [Measurements](r244-evidence.json) | [Live grant](r244-real.png) | [Transcendent](r244-transcendent.png) | [Phone](r244-phone.png) | [Compact](r244-compact.png)

At bfd45ec9 both Edit windows matched all 624 managed sources and buffers. The muted scratch client cleared in 212.089 seconds. One Legendary Radiant Shieldhorn and 2.4B event Coins. All five regular tiers stayed open, complementing R243 with the clocks closed. No extra award during replays. Pen sign appeared after first release. 47 tests passed, no failures and one offline-only check skipped. Offline Cnt02 and related suites passed 58/58. Rojo build, lint, type, format and compile checks passed (620 files).

Independent review out of five for readability / contrast / composition gave the actual reveal 5/5/4, compact and Transcendent 5/5/5, phone 4/5/4 and fresh join 4/5/4. [Mid-thaw](r244-mid.png) 4/3/4 and [lead](r244-soon.png) 4/3/3. Gold glare lowers contrast and the first guide competes for attention. The latter frame does not show the toast. See R242 and R243 for multiplayer evidence. These are desktop simulations of narrow screens, with no physical touch claim.
