--!strict
-- Bestiary research reveals the unfound (GAME_SPEC §4 Bestiary, spec rev 81; owner 2026-12-04:
-- research must help find the pets the player does not have yet, everything about a found species is
-- shown at once). Pure, offline in Lune (`lune run tools/sim/run_specs.luau BestiaryResearch.spec`;
-- the silhouette test builds models in Lune's DOM) and in Studio:
-- * the reveal table per level for found and unfound species, and the view built from it (ALB-01-AC5);
-- * no level sends an unfound species' id, name, rarity, dex entry, look detail or colours (AC4);
-- * the chance per zone (the zone's full table) and the variant chances add up to 100.00 %;
-- * the silhouette never leaks colour or variant: every part one dark colour, drawn unlit, nothing but
--   parts, on a zone-tinted panel with at least 4.5:1 contrast;
-- * the entry layout on the 13 HUD frames: 48 px swatches at least 12 px apart with their chance under
--   them in 18 px text, the preview big enough for a silhouette, legacy entry geometry plus the current one-page layout (AC7);
-- * the condition texts and the Upgrades row texts (AC6, ZON-04-AC3).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetsConfig = require(Shared.Config.Pets) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local EconomyData = require(Shared.Config.EconomyData) :: any
local UiText = require(Shared.Config.UiText) :: any
local Variants = require(Shared.Config.Variants) :: any
local AlbumLogic = require(Shared.Logic.AlbumLogic) :: any
local BestiaryLayout = require(Shared.Logic.BestiaryLayout) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local UpgradeLogic = require(Shared.Logic.UpgradeLogic) :: any
local PetLook = require(Shared.Logic.PetLook) :: any
local PetDisplay = require(Shared.PetDisplay) :: any

local EPS = 1e-6

-- HUD device frames (as tests/PetsPanel.spec and tests/Cnt02.spec)
local DEVICES: { any } = {
	{ name = "320 px safe width (small portrait phone)", w = 320, h = 548, touch = true },
	{ name = "667x375 phone", w = 666, h = 316, touch = true },
	{ name = "Galaxy A06 800x360", w = 705, h = 280, touch = true },
	{ name = "Galaxy A16", w = 685, h = 280, touch = true },
	{ name = "iPhone 17 Pro", w = 750, h = 323, touch = true },
	{ name = "iPhone 16 Pro Max", w = 832, h = 361, touch = true },
	{ name = "Fire HD 10", w = 959, h = 541, touch = true },
	{ name = "iPad 10th gen", w = 1179, h = 761, touch = true },
	{ name = "Average Windows", w = 1365, h = 710, touch = false },
	{ name = "HD 1080", w = 1919, h = 1021, touch = false },
	{ name = "Console 1080 (Large)", w = 1919, h = 1021, touch = false, large = true },
	{ name = "portrait phone 390x750", w = 390, h = 750, touch = true },
	{ name = "narrow desktop window 560x800", w = 560, h = 800, touch = false },
}

-- The panel body in logical px: HudLayout.card minus HudController's card insets (16 / 64 / 16 / 16).
local function bodyOf(dev: any): (number, number)
	local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
	local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
	local cw, ch = HudLayout.card(l)
	return cw - 32, ch - 80
end

local function profile(fields: { [string]: any }): { [string]: any }
	local p: { [string]: any } = {
		coins = 0,
		album = {},
		pets = {},
		milestones = {},
		embers = 0,
		bestiaryLevel = 0,
		zones = { [Biomes.starter.id] = true },
		stats = { freed = 0 },
	}
	for k, v in fields do
		p[k] = v
	end
	return p
end

local function albumOf(ids: { string }, looks: { [string]: { string } }?): { [string]: any }
	local album: { [string]: any } = {}
	for _, id in ids do
		local v: { [string]: boolean } = {}
		local caught: { string } = if looks and looks[id] then looks[id] else {}
		for _, k in caught do
			v[k] = true
		end
		album[id] = { d = true, v = v }
	end
	return album
end

local function keysOf(t: { [string]: any }): string
	local out = {}
	for k in t do
		table.insert(out, k)
	end
	table.sort(out)
	return table.concat(out, ",")
end

local function setKeys(set: { [string]: boolean }, extra: { string }): string
	local out = table.clone(extra)
	for k in set do
		table.insert(out, k)
	end
	table.sort(out)
	return table.concat(out, ",")
end

-- every string (keys and values) in a payload, recursively
local function strings(value: any, out: { [string]: boolean })
	if type(value) == "string" then
		out[value] = true
	elseif type(value) == "table" then
		for k, v in value do
			strings(k, out)
			strings(v, out)
		end
	end
end

return function(t: any)
	t.test("rev 81 reveal table: found shows all at once, unfound gains a hint per level", function()
		local want = {
			found = {
				[0] = "abilities,chance,cond,desc,dex,looks,name,owned,rarity,zones",
				[1] = "abilities,chance,cond,desc,dex,looks,name,owned,rarity,zones",
				[2] = "abilities,chance,cond,desc,dex,looks,name,owned,rarity,zones",
				[3] = "abilities,chance,cond,desc,dex,looks,name,owned,rarity,zones",
				[4] = "abilities,chance,cond,desc,dex,looks,name,owned,rarity,variants,zones",
			},
			unfound = {
				[0] = "",
				[1] = "sil,zones",
				[2] = "cond,sil,zones",
				[3] = "chance,cond,sil,zones",
				[4] = "abilities,chance,cond,sil,variants,zones",
			},
		}
		for level = 0, AlbumLogic.MAX_LEVEL do
			t.expect(`F{level}:{setKeys(AlbumLogic.reveals(level, true), {})}`).toBe(`F{level}:{want.found[level]}`)
			t.expect(`U{level}:{setKeys(AlbumLogic.reveals(level, false), {})}`).toBe(`U{level}:{want.unfound[level]}`)
		end
		-- out of range reads clamped, NaN as 0
		t.expect(setKeys(AlbumLogic.reveals(9, false), {})).toBe(want.unfound[4])
		t.expect(setKeys(AlbumLogic.reveals(-1, false), {})).toBe("")
		t.expect(setKeys(AlbumLogic.reveals(0 / 0, false), {})).toBe("")
	end)

	t.test("rev 81 the view follows the table for a night and an Aurora species, found and not", function()
		local night = PetsConfig.byId.pine_bat
		local aurora = PetsConfig.byId.aurora_reindeer
		t.expect(night.conditions.time).toBe("night")
		t.expect(aurora.conditions.weather[1]).toBe("aurora")
		for _, foundId in { night.id, aurora.id } do
			local other = if foundId == night.id then aurora else night
			local album = albumOf({ foundId }, { [foundId] = { "frost" } })
			for level = 0, AlbumLogic.MAX_LEVEL do
				local v = AlbumLogic.view(profile({ album = album, bestiaryLevel = level }))
				-- the found one includes personal records even before the first verified catch
				local f = v.entries[PetsConfig.byId[foundId].number]
				t.expect(`L{level}:{keysOf(f)}`)
					.toBe(`L{level}:{setKeys(AlbumLogic.reveals(level, true), { "n", "id", "records" })}`)
				-- the unfound one: n and what the level reveals, nothing else
				local u = v.entries[other.number]
				t.expect(`L{level}:{keysOf(u)}`).toBe(`L{level}:{setKeys(AlbumLogic.reveals(level, false), { "n" })}`)
				if level >= 1 then
					t.expect(u.sil).toBe(true)
					t.expect(u.zones[1].id).toBe(other.biome)
					t.expect(u.zones[1].name).toBe(Biomes.get(other.biome).name)
				end
				if level >= 2 then
					t.expect(u.cond.time).toBe(other.conditions.time)
					t.expect(AlbumLogic.whenText(u.cond))
						.toBe(if other == night then "Night only" else "Aurora Night only")
				end
				if level >= 3 then
					t.expect(u.chance[1].zone).toBe(other.biome)
					t.expect(u.chance[1].h).toBe(AlbumLogic.chanceTable(other.biome)[other.id].h)
				end
				if level >= 4 then
					t.expect(type(u.abilities)).toBe("table")
					local total = 0
					for i, item in u.variants do
						t.expect(item.id).toBe(nil) -- nothing caught: every look a "?"
						t.expect(item.h).toBe(AlbumLogic.variantChances()[i])
						total += item.h
					end
					t.expect(#u.variants).toBe(#AlbumLogic.LOOKS)
					t.expect(total).toBe(AlbumLogic.SCALE)
					-- the found one's caught looks carry their id, the others stay "?"
					local ids = {}
					for _, item in f.variants do
						table.insert(ids, item.id or "?")
					end
					t.expect(table.concat(ids, ",")).toBe("normal,frost,?,?,?,?") -- rev 110 Starfall, rev 147 Radiant last
				end
				-- found: when it appears at every level
				t.expect(AlbumLogic.whenText(f.cond))
					.toBe(if foundId == night.id then "Night only" else "Aurora Night only")
			end
		end
		-- an unconditioned species reads "Any time"
		local plain = PetsConfig.byId[PetsConfig.NUMBERED[1]]
		t.expect(plain.conditions).toBe(nil)
		local v = AlbumLogic.view(profile({ bestiaryLevel = 2 }))
		t.expect(AlbumLogic.whenText(v.entries[1].cond)).toBe("Any time")
	end)

	t.test("rev 81 no level sends an unfound species' id, name or looks; the client draws it by number", function()
		local found = { PetsConfig.NUMBERED[1], PetsConfig.NUMBERED[2] }
		for level = 0, AlbumLogic.MAX_LEVEL do
			local v = AlbumLogic.view(profile({ album = albumOf(found), bestiaryLevel = level }))
			local all: { [string]: boolean } = {}
			strings(v, all)
			local leaks = {}
			for _, sp in PetsConfig.list do
				if not table.find(found, sp.id) then
					for _, s in { sp.id, sp.name, sp.dex, sp.feature, sp.lore } do
						if all[s] then
							table.insert(leaks, `{sp.id}:{s}`)
						end
					end
				end
			end
			-- no variant look id of an uncaught look anywhere (found species caught only "normal")
			for _, look in AlbumLogic.LOOKS do
				if look ~= "normal" and all[look] then
					table.insert(leaks, `look {look}`)
				end
			end
			t.expect(`L{level}:{table.concat(leaks, " ")}`).toBe(`L{level}:`)
		end
	end)

	t.test("rev 81 every species has a chance in its zone; each zone's full table adds up to 100.00 %", function()
		for _, b in Biomes.list do
			local tbl = AlbumLogic.chanceTable(b.id)
			local total, n = 0, 0
			for spId, c in tbl do
				t.expect(PetsConfig.byId[spId].biome).toBe(b.id)
				total += c.h
				n += 1
				t.expect(c.tiny == true).toBe(c.h == 0)
			end
			t.expect(`{b.id}:{total}`).toBe(`{b.id}:{AlbumLogic.SCALE}`)
			-- the same values as rounding the zone's spawn odds directly
			local odds = AlbumLogic.zoneOdds(b.id)
			local list = {}
			for spId, p in odds do
				if p > 0 then
					table.insert(list, PetsConfig.byId[spId])
				end
			end
			table.sort(list, function(a: any, c: any): boolean
				return a.number < c.number
			end)
			local values = {}
			for _, sp in list do
				table.insert(values, odds[sp.id])
			end
			local h = AlbumLogic.hundredths(values)
			for i, sp in list do
				t.expect(tbl[sp.id].h).toBe(h[i])
			end
			t.expect(n).toBe(#list)
		end
		local missing = {}
		for _, sp in PetsConfig.list do
			if AlbumLogic.chanceTable(sp.biome)[sp.id] == nil then
				table.insert(missing, sp.id)
			end
		end
		t.expect(table.concat(missing, ",")).toBe("")
	end)

	t.test("rev 81 variant chances come from EconomyData and add up to 100.00 %", function()
		local h = AlbumLogic.variantChances()
		local byId: { [string]: number } = {}
		local rare = 0
		for _, v in EconomyData.variants do
			-- rev 110: a comet-only look (`source`) is in no new block: 0 here
			if v.id ~= "normal" and v.source == nil then
				byId[v.id] = v.chance
				rare += v.chance
			end
		end
		local total = 0
		for i, look in AlbumLogic.LOOKS do
			local want = if look == "normal" then 1 - rare else byId[look] or 0
			t.expect(math.abs(h[i] / AlbumLogic.SCALE - want) <= 0.0001).toBe(true)
			total += h[i]
		end
		t.expect(total).toBe(AlbumLogic.SCALE)
		-- today's table (EconomyData rev 3): 87.10 / 10.00 / 2.50 / 0.40; Starfall and (rev 147) Radiant 0
		local shown = {}
		for _, x in h do
			table.insert(shown, AlbumLogic.formatPct(x))
		end
		t.expect(table.concat(shown, " ")).toBe("87.10% 10.00% 2.50% 0.40% 0.00% 0.00%")
		-- LOOKS is the swatch order (Variants.ids)
		t.expect(table.concat(AlbumLogic.LOOKS, ",")).toBe(table.concat(Variants.ids, ","))
	end)

	t.test("rev 81 the silhouette never leaks colour or variant (every species, built in the DOM)", function()
		local SIL = BestiaryLayout.SILHOUETTE
		-- the engine stores part colours in 8 bits per channel: compare within half a step
		local function same(a: Color3, b: Color3): boolean
			local e = 0.5 / 255
			return math.abs(a.R - b.R) <= e and math.abs(a.G - b.G) <= e and math.abs(a.B - b.B) <= e
		end
		-- drawn unlit: no directional light, full ambient, so a face renders exactly the part colour
		t.expect(same(SIL.light, Color3.new(0, 0, 0))).toBe(true)
		t.expect(same(SIL.ambient, Color3.new(1, 1, 1))).toBe(true)
		-- dark: relative luminance under 0.05 (the contrast helper against black: under 2:1)
		t.expect(BestiaryLayout.contrast(SIL.color, Color3.new(0, 0, 0)) < 2).toBe(true)
		-- problems of a model that should be the flat silhouette of `id`
		local function flatProblems(id: string, m: Model, bad: { string })
			if m:GetAttribute("Variant") ~= "normal" then
				table.insert(bad, `{id}: model variant {m:GetAttribute("Variant")}`)
			end
			local parts = 0
			for _, d in m:GetDescendants() do
				if not d:IsA("BasePart") then
					table.insert(bad, `{id}: {d.ClassName} {d.Name}`)
					continue
				end
				parts += 1
				local p = d :: BasePart
				if
					not same(p.Color, SIL.color)
					or p.Material ~= Enum.Material.SmoothPlastic
					or p.Transparency ~= 0
					or p.Reflectance ~= 0
				then
					table.insert(bad, `{id}: part {p.Name} is not the flat silhouette`)
				end
			end
			if parts == 0 then
				table.insert(bad, `{id}: no parts`)
			end
		end
		local bad = {}
		for _, sp in PetsConfig.list do
			local look = BestiaryLayout.silhouetteLook(sp.id)
			if not look then
				table.insert(bad, `{sp.id}: no look`)
				continue
			end
			if
				look.variant ~= "normal"
				or look.sparkle ~= nil
				or look.badge ~= 0
				or look.tint == nil
				or not same(look.tint, SIL.color)
			then
				table.insert(bad, `{sp.id}: look carries a variant, sparkle, badge or another tint`)
			end
			local m = PetDisplay.model(look)
			flatProblems(sp.id, m, bad)
			m:Destroy()
			if #bad > 5 then
				break
			end
		end
		t.expect(table.concat(bad, "; ")).toBe("")
		-- the check bites: the same species in its golden look (the preview of a caught pet) fails it
		local id = PetsConfig.NUMBERED[1]
		local golden = PetDisplay.model(PetLook.describe({ sp = id, sz = 1, va = "golden", stars = 1 }, "bestiary"))
		local caught = {}
		flatProblems(id, golden, caught)
		golden:Destroy()
		t.expect(#caught > 0).toBe(true)
		-- the panel behind it: light, tinted by the zone, at least MIN_CONTRAST against the silhouette
		t.expect(BestiaryLayout.MIN_CONTRAST >= 4.5).toBe(true)
		for _, b in Biomes.list do
			local c = BestiaryLayout.contrast(SIL.color, BestiaryLayout.silhouetteBackdrop(b.id))
			if c < BestiaryLayout.MIN_CONTRAST then
				error(`{b.id}: silhouette contrast {c}`)
			end
		end
		t.expect(BestiaryLayout.contrast(SIL.color, BestiaryLayout.silhouetteBackdrop(nil)) >= 4.5).toBe(true)
		-- the check bites: the old dark "?" tile colour would not do
		t.expect(BestiaryLayout.contrast(SIL.color, Color3.fromHex("#223F58")) < 4.5).toBe(true)
	end)

	t.test("one-page research keeps each block on screen and gives unknown species the full preview", function()
		for _, frame in
			{ { 296, 456 }, { 350, 532 }, { 642, 240 }, { 681, 204 }, { 610, 410 }, { 845, 668 }, { 530, 720 } }
		do
			local w, h = frame[1], frame[2]
			for _, labelled in { true, false } do
				local sections: { [string]: number } = { Size = 58, Notes = 58, Collection = 40, Habitat = 76 }
				local p = BestiaryLayout.page(w, h, 6, labelled, true, function(key: string)
					return sections[key]
				end)
				local blocks = { p.preview, p.chip, p.sizes, p.looks, p.notes, p.records, p.habitat }
				for i, a in blocks do
					if a.h == 0 then
						t.expect(a == p.chip).toBe(true)
						continue
					end
					t.expect(a.x >= 0 and a.y >= 0 and a.w > 0 and a.h > 0).toBe(true)
					t.expect((a.x + a.w) * p.scale <= w + EPS and (a.y + a.h) * p.scale <= h + EPS).toBe(true)
					for j, b in blocks do
						if j > i and b.h > 0 then
							t.expect(a.x + a.w <= b.x or b.x + b.w <= a.x or a.y + a.h <= b.y or b.y + b.h <= a.y)
								.toBe(true)
						end
					end
				end
			end
			local unknown = BestiaryLayout.page(w, h, 0, false, false, function()
				return 0
			end)
			t.expect(unknown.preview.w).toBe(w)
			t.expect(unknown.preview.h).toBe(h)
			t.expect(unknown.looks.h).toBe(0)
		end
	end)

	t.test("small portrait reserves full-sized colour buttons while scaling long entries", function()
		local function measure(key: string): number
			if key == "Size" then
				return 18
			end
			return 74
		end
		local p = BestiaryLayout.page(214, 373, 6, true, true, measure)
		t.expect(p.scale < 1 and p.scale > 0).toBe(true)
		t.expect(p.looks.h * p.scale >= 116).toBe(true)
		t.expect((p.looks.y * p.scale + 116) <= 373).toBe(true)
		t.expect(p.looks.y >= p.habitat.y + p.habitat.h).toBe(true)
		local calls = 0
		local trial = BestiaryLayout.page(214, 373, 6, true, true, function(key)
			calls += 1
			return measure(key)
		end, true)
		t.expect(trial.scale).toBe(0)
		t.expect(calls).toBe(4)
	end)

	t.test("rev 81 entry layout on the 13 HUD frames: labelled swatches, preview, scrolling lines", function()
		local S0, G, R = BestiaryLayout.SWATCH, BestiaryLayout.GAP, BestiaryLayout.RING
		t.expect(S0 >= 48).toBe(true)
		t.expect(G >= 12).toBe(true)
		t.expect(BestiaryLayout.TEXT >= 18).toBe(true)
		t.expect(BestiaryLayout.LABEL_H >= BestiaryLayout.TEXT + 4).toBe(true)
		-- the widest chance fits its cell at a generous 0.62 em per character
		local widest = 0
		for _, h in AlbumLogic.variantChances() do
			widest = math.max(widest, #AlbumLogic.formatPct(h))
		end
		t.expect(widest * 0.62 * BestiaryLayout.TEXT <= BestiaryLayout.CELL_W).toBe(true)
		local function problems(S: any, content: number): { string }
			local bad = {}
			for i, r in S.rects do
				local l = S.labels[i]
				if r.w < 48 or r.h < 48 then
					table.insert(bad, `swatch {i} under 48 px`)
				end
				if r.x - R < -EPS or r.x + r.w + R > content + EPS or r.y - R < -EPS then
					table.insert(bad, `swatch {i} ring outside the row`)
				end
				if l.w < BestiaryLayout.CELL_W or l.x < -EPS or l.x + l.w > content + EPS or l.y + l.h > S.h + EPS then
					table.insert(bad, `chance {i} outside the row`)
				end
				if l.y < r.y + r.h + R - EPS then
					table.insert(bad, `chance {i} under the ring`)
				end
				if r.x < l.x - EPS or r.x + r.w > l.x + l.w + EPS then
					table.insert(bad, `swatch {i} not over its chance`)
				end
				for j, o in S.rects do
					local m = S.labels[j]
					if j > i then
						-- swatches (with rings) and chances of two cells never meet: 12 px apart
						local apartX = math.max(o.x - (r.x + r.w), r.x - (o.x + o.w))
						local apartY = math.max(o.y - (r.y + r.h), r.y - (o.y + o.h))
						if math.max(apartX, apartY) < G - EPS then
							table.insert(bad, `swatches {i}-{j} under {G} px apart`)
						end
						local lx = math.max(m.x - (l.x + l.w), l.x - (m.x + m.w))
						local ly = math.max(m.y - (l.y + l.h), l.y - (m.y + m.h))
						if math.max(lx, ly) < G - EPS then
							table.insert(bad, `chances {i}-{j} under {G} px apart`)
						end
						local sx = math.max(m.x - (r.x + r.w + R), (r.x - R) - (m.x + m.w))
						local sy = math.max(m.y - (r.y + r.h + R), (r.y - R) - (m.y + m.h))
						if math.max(sx, sy) < -EPS then
							table.insert(bad, `swatch {i} overlaps chance {j}`)
						end
					end
				end
			end
			return bad
		end
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			local L = BestiaryLayout.compute(w, h)
			local where = `{dev.name} {if L.wide then "pane" else "page"}`
			local p = BestiaryLayout.page(L.detail.w, L.detail.h, 0, false, false, function()
				return 0
			end)
			if math.min(p.preview.w, p.preview.h) < 120 then
				error(`{where}: preview {p.preview.w}x{p.preview.h}`)
			end
			t.expect(L.detail.x >= L.list.x + L.list.w + BestiaryLayout.GAP).toBe(true)
			local S = BestiaryLayout.swatches(L.detail.w, #Variants.ids, true)
			t.expect(#S.rects).toBe(#Variants.ids) -- rev 110: five looks
			t.expect(#S.labels).toBe(#Variants.ids)
			local bad = problems(S, L.detail.w)
			if #bad > 0 then
				error(`{where}: {table.concat(bad, "; ")}`)
			end
		end
		-- unlabelled rows are unchanged (CNT-02: 48 px, exactly 12 px apart) and carry no chances
		local plain = BestiaryLayout.swatches(400, 4)
		t.expect(plain.labels).toBe(nil)
		t.expect(plain.rects[2].x - (plain.rects[1].x + 48)).toBe(G)
		-- the check bites: two cells pushed together, a chance under the ring, a strip too narrow
		local good = BestiaryLayout.swatches(400, 4, true)
		t.expect(#problems(good, 400)).toBe(0)
		local squeezed = { rects = table.clone(good.rects), labels = table.clone(good.labels), h = good.h }
		squeezed.labels[2] = { x = good.labels[1].x + 70, y = good.labels[2].y, w = 72, h = 22 }
		t.expect(#problems(squeezed, 400) > 0).toBe(true)
		local high = { rects = good.rects, labels = table.clone(good.labels), h = good.h }
		high.labels[1] = { x = good.labels[1].x, y = good.rects[1].y + 40, w = 72, h = 22 }
		t.expect(#problems(high, 400) > 0).toBe(true)
		-- a narrow strip wraps into more rows instead of shrinking the targets or the chances
		local narrow = BestiaryLayout.swatches(100, 4, true)
		t.expect(#problems(narrow, 100)).toBe(0)
		t.expect(narrow.h > good.h).toBe(true)
	end)

	t.test("rev 81 player text: when it appears and the Upgrades row in a few words", function()
		t.expect(AlbumLogic.whenText({})).toBe("Any time")
		t.expect(AlbumLogic.whenText(nil)).toBe("Any time")
		t.expect(AlbumLogic.whenText({ time = "night" })).toBe("Night only")
		t.expect(AlbumLogic.whenText({ time = "day" })).toBe("Day only")
		t.expect(AlbumLogic.whenText({ weather = { "aurora" } })).toBe("Aurora Night only")
		local notes = {}
		for level = 0, AlbumLogic.MAX_LEVEL - 1 do
			local note = UpgradeLogic.card({ bestiaryLevel = level, coins = 0 }, "bestiary", nil).note
			table.insert(notes, note)
			-- a few words: at most 32 characters and 5 words, plain ASCII, no explainer sentence
			local words = select(2, string.gsub(note, "%S+", ""))
			if #note > 32 or words > 5 or string.find(note, "[^%w%s:,]") then
				error(`L{level + 1} note "{note}"`)
			end
		end
		t.expect(table.concat(notes, " | ")).toBe(
			"Unfound pets: shape and zone | Unfound pets: when they appear | Unfound pets: chance per zone | Abilities and variant chances"
		)
		t.expect(table.concat(notes, " | ")).toBe(table.concat(UiText.upgrades.bestiaryNotes, " | "))
	end)

	-- Studio 2026-12-05 (main 14678a3): "19.35% of new blocks" for a night species showed the night
	-- share without saying so. The line names the condition in the fewest words, from the entry's own
	-- `cond` (shown from L2, before the chance at L3), so it reveals nothing new.
	t.test("chance line: a species with a condition says when its share holds, in two or three words", function()
		t.expect(AlbumLogic.chanceWhen({})).toBe("")
		t.expect(AlbumLogic.chanceWhen(nil)).toBe("")
		t.expect(AlbumLogic.chanceWhen({ time = "night" })).toBe("at night")
		t.expect(AlbumLogic.chanceWhen({ time = "day" })).toBe("by day")
		t.expect(AlbumLogic.chanceWhen({ weather = { "aurora" } })).toBe("during Aurora Night")
		local c = { zone = "pine", name = "Pine Woods", h = 1935 }
		t.expect(AlbumLogic.chanceLine(c, { time = "night" })).toBe("19.35% of new blocks in Pine Woods at night")
		t.expect(AlbumLogic.chanceLine(c, {})).toBe("19.35% of new blocks in Pine Woods")
		-- every conditioned species, found and unfound at L3 and L4: the line carries its words; an
		-- unconditioned species' line carries none; below L3 an unfound entry has no chance line at all
		local plain = 0
		for _, sp in PetsConfig.list do
			for _, case in { { found = true, level = 0 }, { found = false, level = 3 }, { found = false, level = 4 } } do
				local album = if case.found then albumOf({ sp.id }) else {}
				local e = AlbumLogic.entry(album, sp.number, case.level, nil)
				t.expect(type(e.chance) == "table" and e.cond ~= nil).toBe(true)
				local line = AlbumLogic.chanceLine(e.chance[1], e.cond)
				local when = AlbumLogic.chanceWhen(PetsConfig.CONDITIONS[sp.id])
				if PetsConfig.CONDITIONS[sp.id] then
					-- RAR-01-AC6 (integration 3): a Legendary-or-rarer line ends with its rest after a
					-- comma; the condition words come right before it
					local rest = e.chance[1].rest
					local base = line
					if type(rest) == "string" then
						local tail = ", " .. rest
						t.expect(`{sp.id} rest last {string.sub(line, -#tail) == tail}`).toBe(`{sp.id} rest last true`)
						base = string.sub(line, 1, #line - #tail)
					end
					t.expect(`{sp.id} {when ~= "" and string.sub(base, -#when) == when}`).toBe(`{sp.id} true`)
					local words = select(2, string.gsub(when, "%S+", ""))
					t.expect(`{sp.id} words {words <= 3}`).toBe(`{sp.id} words true`)
				else
					t.expect(`{sp.id} {line == AlbumLogic.chanceLine(e.chance[1], nil)}`).toBe(`{sp.id} true`)
					plain += 1
				end
			end
			local low = AlbumLogic.entry({}, sp.number, 2, nil)
			t.expect(low.chance).toBe(nil)
		end
		t.expect(plain > 0).toBe(true)
		-- player text: plain ASCII, no middle dot
		for _, w in UiText.bestiary.chanceWhen do
			t.expect(string.find(w, "[^%w%s%%]") == nil).toBe(true)
		end
	end)
end
