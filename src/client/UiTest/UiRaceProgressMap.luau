--!nonstrict
-- Focused client test, independent of the full UI/physics harness.
-- In an existing Play CLIENT:
-- local c = game.Players.LocalPlayer.PlayerScripts.Client
-- local r = require(c.UiTest.UiRaceProgressMap).Run()
-- print(game.HttpService:JSONEncode(r))
-- Uses a fresh Hud.Build and BindableEvent remote in an isolated, unparented
-- container. Never touches the live HUD, a real remote, player stats or saves.
-- Look (docs/RACE_PROGRESS_MAP_SPEC.md "Look", owner 2026-10-27; UiSpec.RaceMapLook): the route is three Path2D
-- lines RouteOutline / RouteDriven / RouteAhead in two nested CanvasGroups RouteFade > RouteFadeY, each with a
-- UIGradient, split at the player's progress; YouDot has a Heading chevron; the NPC caption is NpcConfig.For(n).Label
-- in upper case, cut to 10 characters; the status is a pill (the StatusPill Frame behind the status text).
-- Hills: the place's chain when it has one, else World 1's Hill track as a fixture on its own HUD (World 2 is flat).
local Tests = {}

function Tests.Run()
	local result = { scenario = "ui_race_progress_map", pass = true, checks = {}, metrics = {} }
	local function flag(name, ok, value)
		table.insert(result.checks, { name = name, pass = ok == true, value = value or (ok and 1 or 0), limit = 1 })
		result.pass = result.pass and ok == true
	end
	local function near(a, b)
		return math.abs(a - b) < 1e-4
	end
	local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
	local player = game:GetService("Players").LocalPlayer
	assert(player, "Run UiRaceProgressMap on the Play client")
	local client = script.Parent.Parent
	local map = require(shared.RaceProgressMap)
	local builder = require(shared.TrackBuilder)
	local npc = require(shared.NpcRacer)
	local config = require(shared.NpcConfig)
	local registry = require(shared.TrackRegistry)
	local themes = require(shared.BiomeThemes)
	local look = require(script.Parent.UiSpec).RaceMapLook
	local controllerModule = require(client.RaceProgressMap)
	local hudModule = require(client.RollToast.Ui.RacerHud)
	local root = Instance.new("Folder")
	root.Name = "RaceProgressMapTestOnly"
	local remoteEvent = Instance.new("BindableEvent")
	remoteEvent.Parent = root
	local showcase = Instance.new("ScreenGui")
	showcase.Name, showcase.Enabled, showcase.Parent = "RollShowcase", false, root
	local hud, controller
	local ok, err = xpcall(function()
		hud = hudModule.Build(root)
		-- Allow the generated HUD's deferred responsive fit to settle before resize checks.
		task.wait(0.12)
		controller = controllerModule.Attach(hud, player, { OnClientEvent = remoteEvent.Event })
		local canvas, card = hud.RaceMapCanvas, hud.RaceMap
		flag("hidden_until_start", not card.Visible)
		flag(
			"transparent_route_shell",
			card.BackgroundTransparency == 1
				and card:FindFirstChild("Shadow") == nil
				and card:FindFirstChildOfClass("UIStroke") == nil
		)
		flag(
			"controller_api",
			type(controller.Handle) == "function"
				and type(controller.Update) == "function"
				and type(controller.Destroy) == "function"
		)
		local entries, specs = npc.ChainEntries(), registry.Chain()
		local first, second = entries[1], entries[2]
		assert(first and second, "Client map tests require two tracks")
		-- One name per track (UI audit A17): the BiomeThemes name players read, as EnemyShowdown shows.
		local function titleOf(entry, spec)
			local theme = themes[spec.Biome]
			local name = theme and theme.DisplayName or spec.Name
			return string.format("TRACK %d · %s", entry.Number, string.upper(name))
		end
		local function route(entry, lane)
			local path = builder.RacePath(entry.Layout, lane)
			for i, point in path.Waypoints do
				path.Waypoints[i] = entry.Origin:PointToWorldSpace(point)
			end
			return map.Build(path)
		end
		local center, playerRoute = route(first, 0), route(first, builder.LANE_OFFSET)
		-- the runner's pose a few studs above its path (CarConfig is scrapped, docs/WORLD_REDESIGN_SPEC.md section 1);
		-- the map projects the pose onto the route, so the exact height does not matter
		local up = Vector3.new(0, 3, 0)
		local function event(entry, best)
			return {
				Type = "Start",
				Track = entry.Number,
				Speed = config.For(entry.Number).Speed,
				ServerStart = workspace:GetServerTimeNow(),
				BestTime = best,
			}
		end
		local function childrenNamed(name)
			local count = 0
			for _, child in canvas:GetChildren() do
				if child.Name == name then
					count += 1
				end
			end
			return count
		end
		-- The Path2D route lines, wherever they sit under the canvas: { [name] = count }.
		local function lineCounts()
			local counts = {}
			for _, d in canvas:GetDescendants() do
				if d:IsA("Path2D") then
					counts[d.Name] = (counts[d.Name] or 0) + 1
				end
			end
			return counts
		end
		local function oneRoute()
			local counts = lineCounts()
			for _, name in look.Lines do
				if counts[name] ~= 1 then
					return false
				end
			end
			return true
		end
		local function line(name)
			for _, d in canvas:GetDescendants() do
				if d:IsA("Path2D") and d.Name == name then
					return d
				end
			end
			return nil
		end
		-- A control point in canvas pixels, relative to the canvas centre (YOU).
		local function px(point)
			local size = canvas.AbsoluteSize
			local p = point.Position
			return Vector2.new(
				p.X.Scale * size.X + p.X.Offset - size.X / 2,
				p.Y.Scale * size.Y + p.Y.Offset - size.Y / 2
			)
		end
		local function points(name)
			local l = line(name)
			return l and l:GetControlPoints() or {}
		end
		-- Nothing left but an empty RouteFade group (its UIGradient / UICorner only).
		local function emptyCanvas()
			for _, child in canvas:GetChildren() do
				if child.Name ~= look.FadeGroup then
					return false
				end
				for _, d in child:GetDescendants() do
					if not (d:IsA("UIGradient") or d:IsA("UICorner")) then
						return false
					end
				end
			end
			return true
		end
		local function statusIs(pattern)
			return string.match(hud.RaceMapStatus.Text, pattern) ~= nil
		end
		local function youCentered(label)
			flag(label, canvas.YouDot.Position == UDim2.fromScale(0.5, 0.5))
		end
		local start = event(first)
		controller.Handle(start)
		controller.Update(0, map.Point(playerRoute, 0) + up)
		flag("start_shows_card", card.Visible)
		flag("current_track_title", hud.RaceMapTitle.Text == titleOf(first, specs[1]))
		flag("missing_pb_placeholder", hud.RaceMapPB.Text == "PB --")
		flag("initial_time_and_status", hud.RaceMapTime.Text == "TIME 00:00.00" and hud.RaceMapStatus.Text == "EVEN")
		flag("single_current_track_route", oneRoute(), center and #center.Points)
		-- Spec 3 (2026-11-30): "two nested CanvasGroups (RouteFade, RouteFadeY) with a UIGradient". The test checked one
		-- group named RouteFade holding the lines since the IVS copy (2026-10-28); the code nests RouteFadeY in it.
		local outline = line("RouteOutline")
		local inner = outline and outline.Parent
		local outer = inner and inner.Parent
		local function fades(group, name)
			return group ~= nil
				and group:IsA("CanvasGroup")
				and group.Name == name
				and group:FindFirstChildOfClass("UIGradient") ~= nil
		end
		flag(
			"route_in_fading_canvas_group",
			fades(inner, look.FadeGroupInner) and fades(outer, look.FadeGroup) and outer.Parent == canvas,
			inner and (inner:GetFullName():gsub("^.*RaceMapCanvas%.", "")) or "no RouteOutline"
		)
		-- Spec 3 (2026-11-30): "The status is a pill (:139-149, :285-305)": the code's pill is a sibling Frame behind the
		-- text (Sibling ZIndex; a child would cover it). The test looked for a UICorner on the text or the card itself.
		local statusPill = hud.RaceMapStatus.Parent and hud.RaceMapStatus.Parent:FindFirstChild(look.StatusPill)
		local pillCorner = statusPill and statusPill:FindFirstChildOfClass("UICorner")
		flag(
			"status_is_pill",
			statusPill ~= nil
				and statusPill:IsA("Frame")
				and statusPill.Visible
				and statusPill.ZIndex < hud.RaceMapStatus.ZIndex
				and pillCorner ~= nil
				and pillCorner.CornerRadius == UDim.new(1, 0),
			statusPill and statusPill.ClassName or "missing"
		)
		flag(
			"markers_once",
			childrenNamed("YouDot") == 1 and childrenNamed("NpcDot") == 1 and childrenNamed("Finish") == 1
		)
		local you, rival = canvas.YouDot, canvas.NpcDot
		local npcLabel = string.upper(config.For(first.Number).Label)
		if #npcLabel > 10 then
			npcLabel = npcLabel:sub(1, 9) .. "."
		end
		flag(
			"markers_labeled",
			you.Label.Text == "YOU" and rival.Label.Text == npcLabel,
			rival.Label.Text .. " want " .. npcLabel
		)
		flag("you_heading_chevron", you:FindFirstChild("Heading") ~= nil)
		flag(
			"avatar_or_colored_fallback",
			you:IsA("ImageLabel") and (you.Image ~= "" or you.BackgroundTransparency < 1)
		)
		youCentered("you_centered_at_start")
		flag("route_clipped_to_viewport", canvas.ClipsDescendants)
		local north = Vector3.new(0, 0, -1)
		local startPosition = map.Point(playerRoute, 0) + up
		controller.Update(0, startPosition, north)
		-- The route's far end (last outline point) relative to YOU: a 180 degree turn mirrors it through the centre
		local function farEnd()
			local pts = points("RouteOutline")
			return #pts > 0 and px(pts[#pts]) or nil
		end
		local initialEnd, initialNpc = farEnd(), rival.Position
		controller.Update(0, startPosition, -north)
		local turnedEnd = farEnd()
		flag(
			"opposite_heading_rotates_route",
			initialEnd ~= nil
				and turnedEnd ~= nil
				and initialEnd.Magnitude > 1
				and (initialEnd + turnedEnd).Magnitude <= 1.5
		)
		flag("opposite_heading_rotates_npc", rival.Position ~= initialNpc)
		youCentered("you_centered_after_heading_change")
		controller.Update(0, startPosition, north)
		local routeBeforeMovement = farEnd()
		-- Advance along the right-hand lane in small increments. Root part positions
		-- include ride height, while route projection must use the road's height.
		for i = 1, 10 do
			controller.Update(0, map.Point(playerRoute, i / 100) + up)
		end
		youCentered("you_centered_while_advancing")
		local endAfterMovement = farEnd()
		flag(
			"update_redraws_route_while_moving",
			routeBeforeMovement ~= nil
				and endAfterMovement ~= nil
				and (endAfterMovement - routeBeforeMovement).Magnitude > 0.01
		)
		-- Driven (violet) ends and ahead (cyan) starts at one point: the player's progress on the drawn route (spec 3,
		-- 2026-11-30: "The lines split exactly at the player's progress"). The drawn route is the road centre while YOU
		-- runs the right lane (spec 2: "YOU follows the player's lane", TrackBuilder.LANE_OFFSET), so the split sits a
		-- lane off the canvas centre; the test asked for the centre itself (within 1.5 px) since the IVS copy.
		local driven, ahead = points("RouteDriven"), points("RouteAhead")
		local split = map.ViewPoint(
			map.Point(center, 10 / 100),
			map.Point(playerRoute, 10 / 100),
			north,
			canvas.AbsoluteSize,
			look.ViewSpan
		)
		local splitPx = Vector2.new((split.X - 0.5) * canvas.AbsoluteSize.X, (split.Y - 0.5) * canvas.AbsoluteSize.Y)
		local splitOff = #driven > 0 and #ahead > 0 and (px(driven[#driven]) - splitPx).Magnitude or math.huge
		flag(
			"route_split_at_you",
			canvas.AbsoluteSize.Y > 0
				and #driven > 0
				and #ahead > 0
				and driven[#driven].Position == ahead[1].Position
				and splitOff <= 1.5
				and splitPx.Magnitude <= builder.LANE_OFFSET * canvas.AbsoluteSize.Y / look.ViewSpan * 2 + 1.5,
			string.format("%.2f px off the progress point, %.1f px from YOU", splitOff, splitPx.Magnitude)
		)
		flag("ahead_status", statusIs(look.Status[1]), hud.RaceMapStatus.Text)
		controller.Update(0, map.Point(playerRoute, 0.02) + up)
		youCentered("you_centered_when_position_moves_backwards")
		controller.Update(61.239, nil)
		flag("deterministic_time_centiseconds", hud.RaceMapTime.Text == "TIME 01:01.23")
		flag("npc_dot_moves", rival.Position ~= you.Position)
		local nonInteractive = not card.Active and not card.Selectable
		for _, child in card:GetDescendants() do
			if child:IsA("GuiObject") then
				nonInteractive = nonInteractive and not child.Active and not child.Selectable
			end
		end
		flag("presentation_only_card", nonInteractive)
		controller.Update(61.239, startPosition + Vector3.new(10000, 0, 10000), north)
		local edge = rival.Position
		flag(
			"far_npc_clamps_to_view_edge",
			edge.X.Scale >= 0.07 - 1e-5
				and edge.X.Scale <= 0.93 + 1e-5
				and edge.Y.Scale >= 0.07 - 1e-5
				and edge.Y.Scale <= 0.93 + 1e-5
				and (
					near(edge.X.Scale, 0.07)
					or near(edge.X.Scale, 0.93)
					or near(edge.Y.Scale, 0.07)
					or near(edge.Y.Scale, 0.93)
				)
		)
		youCentered("you_centered_with_far_npc")
		for _ = 1, 3 do
			controller.Handle(event(first, 65.43))
		end
		flag(
			"restart_no_marker_accumulation",
			childrenNamed("YouDot") == 1 and childrenNamed("NpcDot") == 1 and childrenNamed("Finish") == 1
		)
		flag("restart_no_route_accumulation", oneRoute())
		flag("pb_exact_format", hud.RaceMapPB.Text == "PB 01:05.43")
		flag("restart_resets_time", hud.RaceMapTime.Text == "TIME 00:00.00")
		controller.Update(0, map.Point(playerRoute, 0) + up)
		youCentered("restart_recenters_you")
		local npcPath = npc.LanePath(first)
		local profile = npc.Profile(npcPath, start.Speed)
		controller.Update(profile.TotalTime / 2, map.Point(playerRoute, 0) + up)
		flag("behind_status", statusIs(look.Status[2]), hud.RaceMapStatus.Text)
		youCentered("you_centered_while_npc_advances")

		-- A resized tactical view keeps the player centered and one route alive.
		canvas.Size = UDim2.fromOffset(190, 60)
		task.wait()
		controller.Update(profile.TotalTime / 2, nil)
		youCentered("resize_keeps_you_centered")
		flag("resize_keeps_single_route", oneRoute() and childrenNamed("Finish") == 1)
		showcase.Enabled = true
		controller.Update(12.34, nil)
		flag("showcase_hides_map", not card.Visible)
		showcase.Enabled = false
		controller.Update(15.67, nil)
		flag("showcase_close_restores_active_map", card.Visible and hud.RaceMapTime.Text == "TIME 00:15.67")
		hud.Gui.Enabled = false
		controller.Update(16, nil)
		flag("disabled_hud_hides_map", not card.Visible)
		hud.Gui.Enabled = true
		controller.Update(17, nil)
		flag("reenabled_hud_restores_map", card.Visible)

		controller.Handle(event(second, 120.01))
		flag(
			"track_transition_replaces_title_and_pb",
			hud.RaceMapTitle.Text == titleOf(second, specs[2]) and hud.RaceMapPB.Text == "PB 02:00.01"
		)
		flag("track_transition_replaces_geometry", oneRoute() and childrenNamed("YouDot") == 1)
		for _, kind in { "Result", "Reset", "Stop" } do
			controller.Handle(event(first))
			controller.Handle({ Type = kind, Track = first.Number, Result = "Win" })
			flag(string.lower(kind) .. "_hides_and_cleans", not card.Visible and emptyCanvas())
			controller.Update(99, map.Point(playerRoute, 0.2) + up)
			flag(string.lower(kind) .. "_stays_hidden", not card.Visible)
		end
		controller.Handle({ Type = "Start", Track = 999, ServerStart = start.ServerStart, Speed = 1 })
		controller.Handle("malformed")
		controller.Handle({ Type = "DuelStart", Track = first.Number })
		flag("invalid_or_duel_events_cannot_show_map", not card.Visible and emptyCanvas())

		-- Hills retain centered YOU while world-space route geometry moves.
		local function hilly(entry)
			local candidate = route(entry, builder.LANE_OFFSET)
			for _, point in candidate.Points do
				if math.abs(point.Y - candidate.Points[1].Y) > 5 then
					return candidate
				end
			end
			return nil
		end
		local hillEntry, hillRoute
		for _, entry in entries do
			hillRoute = hilly(entry)
			if hillRoute then
				hillEntry = entry
				break
			end
		end
		-- No hill in the place's chain (World 2's tracks are flat): World 1's Hill track (in Shared.Tracks in both places)
		-- on its own fresh HUD and controller, fed through Attach's Entries option. Without it the check was 0 on World 2.
		local hillHud, hillController = hud, controller
		if not hillEntry then
			local module = shared:FindFirstChild("Tracks") and shared.Tracks:FindFirstChild(look.HillFixture)
			local spec = module and require(module)
			if spec and spec.Number then
				local fixture = { Layout = builder.Layout(spec), Origin = builder.CHAIN_ORIGIN, Number = spec.Number }
				hillRoute = hilly(fixture)
				if hillRoute then
					hillEntry = fixture
					hillHud = hudModule.Build(root)
					hillController = controllerModule.Attach(
						hillHud,
						player,
						{ OnClientEvent = Instance.new("BindableEvent").Event },
						{ Entries = { fixture } }
					)
				end
			end
		end
		local testedHill = false
		if hillEntry then
			-- No yield in here: the hill controller's own render step never runs in between.
			hillController.Handle(event(hillEntry))
			local hillYou = hillHud.RaceMapCanvas:FindFirstChild("YouDot")
			testedHill = hillYou ~= nil
			for i = 0, 100 do
				hillController.Update(0, map.Point(hillRoute, i / 100) + up)
				flag("hill_you_centered_" .. i, hillYou ~= nil and hillYou.Position == UDim2.fromScale(0.5, 0.5))
			end
			if hillController ~= controller then
				hillController.Destroy()
				hillHud.Gui:Destroy()
			end
		end
		flag("hill_fixture_exercised", testedHill, hillEntry and hillEntry.Number or 0)
		local liveStart = event(first)
		liveStart.ServerStart = workspace:GetServerTimeNow() - 65
		remoteEvent:Fire(liveStart)
		-- A task.wait can resume before the first render callback processes Start.
		local renderDeadline = os.clock() + 1
		repeat
			task.wait()
		until hud.RaceMapTime.Text ~= "TIME 00:00.00" or os.clock() >= renderDeadline
		flag("injected_remote_start_connected", card.Visible and hud.RaceMapTitle.Text == titleOf(first, specs[1]))
		local minutes, seconds, centiseconds = hud.RaceMapTime.Text:match("^TIME (%d+):(%d%d)%.(%d%d)$")
		local liveElapsed = minutes and tonumber(minutes) * 60 + tonumber(seconds) + tonumber(centiseconds) / 100
		-- Allow render scheduling/server-clock drift around the 65-second offset.
		flag(
			"render_connection_uses_server_clock",
			liveElapsed ~= nil and liveElapsed >= 64 and liveElapsed < 70,
			liveElapsed
		)
		remoteEvent:Fire({ Type = "Stop" })
		task.wait()
		flag("injected_remote_stop_connected", not card.Visible and emptyCanvas())
		controller.Handle(event(first))
		controller.Destroy()
		flag("destroy_hides_and_cleans", not card.Visible and emptyCanvas())
		local text = hud.RaceMapTime.Text
		remoteEvent:Fire(event(second))
		task.wait()
		controller.Handle(event(first))
		controller.Update(200, Vector3.zero)
		flag(
			"destroy_disconnects_remote_and_render",
			not card.Visible and emptyCanvas() and hud.RaceMapTime.Text == text
		)
		local destroyAgain = pcall(controller.Destroy)
		flag("destroy_idempotent", destroyAgain)
	end, debug.traceback)
	if not ok then
		flag("client_test_completed", false, tostring(err))
	end
	if controller then
		controller.Destroy()
	end
	root:Destroy()
	return result
end

return Tests
