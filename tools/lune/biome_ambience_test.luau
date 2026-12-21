--!nonstrict
-- Offline test of Client/BiomeAmbience (docs/BIOME_DRESSING_SPEC.md "Ambient motion"). Tagged models only (BiomeSpin /
-- BiomeBob; a non-Model is ignored; untagging stops it), about the server's BasePivot (not GetPivot):
--   BiomeSpin turns about its vertical axis in place at SPIN_SPEED; BiomeBob rises and falls within BOB_HEIGHT and rocks,
--   staying over its pivot's x / z;
--   only props within AMBIENCE_DISTANCE of the camera move;
--   a ReducedStill model, while the player's ReduceEffects is on, goes back to rest once and then stays still; other tagged
--   props keep moving under REDUCED EFFECTS;
--   a part that streams in later (at the rest pose) is moved to the current pose.
-- Rates, heights and distances are read from the source, so a retune keeps the test green. BiomeAmbience runs with stubbed
-- services, a rotation-matrix CFrame stub, fake models and a manual os.clock.
-- Run from the repo root: `lune run tools/lune/biome_ambience_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd
local SOURCE = fs.readFile(ROOT .. "/src/client/BiomeAmbience.client.luau")
local function num(name)
	local v = tonumber(string.match(SOURCE, "\nlocal " .. name .. " = ([%d%.]+)"))
	assert(v, name .. " not found in BiomeAmbience's source")
	return v
end
local SPIN, BOB_HEIGHT, DISTANCE, INTERVAL =
	num("SPIN_SPEED"), num("BOB_HEIGHT"), num("AMBIENCE_DISTANCE"), num("NEAR_INTERVAL")
local BOB_RATE = num("BOB_RATE")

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
		local entry = { fn = fn }
		table.insert(self.handlers, entry)
		return {
			Disconnect = function()
				entry.fn = nil
			end,
		}
	end
	function s:Fire(...)
		for _, h in self.handlers do
			if h.fn then
				h.fn(...)
			end
		end
	end
	return s
end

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
local function isRest(cf, rest)
	if not same(cf.Position, rest.Position) then
		return false
	end
	for i = 1, 3 do
		for j = 1, 3 do
			if math.abs(cf.R[i][j] - rest.R[i][j]) > 1e-4 then
				return false
			end
		end
	end
	return true
end

-- A fake model: PivotTo moves its parts by target * WorldPivot^-1, as the engine does.
local function model(attrs, pivot, className)
	local m = {
		ClassName = className or "Model",
		attrs = attrs,
		pivot = pivot,
		WorldPivot = pivot,
		parts = {},
		DescendantAdded = signal(),
		poses = {},
	}
	function m.IsA(_, k)
		return k == m.ClassName
	end
	function m.GetAttribute(_, n)
		return m.attrs[n]
	end
	function m.GetPivot()
		return m.pivot
	end
	function m.PivotTo(_, cf)
		local delta = cf * m.WorldPivot:Inverse()
		for _, p in m.parts do
			p.CFrame = delta * p.CFrame
		end
		m.pivot = cf
		table.insert(m.poses, cf)
	end
	function m.addPart(cf)
		local p = { CFrame = cf }
		function p.IsA(_, k)
			return k == "BasePart"
		end
		table.insert(m.parts, p)
		m.DescendantAdded:Fire(p)
		return p
	end
	return m
end

local function load(tagged)
	local added, removed = { BiomeSpin = signal(), BiomeBob = signal() }, { BiomeSpin = signal(), BiomeBob = signal() }
	local renderStepped = signal()
	local now = 0
	local playerAttrs = {}
	local camera = { CFrame = CFrame.new(0, 0, 0) }
	local services = {
		CollectionService = {
			GetTagged = function(_, kind)
				return tagged and tagged[kind] or {}
			end,
			GetInstanceAddedSignal = function(_, kind)
				return added[kind]
			end,
			GetInstanceRemovedSignal = function(_, kind)
				return removed[kind]
			end,
		},
		Players = { LocalPlayer = {
			GetAttribute = function(_, n)
				return playerAttrs[n]
			end,
		} },
		RunService = { RenderStepped = renderStepped },
		Workspace = { CurrentCamera = camera },
	}
	local env = setmetatable({
		game = {
			GetService = function(_, n)
				return services[n]
			end,
		},
		CFrame = CFrame,
		os = setmetatable({
			clock = function()
				return now
			end,
		}, { __index = os }),
	}, { __index = _G })
	luau.load(SOURCE, { debugName = "BiomeAmbience", environment = env })()
	return {
		tag = function(kind, m)
			added[kind]:Fire(m)
		end,
		untag = function(kind, m)
			removed[kind]:Fire(m)
		end,
		at = function(t)
			now = t
			renderStepped:Fire()
		end,
		reduce = function(v)
			playerAttrs.ReduceEffects = v
		end,
		camera = camera,
	}
end

-- spin and bob, about BasePivot, near only
do
	local restSpin = CFrame.new(10, 2, 5)
	local spin = model({ BasePivot = restSpin }, CFrame.new(999, 999, 999)) -- GetPivot is wrong on purpose
	local restBob = CFrame.new(-20, 0, 8)
	local bob = model({ BasePivot = restBob }, restBob)
	local far = model({ BasePivot = CFrame.new(DISTANCE + 50, 0, 0) }, CFrame.new(DISTANCE + 50, 0, 0))
	local notModel = model({ BasePivot = restSpin }, restSpin, "Part")
	local v = load({ BiomeSpin = { spin } })
	v.tag("BiomeBob", bob)
	v.tag("BiomeSpin", far)
	v.tag("BiomeSpin", notModel)
	local t = 1.3
	v.at(t)
	local pose = spin.poses[#spin.poses]
	check("spin_moves", pose ~= nil)
	if pose then
		check("spin_about_base_pivot_in_place", same(pose.Position, restSpin.Position), pose.Position.X)
		check("spin_turns_about_vertical", same(mat(pose.R, Vector3.new(0, 1, 0)), Vector3.new(0, 1, 0)))
		local want = restSpin * CFrame.Angles(0, t * SPIN, 0)
		check("spin_angle_at_rate", isRest(pose, want), pose.R[1][1])
	end
	local heights, rocked = {}, false
	local STEPS = 40 -- one full bob period (2 pi / BOB_RATE), so the top and bottom are both seen whatever the rate
	for i = 1, STEPS do
		v.at(t + i * (2 * math.pi / BOB_RATE) / STEPS)
		local p = bob.poses[#bob.poses]
		table.insert(heights, p.Position.Y - restBob.Position.Y)
		check(
			"bob_over_its_pivot_" .. i,
			math.abs(p.Position.X - restBob.Position.X) < 1e-4 and math.abs(p.Position.Z - restBob.Position.Z) < 1e-4
		)
		rocked = rocked or math.abs(p.R[2][1]) > 1e-4
	end
	local lo, hi = math.min(table.unpack(heights)), math.max(table.unpack(heights))
	check("bob_within_height", lo >= -BOB_HEIGHT - 1e-6 and hi <= BOB_HEIGHT + 1e-6, ("%.3f..%.3f"):format(lo, hi))
	check("bob_rises_and_falls", hi > BOB_HEIGHT / 2 and lo < -BOB_HEIGHT / 2, ("%.3f..%.3f"):format(lo, hi))
	check("bob_rocks", rocked)
	check("far_prop_still", #far.poses == 0, #far.poses)
	check("non_model_ignored", #notModel.poses == 0, #notModel.poses)
	-- untagged: stops
	local n = #spin.poses
	v.untag("BiomeSpin", spin)
	v.at(t + 5)
	check("untagged_stops", #spin.poses == n, #spin.poses - n)
end

-- REDUCED EFFECTS: ReducedStill back to rest once, then still; other props keep moving
do
	local rest = CFrame.new(0, 0, 0)
	local still = model({ BasePivot = rest, ReducedStill = true }, rest)
	local part = still.addPart(CFrame.new(1, 0, 0))
	local other = model({ BasePivot = CFrame.new(5, 0, 0) }, CFrame.new(5, 0, 0))
	local v = load({ BiomeSpin = { still, other } })
	v.at(1)
	check("reduced_still_moves_normally", not isRest(still.pivot, rest))
	v.reduce(true)
	v.at(1 + INTERVAL)
	check("reduced_still_back_to_rest", isRest(still.pivot, rest))
	check("reduced_still_part_back_at_rest", same(part.CFrame.Position, Vector3.new(1, 0, 0)), part.CFrame.Position.Z)
	local n, m = #still.poses, #other.poses
	v.at(1 + 3 * INTERVAL)
	v.at(1 + 4 * INTERVAL)
	check("reduced_still_stays_still", #still.poses == n, #still.poses - n)
	check("other_props_keep_moving_reduced", #other.poses > m, #other.poses - m)
	v.reduce(false)
	v.at(1 + 6 * INTERVAL)
	check("moves_again_after_reduce_off", #still.poses > n, #still.poses - n)
end

-- a part that streams in later joins the current pose
do
	local rest = CFrame.new(0, 0, 0)
	local m = model({ BasePivot = rest }, rest)
	local v = load({ BiomeSpin = { m } })
	local t = 2
	v.at(t)
	local late = m.addPart(CFrame.new(3, 1, 0)) -- arrives at the rest pose
	local want = (rest * CFrame.Angles(0, t * SPIN, 0)) * CFrame.new(3, 1, 0)
	check("late_part_joins_current_pose", same(late.CFrame.Position, want.Position), late.CFrame.Position.X)
	v.at(t + 0.5)
	local want2 = (rest * CFrame.Angles(0, (t + 0.5) * SPIN, 0)) * CFrame.new(3, 1, 0)
	check("late_part_follows_after", same(late.CFrame.Position, want2.Position), late.CFrame.Position.X)
end

print(("[BIOME_AMBIENCE] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
