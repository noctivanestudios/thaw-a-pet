--!strict
-- Offline ANL-02 experiment. Deliberately outside both runtime data layers.
-- Old servers must reject this envelope. Do not write it to a shared store.
local Data = game:GetService("ServerScriptService").Server.Data
local Http = game:GetService("HttpService")
local Trade = require(Data.TradeJournal)
local Journal = require(Data.JournalLogic)
local Provenance = require(Data.PetProvenance)
local Candidate = {}

local FORMAT = "trade-test-1"
local LIMIT = 4096
local CARD = { "id", "sp", "sz", "va", "stars", "sk", "zn", "src", "ot", "ra", "inc", "pv" }
local ORIGIN = { "o", "t", "z", "s", "h", "tr", "p", "a", "k" }
local TEXT: { [string]: boolean } = {
	sp = true,
	va = true,
	zn = true,
	src = true,
	ra = true,
	o = true,
	z = true,
	s = true,
	a = true,
	k = true,
}

local function array(t: any, maximum: number)
	assert(type(t) == "table" and #t <= maximum, "array limit")
	local count = 0
	for k in t do
		assert(type(k) == "number" and k % 1 == 0 and k >= 1 and k <= #t, "array key")
		count += 1
	end
	assert(count == #t, "sparse array")
end

-- Canonical provenance refs consist of a tag, 21 full base64 digits and
-- a final two-bit digit. Store the tag in the unused bits of that digit.
-- Legacy strings and dictionary references retain their original slots.
local tags = "~!@#$%^&"
local digits = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdef"
local function joinRefs(refs: { any }): any
	if #refs == 0 then
		return refs
	end
	local packed = ""
	for _, id in refs do
		if type(id) ~= "string" or #id ~= 23 then
			return refs
		end
		local tag = string.find(tags, string.sub(id, 1, 1), 1, true)
		local tail = string.find("ABCD", string.sub(id, 23), 1, true)
		if not tag or not tail or not string.match(id, "^.[%w_%-]+$") then
			return refs
		end
		local index = 4 * (tag - 1) + tail
		packed ..= string.sub(id, 2, 22) .. string.sub(digits, index, index)
	end
	return packed
end

local function splitRefs(packed: string): { string }
	assert(#packed > 0 and #packed % 22 == 0 and #packed <= 132, "ref count")
	local refs = {}
	for i = 1, #packed, 22 do
		local last = string.sub(packed, i + 21, i + 21)
		local n = assert(string.find(digits, last, 1, true), "ref tag") - 1
		local tag, tail = math.floor(n / 4) + 1, n % 4 + 1
		local id = string.sub(tags, tag, tag) .. string.sub(packed, i, i + 20) .. string.sub(digits, tail, tail)
		assert(string.match(id, "^.[%w_%-]+$"), "ref digits")
		table.insert(refs, id)
	end
	return refs
end

local function petId(value: any, writing: boolean): any
	if writing and type(value) == "string" and #value == 36 then
		-- Use the existing canonical UUID conversion. A singleton array
		-- distinguishes this encoding from a literal legacy pet identifier.
		local code = Provenance.origin("evolve", 0, nil, nil, { value }).p[1]
		if #code == 23 and Provenance.expand(code) == value then
			return { code }
		end
	elseif not writing and type(value) == "table" then
		array(value, 1)
		local id = Provenance.expand(value[1])
		assert(#id == 36, "packed pet id")
		return id
	end
	return value
end

-- One schema for both directions. False means an absent field. No field in
-- the card or origin schema is a boolean. Numbers are never tokenized.
local function transform(ledger: any, writing: boolean, text: (any) -> any): any
	local function row(input: any, fields: { string }): any
		assert(type(input) == "table", "row")
		if writing then
			for key in input do
				assert(type(key) == "string" and table.find(fields, key), "unknown field")
			end
		else
			array(input, #fields)
		end
		local out: any = {}
		for i, key in fields do
			local value = input[if writing then key else i]
			if writing then
				assert(value ~= false, "reserved placeholder")
			end
			if value == nil or value == false then
				if writing then
					out[i] = false
				end
				continue
			end
			if key == "pv" then
				value = row(value, ORIGIN)
			elseif key == "tr" or key == "p" then
				if not writing and type(value) == "string" then
					value = splitRefs(value)
				end
				array(value, if key == "tr" then 6 else 4)
				local refs = {}
				for _, id in value do
					table.insert(refs, text(id))
				end
				value = if writing then joinRefs(refs) else refs
			elseif key == "id" then
				value = if writing then petId(text(value), true) else text(petId(value, false))
			elseif TEXT[key] then
				value = text(value)
			else
				assert(type(value) == "number" and math.abs(value) < math.huge, "number")
				if key == "ot" or key == "t" then
					local offset = if writing then -ledger.at else ledger.at
					assert(value % 1 == 0 and (value + offset) - offset == value, "inexact timestamp")
					value += offset
				end
			end
			out[if writing then i else key] = value
		end
		if writing then
			while out[#out] == false do
				table.remove(out)
			end
		end
		return out
	end
	-- The format is exclusively for committed decisions. Aborted records
	-- stay in their original short form.
	assert(type(ledger) == "table" and ledger.state == (if writing then "committed" else nil), "committed only")
	assert(type(ledger.at) == "number" and ledger.at % 1 == 0, "decision timestamp")
	local result: any = table.clone(ledger)
	result.state = if writing then nil else "committed"
	if ledger.m then
		result.m = table.clone(ledger.m)
	end
	for _, side in { "a", "b" } do
		local original = ledger[side]
		array(original.give, 6)
		local copy = table.clone(original)
		if original.vg then
			copy.vg = table.clone(original.vg)
		end
		copy.give = {}
		for _, card in original.give do
			table.insert(copy.give, row(card, CARD))
		end
		result[side] = copy
	end
	return result
end

local function same(a: any, b: any): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not same(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

-- Tokenize repeated strings only. Preflight the serialized result to reject
-- any loss of fields or precision before returning a candidate envelope.
function Candidate.encode(ledger: any): (any?, string?, number?)
	if not Trade.isLedger(ledger) or ledger.state ~= "committed" then
		return nil, "unsupported ledger", nil
	end
	local ok, value = pcall(function(): any
		local counts: { [string]: number } = {}
		transform(ledger, true, function(s: any)
			assert(type(s) == "string" and utf8.len(s) ~= nil, "string")
			counts[s] = (counts[s] or 0) + 1
			return s
		end)
		local ids: { [string]: number } = {}
		local dictionary: { string } = {}
		local payload = transform(ledger, true, function(s: string): any
			if counts[s] == 1 or #s < 4 then
				return s
			end
			if not ids[s] then
				table.insert(dictionary, s)
				ids[s] = #dictionary
			end
			return ids[s]
		end)
		return { format = FORMAT, payload = payload, dict = dictionary }
	end)
	if not ok then
		return nil, "unsupported fields", nil
	end
	local serialized, json = pcall(function()
		return Http:JSONEncode(value)
	end)
	if not serialized then
		return nil, "unsupported JSON", nil
	end
	local bytes = #json
	if bytes >= LIMIT then
		return nil, "over budget", bytes
	end
	local decoded, envelope = pcall(function()
		return Http:JSONDecode(json)
	end)
	if not decoded or not same(ledger, (Candidate.decode(envelope))) then
		return nil, "lossy roundtrip", bytes
	end
	return envelope, nil, bytes
end

function Candidate.decode(value: any): (any?, string?)
	if type(value) == "table" and value.format == nil and Trade.isLedger(value) then
		return value, nil
	end
	if type(value) ~= "table" or value.format ~= FORMAT or Journal.size(value) >= LIMIT then
		return nil, "unsupported envelope"
	end
	local ok, ledger = pcall(function(): any
		array(value.dict, 128)
		for _, s in value.dict do
			assert(type(s) == "string" and utf8.len(s) ~= nil, "dictionary value")
		end
		return transform(value.payload, false, function(ref: any): string
			if type(ref) == "string" then
				return ref
			end
			assert(type(ref) == "number" and ref % 1 == 0 and ref > 0 and ref <= #value.dict, "dictionary index")
			return value.dict[ref]
		end)
	end)
	if not ok or not Trade.isLedger(ledger) then
		return nil, "invalid ledger"
	end
	return ledger, nil
end

return Candidate
