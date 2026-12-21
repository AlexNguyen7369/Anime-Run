--!nonstrict
-- BRIEF: docs/BAG_AND_AUTOSELL_SPEC.md "Space" (owner 2026-12-21; BUGS.md ui-bagfull-fixture-shared-roster): the bag cap
-- counts only the characters of this world's cast. The roster is shared across worlds (design doc 4.47), so a collector
-- may own more distinct characters than the cap (80) and, with spares only for sale, could never roll with Auto Sell
-- off. Another world's characters (and their copies) take no space here; this world's do, 1 + Copies each; rolling is
-- allowed with 81+ distinct characters overall while this world's count is under the cap; full still triggers at 80 of
-- this world's. BagUsed / BagFull attributes (what the Backpack shows) carry the same count. Never loosen a check.
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.bag_world
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Server = script.Parent.Parent
local H = require(script.Parent.AcceptanceSupport)
local CharacterCatalog = require(Shared.CharacterCatalog)
local WorldConfig = require(Shared.WorldConfig)
local GachaService = require(Server.GachaService)
local PassService = require(Server.PassService)
local Tests = {}

local CAP = 80 -- BAG_AND_AUTOSELL_SPEC "Space": the base cap (owner), no pass, upgrade or perk on these players

-- Always misses every rarer check, so a roll gives this world's catch-all (as MonetizationTests).
local CATCH_ALL_ROLLER = {
	NextNumber = function()
		return 0.999999
	end,
}

function Tests.bag_world()
	local r, flag = H.report("bag_world")
	local G = GachaService
	local here, other = WorldConfig.Id, 3 - WorldConfig.Id
	local cleanup = {}
	local function player(name)
		local p = Instance.new("Folder")
		p.Name = name
		p.Parent = Workspace
		table.insert(cleanup, p)
		G.Setup(p)
		PassService.Setup(p)
		return p
	end
	local function ids(world)
		local list = {}
		for _, spec in CharacterCatalog.All(world) do
			if spec.World == world and spec.Rollable then
				table.insert(list, spec.Id)
			end
		end
		return list
	end
	local ok, err = pcall(function()
		local mine, theirs = ids(here), ids(other)
		flag("fixture_casts", #mine > 0 and #theirs > 0, #mine .. "/" .. #theirs, "> 0")
		local capOf = G.BagCap(player("BagWorldCap"))
		flag("fixture_cap", capOf == CAP, capOf, CAP)

		-- Another world's characters take no space here, their copies neither
		local a = player("BagWorldOther")
		G.Apply(a, { Cars = theirs, Copies = { [theirs[1]] = 50 } })
		G.RefreshBag(a)
		flag("other_world_not_counted", G.BagUsed(a) == 0, G.BagUsed(a), 0)
		flag("other_world_attr_not_counted", a:GetAttribute("BagUsed") == 0, a:GetAttribute("BagUsed"), 0)
		flag("other_world_still_owned", G.Owns(a, theirs[1]) and G.Copies(a, theirs[1]) == 50)

		-- This world's do: 1 + Copies each, other worlds' entries beside them change nothing
		local b = player("BagWorldMine")
		local both = table.clone(theirs)
		table.insert(both, mine[1])
		table.insert(both, mine[2])
		G.Apply(b, { Cars = both, Copies = { [mine[1]] = 4, [theirs[1]] = 9 } })
		G.RefreshBag(b)
		flag("this_world_counted", G.BagUsed(b) == 6, G.BagUsed(b), 6) -- (1 + 4) + 1
		flag("this_world_attr", b:GetAttribute("BagUsed") == 6, b:GetAttribute("BagUsed"), 6)

		-- 81+ distinct characters overall, this world's count under the cap, Auto Sell off: the bag is not full and a roll
		-- happens (and adds its copy to this world's count)
		local c = player("BagWorldCollector")
		local all = table.clone(theirs)
		for _, id in mine do
			table.insert(all, id)
		end
		local copies = {}
		local spare = CAP - 1 - #mine -- this world's count at 79, one under the cap
		if spare > 0 then
			copies[mine[1]] = spare
		end
		G.Apply(c, { Cars = all, Copies = copies })
		c:SetAttribute("AutoSell", false)
		G.RefreshBag(c)
		local want = #mine + math.max(0, spare)
		flag("collector_distinct_over_cap", #all >= CAP + 1, #all, CAP + 1)
		flag("collector_this_world_under_cap", G.BagUsed(c) == want and want < CAP, G.BagUsed(c), want)
		flag("collector_not_full", not G.BagFull(c) and c:GetAttribute("BagFull") == false, G.BagUsed(c), CAP)
		local rolls = c:GetAttribute("Rolls") or 0
		local roll = G.RollTick(c, CATCH_ALL_ROLLER)
		flag("collector_rolls_with_sell_off", roll ~= nil, roll ~= nil, true)
		flag("collector_roll_counted", (c:GetAttribute("Rolls") or 0) == rolls + 1, c:GetAttribute("Rolls"), rolls + 1)
		flag("collector_roll_takes_space", G.BagUsed(c) == want + 1, G.BagUsed(c), want + 1)

		-- Full still triggers at 80 of this world's: the cap (owner) is unchanged
		flag("collector_full_at_cap", G.BagUsed(c) == CAP and G.BagFull(c), G.BagUsed(c), CAP)
		flag("collector_full_attr", c:GetAttribute("BagFull") == true and c:GetAttribute("BagUsed") == CAP)
		local rollsFull = c:GetAttribute("Rolls")
		flag("collector_full_no_roll", G.RollTick(c, CATCH_ALL_ROLLER) == nil)
		flag("collector_full_rolls_unchanged", c:GetAttribute("Rolls") == rollsFull, c:GetAttribute("Rolls"), rollsFull)

		-- 80 of this world's beside another world's 31 is full: the other world's copies neither add nor hide space
		local d = player("BagWorldFull")
		G.Apply(d, { Cars = { mine[1], theirs[1] }, Copies = { [mine[1]] = CAP - 1, [theirs[1]] = 30 } })
		G.RefreshBag(d)
		flag("full_at_80_this_world", G.BagFull(d) and G.BagUsed(d) == CAP, G.BagUsed(d), CAP)
		flag("full_blocks_roll", G.RollTick(d, CATCH_ALL_ROLLER) == nil)

		-- The proposed reading (spec "Space"): no World (starter picks, starter, Kami) and an unknown id count in every
		-- world; the exclusive (World 1) counts only in World 1
		local starterPick = CharacterCatalog.STARTER_PICKS[1]
		flag("no_world_starter_pick_counts", G.InBag(starterPick) == true)
		flag("no_world_starter_counts", G.InBag(CharacterCatalog.STARTER_ID) == true)
		flag("unknown_id_counts", G.InBag("zz_bagworld_unknown") == true)
		flag("exclusive_world_1_only", G.InBag(CharacterCatalog.EXCLUSIVE_ID) == (here == 1))
		local e = player("BagWorldStarter")
		G.Apply(e, { Cars = { starterPick, theirs[1] } })
		G.RefreshBag(e)
		local hasPick = e.GachaData:FindFirstChild(starterPick) ~= nil
		flag("starter_pick_entry_counted", hasPick and G.BagUsed(e) == 1, G.BagUsed(e), hasPick and 1 or "no entry")
	end)
	for _, p in cleanup do
		p:Destroy()
	end
	flag("bag_world_no_error", ok, ok and 1 or tostring(err))
	return r
end

return Tests
