--!nonstrict
-- ui_tagin_primarypart (docs/BUGS.md first-tag-in-camera-on-avatar, lead 2026-12-21). The server fixture
-- tagin_primarypart starts an auto run on a Team of two characters with uploaded models whose slot 1 tires in about
-- 2 s. The first tag-in (RunSlot 2) sets EquippedCharacter, and Server/RunnerService.ApplyCharacter re-skins the
-- server rig: RunnerFactory.Restyle swaps in a new Torso and moves the Model's PrimaryPart to it. On this client the
-- replicated rig must then have PrimaryPart = its Torso (the report: nil after the first tag-in).
--   tagin_fixture_ready         the fixture published its Team (UiTestTagInIds) and the run started
--   tagin_happened              RunSlot became 2 within TAGIN_WAIT
--   tagin_torso_swapped         the rig's Torso is a new instance after the tag-in (the swap path really ran)
--   tagin_rig_primary_is_torso  within SETTLE of the tag-in the rig's PrimaryPart is its (new) Torso
--   tagin_rig_primary_holds     and still is HOLD later
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local M = {}

local READY_WAIT = 15 -- s for the fixture's run to start
local TAGIN_WAIT = 30 -- s for slot 1 to tire (2 s of running, plus the walk to the start)
local SETTLE = 1.5 -- s after RunSlot 2 for the re-skin to replicate
local HOLD = 3 -- s later, checked again

local function waitUntil(seconds, fn)
	local deadline = os.clock() + seconds
	while os.clock() < deadline do
		local v = fn()
		if v then
			return v
		end
		task.wait(0.05)
	end
	return fn()
end

function M.Build(h)
	local check = h.check
	local player = Players.LocalPlayer
	local scenarios = {}

	-- The server's rig for this player (Server/RunnerService names it Runner_<Name>); never the drawn copy (_Visible).
	local function rig()
		local m = Workspace:FindFirstChild("Runner_" .. player.Name)
		return m and m:IsA("Model") and m or nil
	end

	local function describe(m)
		if not m then
			return "no rig"
		end
		local torso = m:FindFirstChild("Torso")
		return ("PrimaryPart=%s Torso=%s same=%s"):format(
			m.PrimaryPart and m.PrimaryPart:GetFullName() or "nil",
			torso and torso.ClassName or "nil",
			tostring(torso ~= nil and m.PrimaryPart == torso)
		)
	end

	function scenarios.ui_tagin_primarypart(res)
		local ready = waitUntil(READY_WAIT, function()
			return player:GetAttribute("UiTestTagInIds") ~= nil
				and player:GetAttribute("AutoRacing") == true
				and rig() ~= nil
		end)
		check(res, "tagin_fixture_ready", ready and true or false, true, ready and true or false)
		if not ready then
			return
		end
		local slotOne = waitUntil(READY_WAIT, function()
			local slot = player:GetAttribute("RunSlot")
			return slot == nil or slot == 1
		end)
		local before = rig()
		local torsoBefore = before and before:FindFirstChild("Torso")
		local tagged = waitUntil(TAGIN_WAIT, function()
			return player:GetAttribute("RunSlot") == 2
		end)
		check(
			res,
			"tagin_happened",
			("RunSlot=%s (slot 1 seen %s)"):format(tostring(player:GetAttribute("RunSlot")), tostring(slotOne)),
			"RunSlot=2",
			tagged == true
		)
		if not tagged then
			return
		end
		local swapped = waitUntil(SETTLE, function()
			local m = rig()
			local torso = m and m:FindFirstChild("Torso")
			return torso ~= nil and torso ~= torsoBefore
		end)
		check(res, "tagin_torso_swapped", swapped and true or false, true, swapped and true or false)
		local good = waitUntil(SETTLE, function()
			local m = rig()
			local torso = m and m:FindFirstChild("Torso")
			return torso ~= nil and m.PrimaryPart == torso
		end)
		check(res, "tagin_rig_primary_is_torso", describe(rig()), "same=true", good and true or false)
		task.wait(HOLD)
		local m = rig()
		local torso = m and m:FindFirstChild("Torso")
		local holds = torso ~= nil and m.PrimaryPart == torso
		check(res, "tagin_rig_primary_holds", describe(m), "same=true", holds)
	end

	return {
		Scenarios = scenarios,
		Names = { "ui_tagin_primarypart" },
	}
end

return M
