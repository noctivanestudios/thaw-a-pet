// Offline replay against the 531dc680 candidate. Only changes in-memory inputs.
// Run node docs/qa/progression-367d/curve.mjs [firstSeed] [count] [baseline|taper|candidate|equal|gentle|firm|pair]...
import assert from "node:assert/strict";
import { catchFactor, contactSeconds, loadData, metaOptions, overheatModel, readAlbumRules, readGeometry, readOverheatRates, simulate, zoneRing } from "../../../tools/sim/economy_model.mjs";
import { readCatalog } from "../../../tools/sim/petmeta_catalog.mjs";
import { CORE_ICE, CORE_WARMTH } from "../../../tools/sim/core_event_options.mjs";

const root = process.cwd();
const geo = readGeometry(root);
const catalog = readCatalog(root);
const rates = readOverheatRates(root);
const [first="14500", count="200", ...variants] = process.argv.slice(2);
const n = Number(count), seed = Number(first);
assert.ok(Number.isSafeInteger(n) && n>0 && Number.isSafeInteger(seed) && seed>=0);
const horizon=14*3600;
const profile = { coinMult:1, slots:0, thawSpeed:1 };
function median(list) {
	return list.slice().sort((a,b)=>a-b)[Math.floor((list.length-1)/2)];
}
function trial(name, combined) {
	const d = loadData(root);
	assert.equal(d.catch.softContactSeconds,3);
	d.catch.extraLeadByZone={grotto:0.65,polar:0.42,sanctum:0.42};
	if (name==="baseline" || name==="taper") {
		delete d.catch.extraLeadByZone;
		if (name==="baseline") d.catch.softContactSeconds=2;
	} else if (name==="equal") d.catch.extraLeadByZone.grotto=0.42;
	else if (name==="pair") {
		d.catch.extraLeadByZone.grotto=0.30;
		d.catch.extraLeadByZone.polar=0.30;
	}
	else if (name==="gentle") d.catch.extraLeadByZone.grotto=0.30;
	else if (name==="firm") d.catch.extraLeadByZone.grotto=0.20;
	else assert.equal(name,"candidate");
	const opts={
		meta:metaOptions(catalog),overheat:overheatModel(d,rates,"novice"),
		tools:true,achBoosts:true,stopAtZone:d.zones.length,
		...(combined ? {album:readAlbumRules(root),coreIce:CORE_ICE,coreWarmth:CORE_WARMTH,evolve:true,mergeSeconds:3} : {}),
	};
	const mid=(d.rarities[0].catch[0]+d.rarities[0].catch[1])/2;
	const rows=d.zones.map(()=>({times:[],gaps:[],contact:[],stacked:[],short:0,shortStack:0}));
	let net20=0;
	for (let i=seed;i<seed+n;i++) {
		const run=simulate(d,geo,i,profile,horizon,opts);
		let speed=0, net=0, previous, previousStack, last, zone=0;
		const longest=[];
		for (const p of run.purchases) {
			if (p.t>horizon) break;
			if (last) longest[last.zone-1]=Math.max(longest[last.zone-1]??0,p.t-last.t);
			last=p;
			if (p.kind==="boots") speed++;
			if (p.kind==="net" && ++net===20 && p.zone===5) net20++;
			if (p.sink!=="Zone") continue;
			assert.equal(++zone,p.zone-1);
			const z=d.zones[zone];
			const raw=zoneRing(d,z,mid)*catchFactor(d,z,speed,net);
			const row=rows[zone];
			const hold=contactSeconds(d,raw), boost=contactSeconds(d,raw/2.4);
			row.contact.push(hold);
			row.stacked.push(boost);
			if (hold<previous) row.short++;
			if (boost<previousStack) row.shortStack++;
			previous=hold;
			previousStack=boost;
		}
		longest.forEach((t,j)=>rows[j].gaps.push(t/60));
		rows.forEach((row,j)=>{
			const t=run.ev["zone"+(j+1)];
			row.times.push(t<=horizon?t/60:Infinity);
		});
	}
	console.log(name,combined?"combined":"ordinary","seeds",seed,seed+n-1,"Net20 in Forge",net20);
	for (let j=4;j<rows.length;j++) {
		const r=rows[j];
		assert.equal(r.contact.length,r.times.filter(Number.isFinite).length);
		assert.equal(r.short,r.shortStack);
		console.log(d.zones[j].id,median(r.times).toFixed(1),r.contact.length,j<7&&r.gaps.length?median(r.gaps).toFixed(1):"-",
			median(r.contact).toFixed(3),median(r.stacked).toFixed(3),r.short);
	}
}
console.log("entry | min | reached | max gap median (min) | contact | x2.4 | shorter");
for (const name of variants.length?variants:["baseline","taper","candidate"]) {
	for (const combined of [false,true]) trial(name,combined);
}
