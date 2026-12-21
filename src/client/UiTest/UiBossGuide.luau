--!nonstrict
-- ui_boss_guide: Client/BossGuideUi (docs/BOSS_GUIDE_SPEC.md). The conversation opens through Workspace.BossGuide's prompt
-- (BossGuideUi's Open bindable stands in for the press), pages with Next, closes with its X and on Done, gives way to any
-- other panel, and changes no player attribute.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("BossGuideConfig"))
local Gate = require(Shared:WaitForChild("BossGateConfig"))
local SidekickConfig = require(Shared:WaitForChild("SidekickConfig"))

local OPEN_WAIT, CLOSE_WAIT = 1, 0.6 -- s: the unroll and the roll-up have finished

local QUIET = 5 -- s without a change before the talk: longer than one auto-roll interval
local SETTLE = 20 -- s at most for that (a run's last payout, a roll already going)
local WATCHED = {
	"Money",
	"Gems",
	"Rolls",
	"RebirthLevel",
	"BossCredit",
	"BossTeam",
	"SidekickBag",
	"Relics",
	"RelicBag",
	"RelicGear",
}

local NAMES = table.clone(WATCHED)
table.insert(NAMES, "leaderstats.Money")
local EXIST = { "leaderstats.Money", "Gems", "Rolls", "RelicBag", "RelicGear" } -- set on every loaded player

local Module = {}

function Module.Build(h)
	local scenarios, after = {}, {}
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local AnimeSkin = require(player.PlayerScripts.Client.AnimeSkin)
	local PanelSwitch = require(player.PlayerScripts.Client.PanelSwitch)
	local function parts()
		local gui = playerGui:FindFirstChild("BossGuideUi")
		return gui, gui and gui:FindFirstChild("Panel")
	end
	local function ok(res, name, value)
		h.check(res, name, value, true, value == true)
	end

	function scenarios.ui_boss_guide(res)
		local gui, panel = parts()
		ok(res, "gui_exists", panel ~= nil)
		local model = workspace:WaitForChild("BossGuide", Config.IsLive() and 10 or 0.1)
		local prompt = model and model:FindFirstChild("TalkBossGuide", true)
		ok(res, "prompt_follows_live", (prompt ~= nil) == Config.IsLive())
		if not panel then
			return
		end
		-- Server setup `quiet` (UiScenarios.Needs): what changes during the talk is then the talk's. Proved first, without it.
		local replicated = os.clock() + 2 -- the setup's attributes may arrive after its answer
		while
			(player:GetAttribute("AutoRoll") ~= false or player:GetAttribute("AutoRacing") == true)
			and os.clock() < replicated
		do
			task.wait(0.1)
		end
		ok(res, "quiet_auto_roll_off", player:GetAttribute("AutoRoll") == false)
		ok(res, "quiet_not_racing", player:GetAttribute("AutoRacing") ~= true)
		local function watched()
			local values = {}
			for _, name in WATCHED do
				values[name] = player:GetAttribute(name)
			end
			local money = player:FindFirstChild("leaderstats") and player.leaderstats:FindFirstChild("Money")
			values["leaderstats.Money"] = money and money.Value
			return values
		end
		local function differences(from)
			local changed, now = {}, watched()
			for _, name in NAMES do
				if now[name] ~= from[name] then
					table.insert(changed, name)
				end
			end
			return table.concat(changed, ",")
		end
		local started, since, base, noise = os.clock(), os.clock(), watched(), ""
		while os.clock() - since < QUIET and os.clock() - started < SETTLE do
			task.wait(0.1)
			local changed = differences(base)
			if changed ~= "" then
				noise, base, since = changed, watched(), os.clock()
			end
		end
		h.check(res, "quiet_without_the_talk", noise, "quiet for " .. QUIET .. " s", os.clock() - since >= QUIET)
		local before = watched()
		local absent = {}
		for _, name in EXIST do
			if before[name] == nil then
				table.insert(absent, name)
			end
		end
		h.check(res, "watched_values_exist", table.concat(absent, ","), "", #absent == 0)
		local wasInEvent = player:GetAttribute("BossEvent")
		ok(res, "starts_closed", not panel.Visible)
		local open = gui:FindFirstChild("Open")
		-- Owner 2026-11-25: below rebirth 1 no prompt and no talk (local level; a stand-in while he is not built). The gate
		-- reads the highest rebirth (design doc 4.52, RebirthConfig.Best of RebirthBest and RebirthLevel), so both go below.
		local level, need = player:GetAttribute("RebirthLevel"), SidekickConfig.HudFromRebirth
		local best = player:GetAttribute("RebirthBest")
		local standIn = nil
		if not prompt then
			standIn = Instance.new("Model")
			standIn.Name = "BossGuide"
			local anchor = Instance.new("Part")
			anchor.Anchored = true
			anchor.CFrame = CFrame.new(0, -200, 0) -- far under the map
			anchor.Parent = standIn
			prompt = Instance.new("ProximityPrompt")
			prompt.Name = Gate.GUIDE_PROMPT
			prompt.Enabled = false
			prompt.Parent = anchor
			standIn.Parent = workspace
		end
		player:SetAttribute("RebirthBest", need - 1)
		player:SetAttribute("RebirthLevel", need - 1)
		task.wait(0.2)
		ok(res, "no_prompt_below_rebirth_1", not prompt.Enabled)
		open:Fire()
		task.wait(OPEN_WAIT)
		ok(res, "no_talk_below_rebirth_1", not panel.Visible)
		player:SetAttribute("RebirthLevel", need)
		task.wait(0.2)
		ok(res, "prompt_from_rebirth_1", prompt.Enabled)
		-- 4.52: after an Ascend (level back to 0) the highest rebirth keeps him talking
		player:SetAttribute("RebirthLevel", 0)
		player:SetAttribute("RebirthBest", need)
		task.wait(0.2)
		ok(res, "prompt_from_rebirth_best_1", prompt.Enabled)
		player:SetAttribute("RebirthBest", best)
		player:SetAttribute("RebirthLevel", level)
		if standIn then
			standIn:Destroy()
		end
		open:Fire()
		task.wait(OPEN_WAIT)
		ok(res, "opens", PanelSwitch.IsOpen("BossGuide"))
		-- Popup layout B, as drawn on this screen
		local g = AnimeSkin.Frames[panel]
		local card, slip = panel:FindFirstChild("Card"), panel:FindFirstChild("Slip")
		local text = panel:FindFirstChild("Line", true)
		ok(res, "layout_b_parts", g ~= nil and card ~= nil and slip ~= nil)
		if g and card and slip then
			h.check(res, "layout_b_frame", g.H, g.Small and 420 or 520, g.H == (g.Small and 420 or 520))
			ok(res, "layout_b_slip_shown", slip.Visible == not g.Small)
			local limit = text:FindFirstChildOfClass("UITextSizeConstraint")
			local want = g.px(g.Small and 34 or 48)
			h.check(res, "layout_b_text", limit and limit.MaxTextSize, want, limit ~= nil and limit.MaxTextSize == want)
			local kanji, sub = panel:FindFirstChild("Kanji"), panel:FindFirstChild("Sub")
			ok(res, "title_kanji", kanji ~= nil and kanji.Visible and kanji.Text == "案\n内")
			ok(res, "title_sub_line", sub ~= nil and sub.Text == "Boss gate guide")
		end
		open:Fire() -- a second press keeps the one conversation, on its page
		task.wait(0.1)
		ok(res, "second_press_keeps_it", PanelSwitch.IsOpen("BossGuide"))
		local pages = Config.Pages(ReplicatedStorage:GetAttribute(Gate.OPEN_ATTRIBUTE) == true)
		local line, nextButton = panel:FindFirstChild("Line", true), panel:FindFirstChild("Next", true)
		for i, page in pages do
			h.check(res, "page_" .. page.Id, line.Text, page.Text, line.Text == page.Text)
			ok(res, "page_fits_" .. page.Id, line.TextFits)
			if i < #pages then
				gui.Advance:Fire()
				task.wait(0.05)
			end
		end
		h.check(res, "last_button", nextButton.Text, "Done", nextButton.Text == "Done")
		gui.Advance:Fire()
		task.wait(CLOSE_WAIT)
		ok(res, "done_closes", not panel.Visible)

		open:Fire()
		task.wait(OPEN_WAIT)
		h.check(res, "reopens_on_first_page", line.Text, pages[1].Text, line.Text == pages[1].Text)
		PanelSwitch.Toggle("Checkpoints")
		task.wait(OPEN_WAIT)
		ok(res, "one_at_a_time", not panel.Visible and PanelSwitch.IsOpen("Checkpoints"))
		PanelSwitch.Close("Checkpoints")
		task.wait(CLOSE_WAIT)

		open:Fire()
		task.wait(OPEN_WAIT)
		player:SetAttribute("BossEvent", true) -- local only: a teleport into the event closes it
		task.wait(CLOSE_WAIT)
		ok(res, "event_closes", not panel.Visible)
		player:SetAttribute("BossEvent", wasInEvent)

		local changed = differences(before)
		h.check(res, "grants_nothing", changed, "", changed == "")
	end

	function after.boss_guide_closed(res)
		local _, panel = parts()
		task.wait(CLOSE_WAIT)
		ok(res, "guide_press_closes", panel ~= nil and not panel.Visible)
	end
	function after.boss_guide_advanced(res)
		local _, panel = parts()
		local line = panel and panel:FindFirstChild("Line", true)
		local want = Config.Pages(false)[2].Text
		h.check(res, "guide_next_page", line and line.Text, want, line ~= nil and line.Text == want)
	end

	return { Scenarios = scenarios, After = after }
end

return Module
