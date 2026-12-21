--!nonstrict
-- BRIEF: the duel panels' area (docs/DUEL_SPEC.md section 3: centred, below the Race button and above the TURBO bar;
-- docs/BUGS.md duel-panels-text-under-13). Client/DuelUi fits both duel panels in Shared/PanelBandMath.DuelArea: the
-- panel band's sides (Client/PanelBand, design doc 4.42) with its top held GAP below the Race anchor and its bottom GAP
-- above the TURBO bar, so the DUEL_SPEC rule holds and the Index frame draws Body text at 13 px or more on desktop
-- (design doc 4.42 "Nothing under 13 px"). Phones (viewport height 500 or less) are reported, not judged: the rule's
-- area there is shorter than a 13 px Body needs (owner question, OWNER_QUESTIONS "Duel panels: DUEL_SPEC 3 vs design
-- doc 4.42"). The drawn check is the Studio scenario ui_fix_text_floor (Client/UiTest/UiFixHud, duel block).
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.duel_band
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Tests = {}

local FLOOR = 13 -- px (design doc 4.42)
local BODY_UNITS = 28 -- Client/AnimeSkin.UnitSize.Body: the duel panels' smallest role (opponent line, invite text)
local FRAME = { W = 1200, H = 620, PhoneW = 650, PhoneH = 420 } -- Client/AnimeSkin.Units (IndexStyle.Frame)

function Tests.duel_band()
	local r, flag = H.report("duel_band")
	local band = H.module(Shared, "PanelBandMath")
	flag("duel_area_api", band ~= nil and type(band.DuelArea) == "function" and type(band.Rect) == "function")
	if not (band and type(band.DuelArea) == "function") then
		return r
	end
	local gap = band.GAP

	-- The frame's k in the area: its aspect fits inside (FitWithinMaxSize), at most the frame's width.
	local function bodyPx(vpY, left, top, right, bottom)
		local small = band.IsPhone(vpY)
		local w, h = small and FRAME.PhoneW or FRAME.W, small and FRAME.PhoneH or FRAME.H
		local k = math.min(math.min(FRAME.W, right - left) / w, (bottom - top) / h)
		return BODY_UNITS * k
	end
	local function round(x)
		return math.floor(x * 100 + 0.5) / 100
	end

	-- Desktop windows: the Studio World 2 window (1271 x 599; its HUD read from PanelBand.Rect in Studio 2026-12-21:
	-- band 110..1161 x 95.9..473.2) and a 1920 x 1080 desktop (FixPassTests' fixture).
	local desktops = {
		{
			Name = "w2_1271x599",
			ViewportX = 1271,
			ViewportY = 599,
			Inset = 58,
			GridRight = 102,
			ShopLeft = 1169,
			RaceBottom = 53.93,
			TurboTop = 419.17,
		},
		{
			Name = "desktop_1920x1080",
			ViewportX = 1920,
			ViewportY = 1080,
			Inset = 58,
			GridRight = 150,
			ShopLeft = 1770,
			RaceBottom = 140,
			TurboTop = 960,
		},
	}
	for _, m in desktops do
		local bl, bt, br, bb = band.Rect(m)
		local raceBottom, turboTop = m.RaceBottom + m.Inset, m.TurboTop + m.Inset
		local left, top, right, bottom = band.DuelArea(bl, bt, br, bb, raceBottom, turboTop)
		local tag = m.Name
		flag(tag .. "_sides_are_the_band", left == bl and right == br, left .. "," .. right, bl .. "," .. br)
		flag(tag .. "_below_race", top >= raceBottom + gap - 0.01, round(top), round(raceBottom + gap))
		flag(tag .. "_above_turbo", bottom <= turboTop - gap + 0.01, round(bottom), round(turboTop - gap))
		flag(tag .. "_inside_band", top >= bt and bottom <= bb, round(top) .. ".." .. round(bottom), bt .. ".." .. bb)
		local px = bodyPx(m.ViewportY, left, top, right, bottom)
		flag(tag .. "_body_13px", px >= FLOOR - 0.01, round(px), FLOOR)
	end

	-- A landscape phone (FixPassTests' 874 x 402 fixture): the rule's area is kept; its Body size is reported.
	local phone = {
		ViewportX = 874,
		ViewportY = 402,
		Inset = 58,
		GridRight = 84,
		ShopLeft = 790,
		RaceBottom = 70,
		TurboTop = 250,
	}
	local bl, bt, br, bb = band.Rect(phone)
	local raceBottom, turboTop = phone.RaceBottom + phone.Inset, phone.TurboTop + phone.Inset
	local left, top, right, bottom = band.DuelArea(bl, bt, br, bb, raceBottom, turboTop)
	local inRule = top >= raceBottom + gap - 0.01 and bottom <= turboTop - gap + 0.01
	flag(
		"phone_area_between_race_and_turbo",
		inRule,
		("%s..%s, Body %s px (reported)"):format(
			round(top),
			round(bottom),
			round(bodyPx(402, left, top, right, bottom))
		),
		"below Race + gap, above TURBO - gap"
	)
	-- A HUD that is not there yet (no band) gives no area
	flag("no_band_no_area", band.DuelArea(nil, nil, nil, nil, raceBottom, turboTop) == nil)
	return r
end

return Tests
