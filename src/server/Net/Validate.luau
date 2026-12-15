--!strict
-- Pure argument predicates for remote handlers. Every handler checks types and ranges with these
-- before touching state; bad input is dropped silently.

local Validate = {}

function Validate.isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function Validate.isInteger(value: any): boolean
	return Validate.isFiniteNumber(value) and math.floor(value) == value
end

function Validate.inRange(value: any, min: number, max: number): boolean
	return Validate.isFiniteNumber(value) and value >= min and value <= max
end

function Validate.isIntegerInRange(value: any, min: number, max: number): boolean
	return Validate.isInteger(value) and value >= min and value <= max
end

function Validate.isStringMax(value: any, maxLength: number): boolean
	return type(value) == "string" and #value > 0 and #value <= maxLength
end

-- Like isStringMax but the empty string is allowed (used where "" means "clear").
function Validate.isStringUpTo(value: any, maxLength: number): boolean
	return type(value) == "string" and #value <= maxLength
end

-- An integer that can be a Roblox UserId (Studio test players have negative ids).
function Validate.isUserId(value: any): boolean
	return Validate.isInteger(value) and value ~= 0 and math.abs(value) < 2 ^ 53
end

function Validate.isOneOf(value: any, options: { [any]: any }): boolean
	return value ~= nil and options[value] ~= nil
end

function Validate.isBoolean(value: any): boolean
	return type(value) == "boolean"
end

function Validate.isFiniteVector3(value: any): boolean
	return typeof(value) == "Vector3"
		and Validate.isFiniteNumber(value.X)
		and Validate.isFiniteNumber(value.Y)
		and Validate.isFiniteNumber(value.Z)
end

function Validate.isInstanceOf(value: any, className: string): boolean
	return typeof(value) == "Instance" and value:IsA(className)
end

-- The identifier policy (spec rev 166, SAFE-01; Codex test review 2026-12-10 #14): code points no string
-- argument may carry unless its spec allows free text (`control = true`): C0 controls and DEL, C1 controls
-- (U+0080..U+009F, U+0085 NEL among them), the soft hyphen, the Arabic letter mark, Hangul fillers
-- (blank-looking letters), the Mongolian vowel separator, zero-width characters and direction marks
-- (U+200B..U+200F), the line and paragraph separators with the bidi embeddings and overrides
-- (U+2028..U+202E), the word joiner, invisible operators and bidi isolates (U+2060..U+206F), the
-- byte-order mark, interlinear annotation (U+FFF9..U+FFFB) and the tag characters (U+E0000..U+E007F).
-- Free text: the pet name (PetRename) is normalised by PetNameLogic.sanitize, which refuses the same set
-- and more ("name invalid"). Refused as "control".
function Validate.invisible(cp: number): boolean
	return cp < 0x20
		or (cp >= 0x7F and cp <= 0x9F)
		or cp == 0xAD
		or cp == 0x61C
		or cp == 0x115F
		or cp == 0x1160
		or cp == 0x180E
		or (cp >= 0x200B and cp <= 0x200F)
		or (cp >= 0x2028 and cp <= 0x202E)
		or (cp >= 0x2060 and cp <= 0x206F)
		or cp == 0x3164
		or cp == 0xFEFF
		or cp == 0xFFA0
		or (cp >= 0xFFF9 and cp <= 0xFFFB)
		or (cp >= 0xE0000 and cp <= 0xE007F)
end

-- Argument schemas with a reason: `check` returns (true) or (false, reason) where reason is one of
-- "type", "nan", "inf", "integer", "range", "length", "option", "utf8", "control", "check". Remote
-- contracts (Net/Contracts) declare one spec per argument; Guard calls `args(specs, ...)` before a
-- handler runs.
-- Spec rev 166 (SAFE-01): strings must be valid UTF-8 and follow the identifier policy (Validate.invisible;
-- `control = true` allows free text that is normalised later, e.g. pet names); "table" takes any table of at most
-- `maxItems` entries (its handler parses it with the function `validator` names); "check" runs the
-- pure predicate `fn` (named by `validator`) under pcall.
export type Spec = {
	kind: "number" | "int" | "string" | "bool" | "enum" | "userId" | "table" | "check",
	min: number?,
	max: number?,
	maxLength: number?,
	allowEmpty: boolean?,
	control: boolean?,
	options: { [any]: any }?,
	optional: boolean?,
	maxItems: number?,
	fn: ((any) -> boolean)?,
	validator: string?,
}

local function checkNumber(value: any, spec: Spec): (boolean, string?)
	if type(value) ~= "number" then
		return false, "type"
	end
	if value ~= value then
		return false, "nan"
	end
	if value == math.huge or value == -math.huge then
		return false, "inf"
	end
	if (spec.kind == "int" or spec.kind == "userId") and math.floor(value) ~= value then
		return false, "integer"
	end
	if (spec.min and value < spec.min) or (spec.max and value > spec.max) then
		return false, "range"
	end
	return true, nil
end

function Validate.check(value: any, spec: Spec): (boolean, string?)
	if value == nil then
		if spec.optional then
			return true, nil
		end
		return false, "type"
	end
	local kind = spec.kind
	if kind == "number" or kind == "int" then
		return checkNumber(value, spec)
	elseif kind == "userId" then
		local ok, reason = checkNumber(value, spec)
		if not ok then
			return false, reason
		end
		if value == 0 or math.abs(value) >= 2 ^ 53 then
			return false, "range"
		end
		return true, nil
	elseif kind == "string" then
		if type(value) ~= "string" then
			return false, "type"
		end
		if #value == 0 and not spec.allowEmpty then
			return false, "length"
		end
		if #value > (spec.maxLength or 64) then
			return false, "length"
		end
		if utf8.len(value) == nil then
			return false, "utf8"
		end
		if not spec.control then
			for _, cp in utf8.codes(value) do
				if Validate.invisible(cp) then
					return false, "control"
				end
			end
		end
		return true, nil
	elseif kind == "bool" then
		if type(value) ~= "boolean" then
			return false, "type"
		end
		return true, nil
	elseif kind == "enum" then
		if type(value) ~= "string" and type(value) ~= "number" then
			return false, "type"
		end
		if value ~= value or not (spec.options and spec.options[value] ~= nil) then
			return false, "option"
		end
		return true, nil
	elseif kind == "table" then
		if type(value) ~= "table" then
			return false, "type"
		end
		-- counts at most maxItems + 1 entries: a huge table costs no more than a small one
		local limit = spec.maxItems or 64
		local n = 0
		for _ in value do
			n += 1
			if n > limit then
				return false, "length"
			end
		end
		return true, nil
	elseif kind == "check" then
		local fn = spec.fn
		if fn == nil then
			return false, "check"
		end
		local ok, result = pcall(fn, value)
		if not ok or result ~= true then
			return false, "check"
		end
		return true, nil
	end
	return false, "type"
end

-- Checks every argument against its spec; extra arguments beyond the specs are refused.
function Validate.args(specs: { Spec }, ...: any): (boolean, string?)
	local n = select("#", ...)
	if n > #specs then
		return false, `arg{#specs + 1}:extra`
	end
	for i, spec in specs do
		local ok, reason = Validate.check((select(i, ...)), spec)
		if not ok then
			return false, `arg{i}:{reason}`
		end
	end
	return true, nil
end

return Validate
