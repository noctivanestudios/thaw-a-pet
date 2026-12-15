--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Hub pens probe (spec rev 142, owner 2026-12-08: "the side pen slightly overlaps the free space of the
-- central one"). For every pen: its plate (kerb, fences, lanterns, flag: everything of the pen on the
-- ground) and its apron (the free ground in front of its floor) as world rects from HubLayout, the free
-- distance on each side along its row (to the nearest other pen's plate or apron in the band beside it,
-- over the depth of its plate and apron; negative = the other reaches over this pen's width there; the
-- same rule as tests/HubPens.spec), and every overlap between two pens' plates and aprons.
--
--   lune run tools/sim/hub_pens_probe.luau

local env = require("./lune_env")

local HubLayout = env.require(env.game:GetService("ReplicatedStorage").Shared.HubLayout)

local N = HubLayout.BASE_COUNT

local function fmt(n: number): string
	return string.format("%.2f", n)
end

local function alongX(i: number): boolean
	return math.abs(HubLayout.base(i).cframe.LookVector.Z) > 0.5
end
local function across(i, r)
	if alongX(i) then
		return r.minX, r.maxX
	end
	return r.minZ, r.maxZ
end
local function deep(i, r)
	if alongX(i) then
		return r.minZ, r.maxZ
	end
	return r.minX, r.maxX
end

local function clearance(i: number, s: number): number
	local p, a = HubLayout.plate(i), HubLayout.apron(i)
	local pd0, pd1 = deep(i, p)
	local ad0, ad1 = deep(i, a)
	local lo, hi = math.min(pd0, ad0), math.max(pd1, ad1)
	local e0, e1 = across(i, p)
	local best = math.huge
	for j = 1, N do
		if j ~= i then
			for _, r in { HubLayout.plate(j), HubLayout.apron(j) } do
				local d0, d1 = deep(i, r)
				if d1 > lo + 1e-6 and d0 < hi - 1e-6 then
					local r0, r1 = across(i, r)
					if r1 > e0 + 1e-6 and r0 < e1 - 1e-6 then
						best = math.min(best, -(math.min(r1, e1) - math.max(r0, e0)))
					elseif s > 0 and r0 >= e1 - 1e-6 then
						best = math.min(best, r0 - e1)
					elseif s < 0 and r1 <= e0 + 1e-6 then
						best = math.min(best, e0 - r1)
					end
				end
			end
		end
	end
	return best
end

print("pen | centre | faces | plate X | plate Z | apron X | apron Z | side - | side +")
for i = 1, N do
	local cf = HubLayout.base(i).cframe
	local p, a = HubLayout.plate(i), HubLayout.apron(i)
	local look = cf.LookVector
	local names = if alongX(i) then { "W", "E" } else { "N", "S" }
	local function side(k: number, s: number): string
		local c = clearance(i, s)
		return if c == math.huge then `{names[k]} open` else `{names[k]} {fmt(c)}`
	end
	local face = if look.X > 0.5 then "+X" elseif look.X < -0.5 then "-X" elseif look.Z < -0.5 then "-Z" else "+Z"
	print(
		`{i} | ({cf.Position.X}, {cf.Position.Z}) | {face} | {fmt(p.minX)}..{fmt(p.maxX)} | {fmt(p.minZ)}..{fmt(p.maxZ)} | {fmt(
			a.minX
		)}..{fmt(a.maxX)} | {fmt(a.minZ)}..{fmt(a.maxZ)} | {side(1, -1)} | {side(2, 1)}`
	)
end

local function overlap(a, b): (number, number)
	return math.min(a.maxX, b.maxX) - math.max(a.minX, b.minX), math.min(a.maxZ, b.maxZ) - math.max(a.minZ, b.minZ)
end

print("overlaps (pen A part x pen B part: X x Z studs)")
local count = 0
local function check(i: number, what: string, a, j: number, whatB: string, b)
	local ox, oz = overlap(a, b)
	if ox > 1e-6 and oz > 1e-6 then
		count += 1
		print(`  pen {i} {what} x pen {j} {whatB}: {fmt(ox)} x {fmt(oz)}`)
	end
end
for i = 1, N do
	for j = 1, N do
		if j > i then
			check(i, "plate", HubLayout.plate(i), j, "plate", HubLayout.plate(j))
			check(i, "apron", HubLayout.apron(i), j, "apron", HubLayout.apron(j))
		end
		if j ~= i then
			check(i, "plate", HubLayout.plate(i), j, "apron", HubLayout.apron(j))
		end
	end
end
print(`overlaps: {count}`)
