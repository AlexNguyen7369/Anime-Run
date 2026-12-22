--!nonstrict
-- The relay lobby (design doc 4.57; docs/RELAY_SPEC.md section 7, all proposed): the start-pad prompt, the Relay panel
-- (the 3-slot strip, the friend picker, START, LEAVE), the 15 s accept card and the Closed toasts. Display only: this
-- script owns no relay state; it draws Remotes.Relay messages (Invited / Lobby / Closed, RELAY_SPEC 6) and the
-- RelayState attribute, and sends the allowed actions back (Invite, Respond, Start, Leave), which the server checks
-- again. Texts and rules: Shared/RelayLook. The in-run HUD, camera and result card (RELAY_SPEC 2 steps 3-5) are not
-- drawn here.
local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local PanelSwitch = require(script.Parent:WaitForChild("PanelSwitch"))
local UiFeedback = require(script.Parent:WaitForChild("UiFeedback"))
local UiMotion = require(script.Parent:WaitForChild("UiMotion"))
local AnimeSkin = require(script.Parent:WaitForChild("AnimeSkin"))
local PanelBand = require(script.Parent:WaitForChild("PanelBand"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))
local Look = require(Shared:WaitForChild("RelayLook"))
local SpawnArea = require(Shared:WaitForChild("SpawnArea"))
local Palette = UiTheme.Palette
local T, M = Look.Text, Look.Marks

local function make(className, name, parent, properties)
	local object = Instance.new(className)
	object.Name = name
	for key, value in properties do
		object[key] = value
	end
	object.Parent = parent
	return object
end

local old = playerGui:FindFirstChild("RelayUi")
if old then
	old:Destroy()
end

local root = make("ScreenGui", "RelayUi", playerGui, {
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 12, -- as DuelUi
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})

-- The duel panels' frame (design doc 4.42 Index frame, no HUD logo): returns the frame and its units (g). It opens in
-- the band every panel shares (Client/PanelBand, docs/HUD_LAYOUT_SPEC.md section 6) at the frame's full width, as
-- Client/PanelFrame's panels do: at the duel panels' fixed 0.58 x 0.43 of the screen the frame drew at k 0.42 on a
-- 1271 x 599 window, captions 9 px, under design doc 4.42's 13 px floor (Studio ui_relay_lobby, 2026-12-21).
local function panel(name, title, close)
	local frame = make("Frame", name, root, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5), -- PanelBand.Fit centres it in the band while it is shown
		Size = UDim2.fromScale(0.58, 0.43),
		BorderSizePixel = 0,
		Visible = false,
		Active = true,
	})
	PanelBand.Fit(frame, AnimeSkin.Units.W)
	UiTheme.Plate(frame, Color3.fromRGB(108, 132, 204))
	frame.BackgroundTransparency = 0
	UiTheme.Corner(frame, "L")
	local heading = make("TextLabel", "Title", frame, { Text = title, BackgroundTransparency = 1 })
	local header = make("Frame", "Header", frame, { BackgroundTransparency = 1 })
	return frame, AnimeSkin.IndexFrame(frame, { Header = header, Title = heading, Close = close })
end

local function button(name, parent, text)
	local object = make("TextButton", name, parent, {
		Text = text,
		Font = Enum.Font.GothamBold,
		TextSize = 16,
		TextColor3 = Color3.new(1, 1, 1),
		BackgroundColor3 = Palette.SlotHere,
		AutoButtonColor = false,
		BorderSizePixel = 0,
	})
	make("UICorner", "Corner", object, { CornerRadius = UDim.new(0, UiTheme.Radius.S) })
	return object
end

local function label(name, parent, text, xAlign)
	return make("TextLabel", name, parent, {
		Text = text or "",
		BackgroundTransparency = 1,
		TextXAlignment = xAlign or Enum.TextXAlignment.Center,
	})
end

-- The Relay panel ------------------------------------------------------------------------------------------------------
local close = button("Close", root, T.Close)
local relayPanel, relayFrame = panel("RelayPanel", T.Title, close)
close.Parent = relayPanel
local strip = make("Frame", "Strip", relayPanel, { BackgroundTransparency = 1 })
local slotParts = {}
for i = 1, Look.MAX_PLAYERS do
	local slot = make("Frame", "Slot" .. i, strip, { BackgroundColor3 = Palette.Panel, BorderSizePixel = 0 })
	UiTheme.Corner(slot, "S")
	slotParts[i] = {
		Frame = slot,
		Leg = label("Leg", slot, Look.LegText(i)),
		Name = label("Name", slot, ""),
		Mark = label("Mark", slot, M.Open),
	}
end
local friends = make("ScrollingFrame", "Friends", relayPanel, {
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	AutomaticCanvasSize = Enum.AutomaticSize.Y,
	CanvasSize = UDim2.new(),
	ScrollingDirection = Enum.ScrollingDirection.Y,
})
local friendList = make("UIListLayout", "Layout", friends, { SortOrder = Enum.SortOrder.LayoutOrder })
local empty = label("Empty", relayPanel, T.NoFriends)
local start = button("Start", relayPanel, T.Start)
local leave = button("Leave", relayPanel, T.Leave)
local ROW_H, BUTTON_H = Look.ROW_H, Look.BUTTON_H -- 40 (design doc 4.42)
local GAP, BUTTON_W, STRIP_H = 12, 240, 112

-- Design doc 4.42, in the frame's units: the strip across the content top, three slots 12 apart; the picker under it;
-- LEAVE bottom-left and START bottom-right, 40 tall.
relayFrame.OnLayout(function(g)
	relayPanel:SetAttribute("UnitPx", g.k) -- px per frame unit, for ui_relay_lobby's 40-tall check
	local c = g.Content
	g.Place(strip, c.X, c.Y, c.W, STRIP_H)
	local w = (c.W - GAP * (Look.MAX_PLAYERS - 1)) / Look.MAX_PLAYERS
	for i, s in slotParts do
		g.Place(s.Frame, (i - 1) * (w + GAP), 0, w, STRIP_H)
		g.Place(s.Leg, 12, 8, w - 24, 26)
		g.Place(s.Name, 12, 38, w - 24, 36)
		g.Place(s.Mark, 12, 80, w - 24, 26)
		g.Role(s.Leg, "Caption")
		g.Role(s.Name, "Item")
		g.Role(s.Mark, "Caption")
	end
	local listY = c.Y + STRIP_H + GAP
	local listH = c.H - STRIP_H - GAP - BUTTON_H - GAP
	g.Place(friends, c.X, listY, c.W, listH)
	g.Place(empty, c.X, listY, c.W, math.min(listH, 40))
	g.Role(empty, "Body")
	friends.ScrollBarThickness = g.px(8)
	friendList.Padding = UDim.new(0, g.px(GAP))
	for _, row in friends:GetChildren() do
		if row:IsA("TextButton") then
			row.Size = UDim2.new(1, -g.px(16), 0, g.px(ROW_H))
			g.Button(row, "Gold")
			local action = row:FindFirstChild("Action")
			if action then
				g.Place(action, 0, 0, 160, ROW_H)
				action.AnchorPoint = Vector2.new(1, 0)
				action.Position = UDim2.new(1, -g.px(16), 0, 0)
				g.Role(action, "Caption")
			end
		end
	end
	local y = c.Y + c.H - BUTTON_H
	g.Place(leave, c.X, y, BUTTON_W, BUTTON_H)
	g.Place(start, c.X + c.W - BUTTON_W, y, BUTTON_W, BUTTON_H)
	g.Button(leave, "Danger")
	g.Button(start, start:GetAttribute("Lit") and "Go" or "Idle")
end)

-- The accept card (the duel invite card's look) ----------------------------------------------------------------------
local invitePanel, inviteFrame = panel("InvitePanel", T.InviteTitle)
local inviteText = make("TextLabel", "Text", invitePanel, {
	Text = "",
	BackgroundTransparency = 1,
	TextWrapped = true,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top,
})
local accept = button("Accept", invitePanel, T.Accept)
local decline = button("Decline", invitePanel, T.Decline)
inviteFrame.OnLayout(function(g)
	invitePanel:SetAttribute("UnitPx", g.k)
	local c = g.Content
	g.Place(inviteText, c.X, c.Y, c.W, 56) -- two Body lines
	g.Role(inviteText, "Body")
	local w, y = (c.W - 12) / 2, c.Y + c.H - BUTTON_H
	g.Place(accept, c.X, y, w, BUTTON_H)
	g.Place(decline, c.X + w + 12, y, w, BUTTON_H)
	g.Button(accept, "Go")
	g.Button(decline, "Danger")
end)

-- The toast (the duel toast's look and place) ------------------------------------------------------------------------
local TOAST_HOME = UDim2.new(0.92, -20, 0.22, 48)
local toast = make("TextLabel", "Toast", root, {
	AnchorPoint = Vector2.new(1, 0),
	Position = TOAST_HOME,
	Size = UDim2.fromOffset(200, 62),
	Text = "",
	Font = Enum.Font.GothamBlack,
	TextSize = 25,
	TextScaled = true,
	TextColor3 = Color3.new(1, 1, 1),
	BackgroundColor3 = Palette.Panel,
	BackgroundTransparency = 0.08,
	BorderSizePixel = 0,
	Active = false,
	Visible = false,
})
make("UITextSizeConstraint", "Fit", toast, { MaxTextSize = 25, MinTextSize = 16 })
make("UIPadding", "Inset", toast, { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) })
UiTheme.Corner(toast, "M")
UiTheme.Stroke(toast, 2.5)
UiTheme.Gradient(toast, Color3.new(1, 1, 1), Color3.fromRGB(185, 185, 185))

PanelSwitch.Register("Relay", relayPanel)
PanelSwitch.Register("RelayInvite", invitePanel)

-- State ---------------------------------------------------------------------------------------------------------------
local lobby = nil -- the last Lobby message while in a lobby
local testFriends = nil -- the seam's fake friend list (Studio only)
local testNames = {}
local seam = nil -- RelayUi/RelayTest (Studio only)
local friendCache = {} -- userId -> true / false (Player:IsFriendsWith yields; asked once per player)

local function nameOf(userId)
	local other = Players:GetPlayerByUserId(userId)
	if other then
		return other.DisplayName
	end
	return testNames[userId] or "Player"
end

local function remote()
	local r = remotes:FindFirstChild("Relay")
	return r and r:IsA("RemoteEvent") and r or nil
end

local function send(...)
	if seam and seam:GetAttribute("Offline") == true then
		local ok, log = pcall(HttpService.JSONDecode, HttpService, seam:GetAttribute("Sent") or "[]")
		log = ok and type(log) == "table" and log or {}
		table.insert(log, { ... })
		seam:SetAttribute("Sent", HttpService:JSONEncode(log))
		return
	end
	local r = remote()
	if r then
		r:FireServer(...)
	end
end

local function askFriend(other)
	if friendCache[other.UserId] ~= nil or other == player then
		return
	end
	friendCache[other.UserId] = false
	task.spawn(function()
		local ok, yes = pcall(player.IsFriendsWith, player, other.UserId)
		friendCache[other.UserId] = ok and yes == true
	end)
end
Players.PlayerAdded:Connect(askFriend)
Players.PlayerRemoving:Connect(function(other)
	friendCache[other.UserId] = nil
end)
for _, other in Players:GetPlayers() do
	askFriend(other)
end

-- Friends in this server with their free state (RelayLook.IsFree), or the seam's list.
local function friendEntries()
	if testFriends then
		return testFriends
	end
	local list = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and friendCache[other.UserId] == true then
			local free = Look.IsFree(Look.Attributes(other))
			table.insert(list, { UserId = other.UserId, Name = other.DisplayName, Free = free })
		end
	end
	return list
end

local shownRows = ""
local function drawRows(rows)
	local key = {}
	for _, f in rows do
		table.insert(key, f.UserId .. "=" .. tostring(f.Name))
	end
	local joined = table.concat(key, ",")
	if joined == shownRows then
		return
	end
	shownRows = joined
	for _, child in friends:GetChildren() do
		if child:IsA("GuiButton") then
			child:Destroy()
		end
	end
	for order, f in rows do
		local row = button("Friend_" .. f.UserId, friends, tostring(f.Name))
		row.LayoutOrder = order
		row.TextXAlignment = Enum.TextXAlignment.Left
		make("UIPadding", "Inset", row, { PaddingLeft = UDim.new(0, 16) })
		label("Action", row, T.Invite, Enum.TextXAlignment.Right)
		row.Activated:Connect(function()
			send("Invite", f.UserId)
			UiFeedback.Play("TabSwitch", row)
		end)
	end
	relayFrame.Relayout()
end

local function render()
	local me = player.UserId
	for i, slot in Look.Slots(lobby) do
		local parts = slotParts[i]
		parts.Name.Text = slot.UserId and nameOf(slot.UserId) or ""
		parts.Mark.Text = slot.Mark
		parts.Frame.BackgroundColor3 = slot.Mark == M.Open and Palette.Panel or Palette.SlotHere
	end
	local picker = Look.ShowsPicker(lobby, me)
	local rows = picker and Look.Pickable(friendEntries(), lobby, me) or {}
	drawRows(rows)
	friends.Visible = picker and #rows > 0
	empty.Visible = picker and #rows == 0
	empty.Text = Look.InvitesLeft(lobby) <= 0 and T.Full or T.NoFriends
	local host = lobby ~= nil and lobby.Host == me
	local lit = Look.CanStart(lobby, me)
	start.Visible = host
	leave.Visible = lobby ~= nil
	if start:GetAttribute("Lit") ~= lit then
		start:SetAttribute("Lit", lit)
		relayFrame.Button(start, lit and "Go" or "Idle")
	end
end

local function openPanel()
	render()
	if not PanelSwitch.IsOpen("Relay") then
		PanelSwitch.Toggle("Relay")
	end
end

-- A friend's state changes while the picker is open: redraw once a second (display only).
task.spawn(function()
	while true do
		task.wait(1)
		if relayPanel.Visible then
			render()
		end
	end
end)

local toastToken = 0
local function showToast(text)
	toastToken += 1
	local token = toastToken
	toast.Text = text
	toast.Position = TOAST_HOME
	toast.Visible = true
	UiMotion.Fade(toast, true)
	UiMotion.SlideIn(toast, Vector2.new(48, 0), 0.25)
	UiFeedback.Play("ToastLow", toast)
	task.delay(3, function()
		if token == toastToken then
			UiMotion.Fade(toast, false)
		end
	end)
end
PanelSwitch.OnChange(function()
	if PanelSwitch.AnyOpen() and not PanelSwitch.IsOpen("Relay") then
		toast.Visible = false
	end
end)

local inviteToken = 0
-- invitePending: an invite is unanswered (its card may still wait behind another page's close guard); inviteLive: its
-- card is on screen, so its closing is a dismissal. Either answer is sent once (RelayLook.CardCloseSends).
local invitePending = false
local inviteLive = false
-- inviteHeldShut: an invite closed while its card was still held back behind another page's close guard; the delayed
-- open that may still come is shut (RelayLook.CardOnShow)
local inviteHeldShut = false

-- Closes the card; `how` says why: Accept / Decline answer a pending invite, Dismiss a card on screen (once); Closed /
-- Timeout / Running / Reset do not answer.
local function closeInvite(how)
	local answer = Look.CardAnswer(how, invitePending, inviteLive)
	inviteHeldShut = Look.CardClosedWhileHeld(invitePending, inviteLive, PanelSwitch.IsOpen("RelayInvite"))
	invitePending = false
	inviteLive = false
	inviteToken += 1
	if answer ~= nil then
		send("Respond", answer)
	end
	PanelSwitch.Close("RelayInvite")
end

local function showInvite(msg)
	local seconds = tonumber(msg.Seconds) or Look.INVITE_SECONDS
	local hostName = nameOf(msg.Host)
	inviteToken += 1
	local token = inviteToken
	local endsAt = os.clock() + seconds
	inviteText.Text = Look.InviteText(hostName, seconds)
	-- pending before the Toggle (it goes live as it shows, RelayLook.CardOnShow), live only once it is on screen:
	-- opening it closes other panels, which is not a dismissal, and a close guard elsewhere can hold it back (it goes
	-- live when it shows, the OnChange below)
	invitePending = true
	inviteHeldShut = false
	if not PanelSwitch.IsOpen("RelayInvite") then
		PanelSwitch.Toggle("RelayInvite")
	end
	inviteLive = PanelSwitch.IsOpen("RelayInvite")
	UiFeedback.Play("DuelInvite", invitePanel)
	task.spawn(function()
		while token == inviteToken and os.clock() < endsAt do
			inviteText.Text = Look.InviteText(hostName, endsAt - os.clock())
			task.wait(0.25)
		end
	end)
	-- Unanswered: the card closes 1 s after its seconds run out, as the duel card does (the server's Closed may not come).
	task.delay(seconds + 1, function()
		if token == inviteToken then
			closeInvite("Timeout")
		end
	end)
end

-- Any other way the card on screen closes (another panel opening over it, Escape, the X) answers no; a held-back card
-- goes live when it shows, or is shut unanswered if its invite closed while it waited (a Closed, the timeout, Running).
-- A card opened with no invite stays open and sends nothing (RelayLook.CardOnShow).
PanelSwitch.OnChange(function()
	local open = PanelSwitch.IsOpen("RelayInvite")
	if inviteLive and not open then
		closeInvite("Dismiss")
	elseif open then
		local action = Look.CardOnShow(invitePending, inviteHeldShut)
		if action == "live" then
			inviteLive = true
		elseif action == "shut" then
			inviteHeldShut = false
			PanelSwitch.Close("RelayInvite")
		end
	end
end)

local function handle(msg)
	if type(msg) ~= "table" then
		return
	end
	if msg.Kind == "Invited" then
		showInvite(msg)
	elseif msg.Kind == "Lobby" then
		-- only the Lobby that makes this player a member opens the panel; later ones redraw it
		local opens = Look.LobbyOpensPanel(lobby, msg, player.UserId)
		lobby = msg
		if opens then
			openPanel()
		else
			render()
		end
	elseif msg.Kind == "Closed" then
		-- a notice to its receiver (RELAY_SPEC 7): the card closes; the lobby is RelayState's to end
		closeInvite("Closed")
		local text = Look.ClosedText(msg.Reason)
		if text then
			showToast(text)
		end
	end
end

-- RelayState: Running closes the lobby UI; cleared, the host keeps the panel in its no-lobby view, a guest's closes.
player:GetAttributeChangedSignal("RelayState"):Connect(function()
	local state = player:GetAttribute("RelayState")
	if state == "Running" then
		lobby = nil
		closeInvite("Running")
		PanelSwitch.Close("Relay")
	elseif state == nil then
		local wasHost = lobby ~= nil and lobby.Host == player.UserId
		lobby = nil
		if wasHost then
			render()
		else
			PanelSwitch.Close("Relay")
		end
	end
end)

-- Buttons (the seam presses the same handlers) --------------------------------------------------------------------------
local actions = {
	Open = openPanel,
	Close = function()
		PanelSwitch.Close("Relay")
	end,
	Start = function()
		if Look.CanStart(lobby, player.UserId) then
			send("Start")
		else
			UiFeedback.Play("Denied", start) -- greyed: nothing is sent
		end
	end,
	Leave = function()
		send("Leave")
		PanelSwitch.Close("Relay")
	end,
	Accept = function()
		closeInvite("Accept")
	end,
	Decline = function()
		closeInvite("Decline")
	end,
	Reset = function()
		lobby = nil
		closeInvite("Reset")
		PanelSwitch.Close("Relay")
		toastToken += 1
		toast.Visible = false
		render()
	end,
}
close.Activated:Connect(actions.Close)
start.Activated:Connect(actions.Start)
leave.Activated:Connect(actions.Leave)
accept.Activated:Connect(actions.Accept)
decline.Activated:Connect(actions.Decline)

-- Remotes.Relay may come after this script (Server/RelayService).
local hooked = false
local function hook(child)
	if not hooked and child.Name == "Relay" and child:IsA("RemoteEvent") then
		hooked = true
		child.OnClientEvent:Connect(handle)
	end
end
remotes.ChildAdded:Connect(hook)
local existing = remotes:FindFirstChild("Relay")
if existing then
	hook(existing)
end

-- The start-pad prompt (client only: a Relay button beside walking onto the pad) -------------------------------------
-- One prompt per pad (RelayLook.PromptAdd): a pad that streams out or leaves the workspace drops and destroys its
-- prompt, and a pad coming back gets one new prompt.
local prompts = Look.NewPromptSet()
local function promptShown()
	return Look.PromptShown(Look.Attributes(player))
end
local function countPrompts()
	if seam then
		seam:SetAttribute("Prompts", #Look.PromptList(prompts))
	end
end
local function dropPrompt(pad, prompt)
	if Look.PromptDrop(prompts, pad, prompt) then
		countPrompts()
		task.defer(function()
			prompt:Destroy()
		end)
	end
end
local function addPrompt(pad)
	if not pad:IsA("BasePart") or not pad:IsDescendantOf(workspace) then
		return
	end
	local have = Look.PromptOf(prompts, pad)
	if have and have.Parent == pad then
		return
	elseif have then
		dropPrompt(pad, have)
	end
	local stray = pad:FindFirstChild("RelayPrompt")
	if stray then
		stray:Destroy()
	end
	local prompt = make("ProximityPrompt", "RelayPrompt", pad, {
		ActionText = T.PromptAction,
		ObjectText = T.PromptObject,
		MaxActivationDistance = Look.PROMPT_DISTANCE,
		HoldDuration = 0,
		RequiresLineOfSight = false,
		Enabled = promptShown(),
	})
	prompt.Triggered:Connect(openPanel)
	prompt.Destroying:Connect(function()
		dropPrompt(pad, prompt)
	end)
	prompt.AncestryChanged:Connect(function()
		if prompt.Parent ~= pad or not pad:IsDescendantOf(workspace) then
			dropPrompt(pad, prompt)
		end
	end)
	Look.PromptAdd(prompts, pad, prompt)
	countPrompts()
end
CollectionService:GetInstanceAddedSignal(SpawnArea.TAG):Connect(addPrompt)
CollectionService:GetInstanceRemovedSignal(SpawnArea.TAG):Connect(function(pad)
	local have = Look.PromptOf(prompts, pad)
	if have then
		dropPrompt(pad, have)
	end
end)
for _, pad in CollectionService:GetTagged(SpawnArea.TAG) do
	addPrompt(pad)
end
local function refreshPrompts()
	local on = promptShown()
	for _, prompt in Look.PromptList(prompts) do
		prompt.Enabled = on
	end
end
for _, name in Look.BUSY_ATTRIBUTES do
	player:GetAttributeChangedSignal(name):Connect(refreshPrompts)
end

-- Studio test seam (Client/UiTest/UiRelayLobby): Feed fakes a server message (or TestFriends, a friend list), Press runs
-- a button's handler (a LocalScript can not fire Activated); with Offline set, sends are logged in Sent, not fired.
-- Prompts is the number of live start-pad prompts.
if RunService:IsStudio() then
	seam = make("Folder", "RelayTest", root, {})
	seam:SetAttribute("Offline", false)
	seam:SetAttribute("Sent", "[]")
	countPrompts()
	local feedEvent = make("BindableEvent", "Feed", seam, {})
	local pressEvent = make("BindableEvent", "Press", seam, {})
	feedEvent.Event:Connect(function(msg)
		if type(msg) == "table" and msg.Kind == "TestFriends" then
			testFriends = msg.Friends
			testNames = {}
			for _, f in testFriends or {} do
				testNames[f.UserId] = f.Name
			end
			shownRows = nil
			render()
		else
			handle(msg)
		end
	end)
	pressEvent.Event:Connect(function(what)
		local action = actions[what]
		local inviteId = type(what) == "string" and tonumber(string.match(what, "^Invite:(%d+)$"))
		if action then
			action()
		elseif inviteId then
			send("Invite", inviteId)
		end
	end)
end

render()
UiTheme.Apply(root)
