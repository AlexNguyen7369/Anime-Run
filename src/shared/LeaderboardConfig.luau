--!nonstrict
-- Global leaderboards (docs/LEADERBOARD_SPEC.md): the boards, their signs and their OrderedDataStores.
local LeaderboardConfig = {}

LeaderboardConfig.TOP_N = 10
LeaderboardConfig.REFRESH = 60 -- seconds between reads
LeaderboardConfig.WRITE_INTERVAL = 300 -- seconds between writes of the players in the server
LeaderboardConfig.NO_DATA = "No data yet"

-- In sign order. A store name is permanent: a new one starts an empty board.
LeaderboardConfig.Boards = {
	-- The Speed board (LB_Speed_v3) is removed with the Speed stat (owner 2026-11-01, design doc 4.13); its store is
	-- left untouched.
	{ Id = "MoneyEarned", Title = "MONEY EARNED", Store = "LB_MoneyEarned_v1" },
	{ Id = "Rolls", Title = "MOST ROLLS", Store = "LB_Rolls_v1" },
	{ Id = "RarestCharacter", Title = "RAREST CHARACTER", Store = "LB_RarestCar_v1" },
}

-- The boards back on the hub (Sakura Dojo Hub item 2, owner 2026-11-30; LEADERBOARD_SPEC "Returning"): Main starts the service
-- with these, so all three are written and read again (the stores above are unchanged). Shared/SpawnArea builds one Board_<Id>
-- model per board, upper left (Shared/HubLayout Positions.Leaderboards), read left to right in this order.
LeaderboardConfig.LIVE_BOARDS = { "MoneyEarned", "Rolls", "RarestCharacter" }
-- Each board (boards README B3, proposed): eaves Width wide, Height tall over the floor, the Panel PanelSize (w, h)
LeaderboardConfig.BOARD = { Width = 15.6, Height = 20.8, PanelSize = Vector2.new(10, 12.5), Spacing = 16 } -- centres apart (boards manifest)

-- Best Roll Ever pedestal (docs/LEADERBOARD_SPEC.md 3a): local (X, Z) of its centre (Sakura Dojo Hub draft 2, WRS 4.5:
-- flanking the Race Start gate's left end).
LeaderboardConfig.BEST_ROLL = {
	X = 76, -- hub-local: world (-42.0, 84.1) (Shared/HubLayout Positions.BestRoll); was (83.9, 3.1)
	Z = 4.1,
	RADIUS = 9,
	HEIGHT = 2,
	MODEL_SCALE = 3.5, -- the character stands at this scale, so it reads from across the hub
	SPIN = 45, -- degrees per second (client only)
	TEXT_DISTANCE = 150, -- studs: MaxDistance of the stats above the character
}

return LeaderboardConfig
