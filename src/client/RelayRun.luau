--!nonstrict
-- Relay run, in-run client (design doc 4.57, docs/RELAY_SPEC.md 2 steps 3-5 and 6). Display only: the server owns the
-- relay and every number. From the contract's LocalPlayer attributes (RelayState, RelayLeg, RelayLegs, RelayActive)
-- and the Remotes.Relay messages Handoff and Result it draws:
--   Banner  "LEG n of m — <name>" at the top of the panel band while RelayState is "Running" (spec 2 step 3)
--   Flash   a 1 s hand-off flash at each hand-off after the first; display only, nothing waits for it (4.57 (a))
--   Result  the end card: YOU'RE OUT (Result.Out), RELAY ENDED (Result.Failed), RELAY LOST or RELAY COMPLETE; tracks
--           won, money banked; it hides by itself and dims the world while it shows (4.42, spec 8). While the relay
--           runs or this card shows (Suppresses()) there is no LoserScreen (Client/NpcRacerView), no TEAM EXHAUSTED
--           toast (Client/TeamToast) and no ghost (Client/GhostRun, 4.54); in a Lobby they all show for solo runs
-- FollowUserId() tells Client/RunnerView whose drawn runner the race camera (4.12) follows during a relay. OnMessage is
-- also the Studio test seam (UiTest/UiRelayRun): the server is built in parallel from the same contract. Sizes, colours
-- and times are **proposed** (RELAY_SPEC 2).
-- Nothing here is Active or a button, so no input is ever taken.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HudFormat = require(Shared:WaitForChild("HudFormat"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))
local PanelBand = require(script.Parent:WaitForChild("PanelBand"))
local PanelSwitch = require(script.Parent:WaitForChild("PanelSwitch"))
local UiMotion = require(script.Parent:WaitForChild("UiMotion"))
local UiFeedback = require(script.Parent:WaitForChild("UiFeedback"))
local AnimeSkin = require(script.Parent:WaitForChild("AnimeSkin"))
local Dojo = AnimeSkin.Dojo

local player = Players.LocalPlayer
local RelayRun = {}

RelayRun.BANNER_FORMAT = "LEG %d of %d — %s" -- RELAY_SPEC 2 step 3
RelayRun.UNKNOWN_NAME = "Racer" -- a runner no longer in the server
RelayRun.TITLE_WON = "RELAY COMPLETE"
RelayRun.TITLE_LOST = "RELAY LOST"
RelayRun.TITLE_FAILED = "RELAY ENDED" -- Result.Failed: a track build failure, or no player could be seated (RELAY_SPEC 6) (lead 2026-12-16, proposed)
RelayRun.TITLE_OUT = "YOU'RE OUT" -- Result.Out: taken out (Stop, death or Leave) while the others run on (proposed)
RelayRun.WON_FORMAT = "Tracks won: %d"
RelayRun.BANKED_FORMAT = "Banked: %s"
RelayRun.FLASH_SECONDS = 1 -- design doc 4.57 (a)
RelayRun.RESULT_SECONDS = 6 -- proposed

-- Design doc 4.42 text sizes (fixed, AnimeSkin.Size): Title 38 and Section 26 with the dark outline, Body 16 with none. The layout scale
-- never goes under MIN_SCALE, so the body stays over 13 px and the outlined text over 16 px on a phone.
local SECTION, BODY, FLASH_TEXT = AnimeSkin.Size.Section, AnimeSkin.Size.Body, AnimeSkin.Size.Title
local MIN_SCALE = 0.82
local BANNER_MIN_W, BANNER_H, BANNER_PAD = 260, 44, 20
local CARD_W, CARD_H = 360, 132
local HEADING_FONT = Enum.Font.PermanentMarker -- UiTheme.Scroll.Heading, as an enum so TextService can measure it

local function make(className, name, parent, props)
	local o = Instance.new(className)
	o.Name = name
	for k, v in props do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local playerGui = player:WaitForChild("PlayerGui")
local old = playerGui:FindFirstChild("RelayRun")
if old then
	old:Destroy()
end
-- DisplayOrder 1: under every panel (2 and up, so an open panel covers it), above the world dim (0). The flash's veil
-- is in its own ScreenGui RelayFlash, under everything (see Flash).
local gui = make("ScreenGui", "RelayRun", playerGui, {
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 1,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})

local function text(name, parent, size, font, color, outline)
	local label = make("TextLabel", name, parent, {
		BackgroundTransparency = 1,
		FontFace = font,
		TextSize = size,
		TextColor3 = color,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
		Active = false,
	})
	label:SetAttribute("AnimeRole", outline and "Section" or "Body") -- keeps UiTheme.Apply off the Scroll Dojo fonts
	if outline then
		UiTheme.Stroke(label, 2, Dojo.Colors.LacquerDark) -- design doc 4.42: an outline only at 16 px or more
	end
	return label
end

local function scaled(frame)
	local s = make("UIScale", "FitScale", frame, {})
	return s
end

-- Banner: a lacquer plate with the gold rim (the showdown banner's look), the text centred, sized to it.
local banner = make("Frame", "Banner", gui, {
	AnchorPoint = Vector2.new(0.5, 0),
	Size = UDim2.fromOffset(BANNER_MIN_W, BANNER_H),
	Visible = false,
	Active = false,
})
Dojo.Lacquer(banner)
local bannerScale = scaled(banner)
local bannerText = text("Text", banner, SECTION, UiTheme.Scroll.Heading, Dojo.Colors.Gold, true)
bannerText.Size = UDim2.fromScale(1, 1)

-- Flash: HAND-OFF! at 0.4 height (clear of the HUD columns) over a light full-screen veil, both gone after
-- FLASH_SECONDS. The veil is its own ScreenGui at VEIL_ORDER, under every other ScreenGui (as the world dim): it tints
-- only the world, the same every run, and the HUD, panels and popups stay bright (lead 2026-12-16, option A). Under
-- Reduced Motion the veil does not show, only the text.
local VEIL_ORDER = -2
local oldVeil = playerGui:FindFirstChild("RelayFlash")
if oldVeil then
	oldVeil:Destroy()
end
local veilGui = make("ScreenGui", "RelayFlash", playerGui, {
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = VEIL_ORDER,
})
local veil = make("Frame", "Veil", veilGui, {
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = Color3.new(1, 1, 1),
	BackgroundTransparency = 0.6,
	BorderSizePixel = 0,
	Visible = false,
	Active = false,
})
local flash = text("Flash", gui, FLASH_TEXT, UiTheme.Scroll.Heading, Dojo.Colors.Gold, true)
flash.AnchorPoint = Vector2.new(0.5, 0.5)
flash.Position = UDim2.fromScale(0.5, 0.4)
flash.Size = UDim2.fromOffset(420, 56)
flash.Text = "HAND-OFF!"
flash.Visible = false
flash.ZIndex = 2
local flashScale = scaled(flash)

-- Result card: lacquer plate, title over two body lines.
local card = make("Frame", "Result", gui, {
	AnchorPoint = Vector2.new(0.5, 0.5),
	Size = UDim2.fromOffset(CARD_W, CARD_H),
	Visible = false,
	Active = false,
	ZIndex = 3,
})
Dojo.Lacquer(card)
-- design doc 4.42 "Overlap and dim": the world dim shows for every panel and popup without exception, so it shows while
-- this card does (the standard PanelDim path; lead 2026-12-16)
PanelSwitch.DimWith(card)
local cardScale = scaled(card)
local title = text("Title", card, SECTION, UiTheme.Scroll.Heading, Dojo.Colors.Gold, true)
title.Position, title.Size = UDim2.fromOffset(12, 10), UDim2.new(1, -24, 0, 40)
local won = text("Won", card, BODY, UiTheme.Scroll.BodyBold, Dojo.Colors.Cream, false)
won.Position, won.Size = UDim2.fromOffset(12, 56), UDim2.new(1, -24, 0, 28)
local banked = text("Banked", card, BODY, UiTheme.Scroll.BodyBold, Dojo.Colors.Cream, false)
banked.Position, banked.Size = UDim2.fromOffset(12, 88), UDim2.new(1, -24, 0, 28)
for _, o in { title, won, banked } do
	o.ZIndex = 4
end
bannerText.ZIndex = 2

UiTheme.Apply(gui)

-- The bottom of the compact roll's slot (Client/RollToast "Toast", top centre, a button) in IgnoreGuiInset screen offsets,
-- or nil while there is none. Its slot, not only while it shows: the roll comes and goes with every auto roll, and the
-- banner must not jump each time.
local function rollBottom()
	local rollGui = playerGui:FindFirstChild("RollToast")
	local toast = rollGui and rollGui:FindFirstChild("Toast")
	if not (toast and toast:IsA("GuiObject") and toast.AbsoluteSize.Y > 0) then
		return nil
	end
	-- AbsolutePosition starts below the top bar; both ScreenGuis ignore the inset, so add it back (as Client/PanelBand)
	return toast.AbsolutePosition.Y + GuiService:GetGuiInset().Y + toast.AbsoluteSize.Y
end

-- Layout: the banner at the top of the panel band, the card in its middle (the band is clear of the HUD columns);
-- before the HUD exists, fixed spots. One scale for everything: phones shrink, desktop never grows. On a phone the band
-- starts at the top inset + 8 px, over the compact roll: the banner goes under the roll's slot (RELAY_SPEC 8).
local function layout()
	local size = gui.AbsoluteSize
	if size.X <= 0 or size.Y <= 0 then
		return
	end
	local scale = math.clamp(math.min(1, (size.X - 32) / 520, size.Y / 500), MIN_SCALE, 1)
	bannerScale.Scale, cardScale.Scale, flashScale.Scale = scale, scale, scale
	local measured = TextService:GetTextSize(bannerText.Text, SECTION, HEADING_FONT, Vector2.new(4000, 200))
	local maxW = (size.X - 32) / scale
	banner.Size = UDim2.fromOffset(math.clamp(measured.X + 2 * BANNER_PAD, BANNER_MIN_W, maxW), BANNER_H)
	local left, top, right, bottom
	local ok, l, t, r, b = pcall(PanelBand.Rect)
	if ok and l then
		left, top, right, bottom = l, t, r, b
	end
	if left then
		local cx = (left + right) / 2
		local roll = rollBottom()
		banner.Position = UDim2.fromOffset(cx, math.max(top, roll or top) + 8)
		card.Position = UDim2.fromOffset(cx, (top + bottom) / 2)
	else
		banner.Position = UDim2.fromScale(0.5, 0.16)
		card.Position = UDim2.fromScale(0.5, 0.45)
	end
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
-- The roll's slot moves with the screen and the HUD (Client/RollToast fitCompact): follow it.
task.spawn(function()
	local toast = playerGui:WaitForChild("RollToast"):WaitForChild("Toast")
	toast:GetPropertyChangedSignal("AbsolutePosition"):Connect(layout)
	toast:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	layout()
end)

local function nameOf(userId)
	local p = type(userId) == "number" and Players:GetPlayerByUserId(userId)
	return p and p.DisplayName or RelayRun.UNKNOWN_NAME
end

-- A player whose Result has come (out by Stop, death or Leave, or the end) is done: no banner, no camera follow, until
-- RelayState next changes (lead 2026-12-16, contract detail: "the camera must return to normal for them while the
-- others continue"). The card's title comes from the message (Out, Lost), never from this.
local out = false

-- The banner from the attributes (the server's truth); hidden outside a running relay.
local function refreshBanner()
	local running = player:GetAttribute("RelayState") == "Running" and not out
	local leg, legs = player:GetAttribute("RelayLeg"), player:GetAttribute("RelayLegs")
	if running and type(leg) == "number" and type(legs) == "number" then
		bannerText.Text = RelayRun.BANNER_FORMAT:format(leg, legs, nameOf(player:GetAttribute("RelayActive")))
		layout()
		banner.Visible = true
	else
		banner.Visible = false
	end
end

local flashToken = 0
local flashTween = nil
local function showFlash()
	flashToken += 1
	local token = flashToken
	if flashTween then
		flashTween:Cancel()
	end
	veil.BackgroundTransparency = 0.6
	veil.Visible = not UiMotion.Reduced()
	flash.Visible = true
	if not UiMotion.Reduced() then
		flashTween = TweenService:Create(
			veil,
			TweenInfo.new(RelayRun.FLASH_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ BackgroundTransparency = 1 }
		)
		flashTween:Play()
	end
	task.delay(RelayRun.FLASH_SECONDS, function()
		if token == flashToken then
			flash.Visible = false
			veil.Visible = false
		end
	end)
end

local resultToken = 0
local function showResult(msg)
	resultToken += 1
	local token = resultToken
	-- Out = true: this player was taken out (Stop, death or Leave) while the others run on (lead 2026-12-16 contract)
	-- priority Out > Failed > Lost > Complete (lead 2026-12-16)
	title.Text = msg.Out == true and RelayRun.TITLE_OUT
		or msg.Failed == true and RelayRun.TITLE_FAILED
		or msg.Lost == true and RelayRun.TITLE_LOST
		or RelayRun.TITLE_WON
	won.Text = RelayRun.WON_FORMAT:format(math.max(0, math.floor(tonumber(msg.Won) or 0)))
	banked.Text = RelayRun.BANKED_FORMAT:format(HudFormat.MoneyText(tonumber(msg.Banked) or 0))
	layout()
	card.Visible = true
	task.delay(RelayRun.RESULT_SECONDS, function()
		if token == resultToken then
			card.Visible = false
		end
	end)
end

-- One Remotes.Relay message (RELAY_SPEC 6); the other kinds belong to the lobby UI. Handoff.Leg is the runner's place
-- in the leg order (a skipped leg jumps); RelayLegs counts the players at START. In a relay the Result card stands in
-- for the exhausted popup (the server sends no RunEvent Exhausted).
function RelayRun.OnMessage(msg)
	if type(msg) ~= "table" then
		return
	end
	if msg.Kind == "Handoff" then
		refreshBanner()
		if type(msg.Leg) == "number" and msg.Leg > 1 then
			showFlash()
			UiFeedback.Play("RaceHandOff") -- docs/AUDIO_SPEC.md 4.3
		end
	elseif msg.Kind == "Result" then
		out = true
		flash.Visible = false
		veil.Visible = false
		refreshBanner()
		showResult(msg)
	end
end

-- The userId whose drawn runner the camera follows (RelayActive) while the relay runs; nil otherwise.
function RelayRun.FollowUserId()
	if out or player:GetAttribute("RelayState") ~= "Running" then
		return nil
	end
	local active = player:GetAttribute("RelayActive")
	return type(active) == "number" and active or nil
end

-- Whether the solo-run feedback (the loser screen, the TEAM EXHAUSTED toast, the ghost) stays away: while the relay
-- runs, or while this card shows (a player out, the attributes already cleared). In a relay Lobby the player may still
-- run solo from the pad, so it all shows there (PR #48 review, lead 2026-12-16).
function RelayRun.Suppresses()
	return player:GetAttribute("RelayState") == "Running" or card.Visible
end

-- Hides everything (tests; a fresh relay).
function RelayRun.Reset()
	flashToken += 1
	resultToken += 1
	out = false
	flash.Visible = false
	veil.Visible = false
	card.Visible = false
	refreshBanner()
end

player:GetAttributeChangedSignal("RelayState"):Connect(function()
	out = false -- a new state (the relay over, or a new one) ends being out
	refreshBanner()
end)
for _, name in { "RelayLeg", "RelayLegs", "RelayActive" } do
	player:GetAttributeChangedSignal(name):Connect(refreshBanner)
end
layout()
refreshBanner()

-- The remote comes from the server build (Server/RelayService); wait for it without holding up whoever requires this.
task.spawn(function()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local remote = remotes:WaitForChild("Relay")
	if remote:IsA("RemoteEvent") then
		remote.OnClientEvent:Connect(RelayRun.OnMessage)
	end
end)

return RelayRun
