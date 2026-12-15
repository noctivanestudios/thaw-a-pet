# SAFE-02 | Integration checks

The fixture scan and integration checker run on game builds. CI invokes the same checker. Added StaffAdmin and KillAdmin to the denial group so both real console handlers run offline. A post-merge Studio batch and independent audit remain open.

Evidence in docs/qa/release-254 through release-258 and f0cacd0b. The integrated offline selection passed 295 tests with 5 skips. Both builds passed with zero warnings. This is a working record pending independent signoff.

Independent review found no StaffCommand probe in the runtime sweep. The corrected sweep uses read-only open, skips commands with effects and requires all 43 probes. The isolated guard328 worktree on 4ee355db failed the merge gate with exit 1 on src/shared/Staff.luau line 2 (replicated roster) while format, lint, compile and Rojo all passed. Replacing the planted fake table with an empty export passed the identical path-limited check with exit 0. The full integration gate passed too.

Independent Astra accepted the corrected 43rd command probe and R260 57/57 run. R261 ran TradeEngine and KillSwitchEngine back to back. No drift for either guest at +450 ms or +5.1 s. Server warnings (17) were not captured as text on this run. See docs/qa/release-261.
