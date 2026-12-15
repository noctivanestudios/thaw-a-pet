// Pet visual audit pipeline (offline, no Studio): Lune export -> Blender render + geometry -> sheets.
//
//   node tools/pet-audit/run.mjs --out C:/Noctivane/Sandbox/thaw-a-pet/pet-audit/<date> [--ids a,b] [--src src/shared]
//                                [--steps export,render,compose[,likeness]]
//
// Pet gallery (renders sorted by rarity, each labelled with its Bestiary number "#NNN"):
//   node tools/pet-audit/run.mjs --out C:/Noctivane/Sandbox/thaw-a-pet/pet-gallery-work --steps export,gallery
//                                [--gallery C:/Noctivane/Sandbox/thaw-a-pet/pet-gallery] [--ids a,b]
// The gallery step renders only the card view q34f at 768 px (render.py --views) and runs gallery.py:
// <gallery>/<tier> <Rarity>/<NNN> <Name>.png, _sheets/ contact sheets, index.html and index.md.
// The export step also writes `catalog` (Bestiary number, name, rarity, zone) into dump.json.
//
// The likeness step (likeness_render.py + likeness.py) writes the blind silhouette test and the size
// lineup for an independent likeness review; it reads the render step's output.
//
// Tools: lune (rokit.toml), Blender 5.x (env BLENDER), Python with Pillow + numpy (env PETAUDIT_PYTHON,
// default: the studio Creative venv). Images stay outside git (write them to the Sandbox).
import { spawnSync } from "node:child_process";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, "..", "..");
const args = Object.fromEntries(
  process.argv.slice(2).reduce((acc, a, i, all) => (a.startsWith("--") ? [...acc, [a.slice(2), all[i + 1]]] : acc), []),
);
const out = args.out;
if (!out) {
  console.error("usage: node tools/pet-audit/run.mjs --out <dir> [--ids a,b] [--src src/shared] [--steps export,render,compose]");
  process.exit(2);
}
const src = path.resolve(root, args.src ?? "src/shared");
const ids = args.ids ?? "";
const steps = new Set((args.steps ?? "export,render,compose").split(","));
const blender = process.env.BLENDER ?? "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe";
const python = process.env.PETAUDIT_PYTHON ?? "C:/Noctivane/Tools/Creative/.venv/Scripts/python.exe";
const dump = path.join(out, "dump.json");
fs.mkdirSync(out, { recursive: true });

function run(label, cmd, argv, opts = {}) {
  const t = Date.now();
  console.log(`[run] ${label}`);
  const r = spawnSync(cmd, argv, { cwd: root, stdio: ["ignore", "pipe", "pipe"], encoding: "utf8", maxBuffer: 1 << 28, ...opts });
  const lines = `${r.stdout ?? ""}\n${r.stderr ?? ""}`
    .split(/\r?\n/)
    .filter((l) => /\[pet-audit\]|exported|compose:|likeness:|gallery:|FAIL|Error|Traceback|error/.test(l));
  for (const l of lines) console.log("  " + l.trim());
  if (r.status !== 0) {
    console.error(`[run] ${label} failed (exit ${r.status})`);
    process.exit(1);
  }
  console.log(`[run] ${label} ok in ${((Date.now() - t) / 1000).toFixed(1)} s`);
}

if (steps.has("export")) {
  run("export (lune)", "lune", ["run", "tools/pet-audit/export.luau", src, dump, ids]);
}
if (steps.has("render")) {
  const a = ["-b", "-t", "4", "-P", path.join(here, "render.py"), "--", "--dump", dump, "--out", out, "--mode", "all"];
  if (ids) a.push("--ids", ids);
  run("render + geometry (blender)", blender, a);
}
// Likeness review inputs (blind silhouette sheets, zone size lineups, sizes.csv, CODEX-BRIEF.md); needs
// the render step's beauty views. Not in the default steps: --steps likeness (meant for the full catalogue).
if (steps.has("likeness")) {
  const a = ["-b", "-t", "4", "-P", path.join(here, "likeness_render.py"), "--", "--dump", dump, "--out", out, "--mode", "all"];
  run("likeness renders (blender)", blender, a);
  run("likeness compose (python)", python, [path.join(here, "likeness.py"), "--dump", dump, "--out", out]);
}
if (steps.has("gallery")) {
  const gdir = args.gallery ?? "C:/Noctivane/Sandbox/thaw-a-pet/pet-gallery";
  const a = ["-b", "-t", "4", "-P", path.join(here, "render.py"), "--", "--dump", dump, "--out", out, "--mode", "render", "--views", "q34f", "--res", "768"];
  if (ids) a.push("--ids", ids);
  run("gallery renders (blender)", blender, a);
  run("gallery compose (python)", python, [path.join(here, "gallery.py"), "--dump", dump, "--renders", path.join(out, "renders"), "--out", gdir]);
}
if (steps.has("compose")) {
  const a = [path.join(here, "compose.py"), "--dump", dump, "--out", out, "--spec", path.join(root, "tests", "PetBuilder.spec.luau")];
  if (ids) a.push("--ids", ids);
  run("compose (python)", python, a);
}
