--!strict
-- ICE-06 engine tests (GAME_SPEC R5, §4 Ice; spec rev 138): Systems/Ice through its remote handlers
-- (Ice.handlers, exactly as the clients' TraceBegin / TraceUpdate arrive) and its 1 s sweep (Ice.sweep).
-- They skip offline; the pure half is Ice06.spec.
--
-- ICE-06-AC1 (Play with two players, Studio's multi-client test; QA `runTests` picks A): A begins a shared
-- block; the block carries A's id and display name (the name ring); B's begin and report are refused
-- "reserved" (also from beyond B's reach: the reservation is told first) and change nothing; after 8 s
-- without progress the sweep releases it (progress reset); then B takes it and A is refused.
-- ICE-06 solo (Play with one player): the timeouts match Logic/ReserveLogic; a respawn (the reservation's
-- character is not the player's now) and leaving the block's zone for the lobby release it at the next
-- sweep; a crack ends the block (nobody can begin it, the player holds nothing).
-- Review 2026-12-08 (solo): a block removed while held leaves no attempt and refuses its id; one block
-- whose sweep step errors spares the others' releases; leaving mid-trace (Ice.playerLeft, the
-- PlayerRemoving handler) releases "left" and clears the player's line of sight on every block; a Core
-- Ice tracer who respawns or goes idle leaves the block (helpers get the holder's checks); death (Health
-- 0) releases "died" at the next sweep (the character is killed and reloaded, so this test runs last).

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local FocusFrame = require(Shared.Logic.FocusFrame) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local ReserveLogic = require(Shared.Logic.ReserveLogic) :: any
local ZoneLogic = require(Shared.Logic.ZoneLogic) :: any
local HubLayout = require(Shared.HubLayout) :: any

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

type Ctx = { Ice: any, PlayerData: any, Movement: any, saved: { [Player]: any }, made: { any } }

local function setup(list: { Player }): Ctx
	local Server = ServerScriptService.Server
	local ctx: Ctx = {
		Ice = require(Server.Systems.Ice) :: any,
		PlayerData = require(Server.Data.PlayerData) :: any,
		Movement = require(Server.Systems.Movement) :: any,
		saved = {},
		made = {},
	}
	for _, p in list do
		ctx.PlayerData.markQA(p)
		local profile = ctx.PlayerData.get(p)
		ctx.saved[p] = { heater = profile.heater, cframe = (p.Character :: Model):GetPivot() }
		profile.heater = 12 -- every block of the starter zone is thawable (R18)
	end
	return ctx
end

local function restore(ctx: Ctx)
	for p, s in ctx.saved do
		local profile = ctx.PlayerData.get(p)
		if profile then
			profile.heater = s.heater
		end
		ctx.Ice.releaseFor(p)
		if p.Character then
			(p.Character :: Model):PivotTo(s.cframe)
			ctx.Movement.reset(p)
		end
	end
	for _, b in ctx.made do
		if ctx.Ice.get(b.id) == b then
			ctx.Ice.remove(b)
		end
	end
end

local function rootOf(p: Player): BasePart
	return (p.Character :: Model):FindFirstChild("HumanoidRootPart") :: BasePart
end

-- A shared Small block of the starter zone (no owner, kind "qa": no co-thaw) a few studs before `p`.
local function blockBefore(ctx: Ctx, p: Player, seed: number, key: string): any
	local starter = Biomes.starter.id
	local roll = IceLogic.rollClass(starter, "small", Random.new(seed), 0)
	local block = ctx.Ice.spawnBlock(starter, "qa", roll, rootOf(p).CFrame * CFrame.new(0, -3, -7), key, nil)
	table.insert(ctx.made, block)
	return block
end

local function faceFor(block: any, p: Player): number
	return FocusFrame.pickFace(block.part.CFrame, block.part.Size, rootOf(p).Position)
end

-- A Core Ice block of the test's own (kind "core", not CoreIce's live one: no reward, no event) a few
-- studs before `p`, its shared melt open (Ice.openShared), as CoreIce.spawn makes one.
local function coreBefore(ctx: Ctx, p: Player, seed: number, key: string): any
	local starter = Biomes.starter.id
	local roll = table.clone(IceLogic.rollClass(starter, "large", Random.new(seed), 0))
	roll.cls = "core"
	local hrp = rootOf(p)
	local block = ctx.Ice.spawnBlock(starter, "core", roll, hrp.CFrame * CFrame.new(0, -3, -12), key, nil)
	local size = block.part.Size
	block.part.CFrame = hrp.CFrame * CFrame.new(0, -3 + size.Y / 2, -(size.Z / 2 + 4))
	block.heat = 0
	ctx.Ice.openShared(block)
	table.insert(ctx.made, block)
	return block
end

local function moveTo(ctx: Ctx, p: Player, cf: CFrame)
	(p.Character :: Model):PivotTo(cf)
	ctx.Movement.reset(p)
	task.wait(0.4)
	ctx.Movement.reset(p)
end

return function(t: any)
	t.test("ICE-06-AC1 engine: B is refused 'reserved', the ring names A, 8 s idle releases it", function()
		if not RunService:IsRunning() then
			t.skip("needs Play with two players")
		end
		local list = testers()
		if #list < 2 then
			t.skip("needs Play with two players (Studio multi-client test, QA runTests)")
		end
		local a, b = list[1], list[2]
		local ctx = setup({ a, b })
		local ok, err = pcall(function()
			-- B beside A, both before the block
			moveTo(ctx, b, rootOf(a).CFrame * CFrame.new(3, 0, 0))
			local block = blockBefore(ctx, a, 61, `qa{a.UserId}#ice06a`)
			t.expect(block.coThaw).toBe(false)
			t.expect((ctx.Ice.handlers.begin(a, block.id, faceFor(block, a), 1))).toBe(true)
			t.expect(block.reservedBy).toBe(a)
			-- the name ring every other client draws (IceController: "<Class>: <Name> is thawing")
			t.expect(block.part:GetAttribute("ReservedBy")).toBe(a.UserId)
			t.expect(block.part:GetAttribute("ReservedName")).toBe(a.DisplayName)
			local melt = block.melt
			t.expect(melt ~= nil).toBe(true)
			-- B tries the same block: refused "reserved", nothing changes
			local okB, whyB = ctx.Ice.handlers.begin(b, block.id, faceFor(block, b), 1)
			t.expect(okB).toBe(false)
			t.expect(whyB).toBe("reserved")
			local okU, whyU = ctx.Ice.handlers.update(b, block.id, 1, 1, 0.1, { 0, 0, -1 }, 0)
			t.expect(okU).toBe(false)
			t.expect(whyU).toBe("reserved")
			t.expect(block.reservedBy).toBe(a)
			t.expect(block.melt).toBe(melt)
			-- rev 138: told "reserved" first, even from beyond B's reach (not "too far")
			moveTo(ctx, b, rootOf(a).CFrame * CFrame.new(0, 0, 60))
			t.expect(select(2, ctx.Ice.handlers.begin(b, block.id, 1, 2))).toBe("reserved")
			moveTo(ctx, b, rootOf(a).CFrame * CFrame.new(3, 0, 0))
			-- A in place: the sweep keeps it
			t.expect(ctx.Ice.sweep()[block.id]).toBe(nil)
			t.expect(block.reservedBy).toBe(a)
			-- 8 s without progress or a report: released, progress reset, the ring gone
			block.lastProgress = os.clock() - (ctx.Ice.RESERVE_TIMEOUT + 0.5)
			t.expect(ctx.Ice.sweep()[block.id]).toBe("idle")
			t.expect(block.reservedBy).toBe(nil)
			t.expect(block.melt).toBe(nil)
			t.expect(block.part:GetAttribute("ReservedBy")).toBe(0)
			t.expect(block.part:GetAttribute("ReservedName")).toBe("")
			t.expect(block.part:GetAttribute("Progress")).toBe(0)
			-- now B takes it, and A is the one refused
			t.expect((ctx.Ice.handlers.begin(b, block.id, faceFor(block, b), 3))).toBe(true)
			t.expect(block.reservedBy).toBe(b)
			t.expect(block.part:GetAttribute("ReservedName")).toBe(b.DisplayName)
			t.expect(select(2, ctx.Ice.handlers.begin(a, block.id, faceFor(block, a), 4))).toBe("reserved")
			t.expect((ctx.Ice.releases().idle or 0) >= 1).toBe(true)
		end)
		restore(ctx)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("ICE-06 engine (solo): a respawn and leaving the zone release it; a crack ends the block", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local ctx = setup({ p })
		local ok, err = pcall(function()
			t.expect(ctx.Ice.RESERVE_TIMEOUT).toBe(ReserveLogic.TIMEOUT)
			t.expect(ctx.Ice.HOLD_MAX).toBe(ReserveLogic.HOLD_MAX)
			local home = ctx.saved[p].cframe

			-- a respawn: the reservation was taken by the player's earlier character
			local r = blockBefore(ctx, p, 62, `qa{p.UserId}#ice06r`)
			t.expect((ctx.Ice.handlers.begin(p, r.id, faceFor(r, p), 1))).toBe(true)
			t.expect(r.body).toBe(p.Character)
			t.expect(ctx.Ice.sweep()[r.id]).toBe(nil)
			r.body = Instance.new("Model")
			t.expect(ctx.Ice.sweep()[r.id]).toBe("respawned")
			t.expect(r.reservedBy).toBe(nil)
			t.expect(r.part:GetAttribute("ReservedBy")).toBe(0)

			-- leaving the block's zone: a block in the starter zone, the player sent to the lobby
			local starter = Biomes.starter.id
			moveTo(ctx, p, HubLayout.zoneArrival(starter) * CFrame.new(0, 1, 0))
			local z = blockBefore(ctx, p, 63, `qa{p.UserId}#ice06z`)
			t.expect(ZoneLogic.areaAt(z.part.Position)).toBe(starter)
			t.expect((ctx.Ice.handlers.begin(p, z.id, faceFor(z, p), 2))).toBe(true)
			t.expect(ctx.Ice.sweep()[z.id]).toBe(nil) -- in the zone, in reach
			local zones0 = ctx.Ice.releases().zone or 0
			moveTo(ctx, p, HubLayout.CENTER_SPAWN)
			t.expect(ZoneLogic.inLobby(rootOf(p).Position)).toBe(true)
			-- the live 1 s loop may have swept already while the character moved; either way once, as "zone"
			ctx.Ice.sweep()
			t.expect(z.reservedBy).toBe(nil)
			t.expect(ctx.Ice.releases().zone).toBe(zones0 + 1)
			moveTo(ctx, p, home)

			-- a crack: the block ends; nobody can begin it and the player holds nothing
			local c = blockBefore(ctx, p, 64, `qa{p.UserId}#ice06c`)
			local face = faceFor(c, p)
			t.expect((ctx.Ice.handlers.begin(p, c.id, face, 3))).toBe(true)
			local m = c.melt
			for _, lines in m.layers do
				for _, l in lines do
					for j in l.melt do
						l.melt[j] = 1
					end
					l.open = 0
				end
			end
			TraceLogic.settle(m)
			t.expect((ctx.Ice.handlers.update(p, c.id, 1, m.layer, m.contact, nil, nil))).toBe(true)
			t.expect(c.cracked).toBe(true)
			t.expect((ctx.Ice.attemptOf(p))).toBe(nil)
			t.expect(select(2, ctx.Ice.handlers.begin(p, c.id, face, 4))).toBe("stale")
			t.expect(ctx.Ice.sweep()[c.id]).toBe(nil)
			local counts = ctx.Ice.releases()
			t.expect((counts.respawned or 0) >= 1 and (counts.zone or 0) >= 1).toBe(true)
		end)
		restore(ctx)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("ICE-06 review engine (solo): a block removed while held; one failing block spares the sweep", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local ctx = setup({ p })
		local broken, savedPart = nil, nil
		local ok, err = pcall(function()
			-- removed while held: no attempt is left, the id is stale, the sweep passes over it
			local r = blockBefore(ctx, p, 65, `qa{p.UserId}#ice06rm`)
			local face = faceFor(r, p)
			t.expect((ctx.Ice.handlers.begin(p, r.id, face, 1))).toBe(true)
			t.expect(ctx.Ice.inFocus(p)).toBe(true)
			ctx.Ice.remove(r)
			t.expect(ctx.Ice.get(r.id)).toBe(nil)
			t.expect((ctx.Ice.attemptOf(p))).toBe(nil)
			t.expect(ctx.Ice.inFocus(p)).toBe(false)
			t.expect(select(2, ctx.Ice.handlers.begin(p, r.id, face, 2))).toBe("stale")
			t.expect(select(2, ctx.Ice.handlers.update(p, r.id, 1, 1, 0.1, { 0, 0, -1 }, 0))).toBe("stale")
			t.expect(ctx.Ice.sweep()[r.id]).toBe(nil)

			-- medium 1: a block whose sweep step errors (here its part is gone from the record) is warned and
			-- skipped; the idle reservation on another block is still released in the same sweep
			local a = blockBefore(ctx, p, 66, `qa{p.UserId}#ice06ok`)
			t.expect((ctx.Ice.handlers.begin(p, a.id, faceFor(a, p), 3))).toBe(true)
			broken = blockBefore(ctx, p, 67, `qa{p.UserId}#ice06bad`)
			savedPart = broken.part
			broken.reservedBy = p -- a holder makes the sweep read the block's part
			broken.part = nil
			a.lastProgress = os.clock() - (ctx.Ice.RESERVE_TIMEOUT + 0.5)
			local out = ctx.Ice.sweep()
			t.expect(out[a.id]).toBe("idle")
			t.expect(a.reservedBy).toBe(nil)
			t.expect(out[broken.id]).toBe(nil)
			broken.part = savedPart
			broken.reservedBy = nil
		end)
		if broken and broken.part == nil then
			broken.part = savedPart
			broken.reservedBy = nil
		end
		restore(ctx)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("ICE-06 review engine (solo): leaving mid-trace releases 'left' and clears sight on every block", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		-- Ice.playerLeft is the PlayerRemoving handler: it removes the player's own blocks and wipes their
		-- work on shared blocks, so it runs only on a tester who has neither (nothing of theirs is lost)
		local Ice = require(ServerScriptService.Server.Systems.Ice) :: any
		for _, b in Ice.all() do
			if b.owner == p or (b.share and b.share.work[p] ~= nil) then
				t.skip("the QA player owns a block or has shared work now (a leave would drop it)")
			end
		end
		local ctx = setup({ p })
		local ok, err = pcall(function()
			local m = blockBefore(ctx, p, 68, `qa{p.UserId}#ice06left`)
			local other = blockBefore(ctx, p, 69, `qa{p.UserId}#ice06sight`)
			t.expect((ctx.Ice.handlers.begin(p, m.id, faceFor(m, p), 1))).toBe(true)
			-- mid-trace: a taken report (no samples: the player is in focus)
			t.expect((ctx.Ice.handlers.update(p, m.id, 1, 1, 0.1, nil, 0))).toBe(true)
			-- the held block's sight entry, seeded (Codex audit 2026-12-09 L2, Studio batch B1 F2): begin's
			-- check wrote one, then taking the reservation cleared the cache (audit A4), and a report without
			-- samples checks no sight, so the leave below had nothing to clear
			m.sight[p] = { at = os.clock(), ok = true, char = p.Character }
			-- a sight entry on a block the player does not hold (a begin refused after the sight check)
			other.sight[p] = { at = os.clock(), ok = true, char = p.Character }
			local lefts = ctx.Ice.releases().left or 0
			ctx.Ice.playerLeft(p)
			t.expect(m.reservedBy).toBe(nil)
			t.expect(m.melt).toBe(nil)
			t.expect(m.part:GetAttribute("ReservedBy")).toBe(0)
			t.expect(ctx.Ice.releases().left).toBe(lefts + 1)
			t.expect(m.sight[p]).toBe(nil)
			t.expect(other.sight[p]).toBe(nil)
			t.expect(ctx.Ice.inFocus(p)).toBe(false)
			t.expect(next(ctx.Ice.traceRejects(p))).toBe(nil)
		end)
		restore(ctx)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("ICE-06 review engine (solo): a Core Ice tracer who respawns or goes idle leaves the block", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local ctx = setup({ p })
		local ok, err = pcall(function()
			local c = coreBefore(ctx, p, 70, `qa{p.UserId}#ice06core`)
			t.expect((ctx.Ice.handlers.begin(p, c.id, faceFor(c, p), 1))).toBe(true)
			t.expect(c.reservedBy).toBe(nil) -- Core Ice has no reserver
			local cur = c.helpers[p]
			t.expect(cur ~= nil).toBe(true)
			t.expect(cur.body).toBe(p.Character)
			-- in place: the sweep keeps the tracer
			ctx.Ice.sweep()
			t.expect(c.helpers[p]).toBe(cur)
			-- low 4: a new character (a respawn) drops the tracer at the next sweep, as it releases a holder
			local drops = ctx.Ice.helperDrops().respawned or 0
			cur.body = Instance.new("Model")
			ctx.Ice.sweep()
			t.expect(c.helpers[p]).toBe(nil)
			t.expect(c.sight[p]).toBe(nil)
			t.expect(ctx.Ice.helperDrops().respawned).toBe(drops + 1)
			t.expect(string.find(c.part:GetAttribute("HelperIds") :: string, `,{p.UserId},`, 1, true)).toBe(nil)
			-- back in, then RESERVE_TIMEOUT with no report: dropped as before (rev 93), counted "idle"
			t.expect((ctx.Ice.handlers.begin(p, c.id, faceFor(c, p), 2))).toBe(true)
			local idle = ctx.Ice.helperDrops().idle or 0
			c.helpers[p].reportAt = os.clock() - (ctx.Ice.RESERVE_TIMEOUT + 0.5)
			ctx.Ice.sweep()
			t.expect(c.helpers[p]).toBe(nil)
			t.expect(ctx.Ice.helperDrops().idle).toBe(idle + 1)
		end)
		restore(ctx)
		if not ok then
			error(err, 0)
		end
	end)

	-- Kills and reloads the QA character: keep it the last test of this spec.
	t.test("ICE-06 review engine (solo): death (Health 0) releases the reservation at the next sweep", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local ctx = setup({ p })
		local ok, err = pcall(function()
			local d = blockBefore(ctx, p, 71, `qa{p.UserId}#ice06dead`)
			t.expect((ctx.Ice.handlers.begin(p, d.id, faceFor(d, p), 1))).toBe(true)
			t.expect(ctx.Ice.sweep()[d.id]).toBe(nil)
			local humanoid = (p.Character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
			local deaths = ctx.Ice.releases().died or 0
			humanoid.Health = 0
			-- the live 1 s loop may sweep first; either way it is released once, as "died"
			ctx.Ice.sweep()
			t.expect(d.reservedBy).toBe(nil)
			t.expect(d.melt).toBe(nil)
			t.expect(ctx.Ice.releases().died).toBe(deaths + 1)
		end)
		-- a fresh character before restore() moves it home
		if p.Parent == game:GetService("Players") then
			p:LoadCharacter()
		end
		restore(ctx)
		if not ok then
			error(err, 0)
		end
	end)
end
