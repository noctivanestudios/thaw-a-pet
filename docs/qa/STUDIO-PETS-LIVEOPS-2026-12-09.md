# Studio QA: pets in the world + rev 164 live-ops/journal (2026-12-09)

- Branch `integration-10`, head `2a18261`, `World.BUILD_VERSION` = 36 (Rojo-synced source and the built
  world signature `v36;...` both checked in Studio).
- Studio `c5468cd4` (Team Create, Edit), one Play session (server + client), tester NoctivaneDev
  (12094198501, QA allowlist). Data: `ThawPet_dev_v1` (Studio API access on, so `PlayerData.USE_MOCK` is
  false: the dev stores, not mock). All profile changes were QA-marked and dropped at the end of the
  session (console: `[PlayerData] NoctivaneDev: QA changes dropped, the progress from before QA is saved`).
  The dev live-ops record was cleared (`liveops clear`) before the stop.
- Nothing saved or published. No gameplay source edited.
- Screenshots: `C:/Noctivane/Sandbox/thaw-a-pet/qa-pets-liveops-2026-12-09/` (30 JPGs, names below).

## Part A: pets in the world

Set-up: `grantPet` (size 1, normal, 1 star, default grade C+) for honey_queen, night_moth, starlight_moth,
pearl_leviathan, shieldhorn; `exhibit place` into slots 1-5 (hub pen). Then `spawnNear` for each species
(frozen in a personal block). Close-ups with the other exhibit pets hidden locally
(`LocalTransparencyModifier`) and the HUD hidden; restored afterwards.

Measured (client, exhibit models):

- Wing/fin vs body overlap (OBB SAT, 24 samples over 2.4 s of the flap animation): Honey Queen 0, Night
  Moth 0, Starlight Moth 0, Shieldhorn 0. Pearl Leviathan fins root 0.02-0.06 studs into the body
  segments (attachment, not a visible intersection).
- Lowest part vs pad top (20 samples): no part below the pad for any pet; Honey Queen hovers 0.29 studs
  (flying pose).
- Pearl Leviathan parts: Seg..Seg8, TailTip, Head, HeadCap, HeadFin x6, eyes, mouth, BackFin x4. No pearl
  part, no Ball/Cylinder shapes. Head centre is over the pad (raycast hits the pad).
- In-block: every pet in every ice block on the map (67 blocks incl. these five) lies fully inside its
  ice shell (max poke 0.00 studs).

| Pet | Player distance | Front | 3/4 | Side | Top | Frozen in block | Notes |
|---|---|---|---|---|---|---|---|
| Honey Queen | OK | OK | OK | OK | OK | OK (silhouette, wings read) | Wings clear of the body in all views and all 24 flap samples. Cute face, crown. |
| Night Moth | MINOR | OK | OK | OK | OK | MINOR | Very small (0.96 x 0.46 x 0.59 studs) and beige-on-grey: hard to spot on the pad at player distance. Its ice block is a tall 3.9 x 6.2 x 3.9 column with the moth at the bottom. Close-ups cute (big eyes, eye-spot wings). |
| Starlight Moth | OK | OK | MINOR | MINOR | OK | OK (silhouette) | In 3/4 and side views a thin dark-blue wing plane (edge-on during the flap, or the 0.02-thick WingTail wedge) reads as a stick across the head/body. Front and top cute (star-spotted wings). |
| Pearl Leviathan | OK | OK | OK | OK | OK | OK (silhouette) | No pearl. Face reads cute (big eyes, smile). Top view: head sits at the pad's front edge (3.6-stud pet on the pad); fine. As a follower it is large (9.5 studs) and passed through the Free Pen sign in one capture. |
| Shieldhorn | OK | OK | OK | OK | OK | OK (silhouette) | Round 4 model: blocky stepped frill with gem, horns, big eyes; no round shapes. Top view mostly covered by its name label. |

No FAIL. Frozen-in-block views show dark silhouettes by design (quiet discovery), so only shape and
containment can be judged there.

QA tooling note (LOW): `spawnNear` puts every personal block at the same spot (-126, -108): the five blocks
overlapped and their labels stacked. I spread the visuals client-side for the captures.

Observation (not a defect claim): the five QA-granted pets raised exhibit income from 61,712/s to
3,052,975,958/s (labels: Shieldhorn +1.7B/s, Starlight Moth +1.2B/s, Pearl Leviathan +48.1K/s, Honey Queen
+52.8/s). Late-zone species granted to an early-zone profile; worth a glance from balance.

Screenshots: `00-exhibit-row-player-distance`, `honey-{front,34,side,top}`, `nightmoth-*`,
`starmoth-*`, `leviathan-*`, `shieldhorn-*`, `blocks-overview`, `block-{honey,nightmoth,starmoth,leviathan,shieldhorn}`.

## Part B: rev 164 live-ops and journal (game place)

| Check | Result | Evidence |
|---|---|---|
| `journal` | PASS | After the session: 9 stored events, 0 buffered, page 1: `join` (ch dev, ver 5, job ""), 5x `petIn` (src qa), `buy` (festival), `admin` (queued message), `coins` (window w=60, `inn.Income` 2,269,691,458,002). |
| Bytes per event (JSON) | measured | join 121 B, petIn 144 B, admin 152 B, buy 134 B, coins 107 B. A page (48,000 B / 600 events) holds about 315-450 events, so about 5-7 h of coins-only windows, about 3-6 h with pet events; 8 pages about 1-2 days (in line with the 16-40 h estimate). |
| `liveops boost coins 2 120`: HUD chip | PASS | Chip `Coins x2 1:45`, counts down (screenshot `liveops-chip`). |
| Chip tip | PASS | Hover shows `Event: Coins x2 for everyone` (`liveops-chip-tip`). |
| Start toast | PASS with a text defect | Second boost (60 s) toast: `Event started: Event: Coins x2 for everyone` (`liveops-start-toast`). See D2. |
| Coins x2 | PASS | Exhibit income 3,052,975,958/s -> 6,105,951,917/s (ratio 2.0000); collector accrual measured 3,088,770,294/s -> 6,147,346,998/s over 10 s. |
| Cap x6 | PASS | Boost + doubleCoins pass: ratio 4.0000. Boost + pass + Festival (uncapped x8): ratio 5.2632 = 6 / 1.14 (album bonus 0.14), i.e. coinMult clamped at COIN_MULT_CAP 6. Pass and Festival removed after. |
| Expiry | PASS | At endsAt+5 s: income ratio 1.0000, `active` empty, BoostChips empty, tip hidden. |
| Cancel | PASS | Second boost: `liveops clear` -> ratio 1.0000, chips empty within 1 s. |
| `liveops event comet` | PASS | 1st op: `ok=false, why="a comet is out"` (the comet's own one-at-a-time gate refused it). 2nd op after that comet ended: `[LiveOps] event comet (...) by 1: started`, comet block in birch (large, rare). |
| Zone gating | PASS (default) | Without a zone the comet picks from players' unlocked zones (amber, pine, birch, coral); it landed in birch. An explicit `args.zone` is not checked against unlocked zones (by design for admins; not exercised). |
| `adminInbox` | PASS | Direct apply `coins 1000`: 2,657,647 -> 2,658,647. Real queued message (ProfileStore `MessageAsync` on `Player_12094198501`, kind admin, ch dev, coins +777): applied within 2 s (`[AdminInbox] NoctivaneDev: coins applied (qa-msg-1796826104)`), +777 exactly once, no repeat in the next 15 s; journaled as `admin`. |
| Kill switch config | n/a | `ConfigService: Config value not found for key "liveops_paused"` (owner step 6 not done; counts as false). |

### Console (errors and warnings, whole session)

| Count | Level | Message |
|---|---|---|
| 24+ (every heartbeat, 2-4 per beat) | Error | `MemoryStoreService: InvalidParameter: The key field is required. API: HashMap.Set, Data Structure: ThawPet_dev_Servers.` |
| 24 | Warning | `[LiveOps] heartbeat failed: InvalidParameter: The key field is required.` |
| 2 at stop | Error | same, `API: HashMap.Remove` (BindToClose) |
| 1 | Warning | `ConfigService: Config value not found for key "liveops_paused".` |
| 1 (+2 client) | Warning | `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type` (pre-existing) |

No script errors from the systems under test.

### Defects

- **D1 (Medium, Studio only, noisy):** `Systems/LiveOps.luau` heartbeat (`map:SetAsync(game.JobId, ...)`,
  line 252) and the BindToClose `RemoveAsync(game.JobId)` (line 336) run with `game.JobId == ""` in Studio
  when DataStore access is on (`USE_MOCK` false), so MemoryStore rejects every call: an error plus a
  warning every heartbeat. Live servers have a JobId, so production is not affected, but it floods Studio
  output and hides real errors. Fix: skip the heartbeat when `game.JobId == ""` (or use a `studio-<id>`
  key). `LiveOps.env.jobId()` is also "" in Studio for server-targeted ops.
- **D2 (Low, player text):** the start toast doubles the prefix: `Event started: Event: Coins x2 for
  everyone`. `UiText.liveOps.started` ("Event started: %s") wraps `boostLine`, which uses the tip text that
  already begins with "Event:". Fix one of the two strings.
- **D3 (Low, QA tool):** `spawnNear` places every personal block at the same spot, so several blocks
  overlap with stacked labels.
- **Note:** `liveops clear` resets `rev` to 0 (`LiveOpsLogic.empty()`); if other servers compare revs,
  a QA clear on the shared dev record moves rev backwards. QA-only.

## Part C: admin place (mock mode)

- `rojo build admin.project.json -o C:/Noctivane/Sandbox/thaw-a-pet/admin.rbxl`: exit 0, 1,400,109 bytes
  (Rojo 7.7.1).
- Testing it needs the file opened as its own place, which means a separate Studio window (the open
  window is the Team Create game place and must not be replaced). Skipped as instructed. The mock switch
  is the Workspace attribute `AdminMock = true` (`admin/server/Channels.luau`). Still open: every tab
  readable, LIVE switch refusal, preview/commit/audit, refused revert fixes.

## Not covered

- Catch-reward Coins under the boost (measured on exhibit income, which uses the same `coinMult` stat).
- The `zone` journal event (a zone unlock needs the player at the frost barrier).
- Phone layout of the chip, tip and toast (desktop only, per the phone-testing-later rule).
