--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Pet animation audit (owner 2026-12-05). Every species x every state the game draws it in
-- (tests/PetAnimAudit.STATES) x the client's update rates (60 and 30 FPS, the 10 Hz tier) through the
-- real rig and pose code, measured by tests/PetAnimAudit; plus the rig checks (group kinds, mirrored
-- pairs, tail axes). Writes the numbers as JSON, the species x state table as markdown and a pose dump
-- (frames across the cycle of the main states) for tools/pet-audit/anim_render.py. From the repository
-- root:
--
--   lune run tools/pet-audit/anim_audit.luau <out-dir> [tag] [ids]
--   lune run tools/pet-audit/anim_audit.luau <out-dir> before "" src/shared/Logic/PetRig.luau=old/PetRig.luau
--
-- [tag] names the files (audit-<tag>.json, table-<tag>.md, poses-<tag>.json; default "now"); [ids] a
-- comma list of species (default: all); further `module=file` arguments load that module from another
-- file (the before / after comparison).

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local env = require("../sim/lune_env")

for _, k in { "Instance", "Enum", "ColorSequence", "ColorSequenceKeypoint", "NumberSequence", "NumberSequenceKeypoint", "NumberRange" } do
	env.globals[k] = roblox[k]
end

local args = process.args
local outDir = args[1]
assert(outDir, "usage: lune run tools/pet-audit/anim_audit.luau <out-dir> [tag] [ids] [module=file ...]")
local tag = if args[2] and args[2] ~= "" then args[2] else "now"
local only = nil
if args[3] and args[3] ~= "" then
	only = {}
	for id in string.gmatch(args[3], "[^,]+") do
		only[id] = true
	end
end
for i = 4, #args do
	local from, to = string.match(args[i], "^(.-)=(.+)$")
	if from then
		env.overrides[from] = to
	end
end
fs.writeDir(outDir)

local Shared = env.game:GetService("ReplicatedStorage").Shared
local Tests = env.game:GetService("ServerStorage").Tests
local Pets = env.require(Shared.Config.Pets)
local PetAnim = env.require(Shared.Logic.PetAnim)
local Audit = env.require(Tests.PetAnimAudit)

local RATES = Audit.RATES
local POSE_FRAMES = 5

local function r3(x: number): number
	return math.floor(x * 1000 + 0.5) / 1000
end

-- the times (from the state's start) to keep for the contact sheets: POSE_FRAMES across one cycle of
-- the main motion after the blends settle; the happy reaction across its second
local function poseTimes(pet, state): { number }
	local out = {}
	local happyAt = nil
	local t = 0
	for _, seg in state.segments do
		if seg.react and not happyAt then
			happyAt = t
		end
		t += seg.secs
	end
	if happyAt then
		for k = 0, POSE_FRAMES - 1 do
			table.insert(out, happyAt + PetAnim.HAPPY_TIME * (k + 0.5) / POSE_FRAMES)
		end
		return out
	end
	local speed = state.segments[#state.segments].speed
	local fam = pet.family
	local f
	if speed >= PetAnim.IDLE_SPEED and state.ctx ~= "view" and state.ctx ~= "exhibit" then
		f = PetAnim.rate(fam, speed, pet.rig.length * pet.height * (state.scale or 1))
	else
		f = 1 / 3 -- an idle: spread over 3 s
	end
	local period = 1 / f
	local start = math.max(state.from, t - period - 0.05)
	for k = 0, POSE_FRAMES - 1 do
		table.insert(out, start + period * k / POSE_FRAMES)
	end
	return out
end

local list = {}
for _, sp in Pets.list do
	if not only or only[sp.id] then
		table.insert(list, sp)
	end
end

local report = { tag = tag, limits = Audit.LIMITS, rates = RATES, states = {}, species = {} }
for _, s in Audit.STATES do
	table.insert(report.states, { id = s.id, label = s.label, ctx = s.ctx, scale = s.scale or 1 })
end
local poses = { tag = tag, frames = POSE_FRAMES, species = {} }
local t0 = os.clock()
for n, sp in list do
	local pet = Audit.pet(sp)
	local rig = pet.rig
	local entry = {
		id = sp.id,
		name = sp.name,
		plan = sp.plan,
		family = pet.family,
		parts = #rig.parts,
		groups = {},
		kinds = Audit.kinds(pet),
		pairs = Audit.pairIssues(pet),
		pierce = Audit.pierce(pet),
		states = {},
	}
	for _, g in rig.groups do
		local names = {}
		for _, i in g.parts do
			table.insert(names, rig.parts[i].name)
		end
		table.insert(entry.groups, {
			id = g.id,
			kind = g.kind,
			parent = if g.parent > 0 then rig.groups[g.parent].id else "",
			rank = g.rank,
			side = g.side,
			lo = r3(g.lo),
			hi = r3(g.hi),
			axis = { r3(g.axis.X), r3(g.axis.Y), r3(g.axis.Z) },
			pivot = { r3(g.pivot.X), r3(g.pivot.Y), r3(g.pivot.Z) },
			parts = names,
		})
	end
	local preps = {}
	local poseEntry = { parts = {}, states = {} }
	for i, p in rig.parts do
		poseEntry.parts[i] = p.name
	end
	for _, state in Audit.STATES do
		local scale = state.scale or 1
		local P = preps[scale]
		if not P then
			P = Audit.prepare(pet, scale)
			preps[scale] = P
		end
		local per = {}
		for _, fps in RATES do
			if state.id == "low" and fps ~= 60 then
				continue
			end
			local record = nil
			local frames = nil
			if fps == 60 and scale == 1 and state.main then
				local want = poseTimes(pet, state)
				local k = 1
				frames = { times = {}, cf = {}, size = {} }
				record = function(rt, t)
					if k <= #want and t >= want[k] - 1e-6 then
						local cfs, sizes = {}, {}
						for i = 1, #rig.parts do
							local comps = { rt.pose[i]:GetComponents() }
							for c = 1, 12 do
								comps[c] = math.floor(comps[c] * 1e5 + 0.5) / 1e5
							end
							cfs[i] = comps
							local sz = if rt.squashing then rt.outSize[i] else rt.size[i]
							sizes[i] = { r3(sz.X), r3(sz.Y), r3(sz.Z) }
						end
						table.insert(frames.times, r3(t))
						table.insert(frames.cf, cfs)
						table.insert(frames.size, sizes)
						k += 1
					end
				end
			end
			local res = Audit.run(pet, state, fps, {
				geometry = fps == 60,
				shapes = fps == 60,
				every = 1,
				record = record,
			}, P)
			local defects = Audit.defects(res)
			if fps == 60 then
				for _, d in Audit.motionIssues(pet, res) do
					table.insert(defects, d)
				end
			end
			per[tostring(fps)] = {
				frames = res.frames,
				nan = res.nan,
				flyoff = r3(res.flyoff),
				sink = r3(res.sink),
				float = r3(res.float),
				detach = r3(res.detach),
				detachGroup = res.detachGroup,
				tear = r3(res.tear),
				tearPart = res.tearPart,
				cross = r3(res.cross),
				crossPair = res.crossPair,
				tangle = r3(res.tangle),
				tanglePair = res.tanglePair,
				pops = res.pops,
				pop = r3(res.pop),
				popPart = res.popPart,
				popAt = r3(res.popAt),
				stepMax = r3(res.stepMax),
				alias = r3(res.alias),
				defects = defects,
			}
			if frames then
				poseEntry.states[state.id] = frames
			end
		end
		entry.states[state.id] = per
	end
	table.insert(report.species, entry)
	poses.species[sp.id] = poseEntry
	if n % 10 == 0 then
		print(`[anim-audit] {n}/{#list} {sp.id} {math.floor(os.clock() - t0)} s`)
	end
end

fs.writeFile(`{outDir}/audit-{tag}.json`, serde.encode("json", report, false))
fs.writeFile(`{outDir}/poses-{tag}.json`, serde.encode("json", poses, false))

-- markdown table: one row per species, one cell per state (worst rate first), "ok" when clean
local lines = {}
local head = { "species", "family" }
for _, s in Audit.STATES do
	table.insert(head, s.id)
end
table.insert(head, "rig")
table.insert(lines, "| " .. table.concat(head, " | ") .. " |")
local sep = {}
for _ = 1, #head do
	table.insert(sep, "---")
end
table.insert(lines, "|" .. table.concat(sep, "|") .. "|")
local counts = {}
local speciesWith = {}
local function note(code: string, id: string)
	counts[code] = (counts[code] or 0) + 1
	speciesWith[code] = speciesWith[code] or {}
	speciesWith[code][id] = true
end
for _, e in report.species do
	local row = { e.id, e.family }
	for _, s in Audit.STATES do
		local per = e.states[s.id]
		local cells = {}
		local seen = {}
		for _, fps in RATES do
			local r = per[tostring(fps)]
			if r then
				for _, d in r.defects do
					local key = d.code
					if not seen[key] then
						seen[key] = true
						local v = if d.code == "nan" then tostring(d.value) else tostring(r3(d.value))
						table.insert(cells, `{d.code} {v}{if fps ~= 60 then "@" .. fps else ""}`)
						note(d.code, e.id)
					end
				end
			end
		end
		table.insert(row, if #cells == 0 then "ok" else table.concat(cells, ", "))
	end
	local rigCells = {}
	if #e.kinds > 0 then
		table.insert(rigCells, `kinds {#e.kinds}`)
		note("kinds", e.id)
	end
	if #e.pierce > 0 then
		table.insert(rigCells, `pierce {e.pierce[1].part} {r3(e.pierce[1].value)}`)
		note("rest-pierce", e.id)
	end
	if #e.pairs > 0 then
		table.insert(rigCells, `pairs {#e.pairs}`)
		note("pairs", e.id)
	end
	table.insert(row, if #rigCells == 0 then "ok" else table.concat(rigCells, ", "))
	table.insert(lines, "| " .. table.concat(row, " | ") .. " |")
end
table.insert(lines, "")
table.insert(lines, "Defect classes (cells, species):")
local codes = {}
for c in counts do
	table.insert(codes, c)
end
table.sort(codes)
for _, c in codes do
	local ids = {}
	for id in speciesWith[c] do
		table.insert(ids, id)
	end
	table.sort(ids)
	table.insert(lines, `- {c}: {counts[c]} cells, {#ids} species ({table.concat(ids, ", ")})`)
end
fs.writeFile(`{outDir}/table-{tag}.md`, table.concat(lines, "\n") .. "\n")
print(`[anim-audit] {#list} species x {#Audit.STATES} states in {math.floor(os.clock() - t0)} s -> {outDir}`)
for _, c in codes do
	local n = 0
	for _ in speciesWith[c] do
		n += 1
	end
	print(`[anim-audit] {c}: {counts[c]} cells, {n} species`)
end
