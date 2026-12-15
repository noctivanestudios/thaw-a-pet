--!strict
-- Who hears of an event (GAME_SPEC §8, §11, spec rev 158; owner 2026-12-09: no info about events from zones
-- the player has not unlocked). Pure: no Instances, no services; tests/EventGate.spec checks it offline.
--
-- An event belongs to a place: a chain zone (its biome id), the hub (Core Ice: everyone), the Heartwood
-- (area `inner`: the Radiant Scar unlocked and the Heartwood open, R46), or nowhere (a server-wide state such
-- as the weather or a festival: everyone). `sees` answers for one view, a server profile or the client's
-- synced state (both carry `zones` and `areas`):
--
-- * Server first: every per-player send (Comets' WorldFx "comet", RareFind's "rareFind" / "rareChase", the
--   Great Ice view and its toast) goes only to the players `sees` lets in; nothing of it reaches the others
--   (no Workspace attribute, no broadcast). A zone unlocked mid-session counts from the next send (the Great
--   Ice view is re-sent within a second).
-- * Client only where the thing must replicate to everyone (the runners and ice blocks are world parts): the
--   rare-chase light column and the rare beacons are drawn only where `seesAt` says so.
--
-- `KINDS` is the inventory (the owner's list, kept with the code): every announcement kind, its place and
-- how it is kept from players who have not unlocked that place.

local HeartwoodLayout = require(script.Parent.Parent.HeartwoodLayout)
local Biomes = require(script.Parent.Parent.Config.Biomes)
local HeartwoodLogic = require(script.Parent.HeartwoodLogic)
local ZoneLogic = require(script.Parent.ZoneLogic)

local EventGate = {}

EventGate.HUB = "lobby" -- the hub's place id (CoreIceLogic.LOBBY): everyone sees it
EventGate.INNER = HeartwoodLayout.PART -- "inner": the Heartwood

export type Place = "zone" | "hub" | "inner" | "server"
export type Kind = { place: Place, how: string }

-- The inventory of event announcements (spec rev 158). `place`: where the event happens; `how`: how a player
-- without that place is kept from it.
EventGate.KINDS = {
	coreIce = { place = "hub", how = "everyone (the hub)" },
	coreWarmth = { place = "hub", how = "own boost chip (a Core Ice reward)" },
	greatIce = { place = "inner", how = "server: the view and the toast only to Heartwood-open players" },
	comet = { place = "zone", how = "server: fall, landing, claim and fade only to players with the zone" },
	rareFind = { place = "server", how = "everyone (owner 2026-12-09: the Mythic+ find banner stays server-wide)" },
	rareChase = { place = "zone", how = "server: the banner; client: the light column by the runner's place" },
	rareBeacon = { place = "zone", how = "client: drawn only in the player's own zone and place" },
	weather = { place = "server", how = "everyone (one weather for the whole server)" },
	aurora = { place = "server", how = "everyone (the Aurora Night weather)" },
	festival = { place = "server", how = "everyone (a server-wide purchase)" },
} :: { [string]: Kind }

-- Whether the view (`zones`, `areas`) may hear of an event at `zone` (a biome id, HUB, or nil: server-wide)
-- and `area` (INNER or nil). An unknown zone or area is refused (fail closed).
function EventGate.sees(view: any, zone: string?, area: string?): boolean
	if zone == nil and area == nil then
		return true
	end
	if area ~= nil then
		return area == EventGate.INNER
			and (zone == nil or zone == HeartwoodLogic.ZONE)
			and type(view) == "table"
			and HeartwoodLogic.reachable(view.zones, view.areas)
	end
	if zone == EventGate.HUB then
		return true
	end
	if type(zone) ~= "string" or Biomes.byId[zone] == nil or type(view) ~= "table" then
		return false
	end
	local zones = view.zones
	return type(zones) == "table" and zones[zone] == true
end

-- The place of a world position: (the zone's biome id, or HUB in the lobby, the borders and the gate
-- passages; and INNER in the Heartwood, else nil).
function EventGate.at(pos: Vector3): (string, string?)
	return ZoneLogic.areaAt(pos) or EventGate.HUB, ZoneLogic.partAt(pos)
end

-- Whether the view may see an event at the world position `pos` (EventGate.at).
function EventGate.seesAt(view: any, pos: Vector3): boolean
	local zone, area = EventGate.at(pos)
	return EventGate.sees(view, zone, area)
end

-- The players of `list` (each with its view: { player, view }) who may hear of an event at `zone` / `area`.
function EventGate.recipients<P>(list: { { player: P, view: any } }, zone: string?, area: string?): { P }
	local out: { P } = {}
	for _, entry in list do
		if EventGate.sees(entry.view, zone, area) then
			table.insert(out, entry.player)
		end
	end
	return out
end

return EventGate
