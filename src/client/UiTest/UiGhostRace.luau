--!nonstrict
-- ui_ghost_race: design doc 4.54 Ghost races, docs/GHOST_RACE_SPEC.md. Drives Client/GhostRun with fake NpcRace events
-- (no remote is fired and no race is run): a Start with a best time builds the see-through ghost of the local runner, a
-- Start without one builds none, the GHOST setting (LocalPlayer attribute GhostRace) removes it and keeps it away, a
-- duel or boss event keeps it away, and a NewBest win shows the NEW BEST toast. Attributes touched are put back.
-- The GHOST row's clicks are ghost_off / ghost_on (UiSpec.Clicks).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Module = {}

local EFFECTS = { "ParticleEmitter", "Trail", "Beam", "BillboardGui", "Light", "Highlight" }

local function frames(n)
	for _ = 1, n do
		RunService.RenderStepped:Wait()
	end
end

-- h: check
function Module.Build(h)
	local scenarios = {}
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	function scenarios.ui_ghost_race(res)
		local source = script.Parent.Parent:FindFirstChild("GhostRun")
		local okReq, GhostRun = pcall(function()
			return source and require(source)
		end)
		GhostRun = okReq and type(GhostRun) == "table" and GhostRun or nil
		h.check(
			res,
			"ghost_run_api",
			GhostRun ~= nil,
			true,
			GhostRun ~= nil and type(GhostRun.OnRaceEvent) == "function" and type(GhostRun.Current) == "function"
		)
		if not GhostRun then
			return
		end
		local GhostRace = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GhostRace"))
		local saved = {
			GhostRace = player:GetAttribute("GhostRace"),
			DuelActive = player:GetAttribute("DuelActive"),
			BossEvent = player:GetAttribute("BossEvent"),
		}
		local function start(best)
			GhostRun.OnRaceEvent({
				Type = "Start",
				Track = 1,
				ServerStart = Workspace:GetServerTimeNow(),
				BestTime = best,
			})
			frames(2)
		end
		local ok, err = pcall(function()
			player:SetAttribute("GhostRace", nil)
			player:SetAttribute("DuelActive", nil)
			player:SetAttribute("BossEvent", nil)

			-- spec 2: no best time, no ghost
			start(nil)
			h.check(res, "no_ghost_without_best", GhostRun.Current() ~= nil, false, GhostRun.Current() == nil)

			-- spec 4: a best time builds the ghost, see-through, no aura or trail
			start(30)
			local ghost = GhostRun.Current()
			local name = "Ghost_" .. player.UserId
			h.check(
				res,
				"ghost_exists",
				ghost and ghost:GetFullName() or "none",
				"Workspace." .. name,
				ghost ~= nil and ghost.Parent == Workspace and ghost.Name == name
			)
			h.check(
				res,
				"ghost_flagged",
				ghost and ghost:GetAttribute("IsGhost"),
				true,
				ghost and ghost:GetAttribute("IsGhost") == true
			)
			if ghost then
				local least, parts, at = math.huge, 0, 0
				local effects = 0
				for _, d in ghost:GetDescendants() do
					if d:IsA("BasePart") then
						parts += 1
						least = math.min(least, d.Transparency)
						at += math.abs(d.Transparency - GhostRace.TRANSPARENCY) < 1e-3 and 1 or 0
						if d.CanCollide or d.CanTouch or d.CanQuery then
							effects += 1000 -- reported in the same count: a ghost part must never collide or query
						end
					else
						for _, class in EFFECTS do
							if d:IsA(class) then
								effects += 1
							end
						end
					end
				end
				h.check(res, "ghost_has_parts", parts, 1, parts >= 1)
				h.check(
					res,
					"ghost_transparency_at_least_0_6",
					least,
					GhostRace.TRANSPARENCY,
					least >= GhostRace.TRANSPARENCY - 1e-3
				)
				h.check(res, "ghost_some_parts_at_0_6", at, 1, at >= 1)
				h.check(res, "ghost_no_aura_trail_or_collision", effects, 0, effects == 0)
				local p0 = ghost:GetPivot().Position
				frames(20)
				local moved = (ghost:GetPivot().Position - p0).Magnitude
				h.check(res, "ghost_moves_along_rail", moved, 0.01, moved > 0.01)
			end

			-- spec 5 and 7: the GHOST setting off removes it at once and the next Start builds none
			player:SetAttribute("GhostRace", false)
			frames(2)
			h.check(res, "toggle_off_removes_ghost", GhostRun.Current() ~= nil, false, GhostRun.Current() == nil)
			h.check(
				res,
				"toggle_off_ghost_gone_from_workspace",
				Workspace:FindFirstChild(name) ~= nil,
				false,
				Workspace:FindFirstChild(name) == nil
			)
			start(30)
			h.check(res, "toggle_off_no_new_ghost", GhostRun.Current() ~= nil, false, GhostRun.Current() == nil)
			player:SetAttribute("GhostRace", nil)

			-- spec 2: never in a duel or a boss event
			player:SetAttribute("DuelActive", true)
			start(30)
			h.check(res, "no_ghost_in_duel", GhostRun.Current() ~= nil, false, GhostRun.Current() == nil)
			player:SetAttribute("DuelActive", nil)
			player:SetAttribute("BossEvent", true)
			start(30)
			h.check(res, "no_ghost_in_boss_event", GhostRun.Current() ~= nil, false, GhostRun.Current() == nil)
			player:SetAttribute("BossEvent", nil)
			start(30)
			h.check(res, "ghost_back_on_next_start", GhostRun.Current() ~= nil, true, GhostRun.Current() ~= nil)
			GhostRun.OnRaceEvent({ Type = "Reset", Track = 1 })
			frames(1)
			h.check(res, "reset_removes_ghost", GhostRun.Current() ~= nil, false, GhostRun.Current() == nil)

			-- spec 6: the NEW BEST toast on a NewBest win over an earlier best; none on a first win
			local function toast()
				local gui = playerGui:FindFirstChild("GhostToast")
				local label = gui and gui:FindFirstChild("Toast", true)
				return gui, label
			end
			GhostRun.HideToast()
			start(nil)
			GhostRun.OnRaceEvent({
				Type = "Result",
				Track = 1,
				Result = "Win",
				PlayerTime = 25,
				BestTime = 25,
				NewBest = true,
			})
			frames(2)
			local gui, label = toast()
			local shown = gui ~= nil and gui.Enabled and label ~= nil and label.Visible
			h.check(res, "no_toast_on_first_win", shown, false, not shown)
			start(30)
			GhostRun.OnRaceEvent({
				Type = "Result",
				Track = 1,
				Result = "Win",
				PlayerTime = 20,
				BestTime = 20,
				NewBest = true,
			})
			frames(2)
			gui, label = toast()
			shown = gui ~= nil and gui.Enabled and label ~= nil and label.Visible
			h.check(res, "toast_shown_on_new_best", shown, true, shown)
			local text = label and label.Text or ""
			h.check(
				res,
				"toast_text_new_best",
				text,
				GhostRace.TOAST_TEXT,
				string.sub(text, 1, #GhostRace.TOAST_TEXT) == GhostRace.TOAST_TEXT
			)
			GhostRun.HideToast()
			start(30)
			GhostRun.OnRaceEvent({
				Type = "Result",
				Track = 1,
				Result = "Win",
				PlayerTime = 40,
				BestTime = 30,
				NewBest = false,
			})
			frames(2)
			gui, label = toast()
			shown = gui ~= nil and gui.Enabled and label ~= nil and label.Visible
			h.check(res, "no_toast_when_not_best", shown, false, not shown)
		end)
		h.check(res, "ui_ghost_race_no_error", ok and "ok" or tostring(err), "ok", ok)
		pcall(function()
			GhostRun.OnRaceEvent({ Type = "Stop" })
			GhostRun.HideToast()
		end)
		for key, value in saved do
			player:SetAttribute(key, value)
		end
	end

	return { Scenarios = scenarios }
end

return Module
