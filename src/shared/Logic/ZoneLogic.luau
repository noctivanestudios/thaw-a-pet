--!strict
-- Pure zone rules (GAME_SPEC R13, §4 Zones, ZON-01): where a position is (zone, lobby, border), the
-- unlock check (chain order, extra conditions, price) through Logic/UnlockLogic, the ZoneAction
-- request check, the 1 Hz presence decision (stay, or go back to the last safe spot in an allowed
-- area: from a locked zone at once, from outside the walled world after OUTSIDE_GRACE, rev 141), a
-- zone's unlock card (state, price, shortfall) and the walking guides (route along the
-- gates, arrival). No Instances and no services: Systems/Zones, Systems/Movement, the client controllers and the tests call it.
-- Nothing here moves a character: the only server moves are the R13 return and the R21 return
-- (Systems/Movement.returnTo).
-- Spec rev 147 (R46, SCAR-04): the Heartwood is part `inner` of the zone `sanctum`: areaAt says
-- "sanctum" on its floor, partAt says "inner" there and in its gate passage, and `allowed` refuses both to
-- a profile whose Heartwood is not open (Logic/HeartwoodLogic), so the presence check (at once, reason
-- "part", no toast), the R21 movement check and every caller of `allowed` hold it like a locked zone.
-- Spec rev 150 (R13): every unlock also needs the zone's species gate (Logic/ZoneGateLogic: a count of the
-- previous zone's species found), checked after the chain order and before the price (reason "species").

local Shared = script.Parent.Parent
local Biomes = require(Shared.Config.Biomes)
local UiText = require(Shared.Config.UiText)
local HubLayout = require(Shared.HubLayout)
local Format = require(Shared.Format)
local UnlockLogic = require(script.Parent.UnlockLogic)
local WorldLimits = require(script.Parent.WorldLimits)
local HeartwoodLayout = require(Shared.HeartwoodLayout)
local HeartwoodLogic = require(script.Parent.HeartwoodLogic)
local ZoneGateLogic = require(script.Parent.ZoneGateLogic)

local ZoneLogic = {}

-- ZoneAction actions (rev 12: no travel; anything else is refused).
ZoneLogic.ACTIONS = { unlock = true } :: { [string]: boolean }
ZoneLogic.ID_MAX = 24
-- why an unlock condition fails, by condition kind (other kinds pass UnlockLogic's own text)
ZoneLogic.REASON = { zone = "order", coins = "not enough coins", species = "species" } :: { [string]: string }

-- Guide targets: where the trail ends and when the player has arrived.
ZoneLogic.ARRIVE_PEN = 10 -- studs from the pen's front (or anywhere inside the pen box)
ZoneLogic.ARRIVE_ZONE = 12 -- studs from a zone's arrival point (or anywhere inside the zone)
ZoneLogic.ARRIVE_BARRIER = 8 -- studs from the spot in front of a locked zone's barrier
ZoneLogic.BARRIER_FRONT = 10 -- that spot: this far from the barrier's middle, on the open side (with
-- ARRIVE_BARRIER, every arrival point is within reach of the unlock prompt)
ZoneLogic.GUIDE_Y = 3 -- waypoint height (HubLayout spawns and arrivals stand 3 studs up)
-- The unlock prompt on a locked barrier (client-side, ZonesController): this far from the barrier's
-- middle on the open side, this high above the gate floor, reachable from this many studs.
ZoneLogic.PROMPT_OUT = 3
ZoneLogic.PROMPT_HEIGHT = 5
ZoneLogic.PROMPT_DISTANCE = 16
-- The server accepts an unlock only from this close to that zone's prompt (rev 40, Codex audit
-- 1.4): the prompt's reach plus room for latency and the 0.5 s hold.
ZoneLogic.UNLOCK_REACH = ZoneLogic.PROMPT_DISTANCE + 8
-- R13 rev 141: seconds a character's root stays outside the walled world (Logic/WorldLimits) without a
-- break before the presence check returns it. No mechanic pushes a player through a wall (no knockback,
-- launches or ragdolls; walls and boundary walls collide), so the grace only absorbs a physics hiccup.
ZoneLogic.OUTSIDE_GRACE = 1.5

export type ProfileLike = UnlockLogic.ProfileLike
-- why the presence check sends a player back: a locked zone, outside the world (rev 141), or a part of a
-- zone that is not open for them (rev 147: the Heartwood)
export type ReturnReason = "zone" | "outside" | "part"
export type Target = {
	pos: Vector3, -- where the trail ends
	radius: number, -- arrived within this many studs (horizontal)
	zone: string?, -- or anywhere inside this zone
	box: { cf: CFrame, half: Vector3 }?, -- or inside this box (X and Z half sizes in its frame)
}
export type Card = {
	id: string,
	index: number,
	name: string,
	family: string,
	state: "open" | "next" | "far",
	price: number,
	line: string, -- "Unlocked" | "Unlock for 1,500 Coins" | "Unlock Amber Quarry first"
	affordable: boolean,
	reason: string?, -- why it cannot be unlocked now (a UiText.reason key)
	need: string?, -- "Need 300 more" when Coins are short
	gate: ZoneGateLogic.Progress?, -- rev 150: the species gate (nil: none)
	speciesLine: string?, -- rev 150: "Find 2 more Birch Backwater species" while the gate is short
	canGuide: boolean, -- a guide target exists: unlocked zones and the next locked one (its barrier)
}

-- Areas ---------------------------------------------------------------------------------------------

-- The zone a position is in (its walkable footprint), or nil (lobby, borders, outside the walls). Rev 147:
-- the Heartwood's footprint belongs to its zone (`sanctum`: its prices, zone rules and fields).
function ZoneLogic.areaAt(pos: Vector3): string?
	for _, b in Biomes.list do
		if math.abs(pos.X - b.origin.X) <= b.size.X / 2 and math.abs(pos.Z - b.origin.Z) <= b.size.Y / 2 then
			return b.id
		end
	end
	if HeartwoodLayout.inRect(HeartwoodLayout.RECT, pos.X, pos.Z) then
		return HeartwoodLayout.ZONE
	end
	return nil
end

-- Spec rev 147 (R46): the part of a zone a position is in: "inner" (the Heartwood) on its floor inside its
-- wall faces and in its gate passage, else nil. The same id as rev 148's species area condition.
function ZoneLogic.partAt(pos: Vector3): string?
	local x, z = pos.X, pos.Z
	if HeartwoodLayout.inRect(HeartwoodLayout.FACES, x, z) or HeartwoodLayout.inRect(HeartwoodLayout.PASSAGE, x, z) then
		return HeartwoodLayout.PART
	end
	return nil
end

-- The walkable footprint of a part as (centre, size), the shape CatchLogic.bounds takes for a zone (a
-- runner released in the Heartwood keeps to it; risk in docs/notes/RADIANT-SCAR-147.md §10), or nil.
function ZoneLogic.partBounds(part: string): (Vector3?, Vector2?)
	if part == HeartwoodLayout.PART then
		return HeartwoodLayout.CENTRE, HeartwoodLayout.SIZE
	end
	return nil, nil
end

function ZoneLogic.inLobby(pos: Vector3): boolean
	local o = Biomes.HUB_ORIGIN
	return math.abs(pos.X - o.X) <= HubLayout.LOBBY_HALF_X
		and pos.Z >= HubLayout.LOBBY_MIN_Z
		and pos.Z <= HubLayout.LOBBY_MAX_Z
end

-- R13/R21: a position is allowed unless it lies in a zone the player has not unlocked. (Whether it is
-- inside the walled world at all is ZoneLogic.inWorld; the presence check applies both.) Rev 147 (R46): in
-- the Heartwood or its gate passage only with the Scar unlocked and `areas.inner` stamped; without
-- `areas` (nil) it is refused there.
function ZoneLogic.allowed(pos: Vector3, zones: { [string]: boolean }, areas: { [string]: number }?): boolean
	if ZoneLogic.partAt(pos) ~= nil then
		return HeartwoodLogic.reachable(zones, areas)
	end
	local area = ZoneLogic.areaAt(pos)
	return area == nil or zones[area] == true
end

-- R13 rev 141: whether a character's root at `pos` is inside the walled world: the lobby, a zone or a
-- gate passage between them, between the ground and the boundary walls' top (Logic/WorldLimits).
function ZoneLogic.inWorld(pos: Vector3): boolean
	return WorldLimits.inWorld(pos)
end

-- A spot the server may send a player back to: the lobby or an unlocked zone, inside the world (never
-- a border passage or a point outside the walls, above them or under the ground). Rev 147: the Heartwood
-- only while it is open for them (never its gate passage).
function ZoneLogic.safe(pos: Vector3, zones: { [string]: boolean }, areas: { [string]: number }?): boolean
	if not WorldLimits.inWorld(pos) or not ZoneLogic.allowed(pos, zones, areas) then
		return false
	end
	if ZoneLogic.areaAt(pos) then
		return true -- allowed: that zone (and part) is open
	end
	return ZoneLogic.inLobby(pos)
end

-- R13 presence check, run every second. `last` is the player's last safe position, `home` the spot
-- used when there is none (their pen), `outside` how many seconds the player has been outside the
-- world without a break (the caller's clock; nil or 0 when inside or just seen outside), `areas` the
-- profile's opened parts (rev 147). Returns (where to send the player, or nil to leave them; the new
-- last safe position; why they go back):
--   * in a zone they have not unlocked: back at once ("zone");
--   * rev 147: in the Heartwood or its gate passage while it is not open for them: back at once ("part";
--     no legitimate play gets there, so no toast);
--   * outside the world (rev 141): back once `outside` reaches OUTSIDE_GRACE ("outside"), left alone
--     before that;
--   * anywhere else: stay, and a safe spot becomes the last safe position.
function ZoneLogic.presence(
	pos: Vector3,
	zones: { [string]: boolean },
	last: Vector3?,
	home: Vector3,
	outside: number?,
	areas: { [string]: number }?
): (Vector3?, Vector3?, ReturnReason?)
	local keep = if last and ZoneLogic.safe(last, zones, areas) then last else nil
	local reason: ReturnReason
	if not ZoneLogic.allowed(pos, zones, areas) then
		reason = if ZoneLogic.partAt(pos) ~= nil then "part" else "zone"
	elseif not WorldLimits.inWorld(pos) then
		local t = outside or 0
		if not (t >= ZoneLogic.OUTSIDE_GRACE) then
			return nil, keep, nil
		end
		reason = "outside"
	else
		return nil, if ZoneLogic.safe(pos, zones, areas) then pos else keep, nil
	end
	if keep then
		return keep, keep, reason
	end
	return home, nil, reason
end

-- Unlocking ----------------------------------------------------------------------------------------

-- Every condition for unlocking zone `b`, in check order: the previous zone of the chain, its species
-- gate (rev 150), the zone's extra conditions (Biomes `requires`), then its price.
function ZoneLogic.conditions(b: Biomes.Biome): { UnlockLogic.Condition }
	local out: { UnlockLogic.Condition } = {}
	local prev = Biomes.list[b.index - 1]
	if prev then
		table.insert(out, { kind = "zone", id = prev.id })
		local need = ZoneGateLogic.need(b.id)
		if need > 0 then
			table.insert(out, { kind = "species", zone = prev.id, count = need })
		end
	end
	local extra = b.requires
	if extra then
		for _, c in extra do
			table.insert(out, c)
		end
	end
	if b.unlock > 0 then
		table.insert(out, { kind = "coins", amount = b.unlock })
	end
	return out
end

-- What UnlockLogic reads for zone `b`: the profile's Coins, zones, heater and stats, and (rev 150) the
-- species found of the zone before it, counted from the profile's album (Logic/ZoneGateLogic).
local function unlockView(profile: ProfileLike, b: Biomes.Biome): ProfileLike
	local found: { [string]: number } = {}
	local src = ZoneGateLogic.source(b.id)
	if src then
		found[src] = ZoneGateLogic.found((profile :: any).album, src)
	end
	return {
		coins = profile.coins,
		zones = profile.zones,
		heater = profile.heater,
		stats = profile.stats,
		speciesFound = found,
	}
end

-- (ok, reason?, price?) for unlocking `zoneId`. Reasons: "args" (not a zone id string), "option"
-- (unknown zone), "stale" (already unlocked), "order" (previous zone locked), "species" (rev 150: too few of
-- the previous zone's species found), "not enough coins", or UnlockLogic's text for an extra condition.
-- `profile` may carry `album` (a server profile or the client's synced state): without one no species
-- counts.
function ZoneLogic.check(profile: ProfileLike, zoneId: any): (boolean, string?, number?)
	if type(zoneId) ~= "string" or #zoneId == 0 or #zoneId > ZoneLogic.ID_MAX then
		return false, "args"
	end
	local b = Biomes.byId[zoneId]
	if not b then
		return false, "option"
	end
	if profile.zones and profile.zones[zoneId] == true then
		return false, "stale"
	end
	local view = unlockView(profile, b)
	for _, cond in ZoneLogic.conditions(b) do
		local ok, why = UnlockLogic.check(cond, view)
		if not ok then
			return false, ZoneLogic.REASON[cond.kind] or why or "refused"
		end
	end
	return true, nil, b.unlock
end

-- The ZoneAction request (action, target, number of extra arguments): (ok, reason?, zoneId?,
-- price?). "travel" is refused with its own reason (rev 12: players walk).
function ZoneLogic.request(
	profile: ProfileLike,
	action: any,
	target: any,
	extra: number
): (boolean, string?, string?, number?)
	if extra > 0 then
		return false, "args"
	end
	if action == "travel" then
		return false, "no travel"
	end
	if type(action) ~= "string" then
		return false, "args"
	end
	if not ZoneLogic.ACTIONS[action] then
		return false, "option"
	end
	local ok, reason, price = ZoneLogic.check(profile, target)
	if not ok then
		return false, reason
	end
	return true, nil, target :: string, price
end

-- The unlock card for `zoneId`: its state, price and the shortfall the barrier prompt toasts when
-- Coins are short (the Zones screen that showed these cards was removed on 2026-12-04).
function ZoneLogic.card(profile: ProfileLike, zoneId: string): Card
	local T = UiText.zones
	local b = Biomes.get(zoneId)
	local zones = profile.zones or {}
	local prev = Biomes.list[b.index - 1]
	local card: Card = {
		id = b.id,
		index = b.index,
		name = b.name,
		family = b.family,
		state = "open",
		price = b.unlock,
		line = T.unlocked,
		affordable = false,
		reason = nil,
		need = nil,
		gate = ZoneGateLogic.progress(profile, b.id),
		speciesLine = nil,
		canGuide = true,
	}
	if zones[b.id] == true then
		return card
	end
	if prev and zones[prev.id] ~= true then
		card.state = "far"
		card.line = string.format(T.first, prev.name)
		card.reason = "order"
		card.canGuide = false
		return card
	end
	card.state = "next"
	card.line = string.format(T.price, Format.coins(b.unlock))
	local ok, reason = ZoneLogic.check(profile, b.id)
	card.affordable = ok
	card.reason = reason
	local have = profile.coins or 0
	if reason == "not enough coins" or (reason == "species" and not (have >= b.unlock)) then
		local short = if have == have then math.max(0, b.unlock - have) else b.unlock
		card.need = string.format(T.needMore, Format.coins(math.ceil(short)))
	end
	local gate = card.gate
	if gate and not gate.met then
		card.speciesLine = string.format(T.speciesShort, gate.need - gate.found, Biomes.get(gate.zone).name)
	end
	return card
end

-- Walking guides --------------------------------------------------------------------------------------

-- z of the middle of the border before zone `index` (index 1: the lobby gate to zone 1). Every
-- frost barrier stands on this line (world/Biome exit wall).
function ZoneLogic.gateZ(index: number): number
	return Biomes.entryZ(Biomes.list[index]) + Biomes.BORDER / 2
end

-- The centre of the gate before zone `index`, at guide height.
function ZoneLogic.gatePoint(index: number): Vector3
	local b = Biomes.list[index]
	return Vector3.new(b.origin.X, ZoneLogic.GUIDE_Y, ZoneLogic.gateZ(index))
end

-- Where the unlock prompt of the barrier before zone `index` stands (ZonesController puts it there).
function ZoneLogic.promptPoint(index: number): Vector3
	local b = Biomes.list[index]
	return Vector3.new(b.origin.X, ZoneLogic.PROMPT_HEIGHT, ZoneLogic.gateZ(index) + ZoneLogic.PROMPT_OUT)
end

-- The spot in front of the barrier before zone `index`, on the open side, at guide height.
function ZoneLogic.barrierFront(index: number): Vector3
	local b = Biomes.list[index]
	return Vector3.new(b.origin.X, ZoneLogic.GUIDE_Y, ZoneLogic.gateZ(index) + ZoneLogic.BARRIER_FRONT)
end

-- Whether a character at `pos` stands at the frost barrier of `zoneId`, where its unlock prompt
-- is (rev 40: zones unlock only there, rev 17; the server checks it before taking Coins).
function ZoneLogic.atBarrier(pos: Vector3, zoneId: string): boolean
	local b = Biomes.byId[zoneId]
	if not b then
		return false
	end
	return (pos - ZoneLogic.promptPoint(b.index)).Magnitude <= ZoneLogic.UNLOCK_REACH
end

-- 0 for the lobby side of the chain, i for zone i (split at the gate lines, so a border belongs to
-- the zone it leads into).
function ZoneLogic.chainIndex(pos: Vector3): number
	for i = #Biomes.list, 1, -1 do
		if pos.Z <= ZoneLogic.gateZ(i) then
			return i
		end
	end
	return 0
end

-- Waypoints from `from` to `to` along the walkable chain: every gate between them, then `to`.
function ZoneLogic.route(from: Vector3, to: Vector3): { Vector3 }
	local a, b = ZoneLogic.chainIndex(from), ZoneLogic.chainIndex(to)
	local out: { Vector3 } = {}
	if a < b then
		for k = a + 1, b do
			table.insert(out, ZoneLogic.gatePoint(k))
		end
	elseif a > b then
		for k = a, b + 1, -1 do
			table.insert(out, ZoneLogic.gatePoint(k))
		end
	end
	table.insert(out, to)
	return out
end

-- Home: the player's pen (its front, where they spawn); the lobby centre spawn without a pen.
function ZoneLogic.penTarget(baseIndex: any): Target
	if type(baseIndex) == "number" and baseIndex >= 1 and baseIndex <= HubLayout.BASE_COUNT then
		local L = HubLayout.base(math.floor(baseIndex))
		return {
			pos = L.spawn.Position,
			radius = ZoneLogic.ARRIVE_PEN,
			zone = nil,
			-- the pen (BASE_WIDTH along its X, BASE_DEPTH along its Z) plus a step in front of it
			box = {
				cf = L.cframe,
				half = Vector3.new(HubLayout.BASE_WIDTH / 2 + 2, 0, HubLayout.BASE_DEPTH / 2 + 2),
			},
		}
	end
	return { pos = HubLayout.CENTER_SPAWN.Position, radius = ZoneLogic.ARRIVE_PEN, zone = nil, box = nil }
end

-- A guide target for a zone: an unlocked zone's entry, or the spot in front of the barrier of the
-- next locked zone; nil for a zone further down the chain. No client button uses it since the
-- Zones screen's "Show the way" was removed (2026-12-04); the first-minute guide (FtueController)
-- leads into zone 1 with it while no block there has streamed in yet.
function ZoneLogic.zoneTarget(zoneId: string, zones: { [string]: boolean }): Target?
	local b = Biomes.byId[zoneId]
	if not b then
		return nil
	end
	if zones[b.id] == true then
		return { pos = HubLayout.zoneArrival(b.id).Position, radius = ZoneLogic.ARRIVE_ZONE, zone = b.id, box = nil }
	end
	local prev = Biomes.list[b.index - 1]
	if prev and zones[prev.id] ~= true then
		return nil
	end
	return { pos = ZoneLogic.barrierFront(b.index), radius = ZoneLogic.ARRIVE_BARRIER, zone = nil, box = nil }
end

-- Whether a player at `pos` has reached the guide's target (the trail is removed then).
function ZoneLogic.arrived(pos: Vector3, target: Target): boolean
	local d = Vector3.new(pos.X - target.pos.X, 0, pos.Z - target.pos.Z).Magnitude
	if d <= target.radius then
		return true
	end
	if target.zone and ZoneLogic.areaAt(pos) == target.zone then
		return true
	end
	local box = target.box
	if box then
		local l = box.cf:PointToObjectSpace(pos)
		if math.abs(l.X) <= box.half.X and math.abs(l.Z) <= box.half.Z then
			return true
		end
	end
	return false
end

return ZoneLogic
