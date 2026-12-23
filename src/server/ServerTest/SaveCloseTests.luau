--!nonstrict
-- BRIEF: the 2026-11-29 saved-data audit (findings D-01 to D-04, D-06 to D-08, D-11), design doc section 3 "Session-locked
-- saves through `UpdateAsync`" (store PlayerStats_v2). Written red first: each check states what the save rules require
-- (no lost save, no stale overwrite, no stuck lock, unknown ids kept), not what the code does today. Never loosen one.
-- Offline only (lune): `lune run tools/lune/server_scenarios <1|2> SaveCloseTests.save_close SaveCloseTests.save_records`.
-- Lune seams (tools/lune/server_scenarios.luau, mock only): shared.LuneMock.closeCallbacks holds every game:BindToClose
-- callback; task.wait and os.clock may be rawset for a moment and rawset back to nil.
-- Fake players are Folders with a UserId property; every store here is in memory, never a real save.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Server = script.Parent.Parent
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Tests = {}
-- selene: allow(global_usage)
local LuneMock = shared.LuneMock -- nil outside lune: these scenarios then report the missing seam

local DATA_VERSION = 22 -- 22: AudioSettings (design doc 4.58)

-- An in-memory store: `onUpdate(n, key)` runs before each UpdateAsync transform (it may raise, as a store error would);
-- the transform gets a copy; nil writes nothing.
local function makeStore(initial)
	local store = { data = H.copy(initial or {}), updates = 0 }
	function store:GetAsync(key)
		return H.copy(self.data[key])
	end
	function store:SetAsync()
		error("saves use UpdateAsync only")
	end
	function store:UpdateAsync(key, transform)
		self.updates += 1
		if self.onUpdate then
			self.onUpdate(self.updates, key)
		end
		local value = transform(H.copy(self.data[key]))
		if value == nil then
			return nil
		end
		self.data[key] = H.copy(value)
		return H.copy(value)
	end
	return store
end

local function newPlayer(cleanup, name, userId)
	local p = Instance.new("Folder")
	p.Name = "ServerTestSave_" .. name
	p.UserId = userId -- PlayerData's leave save reads player.UserId
	p.Parent = Workspace
	table.insert(cleanup, p)
	return p
end

local function setMoney(p, value)
	p.leaderstats.Money.Value = value
end

local function money(p)
	local stats = p:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild("Money")
	return v and v.Value or nil
end

-- PlayerData.Start once per process: its PlayerRemoving handler and BindToClose callback are what the close tests drive.
local started, closeCallback = false, nil
local hookMode = {} -- [player] = function(player): what the shared leave hook does for that test player
local function startPlayerData(PlayerData)
	if started then
		return closeCallback
	end
	started = true
	local list = LuneMock and LuneMock.closeCallbacks
	if not list then
		return nil
	end
	local before = #list
	PlayerData.OnLeaving(function(player)
		local fn = hookMode[player]
		if fn then
			fn(player)
		end
	end)
	PlayerData.Start()
	closeCallback = list[before + 1]
	return closeCallback
end

function Tests.save_close()
	local r, flag = H.report("save_close")
	local PlayerData = H.module(Server, "PlayerData")
	flag("save_close_lune_seam", LuneMock ~= nil and PlayerData ~= nil)
	if not (LuneMock and PlayerData) then
		return r
	end
	local cleanup = {}
	local ok, err = pcall(function()
		local onClose = startPlayerData(PlayerData)
		flag("save_close_bind_to_close_captured", type(onClose) == "function")
		if type(onClose) ~= "function" then
			return
		end

		-- D-01: the only player leaves; a leave hook yields (LeaderboardService's SetAsync) before the release save is
		-- queued; the empty server closes at once. The close callback must not return before that player's save landed.
		local store = makeStore({ [PlayerData.KeyFor(9201)] = { Version = DATA_VERSION, Money = 100 } })
		PlayerData.SetStore(store)
		local p = newPlayer(cleanup, "LastLeaver", 9201)
		PlayerData.Load(p, 9201)
		setMoney(p, 5000)
		hookMode[p] = function()
			task.wait(0.2)
		end
		Players.PlayerRemoving:Fire(p)
		onClose()
		local rec = store.data[PlayerData.KeyFor(9201)]
		flag(
			"close_waits_for_leave_save_behind_yielding_hook",
			type(rec) == "table" and rec.Money == 5000 and rec.Lock == nil,
			("Money=%s Lock=%s"):format(tostring(rec and rec.Money), type(rec and rec.Lock)),
			"Money=5000 Lock=nil"
		)
		task.wait(0.4) -- let the yielded leave finish before the next store goes in

		-- D-11: on a shutdown the leave hooks run before the player's final save, so what they change is in it.
		local store2 = makeStore({ [PlayerData.KeyFor(9202)] = { Version = DATA_VERSION, Money = 100 } })
		PlayerData.SetStore(store2)
		local p2 = newPlayer(cleanup, "Shutdown", 9202)
		PlayerData.Load(p2, 9202)
		setMoney(p2, 300)
		hookMode[p2] = function(player)
			setMoney(player, 42)
		end
		local getPlayers = Players.GetPlayers
		Players.GetPlayers = function()
			return { p2 }
		end
		local closed = pcall(onClose)
		Players.GetPlayers = getPlayers
		local rec2 = store2.data[PlayerData.KeyFor(9202)]
		flag(
			"shutdown_runs_leave_hooks_before_save",
			closed and type(rec2) == "table" and rec2.Money == 42,
			"Money=" .. tostring(rec2 and rec2.Money),
			"Money=42"
		)
		Players.PlayerRemoving:Fire(p2) -- the engine's kick after the close callback
		task.wait(0.1)
	end)
	PlayerData.SetStore(nil)
	for _, p in cleanup do
		hookMode[p] = nil
		p:Destroy()
	end
	flag("save_close_no_error", ok, ok and 1 or tostring(err))
	return r
end

function Tests.save_records()
	local r, flag = H.report("save_records")
	local PlayerData = H.module(Server, "PlayerData")
	local WorldSave, WORLD = H.module(Shared, "WorldSave"), require(Shared.WorldConfig).Id
	flag("save_records_api", PlayerData ~= nil and WorldSave ~= nil)
	if not (PlayerData and WorldSave) then
		return r
	end
	local function seeded(record)
		return WorldSave.Fold(record, nil, WORLD)
	end
	local cleanup = {}
	local lockWaitBefore = PlayerData.LOCK_WAIT
	local ok, err = pcall(function()
		-- D-02: Potion, Market and race-time ids this build does not know survive a load and a save.
		local s2 = makeStore({
			Player_9101 = seeded({
				Version = DATA_VERSION,
				Rolls = 1,
				Boosts = { LuckIII = 2, FutureIX = 3 },
				OwnedAuras = { "azure_aura", "future_aura" },
				OwnedTrails = { "rainbow_trail", "future_trail" },
				RaceBestTimes = { ["99"] = 12.5 },
			}),
		})
		PlayerData.SetStore(s2)
		local p2 = newPlayer(cleanup, "UnknownIds", 9101)
		PlayerData.Load(p2, 9101)
		PlayerData.Save(p2, 9101, true)
		local rec = s2.data.Player_9101
		local view = type(rec) == "table" and WorldSave.View(rec, WORLD) or {}
		-- control: the known ids of the same tables are written back, so a red below is about the unknown ones
		flag(
			"unknown_ids_fixture_known_ids_saved",
			type(view.Boosts) == "table"
				and view.Boosts.LuckIII == 2
				and type(view.OwnedAuras) == "table"
				and table.find(view.OwnedAuras, "azure_aura") ~= nil
				and type(view.OwnedTrails) == "table"
				and table.find(view.OwnedTrails, "rainbow_trail") ~= nil
		)
		local boostKept = type(view.Boosts) == "table" and view.Boosts.FutureIX == 3
		local auraKept = type(view.OwnedAuras) == "table" and table.find(view.OwnedAuras, "future_aura") ~= nil
		local trailKept = type(view.OwnedTrails) == "table" and table.find(view.OwnedTrails, "future_trail") ~= nil
		local timeKept = type(view.RaceBestTimes) == "table" and view.RaceBestTimes["99"] == 12.5
		flag(
			"unknown_boost_and_market_ids_survive_save",
			boostKept and auraKept and trailKept and timeKept,
			("boost=%s aura=%s trail=%s time=%s"):format(
				tostring(boostKept),
				tostring(auraKept),
				tostring(trailKept),
				tostring(timeKept)
			),
			"all true"
		)

		-- D-03: server A's lock went dead, B loaded, played and released; A's late save must not overwrite B's session.
		local T = 1000000
		PlayerData.SetClock(function()
			return T
		end)
		local s3 = makeStore({ Player_9102 = { Version = DATA_VERSION, Money = 100 } })
		PlayerData.SetStore(s3)
		PlayerData.SetSessionId("ServerA")
		local pA = newPlayer(cleanup, "StaleA", 9102)
		PlayerData.Load(pA, 9102)
		setMoney(pA, 150)
		T += 200
		PlayerData.SetSessionId("ServerB")
		local pB = newPlayer(cleanup, "NewerB", 9102)
		PlayerData.Load(pB, 9102)
		setMoney(pB, 900)
		PlayerData.Save(pB, 9102, true)
		PlayerData.SetSessionId("ServerA")
		local wrote = PlayerData.Save(pA, 9102, true)
		PlayerData.SetSessionId(nil)
		PlayerData.SetClock(nil)
		flag(
			"stale_session_save_refused_after_newer_release",
			wrote ~= true and s3.data.Player_9102.Money == 900,
			("wrote=%s Money=%s"):format(tostring(wrote), tostring(s3.data.Player_9102.Money)),
			"wrote~=true Money=900"
		)

		-- D-04: a rejoin to the same server whose load reaches the store before the old instance's leave save.
		local s4 = makeStore({ Player_9103 = { Version = DATA_VERSION, Money = 100 } })
		PlayerData.SetStore(s4)
		local p1 = newPlayer(cleanup, "RejoinOld", 9103)
		PlayerData.Load(p1, 9103)
		setMoney(p1, 5000)
		local p1b = newPlayer(cleanup, "RejoinNew", 9103)
		s4.onUpdate = function()
			s4.onUpdate = nil
			task.spawn(PlayerData.Load, p1b, 9103)
		end
		PlayerData.Save(p1, 9103, true)
		local deadline = os.clock() + 5
		while not p1b:GetAttribute("DataLoaded") and not p1b:GetAttribute("DataFailed") and os.clock() < deadline do
			task.wait(0.05)
		end
		local rec4 = s4.data.Player_9103
		flag(
			"same_server_rejoin_waits_for_leave_save",
			money(p1b) == 5000 and type(rec4.Lock) == "table",
			("Money=%s Lock=%s"):format(tostring(money(p1b)), type(rec4.Lock)),
			"Money=5000 Lock=table"
		)

		-- D-06: the leave save survives one store error (it is retried).
		local s6 = makeStore({ Player_9104 = { Version = DATA_VERSION, Money = 100 } })
		PlayerData.SetStore(s6)
		local p6 = newPlayer(cleanup, "LeaveRetry", 9104)
		PlayerData.Load(p6, 9104)
		setMoney(p6, 777)
		local n = 0
		s6.onUpdate = function()
			n += 1
			if n == 1 then
				error("store down")
			end
		end
		local saved6 = PlayerData.Save(p6, 9104, true)
		s6.onUpdate = nil
		local rec6 = s6.data.Player_9104
		flag(
			"release_save_retries_after_store_error",
			saved6 == true and rec6.Money == 777 and rec6.Lock == nil,
			("ok=%s Money=%s Lock=%s"):format(tostring(saved6), tostring(rec6.Money), type(rec6.Lock)),
			"ok=true Money=777 Lock=nil"
		)

		-- D-07: a normal save that runs after the player's release save leaves no lock behind.
		local s7 = makeStore({ Player_9105 = { Version = DATA_VERSION, Money = 100 } })
		PlayerData.SetStore(s7)
		local p7 = newPlayer(cleanup, "AfterRelease", 9105)
		PlayerData.Load(p7, 9105)
		PlayerData.Save(p7, 9105, true)
		p7.Parent = nil
		PlayerData.Save(p7, 9105)
		local rec7 = s7.data.Player_9105
		flag("save_after_release_leaves_no_lock", rec7.Lock == nil, type(rec7.Lock), "nil")

		-- D-08: a join that finds a lock held for the whole LOCK_WAIT (120 s) backs off instead of an UpdateAsync every
		-- 2 s. Time is faked: task.wait advances os.clock without waiting.
		local T8 = 2000000
		PlayerData.SetClock(function()
			return T8
		end)
		local s8 = makeStore({
			Player_9106 = { Version = DATA_VERSION, Money = 100, Lock = { Id = "OtherServer", At = T8 } },
		})
		PlayerData.SetStore(s8)
		PlayerData.LOCK_WAIT = 120
		local p8 = newPlayer(cleanup, "LockedJoin", 9106)
		assert(LuneMock, "D-08 fakes time through the lune mock only")
		local virtual, base = 0, os.clock()
		rawset(task, "wait", function(seconds)
			virtual += seconds or 0
			return seconds or 0
		end)
		rawset(os, "clock", function()
			return base + virtual
		end)
		local okLoad, loaded = pcall(PlayerData.Load, p8, 9106)
		rawset(task, "wait", nil)
		rawset(os, "clock", nil)
		PlayerData.LOCK_WAIT = lockWaitBefore
		PlayerData.SetClock(nil)
		flag("locked_load_fixture_refused", okLoad and loaded == false and virtual >= 100, virtual, ">= 100 s waited")
		flag("locked_load_backs_off", s8.updates <= 15, s8.updates, 15)
	end)
	pcall(rawset, task, "wait", nil)
	pcall(rawset, os, "clock", nil)
	PlayerData.LOCK_WAIT = lockWaitBefore
	PlayerData.SetClock(nil)
	PlayerData.SetSessionId(nil)
	PlayerData.SetStore(nil)
	for _, p in cleanup do
		p:Destroy()
	end
	flag("save_records_no_error", ok, ok and 1 or tostring(err))
	return r
end

return Tests
