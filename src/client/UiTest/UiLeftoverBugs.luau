--!nonstrict
-- Regression checks for docs/BUGS.md client bugs fixed by 9fa7618b (goal leftovers, owner 2026-12-21):
--   daily_status_*      daily-status-never-clears: a claim reply in DailyBoosts/Status clears after REPLY_SECONDS
--                       (2 s, placeholder in Client/BoostDailyUi) instead of staying for the session
--   enemies_progress_*  enemies-page-wrong-count: on the Index Enemies tab the progress line counts defeated tracks
--                       (BestTrack of #NpcConfig.Tracks, design doc 4.29), not discovered characters
--   secret_border_*     secret-rainbow-border-invisible: the Secret Takeover's rainbow UIStroke (drawn outside its
--                       frame) lies inside the RollShowcase gui on every side; read from the hidden frame's layout, so
--                       no Secret roll is needed (effectProblems in UiScenarios also checks it when a Secret happens
--                       to land)
-- index-equip-on-team-members is checked by ui_index (index_states). Both seams used here are Studio only and change no
-- saved data.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NpcConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("NpcConfig"))

local M = {}

local REPLY_SECONDS = 2 -- fallback; the seam publishes BoostDailyUi REPLY_SECONDS as ReplySeconds
local GRACE = 1 -- the fade (0.25 s) and the clear after it (0.3 s), plus frame slack
local PROBE = "Claimed Day 1" -- the text the bug report saw stay

local function frames(n)
	for _ = 1, n do
		RunService.Heartbeat:Wait()
	end
end

function M.Build(h)
	local check = h.check
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local scenarios = {}

	function scenarios.ui_leftover_client_bugs(res)
		-- daily-status-never-clears
		local daily = playerGui:WaitForChild("DailyBoosts", 10)
		local status = daily and daily:FindFirstChild("Status")
		local seam = daily and daily:FindFirstChild("StatusTest")
		local notify = seam and seam:FindFirstChild("Notify")
		check(res, "daily_status_seam", notify ~= nil, true, notify ~= nil)
		if status and notify then
			notify:Fire(PROBE)
			frames(2)
			check(res, "daily_status_shows_reply", status.Text, PROBE, status.Text == PROBE)
			-- just before the hold ends the reply is still up (the check is not passing on an empty label)
			local hold = seam:GetAttribute("ReplySeconds") or REPLY_SECONDS
			task.wait(hold - 0.5)
			check(res, "daily_status_held", status.Text, PROBE, status.Text == PROBE)
			-- a real claim reply in this window would replace the probe; that is a false red, never a false green
			task.wait(0.5 + GRACE)
			check(res, "daily_status_clears", status.Text, "", status.Text == "")
			check(res, "daily_status_faded", status.TextTransparency, 1, status.TextTransparency >= 0.99)
		end

		-- secret-rainbow-border-invisible
		local showcase = playerGui:WaitForChild("RollShowcase", 10)
		local takeover = showcase and showcase:FindFirstChild("Takeover", true)
		local stroke = takeover and takeover:FindFirstChildOfClass("UIStroke")
		check(res, "secret_border_present", stroke ~= nil, true, stroke ~= nil)
		if showcase and showcase:IsA("LayerCollector") and takeover and takeover:IsA("GuiObject") and stroke then
			local t, p, s = stroke.Thickness, takeover.AbsolutePosition, takeover.AbsoluteSize
			local gp, gs = showcase.AbsolutePosition, showcase.AbsoluteSize
			local sides = {
				left = p.X - t - gp.X,
				top = p.Y - t - gp.Y,
				right = gp.X + gs.X - (p.X + s.X + t),
				bottom = gp.Y + gs.Y - (p.Y + s.Y + t),
			}
			for side, room in sides do
				check(res, "secret_border_on_screen_" .. side, string.format("%.1f px", room), ">= 0 px", room >= -0.5)
			end
		end

		-- enemies-page-wrong-count
		local index = playerGui:WaitForChild("RacerIndex", 10)
		local progress = index and index:FindFirstChild("IndexProgress", true)
		local testFolder = index and index:FindFirstChild("IndexTest")
		local refresh = testFolder and testFolder:FindFirstChild("Refresh")
		check(res, "enemies_progress_seam", refresh ~= nil, true, refresh ~= nil)
		if index and progress and refresh then
			local was = index:GetAttribute("InventoryTab")
			local total = #NpcConfig.Tracks
			local best = math.clamp(player:GetAttribute("BestTrack") or 0, 0, total)
			local want = string.format("%d / %d DEFEATED", best, total)
			index:SetAttribute("InventoryTab", "Enemies")
			refresh:Fire()
			frames(2)
			check(res, "enemies_progress_counts_tracks", progress.Text, want, progress.Text == want)
			check(
				res,
				"enemies_progress_not_characters",
				progress.Text,
				"no DISCOVERED",
				string.find(progress.Text, "DISCOVERED", 1, true) == nil
			)
			index:SetAttribute("InventoryTab", "Characters")
			refresh:Fire()
			frames(2)
			check(
				res,
				"enemies_progress_characters_restored",
				progress.Text,
				"… DISCOVERED …",
				string.find(progress.Text, "DISCOVERED", 1, true) ~= nil
			)
			-- back to the tab that was shown (the seam moves only the attribute, never the visible page)
			index:SetAttribute("InventoryTab", was)
			refresh:Fire()
		end
	end

	return {
		Scenarios = scenarios,
		Names = { "ui_leftover_client_bugs" },
	}
end

return M
