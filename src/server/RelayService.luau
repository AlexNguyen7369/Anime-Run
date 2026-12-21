--!nonstrict
-- Relay runs (design doc 4.57, docs/RELAY_SPEC.md; owner approved 2026-12-16). A host and up to 2 Roblox friends
-- (SquadService.IsFriend, design doc 4.50) who are free (DUEL_SPEC 2 busy check) run one relay: each player's own team
-- runs one leg, the next player's team takes over at the same distance and race clock (the NPC never pauses), and the
-- run ends when the last team is exhausted or a track is lost. Every relay player is paid each won track's full pad
-- value and the exhausted share, each with their own multipliers; checkpoint and BestTrack are the leg's own player's.
--
-- One table per relay. State "Lobby" (invites, accepts) -> "Running" -> gone. Each leg is RaceService.NewRun with
-- options.Relay (the one race loop) on that player's held runner. The contract with the client is RELAY_SPEC 6:
-- Remotes.Relay, FireServer(action, value) in, FireClient(player, msg) out, and the Relay* player attributes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local DuelConfig = require(Shared.DuelConfig)
local AnalyticsEvents = require(script.Parent.AnalyticsEvents) -- design doc 7 "Analytics": never blocks or fails an action
local SquadService = require(script.Parent.SquadService)

local RelayService = {}

RelayService.INVITE_SECONDS = 15 -- the accept card's timeout, as duel invites (RELAY_SPEC 2, proposed)
RelayService.MAX_PLAYERS = 3 -- the host and up to 2 friends (design doc 4.57)
RelayService.SLOT_GAP = 6 -- studs between waiting runners at Track 1's start (proposed)

local clock = os.clock
local notifyOverride, raceNotifyOverride = nil, nil
local remote, npcRemote = nil, nil
local relayOf = {} -- player -> relay (host, accepted and pending players)
local lastMessage = {} -- player -> os.clock of their last remote message
local started = false

local function runnerService()
	return require(script.Parent.RunnerService)
end

-- Seams around the runner (tests replace them; RunnerService otherwise).
RelayService.Hooks = {
	-- a living avatar to seat
	Alive = function(player)
		local character = runnerService().GetCharacter(player)
		local humanoid = character and character.Parent and character:FindFirstChildOfClass("Humanoid")
		return humanoid ~= nil and humanoid.Health > 0
	end,
	Find = function(userId)
		return Players:GetPlayerByUserId(userId)
	end,
	-- holds a fresh runner at cf, the avatar carried (yields)
	Hold = function(player, cf)
		return runnerService().HoldAt(player, cf)
	end,
	-- a held runner with no run, ready for its leg
	Ready = function(player)
		local RunnerService = runnerService()
		return RunnerService.IsAutoRacing(player)
			and RunnerService.GetRunner(player) ~= nil
			and RunnerService.GetRun(player) == nil
	end,
	-- pressed Stop, died or respawned while waiting
	Out = function(player)
		return not runnerService().IsAutoRacing(player)
	end,
	-- starts the leg on the held runner; returns the run or nil
	Run = function(player, options)
		local RaceService = require(script.Parent.RaceService)
		local route = RaceService.GetRoute()
		return route and runnerService().RunHeld(player, route, options) or nil
	end,
	-- back on foot at the walk spawn; Auto does not restart a relay (RELAY_SPEC 2)
	Release = function(player)
		task.spawn(pcall, runnerService().SetAutoRace, player, false)
	end,
	StartCFrame = function(slot)
		local RaceService = require(script.Parent.RaceService)
		local start = RaceService.TrackStartCFrame(1) or runnerService().WalkSpawnCFrame()
		return start * CFrame.new(-RelayService.SLOT_GAP * (slot - 1), 0, 0)
	end,
}

-- Tests: every timer reads this clock. nil restores the real one.
function RelayService.SetClock(fn)
	clock = fn or os.clock
end

-- Tests: fn(player, msg) gets every Remotes.Relay message. nil restores the remote.
function RelayService.SetNotify(fn)
	notifyOverride = fn
end

-- Tests: fn(player, event) gets every NpcRace event of a relay. nil restores the remote.
function RelayService.SetRaceNotify(fn)
	raceNotifyOverride = fn
end

local function isRealPlayer(player)
	return typeof(player) == "Instance" and player:IsA("Player")
end

local function userIdOf(player)
	if isRealPlayer(player) then
		return player.UserId
	end
	return typeof(player) == "Instance" and player:GetAttribute("UserId") or nil
end

local function notify(player, msg)
	if notifyOverride then
		notifyOverride(player, msg)
	elseif remote and isRealPlayer(player) and player.Parent then
		remote:FireClient(player, msg)
	end
end

local function raceNotify(player, event)
	if raceNotifyOverride then
		raceNotifyOverride(player, event)
	elseif npcRemote and isRealPlayer(player) and player.Parent then
		npcRemote:FireClient(player, event)
	end
end

local function ids(list)
	local out = {}
	for _, p in list do
		table.insert(out, userIdOf(p))
	end
	return out
end

local function pendingList(relay)
	local list = {}
	for p in relay.Pending do
		table.insert(list, p)
	end
	table.sort(list, function(x, y)
		return relay.Pending[x] < relay.Pending[y]
	end)
	return list
end

local function sendLobby(relay)
	local msg =
		{ Kind = "Lobby", Host = userIdOf(relay.Host), Players = ids(relay.Players), Pending = ids(pendingList(relay)) }
	for _, p in relay.Players do
		notify(p, msg)
	end
end

local function clearAttributes(player)
	for _, name in { "RelayState", "RelayHost", "RelayLeg", "RelayLegs", "RelayActive" } do
		player:SetAttribute(name, nil)
	end
end

-- The DUEL_SPEC 2 busy check: loaded, RaceEvent Off, not auto racing, in no duel, boss event, relay or Travelling.
local function free(player)
	if typeof(player) ~= "Instance" or not player.Parent then
		return false
	end
	if player:GetAttribute("DataLoaded") ~= true or player:GetAttribute("DataFailed") == true then
		return false
	end
	if player:GetAttribute("Travelling") == true or player:GetAttribute("BossEvent") == true then
		return false
	end
	if player:GetAttribute("DuelActive") == true or player:GetAttribute("AutoRacing") == true then
		return false
	end
	if player:GetAttribute("RaceEvent") ~= "Off" then
		return false
	end
	local DuelService = require(script.Parent.DuelService)
	if DuelService.StateOf(player) ~= "None" then
		return false
	end
	return RelayService.Hooks.Alive(player) == true
end

function RelayService.StateOf(player)
	local relay = relayOf[player]
	if not relay then
		return "None"
	end
	if relay.Pending[player] or (relay.Responding and relay.Responding[player]) then
		return "Invited"
	end
	return relay.State
end

-- Tests: the relay `player` is in, or nil.
function RelayService.Get(player)
	return relayOf[player]
end

-- Drops the relay table from every player it names.
local function dissolve(relay)
	for p, r in relayOf do
		if r == relay then
			relayOf[p] = nil
			clearAttributes(p)
		end
	end
	relay.Gone = true
end

-- A lobby with no accepted and no pending friend closes; `reason` tells the host.
local function closeIfEmpty(relay, reason)
	if
		relay.State == "Lobby"
		and #relay.Players <= 1
		and next(relay.Pending) == nil
		and next(relay.Responding or {}) == nil
	then
		dissolve(relay)
		if reason then
			notify(relay.Host, { Kind = "Closed", Reason = reason })
		end
		return true
	end
	return false
end

-- The host invites a friend. Returns true, or false and the reason (told to the host as Closed).
function RelayService.Invite(host, target)
	local function refuse(reason)
		notify(host, { Kind = "Closed", Reason = reason })
		return false, reason
	end
	if typeof(target) ~= "Instance" or target == host then
		return false, "Self"
	end
	local relay = relayOf[host]
	if relay and (relay.Host ~= host or relay.State ~= "Lobby") then
		return false, "NotHost" -- only a host in a lobby invites
	end
	-- every invite checks the host too: a host whose lobby is open counts as free, but not one who started a solo
	-- run, a duel or a boss event since (free() does not read the host's own RelayState)
	if not free(host) then
		return refuse("Busy")
	end
	if relay then
		local count = #relay.Players
		for _ in relay.Pending do
			count += 1
		end
		if count >= RelayService.MAX_PLAYERS then
			return refuse("Full")
		end
	end
	if relayOf[target] or target:GetAttribute("RelayState") ~= nil or not free(target) then
		return refuse("Busy")
	end
	local before = relay
	if not SquadService.IsFriend(host, target) then -- yields: check the state again after
		return refuse("NotFriend")
	end
	relay = relayOf[host]
	-- the host may have joined (or lost) a lobby while the check yielded: only the host's own lobby takes invites
	if relay ~= before or (relay and relay.Host ~= host) then
		return refuse("Busy")
	end
	if relayOf[target] or not free(target) or (relay and (relay.Gone or relay.State ~= "Lobby")) then
		return refuse("Busy")
	end
	if not relay then
		if not free(host) then
			return refuse("Busy")
		end
		relay = {
			Host = host,
			Players = { host },
			Pending = {},
			State = "Lobby",
			Won = 0,
			Banked = {},
			Order = {},
			Left = {},
			Responding = {}, -- player -> true while their accept is being checked (busy for other invites)
			Finished = {}, -- player -> true once RelayFinished was sent for them
		}
		relayOf[host] = relay
		host:SetAttribute("RelayState", "Lobby")
		host:SetAttribute("RelayHost", userIdOf(host))
	end
	relay.Pending[target] = clock()
	relayOf[target] = relay
	notify(target, { Kind = "Invited", Host = userIdOf(host), Seconds = RelayService.INVITE_SECONDS })
	sendLobby(relay)
	return true
end

-- The invited player's answer.
function RelayService.Respond(player, accept)
	local relay = relayOf[player]
	if type(accept) ~= "boolean" or not relay or not relay.Pending[player] or relay.State ~= "Lobby" then
		return false, "NoInvite"
	end
	relay.Pending[player] = nil
	if not accept then
		relayOf[player] = nil
		if not closeIfEmpty(relay, "Declined") then
			notify(relay.Host, { Kind = "Closed", Reason = "Declined" })
			sendLobby(relay)
		end
		return true
	end
	-- relayOf[player] stays this relay while the check yields, so no other invite lands meanwhile
	relay.Responding[player] = true
	local friend = SquadService.IsFriend(relay.Host, player) -- yields: the state is read again after
	relay.Responding[player] = nil
	local mine = relayOf[player] == relay
	if mine then
		relayOf[player] = nil
	end
	if not mine or relay.Gone or relay.State ~= "Lobby" then
		notify(player, { Kind = "Closed", Reason = "Ended" })
		if not relay.Gone then
			closeIfEmpty(relay, nil)
		end
		return false, "Ended"
	end
	if not friend then
		notify(player, { Kind = "Closed", Reason = "NotFriend" })
		notify(relay.Host, { Kind = "Closed", Reason = "NotFriend" })
		if not closeIfEmpty(relay, nil) then
			sendLobby(relay)
		end
		return false, "NotFriend"
	end
	if not free(player) or #relay.Players >= RelayService.MAX_PLAYERS then
		notify(player, { Kind = "Closed", Reason = "Busy" })
		closeIfEmpty(relay, "Busy")
		if not relay.Gone then
			sendLobby(relay)
		end
		return false, "Busy"
	end
	table.insert(relay.Players, player)
	relayOf[player] = relay
	player:SetAttribute("RelayState", "Lobby")
	player:SetAttribute("RelayHost", userIdOf(relay.Host))
	sendLobby(relay)
	return true
end

local startLeg -- forward declaration

-- RelayFinished once for each relay player, when their relay ends for them (RELAY_SPEC 3)
local function finishedFor(relay, player)
	if relay.Finished[player] then
		return
	end
	relay.Finished[player] = true
	AnalyticsEvents.RelayFinished(player, relay.Won)
end

-- Ends the run: Result to every player still in it, attributes cleared, everyone back to the spawn. `how` "Lost" or
-- "Failed" (a track that failed to build, or no player could be seated; RELAY_SPEC 6) or nil (the last team tired).
local function finish(relay, how)
	if relay.Gone then
		return
	end
	local members = table.clone(relay.Players)
	dissolve(relay) -- attributes cleared before the Result (RELAY_SPEC 6); the end Result has no Out
	for _, p in members do
		notify(p, {
			Kind = "Result",
			Won = relay.Won,
			Banked = relay.Banked[p] or 0,
			Lost = how == "Lost",
			Failed = how == "Failed" or nil,
		})
		raceNotify(p, { Type = "Stop" })
		finishedFor(relay, p)
		RelayService.Hooks.Release(p)
	end
end

-- Takes `player` out of a running relay (Stop, death, leaving): their Result at once unless they left the server.
local function dropRunning(relay, player, left)
	local i = table.find(relay.Players, player)
	if not i then
		return
	end
	table.remove(relay.Players, i)
	relayOf[player] = nil
	clearAttributes(player) -- before the Result, so a client may read either first (RELAY_SPEC 6)
	finishedFor(relay, player)
	if not left then
		local msg = { Kind = "Result", Won = relay.Won, Banked = relay.Banked[player] or 0, Lost = false, Out = true }
		notify(player, msg)
		raceNotify(player, { Type = "Stop" })
	end
end

local function setRunning(relay)
	for _, p in relay.Players do
		p:SetAttribute("RelayState", "Running")
		p:SetAttribute("RelayHost", userIdOf(relay.Host))
		p:SetAttribute("RelayLegs", relay.Legs)
		p:SetAttribute("RelayLeg", relay.Leg)
		p:SetAttribute("RelayActive", relay.Active and userIdOf(relay.Active) or nil)
	end
end

-- Holds `player`'s runner at their slot of Track 1's start (yields in RunnerService).
local function hold(relay, player)
	relay.Holding[player] = true
	local ok, err = pcall(RelayService.Hooks.Hold, player, RelayService.Hooks.StartCFrame(relay.Slot[player] or 1))
	relay.Holding[player] = nil
	if not ok then
		warn("RelayService: hold failed: " .. tostring(err))
	end
	relay.HoldDone = relay.HoldDone or {}
	relay.HoldDone[player] = true
	-- the relay ended (or dropped this player) while the hold was in flight: back on foot now
	if relay.Gone or not table.find(relay.Players, player) then
		RelayService.Hooks.Release(player)
	end
end

-- The leg after a leg ended: `state` from RaceService (nil for the first leg).
local function onLegOver(relay, run, state, reason)
	if relay.Gone or relay.Run ~= run then
		return
	end
	local runner = relay.Active
	relay.Run, relay.Active = nil, nil
	if reason == "Lost" or reason == "Failed" then
		finish(relay, reason)
		return
	end
	relay.LastHandoff = state
	if reason == "Stopped" then
		dropRunning(relay, runner, relay.Left[runner] == true or runner.Parent == nil)
	end
	if startLeg(relay, relay.Order[runner] + 1, state) then
		if reason == "Exhausted" and table.find(relay.Players, runner) then
			task.spawn(hold, relay, runner) -- a spectator again until the end
		end
		return
	end
	if reason == "Exhausted" then
		run:PayShareAll() -- the last team tired: the exhausted share to every relay player (design doc 4.57)
	end
	finish(relay, nil)
end

-- Starts the first ready player's leg from leg order `from` on. True if one started.
function startLeg(relay, from, state)
	for leg = from, relay.Legs do
		local player = relay.Leg_[leg]
		if player and table.find(relay.Players, player) and RelayService.Hooks.Ready(player) then
			relay.Leg, relay.Active = leg, player
			local ctx = { Resume = state }
			function ctx.Members()
				return table.clone(relay.Players)
			end
			function ctx.Emit(event)
				for _, p in relay.Players do
					raceNotify(p, event)
				end
			end
			function ctx.Paid(p, amount)
				relay.Banked[p] = (relay.Banked[p] or 0) + amount
			end
			function ctx.Won()
				relay.Won += 1
			end
			local run
			function ctx.LegOver(endedRun, legState, reason)
				if relay.Run == true then
					-- the leg ended before Hooks.Run returned it: kept and handled once the run is known
					relay.EarlyLegOver = { legState, reason }
					return
				end
				onLegOver(relay, endedRun, legState, reason)
			end
			setRunning(relay)
			local msg = { Kind = "Handoff", Leg = leg, Legs = relay.Legs, Player = userIdOf(player) }
			for _, p in relay.Players do
				notify(p, msg)
			end
			relay.Run = true -- a leg is starting; a LegOver meanwhile waits in relay.EarlyLegOver
			relay.EarlyLegOver = nil
			local ok, result = pcall(RelayService.Hooks.Run, player, {
				Npc = true,
				Loop = true,
				PowerUps = true,
				Relay = ctx,
			})
			run = ok and result or nil
			local early = relay.EarlyLegOver
			relay.EarlyLegOver = nil
			if run then
				if relay.Run == true then
					relay.Run = run
				end
				if early then
					onLegOver(relay, run, early[1], early[2])
				elseif relay.Gone or not table.find(relay.Players, player) then
					-- the player left while their leg was being created (Leave dropped them as a waiting player, or the
					-- relay ended): their run is ended as the leave path ends one, not attached. Its LegOver ("Stopped")
					-- starts the next player's leg; in an ended relay it does nothing.
					local stopped, err = pcall(run.Destroy, run)
					if not stopped then
						warn("RelayService: run stop failed: " .. tostring(err))
					end
					if player.Parent ~= nil then
						RelayService.Hooks.Release(player)
					end
				end
				return true
			end
			warn("RelayService: leg failed to start: " .. tostring(result))
			relay.Run, relay.Active = nil, nil
		end
	end
	return false
end

-- The host starts the run (needs at least 1 accepted friend).
function RelayService.Launch(host)
	local relay = relayOf[host]
	if not relay or relay.Host ~= host or relay.State ~= "Lobby" then
		return false, "NotHost"
	end
	-- members who stopped being free (a solo run, a duel, a boss event) or friends lose their slot
	local friends = {}
	for i = 2, #relay.Players do
		friends[relay.Players[i]] = SquadService.IsFriend(host, relay.Players[i]) -- yields
	end
	if relay.Gone or relay.State ~= "Lobby" then
		return false, "Ended"
	end
	for i = #relay.Players, 2, -1 do
		local p = relay.Players[i]
		local friend = friends[p]
		if friend == nil then
			friend = SquadService.IsFriend(host, p) -- joined while the checks above yielded
		end
		if not friend or not free(p) then
			table.remove(relay.Players, i)
			if relayOf[p] == relay then
				relayOf[p] = nil
			end
			clearAttributes(p)
			notify(p, { Kind = "Closed", Reason = friend and "Busy" or "NotFriend" })
		end
	end
	if not free(host) then
		sendLobby(relay)
		return false, "Busy"
	end
	if #relay.Players < 2 then
		sendLobby(relay)
		return false, "NoFriends"
	end
	-- pending invites end with the start
	for p in relay.Pending do
		if relayOf[p] == relay then
			relayOf[p] = nil
		end
		notify(p, { Kind = "Closed", Reason = "Ended" })
	end
	table.clear(relay.Pending)
	relay.State = "Running"
	relay.Legs, relay.Leg = #relay.Players, 1
	relay.Leg_, relay.Slot, relay.Holding = {}, {}, {}
	for leg, p in relay.Players do
		relay.Leg_[leg] = p
		relay.Order[p] = leg
		relay.Slot[p] = leg
		relay.Banked[p] = 0
		AnalyticsEvents.RelayStarted(p, relay.Legs)
	end
	setRunning(relay)
	-- Everyone is held at the start. The first leg goes to the first player in leg order who is seated, once every
	-- earlier player's hold has finished (normally the host; a failed hold passes it on).
	relay.HoldDone = {}
	local function tryFirstLeg()
		if relay.Gone or relay.Run ~= nil or relay.Active ~= nil or relay.FirstStarted then
			return
		end
		for leg = 1, relay.Legs do
			local p = relay.Leg_[leg]
			if p and table.find(relay.Players, p) then
				if not relay.HoldDone[p] then
					return -- an earlier player is still being seated
				end
				if RelayService.Hooks.Ready(p) then
					relay.FirstStarted = true
					if not startLeg(relay, leg, nil) then
						finish(relay, "Failed") -- no leg ever ran (RELAY_SPEC 6)
					end
					return
				end
			end
		end
		relay.FirstStarted = true
		finish(relay, "Failed") -- nobody could be seated: the relay never ran (RELAY_SPEC 6)
	end
	for _, p in table.clone(relay.Players) do
		task.spawn(function()
			hold(relay, p)
			tryFirstLeg()
		end)
	end
	return true
end

-- Leaving the lobby or the run (the remote's "Leave", or a player who left the server with `left`).
function RelayService.Leave(player, left)
	local relay = relayOf[player]
	if not relay then
		return false
	end
	if relay.Pending[player] or relay.Responding[player] then
		relay.Pending[player] = nil
		relay.Responding[player] = nil
		relayOf[player] = nil
		if not closeIfEmpty(relay, "Declined") then
			sendLobby(relay)
		end
		return true
	end
	if relay.State == "Lobby" then
		if player == relay.Host then
			local others = {}
			for p, r in relayOf do
				if r == relay and p ~= player then
					table.insert(others, p)
				end
			end
			dissolve(relay)
			for _, p in others do
				notify(p, { Kind = "Closed", Reason = "HostLeft" })
			end
		else
			local i = table.find(relay.Players, player)
			if i then
				table.remove(relay.Players, i)
			end
			relayOf[player] = nil
			clearAttributes(player)
			if not closeIfEmpty(relay, nil) then
				sendLobby(relay)
			end
		end
		return true
	end
	-- Running: the active player's run stops (its LegOver skips to the next); a waiting player is dropped
	if relay.Active == player and type(relay.Run) == "table" then
		relay.Left[player] = left == true
		local ok, err = pcall(relay.Run.Destroy, relay.Run) -- its LegOver drops this player and starts the next leg
		if not ok then
			warn("RelayService: run stop failed: " .. tostring(err))
		end
		if relayOf[player] == relay then
			dropRunning(relay, player, left)
		end
		if not left then
			RelayService.Hooks.Release(player)
		end
	else
		dropRunning(relay, player, left)
		if not left then
			RelayService.Hooks.Release(player)
		end
		if #relay.Players == 0 then
			finish(relay, nil)
		end
	end
	return true
end

-- Invite timeouts; waiting players who pressed Stop or died are skipped.
function RelayService.Tick()
	if next(relayOf) == nil then
		return
	end
	local now = clock()
	local seen = {}
	for _, relay in table.clone(relayOf) do
		if not seen[relay] and not relay.Gone then
			seen[relay] = true
			if relay.State == "Lobby" then
				for p, at in table.clone(relay.Pending) do
					if now - at >= RelayService.INVITE_SECONDS then
						relay.Pending[p] = nil
						if relayOf[p] == relay then
							relayOf[p] = nil
						end
						notify(p, { Kind = "Closed", Reason = "Timeout" })
						if not closeIfEmpty(relay, "Timeout") then
							notify(relay.Host, { Kind = "Closed", Reason = "Timeout" })
							sendLobby(relay)
						end
					end
				end
			elseif relay.State == "Running" then
				for _, p in table.clone(relay.Players) do
					if p ~= relay.Active and not relay.Holding[p] and RelayService.Hooks.Out(p) then
						dropRunning(relay, p, false)
					end
				end
				if #relay.Players == 0 then
					finish(relay, nil)
				end
			end
		end
	end
end

function RelayService.PlayerLeft(player)
	lastMessage[player] = nil
	RelayService.Leave(player, true)
	-- an invite this player sent or was sent is gone with them
	relayOf[player] = nil
end

-- Remotes.Relay: FireServer(action, value), rate-limited like Duel (RELAY_SPEC 6).
function RelayService.OnRemote(player, action, value)
	local at = clock()
	if lastMessage[player] and at - lastMessage[player] < DuelConfig.REMOTE_INTERVAL then
		return
	end
	lastMessage[player] = at
	if action == "Invite" and type(value) == "number" then
		local target = RelayService.Hooks.Find(value)
		if target then
			RelayService.Invite(player, target)
		else
			notify(player, { Kind = "Closed", Reason = "Busy" }) -- not in this server
		end
	elseif action == "Respond" and type(value) == "boolean" then
		RelayService.Respond(player, value)
	elseif action == "Start" then
		RelayService.Launch(player)
	elseif action == "Leave" then
		RelayService.Leave(player)
	end
end

-- Tests: forgets every relay.
function RelayService.Reset()
	table.clear(relayOf)
	table.clear(lastMessage)
end

function RelayService.Start()
	if started then
		return
	end
	started = true
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	remote = remotes:FindFirstChild("Relay")
	if not remote then
		remote = Instance.new("RemoteEvent")
		remote.Name = "Relay"
		remote.Parent = remotes
	end
	npcRemote = remotes:FindFirstChild("NpcRace")
	remote.OnServerEvent:Connect(RelayService.OnRemote)
	Players.PlayerRemoving:Connect(RelayService.PlayerLeft)
	RunService.Heartbeat:Connect(RelayService.Tick)
end

return RelayService
