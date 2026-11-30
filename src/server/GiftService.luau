--!nonstrict
-- Durable gift routing. Only ShopService owns MarketplaceService.ProcessReceipt.
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage.Shared.MonetizationConfig)
local Boosts = require(ReplicatedStorage.Shared.BoostConfig)

local GiftService = {}
GiftService.COOLDOWN = 2
GiftService.PENDING_TIMEOUT = 600 -- s: an unpaid pending gift (no PurchaseId) older than this is dropped
GiftService.RECEIPT_DAYS = 90 -- a routed receipt is kept this long, then pruned
local RESTRICTED = "Not available on your account" -- the Shop's refusal for a restricted player (Server/ShopService)
local store, mailboxFn, playerSource
local busy, lastRequest = {}, {}

local isolated = nil -- in-memory routes once a test harness has started (design doc 4.24 "Harness saves")
function GiftService.SetStore(value)
	store = value or isolated
end
-- Studio test harnesses: gift routes of this session stay in `memoryStore`, never in GiftRoutes_v1.
function GiftService.IsolateForTests(memoryStore)
	if isolated == nil then
		isolated = memoryStore
		store = memoryStore
	end
end
function GiftService.SetPlayers(value)
	playerSource = value
end
function GiftService.SetMailbox(fn)
	mailboxFn = fn
end
local function players()
	return playerSource or Players
end
local function routes()
	if not store then
		store = DataStoreService:GetDataStore("GiftRoutes_v1")
	end
	return store
end
local function loaded(player)
	return player
		and player:GetAttribute("DataLoaded") == true
		and not player:GetAttribute("DataFailed")
		and player:GetAttribute("Travelling") ~= true -- Server/WorldTravel: a gift waits for the next session
end
local function validId(id)
	return type(id) == "number" and id > 0 and id < 2 ^ 53 and id % 1 == 0
end
local function validGrants(product)
	if product.Section ~= "Potions" and product.Section ~= "Bundle" then
		return false
	end
	if type(product.Grants) ~= "table" or next(product.Grants) == nil then
		return false
	end
	for id, count in product.Grants do
		if not Boosts.Get(id) or not validId(count) or count > 1000 then
			return false
		end
	end
	return true
end
function GiftService.Product(productId)
	for _, product in Config.Products do
		if validId(product.GiftProductId) and product.GiftProductId == productId and validGrants(product) then
			return product
		end
	end
	return nil
end
-- A copy of the route record. Receipts older than RECEIPT_DAYS are pruned; one with no time yet (older records) gets now.
local function recordOf(current)
	local record = type(current) == "table" and table.clone(current) or {}
	record.Receipts = type(record.Receipts) == "table" and table.clone(record.Receipts) or {}
	local now = os.time()
	for purchaseId, route in record.Receipts do
		if type(route) == "table" then
			if type(route.At) ~= "number" then
				local stamped = table.clone(route)
				stamped.At = now
				record.Receipts[purchaseId] = stamped
			elseif now - route.At > GiftService.RECEIPT_DAYS * 86400 then
				record.Receipts[purchaseId] = nil
			end
		end
	end
	-- Timed-out pending gifts replaced by a newer one (D-05): kept so a late receipt still routes to its own recipient.
	record.Open = type(record.Open) == "table" and table.clone(record.Open) or {}
	for index = #record.Open, 1, -1 do
		local open = record.Open[index]
		if
			type(open) ~= "table" or (type(open.At) == "number" and now - open.At > GiftService.RECEIPT_DAYS * 86400)
		then
			table.remove(record.Open, index)
		end
	end
	return record
end
-- A receipt with an unseen PurchaseId binds to the first unresolved gift of its product (current pending, then replaced).
local function candidates(record)
	local list = {}
	if type(record.Pending) == "table" then
		table.insert(list, record.Pending)
	end
	for _, open in record.Open do
		table.insert(list, open)
	end
	return list
end
local function key(userId)
	return "Buyer_" .. tostring(userId)
end

-- Persists the selection before a prompt may open. No client grants/prices are accepted.
function GiftService.Prepare(player, id, recipientId)
	local product
	for _, candidate in Config.Products do
		if candidate.Id == id then
			product = candidate
			break
		end
	end
	if not product or not GiftService.Product(product.GiftProductId) then
		return false, "Gift unavailable"
	end
	if not loaded(player) then
		return false, "Data not loaded"
	end
	if not validId(recipientId) or recipientId == player.UserId then
		return false, "Choose another player"
	end
	local recipient = players():GetPlayerByUserId(recipientId)
	if not loaded(recipient) then
		return false, "Recipient must be in this server with loaded data"
	end
	-- docs/MONETIZATION_SPEC.md "Restricted players" (ECON-06): no paid-luck gift from or to a restricted player
	-- (PaidRandomRestricted, Server/PassService)
	if
		Config.PaidLuck[product.Id]
		and (
			player:GetAttribute("PaidRandomRestricted") == true
			or recipient:GetAttribute("PaidRandomRestricted") == true
		)
	then
		return false, RESTRICTED
	end
	local buyerId = player.UserId
	if busy[buyerId] or (lastRequest[buyerId] and os.clock() - lastRequest[buyerId] < GiftService.COOLDOWN) then
		return false, "Please wait"
	end
	lastRequest[buyerId] = os.clock()
	busy[buyerId] = true
	local pending = {
		Token = HttpService:GenerateGUID(false),
		ProductId = product.GiftProductId,
		Product = product.Id,
		RecipientId = recipientId,
		SenderId = buyerId,
		Grants = table.clone(product.Grants),
		At = os.time(),
	}
	local blocked = false
	local ok, result = pcall(function()
		return routes():UpdateAsync(key(buyerId), function(current)
			blocked = false
			local record = recordOf(current)
			local old = record.Pending
			-- An unpaid pending gift (buyer left, prompt lost) stops blocking after PENDING_TIMEOUT, or at once when its
			-- prompt closed unpaid (Released). Only a new gift replaces it, so a late receipt for it still routes until then.
			local stale = type(old) == "table"
				and not old.PurchaseId
				and (
					old.Released == true
					or not (type(old.At) == "number" and os.time() - old.At < GiftService.PENDING_TIMEOUT)
				)
			if old and not stale then
				blocked = true
				return nil -- nothing changes, so nothing is written
			end
			-- A receipt names only its product, so two unresolved gifts of one product must share a recipient.
			for _, open in candidates(record) do
				local released = open == old and old.Released == true
				if
					not released
					and not open.PurchaseId
					and open.ProductId == pending.ProductId
					and open.RecipientId ~= pending.RecipientId
				then
					blocked = true
					return nil
				end
			end
			if type(old) == "table" and old.Released ~= true then
				table.insert(record.Open, old) -- timed out, maybe paid: its late receipt still routes to its recipient
			end
			record.Pending = pending
			return record
		end)
	end)
	busy[buyerId] = nil
	if ok and blocked then
		return false, "Finish your pending gift first"
	end
	if not ok or not result then
		return false, "Could not save gift; try again"
	end
	if not result.Pending or result.Pending.Token ~= pending.Token then
		return false, "Finish your pending gift first"
	end
	return true, product.GiftProductId
end

-- Only the server's purchase prompt callback invokes cancellation, never a client remote.
function GiftService.Cancel(buyerId, productId)
	local ok = pcall(function()
		routes():UpdateAsync(key(buyerId), function(current)
			local record = recordOf(current)
			local pending = record.Pending
			if pending and pending.ProductId == productId and not pending.PurchaseId then
				record.Pending = nil
			end
			return record
		end)
	end)
	return ok
end

-- The PromptProductPurchaseFinished handler's body. That signal can be relayed by a client with any UserId, so it never
-- removes a route: a "not purchased" only marks the buyer's own unpaid pending gift as replaceable by the buyer's next
-- Prepare. A receipt that still arrives for it routes as before. No pending, or already marked, writes nothing.
function GiftService.PromptFinished(userId, productId, purchased)
	if purchased ~= false or not validId(userId) or not GiftService.Product(productId) then
		return false
	end
	if not players():GetPlayerByUserId(userId) then
		return false -- only a buyer in this server prompted here
	end
	local ok = pcall(function()
		routes():UpdateAsync(key(userId), function(current)
			local record = recordOf(current)
			local pending = record.Pending
			if
				type(pending) ~= "table"
				or pending.ProductId ~= productId
				or pending.PurchaseId
				or pending.Released == true
			then
				return nil
			end
			local released = table.clone(pending)
			released.Released = true
			record.Pending = released
			return record
		end)
	end)
	return ok
end

function GiftService.ProcessReceipt(info)
	if not GiftService.Product(info.ProductId) then
		return nil -- ordinary receipt: ShopService handles it
	end
	local retry = Enum.ProductPurchaseDecision.NotProcessedYet
	if not validId(info.PlayerId) or type(info.PurchaseId) ~= "string" or info.PurchaseId == "" then
		return retry
	end
	-- Route first: preserve purchase-id -> recipient forever, across new pending gifts/rejoins.
	local ok, routeRecord = pcall(function()
		return routes():UpdateAsync(key(info.PlayerId), function(current)
			local record = recordOf(current)
			if record.Receipts[info.PurchaseId] then
				return record
			end
			for _, pending in candidates(record) do
				if
					pending.ProductId == info.ProductId
					and (not pending.PurchaseId or pending.PurchaseId == info.PurchaseId)
				then
					local route = table.clone(pending)
					route.PurchaseId = info.PurchaseId
					route.At = os.time()
					if pending == record.Pending then
						record.Pending = route
					else
						record.Open[table.find(record.Open, pending)] = route
					end
					record.Receipts[info.PurchaseId] = route
					return record
				end
			end
			return nil
		end)
	end)
	local route = ok and routeRecord and routeRecord.Receipts[info.PurchaseId]
	if not route or route.ProductId ~= info.ProductId then
		return retry
	end
	local deposited, saved = pcall(function()
		if mailboxFn then
			return mailboxFn(route.RecipientId, info.PurchaseId, route)
		end
		return require(script.Parent.PlayerData).EnqueueGift(route.RecipientId, info.PurchaseId, route)
	end)
	if not deposited or not saved then
		return retry
	end
	-- A failure here is retried safely: the mailbox de-duplicates the PurchaseId.
	local cleared, result = pcall(function()
		return routes():UpdateAsync(key(info.PlayerId), function(current)
			local record = recordOf(current)
			if record.Pending and record.Pending.Token == route.Token then
				record.Pending = nil
			end
			for index = #record.Open, 1, -1 do
				if record.Open[index].Token == route.Token then
					table.remove(record.Open, index)
				end
			end
			return record
		end)
	end)
	if not cleared or not result then
		return retry
	end
	local recipient = players():GetPlayerByUserId(route.RecipientId)
	if loaded(recipient) and not mailboxFn then
		task.spawn(function()
			require(script.Parent.PlayerData).Save(recipient)
		end)
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function GiftService.Start(remotes)
	local remote = remotes:FindFirstChild("PrepareGift") or Instance.new("RemoteFunction")
	remote.Name = "PrepareGift"
	remote.Parent = remotes
	remote.OnServerInvoke = function(player, productId, recipientId)
		local ok, result = GiftService.Prepare(player, productId, recipientId)
		if not ok then
			return false, result
		end
		local prompted = pcall(function()
			MarketplaceService:PromptProductPurchase(player, result)
		end)
		if not prompted then
			GiftService.Cancel(player.UserId, result)
			return false, "Purchase prompt unavailable"
		end
		return true, "Complete the Roblox purchase to send your gift"
	end
	MarketplaceService.PromptProductPurchaseFinished:Connect(GiftService.PromptFinished)
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player.UserId] = nil
	end)
end

return GiftService
