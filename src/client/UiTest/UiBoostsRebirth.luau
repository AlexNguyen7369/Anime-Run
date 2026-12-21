--!nonstrict
-- The Rebirth panel's live parts, the Daily Rewards gui (Client/BoostDailyUi) and the potions (the Backpack's Misc tab,
-- Client/BackpackUi; the active bottles, Client/ProgressionUi): what they show against the server's attributes and the
-- config modules. Owned by ui-test-writer. Nothing here invokes a remote; the clicks (UiSpec.Clicks rebirth_*, daily_*,
-- potions_*) only run with the RemoteFunctions intercepted (Prepare.Intercept).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local BoostConfig = require(Shared:WaitForChild("BoostConfig"))
local HudFormat = require(Shared:WaitForChild("HudFormat"))
local DailyLoginConfig = require(Shared:WaitForChild("DailyLoginConfig"))
local RebirthConfig = require(Shared:WaitForChild("RebirthConfig"))
local Spec = require(script.Parent.UiSpec)
local UiResponsive = require(script.Parent.UiResponsive)

local Extras = {}
local SOLD_TICK_WAIT = 20 -- s: a tick at the slowest roll interval, after an emphasized roll's wait

-- h: check, checkList, find, visible, setPanels, player, pathOf, render, provider, viewports, contains, intersects,
-- rstr (UiScenarios' helpers). Returns { Scenarios, After, Snapshot }.
function Extras.Build(h)
	local RB, DB, BP = Spec.Rebirth, Spec.DailyBoosts, Spec.Backpack
	local scenarios, after = {}, {}

	local function attr(name)
		return h.player:GetAttribute(name)
	end
	local function has(text, piece)
		return string.find(text, piece, 1, true) ~= nil
	end
	local function today()
		return math.floor(os.time() / 86400)
	end

	-- Rebirth -------------------------------------------------------------------------------------------------

	local function colourOk(family, c)
		local test = RB.Colours[family]
		return test ~= nil and test(c)
	end
	local function rgb(c)
		return ("rgb(%d,%d,%d)"):format(
			math.floor(c.R * 255 + 0.5),
			math.floor(c.G * 255 + 0.5),
			math.floor(c.B * 255 + 0.5)
		)
	end

	-- The panel's declared nodes found by name (UiSpec.Rebirth.Nodes). Returns nodes (name -> instance, "Panel" ->
	-- the panel) and the list of problems (missing, duplicated, under the wrong parent, wrong class).
	local function rebirthNodes()
		local panel = h.find(RB.Panel)
		if not panel then
			return nil, { RB.Panel .. " missing" }
		end
		local nodes, bad = { Panel = panel }, {}
		for _, spec in RB.Nodes do
			local found = {}
			for _, d in panel:GetDescendants() do
				if d.Name == spec.Name then
					table.insert(found, d)
				end
			end
			local parent = nodes[spec.Parent]
			if #found ~= 1 then
				table.insert(bad, ("%s: found %d, want exactly 1"):format(spec.Name, #found))
			elseif not (parent and parent:IsAncestorOf(found[1])) then
				table.insert(bad, ("%s: %s is not under %s"):format(spec.Name, h.pathOf(found[1]), spec.Parent))
			elseif not found[1]:IsA(spec.Class) then
				table.insert(bad, ("%s: %s, want %s"):format(spec.Name, found[1].ClassName, spec.Class))
			else
				nodes[spec.Name] = found[1]
			end
		end
		return nodes, bad
	end

	-- A tile's <Tile>Icon and <Tile>Caption (declared in UiSpec.Rebirth.Nodes, so rebirthNodes found them once under
	-- their tile).
	local function tileParts(nodes, tileName)
		return nodes[tileName .. "Icon"], nodes[tileName .. "Caption"]
	end

	local function required()
		return RebirthConfig.Requirements(attr("RebirthLevel") or 0).Money
	end

	-- What the panel shows that follows the server and the config modules: reward captions, the requirement bar and
	-- the RebirthButton's state. Used by ui_rebirth and after the (intercepted) rebirth clicks.
	-- skipLabel: after an intercepted click the label shows the proxy's made-up reply for a while (not the server's).
	local function rebirthTruth(res, nodes, skipLabel)
		nodes = nodes or {}
		-- Reward captions: the NEXT rebirth's gains from RebirthConfig. Multiplier tiles show the NEXT TOTAL multi,
		-- RebirthConfig.NextMultiplier(RebirthLevel) = the luck multi of RebirthLevel + 1 (design doc 4.14).
		local captions = {}
		local rebirthLevel = attr("RebirthLevel") or 0
		for _, tile in RB.Tiles do
			local value = if tile.Multiplier
				then RebirthConfig.NextMultiplier(rebirthLevel)
				elseif tile.Next then RebirthConfig[tile.Next](rebirthLevel + 1)
				elseif tile.Points then RebirthConfig.NextPoints(rebirthLevel, attr("RebirthBest"))
				else RebirthConfig[tile.Config]
			local _, caption = tileParts(nodes, tile.Name)
			local text = caption and caption:IsA("TextLabel") and caption.Text or nil
			if type(value) ~= "number" then
				table.insert(
					captions,
					("%s: RebirthConfig.%s is %s"):format(
						tile.Name,
						tile.Next or tile.Config or "NextPoints",
						typeof(value)
					)
				)
			else
				local want
				if tile.Multiplier then
					want = tile.Format:format(HudFormat.Multi(value))
				else
					local n = tile.Percent and math.floor(value * 100 + 0.5) or value
					want = (tile.Plural and n ~= 1) and tile.Plural:format(n) or tile.Format:format(n)
				end
				if text ~= want then
					table.insert(captions, ("%sCaption %q, want %q"):format(tile.Name, tostring(text), want))
				end
			end
		end
		h.checkList(res, "rebirth_reward_captions_match_config", captions)

		-- Requirement bar: "<MoneyText(Money)> / <MoneyText(required)>", fill = Money / required (owner 2026-11-01)
		local stats = h.player:FindFirstChild("leaderstats")
		local moneyValue = stats and stats:FindFirstChild("Money")
		local level, need = moneyValue and moneyValue.Value, required()
		local barText = nodes.BarText and nodes.BarText.Text or "missing"
		local wantText = type(level) == "number"
				and RB.BarFormat:format(HudFormat.MoneyText(level), HudFormat.MoneyText(need))
			or "leaderstats.Money missing"
		h.check(res, "rebirth_bar_text_matches_server", barText, wantText, barText == wantText)
		local fill = nodes.Fill
		local ratio = type(level) == "number" and math.clamp(level / need, 0, 1) or nil
		local shown = nil
		if fill and fill.Parent and fill.Parent:IsA("GuiObject") and fill.Parent.AbsoluteSize.X > 0 then
			h.render()
			shown = fill.AbsoluteSize.X / fill.Parent.AbsoluteSize.X
		end
		h.check(
			res,
			"rebirth_bar_fill_matches_money",
			shown,
			ratio and ("%.3f +- %.2f"):format(ratio, RB.FillTolerance) or "leaderstats.Money missing",
			shown ~= nil and ratio ~= nil and math.abs(shown - ratio) <= RB.FillTolerance
		)
		local met = type(level) == "number" and level >= need
		-- Design doc 4.46: the met fill is vermilion, drawn by the DojoFill gradient (AnimeSkin.Dojo.Fill) over a white
		-- BackgroundColor3; every keypoint times the background is the colour shown (was the 4.42 green fill).
		local fillColour, fillOk = nil, fill ~= nil
		if fill then
			local gradient = fill:FindFirstChild("DojoFill")
			local keys = gradient and gradient:IsA("UIGradient") and gradient.Enabled and gradient.Color.Keypoints
				or { { Value = Color3.new(1, 1, 1) } }
			for _, key in keys do
				local c = fill.BackgroundColor3
				local shownColour = Color3.new(c.R * key.Value.R, c.G * key.Value.G, c.B * key.Value.B)
				fillColour = fillColour or shownColour
				fillOk = fillOk and colourOk("vermilion", shownColour)
			end
		end
		h.check(
			res,
			"rebirth_bar_fill_green_when_met",
			fillColour and rgb(fillColour) or "missing",
			met and "vermilion" or "any (requirement not met)",
			fillColour ~= nil and (not met or fillOk)
		)

		-- RebirthButton: a TextButton, shown, label REBIRTH or a server reply, Active only when the server would accept
		local button = h.find(RB.Button)
		local isButton = button ~= nil and button:IsA("TextButton")
		h.check(res, "rebirth_button_present", button and button.ClassName or "missing", "TextButton", isButton)
		if isButton then
			local eligible = met
			h.check(res, "rebirth_button_enabled_matches_server", button.Active, eligible, button.Active == eligible)
			local label = button:FindFirstChild(RB.ButtonLabel, true)
			local text = label and label:IsA("TextLabel") and label.Text or "missing"
			if skipLabel then
				return
			end
			local allowed = text == RB.ButtonText or string.sub(text, 1, 16) == "REBIRTH COMPLETE"
			for _, reply in RB.ButtonReplies do
				allowed = allowed or text == reply:format(HudFormat.MoneyText(need))
			end
			h.check(res, "rebirth_button_label", text, RB.ButtonText .. " or a server reply", allowed)
		end
	end

	-- Every declared node (tile icons and captions included) inside its parent node and inside the panel, the sections
	-- and the UiSpec.Rebirth.Disjoint groups apart, at every UiSpec.Viewports entry (the panel is open).
	local function clip(r, w)
		local x0, y0 = math.max(r.x, w.x), math.max(r.y, w.y)
		local x1, y1 = math.min(r.x + r.w, w.x + w.w), math.min(r.y + r.h, w.y + w.h)
		if x1 <= x0 or y1 <= y0 then
			return nil
		end
		return { x = x0, y = y0, w = x1 - x0, h = y1 - y0 }
	end
	local function rebirthGeometry(res, nodes)
		local scrolledOf = {} -- node name -> true when it is (under) a PhoneScrolled section
		for _, spec in RB.Nodes do
			scrolledOf[spec.Name] = RB.PhoneScrolled[spec.Name] or scrolledOf[spec.Parent] or nil
		end
		for _, vpSpec in h.viewports do
			local rectOf, vp = h.provider(vpSpec)
			local panelRect = rectOf(nodes.Panel)
			local outside, spill, overlaps = {}, {}, {}
			-- The phone scroll window (afff07c): Rewards' left and top to the REBIRTH button's left and bottom
			local window = nil
			if UiResponsive.VariantOf(vp) == "Phone" and nodes.Rewards and nodes.RebirthButton then
				local rw, bt = rectOf(nodes.Rewards), rectOf(nodes.RebirthButton)
				window = { x = rw.x, y = rw.y, w = bt.x - rw.x, h = bt.y + bt.h - rw.y }
			end
			local function place(spec, obj, parent)
				local name = spec.Name
				local r = rectOf(obj)
				local seen = r
				if window and scrolledOf[name] then
					seen = clip(r, window)
					if not seen then
						return nil -- scrolled out of view
					end
				end
				if not spec.Overhangs and not h.contains(panelRect, seen) then
					table.insert(outside, name .. h.rstr(seen) .. " outside panel " .. h.rstr(panelRect))
				end
				if parent and parent ~= nodes.Panel and not spec.Overhangs then
					local pr = rectOf(parent)
					if not h.contains(pr, r) then
						table.insert(spill, name .. h.rstr(r) .. " outside " .. parent.Name .. h.rstr(pr))
					end
				end
				return seen
			end
			local rects = {}
			for _, spec in RB.Nodes do
				if nodes[spec.Name] then
					rects[spec.Name] = place(spec, nodes[spec.Name], nodes[spec.Parent])
				end
			end
			local groups = { RB.Sections }
			for _, g in RB.Disjoint do
				table.insert(groups, g)
			end
			for _, g in groups do
				for a = 1, #g do
					for b = a + 1, #g do
						local ra, rb = rects[g[a]], rects[g[b]]
						if ra and rb and h.intersects(ra, rb) then
							table.insert(overlaps, g[a] .. h.rstr(ra) .. " x " .. g[b] .. h.rstr(rb))
						end
					end
				end
			end
			h.checkList(res, "rebirth_nodes_inside_panel_" .. vpSpec.Name, outside)
			h.checkList(res, "rebirth_nodes_inside_parent_" .. vpSpec.Name, spill)
			h.checkList(res, "rebirth_no_overlap_" .. vpSpec.Name, overlaps)
		end
	end

	function scenarios.ui_rebirth(res)
		local restore = h.setPanels({ RB.Panel })
		local title = h.find(RB.Title)
		local titleText = title and title:IsA("TextButton") and title.Text or "missing"
		h.check(res, "rebirth_title", titleText, RB.TitleText, titleText == RB.TitleText)

		local panel = h.find(RB.Panel)
		local leftovers = {}
		for _, d in panel and panel:GetDescendants() or {} do
			if table.find(RB.Removed, d.Name) then
				table.insert(leftovers, h.pathOf(d))
			end
		end
		h.checkList(res, "rebirth_old_parts_gone", leftovers)

		local nodes, missing = rebirthNodes()
		h.checkList(res, "rebirth_nodes_present", missing)
		nodes = nodes or {}

		local hidden, texts, colours, fits, unmodelled, icons = {}, {}, {}, {}, {}, {}
		local function textFits(name, label)
			if label:IsA("TextLabel") and not (label.TextFits or label.TextScaled) then
				table.insert(fits, ("%s %q does not fit"):format(name, label.Text))
			end
		end
		for _, spec in RB.Nodes do
			local o = nodes[spec.Name]
			if o then
				if h.visible(o) == (spec.Hidden == true) then
					table.insert(hidden, spec.Name)
				end
				-- A node without a model row is only fine when it is scale-only (the same at every variant)
				local scaleOnly = o:IsA("GuiObject")
					and o.Size.X.Offset == 0
					and o.Size.Y.Offset == 0
					and o.Position.X.Offset == 0
					and o.Position.Y.Offset == 0
				-- On a phone the scrolled sections hang off Panel/Face/RebirthMiddle (afff07c): the same model node
				local path = h.pathOf(o)
				local modelled = UiResponsive.Nodes[path]
					or UiResponsive.Nodes[(string.gsub(path, "/RebirthMiddle/", "/"))]
				if not modelled and not scaleOnly then
					table.insert(unmodelled, h.pathOf(o))
				end
				if o:IsA("TextLabel") then
					if spec.Text and o.Text ~= spec.Text then
						table.insert(texts, ("%s %q, want %q"):format(spec.Name, o.Text, spec.Text))
					end
					for _, piece in spec.Contains or {} do
						if not has(o.Text, piece) then
							table.insert(texts, ("%s %q lacks %q"):format(spec.Name, o.Text, piece))
						end
					end
					if spec.Colour and not colourOk(spec.Colour, o.TextColor3) then
						table.insert(colours, ("%s %s, want %s"):format(spec.Name, rgb(o.TextColor3), spec.Colour))
					end
					textFits(spec.Name, o)
				end
			end
		end
		for _, tile in RB.Tiles do
			local icon, caption = tileParts(nodes, tile.Name)
			if not (icon and icon:IsA("ImageLabel") and icon.Image ~= "" and h.visible(icon)) then
				table.insert(icons, tile.Name .. "Icon: no shown ImageLabel with an Image")
			end
			if not (caption and caption:IsA("TextLabel") and h.visible(caption)) then
				table.insert(icons, tile.Name .. "Caption: no shown TextLabel")
			end
		end
		local button = h.find(RB.Button)
		local label = button and button:FindFirstChild(RB.ButtonLabel, true)
		if label then
			textFits(RB.ButtonLabel, label)
		end
		h.checkList(res, "rebirth_nodes_shown", hidden)
		h.checkList(res, "rebirth_texts_match_spec", texts)
		h.checkList(res, "rebirth_heading_colours", colours)
		h.checkList(res, "rebirth_reward_tiles_icon_and_caption", icons)
		h.checkList(res, "rebirth_texts_fit", fits)
		h.checkList(res, "rebirth_nodes_in_responsive_model", unmodelled)
		h.check(
			res,
			"rebirth_button_shown",
			button ~= nil and h.visible(button),
			true,
			button ~= nil and h.visible(button)
		)

		rebirthTruth(res, nodes)
		if #missing == 0 then
			rebirthGeometry(res, nodes)
		else
			h.check(res, "rebirth_geometry_measured", "nodes missing", "all nodes present", false)
		end
		restore()
	end

	-- After the (intercepted, refused) click: nothing was reset and the panel still shows the server's truth
	function after.rebirth_not_optimistic(res, ctx)
		local level = attr("RebirthLevel") or 0
		h.check(res, "rebirth_level_unchanged", level, ctx.pre.RebirthLevel, level == ctx.pre.RebirthLevel)
		local stats = h.player:FindFirstChild("leaderstats")
		local money = stats and stats:FindFirstChild("Money")
		local moneyNow = money and money.Value
		h.check(
			res,
			"rebirth_money_not_reset",
			moneyNow,
			ctx.pre.ProgressionMoney,
			moneyNow == ctx.pre.ProgressionMoney
		)
		-- retired: rebirth_speed_not_reset (no Speed stat; rebirth resets Money only, design doc 4.13 / 4.14)
		rebirthTruth(res, (rebirthNodes()), true)
	end

	-- W2-02 (fa-econ2; WORLD2_SPEC "Undecided arrival"): after the click whose intercepted Rebirth answered false,
	-- "Travelling" (ServerSetup rebirth_reply_travelling, RebirthService.Rebirth's reply to a travelling player), the
	-- button's label shows readable text for it (it names the travel) that UiSpec.Rebirth.ButtonReplies allows.
	-- The reply shows for only 2.5 s and this After runs past the ack plus Waits.ClickSettle, so the label's texts are
	-- judged as the click's Prepare.Before recorded them (UiSpec.Rebirth.ReplyWatch), plus the label's text now. At least
	-- one must name the travel, and every one that names it must be exactly a ButtonReplies text.
	function after.rebirth_travelling_reply_shown(res)
		local button = h.find(RB.Button)
		local label = button and button:FindFirstChild(RB.ButtonLabel, true)
		local current = label and label:IsA("TextLabel") and label.Text or nil
		local watch = RB.ReplyWatch
		local need = RebirthConfig.Requirements(attr("RebirthLevel") or 0).Money
		local function allowed(text)
			for _, reply in RB.ButtonReplies do
				if text == reply:format(HudFormat.MoneyText(need)) then
					return true
				end
			end
			return false
		end
		local seen = {}
		for _, text in type(watch.Texts) == "table" and watch.Texts or {} do
			table.insert(seen, text)
		end
		if current then
			table.insert(seen, current)
		end
		local travel, wrong = nil, nil
		for _, text in seen do
			if has(string.lower(text), "travel") then
				if allowed(text) then
					travel = travel or text
				else
					wrong = wrong or text
				end
			end
		end
		local shown = wrong
			or travel
			or (watch.Missing and "label missing at the click" or ("seen: " .. table.concat(seen, " | ")))
		h.check(
			res,
			"rebirth_travelling_reply_readable",
			shown,
			"a ButtonReplies text naming the travel",
			travel ~= nil and wrong == nil
		)
	end

	-- Daily Rewards and potions ------------------------------------------------------------------------------

	-- The DailyRewardButton's text against the server's DailyLast. Returns shown, wanted, ok.
	-- The HUD Daily pill draws its words on its Caption label; the TextButton's own Text is "" (Client/HudChrome pill(),
	-- the countdown written to that label once claimed). L35: reading the button's Text saw "" in Studio pass 2.
	local function dailyButton()
		local button = h.find(DB.Daily)
		local caption = button and button:IsA("TextButton") and button:FindFirstChild("Caption")
		local text = caption and caption:IsA("TextLabel") and caption.Text or "missing"
		if attr("DailyLast") ~= today() then
			return text, DB.DailyText[false], text == DB.DailyText[false]
		end
		local left = 86400 - os.time() % 86400
		local want = DB.DailyText[true]:format(math.floor(left / 3600), math.floor(left / 60) % 60, left % 60)
		local hh, mm, ss = string.match(text, "(%d+):(%d%d):(%d%d)$")
		local shownLeft = hh and (tonumber(hh) * 3600 + tonumber(mm) * 60 + tonumber(ss))
		-- the words before the clock: the hour has one or two digits, so cut at the clock, not at a fixed length
		-- (L35 review: under 10 h the old cut kept the whole clock and the tolerance never applied)
		local prefix = string.match(want, "^(.-)%d+:%d%d:%d%d$")
		local ok = shownLeft ~= nil
			and prefix ~= nil
			and string.match(text, "^(.-)%d+:%d%d:%d%d$") == prefix
			and math.abs(shownLeft - left) <= DB.TimerTolerance
		return text, want, ok
	end

	local function modalView()
		local title = h.find(DB.Title)
		local text = title and title:IsA("TextLabel") and title.Text or ""
		-- "DAILY REWARDS • 7 DAYS" (the Quests view shares the modal; potions live in the Backpack)
		return has(text, DB.DailyTitle) and "daily" or "unknown", text
	end

	-- Where the Backpack's Misc tab differs from the server's potion inventory (HUD_LAYOUT_SPEC section 3, "Backpack
	-- owns potion presentation"): one tile per potion with Boost_<id> > 0, named by its id, its Count "x<n>" shortened like
	-- every number (HudFormat.Short); no tile for a potion the server says is not owned, no other tile.
	local function potionTileProblems()
		local panel, items = h.find(BP.Panel), h.find(BP.Items)
		if not (panel and items and panel:IsA("GuiObject") and h.visible(panel)) then
			return { BP.Panel .. " not shown" }
		end
		if panel:GetAttribute("Tab") ~= "Misc" then
			return { ("Backpack shows the %s tab, not Misc"):format(tostring(panel:GetAttribute("Tab"))) }
		end
		local bad, owned = {}, {}
		for _, category in BoostConfig.Order do
			for _, item in BoostConfig.ItemsFor(category) do
				local count = attr("Boost_" .. item.Id) or 0
				local tile = items:FindFirstChild(item.Id)
				if count <= 0 then
					if tile then
						table.insert(bad, item.Id .. ": tile shown with Boost_" .. item.Id .. " = " .. tostring(count))
					end
				else
					owned[item.Id] = true
					local label = tile and tile:FindFirstChild("Count")
					local want = "x" .. HudFormat.Short(count)
					if not (tile and tile:IsA("GuiButton")) then
						table.insert(bad, ("%s: no tile, server owns %d"):format(item.Id, count))
					elseif not (label and label:IsA("TextLabel") and label.Text == want) then
						table.insert(
							bad,
							("%s: Count %q, want %q"):format(item.Id, label and label.Text or "missing", want)
						)
					end
				end
			end
		end
		for _, child in items:GetChildren() do
			if child:IsA("GuiButton") and not owned[child.Name] then
				table.insert(bad, child.Name .. ": a tile the server's inventory has no potion for")
			end
		end
		return bad
	end

	-- Where the active potion bottles (HUD_LAYOUT_SPEC section 5) differ from the server's BoostUntil_<id>: a bottle per
	-- category shows only while the server says a tier of it runs, naming the strongest. A potion within a second of
	-- its expiry is not judged (the bottles refresh on their own tick).
	local function potionBottleProblems()
		local now = os.time()
		local bad = {}
		for _, category in BoostConfig.Order do
			local best, unsure = nil, false
			for _, item in BoostConfig.ItemsFor(category) do
				local untilAt = attr("BoostUntil_" .. item.Id)
				if type(untilAt) == "number" and math.abs(untilAt - now) <= 1 then
					unsure = true
				elseif
					type(untilAt) == "number"
					and untilAt > now
					and not (best and best.Multiplier >= item.Multiplier)
				then
					best = item
				end
			end
			local bottle = h.find(DB.PotionBottles .. "/" .. category .. "Potion")
			if not bottle then
				table.insert(bad, category .. ": no bottle slot")
			elseif not unsure then
				local shownId = bottle.Visible and bottle:GetAttribute("PotionId") or nil
				local wantId = best and best.Id or nil
				if shownId ~= wantId then
					table.insert(
						bad,
						("%s bottle shows %s, server says %s"):format(category, tostring(shownId), tostring(wantId))
					)
				end
			end
		end
		return bad
	end

	-- Where the Daily view differs from the server's DailyStreak / DailyLast.
	local function dailyProblems()
		local view, title = modalView()
		local content = h.find(DB.Content)
		if view ~= "daily" or not content then
			return { ("modal shows %q, not the Daily Rewards"):format(title) }
		end
		local bad = {}
		local days = #DailyLoginConfig.Rewards
		local streak = math.clamp(attr("DailyStreak") or 0, 0, days)
		local claimed = attr("DailyLast") == today()
		for day = 1, days do
			local row = content:FindFirstChild("RewardCards")
			row = row and row:FindFirstChild(DB.DayRow:format(day))
			local label = row and row:FindFirstChild("Label")
			if not (row and row:IsA("Frame") and label and has(label.Text, DB.DayText:format(day))) then
				table.insert(bad, ("day %d: no row"):format(day))
			else
				local completion = row:FindFirstChild("Completion")
				local marked = completion and completion:IsA("TextLabel") and has(completion.Text, DB.DoneMark)
				if marked ~= (day <= streak) then
					table.insert(bad, ("day %d completion with DailyStreak %d"):format(day, streak))
				end
			end
		end
		local claim = content:FindFirstChild("Claim")
		local want = claimed and DB.ClaimText[true] or DB.ClaimText[false]:format(math.min(streak + 1, days))
		if not (claim and claim:IsA("TextButton")) then
			table.insert(bad, "no Claim button")
		elseif claim.Text ~= want or claim.Active ~= not claimed then
			table.insert(
				bad,
				("Claim shows %q Active=%s, want %q Active=%s"):format(
					claim.Text,
					tostring(claim.Active),
					want,
					tostring(not claimed)
				)
			)
		end
		return bad
	end

	-- Design doc 4.41, owner 2026-11-05: red text, no background, gone within 1 s, for each blocked try. BagFullHit is what the loop fires.
	function scenarios.ui_bag_full(res)
		local gui = h.find("RollExtras")
		h.check(res, "bag_full_gui", gui ~= nil, true, gui ~= nil)
		local label = h.find("RollExtras/BagFull")
		h.check(
			res,
			"bag_full_is_text",
			label and label.ClassName,
			"TextLabel",
			label ~= nil and label:IsA("TextLabel")
		)
		if not (label and label:IsA("TextLabel")) then
			return
		end
		h.check(res, "bag_full_no_background", label.BackgroundTransparency, 1, label.BackgroundTransparency == 1)
		h.check(res, "bag_full_text", label.Text, "BAG FULL", label.Text == "BAG FULL")
		local c = label.TextColor3
		h.check(res, "bag_full_red", rgb(c), "red", c.R >= 0.5 and c.G < 0.3 and c.B < 0.3)
		local buttons = {}
		for _, d in gui:GetDescendants() do
			if d:IsA("GuiButton") then
				table.insert(buttons, d.Name) -- auto sell is in Settings only (owner 2026-11-09)
			end
		end
		h.checkList(res, "bag_full_no_buttons", buttons)
		local function untilShown(want, seconds)
			local deadline = os.clock() + seconds
			while h.visible(label) ~= want and os.clock() < deadline do
				task.wait()
			end
			return h.visible(label)
		end
		h.check(res, "bag_full_hidden_at_rest", untilShown(false, 1.5), false, untilShown(false, 0) == false)
		-- Bag full tip (commit c80e4de, design doc 4.41): the first BAG FULL of a session spotlights the Items button for
		-- 6 s, with no dim and no click block, then the gui goes. A session that already had its hit has no BagFullTip.
		local tip = h.find("BagFullTip")
		local tipFirst = tip ~= nil and tip:IsA("ScreenGui") and not tip.Enabled
		local tipShownAt, tipClosedAt = nil, nil
		local fired, why = h.requestSetup("bag_full_hit")
		h.check(res, "bag_full_hit_setup", tostring(why), "ok", fired == true)
		if tipFirst then
			local deadline = os.clock() + 1
			while not tip.Enabled and tip.Parent and os.clock() < deadline do
				task.wait()
			end
			tipShownAt = os.clock()
			local gone = tip.AncestryChanged:Connect(function()
				if not tip.Parent and not tipClosedAt then
					tipClosedAt = os.clock()
				end
			end)
			task.delay(10, function()
				gone:Disconnect()
			end)
			h.check(res, "bag_full_tip_shows_on_first_hit", tip.Enabled, true, tip.Enabled == true)
			local step, text = h.find("BagFullTip/Layer/Card/Step"), h.find("BagFullTip/Layer/Card/Text")
			h.check(res, "bag_full_tip_step", step and step.Text, "BAG FULL", step ~= nil and step.Text == "BAG FULL")
			local tipText = "Sell spares in your Bag, or turn on Auto Sell in Settings"
			h.check(res, "bag_full_tip_text", text and text.Text, tipText, text ~= nil and text.Text == tipText)
			local dim = h.find("BagFullTip/Layer/Shade/Dim")
			h.check(res, "bag_full_tip_no_dim", dim and dim.Transparency, 1, dim ~= nil and dim.Transparency == 1)
			local blocking = {}
			for _, name in { "Top", "Bottom", "Left", "Right" } do
				local strip = h.find("BagFullTip/Layer/" .. name)
				if strip and strip.Visible then
					table.insert(blocking, name)
				end
			end
			h.checkList(res, "bag_full_tip_no_click_block", blocking)
		else
			h.check(res, "bag_full_tip_already_used_this_session", tip, "nil", tip == nil)
		end
		h.check(res, "bag_full_shows_on_a_hit", untilShown(true, 2), true, h.visible(label))
		local shownAt = os.clock()
		h.check(res, "bag_full_solid_at_first", label.TextTransparency, "< 0.5", label.TextTransparency < 0.5)

		-- A second try restarts it: solid again, and a full second from there.
		task.wait(0.6)
		local faded = label.TextTransparency
		h.check(res, "bag_full_fades", faded, "> 0", faded > 0)
		h.requestSetup("bag_full_hit")
		local deadline, restarted = os.clock() + 1, false
		while not restarted and os.clock() < deadline do
			restarted = label.TextTransparency < faded
			task.wait()
		end
		h.check(res, "bag_full_restarts_on_a_hit", restarted, true, restarted)
		shownAt = os.clock()
		local gone = untilShown(false, 1.5) == false
		local seconds = os.clock() - shownAt
		h.check(res, "bag_full_gone", gone, true, gone)
		h.check(res, "bag_full_gone_within_1_s", seconds, "<= 1.2", seconds <= 1.2)

		-- Owner 2026-11-06: a tick that sells at a full bag warns too. The real loop, on this player; rolls and copies are the server's.
		local rollsBefore = attr("Rolls")
		local soldUp, soldWhy = h.requestSetup("bag_full_sold")
		h.check(res, "bag_full_sold_setup", tostring(soldWhy), "ok", soldUp == true)
		local warned = untilShown(true, SOLD_TICK_WAIT)
		h.check(res, "bag_full_warns_on_a_sold_tick", warned, true, warned == true)
		local rolled = attr("Rolls") ~= rollsBefore
		h.check(res, "bag_full_sold_tick_counts", attr("Rolls"), "not " .. tostring(rollsBefore), rolled)
		h.check(res, "bag_full_stays_full", attr("BagFull"), true, attr("BagFull") == true)
		-- A missing roll's failure reads the cause (ui_toast, ui_roll_anim), proved on this really full bag.
		local noRoll = Spec.NoRollWhy(h.player)
		h.check(
			res,
			"no_roll_reason_names_full_bag",
			noRoll,
			"bag full",
			string.find(noRoll, "bag full", 1, true) ~= nil
		)
		h.check(res, "bag_full_autoroll_stays_on", attr("AutoRoll"), true, attr("AutoRoll") == true)
		if tipShownAt then
			-- 6 s (proposed) after it showed the tip closes by itself; later hits this session show nothing
			while h.find("BagFullTip") and os.clock() < tipShownAt + 7 do
				task.wait(0.1)
			end
			local open = (tipClosedAt or os.clock()) - tipShownAt
			h.check(res, "bag_full_tip_closes_by_itself", h.find("BagFullTip"), "nil", h.find("BagFullTip") == nil)
			h.check(res, "bag_full_tip_closes_within_6_s", open, "<= 6.5", open <= 6.5)
		end
		h.requestSetup("bag_full_hit")
		task.wait(0.5)
		h.check(res, "bag_full_tip_once_per_session", h.find("BagFullTip"), "nil", h.find("BagFullTip") == nil)
		h.requestSetup("bag_spares_clear")
		untilShown(false, 1.5)
	end

	-- After the real press: it opens the Auto Sell popup and sends nothing; its Close shuts it.
	function after.auto_sell_popup_open(res)
		local popup = h.find("RollOptions/AutoSell")
		h.check(
			res,
			"auto_sell_popup_opens",
			popup ~= nil and h.visible(popup),
			true,
			popup ~= nil and h.visible(popup)
		)
	end
	function after.auto_sell_popup_closed(res)
		local popup = h.find("RollOptions/AutoSell")
		h.check(
			res,
			"auto_sell_popup_closes",
			popup ~= nil and h.visible(popup),
			false,
			popup ~= nil and not h.visible(popup)
		)
	end

	function scenarios.ui_daily_boosts(res)
		for _, part in
			{
				{ "bag_button", DB.Bag, "TextButton", "BAG" },
				{ "daily_button", DB.Daily, "TextButton" },
				{ "status", DB.Status, "TextLabel" },
				{ "modal", DB.Panel, "Frame" },
				{ "modal_title", DB.Title, "TextLabel" },
				{ "modal_close", DB.Close, "TextButton", "×" },
				{ "modal_content", DB.Content, "ScrollingFrame" },
			}
		do
			local o = h.find(part[2])
			local ok = o ~= nil and o.ClassName == part[3]
			h.check(res, "daily_boosts_part_" .. part[1], o and o.ClassName or "missing", part[3], ok)
			if ok and part[4] then
				h.check(res, "daily_boosts_text_" .. part[1], o.Text, part[4], o.Text == part[4])
			end
		end
		local text, want, ok = dailyButton()
		h.check(res, "daily_button_follows_server_daily_last", text, want, ok)
		-- Whatever the modal last rendered must be the server's truth (the clicks render and re-check each view)
		-- (Potions are judged in the Backpack by the potions_* clicks: bag_shows_server_inventory, boost_not_optimistic.)
		if modalView() == "daily" then
			h.checkList(res, "daily_view_matches_server", dailyProblems())
		end
	end

	-- The Backpack's potions are the server's inventory (potions_misc_tab, potions_use)
	function after.bag_shows_server_inventory(res)
		h.checkList(res, "bag_shows_server_inventory", potionTileProblems())
	end
	function after.daily_shows_server_streak(res)
		h.checkList(res, "daily_shows_server_streak", dailyProblems())
		local text, want, ok = dailyButton()
		h.check(res, "daily_button_follows_server_daily_last", text, want, ok)
	end
	-- After the (intercepted, refused) use click (potions_use): the server's values are what they were, and the client
	-- shows no more than the server says: the potion's Count is not taken down and no bottle starts for it.
	function after.boost_not_optimistic(res, ctx)
		for _, key in { "Boost_" .. DB.FixtureBoost, "BoostUntil_" .. DB.FixtureBoost } do
			h.check(res, "unchanged_" .. string.lower(key), attr(key), ctx.pre[key], attr(key) == ctx.pre[key])
		end
		h.checkList(res, "boost_not_optimistic_count", potionTileProblems())
		h.checkList(res, "boost_not_optimistic_bottle", potionBottleProblems())
	end
	function after.daily_not_optimistic(res, ctx)
		for _, key in { "DailyLast", "DailyStreak" } do
			h.check(res, "unchanged_" .. string.lower(key), attr(key), ctx.pre[key], attr(key) == ctx.pre[key])
		end
	end

	-- Extra values the click protocol remembers before a click (merged into its attribute snapshot).
	local function snapshot(into)
		into.RebirthLevel = attr("RebirthLevel") or 0
		for _, key in { "DailyLast", "DailyStreak", "Boost_" .. DB.FixtureBoost, "BoostUntil_" .. DB.FixtureBoost } do
			into[key] = attr(key)
		end
		return into
	end

	return { Scenarios = scenarios, After = after, Snapshot = snapshot }
end

return Extras
