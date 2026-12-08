--!nonstrict
-- The band every hand-built panel opens in (docs/HUD_LAYOUT_SPEC.md section 6): below the Race button, above the
-- TURBO LUCK bar, and between the left icon column and the right one (design doc 4.40 "split L/R", 4.42), GAP clear
-- of each, so a panel never covers a HUD entry.
local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local RunService = game:GetService("RunService")
local gui = Players.LocalPlayer:WaitForChild("PlayerGui")

local Band = {}
-- The maths (and the phone band, owner 2026-12-08) live in Shared/PanelBandMath so they run offline.
local BandMath = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("PanelBandMath"))

-- left, top, right, bottom in IgnoreGuiInset screen offsets, or nil before the HUD exists.
function Band.Rect()
	local camera = workspace.CurrentCamera
	local hud = gui:FindFirstChild("RacerHud")
	local chrome = gui:FindFirstChild("HudChrome")
	local race = hud and hud:FindFirstChild("Race")
	local turbo = hud and hud:FindFirstChild("Turbo")
	local grid = chrome and chrome:FindFirstChild("Grid")
	local shop = chrome and chrome:FindFirstChild("ShopColumn")
	if not (camera and race and turbo and grid and shop) then
		return nil
	end
	-- AbsolutePosition starts below the top bar; the HUD ScreenGuis ignore the inset, so add it back.
	local inset = GuiService:GetGuiInset().Y
	local viewport = camera.ViewportSize
	-- Each column's inner edge includes anything that sticks out of it (badges, key letters).
	local gridRight = grid.AbsolutePosition.X + grid.AbsoluteSize.X
	for _, child in grid:GetDescendants() do
		if child:IsA("GuiObject") and child.Visible then
			gridRight = math.max(gridRight, child.AbsolutePosition.X + child.AbsoluteSize.X)
		end
	end
	local shopLeft = shop.AbsolutePosition.X
	for _, child in shop:GetDescendants() do
		if child:IsA("GuiObject") and child.Visible then
			shopLeft = math.min(shopLeft, child.AbsolutePosition.X)
		end
	end
	local margin = math.max(gridRight, viewport.X - shopLeft) + BandMath.GAP
	-- RaceMap is presentation-only and has a fixed anchor. Do not reserve space
	-- for it here: doing so re-centres the open Backpack/Shop panels whenever a
	-- race starts, which makes the persistent HUD appear to move.
	-- The bottom stops above the TURBO LUCK bar and above the Money readout in the bottom-left corner.
	local money = hud:FindFirstChild("Money")
	local moneyTop = nil
	if
		money
		and money:IsA("GuiObject")
		and money.Visible
		and money.AbsolutePosition.X + money.AbsoluteSize.X > margin
	then
		moneyTop = money.AbsolutePosition.Y
	end
	return BandMath.Rect({
		ViewportX = viewport.X,
		ViewportY = viewport.Y,
		Inset = inset,
		GridRight = gridRight,
		ShopLeft = shopLeft,
		RaceBottom = race.AbsolutePosition.Y + race.AbsoluteSize.Y,
		TurboTop = turbo.AbsolutePosition.Y,
		MoneyTop = moneyTop,
	})
end

local function shown(object)
	while object and object:IsA("GuiObject") do
		if not object.Visible then
			return false
		end
		object = object.Parent
	end
	return true
end

-- Keeps `panel` centred in the band while it is shown, at most maxWidth wide.
function Band.Fit(panel, maxWidth)
	RunService.Heartbeat:Connect(function()
		if not shown(panel) then
			return
		end
		local left, top, right, bottom = Band.Rect()
		if not left then
			return
		end
		panel.AnchorPoint = Vector2.new(0.5, 0.5)
		panel.Position = UDim2.fromOffset((left + right) / 2, (top + bottom) / 2)
		-- Never larger than the band: a minimum size would push the panel over the Race button on short phones.
		panel.Size = UDim2.fromOffset(math.max(0, math.min(maxWidth, right - left)), math.max(0, bottom - top))
	end)
end

return Band
