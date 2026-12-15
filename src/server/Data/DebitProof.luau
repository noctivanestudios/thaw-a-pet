--!strict
-- Match a staff debit against its applied audit before authorizing a restoration.
-- These reads can yield. Callers recheck the approval before changing any balance.
local Audit = require(script.Parent.AdminAudit)
local Gate = require(script.Parent.AdminGate)
local Proof = {}

local function units(row: any, sku: string): number?
	if type(row) ~= "table" or row.sku ~= sku or row.origin ~= "paid" then
		return nil
	end
	local n = row.units
	return if type(n) == "number" and n >= 0 and n < 2 ^ 53 and n % 1 == 0 then n else nil
end

function Proof.read(port: any, channel: string, target: number, c: any): any
	if
		type(c) ~= "table"
		or c.s ~= "item.debit"
		or type(c.r) ~= "string"
		or c.r == ""
		or type(c.sku) ~= "string"
		or type(c.n) ~= "number"
		or c.n % 1 ~= 0
		or c.n <= 0
		or c.n > 1000
		or type(c.t) ~= "number"
		or c.t % 1 ~= 0
		or c.t < 0
	then
		return nil
	end
	local ok, log = Audit.read(port, target)
	if not ok then
		return nil
	end
	local proof: any = nil
	for _, row in log do
		if type(row) ~= "table" or row.id ~= c.r or row.phase ~= "applied" then
			continue
		end
		local act = row.act
		local before, after = units(row.before, c.sku), units(row.after, c.sku)
		if
			proof
			or row.target ~= target
			or row.ch ~= channel
			or row.at ~= c.t
			or not Gate.userId(row.by)
			or type(act) ~= "table"
			or act.k ~= "item"
			or act.origin ~= "paid"
			or act.sku ~= c.sku
			or act.delta ~= -c.n
			or not before
			or not after
			or before - after ~= c.n
		then
			return nil
		end
		proof = { id = row.id, at = row.at, by = row.by, sku = c.sku, n = c.n, before = before, after = after }
	end
	return proof
end

function Proof.operation(p: any): any
	return { k = "itemRestore", sku = p.sku, origin = "paid", n = p.n }
end

local function same(a: any, b: any): boolean
	if type(a) ~= "table" then
		return false
	end
	for k, v in a do
		if v ~= b[k] then
			return false
		end
	end
	for k, v in b do
		if v ~= a[k] then
			return false
		end
	end
	return true
end

function Proof.matches(port: any, channel: string, target: number, c: any): boolean
	local p = Proof.read(port, channel, target, c)
	-- Legacy confirmations have no snapshot. They still require the original
	-- audit and exactly the paid restoration derived from it.
	if not p or (c.debitProof ~= nil and not same(c.debitProof, p)) or type(c.ops) ~= "table" then
		return false
	end
	for key in c.ops do
		if key ~= 1 then
			return false
		end
	end
	return same(c.ops[1], Proof.operation(p))
end

return Proof
