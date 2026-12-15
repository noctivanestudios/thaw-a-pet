--!strict
-- ICE-02 (spec rev 69 melt model): tracing is validated by the server. AC1 TraceLogic: a beam held on
-- the line melts only its own spot (closed after max(WARMUP, need) seconds); beside the line by more than
-- the contact, strokes that only cross it and a jump after a lift melt nothing; an honest trace closes
-- it. AC2 the server's sample check refuses NaN, out-of-range and over-long reports, and its bank cuts
-- a report claiming more beam time than has passed (unit); the handlers refuse bad arguments, a stale
-- sequence number, another player's reservation, a report from 60 studs and a forged face, each with
-- a reason and the melt unchanged (a lone lift, Trace.LIFT, is valid and melts nothing); idle time
-- never banks more than Trace.BANK_MAX (Codex audit A2); no reservation through a wall (audit A4)
-- (engine). AC3 a Pocket Heater (heat 1) cannot begin a zone 1
-- Medium block (needs 3): reason "heat", no reservation.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local FocusFrame = require(Shared.Logic.FocusFrame) :: any
local Trace = require(Shared.Config.Trace) :: any
local TraceHand = require(script.Parent.TraceHand) :: any

local CONTACT = 0.06

local function straightSeam(): any
	return { points = { Vector2.new(-2, 0), Vector2.new(2, 0) }, length = 4, cum = { 0, 4 } }
end

-- `n` samples held at (u, v) after a landing, `dt` seconds each.
local function held(u: number, v: number, n: number, dt: number): { number }
	local flat = { u, v, Trace.START }
	for _ = 1, n do
		table.insert(flat, u)
		table.insert(flat, v)
		table.insert(flat, dt)
	end
	return flat
end

-- A melt fingerprint: every sample of every line.
local function meltOf(block: any): string
	local m = block.melt
	if not m then
		return "none"
	end
	local parts = {}
	for _, lines in m.layers do
		for _, l in lines do
			table.insert(parts, table.concat(l.melt, ","))
		end
	end
	return table.concat(parts, "|")
end

return function(t: any)
	t.test("ICE-02-AC1 (rev 69) TraceLogic: a held beam melts its spot; beside, across, jumps melt nothing", function()
		local seam = straightSeam()
		local need = 0.3
		-- held on the line at u = -1: closed after max(WARMUP, need) (the warm-up contact melts once the
		-- warm-up is over; owner 2026-12-04), nothing beyond the spot
		local s = TraceLogic.state({ { seam } }, Vector2.one, need, CONTACT)
		TraceLogic.replay(s, held(-1, 0, math.floor(math.max(Trace.WARMUP, need) / 0.02) - 2, 0.02), math.huge)
		local l = s.layers[1][1]
		t.expect(l.open).toBe(#l.melt)
		-- landed again on the same spot (the warm-up kept, Codex audit 2026-12-04 #1); held, only the spot melts
		TraceLogic.replay(s, held(-1, 0, 40, 0.02), math.huge)
		for j, m in l.melt do
			local c = (j - 0.5) * l.h
			t.expect(m > 0).toBe(math.abs(c - 1) <= Trace.SPOT + 1e-9)
		end
		-- beside by more than the contact, for 30 s
		local b = TraceLogic.state({ { seam } }, Vector2.one, need, CONTACT)
		TraceLogic.replay(b, held(0, CONTACT + 0.02, 1200, 0.025), math.huge)
		t.expect(TraceLogic.progress(b)).toBe(0)
		-- strokes across the line, 5 units/s
		local c = TraceLogic.state({ { seam } }, Vector2.one, need, CONTACT)
		local flat = { 0, -0.5, Trace.START }
		for k = 1, 600 do
			table.insert(flat, -1.5 + (k % 300) / 100)
			table.insert(flat, if k % 2 == 0 then 0.5 else -0.5)
			table.insert(flat, 0.2)
		end
		TraceLogic.replay(c, flat, math.huge)
		t.expect(TraceLogic.progress(c)).toBe(0)
		-- a lift, then a landing far along: nothing between
		local j = TraceLogic.state({ { seam } }, Vector2.one, need, CONTACT)
		TraceLogic.replay(j, { -1.9, 0, Trace.START, 1.9, 0, Trace.START, 1.9, 0, 0.01 }, math.huge)
		t.expect(TraceLogic.progress(j)).toBe(0)
		-- an honest trace closes it
		local h = TraceLogic.state({ { seam } }, Vector2.one, need, CONTACT)
		TraceHand.trace(h, { seconds = 30 })
		t.expect(TraceLogic.complete(h)).toBe(true)
	end)

	t.test("ICE-02-AC2 (rev 69) the sample check refuses forged reports; the bank cuts extra time", function()
		t.expect(TraceLogic.samplesOk(held(0, 0, Trace.MAX_REPORT - 1, 0.05))).toBe(true)
		t.expect(TraceLogic.samplesOk(held(0, 0, Trace.MAX_REPORT, 0.05))).toBe(false) -- 25 samples
		t.expect(TraceLogic.samplesOk({ 0 / 0, 0, 0.05 })).toBe(false)
		t.expect(TraceLogic.samplesOk({ 0, -1e9, 0.05 })).toBe(false)
		t.expect(TraceLogic.samplesOk({ 0, 0, -math.huge })).toBe(false)
		t.expect(TraceLogic.samplesOk({ 0, 0, 3 })).toBe(false) -- 3 units of time in one sample
		-- a 2 s report on a 0.5 s bank melts 0.5 s worth (less than the need of 0.8: nothing closes)
		local s = TraceLogic.state({ { straightSeam() } }, Vector2.one, 0.8, CONTACT)
		local used, scaled = TraceLogic.replay(s, held(0, 0, 8, 0.25), 0.5)
		t.expect(scaled).toBe(true)
		t.expect(math.abs(used - 0.5) < 1e-9).toBe(true)
		t.expect(s.layers[1][1].open).toBe(#s.layers[1][1].melt)
	end)

	t.test("ICE-02-AC2/AC3 the server handlers refuse with a reason and change nothing", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Ice = require(Server.Systems.Ice) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local profile = PlayerData.get(p)
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		t.expect(profile ~= nil and root ~= nil).toBe(true)
		local hrp = root :: BasePart
		local home = hrp.CFrame
		local heater0 = profile.heater
		PlayerData.markQA(p)
		local made = {}
		local ok, err = pcall(function()
			local starter = Biomes.starter.id
			local at = home * CFrame.new(0, -3, -7) -- within thaw reach (IceLogic.REACH from the surface)
			local small = Ice.spawnBlock(
				starter,
				"qa",
				IceLogic.rollClass(starter, "small", Random.new(7), 0),
				at,
				`qa{p.UserId}#ice02a`,
				p
			)
			table.insert(made, small)
			profile.heater = 1 -- Pocket Heater, heat 1
			local cf, size = small.part.CFrame, small.part.Size
			local face = FocusFrame.pickFace(cf, size, hrp.Position)
			-- a forged face: the one behind the block from the player. Spec rev 160: the face check allows the
			-- walk speed's lag (IceLogic.slackFor); at the default walk (16: 6 studs) the far side of a block
			-- whose centre stands 7 studs away stays out of it (a Speed walk of 39 allows 11.75 studs)
			local hum = (p.Character :: Model):FindFirstChildOfClass("Humanoid") :: Humanoid
			local walk0 = hum.WalkSpeed
			hum.WalkSpeed = 16
			local behind = (face + 1) % 4 + 1
			local okFF, whyFF = Ice.handlers.begin(p, small.id, behind)
			hum.WalkSpeed = walk0
			t.expect(okFF).toBe(false)
			t.expect(whyFF).toBe("face")
			t.expect(small.reservedBy).toBe(nil)
			local okA, whyA = Ice.handlers.begin(p, small.id, 7)
			t.expect(okA).toBe(false)
			t.expect(whyA).toBe("args")
			-- Codex audit 2026-12-05c #4: the entry number must be a whole number; it is kept for the syncs
			for _, bad: any in { 1.5, -1, 0 / 0, "2", 2 ^ 40 } :: { any } do
				t.expect(select(2, Ice.handlers.begin(p, small.id, face, bad))).toBe("args")
			end
			t.expect(small.reservedBy).toBe(nil)

			-- AC2: begin, then each bad report is refused and the melt stays as it was
			t.expect((Ice.handlers.begin(p, small.id, face, 41))).toBe(true)
			t.expect(small.entry).toBe(41)
			t.expect((Ice.handlers.begin(p, small.id, face, 42))).toBe(true) -- a re-entry: its syncs echo 42
			t.expect(small.entry).toBe(42)
			t.expect(small.face).toBe(face)
			t.expect(small.part:GetAttribute("TraceFace")).toBe(face)
			local m = small.melt
			local u, v = TraceHand.at(m, 1, 1, m.layers[1][1].length / 2)
			local before = meltOf(small)
			local cases: { { any } } = {
				{ 1, 1, m.contact, { 0 / 0, 0, 0.05 } },
				-- a negative time that is neither marker (Trace.START -1, Trace.LIFT -2 since round 4)
				{ 1, 1, m.contact, { u, v, -0.5 } },
				{ 1, 1, m.contact, { u, v, -3 } },
				{ 1, 1, 0 / 0, held(u, v, 4, 0.05) },
				{ 1, 9, m.contact, held(u, v, 4, 0.05) }, -- no such layer
				{ 0, 1, m.contact, held(u, v, 4, 0.05) }, -- a sequence number not above the last
				{ 1.5, 1, m.contact, held(u, v, 4, 0.05) },
			}
			for _, c in cases do
				local okU, why = Ice.handlers.update(p, small.id, c[1], c[2], c[3], c[4], nil)
				t.expect(okU).toBe(false)
				t.expect(why).toBe("args")
				t.expect(meltOf(small)).toBe(before)
			end
			-- a taken report: the same sequence number again is refused
			t.expect((Ice.handlers.update(p, small.id, 1, 1, m.contact, {}, 0))).toBe(true)
			local okS, whyS = Ice.handlers.update(p, small.id, 1, 1, m.contact, held(u, v, 4, 0.05), nil)
			t.expect(okS).toBe(false)
			t.expect(whyS).toBe("args")
			t.expect(meltOf(small)).toBe(before)
			-- a lone lift (Trace.LIFT, round 4) is a valid report by design: it passes no time and melts
			-- nothing on a cold line (it only finishes a warm line that already meets the finish rule)
			t.expect((Ice.handlers.update(p, small.id, 2, 1, m.contact, { 0, 0, Trace.LIFT }, nil))).toBe(true)
			t.expect(meltOf(small)).toBe(before)
			-- another player's reservation
			local stranger = newproxy(false) :: any
			small.reservedBy = stranger
			local okR, whyR = Ice.handlers.update(p, small.id, 3, 1, m.contact, held(u, v, 4, 0.05), nil)
			t.expect(okR).toBe(false)
			t.expect(whyR).toBe("reserved")
			local okB, whyB = Ice.handlers.begin(p, small.id, face)
			t.expect(okB).toBe(false)
			t.expect(whyB).toBe("reserved")
			small.reservedBy = p
			t.expect(meltOf(small)).toBe(before)
			-- 60 studs away
			hrp.CFrame = at * CFrame.new(0, 3, 60 + small.part.Size.Magnitude / 2)
			local okF, whyF = Ice.handlers.update(p, small.id, 4, 1, m.contact, held(u, v, 4, 0.05), nil)
			t.expect(okF).toBe(false)
			t.expect(whyF).toBe("too far")
			t.expect(meltOf(small)).toBe(before)
			hrp.CFrame = home

			-- AC3: zone 1 Medium needs heat 3; Pocket Heater refused, no reservation, block unchanged
			local medium = Ice.spawnBlock(
				starter,
				"qa",
				IceLogic.rollClass(starter, "medium", Random.new(9), 0),
				at * CFrame.new(8, 0, 0),
				`qa{p.UserId}#ice02b`,
				p
			)
			table.insert(made, medium)
			t.expect(medium.heat).toBe(15) -- rev 90: Birch heat 10 x Medium need 1.5
			local mFace = FocusFrame.pickFace(medium.part.CFrame, medium.part.Size, hrp.Position)
			local okH, whyH = Ice.handlers.begin(p, medium.id, mFace)
			t.expect(okH).toBe(false)
			t.expect(whyH).toBe("heat")
			t.expect(medium.reservedBy).toBe(nil)
			t.expect(medium.part:GetAttribute("ReservedBy")).toBe(0)
			t.expect(medium.melt).toBe(nil)
			-- with Heat Gun (heat 3) the same block can be begun
			profile.heater = 2
			t.expect((Ice.handlers.begin(p, medium.id, mFace))).toBe(true)
		end)
		profile.heater = heater0
		hrp.CFrame = home
		for _, b in made do
			Ice.releaseFor(p)
			Ice.remove(b)
		end
		if not ok then
			error(err, 0)
		end
	end)

	-- Codex audit A2: the server's allowance doubled as the completion gate; idle time in focus must
	-- never pay for melt later. The bank holds at most Trace.BANK_MAX seconds of real time.
	t.test("audit A2 engine: idle time banks at most BANK_MAX; a report melts at most the bank", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Ice = require(Server.Systems.Ice) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local profile = PlayerData.get(p)
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		t.expect(profile ~= nil and root ~= nil).toBe(true)
		local hrp = root :: BasePart
		local heater0 = profile.heater
		PlayerData.markQA(p)
		local block
		local ok, err = pcall(function()
			local starter = Biomes.starter.id
			block = Ice.spawnBlock(
				starter,
				"qa",
				IceLogic.rollClass(starter, "small", Random.new(11), 0),
				hrp.CFrame * CFrame.new(0, -3, -7),
				`qa{p.UserId}#a2`,
				p
			)
			profile.heater = 1
			local face = FocusFrame.pickFace(block.part.CFrame, block.part.Size, hrp.Position)
			t.expect((Ice.handlers.begin(p, block.id, face))).toBe(true)
			t.expect(block.bank).toBe(0)
			task.wait(Trace.BANK_MAX + 1.5) -- idle in focus
			local m = block.melt
			local u, v = TraceHand.at(m, 1, 1, m.layers[1][1].length / 2)
			-- 24 samples of 0.25 s (6 s of claimed beam time) on one spot
			local report = held(u, v, Trace.MAX_REPORT - 1, 0.25)
			local okU = Ice.handlers.update(p, block.id, 1, 1, m.contact, report, nil)
			t.expect(okU).toBe(true)
			-- at most BANK_MAX of melt time on the spot: every sample at most BANK_MAX / need (the warm-up
			-- contact melts once the line is warm, so it counts too)
			local cap = Trace.BANK_MAX / m.need + 1e-6
			for _, l in m.layers[1] do
				for _, x in l.melt do
					t.expect(x <= math.min(1, cap)).toBe(true)
				end
			end
			t.expect(block.bank < 1e-6).toBe(true)
			t.expect((Ice.traceRejects(p).scaled or 0) >= 1).toBe(true)
		end)
		profile.heater = heater0
		if block and Ice.get(block.id) then
			Ice.releaseFor(p)
			Ice.remove(block)
		end
		if not ok then
			error(err, 0)
		end
	end)

	-- Codex audit A4: sight is checked when the reservation is taken (fresh), not only from a cache.
	t.test("audit A4 engine: no reservation through a wall", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Ice = require(Server.Systems.Ice) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local profile = PlayerData.get(p)
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		t.expect(profile ~= nil and root ~= nil).toBe(true)
		local hrp = root :: BasePart
		local heater0 = profile.heater
		PlayerData.markQA(p)
		local Workspace = game:GetService("Workspace")
		local block
		local wall: Part? = nil
		local ok, err = pcall(function()
			local starter = Biomes.starter.id
			block = Ice.spawnBlock(
				starter,
				"qa",
				IceLogic.rollClass(starter, "small", Random.new(13), 0),
				hrp.CFrame * CFrame.new(0, -3, -8),
				`qa{p.UserId}#a4`,
				p
			)
			profile.heater = 1
			local w = Instance.new("Part")
			w.Anchored = true
			w.CanCollide = true
			w.Size = Vector3.new(30, 30, 0.5)
			w.CFrame = hrp.CFrame * CFrame.new(0, 0, -2.5)
			w.Parent = Workspace
			wall = w
			local face = FocusFrame.pickFace(block.part.CFrame, block.part.Size, hrp.Position)
			local okW, whyW = Ice.handlers.begin(p, block.id, face)
			t.expect(okW).toBe(false)
			t.expect(whyW).toBe("sight")
			t.expect(block.reservedBy).toBe(nil)
			w:Destroy()
			wall = nil
			t.expect((Ice.handlers.begin(p, block.id, face))).toBe(true)
		end)
		profile.heater = heater0
		local w = wall
		if w then
			w:Destroy()
		end
		if block and Ice.get(block.id) then
			Ice.releaseFor(p)
			Ice.remove(block)
		end
		if not ok then
			error(err, 0)
		end
	end)

	-- Spec rev 160 (fix/thaw-face-desync, owner 2026-12-09): the server sees a running character up to
	-- ~0.25 s behind its client, so the face a press while running picked failed the fixed 0.45 slack at
	-- the server's position and was refused (`face`, quiet: the client melted locally for 5 s, then
	-- dropped focus). The face check now allows the reach's walk-speed slack (IceLogic.slackFor).
	t.test("rev 160 engine: a running press's face is taken within the walk speed's lag", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Ice = require(Server.Systems.Ice) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local profile = PlayerData.get(p)
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid") :: Humanoid?
		t.expect(profile ~= nil and root ~= nil and hum ~= nil).toBe(true)
		local hrp = root :: BasePart
		local humanoid = hum :: Humanoid
		local home = hrp.CFrame
		local walk0 = humanoid.WalkSpeed
		local heater0 = profile.heater
		PlayerData.markQA(p)
		local block
		local ok, err = pcall(function()
			local starter = Biomes.starter.id
			block = Ice.spawnBlock(
				starter,
				"qa",
				IceLogic.rollClass(starter, "small", Random.new(159), 0),
				home * CFrame.new(0, -3, -9),
				`qa{p.UserId}#r159`,
				p
			)
			profile.heater = 1
			local cf, size = block.part.CFrame, block.part.Size
			-- where the server still sees the player: before face 1, past face 2's edge (block-local x, z)
			local hx, hz = size.X / 2, size.Z / 2
			local seen = cf.Position + cf.RightVector * (hx + 1.2) + cf.LookVector * (hz + 3.5)
			seen = Vector3.new(seen.X, hrp.Position.Y, seen.Z)
			-- where its client stood when it pressed (0.25 s later at walk 16: 4 studs on), before face 2
			local client = seen + (cf.RightVector * 1.5 - cf.LookVector * 3.7).Unit * 4
			t.expect(FocusFrame.pickFace(cf, size, client)).toBe(2)
			t.expect(FocusFrame.faceAllowed(cf, size, seen, 2, Trace.FACE_SLACK)).toBe(false) -- rev 69 refused
			hrp.CFrame = CFrame.new(seen) * home.Rotation
			humanoid.WalkSpeed = 0 -- standing: only REACH_SLACK
			local allowedStill = FocusFrame.faceAllowed(cf, size, seen, 2, Trace.FACE_SLACK, IceLogic.slackFor(0))
			local okStill, whyStill = Ice.handlers.begin(p, block.id, 2)
			t.expect(okStill).toBe(allowedStill)
			if not okStill then
				t.expect(whyStill).toBe("face")
				t.expect(block.reservedBy).toBe(nil)
			else
				Ice.releaseFor(p)
			end
			humanoid.WalkSpeed = 16
			t.expect((Ice.handlers.begin(p, block.id, 2))).toBe(true)
			t.expect(block.reservedBy).toBe(p)
			t.expect(block.part:GetAttribute("TraceFace")).toBe(2)
		end)
		humanoid.WalkSpeed = walk0
		profile.heater = heater0
		hrp.CFrame = home
		if block and Ice.get(block.id) then
			Ice.releaseFor(p)
			Ice.remove(block)
		end
		if not ok then
			error(err, 0)
		end
	end)

	-- Spec rev 160b (Studio batch 2026-12-09 F-a): rev 160 allowed the lag at TraceBegin only, so the
	-- updates right after a running press (the server still sees the player behind the face's plane)
	-- were refused `face` and their melt dropped. An update now allows the walk speed's lag while the
	-- server sees the character move; a standing (or settled) player gets none, so a forged far face
	-- melts nothing. A report the server never took (here a rate drop through Guard) makes the next
	-- taken report re-sync the client (`owed`).
	t.test("rev 160b engine: a running press's updates melt within the lag; a forged far face does not", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Ice = require(Server.Systems.Ice) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local Guard = require(Server.Net.Guard) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local profile = PlayerData.get(p)
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local hum = p.Character and p.Character:FindFirstChildOfClass("Humanoid") :: Humanoid?
		t.expect(profile ~= nil and root ~= nil and hum ~= nil).toBe(true)
		local hrp = root :: BasePart
		local humanoid = hum :: Humanoid
		local home = hrp.CFrame
		local walk0 = humanoid.WalkSpeed
		local heater0 = profile.heater
		PlayerData.markQA(p)
		local block
		local ok, err = pcall(function()
			local starter = Biomes.starter.id
			block = Ice.spawnBlock(
				starter,
				"qa",
				IceLogic.rollClass(starter, "small", Random.new(1602), 0),
				home * CFrame.new(0, -3, -9),
				`qa{p.UserId}#r160b`,
				p
			)
			profile.heater = 1
			humanoid.WalkSpeed = 39
			local cf, size = block.part.CFrame, block.part.Size
			local f2 = FocusFrame.face(cf, size, 2)
			local y = hrp.Position.Y
			local function stand(at: Vector3, velocity: Vector3)
				hrp.CFrame = CFrame.new(Vector3.new(at.X, y, at.Z)) * home.Rotation
				hrp.AssemblyLinearVelocity = velocity
				Movement.reset(p) -- a test move, not a teleport the movement check should catch
			end
			local run = f2.n * 39 -- running toward face 2's side
			-- the server still sees the player before face 1, 4 studs behind face 2's plane
			local seen = f2.centre - f2.n * 4 + cf.LookVector * (size.Z / 2 + 2)
			stand(seen, run)
			t.expect(FocusFrame.faceOffset(cf, size, hrp.Position, 2) < -Trace.FACE_BEHIND).toBe(true)
			t.expect((Ice.handlers.begin(p, block.id, 2))).toBe(true)
			t.expect(block.face).toBe(2)
			local m = block.melt
			local u, v = TraceHand.at(m, 1, 1, m.layers[1][1].length / 2)
			local face0 = Ice.traceRejects(p).face or 0
			-- (1) the update right after the running press melts (rev 160 refused it `face`)
			stand(seen, run)
			block.reportAt = os.clock() - 0.5 -- half a second of beam time banked
			local before = meltOf(block)
			t.expect((Ice.handlers.update(p, block.id, 1, 1, m.contact, held(u, v, 4, 0.05), nil))).toBe(true)
			t.expect(meltOf(block) ~= before).toBe(true)
			t.expect(Ice.traceRejects(p).face or 0).toBe(face0)
			-- (2) standing there long after the last motion: the forged face melts nothing
			stand(seen, Vector3.zero)
			block.movedAt = os.clock() - 1
			block.reportAt = os.clock() - 0.5
			before = meltOf(block)
			local okS, whyS = Ice.handlers.update(p, block.id, 2, 1, m.contact, held(u, v, 4, 0.05), nil)
			t.expect(okS).toBe(false)
			t.expect(whyS).toBe("face")
			t.expect(meltOf(block)).toBe(before)
			-- (3) moving, but further behind the plane than the walk speed's lag: nothing either
			local far = f2.centre
				- f2.n * (Trace.FACE_BEHIND + IceLogic.lagFor(39) + 1)
				+ cf.LookVector * (size.Z / 2 + 2)
			stand(far, run)
			local okF, whyF = Ice.handlers.update(p, block.id, 3, 1, m.contact, held(u, v, 4, 0.05), nil)
			t.expect(okF).toBe(false)
			t.expect(whyF).toBe("face")
			t.expect(meltOf(block)).toBe(before)
			-- (4) standing at the thaw spot settles the attempt: then moving behind the plane melts nothing
			stand(FocusFrame.spot(f2, 1, y), Vector3.zero)
			t.expect((Ice.handlers.update(p, block.id, 4, 1, m.contact, nil, nil))).toBe(true)
			t.expect(block.settled).toBe(true)
			stand(seen, run)
			local okT, whyT = Ice.handlers.update(p, block.id, 5, 1, m.contact, held(u, v, 4, 0.05), nil)
			t.expect(okT).toBe(false)
			t.expect(whyT).toBe("face")
			t.expect(meltOf(block)).toBe(before)
			-- (5) a report the server never took (a rate drop through Guard): the next taken one re-syncs
			stand(FocusFrame.spot(f2, 1, y), Vector3.zero)
			local owed0 = Ice.traceRejects(p).owed or 0
			Guard.reject(p, "TraceUpdate", "rate")
			t.expect((Ice.handlers.update(p, block.id, 6, 1, m.contact, nil, nil))).toBe(true)
			t.expect(Ice.traceRejects(p).owed or 0).toBe(owed0 + 1)
			t.expect((Ice.handlers.update(p, block.id, 7, 1, m.contact, nil, nil))).toBe(true)
			t.expect(Ice.traceRejects(p).owed or 0).toBe(owed0 + 1)
		end)
		humanoid.WalkSpeed = walk0
		profile.heater = heater0
		hrp.CFrame = home
		hrp.AssemblyLinearVelocity = Vector3.zero
		Movement.reset(p)
		if block and Ice.get(block.id) then
			Ice.releaseFor(p)
			Ice.remove(block)
		end
		if not ok then
			error(err, 0)
		end
	end)

	-- Codex audit A6: a crack refused for a full collection is tried again on every report, so the
	-- player can free space and finish without re-tracing.
	t.test("audit A6 engine: a melted-out block cracks on the next report once space is freed", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Ice = require(Server.Systems.Ice) :: any
		local Pets = require(Server.Systems.Pets) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Economy = require(Shared.Config.Economy) :: any
		local profile = PlayerData.get(p)
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		t.expect(profile ~= nil and root ~= nil).toBe(true)
		local hrp = root :: BasePart
		local heater0 = profile.heater
		local cap0 = Economy.COLLECTION_CAP
		local restoreRewards = require(script.Parent.QaRewards).begin(p)
		local block
		local ok, err = pcall(function()
			local starter = Biomes.starter.id
			block = Ice.spawnBlock(
				starter,
				"qa",
				IceLogic.rollClass(starter, "small", Random.new(17), 0),
				hrp.CFrame * CFrame.new(0, -3, -7),
				`qa{p.UserId}#a6`,
				p
			)
			profile.heater = 1
			local face = FocusFrame.pickFace(block.part.CFrame, block.part.Size, hrp.Position)
			t.expect((Ice.handlers.begin(p, block.id, face))).toBe(true)
			-- every line of every layer closed, as after an honest trace
			local m = block.melt
			for _, lines in m.layers do
				for _, l in lines do
					for j in l.melt do
						l.melt[j] = 1
					end
					l.open = 0
				end
			end
			TraceLogic.settle(m)
			t.expect(TraceLogic.complete(m)).toBe(true)
			Economy.COLLECTION_CAP = Pets.count(profile)
			t.expect((Ice.handlers.update(p, block.id, 1, m.layer, m.contact, nil, nil))).toBe(true)
			t.expect(block.cracked == true).toBe(false)
			t.expect(Ice.get(block.id)).toBe(block)
			Economy.COLLECTION_CAP = cap0
			t.expect((Ice.handlers.update(p, block.id, 2, m.layer, m.contact, nil, nil))).toBe(true)
			t.expect(block.cracked).toBe(true)
		end)
		Economy.COLLECTION_CAP = cap0
		profile.heater = heater0
		if block and Ice.get(block.id) then
			Ice.releaseFor(p)
			Ice.remove(block)
		end
		restoreRewards()
		if not ok then
			error(err, 0)
		end
	end)

	-- Codex audit 2026-12-04 (High): personal block ids ("refrozen", "qa" + UserId + "#" + id)
	-- were longer than the trace handlers' 20-character cap, so their owners could never thaw them
	t.test("personal block ids pass the trace handlers' length check", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Ice = require(ServerScriptService.Server.Systems.Ice) :: any
		for _, kind in { "refrozen", "qa" } do
			for _, uid in { p.UserId, 999999999999999 } do
				local id = Ice.personalId(kind, uid)
				t.expect(#id <= Ice.MAX_BLOCK_ID).toBe(true)
				local ok, why = Ice.handlers.begin(p, id, 1) -- no such block: refused, but never as "args"
				t.expect(ok).toBe(false)
				t.expect(why ~= "args").toBe(true)
			end
		end
		t.expect((Ice.handlers.begin(p, string.rep("x", Ice.MAX_BLOCK_ID + 1), 1))).toBe(false)
	end)

	t.test("R5 a server correction releases the player's reservation and resets its progress", function()
		local p = QaTarget.player()
		if not RunService:IsRunning() or not p then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService.Server
		local Ice = require(Server.Systems.Ice) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		t.expect(root ~= nil).toBe(true)
		local hrp = root :: BasePart
		local home = hrp.CFrame
		PlayerData.markQA(p)
		local block
		local ok, err = pcall(function()
			local starter = Biomes.starter.id
			block = Ice.spawnBlock(
				starter,
				"qa",
				IceLogic.rollClass(starter, "small", Random.new(5), 0),
				home * CFrame.new(0, -3, -7),
				`qa{p.UserId}#r5`,
				p
			)
			local face = FocusFrame.pickFace(block.part.CFrame, block.part.Size, hrp.Position)
			t.expect((Ice.handlers.begin(p, block.id, face))).toBe(true)
			t.expect(block.reservedBy).toBe(p)
			block.melt.layers[1][1].melt[1] = 0.5
			t.expect(Movement.returnTo(p, hrp.Position, "test")).toBe(true)
			t.expect(block.reservedBy).toBe(nil)
			t.expect(block.melt).toBe(nil)
			t.expect(block.part:GetAttribute("Progress")).toBe(0)
		end)
		hrp.CFrame = home
		Movement.reset(p)
		if block and Ice.get(block.id) then
			Ice.releaseFor(p)
			Ice.remove(block)
		end
		if not ok then
			error(err, 0)
		end
	end)
end
