--!nonstrict
-- Offline test of Client/AudioMoments (docs/AUDIO_SPEC.md 4.2 and 4.3), with stubbed services and a fake UiFeedback that
-- records plays. Checks: no wind or steps while the local runner stands or is not there; RaceRunWind starts once while
-- it runs, its pitch and RaceRun group volume rise with RunSpeed and stay in range; RaceStep comes faster at a higher
-- speed; another player's runner is silent; a boss event or the run's end stops the wind (with a fade); MetaStarUp plays
-- only when a Copies star level goes up, and waits for the roll to finish; MetaBadge plays on Remotes.BadgeAwarded.
-- Run from the repo root: `lune run tools/lune/audio_moments_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd
local SOURCE = fs.readFile(ROOT .. "/src/client/AudioMoments.client.luau")

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail ~= nil and tostring(detail) or ""))
	end
end

local function signal()
	local s = { handlers = {} }
	function s:Connect(fn)
		table.insert(self.handlers, fn)
		return { Disconnect = function() end }
	end
	function s:Fire(...)
		for _, fn in self.handlers do
			fn(...)
		end
	end
	return s
end

-- A fake Instance with attributes and per-attribute changed signals
local function object(name, attrs)
	local o = { Name = name, attrs = attrs or {}, changed = {}, Parent = true, children = {}, ChildAdded = signal() }
	function o:GetAttribute(n)
		return self.attrs[n]
	end
	function o:SetAttribute(n, v)
		self.attrs[n] = v
		if self.changed[n] then
			self.changed[n]:Fire()
		end
	end
	function o:GetAttributeChangedSignal(n)
		self.changed[n] = self.changed[n] or signal()
		return self.changed[n]
	end
	function o:IsDescendantOf()
		return self.Parent ~= nil
	end
	function o:GetChildren()
		return self.children
	end
	return o
end

local player = object("LocalPlayer")
player.UserId = 7
local gachaData = object("GachaData")
local heartbeat = signal()
local tagged = {}
local plays, stops, groupVolumes = {}, {}, {}
local rollPhase = "Idle"
local sleepers = {}

local fakeFeedback = {
	Play = function(cue)
		table.insert(plays, cue)
		if cue == "RaceRunWind" then
			return { Name = cue, Parent = true, PlaybackSpeed = 1 }
		end
		return { Name = cue, Parent = true }
	end,
	Stop = function(sound, fade)
		table.insert(stops, { Sound = sound, Fade = fade })
		sound.Parent = nil
	end,
	SetGroupVolume = function(name, v)
		groupVolumes[name] = v
	end,
	RollPhase = function()
		return rollPhase
	end,
}
function player:WaitForChild(n)
	assert(n == "GachaData", n)
	return gachaData
end

local badgeRemote = { OnClientEvent = signal() }
local remotes = {
	WaitForChild = function(_, n)
		assert(n == "BadgeAwarded", n)
		return badgeRemote
	end,
}

local thresholds = { 5, 15, 40, 100, 250 }
local shared = {
	RaceConfig = { MAX_CRUISE = 800 },
	StarConfig = {
		StarLevel = function(copies)
			local stars = 0
			for i, need in thresholds do
				if type(copies) == "number" and copies >= need then
					stars = i
				end
			end
			return stars
		end,
	},
}
local services = {
	CollectionService = {
		GetTagged = function(_, tag)
			assert(tag == "RunnerRig", tag)
			return tagged
		end,
	},
	Players = { LocalPlayer = player },
	ReplicatedStorage = {
		WaitForChild = function(_, n)
			if n == "Remotes" then
				return remotes
			end
			assert(n == "Shared", n)
			return {
				WaitForChild = function(_, m)
					return shared[m]
				end,
			}
		end,
	},
	RunService = { Heartbeat = heartbeat },
}
local env = setmetatable({
	game = {
		GetService = function(_, n)
			return services[n]
		end,
	},
	workspace = {},
	script = {
		Parent = {
			WaitForChild = function(_, n)
				assert(n == "UiFeedback", n)
				return fakeFeedback
			end,
		},
	},
	require = function(m)
		return m
	end,
	task = {
		spawn = function(fn, ...)
			local co = coroutine.create(fn)
			assert(coroutine.resume(co, ...))
		end,
		wait = function()
			table.insert(sleepers, coroutine.running())
			coroutine.yield()
		end,
	},
	os = {
		clock = function()
			return 0
		end,
	},
}, { __index = _G })

luau.load(SOURCE, { debugName = "AudioMoments", environment = env })()

local function count(cue, from)
	local n = 0
	for i = from or 1, #plays do
		if plays[i] == cue then
			n += 1
		end
	end
	return n
end
local function run(seconds, dt)
	dt = dt or 1 / 60
	for _ = 1, math.floor(seconds / dt + 0.5) do
		heartbeat:Fire(dt)
	end
end

-- Nothing runs: silence
run(1)
check("idle_no_wind", count("RaceRunWind") == 0, count("RaceRunWind"))
check("idle_no_steps", count("RaceStep") == 0, count("RaceStep"))

-- Another player's runner: still silent
local other = object("Rig", { Owner = 99, RunSpeed = 200 })
table.insert(tagged, other)
run(1)
check("other_runner_silent", count("RaceRunWind") == 0 and count("RaceStep") == 0, #plays)

-- Our runner at a slow pace, then a fast one
local rig = object("Rig", { Owner = 7, RunSpeed = 24 })
table.insert(tagged, rig)
run(0.3) -- the rig look runs every 0.25 s
local from = #plays + 1
run(2)
check("wind_starts_once", count("RaceRunWind") == 1, count("RaceRunWind"))
local slowSteps = count("RaceStep", from)
local slowGain = groupVolumes.RaceRun
rig:SetAttribute("RunSpeed", 800)
from = #plays + 1
run(2)
local fastSteps = count("RaceStep", from)
check("wind_not_restarted", count("RaceRunWind") == 1, count("RaceRunWind"))
check("steps_while_running", slowSteps >= 3, slowSteps)
check("steps_faster_when_fast", fastSteps > slowSteps, ("%d vs %d"):format(fastSteps, slowSteps))
check(
	"group_gain_rises",
	groupVolumes.RaceRun > slowGain,
	("%s vs %s"):format(tostring(groupVolumes.RaceRun), tostring(slowGain))
)
check("group_gain_in_range", slowGain >= 0.3 and groupVolumes.RaceRun <= 1, groupVolumes.RaceRun)

-- A boss event stops the wind with a fade, and steps stop
player:SetAttribute("BossEvent", true)
run(0.1)
check("boss_event_stops_wind", #stops == 1 and (stops[1].Fade or 0) > 0, #stops)
from = #plays + 1
run(1)
check("boss_event_no_steps", count("RaceStep", from) == 0)
player:SetAttribute("BossEvent", nil)
run(0.5)
check("wind_back_after_event", count("RaceRunWind") == 2, count("RaceRunWind"))
-- The run ends: the rig goes
rig.Parent = nil
run(0.5)
check("run_end_stops_wind", #stops == 2, #stops)

-- MetaStarUp: only a star-level rise, after the roll
local entry = object("goku", { Copies = 4 })
gachaData.ChildAdded:Fire(entry)
entry:SetAttribute("Copies", 4)
check("no_star_up_without_change", count("MetaStarUp") == 0)
rollPhase = "Land"
entry:SetAttribute("Copies", 5) -- star 0 -> 1
check("star_up_waits_for_the_roll", count("MetaStarUp") == 0, count("MetaStarUp"))
rollPhase = "Idle"
for _, co in table.clone(sleepers) do
	coroutine.resume(co)
end
check("star_up_after_the_roll", count("MetaStarUp") == 1, count("MetaStarUp"))
entry:SetAttribute("Copies", 9) -- same star level
entry:SetAttribute("Copies", 2) -- Awakening spend lowers it: silent
check("star_up_only_on_rise", count("MetaStarUp") == 1, count("MetaStarUp"))

-- MetaBadge: the server's BadgeAwarded plays it, after the roll that earned it
rollPhase = "Land"
table.clear(sleepers)
badgeRemote.OnClientEvent:Fire("MythicPull")
check("badge_waits_for_the_roll", count("MetaBadge") == 0, count("MetaBadge"))
rollPhase = "Idle"
for _, co in table.clone(sleepers) do
	coroutine.resume(co)
end
check("badge_plays_on_award", count("MetaBadge") == 1, count("MetaBadge"))
badgeRemote.OnClientEvent:Fire("SquadUp")
check("badge_plays_each_award", count("MetaBadge") == 2, count("MetaBadge"))

print(("[AUDIO_MOMENTS] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
