--!nonstrict
-- BRIEF: design doc 4.58 "Saved sliders" (owner 2026-12-23), docs/AUDIO_SPEC.md 2 and 6, docs/SAVE_SPEC.md VERSION 22,
-- tools/audio/PHASE2_CONTRACT.md (Lane A).
--   audio_settings: Shared/AudioSettings cleaning (clamp 0-1, 5 % steps, Muted boolean, RollSounds "All" / "Rare+");
--     PlayerData VERSION 22 saves AudioSettings (version 21 loads the defaults; round trip; junk cleaned on load; a top
--     level key, shared across worlds); Server/AudioSettingsService: the AudioSettings attribute on load, Set (loaded
--     players only, known keys, cleaned values, at most RATE_PER_SECOND calls a second), the SetAudioSettings remote;
--     the client send queue (one FireServer per key, spaced, latest value).
--   audio_sound_groups: Shared/SoundGroups client helpers: Get (Music > MusicDuck, Ambience > AmbienceDuck, made once),
--     MusicBus / AmbienceBus, Apply (Music = Master * Music, UiSfx = WorldSfx = Master * Sfx, Ambience = Master *
--     Ambience; duck groups untouched), Duck (falls to its target, ambience never under 0.5, overlapping ducks keep the
--     lowest target and the latest end, then back to 1).
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.audio_settings Scenarios.audio_sound_groups
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Server = script.Parent.Parent
local Tests = {}

local UID = -75800 -- fake players' UserIds count down from here
local VERSION = 22 -- PlayerData: 22 adds AudioSettings (design doc 4.58, owner 2026-12-23)

local function near(a, b)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= 1e-6
end

function Tests.audio_settings()
	local r, flag = H.report("audio_settings")
	local config = H.module(Shared, "AudioSettings")
	local service = H.module(Server, "AudioSettingsService")
	local api = config ~= nil
		and service ~= nil
		and type(config.Sanitize) == "function"
		and type(config.CleanField) == "function"
		and type(config.Get) == "function"
		and type(config.RollSoundsRarePlus) == "function"
		and type(config.Changed) == "table"
		and type(service.Apply) == "function"
		and type(service.Snapshot) == "function"
		and type(service.Set) == "function"
	flag("audio_settings_api_exists", api == true)
	if not api then
		return r
	end
	local cleanup = {}
	local ok, err = xpcall(function()
		-- Defaults (DD 4.58, placeholder) and the cleaning rule (SAVE_SPEC v22)
		local d = config.Sanitize(nil)
		flag(
			"defaults",
			d.Master == 1
				and d.Music == 0.7
				and d.Sfx == 1
				and d.Ambience == 1
				and d.Muted == false
				and d.RollSounds == "All",
			H.same(d, { Master = 1, Music = 0.7, Sfx = 1, Ambience = 1, Muted = false, RollSounds = "All" }) and "same"
				or "differs"
		)
		local s = config.Sanitize({
			Master = 1.7,
			Music = 0.333,
			Sfx = -2,
			Ambience = 0 / 0,
			Muted = "yes",
			RollSounds = "Epic+",
			Extra = 5,
		})
		flag("clamp_high", s.Master == 1, s.Master, 1)
		flag("round_to_step", near(s.Music, 0.35), s.Music, 0.35)
		flag("clamp_low", s.Sfx == 0, s.Sfx, 0)
		flag("nan_default", s.Ambience == 1, s.Ambience, 1)
		flag("muted_boolean_only", s.Muted == false, tostring(s.Muted), "false")
		flag("roll_sounds_enum_only", s.RollSounds == "All", s.RollSounds, "All")
		flag("unknown_field_dropped", s.Extra == nil)
		flag("rare_plus_kept", config.Sanitize({ RollSounds = "Rare+" }).RollSounds == "Rare+")
		flag("step_values", near(config.CleanVolume(0.024), 0) and near(config.CleanVolume(0.026), 0.05))
		flag("five_percent_steps", near(config.CleanVolume(0.55), 0.55) and near(config.CleanVolume(0.574), 0.55))
		flag("not_a_number_refused", config.CleanField("Music", "0.5") == nil and config.CleanField("Nope", 1) == nil)

		-- Save: VERSION 22; version 21 loads the defaults; round trip; junk cleaned on load; top level
		local clone = Server.PlayerData:Clone()
		clone.Name, clone.Parent = "ServerTestAudioSettingsData", Server
		table.insert(cleanup, clone)
		local saveData = require(clone)
		local store = H.store()
		saveData.SetStore(store)
		local nextId = UID
		local function join(saved)
			nextId -= 1
			store.data[saveData.KeyFor(nextId)] = saved
			local pl = H.player(cleanup, nextId)
			saveData.Load(pl, nextId)
			return pl, nextId
		end
		local old, oldId = join({ Version = 21, Money = 5 })
		flag("load_ok", old:GetAttribute("DataLoaded") == true)
		local shown = config.Decode(old:GetAttribute(config.ATTRIBUTE))
		flag("migration_21_defaults_attribute", H.same(shown, config.Sanitize(nil)), old:GetAttribute(config.ATTRIBUTE))
		saveData.Save(old, oldId)
		local oldRecord = store.data[saveData.KeyFor(oldId)] or {}
		flag("save_version_22", oldRecord.Version == VERSION, oldRecord.Version, VERSION)
		flag(
			"migration_21_writes_defaults",
			H.same(oldRecord.AudioSettings, config.Sanitize(nil)),
			type(oldRecord.AudioSettings) == "table" and "table" or tostring(oldRecord.AudioSettings)
		)

		local mine = { Master = 0.8, Music = 0.25, Sfx = 0.6, Ambience = 0, Muted = true, RollSounds = "Rare+" }
		local cur, curId = join({ Version = VERSION, AudioSettings = mine })
		flag("load_saved_attribute", H.same(config.Decode(cur:GetAttribute(config.ATTRIBUTE)), mine))
		saveData.Save(cur, curId)
		local record = store.data[saveData.KeyFor(curId)] or {}
		flag("save_round_trip", H.same(record.AudioSettings, mine))

		local junk =
			join({ Version = VERSION, AudioSettings = { Master = 9, Music = "loud", Muted = 1, RollSounds = 3 } })
		local cleaned = config.Decode(junk:GetAttribute(config.ATTRIBUTE))
		flag(
			"junk_cleaned_on_load",
			cleaned.Master == 1 and cleaned.Music == 0.7 and cleaned.Muted == false and cleaned.RollSounds == "All",
			junk:GetAttribute(config.ATTRIBUTE)
		)
		local notTable = join({ Version = VERSION, AudioSettings = "x" })
		flag(
			"not_a_table_defaults",
			H.same(config.Decode(notTable:GetAttribute(config.ATTRIBUTE)), config.Sanitize(nil))
		)

		local perWorld = {}
		for _, key in require(Shared.WorldConfig).PROGRESS_KEYS do
			perWorld[key] = true
		end
		flag("shared_across_worlds", not perWorld.AudioSettings)
		local folded = require(Shared.WorldSave).Fold({ AudioSettings = mine, Version = VERSION }, {}, 2)
		flag(
			"world2_fold_keeps_top_level",
			type(folded) == "table" and H.same(folded.AudioSettings, mine) and folded.Worlds.W2.AudioSettings == nil
		)

		-- AudioSettingsService.Set: the remote's rule
		local R = service.Reasons
		local loading = H.player(cleanup, nextId - 1)
		nextId -= 1
		local refusedOk, refusedWhy = service.Set(loading, "Music", 0.5)
		flag("not_loaded_refused", refusedOk == false and refusedWhy == R.NotLoaded, tostring(refusedWhy))

		local p = join({ Version = VERSION })
		local okSet, value = service.Set(p, "Music", 0.42)
		flag("set_music_rounded", okSet == true and near(value, 0.4), tostring(value), 0.4)
		flag("set_publishes_attribute", near(config.Decode(p:GetAttribute(config.ATTRIBUTE)).Music, 0.4))
		flag("set_snapshot", near(service.Snapshot(p).Music, 0.4))
		task.wait(1.05)
		local badKey = table.pack(service.Set(p, "Volume", 1))
		flag("unknown_key_refused", badKey[1] == false and badKey[2] == R.BadKey, tostring(badKey[2]))
		local badValue = table.pack(service.Set(p, "RollSounds", "Epic+"))
		flag("bad_value_refused", badValue[1] == false and badValue[2] == R.BadValue, tostring(badValue[2]))
		local nan = table.pack(service.Set(p, "Master", 0 / 0))
		flag("nan_refused", nan[1] == false, tostring(nan[2]))
		flag("refused_changes_nothing", service.Snapshot(p).Master == 1 and service.Snapshot(p).RollSounds == "All")
		task.wait(1.05)
		local results = {}
		for i = 1, 6 do
			results[i] = (service.Set(p, "Sfx", i / 10))
		end
		flag(
			"rate_limit_four_a_second",
			results[1] and results[4] and not results[5] and not results[6],
			table.concat({ tostring(results[4]), tostring(results[5]) }, " "),
			"true false"
		)
		flag("rate_limited_value_kept", near(service.Snapshot(p).Sfx, 0.4), service.Snapshot(p).Sfx, 0.4)
		task.wait(1.05)
		flag("rate_limit_window_passes", (service.Set(p, "Muted", true)) == true)
		flag("muted_saved", service.Snapshot(p).Muted == true)
		-- 2026-12-23 Studio: CleanField turned false into nil (`x and x or nil`), so an unmute was never applied or saved
		flag(
			"clean_field_keeps_false",
			config.CleanField("Muted", false) == false,
			tostring(config.CleanField("Muted", false))
		)
		task.wait(1.05)
		flag("unmute_saved", (service.Set(p, "Muted", false)) == true and service.Snapshot(p).Muted == false)
		flag(
			"rare_plus_set",
			(service.Set(p, "RollSounds", "Rare+")) == true and service.Snapshot(p).RollSounds == "Rare+"
		)

		-- The remote exists once started, as a RemoteEvent
		local started = pcall(service.Start)
		local remotes = ReplicatedStorage:FindFirstChild("Remotes")
		local remote = remotes and remotes:FindFirstChild(config.REMOTE)
		flag("remote_started", started and remote ~= nil and remote:IsA("RemoteEvent"))

		-- Client send queue: one call per key, the latest value, never more than RATE_PER_SECOND a second
		local sent = {}
		H.patch(config, "Fire", function(key, v)
			table.insert(sent, { key, v, os.clock() })
		end)
		task.wait(0.3)
		config.Update("Music", 0.55)
		flag("first_send_at_once", #sent == 1 and sent[1][1] == "Music" and near(sent[1][2], 0.55), #sent, 1)
		config.Update("Master", 0.5, false) -- a drag: not sent
		config.Update("Master", 0.6)
		config.Update("Master", 0.65)
		config.Update("Sfx", 0.3)
		task.wait(1)
		local masters, gapOk = 0, true
		for i, row in sent do
			masters += row[1] == "Master" and 1 or 0
			if i > 1 and row[3] - sent[i - 1][3] < config.SEND_GAP - 0.02 then
				gapOk = false
			end
		end
		flag("queued_key_sent_once_latest", masters == 1 and near(sent[2] and sent[2][2], 0.65), masters, 1)
		flag("sends_spaced", gapOk and #sent == 3, #sent, 3)
		flag("client_cache_follows", near(config.Get().Master, 0.65) and near(config.Get().Sfx, 0.3))
		config.Update("RollSounds", "Rare+", false)
		flag("roll_sounds_rare_plus", config.RollSoundsRarePlus() == true)
		config.Update("RollSounds", "All", false)
		flag("roll_sounds_all", config.RollSoundsRarePlus() == false)
		local fired
		local connection = config.Changed:Connect(function(settings)
			fired = settings
		end)
		config.Update("Ambience", 0.2, false)
		task.wait()
		connection:Disconnect()
		flag("changed_fires", type(fired) == "table" and near(fired.Ambience, 0.2))
		config.SetLoaded(nil) -- back to the defaults for the next scenario
	end, debug.traceback)
	flag("audio_settings_ran", ok, ok and 1 or tostring(err), 1)
	H.restoreAll()
	for _, item in cleanup do
		pcall(function()
			item:Destroy()
		end)
	end
	return r
end

function Tests.audio_sound_groups()
	local r, flag = H.report("audio_sound_groups")
	local groups = H.module(Shared, "SoundGroups")
	local api = groups ~= nil
		and type(groups.Get) == "function"
		and type(groups.MusicBus) == "function"
		and type(groups.AmbienceBus) == "function"
		and type(groups.Duck) == "function"
		and type(groups.Apply) == "function"
	flag("sound_groups_api_exists", api == true)
	if not api then
		return r
	end
	local made = {}
	local ok, err = xpcall(function()
		flag(
			"names",
			groups.MUSIC == "Music"
				and groups.MUSIC_DUCK == "MusicDuck"
				and groups.AMBIENCE == "Ambience"
				and groups.AMBIENCE_DUCK == "AmbienceDuck"
				and groups.UI == "UiSfx"
		)
		local hadWorld = SoundService:FindFirstChild(groups.WORLD) ~= nil
		local world = groups.World() -- the server's group (the client waits for it to replicate)
		local music = groups.Get(groups.MUSIC)
		local bus = groups.MusicBus()
		local amb = groups.Get(groups.AMBIENCE)
		local ambBus = groups.AmbienceBus()
		local ui = groups.Get(groups.UI)
		for _, g in { music, amb, ui } do
			table.insert(made, g)
		end
		if not hadWorld then
			table.insert(made, world)
		end
		flag("music_top", music.Parent == SoundService and music:IsA("SoundGroup"))
		flag("music_duck_in_music", bus.Name == "MusicDuck" and bus.Parent == music)
		flag("ambience_duck_in_ambience", ambBus.Name == "AmbienceDuck" and ambBus.Parent == amb)
		flag("ui_top", ui.Parent == SoundService and ui.Name == "UiSfx")
		flag(
			"made_once",
			groups.Get(groups.MUSIC) == music and groups.MusicBus() == bus and #SoundService:GetChildren() > 0
		)
		local count = 0
		for _, child in SoundService:GetChildren() do
			count += child.Name == "Music" and 1 or 0
		end
		flag("one_music_group", count == 1, count, 1)
		flag("duck_starts_full", bus.Volume == 1 and ambBus.Volume == 1)

		-- Apply: top groups only
		local values = groups.Apply({ Master = 0.5, Music = 0.7, Sfx = 0.8, Ambience = 0.4 })
		flag("apply_music", near(music.Volume, 0.35), music.Volume, 0.35)
		flag("apply_ui", near(ui.Volume, 0.4), ui.Volume, 0.4)
		flag("apply_world", near(world.Volume, 0.4), world.Volume, 0.4)
		flag("apply_ambience", near(amb.Volume, 0.2), amb.Volume, 0.2)
		flag("apply_leaves_ducks", bus.Volume == 1 and ambBus.Volume == 1)
		flag("apply_returns_values", type(values) == "table" and near(values.Music, 0.35))

		-- Duck: tween seam set to an instant write, short holds
		H.patch(groups, "Tween", function(group, volume)
			group.Volume = volume
		end)
		H.patch(groups, "DUCK_DOWN", 0.01)
		H.patch(groups, "DUCK_UP", 0.01)
		groups.Duck(0.25, 0.3)
		task.wait(0.05)
		flag("duck_music_down", near(bus.Volume, 0.25), bus.Volume, 0.25)
		flag("duck_ambience_floor", near(ambBus.Volume, 0.5), ambBus.Volume, 0.5)
		flag("duck_leaves_top_groups", near(music.Volume, 0.35) and near(amb.Volume, 0.2))
		groups.Duck(0.6, 0.6) -- a higher, longer duck: keeps 0.25, ends later
		task.wait(0.05)
		flag("overlap_keeps_lowest", near(bus.Volume, 0.25), bus.Volume, 0.25)
		groups.Duck(0, 0.05) -- lower, shorter: goes to 0, keeps the later end
		task.wait(0.05)
		flag("overlap_lower_wins", near(bus.Volume, 0), bus.Volume, 0)
		flag("ambience_duck_never_under_floor", near(ambBus.Volume, 0.5), ambBus.Volume, 0.5)
		task.wait(0.3) -- past the first duck's end (0.3), before the longest (0.6)
		flag("overlap_keeps_latest_end", near(bus.Volume, 0), bus.Volume, 0)
		task.wait(0.5)
		flag("duck_restores_music", bus.Volume == 1, bus.Volume, 1)
		flag("duck_restores_ambience", ambBus.Volume == 1, ambBus.Volume, 1)
		local active = groups.Ducking()
		flag("duck_released", active == false)

		-- Release (AUDIO_SPEC 4.1: tap to skip a Secret / Eternal sting): the duck ends at once, back to 1 over 0.2 s,
		-- and the duck's own later release does not fire again
		flag("release_exists", type(groups.Release) == "function")
		if type(groups.Release) == "function" then
			local times = {}
			H.patch(groups, "Tween", function(group, volume, seconds)
				group.Volume = volume
				table.insert(times, seconds)
			end)
			groups.Duck(0, 0.4)
			task.wait(0.05)
			flag("release_duck_held", near(bus.Volume, 0), bus.Volume, 0)
			table.clear(times)
			groups.Release()
			flag("release_music_back", bus.Volume == 1, bus.Volume, 1)
			flag("release_ambience_back", ambBus.Volume == 1, ambBus.Volume, 1)
			flag("release_over_0_2s", times[1] == 0.2 and times[2] == 0.2, tostring(times[1]), 0.2)
			flag("release_not_ducking", (groups.Ducking()) == false)
			groups.Duck(0.5, 0.8) -- a new duck after the release, held past the released duck's old timer (~0.48 s)
			task.wait(0.03)
			flag("duck_after_release", near(bus.Volume, 0.5), bus.Volume, 0.5)
			task.wait(0.55) -- the released duck's old timer has fired: it must not end this duck early
			flag("old_timer_keeps_new_duck", near(bus.Volume, 0.5), bus.Volume, 0.5)
			task.wait(0.5)
			flag("duck_after_release_restores", bus.Volume == 1, bus.Volume, 1)
			groups.Release() -- with no duck: harmless
			flag("release_without_duck", bus.Volume == 1)
		end

		-- A named child group (Lane B's cue groups under UiSfx): made once, nested, Volume 1, top groups untouched
		local child = groups.Get("RaceRun", groups.UI)
		flag("child_in_parent", child ~= nil and child.Parent == ui and child:IsA("SoundGroup"))
		flag("child_made_once", groups.Get("RaceRun", groups.UI) == child)
		flag("child_starts_full", child ~= nil and child.Volume == 1)
		flag("child_not_top", SoundService:FindFirstChild("RaceRun") == nil)
		if child then
			table.insert(made, child)
		end
		groups.Apply({ Master = 1, Music = 1, Sfx = 1, Ambience = 1 })
	end, debug.traceback)
	flag("audio_sound_groups_ran", ok, ok and 1 or tostring(err), 1)
	H.restoreAll()
	for _, g in made do
		pcall(function()
			g:Destroy()
		end)
	end
	return r
end

return Tests
