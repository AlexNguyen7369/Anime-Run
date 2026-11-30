--!nonstrict
-- The boss arenas (design doc 4.37, docs/BOSS_EVENT_SPEC.md "Arena"). Client-only: the diameter exceeds the streaming target.
-- Big Raga's sky arena is B "Last light" (owner 2026-11-30; replaces the primitive arena of tools/blender/arena/build_arena.py):
-- Client/BossRagaArenaView places his late table's meshes (stand-ins while not uploaded); the sky is the arena zone of
-- Client/BiomeEnvironment (the sunset profile). Built while
-- this player is in an event (player attribute BossEvent), or while the test attribute BossArenaPreview is on. While the event's boss
-- (ReplicatedStorage attribute BossEventBoss) is boss_mage, her colosseum C (Client/BossMageArenaView) and Client/BossMage stand instead;
-- boss_king: his own arena (Client/BossKingArenaView) and Client/BossKing, with Client/BossKingVfx.
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArenaConfig = require(Shared:WaitForChild("BossArenaConfig"))
local Cfg = ArenaConfig -- the standing arena's numbers; Big Raga's sky arena unless the colosseum stands
local Event = require(Shared:WaitForChild("BossEventConfig"))
local ATTRIBUTE = "BossArenaPreview"
local BossCatalog = require(Shared:WaitForChild("BossCatalog"))

-- Design doc 7 "Join size": a boss's meshes and images start loading when its poses arrive (2 minutes ahead) or its event starts,
-- not at the teleport, and not at the 30-minute announcement.
local preloaded = {}
local function preload(id)
	if id == nil or preloaded[id] then
		return
	end
	preloaded[id] = true
	local row = BossCatalog.Get(id)
	task.spawn(function()
		local models = ReplicatedStorage:WaitForChild("BossModels", 60)
		local list = { row.Portrait, row.DodgeIcon }
		for _, name in { row.Id, row.Minion and row.Minion.Id } do
			local model = models and name and models:WaitForChild(name, 60)
			if model then
				table.move(model:GetChildren(), 1, #model:GetChildren(), #list + 1, list)
			end
		end
		pcall(ContentProvider.PreloadAsync, ContentProvider, list)
	end)
end
ReplicatedStorage:GetAttributeChangedSignal("BossEventBoss"):Connect(function()
	preload(ReplicatedStorage:GetAttribute("BossEventBoss"))
end)
preload(ReplicatedStorage:GetAttribute("BossEventBoss"))
local function watchLate(late)
	if late.Name ~= "LateData" then
		return
	end
	local function arrived(child)
		if child:IsA("ModuleScript") then
			task.defer(pcall, require, child) -- compile the big pose tables now (prep), not on the event's first frame
		end
		for _, id in BossCatalog.Order do
			if BossCatalog.Get(id).Poses == child.Name then
				preload(id)
			end
		end
	end
	late.ChildAdded:Connect(arrived)
	for _, child in late:GetChildren() do
		arrived(child)
	end
end
ReplicatedStorage.ChildAdded:Connect(watchLate)
if ReplicatedStorage:FindFirstChild("LateData") then
	watchLate(ReplicatedStorage.LateData)
end

-- Join size (design doc 7): the view waits for an event or a preview; then only that boss's modules and poses load (viewOf).
while Players.LocalPlayer:GetAttribute("BossEvent") ~= true and ReplicatedStorage:GetAttribute(ATTRIBUTE) ~= true do
	RunService.Heartbeat:Wait()
end
local LateData = require(Shared:WaitForChild("LateData"))
local BossMageArenaView = require(script.Parent:WaitForChild("BossMageArenaView"))
local BossKingArenaView = require(script.Parent:WaitForChild("BossKingArenaView"))
local BossRagaArenaView = require(script.Parent:WaitForChild("BossRagaArenaView"))
local UiMotion = require(script.Parent:WaitForChild("UiMotion"))
local BossVfx = require(script.Parent:WaitForChild("BossVfx")) -- the capture's clock (BossVfx.ScrubTime, Studio only)

local PARTS_PER_FRAME = 60
-- The colosseum's rings (BossColosseum, through the kit): every second ring point unless it asks for another step.
local RING_STEP = 2
-- Placeholder sizes, all studs.
local DAIS_THICK = 14 -- the rise starts this far under his dais top
local GROWTH = Event.ScreamGrowth

local function look(hex, material, shadow)
	return { Color = Color3.fromHex(hex), Material = material, Shadow = shadow == true }
end

local folder = nil -- the built arena, nil when off
local added = 0
local raga = nil -- the boss, while the arena stands
local mage = nil -- or The Elf Mage or The Golden King (a Client/BossMage or BossKing), while her colosseum or his arena stands
local builtBoss = nil -- the boss id the standing arena was built for
local shownEffects = nil -- the standing boss's BossEffects folder, once its Vfx started

-- Call before each stretch of parts: yields every PARTS_PER_FRAME. False once the build was cancelled.
local function pace(mine)
	if added >= PARTS_PER_FRAME then
		added = 0
		task.wait()
	end
	return folder == mine
end

local function addPart(name, size, cframe, style, shape)
	local part = Instance.new("Part")
	part.Name = name
	part.Transparency = 0
	part.Anchored = true
	part.CanTouch = false
	-- Only the deck is solid, so that the camera stops at it and an arch passing never pops the camera in.
	part.CanCollide = name == "Deck"
	part.CanQuery = name == "Deck"
	part.CastShadow = style.Shadow
	part.Material = style.Material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Shape = shape or Enum.PartType.Block
	part.Size = size
	part.CFrame = cframe
	part.Color = style.Color
	part.Parent = folder
	added += 1
	return part
end

-- A ring of straight pieces, each as long as the chord at the outer edge so the ring has no gaps. With style2 the pieces
-- alternate, as the draft's lanes do; those stand a hair higher because neighbours overlap at their inner corners.
-- step: ring points a piece, default RING_STEP. Returns false if the build was cancelled.
local function addRing(mine, name, radius, width, height, top, style, style2, step)
	step = step or RING_STEP
	local length = (Cfg.RingPoint(radius + width / 2, 0) - Cfg.RingPoint(radius + width / 2, step)).Magnitude
	for k = 0, Cfg.Segments / step - 1 do
		if not pace(mine) then
			return false
		end
		local other = style2 ~= nil and k % 2 == 1
		local y = top - height / 2 + (other and 0.02 or 0)
		local a, b = Cfg.RingPoint(radius, k * step, y), Cfg.RingPoint(radius, (k + 1) * step, y)
		addPart(name, Vector3.new(width, height, length), CFrame.lookAt((a + b) / 2, b), other and style2 or style)
	end
	return true
end

-- Local axes around a ring angle: X outward, Y up, Z along the ring. Same turning sense as Cfg.RingPoint.
local function ringFrame(angle)
	return CFrame.new(Cfg.Center) * CFrame.Angles(0, angle, 0)
end

-- A boss's client modules, required on its first showing: each reads that boss's poses alone, waiting until they are delivered.
local views = {}
local function viewOf(boss)
	if not views[boss] then
		local poses = LateData.Get(BossCatalog.Get(boss).Poses)
		local rig, vfx = "BossRaga", "BossVfx"
		if boss == "boss_mage" then
			rig, vfx = "BossMage", "BossMageVfx"
		elseif boss == "boss_king" then
			rig, vfx = "BossKing", "BossKingVfx"
		end
		views[boss] = {
			Poses = poses,
			Rig = require(script.Parent:WaitForChild(rig)),
			Vfx = require(script.Parent:WaitForChild(vfx)),
			RoarAt = poses.Moves.shout and poses.Moves.shout.Events[1].Time,
		}
	end
	return views[boss]
end

local function refresh()
	local want = ReplicatedStorage:GetAttribute(ATTRIBUTE) == true
		or Players.LocalPlayer:GetAttribute("BossEvent") == true
	local id = ReplicatedStorage:GetAttribute("BossEventBoss")
	local boss = (id == "boss_mage" or id == "boss_king") and id or "boss_raga"
	if want == (folder ~= nil) and (not want or boss == builtBoss) then
		return
	end
	if folder then
		if mage or raga then
			views[builtBoss].Vfx.Stop()
		end
		folder:Destroy()
		folder = nil
		shownEffects = nil
		raga = nil
		mage = nil
		builtBoss = nil
	end
	if want then
		local mine = Instance.new("Folder")
		mine.Name = "BossArenaPreview"
		mine.Parent = Workspace
		folder = mine
		builtBoss = boss
		Cfg = ArenaConfig.For(boss)
		-- The arena stands at once; the boss joins it when its poses are here (at once when delivered before the teleport).
		task.spawn(function()
			local view = viewOf(boss)
			if folder ~= mine then
				return -- torn down while the poses were on their way
			end
			local rig = view.Rig.new(mine)
			local effects = Instance.new("Folder")
			effects.Name = "BossEffects"
			effects.Parent = mine
			if boss ~= "boss_raga" then
				mage = rig
			else
				raga = rig
			end
			view.Vfx.Start(effects, rig)
			shownEffects = effects
		end)
		if boss ~= "boss_raga" then
			local kit = { addPart = addPart, addRing = addRing, ringFrame = ringFrame, pace = pace, look = look }
			if boss == "boss_king" then
				BossKingArenaView.Build(mine, kit, Cfg)
			else
				BossMageArenaView.Build(mine, kit, Cfg)
			end
			return
		end
		BossRagaArenaView.Build(mine, { pace = pace }, Cfg)
	end
end

-- Seconds since the spawn from the server's start time, nil before it. A preview with no event shows it risen.
local function sinceSpawn(now)
	local start = ReplicatedStorage:GetAttribute("BossEventStart")
	if not start then
		return Event.IntroSeconds
	end
	local t = now - start - Event.PrepSeconds
	return t >= 0 and t or nil
end

-- Stage 2 from server time alone, so a late client is right: the growth, the wheel's turn, the scream's seconds left (nil outside it).
local function stage2At(now)
	if ReplicatedStorage:GetAttribute("BossEventStage") ~= 2 then
		return 1, 0, nil
	end
	local ends = ReplicatedStorage:GetAttribute("BossScreamEndsAt")
	local left = ends and ends > now and ends - now or nil
	local started = (ReplicatedStorage:GetAttribute("BossScheduleStart") or now)
		+ Event.IntroSeconds
		- Event.ScreamSeconds
	local done = left and math.clamp(1 - left / Event.ScreamSeconds, 0, 1) or 1
	return 1 + (GROWTH - 1) * done * done * (3 - 2 * done), Event.WheelSpinAt(now - started), left
end

-- Her entrance (BOSS_EVENT_SPEC "The Elf Mage"): lowered from the broken dome over RiseSeconds, easing to a stop. No stage 2.
local function stepMage()
	local now = Workspace:GetServerTimeNow()
	local since = sinceSpawn(now)
	local rise = since and (UiMotion.Reduced() and 1 or 1 - (1 - math.min(1, since / Event.RiseSeconds)) ^ 3)
	local schedule = ReplicatedStorage:GetAttribute("BossScheduleStart") or (since and now - since or now)
	local minionStart = ReplicatedStorage:GetAttribute("BossMinionStart")
	local move, localTime, golemMove, golemTime
	local scrubMove, scrubTime = BossVfx.ScrubTime()
	if scrubMove and views.boss_mage.Poses.Moves[scrubMove] then -- the capture (Studio): her move at its own clock
		move, localTime, golemMove, golemTime = scrubMove, scrubTime, scrubMove, scrubTime
		rise, since = 1, math.max(since or 0, Event.RiseSeconds)
	elseif minionStart then
		move, localTime, golemMove, golemTime = views.boss_mage.Poses.GolemAt(now - minionStart)
	else
		-- only her golem_fall row has golem frames: the fall plays on her clock after the golem's HP reaches 0
		move, localTime = views.boss_mage.Poses.Schedule(schedule, now)
		golemMove, golemTime = move, localTime
	end
	mage:Step(rise, move, localTime, now, golemMove, golemTime)
	views.boss_mage.Vfx.Step(since, move, localTime, golemMove, golemTime)
	BossMageArenaView.Step(folder) -- her arena's glow: her strike dim and REDUCED EFFECTS
	BossVfx.ScrubStep()
end

-- His entrance (BOSS_EVENT_SPEC "The Golden King", an open question taken as Big Raga's rise): up through the mound over
-- RiseSeconds. One schedule, no golem.
local function stepKing(dt)
	local KingPoses = views.boss_king.Poses
	local now = Workspace:GetServerTimeNow()
	local since = sinceSpawn(now)
	local rise = since and (UiMotion.Reduced() and 1 or KingPoses.RiseAt(since))
	local schedule = ReplicatedStorage:GetAttribute("BossScheduleStart") or (since and now - since or now)
	local move, localTime = KingPoses.Schedule(schedule, now)
	local scrubMove, scrubTime = BossVfx.ScrubTime()
	if scrubMove and KingPoses.Moves[scrubMove] then -- the capture (Studio): his move at its own clock
		move, localTime = scrubMove, scrubTime
		rise, since = 1, math.max(since or 0, Event.RiseSeconds)
	end
	mage:Step(rise, move, localTime)
	views.boss_king.Vfx.Step(since, move, localTime)
	BossKingArenaView.Step(folder, rise, move, dt) -- his halo and the arena's effects (REDUCED EFFECTS)
	BossVfx.ScrubStep()
end

-- The spawn rise (BOSS_EVENT_SPEC Flow, 1:00), through the dais from under the track, and every frame of the boss after it.
local function step(dt)
	if mage then
		if builtBoss == "boss_king" then
			stepKing(dt)
		else
			stepMage()
		end
		return
	end
	if not raga then
		return
	end
	local Poses = views.boss_raga.Poses
	local now = Workspace:GetServerTimeNow()
	local since = sinceSpawn(now)
	local rise = since and (UiMotion.Reduced() and 1 or Poses.RiseAt(since))
	local below = (1 - (rise or 0)) * (Cfg.BossTotalHeight + DAIS_THICK)
	local schedule = ReplicatedStorage:GetAttribute("BossScheduleStart") or (since and now - since or now)
	local move, localTime = Poses.Schedule(schedule, now)
	local growth, spin, screamLeft = stage2At(now)
	if screamLeft then
		move, localTime = "shout", views.boss_raga.RoarAt -- the approved pose, held: no new key frames (BOSS_EVENT_SPEC "Phase 2")
	end
	raga:Step(rise, below, move, localTime, now, growth, spin, screamLeft and not UiMotion.Reduced() and 1 or 0)
	views.boss_raga.Vfx.Step(since, move, localTime, screamLeft)
	BossRagaArenaView.Step(folder) -- his arena's pooled lights and flames (REDUCED EFFECTS)
end

RunService.Heartbeat:Connect(step)
-- The capture starts or ends: the shown boss's effects start over (cleared, then its move from 0 or the schedule).
BossVfx.OnScrub(function()
	if mage and shownEffects and views[builtBoss] then
		views[builtBoss].Vfx.Stop()
		views[builtBoss].Vfx.Start(shownEffects, mage)
	end
end)
ReplicatedStorage:GetAttributeChangedSignal(ATTRIBUTE):Connect(refresh)
Players.LocalPlayer:GetAttributeChangedSignal("BossEvent"):Connect(refresh)
ReplicatedStorage:GetAttributeChangedSignal("BossEventBoss"):Connect(refresh)
refresh()
