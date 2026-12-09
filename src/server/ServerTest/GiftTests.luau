--!nonstrict
-- BRIEF: durable recipient routing, offline mail, atomic profile claim, duplicate/save-failure retries.
local H = require(script.Parent.AcceptanceSupport)
local Server = script.Parent.Parent
local Shared = game:GetService("ReplicatedStorage").Shared
local Tests = {}

function Tests.gifting()
	local r, flag = H.report("gifting")
	local service = require(Server.GiftService)
	local config = require(Shared.MonetizationConfig)
	local product = config.Products[1]
	local oldId, oldCooldown = product.GiftProductId, service.COOLDOWN
	local grant, retry = Enum.ProductPurchaseDecision.PurchaseGranted, Enum.ProductPurchaseDecision.NotProcessedYet
	local function player(id)
		return {
			UserId = id,
			GetAttribute = function(_, name)
				return name == "DataLoaded" and true or nil
			end,
		}
	end
	local sender, recipient = player(991111), player(991112)
	local online = { [sender.UserId] = sender, [recipient.UserId] = recipient }
	local store = H.store()
	local mailbox, attempts = {}, 0
	local failMail = false
	local function deposit(uid, purchaseId, gift)
		attempts += 1
		if failMail then
			return false
		end
		mailbox[uid] = mailbox[uid] or {}
		mailbox[uid][purchaseId] = mailbox[uid][purchaseId] or H.copy(gift)
		return true
	end
	local ok, err = pcall(function()
		product.GiftProductId = 99887766
		service.COOLDOWN = 0
		service.SetStore(store)
		service.SetPlayers({
			GetPlayerByUserId = function(_, id)
				return online[id]
			end,
		})
		service.SetMailbox(deposit)
		flag("gift_self_rejected", service.Prepare(sender, product.Id, sender.UserId) == false)
		flag("gift_offline_selection_rejected", service.Prepare(sender, product.Id, 991119) == false)
		flag("gift_invalid_recipient_rejected", service.Prepare(sender, product.Id, "991112") == false)
		flag("gift_invalid_product_rejected", service.Prepare(sender, "unknown", recipient.UserId) == false)
		flag("gift_server_luck_rejected", service.Prepare(sender, "server_luck_2x", recipient.UserId) == false)
		store.fail = true
		flag("gift_prepare_save_failure", service.Prepare(sender, product.Id, recipient.UserId) == false)
		store.fail = false
		flag("gift_prepare_saved", service.Prepare(sender, product.Id, recipient.UserId) == true)
		flag("gift_one_pending", service.Prepare(sender, product.Id, recipient.UserId) == false)
		local receipt =
			{ PlayerId = sender.UserId, ProductId = product.GiftProductId, PurchaseId = "gift-acceptance-1" }
		online[recipient.UserId] = nil -- recipient leaves after the buyer chose them
		failMail = true
		flag("gift_mailbox_failure_retries", service.ProcessReceipt(receipt) == retry)
		flag("gift_mailbox_failure_no_delivery", next(mailbox) == nil)
		failMail = false
		store.retry = true
		flag("gift_offline_mailbox_durable", service.ProcessReceipt(receipt) == grant)
		flag("gift_recipient_fixed", mailbox[recipient.UserId][receipt.PurchaseId].RecipientId == recipient.UserId)
		flag("gift_server_grants", H.same(mailbox[recipient.UserId][receipt.PurchaseId].Grants, product.Grants))
		flag("gift_duplicate_acknowledged", service.ProcessReceipt(receipt) == grant)
		local count = 0
		for _ in mailbox[recipient.UserId] do
			count += 1
		end
		flag("gift_duplicate_single_mail", count == 1, count, 1)
		local other = player(991113)
		online[other.UserId] = other
		flag("gift_next_recipient_prepared", service.Prepare(sender, product.Id, other.UserId) == true)
		flag("gift_old_receipt_still_acknowledged", service.ProcessReceipt(receipt) == grant)
		flag("gift_old_receipt_not_redirected", mailbox[other.UserId] == nil)
		flag("gift_old_receipt_keeps_pending", service.Prepare(sender, product.Id, other.UserId) == false)
		flag("gift_cancel_pending", service.Cancel(sender.UserId, product.GiftProductId) == true)
		flag("gift_after_cancel_preparable", service.Prepare(sender, product.Id, other.UserId) == true)
		store.failAfterTransform = true
		receipt.PurchaseId = "gift-acceptance-2"
		flag("gift_route_commit_failure_retries", service.ProcessReceipt(receipt) == retry)
		flag("gift_route_failure_no_mail", mailbox[other.UserId] == nil)
		store.failAfterTransform = false
		flag("gift_route_commit_retry", service.ProcessReceipt(receipt) == grant)
		flag("gift_second_recipient_delivered", mailbox[other.UserId][receipt.PurchaseId] ~= nil)
		flag("gift_normal_receipt_delegated", service.ProcessReceipt({ ProductId = 112233 }) == nil)
		flag(
			"gift_missing_purchase_id_retries",
			service.ProcessReceipt({ ProductId = product.GiftProductId, PlayerId = sender.UserId }) == retry
		)
		-- bb96973 (D4, D5): an unpaid pending gift (no PurchaseId) stops blocking after PENDING_TIMEOUT; a paid one never
		-- does. A routed receipt older than RECEIPT_DAYS is pruned; one with no time yet is stamped now.
		local now = os.time()
		local function routeKey(id)
			return "Buyer_" .. tostring(id)
		end
		local function buyer(id, pending, receipts)
			local p = player(id)
			online[id] = p
			store.data[routeKey(id)] = { Pending = pending, Receipts = receipts or {} }
			return p
		end
		local function stub(at, purchaseId)
			return {
				ProductId = product.GiftProductId,
				RecipientId = recipient.UserId,
				SenderId = 0,
				Grants = H.copy(product.Grants),
				At = at,
				PurchaseId = purchaseId,
			}
		end
		online[recipient.UserId] = recipient
		local stale = buyer(991121, stub(now - service.PENDING_TIMEOUT - 1))
		flag("gift_stale_unpaid_pending_replaced", service.Prepare(stale, product.Id, recipient.UserId) == true)
		local staleRec = store.data[routeKey(991121)]
		flag(
			"gift_stale_replaced_with_new_selection",
			type(staleRec.Pending) == "table"
				and staleRec.Pending.SenderId == 991121
				and type(staleRec.Pending.At) == "number"
				and now - staleRec.Pending.At <= 5
		)
		local fresh = buyer(991122, stub(now - 10))
		flag("gift_fresh_unpaid_pending_blocks", service.Prepare(fresh, product.Id, recipient.UserId) == false)
		local paid = buyer(991123, stub(now - service.PENDING_TIMEOUT - 1, "gift-paid-old"))
		flag("gift_old_paid_pending_blocks", service.Prepare(paid, product.Id, recipient.UserId) == false)
		local undated = buyer(991124, stub(nil))
		flag("gift_undated_unpaid_pending_replaced", service.Prepare(undated, product.Id, recipient.UserId) == true)
		local days = service.RECEIPT_DAYS * 86400
		local pruner = buyer(991125, nil, {
			old = { RecipientId = recipient.UserId, At = now - days - 60 },
			kept = { RecipientId = recipient.UserId, At = now - days + 3600 },
			undated = { RecipientId = recipient.UserId },
		})
		service.Prepare(pruner, product.Id, recipient.UserId)
		local receipts = store.data[routeKey(991125)].Receipts
		flag("gift_receipt_older_than_90_days_pruned", receipts.old == nil)
		flag("gift_receipt_younger_kept", type(receipts.kept) == "table")
		flag(
			"gift_receipt_undated_stamped",
			type(receipts.undated) == "table"
				and type(receipts.undated.At) == "number"
				and math.abs(receipts.undated.At - now) <= 5
		)
		-- ECON-06 (docs/MONETIZATION_SPEC.md "Restricted players", owner 2026-11-30, approved as recommended): "for a
		-- paid-luck product (`MonetizationConfig.PaidLuck`) ... the server refuses `GiftService.Prepare` with "Not
		-- available on your account", and a paid-luck gift to a restricted recipient is refused the same way."
		local REFUSED = "Not available on your account"
		local function restricted(id)
			local p = {
				UserId = id,
				GetAttribute = function(_, name)
					if name == "DataLoaded" or name == "PaidRandomRestricted" then
						return true
					end
					return nil
				end,
			}
			online[id] = p
			return p
		end
		local function free(id)
			local p = player(id)
			online[id] = p
			return p
		end
		local luckPack, bundle, moneyPack = nil, nil, nil
		for _, candidate in config.Products do
			luckPack = luckPack or (candidate.Id == "potion_luck_pack" and candidate or nil)
			bundle = bundle or (candidate.Id == "potion_bundle" and candidate or nil)
			moneyPack = moneyPack or (candidate.Id == "potion_money_pack" and candidate or nil)
		end
		flag(
			"gift_paid_luck_products_listed",
			luckPack ~= nil
				and bundle ~= nil
				and moneyPack ~= nil
				and config.PaidLuck[luckPack.Id] == true
				and config.PaidLuck[bundle.Id] == true
				and not config.PaidLuck[moneyPack.Id]
		)
		local restrictedBuyer, freeRecipient = restricted(991131), free(991132)
		local freeBuyer, restrictedRecipient = free(991133), restricted(991134)
		local function refused(name, from, item, to)
			local before = H.copy(store.data["Buyer_" .. tostring(from.UserId)])
			local okPrep, why = service.Prepare(from, item.Id, to.UserId)
			flag(
				name,
				okPrep == false and why == REFUSED,
				tostring(okPrep) .. " " .. tostring(why),
				"false " .. REFUSED
			)
			flag(name .. "_writes_nothing", H.same(store.data["Buyer_" .. tostring(from.UserId)], before))
		end
		if luckPack and bundle and moneyPack then
			refused("gift_refused_for_restricted_paid_luck", restrictedBuyer, luckPack, freeRecipient)
			refused("gift_refused_for_restricted_paid_luck_bundle", restricted(991137), bundle, freeRecipient)
			refused("gift_refused_to_restricted_recipient_paid_luck", freeBuyer, luckPack, restrictedRecipient)
			refused("gift_refused_to_restricted_recipient_paid_luck_bundle", free(991138), bundle, restrictedRecipient)
			-- not paid luck: a restricted buyer or recipient may still gift Money potions (spec: the rule is paid luck);
			-- fresh buyers, so a pending gift a red run left above does not block these
			flag(
				"gift_restricted_buyer_money_pack_allowed",
				service.Prepare(restricted(991135), moneyPack.Id, freeRecipient.UserId) == true
			)
			flag(
				"gift_restricted_recipient_money_pack_allowed",
				service.Prepare(free(991136), moneyPack.Id, restrictedRecipient.UserId) == true
			)
		end
		service.COOLDOWN = 10
		flag("gift_cooldown_enforced", service.Prepare(sender, product.Id, other.UserId) == false)
		flag("gift_deposit_only_after_route", attempts >= 3)
	end)
	product.GiftProductId, service.COOLDOWN = oldId, oldCooldown
	service.SetStore(nil)
	service.SetPlayers(nil)
	service.SetMailbox(nil)
	flag("gifting_no_error", ok, ok and 1 or tostring(err))
	return r
end

function Tests.gift_mailbox()
	local r, flag = H.report("gift_mailbox")
	local data = require(Server.PlayerData)
	local boosts = require(Server.BoostService)
	local mailbox = require(Server.GiftMailbox)
	local cleanup = {}
	local uid = 990078111
	local store =
		H.store({ [data.KeyFor(uid)] = { Version = 9, Boosts = { LuckIII = 2 }, Money = 77, Checkpoint = 1 } })
	local gift = { Grants = { LuckIII = 5 }, SenderId = 991111, RecipientId = uid, ProductId = 99887766 }
	local ok, err = pcall(function()
		data.SetStore(store)
		flag("mailbox_self_contained_valid", mailbox.Valid(gift) == true)
		flag("mailbox_invalid_grants_rejected", mailbox.Valid({ Grants = { Money = 1 } }) == false)
		flag("mailbox_invalid_count_rejected", mailbox.Valid({ Grants = { LuckIII = 0 / 0 } }) == false)
		flag("mailbox_enqueue_offline", data.EnqueueGift(uid, "mail-a", gift) == true)
		flag("mailbox_enqueue_preserves_save", store.data[data.KeyFor(uid)].Money == 77)
		flag("mailbox_duplicate_enqueue", data.EnqueueGift(uid, "mail-a", gift) == true)
		local p = H.player(cleanup, uid)
		flag("mailbox_join_claim", data.Load(p, uid) == true)
		flag("mailbox_join_exact_grant", boosts.Count(p, "LuckIII") == 7, boosts.Count(p, "LuckIII"), 7)
		local saved = store.data[data.KeyFor(uid)]
		flag(
			"mailbox_v10_and_receipt_atomic",
			saved.Version == 20 and saved.GiftReceipts["mail-a"] == true and saved.Boosts.LuckIII == 7
		)
		flag("mailbox_lock_retained", saved.Lock ~= nil and saved.Lock.Id == data.SessionId())
		flag("mailbox_redelivery_enqueue", data.EnqueueGift(uid, "mail-a", gift) == true)
		flag("mailbox_duplicate_save", data.Save(p, uid) == true and boosts.Count(p, "LuckIII") == 7)
		flag("mailbox_next_gift", data.EnqueueGift(uid, "mail-b", gift) == true)
		store.failAfterTransform = true
		flag("mailbox_claim_save_failure", data.Save(p, uid) == false)
		flag("mailbox_failed_claim_invisible", boosts.Count(p, "LuckIII") == 7)
		flag("mailbox_failed_claim_unmarked", store.data[data.KeyFor(uid)].GiftReceipts["mail-b"] == nil)
		store.failAfterTransform = false
		store.retry = true
		local invisible = true
		store.inspect = function()
			invisible = invisible and boosts.Count(p, "LuckIII") == 7
		end
		flag("mailbox_retry_claim", data.Save(p, uid) == true)
		store.inspect = nil
		flag("mailbox_transform_has_no_live_grants", invisible)
		flag("mailbox_retry_exactly_once", boosts.Count(p, "LuckIII") == 12, boosts.Count(p, "LuckIII"), 12)
		flag("mailbox_repeat_no_duplicate", data.Save(p, uid, true) == true and boosts.Count(p, "LuckIII") == 12)
		local q = H.player(cleanup, uid)
		flag("mailbox_reload_keeps_receipts", data.Load(q, uid) == true and boosts.Count(q, "LuckIII") == 12)
		flag("mailbox_missing_v9_fields_default", type(store.data[data.KeyFor(uid)].GiftReceipts) == "table")
		local before = H.copy(store.data[data.KeyFor(uid)])
		store.fail = true
		flag("mailbox_enqueue_failure", data.EnqueueGift(uid, "mail-c", gift) == false)
		flag("mailbox_enqueue_failure_preserves", H.same(before, store.data[data.KeyFor(uid)]))
		store.fail = false
		-- bb96973 (D5): an enqueued entry gets At; a claimed entry and its receipt are pruned together once older
		-- than 90 days, a younger one stays, an undated claimed one is stamped with the save's time.
		local T = 1790000000
		data.SetClock(function()
			return T
		end)
		local stampId = 990078112
		flag("mailbox_enqueue_stamps_at", data.EnqueueGift(stampId, "mail-at", gift) == true)
		local stamped = store.data[data.KeyFor(stampId)]
		flag("mailbox_entry_at_is_clock", stamped.GiftMailbox["mail-at"].At == T, stamped.GiftMailbox["mail-at"].At, T)
		local pruneId = 990078113
		local day = 86400
		store.data[data.KeyFor(pruneId)] = {
			Version = 19,
			Money = 5,
			Checkpoint = 1,
			GiftMailbox = {
				old = { Grants = { LuckIII = 1 }, At = T - 91 * day },
				young = { Grants = { LuckIII = 1 }, At = T - 89 * day },
				undated = { Grants = { LuckIII = 1 } },
			},
			GiftReceipts = { old = true, young = true, undated = true },
		}
		local pr = H.player(cleanup, pruneId)
		flag("mailbox_prune_load", data.Load(pr, pruneId) == true)
		flag("mailbox_prune_save", data.Save(pr, pruneId, true) == true)
		local pruned = store.data[data.KeyFor(pruneId)]
		flag("mailbox_old_entry_and_receipt_pruned", pruned.GiftMailbox.old == nil and pruned.GiftReceipts.old == nil)
		flag(
			"mailbox_young_entry_and_receipt_kept",
			pruned.GiftMailbox.young ~= nil and pruned.GiftReceipts.young == true
		)
		flag(
			"mailbox_undated_claimed_entry_stamped",
			type(pruned.GiftMailbox.undated) == "table"
				and pruned.GiftMailbox.undated.At == T
				and pruned.GiftReceipts.undated == true
		)
		flag("mailbox_prune_no_regrant", boosts.Count(pr, "LuckIII") == 0, boosts.Count(pr, "LuckIII"), 0)
	end)
	pcall(data.SetClock, nil)
	data.SetStore(nil)
	for _, object in cleanup do
		object:Destroy()
	end
	flag("gift_mailbox_no_error", ok, ok and 1 or tostring(err))
	return r
end

-- Saved-data audit 2026-11-29, D-05 (red first): a paid gift whose first receipt try failed keeps its recipient when the
-- buyer prepares another gift of the same product after PENDING_TIMEOUT; the second gift's receipt still completes.
function Tests.gift_stale_pending()
	local r, flag = H.report("gift_stale_pending")
	local service = require(Server.GiftService)
	local config = require(Shared.MonetizationConfig)
	local product = config.Products[1]
	local oldId, oldCooldown, oldTimeout = product.GiftProductId, service.COOLDOWN, service.PENDING_TIMEOUT
	local grant = Enum.ProductPurchaseDecision.PurchaseGranted
	local function player(id)
		return {
			UserId = id,
			GetAttribute = function(_, name)
				return name == "DataLoaded" and true or nil
			end,
		}
	end
	local sender, x, y = player(992211), player(992212), player(992213)
	local online = { [sender.UserId] = sender, [x.UserId] = x, [y.UserId] = y }
	local store = H.store()
	local mailbox = {}
	local ok, err = pcall(function()
		product.GiftProductId = 99887767
		service.COOLDOWN = 0
		service.SetStore(store)
		service.SetPlayers({
			GetPlayerByUserId = function(_, id)
				return online[id]
			end,
		})
		service.SetMailbox(function(uid, purchaseId, gift)
			mailbox[uid] = mailbox[uid] or {}
			mailbox[uid][purchaseId] = mailbox[uid][purchaseId] or H.copy(gift)
			return true
		end)
		local receiptA = { PlayerId = sender.UserId, ProductId = product.GiftProductId, PurchaseId = "paid-A" }
		local receiptB = { PlayerId = sender.UserId, ProductId = product.GiftProductId, PurchaseId = "paid-B" }
		flag("stale_fixture_prepare_a", service.Prepare(sender, product.Id, x.UserId) == true)
		store.fail = true
		local firstTry = service.ProcessReceipt(receiptA) -- the route write fails: Roblox will replay receipt A
		store.fail = false
		flag("stale_fixture_first_try_retries", firstTry ~= grant)
		service.PENDING_TIMEOUT = -1 -- gift A's pending now looks stale and unpaid
		local preparedB = service.Prepare(sender, product.Id, y.UserId) == true
		local replayA = service.ProcessReceipt(receiptA)
		local resultB = preparedB and service.ProcessReceipt(receiptB) or nil
		local atX = (mailbox[x.UserId] or {})["paid-A"] ~= nil
		local atY = (mailbox[y.UserId] or {})["paid-A"] ~= nil
		-- a fix may refuse gift B while A is unresolved; if B was prepared, its receipt must complete
		local bOk = not preparedB or (resultB == grant and (mailbox[y.UserId] or {})["paid-B"] ~= nil)
		flag(
			"gift_paid_receipt_keeps_its_recipient_after_stale_pending",
			replayA == grant and atX and not atY and bOk,
			("A->X=%s A->Y=%s preparedB=%s B=%s"):format(
				tostring(atX),
				tostring(atY),
				tostring(preparedB),
				tostring(resultB)
			),
			"A->X=true A->Y=false B granted"
		)
	end)
	product.GiftProductId, service.COOLDOWN, service.PENDING_TIMEOUT = oldId, oldCooldown, oldTimeout
	service.SetStore(nil)
	service.SetPlayers(nil)
	service.SetMailbox(nil)
	flag("gift_stale_pending_no_error", ok, ok and 1 or tostring(err))
	return r
end
return Tests
