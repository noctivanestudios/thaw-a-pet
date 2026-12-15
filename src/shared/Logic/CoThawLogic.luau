--!strict
-- Co-thaw and Core Ice shares (GAME_SPEC R31, R12, §4 Spark and zone mechanics; spec rev 93; ZON-07,
-- COR-01). Pure: no services, so the server (Systems/Ice) and the offline specs run the same code.
--
-- One block, several players, one melt. Each participant (the reserver and up to MAX_HELPERS co-thaw
-- helpers, or everyone tracing a Core Ice block) keeps its own TraceLogic state: its own beam point,
-- warm-up, seconds per spot (its own speed, R4) and contact, over the same lines. The share holds the
-- truth between them:
--   * a line belongs to the player who last advanced it until LOCK seconds pass without that player
--     advancing it; for everyone else it is `blocked` (TraceLogic: the beam is on none of it);
--   * spec rev 161b (F-g, two-client Studio batch 2026-12-09): everyone else is told. Every traceSync
--     carries the lines others hold now and for how long (`heldLines`); the client's prediction skips
--     them as the server does and draws them faint (`readHeld`, `heldAt`, TraceLogic.setHeld), so the
--     second tracer on a line sees at once that it is taken and moves to a free one. Before, only the
--     server knew: that tracer's own prediction kept melting the line, every re-sync pulled it back,
--     and in lockstep (same spot, same time) two players' beams gave one player's progress;
--   * after a player's report is replayed, the lines it advanced are copied into every other state
--     (a closed layer moves everyone on, `TraceLogic.settle`); rev 161b: only the lines it advanced (a
--     line marked changed only for its warm-up glow is never copied, so a copy that lags cannot pull
--     the others' melt back);
--   * the work each player did: the line length they melted and the lines they closed (the closer of a
--     line completed it). A helper with a full line earns the R31 reward; a Core Ice contributor has a
--     full line or CONTRIBUTE_SHARE of the total line length (R12).
--   * spec rev 147 (COR-02, R12 (b), (e)): the length each player melted on each layer (`layers`), so an
--     event block re-sets its strength at a burst to the players who melted on the layer that burst
--     (`meltersOn`), and the share contributor rule (`shareContributor`: a closed line or half a fair
--     share, Logic/EventIceLogic) that replaces CONTRIBUTE_SHARE for Core Ice. R31's `fullLine` stays.

local Biomes = require(script.Parent.Parent.Config.Biomes)
local Trace = require(script.Parent.Parent.Config.Trace)
local TraceLogic = require(script.Parent.TraceLogic)
local EventIceLogic = require(script.Parent.EventIceLogic)

local CoThawLogic = {}

CoThawLogic.MAX_HELPERS = 2 -- R31: a reserved co-thaw block takes at most this many helpers
CoThawLogic.LOCK = 2 -- seconds a line stays with the player who last advanced it
CoThawLogic.CONTRIBUTE_SHARE = 0.25 -- R12: a Core Ice contributor melted this share of all line length
-- R31: the block classes that take helpers (in a zone whose rules carry the "cothaw" mechanic)
CoThawLogic.CLASSES = { titan = true, core = true } :: { [string]: boolean }

-- Grotto glow (R31): blocks up to this rarity tier glow faint, rarer ones bright; with Low effects only
-- the bright ones glow, at most LOW_MAX of them (the nearest).
CoThawLogic.FAINT_MAX_TIER = 3 -- Rare
CoThawLogic.LOW_MAX = 12

local function hasMechanic(biomeId: string, name: string): boolean
	local b = Biomes.byId[biomeId]
	return b ~= nil and table.find(b.rules.mechanics, name) ~= nil
end

-- Whether a zone's Titan and Core blocks take helpers (R31: Grotto, Polar, the Sanctuary).
function CoThawLogic.zoneTakesHelpers(biomeId: string): boolean
	return hasMechanic(biomeId, "cothaw")
end

-- Whether a zone's blocks glow in their rarity colour (R31: Grotto).
function CoThawLogic.zoneGlows(biomeId: string): boolean
	return hasMechanic(biomeId, "glow")
end

-- Whether a block takes helpers (R31): a shared zone block (not personal: re-frozen and QA blocks
-- belong to one player, R5) of a helper class in a co-thaw zone.
function CoThawLogic.eligible(biomeId: string, classId: string, shared: boolean): boolean
	return shared and CoThawLogic.CLASSES[classId] == true and CoThawLogic.zoneTakesHelpers(biomeId)
end

export type JoinCheck = {
	eligible: boolean, -- the block takes helpers (`eligible`)
	helpersOn: boolean, -- its reserver's Settings -> Helpers on my blocks
	count: number, -- helpers it has now
	already: boolean, -- this player is one of them (a re-entry)
}

-- TraceBegin by a player who does not hold the block's reservation: nil when they may help, else the
-- refusal reason (`reserved` for a block that never takes helpers; `helpers` when its reserver turned
-- helpers off or MAX_HELPERS already help; §4 Spark and zone mechanics).
function CoThawLogic.joinRefusal(c: JoinCheck): string?
	if not c.eligible then
		return "reserved"
	end
	if c.already then
		return nil
	end
	if not c.helpersOn or c.count >= CoThawLogic.MAX_HELPERS then
		return "helpers"
	end
	return nil
end

export type Work = { length: number, lines: number }
type Lock = { by: any, at: number }

export type Share = {
	canon: TraceLogic.State, -- the state the share started from (a co-thaw reserver's, or the Core's own)
	states: { [any]: TraceLogic.State }, -- participant -> its state (the canon under its own key)
	keys: { [TraceLogic.Line]: number }, -- every registered state's lines -> line key
	sums: { [number]: number }, -- line key -> its melt, summed over the samples (the shared truth)
	closed: { [number]: boolean },
	locks: { [number]: Lock },
	work: { [any]: Work },
	total: number, -- every layer's line length (screen-consistent units)
	layers: { [number]: { [any]: number } }, -- rev 147: layer -> participant -> length melted on it
	-- rev 156 (Studio batch B1 F1): participant -> its reports that melted something (the QA log at a Core
	-- Ice reward shows how each share was earned)
	reports: { [any]: number },
}

local function key(layer: number, k: number): number
	return layer * 1000 + k
end

local function sumOf(l: TraceLogic.Line): number
	local sum = 0
	for _, m in l.melt do
		sum += math.min(m, 1)
	end
	return sum
end

local function register(share: Share, who: any, s: TraceLogic.State)
	share.states[who] = s
	for i, lines in s.layers do
		for k, l in lines do
			share.keys[l] = key(i, k)
		end
	end
end

-- A new share over `canon` (registered as `who`): every line's melt as it stands.
function CoThawLogic.newShare(canon: TraceLogic.State, who: any): Share
	local share: Share = {
		canon = canon,
		states = {},
		keys = {},
		sums = {},
		closed = {},
		locks = {},
		work = {},
		total = 0,
		layers = {},
		reports = {},
	}
	for i, lines in canon.layers do
		for k, l in lines do
			local kk = key(i, k)
			share.sums[kk] = sumOf(l)
			share.closed[kk] = l.open <= 0
			share.total += l.length
		end
	end
	register(share, who, canon)
	return share
end

-- Copies line l's melt into line o of another state (same line, same samples).
local function copyLine(l: TraceLogic.Line, o: TraceLogic.Line)
	local n = #l.melt
	if #o.melt ~= n then
		return
	end
	local open = 0
	for j = 1, n do
		local m = l.melt[j]
		o.melt[j] = m
		if m < Trace.CLOSED then
			open += 1
		end
	end
	o.open = open
end

-- Registers a participant's new state (the same lines as the canon) and gives it the shared melt.
function CoThawLogic.attach(share: Share, who: any, s: TraceLogic.State)
	for i, lines in share.canon.layers do
		local mine = s.layers[i]
		if mine then
			for k, l in lines do
				local o = mine[k]
				if o then
					copyLine(l, o)
				end
			end
		end
	end
	TraceLogic.settle(s)
	register(share, who, s)
end

-- A participant leaves (its cursor goes); what it did stays in `work`.
function CoThawLogic.detach(share: Share, who: any)
	local s = share.states[who]
	if not s or s == share.canon then
		return
	end
	share.states[who] = nil
	for _, lines in s.layers do
		for _, l in lines do
			share.keys[l] = nil
		end
	end
end

-- Before `who` replays a report on its state `s` at time `now`: the lines another player advanced in
-- the last LOCK seconds are blocked for it, and the state's change list starts empty.
function CoThawLogic.lock(share: Share, who: any, s: TraceLogic.State, now: number)
	table.clear(s.dirty)
	local blocked: { [TraceLogic.Line]: boolean }? = nil
	for i, lines in s.layers do
		for k, l in lines do
			local lk = share.locks[key(i, k)]
			if lk and lk.by ~= who and now - lk.at < CoThawLogic.LOCK then
				local set = blocked or {}
				blocked = set
				set[l] = true
			end
		end
	end
	s.blocked = blocked
end

-- Whether line k of layer i is held by someone other than `who` at `now`.
function CoThawLogic.heldByOther(share: Share, who: any, i: number, k: number, now: number): boolean
	local lk = share.locks[key(i, k)]
	return lk ~= nil and lk.by ~= who and now - lk.at < CoThawLogic.LOCK
end

-- Spec rev 161b (F-g): the lines of layer `layer` that someone other than `who` holds at `now`, for
-- `who`'s traceSync: a flat, dense list { k, seconds left, k, seconds left, ... } (a remote drops a
-- sparse table's entries), seconds rounded up to 0.01 and at most LOCK. Empty when nobody else holds one.
function CoThawLogic.heldLines(share: Share, who: any, layer: number, now: number): { number }
	local out: { number } = {}
	local lines = share.canon.layers[layer]
	if not lines then
		return out
	end
	for k = 1, #lines do
		local lk = share.locks[key(layer, k)]
		if lk and lk.by ~= who then
			local left = CoThawLogic.LOCK - (now - lk.at)
			if left > 0 then
				table.insert(out, k)
				table.insert(out, math.min(CoThawLogic.LOCK, math.ceil(left * 100 - 1e-9) / 100))
			end
		end
	end
	return out
end

-- Spec rev 161b, client: a traceSync's `held` list (`heldLines`) read at `now` (the client's clock) as
-- line -> the time its hold ends. Anything malformed is left out (a payload is data, not trusted code).
function CoThawLogic.readHeld(wire: any, now: number): { [number]: number }
	local out: { [number]: number } = {}
	if type(wire) ~= "table" then
		return out
	end
	for i = 1, math.min(#wire, 128) - 1, 2 do
		local k, left = wire[i], wire[i + 1]
		if
			type(k) == "number"
			and k == math.floor(k)
			and k >= 1
			and k <= 64
			and type(left) == "number"
			and left == left
			and left > 0
		then
			out[k] = now + math.min(left, CoThawLogic.LOCK)
		end
	end
	return out
end

-- Spec rev 161b, client: the lines still held at `now` (`readHeld`'s map), in line order.
function CoThawLogic.heldAt(untilAt: { [number]: number }, now: number): { number }
	local out: { number } = {}
	for k, t in untilAt do
		if t > now then
			table.insert(out, k)
		end
	end
	table.sort(out)
	return out
end

local function workOf(share: Share, who: any): Work
	local w = share.work[who]
	if not w then
		w = { length = 0, lines = 0 }
		share.work[who] = w
	end
	return w
end

-- After `who` replayed a report on `s` at `now`: the lines it advanced become its lines (lock), count
-- as its work (length melted; a line it closed counts as a full line) and are copied into every other
-- state, which then moves past closed layers. Returns the lines it closed with this report.
function CoThawLogic.spread(share: Share, who: any, s: TraceLogic.State, now: number): number
	s.blocked = nil
	local closedNow = 0
	local melted = false
	for l in s.dirty do
		local kk = share.keys[l]
		if kk == nil then
			continue
		end
		local sum = sumOf(l)
		local before = share.sums[kk] or 0
		local i, k = kk // 1000, kk % 1000
		-- rev 161b: a line marked changed without more melt (its warm-up glow, a dropped contact) is not
		-- this player's advance: nothing to count, lock or copy (a lagging copy would pull the others back)
		if sum <= before + 1e-12 then
			continue
		end
		local w = workOf(share, who)
		local gained = (sum - before) * l.h
		w.length += gained
		melted = true
		share.locks[kk] = { by = who, at = now }
		-- rev 147: who melted on which layer (an event block's strength at a burst)
		local onLayer = share.layers[i]
		if not onLayer then
			onLayer = {}
			share.layers[i] = onLayer
		end
		onLayer[who] = (onLayer[who] or 0) + gained
		share.sums[kk] = sum
		if l.open <= 0 and not share.closed[kk] then
			share.closed[kk] = true
			workOf(share, who).lines += 1
			closedNow += 1
		end
		for other, o in share.states do
			if other ~= who and o ~= s then
				local lines = o.layers[i]
				local ol = lines and lines[k]
				if ol then
					copyLine(l, ol)
				end
			end
		end
	end
	table.clear(s.dirty)
	if melted then
		share.reports[who] = (share.reports[who] or 0) + 1
	end
	for other, o in share.states do
		if other ~= who and o ~= s then
			TraceLogic.settle(o)
		end
	end
	return closedNow
end

-- What `who` did on the block (zeros when nothing).
function CoThawLogic.workOf(share: Share, who: any): Work
	local w = share.work[who]
	return if w then { length = w.length, lines = w.lines } else { length = 0, lines = 0 }
end

-- Rev 156: how many of `who`'s reports melted something on the block (0 when none).
function CoThawLogic.reportsOf(share: Share, who: any): number
	return share.reports[who] or 0
end

-- R31: a helper who completed at least one full line earns the helper reward.
function CoThawLogic.fullLine(share: Share, who: any): boolean
	local w = share.work[who]
	return w ~= nil and w.lines >= 1
end

-- R12 rev 93: a Core Ice contributor completed a full line or melted CONTRIBUTE_SHARE of the total
-- length. Rev 147 (COR-02): Systems/CoreIce uses `shareContributor` (16 players cannot all reach 25 %);
-- this rule stays for the COR-01 specs and the QA state's comparison.
function CoThawLogic.contributor(share: Share, who: any): boolean
	local w = share.work[who]
	if not w then
		return false
	end
	return w.lines >= 1 or w.length >= CoThawLogic.CONTRIBUTE_SHARE * share.total - 1e-9
end

-- Rev 147 (COR-02, R12 (e)): `who`'s share of the block, the line length it melted / the total (0..1).
function CoThawLogic.shareOf(share: Share, who: any): number
	local w = share.work[who]
	return if w then EventIceLogic.share(w.length, share.total) else 0
end

-- Rev 147 (COR-02, R12 (e); replaces CONTRIBUTE_SHARE for Core Ice): a contributor closed a line or
-- melted at least half a fair share, 1 / (2n) of the total line length, n the participants at the end.
function CoThawLogic.shareContributor(share: Share, who: any, n: number): boolean
	local w = share.work[who]
	if not w then
		return false
	end
	return EventIceLogic.contributor(w.lines, w.length, share.total, n)
end

-- Rev 147 (COR-02, R12 (b)): how many participants melted on layer `layer` (`keep(who)`: only those
-- it accepts, e.g. players still in the server).
function CoThawLogic.meltersOn(share: Share, layer: number, keep: ((any) -> boolean)?): number
	local n = 0
	local on: { [any]: number } = share.layers[layer] or {}
	for who, length in on do
		if length > 0 and (not keep or keep(who)) then
			n += 1
		end
	end
	return n
end

-- Count positive work by players still present. A disconnected player
-- leaves a work record behind. The event can end with nobody left.
function CoThawLogic.participants(share: Share, present: (any) -> boolean): number
	local count = 0
	for who, work in share.work do
		if work.length > 0 and present(who) then
			count += 1
		end
	end
	return count
end

-- Every participant who did any work (keys of `work`), for the reward pass.
function CoThawLogic.workers(share: Share): { any }
	local out = {}
	for who in share.work do
		table.insert(out, who)
	end
	return out
end

export type GlowItem = { dist: number, tier: number }

-- R31 Grotto glow: which blocks glow and how. `items` are the zone's blocks (camera distance and rarity
-- tier). Returns, per index, "faint" (up to FAINT_MAX_TIER) or "bright"; with `lowFx` only bright ones,
-- at most LOW_MAX, nearest first.
function CoThawLogic.glow(items: { GlowItem }, lowFx: boolean): { [number]: string }
	local out: { [number]: string } = {}
	if not lowFx then
		for i, it in items do
			out[i] = if it.tier <= CoThawLogic.FAINT_MAX_TIER then "faint" else "bright"
		end
		return out
	end
	local order: { number } = {}
	for i, it in items do
		if it.tier > CoThawLogic.FAINT_MAX_TIER then
			table.insert(order, i)
		end
	end
	table.sort(order, function(a: number, b: number): boolean
		return items[a].dist < items[b].dist
	end)
	for n = 1, math.min(#order, CoThawLogic.LOW_MAX) do
		out[order[n]] = "bright"
	end
	return out
end

return CoThawLogic
