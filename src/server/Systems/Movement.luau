--!strict
-- Walking speed and movement checks (GAME_SPEC §3 Speed, R13, R21). The server sets every
-- character's WalkSpeed from the Speed (Boots) level.
--
-- Movement budget (rev 40, Codex audit 1.2; the rules are in Logic/MoveLogic): the server samples
-- every character SAMPLE times a second, and each sample spends the horizontal move since the
-- previous one from a budget that time refills at walk speed x 1.3 per second, capped at 1.5 s of
-- refill + 4 studs. The last sample that fit the budget in an area the player has unlocked is the
-- last valid position. Before a ring tick, a trace update and an unlock, a system calls
-- Movement.check: it samples now and passes when the budget is not overdrawn and the position is
-- allowed, and then returns that validated position (proximity uses only that). A failed check
-- skips that tick; 3 failures in 5 s return the character to its last valid position with an
-- empty budget. Samples between checks never count as failures and never move anyone.
-- `returnTo` is the one place the server moves a character after spawning (R13, R21).
-- SAFE-03 (spec rev 166, §4 Security Detection): every sample is told to the `onSampled` listeners
-- (Systems/Suspicion's `move.teleport`), and `sincePlaced` gives the seconds since the last spawn,
-- respawn or server move that was not a correction (the 10 s grace of the lag rules).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local MoveLogic = require(ReplicatedStorage.Shared.Logic.MoveLogic)
local ZoneLogic = require(ReplicatedStorage.Shared.Logic.ZoneLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Perks = require(script.Parent.Perks)

local Movement = {}

Movement.SAMPLE = 0.2 -- seconds between the server's samples of every character
Movement.FAILS = 3
Movement.WINDOW = 5

-- Engine tests (SAFE-03 tests/SuspicionEngine.spec) drive time with a fake clock. Read only in Studio
-- (audit L9: a live server ignores test ports).
local IS_STUDIO = RunService:IsStudio()
Movement.env = {
	clock = os.clock,
}
local function clock(): number
	return if IS_STUDIO then Movement.env.clock() else os.clock()
end

type Track = {
	root: BasePart, -- the character's root when the track started (a new character restarts it)
	pos: Vector3, -- last sample
	t: number, -- os.clock() of the last sample
	left: number, -- movement budget, studs (MoveLogic)
	valid: Vector3, -- last valid position
	fails: { number },
}
local tracks: { [Player]: Track } = {}
type Stun = {
	character: Model,
	humanoid: Humanoid,
	jumpPower: number,
	jumpHeight: number,
	jumpEnabled: boolean,
	source: string?,
}
local stuns: { [Player]: Stun } = {}
-- os.clock() of each player's last server move (spawn, respawn, return, QA teleport): every one of
-- them restarts the track through Movement.reset. R13 rev 141: the outside-the-world grace never
-- counts from before it (Systems/Zones).
local movedAt: { [Player]: number } = {}
-- clock() of each player's last spawn, respawn or server move that was not a correction (R21 or R13
-- return): the lag rules' spawn grace (SAFE-03) never restarts on the corrections it is judging.
local placedAt: { [Player]: number } = {}
local sampledListeners: { (Player, number, number, number) -> () } = {}

local function root(player: Player): BasePart?
	local c = player.Character
	local r = c and c:FindFirstChild("HumanoidRootPart")
	return if r and r:IsA("BasePart") then r else nil
end

function Movement.walkSpeed(player: Player): number
	local profile = PlayerData.get(player)
	return EconomyLogic.walkSpeed(if profile then profile.boots else 0, Perks.get(player))
end

-- Applies the Speed level to the character (join, respawn, Boots purchase).
function Movement.apply(player: Player)
	local c = player.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	if h then
		local stun = stuns[player]
		h.WalkSpeed = if stun and stun.humanoid == h then 0 else Movement.walkSpeed(player)
	end
end

function Movement.clearStun(player: Player, source: string?)
	local stun = stuns[player]
	if not stun or (source and stun.source ~= source) then
		return
	end
	stuns[player] = nil
	stun.character:SetAttribute("StunUntil", nil)
	if stun.humanoid.Parent == stun.character then
		stun.humanoid.JumpPower = stun.jumpPower
		stun.humanoid.JumpHeight = stun.jumpHeight
		stun.humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, stun.jumpEnabled)
	end
	Movement.apply(player)
end

function Movement.isStunned(player: Player): boolean
	local stun = stuns[player]
	return stun ~= nil and stun.character == player.Character
end

function Movement.stun(player: Player, duration: number, source: string?): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if stuns[player] or not character or not humanoid or humanoid.Health <= 0 then
		return false
	end
	local stun = {
		source = source,
		character = character,
		humanoid = humanoid,
		jumpPower = humanoid.JumpPower,
		jumpHeight = humanoid.JumpHeight,
		jumpEnabled = humanoid:GetStateEnabled(Enum.HumanoidStateType.Jumping),
	}
	stuns[player] = stun
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	humanoid.Jump = false
	character:SetAttribute("StunUntil", Workspace:GetServerTimeNow() + duration)
	task.delay(duration, function()
		if stuns[player] == stun then
			Movement.clearStun(player)
		end
	end)
	return true
end

-- The zone a position is in, or nil (lobby, paths, outside every zone): Logic/ZoneLogic.areaAt.
function Movement.areaAt(pos: Vector3): string?
	return ZoneLogic.areaAt(pos)
end

function Movement.allowedAt(player: Player, pos: Vector3): boolean
	-- spec rev 141 (R21): nothing counts from outside the walled world (noclip / fly past the walls)
	if not ZoneLogic.inWorld(pos) then
		return false
	end
	if ZoneLogic.areaAt(pos) == nil and ZoneLogic.partAt(pos) == nil then
		return true
	end
	-- a zone the player has unlocked; spec rev 147 (R46): the Heartwood and its gate passage only while
	-- it is open for them (ZoneLogic.allowed)
	local profile = PlayerData.get(player)
	return profile ~= nil and ZoneLogic.allowed(pos, profile.zones, profile.areas)
end

-- Restarts the track at the character's position (after a server move: spawn, return, QA
-- teleport), with a full budget unless `budget` says otherwise. `correction`: an R21 or R13 return
-- (returnTo), which does not restart the spawn grace (sincePlaced).
function Movement.reset(player: Player, budget: number?, correction: boolean?)
	local r = root(player)
	if player.Parent ~= nil then
		local now = clock()
		movedAt[player] = now
		if not correction then
			placedAt[player] = now
		end
	end
	if r then
		local left = budget or MoveLogic.cap(Movement.walkSpeed(player))
		tracks[player] = { root = r, pos = r.Position, t = clock(), left = left, valid = r.Position, fails = {} }
	else
		tracks[player] = nil
	end
end

-- One sample: spends the move since the last one and, when it fits and the position is allowed,
-- makes this the last valid position. Returns whether it did.
local function sample(player: Player, tr: Track, r: BasePart, now: number): boolean
	local p = r.Position
	local move = Vector3.new(p.X - tr.pos.X, 0, p.Z - tr.pos.Z).Magnitude
	local walk = Movement.walkSpeed(player)
	local dt = now - tr.t
	tr.left = MoveLogic.spend(tr.left, walk, dt, move)
	tr.pos = p
	tr.t = now
	for _, fn in sampledListeners do
		task.spawn(fn, player, move, walk, dt)
	end
	local ok = MoveLogic.ok(tr.left) and Movement.allowedAt(player, p)
	if ok then
		tr.valid = p
	end
	return ok
end

-- The track for this character, restarted when the character is new (respawn) or there is none.
local function trackOf(player: Player, r: BasePart): (Track, boolean)
	local tr = tracks[player]
	if tr and tr.root == r then
		return tr, false
	end
	Movement.reset(player)
	return tracks[player] :: Track, true
end

-- For checks: the movement budget now and the last valid position (nil without a character).
function Movement.budget(player: Player): number?
	local tr = tracks[player]
	return tr and tr.left
end
-- A nearby runner may inspect the current sample without consuming the budget,
-- advancing the sampling clock or counting failures once per runner.
function Movement.canContact(player: Player, r: BasePart): boolean
	local tr = tracks[player]
	if not tr or tr.root ~= r then
		return false
	end
	local delta = r.Position - tr.pos
	local left =
		MoveLogic.spend(tr.left, Movement.walkSpeed(player), clock() - tr.t, Vector3.new(delta.X, 0, delta.Z).Magnitude)
	return MoveLogic.ok(left) and Movement.allowedAt(player, r.Position)
end

function Movement.lastValid(player: Player): Vector3?
	local tr = tracks[player]
	-- The sampler can retain the old track until the next spawn. An aura
	-- belongs to the current character, never to the previous root's position.
	return if tr and tr.root == root(player) then tr.valid else nil
end
-- os.clock() of the player's last server move (Movement.reset), or nil before the first.
function Movement.movedAt(player: Player): number?
	return movedAt[player]
end

-- Seconds since the player's last spawn, respawn or server move other than a correction (nil before
-- the first). SAFE-03's lag rules do not count movement and thaw signals in the first 10 s.
function Movement.sincePlaced(player: Player): number?
	local at = placedAt[player]
	return if at then clock() - at else nil
end

-- `fn(player, move, walk, dt)` after every sample (SAFE-03 `move.teleport`): the horizontal studs moved
-- since the previous sample, the walk speed and the seconds between them.
function Movement.onSampled(fn: (Player, number, number, number) -> ())
	table.insert(sampledListeners, fn)
end

local returnedListeners: { (Player, string) -> () } = {}

-- Called after every server return (`why` = "movement" for R21, "zone" for R13 from a locked zone,
-- "outside" for R13 from outside the world, rev 141). R5: a server correction should release the
-- player's reserved block (Systems/Ice can subscribe here).
function Movement.onReturned(fn: (Player, string) -> ())
	table.insert(returnedListeners, fn)
end

-- The only server moves after spawning: the R21 return to the last valid position and the R13
-- return from a locked zone (Systems/Zones). Puts the character at `pos` (keeping its facing,
-- stopping its motion), restarts the movement track there with an empty budget (a correction
-- never hands out a fresh burst; time refills it) and tells the listeners. No remote leads here.
function Movement.returnTo(player: Player, pos: Vector3, why: string): boolean
	local c = player.Character
	local r = root(player)
	if not c or not r then
		return false
	end
	c:PivotTo(CFrame.new(pos + Vector3.new(0, 0.5, 0)) * r.CFrame.Rotation)
	r.AssemblyLinearVelocity = Vector3.zero
	Movement.reset(player, 0, true)
	for _, fn in returnedListeners do
		task.spawn(fn, player, why)
	end
	return true
end

-- R21. Returns true and the validated position when this tick may count (ring, trace, unlock);
-- false and nil otherwise. Callers measure proximity from that position only.
function Movement.check(player: Player): (boolean, Vector3?)
	local r = root(player)
	if not r then
		return false, nil
	end
	local now = clock()
	local tr, fresh = trackOf(player, r)
	local ok = if fresh then Movement.allowedAt(player, r.Position) else sample(player, tr, r, now)
	if ok then
		return true, r.Position
	end
	-- failure: 3 failures within WINDOW s return the character to its last valid position
	local recent = {}
	for _, t in tr.fails do
		if now - t <= Movement.WINDOW then
			table.insert(recent, t)
		end
	end
	table.insert(recent, now)
	tr.fails = recent
	if #recent >= Movement.FAILS then
		tr.fails = {}
		if Movement.returnTo(player, tr.valid, "movement") then
			print(`[movement] returned {player.Name} to the last valid position`)
		end
	end
	return false, nil
end

function Movement.start()
	local function onCharacter(player: Player)
		task.defer(function()
			local stun = stuns[player]
			if stun and stun.character ~= player.Character then
				Movement.clearStun(player)
			end
			Movement.apply(player)
			Movement.reset(player)
		end)
	end
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			onCharacter(player)
		end)
	end)
	for _, player in Players:GetPlayers() do
		player.CharacterAdded:Connect(function()
			onCharacter(player)
		end)
		if player.Character then
			onCharacter(player)
		end
	end
	Players.PlayerRemoving:Connect(function(player)
		Movement.clearStun(player)
		tracks[player] = nil
		movedAt[player] = nil
		placedAt[player] = nil
	end)
	-- the movement budget follows every character between checks (samples never count as
	-- failures and never move anyone; only Movement.check does)
	task.spawn(function()
		while true do
			task.wait(Movement.SAMPLE)
			local now = clock()
			for player in tracks do
				local r = root(player)
				if r and player.Parent == Players then
					local tr = trackOf(player, r)
					local ok, err = pcall(sample, player, tr, r, now)
					if not ok then
						warn(`[movement] sample failed for {player.Name}: {err}`)
					end
				end
			end
		end
	end)
	-- boosts and passes can change walk speed modifiers later: re-apply on Perks changes
	Perks.onChanged(function(player: Player?)
		if player then
			Movement.apply(player)
		else
			for _, p in Players:GetPlayers() do
				Movement.apply(p)
			end
		end
	end)
end

return Movement
