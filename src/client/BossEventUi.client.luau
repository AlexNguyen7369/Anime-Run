--!nonstrict
-- Boss event UI (design doc 4.37, docs/BOSS_EVENT_SPEC.md Flow and Team HUD). Contract: Client/UiTest/UiBossEvent. Display only:
-- it follows the server's attributes (ReplicatedStorage BossEvent*, player BossEvent, BossStatus, BossTeamDamage and BossWaitEndsAt) and asks through
-- Remotes.BossEventTeleport, BossEventSetTeam and BossEventLeave. Every part is built once and only hidden.
-- BossButton only opens the BossesPanel popup (BOSS_EVENT_SPEC "Paid spawn" and "Bosses cards", contract: Client/UiTest/UiBossPaid).
-- In an event the live card's Go teleports; BossAction is the paid spawn through Remotes.BossBuy and BossUseCredit, greyed during
-- an event; the server judges every press.
-- Sounds (docs/AUDIO_SPEC.md 4.4): a refused press plays Denied (sound only: the shake is this file's own), the fight's warning
-- ToastHigh, the invite BossInvite (Client/WorldAudio; the Pop is this file's own).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
-- Unlocks read the highest rebirth ever reached (design doc 4.52, docs/ASCENSION_SPEC.md section 6), never the current level
local RebirthConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("RebirthConfig"))
local function rebirthBest()
	return RebirthConfig.Best(player:GetAttribute("RebirthBest"), player:GetAttribute("RebirthLevel"))
end
local playerGui = player:WaitForChild("PlayerGui")
local shared = ReplicatedStorage:WaitForChild("Shared")
local BossCatalog = require(shared:WaitForChild("BossCatalog"))
local BossKingArt = require(shared:WaitForChild("BossKingArt"))
local BossMageArt = require(shared:WaitForChild("BossMageArt"))
local Cfg = require(shared:WaitForChild("BossEventConfig"))
local GachaConfig = require(shared:WaitForChild("GachaConfig"))
local RelicConfig = require(shared:WaitForChild("RelicConfig"))
local CharacterCatalog = require(shared:WaitForChild("CharacterCatalog"))
local CharacterHeads = require(shared:WaitForChild("CharacterHeads"))
local CharacterPortraits = require(shared:WaitForChild("CharacterPortraits"))
local HudFormat = require(shared:WaitForChild("HudFormat"))
local Monetization = require(shared:WaitForChild("MonetizationConfig"))
local SidekickArt = require(shared:WaitForChild("SidekickArt"))
local SidekickConfig = require(shared:WaitForChild("SidekickConfig"))
local StaminaConfig = require(shared:WaitForChild("StaminaConfig"))
local BossHudFit = require(shared:WaitForChild("BossHudFit")) -- the Team HUD's cells and plate at the 13 px floor
local UiTheme = require(shared:WaitForChild("UiTheme"))
local Palette = UiTheme.Palette
local HEAVY = Font.new("rbxasset://fonts/families/FredokaOne.json", Enum.FontWeight.Heavy) -- as RollToast's BOLD: heavy, in the game's family
local PanelBand = require(script.Parent:WaitForChild("PanelBand"))
local PanelFrame = require(script.Parent:WaitForChild("PanelFrame"))
local AnimeSkin = require(script.Parent:WaitForChild("AnimeSkin"))
local DojoHandscroll = require(script.Parent:WaitForChild("DojoHandscroll"))
local D = AnimeSkin.Dojo
local WOOD = UiTheme.Scroll.Skins.Parchment -- RodTop / RodBottom: the handscroll rollers' wood
local Icons = require(script.Parent:WaitForChild("RollToast"):WaitForChild("Ui"):WaitForChild("HudIcons"))
local PanelSwitch = require(script.Parent:WaitForChild("PanelSwitch"))
local SidekickView = require(script.Parent:WaitForChild("SidekickView"))
local UiFeedback = require(script.Parent:WaitForChild("UiFeedback"))
local UiMotion = require(script.Parent:WaitForChild("UiMotion"))
local WorldAudio = require(script.Parent:WaitForChild("WorldAudio"))

-- The boss's own texts and portrait (warning, invite, bar title, Bosses line, versus card) are BossCatalog.Current()'s, read at
-- use time and again when ReplicatedStorage's BossEventBoss changes; nil is Big Raga (design doc 4.37 "Second boss").
local NOTE_TEXT = "Only characters with Sidekicks can be equipped for bosses" -- BOSS_EVENT_SPEC
-- Placeholders.
local WARNING_SECONDS = 6
local FORTIFIED_SECONDS = 4 -- proposed: the Fortified notice's time on screen
local FLASH_PERIOD = 0.3 -- s one way: under 2 flashes a second
local WARNING_BRIGHT = Color3.fromRGB(235, 20, 30)
local WARNING_MAX_HEIGHT = 0.18 -- of the screen; it also ends above the middle, short of Big Raga's body
-- Design doc 4.40 "Market pill and Bosses button" (owner 2026-11-11): the column buttons' exact cell, icon and label
-- (Client/HudChrome CELL, ICON, label TextSize and outline), x BOSS_PHONE_SCALE on a phone as HudChrome's UIScale.
local BOSS_CELL = Vector2.new(84, 94)
local BOSS_ICON = 72
local BOSS_LABEL_SIZE = 19
local BOSS_OUTLINE = 2.5
local BOSS_PHONE_SCALE = 0.68
local BOSS_PHONE_MAX_HEIGHT = 500 -- HudChrome's phone: viewport height at most this
-- HudChrome Grid: x and centre offset per variant, and the gap between its cells.
local GRID_X = { Desktop = 14, Phone = 8 }
local GRID_MID = { Desktop = -24, Phone = -20 }
local GRID_GAP = 8
local BOSS_BUTTON_GAP = 8 -- px right of the left column (proposed)
local TEAM_KEY = Enum.KeyCode.T -- the Team button's key letter (proposed, owner 2026-11-12)
local PULSE_SCALE = 1.08
local PULSE_PERIOD = 0.6
local GLOW_THICK = 5
local PROMPT_SECONDS = 3
local LOCKED_TEXT = "Get a Sidekick and equip it to teleport"
local RESTRICTED_TEXT = "Paid spawns are not available on your account"
local CLOSED_TEXT = "Teleporting closed"
-- Popup widths in px at most: the old widths at 920 units wide, stretched to the frame's width (design doc 4.42) so the
-- heights stay as before; k follows from the size.
local WIDE = AnimeSkin.Units.W / 920
local INVITE_WIDTH, HUD_WIDTH, BOSSES_WIDTH = 560 * WIDE, 820 * WIDE, 700 * WIDE
local TITLE_STAGE_2 = "Fully Adapted Raga"
local TITLE_STAGE_2_COLOR = Color3.fromRGB(235, 20, 30) -- owner 2026-11-06: bold red; HEAVY is already the title's font
local CASCADE_GAP = 0.25 -- s between the drop list's rows, placeholder
local TEAM_WARNING_TEXT = "Select a character first"
local TEAM_WARNING_SECONDS = 1 -- placeholder
local EDIT_TEAM_SIZE = Vector2.new(120, 34) -- px
local EDIT_TEAM_GAP = 64 -- px above the Team row: clear of its enlarged active circle and its marker
local RESEND_GAP = 0.3 -- s between team sends: the server refuses a request inside its 0.25 s cooldown
local PHONE_MAX_HEIGHT = 500 -- the HUD's phone rule
local PHONE_TOP = 56 -- px: under the top row. On a phone the band's top is too low, and the roll it clears is hidden or below
local BAR_LOW_TOP = 58 -- px: under the top row and Roblox's reserved top-left (x 0..360, y 0..58)
local BAR_HIGH_TOP = 10 -- px: where the bar fits between those two
local RESERVED_RIGHT = 360
local EXHAUSTED_TEXT = "Exhausted, reviving"
-- px at full scale. 360 wide stays left of the drop list on 1920 x 907.
local EXHAUSTED_WIDTH, EXHAUSTED_MESSAGE, EXHAUSTED_COUNT, EXHAUSTED_LOADING = 360, 36, 48, 14
local DIM_TRANSPARENCY = 0.65 -- "slightly dims" (BOSS_EVENT_SPEC "Exhaustion view")
local STATUS_GAP = 4 -- px under the bar
local STATUS_HEIGHT, STATUS_HEIGHT_PHONE = 40, 22
local STATUS_SECONDS, STATUS_SECONDS_PHONE = 20, 12
local BAR_WIDTH = 0.62 -- of the screen
local BAR_SIDE_CLEAR = 78 -- px each side, for the LeaveButton (right edge -8, 62 wide) and its gap
local TOP_FULL_HEIGHT = 900 -- px: a shorter screen scales the bar and the drop list down
local TOP_MIN_SCALE = 0.4
local TITLE_HEIGHT, TRACK_HEIGHT = 40, 60 -- px at full scale
local DROP_WIDTH, DROP_WIDTH_MIN = 400, 190
local DROP_HEADING, DROP_HEADING_MIN = 32, 14
local DROP_ROW, DROP_ROW_MIN = 26, 13
-- The icon is a plain in-house shape, a text glyph or a drawn wheel, or the boss's drawn status art (Image). No digit in these
-- texts: the countdown is the number.
local STATUS_LOOKS = {
	{ Id = "Shouted", Glyph = "!", Color = Palette.Danger },
	{ Id = "Adapted", Color = Palette.Gold }, -- the wheel turn that starts it
	{ Id = "Vulnerable", Glyph = "V", Color = Palette.MoneyDeep }, -- no end time: it goes with its row
	{ Id = "Crushed", Image = BossMageArt.StatusCrushed, Color = Palette.Danger }, -- the Elf Mage's golem slam
	-- The Golden King's Shield Gates, on him (BOSS_EVENT_SPEC "The Golden King"): no seconds, it ends at his next move
	{ Id = "Fortified", Image = BossKingArt.StatusFortified, Color = Palette.Gold },
}

local function make(class, name, parent, props)
	local object = Instance.new(class)
	object.Name = name
	for key, value in props do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local function label(name, parent, props, maxSize)
	props.BackgroundTransparency = 1
	if not props.FontFace then
		props.Font = UiTheme.Font
	end
	props.TextColor3 = props.TextColor3 or Palette.White
	props.TextScaled = true
	local text = make("TextLabel", name, parent, props)
	make("UITextSizeConstraint", "Max", text, { MaxTextSize = maxSize })
	UiTheme.Stroke(text, 2)
	return text
end

-- Fixed text size, no size constraint: the LeaveButton is one of ui_layout's solved elements at every viewport.
-- tone: an AnimeSkin.Button tone (design doc 4.42).
local function button(name, parent, text, tone, props)
	props.Text = text
	props.Font = UiTheme.Font
	props.TextSize = props.TextSize or 20
	props.TextColor3 = Palette.White
	props.AutoButtonColor = false
	props.BorderSizePixel = 0
	local object = make("TextButton", name, parent, props)
	UiTheme.Corner(object, "M")
	UiTheme.Stroke(object, 3, UiTheme.Outline, true)
	AnimeSkin.Button(object, tone)
	return object
end

-- The Index frame (design doc 4.42, Client/AnimeSkin.IndexFrame): chrome, overhanging logo, ALL CAPS title, art close,
-- content in the frame's units. The Boss icon is the logo (design doc 4.40). The countdown (Section,
-- gold) sits on a plate at the right of the tabs row. withClose adds Header/CloseButton; the Invite has none (Decline is
-- its way out). scroll = false: a paper slip, no handscroll (design doc 4.46). Returns the frame's g too: each popup lays
-- its content out in g.OnLayout.
local LOGO = Icons.Boss.Image
local COUNTDOWN_WIDTH = 160 -- units, "m:ss" at the Section size with the plate's 24 clear at each end
local function panel(name, title, withClose, scroll)
	local frame = make("Frame", name, nil, { Visible = false, Active = true, AnchorPoint = Vector2.new(0.5, 0.5) })
	UiTheme.Body(frame)
	local header = make("Frame", "Header", frame, { BackgroundTransparency = 1, BorderSizePixel = 0 })
	local titleLabel = make("TextLabel", "Title", header, { Text = title })
	local plate = make("Frame", "CountdownPlate", header, { BackgroundTransparency = 1, Visible = false, ZIndex = 9 })
	AnimeSkin.Plate(plate)
	local countdown = make("TextLabel", "Countdown", header, {
		BackgroundTransparency = 1,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 10,
	})
	countdown:GetPropertyChangedSignal("Text"):Connect(function()
		plate.Visible = countdown.Text ~= ""
	end)
	local logo = make("ImageLabel", "Logo", header, { Image = LOGO })
	local close = withClose and button("CloseButton", header, "X", "Danger", {}) or nil
	local g = AnimeSkin.IndexFrame(
		frame,
		{ Header = header, Title = titleLabel, Icon = logo, Logo = LOGO, Close = close, Scroll = scroll }
	)
	g.OnLayout(function()
		local x, y = g.W - 56 - COUNTDOWN_WIDTH, g.Content.TabsY
		g.Place(plate, x, y, COUNTDOWN_WIDTH, AnimeSkin.Units.TabH)
		g.Place(countdown, x + 24, y, COUNTDOWN_WIDTH - 48, AnimeSkin.Units.TabH)
		g.Role(countdown, "Section")
	end)
	return frame, header, countdown, close, g
end

-- A popup's px size: at most `width`, the frame's aspect, its chrome (40 units past each side, 70 above, 30 below)
-- inside the rect; the frame is centred on the rect.
local function fitPopup(frame, width, left, top, right, bottom)
	local U = AnimeSkin.Units
	local small = AnimeSkin.Compact()
	local wPx, hPx =
		BossHudFit.Popup(width, left, top, right, bottom, small and U.PhoneW or U.W, small and U.PhoneH or U.H)
	frame.Position = UDim2.fromOffset((left + right) / 2, (top + bottom) / 2)
	frame.Size = UDim2.fromOffset(wPx, hPx)
end

local root = make("ScreenGui", "RacerBossEvent", playerGui, {
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 13, -- above the panels and DuelUi (a duel keeps its invite), below the roll view (14)
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
-- Design doc 4.42 (owner 2026-11-12): only the second column (Bosses, Team) goes under panels, so it has its own gui,
-- under every panel's (DisplayOrder 2 and up) and above the world dim (0).
local secondColumn = make("ScreenGui", "RacerSecondColumn", playerGui, {
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 1,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})

-- Invite ------------------------------------------------------------------------------------------------------------------
local invite, inviteHeader, inviteCountdown, _, inviteFrame =
	panel("Invite", BossCatalog.Current().InviteTitle, nil, false)
invite.Parent = root
-- Design doc 4.46 bossinvite frame: a lacquer plate with a gold rim (no handscroll), the title in cream on a red brush band
-- at its top left, the countdown in gold on a dark plate, the hint in cream.
D.Lacquer(invite)
D.Rim(invite, D.Colors.GoldSoft, 3)
local inviteTitle = inviteHeader:FindFirstChild("Title")
local inviteBand = make("Frame", "Band", inviteHeader, { ZIndex = 9, Active = false })
D.Fill(inviteBand, D.Colors.Brush)
D.Corner(inviteBand, 14)
inviteTitle:SetAttribute("DojoTextColor", D.Colors.Cream)
inviteCountdown:SetAttribute("DojoTextColor", D.Colors.Gold)
D.Lacquer(inviteHeader:FindFirstChild("CountdownPlate"))
local inviteRule = invite:FindFirstChild("HeaderRule")
if inviteRule then
	inviteRule.Visible = false
end
local inviteHint = label("Hint", invite, {
	Text = "",
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
}, 22)
local teleport = button("TeleportButton", invite, "Teleport", "Go", {})
local decline = button("DeclineButton", invite, "Decline", "Idle", {})
inviteTitle:GetPropertyChangedSignal("TextBounds"):Connect(inviteFrame.Relayout)
-- The hint (Body) on top, Teleport and Decline side by side on the content's last row, 12 apart.
inviteFrame.OnLayout(function(g)
	local c, U = g.Content, AnimeSkin.Units
	local half = (c.W - U.Gap) / 2
	local y = c.Y + c.H - U.Button
	g.Place(inviteHint, c.X, c.Y, c.W, c.H - U.Gap - U.Button)
	g.Place(teleport, c.X, y, half, U.Button)
	g.Place(decline, c.X + half + U.Gap, y, half, U.Button)
	g.Role(inviteHint, "Item")
	inviteHint.TextColor3 = D.Colors.Cream
	-- The band runs from just past the plate's left edge to the title's words.
	local titleX = inviteTitle.Position.X.Offset
	inviteBand.Position = UDim2.fromOffset(-g.px(22), inviteTitle.Position.Y.Offset - g.px(4))
	inviteBand.Size = UDim2.fromOffset(
		titleX + math.min(inviteTitle.TextBounds.X, inviteTitle.AbsoluteSize.X) + g.px(62),
		inviteTitle.Size.Y.Offset + g.px(8)
	)
	g.Role(teleport, "Item")
	g.Role(decline, "Item")
end)

-- Team HUD ----------------------------------------------------------------------------------------------------------------
-- Design doc 4.46: the in-event HUD is no scroll (a paper slip, AnimeSkin.IndexFrame Scroll = false).
local hud, _, hudCountdown, hudClose, hudFrame = panel("TeamHud", "CHOOSE YOUR TEAM", true, false)
hud.Parent = root
local slots = {}
for i = 1, StaminaConfig.TEAM_SIZE do
	-- RacerHover before parenting: Ui/RacerMotion owes a Frame with a CharacterId its HoverScale, and looks only when it is added.
	local slot = Instance.new("Frame")
	slot.Name = "Slot" .. i
	slot.BackgroundColor3 = Palette.TeamDim
	slot.BorderSizePixel = 0
	slot:SetAttribute("RacerHover", true)
	UiTheme.Corner(slot, "M")
	UiTheme.Stroke(slot, 2, Palette.Muted, true)
	slot.Parent = hud
	AnimeSkin.Card(slot, AnimeSkin.Tint.Muted)
	local number = label("Number", slot, {
		Position = UDim2.fromScale(0.2, 0.2),
		Size = UDim2.fromScale(0.6, 0.6),
		Text = tostring(i),
		TextColor3 = Palette.Muted,
	}, 28)
	local head = make("ImageLabel", "Head", slot, {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		Visible = false,
	})
	local badge = make("ImageLabel", "Sidekick", slot, {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(1, 1),
		Size = UDim2.fromScale(0.42, 0.42),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		Visible = false,
	})
	slots[i] = { Frame = slot, Number = number, Head = head, Badge = badge }
end
-- Versus (BOSS_EVENT_SPEC "Team HUD", T2): the red VS mark, then Big Raga's drawn portrait (side_raga is his art) on a red card.
local versus = make("TextLabel", "Versus", hud, { BackgroundTransparency = 1, Text = "VS" })
local ragaCard = make("Frame", "RagaCard", hud, { BackgroundTransparency = 1 })
AnimeSkin.Card(ragaCard, AnimeSkin.Tint.Danger)
local ragaPortrait = make("ImageLabel", "RagaPortrait", hud, {
	BackgroundTransparency = 1,
	Image = BossCatalog.Current().Portrait or "",
	ScaleType = Enum.ScaleType.Fit,
	ZIndex = 2,
})
local teamDamage = label("TeamDamage", hud, {
	Text = "",
	TextXAlignment = Enum.TextXAlignment.Left,
}, 26)
local avgStamina = label("AverageStamina", hud, {
	Text = "",
	TextXAlignment = Enum.TextXAlignment.Left,
}, 22)
local teamWarning = label("TeamWarning", hud, {
	Text = TEAM_WARNING_TEXT,
	Visible = false,
	ZIndex = 5,
}, 28)
local note = label("Note", hud, {
	Text = NOTE_TEXT,
	TextWrapped = true,
}, 16)
local list = make("ScrollingFrame", "List", hud, {
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	CanvasSize = UDim2.new(),
	AutomaticCanvasSize = Enum.AutomaticSize.X,
	ScrollingDirection = Enum.ScrollingDirection.X,
	ScrollBarThickness = 6,
	ScrollBarImageColor3 = Palette.Muted,
	HorizontalScrollBarInset = Enum.ScrollBarInset.ScrollBar, -- the bar sits inside the area, not on cells
	VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar, -- on a phone (rows scroll up and down), the same
})
local LIST_BLEED = 4 -- units: the card art reaches 3 px past each cell
local listPadding = make("UIPadding", "Padding", list, {})
local listGrid = make("UIGridLayout", "Grid", list, { -- desktop: one row, columns of one cell, left to right (OnLayout)
	SortOrder = Enum.SortOrder.LayoutOrder,
	FillDirection = Enum.FillDirection.Vertical,
	FillDirectionMaxCells = 1,
})
-- Versus (BOSS_EVENT_SPEC "Team HUD", owner 2026-11-10, positions and sizes proposed): a band over a one-row grid. In the
-- band, left to right: the slots (square, as big as fits), the red VS, Big Raga's portrait, then TeamDamage (Section) over
-- AverageStamina (Body). The grid runs along the bottom and scrolls sideways (on a phone its rows wrap and scroll up and
-- down, owner ruling 2026-12-24). The Note (Caption) and the red TeamWarning take the footer plate in turn.
local LINE_H, PHONE_LINE_H = 40, 28
-- The grid's cells and the footer plate grow so their text reads at 13 px (design doc 4.42; BOSS_EVENT_SPEC "Team HUD",
-- Shared/BossHudFit): the names of the cells shown (refreshGear) and the cell size of the last layout.
local cellNames = {}
local cellFit = { W = BossHudFit.Cell.Desktop.W, H = BossHudFit.Cell.Desktop.H, Caption = BossHudFit.Cell.Caption }
local VS_W, PHONE_VS_W, STATS_W, PHONE_STATS_W = 72, 32, 220, 96
local RAGA_SHARE = 0.2 -- of the content width at most
hudFrame.OnLayout(function(g)
	local c, U = g.Content, AnimeSkin.Units
	local gap = U.Gap
	cellFit = BossHudFit.CellSize(g.k, cellNames, g.Small)
	local cellW, cellH = cellFit.W, cellFit.H
	local lineH = g.Small and PHONE_LINE_H or LINE_H
	local vsW, statsW = g.Small and PHONE_VS_W or VS_W, g.Small and PHONE_STATS_W or STATS_W
	-- The footer plate, grown to hold the note and the warning at 13 px (Shared/BossHudFit.PlateSize), and the band over
	-- the grid (BossHudFit.Grid): on a phone the grid gives way to the plate and the band (owner ruling 2026-12-24).
	local plate = BossHudFit.PlateSize(g.k, { NOTE_TEXT, TEAM_WARNING_TEXT }, g.W, c.W, g.Small)
	local grid = BossHudFit.Grid(
		g.Small,
		c.H,
		cellH,
		plate,
		{ Gap = gap, Inner = U.Inner, Bleed = LIST_BLEED, Bottom = U.Bottom }
	)
	local band = grid.Band
	local raga = math.min(band, math.floor(c.W * RAGA_SHARE))
	local n = #slots
	local side = math.max(1, math.min(band, (c.W - statsW - vsW - raga - 3 * gap - (n - 1) * gap) / n))
	for i, slot in slots do
		g.Place(slot.Frame, c.X + (i - 1) * (side + gap), c.Y + (band - side) / 2, side, side)
		g.Role(slot.Number, "Item")
	end
	local x = c.X + n * side + n * gap
	g.Place(versus, x, c.Y, vsW, band)
	g.Role(versus, "Title")
	versus.TextColor3 = WARNING_BRIGHT
	x += vsW + gap
	g.Place(ragaCard, x, c.Y + (band - raga) / 2, raga, raga)
	g.Place(ragaPortrait, x + U.Inner, c.Y + (band - raga) / 2 + U.Inner, raga - 2 * U.Inner, raga - 2 * U.Inner)
	x += raga + gap
	local statsRight = c.X + c.W
	g.Place(teamDamage, x, c.Y + band / 2 - lineH - gap / 2, statsRight - x, lineH)
	g.Place(avgStamina, x, c.Y + band / 2 + gap / 2, statsRight - x, lineH)
	g.Role(teamDamage, "Section")
	g.Role(avgStamina, "Body")

	local listY = c.Y + band + gap
	g.Place(list, c.X, listY, c.W, grid.ListH)
	for _, edge in { "PaddingTop", "PaddingBottom", "PaddingLeft", "PaddingRight" } do
		listPadding[edge] = UDim.new(0, g.px(LIST_BLEED))
	end
	listGrid.CellSize = g.at(cellW, cellH)
	listGrid.CellPadding = g.at(gap, gap)
	-- Desktop: one row, scrolling sideways. Phone: rows that wrap and scroll up and down (fewer shown).
	local wraps = grid.Scroll == "Y"
	if (list.ScrollingDirection == Enum.ScrollingDirection.Y) ~= wraps then
		list.CanvasPosition = Vector2.zero -- the other axis now: start at its first cell
	end
	list.ScrollingDirection = wraps and Enum.ScrollingDirection.Y or Enum.ScrollingDirection.X
	list.AutomaticCanvasSize = wraps and Enum.AutomaticSize.Y or Enum.AutomaticSize.X
	listGrid.FillDirection = wraps and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical
	listGrid.FillDirectionMaxCells = wraps and 0 or 1
	-- Both texts take the plate's rect, and the plate art (the frame's footer line, placed this pass before the hooks)
	-- follows.
	local footer = hud:FindFirstChild("AnimeFooterLine")
	for _, text in { footer, note, teamWarning } do
		if text then
			text.AnchorPoint = Vector2.zero
			text.Position = UDim2.new(0, g.px(plate.X), 1, -g.px(plate.Bottom + plate.H))
			text.Size = g.at(plate.W, plate.H)
		end
	end
	for _, text in { note, teamWarning } do
		text.ZIndex = 5
	end
	g.Role(note, "Caption")
	g.Role(teamWarning, "Item")
	teamWarning.TextColor3 = WARNING_BRIGHT -- the refusal's red, as design doc 4.37 asks
end)
-- One line on the plate: the warning stands in for the note while it shows.
teamWarning:GetPropertyChangedSignal("Visible"):Connect(function()
	note.Visible = not teamWarning.Visible
end)

-- Warning, BossBar, LeaveButton -------------------------------------------------------------------------------------------
local warning = make("Frame", "Warning", root, {
	AnchorPoint = Vector2.new(0.5, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Visible = false,
})
local warningLabel = label("Text", warning, {
	Size = UDim2.fromScale(1, 1),
	Text = BossCatalog.Current().WarningText,
	FontFace = HEAVY,
	TextColor3 = WARNING_BRIGHT,
	TextWrapped = true,
}, 72)
local warningStroke = UiTheme.Stroke(warningLabel, 3, UiTheme.Outline)
-- The Golden King's Fortified notice (BOSS_EVENT_SPEC "The Golden King"): the Warning's place and red, for FORTIFIED_SECONDS.
local fortifiedNotice = label("FortifiedNotice", root, {
	AnchorPoint = Vector2.new(0.5, 0),
	Text = BossCatalog.Current().FortifiedText or "",
	FontFace = HEAVY,
	TextColor3 = WARNING_BRIGHT,
	TextWrapped = true,
	Visible = false,
}, 56)
local fortifiedUntil = 0

local bar =
	make("Frame", "BossBar", root, { AnchorPoint = Vector2.new(0.5, 0), BackgroundTransparency = 1, Visible = false })
local bossTimer = label("BossTimer", bar, {
	Text = "",
	FontFace = HEAVY,
	TextColor3 = Palette.Gold,
	TextXAlignment = Enum.TextXAlignment.Left,
}, TITLE_HEIGHT)
local barTitle = label("Title", bar, {
	Text = BossCatalog.Current().Name,
	FontFace = D.Fonts.Title, -- design doc 4.46 bosshud frame: the brush wordmark
}, TITLE_HEIGHT)
-- An HP track and its fill: two bands with a hard edge, bright over deep.
local function hpTrack(parent)
	-- Design doc 4.46 bosshud frame: a dark well in a wooden frame (the stroke, rod wood top to bottom).
	local frame = make("Frame", "Track", parent, {
		BackgroundColor3 = Color3.fromRGB(29, 16, 18), -- #1D1012
		BorderSizePixel = 0,
	})
	UiTheme.Corner(frame, "S")
	make("UIGradient", "Wood", UiTheme.Stroke(frame, 5, Color3.new(1, 1, 1), true), {
		Color = ColorSequence.new(WOOD.RodTop, WOOD.RodBottom),
		Rotation = 90,
	})
	local bandFill = make("Frame", "Fill", frame, {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Palette.White,
		BorderSizePixel = 0,
	})
	UiTheme.Corner(bandFill, "S")
	local bright, deep = Color3.fromRGB(226, 65, 74), Color3.fromRGB(157, 31, 43) -- #E2414A over #9D1F2B
	UiTheme.Gradient(bandFill, bright, deep).Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, bright),
		ColorSequenceKeypoint.new(0.5, bright),
		ColorSequenceKeypoint.new(0.501, deep),
		ColorSequenceKeypoint.new(1, deep),
	})
	return frame, bandFill
end
local track, fill = hpTrack(bar)
local barValue = label("Value", bar, { Text = "", ZIndex = 2 }, 36) -- above the Track and its Fill
-- Her bar dims while her Stone Golem stands: she takes no damage then (design doc 4.37 "Second boss").
local trackDim = make("Frame", "Dim", track, {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = 0.5,
	BorderSizePixel = 0,
	ZIndex = 2, -- above the Fill
	Visible = false,
})
UiTheme.Corner(trackDim, "S")
-- The Stone Golem's bar (BossMinionHp / BossMinionMaxHp), centred under hers at 0.6 of its size, while it stands.
local minionBar = make("Frame", "MinionBar", bar, {
	AnchorPoint = Vector2.new(0.5, 0),
	BackgroundTransparency = 1,
	Visible = false,
})
local minionTitle = label("Title", minionBar, { Text = "", FontFace = D.Fonts.Title }, TITLE_HEIGHT)
local minionTrack, minionFill = hpTrack(minionBar)
local minionValue = label("Value", minionBar, { Text = "", ZIndex = 2 }, 36)

-- Under the bar's left side, with the bar on screen and off: the Warning sits below this row.
local statusRow = make("Frame", "Status", bar, { BackgroundTransparency = 1 })
make("UIListLayout", "List", statusRow, {
	FillDirection = Enum.FillDirection.Horizontal,
	Padding = UDim.new(0, 4),
	SortOrder = Enum.SortOrder.LayoutOrder,
})
local statusCells = {}
for order, look in STATUS_LOOKS do
	local cell = make("Frame", "Status_" .. look.Id, statusRow, {
		LayoutOrder = order,
		BackgroundTransparency = 1,
		Visible = false,
	})
	local icon = make("ImageLabel", "Icon", cell, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		BackgroundColor3 = look.Color,
		BackgroundTransparency = look.Image and 1 or 0, -- drawn art carries its own shape
		BorderSizePixel = 0,
		Image = look.Image or "",
		ScaleType = Enum.ScaleType.Fit,
	})
	if not look.Image then
		UiTheme.Corner(icon, "S")
		UiTheme.Stroke(icon, 2, UiTheme.Outline, true)
	end
	if look.Glyph then
		label("Glyph", icon, { Size = UDim2.fromScale(1, 1), Text = look.Glyph }, 30)
	elseif not look.Image then
		local wheel = make("Frame", "Wheel", icon, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.62, 0.62),
			BackgroundTransparency = 1,
		})
		make("UICorner", "Round", wheel, { CornerRadius = UDim.new(1, 0) })
		UiTheme.Stroke(wheel, 2, UiTheme.Outline, true)
		for name, size in { Across = UDim2.new(1, 0, 0, 2), Down = UDim2.new(0, 2, 1, 0) } do
			make("Frame", name, wheel, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = size,
				BackgroundColor3 = UiTheme.Outline,
				BorderSizePixel = 0,
			})
		end
	end
	statusCells[look.Id] = {
		Frame = cell,
		Icon = icon,
		Left = label("Seconds", cell, { Text = "", TextColor3 = Palette.Gold }, STATUS_SECONDS),
		Stack = label("Stack", cell, {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromScale(0.6, 0.35),
			Text = "",
			ZIndex = 2,
			Visible = false,
		}, STATUS_SECONDS),
	}
end

-- Hangs from the bar's bottom-right corner, after the Warning (BOSS_EVENT_SPEC "Boss bar"). Display only, nothing in it is Active.
local dropList = make("Frame", "DropList", root, { BackgroundTransparency = 1, Visible = false })
make("UIListLayout", "List", dropList, {
	HorizontalAlignment = Enum.HorizontalAlignment.Center,
	Padding = UDim.new(0, 1),
	SortOrder = Enum.SortOrder.LayoutOrder,
})
local dropHeading = label("Heading", dropList, {
	LayoutOrder = 1,
	Text = "Drop:",
	FontFace = HEAVY,
}, DROP_HEADING)
local dropRule = make("Frame", "Rule", dropList, {
	LayoutOrder = 2,
	BackgroundColor3 = Palette.SoftText,
	BorderSizePixel = 0,
})
local dropRows = {}
local dropTexts = {} -- row -> { Phase 1's text, Phase 2's }
local function oddsText(row)
	return ("%s %s%%"):format(row.Name, tostring(row.Odds))
end
-- A chest's lines by odds, { Id, Text, Color, Outline }, then its Big Raga Sidekick line when it has a chance. The drop list
-- and the Details tables read these, so they can not disagree. Secret's and the Sidekick's near-black need a light outline.
local function chestLines(chestId)
	local odds = RelicConfig.ChestOdds(chestId)
	table.sort(odds, function(a, b)
		return a.Odds > b.Odds
	end)
	local lines = {}
	for _, row in odds do
		table.insert(lines, {
			Id = row.Id,
			Text = oddsText(row),
			Color = GachaConfig.RARITY_COLORS[row.Rarity],
			Outline = row.Rarity == "Secret" and Palette.White or nil,
		})
	end
	local chest = RelicConfig.Chests[chestId]
	local sidekickId = chest.SidekickId
	local chance = chest.SidekickChance
	if chance > 0 and sidekickId then
		local text = ("%s %g%%"):format(SidekickConfig.Get(sidekickId).Name, chance * 100)
		table.insert(lines, { Id = sidekickId, Text = text, Color = Color3.new(0, 0, 0), Outline = Palette.White })
	end
	return lines
end
-- The rows of this boss's first chest; Phase 2's texts from its second chest, when it has one.
local function buildDrops(boss)
	for _, row in dropRows do
		row:Destroy()
	end
	table.clear(dropRows)
	table.clear(dropTexts)
	local second = {}
	for _, line in boss.Chests[2] and chestLines(boss.Chests[2]) or {} do
		second[line.Id] = line.Text
	end
	for _, line in chestLines(boss.Chests[1]) do
		local row = label("Row_" .. line.Id, dropList, {
			LayoutOrder = 3 + #dropRows,
			Text = line.Text,
			TextColor3 = line.Color,
			FontFace = HEAVY,
		}, DROP_ROW)
		UiTheme.Stroke(row, 2, line.Outline)
		table.insert(dropRows, row)
		dropTexts[row] = { line.Text, second[line.Id] or line.Text }
	end
end
buildDrops(BossCatalog.Current())

-- One rect at every viewport (ui_layout solves it there): under the top-right row, above the Shop column, right of the band.
local editTeam = button("EditTeamButton", root, "Edit Team", "Go", {
	AnchorPoint = Vector2.new(0.5, 1),
	Size = UDim2.fromOffset(EDIT_TEAM_SIZE.X, EDIT_TEAM_SIZE.Y),
	TextSize = 18,
	Visible = false,
})
local leave = button("LeaveButton", root, "LEAVE", "Go", { -- design doc 4.46: a vermilion tile
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.new(1, -8, 0, 56),
	Size = UDim2.fromOffset(62, 44),
	TextSize = 18,
	Visible = false,
})

-- Design doc 4.40 (owner 2026-11-12): the second column, Bosses and Team, in the HUD column buttons' look: a transparent
-- button with its Tab tilt icon and its label (the button's own Text, white with the dark outline `strokeName`) under
-- it. The phone scale is written into the sizes (placeColumnButton) instead of a UIScale: RacerMotion adds a HoverScale
-- once the button is in the gui and the first UIScale is the one that draws, so the caller parents it after its own.
local function columnButton(name, text, image, strokeName)
	local b = make("TextButton", name, nil, {
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		Text = text,
		Font = UiTheme.Font,
		TextColor3 = Palette.White,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		Visible = false,
	})
	-- In scale of the cell, so it follows the cell's phone size: ICON x ICON at the top, as HudChrome's icon.
	make("ImageLabel", "Icon", b, {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0),
		Size = UDim2.fromScale(BOSS_ICON / BOSS_CELL.X, BOSS_ICON / BOSS_CELL.Y),
		BackgroundTransparency = 1,
		Image = image,
		ScaleType = Enum.ScaleType.Fit,
	})
	local stroke = make("UIStroke", strokeName, b, {
		Color = UiTheme.Outline,
		Thickness = BOSS_OUTLINE,
		LineJoinMode = Enum.LineJoinMode.Round,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
	})
	return b, stroke
end
-- Its pulse grows right and down from a fixed corner (PulseScale goes in first); the join pulse thickens its outline.
local bossButton, bossGlow = columnButton("BossButton", "Bosses", Icons.Boss.Image, "Glow")
make("UIScale", "PulseScale", bossButton, {})
bossButton.Parent = secondColumn
-- Below it, Team (owner 2026-11-12): opens the Team panel (Client/TeamUi), as its key letter T does, as the column's.
local teamButton, teamOutline = columnButton("TeamButton", "Team", Icons.Team.Image, "Outline")
local teamLetter = make("TextLabel", "Key", teamButton, {
	AnchorPoint = Vector2.new(1, 0),
	Position = UDim2.fromScale(1 - 2 / BOSS_CELL.X, 2 / BOSS_CELL.Y),
	Size = UDim2.fromScale(18 / BOSS_CELL.X, 18 / BOSS_CELL.Y),
	BackgroundTransparency = 1,
	Font = UiTheme.Font,
	TextColor3 = Palette.White,
	TextXAlignment = Enum.TextXAlignment.Right,
	Text = TEAM_KEY.Name,
	ZIndex = 3,
})
local teamLetterOutline = make("UIStroke", "Outline", teamLetter, {
	Color = UiTheme.Outline,
	Thickness = 2,
	LineJoinMode = Enum.LineJoinMode.Round,
})
teamButton.Parent = secondColumn
teamButton.Activated:Connect(function()
	PanelSwitch.Action("Team")
end)
-- Keyboard only, as HudChrome's letters: the key does what a click could, only while the button shows.
local function keyboardInUse()
	local last = UserInputService:GetLastInputType()
	return UserInputService.KeyboardEnabled
		and last ~= Enum.UserInputType.Touch
		and string.sub(last.Name, 1, 7) ~= "Gamepad"
end
local function refreshTeamKey()
	teamLetter.Visible = keyboardInUse()
end
UserInputService.LastInputTypeChanged:Connect(refreshTeamKey)
refreshTeamKey()
UserInputService.InputBegan:Connect(function(input, processed)
	if
		input.KeyCode == TEAM_KEY
		and not processed
		and not UserInputService:GetFocusedTextBox()
		and teamButton.Visible
		and root.Enabled
	then
		PanelSwitch.Action("Team")
	end
end)
-- The popup (BOSS_EVENT_SPEC "Bosses cards", draft B, owner 2026-11-11): the Index frame, centred, with a header and an X
-- (owner 2026-11-06). One card per boss in BossCatalog.Order: the live boss's, else the next boss's, large on the left; the
-- others small and dimmed in the right strip, over the SpawnBox. A card's Details swaps the cards for that boss's chest tables.
-- Sizes, colours and "Not this time" proposed.
local bossesPanel, _, _, bossesClose, bossesFrame = panel("BossesPanel", "BOSSES", true)
bossesPanel.Parent = root
PanelSwitch.DimWith(bossesPanel) -- design doc 4.42: it dims the world like every panel
local CARDS_H = 440 -- units: the cards' area, tabs row to content bottom, at desktop size; a phone scales every size in it
local OTHER_TEXT = "Not this time"
-- Design doc 4.46 bosses frame: LIVE a red brush pill, NEXT a lacquer one; the timer and "Not this time" lacquer pills,
-- the timer's fill vermilion; phases in soft ink; the other bosses under a brown veil.
local LIVE_TAG, NEXT_TAG = D.Colors.Brush, D.Colors.Lacquer
local PILL_DARK = D.Colors.Lacquer
local PHASES_COLOR = D.Colors.InkSoft
local cardsFrame = make("Frame", "Cards", bossesPanel, { BackgroundTransparency = 1 })
local cards = {} -- boss id -> its card's parts
local largeId = BossCatalog.Default -- the large card's boss, as drawBossButton last found it
local detailsFor = nil -- the boss whose chest tables show, nil while the cards show
local bossesClosing = false -- its roll-up is playing

-- A reward square: art (an image, or the "$" glyph) with its count at the bottom right.
local function rewardTile(parent, name, image, count)
	local tile = make("Frame", name, parent, { BackgroundTransparency = 1 })
	-- Design doc 4.46 bosses frame: a cream wood tile (kit.css .rt).
	D.Fill(tile, D.Colors.TileTop, D.Colors.TileBottom)
	D.Rim(tile, D.Colors.Rim, 3)
	D.Corner(tile, 6)
	local art = image
			and make("ImageLabel", "Art", tile, {
				BackgroundTransparency = 1,
				Image = image,
				ScaleType = Enum.ScaleType.Fit,
				ZIndex = 2,
			})
		or label("Art", tile, { Text = "$", TextColor3 = Palette.Money, FontFace = HEAVY, ZIndex = 2 }, 48)
	local amount = label("Count", tile, { Text = count, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 3 }, 20)
	return { Frame = tile, Art = art, Count = amount }
end

for _, id in BossCatalog.Order do
	local row = BossCatalog.Get(id)
	local card = make("Frame", "Card_" .. id, cardsFrame, { BackgroundTransparency = 1 })
	AnimeSkin.Card(card)
	local function text(name, props)
		props.BackgroundTransparency = props.BackgroundTransparency or 1
		props.ZIndex = props.ZIndex or 2
		return make("TextLabel", name, card, props)
	end
	local e = { Card = card, Tiles = {} }
	e.Portrait = make("ImageLabel", "Portrait", card, {
		BackgroundTransparency = 1,
		Image = row.Portrait or "", -- drawn art, never a 3D model
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 2,
	})
	e.Title = text("Title", { Text = row.Name, TextXAlignment = Enum.TextXAlignment.Left })
	e.Phases = text("Phases", {
		Text = row.Stages == 1 and "1 phase" or row.Stages .. " phases",
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	e.Tag = text("Tag", { BackgroundTransparency = 0, BackgroundColor3 = LIVE_TAG, BorderSizePixel = 0, Text = "" })
	make("UICorner", "Round", e.Tag, { CornerRadius = UDim.new(0, UiTheme.Radius.L) })
	e.Tag:SetAttribute("DojoTextColor", D.Colors.Cream)
	-- The pill's own Text holds its words; a child label draws them above the Fill, which a parent's text can not be.
	e.Pill = text("Pill", {
		BackgroundTransparency = 0,
		BackgroundColor3 = PILL_DARK,
		BorderSizePixel = 0,
		Text = "",
		TextTransparency = 1,
		ZIndex = 5,
	})
	make("UICorner", "Round", e.Pill, { CornerRadius = UDim.new(0, UiTheme.Radius.S) })
	UiTheme.Stroke(e.Pill, 1.5, D.Colors.GoldSoft, true)
	e.PillFill = make("Frame", "Fill", e.Pill, {
		Size = UDim2.fromScale(0, 1),
		BorderSizePixel = 0,
		Visible = false,
	})
	D.Fill(e.PillFill, D.Colors.VermDeep, D.Colors.Verm).Rotation = 0
	make("UICorner", "Round", e.PillFill, { CornerRadius = UDim.new(0, UiTheme.Radius.S) })
	e.PillText =
		make("TextLabel", "Text", e.Pill, { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "" })
	e.PillText:SetAttribute("DojoTextColor", D.Colors.Cream)
	-- The drawn portrait sits on the card's art well (kit.css .card .art): a plain fill, a gradient would tint the art.
	e.Portrait.BackgroundTransparency = 0
	e.Portrait.BackgroundColor3 = D.Colors.ArtTop
	D.Rim(e.Portrait, D.Colors.Rim, 2)
	D.Corner(e.Portrait, 6)
	e.Go = button("Go", card, "Go", "Go", { ZIndex = 5, Visible = false })
	e.Details = button("Details", card, "Details", "Idle", { ZIndex = 5 })
	e.Rewards = make("Frame", "Rewards", card, { BackgroundTransparency = 1, ZIndex = 2 })
	e.RewardsHeading = make("TextLabel", "Heading", e.Rewards, {
		BackgroundTransparency = 1, -- a brush heading on the paper
		Text = "Rewards",
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local rewards = {
		{ "Reward_" .. row.Chests[1], RelicConfig.Chests[row.Chests[1]].Image, "1x" },
		{ "Reward_Money", nil, string.upper(HudFormat.Short(Cfg.Phase1Money)) },
	}
	if row.Chests[2] then
		table.insert(rewards, { "Reward_" .. row.Chests[2], RelicConfig.Chests[row.Chests[2]].Image, "1x" })
	end
	if row.Stages >= 2 then
		table.insert(rewards, { "Reward_Gems", Icons.Gem.Image, string.upper(HudFormat.Short(Cfg.Phase2Gems)) })
	end
	for _, reward in rewards do
		table.insert(e.Tiles, rewardTile(e.Rewards, reward[1], reward[2], reward[3]))
	end
	e.Dim = make("Frame", "Dim", card, {
		BackgroundColor3 = D.Colors.Ink, -- kit veil: rgba(46, 30, 22, 0.38)
		BackgroundTransparency = 0.62,
		BorderSizePixel = 0,
		ZIndex = 4, -- over the art and texts, under the pill and Details
		Visible = false,
	})
	cards[id] = e
end

-- Under the strip: the random-pick note and Spawn boss (BossAction), greyed with SpawnNote while an event runs.
local spawnBox = make("Frame", "SpawnBox", bossesPanel, { BackgroundTransparency = 1 })
AnimeSkin.Card(spawnBox, AnimeSkin.Tint.Muted)
local spawnNote = make("TextLabel", "Note", spawnBox, {
	BackgroundTransparency = 1,
	Text = "Each event picks one boss at random",
	TextWrapped = true,
})
local spawnBusy = make("TextLabel", "SpawnNote", spawnBox, {
	BackgroundTransparency = 1,
	Text = "Not during an event",
	Visible = false,
})

-- Every chest's table (BOSS_EVENT_SPEC "Paid spawn"), one column per chest of every boss, built once from the drop list's lines;
-- only the pressed boss's columns show. Titles and rows stay directly in BossDetails (UiBossPaid, UiBossPhase2 read them there).
local DETAIL_ROWS = {
	relic_chest_raga = "Row_",
	relic_chest_adapted = "Adapted_",
	relic_chest_mage = "Mage_",
	relic_chest_king = "King_",
}
local bossDetails = make("Frame", "BossDetails", bossesPanel, { BackgroundTransparency = 1, Visible = false })
local detailsBack = button("Back", bossDetails, "Back", "Idle", {})
local detailColumns = {} -- { Boss, Card, Heading, Rows = { { Label, Color, Outline } } } per chest
for _, id in BossCatalog.Order do
	for _, chest in BossCatalog.Get(id).Chests do
		local card = make("Frame", "Card_" .. chest, bossDetails, { BackgroundTransparency = 1, ZIndex = 0 })
		AnimeSkin.Card(card)
		local heading = label("Title_" .. chest, bossDetails, {
			Text = RelicConfig.Chests[chest].Name,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, 16)
		local rows = {}
		for _, line in chestLines(chest) do
			local copy = label(DETAIL_ROWS[chest] .. line.Id, bossDetails, { Text = line.Text }, DROP_ROW)
			table.insert(rows, { copy, line.Color, line.Outline })
		end
		table.insert(detailColumns, { Boss = id, Card = card, Heading = heading, Rows = rows })
	end
end
local bossNext = make("TextLabel", "NextEvent", bossesPanel, {
	BackgroundTransparency = 1,
	Text = "",
})
local bossAction = button("BossAction", bossesPanel, "Spawn boss", "Go", {})
local bossPrompt = make("TextLabel", "BossPrompt", bossesPanel, {
	BackgroundTransparency = 1,
	Text = "",
	TextWrapped = true,
	Visible = false,
})

-- A card in its rect (units, in Cards): large, the draft's left card; otherwise a strip card.
local function placeCard(g, e, x, y, w, h, s, large)
	local U = AnimeSkin.Units
	local pad, gap, inner, stripH = U.Pad * s, U.Gap * s, U.Inner * s, U.ButtonSmall * s
	g.Place(e.Card, x, y, w, h)
	g.Place(e.Dim, 0, 0, w, h)
	if large then
		-- Tag and Details on the top strip; name, phases and portrait down the left; pill, Go and rewards down the right.
		local leftW = w * 0.55 - pad
		local titleY = pad + stripH + inner
		local portraitY = titleY + 86 * s + inner
		g.Place(e.Tag, pad, pad, 120 * s, stripH)
		g.Place(e.Details, w - pad - 160 * s, pad, 160 * s, stripH)
		g.Place(e.Title, pad, titleY, leftW, 56 * s)
		g.Place(e.Phases, pad, titleY + 56 * s, leftW, 30 * s)
		g.Place(e.Portrait, pad, portraitY, leftW, h - portraitY - pad)
		local rx = w * 0.55
		local rw = w - rx - pad
		local ry = pad + stripH + gap
		g.Place(e.Pill, rx, ry, rw, 40 * s)
		ry += 40 * s + gap
		g.Place(e.Go, rx, ry, rw, U.Button * s)
		ry += U.Button * s + gap
		local headH = 28 * s
		g.Place(e.Rewards, rx, ry, rw, h - ry - pad)
		g.Place(e.RewardsHeading, 0, 0, rw, headH)
		local side = math.max(1, math.min((rw - inner) / 2, (h - ry - pad - headH - 2 * inner) / 2))
		for i, tile in e.Tiles do
			local tx, ty = ((i - 1) % 2) * (side + inner), headH + inner + ((i - 1) // 2) * (side + inner)
			g.Place(tile.Frame, tx, ty, side, side)
			-- the count has its own band under the art (fix pass: it was drawn over the art and cut by the tile)
			local countH = side * 0.3
			g.Place(tile.Art, inner, inner, side - 2 * inner, math.max(1, side - 2 * inner - countH))
			g.Place(tile.Count, inner, side - inner - countH, side - 2 * inner, countH)
			g.Role(tile.Count, "Item")
			tile.Count.TextXAlignment = Enum.TextXAlignment.Center
		end
		g.Role(e.Title, "Title")
		g.Role(e.RewardsHeading, "Section")
	else
		-- Portrait left, then two rows: name and the pill, phases and Details (fix pass, lead 2026-12-08, proposed). A strip card is
		-- about 100 units tall, so the old three rows (name, phases, then the pill) ran the pill past the card's bottom and
		-- under Details.
		local side = math.min(h - 2 * pad, w * 0.45)
		local rx = pad + side + gap
		local rightW = 140 * s
		local leftW = math.max(1, w - pad - rightW - gap - rx)
		local rowH = math.max(1, (h - 2 * pad - inner) / 2)
		local row2 = pad + rowH + inner
		g.Place(e.Portrait, pad, (h - side) / 2, side, side)
		g.Place(e.Title, rx, pad, leftW, rowH)
		g.Place(e.Pill, w - pad - rightW, pad, rightW, rowH)
		g.Place(e.Phases, rx, row2, leftW, rowH)
		g.Place(e.Details, w - pad - rightW, row2, rightW, rowH)
		g.Role(e.Title, "Item")
	end
	g.Role(e.Phases, "Body")
	e.Phases.TextColor3 = PHASES_COLOR
	g.Role(e.Tag, "Item")
	g.Role(e.PillText, "Item")
	g.Role(e.Details, "Item")
	g.Role(e.Go, "Item")
end

-- Design doc 4.42: the cards fill the tabs row down to the content's bottom; BossPrompt (Body) and Spawn boss in the SpawnBox;
-- "Next event in" on the footer plate.
bossesFrame.OnLayout(function(g)
	local c, U = g.Content, AnimeSkin.Units
	local x, y, w, h = c.X, c.TabsY, c.W, c.Y + c.H - c.TabsY
	local s = h / CARDS_H
	local gap, pad, inner = U.Gap * s, U.Pad * s, U.Inner * s
	g.Place(cardsFrame, x, y, w, h)
	g.Place(bossDetails, x, y, w, h)
	local largeW = math.floor(0.64 * w)
	local stripX, stripW = largeW + gap, w - largeW - gap
	local half = (h - gap) / 2
	placeCard(g, cards[largeId], 0, 0, largeW, h, s, true)
	local small = {}
	for _, id in BossCatalog.Order do
		if id ~= largeId then
			table.insert(small, cards[id])
		end
	end
	local smallH = (half - (#small - 1) * gap) / math.max(1, #small)
	for i, e in small do
		placeCard(g, e, stripX, (i - 1) * (smallH + gap), stripW, smallH, s, false)
	end

	local boxX, boxY = x + stripX, y + half + gap
	local noteH, busyH, buttonH = 64 * s, 28 * s, U.Button * s
	g.Place(spawnBox, boxX, boxY, stripW, half)
	g.Place(spawnNote, pad, pad, stripW - 2 * pad, noteH)
	g.Place(spawnBusy, pad, half - pad - buttonH - inner - busyH, stripW - 2 * pad, busyH)
	g.Place(bossAction, boxX + pad, boxY + half - pad - buttonH, stripW - 2 * pad, buttonH)
	local promptY = pad + noteH + inner
	g.Place(
		bossPrompt,
		boxX + pad,
		boxY + promptY,
		stripW - 2 * pad,
		half - promptY - pad - buttonH - inner - busyH - inner
	)
	g.Role(spawnNote, "Body")
	g.Role(spawnBusy, "Body")
	g.Role(bossAction, "Item")
	g.Role(bossPrompt, "Body")

	-- The pressed boss's chest tables side by side over the cards, Back under them.
	local backH = U.ButtonSmall * s
	g.Place(detailsBack, 0, h - backH, 160 * s, backH)
	g.Role(detailsBack, "Item")
	local shown = {}
	for _, detail in detailColumns do
		local on = detail.Boss == detailsFor
		detail.Card.Visible, detail.Heading.Visible = on, on
		for _, row in detail.Rows do
			row[1].Visible = on
		end
		if on then
			table.insert(shown, detail)
		end
	end
	local colW = (w - (#shown - 1) * gap) / math.max(1, #shown)
	local colH = h - backH - gap
	local item = AnimeSkin.UnitSize.Item * s
	for column, detail in shown do
		local cx = (column - 1) * (colW + gap)
		g.Place(detail.Card, cx, 0, colW, colH)
		g.Place(detail.Heading, cx + pad, pad, colW - 2 * pad, item)
		g.Role(detail.Heading, "Item")
		local rowH = math.min(AnimeSkin.UnitSize.Caption, (colH - 2 * pad - item - inner) / #detail.Rows)
		for i, row in detail.Rows do
			local copy, color, outline = row[1], row[2], row[3]
			g.Place(copy, cx + pad, pad + item + inner + (i - 1) * rowH, colW - 2 * pad, rowH)
			g.Role(copy, "Caption")
			-- The rarity colour; a near-black (Secret, the Sidekick's black) keeps the thin light outline it needs.
			copy.TextColor3 = color
			copy.TextXAlignment = Enum.TextXAlignment.Left
			local stroke = copy:FindFirstChildOfClass("UIStroke")
			if stroke and outline then
				stroke.Color, stroke.Thickness, stroke.Enabled = outline, 1, true
			end
		end
	end
	-- The frame draws the footer line; NextEvent keeps its name and text for the tests but the frame's line shows it.
	g.Place(bossNext, g.W * 303 / 920, g.H - 60, g.W * 312 / 920, 28)
	bossNext.Visible = false
	g.Footer(bossNext.Text)
end)
local function placeBosses()
	local view = workspace.CurrentCamera.ViewportSize
	fitPopup(bossesPanel, BOSSES_WIDTH, 0, 0, view.X, view.Y)
end
placeBosses()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(placeBosses)

-- Design doc 4.40 (owner 2026-11-12): the second column, BOSS_BUTTON_GAP px right of the left column (this ScreenGui
-- ignores the inset, as HudChrome), its centre `halfRows` half rows (cell + gap) from the Grid's middle, the Items
-- cell's centre: -1 is the Index / Items gap, 1 the Items / Rebirth gap.
local function placeColumnButton(b, stroke, halfRows)
	local view = workspace.CurrentCamera.ViewportSize
	local variant = view.Y <= BOSS_PHONE_MAX_HEIGHT and "Phone" or "Desktop"
	local k = variant == "Phone" and BOSS_PHONE_SCALE or 1
	b.Size = UDim2.fromOffset(BOSS_CELL.X * k, BOSS_CELL.Y * k)
	b.TextSize = BOSS_LABEL_SIZE * k
	stroke.Thickness = BOSS_OUTLINE * k
	local mid = view.Y / 2 + GRID_MID[variant] + halfRows * (BOSS_CELL.Y + GRID_GAP) * k / 2
	b.Position = UDim2.fromOffset(GRID_X[variant] + BOSS_CELL.X * k + BOSS_BUTTON_GAP, mid - BOSS_CELL.Y * k / 2)
	return k
end
local function placeSecondColumn()
	placeColumnButton(bossButton, bossGlow, -1)
	local k = placeColumnButton(teamButton, teamOutline, 1)
	teamLetter.TextSize = 16 * k -- HudChrome's key letter
	teamLetterOutline.Thickness = 2 * k
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(placeSecondColumn)
placeSecondColumn()

-- The exhaustion view: under every other part (ZIndex 0), so that the bar, its status row and Leave read and press above the dim.
local exhausted = make("Frame", "ExhaustedPanel", root, {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	ZIndex = 0,
	Visible = false,
})
make("Frame", "Dim", exhausted, {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(0, 0, 0),
	BackgroundTransparency = DIM_TRANSPARENCY,
	BorderSizePixel = 0,
	ZIndex = 0,
})
local exhaustedMessage = label("Message", exhausted, {
	AnchorPoint = Vector2.new(0.5, 0),
	Text = EXHAUSTED_TEXT,
	FontFace = HEAVY,
}, EXHAUSTED_MESSAGE)
local exhaustedCount = label("Countdown", exhausted, {
	AnchorPoint = Vector2.new(0.5, 0),
	Text = "",
	FontFace = HEAVY,
	TextColor3 = Palette.Gold,
}, EXHAUSTED_COUNT)
local loading = make("Frame", "Loading", exhausted, {
	AnchorPoint = Vector2.new(0.5, 0),
	BackgroundColor3 = Palette.TeamTired,
	BorderSizePixel = 0,
})
UiTheme.Corner(loading, "S")
UiTheme.Stroke(loading, 2, UiTheme.Outline, true)
local loadingFill = make("Frame", "Fill", loading, {
	Size = UDim2.fromScale(0, 1),
	BackgroundColor3 = Palette.Gold,
	BorderSizePixel = 0,
})
UiTheme.Corner(loadingFill, "S")

-- Layout ------------------------------------------------------------------------------------------------------------------
local lastLayout = nil

local function placeTop(size, row)
	local scale = math.clamp(size.Y / TOP_FULL_HEIGHT, TOP_MIN_SCALE, 1)
	local width = math.min(math.max(size.X * BAR_WIDTH, 280), size.X - 2 * BAR_SIDE_CLEAR)
	local barLeft = (size.X - width) / 2
	local fits = barLeft >= RESERVED_RIGHT and row and barLeft + width + 8 <= row.AbsolutePosition.X
	local barTop = fits and BAR_HIGH_TOP or BAR_LOW_TOP
	local titleHeight, trackHeight = math.round(TITLE_HEIGHT * scale), math.round(TRACK_HEIGHT * scale)
	local height = titleHeight + 2 + trackHeight
	bar.Position = UDim2.new(0.5, 0, 0, barTop)
	bar.Size = UDim2.fromOffset(width, height)
	barTitle.Size = UDim2.new(1, 0, 0, titleHeight)
	bossTimer.Size = UDim2.new(0.25, 0, 0, titleHeight)
	track.Position = UDim2.fromOffset(0, titleHeight + 2)
	track.Size = UDim2.new(1, 0, 0, trackHeight)
	barValue.Position = UDim2.fromOffset(8, titleHeight + 3)
	barValue.Size = UDim2.new(1, -16, 0, trackHeight - 2)
	-- The golem's bar, 0.6 of hers; everything under her bar drops below it while it shows.
	local minionHeight = math.round(0.6 * height)
	local minionTitleHeight = math.round(0.6 * titleHeight)
	local minionTrackHeight = minionHeight - minionTitleHeight - 2
	minionBar.Position = UDim2.new(0.5, 0, 1, STATUS_GAP)
	minionBar.Size = UDim2.new(0.6, 0, 0, minionHeight)
	minionTitle.Size = UDim2.new(1, 0, 0, minionTitleHeight)
	minionTrack.Position = UDim2.fromOffset(0, minionTitleHeight + 2)
	minionTrack.Size = UDim2.new(1, 0, 0, minionTrackHeight)
	minionValue.Position = UDim2.fromOffset(8, minionTitleHeight + 3)
	minionValue.Size = UDim2.new(1, -16, 0, minionTrackHeight - 2)
	local below = ReplicatedStorage:GetAttribute("BossMinionHp") ~= nil and minionHeight + STATUS_GAP or 0

	local iconSize = math.max(STATUS_HEIGHT_PHONE, math.round(STATUS_HEIGHT * scale))
	local secondsHeight = math.max(STATUS_SECONDS_PHONE, math.round(STATUS_SECONDS * scale))
	local statusHeight = iconSize + secondsHeight
	statusRow.Position = UDim2.new(0, 0, 1, STATUS_GAP + below)
	statusRow.Size = UDim2.new(0.5, -4, 0, statusHeight)
	for _, cell in statusCells do
		cell.Frame.Size = UDim2.fromOffset(iconSize + 8, statusHeight)
		cell.Icon.Size = UDim2.fromOffset(iconSize, iconSize)
		cell.Left.Position = UDim2.fromOffset(0, iconSize)
		cell.Left.Size = UDim2.new(1, 0, 0, secondsHeight)
	end

	-- A short screen takes smaller rows, never fewer.
	local listTop = barTop + height + STATUS_GAP + below
	local headingHeight = math.max(DROP_HEADING_MIN, math.round(DROP_HEADING * scale))
	local ruleHeight = scale < 0.6 and 1 or 2
	local rowRoom = size.Y - listTop - 8 - headingHeight - ruleHeight - #dropRows - 1
	local rowHeight =
		math.clamp(math.floor(rowRoom / #dropRows), 8, math.max(DROP_ROW_MIN, math.round(DROP_ROW * scale)))
	local listHeight = headingHeight + ruleHeight + #dropRows * (rowHeight + 1) + 1
	local listWidth = math.max(DROP_WIDTH_MIN, DROP_WIDTH * scale)
	local listLeft = barLeft + width - listWidth
	dropList.Position = UDim2.fromOffset(listLeft, listTop)
	dropList.Size = UDim2.fromOffset(listWidth, listHeight)
	dropHeading.Size = UDim2.new(1, 0, 0, headingHeight)
	dropRule.Size = UDim2.new(0.6, 0, 0, ruleHeight)
	for _, row in dropRows do
		row.Size = UDim2.new(1, 0, 0, rowHeight)
	end

	-- The list is hidden while this shows, so only the status row is in its way.
	local warningEnd = size.Y / 2 - 8
	local warningTop = listTop + statusHeight + 8
	warning.Position = UDim2.fromOffset(size.X / 2, warningTop)
	warning.Size = UDim2.fromOffset(
		math.min(size.X * 0.86, 1100),
		math.max(36, math.min(size.Y * WARNING_MAX_HEIGHT, warningEnd - warningTop))
	)
	fortifiedNotice.Position = warning.Position
	fortifiedNotice.Size = warning.Size

	-- Centred: beside the list where it fits between the screen's middle and the list, else under the list.
	local panelWidth = math.round(EXHAUSTED_WIDTH * scale)
	local panelTop = listTop + statusHeight + 8
	if panelWidth / 2 + 8 > listLeft - size.X / 2 then
		panelTop = listTop + listHeight + 8
	end
	local messageHeight = math.round(EXHAUSTED_MESSAGE * scale)
	local countHeight = math.round(EXHAUSTED_COUNT * scale)
	exhaustedMessage.Position = UDim2.new(0.5, 0, 0, panelTop)
	exhaustedMessage.Size = UDim2.fromOffset(panelWidth, messageHeight)
	exhaustedCount.Position = UDim2.new(0.5, 0, 0, panelTop + messageHeight)
	exhaustedCount.Size = UDim2.fromOffset(panelWidth, countHeight)
	loading.Position = UDim2.new(0.5, 0, 0, panelTop + messageHeight + countHeight + 4)
	loading.Size = UDim2.fromOffset(panelWidth, math.round(EXHAUSTED_LOADING * scale))
end

-- Follows the HUD while a part shows (PanelBand.Fit's way); the writes run only when a number changed.
local function layout()
	local size = workspace.CurrentCamera.ViewportSize
	local phone = size.Y <= PHONE_MAX_HEIGHT
	local left, top, right, bottom = PanelBand.Rect()
	if not left then
		left, top, right, bottom = size.X * 0.1, BAR_LOW_TOP, size.X * 0.9, size.Y - BAR_LOW_TOP
	end
	if phone then
		top = PHONE_TOP
	end
	local chrome = playerGui:FindFirstChild("HudChrome")
	local pair = chrome and chrome:FindFirstChild("AutoSlot")
	if pair and pair.Visible then
		-- Where Auto and Upgrade stack above the bars, they stay reachable under the band's bottom.
		bottom = math.min(bottom, pair.AbsolutePosition.Y + GuiService:GetGuiInset().Y - 6)
	end
	local row = chrome and chrome:FindFirstChild("TopRight")
	local key = table.concat({
		size.X,
		size.Y,
		left,
		top,
		right,
		bottom,
		row and row.AbsolutePosition.X or -1,
		tostring(ReplicatedStorage:GetAttribute("BossMinionHp") ~= nil), -- the golem's bar moves what is under hers
		BossCatalog.Current().Id, -- the drop list's row count
	}, ",")
	if key == lastLayout then
		return
	end
	lastLayout = key
	fitPopup(invite, INVITE_WIDTH, left, top, right, bottom)
	fitPopup(hud, HUD_WIDTH, left, top, right, bottom)
	placeTop(size, row)
	local racerHud = playerGui:FindFirstChild("RacerHud")
	local level = racerHud and racerHud:FindFirstChild("Level")
	local teamRow = level and level:FindFirstChild("Team") -- TeamHud's minibar row
	if teamRow then
		local at = teamRow.AbsolutePosition
		editTeam.Position = UDim2.fromOffset(at.X + teamRow.AbsoluteSize.X / 2, at.Y - EDIT_TEAM_GAP)
	end
end

-- Team --------------------------------------------------------------------------------------------------------------------
local cells = {} -- character id -> { Button, Edge, Badge }
local picks = {} -- ids in slot order; the saved team, else empty until the player picks: the server then chooses at the spawn
local confirmed = {} -- what the server last accepted
local sentKey = ""
local sending = false

local function art(id)
	local spec = CharacterCatalog.Get(id)
	local model = spec and spec.Model or id -- starters are drawn under the model they wear
	return CharacterHeads[id] or CharacterHeads[model] or CharacterPortraits[id] or CharacterPortraits[model] or ""
end

-- A slot's drawn portrait (Versus look), else the drawn head.
local function portrait(id)
	local spec = CharacterCatalog.Get(id)
	local model = spec and spec.Model or id
	return CharacterPortraits[id] or CharacterPortraits[model] or art(id)
end

-- The drawn head of the Sidekick `entry`, or "" while it has no upload.
local function sidekickHead(entry)
	local row = entry and SidekickView.Row(player, entry)
	local drawn = row and SidekickArt[row.Id]
	return drawn and drawn.Head or ""
end

local function setBadge(badge, image)
	badge.Image = image
	badge.Visible = image ~= ""
end

local function drawPicks()
	local gear = SidekickView.Gear(player)
	for i, slot in slots do
		local id = picks[i]
		slot.Frame:SetAttribute("CharacterId", id)
		slot.Number.Visible = id == nil
		slot.Head.Visible = id ~= nil
		slot.Head.Image = id and portrait(id) or ""
		setBadge(slot.Badge, id and sidekickHead(gear[id]) or "")
		slot.Frame.ThemeStroke.Color = id and Palette.Gold or Palette.Muted
		AnimeSkin.Card(slot.Frame, id and AnimeSkin.Tint.Gold or AnimeSkin.Tint.Muted)
	end
	for id, cell in cells do
		cell.Edge.Color = table.find(picks, id) and Palette.Gold or UiTheme.Outline
		AnimeSkin.Card(cell.Button, table.find(picks, id) and AnimeSkin.Tint.Gold or AnimeSkin.Tint.Default)
	end
end

local function sendTeam()
	if sending then
		return
	end
	sending = true
	while #picks > 0 and sentKey ~= table.concat(picks, ",") do
		local team = table.clone(picks)
		local key = table.concat(team, ",")
		local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("BossEventSetTeam")
		local called, ok = pcall(remote.InvokeServer, remote, team)
		if called and ok then
			confirmed, sentKey = team, key
		else
			picks = table.clone(confirmed)
			sentKey = table.concat(picks, ",")
			drawPicks()
			UiMotion.Shake(list, 6, 0.2)
		end
		task.wait(RESEND_GAP)
	end
	sending = false
end

local function press(id)
	local at = table.find(picks, id)
	-- The server has no empty team, so the last pick stays until another joins it. A full team takes no more.
	if (at and #picks == 1) or (not at and #picks >= #slots) then
		UiMotion.Shake(list, 6, 0.2)
		return
	end
	if at then
		table.remove(picks, at)
	else
		table.insert(picks, id)
	end
	drawPicks()
	task.spawn(sendTeam)
end

-- Inside a cell: the head over the name (Caption), 8 in from the card's edges.
local function placeCell(cell)
	local g, pad, caption = hudFrame, AnimeSkin.Units.Inner, cellFit.Caption
	cell.Head.Position, cell.Head.Size = g.at(pad, pad), UDim2.new(1, -g.px(2 * pad), 1, -g.px(3 * pad + caption))
	cell.CharacterName.Position = UDim2.new(0, g.px(pad), 1, -g.px(pad + caption))
	cell.CharacterName.Size = UDim2.new(1, -g.px(2 * pad), 0, g.px(caption))
	g.Role(cell.CharacterName, "Caption")
end

local function newCell(id, spec)
	local cell = button(id, list, "", "Idle", {})
	UiTheme.Corner(cell, "S")
	local edge = cell.ThemeStroke
	edge.Thickness = 2
	AnimeSkin.Card(cell)
	make("ImageLabel", "Head", cell, {
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		Image = art(id),
	})
	local badge = make("ImageLabel", "Sidekick", cell, {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromScale(0.4, 0.4),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
		Visible = false,
	})
	label("CharacterName", cell, {
		Text = spec.Name or id,
		TextWrapped = true, -- up to BossHudFit.NAME_LINES lines
	}, 14)
	cell.Activated:Connect(function()
		press(id)
	end)
	placeCell(cell)
	return { Button = cell, Edge = edge, Badge = badge }
end
hudFrame.OnLayout(function()
	for _, cell in cells do
		placeCell(cell.Button)
	end
end)

-- The list, the slots and the Invite's lock follow the published gear.
local function refreshGear()
	local gear = SidekickView.Gear(player)
	local rows = {}
	for id in gear do
		local spec = CharacterCatalog.Get(id) -- an id this version does not know cannot be slotted
		if spec then
			table.insert(rows, { Id = id, Spec = spec })
		end
	end
	table.sort(rows, function(a, b)
		return (a.Spec.Name or a.Id) < (b.Spec.Name or b.Id)
	end)
	local seen, names = {}, {}
	for order, row in rows do
		seen[row.Id] = true
		table.insert(names, row.Spec.Name or row.Id)
		cells[row.Id] = cells[row.Id] or newCell(row.Id, row.Spec)
		cells[row.Id].Button.LayoutOrder = order
		setBadge(cells[row.Id].Badge, sidekickHead(gear[row.Id]))
	end
	for id, cell in cells do
		if not seen[id] then
			cell.Button:Destroy()
			cells[id] = nil
		end
	end
	if table.concat(names, "\n") ~= table.concat(cellNames, "\n") then
		cellNames = names
		hudFrame.Relayout() -- the cells' size follows the names they hold
	end
	local kept = {}
	for _, id in picks do
		if seen[id] then
			table.insert(kept, id)
		end
	end
	picks = kept
	drawPicks()
	task.spawn(sendTeam) -- a pick that lost its Sidekick leaves the server's team too

	local locked = #rows == 0 -- READING in UiBossEvent: a Sidekick only in the Bag locks it, the server refuses that join
	teleport.Active = not locked
	AnimeSkin.Button(teleport, "Go")
	if locked then
		teleport.BackgroundColor3 = Palette.Disabled
	end
	inviteHint.Text = locked and LOCKED_TEXT or BossCatalog.Current().InviteHint
end
player:GetAttributeChangedSignal("SidekickGear"):Connect(refreshGear)
player:GetAttributeChangedSignal("SidekickBag"):Connect(refreshGear)
refreshGear()

-- The texts and art built once above, again for the boss now named (the bar title and Bosses line are read each frame).
ReplicatedStorage:GetAttributeChangedSignal("BossEventBoss"):Connect(function()
	local boss = BossCatalog.Current()
	warningLabel.Text = boss.WarningText
	inviteFrame.SetTitle(boss.InviteTitle)
	ragaPortrait.Image = boss.Portrait or ""
	inviteHint.Text = teleport.Active and boss.InviteHint or LOCKED_TEXT
	buildDrops(boss)
end)

-- The Golden King's notice (BOSS_EVENT_SPEC "The Golden King"): the catalog's FortifiedText in the hit header's red, under the
-- bar where the Warning sits, to everyone in the event when BossFortified turns true; gone when it turns false. The Fortified
-- status cell itself follows the player's BossStatus rows, as every status does.
ReplicatedStorage:GetAttributeChangedSignal("BossFortified"):Connect(function()
	local text = BossCatalog.Current().FortifiedText
	if ReplicatedStorage:GetAttribute("BossFortified") == true and text and player:GetAttribute("BossEvent") then
		fortifiedNotice.Text = text
		fortifiedUntil = os.clock() + FORTIFIED_SECONDS
	else
		fortifiedUntil = 0
	end
end)

-- Presses -----------------------------------------------------------------------------------------------------------------
local declinedStart = nil
local promptUntil = 0
local promptText = ""
local busy = false
local bossesOpen = false
local hudClosed = false -- the player closed the team HUD this event: Edit Team reopens it

local function showPrompt(text)
	promptText = text
	promptUntil = os.clock() + PROMPT_SECONDS
end

-- Remotes are found when pressed (UiBossEvent): progression_spy swaps them. showRefusal puts the server's reason in the BossPrompt.
local function ask(remoteName, target, showRefusal)
	if busy then
		return
	end
	busy = true
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild(remoteName)
	local called, ok, message = pcall(remote.InvokeServer, remote)
	busy = false
	if not (called and ok) then
		UiMotion.Shake(target, 6, 0.2)
		UiFeedback.Play("Denied")
		if showRefusal then
			showPrompt(called and tostring(message or "Try again") or "Connection error")
		end
	end
end

teleport.Activated:Connect(function()
	if teleport.Active then
		ask("BossEventTeleport", teleport)
	end
end)
decline.Activated:Connect(function()
	declinedStart = ReplicatedStorage:GetAttribute("BossEventStart")
end)
-- Only opens the popup, in every state: teleporting and spawning are its action's job (owner 2026-11-05).
do -- its own scope: this file is at Luau's limit of locals
	local BossGateConfig = require(shared:WaitForChild("BossGateConfig"))
	local function toggleBosses()
		bossesOpen = not bossesOpen
		if bossesOpen then
			-- Fix pass (lead 2026-12-08, proposed): Bosses switches with the panels, never stacks behind one. Opening it closes the
			-- open panel; a close guard that keeps one (Team's unsaved draft) keeps Bosses shut.
			PanelSwitch.CloseAll()
			if PanelSwitch.AnyOpen() then
				bossesOpen = false
				return
			end
			detailsFor = nil -- opens on the cards
			bossesClosing = false
			bossesPanel.Visible = true
			DojoHandscroll.Open(bossesPanel) -- design doc 4.46: unrolls from its centre, input live
		end
	end
	-- ...and a panel opening closes Bosses for good (it does not come back when that panel closes).
	PanelSwitch.OnChange(function()
		if bossesOpen and PanelSwitch.AnyOpen() then
			bossesOpen = false
			bossesClosing = false
			bossesPanel.Visible = false
		end
	end)
	make("BindableEvent", "ToggleBosses", root, {}).Event:Connect(toggleBosses) -- test seam (ui_fix_pass): the press
	bossButton.Activated:Connect(toggleBosses)
	local function gatePressed(prompt)
		if
			BossGateConfig.PromptOpens(
				prompt,
				bossButton.Visible,
				PanelSwitch.AnyOpen(),
				ReplicatedStorage:GetAttribute(BossGateConfig.OPEN_ATTRIBUTE),
				rebirthBest()
			)
		then
			toggleBosses()
		end
	end
	game:GetService("ProximityPromptService").PromptTriggered:Connect(gatePressed)
	make("BindableEvent", "GatePrompt", root, {}).Event:Connect(gatePressed) -- test seam (UiBossGate): the press
end
bossesClose.Activated:Connect(function()
	bossesOpen = false
end)
PanelFrame.CloseOnOutsideClick(bossesPanel, function()
	bossesOpen = false
end)
for id, e in cards do
	e.Go.Activated:Connect(function()
		if not e.Go.Active then
			UiMotion.Shake(e.Go, 6, 0.2)
			UiFeedback.Play("Denied")
		else
			ask("BossEventTeleport", e.Go, true)
		end
	end)
	e.Details.Activated:Connect(function()
		detailsFor = id
		bossesFrame.Relayout()
	end)
end
detailsBack.Activated:Connect(function()
	detailsFor = nil
end)
bossAction.Activated:Connect(function()
	if not bossAction.Active then
		UiMotion.Shake(bossAction, 6, 0.2)
		UiFeedback.Play("Denied")
	elseif (player:GetAttribute("BossCredit") or 0) >= 1 then
		ask("BossUseCredit", bossAction, true)
	elseif player:GetAttribute("PaidRandomRestricted") == true then
		showPrompt(RESTRICTED_TEXT)
		UiMotion.Shake(bossAction, 6, 0.2)
		UiFeedback.Play("Denied")
	else
		ask("BossBuy", bossAction, true)
	end
end)
leave.Activated:Connect(function()
	ask("BossEventLeave", leave)
end)
-- Design doc 4.37: closes only with a team to run. Red text, fading, otherwise.
local warningFades = {}
hudClose.Activated:Connect(function()
	if #picks > 0 then
		hudClosed = true
		ask("BossEventPrepRun", hudClose)
		return
	end
	UiMotion.Shake(hudClose, 6, 0.2)
	UiFeedback.Play("Denied")
	for _, fade in warningFades do
		fade:Cancel()
	end
	local stroke = teamWarning.ThemeStroke
	teamWarning.TextTransparency, stroke.Transparency = 0, 0
	teamWarning.Visible = true
	local info = TweenInfo.new(TEAM_WARNING_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	warningFades = {
		TweenService:Create(teamWarning, info, { TextTransparency = 1 }),
		TweenService:Create(stroke, info, { Transparency = 1 }),
	}
	for _, fade in warningFades do
		fade:Play()
	end
	warningFades[1].Completed:Connect(function(state)
		if state == Enum.PlaybackState.Completed then
			teamWarning.Visible = false
		end
	end)
end)
editTeam.Activated:Connect(function()
	hudClosed = false
	UiMotion.Pop(hud)
end)

-- Follows the server ------------------------------------------------------------------------------------------------------
local wasLive = false
local wasFight = false
local teamKey = nil
local warningUntil = 0
local stopFlash = nil
local stopPulse = nil
local pulsing = false
local invitedStart = nil
local inviteUntil = 0

local function clockText(seconds)
	local whole = math.ceil(math.max(0, seconds))
	return string.format("%d:%02d", whole // 60, whole % 60)
end

local statusRaw = nil
local statusRows = {} -- id -> { EndsAt, Count }

-- One cell per active effect, each gone at its own EndsAt, on this client's clock of the server's time. A row with no EndsAt shows until it goes.
local function drawStatus()
	local raw = player:GetAttribute("BossStatus")
	if raw ~= statusRaw then
		statusRaw = raw
		statusRows = {}
		local ok, rows = pcall(HttpService.JSONDecode, HttpService, raw or "[]")
		for _, row in ok and rows or {} do
			statusRows[row.Id] = row
		end
	end
	for id, cell in statusCells do
		local row = statusRows[id]
		local left = row and row.EndsAt and row.EndsAt - workspace:GetServerTimeNow()
		cell.Frame.Visible = row ~= nil and (left == nil or left > 0)
		cell.Left.Text = left and left > 0 and math.ceil(left) .. "s" or ""
		cell.Stack.Visible = row ~= nil and (row.Count or 1) > 1
		cell.Stack.Text = cell.Stack.Visible and "x" .. row.Count or ""
	end
end

-- Phase 2's rates, top to bottom one row at a time from the moment the bar is full (BOSS_EVENT_SPEC "Phase 2"). From time alone, so a late
-- view has them all, and stage 1 has Phase 1's.
local function drawDrops(stage, now)
	local schedule = ReplicatedStorage:GetAttribute("BossScheduleStart")
	local since = stage == 2 and schedule and now - schedule - Cfg.IntroSeconds or -1
	local final = since < 0 and 0 or UiMotion.Reduced() and #dropRows or math.floor(since / CASCADE_GAP) + 1
	for i, row in dropRows do
		local text = dropTexts[row][i <= final and 2 or 1]
		if row.Text ~= text then
			row.Text = text
			if i <= final then
				UiMotion.Pop(row)
			end
		end
	end
end

local function endWarning()
	warningUntil = 0
	if stopFlash then
		stopFlash()
		stopFlash = nil
	end
end

-- The roll tutorial and the starter popup dim the screen and take the clicks: from the pick until AUTO's closing animation ends.
local function tutorialActive()
	local tutorial = playerGui:FindFirstChild("AutoRollTutorial")
	return player:GetAttribute("NeedsStarter") == true
		or (tutorial ~= nil and tutorial.Enabled)
		or (tutorial ~= nil and player:GetAttribute("AutoRoll") == false and (player:GetAttribute("Rolls") or 0) == 0)
end

-- The button shows to everyone outside the arena; the popup's rows follow the event. Read afresh at each call (UiBossPaid).
local function drawBossButton(phase, inEvent, joinable)
	-- DD 4.33: the Upgrades tree hides the HUD buttons while open, this column too (fix pass: its zoom buttons sat on Team)
	local shown = not inEvent and not tutorialActive() and not PanelSwitch.IsOpen("Upgrades")
	if joinable ~= pulsing then
		pulsing = joinable
		if stopPulse then
			stopPulse()
			stopPulse = nil
		end
		if joinable then
			local stopSize = UiMotion.Pulse(bossButton.PulseScale, { Scale = PULSE_SCALE }, PULSE_PERIOD)
			local stopGlow = UiMotion.Pulse(bossGlow, { Thickness = GLOW_THICK }, PULSE_PERIOD)
			stopPulse = function()
				stopSize()
				stopGlow()
			end
		end
	end
	-- hidden until rebirth 1 (owner 2026-11-20, design doc 4.36); Team keeps its place
	bossButton.Visible = shown and rebirthBest() >= SidekickConfig.HudFromRebirth
	teamButton.Visible = shown -- the second column shows and hides as one (design doc 4.40)
	bossesOpen = bossesOpen and shown
	if bossesOpen and not PanelSwitch.AnyOpen() then
		bossesClosing = false
		bossesPanel.Visible = true
	elseif not bossesOpen and bossesPanel.Visible and not bossesClosing then
		-- Design doc 4.46: closed by its X, an outside click or the button, it rolls up first; a panel opening hides it at once.
		bossesClosing = true
		DojoHandscroll.Close(bossesPanel, function()
			bossesClosing = false
			bossesPanel.Visible = false
		end)
	elseif bossesOpen then
		bossesPanel.Visible = false
	end
	if not bossesPanel.Visible or bossesClosing then
		return
	end
	local active = phase ~= nil
	local armed = teleport.Active -- has a Sidekick: both Go and the spawn need one
	local now = workspace:GetServerTimeNow()
	-- The live boss's card is large; with no event, the next boss's (nil or unknown: BossCatalog.Default).
	local large = active and BossCatalog.Current().Id
		or BossCatalog.Get(ReplicatedStorage:GetAttribute("BossEventNextBoss")).Id
	if large ~= largeId then
		largeId = large
		bossesFrame.Relayout()
	end
	local nextAt = ReplicatedStorage:GetAttribute("BossEventNextAt")
	local endsAt = ReplicatedStorage:GetAttribute("BossEventEndsAt")
	local start = ReplicatedStorage:GetAttribute("BossEventStart")
	local left = endsAt and endsAt - now or start and Cfg.TotalSeconds - (now - start) or 0
	for id, e in cards do
		local state = id ~= large and "Other" or active and "Live" or "Next"
		if e.Card:GetAttribute("State") ~= state then
			e.Card:SetAttribute("State", state)
			e.Card:SetAttribute("Large", id == large)
			AnimeSkin.Card(e.Card, state == "Live" and AnimeSkin.Tint.Default or AnimeSkin.Tint.Muted)
			e.Tag.Visible = state ~= "Other"
			e.Tag.Text = state == "Live" and "LIVE" or "NEXT"
			e.Tag.BackgroundColor3 = state == "Live" and LIVE_TAG or NEXT_TAG
			e.Go.Visible = state == "Live"
			e.Rewards.Visible = state ~= "Other"
			e.Dim.Visible = state == "Other"
			e.PillFill.Visible = state == "Live"
		end
		local words = state == "Other" and OTHER_TEXT
			or state == "Live" and clockText(left) .. " left"
			or nextAt and "Next event in " .. clockText(nextAt - now)
			or ""
		e.Pill.Text, e.PillText.Text = words, words
		if state == "Live" then
			e.PillFill.Size = UDim2.fromScale(math.clamp(left / Cfg.TotalSeconds, 0, 1), 1)
			e.Go.Active = joinable and armed
			AnimeSkin.Button(e.Go, "Go")
			if not e.Go.Active then
				e.Go.BackgroundColor3 = Palette.Disabled
			end
		end
	end
	cardsFrame.Visible = detailsFor == nil
	spawnBox.Visible = detailsFor == nil
	bossAction.Visible = detailsFor == nil
	bossDetails.Visible = detailsFor ~= nil
	spawnBusy.Visible = active
	bossNext.Visible = not active
	local steady = ""
	if active then
		bossAction.Text = "Spawn boss"
		bossAction.Active = false
		AnimeSkin.Button(bossAction, "Go")
		bossAction.BackgroundColor3 = Palette.Disabled
		steady = not joinable and CLOSED_TEXT or not armed and LOCKED_TEXT or "" -- about the card's Go
		bossNext.Text = ""
		bossesFrame.Footer("")
	else
		local sale = Monetization.BossSpawn
		local credit = (player:GetAttribute("BossCredit") or 0) >= 1
		local restricted = player:GetAttribute("PaidRandomRestricted") == true -- pressable: the press shows the error
		local buyable = armed and (restricted or sale.ProductId > 0)
		bossAction.Text = credit and "Spawn boss (ready)"
			or sale.ProductId > 0 and ("Spawn boss %d R$"):format(sale.Robux)
			or "Coming soon"
		bossAction.Active = armed and (credit or buyable)
		-- Active is armed and (credit or buyable): an inactive action is the Disabled grey.
		AnimeSkin.Button(bossAction, not credit and buyable and "Danger" or "Go")
		if not bossAction.Active then
			bossAction.BackgroundColor3 = Palette.Disabled
		end
		steady = not armed and LOCKED_TEXT or ""
		bossNext.Text = nextAt and "Next event in " .. clockText(nextAt - now) or ""
		bossesFrame.Footer(bossNext.Text)
	end
	local passing = os.clock() < promptUntil
	bossPrompt.Text = passing and promptText or steady
	bossPrompt.Visible = bossPrompt.Text ~= "" and detailsFor == nil
end

local function render()
	local phase = ReplicatedStorage:GetAttribute("BossEventPhase")
	local inEvent = player:GetAttribute("BossEvent") == true
	local live = phase ~= nil or inEvent
	if not live and not wasLive then
		drawBossButton(phase, inEvent, false)
		return
	end
	wasLive = live

	local start = ReplicatedStorage:GetAttribute("BossEventStart")
	local elapsed = start and workspace:GetServerTimeNow() - start or 0
	local panelOpen = PanelSwitch.AnyOpen()
	local inFight = inEvent and phase == "Fight"
	layout()

	local key = inEvent and start or nil
	if key ~= teamKey then
		teamKey = key
		-- Opens on the last event's team, as the server's join does (design doc 4.37); with none, the slots start empty.
		local gear = SidekickView.Gear(player)
		picks = {}
		for _, id in string.split(inEvent and player:GetAttribute("LastBossTeam") or "", ",") do
			if gear[id] and CharacterCatalog.Get(id) and #picks < #slots and not table.find(picks, id) then
				table.insert(picks, id)
			end
		end
		confirmed, sentKey = table.clone(picks), table.concat(picks, ",")
		hudClosed = false
		drawPicks()
	end

	-- Flashes on the spawn and for each player who joins after it, not on an HP change.
	if inFight ~= wasFight then
		wasFight = inFight
		endWarning()
		if inFight then
			bar.Visible = true
			UiMotion.Pop(bar)
			warningUntil = os.clock() + WARNING_SECONDS
			local stopText = UiMotion.Pulse(warningLabel, { TextTransparency = 1 }, FLASH_PERIOD)
			local stopStroke = UiMotion.Pulse(warningStroke, { Transparency = 1 }, FLASH_PERIOD)
			stopFlash = function()
				stopText()
				stopStroke()
			end
			UiFeedback.Play("ToastHigh") -- sound only: the bar's Pop and the flash are the motion
		end
	end
	if warningUntil > 0 and os.clock() >= warningUntil then
		endWarning()
	end

	local joinable = phase ~= nil
		and not inEvent
		and elapsed < Cfg.JoinSeconds
		and ReplicatedStorage:GetAttribute("BossEventStage") ~= 2 -- Phase 1's defeat closes teleporting (design doc 4.37)
		and not tutorialActive()
	-- Once per event, for its own seconds: after that the Bosses popup carries teleporting.
	if joinable and invitedStart ~= start then
		invitedStart = start
		inviteUntil = os.clock() + Cfg.InviteSeconds
		invite.Visible = declinedStart ~= start
		UiMotion.Pop(invite)
		if invite.Visible then
			WorldAudio.Play("BossInvite") -- sound only: the Pop above is the motion
		end
	elseif not joinable or declinedStart == start or os.clock() >= inviteUntil then
		invite.Visible = false
	end

	drawBossButton(phase, inEvent, joinable)
	hud.Visible = inEvent and phase == "Prep" and not hudClosed and not panelOpen
	editTeam.Visible = inEvent and phase == "Prep" and hudClosed and not panelOpen
	bar.Visible = inFight
	dropList.Visible = false -- owner 2026-11-11: hidden for now (BOSS_EVENT_SPEC "Drop list"); still built for its return
	fortifiedNotice.Visible = inFight and os.clock() < fortifiedUntil and not panelOpen
	warning.Visible = inFight and warningUntil > 0 and not panelOpen and not fortifiedNotice.Visible -- the notice takes its place
	leave.Visible = inEvent and phase ~= nil and not panelOpen

	-- From the server's end time, so a late view is as far along. Past it, full at 1 until the server revives the team.
	local now = workspace:GetServerTimeNow()
	local screamEnds = ReplicatedStorage:GetAttribute("BossScreamEndsAt")
	local screamLeft = type(screamEnds) == "number" and screamEnds > now and screamEnds - now or nil
	local waitEnds = player:GetAttribute("BossWaitEndsAt")
	exhausted.Visible = inEvent and type(waitEnds) == "number" and not screamLeft
	if exhausted.Visible then
		local left = waitEnds - now
		-- 8.5 until the first whole second is reached, then by whole seconds.
		exhaustedCount.Text = left > math.floor(Cfg.RefillWaitSeconds) and tostring(Cfg.RefillWaitSeconds)
			or tostring(math.max(1, math.ceil(left)))
		loadingFill.Size = UDim2.fromScale(math.clamp(1 - left / Cfg.RefillWaitSeconds, 0, 1), 1)
	end

	if invite.Visible then
		inviteCountdown.Text = clockText(Cfg.JoinSeconds - elapsed)
	end
	if hud.Visible then
		hudCountdown.Text = clockText(Cfg.PrepSeconds - elapsed)
		teamDamage.Text = "Team damage: " .. HudFormat.SpeedText(player:GetAttribute("BossTeamDamage"))
		local total = 0
		for i in picks do
			total += player:GetAttribute("BossTeamStamina" .. i) or 0
		end
		avgStamina.Text = #picks > 0 and string.format("Average stamina: %.1f s", total / #picks)
			or "Average stamina: -"
	end
	if bar.Visible then
		local hp = ReplicatedStorage:GetAttribute("BossEventHp") or 0
		local max = ReplicatedStorage:GetAttribute("BossEventMaxHp") or 0
		-- Left to right over the intro, from the server's start: a late joiner sees the same width as everyone.
		local intro = UiMotion.Reduced() and 1 or math.clamp((elapsed - Cfg.PrepSeconds) / Cfg.RiseSeconds, 0, 1)
		local width = max > 0 and math.clamp(hp / max, 0, 1) * intro or 0
		-- The scream fills the new bar from empty, from its end time, for a late view too.
		fill.Size = UDim2.fromScale(screamLeft and math.clamp(1 - screamLeft / Cfg.ScreamSeconds, 0, 1) or width, 1)
		barValue.Text = HudFormat.Commas(math.ceil(hp)) .. "/" .. HudFormat.Commas(math.ceil(max))
		local endsAt = ReplicatedStorage:GetAttribute("BossEventEndsAt")
		bossTimer.Text = clockText(endsAt and endsAt - now or Cfg.TotalSeconds - elapsed)
		local boss = BossCatalog.Current()
		-- A one-stage boss has no Phase 2: no red title, no spill of Phase 2's rates.
		local stage = boss.Stages > 1 and ReplicatedStorage:GetAttribute("BossEventStage") or 1
		barTitle.Text = stage == 2 and TITLE_STAGE_2 or boss.Name
		barTitle.TextColor3 = stage == 2 and TITLE_STAGE_2_COLOR or Palette.White
		local minionHp = ReplicatedStorage:GetAttribute("BossMinionHp")
		minionBar.Visible = minionHp ~= nil
		trackDim.Visible = minionHp ~= nil
		barTitle.TextTransparency = minionHp and 0.4 or 0
		if minionHp then
			local minionMax = ReplicatedStorage:GetAttribute("BossMinionMaxHp") or 0
			minionFill.Size = UDim2.fromScale(minionMax > 0 and math.clamp(minionHp / minionMax, 0, 1) or 0, 1)
			minionValue.Text = HudFormat.Commas(math.ceil(minionHp)) .. "/" .. HudFormat.Commas(math.ceil(minionMax))
			minionTitle.Text = boss.Minion and boss.Minion.Name or ""
		end
		drawDrops(stage, now)
		drawStatus()
	end
end

RunService.Heartbeat:Connect(render)
ReplicatedStorage:GetAttributeChangedSignal("BossScreamEndsAt"):Connect(render) -- the fill is low from the scream's first frame
