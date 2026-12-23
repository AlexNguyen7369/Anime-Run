--!nonstrict
-- Offline test of the audio bank and the cue rules (design doc 4.33 / 4.58, docs/AUDIO_SPEC.md sections 1 and 3):
--   bank_*     Shared/AudioBank has every approved ledger key, legacy biome key and licensed music row; every key with a
--              Sound has its assets/sfx/AudioBank/<Key>.model.json with the bank's id; no stray files; both project files
--              map the folder (ServerStorage.AudioBank) and the old ImpactSounds / UiSounds are gone;
--              tools/audio/write_bank.py --check finds nothing stale.
--   cues_*     every cue row (UiFeedbackCues/*) plays bank keys that exist (Variants, Sound, OffSound, <Sound>_1..Tiers);
--              every UiFeedback.Play / PlayAt("<cue>") in src/client names a cue; signature stings have no variants or
--              jitter; ROLL SOUNDS Rare+ mutes exactly RollCommon and RollUncommon.
--   rules_*    Client/UiFeedbackRules: variants never repeat the last, the cooldown, voices, tiers, OptIn, Off, Rare+,
--              jitter bounds (and none on signatures), Merge order.
-- Run from the repo root: `lune run tools/lune/ui_feedback_rules_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local serde = require("@lune/serde")
local ROOT = process.env.ROOT or process.cwd

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail ~= nil and tostring(detail) or ""))
	end
end
local function checkList(name, offenders)
	check(name, #offenders == 0, table.concat(offenders, "; ", 1, math.min(#offenders, 12)))
end

local function path(rel)
	return ROOT .. "/" .. rel
end
local function loadModule(rel)
	if not fs.isFile(path(rel)) then
		return nil
	end
	local ok, mod = pcall(function()
		return luau.load(fs.readFile(path(rel)), { debugName = rel })()
	end)
	return ok and mod or nil, (not ok) and mod or nil
end

-- Bank -------------------------------------------------------------------------------------------------------------------
local AudioBank, bankErr = loadModule("src/shared/AudioBank.luau")
check(
	"bank_module_loads",
	AudioBank ~= nil and type(AudioBank.Assets) == "table",
	bankErr or "src/shared/AudioBank.luau"
)
local assets = AudioBank and AudioBank.Assets or {}
local function hasSound(key)
	return assets[key] ~= nil and assets[key].Lane ~= "L"
end

local ledger = serde.decode("json", fs.readFile(path("assets/audio/ledger.json")))
local missing = {}
for _, e in ledger do
	local row = assets[e.key]
	if not row then
		table.insert(missing, e.key)
	elseif row.Lane ~= "S" or row.Family ~= e.family then
		table.insert(missing, e.key .. ": Lane/Family " .. tostring(row.Lane) .. "/" .. tostring(row.Family))
	end
end
checkList("bank_has_every_ledger_key", missing)
local legacy = serde.decode("json", fs.readFile(path("assets/audio/legacy_biome_sounds.json")))
missing = {}
for key, d in legacy do
	if not (assets[key] and assets[key].Lane == "D" and assets[key].Id == d.Id) then
		table.insert(missing, key)
	end
end
checkList("bank_has_every_legacy_biome_sound", missing)
local wrongL = {}
for key, row in assets do
	if row.Lane == "L" then
		if
			not (
				string.match(key, "^MusL_")
				and row.Fallback
				and assets[row.Fallback]
				and assets[row.Fallback].Lane == "S"
			)
		then
			table.insert(wrongL, key .. ": no Lane S Fallback")
		end
	end
	if row.Lane == "S" and string.match(key, "^Mus") and assets["MusL_" .. key] == nil then
		table.insert(wrongL, key .. ": music slot with no MusL_ row")
	end
end
checkList("bank_music_rows_have_fallbacks", wrongL)
local badRow = {}
for key, row in assets do
	if type(row.Id) ~= "string" or not (row.Id == "" or string.match(row.Id, "^rbxassetid://%d+$")) then
		table.insert(badRow, key .. ": Id " .. tostring(row.Id))
	end
	if type(row.Volume) ~= "number" or row.Volume <= 0 or row.Volume > 1 then
		table.insert(badRow, key .. ": Volume " .. tostring(row.Volume))
	end
	if not (row.Source and row.Reviewed) then
		table.insert(badRow, key .. ": no Source or Reviewed")
	end
	for _, v in row.Variants or {} do
		if not assets[v] then
			table.insert(badRow, key .. ": variant " .. v .. " has no row")
		end
	end
end
checkList("bank_rows_well_formed", badRow)

local folder = path("assets/sfx/AudioBank")
local onDisk, stray, wrongId = {}, {}, {}
if fs.isDir(folder) then
	for _, name in fs.readDir(folder) do
		local key = string.match(name, "^(.+)%.model%.json$")
		if not (key and hasSound(key)) then
			table.insert(stray, name)
		else
			onDisk[key] = true
			local node = serde.decode("json", fs.readFile(folder .. "/" .. name))
			local props = node.properties or {}
			if node.className ~= "Sound" or props.SoundId ~= assets[key].Id or props.Volume ~= assets[key].Volume then
				table.insert(wrongId, key)
			end
		end
	end
end
missing = {}
for key in assets do
	if hasSound(key) and not onDisk[key] then
		table.insert(missing, key)
	end
end
check("bank_folder_present", fs.isDir(folder), "assets/sfx/AudioBank")
checkList("bank_folder_has_every_sound", missing)
checkList("bank_folder_no_stray_files", stray)
checkList("bank_folder_matches_ledger", wrongId)

local mapping = {}
for _, project in { "default.project.json", "world2.project.json" } do
	local tree = serde.decode("json", fs.readFile(path(project))).tree
	local ss = tree.ServerStorage or {}
	if not (ss.AudioBank and ss.AudioBank["$path"] == "assets/sfx/AudioBank") then
		table.insert(mapping, project .. ": no ServerStorage.AudioBank")
	end
	if ss.ImpactSounds then
		table.insert(mapping, project .. ": still maps ImpactSounds")
	end
end
if fs.isDir(path("assets/sfx/ImpactSounds")) then
	table.insert(mapping, "assets/sfx/ImpactSounds still exists")
end
if fs.isFile(path("src/shared/UiSounds.luau")) then
	table.insert(mapping, "src/shared/UiSounds.luau still exists")
end
checkList("bank_replaces_impact_sounds", mapping)
local copier = fs.isFile(path("src/server/ImpactSounds.server.luau"))
		and fs.readFile(path("src/server/ImpactSounds.server.luau"))
	or ""
check(
	"bank_copied_to_replicated",
	string.find(copier, 'FindFirstChild("AudioBank")', 1, true) ~= nil,
	"ImpactSounds.server"
)

if process.env.SKIP_WRITE_BANK ~= "1" then
	local result = process.exec("python3", { "tools/audio/write_bank.py", "--check" }, { cwd = ROOT })
	check("bank_write_bank_check", result.ok, result.stdout .. result.stderr)
end

-- Cues -------------------------------------------------------------------------------------------------------------------
local Rules, rulesErr = loadModule("src/client/UiFeedbackRules.luau")
check("rules_module_loads", Rules ~= nil, rulesErr or "src/client/UiFeedbackRules.luau")
local modules = {}
local cueDir = path("src/client/UiFeedbackCues")
if fs.isDir(cueDir) then
	for _, name in fs.readDir(cueDir) do
		local base = string.match(name, "^(.+)%.luau$")
		if base then
			local cues, err = loadModule("src/client/UiFeedbackCues/" .. name)
			check("cues_module_loads_" .. base, type(cues) == "table", err)
			if type(cues) == "table" then
				table.insert(modules, { Name = base, Cues = cues })
			end
		end
	end
end
check("cues_core_present", fs.isFile(cueDir .. "/Core.luau"), "src/client/UiFeedbackCues/Core.luau")
if not Rules then
	print(("[UI_FEEDBACK_RULES] pass=%d fail=%d"):format(pass, fail))
	process.exit(1)
end
local cues = Rules.Merge(modules)

local unresolved, sig = {}, {}
for cue, row in cues do
	local keys = {}
	for _, k in Rules.Keys(row) do
		if not row.Tiers then
			table.insert(keys, k)
		end
	end
	if row.OffSound then
		table.insert(keys, row.OffSound)
	end
	if row.Tiers then
		for t = 1, row.Tiers do
			table.insert(keys, row.Sound .. "_" .. t)
		end
	end
	for _, k in keys do
		if not hasSound(k) then
			table.insert(unresolved, cue .. " -> " .. k)
		end
	end
	if row.Sound and Rules.SIGNATURE[row.Sound] and (row.Variants or row.PitchJitter or row.VolJitter) then
		table.insert(sig, cue)
	end
end
checkList("cues_keys_resolve", unresolved)
-- design doc 4.58 "Hybrid": every music sting cue has a licensed (Lane L) row that falls back to it (UiFeedback.licensed)
local noLicensed = {}
for cue, row in cues do
	if row.Sound and string.match(row.Sound, "^MusSting") then
		local found = false
		for _, a in assets do
			if a.Lane == "L" and a.Fallback == row.Sound and a.Id and a.Id ~= "" then
				found = true
			end
		end
		if not found then
			table.insert(noLicensed, cue)
		end
	end
end
checkList("stings_have_licensed_primary", noLicensed)
checkList("cues_signature_stings_fixed", sig)
local rare = {}
for cue, row in cues do
	if row.RarePlusMutes then
		table.insert(rare, cue)
	end
end
table.sort(rare)
check(
	"cues_rare_plus_mutes_common_uncommon",
	table.concat(rare, ",") == "RollCommon,RollUncommon",
	table.concat(rare, ",")
)

-- Every Play / PlayAt literal in the client names a cue (a missing one would only warn at run time)
local unknown = {}
local function scan(dir)
	for _, name in fs.readDir(dir) do
		local p = dir .. "/" .. name
		if fs.isDir(p) then
			if name ~= "UiTest" then
				scan(p)
			end
		elseif string.match(name, "%.luau$") then
			local text = fs.readFile(p)
			for cue in string.gmatch(text, 'UiFeedback%.Play%a*%(%s*"([%w_]+)"') do
				if not cues[cue] then
					table.insert(unknown, string.sub(p, #ROOT + 2) .. ": " .. cue)
				end
			end
		end
	end
end
scan(path("src/client"))
checkList("cues_every_call_site_names_a_cue", unknown)
-- The ladder: each rarity's landing cue (RollToast and SidekickView) is its own Roll<Rarity> row, Eternal included
local ladder = {}
for _, rel in { "src/client/RollToast/init.client.luau", "src/client/SidekickView.luau" } do
	local text = fs.readFile(path(rel))
	for _, rarity in { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret", "Eternal" } do
		if not string.find(text, ('%s = "Roll%s"'):format(rarity, rarity), 1, true) then
			table.insert(ladder, rel .. ": " .. rarity)
		end
	end
end
checkList("cues_rarity_ladder_wired", ladder)
local racerMotion = fs.readFile(path("src/client/RollToast/Ui/RacerMotion.luau"))
check(
	"cues_press_tick_is_bank",
	string.find(racerMotion, "UiFeedback.Press()", 1, true) ~= nil
		and string.find(racerMotion, "volume_slider", 1, true) == nil
		and string.find(racerMotion, 'Instance.new("Sound")', 1, true) == nil,
	"RacerMotion"
)

-- Rules ------------------------------------------------------------------------------------------------------------------
local bank = {
	A_1 = { Volume = 0.5 },
	A_2 = { Volume = 0.5 },
	A_3 = { Volume = 0.5 },
	Tier_1 = { Volume = 0.6 },
	Tier_2 = { Volume = 0.6 },
	Tier_3 = { Volume = 0.6 },
	On = { Volume = 0.4 },
	Off = { Volume = 0.4 },
	RollCommon = { Volume = 0.35 },
	RollRare = { Volume = 0.6 },
	Loop = { Volume = 0.3, Looped = true },
}
local seed = 1
local function lcg()
	seed = (seed * 1103515245 + 12345) % 2147483648
	return seed / 2147483648
end
local function ctx(now, rarePlus)
	return {
		Now = now,
		Bank = bank,
		RarePlus = rarePlus,
		Rand = function(n)
			return math.floor(lcg() * n) + 1
		end,
		Uniform = lcg,
	}
end

local variantRow = { Variants = { "A_1", "A_2", "A_3" }, PitchJitter = 0.04, VolJitter = 1.5 }
local st, prev, repeats, seen, pitchOk, volOk = {}, nil, 0, {}, true, true
for i = 1, 300 do
	local plan = Rules.Plan(variantRow, {}, st, ctx(i))
	if plan.Key == prev then
		repeats += 1
	end
	prev = plan.Key
	seen[plan.Key] = true
	pitchOk = pitchOk and plan.Pitch >= 0.96 - 1e-9 and plan.Pitch <= 1.04 + 1e-9
	volOk = volOk and plan.Volume >= 0.5 * 10 ^ (-1.5 / 20) - 1e-9 and plan.Volume <= 0.5 * 10 ^ (1.5 / 20) + 1e-9
end
check("rules_variants_never_repeat", repeats == 0, repeats)
check("rules_variants_all_used", seen.A_1 and seen.A_2 and seen.A_3, "A_1..3")
check("rules_pitch_jitter_bounded", pitchOk)
check("rules_vol_jitter_bounded_db", volOk)

local cd = { Sound = "RollRare" }
local s2 = {}
local p1 = Rules.Plan(cd, {}, s2, ctx(10))
local p2, why2 = Rules.Plan(cd, {}, s2, ctx(10.02))
local p3 = Rules.Plan(cd, {}, s2, ctx(10.06))
check("rules_cooldown_drops_inside", p1 ~= nil and p2 == nil and why2 == "cooldown", why2)
check("rules_cooldown_default_0_05", p3 ~= nil and Rules.DEFAULT_COOLDOWN == 0.05)
check(
	"rules_signature_never_jitters",
	(function()
		local row = { Sound = "RollRare", PitchJitter = 0.5, VolJitter = 6 }
		for i = 1, 20 do
			local plan = Rules.Plan(row, {}, {}, ctx(i))
			if plan.Pitch ~= 1 or plan.Volume ~= 0.6 then
				return false
			end
		end
		return true
	end)()
)
local _, whyRare = Rules.Plan({ Sound = "RollCommon", RarePlusMutes = true }, {}, {}, ctx(1, true))
local okAll = Rules.Plan({ Sound = "RollCommon", RarePlusMutes = true }, {}, {}, ctx(1, false))
local okRare = Rules.Plan({ Sound = "RollRare" }, {}, {}, ctx(1, true))
check("rules_rare_plus", whyRare == "rare+" and okAll ~= nil and okRare ~= nil, whyRare)
local _, whyOpt = Rules.Plan({ Sound = "On", OptIn = true }, {}, {}, ctx(1))
local optPlays = Rules.Plan({ Sound = "On", OptIn = true }, { Sound = true }, {}, ctx(1))
check("rules_optin", whyOpt == "optin" and optPlays ~= nil, whyOpt)
local offPlan = Rules.Plan({ Sound = "On", OffSound = "Off" }, { Off = true }, {}, ctx(1))
check("rules_off_sound", offPlan and offPlan.Key == "Off", offPlan and offPlan.Key)
local tierRow = { Sound = "Tier", Tiers = 3 }
local t2 = Rules.Plan(tierRow, { Tier = 2 }, {}, ctx(1))
local t9 = Rules.Plan(tierRow, { Tier = 9 }, {}, ctx(1))
local t0 = Rules.Plan(tierRow, { Tier = -4 }, {}, ctx(1))
check(
	"rules_tiers_pick_and_clamp",
	t2 and t2.Key == "Tier_2" and t9 and t9.Key == "Tier_3" and t0 and t0.Key == "Tier_1"
)
local _, whySilent = Rules.Plan({}, {}, {}, ctx(1))
check("rules_silent_row", whySilent == "silent", whySilent)
local loopPlan = Rules.Plan({ Sound = "Loop" }, {}, {}, ctx(1))
check("rules_looped_from_bank", loopPlan and loopPlan.Looped == true)
check("rules_pitch_option_wins", Rules.Plan({ Sound = "On", Pitch = 1.2 }, { Pitch = 1.5 }, {}, ctx(1)).Pitch == 1.5)
check(
	"rules_voices_excess",
	Rules.Excess({}, 1) == 0
		and Rules.Excess({ 1 }, 1) == 1
		and Rules.Excess({ 1, 2 }, 3) == 0
		and Rules.Excess({ 1, 2, 3 }, 3) == 1,
	"Excess"
)
local merged, replaced = Rules.Merge({
	{ Name = "World", Cues = { X = { Sound = "W" } } },
	{ Name = "Core", Cues = { X = { Sound = "C" }, Y = {} } },
})
check("rules_merge_core_first", merged.X.Sound == "W" and merged.Y ~= nil and replaced[1] == "World:X", replaced[1])

print(("[UI_FEEDBACK_RULES] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
