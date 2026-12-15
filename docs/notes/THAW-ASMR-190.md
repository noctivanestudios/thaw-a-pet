# The last bridge of ice

Design study and implementation | 12 December 2026 | revision 191

## Revision 194 | 13 December

The whole-cut threshold remains. Peel from the outside, reserve the pet core for confirmed release and protect every pending trace across all layers. See [same-block replay](../qa/dec12-184/thaw/rev194.md).

## Revision 193 | 13 December

Whole seams supersede progressive peeling. Keep the face and snow intact while tracing. Once a seam closes, retire its outline and carry its snow away with one connected patch. The bright rim and blue bevel belong to the remaining ice. Reserve the final split for server confirmation. The camera gives a short damped response to contact and eases back on release, subject to motion settings. [Two-layer Studio sequence](../qa/dec12-184/thaw/rev193.md).

## Revision 192 | 13 December

The surface now peels in plates as the player traces it. The following revision 191 notes describe the previous build. [Current behaviour, timing and Studio evidence](../qa/dec12-184/thaw/rev192.md).

## Revision 191 implementation

- The trace keeps its collision corridor and timing. A warming seam narrows and changes colour. Each genuinely new cut softens from white to a blue groove over 0.46 seconds. Two existing strips supply the effect. Up to 24 pieces keep animating between frames. A cleared sample settles to a thin, matte edge. Optical transparency of the block stays unchanged.
- The last moving contact survives a short pause and lift. Project it onto the closest freshly completed piece. Rebuilding the view carries the line's closure history forward. A correction can reopen it. Restored progress settles quietly.
- At ordinary layer transitions a tiny fork travels to the nearest edge. Two translucent facets lift and fade within 0.24 seconds. The existing shell burst takes precedence. The next layer is instantly playable.
- A local final cut can guide an authoritative crack for the same block for 0.8 seconds. One thin piece goes first. The remaining pieces fan out from the sides within the class's existing release time. Fallback cracks keep the original scatter. Reduced Motion keeps the fragments still. Low FX shortens travel and removes spin. Both modes skip the moving edge, flake and continuous heat sparks.
- The existing glow, overheat and missed-contact cues continue to use their original signals. Audio configuration, server and controller input are unchanged. The study below records intent and the remaining player comparison.

## Original study

**One experiment.** Give the player the feeling of peeling frost off a window with a fingertip. Trace a Birch Small from each end. An observer with sound off should be able to point to where it softened, tell which way the player moved, and predict which piece will come free. Seeing a little more of the animal through one's own path is the reward for each sweep.

## What the hand should see

1. **Contact.** The first valid touch gently compresses a narrow white ridge against the moving tip. Place it just behind the cursor so a thumb never hides all of it. Draw the cue only over a valid trace. Missing the seam makes the tip quiet while the existing error cues stay legible.
2. **Glide.** Leave a short, glossy blue groove behind that edge. The frost loses its chalky white in one direction. Give a quick sweep a longer glint and a careful sweep a shorter one at the same apparent speed of settling. Settled work stays readable if the beam stops. Retracing a finished segment produces no fresh cracks. The player's finger can lift without undoing the satisfying part.
3. **Release.** On a confirmed layer break, use the last completed piece of ice as the anchor. A fine fissure runs to the nearest exposed edge, a plate tilts free and the inside catches light once on the current crunch. A reversal changes where this starts. The last thin bridge of the final layer lets go towards the opening, framing the pet and leaving its face clear. Keep time to the existing sound and breakout window. Never wait for an animation before accepting the next input.

## Why it should last

A different gesture on the same block produces a different visible history. Let grain follow the seam seed and let hand direction choose the fracture origin. No random pauses or bonuses. A long block needs quiet stretches. Give ordinary joints just a glint, layer boundaries one small separation and the final release the strongest motion. Fast beams can skip intermediate glints. Do not stack a burst per sample.

## Implementation boundary

- Keep the current server trace, input, heat and cooldowns, timing, sounds, odds, reveal and camera. No extra click, vibration, shake, white flash, red warning colour or pop-up.
- Start with the existing face drawing in BeamController.paintLine, its side cracks and ThawFeel smoothing. Reuse segments for the rim and a fading highlight. Represent clearing with a local change in contrast. Check the real silhouette through the ice before promising optical transparency.
- The baseline BeamController.paintMelt centres its layer response. For the local prototype use the last valid point and tangent on the face instead. Store only that pair and a small distance along the current segment. Respect server corrections, including co-thaw updates without local contact. Fall back to the ordinary layer cue if the final point is unknown. Clear state on exit or a new block.
- Reuse IceBreak's existing fragment budget and move the nearest pieces first. Keep the next seam visible. Never create a part, tween or network message per input sample. Low FX keeps only the completed groove. Reduced motion also leaves out travelling glints and tilting plates.

## How to decide

Compare current and proposed versions with identical seeds, tool and hand routes. Alternate order between players. First try muted, then with existing sound. Compare a finger and mouse, fast and slow, pauses, missed line, overheat, assisted break and a second block while a chase is active. After 5, 30 and 100 blocks ask which version they would play for another minute and what feels tiring. Ask again in a later session. An autoplay run of 1,000 checks leaks and performance only. It cannot prove enjoyment.

Keep the prototype only if players still prefer the feel after repetition, the next target and pet stay readable, and controlled replays show unchanged server completion, hit acceptance, overheat and reward counts. Compare frame times in a focused client on low graphics and real touch hardware. If contact feels great but release is distracting, keep just the groove.
