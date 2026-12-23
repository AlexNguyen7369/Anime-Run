--!nonstrict
-- Audio settings, client side (design doc 4.58 "Saved sliders", owner 2026-12-23; docs/AUDIO_SPEC.md 2 and 6;
-- docs/HUD_LAYOUT_SPEC.md 4, AUDIO tab proposed; tools/audio/PHASE2_CONTRACT.md Lane A). Studio only.
--   ui_audio_settings (Client/AudioSettingsClient applies what it sets): the rows' state goes through Shared/AudioSettings
--     exactly as a slider drag does (Update without a send, then Send on release), so:
--     - the top SoundGroups exist (Music > MusicDuck, Ambience > AmbienceDuck, UiSfx);
--     - a slider writes its top group (Music = Master * Music, UiSfx = Master * Sfx, Ambience = Master * Ambience) and
--       its row shows "<n> %"; the duck groups stay at 1;
--     - a slider moved while SOUND is off leaves the group silent, and the unmute puts back the new value;
--     - ROLL SOUNDS = Rare+ reaches the server (the AudioSettings attribute echoes it, so it is saved) and
--       RollSoundsRarePlus() follows;
--     - every value is put back as it was (sent, so the save is left unchanged).
--   After conditions:
--     settings_audio_category (the AUDIO tab click): the category is Audio, its six rows show, SETTINGS' rows and the
--       profile are hidden, the footer reads "6 SETTINGS".
--     sound_saved_muted / sound_saved_unmuted (sound_off / sound_on): the server's AudioSettings attribute follows.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioSettings = require(Shared:WaitForChild("AudioSettings"))

local Module = {}

Module.Names = { "ui_audio_settings" }
Module.AUDIO_ROWS = { "SoundRow", "MasterRow", "MusicRow", "SfxRow", "AmbienceRow", "RollSoundsRow" }
Module.SETTINGS_ROWS = { "EffectsRow", "AutoRow", "TrackCameraRow", "GhostRow", "AutoSellRow" }
Module.SERVER_WAIT = 5 -- s for the server's attribute echo

local function near(a, b)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= 0.001
end

function Module.Build(h)
	local check, find, visible, frames = h.check, h.find, h.visible, h.frames
	local player = Players.LocalPlayer
	local scenarios, after = {}, {}

	local function saved()
		return AudioSettings.Decode(player:GetAttribute(AudioSettings.ATTRIBUTE))
	end
	local function waitUntil(fn, seconds)
		local deadline = os.clock() + seconds
		while not fn() and os.clock() < deadline do
			task.wait(0.05)
		end
		return fn()
	end
	local function group(name, parentName)
		local parent = parentName and SoundService:FindFirstChild(parentName) or SoundService
		return parent and parent:FindFirstChild(name)
	end

	function scenarios.ui_audio_settings(res)
		local before = AudioSettings.Get()
		check(res, "audio_settings_loaded", AudioSettings.IsLoaded(), true, AudioSettings.IsLoaded())
		check(
			res,
			"saved_attribute_present",
			player:GetAttribute(AudioSettings.ATTRIBUTE) ~= nil,
			true,
			player:GetAttribute(AudioSettings.ATTRIBUTE) ~= nil
		)
		local music, ui, amb = group("Music"), group("UiSfx"), group("Ambience")
		local musicDuck, ambDuck = group("MusicDuck", "Music"), group("AmbienceDuck", "Ambience")
		check(
			res,
			"top_groups_exist",
			tostring(music ~= nil and ui ~= nil and amb ~= nil),
			"true",
			music ~= nil and ui ~= nil and amb ~= nil
		)
		check(
			res,
			"duck_groups_nested",
			tostring(musicDuck ~= nil and ambDuck ~= nil),
			"true",
			musicDuck ~= nil and ambDuck ~= nil
		)
		if not (music and ui and amb) then
			return res
		end
		local wasMuted = before.Muted
		if wasMuted then
			AudioSettings.Update("Muted", false, false)
			frames(2)
		end

		-- A drag: Update without a send, then Send on release
		AudioSettings.Update("Master", 0.5, false)
		AudioSettings.Update("Music", 0.6, false)
		AudioSettings.Update("Sfx", 0.8, false)
		AudioSettings.Update("Ambience", 0.4, false)
		frames(2)
		check(res, "slider_writes_music_group", music.Volume, 0.3, near(music.Volume, 0.3))
		check(res, "slider_writes_ui_group", ui.Volume, 0.4, near(ui.Volume, 0.4))
		check(res, "slider_writes_ambience_group", amb.Volume, 0.2, near(amb.Volume, 0.2))
		local world = group("WorldSfx")
		check(
			res,
			"slider_writes_world_group",
			world and world.Volume or "missing",
			0.4,
			world ~= nil and near(world.Volume, 0.4)
		)
		check(
			res,
			"slider_leaves_duck_groups",
			("%s %s"):format(tostring(musicDuck and musicDuck.Volume), tostring(ambDuck and ambDuck.Volume)),
			"1 1",
			musicDuck ~= nil and musicDuck.Volume == 1 and ambDuck ~= nil and ambDuck.Volume == 1
		)
		local valueText = find("RacerSettings/Panel/Face/MusicRow/Face/MusicSlider/Value")
		check(
			res,
			"slider_row_shows_percent",
			valueText and valueText.Text or "missing",
			"60 %",
			valueText ~= nil and valueText.Text == "60 %"
		)

		-- Moved while muted: silent now, the new value on unmute
		AudioSettings.Update("Muted", true, false)
		frames(2)
		check(res, "muted_music_silent", music.Volume, 0, music.Volume == 0)
		AudioSettings.Update("Music", 0.8, false)
		frames(2)
		check(res, "slider_while_muted_stays_silent", music.Volume, 0, music.Volume == 0)
		AudioSettings.Update("Muted", false, false)
		frames(2)
		check(res, "slider_while_muted_restored_on_unmute", music.Volume, 0.4, near(music.Volume, 0.4))
		-- Moved to 0 while muted: a 0 on a group held at 0 fires no event; the unmute must still give 0 (rules audit)
		AudioSettings.Update("Muted", true, false)
		AudioSettings.Update("Music", 0, false)
		frames(2)
		AudioSettings.Update("Muted", false, false)
		frames(2)
		check(res, "slider_to_zero_while_muted_stays_zero", music.Volume, 0, music.Volume == 0)

		-- ROLL SOUNDS persists: the server's attribute echoes it
		AudioSettings.Update("RollSounds", "Rare+")
		local echoed = waitUntil(function()
			return saved().RollSounds == "Rare+"
		end, Module.SERVER_WAIT)
		check(res, "roll_sounds_saved_by_server", saved().RollSounds, "Rare+", echoed)
		check(
			res,
			"roll_sounds_rare_plus_client",
			AudioSettings.RollSoundsRarePlus(),
			true,
			AudioSettings.RollSoundsRarePlus()
		)
		local pill = find("RacerSettings/Panel/Face/RollSoundsRow/Face/RollSoundsPill/RarePlus")
		check(
			res,
			"roll_sounds_pill_lit",
			pill and pill:GetAttribute("On"),
			true,
			pill ~= nil and pill:GetAttribute("On") == true
		)

		-- Put everything back, sent, so the save is as it was
		for _, key in { "Master", "Music", "Sfx", "Ambience", "RollSounds", "Muted" } do
			AudioSettings.Update(key, before[key])
		end
		local restored = waitUntil(function()
			local now = saved()
			for key, value in before do
				if now[key] ~= value then
					return false
				end
			end
			return true
		end, Module.SERVER_WAIT)
		check(res, "audio_settings_restored", restored, true, restored)
		return res
	end

	function after.settings_audio_category(res)
		local gui = find("RacerSettings")
		local category = gui and gui:GetAttribute("Category")
		check(res, "audio_category", category, "Audio", category == "Audio")
		for _, name in Module.AUDIO_ROWS do
			local row = find("RacerSettings/Panel/Face/" .. name)
			check(
				res,
				"audio_row_visible_" .. string.lower(name),
				row ~= nil and visible(row),
				true,
				row ~= nil and visible(row)
			)
		end
		for _, name in Module.SETTINGS_ROWS do
			local row = find("RacerSettings/Panel/Face/" .. name)
			check(
				res,
				"settings_row_hidden_" .. string.lower(name),
				row ~= nil and visible(row),
				false,
				row ~= nil and not visible(row)
			)
		end
		local host = find("RacerSettings/Panel/Face/PlayerProfile")
		check(res, "profile_hidden_in_audio", host ~= nil and visible(host), false, host ~= nil and not visible(host))
		local panel = find("RacerSettings/Panel")
		local footer = panel and panel:FindFirstChild("AnimeFooterLine", true)
		local text = footer and footer.Text or "missing"
		check(res, "audio_footer", text, "6 SETTINGS", text == "6 SETTINGS")
	end

	local function savedMuted(want)
		return function(res)
			local ok = waitUntil(function()
				return saved().Muted == want
			end, Module.SERVER_WAIT)
			check(res, want and "sound_saved_muted" or "sound_saved_unmuted", saved().Muted, want, ok)
		end
	end
	after.sound_saved_muted = savedMuted(true)
	after.sound_saved_unmuted = savedMuted(false)

	return { Scenarios = scenarios, After = after, Names = Module.Names }
end

return Module
