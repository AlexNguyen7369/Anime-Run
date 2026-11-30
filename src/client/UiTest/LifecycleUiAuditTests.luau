--!nonstrict
-- BRIEF: the 2026-11-29 lifecycle audit's client findings, written RED FIRST by test-writer. Not registered yet (the
-- UiScenarios / UiSpec registries are shared); see the registration note at the end of this header.
--   LC-11 (Client/ShopUi): Redeem sets Active = false, then calls RedeemCode:InvokeServer with no pcall. A call that throws
--     never puts Active back: the button is dead until rejoin. Click `shop_redeem_recovers_after_error`: Before swaps the
--     RedeemCode remote, on this client only, for a BindableFunction of the same name (InvokeServer is not a member, so the
--     handler's call throws), and puts the real one back after the checks. After condition
--     `shop_redeem_recovers_after_error`: Redeem is Active again and Status shows a reply.
--   LC-12 (Client/RunnerView): stepAll steps every view with no isolation inside the RunnerView render step, and the camera
--     follow runs after it. Scenario `ui_runner_view_isolates_bad_rig`: a client-local RunnerRig whose RunRoute folder holds
--     a StringValue waypoint makes RunnerVisual.RouteOf feed a string to PathDriver.Arc, which throws on every frame. The
--     camera subject, set away from the local runner, must come back to it. No live server data throws today (the server
--     publishes packed routes, attribute Chunks and StringValues "x,y,z;" that RouteOf decodes, audit PERF-10; the
--     injected folder has no Chunks, so RouteOf reads it in the per-waypoint Vector3Value format), so this guards the
--     isolation; the injected rig makes it red until the isolation lands.
-- h: check, find, player, requestSetup (UiScenarios' helpers). Returns { Scenarios, After, Clicks }.
-- Registration (for the owner of UiScenarios / UiSpec):
--   UiScenarios, after the UiFeedbackChecks block:
--     local lifecycleUi = require(script.Parent.LifecycleUiAuditTests).Build({ check = check, find = findPath, player = player, requestSetup = UiScenarios.RequestSetup })
--     for name, fn in lifecycleUi.Scenarios do S[name] = fn end
--     for cond, fn in lifecycleUi.After do access.After[cond] = fn end
--   UiScenarios.Needs: ui_runner_view_isolates_bad_rig = { "auto_racing" }
--   UiSpec.Clicks: append the entry of LifecycleUiAuditTests.Click (after shop_redeem_invalid_code; build its Prepare
--     with only("ShopUi/Backdrop") plus the fields below), and add the scenario
--     name to UiScenarios.Names.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Lifecycle = {}

local REDEEM = "ShopUi/Backdrop/Panel/Items/Codes/**/Redeem"
local STATUS = "ShopUi/Backdrop/Panel/Items/Codes/**/Status"
local INPUT = "ShopUi/Backdrop/Panel/Items/Codes/**/Input"
local HELD_NAME = "RedeemCode_UiTestHeld"
local BAD_ROUTE = "UiTestLifecycleBadRoute"

local function waitFor(seconds, done)
	local deadline = os.clock() + seconds
	while not done() and os.clock() < deadline do
		task.wait()
	end
	return done() == true
end

-- Swaps Remotes.RedeemCode for a throwing stand-in on this client only. Returns the undo.
function Lifecycle.BreakRedeem()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local real = remotes and remotes:FindFirstChild("RedeemCode")
	if not real then
		return function() end
	end
	real.Name = HELD_NAME -- a local rename: never replicated, the server keeps its remote
	local fake = Instance.new("BindableFunction") -- no InvokeServer: ShopUi's call throws
	fake.Name = "RedeemCode"
	fake.Parent = remotes
	return function()
		fake:Destroy()
		real.Name = "RedeemCode"
	end
end

-- UiSpec.Clicks entry (Prepare.Before runs on this client before the click; what it returns runs after the checks).
Lifecycle.Click = {
	Id = "shop_redeem_recovers_after_error",
	Gui = "ShopUi",
	Path = "Backdrop/Panel/Items/Codes/**/Redeem",
	Prepare = {
		Open = { "ShopUi/Backdrop" },
		ScrollIntoView = true,
		TargetActive = true,
		SetText = { [INPUT] = "UITEST-LIFECYCLE", [STATUS] = "" },
		Before = Lifecycle.BreakRedeem,
	},
	Expect = {
		Panels = { ["ShopUi/Backdrop"] = true },
		Remote = false, -- the stand-in is not a remote: nothing reaches the server
		After = { "shop_redeem_recovers_after_error" },
	},
}

function Lifecycle.Build(h)
	local scenarios, after = {}, {}

	after.shop_redeem_recovers_after_error = function(res)
		local redeem = h.find(REDEEM)
		local status = h.find(STATUS)
		h.check(res, "redeem_found", redeem and redeem.ClassName, "TextButton", redeem ~= nil)
		local active = waitFor(1, function()
			return redeem ~= nil and redeem.Active == true
		end)
		h.check(res, "redeem_active_after_error", redeem and redeem.Active, true, active)
		local text = status and status.Text or "missing"
		h.check(res, "redeem_status_after_error", text, "a reply (not blank)", status ~= nil and text ~= "")
	end

	scenarios.ui_runner_view_isolates_bad_rig = function()
		local res = { scenario = "ui_runner_view_isolates_bad_rig", pass = true, checks = {} }
		local player = h.player
		if player:GetAttribute("AutoRacing") ~= true and h.requestSetup then
			h.requestSetup("auto_racing")
		end
		local RunnerVisual = require(script.Parent.Parent:WaitForChild("RunnerVisual"))
		local mine = waitFor(5, function()
			return player:GetAttribute("AutoRacing") == true and RunnerVisual.LocalRunner() ~= nil
		end)
		h.check(res, "fixture_local_runner", mine, true, mine)
		local camera = Workspace.CurrentCamera
		local torso = mine and RunnerVisual.LocalRunner().PrimaryPart
		local onRunner = waitFor(2, function()
			return camera.CameraSubject == torso
		end)
		h.check(res, "fixture_camera_on_runner", onRunner, true, onRunner)
		if not (mine and torso and onRunner) then
			return res
		end
		-- A malformed route: Count 2, waypoint "2" is not a Vector3Value
		local routes = ReplicatedStorage:FindFirstChild("RunRoutes")
		local madeRoutes = false
		if not routes then
			routes = Instance.new("Folder")
			routes.Name = "RunRoutes"
			routes.Parent = ReplicatedStorage
			madeRoutes = true
		end
		local folder = Instance.new("Folder")
		folder.Name = BAD_ROUTE
		folder:SetAttribute("Count", 2)
		local first = Instance.new("Vector3Value")
		first.Name, first.Value, first.Parent = "1", torso.Position + Vector3.new(0, 0, 50), folder
		local second = Instance.new("StringValue")
		second.Name, second.Parent = "2", folder
		folder.Parent = routes
		local rig = Instance.new("Model")
		rig.Name = "UiTestLifecycleBadRig"
		local part = Instance.new("Part")
		part.Name, part.Anchored, part.CanCollide, part.Transparency = "Torso", true, false, 1
		part.CFrame = torso.CFrame + Vector3.new(0, 0, 50)
		part.Parent = rig
		rig.PrimaryPart = part
		rig:SetAttribute("Owner", 0) -- nobody's: another player's runner
		rig:SetAttribute("RunRoute", BAD_ROUTE)
		rig:SetAttribute("RunDistance", 0)
		rig:SetAttribute("RunSpeed", 10)
		rig.Parent = Workspace
		CollectionService:AddTag(rig, "RunnerRig") -- Server/RunnerService.RUNNER_TAG, client-local tag
		local ok, err = pcall(function()
			task.wait(0.3)
			-- Something else took the camera; RunnerView's follow must take it back while the bad rig is around
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			camera.CameraSubject = humanoid
			local back = waitFor(1, function()
				return camera.CameraSubject == torso
			end)
			h.check(res, "camera_follows_runner_despite_bad_rig", back, true, back)
		end)
		h.check(res, "bad_rig_no_error", ok and 1 or tostring(err), 1, ok)
		rig:Destroy()
		folder:Destroy()
		if madeRoutes then
			routes:Destroy()
		end
		waitFor(1, function()
			return camera.CameraSubject == torso or player:GetAttribute("AutoRacing") ~= true
		end)
		return res
	end

	return { Scenarios = scenarios, After = after, Clicks = { Lifecycle.Click } }
end

return Lifecycle
