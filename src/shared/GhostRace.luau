--!nonstrict
-- Ghost races (design doc 4.54, docs/GHOST_RACE_SPEC.md): the maths and show rules of the client-only ghost that runs an
-- already won NPC track at the pace of the player's saved best time (RaceBestTimes, sent on the NpcRace Start event as
-- BestTime). Pure functions: Client/GhostRun draws the ghost, Server/ServerTest/GhostRaceTests checks them offline.
local GhostRace = {}

GhostRace.TRANSPARENCY = 0.6 -- every ghost part at least this see-through (proposed, spec 4)
GhostRace.TOAST_TEXT = "NEW BEST" -- the toast's words (proposed, spec 6)
GhostRace.TOAST_SECONDS = 2 -- how long the toast stays (proposed, spec 6)
GhostRace.SETTING = "GhostRace" -- LocalPlayer attribute of the GHOST setting, session-local; unset = ON (spec 7)

-- A best time the ghost can run: a positive, finite number of seconds.
local function validBest(best)
	return type(best) == "number" and best == best and best > 0 and best < math.huge
end
GhostRace.ValidBest = validBest

-- Whether a race event starts a ghost (spec 2, 5). state: { Setting, DuelActive, BossEvent, Relay } (the player's
-- attributes; Setting is the GhostRace attribute, nil = ON).
function GhostRace.ShouldShow(event, state)
	state = state or {}
	if type(event) ~= "table" or event.Type ~= "Start" or not validBest(event.BestTime) then
		return false
	end
	if state.Setting == false or state.DuelActive == true or state.BossEvent == true or state.Relay == true then
		return false
	end
	return true
end

-- Share of the track covered `t` seconds after the start at the best time's even pace, 0..1 (spec 3).
function GhostRace.Fraction(t, best)
	if not validBest(best) or type(t) ~= "number" then
		return 0
	end
	return math.clamp(t / best, 0, 1)
end

-- When the ghost passes each waypoint of `path` ({ Waypoints, Length }): an even pace that ends at `best` (spec 3).
-- Same shape as NpcRacer.Profile, so NpcRacer.PoseAt places it.
function GhostRace.Profile(path, best)
	local wps = path.Waypoints
	local arc = table.create(#wps)
	arc[1] = 0
	for i = 2, #wps do
		arc[i] = arc[i - 1] + (wps[i] - wps[i - 1]).Magnitude
	end
	local length = arc[#wps] or 0
	local times = table.create(#wps)
	for i = 1, #wps do
		times[i] = length > 0 and best * arc[i] / length or 0
	end
	return { Times = times, TotalTime = best, Length = length, Speed = best > 0 and length / best or 0 }
end

-- Whether a Result shows the NEW BEST toast (spec 6): a win the server marked NewBest, over a best that existed at the
-- track's Start (priorBest). A first win beats no best.
function GhostRace.IsNewBest(result, priorBest)
	return type(result) == "table"
		and result.Type == "Result"
		and result.Result == "Win"
		and result.NewBest == true
		and validBest(priorBest)
end

return GhostRace
