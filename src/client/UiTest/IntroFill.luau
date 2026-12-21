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

return IntroFill
