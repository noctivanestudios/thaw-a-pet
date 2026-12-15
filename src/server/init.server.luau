--!strict
-- Server bootstrap (GAME_SPEC §4). Order: remotes -> world -> data -> perks/sync -> gameplay systems
-- -> QA. Characters load only after the world exists, then spawn at the player's own base facing
-- the gate to zone 1, where their first block waits (GAME_SPEC §9 rev 19). Join and control-handoff
-- times are stored as player attributes so the first-minute timings can be measured from a real
-- session.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)

Players.CharacterAutoLoads = false
Net.setup()

-- Audio groups (§4 Audio): declared in default.project.json; created here too when the place was
-- synced before they were added, so clients always find Music / SFX / UI.
do
	local SoundService = game:GetService("SoundService")
	local groups: { [string]: number } = { Music = 0.6, SFX = 0.8, UI = 0.7 }
	for name, volume in groups do
		if not SoundService:FindFirstChild(name) then
			local group = Instance.new("SoundGroup")
			group.Name = name
			group.Volume = volume
			group.Parent = SoundService
		end
	end
end

local World = require(ServerStorage:WaitForChild("WorldBuilders"):WaitForChild("World")) :: any
local t0 = os.clock()
World.ensure()
require(ServerStorage.WorldBuilders:WaitForChild("Lighting")).apply()
print(string.format("[server] world ready in %.2fs", os.clock() - t0))

local Data = script.Data
local Systems = script.Systems
local PlayerData = require(Data.PlayerData)
local Guard = require(script.Net.Guard)
local Perks = require(Systems.Perks)
local Sync = require(Systems.Sync)
local Heat = require(Systems.Heat) -- rev 90: the player's Heat (R18)
local Pets = require(Systems.Pets)
local Exhibit = require(Systems.Exhibit)
local Ice = require(Systems.Ice)
local Movement = require(Systems.Movement)
local Catch = require(Systems.Catch)
local Away = require(Systems.Away)
local Settings = require(Systems.Settings)
local Weather = require(Systems.Weather)
local QA = require(Systems.QA)
local HeaterTool = require(Systems.HeaterTool) -- UPG-01
local Upgrades = require(Systems.Upgrades) -- UPG-01
local Zones = require(Systems.Zones) -- ZON-01
local Vouchers = require(Systems.Vouchers)
local Purchases = require(Systems.Purchases) -- SHP-01
local Album = require(Systems.Album) -- ALB-01
local Titles = require(Systems.Titles) -- TTL-01
local RareFind = require(Systems.RareFind) -- JUI-01
local PetNames = require(Systems.PetNames) -- rev 50 (pet nicknames)
local Bonuses = require(Systems.Bonuses) -- TAL-01, SKL-01, HDL-01 (pet meta)
local Loadouts = require(Systems.Loadouts) -- FOL-06 (spec rev 133): pet builds, PetLoadout
local Achievements = require(Systems.Achievements) -- ACH-01, ZON-03 (achievements; rev 111 replaces Field Notes)
local Style = require(Systems.Style) -- STY-01 (StyleEquip, the BeamLook attribute)
local Trade = require(Systems.Trade) -- TRD-01, TRD-02, QLT-03
local CoThaw = require(Systems.CoThaw) -- ZON-07: co-thaw helper rewards
local CoreIce = require(Systems.CoreIce) -- COR-01: the Core Ice event in the hub crater
local GreatIce = require(Systems.GreatIce) -- SCAR-06: the Great Ice event in the Heartwood court (R47)
local Seams = require(Systems.Seams) -- ZON-05, ZON-09 (seam mechanics: Field Note flags, Sun Gate ray)
local ThawRejects = require(Systems.ThawRejects) -- ANA-01 (ThawRejected, tallied per minute)
local RareRest = require(Systems.RareRest) -- RAR-01 (R35 rare rest clocks, RareRested)
local Comets = require(Systems.Comets) -- SOC-02 (comet blocks; QA comet, rare)
local Vents = require(Systems.Vents) -- ZON-06 (R30): the Forge warm vents (catch flag, QA vents)
local Power = require(Systems.Power) -- OVH-02 (R43): power modes, PowerSet(), ThawModes
local BeamRelay = require(Systems.BeamRelay) -- AUD-01: other players' beams (BeamSync)
local Overheat = require(Systems.Overheat) -- OVH-01 (R42): cooldowns, notices, QA heat
local Secrets = require(Systems.Secrets) -- SEC-01 (R28): server-checked secret finds (place, prompt, dig, chains)
local Activity = require(Systems.Activity) -- spec rev 150 (R8): active play after own catches, ActivePlay
local Hearts = require(Systems.Hearts)
local Thunder = require(Systems.Thunder)
local Hazards = require(Systems.Hazards) -- spec rev 153: the Radiant Scar's molten pool burns (HazardDeath)
local Journal = require(Systems.Journal) -- spec rev 164 (ANL-01, ANL-02): per-player journal, trade index
local LiveOps = require(Systems.LiveOps) -- spec rev 164 (OPS-01..05): live boosts, events, announcements
local Bans = require(Systems.Bans) -- spec rev 164 (ADM-05): bans and kicks from the admin place
local AdminInbox = require(Systems.AdminInbox) -- spec rev 164 (ADM-02): admin actions as profile messages
local KillSwitch = require(Systems.KillSwitch) -- spec rev 166 (SAFE-05): kill switches per mechanic and source
local Suspicion = require(Systems.Suspicion) -- spec rev 166 (SAFE-03): suspicion signals and score (Detection)

-- TRD-02: a pendingTrade is settled from the trade ledger before any system sees a loaded profile;
-- registered before the first load can start.
PlayerData.addReadyStep(Trade.settle)
PlayerData.addReadyStep(Vouchers.inspect)

-- SAFE-01 (spec rev 166): server-to-client remotes refuse a client's call ("direction") from the start
Guard.start()

local started = {}
local function start(name: string, fn: () -> ())
	local ok, err = pcall(function()
		fn()
	end)
	if ok then
		table.insert(started, name)
	else
		warn(`[server] {name} failed to start: {err}`)
	end
end

start("PlayerData", function()
	PlayerData.init()
	PlayerData.start()
end)
-- spec rev 166 (SAFE-05): kill switch reads start first (trade stays held until one succeeds); the `kill`
-- ping arrives on the live-ops topic (LiveOps subscribes; its listeners hear every other message type)
start("KillSwitch", function()
	KillSwitch.start()
	LiveOps.onMessage("kill", KillSwitch.onPing)
end)
start("Journal", function()
	Journal.start()
	-- every pet that joins (with how: thaw, core, comet, great, evolve, trade, admin) or leaves the collection
	Pets.onGranted(Journal.petIn)
	Pets.onLost(Journal.petOut)
end)
start("Perks", Perks.start)
start("Sync", Sync.start)
start("Heat", Heat.start) -- rev 90: `heat` and `heatBonus` in the state snapshot
start("Exhibit", Exhibit.start)
start("Away", Away.start)
start("Ice", Ice.start)
start("Movement", Movement.start)
start("Catch", Catch.start)
start("Settings", Settings.start)
start("Weather", Weather.start)
start("PetActions", function()
	Guard.on("PetAction", function(player, action, petId, value)
		local ok, reason = Pets.handleAction(player, action, petId, value)
		if ok then
			Exhibit.refresh(player)
		end
		return ok, reason
	end)
	-- rev 60 (R40): Follow / Store from the Pets detail; rev 126: the quick follow swap (a third uid)
	Guard.on("PetFollow", function(player, uid, on, replace)
		return Pets.follow(player, uid, on, replace)
	end)
	Guard.onReject(function(player: Player, remote: string, reason: string, count: number)
		if remote == Pets.FOLLOW_REMOTE then
			Pets.noteFollowReject(player, reason, count)
		end
	end)
	-- ExhibitAction is registered by Exhibit.start (EXH-01); a pet offered in a trade stays off show
	Exhibit.setTradeLockCheck(Pets.isTradeLocked)
	-- a pet that leaves the collection (trade, release, evolution) redraws the pen once per frame;
	-- no auto-fill here: slots the player emptied stay empty
	local redraw: { [Player]: boolean } = {}
	Pets.onRemoved(function(player)
		if redraw[player] then
			return
		end
		redraw[player] = true
		task.defer(function()
			redraw[player] = nil
			Exhibit.refresh(player)
		end)
	end)
end)
start("PetNames", PetNames.start) -- rev 50: PetRename, filtered nicknames on the pen and follower tags
start("HeaterTool", HeaterTool.start) -- UPG-01: held heater on every spawn
start("Upgrades", Upgrades.start) -- UPG-01: BuyUpgrade, QA setUpgrade/buyUpgrade
start("Zones", Zones.start) -- ZON-01: ZoneAction unlock, R13 presence check, QA zone commands
start("Activity", Activity.start) -- spec rev 150 (R8): active play after own catches, its state, QA activity
start("Purchases", Purchases.start)
start("Vouchers", Vouchers.start) -- SHP-01: ProcessReceipt, ShopAction, QA receipt/failNextSave
start("Album", Album.start) -- ALB-01: Bestiary view, research, milestones
start("Titles", Titles.start) -- TTL-01: grants on load and after events, TitleEquip, the Title attribute
start("RareFind", RareFind.start) -- JUI-01: rare-find banner on every Mythic+ grant
start("Bonuses", Bonuses.start) -- rev 55: talents, follower skills, huddles; HuddleFollow, HuddleBase (rev 129)
start("Loadouts", Loadouts.start) -- spec rev 133 (FOL-06): PetLoadout save / apply, `loadouts` in the state
start("Achievements", Achievements.start) -- ACH-01, ZON-03: achievements from server events, each tier paid once
start("Style", Style.start) -- STY-01: StyleEquip, the BeamLook attribute, pen decor listeners
start("Seams", Seams.start) -- ZON-05/ZON-09: shell and rite note flags, the Sun Gate ray note
start("ThawRejects", ThawRejects.start) -- ANA-01: ThawRejected from the thaw remotes' refusals
start("Trade", Trade.start) -- TRD-01: face-to-face trades, ledger commit (TRD-02), QA trade commands
-- SAFE-03: after Guard, Movement, Ice, Catch and Trade, whose hooks it listens to; QA `suspicion`
start("Suspicion", Suspicion.start)
start("CoThaw", CoThaw.start) -- ZON-07: helpers with a full line earn the catch reward (R31)
start("CoreIce", CoreIce.start) -- COR-01: Core Ice every 7 min, contributors rewarded once (R12)
start("RareRest", RareRest.start) -- RAR-01: every zone's clocks resting at start, RareRested every 10 min
-- RAR-01 x COR-01: Core Ice rewards obey the lobby's rest clocks (R35); RareRest cannot require CoreIce
-- (CoreIce -> Ice -> RareRest), so the hook is wired here
CoreIce.setLobbyRest(RareRest.lobbyRest())
-- SCAR-06 (R47): the Great Ice clock, presence, eligibility and rewards (R35 exempt: no rest hook)
start("GreatIce", GreatIce.start)
start("Comets", Comets.start) -- SOC-02: comet timer, announcements, grants; QA comet and rare
start("Vents", Vents.start) -- ZON-06: the warm catch flag, QA vents
start("Power", Power.start) -- OVH-02: the PowerSet() remote, ThawModes at leave, QA power
start("BeamRelay", BeamRelay.start) -- AUD-01: relays accepted beam reports at <= 10 Hz
start("Overheat", Overheat.start) -- OVH-01: QA heat / overheat / toolStats, cleanup at leave
start("Secrets", Secrets.start) -- SEC-01: anchors from ServerStorage, prompts, place poll, dig catches
start("Hearts", Hearts.start)
start("Thunder", Thunder.start)
start("Hazards", Hazards.start) -- spec rev 153: pool damage every 0.25 s, QA hazard
-- spec rev 164 (OPS-01): the events the admin place may trigger, each through its system's own start path
-- (its own rules hold: one at a time, zone-gated announcements); Logic/LiveOpsLogic.EVENTS lists them
start("LiveOps", function()
	LiveOps.registerEvent("coreIce", function(args)
		local block = CoreIce.live()
		if block and not block.cracked then
			return false, "a Core Ice is live"
		end
		CoreIce.announce(if type(args.lead) == "number" then args.lead else 30)
		return true, nil
	end)
	LiveOps.registerEvent("greatIce", function(args)
		if GreatIce.phase() ~= "wait" then
			return false, `the Great Ice is {GreatIce.phase()}`
		end
		GreatIce.announce(if type(args.lead) == "number" then args.lead else 30)
		return true, nil
	end)
	LiveOps.registerEvent("comet", function(args)
		local out, why = Comets.land(if type(args.zone) == "string" then args.zone else nil, nil)
		return out ~= nil, why
	end)
	LiveOps.registerEvent("starfall", function(args)
		local out, why = Comets.land(if type(args.zone) == "string" then args.zone else nil, { starfall = true })
		return out ~= nil, why
	end)
	LiveOps.registerEvent("weather", function(args)
		return Weather.set(args.id, if type(args.seconds) == "number" then args.seconds else nil)
	end)
	LiveOps.registerEvent("aurora", function(args)
		return Weather.set("aurora", if type(args.seconds) == "number" then args.seconds else nil)
	end)
	LiveOps.registerEvent("rareOpen", function(args)
		local out = RareRest.qa("open", args.zone)
		if type(out) == "table" then
			return true, nil
		end
		return false, tostring(out)
	end)
	LiveOps.start()
end)
start("Bans", Bans.start)
start("StaffAccess", require(Systems.StaffAccess).start)
start("AdminInbox", AdminInbox.start)
local AdminAgent = require(Systems.AdminAgent)
start("AdminAgent", AdminAgent.start)
-- EXP-01 Living Field (experiment branch exp/living-field): the Studio-only flag (QA `livingField`),
-- the session meter, then one module per pillar; a pillar registers its hooks only while the flag is on.
-- Required inside `start`, so a pillar's error never stops the bootstrap.
start("Experiments", function()
	require(Systems.Experiments).start()
end)
start("ExpMeter", function()
	require(Systems.ExpMeter).start()
end)
start("ExpSoak", function() -- S1 P4 optional precision
	require(Systems.ExpSoak).start()
end)
start("WarmField", function() -- S2 P1 warm ground
	require(Systems.WarmField).start()
end)
start("PackHelp", function() -- S3 P2 the pack helps
	require(Systems.PackHelp).start()
end)
start("ExpMeet", function() -- S4 P3 calm meeting
	require(Systems.ExpMeet).start()
end)
start("QA", QA.start)

-- CharacterAdded binds the life immediately. Place the rig only after the engine spawn.
local CharacterSpawn = require(Systems.CharacterSpawn)

local function onPlayerAdded(player: Player)
	player:SetAttribute("JoinAt", Workspace:GetServerTimeNow())
	player.CharacterRemoving:Connect(function(character)
		Hearts.remove(character)
		if CharacterSpawn.busy(player) then
			return -- the loader owns its own retries, including a reset during load
		end
		-- Also recover if an avatar disappears without a Died signal.
		task.delay(2, function()
			if player.Parent == Players and not player.Character then
				CharacterSpawn.load(player)
			end
		end)
	end)
	player.CharacterAdded:Connect(function(character)
		-- CharacterAutoLoads is off, so a death (or Reset Character) respawns here, at the base
		-- (Studio QA 2026-12-04: a dead character stayed dead)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") and player.Character == character then
			Hearts.bind(character, humanoid)
			humanoid.Died:Once(function()
				task.delay(Players.RespawnTime, function()
					if player.Parent == Players and player.Character == character then
						CharacterSpawn.load(player)
					end
				end)
			end)
		end
	end)
	-- PlayerData owns load failure and removal. Ledger recovery may still
	-- be finishing after the session opens, so no second timeout here.
	while not PlayerData.isLoaded(player) and player.Parent == Players do
		task.wait(0.05)
	end
	if CharacterSpawn.load(player) then
		Ice.ftue(player, "Spawned")
	end
end

for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end
Players.PlayerAdded:Connect(onPlayerAdded)

-- SAFE-01: every remote in Net has its Guard registration once the systems have started
local unguarded = Guard.missing()
if #unguarded > 0 then
	warn(`[server] remotes with no Guard registration: {table.concat(unguarded, ", ")}`)
end

print(`[server] systems: {table.concat(started, ", ")}`)
print(`[server] ready ({#started} systems)`)
