# Owner input 2026-12-09: crack shapes and side cracks (spec rev 161)

Requests, as relayed to the build agent:

1. "Cracks need different shapes: circles, squares, ovals, little stars. Either big ones or a bunch of
   small ones. And the lines we have now. So thawing is not so monotonous."
2. "When you melt a crack, visually little cracks spread out sideways from it. That existed before but
   for some reason was removed."

Constraints from the brief:

- The melt rule stays rev 69's: heat only exactly under the beam, along the seam's path. The server
  replays shapes exactly like lines (samples, corridor, MIN_SEAM, no crossing, gaps, layers, shell
  stages, Core and Great Ice line counts, Twin Beam, the overheat meter).
- Line width rule unchanged; a shape's path counts as seam length. Effort per block stays inside the
  trace_sim windows. Shortest seam at least 20 px on a 667 x 375 phone.
- The crack set is a seeded roll per layer, the same on server and client; lines stay common; zone and
  rarity weights in `Config/Trace`.
- Shapes use the line's crack look. The "no balls, circles or ovals" rule is about world models, not
  crack drawings.
- Side cracks are cosmetic, client-only, pooled, with Low effects and Reduced Motion variants.

What was built: `design/DECISIONS.md` "spec revision 161", `docs/notes/TRACE-REWORK.md` "Rev 161".
