# Studio evidence, build round 2026-12-05 (coordinator log)

Raw media and numbers: `C:/Noctivane/Sandbox/thaw-a-pet/studio-2026-12-05-eve/` (round 1),
`studio-2026-12-05-r2/` (round 2), `studio-2026-12-05-r3/` (round 3), `studio-2026-12-05-r4/` (round 4).

## Round 1 (main f4605cd)

- Suite spec by spec: 785 passed, 8 failed, 26 skipped (failures and fixes: QA fixes agent).
- CAT-03-AC4=PASS (body run alone): focus 0->1->0 on thaw, charge crack, expiry, owner leave.
- CAT-03-AC8=FAIL: drawn own runner within 0.8 R while the server's InRange is off > 0.2 s at chase start
  and on hops (QA fixes agent).
- FOL-04-AC3=PARTIAL: mixed set shrink 0.13-0.20 s, grow 0.14 s, overlap 0; camera turn 328 deg scaleCalls
  +0; runner in frame 531/531; layout.maxFrameMs 0.58; FAIL huge follower at rest keeps fade 0.6-0.85.
- CORE-08-AC1 (rev 91)=PASS: 1080 gap 12.1 px, 38 tall, text 24; phone 83x36, gap 12, text 22, y 8-52; pop
  on rise only. Media heat_hd1080_boostrow.jpg, heat_phone667x375_card.jpg.
- CNT-02 rev 87=PASS: tags with 1/3/5 stars show the name only; no star text in Workspace; no KeenNosePin.
- SKL-01-AC5/AC7 rev 89=PARTIAL: 22.2 px at 20 studs; under the Coins pill at 65 studs; off the top at 34.
- HDL-02-AC2 (iPad)=PASS: names 34 px, effects 30 px, tab gap 20.4 px.
- TAL-01-AC5=PASS: iPad on-show line bright, second copy grey, none on Common; phone 18 px, no overlap.

## Round 2 (audio proving, merged 14678a3)

- AUD-01-AC1=Studio 2026-12-05: feel_probe 289/289 + voice_probe 283/283 (+32 re-query) loaded; pick.py
  51/51 feel, 57/62 voice in band; ids, lengths, peaks in docs/ASSET_LOG.md.
- PSND-01-AC2=57 clips loaded with TimeLength in band; loudness.csv raw peak x gain x 0.9 <= 0.8 x pop raw x
  0.55; 5 roles silent; ASSET_LOG rows; no upload.
- CAT-02-AC1 visual: ref=C:/Noctivane/Sandbox/thaw-a-pet/studio-2026-12-05-r2/02-common-release-chase-phone.jpg
  judge=opus-high readability=4 camera=4 clarity=4; Epic release readability 3 (debt: dark Epic runner about
  1 stud tall at 43 studs); ring measured 150x46 px at (333,190) of 667x375; 0 occluded frames in 4 chases.

## Round 3 (main 14678a3)

- WLD-01-AC1: PlacementLint 0; SpatialAudit floating 0 / sunk 0 in Hub; walk to Base1-10, crater, gate all
  reached; bounds held; FAIL hub-spawn first block silhouette (crater empty: COR-01 was not merged);
  ref=wld01-hub-spawn-eye.jpg judge=opus-high palette=4 readability=3 mood=3 debt.
- WLD-02-AC1: lint 0; floating/sunk 0 in Birch, Amber, Coral, Pine; bounds held; judge=opus-high nameable=4
  frozen=4 readability=4 (Coral frozen=3 debt: liquid sea outside walls, green palms).
- WLD-03-AC1: lint 0; floating/sunk 0 in Forge, Grotto, Polar, Sanctum; bounds held; judge=opus-high
  nameable=4 frozen=3 readability=4 debt (Forge brown dirt ground, Sanctum warm yellow, Polar observatory
  small from the entry).
- ZON-04-AC3: 4000 draws, Pine noon 0 night species, 23:00 1737; Polar clear 0 aurora, aurora 2/4000; eyes
  glow at night, PointLight off with Low effects; Bestiary "Night only" on 667x375; DEFECT one eye glows.
- ANM-01-AC5 partial: PetAnim avg 0.307 ms, p95 0.437, max 0.517 per call; 5 followers, 1 client.
- CNT-02-AC1 partial: no star text on follower/exhibit; card and trade preview show 3; sparkle on every
  world view; trade preview badge unreadable (text colour on the plate).
- Runners loop when the player stands: moss_bun 108 studs run, 38 displacement, 222 deg in 11.6 s.

## Round 4 (main 3d95b25)

- JUI-01-AC1=Studio r4: card length per tier 1-9: 1.50/1.65/2.10/2.46/2.71/2.97/3.10/3.25/3.36 s
  (Common<=1.6, Divine<=3.5); repeat catch skips (Q 2.20 s, click 2.15 s), a first catch ignores Q (3.35 s);
  Low fx: no flash/rays/dim, ring+stamp stay; 2 clients: chase banner once on P2 only, beacon on both,
  escape clears it; rareFind once on both; Jui01.spec 12/0/0. Visual ref=jui01-divine-burst-crop-sheet.jpg
  judge=opus-high readability=4 escalation=5 layout=4. Open: GamepadB skip (no pad injection), beacon on a
  Mythic+ net catch.
- QLT-02-AC2=Qlt02.spec 12/0/0 in QA runTests; S+ Common catch: no WorldFx rareFind (rev 45), reveal shows
  no grade (AC text fixed in rev 103 by Fixes R4).
- QLT-02-AC3=Qlt02.spec engine PetRelease re-check pass (12/0/0).
- QLT-02-AC5=8 clients (tool max), 64 S/S+ pets: glints max 20, Low fx 0, back to 20; client frame p50
  16.6 ms / p95 18.4 ms (window in background).
- QLT-02-AC1: grades only on Pets cards and detail (18 px plates); block chip, reveal, Bestiary, pen focus,
  exhibit and follower tags show none; 0/240 wild blocks carry Spark. ref=qlt02-pets-detail-splus-phone667.png
  judge=opus-high readability=4 spacing=2 neutrality=5 (chip gaps 6-7 px: Fixes R4).
- SOC-01-AC1..AC3=Daily.spec 11/0/0 (weather clear 3600).
- SOC-01-AC4=phone 667x375: card 643x270, tiles 77x100, gaps 12, close 48, Claim 52; 1080p tiles 110x142,
  gaps 15, close 60, Claim 75; ref=soc01-daily-zone1-phone667.png judge=opus-high fit=5 readability=4
  spacing=4.
- ANM-01-AC4=exhibit idle all 7 families small+large, runner + re-freeze per family (hd1080), mixed
  followers phone667; ref=anm01-exhibit-all-families-hd1080-sheet.jpg judge=opus-high motion=4 cuteness=4
  grounding=3 debt (size 2.6 overhang: Fixes R4).
- ANM-01-AC5: PetAnim median 1.02 ms (limit 1.0), p95 1.25, 37 pets, Studio window in background: needs a
  device measurement.
