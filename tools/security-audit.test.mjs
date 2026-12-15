import test from "node:test";
import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, writeFileSync, rmSync } from "node:fs";
import { join, dirname } from "node:path";
import { tmpdir } from "node:os";
import { fileURLToPath } from "node:url";
import { spawnSync } from "node:child_process";
import { audit } from "./security-audit.mjs";

const tool = fileURLToPath(new URL("./security-audit.mjs", import.meta.url));
function fixture(t) {
  const root = mkdtempSync(join(tmpdir(), "thaw-audit-"));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  mkdirSync(join(root, "admin"));
  const put = (file, text) => {
    const path = join(root, file);
    mkdirSync(dirname(path), { recursive: true });
    writeFileSync(path, text);
  };
  put("src/shared/Net.luau", 'Net.EVENTS = { "Ping" }');
  put("src/server/Net/Contracts.luau", "Ping = event(1, 2, {})");
  put("src/server/Ping.luau", 'Guard.on("Ping", handler)');
  return { root, put };
}
test("the CLI rejects every planted rule at its source location", t => {
  const { root, put } = fixture(t);
  const run = () => spawnSync(process.execPath, [tool, "--static"], { cwd: root, encoding: "utf8" });
  put("src/shared/Labels.luau", '-- loadstring()\nlocal a = "setfenv"\n--[=[\nrequest.OnServerEvent\n]=]');
  const clean = run();
  assert.equal(clean.status, 0, clean.stderr);
  put("src/shared/Net.luau", 'Net.EVENTS = { "Ping",\n "Unbound" }');
  put("src/shared/Staff.luau", '\nlocal roles = {[100] = "Moderator"}');
  put("src/server/Bad.luau", [
    "-- intentionally invalid",
    "r.OnServerEvent:Connect(handler)",
    'r["OnServerInvoke"] = handler',
    "b.OnInvoke = handler",
    "loadstring(code)",
    "setfenv(f, env)",
    'local service = game:GetService("HttpService")',
    "service:GetAsync(url)",
    "service:RequestAsync(options)",
    'Instance.new("RemoteEvent")',
  ].join("\r\n"));
  const bad = run();
  assert.equal(bad.status, 1);
  const errors = bad.stderr.trim().split(/\r?\n/).sort();
  assert.deepEqual(errors, [
    "src/shared/Net.luau:2: unregistered remote Unbound",
    "src/shared/Staff.luau:2: replicated role or roster",
    ...["server listener outside Guard", "server listener outside Guard", "QA entry without Studio gate",
      "dynamic code or environment", "dynamic code or environment", null,
      "outbound HTTP", "outbound HTTP", "unregistered remote constructor"]
      .flatMap((rule, i) => rule ? ["src/server/Bad.luau:" + (i + 2) + ": " + rule] : []),
  ].sort());
});
test("join scripts under src/first are replicated and must not include staff data", t => {
  const { root, put } = fixture(t);
  put("src/first/JoinCover.client.luau", 'local roles = {[100] = "Moderator"}');
  put("src/first/JoinRules.luau", 'local roster = {[101] = "Helper"}');
  assert.deepEqual(audit(root).sort(), [
    "src/first/JoinCover.client.luau:1: replicated role or roster",
    "src/first/JoinRules.luau:1: replicated role or roster",
  ]);
});
test("contract, rate and handler must agree even when a binding exists", t => {
  const { root, put } = fixture(t);
  put("src/server/Net/Contracts.luau", "Ping = func(0, 3, {})");
  assert.deepEqual(audit(root).sort(), [
    "src/server/Net/Contracts.luau:1: missing positive rate and burst Ping",
    "src/server/Ping.luau:1: unregistered handler Ping",
    "src/shared/Net.luau:1: wrong transport Ping",
  ].sort());
  put("src/server/Net/Contracts.luau", "Ping = event(1, 2, {})");
  put("src/server/Other.luau", 'Guard.on("Ping", other)');
  assert.match(audit(root).join("\n"), /duplicate registration Ping/);
});
