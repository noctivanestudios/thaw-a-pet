# JUI-01 notes: rarity-escalated reveal and rare-find banner (code and unit tests; Studio checks pending)

Spec §11 Social ("server-wide rare-find banner for Mythic+ (name + pet)", "rare-chase banner +
beacon (Mythic+)"), §8 reveal card (rev 45), QLT-02-AC2 (an S+ catch gets the banner, which never
names the grade). No spec revision: the text already says this; the choices below are recorded in
`design/DECISIONS.md` (2026-12-04 "JUI-01"). Feature status in `design/features.json` is unchanged.

## What exists now

- `Logic/RevealTiming` (pure): the one table of reveal beats (pop, charge, hold, burst, show, out)
  and burst effects (ring, flash opacity, rays, screen dim, rarity stamp, card jitter) per tier.
  Lengths, out beat included: Common 1.5 s, Uncommon 1.65, Rare 2.1, Epic 2.45, Legendary 2.7,
  Mythic 2.95, Celestial 3.1, Transcendent 3.25, Divine 3.35. `FRAME_SLACK` 0.1 s keeps a 30 fps
  phone under the caps (beats step per frame). `Config/Rarities.revealSeconds` is removed.
- `RevealController`: the card plays the beats from that table. From Rare up the name, rarity line,
  coins and New! badge are veiled and the model is a black silhouette in the charge (rim pulses, card
  trembles harder, the screen dims from Mythic); the burst lights the model, flashes the card once,
  draws a ring and rays behind it and stamps the rarity line. RevealLayout and the 0.45 rad/s turn are
  unchanged; no grade, no Best yet!, no explainer (rev 45).
- `Systems/RareFind` (server): a `Rewards.onGranted` hook fires `WorldFx("rareFind", payload)` to every
  client once per granted prize when the pet is Mythic+ or its Spark is S+ (`SparkView.rareFind`);
  deferred so the finder's `BlockCracked` arrives first. `RareFind.chase` (from `Catch.release`) marks a
  Mythic+ runner `RareChase = true` and fires `WorldFx("rareChase", payload)` once. Payload
  `{ id, userId, name, sp, rarity }`, no `sk`. The old fires in `Ice` and `Catch` are gone.
- `Logic/RareFindLogic` (pure): payload, parse and validation, the queue, the lines, the banner layout,
  beacon selection. `RareFindController` (client): the banner and the beacons.
- `tests/Jui01.spec.luau`: 10 unit tests, 2 engine tests (skip offline).

## Decisions (reversible)

- **Skip after the first time is per species:** the card is skippable unless `isNew` (the species is
  new to the player, lifetime). A first Divine of a species always plays in full. Per rarity was the
  alternative; per species keeps every first meeting.
- **Skip input:** tap or click on the card, Q or gamepad B (the "Exit" action). While the card is up
  it takes that press through `HudController.claimExit`, so it never also leaves focus mode or closes
  a panel. A skip before the show jumps to the show with an instant burst; a skip in the show closes
  the card. Presentation only: the server granted before `BlockCracked`, so nothing on the server
  changes.
- **Reveal length** counts from the pop to the card being gone (out beat included).
- **Low effects** (Settings) or `GuiService.ReducedMotionEnabled`: no flash, rays, dim or jitter; the
  ring and the rarity stamp stay. Beacons: 1 instead of 3, no sparkles.
- **Banner text:** "RARE FIND!" / "RARE CHASE!" in the rarity colour, then "Ana found a Mythic
  Amberheart Wyrm!" (pet part in the rarity colour), "You found ..." for the finder, "Ana is chasing
  ..." for a chase. Never the grade. Strings in `UiText.rareFind`.
- **Who sees what:** everyone gets a find, including the finder (after their reveal card closes).
  The chaser does not get their own chase banner. A find removes its own pet's queued chase.
- **Queue:** one banner at a time, 4 s plus a 0.3 s fade, 0.5 s gap, at most 3 waiting (when full, a
  waiting chase is dropped first, else the oldest), entries older than 45 s dropped, each event
  shown once. Paused while the reveal card is open, in focus mode or with a panel open.
- **Place:** 12 px under the top band (Coins pill, boost chips, any FTUE chip), centred in the
  top-centre column (clear of the rail and the player list), at most 460 px wide. On phones it stays
  above the bottom toast row; on larger screens it reserves its height so top toasts move under it.
  Text: header 18 px (phones) / 20 px, line 20 or 18 px (phones) / 22 or 20 px; the line steps down
  a size before it wraps further, and the header drops only when even that does not fit (short phones
  with the boost chips shown). A narrow desktop window whose centre column is under 240 px puts the
  banner under the chat and the player list. Plate `#0E121B`: every rarity colour and the line read at
  4.5:1 or better.
- **Beacon:** depends on rarity only, so an S+ grade never shows before the catch. A Beam (rarity colour,
  40 studs up, faces the camera) plus sparkles over the runner's body; the nearest 3 within 600 studs;
  hidden while a Phantom is vanished; gone on catch, escape or re-freeze ("freezing").
- **No sound yet:** no audio asset in the repo; add a burst and a banner sting with `roblox-sfx` in
  Studio (duck the music, one sound per reveal).
- **Owner question:** an S+ Common reads "RARE FIND! Ana found a Common Birch Fawn!" in Common grey.
  The grade stays hidden by rule; the line may look odd. Options: keep it, or say "a special" for S+
  finds below Mythic (still no grade).

## Verified offline

- `node tools/rbx-check.mjs` PASS (format, lint/types 0/0, rojo build).
- `lune run tools/sim/run_specs.luau Jui01.spec Reveal.spec Qlt02.spec Ui.spec`: 30 passed, 0 failed,
  4 skipped (engine). The layout test runs 13 HUD frames (667x375 phone and the short Galaxy A06/A16
  included) with and without the boost chips: inside the safe frame, 12 px from every reserved zone,
  the band and the toast row, text 18 px or more on phones; a chase line with a 20-character name of
  wide letters, the longest rarity and the longest species fits without truncation.

## Studio steps still needed (coordinator)

Sync with Rojo, then Play. `uid` is the player's UserId; QA calls run on the server.

1. Engine tests: `game.ServerStorage.QA:Invoke("runTests")`. Expect the two `Jui01` engine tests to
   pass (Mythic and S+ grants send one rareFind each, Common and Legendary S none; a Mythic runner gets
   `RareChase` and one rareChase, a Legendary neither).
2. Common timing: `QA:Invoke("thawBlock", uid, "small", "common")`, thaw the block. On the client read
   `PlayerGui.Reveal:GetAttribute("LastSeconds")` (expect <= 1.6, about 1.5), `LastTier` 1.
3. Divine timing: `QA:Invoke("thawBlock", uid, "core", "divine")` (it rerolls up to 400 times, about
   80 % to land Divine; check the block's `Rarity` attribute, repeat if not). Thaw it. Expect
   `LastSeconds` <= 3.5 (about 3.35-3.45), `LastTier` 9. Watch for the silhouette, dim, flash, rays and
   stamp. Repeat with Settings Low effects on: no flash, rays, dim or jitter.
4. Skip: the first catch of a species shows `LastSkippable` false (taps do nothing). A second catch of
   the same species (`QA:Invoke("catchNear", uid, "templeback")`, catch it): tap the card in the charge,
   expect the instant burst, `LastSkipped` true and a shorter `LastSeconds`; the pet is in the Pets panel
   either way. Check Q and gamepad B too.
5. Two clients (Test > Clients and Servers, 2 players): on player 1 run
   `QA:Invoke("catchNear", uid1, "amberheart_wyrm")`. Player 2 sees "RARE CHASE!" once and a beacon over
   the runner; player 1 sees the beacon but no chase banner. Catch it: the beacon goes, both see
   "RARE FIND!" once (player 1 after the card closes). Read each client's state with
   `PlayerGui.RareFind.RareFindQA:Invoke("state")`. Also let one escape and one re-freeze: the beacon goes.
6. Phone screenshots (Device Simulator 667x375 landscape and Galaxy A06), with the boost chips hidden
   and shown, through a visual-review subagent: push a long banner on the client with
   `PlayerGui.RareFind.RareFindQA:Invoke("push", "rareFind", { id = "qa1", userId = 1, name =
   "WWWWWWWWWWWWWWWWWWWW", sp = "templeback", rarity = "divine" })`. Check 12 px gaps to the
   top band, thumbstick, jump button and toasts, text 18 px or more, nothing clipped. Also a Divine
   reveal card on the 667x375 phone (RevealLayout two columns, rays behind the card).
