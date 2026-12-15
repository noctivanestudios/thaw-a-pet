--!strict
-- ACH-02: the Achievements panel, rail button and toast (GAME_SPEC R28, §8 "Achievements panel" and
-- "Achievement toast"; spec rev 111, rev 117). Unit (pure Shared modules; offline in Lune:
-- `lune run tools/sim/run_specs.luau AchievementsUi.spec`):
--   AC1 the rail (Achievements in Notes' place, caption Trophies, no Notes key left), the header
--     segments (HuddlesLayout.tabs: 48 px, 12 px apart, clear of Close, text at least 18 px) and the
--     Zones / General / Secrets layouts (Logic/AchievementsLayout) on the 13 HUD device frames with none,
--     some and all achievements done and 1 and 8 zones unlocked: chips 48 px and 12 px apart, rows at
--     least 64 px tall and 12 px apart, text at least 18 px on phones, nothing overlaps or clips, every
--     text fits its block, and on 667 x 375 two full rows show under the chips in every zone;
--   AC2 the client view (AchievementLogic.view): zones 4-8 send only their row count, an open secret
--     row and the unfound secrets send nothing but their place, done ones name and reward, unlocked
--     rows carry id, progress and pips, rows of an unbuilt mechanic are absent;
--   rev 117: pine.od ("Full Power", Overdrive in Pine) waits for the Forge, where Overdrive opens
--     (rev 109): a "??????" row in Pine until then, it never counts before, and opens with the Forge;
--   the toast texts (one per completion, merged, a title in the achievement toast, a test fixture's
--     payload silent) and the zone the panel opens on.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Achievements = require(Shared.Config.Achievements) :: any
local AchievementLogic = require(Shared.Logic.AchievementLogic) :: any
local AchievementsLayout = require(Shared.Logic.AchievementsLayout) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local HuddlesLayout = require(Shared.Logic.HuddlesLayout) :: any
local TitlesLayout = require(Shared.Logic.TitlesLayout) :: any
local StyleLogic = require(Shared.Logic.StyleLogic) :: any
local RewardQueue = require(Shared.Logic.RewardQueue)
local Biomes = require(Shared.Config.Biomes) :: any
local UiText = require(Shared.Config.UiText) :: any
local Server = game:GetService("ServerScriptService"):WaitForChild("Server")
local Secrets = require(Server:WaitForChild("Secrets"):WaitForChild("Catalogue")) :: any

local EPS = 1e-6
local TEXT_FLOOR = 18

-- HUD device frames (as tests/PetsPanel.spec and tests/Titles.spec).
local DEVICES: { any } = {
	{ name = "320 px safe width (small portrait phone)", w = 320, h = 548, touch = true },
	{ name = "667x375 phone", w = 666, h = 316, touch = true, phone667 = true },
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

local function layoutOf(dev: any): any
	local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
	return HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
end

-- The panel card and its body (HudController: body inset 16, header 64, bottom pad 16).
local function cardOf(dev: any): (number, number)
	return HudLayout.card(layoutOf(dev))
end

local function bodyOf(dev: any): (number, number)
	local cw, ch = cardOf(dev)
	return cw - 32, ch - 80
end

-- A conservative stand-in for TextService (as tests/Titles.spec): 0.5 em a character, lines as tall
-- as the text size, greedy word wrap; math.huge = one line.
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

local function within(r: any, outer: any): boolean
	return r.x >= outer.x - EPS
		and r.y >= outer.y - EPS
		and r.x + r.w <= outer.x + outer.w + EPS
		and r.y + r.h <= outer.y + outer.h + EPS
end

local function apart(a: any, b: any): boolean
	return not HudLayout.overlaps(a, b)
end

local function near(a: number, b: number): boolean
	return math.abs(a - b) < EPS
end

local ALL_ON: { [string]: boolean } = {}
for k in Achievements.MECHANICS do
	ALL_ON[k] = true
end

local function profileWith(zones: { string }?): any
	local z = {}
	for _, b in Biomes.list do
		if zones == nil or table.find(zones, b.id) then
			z[b.id] = true
		end
	end
	return {
		zones = z,
		achievements = { done = {}, counts = {}, steps = {} },
		style = StyleLogic.empty(),
		titles = { owned = {}, equipped = "" },
		stats = { dailyClaims = 0 },
		pets = {},
		album = {},
		exhibit = {},
		followSlots = 1,
	}
end

-- Every non-title tier of every row done (titles stay as the profile owns them).
local function allDone(p: any)
	for _, a in Achievements.list do
		for t, tier in a.tiers do
			if tier.rule.kind ~= "title" then
				AchievementLogic.markDone(p, a, t)
			end
		end
	end
end

-- The secrets as built (SEC-01/SEC-02 flip `built`); found ones per `found`. Owner 2026-12-09: the lava
-- fall's and the hollow log's went with their rewards (never built again), so 12.
local function secretList(): { any }
	local out = {}
	for _, s in Secrets.list do
		if s.reward == nil then
			continue
		end
		local c = table.clone(s)
		c.built = true
		table.insert(out, c)
	end
	return out
end

local function keys(t: any): string
	local out = {}
	for k in t do
		table.insert(out, tostring(k))
	end
	table.sort(out)
	return table.concat(out, ",")
end

-- Checks the rects of one list: rows >= 64 tall, one gap apart, every part inside its row and apart.
local function checkList(
	check: (string, boolean) -> (),
	tag: string,
	list: any,
	texts: { any },
	w: number,
	compact: boolean
)
	local G = AchievementsLayout.GAP
	local s = AchievementsLayout.sizes(compact)
	for i, rr in list.rows do
		local rt = texts[i]
		local where = `{tag} row {i}`
		check(`{where} >= 64 tall`, rr.h >= AchievementsLayout.ROW_MIN - EPS)
		check(`{where} inside the list`, inside(rr.frame, w - AchievementsLayout.SCROLLBAR_GAP))
		if i > 1 then
			local prev = list.rows[i - 1]
			check(`{where} one gap under`, near(rr.y - (prev.y + prev.h), G))
		end
		local parts = { rr.tile, rr.name }
		check(`{where} tile 48`, near(rr.tile.w, 48) and near(rr.tile.h, 48))
		if rr.how then
			table.insert(parts, rr.how)
		end
		if rr.progress then
			table.insert(parts, rr.progress)
		end
		if rr.tick then
			table.insert(parts, rr.tick)
		end
		for _, part in parts do
			check(`{where} part inside`, within(part, rr.frame))
		end
		for a = 1, #parts do
			for b = a + 1, #parts do
				check(`{where} parts {a}/{b} apart`, apart(parts[a], parts[b]))
			end
		end
		if rr.pips then
			for _, pip in rr.pips do
				check(`{where} pip inside`, within(pip, rr.frame))
				for _, part in { rr.tile, rr.name, rr.how } do
					if part then
						check(`{where} pip apart`, apart(pip, part))
					end
				end
			end
		end
		-- text: the measured wrap fits the block, no word wider than it; sizes on the floor
		local nw, nh = measure(rt.name, rr.name.w - AchievementsLayout.WRAP_SLACK, s.name, true)
		check(`{where} name "{rt.name}" fits`, nh <= rr.name.h + EPS and nw <= rr.name.w + EPS)
		if rt.how and rr.how then
			local hw, hh = measure(rt.how, rr.how.w - AchievementsLayout.WRAP_SLACK, s.how, false)
			check(`{where} how "{rt.how}" fits`, hh <= rr.how.h + EPS and hw <= rr.how.w + EPS)
		end
		if rt.progress and rr.progress then
			local pw = measure(rt.progress, math.huge, s.how, false)
			check(`{where} progress fits`, pw <= rr.progress.w + EPS)
		end
	end
end

return function(t: any)
	local function checker(tag: string): (string, boolean) -> ()
		local failures: { string } = {}
		local function check(name: string, ok: boolean)
			if not ok and #failures < 12 then
				table.insert(failures, name)
			end
		end
		return function(name: string, ok: boolean)
			check(name, ok)
			if not ok then
				t.expect(`{tag}: {name}`).toBe(`{tag}: ok`)
			end
		end
	end

	t.test("ACH-02-AC1 rail: Achievements in Notes' place, caption Trophies, no badge, no Notes key", function()
		t.expect(table.concat(HudLayout.RAIL_ORDER, ",")).toBe("Collection,Album,Upgrades,Shop,Items,Achievements")
		t.expect(table.concat(UiText.RAIL_ORDER, ",")).toBe("Collection,Album,Upgrades,Shop,Items,Achievements")
		-- spec rev 158 (owner 2026-12-09): one name everywhere the player sees it, "Trophies"
		t.expect(UiText.rail.Achievements).toBe("Trophies")
		t.expect(UiText.railShort.Achievements).toBe("Trophies")
		t.expect(UiText.achievements.title).toBe("Trophies")
		t.expect(UiText.rail.Notes).toBe(nil)
		t.expect(UiText.railShort.Notes).toBe(nil)
		t.expect(UiText.panel.Notes).toBe(nil)
		t.expect(UiText.notes).toBe(nil)
		-- the segment panels' tab labels
		local labels = {}
		for _, name in AchievementsLayout.SEGMENTS do
			table.insert(labels, UiText.panel[name])
		end
		t.expect(table.concat(labels, ",")).toBe("Zones,General,Secrets")
		t.expect(AchievementsLayout.SEGMENTS[1]).toBe("Achievements") -- the rail key opens Zones
		t.expect(#AchievementsLayout.segments(0)).toBe(2)
		t.expect(#AchievementsLayout.segments(3)).toBe(3)
		-- the Field Notes modules are gone with the panel (rev 111)
		local Logic = Shared:FindFirstChild("Logic")
		local Config = Shared:FindFirstChild("Config")
		t.expect(Logic and Logic:FindFirstChild("NotesLayout")).toBe(nil)
		t.expect(Logic and Logic:FindFirstChild("NoteLogic")).toBe(nil)
		t.expect(Config and Config:FindFirstChild("Notes")).toBe(nil)
	end)

	t.test("ACH-02-AC1 layout: segments, chips, rows and secret tiles on the 13 HUD frames", function()
		local check = checker("layout")
		local G, B = AchievementsLayout.GAP, AchievementsLayout.BUTTON
		check("gap 12", G == 12)
		check("chip 48", AchievementsLayout.CHIP == 48)
		check("row 64", AchievementsLayout.ROW_MIN == 64)
		check(
			"text floors",
			AchievementsLayout.TEXT.compact.name >= TEXT_FLOOR
				and AchievementsLayout.TEXT.compact.how >= TEXT_FLOOR
				and AchievementsLayout.SECRET_TEXT >= TEXT_FLOOR
		)
		-- fixture views: none, some, all done; 1 and 8 zones unlocked; 12 secrets, some found
		local list = secretList()
		local views: { [string]: any } = {}
		local p0 = profileWith({ "birch" })
		views["1 zone none"] = AchievementLogic.view(p0, ALL_ON, list)
		local p1 = profileWith()
		views["8 zones none"] = AchievementLogic.view(p1, ALL_ON, list)
		local p2 = profileWith()
		for _, id in { "birch.catch5", "amber.dig", "coral.shell", "pine.night", "forge.warm", "gen.gallery" } do
			AchievementLogic.markDone(p2, Achievements.byId[id], 1)
		end
		AchievementLogic.markDone(p2, Achievements.byId["gen.freed"], 1)
		p2.achievements.counts["birch.catch5"] = nil
		p2.achievements.counts["sanctum.catch80"] = 79
		p2.achievements.done[list[1].id] = 1
		p2.achievements.done[list[5].id] = 1
		views["8 zones some"] = AchievementLogic.view(p2, ALL_ON, list)
		local p3 = profileWith()
		allDone(p3)
		for _, s in list do
			p3.achievements.done[s.id] = 1
		end
		views["8 zones all"] = AchievementLogic.view(p3, ALL_ON, list)
		local labels = {}
		for _, name in AchievementsLayout.SEGMENTS do
			table.insert(labels, UiText.panel[name])
		end
		for _, dev in DEVICES do
			local l = layoutOf(dev)
			local compact = l.compact
			local cardW = cardOf(dev)
			local w, h = bodyOf(dev)
			-- header segments
			local tabs, size = HuddlesLayout.tabs(cardW, labels)
			check(`{dev.name} tab text {size}`, size >= TEXT_FLOOR)
			local close = {
				x = cardW - TitlesLayout.CLOSE_INSET - TitlesLayout.CLOSE,
				y = TitlesLayout.CLOSE_INSET,
				w = 48,
				h = 48,
			}
			for i, r in tabs do
				check(`{dev.name} tab {i} 48`, near(r.h, B) and r.w >= B - EPS)
				check(`{dev.name} tab {i} clear of Close`, HudLayout.distance(r, close) >= G - EPS)
				local tw = measure(labels[i], math.huge, size, true)
				check(`{dev.name} tab "{labels[i]}" fits`, tw + 2 * HuddlesLayout.TAB_PAD_MIN <= r.w + EPS)
				if i > 1 then
					check(`{dev.name} tabs {i - 1}/{i} one gap`, near(r.x - (tabs[i - 1].x + tabs[i - 1].w), G))
				end
			end
			for vname, v in views do
				local tag = `{dev.name} {vname}`
				-- Zones: every zone chosen in turn
				for _, z in v.zones do
					local texts = {}
					if z.open then
						for i, row in z.rows do
							texts[i] = AchievementsLayout.rowText(row)
						end
					else
						for i = 1, z.count do
							texts[i] = AchievementsLayout.rowText(nil)
						end
					end
					local b = Biomes.byId[z.zone]
					local lay = AchievementsLayout.zones(w, h, #v.zones, b.name, texts, compact, measure)
					for i, c in lay.chips do
						check(`{tag} chip {i} 48`, near(c.w, 48) and near(c.h, 48))
						check(`{tag} chip {i} inside`, inside(c, w - AchievementsLayout.SCROLLBAR_GAP))
						for j = i + 1, #lay.chips do
							check(`{tag} chips {i}/{j} gap`, HudLayout.distance(c, lay.chips[j]) >= G - EPS)
						end
					end
					local chipsBottom = 0
					for _, c in lay.chips do
						chipsBottom = math.max(chipsBottom, c.y + c.h)
					end
					if lay.name then
						for _, c in lay.chips do
							check(`{tag} name apart from the chips`, HudLayout.distance(lay.name, c) >= G - EPS)
						end
						local nsize = AchievementsLayout.sizes(compact).name
						local nw, nh = measure(b.name, lay.name.w - AchievementsLayout.WRAP_SLACK, nsize, true)
						check(`{tag} zone name fits`, nw <= lay.name.w + EPS and nh <= lay.name.h + EPS)
					end
					check(`{tag} rows under the chips`, lay.list.top >= chipsBottom + G - EPS)
					checkList(check, `{tag} {z.zone}`, lay.list, texts, w, compact)
					if dev.phone667 then
						local second = lay.list.rows[2]
						check(`{tag} {z.zone} two full rows`, second ~= nil and second.y + second.h <= h + EPS)
					end
				end
				-- General
				local gtexts = {}
				for i, row in v.general do
					gtexts[i] = AchievementsLayout.rowText(row)
				end
				local glist = AchievementsLayout.list(w, 0, gtexts, compact, measure)
				checkList(check, `{tag} general`, glist, gtexts, w, compact)
				-- Secrets
				local grid = AchievementsLayout.secrets(w, #v.secrets)
				for i, cell in grid.cells do
					check(`{tag} secret {i} 72`, near(cell.tile.w, 72) and near(cell.tile.h, 72))
					check(`{tag} secret {i} inside`, inside(cell.tile, w - AchievementsLayout.SCROLLBAR_GAP))
					for j = i + 1, #grid.cells do
						check(`{tag} secrets {i}/{j} gap`, HudLayout.distance(cell.tile, grid.cells[j].tile) >= G - EPS)
						check(`{tag} secret names {i}/{j} apart`, apart(cell.name, grid.cells[j].name))
					end
					local s = v.secrets[i]
					if s.found and s.name then
						local _, nh = measure(s.name, cell.name.w - AchievementsLayout.WRAP_SLACK, 18, false)
						check(`{tag} secret name "{s.name}" two lines`, nh <= 2 * 18 + EPS)
					end
				end
			end
		end
	end)

	t.test("ACH-02-AC2 the view: locked zones send counts only, secret rows and secrets their place only", function()
		local list = secretList()
		local p = profileWith({ "birch", "amber", "coral" })
		-- one done secret general row (Beyond the Ice: its title owned), one open (Night Light)
		p.titles.owned.beyondTheIce = true
		AchievementLogic.markDone(p, Achievements.byId["birch.catch5"], 1)
		p.achievements.counts["birch.medium"] = nil
		p.achievements.counts["coral.rare3"] = 2
		-- 2 of 12 secrets found
		p.achievements.done[list[2].id] = 1
		p.achievements.done[list[9].id] = 1
		local v = AchievementLogic.view(p, ALL_ON, list)
		for i, z in v.zones do
			if i <= 3 then
				t.expect(z.open).toBe(true)
				t.expect(#z.rows).toBe(z.count)
				for _, row in z.rows do
					t.expect(type(row.id)).toBe("string")
					t.expect(type(row.tiers)).toBe("number")
					local rt = AchievementsLayout.rowText(row)
					t.expect(type(rt.how)).toBe("string")
					t.expect(rt.reward ~= nil).toBe(true)
				end
			else
				-- zones 4-8: the count and nothing else
				t.expect(`{z.zone}:{keys(z)}`).toBe(`{z.zone}:count,open,zone`)
				t.expect(z.open).toBe(false)
				local rt = AchievementsLayout.rowText(nil)
				t.expect(rt.name).toBe("??????")
				t.expect(rt.how == nil and rt.reward == nil and rt.progress == nil).toBe(true)
			end
		end
		-- progress on an open counter row, a tick on a done one
		local coral = v.zones[3]
		for _, row in coral.rows do
			if row.id == "coral.rare3" then
				t.expect(`{row.have}/{row.need}`).toBe("2/3")
				t.expect(AchievementsLayout.rowText(row).progress).toBe("2 / 3")
			end
		end
		for _, row in v.zones[1].rows do
			if row.id == "birch.catch5" then
				t.expect(row.tier).toBe(nil)
				t.expect(AchievementsLayout.rowText(row).done).toBe(true)
			end
		end
		-- general: the open secret row is a bare place; the done one names itself; tiered rows carry pips
		local hidden, divine = 0, false
		for _, row in v.general do
			if row.hidden then
				hidden += 1
				t.expect(keys(row)).toBe("hidden")
				local rt = AchievementsLayout.rowText(row)
				t.expect(rt.name == "??????" and rt.hidden == true and rt.how == nil).toBe(true)
			elseif row.id == "gen.divine" then
				divine = true
			elseif row.id == "gen.freed" then
				t.expect(#row.pips).toBe(6)
				t.expect(#(AchievementsLayout.rowText(row).pips or {})).toBe(6)
			end
		end
		t.expect(divine).toBe(true)
		t.expect(hidden).toBe(3) -- Night Light, Pristine Finder and She was a fairy
		-- secrets: 12 places, 2 named with their reward, 10 bare
		t.expect(#v.secrets).toBe(12)
		local found = 0
		for _, s in v.secrets do
			if s.found then
				found += 1
				t.expect(type(s.name)).toBe("string")
				t.expect(type(s.reward.kind)).toBe("string")
			else
				t.expect(keys(s)).toBe("found")
			end
		end
		t.expect(found).toBe(2)
		-- unbuilt secrets and the flag off: no Secrets segment
		t.expect(#AchievementLogic.view(p, ALL_ON, Secrets.list).secrets).toBe(#(function()
			local n = {}
			for _, s in Secrets.list do
				if s.built then
					table.insert(n, s)
				end
			end
			return n
		end)())
		local off = table.clone(ALL_ON)
		off.secrets = false
		t.expect(#AchievementLogic.view(p, off, list).secrets).toBe(0)
		-- rows of an unbuilt mechanic are absent
		off.modes = false
		local vo = AchievementLogic.view(p, off, list)
		for _, row in vo.zones[2].rows do
			t.expect(row.id ~= "amber.low").toBe(true)
		end
		-- the state snapshot keys: no legacy Field Notes fields from the server's provider
		t.expect(AchievementLogic.legacyNotes).toBe(nil)
	end)

	t.test("rev 117 pine.od waits for the Forge (Overdrive opens there, rev 109)", function()
		local od = Achievements.byId["pine.od"]
		t.expect(od.zone).toBe("pine")
		t.expect(od.after).toBe("forge")
		t.expect(od.tiers[1].rule.kind).toBe("mode")
		t.expect(od.tiers[1].rule.value).toBe("overdrive")
		t.expect(od.tiers[1].reward.id).toBe("moonbeam")
		local p = profileWith({ "birch", "amber", "coral", "pine" })
		t.expect(AchievementLogic.open(p, od, ALL_ON)).toBe(false)
		local v = AchievementLogic.view(p, ALL_ON)
		local pine = v.zones[4]
		t.expect(pine.count).toBe(7) -- the zone's row count stays
		local locked = 0
		for _, row in pine.rows do
			t.expect(row.id ~= "pine.od").toBe(true)
			if row.locked then
				locked += 1
				t.expect(keys(row)).toBe("locked")
				t.expect(AchievementsLayout.rowText(row).name).toBe("??????")
			end
		end
		t.expect(locked).toBe(1)
		-- an Overdrive crack in Pine before the Forge counts for nothing
		local e = { kind = "catch", zone = "pine", mode = "overdrive", sp = nil }
		local done = AchievementLogic.collect(p, e, ALL_ON)
		for _, c in done do
			t.expect(c.ach.id ~= "pine.od").toBe(true)
		end
		t.expect(AchievementLogic.isDone(p, "pine.od")).toBe(false)
		-- the Forge unlocked: listed with its text and completes on the next Overdrive crack in Pine
		p.zones.forge = true
		t.expect(AchievementLogic.open(p, od, ALL_ON)).toBe(true)
		local listed = false
		for _, row in AchievementLogic.view(p, ALL_ON).zones[4].rows do
			listed = listed or row.id == "pine.od"
		end
		t.expect(listed).toBe(true)
		local hit = false
		for _, c in AchievementLogic.collect(p, e, ALL_ON) do
			hit = hit or c.ach.id == "pine.od"
		end
		t.expect(hit).toBe(true)
		t.expect(UiText.achievements.how["pine.od"]).toBe("Thaw a block in Overdrive in Pine")
		-- every `after` zone is a later zone than the row's own
		for _, a in Achievements.zone do
			if a.after then
				t.expect(`{a.id}:{Biomes.byId[a.after].index > Biomes.byId[a.zone].index}`).toBe(`{a.id}:true`)
			end
		end
	end)

	t.test("Reward queue retries interrupted grants and keeps unread categories independent", function()
		local state = RewardQueue.new()
		RewardQueue.push(state, "A", "Crystal", "beams")
		RewardQueue.push(state, "B", "Home", "decor")
		RewardQueue.push(state, "C", "Boost", "items")
		RewardQueue.push(state, "C", "Boost", "items")
		local first = state.pending[1]
		t.expect(RewardQueue.finish(state, first, 0.5)).toBe(false)
		t.expect(#state.pending).toBe(4)
		t.expect(state.pending[1] == first).toBe(true)
		t.expect(RewardQueue.finish(state, first, 3)).toBe(true)
		t.expect(RewardQueue.finish(state, first, 3)).toBe(false)
		t.expect(state.pending[1].text).toBe("B")
		t.expect(#state.pending).toBe(3)
		RewardQueue.seen(state, "beams")
		t.expect(RewardQueue.styleNew(state)).toBe(true)
		RewardQueue.seen(state, "decor")
		t.expect(RewardQueue.styleNew(state)).toBe(false)
		t.expect(state.unseen.items).toBe(true)
	end)

	t.test("ACH-02 live rewards keep every grant, destination, amount and secret in order", function()
		local notices = AchievementsLayout.rewardNotices
		local items: { any } = {
			{ name = "Open House", reward = { kind = "decor", id = "birchStump" } },
			{ name = "Hollow Log", scope = "secret", reward = { kind = "beam", id = "birchDawn" } },
			{ name = "Rare Looks", reward = { kind = "title", name = "Golden Touch" } },
			{ name = "Birch Naturalist", reward = { kind = "boost", id = "incomeRush10", minutes = 10 } },
			{ name = "Five Friends", reward = { kind = "coins", coins = 30 } },
		}
		local lines = notices({ items = items })
		t.expect(#lines).toBe(5)
		t.expect(lines[1].text).toBe("New pen decor | Open House\nBirch Stump Stool\nItems | Style | Decor")
		t.expect(lines[1].section).toBe("decor")
		t.expect(lines[2].text).toBe("Secret found: Hollow Log\nBirch Dawn\nItems | Style | Beams")
		t.expect(lines[2].section).toBe("beams")
		t.expect(lines[3].text).toBe("New title | Rare Looks\nGolden Touch\nItems | Style | Titles")
		t.expect(lines[3].section).toBe("titles")
		t.expect(lines[4].text).toBe("Birch Naturalist\nIncome Rush 10 min added to Items")
		t.expect(lines[4].section).toBe("items")
		t.expect(lines[5].text).toBe("Five Friends\n+30 Coins")
		t.expect(lines[5].icon).toBe("Coin")
		t.expect(lines[5].section == nil).toBe(true)
		t.expect(#notices({ items = items, test = true })).toBe(0)
		local malformed: { any } = { false, {}, items[1] }
		t.expect(#notices({ items = malformed })).toBe(1)
	end)

	t.test("ACH-02 toast texts: one per completion, merged, titles inside, fixtures silent", function()
		local function item(name: string, reward: any, scope: string?): any
			return { id = "x", tier = 1, scope = scope or "zone", name = name, reward = reward }
		end
		local T = AchievementsLayout.toastText
		t.expect(T({ items = { item("Five Friends", { kind = "coins", coins = 0 }) } })).toBe("Five Friends")
		t.expect(T({ items = { item("Five Friends", { kind = "coins", coins = 30 }) } }))
			.toBe("Five Friends: +30 Coins")
		t.expect(T({ items = { item("Polar Trio", { kind = "coins", coins = 12e9 }) } })).toBe("Polar Trio: +12B Coins")
		t.expect(T({ items = { item("Moonlit Pond", { kind = "beam", id = "birchDawn" }) } }))
			.toBe("Moonlit Pond: new beam look")
		t.expect(T({ items = { item("Open House", { kind = "decor", id = "birchStump" }) } }))
			.toBe("Open House: pen decor")
		-- rev 151: the found12 rows give Income Rush; a stale "ember" item reads as the plain name
		t.expect(T({ items = { item("Birch Naturalist", { kind = "boost", minutes = 10 }) } }))
			.toBe("Birch Naturalist: Income x2 for 10 min")
		t.expect(T({ items = { item("Birch Naturalist", { kind = "boost", id = "incomeRush10", minutes = 10 }) } }))
			.toBe("Income Rush 10 min added to Items")
		t.expect(T({ items = { item("Birch Naturalist", { kind = "ember", zone = "birch" }) } }))
			.toBe("Birch Naturalist")
		t.expect(T({ items = { item("Full Gallery", { kind = "boost", minutes = 10 }) } }))
			.toBe("Full Gallery: Income x2 for 10 min")
		t.expect(T({ items = { item("Pet Rescuer", { kind = "title", id = "firstThaw", name = "First Thaw" }) } }))
			.toBe("Pet Rescuer: title First Thaw")
		t.expect(T({ items = { { tier = 1, scope = "secret", name = "Hollow Log", reward = { kind = "beam" } } } }))
			.toBe("Secret found: Hollow Log")
		local three =
			{ items = { item("A", { kind = "beam" }), item("B", { kind = "decor" }), item("C", { kind = "boost" }) } }
		t.expect(T(three)).toBe("3 trophies") -- spec rev 158: the panel's one name
		local first = item("Pet Rescuer", { kind = "title", id = "firstThaw", name = "First Thaw" })
		local other = item("Frost", { kind = "title", id = "frostbitten", name = "Frostbitten" })
		t.expect(T({ items = { first, other } })).toBe("2 trophies: title First Thaw")
		t.expect(T({ items = { other, first } })).toBe("2 trophies: title First Thaw")
		local fairy = item("She was a fairy", { kind = "title", id = "sheWasAFairy", name = "She was a fairy" })
		t.expect(T({ items = { fairy } })).toBe("Title unlocked: She was a fairy")
		t.expect(T({ items = { first, other, fairy } })).toBe("3 trophies | First Thaw | She was a fairy")
		t.expect(T({ items = { fairy, first, other } })).toBe("3 trophies | First Thaw | She was a fairy")
		t.expect(T({ items = { other, fairy } })).toBe("2 trophies: title She was a fairy")
		t.expect(T({ items = { first, fairy }, test = true })).toBe(nil)
		t.expect(T({ items = { first, other }, test = true })).toBe(nil)
		t.expect(T({ items = { other, item("A", { kind = "beam" }) } })).toBe("2 trophies")
		three.test = true
		t.expect(T(three)).toBe(nil)
		t.expect(T({ items = {} })).toBe(nil)
		t.expect(T(nil)).toBe(nil)
		t.expect(T({ items = "x" })).toBe(nil)
		t.expect(AchievementsLayout.hasTitle({ items = { item("P", { kind = "title", name = "X" }) } })).toBe(true)
		t.expect(AchievementsLayout.hasTitle(three)).toBe(false)
		-- every toast and panel string is plain ASCII (the glyph rule)
		for k, s in UiText.achievements do
			if type(s) == "string" then
				for _, code in utf8.codes(s) do
					t.expect(`{k}:{code <= 126}`).toBe(`{k}:true`)
				end
			end
		end
	end)

	t.test("ACH-02 the panel opens on the zone the player stands in (the hub: the newest unlocked)", function()
		local v = AchievementLogic.view(profileWith({ "birch", "amber", "coral" }), ALL_ON)
		t.expect(AchievementsLayout.startZone(v, "amber")).toBe("amber")
		t.expect(AchievementsLayout.startZone(v, nil)).toBe("coral")
		t.expect(AchievementsLayout.startZone(v, "polar")).toBe("coral") -- a locked zone: the newest open
		t.expect(AchievementsLayout.startZone(nil, "amber")).toBe("birch")
	end)
end
