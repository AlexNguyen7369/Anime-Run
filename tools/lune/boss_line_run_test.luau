--!nonstrict
-- Offline test of Client/BossLineRun (design doc 4.37, docs/BOSS_EVENT_SPEC.md "Line run"), drawn from replicated
-- attributes: BossLine (the line's slots, front first) and BossTeam (the character id per slot).
--   First sight of a line (the hand-over from BossPrepRun): one rig per slot behind the front, wearing that slot's
--     character, the front's own slot never (the held runner draws it); no smoke. A slot with no known character: no rig.
--   Each frame every rig is posed, the i-th of the line TEAM_GAP * (i - 1) behind the drawn distance.
--   A slot leaves the line: its rig goes, with one smoke puff; the rigs that stay are not rebuilt. The line closes up
--     gradually (CLOSE_RATE), not in one jump. The front leaves: the held copy smokes, and the rig of the slot that
--     became the front goes (the held body wears it).
--   The refill (from an empty line): the rigs and the held copy come back, each with a small puff.
--   Cleanup: every rig goes when this player's BossEvent ends, when a player's run ends (RunOf nil), and when they leave.
-- BossLineRun runs with stubbed services and siblings (BossTeamRig, RunnerVisual, PathDriver), a translation-only
-- CFrame and a manual clock; the render step is driven by the test.
-- Run from the repo root: `lune run tools/lune/boss_line_run_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd
local SOURCE = fs.readFile(ROOT .. "/src/client/BossLineRun.client.luau")
local GAP = 4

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

local Vector3
local V = {}
V.__add = function(a, b)
	return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V.__sub = function(a, b)
	return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
V.__mul = function(a, k)
	return Vector3.new(a.X * k, a.Y * k, a.Z * k)
end
V.__index = {
	Dot = function(a, b)
		return a.X * b.X + a.Y * b.Y + a.Z * b.Z
	end,
}
Vector3 = {
	new = function(x, y, z)
		return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V)
	end,
}
Vector3.zero = Vector3.new(0, 0, 0)
local CFrame
local C = {}
C.__mul = function(a, b)
	return CFrame.at(a.Position + b.Position)
end
C.__add = function(a, v)
	return CFrame.at(a.Position + v)
end
CFrame = {
	at = function(p)
		return setmetatable({ Position = p, RightVector = Vector3.new(0, 0, 1) }, C)
	end,
	new = function(x, y, z)
		return CFrame.at(Vector3.new(x, y, z))
	end,
}

local function newPlayer(name, attrs)
	local p = { Name = name, attrs = attrs or {} }
	function p.GetAttribute(_, n)
		return p.attrs[n]
	end
	return p
end

local function load()
	local me = newPlayer("Me", { BossEvent = true })
	local others = {}
	local removing = signal()
	local renderFn
	local now = 0
	local log = { smoke = {}, made = {}, poses = {} }
	local runs = {} -- player -> { server, route } or nil
	local ROUTE = { Wps = {}, Arc = { 0, 1000 }, Closed = false }
	local function makeRig(who, slot, id)
		local rig = { who = who, slot = slot, id = id, destroyed = false }
		local torso = { Position = Vector3.new(slot, 0, 0) }
		function rig.FindFirstChild(_, n)
			return n == "Torso" and torso or nil
		end
		function rig.Destroy()
			rig.destroyed = true
		end
		return rig
	end
	local held = {}
	local BossTeamRig = {
		TEAM_GAP = GAP,
		RunOf = function(who)
			local r = runs[who]
			if r then
				return r.server, ROUTE
			end
			return nil
		end,
		New = function(who, slot, id)
			local rig = makeRig(who, slot, id)
			table.insert(log.made, rig)
			return rig
		end,
		HeldCopy = function(who)
			held[who] = held[who] or makeRig(who, 0, "held")
			return held[who]
		end,
		Smoke = function(pos, small)
			table.insert(log.smoke, { pos = pos, small = small == true })
		end,
	}
	local RunnerVisual = {
		Advance = function(phase)
			return phase
		end,
		Pose = function(rig, root)
			log.poses[rig] = root.Position.X
		end,
		PoseDash = function() end,
	}
	local shared = {
		CharacterCatalog = {
			Get = function(id)
				return (id == "a" or id == "b" or id == "c" or id == "d") and { Id = id } or nil
			end,
		},
		-- distance along X, so a pose's X is the distance it was asked for
		PathDriver = {
			PoseAt = function(_, _, dist)
				return CFrame.new(dist, 0, 0), 1
			end,
		},
		RunnerFactory = { HIP_HEIGHT = 0 },
	}
	local siblings = { BossTeamRig = BossTeamRig, RunnerVisual = RunnerVisual }
	local services = {
		Players = {
			LocalPlayer = me,
			PlayerRemoving = removing,
			GetPlayers = function()
				local list = { me }
				for _, o in others do
					table.insert(list, o)
				end
				return list
			end,
		},
		ReplicatedStorage = {
			WaitForChild = function(_, n)
				assert(n == "Shared", n)
				return {
					WaitForChild = function(_, m)
						return shared[m]
					end,
				}
			end,
		},
		RunService = {
			BindToRenderStep = function(_, _, _, fn)
				renderFn = fn
			end,
		},
	}
	local env = setmetatable({
		game = {
			GetService = function(_, n)
				return services[n]
			end,
		},
		script = { Parent = {
			WaitForChild = function(_, n)
				return siblings[n]
			end,
		} },
		require = function(m)
			return m
		end,
		Vector3 = Vector3,
		CFrame = CFrame,
		Enum = { RenderPriority = { Camera = { Value = 200 } } },
		os = setmetatable({
			clock = function()
				return now
			end,
		}, { __index = os }),
	}, { __index = _G })
	luau.load(SOURCE, { debugName = "BossLineRun", environment = env })()

	local api = { me = me, log = log, held = held }
	function api.run(who, distance, speed)
		local server = newPlayer("server", { RunDistance = distance or 100, RunSpeed = speed or 0 })
		runs[who] = { server = server }
	end
	function api.stopRun(who)
		runs[who] = nil
	end
	function api.step(dt)
		now += dt or 0.1
		renderFn()
	end
	function api.add(p)
		table.insert(others, p)
	end
	function api.leave(p)
		for i, o in others do
			if o == p then
				table.remove(others, i)
			end
		end
		removing:Fire(p)
	end
	function api.live(who)
		local out = {}
		for _, rig in log.made do
			if rig.who == (who or me) and not rig.destroyed then
				out[rig.slot] = rig
			end
		end
		return out
	end
	function api.liveCount(who)
		local n = 0
		for _ in api.live(who) do
			n += 1
		end
		return n
	end
	return api
end

-- First sight, posing, a slot leaving, closing up, the front leaving
do
	local v = load()
	v.me.attrs.BossTeam = "a,b,c,zzz"
	v.me.attrs.BossLine = "1,2,3,4"
	v.run(v.me, 100, 0)
	v.step()
	local live = v.live()
	check("rigs_behind_front_only", live[1] == nil and live[2] ~= nil and live[3] ~= nil, v.liveCount())
	check("rig_wears_slot_character", live[2] and live[2].id == "b" and live[3] and live[3].id == "c")
	check("unknown_character_no_rig", live[4] == nil)
	check("first_sight_no_smoke", #v.log.smoke == 0, #v.log.smoke)
	check("second_in_line_one_gap_back", v.log.poses[live[2]] == 100 - GAP, v.log.poses[live[2]])
	check("third_in_line_two_gaps_back", v.log.poses[live[3]] == 100 - 2 * GAP, v.log.poses[live[3]])

	-- slot 2 leaves: its rig goes with one puff; slot 3's rig stays (not rebuilt) and closes up gradually
	local rig3 = live[3]
	v.me.attrs.BossLine = "1,3,4"
	v.step(0.05)
	check("left_slot_rig_destroyed", live[2].destroyed == true)
	check("left_slot_one_smoke", #v.log.smoke == 1 and v.log.smoke[1].small == false, #v.log.smoke)
	check("staying_rig_not_rebuilt", v.live()[3] == rig3 and not rig3.destroyed)
	local mid = 100 - v.log.poses[rig3]
	check("closes_up_gradually", mid < 2 * GAP and mid > GAP, mid)
	for _ = 1, 40 do
		v.step(0.1)
	end
	check("closed_up_to_one_gap", math.abs((100 - v.log.poses[rig3]) - GAP) < 0.01, 100 - v.log.poses[rig3])

	-- the front leaves: the held copy smokes, slot 3 is the new front and its rig goes
	local smokes = #v.log.smoke
	v.me.attrs.BossLine = "3,4"
	v.step()
	check("front_left_held_copy_smokes", #v.log.smoke == smokes + 1, #v.log.smoke - smokes)
	check("new_front_rig_destroyed", rig3.destroyed == true and v.liveCount() == 0, v.liveCount())
end

-- The refill from an empty line: rigs and the held copy come back, each with a small puff
do
	local v = load()
	v.me.attrs.BossTeam = "a,b,c"
	v.me.attrs.BossLine = "1,2,3"
	v.run(v.me)
	v.step()
	v.me.attrs.BossLine = ""
	v.step()
	check("empty_line_no_rigs", v.liveCount() == 0, v.liveCount())
	local smokes = #v.log.smoke
	v.me.attrs.BossLine = "1,2,3"
	v.step()
	check("refill_rigs_back", v.liveCount() == 2, v.liveCount())
	local small = 0
	for i = smokes + 1, #v.log.smoke do
		small += v.log.smoke[i].small and 1 or 0
	end
	check("refill_small_puffs_rigs_and_held", small == 3, small)
end

-- Cleanup: event end, run end, leaving
do
	local v = load()
	local other = newPlayer("Other", { BossTeam = "a,b", BossLine = "1,2" })
	v.add(other)
	v.me.attrs.BossTeam = "a,b"
	v.me.attrs.BossLine = "1,2"
	v.run(v.me)
	v.run(other)
	v.step()
	check("both_lines_drawn", v.liveCount() == 1 and v.liveCount(other) == 1, v.liveCount() + v.liveCount(other))
	v.stopRun(other)
	v.step()
	check("run_end_drops_line", v.liveCount(other) == 0 and v.liveCount() == 1)
	v.run(other)
	v.step()
	v.leave(other)
	check("leaving_drops_line", v.liveCount(other) == 0)
	v.me.attrs.BossEvent = false
	v.step()
	check("event_end_drops_every_line", v.liveCount() == 0, v.liveCount())
end

print(("[BOSS_LINE_RUN] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
