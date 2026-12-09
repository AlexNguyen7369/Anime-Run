--!nonstrict
-- The runner lane and the stair boxes of the Sakura Dojo Hub for a World Portal spot, read from the game's own
-- src/shared/HubLayout.luau (LanePath, terraces, court), so the dressing export checks against what the game will build.
-- Remodel draft 4, B1 / L1 (owner 2026-12-02, "B1, L1, keep in view, approved"): the World Portal and its terrace at world
-- (-13.88, 111.14), the Boss Gate's terrace at (136.3, 7.17) and the Leaderboards at (0.30, -124.33) (four boards, moved
-- 2026-12-09, design doc 4.52; L1 was (7.64, -129.91)), all facing the spawn
-- (tools/blender/plaza/remodel_sakura_hub_d4.py --export; assets/hub_draft4/lane_stairs.json). Was draft 3's candidate A
-- (43.5, 120.4) turned -30. HubLayout is loaded, never edited; the candidate's positions are set on the loaded copy only (since
-- the draft 4 build they equal HubLayout's own).
--
--   lune run tools/blender/hub/hub_lane_stairs.luau <out.json>
--
-- Out: { LaneWidth, LanePath = { {x, z} ... } (closed), StairBoxes = { { {x, z} x4 } ... } (each step's plan corners), Portal }
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local Vector2 = roblox.Vector2
local CANDIDATE = {
	WorldPortalTerrace = Vector2.new(-13.88, 111.14),
	WorldPortal = Vector2.new(-13.88, 111.14),
	BossTerrace = Vector2.new(136.3, 7.17),
	Leaderboards = Vector2.new(0.3, -124.33),
	Yaw = 0,
}
-- the court's stairs (SpawnArea's AltarCourt: 5 steps, 2 deep, 50 wide, the first 43 from the court centre toward the spawn;
-- the same boxes as the hub's Stair parts the earlier dressing export read)
local COURT_STEPS = { N = 5, Run = 2, First = 43, Width = 50 }

local src = fs.readFile("src/shared/HubLayout.luau")
local env = setmetatable({ Vector2 = Vector2 }, { __index = getfenv and getfenv() or _G })
env.Vector2 = Vector2
env.math = math
env.table = table
local HubLayout = luau.load(src, { debugName = "HubLayout", environment = env })()

HubLayout.Positions.WorldPortalTerrace = CANDIDATE.WorldPortalTerrace
HubLayout.Positions.WorldPortal = CANDIDATE.WorldPortal
HubLayout.Positions.BossTerrace = CANDIDATE.BossTerrace
HubLayout.Positions.BossGate = CANDIDATE.BossTerrace
HubLayout.Positions.Leaderboards = CANDIDATE.Leaderboards
HubLayout.Yaw.WorldPortalTerrace = CANDIDATE.Yaw
HubLayout.Yaw.WorldPortal = CANDIDATE.Yaw

local function box(centre, along, across, run, width)
	local out = {}
	for _, c in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
		local p = centre + along * (c[1] * run / 2) + across * (c[2] * width / 2)
		table.insert(out, { math.round(p.X * 1000) / 1000, math.round(p.Y * 1000) / 1000 })
	end
	return out
end

local stairs = {}
for _, key in { "BossTerrace", "WorldPortalTerrace" } do
	local at = HubLayout.Positions[key]
	local look = HubLayout.Front(key)
	local across = Vector2.new(-look.Y, look.X)
	local depth = HubLayout.Sizes[key].Y
	local n = HubLayout.TerraceSteps(key)
	local run = HubLayout.Terrace.StepRun
	for i = 1, n do
		table.insert(
			stairs,
			box(at + look * (depth / 2 + (i - 0.5) * run), look, across, run, HubLayout.Terrace.StairWidth[key])
		)
	end
end
do
	local at = HubLayout.Positions.AltarCourt
	local look = (-at).Unit
	local across = Vector2.new(-look.Y, look.X)
	for i = 0, COURT_STEPS.N - 1 do
		table.insert(
			stairs,
			box(at + look * (COURT_STEPS.First + i * COURT_STEPS.Run), look, across, COURT_STEPS.Run, COURT_STEPS.Width)
		)
	end
end

local lane = {}
for _, p in HubLayout.LanePath() do
	table.insert(lane, { math.round(p.X * 1000) / 1000, math.round(p.Y * 1000) / 1000 })
end

local doc = {
	Source = "tools/blender/hub/hub_lane_stairs.luau (src/shared/HubLayout.luau with draft 4's positions, B1 / L1)",
	Portal = { At = { CANDIDATE.WorldPortal.X, CANDIDATE.WorldPortal.Y }, Yaw = CANDIDATE.Yaw },
	LaneWidth = 1.2,
	LanePath = lane,
	StairBoxes = stairs,
}
fs.writeFile(process.args[1], serde.encode("json", doc, true))
print(("lane %d points, %d stair boxes -> %s"):format(#lane, #stairs, process.args[1]))
