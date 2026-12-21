--!nonstrict
-- Offline test of Client/PowerUpView (design doc 4.44, docs/POWERUP_SPEC.md "Client"; owner 2026-11-11 idle motion). The
-- owner's RunEvent "PowerUps" draws one ring (Workspace.PowerUps/PowerUp<Id>, 16 rim pieces) per entry not yet Taken; a
-- newer "PowerUps" replaces the set; "PowerUpTaken" pops that ring and removes it after the pop, leaving the others; the
-- run's end (RunSlot nil) clears every ring. Idle: a ring near the camera turns (PivotTo) and its light breathes; with
-- REDUCED EFFECTS the turn stays and the light is off; a ring farther than TURN_DISTANCE holds still. A route folder that
-- has not replicated yet is retried until it lands. Bad events draw nothing.
-- PowerUpView runs with stubbed services, a translation-only CFrame and fake instances; RenderStepped and task.wait are
-- driven by the test.
-- Run from the repo root: `lune run tools/lune/powerup_view_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd
local SOURCE = fs.readFile(ROOT .. "/src/client/PowerUpView.client.luau")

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

-- Vector3 and a translation-only CFrame (rotations are identity: the test judges behaviour, not geometry).
local Vector3
local V = {}
V.__index = function(v, k)
	if k == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	end
	return nil
end
V.__add = function(a, b)
	return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z)
end
V.__sub = function(a, b)
	return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z)
end
Vector3 = {
	new = function(x, y, z)
		return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V)
	end,
}
local CFrame
local C = {}
C.__mul = function(a, b)
	return CFrame.at(a.Position + b.Position)
end
CFrame = {
	at = function(p)
		return setmetatable({ Position = p }, C)
	end,
	new = function(x, y, z)
		return CFrame.at(Vector3.new(x, y, z))
	end,
	Angles = function()
		return CFrame.new(0, 0, 0)
	end,
}

-- Fake instances: Parent links children; Destroy unlinks and marks; IsA knows Part / Model / Folder kinds.
local KIND = { Part = { BasePart = true, Part = true }, Model = { Model = true }, Folder = { Folder = true } }
local function instance(className)
	local self = { ClassName = className, Name = className, children = {}, destroyed = false, pivots = 0 }
	local fields = {}
	local obj
	obj = setmetatable({}, {
		__index = function(_, k)
			if k == "Parent" then
				return fields.Parent
			end
			return self[k]
		end,
		__newindex = function(t, k, v)
			if k == "Parent" then
				if fields.Parent then
					local list = fields.Parent.children
					for i, c in list do
						if c == t then
							table.remove(list, i)
							break
						end
					end
				end
				fields.Parent = v
				if v then
					table.insert(v.children, t)
				end
			else
				self[k] = v
			end
		end,
	})
	function self.IsA(_, kind)
		return kind == className or (KIND[className] and KIND[className][kind]) == true
	end
	function self.Destroy(me)
		self.destroyed = true
		me.Parent = nil
	end
	function self.GetDescendants()
		local out = {}
		local function walk(o)
			for _, c in o.children do
				table.insert(out, c)
				walk(c)
			end
		end
		walk(obj)
		return out
	end
	function self.FindFirstChild(_, n)
		for _, c in self.children do
			if c.Name == n then
				return c
			end
		end
		return nil
	end
	function self.PivotTo()
		self.pivots += 1
	end
	function self.ScaleTo(_, s)
		self.scale = s
	end
	return obj
end

-- One fresh PowerUpView. routes: Route key -> route table (nil = not replicated yet).
local function load()
	local runEvent = { OnClientEvent = signal() }
	local renderStepped = signal()
	local attrs, changed = {}, {}
	local player = {
		GetAttribute = function(_, n)
			return attrs[n]
		end,
		GetAttributeChangedSignal = function(_, n)
			changed[n] = changed[n] or signal()
			return changed[n]
		end,
	}
	local function setAttr(n, v)
		attrs[n] = v
		if changed[n] then
			changed[n]:Fire()
		end
	end
	local workspace = instance("Workspace")
	workspace.CurrentCamera = { Focus = CFrame.new(0, 0, 0) }
	local routes = {}
	local shared = {
		PathDriver = {
			PoseAt = function(_, _, dist)
				return CFrame.new(dist, 0, 0)
			end,
		},
		PowerUpConfig = { COLORS = {} },
		WorldLabel = {
			Tag = function(board)
				return board
			end,
		},
	}
	local sharedFolder = setmetatable({
		WaitForChild = function(_, n)
			return shared[n]
		end,
	}, { __index = shared })
	local replicated = {
		WaitForChild = function(_, n)
			if n == "Shared" then
				return sharedFolder
			end
			assert(n == "Remotes", n)
			return {
				WaitForChild = function(_, m)
					assert(m == "RunEvent", m)
					return runEvent
				end,
			}
		end,
	}
	local services = {
		Players = { LocalPlayer = player },
		ReplicatedStorage = replicated,
		RunService = { RenderStepped = renderStepped },
		Workspace = workspace,
	}
	local sleepers = {}
	local runnerVisual = {
		RouteOf = function(key)
			return routes[key]
		end,
	}
	local env = setmetatable({
		game = {
			GetService = function(_, n)
				return services[n]
			end,
		},
		script = {
			Parent = {
				WaitForChild = function(_, n)
					assert(n == "RunnerVisual", n)
					return runnerVisual
				end,
			},
		},
		require = function(m)
			return m
		end,
		Instance = { new = instance },
		Vector3 = Vector3,
		CFrame = CFrame,
		Color3 = {
			new = function(...)
				return { ... }
			end,
		},
		UDim2 = {
			fromScale = function(...)
				return { ... }
			end,
		},
		Enum = setmetatable({}, {
			__index = function(_, k)
				return setmetatable({}, {
					__index = function(_, m)
						return k .. "." .. m
					end,
				})
			end,
		}),
		task = {
			spawn = function(fn, ...)
				local co = coroutine.create(fn)
				assert(coroutine.resume(co, ...))
			end,
			wait = function()
				table.insert(sleepers, coroutine.running())
				coroutine.yield()
			end,
		},
	}, { __index = _G })
	luau.load(SOURCE, { debugName = "PowerUpView", environment = env })()
	local folder
	for _, c in workspace.children do
		if c.Name == "PowerUps" then
			folder = c
		end
	end
	local api = {}
	function api.fire(ev)
		runEvent.OnClientEvent:Fire(ev)
	end
	function api.step(dt)
		renderStepped:Fire(dt)
	end
	function api.rings()
		local out = {}
		for _, c in folder and folder.children or {} do
			out[c.Name] = c
		end
		return out
	end
	function api.count()
		local n = 0
		for _ in api.rings() do
			n += 1
		end
		return n
	end
	function api.wake()
		local list = table.clone(sleepers)
		table.clear(sleepers)
		for _, co in list do
			if coroutine.status(co) == "suspended" then
				assert(coroutine.resume(co))
			end
		end
	end
	api.setAttr, api.routes, api.folder, api.camera = setAttr, routes, folder, workspace.CurrentCamera
	return api
end

local function rimCount(model)
	local n = 0
	for _, c in model.children do
		if c.Name == "Rim" then
			n += 1
		end
	end
	return n
end
local function lightOf(model)
	local hub = model:FindFirstChild("Hub")
	return hub and hub:FindFirstChild("PointLight")
end
local ROUTE = { Wps = {}, Arc = {}, Closed = false }

do
	local v = load()
	check("folder_made", v.folder ~= nil and v.folder.Name == "PowerUps")
	v.routes.r1 = ROUTE
	-- bad events draw nothing
	v.fire("PowerUps")
	v.fire({ Kind = "PowerUps", Route = "r1", List = "x" })
	check("bad_events_draw_nothing", v.count() == 0, v.count())

	v.fire({
		Kind = "PowerUps",
		Route = "r1",
		List = {
			{ Id = 1, Kind = "Speed", Dist = 40 },
			{ Id = 2, Kind = "Stamina", Dist = 90 },
			{ Id = 3, Kind = "Speed", Dist = 120, Taken = true },
			{ Id = 4, Kind = "Speed", Dist = "far" },
		},
	})
	local r = v.rings()
	check("one_ring_per_untaken_entry", v.count() == 2 and r.PowerUp1 ~= nil and r.PowerUp2 ~= nil, v.count())
	check("taken_entry_not_drawn", r.PowerUp3 == nil)
	check(
		"ring_has_16_rim_pieces",
		r.PowerUp1 ~= nil and rimCount(r.PowerUp1) == 16,
		r.PowerUp1 and rimCount(r.PowerUp1)
	)

	-- idle: near rings turn and glow; REDUCED EFFECTS keeps the turn, light off
	v.step(0.1)
	check("near_ring_turns", r.PowerUp1.pivots == 1, r.PowerUp1.pivots)
	check("light_on", lightOf(r.PowerUp1).Enabled == true)
	v.setAttr("ReduceEffects", true)
	v.step(0.1)
	check("reduced_still_turns", r.PowerUp1.pivots == 2, r.PowerUp1.pivots)
	check("reduced_light_off", lightOf(r.PowerUp1).Enabled == false)
	v.setAttr("ReduceEffects", nil)

	-- far from the camera focus a ring holds still
	v.camera.Focus = CFrame.new(10000, 0, 0)
	local before = r.PowerUp1.pivots
	v.step(0.1)
	check("far_ring_holds_still", r.PowerUp1.pivots == before, r.PowerUp1.pivots)
	v.camera.Focus = CFrame.new(0, 0, 0)

	-- taken: pops, then is removed after the pop; the other ring stays
	v.fire({ Kind = "PowerUpTaken", Id = 1 })
	v.step(0.1)
	check("taken_ring_pops", r.PowerUp1.scale ~= nil and r.PowerUp1.scale > 1, r.PowerUp1.scale)
	check("taken_ring_still_there_mid_pop", v.rings().PowerUp1 ~= nil)
	v.step(0.3)
	check("taken_ring_removed_after_pop", v.rings().PowerUp1 == nil and r.PowerUp1.destroyed == true)
	check("other_ring_stays", v.rings().PowerUp2 ~= nil)

	-- a newer set replaces the old one
	v.fire({ Kind = "PowerUps", Route = "r1", List = { { Id = 7, Kind = "Speed", Dist = 10 } } })
	check(
		"new_set_replaces_old",
		v.count() == 1 and v.rings().PowerUp7 ~= nil and r.PowerUp2.destroyed == true,
		v.count()
	)

	-- the run ends: no rings left
	v.setAttr("RunSlot", 2)
	check("rings_kept_while_running", v.count() == 1, v.count())
	v.setAttr("RunSlot", nil)
	check("run_end_clears_rings", v.count() == 0, v.count())
end

-- a route that replicates after the event: retried until it lands
do
	local v = load()
	v.fire({ Kind = "PowerUps", Route = "late", List = { { Id = 5, Kind = "Speed", Dist = 30 } } })
	check("no_route_no_ring_yet", v.count() == 0, v.count())
	v.wake()
	check("still_waiting_without_route", v.count() == 0, v.count())
	v.routes.late = ROUTE
	v.wake()
	check("drawn_once_route_lands", v.count() == 1 and v.rings().PowerUp5 ~= nil, v.count())
end

print(("[POWERUP_VIEW] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
