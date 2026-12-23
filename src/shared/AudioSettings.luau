--!nonstrict
-- Audio settings (design doc 4.58 "Saved sliders", owner 2026-12-23; docs/AUDIO_SPEC.md 6; docs/SAVE_SPEC.md VERSION 22).
-- Shared: the defaults and the cleaning rule the server applies on load and on every set. Client: the cached copy, a
-- Changed signal and the outgoing SetAudioSettings sends (one key per send, at most RATE_PER_SECOND a second).
-- The server decides every saved value (Server/AudioSettingsService); the client only shows and plays.
local AudioSettings = {}

AudioSettings.REMOTE = "SetAudioSettings" -- RemoteEvent (key, value)
AudioSettings.ATTRIBUTE = "AudioSettings" -- the player's saved settings, JSON, set by the server on load and on set
AudioSettings.RATE_PER_SECOND = 4 -- sends a second per player (AUDIO_SPEC 6)
AudioSettings.SEND_GAP = 0.3 -- s between two client sends: a little over 1 / RATE_PER_SECOND, so jitter never trips the server's limit
AudioSettings.STEP = 0.05 -- sliders and saved numbers round to 5 %
AudioSettings.VOLUME_KEYS = { "Master", "Music", "Sfx", "Ambience" } -- the slider rows, in order
AudioSettings.ROLL_SOUNDS = { "All", "Rare+" } -- "Rare+" silences the Common and Uncommon roll landings
-- Defaults (placeholder, DD 4.58): 100 / 70 / 100 / 100 %, sound on, every roll sound.
AudioSettings.DEFAULTS = { Master = 1, Music = 0.7, Sfx = 1, Ambience = 1, Muted = false, RollSounds = "All" }

local function isVolumeKey(key)
	return table.find(AudioSettings.VOLUME_KEYS, key) ~= nil
end

-- A number in 0-1 rounded to STEP, or nil when the value is not a usable number (nil, NaN, text, ...).
function AudioSettings.CleanVolume(value)
	if type(value) ~= "number" or value ~= value then
		return nil
	end
	local steps = math.floor(math.clamp(value, 0, 1) / AudioSettings.STEP + 0.5)
	return tonumber(string.format("%.2f", steps * AudioSettings.STEP))
end

-- One field cleaned, or nil when the key is unknown or the value unusable for it.
function AudioSettings.CleanField(key, value)
	if isVolumeKey(key) then
		return AudioSettings.CleanVolume(value)
	elseif key == "Muted" then
		return if type(value) == "boolean" then value else nil -- not `and value or nil`: false would turn into nil
	elseif key == "RollSounds" then
		return table.find(AudioSettings.ROLL_SOUNDS, value) and value or nil
	end
	return nil
end

-- A whole settings table cleaned: every known field present; a missing or bad field takes base's (else the default).
-- Unknown fields are dropped.
function AudioSettings.Sanitize(value, base)
	local source = type(value) == "table" and value or {}
	local fallback = type(base) == "table" and base or AudioSettings.DEFAULTS
	local out = {}
	for key, default in AudioSettings.DEFAULTS do
		local clean = AudioSettings.CleanField(key, source[key])
		if clean == nil then
			clean = AudioSettings.CleanField(key, fallback[key])
		end
		if clean == nil then
			clean = default
		end
		out[key] = clean
	end
	return out
end

-- The settings in a JSON attribute value (the server's AudioSettings attribute), cleaned; defaults for bad text.
function AudioSettings.Decode(text)
	if type(text) ~= "string" then
		return AudioSettings.Sanitize(nil)
	end
	local ok, value = pcall(function()
		return game:GetService("HttpService"):JSONDecode(text)
	end)
	return AudioSettings.Sanitize(ok and value or nil)
end

function AudioSettings.Encode(value)
	return game:GetService("HttpService"):JSONEncode(AudioSettings.Sanitize(value))
end

-- Client side ----------------------------------------------------------------------------------------------------------

local current = AudioSettings.Sanitize(nil)
local loaded = false
local listeners = {}

-- Changed:Connect(fn(settings)) fires after every local change (the load included). Returns a connection.
AudioSettings.Changed = {}
function AudioSettings.Changed.Connect(_, fn)
	local connection = { Connected = true }
	function connection.Disconnect()
		connection.Connected = false
		local at = table.find(listeners, connection)
		if at then
			table.remove(listeners, at)
		end
	end
	connection.Fn = fn
	table.insert(listeners, connection)
	return connection
end

local function fire()
	for _, connection in table.clone(listeners) do
		if connection.Connected then
			task.spawn(connection.Fn, table.clone(current))
		end
	end
end

-- A copy of the client's settings (defaults until the server's arrive).
function AudioSettings.Get()
	return table.clone(current)
end

function AudioSettings.IsLoaded()
	return loaded
end

-- Waits (up to timeout seconds) for the saved settings to be loaded on the client. Returns whether they were.
function AudioSettings.WaitLoaded(timeout)
	local t0 = os.clock()
	while not loaded and os.clock() - t0 < (timeout or 10) do
		task.wait(0.05)
	end
	return loaded
end

-- ROLL SOUNDS = Rare+: the Common and Uncommon landings are silent (spin ticks still play).
function AudioSettings.RollSoundsRarePlus()
	return current.RollSounds == "Rare+"
end

-- Client: the saved settings arrived (Client/AudioSettingsClient). Replaces the cache and fires Changed.
function AudioSettings.SetLoaded(value)
	current = AudioSettings.Sanitize(value)
	loaded = true
	fire()
end

-- Client: a change made in this session (a slider, the SOUND toggle, the ROLL SOUNDS pill). Applied at once (Changed),
-- then sent with Send unless send is false (a slider while dragged). Returns the cleaned value, or nil if refused.
function AudioSettings.Update(key, value, send)
	local clean = AudioSettings.CleanField(key, value)
	if clean == nil then
		return nil
	end
	if current[key] ~= clean then
		current[key] = clean
		fire()
	end
	if send ~= false then
		AudioSettings.Send(key)
	end
	return clean
end

-- Outgoing sends: the latest value per key, one FireServer per key, spaced so a player never passes RATE_PER_SECOND.
local pending = {} -- key -> true (send current[key])
local order = {}
local lastSend = -math.huge
local flushing = false
AudioSettings.Fire = nil -- test seam: function(key, value); default fires ReplicatedStorage.Remotes[REMOTE]

local function fireServer(key, value)
	if AudioSettings.Fire then
		AudioSettings.Fire(key, value)
		return
	end
	local remotes = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
	local remote = remotes and remotes:FindFirstChild(AudioSettings.REMOTE)
	if remote then
		remote:FireServer(key, value)
	end
end

local function flush()
	while #order > 0 do
		local gap = AudioSettings.SEND_GAP - (os.clock() - lastSend)
		if gap > 0 then
			task.wait(gap)
		end
		local key = table.remove(order, 1)
		pending[key] = nil
		lastSend = os.clock()
		fireServer(key, current[key])
	end
	flushing = false
end

-- Queues key's current value for the server. The first send goes out at once (a SOUND click is one remote call);
-- later ones wait their turn.
function AudioSettings.Send(key)
	if AudioSettings.DEFAULTS[key] == nil then
		return
	end
	if not pending[key] then
		pending[key] = true
		table.insert(order, key)
	end
	if not flushing then
		flushing = true
		if os.clock() - lastSend >= AudioSettings.SEND_GAP then
			flush()
		else
			task.spawn(flush)
		end
	end
end

return AudioSettings
