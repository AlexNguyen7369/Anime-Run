--!nonstrict
-- One big panel open at a time: opening the index closes the stats panel and the other way round, so two
-- panels never cover each other's buttons. Client UI scripts register their panel and call Toggle/Close.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local UiFeedback = require(script.Parent:WaitForChild("UiFeedback"))
local UiMotion = require(script.Parent:WaitForChild("UiMotion"))
local InputLock = require(script.Parent:WaitForChild("InputLock"))
local UiTransition = require(script.Parent:WaitForChild("UiTransition"))
local DojoHandscroll = require(script.Parent:WaitForChild("DojoHandscroll"))

local PanelSwitch = {}

local panels = {} -- name -> Frame
local wanted = {} -- name -> true while PanelSwitch opened it
-- Sakura Dojo pages (design doc 4.45): name -> accent Color3. Their open and close play Client/UiTransition and lock
-- gameplay input while open; a press within OPEN_GUARD s of opening is ignored, so a double press never toggles shut.
local accents = {}
local openedAt = {}
local closeGuards = {} -- name -> fn() returning true to keep the panel open (it asks the player first)
local backs = {} -- name -> fn() returning true when Back closed one of the panel's own overlays instead
local afterGuard = nil -- the page asked for while another page's close guard asked first: it opens after that closes
-- { Name } of the page ForceClose opens once the closing page's wash covers; a Close of that page or any newer open
-- request drops it, so a page shut in that window never flashes open (docs/BUGS.md panelswitch-delayed-open-not-cancelled)
local delayedOpen = nil
local OPEN_GUARD = 0.3
local changed = Instance.new("BindableEvent")
PanelSwitch.Changed = changed.Event -- fires after any panel opens or closes (deferred)
local listeners = {}

-- Calls fn right away (same frame) whenever Toggle / Close / a registered panel's Visible changes the open set.
function PanelSwitch.OnChange(fn)
	table.insert(listeners, fn)
end

local function notify()
	for _, fn in listeners do
		-- One UI listener must not prevent the remaining panel chrome from refreshing.
		pcall(fn)
	end
	changed:Fire()
end

local closing = {} -- panel -> true while its close motion plays (design doc 4.20)

-- True while any registered panel is open.
function PanelSwitch.AnyOpen()
	for _, p in panels do
		if p.Visible and not closing[p] then
			return true
		end
	end
	return false
end

-- Design doc 4.42 (owner 2026-11-12): a popup outside the switch (it neither closes nor yields to the panels) that dims
-- the world while it shows, as every panel does. Dimmed() is true while a panel or such a popup is open.
local popups = {}
function PanelSwitch.DimWith(popup)
	table.insert(popups, popup)
	popup:GetPropertyChangedSignal("Visible"):Connect(notify)
end

function PanelSwitch.Dimmed()
	if PanelSwitch.AnyOpen() then
		return true
	end
	for _, popup in popups do
		if popup.Visible then
			return true
		end
	end
	return false
end

-- Gamepad focus (docs/HUD_LAYOUT_SPEC.md section 7): an opened panel takes the selection and traps it; closing
-- gives the previous selection back. Mouse, touch and keyboard are untouched.
local FOCUS_GROUP, CLOSE_ACTION = "PanelSwitchFocus", "PanelSwitchClose"
local focused, restoreTo = nil, nil

local function usesGamepad()
	local ok, preferred = pcall(function()
		return UserInputService.PreferredInput
	end)
	if ok and preferred then
		return preferred == Enum.PreferredInput.Gamepad
	end
	return UserInputService:GetLastInputType().Name:find("^Gamepad") ~= nil
end

local function shown(inst, root)
	while inst and inst ~= root do
		if inst:IsA("GuiObject") and not inst.Visible then
			return false
		end
		inst = inst.Parent
	end
	return true
end

-- The visible, selectable button marked FirstFocus (Team Setup's first altar), else the top-left one in the panel.
local function firstButton(panel)
	local best
	for _, inst in panel:GetDescendants() do
		if inst:IsA("GuiButton") and inst.Selectable and inst.Name ~= "Backdrop" and shown(inst, panel) then
			if inst:GetAttribute("FirstFocus") then
				return inst
			end
			local p = inst.AbsolutePosition
			if
				inst.AbsoluteSize.X > 0
				and (not best or p.Y < best.Y - 1 or (math.abs(p.Y - best.Y) <= 1 and p.X < best.X))
			then
				best = { Button = inst, Y = p.Y, X = p.X }
			end
		end
	end
	return best and best.Button
end

local function releaseFocus(panel)
	if focused ~= panel then
		return
	end
	focused = nil
	GuiService:RemoveSelectionGroup(FOCUS_GROUP)
	ContextActionService:UnbindAction(CLOSE_ACTION)
	local selected = GuiService.SelectedObject
	if selected == nil or selected:IsDescendantOf(panel) then
		GuiService.SelectedObject = (restoreTo and restoreTo:IsDescendantOf(game)) and restoreTo or nil
	end
	restoreTo = nil
end

local function takeFocus(panel)
	if not usesGamepad() then
		return
	end
	if focused then
		releaseFocus(focused)
	end
	focused = panel
	restoreTo = GuiService.SelectedObject
	GuiService:AddSelectionParent(FOCUS_GROUP, panel)
	ContextActionService:BindActionAtPriority(CLOSE_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin and focused == panel then
			-- Through Back, so an open overlay closes first and a page's close guard still asks first.
			local name = nil
			for n, p in panels do
				if p == panel then
					name = n
				end
			end
			if name then
				PanelSwitch.Back(name)
			else
				panel.Visible = false
			end
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.ButtonB)
	task.defer(function() -- the layout settles first, so AbsolutePosition is real
		if focused == panel and panel.Visible then
			GuiService.SelectedObject = firstButton(panel)
		end
	end)
end

-- Design doc 4.20 panel motion, one preset for every panel (proposed): open scales 0.9 to 1 with Back easing and fades
-- in over 0.2 s; Toggle / Close scale to 0.95 and fade out over 0.12 s, then hide (input is off meanwhile). A panel
-- hidden any other way (Visible = false, another panel opening) hides at once. The fade covers the panel's own fill and
-- edge (UiMotion.Fade): its class stays Frame, so no CanvasGroup carries the content.
local CLOSE_INFO = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local OPEN_INFO = TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local OPEN_FADE, CLOSE_FADE = 0.2, 0.12
local motions = {} -- target -> { Tween, Home (position or nil) }

-- A registered full-screen backdrop animates the PanelFrame card inside it, not the whole screen.
local function motionTarget(panel)
	if panel:GetAttribute("PanelFrame") then
		return panel
	end
	for _, inst in panel:GetDescendants() do
		if inst:IsA("GuiObject") and inst:GetAttribute("PanelFrame") then
			return inst
		end
	end
	return panel
end

-- What carries the panel's fill and edge: a generated Racer panel's wrapper is see-through, its Face holds them.
local function fadeTarget(target)
	return target:FindFirstChild("Face") or target
end

-- What the motion scales: the MotionScale UIScale, or for a panel with a layout UIScale (Racer panels, set every frame
-- by RacerUiController.fitPanels) a MotionK NumberValue that fit multiplies in.
local function scaleHandle(target)
	local scale = target:FindFirstChildOfClass("UIScale")
	if scale and scale.Name ~= "MotionScale" then
		local k = target:FindFirstChild("MotionK")
		if not k then
			k = Instance.new("NumberValue")
			k.Name = "MotionK"
			k.Value = 1
			k.Parent = target
		end
		return k, "Value"
	end
	if not scale then
		scale = Instance.new("UIScale")
		scale.Name = "MotionScale"
		scale.Parent = target
	end
	return scale, "Scale"
end

local function stopMotion(target)
	local scroll = DojoHandscroll.Get(target)
	if scroll then
		scroll.Stop()
	end
	local motion = motions[target]
	if not motion then
		return
	end
	motions[target] = nil
	motion.Tween:Cancel()
	motion.Handle[motion.Property] = 1
end

-- Design doc 4.20: the panel's main list / grid (the layout with the most items) staggers in on open.
local function cascadeList(target)
	local items = {}
	for _, layout in target:GetDescendants() do
		if layout:IsA("UIGridLayout") or layout:IsA("UIListLayout") then
			local found = {}
			for _, item in layout.Parent:GetChildren() do
				if item:IsA("GuiObject") and item.Visible and item.BackgroundTransparency < 1 then
					table.insert(found, item)
				end
			end
			if #found > #items then
				items = found
			end
		end
	end
	table.sort(items, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	UiMotion.Cascade(items)
end

local function openMotion(panel)
	UiFeedback.Play("PanelOpen")
	local target = motionTarget(panel)
	stopMotion(target)
	local face = fadeTarget(target)
	face.Visible = true -- a finished close fade hid it
	if DojoHandscroll.Get(target) then
		-- Design doc 4.46: the handscroll unrolls from its centre (reduced: a short fade); input stays live.
		DojoHandscroll.Open(target)
		cascadeList(target)
		return
	end
	if UiMotion.Reduced() then
		return
	end
	UiMotion.Fade(face, true, OPEN_FADE)
	local handle, property = scaleHandle(target)
	handle[property] = 0.9 -- design doc 4.20 (proposed)
	local motion =
		{ Tween = UiMotion.Create(handle, OPEN_INFO, { [property] = 1 }), Handle = handle, Property = property }
	cascadeList(target)
	motions[target] = motion
	motion.Tween.Completed:Connect(function()
		if motions[target] == motion then
			motions[target] = nil
		end
	end)
	motion.Tween:Play()
end

-- Hides `panel` with the close motion (instant while reduced, or under a Sakura wash that already covers it).
local function closeMotion(panel, instant)
	local target = motionTarget(panel)
	stopMotion(target)
	local scroll = DojoHandscroll.Get(target)
	if instant or (UiMotion.Reduced() and not scroll) then
		panel.Visible = false
		return
	end
	if scroll then
		-- Design doc 4.46: the rollers travel back to the centre (reduced: a fade), then the panel hides.
		closing[panel] = true
		DojoHandscroll.Close(target, function()
			if closing[panel] then -- not reopened or hidden meanwhile
				closing[panel] = nil
				panel.Visible = false
			end
		end)
		return
	end
	local handle, property = scaleHandle(target)
	closing[panel] = true
	target.Interactable = false
	UiMotion.Fade(fadeTarget(target), false, CLOSE_FADE)
	local motion =
		{ Tween = UiMotion.Create(handle, CLOSE_INFO, { [property] = 0.95 }), Handle = handle, Property = property }
	motions[target] = motion
	motion.Tween.Completed:Connect(function(state)
		if motions[target] ~= motion then
			return -- reopened or hidden meanwhile
		end
		motions[target] = nil
		closing[panel] = nil
		target.Interactable = true
		handle[property] = 1
		if state == Enum.PlaybackState.Completed then
			panel.Visible = false
		end
	end)
	motion.Tween:Play()
end

-- Stops a running close motion (the panel is wanted open again, or hidden directly).
local function cancelClose(panel)
	if closing[panel] then
		closing[panel] = nil
		local target = motionTarget(panel)
		target.Interactable = true
		stopMotion(target)
	end
end

-- Design doc 7 "Analytics" (docs/ANALYTICS_SPEC.md "PanelOpened"): tells the server which panel opened. Display only; the
-- server checks the name and limits the rate, and a missing remote or a failed send changes nothing here.
local function reportOpened(name)
	pcall(function()
		local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
		local remote = remotes and remotes:FindFirstChild("PanelOpened")
		if remote and remote:IsA("RemoteEvent") then
			remote:FireServer(name)
		end
	end)
end

function PanelSwitch.Register(name, panel, accent)
	panels[name] = panel
	accents[name] = accent
	wanted[name] = panel.Visible
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		-- Generated responsive fits re-apply the authored Visible = true on viewport changes; only Toggle opens
		-- a panel, so an unrequested show is undone (it would stack two panels on join).
		if panel.Visible and not wanted[name] then
			panel.Visible = false
			return
		end
		if panel.Visible then
			reportOpened(name)
			openMotion(panel)
			takeFocus(panel)
			if accents[name] then
				InputLock.Hold(name)
			end
		else
			InputLock.Release(name)
			wanted[name] = false
			cancelClose(panel)
			stopMotion(motionTarget(panel))
			releaseFocus(panel)
		end
		notify()
	end)
end

-- Shows `name` and hides every other registered panel; hides it if it was already open. Returns the new state.
function PanelSwitch.Toggle(name)
	local panel = panels[name]
	if not panel then
		return false
	end
	local open = not panel.Visible or closing[panel] == true
	if
		not open
		and accents[name]
		and openedAt[name]
		and UiTransition.Playing()
		and os.clock() - openedAt[name] < OPEN_GUARD
	then
		return true -- a second press while the page is still opening
	end
	if not open and closeGuards[name] and closeGuards[name]() then
		return true
	end
	if open then
		-- The newest open request wins: a page still waiting to open after ForceClose or under its own wash is dropped.
		delayedOpen = nil
		for other, p in panels do
			if other ~= name and wanted[other] and not p.Visible then
				wanted[other] = false -- its delayed apply sees this and does nothing
			end
		end
		-- Another open page with an unsaved draft asks first (Team Setup's Deploy / Discard, design doc 4.45);
		-- this page opens once that one closes (Deploy or Discard).
		afterGuard = nil
		for other, p in panels do
			if other ~= name and p.Visible and closeGuards[other] and closeGuards[other]() then
				afterGuard = name
				return false
			end
		end
	end
	wanted[name] = open
	local covered = false
	if accents[name] and not panel:GetAttribute("SkipTransition") then
		covered = UiTransition.Play(accents[name])
		if open then
			openedAt[name] = os.clock()
		end
	end
	local function apply()
		if open then
			for other, p in panels do
				if other ~= name then
					p.Visible = false
				end
			end
			if closing[panel] then
				cancelClose(panel) -- reopened mid-close: still Visible, so play the open motion again
				openMotion(panel)
			end
			panel.Visible = true
		else
			closeMotion(panel, covered)
		end
	end
	if covered then
		-- A Sakura page switches under the full petal wash (owner reference 2026-11-17), so no half-open frame shows.
		task.delay(UiTransition.Cover(), function()
			if wanted[name] == open then
				apply()
				notify()
			end
		end)
	else
		apply()
	end
	notify()
	return open
end

-- A HUD entry whose panel needs more than Toggle (it rebuilds its content, or two entries share one panel)
-- registers its own action; Action falls back to Toggle. The owning script decides toggle behaviour.
local actions = {}
function PanelSwitch.SetAction(name, fn)
	actions[name] = fn
end

function PanelSwitch.Action(name)
	if actions[name] then
		actions[name]()
	else
		PanelSwitch.Toggle(name)
	end
end

function PanelSwitch.IsOpen(name)
	return panels[name] ~= nil and panels[name].Visible and not closing[panels[name]]
end

-- `fn()` runs before Toggle or Close shuts `name`; returning true keeps it open (Team Setup's unsaved-draft question).
function PanelSwitch.SetCloseGuard(name, fn)
	closeGuards[name] = fn
end

-- Closes `name` past its close guard (the guard's own "Discard" / "Deploy" answers), then opens the page that was asked
-- for while the guard asked, if any.
function PanelSwitch.ForceClose(name)
	local guard = closeGuards[name]
	closeGuards[name] = nil
	PanelSwitch.Close(name)
	closeGuards[name] = guard
	local pending = afterGuard
	afterGuard = nil
	if pending and pending ~= name then
		local token = { Name = pending }
		delayedOpen = token
		task.delay(UiTransition.Cover(), function() -- under the closing page's wash
			if delayedOpen ~= token then
				return -- closed, or another page asked for, in the meantime
			end
			delayedOpen = nil
			if not PanelSwitch.IsOpen(pending) then
				PanelSwitch.Toggle(pending)
			end
		end)
	end
end

-- `fn()` runs on Back (gamepad B, Escape) before `name` closes; returning true means it closed one of the page's own
-- overlays (a dialog, a popover) and the page stays open.
function PanelSwitch.SetBack(name, fn)
	backs[name] = fn
end

-- Back on `name`: its top overlay closes first, else the page closes (past its close guard's question).
function PanelSwitch.Back(name)
	if backs[name] and backs[name]() then
		afterGuard = nil -- backing out of Team Setup's question also drops the page it was asked for
		return
	end
	PanelSwitch.Close(name)
end

function PanelSwitch.Close(name)
	-- A page still waiting behind another page's close guard is dropped, so a closed request (an ended duel invite)
	-- never opens later.
	if afterGuard == name then
		afterGuard = nil
	end
	if delayedOpen and delayedOpen.Name == name then
		delayedOpen = nil -- the same for a page ForceClose is about to open
	end
	-- Asked open but not shown yet (a Sakura page waits for its wash to cover): dropped before it ever shows.
	local panel = panels[name]
	if panel and wanted[name] and not panel.Visible then
		wanted[name] = false
		notify()
		return
	end
	-- wanted false while still shown: a close is already under way (two Escape handlers), so it runs once.
	if PanelSwitch.IsOpen(name) and wanted[name] then
		if closeGuards[name] and closeGuards[name]() then
			return
		end
		wanted[name] = false
		UiFeedback.Play("PanelClose") -- docs/AUDIO_SPEC.md 4.2 (was never wired)
		if accents[name] and UiTransition.Play(accents[name]) then
			task.delay(UiTransition.Cover(), function()
				if wanted[name] == false then
					closeMotion(panels[name], true) -- the wash covers it: hide at once (audit 2026-11-20, U7)
					notify()
				end
			end)
		else
			closeMotion(panels[name])
		end
		notify()
	end
end

-- Closes every registered panel (each through Close, so close guards still hold): a popup outside the switch that opens
-- in their place (Bosses, fix pass, lead 2026-12-08, proposed) switches rather than stacks.
function PanelSwitch.CloseAll()
	for name in panels do
		PanelSwitch.Close(name)
	end
end

-- Escape backs out of any open registered page (RacerUiController and ProgressionUi also close their own panels on it;
-- Close runs once either way).
UserInputService.InputBegan:Connect(function(input, consumed)
	if not consumed and input.KeyCode == Enum.KeyCode.Escape then
		for name in panels do
			if PanelSwitch.IsOpen(name) then
				PanelSwitch.Back(name)
			end
		end
	end
end)

return PanelSwitch
