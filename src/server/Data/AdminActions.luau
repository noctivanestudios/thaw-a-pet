--!strict
-- Admin actions on one player profile (spec rev 164, ADM-02). Pure: the shape check (the admin place
-- before it sends anything) and the apply step (the game server that holds the player's session, through
-- Systems/AdminInbox, or the admin place on a profile it locked while the player is offline). Each apply is
-- one step without yielding and returns what it changed, before and after, for the audit log.
--
-- Kinds: coins (a signed whole delta, the balance never below 0), heater (the tier 1..12; Heat follows from
-- it), petAdd (species, variant, size, stars, Spark grade), petRemove (a pet by uid), boost (Heat Rush or
-- Income Rush minutes added, 0 clears). `register` adds a kind (vouchers, rev 163, later).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Provenance = require(script.Parent.PetProvenance)
local Freeze = require(Shared.Logic.FreezeLogic)
local Economy = require(Shared.Config.Economy)
local PetsConfig = require(Shared.Config.Pets)
local PlaceLogic = require(Shared.Logic.PlaceLogic)
local SparkLogic = require(Shared.Logic.SparkLogic)

local Items = require(script.Parent.AdminItems)
local AdminActions = {}

AdminActions.COINS_MAX_DELTA = 1e15
AdminActions.SIZE_MIN = 0.8
AdminActions.SIZE_MAX = 2.6
AdminActions.BOOST_MAX_MINUTES = 24 * 60
AdminActions.BOOSTS = { heatRush = "heatUntil", incomeRush = "incomeUntil" } :: { [string]: string }

export type Ctx = {
	now: number,
	newId: () -> string,
	auditId: string?,
	offered: ((string) -> number)?,
	system: boolean?,
	reason: string?,
	preview: boolean?,
	-- the game: a pet in a trade (offered or a pending give) may not be removed
	locked: ((uid: string) -> boolean)?,
}

export type Result = {
	ok: boolean,
	why: string?,
	before: { [string]: any }?,
	after: { [string]: any }?,
	added: { any }, -- pet records that joined
	removed: { string }, -- pet uids that left
}

export type Kind = {
	label: string,
	validate: (act: { [string]: any }) -> (boolean, string?),
	apply: (profile: any, act: { [string]: any }, ctx: Ctx) -> Result,
}

local kinds: { [string]: Kind } = {}

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function whole(n: any): boolean
	return finite(n) and math.floor(n) == n
end

local function refused(why: string): Result
	return { ok = false, why = why, before = nil, after = nil, added = {}, removed = {} }
end

local function count(t: any): number
	local n = 0
	if type(t) == "table" then
		for _ in t do
			n += 1
		end
	end
	return n
end

function AdminActions.register(id: string, kind: Kind)
	kinds[id] = kind
end

function AdminActions.kinds(): { [string]: string }
	local out = {}
	for id, k in kinds do
		out[id] = k.label
	end
	return out
end

-- Shape check without a profile. (true) or (false, reason).
function AdminActions.validate(act: any): (boolean, string?)
	if type(act) ~= "table" or type(act.k) ~= "string" then
		return false, "action"
	end
	local kind = kinds[act.k]
	if not kind then
		return false, "unknown action"
	end
	return kind.validate(act)
end

-- Applies `act` to `profile` (a loaded, current-version profile). Never yields.
function AdminActions.apply(profile: any, act: any, ctx: Ctx): Result
	local ok, why = AdminActions.validate(act)
	if not ok then
		return refused(why or "action")
	end
	if type(profile) ~= "table" or type(profile.pets) ~= "table" then
		return refused("profile")
	end
	return kinds[act.k].apply(profile, act, ctx)
end

-- Warnings are delivered only by the live inbox after filtering. Notes are
-- journal entries. Neither modifies the player's economy.
for _, kind in { "warn", "note" } do
	AdminActions.register(kind, {
		label = if kind == "warn" then "Player warning" else "Internal note",
		validate = function(act)
			for key in act do
				if key ~= "k" then
					return false, "unexpected argument"
				end
			end
			return true, nil
		end,
		apply = function(_profile, _act, ctx)
			if not ctx.preview and (type(ctx.reason) ~= "string" or #ctx.reason < 5 or #ctx.reason > 200) then
				return refused("reason")
			end
			return { ok = true, why = nil, before = nil, after = { notice = kind }, added = {}, removed = {} }
		end,
	})
end
-- SAFE-06. Player locks and staff holds are independent. A trade-only restriction
-- never suppresses earnings, following or display. Only the server supplies ctx.
AdminActions.register("item", { label = "Adjust item stack", validate = Items.validate, apply = Items.apply })
AdminActions.register("freeze", {
	label = "Review lock",
	validate = function(act)
		if act.scope == "item" then
			if not Items.validLock(act) or act.uid ~= nil then
				return false, "item lock"
			end
		elseif act.scope ~= "pet" and act.scope ~= "account" then
			return false, "scope"
		end
		if act.scope == "pet" and (type(act.uid) ~= "string" or #act.uid == 0 or #act.uid > 48) then
			return false, "pet id"
		end
		if
			type(act.on) ~= "boolean" or (act.hold ~= nil and (act.scope ~= "account" or type(act.hold) ~= "boolean"))
		then
			return false, "lock"
		end
		if
			act.untilAt ~= nil
			and (act.scope ~= "account" or not whole(act.untilAt) or act.untilAt < 0 or act.untilAt > 32503680000)
		then
			return false, "expiry"
		end
		if
			act.code ~= nil
			and (type(act.code) ~= "string" or #act.code > 16 or not string.match(act.code, "^[%w_.%-]+$"))
		then
			return false, "code"
		end
		if act.caseId ~= nil and (type(act.caseId) ~= "string" or #act.caseId == 0 or #act.caseId > 64) then
			return false, "case"
		end
		return true, nil
	end,
	apply = function(profile, act, ctx)
		if not ctx.preview then
			local reason = ctx.reason
			if type(reason) ~= "string" or #reason > 200 or #string.gsub(reason, "^%s*(.-)%s*$", "%1") < 5 then
				return refused("reason (5-200 characters)")
			end
		end
		if act.on and act.untilAt and act.untilAt > 0 and act.untilAt <= ctx.now then
			return refused("expired")
		end
		if act.scope == "item" then
			return Items.freeze(profile, act, ctx)
		end
		local pet = act.scope == "pet"
		local rec = if pet then profile.pets[act.uid] else nil
		if pet and not rec then
			return refused("pet not owned")
		end
		local sec: any = if type(profile.sec) == "table" then profile.sec else {}
		local old: any = if pet then rec.fz else sec.tradeBlock
		if act.on and old and (pet or Freeze.blocked(profile, ctx.now)) then
			-- No silent replacement or weakening of another case.
			if pet or sec.hold or not act.hold then
				return refused("already under review")
			end
		end
		if not act.on and pet and not Provenance.valid(rec.pv) then
			return refused("invalid provenance")
		end
		if not act.on and not old then
			return refused("no review lock")
		end
		if not act.on and act.caseId and old.c ~= act.caseId then
			return refused("case changed")
		end
		local before = { lock = old, hold = if pet then nil else sec.hold }
		local stamp: any = if act.on
			then { r = act.code or "staff", at = ctx.now, c = act.caseId or ctx.auditId, untilAt = act.untilAt }
			else nil
		if pet then
			rec.fz = stamp
		else
			profile.sec = sec
			sec.tradeBlock = stamp
			sec.hold = if act.on and act.hold == true then true else nil
		end
		return {
			ok = true,
			why = nil,
			before = before,
			after = { lock = stamp, hold = if pet then nil else sec.hold },
			added = {},
			removed = {},
		}
	end,
})

-- Coins -------------------------------------------------------------------------------------------------

AdminActions.register("coins", {
	label = "Coins (+/-)",
	validate = function(act)
		if not whole(act.delta) or act.delta == 0 or math.abs(act.delta) > AdminActions.COINS_MAX_DELTA then
			return false, "delta must be a whole non-zero number up to 1e15"
		end
		return true, nil
	end,
	apply = function(profile, act, _ctx)
		local before = if finite(profile.coins) then profile.coins else 0
		local after = math.clamp(before + act.delta, 0, Economy.MAX_COINS)
		profile.coins = after
		return { ok = true, why = nil, before = { coins = before }, after = { coins = after }, added = {}, removed = {} }
	end,
})

-- Heat (the heater tier) ------------------------------------------------------------------------------------

AdminActions.register("heater", {
	label = "Heater tier (Heat)",
	validate = function(act)
		if not whole(act.tier) or act.tier < 1 or act.tier > 12 then
			return false, "tier must be 1-12"
		end
		return true, nil
	end,
	apply = function(profile, act, _ctx)
		local before = profile.heater
		profile.heater = act.tier
		return {
			ok = true,
			why = nil,
			before = { heater = before },
			after = { heater = act.tier },
			added = {},
			removed = {},
		}
	end,
})

-- Pets ------------------------------------------------------------------------------------------------------

AdminActions.register("petAdd", {
	label = "Add a pet",
	validate = function(act)
		if type(act.sp) ~= "string" or not PetsConfig.listed(act.sp) then
			return false, "unknown or shelved species"
		end
		if type(act.va) ~= "string" or not Economy.VARIANT_IDS[act.va] then
			return false, "unknown variant"
		end
		if not finite(act.sz) or act.sz < AdminActions.SIZE_MIN or act.sz > AdminActions.SIZE_MAX then
			return false, "size must be 0.8-2.6"
		end
		if act.stars ~= nil and (not whole(act.stars) or act.stars < 1 or act.stars > 5) then
			return false, "stars must be 1-5"
		end
		if act.sk ~= nil and not SparkLogic.isGrade(act.sk) then
			return false, "Spark grade must be 1-9"
		end
		return true, nil
	end,
	apply = function(profile, act, ctx)
		local n = count(profile.pets)
		if n >= Economy.COLLECTION_CAP then
			return refused("collection full")
		end
		local id = ctx.newId()
		while profile.pets[id] ~= nil do
			id = ctx.newId()
		end
		local rec = {
			id = id,
			sp = act.sp,
			sz = math.floor(act.sz * 100 + 0.5) / 100,
			va = act.va,
			stars = act.stars or 1,
			sk = SparkLogic.sanitize(act.sk),
			lk = false,
			bd = false,
			src = "admin",
			pv = Provenance.origin("admin", ctx.now, nil, game.JobId, nil, ctx.auditId),
			at = ctx.now,
		}
		profile.pets[id] = rec
		-- the Bestiary learns the species and variant (as a catch does)
		if type(profile.album) == "table" then
			local entry = profile.album[act.sp]
			if type(entry) ~= "table" then
				entry = { d = true, v = {} }
				profile.album[act.sp] = entry
			end
			entry.d = true
			if type(entry.v) ~= "table" then
				entry.v = {}
			end
			entry.v.base = true
			if act.va ~= "normal" then
				entry.v[act.va] = true
			end
			SparkLogic.noteBest(entry, rec.sk)
		end
		return {
			ok = true,
			why = nil,
			before = { pets = n },
			after = { pets = n + 1, id = id, sp = act.sp, va = act.va, sz = rec.sz, stars = rec.stars, sk = rec.sk },
			added = { rec },
			removed = {},
		}
	end,
})

AdminActions.register("petRemove", {
	label = "Remove a pet",
	validate = function(act)
		if type(act.uid) ~= "string" or #act.uid < 1 or #act.uid > 64 then
			return false, "pet uid"
		end
		return true, nil
	end,
	apply = function(profile, act, ctx)
		local rec = profile.pets[act.uid]
		if type(rec) ~= "table" then
			return refused("the player has no such pet")
		end
		if ctx.locked and ctx.locked(act.uid) then
			return refused("the pet is in a trade")
		end
		if type(profile.pendingTrade) == "string" and profile.pendingTrade ~= "" then
			return refused("a trade is being settled")
		end
		local n = count(profile.pets)
		PlaceLogic.removePet(profile, act.uid)
		profile.pets[act.uid] = nil
		return {
			ok = true,
			why = nil,
			before = { pets = n, id = rec.id, sp = rec.sp, va = rec.va, sz = rec.sz, stars = rec.stars, sk = rec.sk },
			after = { pets = n - 1 },
			added = {},
			removed = { act.uid },
		}
	end,
})

-- Boosts ------------------------------------------------------------------------------------------------------

AdminActions.register("boost", {
	label = "Boost minutes (0 clears)",
	validate = function(act)
		if type(act.b) ~= "string" or not AdminActions.BOOSTS[act.b] then
			return false, "boost must be heatRush or incomeRush"
		end
		if not whole(act.minutes) or act.minutes < 0 or act.minutes > AdminActions.BOOST_MAX_MINUTES then
			return false, "minutes must be 0-1440"
		end
		return true, nil
	end,
	apply = function(profile, act, ctx)
		if type(profile.boosts) ~= "table" then
			profile.boosts = { heatUntil = 0, incomeUntil = 0 }
		end
		local field = AdminActions.BOOSTS[act.b]
		local before = tonumber(profile.boosts[field]) or 0
		local after = if act.minutes == 0 then 0 else math.max(before, ctx.now) + act.minutes * 60
		profile.boosts[field] = after
		return {
			ok = true,
			why = nil,
			before = { [field] = before },
			after = { [field] = after },
			added = {},
			removed = {},
		}
	end,
})

-- A short summary of a profile for previews and the audit log.
function AdminActions.summary(profile: any): { [string]: any }
	if type(profile) ~= "table" then
		return {}
	end
	return {
		coins = profile.coins,
		heater = profile.heater,
		pets = count(profile.pets),
		version = profile.version,
		pendingTrade = profile.pendingTrade,
	}
end

return AdminActions
