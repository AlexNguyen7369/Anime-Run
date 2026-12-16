--!nonstrict
-- Analytics (design doc 7 "Analytics", owner 2026-12-09; docs/ANALYTICS_SPEC.md, every name there **proposed**). The
-- server sends Roblox AnalyticsService events: the onboarding funnel, an economy event for every Money and Gems source
-- and sink, and three custom events. Display and gameplay never change: every public function here returns nothing, runs
-- its work inside pcall and sends through task.spawn, so a failing or yielding AnalyticsService never blocks or fails
-- the game action that called it. No personal data: only the Player (Roblox attaches its own fields) and server values.
-- Tests inject an adapter (SetAdapter) in place of AnalyticsService:
--   { Economy = fn(player, flow, currency, amount, endingBalance, transactionType, itemSku, fields),
--     Onboarding = fn(player, step, stepName, fields), Custom = fn(player, eventName, value, fields) }
-- `flow` is "Source" or "Sink"; `fields` is an array of at most 3 strings (CustomField01..03), or nil.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AnalyticsEvents = {}

-- The two currencies (of Roblox's 10): Money is the leaderstat, Gems the player attribute.
AnalyticsEvents.MONEY = "Money"
AnalyticsEvents.GEMS = "Gems"

-- Transaction types: Roblox's Enum.AnalyticsEconomyTransactionType names (passed as .Name, as the guide asks).
AnalyticsEvents.T = {
	Gameplay = "Gameplay",
	Shop = "Shop",
	IAP = "IAP",
}

-- The onboarding funnel (LogOnboardingFunnelStepEvent): step number -> name. Numbers never change meaning; a new step
-- is appended (the guide: the dashboard keeps history per number).
AnalyticsEvents.STEPS = {
	"Joined", -- 1: a brand new save's first join (World 1), the funnel's anchor
	"Starter Picked", -- 2
	"First Roll", -- 3
	"First Race", -- 4: the first race finished, won or lost
	"First Race Won", -- 5
	"First Sidekick", -- 6
	"First Rebirth", -- 7
	"First Ascension", -- 8 (design doc 4.52; wired at integration through AnalyticsEvents.Ascended)
	"Team Full", -- 9: a team change that fills the third slot (owner 2026-12-16)
	"First Loss", -- 10: a World 1 NPC race lost with no rebirth (owner 2026-12-16)
	"First Upgrade", -- 11: the first upgrade-tree tile bought with no rebirth (owner 2026-12-16)
}

-- Steps 10 and 11 count only players with no rebirth: RebirthBest 0 (an Ascension needs RebirthBest 20).
function AnalyticsEvents.NeverReborn(player)
	return (tonumber(player:GetAttribute("RebirthBest")) or 0) == 0
		and (tonumber(player:GetAttribute("RebirthLevel")) or 0) == 0
end

local STEP_OF = {}
for step, name in AnalyticsEvents.STEPS do
	STEP_OF[name] = step
end

-- Custom event names (5 of Roblox's 100)
AnalyticsEvents.PANEL_OPENED = "PanelOpened"
AnalyticsEvents.BOSS_EVENT_ENTERED = "BossEventEntered"
AnalyticsEvents.DUEL_STARTED = "DuelStarted"
AnalyticsEvents.RELAY_STARTED = "RelayStarted"
AnalyticsEvents.RELAY_FINISHED = "RelayFinished"

-- The panels a client may report (Client/PanelSwitch's registered names). Anything else is refused, so the field's values
-- stay a short fixed list (the guide: 8,000 field-value combinations per place).
AnalyticsEvents.PANELS = {
	Backpack = true,
	BossGuide = true,
	Checkpoints = true,
	Daily = true,
	DuelInvite = true,
	DuelPick = true,
	Index = true,
	Market = true,
	Rebirth = true,
	Relay = true, -- the relay lobby (design doc 4.57, Client/RelayUi)
	RelayInvite = true, -- the relay accept card
	Settings = true,
	Shop = true,
	Sidekicks = true,
	Stats = true,
	Team = true,
	Upgrades = true,
}
AnalyticsEvents.PANEL_REMOTE = "PanelOpened"
AnalyticsEvents.PANEL_PER_MINUTE = 6 -- proposed: per player, in a rolling 60 s window
AnalyticsEvents.PANEL_REPEAT = 10 -- proposed: s before the same panel counts again for the same player

-- High-frequency payouts (race pay, roll auto sell, race Gems) are summed per player and sent once per FLUSH_SECONDS and
-- on leave (the guide: Roblox allows 120 + 20 x CCU events a minute for the whole place).
AnalyticsEvents.FLUSH_SECONDS = 60 -- proposed

-- AnalyticsService, read only when an event is sent (it is server-only; in Studio Roblox drops the events)
local function service()
	return game:GetService("AnalyticsService")
end
local function fieldsOf(list)
	if not list then
		return nil
	end
	local out = {}
	for i, value in list do
		out[Enum.AnalyticsCustomFieldKeys["CustomField0" .. i].Name] = value
	end
	return out
end
local ROBLOX = {
	Economy = function(player, flow, currency, amount, endingBalance, transactionType, itemSku, fields)
		service():LogEconomyEvent(
			player,
			Enum.AnalyticsEconomyFlowType[flow],
			currency,
			amount,
			endingBalance,
			transactionType,
			itemSku,
			fieldsOf(fields)
		)
	end,
	Onboarding = function(player, step, stepName, fields)
		service():LogOnboardingFunnelStepEvent(player, step, stepName, fieldsOf(fields))
	end,
	Custom = function(player, eventName, value, fields)
		service():LogCustomEvent(player, eventName, value, fieldsOf(fields))
	end,
}
local adapter = ROBLOX

-- Per server session, dropped on leave
local stepped = setmetatable({}, { __mode = "k" }) -- player -> { [step] = true }: sent this session
local pending = setmetatable({}, { __mode = "k" }) -- player -> { [key] = { flow, currency, amount, type, sku } }
local panelLog = setmetatable({}, { __mode = "k" }) -- player -> { times = { t, ... }, last = { [panel] = t } }
local clock = os.clock

-- nil puts AnalyticsService back.
function AnalyticsEvents.SetAdapter(fake)
	adapter = fake or ROBLOX
end

-- Tests: a fake clock for the panel limit; nil puts os.clock back.
function AnalyticsEvents.SetClock(fn)
	clock = fn or os.clock
end

function AnalyticsEvents.ResetSession()
	table.clear(stepped)
	table.clear(pending)
	table.clear(panelLog)
end

-- A real Player, or a test's stand-in Folder with a UserId attribute (ServerTest/AcceptanceSupport.player).
local function isPlayer(player)
	if typeof(player) ~= "Instance" then
		return false
	end
	return player:IsA("Player") or type(player:GetAttribute("UserId")) == "number"
end

-- Never throws, never yields the caller: the adapter runs on its own thread, inside pcall.
local function send(kind, ...)
	local fn = adapter[kind]
	if type(fn) ~= "function" then
		return
	end
	task.spawn(function(...)
		local ok, err = pcall(fn, ...)
		if not ok then
			warn("AnalyticsEvents: " .. kind .. " failed: " .. tostring(err))
		end
	end, ...)
end
local function guarded(fn)
	return function(...)
		local ok, err = pcall(fn, ...)
		if not ok then
			warn("AnalyticsEvents: " .. tostring(err))
		end
	end
end

-- The balance after the change: the shown Money leaderstat or the Gems attribute (the nearest double past 2^53).
local function balance(player, currency)
	if currency == AnalyticsEvents.MONEY then
		local stats = player:FindFirstChild("leaderstats")
		local money = stats and stats:FindFirstChild("Money")
		return money and money.Value or 0
	end
	return player:GetAttribute("Gems") or 0
end

local function amountOk(amount)
	return type(amount) == "number" and amount == amount and amount > 0 and amount < math.huge
end

local function economy(player, flow, currency, amount, transactionType, itemSku, batch)
	if not isPlayer(player) or not amountOk(amount) then
		return
	end
	if currency ~= AnalyticsEvents.MONEY and currency ~= AnalyticsEvents.GEMS then
		return
	end
	if batch then
		local rows = pending[player]
		if not rows then
			rows = {}
			pending[player] = rows
		end
		local key = flow .. "|" .. currency .. "|" .. transactionType .. "|" .. tostring(itemSku)
		local row = rows[key]
		if row then
			row[3] += amount
		else
			rows[key] = { flow, currency, amount, transactionType, itemSku }
		end
		return
	end
	send("Economy", player, flow, currency, amount, balance(player, currency), transactionType, itemSku, nil)
end

-- A gain of `amount` (> 0) of `currency`, after it was paid. `batch`: summed and sent at the next flush.
AnalyticsEvents.Source = guarded(function(player, currency, amount, transactionType, itemSku, batch)
	economy(player, "Source", currency, amount, transactionType, itemSku, batch)
end)

-- A spend of `amount` (> 0) of `currency`, after it was taken.
AnalyticsEvents.Sink = guarded(function(player, currency, amount, transactionType, itemSku, batch)
	economy(player, "Sink", currency, amount, transactionType, itemSku, batch)
end)

-- Sends the player's summed payouts, each with the balance now. Called every FLUSH_SECONDS and on leave.
AnalyticsEvents.Flush = guarded(function(player)
	local rows = pending[player]
	pending[player] = nil
	if not rows or not isPlayer(player) then
		return
	end
	for _, row in rows do
		local flow, currency, amount, transactionType, itemSku = table.unpack(row)
		send("Economy", player, flow, currency, amount, balance(player, currency), transactionType, itemSku, nil)
	end
end)

-- Onboarding step `name` (a STEPS entry), at most once per player per session. The callers send it only when the saved
-- data shows the step is reached for the first time (docs/ANALYTICS_SPEC.md "How first is known").
AnalyticsEvents.Step = guarded(function(player, name)
	local step = STEP_OF[name]
	if not step or not isPlayer(player) then
		return
	end
	local done = stepped[player]
	if not done then
		done = {}
		stepped[player] = done
	end
	if done[step] then
		return
	end
	done[step] = true
	send("Onboarding", player, step, name, nil)
end)

local function custom(player, eventName, field)
	if isPlayer(player) then
		send("Custom", player, eventName, 1, field and { field } or nil)
	end
end

-- Server/BossEventService.Join, after a join went through. `bossId` is a catalog id.
AnalyticsEvents.BossEventEntered = guarded(function(player, bossId)
	custom(player, AnalyticsEvents.BOSS_EVENT_ENTERED, "Boss - " .. tostring(bossId or "BigRaga"))
end)

-- Server/DuelService.Respond, when an accepted duel starts its countdown: once for each of the two players.
AnalyticsEvents.DuelStarted = guarded(function(player, trackNumber)
	custom(player, AnalyticsEvents.DUEL_STARTED, "Track - " .. tostring(math.floor(tonumber(trackNumber) or 0)))
end)

-- Server/RelayService, when a relay run starts: once for each relay player (design doc 4.57, RELAY_SPEC 3).
AnalyticsEvents.RelayStarted = guarded(function(player, players)
	custom(player, AnalyticsEvents.RELAY_STARTED, "Players - " .. tostring(math.floor(tonumber(players) or 0)))
end)

-- Server/RelayService, when a relay run ends: once for each relay player still in it, with the tracks won.
AnalyticsEvents.RelayFinished = guarded(function(player, tracks)
	custom(player, AnalyticsEvents.RELAY_FINISHED, "Tracks - " .. tostring(math.floor(tonumber(tracks) or 0)))
end)

-- Remotes.PanelOpened: a client reports a panel it opened. Display only, so the server only guards it: a loaded player, a
-- known panel name, no repeat of the same panel within PANEL_REPEAT s, at most PANEL_PER_MINUTE a minute.
-- Returns whether it was sent (tests).
function AnalyticsEvents.PanelOpened(player, panel)
	local ok, sent = pcall(function()
		if not isPlayer(player) or player:GetAttribute("DataLoaded") ~= true then
			return false
		end
		if type(panel) ~= "string" or AnalyticsEvents.PANELS[panel] ~= true then
			return false
		end
		local now = clock()
		local log = panelLog[player]
		if not log then
			log = { times = {}, last = {} }
			panelLog[player] = log
		end
		local last = log.last[panel]
		if last and now - last < AnalyticsEvents.PANEL_REPEAT then
			return false
		end
		local recent = {}
		for _, t in log.times do
			if now - t < 60 then
				table.insert(recent, t)
			end
		end
		log.times = recent
		if #recent >= AnalyticsEvents.PANEL_PER_MINUTE then
			return false
		end
		table.insert(recent, now)
		log.last[panel] = now
		custom(player, AnalyticsEvents.PANEL_OPENED, "Panel - " .. panel)
		return true
	end)
	return ok and sent == true
end

-- Hooks the gameplay services call --------------------------------------------------------------------------------------

-- Server/RebirthService.Rebirth, after a rebirth went through: `moneyTaken` is the Money the reset took (the sink).
-- Step 7 is a first rebirth: level 1 by a player who never Ascended (design doc 4.52: an Ascension resets the level to 0,
-- and the Ascension attribute is that saved rank; integration may switch this to RebirthBest).
AnalyticsEvents.Rebirthed = guarded(function(player, newLevel, moneyTaken)
	AnalyticsEvents.Sink(player, AnalyticsEvents.MONEY, moneyTaken, AnalyticsEvents.T.Gameplay, "Rebirth")
	if newLevel == 1 and (tonumber(player:GetAttribute("Ascension")) or 0) == 0 then
		AnalyticsEvents.Step(player, "First Rebirth")
	end
end)

-- Integration hook for the Ascend action (design doc 4.52, Server/AscensionService on feature/alex/asc-server): call it
-- after an Ascension went through, with the new rank and the Money the reset took. Step 8 is rank 1.
AnalyticsEvents.Ascended = guarded(function(player, newRank, moneyTaken)
	AnalyticsEvents.Sink(player, AnalyticsEvents.MONEY, moneyTaken, AnalyticsEvents.T.Gameplay, "Ascension")
	if newRank == 1 then
		AnalyticsEvents.Step(player, "First Ascension")
	end
end)

local started = false
function AnalyticsEvents.Start()
	if started then
		return
	end
	started = true
	local remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
	remotes.Name = "Remotes"
	remotes.Parent = ReplicatedStorage
	local remote = remotes:FindFirstChild(AnalyticsEvents.PANEL_REMOTE) or Instance.new("RemoteEvent")
	remote.Name = AnalyticsEvents.PANEL_REMOTE
	remote.Parent = remotes
	remote.OnServerEvent:Connect(function(player, panel)
		AnalyticsEvents.PanelOpened(player, panel)
	end)
	Players.PlayerRemoving:Connect(function(player)
		AnalyticsEvents.Flush(player)
		stepped[player] = nil
		panelLog[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(AnalyticsEvents.FLUSH_SECONDS)
			for player in pending do
				AnalyticsEvents.Flush(player)
			end
		end
	end)
end

return AnalyticsEvents
