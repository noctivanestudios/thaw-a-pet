# INV-01 independent test review

Reviewed `151b3200`. [Commands, results and remaining limits](../qa/vou-389/2026-12-13-vouchers-inventory.md).

| Criterion | Evidence and status |
| --- | --- |
| AC1 | Achievements, EarnedItems and EarnedRush passed threshold, duplicate, cap, backfill logic and reload cases. Nine 10-minute and two 15-minute earned units yielded 120 minutes on use. AchievementLogic adds earned copies only. Quiet server backfill and player-facing reward feedback still need engine verification. |
| AC2 | The [probe](../qa/vou-389/overlap.luau) rejected single and combined gifts through Guard after both simulated players gained trade permission and matching price levels. Empty escrow, exact four-hour cap, one 10-minute event and the unchanged recipient were asserted. Real clients and HUD remain open. |
| AC3 | AdminActions registers AdminItems for the target profile. Default grants stayed earned, direct paid grants failed and the admin path could not consume escrow. Paid receipt processing and TradeJournal use paid stacks. StaffCommand covered the current staff actions. Vouchers and QA check Studio and target eligibility. The probe does not run the staff console or Studio QA commands. |
| AC4 | Desktop, 667×375 and 320-pixel portrait screenshots remain open. Layout calculations alone cannot establish toast merging, chip visibility or touch clearance. |
| AC5 | This review supplements the previous engine evidence and leaves the unrun engine checks open. |

**Coverage finding resolved offline.** Awarding every reward directly establishes the total duration but does not prove eligibility or once-only thresholds. Achievements.spec supplies the threshold tests. The new service probe also grants an earned reward during a pending paid receipt and checks it never becomes transferable. An allowed paid offer serves as a positive control for the policy checks. No implementation defect reproduced.
