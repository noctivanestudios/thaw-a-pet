--!strict
-- FOL-06 (spec rev 133, owner 2026-12-08): pet builds and Active on top.
-- AC1 unit (Logic/LoadoutLogic): Save copies the followers / the pets on the active slots; applying a
--   build puts its pets in that place in one step: gone pets skipped, pets offered in a trade kept where
--   they are, pets beyond the slots left out (the build's order decides), other pets moved only to make
--   room (never a slot emptied), one place per pet (R40); a second apply changes nothing; the build in
--   place is marked current.
-- AC2 unit (Data/Migrate): a version 4 profile saved before rev 133 loads with three empty builds of each kind
-- (additive field: the template fills it, no version bump, so a rollback keeps working)
--   and Active on top on; a second run changes nothing; sanitize repairs broken builds without dropping
--   a saved pet that is no longer owned; saved builds survive the load path.
-- AC3 unit: PetLoadout's argument specs (Validate.args) take only ("save" | "apply" | "clear", "follow" | "base",
--   whole 1..3) and nothing more; the
--   Builds step and the three-action header fit every HUD frame (48 px, 12 px gaps).
-- AC4 engine (Play with a player, t.skip otherwise): PetLoadout through its Guard pipeline: save, apply
--   follow and base builds, a missing pet, a pet offered in a trade, forged arguments ("args"), nothing to
--   save ("build none"), nothing to apply ("build empty"), the rate limit.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local LoadoutLogic = require(Shared.Logic.LoadoutLogic) :: any
local CollectionLayout = require(Shared.Logic.CollectionLayout) :: any
local RosterEffects = require(Shared.Logic.RosterEffects) :: any
local BonusLogic = require(Shared.Logic.BonusLogic) :: any
local BonusText = require(Shared.Logic.BonusText) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local PetInfo = require(Shared.Logic.PetInfo) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local UiText = require(Shared.Config.UiText) :: any

local Server = ServerScriptService:WaitForChild("Server")
local DataFolder = Server:WaitForChild("Data")
local Migrate = require(DataFolder:WaitForChild("Migrate")) :: any
local Template = require(DataFolder:WaitForChild("Template")) :: any
local Validate = require(Server:WaitForChild("Net"):WaitForChild("Validate")) :: any

local NAN = 0 / 0
local EPS = 1e-6
local G = 12

local function rec(id: string, inc: number?): any
	return { id = id, sp = PetsConfig.list[1].id, sz = 1, va = "normal", stars = 1, lk = false, inc = inc or 1 }
end

local function income(r: any): number
	return r.inc or 0
end

-- A profile-shaped table: pets a..h, the given followers, slots and exhibit.
local function profileOf(followers: { string }, slots: number, exhibit: { [string]: string }): any
	local pets = {}
	for i, id in { "a", "b", "c", "d", "e", "f", "g", "h" } do
		pets[id] = rec(id, i)
	end
	return {
		pets = pets,
		followers = table.clone(followers),
		followSlots = slots,
		exhibit = table.clone(exhibit),
		loadouts = LoadoutLogic.empty(),
	}
end

local function list(ids: { string }): string
	return table.concat(ids, ",")
end

local function shown(profile: any, active: number): string
	local out = {}
	for slot = 1, active do
		table.insert(out, profile.exhibit[tostring(slot)] or "-")
	end
	return table.concat(out, ",")
end

-- R40: no pet both follows and stands on an exhibit slot, none twice.
local function onePlace(profile: any): boolean
	local seen: { [string]: boolean } = {}
	for _, uid in profile.followers do
		if seen[uid] then
			return false
		end
		seen[uid] = true
	end
	for _, uid in profile.exhibit do
		if seen[uid] then
			return false
		end
		seen[uid] = true
	end
	return true
end

local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = deepCopy(x)
	end
	return out
end

-- HUD frames as tests/PetsPanel.spec (desktop first; the phones are kept for mobile-friendly sizing).
local DEVICES: { any } = {
	{ name = "HD 1080", w = 1919, h = 1021, touch = false },
	{ name = "Average Windows", w = 1365, h = 710, touch = false },
	{ name = "narrow desktop window 560x800", w = 560, h = 800, touch = false },
	{ name = "Console 1080 (Large)", w = 1919, h = 1021, touch = false, large = true },
	{ name = "iPad 10th gen", w = 1179, h = 761, touch = true },
	{ name = "Fire HD 10", w = 959, h = 541, touch = true },
	{ name = "iPhone 16 Pro Max", w = 832, h = 361, touch = true },
	{ name = "iPhone 17 Pro", w = 750, h = 323, touch = true },
	{ name = "Galaxy A06 800x360", w = 705, h = 280, touch = true },
	{ name = "Galaxy A16", w = 685, h = 280, touch = true },
	{ name = "667x375 phone", w = 666, h = 316, touch = true },
	{ name = "portrait phone 390x750", w = 390, h = 750, touch = true },
	{ name = "320 px safe width (small portrait phone)", w = 320, h = 548, touch = true },
}

local function bodyOf(dev: any): (number, number)
	local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
	local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
	local panel = CollectionLayout.panelRect(l)
	return panel.w - 32, panel.h - 80
end

-- CollectionLayout.choose's text measure (as tests/PetsPanel.spec: 0.45 em a character, greedy wrap).
local function measure(text: string, width: number, titleSize: number?): (number, number)
	local size = titleSize or 18
	local cw = 0.45 * size
	local n, widest = 0, 0
	for _, para in string.split(text, "\n") do
		local x = 0
		n += 1
		for _, word in string.split(para, " ") do
			local ww = (utf8.len(word) or #word) * cw
			if x > 0 and x + cw + ww > width then
				n += 1
				widest = math.max(widest, x)
				x = ww
			else
				x += (if x > 0 then cw else 0) + ww
			end
		end
		widest = math.max(widest, x)
	end
	return widest, n * size
end

-- 0.5 em a character at 18 px (wider than the real fonts' 0.38-0.44 em): lines of greedy word wrap.
local function lines(text: string, width: number): number
	local cw = 0.5 * 18
	local n, x = 1, 0
	for _, word in string.split(text, " ") do
		local ww = (utf8.len(word) or #word) * cw
		if x > 0 and x + cw + ww > width then
			n += 1
			x = ww
		else
			x += (if x > 0 then cw else 0) + ww
		end
	end
	return n
end

local function checker(t: any, tag: string): (string, boolean) -> ()
	return function(what: string, ok: boolean)
		t.expect(`{tag} {what}:{ok}`).toBe(`{tag} {what}:true`)
	end
end

return function(t: any)
	t.test("FOL-06-AC1 Follow builds: save, apply, missing, offered, over the slots, room only as needed", function()
		-- Save: the followers in follow order, owned only
		local p = profileOf({ "a", "b", "ghost" }, 3, {})
		t.expect(list(LoadoutLogic.snapshot(p, "follow", 0))).toBe("a,b")
		t.expect(#LoadoutLogic.snapshot(profileOf({}, 3, {}), "follow", 0)).toBe(0)

		-- apply: the build's pets follow; the longest-following non-build follower makes room
		p = profileOf({ "a", "b", "c" }, 3, { ["1"] = "d" })
		local plan = LoadoutLogic.plan(p, "follow", { "d", "e", "b" }, { active = 4 })
		t.expect(`{list(plan.want)}|{list(plan.add)}|{list(plan.remove)}`).toBe("d,e,b|d,e|a,c")
		t.expect(LoadoutLogic.apply(p, plan)).toBe(true)
		t.expect(list(p.followers)).toBe("b,d,e")
		t.expect(p.exhibit["1"]).toBe(nil) -- R40: following took d off its slot, which stays empty
		t.expect(onePlace(p)).toBe(true)
		t.expect(LoadoutLogic.isCurrent(p, "follow", { "d", "e", "b" }, 4)).toBe(true)
		t.expect(LoadoutLogic.isCurrent(p, "follow", { "a" }, 4)).toBe(false)
		-- a second apply changes nothing
		local again = LoadoutLogic.plan(p, "follow", { "d", "e", "b" }, { active = 4 })
		t.expect(#again.add + #again.remove).toBe(0)
		t.expect(LoadoutLogic.apply(p, again)).toBe(false)
		t.expect(list(p.followers)).toBe("b,d,e")

		-- a smaller build never empties a slot: one pet in, one follower out
		p = profileOf({ "a", "b", "c" }, 3, {})
		plan = LoadoutLogic.plan(p, "follow", { "h" }, { active = 0 })
		LoadoutLogic.apply(p, plan)
		t.expect(list(p.followers)).toBe("b,c,h")
		-- free slots first: nobody leaves
		p = profileOf({ "a" }, 3, {})
		LoadoutLogic.apply(p, LoadoutLogic.plan(p, "follow", { "b", "c" }, { active = 0 }))
		t.expect(list(p.followers)).toBe("a,b,c")

		-- missing (released, traded away) skipped, counted; duplicates once
		p = profileOf({}, 3, {})
		plan = LoadoutLogic.plan(p, "follow", { "gone", "a", "a", "b" }, { active = 0 })
		t.expect(`{list(plan.want)}|{plan.missing}|{plan.offered}|{plan.over}`).toBe("a,b|1|0|0")
		-- over the slots: the build's order decides who goes in
		p = profileOf({}, 2, {})
		plan = LoadoutLogic.plan(p, "follow", { "a", "b", "c", "d" }, { active = 0 })
		t.expect(`{list(plan.want)}|{plan.over}`).toBe("a,b|2")
		LoadoutLogic.apply(p, plan)
		t.expect(list(p.followers)).toBe("a,b")
		t.expect(LoadoutLogic.isCurrent(p, "follow", { "a", "b", "c", "d" }, 0)).toBe(true)

		-- offered in a trade: a build pet stays where it is; a follower in a trade keeps its slot
		p = profileOf({ "a", "b" }, 2, { ["1"] = "c" })
		plan = LoadoutLogic.plan(p, "follow", { "c", "d" }, { active = 4, trade = { c = true, a = true } })
		t.expect(`{list(plan.want)}|{list(plan.add)}|{list(plan.remove)}|{plan.offered}`).toBe("d|d|b|1")
		LoadoutLogic.apply(p, plan)
		t.expect(list(p.followers)).toBe("a,d")
		t.expect(p.exhibit["1"]).toBe("c")
		-- every slot held by a trade: nothing can go in
		p = profileOf({ "a" }, 1, {})
		plan = LoadoutLogic.plan(p, "follow", { "b" }, { active = 0, trade = { a = true } })
		t.expect(`{#plan.want}|{plan.over}`).toBe("0|1")
	end)

	t.test(
		"FOL-06-AC1 Base builds: save, apply, free slots then the lowest earner, followers stop following",
		function()
			-- Save: the pets on the active slots in slot order (an empty slot, an inactive slot skipped)
			local p = profileOf({}, 1, { ["1"] = "b", ["3"] = "c", ["5"] = "h" })
			t.expect(list(LoadoutLogic.snapshot(p, "base", 4))).toBe("b,c")
			t.expect(#LoadoutLogic.snapshot(p, "base", 0)).toBe(0)

			-- apply: a build pet on show stays; g takes the free slot 2 and stops following (R40); e replaces
			-- the lowest earner (c, 3) of the pets outside the build (f, 6, stays)
			p = profileOf({ "g" }, 1, { ["1"] = "a", ["3"] = "c", ["4"] = "f" })
			local plan = LoadoutLogic.plan(p, "base", { "a", "g", "e" }, { active = 4, incomeOf = income })
			t.expect(`{list(plan.want)}|{list(plan.add)}|{list(plan.remove)}|{plan.over}`).toBe("a,g,e|g,e|c|0")
			local changed, followers = LoadoutLogic.apply(p, plan)
			t.expect(`{changed}|{followers}`).toBe("true|true")
			t.expect(`{list(p.followers)}|{shown(p, 4)}`).toBe("|a,g,e,f")
			t.expect(onePlace(p)).toBe(true)
			t.expect(LoadoutLogic.isCurrent(p, "base", { "a", "g", "e" }, 4)).toBe(true)
			t.expect(LoadoutLogic.isCurrent(p, "base", { "a", "c" }, 4)).toBe(false)
			-- over the active slots: the build's order decides; the rest are left out
			p = profileOf({}, 1, {})
			plan = LoadoutLogic.plan(p, "base", { "h", "g", "f" }, { active = 2, incomeOf = income })
			t.expect(`{list(plan.want)}|{plan.over}`).toBe("h,g|1")
			LoadoutLogic.apply(p, plan)
			t.expect(shown(p, 2)).toBe("h,g")

			p = profileOf({ "g", "h" }, 2, {})
			changed, followers = LoadoutLogic.apply(p, LoadoutLogic.plan(p, "base", { "g" }, { active = 2 }))
			t.expect(`{changed}|{followers}`).toBe("true|true")
			t.expect(`{list(p.followers)}|{shown(p, 2)}`).toBe("h|g,-")
			t.expect(onePlace(p)).toBe(true)

			-- a pet on show offered in a trade keeps its slot; the build gets the others
			p = profileOf({}, 1, { ["1"] = "a", ["2"] = "b" })
			plan = LoadoutLogic.plan(p, "base", { "c", "d" }, { active = 2, trade = { a = true }, incomeOf = income })
			t.expect(`{list(plan.want)}|{list(plan.remove)}|{plan.over}`).toBe("c|b|1")
			LoadoutLogic.apply(p, plan)
			t.expect(shown(p, 2)).toBe("a,c")
			-- no active slot: nothing to apply; a second apply changes nothing
			t.expect(#LoadoutLogic.plan(p, "base", { "c" }, { active = 0 }).want).toBe(0)
			t.expect((LoadoutLogic.apply(p, LoadoutLogic.plan(p, "base", { "c" }, { active = 2 })))).toBe(false)
			-- ties among the lowest earners keep the front slots
			p = profileOf({}, 1, { ["1"] = "a", ["2"] = "b" })
			p.pets.a.inc, p.pets.b.inc = 5, 5
			LoadoutLogic.apply(p, LoadoutLogic.plan(p, "base", { "c" }, { active = 2, incomeOf = income }))
			t.expect(shown(p, 2)).toBe("a,c")
		end
	)

	t.test(
		"FOL-06-AC2 data: additive builds on version 4, builds and Active on top, repairs keep saved pets",
		function()
			t.expect(Migrate.CURRENT).toBe(7)
			t.expect(Template.version).toBe(7)
			t.expect(Template.settings.pinActive).toBe(true)
			-- a version 4 profile (the template before rev 133)
			local v4 = deepCopy(Template)
			v4.version = 4
			v4.loadouts = nil
			v4.settings.pinActive = nil
			v4.coins = 4321
			v4.pets = { a = rec("a"), b = rec("b") }
			v4.followers = { "a" }
			t.expect((Migrate.supported(v4))).toBe(true)
			Migrate.run(v4)
			local repaired = Migrate.sanitize(v4)
			t.expect(v4.version).toBe(Migrate.CURRENT)
			t.expect(v4.coins).toBe(4321)
			t.expect(list(v4.followers)).toBe("a")
			t.expect(v4.settings.pinActive).toBe(true)
			for _, kind in LoadoutLogic.KINDS do
				t.expect(#v4.loadouts[kind]).toBe(3)
				for i = 1, 3 do
					t.expect(#v4.loadouts[kind][i]).toBe(0)
				end
			end
			for _, field in repaired do
				t.expect(string.find(field, "loadouts", 1, true)).toBe(nil)
			end
			-- a second load changes nothing
			local once = deepCopy(v4)
			Migrate.run(v4)
			Migrate.sanitize(v4)
			t.expect(LoadoutLogic.copy(v4.loadouts).follow[1] ~= nil).toBe(true)
			t.expect(#v4.loadouts.follow).toBe(#once.loadouts.follow)
			t.expect(v4.version).toBe(Migrate.CURRENT)

			-- saved builds survive the load path, a pet no longer owned included (applying skips it)
			local v5 = deepCopy(v4)
			v5.version = 5
			for _, key in { "vouchers", "earnedItems", "voucherStats", "earnedStats", "unlocks", "voucherHolds" } do
				v5[key] = nil
			end
			t.expect((Migrate.supported(v5))).toBe(true)
			v5.loadouts.follow[2] = { "a", "gone" }
			v5.loadouts.base[3] = { "b" }
			v5.settings.pinActive = false
			Migrate.run(v5)
			local r5 = Migrate.sanitize(v5)
			t.expect(v5.version).toBe(Migrate.CURRENT)
			t.expect(type(v5.vouchers)).toBe("table")
			t.expect(v5.coins).toBe(4321)
			t.expect(list(v5.loadouts.follow[2])).toBe("a,gone")
			t.expect(list(v5.loadouts.base[3])).toBe("b")
			t.expect(v5.settings.pinActive).toBe(false)
			t.expect(#r5).toBe(0)
			local saved = deepCopy(v5)
			Migrate.run(saved)
			t.expect(#Migrate.sanitize(saved)).toBe(0)
			t.expect(list(saved.loadouts.follow[2])).toBe("a,gone")
			t.expect(list(saved.loadouts.base[3])).toBe("b")
			t.expect(saved.settings.pinActive).toBe(false)
			saved.version = Migrate.CURRENT + 1
			t.expect((Migrate.supported(saved))).toBe(false)

			-- garbage: repaired in place, never wiped
			local bad = deepCopy(v4)
			local first: { any } = { "a", "a", 7, string.rep("x", 200), "b" }
			local follow: { [any]: any } = {}
			follow[1] = first
			follow[2] = "x"
			follow[9] = { "c" }
			local base: { [any]: any } = {}
			base[1] = { "a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k", "l", "m", "n", "o", "p" }
			base[1.5] = {}
			bad.loadouts = { follow = follow, base = base, extra = { {} } }
			bad.settings.pinActive = "yes"
			local rb = Migrate.sanitize(bad)
			t.expect(#rb > 0).toBe(true)
			t.expect(bad.loadouts.extra).toBe(nil)
			t.expect(list(bad.loadouts.follow[1])).toBe("a,b")
			t.expect(#bad.loadouts.follow[2]).toBe(0)
			t.expect(#bad.loadouts.follow[3]).toBe(0)
			t.expect(bad.loadouts.follow[9]).toBe(nil)
			t.expect(#bad.loadouts.base[1]).toBe(LoadoutLogic.MAX.base)
			t.expect(bad.settings.pinActive).toBe(true)
			-- not a table at all
			local none = deepCopy(v4)
			none.loadouts = "x"
			Migrate.sanitize(none)
			t.expect(#none.loadouts.base).toBe(3)
			-- the client's copy: plain arrays of each kind
			local raw: { any } = { "a" }
			raw[2] = 5
			local c = LoadoutLogic.copy({ follow = { raw } })
			t.expect(`{list(c.follow[1])}|{#c.follow}|{#c.base}`).toBe("a|3|3")
		end
	)

	t.test("FOL-06-AC3 PetLoadout arguments: action, kind, whole 1..3, nothing more", function()
		local S = LoadoutLogic.ARG_SPECS
		local function ok(...: any): boolean
			return (Validate.args(S, ...))
		end
		t.expect(ok("save", "follow", 1)).toBe(true)
		t.expect(ok("clear", "follow", 1)).toBe(true)
		t.expect(ok("clear", "base", 3)).toBe(true)
		t.expect(ok("clear", "base", 0)).toBe(false)
		t.expect(ok("clear", "follow", 1, "extra")).toBe(false)
		t.expect(ok("apply", "base", 3)).toBe(true)
		local bad: { { any } } = {
			{ "apply", "follow", 0 },
			{ "apply", "follow", 4 },
			{ "apply", "follow", 1.5 },
			{ "apply", "follow", NAN },
			{ "apply", "follow", math.huge },
			{ "apply", "follow", "1" },
			{ "apply", "follow" },
			{ "drop", "follow", 1 },
			{ "apply", "pets", 1 },
			{ 1, "follow", 1 },
			{ "apply", {}, 1 },
		}
		for i, args in bad do
			t.expect(`{i}:{ok(table.unpack(args, 1, 3))}`).toBe(`{i}:false`)
		end
		t.expect(ok("apply", "follow", 1, "extra")).toBe(false)
		t.expect(LoadoutLogic.isIndex(2) and not LoadoutLogic.isIndex(NAN) and not LoadoutLogic.isIndex(-1)).toBe(true)
		-- the reasons the client shows (UiText.reason) and the status line formats
		t.expect(type(UiText.reason["build none"])).toBe("string")
		t.expect(type(UiText.reason["build empty"])).toBe("string")
		local T = UiText.collection
		t.expect(string.format(T.buildDone.follow, 2)).toBe("Follow build 2 is on")
		t.expect(string.format(T.buildLeft, string.format(T.buildDone.base, 1), 2))
			.toBe("Base build 1 is on, 2 left out")
	end)

	t.test("Clear forgets only one saved list and keeps the live pets and all other builds", function()
		local p = {
			loadouts = LoadoutLogic.empty(),
			pets = { a = {}, b = {} },
			followers = { "a" },
			exhibit = { ["1"] = "b" },
		}
		p.loadouts.follow[1] = p.followers
		p.loadouts.follow[2] = { "gone" }
		p.loadouts.base[1] = { "b" }
		t.expect(LoadoutLogic.clear(p, "bad", 1)).toBe(false)
		t.expect(LoadoutLogic.clear(p, "follow", 1.5)).toBe(false)
		t.expect(LoadoutLogic.clear(p, "follow", 1)).toBe(true)
		t.expect(LoadoutLogic.clear(p, "follow", 1)).toBe(false)
		local saved = LoadoutLogic.copy(p.loadouts)
		t.expect(#saved.follow[1]).toBe(0)
		t.expect(list(saved.follow[2])).toBe("gone")
		t.expect(list(saved.base[1])).toBe("b")
		t.expect(LoadoutLogic.clear(p, "base", 1)).toBe(true)
		t.expect(#p.loadouts.base[1]).toBe(0)
		t.expect(list(LoadoutLogic.snapshot(p, "follow", 1))).toBe("a")
		t.expect(list(LoadoutLogic.snapshot(p, "base", 1))).toBe("b")
	end)

	t.test("Effects merge Heat across both places, respect caps and skip incomplete or offered teams", function()
		local p = profileOf({ "a", "b" }, 2, { ["1"] = "c", ["2"] = "d" })
		p.pets.a.sp, p.pets.b.sp = "puddlehop", "lilynewt"
		p.pets.c.sp, p.pets.d.sp = "moss_bun", "acorn_squeak"
		local views = {
			{
				id = "pondPals",
				name = "Pond Pals",
				kind = "heat",
				place = "follow",
				members = { { id = p.pets.a.sp }, { id = p.pets.b.sp } },
			},
			{
				id = "burrowBuddies",
				name = "Burrow Buddies",
				kind = "heat",
				place = "base",
				members = { { id = p.pets.c.sp }, { id = p.pets.d.sp } },
			},
			{ id = "unknown", name = "Unknown", kind = "heat", place = "base", members = { { id = p.pets.c.sp }, {} } },
		}
		local cfg = RosterEffects.config(views, 2, {})
		t.expect(#cfg.huddles).toBe(2)
		t.expect(list(RosterEffects.lines(p, cfg))).toBe("Heat +30%")
		t.expect(list(RosterEffects.lines(p, RosterEffects.config(views, 2, { a = true })))).toBe("Heat +15%")
		t.expect(#RosterEffects.lines(p, RosterEffects.config(views, 1, { a = true }))).toBe(0)
		for i = 1, 6 do
			local def = table.clone(views[1])
			def.id = tostring(i)
			table.insert(views, def)
		end
		t.expect(list(RosterEffects.lines(p, RosterEffects.config(views, 2, {}))))
			.toBe(BonusText.effect("heat", BonusLogic.cap("heat")))
	end)

	t.test("Preview applies both directions to a copy, including which current pet leaves the base", function()
		local p = profileOf({ "a" }, 1, { ["1"] = "b", ["2"] = "c" })
		p.pets.a.sp, p.pets.b.sp, p.pets.c.sp = "kiln_tortoise", "starback_boar", "pearl_leviathan"
		local cfg = RosterEffects.config({}, 2, {})
		local ctx = { active = 2, trade = {}, incomeOf = income }
		local before = list(RosterEffects.lines(p, cfg))
		local base = LoadoutLogic.plan(p, "base", { "a" }, ctx)
		t.expect(list(RosterEffects.lines(p, cfg, base))).toBe(BonusText.effect("coins", BonusLogic.talentOf(p.pets.c)))
		local follow = LoadoutLogic.plan(p, "follow", { "c" }, ctx)
		t.expect(list(RosterEffects.lines(p, cfg, follow)))
			.toBe(BonusText.effect("heat", BonusLogic.talentOf(p.pets.b)))
		t.expect(list(p.followers)).toBe("a")
		t.expect(p.exhibit["1"] .. p.exhibit["2"]).toBe("bc")
		t.expect(list(RosterEffects.lines(p, cfg))).toBe(before)
	end)

	t.test("Effects dock beside the card or overlay it within safe margins", function()
		for _, dims in { { 1536, 960, 744 }, { 1200, 960, 560 }, { 844, 800, 310 }, { 320, 296, 500 } } do
			local w, cw, ch = table.unpack(dims)
			local panel = CollectionLayout.effectPanel(w, cw, ch)
			local box = panel.list
			t.expect(box.y >= 0 and box.y + box.h <= ch).toBe(true)
			if panel.dock then
				t.expect(box.x >= cw + 12 and box.x + box.w <= (w + cw) / 2 - 12).toBe(true)
			else
				t.expect(box.x >= 0 and box.x + box.w <= cw and panel.open.h >= 48).toBe(true)
			end
		end
	end)

	t.test("Build names pause, pan at a constant speed and return without moving short captions", function()
		local offset = CollectionLayout.buildNameOffset
		t.expect(offset(0, 2)).toBe(0)
		t.expect(offset(-20, 5)).toBe(0)
		t.expect(offset(120, 1)).toBe(0)
		t.expect(math.round(offset(120, 2.6))).toBe(24)
		t.expect(math.round(offset(120, 7))).toBe(120)
		t.expect(math.round(offset(120, 9.2))).toBe(96)
		t.expect(math.round(offset(120, 13.2))).toBe(0)
	end)

	t.test("FOL-06-AC3 Builds step and header fit every HUD frame: 48 px, 12 px gaps, texts fit", function()
		t.expect(CollectionLayout.SINGLE_ACTIONS).toBe(1) -- spec rev 152: Show best (Sort in the popover)
		local forms = { column = false, row = false }
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			local Bd = CollectionLayout.builds(w, h)
			forms[Bd.form] = true
			local check = checker(t, `{dev.name} {math.floor(w)}x{math.floor(h)} ({Bd.form})`)
			local buttons = {}
			for k = 1, 2 do
				for i = 1, 3 do
					table.insert(buttons, Bd.sets[k][i])
					table.insert(buttons, Bd.saves[k][i])
					table.insert(buttons, Bd.clears[k][i])
				end
			end
			local all = { Bd.labels[1], Bd.labels[2] }
			for _, b in buttons do
				table.insert(all, b)
			end
			for i, r in all do
				check(
					`part {i} on the canvas`,
					r.x >= -EPS and r.y >= -EPS and r.x + r.w <= w + EPS and r.y + r.h <= Bd.canvas + EPS
				)
				for j, o in all do
					if j > i then
						check(`parts {i}/{j} 12 px apart`, HudLayout.distance(r, o) >= G - EPS)
					end
				end
			end
			for i, b in buttons do
				check(`button {i} is 48 tall`, math.abs(b.h - 48) < EPS)
				check(`button {i} wide enough`, b.w >= 48 - EPS)
			end
			local boxes = { Bd.labels[1], Bd.labels[2] }
			for k = 1, 2 do
				for i = 1, 3 do
					local card = Bd.cards[k][i]
					check("all slots are the same height", card.box.h == Bd.cards[k][1].box.h)
					if Bd.form == "row" then
						check(
							"both columns align",
							card.box.y == Bd.cards[1][i].box.y and card.box.h == Bd.cards[1][i].box.h
						)
					end
					table.insert(boxes, card.box)
					local items = { card.title, Bd.sets[k][i], Bd.saves[k][i], Bd.clears[k][i], card.effects }
					check("all slots, including unused", #card.tiles == LoadoutLogic.MAX[LoadoutLogic.KINDS[k]])
					for _, tile in card.tiles do
						table.insert(items, tile)
						check("fixed portrait size", tile.w == 48 and tile.h == 48)
					end
					if #card.tiles > 0 then
						table.insert(items, card.caption)
					end
					for a, item in items do
						local box = card.box
						check(
							"item inside card",
							item.x >= box.x
								and item.y >= box.y
								and item.x + item.w <= box.x + box.w + EPS
								and item.y + item.h <= box.y + box.h + EPS
						)
						for b = a + 1, #items do
							local gap = if items[b] == card.caption then 4 else G
							check("members and buttons spaced", HudLayout.distance(item, items[b]) >= gap - EPS)
						end
					end
				end
			end
			for a, box in boxes do
				for b = a + 1, #boxes do
					check("cards and headings separate", HudLayout.distance(box, boxes[b]) >= G - EPS)
				end
			end
			check("Clear fits", lines(UiText.collection.buildClear, Bd.clears[1][1].w - 8) == 1)
			check("Save in one line", lines(UiText.collection.buildSave, Bd.saves[1][1].w - 12) == 1)
			local last = Bd.cards[2][3].box
			check("no extra footer", Bd.canvas == math.max(h, last.y + last.h + 4))
			-- the top row: Show best (spec rev 152: beside the strip's tile on desktop, the
			-- toolbar one row; with the Trades button too, which no longer wraps HD 1080)
			local form = CollectionLayout.choose(w, h, PetInfo.reference(), measure)
			local L = CollectionLayout.panel(w, h, { form = form })
			check("one list action", #L.actions == 1)
			if dev.name == "HD 1080" then
				check("beside the strip and one toolbar row on HD 1080", L.actionsBeside and L.toolRows == 1)
				local TL = CollectionLayout.panel(w, h, { form = form, trades = true })
				check("Trades fits HD 1080's top row", #TL.actions == 2 and TL.actionsBeside and TL.toolRows == 1)
			end
		end
		t.expect(forms.column and forms.row).toBe(true)
		-- a body too short for the column and too narrow for two columns scrolls, every part on the canvas
		for _, size in { { 300, 200 }, { 260, 120 } } do
			local w, h = size[1], size[2]
			local Bd = CollectionLayout.builds(w, h)
			t.expect(Bd.form).toBe("column")
			t.expect(Bd.canvas > h).toBe(true)
			local last = Bd.cards[2][3].box
			local fits = last.y + last.h <= Bd.canvas + EPS and Bd.labels[1].y >= -EPS
			t.expect(`{w}x{h}:{fits}`).toBe(`{w}x{h}:true`)
		end
		t.expect(CollectionLayout.builds(560, 210).form).toBe("column")
		t.expect(CollectionLayout.builds(960, 664).form).toBe("row")
		local desktop = CollectionLayout.builds(960, 664)
		t.expect(desktop.canvas >= desktop.cards[2][3].effects.y + 48).toBe(true)
	end)

	t.test("FOL-06-AC4 engine: PetLoadout through its pipeline (save, apply, missing, trade, refusals)", function()
		local ok0, env = pcall(function()
			return {
				p = QaTarget.player(),
				qa = game:GetService("ServerStorage"):FindFirstChild("QA"),
				running = game:GetService("RunService"):IsRunning(),
			}
		end)
		if not ok0 or not env.running or not env.p or not env.qa then
			t.skip("needs Play with a player")
		end
		local p = env.p :: Player
		local QA = env.qa :: BindableFunction
		local Pets = require(Server.Systems.Pets) :: any
		local Sync = require(Server.Systems.Sync) :: any
		local Exhibit = require(Server.Systems.Exhibit) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Guard = require(Server.Net.Guard) :: any
		local RateLimit = require(Server.Net.RateLimit) :: any
		local Loadouts = require(Server.Systems.Loadouts) :: any
		local REMOTE = LoadoutLogic.REMOTE
		local profile = PlayerData.get(p)
		t.expect(profile ~= nil).toBe(true)
		PlayerData.markQA(p)
		RateLimit.clear(p)
		local saved = {
			pets = PlayerData.deepCopy(profile.pets),
			exhibit = PlayerData.deepCopy(profile.exhibit),
			followers = table.clone(profile.followers),
			followSlots = profile.followSlots,
			album = PlayerData.deepCopy(profile.album),
			stats = PlayerData.deepCopy(profile.stats),
			loadouts = PlayerData.deepCopy(profile.loadouts),
		}
		local rejects: { string } = {}
		local unhook = Guard.onReject(function(who: Player, remote: string, reason: string, count: number)
			if who == p and remote == REMOTE then
				for _ = 1, count do
					table.insert(rejects, reason)
				end
			end
		end)
		-- F-h (Studio batch 2026-12-09): the pipeline steps below send up to four calls in a row, more than
		-- Loadouts.BURST (2 since the rate became 1/s), so the rate limit (it runs first) dropped some. Each
		-- pipeline call gets a fresh bucket; the rate limit has its own step at the end (`burst`).
		local function send(...: any)
			RateLimit.clear(p)
			Guard.dispatch(REMOTE, p, ...)
		end
		local function burst(...: any)
			Guard.dispatch(REMOTE, p, ...)
		end
		local function taken(): string
			local s = table.concat(rejects, ",")
			table.clear(rejects)
			return s
		end
		local ok, err = pcall(function()
			t.expect(Pets.hasRoom(p, 4)).toBe(true)
			local function grant(): string
				local r = Pets.grant(p, { sp = PetsConfig.list[1].id, sz = 1, va = "normal" }, "qa")
				t.expect(r ~= nil).toBe(true)
				return r.id
			end
			local a, b, c, d = grant(), grant(), grant(), grant()
			table.clear(profile.exhibit)
			table.clear(profile.followers)
			t.expect((QA:Invoke("followSlots", p.UserId, 2) :: any).slots).toBe(2)
			Exhibit.refresh(p)

			-- nothing follows: nothing to save; then a and b follow and Follow build 1 saves them
			send("save", "follow", 1)
			t.expect(taken()).toBe("build none")
			profile.followers = { a, b }
			Exhibit.refresh(p)
			send("save", "follow", 1)
			t.expect(list(profile.loadouts.follow[1])).toBe(`{a},{b}`)
			-- c follows instead; applying build 1 brings a and b back in one request
			profile.followers = { c }
			Exhibit.refresh(p)
			send("apply", "follow", 1)
			t.expect(list(profile.followers)).toBe(`{a},{b}`)
			t.expect(taken()).toBe("")

			-- Base: a build with a follower in it puts it on show and it stops following (R40)
			local active = Exhibit.slotCount(p)
			if Exhibit.baseIndex(p) and active >= 2 then
				RateLimit.clear(p)
				profile.loadouts.base[2] = { a, c }
				send("apply", "base", 2)
				t.expect(`{profile.exhibit["1"]},{profile.exhibit["2"]}`).toBe(`{a},{c}`)
				t.expect(list(profile.followers)).toBe(b)
				t.expect(onePlace(profile)).toBe(true)
				send("save", "base", 3)
				t.expect(list(profile.loadouts.base[3])).toBe(`{a},{c}`)
				send("clear", "base", 3)
				t.expect(#profile.loadouts.base[3]).toBe(0)
				t.expect(`{profile.exhibit["1"]},{profile.exhibit["2"]}`).toBe(`{a},{c}`)
				t.expect(list(profile.followers)).toBe(b)
				t.expect(list(profile.loadouts.follow[1])).toBe(`{a},{b}`)
			end

			-- a missing pet is skipped; a pet offered in a trade stays where it is; an empty build refuses
			RateLimit.clear(p)
			profile.loadouts.follow[3] = { "gone-uid", d }
			send("apply", "follow", 3)
			t.expect(table.find(profile.followers, d) ~= nil).toBe(true)
			profile.loadouts.follow[2] = {}
			send("apply", "follow", 2)
			Pets.setTradeLocked(p, { c })
			profile.loadouts.follow[2] = { c }
			send("apply", "follow", 2)
			Pets.setTradeLocked(p, nil)
			t.expect(taken()).toBe("build empty,build empty")
			t.expect(table.find(profile.followers, c)).toBe(nil)

			-- forged calls: refused as "args", nothing changes (the rate limit runs first: `send` gives each
			-- call a fresh bucket, so none of them is a rate drop)
			local before = list(profile.followers)
			send("apply", "follow", 0)
			send("apply", "follow", 1.5)
			send("apply", "follow", NAN)
			send("drop", "follow", 1)
			send("apply", "pets", 1)
			send("apply", "follow", 1, "extra")
			send({}, "follow", 1)
			send("apply", "follow", "1")
			t.expect(taken()).toBe("args,args,args,args,args,args,args,args")
			t.expect(list(profile.followers)).toBe(before)

			-- 10 requests in one held instant: the bucket's burst passes (Loadouts.BURST, the system's own
			-- limit, read here rather than pinned: rev 133 had 2/s burst 4, now 1/s burst 2), the rest are
			-- rate drops; nothing else is refused
			t.expect(Loadouts.RATE > 0 and Loadouts.BURST >= 1 and Loadouts.BURST < 10).toBe(true)
			RateLimit.clear(p)
			local now = os.clock()
			RateLimit.setClock(function()
				return now
			end)
			for _ = 1, 10 do
				burst("apply", "follow", 1)
			end
			RateLimit.setClock(os.clock)
			Guard.flushDrops(p)
			local rate, other = 0, 0
			for _, reason in rejects do
				if reason == "rate" then
					rate += 1
				else
					other += 1
				end
			end
			table.clear(rejects)
			t.expect(rate).toBe(10 - Loadouts.BURST)
			t.expect(other).toBe(0)
		end)
		unhook()
		RateLimit.setClock(os.clock)
		Pets.setTradeLocked(p, nil)
		profile.pets = saved.pets
		table.clear(profile.exhibit)
		for k, v in saved.exhibit do
			profile.exhibit[k] = v
		end
		profile.followers = saved.followers
		profile.followSlots = saved.followSlots
		profile.album = saved.album
		profile.stats = saved.stats
		profile.loadouts = saved.loadouts
		RateLimit.clear(p)
		Sync.petsFull(p)
		Sync.markDirty(p)
		Exhibit.refresh(p)
		if not ok then
			error(err, 0)
		end
	end)
end
