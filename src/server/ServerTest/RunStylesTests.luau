--!nonstrict
-- BRIEF: design doc 4.56 Series run styles (owner 2026-12-16; 4.23 NinjaRun, 4.34 universal run) and
-- docs/CHARACTER_GACHA_SPEC.md "Series run styles" (every style proposed): one style per series other than leaf in
-- Shared/SeriesCatalog; a character's own RunStyle wins over its series'; neither = the universal run; REDUCED EFFECTS
-- drops the accent; NPCs get the pose only. Pure data and rules (Shared/RunStyles); the drawn runs are Studio's.
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.run_styles
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Tests = {}

local SERIES_STYLES = {
	db = "PowerSurge",
	sea = "StretchStride",
	ds = "BreathDash",
	jk = "HexSprint",
	mha = "HeroCharge",
	soul = "BladeStep",
	saw = "ChainRush",
	solo = "ShadowGlide",
	punch = "PlainJog",
	dan = "TurboScramble",
	kaiju = "TitanStride",
	fr = "MageDrift",
}

function Tests.run_styles()
	local r, flag = H.report("run_styles")
	local S = H.module(Shared, "RunStyles")
	local series = require(Shared.SeriesCatalog)
	local catalog = require(Shared.CharacterCatalog)
	local effects = require(Shared.RunnerEffects)
	flag("module", S ~= nil)
	if not S then
		return r
	end

	-- one style per series other than leaf; leaf keeps NinjaRun in its characters' files (4.23)
	local named, seen = 0, {}
	for _, row in series.List do
		if row.Id == "leaf" then
			flag("leaf_no_series_style", row.RunStyle == nil, row.RunStyle)
		else
			local want = SERIES_STYLES[row.Id]
			flag("series_style_" .. row.Id, row.RunStyle == want, row.RunStyle, want)
			if row.RunStyle and not seen[row.RunStyle] then
				named += 1
				seen[row.RunStyle] = true
			end
			flag("style_known_" .. row.Id, S.STYLES[row.RunStyle] ~= nil, row.RunStyle)
		end
	end
	flag("twelve_distinct_styles", named == 12, named, 12)
	flag("ninja_kept", S.STYLES.NinjaRun ~= nil)

	-- resolution order: own RunStyle > series RunStyle > universal (nil)
	flag("resolve_own_file", S.Resolve(catalog.Get("leaf_hero")) == "NinjaRun")
	local dbChar
	for _, spec in catalog.Everything() do
		dbChar = dbChar or (spec.Series == "db" and spec.RunStyle == nil and spec) or nil
	end
	flag("resolve_series", dbChar ~= nil and S.Resolve(dbChar) == "PowerSurge", dbChar and S.Resolve(dbChar))
	flag("resolve_own_wins", S.Resolve({ Series = "db", RunStyle = "NinjaRun" }) == "NinjaRun")
	flag("resolve_own_wins_series_style", S.Resolve({ Series = "db", RunStyle = "MageDrift" }) == "MageDrift")
	flag("resolve_unknown_own_falls_back", S.Resolve({ Series = "sea", RunStyle = "Glide" }) == "StretchStride")
	flag("resolve_no_series_universal", S.Resolve({ Rarity = "Common" }) == nil)
	flag("resolve_unknown_series_universal", S.Resolve({ Series = "nope" }) == nil)
	flag("resolve_nil_spec", S.Resolve(nil) == nil)
	flag("resolve_starter_universal", S.Resolve(catalog.Get("starter_sea")) == nil)
	flag("resolve_starter_own", S.Resolve(catalog.Get("starter_leaf")) == "NinjaRun")
	local every = 0
	for _, spec in catalog.Everything() do
		if spec.Series and spec.Series ~= "leaf" and spec.RunStyle == nil then
			every += S.Resolve(spec) == SERIES_STYLES[spec.Series] and 0 or 1
		end
	end
	flag("every_series_character_resolves", every == 0, every, 0)

	-- poses: within the run-visual checks (lean over 25.8 deg) and the spec's stride band; the universal run kept
	local bad = {}
	for name, style in S.STYLES do
		local lean = style.Lean
		if type(lean) ~= "number" or lean < 28 or lean > 50 then
			table.insert(bad, name .. " lean")
		end
		if type(style.Stride) ~= "number" or style.Stride < 0.9 or style.Stride > 1.3 then
			table.insert(bad, name .. " stride")
		end
		for _, key in { "ArmBack", "ArmSplay", "ArmSway", "HeadUp", "LegSwing" } do
			if type(style[key]) ~= "number" or style[key] < 0 or style[key] > 75 then
				table.insert(bad, name .. " " .. key)
			end
		end
	end
	flag("poses_in_band", #bad == 0, table.concat(bad, ", "))
	flag("universal_pose", S.UNIVERSAL and S.UNIVERSAL.Lean == 30 and S.UNIVERSAL.LegSwing == 65)
	flag("ninja_pose_kept", S.STYLES.NinjaRun.Lean == 45 and S.STYLES.NinjaRun.ArmBack == 35)
	flag("pose_of_nil_universal", S.Pose(nil) == S.UNIVERSAL and S.Pose("nope") == S.UNIVERSAL)
	flag("pose_of_style", S.Pose("BladeStep") == S.STYLES.BladeStep)
	flag("stride_of_nil_1", S.StrideOf(nil) == 1 and S.StrideOf("BladeStep") == 1.3)
	-- NPCs wearing the character get the pose only (4.56): the universal stride, whatever the style
	flag("stride_for_api", type(S.StrideFor) == "function")
	if type(S.StrideFor) == "function" then
		flag("stride_for_player", S.StrideFor("BladeStep", false) == 1.3 and S.StrideFor("PlainJog") == 0.9)
		local npcOff = {}
		for name in S.STYLES do
			if S.StrideFor(name, true) ~= S.UNIVERSAL.Stride then
				table.insert(npcOff, name)
			end
		end
		flag("npc_stride_universal", #npcOff == 0, table.concat(npcOff, ", "))
		flag("npc_stride_universal_nil", S.StrideFor(nil, true) == S.UNIVERSAL.Stride)
	end

	-- accents: every series style has one (a Color3 and a real texture, light); NinjaRun and the universal run none
	local noAccent = {}
	for _, name in SERIES_STYLES do
		local a = S.STYLES[name] and S.STYLES[name].Accent
		if
			not (
				a
				and typeof(a.Color) == "Color3"
				and type(effects.TEXTURES[a.Texture]) == "string"
				and type(a.Rate) == "number"
				and a.Rate > 0
				and a.Rate <= 8
			)
		then
			table.insert(noAccent, name)
		end
	end
	flag("series_accents", #noAccent == 0, table.concat(noAccent, ", "))
	flag("ninja_no_accent", S.STYLES.NinjaRun.Accent == nil and S.UNIVERSAL.Accent == nil)

	-- REDUCED EFFECTS drops the accent; NPCs never get it; still or not, the pose stays (4.56)
	flag("accent_on_moving", S.AccentOn(true, false, false) == true)
	flag("accent_off_reduced", S.AccentOn(true, true, false) == false)
	flag("accent_off_npc", S.AccentOn(true, false, true) == false)
	flag("accent_off_still", S.AccentOn(false, false, false) == false)
	flag("accent_off_npc_reduced", S.AccentOn(true, true, true) == false)
	return r
end

return Tests
