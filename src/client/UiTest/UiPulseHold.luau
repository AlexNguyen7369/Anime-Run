--!nonstrict
-- ui_pulse_hold: the Studio seam ui_layout measures under (UiMotion.HOLD_PULSES, the LocalPlayer attribute
-- UiTestHoldPulses). A running UiMotion.Pulse rests at its start value while the hold is set and runs again after,
-- so the engine is measured with every pulse scale at 1, as the layout model counts UiSpec.TransientScales (lead's
-- Studio run 2026-12-09: the Bosses button's PulseScale at 1.0-1.02 broke layout_model_matches_engine_rebirth_open).
-- Uses its own ScreenGui and pulse, so it does not need a boss event; the real Bosses button is judged too when it
-- pulses at the time.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Module = {}

local function frames(n)
	for _ = 1, n do
		RunService.RenderStepped:Wait()
	end
end

-- Waits up to `seconds` for `test()`; returns whether it held.
local function waitFor(seconds, test)
	local deadline = os.clock() + seconds
	repeat
		if test() then
			return true
		end
		RunService.RenderStepped:Wait()
	until os.clock() > deadline
	return test()
end

-- h: check
function Module.Build(h)
	local scenarios = {}
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local UiMotion = require(script.Parent.Parent:WaitForChild("UiMotion"))

	function scenarios.ui_pulse_hold(res)
		local before = player:GetAttribute(UiMotion.HOLD_PULSES)
		player:SetAttribute(UiMotion.HOLD_PULSES, nil)
		local gui = Instance.new("ScreenGui")
		gui.Name = "UiTestPulseHold"
		local frame = Instance.new("Frame")
		frame.Size = UDim2.fromOffset(40, 40)
		frame.BackgroundTransparency = 1
		frame.Parent = gui
		local scale = Instance.new("UIScale")
		scale.Name = "PulseScale"
		scale.Parent = frame
		gui.Parent = playerGui
		local stop
		local ok, err = pcall(function()
			-- a reduced-motion session never pulses: nothing to hold, so the check can not be judged
			local reduced = UiMotion.Reduced()
			h.check(res, "motion_not_reduced", reduced, false, not reduced)
			if reduced then
				return
			end
			stop = UiMotion.Pulse(scale, { Scale = 1.2 }, 0.4)
			local runs = waitFor(2, function()
				return scale.Scale > 1.01
			end)
			h.check(res, "pulse_runs", scale.Scale, "> 1.01", runs)
			-- held: at its start value at once, and it stays there while the pulse would run
			player:SetAttribute(UiMotion.HOLD_PULSES, true)
			frames(2)
			h.check(res, "held_at_rest", scale.Scale, 1, scale.Scale == 1)
			local drift = 0
			local deadline = os.clock() + 0.8 -- two pulse periods
			while os.clock() < deadline do
				drift = math.max(drift, math.abs(scale.Scale - 1))
				RunService.RenderStepped:Wait()
			end
			h.check(res, "held_through_two_periods", drift, 0, drift == 0)
			-- the real Bosses button, when an event makes it pulse right now
			local real = playerGui:FindFirstChild("PulseScale", true)
			if real and real ~= scale and real:IsA("UIScale") then
				h.check(res, "real_pulse_held_" .. real.Parent.Name, real.Scale, 1, math.abs(real.Scale - 1) < 1e-3)
			end
			-- released: it runs again
			player:SetAttribute(UiMotion.HOLD_PULSES, nil)
			local again = waitFor(2, function()
				return scale.Scale > 1.01
			end)
			h.check(res, "runs_after_release", scale.Scale, "> 1.01", again)
		end)
		h.check(res, "ran_without_error", ok and "ok" or tostring(err), "ok", ok)
		if stop then
			stop()
		end
		gui:Destroy()
		player:SetAttribute(UiMotion.HOLD_PULSES, before)
	end

	return { Scenarios = scenarios }
end

return Module
