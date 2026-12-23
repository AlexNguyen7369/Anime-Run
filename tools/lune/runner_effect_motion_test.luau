--!nonstrict
-- Offline test of Client/RunnerEffectMotion (trail / aura attachments of Shared/RunnerEffects, tag RunnerFxMotion). Only
-- tagged Attachments move (also those tagged before the script ran); an untagged one stops. Each frame, from its rest
-- CFrame FxBase: "orbit" circles at FxRadius in the plane FxTilt turns (flat by default), "orbitZ" circles round the wake in
-- the x-y plane, both at the angle FxPhase + FxSpin * time; "precess" turns in place (its position stays FxBase's); "box"
-- jumps to a point inside +-FxBox; "ring" to a point on the FxBox x-z ellipse. Reduced motion (UiMotion.Reduced) leaves every
-- one at FxBase. No FxBase, or no Parent: left alone.
-- RunnerEffectMotion runs with stubbed services, a CFrame whose rotation is identity (VectorToWorldSpace returns the vector,
-- so FxTilt is not judged beyond "flat by default") and a seeded Random; RenderStepped is driven by the test.
-- Run from the repo root: `lune run tools/lune/runner_effect_motion_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd
local SOURCE = fs.readFile(ROOT .. "/src/client/RunnerEffectMotion.client.luau")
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
		return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0, kind = "Vector3" }, V)
	end,
}
Vector3.zero = Vector3.new(0, 0, 0)

-- CFrame with an identity rotation: Rotation is the zero-position frame, + adds a vector, * adds positions.
local CFrame
local C = {}
C.__index = function(cf, k)
	if k == "Rotation" then
		return CFrame.at(Vector3.zero)
	end
	if k == "VectorToWorldSpace" then
		return function(_, v)
			return v
		end
	end
	return nil
end
C.__add = function(a, v)
	return CFrame.at(a.Position + v)
end
C.__mul = function(a, b)
	return CFrame.at(a.Position + b.Position)
end
CFrame = {
	at = function(p)
		return setmetatable({ Position = p, kind = "CFrame" }, C)
	end,
	new = function(x, y, z)
		if type(x) == "table" then
			return CFrame.at(x)
		end
		return CFrame.at(Vector3.new(x, y, z))
	end,
	Angles = function()
		return CFrame.at(Vector3.zero)
	end,
}
CFrame.identity = CFrame.at(Vector3.zero)

local function typeofStub(v)
	if type(v) == "table" and (v.kind == "CFrame" or v.kind == "Vector3") then
		return v.kind
	end
	return typeof(v)
end

local function attachment(className, attrs)
	local a = { ClassName = className or "Attachment", attrs = attrs or {}, Parent = {}, sets = 0 }
	a.CFrame = nil
	function a.IsA(_, k)
		return k == a.ClassName
	end
	function a.GetAttribute(_, n)
		return a.attrs[n]
	end
	return setmetatable({}, {
		__index = a,
		__newindex = function(_, k, v)
			if k == "CFrame" then
				a.sets += 1
			end
			a[k] = v
		end,
	})
end

local function load(preTagged)
	local added, removed = signal(), signal()
	local renderStepped = signal()
	local reduced = false
	local seed = 0
	local env = setmetatable({
		game = {
			GetService = function(_, n)
				if n == "CollectionService" then
					return {
						GetInstanceAddedSignal = function()
							return added
						end,
						GetInstanceRemovedSignal = function()
							return removed
						end,
						GetTagged = function()
							return preTagged or {}
						end,
					}
				elseif n == "RunService" then
					return { RenderStepped = renderStepped }
				elseif n == "ReplicatedStorage" then
					return {
						WaitForChild = function()
							return { RunnerEffects = { MOTION_TAG = "RunnerFxMotion" } }
						end,
					}
				end
				error(n)
			end,
		},
		script = { Parent = { UiMotion = {
			Reduced = function()
				return reduced
			end,
		} } },
		require = function(m)
			return m
		end,
		Vector3 = Vector3,
		CFrame = CFrame,
		typeof = typeofStub,
		Random = {
			new = function()
				return {
					NextNumber = function(_, lo, hi)
						seed = (seed * 1103515245 + 12345) % 2147483648
						return lo + (hi - lo) * (seed / 2147483648)
					end,
				}
			end,
		},
	}, { __index = _G })
	luau.load(SOURCE, { debugName = "RunnerEffectMotion", environment = env })()
	return {
		tag = function(o)
			added:Fire(o)
		end,
		untag = function(o)
			removed:Fire(o)
		end,
		step = function(dt)
			renderStepped:Fire(dt or 0.1)
		end,
		reduced = function(v)
			reduced = v
		end,
	}
end

local BASE = CFrame.new(10, 5, -3)
local function offset(a)
	return a.CFrame and (a.CFrame.Position - BASE.Position)
end
local function near(x, y)
	return math.abs(x - y) < EPS
end

-- tracking
do
	local pre = attachment("Attachment", { FxBase = BASE, FxMode = "box", FxBox = Vector3.new(1, 1, 1) })
	local v = load({ pre })
	local part = attachment("Part", { FxBase = BASE, FxMode = "box", FxBox = Vector3.new(1, 1, 1) })
	local late = attachment("Attachment", { FxBase = BASE, FxMode = "box", FxBox = Vector3.new(1, 1, 1) })
	v.tag(part)
	v.tag(late)
	v.step()
	check("pre_tagged_moves", pre.sets == 1, pre.sets)
	check("tagged_attachment_moves", late.sets == 1, late.sets)
	check("non_attachment_ignored", part.sets == 0, part.sets)
	v.untag(late)
	v.step()
	check("untagged_stops", late.sets == 1, late.sets)
	local noBase = attachment("Attachment", { FxMode = "box", FxBox = Vector3.new(1, 1, 1) })
	local unparented = attachment("Attachment", { FxBase = BASE, FxMode = "box", FxBox = Vector3.new(1, 1, 1) })
	unparented.Parent = nil
	v.tag(noBase)
	v.tag(unparented)
	v.step()
	check("no_base_left_alone", noBase.sets == 0, noBase.sets)
	check("no_parent_left_alone", unparented.sets == 0, unparented.sets)
end

-- the modes
do
	local orbit = attachment("Attachment", { FxBase = BASE, FxMode = "orbit", FxRadius = 2, FxSpin = 90, FxPhase = 0 })
	local orbitZ =
		attachment("Attachment", { FxBase = BASE, FxMode = "orbitZ", FxRadius = 3, FxSpin = 90, FxPhase = 0 })
	local precess = attachment("Attachment", { FxBase = BASE, FxMode = "precess", FxSpin = 45 })
	local box = attachment("Attachment", { FxBase = BASE, FxMode = "box", FxBox = Vector3.new(1, 2, 3) })
	local ring = attachment("Attachment", { FxBase = BASE, FxMode = "ring", FxBox = Vector3.new(4, 0, 2) })
	local v = load()
	for _, a in { orbit, orbitZ, precess, box, ring } do
		v.tag(a)
	end
	local orbitSeen, boxSeen, boxIn, ringOn = {}, {}, true, true
	for step = 1, 8 do
		v.step(0.25)
		local o = offset(orbit)
		-- at time t the angle is FxPhase + rad(FxSpin) * t
		local t = step * 0.25
		local a = math.rad(90) * t
		check(
			"orbit_angle_t" .. step,
			near(o.X, math.cos(a) * 2) and near(o.Z, math.sin(a) * 2) and near(o.Y, 0),
			("%.3f,%.3f,%.3f"):format(o.X, o.Y, o.Z)
		)
		table.insert(orbitSeen, ("%.3f,%.3f"):format(o.X, o.Z))
		local z = offset(orbitZ)
		if step == 1 then
			check("orbitZ_radius", near(z.Magnitude, 3), z.Magnitude)
			check("orbitZ_in_xy_plane", near(z.Z, 0), z.Z)
			check("precess_stays_in_place", near(offset(precess).Magnitude, 0), offset(precess).Magnitude)
		end
		local b = offset(box)
		boxIn = boxIn and math.abs(b.X) <= 1 and math.abs(b.Y) <= 2 and math.abs(b.Z) <= 3
		table.insert(boxSeen, ("%.3f"):format(b.X))
		local r = offset(ring)
		ringOn = ringOn and near((r.X / 4) ^ 2 + (r.Z / 2) ^ 2, 1) and near(r.Y, 0)
	end
	check("orbit_moves", orbitSeen[1] ~= orbitSeen[2])
	check("box_inside_bounds", boxIn)
	check("box_jumps", boxSeen[1] ~= boxSeen[2])
	check("ring_on_ellipse", ringOn)

	-- reduced motion: every mode at rest on FxBase
	v.reduced(true)
	v.step(0.25)
	local rest = true
	for _, a in { orbit, orbitZ, precess, box, ring } do
		rest = rest and near(offset(a).Magnitude, 0)
	end
	check("reduced_all_at_base", rest)
end

print(("[RUNNER_EFFECT_MOTION] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
