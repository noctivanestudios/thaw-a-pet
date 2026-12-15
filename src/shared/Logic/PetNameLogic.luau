--!strict
-- Pet nicknames (GAME_SPEC rev 50, owner playtest 2026-12-04: "add the ability to rename pets"). Pure:
-- the server (Systems/PetNames, Data/Migrate), the client (Pets panel, follower and pen tags) and the
-- tests share these rules.
--
-- * A nickname is optional (`PetRecord.nk`); none or "" shows the species name.
-- * `sanitize` is the one validator: a string of valid UTF-8, at most MAX_BYTES bytes as sent; no
--   control characters (newlines and tabs included), no invisible or text-direction characters and at
--   most MAX_MARKS combining marks in a row; every kind of space becomes one plain space, runs of
--   spaces collapse and the ends are trimmed; then at most MAX_CHARS characters (code points). "" clears
--   the name; a name of spaces only is refused ("name blank"; the client sends "" for it).
-- * What other players see is never `nk` itself: the server filters it with TextService for broadcast
--   (Systems/PetNames) and publishes only the filtered text, per slot ("ExhibitNames") and for the
--   follower ("FollowerName"); `encodeShow` / `decodeShow` carry the slot map as one attribute string.
-- * Evolution keeps the nickname of the pet the player chose (the request's first uid), else the first
--   of the other inputs that has one (`evolvedName`). A traded pet loses its nickname (`forTransfer`):
--   the filter needs its author online, and the new owner did not choose it.

local Economy = require(script.Parent.Parent.Config.Economy)

local PetNameLogic = {}

PetNameLogic.MAX_CHARS = 20 -- characters (code points) in a stored name
PetNameLogic.MAX_BYTES = 200 -- the longest request string looked at (the remote's spec refuses more)
PetNameLogic.MAX_MARKS = 2 -- combining marks in a row (accents stack; "Zalgo" text does not)

-- The rename remote's two rate limits (Systems/PetNames; Net/RateLimit token buckets). Guard's coarse cap on
-- the remote, then the accepted-request limit in the handler. Each has its own bucket key: one key for both
-- charged a request twice from one bucket, so a third quick rename was dropped (Codex audit 2026-12-09 M6).
PetNameLogic.LIMITS = {
	remote = "PetRename", -- the remote's name, Guard's bucket key
	remoteRate = 2, -- requests a second Guard lets through ...
	remoteBurst = 4, -- ... with this burst
	accept = "PetRenameAccept", -- the handler's bucket key
	rate = 1, -- requests a second that reach the name checks ...
	burst = 3, -- ... with this burst ("cooldown" beyond)
}

-- Reason codes (UiText.reason): the request is refused and nothing changes.
PetNameLogic.LONG = "name long"
PetNameLogic.INVALID = "name invalid"
PetNameLogic.BLANK = "name blank"

-- Code points that become a plain space: no-break, ogham, the en quad..hair spaces, narrow no-break,
-- medium mathematical and ideographic spaces.
local function isSpace(cp: number): boolean
	return cp == 0x20
		or cp == 0xA0
		or cp == 0x1680
		or (cp >= 0x2000 and cp <= 0x200A)
		or cp == 0x202F
		or cp == 0x205F
		or cp == 0x3000
end

-- Code points a name may not hold: C0 and C1 controls with DEL (newlines and tabs too), the soft
-- hyphen, the Arabic letter mark, Hangul fillers (blank-looking letters), zero-width characters and
-- direction marks, the line and paragraph separators, text-direction embeddings, overrides and
-- isolates, invisible operators, the byte-order mark, interlinear annotation and the object and
-- replacement characters, surrogates and anything past U+10FFFF.
local function isBanned(cp: number): boolean
	return cp < 0x20
		or (cp >= 0x7F and cp <= 0x9F)
		or cp == 0xAD
		or cp == 0x61C
		or cp == 0x115F
		or cp == 0x1160
		or cp == 0x3164
		or cp == 0xFFA0
		or (cp >= 0x200B and cp <= 0x200F)
		or (cp >= 0x2028 and cp <= 0x202E)
		or (cp >= 0x2060 and cp <= 0x206F)
		or cp == 0xFEFF
		or (cp >= 0xFFF9 and cp <= 0xFFFD)
		or (cp >= 0xD800 and cp <= 0xDFFF)
		or cp > 0x10FFFF
end

-- Combining marks (diacritics drawn on the previous letter).
local function isMark(cp: number): boolean
	return (cp >= 0x300 and cp <= 0x36F)
		or (cp >= 0x1AB0 and cp <= 0x1AFF)
		or (cp >= 0x1DC0 and cp <= 0x1DFF)
		or (cp >= 0x20D0 and cp <= 0x20FF)
		or (cp >= 0xFE20 and cp <= 0xFE2F)
end

-- The clean name for a requested one, or nil and a reason code. "" (the request "") clears the name.
function PetNameLogic.sanitize(raw: any): (string?, string?)
	if type(raw) ~= "string" then
		return nil, PetNameLogic.INVALID
	end
	if raw == "" then
		return "", nil
	end
	if #raw > PetNameLogic.MAX_BYTES then
		return nil, PetNameLogic.LONG
	end
	if utf8.len(raw) == nil then
		return nil, PetNameLogic.INVALID
	end
	local out: { number } = {}
	local pendingSpace = false
	local marks = 0
	local ok = true
	for _, cp in utf8.codes(raw) do
		if isBanned(cp) then
			ok = false
			break
		end
		if isSpace(cp) then
			pendingSpace = #out > 0 -- leading spaces are dropped; a run becomes one space
			marks = 0
			continue
		end
		if isMark(cp) then
			marks += 1
			if marks > PetNameLogic.MAX_MARKS then
				ok = false
				break
			end
		else
			marks = 0
		end
		if pendingSpace then
			table.insert(out, 0x20)
			pendingSpace = false
		end
		table.insert(out, cp)
	end
	if not ok then
		return nil, PetNameLogic.INVALID
	end
	if #out == 0 then
		return nil, PetNameLogic.BLANK
	end
	if #out > PetNameLogic.MAX_CHARS then
		return nil, PetNameLogic.LONG
	end
	return utf8.char(table.unpack(out)), nil
end

-- A stored nickname on load (Data/Migrate.sanitize): (the value to keep, whether it changed). A value
-- that is not a valid name any more is dropped, so the species name shows.
function PetNameLogic.repair(nk: any): (string?, boolean)
	if nk == nil then
		return nil, false
	end
	local clean = PetNameLogic.sanitize(nk)
	if clean == nil or clean == "" then
		return nil, true
	end
	return clean, clean ~= nk
end

-- The name a view shows: the filtered nickname, else the species name.
function PetNameLogic.title(nick: any, speciesName: string): string
	return if type(nick) == "string" and nick ~= "" then nick else speciesName
end

-- The Pets panel's heading: (the title, the species chip's text or nil). A nicknamed pet keeps its
-- species in view as a chip; a pet without one is titled by its species and needs no chip.
function PetNameLogic.heading(nick: any, speciesName: string): (string, string?)
	if type(nick) == "string" and nick ~= "" then
		return nick, speciesName
	end
	return speciesName, nil
end

-- The nickname an evolution result keeps: the first input in request order (the chosen pet first)
-- that has one; nil when none does.
function PetNameLogic.evolvedName(records: { any }): string?
	for _, rec in records do
		if type(rec) == "table" and type(rec.nk) == "string" and rec.nk ~= "" then
			return rec.nk
		end
	end
	return nil
end

-- A pet record as it moves to another owner (TRD-01 trade commit): a copy without the nickname.
function PetNameLogic.forTransfer(rec: { [string]: any }): { [string]: any }
	local copy = table.clone(rec)
	copy.nk = nil
	return copy
end

-- Attribute encoding: "slot=name;slot=name" with '%', ';' and '=' in a name written as %XX.
local function escape(s: string): string
	return (string.gsub(s, "[%%;=]", function(c: string): string
		return string.format("%%%02X", string.byte(c))
	end))
end

local function unescape(s: string): string
	return (
		string.gsub(s, "%%(%x%x)", function(h: string): string
			return string.char(tonumber(h, 16) :: number)
		end)
	)
end

local function isSlot(n: any): boolean
	return type(n) == "number" and n >= 1 and n <= Economy.MAX_SLOTS and math.floor(n) == n
end

-- The names of the pets on active slots 1..active (`exhibit`: slot key -> pet id, as the profile
-- keeps it) as one attribute string; `lookup(id)` gives a pet's filtered name or nil. Slots whose pet
-- has no name are left out.
function PetNameLogic.encodeShow(exhibit: { [string]: string }, active: number, lookup: (id: string) -> string?): string
	local parts = {}
	for slot = 1, math.min(active, Economy.MAX_SLOTS) do
		local id = exhibit[tostring(slot)]
		local name = if type(id) == "string" then lookup(id) else nil
		if type(name) == "string" and name ~= "" then
			table.insert(parts, `{slot}={escape(name)}`)
		end
	end
	return table.concat(parts, ";")
end

-- The attribute string back into slot -> name; malformed entries are skipped.
function PetNameLogic.decodeShow(text: any): { [number]: string }
	local out: { [number]: string } = {}
	if type(text) ~= "string" or text == "" then
		return out
	end
	for _, entry in string.split(text, ";") do
		local key, value = string.match(entry, "^(%d+)=(.+)$")
		local slot = tonumber(key)
		if slot and value and isSlot(slot) then
			out[slot] = unescape(value)
		end
	end
	return out
end

return PetNameLogic
