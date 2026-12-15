--!strict
-- STY-01: the Style wardrobe, StyleEquip and beam looks (GAME_SPEC R28, §3 Achievements, secrets and
-- style, §4 Achievements "Style", §8 "Style wardrobe"; spec rev 111). Unit (pure Shared modules plus
-- Server/Net/Validate; offline in Lune: `lune run tools/sim/run_specs.luau Style.spec`):
--   AC2 (rules) StyleLogic.equip: an owned look is worn, "" and on = false take it off; an unowned or
--     unknown id, an unknown kind, a 33-character id, a number and a wrong `on` are refused with a
--     reason and change nothing; showing an item hides its slot-mate, on = false hides it; the remote's
--     argument specs refuse the same calls; a look changes no number (BeamLogic.withLook only recolours);
--   AC4 the wardrobe lists (owned only, the heater's own look first, worn and shown flags) and the
--     layout (Logic/StyleLayout) on the 13 HUD frames: tabs Pets | Style (| Huddles), 48 px segments
--     12 px apart, 72 px tiles in cards 12 px apart, names in at most two lines, text at least 18 px,
--     nothing overlaps; the Titles part's cards fit under the segments.
-- Engine (Play with a player; skipped otherwise): STY-01-AC2 StyleEquip through its Guard pipeline
--   (Guard.dispatch): an owned look sets BeamLook and "" clears it; an unowned id, an unknown kind, a
--   33-character id, a number and 10 calls in one second are rejected with a logged reason and change
--   nothing; decor on shows it and hides its slot-mate, off hides it.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Style = require(Shared.Config.Style) :: any
local UiText = require(Shared.Config.UiText) :: any
local StyleLogic = require(Shared.Logic.StyleLogic) :: any
local StyleLayout = require(Shared.Logic.StyleLayout) :: any
local BeamLogic = require(Shared.Logic.BeamLogic) :: any
local VouchersLayout = require(Shared.Logic.VouchersLayout) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local HuddlesLayout = require(Shared.Logic.HuddlesLayout) :: any
local TitlesLayout = require(Shared.Logic.TitlesLayout) :: any
local Validate = require(ServerScriptService:WaitForChild("Server"):WaitForChild("Net"):WaitForChild("Validate")) :: any

local EPS = 1e-6
local TEXT_FLOOR = 18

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

local function cardOf(dev: any): (number, number)
	local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
	local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
	local rect = VouchersLayout.panelRect(l, "inventory")
	return rect.w, rect.h
end

local function bodyOf(dev: any): (number, number)
	local cw, ch = cardOf(dev)
	return cw - 32, ch - 80
end

local function measure(text: string, width: number, size: number, _display: boolean): (number, number)
	local cw = 0.5 * size
	local lines, widest, x = 1, 0, 0
	for _, word in string.split(text, " ") do
		local ww = (utf8.len(word) or #word) * cw
		if x > 0 and x + cw + ww > width then
			lines += 1
			widest = math.max(widest, x)
			x = ww
		else
			x += (if x > 0 then cw else 0) + ww
		end
	end
	return math.max(widest, x), lines * size
end

local function inside(r: any, w: number, h: number?): boolean
	return r.x >= -EPS
		and r.y >= -EPS
		and r.x + r.w <= w + EPS
		and (h == nil or r.y + r.h <= (h :: number) + EPS)
		and r.w >= 0
		and r.h >= 0
end

local function near(a: number, b: number): boolean
	return math.abs(a - b) < EPS
end

-- The remote's argument specs (Systems/Style.SPECS; the system needs the engine to load).
local SPECS = {
	{ kind = "string", maxLength = StyleLogic.MAX_KIND },
	{ kind = "string", maxLength = StyleLogic.MAX_ID, allowEmpty = true },
	{ kind = "bool", optional = true },
}

local function profileOwning(looks: { string }, items: { string }): any
	local p = { style = StyleLogic.empty() }
	for _, id in looks do
		StyleLogic.grant(p, "beam", id)
	end
	for _, id in items do
		StyleLogic.grant(p, "decor", id)
	end
	return p
end

local function snap(p: any): string
	local s = StyleLogic.snapshot(p)
	local parts = { s.beam }
	for _, key in { "beams", "decor", "shown" } do
		local ks = {}
		for k, v in s[key] do
			table.insert(ks, `{k}={tostring(v)}`)
		end
		table.sort(ks)
		table.insert(parts, table.concat(ks, ","))
	end
	return table.concat(parts, "|")
end

local function livePlayer(t: any): any
	local ok, RunService = pcall(function()
		return game:GetService("RunService")
	end)
	local p = QaTarget.player()
	if not (ok and RunService and RunService:IsRunning() and p) then
		t.skip("needs Play with a player")
	end
	return p
end

return function(t: any)
	t.test("STY-01-AC2 rules: StyleEquip wears and shows owned ids, refuses the rest unchanged", function()
		-- owns 2 looks and 3 items (the AC2 profile); grant wore the first look and showed two items
		local p = profileOwning({ "lagoon", "moonbeam" }, { "birchStump", "mushroomTrio", "shellPile" })
		t.expect(p.style.beam).toBe("lagoon")
		t.expect(p.style.shown.S1).toBe("birchStump") -- the slot-mate earned later did not replace it
		t.expect(p.style.shown.S3).toBe("shellPile")
		-- an owned look
		local ok, reason, changed = StyleLogic.equip(p, "beam", "moonbeam")
		t.expect(`{ok} {reason} {changed}`).toBe("true nil true")
		t.expect(p.style.beam).toBe("moonbeam")
		-- the same again changes nothing
		ok, reason, changed = StyleLogic.equip(p, "beam", "moonbeam", true)
		t.expect(`{ok} {changed}`).toBe("true false")
		-- "" wears the heater's own; on = false takes a worn look off
		t.expect((StyleLogic.equip(p, "beam", ""))).toBe(true)
		t.expect(p.style.beam).toBe("")
		StyleLogic.equip(p, "beam", "lagoon")
		t.expect((StyleLogic.equip(p, "beam", "moonbeam", false))).toBe(true)
		t.expect(p.style.beam).toBe("lagoon") -- not the worn one: nothing to take off
		StyleLogic.equip(p, "beam", "lagoon", false)
		t.expect(p.style.beam).toBe("")
		StyleLogic.equip(p, "beam", "lagoon")
		-- every bad call: a reason and no change
		local before = snap(p)
		local bad: { { any } } = {
			{ "beam", "starlight", nil, "unowned" },
			{ "beam", "madeUpLook", nil, "unknown" },
			{ "hat", "lagoon", nil, "kind" },
			{ "beamlooks", "lagoon", nil, "kind" },
			{ "beam", string.rep("a", 33), nil, "length" },
			{ "beam", 5, nil, "type" },
			{ 7, "lagoon", nil, "kind" },
			{ "beam", "lagoon", "yes", "type" },
			{ "decor", "sundial", nil, "unowned" },
			{ "decor", "", nil, "unknown" },
			{ "decor", "rocketShip", true, "unknown" },
		}
		for _, c in bad do
			local ok2, why = StyleLogic.equip(p, c[1], c[2], c[3])
			t.expect(`{tostring(c[1])}/{tostring(c[2])}: {ok2} {why}`)
				.toBe(`{tostring(c[1])}/{tostring(c[2])}: false {c[4]}`)
			t.expect(snap(p)).toBe(before)
		end
		t.expect((StyleLogic.equip(nil, "beam", "lagoon"))).toBe(false)
		-- decor: showing an item hides its slot-mate; on = false hides it; hiding a hidden one is a no-op
		ok, reason, changed = StyleLogic.equip(p, "decor", "mushroomTrio", true)
		t.expect(`{ok} {changed}`).toBe("true true")
		t.expect(p.style.shown.S1).toBe("mushroomTrio")
		ok, reason, changed = StyleLogic.equip(p, "decor", "birchStump", false)
		t.expect(`{ok} {changed}`).toBe("true false")
		t.expect(p.style.shown.S1).toBe("mushroomTrio")
		StyleLogic.equip(p, "decor", "mushroomTrio", false)
		t.expect(p.style.shown.S1).toBe(nil)
		StyleLogic.equip(p, "decor", "birchStump")
		t.expect(p.style.shown.S1).toBe("birchStump")
		-- ownership never changes through equip, and the repair keeps what equip wrote
		local s = StyleLogic.snapshot(p)
		t.expect(`{s.beams.lagoon} {s.beams.moonbeam} {s.beams.starlight}`).toBe("true true nil")
		t.expect(#StyleLogic.repair(p)).toBe(0)
		-- the remote's argument specs refuse oversize strings, wrong types and extra arguments
		t.expect((Validate.args(SPECS, "beam", "lagoon"))).toBe(true)
		t.expect((Validate.args(SPECS, "beam", ""))).toBe(true)
		t.expect((Validate.args(SPECS, "decor", "sundial", false))).toBe(true)
		t.expect((Validate.args(SPECS, "beam", string.rep("a", 33)))).toBe(false)
		t.expect((Validate.args(SPECS, "beam", 5))).toBe(false)
		t.expect((Validate.args(SPECS, string.rep("k", 9), "lagoon"))).toBe(false)
		t.expect((Validate.args(SPECS, "decor", "sundial", "on"))).toBe(false)
		t.expect((Validate.args(SPECS, "decor", "sundial", true, "extra"))).toBe(false)
		t.expect((Validate.args(SPECS))).toBe(false)
	end)

	t.test("STY-01-AC2 a look only recolours: no width, tip or tier change (BeamLogic.withLook)", function()
		local src = BeamLogic.source(nil)
		for _, look in Style.looks do
			local out = BeamLogic.withLook(src, look.id)
			t.expect(out.color).toBe(look.edge)
			t.expect(out.core).toBe(look.core)
			t.expect(out.width).toBe(src.width)
			t.expect(out.tier).toBe(src.tier)
			t.expect(out.look).toBe(look.id)
		end
		for _, id in { nil, "", "madeUp", 5 } :: { any } do
			local out = BeamLogic.withLook(src, id)
			t.expect(out.color == src.color and out.core == src.core and out.look == nil).toBe(true)
		end
		-- the look and its source stay apart (the cached heater source is not changed)
		BeamLogic.withLook(src, "lagoon")
		t.expect(src.color).toBe(BeamLogic.DEFAULT_COLOR)
	end)

	t.test("STY-01-AC4 the wardrobe lists owned titles' looks and items only, the heater's own first", function()
		local none = StyleLogic.wardrobe(StyleLogic.empty())
		t.expect(#none.looks).toBe(1)
		t.expect(`{none.looks[1].id}|{none.looks[1].on}`).toBe("|true")
		t.expect(#none.items).toBe(0)
		local p = profileOwning({ "lotus", "birchDawn" }, { "sundial", "starScope", "petBed" })
		StyleLogic.equip(p, "beam", "lotus")
		local w = StyleLogic.wardrobe(StyleLogic.snapshot(p))
		local looks = {}
		for _, e in w.looks do
			table.insert(looks, `{e.id}:{e.on}`)
		end
		t.expect(table.concat(looks, ",")).toBe(":false,birchDawn:false,lotus:true") -- catalogue order
		local items = {}
		for _, e in w.items do
			table.insert(items, `{e.id}:{e.on}`)
		end
		t.expect(table.concat(items, ",")).toBe("starScope:false,sundial:true,petBed:true")
		local all = profileOwning({}, {})
		for _, l in Style.looks do
			StyleLogic.grant(all, "beam", l.id)
		end
		for _, item in Style.items do
			StyleLogic.grant(all, "decor", item.id)
		end
		local wa = StyleLogic.wardrobe(StyleLogic.snapshot(all))
		t.expect(#wa.looks).toBe(17) -- the heater's own + 16 (owner 2026-12-09: Fern and Smoke Quartz removed)
		t.expect(#wa.items).toBe(12)
		t.expect(StyleLogic.wardrobe(nil).looks[1].id).toBe("")
	end)

	t.test("STY-01-AC4 layout: tabs, segments and tiles on the 13 HUD frames", function()
		local G, B = StyleLayout.GAP, StyleLayout.BUTTON
		t.expect(G).toBe(12)
		t.expect(StyleLayout.TILE).toBe(72)
		t.expect(StyleLayout.TEXT >= TEXT_FLOOR and StyleLayout.NAME_TEXT >= TEXT_FLOOR).toBe(true)
		t.expect(StyleLayout.SEGMENT_TEXT >= TEXT_FLOOR).toBe(true)
		-- tabs: Style lives under Items regardless of synergy unlocks
		t.expect(table.concat(HuddlesLayout.tabNames(0), ",")).toBe("Collection,Builds")
		t.expect(table.concat(HuddlesLayout.tabNames(2), ",")).toBe("Collection,Huddles,Builds")
		t.expect(UiText.panel.Style).toBe("Style")
		t.expect(UiText.panel.Titles).toBe(nil)
		local ref = StyleLayout.reference()
		local problems: { string } = {}
		local function check(name: string, ok: boolean)
			if not ok and #problems < 20 then
				table.insert(problems, name)
			end
		end
		for _, dev in DEVICES do
			local tag = dev.name
			local w, h = bodyOf(dev)
			local cardW = cardOf(dev)
			for _, names in { { "Items", "Style" }, HuddlesLayout.tabNames(0), HuddlesLayout.tabNames(1) } do
				local labels = {}
				for i, name in names do
					labels[i] = UiText.panel[name]
				end
				local tabs, size = HuddlesLayout.tabs(cardW, labels)
				check(`{tag} tab text`, size >= TEXT_FLOOR)
				for i, r in tabs do
					check(`{tag} tab {i} 48`, near(r.h, B))
				end
			end
			-- segments
			local segs = StyleLayout.segments(w)
			for i, r in segs do
				check(`{tag} segment {i} 48`, near(r.h, B) and r.w >= B - EPS)
				check(`{tag} segment {i} inside`, inside(r, w - G))
				local tw = measure(UiText.style[StyleLayout.PARTS[i]], math.huge, StyleLayout.SEGMENT_TEXT, true)
				check(`{tag} segment {i} text fits`, tw + 16 <= r.w + EPS)
				if i > 1 then
					check(`{tag} segments one gap`, near(r.x - (segs[i - 1].x + segs[i - 1].w), G))
				end
			end
			-- tiles: 19 looks or 12 items, cards one gap apart, under the segments
			local g = StyleLayout.tiles(w, measure)
			check(`{tag} grid within the body`, g.gridW <= w - G + EPS)
			check(`{tag} tile 72`, near(g.tile.w, 72) and near(g.tile.h, 72))
			for _, part in { "tile", "name", "state" } do
				check(`{tag} {part} inside the card`, inside((g :: any)[part], g.cardW, g.cardH))
			end
			check(`{tag} tile/name apart`, not HudLayout.overlaps(g.tile, g.name))
			check(`{tag} name/state apart`, not HudLayout.overlaps(g.name, g.state))
			check(`{tag} tile/text gap`, g.name.x - (g.tile.x + g.tile.w) >= G - EPS)
			for i = 1, 19 do
				local r = StyleLayout.card(g, i)
				check(`{tag} card {i} under the segments`, r.y >= B + G - EPS)
				check(`{tag} card {i} inside`, inside(r, w - G))
				if i > 1 and (i - 1) % g.cols ~= 0 then
					local prev = StyleLayout.card(g, i - 1)
					check(`{tag} cards {i - 1}/{i} one gap`, near(r.x - (prev.x + prev.w), G))
				end
				if i > g.cols then
					local above = StyleLayout.card(g, i - g.cols)
					check(`{tag} card {i} one gap under`, near(r.y - (above.y + above.h), G))
				end
			end
			check(`{tag} height`, near(StyleLayout.height(g, 19), StyleLayout.card(g, 19).y + g.cardH))
			for _, s in ref.names do
				local tw, th = measure(s, g.name.w - StyleLayout.WRAP_SLACK, StyleLayout.NAME_TEXT, true)
				check(`{tag} name "{s}" fits`, th <= g.name.h + EPS and tw <= g.name.w + EPS)
				check(`{tag} name "{s}" two lines`, th <= StyleLayout.NAME_LINES * StyleLayout.NAME_TEXT + EPS)
			end
			for _, s in ref.states do
				local tw = measure(s, math.huge, StyleLayout.TEXT, false)
				check(`{tag} state "{s}" one line`, tw <= g.state.w + EPS)
			end
			-- the Titles part's grid: the segments scroll with the cards, so a card is never taller than the body
			local tg = TitlesLayout.grid(w, h - StyleLayout.TOP, measure, true) -- the wardrobe's (StyleController)
			check(`{tag} title card within the body`, tg.cardH <= h + EPS)
		end
		t.expect(table.concat(problems, "; ")).toBe("")
	end)

	-- Engine -------------------------------------------------------------------------------------------

	t.test("STY-01-AC2 engine: StyleEquip through its Guard pipeline; bad calls rejected and logged", function()
		local p = livePlayer(t)
		local Server = ServerScriptService.Server
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Guard = require(Server.Net.Guard) :: any
		local StyleSystem = require(Server.Systems.Style) :: any
		local profile = PlayerData.get(p)
		t.expect(profile ~= nil).toBe(true)
		PlayerData.markQA(p)
		local saved = PlayerData.deepCopy(profile.style)
		local ok, err = pcall(function()
			profile.style = StyleLogic.empty()
			for _, id in { "lagoon", "moonbeam" } do
				StyleLogic.grant(profile, "beam", id)
			end
			for _, id in { "birchStump", "mushroomTrio", "shellPile" } do
				StyleLogic.grant(profile, "decor", id)
			end
			task.wait(1.1) -- a fresh rate bucket
			local function send(...: any)
				Guard.dispatch(StyleSystem.REMOTE, p, ...)
			end
			send("beam", "moonbeam")
			t.expect(p:GetAttribute(StyleSystem.ATTRIBUTE)).toBe("moonbeam")
			send("beam", "")
			t.expect(p:GetAttribute(StyleSystem.ATTRIBUTE)).toBe(nil)
			task.wait(1.1)
			local before = snap(profile)
			local n0 = #StyleSystem.rejections(p)
			send("beam", "starlight") -- unowned
			send("hat", "lagoon") -- unknown kind
			send("beam", string.rep("a", 33)) -- oversize
			send("beam", 5) -- a number
			Guard.flushDrops(p)
			local log = StyleSystem.rejections(p)
			t.expect(#log - n0).toBe(4)
			t.expect(table.concat({ log[#log - 3], log[#log - 2], log[#log - 1], log[#log] }, ","))
				.toBe("unowned,kind,args,args")
			t.expect(snap(profile)).toBe(before)
			-- decor on, its slot-mate on, off
			task.wait(2.1)
			send("decor", "mushroomTrio", true)
			t.expect(profile.style.shown.S1).toBe("mushroomTrio")
			send("decor", "birchStump")
			t.expect(profile.style.shown.S1).toBe("birchStump")
			send("decor", "birchStump", false)
			t.expect(profile.style.shown.S1).toBe(nil)
			-- 10 calls in one second: at most the burst and the refill pass, the rest "rate"
			task.wait(2.1)
			for _ = 1, 10 do
				send("beam", "lagoon")
			end
			Guard.flushDrops(p)
			local rated = 0
			for _, r in StyleSystem.rejections(p) do
				rated += if r == "rate" then 1 else 0
			end
			t.expect(rated >= 5).toBe(true)
		end)
		profile.style = saved
		p:SetAttribute(StyleSystem.ATTRIBUTE, if saved.beam ~= "" then saved.beam else nil)
		if not ok then
			error(err, 0)
		end
	end)
end
