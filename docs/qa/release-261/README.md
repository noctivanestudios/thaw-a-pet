# R261 · Mock fixture restoration and case delivery · 2026-12-13

**32 cases passed, none failed or skipped.** Two explicitly named Studio guests, −2 and −1, ran the tests in order without profile resets. The existing scratch file used 0/0, Studio, v7 Mock and no LiveDevData. No live moderation, account changes, role assignments, purchase prompts or production writes were attempted.

## Results

| Checks | Passes | Evidence |
|---|---:|---|
| TradeEngine | 19/19 | Both albums remained empty after genuine mock exchanges and crash/reload cases. No retained coins, earned totals or inventory. |
| KillSwitchEngine | 5/5 | Both albums, wallet totals, VIP override, receipts and vouchers matched baseline. Stubbed prompt and simulated receipt only. |
| Recovery | 5/5 | In-memory case plans, replay, stale records, transfer ids and intact-ledger reversals. |
| SanctionWave | 3/3 | In-memory callbacks and fake clock. The send callback recorded fixture requests in a table. |
| SAFE-06 account unfreeze | Separate probe passed | Trade.isOpen true → false → true. One matching audit for each action. |

[Machine evidence](results.json) contains readiness, named case prefixes, the before and after state, changed-field lists, inbox audit and final peer status.

## Reproduction

1. Verify the existing scratch is in Edit, has both startup mute guards and is the only target. The six changed fixture/module files matched the Git blobs at 87396288. All 657 sources and editor buffers matched the current serving tree. Separate Catch and EconomyData work was already present.
2. Start two scoped local guests under the temporary always-muted guard. Require zero game audio sources and playback on both clients and server. Confirm only two explicitly requested Mock profiles, no pending trade, idle characters, a known kill-switch state and trading available.
3. Use `ServerStorage.QA:Invoke("runTests", -2, "<suite>.spec", -1)` once per row, checking readiness before each. Compare saved field values after 0.45 s and again after another 4.65 s. All changed-field lists were empty. Server stats exclude elapsed play time. These are fresh profiles. This run did not compare arbitrary nonempty profiles, client-side caches, journal history or persistent records.
4. On the isolated guest profile, use its verified active Mock session and a private in-memory audit port. Deliver an account freeze, an unfreeze and a second copy of the unfreeze through ProfileStore.Mock:MessageAsync. Supply a synthetic staff-origin message, matching case and reason to the real AdminInbox handler. Both commands appeared exactly once in reviewIds and both audit rows had the correct actor, case, reason and applied status. The duplicate created no third row. The staff UI, upstream role check and published cross-server delivery were outside this probe.
5. Restore the audit port and end only the scoped group. Zero peers remained in temporary groups. Both original guard hashes returned to 1053756795. CollectionLayout, QuickFollow.spec and CollectionController changed through the serving tree mid-run. A fresh check matched 657/657 scripts and buffers. The owner session was never targeted.

## Checks and limits

The fixture changes were checked with StyLua, Selene, Lune compile at optimization levels 1 and 2, Rojo sourcemap and luau-lsp analyze. The analyzer issued a file-watching capability warning and exited 0. No place was built. The scoped server reported 0 errors and 17 warnings. Warning texts were not collected, so their causes remain unclassified. Each guest reported 1 warning and 10 identical Roblox CoreGui BlockPlayerPrompt errors about GetBlockedUserIds for guests. No game script error appeared in the captured errors.
