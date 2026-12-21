--!nonstrict
-- Offline test of Client/BestRollView (docs/LEADERBOARD_SPEC.md 3a: the Best Roll pedestal's runner). Each frame, at time t:
--   the runner turns about the pedestal's CharacterMount at BEST_ROLL.SPIN degrees per second, every part keeping its place
--   relative to the mount as the server put it (read once, at first sight; a part that streams in late keeps its own);
--   with Hover it bobs (LIFT + sin(2t) * BOB) * MODEL_SCALE over the mount, its lowest point still above it; without Hover it
--   stays on the mount;
--   parts named Wing_L / Wing_R flap about their own pivot (PivotOffset), in opposite directions; other parts do not flap.
-- No CharacterMount: nothing moves. A new runner (the character changed) is read fresh from its own placement; a runner
-- that left the world is forgotten.
-- BestRollView runs with stubbed services, a real rotation-matrix CFrame stub, fake parts and a manual os.clock.
-- Run from the repo root: `lune run tools/lune/best_roll_view_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd
local SOURCE = fs.readFile(ROOT .. "/src/client/BestRollView.client.luau")
local SPIN, SCALE = 30, 2 -- the stubbed LeaderboardConfig.BEST_ROLL (degrees per second, MODEL_SCALE)
-- BestRollView's own bob (LEADERBOARD_SPEC 3a "Bob": lift and amplitude **proposed**), read from its source so a retune
-- keeps this test green: LIFT, BOB and the bob's rate (rad/s) in `math.sin(t * <rate>)`.
local LIFT = tonumber(string.match(SOURCE, "\nlocal LIFT = ([%d%.]+)"))
local BOB = tonumber(string.match(SOURCE, "\nlocal BOB = ([%d%.]+)"))
local RATE = tonumber(string.match(SOURCE, "LIFT %+ math%.sin%(t %* ([%d%.]+)%) %* BOB"))
assert(LIFT and BOB and RATE, "BestRollView's LIFT / BOB / bob rate not found in its source")
local EPS = 1e-6

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail ~= nil and tostring(detail) or ""))
	end
end

local function signal()
	local s = { handlers = {} }
	function s:Connect(fn)
		table.insert(self.handlers, fn)
		return { Disconnect = function() end }
	end
	function s:Fire(...)
		for _, fn in self.handlers do
			fn(...)
		end
	end
	return s
end

-- Vector3 and a CFrame with a real 3x3 rotation (CFrame.Angles(x, y, z) = Rx * Ry * Rz, as Roblox).
local Vector3
local V = {}
V.__add = function(a, b)
	return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V.__sub = function(a, b)
	return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
V.__index = function(v, k)
	if k == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	end
	return nil
end
Vector3 = {
	new = function(x, y, z)
		return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V)
	end,
}
local CFrame
local C = {}
local function mat(R, v)
	return Vector3.new(
		R[1][1] * v.X + R[1][2] * v.Y + R[1][3] * v.Z,
		R[2][1] * v.X + R[2][2] * v.Y + R[2][3] * v.Z,
		R[3][1] * v.X + R[3][2] * v.Y + R[3][3] * v.Z
	)
end
local function matmul(A, B)
	local out = {}
	for i = 1, 3 do
		out[i] = {}
		for j = 1, 3 do
			out[i][j] = A[i][1] * B[1][j] + A[i][2] * B[2][j] + A[i][3] * B[3][j]
		end
	end
	return out
end
local function make(R, p)
	return setmetatable({ R = R, Position = p }, C)
end
local I = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } }
C.__mul = function(a, b)
	return make(matmul(a.R, b.R), a.Position + mat(a.R, b.Position))
end
C.__index = {
	Inverse = function(a)
		local T = {
			{ a.R[1][1], a.R[2][1], a.R[3][1] },
			{ a.R[1][2], a.R[2][2], a.R[3][2] },
			{ a.R[1][3], a.R[2][3], a.R[3][3] },
		}
		local p = mat(T, a.Position)
		return make(T, Vector3.new(-p.X, -p.Y, -p.Z))
	end,
	ToObjectSpace = function(a, b)
		return a:Inverse() * b
	end,
	PointToWorldSpace = function(a, v)
		return a.Position + mat(a.R, v)
	end,
}
CFrame = {
	new = function(x, y, z)
		return make(I, Vector3.new(x, y, z))
	end,
	Angles = function(x, y, z)
		local cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
		local Rx = { { 1, 0, 0 }, { 0, cx, -sx }, { 0, sx, cx } }
		local Ry = { { cy, 0, sy }, { 0, 1, 0 }, { -sy, 0, cy } }
		local Rz = { { cz, -sz, 0 }, { sz, cz, 0 }, { 0, 0, 1 } }
		return make(matmul(matmul(Rx, Ry), Rz), Vector3.new(0, 0, 0))
	end,
}
local function same(a, b)
	return (a - b).Magnitude < 1e-4
end

local function part(name, cf, pivot)
	local p = { Name = name, CFrame = cf, PivotOffset = pivot or CFrame.new(0, 0, 0) }
	function p.IsA(_, k)
		return k == "BasePart"
	end
	return p
end
local function runner(parts, hover)
	local r = { Name = "Runner", parts = parts, attrs = { Hover = hover } }
	function r.GetDescendants()
		return r.parts
	end
	function r.GetAttribute(_, n)
		return r.attrs[n]
	end
	return r
end

local MOUNT = CFrame.new(100, 10, 50)
local function load(withMount)
	local renderStepped = signal()
	local now = 0
	local best = { children = {} }
	local mount = { WorldCFrame = MOUNT }
	local pedestal = {
		FindFirstChild = function(_, n)
			return n == "CharacterMount" and withMount ~= false and mount or nil
		end,
	}
	function best.FindFirstChild(_, n)
		if n == "Pedestal" then
			return pedestal
		end
		return best.children[n]
	end
	local area = {
		WaitForChild = function(_, n)
			assert(n == "BestRoll", n)
			return best
		end,
	}
	local services = {
		ReplicatedStorage = {
			WaitForChild = function()
				return {
					WaitForChild = function()
						return { BEST_ROLL = { SPIN = SPIN, MODEL_SCALE = SCALE } }
					end,
				}
			end,
		},
		RunService = { RenderStepped = renderStepped },
		Workspace = {
			WaitForChild = function(_, n)
				assert(n == "SpawnArea", n)
				return area
			end,
		},
	}
	local env = setmetatable({
		game = {
			GetService = function(_, n)
				return services[n]
			end,
		},
		require = function(m)
			return m
		end,
		Vector3 = Vector3,
		CFrame = CFrame,
		os = setmetatable({
			clock = function()
				return now
			end,
		}, { __index = os }),
	}, { __index = _G })
	luau.load(SOURCE, { debugName = "BestRollView", environment = env })()
	return {
		set = function(r)
			local old = best.children.Runner
			if old then
				old.Parent = nil
			end
			best.children.Runner = r
			if r then
				r.Parent = best
			end
		end,
		at = function(t)
			now = t
			renderStepped:Fire()
		end,
	}
end

-- where a point fixed to the runner (rel to the mount) should be at time t
local function expected(rel, t, hover)
	local bob = hover and (LIFT + math.sin(t * RATE) * BOB) * SCALE or 0
	local frame = MOUNT * CFrame.new(0, bob, 0) * CFrame.Angles(0, math.rad(SPIN) * t, 0)
	return (frame * rel).Position
end

-- spin and parts keeping their place
do
	local v = load()
	local relBody = CFrame.new(0, 3, 2)
	local body = part("Torso", MOUNT * relBody)
	local r = runner({ body }, false)
	v.set(r)
	v.at(0)
	check("t0_at_server_placement", same(body.CFrame.Position, (MOUNT * relBody).Position))
	v.at(3) -- 90 degrees at 30 deg/s
	check("turns_at_spin_rate", same(body.CFrame.Position, expected(relBody, 3, false)), body.CFrame.Position.X)
	local axisDist =
		Vector3.new(body.CFrame.Position.X - MOUNT.Position.X, 0, body.CFrame.Position.Z - MOUNT.Position.Z).Magnitude
	check("turns_about_the_mount", math.abs(axisDist - 2) < 1e-4, axisDist)
	check(
		"no_hover_stays_on_mount",
		math.abs(body.CFrame.Position.Y - (MOUNT.Position.Y + 3)) < 1e-4,
		body.CFrame.Position.Y
	)

	-- a part that streams in late arrives where the server put it (the server never turns the model) and keeps that place
	local relLate = CFrame.new(1, 1, 0)
	local late = part("Head", MOUNT * relLate)
	table.insert(r.parts, late)
	v.at(3)
	check("late_part_keeps_place", same(late.CFrame.Position, expected(relLate, 3, false)), late.CFrame.Position.X)
end

-- hover bob
do
	local v = load()
	local rel = CFrame.new(0, 0, 0)
	local body = part("Torso", MOUNT * rel)
	v.set(runner({ body }, true))
	local low = math.huge
	for i = 0, 40 do
		local t = i * 0.1
		v.at(t)
		local want = expected(rel, t, true)
		if i == 5 then
			check("hover_bob_height", same(body.CFrame.Position, want), body.CFrame.Position.Y - MOUNT.Position.Y)
		end
		low = math.min(low, body.CFrame.Position.Y - MOUNT.Position.Y)
	end
	check("hover_lowest_point_above_mount", low > 0, low)
end

-- wings
do
	local v = load()
	local hinge = CFrame.new(-1, 0, 0) -- the wing's inner edge, in its own frame
	local relL, relR = CFrame.new(-2, 3, 0), CFrame.new(2, 3, 0)
	local wingL = part("Wing_L", MOUNT * relL, hinge)
	local wingR = part("Wing_R", MOUNT * relR, CFrame.new(1, 0, 0))
	local arm = part("LeftArm", MOUNT * CFrame.new(-1, 2, 0))
	v.set(runner({ wingL, wingR, arm }, false))
	v.at(0) -- reads the placement
	local t = 0.3 -- sin(5t) > 0: a real flap
	v.at(t)
	local function local_(p)
		local frame = MOUNT * CFrame.Angles(0, math.rad(SPIN) * t, 0)
		return frame:ToObjectSpace(p.CFrame)
	end
	local l, rr, a = local_(wingL), local_(wingR), local_(arm)
	-- the hinge point stays put; the wing turns about it
	local hingeL = l:PointToWorldSpace(hinge.Position)
	check("wing_hinge_fixed", same(hingeL, (relL * hinge).Position), hingeL.X)
	local tilt = function(cf)
		return cf.R[2][1] -- sin of the roll about z
	end
	check("wing_left_flaps", math.abs(tilt(l)) > 0.05, tilt(l))
	check("wings_opposite", tilt(l) * tilt(rr) < 0, ("%.3f %.3f"):format(tilt(l), tilt(rr)))
	check("other_parts_do_not_flap", math.abs(tilt(a)) < EPS and same(a.Position, Vector3.new(-1, 2, 0)), tilt(a))
end

-- no mount; a new runner read fresh; a removed one forgotten
do
	local v = load(false)
	local body = part("Torso", MOUNT * CFrame.new(0, 3, 2))
	local before = body.CFrame
	v.set(runner({ body }, true))
	v.at(2)
	check("no_mount_nothing_moves", body.CFrame == before)
end
do
	local v = load()
	local a = part("Torso", MOUNT * CFrame.new(0, 3, 2))
	v.set(runner({ a }, false))
	v.at(1)
	-- the character changed: a new runner, its part placed by the server (unturned) at a different spot
	local relB = CFrame.new(0, 5, -4)
	local b = part("Torso", MOUNT * relB)
	v.set(runner({ b }, false))
	v.at(2)
	check("new_runner_read_fresh", same(b.CFrame.Position, expected(relB, 2, false)), b.CFrame.Position.Z)
	local moved = a.CFrame
	v.at(3)
	check("removed_runner_left_alone", a.CFrame == moved)
end

print(("[BEST_ROLL_VIEW] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
