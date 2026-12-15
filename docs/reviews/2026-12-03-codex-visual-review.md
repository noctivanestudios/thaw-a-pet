# Codex visual review — world rev 3 (2026-12-03)

Requested by the owner ("кодекс sol medium ... окремо також модельки, зони, асети перевіряв через скріншоти").
Reviewer: Codex `gpt-6-sol`, effort medium, read-only, fresh thread. Input: the 12 screenshots in
`art/review/2026-12-03-world-rev3/`, the owner's verbatim sources in `design/owner-input/`, studio
visual rules, `design/CORE_LOOP.md` and `GAME_SPEC.md` §7. Runtime ice blocks are not in the shots.

## Findings and resolution

| # | Shots | Sev. | Finding (Codex) | Resolution |
|---|---|---|---|---|
| 1 | 03, 06–12 | high | From the entry most zones look alike (pale floor, brown path, capped walls, scattered props); landmarks sit too far away to identify on a phone. | partly — pass 1: a large frozen entry grove of the zone's own hero props in every zone; pass 2: groves staggered (one near, one deeper, different sides) so they no longer frame the path. Re-review: still inconsistent in 03/06/08/09 → WLD-02/03 (one unmistakable zone-specific group per entry). |
| 2 | 03, 06–10, 12 | high | Several zones read as "themed place with snow on top", not caught by the Great Freeze: palms, forge seams, mushrooms, gold trees carry little ice. | partly — pass 1: 40% of tall props in an ice shell (+ chunk); pass 2: icicles under wide crowns and caps. Forge seams and palm crowns still read unfrozen → WLD-02/03. |
| 3 | 05 | high | Barrier preview: the three silhouettes look alike, the ice is hazy, rarity markers small and floating; a tree cuts into the approach view. | partly → improved — pass 1: three outlines from the next zone's rarest species in clear rarity-tinted glass blocks, approach kept clear; pass 2: swimmer dives (tilted), sitter faces the player, gem on an ice socket, frosted backing panel. Shots `-after2/05`. |
| 4 | 01–02 | medium | Lobby quadrants are broad and empty; the Heat Tower is a plain column with a flat yellow top; it does not explain thawing. | partly — pass 1: Heat Tower rebuilt (iron column, glowing coils, caged core, embers) + melting ice with puddles and sprouts; pass 2: six larger melt scenes. Quadrants still sparse → WLD-01. |
| 5 | 08, 11 | medium | Pine Ridge and Polar both read as snowfield + conifers + blue crystals. | resolved (re-review) — Polar: 14 ice clusters, ice-first hero list; Pine keeps conifers and timber. |
| 6 | 01, 04, 06–12 | medium | Repeated wall caps and evenly spread small props make the route feel like rectangular pens. | not resolved — walls and small-prop spread unchanged; deferred to WLD-02/03 (wall height variety, themed recesses, regrouped clumps). |
| 7 | 07, 10, 12 | low | Small coral pieces, tiny mushrooms and gold spheres read as coloured blocks at phone scale. | partly — small props in Coral/Grotto/Sanctum scaled up; pass 2: Sanctum urns rebuilt as vessels (foot, belly, gold band, neck, lip, handles). |

Verdicts (Codex): lobby larger and navigable but sparse; zones have distinct palettes but need stronger entry silhouettes and an even freeze; barrier name and price clear, preview weak; landmarks promising, repeated small props feel procedural; paths readable, but desktop Edit shots cannot prove phone readability.

## Re-review (Codex, same settings, after pass 1)

Codex compared `art/review/2026-12-03-world-rev3/` with `-after/`: #5 resolved; #1, #2, #3, #4, #7 partly; #6 not resolved. New problems: a huge Forge spire in the foreground (medium), two enlarged pines framing the Pine path like gateposts (medium), an oversized frozen palm drawing attention from the Coral landmark (low). Verdict: one more focused pass before treating the world as final; phone readability cannot be judged from desktop shots.

Pass 2 (shots `art/review/2026-12-03-world-rev3-after2/`): tall heroes in entry groves grow at most ~1.5x (spire, pines, palms smaller), groves staggered, barrier poses/gems/backing, icicles on crowns, urn vessels, larger lobby melt scenes. Lint 0 in all 9 areas, tests 16/16. The beautify loop allows three iterations per change; the third is kept for the WLD-01..03 passes, where the open items above (#1, #2, #4, #6) are the acceptance input, and phone readability is checked in the Device Simulator.
