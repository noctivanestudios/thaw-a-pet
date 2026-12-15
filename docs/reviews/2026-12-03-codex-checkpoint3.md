# Codex checkpoint 3: CAT-02 fixes, HTR-01 judge rounds, pet audit fixes (2026-12-03)

Codex (gpt-6.2-sol, medium) did a read-only review of `fa3dddb..b1c8e1b` on `main`. It was a fresh thread, because the companion found no earlier thread for this session. I checked every finding against the code before acting on it.

| # | Severity | Finding | Resolution |
|---|---|---|---|
| 1 | Medium | A cracked block stays queryable for `CRACK_LINGER` (2.5 s). The runner's ground ray (`Catch.floorY`) and wall sweep can hit the invisible block, and the pointer (`BeamController.blockAt`) can pick it over a visible block behind it | **Fixed.** `Ice.crack` now also sets `CanQuery = false`. `CatchEngine.spec` asserts both flags. Nothing queries a cracked block: removal goes by id, and `Catch.refreezeSpot` only needs live blocks |
| 2 | Low | The busy check only gated the card opening. A card that appeared while the player was idle stayed over the framed block after the player entered Thaw focus | **Fixed.** A card the poll opened closes when the player gets busy and comes back after `CALM_SECONDS` (4 s) of calm. A card the player opened stays until closed. Live check: the card was gone during a chase; the runner ended at 15.8 s and the card returned at 19.8 s |
| 3 | Low | The connectivity test treats `CornerWedge` as a solid box, so a gap in the wedge's empty corner could pass | **Fixed (latent).** No pet uses a CornerWedge today: 0 parts in 120 species x 4 variants, from the offline dump at `b1c8e1b`. `supportOf` now errors on a CornerWedge, so the first pet that uses one fails until it has its true shape |

Also in this round: `Fx.luau` toe pads read `CFrame.Position` instead of `BasePart.Position`. The engine result is the same, but the offline Lune export (`tools/pet-audit`) could not build `puffcap_frog` without the change.

Evidence: `node tools/rbx-check.mjs` PASS; Play tests 174 passed, 0 failed, 1 skipped (the placeholder product id release blocker); no console errors.
