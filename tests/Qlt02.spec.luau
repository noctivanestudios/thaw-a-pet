--!strict
-- QLT-02: Spark at a glance (GAME_SPEC R26, R7, R23, §8 Spark, §11, §13; spec rev 39).
-- Unit (pure Shared modules; offline in Lune: `lune run tools/sim/run_specs.luau Qlt02.spec`):
--   AC1 the texts for all nine grades (owner 2026-12-04: short, no middle dot: "Spark B, +7% income",
--       "Spark B", "Best Spark: B", "Name  B"), no size line (rev 51) and the Spark line Spark
--       only, the tier marks (F-C- plain, C-B small, A/S bright, S+ shimmer), readable colours
--       (text on the plate >= 4.5:1, marks >= 3:1) that are never a rarity colour; the Pets card
--       corners (plate, badges, tick) never touch and keep 12 px from the plate; the Keep best step
--       on all 13 HUD frames; every new string passes the glyph rule;
--   AC3 Keep best with K 1 / 3 / 6, the rarity cap and the S / S+ tick on a fixture collection, and the
--       confirm step's warning counts;
--   AC4 TitleLogic: Bright Eye, Spark Scholar and Pristine Finder at their exact thresholds, never
--       lost, the secret one hidden until earned;
--   AC5 the glint pick: at most 20, the nearest S / S+ within range, none with Low effects; the S+
--       rare-find rule.
-- Engine (Play with a player; skipped otherwise):
--   AC2 Rewards.grant's reveal (rev 45: no Spark explainer): Best yet! only when a catch beats
--       the species best, one SparkBest per new best, PetCaught carries the grade;
--   AC3 the server re-checks a Keep best selection under PetRelease (a locked or following pet stays).

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SparkView = require(Shared.Logic.SparkView) :: any
local SparkLogic = require(Shared.Logic.SparkLogic) :: any
local SparkDisplay = require(Shared.Config.SparkDisplay) :: any
local PetInfo = require(Shared.Logic.PetInfo) :: any
local PetLogic = require(Shared.Logic.PetLogic) :: any
local TitleLogic = require(Shared.Logic.TitleLogic) :: any
local Titles = require(Shared.Config.Titles) :: any
local CollectionLayout = require(Shared.Logic.CollectionLayout) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local UiText = require(Shared.Config.UiText) :: any

local EPS = 1e-6
local NAN = 0 / 0
local LETTERS = { "F", "D", "C-", "C", "C+", "B", "A", "S", "S+" }
local PERCENT = { -15, -10, -4, 0, 3, 7, 13, 20, 25 }
local TIERS = { "plain", "plain", "plain", "small", "small", "small", "bright", "bright", "shimmer" }
local ART_H = 76 -- CollectionController's card icon height

-- HUD device frames (as tests/PetsPanel.spec).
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

local function service(name: string): any
	local ok, s = pcall(function()
		return game:GetService(name)
	end)
	return if ok then s else nil
end

local function livePlayer(t: any): any
	local RunService = service("RunService")
	local p = QaTarget.player()
	if not (RunService and RunService:IsRunning() and p) then
		t.skip("needs Play with a player")
	end
	return p
end

-- The real grant path can also mark first catch, advance Mastery and award
-- account-bound achievement items. Neither smoke case may keep those writes.
local function snapshotProgress(profile: any, playerData: any): () -> ()
	local fields = {
		"pets",
		"exhibit",
		"followers",
		"followSlots",
		"album",
		"milestones",
		"collector",
		"stats",
		"ftue",
		"speciesRecords",
		"achievements",
		"titles",
		"style",
		"earnedItems",
		"earnedStats",
		"boosts",
		"bestiaryLevel",
		"huddles",
	}
	local saved: { [string]: any } = {}
	for _, key in fields do
		saved[key] = playerData.deepCopy(profile[key])
	end
	return function()
		for _, key in fields do
			profile[key] = saved[key]
		end
	end
end

local function bodyOf(dev: any): (number, number)
	local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
	local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
	local cw, ch = HudLayout.card(l)
	return cw - 32, ch - 80
end

local function checker(t: any, tag: string): (string, boolean) -> ()
	return function(what: string, ok: boolean)
		t.expect(`{tag} {what}:{ok}`).toBe(`{tag} {what}:true`)
	end
end

local function inside(r: any, w: number, h: number): boolean
	return r.x >= -EPS and r.y >= -EPS and r.x + r.w <= w + EPS and r.y + r.h <= h + EPS and r.w >= 0 and r.h >= 0
end

-- Lines a text wraps to at 18 px (0.5 em a character, a conservative stand-in for the body font).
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

-- Relative luminance (sRGB), as Theme.luminance (Theme itself needs Font, which Lune lacks).
local function luminance(c: Color3): number
	local function lin(v: number): number
		return if v <= 0.04045 then v / 12.92 else ((v + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * lin(c.R) + 0.7152 * lin(c.G) + 0.0722 * lin(c.B)
end

local function contrast(a: Color3, b: Color3): number
	local la, lb = luminance(a), luminance(b)
	return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end

local function colorDistance(a: Color3, b: Color3): number
	return math.sqrt((a.R - b.R) ^ 2 + (a.G - b.G) ^ 2 + (a.B - b.B) ^ 2)
end

-- The glyph rule of tests/Ui.spec for these strings: plain ASCII (no middle dot, no bullet).
local function plain(s: string): boolean
	for _, code in utf8.codes(s) do
		if code > 126 or code == 0xB7 or code == 0x2022 then
			return false
		end
	end
	return true
end

local function speciesOf(rarity: string, skip: number?): string
	local n = 0
	for _, sp in PetsConfig.list do
		if sp.rarity == rarity then
			n += 1
			if n > (skip or 0) then
				return sp.id
			end
		end
	end
	error(`no {rarity} species`)
end

return function(t: any)
	t.test("QLT-02-AC1 texts: every grade, Spark's modifier only, no middle dot", function()
		t.expect(SparkDisplay.SHOW_IN_BESTIARY).toBe(false)
		t.expect(SparkDisplay.SHOW_ON_BLOCK).toBe(false)
		t.expect(SparkLogic.COUNT).toBe(9)
		for sk = 1, 9 do
			local L, p = LETTERS[sk], PERCENT[sk]
			t.expect(SparkView.letter(sk)).toBe(L)
			t.expect(SparkView.percent(sk)).toBe(p)
			local value = if p == 0 then L else `{L}, {if p > 0 then "+" else "-"}{math.abs(p)}% income`
			t.expect(SparkView.value(sk)).toBe(value)
			t.expect(SparkView.line(sk)).toBe(`Spark {value}`)
			t.expect(SparkView.chip(sk)).toBe(`Spark {L}`)
			t.expect(string.format(UiText.bestiary.recordSpark, L)).toBe(`Best Spark {L}`)
			t.expect(SparkView.best(sk)).toBe(`Best Spark: {L}`)
			t.expect(SparkView.tag("Birchling Fawn", sk)).toBe(`Birchling Fawn  {L}`)
			t.expect(SparkView.tier(sk)).toBe(TIERS[sk])
			for _, s in { SparkView.value(sk), SparkView.line(sk), SparkView.chip(sk), SparkView.best(sk) } do
				t.expect(`{s} plain:{plain(s)}`).toBe(`{s} plain:true`)
			end
		end
		-- the owner's examples
		t.expect(SparkView.line(6)).toBe("Spark B, +7% income")
		t.expect(SparkView.value(1)).toBe("F, -15% income")
		-- no grade: nothing shown
		for _, bad in { nil, 0, 10, 4.5, NAN, "7", -1 } :: { any } do
			t.expect(SparkView.letter(bad)).toBe(nil)
			t.expect(SparkView.value(bad)).toBe("")
			t.expect(SparkView.line(bad)).toBe("")
			t.expect(SparkView.chip(bad)).toBe("")
			t.expect(SparkView.best(bad)).toBe("")
			t.expect(SparkView.tag("Fernfox", bad)).toBe("Fernfox")
			t.expect(SparkView.percent(bad)).toBe(0)
		end
	end)

	-- rev 51 (owner): the rolled size is visual only, so there is no size line; the Spark line is the
	-- first line and gives Spark's own modifier only
	t.test("QLT-02-AC1 no size line (rev 51), the Spark line Spark only", function()
		local sp = PetsConfig.list[1]
		t.expect((PetInfo :: any).sizeText).toBe(nil)
		for sk = 1, 9 do
			t.expect(SparkView.value(sk)).toBe(if PERCENT[sk] == 0 then LETTERS[sk] else SparkView.value(sk))
		end
		local pets: { [string]: any } =
			{ a = { id = "a", sp = sp.id, sz = 1.3, va = "normal", stars = 1, sk = 9, bd = false } }
		local view = PetInfo.describe("a", {
			pets = pets,
			exhibit = {},
			slots = 4,
			followers = {},
			incomeMult = 1,
			date = function(_at: number): string
				return ""
			end,
		})
		for _, row in view.rows do
			t.expect(row.key ~= "size").toBe(true)
		end
		t.expect(view.rows[1].key).toBe("spark")
		t.expect(view.rows[1].value).toBe("S+, +25% income")
		t.expect(view.spark).toBe(9)
		-- spec rev 152: a grade without a modifier is the chip alone (the line would repeat it)
		for sk = 1, 9 do
			if SparkView.percent(sk) == 0 then
				pets.a.sk = sk
				local v = PetInfo.describe("a", {
					pets = pets,
					exhibit = {},
					slots = 4,
					followers = {},
					incomeMult = 1,
					date = function(_at: number): string
						return ""
					end,
				})
				t.expect(v.spark).toBe(sk)
				for _, r in v.rows do
					t.expect(r.key ~= "spark").toBe(true)
				end
			end
		end
		-- a pet without a grade has no Spark line (and no chip)
		pets.a.sk = nil
		local plainView = PetInfo.describe("a", {
			pets = pets,
			exhibit = {},
			slots = 4,
			followers = {},
			incomeMult = 1,
			date = function(_at: number): string
				return ""
			end,
		})
		t.expect(plainView.spark).toBe(nil)
		for _, r in plainView.rows do
			t.expect(r.key ~= "spark").toBe(true)
		end
		-- the label column fits "Spark"
		t.expect(UiText.collection.stat.spark).toBe("Spark")
	end)

	t.test("QLT-02-AC1 plate look: tier marks, readable colours, never a rarity colour", function()
		local C = SparkDisplay.colors
		for sk = 1, 9 do
			local s = SparkView.style(sk)
			t.expect(s.tier).toBe(TIERS[sk])
			t.expect(s.fill).toBe(C.fill) -- one neutral plate for every grade
			t.expect(s.shimmer).toBe(sk == 9)
			t.expect(s.mark == nil).toBe(TIERS[sk] == "plain")
			t.expect(s.markShare > 0).toBe(TIERS[sk] ~= "plain")
			t.expect(contrast(s.text, s.fill) >= 4.5).toBe(true)
			if s.mark then
				t.expect(contrast(s.mark, s.fill) >= 3).toBe(true)
			end
			if s.tier ~= "plain" then
				t.expect(contrast(s.rim, s.fill) >= 3).toBe(true)
			end
		end
		-- marks grow with the tier: plain none, small, bright, shimmer (G2 judge 2026-12-10: S+ steps up too)
		t.expect(SparkView.markSize(1, 24)).toBe(0)
		t.expect(SparkView.markSize(4, 24) > 0).toBe(true)
		t.expect(SparkView.markSize(7, 24) > SparkView.markSize(4, 24)).toBe(true)
		t.expect(SparkView.markSize(9, 24) > SparkView.markSize(7, 24)).toBe(true)
		t.expect(SparkView.plateWidth(1, 10, 24)).toBe(2 * SparkDisplay.PAD + 10)
		t.expect(SparkView.plateWidth(9, 10, 24)).toBe(2 * SparkDisplay.PAD + 10 + SparkView.markExtra(9, 24))
		-- neutral: the fill, rims and marks are none of the rarity colours
		local own = { C.fill, C.text, C.fillShimmer, C.halo }
		for _, c in C.rim do
			table.insert(own, c)
		end
		for _, c in C.mark do
			table.insert(own, c)
		end
		for _, r in Rarities.list do
			for i, c in own do
				t.expect(`{r.id} vs {i}:{colorDistance(c, r.color) >= 0.15}`).toBe(`{r.id} vs {i}:true`)
			end
		end
		-- rev 45 (owner): a wild block never shows or replicates its grade; only a caught pet does
		t.expect(SparkDisplay.SHOW_ON_BLOCK).toBe(false)
	end)

	-- G2 judge 2026-12-10: the detail plates "Spark C", "C+", "A" and "S+" looked almost the same in stills.
	-- C and C+ share the small tier (AC1: "C-B a small mark"); small, bright and shimmer must read apart.
	t.test("QLT-02-AC1 tier marks read apart in a still: each step changes two or more cues", function()
		local C = SparkDisplay.colors
		local function cues(sk: number): { [string]: any }
			local s = SparkView.style(sk)
			return {
				mark = s.markShare,
				markColor = if s.mark then s.mark:ToHex() else "none",
				rim = s.rim:ToHex(),
				rimThickness = s.rimThickness,
				halo = s.haloShare,
				sheen = if s.fill2 then s.fill2:ToHex() else "none",
			}
		end
		local function differences(a: number, b: number): number
			local x, y = cues(a), cues(b)
			local n = 0
			for k, v in x do
				if y[k] ~= v then
					n += 1
				end
			end
			return n
		end
		-- the tiers by grade: F plain, C small, A bright, S+ shimmer
		local F, Cg, A, Splus = 1, 4, 7, 9
		t.expect(differences(F, Cg) >= 2).toBe(true)
		t.expect(differences(Cg, A) >= 3).toBe(true)
		t.expect(differences(A, Splus) >= 3).toBe(true) -- besides the moving sweep
		t.expect(differences(4, 5)).toBe(0) -- C and C+: one tier (AC1)
		t.expect(differences(7, 8)).toBe(0) -- A and S: one tier (AC1)
		-- every cue grows with the tier
		local order = { F, Cg, A, Splus }
		for i = 2, #order do
			local lo, hi = SparkView.style(order[i - 1]), SparkView.style(order[i])
			t.expect(hi.rimThickness > lo.rimThickness).toBe(true)
			t.expect(hi.markShare > lo.markShare).toBe(true)
			t.expect(hi.haloShare >= lo.haloShare).toBe(true)
		end
		-- the halo only behind a bright mark, inside the plate; the S+ sheen keeps the text readable
		for sk = 1, 9 do
			local s = SparkView.style(sk)
			t.expect(s.haloShare == 0 or (s.haloShare > s.markShare and s.haloShare <= 1)).toBe(true)
			if s.fill2 then
				t.expect(contrast(s.text, s.fill2) >= 4.5).toBe(true)
				t.expect(contrast(s.mark :: Color3, s.fill2) >= 3).toBe(true)
			end
		end
		t.expect(SparkView.style(9).fill2 ~= nil and SparkView.style(8).fill2 == nil).toBe(true)
		t.expect(C.fillShimmer ~= C.fill).toBe(true)
	end)

	t.test("QLT-02-AC1 Pets card corners: plate top right, badges clear by 12 px, tick clear", function()
		local G = CollectionLayout.GAP
		local textW = 0.62 * 18 -- a conservative 18 px display font character
		-- spec rev 152: the cards show the grade in release mode only, with at most two badges (stars 36 px,
		-- lock 24 px; the on-show badge became the follow toggle's pedestal, the follower badge went in rev 126)
		local badgeSets = { {}, { 24 }, { 36 }, { 36, 24 } }
		local INSET = CollectionLayout.CARD_INSET
		for _, cellW in { CollectionLayout.CELL_MIN, CollectionLayout.CELL_W, 180, CollectionLayout.CELL_MAX } do
			for sk = 0, 9 do
				local plateW = if sk == 0
					then 0
					else SparkView.plateWidth(sk, textW * #LETTERS[sk], CollectionLayout.PLATE_H)
				for _, widths in badgeSets do
					local check = checker(t, `cell {cellW} grade {sk} badges {#widths}`)
					local K = CollectionLayout.cardCorners(cellW, ART_H, plateW, widths, true)
					check("plate at the top right", math.abs(K.plate.x + K.plate.w - (cellW - INSET)) < EPS)
					check("plate inside", K.plate.x >= INSET - EPS)
					check("tick inside the art", K.check.y >= 4 - EPS and K.check.y + K.check.h <= 4 + ART_H + EPS)
					check("tick inside the card", inside(K.check, cellW, 4 + ART_H))
					for i, b in K.badges do
						check(`badge {i} inside`, b.x >= INSET - EPS and b.x + b.w <= cellW - INSET + EPS)
						check(`badge {i} clear of the tick`, not HudLayout.overlaps(b, K.check))
						if plateW > 0 then
							check(`badge {i} 12 px from the plate`, HudLayout.distance(b, K.plate) >= G - EPS)
						end
						for j, d in K.badges do
							if j > i then
								check(`badges {i}/{j} apart`, not HudLayout.overlaps(b, d))
							end
						end
					end
					if plateW > 0 then
						check("plate 12 px from the tick", HudLayout.distance(K.plate, K.check) >= G - EPS)
					end
				end
			end
		end
	end)

	t.test("QLT-02-AC3 Keep best step fits every frame: 48 px buttons, 12 px gaps, texts fit", function()
		local G = CollectionLayout.GAP
		local longestRarity = ""
		for _, r in Rarities.list do
			if #r.name > #longestRarity then
				longestRarity = r.name
			end
		end
		local T = UiText.collection
		local rarityText = string.format(T.keepUpTo, longestRarity)
		local preview = string.format(T.keepPreview, 6, PetLogic.MAX_RELEASE)
		local forms = { column = false, row = false }
		for _, dev in DEVICES do
			local w, h = bodyOf(dev)
			local K = CollectionLayout.keep(w, h)
			forms[K.form] = true
			local check = checker(t, `{dev.name} ({K.form})`)
			local buttons = { K.keeps[1], K.keeps[2], K.keeps[3], K.rarity, K.top, K.cancel, K.select }
			local all = { K.title, K.preview }
			for _, b in buttons do
				table.insert(all, b)
			end
			for i, r in all do
				check(`part {i} inside the body`, inside(r, w, h))
				for j, o in all do
					if j > i then
						check(`parts {i}/{j} 12 px apart`, HudLayout.distance(r, o) >= G - EPS)
					end
				end
			end
			for i, b in buttons do
				check(`button {i} is 48 tall`, math.abs(b.h - 48) < EPS)
			end
			for i = 1, 3 do
				check(`Keep {i} wide enough`, K.keeps[i].w >= CollectionLayout.KEEP_MIN - EPS)
			end
			check("rarity text in two lines", lines(rarityText, K.rarity.w - 16) <= 2)
			check("S / S+ tick text in two lines", lines(T.keepTop, K.top.w - 40) <= 2)
			check("preview in its box", lines(preview, K.preview.w - 8) * 18 <= K.preview.h + EPS)
			check("no scrolling on a HUD frame", math.abs(K.canvas - h) < EPS)
		end
		t.expect(forms.column and forms.row).toBe(true)
		-- a body too short for the column and too narrow for two columns scrolls: every part on the
		-- canvas, none above it, the canvas taller than the body (review finding)
		for _, size in { { 300, 200 }, { 260, 120 }, { 430, 250 } } do
			local w, h = size[1], size[2]
			local K = CollectionLayout.keep(w, h)
			local parts = { K.title, K.preview, K.rarity, K.top, K.cancel, K.select, K.keeps[1], K.keeps[3] }
			local fits = K.canvas >= h - EPS
			for _, r in parts do
				fits = fits and r.y >= -EPS and r.y + r.h <= K.canvas + EPS and r.x >= -EPS and r.x + r.w <= w + EPS
			end
			t.expect(`{w}x{h} on the canvas:{fits}`).toBe(`{w}x{h} on the canvas:true`)
			t.expect(K.form).toBe("column")
			t.expect(K.canvas > h).toBe(true)
		end
		-- the release header has four actions now (Keep best, Select all, Cancel, Release N)
		t.expect(CollectionLayout.RELEASE_ACTIONS).toBe(4)
	end)

	t.test("QLT-02-AC3 Keep best: beyond the top K by income, never protected, capped by rarity and S / S+", function()
		local common = speciesOf("common")
		local epicSp = speciesOf("epic")
		local pets: { [string]: any } = {}
		local function add(id: string, sp: string, va: string, inc: number, sk: number, extra: any?)
			local r = { id = id, sp = sp, sz = 1, va = va, stars = 1, sk = sk, inc = inc, bd = false }
			if extra then
				for k, v in extra do
					r[k] = v
				end
			end
			pets[id] = r
		end
		-- 12 pets of one species and variant (p01 earns most), mixed grades, protections
		add("p01", common, "normal", 120, 6)
		add("p02", common, "normal", 110, 8) -- an S among the top 3: kept anyway
		add("p03", common, "normal", 100, 5)
		add("p04", common, "normal", 90, 4, { lk = true }) -- locked
		add("p05", common, "normal", 80, 4) -- on show
		add("p06", common, "normal", 70, 8) -- S
		add("p07", common, "normal", 60, 3) -- following
		add("p08", common, "normal", 50, 2) -- offered in a trade
		add("p09", common, "normal", 40, 9) -- S+
		add("p10", common, "normal", 30, 5)
		add("p11", common, "normal", 20, 1)
		add("p12", common, "normal", 10, 6)
		-- another variant of the same species: its own group
		add("g01", common, "golden", 5, 4)
		add("g02", common, "golden", 4, 4)
		-- an Epic species: above "up to Rare"
		for i = 1, 5 do
			add(`e0{i}`, epicSp, "normal", 200 - i, 4)
		end
		local guards = { exhibit = { p05 = true }, followers = { p07 = true }, trade = { p08 = true } }
		local function incomeOf(rec: any): number
			return rec.inc
		end
		local rare = Rarities.byId.rare.tier
		local epic = Rarities.byId.epic.tier
		local function pick(keep: number, upTo: number, top: boolean, within: any?): string
			return table.concat(
				PetLogic.keepBest(pets, guards, { keep = keep, upTo = upTo, top = top }, incomeOf, within),
				","
			)
		end
		-- AC3: K = 3 up to Rare: exactly the free pets beyond the top 3, lowest income first
		t.expect(pick(3, rare, false)).toBe("p12,p11,p10")
		-- with the S / S+ tick
		t.expect(pick(3, rare, true)).toBe("p12,p11,p10,p09,p06")
		-- up to Epic: the Epic pets beyond their top 3 join
		t.expect(pick(3, epic, false)).toBe("p12,p11,p10,e05,e04")
		-- K = 1 and K = 6
		t.expect(pick(1, rare, false)).toBe("g02,p12,p11,p10,p03")
		t.expect(pick(6, rare, false)).toBe("p12,p11,p10")
		t.expect(pick(SparkDisplay.KEEP_DEFAULT, Rarities.byId[SparkDisplay.KEEP_RARITY].tier, false))
			.toBe("p12,p11,p10")
		-- only the shown cards are selected (ranking still counts every owned pet)
		t.expect(pick(3, rare, false, { p12 = true, p01 = true })).toBe("p12")
		-- never a protected pet, whatever the options
		for _, keep in { 0, 1, 3, 6 } do
			for _, id in PetLogic.keepBest(pets, guards, { keep = keep, upTo = 99, top = true }, incomeOf) do
				t.expect(id ~= "p04" and id ~= "p05" and id ~= "p07" and id ~= "p08").toBe(true)
			end
		end
		t.expect(SparkDisplay.KEEP_CHOICES[1] == 1 and SparkDisplay.KEEP_CHOICES[2] == 3).toBe(true)
		t.expect(SparkDisplay.KEEP_CHOICES[3]).toBe(6)
		t.expect(SparkDisplay.KEEP_DEFAULT).toBe(3)

		-- the confirm step warns about S / S+ like Epic and rarer (one pet counts once)
		local e, s, either = PetLogic.warnCounts(pets, { "p06", "p09", "e01", "p12", "zz" })
		t.expect(e).toBe(1)
		t.expect(s).toBe(2)
		t.expect(either).toBe(3)
		pets.e02.sk = 9
		local e2, s2, either2 = PetLogic.warnCounts(pets, { "e02" })
		t.expect(e2 == 1 and s2 == 1 and either2 == 1).toBe(true)
		t.expect(SparkView.warns(8) and SparkView.warns(9)).toBe(true)
		t.expect(SparkView.warns(7) or SparkView.warns(nil)).toBe(false)
	end)

	t.test("QLT-02-AC4 Spark titles: exact thresholds, never lost, Pristine Finder secret", function()
		local bright, scholar, pristine = Titles.byId.brightEye, Titles.byId.sparkScholar, Titles.byId.pristineFinder
		t.expect(bright ~= nil and scholar ~= nil and pristine ~= nil).toBe(true)
		t.expect(pristine.secret).toBe(true)
		t.expect(bright.secret or scholar.secret).toBe(false)
		local function profile(byGrade: any, bests: { any }?): any
			local album = {}
			local list: { any } = bests or {}
			for i, b in list do
				album[`sp{i}`] = { d = true, b = b }
			end
			return { stats = { byGrade = byGrade }, album = album, pets = {} }
		end
		-- Bright Eye: 10 catches at S or better (S+ counts)
		t.expect(TitleLogic.earned(profile({ ["8"] = 9 }), bright)).toBe(false)
		t.expect(TitleLogic.earned(profile({ ["8"] = 9, ["7"] = 50 }), bright)).toBe(false)
		t.expect(TitleLogic.earned(profile({ ["8"] = 9, ["9"] = 1 }), bright)).toBe(true)
		t.expect(TitleLogic.earned(profile({ ["8"] = 10 }), bright)).toBe(true)
		local have, need = TitleLogic.progress(profile({ ["8"] = 4 }), bright)
		t.expect(have == 4 and need == 10).toBe(true)
		-- Spark Scholar: a best of A or better on 30 species
		local bests: { number } = {}
		for i = 1, 29 do
			bests[i] = if i % 3 == 0 then 9 elseif i % 2 == 0 then 8 else 7
		end
		bests[30] = 6
		t.expect(TitleLogic.earned(profile({}, bests), scholar)).toBe(false)
		bests[30] = 7
		t.expect(TitleLogic.earned(profile({}, bests), scholar)).toBe(true)
		-- Pristine Finder: any S+, hidden until then
		local none = profile({ ["8"] = 40 })
		t.expect(TitleLogic.earned(none, pristine)).toBe(false)
		t.expect(TitleLogic.visible(none, pristine)).toBe(false)
		t.expect(TitleLogic.visible(none, bright)).toBe(true)
		local one = profile({ ["9"] = 1 })
		t.expect(TitleLogic.earned(one, pristine)).toBe(true)
		t.expect(TitleLogic.visible(one, pristine)).toBe(true)
		-- never lost: the rules read catch counters and the album best, which release and trade keep
		local p = profile({ ["8"] = 10, ["9"] = 1 }, bests)
		p.pets = { a = { sp = "x", sk = 9 } }
		local before = table.concat(TitleLogic.earnedIds(p), ",")
		t.expect(before).toBe("brightEye,sparkScholar,pristineFinder")
		p.pets = {} -- released or traded away
		t.expect(table.concat(TitleLogic.earnedIds(p), ",")).toBe(before)
		-- garbage counters count nothing and never throw
		local junk = profile({ ["9"] = NAN, ["8"] = -5, x = 3, ["7"] = "4" }, { 0, 10, NAN :: any })
		t.expect(#TitleLogic.earnedIds(junk)).toBe(0)
		t.expect(#TitleLogic.earnedIds({})).toBe(0)
		for _, title in Titles.list do
			t.expect(plain(title.name) and plain(title.how)).toBe(true)
		end
	end)

	t.test("QLT-02-AC5 glints: at most 20, the nearest S / S+ in range, none with Low effects", function()
		t.expect(SparkDisplay.GLINT_MAX).toBe(20)
		t.expect(SparkDisplay.GLINT_FROM).toBe(8)
		local list = {}
		-- 40 S / S+ pets 3 studs apart (out to 120), 10 A pets nearer still, 5 beyond range
		for i = 1, 40 do
			table.insert(list, { key = string.format("g%02d", i), pos = Vector3.new(i * 3, 0, 0), sk = 8 + i % 2 })
		end
		for i = 1, 10 do
			table.insert(list, { key = string.format("a%02d", i), pos = Vector3.new(0, 0, i), sk = 7 })
		end
		for i = 1, 5 do
			table.insert(list, { key = string.format("f%02d", i), pos = Vector3.new(0, 125 + i, 0), sk = 9 })
		end
		table.insert(list, { key = "nan", pos = Vector3.new(NAN, 0, 0), sk = 9 })
		local on = SparkView.glints(list, Vector3.zero, false)
		local n = 0
		for key in on do
			n += 1
			local i = tonumber(string.sub(key, 2))
			t.expect(string.sub(key, 1, 1) == "g" and i ~= nil and (i :: number) <= 20).toBe(true)
		end
		t.expect(n).toBe(20)
		-- none with Low effects
		t.expect(next(SparkView.glints(list, Vector3.zero, true))).toBe(nil)
		-- fewer candidates than the budget: every one in range
		local few = SparkView.glints({ list[1], list[2], list[41] }, Vector3.zero, false)
		t.expect(few.g01 and few.g02 and few.a01 == nil).toBe(true)
		-- ties pick the same keys every time
		local tie = {}
		for i = 1, 25 do
			table.insert(tie, { key = string.format("t%02d", 26 - i), pos = Vector3.new(10, 0, 0), sk = 8 })
		end
		local a, b = SparkView.glints(tie, Vector3.zero, false), SparkView.glints(tie, Vector3.zero, false)
		for i = 1, 25 do
			local key = string.format("t%02d", i)
			t.expect(a[key] == b[key] and (a[key] == true) == (i <= 20)).toBe(true)
		end
	end)

	t.test("QLT-02-AC2 rules: the rare-find banner requires Mythic+ even for S+", function()
		t.expect(SparkView.rareFind(Rarities.byId.mythic.tier, 1)).toBe(true)
		-- rev 45 amendment (owner): rarity alone, an S+ grade no longer announces
		t.expect(SparkView.rareFind(Rarities.byId.legendary.tier, 9)).toBe(false)
		t.expect(SparkView.rareFind(Rarities.byId.legendary.tier, 8)).toBe(false)
		t.expect(SparkView.rareFind(Rarities.byId.common.tier, 9)).toBe(false)
		t.expect(SparkView.rareFind(Rarities.byId.common.tier, nil)).toBe(false)
		t.expect(Rarities.byId.mythic.tier).toBe(SparkDisplay.RARE_FIND_TIER)
		-- the Best yet! text; rev 45 (owner): no Spark explainer on the reveal card
		t.expect(UiText.spark.bestYet).toBe("Best yet!")
		t.expect((UiText.spark :: any).intro).toBe(nil)
	end)

	t.test("QLT-02 strings pass the glyph rule (no middle dot, no bullet)", function()
		for key, s in UiText.spark do
			t.expect(`spark.{key}:{plain(s)}`).toBe(`spark.{key}:true`)
		end
		local T = UiText.collection
		for _, key in
			{ "keepBest", "keepTitle", "keepN", "keepUpTo", "keepTop", "keepPreview", "keepNone", "keepSelect" }
		do
			t.expect(`collection.{key}:{type(T[key]) == "string" and plain(T[key])}`).toBe(`collection.{key}:true`)
		end
		for _, key in { "confirmSpark", "confirmBoth" } do
			t.expect(`collection.{key}:{plain(T[key])}`).toBe(`collection.{key}:true`)
		end
	end)

	t.test("QLT-02-AC2 engine: Best yet! only on a new best, one SparkBest, PetCaught grade", function()
		local p = livePlayer(t)
		local Server = ServerScriptService.Server
		local Rewards = require(Server.Systems.Rewards) :: any
		local Pets = require(Server.Systems.Pets) :: any
		local Sync = require(Server.Systems.Sync) :: any
		local Exhibit = require(Server.Systems.Exhibit) :: any
		local Wallet = require(Server.Systems.Wallet) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Analytics = require(Server.Analytics) :: any
		local profile = PlayerData.get(p)
		t.expect(profile ~= nil).toBe(true)
		PlayerData.markQA(p)
		local restore = snapshotProgress(profile, PlayerData)
		local coins = profile.coins
		local beforeStep = profile.ftue.step
		local beforeFirst = p:GetAttribute("FtueT_FirstPet")
		local beforeSecond = p:GetAttribute("FtueT_SecondPet")
		local events: { { name: string, value: number, fields: any } } = {}
		Analytics.setBackend({
			onboarding = function()
				return true
			end,
			economy = function() end,
			custom = function(_player, name, value, fields)
				table.insert(events, { name = name, value = value, fields = fields })
			end,
		})
		local function count(name: string): number
			local n = 0
			for _, e in events do
				n += if e.name == name then 1 else 0
			end
			return n
		end
		local ok, err = pcall(function()
			t.expect(Pets.hasRoom(p, 4)).toBe(true)
			local sp = speciesOf("uncommon")
			local other = speciesOf("common")
			-- a player who has never caught a graded pet, whose best of `sp` is C
			profile.stats.byGrade = {}
			profile.album[sp] = profile.album[sp] or { d = true, v = { normal = true } }
			profile.album[sp].b = 4
			profile.album[other] = profile.album[other] or { d = true, v = { normal = true } }
			profile.album[other].b = nil
			local function catch(species: string, rarity: string, sk: number): (any, any)
				local prize =
					Rewards.create(p, { sp = species, rarity = rarity, sz = 1, va = "normal", sk = sk }, "thaw")
				local okG, why, outcome = Rewards.grant(prize)
				t.expect(okG).toBe(true)
				t.expect(why).toBe(nil)
				return Rewards.reveal(outcome), outcome
			end
			-- B beats C: Best yet!, one SparkBest, best B (rev 45: no explainer line)
			local r1 = catch(sp, "uncommon", 6)
			t.expect((r1 :: any).intro).toBe(nil)
			t.expect(r1.best).toBe(true)
			t.expect(profile.album[sp].b).toBe(6)
			t.expect(count("SparkBest")).toBe(1)
			-- D: no Best yet!, the best stays B, no new SparkBest
			local r2 = catch(sp, "uncommon", 2)
			t.expect(r2.best).toBe(nil)
			t.expect(profile.album[sp].b).toBe(6)
			t.expect(count("SparkBest")).toBe(1)
			-- another species at S+: its first pet sets the best silently (no Best yet!); rev 45
			-- amendment: an S+ Common is not a rare find
			local r3, o3 = catch(other, "common", 9)
			t.expect(r3.best).toBe(nil)
			t.expect(o3.record.sk).toBe(9)
			t.expect(SparkView.rareFind(Rarities.byId.common.tier, o3.record.sk)).toBe(false)
			-- PetCaught carries the grade's letter
			local last
			for _, e in events do
				if e.name == "PetCaught" then
					last = e
				end
			end
			t.expect(last ~= nil).toBe(true)
			t.expect(last.fields[Enum.AnalyticsCustomFieldKeys.CustomField02.Name]).toBe("S+")
		end)
		-- Catch defers Ice.ftue until after the grant. Let it and Album.check
		-- run on the fixture, even when an assertion above failed.
		task.wait()
		Analytics.setBackend(nil)
		restore()
		p:SetAttribute("FtueT_FirstPet", beforeFirst)
		p:SetAttribute("FtueT_SecondPet", beforeSecond)
		Wallet.setForQA(p, coins)
		Sync.petsFull(p)
		Sync.markDirty(p)
		Exhibit.refresh(p)
		if not ok then
			error(err, 0)
		end
		task.wait()
		t.expect(profile.ftue.step).toBe(beforeStep)
		t.expect(p:GetAttribute("FtueT_FirstPet")).toBe(beforeFirst)
		t.expect(p:GetAttribute("FtueT_SecondPet")).toBe(beforeSecond)
	end)

	t.test("QLT-02-AC3 engine: a Keep best selection is re-checked under PetRelease", function()
		local p = livePlayer(t)
		local Server = ServerScriptService.Server
		local Pets = require(Server.Systems.Pets) :: any
		local QA = require(Server.Systems.QA) :: any
		local Sync = require(Server.Systems.Sync) :: any
		local Exhibit = require(Server.Systems.Exhibit) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local profile = PlayerData.get(p)
		t.expect(profile ~= nil).toBe(true)
		PlayerData.markQA(p)
		local restore = snapshotProgress(profile, PlayerData)
		local Wallet = require(Server.Systems.Wallet) :: any
		local coins = profile.coins
		local ok, err = pcall(function()
			t.expect(Pets.hasRoom(p, 8)).toBe(true)
			local sp = speciesOf("common")
			local species = PetsConfig.byId[sp]
			local ids: { string } = {}
			local within: { [string]: boolean } = {}
			-- 8 pets of one species and variant, mixed sizes and grades (the top 3 by income are the
			-- first three while size pays; the expected list below follows the live income either way)
			local sizes = { 2.6, 2.4, 2.2, 1.6, 1.4, 1.2, 1.0, 0.8 }
			for i, grade in { 5, 6, 4, 8, 3, 2, 9, 1 } do
				local id = QA.run("grantPet", p.UserId, sp, sizes[i], "normal", 1, grade)
				t.expect(type(id)).toBe("string")
				ids[i] = id
				within[id] = true
			end
			-- other pets of the species the player owned do not take part
			for id, rec in profile.pets do
				if rec.sp == sp and not within[id] then
					rec.va = "qlt02-other" -- a different group for the ranking
				end
			end
			profile.pets[ids[5]].lk = true
			profile.followers = { ids[6] }
			local function incomeOf(rec: any): number
				return EconomyLogic.petIncome(rec, species)
			end
			local guards = PetLogic.guards(profile)
			local sel = PetLogic.keepBest(
				profile.pets,
				guards,
				{ keep = 3, upTo = Rarities.byId.rare.tier, top = false },
				incomeOf,
				within
			)
			-- beyond the top 3 by income: locked (#5), following (#6), S and S+ are skipped
			local order = table.clone(ids)
			table.sort(order, function(a: string, b: string): boolean
				local ia, ib = incomeOf(profile.pets[a]), incomeOf(profile.pets[b])
				if ia ~= ib then
					return ia > ib
				end
				return a < b
			end)
			local want: { string } = {}
			for rank = 4, #order do
				local id = order[rank]
				local rec = profile.pets[id]
				if id ~= ids[5] and id ~= ids[6] and rec.sk < SparkDisplay.WARN_FROM then
					table.insert(want, id)
				end
			end
			local got = table.clone(sel)
			table.sort(got)
			table.sort(want)
			t.expect(#want > 0).toBe(true)
			t.expect(table.concat(got, ",")).toBe(table.concat(want, ","))
			-- the client's list plus forged protected uids: the server keeps the protected ones
			local request = table.clone(sel)
			table.insert(request, ids[5])
			table.insert(request, ids[6])
			local okR, whyR, plan = Pets.release(p, request)
			t.expect(okR).toBe(true)
			t.expect(whyR).toBe(nil)
			for _, id in sel do
				t.expect(profile.pets[id]).toBe(nil)
			end
			t.expect(profile.pets[ids[5]] ~= nil and profile.pets[ids[6]] ~= nil).toBe(true)
			t.expect(plan.keptBy.locked).toBe(1)
			t.expect(plan.keptBy.follower).toBe(1)
		end)
		restore()
		Wallet.setForQA(p, coins)
		Sync.petsFull(p)
		Sync.markDirty(p)
		Exhibit.refresh(p)
		if not ok then
			error(err, 0)
		end
	end)
end
