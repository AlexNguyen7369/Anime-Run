--!nonstrict
-- Sidekick art wiring (design doc 4.36, 4.37, section 6; docs/SIDEKICK_SPEC.md "Summon presentation", "Summon page"). Owned by
-- ui-test-writer. ui_sidekicks judges the galaxy summon screen (owner 2026-11-12: "The Sidekick UI tests check the galaxy
-- screen's real elements"; "The galaxy screen as built is the rule"): the stage and its featured models and names, the odds
-- button, pity cards, Gem balance and icons, costs, Auto-Sell, More Gems, closing, the Index page and the desktop fit. Its
-- fixture is sidekick_states (UiScenarios.Needs). A press cannot be faked here, so the Bag art, the odds dialog (and its
-- guaranteed odds, fixture sidekick_pity_due), Auto-Sell and More Gems dialogs and the reveals are judged after real clicks
-- (UiSpec.Clicks sidekicks_*). sidekick_big_reveal scripts a 10x holding a Mythic and a Secret.
-- Screen contract (RacerSidekicks.rbxm, Client/SidekickUi): ScreenGui RacerSidekicks; Canvas is the panel PanelSwitch toggles.
--   Open: workspace holds the local stage SummoningStageLocal, Units/Unit1..3 each with one ActualSidekick model (Unit2 the
--   rotation's Mythic Igriz, Unit1 and Unit3 its Legendaries; no Rares, no rates), labels Canvas/Unit<i> (name) and
--   Canvas/Rarity<i>; the camera is Scriptable, the player cannot walk, Lighting has SummonPreviewActive. Closed: camera,
--   movement, lighting and HUD are as they were and the stage is gone (SIDEKICK_SPEC "Summon presentation").
--   Canvas/Balance shows the Gems (HudFormat.Short) with CurrencyGem; Canvas/Once and Canvas/Many show their cost with
--   CurrencyGem; Canvas/Timer shows m:ss to EndsAt; Canvas/Pity1+PityCount1+PityCard1 is Legendary pity, Pity2+PityCount2+
--   PityCard2 Mythic pity ("%d / %d", Track/Progress filled count / limit); Canvas/Featured is the sticker.
--   Canvas/Chances ("Details", owner 2026-11-19) opens Canvas/SummonPanels/ShowChances: one row per rarity, the rotation's
--   odds summed, the Secret first (section 6, owner 2026-11-20). While a guarantee is due (design doc 4.36: Mythic at
--   SidekickPity >= PityCount - 1, else Legendary) the tier reads 100%, the rest 0%, and a line says "<tier> guaranteed".
--   The rows sit in ShowChances/Body/Rates (ScrollingFrame): Row<n> per rarity, then under it one Unit<k> Frame per
--   Sidekick of the live banner (attributes SidekickId, Rarity; Name, Value), at its own rate (the published Odds, or
--   the due tier split evenly); the Secret's unit reads "???" (no name column, owner 2026-11-05). The unit values sum to
--   exactly 100% and each rarity total is the sum of its units (SIDEKICK_SPEC "Panels", owner 2026-11-20; replaces the
--   2026-11-12 "no exact-100% rounding"). Canvas/Banner1 (the Featured tile) opens FeaturedBanner.
--   Auto Sell, More, Info and Many open Canvas/SummonPanels (91113d3): one panel named AutoSell, More, SummonInfo or
--   SummonConfirmation, its red X at <panel>/Header/Close; Many sends its summon only from SummonConfirmation/Buttons/Confirm.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("SidekickConfig"))
local Art = require(Shared:WaitForChild("SidekickArt"))
local HudFormat = require(Shared:WaitForChild("HudFormat"))
local OddsFormat = require(Shared:WaitForChild("OddsFormat"))
local Monetization = require(Shared:WaitForChild("MonetizationConfig"))
local Spec = require(script.Parent.UiSpec)
local Client = script.Parent.Parent
local View = require(Client:WaitForChild("SidekickView"))
local Icons = require(Client:WaitForChild("RollToast"):WaitForChild("Ui"):WaitForChild("HudIcons"))
local HttpService = game:GetService("HttpService")
local Lighting = game:GetService("Lighting")
local UiMotion = require(Client:WaitForChild("UiMotion"))

local GUI = "RacerSidekicks"
local CANVAS = GUI .. "/Canvas"
local PANELS = CANVAS .. "/SummonPanels" -- the reference-sheet panels (91113d3)
local STAGE = "SummoningStageLocal"
local REVEAL = "RacerSidekickReveal"
local BIG_REVEAL_WAIT = 20 -- s: the whole 10x, flips and both showcases
local WAIT = 5 -- s: models and bag art may arrive a moment after the screen opens
local PHONE_MAX_HEIGHT = 500
local TIMER_SLACK = 3 -- s
local LIGHTING_KEYS = { "Brightness", "Ambient", "OutdoorAmbient", "ExposureCompensation", "GlobalShadows" }

local Module = {}

function Module.Build(h)
	local scenarios, after = {}, {}
	local function check(res, name, got, want)
		h.check(res, name, got, want, got == want)
	end
	local function waitFor(fn)
		local deadline = os.clock() + WAIT
		local value = fn()
		while value ~= nil and os.clock() < deadline do
			task.wait(0.1)
			value = fn()
		end
		return value
	end
	-- nil when `holder` shows a real model; a blank ViewportFrame is a problem too.
	local function modelProblem(holder)
		local viewport = holder and holder:FindFirstChild("Model", true)
		if not (viewport and viewport:IsA("ViewportFrame")) then
			return "no ViewportFrame Model"
		end
		if viewport:FindFirstChildWhichIsA("BasePart", true) == nil then
			return "ViewportFrame Model is empty"
		end
		return nil
	end
	local function allIds()
		local ids = {}
		for _, row in Config.List do
			table.insert(ids, row.Id)
		end
		for _, row in Config.BossDrops do
			table.insert(ids, row.Id)
		end
		return ids
	end
	local function within(outer, r)
		local t = Spec.Tolerance
		return r.x >= outer.x - t
			and r.y >= outer.y - t
			and r.x + r.w <= outer.x + outer.w + t
			and r.y + r.h <= outer.y + outer.h + t
	end
	local function crossing(a, b)
		local t = Spec.Tolerance
		return a.x + a.w > b.x + t and b.x + b.w > a.x + t and a.y + a.h > b.y + t and b.y + b.h > a.y + t
	end

	local function checkModelsFolder(res)
		local folder = ReplicatedStorage:FindFirstChild("SidekickModels")
		check(res, "sidekick_models_folder", folder ~= nil, true)
		for _, id in allIds() do
			local model = folder and folder:FindFirstChild(id)
			check(res, "sidekick_model_" .. id, model and model.ClassName or "missing", "Model")
			check(res, "sidekick_portrait_listed_" .. id, Art[id] ~= nil and Art[id].Portrait ~= nil, true)
		end
	end

	local function checkGemIcon(res, name, icon, image)
		check(res, name .. "_class", icon and icon.ClassName or "missing", "ImageLabel")
		local got = icon and icon:IsA("ImageLabel") and icon.Image or "missing"
		if image then
			check(res, name .. "_image", got, image)
		else
			-- The galaxy screen draws its own gem (RacerSidekicks.rbxm); no rule names the HUD's Tab tilt gem for it.
			h.check(res, name .. "_image", got, "an image", got ~= "missing" and got ~= "")
		end
		return got
	end

	local function public()
		local raw = ReplicatedStorage:GetAttribute("SidekickRotation")
		local ok, value = pcall(HttpService.JSONDecode, HttpService, raw)
		return ok and type(value) == "table" and type(value.Ids) == "table" and value or nil
	end
	local function secretRows()
		local rows = {}
		for _, row in Config.List do
			if row.Rarity == "Secret" then
				table.insert(rows, row)
			end
		end
		return rows
	end
	local function rowsOf(view, rarity)
		local rows = {}
		for _, id in view.Ids do
			local row = Config.Get(id)
			if row.Rarity == rarity then
				table.insert(rows, row)
			end
		end
		return rows
	end
	-- The Mythic and Legendaries of the rotation: what the stage features (SIDEKICK_SPEC "Summon presentation": "as built is the rule"; no Rares).
	-- Commons, Rares and the Secret are in the odds dialog only.
	local function featuredRows(view)
		local rows = {}
		for _, rarity in { "Mythic", "Legendary" } do
			for _, row in rowsOf(view, rarity) do
				table.insert(rows, row)
			end
		end
		return rows
	end
	local function labelText(holder, name)
		local label = holder and holder:FindFirstChild(name)
		return label and label.Text or "missing"
	end
	-- Texts of the screen a player can read: shown labels and buttons, outside the dialog.
	local function shownTexts(holder, skip, skip2)
		local words = {}
		for _, d in holder:GetDescendants() do
			if
				(d:IsA("TextLabel") or d:IsA("TextButton"))
				and h.visible(d)
				and not (skip and d:IsDescendantOf(skip))
				and not (skip2 and d:IsDescendantOf(skip2))
			then
				table.insert(words, d.Text)
			end
		end
		return words
	end
	local function stage()
		return workspace:FindFirstChild(STAGE)
	end
	local function partCount(model)
		local n = 0
		for _, d in model and model:GetDescendants() or {} do
			n += d:IsA("BasePart") and 1 or 0
		end
		return n
	end
	-- nil when stage unit `index` stands this Sidekick's actual model (a clone of SidekickModels[id], same parts).
	local function unitModelProblem(index, id)
		local live = stage()
		if not live then
			return "no " .. STAGE
		end
		local unit = live:FindFirstChild("Units") and live.Units:FindFirstChild("Unit" .. index)
		local model = unit and unit:FindFirstChild("ActualSidekick")
		if not (model and model:IsA("Model")) then
			return "no ActualSidekick in Unit" .. index
		end
		local source = ReplicatedStorage:FindFirstChild("SidekickModels")
		source = source and source:FindFirstChild(id)
		if partCount(model) == 0 or partCount(model) ~= partCount(source) then
			return ("Unit%d is not %s's model (%d parts, want %d)"):format(
				index,
				id,
				partCount(model),
				partCount(source)
			)
		end
		return nil
	end

	-- No Secret, Common, boss drop or Sidekick out of the slot on the screen, by name; Details (the dialog) is apart.
	local function checkScreenHides(res, canvas, view)
		local featured = {}
		for _, row in featuredRows(view) do
			featured[row.Id] = true
		end
		local text = table.concat(shownTexts(canvas, canvas:FindFirstChild("Modal")), " ")
		-- The Rates column lists "Secret" as a rarity with its rate (design doc 4.45 "Summon 1:1 reference", approved
		-- 2026-11-20); the word must not show anywhere else. Names are still judged on the whole screen below.
		local outside =
			table.concat(shownTexts(canvas, canvas:FindFirstChild("Modal"), canvas:FindFirstChild("Rates")), " ")
		check(res, "sidekick_screen_no_secret_word", string.find(outside, "Secret", 1, true) ~= nil, false)
		for _, rows in { Config.List, Config.BossDrops } do
			for _, row in rows do
				if not featured[row.Id] then
					check(
						res,
						"sidekick_screen_hides_name_" .. row.Id,
						string.find(text, row.Name, 1, true) ~= nil,
						false
					)
				end
			end
		end
	end

	-- The galaxy stage: the Mythic Igriz in the centre, the Legendaries beside it, actual 3D models, each one's name and rarity.
	-- No rates under the names and no Rares (SIDEKICK_SPEC "Summon presentation": "as built is the rule").
	local function checkFeatured(res, canvas)
		local view = public()
		check(res, "sidekick_rotation_attribute_readable", view ~= nil, true)
		if not view then
			return
		end
		local mythic, legendaries = rowsOf(view, "Mythic")[1], rowsOf(view, "Legendary")
		check(res, "sidekick_featured_mythic_is_igriz", mythic and mythic.Id, Config.FeaturedMythic)
		-- 4.45 "Summon 1:1 reference": the stage shows the Legendaries sorted by Name.
		local sorted = table.clone(legendaries)
		table.sort(sorted, function(a, b)
			return a.Name < b.Name
		end)
		local slots = { [2] = mythic, [1] = sorted[1], [3] = sorted[2] }
		for index = 1, 3 do
			local row = slots[index]
			if row then
				local problem = waitFor(function()
					return unitModelProblem(index, row.Id)
				end)
				check(res, "sidekick_stage_model_" .. row.Id, problem or "shown", "shown")
				check(res, "sidekick_stage_name_" .. row.Id, labelText(canvas, "Unit" .. index), row.Name)
				check(res, "sidekick_stage_rarity_" .. row.Id, labelText(canvas, "Rarity" .. index), row.Rarity)
			end
		end
		local models = 0
		for _, d in stage() and stage():GetDescendants() or {} do
			models += (d:IsA("Model") and d.Name == "ActualSidekick") and 1 or 0
		end
		check(res, "sidekick_stage_models_only_featured", models, 3)
		checkScreenHides(res, canvas, view)
		local sticker = canvas:FindFirstChild("Featured")
		check(res, "sidekick_sticker_shown", sticker ~= nil and h.visible(sticker), true)
		check(res, "sidekick_sticker_no_odds_claim", string.find(labelText(canvas, "Featured"), "[%d%%]") ~= nil, false)
	end

	-- Models, not portraits, on the page (design doc 4.36 "Art in UI": portraits only in the index and Bag equip). The banner
	-- Canvas/Banner1 may show the Mythic's drawn portrait (SIDEKICK_SPEC "Summon presentation": "as built is the rule").
	local function checkNoPortraits(res, page)
		local banner = page:FindFirstChild("Banner1")
		local portraits, found = {}, {}
		for _, id in allIds() do
			if Art[id] and Art[id].Portrait then
				portraits[Art[id].Portrait] = id
			end
		end
		for _, d in page:GetDescendants() do
			local inBanner = banner ~= nil and (d == banner or d:IsDescendantOf(banner))
			if (d:IsA("ImageLabel") or d:IsA("ImageButton")) and portraits[d.Image] and not inBanner then
				table.insert(found, h.pathOf(d))
			end
		end
		h.checkList(res, "sidekick_page_no_portraits", found)
	end

	local function timerSeconds(timer)
		local minutes, rest = string.match(timer.Text, "(%d+):(%d%d)")
		return minutes and tonumber(minutes) * 60 + tonumber(rest) or nil
	end
	local function checkTimer(res, canvas)
		local timer = canvas:FindFirstChild("Timer")
		check(res, "sidekick_timer_present", timer ~= nil and timer:IsA("TextLabel"), true)
		local view = public()
		if not (timer and timer:IsA("TextLabel") and view) then
			return
		end
		check(res, "sidekick_timer_shown", h.visible(timer), true)
		local got = timerSeconds(timer)
		local want = view.EndsAt - workspace:GetServerTimeNow()
		h.check(
			res,
			"sidekick_timer_counts_to_slot_end",
			got or timer.Text,
			("%d +- %d"):format(want, TIMER_SLACK),
			got ~= nil and math.abs(got - want) <= TIMER_SLACK
		)
		local text = timer.Text
		task.wait(2.1)
		check(res, "sidekick_timer_ticks", timer.Text ~= text, true)
	end

	-- Design doc 4.36 / SIDEKICK_SPEC "Summon page": the Gem balance at the top; the costs; the Gem icons.
	local function checkGemsAndCosts(res, canvas)
		local balance = canvas:FindFirstChild("Balance")
		local gems = h.player:GetAttribute("Gems") or 0
		local shown = waitFor(function()
			local text = balance and balance.Text or "missing"
			return text ~= HudFormat.Short(gems) and text or nil
		end)
		check(res, "sidekick_balance_shows_gems", shown or HudFormat.Short(gems), HudFormat.Short(gems))
		local pageIcon = checkGemIcon(res, "sidekick_page_gem_icon", balance and balance:FindFirstChild("CurrencyGem"))
		for _, cost in
			{
				{ "Once", h.player:GetAttribute("SidekickCost1") or Config.SummonCost },
				{ "Many", h.player:GetAttribute("SidekickCost10") or Config.TenCost },
			}
		do
			-- The buttons read "Once" and "Many" (SIDEKICK_SPEC "Summon presentation": "as built is the rule"; replaces "Summon 1x / 10x").
			local button = canvas:FindFirstChild(cost[1])
			check(
				res,
				"sidekick_summon_label_" .. cost[1],
				string.find(button and button.Text or "", cost[1], 1, true) == 1,
				true
			)
			check(res, "sidekick_summon_button_shown_" .. cost[1], button ~= nil and h.visible(button), true)
			local text = button and button.Text or ""
			check(res, "sidekick_cost_shown_" .. cost[1], string.find(text, tostring(cost[2]), 1, true) ~= nil, true)
			checkGemIcon(
				res,
				"sidekick_cost_gem_icon_" .. cost[1],
				button and button:FindFirstChild("CurrencyGem"),
				pageIcon
			)
		end
	end

	-- More Gems: two pack cards and a "More" button, no badges (SIDEKICK_SPEC "Summon presentation": "as built is the rule"; replaces the four-pack
	-- column). The More dialog is judged after its real press (after.sidekicks_more_gems).
	local function checkMoreGems(res, canvas)
		local more = canvas:FindFirstChild("More")
		check(res, "sidekick_more_gems_shown", more ~= nil and h.visible(more), true)
		local names = {}
		for _, pack in Monetization.GemPacks do
			names[pack.Name .. " Gems"] = pack
		end
		for i = 1, 2 do
			local offer = canvas:FindFirstChild("Offer" .. i)
			local pack = offer and names[labelText(offer, "Title")]
			check(res, "sidekick_offer_is_a_pack_" .. i, pack ~= nil, true)
			if pack then
				check(res, "sidekick_offer_price_" .. i, labelText(offer, "Price"), "R$" .. pack.RobuxPrice)
			end
		end
	end

	-- The slot turns while the screen is open: the timer follows with nobody reopening it, and the featured Mythic stays Igriz
	-- (SIDEKICK_SPEC "Summon presentation"). The odds dialog is built on its press, so only the stage and timer can follow.
	local function checkSlotChange(res, canvas)
		local request = ReplicatedStorage:FindFirstChild("UiTestSetupRequest")
		local timer = canvas:FindFirstChild("Timer")
		check(res, "sidekick_slot_change_parts", request ~= nil and timer ~= nil, true)
		local before = public()
		if not (request and timer and before) then
			return
		end
		request:InvokeServer("sidekick_ui_clock:next")
		local problem = waitFor(function()
			local now = public()
			if not now or now.EndsAt == before.EndsAt then
				return "attribute did not change"
			end
			local got = timerSeconds(timer)
			if not (got and math.abs(got - (now.EndsAt - workspace:GetServerTimeNow())) <= TIMER_SLACK) then
				return "timer still on the old slot: " .. timer.Text
			end
			return nil
		end)
		check(res, "sidekick_slot_change_followed", problem or "followed", "followed")
		local mythic = public() and rowsOf(public(), "Mythic")[1]
		check(res, "sidekick_slot_change_mythic_stays_igriz", labelText(canvas, "Unit2"), mythic and mythic.Name)
		checkScreenHides(res, canvas, public() or before)
		request:InvokeServer("sidekick_ui_clock:real")
		local back = waitFor(function()
			local now = public()
			return not (now and now.EndsAt == before.EndsAt) and "not back" or nil
		end)
		check(res, "sidekick_slot_change_back", back or "back", "back")
	end

	-- Rarity -> percent Details must show (SIDEKICK_SPEC "Panels", design doc section 6 owner 2026-11-20): the rotation's
	-- odds summed per rarity, the Secret its own line. tier: the rarity a due guarantee pays; it reads 100%, the rest 0.
	local function wantOdds(view, tier)
		local odds = {}
		local served = view.Odds or {}
		for _, id in view.Ids do
			local rarity = Config.Get(id).Rarity
			odds[rarity] = tier and (rarity == tier and 100 or 0) or (odds[rarity] or 0) + (served[id] or 0)
		end
		odds.Secret = tier and 0 or served[view.SecretId] or 0
		return odds
	end
	-- The panel's rows in order: { rarity, shown percent }. Details keeps them in Body/Rates (SummonPanels Chances,
	-- owner 2026-11-20); `units` true lists the Unit<k> rows instead (with id and rarity), else the Row<n> totals.
	local function panelRows(panel, units)
		local rows = {}
		local body = panel and panel:FindFirstChild("Body")
		local holder = body and body:FindFirstChild("Rates") or body
		for _, r in holder and holder:GetChildren() or {} do
			local name, value = r:FindFirstChild("Name"), r:FindFirstChild("Value")
			local isUnit = string.sub(r.Name, 1, 4) == "Unit"
			if r:IsA("Frame") and name and value and isUnit == (units == true) then
				table.insert(rows, {
					order = r.LayoutOrder,
					name = name.Text,
					value = value.Text,
					id = r:GetAttribute("SidekickId"),
					rarity = r:GetAttribute("Rarity"),
				})
			end
		end
		table.sort(rows, function(x, y)
			return x.order < y.order
		end)
		return rows
	end
	-- A shown percent in 1/10000 % steps (SummonPanels shows up to 4 decimals), nil when it is not a percent.
	local function steps(value)
		local shown = tonumber(string.match(value or "", "^([%d%.]+)%%$"))
		return shown and math.floor(shown * 10000 + 0.5) or nil
	end
	-- nil when Details lists every Sidekick of the live banner under its rarity total (SIDEKICK_SPEC "Panels", owner
	-- 2026-11-20): each id once, after its rarity's Row and before the next, at its own rate (the published Odds, or
	-- the due tier split evenly over its Sidekicks) within one display step per unit, each total the sum of its units,
	-- and the unit values summing to exactly 100%. The Secret's unit carries no name.
	local function unitsProblem(panel, view, tier)
		local served, ids = view.Odds or {}, table.clone(view.Ids)
		table.insert(ids, view.SecretId)
		local want, inTier = {}, 0
		for _, id in ids do
			inTier += (tier and Config.Get(id).Rarity == tier) and 1 or 0
		end
		for _, id in ids do
			local rarity = Config.Get(id).Rarity
			want[id] = tier and (rarity == tier and 100 / inTier or 0) or served[id] or 0
		end
		local all = {}
		for _, r in panelRows(panel) do
			table.insert(all, { order = r.order, total = r })
		end
		for _, u in panelRows(panel, true) do
			table.insert(all, { order = u.order, unit = u })
		end
		table.sort(all, function(x, y)
			return x.order < y.order
		end)
		local seen, sum, under, unitSum = {}, 0, nil, {}
		for _, item in all do
			if item.total then
				under = item.total
				unitSum[under] = 0
			else
				local u = item.unit
				local got = steps(u.value)
				if not (u.id and want[u.id]) then
					return ("unit %s (%s) is not on the live banner"):format(tostring(u.id), u.name)
				elseif seen[u.id] then
					return u.id .. " listed twice"
				elseif not under or under.name ~= Config.Get(u.id).Rarity or u.rarity ~= under.name then
					return ("%s listed under %s, its rarity is %s"):format(
						u.id,
						under and under.name or "no total",
						Config.Get(u.id).Rarity
					)
				elseif not got or math.abs(got - want[u.id] * 10000) > 1 then
					return ("%s shows %s, want %.4f%%"):format(u.id, u.value, want[u.id])
				elseif Config.Get(u.id).Rarity == "Secret" and u.name ~= "???" then
					return "the Secret's unit is named " .. u.name
				end
				seen[u.id] = true
				sum += got
				unitSum[under] += got
			end
		end
		for _, id in ids do
			if not seen[id] then
				return id .. " (" .. Config.Get(id).Rarity .. ") not listed"
			end
		end
		for total, got in unitSum do
			if steps(total.value) ~= got then
				return ("%s total %s, its units sum to %.4f%%"):format(total.name, total.value, got / 10000)
			end
		end
		if sum ~= 1000000 then
			return ("units sum to %.4f%%, want exactly 100%%"):format(sum / 10000)
		end
		return nil
	end
	-- nil when the rows are the Secret first, then the rarities high to low, each with its summed percent (up to 4
	-- decimals; exact-100% display rounding by largest remainder, owner 2026-11-20, moves each unit by at most one
	-- 0.0001% step, so a total may sit that many steps off the raw sum).
	local function dialogProblem(rows, want, units)
		local order = { "Secret", "Mythic", "Legendary", "Epic", "Rare", "Common" }
		local wantNames = {}
		for _, rarity in order do
			if want[rarity] then
				table.insert(wantNames, rarity)
			end
		end
		local names = {}
		for _, row in rows do
			table.insert(names, row.name)
		end
		if table.concat(names, ",") ~= table.concat(wantNames, ",") then
			return "rows " .. table.concat(names, ",") .. " want " .. table.concat(wantNames, ",")
		end
		for _, row in rows do
			local shown = tonumber(string.match(row.value, "^([%d%.]+)%%$"))
			local slack = 0.00006 + 0.0001 * (units and units[row.name] or 0)
			if not shown or math.abs(shown - want[row.name]) > slack then
				return ("%s shows %s, want %.4f%%"):format(row.name, row.value, want[row.name])
			end
		end
		return nil
	end
	local function panelText(panel)
		local texts = {}
		for _, d in panel and panel:GetDescendants() or {} do
			if d:IsA("TextLabel") then
				table.insert(texts, d.Text)
			end
		end
		return table.concat(texts, "\n")
	end
	-- Section 6: every outcome with its percent before any summon, behind the odds button. It reads "Details"
	-- (owner 2026-11-19); the dialog is judged after its press.
	local function checkDetails(res, canvas)
		local button = canvas:FindFirstChild("Chances")
		check(res, "sidekick_odds_button_shown", button ~= nil and h.visible(button), true)
		check(res, "sidekick_odds_button_label", labelText(button, "PaperLabel"), "Details")
		local view = public()
		check(res, "sidekick_public_has_odds", view and type(view.Odds), "table")
		if view then
			local liveIsAChoice = false
			for _, row in secretRows() do
				liveIsAChoice = liveIsAChoice or row.Id == view.SecretId
			end
			check(res, "sidekick_view_secret_id_is_a_choice", liveIsAChoice, true)
		end
	end
	-- After a real press of the odds button: tier nil, or the guarantee the fixture made due.
	local function checkDialogOdds(res, tag, tier)
		local overlay, view = h.find(PANELS), public()
		local panel = overlay and overlay:FindFirstChild("ShowChances")
		check(res, "sidekick_odds_dialog_opened" .. tag, panel ~= nil and h.visible(overlay), true)
		check(
			res,
			"sidekick_odds_dialog_title" .. tag,
			labelText(panel and panel:FindFirstChild("Header"), "Title"),
			"Details"
		)
		check(res, "sidekick_odds_rotation_readable" .. tag, view ~= nil, true)
		if not view then
			return
		end
		local perRarity = {} -- Sidekicks per rarity on the live banner: each may move a total by one display step
		for _, id in view.Ids do
			local rarity = Config.Get(id).Rarity
			perRarity[rarity] = (perRarity[rarity] or 0) + 1
		end
		perRarity.Secret = 1
		local problem = waitFor(function()
			return dialogProblem(panelRows(panel), wantOdds(view, tier), perRarity)
		end)
		check(res, "sidekick_odds_dialog_per_rarity" .. tag, problem or "right", "right")
		check(res, "sidekick_odds_dialog_per_sidekick" .. tag, unitsProblem(panel, view, tier) or "right", "right")
		local text = panelText(panel)
		check(
			res,
			"sidekick_odds_no_luck_note" .. tag,
			string.find(text, "Luck and potions never change Sidekick odds.", 1, true) ~= nil,
			true
		)
		-- The live Secret is never named (its unit reads "???", owner 2026-11-05) and the boss drops are not on the banner.
		for _, rows in { secretRows(), Config.BossDrops } do
			for _, row in rows do
				check(res, "sidekick_odds_hides_" .. row.Id .. tag, string.find(text, row.Name, 1, true) ~= nil, false)
			end
		end
		local says = string.find(string.lower(text), "guaranteed", 1, true) ~= nil
		check(res, "sidekick_odds_guarantee_note" .. tag, says, tier ~= nil)
		if tier then
			check(
				res,
				"sidekick_odds_guarantee_tier" .. tag,
				string.find(text, tier .. " guaranteed", 1, true) ~= nil,
				true
			)
		end
	end

	-- A pity card follows its count: "%d / %d" and the track filled count / limit.
	local function pityProblem(canvas, index, count, limit)
		local want = ("%d / %d"):format(count, limit)
		local got = labelText(canvas, "PityCount" .. index)
		if got ~= want then
			return "PityCount" .. index .. " " .. got .. " want " .. want
		end
		local card = canvas:FindFirstChild("PityCard" .. index)
		local fill = card and card:FindFirstChild("Track") and card.Track:FindFirstChild("Progress")
		if not fill or math.abs(fill.Size.X.Scale - math.clamp(count / limit, 0, 1)) > 1e-3 then
			return "PityCard" .. index .. " track not at " .. count .. "/" .. limit
		end
		return nil
	end
	-- Fixture counts drive the pity cards (design doc 4.36). The guaranteed odds are judged after a real press of the odds
	-- button on a due fixture (after.sidekicks_details_guaranteed): the dialog is built on its press.
	local function checkGuarantee(res, canvas)
		local request = ReplicatedStorage:FindFirstChild("UiTestSetupRequest")
		check(res, "sidekick_guarantee_parts", request ~= nil, true)
		check(res, "sidekick_legendary_pity_label", string.lower(labelText(canvas, "Pity1")), "legendary pity")
		check(res, "sidekick_mythic_pity_label", string.lower(labelText(canvas, "Pity2")), "mythic pity")
		if not request then
			return
		end
		local M, L = Config.PityCount, Config.LegendaryPityCount
		for _, step in
			{
				{ "none", 0, 0 },
				{ "one_short", M - 2, L - 2 },
				{ "mythic", M - 1, 0 },
				{ "legendary", 0, L - 1 },
				{ "legendary_held_over", 0, L }, -- a Mythic won the tie: the count stays over
				{ "back_to_none", 0, 0 },
			}
		do
			local tag, mythic, legendary = step[1], step[2], step[3]
			request:InvokeServer(("sidekick_ui_pity:%d:%d"):format(mythic, legendary))
			local bars = waitFor(function()
				return pityProblem(canvas, 2, mythic, M) or pityProblem(canvas, 1, legendary, L)
			end)
			check(res, "sidekick_pity_cards_" .. tag, bars or "follow", "follow")
		end
	end

	-- Pity odds on every surface (docs/GAME_DESIGN_REQUIREMENTS.md 6, owner 2026-11-30, "Both show pity odds";
	-- SIDEKICK_SPEC "Shown pity odds"): while a tier is due the summon page's rates, Details and the Featured Banner all read
	-- the odds the next summon rolls at: SidekickConfig.ShownOdds over the live banner (the published Odds, the Secret
	-- included), the function the server's pity roll matches (Server/ServerTest/SidekickPityTests sidekick_pity_odds), in
	-- OddsFormat's shares. Returns { Ids = id -> text, Sums = rarity -> text, Tier = DueTier's } or nil, reason.
	local function pityOddsTexts(view, mythic, legendary)
		if not view then
			return nil, "rotation not readable"
		elseif type(Config.ShownOdds) ~= "function" then
			return nil, "SidekickConfig.ShownOdds missing"
		end
		local rows, ids = {}, table.clone(view.Ids)
		table.insert(ids, view.SecretId)
		for _, id in ids do
			local row = Config.Get(id)
			if row then
				local onBanner = table.clone(row)
				onBanner.Odds = (view.Odds or {})[id] or 0
				table.insert(rows, onBanner)
			end
		end
		local ok, shown = pcall(Config.ShownOdds, rows, mythic, legendary)
		if not (ok and type(shown) == "table") then
			return nil, "SidekickConfig.ShownOdds failed: " .. tostring(shown)
		end
		local shares, sums = OddsFormat.Shares(shown), {}
		local out = { Ids = {}, Sums = {}, Tier = Config.DueTier(mythic, legendary, rows) }
		for _, row in rows do
			out.Ids[row.Id] = OddsFormat.Text(shares[row.Id])
			sums[row.Rarity] = (sums[row.Rarity] or 0) + (shares[row.Id] or 0)
		end
		for rarity, count in sums do
			out.Sums[rarity] = OddsFormat.Text(count)
		end
		return out
	end
	local function pityCounts()
		return h.player:GetAttribute("SidekickPity") or 0, h.player:GetAttribute("SidekickLegendaryPity") or 0
	end
	local function onBanner(view, rarity)
		for _, id in view and view.Ids or {} do
			if Config.Get(id).Rarity == rarity then
				return true
			end
		end
		return false
	end
	-- The banner id whose Sidekick is named `name`, or nil.
	local function idNamed(want, name)
		for id in want.Ids do
			if Config.Get(id).Name == name then
				return id
			end
		end
		return nil
	end
	-- The page's shown rates: rarity -> Canvas/Rates/<rarity>/Value text, then FeatName and the percent in FeatRate.
	local function pageRates(canvas)
		local out = {}
		local rates = canvas and canvas:FindFirstChild("Rates")
		for _, row in rates and rates:GetChildren() or {} do
			local value = row:FindFirstChild("Value")
			if row:IsA("Frame") and value and row.Visible and value.Text ~= "" then
				out[row.Name] = value.Text
			end
		end
		local featName = canvas and canvas:FindFirstChild("FeatName")
		local featRate = canvas and canvas:FindFirstChild("FeatRate")
		return out, featName and featName.Text, featRate and string.match(featRate.Text, ",%s*(.-)$")
	end
	-- nil when the page reads `want` (pityOddsTexts): each rarity row its sum, and the featured Sidekick its own rate.
	local function pageProblem(canvas, want)
		local rates, featName, featPercent = pageRates(canvas)
		for rarity, text in want.Sums do
			if rates[rarity] ~= text then
				return ("page %s %s, want %s"):format(rarity, tostring(rates[rarity]), text)
			end
		end
		local featured = idNamed(want, featName)
		if not featured then
			return "page featured " .. tostring(featName) .. " is not on the banner"
		elseif featPercent ~= want.Ids[featured] then
			return ("page featured %s %s, want %s"):format(featured, tostring(featPercent), want.Ids[featured])
		end
		return nil
	end
	-- nil when Details reads `want`: every rarity total and every unit (by SidekickId), each listed.
	local function detailsProblem(panel, want)
		local totals, units = 0, 0
		for _, row in panelRows(panel) do
			totals += 1
			if want.Sums[row.name] ~= row.value then
				return ("Details %s %s, want %s"):format(row.name, row.value, tostring(want.Sums[row.name]))
			end
		end
		for _, u in panelRows(panel, true) do
			units += 1
			if want.Ids[u.id] ~= u.value then
				return ("Details %s %s, want %s"):format(tostring(u.id), u.value, tostring(want.Ids[u.id]))
			end
		end
		local wantTotals, wantUnits = 0, 0
		for _ in want.Sums do
			wantTotals += 1
		end
		for _ in want.Ids do
			wantUnits += 1
		end
		if totals ~= wantTotals or units ~= wantUnits then
			return ("Details lists %d totals and %d units, want %d and %d"):format(totals, units, wantTotals, wantUnits)
		end
		return nil
	end
	-- nil when the page reads what Details reads for the same outcomes: each shown rarity row its Details total, and
	-- FeatRate the Details unit of the featured Sidekick.
	local function pageVsDetailsProblem(canvas, panel)
		local rates, featName, featPercent = pageRates(canvas)
		local totals, unitOf = {}, nil
		for _, row in panelRows(panel) do
			totals[row.name] = row.value
		end
		for rarity, text in rates do
			if totals[rarity] ~= text then
				return ("%s: page %s, Details %s"):format(rarity, text, tostring(totals[rarity]))
			end
		end
		for _, u in panelRows(panel, true) do
			if u.name == featName then
				unitOf = u.value
			end
		end
		if featPercent == nil or featPercent ~= unitOf then
			return ("featured %s: page %s, Details %s"):format(
				tostring(featName),
				tostring(featPercent),
				tostring(unitOf)
			)
		end
		return nil
	end
	-- nil when the Featured Banner reads `want`: the banner's non-Common, non-Secret Sidekicks (up to five), each once at
	-- its own ShownOdds text, so a unit reads what Details shows for it.
	local function featuredProblem(panel, want)
		local expected, listed = 0, {}
		for id in want.Ids do
			local rarity = Config.Get(id).Rarity
			expected += (rarity ~= "Common" and rarity ~= "Secret") and 1 or 0
		end
		for _, row in panelRows(panel) do
			local id = idNamed(want, row.name)
			if not id then
				return "Featured Banner " .. row.name .. " is not on the banner"
			elseif listed[id] then
				return "Featured Banner lists " .. id .. " twice"
			elseif want.Ids[id] ~= row.value then
				return ("Featured Banner %s %s, want %s"):format(id, row.value, want.Ids[id])
			end
			listed[id] = true
		end
		local count = 0
		for _ in listed do
			count += 1
		end
		if count ~= math.min(5, expected) then
			return ("Featured Banner lists %d, want %d"):format(count, math.min(5, expected))
		end
		return nil
	end
	-- Asks the server for these counts (sidekick_ui_pity, through the service) and waits until they replicate. nil when held.
	local function setPity(request, mythic, legendary)
		request:InvokeServer(("sidekick_ui_pity:%d:%d"):format(mythic, legendary))
		return waitFor(function()
			local m, l = pityCounts()
			return not (m == mythic and l == legendary) and ("counts %d:%d, want %d:%d"):format(m, l, mythic, legendary)
				or nil
		end)
	end
	-- Waits until the page reads ShownOdds at these counts over the live banner. nil when it does.
	local function pageReads(canvas, mythic, legendary)
		return waitFor(function()
			local want, why = pityOddsTexts(public(), mythic, legendary)
			return want and pageProblem(canvas, want) or why
		end)
	end
	-- The page alone, in ui_sidekicks: each due tier through sidekick_ui_pity, then the counts it found put back.
	local function checkPagePityOdds(res, canvas)
		local request, view = ReplicatedStorage:FindFirstChild("UiTestSetupRequest"), public()
		check(res, "sidekick_page_pity_odds_parts", request ~= nil and view ~= nil, true)
		if not (request and view) then
			return
		end
		local M, L = Config.PityCount, Config.LegendaryPityCount
		local m0, l0 = pityCounts()
		local cases = {
			{ "legendary", 0, L - 1, "Legendary" },
			{ "legendary_held_over", 0, L, "Legendary" },
			{ "none", 0, 0, nil },
		}
		if onBanner(view, "Mythic") then
			table.insert(cases, 2, { "mythic", M - 1, 0, "Mythic" })
			table.insert(cases, 3, { "both", M - 1, L - 1, "Mythic" })
		end
		for _, case in cases do
			local tag, mythic, legendary, tier = case[1], case[2], case[3], case[4]
			local held = setPity(request, mythic, legendary)
			check(res, "sidekick_page_pity_odds_counts_" .. tag, held or "held", "held")
			local want = pityOddsTexts(public(), mythic, legendary)
			check(res, "sidekick_page_pity_odds_tier_" .. tag, tostring(want and want.Tier), tostring(tier))
			check(res, "sidekick_page_pity_odds_" .. tag, pageReads(canvas, mythic, legendary) or "right", "right")
		end
		-- Put back what the fixture had, and the page follows.
		check(res, "sidekick_page_pity_odds_counts_restored", setPity(request, m0, l0) or "restored", "restored")
		check(res, "sidekick_page_pity_odds_after_restore", pageReads(canvas, m0, l0) or "right", "right")
	end
	-- After a pity click: the counts go back to what its fixture found (UiTestPityBefore), and the page follows.
	local function restorePity(res, tag, canvas)
		local request = ReplicatedStorage:FindFirstChild("UiTestSetupRequest")
		local m, l = string.match(tostring(h.player:GetAttribute("UiTestPityBefore")), "^(%d+):(%d+)$")
		check(res, "sidekick_pity_odds_before_noted" .. tag, m ~= nil and request ~= nil, true)
		if not (m and request) then
			return
		end
		m, l = tonumber(m), tonumber(l)
		check(res, "sidekick_pity_odds_counts_restored" .. tag, setPity(request, m, l) or "restored", "restored")
		check(res, "sidekick_pity_odds_page_after_restore" .. tag, pageReads(canvas, m, l) or "right", "right")
	end
	-- After a press of Details (surface "details") or the Featured tile ("featured") on a due fixture.
	local function checkPitySurfaces(res, surface, tier)
		local tag = "_" .. surface .. "_" .. string.lower(tier) .. "_due"
		local canvas, overlay, view = h.find(CANVAS), h.find(PANELS), public()
		local panel = overlay and overlay:FindFirstChild(surface == "details" and "ShowChances" or "FeaturedBanner")
		check(res, "sidekick_pity_odds_opened" .. tag, panel ~= nil and overlay ~= nil and h.visible(overlay), true)
		check(res, "sidekick_pity_odds_rotation_readable" .. tag, view ~= nil, true)
		if tier == "Mythic" and view and not onBanner(view, "Mythic") then
			check(res, "sidekick_pity_odds_no_mythic_on_banner" .. tag, true, true) -- nothing to show due
		elseif canvas and panel and view then
			local mythic, legendary = pityCounts()
			local want, why = pityOddsTexts(view, mythic, legendary)
			check(res, "sidekick_pity_odds_fixture_tier" .. tag, want and tostring(want.Tier) or why, tier)
			-- (b) the page and the opened surface each read the server's pity odds
			check(res, "sidekick_pity_odds_page" .. tag, pageReads(canvas, mythic, legendary) or "right", "right")
			local problem = want
					and waitFor(function()
						if surface == "details" then
							return detailsProblem(panel, want)
						end
						return featuredProblem(panel, want)
					end)
				or why
			check(res, "sidekick_pity_odds_" .. surface .. tag, problem or "right", "right")
			if surface == "details" then
				-- (a) the page's texts are Details' texts for the same outcomes
				check(
					res,
					"sidekick_pity_odds_page_is_details" .. tag,
					pageVsDetailsProblem(canvas, panel) or "same",
					"same"
				)
			end
		end
		-- (c) the counts the fixture found come back
		restorePity(res, tag, canvas)
	end

	-- Off until turned on (SIDEKICK_SPEC "Summon page"): the fixture is a fresh save, and a toggle reaches the server both ways.
	-- The Auto-Sell dialog itself is judged after its real press (after.sidekicks_autosell_open).
	local function checkAutoSell(res, canvas)
		local button = canvas:FindFirstChild("AutoSell")
		check(res, "sidekick_autosell_button_shown", button ~= nil and h.visible(button), true)
		local rarities = {}
		for _, row in Config.List do
			if not table.find(rarities, row.Rarity) then
				table.insert(rarities, row.Rarity)
				check(
					res,
					"sidekick_autosell_off_by_default_" .. row.Rarity,
					View.AutoSell(h.player)[row.Rarity] == true,
					false
				)
			end
		end
		local remote = ReplicatedStorage:WaitForChild("Remotes"):FindFirstChild("SidekickAutoSell")
		check(res, "sidekick_autosell_remote", remote ~= nil, true)
		if not remote then
			return
		end
		for _, word in { "On", "Off" } do
			-- The second toggle lands inside the server's remote cooldown ("Please wait"), so it asks until accepted.
			local refused = waitFor(function()
				local done, why = remote:InvokeServer(rarities[1], word == "On")
				return done ~= true and tostring(why) or nil
			end)
			check(res, "sidekick_autosell_accepted_" .. word, refused or "accepted", "accepted")
			local problem = waitFor(function()
				local on = View.AutoSell(h.player)[rarities[1]] == true
				return on ~= (word == "On") and "server still " .. (on and "On" or "Off") or nil
			end)
			check(res, "sidekick_autosell_server_" .. word, problem or word, word)
		end
	end

	local DESKTOP_PARTS = {
		"Balance",
		"Timer",
		"PityCard1",
		"PityCard2",
		"Chances",
		"Info",
		"Close",
		"AutoSell",
		"Once",
		"Many",
		"Auto",
		"Offer1",
		"Offer2",
		"More",
	}
	local function checkDesktopFit(res, canvas)
		local size = workspace.CurrentCamera.ViewportSize
		if size.Y <= PHONE_MAX_HEIGHT then
			return -- this scenario judges the fit at desktop only
		end
		local screen = { x = 0, y = 0, w = size.X, h = size.Y }
		local parts, outside, overlaps, covered = {}, {}, {}, {}
		for _, name in DESKTOP_PARTS do
			local part = canvas:FindFirstChild(name)
			check(res, "sidekick_part_present_" .. name, part ~= nil and h.visible(part), true)
			if part then
				table.insert(parts, part)
			end
		end
		for i, part in parts do
			local r = h.rect(part)
			if not within(screen, r) then
				table.insert(outside, part.Name)
			end
			for j = i + 1, #parts do
				if crossing(r, h.rect(parts[j])) then
					table.insert(overlaps, part.Name .. " x " .. parts[j].Name)
				end
			end
			local button = part:IsA("GuiButton") and part or part:FindFirstChildWhichIsA("GuiButton")
			if button then
				local b = h.rect(button)
				local top = h.topAt(b.x + b.w / 2, b.y + b.h / 2)
				if not (top and (top == button or button:IsAncestorOf(top))) then
					table.insert(covered, h.pathOf(button) .. " under " .. (top and h.pathOf(top) or "nothing"))
				end
			end
		end
		h.checkList(res, "sidekick_parts_on_screen_desktop", outside)
		h.checkList(res, "sidekick_parts_no_overlap_desktop", overlaps)
		h.checkList(res, "sidekick_buttons_topmost_desktop", covered)
		-- The featured names stay on screen and clear of each other (they follow their models).
		local names, crossed = {}, {}
		for i = 1, 3 do
			local label = canvas:FindFirstChild("Unit" .. i)
			if label then
				table.insert(names, label)
				check(res, "sidekick_featured_name_on_screen_" .. i, within(screen, h.rect(label)), true)
			end
		end
		for i, a in names do
			for j = i + 1, #names do
				if crossing(h.rect(a), h.rect(names[j])) then
					table.insert(crossed, a.Name .. " x " .. names[j].Name)
				end
			end
		end
		h.checkList(res, "sidekick_featured_names_no_overlap_desktop", crossed)
	end

	-- What the screen takes over while open, and must give back on close (SIDEKICK_SPEC "Summon presentation").
	local function worldState()
		local camera = workspace.CurrentCamera
		local character = h.player.Character
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		local state = {
			CameraType = camera.CameraType,
			FieldOfView = camera.FieldOfView,
			CameraSubject = camera.CameraSubject,
			WalkSpeed = hum and hum.WalkSpeed,
			JumpPower = hum and hum.JumpPower,
			Hud = h.find("RacerHud") and h.find("RacerHud").Enabled,
		}
		for _, key in LIGHTING_KEYS do
			state[key] = Lighting[key]
		end
		for _, effect in Lighting:GetChildren() do
			if effect:IsA("PostEffect") then
				state["Effect " .. effect.Name] = effect.Enabled
			end
		end
		return state
	end
	-- The world is out of sight while open (replaces the old page's blur, SIDEKICK_SPEC "Summon page": the galaxy stage is
	-- full screen, SIDEKICK_SPEC "Summon presentation").
	local function checkOpenStage(res)
		local problem = waitFor(function()
			local camera = workspace.CurrentCamera
			if not stage() then
				return "no " .. STAGE .. " in workspace"
			end
			if camera.CameraType ~= Enum.CameraType.Scriptable then
				return "camera " .. tostring(camera.CameraType)
			end
			local centre = stage():FindFirstChild("Units") and stage().Units:FindFirstChild("Unit2")
			if not (centre and centre:IsA("Model")) then
				return "no Units/Unit2"
			end
			local _, onScreen = camera:WorldToViewportPoint(centre:GetPivot().Position)
			return not onScreen and "camera not on the stage" or nil
		end)
		check(res, "sidekick_stage_shown_while_open", problem or "shown", "shown")
		check(res, "sidekick_lighting_marked_while_open", Lighting:GetAttribute("SummonPreviewActive"), true)
		local character = h.player.Character
		local hum = character and character:FindFirstChildOfClass("Humanoid")
		check(res, "sidekick_player_held_while_open", hum and hum.WalkSpeed, 0)
	end
	local function checkClosed(res, before)
		local now = worldState()
		local changed = {}
		for key, value in before do
			if now[key] ~= value then
				table.insert(changed, ("%s %s (was %s)"):format(key, tostring(now[key]), tostring(value)))
			end
		end
		h.checkList(res, "sidekick_close_restores_world", changed)
		check(res, "sidekick_close_removes_stage", stage(), nil)
		check(res, "sidekick_close_clears_lighting_mark", Lighting:GetAttribute("SummonPreviewActive"), nil)
	end

	local function checkIndex(res)
		local panel = h.find("RacerIndex/Panel")
		local tab = panel and panel:FindFirstChild("SidekicksTab", true)
		check(res, "sidekick_index_tab_present", tab ~= nil, true)
		check(res, "sidekick_index_tab_shown", tab ~= nil and h.visible(tab), true)
		if not panel then
			return
		end
		local lastOrder = -math.huge
		for _, id in allIds() do
			local tile = panel:FindFirstChild(id, true)
			check(res, "sidekick_index_lists_" .. id, tile ~= nil, true)
			if tile and tile:IsA("GuiObject") then
				check(res, "sidekick_index_order_" .. id, tile.LayoutOrder > lastOrder, true)
				lastOrder = tile.LayoutOrder
				local portrait = false
				for _, d in tile:GetDescendants() do
					portrait = portrait or (d:IsA("ImageLabel") and d.Image == Art[id].Portrait)
				end
				check(res, "sidekick_index_portrait_" .. id, portrait, true) -- SIDEKICK_SPEC: portraits in the index
			end
		end
	end

	-- 112999f: Back (gamepad B, Escape: PanelSwitch.Back) with a Summon panel open closes that panel only; the page
	-- (Canvas) stays. The real B press is an eye check.
	local function checkBackClosesSummonPanel(res, canvas)
		local PanelSwitch = require(Client:WaitForChild("PanelSwitch"))
		local overlay = canvas:FindFirstChild("SummonPanels")
		check(res, "sidekick_summon_panels_present", overlay ~= nil, true)
		if not overlay then
			return
		end
		overlay.Visible = true -- stands in for a panel the player opened (Info, Auto Sell, ...)
		PanelSwitch.Back("Sidekicks")
		task.wait(0.2)
		check(res, "sidekick_back_closes_summon_panel", overlay.Visible, false)
		check(res, "sidekick_back_keeps_canvas", h.visible(canvas), true)
		overlay.Visible = false
	end

	-- 112999f: an Auto summon's reveal (Reveal.Play's autoClose) closes itself a moment after its end (the Hint), with no
	-- click. Reduced effects start it at the end, so this takes about a second.
	local function checkAutoRevealCloses(res)
		local Reveal = require(Client:WaitForChild("SidekickReveal"))
		local savedReduced = h.player:GetAttribute("ReduceEffects")
		h.player:SetAttribute("ReduceEffects", true)
		local closedAt = nil
		local played = pcall(Reveal.Play, { { Id = Config.List[1].Id, Sold = false } }, function()
			closedAt = os.clock()
		end, nil, true)
		check(res, "sidekick_auto_reveal_plays", played, true)
		local hintAt = nil
		local deadline = os.clock() + BIG_REVEAL_WAIT
		while played and not hintAt and not closedAt and os.clock() < deadline do
			local gui = h.player.PlayerGui:FindFirstChild(REVEAL)
			if gui and gui:FindFirstChild("Hint") then
				hintAt = os.clock()
			end
			task.wait(0.05)
		end
		check(res, "sidekick_auto_reveal_hint_shown", hintAt ~= nil or closedAt ~= nil, true)
		deadline = os.clock() + WAIT
		while played and not closedAt and os.clock() < deadline do
			task.wait(0.05)
		end
		local gone = h.player.PlayerGui:FindFirstChild(REVEAL) == nil
		check(res, "sidekick_auto_reveal_closes_itself", closedAt ~= nil and gone, true)
		local inTime = closedAt ~= nil and (closedAt - (hintAt or closedAt)) <= WAIT
		check(res, "sidekick_auto_reveal_closes_within_5s_of_hint", inTime, true)
		h.player:SetAttribute("ReduceEffects", savedReduced)
	end

	-- Overlapping camera holds: another hold (the exhaustion view, the top-down view) has the camera Scriptable when the
	-- page opens and lets go while it is open. Closing must leave the free Custom camera, not the Scriptable it found.
	local function checkOverlappingHoldCloses(res, canvas)
		local camera = workspace.CurrentCamera
		local saved = camera.CameraType
		camera.CameraType = Enum.CameraType.Scriptable -- stands in for the other hold
		local restore = h.setPanels({ CANVAS })
		check(res, "sidekick_overlap_open", h.visible(canvas), true)
		camera.CameraType = Enum.CameraType.Custom -- the other hold lets go (BossWaitCamera, top-down: Custom)
		task.wait(0.2)
		check(res, "sidekick_overlap_held_while_open", camera.CameraType, Enum.CameraType.Scriptable)
		restore()
		local stuck = waitFor(function()
			return camera.CameraType ~= Enum.CameraType.Custom and tostring(camera.CameraType) or nil
		end)
		check(res, "sidekick_overlap_close_custom", stuck or "Custom", "Custom")
		camera.CameraType = saved
	end

	function scenarios.ui_sidekicks(res)
		h.waitGuis()
		check(res, "sidekick_rotation_not_on_client", ReplicatedStorage:FindFirstChild("SidekickRotation", true), nil)
		checkModelsFolder(res)
		-- The HUD's Gems row moved under Money (design doc 4.40, owner 2026-11-10; Client/RollToast/RacerUiController).
		checkGemIcon(res, "sidekick_hud_gem_icon", h.find("RacerHud/Money/Gems/GemIcon"), Icons.Gem.Image)
		local canvas = h.find(CANVAS)
		check(res, "sidekick_panel_present", canvas ~= nil, true)
		if not canvas then
			return
		end
		check(res, "sidekick_stage_absent_while_closed", stage(), nil)
		local before = worldState()
		local restore = h.setPanels({ CANVAS })
		check(res, "sidekick_panel_opens", h.visible(canvas), true)
		checkOpenStage(res)
		checkGemsAndCosts(res, canvas)
		checkFeatured(res, canvas)
		checkNoPortraits(res, canvas)
		checkTimer(res, canvas)
		checkDetails(res, canvas)
		checkAutoSell(res, canvas)
		checkMoreGems(res, canvas)
		checkDesktopFit(res, canvas)
		checkSlotChange(res, canvas)
		checkPagePityOdds(res, canvas)
		checkGuarantee(res, canvas)
		checkBackClosesSummonPanel(res, canvas)
		restore()
		checkClosed(res, before)
		checkOverlappingHoldCloses(res, canvas)
		checkAutoRevealCloses(res)
		restore = h.setPanels({ "RacerIndex/Panel" })
		checkIndex(res)
		restore()
	end

	-- After the Backpack's real Sidekicks tab click: each Bag entry's tile shows that Sidekick's portrait.
	function after.sidekicks_bag_art(res)
		local bag = View.Bag(h.player)
		check(res, "sidekick_bag_fixture_filled", #bag, #Config.List + #Config.BossDrops)
		local items = h.find("RacerBackpack/Panel/Items")
		for _, item in bag do
			local got = nil
			waitFor(function()
				local tile = items and items:FindFirstChild(item.Entry)
				local art = tile and tile:FindFirstChild("Art")
				got = art and art:IsA("ImageLabel") and art.Image or "no ImageLabel Art"
				return got ~= Art[item.Id].Portrait and got or nil
			end)
			check(res, "sidekick_bag_art_" .. item.Id, got, Art[item.Id].Portrait)
		end
		-- Owner 2026-11-05: tiles open Client/ItemMenu (the sidekicks_menu_* clicks, UiRelics); the Bag's action row is gone.
		check(res, "sidekick_actions_row_gone", h.find("RacerBackpack/Panel/SidekickActions"), nil)
	end

	-- After a real press of the odds button (Canvas/Chances) or the featured banner (Canvas/Banner1), before any summon: the
	-- dialog lists every outcome with its percent, and no summon can be pressed through it.
	function after.sidekicks_details_open(res)
		checkDialogOdds(res, "", nil)
		-- U23 (docs/GAME_DESIGN_REQUIREMENTS.md 6 "Odds format", owner 2026-11-30, approved as recommended): "the odds of
		-- an outcome are written as a percentage wherever they are listed (Details, the summon page's rates, the Featured
		-- Banner), through one shared formatter at Details' precision, so one outcome reads the same text on every
		-- surface". The page's Canvas/Rates/<Rarity>/Value against Details' row of that rarity, and the page's FeatRate
		-- ("<Rarity>, <percent>") against Details' unit row of the featured Sidekick (by its FeatName).
		do
			local overlay, canvas = h.find(PANELS), h.find(CANVAS)
			local panel = overlay and overlay:FindFirstChild("ShowChances")
			local details = {}
			for _, row in panelRows(panel) do
				details[row.name] = row.value
			end
			local differ = {}
			local rates = canvas and canvas:FindFirstChild("Rates")
			for _, row in rates and rates:GetChildren() or {} do
				local value = row:FindFirstChild("Value")
				if row:IsA("Frame") and value and row.Visible and value.Text ~= "" then
					if details[row.Name] ~= value.Text then
						table.insert(
							differ,
							("%s: page %s, Details %s"):format(row.Name, value.Text, tostring(details[row.Name]))
						)
					end
				end
			end
			check(res, "sidekick_odds_one_format_rates", #differ == 0 and "same" or table.concat(differ, "; "), "same")
			local featName = canvas and canvas:FindFirstChild("FeatName")
			local featRate = canvas and canvas:FindFirstChild("FeatRate")
			local pagePercent = featRate and string.match(featRate.Text, ",%s*(.-)$")
			local unitPercent = nil
			for _, row in panelRows(panel, true) do
				if featName and row.name == featName.Text then
					unitPercent = row.value
				end
			end
			local same = pagePercent ~= nil and pagePercent == unitPercent
			check(
				res,
				"sidekick_odds_one_format_featured",
				same and "same" or ("page %s, Details %s"):format(tostring(pagePercent), tostring(unitPercent)),
				"same"
			)
		end
		local overlay, once = h.find(PANELS), h.find(CANVAS .. "/Once")
		local r = once and h.rect(once)
		local top = r and h.topAt(r.x + r.w / 2, r.y + r.h / 2)
		check(
			res,
			"sidekick_page_steps_aside_for_details",
			top ~= nil and overlay ~= nil and (top == overlay or top:IsDescendantOf(overlay)),
			true
		)
	end
	-- After a real press of the Featured tile (Canvas/Banner1): Featured Banner (SIDEKICK_SPEC "Panels", 91113d3): the
	-- rotation's top five non-Common, non-Secret units, rarest first, each with its name and its own rate.
	function after.sidekicks_featured_open(res)
		local overlay, view = h.find(PANELS), public()
		local panel = overlay and overlay:FindFirstChild("FeaturedBanner")
		check(res, "sidekick_featured_opened", panel ~= nil and h.visible(overlay), true)
		check(res, "sidekick_featured_rotation_readable", view ~= nil, true)
		if not (panel and view) then
			return
		end
		local rank = { Mythic = 5, Legendary = 4, Epic = 3, Rare = 2, Common = 1 }
		local list = {}
		for _, id in view.Ids do
			local row = Config.Get(id)
			if row.Rarity ~= "Common" and row.Rarity ~= "Secret" then
				table.insert(list, { row = row, odds = (view.Odds or {})[id] or 0 })
			end
		end
		table.sort(list, function(x, y)
			if x.row.Rarity ~= y.row.Rarity then
				return (rank[x.row.Rarity] or 0) > (rank[y.row.Rarity] or 0)
			end
			return x.odds < y.odds
		end)
		-- Units of one rarity with the same rate may come in either order (the panel's sort has no tie-break): each row is
		-- judged by its rarity and rate against the expected row at its place, and names a unit of the rotation.
		local want, got = {}, {}
		for i = 1, math.min(5, #list) do
			table.insert(want, list[i].row.Rarity .. " " .. list[i].odds)
		end
		local problem = nil
		for i, row in panelRows(panel) do
			local unit = nil
			for _, item in list do
				if item.row.Name == row.name then
					unit = item
				end
			end
			table.insert(got, unit and (unit.row.Rarity .. " " .. unit.odds) or (row.name .. " not featured"))
			local shown = tonumber(string.match(row.value, "^([%d%.]+)%%$"))
			local slack = string.match(row.value, "%.%d%d%d%d%%") and 0.00006 or 0.0051
			if not (shown and unit and list[i] and math.abs(shown - list[i].odds) <= slack) then
				problem = problem or (row.name .. " shows " .. row.value)
			end
		end
		check(res, "sidekick_featured_units", table.concat(got, ", "), table.concat(want, ", "))
		check(res, "sidekick_featured_rates", problem or "right", "right")
	end
	-- The same press with the Mythic due (fixture sidekick_pity_due): the updated odds (section 6).
	function after.sidekicks_details_guaranteed(res)
		check(res, "sidekick_pity_due_fixture", h.player:GetAttribute("SidekickPity"), Config.PityCount - 1)
		checkDialogOdds(res, "_due", "Mythic")
	end
	-- The same press with the Legendary due (fixture sidekick_legendary_due): Details reads the Legendary guaranteed.
	function after.sidekicks_details_guaranteed_legendary(res)
		check(
			res,
			"sidekick_legendary_due_fixture",
			h.player:GetAttribute("SidekickLegendaryPity"),
			Config.LegendaryPityCount - 1
		)
		check(res, "sidekick_legendary_due_fixture_mythic", h.player:GetAttribute("SidekickPity"), 0)
		checkDialogOdds(res, "_due_legendary", "Legendary")
	end
	-- Pity odds on every surface (design doc 6, owner 2026-11-30): the page, Details and the Featured Banner on a due tier.
	function after.sidekicks_pity_odds_details_mythic(res)
		checkPitySurfaces(res, "details", "Mythic")
	end
	function after.sidekicks_pity_odds_details_legendary(res)
		checkPitySurfaces(res, "details", "Legendary")
	end
	function after.sidekicks_pity_odds_featured_mythic(res)
		checkPitySurfaces(res, "featured", "Mythic")
	end
	function after.sidekicks_pity_odds_featured_legendary(res)
		checkPitySurfaces(res, "featured", "Legendary")
	end

	-- The reference-sheet panel open over the page (91113d3, Client/SummonPanels): Canvas/SummonPanels with one panel,
	-- named after it (AutoSell, More, SummonInfo, ...).
	local function summonPanel(res, name)
		local overlay = h.find(PANELS)
		check(res, "sidekick_panel_overlay_shown", overlay ~= nil and h.visible(overlay), true)
		local panel = overlay and overlay:FindFirstChild(name)
		check(res, "sidekick_panel_" .. name .. "_shown", panel ~= nil and h.visible(panel), true)
		return panel
	end

	-- After a real press of More: the compact More menu (SIDEKICK_SPEC "Panels": Banner Details, Pity, History, Settings,
	-- Gem Packs, Help), in that order, each a button.
	function after.sidekicks_more_gems(res)
		local panel = summonPanel(res, "More")
		local names = {}
		local body = panel and panel:FindFirstChild("Body")
		for _, b in body and body:GetChildren() or {} do
			if b:IsA("GuiButton") then
				table.insert(names, b)
			end
		end
		table.sort(names, function(x, y)
			return x.LayoutOrder < y.LayoutOrder
		end)
		local labels = {}
		for _, b in names do
			local label = b:FindFirstChild("Label")
			table.insert(labels, label and label.Text or b.Name)
		end
		check(
			res,
			"sidekick_more_menu_items",
			table.concat(labels, ", "),
			"Banner Details, Pity, History, Settings, Gem Packs, Help"
		)
	end

	-- After a real press of Auto Sell: Keep / Sell per rarity (SIDEKICK_SPEC "Panels"), Keep chosen for each on the
	-- fresh fixture (auto-sell off), Cancel and Save below.
	function after.sidekicks_autosell_open(res)
		local panel = summonPanel(res, "AutoSell")
		local body = panel and panel:FindFirstChild("Body")
		local seen = {}
		for _, row in Config.List do
			-- The reference sheet's panel 5 lists Mythic to Common (SummonPanels RARITIES, 91113d3): no Secret line.
			if not seen[row.Rarity] and row.Rarity ~= "Secret" then
				seen[row.Rarity] = true
				local line = nil
				for _, r in body and body:GetChildren() or {} do
					local name = r:FindFirstChild("Name")
					if r:FindFirstChild("Keep") and name and name.Text == row.Rarity then
						line = r
					end
				end
				check(res, "sidekick_autosell_line_" .. row.Rarity, line ~= nil, true)
				check(
					res,
					"sidekick_autosell_keep_" .. row.Rarity,
					line ~= nil
						and line.Keep:GetAttribute("Selected") == true
						and line.Sell:GetAttribute("Selected") == false,
					true
				)
			end
		end
		local footer = panel and panel:FindFirstChild("Buttons")
		check(
			res,
			"sidekick_autosell_cancel_save",
			footer ~= nil and footer:FindFirstChild("Cancel") ~= nil and footer:FindFirstChild("Save") ~= nil,
			true
		)
	end

	-- After the panel's red X (Header/Close): the panel is gone and the page stays.
	function after.sidekicks_panel_closed(res)
		local overlay = h.find(PANELS)
		check(res, "sidekick_panel_closed", overlay ~= nil and overlay.Visible, false)
	end

	local function revealPart(name)
		return h.find(REVEAL .. "/" .. name)
	end
	local function revealEnded(res, wait)
		local deadline = os.clock() + wait
		while not revealPart("Hint") and os.clock() < deadline do
			task.wait(0.1)
		end
		check(res, "sidekick_reveal_hint", labelText(h.find(REVEAL), "Hint"), "(Click anywhere to continue)")
		-- End: no buttons, a click anywhere continues (owner 2026-11-05). Tap is the one thing that takes it.
		local buttons = {}
		for _, d in h.player.PlayerGui:FindFirstChild(REVEAL) and h.player.PlayerGui[REVEAL]:GetDescendants() or {} do
			if d:IsA("GuiButton") and d.Name ~= "Tap" then
				table.insert(buttons, d.Name)
			end
		end
		h.checkList(res, "sidekick_reveal_no_buttons", buttons)
	end

	-- After a real Summon 1x (Canvas/Once) press: the reveal shows a model, its own name and rarity, never only a name tile.
	function after.sidekicks_reveal_models(res)
		local problem = waitFor(function()
			local layer = revealPart("Stage/Showcase")
			if not layer then
				return "reveal not shown"
			end
			return modelProblem(layer)
		end)
		check(res, "sidekick_reveal_model", problem or "shown", "shown")
		check(res, "sidekick_reveal_page_steps_aside", h.player.PlayerGui[GUI].Enabled, false)
		revealEnded(res, WAIT)
		local layer, rarity = revealPart("Stage/Showcase"), "no row of that name"
		for _, row in Config.List do
			if row.Name == labelText(layer, "Name") then
				rarity = row.Rarity
			end
		end
		check(res, "sidekick_reveal_rarity_matches", labelText(layer, "Rarity"), rarity)
	end

	-- After a real Summon 10x (Canvas/Many) press on scripted rolls (sidekick_big_reveal): each Mythic and Secret interrupts with
	-- its own showcase, which goes away again; every card ends face up with its own result.
	function after.sidekicks_reveal_big(res)
		local ids = string.split(h.player:GetAttribute("UiTestRevealIds") or "", ",")
		check(res, "sidekick_big_fixture_results", #ids, 10)
		if #ids ~= 10 then
			return
		end
		local wantSeen = {}
		for _, id in ids do
			local row = Config.Get(id)
			if not UiMotion.Reduced() and (row.Rarity == "Mythic" or row.Rarity == "Secret") then
				table.insert(wantSeen, row.Name .. " " .. row.Rarity)
			end
		end
		local seen, bare = {}, {}
		local last = nil
		local deadline = os.clock() + BIG_REVEAL_WAIT
		while not revealPart("Hint") and os.clock() < deadline do
			local layer = revealPart("Stage/Showcase")
			if
				layer
				and layer ~= last
				and labelText(layer, "Name") ~= "missing"
				and labelText(layer, "Rarity") ~= "missing"
			then
				last = layer
				table.insert(seen, labelText(layer, "Name") .. " " .. labelText(layer, "Rarity"))
				local problem = modelProblem(layer)
				if problem then
					table.insert(bare, labelText(layer, "Name") .. ": " .. problem)
				end
			end
			task.wait()
		end
		check(res, "sidekick_big_showcases", table.concat(seen, ", "), table.concat(wantSeen, ", "))
		h.checkList(res, "sidekick_big_showcase_models", bare)
		revealEnded(res, 0)
		check(res, "sidekick_big_showcases_cleaned_up", revealPart("Stage/Showcase") == nil, true)
		local mythicPity, legendaryPity = 0, 0
		for order, id in ids do
			local row = Config.Get(id)
			local holder = revealPart("Stage/Grid/Result" .. order .. "/Holder")
			check(res, "sidekick_big_card_name_" .. order, labelText(holder, "Name"), row.Name)
			check(res, "sidekick_big_card_rarity_" .. order, labelText(holder, "Rarity"), row.Rarity)
			check(
				res,
				"sidekick_big_card_turned_" .. order,
				holder ~= nil and holder:FindFirstChild("Mark") == nil,
				true
			)
			check(res, "sidekick_big_card_model_" .. order, modelProblem(holder) or "shown", "shown")
			mythicPity = row.Rarity == "Mythic" and 0 or mythicPity + 1
			legendaryPity = row.Rarity == "Legendary" and 0 or legendaryPity + 1
		end
		check(res, "sidekick_big_page_steps_aside", h.player.PlayerGui[GUI].Enabled, false)
		-- A Mythic resets only its own count; a Secret resets nothing (design doc 4.36).
		check(res, "sidekick_big_mythic_pity", h.player:GetAttribute("SidekickPity"), mythicPity)
		check(res, "sidekick_big_legendary_pity", h.player:GetAttribute("SidekickLegendaryPity"), legendaryPity)
		check(res, "sidekick_big_all_kept", #View.Bag(h.player), #Config.List + #Config.BossDrops + #ids)
	end

	-- After the press that ends a reveal: gone, with the screen back as it stood (its stage with it).
	function after.sidekicks_reveal_closed(res)
		local gui = h.player.PlayerGui
		check(res, "sidekick_reveal_gone", gui:FindFirstChild(REVEAL) == nil, true)
		check(res, "sidekick_page_back", gui[GUI].Enabled, true)
		local canvas = h.find(CANVAS)
		local back = waitFor(function()
			return not (canvas and canvas.Visible) and "screen not back" or nil
		end)
		check(res, "sidekick_screen_back", back or "back", "back")
		check(res, "sidekick_stage_follows_screen", stage() ~= nil, canvas ~= nil and canvas.Visible)
	end

	return { Scenarios = scenarios, After = after }
end

return Module
