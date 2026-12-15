# Coordinator handoff — 2026-12-10 (owner: "стоп, зупинись і зроби хендоф")

Integration branch `integration-10` at the commit that adds this file (base a028d30). Spec revision 173,
plan 49/161 done (`node tools/game-plan.mjs status`), World build 70. Rojo serves `integration-10` on
port 34880 (background shell in the old session; restart with `rojo serve default.project.json --port 34880`
from this worktree if the plugin can't connect). Studio id `cd351f3f-987e-4ea5-8d53-aa3414c0c121`
(place 91425961797923), left in Edit mode (the B71 Play was stopped). All agents are stopped.

## Goal right now (owner, in this order)

1. **Close features.** 0 were closed today; the owner is unhappy about it. The independent closing judge
   wrote `docs/qa/CLOSING-2026-12-10.md`: why nothing closes (dependency chains, missing phone evidence,
   stale evidence, qa-self verdicts) and a ~90 min Studio batch that can close up to 15 features
   (TAL-01, HDL-01, ALB-01, SCAR-01, SCAR-04, TTL-01, ACH-01, EXH-02, SKL-01, ZON-10, RAR-01, TRD-01,
   TRD-02, CNT-01, JUI-01). The offline blockers it listed are fixed and merged (bd67bcb, a028d30).
   **Next: run that batch (B71) from the start**, then an independent judge scores it and runs
   `game-plan done`.
2. **Anti-cheat + RBAC gate the release** (DECISIONS 7d221ae). Merged: SAFE-01 (contracts, fuzz),
   SAFE-03 (suspicion score), SAFE-05 (kill switches). Codex judged the SAFE-03 and SAFE-05 tests
   **inadequate** (`docs/reviews/2026-12-10-codex-tests-SAFE-03-SAFE-05.md`), including real defects:
   malformed kill-switch state treated as known (can open trade), admin writer defaulting a bad scope to
   `all` / bad minutes to untimed, two joins sharing a suspicion session id, queued signals lost on an
   early leave. Fixes are in progress on paused branches (below). Then SAFE-06, SAFE-02/04/07/08,
   SAFE-09/10, RBAC-01..03.
3. **Last pet mechanics (rev 173):** CAT-05 flight (in progress, paused), then CAT-06 stun.
4. Heartwood polish, secrets fully hidden, phone UI.

## Paused branches (WIP commits; finish, check, merge)

| Branch / worktree | State | Next |
|---|---|---|
| `feat/cat-05-flight` (`.claude/worktrees/cat-05`, WIP 5ae09db) | CAT-05 flight half built; was adding the cover field to catch_sim | Resume: finish per CAT-05 ACs, tests, mutation table, `docs/reviews/CAT-05-tests-brief.md` |
| `fix/safe-05-review` (`safe05-fix`, WIP bab22bd) | Codex SAFE-05 findings: was waiting for the full suite; also owns B70 F2 (SecurityFuzz `sent > 300` → derive the planned count) and F3 (KillSwitchEngine needs `Trade.clearForTests` before the second `openTrade`) | Check what is done vs the review list, run checks + mutations, fill Resolution |
| `fix/safe-03-review` (`safe03-fix`, WIP 64d8323) | Codex SAFE-03 findings: persistence races half done | Same; S3-M1 needs a spec revision (as-built detector wording) |
| `fix/secrets-hidden` (`secrets-hide`, no commits) | not started | Gate ALL secrets in the LogicLint far test and hide each (lantern path 16–32 %, starStones#3 33 %, toad 17 %, owl hollow 9 %, tide bell 8 %, echo cave 8 %, lunchbox 4 %); build 71 |

B71 left 24 images in `docs/qa/img/b71/` (committed with this handoff) but no report; treat them as
unscored and re-run the batch.

## Done today (merged into integration-10)

- Spec revs: 166 anti-cheat/RBAC, 167 escape tricks (merged as 172), 168 daily removed, 169 item
  inventory (paid vs earned; earned not tradable), 170 Spark median C (C 3700 / C+ 2300 / B 1400; default
  grade C), 171 catch-up (phone HUD, phone row cards, Epic Eye → Epic, 8 Scar lore lines, SAFE-05 ids),
  173 flight + stun (12 vetoable defaults in DECISIONS).
- Escape tricks felt (blink 18–24 marked, dig short/unpredictable with mound, Heavy charge, Flyer swoop).
- Phone UI: compact info chips top-right on phones, portrait HUD, row cards on phones (PET-03), B68-1
  D1–D11.
- Heartwood v69 beauty + v70 (roots dive into the snow, tip guards, bell hidden, veins trunk→foot, moss
  clumps, bark ridges), sky keeps clear of the tree (clouds fade; aurora guard), boot yields (B70 F1:
  the ~11 s unyielding world build timed out multi-client Studio boots).
- Closing blockers: TAL-01-AC3 test race, comet built from blocks, Keen outline on the drawn ice, sim test.
- Exhibit bob, Scar gold corners, 5 deterministic test failures, floating amber rock.

## Studio evidence today

`docs/qa/STUDIO-B68-1-UI-PHONE`, `STUDIO-B68-2`, `STUDIO-B69` (Heartwood v69 views, phone catch
CAT-03-AC3/AC8/AC9 pass on 667×375), `STUDIO-B70` (SecurityFuzz 12/2 and KillSwitchEngine 3/1, both test
defects; escape tricks all caught, no orbit; clouds OK; aurora does not render in Studio — unverified).
All `judge=qa-self`.

## Open owner questions (defaults are in use)

1. Round shapes in effects (heater beam, catch FX, guide arrows, Core Ice FX, heater models): rebuild as
   blocks? (asked, no answer)
2. Portrait: keep the game landscape-only (default) or support portrait?
3. VIP daily reward: keep (default) or remove like the daily?
4. Inventory: button name "Items", staff compensation always earned, earned never expire, "Earned. Can't
   be traded." tip (defaults).
5. Rev 173 defaults (flight: no landing marker; stun: jump doesn't dodge, 0.8 s, 6 s immunity, 3 per
   chase, none before 25 catches).
6. Income colour on row cards: coins colour kept (spec said muted grey, 2:1 contrast).

## Owner decisions to remember

- Season calendar: for release, not specced yet. Missed season pets via a separate currency: post-release
  idea (POST-RELEASE.md).
- Scar "infected" pets: lore lines only, no label, no system (owner-input 2026-12-10-infected-lore.md).
- Keep 1 of 5 agent slots for the Studio QA driver; Studio never idle; batches, not per feature.
- Owner: you write tests for important systems, Codex judges them (standing authorisation).
- Conventional Commits, no Co-Authored-By trailer.

## Known issues

- Heartwood: fin–trunk joint still stacked plates; fin 3 vein starts 7.9 studs from the trunk; grove
  props down to 24 (part budget 2968/3000); bark-ridge look unseen.
- Aurora not rendering in Studio (B70 F8): investigate.
- Blink mark small on phone at 36 studs (~33 px); dig rarely starts behind cover (2/12).
- 37 known offline `--dom` failures (mostly PetAnim/PetBuilder emulation), unchanged by today's work.
