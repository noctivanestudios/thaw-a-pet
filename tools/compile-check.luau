--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Compiles every Luau file with the Luau compiler (Lune's luau.compile, optimisation levels 1 and 2) and
-- fails on any compile error. StyLua, selene and luau-lsp only parse and type-check: a module past a
-- compiler limit (200 locals or upvalues in one function, 255 registers) passes them all and still fails
-- to load in Roblox (2026-12-08: CollectionController's main chunk held over 200 locals; the client loads
-- its controllers in one loop, so Studio had no HUD and no weather). It also warns when a file's main
-- chunk has fewer than HEADROOM locals free, before the limit is hit. Run by tools/rbx-check.mjs.
--
--   lune run tools/compile-check.luau [--headroom N] [paths...]   (default paths: src world tests)
--
-- Prints "ERROR <path> (O<level>): <message>" and "WARN <path>: ..." lines, then one summary line;
-- exits 1 on any compile error (warnings do not fail).

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local LEVELS = { 1, 2 } -- Studio builds and live builds (level 2 inlines, which can add locals to a caller)
local LIMIT = 200 -- Luau's locals per function

local headroom = 40
local roots = {}
local i = 1
while i <= #process.args do
	local a = process.args[i]
	if a == "--headroom" then
		headroom = tonumber(process.args[i + 1]) or headroom
		i += 2
	else
		table.insert(roots, (string.gsub(a, "\\", "/")))
		i += 1
	end
end
if #roots == 0 then
	for _, d in { "src", "world", "tests" } do
		if fs.isDir(d) then
			table.insert(roots, d)
		end
	end
end

local files = {}
local function collect(p: string)
	if fs.isDir(p) then
		local names = fs.readDir(p)
		table.sort(names)
		for _, n in names do
			collect(p .. "/" .. n)
		end
	elseif fs.isFile(p) and string.match(p, "%.luau?$") then
		table.insert(files, p)
	end
end
for _, r in roots do
	collect(r)
end

local function compiles(src: string): (boolean, string?, number?)
	for _, level in LEVELS do
		local ok, err = pcall(luau.compile, src, { optimizationLevel = level })
		if not ok then
			return false, tostring(err), level
		end
	end
	return true, nil, nil
end

-- n extra locals at the top of the main chunk, live to its end; a call's results, so the compiler cannot
-- fold them away as constants
local function pad(n: number): string
	if n <= 0 then
		return ""
	end
	local names = table.create(n)
	for k = 1, n do
		names[k] = "__headroom" .. k
	end
	return "local " .. table.concat(names, ", ") .. " = math.random()\n"
end

local errors, warnings = 0, 0
for _, path in files do
	local src = fs.readFile(path)
	local ok, err, level = compiles(src)
	if not ok then
		errors += 1
		local message = string.match(err :: string, "^[^\n]*") -- the rest is Lune's traceback
		print(`ERROR {path} (O{level}): {message}`)
	elseif headroom > 0 and not compiles(pad(headroom) .. src) then
		local lo, hi = 0, headroom - 1 -- how many locals the main chunk still has free
		while lo < hi do
			local mid = (lo + hi + 1) // 2
			if compiles(pad(mid) .. src) then
				lo = mid
			else
				hi = mid - 1
			end
		end
		warnings += 1
		print(`WARN {path}: main chunk has {lo} of {LIMIT} locals free (keep {headroom}+: group module state in tables)`)
	end
end
print(`compile: {#files} file(s), {errors} error(s), {warnings} warning(s)`)
process.exit(if errors == 0 then 0 else 1)
