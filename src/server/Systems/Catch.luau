--!strict
-- Thaw & Catch (GAME_SPEC R19, R20, R21, §4 Catch, CAT-01). A cracked block's prize is released as
-- a server-simulated runner owned by the cracking player (release mode "catch"). The runner is an
-- anchored, invisible root part (tag "PetRunner") whose CFrame the server sets at 10 Hz; the same pose
-- goes out WITH its server clock stamp (Workspace:GetServerTimeNow()) and a blink counter in one
-- attribute, Pose (SnapshotLogic.encode; Codex audit 2026-12-04 #1, #11: a separate stamp could pair
-- with another tick's CFrame), with attributes Owner, Ring, State, Archetype, Species, Rarity,
-- Variant, Size; clients draw the pet between the stamped poses (SnapshotLogic) and the ring. The ring fills while the owner is
-- within their net radius, drains outside it; at 1 the prize is granted (Rewards.grant) and the
-- reveal plays. Too far or too long out of range: the pet re-freezes into a personal block (Small,
-- or the species' minimum class, rev 38) on the spot, same prize, half thaw time, reserved for its
-- re-freeze window (rev 139: at least 90 s, longer for slow blocks; EconomyLogic.refreezeSeconds).
--
-- Steering (rev 21) is CatchLogic.steer with a raycast probe: the runner looks along 16 lines for
-- what a player would bump into (RespectCanCollide: walls, props, ice blocks; not characters or
-- runners), slides along anything it still meets, and runs at its archetype speed x the zone's
-- speed. In range also counts where the owner's screen shows it (CatchLogic.nearOwner).
-- Rev 27: it stands only on walkable ground (each area's Ground and Path folders), never on props,
-- rocks, ice blocks or fences, at most CatchLogic.CLIMB above the zone floor; its eyes are at knee
-- height, so anything a player would have to jump onto is a wall. Rev 86: low snow drifts
-- (CatchLogic.RUNNER_GROUND) are ground it steps over; re-frozen blocks still stand on Ground/Path.
-- Rev 73 (escape styles, ZON-02 runner part, ZON-08): Vaulters jump what stands in their flee line
-- (the hurdle raycasts below), Zigzaggers cut, Blinkers blink to a marked spot; Dig and Slide twists
-- per species; every trick interval is divided by the zone's trick rate (Config/Biomes); on Polar's
-- slick sheets (Logic/SlickLogic, from the zone's IceField) runners speed up and turn at half rate.
-- The client draws each trick from the attributes State, TrickTo (the mark, landing or cut line),
-- TrickAt (server time it began) and TrickDur, plus Style, Twist and OnSlick. `Catch.onCaught` tells
-- listeners how a pet was caught. Field Notes: a pet caught on a slick sheet carries the `slick` flag
-- (a Notes.catchFlags reader, ZON-08 "catch a pet on slick ice"); "catch a sliding pet" reads the
-- species' twist (Config/Pets `twist`, from Config/Archetypes).
-- Spec rev 162b (owner 2026-12-09: "Make the pet start running away a bit later. It starts running while
-- my ice-breaking animation is still playing."): a fresh runner stands where its block stood (State
-- "breakout") until the client's break animation of the block's class has ended and a beat more
-- (Config/Breakout, CatchLogic.breakout): no ring during the break, the ring fills during the beat while
-- the owner's net covers it, no re-freeze clock during either; then it bolts (the owner's controls come
-- back with the camera, before the bolt).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local Archetypes = require(ReplicatedStorage.Shared.Config.Archetypes)
local CatchLogic = require(ReplicatedStorage.Shared.Logic.CatchLogic)
local StunLogic = require(ReplicatedStorage.Shared.Logic.StunLogic)
local Guard = require(script.Parent.Parent.Net.Guard)
local IceLogic = require(ReplicatedStorage.Shared.Logic.IceLogic)
local IceSpawnLogic = require(ReplicatedStorage.Shared.Logic.IceSpawnLogic)
local SlickLogic = require(ReplicatedStorage.Shared.Logic.SlickLogic)
local SnapshotLogic = require(ReplicatedStorage.Shared.Logic.SnapshotLogic)
local ZoneLogic = require(ReplicatedStorage.Shared.Logic.ZoneLogic) -- SCAR-05: a runner in the Heartwood
local HazardLogic = require(ReplicatedStorage.Shared.Logic.HazardLogic) -- CAT-05: a flight's hazard boxes
local HeartwoodLayout = require(ReplicatedStorage.Shared.HeartwoodLayout)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Rewards = require(script.Parent.Rewards)
local RareFind = require(script.Parent.RareFind)
local Ice = require(script.Parent.Ice)
local Movement = require(script.Parent.Movement)
local Encounters = require(script.Parent.Encounters)
local EncounterLogic = require(ReplicatedStorage.Shared.Logic.EncounterLogic)
local Crossing = require(ReplicatedStorage.Shared.Logic.WildCrossing)
local Achievements = require(script.Parent.Achievements)
local Analytics = require(script.Parent.Parent.Analytics)
local StatLogic = require(ReplicatedStorage.Shared.Logic.StatLogic)
local Bonuses = require(script.Parent.Bonuses)
local Effects = require(script.Parent.Parent.Data.CompanionEffects)
local Perks = require(script.Parent.Perks)
local Focus = require(script.Parent.Focus)
local KillSwitch = require(script.Parent.KillSwitch)
local MeetLogic = require(ReplicatedStorage.Shared.Logic.MeetLogic) -- EXP-01 S4 (Systems/ExpMeet)
local PetLogic = require(ReplicatedStorage.Shared.Logic.PetLogic)

local Catch = {}

-- Prizes whose pet was on a slick sheet when caught (set just before the grant, read by the Field
-- Notes flag reader during it; weak keys so a prize table is never kept alive here).
local caughtOnSlick: { [Rewards.Prize]: boolean } = setmetatable({}, { __mode = "k" }) :: any

type StunState = {
	character: Model?,
	distances: CatchLogic.Trail,
	feet: CatchLogic.Trail,
	lane: StunLogic.Lane?,
	tells: number,
	hits: number,
	nextTell: number,
	speed: number,
}

local panelOpen: { [Player]: boolean } = {}
local immuneUntil: { [Player]: number } = {}
local seenRush: { [Player]: boolean } = {}

type Run = {
	prize: Rewards.Prize,
	owner: Player,
	part: BasePart,
	archetype: string,
	home: Vector3,
	biome: string,
	boundsCentre: Vector3,
	boundsHalf: Vector2,
	r: CatchLogic.Runner,
	world: CatchLogic.World, -- what it steers by (updated each tick)
	trail: CatchLogic.Trail, -- recent ground positions (os.clock), for the owner's view
	ring: number,
	outFor: number, -- seconds out of range (continuous)
	giveUpFor: number, -- seconds out of range and farther than CatchLogic.chaseDist (continuous)
	farFor: number, -- seconds farther than CatchLogic.refreezeDist(the zone's chase space) (continuous)
	rate: number,
	ringNet: number?,
	ringBoots: number?,
	ringPets: { any }?,
	ringLive: { any }?,
	ringEffect: Effects.Effect?,
	drain: number, -- ring drain per second outside the net (stat "ringDrain": Steady)
	grace: number, -- seconds outside the net before it drains (stat "ringGrace": Steady)
	rng: Random,
	started: number,
	inRangeFor: number, -- seconds in range so far (for measured catch times)
	freeze: Freeze?, -- getting away: ice grows, then the block
	twist: string?, -- R27: "dig" | "slide" | "flight" (Config/Archetypes; flight only where CatchLogic.flightAllowed)
	state: string, -- the State attribute last sent (CatchLogic.state)
	cuts: number, -- blinks so far (sent in Pose: clients never draw a jump as a glide)
	drawn: Vector3, -- the drawn position last sent
	retryAt: number, -- os.clock before which a re-freeze that found no spot is not searched again
	errors: number, -- ticks that threw (audit P3: recovered, then the chase ends)
	fails: number, -- re-freeze searches that found no spot (audit 2026-12-05 N1: wide, then parked)
	stun: StunState?,
	encounter: Encounters.State?,
	crossing: string?,
	visitor: Encounters.Visitor?,
	nextTry: number?,
	lastCheck: Vector3?,
	lastCheckTime: number?,
	cls: string?, -- the cracked block's ice class: how long it breaks out (rev 162b, Config/Breakout)
	-- EXP-01 Living Field S4: a calm meeting instead of the chase (Logic/MeetLogic), set at release while
	-- Systems/ExpMeet holds Catch.useMeet (the experiment flag; Studio only). nil: the chase as always.
	meet: MeetLogic.Meet?,
}

type Freeze = { at: number, why: string, cframe: CFrame, size: Vector3, toward: Vector3 }

local runs: { [Player]: Run } = {}
local folder: Folder

-- EXP-01 Living Field S4 (Systems/ExpMeet, through Experiments.whileOn): while held, a new release meets
-- calmly (Logic/MeetLogic) instead of the chase: no encounter, stun, crossing or flight, MeetLogic's steering
-- and fill, no timeout re-freeze. A run keeps the mode it was released in. Returns the release.
local meetHolds = 0
function Catch.useMeet(): () -> ()
	meetHolds += 1
	local held = true
	return function()
		if held then
			held = false
			meetHolds -= 1
		end
	end
end

function Catch.active(player: Player): boolean
	return runs[player] ~= nil
end

function Catch.runnerOf(player: Player): BasePart?
	local run = runs[player]
	return run and run.part
end

local function params(ignore: { Instance }): RaycastParams
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = ignore
	return rp
end

-- Decor runners walk over as ground (CatchLogic.RUNNER_GROUND, spec rev 86: low snow drifts), found
-- once the zones are built. Studio gate 2026-12-05: the knee-high eyes saw only a drift's crest, so
-- a runner waded through its low ends with its feet up to 0.8 studs under the snow.
local groundDecor: { Instance }? = nil
local function runnerGround(): { Instance }
	if groundDecor then
		return groundDecor
	end
	local world = Workspace:FindFirstChild("World")
	local biomes = world and world:FindFirstChild("Biomes")
	local list: { Instance } = {}
	if not biomes then
		return list
	end
	for _, d in biomes:GetDescendants() do
		local kind = d:GetAttribute("PropKind")
		if d:IsA("Model") and type(kind) == "string" and CatchLogic.RUNNER_GROUND[kind] then
			table.insert(list, d)
		end
	end
	groundDecor = list
	return list
end

-- What a runner sees: what players collide with (decor that players walk through, the cracked
-- block's hitbox, icicles do not count), never characters or runners, nor the decor it walks over.
local function sightParams(): RaycastParams
	local ignore: { Instance } = { folder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	for _, d in runnerGround() do
		table.insert(ignore, d)
	end
	local rp = params(ignore)
	rp.RespectCanCollide = true
	return rp
end

-- Walkable ground (rev 27): the Ground and Path folders of the hub and every zone (rev 73: and the
-- Polar Slick sheets), and nothing else, so a runner never stands on a prop, a rock, an ice block or
-- a fence. Found once the world is built.
local walkParams: RaycastParams? = nil
local function walkable(): RaycastParams
	if walkParams then
		return walkParams
	end
	local include: { Instance } = {}
	local world = Workspace:FindFirstChild("World")
	local areas: { Instance } = {}
	local hub = world and world:FindFirstChild("Hub")
	if hub then
		table.insert(areas, hub)
	end
	local biomes = world and world:FindFirstChild("Biomes")
	if biomes then
		for _, area in biomes:GetChildren() do
			table.insert(areas, area)
		end
	end
	-- SCAR-05: the Heartwood's ground and path (a pet released there runs and re-freezes on them)
	local heartwood = world and world:FindFirstChild("Heartwood")
	if heartwood then
		table.insert(areas, heartwood)
	end
	for _, area in areas do
		for _, name in { "Ground", "Path", SlickLogic.FOLDER } do
			local f = area:FindFirstChild(name)
			if f then
				table.insert(include, f)
			end
		end
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = include
	rp.RespectCanCollide = true
	if #include > 0 then
		walkParams = rp
	end
	return rp
end

-- What a runner stands on: the walkable ground and the decor it walks over (spec rev 86).
local stepParams: RaycastParams? = nil
local function runnerFloor(): RaycastParams
	if stepParams then
		return stepParams
	end
	local base = walkable()
	local include = table.clone(base.FilterDescendantsInstances)
	if #include == 0 then
		return base
	end
	for _, d in runnerGround() do
		table.insert(include, d)
	end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = include
	rp.RespectCanCollide = true
	stepParams = rp
	return rp
end

-- The floor height a downward hit gives, or nil: none, or the base layer under a landmark's ground cut
-- (CatchLogic.UNDER_CUT, Studio G4 D1: the Radiant Scar's pit, under the crater's bank and slopes).
local function floorOf(hit: RaycastResult?): number?
	if not hit or hit.Instance:GetAttribute(CatchLogic.UNDER_CUT) == true then
		return nil
	end
	return hit.Position.Y
end

-- CatchLogic.Floor on the live world: the highest surface a runner stands on at or below `fromY`.
local function floorAt(x: number, z: number, fromY: number): number?
	return floorOf(Workspace:Raycast(Vector3.new(x, fromY, z), Vector3.new(0, -60, 0), runnerFloor()))
end

-- The ground a re-frozen block stands on: walkable ground only, never a drift (CAT-03-AC4), never the pit.
local function groundAt(x: number, z: number, fromY: number): number?
	return floorOf(Workspace:Raycast(Vector3.new(x, fromY, z), Vector3.new(0, -60, 0), walkable()))
end

-- A ray on a flat rectangular floor also proves support up to that face's edge.
-- On slopes or irregular surfaces return only the point actually tested.
local function floorSpan(a: Vector3, b: Vector3, fromY: number): number?
	local hit = Workspace:Raycast(Vector3.new(a.X, fromY, a.Z), Vector3.new(0, -60, 0), walkable())
	local y = floorOf(hit)
	if not hit or not y or y < a.Y - CatchLogic.FLY_DROP then
		return nil
	end
	local part = hit.Instance
	if not part:IsA("Part") or part.Shape ~= Enum.PartType.Block or math.abs(part.CFrame.UpVector.Y) < 0.999999 then
		return 0
	end
	local delta = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
	if delta.Magnitude < 1e-5 then
		return 0
	end
	local _, edge = CatchLogic.boxSpan({ cframe = part.CFrame, size = part.Size }, a, delta.Unit)
	return edge or 0
end

-- The floor runners steer by: nil while no walkable ground is built (a bare place; CatchLogic keeps
-- the height then), since a floor that finds nothing anywhere now blocks every step (audit #4).
local function floorProvider(): CatchLogic.Floor?
	return if #walkable().FilterDescendantsInstances > 0 then floorAt else nil
end

-- The runner's eyes (CatchLogic.Probe): a ray at knee height above its ground. Anything it meets
-- there is a wall, slopes included: a player would have to jump onto it, so the runner goes round.
local KNEE = 1
-- Only actual movement sweeps the runner's core. Keep the compass rays
-- and sight checks thin. A single centre ray missed reeds and narrow trunks.
local RUNNER_CORE = Vector3.new(0.44, 0.84, 0.44)
local function makeProbe(rp: RaycastParams, height: number): CatchLogic.Probe
	return function(origin: Vector3, dir: Vector3, range: number, sweep: boolean?): (number, Vector3?)
		local o = Vector3.new(origin.X, origin.Y + height, origin.Z)
		local hit = if sweep
			then Workspace:Blockcast(CFrame.new(o + Vector3.new(0, 0.32, 0)), RUNNER_CORE, dir * range, rp)
			else Workspace:Raycast(o, dir * range, rp)
		if not hit then
			return range, nil
		end
		local n = Vector3.new(hit.Normal.X, 0, hit.Normal.Z)
		return hit.Distance, if n.Magnitude > 0.1 then n else -dir
	end
end

-- Engine tests: the eyes and the floor runners use on the live world.
function Catch.probe(height: number?): CatchLogic.Probe
	return makeProbe(sightParams(), height or KNEE)
end
function Catch.floor(): CatchLogic.Floor
	return floorAt
end
-- ... the decor they walk over (spec rev 86), and the ground a re-frozen block stands on.
function Catch.runnerGround(): { Instance }
	return runnerGround()
end
function Catch.ground(): CatchLogic.Floor
	return groundAt
end

-- The Vaulter's hurdle (CatchLogic.Hurdle, rev 73) on the live world, with what the runner sees
-- (`rp`). One ray along the line at the highest height it may jump (anything higher on the line, a
-- trunk, a wall or an overhang, refuses the vault); one knee-high ray back from the end of the span
-- (the far side); TOP_RAYS rays down over it (its top); then the landing: the first spot past the far
-- side with a body's room free of anything players collide with except walkable floor.
local TOP_RAYS = 4
local LAND_STEP = 1.5
local landParams: OverlapParams? = nil
local function landingParams(): OverlapParams
	if landParams then
		return landParams
	end
	local exclude: { Instance } = { folder }
	for _, f in runnerFloor().FilterDescendantsInstances do
		table.insert(exclude, f) -- walkable ground and the drifts it walks over (spec rev 86)
	end
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = exclude
	op.RespectCanCollide = true
	op.MaxParts = 1
	landParams = op
	return op
end

local function makeHurdle(rp: RaycastParams): CatchLogic.Hurdle
	return function(from: Vector3, dir: Vector3, front: number, span: number, maxTop: number, minLand: number?)
		local base = from.Y
		if Workspace:Raycast(Vector3.new(from.X, base + maxTop + 0.5, from.Z), dir * span, rp) then
			return nil, nil, nil
		end
		local far = Vector3.new(from.X, base + KNEE, from.Z) + dir * span
		local hit = Workspace:Raycast(far, -dir * (span - front + 0.05), rp)
		if not hit then
			return nil, nil, nil
		end
		local back = span - (hit.Position - far).Magnitude
		if back <= front then
			return nil, nil, nil
		end
		local top = 0
		for i = 0, TOP_RAYS - 1 do
			local d = front + 0.3 + math.max(0, back - front - 0.6) * i / (TOP_RAYS - 1)
			local p = from + dir * d
			local down =
				Workspace:Raycast(Vector3.new(p.X, base + maxTop + 0.5, p.Z), Vector3.new(0, -(maxTop + 1.5), 0), rp)
			if down then
				top = math.max(top, down.Position.Y - base)
			end
		end
		if top > maxTop then
			return nil, nil, nil
		end
		local op = landingParams()
		-- rev 167: a long leap searches its landing from minLand on
		local land = math.max(back + CatchLogic.BODY + CatchLogic.VAULT_LAND_GAP, minLand or 0)
		while land <= span do
			local p = from + dir * land
			local centre = Vector3.new(p.X, base + CatchLogic.BODY + 0.3, p.Z)
			if #Workspace:GetPartBoundsInRadius(centre, CatchLogic.BODY, op) == 0 then
				return land, back, top
			end
			land += LAND_STEP
		end
		return nil, nil, nil
	end
end

-- Engine tests: the hurdle runners use on the live world.
function Catch.hurdle(): CatchLogic.Hurdle
	return makeHurdle(sightParams())
end

-- Slick sheets (R32) per zone, from the zone's IceField (Logic/SlickLogic), found once; only where
-- the world builder has built them (no invisible ice: SlickLogic.FOLDER beside the IceField).
-- Flight (spec rev 173, R27 Flight, CAT-05) ----------------------------------------------------------------
-- The spatial queries a flight decision uses (CatchLogic.tryFlight counts them, at most FLY_QUERIES): a ray
-- that meets anything players collide with (the runner's sight: never characters, runners or the drifts it
-- walks over), a box free of the same, walkable ground only (a landing is never on a drift, a prop or a
-- roof), the hazard boxes, the drifts' boxes (never a landing in one) and the secret spots (never within
-- FLY_SECRET of one, along the whole arc). PathfindingService is never used at run time (DECISIONS rev 173
-- default 13): the engine spec uses it as the oracle of the side route.
local function makeRay(rp: RaycastParams): (from: Vector3, to: Vector3) -> (number?, Instance?)
	return function(from: Vector3, to: Vector3): (number?, Instance?)
		local hit = Workspace:Raycast(from, to - from, rp)
		if hit then
			return (hit.Position - from).Magnitude, hit.Instance
		end
		return nil, nil
	end
end

local function roomParams(rp: RaycastParams): OverlapParams
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = rp.FilterDescendantsInstances
	op.RespectCanCollide = true
	op.MaxParts = 1
	return op
end

local function makeRoom(op: OverlapParams): (centre: Vector3, size: Vector3) -> boolean
	return function(centre: Vector3, size: Vector3): boolean
		return #Workspace:GetPartBoundsInBox(CFrame.new(centre), size, op) == 0
	end
end

-- The hazard boxes (HazardPool, §4 Hazards), the drifts' boxes and the secret spots: read once the world
-- and the secret anchors are built (each list stays empty, and is read again, until then).
local flyCache: { hazards: { HazardLogic.Area }?, drifts: { CatchLogic.HazardBox }?, secrets: { Vector3 }? } = {}
local function hazardBoxes(): { HazardLogic.Area }
	local list = flyCache.hazards
	if list then
		return list
	end
	local out: { HazardLogic.Area } = {}
	for _, inst in CollectionService:GetTagged(HazardLogic.TAG) do
		if inst:IsA("BasePart") then
			table.insert(out, HazardLogic.areaOf(inst))
		end
	end
	if #out > 0 then
		flyCache.hazards = out
	end
	return out
end

local function driftBoxes(): { CatchLogic.HazardBox }
	local list = flyCache.drifts
	if list then
		return list
	end
	local out: { CatchLogic.HazardBox } = {}
	for _, d in runnerGround() do
		if d:IsA("Model") then
			local cf, size = d:GetBoundingBox()
			table.insert(out, { cframe = cf, size = size })
		end
	end
	if #out > 0 then
		flyCache.drifts = out
	end
	return out
end

local function secretSpots(): { Vector3 }
	local list = flyCache.secrets
	if list then
		return list
	end
	local out: { Vector3 } = {}
	local f = ServerStorage:FindFirstChild("SecretAnchors") -- Systems/Secrets.FOLDER (Secrets requires Catch)
	if f then
		for _, c in f:GetChildren() do
			local at = c:GetAttribute("At")
			if typeof(at) == "Vector3" then
				table.insert(out, at)
			end
		end
	end
	if #out > 0 then
		flyCache.secrets = out
	end
	return out
end

-- The decision budget: at most CatchLogic.FLY_PER_TICK flight decisions a server tick (the rest wait a tick).
local flightBudget = CatchLogic.newFlightBudget()

-- Engine tests: the live world's flight queries, and a fresh decision budget.
function Catch.flightWorld(world: CatchLogic.World, rp: RaycastParams?)
	local sight = rp or sightParams()
	world.ray = makeRay(sight)
	world.room = makeRoom(roomParams(sight))
	world.ground = groundAt
	world.floorSpan = floorSpan
	world.hazards = hazardBoxes()
	world.noLand = driftBoxes()
	world.secrets = secretSpots()
	if not world.decide then
		world.decide = function()
			return flightBudget.request(world)
		end
	end
end
function Catch.resetDecisions()
	flightBudget = CatchLogic.newFlightBudget()
end

local sheetsByZone: { [string]: { SlickLogic.Sheet } }? = nil
local function sheetsOf(biomeId: string): { SlickLogic.Sheet }
	local found = sheetsByZone
	if not found then
		found = {}
		for _, inst in CollectionService:GetTagged("IceField") do
			local field = IceSpawnLogic.fromAttributes(inst:GetAttributes())
			local area = inst.Parent
			local built = area and area:FindFirstChild(SlickLogic.FOLDER)
			if field and Biomes.byId[field.biome] and built and built:FindFirstChildWhichIsA("BasePart", true) then
				(found :: any)[field.biome] = SlickLogic.forZone(field)
			end
		end
		sheetsByZone = found
	end
	return (found :: { [string]: { SlickLogic.Sheet } })[biomeId] or {}
end

-- CatchLogic.World.slick for a zone, nil when it has no sheets.
function Catch.slickFor(biomeId: string): ((number, number) -> boolean)?
	local sheets = sheetsOf(biomeId)
	if #sheets == 0 then
		return nil
	end
	return function(x: number, z: number): boolean
		return SlickLogic.on(sheets, x, z)
	end
end

-- How a pet was caught (Field Notes, R28): its species, archetype, twist, the State it was in and
-- whether it stood on slick ice. Listeners run after a successful grant.
export type CaughtInfo = {
	species: string,
	archetype: string,
	twist: string?,
	state: string,
	onSlick: boolean,
	biome: string,
	at: Vector3, -- SEC-01: where the runner was caught (a dig secret's catch point)
	paid: boolean, -- SEC-01: a bound prize or a paid crack (counts for no secret, R15); rev 128: none is sold, always false
}
local caughtListeners: { (Player, CaughtInfo) -> () } = {}
-- SAFE-03 (Detection, `catch.reach`): `fn(owner, beyond, dt)` on every ring tick: `beyond` when the owner's
-- validated position (after Movement.check) is within the net radius of the runner (horizontal) with no
-- ground within CatchLogic.STAND + JUMP_REACH below it.
local reachListeners: { (Player, boolean, number) -> () } = {}
function Catch.onReach(fn: (Player, boolean, number) -> ())
	table.insert(reachListeners, fn)
end

function Catch.onCaught(fn: (Player, CaughtInfo) -> ())
	table.insert(caughtListeners, fn)
end

local function closeVisit(run: Run)
	if run.visitor then
		run.visitor.part:Destroy()
		run.visitor = nil
	end
end

local function finish(run: Run)
	closeVisit(run)
	if run.stun then
		Movement.clearStun(run.owner, "chase")
	end
	runs[run.owner] = nil
	run.part:Destroy()
end

local function grant(run: Run)
	local info: CaughtInfo = {
		species = run.prize.roll.sp,
		archetype = run.archetype,
		twist = run.twist,
		state = run.state,
		onSlick = run.r.onSlick,
		biome = run.biome,
		at = run.r.pos,
		paid = false, -- rev 128: no prize is bought or bound (Rewards.Prize has no `bound` / `paid`)
	}
	if info.onSlick then
		caughtOnSlick[run.prize] = true
	end
	local ok, reason, outcome = Rewards.grant(run.prize, os.clock() - run.started)
	finish(run)
	if not ok or not outcome then
		-- caught with a full collection (or a stale prize): the prize ends here, never pending (R20)
		Rewards.discard(run.prize, reason or "grant refused")
		Net.event("Notify"):FireClient(run.owner, "reject", { remote = "Catch", reason = reason or "default" })
		return
	end
	-- measured chase and in-range times (CAT-02 reads them from the log in playtests)
	print(
		string.format(
			"[catch] %s caught %s (%s%s, %s) in %.1f s, %.1f s in range",
			run.owner.Name,
			run.prize.roll.sp,
			run.archetype,
			if run.twist then "+" .. run.twist else "",
			run.state,
			os.clock() - run.started,
			run.inRangeFor
		)
	)
	local meet = run.meet
	if meet then
		-- EXP-01 S4: how the calm meeting went (Studio playtests)
		print(`[catch] EXP-01 meeting: {meet.startles} startles, {meet.blinks} blinks, {meet.hops} hops`)
	end
	for _, fn in caughtListeners do
		task.spawn(fn, run.owner, info)
	end
	-- the funnel's FirstPet / SecondPet are logged by the granted hook (Catch.start, rev 63)
	Net.event("BlockCracked")
		:FireClient(
			run.owner,
			run.prize.id,
			outcome.record,
			outcome.coins,
			outcome.isNew,
			Rewards.reveal(outcome, true)
		)
	-- the rare-find banner (Mythic+ or Spark S+) is sent by Systems/RareFind on every grant (JUI-01)
end

-- Where a pet that got away re-freezes (rev 27): on the walkable floor right under it (never a prop
-- top, a tree, a rock or another block: the old ray from 40 studs up landed on canopies and cliffs,
-- out of sight), moved aside onto free floor when a block or a prop stands there
-- (CatchLogic.refreezeSpot). Codex audit 2026-12-04 #3: a spot is free when the block's own volume
-- (its real size for the species and pet size, turned to face the owner as it will stand) meets
-- nothing players collide with but the floor, and at least one side face has a player's room on
-- walkable floor in front of it (a usable thaw face). No free spot: no block (the prize stays).
-- Studio QA 2026-12-05: the block's bottom REFREEZE_LIFT studs are left unchecked, so flat cover a
-- player walks over (curbs, patch edges, the Birch lake's ice and shore sheets, at most 0.66 above
-- the ground) is floor, not scenery; at 0.5 every spot on the lake failed, so a pet that got away on
-- it found no spot there.
local REFREEZE_CLEAR = Vector3.new(6.5, 3, 6.5) -- engine tests: the block when no size is given
local REFREEZE_LIFT = 0.7
local STAND_ROOM = Vector3.new(2, 4.5, 2) -- a player's room in front of a face
-- s between two searches: CatchLogic.REFREEZE_RETRY (a runner), CatchLogic.PARK_RETRY (a parked prize)

local function refreezeParams(): OverlapParams
	-- taken: anything players collide with, except the floor, characters and runners
	local exclude: { Instance } = { folder }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	for _, f in walkable().FilterDescendantsInstances do
		table.insert(exclude, f)
	end
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = exclude
	op.RespectCanCollide = true
	op.MaxParts = 1
	return op
end

-- The frame a block of `size` stands in on the floor point `pos` facing `toward`, when it fits there
-- with a usable thaw face; nil otherwise.
local function placeable(
	pos: Vector3,
	toward: Vector3,
	size: Vector3,
	op: OverlapParams,
	floor: CatchLogic.Floor
): CFrame?
	local cf = CatchLogic.refreezeFrame(pos, toward)
	local h = math.max(size.Y - REFREEZE_LIFT, 0.5)
	local body = cf * CFrame.new(0, REFREEZE_LIFT + h / 2, 0)
	if #Workspace:GetPartBoundsInBox(body, Vector3.new(size.X, h, size.Z), op) > 0 then
		return nil
	end
	for _, stand in CatchLogic.thawStands(cf, size) do
		local gy = floor(stand.X, stand.Z, pos.Y + CatchLogic.CLIMB + 1)
		if gy and math.abs(gy - pos.Y) <= CatchLogic.CLIMB then
			local centre = Vector3.new(stand.X, gy + REFREEZE_LIFT + STAND_ROOM.Y / 2, stand.Z)
			if #Workspace:GetPartBoundsInBox(CFrame.new(centre) * cf.Rotation, STAND_ROOM, op) == 0 then
				return cf
			end
		end
	end
	return nil
end

-- The floor a re-freeze stands on: the walkable ground (never a drift a runner walks over, spec rev
-- 86), or (none built at all, a bare place) the height it stood at.
local function refreezeFloor(at: Vector3): CatchLogic.Floor
	if #walkable().FilterDescendantsInstances > 0 then
		return groundAt
	end
	return function(_x: number, _z: number, _fromY: number): number?
		return at.Y
	end
end

-- Codex audit 2026-12-05 P2: a block stands on walkable ground (Ground/Path), never on a drift crest
-- or other decor: the walkable ground just under its base is the base's own height. `placeable` only
-- checks the box from REFREEZE_LIFT above the base, so a base on a drift passed it; this is checked
-- again as the block stands (the grown ice's recheck, a parked prize's spot). A bare place (no walkable
-- ground built) keeps the height it stood at, as refreezeFloor.
local BASE_TOLERANCE = 0.1
local function onGround(cf: CFrame): boolean
	if #walkable().FilterDescendantsInstances == 0 then
		return true
	end
	local p = cf.Position
	local gy = groundAt(p.X, p.Z, p.Y + 0.5)
	return gy ~= nil and math.abs(gy - p.Y) <= BASE_TOLERANCE
end

Catch.onGround = onGround -- engine tests

-- The re-freeze spot near `at` (then round each of `fallbacks`) for a block of `size` facing
-- `toward`, and the block's frame there; nil, nil when none is free.
local function refreezeSpot(at: Vector3, size: Vector3?, toward: Vector3?, fallbacks: { Vector3 }?): (Vector3?, CFrame?)
	local op = refreezeParams()
	local box = size or REFREEZE_CLEAR
	local face = toward or at
	local floor = refreezeFloor(at)
	local found: CFrame? = nil
	local spot = CatchLogic.refreezeSpot(at, floor, function(p: Vector3): boolean
		found = placeable(p, face, box, op, floor)
		return found ~= nil
	end, fallbacks)
	return spot, if spot then found else nil
end

Catch.refreezeSpot = refreezeSpot -- engine tests

-- QA catchNear (Studio gate 2026-12-05: its block, 8 studs ahead, went through the zone's East wall and
-- its runner could never be reached): the frame of a block of `size` near `at` (else round `around`,
-- where the player stands) facing `toward`, with the checks a re-frozen block gets (walkable zone
-- floor, clear of walls, props and blocks, a usable thaw face) and inside the zone's runner rectangle
-- (CatchLogic.bounds), so the runner it releases starts in the zone it cannot leave; nil when none fits.
function Catch.spotNear(biomeId: string, at: Vector3, size: Vector3, toward: Vector3, around: Vector3): CFrame?
	local zone = Biomes.get(biomeId)
	local centre, half = CatchLogic.bounds(zone.origin, zone.origin, zone.size)
	local op = refreezeParams()
	local floor = refreezeFloor(at)
	local found: CFrame? = nil
	CatchLogic.refreezeSpot(at, floor, function(p: Vector3): boolean
		local inside = math.abs(p.X - centre.X) <= half.X and math.abs(p.Z - centre.Z) <= half.Y
		found = if inside then placeable(p, toward, size, op, floor) else nil
		return found ~= nil
	end, { around })
	return found
end

-- Each zone's field (IceSpawnLogic: path, landmark, bands), from the world builder's IceField tags, keyed
-- by zone id; SCAR-05: the Heartwood's (tag HeartwoodLayout.FIELD_TAG) keyed by its part, with its keep-out
-- (the court and the roots), as Systems/Ice keys it.
local fieldsByZone: { [string]: IceSpawnLogic.Field }? = nil
local function fieldOf(key: string): IceSpawnLogic.Field?
	local found = fieldsByZone
	if not found then
		found = {}
		for _, inst in CollectionService:GetTagged("IceField") do
			local field = IceSpawnLogic.fromAttributes(inst:GetAttributes())
			if field then
				(found :: any)[field.biome] = field
			end
		end
		for _, inst in CollectionService:GetTagged(HeartwoodLayout.FIELD_TAG) do
			local field = IceSpawnLogic.fromAttributes(inst:GetAttributes())
			if field then
				field.keepOut = function(p: Vector3, radius: number): boolean
					return not HeartwoodLayout.fieldSpot(p, radius)
				end
				(found :: any)[HeartwoodLayout.PART] = field
			end
		end
		fieldsByZone = found
	end
	return (found :: { [string]: IceSpawnLogic.Field })[key]
end

-- Audit 2026-12-05 N1, the wide search: the places the zone's own blocks spawn on (IceSpawnLogic: its
-- class's depth band, clear of the path, the landmark, the entry and exit gates, the sightline, other
-- blocks and players), nearest to `near` first, each checked as any re-freeze spot (volume and a usable
-- thaw face). Only after CatchLogic.REFREEZE_WIDE_AFTER searches round the pet found nothing. Through
-- the module table so the engine test can stub it.
local ZONE_TRIES = 24
-- SCAR-05: `part` (ZoneLogic.partAt of the escape) searches that part's field instead (the Heartwood's).
function Catch.zoneSpot(
	biomeId: string,
	classId: string,
	size: Vector3,
	toward: Vector3,
	near: Vector3,
	part: string?
): CFrame?
	local field = fieldOf(part or biomeId) or fieldOf(biomeId)
	-- the re-freeze ground (Ground/Path), as round the pet (Codex audit 2026-12-05 P2: the runners' floor,
	-- floorProvider, also holds the drifts they step over, and a block stood on a drift's crest)
	local floor: CatchLogic.Floor? = if #walkable().FilterDescendantsInstances > 0 then groundAt else nil
	if not field or not floor then
		return nil
	end
	local others: { IceSpawnLogic.Other } = {}
	for _, b in Ice.all() do
		if b.biome == biomeId and b.part.Parent then
			table.insert(others, { pos = b.part.Position, gap = IceSpawnLogic.band(b.cls).gap })
		end
	end
	local players: { Vector3 } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(players, p.Character:GetPivot().Position)
		end
	end
	local radius = IceSpawnLogic.footprint(size)
	local rng = Random.new()
	local ranked: { Vector3 } = {}
	for _ = 1, ZONE_TRIES do
		local c = IceSpawnLogic.candidate(field, classId, rng)
		if IceSpawnLogic.reject(field, classId, c, radius, others, players) == nil then
			table.insert(ranked, c)
		end
	end
	local function d(p: Vector3): number
		return Vector3.new(p.X - near.X, 0, p.Z - near.Z).Magnitude
	end
	table.sort(ranked, function(a, b)
		return d(a) < d(b)
	end)
	local op = refreezeParams()
	for _, c in ranked do
		local y = floor(c.X, c.Z, c.Y + CatchLogic.CLIMB + 1)
		if y and math.abs(y - c.Y) <= CatchLogic.CLIMB then
			local cf = placeable(Vector3.new(c.X, y, c.Z), toward, size, op, floor)
			if cf then
				return cf
			end
		end
	end
	return nil
end

-- Where the block of a prize that got away near `at` stands: round `at`, its last supported spot and
-- the release spot; after REFREEZE_WIDE_AFTER failed searches also the zone's own block places. Both
-- searches go through the module table (engine tests stub them).
local function standFrame(
	prize: Rewards.Prize,
	biomeId: string,
	at: Vector3,
	fallbacks: { Vector3 },
	size: Vector3,
	toward: Vector3,
	fails: number
): CFrame?
	local _, cf = Catch.refreezeSpot(at, size, toward, fallbacks)
	if not cf and fails >= CatchLogic.REFREEZE_WIDE_AFTER then
		cf = Catch.zoneSpot(biomeId, Ice.refrozenClass(prize.roll.sp), size, toward, at, ZoneLogic.partAt(at))
	end
	return cf
end

-- Audit 2026-12-05 N1: a prize whose re-freeze found no spot REFREEZE_PARK_AFTER times waits off the
-- field: the chase ends (the owner may thaw another block at once) and its block stands as soon as a
-- search finds a spot; its owner leaving discards it as any prize. Never lost. Codex audit 2026-12-05
-- C7: at most CatchLogic.PARKED_BUDGET parked prizes search per tick, the longest-waiting first, each
-- PARK_RETRY s after its last search, doubling up to PARK_RETRY_MAX (CatchLogic.parkedDue, parkedNext).
type Parked = {
	owner: Player,
	prize: Rewards.Prize,
	biome: string,
	at: Vector3,
	fallbacks: { Vector3 },
	size: Vector3,
	why: string,
	retryAt: number,
	tries: number,
}
local parked: { Parked } = {}

-- The re-frozen block of `prize` at `cf`, with its countdown and the owner's marker; nil (the prize
-- discarded) when it could not be made.
local function standBlock(owner: Player, prize: Rewards.Prize, cf: CFrame, biomeId: string, why: string)
	Rewards.setState(prize, "refrozen")
	local ok, made = pcall(Ice.spawnRefrozen, owner, prize, cf, biomeId)
	local block = if ok then made else nil
	if not ok then
		warn(`[catch] re-freeze block failed: {made}`)
	end
	if not block then
		Rewards.discard(prize, if ok then "no room to refreeze" else "refreeze error")
	else
		local part = block.part
		-- the client's countdown runs on the server clock (os.time differs between machines); the
		-- block's own window (spec rev 139: it grows with the block's thaw time, Ice.spawnRefrozen)
		part:SetAttribute("ExpiresAt", Workspace:GetServerTimeNow() + (Ice.timeLeft(block) or CatchLogic.REFROZEN_HOLD))
		-- streaming (CAT-03-AC4): the block's area stays loaded for its owner while it lasts; the focus
		-- ends when the part goes (thawed or cracked after its linger, expired, the owner's blocks when
		-- they leave) or the owner leaves (Systems/Focus records it: the engine has no getter)
		Focus.add(owner, part)
		Analytics.custom(owner, "CatchRefrozen", nil, { why, prize.roll.rarity })
	end
	Net.event("Notify"):FireClient(
		owner,
		"catch",
		{ state = if block then "refrozen" else "lost", reason = why, blockId = block and block.id or nil }
	)
end

local function park(run: Run, why: string)
	finish(run)
	table.insert(parked, {
		owner = run.owner,
		prize = run.prize,
		biome = run.biome,
		at = run.r.supported,
		fallbacks = { run.r.pos, run.home },
		size = IceLogic.blockFor(run.biome, run.prize.roll),
		why = why,
		retryAt = os.clock() + CatchLogic.PARK_RETRY,
		tries = 0,
	})
	warn(`[catch] {run.prize.roll.sp}: no re-freeze spot after {run.fails} searches; the chase ends, the prize waits`)
end

-- Parked prizes (main loop, every tick, after the runners): at most PARKED_BUDGET due ones search once
-- more (audit C7), the longest-waiting first; a block stands where one is found.
local function tickParked()
	for i = #parked, 1, -1 do
		local p = parked[i]
		if p.owner.Parent ~= Players or p.prize.state ~= "running" then
			table.remove(parked, i) -- the owner left (Rewards discarded the prize) or it was settled
		end
	end
	local now = os.clock()
	local picked: { Parked } = {}
	for _, i in CatchLogic.parkedDue(parked :: any, now, CatchLogic.PARKED_BUDGET) do
		table.insert(picked, parked[i])
	end
	for _, p in picked do
		-- the next try is set first: a search that throws waits its turn like a miss, never every tick
		CatchLogic.parkedNext(p, now)
		local toward = p.owner.Character and p.owner.Character:GetPivot().Position or p.at
		local cf = standFrame(p.prize, p.biome, p.at, p.fallbacks, p.size, toward, math.huge)
		local i = table.find(parked, p)
		-- the base checked again as it stands (P2): never on a drift; else it waits for the next search
		if cf and i and onGround(cf) then
			table.remove(parked, i)
			standBlock(p.owner, p.prize, cf, p.biome, p.why)
		end
	end
end

-- QA and engine tests: the parked prizes of a player.
function Catch.parkedOf(player: Player): { Rewards.Prize }
	local out = {}
	for _, p in parked do
		if p.owner == player then
			table.insert(out, p.prize)
		end
	end
	return out
end

-- Codex audit 2026-12-05 C3: the one recovery for a failed re-freeze, the search when it got away and
-- the recheck when the ice has grown alike (CatchLogic.refreezeMissed): REFREEZE_PARK_AFTER misses park
-- the prize and end the chase; fewer, the pet runs on and searches again REFREEZE_RETRY s later.
local function missed(run: Run, why: string, what: string)
	if CatchLogic.refreezeMissed(run, os.clock()) then
		park(run, why)
	else
		warn(`[catch] {what}: {run.prize.roll.sp} near {run.r.pos} runs on ({run.fails} misses)`)
	end
end

-- Getting away (R19, rev 27): the pet stops, the ice grows round it for CatchLogic.FREEZE seconds
-- (clients draw it from the runner's State "freezing", FreezeCFrame and FreezeSize), then the
-- personal block stands exactly there and the owner gets a marker over it. False when no spot was
-- free (audit #3): the pet runs on with its prize and the search runs again REFREEZE_RETRY later;
-- after REFREEZE_PARK_AFTER failed searches, or rechecks (C3), the prize is parked and the chase ends
-- (audit 2026-12-05 N1).
local function refreeze(run: Run, why: string): boolean
	if run.freeze then
		return true
	end
	if os.clock() < run.retryAt then
		return false
	end
	local size = IceLogic.blockFor(run.biome, run.prize.roll)
	local toOwner = run.owner.Character and run.owner.Character:GetPivot().Position or run.home
	local cf = standFrame(run.prize, run.biome, run.r.pos, { run.r.supported, run.home }, size, toOwner, run.fails)
	if not cf then
		missed(run, why, "no free spot to re-freeze")
		return false
	end
	closeVisit(run)
	run.freeze = { at = os.clock() + CatchLogic.FREEZE, why = why, cframe = cf, size = size, toward = toOwner }
	run.part:SetAttribute("FreezeCFrame", cf * CFrame.new(0, size.Y / 2, 0))
	run.part:SetAttribute("FreezeSize", size)
	run.part:SetAttribute("InRange", false)
	run.part:SetAttribute("State", "freezing")
	return true
end

-- The grown ice's spot, checked again as the block stands (it was checked FREEZE s ago: a block may
-- have spawned there since), else a search round it; nil when neither is free. Through the module table
-- so the engine test can make the recheck miss (Codex audit 2026-12-05 C3).
function Catch.recheckSpot(freeze: Freeze, fallbacks: { Vector3 }): CFrame?
	local at = freeze.cframe.Position
	-- the base too (Codex audit 2026-12-05 P2): a spot on a drift is searched again round it
	if onGround(freeze.cframe) and placeable(at, freeze.toward, freeze.size, refreezeParams(), refreezeFloor(at)) then
		return freeze.cframe
	end
	local _, cf = refreezeSpot(at, freeze.size, freeze.toward, fallbacks)
	return if cf and onGround(cf) then cf else nil
end

local function frozen(run: Run)
	local freeze = run.freeze :: Freeze
	local cf = Catch.recheckSpot(freeze, { run.r.supported, run.home })
	if not cf then
		-- nowhere to stand it now: a failed search like any other (audit C3): back to the chase with its
		-- prize, or parked after REFREEZE_PARK_AFTER misses
		run.freeze = nil
		run.part:SetAttribute("State", run.state)
		missed(run, freeze.why, "the re-freeze spot was taken")
		return
	end
	finish(run)
	standBlock(run.owner, run.prize, cf, run.biome, freeze.why)
end

-- R19 rev 190. Hand off the one chase slot without waiting for another tick. The old
-- prize keeps its identity. Use its last safe ground during flight or a hidden trick.
-- If the field is full, the normal bounded retry queue holds it until space opens.
local function handoff(run: Run, toward: Vector3)
	local r = run.r
	local at = if CatchLogic.airborne(r) or r.vanished then r.supported else r.pos
	local size = IceLogic.blockFor(run.biome, run.prize.roll)
	local fallbacks = { r.supported, run.home }
	local cf = if run.freeze
		then Catch.recheckSpot(run.freeze, fallbacks)
		else standFrame(run.prize, run.biome, at, fallbacks, size, toward, run.fails)
	if not cf or not onGround(cf) then
		park(run, "next")
		return
	end
	finish(run)
	standBlock(run.owner, run.prize, cf, run.biome, "next")
end

-- Other players near a runner (it keeps away from them too).
local OTHERS_RANGE = 30
local function othersNear(run: Run, at: Vector3): { Vector3 }
	local out = {}
	for _, p in Players:GetPlayers() do
		if p ~= run.owner and p.Character then
			local root = p.Character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and (root.Position - at).Magnitude < OTHERS_RANGE then
				table.insert(out, root.Position)
			end
		end
	end
	return out
end

-- The drawn pose with its server clock stamp and blink count, in one attribute (SnapshotLogic.encode):
-- a client never pairs a stamp with another tick's pose (Codex audit 2026-12-04 #1), and a blink of
-- any length is a cut, never a glide (#11). Fresh stamps while it freezes: clients hold it.
local function publish(run: Run)
	run.part:SetAttribute(
		"Pose",
		SnapshotLogic.encode(Workspace:GetServerTimeNow(), run.drawn, run.r.heading, run.cuts)
	)
end

-- One server snapshot for steering, ring progress and the replicated disc. Bonuses and
-- LiveOps replace their modifier lists on change. Reuse the computed rates between changes.
-- Swapping a follower must never reset the earned progress or time spent out of range.
local function refreshRing(run: Run, profile: PlayerData.Profile)
	local perks = Perks.get(run.owner)
	if
		run.ringNet == profile.net
		and run.ringBoots == profile.boots
		and run.ringPets == perks.bonus
		and run.ringLive == perks.live
		and run.ringEffect == Effects.get()
	then
		return
	end
	local zone = Biomes.get(run.biome)
	local radius = Bonuses.netRadius(run.owner)
	if run.world.reach ~= radius then
		run.world.reach = radius
		run.part:SetAttribute("NetRadius", radius)
	end
	run.rate = CatchLogic.fillRate(
		run.prize.roll.rarity,
		run.archetype,
		zone.rules.gear,
		profile.boots,
		profile.net,
		zone.index,
		StatLogic.compute("ringRate", 1, perks :: any) * Effects.get().fill
	)
	run.drain = StatLogic.compute("ringDrain", CatchLogic.DRAIN, perks :: any) * Effects.get().drain
	run.ringEffect = Effects.get()
	run.grace = StatLogic.compute("ringGrace", CatchLogic.DRAIN_DELAY, perks :: any)
	run.ringNet, run.ringBoots = profile.net, profile.boots
	run.ringPets, run.ringLive = perks.bonus, perks.live
	if run.meet then
		-- EXP-01 S4: the Steady skill (the only "ringDrain" source) calms a meeting faster by its drain cut
		run.meet.steady = math.clamp(1 - StatLogic.compute("ringDrain", 1, perks :: any), 0, 1)
	end
end

-- The ring and the re-freeze clocks for one tick (the owner has a character and a loaded profile).
-- `clocks`: false while the pet stands in its breakout beat (rev 162b): the ring fills, no clock counts.
local function ringTick(
	run: Run,
	dt: number,
	rp: RaycastParams,
	ownerPos: Vector3,
	now: number,
	clocks: boolean,
	valid: boolean?,
	checkedAt: Vector3?
)
	local owner = run.owner
	local r = run.r
	if Movement.isStunned(owner) then
		run.part:SetAttribute("InRange", false)
		return
	end
	-- R21: a failed movement check skips the ring this tick; proximity is measured only from the
	-- position the check validated (rev 40, audit 1.2). Rev 41: a jump counts from the ground under
	-- the owner, and the look-back follows the owner's ping (what their screen shows).
	if valid == nil then
		valid, checkedAt = Movement.check(owner)
	end
	local radius = run.world.reach :: number
	local near = false
	local beyond = false
	if valid and checkedAt then
		local reach = CatchLogic.STAND + CatchLogic.JUMP_REACH
		local below = Workspace:Raycast(checkedAt, Vector3.new(0, -reach, 0), rp)
		local at = CatchLogic.standing(checkedAt, if below then below.Position.Y else nil)
		local rewind = CatchLogic.rewind(owner:GetNetworkPing())
		near = CatchLogic.nearOwner(r.pos, run.trail, now, at, radius, rewind)
		beyond = below == nil and Vector2.new(r.pos.X - checkedAt.X, r.pos.Z - checkedAt.Z).Magnitude <= radius
		if run.meet then
			-- EXP-01 S4: the meeting reads the owner only from this validated position (and its jump)
			local up = MeetLogic.airborne(checkedAt.Y, if below then below.Position.Y else nil)
			MeetLogic.sense(run.meet, checkedAt, r.pos, up, now)
		end
	elseif run.meet then
		MeetLogic.sense(run.meet, nil, r.pos, false, now)
	end
	for _, fn in reachListeners do
		task.spawn(fn, owner, beyond, dt)
	end
	-- A panel report prevents fill but cannot erase out-of-range drain or suspend the chase clocks.
	local humanoid = owner.Character and owner.Character:FindFirstChildOfClass("Humanoid")
	local alive = humanoid ~= nil and humanoid.Health > 0
	local ringNear = near and alive and not panelOpen[owner]
	local meet = run.meet
	-- EXP-01 S4: a meeting fills only while its owner is calm (MeetLogic.accepts) and never drains
	local filling = ringNear and (meet == nil or MeetLogic.accepts(meet))
	if ringNear then
		run.inRangeFor += dt
	end
	if valid and (ringNear or not near) then
		run.ring = if meet
			then MeetLogic.fill(run.ring, filling, dt, run.rate, r.vanished)
			else CatchLogic.stepRing(
				run.ring,
				ringNear,
				run.outFor,
				dt,
				run.rate,
				r.vanished,
				run.drain,
				run.grace
			)
	end
	local why = nil
	if clocks then
		local dist = Vector3.new(r.pos.X - ownerPos.X, 0, r.pos.Z - ownerPos.Z).Magnitude
		why = CatchLogic.refreezeStep(run :: any, valid == true, near, r.vanished, dist, dt, run.world.space)
		if meet then
			why = MeetLogic.refreezeWhy(why) -- no timeout: only the far safety
		end
	end
	run.part:SetAttribute("Ring", math.floor(run.ring * 100) / 100)
	run.part:SetAttribute("InRange", filling)

	if alive and run.ring >= 1 then
		grant(run)
		return
	end
	if why and not CatchLogic.airborne(r) then
		refreeze(run, why) -- (CAT-05: a flight in the air lands first; its clocks still ran)
	end
end

-- Rev 162b: a runner breaking out of its block stands where it stood (fresh stamps, so clients hold it),
-- glancing at its owner in the beat (drawn only); the ring waits for the beat, the re-freeze clocks for
-- the run (CatchLogic.breakout).
local function breakingOut(run: Run, phase: string, dt: number, rp: RaycastParams, ownerPos: Vector3, now: number)
	local r = run.r
	local heading = if phase == "beat" then CatchLogic.glance(r.heading, ownerPos - r.pos) else r.heading
	local drawn = r.pos + Vector3.new(0, CatchLogic.drawnHeight(run.archetype, r), 0)
	run.part.CFrame = CFrame.lookAt(drawn, drawn + heading)
	run.drawn = drawn
	run.part:SetAttribute("Pose", SnapshotLogic.encode(Workspace:GetServerTimeNow(), drawn, heading, run.cuts))
	CatchLogic.record(run.trail, now, r.pos)
	if phase ~= "beat" then
		return
	end
	local char = run.owner.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") or not PlayerData.get(run.owner) then
		return
	end
	ringTick(run, dt, rp, ownerPos, now, false)
end

local function stunTick(
	run: Run,
	s: StunState,
	now: number,
	rp: RaycastParams,
	profileBoots: number?,
	valid: boolean?,
	checked: Vector3?
): boolean
	local owner, r, w = run.owner, run.r, run.world
	local stunPaused = KillSwitch.isOn("stun")
	if stunPaused then
		table.clear(s.distances)
		table.clear(s.feet)
		s.lane = nil
		Movement.clearStun(owner, "chase")
		return false
	end
	if Movement.isStunned(owner) then
		return false
	end

	local char = owner.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if s.character ~= char then
		s.character = char
		s.lane = nil
		table.clear(s.distances)
		table.clear(s.feet)
	end
	if
		not root
		or not root:IsA("BasePart")
		or not hum
		or hum.Health <= 0
		or profileBoots == nil
		or panelOpen[owner]
		or owner:GetAttribute("Trading") == true
	then
		s.lane = nil
		table.clear(s.distances)
		table.clear(s.feet)
		return false
	end
	if
		not valid
		or not checked
		or (w.slick and w.slick(checked.X, checked.Z))
		or ZoneLogic.areaAt(checked) ~= run.biome
	then
		s.lane = nil
		table.clear(s.distances)
		table.clear(s.feet)
		return false
	end
	for _, box in hazardBoxes() do
		if CatchLogic.boxGap(box, checked) < StunLogic.HAZARD_KEEP then
			s.lane = nil
			return false
		end
	end
	local hip = if hum.RigType == Enum.HumanoidRigType.R6 then HazardLogic.R6_HIP else hum.HipHeight
	local feet = HazardLogic.feet(checked, root.Size.Y, hip)
	local distance = StunLogic.distance(r.pos, feet)
	CatchLogic.record(s.feet, now, feet)
	CatchLogic.record(s.distances, now, Vector3.new(distance, 0, 0))
	local lane = s.lane
	if lane then
		if r.age >= CatchLogic.TIRE_AFTER then
			s.lane = nil
			return false
		end
		if now < (immuneUntil[owner] or 0) then
			s.lane = nil
			return false
		end
		if now >= lane.strikeAt then
			s.lane = nil
			CatchLogic.stunRecovery(r, run.archetype, w, StunLogic.BURST_REST)
			if run.encounter then
				run.encounter.nextAt = math.max(run.encounter.nextAt, now + StunLogic.BURST_REST)
			end
			local target = CatchLogic.posAt(s.feet, lane.strikeAt) or feet
			if StunLogic.contains(lane, target) then
				local duration = StunLogic.duration(Biomes.get(run.biome).rules.gear, profileBoots)
				if Movement.stun(owner, duration, "chase") then
					s.hits += 1
					immuneUntil[owner] = now + duration + StunLogic.IMMUNITY
				end
			end
			return false
		end
		return now < lane.tellEnd
	end
	if
		s.tells >= StunLogic.TELLS_MAX
		or s.hits >= StunLogic.HITS_MAX
		or r.age >= CatchLogic.TIRE_AFTER
		or now < s.nextTell
		or now < (immuneUntil[owner] or 0)
		or r.act
		or r.trick > 0
	then
		return false
	end
	local firstSample = s.distances[1]
	local thenAt = now - StunLogic.APPROACH_TIME
	local prior = if firstSample and firstSample.t <= thenAt then CatchLogic.posAt(s.distances, thenAt) else nil
	local radius = w.reach :: number
	if not prior or not StunLogic.ready(r.pos, feet, prior.X, radius) then
		return false
	end
	local flat = Vector3.new(feet.X - r.pos.X, 0, feet.Z - r.pos.Z).Unit
	local length = radius + 4
	local hit = Workspace:Raycast(r.pos + Vector3.new(0, KNEE, 0), flat * length, rp)
	if hit then
		if hit.Distance < distance then
			return false
		end
		length = hit.Distance
	end
	local ping = owner:GetNetworkPing()
	s.lane = StunLogic.lane(r.pos, flat, length, now, CatchLogic.rewind(ping), ping)
	s.speed = r.speed * StunLogic.TELL_MULT
	s.tells += 1
	s.nextTell = now + StunLogic.INTERVAL / CatchLogic.trickRate(w)
	return true
end

local function tick(run: Run, dt: number, rp: RaycastParams)
	local owner = run.owner
	if owner.Parent ~= Players then
		finish(run)
		return
	end
	if run.freeze then
		-- standing still while the ice grows; no ring, no steering (fresh stamps: clients hold it)
		if os.clock() >= run.freeze.at then
			frozen(run)
		else
			publish(run)
		end
		return
	end
	local char = owner.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local profile = PlayerData.get(owner)
	-- the runner keeps moving while the owner respawns (it flees from where it last saw them);
	-- only the ring waits for a character and a loaded profile
	local ownerPos = if root and root:IsA("BasePart") then root.Position else run.world.owner
	local world = run.world
	world.owner = ownerPos
	world.ownerWalk = Movement.walkSpeed(owner) -- rev 167 (a Boots purchase or a perk mid-chase)
	if profile then
		refreshRing(run, profile)
	end
	local now = os.clock()
	local beatDt, movingDt = CatchLogic.breakoutTime(now - run.started, dt, run.cls)
	if movingDt <= 0 then
		breakingOut(run, if beatDt > 0 then "beat" else "break", beatDt, rp, ownerPos, now)
		return
	end
	local valid: boolean?, checkedAt: Vector3?
	if beatDt > 0 then
		local departed = now - movingDt
		CatchLogic.record(run.trail, departed, run.r.pos)
		if root and root:IsA("BasePart") and profile and not Movement.isStunned(owner) then
			valid, checkedAt = Movement.check(owner)
			ringTick(run, beatDt, rp, ownerPos, departed, false, valid, checkedAt)
			if runs[owner] ~= run then
				return
			end
		end
	end
	dt = movingDt
	world.others = othersNear(run, run.r.pos)
	world.probe = makeProbe(rp, KNEE)
	world.floor = floorProvider()
	if CatchLogic.TUNING[run.archetype].vaultEvery then
		world.hurdle = makeHurdle(rp)
	end
	if run.twist == "flight" then
		-- CAT-05: the `flight` kill switch (silent, fail-open): paused, no take-off starts and it runs as a
		-- plain Flyer; a flight in the air lands as planned (CatchLogic.steer)
		world.twist = if KillSwitch.isOn("flight") then nil else "flight"
		Catch.flightWorld(world, rp)
	end
	local stun = run.stun
	-- One R21 check per tick. Both effects refer to the same validated position and a failed
	-- check counts only once towards Movement's correction threshold.
	local encounter = run.encounter
	if
		valid == nil
		and (stun or encounter or run.crossing or run.visitor)
		and root
		and root:IsA("BasePart")
		and profile
		-- A knockdown pauses the ring, but a committed rush still travels past
		-- its victim and can hit other players before the end of its lane.
		and (run.visitor or (encounter and encounter.lane) or not Movement.isStunned(owner))
	then
		valid, checkedAt = Movement.check(owner)
	end
	local candidate = run.crossing
	local last, stamp = run.lastCheck, run.lastCheckTime
	if candidate and valid and checkedAt then
		run.lastCheck, run.lastCheckTime = checkedAt, now
	end
	if candidate and now >= (run.nextTry or 0) then
		if run.r.age > Crossing.DEADLINE or not profile or profile.stats.playSeconds >= Crossing.WINDOW then
			run.crossing = nil
		elseif valid and checkedAt and run.r.age >= 0.15 then
			run.nextTry = now + 0.4
			run.visitor = Encounters.visit(
				owner,
				checkedAt,
				if last
						and stamp
						and now - stamp > 0.04
						and now - stamp < 0.3
					then (checkedAt - last) / (now - stamp)
					else nil,
				run.biome,
				candidate,
				run.r.pos,
				world,
				now,
				immuneUntil,
				panelOpen,
				hazardBoxes(),
				folder
			)
			if run.visitor then
				seenRush[owner] = true
				run.crossing = nil
			end
		end
	end
	if
		run.visitor
		and not Encounters.pass(
			run.visitor,
			owner,
			if valid then checkedAt else nil,
			run.biome,
			world,
			dt,
			now,
			immuneUntil,
			panelOpen,
			hazardBoxes()
		)
	then
		closeVisit(run)
	end
	local telling = stun ~= nil
		and not (encounter and encounter.lane)
		and stunTick(run, stun, now, rp, if profile then profile.boots else nil, valid, checkedAt)
	local r = run.r
	local rush = if encounter and not (stun and stun.lane)
		then Encounters.step(
			encounter,
			owner,
			run.biome,
			if valid then checkedAt else nil,
			r,
			world,
			run.archetype,
			dt,
			now,
			immuneUntil,
			panelOpen,
			hazardBoxes(),
			run.part
		)
		else nil
	if rush and encounter and encounter.move.fall > 0 then
		seenRush[owner] = true
	end
	if rush and stun then
		-- A dodged charge is not evidence of the owner approaching for a stun.
		table.clear(stun.distances)
		table.clear(stun.feet)
	end
	local meet = run.meet
	if meet then
		-- EXP-01 S4: the calm meeting steps the pet (its owner read by the last ringTick); the pack and Steady help
		if profile then
			local followers = (profile :: any).followers
			meet.help = MeetLogic.help(if type(followers) == "table" then #followers else 0, meet.steady)
		end
		MeetLogic.step(meet, r, world, dt, run.rng)
	elseif not rush then
		if telling and stun and stun.lane then
			CatchLogic.stunTellStep(r, world, dt, stun.lane.direction, stun.speed)
		else
			if stun and stun.lane then
				r.cooldown = math.max(r.cooldown, dt + 0.1)
			end
			CatchLogic.steer(r, run.archetype, world, dt, run.rng)
		end
	end
	local drawn = r.pos + Vector3.new(0, CatchLogic.drawnHeight(run.archetype, r), 0)
	run.part.CFrame = CFrame.lookAt(drawn, drawn + r.heading)
	if r.blinked then
		run.cuts += 1
	end
	run.drawn = drawn
	publish(run)
	CatchLogic.record(run.trail, now, r.pos, r.blinked) -- a blink cuts the trail (rev 73)
	-- the trick the client draws (rev 73): sent when it changes, with its mark and timing
	local state, mark, top
	if meet then
		state, mark, top = MeetLogic.state(meet, r)
	else
		state, mark, top = CatchLogic.state(r)
	end
	-- Keep the marker until judgement, but slow the runner only during the server tell.
	local lane = if stun then stun.lane else nil
	if rush then
		state, mark, top = rush.phase, rush.from + rush.direction * rush.length, nil
	elseif lane then
		state, mark, top = "stunTell", lane.from + lane.direction * lane.length, nil
	end
	if state ~= run.state then
		run.state = state
		run.part:SetAttribute("TrickTo", mark)
		run.part:SetAttribute("TrickAt", Workspace:GetServerTimeNow() + (if lane then lane.drawAt - now else 0))
		run.part:SetAttribute(
			"TrickDur",
			if rush then EncounterLogic.TELL elseif lane then StunLogic.TELL elseif r.act then r.act.dur else nil
		)
		run.part:SetAttribute("TrickOrigin", if rush then rush.from elseif lane then lane.from else nil)
		run.part:SetAttribute("TrickTop", top) -- CAT-05: a flight's peak (world Y), from its tell on
		run.part:SetAttribute("State", state)
	end
	run.part:SetAttribute("OnSlick", r.onSlick)
	if not root or not root:IsA("BasePart") or not profile then
		return
	end
	ringTick(run, dt, rp, ownerPos, now, true, valid, checkedAt)
end

-- Release mode "catch": the runner starts at the block (prize.at), the prize stays pending. Rev 162b: it
-- breaks out first (State "breakout" for Config/Breakout's hold of the block's class, prize.cls).
local function release(prize: Rewards.Prize): (boolean, string?, Rewards.Outcome?)
	local owner = prize.owner
	local previous = runs[owner]
	if (previous and previous.prize == prize) or prize.state ~= "reserved" then
		return false, "stale", nil
	end
	local profile = PlayerData.get(owner)
	local sp = PetsConfig.byId[prize.roll.sp]
	local at, biomeId = prize.at, prize.biome
	if not profile or not sp or not at or not biomeId then
		return false, "stale", nil
	end
	local archetype = Archetypes.forSpecies(sp) or "runner"
	local speciesTwist = Archetypes.twistOf(sp.id)
	local twist = speciesTwist
	local zoneGear = Biomes.get(biomeId).rules.gear
	-- CAT-05 (rev 173): a flight species flies only in zones 3-8 and the Heartwood, from a block inside its
	-- zone, for an owner with FLY_CATCHES catches; anywhere else it is a plain Flyer
	if
		twist == "flight"
		and not CatchLogic.flightAllowed(
			Biomes.get(biomeId).index,
			ZoneLogic.areaAt(at) == biomeId,
			profile.stats.freed
		)
	then
		twist = nil
	end
	if
		twist == "stun"
		and not StunLogic.allowed(Biomes.get(biomeId).index, ZoneLogic.areaAt(at) == biomeId, profile.stats.freed)
	then
		twist = nil
	end
	-- EXP-01 S4: while Systems/ExpMeet holds the meeting, the pet meets its owner calmly (no flight, no stun)
	local meet: MeetLogic.Meet? = nil
	if meetHolds > 0 then
		-- its half length (its body is kept over its distances); a failed measure never costs the prize
		local ok, box = pcall(PetLogic.worldBox, sp.id, prize.roll.sz)
		meet = MeetLogic.new(archetype, if ok and box then math.max(box.X, box.Z) / 2 else 0)
		if twist == "flight" or twist == "stun" then
			twist = nil
		end
	end
	local part = Instance.new("Part")
	part.Name = "Runner_" .. prize.id
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(2, 2, 2)
	part.CFrame = CFrame.new(at)
	local ownerPos = owner.Character and owner.Character:GetPivot().Position or at
	local runner = CatchLogic.newRunner(at, at - ownerPos)
	part:SetAttribute("Pose", SnapshotLogic.encode(Workspace:GetServerTimeNow(), at, runner.heading, 0))
	part:SetAttribute("Owner", owner.UserId)
	part:SetAttribute("Ring", 0)
	part:SetAttribute("State", "breakout") -- rev 162b: it stands until the break has played (CatchLogic.breakout)
	part:SetAttribute("InRange", false)
	part:SetAttribute("Archetype", archetype)
	part:SetAttribute("Style", Archetypes.byId[archetype].style)
	part:SetAttribute("Twist", twist)
	part:SetAttribute("Species", sp.id)
	part:SetAttribute("Rarity", prize.roll.rarity)
	part:SetAttribute("Variant", prize.roll.va)
	part:SetAttribute("Size", prize.roll.sz)
	part:SetAttribute("PrizeId", prize.id)
	CollectionService:AddTag(part, "PetRunner")
	local zone = Biomes.get(biomeId)
	-- SCAR-05: a pet released in the Heartwood keeps to the Heartwood's floor, not the Scar's (its block's
	-- zone); ZoneLogic.partBounds (RADIANT-SCAR-147 §10)
	local zonePart = ZoneLogic.partAt(at)
	local partCentre, partSize = ZoneLogic.partBounds(zonePart or "")
	local boundsCentre, boundsHalf = CatchLogic.bounds(at, partCentre or zone.origin, partSize or zone.size)
	local trail: CatchLogic.Trail = {}
	CatchLogic.record(trail, os.clock(), at)
	-- the zone floor at the block (prize.at is the block's bottom): it never stands CLIMB above it
	local floorY = floorAt(at.X, at.Z, at.Y + 1) or at.Y
	local run: Run = {
		prize = prize,
		owner = owner,
		part = part,
		archetype = archetype,
		home = at,
		biome = biomeId,
		boundsCentre = boundsCentre,
		boundsHalf = boundsHalf,
		r = runner,
		world = {
			owner = ownerPos,
			others = {},
			home = at,
			boundsCentre = boundsCentre,
			boundsHalf = boundsHalf,
			speciesTwist = speciesTwist,
			speedMult = CatchLogic.zoneSpeed(zone.index, archetype, speciesTwist),
			maxSpeed = CatchLogic.speedCap(zoneGear), -- rev 40: never faster than the zone's walk; rev 167: dashes over it
			ownerWalk = Movement.walkSpeed(owner), -- rev 167: a dash runs over the owner's own walk (CatchLogic.walkOf)
			probe = nil,
			floor = nil,
			floorY = floorY,
			trickRate = zone.rules.trickRate, -- R27 (rev 73): later zones trick more often
			space = CatchLogic.chaseSpace(zone.index), -- rev 116: Polar and the Sanctuary chase in a bigger space
			twist = twist,
			slick = Catch.slickFor(biomeId), -- R32: Polar's sheets
			hurdle = nil,
		},
		trail = trail,
		ring = 0,
		outFor = 0,
		giveUpFor = 0,
		farFor = 0,
		-- Initialised before replication, then refreshed once per tick when inputs change.
		rate = 0,
		drain = CatchLogic.DRAIN,
		grace = CatchLogic.DRAIN_DELAY,
		rng = Random.new(),
		started = os.clock(),
		inRangeFor = 0,
		twist = twist,
		state = "breakout",
		cuts = 0,
		drawn = at,
		retryAt = 0,
		errors = 0,
		fails = 0,
		cls = prize.cls,
		encounter = if meet then nil else Encounters.new(sp.id, prize.roll.sz, archetype),
		stun = if twist == "stun"
			then { distances = {}, feet = {}, lane = nil, tells = 0, hits = 0, nextTell = 0, speed = 0 }
			else nil,
		meet = meet,
	}
	if not seenRush[owner] and not run.encounter and not run.stun and not run.meet then
		run.crossing = Crossing.species(biomeId, prize.src, profile.stats.freed, profile.stats.playSeconds)
	end
	refreshRing(run, profile)
	-- Only a validated new catch release replaces a chase. Merely aiming, helping,
	-- cancelling or collecting an instant prize must leave the old runner alone.
	if previous then
		handoff(previous, ownerPos)
	end
	runs[owner] = run
	part.Parent = folder
	RareFind.chase(prize, part) -- JUI-01: a Mythic+ runner gets the beacon and one announcement
	Rewards.setState(prize, "running")
	Net.event("Notify"):FireClient(owner, "catch", { state = "running", archetype = archetype })
	return true, nil, { granted = false }
end

-- A tick that threw (Codex audit 2026-12-04 P3: the pet used to vanish and the prize was dropped
-- silently). Logged; the runner goes back to the last spot it stood on walkable floor and re-freezes
-- as on an escape (the prize stays; no free spot: it runs on and the search runs again). After
-- RECOVER_TRIES failures, or when the run cannot be recovered, the chase ends and the owner is told.
local RECOVER_TRIES = 3
local function recover(run: Run, err: any)
	run.errors += 1
	warn(
		`[catch] tick failed ({run.errors}/{RECOVER_TRIES}) for {run.owner.Name}: {run.prize.roll.sp} {run.archetype} {run.state}: {err}`
	)
	if runs[run.owner] ~= run then
		return -- already ended (granted, re-frozen or the owner left): the prize was settled there
	end
	local recovered = false
	if run.errors <= RECOVER_TRIES and run.prize.state == "running" and run.part.Parent ~= nil then
		recovered = pcall(function()
			local r = run.r
			r.act = nil
			r.vanished = false
			r.hop = 0
			r.pos = r.supported
			run.drawn = r.supported
			run.freeze = nil
			run.retryAt = 0
			run.part:SetAttribute("State", run.state)
			refreeze(run, "error")
		end)
	end
	if not recovered then
		finish(run)
		if Rewards.discard(run.prize, "tick error") then
			Net.event("Notify"):FireClient(run.owner, "catch", { state = "lost", reason = "error" })
		end
	end
end

-- QA and tests: the live run of a player (read-only use).
function Catch.runFor(player: Player): any
	return runs[player]
end

-- QA and engine-test cleanup (QA fixes 2026-12-05: a test's forced escape left its chase running, and
-- it re-froze into a block and a replication focus after the test had cleaned up, breaking the next
-- run's CAT-03-AC4 count): ends the player's chase now, the runner goes and its prize is discarded with
-- `why`, and so are their parked prizes (tickParked drops a settled prize). Returns how many prizes ended.
function Catch.stop(player: Player, why: string): number
	local n = 0
	local run = runs[player]
	if run then
		finish(run)
		if Rewards.discard(run.prize, why) then
			n += 1
		end
	end
	for _, p in parked do
		if p.owner == player and p.prize.state == "running" and Rewards.discard(p.prize, why) then
			n += 1
		end
	end
	return n
end

-- QA: smoothed server cost of one steering tick for all runners (ms) and the runner count.
local cost = { ms = 0, runners = 0 }
function Catch.tickCost(): (number, number)
	return cost.ms, cost.runners
end

function Catch.start()
	folder = Instance.new("Folder")
	folder.Name = "Runners"
	folder.Parent = Workspace:WaitForChild("World")
	Rewards.registerMode("catch", release)
	Focus.start() -- a re-frozen block's focus ends when its owner leaves
	Guard.on("PanelState", function(player, open: boolean)
		panelOpen[player] = open
		return true
	end)
	-- ZON-08 (rev 111: the zone achievement polar.slick): "catch a pet on slick ice"
	table.insert(Achievements.catchFlags, function(prize: Rewards.Prize): { [string]: boolean }?
		return if caughtOnSlick[prize] then { slick = true } else nil
	end)
	-- §12 rev 63 (FTU-01): FirstPet at the first catch, SecondPet at the second, whatever the release
	-- mode (a chase here, an instant crack in Ice); each once per player, with its time from handoff.
	-- Deferred: an instant crack logs its TraceCompleted (with its timing) after the grant returns.
	Rewards.onGranted(function(prize: Rewards.Prize)
		local profile = PlayerData.get(prize.owner)
		local freed = if profile then profile.stats.freed else 0
		local step = if freed == 1 then "FirstPet" elseif freed >= 2 then "SecondPet" else nil
		if step then
			task.defer(Ice.ftue, prize.owner, step)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		seenRush[player] = nil
		panelOpen[player] = nil
		immuneUntil[player] = nil
		local run = runs[player]
		if run then
			finish(run) -- Rewards discards the prize (owner left)
		end
	end)
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(CatchLogic.TICK)
			local now = os.clock()
			local dt = math.min(now - last, 0.5)
			last = now
			flightBudget.beginTick()
			if next(runs) ~= nil then
				local rp = sightParams()
				local n = 0
				for _, run in runs do
					n += 1
					local ok, err = pcall(function()
						tick(run, dt, rp)
					end)
					if not ok then
						recover(run, err)
					end
				end
				-- steering cost per tick (all runners, raycasts included), smoothed (QA reads it)
				local ms = (os.clock() - now) * 1000
				cost.ms = cost.ms * 0.9 + ms * 0.1
				cost.runners = n
			end
			-- parked prizes after the live chases (audit C7: a retry burst never delays a runner's tick)
			if #parked > 0 then
				local ok, err = pcall(function()
					tickParked()
				end)
				if not ok then
					warn(`[catch] parked prizes: {err}`)
				end
			end
		end
	end)
end

return Catch
