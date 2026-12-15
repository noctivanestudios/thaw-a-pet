#!/usr/bin/env node
// Whole-project check without Studio: StyLua, selene, luau-lsp type check, a Luau compile of every file
// (tools/compile-check.luau, Lune), and a Rojo build.
//   node rbx-check.mjs [--fix] [--json] [paths...]
// --fix formats with StyLua instead of only checking. Exits 1 when anything fails.
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import {
  checkRojoBuild,
  ensureDefinitions,
  ensureSourcemap,
  findProjectRoot,
  formatDiagnostic,
  hasTool,
  mergeDiagnostics,
  run,
  runLuauLsp,
  runSelene,
  runStylua,
} from "./lib/toolchain.mjs";

const argv = process.argv.slice(2);
const fix = argv.includes("--fix");
const asJson = argv.includes("--json");
const paths = argv.filter((a) => !a.startsWith("--"));

const root = findProjectRoot(process.cwd());
if (!root) {
  console.error("rbx-check: no Roblox project found (looked for default.project.json, rokit.toml, selene.toml, ...).");
  process.exit(1);
}
const targets = paths.length ? paths.map((p) => path.relative(root, path.resolve(p))) : ["src", "tests", "world"].filter((d) => fs.existsSync(path.join(root, d)));
if (targets.length === 0) targets.push(".");

const report = { root, targets, skipped: [] };

// The same security gate runs on local merges and in CI, including path-limited checks.
const security = run(process.execPath, [path.join(root, "tools/security-audit.mjs")], { cwd: root, timeout: 300_000 });
report.security = { ok: security.code === 0 };
if (!report.security.ok) report.security.error = [security.stderr, security.stdout].filter(Boolean).join("\n") || "security audit did not finish";

const stylua = runStylua(root, targets, { fix });
if (stylua.skipped) report.skipped.push(stylua.skipped);
report.format = fix ? { fixed: stylua.fixed, error: stylua.error } : { unformatted: stylua.unformatted, error: stylua.error };

const selene = runSelene(root, targets);
if (selene.skipped) report.skipped.push(selene.skipped);

const sourcemap = ensureSourcemap(root);
const lsp = runLuauLsp(root, targets, { defs: await ensureDefinitions(), sourcemap });
if (lsp.skipped) report.skipped.push(lsp.skipped);
report.diagnostics = mergeDiagnostics(root, selene.diagnostics, lsp.diagnostics);

// Luau compile (tools/compile-check.luau through Lune): the linters above only parse and type-check, so a
// module past a compiler limit (200 locals in one function) passes them and still fails to load in Roblox.
const compileScript = fileURLToPath(new URL("./compile-check.luau", import.meta.url));
if (fs.existsSync(compileScript)) {
  if (hasTool("lune", root)) {
    const c = run("lune", ["run", compileScript, ...targets], { cwd: root, timeout: 300_000 });
    const lines = `${c.stdout}\n${c.stderr}`.split(/\r?\n/).filter((l) => l.trim() !== "");
    const summary = lines.find((l) => l.startsWith("compile: "));
    report.compile = {
      ok: c.ok && summary !== undefined,
      summary: summary ?? `compile check did not finish (exit ${c.code})`,
      errors: lines.filter((l) => l.startsWith("ERROR ")),
      warnings: lines.filter((l) => l.startsWith("WARN ")),
      output: summary ? undefined : lines.join("\n"),
    };
  } else report.skipped.push("lune not installed (compile check)");
}

if (fs.existsSync(path.join(root, "default.project.json"))) {
  if (hasTool("rojo", root)) {
    const b = await checkRojoBuild(root, "default.project.json");
    report.build = b.ok ? { ok: true } : { ok: false, error: (b.stderr || b.stdout).trim() };
  } else report.skipped.push("rojo not installed");
}

const errors = report.diagnostics.filter((d) => d.severity === "error");
const warnings = report.diagnostics.length - errors.length;
report.ok =
  report.security.ok &&
  errors.length === 0 &&
  !report.format.error &&
  (fix || report.format.unformatted.length === 0) &&
  report.compile?.ok !== false &&
  report.build?.ok !== false;

if (asJson) {
  console.log(JSON.stringify(report, null, 2));
} else {
  console.log(`rbx-check: ${root} [${targets.join(", ")}]`);
  console.log(report.security.ok ? "security audit: ok" : "security audit failed\n" + report.security.error);
  if (report.skipped.length) console.log(`skipped: ${report.skipped.join("; ")} (run \`rokit install\`)`);
  if (fix) console.log(`format: ${stylua.fixed ? "formatted with StyLua" : `failed: ${stylua.error ?? "skipped"}`}`);
  else if (report.format.unformatted.length) console.log(`format: ${report.format.unformatted.length} file(s) need StyLua:\n  ${report.format.unformatted.join("\n  ")}`);
  else if (report.format.error) console.log(`format: StyLua error: ${report.format.error}`);
  else console.log("format: ok");
  console.log(`lint/types: ${errors.length} error(s), ${warnings} warning(s)`);
  for (const d of report.diagnostics) console.log(`  ${formatDiagnostic(d)}`);
  if (report.compile) {
    console.log(`${report.compile.summary}${report.compile.ok ? "" : " FAILED"}`);
    for (const l of [...report.compile.errors, ...report.compile.warnings]) console.log(`  ${l}`);
    if (report.compile.output) console.log(report.compile.output);
  }
  if (report.build) console.log(`rojo build: ${report.build.ok ? "ok" : `FAILED\n${report.build.error}`}`);
  console.log(report.ok ? "PASS" : "FAIL");
}
process.exit(report.ok ? 0 : 1);
