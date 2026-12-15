--!strict
-- JUI-01: rarity-escalated reveal and the rare-find banner (GAME_SPEC R6, §8, §11, §13; spec rev 45).
-- Unit (pure Shared modules; offline in Lune: `lune run tools/sim/run_specs.luau Jui01.spec`):
--   AC1 timing: one table (Logic/RevealTiming) for all nine tiers; Common <= 1.6 s, Divine <= 3.5 s,
--       never shorter for a rarer tier and never 1.5 x the tier before; effects escalate (flash 0.14
--       to 0.5, rays, dim from Mythic) and Low effects keeps the timing; the skip rule (per species:
--       the first pet of a species plays in full, a press jumps to the show, then to the out, and
--       never lengthens the card);
--   banner: the payload holds no grade, the find and chase rules (Mythic+ only), the queue
--       (one at a time, dedupe, at most 3 waiting, expiry, pause, a find replacing its chase), the
--       lines (a/an, escaped names, never a grade), readable colours, and the layout on the HUD
--       device frames (inside the safe frame and the top-centre column, 12 px from the rail, chat,
--       player list, touch controls and the phone toast row, text >= 18 px on phones);
--   beacons: the nearest 3 within range, 1 with Low effects.
-- Engine (Play with a player; skipped otherwise; `ServerStorage.QA:Invoke("runTests", uid)`):
--   a Mythic grant sends one rareFind; an S+ Common (rev 45 amendment), a Common or a Legendary S grant
--   sends none, a second grant of the same prize sends nothing; the payload has exactly the payload
--   keys; a Mythic runner gets RareChase and one rareChase, a Legendary runner neither.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RevealTiming = require(Shared.Logic.RevealTiming) :: any
local RareFindLogic = require(Shared.Logic.RareFindLogic) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local UiText = require(Shared.Config.UiText) :: any

local NAN = 0 / 0

-- HUD device frames (as tests/Qlt02.spec and tests/Reveal.spec).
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

local function checker(t: any, tag: string): (string, boolean) -> ()
	return function(what: string, ok: boolean)
		t.expect(`{tag} {what}:{ok}`).toBe(`{tag} {what}:true`)
	end
end

local function speciesOf(rarity: string): string
	for _, sp in PetsConfig.list do
		if sp.rarity == rarity then
			return sp.id
		end
	end
	error(`no {rarity} species`)
end

local function plain(s: string): boolean
	for _, code in utf8.codes(s) do
		if code > 126 or code == 0xB7 or code == 0x2022 then
			return false
		end
	end
	return true
end

-- WCAG contrast (Theme.luminance's formula; Theme needs the engine's Font, so not offline).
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

local function sortedKeys(tbl: { [string]: any }): string
	local keys = {}
	for k in tbl do
		table.insert(keys, k)
	end
	table.sort(keys)
	return table.concat(keys, ",")
end

local function item(kind: string, id: string, userId: number, sp: string, at: number): any
	return RareFindLogic.parse(
		kind,
		{ id = id, userId = userId, name = `P{userId}`, sp = sp, rarity = PetsConfig.byId[sp].rarity },
		at
	)
end

-- A conservative line estimate: every character 0.62 x the text size wide (Builder Sans Bold runs
-- about 0.5 on mixed text), words wrapped greedily.
local function linesFor(text: string, size: number, width: number): number
	local lines, x = 1, 0
	local space = 0.62 * size
	for word in string.gmatch(text, "%S+") do
		local w = #word * 0.62 * size
		if x > 0 and x + space + w > width then
			lines += 1
			x = w
		else
			x += (if x > 0 then space else 0) + w
		end
	end
	return lines
end

return function(t: any)
	t.test("JUI-01-AC1 timing: one table, Common <= 1.6 s, Divine <= 3.5 s, rarer never shorter", function()
		local n = #Rarities.list
		t.expect(#RevealTiming.BEATS).toBe(n)
		t.expect(#RevealTiming.FX).toBe(n)
		local common = RevealTiming.total(Rarities.byId.common.tier)
		local divine = RevealTiming.total(Rarities.byId.divine.tier)
		-- with a 30 fps frame margin (FRAME_SLACK) the measured card still meets the caps
		local slack = RevealTiming.FRAME_SLACK
		t.expect(slack >= 2 / 30).toBe(true)
		t.expect(common + slack <= RevealTiming.COMMON_MAX and RevealTiming.COMMON_MAX <= 1.6).toBe(true)
		t.expect(divine + slack <= RevealTiming.DIVINE_MAX and RevealTiming.DIVINE_MAX <= 3.5).toBe(true)
		-- the top tier is a real moment: more than twice the Common card
		t.expect(divine >= 2 * common).toBe(true)
		local check = checker(t, "timing")
		for tier = 1, n do
			local b = RevealTiming.beats(tier)
			for _, key in { "pop", "charge", "hold", "burst", "show", "out" } do
				check(`tier {tier} {key} >= 0`, b[key] >= 0)
			end
			-- every card is readable: the show lasts at least 1 s
			check(`tier {tier} show >= 1`, b.show >= 1)
			local m = RevealTiming.marks(tier)
			check(`tier {tier} marks in order`, m.charge <= m.hold and m.hold <= m.burst and m.burst <= m.show)
			check(`tier {tier} marks end`, m.show <= m.out and m.out <= m.total)
			check(
				`tier {tier} total = sum`,
				math.abs(m.total - (b.pop + b.charge + b.hold + b.burst + b.show + b.out)) < 1e-9
			)
			-- escalation: longer with the tier, but far slower than the odds (under 1.5 x a tier)
			if tier > 1 then
				local before = RevealTiming.total(tier - 1)
				check(`tier {tier} not shorter`, RevealTiming.total(tier) >= before)
				check(`tier {tier} under 1.5x`, RevealTiming.total(tier) < 1.5 * before)
			end
			-- Low effects never changes the timing
			check(`tier {tier} phase at 0`, RevealTiming.phase(tier, 0) == "pop")
			check(`tier {tier} phase at show`, RevealTiming.phase(tier, m.show) == "show")
			check(`tier {tier} phase at out`, RevealTiming.phase(tier, m.out) == "out")
			check(`tier {tier} phase at end`, RevealTiming.phase(tier, m.total) == "done")
		end
		-- out-of-range tiers clamp instead of failing
		t.expect(RevealTiming.total(0)).toBe(RevealTiming.total(1))
		t.expect(RevealTiming.total(NAN)).toBe(RevealTiming.total(1))
		t.expect(RevealTiming.total(99)).toBe(divine)
	end)

	t.test("JUI-01-AC1 effects escalate with the tier; Low effects drops flash, rays, dim, jitter", function()
		local check = checker(t, "fx")
		local n = #Rarities.list
		for tier = 1, n do
			local f = RevealTiming.fx(tier, false)
			check(`tier {tier} flash <= 0.5`, f.flash >= 0 and f.flash <= 0.5)
			if tier > 1 then
				local p = RevealTiming.fx(tier - 1, false)
				check(`tier {tier} flash grows`, f.flash >= p.flash)
				check(`tier {tier} rays grow`, f.rays >= p.rays)
				check(`tier {tier} dim grows`, f.dim >= p.dim)
				check(`tier {tier} ring stays`, f.ring or not p.ring)
				check(`tier {tier} stamp stays`, f.stamp or not p.stamp)
			end
			-- the pet is veiled (a charge) exactly when there is a burst to unveil it
			local b = RevealTiming.beats(tier)
			check(`tier {tier} charge has a burst`, b.charge == 0 or b.burst > 0)
			-- the dim and the stamp belong to the rare tiers only
			check(`tier {tier} dim from Mythic`, (f.dim > 0) == (tier >= Rarities.byId.mythic.tier))
			check(`tier {tier} stamp from Legendary`, f.stamp == (tier >= Rarities.byId.legendary.tier))
			local low = RevealTiming.fx(tier, true)
			check(`tier {tier} low no flash`, low.flash == 0 and low.rays == 0 and low.dim == 0 and low.shake == 0)
			check(`tier {tier} low keeps ring and stamp`, low.ring == f.ring and low.stamp == f.stamp)
		end
		t.expect(RevealTiming.fx(1, false).flash).toBe(0)
		t.expect(RevealTiming.fx(n, false).flash).toBe(0.5)
	end)

	t.test("rev 123: a card's pet turns only after the card has fully appeared, easing in", function()
		local check = checker(t, "turn")
		for tier = 1, #Rarities.list do
			local m = RevealTiming.marks(tier)
			local at = RevealTiming.turnStart(tier, true)
			check(`tier {tier} same for known species`, RevealTiming.turnStart(tier, false) == at)
			check(`tier {tier} waits past the show start`, at >= m.show + 0.5)
			check(`tier {tier} turns before the out`, at < m.out)
			check(`tier {tier} still before`, RevealTiming.turnFactor(tier, at - 0.01) == 0)
			check(`tier {tier} eases`, RevealTiming.turnFactor(tier, at + 0.1) < 0.5)
			check(`tier {tier} full speed`, RevealTiming.turnFactor(tier, at + RevealTiming.TURN_EASE) == 1)
		end
	end)

	t.test("JUI-01-AC1 skip: per species, to the show then the out, never longer", function()
		t.expect(RevealTiming.skippable(true)).toBe(false) -- a new species (New!) plays in full
		t.expect(RevealTiming.skippable(false)).toBe(true)
		local check = checker(t, "skip")
		for tier = 1, #Rarities.list do
			local m = RevealTiming.marks(tier)
			local e = 0
			while e <= m.total + 0.05 do
				-- not skippable: a press changes nothing
				check(`tier {tier} locked at {e}`, RevealTiming.skip(tier, e, false) == e)
				local to = RevealTiming.skip(tier, e, true)
				check(`tier {tier} never back at {e}`, to >= e)
				check(`tier {tier} never past the end at {e}`, to <= math.max(e, m.total))
				if e < m.show then
					check(`tier {tier} to the show at {e}`, to == m.show)
				elseif e < m.out then
					check(`tier {tier} to the out at {e}`, to == m.out)
				else
					check(`tier {tier} closing at {e}`, to == e)
				end
				e += 0.05
			end
			-- two presses from the open card reach the out (the card closes)
			local twice = RevealTiming.skip(tier, RevealTiming.skip(tier, 0, true), true)
			check(`tier {tier} two presses close`, twice == m.out)
		end
	end)

	t.test("JUI-01 rare find: payload without a grade, find and chase rules", function()
		local p = RareFindLogic.payload("prize-1", 42, "Ana", speciesOf("mythic"), "mythic")
		t.expect(sortedKeys(p)).toBe(table.concat(RareFindLogic.PAYLOAD_KEYS, ","))
		for _, key in { "sk", "grade", "spark", "record", "b" } do
			t.expect((p :: any)[key]).toBe(nil)
		end
		-- finds: Mythic and rarer at any grade; rev 45 amendment (owner): an S+ grade alone is not one
		for _, r in Rarities.list do
			for sk = 1, 9 do
				local want = r.tier >= Rarities.byId.mythic.tier
				t.expect(`{r.id} {sk}:{RareFindLogic.isFind(r.id, sk)}`).toBe(`{r.id} {sk}:{want}`)
			end
			-- a missing grade never counts as S+
			t.expect(RareFindLogic.isFind(r.id, nil)).toBe(r.tier >= Rarities.byId.mythic.tier)
			-- chases by rarity only (a runner's grade is secret, rev 45)
			t.expect(RareFindLogic.isChase(r.id)).toBe(r.tier >= Rarities.byId.mythic.tier)
		end
		t.expect(RareFindLogic.isFind("nope", 9)).toBe(false)
		t.expect(RareFindLogic.isChase("nope")).toBe(false)
	end)

	t.test("JUI-01 rare find: parse checks what arrives and keeps no grade", function()
		local sp = speciesOf("mythic")
		local ok = RareFindLogic.parse("rareFind", { id = "a", userId = 7, name = "Ana", sp = sp, sk = 9 }, 1)
		t.expect(ok ~= nil).toBe(true)
		t.expect(ok.key).toBe("rareFind:a")
		t.expect(ok.rarity).toBe("mythic") -- filled from the species when the payload has none
		t.expect(ok.sk).toBe(nil)
		t.expect(RareFindLogic.parse("festival", { id = "a", userId = 7, sp = sp }, 1)).toBe(nil)
		t.expect(RareFindLogic.parse("rareFind", "x", 1)).toBe(nil)
		t.expect(RareFindLogic.parse("rareFind", { id = "", userId = 7, sp = sp }, 1)).toBe(nil)
		t.expect(RareFindLogic.parse("rareFind", { id = "a", userId = NAN, sp = sp }, 1)).toBe(nil)
		t.expect(RareFindLogic.parse("rareFind", { id = "a", userId = 1.5, sp = sp }, 1)).toBe(nil)
		t.expect(RareFindLogic.parse("rareFind", { id = "a", userId = 7, sp = "nope" }, 1)).toBe(nil)
		local long = RareFindLogic.parse("rareChase", { id = "b", userId = 7, name = string.rep("x", 80), sp = sp }, 1)
		t.expect(utf8.len(long.name)).toBe(RareFindLogic.MAX_NAME)
		-- the chaser gets no chase banner; everyone gets every find
		t.expect(RareFindLogic.wants(long, 7)).toBe(false)
		t.expect(RareFindLogic.wants(long, 8)).toBe(true)
		t.expect(RareFindLogic.wants(ok, 7)).toBe(true)
	end)

	t.test("JUI-01 rare find: the queue shows one at a time, once, at most 3 waiting", function()
		local sp = speciesOf("mythic")
		local q = RareFindLogic.newQueue()
		local now = 0
		local function step(dt: number, paused: boolean?): any
			now += dt
			local it = RareFindLogic.step(q, dt, paused == true, now)
			return it
		end
		t.expect(RareFindLogic.push(q, item("rareFind", "p1", 1, sp, now), now)).toBe(true)
		-- the same event twice is shown once
		t.expect(RareFindLogic.push(q, item("rareFind", "p1", 1, sp, now), now)).toBe(false)
		local first = step(0.01)
		t.expect(first and first.key).toBe("rareFind:p1")
		-- a second one waits until the first has shown SHOW seconds and the gap has passed
		RareFindLogic.push(q, item("rareFind", "p2", 2, sp, now), now)
		t.expect(step(RareFindLogic.SHOW - 0.1)).toBe(first)
		-- paused (a reveal card open): the clock stops, the banner keeps its place
		t.expect(step(10, true)).toBe(first)
		t.expect(step(0.05)).toBe(first)
		t.expect(step(0.1)).toBe(nil) -- shown out
		t.expect(step(RareFindLogic.GAP / 2)).toBe(nil) -- the gap
		t.expect(step(RareFindLogic.GAP)).toBe(nil)
		local second = step(0.01)
		t.expect(second and second.key).toBe("rareFind:p2")
		-- at most MAX_QUEUE wait: the oldest chase goes first, else the oldest
		local q2 = RareFindLogic.newQueue()
		RareFindLogic.push(q2, item("rareFind", "a", 1, sp, 0), 0)
		RareFindLogic.push(q2, item("rareChase", "b", 2, sp, 0), 0)
		RareFindLogic.push(q2, item("rareFind", "c", 3, sp, 0), 0)
		RareFindLogic.push(q2, item("rareFind", "d", 4, sp, 0), 0)
		t.expect(#q2.items).toBe(RareFindLogic.MAX_QUEUE)
		local keys = {}
		for _, it in q2.items do
			table.insert(keys, it.key)
		end
		t.expect(table.concat(keys, " ")).toBe("rareFind:a rareFind:c rareFind:d")
		-- a find replaces its own pet's waiting chase banner
		local q3 = RareFindLogic.newQueue()
		RareFindLogic.push(q3, item("rareChase", "x", 1, sp, 0), 0)
		RareFindLogic.push(q3, item("rareFind", "x", 1, sp, 0), 0)
		t.expect(#q3.items).toBe(1)
		t.expect(q3.items[1].key).toBe("rareFind:x")
		-- one that waited longer than EXPIRE is dropped
		local q4 = RareFindLogic.newQueue()
		RareFindLogic.push(q4, item("rareFind", "old", 1, sp, 0), 0)
		t.expect(RareFindLogic.step(q4, 0.1, true, RareFindLogic.EXPIRE + 5)).toBe(nil)
		t.expect(RareFindLogic.step(q4, 0.1, false, RareFindLogic.EXPIRE + 5)).toBe(nil)
		t.expect(#q4.items).toBe(0)
		-- an event key is forgotten after SEEN_KEEP (no unbounded memory)
		local q5 = RareFindLogic.newQueue()
		RareFindLogic.push(q5, item("rareFind", "k", 1, sp, 0), 0)
		RareFindLogic.push(q5, item("rareFind", "m", 1, sp, RareFindLogic.SEEN_KEEP + 1), RareFindLogic.SEEN_KEEP + 1)
		t.expect(q5.seen["rareFind:k"]).toBe(nil)
	end)

	t.test("JUI-01 rare find: lines name who, rarity and species, never the grade", function()
		local check = checker(t, "text")
		for _, r in Rarities.list do
			local sp = speciesOf(r.id)
			local name = PetsConfig.byId[sp].name
			for _, kind in { "rareFind", "rareChase" } do
				local it = RareFindLogic.parse(kind, { id = "i", userId = 5, name = "Ana", sp = sp, rarity = r.id }, 0)
				for _, viewer in { 5, 6 } do
					local tx = RareFindLogic.text(it, viewer)
					local tag = `{r.id} {kind} {viewer}`
					check(`{tag} rarity named`, string.find(tx.plain, r.name, 1, true) ~= nil)
					check(`{tag} species named`, string.find(tx.plain, name, 1, true) ~= nil)
					check(`{tag} colour`, tx.color == r.color)
					check(`{tag} rich colour`, string.find(tx.rich, `#{r.color:ToHex()}`, 1, true) ~= nil)
					check(`{tag} no Spark`, string.find(string.lower(tx.plain), "spark", 1, true) == nil)
					check(`{tag} plain ASCII`, plain(tx.plain) and plain(tx.header))
					local article = if string.find("AEIOU", string.sub(r.name, 1, 1), 1, true) then "an" else "a"
					check(`{tag} article`, string.find(tx.plain, ` {article} {r.name}`, 1, true) ~= nil)
					local who = if kind == "rareFind" and viewer == 5 then "You found" else "Ana"
					check(`{tag} who`, string.sub(tx.plain, 1, #who) == who)
					check(
						`{tag} header`,
						tx.header
							== (if kind == "rareFind" then UiText.rareFind.findHeader else UiText.rareFind.chaseHeader)
					)
				end
			end
		end
		-- a name is player text: escaped in the RichText line, never markup
		local it = RareFindLogic.parse(
			"rareFind",
			{ id = "i", userId = 5, name = "<b>A&\"B'</b>", sp = speciesOf("mythic") },
			0
		)
		local tx = RareFindLogic.text(it, 6)
		t.expect(string.find(tx.rich, "<b>", 1, true)).toBe(nil)
		t.expect(string.find(tx.rich, "&lt;b&gt;A&amp;&quot;B&apos;&lt;/b&gt;", 1, true) ~= nil).toBe(true)
		t.expect(RareFindLogic.article("Uncommon")).toBe("an")
		t.expect(RareFindLogic.article("Epic")).toBe("an")
		t.expect(RareFindLogic.article("Mythic")).toBe("a")
		t.expect(RareFindLogic.article("")).toBe("a")
	end)

	t.test("JUI-01 rare find: every rarity colour and the line read on the banner (>= 4.5:1)", function()
		local fill = RareFindLogic.FILL
		for _, r in Rarities.list do
			local c = contrast(r.color, fill)
			t.expect(`{r.id}:{c >= 4.5}`).toBe(`{r.id}:true`)
		end
		t.expect(contrast(RareFindLogic.TEXT, fill) >= 4.5).toBe(true)
		-- the plate and the line are the Theme's (near black stroke, ice white)
		t.expect(RareFindLogic.FILL:ToHex()).toBe("0e121b")
		t.expect(RareFindLogic.TEXT:ToHex()).toBe("f2f7ff")
	end)

	t.test("JUI-01 banner layout: every HUD frame, inside, 12 px clear, text >= 18 px on phones", function()
		-- the worst line: a 20-character DisplayName, the longest rarity word and species name
		local longestSp, longestRarity = "", ""
		for _, sp in PetsConfig.list do
			if #sp.name > #longestSp then
				longestSp = sp.name
			end
		end
		for _, r in Rarities.list do
			if #r.name > #longestRarity then
				longestRarity = r.name
			end
		end
		local worst = string.format(
			UiText.rareFind.chasing,
			string.rep("m", 20),
			RareFindLogic.article(longestRarity),
			string.format(UiText.rareFind.pet, longestRarity, longestSp)
		)
		for _, dev in DEVICES do
			local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
			local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
			-- the band without and with the boost chips row
			for _, top in { l.chipsTop, l.chipsTop + l.chipHeight + 12 } do
				local function fixed(n: number): (number, number) -> number
					return function(_size: number, _width: number): number
						return n
					end
				end
				local function worstLine(size: number, width: number): number
					return linesFor(worst, size, width)
				end
				local cases: { { name: string, measure: (number, number) -> number } } = {
					{ name = "1", measure = fixed(1) },
					{ name = "2", measure = fixed(2) },
					{ name = "9", measure = fixed(9) },
					{ name = "worst", measure = worstLine },
				}
				for _, case in cases do
					local B = RareFindLogic.layout(l, top, case.measure)
					local r = B.rect
					local check = checker(t, `{dev.name} top {top} lines {case.name}`)
					check("inside the frame", r.x >= 0 and r.y >= 0 and r.x + r.w <= l.w and r.y + r.h <= l.h)
					local left, right, colTop = RareFindLogic.column(l, top)
					check("in its column", r.x >= left - 0.5 and r.x + r.w <= right + 0.5 and r.y == colTop)
					-- the top-centre column wherever it is wide enough (all but narrow desktop windows)
					if l.centreMaxRight - l.centreMinLeft >= RareFindLogic.MIN_W then
						check(
							"in the centre column",
							left == l.centreMinLeft and right == l.centreMaxRight and r.y == top
						)
					end
					check("12 px under the Coins pill", r.y >= l.coinsTop + l.coinsHeight + 12)
					check("above the bottom limit", r.y + r.h <= RareFindLogic.bottomLimit(l) + 0.01)
					check("wide enough", r.w >= 200)
					for name, zone in l.reserved do
						check(`12 px from {name}`, HudLayout.distance(r, zone) >= 12)
					end
					for name, b in l.rail do
						check(`12 px from rail {name}`, HudLayout.distance(r, b) >= 12)
					end
					if l.compact then
						check("text >= 18 px", B.headerSize >= 18 and B.lineSize >= 18)
					end
					local headerRows = if B.header then B.headerH + 2 else 0
					check("rows fit", B.padY * 2 + headerRows + B.lines * B.lineH <= r.h + 0.01)
					check("header only when shown", B.header == (B.headerH > 0))
					check(
						"line on the ladder",
						table.find(RareFindLogic.SIZES[if l.compact then "compact" else "regular"].lines, B.lineSize)
							~= nil
					)
				end
				-- two lines always fit at the preferred size, and the worst line fits without truncation
				local check = checker(t, `{dev.name} top {top}`)
				local B2 = RareFindLogic.layout(l, top, fixed(2))
				check("two lines fit", B2.lines == 2 and B2.lineSize == (if l.compact then 20 else 22) and B2.header)
				local Bw = RareFindLogic.layout(l, top, worstLine)
				check(`worst line fits ({Bw.lines} rows at {Bw.lineSize} px)`, not Bw.truncated)
				-- the header row stays everywhere without the boost chips
				if top == l.chipsTop then
					check("worst line keeps the header", Bw.header)
				end
				-- nine rows never fit: truncated at the smallest size, still inside (checked above)
				check("nine rows truncate", RareFindLogic.layout(l, top, fixed(9)).truncated)
			end
		end
	end)

	t.test("JUI-01 beacons: the nearest 3 within range, 1 with Low effects", function()
		local list = {}
		for i = 1, 6 do
			table.insert(list, { key = `r{i}`, pos = Vector3.new(i * 10, 0, 0) })
		end
		table.insert(list, { key = "far", pos = Vector3.new(RareFindLogic.BEACON_RANGE + 1, 0, 0) })
		table.insert(list, { key = "nan", pos = Vector3.new(NAN, 0, 0) })
		local on = RareFindLogic.beacons(list, Vector3.zero, false)
		t.expect(sortedKeys(on)).toBe("r1,r2,r3")
		local low = RareFindLogic.beacons(list, Vector3.zero, true)
		t.expect(sortedKeys(low)).toBe("r1")
		-- ties by key, so every pick is the same
		local tie = RareFindLogic.beacons({
			{ key = "b", pos = Vector3.new(5, 0, 0) },
			{ key = "a", pos = Vector3.new(-5, 0, 0) },
		}, Vector3.zero, true)
		t.expect(sortedKeys(tie)).toBe("a")
		t.expect(next(RareFindLogic.beacons({}, Vector3.zero, false))).toBe(nil)
	end)

	-- Studio round 4 (2026-12-05): on the 667x375 phone the rare-find banner faded in behind the closing
	-- reveal card for about 0.2 s, and the daily claim toast sat under the Daily card. The banner (6) and
	-- the toasts (HUD, 5) draw under both cards (reveal 20, Daily 11), so they wait for them instead.
	-- Read from the controllers' source (offline: the files; Studio command bar: Source). Spec rev 168: the
	-- Daily card is removed with the daily reward, so only the reveal card's order is checked.
	local function source(path: { string }, file: string): string?
		local okStudio, fromStudio = pcall(function()
			local node: Instance = game
			for _, name in path do
				node = node:FindFirstChild(name) :: Instance
			end
			return (node :: any).Source
		end)
		if okStudio and type(fromStudio) == "string" then
			return fromStudio
		end
		local okFile, fromFile = pcall(function()
			return (require :: any)("@lune/fs").readFile(file)
		end)
		return if okFile and type(fromFile) == "string" then fromFile else nil
	end
	local function code(name: string): string?
		local text = source(
			{ "StarterPlayer", "StarterPlayerScripts", "Client", "Controllers", name },
			`src/client/Controllers/{name}.luau`
		)
		return if text then (string.gsub(text, "%-%-[^\n]*", "")) else nil
	end
	local function body(src: string, header: string): string
		local from = string.find(src, header, 1, true)
		if not from then
			return ""
		end
		local to = string.find(src, "\nend\n", from, true)
		return string.sub(src, from, to or #src)
	end
	t.test("fairy reactions wait for the colour tween, or the instant burst on skip", function()
		local reveal, anim = code("RevealController"), code("PetAnimController")
		if not (reveal and anim) then
			t.skip("needs the controllers' source (offline runner or Studio command bar)")
			return
		end
		local burst = body(reveal, "local function enterBurst(")
		local press = body(reveal, "local function press(")
		local track = body(anim, "local function track(")
		t.expect(string.find(reveal, 'veil and sp.plan == "heroine"', 1, true) ~= nil).toBe(true)
		t.expect(string.find(reveal, 'veiledFairy:SetAttribute("RevealReady", false)', 1, true) ~= nil).toBe(true)
		t.expect(string.find(press, "enterBurst(p, true)", 1, true) ~= nil).toBe(true)
		local instant = string.find(burst, 'fairy:SetAttribute("RevealReady", true)', 1, true)
		local completed = string.find(burst, "state == Enum.PlaybackState.Completed", 1, true)
		local unveiled = string.find(burst, 'fairy:SetAttribute("RevealReady", true)', (completed or 0) + 1, true)
		assert(instant and completed and unveiled and instant < completed, "both bursts must cue the reaction")
		t.expect(string.find(track, 'GetAttributeChangedSignal("RevealReady"):Once', 1, true) ~= nil).toBe(true)
		t.expect(string.find(track, "if ready == true then clock else clock + REACT_DELAY", 1, true) ~= nil).toBe(true)
		for _, tier in { 5, 6, 7 } do
			local marks = RevealTiming.marks(tier)
			assert(marks.burst + 0.15 + 1 <= marks.out, "reaction cut short after unveil")
			assert(RevealTiming.skip(tier, 0.1, true) + 1 <= marks.out, "reaction cut short after skip")
		end
	end)

	t.test("JUI-01 order: the banner and toasts wait for the reveal card (Studio round 4)", function()
		local reveal, rare = code("RevealController"), code("RareFindController")
		if not (reveal and rare) then
			t.skip("needs the controllers' source (offline runner or Studio command bar)")
			return
		end
		-- the banner pauses while the reveal card is open or still sliding away
		local paused = body(rare, "local function paused()")
		t.expect(string.find(paused, "RevealController.drawn()", 1, true) ~= nil).toBe(true)
		t.expect(string.find(paused, "RevealController.isOpen()", 1, true)).toBe(nil)
		local drawn = body(reveal, "function RevealController.drawn()")
		t.expect(string.find(drawn, "closingUntil", 1, true) ~= nil).toBe(true)
		-- the reveal card releases the toasts only after its slide, inside the delayed destroy
		local close = body(reveal, "local function close(")
		local slide = string.find(close, "task.delay(s, function()", 1, true)
		local release = string.find(close, 'HudController.holdToasts("reveal", false)', 1, true)
		t.expect(slide ~= nil and release ~= nil and (release :: number) > (slide :: number)).toBe(true)
		t.expect(string.find(close, "closingUntil = os.clock() + s", 1, true) ~= nil).toBe(true)
	end)

	t.test("JUI-01 engine: a Mythic grant sends one rareFind; S+ Common, Common and Legendary S none", function()
		local p = livePlayer(t)
		local Server = ServerScriptService.Server
		local Rewards = require(Server.Systems.Rewards) :: any
		local RareFind = require(Server.Systems.RareFind) :: any
		local Pets = require(Server.Systems.Pets) :: any
		local Sync = require(Server.Systems.Sync) :: any
		local Exhibit = require(Server.Systems.Exhibit) :: any
		local Wallet = require(Server.Systems.Wallet) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Analytics = require(Server.Analytics) :: any
		local profile = PlayerData.get(p)
		t.expect(profile ~= nil).toBe(true)
		PlayerData.markQA(p)
		local saved = {
			pets = PlayerData.deepCopy(profile.pets),
			exhibit = PlayerData.deepCopy(profile.exhibit),
			followers = table.clone(profile.followers),
			followSlots = profile.followSlots,
			album = PlayerData.deepCopy(profile.album),
			stats = PlayerData.deepCopy(profile.stats),
			coins = profile.coins,
		}
		local sent: { { kind: string, payload: any } } = {}
		local before = RareFind.setSink(function(kind, payload)
			table.insert(sent, { kind = kind, payload = payload })
		end)
		Analytics.setBackend({
			onboarding = function()
				return true
			end,
			economy = function() end,
			custom = function() end,
		})
		local ok, err = pcall(function()
			t.expect(Pets.hasRoom(p, 6)).toBe(true)
			local function grant(rarity: string, sk: number): any
				local prize = Rewards.create(
					p,
					{ sp = speciesOf(rarity), rarity = rarity, sz = 1, va = "normal", sk = sk },
					"thaw"
				)
				local okG = Rewards.grant(prize)
				t.expect(okG).toBe(true)
				task.wait() -- the send is deferred behind the caller's BlockCracked
				task.wait()
				return prize
			end
			-- Mythic at a plain grade: one rareFind, the payload keys only
			local mythic = grant("mythic", 4)
			t.expect(#sent).toBe(1)
			t.expect(sent[1].kind).toBe("rareFind")
			t.expect(sortedKeys(sent[1].payload)).toBe(table.concat(RareFindLogic.PAYLOAD_KEYS, ","))
			t.expect(sent[1].payload.sk).toBe(nil)
			t.expect(sent[1].payload.id).toBe(mythic.id)
			t.expect(sent[1].payload.userId).toBe(p.UserId)
			t.expect(sent[1].payload.rarity).toBe("mythic")
			-- the same prize again: refused, nothing sent
			t.expect((Rewards.grant(mythic))).toBe(false)
			RareFind.found(mythic) -- a repeated hook call is deduped too
			task.wait()
			t.expect(#sent).toBe(1)
			-- rev 45 amendment (owner): an S+ Common, a Common at C and a Legendary at S: nothing
			grant("common", 9)
			grant("common", 4)
			grant("legendary", 8)
			t.expect(#sent).toBe(1)
		end)
		RareFind.setSink(before)
		Analytics.setBackend(nil)
		profile.pets = saved.pets
		profile.exhibit = saved.exhibit
		profile.followers = saved.followers
		profile.followSlots = saved.followSlots
		profile.album = saved.album
		profile.stats = saved.stats
		Wallet.setForQA(p, saved.coins)
		Sync.petsFull(p)
		Sync.markDirty(p)
		Exhibit.refresh(p)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("JUI-01 engine: a Mythic runner gets RareChase and one rareChase; a Legendary neither", function()
		local p = livePlayer(t)
		local Server = ServerScriptService.Server
		local Rewards = require(Server.Systems.Rewards) :: any
		local RareFind = require(Server.Systems.RareFind) :: any
		local sent: { { kind: string, payload: any } } = {}
		local before = RareFind.setSink(function(kind, payload)
			table.insert(sent, { kind = kind, payload = payload })
		end)
		local parts: { Instance } = {}
		local ok, err = pcall(function()
			local mythic = Rewards.create(
				p,
				{ sp = speciesOf("mythic"), rarity = "mythic", sz = 1, va = "normal", sk = 9 },
				"thaw"
			)
			local part = Instance.new("Part")
			table.insert(parts, part)
			t.expect(RareFind.chase(mythic, part)).toBe(true)
			t.expect(part:GetAttribute("RareChase")).toBe(true)
			-- re-thawed after a re-freeze: a new runner part, the beacon again, no second banner
			local again = Instance.new("Part")
			table.insert(parts, again)
			t.expect(RareFind.chase(mythic, again)).toBe(true)
			t.expect(again:GetAttribute("RareChase")).toBe(true)
			t.expect(#sent).toBe(1)
			t.expect(sent[1].kind).toBe("rareChase")
			t.expect(sortedKeys(sent[1].payload)).toBe(table.concat(RareFindLogic.PAYLOAD_KEYS, ","))
			-- a Legendary runner, even at S+ (its grade is secret): no beacon, no banner
			local legendary = Rewards.create(
				p,
				{ sp = speciesOf("legendary"), rarity = "legendary", sz = 1, va = "normal", sk = 9 },
				"thaw"
			)
			local lp = Instance.new("Part")
			table.insert(parts, lp)
			t.expect(RareFind.chase(legendary, lp)).toBe(false)
			t.expect(lp:GetAttribute("RareChase")).toBe(nil)
			t.expect(#sent).toBe(1)
			Rewards.discard(mythic, "test")
			Rewards.discard(legendary, "test")
		end)
		RareFind.setSink(before)
		for _, part in parts do
			part:Destroy()
		end
		if not ok then
			error(err, 0)
		end
	end)
end
