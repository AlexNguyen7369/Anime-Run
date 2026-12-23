--!nonstrict
-- Offline check, docs/AUDIO_SPEC.md 2 and 7: every bank file in assets/audio/ledger.json (ebur128 readings taken when it
-- was mastered, tools/audio/synth.py measure) sits within its family's loudness target (placeholders):
--   true peak at most -1.5 dBTP, except the rows in ACCEPTED (lead 2026-12-23, at most -1.0 dBTP);
--   music -17, sting -16, ambience -24 LUFS-I within 1.5 LU (a file too short for the meter's gate reads -70 and is
--   skipped; BossDefeat is an accepted exception, AUDIO_SPEC 2);
--   sfx and ui are mastered to a -3 / -6 dBFS sample peak, so their true peak is at most 1.5 dB above it.
-- Run from the repo root: `lune run tools/lune/audio_loudness_check`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd

local MAX_TRUE_PEAK = -1.5
local ACCEPTED = { RollSecret = true, RollEternal = true, BossDefeat = true, MusStingRebirth = true }
local ACCEPTED_PEAK = -1.0
local LUFS = { music = -17, sting = -16, ambience = -24 }
local LUFS_ACCEPTED = { BossDefeat = true }
local LUFS_RANGE = 1.5
local PEAK = { sfx = -3, ui = -6 }
local PEAK_RANGE = 1.5

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail ~= nil and tostring(detail) or ""))
	end
end

local ledger = serde.decode("json", fs.readFile(ROOT .. "/assets/audio/ledger.json"))
check("ledger_rows", #ledger >= 162, #ledger)
for _, row in ledger do
	local key, family = row.key, row.family
	local cap = if ACCEPTED[key] then ACCEPTED_PEAK else MAX_TRUE_PEAK
	check("true_peak " .. key, type(row.true_peak) == "number" and row.true_peak <= cap, row.true_peak)
	if LUFS[family] and type(row.lufs) == "number" and row.lufs > -69 and not LUFS_ACCEPTED[key] then
		check("lufs " .. key, math.abs(row.lufs - LUFS[family]) <= LUFS_RANGE, row.lufs)
	end
	if PEAK[family] then
		check("peak " .. key, row.true_peak <= PEAK[family] + PEAK_RANGE, row.true_peak)
	end
	check("file " .. key, fs.isFile(ROOT .. "/" .. row.file), row.file)
end
for key in ACCEPTED do
	local found = false
	for _, row in ledger do
		if row.key == key then
			found = true
		end
	end
	check("accepted_row_exists " .. key, found)
end
print(("[AUDIO_LOUDNESS] pass=%d fail=%d"):format(pass, fail))
process.exit(if fail > 0 then 1 else 0)
