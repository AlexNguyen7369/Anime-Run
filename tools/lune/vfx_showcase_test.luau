--!nonstrict
-- Offline test of Client/VfxShowcase (docs/ADMIN_COMMANDS_SPEC.md 7 "VFX showcase area"). Checked every 1 s:
--   while the local avatar's root is within VfxArea.SHOW_RADIUS of VfxArea.CENTER, a local Workspace folder "VfxShowcase"
--   holds one runner per VfxArea item, in order: the starter's model (CharacterCatalog.STARTER_ID), named for the item,
--   wearing it through RunnerEffects.ApplyProfile(kind, id); far away, or with no character, nothing is built;
--   each Heartbeat, each runner goes round its own lane centre (VfxArea.LaneCentre(i)) at the aura or trail loop radius, at
--   hip height, covering SPEED studs per second along the loop and facing along it; the run cycle advances at SPEED;
--   leaving destroys the folder and stops the stepping; coming back builds it fresh.
-- Radii and speed are read from the source (**proposed**); VfxArea is stubbed. Nothing here replicates: the script makes
-- no remote call (the stubs offer none).
-- Run from the repo root: `lune run tools/lune/vfx_showcase_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd
local SOURCE = fs.readFile(ROOT .. "/src/client/VfxShowcase.client.luau")
local TRAIL_RADIUS, AURA_RADIUS, SPEED =
	string.match(SOURCE, "\nlocal TRAIL_RADIUS, AURA_RADIUS, SPEED = ([%d%.]+), ([%d%.]+), ([%d%.]+)")
TRAIL_RADIUS, AURA_RADIUS, SPEED = tonumber(TRAIL_RADIUS), tonumber(AURA_RADIUS), tonumber(SPEED)
assert(
	TRAIL_RADIUS and AURA_RADIUS and SPEED,
	"VfxShowcase's TRAIL_RADIUS / AURA_RADIUS / SPEED not found in its source"
)
local HIP = 2.5 -- stubbed RunnerFactory.HIP_HEIGHT
local SHOW_RADIUS = 400 -- stubbed VfxArea
local EPS = 1e-4

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail ~= nil and tostring(detail) or ""))
	end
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
	elseif k == "Unit" then
		local m = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
		return Vector3.new(v.X / m, v.Y / m, v.Z / m)
	end
	return nil
end
Vector3 = {
	new = function(x, y, z)
		return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0 }, V)
	end,
}
local CENTER = Vector3.new(5000, 0, 0)
local ITEMS = { { "Trail", "rainbow_trail" }, { "Aura", "azure_aura" }, { "Trail", "void_trail" } }
local function laneCentre(i)
	return CENTER + Vector3.new((i - 2) * 38, 0, 0)
end

local function load()
	local heartbeat = { handlers = {} }
	function heartbeat:Connect(fn)
		local entry = { fn = fn }
		table.insert(self.handlers, entry)
		return {
			Disconnect = function()
				entry.fn = nil
			end,
		}
	end
	local function beat(dt)
		for _, h in heartbeat.handlers do
			if h.fn then
				h.fn(dt)
			end
		end
	end
	local workspace = { children = {} }
	local built, profiles, poses, advances = {}, {}, {}, {}
	local player = { Character = nil }
	local Shared = {
		CharacterCatalog = { STARTER_ID = "starter" },
		RunnerFactory = {
			HIP_HEIGHT = HIP,
			build = function(id)
				local m = { Name = "Model", characterId = id }
				table.insert(built, m)
				return m
			end,
		},
		RunnerEffects = {
			ApplyProfile = function(model, kind, id)
				table.insert(profiles, { model = model, kind = kind, id = id })
			end,
		},
		VfxArea = { Items = ITEMS, CENTER = CENTER, SHOW_RADIUS = SHOW_RADIUS, LaneCentre = laneCentre },
	}
	function Shared.WaitForChild(_, n)
		return Shared[n]
	end
	local function instance(className)
		local inst = { ClassName = className, destroyed = false }
		return setmetatable({}, {
			__index = function(_, k)
				if k == "Destroy" then
					return function()
						inst.destroyed = true
						if workspace.children[inst.Name] == inst.self then
							workspace.children[inst.Name] = nil
						end
					end
				end
				return inst[k]
			end,
			__newindex = function(t, k, v)
				inst[k] = v
				if k == "Parent" and v == workspace then
					inst.self = t
					workspace.children[inst.Name] = t
				end
			end,
		})
	end
	local services = {
		Players = { LocalPlayer = player },
		RunService = { Heartbeat = heartbeat },
		Workspace = workspace,
		ReplicatedStorage = {
			WaitForChild = function(_, n)
				assert(n == "Shared", n)
				return Shared
			end,
		},
	}
	local env = setmetatable({
		game = {
			GetService = function(_, n)
				return services[n]
			end,
		},
		script = { Parent = { RunnerVisual = "RunnerVisual" } },
		require = function(m)
			if m == "RunnerVisual" then
				return {
					Advance = function(phase, speed, dt)
						table.insert(advances, { speed = speed, dt = dt })
						return phase + speed * dt
					end,
					Pose = function(model, cf, phase, scale)
						table.insert(poses, { model = model, cf = cf, phase = phase, scale = scale })
					end,
				}
			end
			return m
		end,
		Instance = { new = instance },
		Vector3 = Vector3,
		CFrame = {
			lookAt = function(pos, at)
				return { Position = pos, Look = (at - pos).Unit }
			end,
		},
		task = {
			wait = function()
				coroutine.yield()
			end,
		},
	}, { __index = _G })
	local fn = luau.load(SOURCE, { debugName = "VfxShowcase", environment = env })
	local co = coroutine.create(fn)
	local function poll()
		local ok, err = coroutine.resume(co)
		assert(ok, err)
	end
	poll() -- runs to the first 1 s wait
	return {
		standAt = function(pos)
			player.Character = pos
					and {
						FindFirstChild = function(_, n)
							return n == "HumanoidRootPart" and { Position = pos } or nil
						end,
					}
				or nil
		end,
		poll = poll,
		beat = beat,
		folder = function()
			return workspace.children.VfxShowcase
		end,
		built = built,
		profiles = profiles,
		poses = poses,
		advances = advances,
	}
end

do
	local v = load()
	check("no_character_nothing", v.folder() == nil)
	v.standAt(CENTER + Vector3.new(SHOW_RADIUS + 1, 0, 0))
	v.poll()
	check("far_nothing_built", v.folder() == nil and #v.built == 0, #v.built)
	v.beat(0.1)
	check("far_no_stepping", #v.poses == 0, #v.poses)

	v.standAt(CENTER + Vector3.new(SHOW_RADIUS - 1, 0, 0)) -- just inside (whether the exact edge counts is not written: not judged)
	v.poll()
	local folder = v.folder()
	check("near_folder_built", folder ~= nil and folder.ClassName == "Folder")
	check("one_runner_per_item", #v.built == #ITEMS, #v.built)
	local inOrder = true
	for i, item in ITEMS do
		local m, p = v.built[i], v.profiles[i]
		inOrder = inOrder
			and m ~= nil
			and m.characterId == "starter"
			and m.Name == item[2]
			and m.Parent == folder
			and p ~= nil
			and p.model == m
			and p.kind == item[1]
			and p.id == item[2]
	end
	check("runners_starter_named_wearing_item_in_order", inOrder)
	v.poll()
	check("no_rebuild_while_near", #v.built == #ITEMS, #v.built)

	-- stepping: each runner on its own loop
	local dt, n = 0.05, 10
	local prev = {}
	local loopOk, speedOk, faceOk = true, true, true
	for s = 1, n do
		local before = #v.poses
		v.beat(dt)
		check("pose_each_runner_step" .. s, #v.poses - before == #ITEMS, #v.poses - before)
		for i, item in ITEMS do
			local pose = v.poses[before + i]
			if not pose then
				loopOk = false
				continue
			end
			local r = item[1] == "Aura" and AURA_RADIUS or TRAIL_RADIUS
			local c = laneCentre(i)
			local p = pose.cf.Position
			local flat = Vector3.new(p.X - c.X, 0, p.Z - c.Z)
			loopOk = loopOk
				and pose.model == v.built[i]
				and math.abs(flat.Magnitude - r) < EPS
				and math.abs(p.Y - (c.Y + HIP)) < EPS
			-- facing along the loop: level and at right angles to the radius
			local look = pose.cf.Look
			faceOk = faceOk and math.abs(look.Y) < EPS and math.abs((look.X * flat.X + look.Z * flat.Z) / r) < EPS
			if prev[i] then
				local chord = (p - prev[i]).Magnitude
				local arc = 2 * r * math.asin(math.min(1, chord / (2 * r)))
				speedOk = speedOk and math.abs(arc - SPEED * dt) < 1e-3
			end
			prev[i] = p
		end
	end
	check("on_own_loop_radius_by_kind_hip_height", loopOk)
	check("loop_speed", speedOk)
	check("faces_along_loop", faceOk)
	local adv = v.advances[#v.advances]
	check("run_cycle_advances_at_speed", adv ~= nil and adv.speed == SPEED and adv.dt == dt, adv and adv.speed)
	-- moving forward: the next point lies in the facing direction
	local last = v.poses[#v.poses]
	v.beat(dt)
	local nxt = v.poses[#v.poses]
	local d = last and nxt ~= last and nxt.cf.Position - last.cf.Position
	check("moves_the_way_it_faces", d and d.X * last.cf.Look.X + d.Z * last.cf.Look.Z > 0)

	-- leaving
	v.standAt(CENTER + Vector3.new(0, 0, SHOW_RADIUS + 50))
	v.poll()
	check("leaving_destroys_folder", v.folder() == nil and folder ~= nil and folder.destroyed == true)
	local count = #v.poses
	v.beat(dt)
	check("leaving_stops_stepping", #v.poses == count, #v.poses - count)
	v.standAt(nil)
	v.poll()
	check("no_character_stays_cleared", v.folder() == nil)

	-- coming back: built fresh
	v.standAt(CENTER)
	v.poll()
	check("return_builds_fresh", v.folder() ~= nil and v.folder() ~= folder and #v.built == 2 * #ITEMS, #v.built)
	local before = #v.poses
	v.beat(dt)
	local fresh = true
	for i = 1, #ITEMS do
		fresh = fresh and v.poses[before + i] and v.poses[before + i].model == v.built[#ITEMS + i]
	end
	check("return_steps_only_new_runners", fresh and #v.poses - before == #ITEMS, #v.poses - before)
end

print(("[VFX_SHOWCASE] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
