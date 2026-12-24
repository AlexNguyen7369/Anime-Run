--!nonstrict
-- Event drops (design doc 4.55, docs/WEATHER_EVENTS_SPEC.md "Event drops"): each NPC track the player wins while a
-- weather runs rolls once, 1 in WeatherConfig.EVENT_DROP_CHANCE, for every event-only character whose Event is that
-- weather. Luck never applies. A hit goes through GachaService.Grant (first copy discovers, later ones add Copies; a
-- drop is not a roll, so a full bag keeps it) and shows the big roll popup. Server/RaceService calls OnTrackWon on a win.
-- World 1 only (owner ruling 2026-12-24): the event characters are World 1's cast, so World 2 rolls no drop.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local CharacterCatalog = require(Shared.CharacterCatalog)
local WeatherConfig = require(Shared.WeatherConfig)
local WorldConfig = require(Shared.WorldConfig)

local EventDropService = {}

local rng = Random.new()
local function defaultRandom(n)
	return rng:NextInteger(1, n)
end
local random = defaultRandom

-- Tests inject a source fn(n) -> integer 1..n (1 = a drop); nil puts the real one back.
function EventDropService.SetRandom(fn)
	random = type(fn) == "function" and fn or defaultRandom
end

-- Test seam: the world a won track is judged in (nil = this place's, WorldConfig.Id).
EventDropService.WorldId = nil

-- The event-only characters of weather `id`.
local function charactersFor(id)
	local list = {}
	if type(id) ~= "string" or id == "" then
		return list
	end
	for _, spec in CharacterCatalog.Everything() do
		if spec.Event == id then
			table.insert(list, spec.Id)
		end
	end
	return list
end

-- Called once per won NPC track. Returns the dropped character's Id, or nil.
function EventDropService.OnTrackWon(player, _trackNumber)
	if (EventDropService.WorldId or WorldConfig.Id) ~= 1 then
		return nil -- owner ruling 2026-12-24: drops happen in World 1 only
	end
	local id = require(script.Parent.WeatherService).Current()
	local dropped = nil
	for _, characterId in charactersFor(id) do
		if random(WeatherConfig.EVENT_DROP_CHANCE) == 1 then
			local GachaService = require(script.Parent.GachaService)
			local isNew = GachaService.Grant(player, characterId)
			if isNew ~= nil then
				-- like the other non-roll grants: no Discoveries quest, no team fill (WEATHER_EVENTS_SPEC, proposed)
				GachaService.RefreshBag(player)
				GachaService.ShowDrop(player, characterId, isNew, id)
				dropped = dropped or characterId
			end
		end
	end
	return dropped
end

return EventDropService
