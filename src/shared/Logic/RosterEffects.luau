--!strict
-- Display only. Apply the server's placement plan to private arrays, then evaluate the
-- pets left in BOTH places. No changes to the synced inventory or to gameplay.
local BonusLogic = require(script.Parent.BonusLogic)
local BonusText = require(script.Parent.BonusText)
local LoadoutLogic = require(script.Parent.LoadoutLogic)
local ToolStatsLogic = require(script.Parent.ToolStatsLogic)
local Talents = require(script.Parent.Parent.Config.Talents)
local Abilities = require(script.Parent.Parent.Config.Abilities)

local RosterEffects = {}

-- A partial discovery is never a smaller synergy. Never request the hidden catalogue.
function RosterEffects.config(views: any, active: number, trade: { [string]: boolean }): BonusLogic.Config
	local defs: { BonusLogic.HuddleDef } = {}
	for _, v in (if type(views) == "table" then views else {}) do
		if type(v) ~= "table" or type(v.members) ~= "table" or not table.find(Talents.KINDS, v.kind) then
			continue
		end
		local ids = {}
		for _, member in v.members do
			if type(member) == "table" and type(member.id) == "string" then
				table.insert(ids, member.id)
			end
		end
		if #ids == #v.members and #ids >= 2 then
			table.insert(defs, { id = v.id, name = v.name, place = v.place, kind = v.kind, members = ids })
		end
	end
	return { huddles = defs, active = active, offered = trade }
end

function RosterEffects.lines(view: any, config: BonusLogic.Config, plan: LoadoutLogic.Plan?): { string }
	local p = {
		pets = view.pets,
		followSlots = view.followSlots,
		followers = table.clone(view.followers or {}),
		exhibit = table.clone(view.exhibit or {}),
	}
	if plan then
		LoadoutLogic.apply(p, plan)
	end
	-- BonusLogic also computes individual pet tooltips. Bound that pass to the placed pets.
	local equipped = {}
	for _, uid in p.followers do
		equipped[uid] = view.pets[uid]
	end
	for _, uid in p.exhibit do
		equipped[uid] = view.pets[uid]
	end
	p.pets = equipped
	local state = BonusLogic.compute(p, config)
	local totals = table.clone(state.totals)
	-- Frost aura adds after the talent cap. Hearth and ordinary thaw modify line width
	-- multiplicatively. Show just this roster's contribution, independent of nearby players.
	totals.cooling = ToolStatsLogic.fromSources({ totals = totals, aura = BonusLogic.frostOf(state) }).cooling
	totals.thaw = if BonusLogic.WIDTH_ON then (1 + totals.thaw) * (1 + BonusLogic.hearthOf(state)) - 1 else 0
	local out = {}
	for _, kind in Talents.KINDS do
		if totals[kind] > 0 then
			table.insert(out, BonusText.effect(kind, totals[kind]))
		end
	end
	for _, ability in Abilities.list do
		local id = ability.id
		local skill = state.skills[id]
		if skill and id ~= "hearth" and id ~= "frostAura" then
			local value = BonusLogic.skillLine(id, skill.s)
			table.insert(out, BonusText.skill(id, value))
		end
	end
	return out
end

return RosterEffects
