--!nonstrict
-- Ascension (design doc 4.52, owner 2026-12-09; docs/ASCENSION_SPEC.md): the endgame prestige after rebirth 20. Server
-- and client read the same numbers here; the server decides every Ascend (Server/AscensionService).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RebirthConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RebirthConfig"))

local AscensionConfig = {}

AscensionConfig.MAX_RANK = 10 -- proposed (design doc 4.52)
AscensionConfig.LUCK_PER_RANK = 2 -- proposed: x2 character-roll Luck per rank, multiplicative with the rebirth total
AscensionConfig.POINTS_PER_ASCENSION = 1 -- design doc 4.52: "Each Ascension gives 1 Ascension point"
AscensionConfig.REMOTE = "Ascend" -- ReplicatedStorage.Remotes.Ascend (RemoteFunction)
AscensionConfig.REMOTE_COOLDOWN = 0.5 -- proposed: seconds between two Ascend requests (as Rebirth's)

-- A whole number in 0..MAX_RANK; anything else is 0.
function AscensionConfig.CleanRank(rank)
	if type(rank) ~= "number" or rank ~= rank or rank == math.huge or rank == -math.huge then
		return 0
	end
	return math.clamp(math.floor(rank), 0, AscensionConfig.MAX_RANK)
end

-- A whole count >= 0 (Ascension points); anything else is 0.
function AscensionConfig.CleanCount(n)
	if type(n) ~= "number" or n ~= n or n == math.huge then
		return 0
	end
	return math.max(0, math.floor(n))
end

-- The character-roll Luck factor of a rank: LUCK_PER_RANK ^ rank (1 at rank 0). Never summons, Money, Gems or cruise.
function AscensionConfig.LuckMulti(rank)
	return AscensionConfig.LUCK_PER_RANK ^ AscensionConfig.CleanRank(rank)
end

-- The server's rule on the shown numbers: rebirth level at RebirthConfig.MAX_LEVEL and a rank below MAX_RANK.
function AscensionConfig.CanAscend(level, rank)
	return RebirthConfig.CleanLevel(level) >= RebirthConfig.MAX_LEVEL
		and AscensionConfig.CleanRank(rank) < AscensionConfig.MAX_RANK
end

-- The refusal strings the remote replies with (docs/ASCENSION_SPEC.md "Remote"); the UI shows them as they are.
AscensionConfig.Reasons = {
	Wait = "Please wait",
	NotLoaded = "Data not loaded",
	Travelling = "Travelling",
	AutoRacing = "Stop Auto before ascending",
	NotReady = "Stats not ready",
	NotMax = "Reach rebirth " .. RebirthConfig.MAX_LEVEL,
	MaxRank = "Max ascension",
}

return AscensionConfig
