--!strict
-- Server-only. The origin lives on the pet, the parties live only in the trade ledger.
local Provenance = {}
local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

-- Store canonical UUIDs as 22 URL-safe digits. Keep case for ledger key lookups.
local function pack(id: string): string
	local suffix = string.match(id, "%-R([123])$")
	if suffix and #id == 39 then
		local stem = pack(string.sub(id, 1, 36))
		if #stem ~= 23 then
			return id
		end
		local n = tonumber(suffix) :: number
		local tags = if string.sub(stem, 1, 1) == "~" then "@#$" else "%^&"
		return string.sub(tags, n, n) .. string.sub(stem, 2)
	end
	if
		#id ~= 36
		or not string.match(id, "^%x%x%x%x%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x%x%x%x%-%x+$")
		or (id ~= string.lower(id) and id ~= string.upper(id))
	then
		return id
	end
	local hex = string.gsub(id, "%-", "")
	local out = if string.lower(id) == id then "~" else "!"
	local acc, bits = 0, 0
	for i = 1, 32 do
		acc = acc * 16 + (tonumber(string.sub(hex, i, i), 16) :: number)
		bits += 4
		if bits >= 6 then
			bits -= 6
			local digit = math.floor(acc / 2 ^ bits) + 1
			out ..= string.sub(alphabet, digit, digit)
			acc %= 2 ^ bits
		end
	end
	return out .. string.sub(alphabet, acc + 1, acc + 1)
end

function Provenance.expand(id: string): string
	local tag = string.sub(id, 1, 1)
	local slot = string.find("@#$%^&", tag, 1, true)
	if slot and #id == 23 then
		return Provenance.expand((if slot <= 3 then "~" else "!") .. string.sub(id, 2))
			.. "-R"
			.. tostring((slot - 1) % 3 + 1)
	end
	if #id ~= 23 or not string.match(id, "^[~!][%w_%-]+$") then
		return id
	end
	local acc, bits = 0, 0
	local out = ""
	for i = 2, 23 do
		local digit = string.find(alphabet, string.sub(id, i, i), 1, true) :: number
		local width = if i == 23 then 2 else 6
		if digit > 2 ^ width then
			return id
		end
		acc = acc * 2 ^ width + digit - 1
		bits += width
		while bits >= 4 do
			bits -= 4
			if #out == 8 or #out == 13 or #out == 18 or #out == 23 then
				out ..= "-"
			end
			out ..= string.format("%x", math.floor(acc / 2 ^ bits))
			acc %= 2 ^ bits
		end
	end
	return if string.sub(id, 1, 1) == "!" then string.upper(out) else out
end

function Provenance.origin(
	src: string,
	at: number,
	zone: string?,
	job: string?,
	parents: { string }?,
	audit: string?
): any
	local pv: any =
		{ o = src, t = at, z = zone, s = if job and #job > 0 then string.sub(job, 1, 8) else "studio", h = 0, tr = {} }
	if src == "admin" then
		pv.a = audit
	end
	if src == "evolve" and parents then
		local ids = {}
		for i = 1, math.min(4, #parents) do
			table.insert(ids, pack(parents[i]))
		end
		pv.p = ids
	end
	return pv
end

local function ids(value: any, cap: number): boolean
	if value == nil then
		return true
	end
	if type(value) ~= "table" or #value > cap then
		return false
	end
	for i, id in value do
		if type(i) ~= "number" or i % 1 ~= 0 or i < 1 or i > #value or type(id) ~= "string" or #id == 0 or #id > 48 then
			return false
		end
	end
	return true
end

function Provenance.valid(pv: any): boolean
	if pv == nil then
		return true
	end
	if
		type(pv) ~= "table"
		or type(pv.o) ~= "string"
		or #pv.o > 16
		or type(pv.t) ~= "number"
		or pv.t % 1 ~= 0
		or pv.t < 0
	then
		return false
	end
	if pv.h ~= nil and (type(pv.h) ~= "number" or pv.h % 1 ~= 0 or pv.h < 0 or pv.h > 1e9) then
		return false
	end
	local limits: { [string]: number } = { s = 8, z = 48, a = 48, k = 48 }
	for key, limit in limits do
		if pv[key] ~= nil and (type(pv[key]) ~= "string" or #pv[key] > limit) then
			return false
		end
	end
	return ids(pv.p, 4) and ids(pv.tr, 6) and (pv.h or 0) >= (if pv.tr then #pv.tr else 0)
end

function Provenance.get(rec: any): any
	if type(rec.pv) == "table" and type(rec.pv.o) == "string" then
		return rec.pv
	end
	local stamp = rec.ot or rec.at
	return { o = "legacy", t = if type(stamp) == "number" and stamp >= 0 and stamp % 1 == 0 then stamp else 0 }
end

function Provenance.hop(rec: any, tradeId: string): any
	local pv: any = table.clone(Provenance.get(rec))
	local tr: { string } = if type(pv.tr) == "table" then table.clone(pv.tr) else {}
	local packed = pack(tradeId)
	if tr[#tr] ~= packed then
		pv.h = (pv.h or 0) + 1
		table.insert(tr, packed)
		if #tr > 6 then
			table.remove(tr, 1)
		end
	end
	pv.tr = tr
	return pv
end

function Provenance.public(rec: any): any
	if not rec then
		return nil
	end
	local copy: any = table.clone(rec)
	copy.pv = nil
	copy.fz = if rec.fz then true else nil
	return copy
end

function Provenance.publicPets(pets: any): any
	local result = {}
	for id, rec in pets do
		result[id] = Provenance.public(rec)
	end
	return result
end

return Provenance
