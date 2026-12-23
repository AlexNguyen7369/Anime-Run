--!nonstrict
-- Lane C's audio plumbing (design doc 4.58, docs/AUDIO_SPEC.md 1, 2, 4.5, 5; tools/audio/PHASE2_CONTRACT.md). Display only.
-- - Row(key) / Id(key): a bank row (Shared/AudioBank, Lane B) with a usable Id, else nil. The bank is required once with
--   pcall: no bank, no row, or Id "" gives silence, never an error (AUDIO_SPEC 1).
-- - MusicBus() / AmbienceBus() / WorldGroup(): the SoundGroups (Shared/SoundGroups, Lane A) Music > MusicDuck,
--   Ambience > AmbienceDuck and WorldSfx. Until Lane A's helpers are there, the same chain is found or made here, so
--   SoundMute still silences it through its top group.
-- - Sound(key, parent, props): a Sound for a bank key with its SoundGroup set before Parent (BIOME_ENVIRONMENT_SPEC 6
--   content rule; tools/lune/sound_group_check reads this file). Nothing writes Volume after the caller sets it.
-- - Loop3D(key, part): a looped 3D hum in WorldSfx, rolloff 10-60 studs (AUDIO_SPEC 4.5).
-- - Play / PlayAt: UiFeedback cues; PlayAt (Lane B) falls back to a 2D Play until it is merged.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")

local WorldAudio = {}
WorldAudio.ROLLOFF_MIN = 10 -- placeholder (AUDIO_SPEC 4.5): studs at full volume
WorldAudio.ROLLOFF_MAX = 60 -- placeholder: studs where a 3D hum is gone

local bank = nil
local bankTried = false
local function getBank()
	if not bankTried then
		bankTried = true
		local module = Shared:FindFirstChild("AudioBank")
		if module then
			local ok, result = pcall(require, module)
			bank = ok and type(result) == "table" and type(result.Assets) == "table" and result or nil
		end
	end
	return bank
end

-- Tests: a stand-in bank ({ Assets = {...} }), or nil to read Shared/AudioBank again
function WorldAudio.SetBank(stand)
	bank, bankTried = stand, stand ~= nil
end

local function usable(id)
	return type(id) == "string" and id ~= "" and string.match(id, "^rbxassetid://0*$") == nil
end

function WorldAudio.Row(key)
	local b = getBank()
	local row = b and type(key) == "string" and b.Assets[key]
	if type(row) ~= "table" or not usable(row.Id) then
		return nil
	end
	return row
end

function WorldAudio.Id(key)
	local row = WorldAudio.Row(key)
	return row and row.Id or nil
end

local groupsModule = nil
local function groups()
	if groupsModule == nil then
		local ok, result = pcall(require, Shared:WaitForChild("SoundGroups"))
		groupsModule = ok and result or false
	end
	return groupsModule or nil
end

-- FindFirstChild-or-create along chain under SoundService, each new group at Volume 1 (Lane A's SoundGroups.Get rule)
local function chainOf(names)
	local parent = SoundService
	for _, name in names do
		local group = parent:FindFirstChild(name)
		if not (group and group:IsA("SoundGroup")) then
			group = Instance.new("SoundGroup")
			group.Name = name
			group.Volume = 1
			group.Parent = parent
		end
		parent = group
	end
	return parent
end

local function viaGroups(fn, names)
	local g = groups()
	if g and type(g[fn]) == "function" then
		local ok, group = pcall(g[fn])
		if ok and typeof(group) == "Instance" and group:IsA("SoundGroup") then
			return group
		end
	end
	return chainOf(names)
end

function WorldAudio.MusicBus()
	return viaGroups("MusicBus", { "Music", "MusicDuck" })
end

function WorldAudio.AmbienceBus()
	return viaGroups("AmbienceBus", { "Ambience", "AmbienceDuck" })
end

function WorldAudio.WorldGroup()
	local g = groups()
	if g and type(g.WORLD) == "string" then
		local group = SoundService:FindFirstChild(g.WORLD)
		if group and group:IsA("SoundGroup") then
			return group
		end
	end
	return chainOf({ "WorldSfx" })
end

-- A Sound for a bank key (nil when the key has no usable id). props: Volume, Looped, Name, Group (default WorldSfx),
-- RollOffMinDistance, RollOffMaxDistance.
function WorldAudio.Sound(key, parent, props)
	local id = WorldAudio.Id(key)
	if not id then
		return nil
	end
	props = props or {}
	local row = WorldAudio.Row(key)
	local sound = Instance.new("Sound")
	sound.Name = props.Name or key
	sound.SoundId = id
	sound.Volume = props.Volume or (type(row.Volume) == "number" and row.Volume) or 0.5
	sound.Looped = props.Looped == true
	if props.RollOffMinDistance then
		sound.RollOffMode = Enum.RollOffMode.InverseTapered
		sound.RollOffMinDistance = props.RollOffMinDistance
		sound.RollOffMaxDistance = props.RollOffMaxDistance or WorldAudio.ROLLOFF_MAX
	end
	sound.SoundGroup = props.Group or WorldAudio.WorldGroup() -- before Parent: the mute reaches it at once
	sound.Parent = parent
	return sound
end

-- A looped 3D hum on part (a BasePart or Attachment) in WorldSfx; returns the Sound (already playing) or nil.
function WorldAudio.Loop3D(key, part, volume)
	if not part then
		return nil
	end
	local sound = WorldAudio.Sound(key, part, {
		Looped = true,
		Volume = volume,
		RollOffMinDistance = WorldAudio.ROLLOFF_MIN,
		RollOffMaxDistance = WorldAudio.ROLLOFF_MAX,
	})
	if sound then
		sound:Play()
	end
	return sound
end

local feedback = nil
local function uiFeedback()
	if feedback == nil then
		local ok, result = pcall(require, script.Parent:WaitForChild("UiFeedback"))
		feedback = ok and result or false
	end
	return feedback or nil
end

function WorldAudio.Play(cue, gui, opts)
	local f = uiFeedback()
	if f and type(f.Play) == "function" then
		f.Play(cue, gui, opts)
	end
end

-- A 3D cue at part (WorldSfx); a 2D cue until UiFeedback.PlayAt (Lane B) is in.
function WorldAudio.PlayAt(cue, part, opts)
	local f = uiFeedback()
	if not f then
		return
	end
	if type(f.PlayAt) == "function" and part then
		f.PlayAt(cue, part, opts)
	elseif type(f.Play) == "function" then
		f.Play(cue, nil, opts)
	end
end

return WorldAudio
