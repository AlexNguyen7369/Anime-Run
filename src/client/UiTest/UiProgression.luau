--!nonstrict
-- Test-first progression UI contract. No gameplay calls; state comes from the server.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tree = require(Shared.UpgradeTree)
local Tracks = require(Shared.TrackRegistry)
local Format = require(Shared.HudFormat)
local WeatherConfig = require(Shared.WeatherConfig)
local Spec = require(script.Parent.UiSpec)
local Responsive = require(script.Parent.UiResponsive)
local Progression = {}

function Progression.Build(h)
	local scenarios = {}
	local function expect(res, name, actual, wanted)
		h.check(res, name, actual, wanted, actual == wanted)
	end
	local function state()
		local owned = {}
		local data = h.player:FindFirstChild("Upgrades")
		if data then
			for _, tile in data:GetChildren() do
				owned[tile.Name] = true
			end
		end
		local stats = h.player:FindFirstChild("leaderstats")
		return {
			Owned = owned,
			Money = stats and stats.Money.Value or 0,
			BestTrack = h.player:GetAttribute("BestTrack") or 0,
			TrackCount = #Tracks.Chain(),
		}
	end
	function scenarios.ui_upgrades(res)
		local canvas = h.find(Spec.Progression.Canvas)
		local world = h.find(Spec.Progression.TreeWorld)
		local truth = state()
		local count = h.player:GetAttribute("UpgradesBuyable")
		expect(res, "buyable_count_matches_tree", count, Tree.BuyableCount(truth))
		local badge = h.find("RacerProgression/UpgradeButton/Badge")
		h.check(res, "upgrade_badge_present", badge ~= nil, true, badge ~= nil)
		if badge then
			expect(res, "upgrade_badge_visible_with_buyable", badge.Visible, type(count) == "number" and count > 0)
			if type(count) == "number" and count > 0 then
				expect(res, "upgrade_badge_server_count", h.text(badge), tostring(count))
			end
		end
		for _, tile in Tree.Tiles() do
			local button = world and world:FindFirstChild(tile.Id)
			h.check(
				res,
				"tile_present_" .. tile.Id,
				button and button.ClassName or "missing",
				"GuiButton",
				button ~= nil and button:IsA("GuiButton")
			)
			if button and button:IsA("GuiButton") then
				local canBuy, reason = Tree.CanBuy(truth, tile.Id)
				expect(res, "tile_enabled_" .. tile.Id, button.Active, canBuy)
				expect(res, "tile_width_" .. tile.Id, button.Size.X.Offset, Spec.Progression.TileSize.X)
				expect(res, "tile_height_" .. tile.Id, button.Size.Y.Offset, Spec.Progression.TileSize.Y)
				local text = h.text(button)
				local wanted = reason == "owned" and "OWNED"
					or reason == "locked" and "?"
					or reason == "gated" and ("Reach Track " .. Tree.RequiredTrack(tile.Id, truth.TrackCount))
					or Format.MoneyText(Tree.Price(tile.Id))
				h.check(res, "tile_truth_" .. tile.Id, text, wanted, string.find(text, wanted, 1, true) ~= nil)
				-- UPGRADE_TREE_SPEC section 5: a buyable price is green if affordable, red if not
				local price = button:FindFirstChild("Price", true)
				if canBuy or reason == "money" then
					local c = price and price:IsA("TextLabel") and price.TextColor3
					local green = Spec.Progression.AffordableColour
					h.check(
						res,
						"tile_price_colour_" .. tile.Id,
						c and tostring(c) or "no Price label",
						canBuy and tostring(green) or "red (R > G and R > B)",
						c ~= nil
							and (
								canBuy
									and math.abs(c.R - green.R) + math.abs(c.G - green.G) + math.abs(c.B - green.B) <= 0.02
								or not canBuy and c.R > c.G and c.R > c.B
							)
					)
				end
				local angled = 0
				for _, part in button:GetDescendants() do
					if part:IsA("Frame") and part.BackgroundTransparency < 1 and math.abs(part.Rotation) % 90 > 1 then
						angled += 1
					end
				end
				h.check(res, "tile_hex_geometry_" .. tile.Id, angled, ">=2 slanted visible polygon parts", angled >= 2)
			end
		end
		local restore = h.setPanels({ "RacerUpgrades/Panel" })
		h.frames(2)
		-- UI audit A30, one way out: EXIT stays hidden with the tree open, X is drawn (click close_upgrades presses it).
		local exitButton = h.find("RacerUpgrades/ZoomTools/Exit")
		local exitShown = exitButton ~= nil and h.visible(exitButton)
		h.check(res, "upgrades_exit_hidden", exitShown, false, not exitShown)
		local closeButton = h.find("RacerUpgrades/Close/Face")
		local closeShown = closeButton ~= nil and h.visible(closeButton)
		h.check(res, "upgrades_close_shown", closeShown, true, closeShown)
		-- The hex tree pans by drag / wheel (UpgradeTreeView sets CanvasPosition itself; native scrolling is off), so
		-- the canvas must be a clipping ScrollingFrame whose canvas spans the whole zoomed TreeWorld (measured with
		-- the tree open): every tile can be panned into the window (tile_pan_reachable_* / tile_pan_hit_* prove it).
		local spans = canvas ~= nil
			and world ~= nil
			and canvas:IsA("ScrollingFrame")
			and canvas.ClipsDescendants
			and world.AbsoluteSize.X > 0
			and canvas.CanvasSize.X.Offset + Spec.Tolerance >= world.AbsoluteSize.X
			and canvas.CanvasSize.Y.Offset + Spec.Tolerance >= world.AbsoluteSize.Y
		h.check(
			res,
			"upgrade_canvas_scrolls",
			canvas
					and world
					and ("%s canvas %s world %s"):format(
						canvas.ClassName,
						tostring(canvas:IsA("ScrollingFrame") and canvas.CanvasSize or "-"),
						tostring(world.AbsoluteSize)
					)
				or "missing",
			"clipping ScrollingFrame, CanvasSize >= TreeWorld size",
			spans
		)
		if canvas and canvas:IsA("ScrollingFrame") then
			local original = canvas.CanvasPosition
			for _, tile in Tree.Tiles() do
				local b = world and world:FindFirstChild(tile.Id)
				if b and b:IsA("GuiButton") then
					-- Pan the tile to the middle of the window (clear of the chrome along the screen edges)
					local position = b.AbsolutePosition - canvas.AbsolutePosition + canvas.CanvasPosition
					local target = position + b.AbsoluteSize / 2 - canvas.AbsoluteSize / 2
					canvas.CanvasPosition = Vector2.new(math.max(0, target.X), math.max(0, target.Y))
					h.frames(2)
					local br, cr = h.rect(b), h.rect(canvas)
					h.check(
						res,
						"tile_pan_reachable_" .. tile.Id,
						{ br, cr },
						"whole tile inside scrolled window",
						h.contains(cr, br)
					)
					local top = h.top(h.centre(br))
					h.check(
						res,
						"tile_pan_hit_" .. tile.Id,
						top and top.Name or "nothing",
						tile.Id,
						top ~= nil and (top == b or b:IsAncestorOf(top))
					)
				end
			end
			canvas.CanvasPosition = original
		end
		restore()
		-- Owner 2026-10-13: the spawn-area upgrade pad is removed; the tree opens only from the HUD Upgrade button
		-- (clicks open_upgrades / close_upgrades). The Dojo plots and their UpgradePads are gone too (design doc 4.43).
		local worldPads = 0
		for _, pad in CollectionService:GetTagged("UpgradePad") do
			if pad:IsDescendantOf(workspace) then
				worldPads += 1
			end
		end
		expect(res, "upgrade_no_world_pad", worldPads, 0)
		local spawnArea = workspace:FindFirstChild("SpawnArea")
		local spawnPad = spawnArea and spawnArea:FindFirstChild("UpgradePad", true)
		expect(res, "upgrade_no_spawn_area_pad", spawnPad and spawnPad:GetFullName() or "none", "none")
	end
	-- Design doc 4.46 as amended 2026-12-08 ("neon dojo trim"), UPGRADE_TREE_SPEC section 5 "Colours": the tree is drawn in
	-- Shared/UpgradeTreeLook's ink and gold (UiTheme.Trim tokens), each tile in its state's colours; the layout is unchanged
	-- (tile size, the hex grid positions, the three slanted hex parts) and the tree still opens full screen.
	function scenarios.ui_upgrades_trim(res)
		local okLook, Look = pcall(require, Shared:FindFirstChild("UpgradeTreeLook"))
		h.check(res, "trim_look_module", okLook and type(Look) == "table", true, okLook and type(Look) == "table")
		if not (okLook and type(Look) == "table") then
			return
		end
		local function same(a, b)
			return typeof(a) == "Color3"
				and typeof(b) == "Color3"
				and math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 1 / 255
		end
		local function colourCheck(name, actual, wanted)
			h.check(res, name, actual and tostring(actual) or "missing", tostring(wanted), same(actual, wanted))
		end
		local world = h.find(Spec.Progression.TreeWorld)
		local panel = h.find("RacerUpgrades/Panel")
		colourCheck("trim_backdrop", panel and panel.BackgroundColor3, Look.Backdrop)
		-- BackgroundTransparency is stored as a float32 (0.38 reads back 0.379999995): compare to the token within 0.001
		local backdropT = panel and panel.BackgroundTransparency
		h.check(
			res,
			"trim_backdrop_transparency",
			backdropT,
			Look.BackdropTransparency,
			type(backdropT) == "number" and math.abs(backdropT - Look.BackdropTransparency) < 0.001
		)
		local title, balance = h.find("RacerUpgrades/TreeTitle"), h.find("RacerUpgrades/Balance")
		colourCheck("trim_title_plate", title and title.BackgroundColor3, Look.Plate)
		colourCheck("trim_balance_plate", balance and balance.BackgroundColor3, Look.Plate)
		local zoomIn = h.find("RacerUpgrades/ZoomTools/ZoomIn/Face")
		local gradient = zoomIn and zoomIn:FindFirstChildOfClass("UIGradient")
		local keys = gradient and gradient.Color.Keypoints or {}
		colourCheck("trim_zoom_in_top", keys[1] and keys[1].Value, Look.ZoomIn)
		colourCheck("trim_zoom_in_bottom", keys[#keys] and keys[#keys].Value, Look.ZoomIn)
		for _, name in { "ZoomIn", "ZoomOut" } do
			local shadow = h.find("RacerUpgrades/ZoomTools/" .. name .. "/Shadow")
			colourCheck("trim_" .. string.lower(name) .. "_shadow", shadow and shadow.BackgroundColor3, Look.ZoomShadow)
		end
		local truth = state()
		local seen = {}
		for _, tile in Tree.Tiles() do
			local button = world and world:FindFirstChild(tile.Id)
			if button and button:IsA("GuiButton") then
				local canBuy, reason = Tree.CanBuy(truth, tile.Id)
				local owned = reason == "owned"
				local want = Look.Tile(owned, canBuy, reason)
				local face = button:FindFirstChild("HexFace1")
				local edge = button:FindFirstChild("HexEdge1")
				local shadow = button:FindFirstChild("Shadow1")
				colourCheck("trim_face_" .. tile.Id, face and face.BackgroundColor3, want.Face)
				colourCheck("trim_edge_" .. tile.Id, edge and edge.BackgroundColor3, want.Edge)
				colourCheck("trim_shadow_" .. tile.Id, shadow and shadow.BackgroundColor3, Look.Shadow)
				-- layout unchanged: the hex grid (UpgradeTreeView STEP_X 122, STEP_Y 106 from the TreeWorld centre)
				local x = 900 + 122 * (tile.Q + tile.R / 2)
				local y = 900 + 106 * tile.R
				h.check(
					res,
					"trim_layout_" .. tile.Id,
					tostring(button.Position),
					("{0, %g}, {0, %g}"):format(x, y),
					math.abs(button.Position.X.Offset - x) < 0.5 and math.abs(button.Position.Y.Offset - y) < 0.5
				)
				local key = owned and "owned" or canBuy and "buyable" or reason
				seen[key] = { Face = face and face.BackgroundColor3, Edge = edge and edge.BackgroundColor3 }
			end
		end
		-- Each state on screen reads apart from the others by its face or edge (locked and short share both and differ by
		-- the "?" and the red price, as before the recolour).
		for _, pair in { { "owned", "buyable" }, { "owned", "money" }, { "buyable", "money" }, { "buyable", "locked" } } do
			local a, b = seen[pair[1]], seen[pair[2]]
			if a and b and a.Face and b.Face and a.Edge and b.Edge then
				local d = math.max(
					math.abs(a.Face.R - b.Face.R) + math.abs(a.Face.G - b.Face.G) + math.abs(a.Face.B - b.Face.B),
					math.abs(a.Edge.R - b.Edge.R) + math.abs(a.Edge.G - b.Edge.G) + math.abs(a.Edge.B - b.Edge.B)
				)
				h.check(res, "trim_distinct_" .. pair[1] .. "_" .. pair[2], d, ">= 0.25", d >= 0.25)
			end
		end
		-- Still full screen and still a hex grid of fixed tiles (the open motion and behaviour are ui_upgrades' and clicks')
		expect(res, "trim_panel_full_screen", panel and tostring(panel.Size), tostring(UDim2.fromScale(1, 1)))
	end
	-- The UI fix pass (owner 2026-12-08), the drawn half; the maths half is FixPassTests.fix_pass (offline).
	--   1 phone band (design doc 4.42 "Panel size", UI_SCROLL_SPEC "Phone band"): on a phone viewport the open Index
	--     reaches from the inset + 8 to the bottom - 8; the Index title's kanji starts after the title's text.
	--   2 owned Sidekick and Relic tiles in the Index take the paper card (ArtField) and their names read on it.
	--   3 no Gift pill on gamepass cards or Server Luck rows; every potion pack and the bundle keep theirs.
	--   4 Bosses and a PanelSwitch panel switch, never stack: each one opening closes the other.
	--   5 the Bosses cards: every pill inside its card and its text fits; reward counts fit.
	--   6 the Upgrades tree hides the Bosses / Team column (DD 4.33), so its zoom buttons cover nothing.
	function scenarios.ui_fix_pass(res)
		local client = script.Parent.Parent
		local PanelSwitch = require(client:WaitForChild("PanelSwitch"))
		local okBand, BandMath = pcall(require, Shared:FindFirstChild("PanelBandMath"))
		local gui = h.player:WaitForChild("PlayerGui")
		local function closeAll()
			for _, name in { "Index", "Shop", "Upgrades", "Backpack", "Market", "Quests", "Daily" } do
				PanelSwitch.Close(name)
			end
			h.frames(20)
		end
		local function luminance(c)
			local y = 0
			for channel, weight in { R = 0.2126, G = 0.7152, B = 0.0722 } do
				local x = c[channel]
				y += weight * (if x <= 0.04045 then x / 12.92 else ((x + 0.055) / 1.055) ^ 2.4)
			end
			return y
		end
		local function contrast(a, b)
			local x, y = luminance(a), luminance(b)
			return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05)
		end
		closeAll()

		-- 1. Phone band and the title's kanji
		h.check(res, "fix1_band_math_module", okBand, true, okBand == true)
		PanelSwitch.Toggle("Index")
		h.frames(30)
		local camera = workspace.CurrentCamera
		local viewport = camera and camera.ViewportSize or Vector2.zero
		local indexFace = h.find("RacerIndex/Panel")
		if okBand and BandMath.IsPhone(viewport.Y) and indexFace then
			local inset = game:GetService("GuiService"):GetGuiInset().Y
			local tall = indexFace.AbsoluteSize.Y -- the band is inset + 8 .. bottom - 8 in screen coordinates
			local want = viewport.Y - inset - 16 - 8 -- the top bar, both 8 px gaps and a rounding allowance
			h.check(res, "fix1_phone_index_tall", tall, ">= " .. want, tall >= want)
		end
		local header = gui:FindFirstChild("RacerIndex") and gui.RacerIndex:FindFirstChild("Kanji", true)
		local title = header and header.Parent and header.Parent:FindFirstChild("Title")
		if header and title and header.Visible then
			local titleEnd = title.AbsolutePosition.X + math.min(title.TextBounds.X, title.AbsoluteSize.X)
			h.check(
				res,
				"fix1_kanji_after_title",
				header.AbsolutePosition.X,
				">= " .. titleEnd,
				header.AbsolutePosition.X >= titleEnd - 1
			)
		end

		-- 2. Owned Sidekick and Relic tiles take the paper card and their names read on it
		local index = gui:FindFirstChild("RacerIndex")
		for _, pageName in { "SidekicksPage", "RelicsPage" } do
			local page = index and index:FindFirstChild(pageName, true)
			local tiles, styled, readable = 0, 0, 0
			for _, tile in page and page:GetChildren() or {} do
				if tile:IsA("GuiButton") and tile:FindFirstChild("CharacterName") then
					tiles += 1
					styled += tile:FindFirstChild("ArtField") and 1 or 0
					local name = tile.CharacterName
					-- the colour behind the name: the enabled fill gradient's bottom, else the flat background; a rarity Tint
					-- left on would multiply it, so count it as unreadable
					local fill = tile:FindFirstChild("DojoFill")
					local tint = tile:FindFirstChild("Tint")
					local bg = if fill and fill.Enabled
						then fill.Color.Keypoints[#fill.Color.Keypoints].Value
						else tile.BackgroundColor3
					if tint and tint:IsA("UIGradient") and tint.Enabled then
						bg = Color3.new(0, 0, 0)
					end
					readable += contrast(name.TextColor3, bg) >= 4.5 and 1 or 0
				end
			end
			h.check(res, "fix2_" .. pageName .. "_paper", styled, tiles, tiles > 0 and styled == tiles)
			h.check(res, "fix2_" .. pageName .. "_names_readable", readable, tiles, tiles > 0 and readable == tiles)
		end
		closeAll()

		-- 3. Gift pills only where gifting exists
		local shop = gui:FindFirstChild("ShopUi") or gui:FindFirstChild("Shop")
		local function giftsUnder(name)
			local holder = shop and shop:FindFirstChild(name, true)
			local n, cards = 0, 0
			for _, card in holder and holder:GetChildren() or {} do
				if card:IsA("GuiObject") then
					cards += 1
					n += card:FindFirstChild("Gift") and 1 or 0
				end
			end
			return n, cards
		end
		local passGifts, passCards = giftsUnder("Grid")
		h.check(res, "fix3_no_gift_on_passes", passGifts, 0, passCards > 0 and passGifts == 0)
		local luckGifts, luckRows = giftsUnder("Tiers")
		h.check(res, "fix3_no_gift_on_server_luck", luckGifts, 0, luckRows > 0 and luckGifts == 0)
		local packGifts, packs = giftsUnder("Packs")
		-- 2 (Shop): after the open motion every pass card is its opaque burgundy again, so its cream name reads (the
		-- handscroll used to restore the cascade's faded transparency and the cream paper showed through)
		PanelSwitch.Toggle("Shop")
		h.frames(90)
		local grid = shop and shop:FindFirstChild("Grid", true)
		local faded = {}
		for _, card in grid and grid:GetChildren() or {} do
			if card:IsA("Frame") and card.BackgroundTransparency > 0.01 then
				table.insert(faded, card.Name)
			end
		end
		h.check(res, "fix2_shop_pass_cards_opaque", table.concat(faded, ","), "", grid ~= nil and #faded == 0)
		closeAll()
		h.check(res, "fix3_gift_on_potions", packGifts, packs, packs > 0 and packGifts == packs)

		-- 4. Bosses and a panel switch, never stack (the BossEventUi test seam ToggleBosses is the button's press)
		local bossRoot = gui:FindFirstChild("RacerBossEvent")
		local toggle = bossRoot and bossRoot:FindFirstChild("ToggleBosses")
		local bosses = bossRoot and bossRoot:FindFirstChild("BossesPanel")
		h.check(res, "fix4_toggle_seam", toggle ~= nil and bosses ~= nil, true, toggle ~= nil and bosses ~= nil)
		if toggle and bosses then
			toggle:Fire()
			h.frames(30)
			h.check(res, "fix4_bosses_opens", bosses.Visible, true, bosses.Visible)
			PanelSwitch.Toggle("Shop")
			h.frames(30)
			h.check(res, "fix4_shop_closes_bosses", bosses.Visible, false, not bosses.Visible)
			PanelSwitch.Close("Shop")
			h.frames(40)
			h.check(res, "fix4_bosses_not_queued", bosses.Visible, false, not bosses.Visible)
			PanelSwitch.Toggle("Shop")
			h.frames(30)
			toggle:Fire()
			h.frames(30)
			h.check(res, "fix4_bosses_closes_shop", PanelSwitch.IsOpen("Shop"), false, not PanelSwitch.IsOpen("Shop"))
			h.check(res, "fix4_bosses_shows_over_nothing", bosses.Visible, true, bosses.Visible)

			-- 5. Every card's pill sits inside its card and its words fit; the reward counts fit
			local cardsFrame = bosses:FindFirstChild("Cards")
			for _, card in cardsFrame and cardsFrame:GetChildren() or {} do
				local pill = card:FindFirstChild("Pill")
				if card:IsA("GuiObject") and pill and pill.Visible then
					local cp, cs = card.AbsolutePosition, card.AbsoluteSize
					local pp, ps = pill.AbsolutePosition, pill.AbsoluteSize
					local inside = pp.X >= cp.X - 1
						and pp.Y >= cp.Y - 1
						and pp.X + ps.X <= cp.X + cs.X + 1
						and pp.Y + ps.Y <= cp.Y + cs.Y + 1
					h.check(res, "fix5_pill_inside_" .. card.Name, inside, true, inside)
					local text = pill:FindFirstChild("Text")
					if text then
						h.check(res, "fix5_pill_fits_" .. card.Name, text.TextFits, true, text.TextFits)
					end
					local details = card:FindFirstChild("Details")
					if details and details.Visible then
						local dp, ds = details.AbsolutePosition, details.AbsoluteSize
						local apart = pp.X + ps.X <= dp.X + 1
							or dp.X + ds.X <= pp.X + 1
							or pp.Y + ps.Y <= dp.Y + 1
							or dp.Y + ds.Y <= pp.Y + 1
						h.check(res, "fix5_pill_clear_of_details_" .. card.Name, apart, true, apart)
					end
				end
				local rewards = card:FindFirstChild("Rewards")
				if rewards and rewards.Visible then
					for _, tile in rewards:GetChildren() do
						local count = tile:FindFirstChild("Count")
						if count and count:IsA("TextLabel") then
							h.check(
								res,
								"fix5_count_fits_" .. card.Name .. "_" .. tile.Name,
								count.TextFits,
								true,
								count.TextFits
							)
						end
					end
				end
			end
			toggle:Fire()
			h.frames(40)
		end
		closeAll()

		-- 6. The Upgrades tree hides the second column, so the zoom buttons cover no HUD button
		PanelSwitch.Toggle("Upgrades")
		h.frames(30)
		local column = gui:FindFirstChild("RacerSecondColumn")
		local zoom = h.find("RacerUpgrades/ZoomTools")
		for _, name in { "TeamButton", "BossButton" } do
			local b = column and column:FindFirstChild(name)
			local shown = b ~= nil and h.visible(b) and column.Enabled
			h.check(res, "fix6_" .. name .. "_hidden_under_tree", shown, false, not shown)
			if shown and zoom then
				local overlap = h.intersects(h.rect(zoom), h.rect(b))
				h.check(res, "fix6_zoom_clear_of_" .. name, overlap, false, not overlap)
			end
		end
		closeAll()
	end
	-- retired: ui_workshop_modal (Dojos removed, design doc 4.43, owner 2026-11-11)
	function scenarios.ui_progression_layout(res)
		for _, vpSpec in Spec.Viewports do
			local rect, vp = h.provider(vpSpec)
			for _, name in { "Upgrades" } do
				local panel = h.find("Racer" .. name .. "/Panel")
				local race, turbo = h.find(Spec.Band.Race), h.find(Spec.Hud.Turbo)
				local lower = string.lower(name) .. "_" .. vpSpec.Name
				if Spec.FullScreenPanels["Racer" .. name .. "/Panel"] then
					-- Owner 2026-10-26 (HUD_LAYOUT_SPEC sections 1 and 6): a full-screen overlay, exempt from the band
					for _, rule in { "panel_in_band_top_", "panel_below_race_", "panel_above_turbo_" } do
						h.check(res, rule .. lower, "exempt", "exempt (full-screen overlay)", true)
					end
				end
				if Spec.FullScreenPanels["Racer" .. name .. "/Panel"] and panel then
					local p = rect(panel)
					h.check(
						res,
						"panel_positive_size_" .. lower,
						{ p.w, p.h },
						"positive viewport-contained area",
						p.w > 0 and p.h > 0 and p.x >= 0 and p.x + p.w <= vp.X and p.y + p.h <= vp.Y
					)
				elseif panel and race and turbo then
					local p, a, t = rect(panel), rect(race), rect(turbo)
					-- Owner 2026-10-28 (HUD_LAYOUT_SPEC section 6): the compact roll HIDES while a panel is open, so
					-- the panel no longer has to clear it (ui_toast checks the hiding). The panel opens in the
					-- PanelBand (Client/PanelBand.Rect, design doc 4.42 "Panel size"): top ReachUp above the hidden Race
					-- anchor's bottom + Band.Gap, never above inset + Band.Gap; bottom ReachDown above the TURBO bar.
					local bandTop = math.max(
						GuiService:GetGuiInset().Y + Spec.Band.Gap,
						a.y + a.h + Spec.Band.Gap - Spec.Band.ReachUp
					)
					local bandBottom = t.y - Spec.Band.ReachDown
					h.check(
						res,
						"panel_in_band_top_" .. string.lower(name) .. "_" .. vpSpec.Name,
						p.y,
						">= " .. bandTop,
						p.y >= bandTop - Spec.Tolerance
					)
					h.check(
						res,
						"panel_below_race_" .. string.lower(name) .. "_" .. vpSpec.Name,
						p.y,
						">= " .. bandTop,
						p.y >= bandTop - Spec.Tolerance
					)
					h.check(
						res,
						"panel_above_turbo_" .. string.lower(name) .. "_" .. vpSpec.Name,
						p.y + p.h,
						"<= " .. bandBottom,
						p.y + p.h <= bandBottom + Spec.Tolerance
					)
					h.check(
						res,
						"panel_positive_size_" .. string.lower(name) .. "_" .. vpSpec.Name,
						{ p.w, p.h },
						"positive viewport-contained area",
						p.w > 0 and p.h > 0 and p.x >= 0 and p.x + p.w <= vp.X and p.y + p.h <= vp.Y
					)
				else
					expect(res, "panel_layout_dependencies_" .. string.lower(name) .. "_" .. vpSpec.Name, false, true)
				end
			end
		end
	end
	function scenarios.ui_progression_hud(res)
		-- retired: the workshop stat boost label checks (Dojos removed, design doc 4.43, owner 2026-11-11)
		local button = h.find("RacerProgression/UpgradeButton")
		if button then
			expect(res, "upgrade_button_width", button.Size.X.Offset, 110)
			expect(res, "upgrade_button_height", button.Size.Y.Offset, 40)
			-- UDim scales are float32 (0.22 reads back as 0.2199999988): compare within 1e-4, not exactly
			local top = button.Position.Y.Scale
			h.check(res, "upgrade_button_top", top, 0.22, math.abs(top - 0.22) <= 1e-4)
			expect(res, "upgrade_button_right", button.Position.X.Offset, -16)
		else
			expect(res, "upgrade_button_present", false, true)
		end
	end
	-- retired: ui_workshop_showcase, the Workshop Showcase helpers and the showcase_* click conditions (Dojos removed,
	-- design doc 4.43, owner 2026-11-11)
	-- retired: ui_offline_welcome and ui_offline_double (no offline credit, no Robux double: design doc 4.19, owner 2026-11-03)
	-- Weather icon (UiSpec.Weather; docs/WEATHER_EVENTS_SPEC.md "Weather icon"). The weather the UI must show now:
	-- the replicated id, its WeatherConfig entry (the Clear entry when no weather is active) and whether one runs.
	local W = Spec.Weather
	local function weatherNow()
		local event = ReplicatedStorage:GetAttribute("WeatherEvent")
		local endsAt = ReplicatedStorage:GetAttribute("WeatherEndsAt")
		local active = type(event) == "string" and event ~= ""
		return event, endsAt, active, WeatherConfig.Events[active and event or W.ClearId]
	end
	-- The Card's three labels against the server's weather (the Card may be hidden: labels are kept current).
	local function weatherCardContent(res)
		local _, endsAt, active, config = weatherNow()
		local texts = {}
		for _, name in W.Labels do
			local obj = h.find(W.Card .. "/" .. name)
			h.check(
				res,
				"weather_card_label_" .. string.lower(name),
				obj and obj.ClassName or "missing",
				"TextLabel",
				obj ~= nil and obj:IsA("TextLabel")
			)
			texts[name] = obj and obj:IsA("TextLabel") and obj.Text or "missing"
		end
		expect(res, "weather_card_title", texts.Title, active and config and config.Name or W.ClearTitle)
		local parts = {}
		for _, part in W.StatParts do
			local multi = config and config[part.Key]
			if type(multi) == "number" and multi ~= 1 then
				table.insert(parts, part.Text .. tostring(multi))
			end
		end
		expect(res, "weather_card_stats", texts.Stats, #parts > 0 and table.concat(parts, W.Separator) or W.NoBonus)
		if active and type(endsAt) == "number" then
			local shown = tonumber(string.match(texts.Time, W.TimeText))
			local remaining = math.max(0, math.ceil(endsAt - workspace:GetServerTimeNow()))
			h.check(
				res,
				"weather_card_time_server_countdown",
				shown or texts.Time,
				remaining,
				shown ~= nil and math.abs(shown - remaining) <= W.TimeTolerance
			)
		else
			expect(res, "weather_card_time_empty_without_weather", texts.Time, "")
		end
	end
	-- Waits (ProgressionUi polls its visibility) until the icon's shown state is `want`, then returns the state.
	local function iconShown(want)
		local deadline = os.clock() + Spec.HiddenWhilePanelOpenWait
		local icon = h.find(W.Icon)
		while icon and h.visible(icon) ~= want and os.clock() < deadline do
			h.frames(1)
		end
		return icon ~= nil and h.visible(icon)
	end
	function scenarios.ui_weather(res)
		local event, endsAt, active, config = weatherNow()
		h.check(res, "weather_event_replicated", event or "missing", "string", type(event) == "string")
		h.check(res, "weather_end_replicated", endsAt or "missing", "number", type(endsAt) == "number")
		h.check(
			res,
			"weather_event_in_config",
			event or "missing",
			"'' or a WeatherConfig.Events id",
			event == "" or (active and WeatherConfig.Events[event] ~= nil)
		)
		local banner = h.find(W.Banner)
		h.check(res, "weather_banner_removed", banner and banner.ClassName or "absent", "absent", banner == nil)

		local restore = h.setPanels({})
		local icon, card = h.find(W.Icon), h.find(W.Card)
		h.check(
			res,
			"weather_icon_is_textbutton",
			icon and icon.ClassName or "missing",
			"TextButton",
			icon ~= nil and icon:IsA("TextButton")
		)
		h.check(
			res,
			"weather_card_is_frame",
			card and card.ClassName or "missing",
			"Frame",
			card ~= nil and card:IsA("Frame")
		)
		-- Always on the HUD, with or without a weather
		expect(res, "weather_icon_visible", iconShown(true), true)
		local wantIcon = config and config.Icon
		h.check(
			res,
			"weather_icon_text",
			icon and icon:IsA("TextButton") and icon.Text or "missing",
			wantIcon or "WeatherConfig.Events[id].Icon missing",
			icon ~= nil
				and icon:IsA("TextButton")
				and type(wantIcon) == "string"
				and wantIcon ~= ""
				and icon.Text == wantIcon
		)
		expect(res, "weather_card_hidden_at_rest", card and card.Visible, false)
		weatherCardContent(res)

		-- Geometry at every tested viewport. The live one is also solved ("current_sim"), so the hidden Card's
		-- rect never depends on the engine laying out an invisible Frame.
		local _, liveVp = h.provider({ Name = "current" })
		for _, vpSpec in Spec.Viewports do
			local rect, vp, ctx = h.provider(vpSpec)
			local tag = vpSpec.Name
			if icon and icon:IsA("GuiObject") then
				local r = rect(icon)
				h.check(
					res,
					"weather_icon_size_" .. tag,
					("%gx%g"):format(r.w, r.h),
					("%gx%g"):format(W.IconSize.X, W.IconSize.Y),
					math.abs(r.w - W.IconSize.X) <= Spec.Tolerance and math.abs(r.h - W.IconSize.Y) <= Spec.Tolerance
				)
				local right, bottom = vp.X - (r.x + r.w), vp.Y - (r.y + r.h)
				local bottomOk = bottom >= -Spec.Tolerance and bottom <= W.CornerMargin
				if vp.Y <= Responsive.PHONE_MAX_HEIGHT then
					h.check(
						res,
						"weather_icon_bottom_right_" .. tag,
						("right %g, bottom %g"):format(right, bottom),
						("phone: right edge %d px, bottom edge 0..%d px from the screen's"):format(
							W.PhoneRight,
							W.CornerMargin
						),
						math.abs(right - W.PhoneRight) <= Spec.Tolerance and bottomOk
					)
					-- WEATHER_EVENTS_SPEC's "8 px left of the Market button" assumed the bottom-right Bag / Daily / Market
					-- stack, which HUD_LAYOUT_SPEC (owner 2026-10-15) replaced with the top-right pills: the 140 px rule
					-- above stays; against Market only the no-overlap rule remains.
					local market = h.find(W.MarketButton)
					local m = market and rect(market)
					h.check(
						res,
						"weather_icon_clear_of_market_" .. tag,
						m and h.rstr(m) or "MarketButton missing",
						"no overlap with icon " .. h.rstr(r),
						m ~= nil and not h.intersects(r, m)
					)
				else
					h.check(
						res,
						"weather_icon_bottom_right_" .. tag,
						("right %g, bottom %g"):format(right, bottom),
						"right and bottom edge 0.." .. W.CornerMargin .. " px from the screen's",
						right >= -Spec.Tolerance and right <= W.CornerMargin and bottomOk
					)
				end
			else
				expect(res, "weather_icon_size_" .. tag, "missing", "present")
				expect(res, "weather_icon_bottom_right_" .. tag, "missing", "present")
			end
			if card and card:IsA("GuiObject") then
				if not vpSpec.Size then
					rect, vp, ctx = h.provider({ Name = "current_sim", Size = liveVp })
				end
				local r = rect(card)
				local unsupported = ctx.unsupported[W.Card] or ctx.unsupported[W.Icon]
				h.check(
					res,
					"weather_card_inside_screen_" .. tag,
					unsupported and ("layout the solver can not model: " .. unsupported) or r,
					"whole Card on screen, positive size",
					not unsupported and r.w > 0 and r.h > 0 and h.contains({ x = 0, y = 0, w = vp.X, h = vp.Y }, r)
				)
			else
				expect(res, "weather_card_inside_screen_" .. tag, "missing", "present")
			end
		end
		restore()
		-- WEATHER_EVENTS_SPEC "Displayed odds": a roll during Rain keeps its catalog rarity. Only
		-- with the weather_rain_roll fixture (it plants that roll; checks roll_odds_*, see UiSpec.RollOdds).
		local fixture = h.rollOddsFixture()
		if fixture and fixture.fixture == "weather_rain_roll" then
			expect(res, "weather_rain_roll_event_is_rain", event, "rain")
			h.rollOdds(res)
		end
	end
	-- retired: ui_offline_zero (design doc 4.19, owner 2026-11-03)
	-- Click post-conditions (UiSpec.Clicks Expect.After), run by UiScenarios.RunClick.
	local function cardVisible(res, name, want)
		local card = h.find(W.Card)
		local deadline = os.clock() + Spec.HiddenWhilePanelOpenWait
		while card and h.visible(card) ~= want and os.clock() < deadline do
			h.frames(1)
		end
		h.check(res, name, card and h.visible(card), want, card ~= nil and h.visible(card) == want)
		return card
	end
	Progression.After = {
		-- retired: offline_double_click_result (design doc 4.19, owner 2026-11-03)
		weather_card_shown = function(res)
			local card = cardVisible(res, "weather_card_shown_after_click", true)
			weatherCardContent(res)
			if card then
				local _, vp = h.provider({ Name = "current" })
				local r = h.rect(card)
				h.check(
					res,
					"weather_card_inside_screen_live",
					r,
					"whole Card on screen, positive size",
					r.w > 0 and r.h > 0 and h.contains({ x = 0, y = 0, w = vp.X, h = vp.Y }, r)
				)
			end
		end,
		weather_card_hidden = function(res)
			cardVisible(res, "weather_card_hidden_after_second_click", false)
			expect(res, "weather_icon_still_visible", iconShown(true), true)
		end,
		weather_icon_hidden_while_showcase_open = function(res)
			h.check(res, "weather_icon_present", h.find(W.Icon) ~= nil, true, h.find(W.Icon) ~= nil)
			expect(res, "weather_icon_hidden_while_showcase_open", iconShown(false), false)
		end,
		weather_icon_shown_after_showcase = function(res)
			expect(res, "weather_icon_shown_after_showcase", iconShown(true), true)
		end,
	}
	return scenarios
end

return Progression
