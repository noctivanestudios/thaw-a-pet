# Codex review — landmarks and pens (2026-12-03)

Scope: commits 2b461d8 (pens, nameplates, YOUR PEN) and b5744ca (grounded landmarks, organic water,
barrier without frozen pets). Codex gpt-6.2-sol, effort medium, read-only, one pass (bounded loop).

| # | Sev | Finding | Verified | Resolution |
|---|-----|---------|----------|------------|
| 1 | Med | Sanctum stairs end 6.55 studs short of the top terrace; players must jump | Yes: step 19 front z 6.75 vs terrace 4 edge 0.2 | Stairs follow the terrace slope (1.5 studs per step, 1.5 deep); gap 0.15. Humanoid `MoveTo` from step 0 reached the gate (root y 23 on the 20-stud terrace). `sanctum-stairs.jpg` |
| 2 | Low | Grotto water stands 0.25 above the basin rim; reads as a platform | Yes: pool top 0.95 vs rim 0.7 | Water top 0.75 (flush with the rim), darker neon. `grotto.jpg` |
| 3 | Low | `pen-your-pen.jpg` contained the debug "BB PROBE" billboard | Yes | Recaptured without the probe (probe removed in the same session) |
| 4 | Low | Biome.luau barrier comment still mentions frozen creatures | Yes | Comment updated |

No High findings, so no re-check round. Tests 27/27 in Play, placement lint clean after the fixes.
