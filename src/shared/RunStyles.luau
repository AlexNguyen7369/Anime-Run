--!nonstrict
-- Run styles (design doc 4.23 NinjaRun, 4.34 universal run, 4.56 series run styles; docs/CHARACTER_GACHA_SPEC.md
-- "Series run styles", every number proposed). Pure data: Client/RunnerVisual draws the pose and stride,
-- Client/RunStyleFx the accent. Display only: no stamina, cruise, Luck or Money effect.
-- Pose angles in degrees: Lean (torso forward about the hips), ArmBack, ArmSplay, ArmSway, HeadUp, LegSwing.
-- Stride: x RunnerVisual.STRIDE (above 1: a longer, slower step). Accent: one light emitter (RunnerEffects texture key).
local SeriesCatalog = require(script.Parent.SeriesCatalog)

local RunStyles = {}

local rgb = Color3.fromRGB

-- The universal run (design doc 4.34): every character without a style.
RunStyles.UNIVERSAL = { Lean = 30, ArmBack = 10, ArmSplay = 6, ArmSway = 50, HeadUp = 24, LegSwing = 65, Stride = 1 }

local function accent(color, texture, rate)
	return { Color = color, Texture = texture, Rate = rate }
end

RunStyles.STYLES = {
	-- design doc 4.23: the Leaf characters' own files
	NinjaRun = { Lean = 45, ArmBack = 35, ArmSplay = 12, ArmSway = 3, HeadUp = 36, LegSwing = 55, Stride = 1 },
	-- design doc 4.56 (proposed): one per series, SeriesCatalog RunStyle
	PowerSurge = {
		Lean = 30,
		ArmBack = 5,
		ArmSplay = 14,
		ArmSway = 45,
		HeadUp = 24,
		LegSwing = 70,
		Stride = 1.1,
		Accent = accent(rgb(255, 214, 72), "Spark", 6),
	},
	StretchStride = {
		Lean = 28,
		ArmBack = 0,
		ArmSplay = 8,
		ArmSway = 70,
		HeadUp = 20,
		LegSwing = 70,
		Stride = 1.25,
		Accent = accent(rgb(120, 200, 255), "Dot", 6),
	},
	BreathDash = {
		Lean = 40,
		ArmBack = 30,
		ArmSplay = 10,
		ArmSway = 10,
		HeadUp = 32,
		LegSwing = 60,
		Stride = 1.05,
		Accent = accent(rgb(70, 150, 255), "Ring", 4),
	},
	HexSprint = {
		Lean = 36,
		ArmBack = 15,
		ArmSplay = 8,
		ArmSway = 40,
		HeadUp = 28,
		LegSwing = 62,
		Stride = 1,
		Accent = accent(rgb(140, 80, 230), "VoidWisp", 5),
	},
	HeroCharge = {
		Lean = 32,
		ArmBack = 10,
		ArmSplay = 6,
		ArmSway = 55,
		HeadUp = 26,
		LegSwing = 66,
		Stride = 1,
		Accent = accent(rgb(90, 230, 120), "Bolt", 5),
	},
	BladeStep = {
		Lean = 42,
		ArmBack = 28,
		ArmSplay = 6,
		ArmSway = 6,
		HeadUp = 34,
		LegSwing = 58,
		Stride = 1.3,
		Accent = accent(rgb(235, 235, 240), "CoreStreak", 6),
	},
	ChainRush = {
		Lean = 38,
		ArmBack = 5,
		ArmSplay = 20,
		ArmSway = 35,
		HeadUp = 26,
		LegSwing = 64,
		Stride = 1,
		Accent = accent(rgb(255, 130, 40), "Spark", 6),
	},
	ShadowGlide = {
		Lean = 40,
		ArmBack = 32,
		ArmSplay = 14,
		ArmSway = 8,
		HeadUp = 30,
		LegSwing = 56,
		Stride = 1.2,
		Accent = accent(rgb(110, 60, 200), "Nebula", 5),
	},
	PlainJog = {
		Lean = 28,
		ArmBack = 8,
		ArmSplay = 4,
		ArmSway = 40,
		HeadUp = 20,
		LegSwing = 50,
		Stride = 0.9,
		Accent = accent(rgb(245, 245, 245), "Nebula", 3),
	},
	TurboScramble = {
		Lean = 44,
		ArmBack = 20,
		ArmSplay = 16,
		ArmSway = 60,
		HeadUp = 34,
		LegSwing = 68,
		Stride = 0.9,
		Accent = accent(rgb(80, 230, 255), "Glint", 6),
	},
	TitanStride = {
		Lean = 30,
		ArmBack = 6,
		ArmSplay = 18,
		ArmSway = 30,
		HeadUp = 22,
		LegSwing = 54,
		Stride = 1.15,
		Accent = accent(rgb(170, 230, 80), "Plasma", 4),
	},
	MageDrift = {
		Lean = 28,
		ArmBack = 4,
		ArmSplay = 10,
		ArmSway = 15,
		HeadUp = 22,
		LegSwing = 48,
		Stride = 1.1,
		Accent = accent(rgb(255, 225, 150), "Glint", 5),
	},
}

-- The style name of a catalog spec: its own RunStyle (a known style), else its series' RunStyle, else nil (universal).
function RunStyles.Resolve(spec)
	if type(spec) ~= "table" then
		return nil
	end
	if spec.RunStyle and RunStyles.STYLES[spec.RunStyle] then
		return spec.RunStyle
	end
	local series = type(spec.Series) == "string" and SeriesCatalog.Get(spec.Series)
	local name = series and series.RunStyle
	return name and RunStyles.STYLES[name] and name or nil
end

-- The pose of style `name` (the universal run for nil or an unknown name).
function RunStyles.Pose(name)
	return RunStyles.STYLES[name] or RunStyles.UNIVERSAL
end

function RunStyles.StrideOf(name)
	return RunStyles.Pose(name).Stride or 1
end

-- The stride a runner wearing style `name` draws: the style's own for a player's runner; an NPC gets the pose only
-- (design doc 4.56), so it keeps the universal run's stride.
function RunStyles.StrideFor(name, npc)
	if npc then
		return RunStyles.UNIVERSAL.Stride
	end
	return RunStyles.StrideOf(name)
end

-- Whether a style's accent shows (design doc 4.56): while moving, never under REDUCED EFFECTS, never on an NPC.
function RunStyles.AccentOn(moving, reduced, npc)
	return moving == true and reduced ~= true and npc ~= true
end

return RunStyles
