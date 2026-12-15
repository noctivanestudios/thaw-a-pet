// Zone contention model for 16-player servers (GAME_SPEC rev 112, R1 crowd slots; SRV-01-AC3;
// `docs/notes/PLAYERS-16.md`). Run: node tools/sim/crowd_sim.mjs [--seeds N] [--check]
// Tests: node --test tools/sim/crowd_sim.test.mjs
//
// The economy model (economy_model.mjs simulateServer) shares a zone's prizes first come but rerolls a
// cracked slot at once and has no walking between blocks, so it cannot show crowding. This model is the
// worst case it leaves out: N players farming ONE zone at the same time (a fresh server or a party all in
// Birch), on the zone's slot count (EconomyData.blocksPerZone plus the rev 112 crowd slots,
// IceSpawnLogic.slotsFor), class weights and caps (EconomyData.json), the live respawn (Systems/Ice
// RESPAWN) and walking at Speed 16 between blocks spread over the zone.
//
// Assumptions (stated, not measured; the same for every crowd, so the crowds compare):
// - A player walks to the nearest standing block it can thaw that nobody has reserved (R5: a block is
//   reserved from the first touch until it cracks). Arriving to find it reserved or cracked is a lost
//   race: it picks again from where it stands. With no free thawable block it waits a second and looks
//   again (starved time).
// - Times per block: AIM s to tap, class seconds x TRACE_FACTOR of tracing (a real hand is slower than
//   the class time, §9 "3-8 s of tracing" for a Birch Small), CATCH s of chase and REVEAL s of card.
// - A cracked slot refills `respawn` s later with a new class roll (spawn weight among the classes below
//   their cap in the zone) at a random spot over the zone's depth band (IceSpawnLogic DEPTH_T0..T1) and
//   width (SIDE_MARGIN). Spacing gaps, props and paths are ignored.
// - Steady play: players join over the first JOIN_SPREAD s at the zone entry and WARM s are discarded
//   before measuring. The FTUE rush: fresh players (Small only) join over JOIN_SPREAD s into a freshly
//   filled zone; measured is the time from joining to the first tap on a block (the walk from the pen to
//   the zone entry is not in it; §9).

import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { mulberry32 } from "./economy_model.mjs";

export const AIM = 1.5;
export const TRACE_FACTOR = 1.7;
export const CATCH = 5;
export const REVEAL = 1.5;
export const WALK = 16;
export const JOIN_SPREAD = 20;
export const WARM = 120;
export const WAIT = 1;

// Thawable classes per profile (R18 in zone 1: the Pocket Heater thaws Small; the Heat Gun adds Medium;
// a geared player adds Large).
export const PROFILES = {
	fresh: ["small"],
	geared: ["small", "medium"],
	strong: ["small", "medium", "large"],
};

function readLuauNumber(root, file, re) {
	const m = readFileSync(join(root, file), "utf8").match(re);
	if (!m) throw new Error(`cannot read ${re} from ${file}`);
	return Number(m[1]);
}

// The zone's geometry and spawn rules from the files the game reads (no second copy of a number).
export function loadZone(root, zoneId = "birch") {
	const D = JSON.parse(readFileSync(join(root, "src/shared/Config/EconomyData.json"), "utf8"));
	const zone = D.zones.find((z) => z.id === zoneId);
	if (!zone) throw new Error(`no zone ${zoneId}`);
	const caps = {};
	const weights = {};
	const seconds = {};
	for (const c of D.classes) {
		weights[c.id] = c.spawnWeight;
		caps[c.id] = zone.spawnCaps?.[c.id] ?? c.spawnCap ?? Infinity;
		seconds[c.id] = c.seconds;
	}
	const spawn = "src/shared/Logic/IceSpawnLogic.luau";
	return {
		id: zoneId,
		blocks: D.blocksPerZone,
		crowdFrom: readLuauNumber(root, spawn, /IceSpawnLogic\.CROWD_FROM = (\d+)/),
		crowdExtra: readLuauNumber(root, spawn, /IceSpawnLogic\.CROWD_EXTRA = (\d+)/),
		respawn: readLuauNumber(root, "src/server/Systems/Ice.luau", /Ice\.RESPAWN = ([\d.]+)/),
		width: readLuauNumber(root, "src/shared/Config/Biomes.luau", /Biomes\.ZONE_WIDTH = ([\d.]+)/),
		length: readLuauNumber(root, "src/shared/Config/Biomes.luau", /Biomes\.ZONE_LENGTH = ([\d.]+)/),
		sideMargin: readLuauNumber(root, spawn, /IceSpawnLogic\.SIDE_MARGIN = ([\d.]+)/),
		t0: readLuauNumber(root, spawn, /IceSpawnLogic\.DEPTH_T0 = ([\d.]+)/),
		t1: readLuauNumber(root, spawn, /IceSpawnLogic\.DEPTH_T1 = ([\d.]+)/),
		weights,
		caps,
		seconds,
	};
}

// IceSpawnLogic.slotsFor: the zone's slots with `players` in it (rev 112 crowd slots).
export function slotsFor(Z, players) {
	return Z.blocks + Math.min(Math.max(Math.floor(players) - Z.crowdFrom, 0), Z.crowdExtra);
}

function rollClass(Z, counts, rng) {
	let total = 0;
	for (const id in Z.weights) if ((counts[id] ?? 0) < Z.caps[id]) total += Z.weights[id];
	let r = rng() * total;
	for (const id in Z.weights) {
		if ((counts[id] ?? 0) >= Z.caps[id]) continue;
		r -= Z.weights[id];
		if (r < 0) return id;
	}
	return "small";
}

function spot(Z, rng) {
	const half = Z.width / 2 - Z.sideMargin;
	return { x: (rng() * 2 - 1) * half, z: (Z.t0 + rng() * (Z.t1 - Z.t0)) * Z.length };
}

// One run: `players` farming zone Z. `blocks` (default: the shipped rule for that crowd) slots, `respawn`
// s, `seconds` measured after `warm` s. `mix`: profile names cycled over the players.
export function simulateZone(Z, opts) {
	const { players, respawn = Z.respawn, seconds = 1200, seed = 1, mix = ["geared"], warm = WARM } = opts;
	const blocks = opts.blocks ?? slotsFor(Z, players);
	const rng = mulberry32(seed);
	const counts = {};
	const slots = [];
	for (let i = 0; i < blocks; i++) {
		const cls = rollClass(Z, counts, rng);
		counts[cls] = (counts[cls] ?? 0) + 1;
		slots.push({ cls, pos: spot(Z, rng), by: null, refillAt: 0, standing: true });
	}
	const end = warm + seconds;
	const ps = [];
	for (let i = 0; i < players; i++) {
		// `newcomerAt`: the last player is a fresh one who joins then (a new player arriving in a busy zone)
		const newcomer = opts.newcomerAt !== undefined && i === players - 1;
		const join = newcomer ? opts.newcomerAt : rng() * JOIN_SPREAD;
		ps.push({
			classes: newcomer ? PROFILES.fresh : PROFILES[mix[i % mix.length]],
			pos: { x: 0, z: 0 },
			join,
			t: join,
			state: "pick",
			target: null,
			firstTap: null,
			cracked: 0,
			walk: 0,
			lost: 0,
			starved: 0,
		});
	}
	const inWindow = (t) => t >= warm && t < end;
	const measured = (t0, t1) => Math.max(0, Math.min(t1, end) - Math.max(t0, warm));
	const refill = (now) => {
		for (const s of slots) {
			if (!s.standing && s.refillAt <= now) {
				const cls = rollClass(Z, counts, rng);
				counts[cls] = (counts[cls] ?? 0) + 1;
				s.cls = cls;
				s.pos = spot(Z, rng);
				s.by = null;
				s.standing = true;
			}
		}
	};
	for (;;) {
		let p = null;
		for (const q of ps) if (!p || q.t < p.t) p = q;
		if (!p || p.t >= end) break;
		const now = p.t;
		refill(now);
		if (p.state === "pick") {
			let best = null;
			let bestD = Infinity;
			for (const s of slots) {
				if (!s.standing || s.by || !p.classes.includes(s.cls)) continue;
				const d = Math.hypot(s.pos.x - p.pos.x, s.pos.z - p.pos.z);
				if (d < bestD) {
					best = s;
					bestD = d;
				}
			}
			if (!best) {
				p.starved += measured(now, now + WAIT);
				p.t = now + WAIT;
				continue;
			}
			const walkT = bestD / WALK + AIM;
			p.walk += measured(now, now + walkT);
			p.target = best;
			p.pos = { ...best.pos };
			p.state = "arrive";
			p.t = now + walkT;
		} else if (p.state === "arrive") {
			const s = p.target;
			if (!s.standing || s.by) {
				if (inWindow(now)) p.lost += 1;
				p.state = "pick";
				continue;
			}
			s.by = p;
			if (p.firstTap === null) p.firstTap = now - p.join;
			p.state = "crack";
			p.t = now + Z.seconds[s.cls] * TRACE_FACTOR;
		} else if (p.state === "crack") {
			const s = p.target;
			s.standing = false;
			s.by = null;
			s.refillAt = now + respawn;
			counts[s.cls] -= 1;
			if (inWindow(now)) p.cracked += 1;
			p.target = null;
			p.state = "pick";
			p.t = now + CATCH + REVEAL;
		}
	}
	const minutes = seconds / 60;
	const cracked = ps.reduce((a, q) => a + q.cracked, 0);
	return {
		blocks,
		perPlayerMin: cracked / players / minutes,
		minPlayerMin: Math.min(...ps.map((q) => q.cracked / minutes)),
		walkShare: ps.reduce((a, q) => a + q.walk, 0) / (players * seconds),
		starvedShare: ps.reduce((a, q) => a + q.starved, 0) / (players * seconds),
		lostPerBlock: cracked ? ps.reduce((a, q) => a + q.lost, 0) / cracked : 0,
		firstTaps: (opts.newcomerAt !== undefined ? ps.slice(-1) : ps).map((q) => (q.firstTap === null ? Infinity : q.firstTap)),
	};
}

const median = (xs) => {
	const s = [...xs].sort((a, b) => a - b);
	return s.length ? s[Math.floor((s.length - 1) / 2)] : NaN;
};

// Mean of the steady metrics over `seeds` runs; the FTUE rush pools every player's first tap.
export function crowd(Z, opts, seeds = 40) {
	const acc = { perPlayerMin: 0, minPlayerMin: 0, walkShare: 0, starvedShare: 0, lostPerBlock: 0 };
	const taps = [];
	let blocks = 0;
	for (let i = 0; i < seeds; i++) {
		const r = simulateZone(Z, { ...opts, seed: 1000 + i * 7919 });
		for (const k in acc) acc[k] += r[k] / seeds;
		taps.push(...r.firstTaps);
		blocks = r.blocks;
	}
	const sorted = taps.sort((a, b) => a - b);
	return { ...acc, blocks, tapMedian: median(sorted), tapP90: sorted[Math.floor(0.9 * (sorted.length - 1))], tapMax: sorted[sorted.length - 1] };
}

// The rev 112 gates, against a 10-player crowd on rev 106's 30 slots and 6 s respawn. Steady: with the
// shipped slots and respawn, 16 players in one zone keep at least FLOOR of the per-player block rate,
// for the Heat Gun and the mixed crowd. Newcomer (§9 first minute): a fresh player joining a zone where
// the others farm (Heat Gun) reaches its first tap with a median at most NEWCOMER_SLACK s later.
// The FTUE rush (every player fresh and joining at once) is reported, not gated: the guide sends every
// fresh player to the same nearest block, which already costs 10 players a median of 15 s.
export const REFERENCE = { players: 10, blocks: 30, respawn: 6 };
export const FLOOR = 0.95;
export const NEWCOMER = { mix: ["geared"], newcomerAt: WARM, seconds: 300 };
export const NEWCOMER_SLACK = 1;
export const RUSH = { warm: 0, seconds: 120, mix: ["fresh"] };
export const MIXES = { geared: ["geared"], mixed: ["fresh", "geared", "strong"] };

export function check(Z, seeds = 40) {
	const rows = [];
	let ok = true;
	for (const [name, mix] of Object.entries(MIXES)) {
		const ref = crowd(Z, { ...REFERENCE, mix }, seeds).perPlayerMin;
		const at16 = crowd(Z, { players: 16, mix }, seeds).perPlayerMin;
		const pass = at16 >= FLOOR * ref;
		ok &&= pass;
		rows.push({ name: `${name} block rate`, ref, at16, pass, unit: "blocks/player-min" });
	}
	const ref = crowd(Z, { ...REFERENCE, ...NEWCOMER }, seeds * 4).tapMedian;
	const at16 = crowd(Z, { players: 16, ...NEWCOMER }, seeds * 4).tapMedian;
	const pass = at16 <= ref + NEWCOMER_SLACK;
	ok &&= pass;
	rows.push({ name: "newcomer first tap median", ref, at16, pass, unit: "s" });
	return { ok, rows };
}

function main() {
	const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
	const args = process.argv.slice(2);
	const seedsArg = args.indexOf("--seeds");
	const seeds = seedsArg >= 0 ? Number(args[seedsArg + 1]) : 40;
	const Z = loadZone(root, "birch");
	const f2 = (x) => x.toFixed(2);
	const f1 = (x) => (Number.isFinite(x) ? x.toFixed(1) : "never");
	const pc = (x) => `${(x * 100).toFixed(1)} %`;
	const crowds = [1, 8, 10, 16, 20];
	console.log(`# Zone contention (Birch, ${seeds} seeds, all players in one zone)`);
	console.log(
		`Shipped: ${Z.blocks} slots + 1 per player above ${Z.crowdFrom} in the zone (at most +${Z.crowdExtra}), respawn ${Z.respawn} s. ` +
			`Reference (rev 106): ${REFERENCE.blocks} slots, ${REFERENCE.respawn} s.`,
	);
	console.log("");
	console.log("## Steady play (20 min after 2 min warm-up)");
	console.log("");
	console.log("| Crowd | Players | Rule | Slots | Blocks / player-min | Lowest player | Walk share | Starved share | Lost races / block |");
	console.log("|---|---|---|---|---|---|---|---|---|");
	for (const [name, mix] of Object.entries(MIXES)) {
		for (const [rule, extra] of [["rev 106", { blocks: REFERENCE.blocks, respawn: REFERENCE.respawn }], ["rev 112", {}]]) {
			for (const n of crowds) {
				const r = crowd(Z, { players: n, mix, ...extra }, seeds);
				console.log(`| ${name} | ${n} | ${rule} | ${r.blocks} | ${f2(r.perPlayerMin)} | ${f2(r.minPlayerMin)} | ${pc(r.walkShare)} | ${pc(r.starvedShare)} | ${f2(r.lostPerBlock)} |`);
			}
		}
	}
	console.log("");
	console.log(`## Newcomer (one fresh player joins a zone the others farm with the Heat Gun; ${seeds * 4} seeds)`);
	console.log("");
	console.log("| Players | Rule | Slots | First tap median s | P90 s | Slowest s |");
	console.log("|---|---|---|---|---|---|");
	for (const [rule, extra] of [["rev 106", { blocks: REFERENCE.blocks, respawn: REFERENCE.respawn }], ["rev 112", {}]]) {
		for (const n of crowds) {
			const r = crowd(Z, { players: n, ...NEWCOMER, ...extra }, seeds * 4);
			console.log(`| ${n} | ${rule} | ${r.blocks} | ${f1(r.tapMedian)} | ${f1(r.tapP90)} | ${f1(r.tapMax)} |`);
		}
	}
	console.log("");
	console.log("## FTUE rush (every player fresh, Small only, joining at once into a freshly filled zone; reported, not gated)");
	console.log("");
	console.log("| Players | Rule | Slots | First tap median s | P90 s | Slowest s |");
	console.log("|---|---|---|---|---|---|");
	for (const [rule, extra] of [["rev 106", { blocks: REFERENCE.blocks, respawn: REFERENCE.respawn }], ["rev 112", {}]]) {
		for (const n of crowds) {
			const r = crowd(Z, { players: n, ...RUSH, ...extra }, seeds);
			console.log(`| ${n} | ${rule} | ${r.blocks} | ${f1(r.tapMedian)} | ${f1(r.tapP90)} | ${f1(r.tapMax)} |`);
		}
	}
	if (args.includes("--check")) {
		const c = check(Z, seeds);
		console.log("");
		for (const r of c.rows) {
			console.log(`- ${r.name}: 16 players ${f2(r.at16)} vs 10 players on rev 106 ${f2(r.ref)} ${r.unit} ${r.pass ? "PASS" : "FAIL"}`);
		}
		console.log(c.ok ? "check PASSED" : "check FAILED");
		if (!c.ok) process.exitCode = 1;
	}
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) main();
