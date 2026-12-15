# Thaw feel (spec rev 125)

Owner, 2026-12-06 (`design/owner-input/2026-12-06-miss-feedback.md` with follow-ups 2 and 3, and the
playtest of main fc7f622): the thaw "works crookedly, it is not ASMR, it is annoying"; cracks still show
thawed segments at the start; a beam aimed past the crack does not register as a miss and the meter does
not fill while it is held still; bring back the red-orange circle; no overheat sounds; focus "thought for
about two seconds" before tracing started and the camera changed the view; overheat must build faster;
lines a little bigger. Built offline (no Studio): the coordinator runs the Studio feel check below.

## What changed, by cause

| Owner symptom | Cause found | Change |
|---|---|---|
| "two seconds" before tracing, the camera changes the view | `settle`: a walk leg ended only within 1.2 studs or after `WALK_LEG` 2 s, so a blocked spot stood still for 2 s; then the turn started and framed again (the entry had cut to a provisional framing of the planned spot) | `ThawFeel.standHere`: within reach (1-6 studs in front, at most 4.3 past a side edge, nozzle at least 0.5 studs out once turned) there is no walk; `ThawFeel.walkStep`: a leg ends on arrival or after 0.2 s without progress; the camera blends from the player's camera into one framing (0.35 s) and frames again at most once, only after a walk that ended 1.5 studs or more away (`ThawFeel.reframe`) |
| camera changes the view on a Core Ice re-entry | the server kept the cursor's old face; `adopt` switched faces and called `approach` again | `Ice.beginShared`: a Core tracer re-entering traces the face it stands before when allowed (every Core face traces the same canon layers) |
| thawed segments at the start | the entering click's pixel landed on the face through the new camera; a re-entry painted the restored melt at once | the press that entered focus heats nothing until released (`BeamLogic.heatOnEnter`, every device); the melt a block already had grows in over 0.4 s (`ThawFeel.reveal`) |
| slow, sticky response | warm-up 0.4 s of dead time on every stroke; burst grace 0.5 s | `Trace.WARMUP` 0.12 (instant layers 0.1), `BURST_GRACE` 0.2 while the burst layer dissolves (`ThawFeel.FADE_TIME`) |
| still miss not counted | `TraceLogic.offLine` returned while the point was still (rev 106: only moving time counts) | a still or slow miss counts like a sweep; a melted-out block waiting for the server is no miss |
| overheat builds too slowly | rev 106 curve (1 s sweep = 1 serious error) | slip 0.15 s, 2 a second to 0.35 s, then 4 a second: a 0.5 s miss = 1 (EconomyData `overheat`) |
| no red-orange circle | the ember only shows on a line | `missFeedback`: a disc at the beam point from the first miss frame, bigger and redder with the meter (`ThawFeel.missGlow`: held 0.25 s, eased out) |
| no overheat sounds, not ASMR | the sizzle switched with the melt flag; crackles on random melt; no miss or overheat sound | continuous hiss following the melt rate (`ThawFeel.hiss`), soft tick per opened segment, crisp click per closed seam, crack on a layer split, strain hum on a miss growing with the meter, warning at 75 %, overheat sound |
| camera jiggle while tracing | rev 24 camera shake while heating | removed in focus (the setting still drives comets); a light pulse on the ice instead |
| melt pauses before the reservation is confirmed (`2026-12-06-thaw-stutter-reframe.md`) | the client melts at most `EARLY_MAX` samples before confirmation (48: 0.4-0.8 s of beam) | `EARLY_MAX` 96 (0.8-1.6 s); the server's bank still bounds the replay (Beam.spec "heat lag", `trace_sim --only pipe` unchanged) |
| re-sync jumps | `adopt` repainted at once | small corrections (at most 0.25) ease over 0.15 s on lines the beam is not on (`ThawFeel.ease`) |
| a refused crack toasted every 0.5 s | `checkComplete` rejected on every report | told once per reservation (`block.refused`) |
| lines too thin | rev 115 THICK 0.09, MIN_PX 5 | THICK 0.12, MIN_PX 7, never wider than `DRAWN_MAX` 0.225 (half of SEAM_GAP: the clear gap stays at least a line); hit corridor unchanged (HIT_PX 16) |

## Numbers

- Overheat (`EconomyData.overheat`): `slip` 0.25 -> 0.15, `shortEnd` 0.75 -> 0.35, `shortRate` 1 -> 2,
  `longRate` 2 -> 4; `movingSpeed` 0.4 now only gates the tracing credit. Misses of 0.25 / 0.5 / 0.75 /
  1 s cost 0.2 / 1 / 2 / 3. Capacities (10..3), `tracePerUnit` 0.35, the rev 124 hold unchanged.
- `BeamController.EARLY_MAX` 48 -> 96 samples melted locally before the reservation is confirmed.
- `Config/Trace`: `WARMUP` 0.4 -> 0.12, `INSTANT_WARMUP` 0.15 -> 0.1, `BURST_GRACE` 0.5 -> 0.2, `THICK`
  0.09 -> 0.12, `MIN_PX` 5 -> 7, new `DRAWN_MAX` 0.225.
- `Logic/ThawFeel`: reach 1-6 studs ahead, 4.3 past the side, nozzle 0.5; stall 0.6 studs/s for 0.2 s
  after 0.15 s; reframe at 1.5 studs; miss glow hold 0.25 s; hiss ease 0.15 s; warn at 75 %, re-arm 60 %;
  reveal 0.4 s; fade 0.2 s.

## Offline evidence

- `lune run tools/sim/trace_sim.luau --check`: every gate PASS (careful hands 0/1680 overheat in every
  mode; still miss 59/140 vs novice 31/140 in Normal; chaos 100 %; flow carry window 0.32 s; pipe repro
  at `--blind 4`). Reported, not gated: novice (two 1 s sweeps per layer) now overheats 22 % in Normal
  and 66 % in Overdrive across zones 2-8 (rev 124: 0 % and 3 %); Amber Medium Normal 0/40.
- `tests/ThawFeel.spec.luau`: within reach / out of reach, stall and arrival legs, the blocked-walk
  timeline, reframe once, miss glow, hiss, strain, ease, reveal, fade.

## Sound ids to prove in Studio (all `verified = false`, silent until proven)

| Role | Primary candidate | Alternatives | Band |
|---|---|---|---|
| `seam_tick` | 118800406096048 "Tick (SFX)" (hhypeblox, listed 0 s) | 9114619050 "Glass Tinks 2 (SFX)" | 0.03-0.8 s |
| `seam_click` | 9114619224 "Glass Tinks 5 (SFX)" (ProSoundEffects, listed 3 s) | 9114619221 "Glass Tinks 3 (SFX)" | 0.05-1.5 s |
| `beam_strain` (looped) | 9114246115 "Electric Hum 15 (SFX)" (ProSoundEffects, listed 3 s) | 126321934365548 "Laser Beam Loop V2", 120250063764346 "electric hum" | 1-10 s |
| `overheat_warn` | 16903690359 "warning beep" (DjDan_123, listed 1 s) | 17761221095 "Warning Tone Beep" | 0.2-2.5 s |
| `overheat_burst` | 108173766941619 "steam vent release" (silk2n_000, listed 2 s) | 116116966966331 "Laser Gun - overheat" | 0.3-4 s |

Proof: the roblox-sfx probe (IsLoaded, measured `TimeLength` inside the band, a listen), then set the
id, `length` and `verified = true` in `Config/SoundBank` (thaw feel block) and log it in
`docs/ASSET_LOG.md`. Reused and already verified: `thaw_sizzle`, `ice_crackle`, `ice_shatter`.

## Studio feel checklist (coordinator; real mouse, phone 667 x 375 and desktop)

1. First-frame response: press on a line once in focus; the ember shows at once and the line opens
   within about 0.12 s; no dead wait.
2. Entry: click a block while standing 2-5 studs in front of it: no walk, the character turns, the
   camera blends once and never reframes; the click itself melts nothing (release, then trace).
3. Entry from far or behind: the walk starts at once; against a prop it gives up within about 0.2 s;
   tracing is possible within about 0.3 s of the click; at most one more framing.
4. Re-entry of a half-melted block: the old melt grows in over 0.4 s; no line appears with gaps first.
5. Core Ice re-entry from another side: that side's face, no face switch after the camera settled.
6. No camera shake while tracing; a light pulse when a seam closes.
7. Miss: hold the beam still beside a seam: the red-orange disc shows at once, the bar fills (0.5 s of
   miss is one serious error), the disc grows and reddens with the bar, no flicker at a seam's edge.
8. Sounds: continuous hiss while tracing (no on/off chatter), tick per opened segment, click per closed
   seam, crack on a layer split, shatter on the crack; strain hum on a miss rising with the bar, warning
   at 75 %, overheat sound (after the ids above are proven).
9. Lines: visibly thicker than main on both views; adjacent lines never touch.
10. Layer split: the old layer dissolves (0.2 s), a held drag melts the new layer after about 0.32 s.
11. A refused crack (full collection) shows one blocker toast, not a stream.
