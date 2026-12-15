# ANA-01 — ThawRejected (Seams agent part)

Seams agent, build round 2026-12-05, branch `worktree-agent-a6efee427feefee8c`, offline (no Studio).
ANA-01-AC1 is a whole-journey playtest (every funnel step and custom event once, in order); this round
only wires the one custom event that had no emitter, `ThawRejected` (GAME_SPEC §12: reason; rev 39 adds
the reasons `shell`, `rite` and `helpers`). The rest of ANA-01 is not touched here.

## What exists now

- `Systems/ThawRejects` hears every Guard refusal (`Guard.onReject`: player, remote, reason, count;
  quiet reasons included, aggregated rate drops arrive with their count) and keeps those of the thaw
  remotes (`TraceBegin`, `TraceUpdate`, `TraceEnd`).
- `Logic/RejectTally` (pure) counts them per (remote, reason). Not counted: `stale` (the block is gone)
  and `quiet` (a no-op the server asked for). At most 16 pairs per player between flushes; further
  pairs go to reason `other` of their remote; reasons are cut to 24 characters. All reasons are server
  strings (Guard and Systems/Ice), never client text.
- Every 60 s and when the player leaves, one `ThawRejected` per pair: value = refusals since the last
  flush, fields { reason, remote } (`Analytics.custom`; the event was already on the allowlist). So a
  client refused on every report (10 a second) sends one event a minute, not ten a second.
- Started in `init.server.luau` after Seams.

## Evidence (offline)

- `lune run tools/sim/run_specs.luau ThawRejects.spec`: passed 1, skipped 1 (engine). 100 refusals of
  one reason are one row of 100; stale, quiet, other remotes, empty and non-string reasons are not
  counted; NaN and negative counts count 1; 40 distinct reasons give at most 17 rows with every refusal
  kept (24 under `other`); a 200-character reason is cut to 24; a drain empties the tally.
- `node tools/rbx-check.mjs`: 0 errors, 0 warnings.

## Studio checklist (coordinator)

1. Engine: `QA:Invoke("runTests", uid, "ThawRejects")`: a stale report is not counted, two bad-argument
   reports are one pair; a flush sends one event, a second flush none.
2. In Play, trace a Sanctuary Large (rite) block on a dim line for a few seconds, wait 60 s: the
   console shows `custom ThawRejected value=<n> fields=rite,TraceUpdate` once (Analytics log line).

## Ready-to-paste evidence (the ThawRejected part of ANA-01-AC1)

- `--evidence "ANA-01-AC1 (ThawRejected part)=ThawRejects.spec unit (lune) + engine in Play (<commit>): refusals of the thaw remotes tallied per remote and reason, one ThawRejected per pair per minute and on leave (value = count, fields reason, remote); stale/quiet not counted"`
