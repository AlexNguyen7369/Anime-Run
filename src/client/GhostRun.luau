--!nonstrict
-- Ghost races (design doc 4.54, docs/GHOST_RACE_SPEC.md): on an NPC track the player has already won, a see-through copy
-- of the player's runner runs the player's lane at the pace of the saved best time (the NpcRace Start event's BestTime).
-- Client only, like the NPC (Client/NpcRacerView, which passes every NpcRace event to OnRaceEvent): nobody else sees it
-- and it changes no result or number. Also shows the NEW BEST toast when the server marks a win NewBest (spec 6).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GhostRace = require(Shared:WaitForChild("GhostRace"))
local NpcRacer = require(Shared:WaitForChild("NpcRacer"))
local RouteMath = require(Shared:WaitForChild("RaceProgressMap"))
local RunnerFactory = require(Shared:WaitForChild("RunnerFactory"))
local TrackBuilder = require(Shared:WaitForChild("TrackBuilder"))
local UiTheme = require(Shared:WaitForChild("UiTheme"))
local RunnerVisual = require(script.Parent:WaitForChild("RunnerVisual"))
local UiMotion = require(script.Parent:WaitForChild("UiMotion"))
local UiFeedback = require(script.Parent:WaitForChild("UiFeedback"))

-- design doc 4.57: whether the relay's card replaces solo-run feedback now (Client/RelayRun.Suppresses; while a relay
-- runs, or its card shows). If RelayRun is missing (10 s) or fails to load, a running relay alone counts.
local okRelay, RelayRun = pcall(function()
	return require(script.Parent:WaitForChild("RelayRun", 10))
end)
local function relaySuppresses()
	if okRelay and type(RelayRun) == "table" and type(RelayRun.Suppresses) == "function" then
		return RelayRun.Suppresses()
	end
	return Players.LocalPlayer:GetAttribute("RelayState") == "Running"
end
local player = Players.LocalPlayer
local GhostRun = {}

-- The player's lane per track number (spec 3), built on first use from the chain the server builds.
local lanes = nil
local function laneFor(track)
	if not lanes then
		lanes = {}
		for _, entry in NpcRacer.ChainEntries() do
			lanes[entry.Number] = NpcRacer.LanePath(entry, TrackBuilder.LANE_OFFSET)
		end
	end
	return lanes[track]
end

local function state()
	return {
		Setting = player:GetAttribute(GhostRace.SETTING),
		DuelActive = player:GetAttribute("DuelActive"),
		BossEvent = player:GetAttribute("BossEvent"),
		Relay = relaySuppresses(), -- design doc 4.54, 4.57: no ghost while a relay runs (a Lobby player's solo run keeps it)
	}
end

-- Spec 4: no aura, no trail, no labels, no lights, no run-style accent.
local STRIP = { "ParticleEmitter", "Trail", "Beam", "BillboardGui", "Light", "Highlight", "Sound", "BaseScript" }
local function strip(d)
	for _, class in STRIP do
		if d:IsA(class) then
			return true
		end
	end
	return false
end

-- The ghost's body: the local visible runner's look, or a fresh rig of the equipped character when none is drawn.
local function buildGhost()
	local source = RunnerVisual.LocalRunner()
	local model
	if source then
		local was = source.Archivable
		source.Archivable = true
		model = source:Clone()
		source.Archivable = was
	end
	if not model then
		local id = player:GetAttribute("EquippedCharacter")
		local ok, built = pcall(RunnerFactory.build, type(id) == "string" and id or nil)
		model = ok and built or nil
	end
	if not model then
		return nil
	end
	for _, tag in CollectionService:GetTags(model) do
		CollectionService:RemoveTag(model, tag)
	end
	local doomed = {}
	for _, d in model:GetDescendants() do
		for _, tag in CollectionService:GetTags(d) do
			CollectionService:RemoveTag(d, tag)
		end
		if strip(d) then
			table.insert(doomed, d)
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.CastShadow = false
			d.LocalTransparencyModifier = 0
			d.Transparency = math.max(d.Transparency, GhostRace.TRANSPARENCY)
		elseif d:IsA("Decal") then
			d.LocalTransparencyModifier = 0
			d.Transparency = math.max(d.Transparency, GhostRace.TRANSPARENCY)
		end
	end
	for _, d in doomed do
		d:Destroy()
	end
	model.Name = "Ghost_" .. player.UserId
	model:SetAttribute("Owner", nil) -- never RunnerVisual.LocalRunner
	model:SetAttribute("IsGhost", true)
	model.PrimaryPart = model:FindFirstChild("Torso") or model.PrimaryPart
	return model
end

local current = nil -- { Model, Path, Profile, ServerStart, Phase }
local priorBest = {} -- track -> BestTime from its last Start (the best before this race)

local function clear()
	if current then
		current.Model:Destroy()
		current = nil
	end
end

local function start(event)
	clear()
	if not GhostRace.ShouldShow(event, state()) then
		return
	end
	local path = laneFor(event.Track)
	if not path then
		return
	end
	local model = buildGhost()
	if not model then
		return
	end
	local profile = GhostRace.Profile(path, event.BestTime)
	local serverStart = type(event.ServerStart) == "number" and event.ServerStart or Workspace:GetServerTimeNow()
	RunnerVisual.Pose(model, NpcRacer.PoseAt(path, profile, Workspace:GetServerTimeNow() - serverStart), 0, 0)
	model.Parent = Workspace -- client-side only: never replicated
	current = { Model = model, Path = path, Profile = profile, ServerStart = serverStart, Phase = 0 }
end

-- NEW BEST toast (spec 6): built once, only its text changes.
local toastGui = Instance.new("ScreenGui")
toastGui.Name = "GhostToast"
toastGui.DisplayOrder = 5 -- under the panels
toastGui.ResetOnSpawn = false
toastGui.Enabled = false
local toast = Instance.new("TextLabel")
toast.Name = "Toast"
toast.AnchorPoint = Vector2.new(0.5, 0)
toast.Position = UDim2.new(0.5, 0, 0, 150) -- under the race bar (proposed)
toast.Size = UDim2.fromOffset(340, 44)
toast.BackgroundTransparency = 1
toast.Font = UiTheme.Font
toast.TextScaled = true
toast.TextColor3 = UiTheme.Palette.Gold
toast.Text = ""
toast.Visible = false
UiTheme.Stroke(toast, 3)
toast.Parent = toastGui
toastGui.Parent = player:WaitForChild("PlayerGui")

local toastToken = 0
function GhostRun.HideToast()
	toastToken += 1
	toast.Visible = false
	toastGui.Enabled = false
end

local function showToast(seconds)
	toastToken += 1
	local token = toastToken
	toast.Text = GhostRace.TOAST_TEXT .. (type(seconds) == "number" and (" " .. RouteMath.FormatTime(seconds)) or "")
	toast.Visible = true
	toastGui.Enabled = true
	if not UiMotion.Reduced() then
		UiMotion.Pop(toast)
	end
	task.delay(GhostRace.TOAST_SECONDS, function()
		if toastToken == token then
			GhostRun.HideToast()
		end
	end)
end

-- Every NpcRace event (Client/NpcRacerView forwards them; UI tests call it with fake ones).
function GhostRun.OnRaceEvent(event)
	if type(event) ~= "table" then
		return
	end
	if event.Type == "Start" then
		if type(event.Track) == "number" then
			priorBest[event.Track] = GhostRace.ValidBest(event.BestTime) and event.BestTime or nil
		end
		start(event)
	elseif event.Type == "Result" then
		if GhostRace.IsNewBest(event, priorBest[event.Track]) then
			showToast(event.PlayerTime)
			UiFeedback.Play("RaceNewBest") -- docs/AUDIO_SPEC.md 4.3
		end
	elseif event.Type == "Reset" or event.Type == "Stop" then
		clear()
	end
end

-- The ghost model now, or nil.
function GhostRun.Current()
	return current and current.Model.Parent and current.Model or nil
end

-- Spec 5: the setting off, a duel or a boss event removes it at once.
player:GetAttributeChangedSignal(GhostRace.SETTING):Connect(function()
	if player:GetAttribute(GhostRace.SETTING) == false then
		clear()
	end
end)
for _, name in { "DuelActive", "BossEvent" } do
	player:GetAttributeChangedSignal(name):Connect(function()
		if player:GetAttribute(name) == true then
			clear()
		end
	end)
end
-- design doc 4.54, 4.57: a relay starting to run removes the ghost at once (not a Lobby: the player may run solo)
player:GetAttributeChangedSignal("RelayState"):Connect(function()
	if player:GetAttribute("RelayState") == "Running" then
		clear()
	end
end)

RunService:BindToRenderStep("GhostRace", Enum.RenderPriority.Last.Value, function(dt)
	if current and current.Model.Parent then
		local t = Workspace:GetServerTimeNow() - current.ServerStart
		local running = t >= 0 and t < current.Profile.TotalTime
		current.Phase = RunnerVisual.Advance(current.Phase, running and current.Profile.Speed or 0, dt)
		RunnerVisual.Pose(
			current.Model,
			NpcRacer.PoseAt(current.Path, current.Profile, t),
			current.Phase,
			running and 1 or 0
		)
	end
end)

return GhostRun
