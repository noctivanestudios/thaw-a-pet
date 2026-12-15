# Studio queue, build round 2026-12-05 evening (coordinator)

One Studio driver at a time. Items wait here until a Studio agent takes them.

## Running

- 2026-12-05 late: main = 4dbf675 (integration pass 1 merged). Studio round 5 (solo checklists + full suite)
  and integration pass 2 (Runner paths, QA fixes, Overdrive; CAT-03-AC9 with rev 104) running. Studio round 6
  next: multiplayer (ZON-07, COR-01, SOC-02, ICE-06, TTL-01 tags, TRD-01/02, AUD-01 other beams).

- Studio QA round 1 (main f4605cd): full suite via QA runTests; CAT-03 round 2; FOL-04 rest items; rev 91
  Heat counter; rev 87/89 PET-META phone checks; TAL-01-AC5; HDL-02 iPad names.

## Next round

- CAT-02-AC1 visual re-capture on the 667x375 phone: the release moment (old frame
  `Sandbox/thaw-a-pet/cat02-2026-12-05/01-common-release-camera-occluded.jpg` was fully blocked by a grey
  surface, camera score 2) and the ring during a chase (AlwaysOnTop billboards are not in CaptureService
  frames: use video_capture or a probe that measures the ring's on-screen rect). Judge opus/high:
  readability, camera, clarity. Old verdict: readability 3, camera 2, clarity 3.
- Audio proving for AUD-01 and PSND-01: `docs/notes/FEEL.md` steps 1-5 and 7-8 (feel_probe, loudness
  probe, `apply_feel_bank.py`, ASSET_LOG); 51 feel roles and 62 voice roles are unverified, so the game is
  silent apart from the thaw sounds.
- Each build agent's Studio checklist after its merge (`docs/notes/<ID>.md`).

## Merge queue (hold while a Studio agent runs; merge right after)

- Co-thaw `worktree-agent-ab485d5f5da15d207` (86e9ffc): ZON-07, COR-01, spec rev 93. Studio: Local Server
  3-4 clients, `CoThawEngine.spec`, glow and name ring on desktop and phone (`docs/notes/ZON-07.md`,
  `docs/notes/COR-01.md`).

## Integration hooks after the merges

- Overdrive: `Purchases.useCharge` calls `Ice.chargeAllowed` (Co-thaw: helpers or Core Ice refuse a charge).
- Spawns (RAR-01): call `CoreIce.setLobbyRest` (until then only the one-rare-per-event cap applies).
- Trade: decide whether a co-thaw helper counts as "thawing" for the trade lock.
- Spawns `worktree-agent-af0ff856d3ea35f82` (d541541): WTH-02, ZON-08 world, RAR-01, SOC-02, spec rev 94.
  Studio: `Rar01.spec` first on a fresh Play (AC3 reads the server-start fill), Wth02/Soc02 engine specs
  (QA `weather clear 3600` before exact-coin suites), beacon screenshots, sheet visuals and a 5-min walk,
  two-client comet, Bestiary chance line wrap on 667x375 (notes `WTH-02.md`, `ZON-08.md`, `RAR-01.md`,
  `SOC-02.md`).
- Pets merge `worktree-agent-aa4593b49cd96f515` (d5b3bf7): pet-round4 (rev 84) + audit fixes on six species.
  Blocker before merging: `economy_sim --check` G2 worst day-7 daily / 20-min session 0.831 vs ceiling 0.83
  (main 0.817; rev 84 class moves shift the catch mix). Coordinator fix: spec rev 99, daily day 7 = 15
  minutes (was 16), rerun economy_sim. Studio: `docs/notes/PET-LIKENESS.md` "Merge into the game".
- Seams `worktree-agent-a6efee427feefee8c` (9323958): ZON-02, ZON-05, ZON-09, ICE-07, ANA-01, spec rev 92.
- Integration pass 1 (agent running): Co-thaw, Seams, Spawns, Pets merge + rev 99 daily fix, hooks.
- QA fixes `worktree-agent-af5ff15d4258808a7` (a36e73c): CAT-03-AC8 draw lag, FOL-04 rest fade, FocusFrame S11,
  stale tests, IceQA/CatchQA hooks. Studio: `docs/notes/QA-FIXES-2026-12-05.md`.
- Runner paths `worktree-agent-a69edea041e1edbf3` (76a5828): runner loops fix, spec rev 98, catch_sim `--loops`.
  Add CAT-03-AC9 (text in `docs/notes/RUNNER-LOOPS.md`) with a revision bump at merge. Studio: RUNNER-LOOPS.md.
- Integration pass 2 (after pass 1): Runner paths, QA fixes, Overdrive `worktree-agent-a9b749cbd63f3a188` (5855ec6; ZON-06, QLT-03 +
  SHP-02 Thaw Charge; reconcile its charge refusals with `Ice.chargeAllowed`), then Wishlist, Fixes R4 and Speed levels (each contains the Hooks branch).

## Owner questions for the polish round (Seams agent)

- Ring seams never close at today's line lengths (at most 2.06, a full ring needs 3.14), so the ring style
  always draws an arc. Options in DECISIONS rev 92.
- With a real hand (pauses between lines, warm-up per line) a block takes 30-49 % longer than its class
  time (3/5/7/9/12 s). Should the class time hold for a real hand?
- Speed levels `worktree-agent-a7df99d5059bcc41a` (84664f2): Speed 0-48, 16 + 1 x level (64 studs/s top),
  prices 60 x 1.6135^level, Speed counts level / 1.6 against zone gear, zoneRunUp 1.1 s, spec rev 100, walk
  gate in economy_sim. Integration pass 3 must check: a running jump at 64 studs/s covers about 33-35 studs;
  locked zones and frost barriers must hold (server-side zone check, not only wall height); rerun economy_sim
  with rev 99. Studio: `docs/notes/ECO-01.md`, UPG-01-AC4 card texts.
- Wishlist `worktree-agent-a5fbde770bd1c418b` (8306b95, contains Hooks): spec rev 101 star on any Bestiary
  entry, trade "Wanted" row by the partner's knowledge, night eyes, trade star badge, Bestiary header,
  chance line condition. Studio: `docs/notes/WISHLIST.md` (3 clients). Open defect for pass 3: Collection
  cards and the Bestiary preview put their twinkle inside a ViewportFrame (nested UI is not drawn there),
  so the variant twinkle likely never shows (CNT-02).

## Owner-assisted (owner connected a physical gamepad, 2026-12-05 late)

- After Studio round 5: guided gamepad session for PAD-01-AC1 (left stick moves the cursor, R2 heats, the
  seam progresses, B exits focus and restores controls), JUI-01 GamepadB skip, the CORE-09 owner checklist
  (R2 thaw, B exit, X collect, Y menu, A in focus). Coordinator runs Play + a client input logger, the owner
  presses. Check the ButtonY clash: Overdrive (ZON-06) binds F and ButtonY, Menu is also ButtonY.

## 2026-12-05 late: owner thaw feedback (`design/owner-input/2026-12-05-overheat.md`)

- Main fast-forwarded to 1911c24 (integration pass 2), then 5e9eb72 (owner input).
- Running: Cracks agent (rev 105: wider corridor = drawn width, slip grace, hit-registration causes,
  instant segments under 1 s, gamepad cursor start and inset) and Overheat design agent (rev 106, docs and
  plan only; replaces ZON-06 Overdrive with power modes; six stats from upgrades and pets).
- After both: overheat implementation (2-3 agents), then a gamepad agent (glyph hints only while the pad is
  the last input, menu discoverability, mode switch binding without the ButtonY clash).

## Batch plan (owner 2026-12-05: "тестувати у студії не кожну окрему фічу а пачками")

Studio runs in batches after a group of merges, not per feature. One owner session per batch.

- Batch A (after Integration 3 + Fixes R5 + Cracks land on main): full suite; every merged feature's notes
  checklist (RUNNER-LOOPS, QA-FIXES, ZON-06/QLT-03 as built, ECO-01 walk + UPG-01-AC4, WISHLIST, FIXES-R4,
  FIXES-R5, CRACKS-WIDE, round 5 leftovers: PET-LIKENESS states, WTH-02 per weather, ZON-03 pulse); then
  multiplayer in the same batch (ZON-07, COR-01, SOC-02, ICE-06, TTL-01, TRD-01/02 + wishlist, AUD-01).
  Owner session: cracks feel with mouse + gamepad, listening tour (FEEL step 9).
- Batch B (after overheat implementation + gamepad hints): overheat matrix per zone and mode, failure and
  release with 2 clients, power modes, stats; PAD-01 owner session.
- Batch C (launch): LAUNCH-02 10 players, LAUNCH-04 fresh-player journey, final regression.
- Spec rev 106 (overheat design) on main 318388a. Running now: Integration 3 (asked to merge main too),
  Fixes R5, Cracks (105), HUD (107: heat pill = coins size, no Notes badge, Bestiary " | "), Clouds (108),
  Power modes OVH-02 part B (109 if needed). Waiting: part A meter (OVH-01/04/05, after Cracks), part C
  stats (OVH-03, after Integration 3 and A's rates). Batch A adds CLOUDS-2026-12-05.md, HUD-HEAT-NOTES.md.
- Main 88f18c7: Fixes R5, overheat design (106), achievements design (111), power modes OVH-02 part B
  (109; old Overdrive removed, `Systems/Vents`, `Systems/Power`, `PowerSet`). Batch A adds `OVH-02.md`
  (PowerEngine.spec, jump button hidden in focus on touch) and `FIXES-R5.md`. Guard base for rev 109 lines:
  `--base 7e5a584~1`. Running: Integration 3, Cracks, HUD, Clouds, Comets, 16 players, Achievements core.
  Next: overheat part A after Cracks; part C after Integration 3 + A; Achievements UI/Style after core
  types; Secrets after 16 players.
