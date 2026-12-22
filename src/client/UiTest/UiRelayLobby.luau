--!nonstrict
-- The relay lobby UI (design doc 4.57; docs/RELAY_SPEC.md section 7, all proposed; Client/RelayUi). Studio scenario:
--   ui_relay_lobby  the start-pad prompt (RelayPrompt on every StartPad part, shown by RelayLook.PromptShown), the Relay
--                   panel (title, the 3-slot strip in leg order with HOST / READY / INVITED / OPEN against
--                   RelayLook.Slots, the friend picker with free friends only, START lit only with a friend ready, LEAVE),
--                   the guest's view (strip only), the accept card (text, ACCEPT / DECLINE, the 15 s close), the Closed
--                   toasts (RelayLook.ClosedText; a declined invite leaves the lobby open), the clear-down (RelayState
--                   cleared: the host's panel back to the no-lobby view, a guest's closed), and the drawn
--                   layout at the view it runs in (desktop and phone: run it at both): inside the screen, 13 px text that
--                   fits, no outline under 16 px, no button over another, every button and friend row 40 tall in the
--                   frame's units (design doc 4.42; RelayLook.BUTTON_H / ROW_H, the panel's UnitPx attribute).
-- Nothing reaches the server: the scenario drives Client/RelayUi through its test seam (RelayUi/RelayTest: Feed fakes the
-- server's Remotes.Relay messages and a friend list, Press runs the buttons' own handlers, Offline logs the sends in the
-- Sent attribute instead of firing them). RelayState is set locally only and put back after.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local CollectionService = game:GetService("CollectionService")

local FLOOR = 13 -- px on screen (design doc 4.42)
local OUTLINE_FLOOR = 16 -- no outline under 16 px (design doc 4.42)
local PHONE_MAX = 500 -- UiSpec.PhoneMaxHeight

local FRIENDS = {
	{ UserId = 990001, Name = "UiRelayAki", Free = true },
	{ UserId = 990002, Name = "UiRelayMika", Free = true },
	{ UserId = 990003, Name = "UiRelayBusy", Free = false },
}

local Module = {}

local function drawn(gui)
	local o = gui
	while o and o:IsA("GuiObject") do
		if not o.Visible then
			return false
		end
		o = o.Parent
	end
	local root = gui:FindFirstAncestorWhichIsA("LayerCollector")
	return root == nil or root.Enabled
end
local function scaleOf(gui)
	local scale, o = 1, gui
	while o and not o:IsA("LayerCollector") do
		local s = o:FindFirstChildOfClass("UIScale")
		if s and s.Name ~= "MotionScale" and s.Name ~= "HoverScale" then
			scale *= s.Scale
		end
		o = o.Parent
	end
	return scale
end
local function screenPx(t)
	if t.TextScaled then
		local limit = t:FindFirstChildOfClass("UITextSizeConstraint")
		return math.min(t.TextBounds.Y, limit and limit.MaxTextSize * scaleOf(t) or math.huge)
	end
	return t.TextSize * scaleOf(t)
end
local function rectOf(g)
	local p, s = g.AbsolutePosition, g.AbsoluteSize
	return { x0 = p.X, y0 = p.Y, x1 = p.X + s.X, y1 = p.Y + s.Y }
end
local function inside(inner, outer)
	return inner.x0 >= outer.x0 - 0.5
		and inner.y0 >= outer.y0 - 0.5
		and inner.x1 <= outer.x1 + 0.5
		and inner.y1 <= outer.y1 + 0.5
end
local function overlap(a, b)
	return a.x0 < b.x1 - 0.5 and b.x0 < a.x1 - 0.5 and a.y0 < b.y1 - 0.5 and b.y0 < a.y1 - 0.5
end
local function rstr(r)
	return ("(%d,%d %dx%d)"):format(r.x0, r.y0, r.x1 - r.x0, r.y1 - r.y0)
end

-- h: check
function Module.Build(h)
	local scenarios = {}
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local Look = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RelayLook"))
	local UiSpec = require(script.Parent:WaitForChild("UiSpec"))
	local PanelSwitch = require(script.Parent.Parent:WaitForChild("PanelSwitch"))
	local T = Look.Text

	local function settle(n)
		for _ = 1, n or 3 do
			RunService.RenderStepped:Wait()
		end
	end
	local function textOf(node)
		return node and (node:IsA("TextLabel") or node:IsA("TextButton")) and node.Text or "missing"
	end
	local function parts()
		local gui = playerGui:FindFirstChild("RelayUi")
		local seam = gui and gui:FindFirstChild("RelayTest")
		local panel = gui and gui:FindFirstChild("RelayPanel")
		return {
			Gui = gui,
			Seam = seam,
			Feed = seam and seam:FindFirstChild("Feed"),
			Press = seam and seam:FindFirstChild("Press"),
			Panel = panel,
			Title = panel and panel:FindFirstChild("Title", true),
			Strip = panel and panel:FindFirstChild("Strip"),
			Friends = panel and panel:FindFirstChild("Friends"),
			Empty = panel and panel:FindFirstChild("Empty"),
			Start = panel and panel:FindFirstChild("Start"),
			Leave = panel and panel:FindFirstChild("Leave"),
			Close = panel and panel:FindFirstChild("Close"),
			Invite = gui and gui:FindFirstChild("InvitePanel"),
			Toast = gui and gui:FindFirstChild("Toast"),
		}
	end
	-- The harness's motion waits (UiSpec.Waits, as setPanels): a panel that opened (the handscroll unroll and ink-in,
	-- design doc 4.46, and its first fit in the band) is measured once PanelMotion has passed; one that is closing must be
	-- hidden within PanelClose (its roll-up), so a close check never reads it mid-roll. Bounded; the checks still assert.
	local function openNow()
		return { Relay = PanelSwitch.IsOpen("Relay"), RelayInvite = PanelSwitch.IsOpen("RelayInvite") }
	end
	local function settleMotion(p, before)
		settle(1) -- the seam's BindableEvents run deferred (Workspace.SignalBehavior): let the handler act first
		local reduced = GuiService.ReducedMotionEnabled or player:GetAttribute("ReduceEffects") == true
		local now = openNow()
		if not reduced and ((now.Relay and not before.Relay) or (now.RelayInvite and not before.RelayInvite)) then
			task.wait(UiSpec.Waits.PanelMotion)
		end
		local deadline = os.clock() + UiSpec.Waits.PanelClose
		while
			os.clock() < deadline
			and (
				(p.Panel.Visible and not PanelSwitch.IsOpen("Relay"))
				or (p.Invite.Visible and not PanelSwitch.IsOpen("RelayInvite"))
			)
		do
			task.wait()
		end
		settle(3)
	end
	local function feed(p, msg)
		local before = openNow()
		p.Feed:Fire(msg)
		settleMotion(p, before)
	end
	local function press(p, what)
		local before = openNow()
		p.Press:Fire(what)
		settleMotion(p, before)
	end
	-- Runs fn (a close or open outside the seam: PanelSwitch, RelayState) and settles the same way.
	local function acted(p, fn)
		local before = openNow()
		fn()
		settleMotion(p, before)
	end
	local function sent(p)
		local ok, log = pcall(HttpService.JSONDecode, HttpService, p.Seam:GetAttribute("Sent") or "[]")
		return ok and type(log) == "table" and log or {}
	end
	local function lastSent(p)
		local log = sent(p)
		local last = log[#log]
		if not last then
			return "none", #log
		end
		local words = {}
		for i, v in last do
			words[i] = tostring(v) -- Respond carries a boolean
		end
		return table.concat(words, ","), #log
	end
	local function nameOf(id)
		if id == player.UserId then
			return player.DisplayName
		end
		for _, f in FRIENDS do
			if f.UserId == id then
				return f.Name
			end
		end
		return "missing"
	end
	local function friendRows(p)
		local list = {}
		for _, c in p.Friends and p.Friends:GetChildren() or {} do
			if c:IsA("GuiButton") and drawn(c) then
				table.insert(list, c.Name)
			end
		end
		table.sort(list)
		return table.concat(list, ",")
	end
	local function wantRows(lobby)
		local list = {}
		for _, f in Look.Pickable(FRIENDS, lobby, player.UserId) do
			table.insert(list, "Friend_" .. f.UserId)
		end
		table.sort(list)
		return table.concat(list, ",")
	end

	-- The strip against RelayLook.Slots: LEG n, the name (or blank when open) and the mark, slot by slot.
	local function judgeStrip(res, p, lobby, tag)
		local bad = {}
		for i, slot in Look.Slots(lobby) do
			local node = p.Strip and p.Strip:FindFirstChild("Slot" .. i)
			if not (node and drawn(node)) then
				table.insert(bad, "Slot" .. i .. " not drawn")
			else
				local leg, name, mark =
					node:FindFirstChild("Leg"), node:FindFirstChild("Name"), node:FindFirstChild("Mark")
				local wantName = slot.UserId and nameOf(slot.UserId) or ""
				if textOf(leg) ~= Look.LegText(i) then
					table.insert(bad, ("Slot%d Leg %q, want %q"):format(i, textOf(leg), Look.LegText(i)))
				end
				if textOf(name) ~= wantName then
					table.insert(bad, ("Slot%d Name %q, want %q"):format(i, textOf(name), wantName))
				end
				if textOf(mark) ~= slot.Mark then
					table.insert(bad, ("Slot%d Mark %q, want %q"):format(i, textOf(mark), slot.Mark))
				end
			end
		end
		h.checkList(res, tag .. "_strip", bad)
	end

	-- The drawn layout of a card (the panel or the accept card): inside the screen and its frame, every drawn text
	-- 13 px or more and fitting, no outline under 16 px, no button over another.
	local function judgeLayout(res, card, tag)
		local screen = rectOf(card:FindFirstAncestorWhichIsA("LayerCollector"))
		local frame = rectOf(card)
		h.check(res, tag .. "_on_screen", rstr(frame), "inside " .. rstr(screen), inside(frame, screen))
		local small, cut, outlined, outside, buttons = {}, {}, {}, {}, {}
		for _, d in card:GetDescendants() do
			if d:IsA("GuiObject") and drawn(d) then
				if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" and d.TextTransparency < 0.9 then
					local px = screenPx(d)
					if px < FLOOR - 0.01 then
						table.insert(small, ("%s %.1f px"):format(d.Name, px))
					end
					if not d.TextFits then
						table.insert(cut, d.Name .. " " .. d.Text)
					end
					local stroke = d:FindFirstChildOfClass("UIStroke")
					local textStroke = stroke
						and stroke.Enabled
						and stroke.ApplyStrokeMode == Enum.ApplyStrokeMode.Contextual
						and stroke.Transparency < 0.9
					if textStroke and px < OUTLINE_FLOOR - 0.01 then
						table.insert(outlined, ("%s %.1f px"):format(d.Name, px))
					end
				end
				if d:IsA("GuiButton") then
					table.insert(buttons, d)
					if not inside(rectOf(d), frame) then
						table.insert(outside, d.Name .. " " .. rstr(rectOf(d)))
					end
				end
			end
		end
		local hits = {}
		for i = 1, #buttons do
			for j = i + 1, #buttons do
				local a, b = buttons[i], buttons[j]
				if not (a:IsAncestorOf(b) or b:IsAncestorOf(a)) and overlap(rectOf(a), rectOf(b)) then
					table.insert(hits, a.Name .. " over " .. b.Name)
				end
			end
		end
		h.checkList(res, tag .. "_text_13px", small)
		h.checkList(res, tag .. "_text_fits", cut)
		h.checkList(res, tag .. "_no_outline_under_16px", outlined)
		h.checkList(res, tag .. "_buttons_inside", outside)
		h.checkList(res, tag .. "_buttons_apart", hits)
	end

	-- Design doc 4.42: buttons 40 tall in the frame's units, so 40 x the frame's px per unit (the card's UnitPx
	-- attribute, AnimeSkin g.k) x any UIScale above, on screen; within 1.5 px for rounding.
	local function judgeHeights(res, card, buttons, units, tag)
		local k = card:GetAttribute("UnitPx")
		h.check(res, tag .. "_unit_px", k, "a number", type(k) == "number")
		if type(k) ~= "number" then
			return
		end
		local bad, measured = {}, 0
		for _, b in buttons do
			if b and drawn(b) then
				measured += 1
				-- every UIScale above, the open tween's and hover's too: AbsoluteSize carries them all
				local scale, o = 1, b
				while o and not o:IsA("LayerCollector") do
					local s = o:FindFirstChildOfClass("UIScale")
					scale *= s and s.Scale or 1
					o = o.Parent
				end
				local want = math.floor(units * k + 0.5) * scale
				local got = b.AbsoluteSize.Y
				if math.abs(got - want) > 1.5 then
					table.insert(bad, ("%s %.1f px, want %.1f"):format(b.Name, got, want))
				end
			end
		end
		h.check(res, tag .. "_judged", measured, ">= 1", measured >= 1)
		h.checkList(res, tag, bad)
	end
	local function rowButtons(p)
		local list = {}
		for _, c in p.Friends and p.Friends:GetChildren() or {} do
			if c:IsA("GuiButton") then
				table.insert(list, c)
			end
		end
		return list
	end

	function scenarios.ui_relay_lobby(res)
		local p = parts()
		h.check(res, "relay_gui", p.Gui and p.Gui.ClassName or "missing", "ScreenGui RelayUi", p.Gui ~= nil)
		h.check(res, "relay_seam", p.Feed and p.Press and "ok" or "missing", "RelayTest/Feed, Press", p.Feed ~= nil)
		if not (p.Gui and p.Feed and p.Press and p.Panel and p.Invite and p.Toast) then
			h.check(res, "relay_parts", "missing", "RelayPanel, InvitePanel, Toast", false)
			return
		end
		local phone = workspace.CurrentCamera.ViewportSize.Y <= PHONE_MAX
		h.check(res, "relay_view", phone and "phone" or "desktop", "either", true)
		local savedState, savedHost = player:GetAttribute("RelayState"), player:GetAttribute("RelayHost")
		local me = player.UserId
		p.Seam:SetAttribute("Offline", true)
		p.Seam:SetAttribute("Sent", "[]")
		press(p, "Reset")
		player:SetAttribute("RelayState", nil)
		feed(p, { Kind = "TestFriends", Friends = FRIENDS })

		-- the start-pad prompt
		local pads, promptBad = CollectionService:GetTagged("StartPad"), {}
		local wantOn = Look.PromptShown(Look.Attributes(player))
		for _, pad in pads do
			local prompt = pad:FindFirstChild("RelayPrompt")
			if not (prompt and prompt:IsA("ProximityPrompt")) then
				table.insert(promptBad, pad:GetFullName() .. " has no RelayPrompt")
			elseif prompt.ActionText ~= T.PromptAction or prompt.ObjectText ~= T.PromptObject then
				table.insert(promptBad, ("%q / %q"):format(prompt.ActionText, prompt.ObjectText))
			elseif prompt.Enabled ~= wantOn then
				table.insert(promptBad, ("Enabled %s, want %s"):format(tostring(prompt.Enabled), tostring(wantOn)))
			end
		end
		h.check(res, "relay_start_pads", #pads, ">= 1", #pads >= 1)
		h.checkList(res, "relay_prompt", promptBad)
		-- one prompt per pad: a fake pad (client only, far below the map, no touch) streams out and back, loses and
		-- regains its tag, and is destroyed; the live prompt count (RelayTest.Prompts) never keeps a dead one
		local function livePrompts()
			return p.Seam:GetAttribute("Prompts")
		end
		local function promptsOn(pad)
			local n = 0
			for _, child in pad:GetChildren() do
				if child.Name == "RelayPrompt" then
					n += 1
				end
			end
			return n
		end
		local promptsBefore = livePrompts()
		h.check(res, "relay_prompt_count", promptsBefore, #pads, promptsBefore == #pads)
		local fake = Instance.new("Part")
		fake.Name = "RelayUiTestPad"
		fake.Anchored, fake.CanCollide, fake.CanTouch, fake.CanQuery = true, false, false, false
		fake.Transparency, fake.Size, fake.Position = 1, Vector3.new(4, 1, 4), Vector3.new(0, -400, 0)
		CollectionService:AddTag(fake, "StartPad")
		fake.Parent = workspace
		settle(3)
		h.check(res, "relay_fake_pad_prompt", promptsOn(fake), 1, promptsOn(fake) == 1)
		h.check(res, "relay_fake_pad_counted", livePrompts(), promptsBefore + 1, livePrompts() == promptsBefore + 1)
		fake.Parent = nil -- streamed out
		settle(3)
		h.check(res, "relay_stream_out_drops", livePrompts(), promptsBefore, livePrompts() == promptsBefore)
		h.check(res, "relay_stream_out_destroys", promptsOn(fake), 0, promptsOn(fake) == 0)
		fake.Parent = workspace -- streamed back in
		settle(3)
		h.check(res, "relay_stream_in_one", promptsOn(fake), 1, promptsOn(fake) == 1)
		h.check(res, "relay_stream_in_counted", livePrompts(), promptsBefore + 1, livePrompts() == promptsBefore + 1)
		CollectionService:RemoveTag(fake, "StartPad")
		settle(3)
		h.check(
			res,
			"relay_untag_drops",
			livePrompts(),
			promptsBefore,
			livePrompts() == promptsBefore and promptsOn(fake) == 0
		)
		CollectionService:AddTag(fake, "StartPad")
		settle(3)
		h.check(res, "relay_retag_one", promptsOn(fake), 1, promptsOn(fake) == 1 and livePrompts() == promptsBefore + 1)
		fake:Destroy()
		settle(3)
		h.check(res, "relay_destroy_drops", livePrompts(), promptsBefore, livePrompts() == promptsBefore)

		-- the panel before any lobby: the strip all open, the free friends, no START or LEAVE
		press(p, "Open")
		h.check(res, "relay_panel_opens", drawn(p.Panel), true, drawn(p.Panel))
		h.check(res, "relay_title", textOf(p.Title), T.Title, textOf(p.Title) == T.Title)
		judgeStrip(res, p, nil, "relay_no_lobby")
		local rows, want = friendRows(p), wantRows(nil)
		h.check(res, "relay_picker_free_friends", rows, want, rows == want)
		judgeHeights(res, p.Panel, rowButtons(p), Look.ROW_H, "relay_rows_40")
		h.check(res, "relay_no_lobby_no_start", p.Start and drawn(p.Start), false, not (p.Start and drawn(p.Start)))
		h.check(res, "relay_no_lobby_no_leave", p.Leave and drawn(p.Leave), false, not (p.Leave and drawn(p.Leave)))
		press(p, "Invite:" .. FRIENDS[1].UserId)
		local line = lastSent(p)
		h.check(res, "relay_invite_sends", line, "Invite," .. FRIENDS[1].UserId, line == "Invite," .. FRIENDS[1].UserId)

		-- the host's lobby: one pending
		player:SetAttribute("RelayState", "Lobby")
		local lobby = { Kind = "Lobby", Host = me, Players = { me }, Pending = { FRIENDS[1].UserId } }
		feed(p, lobby)
		judgeStrip(res, p, lobby, "relay_host_pending")
		rows, want = friendRows(p), wantRows(lobby)
		h.check(res, "relay_picker_skips_pending", rows, want, rows == want)
		local startShown = p.Start ~= nil and drawn(p.Start)
		h.check(res, "relay_start_shown_host", startShown, true, startShown)
		h.check(
			res,
			"relay_start_unlit",
			p.Start and p.Start:GetAttribute("Lit"),
			false,
			p.Start and p.Start:GetAttribute("Lit") == false
		)
		h.check(res, "relay_start_text", textOf(p.Start), T.Start, textOf(p.Start) == T.Start)
		h.check(res, "relay_leave_text", textOf(p.Leave), T.Leave, textOf(p.Leave) == T.Leave and drawn(p.Leave))
		local _, before = lastSent(p)
		press(p, "Start")
		local _, after = lastSent(p)
		h.check(res, "relay_start_unlit_sends_nothing", after - before, 0, after == before)

		-- one friend ready: START lit and sends Start
		lobby = { Kind = "Lobby", Host = me, Players = { me, FRIENDS[1].UserId }, Pending = {} }
		feed(p, lobby)
		judgeStrip(res, p, lobby, "relay_host_ready")
		h.check(res, "relay_start_lit", p.Start:GetAttribute("Lit"), true, p.Start:GetAttribute("Lit") == true)
		judgeHeights(res, p.Panel, { p.Start, p.Leave }, Look.BUTTON_H, "relay_buttons_40")
		press(p, "Start")
		line = lastSent(p)
		h.check(res, "relay_start_sends", line, "Start", line == "Start")

		-- full: no rows, LOBBY FULL. A later Lobby redraws the strip but does not reopen a closed panel (PR #48 review)
		press(p, "Close")
		lobby = { Kind = "Lobby", Host = me, Players = { me, FRIENDS[1].UserId }, Pending = { FRIENDS[2].UserId } }
		feed(p, lobby)
		h.check(res, "relay_host_update_no_reopen", drawn(p.Panel), false, not drawn(p.Panel))
		press(p, "Open")
		judgeStrip(res, p, lobby, "relay_full")
		rows = friendRows(p)
		h.check(res, "relay_full_no_rows", rows, "", rows == "")
		local full = p.Empty and drawn(p.Empty) and p.Empty.Text == T.Full
		h.check(res, "relay_full_text", textOf(p.Empty), T.Full, full)
		judgeLayout(res, p.Panel, "relay_panel")

		-- a declined invite keeps the lobby open, with a toast (a Closed is a notice, RELAY_SPEC 7)
		feed(p, { Kind = "Closed", Reason = "Declined" })
		task.wait(0.2)
		h.check(res, "relay_declined_keeps_panel", drawn(p.Panel), true, drawn(p.Panel))
		local toastOk = drawn(p.Toast) and p.Toast.Text == Look.ClosedText("Declined")
		h.check(res, "relay_declined_toast", textOf(p.Toast), Look.ClosedText("Declined"), toastOk)

		-- LEAVE
		press(p, "Leave")
		line = lastSent(p)
		h.check(res, "relay_leave_sends", line, "Leave", line == "Leave")
		h.check(res, "relay_leave_closes", drawn(p.Panel), false, not drawn(p.Panel))
		acted(p, function()
			player:SetAttribute("RelayState", nil) -- the server ends this player's lobby after Leave
		end)
		h.check(res, "relay_left_stays_closed", drawn(p.Panel), false, not drawn(p.Panel))

		-- the guest's view: the strip only
		lobby = { Kind = "Lobby", Host = FRIENDS[1].UserId, Players = { FRIENDS[1].UserId, me }, Pending = {} }
		feed(p, lobby)
		h.check(res, "relay_guest_panel_opens", drawn(p.Panel), true, drawn(p.Panel))
		judgeStrip(res, p, lobby, "relay_guest")
		rows = friendRows(p)
		h.check(res, "relay_guest_no_picker", rows, "", rows == "" and not (p.Friends and drawn(p.Friends)))
		h.check(res, "relay_guest_no_start", p.Start and drawn(p.Start), false, not drawn(p.Start))
		h.check(res, "relay_guest_leave", p.Leave and drawn(p.Leave), true, drawn(p.Leave))
		judgeLayout(res, p.Panel, "relay_guest_panel")
		press(p, "Close")
		local later = {
			Kind = "Lobby",
			Host = FRIENDS[1].UserId,
			Players = { FRIENDS[1].UserId, me },
			Pending = { FRIENDS[2].UserId },
		}
		feed(p, later)
		h.check(res, "relay_guest_update_no_reopen", drawn(p.Panel), false, not drawn(p.Panel))
		press(p, "Open")
		judgeStrip(res, p, later, "relay_guest_update")

		-- the host left: HOST LEFT; the guest's lobby clears (RelayState nil) and the panel closes
		player:SetAttribute("RelayState", "Lobby")
		settle(2)
		feed(p, { Kind = "Closed", Reason = "HostLeft" })
		toastOk = drawn(p.Toast) and p.Toast.Text == Look.ClosedText("HostLeft")
		h.check(res, "relay_closed_toast", textOf(p.Toast), Look.ClosedText("HostLeft"), toastOk)
		h.check(res, "relay_closed_alone_keeps_panel", drawn(p.Panel), true, drawn(p.Panel))
		judgeLayout(res, p.Toast, "relay_toast")
		acted(p, function()
			player:SetAttribute("RelayState", nil)
		end)
		h.check(res, "relay_guest_cleared_closes", drawn(p.Panel), false, not drawn(p.Panel))

		-- the host's lobby clears (nobody accepted or pending): the panel stays, back to the no-lobby view
		lobby = { Kind = "Lobby", Host = me, Players = { me }, Pending = { FRIENDS[1].UserId } }
		player:SetAttribute("RelayState", "Lobby")
		feed(p, lobby)
		acted(p, function()
			player:SetAttribute("RelayState", nil)
		end)
		h.check(res, "relay_host_cleared_keeps_panel", drawn(p.Panel), true, drawn(p.Panel))
		judgeStrip(res, p, nil, "relay_host_cleared")
		rows, want = friendRows(p), wantRows(nil)
		h.check(res, "relay_host_cleared_picker", rows, want, rows == want)
		h.check(res, "relay_host_cleared_no_start", drawn(p.Start), false, not drawn(p.Start))

		-- Ended: a notice too
		press(p, "Reset")
		feed(p, { Kind = "Closed", Reason = "Ended" })
		toastOk = drawn(p.Toast) and p.Toast.Text == Look.ClosedText("Ended")
		h.check(res, "relay_ended_toast", textOf(p.Toast), Look.ClosedText("Ended"), toastOk)

		-- Running closes the panel
		feed(p, { Kind = "Lobby", Host = me, Players = { me, FRIENDS[1].UserId }, Pending = {} })
		acted(p, function()
			player:SetAttribute("RelayState", "Running")
		end)
		h.check(res, "relay_running_closes_panel", drawn(p.Panel), false, not drawn(p.Panel))
		player:SetAttribute("RelayState", nil)

		-- the accept card
		local host = FRIENDS[2]
		feed(p, { Kind = "Invited", Host = host.UserId, Seconds = 15 })
		local inviteText = p.Invite:FindFirstChild("Text")
		local cardShown = drawn(p.Invite)
		h.check(res, "relay_card_shown", cardShown, true, cardShown)
		local got = textOf(inviteText)
		local textOk = got == Look.InviteText(host.Name, 15) or got == Look.InviteText(host.Name, 14)
		h.check(res, "relay_card_text", got, Look.InviteText(host.Name, 15), textOk)
		local cardTitle = p.Invite:FindFirstChild("Title", true)
		h.check(res, "relay_card_title", textOf(cardTitle), T.InviteTitle, textOf(cardTitle) == T.InviteTitle)
		local accept, decline = p.Invite:FindFirstChild("Accept"), p.Invite:FindFirstChild("Decline")
		h.check(res, "relay_card_accept", textOf(accept), T.Accept, textOf(accept) == T.Accept)
		h.check(res, "relay_card_decline", textOf(decline), T.Decline, textOf(decline) == T.Decline)
		judgeLayout(res, p.Invite, "relay_card")
		judgeHeights(res, p.Invite, { accept, decline }, Look.BUTTON_H, "relay_card_buttons_40")
		press(p, "Accept")
		line = lastSent(p)
		h.check(res, "relay_accept_sends", line, "Respond,true", line == "Respond,true")
		h.check(res, "relay_accept_closes", drawn(p.Invite), false, not drawn(p.Invite))
		feed(p, { Kind = "Invited", Host = host.UserId, Seconds = 15 })
		press(p, "Decline")
		line = lastSent(p)
		h.check(res, "relay_decline_sends", line, "Respond,false", line == "Respond,false")
		h.check(res, "relay_decline_closes", drawn(p.Invite), false, not drawn(p.Invite))
		-- a Closed closes the card
		feed(p, { Kind = "Invited", Host = host.UserId, Seconds = 15 })
		local _, sentBefore = lastSent(p)
		feed(p, { Kind = "Closed", Reason = "Timeout" })
		h.check(res, "relay_closed_closes_card", drawn(p.Invite), false, not drawn(p.Invite))
		local _, sentAfter = lastSent(p)
		h.check(res, "relay_closed_card_sends_nothing", sentAfter - sentBefore, 0, sentAfter == sentBefore)
		-- unanswered: the card closes 1 s after its seconds run out
		feed(p, { Kind = "Invited", Host = host.UserId, Seconds = 1 })
		task.wait(0.5)
		h.check(res, "relay_card_waits", drawn(p.Invite), true, drawn(p.Invite))
		_, sentBefore = lastSent(p)
		task.wait(2)
		h.check(res, "relay_card_times_out", drawn(p.Invite), false, not drawn(p.Invite))
		_, sentAfter = lastSent(p)
		h.check(res, "relay_timeout_sends_nothing", sentAfter - sentBefore, 0, sentAfter == sentBefore)

		-- dismissed any other way, the live card answers no once: another panel opening over it, then Escape or the X
		-- (PanelSwitch.Close)
		local function dismissed(name, close)
			feed(p, { Kind = "Invited", Host = host.UserId, Seconds = 15 })
			local _, n0 = lastSent(p)
			acted(p, close)
			local last, n1 = lastSent(p)
			h.check(res, name, last .. " x" .. (n1 - n0), "Respond,false x1", last == "Respond,false" and n1 == n0 + 1)
			h.check(res, name .. "_closes", drawn(p.Invite), false, not drawn(p.Invite))
			acted(p, function()
				PanelSwitch.Close("RelayInvite")
			end)
			local _, n2 = lastSent(p)
			h.check(res, name .. "_once", n2 - n1, 0, n2 == n1)
		end
		dismissed("relay_card_other_panel_declines", function()
			press(p, "Open")
		end)
		press(p, "Close")
		dismissed("relay_card_escape_declines", function()
			PanelSwitch.Close("RelayInvite")
		end)

		-- a card held back by another page's close guard (Team Setup's unsaved draft) is not on screen: nothing is sent;
		-- once it shows, it counts down and ACCEPT answers yes
		press(p, "Open")
		PanelSwitch.SetCloseGuard("Relay", function()
			return true
		end)
		local _, g0 = lastSent(p)
		feed(p, { Kind = "Invited", Host = host.UserId, Seconds = 15 })
		h.check(res, "relay_card_guard_hidden", drawn(p.Invite), false, not drawn(p.Invite))
		local _, g1 = lastSent(p)
		h.check(res, "relay_card_guard_sends_nothing", g1 - g0, 0, g1 == g0)
		PanelSwitch.SetCloseGuard("Relay", nil)
		PanelSwitch.ForceClose("Relay")
		task.wait(1)
		settle(3)
		h.check(res, "relay_card_after_guard_shows", drawn(p.Invite), true, drawn(p.Invite))
		local _, g2 = lastSent(p)
		h.check(res, "relay_card_after_guard_sends_nothing", g2 - g0, 0, g2 == g0)
		local shownText = textOf(p.Invite:FindFirstChild("Text"))
		task.wait(1.2)
		local laterText = textOf(p.Invite:FindFirstChild("Text"))
		h.check(res, "relay_card_after_guard_counts", laterText, "~= " .. shownText, laterText ~= shownText)
		press(p, "Accept")
		line = lastSent(p)
		h.check(res, "relay_card_after_guard_accepts", line, "Respond,true", line == "Respond,true")

		-- a Closed that lands while the held-back card waits for its delayed open: the card does not come up afterwards
		press(p, "Open")
		PanelSwitch.SetCloseGuard("Relay", function()
			return true
		end)
		feed(p, { Kind = "Invited", Host = host.UserId, Seconds = 15 })
		PanelSwitch.SetCloseGuard("Relay", nil)
		local _, c0 = lastSent(p)
		PanelSwitch.ForceClose("Relay")
		feed(p, { Kind = "Closed", Reason = "Timeout" })
		task.wait(1)
		settle(3)
		h.check(res, "relay_card_closed_while_held_stays_shut", drawn(p.Invite), false, not drawn(p.Invite))
		local _, c1 = lastSent(p)
		h.check(res, "relay_card_closed_while_held_sends_nothing", c1 - c0, 0, c1 == c0)

		-- put everything back
		press(p, "Reset")
		feed(p, { Kind = "TestFriends", Friends = nil })
		p.Seam:SetAttribute("Offline", false)
		p.Seam:SetAttribute("Sent", "[]")
		player:SetAttribute("RelayState", savedState)
		player:SetAttribute("RelayHost", savedHost)
		settle(3)
	end

	return { Scenarios = scenarios }
end

return Module
