--!nonstrict
-- The Settings SOUND toggle's session-local mute (design doc 4.33; docs/UI_FEEDBACK_SPEC.md 2). Lead 2026-11-30, audit
-- PERF-08 (design doc 7 "Performance budgets", streaming hook): no whole-game or whole-Workspace DescendantAdded hook.
-- Scripts cannot set a master volume, so muting works through SoundGroups (docs/BIOME_ENVIRONMENT_SPEC.md 6):
-- - once, at the click: every top SoundGroup (one not inside another SoundGroup) goes to Volume 0, which silences
--   every Sound in its chain; nested groups (BiomeEnvironment's crossfading AmbienceA / B) are left to their owner.
--   Every Sound with no SoundGroup joins SoundService.SoundMute (Volume 0). Sound.Volume is never written.
-- - while muted, the same for what is added to SoundService, PlayerGui and every player's character (Roblox's
--   RbxCharacterSounds remakes the footsteps on each spawn). A grouped Sound anywhere else is silent through its
--   group, and our world content carries one (Shared/SoundGroups), so a Sound streaming into Workspace needs no hook.
-- - characters: one hook set per character model, held weakly, dropped when the character is replaced (CharacterAdded
--   or Player.Character changing) or destroyed (Destroy disconnects it). Streaming: parts that stream into a character
--   fire its own DescendantAdded; a character model that streams back in is caught by its AncestryChanged (the same
--   instance; its Sounds are scanned again) or by Player.Character changing (a new instance). Nothing per streamed part.
-- - a top group whose Volume is written while muted keeps the new value for the unmute (a write of 0 fires no event while the group is at 0, so it is not seen) and stays at 0. Our own
--   writes are counted per group, since Workspace.SignalBehavior is Deferred and a flag would be clear by the time the
--   handler runs.
-- Unmuting puts back every group's Volume and takes SoundMute off the Sounds it was put on. A write that fails stays
-- recorded and is tried again at the next unmute.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local SoundGroups = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SoundGroups"))

local SoundMute = {}

local muted = false
local muteGroup = nil -- SoundService.SoundMute, Volume 0, made on the first mute
local groupVolumes = {} -- top SoundGroup -> its Volume to restore (kept over a failed restore)
local watched = {} -- top SoundGroup -> true: Volume handler connected this mute
local ownWrites = {} -- top SoundGroup -> our Volume writes its handler has not seen yet
local routed = setmetatable({}, { __mode = "k" }) -- Sound -> true: put in muteGroup by us (kept over a failed unmute)
local connections = {}
local characterHooks = setmetatable({}, { __mode = "k" }) -- character -> its connections
local playerCharacter = setmetatable({}, { __mode = "kv" }) -- Player -> the character hooked for it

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

local function writeZero(group)
	if group.Volume == 0 then
		return -- no change, no event
	end
	ownWrites[group] = (ownWrites[group] or 0) + 1
	if not pcall(function()
		group.Volume = 0
	end) then
		ownWrites[group] -= 1
	end
end

-- Every Volume event while muted: one of ours (it reads 0 and a write is pending) is skipped; any other is the game's
-- write and is recorded as the value to restore, 0 included, then the group goes back to 0.
local function onVolume(group)
	if not muted then
		return
	end
	local volume = group.Volume
	local pending = ownWrites[group] or 0
	if volume == 0 and pending > 0 then
		ownWrites[group] = pending - 1
		return
	end
	groupVolumes[group] = volume
	writeZero(group)
end

local function silenceGroup(group)
	if group == muteGroup or watched[group] then
		return
	end
	watched[group] = true
	local saved = groupVolumes[group]
	if saved == nil or group.Volume ~= 0 then -- a value left by a failed restore stays unless the group was written since
		groupVolumes[group] = group.Volume
	end
	table.insert(
		connections,
		group:GetPropertyChangedSignal("Volume"):Connect(function()
			onVolume(group)
		end)
	)
	writeZero(group)
end

local function apply(object)
	if not muted then -- a deferred handler queued just before the unmute
		return
	end
	if object:IsA("Sound") then
		local group = object.SoundGroup
		if group then
			pcall(silenceGroup, topGroup(group))
		else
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

local function scan(root)
	for _, object in root:GetDescendants() do
		apply(object)
	end
end

local function watch(container)
	table.insert(connections, container.DescendantAdded:Connect(apply))
end

-- A character model re-parented into the world (streamed back in whole): its Sounds came with it, so DescendantAdded
-- did not fire for them. Takes its arguments only, so the hook holds no reference to the character.
local function onCharacterAncestry(child, parent)
	if parent and child:IsDescendantOf(workspace) then
		scan(child)
	end
end

local function unhookCharacter(character)
	local hooks = characterHooks[character]
	if hooks then
		characterHooks[character] = nil
		for _, connection in hooks do
			connection:Disconnect()
		end
	end
end

local function hookCharacter(player, character, scanned)
	if not muted then
		return
	end
	local old = playerCharacter[player]
	if old and old ~= character then
		unhookCharacter(old) -- replaced: a respawn never adds a second hook set
	end
	playerCharacter[player] = character
	if not character or characterHooks[character] then
		return
	end
	if not scanned then
		scan(character)
	end
	characterHooks[character] = {
		character.DescendantAdded:Connect(apply), -- footsteps remade on spawn; parts streaming into the model
		character.AncestryChanged:Connect(onCharacterAncestry),
	}
end

local function watchPlayer(other, scanned)
	table.insert(
		connections,
		other.CharacterAdded:Connect(function(character)
			hookCharacter(other, character)
		end)
	)
	table.insert(
		connections,
		other:GetPropertyChangedSignal("Character"):Connect(function()
			hookCharacter(other, other.Character)
		end)
	)
	hookCharacter(other, other.Character, scanned)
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
		watched, ownWrites = {}, {}
		-- One pass over the game at the click, as the old mute did; no hook stays on it.
		scan(game)
		watch(SoundService)
		local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
		if playerGui then
			watch(playerGui)
		end
		for _, other in Players:GetPlayers() do
			watchPlayer(other, true) -- its character's Sounds were in the pass above
		end
		table.insert(
			connections,
			Players.PlayerAdded:Connect(function(other)
				watchPlayer(other, false)
			end)
		)
		table.insert(
			connections,
			Players.PlayerRemoving:Connect(function(other)
				local character = playerCharacter[other]
				playerCharacter[other] = nil
				if character then
					unhookCharacter(character)
				end
			end)
		)
	else
		for _, connection in connections do
			connection:Disconnect()
		end
		connections = {}
		for character in characterHooks do
			unhookCharacter(character)
		end
		table.clear(playerCharacter)
		watched, ownWrites = {}, {}
		for group, volume in groupVolumes do
			if pcall(function()
				group.Volume = volume
			end) then
				groupVolumes[group] = nil
			end
		end
		for sound in routed do
			-- A Sound moved off muteGroup by its owner since has nothing to undo; one whose write fails stays tracked
			local done = sound.SoundGroup ~= muteGroup or pcall(function()
				sound.SoundGroup = nil
			end)
			if done then
				routed[sound] = nil
			end
		end
	end
end

return SoundMute
