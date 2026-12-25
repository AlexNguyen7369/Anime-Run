--!nonstrict
-- Offline test of UiTest/ToastKeptPlaying, ui_toast's toast_keeps_playing_while_<panel>_toggles judgement (docs/BUGS.md
-- toast-idle-cut-by-next-roll). The Studio record "PopIn,Spin,Land,Hold,Exit" (lead 2026-12-21, W2 DuelUi/PickPanel),
-- stopped by the next RollResult, failed the old check (the names equal to the whole PopIn..Idle list) though the card
-- did reach Idle: Client/RollToast replaces RollSerial only in the next play(), which drainRollQueue starts only after
-- this play() has set Idle. Passes: the whole list; PopIn..Exit then this roll's RollSerial replaced, or Idle read at the
-- same serial. Fails (never loosened): no Exit, a phase skipped, repeated or out of order, Exit at another roll's serial,
-- and Exit followed by neither Idle nor a replaced serial. An interrupted record says "(interrupted)".
-- Run from the repo root: `lune run tools/lune/toast_kept_playing_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd
local J =
	luau.load(fs.readFile(ROOT .. "/src/client/UiTest/ToastKeptPlaying.luau"), { debugName = "ToastKeptPlaying" })()

local WANT = { "PopIn", "Spin", "Land", "Hold", "Exit", "Idle" } -- UiSpec.RollAnim.Phases
local TO_EXIT = { "PopIn", "Spin", "Land", "Hold", "Exit" }

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("FAIL %s %s"):format(name, detail or ""))
	end
end

local function judge(phases, e)
	return J.Judge(phases, WANT, e)
end
local function passes(name, phases, e)
	local ok, got = judge(phases, e)
	check(name, ok == true, got)
	return got
end
local function fails(name, phases, e)
	local ok, got = judge(phases, e)
	check(name, ok == false, got)
	return got
end

-- The old check, unchanged until this test: the names equal to the whole list. Red on the Studio record.
local function oldCheck(phases)
	return table.concat(phases, ",") == table.concat(WANT, ",")
end
local studio = { interrupted = true, serial0 = 5, exitSerial = 5, laterSerial = 6, laterPhase = "PopIn" }
check("old_check_red_on_studio_record", oldCheck(TO_EXIT) == false)

-- Passes
passes("whole_list_passes", WANT, { serial0 = 5, exitSerial = 5, laterSerial = 5, laterPhase = "Idle" })
local got = passes("exit_then_serial_replaced_passes", TO_EXIT, studio)
check("interrupted_pass_is_named", got:find("(interrupted)", 1, true) ~= nil, got)
check("serial_proof_is_named", got:find("5 -> 6", 1, true) ~= nil, got)
passes(
	"exit_then_serial_replaced_by_two_passes",
	TO_EXIT,
	{ serial0 = 5, exitSerial = 5, laterSerial = 7, laterPhase = "Spin" }
)
passes(
	"exit_then_idle_read_later_passes",
	TO_EXIT,
	{ interrupted = true, serial0 = 5, exitSerial = 5, laterSerial = 5, laterPhase = "Idle" }
)

-- Fails: no Exit
fails("no_exit_fails", { "PopIn", "Spin", "Land", "Hold" }, studio)
fails("no_exit_with_idle_fails", { "PopIn", "Spin", "Land", "Hold", "Idle" }, studio)
fails("only_popin_fails", { "PopIn" }, studio)
fails("empty_record_fails", {}, studio)
-- Fails: a skipped, repeated or misplaced phase
fails("skipped_land_fails", { "PopIn", "Spin", "Hold", "Exit" }, studio)
fails("skipped_popin_fails", { "Spin", "Land", "Hold", "Exit" }, studio)
fails("repeated_spin_fails", { "PopIn", "Spin", "Spin", "Land", "Hold", "Exit" }, studio)
fails("out_of_order_fails", { "PopIn", "Land", "Spin", "Hold", "Exit" }, studio)
fails("exit_then_next_popin_fails", { "PopIn", "Spin", "Land", "Hold", "Exit", "PopIn" }, studio)
fails("skipped_hold_with_idle_fails", { "PopIn", "Spin", "Land", "Exit", "Idle" }, studio)
-- Fails: Exit with no Idle and no replaced serial
local cut = fails(
	"exit_no_idle_no_serial_change_fails",
	TO_EXIT,
	{ interrupted = true, serial0 = 5, exitSerial = 5, laterSerial = 5, laterPhase = "Exit" }
)
check("interrupted_fail_is_named", cut:find("(interrupted)", 1, true) ~= nil, cut)
fails("exit_serial_unread_fails", TO_EXIT, { serial0 = 5, exitSerial = 5, laterSerial = nil, laterPhase = nil })
fails("serial_went_back_fails", TO_EXIT, { serial0 = 5, exitSerial = 5, laterSerial = 4, laterPhase = "PopIn" })
-- Fails: the Exit seen is not this roll's, or this roll's serial is unknown
fails("exit_of_another_roll_fails", TO_EXIT, { serial0 = 5, exitSerial = 4, laterSerial = 6, laterPhase = "PopIn" })
fails("exit_serial_missing_fails", TO_EXIT, { serial0 = 5, exitSerial = nil, laterSerial = 6, laterPhase = "PopIn" })
fails("serial0_missing_fails", TO_EXIT, { serial0 = nil, exitSerial = 5, laterSerial = 6, laterPhase = "PopIn" })
fails("idle_at_other_serial_fails", TO_EXIT, { serial0 = 5, exitSerial = 5, laterSerial = 4, laterPhase = "Idle" })
-- An uninterrupted failing record is not called interrupted
local plain = fails("plain_cut_fails", { "PopIn", "Spin" }, { serial0 = 5 })
check("uninterrupted_not_named", plain:find("interrupted", 1, true) == nil, plain)

-- NotCut: ui_roll_anim rolls_never_cut_an_animation (owner ruling 2026-12-24, ROLL_ANIMATION_SPEC 16). A result queued
-- during Exit and shown after it passes; a play() started inside a playing roll fails.
local function notCut(phases, e)
	return J.NotCut(phases, WANT, e)
end
local function queued(extra)
	local e = { interrupted = true, serial0 = 5, exitSerial = 5, laterSerial = 6, laterPhase = "PopIn" }
	e.exitFrom, e.replacedAt, e.exitLength = 10, 10.21, 0.2
	for k, v in extra or {} do
		e[k] = v
	end
	return e
end
local function cutPasses(name, phases, e)
	local ok, got = notCut(phases, e)
	check(name, ok == true, got)
	return got
end
local function cutFails(name, phases, e)
	local ok, got = notCut(phases, e)
	check(name, ok == false, got)
	return got
end
-- the old rolls_never_cut_an_animation: any record stopped by the next RollResult before Idle was a cut
local function oldCut(phases, interrupted)
	return interrupted and phases[#phases] ~= "Idle"
end
check("old_cut_check_red_on_queued_result", oldCut(TO_EXIT, true) == true)
-- Passes: queued and shown after the previous roll finished
local q = cutPasses("queued_after_full_exit_passes", TO_EXIT, queued())
check("queued_pass_names_exit_window", q:find("0.210", 1, true) ~= nil, q)
cutPasses("queued_exit_exactly_its_length_passes", TO_EXIT, queued({ replacedAt = 10.2 }))
cutPasses("whole_list_passes_not_cut", WANT, { serial0 = 5, exitSerial = 5, laterSerial = 5, laterPhase = "Idle" })
cutPasses("whole_list_then_replaced_passes", WANT, queued())
cutPasses(
	"idle_read_later_passes_not_cut",
	TO_EXIT,
	queued({ laterSerial = 5, laterPhase = "Idle", replacedAt = false })
)
-- Fails: a result that interrupts a playing roll animation
cutFails("cut_in_hold_fails", { "PopIn", "Spin", "Land", "Hold" }, queued())
cutFails("cut_in_spin_fails", { "PopIn", "Spin" }, queued())
local early = cutFails("cut_early_in_exit_fails", TO_EXIT, queued({ replacedAt = 10.05 }))
check("cut_in_exit_is_named", early:find("(cut)", 1, true) ~= nil, early)
cutFails("cut_just_short_of_exit_fails", TO_EXIT, queued({ replacedAt = 10.185 }))
cutFails("exit_window_unmeasured_fails", TO_EXIT, queued({ exitFrom = false }))
cutFails("exit_length_unknown_fails", TO_EXIT, queued({ exitLength = false }))
cutFails("queued_but_stuck_in_exit_fails", TO_EXIT, queued({ laterSerial = 5, laterPhase = "Exit" }))
cutFails("queued_exit_of_another_roll_fails", TO_EXIT, queued({ exitSerial = 4 }))

print(("toast_kept_playing_test: pass=%d fail=%d"):format(pass, fail))
process.exit(fail == 0 and 0 or 1)
