--!nonstrict
-- Read-only session notice (docs/GAME_DESIGN_REQUIREMENTS.md 7 "Read-only session", D-09, owner 2026-11-30): while
-- Server/PlayerData sets DataReadOnly (the save was written by a newer VERSION, so nothing here is saved) a plate at the
-- top centre says so at once and stays until the player leaves, over every panel and popup. Display only, never takes
-- a click. The ScreenGui exists only while the session is read-only (it is not part of the usual HUD).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UiTheme = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiTheme"))

-- wording **proposed** (design doc 7)
local TEXT =
	"This server runs an older version. Your progress here will not be saved. Rejoin to play on the latest version."
local DISPLAY_ORDER = 63 -- over every panel and popup (the boss rewards popup is 62), under Client/UiMotion's effects (100)
local TOP = 62 -- px: just under Roblox's top bar (UiSpec.TopBar reserves y 0..58)
local WIDTH, HEIGHT = 720, 64 -- px at most (placeholders)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local root = nil

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "ReadOnlyNotice"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = DISPLAY_ORDER
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local plate = Instance.new("Frame")
	plate.Name = "Plate"
	plate.AnchorPoint = Vector2.new(0.5, 0)
	plate.Position = UDim2.new(0.5, 0, 0, TOP)
	plate.Size = UDim2.new(0.9, 0, 0, HEIGHT)
	UiTheme.Plate(plate, UiTheme.Palette.Danger)
	local limit = Instance.new("UISizeConstraint")
	limit.MaxSize = Vector2.new(WIDTH, HEIGHT)
	limit.Parent = plate
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 12), UDim.new(0, 12)
	padding.PaddingTop, padding.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6)
	padding.Parent = plate
	plate.Parent = gui
	local label = Instance.new("TextLabel")
	label.Name = "Message"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = UiTheme.Font
	label.TextColor3 = UiTheme.Palette.White
	label.TextScaled = true
	label.TextWrapped = true
	label.Text = TEXT
	local size = Instance.new("UITextSizeConstraint")
	size.MaxTextSize = 22
	size.Parent = label
	UiTheme.Stroke(label, 1.5)
	label.Parent = plate
	gui.Parent = playerGui
	return gui
end

local function update()
	local readOnly = player:GetAttribute("DataReadOnly") == true
	if readOnly and not root then
		root = build()
	elseif not readOnly and root then
		root:Destroy()
		root = nil
	end
end

player:GetAttributeChangedSignal("DataReadOnly"):Connect(update)
update()
