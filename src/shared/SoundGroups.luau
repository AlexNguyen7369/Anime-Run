--!nonstrict
-- The game's shared SoundGroups (design doc 4.33: the Settings SOUND toggle silences every sound; lead 2026-11-30,
-- audit PERF-08: the mute has no whole-game or whole-Workspace DescendantAdded hook). Client/SoundMute silences a Sound
-- through the top SoundGroup of its chain, so a Sound that carries a group needs no hook to go silent, wherever it is
-- made or streams in. Every Sound our world content puts in Workspace therefore carries a group:
--   WorldSfx  made by the server (it replicates), for Sounds in loaded models and place content (Adopt below);
--   Ambience  made by Client/BiomeEnvironment (loops and one-shots); UiSfx made by Client/UiFeedback (cue sounds);
--   SoundMute made by Client/SoundMute, Volume 0, for the ungrouped Sounds it routes while muted.
local SoundService = game:GetService("SoundService")

local SoundGroups = {}

SoundGroups.WORLD = "WorldSfx"
SoundGroups.MUTE = "SoundMute"

-- Server: SoundService.WorldSfx (Volume 1), made on first use.
function SoundGroups.World()
	local group = SoundService:FindFirstChild(SoundGroups.WORLD)
	if not (group and group:IsA("SoundGroup")) then
		group = Instance.new("SoundGroup")
		group.Name = SoundGroups.WORLD
		group.Volume = 1
		group.Parent = SoundService
	end
	return group
end

-- Server, once per loaded model (before it is parented or cloned): every Sound in root with no SoundGroup joins
-- WorldSfx. A Sound that already has a group keeps it. Returns how many joined.
function SoundGroups.Adopt(root)
	local count = 0
	local function take(object)
		if object:IsA("Sound") and object.SoundGroup == nil then
			object.SoundGroup = SoundGroups.World()
			count += 1
		end
	end
	take(root)
	for _, object in root:GetDescendants() do
		take(object)
	end
	return count
end

return SoundGroups
