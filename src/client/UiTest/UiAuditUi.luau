--!nonstrict
-- UI audit 2026-11-29 (commit a1e72285, findings U01-U25): red-first checks, one scenario per finding a script can
-- reach. Owned by ui-test-writer. Each asserts what the rules require (design doc 4.20, 4.42, 4.46; the server decides
-- every number and the client only displays it), not what the code does today.
--   ui_daily_missed_day_shows_day_1        U01  a missed day: the popup offers the day the server will pay (Day 1)
--   ui_upgrades_hud_stays_hidden           U02  RacerHud stays off while the Upgrades tree is open, across a roll
--   ui_rebirth_footer_follows_level        U03  the Rebirth footer follows RebirthLevel
--   ui_emphasized_roll_never_over_panel    U04  the enlarged roll view never shows over an open panel
--   ui_item_menu_gamepad_focus             U06  Back (gamepad B, Escape) closes the Backpack's item dialog first;
--                                               with a gamepad the dialog takes the selection
--   ui_duel_invite_not_shown_after_expiry  U07  an invite held by a close guard and then cancelled never opens later
--   ui_daily_auto_open_waits_for_panel     U08  the Daily auto-open never closes the player's open panel
--   ui_quests_open_view_follows_progress   U09  an open Quests view redraws when quest progress changes
--   full_bleed_guis_cover_screen           U10  the full-bleed guis use ScreenInsets None (edge to edge)
--   ui_roll_options_gamepad_focus          U11  Back closes the Auto Sell popup before Settings; gamepad selection
--   ui_roll_odds_one_format                U23  the roll odds Details writes each row through OddsFormat.Significant
--   ui_bonus_and_loading_do_not_overlap    U12  the checkpoint bonus pill and "Loading next track" use separate rows
--   ui_backpack_copies_badge               U15  an open Characters grid redraws a card when its Copies change
--   reduced_tutorial_ring_still            U20  REDUCED EFFECTS turned on after a spotlight exists stops its ring pulse
--   ui_duel_toast_text_fits                U21  every duel cancel text fits its toast plate
--   ui_duel_pick_close_cancels             U05  closing the track picker without a pick sends the Duel "Cancel" action
--                                               (design doc 4.49, owner 2026-11-30, approved as recommended)
--   ui_duel_pick_target_left_quiet         4.49 the target left while being picked: the picker closes, no toast
--                                               (owner 2026-11-30)
-- U16 and U17 are clicks (UiSpec.Clicks ui_upgrade_refused_tile_recovers, ui_settings_footer_follows_tab), judged by
-- the After conditions here. Local attribute writes on the LocalPlayer never replicate and are put back; no gameplay
-- remote is fired; fixtures come from UiTestSetup.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Spec = require(script.Parent.UiSpec)
local Shared = ReplicatedStorage:WaitForChild("Shared")
local HudFormat = require(Shared:WaitForChild("HudFormat"))
local QuestConfig = require(Shared:WaitForChild("QuestConfig"))

local Audit = {}

-- h: check, checkList, find, visible, rect, intersects, rstr, pathOf, frames, waitGuis, setPanels, requestSetup,
-- switch (Client/PanelSwitch), player, playerGui. Returns { Scenarios, After, Names, Alone }.
function Audit.Build(h)
	local player, playerGui, switch = h.player, h.playerGui, h.switch
	local scenarios, after = {}, {}
	local DAILY = Spec.DailyBoosts

	local function today()
		return math.floor(os.time() / 86400)
	end
	-- Sets LocalPlayer attributes locally (never replicated); returns a function that puts them back.
	local function setAttrs(values)
		local saved = {}
		for name, value in values do
			saved[name] = { v = player:GetAttribute(name) }
			player:SetAttribute(name, value)
		end
		return function()
			for name, s in saved do
				player:SetAttribute(name, s.v)
			end
		end
	end
	local function waitUntil(fn, seconds)
		local deadline = os.clock() + seconds
		while not fn() and os.clock() < deadline do
			task.wait()
		end
		return fn()
	end
	local function usesGamepad()
		local ok, preferred = pcall(function()
			return UserInputService.PreferredInput
		end)
		if ok and preferred then
			return preferred == Enum.PreferredInput.Gamepad
		end
		return string.find(UserInputService:GetLastInputType().Name, "^Gamepad") ~= nil
	end
	local function closeDaily()
		if switch.IsOpen("Daily") then
			switch.Close("Daily")
		end
		local backdrop = h.find(DAILY.Panel)
		if backdrop then
			waitUntil(function()
				return not backdrop.Visible
			end, Spec.Waits.PanelClose)
		end
	end
	local function json(value)
		return game:GetService("HttpService"):JSONEncode(value)
	end
	local function decode(name)
		local raw = player:GetAttribute(name)
		local ok, value = pcall(function()
			return game:GetService("HttpService"):JSONDecode(raw)
		end)
		return ok and type(value) == "table" and value or {}
	end

	---------------------------------------------------------------------------------------------------------------
	-- U01: the server restarts the streak at Day 1 unless DailyLast is yesterday (Server/DailyLoginService Claim), so the
	-- popup must offer Day 1 and seal no day. Today it draws from DailyStreak + 1 alone: "CLAIM DAY 7", Days 1-6 sealed.
	function scenarios.ui_daily_missed_day_shows_day_1(res)
		h.waitGuis()
		local restorePanels = h.setPanels({})
		local restoreAttrs = setAttrs({ DailyStreak = 6, DailyLast = today() - 2 })
		switch.Action("Daily")
		h.frames(3)
		local claim = h.find(DAILY.Content .. "/Claim")
		local text = claim and claim.Text or "missing"
		h.check(res, "daily_missed_day_claim_text", text, "CLAIM DAY 1", text == "CLAIM DAY 1")
		local sealed = {}
		local cards = h.find(DAILY.Content .. "/RewardCards")
		for day = 1, 7 do
			local card = cards and cards:FindFirstChild("Day" .. day)
			if card and card:FindFirstChild("Seal") then
				table.insert(sealed, "Day" .. day)
			end
		end
		h.check(res, "daily_missed_day_cards_present", cards ~= nil, true, cards ~= nil)
		h.checkList(res, "daily_missed_day_no_sealed_card", sealed)
		closeDaily()
		restoreAttrs()
		restorePanels()
	end

	---------------------------------------------------------------------------------------------------------------
	-- U02: RacerUiController hides RacerHud while Upgrades is open (design doc 4.42 "hides the HUD buttons while open");
	-- RollToast's refreshToast sets RacerHud.Enabled = true on every roll phase with no Upgrades check.
	function scenarios.ui_upgrades_hud_stays_hidden(res)
		h.waitGuis()
		local ok = h.requestSetup("auto_roll_on")
		h.check(res, "setup_auto_roll_on", ok == true, true, ok == true)
		local hud = playerGui:FindFirstChild("RacerHud")
		local toast = h.find("RollToast/Toast")
		h.check(res, "racer_hud_present", hud ~= nil, true, hud ~= nil)
		h.check(res, "roll_toast_present", toast ~= nil, true, toast ~= nil)
		if not (hud and toast) then
			return
		end
		local restore = h.setPanels({ "RacerUpgrades/Panel" })
		h.check(res, "upgrades_open", switch.IsOpen("Upgrades"), true, switch.IsOpen("Upgrades"))
		local shownFrames, sampled, leftIdle, backIdle = 0, 0, false, false
		local deadline = os.clock() + Spec.Accessibility.RollWait
		while os.clock() < deadline and not backIdle do
			if switch.IsOpen("Upgrades") then
				sampled += 1
				if hud.Enabled then
					shownFrames += 1
				end
			end
			local phase = toast:GetAttribute("Phase")
			leftIdle = leftIdle or (phase ~= nil and phase ~= "Idle")
			backIdle = leftIdle and phase == "Idle"
			h.frames(1)
		end
		h.check(res, "upgrades_a_roll_played", backIdle, true, backIdle)
		h.check(
			res,
			"upgrades_racer_hud_never_enabled",
			("%d of %d frames"):format(shownFrames, sampled),
			"0 of >= 1 frames",
			sampled > 0 and shownFrames == 0
		)
		restore()
	end

	---------------------------------------------------------------------------------------------------------------
	-- U03: the footer "REBIRTH LEVEL n" is written only in the layout callback, not when RebirthLevel changes.
	function scenarios.ui_rebirth_footer_follows_level(res)
		h.waitGuis()
		local restorePanels = h.setPanels({ "RacerRebirth/Panel" })
		local panel = h.find("RacerRebirth/Panel")
		local level = (player:GetAttribute("RebirthLevel") or 0) + 3
		local restoreAttrs = setAttrs({ RebirthLevel = level })
		h.frames(2)
		local footer = panel and panel:FindFirstChild("AnimeFooterLine", true)
		local want = ("REBIRTH LEVEL %d"):format(level)
		local text = footer and footer.Text or "missing"
		h.check(res, "rebirth_footer_follows_level", text, want, text == want)
		restoreAttrs()
		h.frames(2)
		restorePanels()
	end

	---------------------------------------------------------------------------------------------------------------
	-- U04: openEnlarged closes only Index, Stats, Settings and Rebirth, so an emphasized roll opens RollShowcase over Shop.
	-- Fixture emphasized_next makes the next auto roll emphasized and gives the characters back once it happened (as
	-- ui_roll_emphasized). Not in the full run (ui_roll_emphasized would judge this roll); run it with UiTestScenario.
	function scenarios.ui_emphasized_roll_never_over_panel(res)
		h.waitGuis()
		local remote = ReplicatedStorage:WaitForChild("Remotes"):FindFirstChild("RollResult")
		local showcase = playerGui:FindFirstChild("RollShowcase")
		h.check(res, "roll_result_remote_present", remote ~= nil, true, remote ~= nil)
		h.check(res, "roll_showcase_present", showcase ~= nil, true, showcase ~= nil)
		if not (remote and showcase) then
			return
		end
		local okRoll = h.requestSetup("auto_roll_on")
		h.check(res, "setup_auto_roll_on", okRoll == true, true, okRoll == true)
		local emphasizedAt = nil
		local conn = remote.OnClientEvent:Connect(function(_, _, _, emphasized)
			if emphasized == true and not emphasizedAt then
				emphasizedAt = os.clock()
			end
		end)
		local restore = h.setPanels({ "ShopUi/Backdrop" })
		h.check(res, "shop_open_before_roll", switch.IsOpen("Shop"), true, switch.IsOpen("Shop"))
		task.spawn(h.requestSetup, "emphasized_next")
		local both, sampled = 0, 0
		local deadline = os.clock() + Spec.Waits.EmphasizedRoll
		while os.clock() < deadline do
			sampled += 1
			if showcase.Enabled and switch.AnyOpen() then
				both += 1
			end
			if emphasizedAt and os.clock() > emphasizedAt + 12 then
				break
			end
			if emphasizedAt then
				deadline = math.max(deadline, emphasizedAt + 12)
			end
			h.frames(1)
		end
		conn:Disconnect()
		h.check(res, "emphasized_roll_received", emphasizedAt ~= nil, true, emphasizedAt ~= nil)
		h.check(
			res,
			"showcase_never_over_open_panel",
			("%d of %d frames"):format(both, sampled),
			"0 frames with RollShowcase.Enabled and PanelSwitch.AnyOpen()",
			emphasizedAt ~= nil and both == 0
		)
		restore()
	end

	---------------------------------------------------------------------------------------------------------------
	-- U06 and U11: Back (PanelSwitch.Back, what gamepad B and Escape call) on a panel with its own popup open must close
	-- the popup first and keep the panel (PanelSwitch.SetBack contract). Today neither the Backpack nor Settings
	-- registers a Back for them: the panel closes and the popup stays. With a gamepad the popup must hold the selection.
	local function popupBackChecks(res, tag, panelPath, panelName, open, gui, isShown, close)
		local restore = h.setPanels({ panelPath })
		h.check(res, tag .. "_panel_open", switch.IsOpen(panelName), true, switch.IsOpen(panelName))
		open()
		h.frames(Spec.Accessibility.FocusFrames)
		h.check(res, tag .. "_popup_shown", isShown(), true, isShown())
		if usesGamepad() then
			local sel = GuiService.SelectedObject
			h.check(
				res,
				tag .. "_gamepad_selection_in_popup",
				sel and h.pathOf(sel) or "nil",
				"a descendant of " .. gui.Name,
				sel ~= nil and sel:IsDescendantOf(gui)
			)
		end
		switch.Back(panelName)
		waitUntil(function()
			return not isShown()
		end, 1)
		h.frames(2)
		h.check(res, tag .. "_back_closes_popup", isShown(), false, not isShown())
		h.check(res, tag .. "_back_keeps_panel", switch.IsOpen(panelName), true, switch.IsOpen(panelName))
		close()
		restore()
	end

	-- U23 leftover (fa-econ2; design doc 6 "Odds format": one shared formatter at Details' precision; MONETIZATION_SPEC
	-- character Details): the roll odds Details (Client/RollOptions, also opened by the luck Shop cards) writes every row's
	-- Percent as Shared/OddsFormat.Significant(row.Percent) for GachaConfig.OddsPercents at the shown luck (the server's
	-- GetRollLuck answer; the Turbo tab multiplies it by the turbo multi), so one outcome reads the same text everywhere.
	-- The rows are judged against exactly what the panel painted, read through the read-only getter
	-- RollOptions.Shown() -> (luck: number, turbo: number, turboTab: boolean): luck is the cached GetRollLuck answer the
	-- list was painted with (1 before any answer), turbo the cached turbo multi, turboTab true while the Turbo tab is
	-- shown; the painted luck is luck * (turboTab and turbo or 1). RollOptions sets those values and repaints with no
	-- yield between, so a read here (which does not yield) sees the state the rows were painted from. A second check
	-- (design doc 6: "Paid luck boosts must show updated odds while active") requires that shown luck and shown turbo to
	-- be exactly the server's live GetRollLuck answer (luck, turbo multi) within one REFRESH_SECONDS (2 s) repaint plus 1 s.
	function scenarios.ui_roll_odds_one_format(res)
		h.waitGuis()
		local RollOptions = require(script.Parent.Parent:WaitForChild("RollOptions"))
		local OddsFormat = require(Shared:WaitForChild("OddsFormat"))
		local GachaConfig = require(Shared:WaitForChild("GachaConfig"))
		local significant = OddsFormat.Significant
		h.check(res, "roll_odds_significant_exists", type(significant), "function", type(significant) == "function")
		local gui = playerGui:WaitForChild("RollOptions", 5)
		local details = gui and gui:FindFirstChild("Details")
		local list = details and details:FindFirstChild("List")
		h.check(res, "roll_odds_details_present", list ~= nil, true, list ~= nil)
		if not list or type(significant) ~= "function" then
			return
		end
		local shownFn = RollOptions.Shown
		local hasShown = type(shownFn) == "function"
		h.check(res, "roll_odds_shown_getter_exists", type(shownFn), "function", hasShown)
		local function readShown()
			if not hasShown then
				return nil
			end
			local ok, luck, turbo, turboTab = pcall(shownFn)
			if ok and type(luck) == "number" and type(turbo) == "number" and type(turboTab) == "boolean" then
				return luck, turbo, turboTab
			end
			return nil
		end
		RollOptions.OpenDetails()
		waitUntil(function()
			return details.Visible and list:FindFirstChildWhichIsA("Frame") ~= nil
		end, 5)
		-- No yield from here to the check: the rows and the shown values are one painted state.
		local luck, turbo, turboTab = readShown()
		local differ = {}
		if luck == nil then
			differ = { "RollOptions.Shown missing or not (number, number, boolean)" }
		else
			local shown = {}
			for _, line in list:GetChildren() do
				local percent = line:IsA("Frame") and line:FindFirstChild("Percent")
				if percent and percent:IsA("TextLabel") then
					shown[line.Name] = percent.Text
				end
			end
			local rows = 0
			for _, row in GachaConfig.OddsPercents(luck * (turboTab and turbo or 1)) do
				rows += 1
				local want = significant(row.Percent)
				if shown[row.Spec.Id] ~= want then
					table.insert(differ, ("%s %s want %s"):format(row.Spec.Id, tostring(shown[row.Spec.Id]), want))
				end
			end
			if rows == 0 then
				differ = { "no OddsPercents rows" }
			end
		end
		h.check(
			res,
			"roll_odds_rows_through_significant",
			#differ == 0 and "same" or table.concat(differ, "; ", 1, math.min(#differ, 5)),
			"same",
			#differ == 0
		)
		-- GetRollLuck answers nil inside its REMOTE_COOLDOWN (0.15 s) after RollOptions' own read: retry until a number.
		local luckRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("GetRollLuck")
		local serverLuck, serverTurbo = nil, nil
		local askUntil = os.clock() + 2
		repeat
			local ok, answer, turboAnswer = pcall(function()
				return luckRemote:InvokeServer()
			end)
			if ok and type(answer) == "number" then
				serverLuck, serverTurbo = answer, turboAnswer
			else
				task.wait(0.2)
			end
		until serverLuck ~= nil or os.clock() > askUntil
		-- The panel rereads every REFRESH_SECONDS (2 s) while open: poll for one repaint plus 1 s, no tolerance on the values.
		-- Both the shown luck and the shown turbo multi (Shown()'s 2nd value) must equal the server's answer exactly.
		local function matches()
			local shownLuck, shownTurbo = readShown()
			return shownLuck == serverLuck and shownTurbo == serverTurbo
		end
		local live = serverLuck ~= nil and type(serverTurbo) == "number" and hasShown and waitUntil(matches, 3)
		local liveGot
		if serverLuck == nil then
			liveGot = "no GetRollLuck answer in 2 s"
		elseif type(serverTurbo) ~= "number" then
			liveGot = "GetRollLuck turbo not a number: " .. tostring(serverTurbo)
		elseif not hasShown then
			liveGot = "RollOptions.Shown missing"
		else
			local shownLuck, shownTurbo = readShown()
			liveGot = ("shown luck %s turbo %s, server luck %s turbo %s"):format(
				tostring(shownLuck),
				tostring(shownTurbo),
				tostring(serverLuck),
				tostring(serverTurbo)
			)
		end
		h.check(res, "roll_odds_luck_is_live", live == true and "same" or liveGot, "same", live == true)
		RollOptions.Shut(details)
		waitUntil(function()
			return not details.Visible
		end, 2)
	end

	function scenarios.ui_item_menu_gamepad_focus(res)
		h.waitGuis()
		local ItemMenu = require(script.Parent.Parent:WaitForChild("ItemMenu"))
		local gui = playerGui:WaitForChild("RacerItemMenu", 5)
		h.check(res, "item_menu_gui_present", gui ~= nil, true, gui ~= nil)
		if not gui then
			return
		end
		popupBackChecks(
			res,
			"item_menu",
			"RacerBackpack/Panel",
			"Backpack",
			function()
				-- A question with no remote behind it: its yes only closes the dialog
				ItemMenu.Confirm({ Label = "Sell", Text = "UI test probe: nothing is sold" }, function()
					return true
				end)
			end,
			gui,
			function()
				return gui.Enabled
			end,
			ItemMenu.Close
		)
	end

	function scenarios.ui_roll_options_gamepad_focus(res)
		h.waitGuis()
		local RollOptions = require(script.Parent.Parent:WaitForChild("RollOptions"))
		local gui = playerGui:WaitForChild("RollOptions", 5)
		local popup = gui and gui:FindFirstChild("AutoSell")
		h.check(res, "auto_sell_popup_present", popup ~= nil, true, popup ~= nil)
		if not popup then
			return
		end
		popupBackChecks(res, "auto_sell", "RacerSettings/Panel", "Settings", RollOptions.OpenAutoSell, popup, function()
			return popup.Visible
		end, function()
			popup.Visible = false
		end)
	end

	---------------------------------------------------------------------------------------------------------------
	-- U07: Toggle("DuelInvite") stopped by another page's close guard is stored as afterGuard; a later server message that
	-- ends the invite (Cancelled, or here Countdown: both run closePanels -> PanelSwitch.Close("DuelInvite"), a no-op for
	-- a panel not open) leaves it there, so ForceClose opens a dead invite. A probe page with a close guard stands in for
	-- Team Setup's unsaved-draft question (same PanelSwitch path). Fixture duel_countdown: Invite, 0.6 s, Countdown.
	function scenarios.ui_duel_invite_not_shown_after_expiry(res)
		h.waitGuis()
		local invite = h.find(Spec.Duel.Invite)
		local remote = ReplicatedStorage:WaitForChild("Remotes"):FindFirstChild("Duel")
		h.check(res, "invite_panel_present", invite ~= nil, true, invite ~= nil)
		h.check(res, "duel_remote_present", remote ~= nil, true, remote ~= nil)
		if not (invite and remote) then
			return
		end
		local restorePanels = h.setPanels({})
		local NAME = "UiTestGuardProbe"
		local probeGui = Instance.new("ScreenGui")
		probeGui.Name = NAME
		probeGui.ResetOnSpawn = false
		probeGui.DisplayOrder = 1
		local probe = Instance.new("Frame")
		probe.Name = "Panel"
		probe.Size = UDim2.fromOffset(10, 10)
		probe.BackgroundTransparency = 1
		probe.Visible = false
		probe.Parent = probeGui
		probeGui.Parent = playerGui
		local guarded = true
		switch.Register(NAME, probe)
		switch.SetCloseGuard(NAME, function()
			return guarded
		end)
		switch.Toggle(NAME)
		h.frames(2)
		h.check(res, "guard_page_open", switch.IsOpen(NAME), true, switch.IsOpen(NAME))
		local got = {}
		local conn = remote.OnClientEvent:Connect(function(message)
			if type(message) == "table" then
				got[message.Type] = true
			end
		end)
		local UiDuel = require(script.Parent.UiDuel)
		UiDuel.SetQuiet(true) -- these messages are this scenario's, not ui_duel's
		local ok = h.requestSetup("duel_countdown")
		h.check(res, "setup_duel_countdown", ok == true, true, ok == true)
		waitUntil(function()
			return got.Invite and got.Countdown
		end, 3)
		conn:Disconnect()
		task.wait(0.2)
		UiDuel.SetQuiet(false)
		h.check(res, "invite_then_countdown_received", got.Invite and got.Countdown, true, got.Invite and got.Countdown)
		h.check(res, "invite_held_by_guard", invite.Visible, false, invite.Visible == false)
		guarded = false -- the player answers Discard
		switch.ForceClose(NAME)
		task.wait(1.5) -- past UiTransition.Cover()
		h.frames(2)
		h.check(res, "ended_invite_never_opens", invite.Visible, false, invite.Visible == false)
		if invite.Visible then
			switch.Close("DuelInvite")
		end
		switch.SetCloseGuard(NAME, nil)
		if switch.IsOpen(NAME) then
			switch.Close(NAME)
		end
		probe.Visible = false
		probeGui:Destroy()
		restorePanels()
	end

	---------------------------------------------------------------------------------------------------------------
	-- U05. Rule: design doc 4.49 (owner 2026-11-30, approved as recommended): "Closing the track picker without a pick (X,
	-- Escape or another panel) cancels the request at once." The picker is shown by the duel_pick fixture, then closed through
	-- PanelSwitch (the path the X button, Escape and another panel all take). PanelSwitch.IsOpen must turn false in the Close
	-- call itself; the click spy (ServerSetup "spy") must record a Remotes.Duel call ("Cancel") from this player within 0.5 s
	-- of the Close; the picker must then hide (its handscroll roll-up) within 1 s; and after the hide the total must still be
	-- exactly one Cancel (no duplicate). The X button itself: UiSpec click duel_pick_close.
	function scenarios.ui_duel_pick_close_cancels(res)
		h.waitGuis()
		local HttpService = game:GetService("HttpService")
		local pick = h.find(Spec.Duel.Pick)
		h.check(res, "pick_panel_present", pick ~= nil, true, pick ~= nil)
		if not pick then
			return
		end
		if not ReplicatedStorage:FindFirstChild("UiTestSpy") then
			h.requestSetup("spy")
		end
		local spy = ReplicatedStorage:WaitForChild("UiTestSpy", 3)
		h.check(res, "spy_installed", spy ~= nil, true, spy ~= nil)
		if not spy then
			return
		end
		local function cancels()
			local raw = spy:GetAttribute(Spec.Duel.Remote)
			local ok, list = pcall(HttpService.JSONDecode, HttpService, type(raw) == "string" and raw or "[]")
			local n = 0
			for _, entry in ok and type(list) == "table" and list or {} do
				local args = type(entry) == "table" and entry.args or {}
				if entry.user == player.UserId and args[1] == "Cancel" then
					n += 1
				end
			end
			return n
		end
		local restorePanels = h.setPanels({})
		local UiDuel = require(script.Parent.UiDuel)
		UiDuel.SetQuiet(true) -- this PickTrack is this scenario's, not ui_duel's
		local ok = h.requestSetup("duel_pick")
		h.check(res, "setup_duel_pick", ok == true, true, ok == true)
		local opened = waitUntil(function()
			return h.visible(pick)
		end, 3)
		UiDuel.SetQuiet(false)
		h.check(res, "pick_panel_shown", opened == true, true, opened == true)
		if not opened then
			restorePanels()
			return
		end
		local before = cancels()
		switch.Close("DuelPick")
		-- "At once": PanelSwitch.IsOpen turns false in the same call (the U05 hook in DuelUi fires Cancel on that change),
		-- while the picker is a handscroll panel that stays Visible through its DojoHandscroll.CLOSE (0.25 s) roll-up.
		local closedAtOnce = not switch.IsOpen("DuelPick")
		h.check(res, "pick_closed_at_once", closedAtOnce, true, closedAtOnce)
		local cancelStart = os.clock()
		local cancelledAtOnce = waitUntil(function()
			return cancels() > before
		end, 0.5)
		local cancelAfter = os.clock() - cancelStart
		h.check(
			res,
			"duel_pick_cancel_at_once",
			cancelledAtOnce and "within 0.5 s" or ("none after %.2f s"):format(cancelAfter),
			"within 0.5 s",
			cancelledAtOnce == true
		)
		local hidden = waitUntil(function()
			return not h.visible(pick)
		end, 1)
		h.check(res, "pick_panel_closed", hidden and "hidden" or "visible", "hidden", hidden == true)
		-- Recounted only after the roll-up has ended, so a second, duplicate cancel (say at the hide) has time to land.
		task.wait(0.1)
		local sent = cancels() - before
		h.check(res, "duel_pick_close_cancels", sent, 1, sent == 1)
		restorePanels()
	end

	---------------------------------------------------------------------------------------------------------------
	-- Rule: design doc 4.49 (owner 2026-11-30): "A target who leaves while being picked cancels the request quietly: the
	-- picker closes, with no message" (the owner chose "Cancel quietly" over "Cancel with a toast"). The server sends
	-- Cancelled { Reason = "TargetLeft" } (UiSpec.Duel.QuietReasons); the fixture duel_pick_target_left fires PickTrack, then
	-- that. The picker must close and DuelUi/Toast must never show. The "OPPONENT LEFT" toast for an opponent leaving an
	-- invite, countdown or race stays (ui_duel fixture duel_cancel_left).
	function scenarios.ui_duel_pick_target_left_quiet(res)
		h.waitGuis()
		local pick, toast = h.find(Spec.Duel.Pick), h.find(Spec.Duel.Toast)
		h.check(res, "pick_panel_present", pick ~= nil, true, pick ~= nil)
		h.check(res, "toast_present", toast ~= nil, true, toast ~= nil)
		if not (pick and toast) then
			return
		end
		local restorePanels = h.setPanels({})
		local UiDuel = require(script.Parent.UiDuel)
		UiDuel.SetQuiet(true) -- these messages are this scenario's, not ui_duel's
		local toastSeen, pickSeen = false, false
		local watching = true
		task.spawn(function()
			while watching do
				toastSeen = toastSeen or h.visible(toast)
				-- The fixture returns only after both messages (PickTrack, then Cancelled 0.6 s later), so the picker
				-- may already be closing when requestSetup returns: judge "shown" on what the picker actually showed.
				pickSeen = pickSeen or h.visible(pick)
				task.wait()
			end
		end)
		local ok = h.requestSetup("duel_pick_target_left")
		h.check(res, "setup_duel_pick_target_left", ok == true, true, ok == true)
		local opened = waitUntil(function()
			return pickSeen
		end, 3)
		h.check(res, "pick_panel_shown", opened == true, true, opened == true)
		local closed = waitUntil(function()
			return not h.visible(pick)
		end, 3)
		task.wait(1) -- a late toast would show within this
		watching = false
		UiDuel.SetQuiet(false)
		h.check(res, "target_left_picker_closes", closed == true, true, closed == true)
		h.check(res, "target_left_no_toast", toastSeen, false, toastSeen == false)
		if h.visible(pick) then
			switch.Close("DuelPick")
		end
		restorePanels()
	end

	---------------------------------------------------------------------------------------------------------------
	-- U08: the once-a-second auto-open (BoostDailyUi) calls showDaily -> PanelSwitch.Toggle("Daily") whenever today is
	-- unclaimed and it has not auto-opened today, whatever panel is open. Its "already shown today" flag is the
	-- DailyBoosts ScreenGui's AutoShownDay attribute (UiScenarios.DismissDaily sets it to today before every run), so the
	-- test re-arms it the way a new UTC day does: with Shop open and DailyLast = yesterday (local, never replicated),
	-- BoostDailyUi is restarted (its old ScreenGui destroyed first, so its loops end; the new one starts at -1), and its
	-- first tick sees an unclaimed day it has not shown. NeedsStarter must be off (a new player's popup is held until the first run).
	function scenarios.ui_daily_auto_open_waits_for_panel(res)
		h.waitGuis()
		local scripts = player:FindFirstChildOfClass("PlayerScripts")
		local daily = scripts and scripts:FindFirstChild("BoostDailyUi", true)
		h.check(
			res,
			"boost_daily_ui_script_present",
			daily and daily.ClassName or "missing",
			"LocalScript",
			daily ~= nil and daily:IsA("LocalScript")
		)
		local picked = player:GetAttribute("NeedsStarter") ~= true
		h.check(res, "starter_picked", picked, true, picked)
		if not (daily and daily:IsA("LocalScript") and picked) then
			return
		end
		closeDaily()
		local restorePanels = h.setPanels({ "ShopUi/Backdrop" })
		h.check(res, "shop_open_before", switch.IsOpen("Shop"), true, switch.IsOpen("Shop"))
		local restoreAttrs = setAttrs({ DailyLast = today() - 1 })
		-- Restart: a fresh BoostDailyUi with today's auto-open armed, as after a day rollover
		local old = playerGui:FindFirstChild("DailyBoosts")
		daily.Enabled = false
		if old then
			old:Destroy()
		end
		daily.Enabled = true
		local gui = playerGui:WaitForChild("DailyBoosts", 5)
		local backdrop = gui and gui:WaitForChild("ModalBackdrop", 5)
		h.check(res, "daily_ui_restarted", backdrop ~= nil, true, backdrop ~= nil)
		if not backdrop then
			restoreAttrs()
			restorePanels()
			return
		end
		local dailyShown, shopClosed = false, false
		local deadline = os.clock() + 3 -- the loop checks once a second
		while os.clock() < deadline do
			dailyShown = dailyShown or backdrop.Visible
			shopClosed = shopClosed or not switch.IsOpen("Shop")
			task.wait(0.05)
		end
		h.check(res, "auto_open_keeps_shop_open", shopClosed, false, not shopClosed)
		h.check(res, "auto_open_not_over_panel", dailyShown, false, not dailyShown)
		restoreAttrs()
		restorePanels()
		closeDaily()
	end

	---------------------------------------------------------------------------------------------------------------
	-- U09: showQuests reads the quest attributes once; nothing redraws the open view when they change.
	function scenarios.ui_quests_open_view_follows_progress(res)
		h.waitGuis()
		closeDaily()
		local restorePanels = h.setPanels({})
		local quest = QuestConfig.Daily[1]
		local function setQuest(weekly, value)
			local pName = weekly and "QuestWeeklyProgress" or "QuestDailyProgress"
			local cName = weekly and "QuestWeeklyClaimed" or "QuestDailyClaimed"
			local progress, claimed = decode(pName), decode(cName)
			progress[quest.Id] = value
			claimed[quest.Id] = nil
			return setAttrs({ [pName] = json(progress), [cName] = json(claimed) })
		end
		switch.Action("Quests")
		h.frames(3)
		local content = h.find(DAILY.Content)
		local weekly = not (content and content:FindFirstChild(QuestConfig.Daily[1].Id))
		quest = weekly and QuestConfig.Weekly[1] or QuestConfig.Daily[1]
		closeDaily()
		local restoreZero = setQuest(weekly, 0)
		switch.Action("Quests")
		h.frames(3)
		local row = content and content:FindFirstChild(quest.Id)
		h.check(res, "quest_row_present", row ~= nil, true, row ~= nil)
		local restoreFull = setQuest(weekly, quest.Target)
		task.wait(0.5)
		local reached = decode(weekly and "QuestWeeklyProgress" or "QuestDailyProgress")[quest.Id]
		h.check(
			res,
			"fixture_quest_progress_at_target",
			("%s / %s"):format(tostring(reached), tostring(quest.Target)),
			("%d / %d"):format(quest.Target, quest.Target),
			reached == quest.Target
		)
		row = content and content:FindFirstChild(quest.Id)
		local claim = row and row:FindFirstChild("Claim")
		local progress = row and row:FindFirstChild("Progress")
		h.check(res, "open_quest_claim_active", claim and claim.Active, true, claim ~= nil and claim.Active == true)
		local want = HudFormat.Short(quest.Target) .. " / " .. HudFormat.Short(quest.Target)
		local text = progress and progress.Text or "missing"
		h.check(res, "open_quest_progress_text", text, want .. " ...", string.sub(text, 1, #want) == want)
		closeDaily()
		restoreFull()
		restoreZero()
		restorePanels()
	end

	---------------------------------------------------------------------------------------------------------------
	-- U10: Client/SafeInsets says full-screen dims and overlays bleed edge to edge, but skipping them leaves the authored
	-- IgnoreGuiInset = true, which is ScreenInsets.DeviceSafeInsets; only ScreenInsets.None covers the whole window.
	function scenarios.full_bleed_guis_cover_screen(res)
		h.waitGuis()
		local names = {}
		for name in Spec.Accessibility.FullBleed do
			table.insert(names, name)
		end
		table.sort(names)
		local bad = {}
		for _, name in names do
			local gui = playerGui:FindFirstChild(name)
			if not (gui and gui:IsA("ScreenGui")) then
				table.insert(bad, name .. ": missing")
			elseif gui.ScreenInsets ~= Enum.ScreenInsets.None then
				table.insert(bad, name .. ": " .. gui.ScreenInsets.Name)
			end
		end
		h.checkList(res, "full_bleed_screen_insets_none", bad)
	end

	---------------------------------------------------------------------------------------------------------------
	-- U12: both labels sit at (0.5, 0.3), 640 px wide, DisplayOrder 2, so they draw over each other when a bonus win lands
	-- while the next track builds. Their layout rects are computed while hidden.
	function scenarios.ui_bonus_and_loading_do_not_overlap(res)
		h.waitGuis()
		local bonus = h.find("CheckpointBonusPopup/Popup")
		local loading = h.find("TrackLoadingLabel/Loading")
		h.check(res, "bonus_popup_present", bonus ~= nil, true, bonus ~= nil)
		h.check(res, "loading_label_present", loading ~= nil, true, loading ~= nil)
		if not (bonus and loading) then
			return
		end
		local a, b = h.rect(bonus), h.rect(loading)
		h.check(
			res,
			"bonus_and_loading_rows_apart",
			h.rstr(a) .. " vs " .. h.rstr(b),
			"no overlap",
			not h.intersects(a, b)
		)
	end

	---------------------------------------------------------------------------------------------------------------
	-- U15: BackpackUi redraws the Characters grid on GachaData ChildAdded / ChildRemoved only, not on an entry's Copies.
	-- Judged against a fresh draw of the same Copies, so it holds whatever the badge's wording is. index_states (a
	-- client setup; restore:index_states gives the GachaData back) grants every catalog character but the rarest, so
	-- the save owns cards off the Team; the card is picked from the drawn grid.
	function scenarios.ui_backpack_copies_badge(res)
		h.waitGuis()
		local granted = h.requestSetup("index_states")
		h.check(res, "setup_index_states", granted == true, true, granted == true)
		local data = player:FindFirstChild("GachaData")
		local team = string.split(player:GetAttribute("Team") or "", ",")
		local grid = h.find(Spec.Backpack.Items)
		local function reopen()
			h.setPanels({})
			return h.setPanels({ Spec.Backpack.Panel })
		end
		local restorePanels = reopen()
		h.frames(3)
		local entry, cards = nil, 0
		for _, card in grid and grid:GetChildren() or {} do
			if card:IsA("GuiButton") then
				cards += 1
				local owned = data and data:FindFirstChild(card.Name)
				if not entry and owned and not table.find(team, card.Name) and card:FindFirstChild("Badge") then
					entry = owned
				end
			end
		end
		h.check(
			res,
			"card_present",
			entry and entry.Name or ("none of %d cards is an owned character off the Team"):format(cards),
			"a Characters card of an owned character off the Team",
			entry ~= nil
		)
		if not entry then
			restorePanels()
			return
		end
		local original = entry:GetAttribute("Copies")
		local base = math.max(1, original or 0)
		local function badge()
			local card = grid and grid:FindFirstChild(entry.Name)
			local label = card and card:FindFirstChild("Badge")
			return label and label.Text or "missing"
		end
		entry:SetAttribute("Copies", base)
		reopen()
		h.frames(3)
		local first = badge()
		entry:SetAttribute("Copies", base + 1)
		task.wait(0.5)
		local live = badge()
		reopen()
		h.frames(3)
		local fresh = badge()
		h.check(res, "copies_change_changes_badge", first .. " -> " .. fresh, "different", fresh ~= first)
		h.check(res, "open_grid_badge_follows_copies", live, fresh, live == fresh)
		-- U15 (docs/GAME_DESIGN_REQUIREMENTS.md 4.22, owner 2026-11-30, approved as recommended): "The badge counts total
		-- owned (spares + 1, so 2 owned reads "x2") and redraws as copies land". Copies is the spares (Server/GachaService:
		-- "Copies counts the duplicates after the first"), so the badge reads "x" .. Copies + 1.
		local wantFirst, wantLive = "x" .. HudFormat.Short(base + 1), "x" .. HudFormat.Short(base + 2)
		h.check(res, "copies_badge_counts_total_owned", first, wantFirst, first == wantFirst)
		h.check(res, "copies_badge_live_counts_total_owned", live, wantLive, live == wantLive)
		entry:SetAttribute("Copies", original)
		restorePanels()
		local rf = ReplicatedStorage:FindFirstChild("UiTestSetupRequest")
		if rf then
			pcall(rf.InvokeServer, rf, "restore:index_states")
		end
	end

	---------------------------------------------------------------------------------------------------------------
	-- U20: design doc 4.20, REDUCED EFFECTS lands every animation at once; UiMotion.Pulse only checks Reduced() when it
	-- starts, so the spotlight ring started at script load keeps pulsing after the toggle turns on.
	function scenarios.reduced_tutorial_ring_still(res)
		h.waitGuis()
		local UiMotion = require(script.Parent.Parent:WaitForChild("UiMotion"))
		local TutorialSpotlight = require(script.Parent.Parent:WaitForChild("TutorialSpotlight"))
		local restoreAttrs = setAttrs({ ReduceEffects = false })
		local startsAnimated = not UiMotion.Reduced()
		h.check(res, "motion_not_reduced_at_start", startsAnimated, true, startsAnimated)
		local spot = TutorialSpotlight.new("UiTestSpotlightProbe", 1)
		spot.Root.Parent = playerGui
		spot.Root.Enabled = true
		local target = h.find("HudChrome/Grid/Index")
		if target then
			pcall(spot.Aim, target, 1 / 60, { Quiet = true })
		end
		task.wait(0.3)
		player:SetAttribute("ReduceEffects", true)
		h.frames(2)
		local low, high = math.huge, -math.huge
		local deadline = os.clock() + 1
		while os.clock() < deadline do
			local t = spot.RingStroke.Thickness
			low, high = math.min(low, t), math.max(high, t)
			h.frames(1)
		end
		h.check(
			res,
			"reduced_ring_thickness_still",
			("%.2f..%.2f"):format(low, high),
			"one value over 1 s",
			startsAnimated and high - low < 0.01
		)
		spot.Root:Destroy()
		restoreAttrs()
	end

	---------------------------------------------------------------------------------------------------------------
	-- U21: the duel toast is a 200 x 62 plate at TextSize 25 with no TextScaled, wrap or truncate; the longer cancel
	-- texts run past its edges. Each text is drawn into the real toast for two frames and measured there.
	function scenarios.ui_duel_toast_text_fits(res)
		h.waitGuis()
		local toast = h.find(Spec.Duel.Toast)
		h.check(res, "duel_toast_present", toast ~= nil, true, toast ~= nil)
		if not toast then
			return
		end
		local restorePanels = h.setPanels({}) -- an open panel hides the toast (DuelUi OnChange)
		local savedText, savedVisible = toast.Text, toast.Visible
		local texts = {}
		for _, text in Spec.Duel.CancelText do
			table.insert(texts, text)
		end
		table.sort(texts)
		local bad = {}
		toast.Visible = true
		for _, text in texts do
			toast.Text = text
			h.frames(2)
			local room = toast.AbsoluteSize.X - 16
			if toast.TextBounds.X > room then
				table.insert(bad, ("%s: %d > %d px"):format(text, math.ceil(toast.TextBounds.X), math.floor(room)))
			end
		end
		toast.Text, toast.Visible = savedText, savedVisible
		restorePanels()
		h.checkList(res, "duel_toast_texts_fit_plate", bad)
	end

	---------------------------------------------------------------------------------------------------------------
	-- Click post-conditions (UiSpec.Clicks ui_upgrade_refused_tile_recovers, ui_settings_footer_follows_tab)

	-- U16: ProgressionUi sets the tile inactive before BuyUpgrade and never reactivates it on a refusal (the
	-- progression_spy proxy answers false, "money"); it stays dead until Money changes.
	function after.upgrade_refused_tile_recovers(res, ctx)
		task.wait(0.5)
		local path = ctx.spec and (ctx.spec.Gui .. "/" .. ctx.spec.Path) or "?"
		local tile = h.find(path)
		h.check(res, "refused_tile_active_again", tile and tile.Active, true, tile ~= nil and tile.Active == true)
	end

	-- U17: setSettingsCategory switches the rows but the footer keeps "<n> SETTINGS" until the next layout pass.
	function after.settings_footer_follows_tab(res)
		local panel = h.find("RacerSettings/Panel")
		local footer = panel and panel:FindFirstChild("AnimeFooterLine", true)
		local text = footer and footer.Text or "missing"
		h.check(
			res,
			"settings_footer_profile_lines",
			text,
			"... PROFILE LINES",
			string.find(text, "PROFILE LINES$") ~= nil
		)
	end

	---------------------------------------------------------------------------------------------------------------
	-- Full-audit rulings 2026-11-30 (docs/audit/2026-11-29/rulings-2026-11-30.md), red first: D-09, ECON-01 / Day 7,
	-- ECON-06. Each sets LocalPlayer attributes locally (never replicated) and puts them back.

	-- ECON-01 / Day 7 (docs/GAME_DESIGN_REQUIREMENTS.md 4.46 "Daily rewards", owner 2026-11-30, approved as
	-- recommended): "After Day 7 the streak starts again at Day 1 the next day". Day 7 claimed yesterday: the popup
	-- offers Day 1 (Server/DailyLoginService pays Day 1) and no day of the new cycle is sealed yet.
	function scenarios.ui_daily_after_day7_shows_day_1(res)
		h.waitGuis()
		local restorePanels = h.setPanels({})
		local restoreAttrs = setAttrs({ DailyStreak = 7, DailyLast = today() - 1 })
		switch.Action("Daily")
		h.frames(3)
		local claim = h.find(DAILY.Content .. "/Claim")
		local text = claim and claim.Text or "missing"
		h.check(res, "daily_after_day7_claim_text", text, "CLAIM DAY 1", text == "CLAIM DAY 1")
		local sealed = {}
		local cards = h.find(DAILY.Content .. "/RewardCards")
		for day = 1, 7 do
			local card = cards and cards:FindFirstChild("Day" .. day)
			if card and card:FindFirstChild("Seal") then
				table.insert(sealed, "Day" .. day)
			end
		end
		h.check(res, "daily_after_day7_cards_present", cards ~= nil, true, cards ~= nil)
		h.checkList(res, "daily_after_day7_no_sealed_card", sealed)
		closeDaily()
		restoreAttrs()
		restorePanels()
	end

	-- D-09 (docs/GAME_DESIGN_REQUIREMENTS.md 7 "Read-only session", owner 2026-11-30, approved as recommended): a
	-- read-only session (DataReadOnly, set by Server/PlayerData) "sees a notice at once that stays until they leave:
	-- "This server runs an older version. Your progress here will not be saved. Rejoin to play on the latest
	-- version." (wording **proposed**)". Judged on every visible text in PlayerGui, at once and 3 s later.
	local READ_ONLY_NOTICE = {
		"This server runs an older version.",
		"Your progress here will not be saved.",
		"Rejoin to play on the latest version.",
	}
	local function shownNotice()
		local texts = {}
		for _, d in playerGui:GetDescendants() do
			if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" and h.visible(d) then
				table.insert(texts, d.Text)
			end
		end
		local all = table.concat(texts, " ")
		local missing = {}
		for _, sentence in READ_ONLY_NOTICE do
			if not string.find(all, sentence, 1, true) then
				table.insert(missing, sentence)
			end
		end
		return missing
	end
	function scenarios.ui_data_read_only_notice_shown(res)
		h.waitGuis()
		local restorePanels = h.setPanels({})
		local restoreAttrs = setAttrs({ DataReadOnly = true })
		local atOnce = nil
		waitUntil(function()
			atOnce = shownNotice()
			return #atOnce == 0
		end, 1)
		h.checkList(res, "read_only_notice_shown_at_once", atOnce)
		task.wait(3)
		h.checkList(res, "read_only_notice_stays", shownNotice())
		-- it stays over an open panel too (the whole session)
		h.setPanels({ "ShopUi/Backdrop" })
		h.frames(3)
		h.checkList(res, "read_only_notice_stays_over_panel", shownNotice())
		-- UiSpec.ReadOnlyNotice: its own ScreenGui, above every panel, display only; gone once DataReadOnly clears
		local RO = Spec.ReadOnlyNotice
		local gui = playerGui:FindFirstChild(RO.Gui)
		local message = h.find(RO.Gui .. "/" .. RO.Message)
		h.check(
			res,
			"read_only_notice_gui",
			gui and gui.ClassName or "missing",
			"ScreenGui",
			gui ~= nil and gui:IsA("ScreenGui")
		)
		local order = gui and gui:IsA("ScreenGui") and gui.DisplayOrder or -1
		h.check(res, "read_only_notice_display_order", order, RO.DisplayOrder, order == RO.DisplayOrder)
		local text = message and message.Text or "missing"
		h.check(res, "read_only_notice_text", text, RO.Text, text == RO.Text)
		local clickable = {}
		for _, d in gui and gui:GetDescendants() or {} do
			if d:IsA("GuiButton") or (d:IsA("GuiObject") and d.Active) then
				table.insert(clickable, d.Name)
			end
		end
		h.checkList(res, "read_only_notice_takes_no_click", clickable)
		restoreAttrs()
		local gone = waitUntil(function()
			return player:GetAttribute("DataReadOnly") == true or playerGui:FindFirstChild(RO.Gui) == nil
		end, 1)
		h.check(res, "read_only_notice_follows_attribute", gone, true, gone == true)
		restorePanels()
	end

	-- ECON-06 (docs/MONETIZATION_SPEC.md "Restricted players", owner 2026-11-30, approved as recommended): "for a
	-- paid-luck product (`MonetizationConfig.PaidLuck`) a restricted buyer's Gift button shows the same message and
	-- never prompts". The same message is the Buy button's (UiSpec.Shop.Restricted). The Money pack (not paid luck)
	-- keeps its Gift. The restriction lands after the Shop is built, as PassService's late answer does.
	-- Studio only, and the recipient half is server-side (GiftTests): one test client has no second player to pick.
	function scenarios.ui_shop_gift_restricted_paid_luck(res)
		h.waitGuis()
		local MonetizationConfig = require(Shared:WaitForChild("MonetizationConfig"))
		local SH = Spec.Shop
		local restoreAttrs = setAttrs({ PaidRandomRestricted = false })
		local restorePanels = h.setPanels({ "ShopUi/Backdrop" })
		h.frames(3)
		player:SetAttribute("PaidRandomRestricted", true)
		h.frames(3)
		local items = h.find(SH.Items)
		local bundleIds = {}
		for _, product in MonetizationConfig.Products do
			if product.Section == "Bundle" then
				bundleIds[product.Id] = true
			end
		end
		local function giftOf(id)
			-- ECON-06 / MONETIZATION_SPEC "Restricted players": "a restricted buyer's Gift button shows the same message
			-- and never prompts" applies to every paid-luck product, the bundle too. ShopUi names the bundle's card by
			-- its UI name (UiSpec.Shop.Bundle), not its product id, so the bundle is looked up by that name.
			local box = items and items:FindFirstChild(bundleIds[id] and SH.Bundle or id, true)
			return box, box and box:FindFirstChild("Gift", true)
		end
		local function boxText(box)
			local texts = {}
			for _, d in box and box:GetDescendants() or {} do
				if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" and h.visible(d) then
					table.insert(texts, d.Name .. "=" .. d.Text)
				end
			end
			return table.concat(texts, " | ")
		end
		local bad = {}
		for _, product in MonetizationConfig.Products do
			if MonetizationConfig.PaidLuck[product.Id] and (product.GiftProductId or 0) > 0 then
				local box, gift = giftOf(product.Id)
				if not gift then
					table.insert(bad, product.Id .. ": no Gift button")
				else
					local reason = box:FindFirstChild("GiftReason", true)
					local says = string.find(gift.Text, SH.Restricted, 1, true) ~= nil
						or (reason and h.visible(reason) and string.find(reason.Text, SH.Restricted, 1, true) ~= nil)
					if not says then
						table.insert(
							bad,
							product.Id .. ": Gift shows no '" .. SH.Restricted .. "' (" .. boxText(box) .. ")"
						)
					end
					if gift.Active then
						table.insert(bad, product.Id .. ": Gift still Active (would open the picker)")
					end
				end
			end
		end
		h.checkList(res, "shop_gift_restricted_paid_luck_blocked", bad)
		local _, moneyGift = giftOf("potion_money_pack")
		h.check(
			res,
			"shop_gift_money_pack_still_open",
			moneyGift and tostring(moneyGift.Active) or "missing",
			"true",
			moneyGift ~= nil and moneyGift.Active == true
		)
		player:SetAttribute("PaidRandomRestricted", false)
		h.frames(3)
		local _, luckGift = giftOf("potion_luck_pack")
		h.check(
			res,
			"shop_gift_unrestricted_paid_luck_open",
			luckGift and tostring(luckGift.Active) or "missing",
			"true",
			luckGift ~= nil and luckGift.Active == true
		)
		restoreAttrs()
		restorePanels()
	end

	return {
		Scenarios = scenarios,
		After = after,
		Names = {
			"ui_daily_missed_day_shows_day_1",
			"ui_upgrades_hud_stays_hidden",
			"ui_rebirth_footer_follows_level",
			"ui_item_menu_gamepad_focus",
			"ui_roll_options_gamepad_focus",
			"ui_roll_odds_one_format",
			"ui_duel_invite_not_shown_after_expiry",
			"ui_daily_auto_open_waits_for_panel",
			"ui_quests_open_view_follows_progress",
			"full_bleed_guis_cover_screen",
			"ui_bonus_and_loading_do_not_overlap",
			"ui_backpack_copies_badge",
			"reduced_tutorial_ring_still",
			"ui_duel_toast_text_fits",
			"ui_duel_pick_close_cancels",
			"ui_duel_pick_target_left_quiet",
			"ui_daily_after_day7_shows_day_1",
			"ui_data_read_only_notice_shown",
			"ui_shop_gift_restricted_paid_luck",
		},
		-- Run alone with UiTestScenario: ui_roll_emphasized would judge this emphasized roll in a full run
		Alone = { "ui_emphasized_roll_never_over_panel" },
	}
end

return Audit
