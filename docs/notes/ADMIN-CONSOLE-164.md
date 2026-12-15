# Admin console, player journal and live-ops (spec revision 164)

Admin-console agent, branch `feat/player-journal-admin`, offline (no Studio), 2026-12-09. Spec: GAME_SPEC
"Revision 164", §4 Journal, §4 LiveOps, §4 Admin console, §5 store table. Decisions: DECISIONS "spec revision
164". Plan: ANL-01, ANL-02, OPS-01..OPS-05, ADM-01..ADM-06 (all `todo` until the checks in section 6 ran).

## 1. Stores (one set per channel `dev` / `prod`, default scope `global`)

| Store | Keys | Writer | Size cap |
|---|---|---|---|
| `ThawPet_<ch>_v1` (ProfileStore) | `Player_<UserId>` | game; console only via `MessageAsync`, or under its own session for revert/rollback | unchanged |
| `ThawPet_<ch>_Trades_v1` | `trade_<id>`, `trade_<id>-R1..R3` | game trades; console reverts | < 4 KB per ledger (6 + 6 pets, spec) |
| `ThawPet_<ch>_Journal_v1` | `J_<UserId>_h`, `J_<UserId>_0..7`, `T_<UserId>` | game | page 600 events / 48,000 chars; index 5,000 trades |
| `ThawPet_<ch>_Admin_v1` | `A_<UserId>`, `feed` | console, `Systems/AdminInbox` | 500 / 400 entries |
| `ThawPet_<ch>_Bans_v1` | `B_<UserId>` | console | 20 history entries |
| `ThawPet_<ch>_LiveOps_v1` | `ops` | console | 40 ops |
| MemoryStore hash map `ThawPet_<ch>_Servers` | JobId | game (heartbeat 30 s, expiry 90 s) | one small entry per server |
| Topic `ThawPet_<ch>_Ops` | — | console publishes, game subscribes | messages < 200 bytes |

## 2. Budget numbers (limits from the docs in section 5)

- **Journal writes:**
  - Normally one `UpdateAsync` per player per flush, at 40 events or after 120–150 s. When a page fills, two more: the new page and the head.
  - Join: one `GetAsync` of the head. Committed trade: one `UpdateAsync` of each player's index.
  - That is about 0.5 `UpdateAsync` per player-minute. The server's standard budget is 60 + 40 × players per minute for reads and for writes, and `UpdateAsync` counts against both. The journal uses about 1 % of the per-player share.
  - At experience level the write limit is 300 + 20 × CCU per minute. The journal adds about 0.5 × CCU.
  - A non-final flush waits while fewer than 40 standard read or write requests remain (`GetRequestBudgetForRequestType`), so saves always come first.
- **Journal storage:**
  - Per-player worst case: 8 × 48,000 + about 85 × 5,000 for the index ≈ 0.8 MB, reached only by very heavy players.
  - The experience quota is 500 MB + 1 MB × lifetime users, so the average matters, not the cap. Watch the Data Stores Manager once live; the page count or size can be lowered without migrating.
  - Retention estimate, not measured: at one Coins window per active minute plus pet events, a page holds about 2–5 hours of active play, so the ring keeps roughly the last 16–40 hours per player. Measure in Studio (section 6).
  - The per-key write limit is 4 MB per minute; a page is at most 48 KB.
- **Live-ops:**
  - Each server reads `ops` once every 60–80 s (about 0.9 reads per minute per server), plus one read 0.5–3 s after a ping.
  - Heartbeat: 2 MemoryStore requests per minute per server, against a limit of 1,000 + 120 × CCU per minute.
  - MessagingService: one publish per console write. Each server holds one subscription and receives a few messages per op, far under the per-topic limit of 40 + 80 × servers per minute.
- **Bans:** one `GetAsync` per join and one per 20 s per server (the sweep), about 3 reads per minute per server.
- **Admin messages:** each applied message triggers one profile save.
- **Admin place:** its own budget, which scales with its own player count, usually one. All data store reads go through `pcall`. The journal viewer caches pages for 30 s.

## 3. Admin screens and access model

- **Access:**
  - **Allowlist:** in `admin/server/Config.luau` (ServerScriptService, never replicated). Roles are `write` and `live`.
  - **Kick:** anyone else is kicked at join. Every request is checked again on the server.
  - **Studio tester role:** negative Studio test UserIds get a dev-only read role.
  - **Remote:** one RemoteFunction, `AdminRequest`, client to server; the server never calls the client.
  - **Channel:** dev by default. `prod` needs the live role and the typed word LIVE.
- **Writes:**
  - **Preview first:** a preview validates and writes nothing. It issues a single-use token, valid 120 s, for that admin and channel.
  - **Commit:** needs the token, a typed reason (5–200 characters), and on `prod` LIVE typed again. The server re-validates.
  - **Rate limits:** reads 4/s (burst 10), previews 1/s (burst 4), commits one per 3 s (burst 2); one commit at a time per admin.
  - **Audit:** every write is audited (who, when, target, action, before, after, reason, server).
- **Screens:**
  - **Live-ops:**
    - Boost: kind, multiplier, minutes, optional name.
    - Event: Core Ice or Great Ice with a warning, comet, weather; with the override, starfall, aurora and rare open.
    - Announcement.
    - Start (`now`, `+min`, or `YYYY-MM-DD HH:MM` UTC), repeat, and a target server picked from the server list.
    - The op list with Cancel.
  - **Player:** search by UserId or username, and the card (Coins, heater and Heat, gear, boosts, zones and areas, pets with grade, source and date, purchases, pending grants or trade, save version, last save, session, ban).
  - **Journal:** filters by kind and by from/to dates, 50 per page, Newer and Older.
  - **Trades:** the player's trade index, the ledger of any trade id (both sides, every pet record, values, server, outcome, reverts), and Revert.
  - **Actions:**
    - Coins, heater tier, add a pet, remove a pet, Heat Rush or Income Rush minutes.
    - Kick, ban (hours or permanent), unban.
    - Stored versions with rollback.
  - **Audit:** the channel feed or one player.
- **Banner:** DEV DATA (green) or LIVE DATA (red), always visible.
- **Refused reverts:** the per-pet reasons are listed, and each per-pet fix pre-fills an Actions form.

## 4. Owner steps (not done by the agent; nothing was published or created)

1. **Allowlist:** edit `admin/server/Config.luau`. Keep or replace `12094198501` (NoctivaneDev, taken from the game's QA allowlist) and add any other admin UserIds with `write` / `live` as wanted. Commit the change.
2. **Build the place file:** from the repo root, run `rojo build admin.project.json -o admin.rbxl` (`node tools/admin-check.mjs` does the same check build), then open `admin.rbxl` in Studio.
3. **Add it to the game's universe.** Without this, data stores and MessagingService are not shared.
   - In Studio: **File > Publish As**.
   - Click the tile of the Thaw a Pet! game, select **Add as a new place**, then click **Create**.
   - Do not overwrite the start place.
4. **Privacy:**
   - Do not release or advertise the admin place. While the game is unreleased, only you and editors can play it.
   - After release, the place's own server gate is the real protection: it kicks everyone not on the allowlist and refuses their requests.
   - Do not rely on Roblox access settings for this.
5. **Studio testing against real stores:** in Studio, **File > Game Settings > Security > Enable Studio Access to API Services**, in the admin place. For offline UI testing, set the Workspace attribute `AdminMock = true`, which uses mock stores.
6. **Kill switch (optional, recommended):**
   - On the Creator Hub **Configs** page, click **Create config**: key `liveops_paused`, type boolean, value `false`.
   - Use **Publish now**. It reaches servers in about 15 s to 1 min, without a restart.
   - Set it to `true` to stop all live boosts and events.
7. **RTBF templates:**
   - Go to Creator Dashboard > the game > **Configurations > Data stores manager > RTBF Deletion > Create Template**.
   - Type **Standard Key**, scope `global`, one template per row below, for `ch` = `dev` and `prod`. That makes 26 templates (limit 100).
     - `ThawPet_<ch>_v1`: `Player_{UserId}`
     - `ThawPet_<ch>_Journal_v1`: `J_{UserId}_h`, `J_{UserId}_0` … `J_{UserId}_7`, `T_{UserId}`
     - `ThawPet_<ch>_Admin_v1`: `A_{UserId}`
     - `ThawPet_<ch>_Bans_v1`: `B_{UserId}`
   - Ledger keys `trade_<id>` and the audit `feed` hold UserIds only in their values. For an erasure request, read the user's `T_<UserId>` index first and delete or redact those ledgers by hand, before the template deletes the index.
     - Since the Codex audit of 2026-12-09 (M1) every trade id is written to both players' index (state `open`) before its ledger can exist, and a failed write cancels the trade, so the index lists every ledger that holds the UserId. Entries still `open` were never decided or their state update was lost: read the ledger to see which.
     - The index keeps the 5,000 newest ids. If the Trades screen shows `dropped` above 0, older ledgers are no longer listed: find them by listing the trade store's keys (`trade_` prefix) and reading each value for the UserId.
   - Deleting `B_<UserId>` also lifts a ban.
8. **Every time the game's save version changes:** rebuild and republish the admin place (step 2, then Publish As over the admin place). The console refuses newer saves (`Migrate.supported`).

## 5. Doc citations (fetched 2026-12-09)

- Data store limits (key and name 50 characters, value 4 MB, per-key write 4 MB/min, server and experience request budgets, `UpdateAsync` counts as read and write, storage 500 MB + 1 MB per lifetime user): https://create.roblox.com/docs/en-us/cloud-services/data-stores/error-codes-and-limits
- Versions (one backup per UTC hour, kept 30 days after it is overwritten; `ListVersionsAsync`): https://create.roblox.com/docs/en-us/cloud-services/data-stores/versioning-listing-and-caching
- RTBF templates (`{UserId}` static pattern in name or scope, up to 100 templates, Data Stores Manager steps): https://create.roblox.com/docs/en-us/cloud-services/data-stores/right-to-be-forgotten
- Adding a place (File > Publish As > game tile > Add as a new place > Create): https://create.roblox.com/docs/en-us/production/publishing/publish-games-and-places
- MessagingService (1 kB per message, send 600 + 240 × players per minute, receive 40 + 80 × servers per topic, best effort, no delivery guarantee): https://create.roblox.com/docs/en-us/reference/engine/classes/MessagingService and https://create.roblox.com/docs/en-us/cloud-services/cross-server-messaging
- MemoryStore (quota 64 KB + 1.2 KB × users, 1,000 + 120 × CCU requests per minute, hash map value 32 KB, expiry up to 45 days, Studio scope isolated): https://create.roblox.com/docs/en-us/cloud-services/memory-stores and https://create.roblox.com/docs/en-us/cloud-services/memory-stores/hash-map
- Experience configs (Creator Hub or Studio only, publish in 15 s to 1 min, `UpdateAvailable` and `Refresh`): https://create.roblox.com/docs/en-us/production/configs
- Text filtering for broadcast (`TextService:FilterStringAsync`, `GetNonChatStringForBroadcastAsync`): https://create.roblox.com/docs/en-us/reference/engine/classes/TextFilterResult
- ProfileStore 1.0.3 (`MessageAsync`, `MessageHandler`, `GetAsync` view with `.Session`, `VersionQuery`, `StartSessionAsync` with `Steal` / `Cancel`): the vendored source in `Packages`. The console never calls view-mode `SetAsync`, which removes the session lock.
- `Players:BanAsync` (a platform alternative to the DataStore ban list, not used): https://create.roblox.com/docs/en-us/reference/engine/classes/Players

## 6. Checks still needed (Studio, then published dev place)

Offline evidence:
- `node tools/rbx-check.mjs` and `node tools/admin-check.mjs`: PASS.
- Specs: Journal 12, LiveOps 11, AdminGate 7, AdminActions 10, TradeJournal 19, all pass under `lune run tools/sim/run_specs.luau`.

Still needed:

1. **Game place in Studio, mock stores:**
   - QA `journal` after a short play: join, coins windows, petIn, zone and leave in order. Measure the bytes per event to replace the retention estimate.
   - QA `liveops boost coins 2 120`: the chip, its tip and the toast; catch Coins doubled within the cap; the chip ends on time. Take a screenshot.
   - `liveops event comet`: it starts through its own path.
   - `adminInbox`: a queued `coins` message applies once.
   - No new errors in the output.
2. **Admin place in Studio, `AdminMock`:**
   - Every tab opens and is readable on desktop (screenshot, spacing).
   - The LIVE switch refuses without the word.
   - A preview, then a commit, then the Audit entry.
   - A refused revert shows its fixes.
3. **Published dev place (after owner steps 1–5):**
   - Two servers. A boost and an event reach both within seconds.
   - The server list fills; target one server.
   - The kill switch stops and resumes the boost.
   - An online and an offline action each apply once.
   - Ban, kick and unban.
   - A revert of a real dev trade, and its refusal after a pet moved on.
   - A rollback to an hour-old version keeps receipts.
   - The username search works.
4. **Multiplayer trade:** both players' `T_` index and the ledger's new fields; an aborted trade logs `tradeTry`.

## 7. Limitations

- In Studio mock mode, the journal and live-ops record are in memory. MemoryStore (the server list) and `VersionQuery` (rollback) only work against real stores. MessagingService is best effort, so the 60–80 s poll is the guaranteed path.
- A revert or rollback needs every player involved to be offline. If a player joins during the few seconds the console holds the lock, the game's load asks ProfileStore to end the console's session; the console sees its session end, stops and reports the outcome as failed or unknown in the Audit, and a half-done revert is settled at that join by the trade protocol's recovery. Check the player's card after such a report.
- Events are not replayed by servers that start more than 120 s after the event's start. Boosts are picked up by any server while they run.
- No luck boost (no luck stat; mechanics freeze). No chat logging (owner decision).
- The trade ledger and the audit feed need a manual step for erasure requests (section 4, step 7).
