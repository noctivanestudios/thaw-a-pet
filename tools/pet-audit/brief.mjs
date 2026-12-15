// Writes neutral review briefs (one per batch of contact sheets) for an independent reviewer.
//
//   node tools/pet-audit/brief.mjs --out <audit dir> [--size 8] [--first]
//
// Output: <out>/codex/batch_NN.md. Each brief lists absolute sheet paths and the measured metrics text
// printed on each sheet. It carries no conclusions of ours, only how the sheet and metrics are made.
import fs from "node:fs";
import path from "node:path";

const args = Object.fromEntries(
  process.argv.slice(2).reduce((acc, a, i, all) => (a.startsWith("--") ? [...acc, [a.slice(2), all[i + 1] ?? "1"]] : acc), []),
);
const out = args.out;
const size = Number(args.size ?? 8);
const sheetsDir = path.join(out, "sheets");
const sheets = fs.readdirSync(sheetsDir).filter((f) => f.endsWith(".png")).sort();
fs.mkdirSync(path.join(out, "codex"), { recursive: true });

const HOW = `How the sheets are made (facts, not opinions):
- Each sheet is one pet species of the Roblox game "Thaw a Pet!". The model is built only from Roblox primitives: ellipsoids (Part + SpecialMesh Sphere), cylinders, wedges and blocks. It is the real game builder output, exported headless and rendered offline in Blender with the exact part sizes, positions and colours. It is not an engine screenshot: Roblox materials are approximated (SmoothPlastic, Neon glow, reflectance, transparency), variant sparkle particles are not drawn.
- Row 1: orthographic front (pet faces the camera), back, left side (pet's left), right side (pet's right), top (pet's front points up).
- Row 2: 3/4 front perspective = the exact in-game card camera, 3/4 back, underside (front points up), phone distance: the card view rendered at 64 px (enlarged x3, actual size, and its black silhouette).
- Row 3: the four variants at the card view: normal, frost, golden, crystal (crystal is 22% transparent).
- Bottom: visible palette (share of visible pixels over the 8 views) and measured metrics:
  - Size in studs (L = front-back, H = height, W = width); the model contract is about 4 studs long at scale 1; "plan range" is the size range the builder's own test allows for that body plan.
  - Pivot offset/rotation error: the model pivot must be at the bottom centre and face -Z (forwards).
  - Eyes: part height, ratio to head size, eye diameter in pixels at 64 px, WCAG contrast between the eye colour and the colour around it in the card view.
  - Floating groups: parts not touching the body chain (gap > 0.05 stud).
  - Passes through: a smaller part enters a larger one and comes out again on another side (number = how far the second piece sticks out, studs).
  - Cylinders with both flat ends exposed: share of each flat end that is outside every other part (a visible cut end).
  - Coincident same-facing surfaces: two parts whose surfaces lie within 0.01 stud of each other facing the same way (z-fighting risk in Roblox).
  - Hidden in all 8 views: parts never visible in any view.
  - Mirror pairs / unpaired off-centre parts: left/right partners whose mirrored positions or shapes differ.
  - Variants: colour change of each variant against normal (CIE76 dE of the visible mean colour), max transparency, reflectance.
  - Most similar silhouettes: other species with the highest silhouette overlap (IoU) at phone size and in the front, left and top views.`;

const ASK = `The owner's bar: pets are the key of the game. Each pet may be low-detail, but it must be cute and must never look broken.

Please review each sheet carefully and independently; look at every view, including the underside, the back and the phone-size view. Give, per species:
1. Verdict: OK / minor / broken.
2. Each defect: what is wrong, the view(s) where it shows, the part(s) involved (use the part names from the metrics where you can), severity (broken / minor / nit).
3. Cuteness notes: face readability (also at phone size), proportions, colour harmony, silhouette distinctness from the other pets you have seen.
4. A concrete fix for each defect (which part to move, resize, recolour, rotate, add or remove, by roughly how much).
5. Variants: does each variant still read as the same pet and as clearly different from normal?
Then end with a short table: species | verdict | worst defect.
This is a read-only review: do not modify any files.`;

const batches = [];
for (let i = 0; i < sheets.length; i += size) batches.push(sheets.slice(i, i + size));
batches.forEach((batch, n) => {
  const items = batch
    .map((f) => {
      const id = f.replace(/^\d+_/, "").replace(/\.png$/, "");
      const ex = fs.readFileSync(path.join(out, "excerpts", `${id}.txt`), "utf8").trim();
      return `### ${id}\nSheet: ${path.join(sheetsDir, f).replace(/\\/g, "/")}\nMetrics:\n${ex}`;
    })
    .join("\n\n");
  const verify =
    n === 0 || args.first
      ? `Step 0, before the review: open every sheet image listed below (they are local PNG files; view them as images) and state one concrete visual detail you can see on each (for example the colour or shape of a specific part in a named view). If you cannot open or see the images, say so plainly and stop; do not guess from the metrics text.\n\n`
      : `Open every sheet image listed below and view it as an image before you judge it; if any image cannot be opened, say which.\n\n`;
  const text = `${n === 0 ? HOW + "\n\n" : "Same method and metrics as the previous batches.\n\n"}${verify}${ASK}\n\nBatch ${n + 1} of ${batches.length}:\n\n${items}\n`;
  fs.writeFileSync(path.join(out, "codex", `batch_${String(n + 1).padStart(2, "0")}.md`), text);
});
console.log(`brief: ${batches.length} batches of <= ${size} -> ${path.join(out, "codex")}`);
