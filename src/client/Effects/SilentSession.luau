--!strict
-- The local QA place opts in from ReplicatedFirst. A volume listener alone
-- can run after Play(), so never create a playback source during that session.
if game.PlaceId ~= 0 or game.GameId ~= 0 or not game:GetService("RunService"):IsStudio() then
	return false
end

local first = game:GetService("ReplicatedFirst")
return first:FindFirstChild("ScratchSilence") ~= nil or first:GetAttribute("ScratchSilence") == true
