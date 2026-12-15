# SAFE-05 independent test review, 2026-12-13

**Offline switch logic passed. Two-peer coverage and published development verification remain open.** See [commands and results](../qa/2026-12-13-safe-03-05-offline.md) and the [initial review](2026-12-10-codex-tests-SAFE-03-SAFE-05.md). No switches, purchases, accounts, configuration or services were changed outside the fixtures.

| Criterion | Verdict and evidence |
|---|---|
| AC1 | Pass. `KillSwitch.spec` asserts the exact 18 IDs, retired entries, config OR record, scoped expiry, validation boundaries and malformed-state handling. Nine mechanics, two silent pet acts and seven income sources are represented. |
| AC2 | Partial. [R262](../qa/release-262/README.md) recorded 5/5 KillSwitchEngine and 19/19 TradeEngine with no tracked state differences at either delay. The six-mechanic table in `KillSwitchEngine.spec` omits staffInGame, voucherUse and tradeVouchers. New offline cases cover the first two through Guard. Voucher-trade window handling, client notification count and pet act transitions still need two-peer evidence. |
| AC3 | Partial. The offline harness proves mirror arrival at 10 s with the ping disabled and no record read. The engine case uses failing ports, exact startup copy, a grant and a Catch wallet credit. Its final elapsed assertion allows 11.5 s and it does not run a complete catch. Verify measured arrival ≤10 s and a real chase through startup and renewed failure. |
| AC4 | Unverified. Requires two published development servers, all-job and single-JobId changes, two-minute expiry, Creator Hub config-only pause, propagation timestamps and corresponding audit entries for each admin write. This offline run did not use those services. |
| AC5 | Independent review recorded. Open engine and operational gaps below prevent no-findings signoff. |

## Reproduced staff refusal defect

**Medium impact.** With only staffInGame paused, an authorized `open` request produced a staff reply and a refusal audit but the handler reported success. `KillSwitchGates.spec` reported `expected false, got true`. No Guard refusal notification could follow. `382ca6eb` now returns `false, "paused"` after sending the authorized reply.

The updated test runs production Guard, RateLimit, Contracts, StaffCommand and AdminAgent against local services. It asserts one nonquiet refusal payload with dedicated text, one staff reply and one refusal audit. A valid call from a nonstaff fixture produces no reply, refusal or audit. Reopening staff access succeeds while voucher use is paused. The complementary VoucherAction test proves no debit, save or item journal entry while held, then exactly one debit, unlock, save and itemOut after reopening. The client HUD itself was not rendered.

## December 10 findings

| Finding | Disposition |
|---|---|
| S5-H1 | Registry corrected. The scan now requires both silent act reads even if the import disappears. Flight tests cover ending a tell and completing an airborne landing. The stun tests cover lane logic, not a live switch. Verify a paused stun clears an existing effect, suppresses new tells, leaves the chase playable and sends no toast. |
| S5-H2 | `KillSwitchEngine.spec` lines 489–643 cover accept versus decline, cancellation, pre-lock abort and exactly one post-decision settlement with cleanup. `TradeJournal.spec` lines 724–766 check a voucher pause after pending saves. Still exercise `tradeVouchers` with an open mixed offer and a pet-only control and verify state after resuming. |
| S5-H3 | Existing engine tests compare exact state and journal deltas and replay a simulated receipt through `Purchases.processReceipt` while prompts are held. [R261](../qa/release-261/README.md) explicitly identifies stubbed prompts and simulated receipts. New wallet tests prove two held credits per source, zero paid, one notice, CoinPack credit and normal resumption across all seven sources. They do not render each reward toast. |
| S5-H4 | Scheduler tests now cover failed, successful and subsequently failed reads. AC3 and AC4 limitations above remain. |
| S5-M1 | Offline tests cover malformed config and records, reversed mirror completion, stale generations and a ping while a read is in flight. Expected failure warnings were inspected. |
| S5-M2 | Five KillAdmin cases cover omitted and invalid fields, stored preview authority, denied confirmations, channel change and unreadable records. The actual admin UI and published audit delivery remain outside this run. |
| S5-L1 | Literal storage keys, poll endpoints and real handler results are checked. Static scans strip line comments for mechanic gates and the trade body. These checks alone cannot establish runtime dispatch, toast rendering or cross-server timing. |
