--!nonstrict
-- Offline test of UiTest/IntroFill, used by ui_boss checkIntroFill (owner 2026-11-05: the boss bar fills with the rise,
-- in RiseSeconds, on the server's clock). A simulated client sets the fill on each Heartbeat from that frame's server
-- time, and a read shows the fill of the frame before; the test reads every 0.05 s as checkIntroFill does and judges each
-- fresh read against the intro at the read's time (the judgement and limits of the scenario, unchanged).
-- Cases: an on-time fill at 60 fps passes; the same fill on a client drawing about 1 frame a second (World 1 1271x406,
-- 2026-12-21, read 0.635) fails, and on intro_fill_client_drew_frames (the stall), not as a fill fault; a fill frozen at
-- 0.635, 0.15 s or 0.3 s late, 0.3 s ahead, or ending at 0.9 fails at 60 fps.
-- Run from the repo root: `lune run tools/lune/intro_fill_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd
local IntroFill = luau.load(fs.readFile(ROOT .. "/src/client/UiTest/IntroFill.luau"), { debugName = "IntroFill" })()

local PREP, RISE = 60, 1.5 -- BossEventConfig.PrepSeconds is not read here: only the difference matters
local FILL_SLACK, RATIO_SLACK = 0.1, 0.02 -- UiBossEvent's limits, unchanged
local START = 1000 -- the event's server start; the intro runs START+PREP .. START+PREP+RISE

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("FAIL %s %s"):format(name, detail or ""))
	end
end

-- frames: Heartbeat server times; draw(t): the fill the client sets for a frame at t. Returns the scenario's numbers.
local function run(frames, draw)
	local beats, laid, pending = {}, 0, nil
	local fi = 1
	local t0 = START + PREP
	local out = { worst = 0, stale = 0 }
	local function advance(to)
		while frames[fi] and frames[fi] <= to do
			-- the frame's layout shows the Size the previous Heartbeat set; then this Heartbeat sets the next
			if pending then
				laid = pending
			end
			pending = draw(frames[fi])
			IntroFill.Beat(beats, frames[fi])
			fi += 1
		end
	end
	advance(t0 - 0.02) -- the recorder runs from before the Fight state, as in the scenario
	local t = t0
	while t < t0 + RISE + 0.5 do
		advance(t)
		if IntroFill.Fresh(beats, t) then
			out.worst = math.max(out.worst, math.abs(laid - IntroFill.Want(t, START, PREP, RISE)))
		else
			out.stale += 1
		end
		out.first = out.first or laid
		out.last = laid
		t += 0.05
	end
	out.ok = out.stale == 0 and out.worst <= FILL_SLACK and out.last >= 1 - RATIO_SLACK and out.first < 0.5
	return out
end

local function frameTimes(gap)
	local list, t = {}, START + PREP - 2
	while t < START + PREP + RISE + 8 do
		table.insert(list, t)
		t += gap
	end
	return list
end

local function onTime(t)
	return IntroFill.Want(t, START, PREP, RISE)
end
local function late(by)
	return function(t)
		return onTime(t - by)
	end
end
local CASES = {
	{ "on_time_60fps", frameTimes(1 / 60), onTime, true },
	{
		"frozen_at_0635_60fps",
		frameTimes(1 / 60),
		function(t)
			return math.min(onTime(t), 0.635)
		end,
		false,
	},
	{ "late_0_15s_60fps", frameTimes(1 / 60), late(0.15), false },
	{ "late_0_3s_60fps", frameTimes(1 / 60), late(0.3), false },
	{ "ahead_0_3s_60fps", frameTimes(1 / 60), late(-0.3), false },
	{
		"ends_at_0_9_60fps",
		frameTimes(1 / 60),
		function(t)
			return 0.9 * onTime(t)
		end,
		false,
	},
	{ "on_time_1fps", frameTimes(0.95), onTime, false },
	{ "ahead_0_6s_1fps", frameTimes(0.95), late(-0.6), false },
}

for _, case in CASES do
	local name, frames, draw, good = case[1], case[2], case[3], case[4]
	local out = run(frames, draw)
	check(
		name .. (good and "_passes" or "_fails"),
		out.ok == good,
		("worst %.3f stale %d first %.3f last %.3f"):format(out.worst, out.stale, out.first, out.last)
	)
	if string.find(name, "_60fps$") then
		check(name .. "_every_read_fresh", out.stale == 0, ("stale %d"):format(out.stale))
	else
		check(name .. "_names_the_stall", out.stale > 0, ("stale %d"):format(out.stale))
	end
end

-- Two Heartbeats kept; fresh only while the older is at most FRESH_SECONDS before the read.
local beats = {}
for _, t in { 1.0, 1 + 1 / 60, 1 + 2 / 60 } do
	IntroFill.Beat(beats, t)
end
check("keeps_two_beats", #beats == 2 and beats[1] == 1 + 1 / 60, tostring(#beats))
check("fresh_at_60fps", IntroFill.Fresh(beats, 1 + 3 / 60))
check("stale_after_a_stall", not IntroFill.Fresh(beats, 1.5))
check("stale_before_two_beats", not IntroFill.Fresh({ 1.0 }, 1.0))

print(("intro_fill_test: pass=%d fail=%d"):format(pass, fail))
process.exit(fail == 0 and 0 or 1)
