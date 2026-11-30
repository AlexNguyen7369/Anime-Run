--!nonstrict
-- World labels: every BillboardGui the game puts in Workspace carries this CollectionService tag where it is made (server
-- or client; a tag replicates and survives Clone), so a script that needs them all reads GetTagged and the tag's
-- added/removed signals instead of a session-long Workspace.DescendantAdded hook (docs/audit/2026-11-29/performance.md
-- PERF-08). Client/SidekickUi hides them while the summon preview is open.
local CollectionService = game:GetService("CollectionService")

local WorldLabel = {}

WorldLabel.TAG = "WorldLabel"

-- Tags `gui` and returns it.
function WorldLabel.Tag(gui)
	CollectionService:AddTag(gui, WorldLabel.TAG)
	return gui
end

return WorldLabel
