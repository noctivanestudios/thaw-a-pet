# SAFE-01 — independent Codex review of the tests (2026-12-10)

Reviewer: Codex gpt-6.2-sol (medium), read-only, on `b8d87df..feat/safe-01`. Codex re-ran SecurityContract.spec
offline (11/0/0) and Ovh03 + Wishlist (17/0, 2 engine skips). Studio/Open Cloud not run. Verbatim findings,
condensed by the coordinator (file:line kept).

Verdict: **not ready for acceptance.** AC1 adequate with gaps; AC2 inadequate; AC3 inadequate; AC4 open.

## High
1. Engine "every remote" test can pass without exercising authorization branches: skips when target is in a
   trade; trade ops probed with no session (`TradeSetOffer` returns `no trade` before parsing, so a foreign pet in
   an active offer survives); thaw with a nonexistent block; one argument varied against one action baseline;
   `SettingSet` probes an unknown key (volume check untested); malformed `PetAction` list members exercise `lock`
   only, not `release`/`evolve`; `DailyClaim` can reduce to extra-arg tests; `probed >= 27` lets a probe go missing.
   Add: ActiveTradeRejectsForeignOffer, SettingSetRejectsInvalidValuesForKnownKeys,
   PetActionsValidateListMembersByAction, ClaimableDailyRejectsExtraArgs — literal refusal + state before/after.
   (tests/SecurityFuzz.spec.luau:56, src/server/Systems/Trade.luau:391)
2. State oracle misses real server state: compares the original caller profile reference and at most one other
   profile once per remote. Misses profile swap, third player, deferred writes, reservations/trade sessions.
   Examples: `GetDaily` probe writes a server-side income snapshot used by the claim; admitted `TraceUpdate` can
   advance sequence / clear pending sync before refusing. Tests must state which fields may advance and which must
   stay fixed. Add RefusedTracePreservesMeltAndReservation, RejectedCallsPreserveAuthoritativeState (re-fetch all
   fixture profiles, trade offers/locks/invites, world state, attributes, caches; drain deferred work).
   (SecurityFuzz.spec.luau:298, Systems/Daily.luau:45, Systems/Ice.luau:1807)
3. The documented engine run cannot produce the evidence: the brief passes a nil QA target, which `runTests`
   refuses when a player is present; Open Cloud can't substitute (QaTarget uses the Studio-only gate; the cloud
   reporter prints skips as PASS because skipped results have ok=true). Add SecurityFuzzRequiresExecutedCases;
   require zero skips for all 3 cases in Studio with two loaded players and an explicit QA target.
   (docs/reviews/SAFE-01-tests-brief.md:35, Systems/QA.luau:396, tests/QaTarget.luau:42, tools/rbx-cloud.mjs:215)

## Medium
4. Registry test collapses duplicate names (a duplicated `Net.EVENTS` entry passes); source scan counts a
   registration on a startup path that never runs; orphan check ineffective (searches src/shared where Net.luau
   lists every remote); `Guard.missing()` checks the in-process map populated before transport binds, so a bind
   failure looks registered. Admin place `AdminRequest` deferred to SAFE-02. Add RemoteInventoryRejectsDuplicates,
   BootBindsEveryDeclaredRemote. (SecurityContract.spec.luau:304,569; Net/Guard.luau:278;
   admin/server/init.server.luau:237)
5. Schema test: a table spec can name an unrelated function and pass; no numeric limit ordering, enum contents,
   finite positive limits. Class test takes the allowed set from `Contracts.CLASSES` (a `cooldown` reclassified as
   `forge` passes). Refusal-literal scan accepts a reason if any colocated remote classifies it; skips variable and
   inline returns; trusts `Contracts.sources`. Add SchemasMatchNamedHandlerParsers,
   RefusalClassesMatchRemoteSemantics (literal remote/reason pairs incl. helpers). (SecurityContract.spec.luau:459,511,643)
6. Domain table independent for literal bounds/enums but mirrors production where it matters: both call
   `TraceLogic.samplesOk`, `OverheatLogic.wireOk`, same UTF-8/%c checks; generic table domains are top-level counts;
   the engine test computes expected admission from `Validate.args` on production `c.args`. Add
   TraceReportShapeMatchesProtocol, RemoteFuzzUsesLiteralExpectedOutcomes. (SecurityContract.spec.luau:94,198;
   SecurityFuzz.spec.luau:307)
7. Corpus: foreign Player/character silently become stand-ins when absent; deep/cyclic tables rejected by the wrong
   branch or admitted as small top-level tables; no zero-width/Unicode control chars, no nested malformed lists per
   action, no omitted-trailing-arg sweep. Add CorpusRequiresRealForeignFixtures,
   NestedAndOmittedArgumentsFollowProtocol with per-remote coverage counts. (tests/SecurityCorpus.luau:12;
   SecurityContract.spec.luau:769)
8. Floods: "handler saw at most what passed" not asserted offline; engine falls back to invalid args on missing
   probes and doesn't fail on a Guard-caught handler error; two-player test sends invalid args for B and discards
   B's results; remotes flooded in isolation; all tests force `flushDrops` (timer aggregation untested); bounds read
   from the same registry. Add FloodPreservesOtherPlayerAndRemoteService, RateDropsFlushOnTimer (fixed independent
   budgets, valid calls from B, window rollover). (SecurityContract.spec.luau:944; SecurityFuzz.spec.luau:444;
   Net/RateLimit.luau:16)
9. RemoteFunction busy/yield untested: offline discards the invoke result; engine calls GetProfile sequentially
   with a loaded profile (passes if Sync loses its `inFlight` check); yielded child left running past the mute
   scope. Add GetProfileBusyIsPerPlayerAndRecovers (hold A's load; second A call nil + one silent busy/stale; B
   answers; success/timeout/departure cleanup); assert return shape and isolation for all 3 functions.
   (SecurityContract.spec.luau:872; SecurityFuzz.spec.luau:249; Systems/Sync.luau:142)
10. PRODUCTION REGRESSION: Guard drops `TraceBegin`'s correlation echo on argument refusal (early `reject`
   without the echo); client focus waits for its timeout instead of closing. Add TraceBeginArgsRefusalEchoesFocus.
   (Net/Guard.luau:241; Systems/Ice.luau:2225; Logic/BeamLogic.luau:194)

## Low
11. Honest-call test can't detect an unlisted official call shape or in-place mutation (same table reference).
   Add ClientCallShapesMatchContractAndPreserveContents. Ovh03/Wishlist assert metadata, not live binding.
12. Server-to-client sink test: transport double discards the callback (unbound unreliable sinks still pass); hook
   player/remote/count unasserted; engine accepts first matching record. Add
   DirectionSinksBindReliableAndUnreliableTransport.
13. Handler-refusal success assertion vacuous (accepts any refusal except TitleEquip/qa). Add
   AcceptedHandlerEmitsNoRefusal; refusal cases require exactly one record with expected player/remote/reason/class/count.
14. Validate tests inspect only the reason (`true, "control"` would pass); `%c` misses U+0085 and U+200B (verified in
   Lune); list-valued UIDs only size-checked in Contracts. Add ValidateReturnsConsistentResultAndReason,
   IdentifierUnicodeAndListMemberPolicy. (Validate.luau:116; Contracts.luau:176; Logic/TradeLogic.luau:74)

## Resolution

Fix agent, 2026-12-10. Each finding was checked against the code before changing anything. Commits:
`5fe1b57` fix(security) (production), `be35620` test(security), `29601d8` chore(test) (cloud reporter), and
the docs commit with this section. Test names below are the case titles in `tests/SecurityContract.spec`
(offline, 19/19 pass) and `tests/SecurityFuzz.spec` (engine, not run here: no Studio in this session). The
mutation table (23 mutations, all caught offline) is in `docs/reviews/SAFE-01-tests-brief.md`.

| # | Verdict | Resolution and evidence |
|---|---|---|
| 1 | Confirmed, fixed | Engine probes now reach the authorization branches: one probe per handler branch (PetAction lock/release/evolve, SettingSet volume/toggle/unknown key, StyleEquip beam/decor) and every probe must be sent (`probesSent == probesWanted`, literal 42, no "probe not sent" notes; 41 after spec rev 168: the DailyClaim and GetDaily probes went with the daily reward and ShopAction's `vipDaily` branch got its own probe); trades are cleared instead of skipping. New cases: "an active trade refuses a foreign offer; its remotes' corpus moves nothing" (ActiveTradeRejectsForeignOffer, 2 players: B's uid in A's offer = `not owned`/forge, offer, locks and profiles unchanged, then the trade remotes' corpus inside the live session), "SettingSet refuses invalid values for known keys" (36 literal cases), "PetAction validates list members per action" (32 literal cases), "a claimable daily refuses extra arguments" (after spec rev 168: "a claimable VIP daily refuses extra arguments", ClaimableVipDailyRejectsExtraArgs, on ShopAction `vipDaily` with a Studio QA VIP pass), "refused trace reports keep the melt and the reservation" (a live QA block). |
| 2 | Confirmed, fixed | `snapshot()`/`compare()` in SecurityFuzz: every loaded player (re-fetched; the same profile table; deep-equal), trade session, invites, trade locks, pending settlement, the daily income snapshot (`Daily.snapshotOf`; after spec rev 168 removed the daily reward, the VIP daily's promised amount `VipDaily.promiseOf`, which a claim pays at least), Ice's `owesSync` and `traceRejects`, every reservation a player holds; compared before any yield and again after draining deferred work. Literal allowances: `MAY_CHANGE` (TraceUpdate's refusal hook) and `CLOCK_FIELDS` (Exhibit's 1 s step, only across a yield). GetDaily: each call starts with no snapshot (`Daily.clearSnapshot`) and only an answered call may write one (spec rev 168: GetDaily is gone; an answered GetProfile of a VIP owner promises exactly `VipDaily.amount`, any other GetProfile call leaves the promise as it was, and `MAY_CHANGE` allows GetProfile's promise only). The trace case states what a taken report may advance (seq, bank, reportAt, lastProgress; owesSync clears) and what stays (melt, reservation, face, entry). Not compared: part attributes (they change only with melt, which is compared) and diagnostic lists (Trade.rejections, follow refusals). |
| 3 | Confirmed, fixed | With players in the server, a missing explicit QA target or a missing second player now fails the case (setup asserts) instead of skipping; only a server with no player skips; the last case "SecurityFuzz requires executed cases" fails unless all 12 ran (13 since the SAFE-05 merge added KillSwitchRefusalsArePausedClass). The brief's instruction now passes the QA userId (`runTests(<QA userId>, "SecurityFuzz")`) and says acceptance is Clients and Servers with 2 players and zero skips. `tools/rbx-cloud.mjs` prints `SKIP` lines and reports "N skipped: not verified" (commit `29601d8`). |
| 4 | Confirmed (main part), fixed; admin part rejected for this feature | "Shared/Net lists each remote once" counts names across the three lists (the detector is checked on planted repeats; mutation M12 caught). Registrations must sit inside their system's `start()` and that `start` must be called by `init.server.luau` (M22). The orphan check parses `src/client` call sites (M21). Guard records a remote only after its transport bound it and binds each sink under its own pcall; "a remote whose transport cannot bind stays missing" (M16, M20); engine "BootBindsEveryDeclaredRemote" checks `Guard.missing()` and the instance classes. Rejected: `admin/server/init.server.luau:237` `AdminRequest` belongs to the admin place, not the game's Net registry; SAFE-02's security audit covers `admin/`. |
| 5 | Confirmed, fixed | "argument specs are well formed" checks finite ordered limits, positive maxLength, non-empty enums and that a `check` spec's `fn` is the function its validator names; no contract uses the `table` kind any more (TradeSetOffer and SetWishlist are `check` specs with member validation). "named validators answer their literal cases and agree with the handlers' parsers" (SchemasMatchNamedHandlerParsers). "refusal classes match each remote's semantics" uses literal STALE/FORGE/ARGS/ERRORS lists in both directions (M11 'cooldown' to forge caught). The source scan judges each literal for every remote whose sources contain it, resolves `Module.CONST` and `Module.TABLE[...]` returns, and requires the registering file among the sources; PetRename's sources gained PetNameLogic. Partly rejected: returns of variables computed at run time cannot be resolved by a text scan; they are covered by `Guard.unclassified()` checked on every engine fuzz call and by the offline handler-refusal case. |
| 6 | Confirmed, fixed | `tests/SecurityDomains` reads nothing from Net: `samplesOk` is written from the protocol literals and `SAMPLE_CASES` carry a literal answer column the oracle is checked against; the meter share, the identifier policy (`BANNED`) and list members are literal domains. The engine computes expected admission from `SecurityDomains.call`, not `Validate.args`. Cases: "a trace report's samples and meter share follow the protocol" (TraceReportShapeMatchesProtocol) and the corpus cases offline and in the engine (RemoteFuzzUsesLiteralExpectedOutcomes: exact `arg<i>:<reason>` log line per refusal). |
| 7 | Confirmed, fixed | Stand-ins are labelled "stand-in ..." and flagged; engine "the corpus carries the other player's real Player and character" (CorpusRequiresRealForeignFixtures, 2 players). The corpus and `boundaries` add C1, zero-width, bidi, BOM, separator and tag code points, nested malformed lists (number, string, table, NaN, fraction, 65-byte, empty, control, U+200B, invalid UTF-8 members; holes; string keys), every omitted trailing argument and extras; the refusing branch is pinned by the exact sub-reason; per-remote coverage counts (NestedAndOmittedArgumentsFollowProtocol). |
| 8 | Confirmed, fixed | Offline flood: the handler ran exactly `passed` times, another player's `burst` honest calls all pass and reach the handler, the flooding player's other remote is served mid-flood (FloodPreservesOtherPlayerAndRemoteService); "a drop window reports its first drop at once, the rest when its timer ends" records `task.delay` and checks the window rollover with carry, literal counts 1, 6, 2 (RateDropsFlushOnTimer; M17). Budgets are the literal `BUDGETS` (M13 caught). Engine: no fallback to invalid arguments (a missing probe fails), class-error refusals fail, B sends its own valid probe and must pass and reach the handler, plus a real-clock timer case. |
| 9 | Confirmed, fixed (production + test) | Single flight per player and function moved into Guard for all three functions (two since spec rev 168 removed GetDaily; the offline busy and raise cases use GetProfile and GetBestiary); Sync's `inFlight` removed; `Guard.playerLeft` on PlayerRemoving. "a RemoteFunction in flight makes only that player's next call busy; every end clears it" holds a handler in a coroutine: A's second call nil + one silent busy/stale, B answered, A's other function not blocked, success / deadline nil / raise / departure all clear it (GetProfileBusyIsPerPlayerAndRecovers; M10, M23). Engine: "the RemoteFunctions answer each player their own data" (shape and isolation, 2 players); every engine call fails if it yields. An overlapping call cannot be produced in the engine with a loaded profile (documented gap). |
| 10 | Confirmed, fixed (production regression) | Verified: before SAFE-01 onBegin's own `args` refusals carried the echo; Guard's early argument refusal had none, so `BeamLogic.refusalFor` never ended the focus. TraceBegin's contract now carries `echo` and `notifyQuiet`; Guard passes the echo on argument refusals (`5fe1b57`). "a TraceBegin refused for its arguments echoes the block and the focus entry" (TraceBeginArgsRefusalEchoesFocus; M9 caught); engine trace case step 3. |
| 11 | Confirmed (call shapes), fixed; Ovh03/Wishlist part rejected | "every client call site names a contract and has an honest shape" parses every official call and requires an honest example of its arity (ClientCallShapesMatchContractAndPreserveContents); "the client's own call shapes arrive unchanged" compares deep copies and checks the sent tables were not mutated. Rejected: Ovh03/Wishlist are feature specs asserting their feature's numbers; the live binding of those numbers is proven where it belongs: SecurityContract's flood drives the bound pipelines with literal budgets (SetWishlist 1/3, BuyUpgrade 4/6; M13 caught) and the corpus covers BuyUpgrade's 16/17-byte boundary. |
| 12 | Confirmed, fixed | The transport double keeps each binding and pipeline; "sinks bind reliable or unreliable and refuse a client's call as direction (forge)" checks the binding per remote (`unreliable` for BeamSync and BlockProgress, `invoke` for functions), drives the bound pipeline, and requires exactly one record with player, remote, reason, class and count 1, no notice (DirectionSinksBindReliableAndUnreliableTransport; M18). Engine: instance classes at boot and exactly one `direction` record per call. |
| 13 | Confirmed, fixed | "handler refusals carry their class; an accepted call emits no refusal": accepted calls on several remotes and an invoke produce zero records and zero notices (AcceptedHandlerEmitsNoRefusal); every refusal case requires exactly one record with the expected player, remote, reason, class and count. |
| 14 | Confirmed, fixed (production + test) | Verified in Lune that `%c` missed U+0085 and U+200B. Identifier policy: `Validate.invisible` (C0/C1, soft hyphen, U+061C, Hangul fillers, U+180E, U+200B..U+200F, U+2028..U+202E, U+2060..U+206F, U+FEFF, U+FFA0, U+FFF9..U+FFFB, tags) refused as `control` outside free text; list members validated; pet names stay free text at the contract and `PetNameLogic.sanitize` refuses the same set as "name invalid". Documented in `docs/notes/ANTICHEAT-RBAC-166.md` section 3. Cases: "Validate returns a consistent (ok, reason) pair for every kind" (ValidateReturnsConsistentResultAndReason) and "identifier policy ..." (IdentifierUnicodeAndListMemberPolicy); M8, M14, M15 caught. |

Merge with integration-10 (2026-12-10, after this review): spec rev 168 removed the daily reward, so
`DailyClaim`, `GetDaily`, the "daily claimed" class and `Daily.snapshotOf` are gone (35 remotes, 26
registrations, 44 honest shapes, 41 engine probes). The findings above that named them now hold for their
replacements: ShopAction's `vipDaily` branch has its own probe, the state oracle tracks the VIP daily's promise
(`VipDaily.promiseOf`), and "a claimable VIP daily refuses extra arguments" replaces the daily case. SAFE-05
(kill switches) merged too: its refusal `starting` is class paused like `paused`; the offline spec checks
both per gated remote, and the engine spec has a kill-switch case. Mutation table re-run after the merge: see
the tests brief.

Open: the engine spec has not run (next Studio batch: Clients and Servers with 2 players, zero skips required;
instructions in the tests brief). AC4 stays open until that run and a re-review.
