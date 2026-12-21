--!nonstrict
-- Offline test of Client/SidekickAltarView (design doc 4.36, docs/SIDEKICK_SPEC.md "Summon altar"; Sakura Dojo Hub item 5,
-- owner 2026-11-30). Once SidekickModels is Ready, the current rotation's Mythic is shown as Workspace.SidekickAltarModel,
-- a clone whose parts are anchored and inert and whose scripts are removed; a new rotation swaps it, an unchanged one
-- does not rebuild it; no Mythic in the rotation, nothing shown. The altar is always the open one (PlazaPieceLook.Altar
-- false, the locked look is scrapped). While the altar's ModelSpot is streamed out the model is removed, and it comes back
-- with the spot. It turns near the camera, holds still farther than TURN_DISTANCE, and never turns with Reduced Motion.
-- SidekickAltarView runs with stubbed services, a translation-only CFrame and fake instances; RenderStepped is driven.
-- Run from the repo root: `lune run tools/lune/sidekick_altar_view_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd
local SOURCE = fs.readFile(ROOT .. "/src/client/SidekickAltarView.client.luau")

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
	function s:Wait()
		error("Wait not expected: the spot is present at load")
	end
	return s
end

-- Vector3 and a translation-only CFrame.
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
C.__index = {
	ToObjectSpace = function(a, b)
		return CFrame.at(b.Position - a.Position)
	end,
}
C.__mul = function(a, b)
	return CFrame.at(a.Position + b.Position)
end
C.__add = function(a, v)
	return CFrame.at(a.Position + v)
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
CFrame.identity = CFrame.new(0, 0, 0)

local KIND = {
	Part = { BasePart = true },
	MeshPart = { BasePart = true },
	Script = { Script = true },
	LocalScript = { LocalScript = true },
}
local function instance(className, name)
	local self = {
		ClassName = className,
		Name = name or className,
		children = {},
		destroyed = false,
		pivots = 0,
		attrs = {},
		changed = {},
		ChildAdded = signal(),
		DescendantAdded = signal(),
	}
	local fields = {}
	local obj
	obj = setmetatable({}, {
		__index = function(_, k)
			if k == "Parent" then
				return fields.Parent
			end
			if self[k] ~= nil then
				return self[k]
			end
			for _, c in self.children do -- a child by name, as an Instance indexes
				if c.Name == k then
					return c
				end
			end
			return nil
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
	function self.FindFirstChild(_, n, deep)
		for _, c in self.children do
			if c.Name == n then
				return c
			end
			if deep then
				local hit = c:FindFirstChild(n, true)
				if hit then
					return hit
				end
			end
		end
		return nil
	end
	function self.WaitForChild(me, n)
		return me:FindFirstChild(n)
	end
	function self.GetAttribute(_, n)
		return self.attrs[n]
	end
	function self.SetAttribute(_, n, v)
		self.attrs[n] = v
		if self.changed[n] then
			self.changed[n]:Fire()
		end
	end
	function self.GetAttributeChangedSignal(_, n)
		self.changed[n] = self.changed[n] or signal()
		return self.changed[n]
	end
	-- Model API
	self.pivot = CFrame.new(0, 0, 0)
	self.scaleValue = 1
	function self.Clone()
		local copy = instance(className, self.Name)
		for _, c in self.children do
			local cc = c:Clone()
			cc.Parent = copy
		end
		return copy
	end
	function self.GetBoundingBox()
		return self.pivot, Vector3.new(2, 4, 2)
	end
	function self.GetScale()
		return self.scaleValue
	end
	function self.ScaleTo(_, s)
		self.scaleValue = s
	end
	function self.PivotTo(_, cf)
		self.pivots += 1
		self.pivot = cf
	end
	function self.GetPivot()
		return self.pivot
	end
	return obj
end

local function load(opts)
	opts = opts or {}
	local renderStepped = signal()
	local workspace = instance("Workspace")
	workspace.CurrentCamera = { Focus = CFrame.new(0, 0, 0) }
	local area = instance("Folder", "SpawnArea")
	area.Parent = workspace
	local altar = instance("Model", "SidekickAltar")
	altar.Parent = area
	local function newSpot()
		local s = instance("Attachment", "ModelSpot")
		s.WorldCFrame = CFrame.new(5, 0, 0)
		s.WorldPosition = Vector3.new(5, 0, 0)
		return s
	end
	local spot = newSpot()
	spot.Parent = altar

	local replicated = instance("ReplicatedStorage")
	local sharedFolder = instance("Folder", "Shared")
	sharedFolder.Parent = replicated
	local models = instance("Folder", "SidekickModels")
	models.Parent = replicated
	local function sidekickModel(id)
		local m = instance("Model", id)
		local p = instance("Part", "Body")
		p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = false, true, true, true
		p.Parent = m
		local sc = instance("Script", "Spin")
		sc.Parent = m
		m.Parent = models
		return m
	end
	for _, id in { "sk_mythic_a", "sk_mythic_b", "sk_rare" } do
		sidekickModel(id)
	end

	local rotation = { Ids = opts.ids or { "sk_rare", "sk_mythic_a" } }
	local rows = { sk_mythic_a = "Mythic", sk_mythic_b = "Mythic", sk_rare = "Rare", sk_rare2 = "Rare" }
	local altarCalls = {}
	local reducedMotion = false
	local modules = {
		SidekickConfig = {
			Get = function(id)
				return rows[id] and { Rarity = rows[id] } or nil
			end,
		},
		PlazaPieceLook = {
			Altar = function(locked)
				table.insert(altarCalls, locked)
			end,
		},
		PlazaPieces = {
			AltarModelSize = function()
				return 8
			end,
			ALTAR_TAGS = { "AltarTop" },
		},
	}
	for name, m in modules do
		local holder = instance("ModuleScript", name)
		holder.module = m
		holder.Parent = sharedFolder
	end
	local siblings = {
		SidekickView = {
			Rotation = function()
				return rotation
			end,
		},
		UiMotion = {
			Reduced = function()
				return reducedMotion
			end,
		},
	}
	local services = {
		CollectionService = {
			GetInstanceAddedSignal = function()
				return signal()
			end,
		},
		ReplicatedStorage = replicated,
		RunService = { RenderStepped = renderStepped },
		Workspace = workspace,
	}
	local env = setmetatable({
		game = {
			GetService = function(_, n)
				return services[n]
			end,
		},
		script = { Parent = {
			WaitForChild = function(_, n)
				return siblings[n]
			end,
		} },
		require = function(m)
			return type(m) == "table" and m.module or m
		end,
		Vector3 = Vector3,
		CFrame = CFrame,
	}, { __index = _G })
	models:SetAttribute("Ready", opts.ready ~= false)
	luau.load(SOURCE, { debugName = "SidekickAltarView", environment = env })()

	local api = { models = models, altarCalls = altarCalls, workspace = workspace, area = area }
	function api.shown()
		return workspace:FindFirstChild("SidekickAltarModel")
	end
	function api.rotate(ids)
		rotation = { Ids = ids }
		replicated:SetAttribute("SidekickRotation", tostring(math.random()))
	end
	function api.step(dt)
		renderStepped:Fire(dt)
	end
	function api.reduced(v)
		reducedMotion = v
	end
	function api.streamOut()
		spot.Parent = nil
		replicated:SetAttribute("SidekickRotation", "same-ids") -- any refresh trigger
	end
	function api.streamIn()
		spot = newSpot()
		spot.Parent = altar
		area.DescendantAdded:Fire(spot)
	end
	function api.focus(x)
		workspace.CurrentCamera.Focus = CFrame.new(x, 0, 0)
	end
	return api
end

-- Not Ready: nothing shown; Ready: the Mythic shown
do
	local v = load({ ready = false })
	check("not_ready_nothing_shown", v.shown() == nil)
	v.models:SetAttribute("Ready", true)
	local m = v.shown()
	check("ready_shows_model", m ~= nil)
	if m then
		local body, scripts = m:FindFirstChild("Body"), 0
		for _, d in m:GetDescendants() do
			if d.ClassName == "Script" or d.ClassName == "LocalScript" then
				scripts += 1
			end
		end
		check(
			"clone_parts_inert",
			body ~= nil
				and body.Anchored == true
				and body.CanCollide == false
				and body.CanTouch == false
				and body.CanQuery == false
		)
		check("clone_scripts_removed", scripts == 0, scripts)
		check("clone_scaled_to_altar", m.scaleValue == 8 / 4, m.scaleValue)
	end
	local locked = false
	for _, l in v.altarCalls do
		locked = locked or l ~= false
	end
	check("altar_always_open", #v.altarCalls > 0 and not locked, #v.altarCalls)
end

-- Swaps on a new rotation; an unchanged one keeps the same model
do
	local v = load()
	local first = v.shown()
	check("first_mythic_shown", first ~= nil)
	v.rotate({ "sk_rare", "sk_mythic_a" })
	check("same_rotation_not_rebuilt", v.shown() == first and not first.destroyed)
	v.rotate({ "sk_mythic_b", "sk_rare" })
	local second = v.shown()
	check("new_rotation_swaps", second ~= nil and second ~= first and first.destroyed == true)
	local count = 0
	for _, c in v.workspace.children do
		if c.Name == "SidekickAltarModel" then
			count += 1
		end
	end
	check("only_one_model", count == 1, count)
	v.rotate({ "sk_rare", "sk_rare2" })
	check("no_mythic_nothing_shown", v.shown() == nil and second.destroyed == true)
end

-- Streamed out: removed; back with the spot: shown again
do
	local v = load()
	local first = v.shown()
	v.streamOut()
	check("streamed_out_removed", v.shown() == nil and first.destroyed == true)
	v.streamIn()
	check("streamed_in_shown_again", v.shown() ~= nil)
end

-- Turning: near yes, Reduced Motion no, far no
do
	local v = load()
	local m = v.shown()
	local base = m.pivots
	v.step(0.1)
	check("turns_near_camera", m.pivots == base + 1, m.pivots - base)
	v.reduced(true)
	v.step(0.1)
	check("reduced_motion_no_turn", m.pivots == base + 1, m.pivots - base)
	v.reduced(false)
	v.focus(10000)
	v.step(0.1)
	check("far_holds_still", m.pivots == base + 1, m.pivots - base)
end

print(("[SIDEKICK_ALTAR_VIEW] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
