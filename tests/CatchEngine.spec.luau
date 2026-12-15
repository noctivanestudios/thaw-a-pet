--!strict
-- CAT-01 / ICE-04 engine checks (live server, Play with a player; run through QA runTests).
-- CAT-01-AC4: a caught-free prize that re-freezes and expires, a prize whose owner is gone and a
-- pet caught with a full collection each end discarded, none granted twice. ICE-04-AC2: a zone
-- crack grants nothing yet and starts a runner; ICE-04-AC3: a full collection refuses the crack
-- before consuming and the block stays. CAT-01-AC5: a 40-stud server move and a locked zone fail
-- the movement check; 3 failures in 5 s return the character. CAT-04-AC3 (rev 112; was CAT-03's 10
-- runners under 1 ms): 16 runners of every escape style steered with the server's raycast probe on the
-- built zone 1 cost a median under 1.6 ms per tick (p95 printed) and never end a tick inside a part a
-- player collides with; Vaulters ask the live hurdle and never land inside a part; a Vaulter jumps a
-- test fence and block on zone 1 and refuses a tall wall. Rev 86: low snow
-- drifts are the runners' floor, not their eyes, and never a re-freeze floor. Rev 162b: a fresh runner
-- stands through its block's break and the beat before it runs (Config/Breakout).

local QaTarget = require(script.Parent.QaTarget) :: any
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local Economy = require(Shared.Config.Economy) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local CatchLogic = require(Shared.Logic.CatchLogic) :: any
local UiText = require(Shared.Config.UiText) :: any
local Archetypes = require(Shared.Config.Archetypes) :: any
local Breakout = require(Shared.Config.Breakout) :: any
-- rev 162b: a fresh runner stands this long before its ring and clocks run (the longest class's breakout),
-- so a wait for a re-freeze or a catch right after a crack allows it
local HOLD = Breakout.holdSeconds(nil)

local function waitFor(cond: () -> boolean, timeout: number): boolean
	local deadline = os.clock() + timeout
	while os.clock() < deadline do
		if cond() then
			return true
		end
		task.wait(0.05)
	end
	return cond()
end

-- QA fixes 2026-12-05 (test isolation): a forced escape must clear the runner's trail too. Otherwise the
-- look-back (CatchLogic.nearOwner) still sees it beside its owner, the next tick counts it in range and
-- resets outFor, so the chase ran on after the test and re-froze into a block and a replication focus
-- about 9 s later, after the cleanup (the next run's CAT-03-AC4 counted that focus).
local function forceAway(run: any)
	run.ring = 0
	table.clear(run.trail)
	run.outFor = 999
end

-- Ends any chase or parked prize a test left (Catch.stop discards their prizes): nothing re-freezes later.
local function endChases(Catch: any, p: Player)
	Catch.stop(p, "test cleanup")
end

return function(t: any)
	t.test("CAT-01-AC4 / ICE-04-AC2/AC3 every prize ends in one terminal state", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Ice = require(Server.Systems.Ice) :: any
		local Catch = require(Server.Systems.Catch) :: any
		local Rewards = require(Server.Systems.Rewards) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local Pets = require(Server.Systems.Pets) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local profile = PlayerData.get(p)
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		t.expect(profile ~= nil and root ~= nil).toBe(true)
		local hrp = root :: BasePart
		local home = hrp.CFrame
		local cap0 = Economy.COLLECTION_CAP
		local made = {}
		PlayerData.markQA(p)
		local function petCount(): number
			return Pets.count(profile)
		end
		local ok, err = pcall(function()
			local starter = Biomes.starter
			local spot = CFrame.new(starter.origin + Vector3.new(0, 4, 0))
			hrp.CFrame = spot
			Movement.reset(p)
			local function block(tag: string, offset: Vector3): any
				local b = Ice.spawnBlock(
					starter.id,
					"qa",
					IceLogic.rollClass(starter.id, "small", Random.new(#made + 3), os.time()),
					spot * CFrame.new(offset) * CFrame.new(0, -3, 0),
					`qa{p.UserId}#cat{tag}`,
					p
				)
				table.insert(made, b)
				return b
			end

			-- ICE-04-AC2: a zone crack (mode catch) grants nothing yet and starts an owned runner
			local n0 = petCount()
			local b1 = block("a", Vector3.new(0, 0, -10))
			local ok1, why1, prize1 = Ice.crack(p, b1, nil, "catch")
			t.expect(ok1).toBe(true)
			t.expect(why1).toBe(nil)
			t.expect(petCount()).toBe(n0)
			t.expect(prize1.state).toBe("running")
			-- CAT-02 finding 1: the cracked hitbox stops colliding at once (clients drop its visual)
			t.expect(b1.part.CanCollide).toBe(false)
			t.expect(b1.part.CanQuery).toBe(false)
			t.expect(Catch.active(p)).toBe(true)
			local runner = Catch.runnerOf(p)
			t.expect(runner ~= nil and runner:GetAttribute("Owner") == p.UserId).toBe(true)
			t.expect(runner:GetAttribute("Species")).toBe(b1.roll.sp)
			-- R19: start and cancel another thaw without interrupting the chase.
			local b2 = block("b", Vector3.new(10, 0, 0))
			local FocusFrame = require(Shared.Logic.FocusFrame) :: any
			local face = FocusFrame.pickFace(b2.part.CFrame, b2.part.Size, hrp.Position)
			local ok2, why2 = Ice.handlers.begin(p, b2.id, face)
			t.expect(why2).toBe(nil)
			t.expect(ok2).toBe(true)
			t.expect(b2.reservedBy).toBe(p)
			Ice.releaseFor(p)
			t.expect(Catch.runnerOf(p)).toBe(runner)
			t.expect(prize1.state).toBe("running")
			t.expect(b2.cracked).toBe(false)

			-- given up (out of range and past CHASE_DIST) for 20 s: re-freezes into a personal Small block
			-- with the same prize
			local run = Catch.runFor(p)
			run.r.pos = hrp.Position + Vector3.new(30, 0, 0)
			run.giveUpFor = CatchLogic.REFREEZE_OUT + 1
			t.expect(waitFor(function()
				return prize1.state == "refrozen"
			end, 2 + HOLD)).toBe(true)
			local refrozen
			for _, b in Ice.all() do
				if b.prize == prize1 then
					refrozen = b
				end
			end
			t.expect(refrozen ~= nil).toBe(true)
			table.insert(made, refrozen)
			t.expect(refrozen.kind).toBe("refrozen")
			t.expect(refrozen.owner).toBe(p)
			t.expect(refrozen.thawFactor).toBe(2)
			t.expect(refrozen.roll.cls).toBe("small")
			t.expect(refrozen.roll.sp).toBe(prize1.roll.sp)
			t.expect(math.abs(refrozen.expires - os.clock() - 90) < 2).toBe(true)
			t.expect(petCount()).toBe(n0)
			-- left for 90 s: the block goes and the prize is discarded
			refrozen.expires = os.clock() - 1
			-- before the 1 s sweep removes it, the expired block already refuses a begin, progress and
			-- a crack (Codex checkpoint 2, finding 4); nothing here yields, so the sweep cannot run
			t.expect(Ice.expired(refrozen)).toBe(true)
			local okEB, whyEB = Ice.handlers.begin(p, refrozen.id)
			t.expect(okEB).toBe(false)
			t.expect(whyEB).toBe("stale")
			refrozen.reservedBy = p -- as if it had been reserved before the deadline
			local okEU, whyEU = Ice.handlers.update(p, refrozen.id, 1, 1, 0.05, { 0, 0, -1, 0, 0, 0.1 }, nil)
			t.expect(okEU).toBe(false)
			t.expect(whyEU).toBe("stale")
			t.expect(refrozen.melt).toBe(nil) -- rev 69: no melt without a reservation's TraceBegin
			local okEC, whyEC = Ice.crack(p, refrozen)
			t.expect(okEC).toBe(false)
			t.expect(whyEC).toBe("stale")
			t.expect(refrozen.cracked).toBe(false)
			t.expect(prize1.state).toBe("refrozen")
			t.expect(petCount()).toBe(n0)
			t.expect(waitFor(function()
				return prize1.state == "discarded"
			end, 2.5)).toBe(true)
			t.expect(Ice.get(refrozen.id)).toBe(nil)
			t.expect((Rewards.grant(prize1))).toBe(false)

			-- owner gone: the prize is discarded on grant, never granted
			local ghost = { Name = "ghost", UserId = -1, Parent = nil } :: any
			local prize2 = Rewards.create(ghost, b2.roll, "thaw")
			local g2, w2 = Rewards.grant(prize2)
			t.expect(g2).toBe(false)
			t.expect(w2).toBe("owner left")
			t.expect(prize2.state).toBe("discarded")
			t.expect((Rewards.grant(prize2))).toBe(false)

			-- caught with a full collection: discarded, no pet, no Coins
			local ok3, _, prize3 = Ice.crack(p, b2, nil, "catch")
			t.expect(ok3).toBe(true)
			local c0 = profile.coins
			Economy.COLLECTION_CAP = petCount()
			local run3 = Catch.runFor(p)
			-- rev 51: the server's ring rate is CatchLogic.fillRate with the zone's ring resist
			local zone3 = Biomes.get(prize3.biome or starter.id)
			t.expect(
				math.abs(
					run3.rate
						- CatchLogic.fillRate(
							prize3.roll.rarity,
							run3.archetype,
							zone3.rules.gear,
							profile.boots,
							profile.net,
							zone3.index
						)
				) < 1e-9
			).toBe(true)
			hrp.CFrame = CFrame.new(run3.r.pos + Vector3.new(0, 3, 0))
			Movement.reset(p)
			run3.ring = 0.999
			t.expect(waitFor(function()
				return prize3.state == "discarded"
			end, 2 + HOLD)).toBe(true)
			t.expect(Catch.active(p)).toBe(false)
			t.expect(petCount()).toBe(n0)
			t.expect(profile.coins).toBe(c0)

			-- ICE-04-AC3: with a full collection the crack is refused before consuming
			local b4 = block("d", Vector3.new(-8, 0, -10))
			local ok4, why4 = Ice.crack(p, b4)
			t.expect(ok4).toBe(false)
			t.expect(why4).toBe("Collection full")
			t.expect(type(UiText.reason[why4])).toBe("string") -- the toast names the reason (R6)
			t.expect(b4.cracked).toBe(false)
			t.expect(Ice.get(b4.id)).toBe(b4)
			Economy.COLLECTION_CAP = cap0

			-- An unsuccessful crack cannot displace the runner. A successful second
			-- release keeps exactly one active chase and one retry with the same roll.
			local _, _, before = Ice.crack(p, b4, nil, "catch")
			local oldRunner = Catch.runnerOf(p)
			local nextBlock = block("e", Vector3.new(0, 0, 10))
			Economy.COLLECTION_CAP = petCount()
			t.expect((Ice.crack(p, nextBlock, nil, "catch"))).toBe(false)
			t.expect(Catch.runnerOf(p)).toBe(oldRunner)
			t.expect(before.state).toBe("running")
			Economy.COLLECTION_CAP = cap0
			local okNext, _, after = Ice.crack(p, nextBlock, nil, "catch")
			t.expect(okNext).toBe(true)
			t.expect(oldRunner.Parent).toBe(nil)
			t.expect(Catch.runFor(p).prize).toBe(after)
			t.expect(after.state).toBe("running")
			local function retryFor(prize: any): any
				local found
				for _, b in Ice.all() do
					if not b.cracked and b.prize == prize then
						t.expect(found).toBe(nil)
						found = b
					end
				end
				return found
			end
			t.expect(waitFor(function()
				return retryFor(before) ~= nil
			end, 2)).toBe(true)
			local personal = retryFor(before)
			t.expect(before.state).toBe("refrozen")
			t.expect(personal.owner).toBe(p)
			t.expect(personal.thawFactor).toBe(2)
			t.expect(personal.roll.sp).toBe(before.roll.sp)
			local again, _, same = Ice.crack(p, personal)
			t.expect(again).toBe(true)
			t.expect(same).toBe(before)
			t.expect(Catch.runFor(p).prize).toBe(before)
			t.expect(waitFor(function()
				return retryFor(after) ~= nil
			end, 2)).toBe(true)
			t.expect(petCount()).toBe(n0)
			t.expect(profile.coins).toBe(c0)
		end)
		Economy.COLLECTION_CAP = cap0
		local runLeft = Catch.runFor(p)
		if runLeft then
			forceAway(runLeft) -- re-freeze (REFREEZE_MAX_OUT) and expire it below
		end
		task.wait(CatchLogic.FREEZE + 0.4) -- the ice grows, then the block stands
		endChases(Catch, p)
		for _, b in Ice.all() do
			if b.owner == p and (b.kind == "refrozen" or string.find(b.id, "#cat", 1, true)) then
				if b.prize then
					Rewards.discard(b.prize, "test cleanup")
				end
				Ice.releaseFor(p)
				Ice.remove(b)
			end
		end
		hrp.CFrame = home
		Movement.reset(p)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("a pet that gets away re-freezes on the ground: never on a player, a prop top or inside a block", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Ice = require(Server.Systems.Ice) :: any
		local Catch = require(Server.Systems.Catch) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		t.expect(root ~= nil).toBe(true)
		local hrp = root :: BasePart
		local home = hrp.CFrame
		local made = {}
		local ok, err = pcall(function()
			local starter = Biomes.starter
			hrp.CFrame = CFrame.new(starter.origin + Vector3.new(0, 4, 0))
			Movement.reset(p)
			task.wait(0.2)
			local world = workspace:FindFirstChild("World")
			local iceFolder = world and world:FindFirstChild("Ice")
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Exclude
			rp.FilterDescendantsInstances = { p.Character :: Model, iceFolder :: Instance }
			rp.RespectCanCollide = true -- what a player stands on
			-- rev 27: the walkable floor (zone ground and path), never a prop top
			local floor = Catch.floor()
			local gy = floor(hrp.Position.X, hrp.Position.Z, hrp.Position.Y + 30)
			t.expect(gy ~= nil).toBe(true)
			local groundY = gy :: number
			-- a runner over its owner's head: the block goes on the ground, not on the head
			local overHead = hrp.Position + Vector3.new(0, 3.5, 0)
			local s1 = Catch.refreezeSpot(overHead)
			t.expect(math.abs(s1.Y - groundY) < 0.5).toBe(true)
			-- another block already stands there: the new one moves aside onto free ground
			local b = Ice.spawnBlock(
				starter.id,
				"qa",
				IceLogic.rollClass(starter.id, "small", Random.new(11), os.time()),
				CFrame.new(s1),
				`qa{p.UserId}#catspot`,
				p
			)
			table.insert(made, b)
			local s2 = Catch.refreezeSpot(overHead)
			local apart = Vector3.new(s2.X - s1.X, 0, s2.Z - s1.Z).Magnitude
			t.expect(apart >= 6).toBe(true)
			t.expect(math.abs(s2.Y - s1.Y) <= CatchLogic.CLIMB).toBe(true)
			-- rev 27 (owner: "it does not freeze again, it just disappears"): a runner on or by a tall
			-- prop re-freezes on the floor beside it, never on the prop's top, within 1 stud of the
			-- floor under the runner, and the spot's ground is a Ground or Path part
			local zoneRoot = (world :: Instance):FindFirstChild("Biomes")
			local tall: Model? = nil
			for _, d in (zoneRoot :: Instance):GetDescendants() do
				if d:IsA("Model") and d:GetAttribute("PropKind") ~= nil then
					local cf, size = d:GetBoundingBox()
					local off = cf.Position - starter.origin
					if
						size.Y > 4
						and math.abs(off.X) < starter.size.X / 2 - 20
						and math.abs(off.Z) < starter.size.Y / 2 - 20
					then
						tall = d
						break
					end
				end
			end
			t.expect(tall ~= nil).toBe(true)
			local pcf, psize = (tall :: Model):GetBoundingBox()
			local onTop = pcf.Position + Vector3.new(0, psize.Y / 2, 0)
			local s3 = Catch.refreezeSpot(onTop)
			local under = floor(onTop.X, onTop.Z, onTop.Y + 3) :: number
			local here = floor(s3.X, s3.Z, s3.Y + 3)
			t.expect(here ~= nil).toBe(true)
			t.expect(math.abs(s3.Y - (here :: number)) < 0.01).toBe(true) -- stands on walkable floor
			t.expect(math.abs(s3.Y - under) <= CatchLogic.CLIMB).toBe(true)
			t.expect(s3.Y < onTop.Y - 2).toBe(true) -- not up on the prop
			local beside = Catch.refreezeSpot(Vector3.new(pcf.Position.X + psize.X / 2 + 1, under, pcf.Position.Z))
			t.expect(math.abs(beside.Y - under) <= 1).toBe(true)
			local down = workspace:Raycast(s3 + Vector3.new(0, 0.3, 0), Vector3.new(0, -2, 0), rp)
			t.expect(down ~= nil).toBe(true)
			local inst = (down :: RaycastResult).Instance
			local walk = false
			local a: Instance? = inst
			while a do
				if a.Name == "Ground" or a.Name == "Path" then
					walk = true
				end
				a = a.Parent
			end
			t.expect(walk).toBe(true)
		end)
		for _, x in made do
			if Ice.get(x.id) then
				Ice.remove(x)
			end
		end
		hrp.CFrame = home
		Movement.reset(p)
		if not ok then
			error(err, 0)
		end
	end)

	-- Codex audit 2026-12-05 N1: a re-freeze that finds no spot again and again never keeps its owner
	-- busy for good. Every search misses (the search round the pet and the zone-wide search stubbed
	-- empty; the ring held at 0 so the pet is not caught meanwhile): after REFREEZE_PARK_AFTER searches the
	-- chase ends, the prize is parked (still live, never discarded); once a spot exists its block stands
	-- with the same prize.
	t.test("audit N1 a re-freeze with no spot parks the prize, frees the owner and stands it later", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Ice = require(Server.Systems.Ice) :: any
		local Catch = require(Server.Systems.Catch) :: any
		local Rewards = require(Server.Systems.Rewards) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		t.expect(root ~= nil and PlayerData.get(p) ~= nil).toBe(true)
		local hrp = root :: BasePart
		local home = hrp.CFrame
		local zoneSpot, refreezeSpot = Catch.zoneSpot, Catch.refreezeSpot
		local made = {}
		PlayerData.markQA(p)
		local prize: any = nil
		local ok, err = pcall(function()
			local starter = Biomes.starter
			local spot = CFrame.new(starter.origin + Vector3.new(0, 4, 0))
			hrp.CFrame = spot
			Movement.reset(p)
			local b = Ice.spawnBlock(
				starter.id,
				"qa",
				IceLogic.rollClass(starter.id, "small", Random.new(29), os.time()),
				spot * CFrame.new(0, 0, -10) * CFrame.new(0, -3, 0),
				`qa{p.UserId}#catpark`,
				p
			)
			table.insert(made, b)
			local okC, whyC, pz = Ice.crack(p, b, nil, "catch")
			t.expect(`crack {okC} {whyC}`).toBe("crack true nil")
			prize = pz
			local run = Catch.runFor(p)
			t.expect(`run {run ~= nil}`).toBe("run true")
			-- nowhere to stand: neither round the pet nor anywhere in the zone
			Catch.zoneSpot = function(): CFrame?
				return nil
			end
			Catch.refreezeSpot = function(): (Vector3?, CFrame?)
				return nil, nil
			end
			-- the re-freeze is due every tick (the give-up clock past its limit) and the ring never fills
			local freed = waitFor(function()
				if Catch.active(p) then
					run.ring = 0
					run.giveUpFor = CatchLogic.REFREEZE_OUT + 1
				end
				return not Catch.active(p)
			end, CatchLogic.REFREEZE_PARK_AFTER * 1.5 + 6)
			t.expect(`freed {freed} after {run.fails} searches`).toBe(`freed true after {run.fails} searches`)
			t.expect(`fails >= park {run.fails >= CatchLogic.REFREEZE_PARK_AFTER}`).toBe("fails >= park true")
			t.expect(prize.state).toBe("running") -- parked: live, neither discarded nor granted
			t.expect(`parked {table.find(Catch.parkedOf(p), prize) ~= nil}`).toBe("parked true")
			-- the owner can chase another pet after a natural refreeze
			local b2 = Ice.spawnBlock(
				starter.id,
				"qa",
				IceLogic.rollClass(starter.id, "small", Random.new(31), os.time()),
				spot * CFrame.new(8, 0, -10) * CFrame.new(0, -3, 0),
				`qa{p.UserId}#catpark2`,
				p
			)
			table.insert(made, b2)
			local ok2, why2 = Ice.crack(p, b2, nil, "catch")
			t.expect(`second crack {ok2} {why2}`).toBe("second crack true nil")
			local run2 = Catch.runFor(p)
			if run2 then
				forceAway(run2) -- re-freezes on its own; the cleanup removes its block
			end
			-- a place exists again: the parked prize's block stands, owned, with the same prize
			Catch.zoneSpot, Catch.refreezeSpot = zoneSpot, refreezeSpot
			local stoodUp = waitFor(function()
				return prize.state == "refrozen"
			end, 6)
			t.expect(`stood {stoodUp} {prize.state}`).toBe("stood true refrozen")
			local stood = nil
			for _, x in Ice.all() do
				if x.prize == prize then
					stood = x
				end
			end
			t.expect(`block {stood ~= nil and stood.owner == p and stood.kind == "refrozen"}`).toBe("block true")
			table.insert(made, stood)
			t.expect(#Catch.parkedOf(p)).toBe(0)
		end)
		Catch.zoneSpot, Catch.refreezeSpot = zoneSpot, refreezeSpot
		task.wait(CatchLogic.FREEZE + 0.4) -- a second runner still freezing stands first
		endChases(Catch, p)
		if prize then
			Rewards.discard(prize, "test cleanup")
		end
		for _, x in Ice.all() do
			if x.owner == p and (x.kind == "refrozen" or string.find(x.id, "#catpark", 1, true)) then
				if x.prize then
					Rewards.discard(x.prize, "test cleanup")
				end
				Ice.remove(x)
			end
		end
		for _, x in made do
			if Ice.get(x.id) then
				Ice.remove(x)
			end
		end
		Ice.releaseFor(p)
		hrp.CFrame = home
		Movement.reset(p)
		if not ok then
			error(err, 0)
		end
	end)

	-- Codex audit 2026-12-05 C3: the recheck when the ice has grown misses like a search. Every search
	-- finds a spot (Catch.refreezeSpot stubbed to the pet's own spot) and every recheck finds it taken
	-- (Catch.recheckSpot stubbed empty): the ice grows and melts REFREEZE_PARK_AFTER times, then the chase
	-- ends and the prize is parked (live, never discarded), as after the same number of search misses
	-- (audit N1 test); once a spot exists its block stands with the same prize. Before the fix the
	-- runner ran on after the fourth recheck miss and kept its owner busy.
	t.test("audit C3 a re-freeze spot taken at every recheck parks the prize like a missed search", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Ice = require(Server.Systems.Ice) :: any
		local Catch = require(Server.Systems.Catch) :: any
		local Rewards = require(Server.Systems.Rewards) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		t.expect(root ~= nil and PlayerData.get(p) ~= nil).toBe(true)
		local hrp = root :: BasePart
		local home = hrp.CFrame
		local refreezeSpot, recheckSpot = Catch.refreezeSpot, Catch.recheckSpot
		local made = {}
		PlayerData.markQA(p)
		local prize: any = nil
		local ok, err = pcall(function()
			local starter = Biomes.starter
			local spot = CFrame.new(starter.origin + Vector3.new(0, 4, 0))
			hrp.CFrame = spot
			Movement.reset(p)
			local b = Ice.spawnBlock(
				starter.id,
				"qa",
				IceLogic.rollClass(starter.id, "small", Random.new(37), os.time()),
				spot * CFrame.new(0, 0, -10) * CFrame.new(0, -3, 0),
				`qa{p.UserId}#catlate`,
				p
			)
			table.insert(made, b)
			local okC, whyC, pz = Ice.crack(p, b, nil, "catch")
			t.expect(`crack {okC} {whyC}`).toBe("crack true nil")
			prize = pz
			local run = Catch.runFor(p)
			t.expect(`run {run ~= nil}`).toBe("run true")
			local searches, rechecks = 0, 0
			Catch.refreezeSpot = function(at: Vector3): (Vector3?, CFrame?)
				searches += 1
				return at, CFrame.new(at)
			end
			Catch.recheckSpot = function(): CFrame?
				rechecks += 1
				return nil
			end
			-- the re-freeze is due every tick and the ring never fills
			local limit = CatchLogic.REFREEZE_PARK_AFTER
			local freed = waitFor(function()
				if Catch.active(p) then
					run.ring = 0
					run.giveUpFor = CatchLogic.REFREEZE_OUT + 1
				end
				return not Catch.active(p)
			end, limit * (CatchLogic.REFREEZE_RETRY + CatchLogic.FREEZE) * 1.5 + 6)
			t.expect(`freed {freed}`).toBe("freed true")
			t.expect(`searches {searches} rechecks {rechecks} fails {run.fails}`)
				.toBe(`searches {limit} rechecks {limit} fails {limit}`)
			t.expect(prize.state).toBe("running") -- parked: live, neither discarded nor granted
			t.expect(`parked {table.find(Catch.parkedOf(p), prize) ~= nil}`).toBe("parked true")
			t.expect(`runner gone {run.part.Parent == nil}`).toBe("runner gone true")
			-- a place exists again: the parked prize's block stands, owned, with the same prize
			Catch.refreezeSpot, Catch.recheckSpot = refreezeSpot, recheckSpot
			local stoodUp = waitFor(function()
				return prize.state == "refrozen"
			end, CatchLogic.PARK_RETRY + 4)
			t.expect(`stood {stoodUp} {prize.state}`).toBe("stood true refrozen")
			local stood = nil
			for _, x in Ice.all() do
				if x.prize == prize then
					stood = x
				end
			end
			t.expect(`block {stood ~= nil and stood.owner == p and stood.kind == "refrozen"}`).toBe("block true")
			table.insert(made, stood)
			t.expect(#Catch.parkedOf(p)).toBe(0)
		end)
		Catch.refreezeSpot, Catch.recheckSpot = refreezeSpot, recheckSpot
		if prize then
			Rewards.discard(prize, "test cleanup")
		end
		for _, x in Ice.all() do
			if x.owner == p and (x.kind == "refrozen" or string.find(x.id, "#catlate", 1, true)) then
				if x.prize then
					Rewards.discard(x.prize, "test cleanup")
				end
				Ice.remove(x)
			end
		end
		for _, x in made do
			if Ice.get(x.id) then
				Ice.remove(x)
			end
		end
		Ice.releaseFor(p)
		hrp.CFrame = home
		Movement.reset(p)
		if not ok then
			error(err, 0)
		end
	end)

	t.test("CAT-01-AC5 a server teleport and a locked zone fail the movement check", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Movement = require(Server.Systems.Movement) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local profile = PlayerData.get(p)
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		t.expect(profile ~= nil and root ~= nil).toBe(true)
		local hrp = root :: BasePart
		local home = hrp.CFrame
		local locked = Biomes.list[#Biomes.list]
		local had = profile.zones[locked.id]
		local ok, err = pcall(function()
			local start = CFrame.new(Biomes.starter.origin + Vector3.new(0, 4, 0))
			hrp.CFrame = start
			Movement.reset(p)
			t.expect((Movement.check(p))).toBe(true)
			-- teleport tick: more than a full movement budget in one go (rev 40: the budget is
			-- 1.5 s of walking x 1.3 + 4 studs, 35 studs at walk speed 16; was a flat 40)
			local MoveLogic = require(Shared.Logic.MoveLogic) :: any
			local jump = MoveLogic.cap(Movement.walkSpeed(p)) + 5
			hrp.CFrame = start * CFrame.new(jump, 0, 0)
			t.expect((Movement.check(p))).toBe(false)
			hrp.CFrame = start
			Movement.reset(p)
			-- a locked zone: every check fails; the third within 5 s returns the character
			profile.zones[locked.id] = nil
			t.expect(Movement.allowedAt(p, locked.origin)).toBe(false)
			hrp.CFrame = CFrame.new(locked.origin + Vector3.new(0, 4, 0))
			t.expect(Movement.check(p)).toBe(false)
			t.expect(Movement.check(p)).toBe(false)
			t.expect(Movement.check(p)).toBe(false)
			local back = (hrp.Position - start.Position) * Vector3.new(1, 0, 1)
			t.expect(back.Magnitude < 1).toBe(true)
		end)
		profile.zones[locked.id] = had
		hrp.CFrame = home
		Movement.reset(p)
		if not ok then
			error(err, 0)
		end
	end)
	-- CAT-04-AC3 (rev 112: 16 players a server, one runner each; also the steering half of CAT-03-AC2).
	-- 16 runners of every escape style (AC3_MIX: 4 Vaulters, 4 Zigzaggers, 4 Blinkers and the plain
	-- styles) on the built zone 1, steered as Systems/Catch steers a live runner each tick: the sight
	-- params built for the tick (Catch.probe and Catch.hurdle build them, twice where the live tick builds
	-- them once), the knee probe, the runner floor, the Vaulters' live hurdle, the other players within 30
	-- studs, the zone's speed cap, chase space and trick rate; each owner walks at its runner at 16 studs/s.
	-- One tick per frame, as the live loop runs. Measured: os.clock round the steering pass of all 16 (the
	-- checks and the owners' walk after it are not timed), over AC3_WINDOW ticks after AC3_WARM warm-up
	-- ticks (the first ticks pay lazy setup: the cached params, the drift list). Median under 1.6 ms (0.1 ms
	-- a runner); p95, max and the cost per style are printed. Every tick: no runner's body (mid-vault: on
	-- its arc) stands in a part players collide with, none climbs a prop (rev 27), no vault lands in one
	-- (rev 73); the Zigzaggers and Blinkers start their tricks (the Vaulter's jumps are the next test).
	-- Not here: a live tick's attribute writes and ring (Catch.tickCost with 16 live runners, the other
	-- half of CAT-03-AC2, needs 16 players). The offline mirror: lune run tools/sim/catch_sim.luau --perf16.
	local AC3_MIX = { -- keep in step with tools/sim/catch_sim.luau --perf16
		"jumper",
		"trickster",
		"phantom",
		"runner",
		"jumper",
		"trickster",
		"phantom",
		"heavy",
		"jumper",
		"trickster",
		"phantom",
		"runner",
		"jumper",
		"trickster",
		"phantom",
		"flyer",
	}
	local AC3_WARM, AC3_WINDOW, AC3_BUDGET_MS = 10, 60, 1.6
	local OTHERS_RANGE = 30 -- Systems/Catch othersNear
	t.test(
		"CAT-04-AC3 16 runners of every escape style steered by raycasts on zone 1: median < 1.6 ms per tick, never inside a part",
		function()
			local p = QaTarget.player()
			if not RunService:IsRunning() or not p then
				t.skip("needs Play with a player")
			end
			local Catch = require(ServerScriptService.Server.Systems.Catch) :: any
			local starter = Biomes.starter
			local ignore: { Instance } = {}
			for _, pl in Players:GetPlayers() do
				if pl.Character then
					table.insert(ignore, pl.Character)
				end
			end
			local worldFolder = Workspace:FindFirstChild("World")
			local runnersFolder = worldFolder and worldFolder:FindFirstChild("Runners")
			if runnersFolder then
				table.insert(ignore, runnersFolder)
			end
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Exclude
			rp.FilterDescendantsInstances = ignore
			rp.RespectCanCollide = true
			local op = OverlapParams.new()
			op.FilterType = Enum.RaycastFilterType.Exclude
			op.FilterDescendantsInstances = ignore
			op.RespectCanCollide = true
			-- the first part players collide with in a runner's body at `at` (its feet), or nil
			local function hitAt(at: Vector3): BasePart?
				local parts = Workspace:GetPartBoundsInBox(
					CFrame.new(at + Vector3.new(0, 1.5, 0)),
					Vector3.new(0.4, 0.4, 0.4),
					op
				)
				return parts[1]
			end
			local function ground(x: number, y: number, z: number): Vector3?
				local hit = Workspace:Raycast(Vector3.new(x, y, z), Vector3.new(0, -120, 0), rp)
				return if hit then hit.Position else nil
			end
			local floor = Catch.floor()
			local rng = Random.new(31)
			local half = Vector2.new(starter.size.X / 2 - 24, starter.size.Y / 2 - 24)
			local runners: { any }, worlds: { any } = {}, {}
			local tries = 0
			while #runners < #AC3_MIX and tries < 2000 do
				tries += 1
				local x = starter.origin.X + rng:NextNumber(-half.X, half.X)
				local z = starter.origin.Z + rng:NextNumber(-half.Y, half.Y)
				local at = ground(x, starter.origin.Y + 60, z)
				-- open ground (not a canopy, a rock top or inside a prop)
				if at and at.Y < starter.origin.Y + 2 and not hitAt(at) then
					local c, h = CatchLogic.bounds(at, starter.origin, starter.size)
					table.insert(runners, CatchLogic.newRunner(at, Vector3.new(0, 0, 1)))
					table.insert(worlds, {
						owner = at + Vector3.new(6, 0, 6),
						others = {},
						home = at,
						boundsCentre = c,
						boundsHalf = h,
						-- the zone-1 world Systems/Catch gives a live runner (release)
						speedMult = CatchLogic.zoneSpeed(starter.index),
						maxSpeed = CatchLogic.speedCap(starter.rules.gear),
						space = CatchLogic.chaseSpace(starter.index),
						trickRate = starter.rules.trickRate,
						slick = Catch.slickFor(starter.id),
						probe = nil,
						floor = floor,
						floorY = floor(at.X, at.Z, at.Y + 1) or at.Y,
						hurdle = nil,
					})
				end
			end
			t.expect(#runners).toBe(#AC3_MIX)
			-- the Vaulters' hurdle: the tick's live one, counted (a Vaulter asks it only facing a hurdle)
			local liveHurdle: any = nil
			local hurdleCalls = 0
			local function hurdle(...: any): ...any
				hurdleCalls += 1
				return liveHurdle(...)
			end
			for i, w in worlds do
				if CatchLogic.TUNING[AC3_MIX[i]].vaultEvery then
					w.hurdle = hurdle
				end
			end
			local samples: { number } = {}
			local styleMs: { [string]: number } = {}
			local starts: { [string]: number } = {}
			local inside, high, badLand = 0, 0, 0
			local firstBad: string? = nil
			for k = 1, AC3_WARM + AC3_WINDOW do
				local measured = k > AC3_WARM
				local t0 = os.clock()
				local probe = Catch.probe()
				liveHurdle = Catch.hurdle()
				for i, r in runners do
					local w = worlds[i]
					local others = {}
					for j, o in worlds do
						if j ~= i and (o.owner - r.pos).Magnitude < OTHERS_RANGE then
							table.insert(others, o.owner)
						end
					end
					w.others = others
					w.probe = probe
					local s0 = os.clock()
					CatchLogic.steer(r, AC3_MIX[i], w, CatchLogic.TICK, rng)
					if measured then
						styleMs[AC3_MIX[i]] = (styleMs[AC3_MIX[i]] or 0) + (os.clock() - s0) * 1000
					end
				end
				local ms = (os.clock() - t0) * 1000
				if measured then
					table.insert(samples, ms)
				end
				-- the checks, then the owners' walk (not timed)
				for i, r in runners do
					local w = worlds[i]
					if r.started then
						starts[r.started] = (starts[r.started] or 0) + 1
					end
					if r.started == "vault" and r.act and hitAt(r.act.to) then
						badLand += 1 -- rev 73: a vault never lands in a part players collide with
					end
					-- rev 27: on walkable ground, never up a prop, a rock or a block
					if r.pos.Y > w.floorY + CatchLogic.CLIMB + 1e-3 then
						high += 1
					end
					-- its body where it is drawn: mid-vault on its arc over what it jumps
					local hit = hitAt(r.pos + Vector3.new(0, r.hop or 0, 0))
					if hit then
						inside += 1
						firstBad = firstBad or `tick {k} runner {i} {AC3_MIX[i]} at {r.pos} in {hit:GetFullName()}`
					end
					local to = Vector3.new(r.pos.X - w.owner.X, 0, r.pos.Z - w.owner.Z)
					if to.Magnitude > 1 then
						w.owner += to.Unit * math.min(1.6, to.Magnitude - 1) -- the owner walks at 16
					end
				end
				RunService.Heartbeat:Wait()
			end
			local sorted = table.clone(samples)
			table.sort(sorted)
			local function pct(q: number): number
				return sorted[math.clamp(math.ceil(q * #sorted), 1, #sorted)]
			end
			local sum = 0
			for _, v in samples do
				sum += v
			end
			local median, p95 = pct(0.5), pct(0.95)
			local perStyle: { string } = {}
			for _, a in Archetypes.list do
				local n = 0
				for _, id in AC3_MIX do
					if id == a.id then
						n += 1
					end
				end
				if n > 0 then
					table.insert(perStyle, string.format("%s %.3f", a.style, (styleMs[a.id] or 0) / (n * AC3_WINDOW)))
				end
			end
			print(
				string.format(
					"[CAT-04-AC3] 16 runners with raycasts over %d ticks (%d warm-up): median %.3f ms, p95 %.3f ms, max %.3f ms, mean %.3f ms per tick (budget %.1f); per runner by style (ms): %s; in all %d ticks: tricks vault %d, zig %d, blink %d, burst %d, hurdle looks %d",
					AC3_WINDOW,
					AC3_WARM,
					median,
					p95,
					sorted[#sorted],
					sum / #samples,
					AC3_BUDGET_MS,
					table.concat(perStyle, ", "),
					AC3_WARM + AC3_WINDOW,
					starts.vault or 0,
					starts.zig or 0,
					starts.blink or 0,
					starts.burst or 0,
					hurdleCalls
				)
			)
			if firstBad then
				print(`[CAT-04-AC3] first runner inside a part: {firstBad}`)
			end
			if median >= AC3_BUDGET_MS then
				error(`median {median} ms per tick for 16 runners (budget {AC3_BUDGET_MS} ms; p95 {p95} ms)`)
			end
			t.expect(inside).toBe(0)
			t.expect(high).toBe(0)
			t.expect(badLand).toBe(0)
			t.expect(`zigzags and blinks started: {(starts.zig or 0) > 0 and (starts.blink or 0) > 0}`)
				.toBe("zigzags and blinks started: true")
		end
	)

	t.test("CAT-04-AC3 a Vaulter jumps a fence and a block on zone 1 with raycasts, never a tall wall", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Catch = require(ServerScriptService.Server.Systems.Catch) :: any
		local starter = Biomes.starter
		local floor = Catch.floor()
		local probe = Catch.probe()
		-- an open stretch of zone 1 ground, 30 studs long and 8 wide
		local rng = Random.new(73)
		local start: Vector3? = nil
		for _ = 1, 400 do
			local x = starter.origin.X + rng:NextNumber(-starter.size.X / 2 + 30, starter.size.X / 2 - 30)
			local z = starter.origin.Z + rng:NextNumber(-starter.size.Y / 2 + 40, starter.size.Y / 2 - 40)
			local y = floor(x, z, starter.origin.Y + 2 + CatchLogic.CLIMB)
			if y and math.abs(y - starter.origin.Y) < 1 then
				local at = Vector3.new(x, y, z)
				local clear = true
				for _, dx in { -4, 0, 4 } do
					if (probe(at + Vector3.new(dx, 0, -8), Vector3.new(0, 0, 1), 30)) < 30 then
						clear = false
					end
				end
				if clear then
					start = at
					break
				end
			end
		end
		if not start then
			error("no open 30-stud stretch on zone 1")
		end
		local at = start :: Vector3
		local folder = Instance.new("Folder")
		folder.Name = "Rev73VaultTest"
		folder.Parent = Workspace
		local cases = {
			{ name = "fence", size = Vector3.new(16, 3, 0.6), vault = true },
			{ name = "block", size = Vector3.new(5, 4.5, 4), vault = true },
			{ name = "tall wall", size = Vector3.new(60, 10, 1), vault = false },
		}
		local ok, err = pcall(function()
			for _, case in cases do
				folder:ClearAllChildren()
				local part = Instance.new("Part")
				part.Anchored = true
				part.Size = case.size
				part.CFrame = CFrame.new(at + Vector3.new(0, case.size.Y / 2, 6))
				part.Parent = folder
				local r = CatchLogic.newRunner(at, Vector3.new(0, 0, 1))
				r.speed = 14
				local c, h = CatchLogic.bounds(at, starter.origin, starter.size)
				local w = {
					owner = at - Vector3.new(0, 0, 6),
					others = {},
					home = at,
					boundsCentre = c,
					boundsHalf = h,
					speedMult = 1,
					maxSpeed = CatchLogic.speedCap(starter.rules.gear),
					probe = Catch.probe(),
					floor = floor,
					floorY = at.Y,
					hurdle = Catch.hurdle(),
				}
				local srng = Random.new(5)
				local vaulted: any = nil
				for _ = 1, if case.vault then 40 else 15 do
					w.owner = r.pos - Vector3.new(0, 0, 6)
					CatchLogic.steer(r, "jumper", w, 0.1, srng)
					if r.started == "vault" then
						vaulted = r.act
						break
					end
				end
				if case.vault then
					if not vaulted then
						error(`{case.name}: no vault`)
					end
					-- it lands past the far side with a body's room, on an arc that clears the top
					local near, far = at.Z + 6 - case.size.Z / 2, at.Z + 6 + case.size.Z / 2
					t.expect(vaulted.to.Z >= far + CatchLogic.BODY - 1e-3).toBe(true)
					t.expect(vaulted.height <= CatchLogic.VAULT_DRAWN_MAX + 1e-6).toBe(true)
					local land = (vaulted.to - vaulted.from).Magnitude
					for _, d in { near, far } do
						local k = math.clamp((d - vaulted.from.Z) / land, 0, 1)
						local arc = vaulted.from.Y + vaulted.height * 4 * k * (1 - k)
						t.expect(arc >= at.Y + case.size.Y + CatchLogic.VAULT_CLEAR - 0.2).toBe(true)
					end
				else
					t.expect(vaulted).toBe(nil)
				end
			end
		end)
		folder:Destroy()
		if not ok then
			error(err, 0)
		end
	end)

	-- Spec rev 86 (Studio gate 2026-12-05): low snow drifts are ground runners step over. On the built
	-- world every drift is runner ground: the knee-high eyes pass through it, the runner floor stands
	-- on its crest, and the re-freeze ground under it is the Ground or Path below (never the drift).
	t.test("rev 86 drifts on the built world: runners' floor, not their eyes, not a re-freeze floor", function()
		if not RunService:IsRunning() then
			t.skip("needs Play (the built world and Systems/Catch)")
		end
		local Catch = require(ServerScriptService.Server.Systems.Catch) :: any
		local list = Catch.runnerGround()
		local inList: { [Instance]: boolean } = {}
		for _, m in list do
			inList[m] = true
		end
		local drifts = 0
		local biomes = Workspace:WaitForChild("World"):WaitForChild("Biomes")
		for _, d in biomes:GetDescendants() do
			if d:IsA("Model") and d:GetAttribute("PropKind") == "Drift" then
				drifts += 1
				t.expect(inList[d]).toBe(true)
			end
		end
		t.expect(drifts > 0).toBe(true)
		t.expect(#list).toBe(drifts)
		-- one drift: its crest (the layer with the highest top; V45 2026-12-09: stepped snow layers) is
		-- floor; the eyes see past it
		local probe, floor, ground = Catch.probe(), Catch.floor(), Catch.ground()
		local crest: BasePart? = nil
		for _, p in list[1]:GetDescendants() do
			if p:IsA("BasePart") then
				if
					not crest
					or p.Position.Y + p.Size.Y / 2 > (crest :: BasePart).Position.Y + (crest :: BasePart).Size.Y / 2
				then
					crest = p
				end
			end
		end
		local w = crest :: BasePart
		-- just behind the crest line, on the windward slope's top (+Z is the tall back face)
		local top = w.CFrame * Vector3.new(0, w.Size.Y / 2 - 0.05, w.Size.Z / 2 - 0.1)
		local fy = floor(top.X, top.Z, top.Y + 10)
		local gy = ground(top.X, top.Z, top.Y + 10)
		t.expect(fy ~= nil and gy ~= nil).toBe(true)
		t.expect((fy :: number) > (gy :: number) + 0.5).toBe(true) -- stands on the drift ...
		t.expect((fy :: number) <= (gy :: number) + CatchLogic.CLIMB).toBe(true) -- ... under CLIMB
		-- the eyes from the ground beside it, through the drift: they do not stop at the snow
		local side = w.CFrame.LookVector * -1
		local from = Vector3.new(top.X, gy :: number, top.Z) - Vector3.new(side.X, 0, side.Z).Unit * 4
		local free = probe(from, Vector3.new(side.X, 0, side.Z).Unit, 4)
		t.expect(free >= 3.9).toBe(true)
	end)

	-- Studio G4 D1 (2026-12-10): a sparrow that ran into the Radiant Scar's crater stood on the zone base under
	-- the ground cut (y -4.6), 2.4-6.5 studs under the bank and slopes, and its owner on the rim could not catch
	-- it (2 of 5 chases). That layer is UnderCut now: the live floor and re-freeze ground read nothing over the
	-- bank and the pool, the snow beside the berm is still floor, and a runner, a Vaulter and a Blinker pushed
	-- at the low lip from outside never stand in the pit. Before the fix floor() returned -4.6 there.
	t.test("G4 D1 the Radiant Scar's pit is no runner floor: pushed at the lip, runners stay out", function()
		if not RunService:IsRunning() then
			t.skip("needs Play (the built world and Systems/Catch)")
		end
		local Catch = require(ServerScriptService.Server.Systems.Catch) :: any
		local floor, ground, probe = Catch.floor(), Catch.ground(), Catch.probe()
		local zone = Workspace:WaitForChild("World"):WaitForChild("Biomes"):WaitForChild("Biome_sanctum")
		local crater = zone:WaitForChild("Landmark"):WaitForChild("Crater")
		local banks = 0
		for _, d in crater:WaitForChild("Pit"):GetChildren() do
			if d:IsA("BasePart") and string.match(d.Name, "^Bank") then
				banks += 1
				local q = d.Position
				t.expect(floor(q.X, q.Z, 10)).toBe(nil)
				t.expect(ground(q.X, q.Z, 10)).toBe(nil)
			end
		end
		t.expect(banks > 0).toBe(true)
		local skin = crater:WaitForChild("Pool"):WaitForChild("Skin") :: BasePart
		t.expect(floor(skin.Position.X, skin.Position.Z, 10)).toBe(nil)
		-- the low lip (the mouth): its inner slope's crest is the lowest; outward is the wedge's +Z
		local lip: BasePart? = nil
		for _, d in crater:WaitForChild("Berm"):GetChildren() do
			if d:IsA("WedgePart") and string.match(d.Name, "^Berm%d+In$") then
				if not lip or d.Size.Y < (lip :: BasePart).Size.Y then
					lip = d
				end
			end
		end
		local w0 = lip :: BasePart
		local crest = w0.CFrame:PointToWorldSpace(Vector3.new(0, w0.Size.Y / 2, w0.Size.Z / 2))
		local outward = w0.CFrame:VectorToWorldSpace(Vector3.new(0, 0, 1))
		outward = Vector3.new(outward.X, 0, outward.Z).Unit
		local outY = floor(crest.X + outward.X * 8, crest.Z + outward.Z * 8, 10)
		t.expect(outY ~= nil and (outY :: number) > -0.5).toBe(true)
		local sanctum = Biomes.byId.sanctum
		for _, arch in { "runner", "jumper", "phantom" } do
			local at = Vector3.new(crest.X + outward.X * 6, 0, crest.Z + outward.Z * 6)
			at = Vector3.new(at.X, floor(at.X, at.Z, 10) or 0, at.Z)
			local r = CatchLogic.newRunner(at, -outward)
			r.speed = 20
			local c, h = CatchLogic.bounds(at, sanctum.origin, sanctum.size)
			local w = {
				owner = at + outward * 6,
				others = {},
				home = at,
				boundsCentre = c,
				boundsHalf = h,
				speedMult = 1,
				maxSpeed = CatchLogic.speedCap(sanctum.rules.gear),
				probe = probe,
				floor = floor,
				floorY = at.Y,
				hurdle = Catch.hurdle(),
				space = CatchLogic.chaseSpace(sanctum.index),
			}
			local srng = Random.new(53)
			for tick = 1, 80 do
				w.owner = r.pos + outward * 6 -- always behind it, pushing it into the bowl
				CatchLogic.steer(r, arch, w, 0.1, srng)
				local gy = floor(r.pos.X, r.pos.Z, r.pos.Y + CatchLogic.CLIMB + CatchLogic.SCAN_UP)
				if gy == nil or r.pos.Y < -1 then
					error(`{arch} tick {tick}: stands at {r.pos} (floor {gy}) in the pit`)
				end
				local act = r.act
				if act and act.to and floor(act.to.X, act.to.Z, act.to.Y + 1) == nil then
					error(`{arch} tick {tick}: a {act.kind} to {act.to} lands in the pit`)
				end
			end
		end
	end)

	-- Codex audit 2026-12-05 P2: the zone-wide re-freeze search took its base from the runners' floor,
	-- drifts included, and the placement box starts REFREEZE_LIFT above the base, so a block could stand
	-- on a drift's crest; the grown ice's recheck checked the box again, not the base. Both searches now
	-- take the Ground/Path height and the base is checked again as the block stands (Catch.onGround).
	-- On the old code the zone search and the recheck return the crest frame wherever a crest has room
	-- above it and an open thaw face (the test needs at least one crest with room above it; it tries up
	-- to 6); Catch.onGround did not exist. The offline guard is RunnerGround.spec "Codex P2 ...".
	t.test("Codex P2: a re-frozen block never stands on a drift crest (zone search, recheck, base)", function()
		if not RunService:IsRunning() then
			t.skip("needs Play (the built world and Systems/Catch)")
		end
		local Catch = require(ServerScriptService.Server.Systems.Catch) :: any
		local IceSpawnLogic = require(Shared.Logic.IceSpawnLogic) :: any
		local floor, ground = Catch.floor(), Catch.ground()
		local size = Vector3.new(4, 3, 4)
		local lift = 0.7 -- Systems/Catch REFREEZE_LIFT
		local h = size.Y - lift
		local op = OverlapParams.new()
		op.FilterType = Enum.RaycastFilterType.Exclude
		local skip: { Instance } = {}
		for _, pl in Players:GetPlayers() do
			if pl.Character then
				table.insert(skip, pl.Character)
			end
		end
		local runners = Workspace:WaitForChild("World"):FindFirstChild("Runners")
		if runners then
			table.insert(skip, runners)
		end
		op.FilterDescendantsInstances = skip
		op.RespectCanCollide = true
		-- room above a crest as the old placement saw it: nothing but walkable ground in the box
		local function roomAbove(base: Vector3): boolean
			local box = CFrame.new(base) * CFrame.new(0, lift + h / 2, 0)
			for _, hit in Workspace:GetPartBoundsInBox(box, Vector3.new(size.X, h, size.Z), op) do
				if not (hit:FindFirstAncestor("Ground") or hit:FindFirstAncestor("Path")) then
					return false
				end
			end
			return true
		end
		local function zoneOf(at: Vector3): string?
			for _, z in Biomes.list do
				if math.abs(at.X - z.origin.X) <= z.size.X / 2 and math.abs(at.Z - z.origin.Z) <= z.size.Y / 2 then
					return z.id
				end
			end
			return nil
		end
		local tried, bad = 0, {}
		local candidate, reject = IceSpawnLogic.candidate, IceSpawnLogic.reject
		local ok, err = pcall(function()
			for _, d in Workspace:WaitForChild("World"):WaitForChild("Biomes"):GetDescendants() do
				if tried >= 6 or not (d:IsA("Model") and d:GetAttribute("PropKind") == "Drift") then
					continue
				end
				local crest: BasePart? = nil
				for _, part in d:GetDescendants() do
					if part:IsA("BasePart") then
						local c = crest :: BasePart?
						if not c or part.Position.Y + part.Size.Y / 2 > c.Position.Y + c.Size.Y / 2 then
							crest = part
						end
					end
				end
				if not crest then
					continue
				end
				local w = crest :: BasePart
				local top = w.CFrame * Vector3.new(0, w.Size.Y / 2 - 0.05, w.Size.Z / 2 - 0.1)
				local fy, gy = floor(top.X, top.Z, top.Y + 10), ground(top.X, top.Z, top.Y + 10)
				local zone = zoneOf(top)
				if not fy or not gy or fy < gy + 0.5 or not zone then
					continue
				end
				local onCrest = Vector3.new(top.X, fy, top.Z)
				if not roomAbove(onCrest) then
					continue
				end
				tried += 1
				t.expect(Catch.onGround(CFrame.new(onCrest))).toBe(false)
				t.expect(Catch.onGround(CFrame.new(top.X, gy, top.Z))).toBe(true)
				local toward = onCrest + w.CFrame.LookVector * -12
				-- the zone search, its candidates stubbed to this crest (synchronous: no other script runs
				-- while the stub is in place)
				IceSpawnLogic.candidate = function(): Vector3
					return Vector3.new(top.X, gy, top.Z)
				end
				IceSpawnLogic.reject = function(): string?
					return nil
				end
				local cf = Catch.zoneSpot(zone, "small", size, toward, onCrest)
				IceSpawnLogic.candidate, IceSpawnLogic.reject = candidate, reject
				if cf and not Catch.onGround(cf) then
					table.insert(bad, `zoneSpot {d:GetFullName()} at {cf.Position}`)
				end
				-- the grown ice's recheck of a spot on the crest: never that frame, any other on the ground
				local frame = CatchLogic.refreezeFrame(onCrest, toward)
				local re = Catch.recheckSpot({ cframe = frame, size = size, toward = toward, at = 0, why = "test" }, {})
				if re and (re == frame or not Catch.onGround(re)) then
					table.insert(bad, `recheck {d:GetFullName()} at {re.Position}`)
				end
			end
		end)
		IceSpawnLogic.candidate, IceSpawnLogic.reject = candidate, reject
		if not ok then
			error(err, 0)
		end
		t.expect(tried > 0).toBe(true)
		t.expect(#bad == 0 and "ok" or table.concat(bad, "; ")).toBe("ok")
	end)

	-- CAT-03-AC4 (2026-12-05): "the block is a replication focus for its owner while it lasts". The engine
	-- has no getter for extra foci and Studio's streaming kept everything loaded (nothing streamed out at
	-- 3,185 studs in 50 s), so the proof is Systems/Focus, the seam every add and remove goes through:
	-- each re-frozen block of a real chase is its owner's focus from the moment it stands, and the focus
	-- ends when it is thawed, cracked (after the crack's linger) or expires, and when its owner leaves
	-- (Focus.drop, what Players.PlayerRemoving runs); the count returns to where it was.
	t.test("CAT-03-AC4 a re-frozen block is its owner's replication focus while it lasts, never leaked", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Ice = require(Server.Systems.Ice) :: any
		local Catch = require(Server.Systems.Catch) :: any
		local Focus = require(Server.Systems.Focus) :: any
		local Rewards = require(Server.Systems.Rewards) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		t.expect(root ~= nil).toBe(true)
		local hrp = root :: BasePart
		local home = hrp.CFrame
		-- F-h (two-client Studio batch 2026-12-09): the base was Focus.count(), every player's foci together,
		-- taken while an earlier test's chase could still re-freeze (and another client's blocks come and
		-- go), so the count raced the test. The test now counts the target's own foci only, after ending
		-- what earlier tests left: their chases and parked prizes, their re-frozen blocks, and the linger of
		-- a cracked one (its focus ends when its part goes).
		local function mine(): number
			return #Focus.of(p)
		end
		local function clearLeftovers()
			endChases(Catch, p)
			for _, b in Ice.all() do
				if b.owner == p and (b.kind == "refrozen" or string.find(b.id, "#focus", 1, true)) then
					if b.prize then
						Rewards.discard(b.prize, "test cleanup")
					end
					Ice.releaseFor(p)
					Ice.remove(b)
				end
			end
		end
		clearLeftovers()
		t.expect(waitFor(function()
			return mine() == 0
		end, Ice.CRACK_LINGER + 1.5)).toBe(true)
		local base = mine()
		local cap0 = Economy.COLLECTION_CAP
		Economy.COLLECTION_CAP = cap0 + 100 -- a full test collection must not refuse the cracks
		PlayerData.markQA(p)
		local function focused(part: BasePart): boolean
			return table.find(Focus.of(p), part) ~= nil
		end
		local ok, err = pcall(function()
			local starter = Biomes.starter
			local spot = CFrame.new(starter.origin + Vector3.new(0, 4, 0))
			hrp.CFrame = spot
			Movement.reset(p)
			-- the chase gets away (given up for 20 s): the pet re-freezes into its owner's block
			local function getAway(): any
				local run = Catch.runFor(p)
				t.expect(run ~= nil).toBe(true)
				local prize = run.prize
				run.r.pos = hrp.Position + Vector3.new(30, 0, 0)
				table.clear(run.trail) -- the look-back must not count where it stood (forceAway)
				run.giveUpFor = CatchLogic.REFREEZE_OUT + 1
				t.expect(waitFor(function()
					return prize.state == "refrozen"
				end, 3 + HOLD)).toBe(true)
				for _, b in Ice.all() do
					if b.prize == prize and b.kind == "refrozen" then
						return b
					end
				end
				error("no re-frozen block")
			end
			local function standsAsFocus(b: any)
				t.expect(focused(b.part)).toBe(true)
				t.expect(mine()).toBe(base + 1)
			end
			local function goneWithin(b: any, seconds: number)
				t.expect(waitFor(function()
					return not focused(b.part) and mine() == base
				end, seconds)).toBe(true)
				t.expect(b.part.Parent).toBe(nil)
			end
			local function chase(tag: string)
				local b = Ice.spawnBlock(
					starter.id,
					"qa",
					IceLogic.rollClass(starter.id, "small", Random.new(#tag + 40), os.time()),
					spot * CFrame.new(0, -3, -10),
					`qa{p.UserId}#focus{tag}`,
					p
				)
				local okC, why = Ice.crack(p, b, nil, "catch")
				t.expect(why).toBe(nil)
				t.expect(okC).toBe(true)
			end

			-- thawed: the thaw completes with Ice.crack (the block's prize runs again), the part goes after
			-- the crack's linger and its focus with it
			chase("a")
			local b1 = getAway()
			standsAsFocus(b1)
			t.expect((Ice.crack(p, b1))).toBe(true)
			t.expect(focused(b1.part)).toBe(true) -- the cracked block lingers, still standing
			goneWithin(b1, Ice.CRACK_LINGER + 1.5)

			-- cracked from another source (the Thaw Charge purchase path that served here is gone, rev 128)
			local b2 = getAway()
			standsAsFocus(b2)
			t.expect((Ice.crack(p, b2, "qa"))).toBe(true)
			goneWithin(b2, Ice.CRACK_LINGER + 1.5)

			-- expired: the 1 s sweep removes it and discards its prize
			local b3 = getAway()
			standsAsFocus(b3)
			local prize3 = b3.prize
			b3.expires = os.clock() - 1
			goneWithin(b3, 2.5)
			t.expect(prize3.state).toBe("discarded")

			-- the owner leaves: Players.PlayerRemoving runs Focus.drop (then Ice removes their blocks)
			chase("b")
			local b4 = getAway()
			standsAsFocus(b4)
			Focus.drop(p)
			t.expect(focused(b4.part)).toBe(false)
			t.expect(mine()).toBe(base)
			Rewards.discard(b4.prize, "test cleanup")
			Ice.remove(b4)
			t.expect(mine()).toBe(base)
		end)
		Economy.COLLECTION_CAP = cap0
		local runLeft = Catch.runFor(p)
		if runLeft then
			forceAway(runLeft)
			task.wait(CatchLogic.FREEZE + 0.4)
		end
		clearLeftovers()
		hrp.CFrame = home
		Movement.reset(p)
		if not ok then
			error(err, 0)
		end
		t.expect(mine()).toBe(base)
	end)

	-- QA catchNear (Studio gate 2026-12-05: its block went through the zone's East wall and the reedling
	-- could not be reached, a 60 s timeout): a player at the zone's edge facing the wall gets a block
	-- inside the zone's runner rectangle that passes the re-freeze checks, so its runner keeps the
	-- zone's bounds, not the leash square of a block outside it.
	t.test("QA catchNear never places the block through a zone wall", function()
		local p = QaTarget.player() -- the validated QA target (QaTarget), never the first of several
		if not RunService:IsRunning() or not RunService:IsStudio() or not p then
			t.skip("needs Play in Studio with a player")
		end
		local Server = ServerScriptService.Server
		local Ice = require(Server.Systems.Ice) :: any
		local Catch = require(Server.Systems.Catch) :: any
		local QA = require(Server.Systems.QA) :: any
		local Rewards = require(Server.Systems.Rewards) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local PetsConfig = require(Shared.Config.Pets) :: any
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		t.expect(root ~= nil).toBe(true)
		local hrp = root :: BasePart
		local home = hrp.CFrame
		local cap0 = Economy.COLLECTION_CAP
		Economy.COLLECTION_CAP = cap0 + 100
		local starter = Biomes.starter
		local sp: string? = nil
		for _, s in PetsConfig.list do
			if s.biome == starter.id then
				sp = s.id
				break
			end
		end
		local ok, err = pcall(function()
			t.expect(sp ~= nil).toBe(true)
			local floor = Catch.floor()
			local centre, half = CatchLogic.bounds(starter.origin, starter.origin, starter.size)
			for _, side in { 1, -1 } do
				-- 4 studs inside the East (then West) edge, facing the wall: 8 studs ahead is outside the zone
				local x = starter.origin.X + side * (starter.size.X / 2 - 4)
				local gy = floor(x, starter.origin.Z, starter.origin.Y + 40) or starter.origin.Y
				local at = Vector3.new(x, gy + 3, starter.origin.Z)
				hrp.CFrame = CFrame.lookAt(at, at + Vector3.new(side, 0, 0))
				Movement.reset(p)
				task.wait(0.2)
				local okQ, why = QA.run("catchNear", p.UserId, sp)
				t.expect(why).toBe(nil)
				t.expect(okQ).toBe(true)
				local run = Catch.runFor(p)
				t.expect(run ~= nil).toBe(true)
				local start = run.home
				t.expect(math.abs(start.X - centre.X) <= half.X).toBe(true)
				t.expect(math.abs(start.Z - centre.Z) <= half.Y).toBe(true)
				t.expect(run.boundsCentre).toEqual(centre) -- the zone's rectangle, not a leash square
				-- end this chase: out of the net it gets away, and the re-frozen block goes
				run.r.pos = Vector3.new(start.X - side * 30, start.Y, start.Z)
				forceAway(run)
				t.expect(waitFor(function()
					return Catch.runFor(p) == nil
				end, 3 + HOLD)).toBe(true)
				endChases(Catch, p)
				for _, b in Ice.all() do
					if b.owner == p and (b.kind == "refrozen" or string.find(b.id, "#near", 1, true)) then
						if b.prize then
							Rewards.discard(b.prize, "test cleanup")
						end
						Ice.remove(b)
					end
				end
			end
		end)
		-- whatever a failed check left: its chase, parked prize and blocks (nothing re-freezes later)
		endChases(Catch, p)
		for _, b in Ice.all() do
			if b.owner == p and (b.kind == "refrozen" or string.find(b.id, "#near", 1, true)) then
				if b.prize then
					Rewards.discard(b.prize, "test cleanup")
				end
				Ice.remove(b)
			end
		end
		Economy.COLLECTION_CAP = cap0
		hrp.CFrame = home
		Movement.reset(p)
		if not ok then
			error(err, 0)
		end
	end)

	-- Spec rev 162b (owner 2026-12-09: "It starts running while my ice-breaking animation is still playing"):
	-- a fresh runner stands where its block stood for the class's break (no ring even with its owner on it)
	-- and the beat (the ring fills), then bolts (Config/Breakout, CatchLogic.breakout).
	t.test("rev 162b a fresh runner breaks out: it stands through the break and the beat, then runs", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Ice = require(Server.Systems.Ice) :: any
		local Catch = require(Server.Systems.Catch) :: any
		local Rewards = require(Server.Systems.Rewards) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		t.expect(root ~= nil).toBe(true)
		local hrp = root :: BasePart
		local home = hrp.CFrame
		local cap0 = Economy.COLLECTION_CAP
		Economy.COLLECTION_CAP = cap0 + 100 -- a full test collection must not refuse the crack
		PlayerData.markQA(p)
		local function clear()
			endChases(Catch, p)
			for _, b in Ice.all() do
				if b.owner == p and (b.kind == "refrozen" or string.find(b.id, "#catbreak", 1, true)) then
					if b.prize then
						Rewards.discard(b.prize, "test cleanup")
					end
					Ice.remove(b)
				end
			end
		end
		local ok, err = pcall(function()
			local starter = Biomes.starter
			local spot = CFrame.new(starter.origin + Vector3.new(0, 4, 0))
			hrp.CFrame = spot
			Movement.reset(p)
			task.wait(0.2)
			local b = Ice.spawnBlock(
				starter.id,
				"qa",
				IceLogic.rollClass(starter.id, "small", Random.new(53), os.time()),
				spot * CFrame.new(0, -3, -8),
				`qa{p.UserId}#catbreak`,
				p
			)
			local okC, whyC = Ice.crack(p, b, nil, "catch")
			t.expect(`crack {okC} {whyC}`).toBe("crack true nil")
			local run = Catch.runFor(p)
			t.expect(`run {run ~= nil}`).toBe("run true")
			local part = run.part
			t.expect(run.cls).toBe(b.cls)
			t.expect(part:GetAttribute("State")).toBe("breakout")
			local at = run.r.pos
			local started = run.started
			local breakEnd, hold = Breakout.breakSeconds(b.cls), Breakout.holdSeconds(b.cls)
			-- its owner stands on it: still nothing to catch while it breaks out
			hrp.CFrame = CFrame.new(at + Vector3.new(0, CatchLogic.STAND, 0))
			Movement.reset(p)
			local held, moved, ringed = true, 0, 0
			while os.clock() - started < breakEnd - 0.12 do
				moved = math.max(moved, (run.r.pos - at).Magnitude)
				ringed = math.max(ringed, run.ring)
				held = held and part:GetAttribute("State") == "breakout"
				task.wait(0.03)
			end
			t.expect(`break: held {held} moved {moved} ring {ringed}`).toBe("break: held true moved 0 ring 0")
			-- the beat: it still stands and the ring fills with its owner on it (a quick player is rewarded)
			-- A 100 ms simulation tick can first enter the 120 ms beat
			-- after hold - 50 ms. Observe the entire beat, still before motion.
			while os.clock() - started < hold and Catch.runFor(p) == run and run.ring == 0 do
				moved = math.max(moved, (run.r.pos - at).Magnitude)
				RunService.Heartbeat:Wait()
			end
			moved = math.max(moved, (run.r.pos - at).Magnitude)
			t.expect(`beat: moved {moved} ring {run.ring > 0}`).toBe("beat: moved 0 ring true")
			-- then it runs
			if Catch.runFor(p) == run then
				t.expect(waitFor(function()
					return part:GetAttribute("State") ~= "breakout" and (run.r.pos - at).Magnitude > 0.5
				end, 1)).toBe(true)
				t.expect(os.clock() - started >= hold).toBe(true)
				-- Studio B68-2 and B69 (failed 2 of 2 on a fresh profile): the runner got away, but its re-freeze
				-- spots by the Birch lake and fence were taken, so it ran on and searched again
				-- (CatchLogic.REFREEZE_RETRY apart, about 1.5 s in Studio) until REFREEZE_PARK_AFTER misses
				-- parked its prize and ended the chase, 4.7 s after the first miss: a 3 s wait only held when the
				-- first spot was free. The wait now covers the game's own bound: every search a miss.
				-- Breakout starts on the owner's feet. A near tick resets the away clock.
				run.r.pos = hrp.Position + Vector3.new(30, 0, 0)
				forceAway(run)
				local bound = 3 + CatchLogic.REFREEZE_PARK_AFTER * (CatchLogic.REFREEZE_RETRY + 0.75)
				t.expect(waitFor(function()
					return Catch.runFor(p) == nil
				end, bound)).toBe(true)
			end
		end)
		clear()
		Economy.COLLECTION_CAP = cap0
		hrp.CFrame = home
		Movement.reset(p)
		if not ok then
			error(err, 0)
		end
	end)
end
