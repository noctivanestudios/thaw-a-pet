# R353 · Item origins and recovery in Studio

13 December 2026 · Rojo 5173f76a · [Measured results](results.json)

Two fresh solo sessions in the existing local scratch place, Studio 0/0 on dev with ProfileStore.Mock and schema v7. Starter character audio was stubbed and ScratchSilence and SilentSession enabled. The opening and closing checks matched all 664 served sources and editor buffers. The only extra scripts were the two scratch guards. Server and client both had zero game audio sources. Play stopped and both windows returned to Edit. No real purchases, account actions, external writes, saved place changes or owner Play.

## Evidence

| Scope | Result | Observed |
| --- | --- | --- |
| Startup | Pass | Ready with 51 systems. No cyclic require error or stalled startup. |
| INV-02 AC1–2 | Exercised | ItemFreeze 6, Data 15, EarnedItems 7, VouchersEngine 9, TradeJournal 32 passed. |
| INV-02 AC3 | Studio paths passed with isolated recovery and trade fixtures | Seven origin-tagged changes and the paid trade row survived replay exactly once. The sender and recipient were not two simultaneous clients. The case handler used a synthetic subject and copied profile. |
| INV-02 AC4 | Partial | Live scratch item grant, lock, refused unlock, authorized release, repeated review delivery and replicated inventory. No admin-place role sweep, dev-channel online/offline delivery, or rendered screenshots. |
| Recovery | Partial | Recovery 11 passed, 9 skipped with `admin place adapter in Lune`. Real recovery decision logic ran with ephemeral stores separately. The Studio mock entrypoint skips online recovery messages by design. |
| ANA-01 | Partial | Analytics 5 passed including the throwaway eight-step cursor, a source, sink, custom event and retry. No complete same-player journey through biome two, Core, trade and purchase. |

## Reproduction

1. Confirm the scratch guards and 0/0, no LiveDevData attribute, a loaded Mock player, and an empty inventory. Invoke `ServerStorage.QA:Invoke("runTests", player.UserId, "<name>.spec")` for the suites in the JSON. These returned 130 passes, no failures and nine skips overall, including Journal 45.
2. In the running server's Script context, mark the profile for QA. Invoke `achGrant` for birch.found12 twice. Simulate the incomeRush test receipt twice with `Purchases.simulateReceiptForQA` and the same synthetic ID. One achievement grant and one paid receipt applied. The second receipt returned PurchaseGranted with duplicate status.
3. Through AdminInbox.apply add two earned incomeRush and lock one with a reason. Vouchers.use consumed one earned unit, then the paid one. The third returned `Under review`. Unlock without a reason returned `reason (5-200 characters)`. After a valid release, send the same earned incomeRush10 lock twice through PlayerData.sendReview. Two accepted deliveries left one review ID, one handled message and one admin row.
4. Inspect ProfileController.state and VouchersLayout.card after each stage with a transient client script. First the client received the paid and achievement stacks. After spending, the sole remaining incomeRush was earned, frozen and blocked. After release that card was usable and the incomeRush10 card was frozen instead.
5. Use TradeStore.decide with a synthetic committed v2 ledger, a synthetic donor and a two-unit paid Heat Rush transfer. Set the scratch profile's pendingTrade and call Trade.settle twice. The receiver kept two, the pending ID cleared, the trade recorded `vo=paid` with the matching trade ID. Call Journal.flush twice and inspect the stored rows with the QA journal command.
6. AdminInbox.onlineRecovery acknowledges and returns in Mock. Instead run Recovery.preview and RecoveryInbox.receive on a copied profile with synthetic subject 3, isolated StorePort.memory ports and the Recovery.spec role fixture. The copied item operation removes one earned incomeRush. Attempt a denied reviewer, previous revision and changed quantity, then apply the valid pointer and redeliver after copying the resulting profile. Statuses were denied, stale, stale, applied, duplicate. One apply callback recorded one removed unit. The actual player's quantity stayed one. Invoke AdminItems.journalCase twice on the same receipt. Exactly one case event was stored.
7. Append the actual seven item rows and paid trade metadata together through JournalStore.append twice with batch ID r353 to a fresh memory port. Read the pages back. The eight row payloads and all references appear in the JSON.

## Diagnostics

The first transient server probe ran in a separate command VM and returned `AssistantCommand:13: await data`. A Play-only Script joined the game's module context. Destroying that temporary Script immediately after writing canceled a deferred Sync callback. A direct snapshot check in this first session was diagnostic only. The recorded second session kept the Script alive at least 650 ms beyond each operation, exceeding the 150 ms throttle. No forced sync was used on that repeat. All transients were destroyed.

The repeated session reported `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type` on each side, with no game-script errors. The longer suite run also logged one ConfigService load failure each for KillSwitch, Suspicion and LiveOps. Negative fixtures produced refused analytics names, a discounted voucher warning and a QA-forced save failure. Those cases passed their assertions. No live analytics delivery was measured.
