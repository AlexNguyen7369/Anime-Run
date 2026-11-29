--!nonstrict
-- Build after join (docs/GAME_DESIGN_REQUIREMENTS.md 4.25): Main.server builds Tracks 1-5 before the join, then the
-- rest one per frame in Order. A track Main marked pending is not built yet; RaceService holds a run that would start
-- on or cross into one (run.Holding, runner attribute RunHold). Every other number counts as built (test routes).
-- Each Workspace.Track model gets attribute BuiltAt = os.clock() once fully built (Main.server).
local RunService = game:GetService("RunService")

local TrackBuild = {}

local pending, override, failed = {}, {}, {}

-- Main.server: `number` is (true) or is no longer (nil) waiting to be built
function TrackBuild.SetPending(number, on)
	pending[number] = on or nil
end

function TrackBuild.IsBuilt(number)
	local forced = override[number]
	if forced ~= nil then
		return forced
	end
	return not pending[number] and not failed[number]
end

-- True once `number` failed to build twice (design doc 4.25, owner 2026-11-29): it is never built this session, and a
-- run held for it ends as a normal finish at the last built track (RaceService).
function TrackBuild.IsFailed(number)
	return failed[number] == true
end

-- Builds track `number` with buildOne(number), retried once on an error (design doc 4.25). A second error is logged and
-- the track is marked failed (no longer pending, never built). Returns true if it built.
function TrackBuild.TryBuild(number, buildOne)
	local err
	for attempt = 1, 2 do
		local ok, result = pcall(buildOne, number)
		if ok then
			return true
		end
		err = result
		warn(
			string.format(
				"[TrackBuild] track %s failed to build (try %d of 2): %s",
				tostring(number),
				attempt,
				tostring(err)
			)
		)
	end
	failed[number] = true
	pending[number] = nil
	return false
end

-- Test hook: false forces `number` unbuilt, true built, nil clears. Does nothing on a live server.
function TrackBuild.SetBuiltOverride(number, value)
	if RunService:IsStudio() then
		override[number] = value
	end
end

-- Pure: the build queue. remaining: unbuilt track numbers; playerTracks: the track each player is on or a held run
-- waits on. Tracks a player is on (p) or headed to (p + 1) first, ascending; then by min |n - p| over players, ties
-- lower number first; no players: ascending. Returns a new list.
function TrackBuild.Order(remaining, playerTracks)
	local function key(n)
		local d = math.huge
		for _, p in playerTracks do
			d = math.min(d, (n == p or n == p + 1) and -1 or math.abs(n - p))
		end
		return d
	end
	local out = table.clone(remaining)
	table.sort(out, function(a, b)
		local ka, kb = key(a), key(b)
		if ka ~= kb then
			return ka < kb
		end
		return a < b
	end)
	return out
end

-- Main.server's late-track loop: builds every number of `remaining` (a list, emptied as it goes) one per frame, in Order
-- of playerTracks() (a function returning that list; none: ascending). buildOne(number) builds one. Each build is isolated
-- (TryBuild): a track that fails twice is marked failed and the later tracks still build.
function TrackBuild.BuildLate(remaining, buildOne, playerTracks)
	while #remaining > 0 do
		local okOrder, order = pcall(TrackBuild.Order, remaining, playerTracks and playerTracks() or {})
		local number = okOrder and order[1] or remaining[1]
		table.remove(remaining, table.find(remaining, number))
		if TrackBuild.TryBuild(number, buildOne) then
			TrackBuild.SetPending(number, nil)
		end
		task.wait()
	end
end

return TrackBuild
