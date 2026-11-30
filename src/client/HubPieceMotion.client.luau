--!nonstrict
-- The Sakura Dojo Hub's small motions (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" item 9, S4: "the Market ring
-- turns and the Shop gem floats (off under Reduced Motion and REDUCED EFFECTS)"; WORLD_REDESIGN_SPEC 4.5 "Stalls"; the
-- boards' pedestal aura hoops, "the client spins it slowly"). Display only, closed-form (Shared/AltarMotion.StallOffset, a
-- formula of the clock); the server decides nothing about it.
--   - Each moving piece is found by its export key (assets/hub_pieces/{stalls,boards}/export_manifest_w*.json "Moving":
--     MarketStall_Move_AuraRing, ShopStall_Move_FloatGem, Move_Aura1..3), a BasePart or Model the hub build stands (as its
--     mesh or a stand-in) under SpawnArea or Workspace.PlazaDressing; it is moved about the place it was first found at.
--   - Market ring: turns about its own normal; Shop gem: bobs and turns over its stand; both stop at rest under Roblox
--     Reduced Motion and under REDUCED EFFECTS (S4). Pedestal hoops: spin slowly; Reduced Motion a slow drift (period x4),
--     REDUCED EFFECTS keeps them turning (the general altar and portal rule; no rule names them).
--   - Moved 30 times a second, only within 300 studs of the camera (proposed, as the portals).
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local M = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AltarMotion"))

local player = Players.LocalPlayer
local POLL = 2 -- s between looks for the pieces
local ROOTS = { "SpawnArea", "PlazaDressing" } -- where the hub build stands its pieces

local pieces = {} -- key -> { Instance, Rest, Size, Pivot (a Model's), Resting }

local function find(key)
	for _, name in ROOTS do
		local root = Workspace:FindFirstChild(name)
		local found = root and root:FindFirstChild(key, true)
		if found and (found:IsA("BasePart") or found:IsA("Model")) then
			return found
		end
	end
	return nil
end

-- The piece's rest place and size (a Model's bounding box) and, for a Model, its pivot in that box's frame
local function poseOf(inst)
	if inst:IsA("BasePart") then
		return inst.CFrame, inst.Size, nil
	end
	local box, size = inst:GetBoundingBox()
	return box, size, box:ToObjectSpace(inst:GetPivot())
end

local function refresh()
	for key in M.STALL_MOTION do
		local row = pieces[key]
		if row and row.Instance.Parent == nil then
			pieces[key], row = nil, nil
		end
		if not row then
			local inst = find(key)
			if inst then
				local rest, size, pivot = poseOf(inst)
				pieces[key] = { Instance = inst, Rest = rest, Size = size, Pivot = pivot }
			end
		end
	end
end

local function settings()
	return {
		reducedMotion = GuiService.ReducedMotionEnabled == true,
		reduceEffects = player:GetAttribute("ReduceEffects") == true,
	}
end

local pollAt, last, warned = -math.huge, os.clock(), false
RunService.Heartbeat:Connect(function()
	local now = os.clock()
	if now - pollAt >= POLL then
		pollAt = now
		refresh()
	end
	if now - last < M.STEP then
		return
	end
	last = now
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local opts = settings()
	local parts, cframes = {}, {}
	local ok, err = pcall(function()
		for key, row in pieces do
			local offset = M.StallOffset(key, now, opts)
			if (row.Rest.Position - eye).Magnitude > M.CULL_DISTANCE or (offset == nil and row.Resting) then
				continue
			end
			row.Resting = offset == nil
			local cf = M.StallCFrame(row.Rest, row.Size, offset)
			if row.Instance:IsA("BasePart") then
				table.insert(parts, row.Instance)
				table.insert(cframes, cf)
			else
				row.Instance:PivotTo(cf * row.Pivot)
			end
		end
		if #parts > 0 then
			Workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
	if not ok and not warned then
		warned = true
		warn("[HubPieceMotion] " .. tostring(err))
	end
end)
