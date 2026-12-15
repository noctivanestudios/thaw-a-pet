--!strict
-- Achievement rules (GAME_SPEC R28, R23, §4 Achievements, §5 `achievements`; spec rev 111; ACH-01,
-- ZON-03). Pure: rules over a profile and the server event that just happened, the done marks, the
-- rewards' profile part, the client's view, the version 3 -> 4 step and the load repair. Replaces
-- Logic/NoteLogic (removed with the Field Notes panel in ACH-02).
--
-- Profile (§5):
--   achievements = { done = { [id]: tier }, counts = { [id]: n }, steps = { [secretId]: n }, backfilled }
--   done: id -> the highest tier done (1..6; secrets 1), never lowered. Title tiers are not saved here:
--   a title tier is done exactly when the profile owns the title (R23).
--   counts: events counted so far by an open event tier that needs more than one (below its n).
--   steps: chain steps done of an unfound chain secret (SEC-01 writes them).
--
-- A row progresses only while it is open: its mechanic is live (Config/Achievements MECHANICS, title
-- tiers Titles.LIVE), a zone row's zone is unlocked (rev 43) and a tier is left. A tier is done exactly
-- at its rule: event tiers when their count reaches n (only through `collect` with a server event),
-- state tiers when their quantity reaches n (`due`); counter tiers cascade (one count past several
-- thresholds completes each of them, once). `collect` and `due` never mark: the caller marks and pays
-- each completion together (`markDone`, Systems/Achievements) and `unmark`s one whose grant failed.

local Achievements = require(script.Parent.Parent.Config.Achievements)
local Archetypes = require(script.Parent.Parent.Config.Archetypes)
local Biomes = require(script.Parent.Parent.Config.Biomes)
local Economy = require(script.Parent.Parent.Config.Economy)
local Pets = require(script.Parent.Parent.Config.Pets)
local Rarities = require(script.Parent.Parent.Config.Rarities)
local Style = require(script.Parent.Parent.Config.Style)
local Titles = require(script.Parent.Parent.Config.Titles)
local UiText = require(script.Parent.Parent.Config.UiText)
local AlbumLogic = require(script.Parent.AlbumLogic)
local DailyLogic = require(script.Parent.DailyLogic)
local SpeciesConditions = require(script.Parent.SpeciesConditions)
local StyleLogic = require(script.Parent.StyleLogic)
local TitleLogic = require(script.Parent.TitleLogic)
local Vouchers = require(script.Parent.Parent.Config.Vouchers)
local VoucherLogic = require(script.Parent.VoucherLogic)

type Achievement = Achievements.Achievement
type Rule = Achievements.Rule
type Reward = Achievements.Reward

local AchievementLogic = {}

-- What just happened on the server. `kind`: "catch" (a prize granted: Rewards), "evolve" (Pets),
-- "overdrive" (rev 106: a crack whose last layer burst in Overdrive; OVH-02 sends it), "ray" (a Sun Gate
-- ray lit; Systems/Seams).
export type Event = {
	kind: string,
	zone: string?, -- the block's zone (catch), or where it happened
	sp: string?, -- species id (catch)
	rarity: string?,
	cls: string?, -- the block class the prize came from
	grade: number?, -- Spark 1..9
	variant: string?,
	night: boolean?, -- the server's day cycle at the catch
	stars: number?, -- evolve: the result's stars
	-- flags the zone mechanics set on a catch (catch flag readers, Systems/Achievements.catchFlags)
	shell: boolean?,
	warm: boolean?,
	rite: boolean?,
	slick: boolean?,
	mode: string?, -- R43: the power mode at the crack ("low" | "normal" | "overdrive"; OVH-02)
	peak: number?, -- R42: the attempt's peak overheat, 0..1 of the meter (OVH-01)
}

export type Mechanics = { [string]: boolean }

-- One tier a call completes (not marked yet). `count`: the row's event count after the event.
export type Completion = { ach: Achievement, tier: number, count: number? }

-- A secret as the server's catalogue gives it (Server/Secrets/Catalogue; never replicated).
-- `reward` nil: an unbuilt secret whose reward was removed with its place (owner 2026-12-09)
export type SecretInfo = { id: string, name: string, reward: Reward?, steps: number?, built: boolean }

-- What the client may see of a reward.
export type RewardView = {
	kind: string, -- "coins" | "beam" | "decor" | "title" | "boost" (rev 151: no "ember")
	id: string?, -- look, item or title id
	name: string?, -- the look's, item's or title's name
	coins: number?,
	minutes: number?, -- boost
}

-- One row of the panel. A hidden row (a secret general row not done) carries nothing but `hidden`; a
-- locked row (a zone row whose `after` zone is still locked, rev 117) nothing but `locked`.
export type RowView = {
	id: string?,
	hidden: boolean?,
	locked: boolean?,
	tiers: number?, -- tiers in the row
	done: number?, -- tiers done
	pips: { boolean }?, -- per tier: done
	tier: number?, -- the next open tier (nil when every tier is done)
	have: number?, -- progress of the next open tier
	need: number?,
}

-- A zone's list. A locked zone carries only its row count ("??????" rows).
export type ZoneView = { zone: string, open: boolean, count: number, done: number?, rows: { RowView }? }

-- A secret tile: found ones carry their name and reward, the rest nothing.
export type SecretView = { found: boolean, name: string?, reward: RewardView? }

export type View = {
	zones: { ZoneView },
	general: { RowView },
	secrets: { SecretView }, -- empty while secrets are not live
}

-- An item of the done toast (Notify "achievement"): one tier or one found secret.
export type Item = {
	id: string?, -- nil for a secret (the client never learns secret ids)
	tier: number,
	scope: string,
	zone: string?,
	name: string,
	reward: RewardView,
}

local MAX_COUNT = 1e6

local function isCount(n: any): boolean
	return type(n) == "number" and n == n and n >= 1 and n <= MAX_COUNT and n == math.floor(n)
end

local function tierOfRarity(rarity: any): number
	local r = if type(rarity) == "string" then Rarities.byId[rarity] else nil
	return if r then r.tier else 0
end

-- Data access ----------------------------------------------------------------------------------------

-- The profile's achievements table (made when missing; pure callers and tests).
function AchievementLogic.data(profile: any): any
	if type(profile.achievements) ~= "table" then
		profile.achievements = { done = {}, counts = {}, steps = {} }
	end
	local a = profile.achievements
	for _, key in { "done", "counts", "steps" } do
		if type(a[key]) ~= "table" then
			a[key] = {}
		end
	end
	return a
end

local function savedTier(profile: any, id: string): number
	local a = if type(profile) == "table" then profile.achievements else nil
	local done = if type(a) == "table" then a.done else nil
	local v = if type(done) == "table" then done[id] else nil
	return if type(v) == "number" and v == v and v >= 1 then math.floor(v) else 0
end

-- Whether tier `t` of a row is done: a title tier when the title is owned, else the saved tier.
function AchievementLogic.tierDone(profile: any, ach: Achievement, t: number): boolean
	local tier = ach.tiers[t]
	if not tier then
		return false
	end
	if tier.rule.kind == "title" then
		return TitleLogic.owns(profile, tier.rule.value)
	end
	return savedTier(profile, ach.id) >= t
end

-- Tiers done of a row (title rows: titles owned, in any order).
function AchievementLogic.doneCount(profile: any, ach: Achievement): number
	local n = 0
	for t in ach.tiers do
		if AchievementLogic.tierDone(profile, ach, t) then
			n += 1
		end
	end
	return n
end

-- The first tier not done, or nil when the row is complete.
function AchievementLogic.nextTier(profile: any, ach: Achievement): number?
	for t in ach.tiers do
		if not AchievementLogic.tierDone(profile, ach, t) then
			return t
		end
	end
	return nil
end

-- A saved row (zone, non-title general, secret) done at least to tier 1.
function AchievementLogic.isDone(profile: any, id: string): boolean
	return savedTier(profile, id) >= 1
end

-- The threshold of a rule (foundSet: every listed species).
function AchievementLogic.need(rule: Rule): number
	if rule.kind == "foundSet" then
		return if rule.species then #rule.species else 1
	end
	return rule.n
end

-- Events counted so far for a row's open event tier (kept below its n).
function AchievementLogic.count(profile: any, ach: Achievement): number
	local t = AchievementLogic.nextTier(profile, ach)
	if t == nil then
		local last = ach.tiers[#ach.tiers]
		return AchievementLogic.need(last.rule)
	end
	local a = if type(profile) == "table" then profile.achievements else nil
	local counts = if type(a) == "table" then a.counts else nil
	local c = if type(counts) == "table" then counts[ach.id] else nil
	return if isCount(c) then math.min(c, ach.tiers[t].rule.n - 1) else 0
end

-- Liveness and openness ------------------------------------------------------------------------------

-- Whether a row's mechanic is built (title tiers: their title's system, Titles.LIVE).
function AchievementLogic.live(ach: Achievement, mechanics: Mechanics?): boolean
	local m = mechanics or Achievements.MECHANICS
	if ach.needs ~= nil and m[ach.needs] ~= true then
		return false
	end
	for _, tier in ach.tiers do
		if tier.rule.kind == "title" then
			local t = Titles.byId[tier.rule.value :: string]
			if not t or not Titles.isLive(t) then
				return false
			end
		end
	end
	return true
end

function AchievementLogic.zoneOpen(profile: any, zoneId: string?): boolean
	local zones = if type(profile) == "table" then profile.zones else nil
	return zoneId ~= nil and type(zones) == "table" and zones[zoneId] == true
end

-- Whether a zone row's `after` zone is unlocked (rev 117; rows without one: always).
function AchievementLogic.afterOpen(profile: any, ach: Achievement): boolean
	return ach.after == nil or AchievementLogic.zoneOpen(profile, ach.after)
end

-- Open for events and state checks: live, its zone (and its `after` zone, rev 117) unlocked (zone
-- rows), a non-title tier left.
function AchievementLogic.open(profile: any, ach: Achievement, mechanics: Mechanics?): boolean
	if not AchievementLogic.live(ach, mechanics) then
		return false
	end
	if ach.scope == "zone" and not AchievementLogic.zoneOpen(profile, ach.zone) then
		return false
	end
	if not AchievementLogic.afterOpen(profile, ach) then
		return false
	end
	local t = AchievementLogic.nextTier(profile, ach)
	return t ~= nil and ach.tiers[t].rule.kind ~= "title"
end

-- Events -----------------------------------------------------------------------------------------------

local function flagOf(e: Event, kind: string): boolean?
	if kind == "shell" then
		return e.shell == true
	elseif kind == "warm" then
		return e.warm == true
	elseif kind == "rite" then
		return e.rite == true
	elseif kind == "slick" then
		return e.slick == true
	end
	return nil
end

-- Whether one event advances a rule of a row in `zone` (its zone rule and its kind).
function AchievementLogic.matches(rule: Rule, e: Event, zone: string?): boolean
	if type(e) ~= "table" or type(e.kind) ~= "string" then
		return false
	end
	if rule.inZone and (zone == nil or e.zone ~= zone) then
		return false
	end
	local k = rule.kind
	if k == "overdrive" or k == "ray" then
		return e.kind == k
	elseif k == "evolve" then
		return e.kind == "evolve" and type(e.stars) == "number" and e.stars >= (rule.stars or 2)
	end
	if e.kind ~= "catch" then
		return false
	end
	if k == "catch" then
		return true
	elseif k == "thaw" then
		return type(e.cls) == "string" and rule.classes ~= nil and table.find(rule.classes, e.cls) ~= nil
	elseif k == "rarity" then
		return tierOfRarity(e.rarity) > 0 and tierOfRarity(e.rarity) >= tierOfRarity(rule.rarity)
	elseif k == "spark" then
		return type(e.grade) == "number" and e.grade >= (rule.grade or math.huge)
	elseif k == "variant" then
		return type(e.variant) == "string" and e.variant ~= "normal"
	elseif k == "night" then
		return e.night == true
	elseif k == "mode" then
		return type(e.mode) == "string" and e.mode == rule.value
	elseif k == "calm" then
		-- R42: zones 2-8 only (the meter starts at zone 2), the attempt's peak under half
		local b = if type(e.zone) == "string" then Biomes.byId[e.zone] else nil
		local peak = e.peak
		return b ~= nil
			and b.index >= 2
			and type(peak) == "number"
			and peak == peak
			and peak >= 0
			and peak < Achievements.CALM_BELOW
	end
	local flag = flagOf(e, k)
	if flag ~= nil then
		return flag
	end
	local sp = if type(e.sp) == "string" then Pets.byId[e.sp] else nil
	if not sp then
		return false
	end
	if k == "nightSpecies" then
		return SpeciesConditions.nightOnly(sp)
	elseif k == "twist" then
		return sp.twist ~= nil and sp.twist == rule.value
	elseif k == "archetype" then
		return Archetypes.forSpecies(sp) == rule.value
	elseif k == "condSpecies" then
		local c = sp.conditions
		if not c then
			return false
		end
		return c.time == rule.value or (c.weather ~= nil and table.find(c.weather, rule.value :: string) ~= nil)
	end
	return false
end

-- Counts one server event on every open row it advances. A tier this event completes is returned
-- (catalogue order, tiers in order) and left unmarked; the caller marks and pays each one. Also returns
-- whether anything counted. Rows whose next tier is not an event tier are not touched.
function AchievementLogic.collect(profile: any, event: Event, mechanics: Mechanics?): ({ Completion }, boolean)
	local completing: { Completion } = {}
	if type(profile) ~= "table" then
		return completing, false
	end
	local a = AchievementLogic.data(profile)
	local changed = false
	for _, ach in Achievements.list do
		if not AchievementLogic.open(profile, ach, mechanics) then
			continue
		end
		local t = AchievementLogic.nextTier(profile, ach) :: number
		local rule = ach.tiers[t].rule
		if not Achievements.EVENT_KINDS[rule.kind] or not AchievementLogic.matches(rule, event, ach.zone) then
			continue
		end
		local c = AchievementLogic.count(profile, ach) + 1
		changed = true
		local reached = false
		while t <= #ach.tiers do
			local r = ach.tiers[t].rule
			if r.kind ~= rule.kind or c < r.n then
				break
			end
			table.insert(completing, { ach = ach, tier = t, count = c })
			reached = true
			t += 1
		end
		if not reached then
			a.counts[ach.id] = c
		end
	end
	return completing, changed
end

-- State quantities ---------------------------------------------------------------------------------------

-- Pets on show now (exhibit entries that are owned pets).
function AchievementLogic.shownCount(profile: any): number
	local ex = if type(profile) == "table" then profile.exhibit else nil
	local pets = if type(profile) == "table" then profile.pets else nil
	if type(ex) ~= "table" or type(pets) ~= "table" then
		return 0
	end
	local n = 0
	for _, id in ex do
		if type(id) == "string" and type(pets[id]) == "table" then
			n += 1
		end
	end
	return n
end

local function huddlesComplete(profile: any): number
	local h = if type(profile) == "table" then profile.huddles else nil
	local n = 0
	if type(h) == "table" then
		for _, entry in h do
			if type(entry) == "table" and type(entry.f) == "number" then
				n += 1
			end
		end
	end
	return n
end

-- The quantity a state rule measures for a row in `zone` (nil for event and title kinds).
function AchievementLogic.quantity(profile: any, rule: Rule, zone: string?): number?
	local k = rule.kind
	if type(profile) ~= "table" then
		return 0
	end
	if k == "show" then
		return AchievementLogic.shownCount(profile)
	elseif k == "found" then
		local z = rule.zone or zone
		return if z then AlbumLogic.foundByBiome(profile.album)[z] or 0 else 0
	elseif k == "foundSet" then
		local n = 0
		local list: { string } = rule.species or {}
		for _, sp in list do
			if AlbumLogic.isDiscovered(profile.album, sp) then
				n += 1
			end
		end
		return n
	elseif k == "stat" then
		local v = rule.value
		local q: any = 0
		if v == "followSlots" then
			q = profile.followSlots
		elseif v == "research" then
			q = AlbumLogic.level(profile)
		elseif v == "huddles" then
			q = huddlesComplete(profile)
		end
		return if type(q) == "number" and q == q and q >= 0 then math.floor(q) else 0
	end
	return nil
end

-- State tiers the profile meets now and has not marked (catalogue order, tiers in order, cascading).
function AchievementLogic.due(profile: any, mechanics: Mechanics?): { Completion }
	local out: { Completion } = {}
	for _, ach in Achievements.list do
		if not AchievementLogic.open(profile, ach, mechanics) then
			continue
		end
		local t = AchievementLogic.nextTier(profile, ach) :: number
		while t <= #ach.tiers do
			local rule = ach.tiers[t].rule
			if not Achievements.STATE_KINDS[rule.kind] then
				break
			end
			local q = AchievementLogic.quantity(profile, rule, ach.zone) or 0
			if q < AchievementLogic.need(rule) then
				break
			end
			table.insert(out, { ach = ach, tier = t })
			t += 1
		end
	end
	return out
end

-- Marks and unmarks -------------------------------------------------------------------------------------

-- Marks tier `t` of a saved row done for good (never lowers a higher tier); its count goes, or stays
-- for a next event tier that needs more.
function AchievementLogic.markDone(profile: any, ach: Achievement, t: number, count: number?)
	local a = AchievementLogic.data(profile)
	if savedTier(profile, ach.id) < t then
		a.done[ach.id] = t
	end
	local nextTier = ach.tiers[t + 1]
	if
		nextTier
		and Achievements.EVENT_KINDS[nextTier.rule.kind]
		and count ~= nil
		and count < nextTier.rule.n
		and count > 0
	then
		a.counts[ach.id] = count
	else
		a.counts[ach.id] = nil
	end
end

-- Undoes markDone when the grant failed: open again at tier t, one event short (an event tier) so the
-- next event that counts completes and pays it; a state tier is checked again at the next event.
function AchievementLogic.unmark(profile: any, ach: Achievement, t: number)
	local a = AchievementLogic.data(profile)
	a.done[ach.id] = if t > 1 then t - 1 else nil
	local rule = ach.tiers[t].rule
	a.counts[ach.id] = if Achievements.EVENT_KINDS[rule.kind] and rule.n > 1 then rule.n - 1 else nil
end

-- Rewards ---------------------------------------------------------------------------------------------

-- Coins a carried Field Note pays (R28 rev 44): notes.share x the unlock price of the zone after the
-- row's zone (the last zone: its own price x notes.lastStep), 2 significant digits.
function AchievementLogic.coins(ach: Achievement): number
	local b = if ach.zone then Biomes.byId[ach.zone] else nil
	if not b then
		return 0
	end
	local nextZone = Biomes.nextOf(b)
	local base = if nextZone then nextZone.unlock else b.unlock * Economy.NOTE_LAST_STEP
	return DailyLogic.nice(Economy.NOTE_SHARE * base)
end

-- What the client may see of a tier's reward. `_profile`: unused since rev 151 (it bound the
-- newest-zone Ember); kept so the callers stay as they are.
function AchievementLogic.rewardView(ach: Achievement?, reward: Reward, _profile: any?): RewardView
	local k = reward.kind
	if k == "coins" then
		return { kind = k, coins = if ach then AchievementLogic.coins(ach) else 0 }
	elseif k == "beam" then
		local l = Style.lookById[reward.id :: string]
		return { kind = k, id = reward.id, name = if l then l.name else nil }
	elseif k == "decor" then
		local item = Style.itemById[reward.id :: string]
		return { kind = k, id = reward.id, name = if item then item.name else nil }
	elseif k == "title" then
		local t = Titles.byId[reward.id :: string]
		return { kind = k, id = reward.id, name = if t then t.name else nil }
	end
	return { kind = k, minutes = reward.minutes }
end

-- Writes a non-Coins reward into the profile (one change with the done mark; Coins go through Wallet in
-- the server and titles through Titles). Returns what was granted.
function AchievementLogic.applyReward(profile: any, ach: Achievement?, reward: Reward, _now: number): RewardView
	local k = reward.kind
	local view = AchievementLogic.rewardView(ach, reward, profile)
	if k == "beam" or k == "decor" then
		StyleLogic.grant(profile, k, reward.id :: string)
	elseif k == "boost" then
		local key = Vouchers.rushByMinutes[reward.minutes or 0]
		-- Systems/Achievements.complete rolls back the mark on a refused grant.
		assert(key and VoucherLogic.add(profile, key, "earned", 1), "invalid earned rush grant")
		view.id = key
	end
	return view
end

-- Text and views ------------------------------------------------------------------------------------

-- A row's name and a tier's how-to line (a title tier: its title's how-to).
function AchievementLogic.name(ach: Achievement): string
	return UiText.achievements.names[ach.id] or ach.id
end

function AchievementLogic.how(ach: Achievement, t: number): string
	local tier = ach.tiers[t]
	if tier and tier.rule.kind == "title" then
		return UiText.titleHow[tier.rule.value :: string] or ""
	end
	return UiText.achievements.how[ach.id] or ""
end

-- Name, how-to and reward of tier `t` of a catalogue row (the client draws rows from the view's ids).
function AchievementLogic.describe(id: string, t: number?): { name: string, how: string, reward: RewardView }?
	local ach = Achievements.byId[id]
	if not ach then
		return nil
	end
	local i = math.clamp(t or 1, 1, #ach.tiers)
	return {
		name = AchievementLogic.name(ach),
		how = AchievementLogic.how(ach, i),
		reward = AchievementLogic.rewardView(ach, ach.tiers[i].reward),
	}
end

-- The progress of tier `t` of a row (have, need).
function AchievementLogic.progress(profile: any, ach: Achievement, t: number): (number, number)
	local tier = ach.tiers[t]
	local rule = tier.rule
	if rule.kind == "title" then
		local title = Titles.byId[rule.value :: string]
		if not title then
			return 0, 1
		end
		local have, need = TitleLogic.progress(profile, title)
		return math.min(have, need), need
	end
	local need = AchievementLogic.need(rule)
	if AchievementLogic.tierDone(profile, ach, t) then
		return need, need
	end
	if Achievements.STATE_KINDS[rule.kind] then
		return math.min(AchievementLogic.quantity(profile, rule, ach.zone) or 0, need), need
	end
	return AchievementLogic.count(profile, ach), need
end

local function rowView(profile: any, ach: Achievement): RowView
	local pips: { boolean } = {}
	local done = 0
	for t in ach.tiers do
		local d = AchievementLogic.tierDone(profile, ach, t)
		pips[t] = d
		done += if d then 1 else 0
	end
	local nextT = AchievementLogic.nextTier(profile, ach)
	local row: RowView = { id = ach.id, tiers = #ach.tiers, done = done, pips = pips, tier = nextT }
	if nextT then
		local have, need = AchievementLogic.progress(profile, ach, nextT)
		row.have = have
		row.need = need
	end
	return row
end

-- Everything the client may see (§4): unlocked zones' and general rows with progress; a locked zone's
-- row count only; a secret general row not done, a zone row whose `after` zone is locked (rev 117) and
-- an unfound secret carry nothing but their place; rows of an unbuilt mechanic are absent. `secrets`:
-- the server's catalogue (nil on the client).
function AchievementLogic.view(profile: any, mechanics: Mechanics?, secrets: { SecretInfo }?): View
	local m = mechanics or Achievements.MECHANICS
	local zones: { ZoneView } = {}
	for _, b in Biomes.list do
		local listed: { Achievement } = {}
		local zoneRows: { Achievement } = Achievements.byZone[b.id] or {}
		for _, ach in zoneRows do
			if AchievementLogic.live(ach, m) then
				table.insert(listed, ach)
			end
		end
		if not AchievementLogic.zoneOpen(profile, b.id) then
			table.insert(zones, { zone = b.id, open = false, count = #listed })
			continue
		end
		local rows: { RowView } = {}
		local done = 0
		for _, ach in listed do
			if not AchievementLogic.afterOpen(profile, ach) then
				table.insert(rows, { locked = true })
				continue
			end
			local row = rowView(profile, ach)
			done += if row.tier == nil then 1 else 0
			table.insert(rows, row)
		end
		table.insert(zones, { zone = b.id, open = true, count = #listed, done = done, rows = rows })
	end
	local general: { RowView } = {}
	for _, ach in Achievements.general do
		if not AchievementLogic.live(ach, m) then
			continue
		end
		if ach.secret and AchievementLogic.nextTier(profile, ach) ~= nil then
			table.insert(general, { hidden = true })
		else
			table.insert(general, rowView(profile, ach))
		end
	end
	local secretViews: { SecretView } = {}
	if m.secrets == true and secrets then
		for _, s in secrets do
			if s.built then
				if AchievementLogic.isDone(profile, s.id) then
					local r = s.reward
					table.insert(secretViews, {
						found = true,
						name = s.name,
						reward = if r then AchievementLogic.rewardView(nil, r, profile) else nil,
					})
				else
					table.insert(secretViews, { found = false })
				end
			end
		end
	end
	return { zones = zones, general = general, secrets = secretViews }
end

-- The toast item of a completed tier.
function AchievementLogic.item(ach: Achievement, t: number, granted: RewardView): Item
	return {
		id = ach.id,
		tier = t,
		scope = ach.scope,
		zone = ach.zone,
		name = AchievementLogic.name(ach),
		reward = granted,
	}
end

-- The general row and tier a title rewards (nil for the secret titles, which the server catalogue has).
function AchievementLogic.titleTier(titleId: string): (Achievement?, number?)
	local entry = Achievements.byTitle[titleId]
	if not entry then
		return nil, nil
	end
	return entry.ach, entry.tier
end

-- Data version 4 ----------------------------------------------------------------------------------------

-- Migrate step 3 -> 4 (§5 rev 111): done notes become done zone rows at tier 1, open note counts become
-- counts; `notes` and `noteCounts` go. The notes' Coins were paid, so a migrated tier never pays again.
-- Unknown ids and bad counts are left for `repair`.
function AchievementLogic.migrateNotes(data: any)
	local a = if type(data.achievements) == "table" then data.achievements else {}
	for _, key in { "done", "counts", "steps" } do
		if type(a[key]) ~= "table" then
			a[key] = {}
		end
	end
	local notes = data.notes
	if type(notes) == "table" then
		for id, v in notes do
			if v == true and type(id) == "string" then
				local cur = a.done[id]
				a.done[id] = if type(cur) == "number" and cur > 1 then cur else 1
			end
		end
	end
	local counts = data.noteCounts
	if type(counts) == "table" then
		for id, n in counts do
			if type(id) == "string" and a.done[id] == nil then
				a.counts[id] = n
			end
		end
	end
	data.achievements = a
	data.notes = nil
	data.noteCounts = nil
end

local function savedRow(ach: Achievement): boolean
	for _, tier in ach.tiers do
		if tier.rule.kind ~= "title" then
			return true
		end
	end
	return false
end

-- Load repair (Migrate.sanitize). `secrets`: the server's catalogue by id (nil: "sec." ids are kept as
-- they are). Drops unknown ids, ids of title rows (never saved), tiers that are not whole numbers >= 1
-- (clamped to the catalogue), counts of done tiers or of tiers that are not event tiers (a count at or
-- over its n is kept one short), steps of found or unknown chains. Never marks anything done and never
-- touches titles. Returns the repaired field names.
function AchievementLogic.repair(data: any, secrets: { [string]: SecretInfo }?): { string }
	local fixed: { string } = {}
	if type(data) ~= "table" then
		return fixed
	end
	if type(data.achievements) ~= "table" then
		if data.achievements ~= nil then
			table.insert(fixed, "achievements")
		end
		data.achievements = { done = {}, counts = {}, steps = {} }
	end
	local a = data.achievements
	for _, key in { "done", "counts", "steps" } do
		if type(a[key]) ~= "table" then
			if a[key] ~= nil then
				table.insert(fixed, `achievements.{key}`)
			end
			a[key] = {}
		end
	end
	local function secretOf(id: any): SecretInfo?
		return if secrets and type(id) == "string" then secrets[id] else nil
	end
	local function keepUnjudged(id: any): boolean
		return secrets == nil
			and type(id) == "string"
			and string.sub(id, 1, #TitleLogic.SECRET_PREFIX) == TitleLogic.SECRET_PREFIX
	end
	for id, tier in a.done do
		if keepUnjudged(id) then
			continue
		end
		local ach = if type(id) == "string" then Achievements.byId[id] else nil
		local sec = secretOf(id)
		local max = if ach then #ach.tiers else 1
		local valid = (ach ~= nil and savedRow(ach)) or sec ~= nil
		if not valid or type(tier) ~= "number" or tier ~= tier or tier < 1 then
			a.done[id] = nil
			table.insert(fixed, `achievements.done.{tostring(id)}`)
		elseif tier ~= math.floor(tier) or tier > max then
			a.done[id] = math.min(math.floor(tier), max)
			table.insert(fixed, `achievements.done.{id}`)
		end
	end
	for id, n in a.counts do
		local ach = if type(id) == "string" then Achievements.byId[id] else nil
		local t = if ach then (savedTier(data, ach.id) + 1) else nil
		local tier = if ach and t then ach.tiers[t] else nil
		if not tier or not Achievements.EVENT_KINDS[tier.rule.kind] or tier.rule.n <= 1 or not isCount(n) then
			a.counts[id] = nil
			table.insert(fixed, `achievements.counts.{tostring(id)}`)
		elseif n >= tier.rule.n then
			a.counts[id] = tier.rule.n - 1
			table.insert(fixed, `achievements.counts.{id}`)
		end
	end
	for id, n in a.steps do
		if keepUnjudged(id) then
			continue
		end
		local sec = secretOf(id)
		local steps = if sec then sec.steps else nil
		if not steps or a.done[id] ~= nil or not isCount(n) then
			a.steps[id] = nil
			table.insert(fixed, `achievements.steps.{tostring(id)}`)
		elseif n >= steps then
			a.steps[id] = steps - 1
			table.insert(fixed, `achievements.steps.{id}`)
		end
	end
	if a.backfilled ~= nil and type(a.backfilled) ~= "boolean" then
		a.backfilled = nil
		table.insert(fixed, "achievements.backfilled")
	end
	return fixed
end

return AchievementLogic
