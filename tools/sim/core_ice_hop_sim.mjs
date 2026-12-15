// Core Ice server hopping (spec rev 156, R12, COR-03-AC4): rewards per hour for a player who stays in
// one server against players who hop between servers to reach more rises, with and without the
// per-account cooldown (Logic/CoreIceLogic.ready: a reward needs its event's rise >= COOLDOWN - GRACE
// after the account's last rewarded rise, os.time, saved in the profile).
//
//   node tools/sim/core_ice_hop_sim.mjs [--hours 10] [--servers 60] [--seed 156] [--check]
//
// The clock (FIRST, EVERY) and the cooldown (COOLDOWN, GRACE) are read from Logic/CoreIceLogic.luau.
// Assumptions: a hop (leave, teleport, load, walk to the crater) takes HOP seconds; a player must be
// in the court at the rise and stays EVENT seconds to the crack (the reward); public servers started at
// uniformly random times (so their rises are uniformly phased); a fresh server's clock starts when the
// hopper arrives. Strategies:
//   stay    - one server, every rise
//   hop     - after each reward, the earliest rise of any server it can still reach (and, with the
//             cooldown, that would pay: a smart hopper never wastes a trip)
//   fresh   - a new server per event (its first rise FIRST s after the start; with the cooldown it
//             starts the server so that rise is the first that would pay)
//   blind   - hop as `hop` but to the earliest reachable rise whether it would pay or not (a hopper who
//             does not know the cooldown: refused events cost it the trip and the event)
// --check exits 1 when any strategy beats `stay` by more than the clock-skew bound 3600/(COOLDOWN-GRACE)
// rewards per hour with the cooldown on.

import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { STRENGTH, lengthOf } from "./great_ice_sim.mjs";

const SRC = readFileSync(new URL("../../src/shared/Logic/CoreIceLogic.luau", import.meta.url), "utf8");
const num = (name) => {
	const m = SRC.match(new RegExp(`CoreIceLogic\\.${name} = ([0-9.]+)`));
	if (!m) throw new Error(`CoreIceLogic.${name} not found`);
	return Number(m[1]);
};
export const CLOCK = { first: num("FIRST"), every: num("EVERY"), cooldown: num("COOLDOWN"), grace: num("GRACE") };

const HOP = 45; // s: leave, teleport, load and reach the crater (assumption, a fast device)
// s: the rise to the crack, economy_sim's CORE_EVENT: great_ice_sim's line model of a solo Core Ice on
// CoreIceLogic.STRENGTH, median (rev 156b; was 90 s, an assumption; ECO close 2026-12-09)
const EVENT = Math.round(lengthOf(STRENGTH.core, 1).median);

function mulberry32(a) {
	return () => {
		a |= 0;
		a = (a + 0x6d2b79f5) | 0;
		let t = Math.imul(a ^ (a >>> 15), 1 | a);
		t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
		return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
	};
}

// CoreIceLogic.ready: the account's last rewarded rise against this event's rise.
export function ready(last, rise, clock = CLOCK) {
	return !(last > 0) || rise - last >= clock.cooldown - clock.grace;
}

// The first rise of a server started at `start` that is >= t.
function nextRise(start, t, clock) {
	const first = start + clock.first;
	if (t <= first) return first;
	return first + Math.ceil((t - first) / clock.every) * clock.every;
}

// Rewards per hour for one strategy over `hours`, given servers' start times.
export function run(strategy, { hours = 10, servers = 60, seed = 156, cooldown = true, clock = CLOCK, hop = HOP, event = EVENT } = {}) {
	const rng = mulberry32(seed);
	const T0 = 1_800_000_000; // os.time at the player's join
	const starts = Array.from({ length: servers }, () => T0 - Math.floor(rng() * 6 * 3600));
	const end = T0 + hours * 3600;
	const pays = (last, rise) => !cooldown || ready(last, rise, clock);
	let last = 0; // the profile stamp: the last rewarded rise
	let t = T0; // when the player is free to act (in the court of its current server)
	let rewards = 0;
	let hops = 0;
	let refused = 0;
	if (strategy === "stay") {
		const home = starts[0];
		for (;;) {
			const rise = nextRise(home, t, clock);
			if (rise + event > end) break;
			if (pays(last, rise)) {
				rewards += 1;
				last = rise;
			} else refused += 1;
			t = rise + event;
		}
	} else if (strategy === "hop" || strategy === "blind") {
		for (;;) {
			// the earliest rise it can reach (`hop`: among those that would pay)
			const earliest = t + hop;
			const need = strategy === "hop" && cooldown && last > 0 ? last + clock.cooldown - clock.grace : -Infinity;
			let best = Infinity;
			for (const st of starts) {
				const rise = nextRise(st, Math.max(earliest, need), clock);
				if (rise < best) best = rise;
			}
			if (best + event > end) break;
			hops += 1;
			if (pays(last, best)) {
				rewards += 1;
				last = best;
			} else refused += 1;
			t = best + event;
		}
	} else if (strategy === "fresh") {
		for (;;) {
			// a new server: its clock starts on arrival; the first rise FIRST s later
			let start = t + hop;
			if (cooldown && last > 0) start = Math.max(start, last + clock.cooldown - clock.grace - clock.first);
			const rise = start + clock.first;
			if (rise + event > end) break;
			hops += 1;
			if (pays(last, rise)) {
				rewards += 1;
				last = rise;
			} else refused += 1;
			t = rise + event;
		}
	} else throw new Error(`unknown strategy ${strategy}`);
	return { strategy, cooldown, perHour: rewards / hours, rewards, hops, refused, hoppingHours: (hops * hop) / 3600 };
}

export const STRATEGIES = ["stay", "hop", "blind", "fresh"];

export function table(opts = {}) {
	const rows = [];
	for (const s of STRATEGIES) rows.push({ off: run(s, { ...opts, cooldown: false }), on: run(s, { ...opts, cooldown: true }) });
	return rows;
}

// The gate: with the cooldown no strategy beats staying by more than the skew bound.
export function check(opts = {}) {
	const hours = opts.hours ?? 10;
	const stay = run("stay", { ...opts, cooldown: true }).perHour;
	const bound = 3600 / (CLOCK.cooldown - CLOCK.grace);
	const fails = [];
	for (const s of STRATEGIES) {
		const r = run(s, { ...opts, cooldown: true });
		if (r.perHour > bound + 1 / hours) fails.push(`${s} ${r.perHour.toFixed(2)}/h above the bound ${bound.toFixed(2)}/h`);
		if (r.perHour > stay + 1 / hours + (bound - 3600 / CLOCK.every)) fails.push(`${s} ${r.perHour.toFixed(2)}/h beats stay ${stay.toFixed(2)}/h`);
	}
	return { stay, bound, fails };
}

const isMain = process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1];
if (isMain) {
	const arg = (k, d) => {
		const i = process.argv.indexOf(k);
		return i >= 0 ? Number(process.argv[i + 1]) : d;
	};
	const opts = { hours: arg("--hours", 10), servers: arg("--servers", 60), seed: arg("--seed", 156) };
	console.log(`Core Ice hopping (rev 156): clock first ${CLOCK.first} s, every ${CLOCK.every} s; cooldown ${CLOCK.cooldown} s - grace ${CLOCK.grace} s; hop ${HOP} s, event ${EVENT} s; ${opts.servers} public servers, ${opts.hours} h.`);
	console.log("");
	console.log("| Strategy | Rewards/h, no cooldown | Rewards/h, cooldown | Refused (cooldown) | Hours spent hopping (cooldown) |");
	console.log("|---|---|---|---|---|");
	for (const { off, on } of table(opts)) {
		console.log(`| ${on.strategy} | ${off.perHour.toFixed(2)} | ${on.perHour.toFixed(2)} | ${on.refused} | ${on.hoppingHours.toFixed(2)} |`);
	}
	const c = check(opts);
	console.log("");
	console.log(`Bound with the cooldown: ${c.bound.toFixed(3)} rewards/h (3600 / (COOLDOWN - GRACE)); staying: ${c.stay.toFixed(2)}/h.`);
	if (process.argv.includes("--check")) {
		if (c.fails.length) {
			console.log(`FAIL: ${c.fails.join("; ")}`);
			process.exit(1);
		}
		console.log("PASS: no strategy beats staying with the cooldown on.");
	}
}
