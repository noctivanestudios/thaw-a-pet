# SAFE-04 | Integration checks

R254 ran 56 solo checks, including natural UTC wallet closure on 4281dedd. Catch ceiling is a monitoring threshold only. No two-server dev rollup was exercised. Invalid pet quarantine still needs a runtime fixture.

Evidence in docs/qa/release-254 through release-258 and f0cacd0b. The integrated offline selection passed 295 tests with 5 skips. Both builds passed with zero warnings. This is a working record pending independent signoff.

R339 addresses the missing source-window evidence. Run `node tools/sim/economy_sim.mjs --guard-windows ../guard339.json --runs 12`, then `lune run tools/sim/guard_windows ../guard339.json`. For seeds 1000-1011 the x24 and allPasses scenarios each produced 10,080 one-minute buckets. Peak ratios of Catch / Income / Milestone to the global per-minute envelope were 0.0003515 / 0.02402 / 0.0000200 and 0.0001599 / 0.001910 / 0.0000100. No honest bucket triggered. Independent 2x and 3x injections on each source produced rate and impossible respectively. This exercises inflow, not drift reconstruction from simulated expenses. Node suite 102/102. The wide envelope cannot flag every smaller anomaly. R259 covers invalid-pet repair. AC4 still requires two published dev servers.
