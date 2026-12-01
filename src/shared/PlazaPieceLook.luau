--!nonstrict
-- The Summon altar's look (WORLD_REDESIGN_SPEC 4.2), display only: its mesh parts are tagged (Shared/PlazaPieces ALTAR_TAGS).
-- Since the Sakura Dojo Hub (item 5, owner 2026-11-30) every player sees the open altar: the locked look is scrapped, so an
-- Unlocked part is always shown and a Locked one (none is placed any more) always hidden. Client/SidekickAltarView applies it.
local CollectionService = game:GetService("CollectionService")
local PlazaPieces = require(script.Parent.PlazaPieces)

local PlazaPieceLook = {}

-- A tagged part shown or not, with its lights (by their range: REDUCED EFFECTS owns Enabled and Brightness); a glow part never casts a shadow.
function PlazaPieceLook.Show(part, shown)
	part.Transparency = shown and 0 or 1
	part.CastShadow = shown and string.sub(part.Name, 1, 5) ~= "Glow_"
	for _, light in part:GetChildren() do
		if light:IsA("Light") then
			local range = light:GetAttribute("ShownRange") or light.Range
			light:SetAttribute("ShownRange", range)
			light.Range = shown and range or 0
		end
	end
end

-- `_locked` (the player's old rebirth state) no longer changes anything: the open altar for everyone.
function PlazaPieceLook.Altar(_locked)
	for state, tag in PlazaPieces.ALTAR_TAGS do
		for _, part in CollectionService:GetTagged(tag) do
			PlazaPieceLook.Show(part, state ~= "Locked")
		end
	end
end

return PlazaPieceLook
