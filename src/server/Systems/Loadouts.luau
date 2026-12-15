--!strict
-- Pet builds (spec rev 133, FOL-06; GAME_SPEC §4 Pets, §8 Builds): saved sets of followers and of pets on
-- show, applied in one request. Rules are pure in Shared/Logic/LoadoutLogic; the moves are R40's, made by
-- the same code as Follow them / Put on base (HuddleLogic.apply / applyBase).
--
-- Remote PetLoadout(action, kind, index), Guard: RATE a second, burst BURST, argument specs
-- LoadoutLogic.ARG_SPECS ("save" | "apply" | "clear", "follow" | "base", whole 1..3, nothing more):
--   clear  forget only that saved build. Clearing an empty build is a no-op.
--   save   the server copies the followers (follow order) or the pets on the active exhibit slots (slot
--          order) into the build; the client sends no uids. Nothing in that place: "build none".
--   apply  the build's pets go in that place in one step without yielding; gone pets are skipped, pets
--          offered in a trade stay where they are, pets beyond the slots are left out, other pets move only
--          to make room. None can move: "build empty". Base needs a base ("stale" before one is assigned).
-- An accepted request marks the profile dirty (no forced save) and, when pets moved, republishes the
-- followers and the base once (Exhibit.refresh), so the client's state changes in one sync and one sound
-- plays for the whole build (spec rev 132: a follow build sounds through the follower change, a base build
-- through one Exhibit.tellSet).
-- Analytics: LoadoutApplied (value = pets in place; fields kind, build index, pets left out).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local PetsConfig = require(ReplicatedStorage.Shared.Config.Pets)
local EconomyLogic = require(ReplicatedStorage.Shared.Logic.EconomyLogic)
local LoadoutLogic = require(ReplicatedStorage.Shared.Logic.LoadoutLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Guard = require(script.Parent.Parent.Net.Guard)
local Validate = require(script.Parent.Parent.Net.Validate)
local Contracts = require(script.Parent.Parent.Net.Contracts) -- SAFE-01: the remote's contract
local Analytics = require(script.Parent.Parent.Analytics)
local Exhibit = require(script.Parent.Exhibit)
local Pets = require(script.Parent.Pets)
local Sync = require(script.Parent.Sync)

local Loadouts = {}

Loadouts.REMOTE = LoadoutLogic.REMOTE
-- Save, Apply and Clear share the bucket
Loadouts.RATE = Contracts.get(Loadouts.REMOTE).rate -- 1, as HuddleBase: an apply can rebuild follower models
Loadouts.BURST = Contracts.get(Loadouts.REMOTE).burst -- 2
Loadouts.SPECS = Contracts.get(Loadouts.REMOTE).args :: { Validate.Spec } -- LoadoutLogic.ARG_SPECS

local function incomeOf(rec: any): number
	local sp = if type(rec) == "table" then PetsConfig.byId[rec.sp] else nil
	return if sp then EconomyLogic.petIncome(rec, sp) else 0
end

local function tell(player: Player, payload: { [string]: any })
	Net.event("Notify"):FireClient(player, "loadout", payload)
end

-- The PetLoadout handler (after Guard's rate limit and argument specs). Returns (ok, reason?); a refusal
-- changes nothing.
function Loadouts.handle(player: Player, action: any, kind: any, index: any): (boolean, string?)
	local profile = PlayerData.get(player)
	if not profile then
		return false, "stale"
	end
	-- the specs ran in Guard; checked again for server callers (QA, tests)
	if not LoadoutLogic.ACTIONS[action] or not LoadoutLogic.isKind(kind) or not LoadoutLogic.isIndex(index) then
		return false, "args"
	end
	if type(profile.loadouts) ~= "table" then
		LoadoutLogic.repair(profile) -- a profile loaded before this server's version: never expected
	end
	if action == "clear" then
		if LoadoutLogic.clear(profile, kind, index) then
			Sync.markDirty(player)
		end
		return true
	end
	local active = Exhibit.slotCount(player)
	if action == "save" then
		local list = LoadoutLogic.snapshot(profile, kind, active)
		if #list == 0 then
			return false, "build none"
		end
		profile.loadouts[kind][index] = list
		Sync.markDirty(player)
		tell(player, { action = "save", kind = kind, index = index, count = #list })
		return true
	end
	if kind == "base" and not Exhibit.baseIndex(player) then
		return false, "stale"
	end
	local plan = LoadoutLogic.plan(profile, kind, LoadoutLogic.get(profile, kind, index), {
		active = active,
		trade = Pets.tradeSet(player),
		incomeOf = incomeOf,
	})
	if #plan.want == 0 then
		return false, "build empty"
	end
	-- one step, nothing that yields or throws between the plan and the moves
	local changed = LoadoutLogic.apply(profile, plan)
	if changed then
		Sync.markDirty(player)
		Exhibit.refresh(player) -- followers, base, income/s; publishes, so bonuses and huddles follow
		if kind == "base" then
			Exhibit.tellSet(player) -- spec rev 132: the one base sound for the whole build
		end
	end
	local left = plan.missing + plan.offered + plan.over
	if changed then -- a build already in place is not an apply (and spam would crowd out real events)
		Analytics.custom(player, "LoadoutApplied", #plan.want, { tostring(kind), tostring(index), tostring(left) })
	end
	tell(player, {
		action = "apply",
		kind = kind,
		index = index,
		placed = #plan.want,
		moved = #plan.add,
		left = left,
	})
	return true
end

function Loadouts.start()
	Sync.addProvider(function(player: Player, state: { [string]: any })
		local profile = PlayerData.get(player)
		if profile then
			state.loadouts = LoadoutLogic.copy(profile.loadouts)
		end
	end)
	Guard.on("PetLoadout", Loadouts.handle)
end

return Loadouts
