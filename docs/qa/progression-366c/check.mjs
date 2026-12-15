// From the repository root. Compares the offline economic model to real shared modules.
import assert from "node:assert/strict";
import {execFileSync} from "node:child_process";
import {catchFactor, collectorAccrue, contactSeconds, levelPrice, loadData, petIncome, readGeometry, zoneRing} from "../../../tools/sim/economy_model.mjs";
import {readCatalog} from "../../../tools/sim/petmeta_catalog.mjs";
const raw = execFileSync("lune", ["run", "docs/qa/progression-366c/production.luau"], {maxBuffer: 4 * 1024 * 1024});
const live = JSON.parse(raw.toString());
const d = loadData(process.cwd());
const geo = readGeometry(process.cwd());
const cat = readCatalog(process.cwd());
const prices = {
	heater: d.heaters.slice(1).map(h => h.price),
	slot: d.slots.prices, follow: d.follow.prices, bestiary: d.bestiary.research,
	cooling: d.tool.prices, capacity: d.tool.prices,
};
for (const key of ["net", "boots", "beam"]) {
	prices[key] = Array.from({length: d[key].maxLevel}, (_, i) => levelPrice(d[key], i));
}
assert.deepEqual(live.prices, prices);
const sum = list => list.reduce((a,b)=>a+b,0);
const total = list => list.reduce((a,b)=>a+BigInt(b),0n).toString();
for (const [key, arr] of Object.entries(prices)) console.log("Upgrade",key,arr.length, "total",total(arr),"last",arr.at(-1));
console.log("Net 20 step", prices.net[19], "total to 20", sum(prices.net.slice(0,20)), "Speed 31 total",sum(prices.boots.slice(0,31)));
const close = (actual, expected, info) => assert.ok(Math.abs(actual - expected) < 1e-10 * Math.max(1, Math.abs(expected)), info);
let rings = 0;
for (const z of d.zones) {
	const mid = sum(d.rarities[0].catch)/2;
	for (let s = 0; s <= d.boots.maxLevel; s++) {
		const previous = new Map();
		for (let n = 0; n <= d.net.maxLevel; n++) {
			for (const boost of [1,2.4]) {
				const value = contactSeconds(d, zoneRing(d,z,mid)*catchFactor(d,z,s,n)/boost);
				const actual = live.ring[rings++];
				const info = [z.id,s,n,boost].join("/");
				close(actual,value,info);
				assert.ok(actual > 1 && actual < (previous.get(boost) ?? Infinity), info);
				previous.set(boost, actual);
			}
		}
	}
}
assert.equal(rings,live.ring.length);
let incomes=0;
assert.equal(cat.species.length, Object.keys(live.income).length);
for (const sp of cat.species) {
	const z = d.zones.find(v=>v.id===sp.biome);
	let n=0;
	for (let star=1;star<=d.evolution.maxStar;star++) for (const factor of d.spark.factors) {
		const value=petIncome(d,z,sp.rarity,"normal",factor,1,false,sp)*d.evolution.incomePerStar**(star-1);
		close(live.income[sp.id][n++],value,sp.id);
		incomes++;
	}
}
console.log("Equivalent models", rings, "common runner contacts,", incomes, "income values");
console.log("Forge | Speed | Net | walk | radius | ordinary contact | stacked contact");
for (const row of live.gear) console.log(row.map(v=>+v.toFixed(5)).join(" "));
console.log("Pet | stars | Spark index | copies | stacked | multiplier | Coins/s | cap seconds | numerical cap binds");
for (const row of live.high) {
	const [id,stars,grade,count,full,mult,ips,seconds,binds] = row;
	if (full) assert.equal(mult,geo.incomeCap);
	const sp = cat.species.find(v=>v.id===id);
	const zone = d.zones.find(z=>z.id===sp.biome);
	const raw = petIncome(d,zone,sp.rarity,"normal",d.spark.factors[grade-1],1,false,sp);
	close(ips,raw*d.evolution.incomePerStar**(stars-1)*count*mult,id);
	let stored = 0;
	for (let tick=0; tick<geo.capSeconds; tick++) stored=collectorAccrue(stored,ips,1,geo.capSeconds);
	close(seconds,stored/ips,id);
	assert.equal(binds,stored===geo.maxCoins);
	console.log(row.map(v=>typeof v==="number"?+v.toFixed(5):v).join(" "));
}
