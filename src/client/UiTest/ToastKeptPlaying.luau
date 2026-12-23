--!nonstrict
-- ui_toast's toast_keeps_playing_while_<panel>_toggles judgement (docs/BUGS.md toast-idle-cut-by-next-roll). Pure, no
-- Instances: UiScenarios uses it and tools/lune/toast_kept_playing_test proves it offline.
--
-- A roll "kept playing" when the compact card went through every phase in order: PopIn, Spin, Land, Hold, Exit, then
-- Idle. The recorder (UiScenarios.SampleRoll) stops when the next RollResult arrives, and the queued next play() starts
-- right after setPhase("Idle") with no yield, so a Heartbeat sampler can miss that Idle. Client/RollToast proves it
-- another way: RollSerial changes only in play(), and drainRollQueue starts the next play() only after this one has
-- returned, which it does only through setPhase("Idle") (its early returns need serial to change, which only the next
-- play() does). So, after this roll's Exit was seen, its RollSerial being replaced proves that Idle was set.
-- Never accepted: a record without Exit, with any phase skipped, repeated or out of order, an Exit of another roll's
-- serial, or an Exit followed by neither Idle nor a replaced serial. An interrupted record is named as such.
local ToastKeptPlaying = {}

-- phases: the record's phase names from PopIn on (UiScenarios phaseSeq); want: UiSpec.RollAnim.Phases (ends in Idle).
-- e: { interrupted = bool, serial0 = this roll's RollSerial, exitSerial = RollSerial when the record saw Exit,
-- laterSerial / laterPhase = the card's RollSerial and Phase read after the record ended }.
-- Returns ok, got (a description for the check).
function ToastKeptPlaying.Judge(phases, want, e)
	local names = table.concat(phases, ",")
	local got = names .. (e.interrupted and " (interrupted)" or "")
	if names == table.concat(want, ",") then
		return true, got
	end
	-- Only the trailing Idle may be missing, and only when its proof is there
	if want[#want] ~= "Idle" or #phases ~= #want - 1 then
		return false, got
	end
	for i, p in phases do
		if p ~= want[i] then
			return false, got
		end
	end
	local s0, sx, sl = e.serial0, e.exitSerial, e.laterSerial
	if type(s0) ~= "number" or sx ~= s0 then
		return false, ("%s; Exit at RollSerial %s, this roll's %s"):format(got, tostring(sx), tostring(s0))
	end
	if type(sl) == "number" and sl > sx then
		return true, ("%s; RollSerial %d -> %d after Exit (Idle was set)"):format(got, sx, sl)
	end
	if sl == sx and e.laterPhase == "Idle" then
		return true, ("%s; Idle seen after the record at RollSerial %d"):format(got, sx)
	end
	return false,
		("%s; no Idle and RollSerial %s -> %s, Phase %s"):format(
			got,
			tostring(sx),
			tostring(sl),
			tostring(e.laterPhase)
		)
end

return ToastKeptPlaying
