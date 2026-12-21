--!nonstrict
-- Global leaderboards (docs/LEADERBOARD_SPEC.md). Server only, no remote: scores go to one OrderedDataStore per
-- board when a player leaves and every WRITE_INTERVAL; the top rows are read every REFRESH and written on the
-- signs in the spawn area (Shared/SpawnArea builds them). Every DataStore call is in pcall: a failure keeps the
-- last good rows, and without a store the signs say "No data yet".

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterCatalog = require(Shared.CharacterCatalog)
local Config = require(Shared.LeaderboardConfig)
local HudFormat = require(Shared.HudFormat)
local PlayerData = require(script.Parent.PlayerData)
local RunnerFactory = require(Shared.RunnerFactory)

-- A static runner rig of `spec` (docs/WORLD_REDESIGN_SPEC.md section 1: no car models), named "Runner", feet on
-- `cframe`, at `scale`; every part anchored and out of the physics (RunnerFactory builds it that way).
local function displayRunner(spec, cframe, scale)
	local rig = RunnerFactory.build(spec.Id)
	rig.Name = "Runner"
	local label = rig:FindFirstChild("NameLabel")
	if label then
		label:Destroy() -- the pedestal has its own label
	end
	rig:ScaleTo(scale)
	rig:PivotTo(cframe * CFrame.new(0, RunnerFactory.HIP_HEIGHT * scale, 0))
	return rig
end

local LeaderboardService = {}

local storeLookup = nil -- nil: the real DataStore; false: no store; function(storeName): tests
local nameLookup = nil
local names = {} -- userId -> name (successful lookups only)
local tops = {} -- board id -> rows of the last successful read
local started = false
-- `only`: board id -> true to limit a Write / Refresh to those boards; nil = every board.
local function active(board, only)
	return only == nil or only[board.Id] == true
end

-- Tests: fn(storeName) returns an OrderedDataStore-like object. false = no store, nil = the real DataStore.
function LeaderboardService.SetStore(fn)
	storeLookup = fn
	if fn == false then
		tops = {}
	end
end

-- Tests: fn(userId) -> name. nil = Players:GetNameFromUserIdAsync.
function LeaderboardService.SetNameLookup(fn)
	nameLookup = fn
	names = {}
end

local function storeFor(board)
	if storeLookup == false then
		return nil
	end
	local ok, store = pcall(function()
		if storeLookup then
			return storeLookup(board.Store)
		end
		return DataStoreService:GetOrderedDataStore(board.Store)
	end)
	return ok and store or nil
end

local function userIdOf(player)
	if player:IsA("Player") then
		return player.UserId
	end
	return player:GetAttribute("UserId") -- fake players (tests)
end

local function whole(value)
	if type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then
		return 0
	end
	-- OrderedDataStore holds int64: past 9e18 a board score ties at the top (MoneyEarned uses moneyScore instead).
	return math.min(math.floor(value), 9e18)
end

-- The MONEY EARNED board's stored score (rules audit W2-04): the whole amount up to 9e18, as before, so entries written
-- before stay in order; above it, 9e18 plus a whole number of 1,024-steps (a double's step there) growing with the
-- logarithm of the amount, so lifetime Money up to the 1e30 cap keeps its order and stays under int64's 2^63.
-- moneyFromScore turns a score back into the amount the sign shows (to about 13 significant digits above 9e18).
local SCALE_FROM = 9e18
local SCALE_STEP = 1024
local SCALE_PER_LOG = 8e12 -- steps per natural-log unit: ln(1e30 / 9e18) x 8e12 x 1,024 = 2.08e17, under 2^63 - 9e18
local MONEY_CAP = 1e30
local function moneyScore(value)
	if type(value) ~= "number" or value ~= value or value <= SCALE_FROM then
		return whole(value)
	end
	local steps = math.floor(math.log(math.min(value, MONEY_CAP) / SCALE_FROM) * SCALE_PER_LOG)
	return SCALE_FROM + SCALE_STEP * steps
end

local function moneyFromScore(score)
	if type(score) ~= "number" or score <= SCALE_FROM then
		return score
	end
	return SCALE_FROM * math.exp((score - SCALE_FROM) / SCALE_STEP / SCALE_PER_LOG)
end

-- The player's score on every board, as integers.
function LeaderboardService.Scores(player)
	local rarest = 0
	local owned = player:FindFirstChild("GachaData")
	for _, character in owned and owned:GetChildren() or {} do
		local spec = CharacterCatalog.Get(character.Name)
		if spec and type(spec.Chance) == "number" then
			rarest = math.max(rarest, spec.Chance)
		end
	end
	return {
		MoneyEarned = moneyScore(player:GetAttribute("MoneyEarned")),
		Rolls = whole(player:GetAttribute("Rolls")),
		RarestCharacter = whole(rarest),
		Ascension = whole(player:GetAttribute("Ascension")), -- design doc 4.52: the rank; 0 is never written
	}
end

-- Writes the player's scores. Returns true when at least one board was written.
function LeaderboardService.Write(player, only)
	if PlayerData.TestSave or PlayerData.Isolated then
		return false -- a test save or a harness session must not overwrite the tester's real board entries
	end
	if player:GetAttribute("DataLoaded") ~= true or player:GetAttribute("DataFailed") == true then
		return false -- never from a save that did not load
	end
	local userId = userIdOf(player)
	if type(userId) ~= "number" then
		return false
	end
	local key = tostring(userId)
	local scores = LeaderboardService.Scores(player)
	local wrote = false
	for _, board in Config.Boards do
		local score = scores[board.Id]
		local store = active(board, only) and score > 0 and storeFor(board)
		if store then
			local ok = pcall(function()
				store:SetAsync(key, score)
			end)
			wrote = wrote or ok
		end
	end
	return wrote
end

local function nameOf(userId)
	if names[userId] then
		return names[userId]
	end
	local ok, name = pcall(function()
		if nameLookup then
			return nameLookup(userId)
		end
		return Players:GetNameFromUserIdAsync(userId)
	end)
	if ok and type(name) == "string" and name ~= "" then
		names[userId] = name
		return name
	end
	return "Player " .. tostring(userId)
end

-- The catalog character a RarestCharacter score stands for, or nil.
local function characterByChance(score)
	for _, spec in CharacterCatalog.Everything() do
		if spec.Chance == score then
			return spec
		end
	end
	return nil
end

-- A row's value column (LEADERBOARD_SPEC "Returning", B1 two columns, B4 " rolls"): never the name.
local function valueText(board, entry)
	if board.Id == "RarestCharacter" then
		local spec = characterByChance(entry.Score)
		return (spec and spec.Name .. "  " or "") .. HudFormat.Odds(entry.Score)
	elseif board.Id == "MoneyEarned" then
		return HudFormat.MoneyText(moneyFromScore(entry.Score))
	elseif board.Id == "Rolls" then
		return HudFormat.Short(entry.Score) .. " rolls"
	elseif board.Id == "Ascension" then
		return "Rank " .. tostring(entry.Score) -- proposed (docs/ASCENSION_SPEC.md section 8)
	end
	return tostring(entry.Score)
end

-- Fills Board_<Id>'s rows (Shared/SpawnArea): Rank, Name, Value labels; an empty board says NO_DATA in Row1, the rest blank.
local function render(board)
	local area = Workspace:FindFirstChild("SpawnArea")
	local signs = area and area:FindFirstChild("Leaderboards")
	local sign = signs and signs:FindFirstChild("Board_" .. board.Id)
	local gui = sign and sign:FindFirstChild("Board")
	if not gui then
		return
	end
	local rows = tops[board.Id] or {}
	for i = 1, Config.TOP_N do
		local row = gui:FindFirstChild("Row" .. i, true)
		if row then
			local rank, name, value =
				row:FindFirstChild("Rank", true), row:FindFirstChild("Name", true), row:FindFirstChild("Value", true)
			local entry = rows[i]
			if rank then
				rank.Text = entry and tostring(i) or ""
			end
			if name then
				name.Text = entry and entry.Name or ((i == 1 and #rows == 0) and Config.NO_DATA or "")
			end
			if value then
				value.Text = entry and valueText(board, entry) or ""
			end
		end
	end
end

-- Best Roll Ever pedestal (docs/LEADERBOARD_SPEC.md 3a): row 1 of the RarestCharacter board, with its character on the platform.
local function renderBestRoll()
	local area = Workspace:FindFirstChild("SpawnArea")
	local best = area and area:FindFirstChild("BestRoll")
	local pedestal = best and best:FindFirstChild("Pedestal")
	local stats = pedestal and pedestal:FindFirstChild("Stats")
	local mount = pedestal and pedestal:FindFirstChild("CharacterMount")
	if not (stats and mount) then
		return
	end
	local row = (tops.RarestCharacter or {})[1]
	local spec = row and characterByChance(row.Score)
	stats.Odds.Text = row and HudFormat.Odds(row.Score) or Config.NO_DATA
	stats.Character.Text = spec and spec.Name or ""
	stats.Player.Text = row and "by " .. row.Name or ""
	local id = spec and spec.Id or nil
	if best:GetAttribute("CharacterId") == id then
		return -- same character: keep the model the clients are turning
	end
	best:SetAttribute("CharacterId", id)
	local old = best:FindFirstChild("Runner")
	if old then
		old:Destroy()
	end
	if spec then
		displayRunner(spec, mount.WorldCFrame, Config.BEST_ROLL.MODEL_SCALE).Parent = best
	end
end

-- Reads every board and writes the signs. Yields (DataStore, name lookups).
function LeaderboardService.Refresh(only)
	for _, board in Config.Boards do
		local store = active(board, only) and storeFor(board)
		if store then
			local ok, page = pcall(function()
				return store:GetSortedAsync(false, Config.TOP_N):GetCurrentPage()
			end)
			if ok and type(page) == "table" then
				local rows = {}
				for i = 1, math.min(#page, Config.TOP_N) do
					local userId = tonumber(page[i].key)
					if userId and type(page[i].value) == "number" then
						table.insert(rows, { UserId = userId, Name = nameOf(userId), Score = page[i].value })
					end
				end
				tops[board.Id] = rows
			end
		end
		render(board)
	end
	renderBestRoll()
end

-- The last successful read of a board: { { UserId, Name, Score }, ... }, highest first, at most TOP_N.
function LeaderboardService.Top(id)
	return table.clone(tops[id] or {})
end

-- `boardIds` (optional): only these boards are written and read (Main passes LeaderboardConfig.LIVE_BOARDS: all three since
-- the Sakura Dojo Hub, item 2, LEADERBOARD_SPEC "Returning"). Omitted: every board.
function LeaderboardService.Start(boardIds)
	if started then
		return
	end
	started = true
	local only = nil
	if type(boardIds) == "table" then
		only = {}
		for _, id in boardIds do
			only[id] = true
		end
	end
	PlayerData.OnLeaving(function(player)
		LeaderboardService.Write(player, only)
	end)
	local function quiet()
		return ReplicatedStorage:GetAttribute("ServerTestRunning") ~= true -- the harness runs it with a fake store
	end
	task.spawn(function()
		while true do
			if quiet() then
				local ok, err = pcall(LeaderboardService.Refresh, only) -- one failed refresh never ends the loop (LC-08)
				if not ok then
					warn("LeaderboardService.Refresh: " .. tostring(err))
				end
			end
			task.wait(Config.REFRESH)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(Config.WRITE_INTERVAL)
			if quiet() then
				for _, player in Players:GetPlayers() do
					local ok, err = pcall(LeaderboardService.Write, player, only)
					if not ok then
						warn("LeaderboardService.Write: " .. tostring(err))
					end
				end
			end
		end
	end)
end

return LeaderboardService
