--!nonstrict
-- lead 2026-11-30: the mute's implementation limit; every Sound our content makes carries a SoundGroup
-- (BIOME_ENVIRONMENT_SPEC 6). Client/SoundMute silences a Sound through its SoundGroup, or because it sits under
-- SoundService, PlayerGui or a character; an ungrouped Sound made at runtime in plain Workspace is not silenced. This
-- guard fails when one appears, so the limit can not break silently. The offline half is tools/lune/sound_group_check
-- (shipped models and the source's Sound creation sites); this half walks the live server Workspace (Studio only).
--   sound_groups_live: SoundService.WorldSfx exists; after join (and TerrainReady) every Sound in Workspace outside a
--     player character has a SoundGroup; then Scenarios.race runs (the existing race fixture: built test tracks and
--     a RaceService run) while every Sound added to Workspace is recorded, and each recorded one, and every Sound in
--     Workspace after the race, has a SoundGroup. Offenders are reported by full path.
-- Not covered here: Sounds a client makes (the server can not see them; the offline check reads their source).
local H = require(script.Parent.AcceptanceSupport)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Tests = {}

Tests.JOIN_WAIT = 30 -- s for a player with a character
Tests.TERRAIN_WAIT = 120 -- s for TerrainReady (PerfAuditTests.TERRAIN_WAIT)
Tests.LIST_MAX = 12 -- offenders shown in a check's value

local function until_(seconds, fn)
	local t0 = os.clock()
	while not fn() and os.clock() - t0 < seconds do
		task.wait(0.25)
	end
	return fn()
end

local function inCharacter(object)
	local model = object:FindFirstAncestorWhichIsA("Model")
	while model do
		if Players:GetPlayerFromCharacter(model) then
			return true
		end
		model = model:FindFirstAncestorWhichIsA("Model")
	end
	return false
end

local function ungrouped(sound)
	return sound:IsA("Sound") and sound.SoundGroup == nil and sound:IsDescendantOf(Workspace) and not inCharacter(sound)
end

local function shown(list)
	if #list == 0 then
		return "none"
	end
	local out = table.move(list, 1, math.min(#list, Tests.LIST_MAX), 1, {})
	return ("%d: %s%s"):format(#list, table.concat(out, ", "), #list > Tests.LIST_MAX and ", ..." or "")
end

local function walk()
	local wrong = {}
	for _, object in Workspace:GetDescendants() do
		if object:IsA("Sound") and ungrouped(object) then
			table.insert(wrong, object:GetFullName())
		end
	end
	return wrong
end

function Tests.sound_groups_live()
	local r, flag = H.report("sound_groups_live")
	local world = SoundService:FindFirstChild("WorldSfx")
	flag("world_sfx_group_exists", world ~= nil and world:IsA("SoundGroup"), world and world.ClassName or "missing")

	local joined = until_(Tests.JOIN_WAIT, function()
		for _, player in Players:GetPlayers() do
			if player.Character then
				return true
			end
		end
		return false
	end)
	flag("sound_groups_player_joined", joined == true, #Players:GetPlayers())
	if ReplicatedStorage:GetAttribute("TerrainReady") ~= nil then
		local ready = until_(Tests.TERRAIN_WAIT, function()
			return ReplicatedStorage:GetAttribute("TerrainReady") == true
		end)
		flag("sound_groups_terrain_ready", ready == true)
	end
	local atJoin = walk()
	flag("sound_groups_after_join", #atJoin == 0, shown(atJoin), "none")

	-- A race through the existing fixture; a Sound made during it may be gone before the walk after, so every one
	-- added to Workspace is recorded as it arrives (deferred: its SoundGroup is read a frame later, as a client hears it)
	local added, seen = {}, 0
	local conn = Workspace.DescendantAdded:Connect(function(object)
		if object:IsA("Sound") then
			seen += 1
			task.defer(function()
				if object.Parent and ungrouped(object) then
					table.insert(added, object:GetFullName())
				end
			end)
		end
	end)
	local Scenarios = require(script.Parent.Scenarios)
	local ok, raceResult = pcall(Scenarios.race)
	conn:Disconnect()
	task.wait(0.1)
	local raced = ok and type(raceResult) == "table"
	flag("sound_groups_race_ran", raced, ok and "ran" or tostring(raceResult))
	flag("sound_groups_made_during_race", #added == 0, shown(added) .. " (of " .. seen .. " added)", "none")
	local afterRace = walk()
	flag("sound_groups_after_race", #afterRace == 0, shown(afterRace), "none")
	return r
end

return Tests
