--!nonstrict
-- Team toasts (docs/TEAM_AND_STAMINA_SPEC.md "Swap" / "Run end by exhaustion"), display only: "<Name> TAG IN!" when
-- the next slot takes over and "TEAM EXHAUSTED +$X" with the per-distance share paid into Money, from Remotes.RunEvent;
-- "TRAVEL FAILED, TRY AGAIN" when a world trip fails (Server/WorldTravel).
-- shortcut: plain text toast, no swap VFX; upgrade with the art pass.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterCatalog = require(shared.CharacterCatalog)
local HudFormat = require(shared.HudFormat)
local UiMotion = require(script.Parent:WaitForChild("UiMotion"))
local WorldAudio = require(script.Parent:WaitForChild("WorldAudio"))
-- design doc 4.57: whether the relay's card replaces solo-run feedback now (Client/RelayRun.Suppresses; while a relay
-- runs, or its card shows). If RelayRun is missing (10 s) or fails to load, a running relay alone counts.
local okRelay, RelayRun = pcall(function()
	return require(script.Parent:WaitForChild("RelayRun", 10))
end)
local function relaySuppresses()
	if okRelay and type(RelayRun) == "table" and type(RelayRun.Suppresses) == "function" then
		return RelayRun.Suppresses()
	end
	return Players.LocalPlayer:GetAttribute("RelayState") == "Running"
end

local gui = Instance.new("ScreenGui")
gui.Name = "TeamToast"
gui.ResetOnSpawn = false
gui.DisplayOrder = 4
local toast = Instance.new("TextLabel")
toast.Name = "Toast"
toast.AnchorPoint = Vector2.new(0.5, 0.5)
local HOME = UDim2.fromScale(0.5, 0.38) -- below the biome and bonus popups (0.22, 0.3)
toast.Position = HOME
toast.Size = UDim2.fromOffset(520, 48)
-- Design doc 4.46: a lacquer plate with a gold rim (kit.css .lacq), gold words in the button face.
local D = require(script.Parent:WaitForChild("AnimeSkin")).Dojo
D.Lacquer(toast)
toast.TextSize = 30
toast:SetAttribute("DojoTextColor", D.Colors.Gold)
D.Text(toast, "Item")
toast.Visible = false
toast.Parent = gui
local function fitPlate()
	toast.Size = UDim2.fromOffset(math.max(160, toast.TextBounds.X + 56), 48)
end
toast:GetPropertyChangedSignal("TextBounds"):Connect(fitPlate)
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local shown = 0
local function show(text, seconds)
	shown += 1
	local mine = shown
	toast.Text = text
	toast.Position = HOME
	-- Design doc 4.20: slides and fades in, holds, fades out.
	UiMotion.Fade(toast, true)
	UiMotion.SlideIn(toast, Vector2.new(0, 12), 0.2)
	task.delay(seconds, function()
		if shown == mine then
			UiMotion.Fade(toast, false)
		end
	end)
end

-- Another client script's short notice: it sets this gui's Message attribute (Client/TeamHud, the minibar in an event).
gui:GetAttributeChangedSignal("Message"):Connect(function()
	local text = gui:GetAttribute("Message")
	if type(text) == "string" and text ~= "" then
		show(text, 2)
		gui:SetAttribute("Message", nil) -- the same notice again still shows
	end
end)

local function onRunEvent(ev)
	if type(ev) ~= "table" then
		return
	end
	if ev.Kind == "Swap" then
		local spec = CharacterCatalog.Get(ev.To)
		show((spec and spec.Name or "Next runner") .. " TAG IN!", 1.5)
	elseif ev.Kind == "Exhausted" and not relaySuppresses() then
		-- design doc 4.57: while a relay runs its result card replaces this toast; a Lobby player's solo run keeps it
		-- (lead 2026-12-16)
		show("TEAM EXHAUSTED  +" .. HudFormat.MoneyText(tonumber(ev.Banked) or 0), 3)
	elseif ev.Kind == "TravelFailed" then -- Server/WorldTravel: the teleport failed, the player stays here
		show("TRAVEL FAILED, TRY AGAIN", 3)
	elseif ev.Kind == "WorldGate" and type(ev.Text) == "string" then -- Server/WorldTravel: why the gate refused
		show(ev.Text, 3)
		WorldAudio.Play("WorldGateLocked", toast) -- AUDIO_SPEC 4.5
	end
end
ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RunEvent").OnClientEvent:Connect(onRunEvent)
-- Studio-only test seam (UiTest/UiRelayRun): TeamToast/RunEventTest (BindableEvent) passes a fake RunEvent to the same
-- handler, as BackpackUi's TabTest. Studio only.
if game:GetService("RunService"):IsStudio() then
	local seam = Instance.new("BindableEvent")
	seam.Name = "RunEventTest"
	seam.Parent = gui
	seam.Event:Connect(onRunEvent)
end
