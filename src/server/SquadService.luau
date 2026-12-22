--!nonstrict
-- Squad Bonus (design doc 4.50, docs/SQUAD_BONUS_SPEC.md): counts each player's Roblox friends in this server and keeps
-- the count, capped at GachaConfig.FRIEND_CAP, on the player as the attribute SquadFriends. GachaService.Luck reads it
-- (GachaConfig.SquadLuck). Nothing is saved. The same in both worlds.
-- Recounts: on PlayerAdded (the new player and everyone else), on PlayerRemoving (everyone else, never counting the
-- one leaving) and every REFRESH_SECONDS for everyone.
-- Player:IsFriendsWith yields and can fail: it runs in pcall and an error counts as "not a friend" for that count only.
-- A successful answer is cached per pair for the session (friendship is mutual) and dropped when either player leaves.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GachaConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GachaConfig"))

local SquadService = {}
SquadService.REFRESH_SECONDS = 60 -- proposed

local function realCheck(a, b)
	return a:IsFriendsWith(b.UserId)
end
local function realList()
	return Players:GetPlayers()
end
local friendCheck, playerList = realCheck, realList

-- cache[a][b] = true / false, kept both ways; weak keys so a destroyed player never pins memory
local cache = setmetatable({}, { __mode = "k" })
-- latest recount per player: an older recount that finishes later does not write
local generation = setmetatable({}, { __mode = "k" })

-- Test seams. fn(a, b) -> boolean (may error or yield); nil puts Player:IsFriendsWith back.
function SquadService.SetFriendCheck(fn)
	friendCheck = fn or realCheck
end
-- fn() -> { players }; nil puts Players:GetPlayers back.
function SquadService.SetPlayerList(fn)
	playerList = fn or realList
end
-- Forgets every cached answer.
function SquadService.Reset()
	table.clear(cache)
end

local function remember(a, b, value)
	cache[a] = cache[a] or setmetatable({}, { __mode = "k" })
	cache[b] = cache[b] or setmetatable({}, { __mode = "k" })
	cache[a][b] = value
	cache[b][a] = value
end

local function isFriend(a, b)
	local known = cache[a] and cache[a][b]
	if known ~= nil then
		return known
	end
	local ok, answer = pcall(friendCheck, a, b)
	if not ok then
		return false -- an error counts as not a friend, and is asked again next time
	end
	local value = answer == true
	-- a player who left while the check yielded is not cached (Forget already ran for them)
	if a.Parent ~= nil and b.Parent ~= nil then
		remember(a, b, value)
	end
	return value
end

-- Whether `a` and `b` are Roblox friends (the same cached check as the count). Yields. Relay invites (design doc 4.57).
function SquadService.IsFriend(a, b)
	return a ~= b and isFriend(a, b)
end

-- The number of `player`'s friends in the server, not capped. `leaving` (optional) is never counted. Yields.
function SquadService.Count(player, leaving)
	local count = 0
	for _, other in playerList() do
		if other ~= player and other ~= leaving and isFriend(player, other) then
			count += 1
		end
	end
	return count
end

-- Recounts `player` and sets SquadFriends (capped). Yields.
function SquadService.Recount(player, leaving)
	local mine = (generation[player] or 0) + 1
	generation[player] = mine
	local count = SquadService.Count(player, leaving)
	if generation[player] == mine and player ~= leaving then
		player:SetAttribute("SquadFriends", math.min(count, GachaConfig.FRIEND_CAP))
	end
end

local function recountOthers(except, leaving)
	for _, other in playerList() do
		if other ~= except and other ~= leaving then
			SquadService.Recount(other, leaving)
		end
	end
end

-- A player joined: their count (the attribute is first written when it finishes; missing reads as 0), then
-- everyone else's.
function SquadService.OnAdded(player)
	SquadService.Recount(player)
	recountOthers(player)
end

-- A player is leaving: everyone else is recounted without them, and their cache rows go.
function SquadService.OnRemoving(player)
	recountOthers(player, player)
	local row = cache[player]
	if row then
		for other in row do
			if cache[other] then
				cache[other][player] = nil
			end
		end
		cache[player] = nil
	end
	generation[player] = nil
end

function SquadService.Start()
	Players.PlayerAdded:Connect(function(player)
		task.spawn(SquadService.OnAdded, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		task.spawn(SquadService.OnRemoving, player)
	end)
	for _, player in playerList() do
		task.spawn(SquadService.OnAdded, player)
	end
	task.spawn(function()
		while true do
			task.wait(SquadService.REFRESH_SECONDS)
			for _, player in playerList() do
				task.spawn(SquadService.Recount, player)
			end
		end
	end)
end

return SquadService
