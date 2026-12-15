--!strict
-- Spec rev 150 (GAME_SPEC R8, §8; owner 2026-12-08, design/owner-input/2026-12-08-afk-zone-unlock.md): active
-- play. Exhibit income x ActivityLogic.MULT for WINDOW seconds after the player's own catch, from FROM (Amber
-- Quarry) on, inside the x6 coin multiplier cap; AFK income unchanged; never sold, never saved.
-- AC1 (unit): EconomyData `activity` (x1.25, 180 s, from amber) and ActivityLogic's window, eligibility,
-- room under the coin cap and factor, with garbage refused.
-- AC2 (unit): the HUD chip ("Active bonus", no timer and no number) shows only while the end is ahead.
-- AC3 (unit): the steady income readers are untouched: no Modifiers flag, Daily's steady flags and
-- EconomyLogic.incomeMult ignore it; the Template has no field for it (session only).
-- AC4 (engine, Play with a player; t.skip otherwise): a catch note starts it, the exhibit accrues at the
-- factor (IncomeMult and IncomePerSec published with it), it ends after the window and a player before
-- Amber gets nothing.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyData = require(Shared.Config.EconomyData) :: any
local Economy = require(Shared.Config.Economy) :: any
local UiText = require(Shared.Config.UiText) :: any
local Modifiers = require(Shared.Config.Modifiers) :: any
local ActivityLogic = require(Shared.Logic.ActivityLogic) :: any
local ShopLogic = require(Shared.Logic.ShopLogic) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any

local NAN = 0 / 0

return function(t: any)
	t.test("RV150-AC1 activity data and the pure rule", function()
		t.expect(EconomyData.activity.mult).toBe(1.25)
		t.expect(EconomyData.activity.window).toBe(180)
		t.expect(EconomyData.activity.from).toBe("amber")
		t.expect(ActivityLogic.MULT).toBe(1.25)
		t.expect(ActivityLogic.WINDOW).toBe(180)
		t.expect(ActivityLogic.FROM).toBe("amber")
		-- the window: refreshed to now + WINDOW, never stacked
		t.expect(ActivityLogic.untilAfter(1000)).toBe(1180)
		t.expect(ActivityLogic.untilAfter(NAN)).toBe(0)
		t.expect(ActivityLogic.untilAfter(math.huge)).toBe(0)
		t.expect(ActivityLogic.running(1180, 1179)).toBe(true)
		t.expect(ActivityLogic.running(1180, 1180)).toBe(false)
		t.expect(ActivityLogic.running(0, 10)).toBe(false)
		t.expect(ActivityLogic.running(nil, 10)).toBe(false)
		t.expect(ActivityLogic.running(NAN, 10)).toBe(false)
		t.expect(ActivityLogic.running(math.huge, 10)).toBe(false)
		-- eligibility: Amber Quarry held (the guided Birch start keeps its pacing)
		t.expect(ActivityLogic.eligible({ birch = true })).toBe(false)
		t.expect(ActivityLogic.eligible({ birch = true, amber = true })).toBe(true)
		t.expect(ActivityLogic.eligible(nil)).toBe(false)
		t.expect(ActivityLogic.eligible({ amber = "yes" })).toBe(false)
		-- room under the x6 coin multiplier cap
		t.expect(Economy.COIN_MULT_CAP).toBe(6)
		t.expect(ActivityLogic.room(1)).toBe(1.25)
		t.expect(ActivityLogic.room(4)).toBe(1.25)
		t.expect(ActivityLogic.room(5)).toBe(1.2)
		t.expect(ActivityLogic.room(6)).toBe(1)
		t.expect(ActivityLogic.room(12)).toBe(1)
		t.expect(ActivityLogic.room(nil)).toBe(1.25)
		t.expect(ActivityLogic.room(NAN)).toBe(1.25)
		t.expect(ActivityLogic.room(-2)).toBe(1.25)
		-- the factor
		local zones = { birch = true, amber = true }
		t.expect(ActivityLogic.factor(1180, 1000, zones, 1)).toBe(1.25)
		t.expect(ActivityLogic.factor(1180, 1000, zones, 6)).toBe(1)
		t.expect(ActivityLogic.factor(1180, 1180, zones, 1)).toBe(1)
		t.expect(ActivityLogic.factor(1180, 1000, { birch = true }, 1)).toBe(1)
		t.expect(ActivityLogic.factor(NAN, 1000, zones, 1)).toBe(1)
		-- the ActivePlay tally: the previous window up to this catch, at most WINDOW
		t.expect(ActivityLogic.tail(nil, 100)).toBe(0)
		t.expect(ActivityLogic.tail(100, 160)).toBe(60)
		t.expect(ActivityLogic.tail(100, 1000)).toBe(180)
		t.expect(ActivityLogic.tail(100, 50)).toBe(0)
	end)

	t.test("G4 exhibit and activity share one ceiling with server Income and personal Rush", function()
		local LiveOpsLogic = require(Shared.Logic.LiveOpsLogic) :: any
		local BonusLogic = require(Shared.Logic.BonusLogic) :: any
		local bonus = BonusLogic.modifiers({ totals = { income = BonusLogic.cap("income") }, skills = {} })
		local flags = {
			doubleCoins = true,
			incomeRush = true,
			bonus = bonus,
			live = LiveOpsLogic.modifiers({ income = { mult = 2 } }),
		}
		local function check(album: number, expected: number, active: number)
			local coins = EconomyLogic.coinMult(flags, album)
			local income = EconomyLogic.incomeMult(flags, album)
			local factor = ActivityLogic.factor(1180, 1000, { amber = true }, coins, income)
			t.expect(income).toBe(expected)
			t.expect(math.abs(income * factor - active) < 1e-8).toBe(true)
			t.expect(ActivityLogic.factor(1180, 1180, { amber = true }, coins, income)).toBe(1)
		end
		check(0, 16, 20)
		check(0.25, 20, 24)
		check(0.5, 24, 24)
		flags.festival = true
		check(0, 24, 24)
		check(0.5, 24, 24)
		flags.live = {}
		check(0, 16, 20)
		check(0.5, 24, 24)
	end)

	t.test("RV150-AC2 the HUD chip: plain text, only while active play runs", function()
		local now = 5000
		local function chips(untilAt: any): { any }
			return ShopLogic.boostChips({ now = now, restricted = true, activeUntil = untilAt } :: any)
		end
		local on = chips(now + 30)
		t.expect(#on).toBe(1)
		t.expect(on[1].id).toBe("active")
		t.expect(on[1].text).toBe(UiText.activity.chip)
		t.expect(string.find(on[1].text, "%d") == nil).toBe(true) -- no number, no timer
		for i, v in { now, now - 1, 0, NAN, math.huge, "x" } :: { any } do
			t.expect(`{i}:{#chips(v)}`).toBe(`{i}:0`)
		end
	end)

	t.test("RV150-AC3 the steady income ignores active play; nothing is saved", function()
		t.expect(#Modifiers.list > 0).toBe(true)
		for _, m in Modifiers.list do
			t.expect(`{m.id}:{m.when == "active" or m.when == "activity"}`).toBe(`{m.id}:false`)
		end
		-- EconomyLogic.incomeMult reads the perks only (no session end): equal with or without one
		t.expect(EconomyLogic.incomeMult(nil, 0)).toBe(1)
		local Template =
			require(ServerScriptService:WaitForChild("Server"):WaitForChild("Data"):WaitForChild("Template")) :: any
		t.expect(Template.activeUntil).toBe(nil)
		t.expect(Template.activity).toBe(nil)
	end)

	t.test("RV150-AC4 engine: a catch starts active play; the exhibit accrues at the factor", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local player = p :: Player
		local Server = ServerScriptService:WaitForChild("Server")
		local Activity = require(Server.Systems.Activity) :: any
		local Exhibit = require(Server.Systems.Exhibit) :: any
		local Perks = require(Server.Systems.Perks) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local prof = PlayerData.get(player)
		t.expect(prof ~= nil).toBe(true)
		local saved = { zones = table.clone(prof.zones), stored = prof.collector.stored }
		PlayerData.markQA(player)
		local ok, err = pcall(function()
			-- before Amber: a catch sets the end, but the exhibit gets nothing and the chip stays off
			prof.zones = { birch = true }
			Activity.note(player)
			t.expect(Perks.activeUntil(player) > os.time()).toBe(true)
			t.expect(Exhibit.activeFactor(player)).toBe(1)
			t.expect(Activity.untilFor(player)).toBe(0)
			-- with Amber: the factor (inside the coin cap), the published rate and multiplier include it
			prof.zones = { birch = true, amber = true }
			Activity.note(player)
			local cm = EconomyLogic.coinMult(Perks.get(player), 0)
			local f = Exhibit.activeFactor(player)
			t.expect(f >= 1 and f <= ActivityLogic.MULT).toBe(true)
			t.expect(Activity.untilFor(player) > 0).toBe(f > 1)
			local ips = Exhibit.incomePerSecond(player)
			t.expect(math.abs(Exhibit.earnPerSecond(player) - ips * f) < 1e-6).toBe(true)
			prof.collector.stored = 0
			Exhibit.accrue(player, 1)
			t.expect(math.abs(prof.collector.stored - ips * f) < 1e-6).toBe(true)
			t.expect(player:GetAttribute("IncomePerSec")).toBe(math.floor(ips * f * 1000 + 0.5) / 1000)
			t.expect(cm > 0).toBe(true)
			-- ended (the QA off command): steady again, chip off
			Perks.setActiveUntil(player, 0)
			t.expect(Exhibit.activeFactor(player)).toBe(1)
			t.expect(Activity.untilFor(player)).toBe(0)
			-- a forged end is refused (non-finite)
			Perks.setActiveUntil(player, math.huge)
			t.expect(Perks.activeUntil(player)).toBe(0)
		end)
		prof.zones = saved.zones
		prof.collector.stored = saved.stored
		Perks.setActiveUntil(player, 0)
		if not ok then
			error(err, 0)
		end
	end)
end
