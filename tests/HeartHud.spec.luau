--!strict
-- HP-01 uses the same HudLayout.stats output as the live controller. Exercise the
-- client module from its StarterPlayer copy without starting any client services.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HudLayout = require(ReplicatedStorage.Shared.Logic.HudLayout)

return function(t: any)
	t.test("HP-01 hearts clear counters, boost row and reserved zones", function()
		if not pcall(function()
			game:GetService("StarterPlayer")
		end) then
			t.skip("needs the StarterPlayer copy of HeartHud")
			return
		end
		local HeartHud = require(game:GetService("StarterPlayer").StarterPlayerScripts.Client.UI.HeartHud)
		t.expect(HeartHud.visible(nil)).toBe(false)
		t.expect(HeartHud.visible(3)).toBe(false)
		t.expect(HeartHud.visible(2)).toBe(true)
		t.expect(HeartHud.visible(1)).toBe(true)
		t.expect(HeartHud.visible(0)).toBe(true)
		for _, device in
			{
				{ w = 320, h = 548, touch = true },
				{ w = 390, h = 750, touch = true },
				{ w = 705, h = 280, touch = true },
				{ w = 959, h = 541, touch = true },
				{ w = 1179, h = 761, touch = true },
				{ w = 560, h = 800, touch = false },
				{ w = 1365, h = 710, touch = false },
				{ w = 1919, h = 1021, touch = false },
			}
		do
			local w, h, touch = device.w, device.h, device.touch
			local l = HudLayout.compute({
				w = w,
				h = h,
				touch = touch,
				scale = HudLayout.scaleFor(w, h, touch, false),
				chatWidthScale = HudLayout.chatWidthScaleFor(w, h, touch),
			})
			for _, fraction in { 0.6, 1 } do
				local stats = HudLayout.stats(
					l,
					HudLayout.statWidest("coins", l) * fraction,
					HudLayout.statWidest("heat", l) * fraction,
					true
				)
				local r = HeartHud.place(l, stats)
				local gap = HudLayout.STAT_GAP - 1e-6
				assert(r.h >= 28 and r.w == 3 * r.h, `{w}x{h} heart size`)
				assert(r.x >= l.centreMinLeft and r.x + r.w <= l.centreMaxRight + 1e-6, `{w}x{h} column width`)
				assert(r.y >= 0 and r.y + r.h + gap <= stats.boostTop, `{w}x{h} boost row`)
				assert(HudLayout.distance(r, stats.coins) >= gap, `{w}x{h} coins gap`)
				if stats.heat then
					assert(HudLayout.distance(r, stats.heat) >= gap, `{w}x{h} heat gap`)
				end
				for name, zone in l.reserved do
					assert(HudLayout.distance(r, zone) >= gap, `{w}x{h} near {name}`)
				end
			end
		end
	end)
end
