--!nonstrict
-- Gamepass ownership and the paid random items policy (docs/MONETIZATION_SPEC.md). Attributes, read by every service
-- and the client: Pass_<id> = true while owned; PaidRandomRestricted = true unless Roblox's policy says otherwise.
-- Ownership is never saved: Roblox owns it.
local MarketplaceService = game:GetService("MarketplaceService")
local PolicyService = game:GetService("PolicyService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Monetization = require(ReplicatedStorage.Shared.MonetizationConfig)

local PassService = {}
PassService.RETRY_SECONDS = 30

local function realOwnerCheck(player, gamepassId)
	return MarketplaceService:UserOwnsGamePassAsync(player.UserId, gamepassId)
end

local function realPolicy(player)
	return PolicyService:GetPolicyInfoForPlayerAsync(player)
end

local ownerCheck = realOwnerCheck
local policyRead = realPolicy

-- Test hooks, like ShopService.SetSave. nil puts the real one back.
function PassService.SetOwnerCheck(fn)
	ownerCheck = fn or realOwnerCheck
end

function PassService.SetPolicyRead(fn)
	policyRead = fn or realPolicy
end

function PassService.Owns(player, id)
	return player:GetAttribute("Pass_" .. id) == true
end

-- Paid luck is off until the policy says it is allowed: a failed read counts as restricted.
function PassService.PaidLuckAllowed(player)
	return player:GetAttribute("PaidRandomRestricted") == false
end

function PassService.ById(gamepassId)
	if type(gamepassId) ~= "number" or gamepassId <= 0 then
		return nil
	end
	for _, pass in Monetization.Gamepasses do
		if pass.GamepassId == gamepassId then
			return pass
		end
	end
	return nil
end

-- One lookup pass over the catalogue. A failed lookup changes nothing. Returns true when every lookup answered.
function PassService.Refresh(player)
	local answered = true
	for _, pass in Monetization.Gamepasses do
		if pass.GamepassId > 0 and not PassService.Owns(player, pass.Id) then
			local ok, owned = pcall(ownerCheck, player, pass.GamepassId)
			if not ok then
				answered = false
			elseif owned == true then
				player:SetAttribute("Pass_" .. pass.Id, true)
			end
		end
	end
	return answered
end

function PassService.RefreshPolicy(player)
	local ok, info = pcall(policyRead, player)
	if ok and type(info) == "table" and type(info.ArePaidRandomItemsRestricted) == "boolean" then
		player:SetAttribute("PaidRandomRestricted", info.ArePaidRandomItemsRestricted)
		return true
	end
	return false
end

function PassService.Setup(player)
	if player:GetAttribute("PaidRandomRestricted") == nil then
		player:SetAttribute("PaidRandomRestricted", true)
	end
end

local function onPlayer(player)
	PassService.Setup(player)
	-- VIP landing mid-session (a purchase, a late ownership check) updates the Sidekick summon costs it discounts.
	player:GetAttributeChangedSignal("Pass_vip"):Connect(function()
		local Sidekicks = require(script.Parent.SidekickService) -- at call time: SidekickService requires this module
		player:SetAttribute("SidekickCost1", Sidekicks.CostFor(player, 1))
		player:SetAttribute("SidekickCost10", Sidekicks.CostFor(player, 10))
	end)
	task.spawn(function()
		-- Wait for the save: the exclusive runner's grant must land after GachaService.Apply clears GachaData.
		while player.Parent and not player:GetAttribute("DataLoaded") and not player:GetAttribute("DataFailed") do
			task.wait(0.2)
		end
		local passes, policy = false, false
		while player.Parent and not (passes and policy) do
			passes = passes or PassService.Refresh(player)
			policy = policy or PassService.RefreshPolicy(player)
			if not (passes and policy) then
				task.wait(PassService.RETRY_SECONDS)
			end
		end
	end)
end

-- The PromptGamePassPurchaseFinished handler's body. The signal can be relayed by a client, so `purchased` alone never
-- grants: Roblox is asked (UserOwnsGamePassAsync, in a pcall) and only a true answer sets the pass. A failed lookup is
-- retried in the background every RETRY_SECONDS while the player is in the server, until Roblox answers
-- (docs/MONETIZATION_SPEC.md "Ownership"). Returns true if the pass is owned when the first answer comes back.
function PassService.PurchaseFinished(player, gamepassId, purchased)
	if purchased ~= true or typeof(player) ~= "Instance" then
		return false
	end
	local pass = PassService.ById(gamepassId)
	if not pass then
		return false
	end
	if PassService.Owns(player, pass.Id) then
		return true
	end
	local function ask()
		local ok, owned = pcall(ownerCheck, player, pass.GamepassId)
		if ok and owned == true and player.Parent then
			player:SetAttribute("Pass_" .. pass.Id, true)
		end
		return ok, ok and owned == true
	end
	local answered, owned = ask()
	if not answered then
		task.spawn(function()
			repeat
				task.wait(PassService.RETRY_SECONDS)
			until not player.Parent or PassService.Owns(player, pass.Id) or ask()
		end)
	end
	return owned
end

function PassService.Start()
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(PassService.PurchaseFinished)
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayer, player)
	end
end

return PassService
