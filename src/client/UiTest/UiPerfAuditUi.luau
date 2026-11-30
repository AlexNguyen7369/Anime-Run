--!nonstrict
-- Performance audit 2026-11-29, client costs (docs/audit/2026-11-29/performance.md PERF-01, 07, 08, 09), written red
-- first. Studio only. A threshold with a doc citation is the doc's; one marked "proposed" is the audit's, awaiting the
-- owner. Everything here is local to this client (fixture folders, rigs and parts it makes and removes itself).
--   ui_perf_route_build: Client/RunnerVisual.RouteOf on a route of 4,274 and 8,548 waypoints (World 1's live count) and on
--     one still arriving (PERF-01). Offline twin: tools/lune/perf_budget.luau ROUTE.
--   ui_perf_edge_haze_reduced: World 2, on Track 8: REDUCED EFFECTS thins the band-edge fog (PERF-07). Offline twin:
--     biome_harness PERF EDGE LAYERS.
--   ui_perf_stream_churn: parenting 4,000 parts to Workspace costs about what it costs under a WorldModel, i.e. no
--     script hook runs per instance entering or leaving Workspace (PERF-08). A measurement: run it with Studio in front.
--   After conditions of the sound_off click (lead 2026-11-30, PERF-08): stream_hook_cheap_muted (the same churn while
--     the SOUND toggle mutes) and mute_no_game_hook (a Sound made while muted deep in Workspace or ReplicatedStorage is
--     left alone: no whole-game or whole-Workspace descendant hook).
--   ui_perf_far_runner: a drawn runner 3,000 studs from the camera (past StreamingTargetRadius 1,024 plus
--     StreamingMinRadius 256, BIOME_ENVIRONMENT_SPEC.md:703) is not posed every frame; a near one still is (PERF-09).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))

local Module = {}

Module.Names = {
	"ui_perf_route_build",
	"ui_perf_edge_haze_reduced",
	"ui_perf_stream_churn",
	"ui_perf_far_runner",
}

local Perf = {
	RouteFull = 8548, -- World 1's live route (audit census)
	RouteScaling = 3, -- proposed: a linear build doubles with n (2); the quadratic lookup gives 4 or more
	RoutePartialSeconds = 0.002, -- proposed: 200 calls on an arriving route, 10 us each (an attribute and a count)
	RoutePartialHave = 8000,
	HazeTrack = 8, -- World 2's largest band (audit: 44 panels, 396 fog parts)
	HazeReducedShare = 1 / 3, -- proposed: 3 of 9 layers (biome_harness PERF EDGE LAYERS)
	HazeWait = 8, -- s for the zone's band to build
	ChurnParts = 4000,
	ChurnRounds = 10,
	StreamHookRatio = 1.5, -- proposed: Workspace at most 1.5 x a WorldModel's median, plus 1 ms
	StreamHookSlack = 0.001,
	HookProbeVolume = 0.5, -- mute_no_game_hook's own Sounds (not a game value)
	FarStuds = 3000,
	NearStuds = 60,
	SampleSeconds = 2,
	FarPoseWrites = 2, -- proposed: a copy that cannot be on screen needs no pose
	NearPoseShare = 0.9, -- a near copy keeps one pose per render frame (ui_run_visual pos_no_pop)
	CopyWait = 5, -- s for RunnerView to draw a fixture rig
	RigSource = "leaf_hero", -- a starter's model: loaded in every world (UiLateModels)
}
Module.Perf = Perf

local function median(list)
	local s = table.clone(list)
	table.sort(s)
	return s[math.ceil(#s / 2)]
end

local function waitUntil(fn, seconds)
	local deadline = os.clock() + seconds
	while not fn() and os.clock() < deadline do
		task.wait(0.05)
	end
	return fn()
end

-- A route folder as Server/RaceService.routeName publishes it (contract RunRoute), local to this client. `have`: how
-- many children have arrived (default all).
local made = 0
local function localRoute(root, wps, have)
	made += 1
	local folder = Instance.new("Folder")
	folder.Name = "UiPerfRoute" .. made
	folder:SetAttribute("Count", #wps)
	for i = 1, have or #wps do
		local v = Instance.new("Vector3Value")
		v.Name = tostring(i)
		v.Value = wps[i]
		v.Parent = folder
	end
	folder.Parent = root
	return folder
end

local function line(from, step, n)
	local wps = table.create(n)
	for i = 1, n do
		wps[i] = from + step * (i - 1)
	end
	return wps
end

function Module.Build(h)
	local scenarios = {}
	local player = Players.LocalPlayer

	-- PERF-01. Today RouteOf calls FindFirstChild(tostring(i)) for i = 1..n (n^2/2 name compares) and copies every child
	-- (#GetChildren) on each call while the route arrives, so the ratio is about 4 and the partial calls about 1 ms each.
	function scenarios.ui_perf_route_build(res)
		local RunnerVisual = require(script.Parent.Parent.RunnerVisual)
		local root = ReplicatedStorage:WaitForChild("RunRoutes", 10)
		h.check(res, "run_routes_present", root ~= nil, true, root ~= nil)
		if not root then
			return
		end
		local folders = {}
		local ok, err = pcall(function()
			local function best(n)
				local t = math.huge
				for _ = 1, 3 do -- best of 3, each a fresh name (RouteOf caches by name)
					local f = localRoute(root, line(Vector3.new(0, -400, 0), Vector3.new(0, 0, -4), n))
					table.insert(folders, f)
					local t0 = os.clock()
					local got = RunnerVisual.RouteOf(f.Name)
					t = math.min(t, os.clock() - t0)
					h.check(res, "route_complete_" .. n, got and #got.Wps or 0, n, got ~= nil and #got.Wps == n)
				end
				return t
			end
			local half, full = best(Perf.RouteFull // 2), best(Perf.RouteFull)
			local ratio = full / math.max(half, 1e-6)
			h.check(res, "route_build_linear", ratio, Perf.RouteScaling, ratio <= Perf.RouteScaling)
			local partial = localRoute(
				root,
				line(Vector3.new(0, -400, 0), Vector3.new(0, 0, -4), Perf.RouteFull),
				Perf.RoutePartialHave
			)
			table.insert(folders, partial)
			local t0 = os.clock()
			for _ = 1, 200 do
				RunnerVisual.RouteOf(partial.Name)
			end
			local spent = os.clock() - t0
			h.check(res, "route_partial_cheap", spent, Perf.RoutePartialSeconds, spent <= Perf.RoutePartialSeconds)
		end)
		for _, f in folders do
			f:Destroy()
		end
		h.check(res, "route_build_ran", ok and "ok" or tostring(err), "ok", ok)
	end

	-- PERF-07. Today Client/EdgeHaze builds EdgeHaze.Layers() (9) per panel and never reads ReduceEffects, so the count
	-- stays the same when it turns on.
	function scenarios.ui_perf_edge_haze_reduced(res)
		if WorldConfig.Id ~= 2 then
			h.check(res, "edge_haze_world2_only", WorldConfig.Id, 2, true) -- World 1 has no band (EdgeHaze.Enabled)
			return
		end
		local Env = require(Shared:WaitForChild("BiomeEnvironment"))
		local character = player.Character
		local hrp = character and character:FindFirstChild("HumanoidRootPart")
		local text = ReplicatedStorage:GetAttribute("BiomeZone_" .. Perf.HazeTrack)
		h.check(
			res,
			"haze_fixture_ready",
			hrp ~= nil and type(text) == "string",
			true,
			hrp ~= nil and type(text) == "string"
		)
		if not (hrp and type(text) == "string") then
			return
		end
		local pts = {}
		for x, z in string.gmatch(text, "([^,;]+),([^;]+)") do
			table.insert(pts, Vector3.new(tonumber(x), 12, tonumber(z)))
		end
		local holder = Workspace:FindFirstChild("EdgeHaze")
		local back, anchored = character:GetPivot(), hrp.Anchored
		local reduce = player:GetAttribute("ReduceEffects")
		local ok, err = pcall(function()
			hrp.Anchored = true
			character:PivotTo(CFrame.new(pts[math.max(1, #pts // 2)]))
			local reached = waitUntil(function()
				holder = holder or Workspace:FindFirstChild("EdgeHaze")
				return Env.CurrentZone == Perf.HazeTrack and holder ~= nil and #holder:GetChildren() > 0
			end, Perf.HazeWait)
			h.check(res, "haze_zone_reached", Env.CurrentZone, Perf.HazeTrack, reached == true)
			if not reached then
				return
			end
			task.wait(1) -- the band is built over a few frames (a yield every 20 panels)
			local before = #holder:GetChildren()
			player:SetAttribute("ReduceEffects", true)
			task.wait(1.5)
			local after = #holder:GetChildren()
			local limit = math.ceil(before * Perf.HazeReducedShare)
			h.check(res, "edge_haze_reduced", after, limit, after <= limit)
		end)
		player:SetAttribute("ReduceEffects", reduce)
		character:PivotTo(back)
		hrp.Anchored = anchored
		h.check(res, "haze_ran", ok and "ok" or tostring(err), "ok", ok)
	end

	-- PERF-08: median seconds of parenting ChurnParts parts to Workspace and back, and the same under a WorldModel.
	local function measureChurn()
		local function folderOf()
			local f = Instance.new("Folder")
			f.Name = "UiPerfChurn"
			for i = 1, Perf.ChurnParts do
				local p = Instance.new("Part")
				p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, false, false, false
				p.Size = Vector3.new(1, 1, 1)
				p.CFrame = CFrame.new(i % 64 * 2, -800, i // 64 * 2)
				p.Parent = f
			end
			return f
		end
		local model = Instance.new("WorldModel")
		model.Name = "UiPerfChurnWorld"
		model.Parent = ReplicatedStorage
		local a, b = folderOf(), folderOf()
		local function timed(fn) -- the deferred handlers queued by fn run before this thread resumes
			local thread = coroutine.running()
			local t0 = os.clock()
			fn()
			task.defer(thread)
			coroutine.yield()
			return os.clock() - t0
		end
		local inWs, inModel = {}, {}
		local ok, err = pcall(function()
			for _ = 1, Perf.ChurnRounds do
				table.insert(inWs, timed(function()
					a.Parent = Workspace
				end) + timed(function()
					a.Parent = nil
				end))
				table.insert(inModel, timed(function()
					b.Parent = model
				end) + timed(function()
					b.Parent = nil
				end))
			end
		end)
		a:Destroy()
		b:Destroy()
		model:Destroy()
		if not ok then
			return false, err
		end
		return true, median(inWs), median(inModel)
	end

	-- PERF-08. Today Client/SidekickUi connects workspace.DescendantAdded and DescendantRemoving for the session, so
	-- every part entering or leaving Workspace resumes two Luau handlers (8,000 a round here); a WorldModel gets none.
	function scenarios.ui_perf_stream_churn(res)
		local ok, ws, wm = measureChurn()
		h.check(res, "churn_ran", ok and "ok" or tostring(ws), "ok", ok)
		if not ok then
			return
		end
		local limit = Perf.StreamHookRatio * wm + Perf.StreamHookSlack
		h.check(res, "stream_hook_cheap", ws, limit, ws <= limit)
	end

	-- After conditions of the sound_off click (UiSpec.Clicks), so they run with the session MUTED. Lead's order
	-- 2026-11-30 (audit PERF-08 class): the SOUND toggle mutes without a whole-game or whole-Workspace DescendantAdded
	-- hook. Budget: design doc 7 "Performance budgets", streaming hook (approved by the owner 2026-11-30): a workspace
	-- stream-in costs at most 1.5x the same stream with no hook plus 1 ms.
	-- Red today: RacerUiController connects game.DescendantAdded (applySound) while muted, so every part here resumes
	-- a Luau handler, and it zeroes the Volume of any new Sound anywhere in the game.
	local after = {}
	-- Measured: the churn of ui_perf_stream_churn, same parts, rounds and limit, while muted.
	after.stream_hook_cheap_muted = function(res)
		local ok, ws, wm = measureChurn()
		h.check(res, "churn_muted_ran", ok and "ok" or tostring(ws), "ok", ok)
		if not ok then
			return
		end
		local limit = Perf.StreamHookRatio * wm + Perf.StreamHookSlack
		h.check(res, "stream_hook_cheap_muted", ws, limit, ws <= limit)
	end
	-- Structural: no handler can reach a Sound made while muted deep inside a plain Workspace folder (not a character,
	-- not SoundService, not PlayerGui) or inside ReplicatedStorage, short of a descendant hook on Workspace or on the
	-- whole game. Such a Sound with no SoundGroup must keep its Volume and SoundGroup untouched. (Roblox cannot list a
	-- signal's connections; this is the one observable trace of the hook.) Limit: Volume exactly as set, SoundGroup nil.
	after.mute_no_game_hook = function(res)
		local madeHere = {}
		local probes = {}
		for _, root in { Workspace, ReplicatedStorage } do
			local folder = Instance.new("Folder")
			folder.Name = "UiPerfMuteHookProbe"
			local holder = folder
			if root == Workspace then
				holder = Instance.new("Part")
				holder.Anchored, holder.CanCollide, holder.CanQuery, holder.CanTouch = true, false, false, false
				holder.Transparency = 1
				holder.CFrame = CFrame.new(0, -900, 0)
				holder.Parent = folder
			end
			folder.Parent = root
			table.insert(madeHere, folder)
			local sound = Instance.new("Sound")
			sound.Name = "UiPerfMuteHookProbe"
			sound.Volume = Perf.HookProbeVolume
			sound.Parent = holder
			table.insert(probes, sound)
		end
		task.wait(0.2) -- deferred handlers run before this resumes
		local wrong = {}
		for _, sound in probes do
			if math.abs(sound.Volume - Perf.HookProbeVolume) > 1e-6 or sound.SoundGroup ~= nil then
				table.insert(
					wrong,
					("%s: Volume %s SoundGroup %s, want %s and nil"):format(
						sound:GetFullName(),
						sound.Volume,
						sound.SoundGroup and sound.SoundGroup:GetFullName() or "nil",
						Perf.HookProbeVolume
					)
				)
			end
		end
		for _, f in madeHere do
			f:Destroy()
		end
		h.check(
			res,
			"mute_no_game_hook",
			#wrong == 0 and "untouched" or table.concat(wrong, "; "),
			"untouched",
			#wrong == 0
		)
	end

	-- PERF-09. Today Client/RunnerView has FAR_STUDS = math.huge, so stepAll poses every copy every render step
	-- wherever it is: the far copy's Torso gets one CFrame write a frame (about 120 in 2 s).
	function scenarios.ui_perf_far_runner(res)
		local RunnerFactory = require(Shared:WaitForChild("RunnerFactory"))
		local root = ReplicatedStorage:WaitForChild("RunRoutes", 10)
		local camera = Workspace.CurrentCamera
		h.check(res, "far_fixture_ready", root ~= nil and camera ~= nil, true, root ~= nil and camera ~= nil)
		if not (root and camera) then
			return
		end
		local eye = camera.CFrame.Position
		local made_ = {}
		local ok, err = pcall(function()
			local function rig(name, at)
				local route = localRoute(root, { at, at + Vector3.new(0, 0, -2000) })
				table.insert(made_, route)
				local model = RunnerFactory.build(Perf.RigSource)
				table.insert(made_, model)
				model.Name = name
				model:SetAttribute("Owner", -1) -- nobody's: RunnerView draws it as another player's runner
				model:SetAttribute("RunRoute", route.Name)
				model:SetAttribute("RunDistance", 0)
				model:SetAttribute("RunSpeed", 40)
				model:PivotTo(CFrame.new(at))
				model.Parent = Workspace
				CollectionService:AddTag(model, "RunnerRig") -- Server/RunnerService.RUNNER_TAG
				return model
			end
			rig("UiPerfFarRig", eye + Vector3.new(Perf.FarStuds, -eye.Y + 5, 0))
			rig("UiPerfNearRig", eye + Vector3.new(0, -eye.Y + 5, -Perf.NearStuds))
			local function torso(name)
				local copy = Workspace:FindFirstChild(name .. "_Visible")
				return copy and copy:FindFirstChild("Torso")
			end
			local drawn = waitUntil(function()
				return torso("UiPerfFarRig") ~= nil and torso("UiPerfNearRig") ~= nil
			end, Perf.CopyWait)
			h.check(res, "fixture_copies_drawn", drawn == true, true, drawn == true)
			if not drawn then
				return
			end
			task.wait(0.5) -- past the first pose and any rebuild
			local far, near, frames = 0, 0, 0
			local farTorso, nearTorso = torso("UiPerfFarRig"), torso("UiPerfNearRig")
			local c1 = farTorso:GetPropertyChangedSignal("CFrame"):Connect(function()
				far += 1
			end)
			local c2 = nearTorso:GetPropertyChangedSignal("CFrame"):Connect(function()
				near += 1
			end)
			local c3 = RunService.RenderStepped:Connect(function()
				frames += 1
			end)
			task.wait(Perf.SampleSeconds)
			c1:Disconnect()
			c2:Disconnect()
			c3:Disconnect()
			h.check(res, "far_runner_idle", far, Perf.FarPoseWrites, far <= Perf.FarPoseWrites)
			local want = math.floor(Perf.NearPoseShare * frames)
			h.check(res, "near_runner_posed", near, want, near >= want)
		end)
		for i = #made_, 1, -1 do
			made_[i]:Destroy()
		end
		h.check(res, "far_runner_ran", ok and "ok" or tostring(err), "ok", ok)
	end

	return { Scenarios = scenarios, After = after, Names = Module.Names }
end

return Module
