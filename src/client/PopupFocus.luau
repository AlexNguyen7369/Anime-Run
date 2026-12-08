--!nonstrict
-- Gamepad focus for a popup that lives outside PanelSwitch (Client/ItemMenu, Client/RollOptions): while it shows it takes
-- the selection and keeps it inside (docs/HUD_LAYOUT_SPEC.md section 7, as an opened panel does); closing gives the
-- previous selection back. Mouse, touch and keyboard are untouched.
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

local PopupFocus = {}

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

-- True while a gamepad is the player's input (Client/SlotPicker reads it to place a first selection).
PopupFocus.UsesGamepad = usesGamepad

-- `preferred` when it shows, else the top-left visible selectable button in `frame`.
local function firstButton(frame, preferred)
	if preferred and preferred:IsDescendantOf(frame) and preferred.Selectable and shown(preferred, frame) then
		return preferred
	end
	local best
	for _, inst in frame:GetDescendants() do
		if inst:IsA("GuiButton") and inst.Selectable and shown(inst, frame) and inst.AbsoluteSize.X > 0 then
			local p = inst.AbsolutePosition
			if not best or p.Y < best.Y - 1 or (math.abs(p.Y - best.Y) <= 1 and p.X < best.X) then
				best = { Button = inst, Y = p.Y, X = p.X }
			end
		end
	end
	return best and best.Button
end

-- One focus owner per popup set, `group` its selection group name. Take(frame, preferred) moves the selection into
-- `frame` (with a gamepad only); Release() ends it.
function PopupFocus.new(group)
	local held, restoreTo = nil, nil
	local self = {}
	function self.Release()
		if not held then
			return
		end
		local frame = held
		held = nil
		GuiService:RemoveSelectionGroup(group)
		local selected = GuiService.SelectedObject
		if selected == nil or selected:IsDescendantOf(frame) then
			GuiService.SelectedObject = (restoreTo and restoreTo:IsDescendantOf(game)) and restoreTo or nil
		end
		restoreTo = nil
	end
	function self.Take(frame, preferred)
		if not usesGamepad() then
			return
		end
		if held then
			GuiService:RemoveSelectionGroup(group)
		else
			restoreTo = GuiService.SelectedObject
		end
		held = frame
		GuiService:AddSelectionParent(group, frame)
		local function selectFirst()
			if held == frame and shown(frame, nil) then
				GuiService.SelectedObject = firstButton(frame, preferred)
			end
		end
		selectFirst()
		task.defer(selectFirst) -- the layout settles first, so AbsolutePosition is real
	end
	return self
end

return PopupFocus
