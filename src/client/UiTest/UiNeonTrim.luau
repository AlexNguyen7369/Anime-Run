--!nonstrict
-- Neon dojo trim on the always-on HUD (design doc 4.46 "Neon dojo trim", docs/UI_NEON_TRIM_SPEC.md). Runs in either
-- place; the current viewport only (phones: run it again under the Device Simulator). A recolour only: every value is
-- read from UiTheme.Trim, never a literal.
-- ui_neon_trim:
--   * Pills: HudChrome/TopRight Daily, Market and Settings, WorldHud/WorldLabel and SquadChip/Chip (shown at
--     SquadFriends 2, set here locally and put back) are Trim.Lacquer at Trim.LacquerTransparency, carry a "NeonRim"
--     border UIStroke in Trim.Gold at Trim.RimThickness, and have one "NeonGlow" (Client/NeonTrim): an ImageLabel that
--     is a direct child of the pill's ScreenGui, drawn behind the pill's top frame, in no layout, Trim.GlowImage in
--     Trim.Glow at Trim.GlowTransparency, the pill's rect grown by Trim.GlowSize on every side. Their text still fits and
--     keeps its dark outline (Contextual UIStroke in UiTheme.Outline, the first UIStroke of the label).
--   * Team circles (RacerHud/Level/Team/Slot1..3): Trim.Lacquer (Palette.TeamTired while tired), a "NeonRim" frame
--     inside the circle with a Trim.Gold stroke, no glow; the team ring (the circle's own UIStroke) keeps its colours.
--   * Team bonus plate (TeamOverlay/Bonus) and InfoCard: with Trim.TeamPlates (spec Q2) Trim.Lacquer and a Trim.Gold
--     rim; without it Palette.TeamPlate as before.
--   * Turbo: RacerHud/Turbo/Face is Trim.Lacquer (no enabled UIGradient over it), its border UIStroke Trim.Gold at Trim.RimThickness,
--     with a glow; TurboFill carries a "NeonFill" UIGradient Trim.FillFrom to Trim.FillTo on a white fill.
--   * Count badges (HudChrome "Badge" labels): Trim.Alert, white text.
--   * Glows exist only for the five pills and the Turbo bar, exactly one each.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UiTheme = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiTheme"))
local TEAM_SIZE = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StaminaConfig")).TEAM_SIZE

local Trim = UiTheme.Trim
local Palette = UiTheme.Palette

local Module = {}

local function same(c, want)
	return c ~= nil and want ~= nil and math.abs(c.R - want.R) + math.abs(c.G - want.G) + math.abs(c.B - want.B) < 0.01
end
local function near(a, b)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= 0.01
end
local function rimOf(gui)
	local rim = gui and gui:FindFirstChild("NeonRim")
	if rim and rim:IsA("UIStroke") then
		return rim
	end
	return rim and rim:FindFirstChildOfClass("UIStroke")
end
local function goodRim(stroke)
	return stroke ~= nil
		and stroke.ApplyStrokeMode == Enum.ApplyStrokeMode.Border
		and same(stroke.Color, Trim.Gold)
		and near(stroke.Thickness, Trim.RimThickness)
end
-- The top GuiObject under the ScreenGui that holds `gui`.
local function topOf(gui)
	local o = gui
	while o.Parent and not o.Parent:IsA("LayerCollector") do
		o = o.Parent
	end
	return o
end

function Module.Build(h)
	local scenarios = {}
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	-- Every NeonGlow in PlayerGui, keyed by its Target.
	local function glows()
		local byTarget, stray = {}, {}
		for _, d in playerGui:GetDescendants() do
			if d.Name == "NeonGlow" then
				local target = d:FindFirstChild("Target")
				target = target and target:IsA("ObjectValue") and target.Value
				if target then
					byTarget[target] = byTarget[target] or {}
					table.insert(byTarget[target], d)
				else
					table.insert(stray, d:GetFullName())
				end
			end
		end
		return byTarget, stray
	end

	function scenarios.ui_neon_trim(res)
		local function list(name, wrong)
			h.check(res, name, #wrong == 0 and "none" or table.concat(wrong, "; "), "none", #wrong == 0)
		end
		local before = player:GetAttribute("SquadFriends")
		local ok, err = pcall(function()
			local chrome = playerGui:WaitForChild("HudChrome", 10)
			local racer = playerGui:WaitForChild("RacerHud", 10)
			local worldHud = playerGui:WaitForChild("WorldHud", 10)
			local squad = playerGui:WaitForChild("SquadChip", 10)
			for name, gui in { HudChrome = chrome, RacerHud = racer, WorldHud = worldHud, SquadChip = squad } do
				h.check(res, "gui_" .. name, gui ~= nil, true, gui ~= nil)
			end
			player:SetAttribute("SquadFriends", 2)
			task.wait(0.3)

			local top = chrome and chrome:FindFirstChild("TopRight")
			local face = racer and racer:FindFirstChild("Turbo") and racer.Turbo:FindFirstChild("Face")
			local pills = {
				Daily = top and top:FindFirstChild("Daily"),
				Market = top and top:FindFirstChild("Market"),
				Settings = top and top:FindFirstChild("Settings"),
				WorldLabel = worldHud and worldHud:FindFirstChild("WorldLabel"),
				SquadChip = squad and squad:FindFirstChild("Chip"),
			}
			local byTarget, stray = glows()
			list("glow_has_target", stray)

			local function glowChecks(name, target)
				local found = byTarget[target] or {}
				h.check(res, name .. "_one_glow", #found, 1, #found == 1)
				local glow = found[1]
				if not glow then
					return
				end
				local gui = target:FindFirstAncestorWhichIsA("LayerCollector")
				local wrong = {}
				if not glow:IsA("ImageLabel") then
					table.insert(wrong, "not an ImageLabel: " .. glow.ClassName)
				else
					if glow.Image ~= Trim.GlowImage then
						table.insert(wrong, "Image " .. glow.Image)
					end
					if not same(glow.ImageColor3, Trim.Glow) then
						table.insert(wrong, "ImageColor3 " .. tostring(glow.ImageColor3))
					end
					if not near(glow.ImageTransparency, Trim.GlowTransparency) then
						table.insert(wrong, "ImageTransparency " .. glow.ImageTransparency)
					end
					if glow.BackgroundTransparency ~= 1 then
						table.insert(wrong, "has a background")
					end
				end
				-- behind the shape: a direct child of the same ScreenGui, below the shape's top frame, in no layout
				if glow.Parent ~= gui then
					table.insert(wrong, "parent " .. glow.Parent:GetFullName())
				elseif glow.ZIndex >= topOf(target).ZIndex then
					table.insert(wrong, ("ZIndex %d not under %d"):format(glow.ZIndex, topOf(target).ZIndex))
				end
				if gui and gui:FindFirstChildWhichIsA("UIGridStyleLayout") then
					table.insert(wrong, "in a layout")
				end
				list(name .. "_glow_look", wrong)
				-- the shape's rect grown by GlowSize on every side, shown with the shape
				local grow = Vector2.new(Trim.GlowSize, Trim.GlowSize)
				local p = (glow.AbsolutePosition - (target.AbsolutePosition - grow)).Magnitude
				local s = (glow.AbsoluteSize - (target.AbsoluteSize + 2 * grow)).Magnitude
				h.check(res, name .. "_glow_around", ("%.1f %.1f"):format(p, s), "<= 1.5", p <= 1.5 and s <= 1.5)
				h.check(res, name .. "_glow_shown", glow.Visible, target.Visible, glow.Visible == true)
			end

			-- Pills, the World label and the Squad chip.
			for name, pill in pills do
				h.check(res, name .. "_exists", pill ~= nil, true, pill ~= nil)
				if pill then
					h.check(
						res,
						name .. "_lacquer",
						tostring(pill.BackgroundColor3) .. " " .. pill.BackgroundTransparency,
						tostring(Trim.Lacquer) .. " " .. Trim.LacquerTransparency,
						same(pill.BackgroundColor3, Trim.Lacquer)
							and near(pill.BackgroundTransparency, Trim.LacquerTransparency)
					)
					local corner = pill:FindFirstChildOfClass("UICorner")
					local round = corner ~= nil and corner.CornerRadius.Scale >= 0.5
					h.check(res, name .. "_still_round", round, true, round)
					local rim = rimOf(pill)
					h.check(
						res,
						name .. "_gold_rim",
						rim ~= nil and tostring(rim.Color),
						tostring(Trim.Gold),
						goodRim(rim)
					)
					glowChecks(name, pill)
					-- text: still fits, keeps the dark outline (the label's first UIStroke)
					local texts = {}
					if pill:IsA("TextLabel") then
						table.insert(texts, pill)
					end
					for _, d in pill:GetDescendants() do
						if d:IsA("TextLabel") and d.Text ~= "" and d.Name ~= "Badge" then
							table.insert(texts, d)
						end
					end
					for _, t in texts do
						local stroke = t:FindFirstChildOfClass("UIStroke")
						local outlined = stroke ~= nil
							and stroke.ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual
							and same(stroke.Color, UiTheme.Outline)
						h.check(res, name .. "_" .. t.Name .. "_outlined", outlined, true, outlined)
						h.check(res, name .. "_" .. t.Name .. "_fits", t.TextFits, true, t.TextFits == true)
						local white = same(t.TextColor3, Palette.White) or same(t.TextColor3, Palette.Gold)
						h.check(
							res,
							name .. "_" .. t.Name .. "_colour_kept",
							tostring(t.TextColor3),
							"white or gold",
							white
						)
					end
				end
			end

			-- Turbo bar: lacquer track, gold rim, glow; gold to vermilion fill.
			h.check(res, "turbo_face_exists", face ~= nil, true, face ~= nil)
			if face then
				-- a UIGradient multiplies the fill colour, so no gradient may draw over the lacquer
				local lacquer = same(face.BackgroundColor3, Trim.Lacquer)
				for _, g in face:GetChildren() do
					if g:IsA("UIGradient") and g.Enabled then
						lacquer = false
					end
				end
				h.check(res, "turbo_track_lacquer", tostring(face.BackgroundColor3), tostring(Trim.Lacquer), lacquer)
				local rim = face:FindFirstChildOfClass("UIStroke")
				h.check(res, "turbo_gold_rim", rim and tostring(rim.Color), tostring(Trim.Gold), goodRim(rim))
				glowChecks("turbo", face)
				local fill = face:FindFirstChild("TurboFill")
				local neon = fill and fill:FindFirstChild("NeonFill")
				local fkeys = neon and neon:IsA("UIGradient") and neon.Color.Keypoints
				local graded = fkeys ~= nil
					and same(fkeys[1].Value, Trim.FillFrom)
					and same(fkeys[#fkeys].Value, Trim.FillTo)
					and same(fill.BackgroundColor3, Palette.White)
				h.check(res, "turbo_fill_gradient", graded, true, graded)
				local label = face:FindFirstChild("TurboLabel")
				local stroke = label and label:FindFirstChildOfClass("UIStroke")
				local kept = label ~= nil and label.TextFits and stroke ~= nil and stroke.Color == UiTheme.Outline
				h.check(res, "turbo_label_fits_outlined", kept, true, kept)
			end

			-- Team circles: lacquer and the gold rim, no glow; the team ring keeps its colours.
			local level = racer and racer:FindFirstChild("Level")
			local row = level and level:FindFirstChild("Team")
			local function circles()
				local wrong = {}
				for n = 1, TEAM_SIZE do
					local slot = row and row:FindFirstChild("Slot" .. n)
					local ring = slot and slot:FindFirstChildOfClass("UIStroke")
					if not (slot and ring) then
						table.insert(wrong, "Slot" .. n .. " or its ring missing")
					else
						if
							not (
								same(slot.BackgroundColor3, Trim.Lacquer)
								or same(slot.BackgroundColor3, Palette.TeamTired)
							)
						then
							table.insert(wrong, ("Slot%d face %s"):format(n, tostring(slot.BackgroundColor3)))
						end
						if
							not (
								same(ring.Color, Palette.TeamRing)
								or same(ring.Color, Palette.Gold)
								or same(ring.Color, Palette.TeamGrey)
							)
						then
							table.insert(wrong, ("Slot%d ring %s"):format(n, tostring(ring.Color)))
						end
						local rimFrame = slot:FindFirstChild("NeonRim")
						if not (rimFrame and rimFrame:IsA("Frame") and goodRim(rimOf(slot))) then
							table.insert(wrong, ("Slot%d gold rim missing"):format(n))
						elseif rimFrame.BackgroundTransparency ~= 1 or rimFrame.Active then
							table.insert(wrong, ("Slot%d rim frame is filled or takes input"):format(n))
						elseif
							rimFrame.AbsolutePosition.X < slot.AbsolutePosition.X - 0.5
							or rimFrame.AbsoluteSize.X > slot.AbsoluteSize.X + 0.5
						then
							table.insert(wrong, ("Slot%d rim frame reaches past the circle"):format(n))
						end
						if byTarget[slot] then
							table.insert(wrong, ("Slot%d has a glow"):format(n))
						end
					end
				end
				return wrong
			end
			local wrong = circles()
			local settleBy = os.clock() + 1 -- a state change tweens the face over 0.35 s
			while #wrong > 0 and os.clock() < settleBy do
				task.wait(0.1)
				wrong = circles()
			end
			list("team_circles_trim", wrong)

			-- Team bonus plate and info card (spec Q2: one switch, Trim.TeamPlates).
			local overlay = level and level:FindFirstChild("TeamOverlay")
			for _, name in { "Bonus", "InfoCard" } do
				local plate = overlay and overlay:FindFirstChild(name)
				h.check(res, "plate_" .. name .. "_exists", plate ~= nil, true, plate ~= nil)
				if plate then
					local want = Trim.TeamPlates and Trim.Lacquer or Palette.TeamPlate
					h.check(
						res,
						"plate_" .. name .. "_colour",
						tostring(plate.BackgroundColor3),
						tostring(want),
						same(plate.BackgroundColor3, want)
					)
					local rim = rimOf(plate)
					if name == "InfoCard" then
						rim = plate:FindFirstChildOfClass("UIStroke") -- the card's own edge stroke turns into the rim
					end
					local rimmed = goodRim(rim)
					h.check(
						res,
						"plate_" .. name .. "_rim",
						rimmed,
						Trim.TeamPlates == true,
						rimmed == (Trim.TeamPlates == true)
					)
					if byTarget[plate] then
						h.check(res, "plate_" .. name .. "_no_glow", false, true, false)
					end
				end
			end

			-- Count badges: sakura pink with a white count.
			local badges = {}
			for _, d in chrome and chrome:GetDescendants() or {} do
				if d.Name == "Badge" and d:IsA("TextLabel") then
					if not same(d.BackgroundColor3, Trim.Alert) or not same(d.TextColor3, Palette.White) then
						table.insert(badges, ("%s %s"):format(d:GetFullName(), tostring(d.BackgroundColor3)))
					end
					badges.n = (badges.n or 0) + 1
				end
			end
			h.check(res, "badges_found", badges.n or 0, ">= 1", (badges.n or 0) >= 1)
			badges.n = nil
			list("badges_alert", badges)

			-- Glows only on the five pills and the Turbo bar.
			local allowed = { [face or false] = true }
			for _, pill in pills do
				allowed[pill] = true
			end
			local extra = {}
			for target in byTarget do
				if not allowed[target] then
					table.insert(extra, target:GetFullName())
				end
			end
			list("glow_only_pills_and_turbo", extra)
		end)
		player:SetAttribute("SquadFriends", before)
		h.check(res, "ran_without_error", ok and "ok" or tostring(err), "ok", ok)
	end

	return { Scenarios = scenarios }
end

return Module
