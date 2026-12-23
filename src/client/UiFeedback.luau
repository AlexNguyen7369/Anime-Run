--!nonstrict
-- One table of moments: cue name to sound and motion (design doc 4.33 / 4.58, docs/AUDIO_SPEC.md section 3,
-- docs/UI_FEEDBACK_SPEC.md section 2). The rows live in the UiFeedbackCues folder (Core here, World by Lane C), each Sound
-- is a key of the one audio bank (Shared/AudioBank, the Sounds copied to ReplicatedStorage.AudioBank at start), and the
-- playback rules (variants, jitter, voices, cooldown, tiers, ROLL SOUNDS) are Client/UiFeedbackRules. Display only.
-- Each play clones the key's bank Sound into its SoundGroup (UiSfx, or WorldSfx for PlayAt), Volume and SoundGroup set
-- before it is parented: the SOUND toggle (Client/SoundMute) silences it through the group, and nothing writes a played
-- Sound's Volume (Stop's fade tweens a per-Sound group nested in its own).
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioBank = require(Shared:WaitForChild("AudioBank"))
local SoundGroups = require(Shared:WaitForChild("SoundGroups"))
local AudioSettings = require(Shared:WaitForChild("AudioSettings"))
local UiMotion = require(script.Parent:WaitForChild("UiMotion"))
local Rules = require(script.Parent:WaitForChild("UiFeedbackRules"))

local UiFeedback = {}

UiFeedback.UI_GROUP = SoundGroups.UI
UiFeedback.WORLD_GROUP = SoundGroups.WORLD
UiFeedback.ROLLOFF = { Min = 10, Max = 60 } -- studs, PlayAt (AUDIO_SPEC 4.5, placeholder)

-- The merged rows of every ModuleScript in UiFeedbackCues (UiFeedbackRules.Merge: Core first, a later module replaces).
local modules = {}
for _, m in script.Parent:WaitForChild("UiFeedbackCues"):GetChildren() do
	if m:IsA("ModuleScript") then
		table.insert(modules, { Name = m.Name, Cues = require(m) })
	end
end
UiFeedback.Cues, UiFeedback.Replaced = Rules.Merge(modules)

local templates = {} -- bank key -> its Sound in ReplicatedStorage.AudioBank, once the folder has arrived
local state = {} -- cue -> { Last, LastAt }
local live = {} -- cue -> its playing Sounds, oldest first
local lastCueAt = -math.huge -- os.clock() of the last cue that asked for a sound (UiPress skips the same press)
local warned = {}
local random = Random.new()
local ctx = {
	Bank = AudioBank.Assets,
	Rand = function(n)
		return random:NextInteger(1, n)
	end,
	Uniform = function()
		return random:NextNumber()
	end,
}

local function warnOnce(message)
	if not warned[message] then
		warned[message] = true
		warn("[UiFeedback] " .. message)
	end
end

-- SoundService.<name> through SoundGroups.Get (PHASE2_CONTRACT: the sliders reach only groups it makes)
local function topGroup(name)
	return SoundGroups.Get(name)
end

-- A cue's own group under UiSfx (row.Group): its volume is the call site's to set (UiFeedback.SetGroupVolume).
-- Nested in UiSfx through SoundGroups.Get(name, UiSfx), so the slider and mute reach it.
local function cueGroup(name)
	return SoundGroups.Get(name, UiFeedback.UI_GROUP)
end

task.spawn(function()
	local folder = ReplicatedStorage:WaitForChild("AudioBank", 30)
	if not folder then
		warnOnce("ReplicatedStorage.AudioBank is missing: cues stay silent")
		return
	end
	local preload = {}
	for _, row in UiFeedback.Cues do
		local keys = table.clone(Rules.Keys(row))
		if row.OffSound then
			table.insert(keys, row.OffSound)
		end
		if row.Tiers and row.Sound then
			for tier = 1, row.Tiers do
				table.insert(keys, row.Sound .. "_" .. tier)
			end
		end
		for _, key in keys do
			if not templates[key] and AudioBank.HasSound(key) then
				local sound = folder:WaitForChild(key, 5)
				if sound and sound:IsA("Sound") then
					templates[key] = sound
					if sound.SoundId ~= "" then
						table.insert(preload, sound)
					end
				else
					warnOnce("no Sound for bank key " .. key)
				end
			end
		end
	end
	ContentProvider:PreloadAsync(preload)
end)

-- design doc 4.58 "Hybrid": an in-house sting with a licensed (Lane L) row whose Fallback is it plays the licensed track
-- when that has loaded. Lane L rows have no Sound in the bank folder, so their templates are made here (never parented).
local licensed = {}
for key, row in AudioBank.Assets do
	if row.Lane == "L" and row.Fallback and row.Family == "sting" and type(row.Id) == "string" and row.Id ~= "" then
		local sound = Instance.new("Sound")
		sound.Name = key
		sound.SoundId = row.Id
		sound.Volume = row.Volume or 1
		licensed[row.Fallback] = sound
	end
end
task.spawn(function()
	local list = {}
	for _, sound in licensed do
		table.insert(list, sound)
	end
	ContentProvider:PreloadAsync(list)
end)

local function prune(cue)
	local list = live[cue]
	if not list then
		return {}
	end
	for i = #list, 1, -1 do
		local sound = list[i]
		if not sound.Parent or (not sound.IsPlaying and not sound.Looped) then
			table.remove(list, i)
			if sound.Parent then
				sound:Destroy()
			end
		end
	end
	return list
end

local function duck(plan)
	if plan.Duck then
		SoundGroups.Duck(plan.Duck.To or 0, plan.Duck.Hold or 1)
	end
end

-- Plays `cue`'s sound under `parent` (nil: its group, 2D). Returns the Sound, or nil when nothing plays.
local function playSound(cue, row, opts, parent)
	if row.Sound or row.Variants then
		lastCueAt = os.clock()
	end
	state[cue] = state[cue] or {}
	ctx.Now = os.clock()
	ctx.RarePlus = AudioSettings.RollSoundsRarePlus()
	local plan = Rules.Plan(row, opts, state[cue], ctx)
	local template = plan and templates[plan.Key]
	local alt = plan and licensed[plan.Key]
	if alt and alt.IsLoaded then
		template = alt
	end
	if not (template and template.SoundId ~= "") then
		return nil
	end
	local list = prune(cue)
	for _ = 1, Rules.Excess(list, plan.Voices) do
		local oldest = table.remove(list, 1)
		oldest:Destroy()
	end
	local group = parent and topGroup(UiFeedback.WORLD_GROUP)
		or (plan.Group and cueGroup(plan.Group))
		or topGroup(UiFeedback.UI_GROUP)
	local sound = template:Clone()
	sound.Name = cue
	sound.Volume = plan.Volume
	sound.PlaybackSpeed = plan.Pitch
	sound.Looped = plan.Looped
	if parent then
		sound.RollOffMinDistance = UiFeedback.ROLLOFF.Min
		sound.RollOffMaxDistance = UiFeedback.ROLLOFF.Max
	end
	-- The group before the parent: a Sound made while muted is silent at once (sound_group_check)
	sound.SoundGroup = group
	sound.Parent = parent or group
	if not plan.Looped then
		sound.Ended:Once(function()
			sound:Destroy()
		end)
	end
	sound:Play()
	table.insert(list, sound)
	live[cue] = list
	duck(plan)
	return sound
end

-- opts (all optional): Origin (gui or Vector2 for Burst and Fly, default gui), Target (Fly's gui; none: no coins), Count,
-- OnLanded (Fly), Color (shards, coins, flash), Pitch, Sound (see OptIn), Bar and Goal (Fill's bar and its goal Size),
-- NoBurst (the Burst is skipped), NoShake (Impact without its Shake), Tier (a tiered row's <Sound>_<Tier>), Off (a toggle
-- turned off). Never yields. Returns the Sound that plays, or nil. The cooldown covers the sound only: dropping motion
-- would drop a gui's Pop and a Fly's OnLanded.
function UiFeedback.Play(cue, gui, opts)
	local row = UiFeedback.Cues[cue]
	if not row then
		warnOnce("unknown cue " .. tostring(cue))
		return
	end
	opts = opts or {}
	-- A disabled button does not move (design doc 4.20): its Denied is sound only.
	if cue == "Denied" and gui and gui:IsA("GuiButton") and not gui.Active then
		gui = nil
	end
	local sound = playSound(cue, row, opts)
	for _, preset in row.Motion or {} do
		if preset == "Fly" then
			UiMotion.Fly(opts.Origin or gui, opts.Target, opts.Count or 8, opts.Color, opts.OnLanded)
		elseif preset == "Fill" then
			if opts.Bar and opts.Goal then
				UiMotion.Fill(opts.Bar, opts.Goal)
			end
		elseif preset == "Burst" then
			-- Never over a running roll (docs/UI_FEEDBACK_SPEC.md section 3).
			if (opts.Origin or gui) and not opts.NoBurst and UiFeedback.RollPhase() == "Idle" then
				UiMotion.Burst(opts.Origin or gui, opts)
			end
		elseif gui then
			if preset == "Impact" then
				UiMotion.Impact(gui, opts)
			else
				UiMotion[preset](gui)
			end
		end
	end
	return sound
end

-- A world sound (3D, WorldSfx) at `parent` (a BasePart or an Attachment): AUDIO_SPEC 4.5. Sound only. Returns the Sound.
function UiFeedback.PlayAt(cue, parent, opts)
	local row = UiFeedback.Cues[cue]
	if not row then
		warnOnce("unknown cue " .. tostring(cue))
		return nil
	end
	if not (typeof(parent) == "Instance" and (parent:IsA("BasePart") or parent:IsA("Attachment"))) then
		warnOnce("PlayAt " .. tostring(cue) .. ": no part or attachment")
		return nil
	end
	return playSound(cue, row, opts or {}, parent)
end

-- Stops a Sound this module played, or every playing Sound of a cue name, fading over `fade` s (0: at once).
function UiFeedback.Stop(target, fade)
	-- A cue with a Duck (the Secret / Eternal stings) also ends its duck now, even if its Sound already ended: the
	-- duck's hold can outlast it (AUDIO_SPEC 4.1, tap to skip).
	local row = type(target) == "string" and UiFeedback.Cues[target]
	if row and row.Duck then
		SoundGroups.Release()
	end
	local list = type(target) == "string" and prune(target) or { target }
	for _, sound in table.clone(list) do
		if typeof(sound) == "Instance" and sound.Parent then
			if fade and fade > 0 and sound.SoundGroup then
				-- AUDIO_SPEC 2: never write Sound.Volume. The fade moves the Sound into its own group (nested in the
				-- one it had, so the mute and sliders still reach it) and tweens that group's Volume.
				local fader = Instance.new("SoundGroup")
				fader.Name = sound.Name .. "Fade"
				fader.Volume = 1
				fader.Parent = sound.SoundGroup
				sound.SoundGroup = fader
				local tween = TweenService:Create(fader, TweenInfo.new(fade), { Volume = 0 })
				tween.Completed:Once(function()
					sound:Destroy()
					fader:Destroy()
				end)
				tween:Play()
			else
				sound:Destroy()
			end
		end
	end
end

-- The playing Sounds of `cue`, oldest first (tests and loops).
function UiFeedback.Live(cue)
	return table.clone(prune(cue))
end

-- The Volume of a cue's own group (a row's Group, under UiSfx), e.g. the run wind following speed. Never a top group.
function UiFeedback.SetGroupVolume(name, volume)
	cueGroup(name).Volume = math.clamp(volume, 0, 1)
end

-- The button press tick (AUDIO_SPEC 3): UiPress, skipped when the same press also plays a cue. It waits for the frame's
-- other press handlers (deferred), then plays only if none of them asked for a sound since the press.
function UiFeedback.Press()
	local pressedAt = os.clock()
	task.defer(function()
		if lastCueAt < pressedAt then
			UiFeedback.Play("UiPress")
		end
	end)
end

-- The HUD's Money number, the far end of a Fly; nil before the HUD exists.
function UiFeedback.MoneyCounter()
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local hud = playerGui and playerGui:FindFirstChild("RacerHud")
	local money = hud and hud:FindFirstChild("Money")
	return money and money:FindFirstChild("MoneyValue")
end

-- The roll card's Phase: anything but "Idle" means a roll is running.
function UiFeedback.RollPhase()
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local rollGui = playerGui and playerGui:FindFirstChild("RollToast")
	local toast = rollGui and rollGui:FindFirstChild("Toast")
	return toast and toast:GetAttribute("Phase") or "Idle"
end

-- Denied, sound only, for a press on a disabled button (Active = false fires no Activated, and it does not move, design
-- doc 4.20). A drag (a scroll or a pan starting on the button) is no press. denies(), optional, can rule a press out.
function UiFeedback.DeniedPress(button, denies)
	local down
	button.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			down = input.Position
		end
	end)
	button.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			local pressed = down and (input.Position - down).Magnitude < 12
			down = nil
			if pressed and not button.Active and (not denies or denies()) then
				UiFeedback.Play("Denied")
			end
		end
	end)
end

return UiFeedback
