--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Crack width probe (owner 2026-12-05: "it's hard to hit the cracks; make every crack wider"; spec rev
-- 105, docs/notes/CRACKS-WIDE.md). Measures, offline and with the game's own modules, what the player
-- sees and what counts as a hit in Thaw focus:
--   - px per screen-consistent unit at the focus camera (FocusFrame.camera, as BeamController frames
--     the face; the thinnest drawn line's px per unit, FocusFrame.thinPx, as `updateContact` uses);
--   - the drawn line's width on screen (FocusFrame.lineUnits, as BeamController `drawnThick`);
--   - the accepted contact corridor on screen (2 x the contact half-width, TraceLogic.contact clamped to
--     TraceLogic.serverContact, as `updateContact`), and how far it reaches past the drawn edge;
-- on a 1920 x 1080 desktop (FocusFrame.MARGIN) and a 667 x 375 phone (touch margins, HUD band 0.61),
-- for every zone's ice shape at each class's smallest and largest size, faces 1 and 2, both sides,
-- every rarity the class holds, at a fair fight (P = 1, no boosts: the line widths the class times use).
-- And `--needs`: seconds of contact one spot needs (IceLogic.thaw `need`) by zone, class, rarity and
-- power ratio P, with the share of instant layers (Config/Trace INSTANT_SECONDS, TraceLogic.layerDwell).
--
--   lune run tools/sim/crack_probe.luau            px tables
--   lune run tools/sim/crack_probe.luau --needs    seconds per spot tables
--   lune run tools/sim/crack_probe.luau --brittle  one sweep per seam at 30/60 Hz, client and replay

local process = require("@lune/process")
local roblox = require("@lune/roblox")
local env = require("./lune_env")

local CFrame = roblox.CFrame
local Shared = env.game:GetService("ReplicatedStorage").Shared
local IceLogic = env.require(Shared.Logic.IceLogic)
local TraceLogic = env.require(Shared.Logic.TraceLogic)
local OverheatLogic = env.require(Shared.Logic.OverheatLogic)
local ThawAssist = env.require(Shared.Logic.ThawAssist)
local FocusFrame = env.require(Shared.Logic.FocusFrame)
local IceClasses = env.require(Shared.Config.IceClasses)
local Rarities = env.require(Shared.Config.Rarities)
local Biomes = env.require(Shared.Config.Biomes)
local Trace = env.require(Shared.Config.Trace)

local FOV = 70

local function flag(name: string): boolean
	return table.find(process.args, "--" .. name) ~= nil
end

local function thawOf(biome, cls, rarity, seed, size, k, p)
	local need = IceLogic.requiredHeat(biome, cls)
	local full = IceLogic.fullHeat(cls, need)
	return IceLogic.thaw({
		rarity = rarity,
		seed = seed,
		cls = cls,
		biome = biome,
		need = need,
		heat = full * p,
		speed = 1,
		width = 1,
		factor = 1,
		assist = ThawAssist.player(nil),
		face = IceLogic.faceSize(size, k),
	})
end

local function pct(list, q)
	table.sort(list)
	if #list == 0 then
		return 0
	end
	return list[math.clamp(math.ceil(q * #list), 1, #list)]
end

if flag("brittle") then
	local hand = env.require(env.game:GetService("ServerStorage").Tests.TraceHand)
	for _, fps in { 30, 60 } do
		local blocks, finished, seams, closed = 0, 0, 0, 0
		for _, zone in { "birch", "amber" } do
			for _, cls in IceClasses.list do
				if cls.id ~= "small" and cls.id ~= "medium" and cls.id ~= "large" then
					continue
				end
				for seed = 1, 16 do
					local size = IceLogic.blockSize(zone, cls.size[seed % 2 + 1])
					local t = thawOf(zone, cls.id, "common", seed * 7717, size, 1, 100)
					local ppu = if fps == 30 then 45 else 105
					local c = math.min(TraceLogic.contact(t.thick, ppu, t.zone), TraceLogic.serverContact(t.thick, t.zone))
					local function state()
						local s = TraceLogic.state(t.layers, t.scale, t.need, c, false, t.initial)
						TraceLogic.setTool(s, OverheatLogic.tool({ zone = zone, ratio = t.ratio }), 1)
						TraceLogic.setMode(s, "low")
						s.contact = math.min(
							TraceLogic.corridor(c, t.thick, ppu, s.cmult),
							TraceLogic.serverCorridor(t.thick, t.zone, s.cmult)
						)
						assert(TraceLogic.band(s) == "brittle")
						return s
					end
					local client, server = state(), state()
					for li, layer in client.layers do
						if li ~= client.layer then
							break
						end
						for k, line in layer do
							if line.open == 0 then
								continue
							end
							-- Cap the speed on tiny decorations to allow the contact warm-up.
							local speed = math.min(5, line.length / 0.16)
							local points = hand.pass(client, k, {
								fps = fps,
								ppu = ppu,
								pace = speed * client.need / (2 * Trace.SPOT),
								reverse = seed % 2 == 0,
							})
							local stride = 3 * Trace.MAX_REPORT
							for start = 1, #points, stride do
								local packet = table.move(points, start, math.min(#points, start + stride - 1), 1, {})
								assert(TraceLogic.samplesOk(packet), "invalid report")
								local _, scaled = TraceLogic.replay(server, packet, #packet / (3 * fps))
								assert(not scaled, "report ran over its budget")
							end
							assert(TraceLogic.progress(client) == TraceLogic.progress(server), "prediction diverged")
							seams += 1
							if line.open == 0 then
								closed += 1
							end
						end
					end
					blocks += 1
					if TraceLogic.complete(server) then
						finished += 1
					end
				end
			end
		end
		print(`{fps} Hz | one pass per seam | {closed}/{seams} seams | {finished}/{blocks} blocks`)
		assert(blocks == 96 and finished == blocks and seams > 0 and closed == seams, "incomplete brittle sweep")
	end
	process.exit(0)
end

if flag("needs") then
	-- Count only instant spot tracing. Shatter skips the trace entirely.
	local ps = { 1, 4, 30, 300, 1000 }
	print("need (s per spot) / share of instant layers, 8 seeds per cell. Press = Shatter.")
	for _, zi in { 1, 2, #Biomes.list } do
		local biome = Biomes.list[zi]
		print(string.format("== zone %d %s", zi, biome.id))
		local head = {}
		for _, p in ps do
			table.insert(head, string.format("P=%-10s", tostring(p)))
		end
		print("  class   rarity        " .. table.concat(head, " "))
		for _, cls in IceClasses.list do
			for ri, r in Rarities.list do
				if (cls.weights[ri] or 0) > 0 then
					local size = IceLogic.blockSize(biome.id, cls.size[1])
					local cells = {}
					for _, p in ps do
						local needs, inst, n = {}, 0, 0
						for seed = 1, 8 do
							local t = thawOf(biome.id, cls.id, r.id, seed * 7717 + ri * 31 + cls.order, size, 1, p)
							table.insert(needs, t.need)
							local state = TraceLogic.state(t.layers, t.scale, t.need, 0.1, false, t.initial)
							TraceLogic.setTool(state, OverheatLogic.tool({ zone = biome.id, ratio = t.ratio }), 1)
							for li in t.layers do
								n += 1
								if TraceLogic.instant(state, li) then
									inst += 1
								end
							end
						end
						if OverheatLogic.band(p) == "shatter" then
							table.insert(cells, "     Press")
						else
							table.insert(
								cells,
								string.format("%5.3f/%3.0f%%", pct(needs, 0.5), 100 * inst / math.max(n, 1))
							)
						end
					end
					print(string.format("  %-7s %-12s  %s", cls.id, r.id, table.concat(cells, "  ")))
				end
			end
		end
	end
	process.exit(0)
end

local VIEWS = {
	{ name = "desktop 1920x1080", w = 1920, h = 1080, margin = FocusFrame.MARGIN },
	{ name = "phone 667x375", w = 667, h = 375, margin = FocusFrame.margin(0.61, true) },
}

for _, view in VIEWS do
	local aspect = view.w / view.h
	local tv = math.tan(math.rad(FOV) / 2)
	print(string.format("== %s", view.name))
	print("  class   ppu(thin) p10/med/max   drawn px min/med/max   corridor px min/p10/med/max   past edge px min/med/max")
	local all = { ppu = {}, drawn = {}, corridor = {}, past = {} }
	for _, cls in IceClasses.list do
		local acc = { ppu = {}, drawn = {}, corridor = {}, past = {} }
		for _, biome in Biomes.list do
			for _, sz in cls.size do
				local size = IceLogic.blockSize(biome.id, sz)
				local cf = CFrame.new(20, size.Y / 2, -30)
				for _, k in { 1, 2 } do
					local face = FocusFrame.face(cf, size, k)
					local spu = math.max(face.hw, face.hh) / 2
					for _, side in { -1, 1 } do
						local root = FocusFrame.spot(face, side, 3)
						local cam = FocusFrame.camera(face, side, root, FOV, aspect, nil, nil, view.margin)
						local nominal = view.h / (2 * tv * (cam.Position - face.centre).Magnitude) * spu
						for ri, r in Rarities.list do
							if (cls.weights[ri] or 0) > 0 then
								local seed = ri * 7919 + cls.order * 31 + sz * 100
								local t = thawOf(biome.id, cls.id, r.id, math.floor(seed), size, k, 1)
								for _, layer in t.layers do
									local lines = {}
									for _, seam in layer do
										table.insert(lines, seam.points)
									end
									local thin = FocusFrame.thinPx(cam, FOV, view.h, face, lines) * spu
									local ppu = math.min(nominal, thin)
									local contact = math.min(
										TraceLogic.contact(t.thick, ppu, t.zone),
										TraceLogic.serverContact(t.thick, t.zone)
									)
									table.insert(acc.ppu, ppu)
									-- each segment's middle: the drawn width and the corridor there
									for _, pts in lines do
										for i = 2, #pts do
											local dir = pts[i] - pts[i - 1]
											local here = FocusFrame.acrossPx(cam, FOV, view.h, face, pts[i - 1]:Lerp(pts[i], 0.5), dir)
												* spu
											-- as BeamController drawnThick draws it (rev 105: FocusFrame.lineUnits; before,
											-- FocusFrame.drawUnits(thick, here, nominal, MIN_PX, contact) per sample)
											local drawn = if FocusFrame.lineUnits
												then FocusFrame.lineUnits(t.thick, ppu, Trace.MIN_PX, contact) * here
												else FocusFrame.drawUnits(t.thick, here, nominal, Trace.MIN_PX, contact) * here
											local corridor = 2 * contact * here
											table.insert(acc.drawn, drawn)
											table.insert(acc.corridor, corridor)
											table.insert(acc.past, (corridor - drawn) / 2)
										end
									end
								end
							end
						end
					end
				end
			end
		end
		print(
			string.format(
				"  %-7s %5.1f/%5.1f/%5.1f         %5.1f/%5.1f/%5.1f      %5.1f/%5.1f/%5.1f/%5.1f          %4.1f/%4.1f/%4.1f",
				cls.id,
				pct(acc.ppu, 0.1),
				pct(acc.ppu, 0.5),
				pct(acc.ppu, 1),
				pct(acc.drawn, 0),
				pct(acc.drawn, 0.5),
				pct(acc.drawn, 1),
				pct(acc.corridor, 0),
				pct(acc.corridor, 0.1),
				pct(acc.corridor, 0.5),
				pct(acc.corridor, 1),
				pct(acc.past, 0),
				pct(acc.past, 0.5),
				pct(acc.past, 1)
			)
		)
		for key, list in acc do
			table.move(list, 1, #list, #all[key] + 1, all[key])
		end
	end
	print(
		string.format(
			"  all     ppu med %.1f; drawn px min %.1f med %.1f; corridor px min %.1f p10 %.1f med %.1f max %.1f",
			pct(all.ppu, 0.5),
			pct(all.drawn, 0),
			pct(all.drawn, 0.5),
			pct(all.corridor, 0),
			pct(all.corridor, 0.1),
			pct(all.corridor, 0.5),
			pct(all.corridor, 1)
		)
	)
end
local s = TraceLogic.serverContact(0.07, 1.15)
print(string.format("server contact bound (half-width, screen-consistent units): %.3f at thick 0.07, zone 1.15", s))
