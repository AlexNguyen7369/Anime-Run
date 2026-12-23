--!nonstrict
-- The game's shared SoundGroups (design doc 4.33: the Settings SOUND toggle silences every sound; lead 2026-11-30,
-- audit PERF-08: the mute has no whole-game or whole-Workspace DescendantAdded hook). Client/SoundMute silences a Sound
-- through the top SoundGroup of its chain, so a Sound that carries a group needs no hook to go silent, wherever it is
-- made or streams in. Every Sound our world content puts in Workspace therefore carries a group:
--   WorldSfx  made by the server (it replicates), for Sounds in loaded models and place content (Adopt below);
--   Ambience  made by Client/BiomeEnvironment (loops and one-shots); UiSfx made by Client/UiFeedback (cue sounds);
--   SoundMute made by Client/SoundMute, Volume 0, for the ungrouped Sounds it routes while muted.
-- Audio rehaul (design doc 4.58, docs/AUDIO_SPEC.md 2; tools/audio/PHASE2_CONTRACT.md): the client's top groups Music
-- (child MusicDuck), UiSfx, WorldSfx and Ambience (child AmbienceDuck). Every client module gets them through Get, never
-- Instance.new. The settings sliders write only the top groups (Apply); stings duck only the Duck children (Duck), so
-- the two never fight, and Client/SoundMute (which zeroes top groups) records a slider write made while muted.
local SoundService = game:GetService("SoundService")

local SoundGroups = {}

SoundGroups.WORLD = "WorldSfx"
SoundGroups.MUTE = "SoundMute"
SoundGroups.MUSIC = "Music"
SoundGroups.MUSIC_DUCK = "MusicDuck"
SoundGroups.AMBIENCE = "Ambience"
SoundGroups.AMBIENCE_DUCK = "AmbienceDuck"
SoundGroups.UI = "UiSfx"

-- Child group -> its parent group's name (AUDIO_SPEC 2).
local PARENT = { [SoundGroups.MUSIC_DUCK] = SoundGroups.MUSIC, [SoundGroups.AMBIENCE_DUCK] = SoundGroups.AMBIENCE }
SoundGroups.DUCK_DOWN = 0.08 -- s, the duck's fall (placeholder)
SoundGroups.DUCK_UP = 0.6 -- s, its return (placeholder)
SoundGroups.AMBIENCE_DUCK_FLOOR = 0.5 -- ambience never ducks under this (contract)

-- Server: SoundService.WorldSfx (Volume 1), made on first use.
function SoundGroups.World()
	local group = SoundService:FindFirstChild(SoundGroups.WORLD)
	if not (group and group:IsA("SoundGroup")) then
		group = Instance.new("SoundGroup")
		group.Name = SoundGroups.WORLD
		group.Volume = 1
		group.Parent = SoundService
	end
	return group
end

-- Server, once per loaded model (before it is parented or cloned): every Sound in root with no SoundGroup joins
-- WorldSfx. A Sound that already has a group keeps it. Returns how many joined.
function SoundGroups.Adopt(root)
	local count = 0
	local function take(object)
		if object:IsA("Sound") and object.SoundGroup == nil then
			object.SoundGroup = SoundGroups.World()
			count += 1
		end
	end
	take(root)
	for _, object in root:GetDescendants() do
		take(object)
	end
	return count
end

-- Client --------------------------------------------------------------------------------------------------------------

local applied = {} -- top group name -> the Volume Apply last gave it (a group made later starts there)

-- The named group: found, or made (Volume 1, or Apply's value for a top group). MusicDuck lives in Music and
-- AmbienceDuck in Ambience. WorldSfx is the server's (it replicates): the client never makes it, so this waits for it.
-- parentName (optional): a named child group in that group (e.g. Get("RaceRun", SoundGroups.UI)), made at Volume 1, so
-- the parent's slider and the mute still reach it. Its Volume is the caller's; Apply never writes it.
function SoundGroups.Get(name, parentName)
	local parent = SoundService
	if parentName then
		parent = SoundGroups.Get(parentName)
	elseif PARENT[name] then
		parent = SoundGroups.Get(PARENT[name])
	end
	if name == SoundGroups.WORLD then
		return parent:WaitForChild(name)
	end
	local group = parent:FindFirstChild(name)
	if not (group and group:IsA("SoundGroup")) then
		group = Instance.new("SoundGroup")
		group.Name = name
		group.Volume = parent == SoundService and applied[name] or 1
		group.Parent = parent
	end
	return group
end

-- The parent for the MusicA / MusicB crossfade groups (Client/Music).
function SoundGroups.MusicBus()
	return SoundGroups.Get(SoundGroups.MUSIC_DUCK)
end

-- The parent for the AmbienceA / AmbienceB crossfade groups (Client/BiomeEnvironment).
function SoundGroups.AmbienceBus()
	return SoundGroups.Get(SoundGroups.AMBIENCE_DUCK)
end

-- Test seam: how a duck moves a group's Volume (default a TweenService tween).
function SoundGroups.Tween(group, volume, seconds)
	local TweenService = game:GetService("TweenService")
	TweenService:Create(group, TweenInfo.new(seconds, Enum.EasingStyle.Sine), { Volume = volume }):Play()
end

local duck = { Active = false, To = 1, Ends = 0, Serial = 0 }

local function duckTo(volume, seconds)
	SoundGroups.Tween(SoundGroups.MusicBus(), volume, seconds)
	SoundGroups.Tween(SoundGroups.AmbienceBus(), math.max(volume, SoundGroups.AMBIENCE_DUCK_FLOOR), seconds)
end

-- A sting's duck (AUDIO_SPEC 2): MusicDuck (and AmbienceDuck, never under AMBIENCE_DUCK_FLOOR) fall to `to` over
-- DUCK_DOWN, hold `hold` seconds, then rise to 1 over DUCK_UP. Overlapping ducks keep the lowest target and the latest end.
function SoundGroups.Duck(to, hold)
	to = type(to) == "number" and to == to and math.clamp(to, 0, 1) or 1
	hold = type(hold) == "number" and hold == hold and math.clamp(hold, 0, 60) or 0
	local now = os.clock()
	local ends = now + SoundGroups.DUCK_DOWN + hold
	if duck.Active then
		to = math.min(to, duck.To)
		ends = math.max(ends, duck.Ends)
	end
	local lower = not duck.Active or to < duck.To
	duck.Active, duck.To, duck.Ends = true, to, ends
	duck.Serial += 1
	local serial = duck.Serial
	if lower then
		duckTo(to, SoundGroups.DUCK_DOWN)
	end
	local function release()
		if duck.Serial ~= serial then
			return -- a later duck owns the release
		end
		local left = duck.Ends - os.clock()
		if left > 0 then
			task.delay(left, release)
			return
		end
		duck.Active, duck.To = false, 1
		duckTo(1, SoundGroups.DUCK_UP)
	end
	task.delay(ends - now, release)
end

SoundGroups.RELEASE = 0.2 -- s, Release's return to 1 (AUDIO_SPEC 4.1, proposed)

-- Ends any duck now (AUDIO_SPEC 4.1: tap to skip a Secret / Eternal sting): MusicDuck and AmbienceDuck go back to 1
-- over RELEASE. The released duck's own timer does nothing after this; a later Duck works as usual.
function SoundGroups.Release()
	duck.Serial += 1 -- the pending release belongs to the ended duck
	duck.Active, duck.To, duck.Ends = false, 1, 0
	duckTo(1, SoundGroups.RELEASE)
end

-- Whether a duck is holding (tests, Client/Music).
function SoundGroups.Ducking()
	return duck.Active, duck.To
end

-- The settings sliders (AUDIO_SPEC 2): Music = Master * Music, UiSfx = WorldSfx = Master * Sfx,
-- Ambience = Master * Ambience. settings is an AudioSettings table (already cleaned). Writes top groups only.
function SoundGroups.Apply(settings)
	local master = settings.Master or 1
	local values = {
		[SoundGroups.MUSIC] = master * (settings.Music or 1),
		[SoundGroups.UI] = master * (settings.Sfx or 1),
		[SoundGroups.WORLD] = master * (settings.Sfx or 1),
		[SoundGroups.AMBIENCE] = master * (settings.Ambience or 1),
	}
	for name, volume in values do
		applied[name] = volume
		if name == SoundGroups.WORLD then
			local world = SoundService:FindFirstChild(name)
			if world then
				world.Volume = volume
			else
				task.spawn(function() -- the server's group replicates later: it takes the newest value when it comes
					local group = SoundService:WaitForChild(name, 60)
					if group then
						group.Volume = applied[name]
					end
				end)
			end
		else
			SoundGroups.Get(name).Volume = volume
		end
	end
	return values
end

return SoundGroups
