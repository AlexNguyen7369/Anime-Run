--!nonstrict
-- Client-side drawing helpers for the runner rig (docs/WORLD_REDESIGN_SPEC.md section 2): the procedural run
-- animation (limb swing and head bob from speed; it never touches the server's rig) and the lookup of the local
-- player's visible runner (tag VisibleRunner, attribute Owner = UserId; made by Client/RunnerView).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterCatalog = require(Shared:WaitForChild("CharacterCatalog"))
local PathDriver = require(Shared:WaitForChild("PathDriver"))
local RunnerFactory = require(Shared:WaitForChild("RunnerFactory"))
local RunStyles = require(Shared:WaitForChild("RunStyles"))

local RunnerVisual = {}

RunnerVisual.TAG = "VisibleRunner"
RunnerVisual.STRIDE = 7 * RunnerFactory.SCALE -- studs per full stride cycle (placeholder)
RunnerVisual.MAX_CADENCE = 4 -- stride cycles per second at most, so a very fast runner does not blur (placeholder)
RunnerVisual.BOB = 0.15 * RunnerFactory.SCALE -- studs of head bob (placeholder)

local OFFSETS = {}
for _, p in RunnerFactory.PARTS do
	OFFSETS[p[1]] = { Offset = p[3], Size = p[2] }
end
-- limbs swing about the top of the part (shoulder / hip); arms opposite their leg
local SWINGS = { LeftArm = 1, RightArm = -1, LeftLeg = -1, RightLeg = 1 }

-- Run poses (Shared/RunStyles, all proposed; degrees there, radians here). Forward is -Z, so a negative X angle leans
-- forward / sends arms back. NinjaRun: design doc 4.23; series styles: 4.56; the universal run: 4.34.
local function radians(pose)
	return {
		LEAN = math.rad(pose.Lean),
		ARM_BACK = math.rad(pose.ArmBack),
		ARM_SPLAY = math.rad(pose.ArmSplay),
		ARM_SWAY = math.rad(pose.ArmSway),
		HEAD_UP = math.rad(pose.HeadUp),
		LEG_SWING = math.rad(pose.LegSwing),
	}
end
local SPEED = radians(RunStyles.UNIVERSAL)
local STYLES = {}
for name, pose in RunStyles.STYLES do
	STYLES[name] = radians(pose)
end
local SIDES = { LeftArm = -1, RightArm = 1 }
local roots = setmetatable({}, { __mode = "k" }) -- model -> the root last posed at

-- The character's run style (Shared/RunStyles.Resolve: its own RunStyle, else its series', design doc 4.56), or nil.
function RunnerVisual.StyleOf(model)
	return RunStyles.Resolve(CharacterCatalog.Get(model:GetAttribute("CharacterId")))
end

-- The stride multiplier of the model's style (1 for the universal run or a model with no character). `npc`: an NPC
-- wearing the character gets the pose only, at the universal stride (design doc 4.56, RunStyles.StrideFor).
function RunnerVisual.StrideOf(model, npc)
	return RunStyles.StrideFor(model and RunnerVisual.StyleOf(model), npc)
end

local function poseOf(model)
	return STYLES[RunnerVisual.StyleOf(model)] or SPEED
end

-- The torso's forward lean while running, in degrees.
function RunnerVisual.LeanOf(model)
	return math.deg(poseOf(model).LEAN)
end

local function poseRun(model, root, phase, amount, style)
	local sine = math.sin(phase)
	local bob = math.abs(sine) * RunnerVisual.BOB * amount
	local hip = OFFSETS.Torso.Size.Y / 2
	local upper = root * CFrame.new(0, -hip, 0) * CFrame.Angles(-style.LEAN * amount, 0, 0) * CFrame.new(0, hip, 0)
	model.Torso.CFrame = upper
	for name, o in OFFSETS do
		local part = name ~= "Torso" and model:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local half = Vector3.new(0, o.Size.Y / 2, 0)
			if SIDES[name] then
				local back = (-style.ARM_BACK + style.ARM_SWAY * sine * SWINGS[name]) * amount
				local splay = style.ARM_SPLAY * SIDES[name] * amount
				part.CFrame = upper * CFrame.new(o.Offset + half) * CFrame.Angles(back, 0, splay) * CFrame.new(-half)
			elseif SWINGS[name] then
				local swing = sine * style.LEG_SWING * SWINGS[name] * amount
				part.CFrame = root * CFrame.new(o.Offset + half) * CFrame.Angles(swing, 0, 0) * CFrame.new(-half)
			elseif name == "Head" then
				part.CFrame = upper
					* CFrame.new(o.Offset - half)
					* CFrame.Angles(style.HEAD_UP * amount, 0, 0)
					* CFrame.new(half + Vector3.new(0, bob, 0))
			else
				part.CFrame = upper * CFrame.new(o.Offset)
			end
		end
	end
end

-- Standing hero pose (design doc 4.24, proposed): right arm raised, left arm and both legs out. Limbs only rotate.
local HERO = {
	RightArm = CFrame.Angles(math.rad(165), 0, math.rad(10)),
	LeftArm = CFrame.Angles(0, 0, math.rad(-30)),
	RightLeg = CFrame.Angles(0, 0, math.rad(10)),
	LeftLeg = CFrame.Angles(0, 0, math.rad(-10)),
}

-- Places the rig with its Torso at `root` in the hero pose. Call before any ScaleTo: OFFSETS are at the built size.
function RunnerVisual.Hero(model, root)
	RunnerVisual.Pose(model, root, 0, 0)
	for name, turn in HERO do
		local part = model:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local half = Vector3.new(0, OFFSETS[name].Size.Y / 2, 0)
			part.CFrame = root * CFrame.new(OFFSETS[name].Offset + half) * turn * CFrame.new(-half)
		end
	end
end

-- Stride cycles per second at `speed` studs/s for a style's `stride` multiplier (default 1), capped at MAX_CADENCE.
function RunnerVisual.Cadence(speed, stride)
	return math.min(math.abs(speed) / (RunnerVisual.STRIDE * (stride or 1)), RunnerVisual.MAX_CADENCE)
end

-- Advances a stride phase by `speed` studs/s over dt; returns the new phase (radians). `stride`: RunnerVisual.StrideOf.
function RunnerVisual.Advance(phase, speed, dt, stride)
	return (phase + 2 * math.pi * RunnerVisual.Cadence(speed, stride) * dt) % (2 * math.pi)
end

-- The `root` last given to Pose: the runner's unleaned frame, as the Torso leans while running. Nil before the first Pose.
function RunnerVisual.RootOf(model)
	return roots[model]
end

-- Places the rig with its Torso at `root` and its limbs at stride phase `phase` (amount 0 = standing still).
-- Models without a Torso (custom NPC models) are pivoted as a whole.
function RunnerVisual.Pose(model, root, phase, amount)
	roots[model] = root
	local torso = model:FindFirstChild("Torso")
	if not (torso and torso:IsA("BasePart")) then
		model:PivotTo(root)
		return
	end
	poseRun(model, root, phase, amount or 1, poseOf(model))
end

-- The side dash of a dodge (design doc 4.37), the owner's 3 key frames (approved 2026-11-06), dashing to the runner's right. Angles
-- in degrees; for Arms, Legs and Head { x, y, z } about the part's joint, in the frame of the Torso or the hips. Times are of the dash.
local DASH_KEYS = {
	{
		Time = 0.15,
		Drop = -0.5,
		Roll = 14,
		Lean = 25,
		Yaw = 0,
		LeftArm = { 40, 0, -55 },
		RightArm = { -35, 0, 38 },
		LeftLeg = { -10, 0, -34 },
		RightLeg = { 38, 0, 8 },
		Head = { 10, 0, -10 },
	},
	{
		Time = 0.5,
		Drop = 0.5,
		Roll = -42,
		Lean = 10,
		Yaw = -12,
		LeftArm = { -20, 0, -65 },
		RightArm = { 15, 0, 115 },
		LeftLeg = { -18, 0, 18 },
		RightLeg = { 12, 0, 62 },
		Head = { 8, 0, 28 },
	},
	{
		Time = 0.8,
		Drop = -0.6,
		Roll = -12,
		Lean = 28,
		Yaw = 0,
		LeftArm = { 25, 0, -62 },
		RightArm = { -25, 0, 48 },
		LeftLeg = { -30, 0, -14 },
		RightLeg = { 25, 0, 32 },
		Head = { 12, 0, 8 },
	},
}
local MIRROR = { LeftArm = "RightArm", RightArm = "LeftArm", LeftLeg = "RightLeg", RightLeg = "LeftLeg", Head = "Head" }
local DASH_BODY_ROLL = 0.6 -- of the Torso's roll, on the hips the legs hang from

local function dashAngles(k, name, side)
	local row = k[side > 0 and name or MIRROR[name]]
	return CFrame.Angles(math.rad(row[1]), math.rad(row[2]) * side, math.rad(row[3]) * side)
end

-- The dash's pose at `u` (0 to 1) over the run pose Pose just placed: it blends in over the first key and out after the last.
-- `side` is 1 for the runner's right, -1 for its left. Models without a Torso are left as they are.
function RunnerVisual.PoseDash(model, root, u, side)
	local torso = model:FindFirstChild("Torso")
	if not (torso and torso:IsA("BasePart")) then
		return
	end
	local first, last = DASH_KEYS[1], DASH_KEYS[#DASH_KEYS]
	local weight = math.clamp(u < first.Time and u / first.Time or (1 - u) / (1 - last.Time), 0, 1)
	local from, to = first, first
	for i = 1, #DASH_KEYS - 1 do
		if u >= DASH_KEYS[i].Time then
			from, to = DASH_KEYS[i], DASH_KEYS[i + 1]
		end
	end
	local at = math.clamp((u - from.Time) / math.max(to.Time - from.Time, 1e-6), 0, 1)
	local function mix(a, b)
		return a + (b - a) * at
	end
	local hip = OFFSETS.Torso.Size.Y / 2
	local base = root
		* CFrame.new(0, mix(from.Drop, to.Drop), 0)
		* CFrame.Angles(0, math.rad(mix(from.Yaw, to.Yaw)) * side, 0)
		* CFrame.new(0, -hip, 0)
	local roll = math.rad(mix(from.Roll, to.Roll)) * side
	local upper = base * CFrame.Angles(-math.rad(mix(from.Lean, to.Lean)), 0, roll) * CFrame.new(0, hip, 0)
	local hips = base * CFrame.Angles(0, 0, roll * DASH_BODY_ROLL) * CFrame.new(0, hip, 0)
	local function place(part, cf)
		part.CFrame = part.CFrame:Lerp(cf, weight)
	end
	place(torso, upper)
	for name, o in OFFSETS do
		local part = name ~= "Torso" and model:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local half = Vector3.new(0, o.Size.Y / 2, 0)
			if MIRROR[name] then
				local turn = dashAngles(from, name, side):Lerp(dashAngles(to, name, side), at)
				if name == "Head" then
					place(part, upper * CFrame.new(o.Offset - half) * turn * CFrame.new(half))
				else
					local frame = SWINGS[name] and SIDES[name] and upper or hips
					place(part, frame * CFrame.new(o.Offset + half) * turn * CFrame.new(-half))
				end
			else
				place(part, upper * CFrame.new(o.Offset))
			end
		end
	end
end

local routes = {} -- RunRoutes folder name -> { Wps, Arc, Closed }
local indexes = {} -- RunRoutes folder name -> { Folder, ByName, Kids, Dirty, Conns }

local function disconnectIndex(index)
	for _, c in index.Conns do
		c:Disconnect()
	end
end

-- The folder's child count, from one copy of its children; the name index waits until the route is complete.
local function recount(index)
	index.Kids, index.ByName, index.Dirty = #index.Folder:GetChildren(), nil, false
end

-- One pass over the folder: name -> first child of that name (FindFirstChild's answer).
local function nameIndex(index)
	if not index.ByName then
		local byName = {}
		for _, child in index.Folder:GetChildren() do
			if byName[child.Name] == nil then
				byName[child.Name] = child
			end
		end
		index.ByName = byName
	end
	return index.ByName
end

-- The folder's lookup state, kept current by its child signals; a new folder of the name starts over.
local function indexOf(name, folder)
	local index = indexes[name]
	if index and index.Folder == folder then
		if index.Dirty then
			recount(index)
		end
		return index
	end
	if index then
		disconnectIndex(index)
	end
	index = { Folder = folder, Conns = {} }
	recount(index)
	table.insert(
		index.Conns,
		folder.ChildAdded:Connect(function(child)
			if index.Dirty then
				return
			end
			index.Kids += 1
			local byName = index.ByName
			if byName and byName[child.Name] == nil then
				byName[child.Name] = child
			end
		end)
	)
	table.insert(
		index.Conns,
		folder.ChildRemoved:Connect(function()
			index.Dirty = true -- rare: recount once on the next lookup so duplicate names resolve as FindFirstChild does
		end)
	)
	indexes[name] = index
	return index
end

-- A packed chunk's waypoints (Server/RaceService.routeName: "x,y,z;" each) appended to `wps`; false if malformed.
local function unpackChunk(text, wps)
	if type(text) ~= "string" then
		return false
	end
	for x, y, z in string.gmatch(text, "([^,;]+),([^,;]+),([^,;]+);") do
		local px, py, pz = tonumber(x), tonumber(y), tonumber(z)
		if not (px and py and pz) then
			return false
		end
		table.insert(wps, Vector3.new(px, py, pz))
	end
	return true
end

-- The route's waypoints once every one has replicated, else nil. Two folder formats (contract RunRoute):
--   packed (Server/RaceService today): attribute Chunks = k, StringValues "1".."k" of up to 256 waypoints each;
--   per waypoint (older publishers and test fixtures): one Vector3Value per waypoint named "1".."n".
-- Both carry Count = n; the children counted are the chunks or the waypoints.
function RunnerVisual.RouteOf(name)
	if type(name) ~= "string" then
		return nil
	end
	local cached = routes[name]
	if cached then
		return cached
	end
	local root = ReplicatedStorage:FindFirstChild("RunRoutes")
	local folder = root and root:FindFirstChild(name)
	local count = folder and folder:GetAttribute("Count")
	if not (folder and type(count) == "number" and count >= 2) then
		return nil
	end
	local chunks = folder:GetAttribute("Chunks")
	local packed = type(chunks) == "number" and chunks >= 1
	local index = indexOf(name, folder)
	if index.Kids < (packed and chunks or count) then
		return nil
	end
	local byName = nameIndex(index)
	local wps = table.create(count)
	if packed then
		for j = 1, chunks do
			local v = byName[tostring(j)]
			if not (v and v:IsA("StringValue") and unpackChunk(v.Value, wps)) then
				return nil
			end
		end
		if #wps ~= count then
			return nil
		end
	else
		for i = 1, count do
			local v = byName[tostring(i)]
			if not v then
				return nil
			end
			wps[i] = v.Value
		end
	end
	-- Closed: a lap route (design doc 4.37). The folder attribute is set by whoever publishes the route.
	cached = { Wps = wps, Arc = PathDriver.Arc(wps), Closed = folder:GetAttribute("Closed") == true }
	routes[name] = cached
	disconnectIndex(index)
	indexes[name] = nil
	return cached
end

-- The local player's visible runner, or nil.
function RunnerVisual.LocalRunner()
	return RunnerVisual.RunnerOf(Players.LocalPlayer and Players.LocalPlayer.UserId)
end

-- The drawn runner (tag VisibleRunner) whose Owner is `userId`, or nil (a relay's active runner, design doc 4.57).
function RunnerVisual.RunnerOf(userId)
	if type(userId) ~= "number" then
		return nil
	end
	for _, m in CollectionService:GetTagged(RunnerVisual.TAG) do
		if m:IsA("Model") and m:GetAttribute("Owner") == userId and m:IsDescendantOf(Workspace) then
			return m
		end
	end
	return nil
end

return RunnerVisual
