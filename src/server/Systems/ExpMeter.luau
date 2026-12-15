--!strict
-- EXP-01 Living Field: the session meter (Studio only, A and B alike, so the variants compare in one
-- build; Logic/ExpMeterLogic). Once per Meter.PERIOD one pass over the players samples each one's state
-- (Thaw focus, chase, standing still outside both, moving, away) into the tally of the variant now on;
-- Ice.onCracked gives the gaps between blocks and blocks per minute; `ExpMeter.mark` counts named events
-- (cascades). A player's summary (one line per variant played) prints when they leave, and for anyone
-- left when the server closes. Cost per pass: Ice.inFocus walks the blocks once per player (about 300
-- blocks; 16 players stay under 5k reads a second). Writes nothing to players or the world.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local LivingField = require(ReplicatedStorage.Shared.Config.LivingField)
local ExpMeterLogic = require(script.Parent.Parent.Logic.ExpMeterLogic)
local Experiments = require(script.Parent.Experiments)
local Ice = require(script.Parent.Ice)
local Catch = require(script.Parent.Catch)

local Meter = LivingField.Meter

local ExpMeter = {}

local running = false
local sessions: { [Player]: ExpMeterLogic.Session } = {}
local lastPos: { [Player]: Vector3? } = {}
local world = ExpMeterLogic.new() -- marks that name no player

local function variant(): string
	return if Experiments.isOn(LivingField.FLAG) then "B" else "A"
end

-- Counts a named event (S2 cascades) for `player`, or server-wide; nothing outside Studio.
function ExpMeter.mark(kind: string, player: Player?)
	if not running or type(kind) ~= "string" then
		return
	end
	local session = if player then sessions[player] else world
	if session then
		ExpMeterLogic.mark(ExpMeterLogic.tallyOf(session, variant()), kind, Meter.MAX_KINDS)
	end
end

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

local function tick(dt: number)
	local v = variant()
	for player, session in sessions do
		local pos = rootPosition(player)
		local speed = ExpMeterLogic.speed(lastPos[player], pos, dt)
		lastPos[player] = pos
		local state = ExpMeterLogic.classify(Ice.inFocus(player), Catch.active(player), speed, Meter.STILL_SPEED)
		ExpMeterLogic.sample(session, v, state, dt)
	end
end

local function summaries(session: ExpMeterLogic.Session): { [string]: ExpMeterLogic.Summary }
	local out = {}
	for v, tally in session.tallies do
		out[v] = ExpMeterLogic.summary(tally)
	end
	return out
end

-- Every player's summary per variant and the server-wide marks (QA `livingField stats`).
function ExpMeter.stats(): { [string]: any }
	local players = {}
	for player, session in sessions do
		players[`{player.Name} ({player.UserId})`] = summaries(session)
	end
	return { running = running, variant = variant(), players = players, world = summaries(world) }
end

local function report(player: Player)
	local session = sessions[player]
	sessions[player] = nil
	lastPos[player] = nil
	if not session then
		return
	end
	for _, v in { "A", "B" } do
		local tally = session.tallies[v]
		if tally and tally.total > 0 then
			print(ExpMeterLogic.format(player.Name, player.UserId, v, ExpMeterLogic.summary(tally)))
		end
	end
end

function ExpMeter.start()
	if not RunService:IsStudio() then
		return
	end
	running = true
	local function add(player: Player)
		if not sessions[player] then
			sessions[player] = ExpMeterLogic.new()
		end
	end
	for _, player in Players:GetPlayers() do
		add(player)
	end
	Players.PlayerAdded:Connect(add)
	Players.PlayerRemoving:Connect(report)
	game:BindToClose(function()
		for player in table.clone(sessions) do
			report(player)
		end
	end)
	Ice.onCracked(function(player: Player)
		local session = sessions[player]
		if session then
			ExpMeterLogic.crack(session, variant(), os.clock(), Meter.MAX_GAPS)
		end
	end)
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(Meter.PERIOD)
			local now = os.clock()
			tick(math.min(now - last, Meter.MAX_DT))
			last = now
		end
	end)
end

return ExpMeter
