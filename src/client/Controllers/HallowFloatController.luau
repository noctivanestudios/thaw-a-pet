--!strict
-- Spec rev 143: the Sanctuary's floating shards (world/Landmarks, tag HallowFloat) bob slowly over the
-- bloom's source. The parts of one shard carry the same amplitude, period and phase (attributes
-- FloatAmp, FloatPeriod, FloatPhase), so they move together. Local only and cheap: one looping tween per
-- part, started once after its phase; the server never moves them (anchored, not solid).
--
-- Spec rev 153 (owner 2026-12-08: "the floating blocks bob slowly up and down"): the builder draws 0.6-1.4
-- studs over 4-8 s. Two more attributes for the molten pool's glints: FloatDrift (a Vector3 the part
-- slides by, back and forth) and FloatTwinkle (0-1: how far it fades out at the end of the slide). Under
-- Low effects or Reduced Motion nothing moves: every part stands at its built place.

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

local SettingsController = require(script.Parent.SettingsController)

local HallowFloatController = {}

HallowFloatController.TAG = "HallowFloat"
HallowFloatController.POLL = 1 -- seconds between Low effects checks

type Entry = { tween: Tween?, home: CFrame, transparency: number }

local entries: { [BasePart]: Entry } = {}
local still = false -- Low effects or Reduced Motion: no motion

local function lowFx(): boolean
	local ok, v = pcall(SettingsController.shown, "lowFx")
	return (ok and v == true) or GuiService.ReducedMotionEnabled
end

local function play(part: BasePart, entry: Entry)
	local amp, period, phase =
		part:GetAttribute("FloatAmp"), part:GetAttribute("FloatPeriod"), part:GetAttribute("FloatPhase")
	if type(amp) ~= "number" or type(period) ~= "number" or period <= 0 then
		return
	end
	local drift = part:GetAttribute("FloatDrift")
	local offset = Vector3.new(0, math.clamp(amp, 0, 4), 0)
	if typeof(drift) == "Vector3" and drift.Magnitude <= 8 then
		offset += drift
	end
	local goal: { [string]: any } = { CFrame = entry.home + offset }
	local twinkle = part:GetAttribute("FloatTwinkle")
	if type(twinkle) == "number" then
		goal.Transparency = entry.transparency + math.clamp(twinkle, 0, 1) * (1 - entry.transparency)
	end
	local tween = TweenService:Create(
		part,
		TweenInfo.new(period / 2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		goal
	)
	entry.tween = tween
	task.delay(if type(phase) == "number" then math.clamp(phase, 0, 10) else 0, function()
		if entry.tween == tween and not still then
			tween:Play()
		end
	end)
end

local function halt(part: BasePart, entry: Entry)
	local tween = entry.tween
	entry.tween = nil
	if tween then
		tween:Cancel()
	end
	part.CFrame = entry.home
	part.Transparency = entry.transparency
end

local function bob(inst: Instance)
	if not inst:IsA("BasePart") or entries[inst] then
		return
	end
	local part = inst :: BasePart
	local entry: Entry = { tween = nil, home = part.CFrame, transparency = part.Transparency }
	entries[part] = entry
	if not still then
		play(part, entry)
	end
end

-- a part streamed out or destroyed stops; streamed back in, it starts again from its built place
local function stop(inst: Instance)
	local part = inst :: BasePart
	local entry = entries[part]
	if entry then
		entries[part] = nil
		local tween = entry.tween
		entry.tween = nil
		if tween then
			tween:Cancel()
		end
	end
end

-- Low effects switched: every part stops at its built place, or starts again.
local function setStill(on: boolean)
	if on == still then
		return
	end
	still = on
	for part, entry in entries do
		if on then
			halt(part, entry)
		elseif not entry.tween then
			play(part, entry)
		end
	end
end

function HallowFloatController.init() end

function HallowFloatController.start(_snapshot: { [string]: any })
	still = lowFx()
	CollectionService:GetInstanceAddedSignal(HallowFloatController.TAG):Connect(bob)
	CollectionService:GetInstanceRemovedSignal(HallowFloatController.TAG):Connect(stop)
	for _, inst in CollectionService:GetTagged(HallowFloatController.TAG) do
		bob(inst)
	end
	task.spawn(function()
		while true do
			task.wait(HallowFloatController.POLL)
			setStill(lowFx())
		end
	end)
end

-- QA: how many parts move and whether Low effects holds them still.
function HallowFloatController.state(): { parts: number, moving: number, still: boolean }
	local n, moving = 0, 0
	for _, entry in entries do
		n += 1
		if entry.tween then
			moving += 1
		end
	end
	return { parts = n, moving = moving, still = still }
end

return HallowFloatController
