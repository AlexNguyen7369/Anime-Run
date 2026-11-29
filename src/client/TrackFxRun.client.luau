--!nonstrict
-- Starts Client/TrackFx: the World 2 track effects, live since the owner's approval (2026-11-29, docs/WORLD2_SPEC.md
-- "Track effects (approved and live, owner 2026-11-29)"). It builds nothing while TrackFxConfig.LIVE is false and never in
-- World 1.
if not game:IsLoaded() then
	game.Loaded:Wait() -- WorldConfig reads ReplicatedStorage.WorldId (docs/BUGS.md w2-worldid-race)
end
require(script.Parent:WaitForChild("TrackFx")).Start()
