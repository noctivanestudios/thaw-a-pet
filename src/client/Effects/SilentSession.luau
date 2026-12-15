--!strict
-- Local QA silence. Only a Studio file place (PlaceId and GameId 0) can opt in, with a `ScratchSilence`
-- child or attribute on ReplicatedFirst; a published place never reads the flag and gets `false`.
-- The audio entry points (Sfx, FeedbackAudio, FeedbackMusicController) check the returned flag and
-- never create a playback source while it is true.
-- QA 2026-12-15: the attribute on ReplicatedFirst does not replicate (the client read nil while the
-- server read true), so the hub music and the fallback SFX were made anyway, and the engine's default
-- character sounds (Running, Jumping, ...) played at 0.65. Now:
-- * the server bootstrap mirrors the attribute as a `ScratchSilence` child, which replicates before
--   any player joins; a client that requires this before the game has loaded waits for that once;
-- * on a silent client every Sound and AudioPlayer outside the CoreGui, the default character sounds
--   included, is held at Volume 0 from the moment this module first runs (the client bootstrap
--   requires it before any controller).
local RunService = game:GetService("RunService")
if game.PlaceId ~= 0 or game.GameId ~= 0 or not RunService:IsStudio() then
	return false
end

local first = game:GetService("ReplicatedFirst")
local function flagged(): boolean
	return first:FindFirstChild("ScratchSilence") ~= nil or first:GetAttribute("ScratchSilence") == true
end

local client = RunService:IsClient()
if client and not flagged() and not game:IsLoaded() then
	game.Loaded:Wait()
end
if not flagged() then
	return false
end

if client then
	local function hush(d: Instance)
		if d:IsA("Sound") or d:IsA("AudioPlayer") then
			local source = d :: any
			source.Volume = 0
			d:GetPropertyChangedSignal("Volume"):Connect(function()
				if source.Volume ~= 0 then
					source.Volume = 0
				end
			end)
		end
	end
	for _, name in { "Workspace", "SoundService", "Players", "ReplicatedStorage", "ReplicatedFirst", "Lighting" } do
		local root = game:GetService(name)
		root.DescendantAdded:Connect(hush)
		for _, d in root:GetDescendants() do
			hush(d)
		end
	end
end

return true
