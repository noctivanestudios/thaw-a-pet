// Tests for the zone contention model (tools/sim/crowd_sim.mjs; GAME_SPEC rev 112, SRV-01-AC3).
// Run: node --test tools/sim/crowd_sim.test.mjs
import { test } from "node:test";
import assert from "node:assert/strict";
import { fileURLToPath } from "node:url";
import { dirname, join } from "node:path";
import { check, crowd, loadZone, simulateZone, slotsFor } from "./crowd_sim.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const Z = loadZone(root, "birch");

test("the zone is read from the game's files (30 slots, 6 s respawn, Birch has no Titan or Core)", () => {
	assert.equal(Z.blocks, 30);
	assert.equal(Z.respawn, 6);
	assert.equal(Z.caps.titan, 0);
	assert.equal(Z.caps.core, 0);
	assert.equal(Z.width, 240);
	assert.equal(Z.length, 440);
});

test("crowd slots: 30 up to 10 players in a zone, one more per player above 10, at most 36", () => {
	assert.equal(slotsFor(Z, 0), 30);
	assert.equal(slotsFor(Z, 10), 30);
	assert.equal(slotsFor(Z, 11), 31);
	assert.equal(slotsFor(Z, 16), 36);
	assert.equal(slotsFor(Z, 20), 36);
	assert.equal(slotsFor(Z, 99), 36);
});

test("a run is deterministic per seed and uses the shipped slots for its crowd", () => {
	const a = simulateZone(Z, { players: 16, seed: 7, seconds: 300 });
	const b = simulateZone(Z, { players: 16, seed: 7, seconds: 300 });
	assert.deepEqual(a, b);
	assert.equal(a.blocks, 36);
	assert.equal(simulateZone(Z, { players: 10, seed: 7, seconds: 60 }).blocks, 30);
});

test("crowding costs: a 16-player zone on 30 slots walks more and races more than 10 players", () => {
	const ten = crowd(Z, { players: 10, blocks: 30, respawn: 6, mix: ["geared"] }, 12);
	const sixteen = crowd(Z, { players: 16, blocks: 30, respawn: 6, mix: ["geared"] }, 12);
	assert.ok(sixteen.perPlayerMin < ten.perPlayerMin);
	assert.ok(sixteen.walkShare > ten.walkShare);
	assert.ok(sixteen.lostPerBlock > ten.lostPerBlock);
});

test("rev 112 gate: 16 players keep 95 % of the 10-player block rate and newcomers start as fast", () => {
	const c = check(Z, 24);
	for (const r of c.rows) assert.ok(r.pass, `${r.name}: 16 players ${r.at16} vs ${r.ref} ${r.unit}`);
	assert.ok(c.ok);
});
