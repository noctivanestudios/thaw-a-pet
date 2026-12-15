# R262 · SAFE-07 origin and ledger history · 2026-12-13

## Scope

Two disposable Studio guests (−2, −1) ran under the existing local scratch controller, place and universe 0, v7 Mock, memory-only suspicion records with enforcement off and no LiveDevData. No production accounts, sanctions, staff permissions, live commerce or persistent saves were used. The owner session was outside the test.

The source and editor check matched all 657 managed scripts in the serving tree at startup. The only extra scripts were the scratch mute marker and character audio replacement. A detached EconomyData copy matched the serving JSON recursively. The normalized Git comparison covered 628 Luau and JSON paths under src and tests. It identified 37 concurrent differences from 9b22a371, listed in [results.json](results.json). The direct provenance, migration, registry, store, grant, admin and journal modules and the four test suites matched 9b22a371. This run covers the integrated scratch state, including concurrent shared config and PetLogic changes.

## Reproduction

1. Use only a fresh, isolated two-guest Studio fixture. Keep startup mute, the silent character replacement and the temporary always-muted guard active. Verify Studio, 0/0, no live data, both negative guest IDs, idle clients, loaded empty v7 Mock profiles, readiness of the trade switch and zero playing or game audio sources.
2. Evaluate [probe.luau](probe.luau) once in the scoped server runtime. Guest A receives four real Pets.grant calls with synthetic source and zone arguments, plus three Birch Fawns consumed by Pets.evolve. AdminActions.apply adds the sixth record with a synthetic audit UUID to a deep copy of the profile. These calls check each source contract without replaying the original catch or world event.
3. Trade the six records together between the two working copies. Use real TradeJournal.commit, memory StorePort snapshots, conditional ledger decisions and a synchronous PetReg queue. Reverse the third ledger with its `-R1` identifier and revert metadata, then transfer the bundle three more times. Check duplicate apply, recipient and giver, pending marker, registry row, packed order, parent and audit identifiers, public redaction, JSON size and origin. Compare PetReg.chain against the committed ledgers at hops four and seven. A separate v6 record is migrated twice. Remove test grants and reset guest A to the fresh mock template before running the suites.
4. Run each listed suite via `ServerStorage.QA:Invoke("runTests", -2, "<suite>.spec", -1)`. Check the trade switch, blocked and pending flags first. Compare tracked state after 0.45 and 5.1 seconds, excluding elapsed play time. Record scoped warning and error counts with message text before and after.
5. End only the scratch group and restore its original mute module. Both source and editor buffer returned to hash 1053756795. The final inventory had zero active groups. Twelve files changed in the serving tree during the run. A new comparison matched all 657 sources and buffers after teardown.

## Results

| Check | Result | Evidence |
|---|---|---|
| SAFE-07 AC1 | Passed in this fixture | Six origins, seven real journal commits, 42 pet movements. No duplicate application, stale pending flag, missing input or registry conflict. Legacy migration ran twice with the same 29-byte provenance object. |
| SAFE-07 AC2 | Passed | PetReg 7/7 and TradeJournal 32/32, including backoff, conflicting rows, corrupt inputs, reloads and crash boundaries. |
| TradeEngine and KillSwitchEngine | Passed | 19/19 and 5/5. No failures, skips or tracked state differences after either delay in any suite. |
| SAFE-07 AC3 | Outside this run | A legitimate-history control produced zero duplicate, trade-anomaly or pet-economy signals, cases and score for both guests before, after and following cleanup. No duplicate was planted here. |
| SAFE-07 AC4 | Partial | Both ledger walks for every origin recovered all parties, IDs and times after hops four and seven. No published admin-place UI, permissions or multi-server test. |

### Provenance JSON bytes measured by HttpService

| Origin | Initial | 1 | 2 | 3 | Reverse | 5 | 6 | 7 |
|---|---:|---:|---:|---:|---:|---:|---:|---:|
| thaw | 66 | 91 | 117 | 143 | 169 | 195 | 221 | 221 |
| core | 64 | 89 | 115 | 141 | 167 | 193 | 219 | 219 |
| comet | 67 | 92 | 118 | 144 | 170 | 196 | 222 | 222 |
| great | 71 | 96 | 122 | 148 | 174 | 200 | 226 | 226 |
| evolve | 152 | 177 | 203 | 229 | 255 | 281 | 307 | 307 |
| admin | 98 | 123 | 149 | 175 | 201 | 227 | 253 | 253 |

Every measured object was ASCII. The largest was 307 of 320 bytes, with all three evolution parent IDs intact. No per-pet provenance contained a guest identifier. The public copy omitted provenance. The fourth hop reversed the third and retained the admin audit ID. The seventh retained exactly the newest six trade IDs. The evidence includes the raw identifiers and packed fields. All commits landed within one server second. This fixture covers the supplied source arguments, not every possible zone or synthetic identifier length. Registry writes in the probe use an immediate callback. Asynchronous retries are covered separately by PetReg.

## Runtime observations

- No server errors. No new warnings from the probe, PetReg or TradeJournal. The server ended with 20 warnings. The two clients each reported one warning and ten identical CoreGui guest errors. Full scoped messages and counts are in the evidence. This classifies the repeat run only.
- Thirteen warnings arose during deliberate test conditions. Ten occurred in TradeEngine during crash simulation, failed pending saves, failed ledger attempts, an undecided ledger and a blocked pet removal. The three KillSwitchEngine warnings reported `down (engine test)`.
- Three Player2 warnings reported `[PlayerData] repaired fields for Player2: stats.byRarity[common] from the album` during TradeEngine. Its reload fixtures use direct Pets.grant. This populates the album outside the catch counters in Rewards. TitleLogic reconciles those lower bounds during load. No tracked change persisted after the suite.
- Three experience-config warnings came from KillSwitch, Suspicion and LiveOps in local Studio. The remaining warning on each peer was `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type`. The ID was absent from the searched game source and tests. Ownership of that warning is unresolved.
- Each guest reported `[Roblox][CoreGui.RobloxGui.CoreScripts/BlockPlayerPrompt] CoreGui.RobloxGui.CoreScripts/BlockPlayerPrompt:132: GetBlockedUserIds can not be called for guests!` ten times. There were no recorded game-script errors. Both clients and the server had zero game audio sources and zero playing media at entry and exit.

## Static checks

On the QA branch, StyLua --check, Selene, Lune compile-check and luau-lsp analyze with a temporary Rojo sourcemap passed for the probe. The language server warned that automatic file watching was unavailable. No place was built. The probe clears temporary test inventory and restores a fresh mock template. It is unsuitable for a nonempty profile. The tracked drift checks cover each suite separately after the probe, not every field before the template reset.
