--!nonstrict
-- Copies stars on screen (design doc 4.53, docs/STARS_SPEC.md 3; look and placement proposed). Runs in either place.
-- ui_stars: one owned character (the Team's first, else any owned) has its replicated GachaData Copies set here locally
--   (display only; the server never sees it) to 0, 4, 5, 40 and 250, then put back. At each value its Index card
--   (RacerIndex/Panel/Face/GridHost/Gallery/<id>), its Backpack card (RacerBackpack/Panel/Items/<id>, Characters view)
--   and, when it is on the Team, its altar nameplate (RacerTeam/Panel/Altars/Altar<n>/Nameplate) hold a TextLabel
--   CopyStars with attribute CopyStars = StarConfig.StarLevel(copies) and Text = StarConfig.Glyphs(stars), drawn gold
--   (StarBadge.GOLD) with an outline, text >= 13 px on screen, fitting, inside its card; hidden at 0 stars. An
--   undiscovered Index card shows no stars. The Details hint line (shown on hover / tap, which a LocalScript can not
--   drive) is judged offline (Scenarios.stars_ui, StarConfig.DetailsText) and by a screenshot.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local StarConfig = require(Shared:WaitForChild("StarConfig"))
local Catalog = require(Shared:WaitForChild("CharacterCatalog"))
local StarBadge = require(script.Parent.Parent:WaitForChild("StarBadge"))

local FLOOR = 13 -- px on screen (design doc 4.42)
local COPIES = { 0, 4, 5, 40, 250 }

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
local function inside(inner, outer)
	local a0, a1 = inner.AbsolutePosition, inner.AbsolutePosition + inner.AbsoluteSize
	local b0, b1 = outer.AbsolutePosition, outer.AbsolutePosition + outer.AbsoluteSize
	return a0.X >= b0.X - 0.5 and a0.Y >= b0.Y - 0.5 and a1.X <= b1.X + 0.5 and a1.Y <= b1.Y + 0.5
end
local function at(root, path)
	local o = root
	for _, part in string.split(path, "/") do
		o = o and o:FindFirstChild(part)
	end
	return o
end

function Module.Build(h)
	local scenarios = {}
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	-- One card's stars at `want`. `holder`: the card (or nameplate); `box`: what the stars must stay inside (nil: no
	-- containment check, the nameplate's row hangs under it).
	local function judge(res, tag, holder, want, box)
		h.check(res, tag .. "_card_exists", holder ~= nil, true, holder ~= nil)
		if not holder then
			return
		end
		local row = holder:FindFirstChild(StarBadge.NAME)
		if want == 0 then
			local hidden = row == nil or not row.Visible
			h.check(res, tag .. "_hidden_at_0", hidden, true, hidden)
			return
		end
		h.check(res, tag .. "_row_exists", row ~= nil, true, row ~= nil)
		if not row then
			return
		end
		h.check(res, tag .. "_stars_attr", row:GetAttribute("CopyStars"), want, row:GetAttribute("CopyStars") == want)
		local glyphs = StarConfig.Glyphs(want)
		h.check(res, tag .. "_glyphs", row.Text, glyphs, row.Text == glyphs)
		h.check(res, tag .. "_gold", row.TextColor3, StarBadge.GOLD, row.TextColor3 == StarBadge.GOLD)
		h.check(
			res,
			tag .. "_outlined",
			row:FindFirstChildOfClass("UIStroke") ~= nil,
			true,
			row:FindFirstChildOfClass("UIStroke") ~= nil
		)
		if drawn(holder) then
			h.check(res, tag .. "_shown", drawn(row), true, drawn(row))
			local px = row.TextSize * scaleOf(row)
			h.check(res, tag .. "_text_floor", math.floor(px * 10) / 10, FLOOR, px >= FLOOR - 0.01)
			h.check(res, tag .. "_fits", row.TextFits, true, row.TextFits == true)
			if box then
				h.check(res, tag .. "_inside_card", inside(row, box), true, inside(row, box))
			end
		end
	end

	function scenarios.ui_stars(res)
		local data = player:FindFirstChild("GachaData")
		local team = string.split(player:GetAttribute("Team") or "", ",")
		local id = team[1] ~= "" and data and data:FindFirstChild(team[1]) and team[1] or nil
		if not id and data then
			for _, entry in data:GetChildren() do
				id = id or (Catalog.Get(entry.Name) and entry.Name) or nil
			end
		end
		h.check(res, "owned_character", id, "an owned id", id ~= nil)
		if not id then
			return
		end
		local entry = data[id]
		local before = entry:GetAttribute("Copies")
		local slot = table.find(team, id)
		local ok, err = pcall(function()
			-- an undiscovered Index card carries no stars
			local gallery = at(playerGui, "RacerIndex/Panel/Face/GridHost/Gallery")
			local unowned
			for _, spec in Catalog.All() do
				unowned = unowned or (not data:FindFirstChild(spec.Id) and spec.Id) or nil
			end
			if gallery and unowned then
				local row = gallery[unowned]:FindFirstChild(StarBadge.NAME)
				local none = row == nil or not row.Visible
				h.check(res, "undiscovered_no_stars", none, true, none)
			end
			for _, copies in COPIES do
				entry:SetAttribute("Copies", copies)
				task.wait(0.3) -- the Index redraw and the Backpack's renderSoon
				local want = StarConfig.StarLevel(copies)
				local tag = "c" .. copies
				local tile = gallery and gallery:FindFirstChild(id)
				judge(res, tag .. "_index", tile, want, tile)
				local grid = at(playerGui, "RacerBackpack/Panel/Items")
				local card = grid and grid:FindFirstChild(id)
				if grid and not card then
					h.check(res, tag .. "_backpack_characters_view", false, "Characters tab shown", false)
				else
					judge(res, tag .. "_backpack", card, want, card)
				end
				if slot then
					local plate = at(playerGui, "RacerTeam/Panel/Altars/Altar" .. slot .. "/Nameplate")
					-- TeamUi redraws an open page when the stars move; a closed page draws on its next open
					judge(res, tag .. "_team_slot", plate, want, nil)
				end
			end
		end)
		entry:SetAttribute("Copies", before)
		h.check(res, "completed", ok and "ok" or tostring(err), "ok", ok)
	end

	return { Scenarios = scenarios }
end

return Module
