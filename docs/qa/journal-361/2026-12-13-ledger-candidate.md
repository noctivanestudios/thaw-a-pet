# ANL-02 ledger storage experiment | 13 December 2026

**Release status stays open.** This follow-up starts from `5d01dab0`. Both writers still store the ordinary version 1 or 2 ledger. The opt-in experiment under `tests/` changes no game or admin code. It has no storage port, feature flag or external dependencies.

## Compatibility boundary

- `src/server/Data/TradeStore.luau` passes the ledger directly to the conditional write, validates the winning value with TradeJournal.isLedger and exposes the original shape through read. The existing validator requires a named version, state, sides and pet cards. PetProvenance.valid requires string IDs in every parent and recent-trade list. Numeric dictionary references cannot pass that check.
- `src/server/Data/TradeJournal.luau` consumes the named pet fields on recovery. Dropping the recent-trade fields to reduce size would break ownership tracing. `src/server/Data/PetReg.luau` follows each pre-transfer card's previous ID to cross the six-transfer cache boundary.
- `admin/server/Reader.luau`, `Locked.luau`, `RecoveryKind.luau` and `CaseKind.luau` read trade values directly. Admin reversal and recovery can write decisions separately from game servers. Updating only the game reader leaves old and admin servers unable to interpret a new record.
- In tests, the current TradeJournal.isLedger rejected the candidate and the unmodified PetReg.transfer found no card in it. The test-only decoder reads both legacy versions and returns the exact original object structure for a valid candidate. That establishes a one-way migration path. Old readers cannot consume new records during a rolling deployment.

## Measurements

Sizes are bytes of JSON from Lune's HttpService shim. TradeAudit.spec creates the normal decisions through TradeJournal.commit and injects a lost acknowledgement. Additional ancestry and audit stress cases modify copies of the resulting in-memory fixture. No live data was used.

| Fixture | Existing JSON | Candidate JSON | Result |
| --- | ---: | ---: | --- |
| 6 + 6 pets, six prior transfers per pet, 36 distinct IDs shared by pairs | 5,152 | 2,554 | Exact round trip |
| Same offers, all 72 transfer IDs distinct | 5,152 | 2,998 | Exact round trip |
| Uppercase and lowercase UUIDs, all reversal suffixes and tail bits | 5,152 | 2,998 | Exact round trip |
| Mixed vouchers, optional fields and admin metadata | 4,280 | 2,455 | Exact round trip |
| 72 distinct transfers plus four distinct evolution parents per pet | 6,496 | 4,080 | Exact round trip |
| Same ancestry plus 200 ASCII characters of audit text | 6,708 | 4,292 | Explicit refusal, original unchanged |

The under-4-KB criterion is strict. A candidate of 4,095 bytes was accepted. At 4,096 bytes encode returned no value and reported the required space. The measurements cover these fixtures only. Full history plus free-form audit metadata can exceed the target. The first test of the ancestry case reported `[string "tests/TradeAudit.spec.luau"]:207: over budget` at 4,100 bytes. The final candidate omits the constant committed state from its dedicated committed-only envelope and restores it on decode. Aborts keep their historical representation.

## Reproduction and safeguards

Run `lune run tools/sim/run_specs.luau TradeAudit.spec PetReg.spec`. The candidate is only loaded by TradeAudit.spec. It stores card fields in fixed positions, replaces only repeated text with dictionary indexes, combines the existing case and reversal tag with the unused final bits of a canonical ID, and represents integer timestamps as exact offsets from the decision time. Missing fields, legacy IDs, mixed case, income, voucher counts and the original admin reason survive. The encoder checks JSON roundtrip equality before returning a representation. Unsupported fields, a fractional timestamp, malformed packed IDs, a dangling dictionary reference, a future format and an oversized candidate are refused.

Recovered profiles on both sides matched the profiles recovered from the original decision. A second recovery did nothing. PetReg.chain reconstructed eight transfers across alternating ordinary and decoded records, including a reversal, with identical IDs, times, parties and origin. This proves the offline adapter with the existing recovery and chain logic. Studio serialization, admin UI, live DataStores and a mixed-server deployment were outside scope.

## Remaining work

A future rollout would need a common read adapter across all decision, history, chain, audit and admin paths. Keep ordinary writes until every participating reader supports the new form and rollback can preserve readability. Resolve the over-budget case before enabling any writer. This experiment never rejects a player trade or removes provenance. It refuses only to produce an oversized test representation.

## Final verification

The same game and admin sourcemap, StyLua, Selene and luau-lsp commands as the [journal report](2026-12-13-journal-361.md) passed. LSP printed the existing watch-registration warning and no file diagnostics. All 652 files compiled without errors or warnings. The final 13 suites passed **147 tests, 0 failed and 0 skipped**. Local full log `%LOCALAPPDATA%/Temp/ctx-logs/20261213-195107-j361-codec-final-1505.log`.

```powershell
lune run tools/sim/run_specs.luau --dom Journal.spec ReceiptJournal.spec JournalBoundaries.spec TradeAudit.spec TradeJournal.spec Trade.spec Recovery.spec TradeHooks.spec Integration.spec VoucherRepair.spec KillSwitchGates.spec Purchases.spec PetReg.spec
rg -n 'TradeLedgerCandidate|trade-test-1' src admin tests -g '*.luau'
git diff --check
```

The source search returned only the two test files. Earlier development diagnostics included `TypeError: Argument count mismatch. Function 'same' expects 0 to 2 arguments, but 3 are specified`. Passing only the decoded value into the equality check resolved that diagnostic.
