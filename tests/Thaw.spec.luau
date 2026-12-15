--!strict
-- R14 thaw (spec rev 69, docs/notes/TRACE-REWORK.md). Unit: the client's thaw from a block's attributes
-- (IceLogic.thawFromAttributes, used by BeamController) equals the server's (IceLogic.thaw over the
-- block record, as Ice.thawFor builds it) for every zone, class, heater tier, speed, width, face and
-- re-freeze factor; R14 melt ratios per heater tier and R18 (no melt below the needed heat); a
-- narrower line (Beam Width, Wide Beam, pets) needs less time per spot, paid speed only melts faster;
-- a Birch Small Common block at the Pocket Heater traces in 2-4 s through the real melt and the
-- server's replay (ICE-03-AC1 budget). Engine (Play with a player, t.skip otherwise): the state
-- snapshot's speed, width and assistance equal Ice.speedFor / widthFor / assistFor, the client thaw from
-- a live block's attributes equals Ice.thawFor, honest samples melt and samples beside the line do not.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyData = require(Shared.Config.EconomyData) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local Trace = require(Shared.Config.Trace) :: any
local EconomyLogic = require(Shared.Logic.EconomyLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local HeatLogic = require(Shared.Logic.HeatLogic) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local ThawAssist = require(Shared.Logic.ThawAssist) :: any
local TraceHand = require(script.Parent.TraceHand) :: any

local function close(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-9)
end

-- The attributes Systems/Ice.spawnBlock sets that the client reads for the thaw.
local function attrsOf(roll: any, seed: number, biomeId: string, factor: number): { [string]: any }
	local cls = roll.cls or "small"
	return {
		Rarity = roll.rarity,
		Seed = seed,
		Class = cls,
		Heat = IceLogic.requiredHeat(biomeId, cls),
		ThawFactor = factor,
		Biome = biomeId,
	}
end

-- The server's thaw for the same block, exactly as Ice.thawFor builds it from its record.
local function serverThaw(
	attrs: { [string]: any },
	tier: number,
	speed: number,
	width: number,
	assist: any,
	size: Vector3,
	face: number
): any
	return IceLogic.thaw({
		rarity = attrs.Rarity,
		seed = attrs.Seed,
		cls = attrs.Class,
		biome = attrs.Biome,
		need = attrs.Heat,
		heat = IceLogic.heaterHeat(tier),
		speed = speed,
		width = width,
		factor = attrs.ThawFactor,
		assist = assist,
		face = IceLogic.faceSize(size, face),
		layout = IceLogic.layout(attrs.Rarity, attrs.Seed, attrs.Class, attrs.Biome),
	})
end

local function sameThaw(a: any, b: any): boolean
	if a.need ~= b.need or a.width ~= b.width or a.thick ~= b.thick or a.melt ~= b.melt then
		return false
	end
	if a.initial ~= b.initial or a.complexity ~= b.complexity or a.zone ~= b.zone or a.scale ~= b.scale then
		return false
	end
	local ca, cb = ThawAssist.counts(a.layers), ThawAssist.counts(b.layers)
	return table.concat(ca, ",") == table.concat(cb, ",")
end

return function(t: any)
	t.test("R14 thaw: the client thaw from attributes equals the server thaw for every block", function()
		local rng = Random.new(1401)
		local speeds = { 1, EconomyLogic.speedFactor({ doubleHeat = true }), 40 }
		local widths = { 1, EconomyLogic.lineWidth(20, nil), Trace.WIDTH_FLOOR }
		local assists =
			{ ThawAssist.player({}), ThawAssist.fromSnapshot({ paths = 1, complexity = 0.6, initial = 0.2 }) }
		local checked, mismatches = 0, 0
		for _, b in Biomes.list do
			for _, cls in IceClasses.list do
				local roll = IceLogic.rollClass(b.id, cls.id, rng, 0)
				local seed = rng:NextInteger(1, 2 ^ 30)
				local size = IceLogic.blockFor(b.id, roll)
				for _, factor in { 1, 2 } do
					local attrs = attrsOf(roll, seed, b.id, factor)
					for tier = 1, EconomyLogic.HEATER_MAX, 3 do
						for si, speed in speeds do
							local width = widths[si]
							local assist = assists[(tier + si) % 2 + 1]
							local face = (tier + si + factor) % 4 + 1
							checked += 1
							local server = serverThaw(attrs, tier, speed, width, assist, size, face)
							local client = IceLogic.thawFromAttributes(
								attrs,
								IceLogic.heaterHeat(tier),
								speed,
								width,
								assist,
								size,
								face
							)
							if not client or not sameThaw(client, server) then
								mismatches += 1
							end
							-- R18: no melt below the needed heat
							if IceLogic.heaterHeat(tier) < attrs.Heat then
								t.expect(server.melt).toBe(0)
								t.expect(server.need).toBe(math.huge)
							else
								t.expect(server.melt > 0 and server.need < math.huge).toBe(true)
							end
						end
					end
				end
			end
		end
		t.expect(mismatches).toBe(0)
		t.expect(checked > 500).toBe(true)
		-- a missing or unknown attribute gives no thaw (no client prediction the server would refuse)
		local any = ThawAssist.player({})
		local size = Vector3.new(4, 4, 4)
		t.expect(IceLogic.thawFromAttributes({ Rarity = "common", Seed = 1 }, 1, 1, 1, any, size, 1)).toBe(nil)
		t.expect(
			IceLogic.thawFromAttributes({ Rarity = "nope", Seed = 1, Class = "small", Heat = 1 }, 1, 1, 1, any, size, 1)
		)
			.toBe(nil)
	end)

	t.test(
		"R14 melt per heater tier (rev 124: no faster above the full-speed heat); width narrows, speed only melts faster",
		function()
			local starter = Biomes.starter.id
			local roll = IceLogic.fixed("moss_bun", 0)
			local attrs = attrsOf(roll, 77, starter, 1)
			local size = IceLogic.blockFor(starter, roll)
			local base = ThawAssist.player({})
			local function at(tier: number, speed: number, width: number, a: any?): any
				return IceLogic.thawFromAttributes(a or attrs, IceLogic.heaterHeat(tier), speed, width, base, size, 1)
			end
			local pocket = at(1, 1, 1)
			local prev = 0
			for tier, h in EconomyData.heaters do
				local th = at(tier, 1, 1)
				-- melt = min(1, heat / full-speed heat)^0.6 on a zone 1 Small (needed and full-speed heat 10): rev 124
				-- (Heat is access only) every heater at or above it melts at 1 (was (heat / 10)^0.6, Heat Gun ~1.93x)
				t.expect(close(th.melt, math.min(1, h.heat / attrs.Heat) ^ EconomyData.thaw.exponent, 1e-9)).toBe(true)
				t.expect(th.melt >= prev).toBe(true) -- a stronger heater is never slower
				prev = th.melt
			end
			local gun = at(2, 1, 1).melt / pocket.melt
			t.expect(close(gun, 1, 1e-9)).toBe(true)
			-- at exactly the full-speed heat every class melts at speed 1, in every zone (UPG-01-AC1); at the
			-- needed heat (rev 90: a class a Heat bonus opened early) at (need / full)^0.6
			local exact = 0
			for tier, h in EconomyData.heaters do
				for _, b in Biomes.list do
					for _, cls in IceClasses.list do
						local need = IceLogic.requiredHeat(b.id, cls.id)
						if IceLogic.fullHeat(cls.id, need) == h.heat then
							exact += 1
							local r = IceLogic.rollClass(b.id, cls.id, Random.new(tier * 31 + cls.order), 0)
							local a = attrsOf(r, 1000 + tier, b.id, 1)
							local blockSize = IceLogic.blockFor(b.id, r)
							local th = IceLogic.thawFromAttributes(a, h.heat, 1, 1, base, blockSize, 1)
							t.expect(close(th.melt, 1, 1e-9)).toBe(true)
							local early = IceLogic.thawFromAttributes(a, need, 1, 1, base, blockSize, 1)
							t.expect(close(early.melt, (need / h.heat) ^ EconomyData.thaw.exponent, 1e-9)).toBe(true)
							t.expect(early.melt <= 1 + 1e-12).toBe(true)
							t.expect(close(th.base, EconomyLogic.baseSeconds(cls.id, r.rarity), 1e-9)).toBe(true)
						end
					end
				end
			end
			t.expect(exact >= 12).toBe(true)
			-- the width: a narrower line needs proportionally less time per spot and is drawn thinner
			local narrow = at(1, 1, 0.5)
			t.expect(close(narrow.width, pocket.width * 0.5, 1e-12)).toBe(true)
			t.expect(close(narrow.need, pocket.need * 0.5, 1e-12) or narrow.need > pocket.need * 0.5).toBe(true)
			t.expect(narrow.thick <= pocket.thick).toBe(true)
			-- paid speed: melts faster, the line (its width and thickness, the contact) stays the same
			local fast = at(1, 4, 1)
			t.expect(fast.width).toBe(pocket.width)
			t.expect(fast.thick).toBe(pocket.thick)
			t.expect(fast.need < pocket.need).toBe(true)
			-- a re-frozen block (x2, R19) melts twice as fast
			local frozen = at(1, 1, 1, attrsOf(roll, 77, starter, 2))
			t.expect(close(frozen.melt, 2 * pocket.melt, 1e-12)).toBe(true)
			-- the rarity factor (rev 69): rarer ice of the same class has a longer base time
			local prevBase = 0
			for tier = 1, #EconomyData.thaw.rarity do
				local f = EconomyData.thaw.rarity[tier]
				t.expect(f >= prevBase).toBe(true)
				prevBase = f
			end
			t.expect(EconomyData.thaw.rarity[1]).toBe(1)
		end
	)

	t.test("ICE-03-AC1 budget: a Birch Small Common block at the Pocket Heater traces in 4-8 s (rev 136)", function()
		local starter = Biomes.starter.id
		local roll = IceLogic.fixed("moss_bun", 0)
		t.expect(roll.rarity).toBe("common")
		local size = IceLogic.blockFor(starter, roll)
		local base = ThawAssist.player({})
		local slowest, fastest = 0, math.huge
		for seed = 1, 40 do
			local attrs = attrsOf(roll, seed, starter, 1)
			local th = IceLogic.thawFromAttributes(attrs, IceLogic.heaterHeat(1), 1, 1, base, size, 1)
			local contact = TraceLogic.contact(th.thick, 80, th.zone) -- a desktop focus view
			local client = TraceLogic.state(th.layers, th.scale, th.need, contact, false, th.initial)
			local used, flat = TraceHand.trace(client, { seconds = 20 })
			t.expect(TraceLogic.complete(client)).toBe(true)
			-- the server replays the same samples in reports, 10 a second (the bank refills by real time)
			-- the server replays with the contact the report carries, clamped to its bound (Systems/Ice)
			local server = TraceLogic.state(
				th.layers,
				th.scale,
				th.need,
				math.min(contact, TraceLogic.serverContact(th.thick, th.zone)),
				false,
				th.initial
			)
			local bank = 0
			for _, report in TraceHand.reports(flat) do
				local d = 0
				for k = 3, #report, 3 do
					if report[k] > 0 then
						d += report[k]
					end
				end
				bank = math.min(Trace.BANK_MAX, bank + d)
				local spent = TraceLogic.replay(server, report, bank)
				bank -= spent
			end
			t.expect(TraceLogic.complete(server)).toBe(true)
			slowest = math.max(slowest, used)
			fastest = math.min(fastest, used)
		end
		-- spec rev 136 (owner: every segment thaws twice as long): the class time (6 s) +- a third, 4-8 s
		-- (rev 69: 2-4 s around 3 s)
		local class = EconomyLogic.baseSeconds("small", "common")
		local lo, hi = class * 2 / 3, class * 4 / 3
		if fastest < lo or slowest > hi then
			error(
				string.format(
					"Birch Small Common at the Pocket Heater: %.2f-%.2f s (want %.0f-%.0f s)",
					fastest,
					slowest,
					lo,
					hi
				)
			)
		end
	end)

	t.test("R14 thaw engine: snapshot and server agree; honest samples melt, samples beside do not", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService:WaitForChild("Server")
		local Ice = require(Server.Systems.Ice) :: any
		local Sync = require(Server.Systems.Sync) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local FocusFrame = require(Shared.Logic.FocusFrame) :: any
		local profile = PlayerData.get(p)
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		t.expect(profile ~= nil and root ~= nil).toBe(true)
		local hrp = root :: BasePart
		local heater0 = profile.heater
		PlayerData.markQA(p)
		local made = {}
		local ok, err = pcall(function()
			local starter = Biomes.starter.id
			local block = Ice.spawnBlock(
				starter,
				"qa",
				IceLogic.fixed("moss_bun", 0),
				hrp.CFrame * CFrame.new(0, -3, -7), -- within thaw reach (IceLogic.REACH from the surface)
				`qa{p.UserId}#thaw`,
				p
			)
			table.insert(made, block)
			local face = FocusFrame.pickFace(block.part.CFrame, block.part.Size, hrp.Position)
			for _, tier in { 1, 2, 7 } do
				profile.heater = tier
				local snap = Sync.snapshot(p)
				t.expect(snap ~= nil).toBe(true)
				-- rev 90: the snapshot carries the server's Heat (heater x (1 + bonus)); the client uses it
				t.expect(snap.heat).toBe(require(ServerScriptService.Server.Systems.Heat).of(p))
				t.expect(snap.heat).toBe(HeatLogic.effective(tier, snap.heatBonus))
				t.expect(snap.speed).toBe(Ice.speedFor(p))
				t.expect(snap.width).toBe(Ice.widthFor(p))
				local assist = ThawAssist.fromSnapshot(snap.trace)
				for _, factor in { 1, 2 } do
					block.thawFactor = factor
					block.part:SetAttribute("ThawFactor", factor)
					local client = IceLogic.thawFromAttributes(
						block.part:GetAttributes(),
						HeatLogic.fromState(snap),
						snap.speed,
						snap.width,
						assist,
						block.part.Size,
						face
					)
					t.expect(client ~= nil and sameThaw(client, Ice.thawFor(p, block, face))).toBe(true)
				end
			end
			block.thawFactor = 1
			block.part:SetAttribute("ThawFactor", 1)
			profile.heater = 1
			t.expect((Ice.handlers.begin(p, block.id, face))).toBe(true)
			local m = block.melt
			t.expect(m ~= nil).toBe(true)
			task.wait(0.6) -- the bank fills with real time
			-- beside a line by twice the contact, clear of every line (TraceHand.beside; Studio QA
			-- 2026-12-04: beside the middle of line 1 was sometimes on a bend or another line, a flake
			-- in about 6 of 16 runs): refused nothing, melted nothing
			local beside = {}
			local bu, bv = TraceHand.beside(m, 1, 2 * m.contact)
			t.expect(bu ~= nil).toBe(true)
			local u0, v0 = bu :: number, bv :: number
			table.insert(beside, u0)
			table.insert(beside, v0)
			table.insert(beside, Trace.START)
			for _ = 1, 20 do
				table.insert(beside, u0)
				table.insert(beside, v0)
				table.insert(beside, 0.025)
			end
			local okB = Ice.handlers.update(p, block.id, 1, 1, m.contact, beside, 0)
			t.expect(okB).toBe(true)
			t.expect(TraceLogic.progress(m)).toBe(0)
			task.wait(0.6)
			-- on the line: it melts
			local on = {}
			local u1, v1 = TraceHand.at(m, 1, 1, m.layers[1][1].length / 2)
			table.insert(on, u1)
			table.insert(on, v1)
			table.insert(on, Trace.START)
			for _ = 1, 20 do
				table.insert(on, u1)
				table.insert(on, v1)
				table.insert(on, 0.025)
			end
			local okO = Ice.handlers.update(p, block.id, 2, 1, m.contact, on, nil)
			t.expect(okO).toBe(true)
			t.expect(TraceLogic.progress(m) > 0).toBe(true)
		end)
		profile.heater = heater0
		for _, b in made do
			Ice.releaseFor(p)
			Ice.remove(b)
		end
		if not ok then
			error(err, 0)
		end
	end)
end
