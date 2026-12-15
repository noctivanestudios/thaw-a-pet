--!strict
-- OVH-01 / OVH-04 / OVH-05 engine tests (GAME_SPEC R42, R43, R45; spec rev 106, rev 114). They need
-- Play (QA `runTests`): the solo ones skip offline, the co-thaw ones also in a solo Play (Studio's
-- multi-client test: Server + 2 or 3 clients). They act through the remote handlers (Ice.handlers)
-- exactly as the clients' TraceBegin / TraceUpdate arrive; the off-line sweeps are scripted on the face.
--
-- OVH-01-AC3 (server part): at 95 % on an Amber Medium block, a 1 s sweep off the lines overheats A:
--   attempt ended, block whole and free, Overheated / Restored set, cooldown on that block only
--   (TraceBegin refused "cooldown", another block accepted), prize unchanged; B (with
--   2 players) begins it at once. Birch and brittle Coral keep no meter. Amber keeps its Low tutorial meter.
-- OVH-01-AC5: malformed heat or power refused "args"; heat 0 never lowers the server's meter.
-- OVH-01-AC6: ThawOverheat once (progress %, zone, class, mode); ThawHeat on a zone 4 crack only.
-- OVH-04-AC2 (part): the band follows the server's Heat (a weak heater is fair).
-- OVH-05-AC1: a helper's overheat ends only its part; the reserver's resets the block for everyone.
-- OVH-05-AC2 (part): a Core Ice tracer has no meter and is never brittle.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Trace = require(Shared.Config.Trace) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local OverheatLogic = require(Shared.Logic.OverheatLogic) :: any
local FocusFrame = require(Shared.Logic.FocusFrame) :: any

local FRAME = 1 / 60

local function testers(): { Player }
	local participants = QaTarget.participants()
	for _, p in participants do
		if not p.Character then
			return {}
		end
	end
	return participants
end

type Ctx = { Ice: any, PlayerData: any, Movement: any, Overheat: any, saved: { [Player]: any } }

local function setup(list: { Player }): Ctx
	local Server = ServerScriptService.Server
	local ctx: Ctx = {
		Ice = require(Server.Systems.Ice) :: any,
		PlayerData = require(Server.Data.PlayerData) :: any,
		Movement = require(Server.Systems.Movement) :: any,
		Overheat = require(Server.Systems.Overheat) :: any,
		saved = {},
	}
	for _, p in list do
		ctx.PlayerData.markQA(p)
		local profile = ctx.PlayerData.get(p)
		ctx.saved[p] = {
			heater = profile.heater,
			zones = table.clone(profile.zones),
			helpers = profile.settings.helpers,
			cframe = (p.Character :: Model):GetPivot(),
		}
		for _, z in { "amber", "coral", "pine", "forge", "grotto", "polar", "sanctum" } do
			profile.zones[z] = true
		end
		profile.settings.helpers = true
		-- The fixed capacities and miss costs below assume no Tool rows,
		-- talents or auras. restore clears this per-player QA override.
		ctx.Overheat.setQaStats(p, OverheatLogic.none())
	end
	return ctx
end

local function restore(ctx: Ctx)
	for p, s in ctx.saved do
		local profile = ctx.PlayerData.get(p)
		if profile then
			profile.heater = s.heater
			profile.zones = s.zones
			profile.settings.helpers = s.helpers
		end
		ctx.Overheat.setQaStats(p, nil)
		ctx.Ice.releaseFor(p)
		if p.Character then
			(p.Character :: Model):PivotTo(s.cframe)
			ctx.Movement.reset(p)
		end
	end
end

local function lineUp(ctx: Ctx, list: { Player })
	local a = (list[1].Character :: Model):GetPivot()
	for i = 2, #list do
		local side = if i % 2 == 0 then 1 else -1
		local p = list[i];
		(p.Character :: Model):PivotTo(a * CFrame.new(side * 3 * (i // 2), 0, 0))
		ctx.Movement.reset(p)
	end
	task.wait(0.2)
end

local function blockBefore(ctx: Ctx, a: Player, biome: string, cls: string, key: string, dx: number?): any
	local hrp = (a.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
	local roll = IceLogic.rollClass(biome, cls, Random.new(106), 0)
	local block = ctx.Ice.spawnBlock(biome, "biome", roll, hrp.CFrame * CFrame.new(dx or 0, -3, -12), key, nil)
	local size = block.part.Size
	block.part.CFrame = hrp.CFrame * CFrame.new(dx or 0, -3 + size.Y / 2, -(size.Z / 2 + 4))
	return block
end

local function faceFor(block: any, p: Player): number
	local hrp = (p.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
	return FocusFrame.pickFace(block.part.CFrame, block.part.Size, hrp.Position)
end

-- The lowest heater tier that thaws `block` (R18) in the fair band (no brittle / shatter).
local function fairTier(block: any): number
	local need = IceLogic.requiredHeat(block.biome, block.cls)
	local full = IceLogic.fullHeat(block.cls, need)
	for tier = 1, 12 do
		local h = IceLogic.heaterHeat(tier)
		if h >= need * 1.05 and h / full < OverheatLogic.BRITTLE then
			return tier
		end
	end
	return 12
end

-- Dense layouts can cross every row on one half of the face. Find a free
-- half-unit segment anywhere, testing the exact coordinates sent below.
local STRIDE = 1.5 * FRAME
local STEPS = 20
local function offSegment(s: any): (number, number)
	for row = 0, 76 do
		local v = -1.9 + row * 0.05
		local run = 0
		for col = 0, 152 do
			if TraceLogic.inCorridor(s, -1.9 + col * STRIDE, v) then
				run = 0
			else
				run += 1
				if run == STEPS + 1 then
					return col - STEPS, v
				end
			end
		end
	end
	error("no clear sweep segment on the face")
end

-- Reflect at both ends so even the ten-second sweep keeps moving off the lines.
local function sweepFlat(s: any, seconds: number): { number }
	local start, v = offSegment(s)
	local flat = { -1.9 + start * STRIDE, v, Trace.START }
	for i = 1, math.floor(seconds / FRAME + 0.5) do
		local step = STEPS - math.abs(i % (2 * STEPS) - STEPS)
		table.insert(flat, -1.9 + (start + step) * STRIDE)
		table.insert(flat, v)
		table.insert(flat, FRAME)
	end
	return flat
end

-- Sends `flat` as TraceUpdate reports from `p` on cursor `cur` in power wire `power` (bank topped up).
-- Returns the last refusal reason, or nil. `heat` nil: the meter share the server holds before each
-- report (rev 124: an honest client's bar shows at least that, so an overheat stands, OverheatLogic.hold).
local function send(ctx: Ctx, p: Player, block: any, cur: any, flat: { number }, power: number?, heat: any): string?
	local why: string? = nil
	local i = 1
	while i <= #flat do
		local chunk = table.move(flat, i, math.min(#flat, i + 3 * Trace.MAX_REPORT - 1), 1, {})
		i += 3 * Trace.MAX_REPORT
		if not cur.melt then
			break
		end
		cur.bank = Trace.BANK_MAX
		cur.reportAt = os.clock()
		local shown = if heat == nil then OverheatLogic.fraction(cur.melt.meter) else heat
		local ok, reason = ctx.Ice.handlers.update(
			p,
			block.id,
			cur.seq + 1,
			cur.melt.layer,
			cur.melt.contact,
			chunk,
			nil,
			power,
			shown
		)
		if not ok then
			why = reason
		end
	end
	return why
end

local function recorder(): (any, { { name: string, value: number, fields: any } })
	local calls = {}
	return {
		onboarding = function()
			return true
		end,
		economy = function() end,
		custom = function(_p: Player, name: string, value: number, fields: any)
			table.insert(calls, { name = name, value = value, fields = fields })
		end,
	},
		calls
end

local function count(calls: { any }, name: string): number
	local n = 0
	for _, c in calls do
		if c.name == name then
			n += 1
		end
	end
	return n
end

return function(t: any)
	t.test("OVH-01-AC6 peak percentage on metered cracks only and grouped cooldown refusals", function()
		if not RunService:IsRunning() then
			t.skip("needs AnalyticsService in Play")
		end
		local Server = ServerScriptService:WaitForChild("Server")
		local Analytics = require(Server.Analytics) :: any
		local Overheat = require(Server.Systems.Overheat) :: any
		local RejectTally = require(game:GetService("ReplicatedStorage").Shared.Logic.RejectTally) :: any
		local backend, calls = recorder()
		local player = {} :: any
		Analytics.setBackend(backend)
		local ok, err = pcall(function()
			Overheat.cracked(player, "qa#peak", "pine", "medium", {
				mode = "normal",
				meter = { heat = 1, peak = 4.4, cap = 7 },
			})
			Overheat.cracked(player, "qa#brittle", "pine", "small", { mode = "normal", meter = nil })
			t.expect(#calls).toBe(1)
			local c = calls[1]
			t.expect(c.name).toBe("ThawHeat")
			t.expect(c.value).toBe(63)
			t.expect(c.fields.CustomField01).toBe("pine")
			t.expect(c.fields.CustomField02).toBe("normal")
			t.expect(c.fields.CustomField03).toBe("medium")
			-- Returning to Amber keeps Low on brittle ice. A metered crack
			-- reports peak fill once, just like a fair block.
			Overheat.cracked(player, "qa#amberBrittle", "amber", "small", {
				mode = "low",
				meter = { heat = 0, peak = 2.5, cap = 10 },
			})
			t.expect(#calls).toBe(2)
			local amber = calls[2]
			t.expect(amber.name).toBe("ThawHeat")
			t.expect(amber.value).toBe(25)
			t.expect(amber.fields.CustomField01).toBe("amber")
			t.expect(amber.fields.CustomField02).toBe("low")
			t.expect(amber.fields.CustomField03).toBe("small")
			local tally = RejectTally.new()
			t.expect(RejectTally.add(tally, "TraceBegin", "cooldown", 1)).toBe(true)
			local rows = RejectTally.drain(tally)
			t.expect(#rows).toBe(1)
			t.expect(rows[1].reason).toBe("cooldown")
			t.expect(rows[1].count).toBe(1)
			t.expect(#RejectTally.drain(tally)).toBe(0)
		end)
		Analytics.setBackend(nil)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("OVH-01-AC3/AC4/AC6 engine: overheat at 95 %, cooldown on that block only, reset, analytics", function()
		if not RunService:IsRunning() then
			t.skip("needs Play (QA runTests)")
		end
		local list = testers()
		if #list < 1 then
			t.skip("needs Play with a QA player")
		end
		local ctx = setup(list)
		local Analytics = require(ServerScriptService.Server.Analytics) :: any
		local backend, calls = recorder()
		local a, b = list[1], list[2]
		local blocks = {}
		local ok, err = pcall(function()
			lineUp(ctx, list)
			Analytics.setBackend(backend)
			local block = blockBefore(ctx, a, "amber", "medium", `qa#ovh{a.UserId}`)
			table.insert(blocks, block)
			ctx.PlayerData.get(a).heater = fairTier(block)
			if b then
				ctx.PlayerData.get(b).heater = fairTier(block)
			end
			local prize = block.prize
			local face = faceFor(block, a)
			t.expect((ctx.Ice.handlers.begin(a, block.id, face, nil, 2))).toBe(true)
			local m = block.melt
			t.expect(m.meter ~= nil).toBe(true)
			t.expect(m.meter.cap).toBe(10)
			t.expect(TraceLogic.band(m)).toBe("fair")
			-- A full pass can finish single-outline ice before the overheat.
			-- Warm only the first midpoint, then overheat through TraceUpdate.
			local TraceHand = require(script.Parent.TraceHand) :: any
			local u, v = TraceHand.at(m, 1, 1, m.layers[1][1].length / 2)
			TraceLogic.sample(m, u, v, Trace.START)
			for _ = 1, 15 do
				TraceLogic.sample(m, u, v, 0.025)
			end
			TraceLogic.sample(m, 0, 0, Trace.LIFT)
			local progress = TraceLogic.progress(m)
			t.expect(progress > 0 and progress < 1).toBe(true)
			t.expect(TraceLogic.complete(m)).toBe(false)
			m.meter.heat = 0.95 * m.meter.cap
			t.expect(send(ctx, a, block, block, sweepFlat(m, 1), 2, nil)).toBe(nil)
			-- the overheat
			t.expect(block.reservedBy).toBe(nil)
			t.expect(block.melt).toBe(nil)
			t.expect(block.part:GetAttribute("Progress")).toBe(0)
			t.expect(type(a:GetAttribute("Overheated"))).toBe("number")
			t.expect(type(block.part:GetAttribute("Restored"))).toBe("number")
			t.expect(block.prize).toBe(prize)
			t.expect(block.cracked).toBe(false)
			t.expect(ctx.Overheat.cooling(a, block.id) ~= nil).toBe(true)
			-- AC6: ThawOverheat once, value = progress %, fields zone, class, mode
			t.expect(count(calls, "ThawOverheat")).toBe(1)
			for _, c in calls do
				if c.name == "ThawOverheat" then
					t.expect(c.value).toBe(math.floor(progress * 100 + 0.5))
					t.expect(c.fields.CustomField01).toBe("amber")
					t.expect(c.fields.CustomField02).toBe("medium")
					t.expect(c.fields.CustomField03).toBe(m.mode)
				end
			end
			-- the cooldown: that block only, TraceBegin refused "cooldown"
			t.expect(select(2, ctx.Ice.handlers.begin(a, block.id, face, nil, 2))).toBe("cooldown")
			local other = blockBefore(ctx, a, "amber", "medium", `qa#ovh2{a.UserId}`, 8)
			table.insert(blocks, other)
			t.expect((ctx.Ice.handlers.begin(a, other.id, faceFor(other, a), nil, 2))).toBe(true)
			ctx.Ice.releaseFor(a)
			if b then
				-- B takes the block at once
				t.expect((ctx.Ice.handlers.begin(b, block.id, faceFor(block, b), nil, 2))).toBe(true)
				ctx.Ice.releaseFor(b)
			end
			task.wait(ctx.Overheat.COOLDOWN + 0.2)
			t.expect(ctx.Overheat.cooling(a, block.id)).toBe(nil)
			-- AC4: A's next begin starts at zero
			t.expect((ctx.Ice.handlers.begin(a, block.id, face, nil, 2))).toBe(true)
			local back = TraceLogic.progress(block.melt)
			t.expect(back == 0).toBe(true)
			t.expect(block.melt.meter.heat).toBe(0)
			ctx.Ice.releaseFor(a)
		end)
		Analytics.setBackend(nil)
		for _, blk in blocks do
			if ctx.Ice.get(blk.id) then
				ctx.Ice.remove(blk)
			end
		end
		restore(ctx)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("OVH-01-AC3 refrozen prize keeps its owner and original deadline after an overheat", function()
		if not RunService:IsRunning() then
			t.skip("needs Play")
		end
		local list = testers()
		if #list < 1 then
			t.skip("needs a QA player")
		end
		local ctx = setup(list)
		local a, b = list[1], list[2]
		local Rewards = require(ServerScriptService.Server.Systems.Rewards) :: any
		local prize = Rewards.create(a, IceLogic.rollClass("amber", "small", Random.new(106), 0), "qa")
		local block: any
		local ok, err = pcall(function()
			local hrp = (a.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
			block = ctx.Ice.spawnRefrozen(a, prize, hrp.CFrame * CFrame.new(0, -3, -12), "amber")
			local size = block.part.Size
			block.part.CFrame = hrp.CFrame * CFrame.new(0, -3 + size.Y / 2, -(size.Z / 2 + 4))
			local deadline = block.expires
			local shown = block.part:GetAttribute("Expires")
			t.expect(ctx.Ice.timeLeft(block) > 89).toBe(true)
			local profile = ctx.PlayerData.get(a)
			profile.heater = fairTier(block)
			t.expect((ctx.Ice.handlers.begin(a, block.id, faceFor(block, a), nil, 2))).toBe(true)
			local m = block.melt
			m.meter.heat = m.meter.cap * 0.95
			local coins, pets = profile.coins, table.clone(profile.pets)
			t.expect(send(ctx, a, block, block, sweepFlat(m, 1), 2, nil)).toBe(nil)
			t.expect(ctx.Overheat.cooling(a, block.id) ~= nil).toBe(true)
			t.expect(block.reservedBy).toBe(nil)
			t.expect(block.owner).toBe(a)
			t.expect(block.part:GetAttribute("OwnerId")).toBe(a.UserId)
			t.expect(block.expires).toBe(deadline)
			t.expect(block.part:GetAttribute("Expires")).toBe(shown)
			t.expect(block.prize).toBe(prize)
			t.expect(Rewards.get(prize.id)).toBe(prize)
			t.expect(profile.coins).toBe(coins)
			for id, pet in pets do
				t.expect(profile.pets[id]).toBe(pet)
			end
			for id, pet in profile.pets do
				t.expect(pets[id]).toBe(pet)
			end
			if b then
				t.expect(select(2, ctx.Ice.handlers.begin(b, block.id, faceFor(block, b), nil, 2))).toBe("not yours")
			end
		end)
		if block and ctx.Ice.get(block.id) then
			ctx.Ice.remove(block)
		end
		if Rewards.get(prize.id) then
			Rewards.discard(prize, "qa")
		end
		restore(ctx)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("OVH-01-AC3 / OVH-04-AC2 server bands: Birch, brittle Coral and Amber Low", function()
		if not RunService:IsRunning() then
			t.skip("needs Play (QA runTests)")
		end
		local list = testers()
		if #list < 1 then
			t.skip("needs Play with a QA player")
		end
		local ctx = setup(list)
		local a = list[1]
		local blocks = {}
		local ok, err = pcall(function()
			local birch = blockBefore(ctx, a, "birch", "small", `qa#ovhb{a.UserId}`)
			table.insert(blocks, birch)
			ctx.PlayerData.get(a).heater = fairTier(birch)
			t.expect((ctx.Ice.handlers.begin(a, birch.id, faceFor(birch, a), nil, 2))).toBe(true)
			t.expect(birch.melt.meter).toBe(nil)
			send(ctx, a, birch, birch, sweepFlat(birch.melt, 10), 2, nil)
			t.expect(birch.reservedBy).toBe(a)
			ctx.Ice.releaseFor(a)
			ctx.Ice.remove(birch)
			-- The wire carries a displayed meter fraction, never tool Heat.
			-- Compare the same contact at opposite extremes of displayed progress.
			local hand = require(script.Parent.TraceHand) :: any
			local function weakStroke(claim: boolean): number
				local b = blockBefore(ctx, a, "birch", "small", `qa#claim{a.UserId}{tostring(claim)}`)
				table.insert(blocks, b)
				-- spawnBlock draws an independent seam seed even for a fixed species roll.
				b.seed = 2026
				b.layout = IceLogic.layout(b.roll.rarity, b.seed, b.cls, "birch")
				b.part:SetAttribute("Seed", b.seed)
				t.expect((ctx.Ice.handlers.begin(a, b.id, faceFor(b, a), nil, 2))).toBe(true)
				local m = b.melt
				t.expect(TraceLogic.band(m)).toBe("fair")
				local u, v = hand.at(m, 1, 1, m.layers[1][1].length / 2)
				local flat = { u, v, Trace.START }
				for _ = 1, 18 do
					table.insert(flat, u)
					table.insert(flat, v)
					table.insert(flat, 1 / 60)
				end
				local seq = b.seq + 1
				b.bank = Trace.BANK_MAX
				b.reportAt = os.clock()
				if claim then
					t.expect(select(2, ctx.Ice.handlers.update(a, b.id, seq, m.layer, m.contact, flat, 1, 2, 30000)))
						.toBe("args")
					t.expect(b.seq).toBe(seq - 1)
					t.expect(TraceLogic.progress(m)).toBe(0)
				end
				t.expect(
					(
						ctx.Ice.handlers.update(
							a,
							b.id,
							seq,
							m.layer,
							m.contact,
							flat,
							if claim then 1 else 0,
							2,
							if claim then 1.5 else 0
						)
					)
				).toBe(true)
				local progress = TraceLogic.progress(m)
				t.expect(progress > 0 and progress < 1).toBe(true)
				t.expect(b.reservedBy).toBe(a)
				ctx.Ice.releaseFor(a)
				ctx.Ice.remove(b)
				return progress
			end
			local honest = weakStroke(false)
			t.expect(weakStroke(true)).toBe(honest)
			-- Repeat with a metered zone outside the Low introduction. A brittle
			-- Coral block must remain in Normal even with an Overdrive request.
			local function brittleBlock(zone: string, power: number): any
				local block = blockBefore(ctx, a, zone, "small", `qa#ovhs{zone}{a.UserId}`)
				table.insert(blocks, block)
				local full = IceLogic.fullHeat("small", IceLogic.requiredHeat(zone, "small"))
				for k = 1, 12 do
					if OverheatLogic.band(IceLogic.heaterHeat(k) / full) == "brittle" then
						ctx.PlayerData.get(a).heater = k
						t.expect((ctx.Ice.handlers.begin(a, block.id, faceFor(block, a), nil, power))).toBe(true)
						t.expect(TraceLogic.band(block.melt)).toBe("brittle")
						return block
					end
				end
				error(`no brittle heater for {zone} Small`)
			end
			local coral = brittleBlock("coral", 3)
			t.expect(coral.melt.meter).toBe(nil)
			t.expect(coral.melt.mode).toBe("normal")
			t.expect(send(ctx, a, coral, coral, sweepFlat(coral.melt, 10), 3, nil)).toBe(nil)
			t.expect(coral.reservedBy).toBe(a)
			ctx.Ice.releaseFor(a)
			ctx.Ice.remove(coral)
			-- The owner's Amber test requires Low and a working meter even on a
			-- returning player's upgraded tool. Trace a miss without overheating.
			local amber = brittleBlock("amber", 1)
			t.expect(amber.melt.mode).toBe("low")
			t.expect(amber.melt.meter.cap).toBe(10)
			t.expect(send(ctx, a, amber, amber, sweepFlat(amber.melt, 1), 1, nil)).toBe(nil)
			local expected = OverheatLogic.cost(1) * OverheatLogic.mode(amber.melt.tool, "low").overheat
			t.expect(math.abs(amber.melt.meter.heat - expected) < 0.03).toBe(true)
			t.expect(amber.reservedBy).toBe(a)
			ctx.Ice.releaseFor(a)
			-- a weak heater is in the fair band whatever the client claims (no remote carries a band)
			ctx.PlayerData.get(a).heater = fairTier(amber)
			t.expect((ctx.Ice.handlers.begin(a, amber.id, faceFor(amber, a), nil, 2))).toBe(true)
			t.expect(TraceLogic.band(amber.melt)).toBe("fair")
			ctx.Ice.releaseFor(a)
		end)
		for _, blk in blocks do
			if ctx.Ice.get(blk.id) then
				ctx.Ice.remove(blk)
			end
		end
		restore(ctx)
		if not ok then
			error(err, 0)
		end
	end)

	t.test(
		"OVH-04-AC2 one shatter sample releases the original roll only within reach and on the right face",
		function()
			if not RunService:IsRunning() then
				t.skip("needs Play (QA runTests)")
			end
			local a = QaTarget.player()
			if not a then
				t.skip("needs Play with a QA player")
			end
			local Catch = require(ServerScriptService.Server.Systems.Catch) :: any
			if Catch.active(a) then
				t.skip("needs an idle QA player")
			end
			local ctx = setup({ a })
			local block: any
			local hum = (a.Character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
			local walk = hum.WalkSpeed
			local ok, err = pcall(function()
				block = blockBefore(ctx, a, "birch", "small", `qa#ovhshatter{a.UserId}`)
				ctx.PlayerData.get(a).heater = 8
				local original = table.clone(block.roll)
				-- As in Ice02, put the centre beyond the walk lag allowance of 6 studs.
				local hrp = (a.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
				block.part.CFrame = hrp.CFrame * CFrame.new(0, -3 + block.part.Size.Y / 2, -7)
				local face = faceFor(block, a)
				local near = block.part.CFrame
				block.part.CFrame = near * CFrame.new(0, 0, -100)
				t.expect(select(2, ctx.Ice.handlers.begin(a, block.id, face, nil, 2))).toBe("too far")
				block.part.CFrame = near
				hum.WalkSpeed = 16
				t.expect(select(2, ctx.Ice.handlers.begin(a, block.id, (face + 1) % 4 + 1, nil, 2))).toBe("face")
				t.expect(block.reservedBy).toBe(nil)
				t.expect((ctx.Ice.handlers.begin(a, block.id, face, nil, 2))).toBe(true)
				t.expect(TraceLogic.band(block.melt)).toBe("shatter")
				t.expect(block.melt.meter).toBe(nil)
				local character = a.Character :: Model
				local pivot = character:GetPivot()
				ctx.Movement.reset(a, 0)
				character:PivotTo(pivot * CFrame.new(0, 0, 1.5))
				local refused = send(ctx, a, block, block, { 0, 0, Trace.START }, 2, nil)
				character:PivotTo(pivot)
				ctx.Movement.reset(a)
				t.expect(refused).toBe("moved")
				t.expect(block.cracked == true).toBe(false)
				t.expect(Catch.runFor(a)).toBe(nil)
				t.expect(send(ctx, a, block, block, { 0, 0, Trace.START }, 2, nil)).toBe(nil)
				t.expect(block.cracked).toBe(true)
				local run = Catch.runFor(a)
				t.expect(run ~= nil).toBe(true)
				t.expect(run.prize.roll).toBe(block.roll)
				for key, value in original do
					t.expect(run.prize.roll[key]).toBe(value)
				end
			end)
			hum.WalkSpeed = walk
			local run = Catch.runFor(a)
			if run and block and run.prize.roll == block.roll then
				Catch.stop(a, "qa")
			end
			if block and ctx.Ice.get(block.id) then
				ctx.Ice.remove(block)
			end
			restore(ctx)
			if not ok then
				error(err, 0)
			end
		end
	)

	t.test("OVH-01-AC5 engine: malformed heat or power refused; a lower client heat never lowers the meter", function()
		if not RunService:IsRunning() then
			t.skip("needs Play (QA runTests)")
		end
		local list = testers()
		if #list < 1 then
			t.skip("needs Play with a QA player")
		end
		local ctx = setup(list)
		local a = list[1]
		local block
		local ok, err = pcall(function()
			block = blockBefore(ctx, a, "amber", "medium", `qa#ovha{a.UserId}`)
			ctx.PlayerData.get(a).heater = fairTier(block)
			local face = faceFor(block, a)
			t.expect(select(2, ctx.Ice.handlers.begin(a, block.id, face, nil, 0))).toBe("args")
			t.expect(select(2, ctx.Ice.handlers.begin(a, block.id, face, nil, 1.5))).toBe("args")
			t.expect(select(2, ctx.Ice.handlers.begin(a, block.id, face, nil, "3"))).toBe("args")
			t.expect((ctx.Ice.handlers.begin(a, block.id, face, nil, 2))).toBe(true)
			local m = block.melt
			m.meter.heat = 0.9 * m.meter.cap
			local bads: { any } = { "0.5", 0 / 0, -0.1, 1.6, {} }
			for _, bad in bads do
				local okU, why = ctx.Ice.handlers.update(a, block.id, block.seq + 1, m.layer, m.contact, {}, 0, 2, bad)
				t.expect(okU).toBe(false)
				t.expect(why).toBe("args")
			end
			-- a heat of 0 with a progress: the server keeps its meter (and re-syncs the client)
			ctx.Ice.handlers.update(a, block.id, block.seq + 1, m.layer, m.contact, {}, TraceLogic.progress(m), 2, 0)
			t.expect(math.abs(m.meter.heat - 0.9 * m.meter.cap) < 1e-9).toBe(true)
			-- extra arguments (a stat, a capacity) are ignored: the handlers take none
			ctx.Ice.handlers.update(a, block.id, block.seq + 1, m.layer, m.contact, {}, nil, 2, nil, 99, 0)
			t.expect(m.meter.cap).toBe(10)
		end)
		if block and ctx.Ice.get(block.id) then
			ctx.Ice.remove(block)
		end
		restore(ctx)
		if not ok then
			error(err, 0)
		end
	end)

	local function warm(ctx: Ctx, p: Player, block: any, cur: any, lane: number, fraction: number, wire: number): number
		local hand = require(script.Parent.TraceHand) :: any
		local m = cur.melt
		local u, v = hand.at(m, 1, lane, m.layers[1][lane].length * fraction)
		local flat = { u, v, Trace.START }
		for _ = 1, 12 do
			table.insert(flat, u)
			table.insert(flat, v)
			table.insert(flat, 0.025)
		end
		table.insert(flat, 0)
		table.insert(flat, 0)
		table.insert(flat, Trace.LIFT)
		t.expect(send(ctx, p, block, cur, flat, wire, nil)).toBe(nil)
		return TraceLogic.progress(cur.melt)
	end

	t.test("OVH-05-AC1 engine: a helper's overheat ends only its part; the reserver's frees the block", function()
		if not RunService:IsRunning() then
			t.skip("needs Play with 3 players (Studio multi-client test)")
		end
		local list = testers()
		if #list < 3 then
			t.skip("needs Play with 3 players (Studio multi-client test)")
		end
		local ctx = setup(list)
		local a, b = list[1], list[2]
		local block
		local ok, err = pcall(function()
			lineUp(ctx, list)
			block = blockBefore(ctx, a, "grotto", "titan", `qa#ovhc{a.UserId}`)
			for _, p in list do
				ctx.PlayerData.get(p).heater = fairTier(block)
			end
			local extra = OverheatLogic.none()
			extra.limit = 0.2
			ctx.Overheat.setQaStats(b, extra)
			local face = faceFor(block, a)
			t.expect((ctx.Ice.handlers.begin(a, block.id, face, nil, 3))).toBe(true)
			t.expect((ctx.Ice.handlers.begin(b, block.id, face, nil, 2))).toBe(true)
			local curB = block.helpers[b]
			-- each meter: the zone's capacity (Grotto 5) and its own stats; the shared melt never bursts
			t.expect(block.melt.meter.cap).toBe(5)
			t.expect(curB.melt.meter.cap).toBe(6)
			t.expect(block.melt.mode).toBe("overdrive")
			t.expect(block.melt.tool.shared).toBe(true)
			t.expect(block.melt.burstAt).toBe(1)
			local c = list[3]
			t.expect((ctx.Ice.handlers.begin(c, block.id, faceFor(block, c), nil, 2))).toBe(true)
			local curC = block.helpers[c]
			local before = warm(ctx, c, block, curC, 1, 0.25, 2)
			t.expect(before > 0 and before < 1).toBe(true)
			curB.melt.meter.heat = 0.95 * curB.melt.meter.cap
			local started = os.clock()
			send(ctx, b, block, curB, sweepFlat(curB.melt, 1), 2, nil)
			t.expect(block.helpers[b]).toBe(nil)
			t.expect(block.reservedBy).toBe(a)
			t.expect(block.melt ~= nil).toBe(true)
			local untilAt = ctx.Overheat.cooling(b, block.id)
			t.expect(untilAt >= started + 4 and untilAt <= os.clock() + 4).toBe(true)
			local accepted, why = ctx.Ice.handlers.begin(b, block.id, face, nil, 2)
			t.expect(accepted).toBe(false)
			t.expect(why).toBe(OverheatLogic.REASON)
			t.expect(block.helpers[c] == curC).toBe(true)
			local retained = TraceLogic.progress(block.melt)
			t.expect(retained >= before).toBe(true)
			t.expect(warm(ctx, c, block, curC, 1, 0.75, 2) > retained).toBe(true)
			t.expect(block.melt.layer).toBe(1)
			t.expect(ctx.Overheat.cooling(a, block.id)).toBe(nil)

			-- A separate block admits B immediately. A's failure must drop both helpers.
			ctx.Ice.remove(block)
			block = blockBefore(ctx, a, "grotto", "titan", `qa#ovhowner{a.UserId}`)
			for _, p in { a, b, c } do
				local mode = if p == a then 3 else 2
				t.expect((ctx.Ice.handlers.begin(p, block.id, faceFor(block, p), nil, mode))).toBe(true)
			end
			t.expect(block.helpers[b] ~= nil and block.helpers[c] ~= nil).toBe(true)
			t.expect(warm(ctx, a, block, block, 1, 0.5, 3) > 0).toBe(true)
			block.melt.meter.heat = 0.95 * 5
			send(ctx, a, block, block, sweepFlat(block.melt, 1), 3, nil)
			t.expect(block.reservedBy).toBe(nil)
			t.expect(block.melt).toBe(nil)
			t.expect(next(block.helpers)).toBe(nil)
			t.expect((ctx.Ice.handlers.begin(c, block.id, faceFor(block, c), nil, 2))).toBe(true)
			t.expect(TraceLogic.progress(block.melt)).toBe(0)
		end)
		if block and ctx.Ice.get(block.id) then
			ctx.Ice.remove(block)
		end
		restore(ctx)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("OVH-05-AC2 engine: Core Ice tracers have no meter, are never brittle, melt in Normal (rev 157)", function()
		if not RunService:IsRunning() then
			t.skip("needs Play (QA runTests)")
		end
		local list = testers()
		if #list < 1 then
			t.skip("needs Play with a QA player")
		end
		local ctx = setup(list)
		local CoreIce = require(ServerScriptService.Server.Systems.CoreIce) :: any
		local a = list[1]
		local block
		local ok, err = pcall(function()
			lineUp(ctx, list)
			local prev = CoreIce.live()
			if prev and ctx.Ice.get(prev.id) then
				ctx.Ice.remove(prev)
			end
			local hrp = (a.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
			block = CoreIce.spawn(hrp.CFrame * CFrame.new(0, -3, -12), math.min(3, #list))
			local size = block.part.Size
			block.part.CFrame = hrp.CFrame * CFrame.new(0, -3 + size.Y / 2, -(size.Z / 2 + 4))
			local CoThaw = require(Shared.Logic.CoThawLogic) :: any
			for index, wire in { 3, 1, 2 } do
				local p = list[index]
				if not p then
					break
				end
				ctx.PlayerData.get(p).heater = 12
				t.expect((ctx.Ice.handlers.begin(p, block.id, faceFor(block, p), nil, wire))).toBe(true)
				local cur = block.helpers[p]
				t.expect(cur.melt.meter).toBe(nil)
				t.expect(TraceLogic.band(cur.melt)).toBe("fair")
				t.expect(cur.melt.mode).toBe("normal")
				t.expect(cur.melt.burstAt).toBe(1)
				t.expect(cur.melt.speed).toBe(1)
				t.expect(send(ctx, p, block, cur, sweepFlat(cur.melt, 5), wire, nil)).toBe(nil)
				t.expect(block.helpers[p] == cur).toBe(true)
				t.expect(ctx.Overheat.cooling(p, block.id)).toBe(nil)
				t.expect(CoThaw.workOf(block.share, p).length).toBe(0)
				warm(ctx, p, block, cur, index, 0.5, wire)
				local work = CoThaw.workOf(block.share, p)
				t.expect(work.length > 0 and work.lines == 0).toBe(true)
				t.expect(CoThaw.shareContributor(block.share, p, index)).toBe(false)
				t.expect(cur.melt.mode).toBe("normal")
				t.expect(cur.melt.meter).toBe(nil)
			end
		end)
		if block and ctx.Ice.get(block.id) then
			ctx.Ice.remove(block)
		end
		restore(ctx)
		if not ok then
			error(err, 0)
		end
	end)
end
