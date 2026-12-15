// SAFE-02. Source conventions checked here complement the executable contracts.
// A lexical check can't prove control flow or the contents of a dynamically built string.
import { readFileSync, readdirSync } from "node:fs";
import { join, relative, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";
import { spawnSync } from "node:child_process";

const suites = {
  "Remote validation": ["SecurityContract", "SecurityFuzz"],
  Floods: ["Guard", "SecurityFuzz"],
  Economy: ["Economy", "Journal", "EconomyDays", "EconomyGuard"],
  "Trade atomicity and duplication": ["Trade", "TradeJournal", "TradeEngine"],
  Receipts: ["Shop", "Purchases", "PurchasesEngine", "VouchersEngine"],
  "Rollback and reversal": ["Vouchers", "TradeJournal", "Freeze", "Recovery"],
  "RBAC denials": ["AdminGate", "Rbac", "Sanctions", "SanctionWave", "StaffCommand", "AdminCommands", "StaffAdmin", "KillAdmin"],
  "Kill switches and failure handling": ["KillSwitch", "KillSwitchEngine", "KillSwitchGates"],
  Provenance: ["VoucherRepair", "TradeJournal", "PetReg"],
  "Detection and honest lag": ["Suspicion", "SuspicionEngine"],
  "Static scan": ["security-audit.test.mjs"],
};

function* walk(path) {
  for (const entry of readdirSync(path, { withFileTypes: true })) {
    const full = join(path, entry.name);
    if (entry.isDirectory()) yield* walk(full);
    else if (entry.isFile() && /\.luau?$/i.test(entry.name)) yield full;
  }
}

// Strip comments without moving offsets, then mask strings for identifier scans.
function source(text) {
  const blank = s => s.replace(/[^\n]/g, " ");
  const tokens = /--\[(=*)\[[\s\S]*?\]\1\]|--[^\n]*|"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|\[(=*)\[[\s\S]*?\]\2\]/g;
  const literals = text.replace(tokens, s => s.startsWith("--") ? blank(s) : s);
  return { literals, code: literals.replace(tokens, blank) };
}

export function audit(root) {
  const errors = [];
  const net = new Map(), contracts = new Map(), handlers = new Map();
  const guard = "src/server/Net/Guard.luau";
  const admin = "admin/server/init.server.luau";
  const registry = "src/shared/Net.luau";
  for (const dir of ["src", "admin"]) for (const path of walk(join(root, dir))) {
    const file = relative(root, path).split(sep).join("/");
    const { literals, code } = source(readFileSync(path, "utf8"));
    const location = i => file + ":" + (1 + (code.slice(0, i).match(/\n/g)?.length ?? 0));
    const reject = (at, rule) => errors.push(location(at) + ": " + rule);
    const check = (pattern, rule, input = code) => {
      for (const m of input.matchAll(pattern)) reject(m.index, rule);
    };
    const add = (table, name, kind, i) => {
      if (table.has(name)) reject(i, "duplicate registration " + name);
      table.set(name, { kind, at: location(i) });
    };
    check(/\b(?:loadstring|getfenv|setfenv)\b/g, "dynamic code or environment");
    if (dir === "src") {
      check(/[.:]\s*(?:RequestAsync|PostAsync|GetAsyncHttp)\s*\(/g, "outbound HTTP");
      for (const call of code.matchAll(/\b(\w+)\s*[:.]\s*GetAsync\s*\(/g)) {
        const receiver = call[1];
        if (/http/i.test(receiver) || new RegExp("\\b" + receiver + "\\s*=\\s*game\\s*:\\s*GetService\\s*\\(\\s*['\"]HttpService").test(literals))
          reject(call.index, "outbound HTTP");
      }
      check(/GetService\s*\(\s*["']HttpService["']\s*\)\s*[:.]\s*GetAsync\s*\(/g, "outbound HTTP", literals);
    }
    if (file !== guard) {
      const allowed = file === admin ? code.indexOf("remote.OnServerInvoke = function") : -1;
      for (const m of literals.matchAll(/(?:\.\s*|\[\s*["'])OnServer(?:Event|Invoke)\b/g))
        if (allowed < 0 || m.index !== allowed + 6) reject(m.index, "server listener outside Guard");
    }
    if (file !== registry && file !== admin)
      check(/\bInstance\s*\.\s*new\s*\(\s*["'](?:UnreliableRemoteEvent|RemoteFunction|RemoteEvent)["']/g, "unregistered remote constructor", literals);
    if (/^(?:src|admin)\/(?:shared|client|first)\/|(?:^|\/)Replicated(?:Storage|First)\//i.test(file)) {
      const role = /\b(?:[a-z]*roles?(?:table|map|s)?|[a-z]*roster|[a-z]*owner(?:s|ids?|list|userids?)?)\b\s*(?::[^=\n]+)?=\s*(?:table\.freeze\s*\(\s*)?\{/gi;
      for (const m of code.matchAll(role)) {
        const prefix = code.slice(0, m.index).split("\n").pop();
        if (/\btype\s+$/.test(prefix)) continue;
        const fields = literals.slice(m.index + m[0].length).split("}")[0];
        // Art, audio and local owner caches also use "roles"/"owners".
        if (/^(roles|owners)\b/.test(m[0]) && !/\[\s*["']?\d+|\b(owner|admin|mod|staff|userId|moderator)\b/i.test(fields)) continue;
        reject(m.index, "replicated role or roster");
      }
      if (/(?:^|\/)(?:roles|roster|owners|ownerids|adminroles)\./i.test(file)) reject(0, "replicated role or roster module");
    }
    if (!/\bRunService\s*:\s*IsStudio\s*\(\s*\)/.test(code)) {
      check(/\.\s*OnInvoke\s*=/g, "QA entry without Studio gate");
      if (/(?:^|\/)QA(?:[A-Z][^/]*)?\./.test(file)) reject(0, "QA module without Studio gate");
    }
    if (file === registry) {
      for (const group of literals.matchAll(/Net\.(EVENTS|UNRELIABLE|FUNCTIONS)\s*=\s*\{([^}]*)\}/g)) {
        for (const m of group[2].matchAll(/["'](\w+)["']/g))
          add(net, m[1], group[1], group.index + group[0].indexOf("{") + 1 + m.index);
      }
    }
    if (file === "src/server/Net/Contracts.luau") {
      for (const m of code.matchAll(/\b(\w+)\s*=\s*(s2c|event|func)\s*\(/g)) {
        add(contracts, m[1], m[2], m.index);
        if (m[2] !== "s2c") {
          const pair = code.slice(m.index + m[0].length).split(",", 2).map(x => x.trim());
          if (pair.length !== 2 || !pair.every(x => Number(x) > 0 || /^[a-zA-Z_]\w*(?:\.\w+)+$/.test(x)))
            reject(m.index, "missing positive rate and burst " + m[1]);
        }
      }
    }
    if (file !== guard && file.startsWith("src/server/")) {
      for (const m of code.matchAll(/\bGuard\s*\.\s*(onInvoke|on)\s*\(/g)) {
        const name = /^\s*["'](\w+)["']/.exec(literals.slice(m.index + m[0].length))?.[1];
        if (!name) reject(m.index, "unregistered dynamic remote");
        else add(handlers, name, m[1] === "on" ? "event" : "func", m.index);
      }
    }
  }
  if (!net.size) errors.push(registry + ":1: missing remote registry");
  for (const [name, { at, kind }] of net) {
    const contract = contracts.get(name);
    if (!contract) errors.push(at + ": unregistered remote " + name);
    else if ((kind === "FUNCTIONS") !== (contract.kind === "func")) errors.push(at + ": wrong transport " + name);
    else if (contract.kind !== "s2c" && handlers.get(name)?.kind !== contract.kind)
      errors.push(at + ": missing Guard binding " + name);
  }
  for (const [name, { at }] of contracts) if (!net.has(name)) errors.push(at + ": unregistered contract " + name);
  for (const [name, { at, kind }] of handlers) if (contracts.get(name)?.kind !== kind)
    errors.push(at + ": unregistered handler " + name);
  return errors;
}

function main() {
  const root = process.cwd();
  const errors = audit(root);
  if (errors.length) {
    console.error(errors.join("\n"));
    return 1;
  }
  if (process.argv.includes("--static")) return 0;
  const all = new Set(Object.values(suites).flat());
  for (const f of readdirSync("tests")) {
    if (/^Security.*\.spec\.luau$/.test(f) && !all.has(f.split(".")[0])) {
      console.error("tests/" + f + ":1: missing security suite registration");
      return 1;
    }
  }
  for (const [name, list] of Object.entries(suites)) console.log(name, list.join(", ") || "coverage pending");
  const offline = [...all].filter(n => !n.endsWith("Engine") && n !== "SecurityFuzz" && !n.endsWith(".mjs"));
  for (const [exe, args] of [
    [process.execPath, ["--test", "tools/security-audit.test.mjs"]],
    ["lune", ["run", "tools/sim/run_specs.luau", "--dom", ...offline.map(n => n + ".spec")]]
  ]) {
    const r = spawnSync(exe, args, { stdio: "inherit" });
    if (r.error) console.error(r.error.message);
    if (r.status !== 0) return 1;
  }
  return 0;
}
if (resolve(process.argv[1]) === fileURLToPath(import.meta.url)) process.exitCode = main();
