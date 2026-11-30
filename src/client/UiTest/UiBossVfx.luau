--!nonstrict
-- The live boss and its effects (design doc 4.37, docs/BOSS_EVENT_SPEC.md "Boss and attacks"; task b7b). Owned by
-- ui-test-writer. ui_boss_vfx drives the published attributes through UiTestSetup boss_ui_*, as ui_boss does.
--
-- Contract these checks assume beyond the brief (implementer: report a change, do not loosen):
--   Client/BossRagaArenaView: the Folder RagaArena has attribute Built, false when made, true once every piece is placed and the mesh
--     loads have finished or timed out, false once it leaves Workspace; the arena scans wait for it.
--   workspace.BossArenaPreview holds, at any depth, a Model BigRaga with parts Wheel, LeftFoot and RightFoot, built with the
--   arena, and no BossStandIn or WheelStandIn. Before the spawn every BigRaga part has Transparency 1.
--   workspace.BossArenaPreview holds, at any depth, a Folder BossEffects; every effect lives in it.
--   Client-local ReplicatedStorage attribute BossVfxForce: not nil holds off scheduled effects; a change to an event name
--   (Impact, Roar, WheelClick) plays that event at once; "" plays nothing. nil returns to the schedule.
--   BossEffects attribute LastParticles: particles the last event asked for, emitted and by Rate.
--   Impact makes at least one BasePart named Shockwave in BossEffects.
--   Effects off (design doc 4.37 "Boss effects have no reduced version", BOSS_EVENT_SPEC "Effects setting", owner 2026-11-12:
--   Big Raga too): with ReduceEffects, no ParticleEmitter, no particles asked for (LastParticles 0 or nil) and no Shockwave.
--   Big Raga's sky arena B "Last light" (owner 2026-11-30, design doc 4.37; BOSS_EVENT_SPEC "Sky arena B"; ui_boss_raga_arena,
--   ui_boss_raga_arena_standins, ui_boss_raga_lighting; red first, before the mesh build): workspace.BossArenaPreview holds a
--   Folder or Model RagaArena with every piece of his arena. ReplicatedStorage.LateData.BossRagaArena (his per-boss late data,
--   delivered with his event, never at join; UiTestSetup's boss_ui_ fixtures deliver it as a real event does) has the shape of
--   BossArenaTests boss_raga_arena_b's contract: Meshes[key] = { Asset (0 = not uploaded), Triangles, Size, Center?, Placed =
--   { CFrame from Arena.Center }, CastShadow, Module, Kind, BandEdge?, Extents? }, Primitives, FarPuffs, Colliders (rows with
--   Name), Lighting = { Phase1, Phase2 }. Each row stands once per Placed as BaseParts named its key: a MeshPart with MeshId
--   rbxassetid://<Asset>, or with Asset 0 a stand-in Part (not a MeshPart) of the row's Size; a BandEdge row with Asset 0 has no
--   box stand-in (docs/ARENA_RAGA_B_EXPORT.md: its box reaches into the band): whatever stands for it is judged by its own box.
--   Every other BasePart under RagaArena is named in Primitives, FarPuffs or Colliders. Budget (owner 2026-11-30, fixed): pieces
--   (BaseParts named a Meshes key) <= 200; mesh triangles of non-cloud rows <= 100,000, read from the table's recorded counts
--   (Luau exposes no triangle count); enabled PointLights under RagaArena <= 12. Nothing in the lane band (r InnerRadius to
--   + Width, 550 to 630) between 0.3 and 60 studs over the deck, judged by each part's exact box footprint, except a BandEdge
--   row's own MeshPart (judged by its recorded vertex extents in BossArenaTests). CastShadow false on every landmark ("Lm..."),
--   pylon ("WingPylon") and island ("Island<n>") piece. The outer rail (RingRailOut... pieces) tops at 1.2 to 1.5 over the
--   deck, and no part named RailOuter (the primitive 5-stud rail) stands over 1.5. Lighting in his event: Lighting.ClockTime,
--   Ambient and the Atmosphere's Color are the descriptor's Phase1 values (a sunset: the sun 0 to 20 degrees up); in Phase 2
--   (stage 2 after the scream) the ColorCorrectionEffect BossPhase2Tone in Lighting has the descriptor's Phase2.Grade.TintColor
--   with R <= G and R <= B, and Lighting.Ambient is Phase2.Ambient (no red tint, owner 2026-11-06).
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Arena = require(Shared:WaitForChild("BossArenaConfig"))
local Cfg = require(Shared:WaitForChild("BossEventConfig"))

local FORCE = "BossVfxForce"
local BUILD_WAIT = 8 -- s: the arena builds over frames, and the state replicates
-- An arena's ready signal: its view (Client/Boss*ArenaView) sets the arena folder's attribute Built once every piece is placed and
-- the mesh loads have finished or timed out (its LOAD_TIMEOUT, 10 s), so a cold session waits on the loads: that timeout plus a
-- margin. A rebuilt arena is a new folder, made with Built false, so waiting on the new folder's Built is a fresh signal.
local RAGA_BUILT_WAIT = 15
local SETTLE_WAIT = 2 -- s
local EVENTS = { "Impact", "Roar", "WheelClick" }
local HEIGHT_SLACK = 8 -- studs, the brief's +-8
local FULL_HEIGHT = 804 * Arena.BossScale -- the model's feet to wheel top, times the owner's BossScale. The head top is about 560 before the scale; the mesh named Head reads higher, it holds the wings
local IDLE_NEEDED = 2 -- s of idle kept for the height read
local IDLE_SEARCH = 120 -- s after the rise
local PEAK_WATCH = 1 -- s an effect is watched for its peak
local CLEAN_SECONDS = 6 -- s, the brief's limit
local MAX_EMITTERS, MAX_PARTICLES = 12, 150 -- proposed, a phone's budget in a server of many players
-- Effects off: none at all (was 3 emitters and 30 particles; BOSS_EVENT_SPEC "Effects setting", owner 2026-11-12).
local OFF_EMITTERS, OFF_PARTICLES = 0, 0
local BUDGET = 60 -- s: the whole scenario

local Module = {}

function Module.Build(h)
	local scenarios = {}

	local function setup(res, request)
		local ok, err = h.requestSetup(request)
		if not ok then
			h.check(res, "setup_" .. request, tostring(err), "ok", false)
		end
	end
	local function state(res, phase, elapsed)
		setup(res, ("boss_ui_state:%s:%s:4000:4000:true:100"):format(phase, tostring(elapsed)))
	end

	local function arena()
		return workspace:FindFirstChild("BossArenaPreview")
	end
	local function inArena(name)
		local folder = arena()
		return folder and folder:FindFirstChild(name, true)
	end
	local function waitFor(fn, seconds)
		local deadline = os.clock() + seconds
		local value = fn()
		while not value and os.clock() < deadline do
			task.wait(0.05)
			value = fn()
		end
		return value
	end

	local function shownParts(model)
		local count = 0
		for _, d in model:GetDescendants() do
			if d:IsA("BasePart") and d.Transparency < 1 then
				count += 1
			end
		end
		return count
	end

	local function verticalHalf(part)
		local cf, s = part.CFrame, part.Size
		return (math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z) / 2
	end
	local function wheelTop(model)
		local wheel = model:FindFirstChild("Wheel", true)
		return wheel and wheel.Position.Y + verticalHalf(wheel)
	end
	local function feetBottom(model)
		local left, right = model:FindFirstChild("LeftFoot", true), model:FindFirstChild("RightFoot", true)
		return left and right and math.min(left.Position.Y - verticalHalf(left), right.Position.Y - verticalHalf(right))
	end

	local function noPhysics(res, tag, root)
		local bad = 0
		for _, d in root:GetDescendants() do
			if d:IsA("BasePart") and (d.CanCollide or d.CanQuery) then
				bad += 1
			end
		end
		h.check(res, tag .. "_no_cancollide_or_canquery", bad, 0, bad == 0)
	end

	-- Seconds after the spawn at which idle holds for IDLE_NEEDED: Schedule is pure, so any start gives the same answer.
	local function idleSpell(Poses)
		local spawnAt = 0
		for e = Cfg.IntroSeconds + 1, Cfg.IntroSeconds + IDLE_SEARCH, 0.25 do
			local all = true
			for t = 0, IDLE_NEEDED, 0.25 do
				all = all and Poses.Schedule(spawnAt, e + t) == "idle"
			end
			if all then
				return e
			end
		end
		return nil
	end

	local function checkRise(res, Poses)
		state(res, "Idle", 0)
		task.wait(0.2)
		state(res, "Prep", 5)
		local model = waitFor(function()
			return inArena("BigRaga")
		end, BUILD_WAIT)
		h.check(res, "boss_model_present", model ~= nil, true, model ~= nil)
		if not model then
			return nil
		end
		h.check(res, "boss_is_a_model", model.ClassName, "Model", model:IsA("Model"))
		h.check(res, "standin_gone", inArena("BossStandIn"), nil, inArena("BossStandIn") == nil)
		h.check(res, "wheel_standin_gone", inArena("WheelStandIn"), nil, inArena("WheelStandIn") == nil)
		local hidden = shownParts(model)
		h.check(res, "boss_hidden_before_spawn", hidden, 0, hidden == 0)

		local fullTop = Arena.DaisY + FULL_HEIGHT
		if not GuiService.ReducedMotionEnabled then
			state(res, "Fight", Cfg.PrepSeconds + Cfg.RiseSeconds / 4) -- early: the rise is over in RiseSeconds, well inside the intro
			local shown = waitFor(function()
				return shownParts(model) > 0
			end, SETTLE_WAIT)
			h.check(res, "boss_shown_in_rise", shown, true, shown == true)
			local top = wheelTop(model)
			h.check(
				res,
				"boss_below_full_height_in_rise",
				top,
				"< " .. fullTop,
				top ~= nil and top < fullTop - HEIGHT_SLACK
			)
		end

		local spell = idleSpell(Poses)
		h.check(res, "schedule_has_idle_spell", spell ~= nil, true, spell ~= nil)
		state(res, "Fight", Cfg.PrepSeconds + (spell or Cfg.IntroSeconds + 5))
		task.wait(0.5)
		local top, bottom = wheelTop(model), feetBottom(model)
		h.check(
			res,
			"boss_wheel_at_full_height",
			top and top - Arena.DaisY,
			FULL_HEIGHT .. " +-" .. HEIGHT_SLACK,
			top ~= nil and math.abs(top - fullTop) <= HEIGHT_SLACK
		)
		h.check(
			res,
			"boss_feet_on_dais",
			bottom and bottom - Arena.DaisY,
			"0 +-" .. HEIGHT_SLACK,
			bottom ~= nil and math.abs(bottom - Arena.DaisY) <= HEIGHT_SLACK
		)
		noPhysics(res, "boss", model)
		return model
	end

	-- Plays one event; returns the peak emitter count, whether a Shockwave showed, LastParticles and the seconds to clean.
	local function fire(res, tag, name)
		ReplicatedStorage:SetAttribute(FORCE, "")
		task.wait() -- deferred signals: the listener must read "" before the name, or it plays the name twice
		ReplicatedStorage:SetAttribute(FORCE, name)
		local emitters, shockwave, effects, judged = 0, false, nil, false
		local stop = os.clock() + PEAK_WATCH
		local started = os.clock()
		while os.clock() < stop do
			effects = inArena("BossEffects")
			if effects then
				local count = 0
				for _, d in effects:GetDescendants() do
					if d:IsA("ParticleEmitter") then
						count += 1
					elseif d:IsA("BasePart") and d.Name == "Shockwave" then
						shockwave = true
					end
				end
				emitters = math.max(emitters, count)
				if not judged and #effects:GetChildren() > 0 then
					judged = true
					noPhysics(res, tag, effects)
				end
			end
			task.wait(0.1)
		end
		h.check(res, tag .. "_effects_folder", effects ~= nil, true, effects ~= nil)
		local clean = waitFor(function()
			return effects ~= nil and #effects:GetChildren() == 0
		end, CLEAN_SECONDS - (os.clock() - started))
		h.check(res, tag .. "_cleans_up", os.clock() - started, "<= " .. CLEAN_SECONDS, clean == true)
		return emitters, shockwave, effects and effects:GetAttribute("LastParticles")
	end

	local function checkEffects(res, reduced)
		local tagBase = reduced and "reduced_" or "full_"
		local maxEmitters = reduced and OFF_EMITTERS or MAX_EMITTERS
		local maxParticles = reduced and OFF_PARTICLES or MAX_PARTICLES
		for _, name in EVENTS do
			local tag = tagBase .. string.lower(name)
			local emitters, shockwave, particles = fire(res, tag, name)
			h.check(res, tag .. "_emitters", emitters, "<= " .. maxEmitters, emitters <= maxEmitters)
			h.check(
				res,
				tag .. "_particles",
				particles,
				"<= " .. maxParticles,
				(type(particles) == "number" and particles <= maxParticles) or (reduced and particles == nil)
			)
			if name == "Impact" and reduced then
				h.check(res, tag .. "_no_shockwave", shockwave, false, not shockwave)
			elseif name == "Impact" then
				h.check(res, tag .. "_has_shockwave", shockwave, true, shockwave)
			end
		end
	end

	function scenarios.ui_boss_vfx(res)
		local started = os.clock()
		local savedReduce = h.player:GetAttribute("ReduceEffects")
		setup(res, "boss_ui_gear:2")
		local loaded, Poses = pcall(function()
			-- Design doc 7 "Join size": not at join; the boss setup publishes it, as a real event does.
			return require(
				ReplicatedStorage:WaitForChild("LateData", BUILD_WAIT):WaitForChild("BossRagaPoses", BUILD_WAIT)
			)
		end)
		h.check(res, "poses_module_loads", loaded, true, loaded)
		if not loaded then
			setup(res, "restore:boss_ui")
			return
		end
		local ok, err = xpcall(function()
			-- The height and the full-strength limits are judged with the toggle off, whatever the player had.
			h.player:SetAttribute("ReduceEffects", nil)
			if checkRise(res, Poses) then
				checkEffects(res, false)
				h.player:SetAttribute("ReduceEffects", true)
				checkEffects(res, true)
			end
		end, debug.traceback)
		h.check(res, "vfx_checks_completed", ok and "yes" or tostring(err), "yes", ok)
		ReplicatedStorage:SetAttribute(FORCE, nil)
		h.player:SetAttribute("ReduceEffects", savedReduce)
		setup(res, "restore:boss_ui")
		local spent = os.clock() - started
		h.check(res, "vfx_scenario_time", spent, "< " .. BUDGET, spent < BUDGET)
	end

	-- Big Raga's arena B (contract above) ---------------------------------------------------------------------------------------
	local B_PIECES_MAX, B_TRIANGLES_MAX, B_LIGHTS_MAX = 200, 100000, 12 -- owner 2026-11-30, fixed
	local BAND_SLACK, BAND_CEILING = 0.3, 60
	local RAIL_MIN, RAIL_MAX = 1.15, 1.5
	local function ragaArenaData(seconds)
		return waitFor(function()
			local okData, data = pcall(function()
				return require(Shared:WaitForChild("LateData")).Peek("BossRagaArena")
			end)
			return okData and type(data) == "table" and data or nil
		end, seconds or BUILD_WAIT)
	end
	local function assetDigits(text)
		return type(text) == "string" and string.match(text, "(%d+)%D*$") or nil
	end
	-- A part's exact reach from the arena's axis (the box's footprint polygon) and its bottom and top over the deck.
	local function reach(part)
		local half, pts, bottom, top = part.Size / 2, {}, math.huge, -math.huge
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					local c = part.CFrame:PointToWorldSpace(half * Vector3.new(sx, sy, sz))
					table.insert(pts, Vector2.new(c.X - Arena.Center.X, c.Z - Arena.Center.Z))
					bottom, top = math.min(bottom, c.Y - Arena.Y), math.max(top, c.Y - Arena.Y)
				end
			end
		end
		table.sort(pts, function(a, b)
			return a.X < b.X or (a.X == b.X and a.Y < b.Y)
		end)
		local function cross(o, a, b)
			return (a.X - o.X) * (b.Y - o.Y) - (a.Y - o.Y) * (b.X - o.X)
		end
		local lower, upper = {}, {}
		for _, p in pts do
			while #lower >= 2 and cross(lower[#lower - 1], lower[#lower], p) <= 0 do
				table.remove(lower)
			end
			table.insert(lower, p)
		end
		for i = #pts, 1, -1 do
			while #upper >= 2 and cross(upper[#upper - 1], upper[#upper], pts[i]) <= 0 do
				table.remove(upper)
			end
			table.insert(upper, pts[i])
		end
		table.remove(lower)
		table.remove(upper)
		for _, p in upper do
			table.insert(lower, p)
		end
		local rMin, rMax, inside = math.huge, 0, true
		for i, a in lower do
			local b = lower[i % #lower + 1]
			local d = b - a
			rMax = math.max(rMax, a.Magnitude)
			inside = inside and (d.X * -a.Y - d.Y * -a.X) >= 0
			local t = d.Magnitude > 0 and math.clamp(-a:Dot(d) / d:Dot(d), 0, 1) or 0
			rMin = math.min(rMin, (a + d * t).Magnitude)
		end
		return inside and 0 or rMin, rMax, bottom, top
	end
	-- Scans RagaArena against its late table. Returns counts and offender lists.
	local function scanRagaArena(root, data)
		local rows = type(data) == "table" and type(data.Meshes) == "table" and data.Meshes or {}
		local allowed = {}
		for _, list in { data and data.Primitives, data and data.FarPuffs, data and data.Colliders } do
			for _, item in type(list) == "table" and list or {} do
				if type(item) == "table" and type(item.Name) == "string" then
					allowed[item.Name] = true
				end
			end
		end
		local out = {
			Parts = 0,
			Pieces = 0,
			Meshes = 0,
			Triangles = 0,
			Lights = 0,
			Rows = 0,
			Uploaded = 0,
			Unknown = {},
			Unlisted = {},
			Miscounted = {},
			WrongKind = {},
			OnBand = {},
			Shadows = {},
			Rail = {},
			RailParts = 0,
		}
		local seen = {}
		for key, row in rows do
			out.Rows += 1
			seen[key] = 0
			out.Uploaded += (type(row) == "table" and type(row.Asset) == "number" and row.Asset > 0) and 1 or 0
		end
		local inner, outer = Arena.InnerRadius, Arena.InnerRadius + Arena.Width
		for _, d in root:GetDescendants() do
			if d:IsA("PointLight") and d.Enabled then
				out.Lights += 1
			end
			if not d:IsA("BasePart") then
				continue
			end
			out.Parts += 1
			out.Meshes += d:IsA("MeshPart") and 1 or 0
			local row = rows[d.Name]
			local uploaded = type(row) == "table" and type(row.Asset) == "number" and row.Asset > 0
			local ownMesh = uploaded and d:IsA("MeshPart") and assetDigits(d.MeshId) == tostring(row.Asset)
			if d:IsA("MeshPart") and d.MeshId ~= "" and not ownMesh then
				table.insert(out.Unknown, d.Name .. ":" .. d.MeshId)
			end
			if type(row) == "table" then
				out.Pieces += 1
				seen[d.Name] += 1
				local cloud = row.Kind == "cloud" or string.sub(tostring(row.Module), 1, 5) == "Cloud"
				if ownMesh and not cloud then
					out.Triangles += tonumber(row.Triangles) or math.huge
				end
				if row.BandEdge ~= true or uploaded then
					if uploaded ~= (ownMesh == true) then
						table.insert(out.WrongKind, d.Name .. (uploaded and ":not_its_mesh" or ":mesh_not_stand_in"))
					elseif not uploaded and typeof(row.Size) == "Vector3" and (d.Size - row.Size).Magnitude > 0.05 then
						table.insert(out.WrongKind, d.Name .. ":stand_in_size")
					end
				end
				local module = tostring(row.Module)
				local noShadow = string.sub(module, 1, 2) == "Lm"
					or module == "WingPylon"
					or string.match(module, "^Island%d*$") ~= nil
				if noShadow and d.CastShadow then
					table.insert(out.Shadows, d.Name)
				end
			elseif not allowed[d.Name] then
				table.insert(out.Unlisted, d.Name)
			end
			local rMin, rMax, bottom, top = reach(d)
			local exempt = type(row) == "table" and row.BandEdge == true and ownMesh
			if not exempt and top > BAND_SLACK and bottom < BAND_CEILING and rMax > inner and rMin < outer then
				table.insert(out.OnBand, d.Name)
			end
			if string.sub(d.Name, 1, 11) == "RingRailOut" then
				out.RailParts += 1
				if top < RAIL_MIN or top > RAIL_MAX then
					table.insert(out.Rail, ("%s:%.2f"):format(d.Name, top))
				end
			end
		end
		for key, row in rows do
			local want = type(row) == "table" and type(row.Placed) == "table" and #row.Placed or -1
			local free = type(row) == "table"
				and row.BandEdge == true
				and not (type(row.Asset) == "number" and row.Asset > 0)
			if not free and seen[key] ~= want then
				table.insert(out.Miscounted, ("%s:%d/%d"):format(key, seen[key], want))
			end
		end
		return out
	end
	-- The old primitive rail: any part named RailOuter in the preview standing over 1.5.
	local function oldRail()
		local list = {}
		for _, d in (arena() or workspace):GetDescendants() do
			if d:IsA("BasePart") and d.Name == "RailOuter" then
				local _, _, _, top = reach(d)
				if top > RAIL_MAX then
					table.insert(list, ("RailOuter:%.2f"):format(top))
				end
			end
		end
		return list
	end
	local function checkRagaScan(res, tag, scan, standins)
		h.check(res, tag .. "_mesh_rows", scan.Rows, "> 0", scan.Rows > 0)
		h.check(
			res,
			tag .. "_pieces",
			scan.Pieces,
			"<= " .. B_PIECES_MAX,
			scan.Pieces > 0 and scan.Pieces <= B_PIECES_MAX
		)
		h.checkList(res, tag .. "_parts_listed", scan.Unlisted)
		h.checkList(res, tag .. "_meshes_from_late_data", scan.Unknown)
		h.checkList(res, tag .. "_rows_placed_once_each", scan.Miscounted)
		h.checkList(res, tag .. "_mesh_or_stand_in", scan.WrongKind)
		h.checkList(res, tag .. "_band_clear", scan.OnBand)
		h.checkList(res, tag .. "_no_shadow_landmarks_pylons_islands", scan.Shadows)
		h.check(res, tag .. "_rail_parts", scan.RailParts, "> 0", scan.RailParts > 0)
		h.checkList(res, tag .. "_rail_top_1_2_to_1_5", scan.Rail)
		h.checkList(res, tag .. "_no_primitive_rail_over_1_5", oldRail())
		h.check(res, tag .. "_point_lights", scan.Lights, "<= " .. B_LIGHTS_MAX, scan.Lights <= B_LIGHTS_MAX)
		if standins then
			h.check(res, tag .. "_no_mesh_parts", scan.Meshes, 0, scan.Meshes == 0)
		else
			h.check(
				res,
				tag .. "_triangles",
				scan.Triangles,
				"<= " .. B_TRIANGLES_MAX,
				scan.Triangles <= B_TRIANGLES_MAX
			)
			h.check(
				res,
				tag .. "_has_meshes_when_uploaded",
				scan.Meshes,
				scan.Uploaded > 0 and "> 0" or "any",
				scan.Uploaded == 0 or scan.Meshes > 0
			)
		end
	end

	function scenarios.ui_boss_raga_arena(res)
		local ok, err = xpcall(function()
			setup(res, "boss_ui_gear:2")
			setup(res, "boss_ui_boss:none")
			state(res, "Idle", 0)
			state(res, "Prep", 5)
			local folder = waitFor(function()
				return inArena("RagaArena")
			end, BUILD_WAIT)
			h.check(res, "raga_arena_present", folder ~= nil, true, folder ~= nil)
			local data = ragaArenaData()
			h.check(res, "raga_arena_late_data_arrived", data ~= nil, true, data ~= nil)
			if not (folder and data) then
				h.checkList(res, "raga_no_primitive_rail_over_1_5", oldRail())
				return
			end
			-- Scan once the view says it is built (every piece placed, the mesh loads finished or timed out), not after a fixed wait.
			local built = waitFor(function()
				return folder:GetAttribute("Built") == true
			end, RAGA_BUILT_WAIT)
			h.check(res, "raga_arena_built_in_time", built == true, true, built == true)
			checkRagaScan(res, "raga_arena", scanRagaArena(folder, data), false)
		end, debug.traceback)
		h.check(res, "raga_arena_checks_completed", ok and "yes" or tostring(err), "yes", ok)
		state(res, "Idle", 0)
		setup(res, "restore:boss_ui")
	end

	-- With no upload every row is Asset 0 (test side, put back after): stand-ins, and the arena still keeps its rules.
	function scenarios.ui_boss_raga_arena_standins(res)
		local saved, data = {}, nil
		local ok, err = xpcall(function()
			setup(res, "boss_ui_gear:2")
			setup(res, "boss_ui_boss:none")
			state(res, "Idle", 0)
			state(res, "Prep", 5)
			data = ragaArenaData()
			h.check(res, "raga_arena_late_data_arrived", data ~= nil, true, data ~= nil)
			local first = waitFor(function()
				return inArena("RagaArena")
			end, BUILD_WAIT)
			h.check(res, "raga_arena_present", first ~= nil, true, first ~= nil)
			if not (data and first) then
				return
			end
			for key, row in type(data.Meshes) == "table" and data.Meshes or {} do
				if type(row) == "table" then
					saved[key] = row.Asset
					row.Asset = 0
				end
			end
			local function rebuilt(before)
				setup(res, "boss_ui_boss:boss_mage")
				waitFor(function()
					return inArena("RagaArena") == nil
				end, BUILD_WAIT)
				setup(res, "boss_ui_boss:none")
				local found = waitFor(function()
					local f = inArena("RagaArena")
					return f ~= before and f or nil
				end, BUILD_WAIT)
				-- a fresh Built: the new folder starts false (found ~= before), and only its own build sets it true
				local built = found
					and waitFor(function()
						return found.Parent ~= nil and found:GetAttribute("Built") == true
					end, RAGA_BUILT_WAIT)
				h.check(res, "raga_rebuild_built_in_time", built == true, true, built == true)
				return found
			end
			local folder = rebuilt(first)
			h.check(res, "standin_arena_built", folder ~= nil, true, folder ~= nil)
			if folder then
				checkRagaScan(res, "standin", scanRagaArena(folder, data), true)
			end
			for key, asset in saved do
				data.Meshes[key].Asset = asset
			end
			saved = {}
			local back = rebuilt(folder)
			h.check(res, "meshes_arena_rebuilt", back ~= nil, true, back ~= nil)
		end, debug.traceback)
		h.check(res, "raga_standin_checks_completed", ok and "yes" or tostring(err), "yes", ok)
		for key, asset in saved do
			local row = data and data.Meshes and data.Meshes[key]
			if row then
				row.Asset = asset
			end
		end
		state(res, "Idle", 0)
		setup(res, "restore:boss_ui")
	end

	-- The Phase 1 sunset and the Phase 2 darkish, no-red grade, applied from the descriptor (owner 2026-11-30, 2026-11-06).
	function scenarios.ui_boss_raga_lighting(res)
		local Lighting = game:GetService("Lighting")
		local function close(a, b)
			return typeof(a) == "Color3"
				and typeof(b) == "Color3"
				and math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 0.03
		end
		local function hex(c)
			return typeof(c) == "Color3" and c:ToHex() or tostring(c)
		end
		local ok, err = xpcall(function()
			setup(res, "boss_ui_gear:2")
			setup(res, "boss_ui_boss:none")
			state(res, "Idle", 0)
			state(res, "Prep", 5)
			local data = ragaArenaData()
			local L = data and type(data.Lighting) == "table" and data.Lighting or {}
			local p1, p2 = type(L.Phase1) == "table" and L.Phase1 or {}, type(L.Phase2) == "table" and L.Phase2 or {}
			h.check(
				res,
				"raga_lighting_descriptor",
				next(p1) ~= nil and next(p2) ~= nil,
				true,
				next(p1) ~= nil and next(p2) ~= nil
			)
			task.wait(SETTLE_WAIT)
			local clock = Lighting.ClockTime
			h.check(
				res,
				"raga_sunset_clock_from_descriptor",
				clock,
				p1.ClockTime,
				type(p1.ClockTime) == "number" and math.abs(clock - p1.ClockTime) < 0.05
			)
			local up = Lighting:GetSunDirection().Y
			h.check(res, "raga_sun_low", up, "0 to sin 20 deg", up > 0 and up < math.sin(math.rad(20)))
			h.check(
				res,
				"raga_sunset_ambient",
				hex(Lighting.Ambient),
				hex(p1.Ambient),
				close(Lighting.Ambient, p1.Ambient)
			)
			local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
			local wantAir = type(p1.Atmosphere) == "table" and p1.Atmosphere.Color
			h.check(
				res,
				"raga_sunset_air",
				atmosphere and hex(atmosphere.Color),
				hex(wantAir),
				atmosphere ~= nil and close(atmosphere.Color, wantAir)
			)
			-- Phase 2, after the scream: darkish, no red tint.
			state(res, "Fight", Cfg.PrepSeconds + Cfg.IntroSeconds + 5)
			setup(res, "boss_phase2_stage:2:300:none:120")
			task.wait(SETTLE_WAIT)
			local tone = Lighting:FindFirstChild("BossPhase2Tone")
			local tint = tone and tone:IsA("ColorCorrectionEffect") and tone.TintColor
			local want = type(p2.Grade) == "table" and p2.Grade.TintColor
			h.check(res, "raga_phase2_tint_from_descriptor", hex(tint), hex(want), close(tint, want))
			h.check(
				res,
				"raga_phase2_tint_no_red",
				hex(tint),
				"R <= G and R <= B",
				typeof(tint) == "Color3" and tint.R <= tint.G and tint.R <= tint.B
			)
			h.check(
				res,
				"raga_phase2_ambient",
				hex(Lighting.Ambient),
				hex(p2.Ambient),
				close(Lighting.Ambient, p2.Ambient)
			)
			local ambient = Lighting.Ambient
			h.check(
				res,
				"raga_phase2_ambient_no_red",
				hex(ambient),
				"R <= G and R <= B",
				ambient.R <= ambient.G and ambient.R <= ambient.B
			)
		end, debug.traceback)
		h.check(res, "raga_lighting_checks_completed", ok and "yes" or tostring(err), "yes", ok)
		setup(res, "boss_phase2_stage:1:none:none:none")
		state(res, "Idle", 0)
		setup(res, "restore:boss_ui")
	end

	return { Scenarios = scenarios }
end

return Module
