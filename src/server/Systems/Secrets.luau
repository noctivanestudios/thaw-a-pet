--!strict
-- Secrets (GAME_SPEC R28, §4 Secrets; SEC-01): the server decides every find; no remote reports one.
--
-- * Anchors: world/Secrets writes one Configuration per single secret or chain step (At, Area, Kind,
--   Prompt, Glow, Emblem) and World.install moves the folder to ServerStorage, so no Workspace prop
--   carries a secret marker. The catalogue (Server/Secrets/Catalogue) gives each its trigger, condition
--   and zone; Logic/SecretLogic decides.
-- * Place: a 0.5 s poll per player tests only the place anchors of the area the character stands in
--   (ZoneLogic.areaAt, the lobby as "hub"; at most 4 an area): the root within the radius at standing
--   height, on ground (a ray down from the root), no movement flag in the last 2 s (an R21 overdraw,
--   a server move or a jump between two polls, a new character), the condition and the zone, held 1 s.
-- * Prompt: the world builder's ProximityPrompts (one verb, 8 studs, line of sight) are matched to
--   their anchors by position at start; ProximityPromptService.PromptTriggered is re-checked here (the
--   root within 10 studs of the prompt's part, a clear ray from the head, at most 2 tries a second, the
--   condition and the zone).
-- * Dig: Catch.onCaught with the catch point: a `dig` twist pet within 15 studs of the anchor (paid
--   or bound prizes count for none).
-- * Finds go through Systems/Achievements: secretFound (a single secret) or secretStep (a chain step,
--   in order only; a step out of order does nothing). Each marks once, grants once, fires
--   AchievementDone (and SecretStep per chain step) and shows one toast.
-- * Lit chain props (SEC-02): the state snapshot's `secretLit` lists, for this player only, the lit
--   look of each chain step done (a lantern's window, a star stone's face) and the next step's zone
--   for its emblem; Controllers/SecretGlowController draws them locally. Nothing about a step not yet
--   done is sent.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local SecretLogic = require(ReplicatedStorage.Shared.Logic.SecretLogic)
local SpeciesConditions = require(ReplicatedStorage.Shared.Logic.SpeciesConditions)
local ZoneLogic = require(ReplicatedStorage.Shared.Logic.ZoneLogic)
local AchievementLogic = require(ReplicatedStorage.Shared.Logic.AchievementLogic)
local Catalogue = require(script.Parent.Parent.Secrets.Catalogue)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Achievements = require(script.Parent.Achievements)
local Movement = require(script.Parent.Movement)
local Catch = require(script.Parent.Catch)
local Sync = require(script.Parent.Sync)
local QA = require(script.Parent.QA)

local Secrets = {}

Secrets.POLL = 0.5 -- seconds between place checks (the area poll)
Secrets.FOLDER = "SecretAnchors" -- world/Secrets.FOLDER in ServerStorage
Secrets.PROMPT_MATCH = 0.75 -- studs between a prompt's part and its anchor

export type Anchor = {
	name: string,
	id: string,
	step: number?, -- a chain step (nil: a single secret)
	at: Vector3,
	area: string, -- "hub" or a zone id
	kind: string, -- the prop's PropKind
	prompt: boolean,
	glow: CFrame?,
	emblem: CFrame?,
}

local anchors: { [string]: Anchor } = {}
local placeByArea: { [string]: { Anchor } } = {}
local digs: { Anchor } = {}
local promptOf: { [ProximityPrompt]: Anchor } = {}

type Track = {
	root: BasePart?,
	pos: Vector3?,
	t: number,
	flaggedAt: number?,
	since: { [string]: number? },
	fired: { [string]: boolean },
	tries: { number },
}
local tracks: { [Player]: Track } = {}

local function stepOf(a: Anchor): SecretLogic.Step?
	local s = Catalogue.byId[a.id]
	local where = if s then Catalogue.places[s.id] else nil
	return if where then where[a.step or 1] else nil
end

-- Reads the anchors (ServerStorage.SecretAnchors, or `folder` for tests). Returns how many it read.
function Secrets.load(folder: Instance?): number
	table.clear(anchors)
	table.clear(placeByArea)
	table.clear(digs)
	local f = folder or ServerStorage:FindFirstChild(Secrets.FOLDER)
	if not f then
		warn("[secrets] no SecretAnchors in ServerStorage: no secret can be found")
		return 0
	end
	local n = 0
	for _, c in f:GetChildren() do
		local id, stepText = string.match(c.Name, "^([^#]+)#?(%d*)$")
		local at, area, kind = c:GetAttribute("At"), c:GetAttribute("Area"), c:GetAttribute("Kind")
		local s = if id then Catalogue.byId[id] else nil
		local step = if stepText and stepText ~= "" then tonumber(stepText) else nil
		if
			s
			and s.built
			and typeof(at) == "Vector3"
			and type(area) == "string"
			and type(kind) == "string"
			and (step == nil) == (s.steps == nil)
			and Catalogue.places[s.id] ~= nil
			and Catalogue.places[s.id][step or 1] ~= nil
		then
			local glow, emblem = c:GetAttribute("Glow"), c:GetAttribute("Emblem")
			local a: Anchor = {
				name = c.Name,
				id = s.id,
				step = step,
				at = at,
				area = area,
				kind = kind,
				prompt = c:GetAttribute("Prompt") == true,
				glow = if typeof(glow) == "CFrame" then glow else nil,
				emblem = if typeof(emblem) == "CFrame" then emblem else nil,
			}
			anchors[a.name] = a
			n += 1
			local trigger = Catalogue.places[s.id][step or 1].trigger.kind
			if trigger == "place" then
				placeByArea[area] = placeByArea[area] or {}
				table.insert(placeByArea[area], a)
			elseif trigger == "dig" then
				table.insert(digs, a)
			end
		else
			warn(`[secrets] anchor {c.Name} does not match the catalogue: ignored`)
		end
	end
	-- a built step without its anchor cannot be found (world/Secrets found no room for its prop)
	for _, s in Catalogue.list do
		if s.built then
			for k = 1, s.steps or 1 do
				local name = SecretLogic.anchorName(s.id, if s.steps then k else nil)
				if not anchors[name] then
					warn(`[secrets] no anchor for {name}: it cannot be found in this world`)
				end
			end
		end
	end
	return n
end

-- Matches the world's prompts to the prompt anchors by position. Returns how many it matched.
function Secrets.bindPrompts(world: Instance?): number
	table.clear(promptOf)
	if not world then
		return 0
	end
	local n = 0
	for _, d in world:GetDescendants() do
		if d:IsA("ProximityPrompt") and d.Parent and d.Parent:IsA("BasePart") then
			local p = (d.Parent :: BasePart).Position
			for _, a in anchors do
				if a.prompt and (a.at - p).Magnitude <= Secrets.PROMPT_MATCH then
					promptOf[d] = a
					n += 1
					break
				end
			end
		end
	end
	return n
end

-- Whether anchor `a` can still count for this profile: its secret is not found and, for a chain, it
-- is the next step.
local function open(profile: any, a: Anchor): boolean
	if AchievementLogic.isDone(profile, a.id) then
		return false
	end
	local s = Catalogue.byId[a.id]
	if not s or not s.built then
		return false
	end
	if a.step == nil then
		return true
	end
	local have = AchievementLogic.data(profile).steps[a.id]
	return SecretLogic.nextStep(if type(have) == "number" then have else 0, s.steps or 1, a.step)
end

local function fire(player: Player, a: Anchor): boolean
	if a.step then
		return Achievements.secretStep(player, a.id, a.step)
	end
	return Achievements.secretFound(player, a.id)
end

local function trackOf(player: Player): Track
	local tr = tracks[player]
	if not tr then
		tr = { t = os.clock(), since = {}, fired = {}, tries = {} }
		tracks[player] = tr
	end
	return tr
end

local function characterParts(): { Instance }
	local out: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(out, p.Character)
		end
	end
	return out
end

-- Whether the character stands on something: a ray down from its root (hip height and a margin).
local function grounded(character: Model, root: BasePart): boolean
	local h = character:FindFirstChildOfClass("Humanoid")
	if not h or h.Health <= 0 then
		return false
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = characterParts()
	local reach = root.Size.Y / 2 + h.HipHeight + 1.2
	return Workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), params) ~= nil
end

local function areaOf(pos: Vector3): string?
	local zone = ZoneLogic.areaAt(pos)
	if zone then
		return zone
	end
	return if ZoneLogic.inLobby(pos) then "hub" else nil
end

-- One poll of one player: movement flags, then the place anchors of the area they stand in. Returns
-- whether the player had a character to check.
function Secrets.poll(player: Player, now: number): boolean
	local profile = PlayerData.get(player)
	local character = player.Character
	local r = character and character:FindFirstChild("HumanoidRootPart")
	local tr = trackOf(player)
	if not profile or not character or not r or not r:IsA("BasePart") then
		tr.root, tr.pos = nil, nil
		return false
	end
	local root = r :: BasePart
	local pos = root.Position
	-- a new character (spawn, respawn) or a move no walk explains (a teleport, a fling, a server move)
	if tr.root ~= root or (tr.pos and SecretLogic.jumped(tr.pos, pos, now - tr.t, Movement.walkSpeed(player))) then
		tr.flaggedAt = now
	end
	local budget = Movement.budget(player)
	if budget and budget < 0 then
		tr.flaggedAt = now -- R21: the movement budget is overdrawn
	end
	tr.root, tr.pos, tr.t = root, pos, now
	local area = areaOf(pos)
	local list = if area then placeByArea[area] else nil
	if not list then
		table.clear(tr.since)
		table.clear(tr.fired)
		return true
	end
	local ground: boolean? = nil
	local ctx = SpeciesConditions.live()
	for _, a in list do
		local step = stepOf(a)
		if step and open(profile, a) then
			if ground == nil then
				ground = grounded(character :: Model, root)
			end
			local ready = SecretLogic.placeReady(step, a.at, {
				pos = pos,
				grounded = ground == true,
				flaggedAt = tr.flaggedAt,
				now = now,
				ctx = ctx,
				zones = profile.zones,
			})
			local since, done = SecretLogic.dwell(tr.since[a.name], now, ready)
			tr.since[a.name] = since
			if not ready then
				tr.fired[a.name] = nil
			elseif done and not tr.fired[a.name] then
				tr.fired[a.name] = true
				fire(player, a)
			end
		else
			tr.since[a.name] = nil
		end
	end
	return true
end

-- A world prompt was triggered: re-check it here. Returns whether it counted (and the reason if not).
function Secrets.onPrompt(prompt: ProximityPrompt, player: Player): (boolean, string?)
	local a = promptOf[prompt]
	local profile = PlayerData.get(player)
	if not a or not profile then
		return false, "unknown"
	end
	local step = stepOf(a)
	if not step or not open(profile, a) then
		return false, "closed"
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local head = character and character:FindFirstChild("Head")
	local tr = trackOf(player)
	local clear = false
	if character and head and head:IsA("BasePart") and prompt.Parent and prompt.Parent:IsA("BasePart") then
		local target = (prompt.Parent :: BasePart).Position
		local prop = prompt.Parent:FindFirstAncestorOfClass("Model")
		local exclude = characterParts()
		if prop then
			table.insert(exclude, prop)
		end
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = exclude
		local d = target - head.Position
		clear = d.Magnitude < 0.2 or Workspace:Raycast(head.Position, d.Unit * (d.Magnitude - 0.1), params) == nil
	end
	local ok, why, tries = SecretLogic.promptOk(step, a.at, {
		root = if root and root:IsA("BasePart") then root.Position else nil,
		clear = clear,
		tries = tr.tries,
		now = os.clock(),
		ctx = SpeciesConditions.live(),
		zones = profile.zones,
	})
	tr.tries = tries
	if not ok then
		return false, why
	end
	return fire(player, a), nil
end

-- A catch (Catch.onCaught): a dig secret when a `dig` twist pet was caught near its anchor.
function Secrets.onCaught(player: Player, info: any): boolean
	local profile = PlayerData.get(player)
	if not profile or type(info) ~= "table" or info.paid == true or typeof(info.at) ~= "Vector3" then
		return false
	end
	local ctx = SpeciesConditions.live()
	for _, a in digs do
		local step = stepOf(a)
		if step and a.area == info.biome and open(profile, a) then
			if SecretLogic.digOk(step, a.at, info.at, info.twist, ctx, profile.zones) then
				return fire(player, a)
			end
		end
	end
	return false
end

-- What this player's client draws lit (state `secretLit`): each chain step done, with the next
-- step's zone for its emblem while the chain is open. Nothing of a step not yet done.
export type Lit = { kind: string, glow: CFrame, emblem: CFrame?, next: string? }
function Secrets.litFor(profile: any): { Lit }
	local out: { Lit } = {}
	local data = AchievementLogic.data(profile)
	for _, s in Catalogue.list do
		if s.steps and s.built then
			local found = AchievementLogic.isDone(profile, s.id)
			local have = if found then s.steps else (if type(data.steps[s.id]) == "number" then data.steps[s.id] else 0)
			for k = 1, math.min(have, s.steps) do
				local a = anchors[SecretLogic.anchorName(s.id, k)]
				if a and a.glow then
					local nextStep = if not found and k < s.steps then Catalogue.places[s.id][k + 1] else nil
					table.insert(out, {
						kind = if a.kind == "StoneLantern" then "lantern" else "star",
						glow = a.glow,
						emblem = if nextStep then a.emblem else nil,
						next = if nextStep then (nextStep.zone or "hub") else nil,
					})
				end
			end
		end
	end
	return out
end

-- Read helpers for tests and QA.
function Secrets.anchor(name: string): Anchor?
	return anchors[name]
end
function Secrets.promptFor(name: string): ProximityPrompt?
	for prompt, a in promptOf do
		if a.name == name then
			return prompt
		end
	end
	return nil
end

function Secrets.start()
	if not SecretLogic.ENABLED then
		return
	end
	local n = Secrets.load()
	local p = Secrets.bindPrompts(Workspace:FindFirstChild("World"))
	print(`[secrets] {n} anchors, {p} prompts`)
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt, player: Player)
		if promptOf[prompt] then
			Secrets.onPrompt(prompt, player)
		end
	end)
	Catch.onCaught(function(player, info)
		Secrets.onCaught(player, info)
	end)
	Movement.onReturned(function(player)
		trackOf(player).flaggedAt = os.clock()
	end)
	Sync.addProvider(function(player, state)
		local profile = PlayerData.get(player)
		if profile then
			state.secretLit = Secrets.litFor(profile)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		tracks[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(Secrets.POLL)
			local now = os.clock()
			for _, player in Players:GetPlayers() do
				local ok, err = pcall(Secrets.poll, player, now)
				if not ok then
					warn(`[secrets] poll failed for {player.Name}: {err}`)
				end
			end
		end
	end)
	-- QA (Studio, allowlist): where the anchors are, and a walk-free move next to one for the checklist
	local function qaPlayer(userId: unknown): Player?
		local pl = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
		return if pl and QA.allowed(true, pl.UserId) then pl else nil
	end
	QA.register("secretAnchors", "secretAnchors() every secret anchor: name, area, kind, prompt, position", function()
		local out = {}
		for name, a in anchors do
			table.insert(out, { name = name, area = a.area, kind = a.kind, prompt = a.prompt, at = a.at })
		end
		table.sort(out, function(x, y)
			return x.name < y.name
		end)
		return out
	end)
	QA.register(
		"secretGo",
		"secretGo(userId, name, dx?, dz?) move the character beside an anchor (a server move: counts as a flag)",
		function(userId, name, dx, dz)
			local pl = qaPlayer(userId)
			local a = if type(name) == "string" then anchors[name] else nil
			local character = pl and pl.Character
			if not pl or not a or not character then
				return false
			end
			local ox = if type(dx) == "number" and dx == dx then math.clamp(dx, -40, 40) else 0
			local oz = if type(dz) == "number" and dz == dz then math.clamp(dz, -40, 40) else -6
			character:PivotTo(CFrame.new(a.at + Vector3.new(ox, 4, oz)))
			Movement.reset(pl)
			trackOf(pl).flaggedAt = os.clock()
			return true
		end
	)
end

return Secrets
