--!nonstrict
-- BRIEF: design doc 4.46 "Not in scope" as amended 2026-12-08 ("neon dojo trim"), docs/UI_NEON_TRIM_SPEC.md section 1,
-- docs/UPGRADE_TREE_SPEC.md section 5 "Colours". The Upgrades tree is recoloured from navy and cyan to ink and gold through
-- Shared/UpgradeTreeLook, built from UiTheme.Trim tokens only; every tile state stays told apart. Display only. The drawn
-- tree and its unchanged layout are checked in Studio by the UI scenario ui_upgrades_trim.
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.upgrade_tree_look
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Tests = {}

local NAVY_CYAN = { -- the old look's colours: none may stay
	Color3.fromRGB(30, 216, 255), -- cyan
	Color3.fromRGB(27, 33, 46), -- dark navy face
	Color3.fromRGB(7, 15, 24), -- navy backdrop
	Color3.fromRGB(10, 19, 38), -- navy shadow
	Color3.fromRGB(57, 221, 255), -- ZoomIn cyan
	Color3.fromRGB(18, 81, 123), -- ZoomIn shadow
	Color3.fromRGB(41, 48, 85), -- ZoomOut shadow
}
local STATES = { "owned", "buyable", "money", "gated", "locked" }
local DISTINCT = 0.25 -- summed |dR| + |dG| + |dB| (0..3) for two colours to read apart (proposed)
local EDGE_CONTRAST = 2.5 -- WCAG ratio of a hex edge over its face, at least (the old grey edge was 2.3)

local function same(a, b)
	return typeof(a) == "Color3"
		and typeof(b) == "Color3"
		and math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 1 / 255
end
local function apart(a, b)
	return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B)
end

function Tests.upgrade_tree_look()
	local r, flag = H.report("upgrade_tree_look")
	local theme = H.module(Shared, "UiTheme")
	local look = H.module(Shared, "UpgradeTreeLook")
	local api = theme ~= nil
		and type(theme.Trim) == "table"
		and look ~= nil
		and type(look.Tile) == "function"
		and type(look.ForState) == "function"
	flag("upgrade_tree_look_api", api == true)
	if not api then
		return r
	end
	local trim = theme.Trim
	-- Navy -> Trim.Ink / Trim.InkDeep, cyan -> Trim.Gold (UI_NEON_TRIM_SPEC section 1; mapping in UPGRADE_TREE_SPEC 5)
	flag("backdrop_inkdeep", same(look.Backdrop, trim.InkDeep))
	flag("backdrop_transparency_kept", look.BackdropTransparency == 0.38, look.BackdropTransparency, 0.38)
	flag("shadow_inkdeep", same(look.Shadow, trim.InkDeep))
	flag("plate_ink", same(look.Plate, trim.Ink))
	flag("zoom_in_gold", same(look.ZoomIn, trim.Gold))
	flag("zoom_shadow_inkdeep", same(look.ZoomShadow, trim.InkDeep))
	local start = look.Start
	flag("start_face_gold", start ~= nil and same(start.Face, trim.Gold))
	local rows = {}
	for _, state in STATES do
		rows[state] = look.ForState(state)
		flag("state_row_" .. state, type(rows[state]) == "table" and typeof(rows[state].Face) == "Color3")
	end
	if not (rows.owned and rows.buyable and rows.money and rows.gated and rows.locked) then
		return r
	end
	flag("owned_face_gold", same(rows.owned.Face, trim.Gold))
	flag("owned_edge_white", same(rows.owned.Edge, theme.Palette.White))
	flag("buyable_edge_gold", same(rows.buyable.Edge, trim.Gold))
	for _, state in { "buyable", "money", "gated", "locked" } do
		flag(state .. "_face_ink", same(rows[state].Face, trim.Ink))
	end
	-- Tile() is ForState() of the server's state (owned, CanBuy, reason)
	flag("tile_owned", same(look.Tile(true, false, "owned").Face, rows.owned.Face))
	flag("tile_buyable", same(look.Tile(false, true, nil).Edge, rows.buyable.Edge))
	flag("tile_money", same(look.Tile(false, false, "money").Edge, rows.money.Edge))
	flag("tile_locked", look.Tile(false, false, "locked").Price == nil)
	-- Each state still reads apart: owned by its gold face, buyable by its gold edge, short / gated / locked by the muted
	-- edge, the red price and the "?" (locked draws no price); prices keep green for affordable and red for short.
	flag(
		"owned_vs_buyable_face",
		apart(rows.owned.Face, rows.buyable.Face) >= DISTINCT,
		apart(rows.owned.Face, rows.buyable.Face),
		DISTINCT
	)
	flag(
		"buyable_vs_short_edge",
		apart(rows.buyable.Edge, rows.money.Edge) >= DISTINCT,
		apart(rows.buyable.Edge, rows.money.Edge),
		DISTINCT
	)
	flag(
		"owned_vs_buyable_edge",
		apart(rows.owned.Edge, rows.buyable.Edge) >= DISTINCT,
		apart(rows.owned.Edge, rows.buyable.Edge),
		DISTINCT
	)
	flag(
		"owned_vs_short_edge",
		apart(rows.owned.Edge, rows.money.Edge) >= DISTINCT,
		apart(rows.owned.Edge, rows.money.Edge),
		DISTINCT
	)
	flag("buyable_price_green", same(rows.buyable.Price, theme.Palette.Money))
	flag("owned_price_green", same(rows.owned.Price, theme.Palette.Money))
	flag(
		"short_price_red",
		rows.money.Price ~= nil and rows.money.Price.R > rows.money.Price.G and rows.money.Price.R > rows.money.Price.B
	)
	flag("gated_price_red", rows.gated.Price ~= nil and rows.gated.Price.R > rows.gated.Price.G)
	flag("locked_no_price", rows.locked.Price == nil)
	-- states read by their edge (owned reads by its gold face; its white edge on gold is about 1.75, as on cyan before)
	for _, state in { "buyable", "money", "gated", "locked" } do
		local ratio = H.contrast(rows[state].Edge, rows[state].Face)
		flag("edge_contrast_" .. state, ratio >= EDGE_CONTRAST, math.floor(ratio * 100) / 100, EDGE_CONTRAST)
	end
	local faceRatio = H.contrast(rows.owned.Face, rows.buyable.Face)
	flag("owned_face_contrast", faceRatio >= EDGE_CONTRAST, math.floor(faceRatio * 100) / 100, EDGE_CONTRAST)
	-- No navy or cyan left anywhere in the look
	local used = { look.Backdrop, look.Shadow, look.Plate, look.ZoomIn, look.ZoomShadow, start.Face, start.Edge }
	for _, state in STATES do
		table.insert(used, rows[state].Face)
		table.insert(used, rows[state].Edge)
	end
	local left = 0
	for _, colour in used do
		for _, old in NAVY_CYAN do
			left += same(colour, old) and 1 or 0
		end
	end
	flag("no_navy_or_cyan_left", left == 0, left, 0)
	return r
end

return Tests
