--!nonstrict
-- Pays money into the player's stats. The server decides every number: a winnings pad (tag "WinPad")
-- carries a Cash attribute set by TrackBuilder, and the race pays it (Server/RaceService) as the runner passes it on a
-- win; a touch pays nothing (MoneyService.PadTouched). Nothing the client sends is ever used as an amount.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local GachaService = require(script.Parent.GachaService)

local MoneyService = {}

MoneyService.COOLDOWN = 5 -- seconds before the same player can collect from the same pad again

local MAX_MONEY = 1e30 -- same cap as PlayerData MAX_MONEY (owner 2026-10-27)
local MAX_AWARD = MAX_MONEY -- was 1e9, which silently refused Track 9-10 payouts

local lastCollect = setmetatable({}, { __mode = "k" }) -- player -> { [pad] = time }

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

-- The next storable balance above `value` (a double's step there: 1 below 2^53, 2 up to 2^54, 16,384 at 1e20).
local function nextStorable(value)
	if value < 2 ^ 53 then
		return value + 1
	end
	local _, e = math.frexp(value)
	return value + 2 ^ (e - 53)
end

-- Returns the new balance, or nil if the amount is not a sane number of at least $1 (or the player is travelling).
-- `sale`: something is taken in return (a bag or Relic sale). Past 2^53 a sale's price may not add exactly: it pays the
-- nearest storable amount, and never $0: a sum that rounds back to the old balance adds the smallest storable step
-- instead, so the bag can always be emptied (design doc 4.41 "Huge balances", owner 2026-11-30; rules audit ECON-08).
function MoneyService.Award(player, amount, sale)
	if frozen(player) or type(amount) ~= "number" or amount ~= amount or amount <= 0 or amount > MAX_AWARD then
		return nil
	end
	amount = math.floor(amount) -- whole dollars only
	if amount < 1 then
		return nil
	end
	local money = MoneyService.Setup(player)
	local balance = money.Value + amount
	if sale and balance == money.Value then
		balance = nextStorable(money.Value)
	end
	money.Value = math.min(balance, MAX_MONEY)
	-- Lifetime Money earned (leaderboard, docs/SAVE_SPEC.md): every award counts, spending never lowers it.
	player:SetAttribute("MoneyEarned", math.min((player:GetAttribute("MoneyEarned") or 0) + amount, MAX_MONEY))
	return money.Value
end

-- Adds Gems (design doc 4.35) to the player attribute Gems. Returns the new balance, or nil if the amount is not positive.
function MoneyService.AddGems(player, amount)
	if frozen(player) or type(amount) ~= "number" or amount ~= amount or amount < 1 then
		return nil
	end
	local gems = math.min((player:GetAttribute("Gems") or 0) + math.floor(amount), MAX_MONEY)
	player:SetAttribute("Gems", gems)
	return gems
end

-- Takes Gems (design doc 4.36). Returns the new balance, or nil (nothing taken) if the amount is not positive or too much,
-- or if the balance can not drop by exactly the amount (past 2^53 a spend could round to 0: free summons, SIDE-04).
function MoneyService.SpendGems(player, amount)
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
