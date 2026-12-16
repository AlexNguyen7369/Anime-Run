--!nonstrict
-- Copies stars on screen (design doc 4.53, docs/STARS_SPEC.md 3 and 4; look and placement proposed). Runs in either place.
-- ui_stars: one owned character with an Index tile in this world (a Team member first, else any) has its replicated
--   GachaData Copies set here locally
--   (display only; the server never sees it) to 0, 4, 5, 40 and 250, then put back. The scenario opens each panel
--   itself (UiScenarios setPanels; the Backpack's Characters view through its TabTest seam) and puts the panels and the
--   Backpack tab back. At each value its Index card
--   (RacerIndex/Panel/Face/GridHost/Gallery/<id>), its Backpack card (RacerBackpack/Panel/Items/<id>, Characters view)
--   and, when it is on the Team, its altar nameplate (RacerTeam/Panel/Altars/Altar<n>/Nameplate) hold a TextLabel
--   CopyStars with attribute CopyStars = StarConfig.StarLevel(copies) and Text = StarConfig.Glyphs(stars), drawn gold
--   (StarBadge.GOLD), outlined iff >= 16 px on screen (4.42), text >= 13 px on screen, fitting, inside its card; hidden at 0 stars. An
--   undiscovered Index card shows no stars. The Details hint line (shown on hover / tap, which a LocalScript can not
--   drive) is judged offline (Scenarios.stars_ui, StarConfig.DetailsText) and by a screenshot.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local StarConfig = require(Shared:WaitForChild("StarConfig"))
local Catalog = require(Shared:WaitForChild("CharacterCatalog"))
local StarBadge = require(script.Parent.Parent:WaitForChild("StarBadge"))

local FLOOR = 13 -- px on screen (design doc 4.42)
local OUTLINE_FLOOR = 16 -- px on screen: no outline under it (design doc 4.42)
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
		-- design doc 4.42 "no outline under 16 px" (STARS_SPEC 3): the outline is there exactly when the row draws at
		-- 16 px or more on screen
		local outlined = row:FindFirstChildOfClass("UIStroke") ~= nil
		local wantOutline = row.TextSize * scaleOf(row) >= OUTLINE_FLOOR - 0.01
		h.check(res, tag .. "_outlined", outlined, wantOutline, outlined == wantOutline)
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

	-- Opens only `path` (UiScenarios setPanels), runs fn, puts the panels back, whatever fn does.
	local function within(res, path, fn)
		local restore = h.setPanels({ path })
		local ok, err = pcall(fn)
		restore()
		h.check(res, "completed_" .. path, ok and "ok" or tostring(err), "ok", ok)
	end

	function scenarios.ui_stars(res)
		local data = player:FindFirstChild("GachaData")
		-- an owned character with an Index tile in this world (Catalog.All()), a Team member first
		local team = string.split(player:GetAttribute("Team") or "", ",")
		local indexed = {}
		for _, spec in Catalog.All() do
			indexed[spec.Id] = true
		end
		local id
		for _, member in team do
			id = id or (indexed[member] and data and data:FindFirstChild(member) and member) or nil
		end
		for _, spec in data and Catalog.All() or {} do
			id = id or (data:FindFirstChild(spec.Id) and spec.Id) or nil
		end
		h.check(res, "owned_character_of_this_world", id, "an owned id with an Index tile", id ~= nil)
		if not id then
			return
		end
		local entry = data[id]
		local before = entry:GetAttribute("Copies")
		local slot = table.find(team, id)
		local function each(fn)
			for _, copies in COPIES do
				entry:SetAttribute("Copies", copies)
				task.wait(0.3) -- the Index redraw, the Backpack's renderSoon, the Team page's render
				fn("c" .. copies, StarConfig.StarLevel(copies))
			end
		end

		-- Index (owned card; an undiscovered card carries none)
		within(res, "RacerIndex/Panel", function()
			local gallery = at(playerGui, "RacerIndex/Panel/Face/GridHost/Gallery")
			h.check(res, "index_gallery", gallery ~= nil, true, gallery ~= nil)
			local unowned
			for _, spec in Catalog.All() do
				unowned = unowned or (not data:FindFirstChild(spec.Id) and spec.Id) or nil
			end
			local blank = gallery and unowned and gallery:FindFirstChild(unowned)
			if gallery and unowned then
				h.check(res, "undiscovered_tile_exists", blank ~= nil, true, blank ~= nil)
			end
			if blank then
				local row = blank:FindFirstChild(StarBadge.NAME)
				local none = row == nil or not row.Visible
				h.check(res, "undiscovered_no_stars", none, true, none)
			end
			each(function(tag, want)
				local tile = gallery and gallery:FindFirstChild(id)
				judge(res, tag .. "_index", tile, want, tile)
			end)
		end)

		-- Backpack, on its Characters view (the panel's TabTest seam); the tab it was on is put back
		within(res, "RacerBackpack/Panel", function()
			local panel = at(playerGui, "RacerBackpack/Panel")
			local seam = panel and at(panel, "TabTest/Press")
			h.check(res, "backpack_tab_seam", seam ~= nil, true, seam ~= nil)
			if not seam then
				return
			end
			local tab = panel:GetAttribute("Tab")
			seam:Fire("Characters")
			task.wait(0.3)
			local ok, err = pcall(each, function(tag, want)
				local card = at(panel, "Items/" .. id)
				judge(res, tag .. "_backpack", card, want, card)
			end)
			if tab then
				seam:Fire(tab)
				local deadline = os.clock() + 1 -- signals are deferred: pickTab runs after this thread yields
				repeat
					task.wait(0.05)
				until panel:GetAttribute("Tab") == tab or os.clock() > deadline
				h.check(res, "backpack_tab_put_back", panel:GetAttribute("Tab"), tab, panel:GetAttribute("Tab") == tab)
			end
			if not ok then
				error(err, 0)
			end
		end)

		-- Team page: the member's altar nameplate
		if slot then
			within(res, "RacerTeam/Panel", function()
				each(function(tag, want)
					local plate = at(playerGui, "RacerTeam/Panel/Altars/Altar" .. slot .. "/Nameplate")
					judge(res, tag .. "_team_slot", plate, want, nil)
				end)
			end)
		else
			h.check(res, "team_slot", "not on the Team", "skipped", true)
		end
		entry:SetAttribute("Copies", before)
		h.check(res, "copies_put_back", entry:GetAttribute("Copies"), before, entry:GetAttribute("Copies") == before)
	end

	return { Scenarios = scenarios }
end

return Module
