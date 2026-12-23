--!nonstrict
-- The player's saved audio settings (design doc 4.58 "Saved sliders", owner 2026-12-23; docs/AUDIO_SPEC.md 6;
-- docs/SAVE_SPEC.md VERSION 22). The server holds them: loaded from the save (Apply, missing = defaults), sent to the
-- client in the player's AudioSettings attribute (JSON), changed only through Remotes.SetAudioSettings (key, value):
-- a loaded player, at most AudioSettings.RATE_PER_SECOND calls a second, a known key, the value cleaned (0-1 in 5 %
-- steps, Muted a boolean, RollSounds "All" or "Rare+"). Saved with the profile (PlayerData Snapshot), shared across worlds.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AudioSettings = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AudioSettings"))

local AudioSettingsService = {}

AudioSettingsService.Reasons = { NotLoaded = "NotLoaded", Wait = "Wait", BadKey = "BadKey", BadValue = "BadValue" }

local current = {} -- player -> cleaned settings
local recent = {} -- player -> { os.clock() of the calls in the last second }

local function publish(player)
	player:SetAttribute(AudioSettings.ATTRIBUTE, AudioSettings.Encode(current[player]))
end

-- From the save record (PlayerData.Load). Version 21 and older have none: the defaults.
function AudioSettingsService.Apply(player, data)
	current[player] = AudioSettings.Sanitize(type(data) == "table" and data.AudioSettings or nil)
	publish(player)
end

-- The save's AudioSettings value (PlayerData save).
function AudioSettingsService.Snapshot(player)
	return AudioSettings.Sanitize(current[player] or AudioSettings.Decode(player:GetAttribute(AudioSettings.ATTRIBUTE)))
end

-- Remotes.SetAudioSettings. Returns true, cleanValue or false, reason.
function AudioSettingsService.Set(player, key, value)
	local R = AudioSettingsService.Reasons
	local now = os.clock()
	local calls = recent[player] or {}
	recent[player] = calls
	while calls[1] and now - calls[1] >= 1 do
		table.remove(calls, 1)
	end
	if #calls >= AudioSettings.RATE_PER_SECOND then
		return false, R.Wait
	end
	table.insert(calls, now)
	if player:GetAttribute("DataFailed") or not player:GetAttribute("DataLoaded") or not current[player] then
		return false, R.NotLoaded
	end
	if type(key) ~= "string" or AudioSettings.DEFAULTS[key] == nil then
		return false, R.BadKey
	end
	local clean = AudioSettings.CleanField(key, value)
	if clean == nil then
		return false, R.BadValue
	end
	current[player][key] = clean
	publish(player)
	return true, clean
end

function AudioSettingsService.Start()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
	remotes.Name = "Remotes"
	remotes.Parent = ReplicatedStorage
	local remote = remotes:FindFirstChild(AudioSettings.REMOTE) or Instance.new("RemoteEvent")
	remote.Name = AudioSettings.REMOTE
	remote.Parent = remotes
	remote.OnServerEvent:Connect(function(player, key, value)
		AudioSettingsService.Set(player, key, value) -- the key and value only; anything else is dropped
	end)
	Players.PlayerRemoving:Connect(function(player)
		task.defer(function() -- after PlayerData's leave save has read the snapshot
			current[player] = nil
			recent[player] = nil
		end)
	end)
end

return AudioSettingsService
