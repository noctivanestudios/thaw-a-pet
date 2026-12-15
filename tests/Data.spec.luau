--!strict
-- CORE-04-AC1: v0 and v1 fixture profiles migrate to the current schema version with every GAME_SPEC
-- §5 field present, coins preserved and the v1 fields mapped (heat -> heater, biomes -> zones, fr/sh ->
-- va, stars 1). Also: sanitize repairs invalid values, and newer data is refused.
-- FOL-01-AC1 (rev 60, R40): version 2 fixtures (the follower also on show, the follower only, none,
-- garbage values) reach the current version through the server's load path (Migrate.run, then
-- sanitize, on a copy, as Data/PlayerData does) with `followers` and `followSlots` right; a second run
-- changes nothing; version 3 garbage is repaired; a newer version is refused (rev 111: the current
-- version is 4, ACH-01; spec rev 133 FOL-06 builds are additive, no bump; their fixtures are in tests/Achievements.spec and
-- tests/Loadouts.spec).

local ServerScriptService = game:GetService("ServerScriptService")

local DataFolder = ServerScriptService:WaitForChild("Server"):WaitForChild("Data")
local Migrate = require(DataFolder:WaitForChild("Migrate")) :: any

-- Top-level fields of the §5 Profile (revision 3+).
local SPEC_FIELDS = {
	"version",
	"coins",
	"pets",
	"exhibit",
	"slotsBought",
	"followers", -- rev 60 (R40)
	"followSlots",
	"heater",
	"beam",
	"boots",
	"net",
	"zones",
	"album",
	"milestones",
	"embers",
	"stats",
	"titles", -- R23 (TTL-01): filled from the template for older saves
	"boosts",
	"collector",
	"purchases",
	"earnedItems",
	"earnedStats",
	"vouchers",
	"voucherStats",
	"voucherHolds",
	"unlocks",
	"oneTime",
	"vip",
	"tradeHistory",
	"pendingTrade",
	"settings",
	"ftue",
	"lastSeen",
	"achievements", -- rev 111 (ACH-01, version 4)
	"style",
	"coreIce", -- spec rev 156 (R12, version 5): the Core Ice reward cooldown's stamp
}
local SPEC_PET_FIELDS = { "id", "sp", "sz", "va", "stars", "lk", "bd", "src", "at" }

-- v0: the pre-release shape (no version, pets as an array).
local function v0(): any
	return {
		coins = 1234,
		pets = {
			{ sp = "birch_bunny", sz = 1, fr = true, sh = false, lk = false, bd = false, src = "thaw", at = 1 },
			{
				id = "keep-id",
				sp = "birch_fox",
				sz = 2,
				fr = false,
				sh = true,
				lk = true,
				bd = false,
				src = "thaw",
				at = 2,
			},
		},
	}
end

-- v1: the revision-2 schema.
local function v1(): any
	return {
		version = 1,
		coins = 987654,
		heat = 7,
		beam = 4,
		biomes = { birch = true, polar = true },
		pets = {
			a = {
				id = "a",
				sp = "birch_bunny",
				sz = 1,
				fr = false,
				sh = false,
				lk = false,
				bd = false,
				src = "thaw",
				at = 1,
			},
			b = {
				id = "b",
				sp = "polar_seal",
				sz = 1,
				fr = true,
				sh = false,
				lk = false,
				bd = false,
				src = "thaw",
				at = 2,
			},
			c = {
				id = "c",
				sp = "polar_owl",
				sz = 3,
				fr = true,
				sh = true,
				lk = true,
				bd = true,
				src = "charge",
				at = 3,
			},
		},
		exhibit = { ["1"] = "a", ["2"] = "c" },
		album = { birch_bunny = { d = true, v = { base = true, fr = true, sh = true } } },
		settings = { music = 0.2, sfx = 0.9, ui = 0.5, lowFx = true },
	}
end

local function missing(data: any, fields: { string }): { string }
	local out = {}
	for _, k in fields do
		if data[k] == nil then
			table.insert(out, k)
		end
	end
	return out
end

return function(t: any)
	t.test("v0 fixture migrates to the current version (7) with every field", function()
		local data = v0()
		Migrate.run(data)
		t.expect(data.version).toBe(7)
		t.expect(Migrate.CURRENT).toBe(7)
		t.expect(#missing(data, SPEC_FIELDS)).toBe(0)
		t.expect(data.coins).toBe(1234)
		t.expect(data.heater).toBe(1)
		t.expect(data.beam).toBe(0)
		t.expect(data.zones.birch).toBe(true)
		local n = 0
		for id, rec in data.pets do
			n += 1
			t.expect(rec.id).toBe(id)
			t.expect(#missing(rec, SPEC_PET_FIELDS)).toBe(0)
			t.expect(rec.fr).toBe(nil)
			t.expect(rec.sh).toBe(nil)
		end
		t.expect(n).toBe(2)
		t.expect(data.pets["legacy-1"].va).toBe("frost")
		t.expect(data.pets["keep-id"].va).toBe("golden")
	end)

	t.test("v1 fixture: coins kept, heat/biomes/fr/sh mapped, stars 1", function()
		local data = v1()
		Migrate.run(data)
		t.expect(data.version).toBe(7)
		t.expect(#missing(data, SPEC_FIELDS)).toBe(0)
		t.expect(data.coins).toBe(987654)
		t.expect(data.heater).toBe(7)
		t.expect(data.heat).toBe(nil)
		t.expect(data.beam).toBe(3) -- v1 level 4 (1-based) = 3 purchases; v2 counts from 0 (§4)
		t.expect(data.boots).toBe(0)
		t.expect(data.net).toBe(0)
		t.expect(data.zones.polar).toBe(true)
		t.expect(data.biomes).toBe(nil)
		t.expect(data.pets.a.va).toBe("normal")
		t.expect(data.pets.b.va).toBe("frost")
		t.expect(data.pets.c.va).toBe("golden") -- shiny wins over frost
		for _, rec in data.pets do
			t.expect(rec.stars).toBe(1)
			t.expect(#missing(rec, SPEC_PET_FIELDS)).toBe(0)
		end
		t.expect(data.exhibit["2"]).toBe("c")
		local v = data.album.birch_bunny.v
		t.expect(v.frost).toBe(true)
		t.expect(v.golden).toBe(true)
		t.expect(v.fr).toBe(nil)
		t.expect(data.settings.music).toBe(0.2) -- stored values are never overwritten
		t.expect(data.stats.freed).toBe(0) -- missing nested fields come from the template
	end)

	t.test("legacy fractional wallet is whole and the collector keeps its fractional carry", function()
		local data = v1()
		Migrate.run(data)
		data.coins = 3.9
		data.collector = { stored = 19.75 }
		Migrate.sanitize(data)
		t.expect(data.coins).toBe(3)
		t.expect(data.collector.stored).toBe(19.75)
	end)

	t.test("sanitize repairs invalid values", function()
		local data = v1()
		Migrate.run(data)
		data.coins = 0 / 0
		data.collector = { stored = math.huge }
		data.heater = 99
		data.pets.a.va = "rainbow"
		data.pets.b.stars = 9
		data.pets.bad = "not a record"
		data.beam = -2
		data.exhibit["3"] = "missing-pet"
		local repaired = Migrate.sanitize(data)
		t.expect(data.pets.bad).toBe(nil)
		t.expect(data.beam).toBe(0)
		t.expect(data.coins).toBe(0)
		t.expect(data.collector.stored).toBe(0)
		t.expect(data.heater).toBe(12)
		t.expect(data.pets.a.va).toBe("normal")
		t.expect(data.pets.b.stars).toBe(1)
		t.expect(data.exhibit["3"]).toBe(nil)
		t.expect(#repaired >= 4).toBe(true)
	end)

	-- Spec rev 100 (owner: "more Speed levels"): Speed is 0..48 (was 0..30). A level saved under the
	-- old track loads unchanged (no version bump, not a repair; every saved level walks faster than it
	-- did: 16 + 1 x level >= 16 + 0.45 x level); the new levels 31..48 load as they are; above the cap
	-- clamps to 48, not to the old 30.
	t.test("rev 100 Speed levels: old 0..30 saves load unchanged, 31..48 are valid, above clamps to 48", function()
		for _, level in { 0, 11, 29, 30, 31, 45, 48 } do
			local data = v1()
			Migrate.run(data)
			local version = data.version
			data.boots = level
			local repaired = Migrate.sanitize(data)
			t.expect(data.boots).toBe(level)
			t.expect(data.version).toBe(version)
			t.expect(table.find(repaired, "boots")).toBe(nil)
		end
		local data = v1()
		Migrate.run(data)
		data.boots = 75
		local repaired = Migrate.sanitize(data)
		t.expect(data.boots).toBe(48)
		t.expect(table.find(repaired, "boots") ~= nil).toBe(true)
		data.boots = 12.5
		Migrate.sanitize(data)
		t.expect(data.boots).toBe(12)
	end)

	-- Spec rev 110 (comets): the comet-only Starfall variant is a valid saved variant (additive, no
	-- version bump); a load must never repair it to Normal.
	t.test("rev 110 a Starfall pet loads as Starfall; nothing is repaired", function()
		local data = v1()
		Migrate.run(data)
		data.pets.a.va = "starfall"
		local repaired = Migrate.sanitize(data)
		t.expect(data.pets.a.va).toBe("starfall")
		t.expect(table.find(repaired, "pets[a].va")).toBe(nil)
	end)

	-- rev 51 (owner): the First Thaw stamp mechanic is gone. A save with a stamp loads like any other
	-- (never as a new player): the pet keeps everything else, the field and the album key go, no
	-- version bump and nothing counts as a repair.
	t.test("rev 51 a saved season stamp loads fine and is dropped", function()
		local data = v1()
		Migrate.run(data)
		local version = data.version
		data.pets.a.st = "s1"
		data.pets.a.sz = 1.37
		data.album = { [data.pets.a.sp] = { d = true, v = { normal = true, s1 = true } } }
		local coins = data.coins
		local repaired = Migrate.sanitize(data)
		t.expect(data.version).toBe(version)
		t.expect(data.coins).toBe(coins)
		t.expect(data.pets.a ~= nil).toBe(true)
		t.expect(data.pets.a.st).toBe(nil)
		t.expect(data.pets.a.sz).toBe(1.37)
		t.expect(data.album[data.pets.a.sp].v.s1).toBe(nil)
		t.expect(data.album[data.pets.a.sp].v.normal).toBe(true)
		t.expect(data.album[data.pets.a.sp].d).toBe(true)
		for _, field in repaired do
			t.expect(string.find(field, "st", 1, true) == nil or string.find(field, "stars", 1, true) ~= nil).toBe(true)
		end
	end)

	t.test("reject malformed profile versions before migration, including NaN", function()
		local versions: { any } = { -1, 0.5, 4.9, 0 / 0, math.huge, -math.huge, false, "5", {} }
		for _, bad in versions do
			local profile = { version = bad, coins = 42 }
			local ok, reason = Migrate.supported(profile)
			t.expect(ok).toBe(false)
			t.expect(type(reason)).toBe("string")
			t.expect(profile.coins).toBe(42)
		end
		t.expect((Migrate.supported({ version = 0 }))).toBe(true)
		t.expect((Migrate.supported({ version = 1 }))).toBe(true)
	end)

	t.test("newer stored data is refused", function()
		t.expect((Migrate.supported({ version = 8 }))).toBe(false)
		t.expect((Migrate.supported({ version = 6 }))).toBe(true)
		t.expect((Migrate.supported({ version = 5 }))).toBe(true)
		t.expect((Migrate.supported({ version = 4 }))).toBe(true)
		t.expect((Migrate.supported({ version = 3 }))).toBe(true)
		t.expect((Migrate.supported({ version = 2 }))).toBe(true)
		t.expect((Migrate.supported({}))).toBe(true)
	end)

	-- FOL-01-AC1: a version 2 save as the live store holds it (after the v1 fixture's migration).
	local function v2(follower: any, onShow: boolean): any
		local data = v1()
		Migrate.run(data) -- now the current version: rebuild the version 2 shape around it
		data.version = 2
		data.followers = nil
		data.followSlots = nil
		data.follower = follower
		data.exhibit = if onShow then { ["1"] = "a", ["2"] = "b" } else { ["1"] = "a" }
		return data
	end

	-- the load path of Data/PlayerData: migrate and sanitise a copy
	local function load(data: any): (any, { string })
		local copy = table.clone(data)
		Migrate.run(copy)
		return copy, Migrate.sanitize(copy)
	end

	t.test("FOL-01-AC1 version 2 fixtures load as the current version with one place per pet", function()
		-- (a) the follower is also on show: it stays on its slot and stops following
		local a = load(v2("b", true))
		t.expect(a.version).toBe(Migrate.CURRENT)
		t.expect(#a.followers).toBe(0)
		t.expect(a.exhibit["2"]).toBe("b")
		t.expect(a.followSlots).toBe(1)
		t.expect(a.follower).toBe(nil)
		-- (b) the follower only
		local b = load(v2("b", false))
		t.expect(table.concat(b.followers, ",")).toBe("b")
		t.expect(b.exhibit["1"]).toBe("a")
		t.expect(b.followSlots).toBe(1)
		t.expect(b.follower).toBe(nil)
		-- (c) none
		local c = load(v2("", false))
		t.expect(#c.followers).toBe(0)
		t.expect(c.followSlots).toBe(1)
		-- (d) garbage values: an unknown id, a number, a table, a boolean, a missing key
		for i, old in { "ghost", 42, { "b" }, true, false } :: { any } do
			local d = load(v2(if i == 5 then nil else old, false))
			t.expect(d.version).toBe(Migrate.CURRENT)
			t.expect(#d.followers).toBe(0)
			t.expect(d.followSlots).toBe(1)
			t.expect(d.follower).toBe(nil)
			t.expect(d.coins).toBe(987654) -- never treated as a new player
			t.expect(d.pets.b ~= nil).toBe(true)
		end
		-- the stored table is untouched (the load works on a copy)
		local stored = v2("b", false)
		load(stored)
		t.expect(stored.version).toBe(2)
		t.expect(stored.follower).toBe("b")
	end)

	t.test("FOL-01-AC1 the migration is idempotent and a clean current save is not repaired", function()
		local cases: { { any } } = { { "b", true }, { "b", false }, { "", false }, { 42, false } }
		for _, case in cases do
			local once = load(v2(case[1], case[2]))
			local followers = table.concat(once.followers, ",")
			local slots = once.followSlots
			-- a second load of the saved result: same followers, same slots, nothing repaired
			local again, repaired = load(once)
			t.expect(table.concat(again.followers, ",")).toBe(followers)
			t.expect(again.followSlots).toBe(slots)
			t.expect(again.version).toBe(Migrate.CURRENT)
			t.expect(#repaired).toBe(0)
		end
	end)

	t.test("FOL-01-AC1 version 3 garbage is repaired on load", function()
		local data = v2("b", false)
		Migrate.run(data)
		data.followSlots = 0 / 0
		data.followers = { "b", "b", 7, "ghost", "a", "c" } :: { any } -- a is on show
		local loaded, repaired = load(data)
		t.expect(loaded.followSlots).toBe(1)
		t.expect(table.concat(loaded.followers, ",")).toBe("b")
		t.expect(loaded.exhibit["1"]).toBe("a")
		local text = table.concat(repaired, " | ")
		for _, want in { "followSlots", "duplicate", "not an id", "not owned", "on show", "over slots" } do
			if not string.find(text, want, 1, true) then
				error(`repair did not log "{want}": {text}`)
			end
		end
		-- not a table at all
		data.followers = "b"
		data.followSlots = 9
		local fixed = load(data)
		t.expect(#fixed.followers).toBe(0)
		t.expect(fixed.followSlots).toBe(5)
		-- newer than this server: refused before any migration (PlayerData rejects the session)
		t.expect((Migrate.supported({ version = Migrate.CURRENT + 1, followers = {} }))).toBe(false)
	end)

	-- Codex audit A3 (2026-12-04): a malformed saved `stats.coinsEarned` survived the repair, and
	-- Wallet.add raised on it after writing the Coins (a coin-pack grant stayed pending and paid again).
	-- The load repairs the wallet and play-time counters and a broken stats table; Coins are kept.
	t.test("audit A3 malformed wallet counters and a broken stats table load repaired, Coins kept", function()
		for _, bad in { "lots", 0 / 0, math.huge, -5, 2.5, {} } :: { any } do
			local data = v1()
			Migrate.run(data)
			data.stats.coinsEarned = bad
			data.stats.playSeconds = bad
			local loaded, repaired = load(data)
			for _, key in { "coinsEarned", "playSeconds" } do
				local v = loaded.stats[key]
				t.expect(`{key} {tostring(bad)}: {type(v) == "number" and v == v and v >= 0 and v == math.floor(v)}`)
					.toBe(`{key} {tostring(bad)}: true`)
			end
			t.expect(table.find(repaired, "stats.coinsEarned") ~= nil).toBe(true)
			t.expect(loaded.coins).toBe(987654) -- never treated as a new player
		end
		-- a fractional count keeps its whole part; a valid one is not touched
		local data = v1()
		Migrate.run(data)
		data.stats.coinsEarned = 12.75
		data.stats.playSeconds = 40
		local loaded, repaired = load(data)
		t.expect(loaded.stats.coinsEarned).toBe(12)
		t.expect(loaded.stats.playSeconds).toBe(40)
		t.expect(table.find(repaired, "stats.playSeconds")).toBe(nil)
		-- stats not a table at all: rebuilt from the template, every counter a number
		for _, bad in { 42, "x", true } :: { any } do
			local d = v1()
			Migrate.run(d)
			d.stats = bad
			local l, r = load(d)
			t.expect(type(l.stats)).toBe("table")
			t.expect(`{l.stats.coinsEarned}|{l.stats.freed}|{l.stats.playSeconds}`).toBe("0|0|0")
			t.expect(table.find(r, "stats") ~= nil).toBe(true)
			t.expect(l.coins).toBe(987654)
		end
	end)

	-- Codex audit A7 (2026-12-04): sanitize iterated `exhibit` as a table, so a scalar failed every
	-- load (PlayerData rejects the session: the player was kicked on every join). The container is
	-- normalised and its slot keys, pet ids and duplicates are checked before the followers repair.
	t.test("audit A7 a scalar or broken exhibit loads repaired; slot keys, owners and duplicates", function()
		for _, bad in { 42, "1=a", true } :: { any } do
			local data = v1()
			Migrate.run(data)
			data.exhibit = bad
			data.followers = { "b" }
			local ok, loaded, repaired = pcall(load, data)
			t.expect(`{tostring(bad)} loads: {ok}`).toBe(`{tostring(bad)} loads: true`)
			t.expect(type(loaded.exhibit)).toBe("table")
			t.expect(next(loaded.exhibit)).toBe(nil)
			t.expect(table.find(repaired, "exhibit") ~= nil).toBe(true)
			t.expect(table.concat(loaded.followers, ",")).toBe("b") -- b is no longer on show: it follows
			t.expect(loaded.coins).toBe(987654) -- never treated as a new player
		end
		-- keys: "0", "01", "1.0", a number key and one past the last slot go; an unowned id and a
		-- non-string id go; a pet on two slots keeps the lower one; valid slots stay as they are
		local data = v1()
		Migrate.run(data)
		local exhibit: any = {
			["0"] = "a",
			["01"] = "a",
			["1.0"] = "a",
			["99"] = "a", -- past the last slot
			["2"] = "c",
			["5"] = "c", -- duplicate of slot 2
			["4"] = "ghost",
			["1"] = "a",
		}
		exhibit[3] = "a" -- a number key
		exhibit["6"] = 7 -- not an id
		data.exhibit = exhibit
		data.followers = { "c", "b" } -- c is on show: it stops following
		local loaded, repaired = load(data)
		local keys = {}
		for key, id in loaded.exhibit do
			table.insert(keys, `{key}={id}`)
		end
		table.sort(keys)
		t.expect(table.concat(keys, ",")).toBe("1=a,2=c")
		t.expect(table.concat(loaded.followers, ",")).toBe("b")
		local text = table.concat(repaired, " | ")
		for _, want in { "not a slot", "not an owned pet", "duplicate", "on show" } do
			if not string.find(text, want, 1, true) then
				error(`repair did not log "{want}": {text}`)
			end
		end
		-- a clean exhibit is not repaired, and the second load changes nothing
		local again, repairedAgain = load(loaded)
		t.expect(#repairedAgain).toBe(0)
		t.expect(again.exhibit["1"]).toBe("a")
	end)

	-- Codex audit 2026-12-04 finding 1.5: Studio with LiveDevData and no DataStore access fell back
	-- to memory without saying so
	t.test("live data only with DataStore access; otherwise the explicit mock (Stores.mode)", function()
		local Stores = require(DataFolder:WaitForChild("Stores")) :: any
		-- live servers: always the DataStore, whatever ProfileStore reports
		t.expect(Stores.mode(false, false, nil)).toBe("live")
		t.expect(Stores.mode(false, true, "NoAccess")).toBe("live")
		-- Studio without LiveDevData: the mock
		t.expect(Stores.mode(true, false, "Access")).toBe("mock")
		t.expect(Stores.mode(true, false, nil)).toBe("mock")
		-- Studio with LiveDevData: live only with access; wait while the check runs; else the mock
		t.expect(Stores.mode(true, true, "Access")).toBe("live")
		t.expect(Stores.mode(true, true, "NotReady")).toBe("wait")
		t.expect(Stores.mode(true, true, nil)).toBe("wait")
		t.expect(Stores.mode(true, true, "NoAccess")).toBe("mock")
		t.expect(Stores.mode(true, true, "NoInternet")).toBe("mock")
		t.expect(Stores.mode(true, true, "something new")).toBe("mock")
		-- a running server (the module is loaded already; never loaded from Edit): a mock session is
		-- never reported as live
		local RunService = game:GetService("RunService")
		if not RunService:IsRunning() then
			return
		end
		local PlayerData = require(DataFolder:WaitForChild("PlayerData")) :: any
		if RunService:IsStudio() then
			local live = game:GetService("Workspace"):GetAttribute("LiveDevData") == true
			if not live then
				t.expect(PlayerData.USE_MOCK).toBe(true)
			end
		else
			t.expect(PlayerData.USE_MOCK).toBe(false)
		end
	end)
end
