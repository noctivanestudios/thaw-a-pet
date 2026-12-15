# Codex test review: SAFE-03 and SAFE-05 (2026-12-10)

Reviewer: Codex gpt-6.2-sol, medium effort, read-only, on integration-10 cbd722e. Codex ran the three
offline specs (43 passed, 0 failed); it did not run the engine specs or a published two-server test.
Verdicts: **SAFE-03 inadequate**, **SAFE-05 inadequate**. Condensed by the coordinator; every finding kept.

## SAFE-03 (suspicion signals and score)

High
- S3-H1 AC3 default replay (`tests/SuspicionEngine.spec.luau:401-428`): the test sees 22/watch with
  default caps, then lowers review to 20; it passes while the AC (review tier from 5 min of unowned offers
  plus 2x movement) is unmet. Fix: expect 22/watch for that stream; add a default-tuning stream that
  reaches 50 and proves the review-list write; keep the override as a live-tuning check. (Spec conflict
  documented in `docs/notes/ANTICHEAT-RBAC-166.md:204-205`.)
- S3-H2 AC2 honest play (`tests/Suspicion.spec.luau:188-225,771-915`; `tests/SuspicionEngine.spec.luau:196-208,226-306,353-359`):
  the offline replay feeds preclassified observations, never the real producers; the engine walk uses
  server pivots and fake time, so constant ping 0 / trust "None" would pass. A broken Ice hook always
  reporting zero excess (`Ice.luau:1926`) or a Catch hook counting normal airborne frames
  (`Catch.luau:903-916`) could pass. Fix: two-client Studio with real thaw reports, catches, movement,
  placement, respawn, measured latency and a hitch; assert peak score, per-signal deltas, recovery after
  grace; pair each honest case with a positive through the same producers.
- S3-H3 Persistence races (`tests/Suspicion.spec.luau:727-745,1046-1100`; `SuspicionLogic.luau:560-576`;
  `Suspicion.luau:326-336,378-400,442-459,481-483`): two joins from the same stored revision can get the
  same session number (two sessions collapse into one for restrict); a leave before the read returns can
  drop queued signals. Fix: shared fake port with controlled completion order; assert distinct sessions,
  caps across both writes, no lost or duplicate events, queued evidence survives a disconnect during load;
  assert the review-list entry when a failed-read rebase first discovers a review-tier score.

Medium
- S3-M1 Detectors follow as-built choices, not §4.1 (`ANTICHEAT-RBAC-166.md:163-165,192-203`;
  `Suspicion.spec.luau:595-629,655-669`): reconcile the contract (spec revision), then test real producer
  inputs: stale vs corrected reports, long stall then burst, normal ledge fall, the 3 s reach boundary.
- S3-M2 AC3 engine negatives weak (`SuspicionEngine.spec.luau:362-380,438-476`; `Suspicion.spec.luau:920-940,989-1006`;
  `Suspicion.luau:701-761`): no hard case is driven; "both players connected" can't show no restriction was
  attempted; a hard-only write regression could pass. Fix: drive a hard case and inspect effect sinks;
  disconnect/reconnect via the engine lifecycle; an already-reviewing account still writes on a hard signal
  (60 s limit); `security_tuning` through the runtime refresh with valid, invalid and failed refreshes.
- S3-M3 Forgery coverage narrow (`SuspicionEngine.spec.luau:151-162,311-348`; `Suspicion.spec.luau:584-594`;
  `Guard.luau:84-86,417`): `Guard.dispatch` resets rate buckets per call; a handler accepting another
  player's real UID could pass. Fix: real client-transport cases (foreign owned UID, stale revisions,
  malformed offers, repeated requests with rate state intact); check refusal class, attribution, unchanged
  assets; three real aggregated windows on one remote and interleaved windows on different remotes.

Low
- S3-L1 Source-scan and shape assertions (`Suspicion.spec.luau:34-54,240-265,1104-1156`): a forwarding
  closure breaks the hook scan; a commented-out registration can satisfy it; the ban-string scan misses
  indirect effects. Replace with producer-to-observer behaviour. (Score literals are independent spec
  values: good. 26 offline mutants caught; no engine results.)

## SAFE-05 (kill switches)

High
- S5-H1 AC1 registry obsolete (`features.json:10337-10343`; `GAME_SPEC.md:1110`; `KillSwitch.spec.luau:177-195`;
  `Config/KillSwitches.luau:22-39`; `KillSwitchGates.spec.luau:208-213`): rev 173 needs 18 ids (adds silent,
  fail-open `flight` and `stun`); the exact-set test requires 16 and the scan forbids `KillSwitch` in Catch.
  Fix: update the set; in Studio per act: no new takeoff/stun tell, airborne flight lands normally, active
  stun ends at once, chase continues, no refusal or toast.
- S5-H2 AC2 trade decision boundary (`KillSwitchEngine.spec.luau:223-255`; `KillSwitchGates.spec.luau:163-185`;
  `Trade.luau:755-819,852-867`): offer/ready/confirm are sent after the session closed; accept omitted; no
  ledger decision reached; the scan accepts a guard that calls `close` then falls through. Fix: pause points
  before locking and after the durable decision; assert no movement/locks before, exactly-once settlement
  and cleanup after; initial offers succeed; pending invite accept/decline/cancel separately.
- S5-H3 AC2 mechanic and payment oracles (`KillSwitchEngine.spec.luau:181-219,277-308`; `Purchases.luau:297-308,427-443,508`):
  reject callbacks counted, off-path only "lacks paused"; rename/VIP could mutate then reject. Income covers
  only Catch with a cumulative `>= 11`. The receipt helper bypasses `Purchases.processReceipt` with `shop`
  off. Fix: valid fixtures per mechanic, exact before/after state, one toast; exact withheld deltas for all
  seven reward paths; with `shop` on, prompts stop and the registered receipt path still grants, incl.
  replay of the same receipt id.
- S5-H4 AC3/AC4 engine coverage (`KillSwitchEngine.spec.luau:76-95,120-127,259-274`; `KillSwitch.spec.luau:442-571`):
  the engine case injects a good record with `ingest` and never steps the failing ports. Fix: scheduler-driven
  failed reads, recovery and renewed failure in Studio while clients catch and trade; startup text, catch
  and income continue. AC4: two published dev servers, timing with and without pings, all-to-one-JobId
  replacement, expiry, Creator Hub refresh, admin audit records.

Medium
- S5-M1 Stale/malformed state (`KillSwitch.spec.luau:414-421,499-517,598-621`; `KillStore.luau:76-97,103-120`;
  `KillSwitch.luau:122-149,158-219`): monotonicity only via `memoryMirror`, never `mirrorTo`; **a corrupt
  non-nil mirror or malformed config JSON is ingested as "known", which opens trade or replaces a config
  pause with an empty set** (code defect). Fix: a malformed-state policy distinct from valid empty state;
  reversed mirror completion, stale reads on a fresh server, a ping mid-read.
- S5-M2 Admin trust boundary (`KillSwitch.spec.luau:252-319`; `KillSwitchGates.spec.luau:231-233`;
  `admin/server/Writer.luau:489-515,542-580`; `admin/server/init.server.luau:197-226`): **the writer defaults
  a non-string scope to `all` and nonpositive minutes to an untimed pause** (code defect); confirm may accept
  client-supplied changes instead of the stored preview. Fix: test through the admin request handler;
  omitted vs malformed fields; unauthorized, foreign, replayed and expired tokens, expiry between preview and
  confirm; no write/mirror/ping on denial.

Low
- S5-L1 Literals, timing and scans (`KillSwitch.spec.luau:108-121,203-209`; `KillSwitchGates.spec.luau:119-148`;
  `safe05-mut/mutate.py:31-48`): the fake reader shares the writer's key; timing always uses minimum jitter, so
  a 30-80 s window passes where §5.1 says 60-80. Assert literal keys at the port boundary and both timing
  endpoints; replace exact gate-shape scans with outcome tests. Mutations cover offline specs only.

## Resolution

(pending: fix agents `fix/safe-05-review`, then SAFE-03)
