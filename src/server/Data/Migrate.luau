--!strict
-- Profile migrations. `run` upgrades a stored table in place, step by step, to CURRENT. Stored data
-- newer than this server is refused (the player is asked to rejoin). `sanitize` repairs values that
-- must never be invalid (NaN coins, negative levels) and returns the repaired field names.

local Economy = require(game:GetService("ReplicatedStorage").Shared.Config.Economy)

local Provenance = require(script.Parent.PetProvenance)
local PetsConfig = require(game:GetService("ReplicatedStorage").Shared.Config.Pets)
local Template = require(script.Parent.Template)
local ItemSecurity = require(script.Parent.ItemSecurity)
local Mastery = require(game:GetService("ReplicatedStorage").Shared.Logic.SpeciesMastery)
local Biomes = require(game:GetService("ReplicatedStorage").Shared.Config.Biomes)
local SparkLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.SparkLogic)
local PetNameLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.PetNameLogic)
local TitleLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.TitleLogic)
local AchievementLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.AchievementLogic)
local StyleLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.StyleLogic)
local PlaceLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.PlaceLogic)
local ExhibitLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.ExhibitLogic)
local HuddleLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.HuddleLogic)
local PowerLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.PowerLogic)
local ToolStatsLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.ToolStatsLogic)
local PurchaseLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.PurchaseLogic)
local LoadoutLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.LoadoutLogic)
local HeartwoodLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.HeartwoodLogic)
local GreatIceLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.GreatIceLogic)
local Products = require(game:GetService("ReplicatedStorage").Shared.Products)
local VoucherLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.VoucherLogic)
local CoreIceLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.CoreIceLogic)
local Huddles = require(script.Parent.Parent.PetMeta.Huddles)
local Secrets = require(script.Parent.Parent.Secrets.Catalogue)

local Migrate = {}

Migrate.CURRENT = 7

-- Step n upgrades a version-n table to version n+1. Version 0 is any table without `version`
-- (an early pre-release shape: `coins` and a pets array keyed by number).
local STEPS: { [number]: (any) -> () } = {
	[0] = function(data: any)
		if type(data.pets) == "table" and #data.pets > 0 then
			local map = {}
			for i, rec in data.pets do
				if type(rec) == "table" and type(rec.sp) == "string" then
					local id = if type(rec.id) == "string" then rec.id else `legacy-{i}`
					rec.id = id
					map[id] = rec
				end
			end
			data.pets = map
		end
		data.version = 1
	end,
	-- v1 -> v2 (spec revision 3): heater tiers, boots and net, zones, pet variants and stars.
	[1] = function(data: any)
		data.heater = if type(data.heat) == "number" then data.heat else 1
		data.heat = nil
		data.zones = if type(data.biomes) == "table" then data.biomes else { birch = true } -- v1 saves: the only zone then
		data.biomes = nil
		-- v1 levels started at 1; v2 levels count purchases from 0 (§4)
		data.beam = if type(data.beam) == "number" then math.max(0, data.beam - 1) else 0
		data.boots = if type(data.boots) == "number" then data.boots else 0
		data.net = if type(data.net) == "number" then data.net else 0
		if type(data.pets) == "table" then
			for _, rec in data.pets do
				if type(rec) == "table" then
					if type(rec.va) ~= "string" then
						rec.va = if rec.sh == true then "golden" elseif rec.fr == true then "frost" else "normal"
					end
					rec.fr = nil
					rec.sh = nil
					if type(rec.stars) ~= "number" then
						rec.stars = 1
					end
				end
			end
		end
		if type(data.album) == "table" then
			local RENAME = { fr = "frost", sh = "golden" }
			for _, entry in data.album do
				if type(entry) == "table" and type(entry.v) == "table" then
					for old, new in RENAME do
						if entry.v[old] then
							entry.v[new] = true
							entry.v[old] = nil
						end
					end
				end
			end
		end
		data.version = 2
	end,
	-- v2 -> v3 (spec rev 60, R40 one place per pet): `followers` holds the old `follower` when that is
	-- an owned pet not on show (a pet saved as both stays on show and stops following); one follow
	-- slot; the `follower` key goes (Logic/PlaceLogic.migrateFollower)
	[2] = function(data: any)
		if type(data.pets) ~= "table" then
			data.pets = {}
		end
		PlaceLogic.migrateFollower(data)
		data.version = 3
	end,
	-- v3 -> v4 (spec rev 111, R28 achievements): done Field Notes become done zone achievements at tier 1
	-- (their Coins were paid: never again), open note counts carry over, `notes` and `noteCounts` go;
	-- titles are untouched (Logic/AchievementLogic.migrateNotes). Unknown ids and bad counts are left
	-- for sanitize; `style` comes from the template
	[3] = function(data: any)
		AchievementLogic.migrateNotes(data)
		data.version = 4
	end,
	-- v4 -> v5 (spec rev 156, R12): the Core Ice reward cooldown's stamp `coreIce = { rise = 0 }` (never
	-- rewarded under the cooldown: the first Core Ice after the update pays). A stored value that is not a
	-- table is replaced; a table is kept for sanitize (CoreIceLogic.sanitize).
	[4] = function(data: any)
		if type(data.coreIce) ~= "table" then
			data.coreIce = { rise = 0 }
		end
		data.version = 5
	end,
	-- All v5 earned boosts were already applied. Keep timers and completion marks.
	-- fill() creates independent maps. The receipt handler settles saved pending grants.
	[5] = function(data: any)
		for _, key in { "vouchers", "earnedItems", "voucherStats", "earnedStats", "unlocks", "voucherHolds" } do
			if type(data[key]) ~= "table" then
				data[key] = {}
			end
		end
		data.version = 6
	end,
	[6] = function(data: any)
		if type(data.sec) ~= "table" then
			data.sec = {}
		end
		if type(data.pets) == "table" then
			for _, rec in data.pets do
				if type(rec) == "table" then
					rec.pv = Provenance.get(rec)
				end
			end
		end
		data.version = 7
	end,
}

function Migrate.supported(data: any): (boolean, string?)
	local version = if type(data) == "table" then data.version else nil
	if version == nil then
		return true
	end
	-- NaN skips both the version check and the migration loop. Fractions and
	-- negative numbers cannot name a migration step.
	if type(version) ~= "number" or version < 0 or version % 1 ~= 0 then
		return false, "invalid profile version"
	end
	if version > Migrate.CURRENT then
		return false, `profile version {tostring(version)} is newer than {Migrate.CURRENT}`
	end
	return true
end

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in value do
		out[k] = copy(v)
	end
	return out
end

-- Adds every key the template has and the data lacks (nested), never overwriting stored values.
local function fill(data: any, template: any)
	for k, v in template do
		if data[k] == nil then
			data[k] = copy(v)
		elseif type(v) == "table" and type(data[k]) == "table" and next(v) ~= nil then
			fill(data[k], v)
		end
	end
end

-- Upgrades `data` in place to CURRENT and fills missing fields from the template, so the result
-- has every current field (GAME_SPEC §5).
function Migrate.run(data: any)
	assert(data.sec == nil or type(data.sec) == "table", "invalid security record")
	if type(data.sec) == "table" then
		assert(data.sec.tradeBlock == nil or type(data.sec.tradeBlock) == "table", "invalid trade block")
		assert(data.sec.hold == nil or type(data.sec.hold) == "boolean", "invalid hold")
	end
	local version = if type(data.version) == "number" then data.version else 0
	while version < Migrate.CURRENT do
		local step = STEPS[version]
		assert(step, `missing migration step {version}`)
		step(data)
		version += 1
		data.version = version
	end
	fill(data, Template)
end

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

Migrate.MAX_COINS = Economy.MAX_COINS

-- The exhibit of a loaded save (sanitize, after the pets repair): a table of canonical slot keys
-- ("1".."MAX_SLOTS") to owned pet ids, each pet on one slot (its lowest). Written in place (the
-- same table). Returns the repaired field names.
function Migrate.repairExhibit(data: any): { string }
	local repaired: { string } = {}
	if type(data.exhibit) ~= "table" then
		data.exhibit = {}
		table.insert(repaired, "exhibit")
		return repaired
	end
	local pets = if type(data.pets) == "table" then data.pets else {}
	local slots: { { slot: number, key: any, id: any } } = {}
	for key, id in data.exhibit do
		local slot = ExhibitLogic.slotFromKey(key)
		if not slot then
			table.insert(repaired, `exhibit[{tostring(key)}] not a slot`)
		elseif type(id) ~= "string" or type(pets[id]) ~= "table" then
			table.insert(repaired, `exhibit[{key}] not an owned pet`)
		else
			table.insert(slots, { slot = slot, key = key, id = id })
		end
	end
	table.sort(slots, function(a, b)
		return a.slot < b.slot
	end)
	local kept: { [string]: string } = {}
	local placed: { [string]: boolean } = {}
	for _, s in slots do
		if placed[s.id] then
			table.insert(repaired, `exhibit[{s.key}] duplicate`)
		else
			placed[s.id] = true
			kept[s.key] = s.id
		end
	end
	if #repaired > 0 then
		table.clear(data.exhibit)
		for key, id in kept do
			data.exhibit[key] = id
		end
	end
	return repaired
end

-- Shared by load and recovery of a trade committed by an older server.
function Migrate.repairPet(rec: any, id: string, repaired: { string })
	local VARIANTS = Economy.VARIANT_IDS
	rec.pv = Provenance.get(rec)
	local badSize = rec.sz ~= nil and (not finite(rec.sz) or rec.sz < 0.8 or rec.sz > 2.6)
	if
		badSize
		or not Provenance.valid(rec.pv)
		or not PetsConfig.byId[rec.sp]
		or (rec.va ~= nil and not VARIANTS[rec.va])
		or (rec.sk ~= nil and not SparkLogic.isGrade(rec.sk))
		or (rec.stars ~= nil and (not finite(rec.stars) or rec.stars % 1 ~= 0 or rec.stars < 1 or rec.stars > 5))
	then
		if not rec.fz then
			rec.fz = { r = "invalid", at = os.time() }
			table.insert(repaired, "pet.invalid")
		end
	end
	if rec.sz == nil or badSize then
		rec.sz = 1
		table.insert(repaired, "pet.size")
	end
	if not VARIANTS[rec.va] then
		rec.va = "normal"
		table.insert(repaired, `pets[{id}].va`)
	end
	if not finite(rec.stars) or rec.stars < 1 or rec.stars > 5 then
		rec.stars = 1
		table.insert(repaired, `pets[{id}].stars`)
	end
	rec.stars = math.floor(rec.stars)
end

function Migrate.sanitize(data: any, recovered: { string }?, purchaseIds: { string }?): { string }
	local repaired = {}
	if not finite(data.coins) or data.coins < 0 then
		data.coins = 0
		table.insert(repaired, "coins")
	elseif data.coins > Migrate.MAX_COINS or math.floor(data.coins) ~= data.coins then
		data.coins = math.min(math.floor(data.coins), Migrate.MAX_COINS)
		table.insert(repaired, "coins")
	end
	if type(data.collector) ~= "table" then
		data.collector = copy(Template.collector)
		table.insert(repaired, "collector")
	elseif not finite(data.collector.stored) or data.collector.stored < 0 then
		data.collector.stored = 0
		table.insert(repaired, "collector.stored")
	end
	-- heater tiers 1..12; Beam 0..20, Boots 0..48 (spec rev 100, read from EconomyData: a level saved
	-- under the old 0..30 track loads unchanged), Net 0..30 (§4)
	-- rev 106 (OVH-03-AC2): the tool rows Cooling, Overheat Limit, whole 0..7 (EconomyData.tool)
	local LEVELS: { [string]: { number } } = {
		heater = { 1, 12 },
		beam = { 0, 20 },
		boots = { 0, Economy.BOOTS_MAX },
		net = { 0, 30 },
		cooling = { 0, ToolStatsLogic.ROW_MAX },
		capacity = { 0, ToolStatsLogic.ROW_MAX },
	}
	for key: string, range in LEVELS do
		local v = data[key]
		if not finite(v) or v < range[1] or v > range[2] or math.floor(v) ~= v then
			data[key] = if finite(v) then math.clamp(math.floor(v), range[1], range[2]) else range[1]
			table.insert(repaired, key)
		end
	end
	if not finite(data.slotsBought) or data.slotsBought < 0 then
		data.slotsBought = 0
		table.insert(repaired, "slotsBought")
	end
	if type(data.zones) ~= "table" then
		data.zones = {}
	end
	data.zones[Biomes.starter.id] = true
	-- every known variant (EconomyData `variants`: normal, frost, golden, crystal and, rev 110, the
	-- comet-only starfall, rev 147 the Great Ice-only radiant; rev 122: visual only, so nothing to
	-- migrate); an unknown one is repaired to normal (so a server older than SCAR-06 turns radiant into
	-- normal: Radiant ships with or before the Great Ice)
	if type(data.pets) ~= "table" then
		data.pets = {}
		table.insert(repaired, "pets")
	end
	for id, rec in data.pets do
		if type(rec) ~= "table" or type(rec.sp) ~= "string" then
			data.pets[id] = nil
			table.insert(repaired, `pets[{id}]`)
			continue
		end
		Migrate.repairPet(rec, id, repaired)
		-- nickname (spec rev 50; additive, no version bump): a stored name that is no longer valid
		-- under PetNameLogic.sanitize is cleaned or dropped (the species name shows)
		local nk, fixed = PetNameLogic.repair(rec.nk)
		if fixed then
			rec.nk = nk
			table.insert(repaired, `pets[{id}].nk`)
		end
		-- rev 51 (owner): the season stamp is gone. A record saved with one loads as any other and
		-- loses the field (additive, no version bump, not a repair)
		rec.st = nil
	end
	-- ... and the album's stamp key ("s1"), so nothing counts it as a caught look
	if type(data.album) == "table" then
		for _, entry in data.album do
			if type(entry) == "table" and type(entry.v) == "table" then
				entry.v.s1 = nil
			end
		end
	end
	-- stats (Codex audit A3): a broken table is rebuilt from the template; the wallet and play-time
	-- counters are whole numbers >= 0, so Wallet.add and the 1 Hz income tick never raise on a
	-- malformed save (a raise after Coins moved left a coin-pack grant pending for a second credit).
	-- The title counters and maps are repaired below (TitleLogic.repairProfile)
	if type(data.stats) ~= "table" then
		data.stats = copy(Template.stats)
		table.insert(repaired, "stats")
	end
	for _, key in { "coinsEarned", "playSeconds" } do
		local v = data.stats[key]
		if v ~= nil and (not finite(v) or v < 0 or math.floor(v) ~= v) then
			data.stats[key] = if finite(v) and v > 0 then math.floor(v) else 0
			table.insert(repaired, `stats.{key}`)
		end
	end
	-- Spark (spec rev 39, §5; additive, no version bump): sk not a grade 1..9 -> C+, the album best
	-- filled from the owned pets, stats.byGrade cleaned (Logic/SparkLogic.repairProfile)
	for _, field in SparkLogic.repairProfile(data) do
		table.insert(repaired, field)
	end
	if Mastery.repair(data) then
		table.insert(repaired, "speciesRecords")
	end
	-- Titles (TTL-01, R23; additive, no version bump): title counters repaired and raised to their
	-- album and collection lower bounds, the titles table rebuilt when broken; an owned title is never
	-- removed (Logic/TitleLogic.repairProfile)
	for _, field in TitleLogic.repairProfile(data) do
		table.insert(repaired, field)
	end
	-- Achievements (ACH-01, R28, rev 111): unknown ids and title rows dropped, tiers clamped to the
	-- catalogue, counts only for open event tiers (below n), steps only for unfound chain secrets; never
	-- marks anything done (Logic/AchievementLogic.repair). Style: unknown or unowned looks and items
	-- dropped, a shown item only in its home slot (Logic/StyleLogic.repair). stats.dailyClaims a whole
	-- number >= 0 (Week of Thaws until spec rev 168; still clamped so a broken old value never errors)
	for _, field in AchievementLogic.repair(data, Secrets.byId) do
		table.insert(repaired, field)
	end
	for _, field in StyleLogic.repair(data) do
		table.insert(repaired, field)
	end
	local claims = data.stats.dailyClaims
	if claims ~= nil and (not finite(claims) or claims < 0 or math.floor(claims) ~= claims) then
		data.stats.dailyClaims = if finite(claims) and claims > 0 then math.floor(claims) else 0
		table.insert(repaired, "stats.dailyClaims")
	end
	-- exhibit (Codex audit A7): a container that is not a table becomes empty (a scalar used to kick
	-- the player on every join); only canonical slot keys "1".."MAX_SLOTS" (ExhibitLogic.slotFromKey)
	-- holding an owned pet's id stay, each pet once (its lowest slot). Before the followers repair,
	-- which reads the shown pets from it
	for _, field in Migrate.repairExhibit(data) do
		table.insert(repaired, field)
	end
	-- followers and follow slots (rev 60, R40): a whole number of slots 1..5; followers only owned pets
	-- that are not on show, each once, in their order, at most followSlots (Logic/PlaceLogic.repair)
	for _, field in PlaceLogic.repair(data) do
		table.insert(repaired, field)
	end
	-- settings: volumes 0..1, toggles boolean; a missing key is left for Reconcile (template default)
	if type(data.settings) ~= "table" then
		data.settings = {}
		table.insert(repaired, "settings")
	end
	local DEFAULTS: { [string]: any } =
		{ music = 0.6, sfx = 0.8, ui = 0.7, lowFx = false, tradeRequests = true, cameraShake = true }
	DEFAULTS.helpers = true -- ZON-07 (R31): Helpers on my blocks
	DEFAULTS.pinActive = true -- spec rev 133 (FOL-06): the Pets panel's Active on top
	for key, default in DEFAULTS do
		local v = data.settings[key]
		if v == nil then
			continue
		elseif type(default) == "number" then
			if not finite(v) or v < 0 or v > 1 then
				data.settings[key] = if finite(v) then math.clamp(v, 0, 1) else default
				table.insert(repaired, `settings.{key}`)
			end
		elseif type(v) ~= "boolean" then
			data.settings[key] = default
			table.insert(repaired, `settings.{key}`)
		end
	end
	-- OVH-02 (R43, §5): the power mode; an unknown one, or one whose zone is not unlocked, loads as
	-- "normal" (zones are repaired above); a missing one is left for Reconcile
	local power = data.settings.power
	if power ~= nil and PowerLogic.sanitize(power, data.zones) ~= power then
		data.settings.power = PowerLogic.sanitize(power, data.zones)
		table.insert(repaired, "settings.power")
	end
	-- SHP-01 receipt ledger: PurchaseId -> time, pending grants { k = offer key, at, n? }. A malformed
	-- entry is dropped; a valid pending grant is kept and always has its receipt (a pending grant without
	-- one would be applied at load and its redelivery granted again).
	if type(data.purchases) ~= "table" then
		data.purchases = {}
		table.insert(repaired, "purchases")
	end
	for id, at in data.purchases do
		if type(id) ~= "string" or not finite(at) then
			data.purchases[id] = nil
			table.insert(repaired, `purchases[{tostring(id)}]`)
		end
	end
	if data.pendingGrants ~= nil and type(data.pendingGrants) ~= "table" then
		data.pendingGrants = {}
		table.insert(repaired, "pendingGrants")
	end
	if type(data.pendingGrants) == "table" then
		for id, entry in data.pendingGrants do
			if type(id) ~= "string" or type(entry) ~= "table" or type(entry.k) ~= "string" or not finite(entry.at) then
				data.pendingGrants[id] = nil
				table.insert(repaired, `pendingGrants[{tostring(id)}]`)
			elseif data.purchases[id] == nil then
				data.purchases[id] = entry.at
				table.insert(repaired, `purchases[{id}] from its pending grant`)
			end
		end
	end
	-- Spec rev 128 (owner: "we do not sell pets"; additive, no version bump): a pending grant of a retired
	-- product (the Starter Pack, a Thaw Charge token) is dropped and never applied; its receipt stays, so
	-- a redelivery is a duplicate that grants nothing. Unused Thaw Charge tokens (`charges`) are
	-- ignored and the field goes (only Studio test profiles hold any: the product id was never
	-- registered). Pets already owned stay as they are (a bound pet keeps R15).
	if type(data.pendingGrants) == "table" then
		for _, id in PurchaseLogic.dropRetired(data :: any) do
			table.insert(repaired, `pendingGrants[{id}] retired`)
		end
	end
	data.charges = nil
	-- Pet meta (rev 55, R37; HDL-01): a huddles key that is not a catalogue id, or whose value has no
	-- number `s`, is dropped; a non-number `f` is removed (Logic/HuddleLogic.sanitize). The quiet
	-- backfill of reveals runs after the load (Systems/Bonuses).
	for _, field in HuddleLogic.sanitize(data, Huddles.byId) do
		table.insert(repaired, field)
	end
	-- Pet builds (spec rev 133, FOL-06): `loadouts` holds exactly `follow` and `base`, three builds each, of
	-- uid strings (each once, at most 5 / 14); a broken container is rebuilt empty. A saved pet that left
	-- the collection stays (applying skips it) (Logic/LoadoutLogic.repair)
	for _, field in LoadoutLogic.repair(data) do
		table.insert(repaired, field)
	end
	-- Opened areas (spec rev 147, R46; additive, no bump): `areas` keeps only known area ids ("inner")
	-- whose value is a whole number >= 0; a missing one is left for the template fill. A valid stamp is
	-- never removed (never re-locks), also while the Scar is locked (Logic/HeartwoodLogic.sanitize).
	for _, field in HeartwoodLogic.sanitize(data) do
		table.insert(repaired, field)
	end
	-- The Great Ice (spec rev 147, R47; additive, no bump): `greatIce.day` a whole number >= 0 (else 0),
	-- `greatIce.n` a whole number clamped to 0..2, `stats.greatIce` a whole number >= 0; missing ones are
	-- left for the template fill (Logic/GreatIceLogic.sanitize)
	for _, field in GreatIceLogic.sanitize(data) do
		table.insert(repaired, field)
	end
	-- The Core Ice cooldown (spec rev 156, version 5): `coreIce.rise` a whole number in 0..now, a stamp from
	-- the future becomes now (Logic/CoreIceLogic.sanitize)
	for _, field in CoreIceLogic.sanitize(data, os.time()) do
		table.insert(repaired, field)
	end
	if data.version == 6 or data.version == 7 then
		for _, field in VoucherLogic.sanitize(data, os.time()) do
			table.insert(repaired, field)
		end
		-- A durable receipt can outlive a server between save and apply.
		for id, entry in data.pendingGrants do
			if Products.byKey[entry.k] then
				local at = if entry.at > 0 and entry.at % 1 == 0 and entry.at <= os.time() then entry.at else os.time()
				assert(VoucherLogic.purchase(data, entry.k, at), "unable to recover paid voucher")
				data.pendingGrants[id] = nil
				if recovered then
					table.insert(recovered, entry.k)
					if purchaseIds then
						table.insert(purchaseIds, tostring(id))
					end
				end
				table.insert(repaired, `pendingGrants[{id}] recovered`)
			end
		end
		if data.version == 7 then
			ItemSecurity.repair(data, repaired)
		end
	end
	return repaired
end

return Migrate
