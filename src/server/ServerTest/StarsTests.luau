--!nonstrict
-- BRIEF: design doc 4.53 Copies stars (owner 2026-12-16) and docs/STARS_SPEC.md: star level 0-5 from the saved Copies
-- (5 / 15 / 40 / 100 / 250, proposed), +5% base Stamina per star (proposed), Stamina only, counted not spent (selling
-- drops the star), no saved key. Runs in either place.
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.stars   (and Scenarios.stars_ui for the texts)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Server = script.Parent.Parent
local Tests = {}

local UID = 990253000 -- AwakeningTests uses 990251000

local function close(a, b)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= 1e-9 * math.max(1, math.abs(b))
end

function Tests.stars()
	local r, flag = H.report("stars")
	local W2 = require(Shared.WorldConfig).Id == 2
	local catalog = require(Shared.CharacterCatalog)
	local StaminaConfig = require(Shared.StaminaConfig)
	local GachaService = require(Server.GachaService)
	local S = H.module(Shared, "StarConfig")
	flag("config_module", S ~= nil)
	if not S then
		return r
	end
	local cleanup = {}
	local function section(name, fn)
		local ok, err = xpcall(fn, debug.traceback)
		flag(name .. "_completed", ok, ok and 1 or tostring(err))
	end
	local slow
	for _, spec in catalog.Rollable() do
		if spec.Rarity == "Rare" and not slow then
			slow = spec.Id
		end
	end
	local spec = catalog.Get(slow)
	local n = 0
	-- a loaded player owning `slow` with `copies` duplicates, on a team of one
	local function newPlayer(copies)
		n += 1
		local p = H.player(cleanup, UID + n)
		GachaService.Setup(p)
		GachaService.Grant(p, slow)
		p.GachaData[slow]:SetAttribute("Copies", copies or 0)
		GachaService.SetTeam(p, { slow })
		p:SetAttribute("DataLoaded", true)
		GachaService.RefreshTeam(p)
		return p
	end
	-- the Team row's seconds at `stars`, from the same sources the server reads (rounded as the attribute is)
	local function row(p, stars)
		return math.round(
			StaminaConfig.Seconds(spec, GachaService.StaminaMulti(p) * GachaService.AwakenStamina(p, slow))
				* S.StaminaMulti(stars)
				* 10
		) / 10
	end

	section("config", function()
		flag("thresholds", H.same(S.THRESHOLDS, { 5, 15, 40, 100, 250 }))
		flag("per_star_5_percent", S.STAMINA_PER_STAR == 0.05)
		flag("max_stars_5", S.MAX_STARS == 5)
		local cases = {
			{ 0, 0 },
			{ 4, 0 },
			{ 5, 1 },
			{ 5.9, 1 },
			{ 14, 1 },
			{ 15, 2 },
			{ 39, 2 },
			{ 40, 3 },
			{ 99, 3 },
			{ 100, 4 },
			{ 249, 4 },
			{ 250, 5 },
			{ 1000, 5 },
		}
		for _, c in cases do
			local got = S.StarLevel(c[1])
			flag("level_at_" .. tostring(c[1]), got == c[2], got, c[2])
		end
		flag("level_bad_input", S.StarLevel(nil) == 0 and S.StarLevel(-5) == 0 and S.StarLevel(0 / 0) == 0)
		flag("level_string_0", S.StarLevel("250") == 0)
		flag("multi_0_exact", S.StaminaMulti(0) == 1)
		flag("multi_5", close(S.StaminaMulti(5), 1.25), S.StaminaMulti(5))
		flag("multi_clamped", S.StaminaMulti(9) == S.StaminaMulti(5) and S.StaminaMulti(-2) == 1)
		-- StaminaConfig.Seconds: the stars multiply the base; no stars changes nothing
		local m = 1.37
		flag("seconds_no_stars_same", StaminaConfig.Seconds(spec, m, nil) == StaminaConfig.Seconds(spec, m))
		flag("seconds_0_stars_same", StaminaConfig.Seconds(spec, m, 0) == StaminaConfig.Seconds(spec, m))
		flag(
			"seconds_5_stars",
			close(StaminaConfig.Seconds(spec, m, 5), StaminaConfig.Seconds(spec, m) * 1.25),
			StaminaConfig.Seconds(spec, m, 5)
		)
		flag(
			"seconds_star_on_base",
			close(
				StaminaConfig.Seconds(spec, nil, 2),
				StaminaConfig.Base(spec) * 1.10 * (StaminaConfig.CATEGORY[spec.Category] or 1)
			),
			StaminaConfig.Seconds(spec, nil, 2)
		)
	end)

	section("server_count", function()
		flag("api", type(GachaService.CopyStars) == "function")
		flag("copies_4_no_star", GachaService.CopyStars(newPlayer(4), slow) == 0)
		flag("copies_5_one_star", GachaService.CopyStars(newPlayer(5), slow) == 1)
		flag("copies_250_five", GachaService.CopyStars(newPlayer(250), slow) == 5)
		flag("copies_1000_five", GachaService.CopyStars(newPlayer(1000), slow) == 5)
		local p = newPlayer(250)
		local unowned
		for _, s in catalog.Rollable() do
			unowned = unowned or (s.Id ~= slow and not GachaService.Owns(p, s.Id) and s.Id) or nil
		end
		flag("unowned_no_star", GachaService.CopyStars(p, unowned) == 0)
		flag("unknown_id_no_star", GachaService.CopyStars(p, "no_such_id") == 0 and GachaService.CopyStars(p, nil) == 0)
		flag("non_player_no_star", GachaService.CopyStars(nil, slow) == 0 and GachaService.CopyStars({}, slow) == 0)
	end)

	section("team_row", function()
		local p0, p5, p250 = newPlayer(0), newPlayer(5), newPlayer(250)
		flag(
			"row_0_stars",
			close(p0:GetAttribute("TeamStamina1"), row(p0, 0)),
			p0:GetAttribute("TeamStamina1"),
			row(p0, 0)
		)
		flag(
			"row_1_star",
			close(p5:GetAttribute("TeamStamina1"), row(p5, 1)),
			p5:GetAttribute("TeamStamina1"),
			row(p5, 1)
		)
		flag(
			"row_5_stars",
			close(p250:GetAttribute("TeamStamina1"), row(p250, 5)),
			p250:GetAttribute("TeamStamina1"),
			row(p250, 5)
		)
		flag("row_grows", (p250:GetAttribute("TeamStamina1") or 0) > (p0:GetAttribute("TeamStamina1") or math.huge))
		-- a duplicate roll that reaches a threshold refreshes the row at once (no other refresh here)
		local q = newPlayer(4)
		GachaService.Grant(q, slow)
		flag("grant_reaches_star", GachaService.CopyStars(q, slow) == 1)
		flag(
			"grant_refreshes_row",
			close(q:GetAttribute("TeamStamina1"), row(q, 1)),
			q:GetAttribute("TeamStamina1"),
			row(q, 1)
		)
	end)

	section("selling", function()
		local p = newPlayer(5)
		local ok = GachaService.SellSpares(p, slow, 1)
		flag("sell_ok", ok == true)
		flag("sell_drops_star", GachaService.Copies(p, slow) == 4 and GachaService.CopyStars(p, slow) == 0)
		flag(
			"sell_refreshes_row",
			close(p:GetAttribute("TeamStamina1"), row(p, 0)),
			p:GetAttribute("TeamStamina1"),
			row(p, 0)
		)
		local q = newPlayer(250)
		GachaService.SellSpares(q, slow, 1)
		flag("sell_249_four_stars", GachaService.CopyStars(q, slow) == 4)
		flag(
			"sell_249_row",
			close(q:GetAttribute("TeamStamina1"), row(q, 4)),
			q:GetAttribute("TeamStamina1"),
			row(q, 4)
		)
		local m = newPlayer(40)
		GachaService.SellSparesMany(m, { slow })
		flag("mass_sell_drops_stars", GachaService.CopyStars(m, slow) == 0)
		flag(
			"mass_sell_refreshes_row",
			close(m:GetAttribute("TeamStamina1"), row(m, 0)),
			m:GetAttribute("TeamStamina1")
		)
	end)

	section("stamina_only", function()
		local p0, p250 = newPlayer(0), newPlayer(250)
		flag("cruise_same", GachaService.CruiseFor(p0, slow) == GachaService.CruiseFor(p250, slow))
		flag("team_cruise_same", p0:GetAttribute("TeamCruise1") == p250:GetAttribute("TeamCruise1"))
		flag("luck_same", H.same(GachaService.Luck(p0), GachaService.Luck(p250)))
		flag("money_same", GachaService.MoneyMulti(p0) == GachaService.MoneyMulti(p250))
		flag("player_multi_same", GachaService.StaminaMulti(p0) == GachaService.StaminaMulti(p250))
		-- no saved key: the snapshot has the same keys at 0 and 250 Copies, and only Copies differs
		local a, b = GachaService.Snapshot(p0), GachaService.Snapshot(p250)
		local extra = {}
		for key in b do
			if a[key] == nil then
				table.insert(extra, key)
			end
		end
		flag("no_new_saved_key", #extra == 0, table.concat(extra, ","))
		flag("copies_saved", b.Copies and b.Copies[slow] == 250)
	end)

	section("run_stamina", function()
		local RaceService, factory = require(Server.RaceService), require(Shared.RunnerFactory)
		local npc, npcConfig = require(Shared.NpcRacer), require(Shared.NpcConfig)
		local points = {}
		for i = 0, 2 do
			table.insert(points, Vector3.new(0, 3000, -i * 20))
		end
		local path = { Waypoints = points, Curvature = { 0, 0, 0 }, Length = 40 }
		local route = {
			Path = { WorldWaypoints = points, Curvature = { 0, 0, 0 }, Width = 40, Closed = false },
			Pads = {},
			Tracks = {
				{
					Number = 1,
					StartIndex = 1,
					FinishIndex = 3,
					Npc = { Config = npcConfig.For(1), Path = path, Profile = npc.Profile(path, 1) },
				},
			},
		}
		local function runSeconds(p)
			local runner = factory.build(slow)
			runner.Name, runner.Parent = "ServerTestStarsRunner", p
			local run = RaceService.NewRun(runner, route, p, { Npc = true, StartTrack = 1 })
			local seconds = p:GetAttribute("RunSeconds1")
			run:Destroy()
			return seconds
		end
		local a, b = runSeconds(newPlayer(0)), runSeconds(newPlayer(250))
		flag("run_stamina_5_stars", type(a) == "number" and close(b / a, 1.25), b and a and b / a, 1.25)
		local c = runSeconds(newPlayer(40))
		flag("run_stamina_3_stars", type(a) == "number" and close(c / a, 1.15), c and a and c / a, 1.15)
	end)

	section("world2_awakening", function()
		if not W2 then
			return
		end
		-- Awakening spends Copies (4.47); the Copies star follows the Copies left; the two kinds stack
		local p = newPlayer(40)
		GachaService.Awaken(p, slow) -- costs 1: 39 left
		flag("w2_awaken_drops_copy_star", GachaService.CopyStars(p, slow) == 2 and GachaService.Stars(p, slow) == 1)
		flag(
			"w2_row_stacks",
			close(p:GetAttribute("TeamStamina1"), row(p, 2)),
			p:GetAttribute("TeamStamina1"),
			row(p, 2)
		)
	end)

	for _, inst in cleanup do
		pcall(function()
			inst:Destroy()
		end)
	end
	return r
end

-- The Details texts and star glyphs (docs/STARS_SPEC.md 3, proposed). The drawn stars: Studio ui_stars.
function Tests.stars_ui()
	local r, flag = H.report("stars_ui")
	local S = H.module(Shared, "StarConfig")
	flag("config_module", S ~= nil)
	if not S then
		return r
	end
	local cases = {
		{ 0, "Stars: 0 (+0% Stamina) · 5 more Copies to 1★" },
		{ 4, "Stars: 0 (+0% Stamina) · 1 more Copy to 1★" },
		{ 5, "Stars: 1 (+5% Stamina) · 10 more Copies to 2★" },
		{ 39, "Stars: 2 (+10% Stamina) · 1 more Copy to 3★" },
		{ 249, "Stars: 4 (+20% Stamina) · 1 more Copy to 5★" },
		{ 250, "Stars: 5 (+25% Stamina) · max" },
		{ 1000, "Stars: 5 (+25% Stamina) · max" },
	}
	for _, c in cases do
		local got = type(S.DetailsText) == "function" and S.DetailsText(c[1])
		flag("details_" .. c[1], got == c[2], got, c[2])
	end
	flag("details_nil", type(S.DetailsText) == "function" and S.DetailsText(nil) == S.DetailsText(0))
	flag("glyphs_0_empty", type(S.Glyphs) == "function" and S.Glyphs(0) == "")
	flag("glyphs_3", type(S.Glyphs) == "function" and S.Glyphs(3) == "★★★")
	flag("glyphs_clamped", type(S.Glyphs) == "function" and S.Glyphs(9) == "★★★★★")
	local more, star = S.NextNeed(15)
	flag("next_need_15", more == 25 and star == 3, more, 25)
	flag("next_need_max_nil", S.NextNeed(250) == nil)
	return r
end

return Tests
