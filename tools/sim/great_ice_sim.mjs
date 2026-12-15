// Great Ice timing and server-hopping sim (spec rev 147, the Heartwood's chapter-end event; rev 156:
// the event's length at the reference pace).
//
//   node tools/sim/great_ice_sim.mjs                 -> report (hopping, then the event's length)
//   node tools/sim/great_ice_sim.mjs --runs N        -> N players per hopping strategy (default 20000)
//   node tools/sim/great_ice_sim.mjs --events N      -> N events per length cell (default 400)
//   node tools/sim/great_ice_sim.mjs --w1 W          -> the length table with another Great Ice w1
//   node tools/sim/great_ice_sim.mjs --check         -> exit 1 unless the length gate holds (below)
//
// Part 1, hopping (rev 147). Does leaving a server to look for the Great Ice elsewhere pay? Compares
// the minutes of play a player needs per full reward when it stays in one server and when it hops,
// under the rev 147 timer and under a plain uniform timer (the rule rev 147 rejects). The model
// (minutes):
// - Every server runs its own Great Ice clock. It counts only while someone whose Heartwood is open
//   stands in the Heartwood; here the Heartwood is never empty (a busy endgame server), the case most
//   favourable to hopping. After a Great Ice ends (cracked or sunk) the next announcement comes after
//   GAP minutes of that clock; each server draws its own gaps (its own random stream, nothing shared or
//   shown). The announcement leads the rise by LEAD; the event then lasts DURATION.
// - A player is eligible for a full reward only when it has stood in this server's Heartwood for at
//   least PRESENCE minutes when the announcement fires (server memory: a rejoin starts from 0).
// - Joining a server and walking from the pen to the Heartwood costs HOP minutes (load + about
//   3,900 studs at 45-64 studs/s); the first join costs it too.
// - Strategies: stay (join once, stay); hop after each event (the player saw it end, so it knows this
//   server just reset); blind hop (leave every BLIND minutes without an event).
// - Daily cap (rev 147): at most CAP full rewards per UTC day; reported as minutes to the CAP-th reward.
//
// Part 2, the event's length (spec rev 156, owner 2026-12-09: the Great Ice gets Core Ice's equal-effort
// rule, every tracer at the reference pace, so its length follows its strength and no longer the
// players' kits). A line-level model of one event; the strengths are read from Config/GreatIce.luau and
// Logic/CoreIceLogic.luau (`STRENGTH`), the rules are EventIceLogic's:
// - Rev 196 starts at one worker regardless of attendance. Keep the initial line count throughout.
//   The work at full strength is w1 x effective workers^exp. A line's work is its
//   length's share of the block's. Sample a whole built layout (one of 128 per event from
//   lune run tools/sim/great_ice_probe.luau --samples) so layer and last-line waits are preserved.
// - One tracer per line (CoThawLogic: a line belongs to whoever last advanced it); a free tracer takes a
//   random free open line of the current layer and melts it at its hand's PACE (a fraction of the
//   closing pace, drawn per player) until it closes, then needs MOVE seconds (react, aim, warm-up) before
//   the next. A tracer with no free line waits. Players start ARRIVE seconds after the rise.
// - Twin Beam (a pass; owner 2026-12-09: it keeps applying on event ice): its owner's beam also melts
//   the same share of the next open line nobody else holds (TraceLogic `twin`, the spill), and that line
//   becomes its own (the lock), so it melts up to two lines at once while one is free.
// - Every WINDOW seconds from the first melt, update remaining work from the active hands'
//   accepted length in that interval. A burst carries on the same clock. The previous model
//   (legacyRise) is available for a paired comparison only.
// - Length = the rise to the crack. Beam = the seconds a player held its beam on its lines.
// The length gate (--check, rev 156): with no Twin Beam the median length of every typical group size
// (TYPICAL) stays within the designed 3-4 min (TARGET seconds).

import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";

const PRESENCE = 10;
const LEAD = 0.75;
const DURATION = 4;
const HOP = 2;
const BLIND = 12;
const CAP = 2;

export function mulberry32(seed) {
	let a = seed >>> 0;
	return () => {
		a = (a + 0x6d2b79f5) >>> 0;
		let t = a;
		t = Math.imul(t ^ (t >>> 15), t | 1);
		t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
		return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
	};
}

// Part 1: hopping ----------------------------------------------------------------------------------------

// Gap rules: rev 147 = 10 min + exponential (mean 50), at most 120 (memoryless after the minimum, so a
// server that has been quiet for a while is no more "due" than one that just reset); plain = uniform
// 45-75 (what a fixed-feeling timer would be).
const RULES = {
	"rev 147 (10 + Exp(50), max 120)": (rng) => Math.min(120, 10 - 50 * Math.log(1 - rng())),
	"plain uniform 45-75": (rng) => 45 + 30 * rng(),
};

// A server's announcement times from its start, far enough to cover any play window.
function serverEvents(gap, rng, until) {
	const out = [];
	let t = gap(rng); // a fresh server: the first gap from its start
	while (t < until) {
		out.push(t);
		t += LEAD + DURATION + gap(rng);
	}
	return out;
}

// A random server at a random moment of its life: [announcement times relative to the join].
function joinRandom(gap, rng) {
	const age = 600 + rng() * 600; // a server 10-20 h old: its phase is stationary
	return serverEvents(gap, rng, age + 24 * 60)
		.filter((t) => t > age)
		.map((t) => t - age);
}

// Minutes of play until the k-th full reward for one player and a strategy.
function play(strategy, gap, rng, k) {
	let clock = 0;
	let got = 0;
	const first = [];
	for (;;) {
		clock += HOP; // join + walk; presence counts from arrival
		const events = joinRandom(gap, rng).map((t) => t - HOP); // relative to arrival in the Heartwood
		let left = false;
		for (const ev of events) {
			if (strategy === "blind" && ev > BLIND) {
				clock += BLIND; // nothing happened: leave
				left = true;
				break;
			}
			if (ev < 0) continue; // fired while walking in: not eligible, not counted
			const eligible = ev >= PRESENCE;
			if (eligible) {
				got += 1;
				first.push(clock + ev + LEAD + DURATION);
				if (got >= k) return first;
			}
			if (strategy === "afterEvent") {
				clock += ev + LEAD + DURATION; // saw it end: leave for a fresh server
				left = true;
				break;
			}
		}
		if (!left) throw new Error("ran past the server's events");
	}
}

const mean = (v) => v.reduce((a, b) => a + b, 0) / v.length;
const pct = (v, p) => [...v].sort((a, b) => a - b)[Math.floor(p * (v.length - 1))];

export function hopTable(runs = 20000) {
	const rows = [];
	for (const [name, gap] of Object.entries(RULES)) {
		let stayRate;
		for (const strategy of ["stay", "afterEvent", "blind"]) {
			const rng = mulberry32(12345);
			const firsts = [];
			const caps = [];
			const per = [];
			for (let i = 0; i < runs; i++) {
				const times = play(strategy, gap, rng, 6);
				firsts.push(times[0]);
				caps.push(times[CAP - 1]);
				per.push(times[5] / 6);
			}
			const rate = mean(per);
			if (strategy === "stay") stayRate = rate;
			rows.push({ rule: name, strategy, firsts, caps, rate, vsStay: (rate - stayRate) / stayRate });
		}
	}
	return rows;
}

// Part 2: the event's length ---------------------------------------------------------------------------

// `<name>.STRENGTH = { w1 = 180, exp = 0.9, ... }` from a Luau source (the game's numbers).
function strengthFrom(path, name) {
	const src = readFileSync(new URL(path, import.meta.url), "utf8");
	const m = src.match(new RegExp(`${name}\\.STRENGTH\\s*=\\s*\\{([^}]*)\\}`));
	if (!m) throw new Error(`${name}.STRENGTH not found in ${path}`);
	const out = {};
	for (const [, k, v] of m[1].matchAll(/(\w+)\s*=\s*([0-9.]+)/g)) out[k] = Number(v);
	for (const k of ["w1", "exp", "plus", "lo", "hi", "layers"]) {
		if (!Number.isFinite(out[k])) throw new Error(`${name}.STRENGTH.${k} not found`);
	}
	return out;
}

function constant(path, key) {
	const src = readFileSync(new URL("../../src/shared/" + path + ".luau", import.meta.url), "utf8");
	const value = Number(src.match(new RegExp("\\." + key + "\\s*=\\s*([0-9.]+)"))?.[1]);
	if (!(value > 0)) throw new Error(`Missing ${path}.${key}`);
	return value;
}

const layouts = JSON.parse(readFileSync(new URL("./event_lines.json", import.meta.url), "utf8"));
const WINDOW = constant("Logic/EventPace", "WINDOW");
const WAIT_WINDOWS = constant("Logic/EventPace", "WAIT_WINDOWS");
const MIN_FRACTION = constant("Logic/EventPace", "MIN_FRACTION");

export const STRENGTH = {
	great: { kind: 'great', ...strengthFrom("../../src/shared/Config/GreatIce.luau", "GreatIce"), limit: constant("Config/GreatIce", "MAX_LIVE"), idle: constant("Config/GreatIce", "FADE") },
	core: { kind: 'core', ...strengthFrom("../../src/shared/Logic/CoreIceLogic.luau", "CoreIceLogic"), limit: constant("Logic/CoreIceLogic", "THAW_LIMIT"), idle: constant("Logic/CoreIceLogic", "FADE") },
};

// EventIceLogic's rules.
export const players = (n) => (Number.isFinite(n) ? Math.max(1, Math.floor(n)) : 1);
export const work = (n, s) => s.w1 * Math.pow(players(n), s.exp);
export const lines = (n, s) => Math.min(Math.max(players(n) + s.plus, s.lo), Math.max(s.lo, s.hi));

// The hands (assumptions; seconds). The solo Great Ice of rev 147's strength comes out within 1 % of the
// rev 147 model (every participant at the reference rate for 75 % of the time plus 2.5 s per phase).
export const HAND = {
	pace: [0.75, 0.95], // melt rate on a line, a fraction of the closing pace (a real hand trails the melt)
	move: [0.6, 1.4], // from a closed line to melting the next: react, aim, warm-up (R14's TRANSITION is 0.25)
	arrive: [0, 5], // start after the rise (they gathered in the 45 s lead)
	burst: 2.5, // a layer's burst: the shell chunks, then BURST_GRACE
	jitter: 0.06, // line length +- about its layer's mean (great_ice_probe --lengths)
	dt: 0.05, // the model's step
};

export const TARGET = [180, 240]; // the designed 3-4 min (GAME_SPEC R47)
export const TYPICAL = [1, 2, 3, 4]; // eligible players at the rise in a typical Heartwood (see the notes)

const lerp = ([a, b], u) => a + (b - a) * u;

// One event: n players (the first `twins` own Twin Beam) on a block of strength s. Returns its length,
// the lines per layer, the effective n at each layer start and each player's beam seconds.
export function eventRun({ s, n, twins = 0, seed = 1, hand = HAND, legacyRise = false, arrivals = [] }) {
	const rng = mulberry32(seed);
	const n0 = legacyRise ? players(n) : 1;
	const count = lines(n0, s);
	const bank = layouts[s.kind];
	const cube = legacyRise ? null : bank[seed % bank.length];
	if (!legacyRise && cube?.length !== s.layers * count) throw new Error("Regenerate the event layout samples");
	const layers = [];
	let total = 0;
	for (let i = 0; i < s.layers; i++) {
		const layer = [];
		for (let k = 0; k < count; k++) {
			const len = cube ? cube[i * count + k] / 1e6 : 1 + hand.jitter * (2 * rng() - 1);
			layer.push({ len, left: 1, holder: -1 });
			total += len;
		}
		layers.push(layer);
	}
	let perLen = work(n0, s) / total; // reference player-seconds per unit of line length
	const ps = [];
	for (let i = 0; i < players(n); i++) {
		ps.push({ id: i, pace: lerp(hand.pace, rng()), move: lerp(hand.move, rng()), ready: lerp(hand.arrive, rng()), twin: i < twins, main: null, spill: null, beam: 0, delta: 0 });
		if (arrivals[i] !== undefined) ps[i].ready = arrivals[i];
	}
	const ns = [n0];
	const dt = hand.dt;
	let t = 0;
	let first = null, since = null, workers = n0;
	const samples = [];
	let sampledLayer = 0, afterBurst = false;
	const sample = (open, phase) => {
		if (legacyRise || since === null || t - since < WINDOW - 1e-8) return;
		const advanced = phase !== sampledLayer;
		const limited = open < workers || advanced || afterBurst;
		sampledLayer = phase;
		afterBurst = advanced;
		let active = 0, waiting = 0;
		for (const p of ps) {
			const fraction = p.delta * perLen / (t - since);
			if (fraction >= MIN_FRACTION) {
				active++;
				p.credit = WAIT_WINDOWS;
			} else if (limited && t - since < 2 * WINDOW && p.credit > 0) {
				waiting++;
				p.credit--;
			} else {
				p.credit = 0;
			}
			p.delta = 0;
		}
		workers = Math.max(1, active, Math.min(workers, active + waiting));
		samples.push({ t, workers });
		perLen = work(workers, s) / total;
		since = t;
	};
	const result = (expired) => ({ seconds: t, lines: count, ns, beam: ps.map((p) => p.beam), first, samples, expired });
	for (let li = 0; li < layers.length; li++) {
		const layer = layers[li];
		let open = layer.length;
		for (const p of ps) p.melted = false;
		const close = (l) => {
			if (l.left > 0) return;
			l.left = 0;
			l.holder = -1;
			open -= 1;
		};
		while (open > 0) {
			t += dt;
			if (first === null ? t >= s.idle - 1e-8 : t - first >= s.limit - 1e-8) return result(true);
			sample(open, li);
			const start = Math.floor(rng() * ps.length); // no player always first
			for (let j = 0; j < ps.length; j++) {
				const p = ps[(start + j) % ps.length];
				if (t < p.ready || p.pace <= 0) continue;
				if (!p.main) {
					const free = layer.filter((l) => l.left > 0 && l.holder < 0);
					if (free.length === 0) continue;
					p.main = free[Math.floor(rng() * free.length)];
					p.main.holder = p.id;
				}
				if (p.twin) {
					// the spill: the next open line (layer order) nobody else holds
					const k0 = layer.indexOf(p.main);
					let spill = null;
					for (let step = 1; step < layer.length; step++) {
						const o = layer[(k0 + step) % layer.length];
						if (o.left > 0 && (o.holder < 0 || o.holder === p.id)) {
							spill = o;
							break;
						}
					}
					if (p.spill && p.spill !== spill && p.spill.holder === p.id) p.spill.holder = -1;
					p.spill = spill;
					if (spill) spill.holder = p.id;
				}
				const step = (p.pace * dt) / (p.main.len * perLen); // the share of its line one step melts
				p.beam += dt;
				p.melted = true;
				if (first === null) first = since = t;
				p.delta += Math.min(step, p.main.left) * p.main.len;
				p.main.left -= step;
				if (p.spill) {
					p.delta += Math.min(step, p.spill.left) * p.spill.len;
					p.spill.left -= step; // the same share of the spill line
					if (p.spill.left <= 0) {
						close(p.spill);
						p.spill = null;
					}
				}
				if (p.main.left <= 0) {
					close(p.main);
					p.main = null;
					if (p.spill) {
						p.spill.holder = -1;
						p.spill = null;
					}
					p.ready = t + p.move;
				}
			}
		}
		if (li < layers.length - 1) {
			if (legacyRise) {
				workers = Math.max(1, ps.filter((p) => p.melted).length);
				perLen = work(workers, s) / total;
			}
			const end = t + hand.burst;
			while (t < end) {
				t = Math.min(end, t + dt);
				if (t - first >= s.limit - 1e-8) return result(true);
				sample(count, li + 1);
			}
			ns.push(workers);
			for (const p of ps) {
				p.main = null;
				p.spill = null;
				p.ready = Math.max(p.ready, t);
			}
		}
	}
	return result(false);
}

// Many events of one cell: the length's median, P10 and P90 and the mean beam per player.
export function lengthOf(s, n, { twins = 0, events = 400, seed = 156, hand = HAND, legacyRise = false } = {}) {
	const secs = [];
	const beams = [];
	for (let i = 0; i < events; i++) {
		const r = eventRun({ s, n, twins, seed: seed * 100003 + n * 1009 + twins * 17 + i, hand, legacyRise });
		secs.push(r.expired ? Infinity : r.seconds);
		beams.push(mean(r.beam));
	}
	return { median: pct(secs, 0.5), p10: pct(secs, 0.1), p90: pct(secs, 0.9), beam: mean(beams), lines: lines(legacyRise ? n : 1, s) };
}

export const NS = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 16];

// The gate: the median length of every typical group (no Twin Beam) within TARGET.
export function check({ s = STRENGTH.great, events = 400 } = {}) {
	const fails = [];
	const rows = [];
	for (const n of TYPICAL) {
		const r = lengthOf(s, n, { events });
		rows.push({ n, ...r });
		if (r.median < TARGET[0] || r.median > TARGET[1]) fails.push(`n ${n}: median ${r.median.toFixed(0)} s outside ${TARGET[0]}-${TARGET[1]} s`);
	}
	return { rows, fails };
}

const isMain = process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1];
if (isMain) {
	const args = process.argv.slice(2);
	const arg = (k, d) => {
		const i = args.indexOf(k);
		return i >= 0 ? Number(args[i + 1]) : d;
	};
	const RUNS = arg("--runs", 20000);
	const EVENTS = arg("--events", 400);
	const great = { ...STRENGTH.great, w1: arg("--w1", STRENGTH.great.w1) };
	const out = [];
	const log = (l = "") => out.push(l);
	if (!args.includes("--check")) {
		log(`# Great Ice: stay or hop (spec rev 147), ${RUNS} players per strategy`);
		log("");
		log(`Presence ${PRESENCE} min before the announcement, lead ${LEAD * 60} s, event ${DURATION} min, hop ${HOP} min (join + walk), blind hop every ${BLIND} min, daily cap ${CAP}.`);
		log("");
		log("| Gap rule | Strategy | Minutes to 1st full reward (mean / median / P90) | Minutes per full reward over 6 rewards (mean) | Minutes to the daily cap (2nd reward, mean) | vs stay |");
		log("|---|---|---|---|---|---|");
		for (const r of hopTable(RUNS)) {
			const label = { stay: "stay", afterEvent: "hop after each event", blind: `blind hop every ${BLIND} min` }[r.strategy];
			log(`| ${r.rule} | ${label} | ${mean(r.firsts).toFixed(1)} / ${pct(r.firsts, 0.5).toFixed(1)} / ${pct(r.firsts, 0.9).toFixed(1)} | ${r.rate.toFixed(1)} | ${mean(r.caps).toFixed(1)} | ${r.strategy === "stay" ? "-" : `${(100 * r.vsStay).toFixed(0)} %`} |`);
		}
		log("");
		log('A positive "vs stay" means the strategy needs more minutes per reward than staying (hopping does not pay).');
		log("");
	}
	const h = HAND;
	log(`## The event's length at the reference pace (rev 196), ${EVENTS} events per cell`);
	log("");
	log(`Hands: pace ${h.pace[0]}-${h.pace[1]} of the closing pace, ${h.move[0]}-${h.move[1]} s between lines, start ${h.arrive[0]}-${h.arrive[1]} s after the rise, ${h.burst} s per burst, whole layouts sampled from IceLogic. Seconds from the rise to the crack: median (P10-P90). Beam: mean seconds per player.`);
	for (const [name, s] of [["Great Ice", great], ["Core Ice", STRENGTH.core]]) {
		log("");
		log(`### ${name}: ${s.w1} x n^${s.exp}, ${s.layers} layers of ${lines(1, s)} lines, starting solo, sampling every ${WINDOW} s`);
		log("");
		log("| n | Lines per layer | Work if all active (player-s) | Per player if all active (s) | Length, no Twin Beam | Beam per player | Length, 1 Twin Beam owner | Length, all Twin Beam |");
		log("|---|---|---|---|---|---|---|---|");
		for (const n of NS) {
			const none = lengthOf(s, n, { events: EVENTS });
			const one = lengthOf(s, n, { twins: 1, events: EVENTS });
			const all = n > 1 ? lengthOf(s, n, { twins: n, events: EVENTS }) : one;
			const cell = (r) => `${r.median.toFixed(0)} (${r.p10.toFixed(0)}-${r.p90.toFixed(0)})`;
			log(`| ${n} | ${none.lines} | ${work(n, s).toFixed(0)} | ${(work(n, s) / n).toFixed(0)} | ${cell(none)} | ${none.beam.toFixed(0)} | ${cell(one)} | ${cell(all)} |`);
		}
	}
	const c = check({ s: great, events: EVENTS });
	log("");
	log(`Gate (Great Ice, no Twin Beam): the median length for n = ${TYPICAL.join(", ")} within ${TARGET[0]}-${TARGET[1]} s: ${c.rows.map((r) => `n ${r.n} ${r.median.toFixed(0)} s`).join(", ")}.`);
	console.log(out.join("\n"));
	if (args.includes("--check")) {
		if (c.fails.length) {
			console.log(`FAIL: ${c.fails.join("; ")}`);
			process.exit(1);
		}
		console.log("PASS: every typical group's Great Ice lasts 3-4 min.");
	}
}
