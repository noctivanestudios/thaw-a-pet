--!strict
-- Studio-only QA commands (GAME_SPEC §4 QA). A BindableFunction `ServerStorage.QA` exists only when
-- RunService:IsStudio(); every command changes state through the systems' own APIs. Callers pass
-- the target UserId; QA changes are rolled back to the tester's real data at the end of a session.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local Economy = require(ReplicatedStorage.Shared.Config.Economy)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local IceLogic = require(ReplicatedStorage.Shared.Logic.IceLogic)
local TraceLogic = require(ReplicatedStorage.Shared.Logic.TraceLogic)
local SparkLogic = require(ReplicatedStorage.Shared.Logic.SparkLogic)
local PlaceLogic = require(ReplicatedStorage.Shared.Logic.PlaceLogic)
local ZoneLogic = require(ReplicatedStorage.Shared.Logic.ZoneLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Sync = require(script.Parent.Sync)
local Perks = require(script.Parent.Perks)
local Pets = require(script.Parent.Pets)
local Exhibit = require(script.Parent.Exhibit)
local Ice = require(script.Parent.Ice)
local Away = require(script.Parent.Away)
local Wallet = require(script.Parent.Wallet)
local Movement = require(script.Parent.Movement)

local CharacterSpawn = require(script.Parent.CharacterSpawn)

local QA = {}

-- Extra commands registered by later systems (Zones, Trade, Shop ...).
local extra: { [string]: { fn: (...any) -> any, help: string } } = {}

-- a runTests run is going (one at a time: the engine specs change and restore the same profiles)
local testsRunning = false

function QA.register(name: string, help: string, fn: (...any) -> any)
	extra[name] = { fn = fn, help = help }
end

-- Accounts QA may act on besides Studio test-server players (negative ids). Not a secret: the
-- studio's development account.
QA.ALLOWLIST = {
	[12094198501] = true, -- NoctivaneDev
} :: { [number]: boolean }

-- Studio is the gate; the UserId allowlist is the second check (AGENTS.md: QA tooling gated by
-- UserId allowlist + RunService:IsStudio()). `userId` nil = a command that targets no player.
function QA.allowed(isStudio: boolean, userId: number?): boolean
	if not isStudio then
		return false
	end
	if userId == nil then
		return true
	end
	if type(userId) ~= "number" or userId ~= userId then
		return false
	end
	return userId < 0 or QA.ALLOWLIST[userId] == true
end

-- Ground under a point, ignoring characters and ice blocks.
local function groundParams(player: Player): RaycastParams
	local ignore: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	local world = Workspace:FindFirstChild("World")
	for _, name in { "Ice", "Runners" } do
		local f = world and world:FindFirstChild(name)
		if f then
			table.insert(ignore, f)
		end
	end
	if player.Character then
		table.insert(ignore, player.Character)
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = ignore
	return rp
end

local function playerOf(userId: any): Player?
	local p = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
	-- the allowlist applies to whoever the command would change
	if p and not QA.allowed(true, p.UserId) then
		print(`[QA] refused: {p.Name} ({p.UserId}) is not on the QA allowlist`)
		return nil
	end
	return p
end

local function summary(player: Player): { [string]: any }
	local profile = PlayerData.get(player)
	if not profile then
		return { loaded = false }
	end
	local reserved = nil
	for _, b in Ice.all() do
		if b.reservedBy == player then
			reserved = { id = b.id, face = b.face, sp = b.roll.sp }
		end
	end
	return {
		loaded = true,
		coins = profile.coins,
		pets = Pets.count(profile),
		freed = profile.stats.freed,
		heater = profile.heater,
		beam = profile.beam,
		base = Exhibit.baseIndex(player),
		slots = Exhibit.slotCount(player),
		exhibit = profile.exhibit,
		followers = table.clone(profile.followers), -- rev 60 (R40)
		followSlots = profile.followSlots,
		income = Exhibit.incomePerSecond(player),
		collector = profile.collector.stored,
		zones = profile.zones,
		ftue = profile.ftue,
		ftueTimes = (function()
			local times = {}
			for name, v in player:GetAttributes() do
				if string.sub(name, 1, 6) == "FtueT_" then
					times[string.sub(name, 7)] = v
				end
			end
			return times
		end)(),
		settings = table.clone(profile.settings),
		location = player:GetAttribute("Location"),
		joinAt = player:GetAttribute("JoinAt"),
		handoffAt = player:GetAttribute("HandoffAt"),
		reserved = reserved,
		speed = Ice.speedFor(player),
	}
end

local COMMANDS: { [string]: { help: string, fn: (...any) -> any } } = {
	help = {
		help = "list commands",
		fn = function()
			local names = {}
			for name, help in (QA :: any).help() do
				table.insert(names, `{name}: {help}`)
			end
			table.sort(names)
			return names
		end,
	},
	state = {
		help = "state(userId?) profile summary",
		fn = function(userId)
			local p = playerOf(userId)
			return if p then summary(p) else nil
		end,
	},
	setCoins = {
		help = "setCoins(userId, n)",
		fn = function(userId, n)
			local p = playerOf(userId)
			local profile = p and PlayerData.get(p)
			if not p or not profile then
				return false
			end
			if type(n) ~= "number" or n ~= n or n < 0 then
				return false
			end
			return Wallet.setForQA(p, n)
		end,
	},
	set = {
		help = "set(userId, field, value) top-level profile field",
		fn = function(userId, field, value)
			local p = playerOf(userId)
			local profile = p and PlayerData.get(p) :: any
			if not p or not profile then
				return false
			end
			if field == "coins" then
				return Wallet.setForQA(p, value) -- Coins change only in Systems/Wallet (ARC-01)
			end
			PlayerData.markQA(p)
			profile[field] = value
			Sync.markDirty(p)
			return true
		end,
	},
	dropSetting = {
		help = "dropSetting(userId, key) remove a settings key, as in a save from before it existed",
		fn = function(userId, key)
			local p = playerOf(userId)
			local profile = p and PlayerData.get(p) :: any
			if not p or not profile or type(key) ~= "string" then
				return false
			end
			PlayerData.markQA(p)
			profile.settings[key] = nil
			return true
		end,
	},
	grantPet = {
		help = "grantPet(userId, speciesId, sz?, variant?, stars?, grade?) stars 1..5 (PET-02); grade 1..9 = "
			.. "Spark F..S+ (QLT-01; default C)",
		fn = function(userId, sp, sz, va, stars, grade)
			local p = playerOf(userId)
			if not p or not PetsConfig.listed(sp) then -- rev 159: never a shelved species
				return nil
			end
			PlayerData.markQA(p)
			if va ~= nil and not (type(va) == "string" and Economy.VARIANT_IDS[va]) then
				return nil
			end
			local starsOk = type(stars) == "number" and stars == math.floor(stars) and stars >= 1
			if stars ~= nil and not (starsOk and stars <= Economy.MAX_STAR) then
				return nil
			end
			if sz ~= nil and not (type(sz) == "number" and sz > 0 and sz <= 10) then
				return nil -- NaN fails every comparison; real sizes are 0.8 .. 2.6
			end
			-- a set Spark grade is a Studio-only QA tool (allowlist above; §4 QA, proposal A5)
			if grade ~= nil and not SparkLogic.isGrade(grade) then
				return nil
			end
			local roll = { sp = sp, sz = sz or 1, va = va or "normal", stars = stars, sk = grade }
			local rec = Pets.grant(p, roll, "qa")
			Exhibit.refresh(p)
			return rec and rec.id
		end,
	},
	pet = {
		help = "pet(userId, action, a, b) PetAction as the player: lock(uid, bool) | release({uid}) | evolve({uid, uid, uid}); follow(uid, on) is PetFollow (rev 60)",
		fn = function(userId, action, a, b)
			local p = playerOf(userId)
			if not p then
				return false
			end
			PlayerData.markQA(p)
			if action == "follow" then
				local ok, reason = Pets.follow(p, a, b)
				return { ok = ok, reason = reason }
			end
			local ok, reason = Pets.handleAction(p, action, a, b)
			if ok then
				Exhibit.refresh(p)
			end
			return { ok = ok, reason = reason }
		end,
	},
	tradeLock = {
		help = "tradeLock(userId, {uid}?) mark pets as offered in an open trade (nil clears; R40 place row checks)",
		fn = function(userId, ids)
			local p = playerOf(userId)
			if not p then
				return false
			end
			local list: { string }? = nil
			if type(ids) == "table" then
				list = {}
				for _, id in ids do
					if type(id) == "string" then
						table.insert(list :: { string }, id)
					end
				end
			end
			Pets.setTradeLocked(p, list)
			return true
		end,
	},
	followSlots = {
		help = "followSlots(userId, n) set the follow slots to n (1..5; FOL-01). Followers beyond n are stored, "
			.. "the latest first",
		fn = function(userId, n)
			local p = playerOf(userId)
			local profile = p and PlayerData.get(p) :: any
			if not p or not profile or type(n) ~= "number" or n ~= n then
				return false
			end
			PlayerData.markQA(p)
			local stored = PlaceLogic.setSlots(profile, n)
			Sync.markDirty(p)
			Exhibit.refresh(p)
			return { slots = profile.followSlots, stored = stored }
		end,
	},
	exhibit = {
		help = "exhibit(userId, action, petId?, slot?) ExhibitAction as the player: place | remove | auto | buySlot | collect (collect here is the pad path: no range check) (EXH-01)",
		fn = function(userId, action, a, b)
			local p = playerOf(userId)
			if not p then
				return false
			end
			PlayerData.markQA(p)
			if action == "collect" then
				return { ok = true, paid = Exhibit.collect(p) }
			end
			local ok, reason = Exhibit.handle(p, action, a, b)
			return { ok = ok, reason = reason }
		end,
	},
	reset = {
		help = "reset(userId) fresh profile (QA backup kept)",
		fn = function(userId)
			local p = playerOf(userId)
			if not p then
				return false
			end
			PlayerData.markQA(p)
			PlayerData.resetForQA(p)
			Sync.petsFull(p)
			Sync.markDirty(p)
			Exhibit.refresh(p)
			return true
		end,
	},
	away = {
		help = "away(userId, minutes, stored) as if the player returned after that long with that much in the collector",
		fn = function(userId, minutes, stored)
			local p = playerOf(userId)
			local profile = p and PlayerData.get(p)
			if not p or not profile or type(minutes) ~= "number" then
				return false
			end
			PlayerData.markQA(p)
			if type(stored) == "number" then
				profile.collector.stored = math.max(0, stored)
			end
			return Away.evaluate(p, os.time() - math.floor(minutes * 60))
		end,
	},
	freshJoin = {
		help = "freshJoin(userId) fresh profile, own blocks cleared and respawn at the pen timed as a new join (ICE-05)",
		fn = function(userId)
			local p = playerOf(userId)
			if not p then
				return false
			end
			PlayerData.markQA(p)
			PlayerData.resetForQA(p)
			Sync.petsFull(p)
			Sync.markDirty(p)
			Exhibit.refresh(p)
			for name in p:GetAttributes() do
				if string.sub(name, 1, 6) == "FtueT_" then
					p:SetAttribute(name, nil)
				end
			end
			Ice.resetForQA(p)
			p:SetAttribute("JoinAt", Workspace:GetServerTimeNow())
			p:SetAttribute("HandoffAt", nil) -- set again when the character is placed
			return CharacterSpawn.load(p)
		end,
	},
	reload = {
		help = "reload(userId) end and restart the session (persistence)",
		fn = function(userId)
			local p = playerOf(userId)
			if not p then
				return nil
			end
			local profile = PlayerData.reloadForQA(p)
			if profile then
				Sync.petsFull(p)
				Sync.markDirty(p)
			end
			return profile and profile.coins
		end,
	},
	failNextLoad = {
		help = "failNextLoad(userId) next load fails (kick path)",
		fn = function(userId)
			if not QA.allowed(true, userId) then
				return false
			end
			PlayerData.failNextLoadForQA(userId)
			return true
		end,
	},
	runTests = {
		help = "runTests(userId, match?, ...partnerUserIds) runs Studio specs for explicitly named testers. "
			.. "Each must be present and allowed. One run at a time. "
			.. "match: only the specs whose name contains it (copies in a temporary folder)",
		-- Codex audit 2026-12-05c #3: `userId` was ignored and the engine specs took the first player in the
		-- server, so a multi-client session could change another tester's profile (even one off the
		-- allowlist), and two overlapping runs shared the profiles they change. The target is resolved and
		-- checked here and set on the folder run (attribute QaTarget, read by tests/QaTarget.player).
		fn = function(userId, match, ...)
			local function refused(why: string): { [string]: any }
				print(`[QA] runTests refused: {why}`)
				return { failed = 1, passed = 0, skipped = 0, error = why }
			end
			local participants: { number } = {}
			local count = select("#", ...)
			if userId == nil and (#Players:GetPlayers() > 0 or count > 0) then
				return refused("pass the target userId: the engine specs change that player's profile")
			end
			if count > 15 then
				return refused("too many test participants")
			end
			if userId ~= nil then
				for i = 0, count do
					local id = if i == 0 then userId else select(i, ...)
					if
						type(id) ~= "number"
						or id % 1 ~= 0
						or math.abs(id) > 9007199254740991
						or table.find(participants, id)
						or not QA.allowed(true, id)
						or not Players:GetPlayerByUserId(id)
					then
						return refused("each tester must be distinct, in the server and on the QA allowlist")
					end
					table.insert(participants, id)
				end
			end
			if testsRunning then
				return refused("another runTests is still running")
			end
			local tests = ServerStorage:FindFirstChild("Tests")
			local runner = tests and tests:FindFirstChild("TestRunner")
			if not tests or not runner or not runner:IsA("ModuleScript") then
				return nil
			end
			local root: Instance = tests
			local subset: Folder? = nil
			if type(match) == "string" and match ~= "" then
				local copy = Instance.new("Folder")
				copy.Name = "TestsSubset"
				for _, m in tests:GetChildren() do
					-- the matching specs, plus every helper module they may require (TraceHand, QaTarget,
					-- ...); the runner only runs "*.spec"
					local spec = string.match(m.Name, "%.spec$") ~= nil
					local wanted = if spec then string.find(m.Name, match, 1, true) ~= nil else m.Name ~= "TestRunner"
					if m:IsA("ModuleScript") and wanted then
						m:Clone().Parent = copy
					end
				end
				copy.Parent = ServerStorage
				root, subset = copy, copy
			end
			testsRunning = true
			local function setParticipants(enabled: boolean)
				for i, id in participants do
					root:SetAttribute(if i == 1 then "QaTarget" else `QaTarget{i}`, if enabled then id else nil)
				end
				root:SetAttribute("QaTargetCount", if enabled then #participants else nil)
			end
			setParticipants(true)
			local ok, result = pcall(function()
				return (require(runner) :: any).run(root)
			end)
			setParticipants(false)
			testsRunning = false
			if subset then
				subset:Destroy()
			end
			return if ok then result else { failed = 1, passed = 0, skipped = 0, error = tostring(result) }
		end,
	},
	crackReserved = {
		help = "crackReserved(userId) complete the block the player reserved",
		fn = function(userId)
			local p = playerOf(userId)
			if not p then
				return false
			end
			for _, b in Ice.all() do
				if b.reservedBy == p and not b.cracked then
					PlayerData.markQA(p)
					return Ice.crack(p, b)
				end
			end
			return false
		end,
	},
	spawnNear = {
		help = "spawnNear(userId, speciesId) personal block near the player's base",
		fn = function(userId, sp)
			local p = playerOf(userId)
			if not p or not PetsConfig.listed(sp) then -- rev 159: never a shelved species
				return nil
			end
			local b = Ice.spawnPersonal(p, IceLogic.fixed(sp, os.time()), "qa")
			return b and b.id
		end,
	},
	catchNear = {
		help = "catchNear(userId, speciesId) crack a block of that species about 8 studs in front of the player, "
			.. "who stands in a zone, as a fleeing runner (CAT-02); the spot passes the re-freeze checks inside "
			.. 'the zone (never through a wall), else false, "no spot"; a shelved or unknown species, or no '
			.. 'player or character: nil, "shelved" / "args"',
		fn = function(userId, sp)
			local p = playerOf(userId)
			local root = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			-- rev 159: never a shelved species. Rev 160b (Studio batch 2026-12-09 F-c): refused as the other QA
			-- species commands (grantPet, spawnNear) refuse, with nil, plus the reason
			if not PetsConfig.listed(sp) then
				return nil, if PetsConfig.isShelved(sp) then "shelved" else "args"
			end
			if not p or not root or not root:IsA("BasePart") then
				return nil, "args"
			end
			-- runners stay inside their block's zone, so the block goes where the player stands
			local zone = ZoneLogic.areaAt(root.Position)
			if not zone or not Biomes.byId[zone] then
				return false, "stand in a zone"
			end
			local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
			look = if look.Magnitude > 1e-3 then look.Unit else Vector3.new(0, 0, -1)
			local at = root.Position + look * 8
			local roll = IceLogic.fixed(sp, os.time())
			-- the checks a real re-frozen block gets, inside the zone (Studio gate 2026-12-05: the block went
			-- through the zone wall and its runner was out of reach). Required here: Catch requires Notes,
			-- which requires this module.
			local Catch = require(script.Parent.Catch) :: any
			local cf = Catch.spotNear(zone, at, IceLogic.blockFor(zone, roll), root.Position, root.Position)
			if not cf then
				return false, "no spot"
			end
			local b = Ice.spawnBlock(zone, "qa", roll, cf, `qa{p.UserId}#near{os.clock()}`, p)
			if not b then
				return false, "no block"
			end
			PlayerData.markQA(p)
			local ok, why = Ice.crack(p, b, nil, "catch")
			if not ok then
				Ice.remove(b)
			end
			return ok, why
		end,
	},
	catchStop = {
		help = "catchStop(userId) end the player's chase now: the runner goes, its prize and their parked prizes "
			.. "are discarded (nothing re-freezes later); returns how many prizes ended",
		fn = function(userId)
			local p = playerOf(userId)
			if not p then
				return 0
			end
			local Catch = require(script.Parent.Catch) :: any -- lazily: Catch -> Notes -> QA
			return Catch.stop(p, "qa stop")
		end,
	},
	thawBlock = {
		help = "thawBlock(userId, classId, rarity?, distance?, grade?) a personal QA block of that class in front of the "
			.. "player, facing them, for thaw checks (instant release, no chase); grade 1..9 sets its Spark "
			.. "(else rolled as usual); returns its id",
		fn = function(userId, classId, rarity, distance, grade)
			local p = playerOf(userId)
			local root = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			if not p or not root or not root:IsA("BasePart") or type(classId) ~= "string" then
				return nil
			end
			if grade ~= nil and not SparkLogic.isGrade(grade) then
				return nil
			end
			local zone = ZoneLogic.areaAt(root.Position)
			local biome = if zone and Biomes.byId[zone] then zone else Biomes.starter.id
			local rng = Random.new()
			local roll = IceLogic.rollClass(biome, classId, rng, os.time())
			for _ = 1, 400 do
				if rarity == nil or roll.rarity == rarity then
					break
				end
				roll = IceLogic.rollClass(biome, classId, rng, os.time())
			end
			roll.sk = grade -- nil: Ice.spawnBlock rolls it
			local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
			look = if look.Magnitude > 1e-3 then look.Unit else Vector3.new(0, 0, -1)
			local at = root.Position + look * (if type(distance) == "number" then distance else 7) -- within IceLogic.REACH
			local hit = Workspace:Raycast(at + Vector3.new(0, 10, 0), Vector3.new(0, -40, 0), groundParams(p))
			local floor = if hit then hit.Position else at - Vector3.new(0, 3, 0)
			local cf = CFrame.lookAt(floor, Vector3.new(root.Position.X, floor.Y, root.Position.Z))
			PlayerData.markQA(p)
			local b = Ice.spawnBlock(biome, "qa", roll, cf, `qa{p.UserId}#thaw{os.clock()}`, p)
			return b and b.id
		end,
	},
	traceState = {
		help = "traceState(userId, blockId?) the block the player reserved (or blockId): trace face, layer, "
			.. "melted share per line, seconds per spot, bank, reserver; plus the player's TraceUpdate "
			.. "refusals by reason (TRC-01, rev 69)",
		fn = function(userId, blockId)
			local p = playerOf(userId)
			if not p then
				return nil
			end
			local found = nil
			for id, b in Ice.all() do
				if (blockId ~= nil and id == blockId) or (blockId == nil and b.reservedBy == p and not b.cracked) then
					found = b
				end
			end
			-- ICE-06: `releases` counts every reservation released this session by reason (server-wide);
			-- `helperDrops` the co-thaw helpers and Core Ice tracers the sweep dropped (review 2026-12-08)
			local out: { [string]: any } = {
				rejects = Ice.traceRejects(p),
				releases = Ice.releases(),
				helperDrops = Ice.helperDrops(),
			}
			if found then
				local lines = {}
				local m = found.melt
				if m then
					for li, layer in m.layers do
						local row = {}
						for i, l in layer do
							local sum = 0
							for _, v in l.melt do
								sum += v
							end
							row[i] = math.floor(sum / math.max(1, #l.melt) * 1000) / 1000
						end
						lines[li] = row
					end
				end
				local layout = {}
				for li, layer in found.layout do
					layout[li] = #layer
				end
				out.block = {
					id = found.id,
					face = found.face,
					layer = m and m.layer,
					layout = layout,
					lines = lines,
					need = found.thaw and found.thaw.need,
					width = found.thaw and found.thaw.width,
					bank = found.bank,
					progress = m and TraceLogic.progress(m),
					cracked = found.cracked,
					reserved = found.reservedBy and found.reservedBy.UserId,
				}
			end
			return out
		end,
	},
	blocks = {
		help = "blocks(biomeId?) list block ids with species and owner",
		fn = function(biomeId)
			local out = {}
			for id, b in Ice.all() do
				if biomeId == nil or b.biome == biomeId then
					table.insert(out, {
						id = id,
						sp = b.roll.sp,
						sk = b.roll.sk,
						kind = b.kind,
						owner = b.owner and b.owner.UserId,
						reserved = b.reservedBy and b.reservedBy.UserId,
						pos = b.part.Position,
					})
				end
			end
			return out
		end,
	},
	teleport = {
		help = "teleport(userId, x, y, z, yawDeg?) move the character there (a server move: the movement check restarts there; FOL-03 test placement)",
		fn = function(userId, x, y, z, yaw)
			local p = playerOf(userId)
			local character = p and p.Character
			if not p or not character then
				return false
			end
			for _, v in { x, y, z } do
				if type(v) ~= "number" or v ~= v or math.abs(v) > 1e5 then
					return false
				end
			end
			local a = if type(yaw) == "number" and yaw == yaw then math.rad(yaw) else 0
			character:PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, a, 0))
			Movement.reset(p)
			return true
		end,
	},
	unlockAll = {
		help = "unlockAll(userId)",
		fn = function(userId)
			local p = playerOf(userId)
			local profile = p and PlayerData.get(p)
			if not p or not profile then
				return false
			end
			PlayerData.markQA(p)
			for _, b in Biomes.list do
				profile.zones[b.id] = true
			end
			Sync.markDirty(p)
			return true
		end,
	},
	setPass = {
		help = "setPass(userId, key, owned|nil)",
		fn = function(userId, key, owned)
			local p = playerOf(userId)
			if not p then
				return false
			end
			Perks.setPassForQA(p, key, owned)
			Exhibit.refresh(p)
			return true
		end,
	},
	setPolicy = {
		help = "setPolicy(userId, restrictedRandom, paidTrading)",
		fn = function(userId, restricted, trading)
			local p = playerOf(userId)
			if not p then
				return false
			end
			Perks.setPolicyForQA(p, restricted == true, trading == true)
			return true
		end,
	},
}

local function allCommands(): { [string]: { help: string, fn: (...any) -> any } }
	local all = table.clone(COMMANDS)
	for name, c in extra do
		all[name] = c
	end
	return all
end

-- Help text per command; the handlers stay private to QA.call (Studio + allowlist gate).
function QA.help(): { [string]: string }
	local out = {}
	for name, c in allCommands() do
		out[name] = c.help
	end
	return out
end

-- `isStudio` lets a test force the refusal; it can only restrict, never open the gate outside
-- Studio. The BindableFunction lives in ServerStorage, so only server code can call it; the
-- allowlist applies to the player a command would change (playerOf).
function QA.call(isStudio: boolean, name: string, ...: any): any
	if not QA.allowed(isStudio and RunService:IsStudio(), nil) then
		return "refused"
	end
	local c = allCommands()[name]
	if not c then
		return `unknown command {name}`
	end
	return c.fn(...)
end

function QA.run(name: string, ...: any): any
	return QA.call(RunService:IsStudio(), name, ...)
end

function QA.start()
	if not QA.allowed(RunService:IsStudio(), nil) then
		return
	end
	local bf = Instance.new("BindableFunction")
	bf.Name = "QA"
	bf.OnInvoke = function(name: string, ...: any): any
		return QA.run(name, ...)
	end
	bf.Parent = ServerStorage
end

return QA
