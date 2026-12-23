--!nonstrict
-- ui_portal_motion: the plaza portal motion in game (design doc 4.48 "Plaza portal motion", owner 2026-11-29;
-- docs/PORTAL_MOTION_SPEC.md). Display only, client-side. Runs in either place on the hub (it records what it skips).
--   - The pure checks (PortalMotionChecks: Client/PortalMotion and Client/PortalMotionSheets; seamless loops, the picks, the
--     81-piece / 16-emitter budget, Reduced Motion, REDUCED EFFECTS, the bare closed Boss Gate and its change). The offline
--     run, `lune run tools/lune/portal_motion_test.luau`, adds the motion.py fixture and the JSON sheets.
--   - The scene the client builds (the hub streams out during a race, so the pieces are the client's): a Folder
--     workspace.PortalMotion with one Model per landmark on the hub, "WorldPortal" (when the hub has its WorldGate),
--     "RaceStart" and "BossGate" (when the hub has its BossGate). Every BasePart or Model child of a landmark Model is one
--     moving piece, named as its sheet's piece; the emitters are ParticleEmitters named as the sheet's emitters, anywhere
--     under it. The Boss Gate's door leaves are separate BaseParts named LeafL and LeafR (the open mesh in parts, owner
--     2026-11-29), under the gate (SpawnArea.BossGate) or its landmark Model.
--   Checks: the folder and the landmark Models; every portal ParticleEmitter's Texture is its uploaded id (docs/PORTAL_EXPORT.md
--   "Emitter textures"); every used piece there (PortalMotion.LANDMARKS, as the budget counts them;
--   the Boss Gate's once it is open: its thorns and stones do not exist while it is closed);
--   at most 81 pieces and 16 emitters on screen; the pieces move; REDUCED EFFECTS (ReduceEffects, set here) turns every
--   ParticleEmitter and Beam under the folder off while the pieces keep moving, and turning it off again restores them;
--   with Roblox Reduced Motion on (read only, so only then) no piece faster than about 2 studs/s and no emitter on; Race
--   Start: no 14-bar scanning ring (PlazaAccents ScanRing) and gyro's three rings present; Boss Gate (World 2): closed is bare
--   (nothing visible but SeamGlow, no emitter on), then the change (the open attribute and rebirth set here, locally): the
--   thorns push out growing, one ring of light at the break and gone after, the two door leaves swing.
--   World gates (owner 2026-11-30): the World Portal's shards small (0.25: no part longer than about 2.5 studs) and its
--   particles about half size, in both worlds; World 2's gate back to World 1: its emitters blue, no purple piece; World 1's
--   gate to World 2: closed for this player (its Portal's Locked attribute, or the opening rule unmet: BestTrack and
--   RebirthLevel, set here locally) every emitter of it off while the shards still move, and on within a few frames once
--   it opens (live, not the 1 s place poll).
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GateConfig = require(Shared:WaitForChild("BossGateConfig"))
local SidekickConfig = require(Shared:WaitForChild("SidekickConfig"))
local WorldConfig = require(Shared:WaitForChild("WorldConfig"))
local Checks = require(script.Parent:WaitForChild("PortalMotionChecks"))

local SETTLE = 0.3 -- s: the view has seen a setting change
local LIVE = 0.15 -- s: a gate that opens turns its emitters on within this (the view poses 30 times a second)
local CULL_DISTANCE = 300 -- studs: the view's distance (Client/PortalMotionView)
local MOVE_WINDOW = 0.5 -- s between two looks at the pieces
local LANDS = { "WorldPortal", "RaceStart", "BossGate" }

local Module = {}

local function pivot(x)
	return x:IsA("BasePart") and x.CFrame or x:GetPivot()
end
local function extent(x)
	return x:IsA("BasePart") and x.Size.Magnitude or x:GetExtentsSize().Magnitude
end
local function visible(x) -- a piece shows when one of its parts is not see-through and not shrunk to nothing
	if not x:IsDescendantOf(workspace) then
		return false
	end
	local parts = x:IsA("BasePart") and { x } or x:GetDescendants()
	for _, p in parts do
		if
			p:IsA("BasePart")
			and p.Transparency < 0.99
			and p.LocalTransparencyModifier < 0.99
			and p.Size.Magnitude > 0.05
		then
			return true
		end
	end
	return false
end
local function emitters(root)
	local out = {}
	for _, d in root:GetDescendants() do
		if d:IsA("ParticleEmitter") or d:IsA("Beam") then
			table.insert(out, d)
		end
	end
	return out
end
local function pieces(model)
	local out = {}
	for _, c in model:GetChildren() do
		if c:IsA("BasePart") or c:IsA("Model") then
			table.insert(out, c)
		end
	end
	return out
end
local function moved(list, window)
	local before = {}
	for i, p in list do
		before[i] = pivot(p)
	end
	task.wait(window)
	local n = 0
	for i, p in list do
		local a, b = before[i], pivot(p)
		if (a.Position - b.Position).Magnitude > 0.01 or Checks.AngleDeg(a, b) > 0.2 then
			n += 1
		end
	end
	return n
end

function Module.Build(h)
	local scenarios = {}
	local player = Players.LocalPlayer
	local client = script.Parent.Parent

	function scenarios.ui_portal_motion(res)
		local function check(name, value, limit, pass)
			h.check(res, name, value, limit, pass == true)
		end
		local function try(name)
			local m = client:FindFirstChild(name)
			if not m then
				return nil
			end
			local ok, mod = pcall(require, m)
			return ok and mod or nil
		end
		local PM, Sheets, Keys = try("PortalMotion"), try("PortalMotionSheets"), try("PortalPieceKeys")
		-- world_portal_shards_inside_floor on the built hub: the WorldGate's PrimaryPart (where PortalMotionView poses the
		-- World Portal), its front Shared/HubLayout.Front("WorldPortal") (option A, owner 2026-12-01, design doc 4.43 item 9: 10
		-- degrees left of facing the spawn), the shards at least 1 inside the plateau's rim (HubLayout.RimAt, from the Spawn)
		local gateSpot = nil
		do
			local hub = workspace:FindFirstChild("SpawnArea")
			local gateModel = hub and hub:FindFirstChild("WorldGate")
			local root = gateModel and gateModel:IsA("Model") and gateModel.PrimaryPart
			local spawn = hub and hub:FindFirstChild("Spawn")
			local okLayout, Hub = pcall(function()
				return require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("HubLayout", 5))
			end)
			if root and spawn and spawn:IsA("BasePart") and okLayout and type(Hub) == "table" then
				local origin = Vector2.new(spawn.Position.X, spawn.Position.Z)
				gateSpot = {
					At = Vector2.new(root.Position.X, root.Position.Z),
					Face = Hub.Front("WorldPortal"),
					MinX = origin.X + Hub.Plateau.MinX, -- WRS 4.5 table: "kept inside x >= -92" (margin 0)
					RimGap = function(x, z)
						local p = Vector2.new(x, z) - origin
						local a = math.deg(math.atan2(p:Dot(Hub.RIGHT), p:Dot(Hub.FACING)))
						return Hub.RimAt(a) - p.Magnitude
					end,
				}
			end
		end
		Checks.Run({ PortalMotion = PM, Sheets = Sheets, Keys = Keys, Gate = gateSpot }, check)

		-- Race Start: the old scanning ring is gone (design doc 4.48, replacing 4.24's cyber-accent ring)
		local scan = {}
		local accents = workspace:FindFirstChild("PlazaAccents")
		if accents and accents:FindFirstChild("ScanRing", true) then
			table.insert(scan, "PlazaAccents/ScanRing")
		end
		for _, m in CollectionService:GetTagged("BiomeSpin") do
			if m.Name == "ScanRing" then
				table.insert(scan, m:GetFullName())
			end
		end
		check("race_start_scan_ring_gone", #scan == 0 and "none" or table.concat(scan, "; "), "none", #scan == 0)

		local area = workspace:FindFirstChild("SpawnArea")
		if not area then
			check("hub_streamed_in", "SpawnArea missing: scene checks skipped", "present", true)
			return
		end
		local folder = workspace:FindFirstChild("PortalMotion")
		check("folder_exists", folder ~= nil, true, folder ~= nil)
		if not (folder and PM and Sheets) then
			return
		end
		local want = { RaceStart = true, WorldPortal = area:FindFirstChild("WorldGate") ~= nil }
		want.BossGate = area:FindFirstChild("BossGate") ~= nil
		local models, all, allEmitters = {}, {}, emitters(folder)
		local missing = {}
		for _, land in LANDS do
			local m = folder:FindFirstChild(land)
			if want[land] then
				check(land .. "_model", m ~= nil, true, m ~= nil)
			end
			if not m then
				continue
			end
			models[land] = m
			for _, p in pieces(m) do
				table.insert(all, p)
			end
			local row = PM.LANDMARKS[land]
			local skip = {}
			for _, n in row and row.Skip or {} do
				skip[n] = true
			end
			-- the Boss Gate's thorns and stones do not exist while it is closed: its pieces are checked after the change
			for _, sheetName in row and land ~= "BossGate" and { row.Sheet } or {} do
				for _, p in Sheets[sheetName] and Sheets[sheetName].pieces or {} do
					if not p.from_mesh and not skip[p.name] and not m:FindFirstChild(p.name) then
						table.insert(missing, land .. "/" .. p.name)
					end
				end
			end
		end
		check(
			"pieces_built",
			#missing == 0 and "none" or table.concat(missing, "; ", 1, math.min(#missing, 8)),
			"none",
			#missing == 0
		)
		-- Hub layout H1 (owner 2026-11-30, WORLD_REDESIGN_SPEC 4.4): the World Portal's motion follows the built gate wherever it
		-- stands (its swept space reaches about 22.8 across and 21.6 deep, PORTAL_MOTION_SPEC): every piece within 32 studs of
		-- the gate's PrimaryPart on the floor plane
		local builtGate = area:FindFirstChild("WorldGate")
		local gateRoot = builtGate and builtGate.PrimaryPart
		if gateRoot and models.WorldPortal then
			local far = 0
			for _, p in pieces(models.WorldPortal) do
				local at = p:IsA("Model") and p:GetPivot().Position or p.Position
				far = math.max(far, Vector2.new(at.X - gateRoot.Position.X, at.Z - gateRoot.Position.Z).Magnitude)
			end
			check("world_portal_motion_at_gate", far, 32, far <= 32)
		end
		check("scene_moving_pieces", #all, Checks.MAX_PIECES, #all > 0 and #all <= Checks.MAX_PIECES)
		check("scene_emitters", #allEmitters, Checks.MAX_EMITTERS, #allEmitters <= Checks.MAX_EMITTERS)
		-- every portal emitter shows its uploaded texture (docs/PORTAL_EXPORT.md "Emitter textures", uploaded 2026-11-30)
		local untextured = {}
		for land, m in models do
			local row = PM.LANDMARKS[land]
			for _, e in emitters(m) do
				if e:IsA("ParticleEmitter") then
					local wantTex = Keys
						and type(PM.EmitterTexture) == "function"
						and (
							PM.EmitterTexture(Keys, row.Sheet, e.Name)
							or row.Closed and PM.EmitterTexture(Keys, row.Closed, e.Name)
						)
					if not wantTex or e.Texture ~= wantTex then
						table.insert(untextured, ("%s/%s %q"):format(land, e.Name, e.Texture))
					end
				end
			end
		end
		check(
			"scene_emitter_textures",
			#untextured == 0 and "none" or table.concat(untextured, "; ", 1, math.min(#untextured, 6)),
			"none",
			#untextured == 0
		)
		local race = models.RaceStart
		local rings = {}
		for _, prefix in { "Outer", "Middle", "Inner" } do
			for _, c in race and race:GetChildren() or {} do
				if string.match(c.Name, "^" .. prefix .. "%d+$") then
					rings[prefix] = (rings[prefix] or 0) + 1
				end
			end
		end
		local ringsOk = (rings.Outer or 0) >= 8 and (rings.Middle or 0) >= 6 and (rings.Inner or 0) >= 5
		check(
			"race_start_gyro_rings",
			("outer %d middle %d inner %d"):format(rings.Outer or 0, rings.Middle or 0, rings.Inner or 0),
			"8 / 6 / 5",
			ringsOk
		)
		local moving = #all > 0 and moved(all, MOVE_WINDOW) or 0
		check("pieces_move", moving, ">= half of " .. #all, #all > 0 and moving * 2 >= #all)

		-- REDUCED EFFECTS: every portal emitter off; the pieces stay and move
		local savedReduce = player:GetAttribute("ReduceEffects")
		local done, err = pcall(function()
			player:SetAttribute("ReduceEffects", true)
			task.wait(SETTLE)
			local on = {}
			for _, e in emitters(folder) do
				if e.Enabled then
					table.insert(on, e:GetFullName())
				end
			end
			check(
				"reduce_effects_emitters_off",
				#on == 0 and "none" or table.concat(on, "; ", 1, math.min(#on, 6)),
				"none",
				#on == 0
			)
			local stillMoving = moved(all, MOVE_WINDOW)
			check("reduce_effects_pieces_move", stillMoving, ">= half of " .. #all, stillMoving * 2 >= #all)
			player:SetAttribute("ReduceEffects", nil)
			task.wait(SETTLE)
			if not GuiService.ReducedMotionEnabled and (models.WorldPortal or models.RaceStart) then
				local back = 0
				for _, e in emitters(folder) do
					back += e.Enabled and 1 or 0
				end
				check("reduce_effects_off_restores_emitters", back, "> 0", back > 0)
			end
		end)
		player:SetAttribute("ReduceEffects", savedReduce)
		check("reduce_effects_completed", done and "ok" or tostring(err), "ok", done)

		-- World gates (owner 2026-11-30): small shards and particles; World 2's gate blue; World 1's closed gate no particle
		local worldGate = area:FindFirstChild("WorldGate")
		local portal = worldGate and worldGate:FindFirstChild("Portal")
		local wpModel = models.WorldPortal
		if wpModel and portal then
			local shards, big = {}, {}
			for _, c in wpModel:GetChildren() do
				if Checks.IsWorldGateShard(c.Name) and (c:IsA("BasePart") or c:IsA("Model")) then
					table.insert(shards, c)
					for _, part in c:IsA("BasePart") and { c } or c:GetDescendants() do
						if part:IsA("BasePart") and part.Transparency < 0.99 then
							local s = part.Size
							local long = math.max(s.X, s.Y, s.Z)
							if long > Checks.WORLD_GATE_SHARD_MAX then
								table.insert(big, ("%s %.2f"):format(c.Name, long))
							end
						end
					end
				end
			end
			check(
				"world_gate_shards_small",
				#big == 0 and "none" or table.concat(big, "; ", 1, math.min(#big, 6)),
				"<= " .. Checks.WORLD_GATE_SHARD_MAX .. " studs",
				#shards > 0 and #big == 0
			)
			local wpEmitters, sizeBad = {}, {}
			for _, e in emitters(wpModel) do
				if e:IsA("ParticleEmitter") then
					table.insert(wpEmitters, e)
					local wantSize = Checks.WORLD_GATE_EMITTER_SIZE[(string.gsub(e.Name, "%d+$", ""))]
					local top = 0
					for _, k in e.Size.Keypoints do
						top = math.max(top, k.Value)
					end
					if not wantSize or top > wantSize + 1e-3 then
						table.insert(sizeBad, ("%s %.2f"):format(e.Name, top))
					end
				end
			end
			check(
				"world_gate_emitter_size",
				#sizeBad == 0 and "none" or table.concat(sizeBad, "; "),
				"about half",
				#wpEmitters > 0 and #sizeBad == 0
			)
			local target = portal:GetAttribute("TargetWorld")
			if target == 1 then
				local purple = {}
				for _, e in wpEmitters do
					local hue, sat = Checks.HueOf("#" .. e.Color.Keypoints[1].Value:ToHex())
					if sat < 0.05 or hue < Checks.BLUE_HUE[1] or hue > Checks.BLUE_HUE[2] then
						table.insert(purple, e.Name)
					end
				end
				for _, c in shards do
					for _, part in c:IsA("BasePart") and { c } or c:GetDescendants() do
						if part:IsA("BasePart") then
							local hue, sat = Checks.HueOf("#" .. part.Color:ToHex())
							if sat > 0.15 and hue >= Checks.VIOLET_HUE[1] and hue <= Checks.VIOLET_HUE[2] then
								table.insert(purple, c.Name .. "/" .. part.Name)
							end
						end
					end
				end
				check(
					"return_gate_blue",
					#purple == 0 and "none" or table.concat(purple, "; ", 1, math.min(#purple, 6)),
					"none",
					#purple == 0
				)
			else
				check("return_gate_blue", "World 1: the gate to World 2 keeps its violet", "skipped", true)
			end
			local camera = workspace.CurrentCamera
			local far = not camera or (camera.CFrame.Position - pivot(portal).Position).Magnitude > CULL_DISTANCE
			if target ~= 2 then
				check("world_gate_closed_scene", "World 2: its gate back is never closed", "skipped", true)
			elseif far or GuiService.ReducedMotionEnabled then
				check(
					"world_gate_closed_scene",
					"camera far or Reduced Motion on: offline checks only",
					"skipped",
					true
				)
			else
				local saved = {
					Locked = portal:GetAttribute("Locked"),
					BestTrack = player:GetAttribute("BestTrack"),
					RebirthLevel = player:GetAttribute("RebirthLevel"),
					RebirthBest = player:GetAttribute("RebirthBest"),
					ReduceEffects = player:GetAttribute("ReduceEffects"),
				}
				-- the rule reads the highest rebirth (design doc 4.52, WorldConfig.MeetsGateRule of RebirthBest): both together
				local function rebirth(level)
					player:SetAttribute("RebirthBest", level)
					player:SetAttribute("RebirthLevel", level)
				end
				local function lit()
					local n = 0
					for _, e in wpEmitters do
						n += e.Enabled and 1 or 0
					end
					return n
				end
				local ok, closeErr = pcall(function()
					player:SetAttribute("ReduceEffects", nil)
					player:SetAttribute("BestTrack", WorldConfig.GATE_TRACK)
					rebirth(WorldConfig.GATE_REBIRTH)
					portal:SetAttribute("Locked", true)
					task.wait(SETTLE)
					check("world_gate_locked_emitters_off", lit(), 0, lit() == 0)
					local shardsMoving = moved(shards, MOVE_WINDOW)
					check(
						"world_gate_locked_shards_move",
						shardsMoving,
						">= half of " .. #shards,
						shardsMoving * 2 >= #shards
					)
					portal:SetAttribute("Locked", false)
					task.wait(LIVE)
					check("world_gate_open_emitters_on_live", lit(), "> 0 within " .. LIVE .. " s", lit() > 0)
					rebirth(WorldConfig.GATE_REBIRTH - 1)
					task.wait(LIVE)
					check("world_gate_rule_unmet_emitters_off", lit(), 0, lit() == 0)
					rebirth(WorldConfig.GATE_REBIRTH)
					player:SetAttribute("BestTrack", WorldConfig.GATE_TRACK - 1)
					task.wait(LIVE)
					check("world_gate_track_unmet_emitters_off", lit(), 0, lit() == 0)
				end)
				portal:SetAttribute("Locked", saved.Locked)
				player:SetAttribute("BestTrack", saved.BestTrack)
				player:SetAttribute("RebirthLevel", saved.RebirthLevel)
				player:SetAttribute("RebirthBest", saved.RebirthBest)
				player:SetAttribute("ReduceEffects", saved.ReduceEffects)
				check("world_gate_closed_completed", ok and "ok" or tostring(closeErr), "ok", ok)
			end
		end

		-- Reduced Motion (Roblox's setting, read only here): slow drift and no emitter
		if GuiService.ReducedMotionEnabled then
			local on = 0
			for _, e in emitters(folder) do
				on += e.Enabled and 1 or 0
			end
			check("reduced_motion_emitters_off", on, 0, on == 0)
			local top, last, lastAt = 0, {}, os.clock()
			for i, p in all do
				last[i] = pivot(p).Position
			end
			for _ = 1, 5 do
				task.wait(0.2)
				local now = os.clock()
				for i, p in all do
					local pos = pivot(p).Position
					if visible(p) then
						top = math.max(top, (pos - last[i]).Magnitude / (now - lastAt))
					end
					last[i] = pos
				end
				lastAt = now
			end
			check("reduced_motion_top_speed", top, Checks.REDUCED_TOP_SPEED, top <= Checks.REDUCED_TOP_SPEED)
		else
			check("reduced_motion_scene", "Reduced Motion off on this device: offline checks only", "skipped", true)
		end

		-- Boss Gate: bare while closed, then the change (charge-in, one ring of light, the doors swing)
		local gateModel, gate = models.BossGate, area:FindFirstChild("BossGate")
		if not (gate and gateModel) then
			check("boss_gate_scene", "no Boss Gate on this hub: skipped", "skipped", not want.BossGate)
			return
		end
		local function find(name)
			return gateModel:FindFirstChild(name, true) or gate:FindFirstChild(name, true)
		end
		local leaves = {}
		for _, n in { "LeafL", "LeafR" } do
			local leaf = find(n)
			leaves[n] = leaf and leaf:IsA("BasePart") and leaf or nil
		end
		check(
			"door_leaves_are_parts",
			leaves.LeafL ~= nil and leaves.LeafR ~= nil,
			true,
			leaves.LeafL ~= nil and leaves.LeafR ~= nil
		)
		local curves = Sheets[Checks.PICKS.BossGate].events.open.curves
		local breakAt, doorsEnd, shockEnd = curves.swap.t0, curves.doors.t1, curves.shockw.t2
		local emergeEnd = (curves.emerge or curves.charge).t1
		local wasOpen, wasRebirth =
			ReplicatedStorage:GetAttribute(GateConfig.OPEN_ATTRIBUTE), player:GetAttribute("RebirthLevel")
		local ran, gateErr = pcall(function()
			ReplicatedStorage:SetAttribute(GateConfig.OPEN_ATTRIBUTE, false)
			player:SetAttribute("RebirthLevel", math.max(wasRebirth or 0, SidekickConfig.HudFromRebirth))
			task.wait(1)
			local shown, on = {}, {}
			for _, p in pieces(gateModel) do
				if p.Name ~= "SeamGlow" and visible(p) then
					table.insert(shown, p.Name)
				end
			end
			for _, e in emitters(gateModel) do
				if e.Enabled then
					table.insert(on, e.Name)
				end
			end
			check(
				"closed_gate_bare",
				#shown == 0 and "none" or table.concat(shown, "; ", 1, math.min(#shown, 8)),
				"none",
				#shown == 0
			)
			check("closed_gate_no_emitter", #on == 0 and "none" or table.concat(on, "; "), "none", #on == 0)
			local function thorn()
				return gateModel:FindFirstChild("Thorn01")
			end
			local function ring()
				return gateModel:FindFirstChild("ShockRing")
			end
			ReplicatedStorage:SetAttribute(GateConfig.OPEN_ATTRIBUTE, true)
			local start = os.clock()
			local function waitUntil(tau)
				while os.clock() - start < tau do
					RunService.Heartbeat:Wait()
				end
			end
			if GuiService.ReducedMotionEnabled then
				waitUntil(doorsEnd + 1)
				check("change_scene", "Reduced Motion on: the plain move only", "skipped", true)
				return
			end
			waitUntil(0.45 * emergeEnd)
			local early = thorn() and visible(thorn()) and extent(thorn()) or 0
			waitUntil(0.95 * emergeEnd)
			local late = thorn() and visible(thorn()) and extent(thorn()) or 0
			check("change_thorns_grow", ("%.2f then %.2f"):format(early, late), "growing", early > 0 and late > early)
			waitUntil(breakAt + 0.05)
			local leafA = leaves.LeafL and leaves.LeafL.CFrame
			local leafB = leaves.LeafR and leaves.LeafR.CFrame
			local ringSeen = false
			while os.clock() - start < breakAt + 0.5 do
				ringSeen = ringSeen or (ring() ~= nil and visible(ring()))
				RunService.Heartbeat:Wait()
			end
			check("change_ring_of_light", ringSeen, true, ringSeen)
			waitUntil(math.max(doorsEnd, shockEnd) + 0.6)
			local swingL = leafA and Checks.AngleDeg(leafA, leaves.LeafL.CFrame) or 0
			local swingR = leafB and Checks.AngleDeg(leafB, leaves.LeafR.CFrame) or 0
			check(
				"change_doors_swing",
				("%.1f / %.1f degrees"):format(swingL, swingR),
				">= 60",
				swingL >= 60 and swingR >= 60
			)
			local ringGone = ring() == nil or not visible(ring())
			check("change_ring_gone", ringGone, true, ringGone)
			local row, absent = PM.LANDMARKS.BossGate, {}
			local skip = { SeamGlow = true, ShockRing = true } -- gone once the seal has broken
			for _, n in row and row.Skip or {} do
				skip[n] = true
			end
			for _, p in row and Sheets[row.Sheet] and Sheets[row.Sheet].pieces or {} do
				if
					not p.from_mesh
					and not skip[p.name]
					and not (gateModel:FindFirstChild(p.name) and visible(gateModel[p.name]))
				then
					table.insert(absent, p.name)
				end
			end
			check(
				"open_gate_pieces_built",
				#absent == 0 and "none" or table.concat(absent, "; ", 1, math.min(#absent, 8)),
				"none",
				#absent == 0
			)
		end)
		ReplicatedStorage:SetAttribute(GateConfig.OPEN_ATTRIBUTE, wasOpen)
		player:SetAttribute("RebirthLevel", wasRebirth)
		check("boss_gate_completed", ran and "ok" or tostring(gateErr), "ok", ran)
	end

	return { Scenarios = scenarios }
end

return Module
