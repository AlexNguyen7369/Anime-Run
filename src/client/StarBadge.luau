--!nonstrict
-- Copies stars on a card (design doc 4.53, docs/STARS_SPEC.md 3; look and placement proposed): a row of 1-5 small gold
-- stars, a TextLabel named CopyStars with attribute CopyStars = the count, hidden at 0. Display only: the count comes from
-- the replicated GachaData.<id>.Copies through Shared/StarConfig; the server's numbers decide the Stamina.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local shared = ReplicatedStorage:WaitForChild("Shared")
local StarConfig = require(shared:WaitForChild("StarConfig"))
local UiTheme = require(shared:WaitForChild("UiTheme"))

local StarBadge = {}
StarBadge.NAME = "CopyStars"
StarBadge.GOLD = UiTheme.Palette.Unbanked

-- The Copies stars of owned character `id` for `player` (default the local player); 0 when not owned.
function StarBadge.Count(id, player)
	player = player or Players.LocalPlayer
	local data = player and player:FindFirstChild("GachaData")
	local entry = data and type(id) == "string" and data:FindFirstChild(id)
	return entry and StarConfig.StarLevel(entry:GetAttribute("Copies")) or 0
end

-- Puts (or updates) the CopyStars row in `parent` for `stars`. `props`: Position, AnchorPoint, TextSize (px, >= 13),
-- ZIndex, TextXAlignment. Returns the label.
function StarBadge.Set(parent, stars, props)
	stars = StarConfig.Clean(stars)
	local label = parent:FindFirstChild(StarBadge.NAME)
	if not label then
		label = Instance.new("TextLabel")
		label.Name = StarBadge.NAME
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextColor3 = StarBadge.GOLD
		label.TextStrokeTransparency = 1
		local edge = Instance.new("UIStroke")
		edge.Name = "Outline"
		edge.Color = UiTheme.Outline
		edge.Thickness = 1.5
		edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		edge.Parent = label
		label.Parent = parent
	end
	props = props or {}
	local size = math.max(13, props.TextSize or 18)
	label.TextSize = size
	label.AnchorPoint = props.AnchorPoint or Vector2.new(0, 0)
	label.Position = props.Position or UDim2.fromOffset(8, 8)
	-- wide enough for five stars at this size; the row grows from its anchored side
	label.Size = UDim2.fromOffset(math.ceil(size * 1.05) * StarConfig.MAX_STARS, size + 4)
	label.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	label.ZIndex = props.ZIndex or 8
	label.Text = StarConfig.Glyphs(stars)
	label.Visible = stars > 0
	label:SetAttribute("CopyStars", stars)
	return label
end

return StarBadge
