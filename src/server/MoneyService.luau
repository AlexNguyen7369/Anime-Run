--!nonstrict
-- Pays money into the player's stats. The server decides every number: a winnings pad (tag "WinPad")
-- carries a Cash attribute set by TrackBuilder, and the race pays it (Server/RaceService) as the runner passes it on a
-- win; a touch pays nothing (MoneyService.PadTouched). Nothing the client sends is ever used as an amount.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BagConfig = require(ReplicatedStorage.Shared.BagConfig)
local BigMoney = require(ReplicatedStorage.Shared.BigMoney)
local GachaService = require(script.Parent.GachaService)

local MoneyService = {}

MoneyService.COOLDOWN = 5 -- seconds before the same player can collect from the same pad again

local MAX_MONEY = 1e30 -- same cap as PlayerData MAX_MONEY (owner 2026-10-27)
local MAX_AWARD = MAX_MONEY -- was 1e9, which silently refused Track 9-10 payouts

local lastCollect = setmetatable({}, { __mode = "k" }) -- player -> { [pad] = time }
local watched = setmetatable({}, { __mode = "k" }) -- Money NumberValue -> true once its Changed publishes the room
local publishRoom -- below: the MoneyRoom attribute

function MoneyService.Setup(player)
	local stats = player:FindFirstChild("leaderstats")
	if not stats then
		stats = Instance.new("Folder")
		stats.Name = "leaderstats"
		stats.Parent = player
	end
	local money = stats:FindFirstChild("Money")
	if not money then
		money = Instance.new("NumberValue") -- an IntValue tops out at about 9.2e18
		money.Name = "Money"
		money.Value = 0
		money.Parent = stats
	end
	if not watched[money] then
		-- a direct write (a rebirth, an admin reset) moves the room too; UpgradeService may have made the value
		watched[money] = true
		money.Changed:Connect(function()
			publishRoom(player)
		end)
	end
	return money
end

-- Server/WorldTravel freezes a travelling player after the release save: nothing paid then would be saved.
local function frozen(player)
	return player:GetAttribute("Travelling") == true
end

-- True if `balance + delta` is exactly representable (a double past 2^53 steps by 2 or more, so a small change can round
-- away or round to a different amount; rules audit CORE-08 / ECON-08 / SIDE-04).
function MoneyService.Exact(balance, delta)
	return (balance + delta) - balance == delta
end

-- Exact balances (docs/BIG_MONEY_DESIGN.md), used only while BigMoney.LIVE is true. Server-only: the leaderstat and the
-- Gems attribute keep showing (and replicating) the nearest double. Each entry remembers the double it last wrote; a
-- different value found there was written by other code (a reset to 0, an admin set, an old-style `-=`) and is taken
-- as the new exact balance, so a path not yet moved to this module still works, with today's rounding.
local CAP = BigMoney.from(MAX_MONEY)
local exactMoney = setmetatable({}, { __mode = "k" }) -- player -> { Big = BigMoney, Shown = number }
local exactGems = setmetatable({}, { __mode = "k" })

local function wholeShown(value)
	if type(value) ~= "number" or value ~= value or value <= 0 then
		return 0
	end
	return math.floor(math.min(value, MAX_MONEY))
end

local function moneyState(player)
	local money = MoneyService.Setup(player)
	local entry = exactMoney[player]
	if not entry or entry.Shown ~= money.Value then
		entry = { Big = BigMoney.from(wholeShown(money.Value)), Shown = money.Value }
		exactMoney[player] = entry
	end
	return entry, money
end

local ROOM_SHOWN_BELOW = BigMoney.from(2 ^ 53) -- no sale total comes near this; above it no attribute is sent

-- The room left under the cap, for the Backpack's sale preview (owner 2026-11-30, design doc 4.41 "count only what's
-- paid"): the player attribute BagConfig.ROOM_ATTRIBUTE while it is under 2^53, nil otherwise (nothing replicates in
-- normal play). Display only: Award decides what a sale pays.
function publishRoom(player)
	local room
	if BigMoney.LIVE then
		local left = BigMoney.sub(CAP, (moneyState(player)).Big)
		room = BigMoney.lt(left, ROOM_SHOWN_BELOW) and math.max(0, BigMoney.toNumber(left)) or nil
	else
		local left = MAX_MONEY - MoneyService.Setup(player).Value
		room = left < 2 ^ 53 and math.max(0, left) or nil
	end
	if player:GetAttribute(BagConfig.ROOM_ATTRIBUTE) ~= room then
		player:SetAttribute(BagConfig.ROOM_ATTRIBUTE, room)
	end
end

local function setMoney(player, value)
	local _, money = moneyState(player)
	value = BigMoney.clamp(value, 0, CAP)
	money.Value = BigMoney.toNumber(value)
	exactMoney[player] = { Big = value, Shown = money.Value }
	publishRoom(player) -- after the store: the exact balance can move while the shown double stays
	return money.Value
end

local function gemsState(player)
	local shown = player:GetAttribute("Gems") or 0
	local entry = exactGems[player]
	if not entry or entry.Shown ~= shown then
		entry = { Big = BigMoney.from(wholeShown(shown)), Shown = shown }
		exactGems[player] = entry
	end
	return entry
end

local function setGems(player, value)
	value = BigMoney.clamp(value, 0, CAP)
	player:SetAttribute("Gems", BigMoney.toNumber(value))
	exactGems[player] = { Big = value, Shown = player:GetAttribute("Gems") }
	return player:GetAttribute("Gems")
end

-- The exact Money balance (a BigMoney). With BigMoney.LIVE false it is the leaderstat's value, as before.
function MoneyService.Balance(player)
	if not BigMoney.LIVE then
		return BigMoney.from(wholeShown(MoneyService.Setup(player).Value))
	end
	return (moneyState(player)).Big
end

-- The exact Gems balance (a BigMoney). With BigMoney.LIVE false it is the Gems attribute, as before.
function MoneyService.GemsBalance(player)
	if not BigMoney.LIVE then
		return BigMoney.from(wholeShown(player:GetAttribute("Gems") or 0))
	end
	return gemsState(player).Big
end

-- Takes `price` Money (a Market item, a potion, an upgrade tile). Returns the new balance (the shown double), or nil
-- with nothing taken if the price is not a whole amount of at least $1 or the balance is short. Only with BigMoney.LIVE;
-- the callers keep their old double path while it is false.
function MoneyService.Spend(player, price)
	if type(price) ~= "number" or price ~= price or price < 1 or price > MAX_MONEY then
		return nil
	end
	local entry = moneyState(player)
	local cost = BigMoney.from(math.floor(price))
	if BigMoney.lt(entry.Big, cost) then
		return nil
	end
	return setMoney(player, BigMoney.sub(entry.Big, cost))
end

-- Admin /addmoney and /givemoney with BigMoney.LIVE: adds a whole `delta` (a minus takes), held inside 0 .. the cap.
function MoneyService.Adjust(player, delta)
	return setMoney(player, BigMoney.add((moneyState(player)).Big, math.floor(delta)))
end

-- Save fields (BigMoney.LIVE only): MoneyExact and GemsExact, the exact balances as decimal text next to the old Money
-- and Gems numbers, which stay their nearest doubles (docs/BIG_MONEY_DESIGN.md "Save"). nil while LIVE is false.
function MoneyService.SaveFields(player)
	if not BigMoney.LIVE then
		return nil
	end
	return {
		MoneyExact = BigMoney.toString(MoneyService.Balance(player)),
		GemsExact = BigMoney.toString(MoneyService.GemsBalance(player)),
	}
end

-- The exact text of a loaded record, if it still belongs to its double: an older build (or LIVE false) keeps
-- MoneyExact as an unknown key but writes Money by itself, so a text whose nearest double is not the stored number is
-- stale and the number wins.
local function savedExact(text, stored)
	local value = BigMoney.parse(text)
	if value == nil or BigMoney.isNegative(value) or BigMoney.lt(CAP, value) then
		return nil
	end
	return BigMoney.toNumber(value) == stored and value or nil
end

-- Load (BigMoney.LIVE only), after PlayerData has set the leaderstat and the Gems attribute from `data`: takes
-- MoneyExact / GemsExact where they match them. `moneyAsSaved`: false when the load added to the saved Money (the
-- version 19 workshop refund), so the saved text no longer describes it.
function MoneyService.ApplySave(player, data, moneyAsSaved)
	if not BigMoney.LIVE or type(data) ~= "table" then
		return
	end
	-- Without matching text the balance is the loaded number, exactly as before, never a value kept from earlier.
	local money = MoneyService.Setup(player)
	local exact = moneyAsSaved ~= false and savedExact(data.MoneyExact, money.Value) or nil
	exactMoney[player] = { Big = exact or BigMoney.from(wholeShown(money.Value)), Shown = money.Value }
	local shownGems = player:GetAttribute("Gems") or 0
	local gemsExact = savedExact(data.GemsExact, shownGems)
	gemsExact = gemsExact or BigMoney.from(wholeShown(shownGems))
	exactGems[player] = { Big = gemsExact, Shown = shownGems }
	publishRoom(player)
end

-- The next storable balance above `value` (a double's step there: 1 below 2^53, 2 up to 2^54, 16,384 at 1e20).
local function nextStorable(value)
	if value < 2 ^ 53 then
		return value + 1
	end
	local _, e = math.frexp(value)
	return value + 2 ^ (e - 53)
end

-- Returns the new balance and what was paid (the amount, or less at the cap: the room left, possibly $0), or nil if the
-- amount is not a sane number of at least $1 (or the player is travelling). MoneyEarned counts only what was paid.
-- `exact`: a sale (something is taken in return). With LIVE on it pays exactly; with LIVE off, past 2^53, it pays the
-- nearest storable amount and never $0 below the cap (rules audit ECON-08). At the cap either way it pays what fits,
-- possibly $0, so the bag can always be emptied (design doc 4.41, owner 2026-11-30).
function MoneyService.Award(player, amount, exact)
	if frozen(player) or type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount > MAX_AWARD then
		return nil
	end
	amount = math.floor(amount) -- whole dollars only
	if amount < 1 then
		return nil
	end
	if BigMoney.LIVE then
		-- exact past 2^53 (docs/BIG_MONEY_DESIGN.md): every whole dollar lands, a sale included. At the cap a sale
		-- pays the room left (possibly $0) and goes through, so a full bag can always be emptied (owner 2026-11-30).
		local before = (moneyState(player)).Big
		local shown = setMoney(player, BigMoney.add(before, amount))
		local paid = BigMoney.toNumber(BigMoney.sub(exactMoney[player].Big, before))
		player:SetAttribute("MoneyEarned", math.min((player:GetAttribute("MoneyEarned") or 0) + paid, MAX_MONEY))
		return shown, paid
	end
	local money = MoneyService.Setup(player)
	-- LIVE off, a sale past 2^53: the nearest storable amount, never $0 below the cap (a sum that rounds back adds one
	-- storable step); at the cap what fits, possibly $0 (design doc 4.41, owner 2026-11-30).
	local before = money.Value
	local balance = before + amount
	if exact and balance == before then
		balance = nextStorable(before)
	end
	money.Value = math.min(balance, MAX_MONEY)
	publishRoom(player) -- at once, as setMoney does: the Changed signal may be deferred
	local paid = math.max(0, money.Value - before)
	-- Lifetime Money earned (leaderboard, docs/SAVE_SPEC.md): every award counts what it paid, spending never lowers it.
	player:SetAttribute("MoneyEarned", math.min((player:GetAttribute("MoneyEarned") or 0) + paid, MAX_MONEY))
	return money.Value, paid
end

-- Adds Gems (design doc 4.35) to the player attribute Gems. Returns the new balance, or nil if the amount is not positive.
function MoneyService.AddGems(player, amount)
	if frozen(player) or type(amount) ~= "number" or amount ~= amount or amount < 1 then
		return nil
	end
	if BigMoney.LIVE then
		return setGems(player, BigMoney.add(gemsState(player).Big, math.floor(math.min(amount, MAX_MONEY))))
	end
	local gems = math.min((player:GetAttribute("Gems") or 0) + math.floor(amount), MAX_MONEY)
	player:SetAttribute("Gems", gems)
	return gems
end

-- Takes Gems (design doc 4.36). Returns the new balance, or nil (nothing taken) if the amount is not positive or too much,
-- or if the balance can not drop by exactly the amount (past 2^53 a spend could round to 0: free summons, SIDE-04).
function MoneyService.SpendGems(player, amount)
	if BigMoney.LIVE then
		if frozen(player) or type(amount) ~= "number" or amount ~= amount or amount < 1 or amount > MAX_MONEY then
			return nil
		end
		local balance, cost = gemsState(player).Big, BigMoney.from(math.floor(amount))
		if BigMoney.lt(balance, cost) then
			return nil
		end
		return setGems(player, BigMoney.sub(balance, cost))
	end
	local gems = player:GetAttribute("Gems") or 0
	if frozen(player) or type(amount) ~= "number" or amount ~= amount or amount < 1 or amount > gems then
		return nil
	end
	if not MoneyService.Exact(gems, -math.floor(amount)) then
		return nil
	end
	gems -= math.floor(amount)
	player:SetAttribute("Gems", gems)
	return gems
end

-- What the pad is worth to the player (its Cash times the Money multi), without paying it. NPC race wins award
-- this quote immediately at the track finish; callers may also use it for previews/tests.
-- 0 for anything that is not a winnings pad with a positive Cash.
function MoneyService.Quote(player, pad)
	if typeof(pad) ~= "Instance" or not CollectionService:HasTag(pad, "WinPad") then
		return 0
	end
	local cash = pad:GetAttribute("Cash")
	if type(cash) ~= "number" or cash ~= cash or cash <= 0 or cash == math.huge then
		return 0
	end
	return math.floor(cash * GachaService.MoneyMulti(player))
end

-- Pays the pad's Cash to the player unless it is cooling down. Returns the amount paid (0 if none).
function MoneyService.Collect(player, pad, now)
	if not CollectionService:HasTag(pad, "WinPad") then
		return 0
	end
	local cash = pad:GetAttribute("Cash")
	if type(cash) ~= "number" or cash <= 0 then
		return 0
	end
	cash = math.floor(cash * GachaService.MoneyMulti(player)) -- Base Money Multi from stat points
	now = now or os.clock()
	local perPlayer = lastCollect[player]
	if not perPlayer then
		perPlayer = setmetatable({}, { __mode = "k" })
		lastCollect[player] = perPlayer
	end
	local last = perPlayer[pad]
	if last and now - last < MoneyService.COOLDOWN then
		return 0
	end
	if MoneyService.Award(player, cash) == nil then
		return 0
	end
	perPlayer[pad] = now
	return math.floor(cash) -- what was actually paid
end

-- The player who owns the runner this part belongs to (RunnerService tags runners with Owner = UserId).
function MoneyService.PlayerFromPart(part)
	local runner = part:FindFirstAncestorOfClass("Model")
	local owner = runner and runner:GetAttribute("Owner")
	if type(owner) ~= "number" then
		return nil
	end
	return Players:GetPlayerByUserId(owner)
end

-- The WinPad touch handler's body (rules audit ECON-11). A touch is never a win: a track is paid once, at its finish, by
-- Server/RaceService (NPC runs: MoneyService.Quote on a won race; other runs: MoneyService.Collect as the rail passes
-- the pad), and a lost race or a stop pays nothing (design doc 3). So a touch pays nothing. Returns the amount paid (0).
function MoneyService.PadTouched(_player, _pad)
	return 0
end

function MoneyService.Start()
	Players.PlayerAdded:Connect(MoneyService.Setup)
	for _, player in Players:GetPlayers() do
		MoneyService.Setup(player)
	end

	local function watchPad(pad)
		pad.Touched:Connect(function(hit)
			local player = MoneyService.PlayerFromPart(hit)
			if player then
				MoneyService.PadTouched(player, pad)
			end
		end)
	end
	CollectionService:GetInstanceAddedSignal("WinPad"):Connect(watchPad)
	for _, pad in CollectionService:GetTagged("WinPad") do
		watchPad(pad)
	end
end

return MoneyService
