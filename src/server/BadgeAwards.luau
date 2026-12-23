--!nonstrict
-- Milestone badges (design doc 4.51, docs/BADGES_SPEC.md): each awarded once by the server, in both worlds. Gameplay services
-- call the triggers below; nothing here yields them: every Roblox call runs in task.spawn and inside pcall. An id of 0
-- (Shared/BadgeConfig) is never awarded. A failed award marks nothing, so the next trigger retries it.
-- Per server session and UserId: what the player is known to own (UserHasBadgeAsync asked once per badge, or an award that
-- went through) and the awards in flight. Dropped when the player leaves.
-- Tests inject an adapter (SetAdapter) in place of BadgeService: { Has = fn(userId, badgeId), Award = fn(userId, badgeId) }.
-- A real new award (AwardBadge returned true) tells that player's client: Remotes.BadgeAwarded:FireClient(player, key), so
-- Client/AudioMoments plays MetaBadge (DD 4.58, docs/AUDIO_SPEC.md 4.2). Never for a badge already owned, a failed award or
-- a repeated trigger. Server to client only: no OnServerEvent handler.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BadgeConfig = require(Shared.BadgeConfig)
local CharacterCatalog = require(Shared.CharacterCatalog)
local WorldConfig = require(Shared.WorldConfig)
local RebirthConfig = require(Shared.RebirthConfig)

-- The rebirth level the Reborn badge reads (design doc 4.52): the highest ever reached (RebirthBest)
local function rebirthBest(player)
	return RebirthConfig.Best(player:GetAttribute("RebirthBest"), player:GetAttribute("RebirthLevel"))
end

local BadgeAwards = {}

BadgeAwards.REMOTE = "BadgeAwarded" -- RemoteEvent in ReplicatedStorage.Remotes, made by Server/Main at start

-- Tells `player`'s client that badge `key` was just awarded. Test seam: replace to record (fake players are no Players).
function BadgeAwards.Notify(player, key)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local remote = remotes and remotes:FindFirstChild(BadgeAwards.REMOTE)
	if remote and remote:IsA("RemoteEvent") and typeof(player) == "Instance" and player:IsA("Player") then
		remote:FireClient(player, key)
	end
end

local function badgeService()
	return game:GetService("BadgeService")
end
local ROBLOX = {
	Has = function(userId, badgeId)
		return badgeService():UserHasBadgeAsync(userId, badgeId)
	end,
	Award = function(userId, badgeId)
		return badgeService():AwardBadge(userId, badgeId)
	end,
}
local adapter = ROBLOX

local has = {} -- userId -> { [badgeId] = true/false }: Roblox's answer, cached for the session
local inFlight = {} -- userId -> { [badgeId] = true }

-- nil puts BadgeService back.
function BadgeAwards.SetAdapter(fake)
	adapter = fake or ROBLOX
end

function BadgeAwards.ResetSession()
	table.clear(has)
	table.clear(inFlight)
end

-- A real Player's UserId, or a test fake's UserId attribute (AcceptanceSupport.player); nil for anything else.
local function userIdOf(player)
	if typeof(player) ~= "Instance" then
		return nil
	end
	if player:IsA("Player") then
		return player.UserId
	end
	local id = player:GetAttribute("UserId")
	return type(id) == "number" and id or nil
end

-- `cache` is the player's has[] row, held so a leave during the calls never breaks them
local function run(cache, userId, badgeId, player, key)
	local known = cache[badgeId]
	if known == nil then
		local ok, owned = pcall(adapter.Has, userId, badgeId)
		if not ok then
			return -- not cached: the next trigger asks again
		end
		known = owned == true
		cache[badgeId] = known
	end
	if known then
		return
	end
	local ok, awarded = pcall(adapter.Award, userId, badgeId)
	if ok and awarded == true then
		cache[badgeId] = true
		local told, err = pcall(BadgeAwards.Notify, player, key)
		if not told then
			warn("BadgeAwards: notify failed: " .. tostring(err))
		end
	elseif not ok then
		warn("BadgeAwards: award failed, retried on the next trigger: " .. tostring(awarded))
	end
end

-- Awards `key` to `player` unless its id is 0, the session knows it is owned, or an award is already in flight. Never yields.
function BadgeAwards.Award(player, key)
	local badgeId = BadgeConfig.Id(key)
	local userId = badgeId > 0 and userIdOf(player)
	if not userId then
		return
	end
	has[userId] = has[userId] or {}
	inFlight[userId] = inFlight[userId] or {}
	if has[userId][badgeId] == true or inFlight[userId][badgeId] then
		return
	end
	local cache, flying = has[userId], inFlight[userId]
	flying[badgeId] = true
	task.spawn(function()
		local ok, err = pcall(run, cache, userId, badgeId, player, key)
		if not ok then
			warn("BadgeAwards: " .. tostring(err))
		end
		flying[badgeId] = nil
	end)
end

-- Server/RaceService: an NPC race won on track `trackNumber` of this world.
function BadgeAwards.RaceWon(player, trackNumber)
	BadgeAwards.Award(player, "FirstVictory")
	if WorldConfig.Id == 1 and type(trackNumber) == "number" and trackNumber >= BadgeConfig.TRACK_TEN then
		BadgeAwards.Award(player, "TrackTenChampion")
	end
end

-- Server/RebirthService: a rebirth went through.
function BadgeAwards.Rebirthed(player)
	if rebirthBest(player) >= 1 then -- DD 4.52: the highest rebirth ever reached
		BadgeAwards.Award(player, "Reborn")
	end
end

-- Server/BossEventService: the boss was defeated; `players` were in the event at that moment.
function BadgeAwards.BossDefeated(players)
	for _, player in players do
		BadgeAwards.Award(player, "BossBreaker")
	end
end

local function isMythicRoll(id)
	local spec = type(id) == "string" and CharacterCatalog.Get(id)
	return spec ~= nil and spec.Rollable == true and spec.Rarity == "Mythic"
end

-- Server/GachaService: a character roll gave `id` (kept or auto sold). Sidekick summons never come here.
function BadgeAwards.Rolled(player, id)
	if isMythicRoll(id) then
		BadgeAwards.Award(player, "MythicPull")
	end
end

-- The join check (design doc 4.51): what the loaded save already shows, plus arriving in World 2 and a squad already here.
function BadgeAwards.JoinCheck(player)
	if rebirthBest(player) >= 1 then -- DD 4.52: the highest rebirth ever reached
		BadgeAwards.Award(player, "Reborn")
	end
	-- World 2's BestTrack is its own; PlayerData mirrors World 1's as World1BestTrack (as Server/WorldTravel.World1Best)
	local world1Best = tonumber(player:GetAttribute(WorldConfig.Id == 1 and "BestTrack" or "World1BestTrack")) or 0
	if world1Best >= BadgeConfig.TRACK_TEN then
		BadgeAwards.Award(player, "TrackTenChampion")
	end
	local data = player:FindFirstChild("GachaData")
	for _, entry in data and data:GetChildren() or {} do
		if isMythicRoll(entry.Name) then
			BadgeAwards.Award(player, "MythicPull")
			break
		end
	end
	if WorldConfig.Id == 2 then
		BadgeAwards.Award(player, "RiftWalker")
	end
	if (tonumber(player:GetAttribute("SquadFriends")) or 0) > 0 then
		BadgeAwards.Award(player, "SquadUp")
	end
end

-- Follows one player: the join check once the save is loaded, Squad Up when SquadFriends (design doc 4.50) goes above 0.
function BadgeAwards.Watch(player)
	local function loaded()
		if player:GetAttribute("DataLoaded") == true then
			BadgeAwards.JoinCheck(player)
		end
	end
	player:GetAttributeChangedSignal("DataLoaded"):Connect(loaded)
	player:GetAttributeChangedSignal("SquadFriends"):Connect(function()
		if (tonumber(player:GetAttribute("SquadFriends")) or 0) > 0 then
			BadgeAwards.Award(player, "SquadUp")
		end
	end)
	loaded()
end

-- The player left: their session cache goes.
function BadgeAwards.Forget(player)
	local userId = userIdOf(player)
	if userId then
		has[userId] = nil
		inFlight[userId] = nil
	end
end

function BadgeAwards.Start()
	Players.PlayerAdded:Connect(BadgeAwards.Watch)
	for _, player in Players:GetPlayers() do
		BadgeAwards.Watch(player)
	end
	Players.PlayerRemoving:Connect(BadgeAwards.Forget)
end

return BadgeAwards
