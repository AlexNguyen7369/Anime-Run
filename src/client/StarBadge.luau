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

-- Design doc 4.33 / 4.42 "Nothing under 13 px", on screen: a fixed TextSize is drawn times the UIScales above it (a
-- panel's Fit / BaseScale), so the row's size is raised until it draws at TEXT_FLOOR px. Motion scales (MotionScale,
-- HoverScale) rest at 1 and are left out, as RacerUiController's floorText does.
StarBadge.TEXT_FLOOR = 13
StarBadge.OUTLINE_FLOOR = 16
local function screenScale(gui)
	local scale, o = 1, gui
	while o and not o:IsA("LayerCollector") do
		local s = o:FindFirstChildOfClass("UIScale")
		if s and s.Name ~= "MotionScale" and s.Name ~= "HoverScale" then
			scale *= s.Scale
		end
		o = o.Parent
	end
	return scale
end

-- Every UIScale above `gui`, motion ones included: what its AbsoluteSize is drawn at right now.
local function drawnScale(gui)
	local scale, o = 1, gui
	while o and not o:IsA("LayerCollector") do
		local s = o:FindFirstChildOfClass("UIScale")
		if s then
			scale *= s.Scale
		end
		o = o.Parent
	end
	return scale
end

-- The label's size for its asked size and star count: at least TEXT_FLOOR px on screen, the box just wide enough for
-- the stars it shows (so five stars stay inside a card), plus 4 for the outline when there is one (16 px or more). With
-- FitWidth the asked size comes down (never under TEXT_FLOOR px on screen) until the row fits the parent's width with
-- the row's left inset free on both sides.
local function cell(size)
	return math.ceil(size * 1.05)
end
local function outlined(size, scale)
	return size * scale >= StarBadge.OUTLINE_FLOOR - 0.01 -- the same margin as ui_stars
end
local function pad(size, scale)
	return outlined(size, scale) and 4 or 0
end
local function layout(label)
	local asked = label:GetAttribute("AskedTextSize") or 18
	local scale = screenScale(label.Parent)
	local stars = math.max(1, label:GetAttribute("CopyStars") or 0)
	local least = scale > 0 and math.ceil(StarBadge.TEXT_FLOOR / scale - 1e-3) or StarBadge.TEXT_FLOOR
	local size = asked
	local parent = label.Parent
	if label:GetAttribute("FitWidth") and scale > 0 and parent and parent:IsA("GuiObject") then
		local now = drawnScale(parent)
		local width = (now > 0 and parent.AbsoluteSize.X / now or 0) - 2 * label.Position.X.Offset
		while width > 0 and size > least and cell(size) * stars + pad(size, scale) > width do
			size -= 1
		end
	end
	size = math.max(size, least)
	if label.TextSize ~= size then
		label.TextSize = size
	end
	local box = UDim2.fromOffset(cell(size) * stars + pad(size, scale), size + 4)
	if label.Size ~= box then
		label.Size = box
	end
	-- design doc 4.42 "no outline under 16 px" (STARS_SPEC 3): the dark outline only at 16 px or more on screen
	local edge = label:FindFirstChild("Outline")
	if outlined(size, scale) then
		if not edge then
			edge = Instance.new("UIStroke")
			edge.Name = "Outline"
			edge.Color = UiTheme.Outline
			edge.Thickness = 1.5
			edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
			edge.Parent = label
		end
	elseif edge then
		edge:Destroy()
	end
end

-- Re-lays the row out when a UIScale above it changes (a panel re-fit on resize) or it moves.
local watched = setmetatable({}, { __mode = "k" })
local function watch(label)
	local conns = watched[label]
	if conns then
		for _, c in conns do
			c:Disconnect()
		end
	end
	conns = {}
	watched[label] = conns
	local o = label.Parent
	while o and not o:IsA("LayerCollector") do
		local s = o:FindFirstChildOfClass("UIScale")
		if s and s.Name ~= "MotionScale" and s.Name ~= "HoverScale" then
			table.insert(
				conns,
				s:GetPropertyChangedSignal("Scale"):Connect(function()
					if label.Parent then
						layout(label)
					end
				end)
			)
		end
		o = o.Parent
	end
	-- FitWidth follows the parent's width (a grid re-fit)
	local parent = label.Parent
	if parent and parent:IsA("GuiObject") then
		table.insert(
			conns,
			parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
				if label.Parent == parent and label:GetAttribute("FitWidth") then
					layout(label)
				end
			end)
		)
	end
	-- a card is rebuilt often (Backpack render): its connections on the panel's long-lived UIScales go with it
	table.insert(
		conns,
		label.Destroying:Connect(function()
			for _, c in conns do
				c:Disconnect()
			end
			watched[label] = nil
		end)
	)
	table.insert(
		conns,
		label.AncestryChanged:Connect(function()
			if label.Parent then
				layout(label)
				watch(label)
			end
		end)
	)
end

-- Puts (or updates) the CopyStars row in `parent` for `stars`. `props`: Position, AnchorPoint, TextSize (the asked
-- size in the parent's units; raised to 13 px on screen), ZIndex, TextXAlignment, FitWidth (true: smaller, down to
-- 13 px, to fit the parent's width). Returns the label.
function StarBadge.Set(parent, stars, props)
	stars = StarConfig.Clean(stars)
	local label = parent:FindFirstChild(StarBadge.NAME)
	local fresh = label == nil
	if not label then
		label = Instance.new("TextLabel")
		label.Name = StarBadge.NAME
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.GothamBold
		label.TextColor3 = StarBadge.GOLD
		label.TextStrokeTransparency = 1
		label.Parent = parent
	end
	props = props or {}
	label:SetAttribute("AskedTextSize", math.max(StarBadge.TEXT_FLOOR, props.TextSize or 18))
	label.AnchorPoint = props.AnchorPoint or Vector2.new(0, 0)
	label.Position = props.Position or UDim2.fromOffset(8, 8)
	label.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	label.ZIndex = props.ZIndex or 8
	label.Text = StarConfig.Glyphs(stars)
	label.Visible = stars > 0
	label:SetAttribute("CopyStars", stars)
	label:SetAttribute("FitWidth", props.FitWidth == true or nil)
	layout(label)
	if fresh then
		watch(label)
	end
	return label
end

return StarBadge
