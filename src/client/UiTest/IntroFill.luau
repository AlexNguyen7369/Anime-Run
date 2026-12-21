--!nonstrict
-- The boss bar's intro fill against the server clock (owner 2026-11-05: the bar fills with the rise, in RiseSeconds, on the
-- server's clock; Client/BossEventUi). Pure math, no Instances: UiBossEvent checkIntroFill uses it and
-- tools/lune/intro_fill_test proves it offline.
--
-- The client sets the Fill's Size on Heartbeat from that frame's server time, so a read shows the fill of the latest frame
-- (or the one before). That is only a measure of the motion while the client draws frames: a client stalled for most of a
-- second reads a whole frame behind (World 1 at 1271x406 on 2026-12-21 read 0.635 = 0.95 s of the 1.5 s rise). A read is
-- therefore judged only when the client is drawing (Fresh); the scenario fails intro_fill_client_drew_frames for any
-- read that is not, naming the stall instead of a fill fault. The judgement itself (Want at the read) is unchanged.
local IntroFill = {}

IntroFill.BEATS = 2 -- Heartbeats kept: a read shows the fill of one of them
IntroFill.FRESH_SECONDS = 0.1 -- the oldest kept Heartbeat at most this long before the read (10 frames a second or more)

-- The share of the bar the intro has filled at server time t, for an event started at `start`.
function IntroFill.Want(t, start, prep, rise)
	return math.clamp((t - start - prep) / rise, 0, 1)
end

-- Records a Heartbeat's server time in `beats` (the last BEATS kept, oldest first).
function IntroFill.Beat(beats, t)
	table.insert(beats, t)
	while #beats > IntroFill.BEATS do
		table.remove(beats, 1)
	end
end

-- True when a read at server time `now` shows a fill drawn at most FRESH_SECONDS before it.
function IntroFill.Fresh(beats, now)
	return #beats >= IntroFill.BEATS and now - beats[1] <= IntroFill.FRESH_SECONDS
end

-- Fresh reads taken while the bar moves (0 < Want < 1) needed to judge the motion at all: with no stall the loop starts
-- before half the rise (bar_starts_nearly_empty), leaving 0.75 s of it, 11 or more reads at 0.05 s waits and 30 fps;
-- fewer means the fill was barely judged (most reads stale or unreadable), so bar_fill_follows_the_intro would pass on
-- next to nothing.
IntroFill.MIN_MOVING_READS = 8

-- A fresh judge: Heartbeats kept, the worst fresh error, stale reads (and the oldest frame one saw), fresh moving reads.
function IntroFill.New()
	return { beats = {}, worst = 0, stale = 0, longest = 0, moving = 0 }
end

-- Judges one read of the fill (`ratio`) at server time `now`: a fresh read against Want, a stale one counted as a stall.
function IntroFill.Read(judge, now, ratio, start, prep, rise)
	local beats = judge.beats
	if IntroFill.Fresh(beats, now) then
		local want = IntroFill.Want(now, start, prep, rise)
		judge.worst = math.max(judge.worst, math.abs(ratio - want))
		if want > 0 and want < 1 then
			judge.moving += 1
		end
	else
		judge.stale += 1
		judge.longest = math.max(judge.longest, beats[1] and now - beats[1] or math.huge)
	end
end

return IntroFill
