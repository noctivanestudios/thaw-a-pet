--!strict
-- ZON-01: zone unlocks at frost barriers, the R13 presence check and walking guides.
-- AC2 (unit): ZoneAction "travel", an unlock of a locked non-adjacent zone and garbage are refused
-- with a reason and change nothing; no remote can move a character; the presence decision returns
-- a player in a locked zone to the last safe spot in an allowed area. AC1 (data half): unlock
-- conditions and prices, the unlock cards (state, price, shortfall: the barrier prompt's toast; no
-- Zones screen since 2026-12-04), guide routes through the gates and arrival.
-- Engine tests (Play with a player, t.skip otherwise): AC2 (a) the server handler with a
-- stationary player, AC2 (b) the 1 Hz loop returning a QA-moved player within 2 s, and the AC1
-- server half of unlocking Amber with 1,000 Coins (spec rev 136; rev 122: 1,300; was 1,500). The barrier melt per player and the trails need
-- a two-player playtest (docs/notes/ZON-01.md). Rev 141 (out of the world; the pure rule is
-- tests/WorldLimits.spec): the 1 Hz loop returns a player QA-teleported past a wall after the grace
-- and within 3 s, and never while the grace runs.

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyData = require(Shared.Config.EconomyData) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local UiText = require(Shared.Config.UiText) :: any
local HubLayout = require(Shared.HubLayout) :: any
local Net = require(Shared.Net) :: any
local ZoneLogic = require(Shared.Logic.ZoneLogic) :: any
local PetsConfig = require(Shared.Config.Pets) :: any

-- Spec rev 150: an album with every species found, so the species gate (tests/ZoneGate.spec) never holds
-- these cases back; the gate's own refusals are tested there.
local function allFound(): { [string]: any }
	local a: { [string]: any } = {}
	for _, sp in PetsConfig.list do
		a[sp.id] = { d = true }
	end
	return a
end

local function profile(fields: { [string]: any }): { [string]: any }
	local p: { [string]: any } = {
		coins = 1e6,
		heater = 1,
		zones = { [Biomes.list[1].id] = true },
		stats = {},
		album = allFound(),
	}
	for k, v in fields do
		p[k] = v
	end
	return p
end

local function snapshot(p: { [string]: any }): string
	local keys = {}
	for k, v in p.zones do
		table.insert(keys, `{k}={tostring(v)}`)
	end
	table.sort(keys)
	return `{tostring(p.coins)}|{table.concat(keys, ",")}`
end

local function flat(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function same(a: Vector3?, b: Vector3?): boolean
	return a ~= nil and b ~= nil and (a - b).Magnitude < 1e-6
end

return function(t: any)
	local birch, amber, coral = Biomes.list[1], Biomes.list[2], Biomes.list[3]
	local sanctum = Biomes.list[#Biomes.list]

	-- AC2 (a), pure: every refused request has a reason and changes nothing ---------------------------
	t.test(
		"ZON-01-AC2 ZoneAction: travel, far unlock and garbage are refused with a reason, nothing changes",
		function()
			local cases: { { n: number, a: { any }, want: string } } = {
				{ n = 2, a = { "travel", amber.id }, want = "no travel" },
				{ n = 2, a = { "travel", sanctum.id }, want = "no travel" },
				{ n = 1, a = { "travel" }, want = "no travel" },
				{ n = 2, a = { "unlock", coral.id }, want = "order" }, -- locked, not adjacent
				{ n = 2, a = { "unlock", sanctum.id }, want = "order" },
				{ n = 0, a = {}, want = "args" },
				{ n = 2, a = { nil, amber.id }, want = "args" },
				{ n = 2, a = { 5, amber.id }, want = "args" },
				{ n = 2, a = { {}, amber.id }, want = "args" },
				{ n = 2, a = { 0 / 0, amber.id }, want = "args" },
				{ n = 2, a = { true, amber.id }, want = "args" },
				{ n = 2, a = { "UNLOCK", amber.id }, want = "option" },
				{ n = 2, a = { "buy", amber.id }, want = "option" },
				{ n = 2, a = { "unlock", nil }, want = "args" },
				{ n = 2, a = { "unlock", 2 }, want = "args" },
				{ n = 2, a = { "unlock", math.huge }, want = "args" },
				{ n = 2, a = { "unlock", "" }, want = "args" },
				{ n = 2, a = { "unlock", string.rep("a", 5000) }, want = "args" },
				{ n = 2, a = { "unlock", { amber.id } }, want = "args" },
				{ n = 2, a = { "unlock", "lava" }, want = "option" },
				{ n = 2, a = { "unlock", birch.id }, want = "stale" }, -- already open
				{ n = 3, a = { "unlock", amber.id, "extra" }, want = "args" },
				{ n = 3, a = { "unlock", amber.id, Vector3.new(0, 0, -900) }, want = "args" },
			}
			for i, c in cases do
				local p = profile({})
				local before = snapshot(p)
				local ok, reason, zoneId, price = ZoneLogic.request(p, c.a[1], c.a[2], math.max(0, c.n - 2))
				t.expect(`{i}:{tostring(ok)}:{tostring(reason)}`).toBe(`{i}:false:{c.want}`)
				t.expect(zoneId).toBe(nil)
				t.expect(price).toBe(nil)
				t.expect(snapshot(p)).toBe(before)
			end
			-- the only accepted request: the next zone with enough Coins (the server spends and applies)
			local p = profile({ coins = 1000 })
			local ok, reason, zoneId, price = ZoneLogic.request(p, "unlock", amber.id, 0)
			t.expect(ok).toBe(true)
			t.expect(reason).toBe(nil)
			t.expect(zoneId).toBe(amber.id)
			t.expect(price).toBe(1000)
			t.expect(snapshot(p)).toBe(snapshot(profile({ coins = 1000 })))
			-- short of Coins, or a broken balance
			t.expect(select(2, ZoneLogic.request(profile({ coins = 999 }), "unlock", amber.id, 0)))
				.toBe("not enough coins")
			t.expect(select(2, ZoneLogic.request(profile({ coins = 0 / 0 }), "unlock", amber.id, 0)))
				.toBe("not enough coins")
			t.expect(select(2, ZoneLogic.request(profile({ coins = 1e6, zones = {} }), "unlock", amber.id, 0)))
				.toBe("order")
		end
	)

	t.test("ZON-01-AC2 no remote moves a character: no travel remote, ZoneAction only unlocks", function()
		for _, list in { Net.EVENTS, Net.UNRELIABLE, Net.FUNCTIONS } do
			for _, name in list do
				local l = string.lower(name)
				t.expect(`{name}:{tostring(string.find(l, "travel") ~= nil or string.find(l, "teleport") ~= nil)}`)
					.toBe(`{name}:false`)
			end
		end
		t.expect(table.find(Net.EVENTS, "ZoneAction") ~= nil).toBe(true)
		local actions = {}
		for k in ZoneLogic.ACTIONS do
			table.insert(actions, k)
		end
		t.expect(table.concat(actions, ",")).toBe("unlock")
		-- a refusal reason is shown to the player unless it is a quiet one (Net/Guard)
		local quiet = { args = true, stale = true, moved = true, rate = true }
		for _, reason in { "no travel", "order", "option", "not enough coins", "cooldown" } do
			t.expect(`{reason}:{tostring(quiet[reason] or UiText.reason[reason] ~= nil)}`).toBe(`{reason}:true`)
		end
	end)

	-- AC2 (b), pure: the presence decision ---------------------------------------------------------------
	t.test("ZON-01-AC2 R13 presence: a player in a locked zone goes back to the last allowed area", function()
		local open = { [birch.id] = true }
		local inBirch = HubLayout.zoneArrival(birch.id).Position
		local inAmber = HubLayout.zoneArrival(amber.id).Position
		local inSanctum = HubLayout.zoneArrival(sanctum.id).Position
		local lobby = Vector3.new(0, 3, 40)
		local border = Vector3.new(0, 3, ZoneLogic.gateZ(amber.index) - 6) -- behind Amber's barrier
		local home = HubLayout.base(1).spawn.Position
		t.expect(ZoneLogic.areaAt(inBirch)).toBe(birch.id)
		t.expect(ZoneLogic.areaAt(inAmber)).toBe(amber.id)
		t.expect(ZoneLogic.areaAt(border)).toBe(nil)
		t.expect(ZoneLogic.inLobby(lobby)).toBe(true)
		-- allowed: stay; the lobby and unlocked zones become the last safe spot
		local target, last = ZoneLogic.presence(inBirch, open, nil, home)
		t.expect(target).toBe(nil)
		t.expect(same(last, inBirch)).toBe(true)
		target, last = ZoneLogic.presence(lobby, open, inBirch, home)
		t.expect(target).toBe(nil)
		t.expect(same(last, lobby)).toBe(true)
		-- a border passage is allowed but never a spot to return to
		target, last = ZoneLogic.presence(border, open, inBirch, home)
		t.expect(target).toBe(nil)
		t.expect(same(last, inBirch)).toBe(true)
		-- locked Amber (walked in, or moved by QA): back to the last safe spot in Birch
		target, last = ZoneLogic.presence(inAmber, open, inBirch, home)
		t.expect(same(target, inBirch)).toBe(true)
		t.expect(ZoneLogic.areaAt(target)).toBe(birch.id)
		t.expect(same(last, inBirch)).toBe(true)
		-- far down the chain: the same
		target = ZoneLogic.presence(inSanctum, open, lobby, home)
		t.expect(same(target, lobby)).toBe(true)
		-- no safe spot yet, or the last one was locked again: home (the pen)
		target, last = ZoneLogic.presence(inAmber, open, nil, home)
		t.expect(same(target, home)).toBe(true)
		t.expect(last).toBe(nil)
		target = ZoneLogic.presence(inAmber, open, inAmber, home)
		t.expect(same(target, home)).toBe(true)
		-- once Amber is unlocked the same spot is fine
		target, last = ZoneLogic.presence(inAmber, { [birch.id] = true, [amber.id] = true }, inBirch, home)
		t.expect(target).toBe(nil)
		t.expect(same(last, inAmber)).toBe(true)
		-- every return target is an allowed, safe spot
		for _, pos in { inBirch, lobby, home } do
			t.expect(ZoneLogic.safe(pos, open)).toBe(true)
		end
	end)

	-- AC1 (data): conditions, prices, cards ---------------------------------------------------------------
	t.test(
		"ZON-01-AC1 unlock conditions: previous zone, species gate, then the EconomyData price, through UnlockLogic",
		function()
			for i, b in Biomes.list do
				local conds = ZoneLogic.conditions(b)
				if i == 1 then
					t.expect(#conds).toBe(0)
				else
					t.expect(conds[1].kind).toBe("zone")
					t.expect(conds[1].id).toBe(Biomes.list[i - 1].id)
					t.expect(conds[#conds].kind).toBe("coins")
					t.expect(conds[#conds].amount).toBe(EconomyData.zones[i].unlock)
				end
			end
			-- the AC's numbers: Amber costs 1,000 (spec rev 136; rev 122: 1,300; was 1,500)
			t.expect(amber.unlock).toBe(1000)
			local ok, reason, price = ZoneLogic.check(profile({ coins = 1000 }), amber.id)
			t.expect(ok).toBe(true)
			t.expect(reason).toBe(nil)
			t.expect(price).toBe(1000)
			-- an extra condition on a zone (Biomes `requires`) is checked after the species gate, before the price
			local extra = table.clone(amber)
			extra.requires = { { kind = "heat", level = 2 } }
			local withExtra = ZoneLogic.conditions(extra)
			t.expect(#withExtra).toBe(4)
			t.expect(withExtra[2].kind).toBe("species") -- rev 150
			t.expect(withExtra[3].kind).toBe("heat")
		end
	)

	t.test("ZON-01 unlock cards: unlocked, next (price or shortfall) and far", function()
		local p = profile({ coins = 1000 })
		local c1 = ZoneLogic.card(p, birch.id)
		t.expect(c1.state).toBe("open")
		t.expect(c1.line).toBe("Unlocked")
		t.expect(c1.canGuide).toBe(true)
		local c2 = ZoneLogic.card(p, amber.id)
		t.expect(c2.state).toBe("next")
		t.expect(c2.line).toBe("Unlock for 1,000 Coins")
		t.expect(c2.affordable).toBe(true)
		t.expect(c2.need).toBe(nil)
		t.expect(c2.canGuide).toBe(true)
		local short = ZoneLogic.card(profile({ coins = 700 }), amber.id)
		t.expect(short.affordable).toBe(false)
		t.expect(short.reason).toBe("not enough coins")
		t.expect(short.need).toBe("Need 300 more")
		local c3 = ZoneLogic.card(p, coral.id)
		t.expect(c3.state).toBe("far")
		t.expect(c3.line).toBe("Unlock Amber Quarry first")
		t.expect(c3.canGuide).toBe(false)
		local both = profile({ coins = 0, zones = { [birch.id] = true, [amber.id] = true } })
		t.expect(coral.unlock).toBe(28000) -- ECO-02 price (EconomyData.json, spec rev 136; rev 122: 27,000; rev 41: 36,000)
		t.expect(ZoneLogic.card(both, coral.id).line).toBe("Unlock for 28K Coins")
		t.expect(ZoneLogic.card(both, amber.id).state).toBe("open")
	end)

	-- AC1 (guides): routes and arrival -----------------------------------------------------------------
	t.test("ZON-01-AC1 guides: the trail follows the gates to the pen or the zone entry, ends on arrival", function()
		local lobby = Vector3.new(0, 3, 40) -- the lobby plaza, away from the pens and the gate
		local open = { [birch.id] = true, [amber.id] = true }
		t.expect(ZoneLogic.chainIndex(lobby)).toBe(0)
		t.expect(ZoneLogic.chainIndex(HubLayout.zoneArrival(amber.id).Position)).toBe(2)
		t.expect(ZoneLogic.gateZ(1)).toBe(Biomes.LOBBY_EDGE_Z - Biomes.BORDER / 2)
		-- a guide to Amber's entry: through the lobby gate and Amber's (melted) barrier
		local toAmber = ZoneLogic.zoneTarget(amber.id, open)
		t.expect(toAmber.zone).toBe(amber.id)
		t.expect(same(toAmber.pos, HubLayout.zoneArrival(amber.id).Position)).toBe(true)
		local route = ZoneLogic.route(lobby, toAmber.pos)
		t.expect(#route).toBe(3)
		t.expect(same(route[1], ZoneLogic.gatePoint(1))).toBe(true)
		t.expect(same(route[2], ZoneLogic.gatePoint(2))).toBe(true)
		t.expect(same(route[3], toAmber.pos)).toBe(true)
		t.expect(route[2].Z < Biomes.exitZ(birch) and route[2].Z > Biomes.entryZ(amber)).toBe(true)
		-- Home from inside Amber: back through both gates to the pen
		local pen = ZoneLogic.penTarget(3)
		local back = ZoneLogic.route(HubLayout.zoneArrival(amber.id).Position, pen.pos)
		t.expect(#back).toBe(3)
		t.expect(same(back[1], ZoneLogic.gatePoint(2))).toBe(true)
		t.expect(same(back[2], ZoneLogic.gatePoint(1))).toBe(true)
		t.expect(same(back[3], pen.pos)).toBe(true)
		-- in the lobby already: straight to the pen
		t.expect(#ZoneLogic.route(lobby, pen.pos)).toBe(1)
		-- arrival: not from the plaza; at the pen front, inside the pen, inside Amber
		t.expect(ZoneLogic.arrived(lobby, pen)).toBe(false)
		t.expect(ZoneLogic.arrived(pen.pos + Vector3.new(0, 0, 3), pen)).toBe(true)
		t.expect(ZoneLogic.arrived(HubLayout.base(3).cframe.Position + Vector3.new(0, 3, 0), pen)).toBe(true)
		t.expect(ZoneLogic.arrived(HubLayout.base(4).spawn.Position, pen)).toBe(false)
		t.expect(ZoneLogic.arrived(lobby, toAmber)).toBe(false)
		t.expect(ZoneLogic.arrived(Vector3.new(30, 3, Biomes.entryZ(amber) - 1), toAmber)).toBe(true)
		t.expect(ZoneLogic.arrived(Vector3.new(0, 3, Biomes.entryZ(amber) + 6), toAmber)).toBe(false)
		-- no pen yet: the lobby centre spawn
		t.expect(same(ZoneLogic.penTarget(nil).pos, HubLayout.CENTER_SPAWN.Position)).toBe(true)
		-- the next locked zone: in front of its barrier (on the open side); further zones: no guide
		local onlyBirch = { [birch.id] = true }
		local toBarrier = ZoneLogic.zoneTarget(amber.id, onlyBirch)
		t.expect(toBarrier.zone).toBe(nil)
		t.expect(ZoneLogic.chainIndex(toBarrier.pos)).toBe(1)
		t.expect(ZoneLogic.allowed(toBarrier.pos, onlyBirch)).toBe(true)
		t.expect(flat(toBarrier.pos, ZoneLogic.gatePoint(2)) <= ZoneLogic.BARRIER_FRONT + 1e-6).toBe(true)
		-- the guide ends where the barrier's unlock prompt can be held (it is removed on arrival)
		local prompt = ZoneLogic.gatePoint(2) + Vector3.new(0, 0, ZoneLogic.PROMPT_OUT)
		local farthest = flat(toBarrier.pos, prompt) + toBarrier.radius
		t.expect(farthest < ZoneLogic.PROMPT_DISTANCE - 0.5).toBe(true)
		t.expect(ZoneLogic.arrived(toBarrier.pos + Vector3.new(0, 0, toBarrier.radius + 1), toBarrier)).toBe(false)
		t.expect(ZoneLogic.zoneTarget(coral.id, onlyBirch)).toBe(nil)
		t.expect(ZoneLogic.zoneTarget("lava", onlyBirch)).toBe(nil)
		-- every gate point is the centre of its gate and lies outside every zone footprint
		for i = 1, #Biomes.list do
			local g = ZoneLogic.gatePoint(i)
			t.expect(g.X).toBe(Biomes.list[i].origin.X)
			t.expect(ZoneLogic.areaAt(g)).toBe(nil)
		end
	end)

	-- rev 40 (Codex audit 1.4): the server accepted an unlock from anywhere
	t.test("ZON-01 rev 40 an unlock counts only at that zone's frost barrier (ZoneLogic.atBarrier)", function()
		local stand = Vector3.new(0, 3, 0) -- a character's root stands about 3 studs above the floor
		for i = 2, #Biomes.list do
			local b = Biomes.list[i]
			local prompt = ZoneLogic.promptPoint(i)
			-- the prompt is where the client puts it: on the open side of the gate line
			t.expect(prompt.X).toBe(b.origin.X)
			t.expect(prompt.Y).toBe(ZoneLogic.PROMPT_HEIGHT)
			t.expect(prompt.Z > ZoneLogic.gateZ(i)).toBe(true)
			-- in front of the barrier (where the guide ends) and at the prompt's own reach: yes
			t.expect(ZoneLogic.atBarrier(ZoneLogic.barrierFront(i), b.id)).toBe(true)
			local edge = Vector3.new(prompt.X, 0, prompt.Z + ZoneLogic.PROMPT_DISTANCE) + stand
			t.expect(ZoneLogic.atBarrier(edge, b.id)).toBe(true)
			-- a few studs past that (latency, the hold) still counts; the zone's middle does not
			t.expect(ZoneLogic.atBarrier(edge + Vector3.new(0, 0, 4), b.id)).toBe(true)
			t.expect(ZoneLogic.atBarrier(Biomes.list[i - 1].origin + stand, b.id)).toBe(false)
			t.expect(ZoneLogic.atBarrier(prompt + Vector3.new(0, 0, ZoneLogic.UNLOCK_REACH + 1), b.id)).toBe(false)
			-- high above the gate is not at it
			t.expect(ZoneLogic.atBarrier(prompt + Vector3.new(0, ZoneLogic.UNLOCK_REACH + 1, 0), b.id)).toBe(false)
			-- another zone's barrier is not this one's
			local other = Biomes.list[if i < #Biomes.list then i + 1 else i - 1]
			t.expect(ZoneLogic.atBarrier(ZoneLogic.barrierFront(i), other.id)).toBe(false)
		end
		-- Birch's arrival point (where the old engine test unlocked Amber from) is far from Amber's barrier
		t.expect(ZoneLogic.atBarrier(HubLayout.zoneArrival(birch.id).Position, amber.id)).toBe(false)
		t.expect(ZoneLogic.atBarrier(ZoneLogic.barrierFront(2), "lava")).toBe(false)
		-- the guide's arrival radius ends inside the server's reach
		t.expect(ZoneLogic.BARRIER_FRONT + ZoneLogic.ARRIVE_BARRIER < ZoneLogic.UNLOCK_REACH).toBe(true)
	end)

	t.test("ZON-01 analytics: the unlock is a Zone sink, ZoneUnlocked and SecondZone exist", function()
		local Analytics = require(ServerScriptService:WaitForChild("Server"):WaitForChild("Analytics")) :: any
		t.expect(Analytics.SINKS.Zone).toBe(true)
		t.expect(Analytics.CUSTOM.ZoneUnlocked).toBe(true)
		t.expect(table.find(Analytics.FUNNEL, "SecondZone") ~= nil).toBe(true)
	end)

	-- Engine tests (Play with a player) -------------------------------------------------------------------
	local function engine(): (Player, { [string]: any })
		local p = QaTarget.player()
		local c = p and p.Character
		if not RunService:IsRunning() or not p or not c or not c:FindFirstChild("HumanoidRootPart") then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService:WaitForChild("Server")
		return p,
			{
				Zones = require(Server.Systems.Zones) :: any,
				Wallet = require(Server.Systems.Wallet) :: any,
				Movement = require(Server.Systems.Movement) :: any,
				PlayerData = require(Server.Data.PlayerData) :: any,
			}
	end

	-- runs `body` with the player's zones, Coins and position restored afterwards
	local function withRestore(p: Player, s: { [string]: any }, body: (prof: any, root: BasePart) -> ())
		local prof = s.PlayerData.get(p)
		t.expect(prof ~= nil).toBe(true)
		local character = p.Character :: Model
		local root = character:FindFirstChild("HumanoidRootPart") :: BasePart
		local saved = { zones = table.clone(prof.zones), cf = character:GetPivot() }
		local restore = require(script.Parent.QaRewards).begin(p)
		local ok, err = pcall(function()
			-- Unlock Amber and check the price of Coral. Other zones never
			-- need discoveries in these tests. Do not simulate a full album.
			local gates = require(Shared.Logic.ZoneGateLogic) :: any
			prof.album = {}
			for _, zone in { amber.id, coral.id } do
				local needed = gates.need(zone)
				local eligible = gates.set(gates.source(zone))
				for id in eligible do
					if needed == 0 then
						break
					end
					prof.album[id] = { d = true }
					needed -= 1
				end
			end
			body(prof, root)
		end)
		prof.zones = saved.zones
		restore()
		character:PivotTo(saved.cf)
		s.Movement.reset(p)
		if not ok then
			error(err, 0)
		end
	end

	t.test("ZON-01-AC2 (a) server: a stationary player's requests are refused, nothing moves or changes", function()
		local p, s = engine()
		withRestore(p, s, function(prof, root)
			prof.zones = { [birch.id] = true }
			s.Wallet.setForQA(p, 1e6)
			t.expect(s.Zones.moveForQA(p, birch.id) ~= nil).toBe(true)
			task.wait(1) -- stand still
			local before = root.Position
			local cases: { { n: number, a: { any }, want: string } } = {
				{ n = 2, a = { "travel", amber.id }, want = "no travel" },
				{ n = 2, a = { "travel", sanctum.id }, want = "no travel" },
				{ n = 2, a = { "unlock", coral.id }, want = "order" },
				{ n = 2, a = { "unlock", sanctum.id }, want = "order" },
				{ n = 0, a = {}, want = "args" },
				{ n = 2, a = { 0 / 0, amber.id }, want = "args" },
				{ n = 2, a = { "unlock", { amber.id } }, want = "args" },
				{ n = 2, a = { "unlock", string.rep("z", 5000) }, want = "args" },
				{ n = 2, a = { "unlock", "lava" }, want = "option" },
				{ n = 3, a = { "unlock", amber.id, Vector3.new(0, 0, -900) }, want = "args" },
			}
			for i, c in cases do
				local ok, why = s.Zones.handle(p, table.unpack(c.a, 1, c.n))
				t.expect(`{i}:{tostring(ok)}:{tostring(why)}`).toBe(`{i}:false:{c.want}`)
			end
			task.wait(0.3)
			t.expect(flat(root.Position, before) < 0.5).toBe(true)
			t.expect(ZoneLogic.areaAt(root.Position)).toBe(birch.id)
			t.expect(prof.coins).toBe(1e6)
			t.expect(prof.zones[amber.id]).toBe(nil)
			t.expect(prof.zones[coral.id]).toBe(nil)
		end)
	end)

	t.test(
		"ZON-01-AC2 (b) server: a player moved into a locked zone is back in the last allowed zone in 2 s",
		function()
			local p, s = engine()
			withRestore(p, s, function(prof, root)
				prof.zones = { [birch.id] = true }
				s.Zones.moveForQA(p, birch.id)
				task.wait(0.3)
				s.Zones.checkPresence(p) -- the 1 Hz loop does this too: Birch becomes the last safe spot
				local t0 = os.clock()
				t.expect(s.Zones.moveForQA(p, amber.id) ~= nil).toBe(true)
				t.expect(ZoneLogic.areaAt(root.Position)).toBe(amber.id)
				-- the server's own 1 Hz check, not a direct call
				local back: number? = nil
				while os.clock() - t0 < 3 do
					task.wait(0.05)
					if ZoneLogic.areaAt(root.Position) ~= amber.id then
						back = os.clock() - t0
						break
					end
				end
				t.expect(back ~= nil and back <= 2).toBe(true)
				t.expect(ZoneLogic.areaAt(root.Position)).toBe(birch.id)
				local st = s.Zones.state(p)
				t.expect(st.lastReturnFrom).toBe(amber.id)
				t.expect(st.lastSafeArea).toBe(birch.id)
			end)
		end
	)

	t.test("R13 rev 141 server: a player teleported past a wall is back after the grace, within 3 s", function()
		local p, s = engine()
		local WorldLimits = require(Shared.Logic.WorldLimits) :: any
		withRestore(p, s, function(prof, root)
			prof.zones = { [birch.id] = true }
			s.Zones.moveForQA(p, birch.id)
			task.wait(0.3)
			s.Zones.checkPresence(p) -- Birch becomes the last safe spot
			local r = WorldLimits.zoneRect(birch)
			local outside = Vector3.new(r.maxX + 40, 3, birch.origin.Z) -- on the snow past Birch's east wall
			t.expect(ZoneLogic.inWorld(outside)).toBe(false)
			local character = p.Character :: Model
			-- an anchored root hovers like a fly hack (there is no collidable ground past the walls: a
			-- free character would fall to the destroy height and respawn at its pen)
			root.Anchored = true
			character:PivotTo(CFrame.new(outside))
			s.Movement.reset(p) -- a server move, as the QA teleport command does
			local t0 = os.clock()
			-- the server's own 1 Hz check, not a direct call: never inside the grace, back within 3 s
			local back: number? = nil
			local ok, err = pcall(function()
				while os.clock() - t0 < 4 do
					task.wait(0.05)
					if ZoneLogic.inWorld(root.Position) then
						back = os.clock() - t0
						break
					end
				end
			end)
			root.Anchored = false
			if not ok then
				error(err, 0)
			end
			t.expect(back ~= nil).toBe(true)
			t.expect(`{(back or 0) >= ZoneLogic.OUTSIDE_GRACE and (back or 99) <= 3.1}`).toBe("true")
			t.expect(ZoneLogic.areaAt(root.Position)).toBe(birch.id)
			local st = s.Zones.state(p)
			t.expect(st.lastReturnWhy).toBe("outside")
			t.expect(st.inWorld).toBe(true)
			t.expect(st.outsideFor).toBe(nil)
		end)
	end)

	t.test("ZON-01-AC1 server: 1,000 Coins unlock Amber through the wallet, Amber only, once", function()
		local p, s = engine()
		local before = s.PlayerData.get(p).ftue.step
		withRestore(p, s, function(prof, _root)
			prof.zones = { [birch.id] = true }
			s.Wallet.setForQA(p, 1000)
			s.Zones.moveForQA(p, birch.id)
			task.wait(0.3)
			s.Movement.reset(p)
			-- rev 40 (Codex audit 1.4): from Birch's arrival, far from the barrier: refused, nothing spent
			local farOk, farWhy = s.Zones.handle(p, "unlock", amber.id)
			t.expect(`{tostring(farOk)}:{tostring(farWhy)}`).toBe("false:range")
			t.expect(prof.coins).toBe(1000)
			t.expect(prof.zones[amber.id]).toBe(nil)
			-- at Amber's frost barrier (where the guide ends): accepted
			local character = p.Character :: Model
			character:PivotTo(CFrame.new(ZoneLogic.barrierFront(amber.index)))
			s.Movement.reset(p)
			local ok, why = s.Zones.handle(p, "unlock", amber.id)
			t.expect(`{tostring(ok)}:{tostring(why)}`).toBe("true:nil")
			t.expect(prof.coins).toBe(0)
			t.expect(prof.zones[amber.id]).toBe(true)
			t.expect(prof.zones[coral.id]).toBe(nil)
			local again, whyAgain = s.Zones.handle(p, "unlock", amber.id)
			t.expect(again).toBe(false)
			t.expect(whyAgain).toBe("stale")
			local next, whyNext = s.Zones.handle(p, "unlock", coral.id)
			t.expect(next).toBe(false)
			t.expect(whyNext).toBe("not enough coins")
			t.expect(prof.coins).toBe(0)
			-- standing in Amber is allowed now: the presence check leaves the player there
			s.Zones.moveForQA(p, amber.id)
			task.wait(0.2)
			t.expect(s.Zones.checkPresence(p)).toBe(false)
			t.expect(ZoneLogic.areaAt((p.Character :: Model):GetPivot().Position)).toBe(amber.id)
		end)
		t.expect(s.PlayerData.get(p).ftue.step).toBe(before)
	end)
end
