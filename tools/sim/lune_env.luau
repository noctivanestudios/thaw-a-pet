--!nocheck
-- (Lune script, not Roblox code: luau-lsp with Roblox definitions cannot resolve @lune modules.)
-- Offline Roblox-like environment for the pure shared modules and their specs (Lune 0.11).
-- Not the Roblox engine: it loads `src/shared`, `src/server` and `tests` as a virtual Rojo tree, gives every
-- module `script`, `require`, `game:GetService` and the datatypes Lune implements (Vector3,
-- Vector2, CFrame, Color3) plus a seeded `Random`. Only pure modules (Logic, Config) run here;
-- anything that touches Instances or services needs Studio.
--
--   local env = require("./lune_env")
--   local CatchLogic = env.require(env.game:GetService("ReplicatedStorage").Shared.Logic.CatchLogic)

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")

local Env = {}

-- Random (Roblox API subset: new, NextNumber, NextInteger, Clone) on a 32-bit xorshift stream.
-- `Env.randomSalt` (default 0: the stream as always; or the environment variable LUNE_RANDOM_SALT) mixes
-- into every seed, so a probe or a spec run can try other streams, as Studio's own Random (not this one)
-- draws differently: `LUNE_RANDOM_SALT=7 lune run tools/sim/run_specs.luau Seams.spec`.
Env.randomSalt = tonumber(require("@lune/process").env.LUNE_RANDOM_SALT or "") or 0
local Random = {}
Random.__index = Random
function Random.new(seed: number?)
	local s = math.floor(seed or (os.clock() * 1e6)) % 4294967296
	local salt = Env.randomSalt or 0
	if salt ~= 0 then
		s = bit32.bxor(s, (salt * 2654435761) % 4294967296)
	end
	if s == 0 then
		s = 2463534242
	end
	return setmetatable({ s = s }, Random)
end
function Random:_next(): number
	local x = self.s
	x = bit32.bxor(x, bit32.lshift(x, 13))
	x = bit32.bxor(x, bit32.rshift(x, 17))
	x = bit32.bxor(x, bit32.lshift(x, 5))
	self.s = x
	return x / 4294967296
end
function Random:NextNumber(lo: number?, hi: number?): number
	local u = self:_next()
	if lo and hi then
		return lo + (hi - lo) * u
	end
	return u
end
function Random:NextInteger(lo: number, hi: number): number
	return lo + math.floor(self:_next() * (hi - lo + 1))
end
function Random:Clone()
	return setmetatable({ s = self.s }, Random)
end
Env.Random = Random

-- Virtual instances ------------------------------------------------------------------------------

local Node = {}
local nodeMethods = {}

local function newNode(name: string, className: string, file: string?)
	local node = { Name = name, ClassName = className, _file = file, _children = {}, _list = {}, Parent = nil }
	return setmetatable(node, Node)
end

Node.__index = function(self, key)
	local m = nodeMethods[key]
	if m then
		return m
	end
	local child = rawget(self, "_children")[key]
	if child then
		return child
	end
	error(`{key} is not a valid member of {rawget(self, "Name")}`, 2)
end
Node.__tostring = function(self)
	return rawget(self, "Name")
end

function nodeMethods.FindFirstChild(self, name: string)
	return self._children[name]
end
function nodeMethods.WaitForChild(self, name: string)
	local c = self._children[name]
	assert(c, `WaitForChild: {name} not in {self.Name}`)
	return c
end
function nodeMethods.GetChildren(self)
	return table.clone(self._list)
end
function nodeMethods.GetDescendants(self)
	local out = {}
	local function walk(n)
		for _, c in n._list do
			table.insert(out, c)
			walk(c)
		end
	end
	walk(self)
	return out
end
function nodeMethods.IsA(self, className: string)
	return self.ClassName == className or (className == "Instance")
end
function nodeMethods.GetFullName(self)
	local parts = {}
	local n = self
	while n do
		table.insert(parts, 1, n.Name)
		n = rawget(n, "Parent")
	end
	return table.concat(parts, ".")
end

local function add(parent, child)
	rawset(child, "Parent", parent)
	parent._children[child.Name] = child
	table.insert(parent._list, child)
end

-- A folder of the Rojo tree: `X.luau` -> ModuleScript X, `X.json` -> ModuleScript X (JSON data);
-- client/server entry scripts are skipped.
local function mount(dir: string, name: string)
	local folder = newNode(name, "Folder")
	local names = fs.readDir(dir)
	table.sort(names)
	for _, entry in names do
		local path = `{dir}/{entry}`
		if fs.isDir(path) then
			add(folder, mount(path, entry))
		elseif string.match(entry, "%.server%.luau$") or string.match(entry, "%.client%.luau$") then
			continue
		elseif string.match(entry, "%.luau$") then
			add(folder, newNode((string.gsub(entry, "%.luau$", "")), "ModuleScript", path))
		elseif string.match(entry, "%.json$") then
			add(folder, newNode((string.gsub(entry, "%.json$", "")), "ModuleScript", path))
		end
	end
	return folder
end

local ReplicatedStorage = newNode("ReplicatedStorage", "ReplicatedStorage")
add(ReplicatedStorage, mount("src/shared", "Shared"))
-- ReplicatedFirst's pure modules (rev 131: JoinRules; the JoinCover LocalScript is skipped like every
-- client entry script)
local ReplicatedFirst = mount("src/first", "ReplicatedFirst")
local ServerStorage = newNode("ServerStorage", "ServerStorage")
add(ServerStorage, mount("tests", "Tests"))
-- the world builders too: their pure parts (PlacementLint.analyze) run with plain lune_env, the
-- builders themselves need the instance tree of world_env.luau
add(ServerStorage, mount("world", "WorldBuilders"))
-- The server tree too, for its pure modules (Data/Migrate, Data/Template: QLT-01). A module that
-- needs an engine service still fails when it is required offline.
local ServerScriptService = newNode("ServerScriptService", "ServerScriptService")
add(ServerScriptService, mount("src/server", "Server"))
-- The admin place's tree too (admin.project.json: ServerScriptService.Admin, GameData = src/server/Data,
-- ReplicatedStorage.AdminShared), for its pure modules (SAFE-05 review S5-M2: tests/KillAdmin.spec drives
-- admin/server/Handler and KillKind offline). The game place in Studio has none of these: those specs skip there.
add(ServerScriptService, mount("admin/server", "Admin"))
add(ServerScriptService, mount("src/server/Data", "GameData"))
add(ServerScriptService, mount("src/server/PetMeta", "PetMeta"))
add(ServerScriptService, mount("src/server/Secrets", "Secrets"))
add(ReplicatedStorage, mount("admin/shared", "AdminShared"))
-- Offline is neither a running game nor Studio: engine tests that check RunService skip themselves.
local RunService = {
	IsRunning = function()
		return false
	end,
	IsStudio = function()
		return false
	end,
	IsServer = function()
		return false
	end,
	IsClient = function()
		return false
	end,
}
-- No players offline: the engine tests that need one skip themselves (`not p`).
local Players = {
	GetPlayers = function()
		return {}
	end,
	-- SAFE-01: Net/Guard connects its cleanup at require time (tests/SecurityContract.spec loads it offline and
	-- fires the signal with a stand-in to check what a departure clears)
	PlayerRemoving = {
		_fns = {},
		Connect = function(self, fn)
			table.insert(self._fns, fn)
			return { Disconnect = function() end }
		end,
		Fire = function(self, ...)
			for _, fn in self._fns do
				fn(...)
			end
		end,
	},
}
-- Spec rev 164: JSON size checks (Data/JournalLogic.size) and GUIDs; no network.
local guidN = 0
local HttpService = {
	JSONEncode = function(_, value)
		return serde.encode("json", value)
	end,
	-- SAFE-05 (Systems/KillSwitch decodes the `killswitch` config JSON): raises on invalid JSON like Roblox
	JSONDecode = function(_, text)
		return serde.decode("json", text)
	end,
	GenerateGUID = function(_, _braces)
		guidN += 1
		return string.format("00000000-0000-4000-8000-%012d", guidN)
	end,
}
-- Spec rev 164: modules that make a store at require time load offline; a store call fails loudly (specs use
-- Data/StorePort.memory ports instead).
local DataStoreService = {
	GetDataStore = function()
		error("DataStoreService is not emulated offline: use StorePort.memory")
	end,
	GetRequestBudgetForRequestType = function()
		return 1000
	end,
}
local services = {
	-- Load the funnel and its event names for recorder tests. A real
	-- analytics call must never report success outside Studio.
	AnalyticsService = setmetatable({}, {
		__index = function(_, method)
			error(`AnalyticsService.{method} is not emulated offline: use Analytics.setBackend`)
		end,
	}),
	HttpService = HttpService,
	DataStoreService = DataStoreService,
	ReplicatedFirst = ReplicatedFirst,
	ReplicatedStorage = ReplicatedStorage,
	ServerStorage = ServerStorage,
	ServerScriptService = ServerScriptService,
	RunService = RunService,
	Players = Players,
}

-- services by name; world_env.luau adds CollectionService and a Workspace
Env.services = services

Env.game = setmetatable({}, {
	__index = {
		GetService = function(_, name: string)
			local s = services[name]
			assert(s, `service {name} is not emulated offline`)
			return s
		end,
	},
})

-- Overrides: a module path (file) loaded from another file instead (old/new comparisons).
Env.overrides = {} :: { [string]: string }

-- Extra globals for every module loaded after they are set (a probe that builds Instances with
-- Lune's `@lune/roblox` DOM sets Instance, Enum, ColorSequence ... here). Empty by default.
Env.globals = {} :: { [string]: any }

local cache: { [any]: any } = {}
local function requireNode(node)
	if type(node) == "string" then
		return require(node)
	end
	if cache[node] ~= nil then
		return cache[node]
	end
	local file = Env.overrides[node._file] or node._file
	assert(file, `cannot require {node.Name}`)
	local source = fs.readFile(file)
	local result
	if string.match(file, "%.json$") then
		result = serde.decode("json", source)
	else
		local env = {
			script = node,
			require = requireNode,
			game = Env.game,
			Random = Random,
			Vector3 = roblox.Vector3,
			Vector2 = roblox.Vector2,
			CFrame = roblox.CFrame,
			Color3 = roblox.Color3,
			Enum = roblox.Enum, -- shared config tables name materials (Config/Biomes.FROZEN_GROUND)
		}
		for k, v in Env.globals do
			env[k] = v
		end
		local chunk = luau.load(source, { debugName = file, environment = env })
		result = chunk()
	end
	cache[node] = result
	return result
end
Env.require = requireNode

-- Clears loaded modules (after changing overrides).
function Env.reset()
	table.clear(cache)
end

return Env
