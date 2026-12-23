--!nonstrict
-- The hub's prompts on the client (Sakura Dojo Hub, owner 2026-11-30: design doc 4.43 items 5, 6 and 8; WRS 4.5;
-- docs/HUB_BUILD_CONTRACT.md). Server/HubPrompts decides every press and sends Remotes.HubPrompt to that player; this only
-- opens what it is told (PanelSwitch; the Market on the tab it names) or shows the denied text for a moment. It never decides
-- eligibility. The Bosses popup is Client/BossEventUi's own: it opens on the same rule from the replicated RebirthBest (design doc 4.52)
-- (BossGateConfig.PromptOpens), so "Bosses" needs nothing here. A denial right after this player pressed the boss gate's
-- prompt plays WorldGateLocked (AUDIO_SPEC 4.5; the answer does not name its prompt, the press does).
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PanelSwitch = require(script.Parent:WaitForChild("PanelSwitch"))
local WorldAudio = require(script.Parent:WaitForChild("WorldAudio"))
local GateConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BossGateConfig"))
local UiTheme = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiTheme"))

local SHOW = 2.5 -- seconds the denied text stays (proposed)
local DISPLAY_ORDER = 60 -- over the HUD and panels, under the read-only notice (63)
local TOP = 120 -- px from the top (under the top bar and the HUD row; proposed)
-- The Market's tab names (HubLayout.Prompts Tab) -> MarketUi's kinds
local MARKET_KIND = { Potions = "Potion", Trails = "Trail", Auras = "Aura" }
local GATE_ANSWER = 2 -- s: a denial this soon after the gate's press is the gate's (proposed)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local plate, label, shownAt = nil, nil, 0
local function denied(text)
	if not plate or not plate.Parent then
		local gui = Instance.new("ScreenGui")
		gui.Name = "HubPromptNotice"
		gui.ResetOnSpawn = false
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = DISPLAY_ORDER
		plate = Instance.new("Frame")
		plate.Name = "Plate"
		plate.AnchorPoint = Vector2.new(0.5, 0)
		plate.Position = UDim2.new(0.5, 0, 0, TOP)
		plate.Size = UDim2.fromOffset(360, 52)
		UiTheme.Plate(plate, UiTheme.Palette.Danger)
		label = Instance.new("TextLabel")
		label.Name = "Text"
		label.BackgroundTransparency = 1
		label.Size = UDim2.fromScale(1, 1)
		label.Font = UiTheme.Font
		label.TextScaled = true
		label.TextColor3 = Color3.new(1, 1, 1)
		label.Parent = plate
		plate.Parent = gui
		gui.Parent = playerGui
	end
	label.Text = text
	plate.Visible = true
	local at = os.clock()
	shownAt = at
	task.delay(SHOW, function()
		if shownAt == at and plate then
			plate.Visible = false
		end
	end)
end

local gatePressAt = -math.huge
ProximityPromptService.PromptTriggered:Connect(function(prompt)
	if prompt.Name == GateConfig.PROMPT then
		gatePressAt = os.clock()
	end
end)

local function open(result)
	if type(result) ~= "table" then
		return
	end
	if type(result.Denied) == "string" then
		denied(result.Denied)
		if os.clock() - gatePressAt <= GATE_ANSWER then
			gatePressAt = -math.huge
			WorldAudio.Play("WorldGateLocked", plate)
		end
		return
	end
	local panel = result.Open
	if type(panel) ~= "string" or panel == "Bosses" then
		return
	end
	if panel == "Market" and result.Tab then
		-- MarketUi reads this attribute on its ScreenGui when it is shown (lead: MarketUi selects that kind)
		local market = playerGui:FindFirstChild("MarketUi")
		if market then
			market:SetAttribute("OpenTab", MARKET_KIND[result.Tab] or result.Tab)
		end
	end
	if not PanelSwitch.IsOpen(panel) then
		PanelSwitch.Action(panel)
	end
end

local remotes = ReplicatedStorage:WaitForChild("Remotes")
remotes:WaitForChild("HubPrompt").OnClientEvent:Connect(open)
