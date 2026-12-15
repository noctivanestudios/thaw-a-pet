--!strict
-- HDL-02: the Huddles tab and the "Huddle complete!" card (GAME_SPEC R37, §8 "Huddles tab.", "Huddle
-- card."); spec rev 115: the player sees the Synergies tab and the "Synergy unlocked!" card (the state's
-- title, the completion's members, one plain line on what to do), shown 0.25 s after the reveal. Unit (pure Shared modules plus the server catalogue; offline in Lune:
-- `lune run tools/sim/run_specs.luau Huddles.spec`):
--   AC2 Logic/HuddlesLayout on the 13 HUD device frames (as PetsPanel.spec and Titles.spec): the
--     "Pets | Synergies | Builds" header (rev 111) (absent Huddles tab with 0 revealed; 48 px tabs, 12 px apart,
--     clear of Close, text >= 18 px, every label fits; Pets | Style unchanged), the tab's plates with 1
--     and the full catalogue, with and without Follow them (48 px targets, 12 px gaps, text >= 18 px, nothing
--     overlaps, every catalogue name and effect fits), a 4-member huddle with 2 found (one not owned)
--     and 2 never found (two pets, one dimmed, two plain "?" slots with no id, the same tile size).
--   AC1 the card on every frame for every catalogue huddle, with and without Follow them and with and
--     without the boost row: inside the frame, clear of the top band, rail, touch keep boxes, chat and
--     player list (or, where no clear spot exists, flagged so the controller hides the rail and the
--     touch controls; never over the chat window or the player list), 48 px buttons one gap apart,
--     text >= 18 px; the queue plays each huddle once, one at a time, only after SETTLE seconds clear of
--     the reveal card, Thaw focus, a chase and other cards, stepping aside when one comes up.
-- Engine and visual parts of AC1 and AC3 run in Studio (docs/notes checklist from the coordinator).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HuddlesLayout = require(Shared.Logic.HuddlesLayout) :: any
local TitlesLayout = require(Shared.Logic.TitlesLayout) :: any
local VouchersLayout = require(Shared.Logic.VouchersLayout) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local UiSizes = require(Shared.Logic.UiSizes) :: any
local BonusLogic = require(Shared.Logic.BonusLogic) :: any
local BonusText = require(Shared.Logic.BonusText) :: any
local UiText = require(Shared.Config.UiText) :: any
local Huddles =
	require(ServerScriptService:WaitForChild("Server"):WaitForChild("PetMeta"):WaitForChild("Huddles")) :: any

local EPS = 1e-6
local TEXT_FLOOR = 18 -- Theme.size.textMin (Theme needs Font, which the offline runner lacks)
local G, B = 12, 48
local T = UiText.huddles

-- HUD device frames (as tests/PetsPanel.spec and tests/Titles.spec).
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

local function checker(t: any, tag: string): (string, boolean) -> ()
	return function(what: string, ok: boolean)
		t.expect(`{tag} {what}:{ok}`).toBe(`{tag} {what}:true`)
	end
end

local function layoutOf(dev: any): any
	local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
	return HudLayout.compute({
		w = dev.w,
		h = dev.h,
		scale = scale,
		touch = dev.touch,
		touchCapable = dev.touch,
		chatWidthScale = HudLayout.chatWidthScaleFor(dev.w, dev.h, dev.touch),
	})
end

-- The panel card and its body in logical px (HudController: body inset 16 / 64 / 16 / 16).
local function cardOf(dev: any): (number, number)
	return HudLayout.card(layoutOf(dev))
end

local function bodyOf(dev: any): (number, number)
	local cw, ch = cardOf(dev)
	return cw - 32, ch - 80
end

-- The conservative measure the layout is checked with (0.5 em a character, greedy wrap).
local measure = HuddlesLayout.estimate

local function inside(r: any, w: number, h: number): boolean
	return r.x >= -EPS and r.y >= -EPS and r.x + r.w <= w + EPS and r.y + r.h <= h + EPS and r.w >= 0 and r.h >= 0
end

local function apart(a: any, b: any): boolean
	return not HudLayout.overlaps(a, b)
end

local function gapAtLeast(a: any, b: any, gap: number): boolean
	return HudLayout.distance(a, b) >= gap - EPS
end

local function near(a: number, b: number): boolean
	return math.abs(a - b) < EPS
end

-- One line of `s` at `size` fits `r` (no wrap): its width and height.
local function oneLine(s: string, r: any, size: number, display: boolean): boolean
	local tw, th = measure(s, math.huge, size, display)
	return tw <= r.w + EPS and th <= r.h + EPS
end

-- `s` wrapped at `r`'s width fits its height and no word is wider than it.
local function wraps(s: string, r: any, size: number, display: boolean): boolean
	local tw, th = measure(s, r.w - UiSizes.WRAP_SLACK, size, display)
	return tw <= r.w + EPS and th <= r.h + EPS
end

-- Every catalogue huddle as the client sees its name, effect and place (rev 129).
local function catalogue(): { { name: string, effect: string, members: number, place: string } }
	local out = {}
	for _, def in Huddles.list do
		table.insert(out, {
			name = def.name,
			effect = BonusText.effect(def.kind, BonusLogic.huddleValue(def)),
			members = #def.members,
			place = BonusLogic.placeOf(def),
		})
	end
	return out
end

local function plain(s: string): boolean
	for _, code in utf8.codes(s) do
		if code > 126 or code == 0xB7 or code == 0x2022 then
			return false
		end
	end
	return true
end

return function(t: any)
	t.test("HDL-02 texts: action-named buttons, short plain strings, catalogue names within NAME_MAX", function()
		local check = checker(t, "text")
		for key, s in T do
			check(`UiText.huddles.{key} plain`, plain(s))
		end
		check("Follow them", T.followThem == "Follow them")
		check("Put on base", T.putOnBase == "Put on base") -- rev 129
		check("on base state", string.format(T.onBase, 1, 2) == "1/2 on base")
		check("following state", string.format(T.following, 1, 2) == "1/2 following")
		check("Close", T.close == "Close")
		-- rev 115 (owner 2026-12-05/06): the player-facing name is Synergy; the title names the state
		check("title unlocked", T.unlocked == "Synergy unlocked!")
		check("title active", T.activeTitle == "Synergy active!")
		check("tab", UiText.panel.Huddles == "Synergies")
		check("no old title key", T.complete == nil)
		-- one plain short line: what a synergy is and what to do
		for _, key in { "cardAbout", "cardAboutBase" } do
			local s = T[key]
			check(`{key} one short line`, (utf8.len(s) or #s) <= 60 and not string.find(s, "\n"))
		end
		check("No tab introduction", T.about == nil)
		for _, s in UiText.huddleBaseReason do
			check(`Put on base refusal "{s}" plain`, plain(s))
		end
		-- no player-facing "huddle" anywhere: the tab, the card, the refusals, the achievement
		local shown: { string } = { UiText.panel.Huddles }
		for _, s in T do
			table.insert(shown, s)
		end
		for _, s in UiText.huddleReason do
			table.insert(shown, s)
		end
		for _, s in UiText.huddleBaseReason do
			table.insert(shown, s)
		end
		table.insert(shown, UiText.achievements.names["gen.huddle"])
		table.insert(shown, UiText.achievements.how["gen.huddle"])
		for _, s in shown do
			check(`"{s}" never says huddle`, not string.find(string.lower(s), "huddle", 1, true))
		end
		for _, h in catalogue() do
			check(`"{h.name}" within NAME_MAX`, (utf8.len(h.name) or #h.name) <= HuddlesLayout.NAME_MAX)
			check(`"{h.name}" plain`, plain(h.name) and plain(h.effect))
			check(`"{h.name}" 2-4 members`, h.members >= 2 and h.members <= HuddlesLayout.MAX_MEMBERS)
		end
	end)

	t.test(
		"HDL-02-AC2 views: tab only once revealed, '?' slots, dimmed found members, state and Follow them",
		function()
			local check = checker(t, "view")
			local none = HuddlesLayout.tabNames(0)
			check("no Huddles tab with 0 revealed", #none == 2 and none[2] == "Builds")
			local some = HuddlesLayout.tabNames(1)
			check(
				"Pets | Synergies | Builds with 1 revealed",
				#some == 3 and some[1] == "Collection" and some[2] == "Huddles" and some[3] == "Builds"
			)
			-- a 4-member huddle: 2 found (one owned, one released: none owned) and 2 never found
			local view: any = {
				members = { { id = "glow_newt", owned = true }, { id = "pale_cavefish", owned = false }, {}, {} } :: { any },
				place = "follow",
				active = false,
				placed = 0,
				canPlace = false,
			}
			local slots = HuddlesLayout.slots(view)
			check("4 slots", #slots == 4)
			check(
				"found and owned: the pet, bright",
				slots[1].kind == "pet" and slots[1].id == "glow_newt" and not slots[1].dim
			)
			check(
				"found, none owned: the pet, dimmed",
				slots[2].kind == "pet" and slots[2].id == "pale_cavefish" and slots[2].dim
			)
			for k = 3, 4 do
				check(`never found {k}: plain '?' with no id`, slots[k].kind == "unknown" and slots[k].id == nil)
			end
			check("no Follow them while a member is not owned", not HuddlesLayout.showAction(view))
			check("state 0/4 following", HuddlesLayout.stateText(view) == "0/4 following")
			local owned = {
				members = { { id = "a", owned = true }, { id = "b", owned = true } },
				place = "follow",
				active = false,
				placed = 1,
				canPlace = true,
			}
			check("missing members explained", HuddlesLayout.blocked(view, 4) ~= nil)
			check("insufficient follow slots", HuddlesLayout.blocked(owned, 1) == "Need 2 follow slots")
			check("protected followers", HuddlesLayout.blocked(owned, 3, "slots") == T.followFull)
			check("in trade", HuddlesLayout.blocked(owned, 3, "trade") == T.inTrade)
			check("can follow", HuddlesLayout.blocked(owned, 2) == nil)
			check("Follow them once every member is owned", HuddlesLayout.showAction(owned))
			check("Follow them label", HuddlesLayout.actionText(owned) == T.followThem)
			check("Follow them remote", HuddlesLayout.actionRemote(owned) == "HuddleFollow")
			check("follow icon: a paw", HuddlesLayout.kindIcon(owned) == "Collection")
			check("follow card line", HuddlesLayout.cardAbout(owned) == T.cardAbout)
			check("state 1/2 following", HuddlesLayout.stateText(owned) == "1/2 following")
			local active = { members = owned.members, place = "follow", active = true, placed = 2, canPlace = true }
			check("Active", HuddlesLayout.stateText(active) == T.active)
			check("no Follow them while active", not HuddlesLayout.showAction(active))
			-- rev 115: owning every member unlocks it; active only while every member is in its place
			check("unlocked title", HuddlesLayout.cardTitle(owned) == T.unlocked)
			check("active title", HuddlesLayout.cardTitle(active) == T.activeTitle)
			-- rev 129: a base synergy: its own label, remote, icon, state and card line
			local based = { members = owned.members, place = "base", active = false, placed = 1, canPlace = true }
			check("base full", HuddlesLayout.blocked(based, 2, "slots") == T.baseFull)
			check("Put on base once every member is owned", HuddlesLayout.showAction(based))
			check("Put on base label", HuddlesLayout.actionText(based) == T.putOnBase)
			check("Put on base remote", HuddlesLayout.actionRemote(based) == "HuddleBase")
			check("base icon: a house", HuddlesLayout.kindIcon(based) == "Home")
			check("base card line", HuddlesLayout.cardAbout(based) == T.cardAboutBase)
			check("state 1/2 on base", HuddlesLayout.stateText(based) == "1/2 on base")
			check("base unlocked title", HuddlesLayout.cardTitle(based) == T.unlocked)
			local baseOn = { members = owned.members, place = "base", active = true, placed = 2, canPlace = true }
			check("base Active", HuddlesLayout.stateText(baseOn) == T.active)
			check("base active title", HuddlesLayout.cardTitle(baseOn) == T.activeTitle)
			check("no Put on base while active", not HuddlesLayout.showAction(baseOn))
			-- an unknown place reads as follow (rev 60's rule)
			local odd = { members = owned.members, place = "moon", active = false, placed = 0, canPlace = true }
			check("unknown place: follow", HuddlesLayout.actionRemote(odd) == "HuddleFollow")
			-- a forged member count never gives more than 4 tiles, a bad placed count is clamped
			local many = { members = { {}, {}, {}, {}, {} }, active = false, placed = 99, canPlace = false }
			check("at most 4 tiles", #HuddlesLayout.slots(many) == 4)
			check("placed clamped", HuddlesLayout.stateText(many) == "5/5 following")
		end
	)

	t.test("HDL-02-AC2 header: Pets | Synergies | Builds on every HUD frame and Items | Style", function()
		local check = checker(t, "tabs")
		local three = { UiText.panel.Collection, UiText.panel.Huddles, UiText.panel.Builds }
		local two = { UiText.panel.Items, UiText.panel.Style }
		for _, dev in DEVICES do
			local tag = dev.name
			local cardW = cardOf(dev)
			local close = {
				x = cardW - UiSizes.CLOSE_INSET - UiSizes.CLOSE,
				y = UiSizes.CLOSE_INSET,
				w = UiSizes.CLOSE,
				h = UiSizes.CLOSE,
			}
			-- two tabs: exactly TitlesLayout.tabs at its text size (no change before a huddle shows)
			local items = VouchersLayout.panelRect(layoutOf(dev), "inventory")
			local r2, s2 = HuddlesLayout.tabs(items.w, two)
			local e2 = TitlesLayout.tabs(items.w, 2)
			check(
				`{tag} Style clears Close`,
				r2[2].x + r2[2].w + G <= items.w - UiSizes.CLOSE_INSET - UiSizes.CLOSE + EPS
			)
			check(`{tag} two tabs unchanged`, s2 == TitlesLayout.TAB_TEXT and #r2 == 2)
			for i = 1, 2 do
				check(`{tag} two tabs {i} same rect`, near(r2[i].x, e2[i].x) and near(r2[i].w, e2[i].w))
			end
			local rects, size = HuddlesLayout.tabs(cardW, three)
			check(`{tag} three tabs`, #rects == 3)
			check(`{tag} tab text >= 18`, size >= TEXT_FLOOR)
			for i, r in rects do
				check(`{tag} tab {i} 48 tall`, near(r.h, B) and r.w >= B - EPS)
				check(`{tag} tab {i} inside the card`, r.x >= UiSizes.CLOSE_INSET - EPS and r.y >= 0)
				check(`{tag} tab {i} clear of Close`, gapAtLeast(r, close, G))
				check(`{tag} tab {i} above the body`, r.y + r.h <= UiSizes.HEADER + EPS)
				local tw = measure(three[i], math.huge, size, true)
				check(`{tag} tab "{three[i]}" fits`, tw + 2 * HuddlesLayout.TAB_PAD_MIN <= r.w + EPS)
				if i > 1 then
					check(`{tag} tabs {i - 1}/{i} one gap`, near(r.x - (rects[i - 1].x + rects[i - 1].w), G))
				end
			end
		end
	end)

	t.test("HDL-02-AC2 layout: Huddles plates on every HUD frame with 1 and all huddles", function()
		local check = checker(t, "rows")
		check("gap 12", HuddlesLayout.GAP == G)
		check("button 48", HuddlesLayout.BUTTON == B)
		check(
			"text floors",
			HuddlesLayout.TEXT >= 22
				and HuddlesLayout.NAME_TEXT >= TEXT_FLOOR
				and HuddlesLayout.BUTTON_TEXT >= TEXT_FLOOR
		)
		local ref = HuddlesLayout.reference()
		local list = catalogue()
		for _, dev in DEVICES do
			local tag = dev.name
			local w, h = bodyOf(dev)
			local g = HuddlesLayout.rows(w, h, measure)
			check(`{tag} plate within the body, scroll bar gap`, g.rowW <= w - G + EPS and g.rowW > 0)
			check(`{tag} tiles 48`, near(g.icon, HuddlesLayout.ICON))
			check(`{tag} a plate fits the body height`, g.rowHFollow <= h + EPS)
			check(`{tag} no introduction gap`, near(g.top, 0))
			-- inside a plate, with and without Follow them
			for _, withFollow in { true, false } do
				local ph = if withFollow then g.rowHFollow else g.rowH
				local name = if withFollow then g.name else g.nameFull
				local parts: { any } = { name, g.effect, g.kind, g.state }
				for _, r in g.icons do
					table.insert(parts, r)
				end
				if withFollow then
					table.insert(parts, g.follow)
				end
				for i, r in parts do
					check(`{tag} part {i} inside (follow {withFollow})`, inside(r, g.rowW, ph))
					check(
						`{tag} part {i} padded`,
						r.x >= HuddlesLayout.PAD - EPS and r.x + r.w <= g.rowW - HuddlesLayout.PAD + EPS
					)
					for j = i + 1, #parts do
						check(`{tag} parts {i}/{j} apart (follow {withFollow})`, apart(r, parts[j]))
					end
				end
				if withFollow then
					-- the only button: 48 px, one gap from every other part
					check(`{tag} Follow them 48`, near(g.follow.h, B) and g.follow.w >= B - EPS)
					for i = 1, #parts - 1 do
						check(`{tag} Follow them one gap from part {i}`, gapAtLeast(g.follow, parts[i], G))
					end
				end
			end
			-- the tiles: one size, one gap apart, in a row
			for k = 2, #g.icons do
				local a, b = g.icons[k - 1], g.icons[k]
				check(
					`{tag} tiles {k - 1}/{k} one gap`,
					near(b.x - (a.x + a.w), G) and near(a.y, b.y) and near(a.w, b.w)
				)
			end
			-- rev 129: the place icon, a square one line tall, KIND_GAP before the state on its row
			check(`{tag} place icon square`, near(g.kind.w, g.kind.h) and near(g.kind.h, g.state.h))
			check(`{tag} place icon on the state row`, near(g.kind.y, g.state.y))
			check(`{tag} place icon gap`, near(g.state.x - (g.kind.x + g.kind.w), HuddlesLayout.KIND_GAP))
			-- every text fits its block (both actions: the button is sized for the longer)
			for _, s in { T.followThem, T.putOnBase } do
				check(
					`{tag} "{s}" text`,
					oneLine(s, { w = g.follow.w - 2 * 8, h = B }, HuddlesLayout.BUTTON_TEXT, false)
				)
			end
			for _, reason in
				{
					T.missingOne,
					string.format(T.missingMany, 4),
					string.format(T.followSpace, 4),
					string.format(T.baseSpace, 4),
					T.followFull,
					T.baseFull,
					T.inTrade,
					T.wait,
				}
			do
				check(`{tag} refusal "{reason}"`, wraps(reason, { w = g.follow.w - 8, h = B }, TEXT_FLOOR, false))
			end
			check(`{tag} reference name one line`, oneLine(ref.name, g.name, HuddlesLayout.NAME_TEXT, true))
			for _, s in ref.states do
				check(`{tag} state "{s}" one line`, oneLine(s, g.state, HuddlesLayout.TEXT, false))
			end
			for _, s in ref.effects do
				check(`{tag} effect "{s}"`, wraps(s, g.effect, HuddlesLayout.TEXT, false))
			end
			for _, hd in list do
				check(`{tag} name "{hd.name}" one line`, oneLine(hd.name, g.name, HuddlesLayout.NAME_TEXT, true))
				check(`{tag} effect "{hd.effect}"`, wraps(hd.effect, g.effect, HuddlesLayout.TEXT, false))
			end
			-- 1 and 18 plates (18 alternating with and without Follow them): one gap apart, nothing overlaps
			for _, n in { 1, 18 } do
				local follows: { boolean } = {}
				for i = 1, n do
					follows[i] = i % 2 == 1
				end
				local rects, total = HuddlesLayout.stack(g, follows)
				check(`{tag} {n} plates`, #rects == n)
				check(`{tag} {n} first plate at the top`, near(rects[1].y, g.top))
				for i, r in rects do
					check(`{tag} {n} plate {i} height`, near(r.h, if follows[i] then g.rowHFollow else g.rowH))
					check(`{tag} {n} plate {i} inside the width`, r.x >= -EPS and r.x + r.w <= w - G + EPS)
					if i > 1 then
						local prev = rects[i - 1]
						check(
							`{tag} {n} plates {i - 1}/{i} one gap`,
							near(r.y - (prev.y + prev.h), G) and apart(prev, r)
						)
					end
				end
				check(`{tag} {n} content height`, near(total, rects[n].y + rects[n].h))
			end
		end
	end)

	t.test("HDL-02-AC1 layout: the Synergy unlocked! card on every HUD frame", function()
		local check = checker(t, "card")
		local list = catalogue()
		-- the worst cases: a NAME_MAX name, the longest reference effect, 4 members
		local ref = HuddlesLayout.reference()
		local longest = ref.effects[1]
		for _, s in ref.effects do
			if #s > #longest then
				longest = s
			end
		end
		-- rev 129: the worst case with each place's card line
		table.insert(list, { name = ref.name, effect = longest, members = 4, place = "follow" })
		table.insert(list, { name = ref.name, effect = longest, members = 4, place = "base" })
		for _, dev in DEVICES do
			local l = layoutOf(dev)
			local T2 = UiSizes.text(l.compact)
			check(
				`{dev.name} text floors`,
				T2.title >= TEXT_FLOOR and T2.body >= TEXT_FLOOR and T2.button >= TEXT_FLOOR
			)
			local coinsBottom = l.coinsTop + l.coinsHeight
			local boostBottom = l.chipsTop + l.chipHeight
			for _, band in { coinsBottom, boostBottom } do
				for _, hd in list do
					for _, follow in { true, false } do
						-- rev 115: the action shows on an unlocked card, the active one has none; rev 129:
						-- each huddle's own card line (the worst case runs with both)
						local titleText = if follow then T.unlocked else T.activeTitle
						local aboutText = if hd.place == "base" then T.cardAboutBase else T.cardAbout
						local tag = `{dev.name} band {band} "{hd.name}" follow {follow}`
						local c = HuddlesLayout.card(l, band, {
							name = hd.name,
							effect = hd.effect,
							members = hd.members,
							follow = follow,
							title = titleText,
							about = aboutText,
						}, measure)
						local r = c.rect
						check(`{tag} fits the frame`, c.fits and inside(r, l.w, l.h))
						check(
							`{tag} inside the margins`,
							r.y >= UiSizes.EDGE - EPS and r.y + r.h <= l.h - UiSizes.EDGE + EPS
						)
						-- one gap from the chat window, the player list (Roblox's own, never hidden) and the Coins pill
						for _, zone in { "chat", "playerList" } do
							local z = l.reserved[zone]
							if z then
								check(`{tag} one gap from {zone}`, gapAtLeast(r, z, G))
							end
						end
						check(
							`{tag} one gap from Coins`,
							gapAtLeast(r, HudLayout.topBand(l, nil), G) and not c.coversCoins
						)
						-- the rail, the touch keep boxes and the boost row: one gap away, or flagged (hidden)
						for name, b in l.rail do
							check(`{tag} rail {name} apart or hidden`, gapAtLeast(r, b, G) or c.coversRail)
						end
						for _, zone in { "thumbstick", "jump" } do
							local z = l.reserved[zone]
							if z then
								check(`{tag} {zone} apart or hidden`, gapAtLeast(r, z, G) or c.coversTouch)
							end
						end
						check(
							`{tag} boost row apart or hidden`,
							gapAtLeast(r, HudLayout.topBand(l, band), G) or c.coversBoost
						)
						check(
							`{tag} clear flag`,
							c.clear == not (c.coversRail or c.coversTouch or c.coversBoost or c.coversCoins)
						)
						-- inside the card: everything inside, nothing overlaps, 48 px buttons one gap apart
						local parts: { any } = { c.title, c.name, c.effect, c.kind, c.about, c.close }
						for _, ic in c.icons do
							table.insert(parts, ic)
						end
						if follow then
							check(`{tag} Follow them`, c.follow ~= nil)
							table.insert(parts, c.follow)
						else
							check(`{tag} no Follow them`, c.follow == nil)
						end
						for i, p in parts do
							check(`{tag} part {i} inside`, inside(p, r.w, r.h))
							for j = i + 1, #parts do
								check(`{tag} parts {i}/{j} apart`, apart(p, parts[j]))
							end
						end
						check(`{tag} members`, #c.icons == hd.members)
						for k, ic in c.icons do
							check(
								`{tag} tile {k} size`,
								ic.w >= HuddlesLayout.ICON - EPS and near(ic.w, c.icon) and near(ic.h, c.icon)
							)
							if k > 1 then
								local a = c.icons[k - 1]
								check(`{tag} tiles {k - 1}/{k} one gap`, near(ic.x - (a.x + a.w), G))
							end
						end
						check(`{tag} Close 48`, near(c.close.h, B) and c.close.w >= B - EPS)
						check(`{tag} Close text`, oneLine(T.close, c.close, c.buttonSize, false))
						local f = c.follow
						if f then
							check(`{tag} Follow them 48`, near(f.h, B) and f.w >= B - EPS)
							check(`{tag} buttons one gap`, near(HudLayout.distance(f, c.close), G))
							check(`{tag} Follow them text`, oneLine(T.followThem, f, c.buttonSize, false))
							check(`{tag} Put on base text`, oneLine(T.putOnBase, f, c.buttonSize, false))
						end
						-- rev 129: the place icon, a square KIND_GAP before the effect, beside it
						local k = c.kind
						check(`{tag} place icon square`, near(k.w, k.h) and k.w > 0)
						check(`{tag} place icon gap`, near(c.effect.x - (k.x + k.w), HuddlesLayout.KIND_GAP))
						check(
							`{tag} place icon beside the effect`,
							k.y < c.effect.y + c.effect.h and c.effect.y < k.y + k.h
						)
						-- texts fit their blocks
						check(`{tag} title`, wraps(titleText, c.title, c.titleSize, true))
						check(`{tag} about`, wraps(aboutText, c.about, c.aboutSize, false))
						check(`{tag} name`, wraps(hd.name, c.name, c.nameSize, true))
						check(`{tag} effect`, wraps(hd.effect, c.effect, c.effectSize, false))
						check(
							`{tag} sizes >= 18`,
							c.titleSize >= TEXT_FLOOR
								and c.nameSize >= TEXT_FLOOR
								and c.effectSize >= TEXT_FLOOR
								and c.aboutSize >= TEXT_FLOOR
								and c.buttonSize >= TEXT_FLOOR
						)
					end
				end
			end
		end
	end)

	t.test("rev 115: the card's members come from the completion, never a '?'; follow state from the sync", function()
		local check = checker(t, "cardView")
		-- owner 2026-12-05: "Pond Pals" complete card showed one pet and a "?": the synced view lagged
		-- the Notify (or was a Studio test's quiet view with a member still unknown)
		local payload = {
			id = "pondPals",
			name = "Pond Pals",
			kind = "catch",
			value = 0.15,
			members = { { id = "a", owned = true }, { id = "b", owned = true } },
			place = "follow",
			active = false,
			placed = 0,
			canPlace = true,
		}
		local stale = {
			id = "pondPals",
			name = "Pond Pals",
			kind = "catch",
			value = 0.15,
			members = { { id = "a", owned = true }, {} } :: { any },
			place = "follow",
			active = false,
			placed = 1,
			canPlace = false,
		}
		local v = HuddlesLayout.cardView(payload, stale)
		for k, slot in HuddlesLayout.slots(v) do
			check(`member {k} is a pet`, slot.kind == "pet" and slot.id ~= nil)
		end
		check("place state from the sync", v.placed == 1)
		check("payload untouched", payload.members[2].id == "b" and payload.placed == 0)
		-- the sync knows more (every member now follows): the card says active and offers no action
		local live = table.clone(payload)
		live.active, live.placed = true, 2
		local a = HuddlesLayout.cardView(payload, live)
		check("active from the sync", a.active and HuddlesLayout.cardTitle(a) == T.activeTitle)
		check("no action when active", not HuddlesLayout.showAction(a))
		-- no sync (or another huddle's): the completion as sent
		local alone = HuddlesLayout.cardView(payload, nil)
		check("alone: unlocked", HuddlesLayout.cardTitle(alone) == T.unlocked and HuddlesLayout.showAction(alone))
		local other = table.clone(stale)
		other.id = "tidePool"
		check("another huddle's view ignored", HuddlesLayout.cardView(payload, other).placed == 0)
		-- rev 129: a base synergy's card keeps its place from the completion
		local basePayload = table.clone(payload)
		basePayload.id, basePayload.place = "tidePool", "base"
		local bv = HuddlesLayout.cardView(basePayload, nil)
		check("base card: Put on base", HuddlesLayout.actionText(bv) == T.putOnBase)
		check("base card line", HuddlesLayout.cardAbout(bv) == T.cardAboutBase)
	end)

	-- G2 judge 2026-12-10 (image 26): the Tide Pool base card showed only Close and dark member icons. Its
	-- members were found but not all owned in the synced view, so `showAction` (the tab's rule) hid Put on
	-- base and `slots` dimmed the members.
	t.test("HDL-02-AC1 the card: the action and Close unless active, members at full colour", function()
		local check = checker(t, "card action")
		local base = {
			id = "tidePool",
			name = "Tide Pool",
			kind = "income",
			value = 0.1,
			members = { { id = "a", owned = true }, { id = "b", owned = false } },
			place = "base",
			active = false,
			placed = 0,
			canPlace = false,
		}
		local v = HuddlesLayout.cardView(base, base)
		check("tab rule hides it (a member not owned)", not HuddlesLayout.showAction(v))
		check("card offers Put on base", HuddlesLayout.cardAction(v))
		check("Put on base label", HuddlesLayout.actionText(v) == T.putOnBase)
		check("sends HuddleBase", HuddlesLayout.actionRemote(v) == "HuddleBase")
		local follow = table.clone(base)
		follow.id, follow.place = "pondPals", "follow"
		check("card offers Follow them", HuddlesLayout.cardAction(follow))
		check("sends HuddleFollow", HuddlesLayout.actionRemote(follow) == "HuddleFollow")
		local on = table.clone(base)
		on.active, on.placed, on.canPlace = true, 2, true
		check("no action while active", not HuddlesLayout.cardAction(on))
		for k, s in HuddlesLayout.cardSlots(v) do
			check(`card member {k} not dimmed`, s.kind == "pet" and s.dim == false)
		end
		check("the tab still dims a member none is owned of", HuddlesLayout.slots(v)[2].dim == true)
		-- the laid-out card has the action beside Close (48 px, one gap) on every frame
		for _, dev in DEVICES do
			local l = layoutOf(dev)
			local L = HuddlesLayout.card(l, nil, {
				name = base.name,
				effect = BonusText.effect(base.kind, base.value),
				members = 2,
				follow = HuddlesLayout.cardAction(v),
				title = HuddlesLayout.cardTitle(v),
				about = HuddlesLayout.cardAbout(v),
			}, HuddlesLayout.estimate)
			local fr = L.follow
			check(`{dev.name}: action drawn`, fr ~= nil)
			if fr then
				check(`{dev.name}: action 48 px`, fr.h >= B - EPS)
				check(`{dev.name}: action clear of Close`, HudLayout.distance(fr, L.close) >= G - EPS)
			end
		end
	end)

	t.test("HDL-02-AC1 queue: each huddle once, one at a time, after the reveal and never over others", function()
		local check = checker(t, "queue")
		local S = HuddlesLayout.SETTLE
		-- rev 115 (owner 2026-12-06: "why does it appear so late"): a beat after the reveal, not 0.6 s
		check("settle at most 0.3 s", S > 0 and S <= 0.3)
		local q = HuddlesLayout.newQueue()
		check("push A", HuddlesLayout.push(q, { id = "a" }))
		check("A again refused (once)", not HuddlesLayout.push(q, { id = "a" }))
		check("push B", HuddlesLayout.push(q, { id = "b" }))
		check("bad item refused", not HuddlesLayout.push(q, { id = 5 }) and not HuddlesLayout.push(q, nil))
		-- the reveal card (busy) opens right after the Notify: nothing shows while it is up
		check("busy: nothing", HuddlesLayout.step(q, 1, true) == nil)
		-- clear for less than SETTLE: still nothing; busy again resets the wait
		check("settling", HuddlesLayout.step(q, S / 2, false) == nil)
		check("busy resets", HuddlesLayout.step(q, 0.01, true) == nil)
		check("settling again", HuddlesLayout.step(q, S / 2, false) == nil)
		local what, item = HuddlesLayout.step(q, S / 2, false)
		check("A shows after SETTLE clear", what == "show" and item.id == "a")
		check("one at a time", HuddlesLayout.step(q, 10, false) == nil)
		-- Thaw focus or a chase comes up while A shows: A steps aside to the front
		what, item = HuddlesLayout.step(q, 0.01, true)
		check("A steps aside", what == "aside" and item.id == "a")
		check("busy: nothing", HuddlesLayout.step(q, 5, true) == nil)
		HuddlesLayout.step(q, S / 2, false)
		what, item = HuddlesLayout.step(q, S / 2, false)
		check("A shows again, before B", what == "show" and item.id == "a")
		HuddlesLayout.close(q)
		check("B waits SETTLE after A closes", HuddlesLayout.step(q, S / 2, false) == nil)
		what, item = HuddlesLayout.step(q, S / 2, false)
		check("then B", what == "show" and item.id == "b")
		HuddlesLayout.close(q)
		check("empty", HuddlesLayout.step(q, 10, false) == nil and #q.items == 0)
		check("B never again", not HuddlesLayout.push(q, { id = "b" }))
	end)

	t.test(
		"HDL-02-AC1 queue: the once-per-session check never holds back a different huddle (re-check 2026-12-05)",
		function()
			-- re-check 2026-12-05: an engine test's stray card spent Tide Pool's once-per-session slot. The
			-- check is per huddle id: every catalogue huddle, completed in any order and with repeats mixed
			-- in, shows exactly one card each, in completion order
			local check = checker(t, "once")
			local S = HuddlesLayout.SETTLE
			local q = HuddlesLayout.newQueue()
			local ids: { string } = {}
			for _, def in Huddles.list do
				table.insert(ids, def.id)
			end
			local accepted = 0
			for i, id in ids do
				check(`push {id}`, HuddlesLayout.push(q, { id = id }))
				accepted += 1
				-- a repeat of an earlier huddle (the same card sent twice) is dropped, the next one is not
				check(
					`repeat {ids[math.max(1, i - 1)]} dropped`,
					not HuddlesLayout.push(q, { id = ids[math.max(1, i - 1)] })
				)
			end
			t.expect(accepted).toBe(#ids)
			local shown: { string } = {}
			for _ = 1, 200 do
				local what, item = HuddlesLayout.step(q, S, false)
				if what == "show" then
					table.insert(shown, item.id)
					HuddlesLayout.close(q)
				end
			end
			check("each huddle once, in order", table.concat(shown, ",") == table.concat(ids, ","))
			-- a card that could not be drawn yet (no HUD layout) goes back to the front and still shows once
			local r = HuddlesLayout.newQueue()
			HuddlesLayout.push(r, { id = "tidePool" })
			HuddlesLayout.push(r, { id = "pondPals" })
			local what, item = HuddlesLayout.step(r, S, false)
			check("Tide Pool up", what == "show" and item.id == "tidePool")
			HuddlesLayout.back(r)
			check("back: nothing shown", r.shown == nil and r.items[1].id == "tidePool")
			check("back: waits SETTLE again", HuddlesLayout.step(r, S / 2, false) == nil)
			what, item = HuddlesLayout.step(r, S / 2, false)
			check("Tide Pool shows on a later step", what == "show" and item.id == "tidePool")
			HuddlesLayout.close(r)
			what, item = HuddlesLayout.step(r, S, false)
			check("then Pond Pals", what == "show" and item.id == "pondPals")
			HuddlesLayout.close(r)
			check("never a second Tide Pool card", not HuddlesLayout.push(r, { id = "tidePool" }))
			HuddlesLayout.back(r) -- nothing shown: no change
			check("back on an idle queue changes nothing", #r.items == 0 and r.shown == nil)
		end
	)

	t.test("HDL-02 member tiles: every member tile is the dark plate, never white (owner 2026-12-06)", function()
		-- owner 2026-12-06: "чому позначати петів білим - не треба" (the 2026-12-05 QA fix gave dark-bodied
		-- members the light frost plate)
		local PetsConfig = require(Shared.Config.Pets) :: any
		t.expect(HuddlesLayout.TILE_LIGHT).toBe(nil)
		for _, h in Huddles.list do
			for _, sp in h.members do
				t.expect(`{h.id}/{sp} {HuddlesLayout.tileColor(sp) == HuddlesLayout.TILE_DARK}`)
					.toBe(`{h.id}/{sp} true`)
			end
		end
		for _, sp in PetsConfig.list do
			t.expect(`{sp.id} {HuddlesLayout.tileColor(sp.id) == HuddlesLayout.TILE_DARK}`).toBe(`{sp.id} true`)
		end
		t.expect(HuddlesLayout.tileColor(nil)).toBe(HuddlesLayout.TILE_DARK) -- the "?" tile
	end)

	t.test("HDL-02 plate names scale with the panel like the other text (petmeta-final iPad, LOW)", function()
		-- the defect: a fixed 20 px UITextSizeConstraint cap (screen px, which UIScale does not touch)
		-- kept names at 20 px on an iPad while the 18 px lines grew to 30 px
		local ipad = HudLayout.scaleFor(1179, 761, true, false)
		t.expect(ipad > 1.6).toBe(true)
		t.expect(HuddlesLayout.NAME_TEXT < HuddlesLayout.TEXT * ipad).toBe(true)
		for _, dev in DEVICES do
			local check = checker(t, dev.name)
			local s = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
			local lo, hi = HuddlesLayout.nameTextRange(s)
			check("min <= max", lo <= hi)
			check("phone floor", lo >= TEXT_FLOOR) -- never under 18 px, phones included
			-- the cap grows with the scale: the name is never capped under the body text drawn at this scale
			check("cap follows the scale", math.abs(hi - HuddlesLayout.NAME_TEXT * s) <= 0.5 + EPS)
			check("name >= body text", hi >= HuddlesLayout.TEXT * s - 0.5 - EPS)
			-- a long name may still shrink, down to the body text's floor at this scale
			check("shrink floor", math.abs(lo - math.max(TEXT_FLOOR, HuddlesLayout.TEXT_MIN * s)) <= 0.5 + EPS)
			if s == 1 then
				check("phone sizes", lo == 18 and hi == HuddlesLayout.NAME_TEXT)
			end
		end
		local lo, hi = HuddlesLayout.nameTextRange(ipad)
		t.expect(`{lo},{hi}`).toBe("30,37")
		-- nonsense scales fall back to the phone's
		t.expect(`{HuddlesLayout.nameTextRange(0 / 0)}`).toBe("18")
		local a, b = HuddlesLayout.nameTextRange(-1)
		t.expect(`{a},{b}`).toBe("18,22")
	end)
end
