--!nonstrict
-- Clients cannot read ServerStorage, so they get a copy of the UI sounds (docs/UI_FEEDBACK_SPEC.md section 1).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local SoundGroups = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundGroups"))

-- The SOUND toggle silences a Sound through its SoundGroup (Shared/SoundGroups): make WorldSfx, and give a group to any
-- ungrouped Sound saved in the place's Workspace, so it is silent when it streams in on a muted client.
SoundGroups.World()
SoundGroups.Adopt(workspace)

local folder = ServerStorage:FindFirstChild("ImpactSounds")
if folder then
	folder:Clone().Parent = ReplicatedStorage
else
	warn("[ImpactSounds] ServerStorage.ImpactSounds is missing: UI cues stay silent")
end
