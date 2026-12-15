--!strict
-- Player-facing data derived from the read-only TradeSync view.
local Vouchers = require(script.Parent.Parent.Config.Vouchers)
local TradeLayout = require(script.Parent.TradeLayout)

local TradeView = {}

export type Stack = { key: string, count: number }

local function count(map: any, key: string): number
	local n = if type(map) == "table" then map[key] else nil
	return if type(n) == "number" and n >= 1 and n < math.huge and n % 1 == 0 then n else 0
end

function TradeView.stacks(map: any): { Stack }
	local rows = {}
	for _, item in Vouchers.list do
		local n = count(map, item.key)
		if n > 0 and not item.earnedOnly then
			table.insert(rows, { key = item.key, count = n })
		end
	end
	return rows
end

function TradeView.picker(available: any, offered: any): { string }
	local keys = {}
	for _, item in Vouchers.list do
		if not item.earnedOnly and (count(available, item.key) > 0 or count(offered, item.key) > 0) then
			table.insert(keys, item.key)
		end
	end
	return keys
end

function TradeView.size(pets: { any }, offered: any): number
	return #pets + #TradeView.stacks(offered)
end

function TradeView.voucherChanged(before: any, after: any): boolean
	for _, item in Vouchers.list do
		if not item.earnedOnly and count(before, item.key) ~= count(after, item.key) then
			return true
		end
	end
	return false
end

function TradeView.step(
	key: string,
	delta: number,
	pets: { any },
	offered: { [string]: number },
	available: any
): ({ [string]: number }?, string?)
	local item = Vouchers.byKey[key]
	if not item or item.earnedOnly or (delta ~= -1 and delta ~= 1) then
		return nil, nil
	end
	local current = count(offered, key)
	local nextCount = current + delta
	if delta == 1 then
		if current == 0 and TradeView.size(pets, offered) >= TradeLayout.CELLS then
			return nil, "offer full"
		elseif count(available, key) == 0 or nextCount > Vouchers.TRADE_MAX then
			return nil, nil
		end
	elseif nextCount < 0 then
		return nil, nil
	end
	local nextOffer = table.clone(offered)
	if nextCount > 0 then
		nextOffer[key] = nextCount
	else
		nextOffer[key] = nil
	end
	return nextOffer, nil
end

function TradeView.gift(pets: { any }, offered: any, incomingPets: { any }, incoming: any): boolean
	return TradeView.size(pets, offered) > 0 and TradeView.size(incomingPets, incoming) == 0
end

function TradeView.describe(key: string, units: number): string
	local item = Vouchers.byKey[key]
	if not item then
		return ""
	end
	local each = if units > 1 then " each" else ""
	local effect = item.effect
	if item.kind == "boost" then
		local benefit = if item.field == "heatUntil" then "thaw speed x2" else "exhibit income x2"
		effect = `{benefit} for {item.minutes or 0} min{each}`
	elseif item.kind == "festival" then
		effect = `Coins x2 for everyone in this server for {item.minutes or 0} min{each}`
	end
	return `{item.name} ×{units}: {effect}`
end

function TradeView.note(notes: any, key: string): string?
	local line = if type(notes) == "table" then notes[key] else nil
	return if type(line) == "string" and line ~= "" then line else nil
end

function TradeView.history(map: any): { string }
	local lines = {}
	for _, stack in TradeView.stacks(map) do
		table.insert(lines, `{Vouchers.byKey[stack.key].name} ×{stack.count}`)
	end
	-- A version 2 journal can recover units from a newer registry. Keep those units in history.
	if type(map) == "table" then
		local unknown: { string } = {}
		for key in map do
			if type(key) == "string" and not Vouchers.byKey[key] and count(map, key) > 0 then
				table.insert(unknown, key)
			end
		end
		table.sort(unknown)
		for _, key in unknown do
			table.insert(lines, `Unknown voucher ×{count(map, key)}`)
		end
	end
	return lines
end

return TradeView
