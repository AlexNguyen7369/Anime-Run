--!nonstrict
-- Bind saved UI; all economy, ownership and allocation decisions stay on the server.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiTheme = require(Shared.UiTheme)
local palette = UiTheme.Palette
local catalog = require(Shared.CharacterCatalog)
local config = require(Shared.GachaConfig)
local format = require(Shared.HudFormat)
local RaceConfig = require(Shared.RaceConfig)
local WeatherConfig = require(Shared.WeatherConfig) -- design doc 4.55: Index drop text
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- There is only one supported HUD. Remove baked copies from older Studio
-- places before binding the current generated UI, including copies cloned on
-- a later respawn from an old StarterGui.
local legacyNames = { "AutoRaceButton", "SpeedHud", "StatsUi", "RollUi", "IndexUi", "RacerHudConcept" }
local function removeLegacy(child)
	if table.find(legacyNames, child.Name) then
		child:Destroy()
	end
end
for _, name in legacyNames do
	local legacy = playerGui:FindFirstChild(name)
	if legacy then
		legacy:Destroy()
	end
end
playerGui.ChildAdded:Connect(removeLegacy)
local Ui = script.Parent:WaitForChild("Ui")
local Components = require(Ui.RacerComponents)
local HudButtonStyle = require(Ui.HudButtonStyle)
require(Ui.RacerMotion).Attach(playerGui)
local client = script.Parent:IsA("LocalScript") and script.Parent.Parent or script.Parent
local PanelSwitch = require(client.PanelSwitch)
local UiMotion = require(client.UiMotion)
local UiFeedback = require(client.UiFeedback)
local MusicStings = require(Shared:WaitForChild("MusicStings"))
local StarBadge = require(client.StarBadge)
local PanelBand = require(client.PanelBand)
local PanelFrame = require(client.PanelFrame)
local AnimeSkin = require(client:WaitForChild("AnimeSkin"))
local NpcConfig = require(Shared.NpcConfig)
local BossWaitCamera = require(client.BossWaitCamera)
local RunnerVisual = require(client.RunnerVisual)
local hud = require(Ui.RacerHud).Bind(playerGui)
require(client.RaceProgressMap).Attach(hud)
-- The saved HUD asset predates the session-local free-points badge. Bake the
-- small badge at runtime so the live HUD and UiSpec share the same contract.
Components.BakeHud(hud)
-- The discovery panel is intentionally characters-only; holdables live in the separate Bag control.
if hud.IndexLabel then
	hud.IndexLabel.Text = "INDEX"
end
-- Uploaded HUD art shares an atlas; keep the individual icon crops when binding.
hud.MoneyIcon.ImageRectOffset = Vector2.new(0, 0)
hud.MoneyIcon.ImageRectSize = Vector2.new(256, 256)
hud.MoneyValue.TextXAlignment = Enum.TextXAlignment.Left
-- Read-out look (docs/HUD_LAYOUT_SPEC.md section 9): gradient numbers. Owner 2026-11-10 (design doc 4.40): no box or
-- border behind Money or Gems and no UNBANKED line, so the generated plate and row are removed.
hud.MoneyPlate:Destroy()
hud.Unbanked:Destroy()
UiTheme.Gradient(hud.MoneyValue, Color3.fromRGB(190, 255, 170), palette.MoneyDeep)
hud.MoneyValue.TextColor3 = Color3.new(1, 1, 1)
-- Gems read-out (design doc 4.35, 4.40): a row directly under the Money number, inside Money so it follows its layout
-- and scale; RacerHud is generated, so it is built here.
local GEM, GEM_DEEP = Color3.fromRGB(150, 235, 255), Color3.fromRGB(50, 130, 255)
local gemsPlate = Instance.new("Frame")
gemsPlate.Name = "Gems"
gemsPlate.BackgroundTransparency = 1
gemsPlate.Parent = hud.Money
local gemIcon = Instance.new("ImageLabel")
gemIcon.Name = "GemIcon"
gemIcon.AnchorPoint = Vector2.new(0, 0.5)
gemIcon.Position = UDim2.fromScale(0, 0.5)
gemIcon.Size = UDim2.fromScale(1, 1)
gemIcon.SizeConstraint = Enum.SizeConstraint.RelativeYY
gemIcon.BackgroundTransparency = 1
gemIcon.Image = require(Ui.HudIcons).Gem.Image
gemIcon.ZIndex = 3
gemIcon.Parent = gemsPlate
local gemsValue = Instance.new("TextLabel")
gemsValue.Name = "GemsValue"
gemsValue.Position = UDim2.fromScale(0.2, 0)
gemsValue.Size = UDim2.fromScale(0.8, 1)
gemsValue.BackgroundTransparency = 1
gemsValue.Font = UiTheme.Font
gemsValue.TextSize = 26
gemsValue.TextColor3 = Color3.new(1, 1, 1)
gemsValue.TextXAlignment = Enum.TextXAlignment.Left
gemsValue.Text = "0"
gemsValue.ZIndex = 3
UiTheme.Gradient(gemsValue, GEM, GEM_DEEP)
UiTheme.Stroke(gemsValue, 2, UiTheme.Outline)
gemsValue.Parent = gemsPlate
-- Follows MoneyValue's desktop and phone layouts, so it needs no phone branch of its own.
local function placeGems()
	local value = hud.MoneyValue
	local x, y, height = value.Position.X.Offset, value.Position.Y.Offset, value.Size.Y.Offset
	gemsPlate.Size = UDim2.fromOffset(value.Size.X.Offset, height * 0.7)
	gemsPlate.Position = UDim2.fromOffset(x, y + height + 4)
end
-- Owner 2026-11-01: the speedometer and the cruise read-out are removed from the HUD.
hud.Speed:Destroy()
local index = require(Ui.RacerIndex).Bind(playerGui)
local stats = require(Ui.RacerStats).Bind(playerGui)
local settings = require(Ui.RacerSettings).Bind(playerGui)
local rebirth = require(Ui.RacerRebirth).Bind(playerGui)
local rebirthConfig = require(Shared.RebirthConfig)
-- FredokaOne and token radii on the code-built parts inside the generated screens too (HUD_LAYOUT_SPEC section 8).
for _, refs in { hud, index, stats, settings, rebirth } do
	UiTheme.Apply(refs.Gui)
end
-- Catalog additions extend the saved gallery without waiting forever for an old seven-character bake.
local gallery = index.GridHost:FindFirstChild("Gallery")
local rebuildGallery = gallery == nil or gallery:GetAttribute("DesignVersion") ~= 2
for _, spec in catalog.All() do
	local baked = gallery and gallery:FindFirstChild(spec.Id)
	local art = baked and baked:FindFirstChild("Art")
	local image = Components.PortraitImage(spec)
	-- A saved bake from before an upload holds the wrong Art.
	local current = art and (if image then art:IsA("ImageLabel") and art.Image == image else art:IsA("ViewportFrame"))
	rebuildGallery = rebuildGallery or not current
end
if rebuildGallery then
	if gallery then
		gallery:Destroy()
	end
	Components.BakeIndex(index, catalog, config)
end
local statsRows = stats.StatsHost:FindFirstChild("Rows")
local rebuildStats = statsRows == nil or statsRows:GetAttribute("DesignVersion") ~= 2
if statsRows then
	for _, stat in config.STATS do
		if not statsRows:FindFirstChild(stat) then
			rebuildStats = true
			break
		end
	end
end
if rebuildStats then
	if statsRows then
		statsRows:Destroy()
	end
	Components.BakeStats(stats, config)
end
local tiles = Components.BindIndex(index, catalog)
local rows = Components.BindStats(stats, config)
local data = player:WaitForChild("GachaData")
local leaderstats = player:WaitForChild("leaderstats")
-- The current cruise, studs/s (player attribute Cruise, set by the server; there is no Speed stat, design doc 4.13)
local function cruise()
	local v = player:GetAttribute("Cruise")
	return type(v) == "number" and v == v and v or 0
end
local money = leaderstats:WaitForChild("Money")
local GREEN = palette.Money
local GRAY = palette.Muted
local sessionStartedAt = os.time()

local function formatDuration(seconds)
	seconds = math.max(0, math.floor(seconds or 0))
	local hours = seconds // 3600
	local minutes = (seconds // 60) % 60
	local remainder = seconds % 60
	return hours > 0 and string.format("%dh %02dm", hours, minutes) or string.format("%dm %02ds", minutes, remainder)
end

local function bestRolledCharacter()
	local best
	for _, spec in catalog.Everything() do
		if data and data:FindFirstChild(spec.Id) and (not best or (spec.Chance or 0) > (best.Chance or 0)) then
			best = spec
		end
	end
	return best
end

-- Roll entry is the compact animation at the top centre of the screen. The old
-- bottom roll controls and Settings auto-roll row are intentionally hidden.
-- Generated responsive fits reapply authored visibility on viewport changes.
-- Keep the retired entry points hidden throughout those fits. INDEX / STATS / REBIRTH and the Settings gear
-- moved to the HudChrome icon grid and top-right pills (docs/HUD_LAYOUT_SPEC.md).
for _, retired in { hud.RollControls, hud.Gui:FindFirstChild("Navigation"), hud.Gui:FindFirstChild("Settings") } do
	retired.Visible = false
	retired:GetPropertyChangedSignal("Visible"):Connect(function()
		if retired.Visible then
			retired.Visible = false
		end
	end)
end
settings.AutoRow.Visible = true

-- TRACK CAMERA row (docs/CAMERA_SPEC.md): a copy of the generated AutoRow; indexFrame places every Settings row.
-- shortcut: built at runtime because the generated RacerSettings has no spec in this repo; move it into the UI spec when one exists.
local trackCameraRow = settings.AutoRow.Parent:Clone()
-- AUTO SELL row (design doc 4.36), built the same way. Its toggle opens the popup.
local autoSellRow = settings.AutoRow.Parent:Clone()
autoSellRow.Name = "AutoSellRow"
for _, d in autoSellRow:GetDescendants() do
	d.Name = string.gsub(d.Name, "^Auto", "AutoSell")
end
autoSellRow.Parent = settings.AutoRow.Parent.Parent
settings.AutoSellRow = autoSellRow.Face
settings.AutoSellName = settings.AutoSellRow.AutoSellName
settings.AutoSellToggle = settings.AutoSellRow.AutoSellToggle.Face
trackCameraRow.Name = "TrackCameraRow"
for _, d in trackCameraRow:GetDescendants() do
	d.Name = string.gsub(d.Name, "^Auto", "TrackCamera")
end
trackCameraRow.Parent = settings.AutoRow.Parent.Parent
settings.TrackCameraRow = trackCameraRow.Face
settings.TrackCameraName = settings.TrackCameraRow.TrackCameraName
settings.TrackCameraToggle = settings.TrackCameraRow.TrackCameraToggle.Face
-- GHOST row (design doc 4.54, docs/GHOST_RACE_SPEC.md 7), built the same way, below TRACK CAMERA.
local ghostRow = settings.AutoRow.Parent:Clone()
ghostRow.Name = "GhostRow"
for _, d in ghostRow:GetDescendants() do
	d.Name = string.gsub(d.Name, "^Auto", "Ghost")
end
ghostRow.Parent = settings.AutoRow.Parent.Parent
settings.GhostRow = ghostRow.Face
settings.GhostName = settings.GhostRow.GhostName
settings.GhostToggle = settings.GhostRow.GhostToggle.Face

-- AUDIO tab rows (design doc 4.58; docs/HUD_LAYOUT_SPEC.md 4, lead 2026-12-23, look proposed): MASTER, MUSIC, SFX,
-- AMBIENCE sliders and the ROLL SOUNDS pill, built from copies of the AutoRow like the rows above; SOUND moves here.
-- A slider shows the client's AudioSettings at once while dragged (Client/AudioSettingsClient applies them) and sends
-- on release; the server cleans and saves (Server/AudioSettingsService).
local AudioSettings = require(Shared.AudioSettings)
local AUDIO_SLIDER_KEYS = AudioSettings.VOLUME_KEYS -- Master, Music, Sfx, Ambience
local AUDIO_LABELS =
	{ Master = "MASTER", Music = "MUSIC", Sfx = "SFX", Ambience = "AMBIENCE", RollSounds = "ROLL SOUNDS" }
local audioSliders = {} -- key -> { Holder, Track, Fill, Knob, Value }
local rollPills = {} -- "All" / "Rare+" -> TextButton
local function audioRow(key)
	local row = settings.AutoRow.Parent:Clone()
	row.Name = key .. "Row"
	for _, d in row:GetDescendants() do
		d.Name = string.gsub(d.Name, "^Auto", key)
	end
	row.Parent = settings.AutoRow.Parent.Parent
	local face = row.Face
	settings[key .. "Row"] = face
	settings[key .. "Name"] = face[key .. "Name"]
	face[key .. "Toggle"]:Destroy() -- a slider or the pill takes the switch's place
	return face
end
local function audioCorner(gui, full)
	local c = Instance.new("UICorner")
	c.CornerRadius = full and UDim.new(1, 0) or UDim.new(0, UiTheme.Radius.M)
	c.Parent = gui
end
for _, key in AUDIO_SLIDER_KEYS do
	local face = audioRow(key)
	local holder = Instance.new("Frame")
	holder.Name = key .. "Slider"
	holder.BackgroundTransparency = 1
	holder.ZIndex = 3
	holder.Parent = face
	local track = Instance.new("TextButton") -- the whole track is the hit box (HUD_LAYOUT_SPEC 4)
	track.Name = "Track"
	track.Text = ""
	track.AutoButtonColor = false
	track.BorderSizePixel = 0
	track.ZIndex = 3
	audioCorner(track, true)
	track.Parent = holder
	AnimeSkin.Dojo.Lacquer(track) -- the dark lacquer track of the ON / OFF switches (4.46)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.BackgroundColor3 = AnimeSkin.Dojo.Colors.GoTop
	fill.BorderSizePixel = 0
	fill.ZIndex = 4
	audioCorner(fill, true)
	fill.Parent = track
	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.BackgroundColor3 = AnimeSkin.Dojo.Colors.Cream
	knob.BorderSizePixel = 0
	knob.ZIndex = 5
	audioCorner(knob, true)
	local edge = Instance.new("UIStroke")
	edge.Thickness, edge.Color = 2, UiTheme.Outline
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Parent = knob
	knob.Parent = track
	local value = Instance.new("TextLabel")
	value.Name = "Value"
	value.BackgroundTransparency = 1
	value.TextXAlignment = Enum.TextXAlignment.Right
	value.ZIndex = 3
	value.Parent = holder
	audioSliders[key] = { Holder = holder, Track = track, Fill = fill, Knob = knob, Value = value }
	HudButtonStyle.SetCaption(settings[key .. "Name"], AUDIO_LABELS[key])
end
do
	local face = audioRow("RollSounds")
	local pill = Instance.new("Frame")
	pill.Name = "RollSoundsPill"
	pill.BackgroundTransparency = 1
	pill.ZIndex = 3
	pill.Parent = face
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Padding = UDim.new(0, 4)
	list.Parent = pill
	for order, choice in AudioSettings.ROLL_SOUNDS do
		local button = Instance.new("TextButton")
		button.Name = choice == "All" and "All" or "RarePlus"
		button.Text = choice == "All" and "ALL" or "RARE+"
		button.LayoutOrder = order
		button.AutoButtonColor = false
		button.ZIndex = 4
		button.Parent = pill
		rollPills[choice] = button
	end
	HudButtonStyle.SetCaption(settings.RollSoundsName, AUDIO_LABELS.RollSounds)
end
local function showAudio(current)
	for key, slider in audioSliders do
		local v = current[key]
		slider.Fill.Size = UDim2.fromScale(v, 1)
		slider.Knob.Position = UDim2.fromScale(v, 0.5)
		slider.Value.Text = math.floor(v * 100 + 0.5) .. " %"
		slider.Holder:SetAttribute("Value", v)
	end
	for choice, button in rollPills do
		AnimeSkin.Button(button, current.RollSounds == choice and "Go" or "Idle") -- the picked one green
		button:SetAttribute("On", current.RollSounds == choice)
	end
end
local dragging = nil -- { Key, Input }
local function sliderAt(key, x, send)
	local track = audioSliders[key].Track
	local share = (x - track.AbsolutePosition.X) / math.max(1, track.AbsoluteSize.X)
	AudioSettings.Update(key, share, send) -- cleaned (0-1, 5 % steps); Changed shows it and applies the mix
end
for key, slider in audioSliders do
	slider.Track.InputBegan:Connect(function(input)
		local kind = input.UserInputType
		if kind == Enum.UserInputType.MouseButton1 or kind == Enum.UserInputType.Touch then
			dragging = { Key = key, Input = input }
			sliderAt(key, input.Position.X, false)
		end
	end)
	-- Keyboard / gamepad selection: each press steps up 5 % (HUD_LAYOUT_SPEC 4 "step 5"), wrapping to 0 after 100 %
	slider.Track.Activated:Connect(function(input)
		if
			input
			and input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			local v = AudioSettings.Get()[key]
			AudioSettings.Update(key, v >= 1 and 0 or v + AudioSettings.STEP)
		end
	end)
end
UserInputService.InputChanged:Connect(function(input)
	if
		dragging
		and (
			input.UserInputType == Enum.UserInputType.MouseMovement
			or (input.UserInputType == Enum.UserInputType.Touch and input == dragging.Input)
		)
	then
		sliderAt(dragging.Key, input.Position.X, false)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input == dragging.Input) then
		local key = dragging.Key
		dragging = nil
		AudioSettings.Send(key) -- on release: one send of the settled value (AUDIO_SPEC 6)
	end
end)
for choice, button in rollPills do
	button.Activated:Connect(function()
		if AudioSettings.Get().RollSounds ~= choice then
			AudioSettings.Update("RollSounds", choice)
			UiFeedback.Play("Toggle")
		end
	end)
end

hud.Gui.DisplayOrder = 1
local racerPanels = { Index = index, Stats = stats, Settings = settings, Rebirth = rebirth }
for name, refs in pairs(racerPanels) do
	refs.Gui.DisplayOrder = 2
	refs.Panel.Parent.Visible = false
	refs.Gui.Enabled = true
	PanelSwitch.Register(name, refs.Panel.Parent)
	local function closePanel()
		PanelSwitch.Close(name)
	end
	refs.Close.Activated:Connect(closePanel)
	PanelFrame.CloseOnOutsideClick(refs.Panel.Parent, closePanel)
	-- The shared look (PanelFrame.PaintGenerated); Rebirth, Stats and Settings then take the Index frame (indexFrame).
	PanelFrame.PaintGenerated({
		Panel = refs.Panel,
		Header = refs.Header,
		Close = refs.Close,
		CloseLabel = refs.CloseLabel,
		Theme = name,
	})
end

local function label(button, value)
	HudButtonStyle.SetCaption(button, value)
end

-- Settings look (docs/HUD_LAYOUT_SPEC.md section 4): every toggle an ON / OFF
-- pill on a dark track (green ON on the right, muted OFF on the left: off is no error). The whole track stays the hitbox.
local function switch(toggle, on)
	local knob = toggle:FindFirstChild("Knob")
	if not knob then
		knob = Instance.new("Frame")
		knob.Name = "Knob"
		knob.Size = UDim2.fromScale(0.6, 1)
		knob.BorderSizePixel = 0
		knob.ZIndex = 3
		Instance.new("UICorner", knob).CornerRadius = UDim.new(0, UiTheme.Radius.M)
		local edge = Instance.new("UIStroke")
		edge.Thickness, edge.Color = 3, UiTheme.Outline
		edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		edge.Parent = knob
		knob.Parent = toggle
		local caption = toggle:FindFirstChild(toggle.Parent.Name .. "Label")
		if caption then
			caption.Parent = knob
			caption.ZIndex = 4
			caption.AnchorPoint = Vector2.zero
			caption.Position, caption.Size = UDim2.new(), UDim2.fromScale(1, 1) -- fills the knob: "OFF" never clips
			caption.TextXAlignment = Enum.TextXAlignment.Center
			caption.TextTruncate = Enum.TextTruncate.None
		end
		local lift = toggle:FindFirstChild("Lift")
		if lift then
			lift.Visible = false
		end
		AnimeSkin.Dojo.Lacquer(toggle) -- design doc 4.46: a lacquer ON / OFF switch
	end
	UiMotion.Mark(knob, { Position = on and UDim2.fromScale(0.4, 0) or UDim2.fromScale(0, 0) })
	AnimeSkin.Button(knob, on and "Go" or "Idle")
	local caption = knob:FindFirstChildWhichIsA("TextLabel")
	if caption then
		caption.Text = on and "ON" or "OFF"
		caption.TextScaled = true -- "OFF" fits the knob at every size (UI audit: "OF" clipped)
		caption.TextTruncate = Enum.TextTruncate.None
	end
	toggle:SetAttribute("On", on)
end
settings.Title.Text = "SETTINGS" -- the header (logo, title, close) is laid out by indexFrame below

-- Settings owns the read-only Player Profile category from the reference. The
-- separate Stats panel remains exclusively for spending rebirth/index points.
local categoryTabs = Instance.new("Frame")
categoryTabs.Name = "CategoryTabs"
categoryTabs.BackgroundTransparency = 1 -- placed in the tabs row by indexFrame
categoryTabs.ZIndex = 6
categoryTabs.Parent = settings.Header
local categoryLayout = Instance.new("UIListLayout")
categoryLayout.FillDirection = Enum.FillDirection.Horizontal
categoryLayout.VerticalAlignment = Enum.VerticalAlignment.Center
categoryLayout.Padding = UDim.new(0, 8) -- the Index's tab gap
categoryLayout.Parent = categoryTabs

local function categoryButton(name, text, width, parent)
	local button = Instance.new("TextButton")
	button.Name = name
	button.Size = UDim2.fromOffset(width, 38)
	button.BackgroundColor3 = palette.PanelDeep
	button.AutoButtonColor = false
	button.Font = UiTheme.Font
	button.Text = text
	button.TextSize = 14
	button.TextColor3 = Color3.new(1, 1, 1)
	button.ZIndex = 7
	Instance.new("UICorner", button).CornerRadius = UDim.new(0, 8)
	local edge = Instance.new("UIStroke")
	edge.Name = "Outline"
	edge.Color = UiTheme.Outline
	edge.Thickness = 2
	edge.Parent = button
	button.Parent = parent
	return button
end
-- Design doc 4.42: an art tab; returns its lit setter. The flat outline would stroke the hidden text.
local function animeTab(button, art)
	local setLit = AnimeSkin.Tab(button, art)
	button.Outline.Enabled = false
	return setLit
end

categoryLayout.SortOrder = Enum.SortOrder.LayoutOrder
local settingsTab = categoryButton("SettingsTab", "SETTINGS", 84, categoryTabs)
local audioTab = categoryButton("AudioTab", "AUDIO", 84, categoryTabs) -- design doc 4.58, HUD_LAYOUT_SPEC 4
local profileTab = categoryButton("ProfileTab", "PLAYER PROFILE", 136, categoryTabs)
settingsTab.LayoutOrder, audioTab.LayoutOrder, profileTab.LayoutOrder = 1, 2, 3
local settingsTabLit, audioTabLit, profileTabLit =
	animeTab(settingsTab, 1), animeTab(audioTab, 2), animeTab(profileTab, 3)
local profileHost = Instance.new("ScrollingFrame")
profileHost.Name = "PlayerProfile"
profileHost.BackgroundTransparency = 1 -- placed in the content area by indexFrame
profileHost.BorderSizePixel = 0
profileHost.ScrollBarThickness = 5
profileHost.ScrollBarImageColor3 = palette.Muted
profileHost.CanvasSize = UDim2.new()
profileHost.AutomaticCanvasSize = Enum.AutomaticSize.Y
profileHost.ScrollingDirection = Enum.ScrollingDirection.Y
profileHost.ClipsDescendants = true
profileHost.Visible = false
profileHost.ZIndex = 3
profileHost.Parent = settings.Panel -- indexFrame places the cards (two columns, settings_profile frame)

local profileRows = {
	{ "TotalRolls", "TOTAL ROLLS", "0" },
	{ "BestRoll", "BEST ROLL", "1 in ?" },
	{ "CharactersDiscovered", "DISCOVERED", "0" },
	{ "Speed", "CRUISE", "0 studs/s" },
	{ "Luck", "LUCK STAT", "x1.00" },
	{ "SessionTime", "TIME THIS SESSION", "0m 00s" },
	{ "Ascension", "ASCENSION", "None yet" }, -- the rank title (design doc 4.52, ASCENSION_SPEC 9.5)
}
local profileValues = {}
local profileLabels = {} -- row -> { Name, Value }
for order, spec in profileRows do
	local row = Instance.new("Frame")
	row.Name = spec[1]
	row.BackgroundTransparency = 1
	row.BorderSizePixel = 0
	row.LayoutOrder = order
	row.ZIndex = 3
	AnimeSkin.Plate(row, AnimeSkin.Tint.Danger) -- design doc 4.46: a paper card with a vermilion bar; indexFrame places it
	local name = Instance.new("TextLabel")
	name.Name = "Name"
	name.BackgroundTransparency = 1
	name.Text = spec[2]
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.ZIndex = 4
	name.Parent = row
	local value = Instance.new("TextLabel")
	value.Name = "Value"
	value.BackgroundTransparency = 1
	value.Text = spec[3]
	value.TextXAlignment = Enum.TextXAlignment.Left
	value.ZIndex = 4
	value.Parent = row
	row.Parent = profileHost
	profileValues[spec[1]] = value
	profileLabels[row] = { name, value }
end

local SETTINGS_KEYS = { "Effects", "Auto", "TrackCamera", "Ghost", "AutoSell" } -- the Settings tab's rows, in order
-- The AUDIO tab's rows, in order (design doc 4.58, HUD_LAYOUT_SPEC 4): SOUND moved here from SETTINGS
local AUDIO_KEYS = { "Sound", "Master", "Music", "Sfx", "Ambience", "RollSounds" }
local CATEGORY_KEYS = { Settings = SETTINGS_KEYS, Audio = AUDIO_KEYS }
-- The footer plate's count line for the shown tab.
local function settingsFooterText(category)
	local keys = CATEGORY_KEYS[category]
	return keys and (#keys .. " SETTINGS") or (#profileRows .. " PROFILE LINES")
end

local settingsCategory = "Settings"
local function setSettingsCategory(category)
	settingsCategory = (category == "Profile" or category == "Audio") and category or "Settings"
	for name, keys in CATEGORY_KEYS do
		for _, key in keys do
			settings[key .. "Row"].Parent.Visible = settingsCategory == name
		end
	end
	profileHost.Visible = settingsCategory == "Profile"
	settingsTabLit(settingsCategory == "Settings")
	audioTabLit(settingsCategory == "Audio")
	profileTabLit(settingsCategory == "Profile")
	settings.Gui:SetAttribute("Category", settingsCategory)
	local footer = settings.Panel:FindFirstChild("AnimeFooterLine") -- placed by the layout pass; the text follows the tab
	if footer then
		footer.Text = settingsFooterText(settingsCategory)
	end
end
settingsTab.Activated:Connect(function()
	setSettingsCategory("Settings")
	UiFeedback.Play("TabSwitch")
end)
audioTab.Activated:Connect(function()
	setSettingsCategory("Audio")
	UiFeedback.Play("TabSwitch")
end)
profileTab.Activated:Connect(function()
	setSettingsCategory("Profile")
	UiFeedback.Play("TabSwitch")
end)
settings.Panel.Parent:GetPropertyChangedSignal("Visible"):Connect(function()
	if settings.Panel.Parent.Visible then
		setSettingsCategory("Settings")
	end
end)
setSettingsCategory("Settings")

local function refreshProfile()
	local allocations = {}
	for _, stat in config.STATS do
		allocations[stat] = player:GetAttribute("Alloc_" .. stat) or 0
	end
	local multis = config.Multis(allocations)
	local best = bestRolledCharacter()
	profileValues.TotalRolls.Text = format.SpeedText(player:GetAttribute("Rolls") or 0)
	profileValues.BestRoll.Text = format.Odds(best and best.Chance)
	profileValues.CharactersDiscovered.Text = format.SpeedText(#data:GetChildren())
	profileValues.Speed.Text = format.RateText(cruise())
	profileValues.Luck.Text = format.Multi(multis.Luck) .. string.format(" · %d pts", allocations.Luck)
	profileValues.SessionTime.Text = formatDuration(os.time() - sessionStartedAt)
	profileValues.Ascension.Text = require(Shared.AscensionLook).ProfileText(player:GetAttribute("Ascension"))
end
for _, attr in { "Rolls", "Alloc_Luck", "Ascension" } do
	player:GetAttributeChangedSignal(attr):Connect(refreshProfile)
end
data.ChildAdded:Connect(refreshProfile)
data.ChildRemoved:Connect(refreshProfile)
player:GetAttributeChangedSignal("Cruise"):Connect(refreshProfile)
refreshProfile()
task.spawn(function()
	while player.Parent do
		task.wait(1)
		refreshProfile()
	end
end)

-- Rebirth panel (docs/REBIRTH_SPEC.md): the generated layout shows the reset warning, the next rebirth's rewards
-- and the Money requirement (design doc 4.14); the server decides the rebirth, this only displays its numbers and replies.
local function multiplierText(value)
	return format.Multi(value)
end
-- The place's saved StarterGui copy still says "Money and Speed"; Rebirth resets only Money (design doc 4.14)
rebirth.WarningText.Text = "Rebirth resets your Money (Robux purchases stay)"
-- These are the next rebirth's rewards, not unlocked ones.
rebirth.RewardsTitle.Text = "NEXT REBIRTH"
rebirth.Title.Text = "REBIRTH"
stats.Title.Text = "STATS"

-- Stats is a category of the Rebirth panel (design doc 4.40): two generated panels, one tab strip in each. The strip
-- stays a child of the header face (UI tests pin the path); indexFrame places it in the tabs row under the header.
local statsTabBadges = {}
-- Ascension (design doc 4.52, ASCENSION_SPEC 9): the third tab, ASCEND, is a view of the Rebirth panel. One table holds
-- its state (this chunk is near Luau's 200-local limit); Asc.Press(from, to) is set with the view below.
local Asc = { Tabs = {}, View = "Rebirth", Rows = {} }
local function rebirthTabs(refs, selected)
	local strip = Instance.new("Frame")
	strip.Name = "RebirthTabs"
	strip.BackgroundTransparency = 1
	strip.ZIndex = 6
	strip.Parent = refs.Header
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 8) -- the Index's tab gap
	layout.Parent = strip
	local lit = {}
	for order, tab in
		{
			{ "RebirthTab", "REBIRTH", "Rebirth" },
			{ "StatsTab", "STATS", "Stats" },
			{ "AscendTab", "ASCEND", "Ascend" },
		}
	do
		local button = categoryButton(tab[1], tab[2], 96, strip)
		button.LayoutOrder = order
		lit[tab[3]] = animeTab(button, order)
		lit[tab[3]](tab[3] == selected)
		button.Activated:Connect(function()
			Asc.Press(selected, tab[3])
		end)
		if tab[3] == "Ascend" then
			button.Visible = false -- shown from RebirthBest 20 or rank 1 (AscensionLook.TabVisible)
			table.insert(Asc.Tabs, button)
		end
		if tab[3] == "Stats" then
			local badge = Instance.new("TextLabel")
			badge.Name = "Badge"
			badge.AnchorPoint = Vector2.new(0.5, 0.5)
			badge.Position = UDim2.new(1, -4, 0, 4)
			badge.BackgroundColor3 = palette.Danger
			badge.Font = UiTheme.Font
			badge.TextColor3 = Color3.new(1, 1, 1)
			badge.ZIndex = 8
			badge.Visible = false
			Instance.new("UICorner", badge).CornerRadius = UDim.new(1, 0)
			badge.Parent = button
			table.insert(statsTabBadges, badge)
		end
	end
	return lit
end
Asc.RebirthLit = rebirthTabs(rebirth, "Rebirth")
rebirthTabs(stats, "Stats")
-- The HUD tile answers for the whole panel: it closes it from either tab.
PanelSwitch.SetAction("Rebirth", function()
	if PanelSwitch.IsOpen("Stats") then
		PanelSwitch.Close("Stats")
	else
		PanelSwitch.Toggle("Rebirth")
	end
end)
-- The Rebirth moment's title. Hidden at rest, never Active; no number, so nothing here can run ahead of the server.
local rebirthSlam = Instance.new("TextLabel")
rebirthSlam.Name = "RebirthSlam"
rebirthSlam.AnchorPoint = Vector2.new(0.5, 0.5)
rebirthSlam.Position = UDim2.fromScale(0.5, 0.16)
rebirthSlam.Size = UDim2.fromScale(0.8, 0.2)
rebirthSlam.BackgroundTransparency = 1
rebirthSlam.Font = UiTheme.Font
rebirthSlam.Text = "REBIRTH!"
rebirthSlam.TextScaled = true
rebirthSlam.TextColor3 = palette.Gold
rebirthSlam.Visible = false
rebirthSlam.ZIndex = 20
UiTheme.Stroke(rebirthSlam, 4)
rebirthSlam.Parent = rebirth.Gui
local rebirthSlamToken = 0
local function playRebirthMoment()
	rebirthSlamToken += 1
	local token = rebirthSlamToken
	UiMotion.Fade(rebirthSlam, true, 0.05)
	UiFeedback.Play("Rebirth", rebirthSlam)
	MusicStings.After("Rebirth", UiFeedback.Play) -- AUDIO_SPEC 5: MusStingRebirth after the burst
	task.delay(1.4, function() -- placeholder
		if rebirthSlamToken == token then
			UiMotion.Fade(rebirthSlam, false, 0.25)
		end
	end)
end
-- The reply ("REBIRTH COMPLETE", a server message) is wider than the button at its resting size: it shrinks to fit.
-- indexFrame gives it the Item role (scaled, at most the token size).
local rebirthCaption = rebirth.RebirthButton:FindFirstChild("RebirthButtonLabel", true)
local rebirthBusy, rebirthReply = false, nil
-- The requirement fill (UI fix pass 2026-12-08, colours proposed): vermilion on its paper track; Money
-- green once met only when MetFillGreen is on (off: the owner kept it vermilion, 2026-12-08).
local function paintRebirthFill(eligible)
	-- green when met only behind UiTheme.Rebirth.MetFillGreen (lead proposal, kept off by the owner 2026-12-08); off: vermilion always
	if eligible and UiTheme.Rebirth.MetFillGreen then
		AnimeSkin.Dojo.Fill(rebirth.Fill, palette.Money, palette.MoneyDeep)
	else
		AnimeSkin.Dojo.Fill(rebirth.Fill, AnimeSkin.Dojo.Colors.VermLight, AnimeSkin.Dojo.Colors.Verm)
	end
end
local function refreshRebirth()
	local level = player:GetAttribute("RebirthLevel") or 0
	local nextMultiplier = rebirthConfig.NextMultiplier(level)
	rebirth.LuckRewardCaption.Text = multiplierText(nextMultiplier) .. " Luck"
	rebirth.SpeedRewardCaption.Text =
		string.format("+%d%% Speed", math.floor(rebirthConfig.SpeedBonus(level + 1) * 100 + 0.5))
	-- the points the next rebirth gives: none until the level passes RebirthBest (design doc 4.52 / 4.14)
	local points = rebirthConfig.NextPoints(level, player:GetAttribute("RebirthBest"))
	rebirth.PointRewardCaption.Text = string.format(points == 1 and "+%d Stat Point" or "+%d Stat Points", points)
	local required = rebirthConfig.Requirements(level).Money
	local maxed = level >= rebirthConfig.MAX_LEVEL
	local eligible = not maxed and rebirthConfig.CanRebirth(level, money.Value)
	paintRebirthFill(eligible)
	rebirth.BarText.Text = maxed and "MAX REBIRTH"
		or string.format("%s / %s", format.MoneyText(money.Value), format.MoneyText(required))
	UiFeedback.Play("RebirthBar", nil, {
		Bar = rebirth.Fill,
		Goal = UDim2.fromScale(maxed and 1 or math.clamp(money.Value / required, 0, 1), 1),
	})
	local active = eligible and not rebirthBusy
	rebirth.RebirthButton.Active = active
	label(rebirth.RebirthButton, rebirthReply or (maxed and "MAX" or "REBIRTH"))
	AnimeSkin.Button(rebirth.RebirthButton, active and "Go" or "Idle")
	local footer = rebirth.Panel:FindFirstChild("AnimeFooterLine") -- placed by the layout pass; the level follows here
	if footer then
		footer.Text = string.format("REBIRTH LEVEL %d", level)
	end
end
rebirth.RebirthButton.Activated:Connect(function()
	if not rebirth.RebirthButton.Active or rebirthBusy then
		return
	end
	rebirthBusy = true
	refreshRebirth()
	local ok, success, message = pcall(function()
		return remotes:WaitForChild("Rebirth"):InvokeServer()
	end)
	rebirthReply = ok and (success and "REBIRTH COMPLETE" or tostring(message)) or "Connection error"
	rebirthBusy = false
	refreshRebirth()
	if ok and success then
		playRebirthMoment()
	end
	local shown = rebirthReply
	task.delay(2.5, function()
		if rebirthReply == shown then
			rebirthReply = nil
			refreshRebirth()
		end
	end)
end)
player:GetAttributeChangedSignal("RebirthLevel"):Connect(refreshRebirth)
player:GetAttributeChangedSignal("RebirthBest"):Connect(refreshRebirth)
money.Changed:Connect(refreshRebirth)
refreshRebirth()

-- The ASCEND view (design doc 4.52; ASCENSION_SPEC 9.2 and 9.3, proposed): rank plate, what Ascending gives, what
-- resets and stays, the status line and the ASCEND button, and the confirm card. Display only: AscensionLook mirrors
-- AscensionConfig.CanAscend, and the server decides (Remotes.Ascend, no argument). indexFrame's Rebirth layout places it.
Asc.Config = require(Shared.AscensionConfig)
Asc.Look = require(Shared.AscensionLook)
do
	local function make(class, name, parent, text)
		local o = Instance.new(class)
		o.Name = name
		o.BackgroundTransparency = 1
		o.BorderSizePixel = 0
		if text then
			o.Text = text
			o.TextXAlignment = Enum.TextXAlignment.Left
			o.TextWrapped = true
		end
		o.Parent = parent
		return o
	end
	local view = make("Frame", "Ascension", rebirth.Panel)
	view.Visible = false
	view.ZIndex = 3
	Asc.Frame = view
	local plate = make("Frame", "RankPlate", view)
	AnimeSkin.Plate(plate, AnimeSkin.Tint.Gold)
	Asc.Plate = plate
	Asc.RankLine = make("TextLabel", "RankLine", plate, "")
	Asc.TitleLine = make("TextLabel", "TitleLine", plate, "")
	Asc.PointsLine = make("TextLabel", "PointsLine", plate, "")
	Asc.GivesTitle = make("TextLabel", "GivesTitle", view, "ASCENDING GIVES")
	Asc.Cards = {}
	for _, name in { "Luck", "Point" } do
		local card = make("Frame", name .. "Card", view)
		AnimeSkin.Plate(card, AnimeSkin.Tint.Ready)
		Asc.Cards[name] = { Card = card, Text = make("TextLabel", name .. "Give", card, "") }
	end
	Asc.EffectTitle = make("TextLabel", "EffectTitle", view, "WHEN YOU ASCEND")
	Asc.Resets = make("TextLabel", "ResetsLine", view, Asc.Look.Resets)
	Asc.Stays = make("TextLabel", "StaysLine", view, Asc.Look.Stays)
	Asc.Status = make("TextLabel", "StatusLine", view, "")
	local button = make("TextButton", "AscendButton", view, "ASCEND")
	button.TextXAlignment = Enum.TextXAlignment.Center
	button.AutoButtonColor = false
	Asc.Button = button
	-- 9.7 PERKS (design doc 4.52 perk list, owner 2026-12-16): the button and its page over the content (as the confirm
	-- card): a header (PERKS, points to spend, BACK) and one card per AscensionConfig.PERKS row
	local perksButton = make("TextButton", "PerksButton", view, "PERKS")
	perksButton.TextXAlignment = Enum.TextXAlignment.Center
	perksButton.AutoButtonColor = false
	Asc.PerksButton = perksButton
	local page = make("Frame", "Perks", view)
	page.Visible = false
	page.Active = true -- a press on the page never reaches what it covers
	page.ZIndex = 20
	AnimeSkin.Plate(page, AnimeSkin.Tint.Gold)
	Asc.Perks = page
	Asc.PerksTitle = make("TextLabel", "PerksTitle", page, "PERKS")
	Asc.PerkPoints = make("TextLabel", "PerkPoints", page, "")
	Asc.Back = make("TextButton", "BackButton", page, "BACK")
	Asc.PerkCards = {}
	for _, perk in Asc.Config.PERKS do
		local card = make("Frame", "Card_" .. perk.Id, page)
		AnimeSkin.Plate(card, AnimeSkin.Tint.Ready)
		local c = {
			Perk = perk,
			Card = card,
			Name = make("TextLabel", "PerkName", card, perk.Name),
			Info = make("TextLabel", "PerkInfo", card, ""),
			Cost = make("TextLabel", "PerkCost", card, ""),
			Buy = make("TextButton", "BuyButton", card, "BUY"),
		}
		c.Cost.TextXAlignment = Enum.TextXAlignment.Right
		table.insert(Asc.PerkCards, c)
	end
	local pageButtons = { Asc.Back }
	for _, c in Asc.PerkCards do
		table.insert(pageButtons, c.Buy)
	end
	for _, b in pageButtons do
		b.TextXAlignment = Enum.TextXAlignment.Center
		b.AutoButtonColor = false
	end
	AnimeSkin.Button(Asc.Back, "Idle")
	Asc.PerksTitle:SetAttribute("DojoTextColor", AnimeSkin.Dojo.Colors.Verm)
	-- The confirm card: over the whole content, opaque (a slip), last sibling and above it (ZIndexBehavior Sibling).
	local confirm = make("Frame", "Confirm", view)
	confirm.Visible = false
	confirm.Active = true -- a press on the card never reaches what it covers
	confirm.ZIndex = 20
	AnimeSkin.Plate(confirm, AnimeSkin.Tint.Danger)
	Asc.Confirm = confirm
	Asc.ConfirmTitle = make("TextLabel", "ConfirmTitle", confirm, "")
	Asc.ConfirmResets = make("TextLabel", "ConfirmResets", confirm, Asc.Look.Resets)
	Asc.ConfirmStays = make("TextLabel", "ConfirmStays", confirm, Asc.Look.Stays)
	Asc.ConfirmRestart = make("TextLabel", "ConfirmRestart", confirm, Asc.Look.ConfirmRestart)
	Asc.Yes = make("TextButton", "ConfirmButton", confirm, "CONFIRM")
	Asc.No = make("TextButton", "CancelButton", confirm, "CANCEL")
	for _, b in { Asc.Yes, Asc.No } do
		b.TextXAlignment = Enum.TextXAlignment.Center
		b.AutoButtonColor = false
	end
	AnimeSkin.Button(Asc.Yes, "Go")
	AnimeSkin.Button(Asc.No, "Idle")
	for _, heading in { Asc.GivesTitle, Asc.EffectTitle, Asc.ConfirmTitle } do
		heading:SetAttribute("DojoTextColor", AnimeSkin.Dojo.Colors.Verm)
	end
	for _, d in view:GetDescendants() do
		local overlay = d == confirm or confirm:IsAncestorOf(d) or d == page or page:IsAncestorOf(d)
		if d:IsA("GuiObject") and not overlay and d.ZIndex < 4 then
			d.ZIndex = 4
		end
	end
	for _, holder in { confirm, page } do
		for _, d in holder:GetDescendants() do
			if d:IsA("GuiObject") then
				d.ZIndex = 21
			end
		end
	end
end

Asc.Busy, Asc.Reply = false, nil
function Asc.Refresh()
	local function attr(name)
		return player:GetAttribute(name)
	end
	local Look = Asc.Look
	local rank, level = attr("Ascension"), attr("RebirthLevel")
	local shown = Look.TabVisible(attr("RebirthBest"), rank)
	local changed = false
	for _, tab in Asc.Tabs do
		changed = changed or tab.Visible ~= shown
		tab.Visible = shown
	end
	if changed then
		for _, refit in Asc.Rows do
			refit() -- the rows' tab widths follow the shown count now, not only on the deferred Visible signal
		end
	end
	if not shown and Asc.View == "Ascend" then
		Asc.SetView("Rebirth")
	end
	Asc.RankLine.Text = Look.RankText(rank)
	Asc.TitleLine.Text = Look.Title(rank) or "No title yet"
	Asc.PointsLine.Text = Look.PointsText(attr("AscensionPoints"))
	Asc.Cards.Luck.Text.Text = Look.GivesLuckText(rank)
	Asc.Cards.Point.Text.Text = Look.GivesPointText()
	Asc.ConfirmTitle.Text = Look.ConfirmTitle(rank)
	local state = Look.ButtonState(level, rank)
	local active = state.Active and not Asc.Busy
	Asc.Status.Text = Asc.Reply or state.Status
	Asc.Button.Text = state.Label
	Asc.Button.Active = active
	AnimeSkin.Button(Asc.Button, active and "Go" or "Idle")
	if not state.Active and Asc.Confirm.Visible then
		Asc.Confirm.Visible = false -- the state changed under the card: nothing left to confirm
	end
	-- 9.7 PERKS: the cards follow AscensionLook.PerkCard; a reply shows on the points line for 2.5 s
	local points, counts = attr("AscensionPoints"), {}
	for _, c in Asc.PerkCards do
		counts[c.Perk.Id] = attr("AscensionPerk_" .. c.Perk.Id) or 0
	end
	AnimeSkin.Button(Asc.PerksButton, Look.AnyPerkAffordable(points, counts) and "Go" or "Idle")
	Asc.PerkPoints.Text = Asc.PerkReply or Look.PerkPointsText(points)
	for _, c in Asc.PerkCards do
		local card = Look.PerkCard(c.Perk.Id, counts[c.Perk.Id], points)
		local armed = Asc.PerkArmed == c.Perk.Id and card.Active
		local buyable = card.Active and not Asc.PerkBusy
		c.Info.Text = card.Info
		c.Cost.Text = card.Cost
		c.Buy.Text = armed and "SURE?" or card.Label
		c.Buy.Active = buyable
		AnimeSkin.Button(c.Buy, buyable and "Go" or "Idle")
	end
end
-- The shown view's parts (again after each layout pass: the generated fit() may set them Visible).
function Asc.Show()
	local ascend = Asc.View == "Ascend"
	for _, part in { rebirth.Warning, rebirth.Rewards, rebirth.Requirements, rebirth.RebirthButton.Parent } do
		part.Visible = not ascend
	end
	Asc.Frame.Visible = ascend
	Asc.PerksButton.Visible = ascend
end
-- "Rebirth" or "Ascend": which content the Rebirth panel shows (the ASCEND view hides the rebirth parts).
function Asc.SetView(view)
	Asc.View = view == "Ascend" and Asc.Tabs[1].Visible and "Ascend" or "Rebirth"
	Asc.Show()
	Asc.Confirm.Visible = false
	Asc.ClosePerks()
	for name, setLit in Asc.RebirthLit do
		setLit(name == Asc.View)
	end
end
-- A tab press in either strip (`from` the panel it is in, `to` the tab's view).
function Asc.Press(from, to)
	-- the Rebirth strip's REBIRTH tab switches back from the ASCEND view; a tab of the shown view does nothing
	if (from == "Stats" and to == "Stats") or (from == "Rebirth" and to == Asc.View) then
		return
	end
	if to == "Ascend" and not Asc.Tabs[1].Visible then
		return
	end
	UiFeedback.Play("TabSwitch")
	if from == "Stats" then
		Asc.Pending = to -- the Rebirth panel opens on this view
		PanelSwitch.Toggle("Rebirth")
	elseif to == "Stats" then
		PanelSwitch.Toggle("Stats")
	else
		Asc.SetView(to)
	end
end
-- Every open starts on the REBIRTH view (or the one a Stats tab asked for); closing drops the confirm card.
rebirth.Panel.Parent:GetPropertyChangedSignal("Visible"):Connect(function()
	if rebirth.Panel.Parent.Visible then
		local pending = Asc.Pending
		Asc.Pending = nil
		Asc.SetView(pending or "Rebirth")
	else
		Asc.Confirm.Visible = false
		Asc.ClosePerks()
	end
end)
-- 9.7 the PERKS page. A buy takes two presses (points never refund): the first arms the card's button (SURE?) for 3 s,
-- the second sends Remotes.AscensionPerkBuy(perkId) once; the server decides.
Asc.PerkArmed, Asc.PerkBusy, Asc.PerkReply = nil, false, nil
function Asc.ClosePerks()
	Asc.Perks.Visible = false
	Asc.PerkArmed = nil
end
function Asc.OpenPerks()
	if Asc.View ~= "Ascend" then
		return
	end
	Asc.Confirm.Visible = false
	Asc.PerkArmed = nil
	Asc.Refresh()
	Asc.Perks.Visible = true
	UiFeedback.Play("Toggle")
end
function Asc.BuyPerk(id)
	local card
	for _, c in Asc.PerkCards do
		if c.Perk.Id == id then
			card = c
		end
	end
	if not (card and Asc.Perks.Visible and card.Buy.Active) or Asc.PerkBusy then
		return
	end
	if Asc.PerkArmed ~= id then
		Asc.PerkArmed = id
		Asc.Refresh()
		UiFeedback.Play("Toggle")
		task.delay(3, function()
			if Asc.PerkArmed == id then
				Asc.PerkArmed = nil
				Asc.Refresh()
			end
		end)
		return
	end
	Asc.PerkArmed = nil
	Asc.PerkBusy = true
	Asc.Refresh()
	local ok, success, message = pcall(function()
		return remotes:WaitForChild(Asc.Config.PERK_REMOTE):InvokeServer(id)
	end)
	Asc.PerkReply = ok and (success and ("BOUGHT " .. string.upper(card.Perk.Name)) or tostring(message))
		or "Connection error"
	Asc.PerkBusy = false
	Asc.Refresh()
	local reply = Asc.PerkReply
	task.delay(2.5, function()
		if Asc.PerkReply == reply then
			Asc.PerkReply = nil
			Asc.Refresh()
		end
	end)
end
function Asc.OpenConfirm()
	if not Asc.Button.Active or Asc.Busy then
		return
	end
	Asc.ClosePerks()
	Asc.Refresh()
	Asc.Confirm.Visible = true
	UiFeedback.Play("Toggle")
end
function Asc.Cancel()
	Asc.Confirm.Visible = false
end
function Asc.Send()
	if not Asc.Confirm.Visible or Asc.Busy then
		return
	end
	Asc.Confirm.Visible = false
	Asc.Busy = true
	Asc.Refresh()
	local ok, success, message = pcall(function()
		return remotes:WaitForChild(Asc.Config.REMOTE):InvokeServer()
	end)
	Asc.Reply = ok and (success and "ASCENDED!" or tostring(message)) or "Connection error"
	if ok and success then
		UiFeedback.Play("MetaAscension") -- docs/AUDIO_SPEC.md 4.2: its own signature sting
		MusicStings.After("MetaAscension", UiFeedback.Play) -- AUDIO_SPEC 5: then MusStingAscension
	end
	Asc.Busy = false
	Asc.Refresh()
	local reply = Asc.Reply
	task.delay(2.5, function()
		if Asc.Reply == reply then
			Asc.Reply = nil
			Asc.Refresh()
		end
	end)
end
Asc.Button.Activated:Connect(Asc.OpenConfirm)
Asc.PerksButton.Activated:Connect(Asc.OpenPerks)
Asc.Back.Activated:Connect(Asc.ClosePerks)
for _, c in Asc.PerkCards do
	c.Buy.Activated:Connect(function()
		Asc.BuyPerk(c.Perk.Id)
	end)
end
Asc.Yes.Activated:Connect(Asc.Send)
Asc.No.Activated:Connect(Asc.Cancel)
for _, name in { "RebirthLevel", "RebirthBest", "Ascension", "AscensionPoints" } do
	player:GetAttributeChangedSignal(name):Connect(Asc.Refresh)
end
for _, perk in Asc.Config.PERKS do
	player:GetAttributeChangedSignal("AscensionPerk_" .. perk.Id):Connect(Asc.Refresh)
end
Asc.Refresh()
Asc.SetView("Rebirth")
-- Studio test seam (Client/UiTest/UiAscension): a LocalScript can not fire Activated, so the scenario presses through
-- the same handlers. Studio only.
if RunService:IsStudio() then
	local folder = Instance.new("Folder")
	folder.Name = "AscendTest"
	local pressEvent = Instance.new("BindableEvent")
	pressEvent.Name = "Press"
	pressEvent.Parent = folder
	folder.Parent = rebirth.Gui
	local actions = {
		AscendTab = function()
			Asc.Press("Rebirth", "Ascend")
		end,
		RebirthTab = function()
			Asc.Press("Rebirth", "Rebirth")
		end,
		StatsAscendTab = function()
			Asc.Press("Stats", "Ascend")
		end,
		Ascend = Asc.OpenConfirm,
		Confirm = function()
			task.spawn(Asc.Send)
		end,
		Cancel = Asc.Cancel,
		Perks = Asc.OpenPerks,
		PerksBack = Asc.ClosePerks,
	}
	pressEvent.Event:Connect(function(what)
		local action = actions[what]
		local perkId = type(what) == "string" and string.match(what, "^BuyPerk:(.+)$")
		if action then
			action()
		elseif perkId then
			task.spawn(Asc.BuyPerk, perkId)
		end
	end)
end

-- The former Settings auto-roll row is now the local top-down camera toggle.
local function refreshTopDown()
	local on = player:GetAttribute("TopDownView") == true
	label(settings.AutoName, "TOP-DOWN VIEW")
	switch(settings.AutoToggle, on)
end
settings.AutoToggle.Activated:Connect(function()
	player:SetAttribute("TopDownView", player:GetAttribute("TopDownView") ~= true)
	refreshTopDown()
	UiFeedback.Play("Toggle", nil, { Off = player:GetAttribute("TopDownView") ~= true })
end)
refreshTopDown()

-- Track camera (docs/CAMERA_SPEC.md): LocalPlayer attribute TrackCamera, session-local like TopDownView; unset = ON.
local function refreshTrackCamera()
	label(settings.TrackCameraName, "TRACK CAMERA")
	switch(settings.TrackCameraToggle, player:GetAttribute("TrackCamera") ~= false)
end
-- AUTO SELL row (design doc 4.36): the toggle shows the setting and opens the popup, where N is typed.
label(settings.AutoSellName, "AUTO SELL")
local function refreshAutoSellRow()
	switch(settings.AutoSellToggle, player:GetAttribute("AutoSell") == true)
end
player:GetAttributeChangedSignal("AutoSell"):Connect(refreshAutoSellRow)
refreshAutoSellRow()
local RollOptions = require(script.Parent.Parent:WaitForChild("RollOptions"))
settings.AutoSellToggle.Activated:Connect(RollOptions.OpenAutoSell)
-- Back (gamepad B, Escape): the Auto Sell popup opened from Settings closes first, then the page.
PanelSwitch.SetBack("Settings", RollOptions.Back)
settings.TrackCameraToggle.Activated:Connect(function()
	player:SetAttribute("TrackCamera", player:GetAttribute("TrackCamera") == false)
	refreshTrackCamera()
	UiFeedback.Play("Toggle", nil, { Off = player:GetAttribute("TrackCamera") == false })
end)
refreshTrackCamera()

-- Ghost (design doc 4.54, docs/GHOST_RACE_SPEC.md 7): LocalPlayer attribute GhostRace, session-local; unset = ON.
local function refreshGhost()
	label(settings.GhostName, "GHOST")
	switch(settings.GhostToggle, player:GetAttribute("GhostRace") ~= false)
end
settings.GhostToggle.Activated:Connect(function()
	player:SetAttribute("GhostRace", player:GetAttribute("GhostRace") == false)
	refreshGhost()
	UiFeedback.Play("Toggle", nil, { Off = player:GetAttribute("GhostRace") == false })
end)
refreshGhost()

-- Optional bird's-eye camera for auto racing. Mouse-wheel zoom changes the
-- camera height, keeping the runner visible from above instead of using a chase
-- camera. The normal Roblox camera is restored when auto racing ends.
local topDownHeight = 48
local TOP_DOWN_MIN = 22
local TOP_DOWN_MAX = 110
local topDownWasActive = false
local savedCameraSubject, savedFieldOfView

local function restoreTopDownCamera(camera)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	-- Only a camera this view took: the Summon page and the arrival sweep own a Scriptable camera of their own
	local wasScripted = topDownWasActive
	topDownWasActive = false
	if wasScripted then
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = humanoid or savedCameraSubject
	end
	if wasScripted and savedFieldOfView then
		camera.FieldOfView = savedFieldOfView
	end
end

UserInputService.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseWheel and player:GetAttribute("TopDownView") == true then
		topDownHeight = math.clamp(topDownHeight - input.Position.Z * 6, TOP_DOWN_MIN, TOP_DOWN_MAX)
	end
end)

-- The local player's visible runner while auto racing (Client/RunnerView), or nil.
local function autoRaceRunner()
	local model = RunnerVisual.LocalRunner()
	return model and model:GetAttribute("AutoRace") and model or nil
end

RunService.RenderStepped:Connect(function(dt)
	if BossWaitCamera.Held() then
		return -- the exhaustion view holds the camera Scriptable, and gives it back as Custom
	end
	local camera = workspace.CurrentCamera
	local autoRacing = player:GetAttribute("AutoRacing") == true
	-- A boss event locks its view (design doc 4.37), whatever the saved top-down setting.
	local topDown = player:GetAttribute("TopDownView") == true and player:GetAttribute("BossEvent") ~= true
	local runner = autoRacing and topDown and autoRaceRunner() or nil
	if runner and camera then
		if not topDownWasActive then
			topDownWasActive = true
			savedCameraSubject = camera.CameraSubject
			savedFieldOfView = camera.FieldOfView
		end
		local target = runner:GetPivot().Position + Vector3.new(0, 2, 0)
		local desired = CFrame.lookAt(target + Vector3.new(0, topDownHeight, 0), target)
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = 55
		camera.CFrame = camera.CFrame:Lerp(desired, 1 - 0.84 ^ (dt * 60)) -- same feel as 0.16 per frame at 60 fps, at any fps
	elseif camera and (topDownWasActive or not autoRacing) then
		restoreTopDownCamera(camera)
	end
end)

player:GetAttributeChangedSignal("AutoRacing"):Connect(function()
	if player:GetAttribute("AutoRacing") ~= true then
		local camera = workspace.CurrentCamera
		if camera then
			restoreTopDownCamera(camera)
		end
	end
end)

hud.Index.Activated:Connect(function()
	PanelSwitch.Toggle("Index")
end)
hud.Stats.Activated:Connect(function()
	PanelSwitch.Toggle("Stats")
end)
hud.Settings.Activated:Connect(function()
	PanelSwitch.Toggle("Settings")
end)
hud.Rebirth.Activated:Connect(function()
	PanelSwitch.Toggle("Rebirth")
end)
UserInputService.InputBegan:Connect(function(input, consumed)
	if not consumed and input.KeyCode == Enum.KeyCode.Escape then
		-- Settings is left to PanelSwitch's Escape, which goes through Back so its Auto Sell popup closes first.
		for _, name in ipairs({ "Index", "Stats", "Rebirth" }) do
			PanelSwitch.Close(name)
		end
	end
end)

local function refreshIndex()
	local team = string.split(player:GetAttribute("Team") or "", ",")
	local count = 0
	local shared = 0 -- every world's discoveries: they earn the points together (design doc 4.47)
	for _, spec in catalog.Everything() do
		shared += data:FindFirstChild(spec.Id) and 1 or 0
	end
	for id, tile in pairs(tiles) do
		local owned = data:FindFirstChild(id) ~= nil
		tile.Frame:SetAttribute("Owned", owned)
		tile.Name.Text = owned and tile.Spec.Name or "???"
		tile.Art.ImageColor3 = owned and Color3.new(1, 1, 1) or Color3.new(0, 0, 0)
		tile.Locked.Visible = not owned
		-- Design doc 4.55: an undiscovered event-only character says which weather drops it (WeatherConfig.DropText)
		local dropText = not owned and tile.Spec.Event and WeatherConfig.DropText(tile.Spec.Event)
		tile.Info.Text = owned and format.RateText(RaceConfig.Cruise(tile.Spec)) or dropText or tile.Spec.Rarity
		-- No Equip row on an undiscovered card: its rarity and name drop to the bottom edge.
		tile.Info.Position = UDim2.new(0, 8, 1, owned and -78 or -48)
		tile.Name.Position = UDim2.new(0, 8, 1, owned and -62 or -32)
		tile.Category.Visible = owned
		-- Copies stars (design doc 4.53, STARS_SPEC 3, proposed): top-left, owned cards only
		StarBadge.Set(tile.Frame, owned and StarBadge.Count(id, player) or 0, {
			Position = UDim2.fromOffset(8, 8),
			TextSize = 18,
			ZIndex = 8,
		})
		Components.TintCard(tile.Frame, tile.Spec, config, owned)
		tile.Equip.Visible = owned
		local on = table.find(team, id) ~= nil -- design doc 4.22: green = on the Team, in any of its 3 slots
		tile.Stroke.Color = on and GREEN or UiTheme.Outline
		-- Design doc 4.2: single equip moves to slot 1 and the server swaps, so only slot 1 has nothing left to do.
		local first = team[1] == id
		tile.Equip.Active = owned and not first
		tile.Equip.Selectable = owned and not first
		Components.Tint(tile.Equip, first and GRAY or GREEN)
		tile.Equip.Label.Text = first and "IN TEAM" or "EQUIP"
		if owned then
			count += 1
		end
	end
	if index.Gui:GetAttribute("InventoryTab") == "Enemies" then
		local total = #NpcConfig.Tracks
		index.IndexProgress.Text =
			string.format("%d / %d DEFEATED", math.clamp(player:GetAttribute("BestTrack") or 0, 0, total), total)
		return
	end
	if index.Gui:GetAttribute("InventoryTab") == "Sidekicks" then
		index.IndexProgress.Text = index.Gui:GetAttribute("SidekicksProgress") or ""
		return
	end
	if index.Gui:GetAttribute("InventoryTab") == "Relics" then
		index.IndexProgress.Text = index.Gui:GetAttribute("RelicsProgress") or ""
		return
	end
	index.IndexProgress.Text = string.format(
		"%d / %d DISCOVERED · NEXT POINT IN %d",
		count,
		#catalog.All(),
		config.DISCOVERIES_PER_POINT - shared % config.DISCOVERIES_PER_POINT
	)
end
-- Studio test seam (Client/UiTest/UiLeftoverBugs, bug enemies-page-wrong-count): redraws the Index for the tab the
-- scenario set on the gui's InventoryTab attribute. Studio only.
if RunService:IsStudio() then
	local folder = Instance.new("Folder")
	folder.Name = "IndexTest"
	local redraw = Instance.new("BindableEvent")
	redraw.Name = "Refresh"
	redraw.Parent = folder
	folder.Parent = index.Gui
	redraw.Event:Connect(refreshIndex)
end
local EQUIP_ANSWER_SECONDS = 3 -- placeholder: a press the server has not answered by then was refused
local pressedEquip, pressedUntil = nil, 0
for id, tile in pairs(tiles) do
	tile.Equip.Activated:Connect(function()
		if tile.Equip.Active and data:FindFirstChild(id) then
			pressedEquip, pressedUntil = id, os.clock() + EQUIP_ANSWER_SECONDS
			remotes.EquipCharacter:FireServer(id)
		end
	end)
end
-- The Equip cue is the server's yes, so a refusal plays none. On the card: a tile that lands on slot 1 turns its button
-- disabled, and a disabled button does not move (design doc 4.20).
local function equipAnswered()
	local id = pressedEquip
	if id and os.clock() > pressedUntil then
		pressedEquip = nil
	elseif
		id
		and (
			player:GetAttribute("EquippedCharacter") == id
			or string.split(player:GetAttribute("Team") or "", ",")[1] == id
		)
	then
		pressedEquip = nil
		UiFeedback.Play("Equip", tiles[id].Frame)
	end
end
player:GetAttributeChangedSignal("EquippedCharacter"):Connect(equipAnswered)
player:GetAttributeChangedSignal("Team"):Connect(equipAnswered)
data.ChildAdded:Connect(refreshIndex)
data.ChildRemoved:Connect(refreshIndex)
-- A Copies change can move a card's stars (design doc 4.53): redraw only when it does
local shownStars = {}
local function watchStars(entry)
	shownStars[entry.Name] = StarBadge.Count(entry.Name, player)
	entry:GetAttributeChangedSignal("Copies"):Connect(function()
		local stars = StarBadge.Count(entry.Name, player)
		if stars ~= shownStars[entry.Name] then
			shownStars[entry.Name] = stars
			refreshIndex()
		end
	end)
end
for _, entry in data:GetChildren() do
	watchStars(entry)
end
data.ChildAdded:Connect(watchStars)
player:GetAttributeChangedSignal("EquippedCharacter"):Connect(refreshIndex)
player:GetAttributeChangedSignal("Team"):Connect(refreshIndex)
player:GetAttributeChangedSignal("BestTrack"):Connect(refreshIndex)
index.Gui:GetAttributeChangedSignal("SidekicksProgress"):Connect(refreshIndex)
index.Gui:GetAttributeChangedSignal("RelicsProgress"):Connect(refreshIndex)
refreshIndex()
require(Ui.InventoryTabs).Attach(index, player, refreshIndex)

local function refreshStats()
	local free = player:GetAttribute("StatPoints") or 0
	stats.Points.Text = string.format("%d FREE POINT%s", free, free == 1 and "" or "S")
	for _, badge in statsTabBadges do
		badge.Visible = free > 0
		badge.Text = tostring(free)
	end
	local allocations = {}
	for _, stat in ipairs(config.STATS) do
		allocations[stat] = player:GetAttribute("Alloc_" .. stat) or 0
	end
	local multis = config.Multis(allocations)
	local earned = free
	for _, points in allocations do
		earned += points
	end
	for stat, row in pairs(rows) do
		local available = free > 0
		row.Frame.Accent.Fill.Size = UDim2.fromScale(earned > 0 and allocations[stat] / earned or 0, 1)
		row.Value.Text = string.format(
			"%d pts · %s > %s",
			allocations[stat],
			format.Multi(multis[stat]),
			format.Multi(multis[stat] + config.PER_POINT[stat])
		)
		row.Plus.Active = available
		row.Plus.Selectable = available
		AnimeSkin.Button(row.Plus, available and "Go" or "Idle") -- 4.46 stats frame: the vermilion tile for every stat
	end
	label(hud.Stats, "STATS")
	local badge = hud.Stats:FindFirstChild("PointsBadge")
	if badge then
		badge.Visible = free > 0
		badge.Text = tostring(free)
	end
end
for stat, row in pairs(rows) do
	row.Plus.Activated:Connect(function()
		if row.Plus.Active then
			remotes.AllocateStat:FireServer(stat)
		end
	end)
	player:GetAttributeChangedSignal("Alloc_" .. stat):Connect(refreshStats)
end
player:GetAttributeChangedSignal("StatPoints"):Connect(refreshStats)
refreshStats()

-- Design doc 4.42: stat rows on slanted plates in their own colour, rebirth rewards on angular cards.
for _, row in pairs(rows) do
	local frame = row.Frame
	AnimeSkin.Plate(frame, frame:GetAttribute("AccentColor"))
	frame.Lift.Visible = false
	frame.Accent.BackgroundColor3 = AnimeSkin.Dojo.Colors.Track -- a progress track on paper (4.46)
end
for _, row in settings.Panel:GetDescendants() do
	local face = row:IsA("Frame") and row.Name:match("Row$") and row:FindFirstChild("Face")
	if face then
		AnimeSkin.Plate(face)
		for _, partName in { "Shadow", "Lift" } do
			local part = row:FindFirstChild(partName) or face:FindFirstChild(partName)
			if part then
				part.Visible = false
			end
		end
	end
end
for _, name in { "LuckReward", "SpeedReward", "PointReward" } do
	local reward = rebirth.Gui:FindFirstChild(name, true)
	local face = reward and reward:FindFirstChild("Face")
	if face then
		AnimeSkin.Card(face)
		for _, partName in { "Shadow", "Lift" } do
			local part = reward:FindFirstChild(partName) or face:FindFirstChild(partName)
			if part then
				part.Visible = false
			end
		end
	end
end

-- Design doc 4.42 spacing standard: Rebirth, Stats and Settings wear the Index's frame in its design units, as
-- Client/IndexAnimeStyle and Client/QuestAnimeStyle lay it out (AnimeSkin.Units: 1200 x 620, phone 650 x 420): logo,
-- title and close in the header band, art tabs in the row at y 98, content from y 164 to 82 above the bottom, a count
-- line in the footer.
-- fitPanels draws the panels at a UIScale (BaseScale), so a px token becomes design units through `units`. The
-- generated fit() re-applies the authored rects on every resize; those writes queue this layout again (as the Index).
local HudIcons = require(Ui.HudIcons)
local TOKEN, SPACE = AnimeSkin.Size, AnimeSkin.Space
local HEAVY = { Title = true, Section = true, Item = true }
local function phoneView()
	local camera = workspace.CurrentCamera
	return camera ~= nil and camera.ViewportSize.Y <= 500
end
local function baseScale(frame)
	local scale = frame:GetAttribute("BaseScale")
	return type(scale) == "number" and scale > 0 and scale or 0.57 -- before the first fit: the Index's desktop scale
end
-- A px token (AnimeSkin.Px, so phones scale it too) in `frame`'s design units.
local function units(frame, px)
	return math.floor(AnimeSkin.Px(px) / baseScale(frame) + 0.5)
end
-- Design doc 4.42 "Nothing under 13 px", on screen.
local TEXT_FLOOR = 13
-- A scaled text's UITextSizeConstraint is in screen px: Roblox sizes TextScaled text in the drawn (post-UIScale) box and
-- clamps that size, so its limits are not multiplied by the panel's UIScale (a fixed TextSize is). Measured in Studio
-- (lead, 2026-12-08, Rebirth at UIScale 0.611): the footer line's 28-unit box drew 17.1 px tall and its text took the
-- minimum, 22, as 22 px (TextBounds 22) and overflowed. So scaled limits take px (AnimeSkin.Px), fixed sizes units.
-- One of the five text roles (AnimeSkin.Label) at its px size on screen, after Label's own deferred pass. `fit`: a
-- Body or Caption line may shrink (to TEXT_FLOOR) to stay on its line.
local function role(frame, text, name, fit)
	AnimeSkin.Label(text, name)
	local function scaled()
		if HEAVY[name] or fit then
			local size = math.clamp(AnimeSkin.Px(TOKEN[name]), TEXT_FLOOR, 100)
			text.TextScaled = true
			local limit = text:FindFirstChildOfClass("UITextSizeConstraint") or Instance.new("UITextSizeConstraint")
			limit.MaxTextSize, limit.MinTextSize = size, TEXT_FLOOR
			limit.Parent = text
		else
			text.TextSize = math.min(units(frame, TOKEN[name]), 100)
		end
	end
	scaled()
	task.defer(scaled)
end
-- Design doc 4.42 "Nothing under 13 px", on screen: phones take every token at AnimeSkin's PHONE_SCALE, which put the
-- 13 px caption at 10 px (UI fix pass, lead 2026-12-08, proposed; the floor is the design doc's "Nothing under 13 px"). After a panel's layout (and the roles' deferred passes),
-- every text in it is raised to 13 px on screen: a fixed TextSize times the UIScales above it, a scaled text's
-- MinTextSize as it stands (screen px, see role).
local floorWatched = setmetatable({}, { __mode = "k" })
local function screenScale(gui)
	local scale, o = 1, gui
	while o and not o:IsA("LayerCollector") do
		local s = o:FindFirstChildOfClass("UIScale")
		-- motion scales (UiMotion's MotionScale, a button's HoverScale) rest at 1: a pop or hover mid-tween is not the
		-- size the text rests at
		if s and s.Name ~= "MotionScale" and s.Name ~= "HoverScale" then
			scale *= s.Scale
		end
		o = o.Parent
	end
	return scale
end
local function floorText(text)
	if text.TextScaled then
		-- screen px already (see role): at least TEXT_FLOOR whatever the panel's scale; a missing constraint caps nothing
		local limit = text:FindFirstChildOfClass("UITextSizeConstraint")
		if not limit then
			limit = Instance.new("UITextSizeConstraint")
			limit.MaxTextSize = 100
			limit.Parent = text
		end
		if limit.MaxTextSize < TEXT_FLOOR then
			limit.MaxTextSize = TEXT_FLOOR
		end
		if limit.MinTextSize < TEXT_FLOOR then
			limit.MinTextSize = TEXT_FLOOR
		end
		return
	end
	-- a fixed TextSize is drawn times the UIScales above it
	local scale = screenScale(text)
	if scale <= 0 then
		return
	end
	local need = math.ceil(TEXT_FLOOR / scale - 1e-3)
	if text.TextSize < need then
		text.TextSize = need
	end
end
-- A text box's height in design units that holds TEXT_FLOOR px at the frame's resting scale (2 px to spare), never less
-- than `h`; the box grows about its middle (`y` returned moved up by half the growth).
local function floorBox(frame, y, h)
	local need = math.ceil((TEXT_FLOOR + 2) / baseScale(frame))
	if h >= need then
		return y, h
	end
	return y - math.floor((need - h) / 2), need
end
local function floorTexts(root)
	for _, d in root:GetDescendants() do
		if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
			floorText(d)
			if not floorWatched[d] then
				floorWatched[d] = true -- a later TextSize or TextScaled write (the generated fit, a role) is floored again
				d:GetPropertyChangedSignal("TextSize"):Connect(function()
					floorText(d)
				end)
				d:GetPropertyChangedSignal("TextScaled"):Connect(function()
					floorText(d)
				end)
			end
		end
	end
end
local function place(gui, x, y, w, h)
	gui.AnchorPoint = Vector2.zero
	gui.Position, gui.Size = UDim2.fromOffset(x, y), UDim2.fromOffset(w, h)
end
-- The panel's tab strip into the tabs row: art tabs of one size, captions on one line, 14 px or more on screen.
local tabsRow
function tabsRow(strip, g)
	place(strip, 56, g.Tabs, g.W - 112, 40)
	-- two tabs ("PLAYER PROFILE" fits on one line); three (ASCEND shown, ASCENSION_SPEC 9.1) share the row in thirds
	-- Asc.Refresh refits the row itself when it shows or hides ASCEND (lead's iPhone run 2026-12-09: the rows kept
	-- the two-tab width with three shown); the Visible watch covers any other change.
	Asc.Rows[strip] = function()
		tabsRow(strip, g)
	end
	local shown = 0
	for _, tab in strip:GetChildren() do
		if tab:IsA("TextButton") then
			shown += tab.Visible and 1 or 0
			if not tab:GetAttribute("RowWatched") then
				tab:SetAttribute("RowWatched", true)
				tab:GetPropertyChangedSignal("Visible"):Connect(function()
					tabsRow(strip, g)
				end)
			end
		end
	end
	-- the strip's width less the list's gaps, shared (lead's iPhone run 2026-12-09: (W - 120) / 3 ignored the second
	-- gap and AscendTab ran 4.4 px past the strip); two tabs: (W - 120) / 2 as before
	local n = math.max(2, shown)
	local list = strip:FindFirstChildOfClass("UIListLayout")
	local padding = list and list.Padding.Offset or 8
	local width = math.min(300, math.floor((g.W - 112 - (n - 1) * padding) / n))
	for _, tab in strip:GetChildren() do
		if tab:IsA("TextButton") then
			tab.Size = UDim2.fromOffset(width, 40)
			local caption = tab:FindFirstChild("AnimeCaption")
			caption.Position, caption.Size = UDim2.fromOffset(8, 0), UDim2.new(1, -16, 1, 0)
			-- scaled: the limits are screen px (see role); 14 px or more on screen
			AnimeSkin.Text(caption, math.max(14, AnimeSkin.Px(TOKEN.Body)))
			caption:FindFirstChildOfClass("UITextSizeConstraint").MinTextSize = 14
			local badge = tab:FindFirstChild("Badge")
			if badge then
				badge.Size = UDim2.fromOffset(g.u(24), g.u(24))
				badge.TextSize = g.u(TOKEN.Caption)
			end
		end
	end
end
local function indexFrame(refs, icon, content)
	local frame, face, header = refs.Panel.Parent, refs.Panel, refs.Header
	local band, close = header.Parent, refs.Close.Parent
	local _, placeChrome = AnimeSkin.Chrome(face, "AnimeChrome", 1)
	-- The Index chrome replaces the shared body art and strip PanelFrame.PaintGenerated put on.
	local body, strip = face:FindFirstChild("AnimeBody"), header:FindFirstChild("AnimeStrip")
	if body then
		body.Visible = false
	end
	if strip then
		strip.Visible = false
	end
	local logo = Instance.new("ImageLabel")
	logo.Name = "AnimeLogo"
	logo.BackgroundTransparency = 1
	logo.Image = icon
	logo.ScaleType = Enum.ScaleType.Fit
	logo.ZIndex = 11
	logo.Parent = header
	band.ZIndex = 8
	refs.Title.ZIndex = 10
	refs.Title.TextXAlignment = Enum.TextXAlignment.Left
	close.ZIndex = 10
	-- Design doc 4.46 header (AnimeSkin.IndexFrame's): the brushed rule under the header band, on the paper.
	local rule = face:FindFirstChild("HeaderRule") or Instance.new("Frame")
	rule.Name = "HeaderRule"
	rule.BackgroundColor3 = AnimeSkin.Dojo.Colors.InkSoft
	rule.BackgroundTransparency = 0.45
	rule.BorderSizePixel = 0
	rule.Active = false
	rule.ZIndex = 2
	rule.Parent = face
	local g = {
		Frame = frame,
		u = function(px)
			return units(frame, px)
		end,
		Role = function(text, name, fit)
			role(frame, text, name, fit)
		end,
	}
	local function layout()
		local small = phoneView()
		local U = AnimeSkin.Units
		local W, H = small and U.PhoneW or U.W, small and U.PhoneH or U.H
		placeChrome(-40, -70, W + 80, H + 100)
		if frame.Size ~= UDim2.fromOffset(W, H) then
			frame.Size = UDim2.fromOffset(W, H)
		end
		-- The header band (0 to 98) spans the panel's top at its origin, so its parts sit in panel coordinates. Design
		-- doc 4.46, as AnimeSkin.IndexFrame: logo 70 at (28, 14), the brush title after it, the seal close 64 at 92 in
		-- from the right (Scale + offset: it stays in the frame at any width), the rule at y 90.
		place(band, 0, 0, W, 98)
		refs.Title.AnchorPoint = Vector2.zero
		refs.Title.Position, refs.Title.Size = UDim2.fromOffset(108, 12), UDim2.new(1, -228, 0, 72)
		refs.Title.Rotation = 0
		AnimeSkin.Text(refs.Title, 72)
		place(logo, 28, 14, 70, 70)
		close.AnchorPoint = Vector2.zero
		close.Position, close.Size = UDim2.new(1, -92, 0, 16), UDim2.fromOffset(64, 64)
		rule.AnchorPoint = Vector2.zero
		rule.Position, rule.Size = UDim2.fromOffset(28, 90), UDim2.new(1, -56, 0, 3)
		g.W, g.H, g.Tabs, g.Phone = W, H, small and 90 or 98, small
		g.Top = small and 144 or 164
		g.Height = H - g.Top - 82
		content(g)
		-- after the roles' own deferred passes (AnimeSkin.Label, role's scaled): one more frame, then the floor
		task.defer(task.defer, floorTexts, frame)
	end
	local queued = false
	local function queue()
		if not queued then
			queued = true
			task.defer(function()
				queued = false
				layout()
			end)
		end
	end
	for _, object in { frame, band, close } do
		object:GetPropertyChangedSignal("Position"):Connect(queue)
		object:GetPropertyChangedSignal("Size"):Connect(queue)
	end
	frame:GetAttributeChangedSignal("BaseScale"):Connect(queue)
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(queue)
	end
	layout()
	queue() -- after the deferred passes of AnimeSkin.Tab / Title and UiTheme.Apply
end

-- The Index chrome art draws a footer plate: a count line fills it on every Racer panel, as the Index does (G1).
-- The line lives on the panel Face (same coordinates as the Index's IndexProgress), under the header band.
local function footerLine(refs, g, value)
	local face = refs.Panel
	local line = face:FindFirstChild("AnimeFooterLine")
	if not line then
		line = Instance.new("TextLabel")
		line.Name = "AnimeFooterLine"
		line.BackgroundTransparency = 1
		line.ZIndex = 4
		line.Parent = face
		line:SetAttribute("DojoTextColor", AnimeSkin.Dojo.Colors.Cream) -- on its lacquer plate (4.46)
		AnimeSkin.Dojo.FooterPlate(line, 10)
	end
	line.Text = value
	local lineY, lineH = floorBox(g.Frame, g.H - 60, 28) -- 13 px of text fits at any panel scale
	place(line, math.floor(g.W * 303 / 920), lineY, math.floor(g.W * 312 / 920), lineH)
	line.TextXAlignment = Enum.TextXAlignment.Center
	g.Role(line, "Body", true)
end

-- 4.46 rebirth frame: the warning on a slip with a vermilion bar and title, the requirement bar a vermilion fill on
-- a paper track; the free points line cream on the footer's lacquer plate.
AnimeSkin.Plate(rebirth.Warning, AnimeSkin.Tint.Danger)
rebirth.WarningTitle:SetAttribute("DojoTextColor", AnimeSkin.Dojo.Colors.Verm)
AnimeSkin.Dojo.Fill(rebirth.Bar, AnimeSkin.Dojo.Colors.Track)
refreshRebirth() -- the fill's colour follows eligibility (paintRebirthFill)
stats.Points:SetAttribute("DojoTextColor", AnimeSkin.Dojo.Colors.Cream)
AnimeSkin.Dojo.FooterPlate(stats.Points, 10)
-- The ASCEND view in the Rebirth panel's content area (ASCENSION_SPEC 9.2, 9.6; sizes proposed). Desktop and phone: two
-- columns, the rank plate and what Ascending gives on the left, resets / stays and the status line with the ASCEND
-- button on the right; nothing scrolls. Every line holds 13 px text with 6 to spare (4.42). Phones (194 units of
-- content) show STAYS on the confirm card only, and drop the GIVES heading where even that does not fit.
function Asc.Layout(g, left, width)
	local u, frame = g.u, g.Frame
	local H = g.Height
	local gap, inner = u(SPACE.Gap), u(SPACE.Inner)
	local small = math.floor(inner / 2)
	local lineMin = math.ceil((TEXT_FLOOR + 6) / baseScale(frame))
	local lineH = math.max(u(TOKEN.Body + 4), lineMin)
	local headH = math.max(u(TOKEN.Section + 4), lineMin)
	local buttonH = math.max(u(SPACE.Button), lineMin)
	local sp = g.Phone and small or inner
	place(Asc.Frame, left, g.Top, width, H)
	local colW = math.floor((width - gap) / 2)
	local rightX = colW + gap
	local rightW = width - rightX
	local function textX(plate)
		local bar = plate:FindFirstChild("AnimePlate")
		return (bar and bar.Position.X.Offset + bar.Size.X.Offset or 0) + inner
	end
	-- left: the rank plate (three lines), then ASCENDING GIVES and its two cards
	local plateH = 3 * lineH + 2 * small
	place(Asc.Plate, 0, 0, colW, plateH)
	local px = textX(Asc.Plate)
	for i, line in { Asc.RankLine, Asc.TitleLine, Asc.PointsLine } do
		place(line, px, small + (i - 1) * lineH, colW - px - inner, lineH)
		g.Role(line, i == 1 and "Item" or "Body", true)
	end
	local cardH = g.Phone and lineH or lineH + inner
	local y = plateH + sp
	-- desktop: the PERKS button (9.7) at the bottom of the left column; phones put it beside ASCEND
	local leftH = g.Phone and H or H - buttonH - sp
	local withHeading = y + headH + sp + 2 * cardH + small <= leftH
	Asc.GivesTitle.Visible = withHeading
	if withHeading then
		place(Asc.GivesTitle, 0, y, colW, headH)
		g.Role(Asc.GivesTitle, "Section")
		y += headH + sp
	end
	for _, name in { "Luck", "Point" } do
		local card = Asc.Cards[name]
		place(card.Card, 0, y, colW, cardH)
		local cx = textX(card.Card)
		place(card.Text, cx, 0, colW - cx - inner, cardH)
		g.Role(card.Text, "Body", true)
		y += cardH + small
	end
	-- right: RESETS, STAYS (desktop), the status line and the ASCEND button at the bottom
	-- desktop: under a WHEN YOU ASCEND heading (as ASCENDING GIVES on the left), RESETS and STAYS stacked tight at the
	-- top (lead's screenshots 2026-12-09: they sat a column apart); phones keep the room for the status line
	local resetsH = g.Phone and 2 * lineH or lineH
	local effectY = 0
	Asc.EffectTitle.Visible = not g.Phone
	if not g.Phone then
		place(Asc.EffectTitle, rightX, 0, rightW, headH)
		g.Role(Asc.EffectTitle, "Section")
		effectY = headH + sp
	end
	place(Asc.Resets, rightX, effectY, rightW, resetsH)
	local buttonW = g.Phone and math.floor((rightW - gap) / 2) or math.min(rightW, u(160))
	place(Asc.Button, rightX + rightW - buttonW, H - buttonH, buttonW, buttonH)
	if g.Phone then
		place(Asc.PerksButton, rightX, H - buttonH, buttonW, buttonH)
	else
		place(Asc.PerksButton, 0, H - buttonH, math.min(colW, u(160)), buttonH)
	end
	g.Role(Asc.PerksButton, "Item")
	Asc.Stays.Visible = not g.Phone
	if g.Phone then
		local statusY = resetsH + sp
		place(Asc.Status, rightX, statusY, rightW, H - buttonH - sp - statusY)
	else
		local staysY = effectY + resetsH + small
		place(Asc.Stays, rightX, staysY, rightW, math.min(2 * lineH, H - buttonH - 2 * sp - staysY))
		place(Asc.Status, rightX, H - buttonH, rightW - buttonW - gap, buttonH)
		g.Role(Asc.Stays, "Body", true)
	end
	g.Role(Asc.Resets, "Body", true)
	g.Role(Asc.Status, "Body", true)
	g.Role(Asc.Button, "Item")
	-- the confirm card over the whole view: title, RESETS, STAYS, the restart line, then CANCEL and CONFIRM side by side
	place(Asc.Confirm, 0, 0, width, H)
	local cx = textX(Asc.Confirm)
	local cw = width - cx - inner
	place(Asc.ConfirmTitle, cx, small, cw, headH)
	local bw = math.min(u(200), math.floor((cw - gap) / 2))
	local by = H - small - buttonH
	place(Asc.Yes, cx + cw - bw, by, bw, buttonH)
	place(Asc.No, cx + cw - 2 * bw - gap, by, bw, buttonH)
	local ry = small + headH + small
	place(Asc.ConfirmResets, cx, ry, cw, lineH)
	-- STAYS right under RESETS (two lines at most), not spread down to the buttons (lead's screenshots 2026-12-09)
	local staysY = ry + lineH + small
	-- the restart line's one line is kept first: STAYS gives up the rest (it still holds two 13 px lines on phones)
	place(Asc.ConfirmStays, cx, staysY, cw, math.min(2 * lineH, by - 2 * small - lineH - staysY))
	-- the restart line under STAYS (owner answer PR #42 Q4), one line, clear of the buttons
	local restartY = staysY + Asc.ConfirmStays.Size.Y.Offset + small
	place(Asc.ConfirmRestart, cx, restartY, cw, math.max(0, math.min(lineH, by - small - restartY)))
	g.Role(Asc.ConfirmTitle, "Section")
	for _, line in { Asc.ConfirmResets, Asc.ConfirmStays, Asc.ConfirmRestart } do
		g.Role(line, "Body", true)
	end
	for _, b in { Asc.Yes, Asc.No } do
		g.Role(b, "Item")
	end
	for _, t in
		{
			Asc.RankLine,
			Asc.TitleLine,
			Asc.PointsLine,
			Asc.Resets,
			Asc.Stays,
			Asc.Status,
			Asc.ConfirmTitle,
			Asc.ConfirmResets,
			Asc.ConfirmStays,
			Asc.ConfirmRestart,
		}
	do
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.TextWrapped = true
	end
	for _, t in { Asc.Stays, Asc.ConfirmStays } do
		t.TextYAlignment = Enum.TextYAlignment.Top -- a short line sits under RESETS, not mid-box
	end
	-- 9.7 the PERKS page over the whole view: a header row (PERKS, points to spend, BACK), then one row per perk, one
	-- under another (name, info, cost, BUY); every line one 13 px line or more, nothing scrolls
	place(Asc.Perks, 0, 0, width, H)
	local kx = textX(Asc.Perks)
	local kw = width - kx - inner
	local headRow = math.max(headH, lineH)
	local backW = math.min(u(120), math.floor(kw / 4))
	local titleW = math.min(u(110), math.floor(kw / 4))
	place(Asc.PerksTitle, kx, small, titleW, headRow)
	place(Asc.PerkPoints, kx + titleW + gap, small, kw - titleW - backW - 2 * gap, headRow)
	place(Asc.Back, kx + kw - backW, small, backW, math.min(buttonH, headRow))
	g.Role(Asc.PerksTitle, "Section")
	g.Role(Asc.PerkPoints, "Body", true)
	g.Role(Asc.Back, "Item")
	local top = small + headRow + small
	local n = math.max(1, #Asc.PerkCards)
	local rowH = math.max(lineH, math.floor((H - small - top - (n - 1) * small) / n))
	for i, c in Asc.PerkCards do
		place(c.Card, kx, top + (i - 1) * (rowH + small), kw, rowH)
		local rx = textX(c.Card)
		local rw = kw - rx - inner
		local buyW, costW = math.min(u(120), math.floor(rw / 5)), math.min(u(80), math.floor(rw / 8))
		local bh = math.min(buttonH, rowH)
		local textW = rw - buyW - costW - 3 * gap
		local nameW = math.floor(textW * 0.42)
		local ly = math.floor((rowH - lineH) / 2)
		place(c.Name, rx, ly, nameW, lineH)
		place(c.Info, rx + nameW + gap, ly, textW - nameW, lineH)
		place(c.Cost, rx + textW + gap, ly, costW, lineH)
		place(c.Buy, rx + rw - buyW, math.floor((rowH - bh) / 2), buyW, bh)
		g.Role(c.Name, "Body", true) -- Body may shrink to 13 px to stay on its line (Item may not)
		g.Role(c.Info, "Body", true)
		g.Role(c.Cost, "Body", true)
		g.Role(c.Buy, "Item")
		for _, t in { c.Name, c.Info } do
			t.TextXAlignment = Enum.TextXAlignment.Left
			t.TextWrapped = true
		end
		c.Cost.TextXAlignment = Enum.TextXAlignment.Right
	end
	Asc.PerksTitle.TextXAlignment = Enum.TextXAlignment.Left
	Asc.PerkPoints.TextXAlignment = Enum.TextXAlignment.Left
	Asc.Show()
end

indexFrame(rebirth, HudIcons.Rebirth.Image, function(g)
	tabsRow(rebirth.Header.RebirthTabs, g)
	footerLine(rebirth, g, string.format("REBIRTH LEVEL %d", player:GetAttribute("RebirthLevel") or 0))
	-- Owner 2026-11-10: real margins, 16 px in from the content edges like Settings.
	local u = g.u
	local left, width = 56 + u(SPACE.Inset), g.W - 112 - 2 * u(SPACE.Inset)
	local gap, inner, pad = u(SPACE.Gap), u(SPACE.Inner), u(SPACE.Pad)
	local headH, lineH = u(TOKEN.Section + 4), u(TOKEN.Body + 4)
	local bottom = g.Top + g.Height
	for _, part in { rebirth.Warning, rebirth.Rewards, rebirth.Requirements, rebirth.RebirthButton.Parent } do
		part.ZIndex = 3
	end
	-- WARNING and its rule side by side.
	-- The title starts clear of the plate's vermilion tint bar (AnimeSkin.Plate's AnimePlate, the title's own colour):
	-- at x 0 the W's first stroke sat on the bar and read as cut (UI fix pass, lead 2026-12-08, proposed).
	local warnH, headW = 2 * lineH, u(150)
	local tintBar = rebirth.Warning:FindFirstChild("AnimePlate")
	local titleX = (tintBar and tintBar.Position.X.Offset + tintBar.Size.X.Offset or 0) + inner
	place(rebirth.Warning, left, g.Top, width, warnH)
	place(rebirth.WarningTitle, titleX, math.floor((warnH - headH) / 2), headW, headH)
	place(rebirth.WarningText, titleX + headW + gap, 0, width - titleX - headW - gap, warnH)
	-- REQUIREMENTS and its bar on the left of the bottom row, REBIRTH on the right: both inside the Index's content area,
	-- clear of the frame's stripe art.
	local buttonW, buttonH, barH = u(160), u(SPACE.Button), u(SPACE.ButtonSmall)
	local reqW, reqH = width - buttonW - gap, headH + inner + barH
	local reqTop = bottom - reqH
	place(rebirth.Requirements, left, reqTop, reqW, reqH)
	place(rebirth.RequirementsTitle, 0, 0, reqW, headH)
	place(rebirth.Bar.Parent, 0, headH + inner, reqW, barH)
	place(rebirth.BarText, 0, 0, reqW, barH)
	place(rebirth.RebirthButton.Parent, left + width - buttonW, bottom - buttonH, buttonW, buttonH)
	-- NEXT REBIRTH: three cards across, between the warning and the bottom row.
	local rewardsTop = g.Top + warnH + gap
	local cardH = math.max(0, reqTop - gap - rewardsTop - headH - inner)
	local cardW = math.floor((width - 2 * gap) / 3)
	local stepX, stepY, rewardsH = cardW + gap, 0, headH + inner + cardH
	local iconPad = inner
	-- Phones: the panel is short (a 102 px scroll list held 184 px; lead's iPhone run 2026-12-08), so nothing scrolls:
	-- under the warning, NEXT REBIRTH's three rewards are stacked one-line rows on the left; REQUIREMENTS and its bar
	-- on the right, the REBIRTH button under them (beside them where the panel is too short). A row holds 13 px text
	-- with 6 to spare (4.42).
	if g.Phone then
		local colW, small = math.floor((width - gap) / 2), math.floor(inner / 2)
		cardH = math.max(lineH, math.ceil((TEXT_FLOOR + 6) / baseScale(g.Frame)))
		cardW, stepX, stepY, iconPad = colW, 0, cardH + small, small
		rewardsH = headH + inner + 3 * cardH + 2 * small
		reqW, reqTop = width - colW - gap, rewardsTop
		buttonW = u(110)
		-- A panel too short to stack REQUIREMENTS over REBIRTH (a small scale: lead's ui_layout at 844 x 390 and
		-- 667 x 375) puts REBIRTH beside them instead, so the two never overlap at any scale.
		if reqH + gap + buttonH > bottom - rewardsTop then
			reqW = math.max(0, reqW - buttonW - gap)
		end
		place(rebirth.Requirements, left + colW + gap, reqTop, reqW, reqH)
		place(rebirth.RequirementsTitle, 0, 0, reqW, headH)
		place(rebirth.Bar.Parent, 0, headH + inner, reqW, barH)
		place(rebirth.BarText, 0, 0, reqW, barH)
		place(rebirth.RebirthButton.Parent, left + width - buttonW, bottom - buttonH, buttonW, buttonH)
		width = colW
	end
	local iconSize = math.max(0, cardH - 2 * iconPad)
	place(rebirth.Rewards, left, rewardsTop, width, rewardsH)
	place(rebirth.RewardsTitle, 0, 0, width, headH)
	for i, name in { "LuckReward", "SpeedReward", "PointReward" } do
		place(rebirth[name].Parent, (i - 1) * stepX, headH + inner + (i - 1) * stepY, cardW, cardH)
		local icon, caption = rebirth[name .. "Icon"], rebirth[name .. "Caption"]
		place(icon, pad, iconPad, iconSize, iconSize)
		local x = pad + iconSize + inner
		place(caption, x, 0, cardW - x - pad, cardH)
		caption.TextXAlignment = Enum.TextXAlignment.Left
		caption.TextWrapped = true
		g.Role(caption, "Body", true)
	end
	for _, heading in { rebirth.WarningTitle, rebirth.RewardsTitle, rebirth.RequirementsTitle } do
		heading.TextXAlignment = Enum.TextXAlignment.Left
		g.Role(heading, "Section") -- one heading colour, gold (UI audit G11)
	end
	rebirth.WarningText.TextXAlignment = Enum.TextXAlignment.Left
	rebirth.WarningText.TextWrapped = true
	rebirth.WarningText.TextTruncate = Enum.TextTruncate.None -- two lines, never cut
	g.Role(rebirth.WarningText, "Body", true)
	g.Role(rebirth.BarText, "Body", true)
	if rebirthCaption then
		g.Role(rebirthCaption, "Item")
	end
	Asc.Layout(g, 56 + u(SPACE.Inset), g.W - 112 - 2 * u(SPACE.Inset))
end)

indexFrame(stats, HudIcons.Rebirth.Image, function(g)
	tabsRow(stats.Header.RebirthTabs, g)
	local u, width = g.u, g.W - 112
	local gap, inner, pad = u(SPACE.Gap), u(SPACE.Inner), u(SPACE.Pad)
	place(stats.StatsHost, 56, g.Top, width, g.Height)
	stats.StatsHost.ZIndex = 3
	-- The free points line sits in the footer, where the Index counts its cards (UI audit G10).
	local pointsY, pointsH = floorBox(g.Frame, g.H - 60, 28)
	place(stats.Points, math.floor(g.W * 303 / 920), pointsY, math.floor(g.W * 312 / 920), pointsH)
	stats.Points.TextXAlignment = Enum.TextXAlignment.Center
	AnimeSkin.Text(stats.Points, math.max(TEXT_FLOOR, AnimeSkin.Px(TOKEN.Body))) -- scaled: px (see role)
	-- The four stat rows fill the content area exactly: whole rows, 12 px apart, nothing to scroll.
	local list = stats.StatsHost:FindFirstChild("Rows")
	list:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, gap)
	local padding = list:FindFirstChildOfClass("UIPadding")
	for _, side in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
		padding[side] = UDim.new()
	end
	-- Owner 2026-11-10: rows 12 apart on a padded plate: the art 12 in, the text column starts clear of it, the plate's
	-- slanted ends are kept clear (24), the + button 12 from the right. Name on its own line, the rule and the multi
	-- on the next, the accent bar last, each 4 apart.
	-- Row height from its text: the name at the Item size, the rule / multi line at the Body size, the accent bar, 8
	-- between, 8 of padding above and below. Four rows then share the content with what gap is left (at least 4).
	-- The four rows and three 12-unit gaps share the content height exactly, so none spills under the footer;
	-- the text lines scale with the row (TextScaled under their role's size).
	local rowGap = gap
	local rowH = math.floor((g.Height - rowGap * (#config.STATS - 1)) / #config.STATS)
	local rowPad, lineGap, barH = inner, u(4), u(6)
	local textH = rowH - 2 * rowPad - 2 * lineGap - barH
	-- Each text line holds 13 px on screen (4.42): where the content is too short for that (phones), the rows grow and
	-- the Rows list scrolls (its canvas follows its rows) instead of shrinking the text into its box.
	local lineMin = math.ceil((TEXT_FLOOR + 2) / baseScale(g.Frame))
	local nameH = math.max(math.floor(textH * 0.55), lineMin)
	local lineH = math.max(textH - math.floor(textH * 0.55), lineMin)
	rowH = math.max(rowH, 2 * rowPad + 2 * lineGap + barH + nameH + lineH)
	list:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, rowGap)
	pad = rowPad -- the row's own padding, 8, in place of the card token
	local slant = u(24)
	local artSize = rowH - 2 * pad
	local plusSize = math.min(u(SPACE.Button), rowH - 2 * inner)
	local x = slant + artSize + pad
	local areaW = width - x - slant - plusSize - pad
	local descW = math.floor(areaW * 0.5)
	for _, row in pairs(rows) do
		local frame = row.Frame
		frame.Size = UDim2.new(1, 0, 0, rowH)
		place(frame.Art, slant, pad, artSize, artSize)
		row.Plus.AnchorPoint = Vector2.zero
		row.Plus.Position = UDim2.new(1, -(plusSize + slant), 0, math.floor((rowH - plusSize) / 2))
		row.Plus.Size = UDim2.fromOffset(plusSize, plusSize)
		place(frame.StatName, x, pad, areaW, nameH)
		place(frame.Description, x, pad + nameH + lineGap, descW, lineH)
		place(row.Value, x + descW, pad + nameH + lineGap, areaW - descW, lineH)
		place(frame.Accent, x, pad + nameH + lineGap + lineH + lineGap, areaW, barH)
		frame.StatName.TextXAlignment = Enum.TextXAlignment.Left
		frame.Description.TextXAlignment = Enum.TextXAlignment.Left
		row.Value.TextXAlignment = Enum.TextXAlignment.Right
		g.Role(frame.StatName, "Item")
		g.Role(frame.Description, "Caption")
		g.Role(row.Value, "Body") -- the multi in the card's heavy font (owner 2026-11-10), one step under the name
		row.Value.FontFace = AnimeSkin.Font
	end
end)

indexFrame(settings, HudIcons.Settings.Image, function(g)
	tabsRow(categoryTabs, g)
	-- Owner 2026-11-10: smaller text and real margins: rows 16 px in from the content edges, 12 px apart.
	local u = g.u
	local left, width = 56 + u(SPACE.Inset), g.W - 112 - 2 * u(SPACE.Inset)
	local category = settings.Gui:GetAttribute("Category") or "Settings" -- fit() sets the rows Visible again
	local showSettings = category ~= "Profile"
	local gap = u(SPACE.Gap)
	settingsTabLit(category == "Settings")
	audioTabLit(category == "Audio")
	profileTabLit(category == "Profile")
	profileHost.Visible = not showSettings
	-- Both row tabs share one row height (the longer list's), so a row looks the same on either tab.
	local most = math.max(#SETTINGS_KEYS, #AUDIO_KEYS)
	local rowH = math.floor((g.Height - (most - 1) * gap) / most)
	local toggleH = math.min(u(SPACE.ButtonSmall), rowH - u(SPACE.Inner))
	local toggleW = 2 * toggleH
	local slant = math.floor(rowH / 2) + u(SPACE.Inner)
	for name, keys in CATEGORY_KEYS do
		for i, key in keys do
			local wrapper = settings[key .. "Row"].Parent
			place(wrapper, left, g.Top + (i - 1) * (rowH + gap), width, rowH)
			wrapper.ZIndex = 3
			wrapper.Visible = category == name
			local nameLabel = settings[key .. "Name"]
			local slider, pill = audioSliders[key], key == "RollSounds"
			-- a slider takes 55 % of the row (track + "100 %"), the pill two switch widths, a switch one
			local controlW = slider and math.floor(width * 0.55) or pill and 2 * toggleW + u(SPACE.Inner) or toggleW
			place(nameLabel, slant, 0, width - 2 * slant - controlW - u(SPACE.Inner), rowH)
			nameLabel.TextXAlignment = Enum.TextXAlignment.Left
			g.Role(nameLabel, "Body") -- 16 px, down from the Item size
			local controlX, controlY = width - slant - controlW, math.floor((rowH - toggleH) / 2)
			if slider then
				local valueW = math.max(u(56), math.ceil((TEXT_FLOOR + 2) * 3.2 / baseScale(g.Frame)))
				local trackH = math.max(6, math.floor(toggleH * 0.45))
				place(slider.Holder, controlX, controlY, controlW, toggleH)
				place(slider.Track, 0, math.floor((toggleH - trackH) / 2), controlW - valueW - u(SPACE.Inner), trackH)
				slider.Fill.Position = UDim2.new()
				slider.Knob.Size = UDim2.fromOffset(toggleH, toggleH)
				place(slider.Value, controlW - valueW, 0, valueW, toggleH)
				g.Role(slider.Value, "Body")
			elseif pill then
				local holder = settings.RollSoundsRow.RollSoundsPill
				place(holder, controlX, controlY, controlW, toggleH)
				holder:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, u(SPACE.Inner))
				for _, button in rollPills do
					button.Size = UDim2.fromOffset(toggleW, toggleH)
					g.Role(button, "Caption", true)
				end
			else
				local toggle = settings[key .. "Toggle"]
				place(toggle.Parent, controlX, controlY, toggleW, toggleH)
				local knob = toggle:FindFirstChild("Knob")
				local caption = knob and knob:FindFirstChildWhichIsA("TextLabel")
				if caption then
					g.Role(caption, "Caption", true) -- fits "OFF" inside the knob
				end
			end
		end
	end
	footerLine(settings, g, settingsFooterText(category))
	-- PLAYER PROFILE (4.46 settings_profile frame): the cards in two columns (seven since ASCENSION, ASCENSION_SPEC
	-- 9.5: four rows), 12 px apart; each the name over its value.
	place(profileHost, left, g.Top, width, g.Height)
	local gap2, pad = u(SPACE.Gap), u(SPACE.Pad)
	local cardW = math.floor((width - gap2) / 2)
	local gridRows = math.ceil(#profileRows / 2)
	local cardH = math.floor((g.Height - (gridRows - 1) * gap2) / gridRows)
	local textX = pad + u(SPACE.Inner) -- clear of the card's vermilion bar
	local textW = cardW - textX - pad
	-- 13 px on screen for the name and the value (4.42): short content (phones) grows the cards and the profile scrolls
	local lineMin = math.ceil((TEXT_FLOOR + 2) / baseScale(g.Frame))
	local nameH = math.max(math.floor((cardH - 2 * pad) * 0.4), lineMin)
	cardH = math.max(cardH, 2 * pad + nameH + lineMin)
	for row, labels in profileLabels do
		local i = row.LayoutOrder - 1
		place(row, i % 2 * (cardW + gap2), math.floor(i / 2) * (cardH + gap2), cardW, cardH)
		place(labels[1], textX, pad, textW, nameH)
		place(labels[2], textX, pad + nameH, textW, cardH - 2 * pad - nameH)
		g.Role(labels[1], "Item")
		g.Role(labels[2], "Section")
	end
end)

-- The Auto toggle lives in HudChrome/AutoSlot/Auto now. RacerHud/Race stays as the invisible layout anchor PanelBand and
-- the Toast read; the generated fit() sets Visible back to true on every resize.
local raceAnchor = hud.Race.Parent
raceAnchor:GetPropertyChangedSignal("Visible"):Connect(function()
	raceAnchor.Visible = false
end)
raceAnchor.Visible = false

task.spawn(function()
	playerGui:WaitForChild("RollToast")
	local showcase = playerGui:WaitForChild("RollShowcase")
	local function refreshShowcase()
		-- The full-screen Upgrades tree hides the HUD too (it shows its own Balance).
		hud.Gui.Enabled = not showcase.Enabled and not PanelSwitch.IsOpen("Upgrades")
	end
	showcase:GetPropertyChangedSignal("Enabled"):Connect(refreshShowcase)
	PanelSwitch.OnChange(refreshShowcase)
	refreshShowcase()
end)

local turboTween
local turboPopUntil = 0
-- Rolls done towards the next turbo roll and how many it takes: the server's TurboCount / TurboEvery (upgrade tree),
-- or the every-10th-roll rule from Rolls before those attributes arrive.
local function turboState()
	local count, every = player:GetAttribute("TurboCount"), player:GetAttribute("TurboEvery")
	if type(count) == "number" and type(every) == "number" and every >= 1 then
		return math.clamp(count, 0, every - 1), every
	end
	return config.TurboProgress(player:GetAttribute("Rolls") or 0), config.TURBO_EVERY
end
local function refreshTurbo()
	local progress, every = turboState()
	if os.clock() >= turboPopUntil then
		hud.TurboLabel.Text = string.format("TURBO LUCK %d/%d", progress, every)
	end
	if turboTween then
		turboTween:Cancel()
	end
	-- A turbo roll's label holds the bar full, so it never celebrates over an empty fill.
	local size = os.clock() < turboPopUntil and UDim2.fromScale(1, 1) or UDim2.fromScale(progress / every, 1)
	turboTween = UiMotion.Create(hud.TurboFill, TweenInfo.new(0.2), { Size = size })
	local tweenRef = turboTween
	tweenRef:Play()
	-- Keep the authoritative endpoint exact for HUD checks and for a turbo reset;
	-- the tween still provides the visible transition between updates.
	task.delay(0.25, function()
		if turboTween == tweenRef then
			hud.TurboFill.Size = size
		end
	end)
end
player:GetAttributeChangedSignal("Rolls"):Connect(refreshTurbo)
player:GetAttributeChangedSignal("TurboCount"):Connect(refreshTurbo)
player:GetAttributeChangedSignal("TurboEvery"):Connect(refreshTurbo)
refreshTurbo()
remotes.RollResult.OnClientEvent:Connect(function(_, _, turbo)
	if type(turbo) == "number" and turbo > 1 then
		turboPopUntil = os.clock() + 1.2
		hud.TurboLabel.Text = "TURBO x" .. tostring(turbo) .. "!"
		refreshTurbo()
		-- On the label, which spans the bar: the cue's Pop must not change the fill's measured width.
		UiFeedback.Play("Turbo", hud.TurboLabel, { Bar = hud.TurboFill, Goal = UDim2.fromScale(1, 1) })
		task.delay(1.2, function()
			if os.clock() >= turboPopUntil then
				turboPopUntil = 0
				refreshTurbo()
			end
		end)
	end
end)

-- Levels removed (owner 2026-11-01, design doc 4.14). shortcut: the bar is hidden, not deleted, because HudChrome
-- places the Items / Upgrade pair from its position; delete it with a HUD layout pass.
hud.Level.Visible = false

local shownMoney = money.Value
local shownGems = player:GetAttribute("Gems") or 0
local function readable(value, isMoney)
	return isMoney and format.MoneyText(value) or format.SpeedText(value)
end
-- The Racer panels open in the band between the Race button and the TURBO LUCK bar, centred, clear of the
-- HudChrome icon grid on the left (and the same margin on the right). The generated fit sizes them;
-- here their UIScale shrinks below the generated k only when the band is too small (owner decision 2026-10-08;
-- the compact roll hides while a panel is open). All these ScreenGuis ignore the top-bar inset.
-- Returns true once it has fitted them.
local function fitPanels()
	local camera = workspace.CurrentCamera
	if not camera or camera.ViewportSize.X <= 1 then
		return false
	end
	local viewport = camera.ViewportSize
	-- docs/HUD_LAYOUT_SPEC.md section 6: below Race, above TURBO LUCK and Money, between the icon grid and Shop.
	local side, top, right, bottom = PanelBand.Rect()
	if not side then
		return false
	end
	local width, height = right - side, bottom - top
	local k = if viewport.Y <= 500
		then math.clamp(viewport.Y / 390, 0.85, 1.15)
		else math.clamp(viewport.Y / 720, 0.6, 1.4)
	for _, refs in pairs(racerPanels) do
		local frame = refs.Panel.Parent
		local scale = frame:FindFirstChildOfClass("UIScale")
		local base = frame.Size
		if scale and base.X.Offset > 0 and base.Y.Offset > 0 then
			local motion = frame:FindFirstChild("MotionK") -- PanelSwitch's open / close scale
			local fitted = math.max(0.3, math.min(k, width / base.X.Offset, height / base.Y.Offset))
			scale.Scale = fitted * (motion and motion.Value or 1)
			-- The resting scale, for the px tokens of the Index-frame layout (indexFrame); 0.01 steps, no per-frame churn.
			local rounded = math.floor(fitted * 100 + 0.5) / 100
			if frame:GetAttribute("BaseScale") ~= rounded then
				frame:SetAttribute("BaseScale", rounded)
			end
			frame.AnchorPoint = Vector2.new(0.5, 0.5)
			frame.Position = UDim2.fromOffset((side + right) / 2, top + height / 2)
		end
	end
	return true
end
-- Fit runs while a panel is open (its open / close motion and the band move with it), for one frame after the last one
-- closes, and once after a viewport change; closed panels need no per-frame layout.
local fitDirty, fitWasShown = true, false
local function panelShown()
	for _, refs in pairs(racerPanels) do
		if refs.Panel.Parent.Visible then
			return true
		end
	end
	return false
end
local function watchViewport()
	local camera = workspace.CurrentCamera
	fitDirty = true
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			fitDirty = true
		end)
	end
end
watchViewport()
workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchViewport)
local function fitIfNeeded()
	local shown = panelShown()
	if shown or fitWasShown or fitDirty then
		if fitPanels() then
			fitDirty = false
		end
	end
	fitWasShown = shown
end

-- The numbers count up towards the server's values (HudFormat.Approach) and pop when they grow (section 9, 10).
-- Texts are written only when they change; the gems plate follows MoneyValue's layout when that changes.
local function setText(textLabel, text)
	if textLabel.Text ~= text then
		textLabel.Text = text
	end
end
local function refreshReadouts(dt)
	shownMoney = format.Approach(shownMoney, money.Value, dt)
	setText(hud.MoneyValue, readable(shownMoney, true))
	shownGems = format.Approach(shownGems, player:GetAttribute("Gems") or 0, dt)
	setText(gemsValue, format.Short(shownGems))
end
placeGems()
hud.MoneyValue:GetPropertyChangedSignal("Position"):Connect(placeGems)
hud.MoneyValue:GetPropertyChangedSignal("Size"):Connect(placeGems)
-- MoneyBig's threshold (placeholders): a gain of at least this share of the new balance, and at least this much.
local MONEY_BIG_SHARE, MONEY_BIG_MIN = 0.05, 1000
local moneyBigOwed = false -- a big gain that landed during a roll: its coins wait for the roll to end
local rollPhase = UiFeedback.RollPhase
local function playMoneyBig()
	UiFeedback.Play(
		"MoneyBig",
		hud.MoneyValue,
		{ Origin = workspace.CurrentCamera.ViewportSize / 2, Target = hud.MoneyValue }
	)
end
task.spawn(function()
	playerGui:WaitForChild("RollToast"):WaitForChild("Toast"):GetAttributeChangedSignal("Phase"):Connect(function()
		if moneyBigOwed and rollPhase() == "Idle" then
			moneyBigOwed = false
			playMoneyBig()
		end
	end)
end)
-- Right of the Money text, level with its foot: rising from its top-left it ran over the left button column.
local function floatAtMoney(text)
	local value = hud.MoneyValue
	UiMotion.Float(
		value.Parent,
		text,
		palette.Money,
		UDim2.fromOffset(
			value.Position.X.Offset + value.TextBounds.X + 10,
			value.Position.Y.Offset + value.Size.Y.Offset
		)
	)
end
-- Owner 2026-11-10 (design doc 4.40): a checkpoint payout floats "Cashed out +$X", the server's amount, by Money while
-- it counts up, in place of that gain's plain "+$X".
local CASH_OUT_COVER = 0.5 -- s: a gain this close to a cash-out notice is that payout (either may replicate first)
local lastCashOut = -math.huge
-- docs/AUDIO_SPEC.md 4.3: the cash-out coin ladder's tier (RaceCashOut_1..5) from the payout the server sent, as a
-- share of the Money shown (old or new: either may replicate first; placeholder steps 1 %, 5 %, 15 %, 40 %)
local CASH_OUT_TIERS = { 0.01, 0.05, 0.15, 0.4 }
local function cashOutTier(amount)
	local share = amount / math.max(1, money.Value)
	local tier = 1
	for i, step in CASH_OUT_TIERS do
		if share >= step then
			tier = i + 1
		end
	end
	return tier
end
remotes:WaitForChild("RunEvent").OnClientEvent:Connect(function(ev)
	if type(ev) == "table" and ev.Kind == "CashOut" and type(ev.Amount) == "number" and ev.Amount > 0 then
		lastCashOut = os.clock()
		floatAtMoney("Cashed out +" .. format.MoneyText(ev.Amount))
		UiFeedback.Play("RaceCashOut", nil, { Tier = cashOutTier(ev.Amount) })
	end
end)
local lastMoney = money.Value
money.Changed:Connect(function(value)
	if value > lastMoney then
		local gain = value - lastMoney
		-- shortcut: another gain inside the cover window of a cash-out also skips its "+$X"; fine for a 1 s float.
		task.delay(0.2, function()
			if os.clock() - lastCashOut > CASH_OUT_COVER then
				floatAtMoney("+" .. format.MoneyText(gain))
			end
		end)
		if value - lastMoney < math.max(MONEY_BIG_MIN, value * MONEY_BIG_SHARE) then
			UiFeedback.Play("MoneySmall")
		elseif rollPhase() == "Idle" then
			playMoneyBig()
		else
			moneyBigOwed = true
		end
		UiMotion.Pop(hud.MoneyValue)
	end
	lastMoney = value
end)

RunService.Heartbeat:Connect(function(dt)
	fitIfNeeded()
	refreshReadouts(dt)
	local wrapper = hud.Turbo.Parent
	local position = wrapper.Position
	wrapper.Position = UDim2.new(0.5, 0, position.Y.Scale, position.Y.Offset)
end)
-- SOUND (design doc 4.58: now saved, AudioSettings.Muted; it still silences everything through Client/SoundMute, which
-- Client/AudioSettingsClient drives from AudioSettings.Changed: SoundGroups, no whole-game hook; lead 2026-11-30, PERF-08)
settings.SoundToggle.Activated:Connect(function()
	local muted = not AudioSettings.Get().Muted
	AudioSettings.Update("Muted", muted)
	UiFeedback.Play("Toggle", nil, { Off = muted }) -- UiToggleOff when SOUND goes off
end)
AudioSettings.Changed:Connect(function(current)
	switch(settings.SoundToggle, not current.Muted)
	showAudio(current)
end)
showAudio(AudioSettings.Get())
settings.EffectsToggle.Activated:Connect(function()
	local reduced = player:GetAttribute("ReduceEffects") ~= true
	player:SetAttribute("ReduceEffects", reduced)
	switch(settings.EffectsToggle, reduced)
	UiFeedback.Play("Toggle", nil, { Off = not reduced }) -- the switch's on state is REDUCED EFFECTS on
end)
-- Low-end default (owner 2026-11-20, design doc 4.20): with no choice yet this session (nothing is saved), REDUCED EFFECTS
-- starts on at a low graphics level (1-3) or on a small touch-only screen. The toggle still flips it.
if player:GetAttribute("ReduceEffects") == nil then
	local level = UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value -- 0 = Automatic
	local view = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1920, 1080)
	local touchOnly = UserInputService.TouchEnabled
		and not UserInputService.KeyboardEnabled
		and not UserInputService.MouseEnabled
	player:SetAttribute("ReduceEffects", (level >= 1 and level <= 3) or (touchOnly and math.min(view.X, view.Y) <= 500))
end
switch(settings.EffectsToggle, player:GetAttribute("ReduceEffects") == true)
switch(settings.SoundToggle, not AudioSettings.Get().Muted)

-- Non-interactive numeric labels must not overflow as saves grow.
for _, object in ipairs({ hud.MoneyValue, gemsValue, index.IndexProgress }) do
	object.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = 14
	limit.MaxTextSize = object.TextSize
	limit.Parent = object
end

for _, root in ipairs({ hud.Gui, settings.Gui }) do
	for _, object in ipairs(root:GetDescendants()) do
		-- A label that already has a size limit (art tab captions, styled in indexFrame) keeps that one.
		if
			object:IsA("TextLabel")
			and object.Parent:IsA("TextButton")
			and not object:FindFirstChildOfClass("UITextSizeConstraint")
		then
			object.TextScaled = true
			local limit = Instance.new("UITextSizeConstraint")
			limit.MinTextSize = 14
			limit.MaxTextSize = object.TextSize
			limit.Parent = object
		end
	end
end
hud.Turbo.ClipsDescendants = true
hud.TurboFill.ZIndex = 2
hud.TurboLabel.ZIndex = 5
-- Design doc 4.46 "Neon dojo trim" (owner 2026-12-08): Ui/RacerHud bakes the old track and fill colours, so they are
-- recoloured here from UiTheme.Trim: lacquer track, gold rim, glow, gold to vermilion fill (Client/NeonTrim).
require(client.NeonTrim).Turbo(hud.Turbo, hud.TurboFill)

playerGui:SetAttribute("RacerUiReady", true)

return true
