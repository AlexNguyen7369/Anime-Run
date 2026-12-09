--!nonstrict
-- Robux developer-product receipts and redeem codes (docs/MONETIZATION_SPEC.md). Both grant potions only, through
-- BoostService; neither ever touches Money. The offline-reward double (docs/OFFLINE_DOUBLE_SPEC.md) doubled offline
-- Speed; there is no Speed stat since 2026-11-01 (design doc 4.13), so it never grants anything.
-- Also the paid boss spawn (docs/BOSS_EVENT_SPEC.md "Paid spawn") and gem packs (docs/SIDEKICK_SPEC.md). Contract: Server/ServerTest/BossPaidTests.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local PolicyService = game:GetService("PolicyService")

local Monetization = require(ReplicatedStorage.Shared.MonetizationConfig)
local AnalyticsEvents = require(script.Parent.AnalyticsEvents) -- design doc 7 "Analytics": never blocks or fails an action
local CodeConfig = require(script.Parent.CodeConfig)
local BoostService = require(script.Parent.BoostService)
local MoneyService = require(script.Parent.MoneyService)

local ShopService = {}
ShopService.MAX_RECEIPTS = 100
ShopService.CODE_COOLDOWN = 2
ShopService.MAX_CODE_LENGTH = 32

local PAID_COOLDOWN = 0.25 -- s between presses of the paid remotes
local COMING_SOON = "Coming soon"
local RESTRICTED = "Not available on your account"

-- [player] = { Receipts = { id, ... }, Codes = { [CODE] = true } }. Weak keys (lifecycle audit LC-09 / C-10): a player's
-- state goes when nothing holds the Player any more, so never before the leave save, which holds it until it has written.
local state = setmetatable({}, { __mode = "k" })
local processing = {} -- [purchaseId] = true while a receipt is being granted
local unsaved = {} -- [purchaseId] = true: granted and recorded in this session, but no save has confirmed it yet
local lastRedeem = setmetatable({}, { __mode = "k" })
local saveFn = nil
local playerSource, promptFn, policyFn = nil, nil, nil
local creditsInFlight = setmetatable({}, { __mode = "k" }) -- [player] = boss receipts whose save has not finished
-- [player] = { [purchaseId] = true }: boss credits granted whose save failed. Not spendable until a save holds them,
-- so one purchase never starts two events (docs/BOSS_EVENT_SPEC.md "A receipt commits a saved BossCredit", BOSS-02).
local unsavedCredits = setmetatable({}, { __mode = "k" })
local function unsavedCreditCount(player)
	local n = 0
	for _ in unsavedCredits[player] or {} do
		n += 1
	end
	return n
end
local lastPaidPress = setmetatable({}, { __mode = "k" })

local function stateFor(player)
	local s = state[player]
	if not s then
		s = { Receipts = {}, Codes = {} }
		state[player] = s
	end
	return s
end

local function loaded(player)
	return player:GetAttribute("DataLoaded") == true
		and not player:GetAttribute("DataFailed")
		and player:GetAttribute("Travelling") ~= true -- Server/WorldTravel: a receipt waits for the next session
end

local function playerData()
	return require(script.Parent.PlayerData) -- lazy: PlayerData requires this module
end

local function save(player)
	if saveFn then
		return saveFn(player)
	end
	return playerData().Save(player)
end

local function grant(player, grants, sign)
	for id, count in grants do
		BoostService.Add(player, id, sign * count)
	end
end

function ShopService.SetSave(fn)
	saveFn = fn
end

function ShopService.SetPlayers(source)
	playerSource = source
end

function ShopService.SetPrompt(fn)
	promptFn = fn
end

function ShopService.SetPolicy(fn)
	policyFn = fn
end

local function bossEvents()
	return require(script.Parent.BossEventService) -- lazy: it requires PlayerData, which requires this module
end

function ShopService.Product(productId)
	if type(productId) ~= "number" or productId <= 0 then
		return nil
	end
	for _, product in Monetization.Products do
		if product.ProductId == productId then
			return product
		end
	end
	return nil
end

function ShopService.Apply(player, data)
	data = type(data) == "table" and data or {}
	local s = stateFor(player)
	s.Receipts, s.Codes = {}, {}
	if type(data.Receipts) == "table" then
		for _, id in data.Receipts do
			if type(id) == "string" and id ~= "" then
				table.insert(s.Receipts, id)
			end
		end
		while #s.Receipts > ShopService.MAX_RECEIPTS do
			table.remove(s.Receipts, 1)
		end
	end
	if type(data.Codes) == "table" then
		for _, code in data.Codes do
			if type(code) == "string" and code ~= "" then
				s.Codes[string.upper(code)] = true
			end
		end
	end
end

function ShopService.Snapshot(player)
	local s = stateFor(player)
	local codes = {}
	for code in s.Codes do
		table.insert(codes, code)
	end
	table.sort(codes)
	return { Receipts = table.clone(s.Receipts), Codes = codes }
end

-- Applies a receipt once: the purchase id is recorded, give() grants (false = can not grant now), then both are saved.
-- A refusal drops the id. A failed save keeps both the grant and the id: every later save writes them together, and
-- Roblox's retry is answered by a new save (nothing is taken back, so spending during the save can not duplicate it).
local function commit(player, purchaseId, give)
	processing[purchaseId] = true
	local s = stateFor(player)
	table.insert(s.Receipts, purchaseId)
	local dropped = nil
	if #s.Receipts > ShopService.MAX_RECEIPTS then
		dropped = table.remove(s.Receipts, 1)
	end
	local function forget()
		processing[purchaseId] = nil
		local at = table.find(s.Receipts, purchaseId)
		if at then
			table.remove(s.Receipts, at)
		end
		if dropped then
			table.insert(s.Receipts, 1, dropped)
		end
	end
	local called, given = pcall(give)
	if not (called and given) then
		forget()
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local ok, saved = pcall(save, player)
	processing[purchaseId] = nil
	if ok and saved then
		unsaved[purchaseId] = nil
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	unsaved[purchaseId] = true
	return Enum.ProductPurchaseDecision.NotProcessedYet
end

-- Offline double receipt: there is no offline Speed to double since 2026-11-01 (design doc 4.13) and no offline
-- workshop credit since 2026-11-03 (4.19), so the grant always refuses (NotProcessedYet). The product is not on sale (ProductId 0).
local function processOfflineDouble(player, purchaseId)
	return commit(player, purchaseId, function()
		return false
	end)
end

-- Takes one saved credit and starts the event. A failed save of the use is not undone: the event runs, and at worst a crash before the
-- next save gives the credit back, so a paid start is never lost.
function ShopService.UseBossCredit(player)
	if not loaded(player) then
		return false, "Data not loaded"
	end
	if creditsInFlight[player] then
		return false, "Please wait" -- a credit whose save may still fail can not be spent
	end
	local credit = player:GetAttribute("BossCredit") or 0
	if credit < 1 then
		return false, "No boss credit"
	end
	if credit - unsavedCreditCount(player) < 1 then
		-- Only credits no save holds yet: one new save that holds them makes them spendable (Roblox's retry is then
		-- granted at once); a failed one keeps them waiting.
		local ok, saved = pcall(save, player)
		if not (ok and saved) then
			return false, "Please wait"
		end
		for purchaseId in unsavedCredits[player] or {} do
			unsaved[purchaseId] = nil
		end
		unsavedCredits[player] = nil
	end
	if #bossEvents().AutoTeam(player) == 0 then
		return false, "Needs a Sidekick" -- locked out of the event (design doc 4.37), so the credit stays saved
	end
	local started, reason = bossEvents().Start("Paid")
	if not started then
		return false, reason
	end
	player:SetAttribute("BossCredit", credit - 1)
	pcall(save, player)
	return true
end

-- The credit is saved with its purchase id first; only then may it start an event. A busy server keeps it as "Boss ready".
local function processBoss(player, purchaseId)
	creditsInFlight[player] = (creditsInFlight[player] or 0) + 1
	local decision = commit(player, purchaseId, function()
		player:SetAttribute("BossCredit", (player:GetAttribute("BossCredit") or 0) + 1)
		return true
	end)
	creditsInFlight[player] = creditsInFlight[player] > 1 and creditsInFlight[player] - 1 or nil
	if unsaved[purchaseId] then
		unsavedCredits[player] = unsavedCredits[player] or {}
		unsavedCredits[player][purchaseId] = true
	end
	if decision == Enum.ProductPurchaseDecision.PurchaseGranted then
		ShopService.UseBossCredit(player)
	end
	return decision
end

local function processGems(player, purchaseId, pack)
	return commit(player, purchaseId, function()
		local added = MoneyService.AddGems(player, pack.Gems)
		if added ~= nil then -- once per receipt: a repeat of a granted receipt never reaches here
			AnalyticsEvents.Source(player, AnalyticsEvents.GEMS, pack.Gems, AnalyticsEvents.T.IAP, pack.Id)
		end
		return added ~= nil
	end)
end

function ShopService.ProcessReceipt(info)
	local giftDecision = require(script.Parent.GiftService).ProcessReceipt(info)
	if giftDecision then
		return giftDecision
	end
	local doubleId = Monetization.OfflineDouble.ProductId
	local isDouble = doubleId > 0 and info.ProductId == doubleId
	local bossId = Monetization.BossSpawn.ProductId
	local isBoss = bossId > 0 and info.ProductId == bossId
	local pack = nil
	for _, candidate in Monetization.GemPacks do
		if candidate.ProductId > 0 and candidate.ProductId == info.ProductId then
			pack = candidate
		end
	end
	local product = ShopService.Product(info.ProductId)
	local player = (playerSource or Players):GetPlayerByUserId(info.PlayerId)
	if not (isDouble or isBoss or pack or (product and product.Grants)) or not player or not loaded(player) then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local purchaseId = tostring(info.PurchaseId)
	-- In flight first: the id is recorded before its save finishes, and that save may still fail.
	if processing[purchaseId] then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local s = stateFor(player)
	if table.find(s.Receipts, purchaseId) then
		if unsaved[purchaseId] then
			-- Granted here before, its save failed: granted once a save holds it
			processing[purchaseId] = true
			local ok, saved = pcall(save, player)
			processing[purchaseId] = nil
			if not (ok and saved) then
				return Enum.ProductPurchaseDecision.NotProcessedYet
			end
			unsaved[purchaseId] = nil
			if unsavedCredits[player] then
				unsavedCredits[player][purchaseId] = nil
			end
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	if isDouble then
		return processOfflineDouble(player, purchaseId)
	end
	-- A receipt is honoured whatever the policy or the Sidekicks say now: Roblox has taken the Robux.
	if isBoss then
		return processBoss(player, purchaseId)
	end
	if pack then
		return processGems(player, purchaseId, pack)
	end
	return commit(player, purchaseId, function()
		grant(player, product.Grants, 1)
		return true
	end)
end

-- Publishes PaidRandomRestricted. An unclear answer counts as restricted: design doc section 6. A failed read keeps the
-- last known answer (docs/MONETIZATION_SPEC.md: "A failed read counts as restricted until a retry succeeds"; Server/
-- PassService owns the join read and its retries): with none yet it counts as restricted, and it never switches a
-- successful "allowed" off (rules audit ECON-15).
local function isRestricted(player)
	local ok, policy = pcall(function()
		if policyFn then
			return policyFn(player)
		end
		return PolicyService:GetPolicyInfoForPlayerAsync(player)
	end)
	if not (ok and type(policy) == "table") then
		local known = player:GetAttribute("PaidRandomRestricted")
		if type(known) == "boolean" then
			return known
		end
		player:SetAttribute("PaidRandomRestricted", true)
		return true
	end
	local restricted = policy.ArePaidRandomItemsRestricted ~= false
	player:SetAttribute("PaidRandomRestricted", restricted)
	return restricted
end

local function prompt(player, productId)
	if promptFn then
		promptFn(player, productId)
	else
		MarketplaceService:PromptProductPurchase(player, productId)
	end
	return true
end

function ShopService.PromptBoss(player)
	if not loaded(player) then
		return false, "Data not loaded"
	end
	if isRestricted(player) then
		return false, RESTRICTED
	end
	local productId = Monetization.BossSpawn.ProductId
	if productId <= 0 then
		return false, COMING_SOON
	end
	local boss = bossEvents()
	if boss.State().Phase ~= "Idle" then
		return false, "An event is active"
	end
	if #boss.AutoTeam(player) == 0 then
		return false, "Needs a Sidekick"
	end
	return prompt(player, productId)
end

function ShopService.PromptGems(player, packId)
	if not loaded(player) then
		return false, "Data not loaded"
	end
	if isRestricted(player) then
		return false, RESTRICTED
	end
	for _, pack in Monetization.GemPacks do
		if pack.Id == packId then
			if pack.ProductId <= 0 then
				return false, COMING_SOON
			end
			return prompt(player, pack.ProductId)
		end
	end
	return false, "Unknown pack"
end

function ShopService.Redeem(player, text)
	if type(text) ~= "string" then
		return false, "Invalid code"
	end
	local code = string.upper((string.gsub(text, "^%s*(.-)%s*$", "%1")))
	if code == "" or #code > ShopService.MAX_CODE_LENGTH then
		return false, "Invalid code"
	end
	if not loaded(player) then
		return false, "Data not loaded"
	end
	local at = os.clock()
	if lastRedeem[player] and at - lastRedeem[player] < ShopService.CODE_COOLDOWN then
		return false, "Please wait"
	end
	lastRedeem[player] = at
	local entry = CodeConfig.Codes[code]
	if not entry then
		return false, "Invalid code"
	end
	local s = stateFor(player)
	if s.Codes[code] then
		return false, "Already redeemed"
	end
	grant(player, entry.Grants, 1)
	s.Codes[code] = true
	return true, "Code redeemed!"
end

function ShopService.Start()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
	remotes.Name = "Remotes"
	remotes.Parent = ReplicatedStorage
	local redeem = remotes:FindFirstChild("RedeemCode") or Instance.new("RemoteFunction")
	redeem.Name = "RedeemCode"
	redeem.Parent = remotes
	redeem.OnServerInvoke = ShopService.Redeem
	for name, fn in
		{
			BossBuy = ShopService.PromptBoss,
			GemPackBuy = ShopService.PromptGems,
			BossUseCredit = ShopService.UseBossCredit,
		}
	do
		local remote = remotes:FindFirstChild(name) or Instance.new("RemoteFunction")
		remote.Name = name
		remote.Parent = remotes
		remote.OnServerInvoke = function(player, ...)
			local at = os.clock()
			if lastPaidPress[player] and at - lastPaidPress[player] < PAID_COOLDOWN then
				return false, "Please wait"
			end
			lastPaidPress[player] = at
			return fn(player, ...)
		end
	end
	-- shortcut: a policy call failing at join reads as restricted until the player rejoins; the client asks no further. Upgrade with a retry if live logs show failures.
	Players.PlayerAdded:Connect(isRestricted)
	for _, player in Players:GetPlayers() do
		task.spawn(isRestricted, player)
	end
	MarketplaceService.ProcessReceipt = ShopService.ProcessReceipt
	require(script.Parent.GiftService).Start(remotes)
	Players.PlayerRemoving:Connect(ShopService.Forget)
end

-- What a leave does to the player's shop state: the redeem cooldown goes now. Receipts and codes stay for the leave save,
-- however late it snapshots them (it reads them through Snapshot); the weak `state` table lets them go with the Player.
function ShopService.Forget(player)
	lastRedeem[player] = nil
end

return ShopService
