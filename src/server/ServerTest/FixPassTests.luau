--!nonstrict
-- BRIEF: the UI fix pass (owner 2026-12-08, "start the fix pass too"): the parts that run without the engine. Item 1, the
-- phone panel band (design doc 4.42 "Panel size" as amended 2026-12-08, docs/UI_SCROLL_SPEC.md "Phone band"): the band
-- maths in Shared/PanelBandMath, desktop unchanged. Item 3, gifting text matches the real state (GAMEPASS_SHOP_SPEC,
-- GIFT_SPEC section 5): only giftable sections draw a Gift pill (MonetizationConfig.ShowsGift). Item 2, owned-state text
-- tokens (UiTheme.Owned) read clearly on their plates. The drawn checks are the Studio UI scenario ui_fix_pass.
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.fix_pass
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Tests = {}

local READABLE = 4.5 -- WCAG AA for text

-- The band before the fix (Client/PanelBand.Rect as of 31320f35), for the "desktop unchanged" checks.
local function oldRect(m)
	local margin = math.max(m.GridRight, m.ViewportX - m.ShopLeft) + 8
	local bottom = m.TurboTop
	if m.MoneyTop then
		bottom = math.min(bottom, m.MoneyTop)
	end
	local top = math.max(m.Inset + 8, m.RaceBottom + m.Inset + 8 - 24)
	return margin, top, m.ViewportX - margin, bottom + m.Inset - 4
end

function Tests.fix_pass()
	local r, flag = H.report("fix_pass")
	local band = H.module(Shared, "PanelBandMath")
	local money = H.module(Shared, "MonetizationConfig")
	local theme = H.module(Shared, "UiTheme")
	flag("band_math_api", band ~= nil and type(band.Rect) == "function" and type(band.IsPhone) == "function")
	flag("shows_gift_api", money ~= nil and type(money.ShowsGift) == "function")
	flag("owned_tokens", theme ~= nil and type(theme.Owned) == "table")

	-- Item 1: the phone band (proposed numbers: inset + 8 to the bottom - 8; sides unchanged)
	if band and type(band.Rect) == "function" then
		local desktop = {
			ViewportX = 1920,
			ViewportY = 1080,
			Inset = 58,
			GridRight = 150,
			ShopLeft = 1770,
			RaceBottom = 140,
			TurboTop = 960,
			MoneyTop = nil,
		}
		local a = { band.Rect(desktop) }
		local b = { oldRect(desktop) }
		flag(
			"desktop_band_unchanged",
			a[1] == b[1] and a[2] == b[2] and a[3] == b[3] and a[4] == b[4],
			table.concat(a, ","),
			table.concat(b, ",")
		)
		local tablet = table.clone(desktop)
		tablet.ViewportX, tablet.ViewportY, tablet.ShopLeft, tablet.TurboTop = 1180, 820, 1040, 720
		local t1, t2 = { band.Rect(tablet) }, { oldRect(tablet) }
		flag("tablet_band_unchanged", t1[2] == t2[2] and t1[4] == t2[4], table.concat(t1, ","), table.concat(t2, ","))
		-- An 874 x 402 landscape phone (the HUD's phone scale 0.68 and its 8 px edge offsets)
		local phone = {
			ViewportX = 874,
			ViewportY = 402,
			Inset = 58,
			GridRight = 84,
			ShopLeft = 790,
			RaceBottom = 70,
			TurboTop = 250,
			MoneyTop = nil,
		}
		local left, top, right, bottom = band.Rect(phone)
		local _, oldTop, _, oldBottom = oldRect(phone)
		flag("phone_is_phone", band.IsPhone(402) == true and band.IsPhone(501) == false)
		flag("phone_top_inset_plus_8", top == 58 + 8, top, 66)
		flag("phone_bottom_screen_minus_8", bottom == 402 - 8, bottom, 394)
		local oldLeft, _, oldRight = oldRect(phone)
		flag(
			"phone_sides_unchanged",
			left == oldLeft and right == oldRight,
			left .. "," .. right,
			oldLeft .. "," .. oldRight
		)
		-- the frame keeps its phone aspect (650 x 420), so the drawn size follows the height when the band is wide enough
		local function k(t, b2, l, rr)
			return math.min((rr - l) / 650, (b2 - t) / 420)
		end
		local gain = k(top, bottom, left, right) / k(oldTop, oldBottom, left, right)
		flag("phone_panel_grows", gain >= 1.5, math.floor(gain * 100) / 100, 1.5)
	end

	-- Item 3: a Gift pill only where gifting exists (potion packs and the bundle); none on gamepasses or Server Luck
	if money and type(money.ShowsGift) == "function" then
		flag("gift_pill_on_potions", money.ShowsGift("Potions") == true)
		flag("gift_pill_on_bundle", money.ShowsGift("Bundle") == true)
		flag("no_gift_pill_on_gamepasses", money.ShowsGift("Gamepasses") == false)
		flag("no_gift_pill_on_server_luck", money.ShowsGift("ServerLuck") == false)
		local giftable = 0
		for _, product in money.Products do
			if money.ShowsGift(product.Section) then
				giftable += (product.GiftProductId or 0) > 0 and 1 or 0
			end
		end
		flag("every_gift_pill_has_a_gift_id", giftable == 5, giftable, 5)
	end

	-- Item 2: owned-state text tokens read on their own plates
	if theme and type(theme.Owned) == "table" then
		local owned = theme.Owned
		for _, pair in { { "Text", "Plate" }, { "CardText", "Card" } } do
			local fg, bg = owned[pair[1]], owned[pair[2]]
			local ok = typeof(fg) == "Color3" and typeof(bg) == "Color3"
			local ratio = ok and H.contrast(fg, bg) or 0
			flag("owned_" .. pair[1] .. "_readable", ratio >= READABLE, math.floor(ratio * 100) / 100, READABLE)
		end
	end
	return r
end

return Tests
