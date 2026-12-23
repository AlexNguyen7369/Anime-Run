--!nonstrict
-- BRIEF: audit 2026-11-29 T-01 (docs/audit/2026-11-29/tests.md). The remote handlers themselves (the closure each
-- service wires to Remotes.<name>: its loading guard, its cooldown and how it hands client arguments on) were never
-- called by a test; tests call the service functions under them. Here every handler is called the way a client's
-- FireServer / InvokeServer reaches it:
--   (a) a player whose save is still loading (DataLoaded not true, DataFailed not true) with plausible arguments and
--       with junk: nothing a save holds changes (Money, Gems, every service Snapshot, every player attribute) and the
--       handler does not error. Design doc 4.24 / PlayerData: "Before the save loads nothing may change: Load would
--       replace it" (SidekickService.bind, RelicService.Start, GachaService loading()).
--   (b) a loaded player with no Money and no Gems, with junk arguments (nil, a table, NaN, +-inf, -1, 1e308, a
--       10,000-character string, a boolean): no error and nothing a save holds changes. Design rule "Server decides
--       every number" (CLAUDE.md conventions, design doc section 7): client numbers are never trusted.
--   (c) every handler found is in HANDLERS below, and every HANDLERS row is found, so a new remote fails until it has a
--       row here.
-- A handler is read back from its remote: OnServerInvoke, or OnServerEvent's connections. The engine only allows that
-- offline (tools/lune/server_scenarios: lune run tools/lune/server_scenarios <1|2> RemoteGuardTests.remote_guards); in
-- Studio a callback can not be read, so Studio checks only that every row's remote exists.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Server = script.Parent.Parent
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Tests = {}

local UID = 990293000

-- Every client-callable remote with a server handler at commit a1e72285 (audit T-01 list: 29 wiring sites), with the
-- service that wires it. Offline the runner starts only GachaService and SidekickService; the rest are started here.
-- Arguments ignored: the handler reads no client argument, so a loaded player's call may legitimately change state
-- (only the loading-player and no-error checks apply to its junk calls). Each row says why.
Tests.HANDLERS = {
	-- GachaService.Start
	SetAutoSell = "GachaService",
	SellSpares = "GachaService",
	SellSparesMany = "GachaService",
	Awaken = "GachaService",
	AwakenPreview = "GachaService",
	GetRollLuck = "GachaService",
	SetAutoRoll = "GachaService",
	EquipCharacter = "GachaService",
	AllocateStat = "GachaService",
	PickStarter = "GachaService",
	SetTeam = "GachaService",
	TeamQuickPick = "GachaService",
	-- the rest, one per service Start / Init
	SetAutoRace = "RunnerService",
	BuyUpgrade = "UpgradeService",
	MarketPurchase = "MarketService",
	MarketEquip = "MarketService",
	Rebirth = "RebirthService",
	PurchaseBoost = "BoostService",
	UseBoost = "BoostService",
	DailyClaim = "DailyLoginService",
	Duel = "DuelService",
	SetCheckpoint = "CheckpointService",
	QuestClaim = "QuestService",
	RedeemCode = "ShopService",
	BossBuy = "ShopService",
	GemPackBuy = "ShopService",
	BossUseCredit = "ShopService",
	PrepareGift = "GiftService",
	PanelOpened = "AnalyticsEvents", -- design doc 7 "Analytics": display only, a known panel name, rate-limited
	SetAudioSettings = "AudioSettingsService", -- design doc 4.58: (key, value), a known key, cleaned, 4 a second
}
-- Handlers that take no client argument at all: junk can not reach them, and a loaded player's call is a real action.
Tests.ARGS_IGNORED = {
	GetRollLuck = "read only: returns this player's luck (GachaService.Start luckRemote)",
	Rebirth = "RebirthService.Rebirth(player): the price is the server's; the loaded test player has no Money",
	DailyClaim = "Daily.Claim(player): today's reward is the server's (design doc 4.11 daily login)",
	BossUseCredit = "ShopService.UseBossCredit(player): spends a credit the loaded test player does not have",
}
-- Handlers whose second argument is a client count after an id: junk there, after a real id, must be refused.
Tests.COUNT_SECOND = { SellSpares = true }
-- Services whose remotes are bound in a loop (names read at run time, not hard-coded above): every remote the service
-- creates must be found, and each is held to the same checks.
local LOOP_SERVICES = { SidekickService = "Start", RelicService = "Start", BossEventService = "Init" }
local STARTS = {
	RunnerService = "Start",
	UpgradeService = "Start",
	MarketService = "Start",
	RebirthService = "Start",
	BoostService = "Start",
	DailyLoginService = "Start",
	DuelService = "Start",
	CheckpointService = "Start",
	QuestService = "Start",
	ShopService = "Start",
	GiftService = "Start",
	AnalyticsEvents = "Start",
	AudioSettingsService = "Start",
}

local HUGE_TEXT = string.rep("x", 10000)
local function junkValues()
	return {
		{ "nil", nil },
		{ "table", {} },
		{ "nan", 0 / 0 },
		{ "inf", math.huge },
		{ "neg_inf", -math.huge },
		{ "neg", -1 },
		{ "huge", 1e308 },
		{ "long_text", HUGE_TEXT },
		{ "bool", true },
	}
end

function Tests.remote_guards()
	local r, flag = H.report("remote_guards")
	local cleanup = {}
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	flag("remotes_folder", remotes ~= nil)
	if not remotes then
		return r
	end

	-- Offline only: a callback reads back. Studio: "OnServerInvoke is a callback member", so only existence is judged.
	local probe = remotes:FindFirstChild("SetTeam")
	local readable = probe ~= nil and pcall(function()
		return probe.OnServerInvoke
	end)
	if not readable then
		for name in Tests.HANDLERS do
			flag("remote_exists_" .. name, remotes:FindFirstChild(name) ~= nil)
		end
		r.metrics.handler_calls = "not run: Studio can not read a remote callback (run offline)"
		return r
	end

	-- Start what Main starts and the offline runner does not, once each, before reading the remotes.
	local startErrors = {}
	for service, method in STARTS do
		local module = Server:FindFirstChild(service)
		local ok, err = pcall(function()
			local m = require(module)
			if service == "GiftService" then
				m[method](remotes)
			else
				m[method]()
			end
		end)
		if not ok then
			startErrors[service] = tostring(err)
		end
	end
	for service, method in LOOP_SERVICES do
		local ok, err = pcall(function()
			local m = require(Server:FindFirstChild(service))
			if service ~= "SidekickService" then -- the runner started it already
				m[method]()
			end
		end)
		if not ok then
			startErrors[service] = tostring(err)
		end
	end
	-- A Start that stops part way offline (the mock has no MarketplaceService purchase signals) is a mock limit, not a
	-- finding: what counts is that each row's handler is found below.
	for service, err in startErrors do
		r.metrics["start_error_" .. service] = err
	end

	-- What a handler is: OnServerInvoke, or the functions connected to OnServerEvent.
	local function handlersOf(remote)
		if remote:IsA("RemoteFunction") then
			local ok, fn = pcall(function()
				return remote.OnServerInvoke
			end)
			return ok and type(fn) == "function" and { fn } or {}
		elseif remote:IsA("RemoteEvent") then
			local list = {}
			local ok, signal = pcall(function()
				return remote.OnServerEvent
			end)
			for _, connection in ok and type(signal) == "table" and signal.List or {} do
				if type(connection.Fn) == "function" then
					table.insert(list, connection.Fn)
				end
			end
			return list
		end
		return {}
	end
	local found = {}
	for _, remote in remotes:GetChildren() do
		local fns = handlersOf(remote)
		if #fns > 0 then
			found[remote.Name] = fns
		end
	end
	for name in Tests.HANDLERS do
		flag("handler_found_" .. name, found[name] ~= nil)
	end
	local covered, unlisted = 0, {}
	local loopNames = {}
	for name in found do
		if Tests.HANDLERS[name] then
			covered += 1
		else
			-- created by a loop-bound service (Sidekick*, Relic*, Boss*): listed by its prefix family
			local family = string.match(name, "^Sidekick")
				or string.match(name, "^Relic")
				or string.match(name, "^Boss")
			if family then
				loopNames[name] = family
			else
				table.insert(unlisted, name)
			end
		end
	end
	table.sort(unlisted)
	flag("every_remote_has_a_row", #unlisted == 0, #unlisted == 0 and 0 or table.concat(unlisted, ","), 0)
	local loopCount = 0
	for _ in loopNames do
		loopCount += 1
	end
	r.metrics.handlers_found = covered + loopCount
	r.metrics.loop_bound = loopCount
	-- The loop-bound families each bind several remotes (SidekickService.bind, RelicService bind, BossEventService bind).
	for _, family in { "Sidekick", "Relic", "Boss" } do
		local n = 0
		for _, f in loopNames do
			n += f == family and 1 or 0
		end
		flag("loop_family_found_" .. family, n >= 2, n, ">= 2")
	end

	-- Players --------------------------------------------------------------------------------------------------------
	local Catalog = require(Shared.CharacterCatalog)
	local GachaService = require(Server.GachaService)
	local MoneyService = require(Server.MoneyService)
	local owned
	for _, spec in Catalog.Rollable() do
		if spec.Rarity == "Rare" and not owned then
			owned = spec.Id
		end
	end
	local SNAPSHOTS = {
		"GachaService",
		"UpgradeService",
		"MarketService",
		"BoostService",
		"DailyLoginService",
		"QuestService",
		"ShopService",
		"SidekickService",
		"RelicService",
	}
	local function saveState(p)
		local state = {
			Money = MoneyService.Setup(p).Value,
			Gems = p:GetAttribute("Gems"),
			BossCredit = p:GetAttribute("BossCredit"),
			RebirthLevel = p:GetAttribute("RebirthLevel"),
		}
		for _, service in SNAPSHOTS do
			local ok, snap = pcall(function()
				return require(Server:FindFirstChild(service)).Snapshot(p)
			end)
			state[service] = ok and snap or ("error: " .. tostring(snap))
		end
		return state
	end
	local function attributes(p)
		local out = p:GetAttributes()
		out.UserId = nil
		return out
	end
	local function differs(a, b)
		local keys = {}
		for key in a do
			if not H.same(a[key], b[key]) then
				table.insert(keys, tostring(key))
			end
		end
		for key in b do
			if a[key] == nil then
				table.insert(keys, tostring(key))
			end
		end
		table.sort(keys)
		return keys
	end
	local n = 0
	local function newPlayer(loaded)
		n += 1
		local p = H.player(cleanup, UID + n)
		MoneyService.Setup(p)
		GachaService.Setup(p)
		for _, service in { "UpgradeService", "BoostService", "DailyLoginService", "QuestService" } do
			pcall(function()
				require(Server:FindFirstChild(service)).Setup(p)
			end)
		end
		if owned then
			GachaService.Grant(p, owned)
			GachaService.Grant(p, owned) -- one spare: SellSpares(owned, 1) would pay
		end
		if loaded then
			p:SetAttribute("DataLoaded", true)
		else
			-- rich enough that any purchase, rebirth or summon a missing guard let through would show
			MoneyService.Setup(p).Value = 1e29
			p:SetAttribute("Gems", 1e9)
			p:SetAttribute("BossCredit", 3)
		end
		return p
	end

	-- Plausible arguments: what a real client sends, so a missing loading guard is not hidden by a refusal of junk.
	local function firstIds(list, count)
		local out = {}
		for _, row in type(list) == "table" and list or {} do
			if type(row) == "table" and type(row.Id) == "string" then
				table.insert(out, row.Id)
				if #out >= count then
					break
				end
			end
		end
		return out
	end
	local plausible = {
		{},
		{ true },
		{ false },
		{ "Money" },
		{ "Speed" },
		{ 1 },
		{ 2 },
		{ false, 1 },
		{ true, 1 },
		{ "money_1" },
		{ "LuckI" },
		{ "MoneyI" },
	}
	if owned then
		for _, args in { { owned }, { owned, 1 }, { { owned } }, { { owned }, 1 }, { { [owned] = 1 } } } do
			table.insert(plausible, args)
		end
	end
	pcall(function()
		local Market = require(Shared.MarketConfig)
		for _, item in Market.Items do
			if type(item) == "table" and item.Id and item.Kind then
				table.insert(plausible, { item.Kind, item.Id })
				table.insert(plausible, { item.Kind, item.Id, 1 })
				break
			end
		end
	end)
	pcall(function()
		local Monetization = require(Shared.MonetizationConfig)
		for _, id in firstIds(Monetization.GemPacks, 1) do
			table.insert(plausible, { id })
		end
	end)

	-- Calls ----------------------------------------------------------------------------------------------------------
	local loadingBad, loadedBad, errors = {}, {}, {}
	local calls = 0
	local function call(name, fn, loaded, tag, args)
		calls += 1
		local p = newPlayer(loaded)
		local state0, attrs0 = saveState(p), attributes(p)
		local packed = table.pack(table.unpack(args, 1, args.n or #args))
		local ok, err = pcall(function()
			return fn(p, table.unpack(packed, 1, packed.n))
		end)
		if not ok then
			table.insert(errors, ("%s/%s/%s: %s"):format(name, loaded and "loaded" or "loading", tag, tostring(err)))
		end
		local changed = differs(state0, saveState(p))
		if not loaded then
			for _, key in differs(attrs0, attributes(p)) do
				table.insert(changed, "attr:" .. key)
			end
			if #changed > 0 then
				table.insert(loadingBad, ("%s/%s: %s"):format(name, tag, table.concat(changed, "+")))
			end
		elseif #changed > 0 and not Tests.ARGS_IGNORED[name] then
			table.insert(loadedBad, ("%s/%s: %s"):format(name, tag, table.concat(changed, "+")))
		end
		p:Destroy()
	end
	local names = {}
	for name in found do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		for _, fn in found[name] do
			for i, args in plausible do
				call(name, fn, false, "plausible" .. i, args)
			end
			for _, junk in junkValues() do
				for position = 1, 3 do
					local args = { n = position }
					args[position] = junk[2]
					call(name, fn, false, junk[1] .. "@" .. position, args)
					call(name, fn, true, junk[1] .. "@" .. position, args)
					-- junk in the count after a real id (SellSpares(id, count); nil there means "all", a real sale)
					if owned and position == 2 and Tests.COUNT_SECOND[name] and junk[1] ~= "nil" then
						local withId = { n = position, owned }
						withId[position] = junk[2]
						call(name, fn, true, "id+" .. junk[1] .. "@" .. position, withId)
					end
				end
			end
		end
	end
	r.metrics.calls = calls
	local function list(bad)
		table.sort(bad)
		local shown = {}
		for i = 1, math.min(#bad, 12) do
			shown[i] = bad[i]
		end
		return #bad == 0 and 0 or (#bad .. ": " .. table.concat(shown, " | "))
	end
	-- (a) design doc 4.24 / PlayerData.Load: before the save loads, a remote changes nothing
	flag("loading_player_changes_nothing", #loadingBad == 0, list(loadingBad), 0)
	-- (b) junk from a client never changes a loaded player's save and never errors a handler
	flag("junk_args_change_nothing", #loadedBad == 0, list(loadedBad), 0)
	flag("handlers_never_error", #errors == 0, list(errors), 0)
	-- per handler, so a red names the remote
	local perLoading, perLoaded, perError = {}, {}, {}
	for _, line in loadingBad do
		perLoading[string.match(line, "^[^/]+")] = true
	end
	for _, line in loadedBad do
		perLoaded[string.match(line, "^[^/]+")] = true
	end
	for _, line in errors do
		perError[string.match(line, "^[^/]+")] = true
	end
	for _, name in names do
		flag("loading_guard_" .. name, not perLoading[name])
		flag("junk_refused_" .. name, not perLoaded[name])
		flag("no_error_" .. name, not perError[name])
	end

	for _, item in cleanup do
		pcall(item.Destroy, item)
	end
	return r
end

return Tests
