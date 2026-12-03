--!nonstrict
-- BRIEF: the 2026-11-29 lifecycle and concurrency audits (findings LC-03..LC-10, C-03, C-04, C-08, C-09). Written RED FIRST by
-- test-writer: every scenario asserts what the rules require (a failing step is isolated, the server keeps going, a player is
-- never left frozen or invisible, per-player state is released), not what the code does today. Rules: design doc 4.2 and 4.3
-- (runs, StartPad, team), 4.25 (build after join), 4.37 (boss event), docs/TEAM_AND_STAMINA_SPEC.md ("slot 1 on foot"),
-- docs/BOSS_EVENT_SPEC.md. Never loosen a check to make it pass.
-- Seams the fixes add (each scenario's first check is that its seam exists, so it is red for that reason until it lands):
--   PlayerData.Joining(player, userId?): the PlayerAdded body (load guard, then the load; userId for fake players).
--   PlayerData.Leaving(player, userId?): the PlayerRemoving body (leave hooks, then the release save).
--   PlayerData.Tracked(): how many players the load guard holds.
--   RunnerService.Tracked(player): true while any RunnerService per-player table holds the player.
--   TrackBuild.BuildLate(remaining, buildOne, playerTracks?): Main.server's late-track loop; buildOne(number) builds one.
--   Server/Boot.Run(steps): runs { Name, Required, Fn } in order, each isolated; returns { Failed = { names } }.
--   ShopService.Forget(player): what the 60 s PlayerRemoving timer does to the player's shop state.
-- Offline: lune run tools/lune/server_scenarios 1 LifecycleAuditTests.<name>:make. Scenarios that need an avatar
-- (helpers.newFakeCharacter) or the session's real Player report <name>_needs_studio offline.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local H = require(script.Parent.AcceptanceSupport)
local Server = script.Parent.Parent
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Tests = {}

local UID = 990429000

local function waitFor(seconds, done)
	local deadline = os.clock() + seconds
	while not done() and os.clock() < deadline do
		task.wait() -- not Heartbeat:Wait(): the offline mock never fires Heartbeat
	end
	return done() == true
end

-- A copy of PlayerData of its own, so SetStore never redirects a live player's saves.
local function dataClone(cleanup, name)
	local module = Server.PlayerData:Clone()
	module.Name, module.Parent = "ServerTestLifecycle" .. name, Server
	table.insert(cleanup, module)
	return require(module)
end

local function cleanupAll(cleanup)
	for i = #cleanup, 1, -1 do
		pcall(function()
			local item = cleanup[i]
			if type(item) == "function" then
				item()
			else
				item:Destroy()
			end
		end)
	end
end

function Tests.make(helpers)
	helpers = helpers or {}
	local out = {}

	-- LC-03 (C-07 same site): the load guard of PlayerData.Start keeps every Player that ever joined.
	function out.player_tables_released_on_leave()
		local r, flag = H.report("player_tables_released_on_leave")
		local cleanup = {}
		local ok, err = pcall(function()
			local data = dataClone(cleanup, "Tracked")
			local api = type(data.Joining) == "function"
				and type(data.Leaving) == "function"
				and type(data.Tracked) == "function"
			flag("tracked_api_exists", api == true)
			if not api then
				return
			end
			data.SetStore(H.store())
			local before = data.Tracked()
			UID += 1
			local p = H.player(cleanup, UID)
			data.Joining(p, UID)
			flag("tracked_counts_joiner", data.Tracked() == before + 1, data.Tracked(), before + 1)
			waitFor(2, function()
				return p:GetAttribute("DataLoaded") == true or p:GetAttribute("DataFailed") == true
			end)
			p.Parent = nil
			data.Leaving(p, UID)
			flag("tracked_released_after_leave", data.Tracked() == before, data.Tracked(), before)
		end)
		flag("player_tables_released_no_error", ok, ok and 1 or tostring(err))
		cleanupAll(cleanup)
		return r
	end

	-- C-08 (LC-03's second site): SetAutoRace(player, false) after forget writes generation[player] again.
	function out.runner_state_stays_forgotten()
		local r, flag = H.report("runner_state_stays_forgotten")
		local RunnerService = H.module(Server, "RunnerService")
		local api = RunnerService ~= nil and type(RunnerService.Tracked) == "function"
		flag("runner_tracked_api_exists", api == true)
		if not api then
			return r
		end
		local cleanup = {}
		local ok, err = pcall(function()
			UID += 1
			local p = H.player(cleanup, UID)
			-- A player RunnerService no longer knows (forget ran: the boss leave hook and DuelService.finish come after it)
			p.Parent = nil
			flag("runner_fixture_unknown", RunnerService.Tracked(p) == false, RunnerService.Tracked(p), false)
			RunnerService.SetAutoRace(p, false) -- BossEventService.Hooks.Depart / DuelService.finish
			flag(
				"runner_off_after_forget_not_tracked",
				RunnerService.Tracked(p) == false,
				RunnerService.Tracked(p),
				false
			)
		end)
		flag("runner_state_forgotten_no_error", ok, ok and 1 or tostring(err))
		cleanupAll(cleanup)
		return r
	end

	-- LC-04: an error in one service's Apply leaves the player neither loaded nor failed, with the lock held.
	function out.load_apply_error_fails_cleanly()
		local r, flag = H.report("load_apply_error_fails_cleanly")
		local cleanup = {}
		local Relic = require(Server.RelicService)
		local realApply = Relic.Apply
		local ok, err = pcall(function()
			local data = dataClone(cleanup, "ApplyError")
			UID += 1
			local uid = UID
			local key = data.KeyFor(uid)
			local store = H.store({ [key] = { Money = 5, Version = 19 } })
			data.SetStore(store)
			local p = H.player(cleanup, uid)
			Relic.Apply = function(player, saved)
				if player == p then
					error("test: RelicService.Apply fails for this player")
				end
				return realApply(player, saved)
			end
			local okLoad, loaded = pcall(data.Load, p, uid)
			Relic.Apply = realApply
			flag("apply_error_load_returns", okLoad == true, okLoad and 1 or tostring(loaded))
			flag("apply_error_load_false", okLoad == true and loaded == false, tostring(loaded), false)
			flag("apply_error_data_failed", p:GetAttribute("DataFailed") == true, p:GetAttribute("DataFailed"), true)
			flag("apply_error_not_loaded", p:GetAttribute("DataLoaded") == nil, p:GetAttribute("DataLoaded"), "nil")
			local record = store.data[key]
			local lock = type(record) == "table" and record.Lock or nil
			flag("apply_error_lock_handed_back", lock == nil, lock and tostring(lock.Id) or "nil", "nil")
		end)
		Relic.Apply = realApply
		flag("load_apply_error_no_error", ok, ok and 1 or tostring(err))
		cleanupAll(cleanup)
		return r
	end

	-- LC-05: a throw building one late track stops the loop; that track and every later one stay pending forever. Owner ruling
	-- (design doc 4.25, 2026-11-29): a failed build is retried once; a second failure is logged and marks the track failed (never
	-- built); later tracks still build; a run held for it ends as a normal finish at the last built track (nothing extra paid,
	-- the player on foot) and no run ever moves onto it.
	function out.late_track_error_releases_hold()
		local r, flag = H.report("late_track_error_releases_hold")
		local TrackBuild = require(Server.TrackBuild)
		local api = type(TrackBuild.BuildLate) == "function" and type(TrackBuild.IsFailed) == "function"
		flag("build_late_api_exists", api == true)
		if not api then
			return r
		end
		local BAD, GOOD = 906, 907 -- numbers no real route uses
		-- The error log: LogService in Studio (offline the mock has no MessageOut, so that check runs in Studio only)
		local logService = game:GetService("LogService")
		local okSignal, messageOut = pcall(function()
			return logService.MessageOut
		end)
		local logged, logConn = false, nil
		if okSignal and messageOut and typeof(messageOut) == "RBXScriptSignal" then
			logConn = messageOut:Connect(function(message)
				if string.find(tostring(message), tostring(BAD), 1, true) then
					logged = true
				end
			end)
		end
		local ok, err = pcall(function()
			TrackBuild.SetPending(BAD, true)
			TrackBuild.SetPending(GOOD, true)
			local built, attempts = {}, 0
			local okRun, runErr = pcall(TrackBuild.BuildLate, { BAD, GOOD }, function(number)
				if number == BAD then
					attempts += 1
					error("test: track " .. BAD .. " fails to build")
				end
				built[number] = true
			end)
			flag("build_late_returns", okRun == true, okRun and 1 or tostring(runErr))
			flag("build_late_failed_track_retried_once", attempts == 2, attempts, 2)
			flag(
				"build_late_failed_track_never_built",
				TrackBuild.IsBuilt(BAD) == false,
				TrackBuild.IsBuilt(BAD),
				false
			)
			flag("build_late_failed_track_marked", TrackBuild.IsFailed(BAD) == true, TrackBuild.IsFailed(BAD), true)
			flag("build_late_later_track_built", built[GOOD] == true)
			flag("build_late_later_track_released", TrackBuild.IsBuilt(GOOD) == true, TrackBuild.IsBuilt(GOOD), true)
			if logConn then
				waitFor(1, function()
					return logged
				end)
				flag("build_late_error_logged", logged == true)
			end

			-- A run held for the failed track (Studio: the run steps on PreSimulation, which the offline mock never fires)
			if type(helpers.newFakeCharacter) ~= "function" then
				return
			end
			local race = require(Server.RaceService)
			local Money = require(Server.MoneyService)
			local PlayerData = require(Server.PlayerData)
			local gacha = require(Server.GachaService)
			local factory = require(Shared.RunnerFactory)
			local catalog = require(Shared.CharacterCatalog)
			local live = race.GetRoute()
			local routeOk = type(live) == "table" and type(live.Tracks) == "table" and #live.Tracks >= 1
			flag("held_fixture_live_route", routeOk)
			if not routeOk then
				return
			end
			local route = table.clone(live)
			route.Tracks = table.clone(live.Tracks)
			route.Tracks[1] = table.clone(live.Tracks[1])
			route.Tracks[1].Number = BAD -- the run's first track is the one that failed
			local cleanup = {}
			UID += 1
			local p = H.player(cleanup, UID)
			Money.Setup(p)
			PlayerData.Setup(p)
			gacha.Setup(p)
			local runner = factory.build(catalog.STARTER_ID)
			runner.Name = "ServerTestLifecycleFailedTrack"
			runner.Parent = Workspace
			table.insert(cleanup, runner)
			local money0 = Money.Setup(p).Value
			local events = {}
			local okNew, run = pcall(race.NewRun, runner, route, p, {
				Loop = true,
				Npc = true,
				OnRunEvent = function(ev)
					table.insert(events, ev)
				end,
			})
			flag("held_fixture_run", okNew == true and type(run) == "table", okNew and 1 or tostring(run))
			if not (okNew and type(run) == "table") then
				cleanupAll(cleanup)
				return
			end
			local start = runner:GetPivot().Position
			local ended = waitFor(2, function()
				return run.Finished == true
			end)
			flag("held_run_ends_as_finish", ended)
			local told = false
			for _, ev in events do
				told = told or (ev.Kind == "TrackFailed" and ev.Track == BAD)
			end
			flag("held_run_owner_told", told)
			flag("held_run_nothing_paid", Money.Setup(p).Value == money0, Money.Setup(p).Value, money0)
			flag("held_run_hold_released", runner:GetAttribute("RunHold") == nil, runner:GetAttribute("RunHold"), "nil")
			task.wait(0.3)
			local moved = (runner:GetPivot().Position - start).Magnitude
			flag("held_run_never_moves_on", moved < 1, moved, "< 1")
			pcall(run.Destroy, run)
			cleanupAll(cleanup)
		end)
		if logConn then
			logConn:Disconnect()
		end
		TrackBuild.SetPending(BAD, nil)
		TrackBuild.SetPending(GOOD, nil)
		flag("late_track_error_no_error", ok, ok and 1 or tostring(err))
		return r
	end

	-- LC-06: server start-up is one thread; one failed step leaves PlayerData or ShopService never started.
	function out.boot_isolates_failed_step()
		local r, flag = H.report("boot_isolates_failed_step")
		local Boot = H.module(Server, "Boot")
		local api = Boot ~= nil and type(Boot.Run) == "function"
		flag("boot_api_exists", api == true)
		if not api then
			return r
		end
		local ran = {}
		local function mark(name)
			return function()
				table.insert(ran, name)
			end
		end
		local okRun, report = pcall(Boot.Run, {
			{
				Name = "A",
				Required = false,
				Fn = function()
					error("test: start-up step A fails")
				end,
			},
			{ Name = "PlayerData", Required = true, Fn = mark("PlayerData") },
			{ Name = "Shop", Required = true, Fn = mark("Shop") },
		})
		flag("boot_run_returns", okRun == true, okRun and 1 or tostring(report))
		flag(
			"boot_later_steps_ran",
			ran[1] == "PlayerData" and ran[2] == "Shop" and #ran == 2,
			table.concat(ran, ","),
			"PlayerData,Shop"
		)
		local failed = okRun and type(report) == "table" and type(report.Failed) == "table" and report.Failed or {}
		flag("boot_reports_failed_step", #failed == 1 and failed[1] == "A", table.concat(failed, ","), "A")
		return r
	end

	-- LC-07: one member's error in the boss tick stops the event for everyone; it never ends and BossEvent stays on.
	function out.boss_tick_isolates_member_error()
		local r, flag = H.report("boss_tick_isolates_member_error")
		local S = H.module(Server, "BossEventService")
		local Cfg = H.module(Shared, "BossEventConfig")
		local BossCatalog = H.module(Shared, "BossCatalog")
		local api = S ~= nil and Cfg ~= nil and BossCatalog ~= nil and type(S.Hooks) == "table"
		flag("boss_fixture_modules", api == true)
		if not api then
			return r
		end
		local gacha = require(Server.GachaService)
		local sidekick = require(Server.SidekickService)
		local catalog = require(Shared.CharacterCatalog)
		local cleanup = {}
		local oldHooks = table.clone(S.Hooks)
		local T0 = 2000000
		local clock = T0
		local ok, err = pcall(function()
			local data = dataClone(cleanup, "Boss")
			data.SetStore(H.store())
			local char
			for _, spec in catalog.All() do
				if spec.Rollable and spec.Id ~= catalog.STARTER_ID then
					char = spec.Id
					break
				end
			end
			local function fighter()
				UID += 1
				local p = H.player(cleanup, UID)
				data.Load(p, UID)
				gacha.Grant(p, char)
				local _, entry = sidekick.Grant(p, "side_knight")
				sidekick.Equip(p, char, entry)
				return p
			end
			S.SetClock(function()
				return clock
			end)
			S.Reset(T0)
			local runs = {}
			S.Hooks.DamageMulti = function()
				return 1
			end
			S.Hooks.Arrive = function() end
			S.Hooks.Depart = function() end
			S.Hooks.Chat = function() end
			S.Hooks.MoveChat = function() end
			S.Hooks.BossHits = function() end
			S.Hooks.PayStage = function()
				return true
			end
			S.Hooks.RewardPopup = function() end
			local a, b = fighter(), fighter()
			S.Hooks.StartRun = function(p, team)
				local line = {}
				for slot in team do
					table.insert(line, slot)
				end
				local run = { TargetSpeed = 0, Slot = 1, Line = line, Stamina = table.create(3, 100), Team = team }
				function run:Destroy() end
				function run:ReviveAt() end
				if p == a then
					-- Member A's run fails whenever the event reads it: a fault in one member's state
					setmetatable(run, {
						__index = function(_, k)
							if k == "Waiting" then
								error("test: member A's run fails")
							end
							return nil
						end,
					})
				else
					run.Waiting = false
				end
				runs[p] = run
				return run
			end
			flag("boss_fixture_start", S.Start("Test", BossCatalog.Default) == true)
			flag("boss_fixture_join_a", S.Join(a) == true)
			flag("boss_fixture_join_b", S.Join(b) == true)
			local raised = 0
			local endsAt = T0 + Cfg.TotalSeconds
			local bHit = false
			while clock < endsAt + 1 do
				clock += 0.25
				if not pcall(S.Advance, clock) then
					raised += 1
				end
				bHit = bHit or S.DamageOf(b) > 0
				if S.State().Phase == "Idle" then
					break
				end
			end
			flag("boss_fixture_runs_started", runs[a] ~= nil and runs[b] ~= nil)
			flag("boss_advance_never_raises", raised == 0, raised, 0)
			flag("boss_other_member_keeps_hitting", bHit)
			flag("boss_event_ends", S.State().Phase == "Idle", S.State().Phase, "Idle")
			flag("boss_other_member_released", b:GetAttribute("BossEvent") == nil, b:GetAttribute("BossEvent"), "nil")
			flag("boss_failing_member_released", a:GetAttribute("BossEvent") == nil, a:GetAttribute("BossEvent"), "nil")
		end)
		flag("boss_tick_isolation_no_error", ok, ok and 1 or tostring(err))
		pcall(function()
			for name, fn in oldHooks do
				S.Hooks[name] = fn
			end
			S.SetClock(nil)
			S.Reset(workspace:GetServerTimeNow())
		end)
		cleanupAll(cleanup)
		return r
	end

	-- LC-08: a throw in RollTick ends that player's auto-roll thread for the session.
	function out.auto_roll_survives_roll_error()
		local r, flag = H.report("auto_roll_survives_roll_error")
		local gacha = require(Server.GachaService)
		local catalog = require(Shared.CharacterCatalog)
		local oldInterval, oldRollTick, oldWaitAfter = gacha.RollInterval, gacha.RollTick, gacha.WaitAfter
		local cleanup = {}
		local handle
		local ok, err = pcall(function()
			UID += 1
			local p = H.player(cleanup, UID)
			gacha.Setup(p)
			p:SetAttribute("AutoRoll", true)
			p:SetAttribute("NeedsStarter", false)
			local calls = 0
			gacha.RollInterval = function(who)
				return who == p and 0.02 or oldInterval(who)
			end
			gacha.WaitAfter = function(id, emphasized, who)
				return who == p and 0.02 or oldWaitAfter(id, emphasized, who)
			end
			gacha.RollTick = function(who, ...)
				if who == p then
					calls += 1
					if calls == 1 then
						error("test: the first roll fails")
					end
					return { Id = catalog.STARTER_ID, Emphasized = false }
				end
				return oldRollTick(who, ...)
			end
			handle = gacha.StartAutoRoll(p)
			flag(
				"auto_roll_rolls_after_error",
				waitFor(1, function()
					return handle.Rolls >= 1
				end),
				handle.Rolls,
				">= 1"
			)
		end)
		if handle then
			handle:Stop()
		end
		gacha.RollInterval, gacha.RollTick, gacha.WaitAfter = oldInterval, oldRollTick, oldWaitAfter
		flag("auto_roll_error_no_error", ok, ok and 1 or tostring(err))
		cleanupAll(cleanup)
		return r
	end

	-- LC-09 / C-10: the shop state is dropped on a timer after leave; a leave save that snapshots later writes no codes.
	function out.shop_state_kept_until_leave_save()
		local r, flag = H.report("shop_state_kept_until_leave_save")
		local Shop = require(Server.ShopService)
		local api = type(Shop.Forget) == "function"
		flag("forget_api_exists", api == true)
		if not api then
			return r
		end
		local WorldSave = require(Shared.WorldSave)
		local WorldConfig = require(Shared.WorldConfig)
		local CODE = "SERVERTESTLIFECYCLE"
		local cleanup = {}
		local gate = false
		local ok, err = pcall(function()
			local data = dataClone(cleanup, "Shop")
			UID += 1
			local uid = UID
			local key = data.KeyFor(uid)
			local store =
				H.store({ [key] = WorldSave.Fold({ Money = 5, Version = 19, Codes = { CODE } }, nil, WorldConfig.Id) })
			local inner = store.UpdateAsync
			function store:UpdateAsync(k, transform)
				while gate do
					task.wait()
				end
				return inner(self, k, transform)
			end
			data.SetStore(store)
			local p = H.player(cleanup, uid)
			flag("shop_fixture_loaded", data.Load(p, uid) == true)
			flag("shop_fixture_code_applied", table.find(Shop.Snapshot(p).Codes, CODE) ~= nil)
			local before = store.updates
			gate = true
			task.spawn(data.Save, p, uid) -- an autosave in flight: the leave save queues behind it
			local released = false
			task.spawn(function()
				data.Save(p, uid, true)
				released = true
			end)
			p.Parent = nil -- left
			Shop.Forget(p) -- the drop after leave, while the leave save has not read the state yet
			gate = false
			flag(
				"shop_fixture_leave_save_done",
				waitFor(3, function()
					return released
				end)
			)
			flag("shop_fixture_both_saves", store.updates >= before + 2, store.updates - before, 2)
			local saved = WorldSave.View(store.data[key] or {}, WorldConfig.Id)
			local codes = type(saved) == "table" and saved.Codes or {}
			flag(
				"shop_codes_survive_leave_save",
				type(codes) == "table" and table.find(codes, CODE) ~= nil,
				type(codes) == "table" and table.concat(codes, ",") or tostring(codes),
				CODE
			)
		end)
		gate = false
		flag("shop_state_kept_no_error", ok, ok and 1 or tostring(err))
		cleanupAll(cleanup)
		return r
	end

	-- LC-10: a start that fails after the avatar is hidden leaves it invisible, WalkSpeed 0 and AutoRacing on.
	function out.failed_start_puts_avatar_back()
		local r, flag = H.report("failed_start_puts_avatar_back")
		if type(helpers.newFakeCharacter) ~= "function" then
			flag("failed_start_needs_studio", false, "no newFakeCharacter offline", "Studio")
			return r
		end
		local RunnerService = require(Server.RunnerService)
		local RaceService = require(Server.RaceService)
		local Money = require(Server.MoneyService)
		local PlayerData = require(Server.PlayerData)
		local realAttach = RaceService.Attach
		local walkCF = RunnerService.WalkSpawnCFrame()
		local release = helpers.clearSpawnOfRealPlayers and helpers.clearSpawnOfRealPlayers(walkCF.Position)
			or function() end
		local cleanup = {}
		UID += 1
		local p = H.player(cleanup, UID)
		local character, humanoid = helpers.newFakeCharacter(CFrame.new(walkCF.Position + Vector3.new(0, 3, 0)))
		table.insert(cleanup, character)
		local ok, err = pcall(function()
			Money.Setup(p)
			PlayerData.Setup(p)
			RunnerService.OnCharacter(p, character)
			local torso = character:FindFirstChild("Torso")
			local seen = torso.Transparency
			flag("failed_start_fixture_on_foot", humanoid.WalkSpeed > 0, humanoid.WalkSpeed, "> 0")
			RaceService.Attach = function(player, ...)
				if player == p then
					error("test: RaceService.Attach fails")
				end
				return realAttach(player, ...)
			end
			pcall(RunnerService.SetAutoRace, p, true)
			RaceService.Attach = realAttach
			flag(
				"failed_start_not_racing",
				RunnerService.IsAutoRacing(p) == false,
				RunnerService.IsAutoRacing(p),
				false
			)
			flag("failed_start_attr_off", p:GetAttribute("AutoRacing") == false, p:GetAttribute("AutoRacing"), false)
			flag("failed_start_can_walk", humanoid.WalkSpeed > 0, humanoid.WalkSpeed, "> 0")
			flag("failed_start_visible", torso.Transparency == seen, torso.Transparency, seen)
			flag("failed_start_no_runner_left", RunnerService.GetRunner(p) == nil)
		end)
		RaceService.Attach = realAttach
		flag("failed_start_no_error", ok, ok and 1 or tostring(err))
		pcall(RunnerService.SetAutoRace, p, false)
		task.wait(0.1)
		cleanupAll(cleanup)
		release()
		return r
	end

	-- C-03: the StartPad starts a run before the save has loaded (the SetAutoRace remote refuses that).
	function out.pad_start_waits_for_load()
		local r, flag = H.report("pad_start_waits_for_load")
		if type(helpers.newFakeCharacter) ~= "function" then
			flag("pad_load_needs_studio", false, "no newFakeCharacter offline", "Studio")
			return r
		end
		local RunnerService = require(Server.RunnerService)
		local SpawnArea = require(Shared.SpawnArea)
		local Money = require(Server.MoneyService)
		local oldCooldown = SpawnArea.START_COOLDOWN
		local walkCF = RunnerService.WalkSpawnCFrame()
		local release = helpers.clearSpawnOfRealPlayers and helpers.clearSpawnOfRealPlayers(walkCF.Position)
			or function() end
		local cleanup = {}
		UID += 1
		local p = H.player(cleanup, UID) -- no DataLoaded, no DataFailed: the load is still running
		local character = helpers.newFakeCharacter(CFrame.new(walkCF.Position + Vector3.new(0, 3, 0)))
		table.insert(cleanup, character)
		local ok, err = pcall(function()
			Money.Setup(p)
			RunnerService.OnCharacter(p, character)
			SpawnArea.START_COOLDOWN = 0 -- so only the load gate can refuse a touch
			local leg = character:FindFirstChild("Left Leg")
			local early = RunnerService.PadTouched(p, leg)
			flag("pad_refused_while_loading", early ~= true and RunnerService.IsAutoRacing(p) == false, early, false)
			if RunnerService.IsAutoRacing(p) then
				RunnerService.SetAutoRace(p, false)
			end
			p:SetAttribute("DataLoaded", true)
			flag("pad_starts_once_loaded", RunnerService.PadTouched(p, leg) == true)
		end)
		SpawnArea.START_COOLDOWN = oldCooldown
		flag("pad_load_no_error", ok, ok and 1 or tostring(err))
		pcall(RunnerService.SetAutoRace, p, false)
		task.wait(0.1)
		cleanupAll(cleanup)
		release()
		return r
	end

	-- C-04: after a stamina run that ended on slot 2, EquippedCharacter stays slot 2's character on foot (spec: slot 1 on foot).
	function out.run_end_restores_slot1()
		local r, flag = H.report("run_end_restores_slot1")
		if type(helpers.newFakeCharacter) ~= "function" then
			flag("slot1_needs_studio", false, "no PreSimulation offline", "Studio")
			return r
		end
		local race = require(Server.RaceService)
		local gacha = require(Server.GachaService)
		local Money = require(Server.MoneyService)
		local PlayerData = require(Server.PlayerData)
		local factory = require(Shared.RunnerFactory)
		local catalog = require(Shared.CharacterCatalog)
		local cleanup = {}
		local run
		local ok, err = pcall(function()
			local route = race.GetRoute()
			flag("slot1_live_route", type(route) == "table" and type(route.Tracks) == "table" and #route.Tracks >= 1)
			local ids = {}
			for _, spec in catalog.Rollable() do
				if #ids < 2 and spec.Id ~= catalog.STARTER_ID then
					table.insert(ids, spec.Id)
				end
			end
			local A, B = ids[1], ids[2]
			UID += 1
			local p = H.player(cleanup, UID)
			Money.Setup(p)
			PlayerData.Setup(p)
			gacha.Setup(p)
			gacha.Grant(p, A)
			gacha.Grant(p, B)
			flag("slot1_fixture_team", gacha.SetTeam(p, { A, B }) == true)
			p:SetAttribute("EquippedCharacter", A)
			local runner = factory.build(A)
			runner.Name = "ServerTestLifecycleSlot1"
			runner.Parent = Workspace
			table.insert(cleanup, runner)
			run = race.NewRun(runner, route, p, { Loop = true, Npc = true, StaminaSeconds = { 0.2, 60 } })
			flag(
				"slot1_fixture_swapped_to_2",
				waitFor(6, function()
					return p:GetAttribute("RunSlot") == 2
				end),
				p:GetAttribute("RunSlot"),
				2
			)
			run:Destroy()
			run = nil
			flag(
				"slot1_equipped_after_run",
				p:GetAttribute("EquippedCharacter") == A,
				p:GetAttribute("EquippedCharacter"),
				A
			)
		end)
		if run then
			pcall(run.Destroy, run)
		end
		flag("slot1_no_error", ok, ok and 1 or tostring(err))
		cleanupAll(cleanup)
		return r
	end

	-- C-09: a stopped run's 2 s showdown timer clears the next run's ShowdownActive early (display, design doc 4.28).
	function out.showdown_survives_previous_run()
		local r, flag = H.report("showdown_survives_previous_run")
		local player = Players:GetPlayers()[1]
		if not (player and player:IsA("Player")) or type(helpers.newFakeCharacter) ~= "function" then
			flag("showdown_needs_studio_player", false, "no real Player in this session", "Studio")
			return r
		end
		local RunnerService = require(Server.RunnerService)
		local ok, err = pcall(function()
			if RunnerService.IsAutoRacing(player) then
				RunnerService.SetAutoRace(player, false)
				task.wait(2.5) -- any earlier showdown timer has run out
			end
			local t0 = os.clock()
			RunnerService.SetAutoRace(player, true)
			flag(
				"showdown_fixture_first_run",
				waitFor(0.3, function()
					return player:GetAttribute("ShowdownActive") == true
				end)
			)
			task.wait(0.8)
			RunnerService.SetAutoRace(player, false)
			task.wait(0.8)
			RunnerService.SetAutoRace(player, true)
			flag(
				"showdown_fixture_second_run",
				waitFor(0.3, function()
					return player:GetAttribute("ShowdownActive") == true
				end)
			)
			task.wait(math.max(0, t0 + 2.2 - os.clock()))
			flag(
				"showdown_kept_for_second_run",
				player:GetAttribute("ShowdownActive") == true,
				player:GetAttribute("ShowdownActive"),
				true
			)
		end)
		flag("showdown_no_error", ok, ok and 1 or tostring(err))
		pcall(RunnerService.SetAutoRace, player, false)
		return r
	end

	return out
end

return Tests
