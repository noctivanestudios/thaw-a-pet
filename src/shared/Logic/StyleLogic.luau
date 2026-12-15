--!strict
-- Style data rules (GAME_SPEC R28, §3 Achievements, secrets and style, §5 `style`; spec rev 111;
-- ACH-01). Pure: the profile's `style` table and the achievement grants that write it. STY-01 adds the
-- equip rules (StyleEquip) and the drawing; Config/Style is the catalogue.
--
--   style = { beams = { [lookId]: true }, beam = lookId | "" (the heater's own colour),
--             decor = { [itemId]: true }, shown = { [slotId]: itemId } }
--
-- * grant(profile, kind, id): owns the look or item (idempotent). A newly earned look is worn at once
--   only by a player still on the default ""; a newly earned item is shown at once only when its home
--   slot is empty; nothing replaces a shown item or a worn look by itself.
-- * repair(profile): load repair (Migrate.sanitize): a missing or broken table is rebuilt; unknown or
--   unowned ids are dropped; a worn look that is not owned becomes ""; a shown item that is not owned,
--   unknown, or in a slot that is not its home is dropped.
-- * equip(profile, kind, id, on) (STY-01, StyleEquip): wears an owned look ("" the heater's own) or
--   shows / hides an owned decor item (showing one hides its slot-mate); every refusal returns its
--   reason and changes nothing.
-- * wardrobe(style): the Style tab's lists (owned looks and items only, catalogue order).

local Style = require(script.Parent.Parent.Config.Style)

local StyleLogic = {}

-- StyleEquip's string limits (GAME_SPEC §4 Achievements "Remotes": kind <= 8, id <= 32).
StyleLogic.MAX_KIND = 8
StyleLogic.MAX_ID = 32

export type Entry = { id: string, on: boolean }
export type Wardrobe = { looks: { Entry }, items: { Entry } }

export type StyleData = {
	beams: { [string]: boolean },
	beam: string,
	decor: { [string]: boolean },
	shown: { [string]: string },
}

function StyleLogic.empty(): StyleData
	return { beams = {}, beam = "", decor = {}, shown = {} }
end

local function styleOf(profile: any): any
	return if type(profile) == "table" and type(profile.style) == "table" then profile.style else nil
end

function StyleLogic.ownsLook(profile: any, id: any): boolean
	local s = styleOf(profile)
	return s ~= nil and type(s.beams) == "table" and type(id) == "string" and s.beams[id] == true
end

function StyleLogic.ownsItem(profile: any, id: any): boolean
	local s = styleOf(profile)
	return s ~= nil and type(s.decor) == "table" and type(id) == "string" and s.decor[id] == true
end

-- Owns look or item `id` (kind "beam" or "decor"). Returns (changed, what happened):
-- "worn" (a look put on because the player was on the default), "shown" (an item put in its empty
-- slot), "owned" (owned, nothing else changed), nil (unknown id or kind; nothing changed).
function StyleLogic.grant(profile: any, kind: string, id: string): (boolean, string?)
	if type(profile) ~= "table" then
		return false, nil
	end
	if type(profile.style) ~= "table" then
		profile.style = StyleLogic.empty()
	end
	local s = profile.style
	if kind == "beam" then
		if not Style.lookById[id] then
			return false, nil
		end
		if type(s.beams) ~= "table" then
			s.beams = {}
		end
		if s.beams[id] == true then
			return false, "owned"
		end
		s.beams[id] = true
		if s.beam == "" or type(s.beam) ~= "string" then
			s.beam = id
			return true, "worn"
		end
		return true, "owned"
	elseif kind == "decor" then
		local item = Style.itemById[id]
		if not item then
			return false, nil
		end
		if type(s.decor) ~= "table" then
			s.decor = {}
		end
		if type(s.shown) ~= "table" then
			s.shown = {}
		end
		if s.decor[id] == true then
			return false, "owned"
		end
		s.decor[id] = true
		if s.shown[item.slot] == nil then
			s.shown[item.slot] = id
			return true, "shown"
		end
		return true, "owned"
	end
	return false, nil
end

-- StyleEquip's rule (server-authoritative; the remote's Guard spec checks the types and lengths first,
-- this repeats every check so it is safe on its own). Returns (ok, reason, changed):
--   kind "beam": `id` "" wears the heater's own colour; an owned look is worn; on = false takes `id` off
--     when it is the worn one (else nothing changes).
--   kind "decor": on (default true) shows an owned item in its home slot, hiding its slot-mate; on = false
--     hides it when shown (else nothing changes).
-- Reasons: "type" (a non-string id, a non-boolean on), "kind" (not "beam" or "decor", or not a string),
-- "length" (id over MAX_ID), "unknown" (no such look or item), "unowned", "profile".
function StyleLogic.equip(profile: any, kind: any, id: any, on: any): (boolean, string?, boolean)
	if type(kind) ~= "string" or (kind ~= "beam" and kind ~= "decor") then
		return false, "kind", false
	end
	if type(id) ~= "string" or (on ~= nil and type(on) ~= "boolean") then
		return false, "type", false
	end
	if #id > StyleLogic.MAX_ID then
		return false, "length", false
	end
	if type(profile) ~= "table" then
		return false, "profile", false
	end
	local wear = on ~= false
	if kind == "beam" then
		if id ~= "" and not Style.lookById[id] then
			return false, "unknown", false
		end
		if id ~= "" and not StyleLogic.ownsLook(profile, id) then
			return false, "unowned", false
		end
		if type(profile.style) ~= "table" then
			profile.style = StyleLogic.empty()
		end
		local s = profile.style
		local target = if wear then id else (if s.beam == id then "" else s.beam)
		if type(target) ~= "string" then
			target = ""
		end
		if s.beam == target then
			return true, nil, false
		end
		s.beam = target
		return true, nil, true
	end
	local item = Style.itemById[id]
	if not item then
		return false, "unknown", false
	end
	if not StyleLogic.ownsItem(profile, id) then
		return false, "unowned", false
	end
	local s = profile.style
	if type(s.shown) ~= "table" then
		s.shown = {}
	end
	if wear then
		if s.shown[item.slot] == id then
			return true, nil, false
		end
		s.shown[item.slot] = id
		return true, nil, true
	end
	if s.shown[item.slot] ~= id then
		return true, nil, false
	end
	s.shown[item.slot] = nil
	return true, nil, true
end

-- The Style tab's lists from a snapshot (`state.style`): owned looks in catalogue order after the
-- heater's own (id ""), each with `on` = worn; owned items in catalogue order, `on` = shown.
function StyleLogic.wardrobe(style: any): Wardrobe
	local s = if type(style) == "table" then style else StyleLogic.empty()
	local beams = if type(s.beams) == "table" then s.beams else {}
	local decor = if type(s.decor) == "table" then s.decor else {}
	local shown = if type(s.shown) == "table" then s.shown else {}
	local worn = if type(s.beam) == "string" and beams[s.beam] == true then s.beam else ""
	local looks: { Entry } = { { id = "", on = worn == "" } }
	for _, look in Style.looks do
		if beams[look.id] == true then
			table.insert(looks, { id = look.id, on = worn == look.id })
		end
	end
	local items: { Entry } = {}
	for _, item in Style.items do
		if decor[item.id] == true then
			table.insert(items, { id = item.id, on = shown[item.slot] == item.id })
		end
	end
	return { looks = looks, items = items }
end

-- How many decor items stand in the pen (StyleSnapshot).
function StyleLogic.shownCount(profile: any): number
	local s = styleOf(profile)
	local n = 0
	if s and type(s.shown) == "table" then
		for _ in s.shown do
			n += 1
		end
	end
	return n
end

-- Load repair; returns the repaired field names.
function StyleLogic.repair(profile: any): { string }
	local fixed: { string } = {}
	if type(profile) ~= "table" then
		return fixed
	end
	if type(profile.style) ~= "table" then
		if profile.style ~= nil then
			table.insert(fixed, "style")
		end
		profile.style = StyleLogic.empty()
	end
	local s = profile.style
	for _, key in { "beams", "decor", "shown" } do
		if type(s[key]) ~= "table" then
			if s[key] ~= nil then
				table.insert(fixed, `style.{key}`)
			end
			s[key] = {}
		end
	end
	for id, v in s.beams do
		if type(id) ~= "string" or v ~= true or Style.lookById[id] == nil then
			s.beams[id] = nil
			table.insert(fixed, `style.beams.{tostring(id)}`)
		end
	end
	for id, v in s.decor do
		if type(id) ~= "string" or v ~= true or Style.itemById[id] == nil then
			s.decor[id] = nil
			table.insert(fixed, `style.decor.{tostring(id)}`)
		end
	end
	for slot, id in s.shown do
		local item = if type(id) == "string" then Style.itemById[id] else nil
		if type(slot) ~= "string" or not item or item.slot ~= slot or s.decor[id] ~= true then
			s.shown[slot] = nil
			table.insert(fixed, `style.shown.{tostring(slot)}`)
		end
	end
	if s.beam == nil then
		s.beam = ""
	elseif type(s.beam) ~= "string" or (s.beam ~= "" and s.beams[s.beam] ~= true) then
		s.beam = ""
		table.insert(fixed, "style.beam")
	end
	return fixed
end

-- A copy for the state snapshot.
function StyleLogic.snapshot(profile: any): StyleData
	local s = styleOf(profile)
	if not s then
		return StyleLogic.empty()
	end
	return {
		beams = if type(s.beams) == "table" then table.clone(s.beams) else {},
		beam = if type(s.beam) == "string" then s.beam else "",
		decor = if type(s.decor) == "table" then table.clone(s.decor) else {},
		shown = if type(s.shown) == "table" then table.clone(s.shown) else {},
	}
end

return StyleLogic
