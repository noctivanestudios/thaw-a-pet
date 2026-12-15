# Codex audit B: the Followers/QA agent's items (B6, B8, B11, B12, B15a, B16)

Rows and resolutions: `docs/reviews/2026-12-04-codex-audit-b.md`. Code fixes are offline-tested; each needs one
Studio check before its feature's evidence is complete.

## Done offline

- B6 f7afe37 (SOC-01): Daily card on a 320 px frame 3 + 3 + 1 tiles of 80 x 104; tile text floor 18 px
  (`DailyLayout.TEXT_MIN`); tomorrow's tile reads "Next" ("Tomorrow" needs 84 px at 18 px, measured from
  BuilderSans-Medium.otf; landscape phone tiles are 76). Daily.spec 8/0 (3 engine skips).
- B8 fe2e8b0 (FOL-04 area): cull and rank on each follower's own spot; FollowFormation.spec 10/0.
- B11 dcc6331 (EXH-01): join journal engine tests in Exhibit.spec (Studio only; the spec does not load offline
  because HttpService is not emulated, as before).
- B15a 9785f6d (ALB-01/CNT-02): swatches 48 px; Cnt02.spec 8/0.

## Studio checklist (one slot, after the coordinator merges)

1. B11 (EXH-01-AC1/AC3): Test > Clients and Servers with 3 players, LiveDevData true. Run `runTests(userId, "EXH-01")`
   once (arms the journal; test 1 passes, tests 2-3 skip). Put Coins in Player2's collector (pets on show, wait).
   Close Player2's client, start a new client (it comes back as Player2: a rejoin; or Player4 if Studio numbers it
   anew), run again: test 2 passes. For AC3 wait 10 min after Player2 leaves before it comes back (do other checks
   meanwhile), then run again: test 3 passes with the card's stored amount and cap printed. Check the client shows
   the "While you were away" card (screenshot). Player1 is touched by the other engine tests (QA backup), so use
   Player2 for the rejoin.
2. B12 (UPG-01-AC4, ZON-01-AC1): press the real Speed button in the Upgrades panel (mouse or touch), then walk into
   the ZON-01 prompt and buy with real Coins; repeat with two players (each sees only its own change).
3. B16: PET-01-AC1 re-check with the moving size (a huge follower while walking and standing), FOL-03-AC4 with two
   real clients (no stand-ins), HTR-01-AC1 against grip v3.
4. B6: Daily card on a 320 px frame (Device Simulator, portrait) and on the Galaxy A06: no clipped or overlapping
   text, "Next" readable; `TextService:GetTextSize` of the labels at 18 px under the tile width.
5. B15a: Bestiary entry page on the Galaxy A06 and desktop: 48 px swatches, 12 px apart, ring inside.
6. B8: see `docs/notes/FOL-04.md` item 8.
