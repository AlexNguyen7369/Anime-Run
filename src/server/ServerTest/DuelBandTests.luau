--!nonstrict
-- BRIEF: the duel panels in the shared panel band (docs/DUEL_SPEC.md section 3, owner 2026-12-21: like every other
-- panel, design doc 4.42 "Panel size"; the phone band on phones, docs/UI_SCROLL_SPEC.md "Phone band"). Client/DuelUi
-- fits both panels with Client/PanelBand.Fit (at most the frame's width, the frame's aspect inside the band), so the
-- Index frame's k is min(band width, frame width) / frame width and band height / frame height. At each judged window
-- the smallest roles the duel panels draw (Body: the opponent line and the invite text; Item: the track names and the
-- buttons) read at 13 px or more (design doc 4.42 "Nothing under 13 px"). Geometry in Studio: ui_layout's band
-- checks (duel_*_inside_band, _clear_of_nav, _band_centred_y, ...); drawn text: ui_fix_text_floor's duel block.
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.duel_band
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Tests = {}

local FLOOR = 13 -- px (design doc 4.42)
-- Client/AnimeSkin.UnitSize: the duel panels' smallest roles
local ROLES = { Body = 28, Item = 34 }
local FRAME = { W = 1200, H = 620, PhoneW = 650, PhoneH = 420 } -- Client/AnimeSkin.Units (IndexStyle.Frame)

-- The windows the lead named (2026-12-21): a landscape phone, a short and a regular Studio window; and a large desktop. HUD numbers: the
-- phone's are FixPassTests' 874 x 402 fixture (its 0.68 HUD scale; the columns 84 px from each edge, so at 1271 wide
-- the right column starts 1271 - 84); 1271 x 599 is the W2 window read from PanelBand.Rect in Studio (2026-12-21).
local WINDOWS = {
	{
		Name = "phone_874x402",
		ViewportX = 874,
		ViewportY = 402,
		Inset = 58,
		GridRight = 84,
		ShopLeft = 790,
		RaceBottom = 70,
		TurboTop = 250,
	},
	{
		Name = "short_1271x406",
		ViewportX = 1271,
		ViewportY = 406,
		Inset = 58,
		GridRight = 84,
		ShopLeft = 1187,
		RaceBottom = 70,
		TurboTop = 254,
	},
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
	-- a 1920 x 1080 desktop (FixPassTests' fixture; judged by duel_band before 2026-12-21 too)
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

function Tests.duel_band()
	local r, flag = H.report("duel_band")
	local band = H.module(Shared, "PanelBandMath")
	flag("band_math_api", band ~= nil and type(band.Rect) == "function" and type(band.IsPhone) == "function")
	if not (band and type(band.Rect) == "function") then
		return r
	end
	-- the L10 special case is retired: nothing but the band places a duel panel
	flag("duel_area_retired", band.DuelArea == nil)
	local function round(x)
		return math.floor(x * 100 + 0.5) / 100
	end
	for _, m in WINDOWS do
		local left, top, right, bottom = band.Rect(m)
		local phone = band.IsPhone(m.ViewportY)
		local fw, fh = phone and FRAME.PhoneW or FRAME.W, phone and FRAME.PhoneH or FRAME.H
		-- Client/PanelBand.Fit: width min(maxWidth = Units.W, band width), height the band's; the aspect inside it
		local k = math.min(math.min(FRAME.W, right - left) / fw, (bottom - top) / fh)
		flag(
			m.Name .. "_band_found",
			right > left and bottom > top,
			("%s..%s x %s..%s"):format(left, right, top, bottom)
		)
		for role, units in ROLES do
			local px = units * k
			flag(("%s_%s_13px"):format(m.Name, role), px >= FLOOR - 0.01, round(px), FLOOR)
		end
	end
	return r
end

return Tests
