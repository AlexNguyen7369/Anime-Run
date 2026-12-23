--!nonstrict
-- Applies the player's saved audio settings (design doc 4.58, docs/AUDIO_SPEC.md 2 and 6). At once: the defaults on the
-- top SoundGroups, so nothing plays louder than the default mix while the save loads. Then the server's AudioSettings
-- attribute (read once, on load): SoundGroups.Apply and, when Muted, Client/SoundMute. Every later change comes from
-- this session's own rows (AudioSettings.Update) and is applied here through AudioSettings.Changed. Display only.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioSettings = require(Shared:WaitForChild("AudioSettings"))
local SoundGroups = require(Shared:WaitForChild("SoundGroups"))
local SoundMute = require(script.Parent:WaitForChild("SoundMute"))

local player = Players.LocalPlayer

local function apply(settings)
	-- Unmute first, then write: a 0 written to a group SoundMute holds at 0 fires no Volume event, so it would not be
	-- recorded and the unmute would put back the old value (rules audit 2026-12-23). Muting: write, then mute (SoundMute
	-- records the values it zeroes). Writes while muted are recorded and put back on unmute (SoundMute).
	if not settings.Muted and SoundMute.IsMuted() then
		SoundMute.Set(false)
	end
	SoundGroups.Apply(settings)
	if settings.Muted and not SoundMute.IsMuted() then
		SoundMute.Set(true)
	end
end

AudioSettings.Changed:Connect(apply)
SoundGroups.Apply(AudioSettings.Get())

local function load()
	local text = player:GetAttribute(AudioSettings.ATTRIBUTE)
	if text ~= nil and not AudioSettings.IsLoaded() then
		AudioSettings.SetLoaded(AudioSettings.Decode(text))
	end
end
player:GetAttributeChangedSignal(AudioSettings.ATTRIBUTE):Connect(load)
load()
