--!strict
-- The admin console place's server (spec rev 164, ADM-01; GAME_SPEC §4 Admin console). A separate place in
-- the game's universe, built from admin.project.json: the game's shared code and Data modules, none of its
-- systems. The game place has no admin code or remote.
--
-- Membership is checked on join, each request, then again immediately before commit.
-- Negative Studio ids have dev-only access in mock mode.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local AdminActions = require(ServerScriptService.GameData.AdminActions)
local AdminGate = require(ServerScriptService.GameData.AdminGate)
local JournalLogic = require(ServerScriptService.GameData.JournalLogic)
local LiveOpsLogic = require(ReplicatedStorage.Shared.Logic.LiveOpsLogic)
local KillSwitches = require(ReplicatedStorage.Shared.Config.KillSwitches)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local Variants = require(ReplicatedStorage.Shared.Config.Variants)
local WeatherData = require(ReplicatedStorage.Shared.Config.WeatherData)
local AdminProtocol = require(ReplicatedStorage.AdminShared.AdminProtocol)
local Channels = require(script.Channels)
local Config = require(script.Config)
local Handler = require(script.Handler)
local Locked = require(script.Locked)
local Reader = require(script.Reader)
local Writer = require(script.Writer)

Locked.register()

local IS_STUDIO = RunService:IsStudio()
local Staff = require(script.Staff)
Staff.initialize()

local function sortedKeys(t: { [string]: any }): { string }
	local out = {}
	for k in t do
		table.insert(out, k)
	end
	table.sort(out)
	return out
end

local function hello(player: Player, role: AdminGate.Role, s: Handler.Session): any
	local species = {}
	for _, sp in PetsConfig.byId do
		if PetsConfig.listed(sp.id) then
			table.insert(species, { id = sp.id, name = sp.name, rarity = sp.rarity })
		end
	end
	table.sort(species, function(a, b)
		return a.name < b.name
	end)
	local biomes = {}
	for _, b in Biomes.list do
		table.insert(biomes, { id = b.id, name = b.name })
	end
	local weather = {}
	for _, w in WeatherData.list do
		table.insert(weather, w.id)
	end
	local variants = {}
	for _, v in Variants.list do
		table.insert(variants, v.id)
	end
	local events = {}
	for _, id in LiveOpsLogic.EVENT_ORDER do
		table.insert(events, LiveOpsLogic.EVENTS[id])
	end
	local boosts = {}
	for _, id in LiveOpsLogic.BOOST_ORDER do
		table.insert(boosts, LiveOpsLogic.BOOSTS[id])
	end
	return {
		userId = player.UserId,
		name = player.Name,
		role = role,
		channel = s.channel,
		liveChannel = AdminGate.LIVE_CHANNEL,
		liveWord = AdminGate.LIVE_WORD,
		studio = IS_STUDIO,
		mock = Channels.MOCK,
		actions = AdminActions.kinds(),
		journalKinds = JournalLogic.kinds(),
		events = events,
		boosts = boosts,
		repeats = sortedKeys(LiveOpsLogic.REPEATS),
		multMin = LiveOpsLogic.MULT_MIN,
		multStep = LiveOpsLogic.MULT_STEP,
		species = species,
		variants = variants,
		biomes = biomes,
		weather = weather,
		textMax = LiveOpsLogic.TEXT_MAX,
		killSwitches = KillSwitches.LIST, -- spec rev 166 (SAFE-05)
	}
end

local handler = Handler.new({
	roleOf = Staff.roleOf,
	filter = Writer.filter,
	authorize = Staff.authorize,
	audit = Staff.audit,
	channel = Channels.get,
	kind = Writer.kind,
	hello = hello,
	newId = Writer.newId,
	now = os.time,
	clock = os.clock,
	defaultChannel = Config.DEFAULT_CHANNEL,
	log = print,
	warn = warn,
	reads = {
		findUser = function(_ch, args)
			return Reader.findUser(args.query)
		end,
		profile = function(ch, args)
			local userId = AdminGate.userId(args.userId)
			if not userId then
				return nil, "userId"
			end
			return Reader.profile(ch, userId)
		end,
		journal = Reader.journal,
		cases = require(script.CaseKind).list,
		trades = Reader.trades,
		ledger = Reader.ledger,
		versions = Reader.versions,
		servers = function(ch)
			return Reader.servers(ch)
		end,
		liveops = function(ch)
			return Reader.liveops(ch)
		end,
		kill = function(ch)
			return Reader.kill(ch)
		end,
		audit = Reader.audit,
	},
})

local function onPlayer(player: Player)
	if not Staff.join(player, Config.DEFAULT_CHANNEL) then
		warn(`[Admin] {player.Name} ({player.UserId}) is not on the allowlist: kicked`)
		player:Kick("This place is private.")
		return
	end
	if player.Parent ~= Players then
		return
	end
	handler.join(player)
	print(`[Admin] {player.Name} joined (channel {Config.DEFAULT_CHANNEL})`)
end

Players.PlayerAdded:Connect(onPlayer)
for _, p in Players:GetPlayers() do
	task.spawn(onPlayer, p)
end
Players.PlayerRemoving:Connect(function(player: Player)
	handler.leave(player)
end)

local remote = Instance.new("RemoteFunction")
remote.Name = AdminProtocol.REMOTE
remote.Parent = ReplicatedStorage
remote.OnServerInvoke = function(player: Player, name: any, args: any): AdminProtocol.Reply
	if type(name) ~= "string" or #name > 24 then
		return { ok = false, data = nil, err = "request" }
	end
	local ok, data, err = pcall(handler.handle, player, name, if type(args) == "table" then args else {})
	if not ok then
		warn(`[Admin] {name} from {player.Name} failed: {data}`)
		return { ok = false, data = nil, err = "server error (see the server log)" }
	end
	return { ok = err == nil, data = data, err = err }
end

print(`[Admin] console ready{if Channels.MOCK then " (mock stores)" else ""}`)
