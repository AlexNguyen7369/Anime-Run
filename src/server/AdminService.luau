--!nonstrict
-- Chat admin commands (/money, /give, /tp, ...; /help lists them). No Speed commands: there is no Speed stat
-- (owner 2026-11-01, design doc 4.13). The server decides everything:
-- a command runs only if AdminService.IsAdmin(sender) (Server/AdminConfig), and the only remote is the
-- reply to the sender (Remotes.AdminMessage, shown in chat by Client/AdminChat). Spec: docs/ADMIN_COMMANDS_SPEC.md.
-- From Studio's command bar (server): require(game.ServerScriptService.Server.AdminService).Run(player, "/money 1m")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local BigMoney = require(Shared.BigMoney)
local CharacterCatalog = require(Shared.CharacterCatalog)
local WeatherConfig = require(Shared.WeatherConfig)
local VfxArea = require(Shared.VfxArea)
local AdminConfig = require(script.Parent.AdminConfig)
local BossEventService = require(script.Parent.BossEventService)
local RunnerService = require(script.Parent.RunnerService)
local GachaService = require(script.Parent.GachaService)
local MoneyService = require(script.Parent.MoneyService)
local PlayerData = require(script.Parent.PlayerData)
local RebirthConfig = require(Shared.RebirthConfig)
local SidekickConfig = require(Shared.SidekickConfig)
local SidekickService = require(script.Parent.SidekickService)
local RelicConfig = require(Shared.RelicConfig)
local RelicService = require(script.Parent.RelicService)
local UpgradeService = require(script.Parent.UpgradeService)
local WeatherService = require(script.Parent.WeatherService)
local WorldTravel = require(script.Parent.WorldTravel)

local AdminService = {}

AdminService.AllowStudio = AdminConfig.ALLOW_IN_STUDIO == true

local MAX_MONEY = 1e30 -- same cap as PlayerData MAX_MONEY
local SUFFIX = { k = 1e3, m = 1e6, b = 1e9, t = 1e12 }

local groupRank = setmetatable({}, { __mode = "k" }) -- player -> rank in the owning group (cached)
local rankFailedAt = setmetatable({}, { __mode = "k" }) -- player -> os.clock() of their last lookup that failed every try
local rankLooking = setmetatable({}, { __mode = "k" }) -- player -> os.clock() its running lookup began (others wait for it)
local replyRemote = nil -- Remotes.AdminMessage, made by Start()

-- The race run a /tp moves. Tests may swap this out.
function AdminService.RunOf(player)
	return RunnerService.GetRun(player)
end

local function userIdOf(player)
	local ok, id = pcall(function()
		if player:IsA("Player") then
			return player.UserId
		end
		return player:GetAttribute("UserId")
	end)
	return ok and type(id) == "number" and id or nil
end

AdminService.RANK_TRIES = 3 -- placeholder: GetRankInGroup tries per check before the check reports "unknown"
AdminService.RANK_WAIT = 1 -- placeholder: seconds between those tries
-- placeholder: seconds a lookup that failed every try holds: checks then answer "unknown" at once, without a request
-- (docs/BUGS.md admin-ranklookup-yield). Under WorldTravel.ADMIN_RECHECK, so each arrival recheck looks again.
AdminService.RANK_RETRY_AFTER = 5
-- placeholder: seconds a check waits for another check's running lookup. Longer (the lookup's thread was killed or hangs):
-- "unknown" (no admin), and the lookup counts as gone, so the next check looks again.
AdminService.RANK_LOOK_TIMEOUT = 10

-- Test seams: the owning group of `player`'s check (nil: not a group game, or not a real Player) and their rank in it.
AdminService.GroupOf = function(player)
	local group = game.CreatorId ~= 0 and game.CreatorType == Enum.CreatorType.Group and player:IsA("Player")
	return group and game.CreatorId or nil
end
AdminService.RankOf = function(player, groupId)
	return player:GetRankInGroup(groupId)
end

-- Returns true for an admin. false, "unknown": a group rank lookup failed every try (Server/WorldTravel's arrival
-- check waits and asks again instead of taking them for a guest).
function AdminService.IsAdmin(player)
	if typeof(player) ~= "Instance" or player.Parent == nil then
		return false -- nil, or a player that left / a destroyed stand-in
	end
	local id = userIdOf(player)
	if id then
		if table.find(AdminConfig.UserIds, id) then
			return true
		end
		if game.CreatorId ~= 0 and game.CreatorType == Enum.CreatorType.User and id == game.CreatorId then
			return true
		end
		local groupId = AdminService.GroupOf(player)
		if groupId then
			while rankLooking[player] and os.clock() - rankLooking[player] < AdminService.RANK_LOOK_TIMEOUT do
				task.wait(0.05) -- one lookup per player at a time: wait for the running one
			end
			if rankLooking[player] then
				rankLooking[player] = nil -- killed or hung: the next check looks again
				return false, "unknown"
			end
			local failedAt = rankFailedAt[player]
			local held = failedAt ~= nil and os.clock() - failedAt < AdminService.RANK_RETRY_AFTER
			if groupRank[player] == nil and not held then
				-- a failed lookup is kept only for RANK_RETRY_AFTER: tried again on a check after that
				rankLooking[player] = os.clock()
				for try = 1, AdminService.RANK_TRIES do
					local ok, rank = pcall(AdminService.RankOf, player, groupId)
					if ok and type(rank) == "number" then
						groupRank[player] = rank
						break
					elseif try < AdminService.RANK_TRIES then
						task.wait(AdminService.RANK_WAIT)
						if player.Parent == nil then
							rankLooking[player] = nil
							return false -- left during the wait
						end
					end
				end
				rankLooking[player] = nil
				rankFailedAt[player] = if groupRank[player] == nil then os.clock() else nil
			end
			if player.Parent == nil then
				return false
			end
			if (groupRank[player] or 0) >= AdminConfig.GROUP_MIN_RANK then
				return true
			end
			if groupRank[player] == nil and not (AdminService.AllowStudio == true and RunService:IsStudio()) then
				return false, "unknown"
			end
		end
	end
	return AdminService.AllowStudio == true and RunService:IsStudio()
end

-- "/Money 5 me" -> "money", { "5", "me" }. nil for anything that is not a "/" command.
function AdminService.Parse(text)
	if type(text) ~= "string" or text:sub(1, 1) ~= "/" then
		return nil
	end
	local words = {}
	for word in text:sub(2):gmatch("%S+") do
		table.insert(words, word)
	end
	if #words == 0 then
		return nil
	end
	return table.remove(words, 1):lower(), words
end

-- "1500", "1,500", "1.5k", "2m", "3B", "1t", "1e6", "-50" -> number. nil for anything else.
function AdminService.ParseNumber(s)
	if type(s) ~= "string" then
		return nil
	end
	s = s:gsub(",", ""):lower()
	local scale = 1
	local last = s:sub(-1)
	if SUFFIX[last] then
		scale = SUFFIX[last]
		s = s:sub(1, -2)
	end
	if not s:match("^[%+%-]?%d*%.?%d+$") and not s:match("^[%+%-]?%d+%.?%d*e[%+%-]?%d+$") then
		return nil
	end
	local n = tonumber(s)
	if n == nil or n ~= n or n == math.huge or n == -math.huge then
		return nil
	end
	n *= scale
	if n ~= n or n == math.huge or n == -math.huge then
		return nil
	end
	return n
end

-- me (default) / all / the start of a Name or DisplayName (one match). Returns a list or nil, message.
local function resolveTargets(sender, word)
	if word == nil or word:lower() == "me" then
		return { sender }
	end
	local lower = word:lower()
	if lower == "all" then
		local list = Players:GetPlayers()
		return #list > 0 and list or { sender }
	end
	local found = {}
	local candidates = Players:GetPlayers()
	if not table.find(candidates, sender) then
		table.insert(candidates, sender)
	end
	for _, p in candidates do
		local display = p:IsA("Player") and p.DisplayName or p.Name
		if p.Name:lower():sub(1, #lower) == lower or display:lower():sub(1, #lower) == lower then
			table.insert(found, p)
		end
	end
	if #found == 1 then
		return found
	end
	return nil, #found == 0 and ("No player matches '" .. word .. "'.") or ("'" .. word .. "' matches several players.")
end

local function moneyValue(player)
	return MoneyService.Setup(player)
end

local function amount(args)
	return AdminService.ParseNumber(args[1])
end

local function positiveAmount(args)
	local n = amount(args)
	return n and n > 0 and n or nil
end

-- Each command: Usage, Help, Min/Max arguments before the optional target, Check(args) -> value or nil
-- (validated before anything changes) and Apply(target, value) -> ok, message.
AdminService.Commands = {
	help = {
		Usage = "/help",
		Help = "list the admin commands",
		Min = 0,
		Max = 0,
		NoTarget = true,
	},
	money = {
		Usage = "/money <amount> [player]",
		Help = "set Money (1.5k, 2m, 3b work)",
		Min = 1,
		Max = 1,
		Check = function(args)
			local n = amount(args)
			return n and n >= 0 and n <= MAX_MONEY and math.floor(n) or nil
		end,
		Apply = function(p, n)
			moneyValue(p).Value = n
			return true, "Money = " .. n
		end,
	},
	addmoney = {
		Usage = "/addmoney <amount> [player]",
		Help = "add (or with a minus, take) Money",
		Min = 1,
		Max = 1,
		Check = function(args)
			local n = amount(args)
			return n and math.abs(n) <= MAX_MONEY and (n >= 0 and math.floor(n) or -math.floor(-n)) or nil
		end,
		Apply = function(p, n)
			if BigMoney.LIVE then -- exact past 2^53 (docs/BIG_MONEY_DESIGN.md)
				MoneyService.Adjust(p, n)
				return true, "Money = " .. BigMoney.toString(MoneyService.Balance(p))
			end
			local money = moneyValue(p)
			money.Value = math.clamp(money.Value + n, 0, MAX_MONEY)
			return true, "Money = " .. money.Value
		end,
	},
	givemoney = {
		Usage = "/givemoney <amount> [player]",
		Help = "add positive Money",
		Min = 1,
		Max = 1,
		Check = function(args)
			local n = positiveAmount(args)
			return n and n <= MAX_MONEY and math.floor(n) or nil
		end,
		Apply = function(p, n)
			if BigMoney.LIVE then -- exact past 2^53 (docs/BIG_MONEY_DESIGN.md)
				MoneyService.Adjust(p, n)
				return true, "Money = " .. BigMoney.toString(MoneyService.Balance(p))
			end
			local money = moneyValue(p)
			money.Value = math.clamp(money.Value + n, 0, MAX_MONEY)
			return true, "Money = " .. money.Value
		end,
	},
	gems = {
		Usage = "/gems <amount> [player]",
		Help = "set Gems (1.5k, 2m, 3b work)",
		Min = 1,
		Max = 1,
		Check = function(args)
			local n = amount(args)
			return n and n >= 0 and n <= MAX_MONEY and math.floor(n) or nil
		end,
		Apply = function(p, n)
			p:SetAttribute("Gems", n)
			return true, "Gems = " .. n
		end,
	},
	sidekick = {
		Usage = "/sidekick <id> [player]",
		Help = "add one Sidekick to the bag",
		Min = 1,
		Max = 1,
		Check = function(args)
			local id = args[1]:lower()
			return SidekickConfig.Get(id) and id or nil
		end,
		Apply = function(p, id)
			local ok, message = SidekickService.Grant(p, id)
			return ok, ok and ("added " .. id) or message
		end,
	},
	relic = {
		Usage = "/relic <id> [player]",
		Help = "add one Relic to the bag",
		Min = 1,
		Max = 1,
		Check = function(args)
			local id = args[1]:lower()
			return RelicConfig.Get(id) and id or nil
		end,
		Apply = function(p, id)
			local ok, message = RelicService.Grant(p, id)
			return ok, ok and ("added " .. id) or message
		end,
	},
	relics = {
		Usage = "/relics [player]",
		Help = "add one of every Relic to the bag",
		Min = 0,
		Max = 0,
		Check = function()
			return true
		end,
		Apply = function(p)
			local added = 0
			local seen = {} -- a universal Relic sits on every boss's list
			for _, boss in RelicConfig.Order do
				for _, row in RelicConfig.Bosses[boss] do
					if not seen[row.Id] and RelicService.Grant(p, row.Id) then
						added += 1
					end
					seen[row.Id] = true
				end
			end
			return true, "added " .. added .. " Relics"
		end,
	},
	boss = {
		Usage = "/boss [raga|mage|king]",
		Help = "start a boss event now (a random boss, or the one named), or end the running one",
		Min = 0,
		Max = 1,
		NoTarget = true,
		Check = function(args)
			if not args[1] then
				return true -- the random pick
			end
			return ({ raga = "boss_raga", mage = "boss_mage", king = "boss_king" })[args[1]:lower()]
		end,
		Apply = function(_, id)
			if BossEventService.State().Phase ~= "Idle" then
				BossEventService.End("Timeout") -- pays nothing
				return true, "boss event ended"
			end
			local ok, message = BossEventService.Start("Admin", id ~= true and id or nil)
			return ok, ok and "boss event started" or message
		end,
	},
	elfboss = {
		Usage = "/elfboss",
		Help = "start The Elf Mage's boss event now (owner 2026-11-11)",
		Min = 0,
		Max = 0,
		NoTarget = true,
		Check = function()
			return true
		end,
		Apply = function()
			local ok, message = BossEventService.Start("Admin", "boss_mage")
			return ok, ok and "boss event started" or message
		end,
	},
	skiptime = {
		Usage = "/skiptime",
		Help = "skip the boss event's 1 minute preparation (owner 2026-11-12, for tests)",
		Min = 0,
		Max = 0,
		NoTarget = true,
		Check = function()
			return true
		end,
		Apply = function()
			local ok, message = BossEventService.SkipPrep()
			return ok, ok and "preparation skipped" or message
		end,
	},
	setrebirth = {
		Usage = "/setrebirth <level> [player]",
		Help = "set the rebirth level (Money is not reset)",
		Min = 1,
		Max = 1,
		Check = function(args)
			local n = amount(args)
			return n and n >= 0 and n <= 1e6 and math.floor(n) or nil
		end,
		Apply = function(p, n)
			p:SetAttribute("RebirthLevel", RebirthConfig.CleanLevel(n))
			-- design doc 4.52: RebirthBest follows it up, never down (a lower level here is a test of the current level)
			p:SetAttribute("RebirthBest", RebirthConfig.Best(p:GetAttribute("RebirthBest"), n))
			GachaService.RefreshPoints(p)
			GachaService.RefreshMultipliers(p)
			return true, string.format("Rebirth %d (x%s Luck)", n, tostring(RebirthConfig.LuckMulti(n)))
		end,
	},
	luck = {
		Usage = "/luck <multiplier> [player]",
		Help = "set a session-only direct Luck multiplier",
		Min = 1,
		Max = 1,
		Check = function(args)
			local n = amount(args)
			return n and n >= 1 and n <= MAX_MONEY and n or nil
		end,
		Apply = function(p, n)
			p:SetAttribute("AdminLuck", n)
			return true, "Luck = " .. n .. "x"
		end,
	},
	giveluck = {
		Usage = "/giveluck <multiplier> [player]",
		Help = "set a session-only direct Luck multiplier",
		Min = 1,
		Max = 1,
		Check = function(args)
			local n = amount(args)
			return n and n >= 1 and n <= MAX_MONEY and n or nil
		end,
		Apply = function(p, n)
			p:SetAttribute("AdminLuck", n)
			return true, "Luck = " .. n .. "x"
		end,
	},
	resetluck = {
		Usage = "/resetluck [player]",
		Help = "remove the session-only direct Luck multiplier",
		Min = 0,
		Max = 0,
		Check = function()
			return true
		end,
		Apply = function(p)
			p:SetAttribute("AdminLuck", nil)
			return true, "Luck reset"
		end,
	},
	weather = {
		Usage = "/weather <clear|rain|night|gold|aurora|off>",
		Help = "set the server weather",
		Min = 1,
		Max = 1,
		NoTarget = true,
		Check = function(args)
			local id = args[1]:lower()
			if id == "off" then
				return ""
			end
			return WeatherConfig.Events[id] and id or nil
		end,
		Apply = function(_, id)
			if WeatherService.SetEvent(id) then
				return true, id == "" and "Weather off" or ("Weather = " .. WeatherConfig.Events[id].Name)
			end
			return false, "Could not set weather"
		end,
	},
	give = {
		Usage = "/give <carId|all> [player]",
		Help = "add a character (or every character) to the index",
		Min = 1,
		Max = 1,
		Check = function(args)
			local id = args[1]:lower()
			if id == "all" then
				return id
			end
			local spec = CharacterCatalog.Get(id)
			return spec and spec.Rollable and id or nil
		end,
		Apply = function(p, id)
			GachaService.Setup(p)
			if id == "all" then
				for _, spec in CharacterCatalog.Rollable() do
					GachaService.Grant(p, spec.Id)
				end
				return true, "gave every character"
			end
			local isNew = GachaService.Grant(p, id)
			return true, isNew and ("gave " .. id) or (id .. " already owned")
		end,
	},
	narito = {
		Usage = "/narito [player]",
		Help = "add Narito to the index",
		Min = 0,
		Max = 0,
		Check = function()
			return true
		end,
		Apply = function(p)
			return AdminService.Commands.give.Apply(p, "leaf_hero")
		end,
	},
	kami = {
		Usage = "/kami [player]",
		Help = "give and equip Kami, the admin test runner (800 studs/s, this session only)",
		Min = 0,
		Max = 0,
		Check = function()
			return true
		end,
		Apply = function(p)
			GachaService.Setup(p)
			p:SetAttribute("AdminKami", true)
			if GachaService.Equip(p, CharacterCatalog.KAMI_ID) then
				return true, "equipped Kami (800 studs/s)"
			end
			return false, "could not equip Kami"
		end,
	},
	equip = {
		Usage = "/equip <carId> [player]",
		Help = "equip an owned character",
		Min = 1,
		Max = 1,
		Check = function(args)
			local id = args[1]:lower()
			return CharacterCatalog.Get(id) and id or nil
		end,
		Apply = function(p, id)
			if GachaService.Equip(p, id, true) then
				return true, "equipped " .. id
			end
			return false, id .. " is not owned (use /give " .. id .. ")"
		end,
	},
	roll = {
		Usage = "/roll [count] [player]",
		Help = "roll the gacha now (1-" .. AdminConfig.MAX_ROLLS .. " times)",
		Min = 0,
		Max = 1,
		TargetIfNotNumber = true,
		Check = function(args)
			local n = args[1] == nil and 1 or amount(args)
			return n and n == math.floor(n) and n >= 1 and n <= AdminConfig.MAX_ROLLS and n or nil
		end,
		Apply = function(p, n)
			local got, rolled = {}, 0
			for _ = 1, n do
				local id, isNew = GachaService.Roll(p)
				if id == nil then
					break -- refused (not loaded, travelling, no room): GachaService.Roll returns nil
				end
				rolled += 1
				if isNew then
					table.insert(got, id)
				end
			end
			if rolled == 0 then
				return false, p.Name .. " cannot roll now"
			end
			return true, ("rolled %d; new: %s"):format(rolled, #got > 0 and table.concat(got, ", ") or "none")
		end,
	},
	wipe = {
		Usage = "/wipe [player]",
		Help = "reset Money, Gems, characters, Sidekicks, summon pity, Relics, stat points, upgrades and Ascension",
		Min = 0,
		Max = 0,
		Check = function()
			return true
		end,
		Apply = function(p)
			moneyValue(p).Value = 0
			p:SetAttribute("Gems", 0)
			p:SetAttribute("BossCredit", 0)
			p:SetAttribute("RebirthLevel", 0)
			-- design doc 4.52 (proposed): a wipe is a full test reset, so the highest rebirth and Ascension go too; before
			-- GachaService.Apply, which counts the stat points from RebirthBest
			p:SetAttribute("RebirthBest", 0)
			p:SetAttribute("Ascension", 0)
			p:SetAttribute("AscensionPoints", 0)
			require(script.Parent.AscensionService).ApplyPerks(p, {}) -- perks too (ASCENSION_SPEC 11.2, proposed)
			local stats = p:FindFirstChild("leaderstats")
			local rebirth = stats and stats:FindFirstChild("Rebirth")
			if rebirth then
				rebirth.Value = 0
			end
			for _, id in { "Luck", "Money", "Speed" } do
				p:SetAttribute("Boost_" .. id, 0)
				p:SetAttribute("BoostUntil_" .. id, 0)
			end
			p:SetAttribute("DailyStreak", 0)
			p:SetAttribute("DailyLast", -1)
			GachaService.Apply(p, {})
			UpgradeService.Apply(p, {}) -- after the gacha reset, so TurboCount starts from Rolls = 0
			SidekickService.Apply(p, {})
			RelicService.Apply(p, {})
			return true, "wiped"
		end,
	},
	-- No target: this erases a save, so it never reaches another player or "all" (design doc 4.13).
	newplayer = {
		Usage = "/newplayer",
		Help = "erase your own save and leave; your next join is a brand new player",
		Min = 0,
		Max = 0,
		NoTarget = true,
		Check = function()
			return true
		end,
		Apply = function(p)
			if not PlayerData.ResetToNew(p) then
				return false, "Could not reset the save"
			end
			-- deferred so the command's reply goes out first
			task.defer(p.Kick, p, "Save erased. Rejoin (in Studio: Stop, then Play) to start as a new player.")
			return true, "save erased"
		end,
	},
	-- World travel (design doc 4.47): the World 2 gate is locked, so admins go by command.
	world1 = {
		Usage = "/world1 [player]",
		Help = "send to the World 1 place",
		Min = 0,
		Max = 0,
		Check = function()
			return 1
		end,
		Apply = function(p, id)
			return WorldTravel.Go(p, id)
		end,
	},
	world2 = {
		Usage = "/world2 [player]",
		Help = "send to the World 2 place (its gate is locked for everyone else)",
		Min = 0,
		Max = 0,
		Check = function()
			return 2
		end,
		Apply = function(p, id)
			return WorldTravel.Go(p, id)
		end,
	},
	tp = {
		Usage = "/tp <track number | vfxarea | home> [player]",
		Help = "move the runner to a track, or walk to the VFX showcase area or back to spawn",
		Min = 1,
		Max = 1,
		Check = function(args)
			local place = string.lower(args[1] or "")
			if place == "vfxarea" or place == "home" then
				return place
			end
			local n = amount(args)
			return n and n == math.floor(n) and n >= 1 and n or nil
		end,
		Apply = function(p, n)
			if n == "vfxarea" or n == "home" then
				if n == "vfxarea" and not workspace:FindFirstChild("VfxArea") then
					VfxArea.Build().Parent = workspace -- built lazily: no live server pays for it until an admin goes there
				end
				local cf = n == "vfxarea" and VfxArea.SpawnCFrame() or RunnerService.WalkSpawnCFrame()
				if RunnerService.Teleport(p, cf) then
					return true, n == "vfxarea" and "in the VFX showcase area" or "back at the spawn"
				end
				return false, "no avatar to move"
			end
			local run = AdminService.RunOf(p)
			if not run or type(run.JumpToTrack) ~= "function" then
				return false, "no runner is racing"
			end
			if run:JumpToTrack(n) then
				return true, "at the start of Track " .. n
			end
			return false, "there is no Track " .. n
		end,
	},
}

local ORDER = {
	"help",
	"money",
	"addmoney",
	"givemoney",
	"gems",
	"sidekick",
	"relic",
	"relics",
	"boss",
	"elfboss",
	"skiptime", -- was missing: ORDER also registers the chat command (AdminService.Start)
	"setrebirth",
	"luck",
	"giveluck",
	"resetluck",
	"weather",
	"give",
	"narito",
	"kami",
	"equip",
	"roll",
	"wipe",
	"newplayer",
	"tp",
	"world1",
	"world2",
}

local function helpText()
	local lines = { "Admin commands:" }
	for _, name in ORDER do
		local cmd = AdminService.Commands[name]
		table.insert(lines, cmd.Usage .. "  " .. cmd.Help)
	end
	return table.concat(lines, "\n")
end

local function execute(sender, text)
	if not AdminService.IsAdmin(sender) then
		return false, "You are not an admin."
	end
	local name, args = AdminService.Parse(text)
	local cmd = name and AdminService.Commands[name]
	if not cmd then
		return false, "Unknown command. Type /help."
	end
	if name == "help" then
		return true, helpText()
	end
	if cmd.NoTarget then
		if #args < cmd.Min or #args > cmd.Max then
			return false, "Usage: " .. cmd.Usage
		end
		local value = cmd.Check(args)
		if value == nil then
			return false, "Usage: " .. cmd.Usage
		end
		return cmd.Apply(sender, value)
	end

	-- The last word is a target when there is one argument too many, or (for /roll) when it is not a number
	local targetWord = nil
	local extra = #args == cmd.Max + 1
	local wordNotCount = cmd.TargetIfNotNumber and #args == 1 and AdminService.ParseNumber(args[1]) == nil
	if extra or wordNotCount then
		targetWord = table.remove(args)
	end
	if #args < cmd.Min or #args > cmd.Max then
		return false, "Usage: " .. cmd.Usage
	end
	local value = cmd.Check(args)
	if value == nil then
		return false, "Usage: " .. cmd.Usage
	end
	local targets, err = resolveTargets(sender, targetWord)
	if not targets then
		return false, err
	end

	local anyOk, lastMessage = false, ""
	for _, target in targets do
		local ok, message
		if target:GetAttribute("Travelling") == true then
			-- Server/WorldTravel's freeze: the release save is written, so a change now would be lost
			ok, message = false, target.Name .. " is travelling"
		else
			ok, message = cmd.Apply(target, value)
		end
		anyOk = anyOk or ok
		lastMessage = (#targets > 1 and (target.Name .. ": ") or "") .. message
	end
	if #targets > 1 then
		lastMessage = ("%s for %d players"):format(anyOk and "done" or "failed", #targets)
	end
	if anyOk then
		print("[ADMIN] " .. sender.Name .. ": " .. text)
	end
	return anyOk, lastMessage
end

-- Runs one command for `sender`. Returns ok, message. Never errors.
function AdminService.Run(sender, text)
	local ok, result, message = pcall(execute, sender, text)
	if not ok then
		warn("[ADMIN] " .. tostring(result))
		return false, "Command failed."
	end
	return result == true, type(message) == "string" and message or ""
end

local function reply(player, message)
	if replyRemote and typeof(player) == "Instance" and player:IsA("Player") then
		replyRemote:FireClient(player, message)
	end
end

function AdminService.Start()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	replyRemote = remotes:FindFirstChild("AdminMessage")
	if not replyRemote then
		replyRemote = Instance.new("RemoteEvent")
		replyRemote.Name = "AdminMessage"
		replyRemote.Parent = remotes
	end

	if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
		local folder = TextChatService:FindFirstChild("AdminCommands")
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = "AdminCommands"
			folder.Parent = TextChatService
		end
		for _, name in ORDER do
			if not folder:FindFirstChild("Admin_" .. name) then
				local command = Instance.new("TextChatCommand")
				command.Name = "Admin_" .. name
				command.PrimaryAlias = "/" .. name
				command.AutocompleteVisible = false
				command.Triggered:Connect(function(source, text)
					local player = Players:GetPlayerByUserId(source.UserId)
					if player then
						local _, message = AdminService.Run(player, text)
						reply(player, message)
					end
				end)
				command.Parent = folder
			end
		end
	else
		local function watch(player)
			player.Chatted:Connect(function(text)
				local name = AdminService.Parse(text)
				if name and AdminService.Commands[name] then
					local _, message = AdminService.Run(player, text)
					reply(player, message)
				end
			end)
		end
		Players.PlayerAdded:Connect(watch)
		for _, player in Players:GetPlayers() do
			watch(player)
		end
	end
end

return AdminService
