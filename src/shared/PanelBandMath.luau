--!nonstrict
-- The panel band's maths (docs/HUD_LAYOUT_SPEC.md section 6; design doc 4.42 "Panel size"), apart from the HUD it measures
-- so it runs without the engine (Server/ServerTest/FixPassTests). Client/PanelBand measures, this decides.
-- Phones (owner 2026-12-08, design doc 4.42 as amended, docs/UI_SCROLL_SPEC.md "Phone band"; numbers **proposed**): at
-- viewport height PHONE_MAX_HEIGHT or less the band runs from the inset + PHONE_TOP_GAP to the screen bottom -
-- PHONE_BOTTOM_GAP, over the Race anchor and the TURBO bar; its sides keep the desktop rule.
local Math = {}

Math.GAP = 8 -- px clear of each icon column
Math.REACH_UP = 24 -- placeholder: above the hidden Race anchor (owner 2026-11-10)
Math.REACH_DOWN = 4 -- placeholder: above the TURBO bar
Math.PHONE_MAX_HEIGHT = 500 -- the phone test of Client/AnimeSkin and Client/HudChrome
Math.PHONE_TOP_GAP = 8 -- proposed
Math.PHONE_BOTTOM_GAP = 8 -- proposed

function Math.IsPhone(viewportY)
	return type(viewportY) == "number" and viewportY <= Math.PHONE_MAX_HEIGHT
end

-- Design doc 4.27: where the phone band reaches the screen bottom (height <= PHONE_MAX_HEIGHT) an open panel covers the
-- bottom HUD, so the Auto / Upgrade pair (owner 2026-12-09, Client/HudChrome) and the team row (owner 2026-12-21,
-- Client/TeamHud) hide while any panel is open. One condition for both; taller screens keep them drawn.
function Math.HideUnderPanel(viewportY, anyOpen)
	return Math.IsPhone(viewportY) and anyOpen == true
end

-- m: { ViewportX, ViewportY, Inset, GridRight, ShopLeft (column inner edges, badges included), RaceBottom, TurboTop (the HUD's
-- AbsolutePosition Y, under the top bar), MoneyTop (nil unless the Money read-out reaches into the band) }. Returns left,
-- top, right, bottom in IgnoreGuiInset screen offsets.
function Math.Rect(m)
	-- Both edges use the wider margin so the panel stays centred.
	local margin = math.max(m.GridRight, m.ViewportX - m.ShopLeft) + Math.GAP
	local right = m.ViewportX - margin
	if Math.IsPhone(m.ViewportY) then
		return margin, m.Inset + Math.PHONE_TOP_GAP, right, m.ViewportY - Math.PHONE_BOTTOM_GAP
	end
	local bottom = m.TurboTop
	if m.MoneyTop then
		bottom = math.min(bottom, m.MoneyTop)
	end
	local top = math.max(m.Inset + Math.GAP, m.RaceBottom + m.Inset + Math.GAP - Math.REACH_UP)
	return margin, top, right, bottom + m.Inset - Math.REACH_DOWN
end

-- The duel panels' area (docs/DUEL_SPEC.md section 3: centred, below the Race button and above the TURBO bar): the
-- band's sides (left, top, right, bottom from Math.Rect) with its top held GAP below the Race anchor's bottom and its
-- bottom GAP above the TURBO bar's top (raceBottom, turboTop in the same screen offsets as the band). nil without a band.
function Math.DuelArea(left, top, right, bottom, raceBottom, turboTop)
	if not (left and top and right and bottom and raceBottom and turboTop) then
		return nil
	end
	return left, math.max(top, raceBottom + Math.GAP), right, math.min(bottom, turboTop - Math.GAP)
end

return Math
