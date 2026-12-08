--!nonstrict
-- The Upgrades tree's colours (design doc 4.46 "Not in scope" as amended 2026-12-08, "neon dojo trim";
-- docs/UPGRADE_TREE_SPEC.md section 5 "Colours", docs/UI_NEON_TRIM_SPEC.md section 1). Built from UiTheme tokens only:
-- navy became Trim.Ink / Trim.InkDeep, cyan became Trim.Gold; the state colours that were neither are kept as they were.
-- Display only: Client UpgradeTreeView paints from here; the server decides every state.
local UiTheme = require(script.Parent:WaitForChild("UiTheme"))

local Trim, Palette = UiTheme.Trim, UiTheme.Palette
local Look = {}

-- Kept from before the recolour (neither navy nor cyan): the edge of a tile that can not be bought now, and a short price.
local MUTED_EDGE = Color3.fromRGB(82, 90, 100)
local SHORT_PRICE = Color3.fromRGB(255, 105, 105)

Look.Backdrop = Trim.InkDeep -- the full-screen panel behind the tree
Look.BackdropTransparency = 0.38
Look.Shadow = Trim.InkDeep -- each hex's drop shadow
Look.Plate = Trim.Ink -- the title and Money plates over the panning hexes
Look.ZoomIn = Trim.Gold -- the + button's face
Look.ZoomShadow = Trim.InkDeep -- the + and - buttons' shadows
Look.Start = { Face = Trim.Gold, Edge = Palette.White }

local STATES = {
	owned = { Face = Trim.Gold, Edge = Palette.White, Price = Palette.Money },
	buyable = { Face = Trim.Ink, Edge = Trim.Gold, Price = Palette.Money },
	money = { Face = Trim.Ink, Edge = MUTED_EDGE, Price = SHORT_PRICE },
	gated = { Face = Trim.Ink, Edge = MUTED_EDGE, Price = SHORT_PRICE },
	locked = { Face = Trim.Ink, Edge = MUTED_EDGE, Price = nil }, -- draws a large "?" and no price
}

-- One state's row: { Face, Edge, Price (nil: no price drawn) }; state is owned, buyable, money, gated or locked.
function Look.ForState(state)
	return STATES[state] or STATES.money
end

-- The row for a tile from the server's state: owned, UpgradeTree.CanBuy's ok and reason.
function Look.Tile(owned, canBuy, reason)
	if owned then
		return STATES.owned
	end
	if canBuy then
		return STATES.buyable
	end
	return Look.ForState(reason)
end

return Look
