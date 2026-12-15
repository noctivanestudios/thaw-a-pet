# Codex code review — CORE-02..05 (2026-12-03)

Reviewer: Codex gpt-6.2-sol, effort medium, read-only (standing reviewer, one pass per checkpoint).
Scope: `git diff dcb784d~1..HEAD` plus the uncommitted CORE-05 QA change.

| # | Sev | Finding | Verified | Resolution |
|---|---|---|---|---|
| 1 | High | `PlayerData` assigned the migrated copy before `sanitize`; a non-table pet record threw, and the rejection's `EndSession` saved the half-migrated copy. | Yes (code order). | Migrate and sanitise the copy, assign only after both succeed; `sanitize` drops non-table pet records. `Data.spec` covers a bad record. |
| 2 | Medium | `QA.call(isStudio, ...)` trusted the supplied flag. | Yes (server-only Bindable, but the flag could open the gate). | The flag can only restrict: `isStudio and RunService:IsStudio()`. `QA.spec`. |
| 3 | Medium | `crackReserved` granted a pet and Coins before the QA backup, so with `LiveDevData` they would persist. | Yes. | `PlayerData.markQA` before `Ice.crack`. |
| 4 | Medium | `GetProfile` had no rate limit; concurrent invokes each waited up to 30 s. | Yes. | No-argument check, 1/s burst 3 via `RateLimit`, one request in flight per player. |
| 5 | Medium | `TraceUpdate` bucket was 20/s burst 30; §4 says ≤ 15/s. | Yes (spec §4 Remotes). | 15/s, burst 20. |
| 6 | Low | Beam, Boots and Net started at level 1; §4 defines 0–20 / 0–30 / 0–30. | Yes. | Template 0; v1→v2 maps beam to `beam − 1`; sanitize clamps ranges; Beam formulas use the §4 values (0.04/level, 90 × 2.1^level). |

Evidence: `node tools/rbx-check.mjs` PASS; Studio Play TestRunner 27 passed, 0 failed (Data, Guard, PlacementLint, QA, Theme, World specs). No re-review requested (bounded loop: re-check only for High; #1 is covered by a test).
