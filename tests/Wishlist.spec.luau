--!strict
-- Regression coverage for the removal of the trade wishlist and the trade picker on all HUD sizes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiText = require(Shared.Config.UiText) :: any
local AlbumLogic = require(Shared.Logic.AlbumLogic) :: any
local TradeLogic = require(Shared.Logic.TradeLogic) :: any
local TradeLayout = require(Shared.Logic.TradeLayout) :: any
local BestiaryLayout = require(Shared.Logic.BestiaryLayout) :: any
local HudLayout = require(Shared.Logic.HudLayout) :: any
local UiSizes = require(Shared.Logic.UiSizes) :: any

local EPS = 1e-6

local DEVICES: { any } = {
	{ name = "320 px portrait phone", w = 320, h = 548, touch = true },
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

local function hudOf(dev: any): any
	local scale = HudLayout.scaleFor(dev.w, dev.h, dev.touch, dev.large == true)
	return HudLayout.compute({ w = dev.w, h = dev.h, scale = scale, touch = dev.touch })
end

local function inside(r: any, x: number, y: number, w: number, h: number): boolean
	return r.x >= x - EPS and r.y >= y - EPS and r.x + r.w <= x + w + EPS and r.y + r.h <= y + h + EPS
end

local function apart(a: any, b: any): number
	local dx = math.max(0, math.max(a.x, b.x) - math.min(a.x + a.w, b.x + b.w))
	local dy = math.max(0, math.max(a.y, b.y) - math.min(a.y + a.h, b.y + b.h))
	return math.max(dx, dy)
end

return function(t: any)
	t.test("Bestiary and trade no longer expose wishes or a wishlist remote", function()
		local Net = require(Shared.Net) :: any
		t.expect(table.find(Net.EVENTS, "SetWishlist")).toBe(nil)
		t.expect(TradeLogic.parseWishlist).toBe(nil)
		t.expect(AlbumLogic.wishTiles).toBe(nil)
		t.expect(BestiaryLayout.star).toBe(nil)
		t.expect(UiText.trade.wanted).toBe(nil)
	end)

	t.test("trade picker on the 13 HUD frames: no header, 48 px tiles 12 px apart", function()
		for _, dev in DEVICES do
			local hud = hudOf(dev)
			local cw, ch = HudLayout.card(hud)
			local L = TradeLayout.compute(cw, ch, hud.compact)
			local area = L.sections
			for _, pets in { 0, 2, 40 } do
				local PK = TradeLayout.picker(area, pets)
				local where = `{dev.name} pets {pets}`
				local all = PK.pets
				t.expect(#all).toBe(pets)
				t.expect(PK.wishes).toBe(nil)
				t.expect(PK.label).toBe(nil)
				t.expect((PK.none or all[1]).y).toBe(0)
				for i, r in all do
					t.expect(`{where} {i} 48 {r.w >= 48 and r.h >= 48}`).toBe(`{where} {i} 48 true`)
					t.expect(`{where} {i} inside {inside(r, 0, 0, area.w, PK.h)}`).toBe(`{where} {i} inside true`)
					for j = i + 1, math.min(#all, i + 12) do
						local gap = apart(r, all[j])
						t.expect(`{where} {i}-{j} gap {gap >= UiSizes.GAP - EPS}`).toBe(`{where} {i}-{j} gap true`)
					end
				end
				if PK.none then
					t.expect(inside(PK.none, 0, 0, area.w, PK.h)).toBe(true)
				end
			end
		end
	end)
end
