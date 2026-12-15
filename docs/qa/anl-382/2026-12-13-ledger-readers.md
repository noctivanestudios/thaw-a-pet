# ANL-02 ledger and recovery review · 2026-12-13

**AC1 fails its size requirement.** A normal 6+6 trade of evolved pets exceeds 4,095 bytes even after removing every field except identity, species and the core provenance data. AC2 still needs a multiplayer test and admin console session. This review used local Lune memory ports. It changed no runtime code, stored profile, schema or launch criterion.

## Size proof

The [previous experiment](../journal-361/2026-12-13-ledger-candidate.md) included four-parent ancestry and free-form metadata. This fixture uses three parents per evolution as `PetLogic.planEvolve` requires. It selects twelve long identifiers from the active species catalogue, supplies three ordinary one-star pets for each evolution, stamps `PetProvenance.origin`, and makes six prior single-pet gifts per result through `TradeJournal.commit`. The final deal is a normal 6+6 commit with 72 distinct prior transfer IDs, 36 distinct parent IDs, no vouchers, no admin reason and no nicknames. All 108 references are already packed to 23 characters. The two mock accounts have different ten-digit user IDs, ASCII usernames and display names. Card income and rarity use the actual economy and catalogue functions.

| Representation | JSON bytes | Reader result |
| --- | ---: | --- |
| Existing V2 decision | 6,353 | Accepted |
| V1 with only the empty voucher fields omitted | 6,313 | Both sides recovered identically, second recovery did nothing |
| Array of just `id`, `sp` and `pv.{o,t,h,p,tr}` for all twelve cards | 4,310 | Lower bound only. Omits even the side objects, server, time and decision envelope |
| Existing test-only `TradeLedgerCandidate.encode` | 4,194 | `over budget` |

The 4,310-byte projection omits rarity, income, source, obtained time, variant, size, stars, Spark, zone and server details. Even subtracting the two array delimiters and eleven separators leaves 4,297 bytes. V1 and V2 readers consume named fields, refer to pets by their full keys and expect individual strings for parents and previous trades. Changing the field names or reference encoding requires updated readers. This is a counterexample to a universal size guarantee with the current readers. It does not rule out a coordinated format migration. No record was dropped or truncated.

## Reproduced defects

The initial test commit on `382ca6eb` was `572814cf`, integrated as `d925c7f6`. Runtime fixes were supplied separately. All observations below refer to synthetic data.

| Severity | Reproduction and effect | Retest |
| --- | --- | --- |
| High | After a trade, assign a local nickname to a received pet. Run a confirmed SAFE-09 `tradeRevert` or `restoreGiven`. `Recovery` copied the held record for its stale-preview check. `RecoveryKind` also saved that private record in the ledger. The received profile stayed clean. Usernames, obtained time, rarity, income and decision metadata were absent. There was an independent admin audit. | `95085a3c` writes a separate audit card. Both raw decisions include audit details without the nickname. |
| High | View a prior reversal in `Reader.ledger`. Four synthetic V1/V2 cards exposed private nicknames on `95085a3c`. | `3f4d9556` returned zero of four, preserved both source decisions, retained acquisition dates and supported both profile recoveries. |
| High | The revert preview in `Locked` returned the original card again, even when the preview was blocked. `Handler` returns this view on success and refusal. A SAFE-09 reversal uses a UUID, so the suffix-only check also allowed a nested reversal preview. | `8df1260e` passed. No nickname in the accepted or blocked preview. It refused absent provenance, legacy origin only, empty transfer history, a top-level `revert` marker and nested `m.revert`. The positive control used a real current `TradeJournal.apply` record. |
| Medium | Both recovery operations left each partner's committed index record `open` even after replay. An admin would see an unresolved entry. The separate trade counter remains a rollback safeguard. | `95085a3c` reconciles both entries during audit, including on retry. Each of the two final index writes was independently refused for each operation. All four interruptions reported `audit pending`. A fresh preview and commit preserved the profiles, original decision and reason and left exactly one audit. Reopening both markers then replaying also repaired both without duplicates. |
| Medium | Supply a valid 33-byte fixture display name made of eleven three-byte characters. `TradeJournal` cut the name at 32 bytes in the middle of a code point. `isLedger` still accepted that malformed in-memory decision. | `95085a3c` retains the 30-byte whole-character prefix. An exact 32-byte name survives unchanged. Roblox account-name rules and live persistence were outside scope. |

## Reader coverage

- Game settlement uses `TradeStore.decide` and `TradeJournal.isLedger`, `apply` and `recover`. Both sides recovered after a JSON round trip. `Trade.settle` and `resolveLater` consume the decision and write individual indexes. `TradeStore.read` feeds QA and `PetRegistry`. All twelve seven-hop `PetReg.chain` walks crossed the six-entry cache and reached the original three parents.
- The admin `Reader` lists both partner IDs and pages a chain six hops plus one. The probes call the actual `RecoveryKind` and `Locked` preview functions, with private sessions and local ports. They also exercise the new reader on old records. No admin reversal was run against external data.
- Source inspection covered `CaseKind`'s ledger branch evidence, `Recovery` and `RecoveryKind`'s receipt and identity checks, the ordinary `Locked` conditional decision writer, its rollback counter and index checks, and the trade dialog in `AdminApp`. These consumers expect the ordinary object shape. No new decoder was installed.

## Reproduction

```sh
lune run docs/qa/anl-382/ledger_review.luau
lune run docs/qa/anl-382/ledger_legacy.luau
lune run tools/sim/run_specs.luau --dom TradeLedgerBudget.spec Journal.spec JournalBoundaries.spec TradeAudit.spec TradeJournal.spec Trade.spec Recovery.spec TradeHooks.spec Integration.spec VoucherRepair.spec PetReg.spec
node tools/rbx-check.mjs
rojo sourcemap admin.project.json --output admin.sourcemap.json --include-non-scripts
stylua --check admin docs/qa/anl-382
selene admin docs/qa/anl-382
luau-lsp analyze --platform=roblox --formatter=plain "--definitions=@roblox=$HOME/.roblox-agent-kit/globalTypes.None.d.luau" --sourcemap=admin.sourcemap.json admin
lune run tools/compile-check.luau admin docs/qa/anl-382
```

On the game tree of `3f4d9556` with the new budget test, rbx-check passed all checks including the temporary Rojo build, compiling 673 files without errors or warnings. The admin sourcemap, formatting, lint, type checks and compilation were repeated on `8df1260e` with the final probes. All 16 files compiled cleanly. Luau LSP emitted only `client does not allow didChangeWatchedFiles registration - automatic updating on sourcemap changes disabled`. Both probes passed and the 11 suites passed 117 tests with zero failures and zero skips. The index suite checked idempotence and the 5,000-entry cap. The local summary log was `%LOCALAPPDATA%/Temp/ctx-logs/20261213-202447-anl382-recheck-4298.log`.

Selected original diagnostic text from the probes before the fixes follows. The legacy four-card check includes both actual V1-shaped and deliberately contaminated V2-shaped fixtures. The six-card result counts both the accepted and blocked V2 preview responses as well as the V1 reversal.

```text
FAIL tradeRevert: recovery ledger contains private nickname
FAIL tradeRevert: missing time, rarity, income or username fields
FAIL tradeRevert: missing server and reversal metadata
FAIL tradeRevert: index remains open for 5010000001
FAIL tradeRevert: index remains open for 5010000002
FAIL tradeRevert: retry left stale index for 5010000001
FAIL tradeRevert: retry left stale index for 5010000002
FAIL restoreGiven: recovery ledger contains private nickname
FAIL restoreGiven: missing time, rarity, income or username fields
FAIL restoreGiven: missing server and reversal metadata
FAIL restoreGiven: index remains open for 5010000001
FAIL restoreGiven: index remains open for 5010000002
FAIL restoreGiven: retry left stale index for 5010000001
FAIL restoreGiven: retry left stale index for 5010000002
FAIL display name cut inside a UTF-8 code point
4/4 old cards expose stored nicknames to Reader.ledger
6 cards expose stored nicknames in revert preview
```

The passing lower-bound test demonstrates the size blocker. It does not certify AC1. AC2 requires two test accounts, one completed and one aborted trade, both lists in the console, the displayed card and server fields, and a matching `tradeTry` reason. No Studio, published data, real sessions, live permission checks or mixed-server deployment were exercised.
