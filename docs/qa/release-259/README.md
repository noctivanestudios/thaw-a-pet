# R259 · security batch and review locks · 2026-12-13

## R260 retest on 367af15d

**57 passed, 0 failed, 0 skipped across six Studio suites.** The original GetProfile identity assertion, shop prompt failure, hitch timing and blocked second trade were resolved. Both Studio guests were discarded after this batch. See [retest-results.json](retest-results.json) for case names, before and after samples, readiness and teardown.

| Test class | Retest | Evidence |
|---|---|---|
| Remote validation and floods | SecurityFuzz 14/14 | StaffCommand included, both guests answered correctly and the 43-probe check passed. |
| Trade atomicity and duplication | TradeEngine 19/19 | Checked KillSwitch.known and trade readiness before each suite. |
| Kill switches | KillSwitchEngine 5/5 | Active-offer prompt stub and withdrawn receipt recovery both passed. |
| Detection and honest lag | SuspicionEngine 6/6 | A 302.19 ms Heartbeat was seen. The separate sampler saw hitching false inside the initial long frame, then true on 180 samples. The tested freeze matched one system audit case. Release reopened trading and both accounts were unblocked at suite end. |
| Receipts and reversal | VouchersEngine 9/9 | Reran on the synchronous debit observer build. |
| Economy | EconomyGuard 4/4 | Includes references matching real voucher debits. |

The current `node tools/security-audit.mjs` passed the static scan, both Node tests and 258 Lune cases. Its only skip was the Play-only Guard case verified in the initial solo session. StaffAdmin and KillAdmin are now in the registered offline batch. Guard and PurchasesEngine were last run in solo on the earlier revision. Their test files were unchanged. The retest did not repeat the entire original solo session.

**SAFE-04 AC3** passed in solo. **SAFE-06 AC4** has a desktop screenshot of the actual repaired pet and a real picker with simulated partner data. The retest independently opened a genuine two-guest trade and clicked Mine1 through scoped virtual input. It verified the frozen id, a disabled 107.5 × 107.5 control, a grey mask with 0.38 transparency and two visible white lock pieces. The synthetic screenshot and multiplayer measurements support the same visual finding. No multiplayer screenshot is claimed.

**SAFE-06 AC3 online anomaly** was checked separately. In Studio memory-only test mode with local effect callbacks, fromTradeAnomaly changed Trade.isOpen from true to false for guest −1 within 96 ms. One matching system account-freeze audit row was present, guest −2 remained unaffected, and both players stayed connected. Teardown disabled test effects and reset both temporary profiles. No release audit from an actual staff inbox or offline delivery was exercised in this batch.

**Fixture isolation finding.** Measured after a 450 ms settle. TradeEngine retained an album entry for each player. KillSwitchEngine retained one each, plus 675 coins and 675 earned on guest −2. Run on disposable fixtures and reset the profiles between suites until cleanup covers those fields. This run confirmed no pending trade and used the QA reset path before proceeding. These are test-only residue findings. No production data was used.

Scratch started with all 653 source and editor hashes matching. QuickFollow, QuickFollow.spec and CollectionController changed through the serving tree during the run. All 653 matched the current tree on the final check. The original silent module and buffer were restored. Each guest logged the same Roblox guest-only CoreGui errors seen earlier. The server reported zero errors. No temporary peers remained.

## Scope

The solo checks targeted f0cacd0b. The pair used b1bc192d, which added the StaffCommand case and raised the expected probe count to 43. Both started with 653 of 653 scratch scripts and buffers matching the serving tree. Independent encounter changes landed in the scratch Edit tree during solo. This report covers the listed tests and excludes encounter behavior.

The existing scratch place used local 0/0, Studio, v7 Mock profiles and in-memory security records. LiveDevData was absent. The solo session used the original mute guard and the paired server used a transient always-muted module before launch. The original guard and editor buffer were restored to hash 1053756795. No game audio sources or playback were observed on any peer. The owner session was left alone. No real prompts, bans, roles, purchases or remote data operations were used.

## Acceptance

| Criterion | Initial verdict | Evidence |
|---|---|---|
| SAFE-02 AC3 | Blocked | Four of the paired suites had failures. See the batch below. |
| SAFE-04 AC3 | Pass | Tested the repair and per-window ceiling independently in the same isolated profile. |
| SAFE-06 AC4 | Visual evidence | [Pets and detail](r259-frozen.png) and [trade picker](r259-picker.png), both 1890×1080. The solo picker used a simulated partner. |

A real grant was stored in Mock with size 9 and stars 7. PlayerData.reloadForQA twice repaired the record to 1 and 1. The same invalid freeze case survived. One system audit row matched it, with reason “Invalid pet repaired during load”, and the journal contained the freeze. Suspicion stayed at 0 across both reloads. The harness sent the full pet snapshot after direct reload, matching the QA reload path.

The desktop card showed a small orange lock. The detail showed “Under review” in Status and “Under review.” in the existing Evolve row. Both fit. The solo server supplied a synthetic TradeSync session for the real controller, then scoped virtual input opened Mine1. The real pet card was greyed with a white padlock, a 107.5 × 107.5 overlay and Interactable false. No trade happened. The initial visual probe attempted to compare a nil client id from a different execution context. The second probe measured the visible overlay and omitted that identity comparison.

For the ceiling test, after intentional refusal and receipt fault cases, an isolated window began with zero econ.pets signals. Pets.grant recorded 51 thaw arrivals against the cap of 50. Calling the real EconomyGuard.poll with the leaving flag flushed that window and added one econ.pets with reference “thaws 51”, increasing score by 10. Normal monitoring resumed immediately. The earlier suite signals are included separately in [initial-results.json](initial-results.json).

## Initial batch by class

Ran `node tools/security-audit.mjs` under the studio summary wrapper. The static scan and both Node tests passed. Lune passed 246 cases, with one Guard case needing Play. That case passed in solo. Separately, `lune run tools/sim/run_specs.luau --dom StaffAdmin.spec KillAdmin.spec AdminActions.spec` passed 18 of 18. Admin-only logic remained offline.

| Audit class | Offline passes by suite | Studio results |
|---|---|---|
| Remote validation | SecurityContract 22 | SecurityFuzz 12/14 with both guests |
| Floods | Guard 5 | Guard 6/6 including A9. Both SecurityFuzz flood cases passed. |
| Economy | Economy 10, Journal 13, EconomyDays 5, EconomyGuard 3 | EconomyGuard 3/3 from the Guard filter |
| Trade atomicity and duplication | Trade 16, TradeJournal 32 | TradeEngine 0/19 immediately after SecurityFuzz reset the switch reader |
| Receipts | Shop 11, Purchases 25 | PurchasesEngine 7/7, VouchersEngine 9/9 |
| Rollback and reversal | Vouchers 10, TradeJournal 32, Freeze 4 | Included in vouchers and purchases |
| RBAC denials | AdminGate 7, Rbac 5, Sanctions 3, StaffCommand 5, AdminCommands 3 | Offline |
| Kill switches and failure handling | KillSwitch 21, KillSwitchGates 5 | KillSwitchEngine 3/5 |
| Provenance | VoucherRepair 3, TradeJournal 32, PetReg 6 | Public projection triggered a stale identity assertion |
| Detection and honest lag | Suspicion 32 | SuspicionEngine 4/6 |

Unique offline counts exclude repeated class entries. Studio used ServerStorage.QA runTests with a loaded solo profile, then explicit guests −2 and −1. A second profile sample was taken 450 ms after each paired suite.

## Reproduction and diagnostics

1. Run SecurityFuzz on idle guests. The 43 probes succeeded. The GetProfile check compares the pets table by identity while Sync returns Provenance.publicPets. The aggregate assertion also failed.
2. Immediately run TradeEngine. Eighteen cases reported “no invite: TradeInvite starting” and the focus case expected true but got false. The previous suite leaves KillSwitch.known false until the next read. Both guest album counts rose from 0 to 1.
3. Run KillSwitchEngine. Both prompt checks got “ShopAction:unavailable 1” because coinsS is withdrawn even with a fake ID. The first guest retained 173 coins and 173 earned.
4. Run SuspicionEngine. The live hitch case reported “expected true, got false”. The store fixture reported “expected 22 review, got 10 none”. A trade restriction remained in the mock after the hard-signal phase. The subsequent picker invitation failed with trade policy. The follow-up anomaly probe refused the already-blocked baseline.
5. End the scoped group. No guest remained. The paired server logged no errors. Each client logged ten Roblox CoreGui BlockPlayerPrompt guest errors. Solo warnings included deliberate save and analytics failures, invalid receipt and voucher checks, and a client asset-type warning for 203785492.

The [initial machine report](initial-results.json) contains exact suite failures, state snapshots, and signal evidence. No production outcome, published-server behavior or live admin operation was tested.
