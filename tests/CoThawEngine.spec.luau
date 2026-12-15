--!strict
-- ZON-07-AC1 and COR-01-AC1 engine tests (GAME_SPEC R31, R12; spec rev 93). They need Play with two or
-- more players (Studio's multi-client test: Server + 2 or 3 clients; QA `runTests`), so they skip
-- offline and in a solo Play. They act through the remote handlers (Ice.handlers) exactly as the
-- clients' TraceBegin / TraceUpdate arrive; the beam samples come from an honest hand (TraceHand) on a
-- copy of each player's server melt.
--
-- ZON-07-AC1: at a Grotto Titan block reserved by A, B and C join as helpers (a fourth player, when
-- there is one, is refused `helpers`; with A's Helpers setting off a new helper is refused `helpers`;
-- a helper below the block's Heat is refused `heat`);
-- a line A advanced in the last 2 s melts nothing for B; each helper's seconds per spot are its own;
-- B's melt keeps A's reservation alive; on the crack the pet is A's and runs
-- from A; each helper with a full line gets the catch reward once and stats.helped + 1.
-- COR-01-AC1: at a Core Ice block, A and B trace different lines to completion; both are rewarded once
-- (Coins + a pet, stats.coresJoined + 1); a player who only joined and watched gets nothing.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Trace = require(Shared.Config.Trace) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local FocusFrame = require(Shared.Logic.FocusFrame) :: any
local TraceHand = require(script.Parent.TraceHand) :: any

local function seamOf(points: { Vector2 }): any
	local cum, total = { 0 }, 0
	for i = 2, #points do
		total += (points[i] - points[i - 1]).Magnitude
		cum[i] = total
	end
	return { points = points, length = total, cum = cum }
end

-- A client-side copy of a server melt (the same lines, need and contact) at its current melt.
local function mirror(s: any): any
	local layers = {}
	for i, lines in s.layers do
		layers[i] = {}
		for k, l in lines do
			local pts = {}
			for j = 1, #l.xs do
				pts[j] = Vector2.new(l.xs[j] / s.sx, l.ys[j] / s.sy)
			end
			layers[i][k] = seamOf(pts)
		end
	end
	local c = TraceLogic.state(layers, Vector2.new(s.sx, s.sy), s.need, s.contact, false, 0)
	TraceLogic.restore(c, TraceLogic.snapshot(s))
	c.contact = s.contact
	return c
end

local function sumOf(l: any): number
	local s = 0
	for _, m in l.melt do
		s += math.min(m, 1)
	end
	return s
end

-- The players the run may act on: only the named participants in the requested order.
local function testers(): { Player }
	local participants = QaTarget.participants()
	for _, p in participants do
		if not p.Character then
			return {}
		end
	end
	return participants
end

type Ctx = {
	Ice: any,
	PlayerData: any,
	Movement: any,
	saved: { [Player]: any },
}

local function setup(list: { Player }): Ctx
	local Server = ServerScriptService.Server
	local QaRewards = require(script.Parent.QaRewards)
	local Catch = require(Server.Systems.Catch) :: any
	local ctx: Ctx = {
		Ice = require(Server.Systems.Ice) :: any,
		PlayerData = require(Server.Data.PlayerData) :: any,
		Movement = require(Server.Systems.Movement) :: any,
		saved = {},
	}
	-- Check the whole group before changing any participant. Never cancel an
	-- existing hunt or restore a snapshot taken partway through another thaw.
	for _, p in list do
		assert(ctx.PlayerData.get(p) and p.Character, "QA participant must be ready")
		assert(
			not Catch.runFor(p) and #Catch.parkedOf(p) == 0 and not ctx.Ice.attemptOf(p),
			"Finish active QA hunts first"
		)
	end
	for _, p in list do
		local profile = ctx.PlayerData.get(p)
		ctx.saved[p] = {
			heater = profile.heater,
			zones = table.clone(profile.zones),
			helpers = profile.settings.helpers,
			restoreRewards = QaRewards.begin(p),
			helped = profile.stats.helped,
			cores = profile.stats.coresJoined,
			freed = profile.stats.freed,
			coins = profile.coins,
			pets = table.clone(profile.pets),
			cframe = (p.Character :: Model):GetPivot(),
		}
		profile.heater = 12 -- every Titan and Core block is thawable (R18)
		profile.zones.grotto = true
		profile.settings.helpers = true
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
		ctx.Ice.releaseFor(p)
		if p.Character then
			(p.Character :: Model):PivotTo(s.cframe)
			ctx.Movement.reset(p)
		end
	end
	for _, s in ctx.saved do
		s.restoreRewards()
	end
	-- Assert only after the entire group is restored, including the watcher.
	task.wait(0.25)
	for p, s in ctx.saved do
		local profile = ctx.PlayerData.get(p)
		if profile then
			assert(profile.stats.helped == s.helped and profile.stats.coresJoined == s.cores, "QA contribution leak")
			assert(profile.stats.freed == s.freed, "QA catch count leak")
			for id in profile.pets do
				assert(s.pets[id], "QA pet grant leak")
			end
			for id in s.pets do
				assert(profile.pets[id], "QA pet removed")
			end
			assert(profile.coins == s.coins, "QA coin grant leak")
		end
	end
end

-- Stands B, C, ... beside A, all facing the block's face A stands before.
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

-- A block of `cls` in `biome`, a few studs in front of A (shared: no owner, a zone block).
local function blockBefore(ctx: Ctx, a: Player, biome: string, cls: string, key: string): any
	local hrp = (a.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
	local roll = IceLogic.rollClass(biome, cls, Random.new(93), 0)
	local block = ctx.Ice.spawnBlock(biome, "biome", roll, hrp.CFrame * CFrame.new(0, -3, -12), key, nil)
	local size = block.part.Size
	block.part.CFrame = hrp.CFrame * CFrame.new(0, -3 + size.Y / 2, -(size.Z / 2 + 4))
	return block
end

local function faceFor(block: any, p: Player): number
	local hrp = (p.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
	return FocusFrame.pickFace(block.part.CFrame, block.part.Size, hrp.Position)
end

-- Sends `flat` (a pass's samples) as TraceUpdate reports from `p` on its cursor `cur`, the bank topped
-- up (the reports arrive faster than real time here). Returns the last refusal reason, or nil.
local function send(ctx: Ctx, p: Player, block: any, cur: any, flat: { number }): string?
	local track = mirror(cur.melt)
	local why: string? = nil
	for _, chunk in TraceHand.reports(flat) do
		cur.bank = Trace.BANK_MAX
		cur.reportAt = os.clock()
		local layer = track.layer
		TraceLogic.replay(track, chunk, 1e6)
		local ok, reason = ctx.Ice.handlers.update(p, block.id, cur.seq + 1, layer, cur.melt.contact, chunk, nil)
		if not ok then
			why = reason
		end
	end
	return why
end

-- `p` traces line k of its current layer (an honest pass on a copy of its melt).
local function traceLine(ctx: Ctx, p: Player, block: any, cur: any, k: number): string?
	local flat = TraceHand.pass(mirror(cur.melt), k, { pace = 0.8 })
	return send(ctx, p, block, cur, flat)
end

local function cursorOf(block: any, p: Player): any
	return if block.reservedBy == p then block else block.helpers[p]
end

-- The first open line of the cursor's layer that no other player holds now.
local function freeLine(block: any, p: Player, cur: any): number
	local CoThawLogic = require(Shared.Logic.CoThawLogic) :: any
	local m = cur.melt
	for k, l in m.layers[m.layer] do
		if l.open > 0 and not (block.share and CoThawLogic.heldByOther(block.share, p, m.layer, k, os.clock())) then
			return k
		end
	end
	return 0
end

return function(t: any)
	local function grotto(seed: number?)
		if not RunService:IsRunning() then
			t.skip("needs Play with 2+ players (Studio multi-client test)")
		end
		local list = testers()
		if #list < 2 then
			t.skip("needs Play with 2+ players (Studio multi-client test)")
		end
		local ctx = setup(list)
		local CoThaw = require(ServerScriptService.Server.Systems.CoThaw) :: any
		local a, b = list[1], list[2]
		local c, d = list[3], list[4]
		local block
		local ok, err = xpcall(function()
			lineUp(ctx, list)
			block = blockBefore(ctx, a, "grotto", "titan", `qa#cothaw{a.UserId}`)
			if seed then
				block.seed = seed
				block.layout = IceLogic.layout(block.roll.rarity, seed, block.cls, block.biome)
				block.part:SetAttribute("Seed", seed)
				t.expect(#block.layout[1]).toBe(1)
			end
			t.expect(block.coThaw).toBe(true)
			t.expect(block.part:GetAttribute("CoThaw")).toBe(true)
			local face = faceFor(block, a)
			t.expect((ctx.Ice.handlers.begin(a, block.id, face))).toBe(true)
			t.expect(block.reservedBy).toBe(a)
			-- A's Helpers setting off: B is refused `helpers`
			ctx.PlayerData.get(a).settings.helpers = false
			t.expect(select(2, ctx.Ice.handlers.begin(b, block.id, face))).toBe("helpers")
			ctx.PlayerData.get(a).settings.helpers = true
			-- ZON-07-AC2: a helper still needs the block's Heat (R18)
			ctx.PlayerData.get(b).heater = 1
			local Heat = require(ServerScriptService.Server.Systems.Heat) :: any
			if Heat.of(b) < block.heat then
				t.expect(select(2, ctx.Ice.handlers.begin(b, block.id, face))).toBe("heat")
			end
			ctx.PlayerData.get(b).heater = 12
			t.expect((ctx.Ice.handlers.begin(b, block.id, face))).toBe(true)
			t.expect(block.helpers[b] ~= nil).toBe(true)
			t.expect(block.reservedBy).toBe(a) -- a helper never takes the reservation
			t.expect(string.find(block.part:GetAttribute("HelperIds"), `,{b.UserId},`, 1, true) ~= nil).toBe(true)
			if c then
				t.expect((ctx.Ice.handlers.begin(c, block.id, face))).toBe(true)
				if d then
					-- a third helper is refused (max 2)
					t.expect(select(2, ctx.Ice.handlers.begin(d, block.id, face))).toBe("helpers")
				end
			end
			local curA, curB = block, block.helpers[b]
			-- each helper's progress is checked at its own speed (its own seconds per spot)
			t.expect(curB.melt.need).toBe(ctx.Ice.thawFor(b, block, block.face).need)
			-- a line A advanced in the last 2 s melts nothing for B: A holds a spot on line 1 (past the
			-- warm-up, short of closing it), then B passes along line 1 at once
			local ma = curA.melt
			local la = ma.layers[ma.layer][1]
			local u, v = TraceHand.at(ma, ma.layer, 1, la.length / 2)
			local spot = { u, v, Trace.START }
			for _ = 1, 30 do
				table.insert(spot, u)
				table.insert(spot, v)
				table.insert(spot, 1 / 60)
			end
			t.expect(send(ctx, a, block, curA, spot)).toBe(nil)
			local held = sumOf(la)
			t.expect(held > 0).toBe(true)
			t.expect(la.open > 0).toBe(true)
			send(ctx, b, block, curB, TraceHand.pass(mirror(curB.melt), 1, { pace = 0.8 }))
			t.expect(sumOf(la)).toBe(held)
			-- A heart or triangle may be the whole layer. In that case B
			-- really has to wait for A's line before there is anything to do.
			local k = freeLine(block, b, curB)
			if k == 0 then
				local logic = require(Shared.Logic.CoThawLogic) :: any
				t.expect(#ma.layers[ma.layer]).toBe(1)
				local locks = block.share.locks
				local _, lock = next(locks)
				t.expect(lock.by).toBe(a)
				local expires = lock.at + logic.LOCK
				t.expect(logic.heldByOther(block.share, b, ma.layer, 1, expires - 0.001)).toBe(true)
				t.expect(logic.heldByOther(block.share, b, ma.layer, 1, expires)).toBe(false)
				-- Advance only the QA lock, without ageing the reservation or
				-- letting the live zone sweep retire the temporary fixture.
				lock.at -= logic.LOCK
				k = freeLine(block, b, curB)
				t.expect(k).toBe(1)
			end
			-- B's melt keeps A's reservation alive
			block.lastProgress = os.clock() - (ctx.Ice.RESERVE_TIMEOUT - 1)
			traceLine(ctx, b, block, curB, k)
			t.expect(os.clock() - block.lastProgress < 1).toBe(true)
			-- nothing cracks yet (rev 128: the Thaw Charge refusal that was checked here is gone)
			t.expect(block.cracked).toBe(false)
			-- the helpers finish the block
			local helpedB = ctx.PlayerData.get(b).stats.helped
			local helpedA = ctx.PlayerData.get(a).stats.helped
			local paidB = CoThaw.paid(b).n
			for _ = 1, 200 do
				if block.cracked then
					break
				end
				local moved = false
				for _, p in { b, c, a } do
					local cur = p and cursorOf(block, p)
					if cur and not block.cracked then
						local kk = freeLine(block, p, cur)
						if kk > 0 then
							traceLine(ctx, p, block, cur, kk)
							moved = true
						end
					end
				end
				if not moved then
					task.wait(0.5) -- every open line is held by someone: wait out the 2 s locks
				end
			end
			t.expect(block.cracked).toBe(true)
			-- the pet is A's: the crack was A's (its runner flees from A)
			t.expect(block.part:GetAttribute("CrackedBy")).toBe(a.UserId)
			task.wait(0.3)
			if require(Shared.Logic.CoThawLogic).fullLine(block.share, b) then
				t.expect(CoThaw.paid(b).n).toBe(paidB + 1)
				t.expect(ctx.PlayerData.get(b).stats.helped).toBe(helpedB + 1)
			end
			t.expect(ctx.PlayerData.get(a).stats.helped).toBe(helpedA)
		end, function(reason)
			local at = if block then `seed {block.seed} cracked {block.cracked} face {block.face}` else "before spawn"
			return debug.traceback(`{reason} ({at})`, 2)
		end)
		local Catch = require(ServerScriptService.Server.Systems.Catch) :: any
		local runner = Catch.runFor(a)
		if block and runner and runner.prize.roll == block.roll and #Catch.parkedOf(a) == 0 then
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

	t.test("ZON-07-AC1 engine: helpers at a Grotto Titan block, locks, own speed, crack, reward", function()
		grotto(nil)
	end)
	for _, seed in { 966583309, 670360096, 772825375 } do
		t.test(`ZON-07-AC1 engine: first layer lock on a single outline {seed}`, function()
			grotto(seed)
		end)
	end

	t.test(
		"COR-01-AC1 engine: two players trace different lines; both rewarded once; a watcher gets nothing",
		function()
			if not RunService:IsRunning() then
				t.skip("needs Play with 2+ players (Studio multi-client test)")
			end
			local list = testers()
			if #list < 2 then
				t.skip("needs Play with 2+ players (Studio multi-client test)")
			end
			local ctx = setup(list)
			local CoreIce = require(ServerScriptService.Server.Systems.CoreIce) :: any
			local a, b, w = list[1], list[2], list[3]
			local block
			local stamps: { [Player]: number } = {}
			local ok, err = pcall(function()
				lineUp(ctx, list)
				local prev = CoreIce.live()
				if prev and ctx.Ice.get(prev.id) then
					ctx.Ice.remove(prev)
				end
				local hrp = (a.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
				block = CoreIce.spawn(hrp.CFrame * CFrame.new(0, -3, -12))
				t.expect(block ~= nil).toBe(true)
				local size = block.part.Size
				block.part.CFrame = hrp.CFrame * CFrame.new(0, -3 + size.Y / 2, -(size.Z / 2 + 4))
				t.expect(math.abs(size.X - size.Z) < 1e-3).toBe(true) -- square: every face the same lines
				local coresA = ctx.PlayerData.get(a).stats.coresJoined
				local coresB = ctx.PlayerData.get(b).stats.coresJoined
				-- spec rev 156: clear the per-account Core Ice cooldown for the test (restored below)
				for _, p in { a, b } do
					local profile = ctx.PlayerData.get(p) :: any
					stamps[p] = profile.coreIce.rise
					profile.coreIce.rise = 0
				end
				t.expect((ctx.Ice.handlers.begin(a, block.id, faceFor(block, a)))).toBe(true)
				t.expect((ctx.Ice.handlers.begin(b, block.id, faceFor(block, b)))).toBe(true)
				if w then
					t.expect((ctx.Ice.handlers.begin(w, block.id, faceFor(block, w)))).toBe(true)
				end
				t.expect(block.reservedBy).toBe(nil) -- Core Ice has no reserver
				-- A and B on different lines, then they finish it between them
				traceLine(ctx, a, block, block.helpers[a], 1)
				local kb = freeLine(block, b, block.helpers[b])
				traceLine(ctx, b, block, block.helpers[b], kb)
				for _ = 1, 300 do
					if block.cracked then
						break
					end
					local moved = false
					for _, p in { a, b } do
						local cur = block.helpers[p]
						if cur and not block.cracked then
							local kk = freeLine(block, p, cur)
							if kk > 0 then
								traceLine(ctx, p, block, cur, kk)
								moved = true
							end
						end
					end
					if not moved then
						task.wait(0.5)
					end
				end
				t.expect(block.cracked).toBe(true)
				task.wait(0.5)
				local rewards = CoreIce.lastRewards()
				t.expect(rewards[a] ~= nil).toBe(true)
				t.expect(rewards[b] ~= nil).toBe(true)
				if w then
					t.expect(rewards[w]).toBe(nil) -- only watched
				end
				t.expect(rewards[a].coins > 0 and rewards[b].coins > 0).toBe(true)
				-- once each
				t.expect(ctx.PlayerData.get(a).stats.coresJoined).toBe(coresA + 1)
				t.expect(ctx.PlayerData.get(b).stats.coresJoined).toBe(coresB + 1)
			end)
			if block and ctx.Ice.get(block.id) then
				ctx.Ice.remove(block)
			end
			for p, rise in stamps do
				local profile = ctx.PlayerData.get(p) :: any
				if profile then
					profile.coreIce.rise = rise
				end
			end
			restore(ctx)
			if not ok then
				error(err, 0)
			end
		end
	)
end
