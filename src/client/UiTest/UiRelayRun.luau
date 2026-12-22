--!nonstrict
-- ui_relay_run / ui_relay_run_phone: design doc 4.57 Relay runs, docs/RELAY_SPEC.md 2 steps 3-5 and 6 (Client/RelayRun),
-- written before the UI exists. The server is built in parallel, so this drives the client through its seam: fake
-- messages through RelayRun.OnMessage and the contract's LocalPlayer attributes (RelayState, RelayLeg, RelayLegs,
-- RelayActive) set locally. Nothing is fired at the server and no race is run.
--   banner_*   "LEG n of m — <name>" while RelayState is Running, gone when it is cleared; 13 px or more on screen, fits,
--              inside the screen, over no HUD button, outlined only at 16 px or more (4.42)
--   flash_*    no flash at leg 1; a hand-off shows the flash at once and it is gone after about 1 s (4.57 (a)); it
--              takes no input
--   camera_*   a spectator's camera follows the runner whose Owner is RelayActive, and goes back when the relay ends
--              (4.12); a fake VisibleRunner of FakeUserId stands in for the other player's drawn runner
--   ghost_*    no ghost while RelayState is set, and setting it removes one (4.54)
--   result_*   the result card: title from the message (Out => YOU'RE OUT, else LOST / COMPLETE, whatever the
--              attributes), tracks won, money banked (HudFormat.MoneyText), the same text rules, inside the screen; the
--              world dim shows while it does and goes with it (4.42); it hides by itself
-- The phone scenario runs the same checks at a phone-height game view (<= UiSpec.RelayRun.PhoneMaxHeight; run it there).
-- Attributes touched are put back and the fake runner is destroyed.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Spec = require(script.Parent.UiSpec)
local R = Spec.RelayRun

local Module = {}

local ATTRS = { "RelayState", "RelayHost", "RelayLeg", "RelayLegs", "RelayActive", "GhostRace", "AutoRacing" }

local function frames(n)
	for _ = 1, n do
		RunService.RenderStepped:Wait()
	end
end

local function drawn(gui)
	local o = gui
	while o and o:IsA("GuiObject") do
		if not o.Visible then
			return false
		end
		o = o.Parent
	end
	local root = gui and gui:FindFirstAncestorWhichIsA("LayerCollector")
	return gui ~= nil and (root == nil or root.Enabled)
end

-- The UIScales above (and on) `gui`, motion ones left out (they rest at 1).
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

local function rectOf(gui)
	local p, s = gui.AbsolutePosition, gui.AbsoluteSize
	return { x0 = p.X, y0 = p.Y, x1 = p.X + s.X, y1 = p.Y + s.Y }
end

local function overlaps(a, b)
	return a.x0 < b.x1 - 0.5 and b.x0 < a.x1 - 0.5 and a.y0 < b.y1 - 0.5 and b.y0 < a.y1 - 0.5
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

	local function find(path)
		return at(playerGui, path)
	end

	-- Every text under `root` drawn now: 13 px or more on screen, fits, outlined only at 16 px or more (4.42).
	local function judgeTexts(res, tag, root)
		local small, overflow, outlined = {}, {}, {}
		local count = 0
		local all = root:GetDescendants()
		table.insert(all, root) -- the root itself may be the text (the HAND-OFF! label)
		for _, d in all do
			if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" and drawn(d) then
				count += 1
				local px = d.TextScaled and d.TextBounds.Y or d.TextSize * scaleOf(d)
				if px < R.TextFloor - 0.01 then
					table.insert(small, ("%s %.1f"):format(d.Name, px))
				end
				if not d.TextFits then
					table.insert(overflow, d.Name)
				end
				local stroke = d:FindFirstChildOfClass("UIStroke")
				local edged = (stroke ~= nil and stroke.Enabled and stroke.Transparency < 1)
					or d.TextStrokeTransparency < 1
				if edged and px < R.OutlineFloor - 0.01 then
					table.insert(outlined, ("%s %.1f"):format(d.Name, px))
				end
			end
		end
		h.check(res, tag .. "_has_text", count, 1, count >= 1)
		h.check(res, tag .. "_text_floor", table.concat(small, ","), "", #small == 0)
		h.check(res, tag .. "_text_fits", table.concat(overflow, ","), "", #overflow == 0)
		h.check(res, tag .. "_no_outline_under_16", table.concat(outlined, ","), "", #outlined == 0)
	end

	-- `gui` inside the screen and over no button of another ScreenGui that is drawn now.
	local function judgePlace(res, tag, gui)
		local camera = Workspace.CurrentCamera
		local view = camera and camera.ViewportSize or Vector2.zero
		local r = rectOf(gui)
		local inside = r.x0 >= -0.5 and r.y0 >= -0.5 and r.x1 <= view.X + 0.5 and r.y1 <= view.Y + 0.5
		h.check(
			res,
			tag .. "_inside_screen",
			("%d,%d..%d,%d"):format(r.x0, r.y0, r.x1, r.y1),
			("0,0..%d,%d"):format(view.X, view.Y),
			inside
		)
		local hits = {}
		local own = gui:FindFirstAncestorWhichIsA("LayerCollector")
		for _, d in playerGui:GetDescendants() do
			if d:IsA("GuiButton") and d:FindFirstAncestorWhichIsA("LayerCollector") ~= own and drawn(d) then
				local b = rectOf(d)
				if b.x1 - b.x0 > 1 and b.y1 - b.y0 > 1 and overlaps(r, b) then
					table.insert(hits, d:GetFullName())
				end
			end
		end
		table.sort(hits)
		h.check(res, tag .. "_over_no_button", table.concat(hits, ","), "", #hits == 0)
	end

	-- The world dim under the HUD (Client/HudChrome, UiSpec.PanelDimmers): its ScreenGui Enabled and Dim Visible.
	local function dimOn()
		local gui = playerGui:FindFirstChild(Spec.PanelDimmers.Gui)
		local frame = gui and gui:FindFirstChild("Dim")
		return gui ~= nil
			and gui:IsA("ScreenGui")
			and gui.Enabled
			and frame ~= nil
			and frame:IsA("GuiObject")
			and frame.Visible
	end

	local function waitFor(seconds, fn)
		local t0 = os.clock()
		repeat
			if fn() then
				return true, os.clock() - t0
			end
			frames(1)
		until os.clock() - t0 > seconds
		return fn(), os.clock() - t0
	end

	local function run(res, tag)
		local source = script.Parent.Parent:FindFirstChild(R.Module)
		local okReq, Relay = pcall(function()
			return source and require(source)
		end)
		Relay = okReq and type(Relay) == "table" and Relay or nil
		local api = Relay ~= nil
			and type(Relay.OnMessage) == "function"
			and type(Relay.FollowUserId) == "function"
			and type(Relay.Reset) == "function"
		h.check(res, "relay_run_api", api, true, api)
		if not api then
			return
		end
		local saved = {}
		for _, name in ATTRS do
			saved[name] = player:GetAttribute(name)
		end
		local fake = nil
		local ok, err = pcall(function()
			Relay.Reset()
			for _, name in ATTRS do
				player:SetAttribute(name, nil)
			end
			local me = player.UserId
			local myName = player.DisplayName

			-- Leg 1 is this player's: the banner, no flash
			player:SetAttribute("RelayHost", me)
			player:SetAttribute("RelayLegs", 3)
			player:SetAttribute("RelayLeg", 1)
			player:SetAttribute("RelayActive", me)
			player:SetAttribute("RelayState", "Running")
			Relay.OnMessage({ Kind = "Handoff", Leg = 1, Legs = 3, Player = me })
			frames(3)
			local banner, text = find(R.Banner), find(R.BannerText)
			local want = R.BannerFormat:format(1, 3, myName)
			h.check(res, tag .. "_banner_shown", banner ~= nil and drawn(banner), true, banner ~= nil and drawn(banner))
			h.check(
				res,
				tag .. "_banner_text",
				text and text.Text or "missing",
				want,
				text ~= nil and text.Text == want
			)
			if banner and drawn(banner) then
				judgeTexts(res, tag .. "_banner", banner)
				judgePlace(res, tag .. "_banner", banner)
			end
			local flash = find(R.Flash)
			h.check(res, tag .. "_flash_exists", flash ~= nil, true, flash ~= nil)
			h.check(
				res,
				tag .. "_no_flash_at_leg_1",
				flash ~= nil and drawn(flash),
				false,
				not (flash and drawn(flash))
			)
			h.check(res, tag .. "_follow_self_at_leg_1", Relay.FollowUserId(), me, Relay.FollowUserId() == me)

			-- No ghost while RelayState is set (4.54)
			local ghostSource = script.Parent.Parent:FindFirstChild("GhostRun")
			local okGhost, GhostRun = pcall(function()
				return ghostSource and require(ghostSource)
			end)
			if okGhost and type(GhostRun) == "table" then
				GhostRun.OnRaceEvent({
					Type = "Start",
					Track = 1,
					ServerStart = Workspace:GetServerTimeNow(),
					BestTime = 30,
				})
				frames(2)
				h.check(res, tag .. "_ghost_none_in_relay", GhostRun.Current() ~= nil, false, GhostRun.Current() == nil)
				-- a ghost already running goes when the relay starts
				player:SetAttribute("RelayState", nil)
				GhostRun.OnRaceEvent({
					Type = "Start",
					Track = 1,
					ServerStart = Workspace:GetServerTimeNow(),
					BestTime = 30,
				})
				frames(2)
				local had = GhostRun.Current() ~= nil
				player:SetAttribute("RelayState", "Running")
				frames(3)
				h.check(res, tag .. "_ghost_built_outside_relay", had, true, had)
				h.check(
					res,
					tag .. "_ghost_removed_by_relay",
					GhostRun.Current() ~= nil,
					false,
					GhostRun.Current() == nil
				)
				-- a player in a relay Lobby may still run solo from the pad: the ghost runs there (PR #48 review, lead
				-- 2026-12-16); only a running relay keeps it away
				player:SetAttribute("RelayState", "Lobby")
				frames(2)
				GhostRun.OnRaceEvent({
					Type = "Start",
					Track = 1,
					ServerStart = Workspace:GetServerTimeNow(),
					BestTime = 30,
				})
				frames(2)
				local inLobby = GhostRun.Current() ~= nil
				h.check(res, tag .. "_ghost_shown_in_lobby", inLobby, true, inLobby)
				player:SetAttribute("RelayState", "Running")
				frames(3)
				h.check(
					res,
					tag .. "_ghost_removed_when_running",
					GhostRun.Current() ~= nil,
					false,
					GhostRun.Current() == nil
				)
			else
				h.check(res, tag .. "_ghost_module", false, true, false)
			end

			-- The other player's drawn runner (a fake VisibleRunner with their Owner) at the hand-off
			fake = Instance.new("Model")
			fake.Name = "UiRelayRunFake"
			local torso = Instance.new("Part")
			torso.Name = "Torso"
			torso.Anchored, torso.CanCollide, torso.CanQuery, torso.CanTouch = true, false, false, false
			torso.Transparency = 1
			torso.Size = Vector3.new(2, 2, 1)
			local here = player.Character and player.Character:GetPivot().Position or Vector3.new(0, 50, 0)
			torso.CFrame = CFrame.new(here + Vector3.new(0, 0, 20))
			torso.Parent = fake
			fake.PrimaryPart = torso
			fake:SetAttribute("Owner", R.FakeUserId)
			fake.Parent = Workspace
			CollectionService:AddTag(fake, "VisibleRunner") -- RunnerVisual.TAG

			player:SetAttribute("RelayLeg", 2)
			player:SetAttribute("RelayActive", R.FakeUserId)
			local t0 = os.clock()
			Relay.OnMessage({ Kind = "Handoff", Leg = 2, Legs = 3, Player = R.FakeUserId })
			local shown, after = waitFor(R.Grace, function()
				local f = find(R.Flash)
				return f ~= nil and drawn(f)
			end)
			h.check(res, tag .. "_flash_shown_at_handoff", ("%.2f s"):format(after), "<= " .. R.Grace, shown)
			flash = find(R.Flash)
			local veilGui, veil = find(R.VeilGui), find(R.Veil)
			local active = {}
			for _, root in { flash, veilGui } do
				for _, d in root and root:GetDescendants() or {} do
					if d:IsA("GuiButton") or (d:IsA("GuiObject") and d.Active) then
						table.insert(active, d.Name)
					end
				end
				if root and root:IsA("GuiObject") and root.Active then
					table.insert(active, root.Name)
				end
			end
			h.check(res, tag .. "_flash_takes_no_input", table.concat(active, ","), "", #active == 0)
			-- the HAND-OFF! text: the text rules, inside the screen, over no HUD button (lead 2026-12-16)
			if flash and drawn(flash) then
				judgeTexts(res, tag .. "_flash", flash)
				judgePlace(res, tag .. "_flash", flash)
			end
			-- the veil: its own ScreenGui under every other ScreenGui, so it tints only the world (lead 2026-12-16)
			h.check(
				res,
				tag .. "_veil_gui_exists",
				veilGui ~= nil and veilGui:IsA("ScreenGui"),
				true,
				veilGui ~= nil and veilGui:IsA("ScreenGui")
			)
			if veilGui and veilGui:IsA("ScreenGui") then
				local above = {}
				for _, g in playerGui:GetChildren() do
					if g:IsA("ScreenGui") and g ~= veilGui and g.DisplayOrder <= veilGui.DisplayOrder then
						table.insert(above, ("%s %d"):format(g.Name, g.DisplayOrder))
					end
				end
				table.sort(above)
				h.check(res, tag .. "_veil_under_every_gui", table.concat(above, ","), "", #above == 0)
			end
			local MotionModule = script.Parent.Parent:FindFirstChild("UiMotion")
			local okMotion, UiMotion = pcall(require, MotionModule)
			local reduced = okMotion and type(UiMotion) == "table" and UiMotion.Reduced() or false
			local veilShown = veil ~= nil and drawn(veil)
			h.check(res, tag .. "_veil_shown_unless_reduced", veilShown, not reduced, veilShown == not reduced)
			text = find(R.BannerText)
			want = R.BannerFormat:format(2, 3, R.UnknownName)
			h.check(
				res,
				tag .. "_banner_text_leg_2",
				text and text.Text or "missing",
				want,
				text ~= nil and text.Text == want
			)
			local camera = Workspace.CurrentCamera
			local follows = waitFor(R.CameraFrames / 30, function()
				return camera ~= nil and camera.CameraSubject == torso
			end)
			h.check(
				res,
				tag .. "_camera_follows_active_runner",
				camera and camera.CameraSubject and camera.CameraSubject:GetFullName() or "none",
				torso:GetFullName(),
				follows
			)
			h.check(
				res,
				tag .. "_follow_user_id",
				Relay.FollowUserId(),
				R.FakeUserId,
				Relay.FollowUserId() == R.FakeUserId
			)
			local gone = waitFor(R.FlashSeconds + R.Grace + 1, function()
				local f = find(R.Flash)
				return not (f and drawn(f))
			end)
			local lasted = os.clock() - t0
			h.check(
				res,
				tag .. "_flash_gone_after_1s",
				("%.2f s"):format(lasted),
				"<= " .. (R.FlashSeconds + R.Grace),
				gone and lasted <= R.FlashSeconds + R.Grace + 0.1
			)
			h.check(
				res,
				tag .. "_flash_lasts_about_1s",
				("%.2f s"):format(lasted),
				">= " .. (R.FlashSeconds - R.Grace),
				lasted >= R.FlashSeconds - R.Grace
			)

			-- A skipped leg jumps (Handoff.Leg is the place in the leg order): LEG 3 of 3 straight after leg 1's runner
			player:SetAttribute("RelayLeg", 3)
			frames(2)
			text = find(R.BannerText)
			want = R.BannerFormat:format(3, 3, R.UnknownName)
			h.check(
				res,
				tag .. "_banner_text_skipped_leg",
				text and text.Text or "missing",
				want,
				text ~= nil and text.Text == want
			)

			-- This player is out (Stop, death or Leave) while the others run on: their Result carries Out = true (lead
			-- 2026-12-16 contract), and their banner and camera go back at once
			Relay.OnMessage({ Kind = "Result", Won = 1, Banked = 500, Lost = false, Out = true })
			frames(3)
			local outTitle = find(R.ResultTitle)
			h.check(
				res,
				tag .. "_result_title_out",
				outTitle and outTitle.Text or "missing",
				R.TitleOut,
				outTitle ~= nil and outTitle.Text == R.TitleOut
			)
			banner = find(R.Banner)
			h.check(
				res,
				tag .. "_banner_gone_when_out",
				banner ~= nil and drawn(banner),
				false,
				not (banner and drawn(banner))
			)
			h.check(res, tag .. "_follow_none_when_out", Relay.FollowUserId(), "nil", Relay.FollowUserId() == nil)
			local backOut = waitFor(R.CameraFrames / 30, function()
				return camera ~= nil and camera.CameraSubject ~= torso
			end)
			h.check(res, tag .. "_camera_back_when_out", backOut, true, backOut)
			-- The title comes from Out, never from the attribute order: an end Result with no Out while the attributes
			-- are still set is RELAY COMPLETE / RELAY LOST (lead 2026-12-16)
			Relay.OnMessage({ Kind = "Result", Won = 3, Banked = 900, Lost = false })
			frames(2)
			local endTitle = find(R.ResultTitle)
			h.check(
				res,
				tag .. "_end_result_with_attrs_complete",
				endTitle and endTitle.Text or "missing",
				R.TitleWon,
				endTitle ~= nil and endTitle.Text == R.TitleWon
			)
			Relay.OnMessage({ Kind = "Result", Won = 3, Banked = 900, Lost = true })
			frames(2)
			endTitle = find(R.ResultTitle)
			h.check(
				res,
				tag .. "_end_result_with_attrs_lost",
				endTitle and endTitle.Text or "missing",
				R.TitleLost,
				endTitle ~= nil and endTitle.Text == R.TitleLost
			)
			-- A track failure (Result.Failed, agent 3): RELAY ENDED; priority Out > Failed > Lost > Complete (lead
			-- 2026-12-16)
			for _, case in
				{
					{ "failed", { Failed = true }, R.TitleFailed },
					{ "failed_over_lost", { Failed = true, Lost = true }, R.TitleFailed },
					{ "out_over_failed", { Failed = true, Lost = true, Out = true }, R.TitleOut },
				}
			do
				local msg = { Kind = "Result", Won = 2, Banked = 300 }
				for k, v in case[2] do
					msg[k] = v
				end
				Relay.OnMessage(msg)
				frames(2)
				local t = find(R.ResultTitle)
				h.check(
					res,
					tag .. "_title_" .. case[1],
					t and t.Text or "missing",
					case[3],
					t ~= nil and t.Text == case[3]
				)
			end
			-- then the server clears the attributes
			for _, name in { "RelayState", "RelayHost", "RelayLeg", "RelayLegs", "RelayActive" } do
				player:SetAttribute(name, nil)
			end
			frames(3)
			banner = find(R.Banner)
			h.check(
				res,
				tag .. "_banner_gone_at_end",
				banner ~= nil and drawn(banner),
				false,
				not (banner and drawn(banner))
			)
			h.check(res, tag .. "_follow_none_at_end", Relay.FollowUserId(), "nil", Relay.FollowUserId() == nil)
			local back = waitFor(R.CameraFrames / 30, function()
				return camera ~= nil and camera.CameraSubject ~= torso
			end)
			h.check(
				res,
				tag .. "_camera_back_at_end",
				camera and camera.CameraSubject and camera.CameraSubject:GetFullName() or "none",
				"not the relay runner",
				back
			)
			-- the dim must be off before the card shows, so the dim check below is the card's doing (no panel open)
			Relay.Reset()
			local dimFree = waitFor(R.Grace, function()
				return not dimOn()
			end)
			h.check(res, tag .. "_dim_off_before_result", dimFree, true, dimFree)
			-- the relay over for everyone (attributes cleared first): a lost track
			Relay.OnMessage({ Kind = "Result", Won = 4, Banked = 12345, Lost = true })
			frames(3)
			local card = find(R.Result)
			h.check(res, tag .. "_result_shown", card ~= nil and drawn(card), true, card ~= nil and drawn(card))
			-- design doc 4.42 "Overlap and dim": the world dim shows for every popup, this card included (lead 2026-12-16)
			h.check(res, tag .. "_result_dims_world", dimOn(), true, dimOn())
			local title, won, banked = find(R.ResultTitle), find(R.ResultWon), find(R.ResultBanked)
			local HudFormat = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HudFormat"))
			h.check(
				res,
				tag .. "_result_title_lost",
				title and title.Text or "missing",
				R.TitleLost,
				title ~= nil and title.Text == R.TitleLost
			)
			want = R.WonFormat:format(4)
			h.check(res, tag .. "_result_won", won and won.Text or "missing", want, won ~= nil and won.Text == want)
			want = R.BankedFormat:format(HudFormat.MoneyText(12345))
			h.check(
				res,
				tag .. "_result_banked",
				banked and banked.Text or "missing",
				want,
				banked ~= nil and banked.Text == want
			)
			if card and drawn(card) then
				judgeTexts(res, tag .. "_result", card)
				judgePlace(res, tag .. "_result", card)
			end
			Relay.OnMessage({ Kind = "Result", Won = 2, Banked = 0, Lost = false })
			frames(2)
			title = find(R.ResultTitle)
			h.check(
				res,
				tag .. "_result_title_complete",
				title and title.Text or "missing",
				R.TitleWon,
				title ~= nil and title.Text == R.TitleWon
			)
			local hid, took = waitFor(R.ResultSeconds + R.Grace + 1, function()
				local c = find(R.Result)
				return not (c and drawn(c))
			end)
			-- the dim goes with the card (no panel is open in this scenario)
			local undimmed = waitFor(R.Grace, function()
				return not dimOn()
			end)
			h.check(res, tag .. "_dim_off_after_result", undimmed, true, undimmed)
			h.check(
				res,
				tag .. "_result_hides_by_itself",
				("%.2f s"):format(took),
				"<= " .. (R.ResultSeconds + R.Grace),
				hid and took <= R.ResultSeconds + R.Grace + 0.1
			)

			-- While RelayState is set, no LoserScreen and no TEAM EXHAUSTED toast: the relay card replaces them (lead
			-- 2026-12-16). Fed to the real handlers through their Studio seams; first outside a relay, so the seams
			-- are shown to work and the checks cannot pass for nothing.
			local raceSeam, runSeam = find(R.RaceEventSeam), find(R.RunEventSeam)
			h.check(
				res,
				tag .. "_race_event_seam",
				raceSeam ~= nil and raceSeam:IsA("BindableEvent"),
				true,
				raceSeam ~= nil and raceSeam:IsA("BindableEvent")
			)
			h.check(
				res,
				tag .. "_run_event_seam",
				runSeam ~= nil and runSeam:IsA("BindableEvent"),
				true,
				runSeam ~= nil and runSeam:IsA("BindableEvent")
			)
			-- the fake Stop below also clears NpcRacerView's NPC and the ghost: never run this section mid-race
			local racing = player:GetAttribute("AutoRacing") == true
			h.check(res, tag .. "_not_racing_for_seams", racing, false, not racing)
			if raceSeam and runSeam and not racing then
				local loser = find(R.LoserScreen)
				local lose = { Type = "Result", Result = "Lose", Track = 1, PlayerTime = 20, NpcTime = 18 }
				local function loserOn()
					return loser ~= nil and loser.Enabled == true
				end
				local function exhaustedOn()
					local t = find(R.TeamToast)
					return t ~= nil and drawn(t) and string.sub(t.Text, 1, #R.ExhaustedPrefix) == R.ExhaustedPrefix
				end
				-- outside a relay they show
				raceSeam:Fire(lose)
				runSeam:Fire({ Kind = "Exhausted", Banked = 10 })
				local shownLoser = waitFor(R.Grace, loserOn)
				local shownToast = waitFor(R.Grace, exhaustedOn)
				h.check(res, tag .. "_control_loser_shows_outside_relay", shownLoser, true, shownLoser)
				h.check(res, tag .. "_control_exhausted_shows_outside_relay", shownToast, true, shownToast)
				raceSeam:Fire({ Type = "Stop" }) -- hides the recap (NpcRacerView hideLoser)
				waitFor(R.Grace, function()
					return not loserOn()
				end)
				waitFor(4, function()
					return not exhaustedOn()
				end)
				-- while the relay runs they never show: the relay card replaces them
				player:SetAttribute("RelayState", "Running")
				frames(2)
				raceSeam:Fire(lose)
				runSeam:Fire({ Kind = "Exhausted", Banked = 10 })
				local anyLoser = waitFor(R.Grace, loserOn)
				local anyToast = waitFor(R.Grace, exhaustedOn)
				h.check(res, tag .. "_no_loser_screen_running", anyLoser, false, not anyLoser)
				h.check(res, tag .. "_no_exhausted_toast_running", anyToast, false, not anyToast)
				raceSeam:Fire({ Type = "Stop" })
				-- out with the card showing (the server cleared the attributes before the Result): still none
				player:SetAttribute("RelayState", nil)
				frames(2)
				Relay.OnMessage({ Kind = "Result", Won = 1, Banked = 10, Lost = false, Out = true })
				frames(2)
				raceSeam:Fire(lose)
				runSeam:Fire({ Kind = "Exhausted", Banked = 10 })
				anyLoser = waitFor(R.Grace, loserOn)
				anyToast = waitFor(R.Grace, exhaustedOn)
				h.check(res, tag .. "_no_loser_screen_out_card", anyLoser, false, not anyLoser)
				h.check(res, tag .. "_no_exhausted_toast_out_card", anyToast, false, not anyToast)
				raceSeam:Fire({ Type = "Stop" })
				Relay.Reset()
				frames(2)
				-- in a relay Lobby the player may still run solo: both show as outside a relay (PR #48 review)
				player:SetAttribute("RelayState", "Lobby")
				frames(2)
				raceSeam:Fire(lose)
				runSeam:Fire({ Kind = "Exhausted", Banked = 10 })
				anyLoser = waitFor(R.Grace, loserOn)
				anyToast = waitFor(R.Grace, exhaustedOn)
				h.check(res, tag .. "_loser_screen_shown_in_lobby", anyLoser, true, anyLoser)
				h.check(res, tag .. "_exhausted_toast_shown_in_lobby", anyToast, true, anyToast)
				raceSeam:Fire({ Type = "Stop" })
				waitFor(4, function()
					return not exhaustedOn()
				end)
				player:SetAttribute("RelayState", nil)
				frames(2)
			end
		end)
		h.check(res, tag .. "_completed", ok and "ok" or tostring(err), "ok", ok)
		if fake then
			fake:Destroy()
		end
		for _, name in ATTRS do
			player:SetAttribute(name, saved[name])
		end
		pcall(Relay.Reset)
	end

	function scenarios.ui_relay_run(res)
		run(res, "desktop")
	end

	function scenarios.ui_relay_run_phone(res)
		local camera = Workspace.CurrentCamera
		local height = camera and camera.ViewportSize.Y or 0
		-- judged only at a phone-height game view (ui-tester resizes the real view), as ui_ascension_phone
		h.check(
			res,
			"state_missing_phone_viewport",
			height,
			"<= " .. R.PhoneMaxHeight,
			height > 0 and height <= R.PhoneMaxHeight
		)
		if height > R.PhoneMaxHeight then
			return
		end
		run(res, "phone")
	end

	return { Scenarios = scenarios }
end

return Module
