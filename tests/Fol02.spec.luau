--!strict
-- FOL-02 (GAME_SPEC §3 Follow slots, §4 Upgrades, §8 Upgrades screen, §10; spec rev 60): follow slots
-- 2-5 bought for Coins in the seventh Upgrades row, each opened by a zone unlock.
-- AC1 (unit): prices and gates come only from EconomyData.follow (a changed entry changes the price).
-- AC2 (unit + engine): refusals zone, not enough coins, stale, max level and args change nothing; the
--   purchase spends exactly the price through Wallet (sink Slot, sku follow<n>), raises followSlots by
--   one, saves, and the state the row and the Pets count line read shows it. The engine part sends
--   through the remote's own pipeline (Guard.dispatch: specs, rate, handler) on the live QA profile.
-- AC3 (unit): the row's texts in every state, and every Upgrades row laid out on the 13 HUD device
--   frames (UpgradesLayout with UiSizes.estimate): inside the card, 48 px targets, 12 px gaps, no
--   overlap, text at least 18 px, the follow row no taller than the tallest other row.
-- AC4 (unit part of the review): no offer, grant kind or modifier adds a follow slot.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyData = require(Shared.Config.EconomyData) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local Modifiers = require(Shared.Config.Modifiers) :: any
local Products = require(Shared.Products) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local UpgradeLogic = require(Shared.Logic.UpgradeLogic) :: any
local UpgradesLayout = require(Shared.Logic.UpgradesLayout) :: any
local PlaceLogic = require(Shared.Logic.PlaceLogic) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local UiSizes = require(Shared.Logic.UiSizes) :: any

local EPS = 1e-6
local NAN = 0 / 0

-- HUD device frames (safe frames in Play, as tests/UiSizes.spec and tests/PetsPanel.spec).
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

local function profile(fields: { [string]: any }): { [string]: any }
	local p: { [string]: any } = {
		coins = 0,
		heater = 1,
		beam = 0,
		boots = 0,
		net = 0,
		slotsBought = 0,
		bestiaryLevel = 0,
		followSlots = 1,
		followers = {},
		zones = { [Biomes.starter.id] = true },
	}
	for k, v in fields do
		p[k] = v
	end
	return p
end

local function zonesUpTo(id: string): { [string]: boolean }
	local out = {}
	for _, b in Biomes.list do
		out[b.id] = true
		if b.id == id then
			break
		end
	end
	return out
end

local function snapshot(p: { [string]: any }): string
	local zones = {}
	for id in p.zones do
		table.insert(zones, id)
	end
	table.sort(zones)
	return `{p.coins}|{p.followSlots}|{table.concat(p.followers, ",")}|{table.concat(zones, ",")}`
end

local function checker(t: any, tag: string): (string, boolean) -> ()
	return function(what: string, ok: boolean)
		t.expect(`{tag} {what}:{ok}`).toBe(`{tag} {what}:true`)
	end
end

local function overlaps(a: any, b: any): boolean
	return a.x < b.x + b.w - EPS and b.x < a.x + a.w - EPS and a.y < b.y + b.h - EPS and b.y < a.y + a.h - EPS
end

-- The longest word of `text` fits `width` at `size` (UiSizes.estimate's em widths).
local function wordsFit(text: string, size: number, width: number, display: boolean): boolean
	local cw = (if display then 0.6 else 0.55) * size
	for _, word in string.split(text, " ") do
		if (utf8.len(word) or #word) * cw > width + EPS then
			return false
		end
	end
	return true
end

return function(t: any)
	-- AC1 ---------------------------------------------------------------------------------------
	t.test("FOL-02-AC1 prices and gates of follow slots come only from EconomyData.follow", function()
		local f = EconomyData.follow
		-- the rev 60 draft
		t.expect(`{f.free}|{f.max}`).toBe("1|5")
		t.expect(table.concat(f.prices, ",")).toBe("3000,75000,50000000,50000000000")
		t.expect(table.concat(f.zones, ",")).toBe("amber,coral,forge,polar")
		t.expect(EconomyLogic.followSlotCost(1)).toBe(0)
		t.expect(EconomyLogic.followSlotZone(1)).toBe(nil)
		local want: { [number]: { any } } =
			{ [2] = { 3000, "amber" }, [3] = { 75000, "coral" }, [4] = { 5e7, "forge" }, [5] = { 5e10, "polar" } }
		for n = 2, 5 do
			t.expect(`{n}:{EconomyLogic.followSlotCost(n)}:{EconomyLogic.followSlotZone(n)}`)
				.toBe(`{n}:{want[n][1]}:{want[n][2]}`)
			t.expect(Biomes.get(EconomyLogic.followSlotZone(n)) ~= nil).toBe(true)
			-- the Upgrades track: going from n - 1 slots to n
			t.expect(UpgradeLogic.price("follow", n - 1)).toBe(want[n][1])
			t.expect(UpgradeLogic.gate("follow", n - 1)).toBe(want[n][2])
		end
		for _, n in { 6, 0, -1, 2.5, NAN } do
			t.expect(`{n}:{EconomyLogic.followSlotCost(n)}:{EconomyLogic.followSlotZone(n)}`).toBe(`{n}:nil:nil`)
		end
		t.expect(UpgradeLogic.price("follow", 5)).toBe(nil)
		local track = UpgradeLogic.TRACKS.follow
		t.expect(`{track.field}|{track.min}|{track.max}|{track.sink}`).toBe("followSlots|1|5|Slot")
		t.expect(PlaceLogic.MAX_SLOTS).toBe(f.max)
		t.expect(UpgradeLogic.sku("follow", 2)).toBe("follow2")
		t.expect(UpgradeLogic.sku("follow", 5)).toBe("follow5")
		-- the numbers live only in the data: a changed entry changes the price, the gate and the card
		local oldPrice, oldZone = f.prices[1], f.zones[1]
		local ok, err = pcall(function()
			f.prices[1] = 1234
			f.zones[1] = "coral"
			t.expect(EconomyLogic.followSlotCost(2)).toBe(1234)
			t.expect(UpgradeLogic.price("follow", 1)).toBe(1234)
			local card = UpgradeLogic.card(profile({ coins = 1e6, zones = zonesUpTo("coral") }), "follow", nil)
			t.expect(`{card.price}|{card.line}`).toBe("1234|Follow slots 1 -> 2")
			local locked = UpgradeLogic.card(profile({ coins = 1e6, zones = zonesUpTo("amber") }), "follow", nil)
			t.expect(locked.line).toBe("Opens in Coral Tide")
		end)
		f.prices[1], f.zones[1] = oldPrice, oldZone
		if not ok then
			error(err, 0)
		end
		t.expect(UpgradeLogic.price("follow", 1)).toBe(3000)
	end)

	-- AC2 (unit) --------------------------------------------------------------------------------
	t.test("FOL-02-AC2 unit: zone, coins, stale and max refusals change nothing; 2..5 in order", function()
		local cases: { { p: { [string]: any }, expected: any, want: string } } = {
			-- Amber locked, Coins plenty
			{ p = profile({ coins = 1e18 }), expected = 2, want = "zone" },
			-- Amber open, one Coin short
			{ p = profile({ coins = 2999, zones = zonesUpTo("amber") }), expected = 2, want = "not enough coins" },
			{ p = profile({ coins = NAN, zones = zonesUpTo("amber") }), expected = 2, want = "not enough coins" },
			-- not followSlots + 1: skipping a slot, a double tap, NaN, a negative, a fraction, a string
			{ p = profile({ coins = 1e18, zones = zonesUpTo("sanctum") }), expected = 3, want = "stale" },
			{
				p = profile({ coins = 1e18, zones = zonesUpTo("sanctum"), followSlots = 2 }),
				expected = 2,
				want = "stale",
			},
			{ p = profile({ coins = 1e18, zones = zonesUpTo("sanctum") }), expected = NAN, want = "stale" },
			{ p = profile({ coins = 1e18, zones = zonesUpTo("sanctum") }), expected = -2, want = "stale" },
			{ p = profile({ coins = 1e18, zones = zonesUpTo("sanctum") }), expected = 2.5, want = "stale" },
			{ p = profile({ coins = 1e18, zones = zonesUpTo("sanctum") }), expected = "2", want = "stale" },
			-- the max: n = 6, or followSlots already 5
			{
				p = profile({ coins = 1e18, zones = zonesUpTo("sanctum"), followSlots = 5 }),
				expected = 6,
				want = "max level",
			},
			{
				p = profile({ coins = 1e18, zones = zonesUpTo("sanctum"), followSlots = 5 }),
				expected = nil,
				want = "max level",
			},
			-- Coral locked with 2 slots: slot 3 waits for Coral even with the Coins
			{ p = profile({ coins = 1e18, zones = zonesUpTo("amber"), followSlots = 2 }), expected = 3, want = "zone" },
		}
		for i, c in cases do
			local before = snapshot(c.p)
			local ok, reason = UpgradeLogic.check(c.p, "follow", c.expected)
			t.expect(`{i}:{tostring(ok)}:{tostring(reason)}`).toBe(`{i}:false:{c.want}`)
			t.expect(snapshot(c.p)).toBe(before)
		end
		-- slots 2..5 in order, each after its zone: the price of each step and the level after it
		local p = profile({ coins = 0, zones = { [Biomes.starter.id] = true } })
		local total = 0
		for n = 2, 5 do
			p.zones = zonesUpTo(EconomyLogic.followSlotZone(n))
			local price = EconomyLogic.followSlotCost(n) :: number
			p.coins = price
			local ok, reason, charged, nextLevel = UpgradeLogic.check(p, "follow", n)
			t.expect(`{n}:{ok}:{reason}:{charged}:{nextLevel}`).toBe(`{n}:true:nil:{price}:{n}`)
			t.expect(UpgradeLogic.apply(p, "follow")).toBe(n)
			t.expect(p.followSlots).toBe(n)
			total += price
		end
		t.expect(total).toBe(3000 + 75000 + 5e7 + 5e10)
		-- followers are never touched by a purchase
		t.expect(#p.followers).toBe(0)
	end)

	-- AC3 (unit) --------------------------------------------------------------------------------
	t.test("FOL-02-AC3 row texts: locked, 1 -> 2, 3 -> 4 or its zone, 5 (max)", function()
		local locked = UpgradeLogic.card(profile({ coins = 1e18 }), "follow", nil)
		t.expect(locked.title).toBe("Follow Slots")
		t.expect(`{locked.line}|{locked.price}|{locked.locked}|{locked.affordable}|{locked.need}`)
			.toBe("Opens in Amber Quarry|nil|true|false|nil")
		t.expect(locked.note).toBe("One more pet follows you")
		local open = UpgradeLogic.card(profile({ coins = 100, zones = zonesUpTo("amber") }), "follow", nil)
		t.expect(`{open.line}|{open.price}|{open.locked}|{open.affordable}|{open.need}`)
			.toBe("Follow slots 1 -> 2|3000|false|false|Need 2,900 more")
		local rich = UpgradeLogic.card(profile({ coins = 3000, zones = zonesUpTo("amber") }), "follow", nil)
		t.expect(`{rich.affordable}|{rich.level}/{rich.max}`).toBe("true|1/5")
		local three =
			UpgradeLogic.card(profile({ coins = 0, followSlots = 3, zones = zonesUpTo("pine") }), "follow", nil)
		t.expect(`{three.line}|{three.price}`).toBe("Opens in Obsidian Forge|nil")
		local threeOpen =
			UpgradeLogic.card(profile({ coins = 0, followSlots = 3, zones = zonesUpTo("forge") }), "follow", nil)
		t.expect(`{threeOpen.line}|{threeOpen.price}`).toBe("Follow slots 3 -> 4|50000000")
		local five =
			UpgradeLogic.card(profile({ coins = 1e18, followSlots = 5, zones = zonesUpTo("sanctum") }), "follow", nil)
		t.expect(`{five.line}|{five.price}|{five.maxed}|{five.locked}|{five.note}`)
			.toBe("Follow slots 5 (max)|nil|true|false|Maximum level reached")
		-- the other rows never lock (rev 106: the tool rows lock per level too, tests/Ovh03.spec)
		for _, kind in UpgradeLogic.KINDS do
			if kind ~= "follow" and not UpgradeLogic.isToolRow(kind) then
				t.expect(`{kind}:{UpgradeLogic.card(profile({}), kind, nil).locked}`).toBe(`{kind}:false`)
			end
		end
	end)

	t.test("FOL-02-AC3 layout: every Upgrades row on the 13 HUD frames, the follow row as the others", function()
		local L = UpgradesLayout
		local S = L.TEXT
		-- every text size on the phone floor (18 px), every button at least 48 px
		for role, size in S do
			t.expect(`{role}:{size >= 18}`).toBe(`{role}:true`)
		end
		t.expect(L.BUTTON_H >= UiSizes.BUTTON and L.BUTTON_W >= UiSizes.BUTTON).toBe(true)
		t.expect(L.GAP).toBe(UiSizes.GAP)
		-- the cards to lay out: every track at a fresh profile and short of Coins (the shortfall line),
		-- the follow row in its four states, the longest heater card
		local states: { { kind: string, p: { [string]: any } } } = {}
		for _, kind in UpgradeLogic.KINDS do
			table.insert(states, { kind = kind, p = profile({ coins = 0, zones = zonesUpTo("amber") }) })
		end
		table.insert(states, { kind = "follow", p = profile({ coins = 0 }) })
		table.insert(
			states,
			{ kind = "follow", p = profile({ coins = 0, followSlots = 3, zones = zonesUpTo("pine") }) }
		)
		table.insert(
			states,
			{ kind = "follow", p = profile({ coins = 0, followSlots = 3, zones = zonesUpTo("forge") }) }
		)
		table.insert(states, { kind = "follow", p = profile({ followSlots = 5, zones = zonesUpTo("sanctum") }) })
		table.insert(states, { kind = "heater", p = profile({ coins = 0, heater = 2, zones = zonesUpTo("coral") }) })
		for _, dev in DEVICES do
			local check = checker(t, dev.name)
			local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
			local l = HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
			local cardW = HudLayout.card(l)
			local width = L.cardWidth(cardW - 2 * UiSizes.PAD)
			local inner = width - 2 * L.PAD
			local followH, otherH = 0, 0
			for _, st in states do
				local card = UpgradeLogic.card(st.p, st.kind, nil)
				local need = if card.locked then nil else card.need
				local row = L.row(
					width,
					{ title = card.title, line = card.line, note = card.note, need = need },
					UiSizes.estimate
				)
				local tag = `{st.kind} "{card.line}"`
				local rects: { [string]: any } = {
					badge = row.badge,
					title = row.title,
					line = row.line,
					note = row.note,
				}
				if not card.locked then
					rects.button = row.button
					rects.need = row.need
				end
				for name, r in rects do
					check(
						`{tag} {name} inside`,
						r.x >= -EPS and r.y >= -EPS and r.x + r.w <= inner + EPS and r.w > 0 and r.h > 0
					)
					for other, o in rects do
						if other > name then
							check(`{tag} {name} / {other} apart`, not overlaps(r, o))
						end
					end
				end
				-- 12 px from the badge to the text; from the text to a button beside it or above one under it
				check(`{tag} badge gap`, row.title.x - (row.badge.x + row.badge.w) >= L.GAP - EPS)
				if not card.locked then
					if row.stacked then
						check(`{tag} button under text`, row.button.y - (row.note.y + row.note.h) >= L.GAP - EPS)
					else
						check(`{tag} button gap`, row.button.x - (row.title.x + row.title.w) >= L.GAP - EPS)
					end
				end
				-- readable: every word fits its line; the follow row's one-line title fits whole (the
				-- conservative 0.6 em estimate; the other titles were laid out by UPG-01 and truncate
				-- at the end if they must)
				check(`{tag} text column >= {L.MIN_TEXT} or stacked`, row.stacked or row.title.w >= L.MIN_TEXT)
				check(`{tag} line words fit`, wordsFit(card.line, S.line, row.line.w, false))
				check(`{tag} note words fit`, wordsFit(card.note, S.note, row.note.w, false))
				check(`{tag} title words fit`, wordsFit(card.title, S.title, row.title.w, true))
				if not row.stacked and st.kind == "follow" then
					check(`{tag} title one line`, UiSizes.estimate(card.title, S.title, row.title.w, true) <= S.title)
				end
				if st.kind == "follow" then
					followH = math.max(followH, row.height)
				else
					otherH = math.max(otherH, row.height)
				end
			end
			-- the seventh row fits as the other rows do (the panel body scrolls when they do not fit)
			check(`follow row {followH} <= tallest other row {otherH}`, followH <= otherH + EPS)
			-- landscape phones and desktops keep the button beside the text
			if not (dev.w < dev.h) then
				check("side by side", not L.stacked(width))
			end
		end
	end)

	-- AC4 (unit part of the review) -------------------------------------------------------------
	t.test("FOL-02-AC4 no pass, product, grant or modifier adds or discounts a follow slot", function()
		for _, offer in Products.list do
			local text = string.lower(`{offer.key} {offer.name} {offer.effect} {tostring(offer.grant)}`)
			t.expect(`{offer.key}:{string.find(text, "follow") == nil}`).toBe(`{offer.key}:true`)
		end
		for _, m in Modifiers.list do
			local text = string.lower(`{m.id} {m.stat}`)
			t.expect(`{m.id}:{string.find(text, "follow") == nil}`).toBe(`{m.id}:true`)
		end
		for stat in Modifiers.caps do
			t.expect(`{stat}:{string.find(string.lower(stat), "follow") == nil}`).toBe(`{stat}:true`)
		end
		-- the purchase path reads only the profile's slots, zones and Coins: no policy or perk input
		local p = profile({ coins = 3000, zones = zonesUpTo("amber"), restricted = true, perks = { vip = true } })
		t.expect((UpgradeLogic.check(p, "follow", 2))).toBe(true)
		t.expect(UpgradeLogic.card(p, "follow", { vip = true, exhibitPlus = true }).line).toBe("Follow slots 1 -> 2")
	end)

	-- AC2 (engine) ------------------------------------------------------------------------------
	t.test("FOL-02-AC2 engine: BuyUpgrade('follow', n) through its pipeline on the QA profile", function()
		-- engine services only here: the tests above also run offline (tools/sim/run_specs)
		local ok0, env = pcall(function()
			return {
				p = QaTarget.player(),
				running = game:GetService("RunService"):IsRunning(),
			}
		end)
		if not ok0 or not env.running or not env.p then
			t.skip("needs Play with a player")
		end
		local p = env.p :: Player
		local Server = game:GetService("ServerScriptService").Server
		local Upgrades = require(Server.Systems.Upgrades) :: any
		local Wallet = require(Server.Systems.Wallet) :: any
		local Sync = require(Server.Systems.Sync) :: any
		local Exhibit = require(Server.Systems.Exhibit) :: any
		local Analytics = require(Server.Analytics) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Guard = require(Server.Net.Guard) :: any
		local RateLimit = require(Server.Net.RateLimit) :: any
		local prof = PlayerData.get(p)
		t.expect(prof ~= nil).toBe(true)
		PlayerData.markQA(p)
		RateLimit.clear(p)
		local saved = {
			coins = prof.coins,
			followSlots = prof.followSlots,
			followers = table.clone(prof.followers),
			zones = table.clone(prof.zones),
			ftue = prof.ftue.step,
		}
		local sinks = {}
		Analytics.setBackend({
			onboarding = function() end,
			economy = function(_player, flow, _currency, amount, _balance, transactionType, sku)
				if flow == "sink" then
					table.insert(sinks, `{transactionType}/{sku}/{amount}`)
				end
			end,
			custom = function() end,
		})
		local function send(...: any)
			Guard.dispatch(Upgrades.REMOTE, p, ...)
		end
		-- Upgrades keeps the last LOG (20) refusals per player: a full log drops one old reason per new
		-- one at the same length, so counting from `base` would read nothing on a second run in the
		-- same Play session (the PetFollow FOL-01-AC2 defect, e5e8483). Uncapped while this test runs.
		local logCap = Upgrades.LOG
		Upgrades.LOG = math.huge
		local function newRejects(from: number): string
			local all = Upgrades.rejections(p)
			local out = {}
			for i = from + 1, #all do
				table.insert(out, all[i])
			end
			return table.concat(out, ",")
		end
		local ok, err = pcall(function()
			table.clear(prof.followers)
			prof.followSlots = 1
			prof.zones = { [Biomes.starter.id] = true }
			Wallet.setForQA(p, 1e12)
			local base = #Upgrades.rejections(p)
			-- the zone is locked: refused with the Coins there
			send("follow", 2)
			t.expect(newRejects(base)).toBe("zone")
			t.expect(`{prof.coins}|{prof.followSlots}`).toBe("1000000000000|1")
			-- Amber open, one Coin short
			prof.zones.amber = true
			Wallet.setForQA(p, 2999)
			base = #Upgrades.rejections(p)
			send("follow", 2)
			t.expect(newRejects(base)).toBe("not enough coins")
			-- malformed and skipping requests: args (Guard specs) and stale
			Wallet.setForQA(p, 3000 + 75000)
			RateLimit.clear(p)
			base = #Upgrades.rejections(p)
			send("follow", 3)
			send("follow", NAN)
			send("follow", -2)
			send("follow", 2.5)
			send("follow", "2")
			send(5, 2)
			-- seven requests in one moment: the burst is 6 and Guard's rate check runs before the specs,
			-- so the seventh needs a fresh bucket (Studio 2026-12-04: it came back "rate")
			RateLimit.clear(p)
			send("follow", 2, "extra")
			t.expect(newRejects(base)).toBe("stale,args,args,args,args,args,args")
			t.expect(`{prof.coins}|{prof.followSlots}`).toBe("78000|1")
			-- the purchase: exactly the price, one slot more, a save, the state the panels read
			local saves = PlayerData.saveRequests(p)
			RateLimit.clear(p)
			send("follow", 2)
			t.expect(`{prof.coins}|{prof.followSlots}`).toBe("75000|2")
			t.expect(PlayerData.saveRequests(p)).toBe(saves + 1)
			local state = Sync.snapshot(p) :: any
			t.expect(state.followSlots).toBe(2)
			t.expect(UpgradeLogic.card(state, "follow", nil).line).toBe("Opens in Coral Tide")
			-- a double tap is stale and spends nothing
			base = #Upgrades.rejections(p)
			send("follow", 2)
			t.expect(newRejects(base)).toBe("stale")
			t.expect(prof.coins).toBe(75000)
			-- slots 3..5 after their zones
			for _, id in { "coral", "pine", "forge", "grotto", "polar" } do
				prof.zones[id] = true
			end
			RateLimit.clear(p)
			send("follow", 3)
			Wallet.setForQA(p, 5e7 + 5e10)
			send("follow", 4)
			send("follow", 5)
			t.expect(`{prof.coins}|{prof.followSlots}`).toBe("0|5")
			t.expect(table.concat(sinks, ","))
				.toBe("Slot/follow2/3000,Slot/follow3/75000,Slot/follow4/50000000,Slot/follow5/50000000000")
			-- the max, then 10 requests in one held second: 6 reach the handler (burst 6), 4 are "rate"
			-- (the wallet clamps at 2^53 - 1: 5e12 Coins, the "max level" check runs before Coins anyway)
			Wallet.setForQA(p, 5e12)
			RateLimit.clear(p)
			base = #Upgrades.rejections(p)
			local now = os.clock()
			RateLimit.setClock(function()
				return now
			end)
			for _ = 1, 10 do
				send("follow", 6)
			end
			RateLimit.setClock(os.clock)
			Guard.flushDrops(p) -- the 3 drops after the first are aggregated (audit A9): report them now
			t.expect(newRejects(base))
				.toBe("max level,max level,max level,max level,max level,max level,rate,rate,rate,rate")
			t.expect(`{prof.coins}|{prof.followSlots}`).toBe("5000000000000|5")
		end)
		RateLimit.setClock(os.clock)
		RateLimit.clear(p)
		Analytics.setBackend(nil)
		Upgrades.LOG = logCap
		prof.followSlots = saved.followSlots
		prof.followers = saved.followers
		prof.zones = saved.zones
		prof.ftue.step = saved.ftue
		Wallet.setForQA(p, saved.coins)
		Exhibit.refresh(p)
		Sync.markDirty(p)
		if not ok then
			error(err, 0)
		end
	end)
end
