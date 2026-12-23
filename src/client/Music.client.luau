--!nonstrict
-- Background music by state (design doc 4.58, docs/AUDIO_SPEC.md 5, 2). Display only: it reads what the server already
-- replicates and never decides anything.
-- - State, every POLL: World (Shared/WorldConfig.Id), in the boss event (player BossEvent; ReplicatedStorage
--   BossEventBoss, BossEventStage 2 = Phase 2), racing track (this player's runner rig RunTrack, as
--   Client/BiomeEnvironment reads it), weather (ReplicatedStorage WeatherEvent). Shared/MusicState.Slot picks the slot.
-- - Two SoundGroups MusicA / MusicB under the MusicDuck bus (Shared/SoundGroups, Lane A; Client/WorldAudio until then);
--   a new slot starts a new looped Sound in the idle group and the groups crossfade over CROSSFADE. A Sound's Volume is
--   set once at creation (the bank row's), never after; the sliders and SoundMute act on the top group Music, and stings
--   duck MusicDuck (cue rows' Duck).
-- - Each slot plays its licensed MusL_<Slot> first; if that has not loaded within LOAD_TIMEOUT (or its id is empty) the
--   in-house fallback plays instead (MusicState.Source), and the slot remembers the failure for the session.
-- - Silence, never an error, when the bank has no id for either. Nothing starts before the saved settings are in.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MusicState = require(Shared:WaitForChild("MusicState"))
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))
local WorldAudio = require(script.Parent:WaitForChild("WorldAudio"))

local player = Players.LocalPlayer
local POLL = 0.5 -- placeholder: seconds between state checks
local DEFAULT_VOLUME = 0.6 -- placeholder: a music row with no Volume

local bus = WorldAudio.MusicBus()
local function slotGroup(name)
	local group = bus:FindFirstChild(name)
	if not (group and group:IsA("SoundGroup")) then
		group = Instance.new("SoundGroup")
		group.Name = name
		group.Volume = 0
		group.Parent = bus
	end
	return group
end
local groups = { slotGroup("MusicA"), slotGroup("MusicB") }

local active = 0 -- index into groups of the playing side (0: none yet)
local current = nil -- { Slot, Key, Sound, Group }
local failed = {} -- slot -> true: its licensed track did not load in time this session
local generation = 0

local function runTrack()
	for _, rig in CollectionService:GetTagged("RunnerRig") do -- Server/RunnerService.RUNNER_TAG
		if rig:GetAttribute("Owner") == player.UserId then
			return rig:GetAttribute("RunTrack")
		end
	end
	return nil
end

local function state()
	local inBoss = player:GetAttribute("BossEvent") == true
	return {
		World = WorldConfig.Id,
		Boss = inBoss and (ReplicatedStorage:GetAttribute("BossEventBoss") or true) or nil,
		Phase2 = inBoss and ReplicatedStorage:GetAttribute("BossEventStage") == 2,
		Track = not inBoss and runTrack() or nil,
		Weather = ReplicatedStorage:GetAttribute("WeatherEvent"),
	}
end

local function fade(group, goal)
	TweenService:Create(group, TweenInfo.new(MusicState.CROSSFADE, Enum.EasingStyle.Sine), { Volume = goal }):Play()
end

local function bankAssets()
	-- MusicState.Source reads rows; WorldAudio.Row filters unusable ids, so hand it a view of the two keys it may ask
	return setmetatable({}, {
		__index = function(_, key)
			return WorldAudio.Row(key)
		end,
	})
end

-- Start key for slot on the idle side and crossfade to it; the side that was playing fades out and its Sound goes.
local function start(slot, key)
	generation += 1
	local gen = generation
	local idle = active == 1 and 2 or 1
	local group = groups[idle]
	for _, old in group:GetChildren() do
		if old:IsA("Sound") then
			old:Destroy()
		end
	end
	local row = key and WorldAudio.Row(key)
	local volume = row and type(row.Volume) == "number" and row.Volume or DEFAULT_VOLUME
	local sound = key
		and WorldAudio.Sound(key, group, { Looped = true, Group = group, Name = "Music", Volume = volume })
	if sound then
		sound:Play()
	end
	local outgoing = groups[active]
	current = { Slot = slot, Key = key, Sound = sound, Group = group }
	active = idle
	fade(group, 1)
	if outgoing then
		fade(outgoing, 0)
		task.delay(MusicState.CROSSFADE + 0.1, function()
			if generation ~= gen then
				return
			end
			for _, old in outgoing:GetChildren() do
				if old:IsA("Sound") then
					old:Destroy()
				end
			end
		end)
	end
	-- Licensed first: not loaded within LOAD_TIMEOUT -> the fallback (once per slot per session)
	if sound and key == MusicState.LICENSED_PREFIX .. slot then
		task.spawn(function()
			local t0 = os.clock()
			while not sound.IsLoaded and os.clock() - t0 < MusicState.LOAD_TIMEOUT do
				task.wait(0.25)
				if generation ~= gen then
					return
				end
			end
			if not sound.IsLoaded and generation == gen then
				failed[slot] = true
				start(slot, MusicState.Source(slot, bankAssets(), true))
			end
		end)
	end
end

-- AUDIO_SPEC 6: on join the saved settings are applied before any music starts. Shared/AudioSettings (Lane A) holds them;
-- wait until its Get() answers (at most SETTINGS_WAIT), then start. Without the module (before Lane A) start at once.
local SETTINGS_WAIT = 10 -- placeholder: s
local function waitForSettings()
	local module = Shared:WaitForChild("AudioSettings", 2)
	if not module then
		return
	end
	local ok, AudioSettings = pcall(require, module)
	if not (ok and type(AudioSettings) == "table" and type(AudioSettings.Get) == "function") then
		return
	end
	local t0 = os.clock()
	while os.clock() - t0 < SETTINGS_WAIT do
		local okGet, settings = pcall(AudioSettings.Get)
		if okGet and settings ~= nil then
			return
		end
		task.wait(0.2)
	end
end

task.spawn(function()
	waitForSettings()
	while true do
		local slot = MusicState.Slot(state())
		if not current or current.Slot ~= slot then
			start(slot, MusicState.Source(slot, bankAssets(), failed[slot] == true))
		end
		task.wait(POLL)
	end
end)
