--!nonstrict
-- The plaza's ProximityPrompts (Shared/SpawnArea, docs/WORLD_REDESIGN_SPEC.md section 4) open the existing panels,
-- exactly as their HUD tiles do. The Market (MarketService) and the sensei (CheckpointUi) wire their own prompts. The
-- Sakura Dojo Hub's prompts (Summon altar, Team, Items, Quests, Boss Gate) are the server's to decide (Server/HubPrompts,
-- Client/HubPrompts): they are not opened here.
local ProximityPromptService = game:GetService("ProximityPromptService")
local PanelSwitch = require(script.Parent:WaitForChild("PanelSwitch"))

local PANEL = {
	OpenShop = "Shop",
	OpenIndex = "Index",
}

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	local panel = PANEL[prompt.Name]
	if panel and prompt:IsDescendantOf(workspace) then
		PanelSwitch.Action(panel)
	end
end)
