--!nonstrict
-- Per-zone sky, light, water, particles and ambient audio, client-local only (docs/BIOME_ENVIRONMENT_SPEC.md 5, 6, 8).
-- The zone comes from Shared/BiomeEnvironment.ZoneAt at the camera focus. Every property lerps from its current
-- value to the zone's profile over BLEND_SECONDS, shorter at high speed (sine ease); swaps (sky textures, reverb, particles) happen at the
-- blend midpoint under a haze peak. Values the profile leaves out stay at the server's replicated value, and a
-- server write (only WeatherService writes these) is kept as that value and re-applied over. REDUCED EFFECTS
-- (player attribute ReduceEffects) drops particles (zone and landmark emitters), one-shots, per-zone post-FX,
-- shadows and far landmark detail, and halves the tunnel lights (spec 3.5). An Underground profile has no sky and no weather mix.
-- Client/BiomeAmbience (prop motion) and Client/BiomeMeshes (Lane C meshes) write no Lighting.
local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Arena = require(Shared.BossArenaConfig)
local BossCatalog = require(Shared.BossCatalog)
local Env = require(Shared.BiomeEnvironment)
local WorldAudio = require(script.Parent:WaitForChild("WorldAudio"))
local LateData = require(Shared.LateData)
local WeatherConfig = require(Shared.WeatherConfig)

local player = Players.LocalPlayer
local terrain = Workspace.Terrain
local blendSeconds = Env.BLEND_SECONDS -- of the current blend; shorter at high speed (design doc 4.18)

local function reduced()
	return player:GetAttribute("ReduceEffects") == true
end

local function weatherActive()
	local spec = WeatherConfig.Events[ReplicatedStorage:GetAttribute("WeatherEvent") or ""]
	return spec ~= nil and spec.Sky ~= nil
end

-- Managed properties: { Group, Key (profile key), Prop, Find, Mix (weather mix), Reduce (baseline when reduced) }
local function atmosphere()
	return Lighting:FindFirstChildOfClass("Atmosphere")
end
local function named(name, class)
	return function()
		local inst = Lighting:FindFirstChild(name)
		return inst and inst:IsA(class) and inst or nil
	end
end
local function sky()
	return Lighting:FindFirstChildOfClass("Sky")
end
local function clouds()
	return terrain:FindFirstChildOfClass("Clouds")
end
local function lighting()
	return Lighting
end
local function getTerrain()
	return terrain
end

local entries = {}
local function manage(group, find, keys, opts)
	for key, prop in keys do
		if type(key) == "number" then
			key = prop
		end
		table.insert(entries, {
			Group = group,
			Key = key,
			Prop = prop,
			Find = find,
			Mix = opts and opts.Mix and opts.Mix[key] or false,
			Reduce = opts and opts.Reduce or false,
		})
	end
end
manage("Lighting", lighting, {
	"ClockTime",
	"Brightness",
	"Ambient",
	"OutdoorAmbient",
	"ExposureCompensation",
	"ColorShift_Top",
	"EnvironmentDiffuseScale",
	"EnvironmentSpecularScale",
}, { Mix = { ClockTime = true, Brightness = true, OutdoorAmbient = true } })
manage(
	"Atmosphere",
	atmosphere,
	{ "Density", "Offset", "Color", "Decay", "Glare", "Haze" },
	{ Mix = { Density = true, Color = true, Haze = true } } -- the Atmosphere properties weather writes
)
manage("Grade", named("Grade", "ColorCorrectionEffect"), { "Brightness", "Contrast", "Saturation", "TintColor" }, {
	Reduce = true,
})
manage("Bloom", named("Bloom", "BloomEffect"), { "Intensity", "Size", "Threshold" }, { Reduce = true })
manage("SunRays", named("SunRays", "SunRaysEffect"), { "Intensity", "Spread" }, { Reduce = true })
manage("Clouds", clouds, { "Cover", "Density", "Color" }, { Mix = { Cover = true, Density = true, Color = true } })
manage("Water", getTerrain, {
	Color = "WaterColor",
	Transparency = "WaterTransparency",
	Reflectance = "WaterReflectance",
	WaveSize = "WaterWaveSize",
	WaveSpeed = "WaterWaveSpeed",
})
manage("Sky", sky, {
	"SunAngularSize",
	"MoonAngularSize",
	"StarCount",
	"CelestialBodiesShown",
	"SunTextureId",
	"MoonTextureId",
})
local FACES = { "Bk", "Dn", "Ft", "Lf", "Rt", "Up" }
for _, face in FACES do
	manage("Skybox", sky, { [face] = "Skybox" .. face })
end
manage("Shadows", lighting, { "GlobalShadows" })
local reverbEntry = {
	Group = "Reverb",
	Prop = "AmbientReverb",
	Find = function()
		return SoundService
	end,
}
table.insert(entries, reverbEntry)

-- Underground profiles (Atmosphere.Underground = true, spec 3.5): no sky, no sun, no clouds, so only the tunnel lights
-- and Ambient light the scene. These win over the profile; its Ambient, OutdoorAmbient and Environment scales stay.
local UNDERGROUND = {
	Lighting = { ClockTime = 0, Brightness = 0 },
	Sky = { StarCount = 0, CelestialBodiesShown = false },
	Clouds = { Cover = 0 },
}

local zone, profile, audio = nil, Env.Profile(0), {}
local blendStart = -math.huge
local quietBlend = false -- a blend with no haze peak (Big Raga's Phase 2 look coming or going)
local blendBoss = nil -- the boss whose arena profile the last blend took (Env.Profile's second argument)
local dirty = false
local landed = true -- false from a blend's start until the frame that writes its goals

local function same(a, b)
	if type(a) == "number" and type(b) == "number" then
		return math.abs(a - b) < 1e-3
	elseif typeof(a) == "Color3" and typeof(b) == "Color3" then
		return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 3e-3
	end
	return a == b
end

local function lerp(a, b, t)
	if type(a) == "number" and type(b) == "number" then
		return a + (b - a) * t
	elseif typeof(a) == "Color3" and typeof(b) == "Color3" then
		return a:Lerp(b, t)
	end
	return t >= 0.5 and b or a
end

-- Binds an entry to its instance once it exists: its server value and a listener for server writes
local function bind(e)
	if e.Inst and e.Inst.Parent then
		return e.Inst
	end
	local inst = e.Find()
	if not inst then
		return nil
	end
	e.Inst = inst
	e.Server = inst[e.Prop]
	e.Current = e.Server
	e.From = e.Server
	inst:GetPropertyChangedSignal(e.Prop):Connect(function()
		if Lighting:GetAttribute("SummonPreviewActive") then
			return
		end
		if not same(inst[e.Prop], e.Written) then
			e.Server = inst[e.Prop] -- a server write (weather): keep it and re-apply over it next frame
			e.Current = e.Server
			dirty = true
		end
	end)
	return inst
end

local function skyboxFace(face)
	return Env.SkyboxFace(zone, profile, face) -- nil: the place's own face (target falls back to e.Server)
end

-- Big Raga's Phase 2 (BOSS_EVENT_SPEC "Phase 2", "Sky arena B"; owner 2026-11-06: darkish, no red tint): in his arena while
-- BossEventStage is 2, the ambient, the air and the sun take his late table's Lighting.Phase2 (src/late/BossRagaArena; values
-- proposed). The grade itself is Client/BossVfx's BossPhase2Tone. Nil outside it, or before the table has arrived.
local PHASE2_BLEND = 0.8 -- s, as BossVfx's tone (proposed)
local phase2Look = nil
local function phase2()
	if zone ~= Env.ARENA_ZONE or blendBoss ~= "boss_raga" or ReplicatedStorage:GetAttribute("BossEventStage") ~= 2 then
		return nil
	end
	local data = LateData.Peek("BossRagaArena")
	local look = type(data) == "table" and type(data.Lighting) == "table" and data.Lighting.Phase2
	return type(look) == "table" and look or nil
end
local function phase2Value(e, v)
	local look = phase2Look
	if not look or v == nil then
		return v
	elseif e.Group == "Lighting" and e.Key == "Ambient" and look.Ambient then
		return look.Ambient
	elseif e.Group == "Lighting" and e.Key == "ColorShift_Top" and look.SunColor then
		return look.SunColor
	elseif e.Group == "Lighting" and e.Key == "Brightness" and type(v) == "number" then
		return v * (look.SunBrightnessScale or 1)
	elseif e.Group == "Atmosphere" and e.Key == "Color" and look.AirColor then
		return look.AirColor
	end
	return v
end

-- The value an entry blends to in the current zone
local function target(e)
	local v
	if e.Group == "Reverb" then
		local name = audio.Reverb
		v = type(name) == "string" and Enum.ReverbType[name] or nil
	elseif e.Group == "Shadows" then
		v = reduced() and false or nil
	elseif e.Group == "Sky" and (e.Key == "SunTextureId" or e.Key == "MoonTextureId") then
		local row = Env.Asset(zone, profile.Sky and profile.Sky[e.Key], "Texture") -- an AssetKey, never a raw id
		v = row and row.Id
	elseif e.Group == "Skybox" then
		-- the Golden King's dusk (Lighting attribute BossStrikeDusk): the plaza's reviewed gradient sky while his move runs
		local dusk = Lighting:GetAttribute("BossStrikeDusk")
		local row = type(dusk) == "number" and dusk > 0 and Env.Asset(0, "SkyGolden", "Skybox")
		v = row and (row.Faces and row.Faces[e.Key] or row.Id) or skyboxFace(e.Key)
	elseif profile.Underground and UNDERGROUND[e.Group] and UNDERGROUND[e.Group][e.Key] ~= nil then
		v = UNDERGROUND[e.Group][e.Key]
	elseif not (e.Reduce and reduced()) then
		local group = profile[e.Group]
		v = phase2Value(e, group and group[e.Key])
	end
	if v == nil then
		return e.Server
	-- no weather underground (spec 3.5) or in the arena's clean sky
	elseif e.Mix and weatherActive() and not profile.Underground and zone ~= Env.ARENA_ZONE then
		return lerp(v, e.Server, Env.WEATHER_MIX)
	end
	return v
end

-- The boss strike dim (Client/BossMageVfx, BOSS_EVENT_SPEC "Elf Mage strike lighting"): Lighting attribute BossStrikeDim, 0 to 1,
-- takes the profile's brightness and ambients down to DIM_FLOOR of themselves; unset, the profile is written exactly. Lighting
-- attribute BossStrikeFloor, a number, replaces DIM_FLOOR while set (the Golden King's Gates: about 0.12, Client/BossKingVfx).
local DIM_FLOOR = 0.25 -- proposed
local DIMMED = { Brightness = true, Ambient = true, OutdoorAmbient = true }
-- Lighting attribute BossStrikeHaze, 0 to 1 (her lightning's storm, owner 2026-11-12): the Atmosphere toward a dark purple haze.
local HAZE = {
	Density = 0.4,
	Haze = 2.8,
	Color = Color3.fromRGB(175, 140, 225),
	Decay = Color3.fromRGB(125, 100, 185),
} -- proposed (5634ce6 sheet: a mid purple haze, not black)
local HAZE_AMBIENT = 0.12 -- with the haze, the ambients go this low (her a dark shape against the bolts); else DIM_FLOOR
-- and take this lilac fill instead of near black (Studio 2026-11-12: scaled down they read navy, the sheet's room is soft violet)
local HAZE_FILL = { Ambient = Color3.fromRGB(125, 100, 175), OutdoorAmbient = Color3.fromRGB(145, 120, 195) } -- proposed
-- Lighting attribute BossStrikeDusk, 0 to 1 (the Golden King's Gates and Enuma, his sheets' dusk): the Atmosphere toward a violet
-- to sand dusk and the ambients toward a warm mauve fill, instead of the arena's blue (proposed).
local DUSK = {
	Density = 0.25,
	Haze = 1.2,
	Glare = 0.2,
	Color = Color3.fromRGB(215, 175, 185),
	Decay = Color3.fromRGB(150, 110, 170),
}
local DUSK_FILL = { Ambient = Color3.fromRGB(150, 115, 120), OutdoorAmbient = Color3.fromRGB(185, 145, 145) }
local function dimmed(e, value)
	local h = Lighting:GetAttribute("BossStrikeHaze")
	local dusk = Lighting:GetAttribute("BossStrikeDusk")
	if e.Group == "Atmosphere" and DUSK[e.Key] ~= nil and type(dusk) == "number" and dusk > 0 then
		local goal, u = DUSK[e.Key], math.min(dusk, 1)
		if type(value) == "number" then
			return value + (goal - value) * u
		end
		return typeof(value) == "Color3" and value:Lerp(goal, u) or value
	end
	if e.Group == "Atmosphere" and HAZE[e.Key] ~= nil and type(h) == "number" and h > 0 then
		local goal, u = HAZE[e.Key], math.min(h, 1)
		if type(value) == "number" then
			return value + (math.max(goal, value) - value) * u
		end
		return typeof(value) == "Color3" and value:Lerp(goal, u) or value
	end
	local f = Lighting:GetAttribute("BossStrikeDim")
	if e.Group ~= "Lighting" or not DIMMED[e.Key] or type(f) ~= "number" or f <= 0 then
		return value
	end
	local base = Lighting:GetAttribute("BossStrikeFloor")
	base = type(base) == "number" and math.clamp(base, 0, 1) or DIM_FLOOR
	local floor = base
	if e.Key ~= "Brightness" and type(h) == "number" and h > 0 then
		floor = base + (HAZE_AMBIENT - base) * math.min(h, 1)
	end
	local scale = 1 - (1 - floor) * math.min(f, 1)
	if type(value) == "number" then
		return value * scale
	end
	if typeof(value) ~= "Color3" then
		return value
	end
	local dark = value:Lerp(Color3.new(), 1 - scale)
	local fill = HAZE_FILL[e.Key]
	if fill and type(h) == "number" and h > 0 then
		return dark:Lerp(fill, math.min(h, 1))
	end
	fill = DUSK_FILL[e.Key]
	return fill and type(dusk) == "number" and dusk > 0 and dark:Lerp(fill, math.min(dusk, 1)) or dark
end

local function write(e, value)
	if not same(e.Current, value) then
		e.Current = value
		e.Written = value
		e.Inst[e.Prop] = value
	end
end

-- Particles: one client-only box ahead of the camera with up to PARTICLE_EMITTERS emitters (spec 5.2)
local box = Instance.new("Part")
box.Name = "BiomeParticles"
box.Anchored = true
box.CanCollide = false
box.CanQuery = false
box.CanTouch = false
box.Transparency = 1
box.Parent = Workspace.CurrentCamera or Workspace
local emitters = {}
for i = 1, Env.PARTICLE_EMITTERS do
	local e = Instance.new("ParticleEmitter")
	e.Name = "Zone" .. i
	e.Enabled = false
	e.Shape = Enum.ParticleEmitterShape.Box
	e.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	e.Parent = box
	emitters[i] = { Emitter = e, Rate = 0 }
end

local function texture(key)
	if type(key) ~= "string" then
		return nil
	end
	if string.match(key, "^rbxasset://") then -- engine built-ins only; uploaded ids come from the ledger
		return key
	end
	local row = Env.Asset(zone, key, "Texture")
	return row and row.Id
end

local function configureParticles()
	local list = profile.Particles or {}
	for i, slot in emitters do
		local cfg = list[i]
		local tex = cfg and texture(cfg.Texture)
		slot.Rate = tex and math.min(cfg.Rate or 10, Env.PARTICLE_MAX_RATE) or 0
		if tex then
			local e = slot.Emitter
			e.Texture = tex
			e.Color = typeof(cfg.Color) == "ColorSequence" and cfg.Color
				or ColorSequence.new(cfg.Color or Color3.new(1, 1, 1))
			e.Size = NumberSequence.new(cfg.Size or 0.5)
			e.Lifetime = NumberRange.new(cfg.Lifetime or 4)
			e.Speed = NumberRange.new(cfg.Speed or 1)
			e.SpreadAngle = Vector2.new(cfg.SpreadAngle or 180, cfg.SpreadAngle or 180)
			e.LightEmission = cfg.LightEmission or 0
		end
		if i == 1 then
			box.Size = cfg and cfg.Area or Vector3.new(60, 30, 60)
		end
	end
end

-- Audio (spec 6, AUDIO_SPEC 2): the bus Ambience > AmbienceDuck (Shared/SoundGroups, Lane A; Client/WorldAudio until
-- then) holds two sub-groups A / B that crossfade. The Settings SOUND toggle (Client/SoundMute) and the AMBIENCE slider
-- write the top group Ambience, stings duck AmbienceDuck, and the crossfade writes only A / B; the one-shots carry the
-- bus too, so a Sound made in Workspace while muted is silent with no hook. Keys resolve through the bank (Env.Sound).
local ambience = WorldAudio.AmbienceBus()
local loops = {}
for _, name in { "A", "B" } do
	local group = Instance.new("SoundGroup")
	group.Name = "Ambience" .. name
	group.Volume = 0
	group.Parent = ambience
	local sound = Instance.new("Sound")
	sound.Name = "Loop" .. name
	sound.Looped = true
	sound.SoundGroup = group
	sound.Parent = group
	loops[name] = { Group = group, Sound = sound, Volume = 0, From = 0 }
end
local active, idle = loops.A, loops.B

local function startLoop()
	active, idle = idle, active
	local row = Env.Sound(audio.Loop)
	active.Sound:Stop()
	active.Sound.SoundId = row and row.Id or ""
	active.Volume = row and (audio.Volume or Env.LOOP_VOLUME) or 0
	if row then
		active.Sound:Play()
	end
	for _, l in loops do
		l.From = l.Group.Volume
	end
end

-- Sky textures of zone z (skybox faces, sun, moon), downloaded once ahead of the boundary so the midpoint swap
-- shows the new sky at once instead of waiting on the asset (design doc 4.18)
local preloaded = {}
local function preloadSky(z)
	if preloaded[z] or Env.BiomeOf(z) == nil then
		return
	end
	preloaded[z] = true
	local look, ids = Env.Profile(z).Sky or {}, {}
	local row = Env.Asset(z, look.Skybox, "Skybox")
	for _, face in row and FACES or {} do
		table.insert(ids, row.Faces and row.Faces[face] or row.Id)
	end
	for _, key in { "SunTextureId", "MoonTextureId" } do
		local tex = Env.Asset(z, look[key], "Texture")
		if tex then
			table.insert(ids, tex.Id)
		end
	end
	if #ids > 0 then
		task.spawn(pcall, ContentProvider.PreloadAsync, ContentProvider, ids)
	end
end

local swapped = true
local function startBlend(z, seconds)
	zone = z
	Env.CurrentZone = z
	blendBoss = BossCatalog.Current().Id
	profile, audio = Env.Profile(z, blendBoss), Env.Audio(z)
	blendStart = os.clock()
	blendSeconds = seconds
	quietBlend = false
	phase2Look = phase2()
	preloadSky(z + 1) -- the run goes through the tracks in Number order
	swapped = false
	landed = false
	for _, e in entries do
		if bind(e) then
			e.From = e.Current
		end
	end
	startLoop()
end

for _, name in { "BossStrikeDim", "BossStrikeHaze", "BossStrikeFloor", "BossStrikeDusk" } do
	Lighting:GetAttributeChangedSignal(name):Connect(function()
		dirty = true
	end)
end
Lighting:GetAttributeChangedSignal("SummonPreviewActive"):Connect(function()
	if not Lighting:GetAttribute("SummonPreviewActive") then
		dirty = true
	end
end)
RunService.RenderStepped:Connect(function()
	if Lighting:GetAttribute("SummonPreviewActive") then
		return
	end
	local camera = Workspace.CurrentCamera
	if camera then
		box.CFrame = camera.CFrame * CFrame.new(0, 0, -Env.PARTICLE_AHEAD)
	end
	local look = phase2()
	if look ~= phase2Look then -- Big Raga's Phase 2 look starts or ends: a short blend from where each value stands
		phase2Look = look
		for _, e in entries do
			if bind(e) then
				e.From = e.Current
			end
		end
		blendStart, blendSeconds, quietBlend, landed = os.clock(), PHASE2_BLEND, true, false
	end
	local t = (os.clock() - blendStart) / blendSeconds
	local blending = t < 1
	-- The frame past the blend's end still writes the goals: a short blend (BLEND_MIN) over slow frames would otherwise stop at
	-- its last lerp, short of the profile.
	if not (blending or dirty or not landed) then
		return
	end
	dirty = false
	landed = not blending
	local k = Env.Ease(t)
	local peak = blending and not quietBlend and math.sin(math.pi * math.clamp(t, 0, 1)) or 0
	if not swapped and t >= 0.5 then
		swapped = true
		configureParticles()
	end
	for _, e in entries do
		if bind(e) then
			local goal = target(e)
			local value = blending and lerp(e.From, goal, k) or goal
			if peak > 0 and e.Group == "Atmosphere" and (e.Key == "Haze" or e.Key == "Density") then
				value += peak * (e.Key == "Haze" and Env.HAZE_PEAK or Env.DENSITY_PEAK)
			end
			write(e, dimmed(e, value))
		end
	end
	local fade = blending and (t < 0.5 and 1 - 2 * t or 2 * t - 1) or 1
	for _, slot in emitters do
		slot.Emitter.Enabled = slot.Rate > 0 and not reduced()
		slot.Emitter.Rate = slot.Rate * fade
	end
	for _, l in loops do
		local goal = l == active and l.Volume or 0
		l.Group.Volume = blending and l.From + (goal - l.From) * k or goal
	end
	if not blending and idle.Sound.IsPlaying then
		idle.Sound:Stop()
	end
end)

-- Zone check every POLL at the camera focus; a new zone must hold for HOLD (Env.ForcedZone overrides, for tests).
-- High speed (design doc 4.18): hold and blend shrink with the focus speed (HOLD_STUDS, BLEND_STUDS). While racing
-- the zone is the server's RunTrack on this player's runner rig (switches at the finish pad, no hold); ZoneAt (nearest
-- centre line) only while walking, where a neighbouring track can be nearer. The boss arena beats both: in the event, in
-- its preview, or with the focus still over it, since the server clears BossEvent before the teleport home and ZoneAt
-- would call that moment Track 8.
local ARENA_MARGIN = 100 -- placeholder: studs past the ring's outer edge
local function inArena(focus)
	if player:GetAttribute("BossEvent") == true or ReplicatedStorage:GetAttribute("BossArenaPreview") == true then
		return true
	end
	local arena = Arena.For(BossCatalog.Current().Id)
	local reach = arena.InnerRadius + arena.Width + ARENA_MARGIN
	return ((focus - arena.Center) * Vector3.new(1, 0, 1)).Magnitude < reach
end
local function runTrack()
	for _, rig in CollectionService:GetTagged("RunnerRig") do -- Server/RunnerService.RUNNER_TAG
		if rig:GetAttribute("Owner") == player.UserId then
			return rig:GetAttribute("RunTrack")
		end
	end
	return nil
end
task.spawn(function()
	local pending, since = nil, 0
	local last, lastAt = nil, os.clock()
	preloadSky(1) -- the first track, from the plaza
	while true do
		local camera = Workspace.CurrentCamera
		local now = os.clock()
		local z, speed, velocity = Env.ForcedZone, 0, Vector3.zero
		local hold, blend = Env.HOLD, Env.BLEND_SECONDS
		local racing = false
		if z == nil and camera then
			local focus = camera.Focus.Position
			if last and now > lastAt then
				velocity = (focus - last) * Vector3.new(1, 0, 1) / (now - lastAt)
				speed = velocity.Magnitude
			end
			last, lastAt = focus, now
			if speed > 0 then
				hold = math.min(Env.HOLD, Env.HOLD_STUDS / speed)
				blend = math.clamp(Env.BLEND_STUDS / speed, Env.BLEND_MIN, Env.BLEND_SECONDS)
			end
			local arena = inArena(focus)
			if arena then
				blend = Env.BLEND_MIN -- the sky is set before the teleport lands
			end
			z = not arena and runTrack() or nil
			racing = arena or z ~= nil
			z = arena and Env.ARENA_ZONE or z or Env.ZoneAt(focus)
		end
		-- In the arena zone a change of boss (a preview, the next event) blends to that boss's room at once
		local reboss = z == Env.ARENA_ZONE and zone == z and BossCatalog.Current().Id ~= blendBoss
		if reboss then
			startBlend(z, Env.BLEND_MIN)
		elseif z ~= nil and z ~= zone then
			if zone == nil or racing or Env.ForcedZone ~= nil or (pending == z and now - since >= hold) then
				startBlend(z, blend)
				pending = nil
			elseif pending ~= z then
				pending, since = z, now
			end
		else
			pending = nil
		end
		task.wait(Env.POLL)
	end
end)

-- One-shots: a random one every ONESHOT_EVERY seconds, ONESHOT_DISTANCE studs from the camera (off when reduced)
task.spawn(function()
	local rng = Random.new()
	while true do
		task.wait(rng:NextNumber(Env.ONESHOT_EVERY.Min, Env.ONESHOT_EVERY.Max))
		local shots = audio.OneShots or {}
		local camera = Workspace.CurrentCamera
		local row = #shots > 0 and Env.Sound(shots[rng:NextInteger(1, #shots)])
		if row and camera and not reduced() then
			local angle = rng:NextNumber(0, 2 * math.pi)
			local dist = rng:NextNumber(Env.ONESHOT_DISTANCE.Min, Env.ONESHOT_DISTANCE.Max)
			local at = Instance.new("Attachment")
			at.WorldPosition = camera.CFrame.Position + Vector3.new(math.cos(angle), 0, math.sin(angle)) * dist
			at.Parent = terrain
			local sound = Instance.new("Sound")
			sound.SoundId = row.Id
			sound.Volume = rng:NextNumber(Env.ONESHOT_VOLUME.Min, Env.ONESHOT_VOLUME.Max)
			sound.SoundGroup = ambience
			sound.Parent = at
			sound.Ended:Once(function()
				at:Destroy()
			end)
			sound:Play()
			task.delay(30, function()
				at:Destroy() -- a sound that never loads
			end)
		end
	end
end)

-- Weather layer (spec 6, AUDIO_SPEC 4.5): while a weather event runs, its loop plays under the ambience bus in its own
-- group (faded over WEATHER_FADE), and WorldWeatherStart marks the change. Clear (or no event) is silence. Not cut by
-- REDUCED EFFECTS. Values placeholders.
local WEATHER_LOOPS =
	{ rain = "WorldRainLoop", night = "WorldNightLoop", gold = "WorldGoldRushLoop", aurora = "WorldAuroraLoop" }
local WEATHER_VOLUME = 0.3
local WEATHER_FADE = 2
local weatherGroup = ambience:FindFirstChild("AmbienceWeather")
if not (weatherGroup and weatherGroup:IsA("SoundGroup")) then
	weatherGroup = Instance.new("SoundGroup")
	weatherGroup.Name = "AmbienceWeather"
	weatherGroup.Volume = 0
	weatherGroup.Parent = ambience
end
local weatherKey, weatherSound = nil, nil
local function onWeather(first)
	local key = WEATHER_LOOPS[ReplicatedStorage:GetAttribute("WeatherEvent") or ""]
	if key == weatherKey then
		return
	end
	weatherKey = key
	local old = weatherSound
	weatherSound = nil
	TweenService:Create(weatherGroup, TweenInfo.new(WEATHER_FADE), { Volume = 0 }):Play()
	task.delay(WEATHER_FADE, function()
		if old then
			old:Destroy()
		end
		if weatherKey ~= key or not key then
			return
		end
		weatherSound =
			WorldAudio.Sound(key, weatherGroup, { Looped = true, Volume = WEATHER_VOLUME, Group = weatherGroup })
		if weatherSound then
			weatherSound:Play()
			TweenService:Create(weatherGroup, TweenInfo.new(WEATHER_FADE), { Volume = 1 }):Play()
		end
	end)
	if key and not first then
		WorldAudio.Play("WorldWeatherStart")
	end
end
ReplicatedStorage:GetAttributeChangedSignal("WeatherEvent"):Connect(function()
	onWeather(false)
end)
task.spawn(onWeather, true)

-- REDUCED EFFECTS (spec 8): mesh shadows off and far hero detail hidden; post-FX, shadows and particles follow
-- `reduced()` in the blend loop above
local function applyShadow(part)
	if part:IsA("BasePart") then
		if part:GetAttribute("BiomeCastShadow") == nil then
			part:SetAttribute("BiomeCastShadow", part.CastShadow)
		end
		part.CastShadow = part:GetAttribute("BiomeCastShadow") and not reduced()
	end
end
CollectionService:GetInstanceAddedSignal("BiomeAsset"):Connect(applyShadow)

-- Landmark particle emitters (tag BiomeEmitter = Shared/BiomeDressing.EMITTER_TAG): off under REDUCED EFFECTS, like
-- the zone particles
local EMITTER_TAG = "BiomeEmitter"
local function applyEmitter(e)
	if e:IsA("ParticleEmitter") then
		e.Enabled = not reduced()
	end
end
CollectionService:GetInstanceAddedSignal(EMITTER_TAG):Connect(applyEmitter)

-- Fight scene beams and lights (tag BiomeEffect = Shared/BiomeDressing.EFFECT_TAG, spec 7 Track 7): REDUCED EFFECTS
-- hides each beam and turns each light off, or down to its ReducedBrightness attribute
local EFFECT_TAG = "BiomeEffect"
local function applyEffect(inst)
	local off = reduced()
	if inst:IsA("Beam") then
		inst.Enabled = not off
	elseif inst:IsA("Light") then
		local dim = inst:GetAttribute("ReducedBrightness")
		inst.Enabled = not (off and dim == nil)
		inst.Brightness = off and dim or inst:GetAttribute("Brightness") or inst.Brightness
	end
end
CollectionService:GetInstanceAddedSignal(EFFECT_TAG):Connect(applyEffect)

-- Tunnel light strips (spec 3.5; tag TunnelLight = Shared/Tunnel.LIGHT_TAG, attribute Index): REDUCED EFFECTS hides
-- every second lit strip (by Lit) and every second unlit one (by Index) and stops the flicker; otherwise one lit strip (attribute Lit, the ones holding a SurfaceLight,
-- Shared/Tunnel.LIGHT_STRIDE) in FLICKER_EVERY flickers while near the camera. PERF-06: the flicker steps FLICKER_HZ
-- times a second over those strips only and writes a property only when a strip goes dark or comes back
local LIGHT_TAG = "TunnelLight"
local FLICKER_EVERY = 4 -- placeholder: "a few lights flicker" (with a light on every 3rd strip, about 1 strip in 12)
local FLICKER_DISTANCE = 300 -- placeholder: studs from the camera
local FLICKER_HZ = 20 -- placeholder: the noise below moves about 7 steps a second
local flickers = {} -- strip -> { Light, Brightness (the server's), Seed, Dark }
local function applyLight(strip)
	local index = strip:GetAttribute("Index")
	local light = strip:FindFirstChildOfClass("SurfaceLight")
	if type(index) ~= "number" then
		return
	end
	local lit = strip:GetAttribute("Lit")
	if light and type(lit) == "number" and lit % FLICKER_EVERY == 0 and not flickers[strip] then
		flickers[strip] = { Light = light, Brightness = light.Brightness, Seed = index * 0.37, Dark = false }
	end
	-- REDUCED EFFECTS halves the real lights (spec 3.5): only every LIGHT_STRIDE-th row is lit and side strips also
	-- advance Index, so the lit strips can all share one Index parity; hide them by their own count, Lit, instead.
	-- Unlit Neon strips keep hiding every second Index, as before
	local key = if type(lit) == "number" then lit else index
	local off = reduced() and key % 2 == 0
	strip.LocalTransparencyModifier = off and 1 or 0
	local f = flickers[strip]
	if f then
		f.Dark = false
	end
	if light then
		light.Enabled = not off
		light.Brightness = f and f.Brightness or light.Brightness
	end
end
CollectionService:GetInstanceAddedSignal(LIGHT_TAG):Connect(applyLight)
CollectionService:GetInstanceRemovedSignal(LIGHT_TAG):Connect(function(strip)
	flickers[strip] = nil
end)
task.spawn(function()
	while true do
		task.wait(1 / FLICKER_HZ)
		local camera = Workspace.CurrentCamera
		if not reduced() and camera and next(flickers) ~= nil then
			local eye, t = camera.CFrame.Position, os.clock()
			for strip, f in flickers do
				if (strip.Position - eye).Magnitude < FLICKER_DISTANCE then
					-- short dark stutters: noise below the threshold blanks the strip
					local dark = math.noise(t * 7, f.Seed) < -0.25
					if dark ~= f.Dark then
						f.Dark = dark
						f.Light.Brightness = dark and f.Brightness * 0.1 or f.Brightness
						strip.LocalTransparencyModifier = dark and 0.6 or 0
					end
				end
			end
		end
	end
end)

local function applyQuality()
	for _, part in CollectionService:GetTagged("BiomeAsset") do
		applyShadow(part)
	end
	for _, strip in CollectionService:GetTagged(LIGHT_TAG) do
		applyLight(strip)
	end
	for _, e in CollectionService:GetTagged(EMITTER_TAG) do
		applyEmitter(e)
	end
	for _, e in CollectionService:GetTagged(EFFECT_TAG) do
		applyEffect(e)
	end
	dirty = true
end
player:GetAttributeChangedSignal("ReduceEffects"):Connect(applyQuality)
ReplicatedStorage:GetAttributeChangedSignal("WeatherEvent"):Connect(function()
	dirty = true
end)
applyQuality()

local hidden = {} -- BiomeDetail instance -> true while hidden
task.spawn(function()
	while true do
		local camera = Workspace.CurrentCamera
		local eye = camera and camera.CFrame.Position
		-- full effects with nothing hidden: nothing to scan
		for _, inst in (reduced() or next(hidden) ~= nil) and CollectionService:GetTagged("BiomeDetail") or {} do
			local pos = inst:IsA("Model") and inst:GetPivot().Position or inst:IsA("BasePart") and inst.Position
			local hide = reduced() and eye ~= nil and pos ~= nil and (pos - eye).Magnitude > Env.DETAIL_DISTANCE
			if (hidden[inst] or false) ~= hide then
				hidden[inst] = hide or nil
				for _, part in inst:IsA("BasePart") and { inst } or inst:GetDescendants() do
					if part:IsA("BasePart") then
						part.LocalTransparencyModifier = hide and 1 or 0
					end
				end
			end
		end
		task.wait(1)
	end
end)
