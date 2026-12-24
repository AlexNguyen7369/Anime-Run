--!nonstrict
-- BRIEF: design doc 4.57 Relay runs, docs/RELAY_SPEC.md 1-3 and 6 (owner approved 2026-12-16). The server half:
-- invites only to free friends of the host, the 3-player cap, the lobby and its Closed notices, one leg per player on
-- RaceService.NewRun's relay option (hand-off at the same distance and race clock, so no time is lost), leaving or
-- Stop skips, the last exhausted team or a loss ends the run, every player paid each won track's full pad value and
-- the exhausted share with their own multipliers, checkpoint / BestTrack only for the leg's own player, no
-- RaceBestTimes write, and the busy checks that keep duels and boss events apart from a relay.
-- Runners are the test's own (RelayService.Hooks); the UI half is ui_relay_lobby / ui_relay_run (Studio).
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.relay   (FRAMES=1)
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local H = require(script.Parent.AcceptanceSupport)
local Shared = game:GetService("ReplicatedStorage").Shared
local Server = script.Parent.Parent
local Tests = {}
local UID = 990157000

local function near(a, b, eps)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-6)
end

function Tests.relay()
	local r, flag = H.report("relay")
	local cleanup, runs = {}, {}
	local Relay
	-- every Relay.Hooks entry this test replaces, with its original; put back at the end (Harness patches_restored)
	local hookOld = {}
	local function hook(key, fn)
		local old = H.patch(Relay.Hooks, key, fn)
		if hookOld[key] == nil then
			hookOld[key] = { old }
		end
	end
	local okAll, err = xpcall(function()
		Relay = H.module(Server, "RelayService")
		flag(
			"relay_api",
			Relay ~= nil
				and type(Relay.Invite) == "function"
				and type(Relay.Respond) == "function"
				and type(Relay.Launch) == "function"
				and type(Relay.Leave) == "function"
				and type(Relay.Tick) == "function"
				and type(Relay.PlayerLeft) == "function"
				and type(Relay.OnRemote) == "function"
				and type(Relay.StateOf) == "function"
				and type(Relay.Hooks) == "table"
		)
		if not Relay then
			return
		end
		flag("invite_seconds_15", Relay.INVITE_SECONDS == 15, Relay.INVITE_SECONDS, 15)
		flag("cap_is_3", Relay.MAX_PLAYERS == 3, Relay.MAX_PLAYERS, 3)

		local RaceService, gacha = require(Server.RaceService), require(Server.GachaService)
		local factory, catalog = require(Shared.RunnerFactory), require(Shared.CharacterCatalog)
		local npcConfig, NpcRacer = require(Shared.NpcConfig), require(Shared.NpcRacer)
		local times, money = require(Server.RaceTimeService), require(Server.MoneyService)
		local BigMoney = require(Shared.BigMoney)
		local GemConfig = require(Shared.GemConfig)
		local Squad, Duel = require(Server.SquadService), require(Server.DuelService)
		local Analytics = require(Server.AnalyticsEvents)
		local module = Server.PlayerData:Clone()
		module.Name, module.Parent = "ServerTestRelayData", Server
		table.insert(cleanup, module)
		local data = require(module)
		data.SetStore(H.store())

		-- analytics into a fake adapter
		local custom = {}
		Analytics.SetAdapter({
			Economy = function() end,
			Onboarding = function() end,
			Custom = function(player, name, _, fields)
				table.insert(custom, { player = player, name = name, field = fields and fields[1] })
			end,
		})

		local nextId, byId = UID, {}
		local function newPlayer()
			nextId += 1
			local p = H.player(cleanup, nextId)
			data.Setup(p)
			gacha.Setup(p)
			p:SetAttribute("DataLoaded", true)
			p:SetAttribute("RaceEvent", "Off")
			byId[nextId] = p
			return p
		end
		local function uid(p)
			return p:GetAttribute("UserId")
		end
		local function balance(p)
			return BigMoney.toNumber(money.Balance(p))
		end
		local function gems(p)
			return tonumber(p:GetAttribute("Gems")) or 0
		end

		-- friends: unordered pairs
		local friends = {}
		local function befriend(a, b)
			friends[a] = friends[a] or {}
			friends[b] = friends[b] or {}
			friends[a][b], friends[b][a] = true, true
		end
		Squad.Reset()
		local duringCheck = nil -- runs once inside the next friend check: what may happen while IsFriend yields
		Squad.SetFriendCheck(function(a, b)
			local side = duringCheck
			duringCheck = nil
			if side then
				side()
			end
			return friends[a] ~= nil and friends[a][b] == true
		end)

		-- every message a client would get
		local inbox, raceInbox = {}, {}
		local attrsAtResult = {} -- player -> whether any Relay* attribute was still set when a Result fired
		-- player -> runner whose attributes the Result snapshots (runnerAtResult): a check judges later writes by value,
		-- since under deferred signals (Studio) a write made before the Result in the same step reaches a handler after it
		local snapRunner, runnerAtResult = {}, {}
		Relay.SetNotify(function(p, msg)
			inbox[p] = inbox[p] or {}
			table.insert(inbox[p], msg)
			if msg.Kind == "Result" then
				local set = false
				for _, name in { "RelayState", "RelayHost", "RelayLeg", "RelayLegs", "RelayActive" } do
					set = set or p:GetAttribute(name) ~= nil
				end
				attrsAtResult[p] = set
				local runner = snapRunner[p]
				if runner and runnerAtResult[p] == nil then
					runnerAtResult[p] = runner:GetAttributes()
				end
			end
		end)
		Relay.SetRaceNotify(function(p, event)
			raceInbox[p] = raceInbox[p] or {}
			table.insert(raceInbox[p], event)
		end)
		local function last(p, kind)
			local list = inbox[p] or {}
			for i = #list, 1, -1 do
				if list[i].Kind == kind then
					return list[i]
				end
			end
			return nil
		end
		local function count(p, kind)
			local n = 0
			for _, msg in inbox[p] or {} do
				n += msg.Kind == kind and 1 or 0
			end
			return n
		end
		local function raceOf(p, kind)
			local list = {}
			for _, e in raceInbox[p] or {} do
				if e.Type == kind then
					table.insert(list, e)
				end
			end
			return list
		end
		local now = 0
		Relay.SetClock(function()
			return now
		end)

		-- the route: three short tracks on a straight line, each with a win pad of Cash 100
		local points = {}
		for i = 0, 6 do
			table.insert(points, Vector3.new(0, 2400, -i * 20))
		end
		local lane =
			{ Waypoints = { points[1], points[1] + Vector3.new(0, 0, -0.01) }, Curvature = { 0, 0 }, Length = 0.01 }
		local function pad()
			local part = Instance.new("Part")
			part.Anchored, part.CanCollide = true, false
			part.Position = Vector3.new(0, -500, 0)
			part:SetAttribute("Cash", 100)
			CollectionService:AddTag(part, "WinPad")
			part.Parent = workspace
			table.insert(cleanup, part)
			return part
		end
		local tracks = {}
		for t = 1, 3 do
			table.insert(tracks, {
				Number = t,
				StartIndex = 2 * t - 1,
				FinishIndex = 2 * t + 1,
				Pad = pad(),
				Npc = { Config = npcConfig.For(t), Path = lane, Profile = NpcRacer.Profile(lane, 1) },
			})
		end
		local route = {
			Path = { WorldWaypoints = points, Curvature = table.create(#points, 0), Width = 40, Closed = false },
			Pads = {},
			Tracks = tracks,
		}

		-- runners: the test's own, held by Hooks.Hold, run by Hooks.Run on RaceService.NewRun
		local held, out, released, holds, runOf = {}, {}, {}, {}, {}
		local legOptions = {} -- player -> extra NewRun options (test hooks)
		hook("Alive", function(p)
			return out[p] ~= true
		end)
		hook("Find", function(id)
			return byId[id]
		end)
		local failHold, holdGate, syncEnd = {}, {}, {}
		local duringRun = {} -- player -> runs once inside Hooks.Run before the run is returned (NewRun yields there)
		hook("Hold", function(p, cf)
			holds[p] = (holds[p] or 0) + 1
			if failHold[p] then
				error("test: this hold fails")
			end
			while holdGate[p] do
				task.wait() -- a hold still in flight (RunnerService.HoldAt yields)
			end
			local runner = held[p]
			if not runner then
				runner = factory.build(catalog.All()[1].Id)
				runner.Name, runner.Parent = "ServerTestRelayRunner", p
				runner:SetAttribute("Owner", uid(p))
				held[p] = runner
			end
			runner:PivotTo(cf)
			return true
		end)
		hook("Out", function(p)
			return out[p] == true
		end)
		hook("Ready", function(p)
			return held[p] ~= nil and out[p] ~= true and (runOf[p] == nil or runOf[p].Gone)
		end)
		hook("Run", function(p, options)
			for key, value in legOptions[p] or {} do
				options[key] = value
			end
			options.Route = nil
			local run = RaceService.NewRun(held[p], route, p, options)
			local during = duringRun[p]
			if during then
				duringRun[p] = nil
				during()
			end
			local destroy = run.Destroy
			function run.Destroy(self)
				self.Gone = true
				return destroy(self)
			end
			runOf[p] = run
			table.insert(runs, run)
			if syncEnd[p] then
				run:EndLeg(syncEnd[p]) -- a LegOver before NewRun's caller has the run
			end
			return run
		end)
		hook("Release", function(p)
			released[p] = (released[p] or 0) + 1
		end)
		local function frame()
			RunService.PreSimulation:Wait()
			RunService.PostSimulation:Wait()
		end
		-- drains every slot of `p`'s team; returns once the relay moved on (or 6 frames)
		local function exhaust(p)
			local run = runOf[p]
			for _ = 1, 6 do
				if not run or run.Gone then
					return
				end
				for slot in run.Team do
					run.Stamina[slot] = 0
				end
				frame()
			end
		end
		local function finishTrack(p, number)
			local run = runOf[p]
			run.Driver.Index = tracks[number].FinishIndex
			frame()
		end

		-- ===== invites: free friends only =====
		local host, a, b, c, stranger = newPlayer(), newPlayer(), newPlayer(), newPlayer(), newPlayer()
		befriend(host, a)
		befriend(host, b)
		befriend(host, c)
		local ok, reason = Relay.Invite(host, stranger)
		flag("invite_not_friend_refused", not ok and reason == "NotFriend", tostring(reason), "NotFriend")
		flag("invite_not_friend_told", (last(host, "Closed") or {}).Reason == "NotFriend")
		flag("refused_invite_no_lobby", host:GetAttribute("RelayState") == nil, host:GetAttribute("RelayState"), "nil")
		ok, reason = Relay.Invite(host, host)
		flag("invite_self_refused", not ok, tostring(reason), "false")
		local function busyCase(name, attr, value)
			a:SetAttribute(attr, value)
			local okB, why = Relay.Invite(host, a)
			flag("invite_busy_" .. name, not okB and why == "Busy", tostring(why), "Busy")
			a:SetAttribute(attr, attr == "RaceEvent" and "Off" or nil)
		end
		busyCase("racing", "RaceEvent", "Racing")
		busyCase("auto", "AutoRacing", true)
		busyCase("duel", "DuelActive", true)
		busyCase("boss", "BossEvent", true)
		busyCase("travelling", "Travelling", true)
		busyCase("other_relay", "RelayState", "Lobby")
		out[a] = true
		ok, reason = Relay.Invite(host, a)
		flag("invite_dead_refused", not ok and reason == "Busy", tostring(reason), "Busy")
		out[a] = nil
		host:SetAttribute("BossEvent", true)
		ok, reason = Relay.Invite(host, a)
		flag("invite_busy_host_refused", not ok and reason == "Busy", tostring(reason), "Busy")
		host:SetAttribute("BossEvent", nil)
		flag("busy_refusal_sends_no_card", count(a, "Invited") == 0, count(a, "Invited"), 0)

		ok = Relay.Invite(host, a)
		flag("invite_friend_ok", ok == true)
		local card = last(a, "Invited")
		flag("invite_card_sent", card ~= nil and card.Host == uid(host) and card.Seconds == 15)
		flag("host_state_lobby", host:GetAttribute("RelayState") == "Lobby", host:GetAttribute("RelayState"), "Lobby")
		flag("invitee_no_state_yet", a:GetAttribute("RelayState") == nil)
		flag("relay_state_of_invitee", Relay.StateOf(a) == "Invited", Relay.StateOf(a), "Invited")
		local lobby = last(host, "Lobby")
		flag(
			"lobby_lists_pending",
			lobby ~= nil and lobby.Host == uid(host) and #lobby.Players == 1 and lobby.Pending[1] == uid(a)
		)
		ok, reason = Relay.Invite(host, a)
		flag("invite_twice_refused", not ok, tostring(reason), "false")

		-- cap 3: host + 2
		flag("invite_second_ok", Relay.Invite(host, b) == true)
		ok, reason = Relay.Invite(host, c)
		flag("invite_cap_full", not ok and reason == "Full", tostring(reason), "Full")
		flag("full_told", (last(host, "Closed") or {}).Reason == "Full")
		flag("full_lobby_stays", host:GetAttribute("RelayState") == "Lobby")

		-- only the invited player answers; a non-host cannot invite
		ok = Relay.Respond(c, true)
		flag("respond_without_invite_refused", not ok)
		ok = Relay.Invite(a, c)
		flag("invitee_cannot_invite_others_while_invited", not ok)

		flag("accept_ok", Relay.Respond(a, true) == true)
		flag(
			"accepted_state_lobby",
			a:GetAttribute("RelayState") == "Lobby" and a:GetAttribute("RelayHost") == uid(host)
		)
		lobby = last(a, "Lobby")
		flag(
			"lobby_to_members_in_leg_order",
			lobby ~= nil
				and lobby.Players[1] == uid(host)
				and lobby.Players[2] == uid(a)
				and #lobby.Pending == 1
				and lobby.Pending[1] == uid(b)
		)
		-- duels and boss events refuse a relay (lobby) player (DUEL_SPEC 2 busy check, design doc 4.57)
		local okDuel, duelWhy = Duel.Request(c, a)
		flag("duel_refuses_relay_player", not okDuel and duelWhy == "Busy", tostring(duelWhy), "Busy")
		okDuel, duelWhy = Duel.Request(a, c)
		flag("relay_player_cannot_request_duel", not okDuel and duelWhy == "Busy", tostring(duelWhy), "Busy")
		local okBoss, bossWhy = require(Server.BossEventService).Join(a)
		flag("boss_refuses_relay_player", not okBoss and bossWhy == "In a relay", tostring(bossWhy), "In a relay")

		-- a timeout: 15 s
		now = 14.9
		Relay.Tick()
		flag("pending_before_timeout", Relay.StateOf(b) == "Invited")
		now = 15.1
		Relay.Tick()
		flag("invite_timeout_ends", Relay.StateOf(b) == "None", Relay.StateOf(b), "None")
		flag("timeout_told_invitee", (last(b, "Closed") or {}).Reason == "Timeout")
		flag("timeout_told_host", (last(host, "Closed") or {}).Reason == "Timeout")
		ok = Relay.Respond(b, true)
		flag("late_accept_refused", not ok)
		lobby = last(host, "Lobby")
		flag("lobby_after_timeout", lobby ~= nil and #lobby.Pending == 0 and #lobby.Players == 2)

		-- the remote: Invite by userId, then Respond
		Relay.OnRemote(host, "Invite", uid(b))
		flag("remote_invite", Relay.StateOf(b) == "Invited", Relay.StateOf(b), "Invited")
		Relay.OnRemote(b, "Respond", "yes") -- not a boolean: ignored
		flag("remote_bad_value_ignored", Relay.StateOf(b) == "Invited")
		now += 1
		Relay.OnRemote(b, "Respond", true)
		flag("remote_accept", Relay.StateOf(b) == "Lobby", Relay.StateOf(b), "Lobby")

		-- only the host starts
		ok = Relay.Launch(a)
		flag("non_host_cannot_start", not ok)

		-- ===== a decline; a lobby with nobody closes =====
		local host2, d = newPlayer(), newPlayer()
		befriend(host2, d)
		flag("lone_host_cannot_start", not Relay.Launch(host2))
		Relay.Invite(host2, d)
		ok = Relay.Launch(host2)
		flag("start_needs_one_accepted", not ok)
		Relay.Respond(d, false)
		flag("decline_told_host", (last(host2, "Closed") or {}).Reason == "Declined")
		flag("empty_lobby_closes", host2:GetAttribute("RelayState") == nil and Relay.StateOf(host2) == "None")
		-- friendship is checked again on accept and at the start (RELAY_SPEC 3 "on every call")
		local host6, x, y = newPlayer(), newPlayer(), newPlayer()
		befriend(host6, x)
		befriend(host6, y)
		Relay.Invite(host6, x)
		friends[host6][x], friends[x][host6] = false, false -- unfriended while the card was up
		Squad.Reset() -- a fresh friend check (SquadService caches answers)
		local okX, whyX = Relay.Respond(x, true)
		flag("accept_rechecks_friend", not okX and whyX == "NotFriend", tostring(whyX), "NotFriend")
		flag("unfriended_not_member", x:GetAttribute("RelayState") == nil and Relay.StateOf(x) == "None")
		Relay.Invite(host6, y)
		Relay.Respond(y, true)
		friends[host6][y], friends[y][host6] = false, false
		Squad.Reset()
		local okY = Relay.Launch(host6)
		flag("start_rechecks_friend", not okY and y:GetAttribute("RelayState") == nil)
		flag("start_unfriended_told", (last(y, "Closed") or {}).Reason == "NotFriend")
		Relay.Leave(host6)

		-- host leaves the lobby: HostLeft to the others
		Relay.Invite(host2, d)
		Relay.Respond(d, true)
		Relay.Leave(host2)
		flag("host_left_told", (last(d, "Closed") or {}).Reason == "HostLeft")
		flag("host_left_clears", d:GetAttribute("RelayState") == nil and d:GetAttribute("RelayHost") == nil)

		-- ===== the run: host, a, b =====
		b:SetAttribute("Pass_money_2x", true) -- b's own money multiplier differs (own multipliers, design doc 4.57)
		for _, p in { host, a, b } do
			legOptions[p] =
				{ NpcSpeeds = { [1] = 0.001, [2] = 0.001, [3] = 0.001 }, StaminaSeconds = { 1e6, 1e6, 1e6 } }
		end
		times.Apply(host, { RaceBestTimes = { ["1"] = 1000 } })
		local m0 = { [host] = balance(host), [a] = balance(a), [b] = balance(b) }
		local g0 = { [host] = gems(host), [a] = gems(a), [b] = gems(b) }
		ok = Relay.Launch(host)
		flag("start_ok", ok == true)
		flag(
			"running_attributes",
			host:GetAttribute("RelayState") == "Running"
				and b:GetAttribute("RelayState") == "Running"
				and a:GetAttribute("RelayLegs") == 3
				and a:GetAttribute("RelayLeg") == 1
				and b:GetAttribute("RelayActive") == uid(host)
				and b:GetAttribute("RelayHost") == uid(host)
		)
		local hand = last(b, "Handoff")
		flag("handoff_at_start", hand ~= nil and hand.Leg == 1 and hand.Legs == 3 and hand.Player == uid(host))
		flag("everyone_held_at_start", holds[host] == 1 and holds[a] == 1 and holds[b] == 1)
		flag("only_host_runs", runOf[host] ~= nil and runOf[a] == nil and runOf[b] == nil)
		local started = 0
		for _, row in custom do
			if row.name == "RelayStarted" and row.field == "Players - 3" then
				started += 1
			end
		end
		flag("analytics_relay_started", started == 3, started, 3)
		local starts = raceOf(b, "Start")
		flag("npc_start_to_spectators", #starts == 1 and starts[1].Track == 1)
		flag("relay_start_no_best_time", starts[1] ~= nil and starts[1].BestTime == nil)
		flag("relay_cannot_invite_while_running", not Relay.Invite(host, c))
		flag("duel_refuses_running_relay", select(2, Duel.Request(c, b)) == "Busy")

		-- track 1 won in the host's leg: everyone paid the full pad value with their own multipliers
		local quote = {
			[host] = money.Quote(host, tracks[1].Pad),
			[a] = money.Quote(a, tracks[1].Pad),
			[b] = money.Quote(b, tracks[1].Pad),
		}
		finishTrack(host, 1)
		local res = raceOf(a, "Result")[1]
		flag("track1_won", res ~= nil and res.Result == "Win", res and res.Result, "Win")
		for name, p in { host = host, a = a, b = b } do
			local got = balance(p) - m0[p]
			flag("pad_paid_full_" .. name, near(got, quote[p], 0.5), got, quote[p])
		end
		flag("own_multipliers", quote[b] > quote[host], quote[b], quote[host])
		flag("relay_result_no_new_best", res ~= nil and res.NewBest == false)
		flag("no_race_best_time_write", times.Best(host, 1) == 1000, times.Best(host, 1), 1000)
		flag("own_leg_best_track", host:GetAttribute("BestTrack") == 1, host:GetAttribute("BestTrack"), 1)
		flag("no_credit_to_spectators", (a:GetAttribute("BestTrack") or 0) == 0, a:GetAttribute("BestTrack"), 0)
		-- the host's own first clear (BestTrack 0 -> 1, nothing skipped): Track 1's win and first-clear Gems
		local want1 = GemConfig.TrackWin(1) + GemConfig.FirstClear(1)
		flag("own_leg_gems_track1", gems(host) - g0[host] == want1, gems(host) - g0[host], want1)
		flag(
			"no_gems_to_spectators_track1",
			gems(a) == g0[a] and gems(b) == g0[b],
			gems(a) - g0[a] + gems(b) - g0[b],
			0
		)

		-- the host's team tires on track 2: a takes over at the same distance, the race clock running on
		local hostRun = runOf[host]
		hostRun.Driver.Index = 4 -- halfway along track 2
		frame()
		local starts2 = raceOf(a, "Start")
		local start2 = starts2[#starts2]
		local before = { [host] = balance(host), [a] = balance(a), [b] = balance(b) }
		local gBefore = { [host] = gems(host), [a] = gems(a), [b] = gems(b) }
		exhaust(host)
		flag("host_leg_over", hostRun.Gone == true)
		local relayA = runOf[a]
		flag("next_leg_runs", relayA ~= nil and not relayA.Gone)
		flag(
			"handoff_attributes",
			host:GetAttribute("RelayActive") == uid(a) and host:GetAttribute("RelayLeg") == 2,
			host:GetAttribute("RelayLeg"),
			2
		)
		hand = last(b, "Handoff")
		flag("handoff_sent", hand ~= nil and hand.Leg == 2 and hand.Legs == 3 and hand.Player == uid(a))
		local state = Relay.Get(host) and Relay.Get(host).LastHandoff
		flag("handoff_state_kept", state ~= nil and type(state.Dist) == "number")
		local resume = relayA and relayA.RelayResume
		flag(
			"handoff_same_distance",
			resume ~= nil and state ~= nil and near(resume.Dist, state.Dist, 1e-6),
			resume and resume.Dist,
			state and state.Dist
		)
		flag("handoff_same_track", relayA ~= nil and relayA.RaceTrack == 2, relayA and relayA.RaceTrack, 2)
		flag(
			"handoff_no_time_lost",
			resume ~= nil and state ~= nil and resume.Elapsed >= state.Elapsed - 1e-6,
			resume and resume.Elapsed,
			state and state.Elapsed
		)
		local resent = raceOf(b, "Start")
		resent = resent[#resent]
		flag(
			"npc_never_pauses",
			resent ~= nil and start2 ~= nil and resent.Track == 2 and resent.ServerStart == start2.ServerStart
		)
		flag("no_share_mid_relay", balance(host) == before[host] and balance(b) == before[b])
		flag("finished_leg_held_again", holds[host] == 2, holds[host], 2)
		flag("no_exhausted_restart", released[host] == nil)

		-- track 2 won in a's leg: a's own BestTrack, not the host's; the race time covers both legs
		finishTrack(a, 2)
		local res2 = raceOf(a, "Result")
		res2 = res2[#res2]
		flag("track2_won", res2 ~= nil and res2.Track == 2 and res2.Result == "Win")
		flag(
			"track2_time_counts_both_legs",
			res2 ~= nil and state ~= nil and res2.PlayerTime >= state.Elapsed - 1e-6,
			res2 and res2.PlayerTime,
			state and state.Elapsed
		)
		flag("own_leg_credit_a", a:GetAttribute("BestTrack") == 2, a:GetAttribute("BestTrack"), 2)
		flag("host_not_credited_for_a_leg", host:GetAttribute("BestTrack") == 1, host:GetAttribute("BestTrack"), 1)
		-- owner ruling 2026-12-24 (design doc 4.57 (b)): a's win of Track 2 moves a's BestTrack 0 -> 2, so a is also
		-- paid the first clear of the skipped Track 1: 2 + 10 x 1 + 10 x 2 = 32 Gems
		local want2 = GemConfig.TrackWin(2) + GemConfig.FirstClear(1) + GemConfig.FirstClear(2)
		flag("skipped_first_clear_literal_32", want2 == 32, want2, 32)
		flag("own_leg_gems_skipped_first_clear", gems(a) - gBefore[a] == want2, gems(a) - gBefore[a], want2)
		flag(
			"no_gems_to_others_for_a_leg",
			gems(host) == gBefore[host] and gems(b) == gBefore[b],
			gems(host) - gBefore[host] + gems(b) - gBefore[b],
			0
		)
		flag("track2_paid_host", balance(host) - before[host] >= money.Quote(host, tracks[2].Pad) - 0.5)

		-- a leaves mid-leg: skipped, b takes over at the same distance
		local aRun = runOf[a]
		aRun.Driver.Index = 6 -- halfway along track 3
		frame()
		Relay.PlayerLeft(a)
		flag("leaver_run_stopped", aRun.Gone == true)
		flag("leaver_skipped_to_b", host:GetAttribute("RelayActive") == uid(b) and host:GetAttribute("RelayLeg") == 3)
		local bRun = runOf[b]
		local state3 = Relay.Get(host).LastHandoff
		flag(
			"skip_same_distance",
			bRun ~= nil and bRun.RelayResume ~= nil and near(bRun.RelayResume.Dist, state3.Dist, 1e-6)
		)
		flag("leaver_cleared", a:GetAttribute("RelayState") == nil and Relay.StateOf(a) == "None")

		-- b tires: the last team, so the run ends; the exhausted share goes to everyone still in it
		local preEnd = { [host] = balance(host), [b] = balance(b) }
		exhaust(b)
		flag("last_exhausted_ends", Relay.StateOf(host) == "None" and Relay.StateOf(b) == "None")
		for name, p in { host = host, b = b } do
			flag("share_paid_" .. name, balance(p) > preEnd[p], balance(p) - preEnd[p], ">0")
		end
		local fin = last(host, "Result")
		flag("result_won_2", fin ~= nil and fin.Won == 2 and fin.Lost == false, fin and fin.Won, 2)
		flag("result_banked_own", fin ~= nil and near(fin.Banked, balance(host) - m0[host], 0.5), fin and fin.Banked)
		local finB = last(b, "Result")
		flag("result_banked_b", finB ~= nil and near(finB.Banked, balance(b) - m0[b], 0.5), finB and finB.Banked)
		flag("leaver_gets_no_end_result", count(a, "Result") == 0, count(a, "Result"), 0)
		-- the normal end: no Out, and the attributes are already nil when the Result fires (RELAY_SPEC 6)
		flag("end_result_no_out", fin ~= nil and fin.Out == nil and finB ~= nil and finB.Out == nil)
		flag("end_attrs_nil_at_result", attrsAtResult[host] == false and attrsAtResult[b] == false)
		flag(
			"end_clears_attributes",
			host:GetAttribute("RelayState") == nil
				and b:GetAttribute("RelayLeg") == nil
				and b:GetAttribute("RelayLegs") == nil
				and b:GetAttribute("RelayActive") == nil
				and b:GetAttribute("RelayHost") == nil
		)
		flag("end_returns_to_spawn", released[host] == 1 and released[b] == 1)
		-- RELAY_SPEC 3: once for each relay player, when their relay ends for them (taken out or the end)
		local function finishedFor(p)
			local n, field = 0, nil
			for _, row in custom do
				if row.name == "RelayFinished" and row.player == p then
					n += 1
					field = row.field
				end
			end
			return n, field
		end
		for name, p in { host = host, b = b, a = a } do
			local n, field = finishedFor(p)
			flag("analytics_relay_finished_" .. name, n == 1 and field == "Tracks - 2", n, 1)
		end
		flag("no_race_best_time_after_relay", times.Best(a, 2) == nil and times.Best(host, 1) == 1000)

		-- ===== a loss ends the run =====
		local h3, e = newPlayer(), newPlayer()
		befriend(h3, e)
		for _, p in { h3, e } do
			legOptions[p] = { NpcSpeeds = { [1] = 1000 }, StaminaSeconds = { 1e6, 1e6, 1e6 } }
		end
		Relay.Invite(h3, e)
		Relay.Respond(e, true)
		Relay.Launch(h3)
		local h3Run = runOf[h3]
		-- nothing touches the ended run after its EndLeg (PR #48 re-review): no runner attribute write after the Result.
		-- Judged by value against the Result's snapshot: a write in the same step before the Result (a power-up on the
		-- stretch finishTrack jumps over) reaches a deferred handler after the Result but leaves the values as snapshotted.
		local h3Runner = held[h3]
		snapRunner[h3] = h3Runner
		local writesAfter = {}
		local watch = h3Runner.AttributeChanged:Connect(function(name)
			local snap = runnerAtResult[h3] -- set when h3's Result was sent
			if snap and h3Runner:GetAttribute(name) ~= snap[name] then
				table.insert(writesAfter, name)
			end
		end)
		finishTrack(h3, 1)
		frame()
		watch:Disconnect()
		flag("loss_saw_result", attrsAtResult[h3] ~= nil)
		flag(
			"no_runner_write_after_endleg",
			#writesAfter == 0,
			#writesAfter > 0 and table.concat(writesAfter, ",") or 0,
			0
		)
		local changed, snap = {}, runnerAtResult[h3]
		if snap == nil then
			table.insert(changed, "no snapshot")
		else
			local attrsNow = h3Runner:GetAttributes()
			for name in attrsNow do
				if attrsNow[name] ~= snap[name] then
					table.insert(changed, name)
				end
			end
			for name in snap do
				if attrsNow[name] == nil then
					table.insert(changed, name)
				end
			end
		end
		flag("runner_values_as_at_result", #changed == 0, #changed > 0 and table.concat(changed, ",") or 0, 0)
		flag(
			"ended_runner_no_track",
			h3Runner:GetAttribute("RunTrack") == nil,
			h3Runner:GetAttribute("RunTrack"),
			"nil"
		)
		local lost = last(e, "Result")
		flag("loss_ends_relay", Relay.StateOf(h3) == "None" and lost ~= nil and lost.Lost == true and lost.Won == 0)
		flag("loss_result_no_out", lost ~= nil and lost.Out == nil)
		flag("loss_attrs_nil_at_result", attrsAtResult[e] == false and attrsAtResult[h3] == false)
		flag("loss_no_reset", #raceOf(h3, "Reset") == 0, #raceOf(h3, "Reset"), 0)
		flag("loss_run_stopped", h3Run.Gone == true)
		flag("loss_next_leg_never_ran", runOf[e] == nil)

		-- ===== a waiting player who presses Stop is skipped; the stopping runner gets its Result at once =====
		local h4, f, g = newPlayer(), newPlayer(), newPlayer()
		befriend(h4, f)
		befriend(h4, g)
		for _, p in { h4, f, g } do
			legOptions[p] =
				{ NpcSpeeds = { [1] = 0.001, [2] = 0.001, [3] = 0.001 }, StaminaSeconds = { 1e6, 1e6, 1e6 } }
		end
		Relay.Invite(h4, f)
		Relay.Invite(h4, g)
		Relay.Respond(f, true)
		Relay.Respond(g, true)
		Relay.Launch(h4)
		out[f] = true -- f pressed Stop while waiting
		Relay.Tick()
		flag("waiting_stop_out", Relay.StateOf(f) == "None" and (last(f, "Result") or {}).Lost == false)
		flag("waiting_stop_result_out_true", (last(f, "Result") or {}).Out == true)
		flag("out_attrs_nil_at_result", attrsAtResult[f] == false)
		exhaust(h4)
		flag(
			"waiting_stop_skipped",
			h4:GetAttribute("RelayActive") == uid(g) and h4:GetAttribute("RelayLeg") == 3,
			h4:GetAttribute("RelayLeg"),
			3
		)
		-- the active runner presses Stop: its run stops (RunnerService destroys it); nobody is left, the run ends
		local gRun = runOf[g]
		local gMoney = balance(g)
		gRun:Destroy()
		flag("active_stop_gets_result", (last(g, "Result") or {}).Lost == false)
		flag("active_stop_result_out_true", (last(g, "Result") or {}).Out == true)
		flag("active_out_attrs_nil_at_result", attrsAtResult[g] == false)
		flag("stop_end_pays_no_share", balance(g) == gMoney)
		flag("stop_last_ends", Relay.StateOf(h4) == "None")

		-- ===== host leaves mid-run: the relay goes on =====
		local h5, k = newPlayer(), newPlayer()
		befriend(h5, k)
		for _, p in { h5, k } do
			legOptions[p] = { NpcSpeeds = { [1] = 0.001 }, StaminaSeconds = { 1e6, 1e6, 1e6 } }
		end
		Relay.Invite(h5, k)
		Relay.Respond(k, true)
		Relay.Launch(h5)
		Relay.PlayerLeft(h5)
		flag("host_leaving_mid_run_skips", k:GetAttribute("RelayActive") == uid(k) and runOf[k] ~= nil)
		Relay.Leave(k)
		flag("leave_last_ends", Relay.StateOf(k) == "None" and k:GetAttribute("RelayState") == nil)
		-- a remote Leave mid-run is taken out like Stop or death: Out = true, attributes cleared first (lead 2026-12-16)
		flag("leave_mid_run_result_out_true", (last(k, "Result") or {}).Out == true)
		flag("leave_mid_run_attrs_nil_at_result", attrsAtResult[k] == false)

		-- a host whose lobby is open but who started a solo run is busy for invites (PR #48 re-review)
		local h14, z14, z14b = newPlayer(), newPlayer(), newPlayer()
		befriend(h14, z14)
		befriend(h14, z14b)
		Relay.Invite(h14, z14)
		h14:SetAttribute("AutoRacing", true)
		h14:SetAttribute("RaceEvent", "Racing")
		local ok14, why14 = Relay.Invite(h14, z14b)
		flag("lobby_host_racing_invite_busy", not ok14 and why14 == "Busy", tostring(why14), "Busy")
		flag("lobby_host_racing_no_card", count(z14b, "Invited") == 0, count(z14b, "Invited"), 0)
		h14:SetAttribute("AutoRacing", nil)
		h14:SetAttribute("RaceEvent", "Off")
		flag("lobby_host_free_again_invites", Relay.Invite(h14, z14b) == true)
		Relay.Leave(h14)

		-- ===== review fixes (PR #48) =====
		-- 1. the host joins someone else's lobby while the friend check yields: the invite is refused
		local h8, q8, other8 = newPlayer(), newPlayer(), newPlayer()
		befriend(h8, q8)
		befriend(other8, h8)
		Squad.Reset()
		duringCheck = function()
			Relay.Invite(other8, h8)
			Relay.Respond(h8, true)
		end
		local ok8, why8 = Relay.Invite(h8, q8)
		flag("invite_refused_host_joined_other", not ok8 and why8 == "Busy", tostring(why8), "Busy")
		flag("invite_no_card_after_host_joined", count(q8, "Invited") == 0, count(q8, "Invited"), 0)
		flag(
			"other_lobby_kept",
			Relay.Get(other8) ~= nil and Relay.Get(h8) == Relay.Get(other8) and Relay.Get(other8).Host == other8
		)
		Relay.Leave(other8)

		-- 2. a player answering an invite is busy for other invites until the answer is done
		local h9, r9, h9b = newPlayer(), newPlayer(), newPlayer()
		befriend(h9, r9)
		befriend(h9b, r9)
		Relay.Invite(h9, r9)
		Squad.Reset()
		local second9 = nil
		duringCheck = function()
			flag("responding_state_invited", Relay.StateOf(r9) == "Invited", Relay.StateOf(r9), "Invited")
			second9 = { Relay.Invite(h9b, r9) }
		end
		local okR9 = Relay.Respond(r9, true)
		flag("respond_ok_after_check", okR9 == true)
		flag("second_invite_while_responding_busy", second9 ~= nil and second9[1] == false and second9[2] == "Busy")
		flag("responder_in_first_relay", Relay.Get(r9) == Relay.Get(h9) and r9:GetAttribute("RelayState") == "Lobby")
		now += 100
		Relay.Tick()
		flag("tick_keeps_member", Relay.Get(r9) == Relay.Get(h9), Relay.StateOf(r9), "Lobby")
		Relay.Leave(h9)

		-- 3. the host's hold fails: the first seated player runs leg 1; a hold in flight at the end is released after
		local h10, s10, t10 = newPlayer(), newPlayer(), newPlayer()
		befriend(h10, s10)
		befriend(h10, t10)
		for _, p in { h10, s10, t10 } do
			legOptions[p] = { NpcSpeeds = { [1] = 1000 }, StaminaSeconds = { 1e6, 1e6, 1e6 } }
		end
		Relay.Invite(h10, s10)
		Relay.Invite(h10, t10)
		Relay.Respond(s10, true)
		Relay.Respond(t10, true)
		failHold[h10] = true
		holdGate[t10] = true
		Relay.Launch(h10)
		flag("host_hold_failed_first_seated_runs", runOf[s10] ~= nil and h10:GetAttribute("RelayActive") == uid(s10))
		flag(
			"host_hold_failed_leg_is_place",
			(last(s10, "Handoff") or {}).Leg == 2,
			(last(s10, "Handoff") or {}).Leg,
			2
		)
		finishTrack(s10, 1) -- a loss ends the relay while t10's hold is still in flight
		flag("ended_while_hold_in_flight", Relay.StateOf(t10) == "None")
		local releasedBefore = released[t10] or 0
		holdGate[t10] = nil
		frame()
		frame()
		flag(
			"late_hold_released_again",
			(released[t10] or 0) == releasedBefore + 1,
			released[t10] or 0,
			releasedBefore + 1
		)
		failHold[h10] = nil

		-- 4. a LegOver while the leg is still starting (inside NewRun's caller) is not lost
		local h11, u11 = newPlayer(), newPlayer()
		befriend(h11, u11)
		for _, p in { h11, u11 } do
			legOptions[p] = { NpcSpeeds = { [1] = 0.001 }, StaminaSeconds = { 1e6, 1e6, 1e6 } }
		end
		Relay.Invite(h11, u11)
		Relay.Respond(u11, true)
		syncEnd[h11] = "Lost"
		Relay.Launch(h11)
		syncEnd[h11] = nil
		flag("sync_legover_ends_relay", Relay.StateOf(h11) == "None" and Relay.StateOf(u11) == "None")
		flag("sync_legover_result_lost", (last(u11, "Result") or {}).Lost == true)

		-- 5. a track that fails to build ends the relay with Failed = true (RELAY_SPEC 6)
		local h12, v12 = newPlayer(), newPlayer()
		befriend(h12, v12)
		for _, p in { h12, v12 } do
			legOptions[p] = { NpcSpeeds = { [1] = 0.001 }, StaminaSeconds = { 1e6, 1e6, 1e6 } }
		end
		Relay.Invite(h12, v12)
		Relay.Respond(v12, true)
		Relay.Launch(h12)
		runOf[h12]:EndLeg("Failed")
		local failed = last(v12, "Result")
		flag(
			"failed_result_flag",
			failed ~= nil and failed.Failed == true and failed.Lost == false and failed.Out == nil
		)
		flag("failed_ends_relay", Relay.StateOf(h12) == "None")
		local normal = last(host, "Result")
		flag("normal_end_no_failed", normal ~= nil and normal.Failed == nil)

		-- 6. RelayFinished for a player taken out (Stop) and one who left the server, once each
		local fOut = select(1, finishedFor(f))
		flag("analytics_finished_stopped_player", fOut == 1, fOut, 1)
		local gOut = select(1, finishedFor(g))
		flag("analytics_finished_active_stop", gOut == 1, gOut, 1)
		local hOut = select(1, finishedFor(h5))
		flag("analytics_finished_left_server", hOut == 1, hOut, 1)

		-- no player could be seated: the relay never ran, so it ends Failed (RELAY_SPEC 6), not RELAY COMPLETE
		local h13, w13 = newPlayer(), newPlayer()
		befriend(h13, w13)
		Relay.Invite(h13, w13)
		Relay.Respond(w13, true)
		failHold[h13], failHold[w13] = true, true
		Relay.Launch(h13)
		failHold[h13], failHold[w13] = nil, nil
		local none = last(w13, "Result")
		flag("no_seat_ends_relay", Relay.StateOf(h13) == "None" and Relay.StateOf(w13) == "None")
		flag(
			"no_seat_result_failed",
			none ~= nil and none.Failed == true and none.Lost == false and none.Won == 0 and none.Out == nil
		)
		flag("no_seat_host_told", (last(h13, "Result") or {}).Failed == true)

		-- 7. the active player leaves while their leg is still being created (relay.Run == true, NewRun yields): the run
		-- they would get is ended as the leave path ends one (destroyed, the next player's leg starts), not attached
		local h15, s15 = newPlayer(), newPlayer()
		befriend(h15, s15)
		for _, p in { h15, s15 } do
			legOptions[p] = { NpcSpeeds = { [1] = 0.001 }, StaminaSeconds = { 1e6, 1e6, 1e6 } }
		end
		Relay.Invite(h15, s15)
		Relay.Respond(s15, true)
		local releasedH15 = released[h15] or 0
		local releasedAtLeave15 = nil -- released[h15] right after Leave, before the run they would get exists
		duringRun[h15] = function()
			Relay.Leave(h15)
			releasedAtLeave15 = released[h15] or 0
		end
		holdGate[h15] = true -- s15 is seated first, so a next leg can start when h15's ends
		Relay.Launch(h15)
		frame()
		holdGate[h15] = nil
		frame()
		frame()
		local r15 = Relay.Get(s15)
		flag("leave_while_leg_starts_run_ended", runOf[h15] ~= nil and runOf[h15].Gone == true)
		flag("leave_while_leg_starts_not_attached", r15 == nil or r15.Run ~= runOf[h15])
		flag("leave_while_leg_starts_left_relay", Relay.StateOf(h15) == "None", Relay.StateOf(h15), "None")
		flag(
			"leave_while_leg_starts_next_runs",
			runOf[s15] ~= nil and not runOf[s15].Gone and s15:GetAttribute("RelayActive") == uid(s15)
		)
		flag(
			"leave_while_leg_starts_released",
			(released[h15] or 0) > releasedH15,
			released[h15] or 0,
			"> " .. releasedH15
		)
		-- back on foot after the run was ended too (the Leave's release came before that run existed)
		flag(
			"leave_while_leg_starts_released_after_run",
			releasedAtLeave15 ~= nil and (released[h15] or 0) > releasedAtLeave15,
			released[h15] or 0,
			"> " .. tostring(releasedAtLeave15)
		)
		-- RELAY_SPEC 6: Leave mid-relay is out with one Result (Out) at once; the others go on, no end Result yet
		local out15 = last(h15, "Result")
		flag(
			"leave_while_leg_starts_one_out_result",
			count(h15, "Result") == 1 and out15 ~= nil and out15.Out == true,
			count(h15, "Result"),
			1
		)
		flag("leave_while_leg_starts_others_go_on", count(s15, "Result") == 0, count(s15, "Result"), 0)
		Relay.Leave(s15)

		-- the last player leaves while the leg is created: the relay ends and the run is still ended, never attached
		local h16, s16 = newPlayer(), newPlayer()
		befriend(h16, s16)
		for _, p in { h16, s16 } do
			legOptions[p] = { NpcSpeeds = { [1] = 0.001 }, StaminaSeconds = { 1e6, 1e6, 1e6 } }
		end
		Relay.Invite(h16, s16)
		Relay.Respond(s16, true)
		local releasedAtLeave16 = nil
		duringRun[h16] = function()
			Relay.Leave(s16)
			Relay.Leave(h16)
			releasedAtLeave16 = released[h16] or 0
		end
		Relay.Launch(h16)
		flag("last_leave_while_leg_starts_run_ended", runOf[h16] ~= nil and runOf[h16].Gone == true)
		flag(
			"last_leave_while_leg_starts_released_after_run",
			releasedAtLeave16 ~= nil and (released[h16] or 0) > releasedAtLeave16,
			released[h16] or 0,
			"> " .. tostring(releasedAtLeave16)
		)
		flag("last_leave_while_leg_starts_relay_over", Relay.StateOf(h16) == "None" and Relay.StateOf(s16) == "None")

		-- ===== skipped first clears (owner ruling 2026-12-24, design doc 4.57 (b)) =====
		-- A guest whose leg wins a track past their own BestTrack is paid the first-clear Gems of every track above the
		-- old BestTrack up to the won one, each once; tracks at or below the old BestTrack pay none.
		local h17, m17 = newPlayer(), newPlayer()
		befriend(h17, m17)
		for _, p in { h17, m17 } do
			legOptions[p] =
				{ NpcSpeeds = { [1] = 0.001, [2] = 0.001, [3] = 0.001 }, StaminaSeconds = { 1e6, 1e6, 1e6 } }
		end
		m17:SetAttribute("BestTrack", 1) -- m17 cleared Track 1 before
		Relay.Invite(h17, m17)
		Relay.Respond(m17, true)
		local gh17, gm17 = gems(h17), gems(m17)
		Relay.Launch(h17)
		finishTrack(h17, 1)
		finishTrack(h17, 2)
		local hostGems = GemConfig.TrackWin(1)
			+ GemConfig.FirstClear(1)
			+ GemConfig.TrackWin(2)
			+ GemConfig.FirstClear(2)
		flag("host_sequential_first_clears", gems(h17) - gh17 == hostGems, gems(h17) - gh17, hostGems)
		flag("guest_no_gems_in_host_leg", gems(m17) == gm17, gems(m17) - gm17, 0)
		local h17Run = runOf[h17]
		h17Run.Driver.Index = 6 -- halfway along track 3
		frame()
		exhaust(h17)
		flag("skip_guest_leg_runs", runOf[m17] ~= nil and not runOf[m17].Gone)
		finishTrack(m17, 3)
		-- BestTrack 1 -> 3: Track 3's win + first clears of Tracks 2 and 3 (not Track 1's) = 3 + 20 + 30 = 53
		local want3 = GemConfig.TrackWin(3) + GemConfig.FirstClear(2) + GemConfig.FirstClear(3)
		flag("skip_from_best1_literal_53", want3 == 53, want3, 53)
		flag("skip_pays_only_above_old_best", gems(m17) - gm17 == want3, gems(m17) - gm17, want3)
		flag("skip_moves_best_track", m17:GetAttribute("BestTrack") == 3, m17:GetAttribute("BestTrack"), 3)
		flag("skip_host_no_gems_guest_leg", gems(h17) - gh17 == hostGems, gems(h17) - gh17, hostGems)
		Relay.Leave(m17)
		Relay.Leave(h17)
		flag("skip_relay_over", Relay.StateOf(h17) == "None" and Relay.StateOf(m17) == "None")
		-- never paid twice: m17 hosts a second relay and wins Tracks 1-3 again, all at or below BestTrack 3
		Relay.Invite(m17, h17)
		Relay.Respond(h17, true)
		local again = gems(m17)
		Relay.Launch(m17)
		for t = 1, 3 do
			finishTrack(m17, t)
		end
		local wins = GemConfig.TrackWin(1) + GemConfig.TrackWin(2) + GemConfig.TrackWin(3)
		flag("first_clears_never_twice", gems(m17) - again == wins, gems(m17) - again, wins)
		Relay.Leave(h17)
		Relay.Leave(m17)
	end, debug.traceback)
	flag("relay_completed", okAll, okAll and 1 or tostring(err))
	for _, run in runs do
		pcall(run.Destroy, run)
	end
	pcall(function()
		require(Server.SquadService).SetFriendCheck(nil)
		require(Server.SquadService).Reset()
		require(Server.AnalyticsEvents).SetAdapter(nil)
		if Relay then
			Relay.SetNotify(nil)
			Relay.SetRaceNotify(nil)
			Relay.SetClock(nil)
			Relay.Reset()
			for key, saved in hookOld do
				Relay.Hooks[key] = saved[1]
			end
		end
	end)
	for _, instance in cleanup do
		instance:Destroy()
	end
	return r
end

return Tests
