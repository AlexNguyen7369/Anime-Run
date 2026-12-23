--!nonstrict
-- Clients cannot read ServerStorage, so they get a copy of the audio bank's Sounds (design doc 4.33 / 4.58,
-- docs/AUDIO_SPEC.md section 1: ServerStorage/AudioBank, one Sound per Shared/AudioBank key). The name is historical
-- (it copied the old ImpactSounds folder).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local SoundGroups = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundGroups"))

-- The SOUND toggle silences a Sound through its SoundGroup (Shared/SoundGroups): make WorldSfx, and give a group to any
-- ungrouped Sound saved in the place's Workspace, so it is silent when it streams in on a muted client.
SoundGroups.World()
SoundGroups.Adopt(workspace)

local folder = ServerStorage:FindFirstChild("AudioBank")
if folder then
	folder:Clone().Parent = ReplicatedStorage
else
	warn("[AudioBank] ServerStorage.AudioBank is missing: every cue stays silent")
end
