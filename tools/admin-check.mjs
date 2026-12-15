#!/usr/bin/env node
// Check of the admin-console place (spec rev 164, ADM-01; admin.project.json) without Studio: StyLua, selene,
// luau-lsp types against the admin place's own sourcemap (the shared and server Data code it maps in), a
// Luau compile of admin/, and a Rojo build of the admin place. tools/rbx-check.mjs covers src/ tests/ world/.
//   node tools/admin-check.mjs [--fix]
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  checkRojoBuild,
  ensureDefinitions,
  findProjectRoot,
  formatDiagnostic,
  hasTool,
  mergeDiagnostics,
  run,
  runLuauLsp,
  runSelene,
  runStylua,
} from "./lib/toolchain.mjs";

const fix = process.argv.includes("--fix");
const root = findProjectRoot(process.cwd());
if (!root || !fs.existsSync(path.join(root, "admin.project.json"))) {
  console.error("admin-check: no admin.project.json found");
  process.exit(1);
}
const targets = ["admin"];
const skipped = [];
let ok = true;

const stylua = runStylua(root, targets, { fix });
if (stylua.skipped) skipped.push(stylua.skipped);
const unformatted = fix ? [] : stylua.unformatted ?? [];
if (stylua.error || unformatted.length) ok = false;

const selene = runSelene(root, targets);
if (selene.skipped) skipped.push(selene.skipped);

// the admin place's sourcemap, kept apart from sourcemap.json (the game place's, which the editor hook rewrites)
let sourcemap = null;
if (hasTool("rojo", root)) {
  const r = run("rojo", ["sourcemap", "admin.project.json", "--output", "admin.sourcemap.json", "--include-non-scripts"], {
    cwd: root,
    timeout: 60_000,
  });
  if (r.ok) sourcemap = path.join(root, "admin.sourcemap.json");
  else {
    ok = false;
    console.log(`rojo sourcemap FAILED\n${(r.stderr || r.stdout).trim()}`);
  }
} else skipped.push("rojo not installed");

const lsp = runLuauLsp(root, targets, { defs: await ensureDefinitions(), sourcemap });
if (lsp.skipped) skipped.push(lsp.skipped);
const diagnostics = mergeDiagnostics(root, selene.diagnostics, lsp.diagnostics);
const errors = diagnostics.filter((d) => d.severity === "error");
if (errors.length) ok = false;

let compile = null;
const compileScript = fileURLToPath(new URL("./compile-check.luau", import.meta.url));
if (fs.existsSync(compileScript) && hasTool("lune", root)) {
  const c = run("lune", ["run", compileScript, ...targets], { cwd: root, timeout: 300_000 });
  const lines = `${c.stdout}\n${c.stderr}`.split(/\r?\n/).filter((l) => l.trim() !== "");
  compile = {
    summary: lines.find((l) => l.startsWith("compile: ")) ?? `compile check did not finish (exit ${c.code})`,
    errors: lines.filter((l) => l.startsWith("ERROR ")),
  };
  if (!c.ok || compile.errors.length) ok = false;
}

let build = null;
if (hasTool("rojo", root)) {
  const b = await checkRojoBuild(root, "admin.project.json");
  build = b.ok ? "ok" : `FAILED\n${(b.stderr || b.stdout).trim()}`;
  if (!b.ok) ok = false;
}

console.log(`admin-check: ${root} [${targets.join(", ")}]`);
if (skipped.length) console.log(`skipped: ${skipped.join("; ")}`);
if (unformatted.length) console.log(`format: ${unformatted.length} file(s) need StyLua:\n  ${unformatted.join("\n  ")}`);
else console.log(`format: ${fix ? "formatted" : stylua.error ? `StyLua error: ${stylua.error}` : "ok"}`);
console.log(`lint/types: ${errors.length} error(s), ${diagnostics.length - errors.length} warning(s)`);
for (const d of diagnostics) console.log(`  ${formatDiagnostic(d)}`);
if (compile) {
  console.log(compile.summary);
  for (const l of compile.errors) console.log(`  ${l}`);
}
if (build) console.log(`rojo build (admin.project.json): ${build}`);
console.log(ok ? "PASS" : "FAIL");
process.exit(ok ? 0 : 1);
