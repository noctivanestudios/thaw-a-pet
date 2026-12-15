--!strict
-- Seam mechanics, spec rev 92 (docs/notes/ZON-05.md, docs/notes/ZON-09.md): Coral shell blocks (R29)
-- and Sanctuary rite seams and the Sun Gate (R34), against rev 69 layers and lines.
-- Unit: the shell roll's rate per zone and class; a shell block's staged layout (the first ceil(n/2)
-- lines in layout order close first, the rest are the next stage) with the plain block's lines, need,
-- width and R14 base time; an honest hand never touches an inner line while the shell stands, Twin
-- Beam included; rite blocks are the Sanctuary's Large, Titan and Core blocks; one line lit per
-- working beam, in layout order, the next lights when one closes; a beam on an unlit line melts
-- nothing; the Sun Gate's rays and Sunkeeper from fixture albums.
-- Engine (Play with a player, t.skip otherwise): a forged report on an inner line of a shell block is
-- refused (reason shell) and advances nothing, then taken once the shell is done; a forged report on
-- an unlit line of a rite block is refused (reason rite), advances nothing and grants nothing; a
-- re-frozen block of a shell prize is plain.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Biomes = require(Shared.Config.Biomes) :: any
local Rarities = require(Shared.Config.Rarities) :: any
local IceClasses = require(Shared.Config.IceClasses) :: any
local Pets = require(Shared.Config.Pets) :: any
local Titles = require(Shared.Config.Titles) :: any
local Trace = require(Shared.Config.Trace) :: any
local IceLogic = require(Shared.Logic.IceLogic) :: any
local TraceLogic = require(Shared.Logic.TraceLogic) :: any
local ThawAssist = require(Shared.Logic.ThawAssist) :: any
local SunGateLogic = require(Shared.Logic.SunGateLogic) :: any
local TitleLogic = require(Shared.Logic.TitleLogic) :: any
local TraceHand = require(script.Parent.TraceHand) :: any

local SIZE = Vector3.new(6, 4, 4)

-- Rarities a class can roll (its weight > 0).
local function rarities(cls: any): { any }
	local out = {}
	for _, r in Rarities.list do
		if (cls.weights[r.tier] or 0) > 0 then
			table.insert(out, r)
		end
	end
	return out
end

-- The thaw of a block from its attributes at the first heater that meets its need (as Seams.spec).
local function thawOf(biome: string, cls: string, rarity: string, seed: number, shell: boolean?): any
	local need = IceLogic.requiredHeat(biome, cls)
	local tier = IceLogic.heaterFor(need) or 1
	local attrs = {
		Rarity = rarity,
		Seed = seed,
		Class = cls,
		Heat = need,
		ThawFactor = 1,
		Biome = biome,
		Shell = if shell then true else nil,
	}
	return IceLogic.thawFromAttributes(attrs, IceLogic.heaterHeat(tier), 1, 1, ThawAssist.player({}), SIZE, 1)
end

local function stateOf(th: any, twin: boolean?): any
	return TraceLogic.state(th.layers, th.scale, th.need, TraceLogic.serverContact(th.thick, th.zone), twin, th.initial)
end

local function sameSeam(a: any, b: any): boolean
	if a == nil or b == nil or #a.points ~= #b.points or a.length ~= b.length then
		return false
	end
	for i, p in a.points do
		if b.points[i] ~= p then
			return false
		end
	end
	return true
end

local function untouched(l: any): boolean
	for _, m in l.melt do
		if m > 0 then
			return false
		end
	end
	return true
end

-- An album with every species of the biomes at `complete` (Biomes.list indices) discovered, and
-- all but one of `partial`'s.
local function album(complete: { number }, partial: number?): { [string]: any }
	local out = {}
	for k, b in Biomes.list do
		local all = Pets.byBiome[b.id] or {}
		local take = if table.find(complete, k) then #all elseif k == partial then #all - 1 else 0
		for i = 1, take do
			out[all[i].id] = { d = true, v = { base = true } }
		end
	end
	return out
end

return function(t: any)
	t.test("ZON-05-AC1 shell roll: 25 % of Coral Medium and larger slots, never Small or another zone", function()
		local rng = Random.new(2905)
		local N = 100000
		for _, cls in IceClasses.list do
			local n = 0
			for _ = 1, N do
				if IceLogic.rollShell("coral", cls.id, rng) then
					n += 1
				end
			end
			if cls.order >= IceLogic.SHELL_FROM then
				t.expect(`{cls.id}:{math.abs(n / N - 0.25) <= 0.005}`).toBe(`{cls.id}:true`)
			else
				t.expect(`{cls.id}:{n}`).toBe(`{cls.id}:0`)
			end
		end
		for _, b in Biomes.list do
			if b.id ~= "coral" then
				for _, cls in IceClasses.list do
					local n = 0
					for _ = 1, 2000 do
						if IceLogic.rollShell(b.id, cls.id, rng) then
							n += 1
						end
					end
					t.expect(`{b.id}/{cls.id}:{n}`).toBe(`{b.id}/{cls.id}:0`)
				end
			end
		end
		-- only Coral carries the mechanic
		t.expect(IceLogic.hasMechanic("coral", "shell")).toBe(true)
		t.expect(IceLogic.hasMechanic("amber", "shell")).toBe(false)
	end)

	t.test("ZON-05 staged layout: the first ceil(n/2) lines are the shell; same lines, need, width and time", function()
		local blocks = 0
		for _, cls in IceClasses.list do
			if cls.order < IceLogic.SHELL_FROM then
				continue
			end
			for _, r in rarities(cls) do
				for seed = 1, 12 do
					local s = seed * 104729 + cls.order * 31 + r.tier
					local plain = thawOf("coral", cls.id, r.id, s, false)
					local shell = thawOf("coral", cls.id, r.id, s, true)
					t.expect(plain ~= nil and shell ~= nil).toBe(true)
					t.expect(plain.shell).toBe(0)
					local flatA, flatB = IceLogic.flat(plain.layout), IceLogic.flat(shell.staged)
					local n = #flatA
					t.expect(#flatB).toBe(n)
					for i, seam in flatA do
						t.expect(sameSeam(flatB[i], seam)).toBe(true) -- the same seams, layout order
					end
					-- the shell: whole layers holding exactly the first ceil(n/2) lines
					t.expect(shell.shell >= 1 and shell.shell < #shell.staged).toBe(true)
					local inShell = 0
					for k = 1, shell.shell do
						inShell += #shell.staged[k]
					end
					t.expect(`{n}:{inShell}`).toBe(`{n}:{math.ceil(n / 2)}`)
					t.expect(#shell.staged == #plain.layout or #shell.staged == #plain.layout + 1).toBe(true)
					-- R29: same work (seconds per spot over the same lines) and R14 base time
					t.expect(shell.need).toBe(plain.need)
					t.expect(shell.width).toBe(plain.width)
					t.expect(shell.base).toBe(plain.base)
					t.expect(shell.thick).toBe(plain.thick)
					local la = TraceLogic.screenLength(IceLogic.flat(plain.layers), plain.scale)
					local lb = TraceLogic.screenLength(IceLogic.flat(shell.layers), shell.scale)
					t.expect(math.abs(la - lb) <= 1e-9 * math.max(1, la)).toBe(true)
					blocks += 1
				end
			end
		end
		t.expect(blocks > 0).toBe(true)
		-- not a shell block, or nothing to split: the layout as it is
		local one = { { IceLogic.flat(IceLogic.layout("common", 1, "small", "coral"))[1] } }
		local same, k = IceLogic.stages(one, true)
		t.expect(same == one and k == 0).toBe(true)
	end)

	t.test(
		"ZON-05-AC2 shell: an honest hand (Twin Beam too) never melts an inner line while the shell stands",
		function()
			local checked = 0
			local worst, worstS = 0, 0
			for _, cls in { "medium", "large", "titan", "core" } do
				for seed = 1, 6 do
					local s = seed * 7919 + #cls
					local th = thawOf("coral", cls, "rare", s, true)
					local plain = thawOf("coral", cls, "rare", s, false)
					for _, twin in { false, true } do
						local m = stateOf(th, twin)
						local hand = TraceHand.new()
						local used = 0
						while used < 600 and not TraceLogic.complete(m) do
							local u, v, d = TraceHand.next(m, hand, 1 / 60)
							TraceLogic.sample(m, u, v, d)
							if d ~= Trace.START then
								used += d
							end
							if m.layer <= th.shell then
								for k = th.shell + 1, #m.layers do
									for _, l in m.layers[k] do
										if not untouched(l) then
											error(`{cls} seed {s}: inner line melted at layer {m.layer}`)
										end
									end
								end
							end
						end
						t.expect(TraceLogic.complete(m)).toBe(true)
						if not twin then
							-- the honest hand's time against the plain block's (the shell adds one stage
							-- change; logged, R29's work and R14 time are checked exactly above)
							local p = stateOf(plain, false)
							local usedP = TraceHand.trace(p, { seconds = 600 })
							worst = math.max(worst, math.abs(used - usedP) / usedP)
							worstS = math.max(worstS, used - usedP)
						end
						checked += 1
					end
				end
			end
			print(
				`[ZON-05] honest hand, shell vs plain: worst {math.floor(worst * 1000) / 10} %, most added {math.floor(
					worstS * 100
				) / 100} s`
			)
			t.expect(worstS <= 0.4 + 1e-9).toBe(true) -- at most the one stage change (R29: 0.4 s, no extra work)
			t.expect(checked).toBe(48)
		end
	)

	t.test("ZON-09-AC1 rite blocks: Sanctuary Large, Titan and Core; one lit line per beam, in layout order", function()
		for _, b in Biomes.list do
			for _, cls in IceClasses.list do
				local want = b.id == "sanctum" and cls.order >= 3
				t.expect(`{b.id}/{cls.id}:{IceLogic.isRite(b.id, cls.id)}`).toBe(`{b.id}/{cls.id}:{want}`)
			end
		end
		t.expect(IceLogic.riteLit(false)).toBe(1)
		t.expect(IceLogic.riteLit(true)).toBe(2)
		t.expect(IceLogic.riteLit(false, 1)).toBe(2)
		t.expect(IceLogic.riteLit(true, 1)).toBe(3)
		t.expect(IceLogic.riteLit(false, -4)).toBe(1)
		-- a Sanctuary Large block whose first layer has three or more lines
		local th, seed = nil, 0
		for s = 1, 400 do
			local c = thawOf("sanctum", "large", "epic", s * 6151, false)
			if c and #c.layers[1] >= 3 then
				th, seed = c, s * 6151
				break
			end
		end
		t.expect(th ~= nil).toBe(true)
		t.expect(th.rite).toBe(true)
		t.expect(th.shell).toBe(0)
		-- 1 beam: line 1 lit, the rest dim
		local m = stateOf(th, false)
		TraceLogic.setLit(m, IceLogic.riteLit(false))
		t.expect(TraceLogic.dim(m, 1)).toBe(false)
		t.expect(TraceLogic.dim(m, 2) and TraceLogic.dim(m, 3)).toBe(true)
		-- out of order: a beam held on line 2 melts nothing, and the report is one on unlit lines only
		local l2 = m.layers[1][2]
		local u, v = TraceHand.at(m, 1, 2, l2.length / 2)
		local flat = { u, v, Trace.START }
		for _ = 1, 40 do
			table.insert(flat, u)
			table.insert(flat, v)
			table.insert(flat, 0.05)
		end
		t.expect(TraceLogic.unlitOnly(m, flat)).toBe(true)
		for i = 1, #flat, 3 do
			TraceLogic.sample(m, flat[i], flat[i + 1], flat[i + 2])
		end
		t.expect(TraceLogic.progress(m)).toBe(0)
		t.expect(untouched(l2)).toBe(true)
		-- a report on the lit line is not one on unlit lines
		local u1, v1 = TraceHand.at(m, 1, 1, m.layers[1][1].length / 2)
		t.expect(TraceLogic.unlitOnly(m, { u1, v1, Trace.START, u1, v1, 0.05 })).toBe(false)
		-- in order: the honest hand closes line 1, which lights line 2 (line 3 stays dim)
		local hand = TraceHand.new()
		local guard = 0
		while m.layers[1][1].open > 0 and guard < 60 * 120 do
			local hu, hv, d = TraceHand.next(m, hand, 1 / 60)
			TraceLogic.sample(m, hu, hv, d)
			guard += 1
		end
		t.expect(m.layers[1][1].open <= 0).toBe(true)
		t.expect(TraceLogic.dim(m, 2)).toBe(false)
		t.expect(TraceLogic.dim(m, 3)).toBe(#m.layers[1] >= 3 and m.layers[1][3].open > 0)
		-- the lit count travels with the server's snapshot (traceSync)
		local copy = stateOf(th, false)
		TraceLogic.restore(copy, TraceLogic.snapshot(m))
		t.expect(copy.lit).toBe(1)
		-- 2 beams (Twin Beam): lines 1 and 2 lit, the second spot melts line 2, line 3 stays whole
		local twin = stateOf(th, true)
		TraceLogic.setLit(twin, IceLogic.riteLit(true))
		t.expect(TraceLogic.dim(twin, 2)).toBe(false)
		t.expect(TraceLogic.dim(twin, 3)).toBe(true)
		-- (while lines 1 and 2 are both open: once one closes, line 3 lights)
		local th2 = TraceHand.new()
		local spilled, early = false, false
		local tl = twin.layers[1]
		for _ = 1, 60 * 30 do
			if tl[1].open <= 0 or tl[2].open <= 0 then
				break
			end
			local hu, hv, d = TraceHand.next(twin, th2, 1 / 60)
			TraceLogic.sample(twin, hu, hv, d)
			if tl[1].open > 0 and tl[2].open > 0 then
				spilled = spilled or (th2.k == 1 and not untouched(tl[2]))
				early = early or not untouched(tl[3])
			end
		end
		t.expect(spilled).toBe(true)
		t.expect(early).toBe(false)
		-- 3 beams (Twin Beam and a co-thaw helper): line 3 lit too
		local three = stateOf(th, true)
		TraceLogic.setLit(three, IceLogic.riteLit(true, 1))
		t.expect(TraceLogic.dim(three, 3)).toBe(false)
		-- the same lines, work and time as a plain block: lighting removes nothing and the honest hand
		-- (one beam, layout order) takes the same time on the lit block as with every line lit
		local lit1 = stateOf(th, false)
		TraceLogic.setLit(lit1, 1)
		local plain = stateOf(th, false)
		local a = TraceHand.trace(lit1, { seconds = 600 })
		local b = TraceHand.trace(plain, { seconds = 600 })
		t.expect(TraceLogic.complete(lit1) and TraceLogic.complete(plain)).toBe(true)
		print(`[ZON-09] seed {seed}: lit 1 {math.floor(a * 100) / 100} s, all lit {math.floor(b * 100) / 100} s`)
		t.expect(math.abs(a - b) <= 0.01 * b).toBe(true)
	end)

	t.test("ZON-09-AC3 Sun Gate: one ray per complete Bestiary biome; Sunkeeper at 8 by the title rule", function()
		t.expect(#Biomes.list).toBe(SunGateLogic.RAYS)
		for _, case in
			{
				{ complete = {}, n = 0 },
				{ complete = { 1, 4, 7 }, n = 3 },
				{ complete = { 1, 2, 3, 4, 5, 6, 7, 8 }, n = 8 },
			}
		do
			local partial = if case.n < 8 then (if table.find(case.complete, 2) then 5 else 2) else nil
			local profile = { album = album(case.complete, partial) }
			local lit = SunGateLogic.lit(profile.album)
			for k = 1, SunGateLogic.RAYS do
				t.expect(`{case.n}:{k}:{lit[k]}`).toBe(`{case.n}:{k}:{table.find(case.complete, k) ~= nil}`)
			end
			t.expect(SunGateLogic.count(profile.album)).toBe(case.n)
			t.expect(TitleLogic.biomesComplete(profile)).toBe(case.n)
			t.expect(`{case.n}:{TitleLogic.earned(profile, Titles.byId.sunkeeper)}`).toBe(`{case.n}:{case.n == 8}`)
		end
		-- the title comes from the album rule alone (R23, R34): nothing about it is a product
		t.expect(Titles.byId.sunkeeper.rule.kind).toBe("biomes")
		t.expect(Titles.byId.sunkeeper.rule.count).toBe(SunGateLogic.RAYS)
		t.expect(SunGateLogic.count(nil)).toBe(0)
		t.expect(SunGateLogic.count("junk")).toBe(0)
	end)

	-- Studio round 5: the Shell / Rite tag drew ice-white text on a pale coral pill (~1.5:1). The tag's
	-- colours are Theme tokens with WCAG text contrast (>= 4.5:1), and the chip draws with them.
	t.test("ZON-05/ZON-09 chip mark: Shell and Rite read on their tag (contrast >= 4.5:1)", function()
		local Theme = require(Shared.Theme) :: any
		local ratio = Theme.contrast(Theme.chipMark.text, Theme.chipMark.fill)
		t.expect(`{math.floor(ratio * 10) / 10}:{ratio >= 4.5}`).toBe(`{math.floor(ratio * 10) / 10}:true`)
		-- the old pill fails the same check (the check can fail)
		t.expect(Theme.contrast(Theme.chipMark.text, Color3.fromRGB(242, 199, 184)) < 2).toBe(true)
		t.expect(Theme.contrast(Theme.palette.text, Theme.palette.panel) >= 4.5).toBe(true)
		local fs: any = nil
		pcall(function()
			fs = (require :: any)("@lune/fs")
		end)
		if not fs then
			return -- the source check runs offline only
		end
		local code = fs.readFile("src/client/Controllers/IceController.luau")
		local tag = string.match(code, 'tag%.Name = "Mark"(.-)tag%.Parent') or ""
		t.expect(string.find(tag, "tag.BackgroundColor3 = Theme.chipMark.fill", 1, true) ~= nil).toBe(true)
		t.expect(string.find(tag, "tag.TextColor3 = Theme.chipMark.text", 1, true) ~= nil).toBe(true)
	end)

	-- ZON-05-AC2 / ZON-09-AC2 (engine): forged reports through the server's handlers.
	t.test(
		"ZON-05-AC2 / ZON-09-AC2 engine: inner and unlit lines are refused (shell, rite); nothing advances",
		function()
			local p = QaTarget.player()
			if not RunService:IsRunning() or not p then
				t.skip("needs Play with a player")
			end
			local Server = ServerScriptService:WaitForChild("Server")
			local Ice = require(Server.Systems.Ice) :: any
			local Rewards = require(Server.Systems.Rewards) :: any
			local PlayerData = require(Server.Data.PlayerData) :: any
			local FocusFrame = require(Shared.Logic.FocusFrame) :: any
			local EconomyData = require(Shared.Config.EconomyData) :: any
			local profile = PlayerData.get(p)
			local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			t.expect(profile ~= nil and root ~= nil).toBe(true)
			local hrp = root :: BasePart
			local heater0 = profile.heater
			PlayerData.markQA(p)
			local made = {}
			local ok, err = pcall(function()
				profile.heater = #EconomyData.heaters -- every class thawable here
				local rng = Random.new(9205)
				local function spawn(biome: string, cls: string, sh: boolean, key: string): any
					local roll = IceLogic.rollClass(biome, cls, rng, 0)
					roll.sh = sh
					local block =
						Ice.spawnBlock(biome, "qa", roll, hrp.CFrame * CFrame.new(0, -3, -7), `qa{p.UserId}#{key}`, p)
					table.insert(made, block)
					return block
				end
				local function report(block: any, layer: number, k: number): (boolean?, string?)
					local m = block.melt
					local l = m.layers[layer][k]
					local u, v = TraceHand.at(m, layer, k, l.length / 2)
					local flat = { u, v, Trace.START }
					for _ = 1, 8 do
						table.insert(flat, u)
						table.insert(flat, v)
						table.insert(flat, 0.05)
					end
					-- the next report number of the reserver's cursor (the block): a repeated seq is a stale
					-- report the server refuses with "args" (Studio round 5: the inner report reused seq 1)
					return Ice.handlers.update(p, block.id, block.seq + 1, layer, m.contact, flat, nil)
				end

				-- shell: a Coral Medium
				local shell = spawn("coral", "medium", true, "zon05")
				t.expect(shell.shell).toBe(true)
				t.expect(shell.part:GetAttribute("Shell")).toBe(true)
				local face = FocusFrame.pickFace(shell.part.CFrame, shell.part.Size, hrp.Position)
				t.expect((Ice.handlers.begin(p, shell.id, face))).toBe(true)
				local thaw = shell.thaw
				t.expect(thaw.shell >= 1).toBe(true)
				task.wait(0.6)
				local okA, whyA = report(shell, thaw.shell + 1, 1)
				t.expect(`{okA}:{whyA}`).toBe("false:shell")
				t.expect(TraceLogic.progress(shell.melt)).toBe(0)
				-- the shell done (the server's own state traced by an honest hand): an inner report is taken
				local m = shell.melt
				local hand = TraceHand.new()
				local guard = 0
				while m.layer <= thaw.shell and guard < 60 * 300 do
					local u, v, d = TraceHand.next(m, hand, 1 / 60)
					TraceLogic.sample(m, u, v, d)
					guard += 1
				end
				t.expect(m.layer > thaw.shell).toBe(true)
				task.wait(0.3)
				local okB, whyB = report(shell, m.layer, 1)
				t.expect(`{okB}:{whyB}`).toBe("true:nil")
				Ice.releaseFor(p)

				-- a re-frozen block of a shell prize is plain
				local prize = Rewards.create(
					p,
					{ sp = shell.roll.sp, rarity = shell.roll.rarity, sz = 1, va = "normal", sh = true },
					"qa"
				)
				local refrozen = Ice.spawnRefrozen(p, prize, hrp.CFrame * CFrame.new(8, -3, -14), "coral")
				if refrozen then
					table.insert(made, refrozen)
					t.expect(refrozen.shell).toBe(false)
					t.expect(refrozen.part:GetAttribute("Shell")).toBe(nil)
				end

				-- rite: a Sanctuary Large
				local rite = spawn("sanctum", "large", false, "zon09")
				-- The prize RNG does not control spawnBlock's layout. A valid one-line first
				-- layer has no unlit target. Use the six-line fixture for this refusal test.
				rite.seed = 113425076
				rite.layout = IceLogic.layout(rite.roll.rarity, rite.seed, rite.cls, "sanctum")
				rite.part:SetAttribute("Seed", rite.seed)
				local faceR = FocusFrame.pickFace(rite.part.CFrame, rite.part.Size, hrp.Position)
				t.expect((Ice.handlers.begin(p, rite.id, faceR))).toBe(true)
				local mr = rite.melt
				t.expect(rite.thaw.rite).toBe(true)
				t.expect(mr.lit).toBe(IceLogic.riteLit(mr.twin))
				t.expect(#mr.layers[1] > mr.lit).toBe(true)
				task.wait(0.6)
				local okC, whyC = report(rite, 1, mr.lit + 1)
				t.expect(`{okC}:{whyC}`).toBe("false:rite")
				t.expect(TraceLogic.progress(mr)).toBe(0)
				t.expect(rite.cracked).toBe(false)
				t.expect(rite.prize).toBe(nil)
			end)
			profile.heater = heater0
			for _, b in made do
				Ice.releaseFor(p)
				Ice.remove(b)
			end
			if not ok then
				error(err, 0)
			end
		end
	)
end
