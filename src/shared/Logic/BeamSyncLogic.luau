--!strict
-- Other players' beams (AUD-01; GAME_SPEC §4 Audio, §13 "beam replication 10 Hz unreliable", "<= 10
-- beams"). The server relay (Systems/BeamRelay) keeps each player's last accepted beam spot and sends
-- what changed at most HZ times a second over the unreliable remote BeamSync; every client
-- (Controllers/OtherBeamsController) draws the others' beams and lets the nearest MAX_AUDIBLE of them
-- sizzle at VOLUME of the bank volume, under the player's own beam loop. Pure: no Instances or
-- services (tests/BeamSync.spec.luau under Lune).
--
-- Payload of one BeamSync: a flat array of STRIDE values per beam, at most BATCH beams per event (an
-- unreliable event over 1000 bytes is dropped):
--   userId: number, blockId: string ("" = the beam is off), u: number, v: number, hot: number (1 melts)

local Trace = require(script.Parent.Parent.Config.Trace)

local BeamSyncLogic = {}

BeamSyncLogic.HZ = 10 -- relay sends per second (§13)
BeamSyncLogic.STALE = 0.4 -- server: a beam with no accepted report for this long is turned off
BeamSyncLogic.CLIENT_STALE = 0.6 -- client: a beam not refreshed for this long is hidden (a lost "off")
BeamSyncLogic.STRIDE = 5
BeamSyncLogic.BATCH = 4 -- beams per event: 4 x (id <= 48 bytes + 4 numbers) stays far below 1000 bytes
BeamSyncLogic.ID_MAX = 48 -- Systems/Ice MAX_BLOCK_ID
BeamSyncLogic.STEP = 0.01 -- face units the spot is rounded to (the face spans -2..2)
-- Client budgets: drawn beams (nearest first, within DRAW_RANGE studs of the camera) and sizzles
BeamSyncLogic.MAX_DRAWN = 9 -- 10 players: every other beam
BeamSyncLogic.DRAW_RANGE = 160 -- studs (the crack shards' range)
BeamSyncLogic.MAX_AUDIBLE = 3 -- AUD-01-AC2: at most 3 other beams audible
BeamSyncLogic.VOLUME = 0.25 -- AUD-01-AC2 / §4 Audio: other beams at 25 % (of the sizzle's bank volume)
BeamSyncLogic.HEAR_RANGE = 60 -- studs: a sizzle further away is not one of the audible three
BeamSyncLogic.EASE = 18 -- 1/s: the drawn spot follows the 10 Hz updates smoothly

local function finite(x: any): boolean
	return type(x) == "number" and x == x and math.abs(x) ~= math.huge
end

-- Rounds a face coordinate to STEP and clamps it to the face's sample range.
function BeamSyncLogic.quantize(x: number): number
	if not finite(x) then
		return 0
	end
	local c = math.clamp(x, -Trace.MAX_COORD, Trace.MAX_COORD)
	return math.floor(c / BeamSyncLogic.STEP + 0.5) * BeamSyncLogic.STEP
end

-- The beam's spot after a report whose samples the server accepted (flat u, v, dt triples): the last
-- sample's (u, v), or nil when the beam lifted there (Trace.LIFT) or there are no samples.
function BeamSyncLogic.lastPoint(flat: { number }): (number?, number?)
	local n = #flat
	if n < 3 or n % 3 ~= 0 then
		return nil, nil
	end
	if flat[n] == Trace.LIFT then
		return nil, nil
	end
	local u, v = flat[n - 2], flat[n - 1]
	if not finite(u) or not finite(v) then
		return nil, nil
	end
	return BeamSyncLogic.quantize(u), BeamSyncLogic.quantize(v)
end

-- Server state per player (by UserId): the beam now and what was last sent.
export type State = {
	id: string, -- "" while off
	u: number,
	v: number,
	hot: boolean,
	at: number, -- clock of the last accepted report
	sentId: string,
	sentU: number,
	sentV: number,
	sentHot: boolean,
}

function BeamSyncLogic.newState(): State
	return { id = "", u = 0, v = 0, hot = false, at = 0, sentId = "", sentU = 0, sentV = 0, sentHot = false }
end

-- An accepted report (Systems/Ice, through BeamRelay.publish): the beam is on block `id` at the
-- samples' last spot, or off when it lifted.
function BeamSyncLogic.report(s: State, id: string, flat: { number }, hot: boolean, now: number)
	local u, v = BeamSyncLogic.lastPoint(flat)
	s.at = now
	if u == nil or v == nil or #id == 0 or #id > BeamSyncLogic.ID_MAX then
		s.id, s.hot = "", false
		return
	end
	s.id, s.u, s.v, s.hot = id, u, v, hot
end

-- One relay tick: turns off beams with no report for STALE seconds, appends every beam that changed
-- since it was last sent to `out` (flat, STRIDE values each) and forgets players whose beam is off
-- and sent off. `states` is keyed by UserId. Returns `out`.
function BeamSyncLogic.collect(states: { [number]: State }, now: number, out: { any }): { any }
	for userId, s in states do
		if s.id ~= "" and now - s.at > BeamSyncLogic.STALE then
			s.id, s.hot = "", false
		end
		local changed = s.id ~= s.sentId or (s.id ~= "" and (s.u ~= s.sentU or s.v ~= s.sentV or s.hot ~= s.sentHot))
		if changed then
			table.insert(out, userId)
			table.insert(out, s.id)
			table.insert(out, if s.id == "" then 0 else s.u)
			table.insert(out, if s.id == "" then 0 else s.v)
			table.insert(out, if s.hot then 1 else 0)
			s.sentId, s.sentU, s.sentV, s.sentHot = s.id, s.u, s.v, s.hot
		end
		if s.id == "" and s.sentId == "" then
			states[userId] = nil
		end
	end
	return out
end

-- Splits a collected list into events of at most BATCH beams each.
function BeamSyncLogic.chunks(flat: { any }): { { any } }
	local out: { { any } } = {}
	local per = BeamSyncLogic.STRIDE * BeamSyncLogic.BATCH
	for i = 1, #flat, per do
		table.insert(out, table.move(flat, i, math.min(i + per - 1, #flat), 1, {}))
	end
	return out
end

-- Client: one beam read from a BeamSync payload.
export type Beam = { userId: number, id: string, u: number, v: number, hot: boolean }

-- Reads a BeamSync payload (untrusted shape: anything malformed is skipped, never an error). At most
-- BATCH beams are read.
function BeamSyncLogic.read(payload: any): { Beam }
	local out: { Beam } = {}
	if type(payload) ~= "table" then
		return out
	end
	local stride = BeamSyncLogic.STRIDE
	for i = 1, math.min(#payload, stride * BeamSyncLogic.BATCH), stride do
		local userId, id, u, v, hot = payload[i], payload[i + 1], payload[i + 2], payload[i + 3], payload[i + 4]
		if
			finite(userId)
			and userId > 0
			and userId == math.floor(userId)
			and type(id) == "string"
			and #id <= BeamSyncLogic.ID_MAX
			and finite(u)
			and finite(v)
		then
			table.insert(out, {
				userId = userId,
				id = id,
				u = math.clamp(u, -Trace.MAX_COORD, Trace.MAX_COORD),
				v = math.clamp(v, -Trace.MAX_COORD, Trace.MAX_COORD),
				hot = hot == 1,
			})
		end
	end
	return out
end

-- Client choice: of the other beams at distances `dists` (studs from the camera; nil = not drawable),
-- which are drawn (the nearest MAX_DRAWN within DRAW_RANGE) and which of those sizzle (the nearest
-- MAX_AUDIBLE of the hot ones within HEAR_RANGE). Returns two sets of the keys.
function BeamSyncLogic.pick<K>(dists: { [K]: number }, hot: { [K]: boolean }): ({ [K]: boolean }, { [K]: boolean })
	local list: { { k: K, d: number } } = {}
	for k, d in dists do
		if finite(d) and d <= BeamSyncLogic.DRAW_RANGE then
			table.insert(list, { k = k, d = d })
		end
	end
	table.sort(list, function(a, b)
		return a.d < b.d
	end)
	local drawn: { [K]: boolean } = {}
	local audible: { [K]: boolean } = {}
	local heard = 0
	for i, e in list do
		if i > BeamSyncLogic.MAX_DRAWN then
			break
		end
		drawn[e.k] = true
		if hot[e.k] and e.d <= BeamSyncLogic.HEAR_RANGE and heard < BeamSyncLogic.MAX_AUDIBLE then
			audible[e.k] = true
			heard += 1
		end
	end
	return drawn, audible
end

-- The share of the way the drawn spot moves toward the latest update in a frame of `dt` seconds.
function BeamSyncLogic.follow(dt: number): number
	if not finite(dt) or dt <= 0 then
		return 0
	end
	return 1 - math.exp(-BeamSyncLogic.EASE * dt)
end

return BeamSyncLogic
