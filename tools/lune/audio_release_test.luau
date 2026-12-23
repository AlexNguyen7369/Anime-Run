--!nonstrict
-- Offline test, docs/AUDIO_SPEC.md 4.1 (proposed): tap to skip a Secret / Eternal takeover fades the sting over 0.2 s and
-- releases the duck. Client/UiFeedback.Stop of a cue whose row has a Duck calls Shared/SoundGroups.Release once (even
-- when its Sound already ended: the duck can outlast it); a cue with no Duck never releases one. Also the SOUND and
-- EFFECTS rows pass { Off = ... } to the Toggle cue (UiToggleOn / UiToggleOff like TOP-DOWN, TRACK CAMERA and GHOST).
-- UiFeedback is loaded with stub services and modules (no Roblox engine): only its Stop path is exercised.
-- Run from the repo root: `lune run tools/lune/audio_release_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail ~= nil and tostring(detail) or ""))
	end
end

local releases = 0
local soundGroups = {
	UI = "UiSfx",
	WORLD = "WorldSfx",
	Release = function()
		releases += 1
	end,
	Duck = function() end,
	Get = function()
		return {}
	end,
}
local cues = {
	RollSecret = { Sound = "RollSecret", Duck = { To = 0, Hold = 4 } },
	RollEternal = { Sound = "RollEternal", Duck = { To = 0, Hold = 5 } },
	Toggle = { Sound = "UiToggleOn", OffSound = "UiToggleOff" },
}
local stubModule = function(name)
	return {
		Name = name,
		IsA = function()
			return true
		end,
	}
end
local cueModule = stubModule("Core")
local shared = {
	AudioBank = { Assets = {} },
	SoundGroups = soundGroups,
	AudioSettings = {
		RollSoundsRarePlus = function()
			return false
		end,
	},
}
local clientFolder = {
	WaitForChild = function(_, n)
		if n == "UiFeedbackCues" then
			return {
				GetChildren = function()
					return { cueModule }
				end,
			}
		end
		return stubModule(n)
	end,
}
local function serviceStub()
	return setmetatable({}, {
		__index = function()
			return function() end
		end,
	})
end
local services = setmetatable({
	ReplicatedStorage = {
		WaitForChild = function(_, n)
			if n == "Shared" then
				return {
					WaitForChild = function(_, m)
						return shared[m]
					end,
				}
			end
			return nil -- the AudioBank folder never arrives: no preload
		end,
	},
}, {
	__index = function()
		return serviceStub()
	end,
})
local env = setmetatable({
	game = {
		GetService = function(_, n)
			return services[n]
		end,
	},
	script = { Parent = clientFolder },
	Random = {
		new = function()
			return {
				NextInteger = function(_, a)
					return a
				end,
				NextNumber = function()
					return 0
				end,
			}
		end,
	},
	require = function(m)
		if m == cueModule then
			return cues
		end
		if m.Name == "UiFeedbackRules" then
			return {
				Merge = function(list)
					return list[1].Cues, {}
				end,
			}
		end
		return m.Name and setmetatable({}, {
			__index = function()
				return function() end
			end,
		}) or m
	end,
	task = {
		spawn = function() end,
		delay = function() end,
		defer = function() end,
		wait = function() end,
	},
}, { __index = _G })

local rel = "src/client/UiFeedback.luau"
local ok, feedback = pcall(function()
	return luau.load(fs.readFile(ROOT .. "/" .. rel), { debugName = rel, environment = env })()
end)
check("ui_feedback_loads", ok and type(feedback) == "table", not ok and feedback or nil)
if ok and type(feedback) == "table" then
	feedback.Stop("RollSecret", 0.2)
	check("stop_secret_releases_duck", releases == 1, releases)
	feedback.Stop("RollEternal", 0.2)
	check("stop_eternal_releases_duck", releases == 2, releases)
	feedback.Stop("Toggle", 0.2)
	check("stop_without_duck_keeps_duck", releases == 2, releases)
	feedback.Stop("NoSuchCue")
	check("stop_unknown_cue_quiet", releases == 2, releases)
end

-- The SOUND and EFFECTS rows tell the Toggle cue which way they went
local controller = fs.readFile(ROOT .. "/src/client/RollToast/RacerUiController.luau")
local function block(startPattern)
	local at = string.find(controller, startPattern, 1, true)
	return at and string.sub(controller, at, at + 600) or ""
end
local sound = block("settings.SoundToggle.Activated:Connect(function()")
local effects = block("settings.EffectsToggle.Activated:Connect(function()")
check("sound_toggle_passes_off", string.find(sound, 'UiFeedback.Play("Toggle", nil, { Off =', 1, true) ~= nil)
check("effects_toggle_passes_off", string.find(effects, 'UiFeedback.Play("Toggle", nil, { Off =', 1, true) ~= nil)

print(("[AUDIO_RELEASE] pass=%d fail=%d"):format(pass, fail))
process.exit(fail == 0 and 0 or 1)
