# ALB-01 notes (Bestiary: code, offline tests and Studio checks)

Owner report, 2026-12-04: "Neither the Bestiary nor the pet storage at the base works at all." The first
version (tabs Entries / Research / Odds) was rejected in review: "The Bestiary looks awful ... There should be
no other buttons here at all", and "why is the dex upgrade not in Upgrades?" Spec revision 35 records the
redesign (`design/DECISIONS.md`). Feature status in `design/features.json` is unchanged; the coordinator
runs `done`.

## What exists

- `src/shared/Config/Pets.luau`: `Pets.NUMBERED` (120 ids, the fixed numbers), `Pets.byNumber`,
  `Species.number`, optional `Species.conditions` (R25: `time`, `weather` ids; none set yet, WTH-02).
- `src/shared/Logic/AlbumLogic.luau` (pure): discovery and owned counts, caught looks, the research level,
  the odds (`classShares`, `classOdds`, `zoneOdds`, `oddsView`, largest-remainder `hundredths`,
  `formatPct`), milestones (`MILESTONES`, `due`, `incomeBonus`, `milestoneCoins`), Embers (`emberPool`,
  `emberPick`, `emberCount`, `emberFor`, `freeCompleted`) and `view` (what the client receives).
- `src/shared/Logic/UpgradeLogic.luau`: the sixth track `bestiary` (field `bestiaryLevel`, 0–4, prices
  `EconomyData.bestiary.research`, sink "Bestiary", sku `L<n>`, card "Research level a -> b" (rev 90: "Heat +0% -> +5%", research's Heat bonus) and the
  next reveal). `UpgradesController` draws it as the row "Bestiary Research" with no special code.
- `src/server/Systems/Album.luau`:
  - Remote: `GetBestiary()` only (no arguments, rate 2/s, burst 4): the view. Research is bought with
    `BuyUpgrade("bestiary", level)` (Systems/Upgrades); `BestiaryResearch` and `AlbumAction` are gone.
  - Milestones are claimed on load and after each grant. Coins come through the Wallet source
    "Milestone"; the income bonus reaches Exhibit through `Exhibit.setAlbumBonus`. A zone's 10-found
    Ember goes to `emberZones[zone]`, global ones to `embers`.
  - Embers: every 0.5 s the server reads each player's zone (`ZoneLogic.areaAt`). Stepping into an
    unlocked zone that still hides a species, with an Ember for it, calls `Album.enterZone`: the
    personal block (`Ice.spawnEmber`, entry band) and Notify `emberBlock` (toast + guide trail "ember").
    The Ember is spent when that block's pet is caught as a new species (`Rewards.onGranted`, matched by
    block id); a pet that gets away, a full collection, a removed block or leaving keeps it
    (`Rewards.onDiscarded`, a small additive hook). Only unlocked zones issue or keep an offer (Codex
    audit 2.1): a locked zone returns "locked zone" with the Ember kept, a waiting block whose zone was
    re-locked (Studio QA only) is taken back unspent by the 0.5 s area loop, and `Ice` canTrace refuses
    Ember blocks in locked zones. An uncracked block is taken back when its species
    was found meanwhile or when the player enters another zone that takes an Ember; re-entering its
    zone redraws the trail at most every 10 s.
  - Sync adds `bestiaryLevel`, `albumBonus` and `emberZones`.
  - QA commands: `bestiary(uid, level?, embers?)`, `discover(uid, zone, count)`, `emberEnter(uid, zone)`.
- `src/server/Systems/Ice.luau`: `Ice.spawnEmber` at the end of the file (unchanged in rev 35).
- `src/client/Controllers/BestiaryController.luau`: the dex screen.
  - Wide panel (logical body ≥ 600 × 320, desktop): header (count, bar, bonus, next milestone, Embers),
    the list on the left (270–340 px), the entry on the right (preview over the lines).
  - Narrow panel (phones): header row and the list; a tap opens the entry page (square preview left,
    lines right, Back at the top right); Back returns.
  - Rows: 60 px tall, 12 px gaps, absolutely placed (no layout object). Row icons are built only for
    found rows near the visible window, two per frame, at most 11 at once; the preview is the twelfth.
  - Undiscovered rows: "#n", "???", a dark "?" tile with no zone tint. Selecting one shows the number,
    "???" and "Not found yet".
  - The entry shows the species' dex entry as soon as it is found (spec rev 42, `Config/Pets` `DEX`,
    review list `docs/notes/BESTIARY-DEX.md`), then the lines the research level reveals; a locked line
    is not shown (owner, 919d379).
  - `BestiaryController.debugState()` reports the layout, selection and live viewport count.
- Small shared edits: `Rewards.onDiscarded` (hook), `Net` (GetBestiary; BuyUpgrade comment), `Template` (`bestiaryLevel = 0`,
  `emberZones = {}`, additive), `Analytics.SINKS` (Bestiary), `UiText` (`bestiary`, upgrades row texts),
  `EconomyData.bestiary` (prices, milestone Coins).
- Tests: `tests/Album.spec.luau` (12 unit with the rev 42 dex test, 4 engine) and one Bestiary Research test in
  `tests/Upgrades.spec.luau`.

## Verification so far

- `node tools/rbx-check.mjs`: PASS (StyLua, selene, luau-lsp strict, Rojo build).
- `lune run tools/sim/run_specs.luau Album.spec`: 10 passed, 0 failed, 4 skipped (the Net remote test
  needs RunService; the 3 engine tests need Play).
- A scratch runner that also maps `ServerScriptService.Server` and stubs Players/RunService: Album.spec
  11 passed, 0 failed, 3 skipped; Upgrades.spec 9 passed, 1 failed (the heater model test needs
  `Instance.new`; it fails the same way on main), 1 skipped.
- `node tools/sim/economy_sim.mjs --check`: exit 0. The sim never modelled Bestiary research, so moving
  the purchase changes nothing.

## Studio checks (exact steps)

Server QA: `local QA = game.ServerStorage.QA` and `local uid = game.Players:GetPlayers()[1].UserId`.

1. Play (one player). Run `QA:Invoke("runTests")`.
   - Expected: Album.spec 16 passed, 0 failed (AC2, AC3, audit 2.1 and AC6 run as engine tests here); Upgrades.spec
     passes.
2. Desktop 1080p. Tap the rail's Bestiary button.
   - Expected: one screen, no tabs, no buttons except Close. "N / 120 found", the bar, the next
     milestone line; the list left, the entry right.
   - Rows: "#001", the icon or a dark "?", the name or "???", rarity dot and word, a green tick on
     found rows. Scroll the whole list: smooth; `debugState().liveViewports` stays ≤ 11.
3. Click a found row.
   - Expected: the preview turns slowly on a zone-tinted panel and can be dragged; number + name, rarity
     chip, "Owned xN", swatches ("?" for looks not caught); the dex entry first at every level (rev 42),
     then the lines the level reveals; a locked line is not shown. A long entry wraps and the lines
     scroll; nothing overlaps on desktop or phone.
   - Click an undiscovered row: "#n ???", a dark "?" panel, "Not found yet. Thaw blocks to discover it."
4. Phone preset. Open the Bestiary.
   - Expected: header row with the count and bar, the list full width. Tap a row: the entry page with Back
     at the top right; Back returns to the list. Text ≥ 18 px, gaps ≥ 12 px, nothing under the top bar.
5. Run `QA:Invoke("bestiary", uid, 0)`, then `QA:Invoke("setCoins", uid, 500)`. Open Upgrades.
   - Expected: the last row "Bestiary Research", "Heat +0% -> +5%" (rev 90; was "Research level 0 -> 1"), "Bestiary: what makes each
     found pet stand out", 400 Coins. Buy: 100 Coins left; the Bestiary entry now shows the look detail.
   - A fast double tap buys one level only.
6. Run `QA:Invoke("bestiary", uid, 4)` and open a found entry.
   - Expected: "x% of new blocks in <zone>" and "Abilities: none known"; no Odds tab anywhere.
7. Run `QA:Invoke("discover", uid, "birch", 10)`.
   - Expected: toasts for the 5 and 10 milestones (+2 %, then +3 %, Coins and 1 Ember); the header says
     "Embers waiting for Birch Backwater: 1".
8. Walk out of Birch into the hub and back in (or `QA:Invoke("emberEnter", uid, "birch")`).
   - Expected: a toast and the guide trail to a block in the first part of Birch, visible to this player
     only, thawable with the current heater; the pet is an undiscovered Birch species.
   - Before thawing it, leave and re-enter Birch: the trail shows again, no second block, the Ember is
     still counted. After the catch the Ember line in the header goes away; if the pet gets away and its
     re-frozen block expires, the Ember is still there and the next entry spawns a new block.
9. Grant a pet, then trade it away or release it.
   - Expected: the entry stays found with "Owned x0".

## Studio results (2026-12-04, main a1e55bf via Rojo)

- Full `runTests` in Play: 297 passed, 1 failed, 1 skipped. The failure was the AC3 engine test expecting
  "no ember" for a locked zone; since the audit 2.1 fix that answer is "locked zone". Fixed in the test
  (commit 3512752). The corrected Album.spec run alone in the same server: 15 passed, 0 failed (unit
  tests, AC2, AC3, audit 2.1 and AC6 engine tests). The Upgrades "Bestiary Research row" test passed.
- Desktop 1080p (HD 1080 preset): steps 2, 3, 5, 6, 7 and 8 as expected. Scrolling to row 14 left 2 live
  viewports (≤ 11). A fast double tap on the 400-Coin row bought one level (500 -> 100 Coins, one
  `Bestiary/L1` sink). Level 4 shows "7.10% of new blocks in Birch Backwater" and "Abilities: none known".
  `emberEnter` spawned one personal legendary Birch block (Kind=ember) with the toast and trail; a second
  call answered "ember waiting" with no new block and the Ember still counted.
- Phone (iPhone 17 Pro, 750 x 381 viewport; Galaxy A06, 706 x 339): narrow layout, header row + list, tap
  opens the entry page, Back returns with the row still selected. Smallest text 18 px. No runtime errors.
- Fixed after the pass (worktree, not yet in Studio): an undiscovered entry left an empty 38 px chip row
  between the title and "Not found yet" (the chip row now hides); the milestone toast read "5 found +2%
  income" (now "5 found, +2% income").
- Not repeated by hand: step 9 and the catch/expiry part of step 8; the AC2 and AC3 engine tests cover them.
- Harness note: in the Device Simulator, `user_mouse_input` coordinates are offset by the device's
  safe-area inset; set the scaling mode to ActualResolution and add the inset (iPhone 17 Pro: +62, +20;
  Galaxy A06: +47, 0).

## Studio results, dex entries (2026-12-04, main 97ebc71, suite on main 6193c07)

- #002 Mossbun at research level 0 and 4 on HD 1080, iPhone 17 Pro (landscape, 750 x 382) and Galaxy A06
  (706 x 339). The dex entry is the first line under the swatches and wraps on word boundaries: 2 lines on
  desktop (44 px), 3 on iPhone (54 px, last line "up."), 2 on the A06 (36 px). L0 shows the entry and the
  stamp line only; L4 adds the look detail, "Lives in Birch Backwater", "Spawns any time, in any weather",
  "14.14% of new blocks in Birch Backwater" and "Abilities: none known". Every line `TextFits`, smallest
  text 18 px on phones, the Info area scrolls (canvas 296 in 172 px on iPhone, 278 in 129 px on the A06)
  and the scrolled screens show every line with nothing overlapping. The dex line needed no fix.
- Screenshots: `C:/Noctivane/Sandbox/thaw-a-pet/bestiary/dex-*.jpg` (desktop, iPhone and A06 at L0, L4 and
  L4 scrolled).
- Full `runTests` in Play on main 6193c07: 338 passed, 4 failed, 1 skipped. Every Album.spec test (with the
  rev 42 dex test) and the Upgrades "Bestiary Research row" test passed. The 4 failures are outside ALB-01
  (Pets02 PET-02-AC1, Arc01 ARC-01-AC1, Exhibit EXH-01 engine, Spark QLT-01-AC3: its remote-name check
  matches "grade" inside "BuyUpgrade").
- The profile was put back to the baseline (bestiaryLevel 0, 1 found, 0 Embers, 13 Coins) and the suite
  left it there.
- `game-plan done ALB-01` cannot pass yet: the plan's rule "done only after its dependencies" fails because
  ZON-01 (and UPG-01 before it) is still todo (dry run on a copy of the plan).
- AC7 independent judge on these screenshots: layout 4, readability 3, spacing 3, zones 2, polish 3 (below
  the visual floor of 3, so AC7 is not met). Findings checked against the code:
  - Spacing, Bestiary: on the phone entry page Back sat 8 px under the card's Close (rule 12). Fixed in
    9f2bad0 (the title row starts 4 px lower); not yet seen in Studio.
  - Readability, Bestiary: phones draw no scroll bar on the Info or the list (desktop does), so the L4
    lines below the fold have no cue; on the A06 at L0 the stamp line is below the fold. Needs a cue
    (for example a bottom fade or a "more" hint) and a Studio check.
  - Zones, all panels: the centred card covers the thumbstick and the jump button, which stay drawn and
    peek out at the card's edges. `roblox-ui-layout` says to set `GuiService.TouchControlsEnabled = false`
    while a panel covers the keep boxes and restore it on close (HudController, every panel).
  - Smaller: a scrolled entry shows the swatch tops clipped under the title (normal scroll clip); one
    dex line can end in a single word ("up." on the iPhone); HUD rail slivers beside the card on phones;
    the desktop dim is light. Not changed.
- Fixes after the judge (offline, not yet seen in Studio):
  - Zones: `HudLayout.panelCover` says what the centred card covers. While it covers a touch keep box
    the controls are held hidden through `Logic/TouchHold` (one owner of `TouchControlsEnabled`; the
    HUD panel and the Daily card hold keys; the controls are on exactly when no key is held; open,
    close, panel switch, relayout, mode change and respawn all re-sync). While the card covers or
    comes within the gap of the rail, the rail hides (phones; desktop keeps it).
  - Readability: the list and the entry lines get fades at the top and bottom edges while content is
    hidden past them, painted in the card's colour at that height; the top fade also makes the swatches
    leaving under the title fade out instead of ending in clipped arcs.
  - The HUD no longer moves when PreferredInput flips (owner report): placement uses `TouchEnabled`.
  - Not changed: the desktop dim (one literal in HudController, no shared constant), the single-word
    last line, the alignment of Close and Back.
  - Studio checks to run: Back gap (12 px) and the fades on the iPhone 17 Pro and Galaxy A06 entry
    page and list; `HudQA` `touch` reports `enabled = false` and `holds = { "panel" }` with a panel
    open on a phone, `enabled = true` and no holds after Close, Back, the dim, Home, a panel switch
    and a respawn; pressing W then tapping leaves the rail where it was; then a new AC7 judge.

## Open items for the owner

- On phones the narrow header shows only the count, the bar and the bonus; the next-milestone and Ember
  lines are desktop-only (the panel body is 185–228 px tall there). Embers still announce themselves with
  the toast and trail.

- Embers earned once every unlocked zone is complete (for example from "found 120" with locked zones
  left) wait until a zone with something left to find is unlocked.
- `Config/Pets` is replicated, because the client builds pet models from it, so a datamining client can
  read the catalogue. The Bestiary payload and UI never carry an undiscovered species.
- The research prices and the milestone Coins are provisional. ECO-01 tunes them.
- The Bestiary Research row also counts as the "FirstUpgrade" funnel step if it is the first purchase.
- One Ember block at a time, always in the zone the player is in: a player holding a free Ember sees it
  offered in each zone with something left to find as they walk through the chain (one toast per zone).

## Rev 101 (Wishlist agent, 2026-12-05, `docs/notes/WISHLIST.md`)

- AC6's one extra button is now the wishlist star on every entry, found or not (48 px at the preview's
  top right, `BestiaryLayout.star`); it sends `SetWishlist` with Bestiary numbers and changes nothing in
  the view. AC4: the owner's wishlist comes back as numbers, so a starred unfound species still never
  reaches the client by id or name (`tests/Wishlist.spec`).
- Phone header (667 x 375): the bar sits between the count and the measured bonus text, or on its own
  line under them (`BestiaryLayout.headerParts`, `tests/Cnt02.spec` on 13 frames).
- Chance line of a conditioned species ends with its condition: "at night", "by day", "during <weather>".
