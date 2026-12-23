--!nonstrict
-- Audio moments with no UI of their own (docs/AUDIO_SPEC.md 4.2 and 4.3), display only; every sound goes through
-- Client/UiFeedback (a moment never plays a sound any other way):
-- * RaceRunWind: a loop while the local player's own runner runs (not in a boss event). Its pitch and its RaceRun group's
--   volume follow the runner's RunSpeed on a log scale from SLOW to RaceConfig.MAX_CRUISE (placeholder).
-- * RaceStep_1..5: the local runner's footsteps, quiet, faster with speed (placeholder cadence). Other runners are silent.
-- * MetaStarUp: one of the player's characters went up a Copies star (GachaData.<id>.Copies, Shared/StarConfig), played
--   once the roll that did it has finished (design doc 4.53).
-- * MetaBadge: the server awarded this player a new badge (Remotes.BadgeAwarded, Server/BadgeAwards, design doc 4.51);
--   after the roll that earned it (a Mythic Pull) has finished, as MetaStarUp.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RaceConfig = require(Shared:WaitForChild("RaceConfig"))
local StarConfig = require(Shared:WaitForChild("StarConfig"))
local UiFeedback = require(script.Parent:WaitForChild("UiFeedback"))

local player = Players.LocalPlayer

local RIG_TAG = "RunnerRig" -- Server/RunnerService.RUNNER_TAG: the server rig carries Owner and RunSpeed
local RIG_RECHECK = 0.25 -- s between looks for the local rig
local SLOW = 24 -- studs/s: a Common's Track 1 pace (NpcConfig.BASE_SPEED / 2); the bottom of the scale
local FAST = RaceConfig.MAX_CRUISE
local MIN_SPEED = 1 -- studs/s: slower counts as standing
-- Placeholders (AUDIO_SPEC 4.3): { at SLOW, at FAST }
local WIND_PITCH = { 0.85, 1.25 }
local WIND_GAIN = { 0.45, 1 } -- the RaceRun group's volume (the loop's own Volume is the bank's)
local STEP_RATE = { 2.2, 5.5 } -- footsteps per second
local WIND_FADE = 0.4 -- s
local STAR_WAIT = 8 -- s at most for the roll to finish before MetaStarUp plays anyway

local function lerp(range, t)
	return range[1] + (range[2] - range[1]) * t
end

-- 0 at SLOW (or slower), 1 at FAST
local function speedScale(speed)
	return math.clamp(math.log(math.max(speed, SLOW) / SLOW) / math.log(FAST / SLOW), 0, 1)
end

local function localRig()
	for _, rig in CollectionService:GetTagged(RIG_TAG) do
		if rig:GetAttribute("Owner") == player.UserId and rig:IsDescendantOf(workspace) then
			return rig
		end
	end
	return nil
end

local rig, recheck = nil, 0
local wind, stepClock = nil, 0
RunService.Heartbeat:Connect(function(dt)
	recheck -= dt
	if recheck <= 0 then
		recheck = RIG_RECHECK
		rig = localRig()
	end
	local speed = rig and rig.Parent and tonumber(rig:GetAttribute("RunSpeed")) or 0
	if speed <= MIN_SPEED or player:GetAttribute("BossEvent") == true then
		if wind then
			UiFeedback.Stop(wind, WIND_FADE)
			wind = nil
		end
		stepClock = 0
		return
	end
	local t = speedScale(speed)
	if not (wind and wind.Parent) then
		wind = UiFeedback.Play("RaceRunWind") -- nil until the bank has loaded (or while its id is empty)
	end
	if wind then
		wind.PlaybackSpeed = lerp(WIND_PITCH, t)
	end
	UiFeedback.SetGroupVolume("RaceRun", lerp(WIND_GAIN, t))
	stepClock += dt * lerp(STEP_RATE, t)
	if stepClock >= 1 then
		stepClock -= math.floor(stepClock)
		UiFeedback.Play("RaceStep")
	end
end)

-- MetaStarUp ------------------------------------------------------------------------------------------------------------
local levels = setmetatable({}, { __mode = "k" })
local function afterRoll(cue)
	local deadline = os.clock() + STAR_WAIT
	while UiFeedback.RollPhase() ~= "Idle" and os.clock() < deadline do
		task.wait(0.2)
	end
	UiFeedback.Play(cue)
end
local function starUp()
	afterRoll("MetaStarUp")
end
local function watch(entry)
	levels[entry] = StarConfig.StarLevel(entry:GetAttribute("Copies"))
	entry:GetAttributeChangedSignal("Copies"):Connect(function()
		local old, new = levels[entry], StarConfig.StarLevel(entry:GetAttribute("Copies"))
		levels[entry] = new
		if old and new > old then
			task.spawn(starUp)
		end
	end)
end
task.spawn(function()
	local data = player:WaitForChild("GachaData", 60)
	if not data then
		return
	end
	for _, entry in data:GetChildren() do
		watch(entry)
	end
	data.ChildAdded:Connect(watch)
end)

-- MetaBadge -------------------------------------------------------------------------------------------------------------
task.spawn(function()
	local remotes = ReplicatedStorage:WaitForChild("Remotes", 60)
	local remote = remotes and remotes:WaitForChild("BadgeAwarded", 60)
	if not remote then
		return
	end
	remote.OnClientEvent:Connect(function()
		task.spawn(afterRoll, "MetaBadge")
	end)
end)
