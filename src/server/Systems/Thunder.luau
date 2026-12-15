--!strict
-- One bounded schedule per weather period. Clients only see nearby cosmetic
-- warnings and impacts. The server samples the ground and rechecks each body.
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared
local Workspace = game:GetService("Workspace")
local C = require(Shared.Config.WeatherData).THUNDER
local Logic = require(Shared.Logic.ThunderLogic)
local HubLayout = require(Shared.HubLayout)
local Net = require(Shared.Net)
local Weather = require(script.Parent.Weather)
local Hearts = require(script.Parent.Hearts)
local Movement = require(script.Parent.Movement)
local Catch = require(script.Parent.Catch)

local Thunder = {}
local rng = Random.new()
local generation = 0

type Strike = {
	field: string?,
	target: Vector3,
	at: number,
	warned: { [Player]: Model },
}

local function position(player: Player): (Vector3?, Model?)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if character and root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		return root.Position, character
	end
	return nil, nil
end

local function ground(field: Logic.Field): Vector3?
	local residents = {}
	for _, player in Players:GetPlayers() do
		local pos = position(player)
		if pos and Logic.fieldAt(pos) == field.id then
			table.insert(residents, pos)
		end
	end
	for attempt = 1, 6 do
		local bias = if attempt == 1 then rng:NextNumber() else 1
		local p = Logic.choose(field, residents, bias, rng:NextNumber(), rng:NextNumber())
		-- Use the same walkable floors, slopes and cuts as wild pet chases.
		local y = Catch.floor()(p.X, p.Z, math.clamp(p.Y + 1, 10, 42))
		if y and Logic.fieldAt(p) == field.id then
			return Vector3.new(p.X, y, p.Z)
		end
	end
	return nil
end

local function broadcast(strike: Strike, impact: boolean)
	local fx = Net.event("WorldFx")
	for _, player in Players:GetPlayers() do
		local pos, character = position(player)
		if not pos or not character or (pos - strike.target).Magnitude > C.visualRange then
			continue
		end
		fx:FireClient(player, "thundershow", {
			target = strike.target,
			at = strike.at,
			tower = strike.field == nil,
			impact = impact,
		})
		local field = strike.field
		if not field then
			continue -- the rod is visual only, even for someone on its tip
		end
		if not impact then
			strike.warned[player] = character
		elseif strike.warned[player] == character and Logic.hits(field, strike.target, pos) then
			if Hearts.hit(character) then
				Movement.stun(player, C.stun)
			end
		end
	end
end

local function changed(id: string)
	generation += 1
	if id ~= "thundershow" then
		return
	end
	local epoch = generation
	local pace = if Workspace:GetAttribute("HeavyStorm") == true then C.heavy else C.light
	local function active(): boolean
		return epoch == generation and Weather.current() == id and Workspace:GetServerTimeNow() < Weather.endsAt()
	end
	-- The final slot is the lightning rod. No queued damage survives a change.
	local due: { number } = {}
	local pending: { [number]: Strike } = {}
	for i = 1, #Logic.fields + 1 do
		due[i] = Workspace:GetServerTimeNow()
			+ (if Logic.fields[i] then rng:NextNumber(3, pace.fieldMax) else rng:NextNumber(0.6, 1.8))
	end
	while active() do
		local now = Workspace:GetServerTimeNow()
		for i, nextAt in due do
			local field = Logic.fields[i]
			local lead = if field then C.warning else C.towerWarning
			local strike = pending[i]
			if strike and now >= strike.at then
				pending[i] = nil
				broadcast(strike, true)
			elseif not strike and now >= nextAt and now + lead < Weather.endsAt() then
				due[i] = now
					+ (
						if field
							then rng:NextNumber(pace.fieldMin, pace.fieldMax)
							else rng:NextNumber(pace.rodMin, pace.rodMax)
					)
				local target = if field then ground(field) else HubLayout.LIGHTNING_TIP
				if target then
					local warning: Strike = {
						field = if field then field.id else nil,
						target = target,
						at = now + lead,
						warned = {},
					}
					pending[i] = warning
					broadcast(warning, false)
				end
			end
		end
		task.wait(0.1)
	end
end

function Thunder.start()
	Weather.onChanged(changed)
	if Weather.current() == "thundershow" then
		task.spawn(changed, Weather.current())
	end
end

return Thunder
