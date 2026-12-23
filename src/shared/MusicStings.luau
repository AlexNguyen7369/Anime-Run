--!nonstrict
-- The music stings that follow a moment's own cue (docs/AUDIO_SPEC.md 5, lead 2026-12-23): MusStingRebirth after the
-- Rebirth cue's burst, MusStingAscension after MetaAscension, MusStingVictory after DuelWin. Boss wins keep BossVictory
-- alone and track wins add nothing. The sting plays even if the panel closed meanwhile. Delays are placeholders.
-- After(cue, play): when cue has a follow-up, schedules play(sting) After seconds later and returns the sting key.
local MusicStings = {}

MusicStings.FOLLOW = {
	Rebirth = { Cue = "MusStingRebirth", After = 1.6 }, -- placeholder: after MetaRebirth's burst
	MetaAscension = { Cue = "MusStingAscension", After = 2.5 }, -- placeholder
	DuelWin = { Cue = "MusStingVictory", After = 0.8 }, -- placeholder
}

MusicStings.Delay = function(seconds, fn) -- test seam
	task.delay(seconds, fn)
end

function MusicStings.After(cue, play)
	local row = MusicStings.FOLLOW[cue]
	if not row or type(play) ~= "function" then
		return nil
	end
	MusicStings.Delay(row.After, function()
		play(row.Cue)
	end)
	return row.Cue
end

return MusicStings
