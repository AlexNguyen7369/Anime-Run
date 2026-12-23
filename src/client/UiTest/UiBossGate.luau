--!nonstrict
-- ui_boss_gate: the boss gate's client half (WORLD_REDESIGN_SPEC 4.2), Client/BossGateView and the prompt in Client/BossEventUi
-- (its GatePrompt bindable stands in for the press). A client-only gate stands in while the suite runs, with
-- BossGateConfig.LIVE on for this client; the switch, attributes and gate are put back at the end.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local CollectionService = game:GetService("CollectionService")
local Config = require(Shared:WaitForChild("BossGateConfig"))
local SpawnArea = require(Shared:WaitForChild("SpawnArea"))

local WAIT = 1 -- s: the popup's unroll or roll-up has finished

local Module = {}

function Module.Build(h)
	local scenarios = {}
	local player = Players.LocalPlayer
	local function ok(res, name, value)
		h.check(res, name, value, true, value == true)
	end

	function scenarios.ui_boss_gate(res)
		local root = player:WaitForChild("PlayerGui"):FindFirstChild("RacerBossEvent")
		local panel = root and root:FindFirstChild("BossesPanel")
		local press = root and root:FindFirstChild("GatePrompt")
		ok(res, "popup_exists", panel ~= nil)
		ok(res, "press_seam_exists", press ~= nil)
		local area = workspace:FindFirstChild("SpawnArea")
		if area then -- the hub can be streamed out
			ok(res, "gate_follows_live", (area:FindFirstChild("BossGate") ~= nil) == Config.LIVE)
		end
		if not (panel and press) then
			return
		end
		-- the gate's prompt needs rebirth 2 (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" item 8; Shared/HubLayout
		-- Eligibility.BossGate); the Bosses button keeps HudFromRebirth
		local hubOk, HubLayout = pcall(function()
			return require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("HubLayout", 5))
		end)
		local need = hubOk and type(HubLayout) == "table" and HubLayout.Eligibility and HubLayout.Eligibility.BossGate
			or 2
		local wasLive, wasOpen = Config.LIVE, ReplicatedStorage:GetAttribute(Config.OPEN_ATTRIBUTE)
		local wasRebirth, wasBest = player:GetAttribute("RebirthLevel"), player:GetAttribute("RebirthBest")
		-- the prompt opens the popup only with the Bosses button shown, which the starter pick and the roll tutorial hide: the
		-- isolated test save is put past them on the server (UiTestSetup boss_ui_gear:0, as UiBossPaid; NeedsStarter off, a
		-- roll, the HUD unlocked) and put back with restore:boss_ui at the end
		local geared, gearErr = h.requestSetup("boss_ui_gear:0")
		h.check(res, "setup_boss_ui_gear", geared and "ok" or tostring(gearErr), "ok", geared == true)
		local deadline = os.clock() + 5
		while player:GetAttribute("NeedsStarter") == true and os.clock() < deadline do
			task.wait(0.1)
		end
		task.wait(0.5) -- the Bosses button redraws
		Config.LIVE = true
		local gate = SpawnArea.BossGate(CFrame.new(0, -200, 0)) -- far under the map
		gate.Parent = workspace
		local done, err = pcall(function()
			local prompt = gate:FindFirstChild(Config.PROMPT, true)
			local function state(open, rebirth)
				ReplicatedStorage:SetAttribute(Config.OPEN_ATTRIBUTE, open)
				-- the gate reads the highest rebirth (design doc 4.52, RebirthConfig.Best): both at the level under test
				player:SetAttribute("RebirthBest", rebirth)
				player:SetAttribute("RebirthLevel", rebirth)
				task.wait(0.2)
			end
			local function shows(tag)
				local seen = 0
				for _, part in CollectionService:GetTagged(tag) do
					seen += part:IsDescendantOf(gate) and part.Transparency == 0 and 1 or 0
				end
				return seen > 0
			end
			local function presses(p)
				press:Fire(p)
				task.wait(WAIT)
				return panel.Visible
			end
			ok(res, "starts_closed_popup", not panel.Visible)
			-- no event, rebirth 2: the doors show closed and the press opens the Bosses popup all the same (owner 2026-11-30,
			-- design doc 4.43 item 9 / WRS 4.5 "Build answers" 2; BossGateConfig.PromptOpens); a second press closes it.
			-- Was closed_press_does_nothing (the popup only in the event window).
			state(false, need)
			ok(res, "closed_doors", shows(Config.CLOSED_TAG) and not shows(Config.OPEN_TAG))
			ok(res, "closed_press_opens_bosses", presses(prompt))
			ok(res, "closed_second_press_closes_it", not presses(prompt))
			-- below rebirth 2, event open: the gate looks open for everyone (owner 2026-12-02), its prompt still denies
			state(true, need - 1)
			ok(res, "below_rebirth_looks_open", shows(Config.OPEN_TAG) and not shows(Config.CLOSED_TAG))
			state(true, 0)
			ok(res, "rebirth_0_looks_open", shows(Config.OPEN_TAG) and not shows(Config.CLOSED_TAG))
			state(true, need - 1)
			ok(res, "below_rebirth_press_does_nothing", not presses(prompt))
			state(true, need)
			ok(res, "open_fire", shows(Config.OPEN_TAG) and not shows(Config.CLOSED_TAG))
			local other = Instance.new("ProximityPrompt")
			other.Name = Config.GUIDE_PROMPT
			other.Parent = gate.PrimaryPart
			ok(res, "other_prompt_does_nothing", not presses(other))
			Config.LIVE = false
			ok(res, "off_press_does_nothing", not presses(prompt))
			Config.LIVE = true
			ok(res, "open_press_opens_bosses", presses(prompt))
			ok(res, "second_press_closes_it", not presses(prompt)) -- as the button
		end)
		-- the popup closed at the end, whatever failed above (a press toggles it, as the button)
		if panel.Visible then
			Config.LIVE = true
			player:SetAttribute("RebirthBest", need)
			player:SetAttribute("RebirthLevel", need)
			press:Fire(gate:FindFirstChild(Config.PROMPT, true))
			task.wait(WAIT)
		end
		gate:Destroy()
		Config.LIVE = wasLive
		h.requestSetup("restore:boss_ui")
		ReplicatedStorage:SetAttribute(Config.OPEN_ATTRIBUTE, wasOpen)
		player:SetAttribute("RebirthLevel", wasRebirth)
		player:SetAttribute("RebirthBest", wasBest)
		h.check(res, "completed", done and "ok" or tostring(err), "ok", done)
	end

	return { Scenarios = scenarios }
end

return Module
