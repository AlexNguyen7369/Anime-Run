--!nonstrict
-- Ascension (design doc 4.52, owner 2026-12-09; docs/ASCENSION_SPEC.md): from rebirth 20 a player may Ascend. The server
-- decides: the rebirth level and Money go to 0, the rank and Ascension points go up by one, everything else stays.
-- Attributes (replicated): Ascension, AscensionPoints, RebirthBest (the highest rebirth level ever reached).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.AscensionConfig)
local RebirthConfig = require(Shared.RebirthConfig)
local AnalyticsEvents = require(script.Parent.AnalyticsEvents) -- design doc 7 "Analytics": never blocks or fails an action

local AscensionService = {}
AscensionService.REMOTE_COOLDOWN = Config.REMOTE_COOLDOWN
AscensionService.PERK_COOLDOWN = Config.PERK_COOLDOWN
local lastRequest = setmetatable({}, { __mode = "k" })
local lastPerkRequest = setmetatable({}, { __mode = "k" })

-- Defaults for a player with no save applied yet (idempotent).
function AscensionService.Setup(player)
	if player:GetAttribute("Ascension") == nil then
		player:SetAttribute("Ascension", 0)
	end
	if player:GetAttribute("AscensionPoints") == nil then
		player:SetAttribute("AscensionPoints", 0)
	end
	if player:GetAttribute("RebirthBest") == nil then
		player:SetAttribute("RebirthBest", RebirthConfig.CleanLevel(player:GetAttribute("RebirthLevel")))
	end
	if player:GetAttribute("AscensionSpent") == nil then
		player:SetAttribute("AscensionSpent", 0)
	end
end

-- From a save (RebirthService.Apply calls it before the stat points are counted). Old saves: RebirthBest = the saved
-- rebirth level, the others 0 (DD 4.52); RebirthBest is never below the level.
function AscensionService.Apply(player, saved)
	saved = type(saved) == "table" and saved or {}
	player:SetAttribute("Ascension", Config.CleanRank(saved.Ascension))
	player:SetAttribute("AscensionPoints", Config.CleanCount(saved.AscensionPoints))
	player:SetAttribute("RebirthBest", RebirthConfig.Best(saved.RebirthBest, saved.RebirthLevel))
end

-- The save's three keys, from the attributes (PlayerData writes them beside RebirthLevel).
function AscensionService.Snapshot(player)
	return {
		Ascension = Config.CleanRank(player:GetAttribute("Ascension")),
		AscensionPoints = Config.CleanCount(player:GetAttribute("AscensionPoints")),
		RebirthBest = RebirthConfig.Best(player:GetAttribute("RebirthBest"), player:GetAttribute("RebirthLevel")),
	}
end

-- RebirthService.Rebirth: RebirthBest follows a new rebirth level up, never down.
function AscensionService.RaiseBest(player)
	local best = RebirthConfig.Best(player:GetAttribute("RebirthBest"), player:GetAttribute("RebirthLevel"))
	if player:GetAttribute("RebirthBest") ~= best then
		player:SetAttribute("RebirthBest", best)
	end
end

-- Perks (design doc 4.52 perk list, owner 2026-12-16; docs/ASCENSION_SPEC.md section 11). Attributes: AscensionPerk_<id>
-- (times bought, nil at 0), AscensionSpent, and Own<Kind>_<id> = 1 for an owned Ascension trail (MarketConfig.Copies).
local function perkAttr(id)
	return "AscensionPerk_" .. id
end

local function ownedPerks(player)
	local owned = {}
	for _, perk in Config.PERKS do
		local n = Config.CleanCount(player:GetAttribute(perkAttr(perk.Id)))
		if n > 0 then
			owned[perk.Id] = math.min(n, perk.Max)
		end
	end
	return owned
end
AscensionService.OwnedPerks = ownedPerks

-- Extra character Bag spaces (GachaService.BagCap).
function AscensionService.BagBonus(player)
	return Config.BagBonus(ownedPerks(player))
end

local function setPerk(player, perk, n)
	player:SetAttribute(perkAttr(perk.Id), n > 0 and n or nil)
	if perk.Kind == "Trail" then
		player:SetAttribute("Own" .. perk.Kind .. "_" .. perk.Id, n > 0 and 1 or nil)
		if n == 0 then -- a trail no longer owned comes off every slot
			local MarketConfig = require(Shared.MarketConfig)
			for slot = 1, MarketConfig.SLOTS do
				local attribute = MarketConfig.SlotAttribute(slot, perk.Kind)
				if player:GetAttribute(attribute) == perk.Id then
					player:SetAttribute(attribute, nil)
				end
			end
		end
	end
end

local function refreshBag(player)
	if player:FindFirstChild("GachaData") then
		require(script.Parent.GachaService).RefreshBag(player)
	end
end

-- From a save (PlayerData calls it before GachaService.Apply and MarketService.Apply, so the Bag cap and an equipped
-- Ascension trail see the perks). A save without AscensionPerks (VERSION 20 and older) starts empty (DD 4.52).
function AscensionService.ApplyPerks(player, saved)
	saved = type(saved) == "table" and saved or {}
	local perks = Config.CleanPerks(saved.AscensionPerks)
	for _, perk in Config.PERKS do
		setPerk(player, perk, perks.Owned[perk.Id] or 0)
	end
	player:SetAttribute("AscensionSpent", perks.Spent)
	refreshBag(player)
end

-- The save's AscensionPerks value, from the attributes.
function AscensionService.PerksSnapshot(player)
	local owned = ownedPerks(player)
	return Config.CleanPerks({ Spent = player:GetAttribute("AscensionSpent"), Owned = owned })
end

-- The perk buy remote (docs/ASCENSION_SPEC.md 11.3). Returns true, newCount or false, reason. Points never refund.
function AscensionService.BuyPerk(player, id)
	local R = Config.Reasons
	local now = os.clock()
	if lastPerkRequest[player] and now - lastPerkRequest[player] < AscensionService.PERK_COOLDOWN then
		return false, R.Wait
	end
	lastPerkRequest[player] = now
	if player:GetAttribute("DataFailed") or not player:GetAttribute("DataLoaded") then
		return false, R.NotLoaded
	end
	if player:GetAttribute("Travelling") == true then
		return false, R.Travelling
	end
	local perk = Config.Perk(id)
	local count = perk and Config.CleanCount(player:GetAttribute(perkAttr(perk.Id))) or 0
	local points = Config.CleanCount(player:GetAttribute("AscensionPoints"))
	local allowed, reason = Config.CanBuyPerk(points, count, id)
	if not allowed then
		return false, reason
	end
	player:SetAttribute("AscensionPoints", points - perk.Cost)
	player:SetAttribute("AscensionSpent", Config.CleanCount(player:GetAttribute("AscensionSpent")) + perk.Cost)
	setPerk(player, perk, count + 1)
	if perk.Kind == "Bag" then
		refreshBag(player)
	end
	return true, count + 1
end

-- The Ascend remote (docs/ASCENSION_SPEC.md "Remote"). Arguments are ignored. Returns true, newRank or false, reason.
function AscensionService.Ascend(player)
	local R = Config.Reasons
	local now = os.clock()
	if lastRequest[player] and now - lastRequest[player] < AscensionService.REMOTE_COOLDOWN then
		return false, R.Wait
	end
	lastRequest[player] = now
	if player:GetAttribute("DataFailed") or not player:GetAttribute("DataLoaded") then
		return false, R.NotLoaded
	end
	if player:GetAttribute("Travelling") == true then
		return false, R.Travelling -- Server/WorldTravel's freeze: a frozen player gains nothing
	end
	if player:GetAttribute("AutoRacing") == true then
		return false, R.AutoRacing
	end
	local folder = player:FindFirstChild("leaderstats")
	local money = folder and folder:FindFirstChild("Money")
	if not money then
		return false, R.NotReady
	end
	local level = RebirthConfig.CleanLevel(player:GetAttribute("RebirthLevel"))
	if level < RebirthConfig.MAX_LEVEL then
		return false, R.NotMax
	end
	local rank = Config.CleanRank(player:GetAttribute("Ascension"))
	if rank >= Config.MAX_RANK then
		return false, R.MaxRank
	end
	AscensionService.RaiseBest(player) -- before the level goes to 0
	local taken = money.Value -- the balance the reset takes: the Ascension's Money sink (docs/ANALYTICS_SPEC.md)
	money.Value = 0
	player:SetAttribute("RebirthLevel", 0)
	player:SetAttribute("Ascension", rank + 1)
	player:SetAttribute(
		"AscensionPoints",
		Config.CleanCount(player:GetAttribute("AscensionPoints")) + Config.POINTS_PER_ASCENSION
	)
	-- required lazily (GachaService loads after this module in some start orders)
	local gacha = require(script.Parent.GachaService)
	gacha.RefreshPoints(player) -- unchanged: stat points come from RebirthBest
	gacha.RefreshMultipliers(player) -- the rebirth Luck total of level 0
	AnalyticsEvents.Ascended(player, rank + 1, taken)
	return true, rank + 1
end

function AscensionService.Start()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
	remotes.Name = "Remotes"
	remotes.Parent = ReplicatedStorage
	local remote = remotes:FindFirstChild(Config.REMOTE) or Instance.new("RemoteFunction")
	remote.Name = Config.REMOTE
	remote.Parent = remotes
	remote.OnServerInvoke = function(player)
		return AscensionService.Ascend(player) -- whatever else the client sent is dropped
	end
	local perkRemote = remotes:FindFirstChild(Config.PERK_REMOTE) or Instance.new("RemoteFunction")
	perkRemote.Name = Config.PERK_REMOTE
	perkRemote.Parent = remotes
	perkRemote.OnServerInvoke = function(player, id)
		return AscensionService.BuyPerk(player, id) -- the id only; anything else is dropped
	end
	Players.PlayerAdded:Connect(AscensionService.Setup)
	for _, player in Players:GetPlayers() do
		AscensionService.Setup(player)
	end
end

return AscensionService
