# Anti-cheat framework and in-game RBAC (spec revision 166)

Anticheat-design agent, branch `spec/rev166-anticheat` from `integration-10` 931caf7 (spec rev 165), offline, no
Studio, no gameplay code. Owner input: `design/owner-input/2026-12-10-anticheat-rbac.md` and
`design/owner-input/img/2026-12-10-admin-architecture.png`. Spec: GAME_SPEC "Revision 166", R49, §4 Security,
§4 Staff (RBAC), §5. Decisions: DECISIONS "spec revision 166". Plan: SAFE-01..SAFE-10, RBAC-01..RBAC-03.

The owner asked to formalise six pillars (Prevention, Detection, Forensics, Containment, Recovery, Enforcement)
plus continuous audit, and in-game staff rights that use the same Admin Command Service as the admin place with
a smaller function set. Much of it exists; section 1 says what, with evidence. Everything below is
Roblox-native (DataStore, MemoryStore, MessagingService, ConfigService, `Players:BanAsync`, TextChatService,
IntegrityService); no external service and nothing paid.

The owner's mechanics freeze (2026-12-09: new mechanics are post-release) has an owner-requested exception
here: these are protection systems, not gameplay. No player-facing rule, number or reward changes, except that
frozen pets, trade-blocked accounts and paused mechanics refuse with a plain message.

## 1. Inventory (integration-10 at 931caf7)

EXISTS = code and offline tests on the branch (Studio or published check may still be pending: the plan status
of the owning feature says which). PARTIAL = part of the pillar is there. MISSING = nothing yet.

| Pillar | Capability | Status | Evidence | Gap (feature) |
|---|---|---|---|---|
| Prevention | Remote pipeline: per-player token bucket, argument specs, pcall, logged refusals, aggregated flood drops | EXISTS | `src/server/Net/Guard.luau:153-178` (`Guard.on`: rate, `Validate.args`, handler), `:93-108` (rateDrop, Codex A9), `:145` (`Guard.dispatch` for engine tests); `src/server/Net/RateLimit.luau:16`; `tests/Guard.spec.luau:25-154` | — |
| Prevention | Argument validation helpers (finite, integer, range, string length, UserId, Instance class) | EXISTS | `src/server/Net/Validate.luau:7-150` | — |
| Prevention | Every client-to-server remote validated | PARTIAL | 26 C→S events and 3 functions in `src/shared/Net.luau:10-75`; 21 `Guard.on`/`onInvoke` sites; many pass no specs and validate in the handler (`src/server/init.server.luau:127` PetAction, `Systems/Ice.luau:2222-2235`, `Systems/Zones.luau:391`, `Systems/Purchases.luau:514`); `GetProfile` bypasses Guard (`Systems/Sync.luau:148`, own rate limit); `FtueStep` is declared (`src/shared/Net.luau:48`) with no server handler | One contract registry, a fuzz harness over every remote, `FtueStep` handled or removed (SAFE-01) |
| Prevention | Server authority over Coins (one path) | EXISTS | `src/server/Systems/Wallet.luau:1-5`, `:63` add, `:84` spend; cap `src/shared/Config/Economy.luau:7` (2^53 − 1) | — |
| Prevention | Movement budget (R21): speed and teleport checks, return to last valid position | EXISTS | `src/server/Systems/Movement.luau:5-14`; `tests/Movement.spec.luau:75-206` | Feed failures to Detection (SAFE-03) |
| Prevention | Thaw trace replay refusals counted | EXISTS | `src/server/Systems/ThawRejects.luau:55`; Guard QUIET reasons `src/server/Net/Guard.luau:18-37` | Feed to Detection (SAFE-03) |
| Prevention | Transaction safety: trade commit (ledger decision, crash-safe, idempotent apply, budget check, index first) | EXISTS | `src/server/Data/TradeJournal.luau:7-28`, `:279` commit, `:299` budget, `:407` recover; `src/server/Data/TradeStore.luau:87` (conditional UpdateAsync); `tests/TradeJournal.spec.luau:312-718` (crash after every step); TRD-02 todo (Studio) | — |
| Prevention | Transaction safety: receipts idempotent (PurchaseId before grant, grant after confirmed save) | EXISTS | `src/server/Systems/Receipts.luau:1-30`; `tests/Purchases.spec.luau:171-617`; SHP-01 todo | — |
| Prevention | Session locks, failed load never a new player, schema refusal of newer saves | EXISTS | `src/server/Data/PlayerData.luau:178` (StartSessionAsync), `:211` (`Migrate.supported`), `:291` (failed load kicks) | — |
| Prevention | Dev/prod data separation; unknown place refuses players | EXISTS | `src/server/Data/Stores.luau:11,21-30`; `src/server/Data/PlayerData.luau:386-389` | — |
| Prevention | Trading gated by `IsPaidItemTradingAllowed` | EXISTS | `src/server/Systems/Trade.luau:11`, `src/server/Systems/Perks.luau:273` | Device trust gate is an owner question (section 9) |
| Prevention | QA tools gated (Studio + UserId allowlist); trade test ports ignored live | EXISTS | `src/server/Systems/QA.luau:44-60`, `:721`; `src/server/Systems/Trade.luau:85-96` (audit L9) | Static check in the audit suite (SAFE-02) |
| Detection | Per-player suspicion score from accumulated events | MISSING | Refusals are logged and counted only (`Guard.onReject` hooks, `ThawRejects`, `Analytics` `ThawRejected`) | SAFE-03 |
| Detection | Economy anomaly monitoring | PARTIAL | Coins per 60 s window in the journal (`src/server/Data/JournalLogic.luau:31,51`; `Systems/Wallet.luau:14`); `TradeAnomaly` event (`src/server/Systems/Trade.luau:669`, `src/server/Analytics.luau:55`); AnalyticsService economy events | Reconciliation, model ceilings, impossible deltas, dupes (SAFE-04, SAFE-07) |
| Forensics | Per-player event history (sessions, Coins per minute, purchases, pets in/out, trades, admin actions) | EXISTS | `src/server/Systems/Journal.luau:121,148,164`; `tests/Journal.spec.luau:42-254`; ANL-01 todo | — |
| Forensics | Trade ledger with pet cards (source, obtained time, rarity, income), trade index per player | EXISTS | `src/server/Data/TradeJournal.luau:41-60,310`; index step 1b `:16`; ANL-02 todo | — |
| Forensics | Pet provenance (origin + every ownership hop on the pet) | PARTIAL | `src`, `at`, `zn` on the record (`src/server/Data/Template.luau:16-18`), GUID ids (`Systems/Pets.luau:121`), hops only in ledgers | Hop list on the pet, origin stamp, dupe registry (SAFE-07) |
| Forensics | Currency movement ledger | PARTIAL | Journal Coins windows (sources by type, sinks by type:sku, end balance) | Start balance, reconciliation, big-movement references, 35-day daily rollups (SAFE-08) |
| Containment | Kill switch | PARTIAL | ConfigService `liveops_paused` stops live-ops only (`src/server/Systems/LiveOps.luau:14,267-295`, held until read `:111-112`, Codex M2) | Per-mechanic and per-income-source switches (SAFE-05) |
| Containment | Freeze suspicious assets | PARTIAL | Pet lock `lk` is player-owned; trade escrow; `pendingTrade` lock | Staff/system freeze of a pet or an account (SAFE-06) |
| Recovery | Trade revert and profile rollback (offline, locked, receipts kept, trade-watermark check) | EXISTS | `admin/server/Locked.luau:172` revertPlan, `:532` rollbackPlan; Codex H1 `docs/reviews/2026-12-09-codex-audit.md:15`; ADM-03 todo | — |
| Recovery | Selective reversal of illegal operations across players without a wipe | MISSING | — | Cases with per-operation steps (SAFE-09) |
| Enforcement | Manual ban, unban, kick (DataStore list, join check, pings, sweep) | EXISTS | `src/server/Systems/Bans.luau:2-6,44-51`; `src/server/Data/BanLogic.luau:1-40`; ADM-05 todo | Platform `Players:BanAsync`, ladder, waves (SAFE-10) |
| Enforcement | Automatic sanctions, ban waves | MISSING | — | SAFE-10 |
| Admin | Admin place: allowlist, preview/confirm with typed reason, LIVE word, rate limits, single-use tokens, audit | EXISTS | `admin/server/Config.luau:11-13`; `src/server/Data/AdminGate.luau:24-58,88,155,175`; `admin/server/Writer.luau:54,481`; `src/server/Data/AdminAudit.luau`; `tests/AdminGate.spec.luau:21-109`; ADM-01, ADM-04, ADM-06 todo | — |
| Admin | Profile actions as ProfileStore messages applied once in the session's server | EXISTS | `src/server/Systems/AdminInbox.luau:1-11`; `src/server/Data/AdminActions.luau:73-258`; ADM-02 todo | — |
| Admin | Live delivery: MessagingService topic, 60–80 s poll fallback, MemoryStore server list | EXISTS | `src/server/Systems/LiveOps.luau:5-7,315,343`; OPS-05 todo | — |
| RBAC | Roles | PARTIAL | Two flags `write`, `live` on a code allowlist (`admin/server/Config.luau:7-13`) | Owner/Admin/Moderator/Helper with a stored roster (RBAC-01) |
| RBAC | In-game staff commands | MISSING | The game place has no admin remote by design (OPS-05-AC1) | RBAC-02, RBAC-03; OPS-05-AC1 restated |
| Continuous audit | Lint, types, build on every push; full merge gate (rbx-check, plan, sims, DOM specs vs baseline) | PARTIAL | `.github/workflows/ci.yml` (cloud tests off until repo vars exist); `C:/Noctivane/Sandbox/thaw-a-pet/merge-gate.sh` | A security suite and a static scan in the gate (SAFE-02) |
| Continuous audit | Independent review | PARTIAL | Codex audit 2026-12-09 (6 code findings fixed with regression specs, `docs/reviews/2026-12-09-codex-audit.md:15-31`) | Codex review of each feature's tests as an AC (all SAFE/RBAC) |

## 2. Architecture (owner image)

```
Admin Place (Control Center: admin.project.json)           Game place: player in a staff role (RBAC-03)
        |  AdminRequest (RemoteFunction, admin place only)        |  StaffCommand (RemoteEvent) / "/staff" chat command
        v                                                         v
Admin Command Service = shared server modules, run by the admin place server and by every game server:
  Data/Rbac (roles, matrix, caps) · Data/AdminCommands (registry: id, permission, surface, args, confirm, effect)
  · Data/AdminGate (tokens, reasons, rates) · Data/AdminAudit (one audit store for both surfaces)
        |                         |                                  |
   MessagingService           MemoryStore (live state)          DataStore (persistent state)
   topic ThawPet_<ch>_Ops:    ThawPet_<ch>_Servers (exists)     profiles (ProfileStore messages), LiveOps `ops` and `kill`,
   ops, ban, kick, unban,     ThawPet_<ch>_Live: kill mirror,   Bans, Admin audit, Staff, Security (S_, E_, review,
   kill, freeze, staff, wave  wave leases                       wave_), PetReg (R_)
        \_________________________|__________________________________/
                                  v
                Admin Agent on every game server (Systems/AdminAgent)
                applies pings, polls the stores, enforces kill switches, freezes, bans, runs due ban waves
```

Roblox has no standalone backend, so the Admin Command Service is not a separate server: it is one code path
that every command takes, in whichever server receives it. Its guarantees: the role is checked on the server
for every command, arguments are validated by the command's schema, rate limits and hourly caps apply per staff
member, every command writes an audit entry (`queued`, then `applied` / `refused` / `failed`), and every durable
effect is written to a DataStore or MemoryStore record before any ping. MessagingService only shortens the
delay (best effort, no delivery guarantee; docs below), so everything still works when it is degraded.

## 3. Prevention (SAFE-01)

- **Remote contract registry.** Each C→S remote is declared once with its rate, burst, argument specs (or a
  named handler-side validator) and its refusal classes. `Guard.registered()` lists them; a test fails when a
  name in `Net` has no registration, a registration has no rate, or code connects `OnServerEvent` /
  `OnServerInvoke` outside `Net/Guard`. `GetProfile`, `GetBestiary` and `GetDaily` move behind `Guard.onInvoke`
  (same limits). `FtueStep` gets a handler (order check, rate) or leaves `Net.EVENTS`.
- **Refusal classes.** Each handler refusal reason is `stale` (a UI race an honest client can hit: lag, a
  closed window, a sold pet) or `forge` (impossible from the official client: an unowned uid in an offer, an
  unknown title or look id, a block id of another zone, a level past max, wrong types). Only `forge`, `args`
  and floods feed Detection; `stale` and `error` (our bugs) never score a player.
- **Fuzz harness** (engine, `tests/SecurityFuzz.spec`): every remote through `Guard.dispatch` (functions through
  the invoke path) with a corpus per argument: nil, wrong primitive types, NaN, +inf, −inf, −0, 2^53, 1e308,
  fractions where integers are expected, negative counts, empty and 100,000-character strings, strings with
  control and invalid UTF-8 bytes, nested and oversized tables (1,000 entries), mixed-key tables, Instances of
  the wrong class, another player's character and Player, destroyed Instances, extra arguments. It asserts:
  no `error` refusal, the target profile deep-equal before and after (no Coins, pet, level or flag change), the
  server still answers. A flood of 500 calls in one second to each remote is accepted at most burst + rate.

**As built (SAFE-01, branch `feat/safe-01`).** `src/server/Net/Contracts.luau` (pure, loads offline) holds the
registry: 37 contracts, one per name in `Net.EVENTS`, `Net.UNRELIABLE` and `Net.FUNCTIONS` (25 client-to-server
events, 3 functions, 9 server-to-client remotes; 35 = 24 + 2 + 9 since spec rev 168 removed `DailyClaim` and
`GetDaily` with the daily reward). Each has `kind`, `rate`, `burst`, `args` (Validate specs;
`check` specs name their validator, e.g. `Contracts.uidList`, `TraceLogic.samplesOk`),
`sources` (the files whose refusal reasons it returns) and optional per-remote `classes`. Systems keep their
old rate constants as aliases of their contract. `Net/Guard` claims a contract per registration (`Guard.on`,
`Guard.onInvoke`; a missing contract, a wrong kind or a second registration is an error), registers a sink
for every server-to-client remote in `Guard.start` (a client's call is refused `direction`, class forge,
quietly), and passes `(player, remote, reason, count, class)` to the `onReject` hooks (SAFE-03 reads `class`;
no scoring yet). `Guard.missing()` lists contracts without a registration (the server warns at startup).
Strings in every spec are now UTF-8 without control bytes unless the spec allows them (`PetRename`'s name,
which `PetNameLogic.sanitize` cleans). `GetProfile` is behind `Guard.onInvoke` (1/s, burst 3; a second call in
flight is refused `busy`, class stale); `FtueStep` is removed (no client fires it, no server listens).
Classes: `Contracts.REASONS` maps every reason literal of the sources (stale: UI races and closed windows;
forge: impossible from the official client; args: shape; error: our bugs); `classOf` checks the remote's own
`classes` first (`ShopAction` "owned" is stale; elsewhere "owned" is forge), then Guard's reasons
(`rate`, `args`, `error`, `refused` = error, `paused`, `direction` = forge; SAFE-05 added `starting` = paused,
the fail-closed trade switch before this server read any kill state). An unknown reason counts as error
and is listed by `Guard.unclassified()`. Tests: `tests/SecurityContract.spec` (offline), `tests/SecurityFuzz.spec`
(engine); `docs/reviews/SAFE-01-tests-brief.md` lists what each proves and the known gaps. The admin place's
`AdminRequest` (`admin/server`) is outside this registry; SAFE-02's scan covers `admin/`.

**Revised after the Codex test review (2026-12-10, `docs/reviews/SAFE-01-codex-test-review.md`).**
- *Identifier policy.* Every non-free-text string spec (ids, keys, list members) refuses C0 and C1 controls
  and the invisible format characters: soft hyphen, U+061C, Hangul fillers, U+180E, U+200B..U+200F,
  U+2028..U+202E, U+2060..U+206F, U+FEFF, U+FFA0, U+FFF9..U+FFFB and tags U+E0000..U+E007F
  (`Validate.invisible`, reason `control`). Pet names stay free text at the contract; `PetNameLogic.sanitize`
  refuses the same set (plus ZWJ) as "name invalid".
- *List members.* PetAction's uids (`Contracts.uidOrUids`: one uid or 1..128), TradeSetOffer's offer
  (`Contracts.uidList`, 0..64) and SetWishlist (`Contracts.numberList`, 0..64 integers) check every member
  and refuse holes and non-number keys at the contract; the handlers' parsers keep their own limits.
- *Echo.* A contract may carry `echo` (fields its refusals add to the client payload) and `notifyQuiet`.
  TraceBegin's echo (block id, focus entry) now rides on Guard's argument refusals too, so the client's focus
  ends at once instead of after its timeout (a regression found by the review, #10).
- *RemoteFunctions.* Guard runs one call per player and function at a time; a second is answered nil and
  refused `busy` (stale, silent); every end (answer, raise, the player leaving: `Guard.playerLeft`) clears it.
  Sync's own `inFlight` table is gone.
- *Binding.* Guard records a remote (stats, kind, pipeline) only after its transport bound it, so a remote
  that failed to bind stays in `Guard.missing()`; each server-to-client sink binds under its own pcall.
- *Daily.* `Daily.snapshotOf` / `Daily.clearSnapshot` let the engine tests prove that only an answered
  GetDaily writes the claim's income snapshot. Spec rev 168 removed both with the daily reward; the state the
  oracle now tracks in that role is the VIP daily's promise (`VipDaily.promiseOf`: the amount the last sync
  showed, which a claim pays at least): only an answered GetProfile of a VIP owner may write it.
- *Kill switches (merged with SAFE-05).* The gates' refusals `paused` and `starting` are class paused (never
  scored, the player is told). `tests/SecurityContract.spec` checks every gated remote's switch answers and
  that the gate sits in the remote's declared sources; `tests/SecurityFuzz.spec` drives each gated remote's
  probe through Guard with nothing read ("starting") and with every mechanic switch on ("paused").

## 4. Detection (SAFE-03, SAFE-04)

### 4.1 Signals and score (SAFE-03; `Config/Security`, `Logic/SuspicionLogic` pure, `Systems/Suspicion`)

| Signal | Category | Source | Weight | Cap per 10 min | Notes |
|---|---|---|---|---|---|
| `net.args` | net | Guard `args` refusal | 1 | 5 | old clients after an update can send stale shapes |
| `net.flood` | net | ≥ 3 aggregated rate windows of one remote in 60 s | 3 | 9 | |
| `net.forge` | net | handler refusal of class `forge` | 4 | 12 | |
| `move.return` | move | R21 return (3 failed checks in 5 s) | 2 | 10 | lag rules below |
| `move.teleport` | move | one sample over 4× its budget | 6 | 18 | lag rules below |
| `thaw.replay` | thaw | more than 30 trace replay refusals in 60 s | 1 | 5 | |
| `thaw.rate` | thaw | melt progress faster than the beam maximum at the player's stats | 6 | 18 | |
| `catch.reach` | catch | catch attempt beyond reach after `Movement.check` | 3 | 9 | |
| `econ.rate` | econ | SAFE-04 window over 1.5× its model ceiling | 10 | 20 | |
| `econ.pets` | econ | pets in over the catch model | 10 | 20 | |
| hard `econ.drift` | econ | a Coins window that does not reconcile | 50 | 50 | opens a case |
| hard `econ.impossible` | econ | over 3× the ceiling, or one add over its source's cap | 50 | 50 | opens a case |
| hard `trade.anomaly` | trade | `TradeAnomaly` (a given pet gone at apply) | 50 | 50 | opens a case |
| hard `pet.dupe` | trade | registry hop mismatch (SAFE-07) | 50 | 50 | opens a case, freezes the pet |

- **Score:** the sum of weights decayed with a 7-day half-life (slow, so repeated patterns build up across
  sessions). Tiers: watch ≥ 20, review ≥ 50 (the player enters the review list), restrict ≥ 100 **and** signals
  from ≥ 2 categories **and** ≥ 2 sessions (automatic trade restriction for 72 h, SAFE-10, and a ban-wave
  candidate that a human must confirm).
- **No ban on a single signal, ever.** A hard signal opens a case and freezes the asset involved; it does not
  restrict the account unless another category also scores. Bans are always human-confirmed (SAFE-10).
- **False-positive safety:** per-signal caps per 10 minutes; movement and thaw signals are ignored while
  `Player:GetNetworkPing()` is over 0.35 s, for 10 s after a spawn, respawn or server move, and during a server
  hitch (a frame over 0.25 s); `Player.DeviceTrustLevel` is context only (never a signal: web players report
  `None`); fixtures of honest laggy play (the `tests/LagModel.luau` profiles) must stay under watch.
- **Studio and QA excluded:** in Studio the score runs in memory (QA command `suspicion <user>`), is never
  persisted and never freezes or sanctions; tests opt in with an explicit test mode. Staff are not exempt.
- **Tuning live:** every weight, cap and threshold is in `Config/Security`, overridable without a restart by the
  ConfigService JSON key `security_tuning` (validated; an invalid value is ignored and logged).
- **Persistence:** `ThawPet_<ch>_Security_v1` key `S_<UserId>` (score, last decay time, per-category sums, the
  50 newest signals compact, tier, case ids, sanction history). Read once at join; written on a tier crossing,
  a hard signal, and at leave when the score moved by 5 or more; at most once per 60 s per player. Players at
  review or above are listed in key `review` (500 newest: UserId, tier, time; pruned after 30 days).

**As built (SAFE-03, branch `feat/safe-03`).** `Config/Security` and `Logic/SuspicionLogic` live under
`src/server` (thresholds never replicate). Sources: `Guard.onReject` (args, forge; stale, error, paused and rate
never score), `Guard.onRateWindow` (`net.flood`: 3 windows of one remote in 60 s), `Movement.onSampled`
(`move.teleport`: a sample over 4 × (`MoveLogic.cap` + the sample's refill)), `Movement.onReturned` (R21 only),
`Ice.onCorrection` (`thaw.replay`: more than 30 `scaled`/`drift` corrections in 60 s, because trace refusals are
stale; `thaw.rate`: more than 6 s of beam claimed past the bank in 60 s), `Catch.onReach` (`catch.reach`: 3 s in
net range with no ground within reach below), `Trade.onAnomaly`. `econ.*`, `pet.dupe` and `item.drift` (category
econ) are ids for SAFE-04/SAFE-07/INV-02 to call `Suspicion.signal`. Lag rules: ping over 0.35 s holds 5 s; spawn
grace from `Movement.sincePlaced` (spawn, respawn, server moves; R21/R13 corrections do not restart it); hitch
held 3 s after a frame over 0.25 s. Restrict counts a category while its decayed points are ≥ 0.5 and a session
for 14 days after its newest scored signal. Effects are hooks (`onCase`, `onTier`) for SAFE-06/SAFE-10;
`AUTO_RESTRICT` is off until the review-list rate is measured (risk 8). Writes merge pending signals onto the
stored record inside `UpdateAsync`; a failed read is merged at the next write. With the spec's weights, 5 minutes
of forged offers and 2× speed give 22 points (watch), not review (AC3 uses a test tuning). Tests:
`tests/Suspicion.spec`, `tests/SuspicionEngine.spec` (Studio), brief `docs/reviews/SAFE-03-tests-brief.md`.

### 4.2 Economy monitors (SAFE-04; `Logic/EconomyGuardLogic` pure, hooked to the journal's Coins window)

- **Reconciliation:** each 60 s window carries its start balance; start + sources − sinks + admin deltas must
  equal the end balance; `coinsEarned` never falls. A miss is `econ.drift` (an exploit or a bug: both need eyes).
- **Model ceilings per source**, from the same `EconomyLogic` functions that pay, at the stat caps (Coins ×6):
  `Income` (steady rate × window + collector cap), `Catch` (P99 catches per minute from `catch_sim` × 1.5 ×
  the best zone's top reward), lumps by their own caps (`Milestone` tiers newly done, `Daily` and `VipDaily`
  once per UTC day, `CoreIce` / `GreatIce` / `Comet` per event joined, `CoinPack` only with a matching receipt
  in the same window). Over 1.5× → `econ.rate`; over 3× or a single add over its source cap → `econ.impossible`.
- **Pets:** pets in from thaws per window ≤ the catch ceiling; uid set delta per window = petIn − petOut events;
  a record out of config ranges (size, stars, Spark, unknown species) repaired by `Migrate.sanitize` is a system
  integrity note (the pet is frozen, the player is not scored).
- **Server view:** sums per source per minute ride the existing server heartbeat entry (`ThawPet_<ch>_Servers`);
  the admin place shows per-server and total Coins per minute against the model. No new store.

## 5. Containment (SAFE-05, SAFE-06)

### 5.1 Kill switches (SAFE-05; `Config/KillSwitches`, `Logic/KillLogic` pure, in the Admin Agent)

- **Switches (16; spec rev 171 retires `daily` and `src.Daily` with rev 168's daily reward: a stored entry is an
  unknown id, kept in the record but never applied, and a write is refused).** Mechanics: `trade`,
  `tradeVouchers`, `release`, `evolve`, `rename`, `shop` (prompts only), `voucherUse`, `vipDaily`, `staffInGame`.
  Income sources: `src.Catch`, `src.Income`, `src.CoreIce`, `src.GreatIce`, `src.Comet`, `src.Milestone`,
  `src.VipDaily`. `CoinPack` and receipts are never
  switchable: a paid receipt is always processed (Roblox redelivers an unresolved one forever; §4 Shop).
- **Effect.** A paused mechanic refuses with reason `paused` and one plain toast ("Trading is paused right
  now."); open trade windows close with nothing moved (a commit past its decision settles as usual); a paused
  source pays 0 and the journal counts the withheld amount; play continues.
- **State.** Effective = ConfigService JSON key `killswitch` (owner, Creator Hub; can only turn things off)
  OR the record `ThawPet_<ch>_LiveOps_v1` key `kill` (`{ rev, sw = { [id] = { on, scope = "all" | JobId, by,
  reason, at, untilAt? } } }`) mirrored to MemoryStore hash map `ThawPet_<ch>_Live` key `kill`.
- **Live in seconds.** Writer: DataStore record, then the MemoryStore mirror, then a `kill` ping. Servers:
  re-read on the ping (≈ 1–3 s), MemoryStore every 8 s, DataStore with the ops poll (60–80 s); config through
  `UpdateAvailable` (published in 15 s–1 min). Target without MessagingService: 10 s including scheduling and read latency.
- **Fail rules.** Fail-closed for `trade` and `tradeVouchers`: held until a kill state has been read once
  (MemoryStore, DataStore or config) since the server started; the trade button says "Trading is starting up".
  Fail-open for income sources and the core loop (availability). After the first read, a failed read keeps the
  last known state. A switch with `untilAt` ends by itself.
- **Built (SAFE-05, branch `feat/safe-05`).** Rev 168 removed the daily reward: no `daily` / `src.Daily`
  switch (16 switches: 9 mechanics, 7 sources). Files: `Config/KillSwitches` (list, keys, timings),
  `Logic/KillLogic` (pure: read, effective, validate, apply, refusal, withholds), `Data/KillStore` (writer:
  record, mirror, ping), `Systems/KillSwitch` (the server's reads and state, `refusal(id)`, `withholds(source)`,
  `onChanged`, heartbeat `kill = { r, k, on }`, QA command `kill`). Gates at the start of each path return
  `(false, "paused" | "starting")` through Guard (no Guard or Net change): `Trade.invite/respond (accept)/setOffer/
  setReady/confirm` and again in `commit` before anything is locked; `Pets.handleAction` release and evolve;
  `PetNames.rename`; `Purchases.prompt` (receipts untouched); `VipDaily.claim` (the claim stays open).
  `tradeVouchers`, `voucherUse`, `staffInGame` have no path yet (VOU-01, RBAC-03 call `KillSwitch.refusal`).
  `Wallet.add` withholds a paused source (journal `coins` window `wh = { [source]: n }`, never `inn`), one
  "Some Coin rewards are paused right now." per pause state; reward toasts still show the computed amount.
  A missing mirror value (never written or expired) is not a first read; a record read (also an empty one)
  and a loaded config are. One entry per switch id: the latest write wins (a JobId pause replaces an "all").
  Admin place: tab "Kill switches" (preview, reason, audit `kill` with before/after/rev/note; per-server rev and
  read state from the heartbeat). Owner step: Creator Hub config key `killswitch`, JSON, e.g. `{"trade": true}`
  (or `["trade"]`); only `true` pauses, the config can never clear a record switch.

### 5.2 Asset freeze (SAFE-06)

- **Pet:** `fz = { r = reason code ≤ 16, at, c = case id? }` on the record. A frozen pet cannot be offered,
  released, evolved or used as evolve material; it still shows, follows and earns (its holder may be innocent).
  The client shows a small lock badge and "Under review" in the detail; no other text.
- **Account:** `sec = { tradeBlock = { r, at, c?, untilAt }?, hold = boolean? }` on the profile. `tradeBlock`
  refuses trading and voucher trades; `hold` also refuses release and evolve.
- **Who:** hard signals (automatic, the pet or the trade), staff commands (Moderator+), the admin place.
  Unfreeze: Moderator+ with a reason. Online targets change in their session's server at once; offline targets
  by ProfileStore message at the next join (the ADM-02 path). A pet in an open offer leaves the offer (Ready
  cleared); a pet in a committing trade is frozen at whoever holds it after settlement.
- **Schema:** `fz` and `sec` ship with the next schema version step (7 if VOU-01's 6 has shipped, else 6), so a
  server that does not know freezes refuses those profiles instead of trading a frozen pet (`Migrate.supported`).

## 6. Forensics (SAFE-07, SAFE-08)

### 6.1 Pet provenance and dupe registry (SAFE-07)

- **On the pet** (compact, no UserIds, so RTBF-safe): `pv = { o = origin (thaw | core | comet | great | evolve |
  admin | legacy), t = origin time, z = zone?, s = origin server stamp (8 characters of the JobId, "studio"),
  h = ownership hops, tr = the 6 newest trade ids, p = evolve parents' uids (≤ 4)?, a = admin audit id? }`.
  `Pets.grant` stamps every creation path; `TradeJournal.apply` appends the hop (reverts too); load backfills
  `{ o = "legacy", t = at }` once. About 80 bytes plus 40 per hop; worst case 500 pets × 320 B ≈ 160 KB of the
  4 MB key.
- **Full chain:** each ledger card carries the pet's `pv` at that trade, so walking from the oldest listed trade
  id back through the ledgers yields every hop; the admin place shows the chain with each side's UserId from
  the ledger (the ledgers' erasure step from rev 164 still covers UserIds).
- **Dupe registry:** `ThawPet_<ch>_PetReg_v1` key `R_<uid>` (38 characters) = `{ h, tr, at, st }`, written after a
  trade commits (async queue, retried, never blocks or aborts a trade) and on admin add/remove. UpdateAsync
  accepts h = stored h + 1 (or a first entry); the same trade id again is a no-op; anything else is
  `pet.dupe`: both copies are frozen (this server's copy at once; the other holder found through `tr` →
  ledger → receiver, frozen by ProfileStore message) and a case opens.

### 6.2 Currency movement ledger (SAFE-08)

- The journal's Coins window gains the start balance `b0` and up to 8 references (PurchaseId, achievement id,
  event id) for lump sources; a single movement over 25 % of the balance or over 1e9 Coins gets its own
  `coinBig` event. Sampling stays at one window per active minute (rev 164 budget).
- `ThawPet_<ch>_Security_v1` key `E_<UserId>`: a 35-day ring of UTC-day rollups (sources and sinks by type,
  start and end balance, windows, drift count), merged at leave and hourly in long sessions.
- Admin place: Coins history (windows, days, reconciliation state per window).

## 7. Recovery (SAFE-09)

A **case** (in `S_<UserId>` of its primary player, ≤ 20 cases) lists operations by id, never other players'
UserIds: `petRemove` (uid; resolved to its current holder), `tradeRevert` (ADM-03), `coinsClaw` (amount from
flagged windows; clamps at 0, the rest recorded), `restoreGiven` (an innocent counterparty gets back what they
gave the suspect, when the suspect still holds it), `unfreeze`, `voucherRemove` (registered by VOU when it ships).
The admin place previews the whole plan as per-profile before/after, then commits step by step; each step is
idempotent by `case id + step` (the ProfileStore message id, or ledger id `<trade>-C<case>` for reverts),
online by message, offline under the ADM-03 lock; failed steps stay listed and retryable; every step is audited.
Profiles not in the plan are never read for writing. There is no global wipe path.

## 8. Enforcement (SAFE-10)

- **Ladder:** note → warn (an in-game notice now or at the next join; journaled) → restrict (`tradeBlock` 72 h,
  7 d or until lifted; `hold`) → temporary ban (1, 7, 30 days) → permanent ban. Repeat offences step up
  (own record plus `Players:GetBanHistoryAsync`).
- **Automatic:** warn and restrict only (score tier, section 4.1), plus marking a ban-wave candidate. Never an
  automatic ban.
- **Ban:** `Players:BanAsync` with `ApplyToUniverse = true`, `Duration` in seconds (−1 permanent),
  `DisplayReason` a fixed rules sentence with the appeal route (≤ 400, filtered by Roblox), `PrivateReason` =
  case id and reason codes (≤ 1000, no personal data), `ExcludeAltAccounts` and `ApplyDeviceBlock` per the
  owner's answer (section 9). `Players.BanningEnabled` must be on (Studio property; owner step). Our `B_<UserId>`
  record stays: history, case, admin, and the join check as a backstop and the dev/Studio path (Studio bans do
  not apply to production). Unban: `Players:UnbanAsync` and the record.
- **Ban waves:** `ThawPet_<ch>_Security_v1` key `wave_<id>` = `{ state draft | scheduled | running | done |
  cancelled, due, entries ≤ 200 { u, case, dur }, results, by, reason }`. Each entry's case needs a Moderator+
  confirm; the wave needs an Admin+ commit (typed reason, LIVE). At `due` one game server's Admin Agent claims a
  MemoryStore lease (`ThawPet_<ch>_Live` key `wave_<id>`, 120 s, renewed) or the admin place runs it; BanAsync in
  chunks of ≤ 50 UserIds, one call per 5 s, failed users retried 3× with backoff; each entry re-checks its case
  just before banning; a re-run skips done entries. UserIds in a wave are pruned to counts 30 days after it ends.

## 9. RBAC (RBAC-01..RBAC-03)

### 9.1 Roles and storage (RBAC-01)

- Roles, highest first: **Owner** (server-only code list in both places, `Config.OWNERS`; the root of trust,
  never stored or revoked by data), **Admin**, **Moderator**, **Helper**.
- Roster: `ThawPet_<ch>_Staff_v1` key `staff` = `{ v, rev, members = { [UserId] = { r, by, at, note? } } (≤ 100),
  log (50 newest changes) }`. Written only by the admin place: Owner grants or revokes Admin, Moderator,
  Helper; Admin grants or revokes Moderator and Helper; nobody changes their own role or grants a role at or
  above their own. Every change is audited and pinged (`staff`).
- Game servers read the roster at start, every 60–80 s and on the ping. Fail-closed: before the first read only
  code Owners count; after 10 minutes without a successful read, non-Owner staff are refused until one succeeds.
- The rev 164 allowlist becomes `OWNERS`; its `write` / `live` flags become the matrix below.

### 9.2 Permission matrix (✓ allowed; G = in game, P = admin place)

| Permission | Helper | Moderator | Admin | Owner | Surface |
|---|---|---|---|---|---|
| Player summary (tier, signals, freezes, sanctions, cases) | ✓ | ✓ | ✓ | ✓ | G, P |
| Spectate a player in this server (camera only) | ✓ | ✓ | ✓ | ✓ | G |
| Warn | ✓ | ✓ | ✓ | ✓ | G, P |
| Journal, trades, ledgers, provenance, Coins history | — | ✓ | ✓ | ✓ | P (G: last 20 events) |
| Kick from this server | — | ✓ | ✓ | ✓ | G, P |
| Freeze / unfreeze a pet; restrict / unrestrict trading | — | ✓ | ✓ | ✓ | G, P |
| Temporary ban ≤ 24 h | — | ✓ | ✓ | ✓ | G, P |
| Temporary ban ≤ 30 d | — | — | ✓ | ✓ | G, P |
| Permanent ban, unban | — | — | ✓ | ✓ | P |
| Confirm a case for a ban wave | — | ✓ | ✓ | ✓ | P |
| Commit a ban wave | — | — | ✓ | ✓ | P |
| Kill switch, this server | — | — | ✓ | ✓ | G, P |
| Kill switch, all servers | — | — | ✓ | ✓ | G, P |
| Server announcement (filtered) | — | — | ✓ | ✓ | G (this server), P (all) |
| Profile actions (Coins, heater, pets, boosts, vouchers) | — | — | ✓ | ✓ | P |
| Trade revert, rollback, selective reversal (cases) | — | — | ✓ | ✓ | P |
| Live-ops (boosts, events, announcements to all) | — | — | ✓ | ✓ | P |
| Grant / revoke Moderator and Helper | — | — | ✓ | ✓ | P |
| Grant / revoke Admin; security tuning | — | — | — | ✓ | P |
| Read prod data in the admin place (after LIVE) | ✓ | ✓ | ✓ | ✓ | P |

Target rule: no write against a staff member of equal or higher role, and no write on oneself. Hourly caps per
member (not Owner): Helper 30 warns; Moderator 20 kicks, bans and freezes together; Admin 60 writes. A cap hit
is refused and audited.

### 9.3 Admin Command Service and Admin Agent (RBAC-02)

`Data/AdminCommands` registers each command once (id, minimum role per surface, argument schema, target rule,
confirm, effect kind, rate class); the admin place's Writer kinds and the in-game set both come from it, so a
command cannot exist on one surface with weaker checks. Both surfaces audit into `ThawPet_<ch>_Admin_v1`
(`A_<UserId>`, `feed`) with `via = place | game`, the JobId and the place version. `Systems/AdminAgent` gathers
the game-side pieces (Bans, the LiveOps message listeners, AdminInbox, kill switches, freezes, wave execution).
OPS-05-AC1 is restated: the game place holds no admin-place module (Reader, Writer, Locked, the console UI) and
no roster or role data in replicated containers; its only admin surface is the staff command remote.

### 9.4 In-game commands (RBAC-03)

- **Entry:** a TextChatCommand `/staff` (server `Triggered` gives the sender's TextSource UserId;
  `DeliverMessage` false, so the text is never delivered to others) opens the staff panel for staff and does
  nothing visible for anyone else; text forms `/staff kick <name> <reason>` work too. The panel lists only the
  commands the server sent for that role. Its actions use one RemoteEvent `StaffCommand` (Guard 1/s, burst 3;
  specs: command id ≤ 24, target UserId, a per-command argument table, reason 5–200) with a preview, a single-use
  token (60 s, that member, that command and target) and a confirm.
- **Server-side always:** role from the cached roster, permission, target rule, schema, caps, kill switch
  `staffInGame`; the client's panel is cosmetic. Reasons are filtered before anyone else sees them.
- **Degraded MessagingService:** local effects (kick, warn, freeze of a player here) apply at once; cross-server
  effects are store writes that the poll picks up (kill switches ≤ 10 s, bans at the next join or sweep).

## 10. Continuous audit (SAFE-02)

- `node tools/security-audit.mjs`: a static scan of `src/` and `admin/` (no `OnServerEvent` / `OnServerInvoke`
  outside `Net/Guard`; every C→S remote registered with a rate; no roster, role table or `OWNERS` under
  `src/shared` or `src/client`; QA entry points behind `RunService:IsStudio()`; no `loadstring`, no
  `getfenv` / `setfenv`; no `HttpService` request in the game place) plus the offline security specs through
  `lune run tools/sim/run_specs.luau`. Exit 1 on any failure. Added to CI's check job and to the coordinator's
  merge gate (one line), so it runs after every merge.
- Engine security specs (`tests/Security*.spec`) run in the Studio batch after each group of merges (owner rule:
  batches) and in `rbx-cloud test` when CI's cloud job is enabled.
- **Test classes:** (1) remote fuzzing of every RemoteEvent and RemoteFunction (section 3); (2) rate floods;
  (3) economy invariants (one Coins path, whole non-negative balances, cap, reconciliation, ceilings);
  (4) trade atomicity and dupes (the TradeJournal crash matrix, freeze during a trade, registry mismatch);
  (5) receipts idempotency (existing); (6) rollback and selective reversal (plans, idempotent steps, untouched
  profiles); (7) RBAC denial cases (every command × every lower role, self and higher-role targets, a role
  revoked mid-session, stale and reused tokens, forged arguments, non-staff `/staff`); (8) kill-switch effect
  and the fail-closed matrix; (9) provenance integrity (every grant path stamps `pv`, hops append, backfill,
  registry); (10) detection (weights, caps, decay, tiers, Studio exclusion, honest-lag fixtures under watch);
  (11) static scan.
- **Owner rule (2026-12-10):** the implementer writes the tests and must not trust them alone; Codex judges
  whether they are correct. Every SAFE and RBAC feature has a review AC: the owner (or the coordinator on the
  owner's instruction) asks Codex to review that feature's tests; findings and resolutions are recorded in
  `docs/reviews/<date>-codex-tests-<ID>.md`; the feature is not done while a finding about test correctness is
  open. Claude does not start Codex itself (studio rule).

## 11. Stores and budgets (limits from section 12)

| Store / structure | Keys | Writes | Size |
|---|---|---|---|
| `ThawPet_<ch>_Security_v1` | `S_<UserId>` | tier crossing, hard signal, leave if moved ≥ 5; ≤ 1/60 s | ≤ 8 KB |
| same | `E_<UserId>` | leave, hourly in long sessions | ≤ 12 KB (35 days) |
| same | `review`, `wave_<id>` | tier ≥ review (rare); staff | ≤ 500 entries; ≤ 200 entries |
| `ThawPet_<ch>_PetReg_v1` | `R_<uid>` | 1 UpdateAsync per pet moved by trade, admin add/remove | ≈ 100 B |
| `ThawPet_<ch>_Staff_v1` | `staff` | admin place only | ≤ 100 members |
| `ThawPet_<ch>_LiveOps_v1` | `kill` (new key) | admin place, staff | < 6 KB (16 entries × reason ≤ 200) |
| MemoryStore hash map `ThawPet_<ch>_Live` | `kill`, `wave_<id>` | per switch change; lease renewals | < 8 KB |

- **Per honest player:** +1 read at join (`S_`), +1–2 writes per session (`S_` at leave when moved, `E_`). At
  30-minute sessions that is about 0.05 writes per minute per CCU, under 0.3 % of the experience write limit
  (300 + 20 × CCU per minute); the rev 164 journal stays the largest user (≈ 0.5 per minute per CCU).
- **Trades:** ≤ 12 registry UpdateAsync per trade (each counts as a read and a write); at one trade per player
  per hour that is 0.2 per minute per CCU, 1 % of the write limit.
- **Per server:** MemoryStore `kill` every 8 s = 7.5 units per minute per server; at 16 players per server that is
  0.47 units per minute per CCU against 1,000 + 120 × CCU. DataStore: +1 read of `kill` per ops poll, +1 roster
  read per 60–80 s (≈ 2 reads per minute per server against 60 + 40 × players).
- **Memory quota:** the live hash map stays under 8 KB against 64 KB + 1.2 KB × users; the review list is a
  DataStore key so it never competes for MemoryStore quota at low player counts.
- **Storage:** experience quota 500 MB + 1 MB × lifetime users; the new per-player keys add ≤ 20 KB worst case
  per player (much less on average) and `pv` ≤ 160 KB worst case inside the profile.
- **MessagingService:** one publish per command; well under 600 + 240 × players sent per server per minute and
  40 + 80 × servers received per topic per minute.
- **BanAsync:** an HTTP call per UserId with unspecified throttling; waves pace one call (≤ 50 users) per 5 s.

## 12. Doc citations (fetched 2026-12-10)

- `Players:BanAsync` (`UserIds` ≤ 50, `Duration` seconds or −1, `DisplayReason` ≤ 400 filtered,
  `PrivateReason` ≤ 1000, `ApplyToUniverse` default true, `ExcludeAltAccounts` default false,
  `ApplyDeviceBlock` default false, server only, `BanningEnabled` set in Studio, Studio bans do not apply to
  production, `UnbanAsync`, `GetBanHistoryAsync`): https://create.roblox.com/docs/en-us/reference/engine/classes/Players
- Experience configs (`GetConfigAsync`, `GetValue` nil for a missing key, `UpdateAvailable` + `Refresh`, publish
  15 s–1 min, JSON values ≤ 100,000 characters, edited on Creator Hub or Studio, throws only when never loaded,
  `SetTestingValue` for tests): https://create.roblox.com/docs/en-us/production/configs
- MemoryStore (quota 64 KB + 1.2 KB × users, 1,000 + 120 × CCU request units per minute, hash map `UpdateAsync`
  ≥ 2 units, per-key ≈ 5,000 writes and 15,000 reads per minute, value ≤ 32 KB, expiration ≤ 3,888,000 s, Studio
  scope isolated): https://create.roblox.com/docs/en-us/cloud-services/memory-stores
- MessagingService (best effort, 1–2 s typical, message 1 kB, 600 + 240 × players sent per server per minute,
  40 + 80 × servers received per topic per minute, 400 + 200 × servers for the game, subscriptions 20 + 8 ×
  players): https://create.roblox.com/docs/en-us/reference/engine/classes/MessagingService and
  https://create.roblox.com/docs/en-us/cloud-services/cross-server-messaging
- Data stores (key and name ≤ 50 characters, value 4,194,304 characters, per-key writes 4 MB per minute; server
  read and write 60 + 40 × players per minute each, list 5 + 2 × players; experience read 300 + 40 × CCU, write
  300 + 20 × CCU; `UpdateAsync` counts as both; storage 500 MB + 1 MB × lifetime users, compressed latest
  versions; a failed write may still have landed): https://create.roblox.com/docs/en-us/cloud-services/data-stores/error-codes-and-limits
- TextChatCommand (`Triggered(originTextSource, unfilteredText)` fires on the sending client and the server;
  `DeliverMessage` false sinks the message; `AutocompleteVisible`): https://create.roblox.com/docs/en-us/reference/engine/classes/TextChatCommand
- Device trust (`Player.DeviceTrustLevel` Pending / Unknown / None / Standard / Full, read on the server, always
  Pending in Studio; web browsers report None; `IntegrityService.EvaluatePlayerDeviceTrust`; the "trade hangout"
  policy: None can't trade): https://create.roblox.com/docs/en-us/scripting/security/device-trust
- `Player:GetNetworkPing` (round-trip latency in seconds): https://create.roblox.com/docs/en-us/reference/engine/classes/Player
- Rev 164 citations (versions, RTBF templates, text filtering) stay valid: `docs/notes/ADMIN-CONSOLE-164.md` section 5.

## 13. Risks and owner questions

1. **Ban scope:** `ExcludeAltAccounts` (Roblox default false: bans spread to suspected alts, which can hit a
   sibling on a shared device) and `ApplyDeviceBlock` (default false). Recommended: alts on for permanent bans
   only, device block off.
2. **Device trust and trading:** Roblox suggests "None can't trade" for trade hangouts, but web-browser players
   report None. Recommended: context only at launch; decide after the Creator Hub Anti-cheat page shows our
   share of None.
3. **Innocent holders of an illegal pet:** default = remove the pet and give back what they paid in that trade
   when the suspect still holds it; otherwise the pet stays frozen until an admin decides. Alternative: let them
   keep it frozen forever, or compensate with Coins.
4. **Automatic bans:** none by default (restrict + wave candidate only). Owner may allow automatic temporary bans
   for a hard signal plus another category.
5. **Appeals:** BanAsync's guidelines ask for posted rules and an appeal route (a community link or form).
   Owner provides the route and the rules text.
6. **Staff accounts:** who gets Admin, Moderator and Helper; staff accounts should have 2-step verification
   (an account setting the owner enforces, not something the game can check).
7. **Launch gating:** LAUNCH-01 now waits for SAFE-01..SAFE-06 and SAFE-02's suite; SAFE-07..SAFE-10 and RBAC can
   follow the launch if the owner prefers.
8. **Risk: false positives** from lag and old clients. Mitigated by caps, lag rules, two categories and two
   sessions for restrict, humans for bans; measure the review-list rate in the first week before enabling
   automatic restrict on prod (`security_tuning`).
9. **Risk: a compromised staff account.** Mitigated by roles below Owner, hourly caps, no self-actions, audit,
   instant revocation from the admin place, and Owner-only Admin grants.
10. **Risk: rev 164 debt.** Every SAFE/RBAC feature builds on ANL/OPS/ADM features that still await Studio and
    published checks; a defect there carries over.

## 14. Plan (milestone M4, in order)

| ID | Title | Depends on |
|---|---|---|
| SAFE-01 | Remote contracts and fuzzing | CORE-03, TRD-01, SHP-01 |
| SAFE-02 | Security audit suite in CI and the merge gate | SAFE-01 |
| SAFE-03 | Suspicion signals and score | SAFE-01, ANL-01 |
| SAFE-04 | Economy anomaly monitors | SAFE-03, ANL-01 |
| SAFE-05 | Kill switches per mechanic and income source | OPS-05, ADM-04 |
| SAFE-06 | Asset and account freeze | SAFE-03, ADM-02, TRD-02 |
| SAFE-07 | Pet provenance and dupe registry | SAFE-06, ANL-02 |
| SAFE-08 | Currency movement ledger | SAFE-04 |
| SAFE-09 | Selective reversal (cases) | SAFE-07, SAFE-08, ADM-03 |
| SAFE-10 | Sanctions ladder, BanAsync and ban waves | SAFE-03, SAFE-06, ADM-05 |
| RBAC-01 | Staff roles and roster | ADM-04, ADM-06 |
| RBAC-02 | Admin Command Service and Admin Agent | RBAC-01, SAFE-05, SAFE-06, SAFE-10, OPS-05 |
| RBAC-03 | In-game staff commands | RBAC-02 |
