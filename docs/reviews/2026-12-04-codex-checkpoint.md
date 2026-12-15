# Codex checkpoint review, 2026-12-04 (main e4fd53a..6593bd5)

Codex gpt-6.2-sol, effort medium, read-only. Scope: pet size caps, starter-block removal and FTUE guide,
per-spawn classes and random block places (rev 20), rarer Epic+ pools (rev 21), Daily reward button
(rev 22). Owner's verbatim requests were given to Codex. Each finding was checked against code before
acting (bounded loop: one pass, no re-review unless High).

| # | Sev | Finding | Verdict | Resolution |
|---|---|---|---|---|
| 1 | High | Free-to-play sim misses zone 4–8 pacing targets after rev 21 (Sanctuary 13.5 h vs 11 h); the rev 21 note quoted all-passes medians as free-to-play | Confirmed (`economy_sim --check` exit 1) | ebbfad9 (spec rev 23): Epic+ income raised (12/40/110/300/900/3,200); sim --check passes, free-to-play first Legendary 31.8 min |
| 2 | Medium | Server trace update checks reservation, distance, movement, timing but not beam contact or line of sight (`Ice.luau` ~649) | Confirmed by the thaw-rework agent (`canTrace`/`onUpdate` checked distance only) | 9ef1f10: server checks the reported beam point against the seam near the head ("off") and line of sight from the head (`canSee`, at most every 0.5 s per block) |
| 3 | Medium | A rolled class with no valid place holds its slot and cap forever, retrying 24 candidates each second (`Ice.luau` ~278) | Confirmed (`pending[key]` never cleared without a place) | Dropped after 30 failed seconds, the slot re-rolls (`PENDING_TRIES`) |
| 4 | Medium | FTUE chip says "follow the arrows" with no trail when the nearest block streams in at 36–50 studs or no eligible block exists (`FtueController.luau` ~179, ~309) | Confirmed by the guide-trail agent | dab4e77/8f39054: the chip text follows what is on screen (arrows only with a trail; "Walk up" at 36–48 studs; "Explore Birch" with no known block) |
| 5a | Low | Gate check uses the block centre only; a block at x = 30.1 straddles the gate buffer (`IceSpawnLogic.luau` ~113) | Confirmed | `inGate`/`inCorridor` take the footprint radius; test added |
| 5b | Low | Birch "fresh" estimate ignores caps (0.344 vs 0.368 Epic) | Accepted as documented: "fresh" is defined as the spawn shares; the "settled" column covers caps | No change |
| 6 | Low | An open Daily card still says "Tomorrow" after the UTC day turns (`DailyController.luau` ~139, ~221) | Confirmed | The card rebuilds when its claimable state changes |
