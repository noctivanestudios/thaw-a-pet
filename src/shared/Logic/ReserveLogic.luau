--!strict
-- Reservation of a shared ice block (GAME_SPEC R5, §4 Ice; ICE-06, spec rev 138). Pure: no services,
-- so the server (Systems/Ice), the client chip (Controllers/IceController) and the offline specs run
-- the same rules.
--
-- * Who may begin a block (`refusal`): a block another player holds refuses everyone else with
--   "reserved", unless they join as a co-thaw helper or a Core Ice tracer (R31, R12).
-- * Its clocks (`start`, `renew`, `progress`): the timeout runs from the last progress; while the holder
--   is in Thaw focus an idle report renews it, for at most HOLD_MAX seconds without progress (rev 24).
--   Any participant's melt is progress (a co-thaw helper's keeps the owner's reservation, R31).
-- * When it ends (`verdict`, checked by the server every second): the holder left the server, died,
--   respawned (a new character), is out of the block's zone (`away`), or TIMEOUT seconds passed without
--   progress or a report. A crack ends the block itself, not the reservation (the block goes).
-- * What the others see (`ring`): the chip's badge, the name ring, names the holder (and the helpers).
-- * Density (`freeFloor`): one reservation per player, so a zone always keeps slots - players shared
--   blocks nobody holds.

local IceSpawnLogic = require(script.Parent.IceSpawnLogic)

local ReserveLogic = {}

ReserveLogic.TIMEOUT = 8 -- s without progress or a focus report (R5; Systems/Ice RESERVE_TIMEOUT)
ReserveLogic.HOLD_MAX = 120 -- s an idle focus keeps it without progress (rev 24; Systems/Ice HOLD_MAX)
ReserveLogic.REASON = "reserved" -- the refusal (UiText.reason.reserved; the client shows the ring pulse)

-- The fields of a block the reservation reads and writes (Systems/Ice Block has them). `P` is the
-- holder's type: a Player on the server, a stand-in table in the offline specs.
export type Hold<P> = {
	reservedBy: P?,
	lastProgress: number, -- the timeout clock: progress, or an idle focus report within HOLD_MAX
	heatAt: number, -- the last progress (or when the reservation began)
	cracked: boolean,
}

-- What the server sees of the holder at a sweep (Systems/Ice); nil when it cannot tell (a test double).
export type Seen = {
	present: boolean, -- still on the server
	alive: boolean, -- a character with a root and Health above 0
	sameBody: boolean, -- the character that took the reservation (false after a respawn)
	away: boolean, -- out of the block's zone (ReserveLogic.away)
}

-- Why `who` may not begin `hold` now, or nil (they may take it, or hold it already). `helping`: they
-- join as a co-thaw helper or a Core Ice tracer, which the co-thaw rules decide instead.
function ReserveLogic.refusal<P>(hold: Hold<P>, who: P, helping: boolean?): string?
	if hold.cracked then
		return "stale"
	end
	if hold.reservedBy ~= nil and hold.reservedBy ~= who and not helping then
		return ReserveLogic.REASON
	end
	return nil
end

-- A new reservation's clocks (the holder is set by the caller with its attributes).
function ReserveLogic.start<P>(hold: Hold<P>, now: number)
	hold.lastProgress = now
	hold.heatAt = now
end

-- An accepted report from the holder in Thaw focus: it renews the timeout unless nothing melted for
-- `holdMax` seconds (so a block cannot be held forever by someone who never heats it).
function ReserveLogic.renew<P>(hold: Hold<P>, now: number, holdMax: number?)
	if now - hold.heatAt <= (holdMax or ReserveLogic.HOLD_MAX) then
		hold.lastProgress = now
	end
end

-- Melt on the block by any participant (the holder or a co-thaw helper): both clocks start again.
function ReserveLogic.progress<P>(hold: Hold<P>, now: number)
	hold.heatAt = now
	hold.lastProgress = now
end

-- Whether a holder at their spot is out of the block's zone: the block stands in a zone (`blockArea`),
-- the holder is in another zone or the lobby (`playerArea`, `inLobby`; a border passage is neither) and
-- beyond the keep reach (`inReach`: IceLogic.inReach started, with the server's slack), so a holder
-- tracing from a zone's edge is never away. Ice in no zone (a QA block at the base) is never left this way.
function ReserveLogic.away(blockArea: string?, playerArea: string?, inLobby: boolean, inReach: boolean): boolean
	if inReach or blockArea == nil then
		return false
	end
	return inLobby or (playerArea ~= nil and playerArea ~= blockArea)
end

-- Why a participant seen as `seen` is out of the block now, or nil while they are there: they left the
-- server, died, respawned (a new character) or are out of the block's zone, first reason first. The
-- holder's reservation (`verdict`) and a co-thaw helper's or Core Ice tracer's place on the block
-- (Systems/Ice sweep; review 2026-12-08, low 4) end for the same reasons.
function ReserveLogic.presence(seen: Seen): string?
	if not seen.present then
		return "left"
	elseif not seen.alive then
		return "died"
	elseif not seen.sameBody then
		return "respawned"
	elseif seen.away then
		return "zone"
	end
	return nil
end

-- Why the reservation on `hold` ends at `now`, or nil while it stands. `seen`: the holder as the server
-- sees them (nil: only the timeout applies). `timeout`: seconds without progress or a report (default
-- TIMEOUT). Reasons: "left", "died", "respawned", "zone", "idle".
function ReserveLogic.verdict<P>(hold: Hold<P>, now: number, seen: Seen?, timeout: number?): string?
	if hold.reservedBy == nil or hold.cracked then
		return nil
	end
	local gone = if seen then ReserveLogic.presence(seen) else nil
	if gone then
		return gone
	end
	if now - hold.lastProgress > (timeout or ReserveLogic.TIMEOUT) then
		return "idle"
	end
	return nil
end

export type RingInput = {
	cls: string, -- the class name shown ("Medium")
	holder: number, -- ReservedBy (UserId, 0: none)
	name: string, -- ReservedName (the holder's display name)
	me: number, -- the local player's UserId
	helpers: string, -- HelperNames ("Ann, Bo", "" for none)
}

-- The chip badge's text while the block is held or helped on (the name ring), or nil for the heat badge.
-- Everyone but the holder sees "<Class>: <Name> is thawing"; with co-thaw helpers or Core Ice tracers
-- everyone sees "<Class>: <Holder> + <helpers>" (a crowd: two names and a count). The holder's own chip
-- keeps the heat badge while nobody helps.
function ReserveLogic.ring(o: RingInput): string?
	local name = if o.name ~= "" then o.name else "Someone"
	if o.helpers ~= "" then
		local first = if o.holder ~= 0 then `{name} + ` else ""
		local names = string.split(o.helpers, ", ")
		local shown = if #names > 3 then `{names[1]}, {names[2]} +{#names - 2}` else o.helpers
		return `{o.cls}: {first}{shown}`
	end
	if o.holder ~= 0 and o.holder ~= o.me then
		return `{o.cls}: {name} is thawing`
	end
	return nil
end

-- The fewest shared blocks of a zone nobody holds with `players` in it: the zone keeps
-- IceSpawnLogic.slotsFor(players) slots and every player holds at most one reservation (a new begin
-- drops the old one). Cracked slots refill RESPAWN seconds later; Ice in a refill wait is not counted
-- here (tools/sim/crowd_sim.mjs measures the waits).
function ReserveLogic.freeFloor(players: number): number
	local n = if type(players) == "number" and players == players then math.max(0, math.floor(players)) else 0
	return math.max(0, IceSpawnLogic.slotsFor(n) - n)
end

return ReserveLogic
