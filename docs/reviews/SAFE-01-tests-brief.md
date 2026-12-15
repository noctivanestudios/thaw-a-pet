# SAFE-01 tests brief (for the independent review, AC4)

Feature: SAFE-01 "Remote contracts and fuzzing" (spec rev 166, R49, §4 Security Prevention), branch `feat/safe-01`.
Code under test: `src/server/Net/Contracts.luau` (registry, classes, list validators), `src/server/Net/Guard.luau`
(pipeline, binding, single flight), `src/server/Net/Validate.luau` (specs, identifier policy), the 26
registrations in `src/server/Systems/*` (28 at first; spec rev 168 removed the daily reward and with it
`DailyClaim` and `GetDaily`, merged from integration-10 on 2026-12-10). The implementer wrote these tests; per the owner rule they are not to
be trusted on the implementer's word. Revised for the Codex test review of 2026-12-10
(`docs/reviews/SAFE-01-codex-test-review.md`, Resolution section): expected outcomes are literal or come from
the independent oracle below, never from `Net/Contracts` or `Net/Validate`.

## Helpers

- `tests/SecurityDomains.luau` (the oracle; reads nothing from Net): `SERVER_TO_CLIENT` (reliable or
  unreliable), `BUDGETS` (literal rate/burst per remote, copied from the pre-SAFE-01 registrations at b8d87df),
  `DOMAINS` (one domain per argument, from the protocol and the client calls), `verdict`/`call` (admission and
  Validate's documented sub-reason, `arg<i>:<reason>`), `boundaries` (limits, max+1, the identifier policy's
  edge code points, nested malformed lists, holes, string keys), `SAMPLE_CASES` (literal trace samples with
  their answer), `BANNED` (the identifier policy), `HONEST` (the client's call shapes), `copy`/`diff`.
- `tests/SecurityCorpus.luau`: hostile values (nil, wrong types, NaN, ±inf, −0, 2^53, 1e308, fractions,
  negatives, "", 100,000 bytes, C0/C1/zero-width/bidi/BOM/tag code points, invalid UTF-8, 1,000-entry,
  mixed-key, deep and cyclic tables, Instances, destroyed Instances, another Player and character). Stand-ins
  for the foreign Player/character are labelled "stand-in ..." and flagged `standIn`.

## tests/SecurityContract.spec (offline: `lune run tools/sim/run_specs.luau --dom SecurityContract.spec`)

20 cases, all run offline (the Guard harness skips in a running server; the source reads need `@lune/fs`).
The harness is the real `Net/Guard` with a recording transport (it keeps each bound pipeline and its binding)
and a stub handler per contract; every call goes through the pipeline the transport was given.

| Test | What it proves | Oracle |
|---|---|---|
| AC1 Shared/Net lists each remote once ... | no name twice across `Net.EVENTS/UNRELIABLE/FUNCTIONS` (the detector itself is checked on planted repeats); every name has a contract of its direction and vice versa; reliable/unreliable as listed; rate and burst equal the literal budget; FtueStep gone | `SERVER_TO_CLIENT`, `BUDGETS` |
| AC1 argument specs are well formed | known kinds; finite, ordered min/max; positive whole maxLength; non-empty enum options; a `check` spec's `fn` is the function its `validator` names; argument count = the domain count | literals, `DOMAINS` |
| AC1 named validators ... agree with the handlers' parsers | 60 literal cases for `Contracts.uidOrUids/uidList/numberList/settingValue`, `OverheatLogic.wireOk`, `TraceLogic.samplesOk`; every named validator has a table; `parseOffer/parseWishlist/parseUids/parseEvolve` take the honest shapes and refuse with literal reasons; the handlers call them | literal tables |
| AC1 refusal classes match each remote's semantics | `Contracts.REASONS` equals the spec's literal STALE/FORGE/ARGS/ERRORS lists (both directions); Guard's own reasons; per-remote overrides are exactly the literal ones (ShopAction owned = stale) | literal lists (a reason reclassified in Contracts fails here) |
| AC1 source read: every refusal ... has that remote's literal class | every `return false|nil, "<literal>"` and every `Module.CONST` / `Module.TABLE[...]` returned in each remote's sources classifies to the literal class for that remote (not "any colocated remote") | literal lists; anchors >= 25 files, >= 100 literals, >= 300 remote/reason pairs, ten known reasons seen |
| AC1 source read: only Net/Guard connects remotes; one literal registration each, on a start path | no `OnServerEvent/OnServerInvoke` outside Guard; exactly one literal registration per client-to-server remote, of its kind, inside its system's `start()`, which `init.server.luau` calls; the registering file is one of the remote's sources | source text; 26 |
| AC1 source read: every client call site ... honest shape | parses every `Net.event/func/unreliable("X"):FireServer/InvokeServer(...)` in `src/client` (and the one dynamic `HuddlesLayout.actionRemote`): each names a contract of that kind; every client-to-server remote has a call site (orphans fail); each call's arity has an `HONEST` example; no client call to a sink | source text |
| AC1 Guard: a remote whose transport cannot bind stays missing | a fresh Guard whose transport fails for GetBestiary and BeamSync: `Guard.start` still binds the other sinks; `missing()` = BeamSync, GetBestiary; a later bind succeeds | literals |
| AC2 Guard: the client's own call shapes arrive unchanged | 44 honest calls arrive with the same count and deep-equal contents; the sent tables are not mutated; no refusal, no notice; functions answer | `HONEST`, deep copies |
| AC2 Guard: corpus, boundaries, nested lists, omitted and extra arguments | per argument: corpus + boundaries; every omitted trailing argument; three extra arguments. Outside the domain: the handler never runs, exactly one refusal (player, remote, `args`, class args, count 1), the exact log line `ActionRejected X args arg<i>:<reason> (Name)`, a notice only for TraceBegin, functions answer nil; inside: the handler runs, no refusal. `Guard.stats` handled equals the handler runs. Per-remote coverage (>= 3 refused, >= 1 admitted) | `SecurityDomains.call`; 2,373 refused, 227 admitted, 50 omitted at SAFE-01 |
| AC2 Guard: a trace report's samples and meter share | `SAMPLE_CASES` (shape, count, |u|,|v| <= 2.6, dt) and meter-share cases reach or are refused `arg5:check` / `arg8:check` | literal cases (the oracle is checked against the literal column too) |
| AC2 Guard: a TraceBegin refused for its arguments echoes the focus | face 5, face 2.5, power 9, an extra argument: payload `{remote, reason = args, quiet, blockId, entry}`; `BeamLogic.refusalFor` ends that focus only; an untrusted entry or a 49-byte id is left out; a handler refusal and a window's first rate drop echo too | literal payloads |
| AC2 Guard: sinks bind reliable or unreliable and refuse a client's call | each remote's binding (`invoke`, `event`, `unreliable`) as declared; the bound pipeline refuses exactly one `direction`/forge for that player, count 1, no notice; stats passed +1, handled 0 | `SERVER_TO_CLIENT` |
| AC2 Guard: handler refusals carry their class; an accepted call emits no refusal | exactly one record per refusal (player, remote, reason, class, count) and its notice count; no reason = refused/error; a raise = error; an unknown reason = error and listed; invoke refusals silent and nil; SAFE-05's `starting` (TradeInvite) and `paused` (PetRename) are class paused and told once; accepted calls: zero refusals, zero notices; double registration and an unknown remote are errors | literals |
| AC2 Guard: a RemoteFunction in flight ... busy | for both functions (GetProfile, GetBestiary) with a held coroutine: A's second call answers nil with one silent busy/stale and no handler run; B is answered; A's other function is not blocked; the held call answers; A is served again; the deadline (nil), a raise and the player leaving (`PlayerRemoving`) each clear the hold, and a late end re-creates nothing | literals |
| AC3 Guard: 500 calls in one second | per remote (all 35) with the literal budget: burst <= passed <= burst + rate; the handler ran exactly `passed` times; drops = 500 − passed in 1–2 reports of class rate; the flooding player's other remote is served mid-flood; another player's `burst` honest calls in that second all pass and reach the handler | `BUDGETS` |
| AC3 Guard: a drop window reports ... when its timer ends | `task.delay` recorded, fixed clock, TitleEquip (2/s, burst 4): 10 calls → 4 pass, report 1, one 1 s timer; 1 s later, 5 calls → 2 pass, a new window reports 6 (1 + 5 carried); the old timer reports 2; the new one nothing | literal counts |
| Validate returns a consistent (ok, reason) pair | 34 literal (value, spec, ok, reason) cases incl. U+0085/U+200B/U+FEFF; `Validate.args` sub-reasons and `extra` | literals |
| SAFE-05 kill-switch refusals: each gated remote asks its switch in its sources; every answer is paused | literal `KILL_GATES` (5 trade remotes on `trade`, fail-closed; PetAction on `release` and `evolve`; PetRename on `rename`; ShopAction on `shop` and `vipDaily`): `KillLogic.refusal` for read/unread × on/off gives `starting` (fail-closed, unread), `paused` (on) or nil, each classes paused for that remote; the remote's declared sources contain `KillSwitch.refusal("<id>")` | `KILL_GATES`, `GUARD` (`starting` = paused) |
| identifier policy | each `BANNED` range refused `control` at both ends, its neighbours accepted; list members follow it; pet names pass the contract and `PetNameLogic.sanitize` refuses them "name invalid" (accepts `Fluffy 🐾`) | `BANNED` |

## tests/SecurityFuzz.spec (engine: Studio Play; not run in this session)

Real handlers, the live QA player, `PlayerData.markQA`, every call inside `Guard.muted(fn, sinks)` (the sinks
keep the log lines and client payloads for the checks). A server with no player skips; a server with players
fails a case whose preconditions are missing (no explicit QA target, a second loaded QA player for the
two-player cases), and the last case fails unless every case ran.

| Test | What it proves |
|---|---|
| BootBindsEveryDeclaredRemote | `Guard.missing()` empty; every declared remote exists in `ReplicatedStorage.Remotes` with its class (RemoteEvent / UnreliableRemoteEvent / RemoteFunction) and kind; no undeclared remote; 35 |
| every remote's corpus through its real handler (RemoteFuzz + RejectedCallsPreserveAuthoritativeState) | 32 probes (every PetAction action, a volume, a toggle and an unknown SettingSet key, both StyleEquip slots, both ShopAction branches: `buy` and `vipDaily` on an unclaimable VIP daily) + 9 sinks, all must be sent; corpus, boundaries, omitted and extra arguments around each; expected admission and sub-reason from the oracle (exact log line, one record); in-domain calls reach the handler, no error/unclassified refusal, no yield. After each remote, before any yield and after draining deferred work: every loaded player's profile (re-fetched, same table, deep-equal), trade session, invites, trade locks, pending settlement, the VIP daily's promised amount (`VipDaily.promiseOf`: a claim pays at least it), Ice's owed re-sync and refusal counts, and every held reservation unchanged, except `MAY_CHANGE` (TraceUpdate's refusal hook, GetProfile's VIP promise) and `CLOCK_FIELDS` (Exhibit's 1 s step, only across the yield). An answered GetProfile of a VIP owner promises exactly `VipDaily.amount`; any other GetProfile call leaves the promise as it was (amount and stamp). Spec rev 168: this replaced the removed daily card's income snapshot (GetDaily) |
| SettingSetRejectsInvalidValuesForKnownKeys | 36 literal cases over every volume and toggle key: which layer refuses (Guard's sub-reason line, or the handler), one record; settings and state unchanged |
| PetActionsValidateListMembersByAction | 32 literal cases: release and evolve with malformed members (number, U+200B, U+0085, empty, hole, string key, empty list, 129), duplicates, a foreign uid next to an owned one, a uid where a list is due, a lock value; lock with a list, a bidi override, a foreign uid; the owned pet stays |
| ClaimableVipDailyRejectsExtraArgs | a VIP owner (Studio QA pass) with a claimable VIP daily (`vip.lastDaily` 1, `confirmOwned` true, a promise synced): ShopAction `vipDaily` with a third argument refused by Guard `arg3:extra`, a number or table key `arg2:type`, a string key by the handler (`args`, handler layer); GetProfile with arguments answers nil and leaves the promise; state unchanged before and after the drain; not claimed, no Coins paid. Spec rev 168: replaces ClaimableDailyRejectsExtraArgs (DailyClaim / GetDaily removed) |
| RefusedTracePreservesMeltAndReservation | a QA block reserved through `Ice.handlers.begin`: 352 out-of-domain TraceUpdates and 2 handler `args` refusals move nothing (melt, reservation, seq, bank, reportAt, lastProgress), set `owesSync` and count `traceRejects.args` +354; a TraceBegin with face 5 echoes block and entry; a taken report with no samples advances seq, clears `owesSync` and keeps melt and reservation |
| RemoteFunctions answer each player their own data (2 players) | GetProfile's pets are that player's table; GetBestiary deep-equals `Album.view` of that player; a refused call of either function answers nil, the next is answered (GetDaily removed with spec rev 168) |
| CorpusRequiresRealForeignFixtures (2 players) | no stand-in; "another Player" is B, "another character" is B's character |
| ActiveTradeRejectsForeignOffer (2 players) | a real session A↔B: B's pet, B's pet + A's, duplicates, 7 pets, a U+200B member, a number member, a bare uid; Ready/Confirm on a stale offer; Confirm before Ready: literal reasons and classes, no lock, nothing changed; then the corpus of TradeSetOffer/Ready/Confirm/Cancel inside the session (real actions not sent); the session stays open |
| 500 calls of every remote (solo) | literal budgets; the handler sees exactly the passed calls; 1–2 aggregated reports; A's other remote served mid-flood; no state change |
| another player's valid calls in the flooded second (2 players) | B's own probe `burst` times: all pass and reach the handler, no drop |
| a drop window's timer reports the drops left (real clock) | 500 TitleEquip calls: one immediate report of 1; 1.5 s later a second of 499 − passed |
| KillSwitchRefusalsArePausedClass (SAFE-05, solo) | the live kill loop held, every read failing, `KillSwitch.reset()`: the 5 trade remotes' probes refused `starting`, PetRename (fail-open) refused by its own check (`not owned`); then a record with trade, release, evolve, rename, shop and vipDaily on: the trade probes, PetAction release/evolve, PetRename, ShopAction `buy coinsS` and `vipDaily` refused `paused`. Each: the handler ran once, one record of class paused, the line `ActionRejected X <reason> (Name)`, one client notice; state unchanged before and after the drain; the live ports restored and the loop resumed | literals |
| SecurityFuzz requires executed cases | every case above ran in this run |

### How to run it (next Studio batch)

1. Studio, Test > Clients and Servers, 2 players (acceptance). Wait until both characters have spawned.
2. In the server's command bar (or `execute_luau` on the server):
   `print(game:GetService("HttpService"):JSONEncode(game.ServerStorage.QA:Invoke("runTests", game.Players:GetPlayers()[1].UserId, "SecurityFuzz")))`
   (the target must be on the QA allowlist; Studio test players are). Expect `failed = 0, skipped = 0`, 14 passed.
3. Solo Play gives evidence for the one-player cases only: the same call with the solo player's UserId; the four
   two-player cases and the final gate fail by design (`needs Clients and Servers with 2 players`).
4. Open Cloud (`node tools/rbx-cloud.mjs test`) cannot run it: no player, every case skips, and the reporter now
   prints `SKIP` lines and "N skipped: not verified" instead of counting skips as passed.

## Mutation check (implementer, local, reverted)

Each mutation was applied to a copy of the tree (`Sandbox/thaw-a-pet/safe-01/mutroot`, script
`Sandbox/thaw-a-pet/safe-01/mutate.py`, results `mutation-results.txt`), `SecurityContract.spec` was run, and
the file was restored byte for byte. Re-run on 2026-12-10 after the merges with integration-10 (spec rev 168
removed the daily reward; SAFE-05 kill switches) on a fresh copy of the merged tree: unmutated 20 passed,
0 failed; all 28 mutations are caught (no mutation targeted the daily remotes, so none needed adapting; M24-M28
are new). Results `Sandbox/thaw-a-pet/safe-01/merge2/mutation-results.txt`.

| Mutation | Caught by |
|---|---|
| M1 TraceBegin face max 4 → 400 | corpus/boundaries; TraceBegin echo |
| M2 PowerSet contract removed | inventory; registration scan; client call sites; honest shapes; corpus; flood |
| M3 raw `OnServerEvent` in Settings | registration scan |
| M4 Guard skips Validate | corpus; trace report shape; TraceBegin echo |
| M5 a sink stops refusing | sinks bind and refuse |
| M6 "invite gone" unclassified | refusal classes; source read of refusals |
| M7 Guard doubles the burst | flood; drop-window timer; TraceBegin echo (first rate drop) |
| M8 control code points allowed in uids | named validators; corpus; identifier policy |
| M9 TraceBegin argument refusal loses its echo (finding 10) | TraceBegin echo |
| M10 RemoteFunction busy check removed (Sync's inFlight) | RemoteFunction busy |
| M11 "cooldown" reclassified forge | refusal classes; source read of refusals |
| M12 Net.EVENTS lists TitleEquip twice | inventory |
| M13 SetWishlist burst 3 → 6 | inventory; flood |
| M14 Validate.invisible drops U+200B..U+200F | named validators; corpus; Validate pairs; identifier policy |
| M15 uid lists stop checking members | named validators; corpus; identifier policy |
| M16 Guard records a remote before its transport binds | bind failure |
| M17 the drop window's timer drops its report | drop-window timer |
| M18 unreliable sinks bound as reliable | sink binding; bind failure |
| M19 Guard counts refused calls as handled | corpus (`Guard.stats` = handler runs) |
| M20 one failing sink stops `Guard.start` | bind failure |
| M21 PowerSet loses its client call site | client call sites (orphan) |
| M22 `Settings.start` not called at boot | registration scan (start path) |
| M23 busy entry kept after the call ends | RemoteFunction busy; handler refusals; flood |
| M24 kill-switch `starting` unclassified | refusal classes; handler refusals; SAFE-05 kill-switch refusals |
| M25 `paused` reclassified stale | refusal classes; handler refusals; SAFE-05 kill-switch refusals |
| M26 PetRename's kill gate removed | SAFE-05 kill-switch refusals (gate in the sources) |
| M27 ShopAction loses VipDaily from its sources | source read of refusals; SAFE-05 kill-switch refusals |
| M28 GetBestiary contract removed (a function remote) | inventory; registration scan; client call sites; bind; honest shapes; corpus; handler refusals; RemoteFunction busy; flood |

The engine spec was not mutation-checked (no Studio in this session).

## Known gaps

- The engine spec has not run. Its probes and literal reasons are reasoned from the handlers' code; a probe
  that changes state, yields or is refused differently fails the spec in Studio, which is the intent.
- `ACTIONS` skips in-domain calls that are real player actions (PowerSet to another mode, unequipping a title
  or look, another build, a wishlist the parser takes, a SettingSet value the key takes, an invite to another
  player in the server; inside a trade: an empty offer, Ready on the shown offer, Cancel). Each system's own
  spec covers those paths.
- `CLOCK_FIELDS` (`stats.playSeconds`, `collector.stored`, `collector.lastAt`) are the only profile fields left
  out across a yield; another background writer would show up as a failure to triage, not a pass.
- RemoteFunction single flight is proven offline (a held coroutine); in the engine a loaded profile answers
  without yielding, so no overlap can be produced there.
- Calls are dispatched in-process (`Guard.dispatch`/`Guard.invoke`), not over the network: values the network
  cannot carry (a destroyed Instance arrives as nil, a cyclic table fails to serialise) are stricter than reality.
- SAFE-05 (merged): the trade cases need this server to have read its kill state (`KillSwitch.known()`); if no
  read succeeds in Studio, trade refuses `starting` (class paused, not a failure of the corpus) and
  ActiveTradeRejectsForeignOffer cannot open its session. KillSwitchRefusalsArePausedClass restores the live
  ports and resets the state; the live loop reads it again at its next step, so it runs last before the gate.
- The static scans cover `src/` only; the admin place's `AdminRequest` (`admin/`) is SAFE-02's
  `tools/security-audit.mjs`.
