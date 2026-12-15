--!strict
-- EXP-01 Living Field (experiment, branch exp/living-field; brief and plan in
-- C:/Noctivane/Sandbox/thaw-a-pet/exp-living-field): experiment flags. Studio only: a live server never
-- turns a flag on (fail closed), writes no attribute and registers no QA command. In Studio the start
-- value is ServerStorage[ATTRIBUTE] (exactly true; editable during play), QA `livingField on|off|stats`
-- flips it, and the server mirrors it to Workspace[ATTRIBUTE] (true, or no attribute) for client
-- behaviour only. A flip applies to new attempts and releases, so A (off) and B (on) run in one build.
-- The pillar modules register their hooks through `whileOn`, so none is registered while a flag is off.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local LivingField = require(ReplicatedStorage.Shared.Config.LivingField)

local Experiments = {}

-- Known flags and their attribute (ServerStorage start value, Workspace mirror).
Experiments.FLAGS = {
	[LivingField.FLAG] = LivingField.ATTRIBUTE,
} :: { [string]: string }

-- One set of flags. The server has one (Studio-ness fixed at require); specs make their own.
export type Set = {
	studio: boolean,
	on: { [string]: boolean },
	listeners: { [string]: { (boolean) -> () } },
}

function Experiments.new(studio: boolean): Set
	return { studio = studio, on = {}, listeners = {} }
end

local server = Experiments.new(RunService:IsStudio())

-- A flag's start value: on only in Studio and only for an attribute that is exactly true.
function Experiments.startValue(studio: boolean, value: unknown): boolean
	return studio and value == true
end

function Experiments.isOn(name: string, set: Set?): boolean
	local s = set or server
	return s.studio and s.on[name] == true
end

-- Turns a known flag on or off. False when refused (not Studio, an unknown flag, not a boolean).
-- Listeners hear a change only, protected, in registration order.
function Experiments.set(name: string, on: boolean, set: Set?): boolean
	local s = set or server
	if not s.studio or Experiments.FLAGS[name] == nil or type(on) ~= "boolean" then
		return false
	end
	if (s.on[name] == true) == on then
		return true
	end
	s.on[name] = on
	local list = s.listeners[name]
	if list then
		for _, fn in table.clone(list) do
			local ok, err = pcall(function(): any
				fn(on)
				return nil
			end)
			if not ok then
				warn(`[Experiments] {name} listener failed: {err}`)
			end
		end
	end
	return true
end

-- Calls `fn(on)` at every change of the flag; returns the disconnect.
function Experiments.onChanged(name: string, fn: (boolean) -> (), set: Set?): () -> ()
	local s = set or server
	local list = s.listeners[name]
	if not list then
		list = {}
		s.listeners[name] = list
	end
	table.insert(list, fn)
	return function()
		local i = table.find(list, fn)
		if i then
			table.remove(list, i)
		end
	end
end

-- Runs `setup` while the flag is on (now if it is, then at every turn on); the cleanup it returns runs
-- at turn off and at disconnect. A pillar registers its hooks here (Ice.onAttempt returns its removal).
function Experiments.whileOn(name: string, setup: () -> (() -> ())?, set: Set?): () -> ()
	local active = false
	local cleanup: (() -> ())? = nil
	local function apply(on: boolean)
		if on and not active then
			cleanup = setup()
			active = true
		elseif not on and active then
			active = false
			local fn = cleanup
			cleanup = nil
			if fn then
				fn()
			end
		end
	end
	local disconnect = Experiments.onChanged(name, apply, set)
	apply(Experiments.isOn(name, set))
	return function()
		disconnect()
		apply(false)
	end
end

local function registerQA()
	local QA = require(script.Parent.QA) :: any
	QA.register(
		LivingField.FLAG,
		"livingField('on'|'off'|'stats') turn the Living Field experiment on or off for new attempts and "
			.. "releases (every player in the server must be on the QA allowlist), or read the flag and the "
			.. "session meter (EXP-01)",
		function(action: any): any
			if action == "on" or action == "off" then
				-- the flag changes every player in the server: the allowlist applies to each of them
				for _, p in Players:GetPlayers() do
					if not QA.allowed(true, p.UserId) then
						print(`[QA] refused: {p.Name} ({p.UserId}) is not on the QA allowlist`)
						return nil
					end
				end
				Experiments.set(LivingField.FLAG, action == "on")
			elseif action ~= "stats" then
				return "usage: livingField on|off|stats"
			end
			local ExpMeter = require(script.Parent.ExpMeter) :: any
			return { on = Experiments.isOn(LivingField.FLAG), meter = ExpMeter.stats() }
		end
	)
end

function Experiments.start()
	if not server.studio then
		return
	end
	local Workspace = game:GetService("Workspace")
	for name, attr in Experiments.FLAGS do
		Experiments.onChanged(name, function(on: boolean)
			local value: boolean? = if on then true else nil
			if Workspace:GetAttribute(attr) ~= value then
				Workspace:SetAttribute(attr, value)
			end
		end)
		Experiments.set(name, Experiments.startValue(true, ServerStorage:GetAttribute(attr)))
		ServerStorage:GetAttributeChangedSignal(attr):Connect(function()
			Experiments.set(name, Experiments.startValue(true, ServerStorage:GetAttribute(attr)))
		end)
	end
	registerQA()
end

return Experiments
