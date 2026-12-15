# Owner input 2026-12-06: thaw stutters; the camera changes view a couple of seconds in

## Verbatim

> і все ще є проблема з тим, що підторможує чуть розморозка, камера через пару секунд міняє вид при
> розморозці. Далі проблеми від сервера?

## Coordinator diagnosis (code, main)

- Reframe: the client picks the trace face nearest the player and frames it; the server picks the face from
  its own (lagging) view of the player. On a diagonal approach they differ; `adopt` (BeamController.luau
  ~1670) then switches to the server's face, calls `approach` (walk to the other side) and `clearView`, so the
  camera reframes seconds into the thaw. Fix in rev 125: TraceBegin carries the client's face; the server
  accepts it when plausible (within reach, not the far side, in sight) instead of re-picking; no reframe.
- Stutter: the melt pauses until the server confirms the reservation (CONFIRM_WAIT / unconfirmed sample cap);
  traceSync replaces the local melt at once (snap); plus the client-side WARMUP 0.4 s per line and the camera
  shake (THAW-FEEL-REVIEW causes 1, 2, 4). Fix in rev 125: no visible pause before confirmation (melt locally,
  reconcile later), eased corrections, no warm-up dead time, no tracing shake.
