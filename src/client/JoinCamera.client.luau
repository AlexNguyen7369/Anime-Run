--!nonstrict
-- The join camera (docs/CAMERA_SPEC.md "Join", owner 2026-11-30 "On join only"; WORLD_REDESIGN_SPEC 7 "Sight line", 4.3 "Join
-- view"): once per join, on the session's first avatar, in both worlds and for new and returning players, the camera starts
-- behind the avatar looking at Race Start; later respawns keep the regular camera
-- (Shared/SpawnArea.JoinCamera). The engine puts a new avatar on the SpawnLocation facing its own -Z and the camera behind
-- that; the server then turns the avatar to the gate (Server/RunnerService), which the default camera does not follow.
-- Only the start: the player's own camera from there. A first-join reveal (Client/ArrivalFlow) owns the camera while it plays
-- (Scriptable) and ends at the same view; races and bosses are left alone.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SpawnArea = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SpawnArea"))

local PLACE_WAIT = 3 -- seconds to wait for the server's walk-spawn teleport (RunnerService PLACE_HOLD is 2)
local NEAR = 12 -- studs (horizontal) from the walk spawn: on the spawn disc, scatter spots included
local FACING = 0.9 -- the avatar's look toward the StartPad once the server turned it (spawn_area SPAWN_FACING)

local player = Players.LocalPlayer

local function flat(v)
	return Vector2.new(v.X, v.Z)
end

local function onCharacter(character)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local area = Workspace:WaitForChild("SpawnArea", 10)
	local spawnPart = area and area:WaitForChild("Spawn", 10)
	if not (root and spawnPart) then
		return
	end
	local start = SpawnArea.StartFromSpawn(spawnPart)
	local walk = SpawnArea.WalkCFrame(start)
	local pad = flat(walk.Position) + flat(walk.LookVector)
	-- wait until the avatar stands at the walk spawn facing the gate (the server's teleport has arrived)
	local deadline = os.clock() + PLACE_WAIT
	local placed = false
	while os.clock() < deadline and character.Parent do
		local here = flat(root.Position)
		local look = flat(root.CFrame.LookVector)
		placed = (here - flat(walk.Position)).Magnitude <= NEAR
			and look.Magnitude > 1e-3
			and look.Unit:Dot((pad - flat(walk.Position)).Unit) >= FACING
		if placed then
			break
		end
		RunService.Heartbeat:Wait()
	end
	local camera = Workspace.CurrentCamera
	if
		not placed
		or player:GetAttribute("AutoRacing") == true
		or not camera
		or camera.CameraType ~= Enum.CameraType.Custom -- the reveal, a boss view or top-down owns it
	then
		return
	end
	camera.CFrame = SpawnArea.JoinCamera(start)
end

-- the session's first avatar only: respawns keep the regular camera (CAMERA_SPEC 1 "respawn: nothing is forced")
task.spawn(onCharacter, player.Character or player.CharacterAdded:Wait())
