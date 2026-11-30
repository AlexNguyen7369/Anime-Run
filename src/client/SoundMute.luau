--!nonstrict
-- The Settings SOUND toggle's session-local mute (design doc 4.33; docs/UI_FEEDBACK_SPEC.md 2). Lead 2026-11-30, audit
-- PERF-08 (design doc 7 "Performance budgets", streaming hook): no whole-game or whole-Workspace DescendantAdded hook.
-- Scripts cannot set a master volume, so muting works through SoundGroups:
-- - once, at the click: every top SoundGroup (one not inside another SoundGroup) goes to Volume 0, which silences
--   every Sound in its chain; nested groups (BiomeEnvironment's crossfading AmbienceA / B) are left to their owner.
--   Every Sound with no SoundGroup joins SoundService.SoundMute (Volume 0). Sound.Volume is never written.
-- - while muted, the same for what is added to SoundService, PlayerGui and every player's character (Roblox's
--   RbxCharacterSounds remakes the footsteps on each spawn). A grouped Sound anywhere else is silent through its
--   group, and our world content carries one (Shared/SoundGroups), so a Sound streaming into Workspace needs no hook.
-- - a top group whose Volume is written while muted keeps the new value for the unmute and stays at 0.
-- Unmuting puts back every group's Volume and takes SoundMute off the Sounds it was put on.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local SoundGroups = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundGroups"))

local SoundMute = {}

local muted = false
local muteGroup = nil -- SoundService.SoundMute, Volume 0, made on the first mute
local groupVolumes = {} -- top SoundGroup -> its Volume before muting
local routed = setmetatable({}, { __mode = "k" }) -- Sound -> true: joined muteGroup while muted
local connections = {}

local function topGroup(group)
	local depth = 0
	while depth < 32 do
		local parent = group.Parent
		if not (parent and parent:IsA("SoundGroup")) then
			break
		end
		group = parent
		depth += 1
	end
	return group
end

local function silenceGroup(group)
	if group == muteGroup or groupVolumes[group] ~= nil then
		return
	end
	groupVolumes[group] = group.Volume
	group.Volume = 0
	table.insert(
		connections,
		group:GetPropertyChangedSignal("Volume"):Connect(function()
			if muted and group.Volume ~= 0 then
				groupVolumes[group] = group.Volume
				group.Volume = 0
			end
		end)
	)
end

local function apply(object)
	if not muted then -- a deferred handler queued just before the unmute
		return
	end
	if object:IsA("Sound") then
		local group = object.SoundGroup
		if group then
			pcall(silenceGroup, topGroup(group))
		elseif not routed[object] then
			-- pcall: a Sound the client may not write (an engine-owned one) is skipped, never an error
			if pcall(function()
				object.SoundGroup = muteGroup
			end) then
				routed[object] = true
			end
		end
	elseif object:IsA("SoundGroup") then
		local parent = object.Parent
		if not (parent and parent:IsA("SoundGroup")) then
			pcall(silenceGroup, object)
		end
	end
end

local function watch(container)
	table.insert(connections, container.DescendantAdded:Connect(apply))
end

local function watchCharacter(character)
	for _, object in character:GetDescendants() do
		apply(object)
	end
	watch(character)
end

local function watchPlayer(other)
	table.insert(connections, other.CharacterAdded:Connect(watchCharacter))
end

function SoundMute.IsMuted()
	return muted
end

function SoundMute.Set(on)
	if on == muted then
		return
	end
	muted = on
	if on then
		if not muteGroup then
			muteGroup = Instance.new("SoundGroup")
			muteGroup.Name = SoundGroups.MUTE
			muteGroup.Volume = 0
			muteGroup.Parent = SoundService
		end
		-- One pass over the game at the click, as the old mute did; no hook stays on it.
		for _, object in game:GetDescendants() do
			apply(object)
		end
		watch(SoundService)
		local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
		if playerGui then
			watch(playerGui)
		end
		for _, other in Players:GetPlayers() do
			watchPlayer(other)
			if other.Character then
				watch(other.Character) -- its Sounds were in the pass above
			end
		end
		table.insert(connections, Players.PlayerAdded:Connect(watchPlayer))
	else
		for _, connection in connections do
			connection:Disconnect()
		end
		connections = {}
		for group, volume in groupVolumes do
			pcall(function()
				group.Volume = volume
			end)
		end
		groupVolumes = {}
		for sound in routed do
			if sound.SoundGroup == muteGroup then
				pcall(function()
					sound.SoundGroup = nil
				end)
			end
		end
		routed = setmetatable({}, { __mode = "k" })
	end
end

return SoundMute
