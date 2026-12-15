# FOL-04 notes: huge followers shrink while moving, rest slots off the camera line

Owner: Followers/QA agent. Spec revisions 65, 67, 71 and 72 (rev 72: owner chose "Ставати збоку (Recommended)" for
the huge pet that stood between the camera and the player and faded; DECISIONS "spec revision 72").
Status: closed 2026-12-12. [Current Studio evidence and known limits](../qa/FOL-04-178.md). The original checklist follows.

## Built (offline)

- e27de6e rev 72: `FollowFormation.strip`, `cameraAngle`, `onStrip`; `layout(pets, strip)` keeps footprints off the
  strip toward the camera while there is room within 12 studs; `FollowerController.askRest` lays out the local
  player's stopped formation per 5-degree camera step (memoised, a sliced job otherwise), the pets glide there on a
  stop and after a 0.3 s fade from a camera turn. QA state (`FollowerQA:Invoke("state")`): `rest` = `want`, `ok`,
  `angle`, `camera`, `gliding`, `stats` (`asked`, `memo`, `glides`, `refade`); each slot has `clear`.
- fe2e8b0 audit B8: other owners are stepped within 120 + `FollowFormation.OWNER_REACH` (30); each follower is drawn
  and ranked only within 120 studs at its own spot; `budget()` and `budgetProbe` report `farthestPet`.

## Studio checklist (next slot, main after the merge; desktop and Galaxy A06)

1. Five huge at 2.6 (`FollowerQA:Invoke("set", {...})`) and a mix with one huge pet: walk, stop with the default
   camera behind. Expect the pets to step aside within about 0.45 s (plus a few frames on a memo miss), none faded
   over the player; read `state().rest` (`ok` true, `gliding` false after the glide).
2. Turn the camera slowly 360 degrees while standing: no size change (`scaleCalls` unchanged), pets step off the new
   line only after one stays faded for 0.3 s, no back-and-forth (`stats.refade` grows by a few per turn).
3. One and two huge pets: none on the line at any camera angle (`slot.clear` true for all).
4. Risk: a full-size huge pet beside the player may still get the walk fade's 0.6 for covering over 25 % of the view
   (`FocusClear` WALK_BIG). If it does, relax that rule at rest (this agent's file) and re-check.
5. Thaw focus with five huge pets: FOL-03 sight lines still clear (R41 unchanged).
6. Runner clip with the runner held in frame (LookView runner at its world size).
7. `IceController.stats().peakFrameMs` after walking up to ice from 150 studs (coordinator's side request).
8. Audit B8: a second player walks out to 150 studs with five followers; `budgetProbe` then `budgetRead`:
   `farthestPet <= 120`, followers vanish one by one at 120 at their own spot, no pop at the owner's 120.
9. Visual review subagent (opus/high) on the clips; scores and `debt` per `game-plan done` format.

## Evidence lines (ready to paste once the Studio items pass)

- FOL-04-AC5 (unit, ready): "FollowRest.spec 5/0 (e27de6e, lune): camera every 15 degrees; 1-2 pets of every class
  at 0.8/1.0/2.6 0 of 1080 on the strip (11 beyond 6 studs), five tiny/small 0 of 720, 3-5 mixed 150 of 4320,
  random mixes 8 of 419, five huge at 2.6 at most 3 per direction (31 of 120); FOL-01-AC5 rules hold on every set;
  pruned = plain and sliced job = layout on 90 sets; five huge rest layout median 8.5-9.6 ms, worst 14.3 ms,
  slices <= 2.7 ms; cameraAngle matches followTarget within 0.01 degrees (200 trials)"
- FOL-04-AC2 and AC3: after the Studio slot (rest-slot look and timing, camera turn, mixed set, runner).
