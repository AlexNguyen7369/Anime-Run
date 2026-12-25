--!nonstrict
-- UI compatibility checks, run on the client by UiTestHarness. Owned by ui-test-writer.
-- Result shape matches Server/ServerTest: { scenario, pass, checks = { { name, value, limit, pass } } }.
--
-- Geometry is in SCREEN pixels: (0, 0) is the window's top-left corner, the top-bar inset included.
-- "current" uses the engine's AbsolutePosition/AbsoluteSize; the other UiSpec.Viewports are solved with the same
-- layout rules (see simRect), and the solver is checked against the engine on the current viewport.
-- Nothing here fires a gameplay remote; panels, scroll positions and attributes touched are restored.

-- Constants and single-use helpers live in one table: the main chunk must stay well under Luau's 200-local limit
-- (tools/lune/uitest_locals_check caps it), or the module fails to compile and every UI row hangs.
local K = {}

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
K.SoundService = game:GetService("SoundService")
local TextChatService = game:GetService("TextChatService")
local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")
K.Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local UiSpec = require(script.Parent:WaitForChild("UiSpec"))
local ClickRemotes = require(script.Parent:WaitForChild("ClickRemotes"))
local UiResponsive = require(script.Parent:WaitForChild("UiResponsive"))
K.UiLegacyControls = require(script.Parent:WaitForChild("UiLegacyControls"))
local UiDuel = require(script.Parent:WaitForChild("UiDuel"))
local UiBoostsRebirth = require(script.Parent:WaitForChild("UiBoostsRebirth"))
local UiShopMarket = require(script.Parent:WaitForChild("UiShopMarket"))
local FX = {} -- frame-model helpers in one table: UiScenarios is near Luau's 200 local limit
-- UiSpec.Theme.FontFamilies: a TextLabel's FontFace family holds one of the accepted names
-- gui: the ScreenGui name, for UiSpec.Theme.GuiFontFamilies[gui] (optional)
function FX.themeFont(family, gui)
	for _, name in UiSpec.Theme.FontFamilies do
		if string.find(family, name, 1, true) then
			return true
		end
	end
	for _, name in gui and UiSpec.Theme.GuiFontFamilies[gui] or {} do
		if string.find(family, name, 1, true) then
			return true
		end
	end
	return false
end
FX.AnimeSkin = require(script.Parent.Parent:WaitForChild("AnimeSkin"))
local Shared = ReplicatedStorage:WaitForChild("Shared")
local HudFormat = require(Shared:WaitForChild("HudFormat"))
local CharacterCatalog = require(Shared:WaitForChild("CharacterCatalog"))
local GachaConfig = require(Shared:WaitForChild("GachaConfig"))
local NpcConfig = require(Shared:WaitForChild("NpcConfig"))
K.WeatherConfig = require(Shared:WaitForChild("WeatherConfig"))
local QuestConfig = require(Shared:WaitForChild("QuestConfig"))
local TrackBuilder = require(Shared:WaitForChild("TrackBuilder"))
K.TrackRegistry = require(Shared:WaitForChild("TrackRegistry"))
K.LeaderboardConfig = require(Shared:WaitForChild("LeaderboardConfig"))
K.UpgradeTree = require(Shared:WaitForChild("UpgradeTree"))
K.RaceProgressMap = require(Shared:WaitForChild("RaceProgressMap"))
local RaceConfig = require(Shared:WaitForChild("RaceConfig"))

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

-- Shared/RollAnimConfig (docs/ROLL_ANIMATION_SPEC.md), read live. While it is missing, the contract's values
-- (UiSpec.RollAnim.Fallback) keep the other checks computable and roll_anim_config_present fails.
local animModule = nil
local function anim()
	if animModule == nil then
		local m = Shared:FindFirstChild(UiSpec.RollAnim.Module)
		if m and m:IsA("ModuleScript") then
			local ok, cfg = pcall(require, m)
			if ok and type(cfg) == "table" then
				animModule = cfg
			end
		end
	end
	return animModule
end

local function animNum(name)
	local cfg = anim()
	local v = cfg and cfg[name]
	if type(v) ~= "number" then
		v = UiSpec.RollAnim.Fallback[name]
	end
	return v
end

local function holdFor(rarity)
	local cfg = anim()
	if cfg and type(cfg.Hold) == "function" then
		local ok, v = pcall(cfg.Hold, rarity)
		if ok and type(v) == "number" then
			return v
		end
	end
	local h = UiSpec.RollAnim.Fallback.HOLD
	return h[rarity] or h.Common
end

-- One roll's length: TimeScale(interval) x (POP + SPIN + LAND + Hold(rarity) + EXIT) (+ 2 x SWITCH when emphasized).
-- TimeScale(interval) = min(1, interval / FIT_INTERVAL); no interval = the base ROLL_INTERVAL.
local function durationFor(rarity, emphasized, interval)
	local d = animNum("POP") + animNum("SPIN") + animNum("LAND") + holdFor(rarity) + animNum("EXIT")
	d *= math.min(1, (interval or GachaConfig.ROLL_INTERVAL) / animNum("FIT_INTERVAL"))
	if emphasized then
		d += 2 * animNum("SWITCH")
	end
	return d
end

local UiScenarios = {}

UiScenarios.Names = {
	"ui_client_rendering",
	-- Core c3 (owner 2026-11-04): every model's animated run with aura and trail. About 3 minutes. Before any scenario
	-- asks for auto racing, so no real run is banking while it watches.
	"ui_run_visual",
	"ui_inventory",
	"ui_legacy_controls",
	"ui_pulse_hold", -- the pulse hold ui_layout measures under (UiPulseHold; UiSpec.TransientScales)
	"ui_layout",
	"ui_hitboxes",
	"ui_buttons",
	"ui_motion",
	-- docs/HUD_LAYOUT_SPEC.md section 7 (owner 2026-10-26): UiAccessibility. ui_reduced_motion waits for one auto roll.
	"ui_reduced_motion",
	-- docs/HUD_LAYOUT_SPEC.md section 10 (owner 2026-10-27): UiMotion presets land at once while reduced
	"ui_motion_reduced",
	-- design doc 4.46: the Scroll Dojo handscroll unrolls from its centre; reduced it fades
	"ui_handscroll",
	-- design doc 4.20 (commit c80e4de): REDUCED EFFECTS starts on for low graphics levels and small touch-only screens
	"ui_reduce_effects_default",
	-- design doc 4.33, docs/UI_FEEDBACK_SPEC.md: cue sounds, the sound ledger, Slam / Impact / Burst / Fly / Fill, UiFx
	"ui_feedback",
	-- retired: ui_speed_float (no Speed stat, design doc 4.13, owner 2026-11-01)
	"ui_safe_insets",
	"ui_panel_focus",
	"ui_hud",
	-- retired: ui_speed_dial, the speedometer (design doc 4.13, owner 2026-11-01)
	-- docs/WORLD_REDESIGN_SPEC.md section 2 (owner 2026-10-28): the visible runner moves smoothly (main run races)
	"ui_runner_smooth",
	-- docs/WORLD_REDESIGN_SPEC.md section 2, owner 2026-10-29: the camera follows the visible runner while racing (main run races)
	"ui_camera_follows_runner",
	"ui_theme",
	"ui_index",
	"ui_stats",
	"ui_settings_profile",
	"ui_toast",
	"ui_rolls",
	"ui_roll_anim",
	"ui_showcase",
	"ui_loser",
	-- Enemy showdown banners (design doc 4.28): its own fake events through UiTestSetup, after the loser screen's
	"ui_showdown",
	-- Defeated Enemies page (design doc 4.29): structure here; both tile kinds and times after defeated_states
	-- (UiSpec.Progression.FixtureChecks)
	"ui_defeated",
	-- Racing part (win pads, NPC label) here; the hub part is ui_plaza_on_foot, in the on_foot fixture run
	-- (UiSpec.Progression.FixtureChecks: StreamingEnabled streams the hub out while the main run races)
	"ui_billboards",
	"ui_panels",
	"ui_shared_frames", -- UiContracts: reused Header children not duplicated or left covering (L20b: in no list since the fork)
	"ui_race_progress_map", -- UiRaceProgressMap's isolated map (L20b: reached by nothing since the fork)
	"ui_upgrades",
	"ui_upgrades_trim", -- design doc 4.46 "neon dojo trim" (2026-12-08): ink and gold, states apart, layout kept
	"ui_fix_pass", -- the UI fix pass (owner picks 2026-12-08: phone band, gift pills; lead 2026-12-08, proposed: owned cards, switching, bosses fit, tree column)
	"ui_progression_layout",
	"ui_progression_hud",
	"ui_rebirth",
	"ui_daily_boosts",
	"ui_daily_cards", -- UiContracts: seven reward cards and their states (L20b: in no list since the fork)
	"ui_shop",
	"ui_gift_cards", -- UiContracts: the Shop's gift cards (L20b: in no list since the fork)
	"ui_market",
	"ui_cosmetic_art", -- UiContracts: 5 trails + 3 auras, each its own icon (L20b: in no list since the fork)
	-- Backpack Characters tab and runner-rig icons (UiContracts; owner 2026-10-20, Cars -> Characters and car models
	-- -> runner rigs per docs/WORLD_REDESIGN_SPEC.md section 2, owner 2026-10-29)
	"ui_backpack_characters",
	-- The Team button and Team panel (UiTeam; design doc 4.40, owner 2026-11-12): team selection left the Backpack
	"ui_team",
	-- Summon button, minibar, plaza prompts, transition and input lock (UiTeam; design doc 4.45, owner 2026-11-17)
	"ui_entry_points",
	"ui_starter_pick", -- UiContracts; design doc 4.21: structure only, the test never picks
	"ui_character_icons",
	"ui_catalog_manifest", -- UiContracts: CHARACTER_GACHA_SPEC "Launch cast" Index tiles (L20b: in no list since the fork)
	-- Sidekick art, Details odds, Gem icons, Index page (UiSidekicks; design doc 4.36, 4.37)
	"ui_sidekicks",
	-- Backpack Relics tab (UiRelics; design doc 4.38)
	"ui_relics",
	-- The full bag's red text (UiBoostsRebirth; design doc 4.41)
	"ui_bag_full",
	-- no player-facing "car" wording anywhere in the game's GUIs (docs/WORLD_REDESIGN_SPEC.md section 1)
	"ui_no_car_wording",
	-- At rest here (no duel message yet); after each duel_* server fixture it runs again through
	-- UiSpec.Duel.FixtureChecks (UiTestScenario) and judges that message.
	"ui_duel",
	-- Boss event UI (UiBossEvent; design doc 4.37). After ui_duel: it sends a real Duel message, and ui_duel's at-rest run
	-- wants none before it.
	"ui_boss",
	-- The Dodge bar (UiBossEvent; docs/BOSS_EVENT_SPEC.md "Dodge bar")
	"ui_boss_dodge",
	-- The live boss and its effects (UiBossVfx; docs/BOSS_EVENT_SPEC.md "Boss and attacks")
	"ui_boss_vfx",
	"ui_boss_raga_arena", -- his arena B as late meshes (owner 2026-11-30)
	"ui_boss_raga_arena_standins", -- arena B with no upload: stand-ins
	"ui_boss_raga_lighting", -- arena B: Phase 1 sunset, Phase 2 no-red grade
	-- The paid spawn's buttons and Details (UiBossPaid; docs/BOSS_EVENT_SPEC.md "Paid spawn")
	"ui_boss_paid",
	-- Phase 2's presentation and the rewards popup (UiBossPhase2; docs/BOSS_EVENT_SPEC.md "Phase 2", "Rewards")
	"ui_boss_phase2",
	"ui_boss_rewards",
	-- The Elf Mage (UiBossMage; design doc 4.37 "Second boss", BOSS_EVENT_SPEC "The Elf Mage")
	"ui_boss_mage",
	"ui_boss_mage_dodge",
	"ui_boss_osu",
	"ui_boss_mage_rewards",
	"ui_boss_mage_vfx",
	"ui_boss_mage_arena", -- her colosseum C from late meshes (owner 2026-11-30)
	"ui_boss_mage_arena_standins", -- C with no upload: stand-ins (owner 2026-11-30)
	"ui_boss_mage_arena_glow", -- C's glow: strike dim and REDUCED EFFECTS (owner 2026-11-30)
	"ui_boss_mage_arena_lights_reduced", -- C's real lights off under REDUCED EFFECTS, back live (owner 2026-11-30)
	"ui_boss_mage_rig", -- the jointed rig playing lightning (task a4-mage)
	-- The Stone Golem's bar and the Bosses cards (UiBossMage; BOSS_EVENT_SPEC "The Elf Mage", "Bosses cards")
	"ui_boss_golem",
	"ui_boss_cards",
	-- The Golden King (UiBossKing; design doc 4.37 "Third boss", BOSS_EVENT_SPEC "The Golden King")
	"ui_boss_king",
	"ui_boss_king_rig", -- the jointed rig playing enuma (task a1-bake)
	"ui_boss_king_dodge",
	"ui_boss_fortified",
	"ui_boss_king_arena", -- his own arena (task a8-arena)
	"ui_boss_king_arena_standins", -- A3 with no upload: stand-ins (owner 2026-11-29)
	"ui_boss_king_halo", -- A3 halo off under REDUCED EFFECTS (owner 2026-11-29)
	"ui_boss_king_rewards",
	"ui_boss_king_vfx",
	-- The arena-wide impact layer and the runners' lighter auras in the event (UiBossImpact; BOSS_EVENT_SPEC "Animation rework")
	"ui_boss_impact",
	"ui_event_auras",
	-- Sidekick followers (UiSidekickFollow; design doc 4.36, SIDEKICK_SPEC "Display"). It stops a real run, and puts it back
	"ui_sidekick_follow",
	-- Sidekick attacks at the boss (UiSidekickAttack; docs/BOSS_EVENT_SPEC.md "Boss and attacks"). Same fixture, fake BossHits batches
	"ui_sidekick_attack",
	-- Sidekick tutorial (UiSidekickTutorial; design doc 4.36). It stops a real run, and puts it back
	"ui_sidekick_tutorial",
	-- retired: ui_offline_welcome / ui_offline_zero / ui_offline_double (design doc 4.19, owner 2026-11-03)
	"ui_weather",
	"ui_late_models", -- another world's model arriving after Ready (UiLateModels; docs/OWNER_QUESTIONS.md "2026-11-24 w2-cast in game" item 1 (proposed))
	-- World label, travel toast and the World 2 welcome (UiWorld2; docs/WORLD2_SPEC.md "World HUD", "Welcome")
	"ui_world_label",
	"ui_world2_welcome",
	-- UI fix pass (UiFixHud; lead 2026-12-08, proposed; the floor is the design doc's "Nothing under 13 px"): the 13 px text floor, Rebirth clipping, quest in-progress label
	"ui_fix_text_floor",
	"ui_fix_rebirth_clip",
	"ui_fix_quest_in_progress",
	"ui_fix_run_lane",
	"ui_fix_team_seconds",
	"ui_fix_rebirth_bar",
	"ui_fix_footer_plate", -- the footer text inside its lacquer plate at rebirth 9, 10, 20 (lead 2026-12-09)
	"ui_neon_trim", -- the HUD recolour: lacquer, gold rim, glow, Turbo fill, alert badges (UiNeonTrim; design doc 4.46 "Neon dojo trim")
	"ui_ascension", -- the ASCEND tab, view, confirm, profile title and rank glow (UiAscension; design doc 4.52, ASCENSION_SPEC 9)
	"ui_ascension_phone", -- the same view at a phone-height game view (run there; it reports phone_view otherwise)
	"ui_stars", -- Copies stars on the Index card, Backpack card and Team slot (UiStars; design doc 4.53, STARS_SPEC 3)
	"ui_squad_chip", -- the Squad Bonus chip, toast and Details line (UiSquad; design doc 4.50, docs/SQUAD_BONUS_SPEC.md)
	"ui_relay_run", -- relay in-run client: LEG banner, hand-off flash, spectator camera, no ghost, result card (UiRelayRun; design doc 4.57, RELAY_SPEC 2, 6)
	"ui_relay_run_phone", -- the same at a phone-height game view (run there; it reports phone_viewport otherwise)
	"ui_relay_lobby", -- the relay start-pad prompt, panel, strip, picker, accept card and toasts (UiRelayLobby; design doc 4.57, RELAY_SPEC 7)
	"ui_ghost_race", -- the ghost runner, its GHOST toggle and the NEW BEST toast (UiGhostRace; design doc 4.54, docs/GHOST_RACE_SPEC.md)
	"ui_boss_gate", -- the gate's look and its prompt, closed and open (UiBossGate; WORLD_REDESIGN_SPEC 4.2)
	"ui_boss_guide", -- Gojio's conversation at the boss gate (UiBossGuide; docs/BOSS_GUIDE_SPEC.md)
	-- Plaza portal motion: World Portal, Race Start and Boss Gate (UiPortalMotion; design doc 4.48, docs/PORTAL_MOTION_SPEC.md)
	"ui_portal_motion",
	"ui_hud_look_by_world", -- both worlds: 4.40 HUD, no option A dressing; panels keep the handscroll (design doc 4.46 "HUD look")
	-- Load guards and cooldowns on the data remotes (bb96973, D7 and D8). Fixture data_loading, restored at once
	"ui_remote_guards",
	-- Last: its server setup (emphasized_next) takes the characters away until the emphasized roll happened
	"ui_roll_emphasized",
}

local TOL = UiSpec.Tolerance
K.STATES = {
	{ Name = "rest", Open = {} },
	{ Name = "index_open", Open = { "RacerIndex/Panel" } },
	{ Name = "stats_open", Open = { "RacerStats/Panel" } },
	{ Name = "settings_open", Open = { "RacerSettings/Panel" } },
	{ Name = "rebirth_open", Open = { "RacerRebirth/Panel" } },
	{ Name = "upgrades_open", Open = { "RacerUpgrades/Panel" } },
	{ Name = "backpack_open", Open = { "RacerBackpack/Panel" } },
	{ Name = "shop_open", Open = { "ShopUi/Backdrop" } },
	{ Name = "market_open", Open = { "MarketUi/Backdrop" } },
	{ Name = "daily_boosts_open", Open = { "DailyBoosts/ModalBackdrop" } },
	{ Name = "duel_pick_open", Open = { "DuelUi/PickPanel" } },
	{ Name = "duel_invite_open", Open = { "DuelUi/InvitePanel" } },
	-- Two panels open at once is NOT a reachable state: ui_panels proves the panels are mutually exclusive
	-- through the real mechanism (PanelSwitch) and the Clicks open_*_while_*_open prove it through the buttons.
	-- If exclusivity ever breaks, ui_panels fails, and this state must be added back here.
}
-- Layout objects the solver does not model (UIListLayout, UIGridLayout and UIPadding are solved in simRect; a
-- UIAspectRatioConstraint named AnimeAspect on a UiSpec.BandPanels panel, the duel panels among them, is solved in
-- UiShopMarket.BandFit).
K.UNSUPPORTED_LAYOUT = {
	UIAspectRatioConstraint = true,
	UIScale = true,
	UIPageLayout = true,
	UITableLayout = true,
	UIFlexItem = true,
}
-- The Team's ids in slot order: slot 1 is what the Index's IN TEAM shows (design doc 4.2, UI audit A14).
function K.teamIds()
	return string.split(player:GetAttribute("Team") or "", ",")
end
K.UiMotion = require(script.Parent.Parent:WaitForChild("UiMotion"))
local legacyObserver = nil

---------------------------------------------------------------------------------------------------------------
-- Results

local function newResult(name)
	return { scenario = name, pass = true, checks = {} }
end

local function check(res, name, value, limit, ok)
	-- Check names use snake_case, matching the server harness.
	name = string.lower((string.gsub(name, "[^%w_]", "_")))
	if type(value) == "number" then
		value = math.floor(value * 1000 + 0.5) / 1000
	elseif value == nil then
		value = "nil"
	elseif type(value) ~= "string" and type(value) ~= "boolean" then
		value = tostring(value)
	end
	if limit == nil then
		limit = "nil"
	elseif type(limit) ~= "number" and type(limit) ~= "string" and type(limit) ~= "boolean" then
		limit = tostring(limit)
	end
	ok = ok == true
	table.insert(res.checks, { name = name, value = value, limit = limit, pass = ok })
	if not ok then
		res.pass = false
	end
end

-- One aggregated check: pass when `offenders` is empty; the value lists them (capped so the JSON stays short).
local function checkList(res, name, offenders)
	local shown = {}
	for i = 1, math.min(#offenders, 8) do
		shown[i] = offenders[i]
	end
	local value = #offenders == 0 and "none" or table.concat(shown, "; ")
	if #offenders > 8 then
		value ..= ("; ... +%d more"):format(#offenders - 8)
	end
	check(res, name, value, "none", #offenders == 0)
end

-- Server states a full run sets up itself (BUGS.md ui-full-run-missing-states, fixed): UiScenarios.Run asks
-- UiTestSetup (RemoteFunction ReplicatedStorage.UiTestSetupRequest, Studio only) for these before the scenario;
-- UiScenarios.RestoreSetups puts them back after the run. lose_event and emphasized_next are asked for inside
-- ui_loser / ui_roll_emphasized, at the moment they wait for the event.
UiScenarios.Needs = {
	ui_reduced_motion = { "auto_roll_on" },
	ui_run_visual = { "run_visual" },
	ui_event_auras = { "run_visual" },
	ui_runner_smooth = { "auto_racing" },
	ui_camera_follows_runner = { "auto_racing" },
	ui_toast = { "auto_racing", "auto_roll_on" },
	ui_rolls = { "auto_roll_on" },
	ui_roll_anim = { "auto_roll_on", "turbo_next" }, -- section 2 judges a turbo roll on the compact roll
	ui_billboards = { "auto_racing" }, -- the main run judges the racing part (win pads, NPC label)
	ui_roll_emphasized = { "auto_roll_on" },
	-- hud_unlock (49bc653): Summon, the Bosses button and the Bag's Sidekicks / Relics tabs show from rebirth 1 (c80e4de,
	-- design doc 4.36); these scenarios judge them, and the saved test player may be below it.
	ui_sidekicks = { "hud_unlock", "sidekick_states" },
	ui_entry_points = { "hud_unlock" },
	ui_backpack_characters = { "hud_unlock" },
	-- auto_roll_on: a fresh save is still in the roll tutorial (AutoRoll off, 0 rolls), which hides the Team button
	-- (BossEventUi tutorialActive); the wrapper below waits for the first roll. RestoreSetups puts AutoRoll back.
	ui_team = { "hud_unlock", "auto_roll_on" },
	ui_panels = { "hud_unlock" },
	ui_relics = { "relic_states" },
	-- audit 2026-11-29 T-17: ui_buttons judges the Summon tile, hidden below rebirth 1 (the "Summon tile at rebirth 0" red)
	ui_buttons = { "hud_unlock" },
	ui_boss_guide = { "quiet", "hud_unlock" }, -- he talks from rebirth 1; auto-rolls and runs move what grants_nothing watches
	ui_bag_full = { "auto_roll_on" },
	-- An undiscovered tile needs an unowned character: the reused test save can own them all (full_run5)
	ui_index = { "index_states" },
	-- docs/BUGS.md first-tag-in-camera-on-avatar: an auto run on a Team of two modelled characters, slot 1 tiring in 2 s
	ui_tagin_primarypart = { "tagin_primarypart" },
	-- The minibar row with three members (OpenTeam's padding is judged against its drawn circles; team_full, FillTeam)
	ui_hitboxes = { "team_full" },
	-- Money at twice the first rebirth's cost, so its met and unmet fills hold on any save (UiTestSetup rebirth_fill)
	ui_fix_rebirth_bar = { "rebirth_fill" },
	-- Remotes.Ascend intercepted (nothing really Ascends); a shown runner of this player carries the rank glow
	ui_ascension = { "ascend_spy", "auto_racing" },
	ui_ascension_phone = { "ascend_spy" },
}
-- Put back right after the scenario that asked (RestoreSetups runs only at the end of a full run), so later scenarios
-- see the saved RebirthLevel again.
-- audit 2026-11-29 T-32: auto_racing and auto_roll_on too, so the scenarios after ui_runner_smooth do not all run while
-- racing and rolling (UiTestSetup restore:auto_racing / restore:auto_roll_on put back what the player had).
FX.RESTORE_AFTER = {
	hud_unlock = true,
	team_full = true,
	index_states = true,
	tagin_primarypart = true,
	quiet = true,
	auto_racing = true,
	auto_roll_on = true,
	rebirth_fill = true,
	ascend_spy = true,
}
UiScenarios.Applied = {} -- setup id -> true once asked for (restored by RestoreSetups)
-- The attribute each state shows on the LocalPlayer once it holds (waited for after the request)
UiScenarios.SetupAttr = { auto_racing = "AutoRacing", auto_roll_on = "AutoRoll", no_passes = "UiTestNoPasses" }
UiScenarios.SETUP_WAIT = 10 -- s for a requested state to replicate

-- Asks the server for setup `id` for this player. Returns ok, error.
function UiScenarios.RequestSetup(id)
	local rf = ReplicatedStorage:FindFirstChild("UiTestSetupRequest")
	if not (rf and rf:IsA("RemoteFunction")) then
		return false, "no ReplicatedStorage.UiTestSetupRequest"
	end
	local okCall, ok, err = pcall(rf.InvokeServer, rf, id)
	if not (okCall and ok) then
		return false, tostring(okCall and err or ok)
	end
	UiScenarios.Applied[id] = true
	local name = UiScenarios.SetupAttr[id]
	local deadline = os.clock() + UiScenarios.SETUP_WAIT
	while name and player:GetAttribute(name) ~= true and os.clock() < deadline do
		task.wait(0.1)
	end
	return true
end

function UiScenarios.RestoreSetups()
	for id in UiScenarios.Applied do
		local rf = ReplicatedStorage:FindFirstChild("UiTestSetupRequest")
		if rf and rf:IsA("RemoteFunction") then
			pcall(rf.InvokeServer, rf, "restore:" .. id)
		end
	end
	table.clear(UiScenarios.Applied)
end

local function stateMissing(res, name, setupId, why)
	check(res, name, "state_missing:" .. setupId .. (why and (" (" .. why .. ")") or ""), "present", false)
end

---------------------------------------------------------------------------------------------------------------
-- Instances

-- "**" (UiSpec: any number of child names) searches depth-first; the first match wins (names are unique there).
local function findFrom(node, parts, i)
	if i > #parts then
		return node
	end
	if parts[i] == "**" then
		local found = findFrom(node, parts, i + 1)
		if found then
			return found
		end
		for _, child in node:GetChildren() do
			found = findFrom(child, parts, i)
			if found then
				return found
			end
		end
		return nil
	end
	local child = node:FindFirstChild(parts[i])
	return child and findFrom(child, parts, i + 1)
end

local function findPath(path)
	if string.find(path, "**", 1, true) then
		local parts = {}
		for part in string.gmatch(path, "[^/]+") do
			table.insert(parts, part)
		end
		return findFrom(playerGui, parts, 1)
	end
	local node = playerGui
	for part in string.gmatch(path, "[^/]+") do
		if not node then
			return nil
		end
		node = node:FindFirstChild(part)
	end
	return node
end

local function pathOf(obj)
	local parts = {}
	local node = obj
	while node and node ~= playerGui and node ~= game do
		table.insert(parts, 1, node.Name)
		node = node.Parent
	end
	return table.concat(parts, "/")
end

local function splitPath(path)
	local parts = {}
	for part in string.gmatch(path, "[^/]+") do
		table.insert(parts, part)
	end
	return parts
end

-- "Panel/Grid/*/Equip" matches "Panel/Grid/leaf_copycat/Equip"; "{token}" segments in click paths count as "*".
-- "**" matches any number of segments (zero or more).
local function matchFrom(a, i, b, j)
	if i > #a then
		return j > #b
	end
	local seg = a[i]
	if seg == "**" then
		for k = j, #b + 1 do
			if matchFrom(a, i + 1, b, k) then
				return true
			end
		end
		return false
	end
	if j > #b then
		return false
	end
	if seg ~= "*" and not string.match(seg, "^{.*}$") and seg ~= b[j] then
		return false
	end
	return matchFrom(a, i + 1, b, j + 1)
end

local function pathMatches(pattern, path)
	return matchFrom(splitPath(pattern), 1, splitPath(path), 1)
end

local function guiOf(obj)
	if obj:IsA("LayerCollector") then
		return obj
	end
	return obj:FindFirstAncestorWhichIsA("LayerCollector")
end

-- Shown on screen: every GuiObject up to the ScreenGui is Visible and the ScreenGui is Enabled.
local function effectivelyVisible(obj)
	local node = obj
	while node and node ~= playerGui do
		if node:IsA("GuiObject") and not node.Visible then
			return false
		end
		if node:IsA("LayerCollector") then
			return node.Enabled
		end
		node = node.Parent
	end
	return false
end

-- Takes clicks: any GuiButton (Active or not, it still sinks the click) or any other Active GuiObject.
local function swallows(obj)
	return obj:IsA("GuiButton") or obj:IsA("TextBox") or (obj:IsA("GuiObject") and obj.Active)
end

local function declaredGuis()
	local names = {}
	for name in UiSpec.Guis do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

local function allPanels()
	local list = {}
	for _, guiName in declaredGuis() do
		for _, p in UiSpec.Guis[guiName].Panels or {} do
			table.insert(list, guiName .. "/" .. p)
		end
	end
	return list
end

local function buttonsIn(root)
	local list = {}
	if root then
		for _, d in root:GetDescendants() do
			if d:IsA("GuiButton") then
				table.insert(list, d)
			end
		end
	end
	table.sort(list, function(a, b)
		return pathOf(a) < pathOf(b)
	end)
	return list
end

local function allButtons()
	local list = {}
	for _, guiName in declaredGuis() do
		for _, b in buttonsIn(playerGui:FindFirstChild(guiName)) do
			table.insert(list, b)
		end
	end
	return list
end

-- Waits for one rendered frame, but never longer than `timeout` seconds (Heartbeat keeps running on a client
-- that does not render, e.g. a minimised window). Returns true if a frame was rendered. After one timeout the
-- client is marked as not rendering and later waits only give it a short chance, so the run always finishes;
-- the ui_client_rendering check reports it.
K.RENDER_TIMEOUT = 3
local notRendering = false

local function renderFrame(timeout)
	local fired = false
	local conn = RunService.RenderStepped:Connect(function()
		fired = true
	end)
	local deadline = os.clock() + (timeout or (notRendering and 0.1 or K.RENDER_TIMEOUT))
	while not fired and os.clock() < deadline do
		RunService.Heartbeat:Wait()
	end
	conn:Disconnect()
	if not fired then
		notRendering = true
	end
	return fired
end

local function frames(n)
	for _ = 1, n or 2 do
		renderFrame()
	end
end

local function panelSwitch()
	local module = script.Parent.Parent:FindFirstChild(UiSpec.PanelSwitch.Module)
	if not (module and module:IsA("ModuleScript")) then
		return nil
	end
	local ok, switch = pcall(require, module)
	return ok and switch or nil
end

-- Waits up to UiSpec.Waits.PanelClose for every object to be Visible = false (a panel's close motion, design doc
-- 4.20). Returns at once when none is visible; the caller still asserts.
local function waitHidden(objects)
	local deadline = os.clock() + UiSpec.Waits.PanelClose
	while os.clock() < deadline do
		local any = false
		for _, o in objects do
			any = any or o.Visible
		end
		if not any then
			return
		end
		task.wait()
	end
end

local function applyPanelState(open)
	local switch = panelSwitch()
	local closed = {}
	for _, path in allPanels() do
		local object = findPath(path)
		local name = UiSpec.PanelSwitch.Names[path]
		if object and object:IsA("GuiObject") then
			if switch and name and type(switch.Close) == "function" then
				switch.Close(name)
			else
				object.Visible = false
			end
			table.insert(closed, object)
		end
	end
	waitHidden(closed)
	-- Every panel in `open` was just closed, so each one shown here replays its open motion: count them
	local reopened = 0
	for _, path in open do
		local object = findPath(path)
		local name = UiSpec.PanelSwitch.Names[path]
		if object and object:IsA("GuiObject") then
			if switch and name and type(switch.Toggle) == "function" and not object.Visible then
				switch.Toggle(name)
				reopened += 1
			elseif not (switch and name) then
				object.Visible = true
				reopened += 1
			end
		end
	end
	return reopened
end

-- A (re)opened panel animates in (UiMotion, HUD spec section 10; the handscroll unroll and ink-in): measure it once
-- settled, unless reduced. A panel that was already open counts too: applyPanelState closed and reopened it.
local function settleOpened(reopened)
	if reopened > 0 and not (GuiService.ReducedMotionEnabled or player:GetAttribute("ReduceEffects") == true) then
		task.wait(UiSpec.Waits.PanelMotion)
		frames(1)
	end
end

-- Forces exactly the panels in `open` through PanelSwitch. Directly assigning
-- Visible=true is intentionally rejected by PanelSwitch for unrequested shows.
local function setPanels(open)
	local savedOpen = {}
	for _, p in allPanels() do
		local o = findPath(p)
		if o and o.Visible then
			table.insert(savedOpen, p)
		end
	end
	local reopened = applyPanelState(open)
	frames(2)
	settleOpened(reopened)
	return function()
		local back = applyPanelState(savedOpen)
		frames(1)
		settleOpened(back) -- the next measurement must never start inside a reopen
	end
end

local function preparePanels(prep)
	local wanted = {}
	for _, path in allPanels() do
		local object = findPath(path)
		if object and object.Visible and not table.find(prep.Closed or {}, path) then
			table.insert(wanted, path)
		end
	end
	for _, path in prep.Open or {} do
		if not table.find(wanted, path) then
			table.insert(wanted, path)
		end
	end
	return setPanels(wanted)
end

-- The part of a declared panel that is the panel for geometry: the panel itself, or its UiSpec.PanelBody child when
-- the toggled Frame is only a see-through, click-through dimmer.
local function panelBody(path)
	local panel = findPath(path)
	local body = UiSpec.PanelBody[path]
	return panel and body and panel:FindFirstChild(body) or panel
end

---------------------------------------------------------------------------------------------------------------
-- Geometry

local function R(x, y, w, h)
	return { x = x, y = y, w = w, h = h }
end

local function rstr(r)
	local function n(v)
		return math.floor(v + 0.5)
	end
	return ("(%d,%d %dx%d)"):format(n(r.x), n(r.y), n(r.w), n(r.h))
end

local function intersects(a, b)
	local ox = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
	local oy = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
	return ox > TOL and oy > TOL
end

local function contains(outer, inner)
	return inner.x >= outer.x - TOL
		and inner.y >= outer.y - TOL
		and inner.x + inner.w <= outer.x + outer.w + TOL
		and inner.y + inner.h <= outer.y + outer.h + TOL
end

local function intersection(a, b)
	local x1, y1 = math.max(a.x, b.x), math.max(a.y, b.y)
	local x2, y2 = math.min(a.x + a.w, b.x + b.w), math.min(a.y + a.h, b.y + b.h)
	if x2 <= x1 or y2 <= y1 then
		return nil
	end
	return R(x1, y1, x2 - x1, y2 - y1)
end

function K.union(a, b)
	if not a then
		return b
	end
	if not b then
		return a
	end
	local x1, y1 = math.min(a.x, b.x), math.min(a.y, b.y)
	local x2, y2 = math.max(a.x + a.w, b.x + b.w), math.max(a.y + a.h, b.y + b.h)
	return R(x1, y1, x2 - x1, y2 - y1)
end

local function centre(r)
	return r.x + r.w / 2, r.y + r.h / 2
end

local function inset()
	local tl, br = GuiService:GetGuiInset()
	return tl, br
end

-- The screen size the engine lays the UI out in. A camera that has not rendered yet (a freshly created or swapped
-- CurrentCamera) reports ViewportSize (1, 1); then the screen comes from an IgnoreGuiInset ScreenGui, whose
-- AbsoluteSize is the whole screen. (A (1, 1) viewport made the enlarged card's model a 1-px rect.)
local function viewport()
	local cam = Workspace.CurrentCamera
	local size = cam and cam.ViewportSize
	if size and size.X > 1 and size.Y > 1 then
		return size
	end
	for _, g in playerGui:GetChildren() do
		if g:IsA("ScreenGui") and g.IgnoreGuiInset and g.AbsoluteSize.X > 1 and g.AbsoluteSize.Y > 1 then
			return g.AbsoluteSize
		end
	end
	return size or Vector2.new(0, 0)
end

-- The ScreenGui's drawing area in screen pixels: below the top bar unless IgnoreGuiInset.
local function rootRect(gui, vp)
	local tl, br = inset()
	if gui:IsA("ScreenGui") and not gui.IgnoreGuiInset then
		return R(tl.X, tl.Y, vp.X - tl.X - br.X, vp.Y - tl.Y - br.Y)
	end
	return R(0, 0, vp.X, vp.Y)
end

-- Engine rectangle in screen pixels. AbsolutePosition is measured from the top-left of the area BELOW the top bar
-- for every ScreenGui (an IgnoreGuiInset gui's top edge reads -inset), the same space GetGuiObjectsAtPosition takes
-- (hitsAt), so screen = AbsolutePosition + GetGuiInset() top-left. It does not go through the ScreenGui's own
-- AbsolutePosition: under Studio device emulation (750x361, inset 58) that put every IgnoreGuiInset rect exactly
-- 58 px off (layout_model_matches_engine_rest).
local function realRect(obj)
	local gui = guiOf(obj)
	if obj == gui then
		return rootRect(gui, viewport())
	end
	local tl = inset()
	return R(obj.AbsolutePosition.X + tl.X, obj.AbsolutePosition.Y + tl.Y, obj.AbsoluteSize.X, obj.AbsoluteSize.Y)
end

function K.constrain(obj, w, h)
	local c = obj:FindFirstChildWhichIsA("UISizeConstraint")
	if c then
		w = math.max(c.MinSize.X, math.min(c.MaxSize.X, w))
		h = math.max(c.MinSize.Y, math.min(c.MaxSize.Y, h))
	end
	return w, h
end

local simRect

-- True when ctx viewport uses the other generated variant (phone / desktop) than the live screen: the live properties
-- then describe the wrong variant and the model's (UiResponsive.Nodes / Grids) are used instead.
local function otherVariant(vp)
	return UiResponsive.VariantOf(vp) ~= UiResponsive.VariantOf(viewport())
end

local function sameSize(a, b)
	return math.abs(a.X - b.X) < 0.5 and math.abs(a.Y - b.Y) < 0.5
end

-- The gap BackpackUi fitTabs sets on its rail at ctx.vp, nil for other layouts: the live Padding describes the real
-- window, not a simulated viewport.
local function backpackRailGap(rail, ctx)
	if pathOf(rail) ~= UiSpec.Backpack.Tabs then
		return nil
	end
	return ctx.vp.Y <= UiSpec.Market.PhoneMaxHeight and UiSpec.Backpack.TabFit.PhoneGap or UiSpec.Backpack.TabFit.Gap
end

-- MarketUi's and BackpackUi's per-tab fit (Client/MarketUi and Client/BackpackUi fitTabs, the same formula, mirrored in
-- UiSpec.Market.TabFit): each side tab's UIScale "Scale" = clamp((rail height / rail scale - (n - 1) x gap) / (n x
-- tab size), Min, Max), the rail scale being its rendered width / design width. nil for any other UIScale.
function K.marketTabScale(obj, child, ctx)
	local fit = UiSpec.Market.TabFit
	local rail = obj.Parent
	local railPath = rail and pathOf(rail)
	if child.Name ~= fit.ScaleName or not (railPath == UiSpec.Market.Tabs or railPath == UiSpec.Backpack.Tabs) then
		return nil
	end
	local rr = simRect(rail, ctx)
	local railScale = rr.w / fit.RailWidth
	if railScale <= 0 then
		return nil
	end
	local n = 0
	for _, tab in rail:GetChildren() do
		if tab:IsA("GuiButton") then
			n += 1
		end
	end
	local min = ctx.vp.Y <= UiSpec.Market.PhoneMaxHeight and fit.PhoneMin or fit.Min
	local gap = backpackRailGap(rail, ctx) or fit.Gap
	return math.clamp((rr.h / railScale - (n - 1) * gap) / (n * fit.TabSize), min, fit.Max)
end

-- The visible HudChrome bottom-pair blockers (Money) at ctx.vp: { [path] = rect }.
local function hudPairShown(ctx)
	local shown = {}
	for _, path in UiResponsive.HudChrome.Blockers do
		local o = findPath(path)
		if o and o:IsA("GuiObject") and o.Visible then
			shown[path] = simRect(o, ctx)
		end
	end
	return shown
end

-- HudChrome's bottom-pair scale at ctx.vp (UiResponsive.HudChromePairScale), nil for other nodes.
local function hudPairScale(obj, ctx)
	local cfg = UiResponsive.HudChrome
	local level, turbo = findPath(cfg.Level), findPath(cfg.Turbo)
	if not (cfg.Slots[pathOf(obj)] and level and turbo) then
		return nil
	end
	return UiResponsive.HudChromePairScale(ctx.vp, simRect(level, ctx), simRect(turbo, ctx), hudPairShown(ctx))
end

-- The layout factor of obj's own UIScale children at ctx.vp (1 without one). UIScale scales the object about its
-- AnchorPoint and all its descendants. Generated "UIScale"s come from the model (UiResponsive.ScaleAt) at every
-- viewport; hover / press scales (UiSpec.TransientScales) count as 1; any other UIScale is read live on the live
-- viewport and is unsupported (ctx.unsupported -> layout_model_supported fails) on a simulated one.
local function ownScale(obj, ctx)
	local s = 1
	for _, child in obj:GetChildren() do
		if child:IsA("UIScale") and not UiSpec.TransientScales[child.Name] then
			-- A runtime fit (RacerUiController.fitPanels) replaces the generated scale: ctx.scaleOverride[obj]
			local override = child.Name == "UIScale" and ctx.scaleOverride and ctx.scaleOverride[obj]
			local modelled = override
				or (child.Name == "UIScale" and UiResponsive.ScaleAt(pathOf(obj), ctx.vp))
				or (child.Name == UiResponsive.HudChrome.ScaleName and hudPairScale(obj, ctx))
				or (child.Name == UiResponsive.HudChrome.ScaleName and UiResponsive.HudChromeScale(pathOf(obj), ctx.vp))
				or K.marketTabScale(obj, child, ctx)
			if modelled then
				s *= modelled
			elseif UiResponsive.LiveScales[child.Name] then
				s *= child.Scale -- player state (the tree zoom), the same at every viewport
			else
				if not sameSize(ctx.vp, viewport()) then
					ctx.unsupported[pathOf(obj)] = "UIScale " .. child.Name
				end
				s *= child.Scale
			end
		end
	end
	return s
end

-- An Index-frame panel (AnimeSkin.IndexFrame: a UiSpec.BandPanels panel, the duel panels among them) writes its children's pixel
-- offsets and sizes from its own k = panel width / frame width (g.px / g.Place) for the live window. At a simulated
-- viewport: k sim / k live (nil on the live viewport and for any other node).
function FX.frameRatio(obj, ctx)
	local path = pathOf(obj)
	if not UiSpec.BandPanels[path] or sameSize(ctx.vp, viewport()) then
		return nil
	end
	local liveW = UiResponsive.FrameSize(viewport(), path)
	local simW = UiResponsive.FrameSize(ctx.vp, path)
	local liveK = obj.AbsoluteSize.X / liveW
	if liveK <= 0 then
		return nil
	end
	return simRect(obj, ctx).w / simW / liveK
end

-- What an Index frame's layout hooks write. Scaling the live values by k sim / k live is not enough: the hooks place
-- content in frame units from g.W / g.Small (1200 wide live, 650 on a phone), so the model reads the frame laid out
-- at the simulated size instead (AnimeSkin g.MeasureAt), into ctx.measured[instance][property].
FX.MEASURED = {
	GuiObject = { "Size", "Position", "AnchorPoint", "Visible" },
	UIGridLayout = { "CellSize", "CellPadding" },
	UIListLayout = { "Padding" },
	UIPadding = { "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom" },
}

-- obj's property `name` at ctx.vp: the measured value inside a measured Index frame, else the live one.
function FX.prop(obj, name, ctx)
	local values = ctx.measured and ctx.measured[obj]
	local value = values and values[name]
	if value == nil then
		return obj[name]
	end
	return value
end

-- UiResponsive.RuntimeLayout's input for a panel at ctx.vp (ctx = nil: the live window, from the live properties).
-- Racer panels: the resting UIScale fitPanels gives them there, in its 0.01 steps (BaseScale); the Daily modal: its k.
function FX.runtimeInput(obj, path, ctx)
	local vp = ctx and ctx.vp or viewport()
	local input = { Small = UiResponsive.VariantOf(vp) == "Phone", Scale = 1 }
	if UiResponsive.IsRacerPanel(path) then
		local scale = obj:GetAttribute("BaseScale")
		if ctx then
			simRect(obj, ctx)
			scale = ctx.scaleOverride and ctx.scaleOverride[obj]
			scale = scale and math.floor(scale * 100 + 0.5) / 100
		end
		if type(scale) ~= "number" or scale <= 0 then
			return nil
		end
		input.Scale = scale
	elseif UiSpec.BandPanels[path] then
		local w, h = UiResponsive.FrameSize(vp, path)
		local pw, ph = obj.Size.X.Offset, obj.Size.Y.Offset
		if ctx then
			local r = simRect(obj, ctx)
			pw, ph = r.w, r.h
		end
		input.Scale = math.min(pw / w, ph / h)
		if input.Scale <= 0 then
			return nil
		end
	end
	return input
end

-- Where the live properties differ from UiResponsive.RuntimeLayout at the live window: the port is stale, so the
-- other variant's rects built from it cannot be trusted. { "path Property live x model y", ... }
function FX.runtimeDrift(obj)
	local path = pathOf(obj)
	local input = FX.runtimeInput(obj, path, nil)
	local layout = input and UiResponsive.RuntimeLayout(obj, path, input)
	local bad = {}
	local function same(a, b)
		if typeof(a) == "UDim2" and typeof(b) == "UDim2" then
			return math.abs(a.X.Scale - b.X.Scale) < 1e-3
				and math.abs(a.Y.Scale - b.Y.Scale) < 1e-3
				and math.abs(a.X.Offset - b.X.Offset) <= 1
				and math.abs(a.Y.Offset - b.Y.Offset) <= 1
		elseif typeof(a) == "UDim" and typeof(b) == "UDim" then
			return math.abs(a.Scale - b.Scale) < 1e-3 and math.abs(a.Offset - b.Offset) <= 1
		elseif typeof(a) == "Vector2" and typeof(b) == "Vector2" then
			return (a - b).Magnitude < 1e-3
		end
		return a == b
	end
	for node, props in layout or {} do
		for name, want in props do
			if not same(node[name], want) then
				table.insert(
					bad,
					("%s %s live %s model %s"):format(pathOf(node), name, tostring(node[name]), tostring(want))
				)
			end
		end
	end
	table.sort(bad)
	return bad
end

-- True when obj is an Index-frame panel measured at ctx.vp (measured on first use, once per ctx).
function FX.measuredFrame(obj, ctx)
	ctx.measuredPanels = ctx.measuredPanels or {}
	local done = ctx.measuredPanels[obj]
	if done ~= nil then
		return done
	end
	ctx.measuredPanels[obj] = false
	-- A panel whose runtime layout reads the camera: on the other variant its children take that layout's rects there
	local path = pathOf(obj)
	if UiResponsive.HasRuntimeLayout(path) and otherVariant(ctx.vp) then
		local input = FX.runtimeInput(obj, path, ctx)
		local layout = input and UiResponsive.RuntimeLayout(obj, path, input)
		if layout and next(layout) then
			ctx.measured = ctx.measured or {}
			for node, props in layout do
				ctx.measured[node] = props
			end
			ctx.measuredPanels[obj] = true
			return true
		end
	end
	local g = FX.AnimeSkin.Frames[obj]
	if not g or FX.frameRatio(obj, ctx) == nil then
		return false
	end
	local r = simRect(obj, ctx)
	ctx.measured = ctx.measured or {}
	g.MeasureAt(ctx.vp, r.w, r.h, function()
		for _, d in obj:GetDescendants() do
			for class, names in FX.MEASURED do
				if d:IsA(class) then
					local values = {}
					for _, name in names do
						values[name] = d[name]
					end
					ctx.measured[d] = values
				end
			end
		end
	end)
	ctx.measuredPanels[obj] = true
	return true
end

-- The factor on an Index-frame panel's children's offsets at ctx.vp: 1 once measured there (they are its px), else
-- k sim / k live (1 on the live viewport and for any other node).
function FX.frameK(obj, ctx)
	if FX.measuredFrame(obj, ctx) then
		return 1
	end
	return FX.frameRatio(obj, ctx) or 1
end

-- The product of the UIScale factors of obj and its GuiObject ancestors (what obj's children's offsets are scaled by),
-- times an Index-frame panel's frameK.
local function inheritedScale(obj, ctx)
	ctx.scales = ctx.scales or {}
	local cached = ctx.scales[obj]
	if cached then
		return cached
	end
	local s = 1
	if obj:IsA("GuiObject") then
		s = ownScale(obj, ctx) * FX.frameK(obj, ctx) * (obj.Parent and inheritedScale(obj.Parent, ctx) or 1)
	end
	ctx.scales[obj] = s
	return s
end

-- InventoryTabs' copied Index tabs at a variant, nil for other nodes. They exist only at runtime, so the live properties
-- describe the live variant. ENEMIES: the retired tab's position, CHARACTERS' size. SIDEKICKS and RELICS: sideTabs' place().
function K.indexTabProps(path, variant)
	local head = "RacerIndex/Panel/Face/Header/Face/"
	if path ~= head .. "EnemiesTab" and path ~= head .. "SidekicksTab" and path ~= head .. "RelicsTab" then
		return nil
	end
	local position = UiResponsive.Nodes[head .. "ConsumablesTab"][variant].Position
	local size = UiResponsive.Nodes[head .. "CharactersTab"][variant].Size
	if path == head .. "EnemiesTab" then
		return { Position = position, Size = size }
	end
	local x = position.X.Offset + size.X.Offset + 8
	local room = UiResponsive.Nodes[head .. "Close"][variant].Position.X.Offset - x - 8
	local width = math.min(size.X.Offset, math.floor((room - 8) / 2))
	return {
		Position = UDim2.fromOffset(path == head .. "RelicsTab" and x + width + 8 or x, position.Y.Offset),
		Size = UDim2.fromOffset(width, size.Y.Offset),
	}
end

-- The layout props a node uses at ctx.vp: a value measured or modelled there (ctx.measured: an Index frame's
-- MeasureAt, a panel's UiResponsive.RuntimeLayout) first, since those layouts overwrite the generated rects; else on the
-- other variant than the live one a generated node takes the model's variant props (UiResponsive.Nodes), else its live
-- properties.
local function variantProps(obj, ctx)
	local path = pathOf(obj)
	local node = otherVariant(ctx.vp) and UiResponsive.Nodes[path]
	local props = node and node[UiResponsive.VariantOf(ctx.vp)] or {}
	if otherVariant(ctx.vp) then
		props = K.indexTabProps(path, UiResponsive.VariantOf(ctx.vp)) or props
	end
	local measured = ctx.measured and ctx.measured[obj] or {}
	return measured.Size or props.Size or FX.prop(obj, "Size", ctx),
		measured.Position or props.Position or FX.prop(obj, "Position", ctx),
		measured.AnchorPoint or props.AnchorPoint or FX.prop(obj, "AnchorPoint", ctx)
end

-- UiResponsive.LiveAutoSize: an AutomaticSize node whose content does not depend on the viewport.
local function liveAutoSized(obj)
	if obj.AutomaticSize == Enum.AutomaticSize.None then
		return false
	end
	local path = pathOf(obj)
	for _, pattern in UiResponsive.LiveAutoSize do
		if pathMatches(pattern, path) then
			return true
		end
	end
	return false
end

-- The live product of every UIScale on obj and its GuiObject ancestors (what its AbsoluteSize is scaled by).
function K.liveScaleOf(obj)
	local s, node = 1, obj
	while node and node:IsA("GuiObject") do
		for _, child in node:GetChildren() do
			if child:IsA("UIScale") then
				s *= child.Scale
			end
		end
		node = node.Parent
	end
	return s
end

local autoHeight

-- A GuiObject with AutomaticSize Y that has no text of its own (Client/ShopUi sections, grids and rows): its height is
-- solved from its children (autoHeight). Text objects and the X axis stay unsupported.
local function solvedAutoY(obj)
	return obj.AutomaticSize == Enum.AutomaticSize.Y
		and not (obj:IsA("TextLabel") or obj:IsA("TextButton") or obj:IsA("TextBox"))
end

-- obj's size in `base` (Offsets are design pixels scaled by the inherited UIScale c; UISizeConstraint limits the
-- design size; obj's own UIScale scales it about its anchor). A LiveAutoSize node's automatic axes take its live
-- size in design pixels (AbsoluteSize / live UIScale factors); a solvedAutoY node grows to its content's height
-- (AutomaticSize never shrinks a node below its Size).
local function sizeIn(obj, size, base, ctx, c)
	local own = ownScale(obj, ctx)
	local w = base.w * size.X.Scale + c * size.X.Offset
	local h = base.h * size.Y.Scale + c * size.Y.Offset
	w, h = K.constrain(obj, w / c, h / c)
	if liveAutoSized(obj) then
		local live = K.liveScaleOf(obj)
		local auto = obj.AutomaticSize
		if obj.AbsoluteSize.X <= 0 or obj.AbsoluteSize.Y <= 0 or live <= 0 then
			ctx.unsupported[pathOf(obj)] = "AutomaticSize (not rendered live)"
		else
			if auto == Enum.AutomaticSize.X or auto == Enum.AutomaticSize.XY then
				w = obj.AbsoluteSize.X / live
			end
			if auto == Enum.AutomaticSize.Y or auto == Enum.AutomaticSize.XY then
				h = obj.AbsoluteSize.Y / live
			end
		end
	elseif solvedAutoY(obj) then
		local fixed = h * c * own
		return w * c * own, math.max(fixed, autoHeight(obj, w * c * own, fixed, ctx, c * own))
	end
	return w * c * own, h * c * own
end

-- The area children are laid out in: a ScrollingFrame's canvas (moved by CanvasPosition; as wide and tall as the
-- window, AutomaticCanvasSize only grows it downwards) minus the parent's UIPadding (its offsets are design pixels
-- scaled by the parent's inherited UIScale c, its scales relative to that area).
local function contentBox(parent, pr, c, ctx)
	local base = pr
	if parent:IsA("ScrollingFrame") then
		-- VerticalScrollBarInset ScrollBar / Always: the shown bar takes its thickness off the canvas width (the Shop's
		-- Items list: 663 px frame, 659 px window), so {1, 0}-wide children are that much narrower. Whether the bar
		-- shows is read live (the window narrower than the frame).
		local w = pr.w
		local barInset = parent.VerticalScrollBarInset
		if
			barInset == Enum.ScrollBarInset.Always
			or (barInset == Enum.ScrollBarInset.ScrollBar and parent.AbsoluteWindowSize.X < parent.AbsoluteSize.X - 0.5)
		then
			w -= c * parent.ScrollBarThickness
		end
		base = R(pr.x - parent.CanvasPosition.X, pr.y - parent.CanvasPosition.Y, w, pr.h)
	end
	local pad = parent:FindFirstChildWhichIsA("UIPadding")
	if pad then
		local function px(u, extent)
			return extent * u.Scale + c * u.Offset
		end
		local l, r = px(FX.prop(pad, "PaddingLeft", ctx), base.w), px(FX.prop(pad, "PaddingRight", ctx), base.w)
		local t, b = px(FX.prop(pad, "PaddingTop", ctx), base.h), px(FX.prop(pad, "PaddingBottom", ctx), base.h)
		base = R(base.x + l, base.y + t, base.w - l - r, base.h - t - b)
	end
	return base
end

-- The visible GuiObject children a layout arranges, in its order.
local function layoutItems(parent, layout, ctx)
	local items = {}
	for _, ch in parent:GetChildren() do
		if ch:IsA("GuiObject") and FX.prop(ch, "Visible", ctx) then
			table.insert(items, ch)
		end
	end
	local byName = layout.SortOrder == Enum.SortOrder.Name
	table.sort(items, function(a, b)
		if not byName and a.LayoutOrder ~= b.LayoutOrder then
			return a.LayoutOrder < b.LayoutOrder
		end
		return a.Name < b.Name
	end)
	return items
end

-- Offset of a run of `length` px inside `extent` px for an alignment: 0 (Left / Top), half (Center), all (Right /
-- Bottom).
local function align(alignment, extent, length)
	if alignment == Enum.HorizontalAlignment.Center or alignment == Enum.VerticalAlignment.Center then
		return (extent - length) / 2
	elseif alignment == Enum.HorizontalAlignment.Right or alignment == Enum.VerticalAlignment.Bottom then
		return extent - length
	end
	return 0
end

-- UIGridLayout: cells fill rows left to right from the top-left (FillDirection Horizontal, StartCorner TopLeft);
-- HorizontalAlignment / VerticalAlignment place the whole block of cells (as wide as its fullest row) in the content
-- box, and a short last row fills from the block's left edge like the others (it is NOT centred on its own: the
-- engine put the Index's last-row tiles one column pitch left of a per-row-centred model, layout_model_matches_engine
-- 162 px at 1081x638). Other options are recorded as unsupported.
-- How far below a whole number of columns a fit may fall and still count as that number. UDim scales are float32:
-- Client/ShopUi's ServerLuck Tiers (CellSize 1/3 - 8, padding 12) give (W + 12) / (cw + 12) = 2.99999991, where the
-- engine lays out 3 columns; 1e-9 dropped server_luck_8x to a second row (layout_model_matches_engine_shop_open
-- 546.9 px on 2026-10-28). 1e-4 is far above float32 error and far below any real fraction of a column.
K.GRID_FIT_EPS = 1e-4

function K.gridCell(obj, parent, grid, base, ctx, scale)
	if
		grid.FillDirection ~= Enum.FillDirection.Horizontal
		or grid.StartCorner ~= Enum.StartCorner.TopLeft
		or (grid.SortOrder ~= Enum.SortOrder.LayoutOrder and grid.SortOrder ~= Enum.SortOrder.Name)
	then
		ctx.unsupported[pathOf(grid)] = "UIGridLayout options"
	end
	-- Offsets are design pixels: the inherited UIScale factor `scale` applies to them. On the other variant than the live
	-- one the cell size comes from the model (UiResponsive.Grids), else from the live UIGridLayout.
	local cellSize = FX.prop(grid, "CellSize", ctx)
	local gridModel = UiResponsive.Grids[pathOf(parent)]
	if gridModel and otherVariant(ctx.vp) then
		local variant = UiResponsive.VariantOf(ctx.vp)
		local cols = gridModel.Columns[variant]
		local width = UiResponsive.FrameSize(ctx.vp) - gridModel.HostMargin - gridModel.Inset
		cellSize = UDim2.fromOffset(
			math.min(gridModel.MaxWidth, math.floor((width - (cols - 1) * gridModel.Gap) / cols)),
			gridModel.CellHeight[variant] + (gridModel.Grow and gridModel.Grow[variant] or 0)
		)
	end
	local cw = base.w * cellSize.X.Scale + scale * cellSize.X.Offset
	local ch = base.h * cellSize.Y.Scale + scale * cellSize.Y.Offset
	local padding = FX.prop(grid, "CellPadding", ctx)
	local px = base.w * padding.X.Scale + scale * padding.X.Offset
	local py = base.h * padding.Y.Scale + scale * padding.Y.Offset
	local items = layoutItems(parent, grid, ctx)
	local idx = table.find(items, obj)
	if not idx then
		return R(base.x, base.y, 0, 0)
	end
	-- (K.GRID_FIT_EPS: an exact fit, e.g. the phone Index 3 x 146 + 2 x 12 = 462, must not lose a column to float error)
	local cols = math.max(1, math.floor((base.w + px) / (cw + px) + K.GRID_FIT_EPS))
	if grid.FillDirectionMaxCells > 0 then
		cols = math.min(cols, grid.FillDirectionMaxCells)
	end
	local i = idx - 1
	local row = math.floor(i / cols)
	local blockCols = math.min(cols, #items)
	local rows = math.ceil(#items / cols)
	local x0 = align(grid.HorizontalAlignment, base.w, blockCols * cw + (blockCols - 1) * px)
	local y0 = align(grid.VerticalAlignment, base.h, rows * ch + (rows - 1) * py)
	return R(base.x + x0 + (i % cols) * (cw + px), base.y + y0 + row * (ch + py), cw, ch)
end

-- UIListLayout (no Wraps, no flex): the visible children one after another along FillDirection with Padding between
-- them (Position and AnchorPoint ignored), the run aligned by the alignment along that axis and each child by the
-- other alignment across it.
function K.listCell(obj, parent, list, base, ctx, scale)
	local okW, wraps = pcall(function()
		return list.Wraps
	end)
	local okF, flex = pcall(function()
		return list.HorizontalFlex ~= Enum.UIFlexAlignment.None or list.VerticalFlex ~= Enum.UIFlexAlignment.None
	end)
	if (okW and wraps) or (okF and flex) then
		ctx.unsupported[pathOf(list)] = "UIListLayout Wraps / flex"
	end
	local vertical = list.FillDirection == Enum.FillDirection.Vertical
	local items = layoutItems(parent, list, ctx)
	local railGap = backpackRailGap(parent, ctx)
	local gap = railGap and scale * railGap
		or (vertical and base.h or base.w) * FX.prop(list, "Padding", ctx).Scale
			+ scale * FX.prop(list, "Padding", ctx).Offset
	local sizes, total, before = {}, 0, nil
	for k, item in items do
		local size = variantProps(item, ctx)
		local w, h = sizeIn(item, size, base, ctx, scale)
		sizes[item] = { w = w, h = h }
		if item == obj then
			before = total
		end
		total += (vertical and h or w) + (k < #items and gap or 0)
	end
	if not before then
		return R(base.x, base.y, 0, 0)
	end
	local me = sizes[obj]
	if vertical then
		local y = base.y + align(list.VerticalAlignment, base.h, total) + before
		return R(base.x + align(list.HorizontalAlignment, base.w, me.w), y, me.w, me.h)
	end
	local x = base.x + align(list.HorizontalAlignment, base.w, total) + before
	return R(x, base.y + align(list.VerticalAlignment, base.h, me.h), me.w, me.h)
end

-- A solvedAutoY node's content height in screen px when it is w x h px before AutomaticSize grows it and its
-- children's offsets scale by c: a UIGridLayout's rows, a vertical UIListLayout's run (children and gaps), a
-- horizontal one's tallest child, else the lowest child bottom; plus its UIPadding. Cached per node in ctx.
autoHeight = function(obj, w, h, ctx, c)
	ctx.autoHeights = ctx.autoHeights or {}
	local cached = ctx.autoHeights[obj]
	if cached then
		return cached
	end
	local inner = contentBox(obj, R(0, 0, w, h), c, ctx)
	local content = 0
	local grid = obj:FindFirstChildWhichIsA("UIGridLayout")
	local list = obj:FindFirstChildWhichIsA("UIListLayout")
	if grid then
		local items = layoutItems(obj, grid, ctx)
		if #items > 0 then
			local cell, padding = FX.prop(grid, "CellSize", ctx), FX.prop(grid, "CellPadding", ctx)
			local cw = inner.w * cell.X.Scale + c * cell.X.Offset
			local ch = inner.h * cell.Y.Scale + c * cell.Y.Offset
			local px = inner.w * padding.X.Scale + c * padding.X.Offset
			local py = inner.h * padding.Y.Scale + c * padding.Y.Offset
			local cols = math.max(1, math.floor((inner.w + px) / (cw + px) + K.GRID_FIT_EPS))
			if grid.FillDirectionMaxCells > 0 then
				cols = math.min(cols, grid.FillDirectionMaxCells)
			end
			local rows = math.ceil(#items / cols)
			content = rows * ch + (rows - 1) * py
		end
	elseif list then
		local items = layoutItems(obj, list, ctx)
		local vertical = list.FillDirection == Enum.FillDirection.Vertical
		local railGap = backpackRailGap(obj, ctx)
		local gap = railGap and c * railGap
			or (vertical and inner.h or inner.w) * FX.prop(list, "Padding", ctx).Scale
				+ c * FX.prop(list, "Padding", ctx).Offset
		for k, item in items do
			local _, ih = sizeIn(item, variantProps(item, ctx), inner, ctx, c)
			content = vertical and content + ih + (k < #items and gap or 0) or math.max(content, ih)
		end
	else
		for _, child in obj:GetChildren() do
			if child:IsA("GuiObject") and FX.prop(child, "Visible", ctx) then
				local size, position, anchor = variantProps(child, ctx)
				local _, ih = sizeIn(child, size, inner, ctx, c)
				content = math.max(content, inner.h * position.Y.Scale + c * position.Y.Offset - anchor.Y * ih + ih)
			end
		end
	end
	local total = content + (h - inner.h)
	ctx.autoHeights[obj] = total
	return total
end

-- The two roll cards animate (PopIn grows from 0, LAND_POP, Exit shrink, the 0.3 s SWITCH), so their live Size /
-- Position are only meaningful while settled. The solver places them at their CONTRACT rect
-- (docs/ROLL_ANIMATION_SPEC.md, numbers from Shared/RollAnimConfig) unless ctx.live; liveVsNominal proves the
-- live card sits exactly there (at every viewport) whenever it is settled.
local function cardKind(obj)
	if not obj:IsA("GuiObject") then
		return nil
	end
	local gui = obj.Parent
	if obj.Name == "Toast" and gui and gui.Name == "RollToast" and gui.Parent == playerGui then
		return "compact"
	end
	local lc = obj.Name == UiSpec.Showcase.Card and guiOf(obj)
	if lc and lc.Name == UiSpec.Showcase.Gui and lc.Parent == playerGui then
		return "enlarged"
	end
	return nil
end

-- The compact figure's height: COMPACT_HEIGHT, capped on small screens (docs/ROLL_ANIMATION_SPEC.md "Views").
function K.compactFigureHeight(screenHeight, toastTop, levelRect)
	local figure = math.min(animNum("COMPACT_HEIGHT"), math.floor(animNum("COMPACT_SCREEN_SHARE") * screenHeight))
	-- On a phone the Toast also ends COMPACT_GAP above the LEVEL bar, when that bar's rect is known
	if toastTop and levelRect then
		local room = levelRect.y - animNum("COMPACT_GAP") - toastTop - UiSpec.Compact.ExtraHeight
		figure = math.min(figure, math.floor(room))
	end
	-- Phones (docs/HUD_LAYOUT_SPEC.md section 5 "Compact roll", owner 2026-12-08, proposed; viewport height 500 or less,
	-- UiSpec.PhoneBand.PhoneMaxHeight): the whole roll's bottom stays within the top PhoneShare of the screen, the figure
	-- shrinks to fit (Client/RollToast fitCompact, COMPACT_PHONE_BAND)
	if toastTop and screenHeight > 0 and screenHeight <= UiSpec.PhoneBand.PhoneMaxHeight then
		local room = math.floor(UiSpec.Compact.PhoneShare * screenHeight) - toastTop - UiSpec.Compact.ExtraHeight
		figure = math.min(figure, room)
	end
	return math.max(0, figure)
end

-- The compact roll's top edge: COMPACT_TOP from the screen top (IgnoreGuiInset); when the top-right row's left edge
-- reaches the roll (a small phone), COMPACT_GAP under that row instead.
function K.compactTop(base, vp, ctx)
	local screen = vp or viewport()
	local half = math.clamp(animNum("COMPACT_WIDTH") * screen.X, animNum("COMPACT_MIN"), animNum("COMPACT_MAX")) / 2
	local row = findPath(UiResponsive.HudChrome.Bar)
	local rowRect = row and simRect(row, ctx)
	if rowRect and rowRect.x < screen.X / 2 + half + animNum("COMPACT_GAP") then
		return rowRect.y + rowRect.h + animNum("COMPACT_GAP")
	end
	return base.y + animNum("COMPACT_TOP")
end

-- Compact: AnchorPoint (0.5, 0), centred, top edge K.compactTop, width
-- clamp(COMPACT_WIDTH x parent width, COMPACT_MIN, COMPACT_MAX), height figure + UiSpec.Compact.ExtraHeight.
function K.compactNominal(base, vp, levelRect, ctx)
	local w = math.clamp(base.w * animNum("COMPACT_WIDTH"), animNum("COMPACT_MIN"), animNum("COMPACT_MAX"))
	local top = K.compactTop(base, vp, ctx)
	local h = K.compactFigureHeight((vp or viewport()).Y, top, levelRect) + UiSpec.Compact.ExtraHeight
	return R(base.x + base.w / 2 - w / 2, top, w, h)
end

-- Enlarged: the generated RollShowcase.ui.json card (Desktop 760x320 / Phone 540x224, AnchorPoint (0.5, 0.5),
-- Position (0.5, 0.46)) scaled by its generated UIScale k about its centre (UiResponsive.CardRect). The
-- docs/ROLL_ANIMATION_SPEC.md size formula (ENLARGED_WIDTH x screen width) is superseded by the owner-approved
-- ui.json, with no ENLARGED_MAX cap (owner decision 2026-10-08).
function K.enlargedNominal(base, vp)
	local r = UiResponsive.CardRect(vp, base)
	return R(r.x, r.y, r.w, r.h)
end

-- Layout solver for a hypothetical viewport: UDim2 Position/Size, AnchorPoint, UISizeConstraint, UIScale, UIPadding,
-- UIListLayout, UIGridLayout, ScrollingFrame CanvasPosition, the top-bar inset, and the runtime rules of the UI
-- scripts mirrored in UiResponsive (Racer panel band R2, ProgressionUi
-- fits incl. R4). Anything else is recorded in ctx.unsupported (the layout_model_supported check fails, so the solver
-- must be extended, never ignored). UIGradient, UICorner, UIStroke and GuiObject.Rotation do not move or size
-- anything (visual only).
simRect = function(obj, ctx)
	local cached = ctx.cache[obj]
	if cached then
		return cached
	end
	ctx.scaleOverride = ctx.scaleOverride or {}
	local r
	local kind = not ctx.live and cardKind(obj)
	local liveVp = sameSize(ctx.vp, viewport())
	if pathOf(obj) == UiSpec.Hud.Race then
		r = UiResponsive.RaceFaceRect(ctx.vp)
	elseif pathOf(obj) == UiSpec.Hud.Turbo then
		r = UiResponsive.ScaledHudRect(UiSpec.Hud.Turbo, ctx.vp)
	elseif kind then
		local base = simRect(obj.Parent, ctx)
		if kind == "compact" then
			local level = findPath(UiSpec.HudPair.Level)
			r = K.compactNominal(base, ctx.vp, level and simRect(level, ctx), ctx)
		else
			r = K.enlargedNominal(base, ctx.vp)
		end
	elseif obj:IsA("LayerCollector") then
		r = rootRect(obj, ctx.vp)
	elseif not obj:IsA("GuiObject") then
		r = simRect(obj.Parent, ctx)
	else
		local parent = obj.Parent
		local pr = simRect(parent, ctx)
		for _, sibling in parent:GetChildren() do
			-- A UIScale under a GuiObject is solved (ownScale / inheritedScale); under a ScreenGui it is not
			local solved = sibling:IsA("UIScale") and parent:IsA("GuiObject")
				or sibling:IsA("UIAspectRatioConstraint")
					and sibling.Name == "AnimeAspect"
					and UiSpec.BandPanels[pathOf(parent)] ~= nil
			if K.UNSUPPORTED_LAYOUT[sibling.ClassName] and not solved then
				ctx.unsupported[pathOf(parent)] = sibling.ClassName
			end
			if
				(sibling:IsA("UIListLayout") or sibling:IsA("UIGridLayout") or sibling:IsA("UIPadding"))
				and not parent:IsA("GuiObject")
			then
				ctx.unsupported[pathOf(parent)] = sibling.ClassName .. " under a ScreenGui"
			end
		end
		local c = inheritedScale(parent, ctx)
		if obj.AutomaticSize ~= Enum.AutomaticSize.None and not liveAutoSized(obj) and not solvedAutoY(obj) then
			ctx.unsupported[pathOf(obj)] = "AutomaticSize"
		end
		local base = parent:IsA("GuiObject") and contentBox(parent, pr, c, ctx) or pr
		local grid = parent:FindFirstChildWhichIsA("UIGridLayout")
		local list = parent:FindFirstChildWhichIsA("UIListLayout")
		if grid then
			r = K.gridCell(obj, parent, grid, base, ctx, c)
		elseif list then
			r = K.listCell(obj, parent, list, base, ctx, c)
		else
			local path = pathOf(obj)
			local dependencies = {}
			-- RacerUpgrades/Panel is the full-screen hex tree (UpgradeTreeView: Size (1, 0, 1, 0), no runtime fit), solved like any node.
			-- (The workshop rate label RacerProgression/WorkshopRate is retired: no idle gain, design doc 4.19, owner 2026-11-03.)
			local isRacerPanel = UiResponsive.IsRacerPanel(path)
			local bandMax = UiSpec.BandPanels[path] -- Client/PanelBand.Fit panels (Shop, Market, the duel panels)
			local wanted = {}
			-- The Racer panels read the same PanelBand.Rect as the Band.Fit panels (RacerUiController.fitPanels)
			if bandMax or isRacerPanel then
				wanted = {
					Race = UiSpec.Band.Race,
					Turbo = UiSpec.Band.Turbo,
					Navigation = UiSpec.Band.Grid,
					ShopColumn = UiSpec.Band.ShopColumn,
					Money = UiSpec.Band.Money,
				}
			end
			local missing = false
			for key, dependencyPath in wanted do
				local dependency = findPath(dependencyPath)
				if dependency then
					dependencies[key] = simRect(dependency, ctx)
				else
					missing = true
				end
			end
			-- The column's right edge includes its visible descendants (the Rebirth PointsBadge), as the game reads
			-- it: each GuiObject descendant whose own Visible is true (UiResponsive.ColumnRight).
			if dependencies.Navigation then
				local parts = {}
				for _, d in findPath(wanted.Navigation):GetDescendants() do
					if d:IsA("GuiObject") and d.Visible then
						table.insert(parts, simRect(d, ctx))
					end
				end
				dependencies.NavigationParts = parts
			end
			-- The right column's left edge includes its visible descendants likewise (Client/PanelBand shopLeft).
			if dependencies.ShopColumn then
				local parts = {}
				for _, d in findPath(wanted.ShopColumn):GetDescendants() do
					if d:IsA("GuiObject") and d.Visible then
						table.insert(parts, simRect(d, ctx))
					end
				end
				dependencies.ShopColumnParts = parts
			end
			local fitted = nil
			if missing then
				ctx.unsupported[path] = "missing runtime layout dependency"
			elseif bandMax or isRacerPanel then
				local money = findPath(UiSpec.Band.Money)
				dependencies.MoneyShown = money ~= nil and money:IsA("GuiObject") and money.Visible
				if bandMax then
					-- the frame's AnimeAspect (AnimeSkin.IndexFrame; QuestAnimeStyle parents it only while Quests show)
					local aspect = obj:FindFirstChild("AnimeAspect")
					local ratio = nil
					if aspect and aspect:IsA("UIAspectRatioConstraint") then
						local frameW, frameH = UiResponsive.FrameSize(ctx.vp, path)
						ratio = frameW / frameH
					end
					fitted = UiShopMarket.BandFit(ctx.vp, dependencies, bandMax, ratio)
				else
					fitted = UiResponsive.RacerPanelFit(ctx.vp, { UiShopMarket.Band(ctx.vp, dependencies) })
					ctx.scaleOverride[obj] = fitted.Scale
				end
			elseif path == UiSpec.Weather.Icon then
				fitted = UiResponsive.Progression(path, ctx.vp, dependencies)
			end
			local vSize, vPosition, vAnchor = variantProps(obj, ctx)
			local size = fitted and fitted.Size or vSize
			local position = fitted and fitted.Position or vPosition
			local anchor = fitted and fitted.AnchorPoint or vAnchor
			-- Client/HudChrome's runtime placement (UiResponsive.HudChrome)
			local holder = UiResponsive.HudChrome.HolderPositions[path]
			if holder then
				position = holder[UiResponsive.VariantOf(ctx.vp)]
			elseif UiResponsive.HudChrome.Slots[path] then
				local level = findPath(UiResponsive.HudChrome.Level)
				local turbo = findPath(UiResponsive.HudChrome.Turbo)
				if level and turbo then
					position, anchor = UiResponsive.HudChromeSlot(
						path,
						ctx.vp,
						simRect(level, ctx),
						simRect(turbo, ctx),
						hudPairShown(ctx)
					)
				else
					ctx.unsupported[path] = "missing runtime layout dependency"
				end
			elseif path == UiResponsive.BossButton.Path then
				size, position = UiResponsive.BossButtonPlace(ctx.vp, GuiService.TopbarInset)
			elseif path == UiResponsive.TeamButton.Path then
				size, position = UiResponsive.TeamButtonPlace(ctx.vp)
			end
			-- The compact roll's top and height are fitCompact's for the live screen: both follow the simulated one
			local compactTop = path == "RollToast/Toast" and not liveVp and K.compactTop(base, ctx.vp, ctx)
			if compactTop then
				position = UDim2.new(position.X.Scale, position.X.Offset, 0, compactTop - base.y)
			end
			local w, h = sizeIn(obj, size, base, ctx, c)
			if compactTop then
				local level = findPath(UiSpec.HudPair.Level)
				local top = compactTop
				h = K.compactFigureHeight((ctx.vp or viewport()).Y, top, level and simRect(level, ctx))
					+ UiSpec.Compact.ExtraHeight
			end
			local x = base.x + base.w * position.X.Scale + c * position.X.Offset - anchor.X * w
			local y = base.y + base.h * position.Y.Scale + c * position.Y.Offset - anchor.Y * h
			r = R(x, y, w, h)
		end
	end
	ctx.cache[obj] = r
	return r
end

-- Rect function for a UiSpec.Viewports entry ("current": the engine's rects, the roll cards at their contract rect).
local function provider(vpSpec)
	if not vpSpec.Size then
		local cardCtx = { vp = viewport(), cache = {}, unsupported = {} }
		return function(obj)
			if cardKind(obj) then
				return simRect(obj, cardCtx)
			end
			return realRect(obj)
		end,
			viewport(),
			{ unsupported = {} }
	end
	local ctx = { vp = vpSpec.Size, cache = {}, unsupported = {} }
	return function(obj)
		return simRect(obj, ctx)
	end, vpSpec.Size, ctx
end

-- A roll card's contract rect on the live viewport.
local function nominalOf(obj)
	return simRect(obj, { vp = viewport(), cache = {}, unsupported = {} })
end

local function sameRect(a, b)
	return math.abs(a.x - b.x) <= TOL
		and math.abs(a.y - b.y) <= TOL
		and math.abs(a.w - b.w) <= TOL
		and math.abs(a.h - b.h) <= TOL
end

-- Where a settled roll card differs from its contract rect: its live properties solved at every UiSpec viewport,
-- and the engine's rect on the live one. Empty when it sits exactly at the contract place everywhere.
local function liveVsNominal(obj)
	local bad = {}
	for _, vpSpec in UiSpec.Viewports do
		local vp = vpSpec.Size or viewport()
		local liveR = simRect(obj, { vp = vp, cache = {}, unsupported = {}, live = true })
		local nom = simRect(obj, { vp = vp, cache = {}, unsupported = {} })
		if not sameRect(liveR, nom) then
			table.insert(bad, vpSpec.Name .. " " .. rstr(liveR) .. " want " .. rstr(nom))
		end
	end
	local real, nom = realRect(obj), nominalOf(obj)
	if not sameRect(real, nom) then
		table.insert(bad, "engine " .. rstr(real) .. " want " .. rstr(nom))
	end
	return bad
end

-- The part of obj's rect that can be seen/clicked: cut by every ClipsDescendants ancestor (ScrollingFrames).
local function clipped(obj, rectOf)
	local r = rectOf(obj)
	local node = obj.Parent
	while r and node and not node:IsA("LayerCollector") do
		if node:IsA("GuiObject") and node.ClipsDescendants then
			r = intersection(r, rectOf(node))
		end
		node = node.Parent
	end
	return r
end

-- Where a label's text is actually drawn (TextService estimate), or nil when it draws nothing.
-- scale: the UIScale factor over the label, which draws its text that much smaller or larger (K.textScale).
local function textRect(label, r, scale)
	if label.Text == "" or label.TextTransparency >= 0.99 then
		return nil
	end
	if label.TextScaled then
		return r
	end
	local ok, size = pcall(function()
		return TextService:GetTextSize(
			label.Text,
			label.TextSize * (scale or 1),
			label.Font,
			Vector2.new(label.TextWrapped and math.max(r.w, 1) or 100000, 100000)
		)
	end)
	if not ok then
		return r
	end
	local w, h = size.X, size.Y
	if label.TextWrapped or label.TextTruncate ~= Enum.TextTruncate.None then
		w = math.min(w, r.w)
	end
	local x, y = r.x, r.y
	if label.TextXAlignment == Enum.TextXAlignment.Center then
		x = r.x + (r.w - w) / 2
	elseif label.TextXAlignment == Enum.TextXAlignment.Right then
		x = r.x + r.w - w
	end
	if label.TextYAlignment == Enum.TextYAlignment.Center then
		y = r.y + (r.h - h) / 2
	elseif label.TextYAlignment == Enum.TextYAlignment.Bottom then
		y = r.y + r.h - h
	end
	return R(x, y, w, h)
end

-- GetGuiObjectsAtPosition takes the same space as AbsolutePosition of an inset-respecting ScreenGui.
local function hitsAt(sx, sy)
	local tl = inset()
	local ok, list = pcall(function()
		return playerGui:GetGuiObjectsAtPosition(sx - tl.X, sy - tl.Y)
	end)
	return ok and list or {}
end

---------------------------------------------------------------------------------------------------------------
-- Live state recorders (Init runs when the harness starts so events before the run are seen)

local events = {
	rolls = {},
	npcStart = nil,
	lastLose = nil,
	loses = {},
	turbos = {},
	rollsChanged = 0,
	recs = {}, -- one roll-animation record per RollResult (UiScenarios.SampleRoll)
	announces = {}, -- Remotes.RollAnnounce events
	oddsFixtureAt = nil, -- os.clock() of the last UiSpec.RollOdds.Attr change (a displayed-odds fixture was planted)
	oddsRestore = nil, -- puts back the panels the displayed-odds fixture closed (setPanels' restore function)
	chat = {}, -- TextChatService.MessageReceived
}

-- Topmost visible object at the centre of each always-on button, and whether it belongs to `gui`.
local function coversButtons(gui)
	local missed = {}
	for _, guiName in declaredGuis() do
		for _, p in UiSpec.Guis[guiName].AlwaysOn or {} do
			local b = findPath(guiName .. "/" .. p)
			if b and b:IsA("GuiButton") and effectivelyVisible(b) then
				local cx, cy = centre(realRect(b))
				local top = hitsAt(cx, cy)[1]
				if not (top and top:IsDescendantOf(gui)) then
					table.insert(missed, guiName .. "/" .. p .. " topmost=" .. (top and pathOf(top) or "nothing"))
				end
			end
		end
	end
	return missed
end

-- Samples the loser screen around a Result Lose: shown and on top shortly after it, hidden after the next
-- Reset / Start / Stop (UiSpec.Waits.LoserHideGrace later).
local function recordLose(event)
	local rec = { t = os.clock(), event = event }
	table.insert(events.loses, rec)
	task.wait(UiSpec.Waits.LoserShowGrace)
	local gui = playerGui:FindFirstChild("LoserScreen")
	rec.shown = gui ~= nil and gui.Enabled
	if gui then
		local highest, who = -math.huge, "none"
		for _, other in playerGui:GetChildren() do
			if
				other ~= gui
				and other:IsA("ScreenGui")
				and other.Enabled
				and not UiSpec.IgnoreGuis[other.Name]
				and other.DisplayOrder >= highest
			then
				highest, who = other.DisplayOrder, other.Name
			end
		end
		rec.order = gui.DisplayOrder
		rec.highestOther = ("%s (%s)"):format(tostring(highest), who)
		rec.onTop = gui.DisplayOrder > highest
		rec.coverMissed = coversButtons(gui)
	end
	-- The recap (docs/NPC_RACER_SPEC.md "Loser screen", owner 2026-10-27), read once its rows have appeared
	task.wait(math.max(0, UiSpec.Loser.RecapAt - (os.clock() - rec.t)))
	gui = playerGui:FindFirstChild("LoserScreen")
	if gui and gui.Enabled then
		local recap = { texts = {}, fonts = {} }
		for _, name in UiSpec.Loser.Labels do
			local l = gui:FindFirstChild(name, true)
			recap.texts[name] = l and l:IsA("TextLabel") and l.Text or nil
		end
		local countdown = gui:FindFirstChild(UiSpec.Loser.Countdown, true)
		recap.countdown = countdown ~= nil
			and countdown:IsA("Frame")
			and countdown:FindFirstChild("Fill") ~= nil
			and countdown.Fill:IsA("GuiObject")
		for _, o in gui:GetDescendants() do
			if (o:IsA("TextLabel") or o:IsA("TextButton")) and not FX.themeFont(o.FontFace.Family) then
				table.insert(recap.fonts, pathOf(o))
			end
		end
		rec.recap = recap
	end
end

-- docs/NPC_RACER_SPEC.md "Loser screen": shown for LOSE_SCREEN_SECONDS, hidden at once on the next Stop, and on the
-- next Start / Reset once that time is up (they never cut the recap short). So a Start / Reset that arrives early
-- (a real race's next Start, or network timing) is judged LoserHideGrace after the recap's time, not after it.
function K.recordAfterLose(kind)
	local rec = events.loses[#events.loses]
	if not rec or rec.after then
		return
	end
	rec.after = kind
	if kind ~= "Stop" then
		task.wait(math.max(0, rec.t + NpcConfig.LOSE_SCREEN_SECONDS - os.clock()))
	end
	task.wait(UiSpec.Waits.LoserHideGrace)
	local gui = playerGui:FindFirstChild("LoserScreen")
	rec.hiddenAfter = gui ~= nil and gui.Enabled == false
	rec.done = true
end

function UiScenarios.Init()
	if not legacyObserver then
		legacyObserver = K.UiLegacyControls.Observe({
			player = player,
			playerGui = playerGui,
			find = findPath,
			frames = frames,
			check = check,
			visible = effectivelyVisible,
			rect = realRect,
			centre = centre,
			hits = hitsAt,
		})
	end
	UiDuel.Observe({
		check = check,
		checkList = checkList,
		find = findPath,
		frames = frames,
		visible = effectivelyVisible,
		rect = realRect,
		viewport = viewport,
		player = player,
		playerGui = playerGui,
	})
	player:GetAttributeChangedSignal("Rolls"):Connect(function()
		events.rollsChanged = os.clock()
	end)
	player:GetAttributeChangedSignal(UiSpec.RollOdds.Attr):Connect(function()
		events.oddsFixtureAt = os.clock()
		-- A displayed-odds fixture was planted (restore clears the attribute): close every PanelSwitch panel now,
		-- before the planted roll arrives (the fixture first waits out the longest roll animation). An open panel,
		-- e.g. the offline RacerWelcome on join, rightly hides the compact roll (CLAUDE.md UI rules), which would
		-- make roll_odds_compact_odds judge a hidden card. rollOddsChecks puts the panels back afterwards.
		if player:GetAttribute(UiSpec.RollOdds.Attr) ~= nil and not events.oddsRestore then
			events.oddsRestore = true -- claimed before setPanels yields
			task.spawn(function()
				events.oddsRestore = setPanels({})
			end)
		end
	end)
	pcall(function()
		TextChatService.MessageReceived:Connect(function(msg)
			table.insert(events.chat, {
				text = msg.Text,
				channel = msg.TextChannel and msg.TextChannel.Name or "",
				system = msg.TextSource == nil,
				t = os.clock(),
			})
		end)
	end)
	task.spawn(function()
		-- no timeout: on a fresh Play the server builds every track before RaceService / GachaService make Remotes
		local remotes = ReplicatedStorage:WaitForChild("Remotes")
		task.spawn(function()
			local roll = remotes:WaitForChild("RollResult")
			if roll then
				roll.OnClientEvent:Connect(function(id, isNew, turboMulti, emphasized, scrapMoney, luck, interval)
					local ev = {
						id = id,
						isNew = isNew,
						scrapMoney = scrapMoney, -- duplicates pay $0 now (UiSpec.Showcase.CopyBadgeText)
						turboMulti = type(turboMulti) == "number" and turboMulti or 1,
						emphasized = emphasized == true,
						luck = luck, -- as sent (6th argument, docs/ROLL_ANIMATION_SPEC.md); nil when not sent
						interval = interval, -- the player's roll interval (last argument); nil when not sent = the base
						rolls = player:GetAttribute("Rolls"), -- set by the server before it fires RollResult
						t = os.clock(),
						panelsOpen = {}, -- declared panels open when the roll arrived (roll_odds_*_no_panel_open)
					}
					for _, p in allPanels() do
						local o = findPath(p)
						if o and o:IsA("GuiObject") and o.Visible then
							table.insert(ev.panelsOpen, p)
						end
					end
					table.insert(events.rolls, ev)
					ev.n = #events.rolls
					-- Behind the loading screen nothing shows and the client stalls on assets (design doc 4.24): the roll
					-- still counts (n, RollSerial), but its animation is not judged.
					if playerGui:FindFirstChild("LoadingScreen") then
						return
					end
					if ev.turboMulti > 1 then
						task.spawn(UiScenarios.SampleTurbo, ev)
					end
					task.spawn(UiScenarios.SampleRoll, ev)
				end)
			end
		end)
		task.spawn(function()
			local ann = remotes:WaitForChild(UiSpec.Announce.Remote)
			if ann and ann:IsA("RemoteEvent") then
				ann.OnClientEvent:Connect(function(userId, displayName, id, rolls)
					table.insert(events.announces, {
						userId = userId,
						displayName = displayName,
						id = id,
						rolls = rolls,
						t = os.clock(),
					})
				end)
			end
		end)
		task.spawn(function()
			local npc = remotes:WaitForChild("NpcRace")
			if npc then
				npc.OnClientEvent:Connect(function(event)
					if type(event) ~= "table" then
						return
					end
					if event.Type == "Start" then
						events.npcStart = event
					end
					if event.Type == "Result" and event.Result == "Lose" then
						events.lastLose = os.clock()
						task.spawn(recordLose, event)
					elseif event.Type == "Reset" or event.Type == "Start" or event.Type == "Stop" then
						task.spawn(K.recordAfterLose, event.Type)
					end
				end)
			end
		end)
	end)
end

-- Design doc 4.24: while the loading screen is up, note its backdrop's layout and every bar reading (fill, Status text)
FX.loading = { seen = false, backdrop = nil, readings = {} }
function FX.sampleLoading(gui)
	local back = gui:FindFirstChild("Back")
	local backdrop, logo = back and back:FindFirstChild("Backdrop"), back and back:FindFirstChild("Logo")
	local track = back and back:FindFirstChild("Track")
	local fill, status = track and track:FindFirstChild("Fill"), back and back:FindFirstChild("Status")
	FX.loading.seen = true
	if not FX.loading.backdrop and backdrop and logo and track then
		local size, at = gui.AbsoluteSize, backdrop.AbsolutePosition
		FX.loading.backdrop = {
			isImage = backdrop:IsA("ImageLabel"),
			crop = backdrop:IsA("ImageLabel") and backdrop.ScaleType == Enum.ScaleType.Crop,
			covers = at.X <= 0.5
				and at.Y <= 0.5
				and backdrop.AbsoluteSize.X >= size.X - 1
				and backdrop.AbsoluteSize.Y >= size.Y - 1,
			behind = backdrop.ZIndex < logo.ZIndex and backdrop.ZIndex < track.ZIndex,
		}
	end
	if fill and status then
		table.insert(FX.loading.readings, { fill = fill.Size.X.Scale, text = status.Text })
	end
end

local function waitGuis()
	-- The loading screen draws over everything and swallows every click until the game has loaded
	local loading = os.clock() + UiSpec.Waits.LoadingScreen
	while playerGui:FindFirstChild("LoadingScreen") and os.clock() < loading do
		pcall(FX.sampleLoading, playerGui:FindFirstChild("LoadingScreen"))
		task.wait(0.2)
	end
	local deadline = os.clock() + UiSpec.Waits.GuiAppear
	for _, name in declaredGuis() do
		playerGui:WaitForChild(name, math.max(0.1, deadline - os.clock()))
	end
end

local function attr(name)
	return player:GetAttribute(name)
end

local function owned(id)
	local data = player:FindFirstChild("GachaData")
	return data ~= nil and data:FindFirstChild(id) ~= nil
end

-- The roll animation shows catalog rarity. The server's luck remains gameplay-only and is still recorded in the
-- RollResult payload for diagnostics and compatibility.
local function oddsText(chance, _luck)
	return HudFormat.Odds(chance)
end

local function hasNumber(text, n)
	return string.find(" " .. (text or "") .. " ", "%f[%d]" .. tostring(n) .. "%f[%D]") ~= nil
end

---------------------------------------------------------------------------------------------------------------
-- Turbo HUD helpers for RacerHud/Turbo.

local function turboEvery()
	local every = attr("TurboEvery")
	return type(every) == "number" and every >= 1 and every or (GachaConfig.TURBO_EVERY or 10)
end

local function turboLuck()
	local multi = attr("TurboMulti")
	return type(multi) == "number" and multi > 1 and multi
		or (type(GachaConfig.TURBO_LUCK) == "number" and GachaConfig.TURBO_LUCK or UiSpec.Turbo.FallbackMulti)
end

function K.turboProgress(rolls)
	local count = attr("TurboCount")
	if type(count) == "number" then
		return math.max(0, math.floor(count))
	end
	if type(GachaConfig.TurboProgress) == "function" then
		return GachaConfig.TurboProgress(rolls)
	end
	return math.floor(rolls or 0) % turboEvery()
end

local function fmtNum(n)
	return ("%g"):format(n)
end

-- The roll fixtures leave room (Server/ServerTest/UiTestSetup makeBagRoom): a full bag stops every roll (design doc 4.41).
function K.checkBagRoom(res, tag)
	check(
		res,
		"bag_has_room_" .. tag,
		tostring(attr("BagUsed")) .. "/" .. tostring(attr("BagCap")),
		"BagFull false",
		attr("BagFull") ~= true
	)
end

-- A pass owner's rolls (2x Auto-Roll, Extra Rolls) refill the bag within one long scenario, so its waits ask for room again: the
-- fixture's makeBagRoom leaves a bag below half full alone and never touches one a bag fixture holds on purpose.
function K.keepBagRoom(res)
	local ok, err = UiScenarios.RequestSetup("auto_roll_on")
	if not ok then
		check(res, "bag_room_setup", tostring(err), "ok", false)
	end
end

-- HudFormat.Multi(n) ("x1.5", docs/HUD_LAYOUT_SPEC.md section 8) appears in text and is not followed by another digit
-- or point (so "x1.50" or "x1.375" never pass for x1.5 / x1.38).
local function multiIn(text, n)
	local want = HudFormat.Multi(n)
	local at = string.find(text or "", want, 1, true)
	return at ~= nil and not string.match(string.sub(text, at + #want, at + #want), "[%d%.]"), want
end

-- Every visible text inside obj (itself included), joined: a button may draw its label with child labels.
local function allText(obj)
	if not obj then
		return ""
	end
	local list = {}
	-- The Rebirth tile's free-points badge (UiSpec.Hud.PointsBadge, HUD_LAYOUT_SPEC section 1) is not its label
	local badge = findPath(UiSpec.Hud.PointsBadge)
	for _, o in { obj, table.unpack(obj:GetDescendants()) } do
		-- HudChrome badge(): every tile's red count badge is a TextLabel named Badge, not the label either
		-- Design doc 4.40: the tile's keybind letter (a TextLabel named Key) is not its label either
		local inBadge = o.Name == "PointsBadge"
			or o.Name == "Badge"
			or o.Name == "Key"
			or (badge ~= nil and (o == badge or o:IsDescendantOf(badge)))
		if not inBadge and (o:IsA("TextLabel") or o:IsA("TextButton")) and o.Text ~= "" and o.Visible then
			table.insert(list, o.Text)
		end
	end
	return table.concat(list, " ")
end

local function sameColour(a, b)
	return a ~= nil
		and b ~= nil
		and math.abs(a.R - b.R) < 0.01
		and math.abs(a.G - b.G) < 0.01
		and math.abs(a.B - b.B) < 0.01
end

-- TurboBar/Fill width as a fraction of TurboBar (a hidden Fill is an empty bar).
local function fillFraction()
	local bar = findPath(UiSpec.Hud.Turbo)
	local fill = findPath(UiSpec.Hud.TurboFill)
	if not (bar and fill and fill:IsA("GuiObject")) then
		return nil
	end
	local bw = realRect(bar).w
	if bw <= 0 then
		return nil
	end
	return effectivelyVisible(fill) and realRect(fill).w / bw or 0
end

-- TurboPop's text, whether it is clearly showing, and whether it is gone (hidden or fully transparent).
local function popState()
	local textObj = findPath(UiSpec.Hud.TurboLabel)
	if not (textObj and textObj:IsA("TextLabel")) then
		return nil, false, true
	end
	local visible = effectivelyVisible(textObj) and textObj.TextTransparency < 0.5
	local shown = visible and string.sub(textObj.Text, 1, 6) == "TURBO "
	local gone = not visible or string.sub(textObj.Text, 1, 11) == "TURBO LUCK "
	return textObj.Text, shown, gone
end

-- Samples the turbo animation around one turbo RollResult: TurboPop shown TurboPopShow s after it, hidden and
-- the bar back to TurboProgress (0) TurboPopHide s after it. Isolated = no other roll arrived meanwhile.
function UiScenarios.SampleTurbo(ev)
	-- The extra-roll passes as they are at this roll: GachaService.RollTick rolls them right after it, and a later
	-- scenario may judge this record after no_passes changed them
	local rec = {
		ev = ev,
		extras = (attr("Pass_extra_roll_1") == true and 1 or 0) + (attr("Pass_extra_roll_2") == true and 1 or 0),
	}
	table.insert(events.turbos, rec)
	task.wait(UiSpec.Waits.TurboPopShow)
	rec.shownText, rec.shown = popState()
	local hideBy = math.min(UiSpec.Waits.TurboPopHide, (ev.interval or math.huge) - UiSpec.Waits.TurboBeforeNext)
	task.wait(hideBy - UiSpec.Waits.TurboPopShow)
	local _, _, gone = popState()
	rec.gone = gone
	rec.rolls = attr("Rolls")
	rec.isolated = true
	for _, other in events.rolls do
		if other ~= ev and other.t >= ev.t and other.t <= os.clock() then
			rec.isolated = false
		end
	end
	-- The pop holds the bar full (RacerUiController turboPopUntil), so the fill is read once the pop has ended; rolls
	-- that arrive by then may each add one step to it.
	task.wait(math.max(0, ev.t + UiSpec.Waits.TurboFillSettle - os.clock()))
	rec.fill = fillFraction()
	rec.laterRolls = 0
	for _, other in events.rolls do
		if other ~= ev and other.t >= ev.t and other.t <= os.clock() then
			rec.laterRolls += 1
		end
	end
	rec.done = true
end

---------------------------------------------------------------------------------------------------------------
-- Roll showcase helpers (RollShowcase, owner's revision of docs/SPAWN_AND_ROLLS_SPEC.md section 5)

local function showcaseParts()
	local gui = playerGui:FindFirstChild(UiSpec.Showcase.Gui)
	local backdrop = gui and gui:FindFirstChild(UiSpec.Showcase.Backdrop)
	local card = gui and gui:FindFirstChild(UiSpec.Showcase.Card, true)
	return gui, backdrop, card
end

-- "open": enabled, backdrop and card shown; "closed": neither shown; "partial" otherwise; "missing": no gui.
local function showcaseState()
	local gui, backdrop, card = showcaseParts()
	if not gui then
		return "missing"
	end
	local b = backdrop ~= nil and backdrop:IsA("GuiObject") and effectivelyVisible(backdrop)
	local c = card ~= nil and card:IsA("GuiObject") and effectivelyVisible(card)
	if b and c then
		return "open"
	elseif not b and not c then
		return "closed"
	end
	return "partial"
end

local function blurState()
	local blur = K.Lighting:FindFirstChild(UiSpec.Showcase.Blur)
	if not blur then
		return "missing"
	elseif not blur:IsA("BlurEffect") then
		return "not a BlurEffect: " .. blur.ClassName
	end
	return blur.Enabled and "enabled" or "disabled"
end

local function luminance(c)
	return 0.2126 * c.R + 0.7152 * c.G + 0.0722 * c.B
end

-- A text in the rarity colour; Secret (near-black) must be readable instead (light text).
local function rarityColourProblem(label, rarity)
	if not label.TextColor3 then
		return nil
	end
	if rarity == "Secret" then
		local l = luminance(label.TextColor3)
		if l < UiSpec.Showcase.SecretMinLuminance then
			return ("%s Secret text not readable (luminance %.2f < %.2f)"):format(
				label.Name,
				l,
				UiSpec.Showcase.SecretMinLuminance
			)
		end
	elseif not sameColour(label.TextColor3, GachaConfig.RARITY_COLORS[rarity]) then
		return ("%s colour %s want %s"):format(label.Name, tostring(label.TextColor3), rarity)
	end
	return nil
end

-- What is wrong with a roll card (compact or enlarged) as the card for roll event `ev` once it has landed (empty
-- when it shows the roll's truth).
-- The enlarged card's content parts (UiSpec.Showcase.ContentParts) that are shown but not inside the card's rect.
local function contentOutside(card)
	local bad = {}
	local cardRect = realRect(card)
	for _, name in UiSpec.Showcase.ContentParts do
		local o = card:FindFirstChild(name, true)
		if o and o:IsA("GuiObject") and effectivelyVisible(o) and not contains(cardRect, realRect(o)) then
			table.insert(bad, name .. rstr(realRect(o)) .. " outside the card")
		end
	end
	local vp = viewport()
	local screen = R(0, 0, vp.X, vp.Y)
	local gui = guiOf(card)
	for _, name in UiSpec.Showcase.ScreenBoundParts do
		local o = card:FindFirstChild(name, true)
		if o and o:IsA("GuiObject") and effectivelyVisible(o) then
			local r = realRect(o)
			if not contains(screen, r) then
				table.insert(bad, name .. rstr(r) .. " off the screen")
			end
			for _, otherName in { UiSpec.Showcase.AutoButton.Path, UiSpec.Showcase.Hint } do
				local other = gui and gui:FindFirstChild(otherName, true)
				if
					other
					and other:IsA("GuiObject")
					and effectivelyVisible(other)
					and intersects(r, realRect(other))
				then
					table.insert(bad, name .. rstr(r) .. " overlaps " .. otherName .. rstr(realRect(other)))
				end
			end
		end
	end
	return bad
end

-- The enlarged card's animated body (UiSpec.Showcase.Body) is back at 1x (within RollAnim.SettledTolerance of the
-- card's width): the LAND_POP has settled, so its parts' geometry is the resting one.
function K.cardBodySettled(card)
	local gui = guiOf(card)
	local body = gui and findPath(gui.Name .. "/" .. UiSpec.Showcase.Body)
	if not (body and body:IsA("GuiObject")) or card.AbsoluteSize.X <= 0 then
		return true
	end
	return math.abs(body.AbsoluteSize.X / card.AbsoluteSize.X - 1) <= UiSpec.RollAnim.SettledTolerance
end

-- A roll Viewport's rig built by RunnerFactory.build for `id` (RunnerFactory marks each rig with its CharacterId).
function K.modelOf(view, id)
	for _, d in view and view:GetDescendants() or {} do
		if d:IsA("Model") and d:GetAttribute("CharacterId") == id then
			return d
		end
	end
	return nil
end

-- docs/CHARACTER_GACHA_SPEC.md "Digital art portrait": a character's registered image, as Components.PortraitImage
-- reads it (a variant wears its model's), or nil with no entry yet.
function K.portraitImage(id)
	local spec = CharacterCatalog.Get(id)
	local registry = require(Shared:WaitForChild("CharacterPortraits"))
	return spec and (registry[spec.Id] or registry[spec.Model or spec.Id]) or nil
end

-- The portrait the roll must draw: registered and loaded. Anything else falls back to the rig.
function K.portraitLoaded(id)
	local image = K.portraitImage(id)
	return image ~= nil
		and game:GetService("ContentProvider"):GetAssetFetchStatus(image) == Enum.AssetFetchStatus.Success
end

-- A roll view's own Portrait while it shows, else nil.
function K.shownPortrait(view)
	local portrait = view and view:FindFirstChild("Portrait")
	return portrait and portrait:IsA("ImageLabel") and portrait.Visible and portrait or nil
end

-- What a roll view draws for `id`: its portrait's image or its rig, nil when it draws neither (or another's image).
function K.figureOf(view, id)
	local portrait = K.shownPortrait(view)
	if portrait then
		return portrait.Image == K.portraitImage(id) and portrait.Image or nil
	end
	return K.modelOf(view, id)
end

-- docs/ROLL_ANIMATION_SPEC.md "Accuracy", docs/CHARACTER_GACHA_SPEC.md "Digital art portrait": the view shows the rolled
-- character's own loaded portrait and no rig, or with none its own model. spec.Model == nil means "wears its own model",
-- not "no model": "?" shows only when there is neither, which no rollable character is.
function K.modelProblems(view, placeholder, id)
	local bad = {}
	local portrait = K.shownPortrait(view)
	if portrait then
		local want = K.portraitImage(id)
		if portrait.Image ~= want then
			table.insert(bad, ("Portrait %s want %s for %s"):format(portrait.Image, tostring(want), tostring(id)))
		end
	else
		if K.portraitLoaded(id) then
			table.insert(bad, "the loaded portrait of " .. tostring(id) .. " is not shown")
		end
		local RunnerFactory = require(Shared:WaitForChild("RunnerFactory"))
		if not RunnerFactory.HasModel(id) then
			table.insert(bad, "RunnerFactory.HasModel(" .. tostring(id) .. ") is false for a rollable character")
		end
		local model = K.modelOf(view, id)
		if not model then
			table.insert(bad, "Viewport lacks a Model built for " .. tostring(id))
		elseif not model:FindFirstChildWhichIsA("BasePart", true) then
			table.insert(bad, "the Model built for " .. tostring(id) .. " has no parts")
		end
	end
	for _, d in view and view:GetDescendants() or {} do
		local other = d:IsA("Model") and d:GetAttribute("CharacterId")
		if other and (portrait or other ~= id) then
			table.insert(bad, "Viewport also holds a Model of " .. tostring(other))
		end
	end
	if placeholder and effectivelyVisible(placeholder) then
		table.insert(bad, 'Placeholder "?" shown for a rollable character')
	end
	return bad
end

-- docs/ROLL_ANIMATION_SPEC.md "Bust framing", from the view's camera: Head and its hair are inside the view (not cut at
-- the top or the sides); the view's bottom edge is below the head; and nothing shows below the capped torso bottom:
-- it lies past the view's edge, or the Viewport's BottomFade has faded the figure out there (the legs stay in the view
-- rect on a slim figure, whose width sets the camera distance, but are invisible). A drawn portrait is cut already.
function K.bustProblems(view, id)
	if K.shownPortrait(view) then
		return {}
	end
	local model = K.modelOf(view, id)
	local camera = view and view.CurrentCamera
	local head, torso = model and model:FindFirstChild("Head"), model and model:FindFirstChild("Torso")
	if not (head and torso and camera) then
		return { tostring(id) .. ": no Model, Head, Torso or camera to measure" }
	end
	local cfg = UiSpec.RollAnim
	local tanY = math.tan(math.rad(camera.FieldOfView) / 2)
	local tanX = tanY * view.AbsoluteSize.X / math.max(view.AbsoluteSize.Y, 1)
	-- A world point in view units: -1 and 1 are the view's edges
	local function project(point)
		local p = camera.CFrame:PointToObjectSpace(point)
		local depth = -p.Z
		if depth <= 0 then
			return math.huge, math.huge
		end
		return p.X / (tanX * depth), p.Y / (tanY * depth)
	end
	local bad = {}
	local tops = { head }
	for _, d in model:GetDescendants() do
		local isHair = d:IsA("BasePart")
			and d ~= head
			and d.Transparency < 1
			and (d:IsDescendantOf(head) or string.find(string.lower(d.Name), "hair", 1, true) ~= nil)
		if isHair then
			table.insert(tops, d)
		end
	end
	for _, part in tops do
		local cut = false
		for _, x in { -0.5, 0.5 } do
			for _, y in { -0.5, 0.5 } do
				for _, z in { -0.5, 0.5 } do
					local vx, vy = project(part.CFrame * Vector3.new(x * part.Size.X, y * part.Size.Y, z * part.Size.Z))
					cut = cut or math.abs(vx) > cfg.FigureFitSlack or math.abs(vy) > cfg.FigureFitSlack
				end
			end
		end
		if cut then
			table.insert(bad, tostring(id) .. " cut off at " .. part.Name)
		end
	end
	local _, headBottom = project(head.CFrame * Vector3.new(0, -head.Size.Y / 2, 0))
	if headBottom <= -1 then
		table.insert(bad, ("%s view edge not below the head (%.2f)"):format(tostring(id), headBottom))
	end
	local bottomY = torso.Position.Y - math.min(torso.Size.Y / 2, cfg.BustTorsoHalf)
	local _, torsoBottom = project(Vector3.new(torso.Position.X, bottomY, torso.Position.Z))
	local fraction = (1 - torsoBottom) / 2 -- of the view's height from its top: BottomFade's time at Rotation 90
	if fraction < 1 then
		local fade = view:FindFirstChild("BottomFade")
		if not (fade and fade:IsA("UIGradient") and fade.Rotation == 90) then
			table.insert(bad, tostring(id) .. " shows below the Torso: no BottomFade UIGradient at Rotation 90")
		else
			local keys = fade.Transparency.Keypoints
			local shown = keys[#keys].Value
			for i = 2, #keys do
				if fraction <= keys[i].Time then
					local a, b = keys[i - 1], keys[i]
					local along = (fraction - a.Time) / math.max(b.Time - a.Time, 1e-6)
					shown = a.Value + (b.Value - a.Value) * math.max(along, 0)
					break
				end
			end
			if shown < cfg.BustFadeMin then
				table.insert(
					bad,
					("%s shows below the Torso: fade %.2f at view fraction %.2f"):format(tostring(id), shown, fraction)
				)
			end
		end
	end
	return bad
end

-- skipGeometry: leave out contentOutside (SampleRoll measures it once the body has settled from LAND_POP).
local function cardProblems(card, ev, skipGeometry)
	if not card then
		return { "no card" }
	end
	if not ev then
		return { "no RollResult received yet" }
	end
	local spec = CharacterCatalog.Get(ev.id)
	if not spec then
		return { "roll id " .. tostring(ev.id) .. " not in CharacterCatalog" }
	end
	local function part(name)
		return card:FindFirstChild(name, true)
	end
	local bad = skipGeometry and {} or contentOutside(card)
	local name = part("CharacterName")
	if not (name and name:IsA("TextLabel") and name.Text == spec.Name and effectivelyVisible(name)) then
		table.insert(bad, ("CharacterName %q want %q"):format(name and name.Text or "nil", spec.Name))
	end
	local rarity = part("Rarity")
	if not (rarity and rarity:IsA("TextLabel") and rarity.Text == spec.Rarity and effectivelyVisible(rarity)) then
		table.insert(bad, ("Rarity %q want %q"):format(rarity and rarity.Text or "nil", spec.Rarity))
	else
		local problem = rarityColourProblem(rarity, spec.Rarity)
		if problem then
			table.insert(bad, problem)
		end
	end
	local odds = part("Odds")
	local wantOdds = oddsText(spec.Chance, ev.luck)
	if not (odds and odds:IsA("TextLabel") and odds.Text == wantOdds and effectivelyVisible(odds)) then
		table.insert(bad, ("Odds %q want %q"):format(odds and odds.Text or "nil", wantOdds))
	else
		local problem = rarityColourProblem(odds, spec.Rarity)
		if problem then
			table.insert(bad, problem)
		end
	end
	local multi = part("SpeedMulti")
	-- The card's SpeedMulti label shows the character's cruise ("90 studs/s") or its contract alias ("Cruise 90
	-- studs/s"), HudFormat.RateText(RaceConfig.Cruise(spec)): cruise is fixed by rarity x category (design doc 4.13)
	local cruiseText = HudFormat.RateText(RaceConfig.Cruise(spec))
	local wantMulti = UiSpec.Showcase.SpeedText:format(cruiseText)
	local wantAlias = UiSpec.Showcase.SpeedAliasText:format(cruiseText)
	if not (multi and multi:IsA("TextLabel") and (multi.Text == wantMulti or multi.Text == wantAlias)) then
		table.insert(bad, ("SpeedMulti %q want %q"):format(multi and multi.Text or "nil", wantMulti))
	end
	local newBadge = part("NewBadge")
	local isNew = ev.isNew == true
	if not newBadge then
		table.insert(bad, "no NewBadge")
	elseif effectivelyVisible(newBadge) ~= isNew then
		table.insert(bad, ("NewBadge shown=%s want %s"):format(tostring(effectivelyVisible(newBadge)), tostring(isNew)))
	end
	-- Duplicates are kept as copies (docs/WORKSHOP_SPEC.md "5b. Showcase", owner 2026-10-22): the server pays $0 and
	-- the copy badge says "+1 COPY" on a duplicate (never a Money amount); hidden on a new character.
	-- An auto sold roll (design doc 4.41, owner 2026-11-09, ea04044) pays its sale as scrapMoney and shows no badge.
	local sold = type(ev.scrapMoney) == "number" and ev.scrapMoney > 0
	if ev.scrapMoney ~= nil and ev.scrapMoney ~= 0 and not sold then
		table.insert(bad, ("RollResult scrapMoney %s want 0"):format(tostring(ev.scrapMoney)))
	end
	local copyBadge = part(UiSpec.Showcase.CopyBadge)
	local copyText = UiSpec.Showcase.CopyBadgeText
	if not copyBadge then
		table.insert(bad, "no " .. UiSpec.Showcase.CopyBadge)
	elseif isNew or sold then
		if effectivelyVisible(copyBadge) then
			table.insert(bad, UiSpec.Showcase.CopyBadge .. " shown on a new or sold roll")
		end
	else
		local text = allText(copyBadge)
		if
			not effectivelyVisible(copyBadge)
			or not string.find(text, copyText, 1, true)
			or string.find(text, "$", 1, true)
		then
			table.insert(
				bad,
				("%s shown=%s %q want %q on a duplicate"):format(
					UiSpec.Showcase.CopyBadge,
					tostring(effectivelyVisible(copyBadge)),
					text,
					copyText
				)
			)
		end
	end
	local turbo = part("TurboBadge")
	local isTurbo = ev.turboMulti > 1
	if not turbo then
		table.insert(bad, "no TurboBadge")
	elseif effectivelyVisible(turbo) ~= isTurbo then
		table.insert(
			bad,
			("TurboBadge shown=%s want %s"):format(tostring(effectivelyVisible(turbo)), tostring(isTurbo))
		)
	elseif isTurbo then
		local want = "TURBO x" .. fmtNum(ev.turboMulti)
		if not string.find(allText(turbo), want, 1, true) then
			table.insert(bad, ("TurboBadge %q want %q"):format(allText(turbo), want))
		end
	end
	local view = part("Viewport")
	if not (view and view:IsA("ViewportFrame")) then
		table.insert(bad, "no Viewport ViewportFrame")
	end
	for _, problem in K.modelProblems(view, part("Placeholder"), spec.Id) do
		table.insert(bad, problem)
	end
	return bad
end

local function showcaseCardProblems(ev)
	local _, _, card = showcaseParts()
	if not card then
		return { "no " .. UiSpec.Showcase.Card }
	end
	return cardProblems(card, ev)
end

-- The topmost click-taking, visible object at a screen point.
local function topAt(x, y)
	for _, h in hitsAt(x, y) do
		if h:IsA("GuiObject") and swallows(h) and effectivelyVisible(h) then
			return h
		end
	end
	return nil
end

-- Screen points to probe for stray clicks: the corners (CornerInset in), the centre and every AlwaysOn centre.
function K.probePoints()
	local vp = viewport()
	local tl = inset()
	local ci = UiSpec.Showcase.CornerInset
	local pts = {
		{ "corner_tl", ci, tl.Y + ci },
		{ "corner_tr", vp.X - ci, tl.Y + ci },
		{ "corner_bl", ci, vp.Y - ci },
		{ "corner_br", vp.X - ci, vp.Y - ci },
		{ "centre", vp.X / 2, vp.Y / 2 },
	}
	for _, guiName in declaredGuis() do
		for _, p in UiSpec.Guis[guiName].AlwaysOn or {} do
			local o = findPath(guiName .. "/" .. p)
			if o and o:IsA("GuiObject") then
				local x, y = centre(realRect(o))
				table.insert(pts, { guiName .. "/" .. p, x, y })
			end
		end
	end
	return pts
end

-- Every visible AlwaysOn button is topmost at its own centre (nothing covers the normal view).
local function alwaysOnCovered()
	local bad = {}
	for _, guiName in declaredGuis() do
		for _, p in UiSpec.Guis[guiName].AlwaysOn or {} do
			local b = findPath(guiName .. "/" .. p)
			if b and b:IsA("GuiButton") and effectivelyVisible(b) then
				local top = topAt(centre(realRect(b)))
				if not (top and (top == b or b:IsAncestorOf(top))) then
					table.insert(bad, guiName .. "/" .. p .. " under " .. (top and pathOf(top) or "nothing"))
				end
			end
		end
	end
	return bad
end

-- Probe points where the showcase takes a click.
local function showcaseHits()
	local gui = playerGui:FindFirstChild(UiSpec.Showcase.Gui)
	local bad = {}
	if not gui then
		return bad
	end
	for _, pt in K.probePoints() do
		for _, h in hitsAt(pt[2], pt[3]) do
			if h:IsDescendantOf(gui) then
				table.insert(bad, pt[1] .. ": " .. pathOf(h))
				break
			end
		end
	end
	return bad
end

-- Waits for a moment HudSettle s after the last Rolls change / RollResult (the bar and label have settled).
function K.waitRollsStable()
	local deadline = os.clock() + UiSpec.Waits.RollsStable
	while os.clock() < deadline do
		local last = events.rollsChanged
		local ev = events.rolls[#events.rolls]
		if ev and ev.t > last then
			last = ev.t
		end
		if os.clock() - last >= UiSpec.Waits.HudSettle then
			return true
		end
		task.wait(0.05)
	end
	return false
end

local function waitNewRoll(timeout)
	local before = #events.rolls
	local deadline = os.clock() + timeout
	while #events.rolls == before and os.clock() < deadline do
		task.wait(0.05)
	end
	return #events.rolls > before
end

---------------------------------------------------------------------------------------------------------------
-- Roll animation recorder (docs/ROLL_ANIMATION_SPEC.md). Every RollResult starts one: it samples both cards
-- each Heartbeat until the card that plays the roll is Idle again (or a newer roll arrives), then the view
-- SWITCH + SwitchGrace later.

K.SETTLED = { Hold = true, Idle = true }

local function rarityOf(id)
	local spec = CharacterCatalog.Get(id)
	return spec and spec.Rarity or "Common"
end

local function rarityRank(rarity)
	return table.find(GachaConfig.RARITY_ORDER, rarity) or 1
end

local function rollCards()
	local toast = findPath("RollToast/Toast")
	local _, _, card = showcaseParts()
	return { Compact = toast, Enlarged = card }
end

local function viewNow()
	local gui = playerGui:FindFirstChild("RollToast")
	return gui and gui:GetAttribute(UiSpec.RollAnim.ViewAttr)
end

local function partOf(card, name)
	return card and card:FindFirstChild(name, true)
end

local function partShown(card, name)
	local p = partOf(card, name)
	return p ~= nil and p:IsA("GuiObject") and effectivelyVisible(p)
end

-- A card's TextLabel `name` right now: { text ("missing" without one), shown }.
local function labelState(card, name)
	local p = partOf(card, name)
	local isLabel = p ~= nil and p:IsA("TextLabel")
	return { text = isLabel and p.Text or "missing", shown = isLabel and effectivelyVisible(p) }
end

-- Draws something a player can see: itself or a visible descendant with an opaque-enough background, text or image.
local function drawsSomething(obj)
	for _, d in { obj, table.unpack(obj:GetDescendants()) } do
		if d:IsA("GuiObject") and effectivelyVisible(d) then
			if d.BackgroundTransparency < 0.5 then
				return true
			end
			if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" and d.TextTransparency < 0.5 then
				return true
			end
			if (d:IsA("ImageLabel") or d:IsA("ImageButton")) and d.Image ~= "" and d.ImageTransparency < 0.5 then
				return true
			end
			if d:IsA("ViewportFrame") and d.ImageTransparency < 0.5 then
				return true
			end
		end
	end
	return false
end

-- The compact roll's element that grows / pops / shrinks: its transparent Body (the Toast keeps its rect).
local function compactBody(toast)
	local body = toast and toast:FindFirstChild(UiSpec.Compact.Body)
	return (body and body:IsA("GuiObject")) and body or toast
end

-- The compact roll's structure ("Compact = no card"): exactly the model parts, none of the card parts (they must
-- not exist at all), an invisible background, no frame or border stroke.
local function compactShapeProblems(toast)
	if not toast then
		return { "no RollToast/Toast" }
	end
	local bad = {}
	for _, name in UiSpec.Compact.Parts do
		if not toast:FindFirstChild(name, true) then
			table.insert(bad, "no " .. name)
		end
	end
	local view = toast:FindFirstChild("Viewport", true)
	if view and not view:IsA("ViewportFrame") then
		table.insert(bad, "Viewport is " .. view.ClassName .. ", want ViewportFrame")
	end
	for _, name in UiSpec.Compact.Forbidden do
		local o = toast:FindFirstChild(name, true)
		if o then
			table.insert(bad, pathOf(o) .. " exists (compact = no card)")
		end
	end
	if toast.BackgroundTransparency < 0.99 then
		table.insert(
			bad,
			("Toast background visible (BackgroundTransparency %.2f)"):format(toast.BackgroundTransparency)
		)
	end
	local body = toast:FindFirstChild(UiSpec.Compact.Body)
	if body and body:IsA("GuiObject") and body.BackgroundTransparency < 0.99 then
		table.insert(bad, ("Body not transparent (BackgroundTransparency %.2f)"):format(body.BackgroundTransparency))
	end
	-- docs/ROLL_ANIMATION_SPEC.md "Accuracy": the figure is not cut off
	if toast.ClipsDescendants then
		table.insert(bad, "Toast clips its figure (ClipsDescendants)")
	end
	for _, holder in { toast, body } do
		local stroke = holder and holder:FindFirstChildWhichIsA("UIStroke")
		if stroke and stroke.Enabled and stroke.Transparency < 0.99 then
			table.insert(bad, pathOf(stroke) .. " draws a frame")
		end
	end
	return bad
end

-- The landed compact roll shows the roll's truth: its odds (rarity-coloured, italic) and name under the bare figure,
-- the rolled character's own model (K.modelProblems), all inside the rect, and a Reel that clips its characters.
local function compactProblems(toast, ev)
	if not toast then
		return { "no RollToast/Toast" }
	end
	local spec = ev and CharacterCatalog.Get(ev.id)
	if not spec then
		return { "roll id " .. tostring(ev and ev.id) .. " not in CharacterCatalog" }
	end
	local bad = {}
	local tr = realRect(toast)
	local odds = toast:FindFirstChild("Odds", true)
	local wantOdds = oddsText(spec.Chance, ev.luck)
	if not (odds and odds:IsA("TextLabel") and odds.Text == wantOdds and effectivelyVisible(odds)) then
		table.insert(bad, ("Odds %q want %q"):format(odds and odds:IsA("TextLabel") and odds.Text or "nil", wantOdds))
	else
		local problem = rarityColourProblem(odds, spec.Rarity)
		if problem then
			table.insert(bad, problem)
		end
		if odds.FontFace.Style ~= Enum.FontStyle.Italic then
			table.insert(bad, "Odds not italic")
		end
	end
	local view = toast:FindFirstChild("Viewport", true)
	if not (view and view:IsA("ViewportFrame") and effectivelyVisible(view)) then
		table.insert(bad, "no visible Viewport ViewportFrame")
	end
	for _, problem in K.modelProblems(view, toast:FindFirstChild("Placeholder", true), spec.Id) do
		table.insert(bad, problem)
	end
	local nameLabel = toast:FindFirstChild("CharacterName", true)
	if
		not (nameLabel and nameLabel:IsA("TextLabel") and nameLabel.Text == spec.Name and effectivelyVisible(nameLabel))
	then
		table.insert(
			bad,
			("CharacterName %q want %q"):format(nameLabel and tostring(nameLabel.Text) or "nil", spec.Name)
		)
	end
	for _, o in { view, odds, nameLabel } do
		if o and o:IsA("GuiObject") and effectivelyVisible(o) and not contains(tr, realRect(o)) then
			table.insert(bad, o.Name .. rstr(realRect(o)) .. " outside the rect " .. rstr(tr))
		end
	end
	local reel = toast:FindFirstChild("Reel", true)
	if not (reel and reel:IsA("GuiObject") and reel.ClipsDescendants) then
		table.insert(bad, "Reel does not clip its characters (ClipsDescendants)")
	end
	return bad
end

-- At 1x (Hold): Body fills the rect; top to bottom the figure (K.compactFigureHeight, CaptionBand below the top), the odds band
-- and the name band.
local function compactLayoutProblems(toast)
	if not toast then
		return { "no RollToast/Toast" }
	end
	local bad = {}
	local tr = realRect(toast)
	local tol = UiSpec.Compact.SplitTolerance * tr.h
	local body = toast:FindFirstChild(UiSpec.Compact.Body)
	if body and body:IsA("GuiObject") then
		local br = realRect(body)
		if not sameRect(br, tr) then
			table.insert(bad, "Body" .. rstr(br) .. " does not fill " .. rstr(tr))
		end
	end
	local caption = UiSpec.Compact.CaptionBand
	local level = findPath(UiSpec.HudPair.Level)
	local figure = K.compactFigureHeight(viewport().Y, tr.y, level and realRect(level))
	local split = tr.y + caption + figure
	local function edges(name, top, bottom)
		local o = toast:FindFirstChild(name, true)
		if not (o and o:IsA("GuiObject")) then
			table.insert(bad, "no " .. name)
			return
		end
		local r = realRect(o)
		local rEnd = r.y + r.h
		if math.abs(r.y - top) > tol or math.abs(rEnd - bottom) > tol then
			table.insert(
				bad,
				("%s spans y %d..%d, want %d..%d (+- %d)"):format(
					name,
					math.floor(r.y + 0.5),
					math.floor(rEnd + 0.5),
					math.floor(top + 0.5),
					math.floor(bottom + 0.5),
					math.floor(tol + 0.5)
				)
			)
		end
	end
	local band = UiSpec.Compact.TextBand
	edges("Reel", tr.y + caption, split)
	edges("Viewport", tr.y + caption, split)
	edges("Odds", split, split + band)
	edges("CharacterName", split + band, split + 2 * band)
	return bad
end

local function glowGradient(card)
	local glow = partOf(card, "Glow")
	if not glow then
		return nil
	end
	return glow:IsA("UIGradient") and glow or glow:FindFirstChildWhichIsA("UIGradient", true)
end

-- The look of a landed card: italic Odds, bold CarName with a dark UIStroke outline, a Glow with a UIGradient in
-- the rarity colour, a Reel that clips its characters.
function K.styleProblems(card, spec)
	local bad = {}
	local odds = partOf(card, "Odds")
	if not (odds and odds:IsA("TextLabel") and odds.FontFace.Style == Enum.FontStyle.Italic) then
		table.insert(bad, "Odds not italic")
	end
	local name = partOf(card, "CharacterName")
	if not (name and name:IsA("TextLabel") and name.FontFace.Weight.Value >= Enum.FontWeight.Bold.Value) then
		table.insert(bad, "CharacterName not bold")
	end
	local stroke = name and name:FindFirstChildWhichIsA("UIStroke")
	if
		not (
			stroke
			and stroke.Transparency < 0.5
			and luminance(stroke.Color) <= UiSpec.Showcase.ResultNameStrokeMaxLuminance
		)
	then
		table.insert(bad, "CharacterName has no dark UIStroke outline")
	end
	local glow = partOf(card, "Glow")
	if not glowGradient(card) then
		table.insert(bad, "Glow has no UIGradient")
	end
	local colour = GachaConfig.RARITY_COLORS[spec.Rarity]
	local found = false
	if glow then
		for _, o in { glow, table.unpack(glow:GetDescendants()) } do
			local colours = {}
			if o:IsA("GuiObject") and o.BackgroundTransparency < 1 then
				table.insert(colours, o.BackgroundColor3)
			end
			if o:IsA("ImageLabel") or o:IsA("ImageButton") then
				table.insert(colours, o.ImageColor3)
			end
			if o:IsA("UIStroke") then
				table.insert(colours, o.Color)
			end
			if o:IsA("UIGradient") then
				for _, k in o.Color.Keypoints do
					table.insert(colours, k.Value)
				end
			end
			for _, c in colours do
				found = found or sameColour(c, colour)
			end
		end
	end
	if not found then
		table.insert(bad, "Glow not in the " .. spec.Rarity .. " colour")
	end
	local reel = partOf(card, "Reel")
	if not (reel and reel:IsA("GuiObject") and reel.ClipsDescendants) then
		table.insert(bad, "Reel does not clip its characters (ClipsDescendants)")
	end
	-- docs/ROLL_ANIMATION_SPEC.md "Views": the odds gradient comes from the rarity; Mythic and Secret are multi-colour
	local resultOdds = partOf(card, "ResultOdds")
	local oddsGradient = resultOdds and resultOdds:FindFirstChild("OddsGradient")
	if not (oddsGradient and oddsGradient:IsA("UIGradient")) then
		table.insert(bad, "ResultOdds has no OddsGradient")
	elseif spec.Rarity == "Mythic" or spec.Rarity == "Secret" then
		if #oddsGradient.Color.Keypoints < 3 then
			table.insert(bad, "OddsGradient not multi-colour on a " .. spec.Rarity .. " roll")
		end
	else
		local inColour = false
		for _, k in oddsGradient.Color.Keypoints do
			inColour = inColour or sameColour(k.Value, colour)
		end
		if not inColour then
			table.insert(bad, "OddsGradient not in the " .. spec.Rarity .. " colour")
		end
	end
	-- "No visible card body"
	local face = findPath(UiSpec.Showcase.Gui .. "/" .. UiSpec.Showcase.Body)
	local faceStroke = face and face:FindFirstChildOfClass("UIStroke")
	if faceStroke and faceStroke.Enabled then
		table.insert(bad, "the card body's UIStroke is enabled")
	end
	if face and face:IsA("GuiObject") and face.BackgroundTransparency < 0.99 then
		table.insert(bad, ("the card body draws (BackgroundTransparency %.2f)"):format(face.BackgroundTransparency))
	end
	for _, hidden in { "Shadow", "Lift" } do
		if partShown(card, hidden) then
			table.insert(bad, hidden .. " shown behind a card with no body")
		end
	end
	return bad
end

-- Rarity effects at landing: Ring only from Epic, Burst only from Legendary (Legendary and Mythic must show it),
-- the full-screen Takeover only for Secret. Whether Legendary+ also shows the Ring is not specified: not tested.
function K.effectProblems(card, spec)
	local bad = {}
	local r = rarityRank(spec.Rarity)
	local ring, burst = partShown(card, "Ring"), partShown(card, "Burst")
	if r < rarityRank("Epic") and ring then
		table.insert(bad, "Ring shown on a " .. spec.Rarity .. " roll")
	end
	if spec.Rarity == "Epic" and not ring then
		table.insert(bad, "no Ring on an Epic roll")
	end
	if r < rarityRank("Legendary") and burst then
		table.insert(bad, "Burst shown on a " .. spec.Rarity .. " roll")
	end
	if (spec.Rarity == "Legendary" or spec.Rarity == "Mythic") and not burst then
		table.insert(bad, "no Burst on a " .. spec.Rarity .. " roll")
	end
	local sgui = playerGui:FindFirstChild(UiSpec.Showcase.Gui)
	local takeover = sgui and sgui:FindFirstChild(UiSpec.Showcase.Takeover, true)
	local shown = takeover ~= nil and takeover:IsA("GuiObject") and effectivelyVisible(takeover)
	if spec.Rarity ~= "Secret" and shown then
		table.insert(bad, "Takeover shown on a " .. spec.Rarity .. " roll")
	end
	if spec.Rarity == "Secret" and not shown then
		table.insert(bad, "no Takeover on a Secret roll")
	end
	-- docs/BUGS.md secret-rainbow-border-invisible: the rainbow UIStroke draws outside its frame, so all of it (frame
	-- plus Thickness on every side) must lie inside the showcase gui, or the border is off screen
	local stroke = shown and takeover:FindFirstChildOfClass("UIStroke")
	if spec.Rarity == "Secret" and stroke and sgui:IsA("LayerCollector") then
		local t, p, s = stroke.Thickness, takeover.AbsolutePosition, takeover.AbsoluteSize
		local gp, gs = sgui.AbsolutePosition, sgui.AbsoluteSize
		if
			p.X - t < gp.X - 0.5
			or p.Y - t < gp.Y - 0.5
			or p.X + s.X + t > gp.X + gs.X + 0.5
			or p.Y + s.Y + t > gp.Y + gs.Y + 0.5
		then
			table.insert(bad, "Takeover rainbow border off screen (secret-rainbow-border-invisible)")
		end
	end
	return bad
end

function K.findFly()
	for _, name in declaredGuis() do
		local gui = playerGui:FindFirstChild(name)
		local f = gui and gui:FindFirstChild(UiSpec.RollAnim.FlyIcon, true)
		if f and f:IsA("GuiObject") then
			return f
		end
	end
	return nil
end

function K.takesClicks(obj)
	for _, d in { obj, table.unpack(obj:GetDescendants()) } do
		if d:IsA("GuiObject") and swallows(d) then
			return true
		end
	end
	return false
end

local function distToRect(x, y, r)
	local dx = math.max(r.x - x, 0, x - (r.x + r.w))
	local dy = math.max(r.y - y, 0, y - (r.y + r.h))
	return math.sqrt(dx * dx + dy * dy)
end

-- Design doc 4.40 (owner 2026-11-05): green in both states; while AutoRacing the arrows spin round the still triangle, or a ring
-- shows on Reduced Motion. The ids come from HudIcons: they change with an upload. Nil when right.
function K.autoTintProblem(toggle)
	local Icons = require(script.Parent.Parent:WaitForChild("RollToast"):WaitForChild("Ui"):WaitForChild("HudIcons"))
	local icon, arrows = toggle and toggle:FindFirstChild("Icon"), toggle and toggle:FindFirstChild("Arrows")
	local ring = toggle and toggle:FindFirstChild("OnRing")
	if not (icon and arrows and ring) then
		return "no Icon, Arrows and OnRing on " .. UiSpec.Hud.Auto
	end
	if toggle:FindFirstChild("Glow") then
		return "the retired Glow is back on " .. UiSpec.Hud.Auto
	end
	if icon.Image ~= Icons.AutoPlay.Image or arrows.Image ~= Icons.AutoArrows.Image then
		return ("icon %s arrows %s, want AutoPlay and AutoArrows"):format(icon.Image, arrows.Image)
	end
	local on, reduced = attr("AutoRacing") == true, K.reducedNow()
	local spinning, ringShown = toggle:GetAttribute("Spinning") == true, ring.Visible
	if spinning ~= (on and not reduced) or ringShown ~= (on and reduced) then
		return ("Spinning %s OnRing %s while AutoRacing %s, reduced %s"):format(
			tostring(spinning),
			tostring(ringShown),
			tostring(on),
			tostring(reduced)
		)
	end
	return nil
end

-- The arrows really turn while Spinning, and hold still otherwise. Nil when right.
function K.autoSpinProblem(toggle)
	local arrows = toggle and toggle:FindFirstChild("Arrows")
	if not arrows then
		return "no Arrows on " .. UiSpec.Hud.Auto
	end
	local from = arrows.Rotation
	task.wait(0.2)
	local turned = arrows.Rotation ~= from
	local want = toggle:GetAttribute("Spinning") == true
	return turned ~= want and ("arrows turned %s while Spinning %s"):format(tostring(turned), tostring(want)) or nil
end

-- The tint may still show the 1 s pending lock: judged once that is over.
function K.autoTintSettled(toggle)
	local deadline = os.clock() + UiSpec.Hud.AutoTintWait
	local problem = K.autoTintProblem(toggle)
	while problem and os.clock() < deadline do
		task.wait(0.05)
		problem = K.autoTintProblem(toggle)
	end
	return problem
end

function K.timeScale(interval)
	return math.min(1, (interval or GachaConfig.ROLL_INTERVAL) / animNum("FIT_INTERVAL"))
end

function K.reducedNow()
	return GuiService.ReducedMotionEnabled or player:GetAttribute("ReduceEffects") == true
end

-- Which character the playing card's body says is on screen. docs/ROLL_ANIMATION_SPEC.md "Accuracy": the body attribute;
-- the enlarged card's animated body is UiSpec.Showcase.Body or its parent, CardBody (the spec does not pick).
function K.shownIdOf(card, key)
	local attrName = UiSpec.RollAnim.ShownAttr
	if key == "Compact" then
		local body = compactBody(card)
		return body and body:GetAttribute(attrName)
	end
	local face = findPath(UiSpec.Showcase.Gui .. "/" .. UiSpec.Showcase.Body)
	return face and (face:GetAttribute(attrName) or face.Parent:GetAttribute(attrName))
end

-- A view's light and lens: the same from the cycle through the landing (docs/ROLL_ANIMATION_SPEC.md "Accuracy").
function K.lookOf(view)
	if not (view and view:IsA("ViewportFrame")) then
		return "no Viewport"
	end
	local camera = view.CurrentCamera
	return ("Ambient %s, LightColor %s, LightDirection %s, FieldOfView %s"):format(
		tostring(view.Ambient),
		tostring(view.LightColor),
		tostring(view.LightDirection),
		camera and ("%.2f"):format(camera.FieldOfView) or "no camera"
	)
end

-- The enlarged OddsGradient before Land, on every roll: every landing paints it, so white here is a real reset.
function K.sampleOddsNeutral(rec, card)
	local odds = partOf(card, "ResultOdds")
	local gradient = odds and odds:FindFirstChild("OddsGradient")
	rec.shown.oddsFrames += 1
	if not (gradient and gradient:IsA("UIGradient")) then
		rec.shown.oddsTinted["no OddsGradient"] = true
		return
	end
	for _, k in gradient.Color.Keypoints do
		if not sameColour(k.Value, Color3.new(1, 1, 1)) then
			rec.shown.oddsTinted[tostring(k.Value)] = true
		end
	end
end

-- One frame of the playing card: what ShownId and the Viewport say (K.shownChecks judges them).
function K.sampleShown(rec, card, key, phase, now)
	local s = rec.shown
	local id = K.shownIdOf(card, key)
	local view = partOf(card, "Viewport")
	-- The landing ring: seen in Land, gone by the last Hold frame
	local wave = partOf(card, "LandWave")
	local ring = wave and wave:FindFirstChildWhichIsA("UIStroke")
	if ring and phase == "Land" and effectivelyVisible(wave) then
		s.waveLand = math.min(s.waveLand or 1, ring.Transparency)
	elseif ring and phase == "Hold" then
		s.waveHoldEnd = ring.Transparency
	end
	if phase == "PopIn" or phase == "Spin" then
		-- Until Land the odds show "?" and the name "???", and no other text; the turbo badge alone shows its own from
		-- pop-in (showcase_turbo_badge_from_popin)
		local badge = partOf(card, "TurboBadge")
		local early = { Odds = "?", ResultOdds = "?", CharacterName = "???", ResultName = "???" }
		for _, d in card:GetDescendants() do
			if d:IsA("TextLabel") and effectivelyVisible(d) and d ~= badge then
				if d.Text ~= (early[d.Name] or "") and not (badge and d:IsDescendantOf(badge)) then
					s.earlyText[("%s %q"):format(d.Name, d.Text)] = true
				end
			end
		end
		for _, name in key == "Compact" and { "Odds", "CharacterName" } or { "ResultOdds", "ResultName" } do
			local state = labelState(card, name)
			if not state.shown or state.text ~= early[name] then
				s.earlyText[("%s %q shown=%s, want %q"):format(name, state.text, tostring(state.shown), early[name])] =
					true
			end
		end
	end
	if phase == "PopIn" then
		s.popInFrames += 1
		if not (view and effectivelyVisible(view)) then
			s.popInHidden += 1
		end
	elseif phase == "Spin" then
		s.spinFrames += 1
		s.spinEnd = now
		s.look = s.look or K.lookOf(view)
		s.streaks = s.streaks or partShown(card, "Streaks")
		if id == nil then
			s.spinNil += 1
		elseif id ~= s.spinLast then
			s.spinLast = id
			table.insert(s.spinSeq, { id = id, t = now })
			-- The figure rests just before each swap: all those resting centres are one spot
			if s.spot and s.rest then
				s.drift = math.max(s.drift, math.abs(s.rest[1] - s.spot[1]), math.abs(s.rest[2] - s.spot[2]))
			end
			s.spot = s.spot or s.rest
			for _, problem in K.bustProblems(view, id) do
				table.insert(s.figure, problem)
			end
		end
		if id ~= nil and not K.figureOf(view, id) then
			s.spinNoModel[id] = true
		end
		if id ~= nil and not K.shownPortrait(view) and K.portraitLoaded(id) then
			s.spinPortraitBad[id .. ": loaded portrait not shown"] = true
		end
		-- The swap holds the last image under an undrawn new one: only then may Portrait differ from ShownId
		local portrait = K.shownPortrait(view)
		if portrait and id ~= nil and portrait.Image ~= K.portraitImage(id) then
			local hold = view:FindFirstChild("PortraitHold", true)
			if not (hold and hold.Visible and not portrait.IsLoaded) then
				s.spinPortraitBad[("%s: Portrait %s"):format(id, portrait.Image)] = true
			end
		end
		-- Short slots end mid swap pop (MotionScale is not back at 1): only a frame at rest says where the spot is
		local pop = view and view:FindFirstChild("MotionScale")
		if view and view:IsA("GuiObject") and (not pop or math.abs(pop.Scale - 1) <= 0.01) then
			s.rest = { centre(realRect(view)) }
		end
		-- Nothing slides: any visible tile left in the Reel frame keeps its centre (a pop keeps it too)
		local reel = partOf(card, "Reel")
		for _, d in reel and reel:GetDescendants() or {} do
			if d:IsA("GuiObject") and effectivelyVisible(d) then
				local x, y = centre(realRect(d))
				local from = s.tileStart[d]
				if from then
					s.slide = math.max(s.slide, math.abs(x - from[1]), math.abs(y - from[2]))
				else
					s.tileStart[d] = { x, y }
				end
			end
		end
	elseif phase == "Land" or phase == "Hold" or phase == "Exit" then
		s.landFrames += 1
		if id ~= rec.ev.id then
			s.wrong[phase .. ": " .. tostring(id)] = true
		end
		if phase ~= "Exit" then
			local model = K.figureOf(view, rec.ev.id)
			if not model then
				s.noModel += 1
			elseif model ~= s.model then
				s.modelSwaps += s.model and 1 or 0
				s.model = model
			end
		end
	end
end

function UiScenarios.SampleRoll(ev)
	local rec = {
		ev = ev,
		phases = { Compact = {}, Enlarged = {} }, -- { phase, t } on every Phase change
		seen = { Compact = {}, Enlarged = {} },
		exitSerial = {}, -- per card, its RollSerial on entering Exit
		serial0 = {}, -- per card, its RollSerial on entering PopIn (this roll's serial)
		ratios = {}, -- the playing card's width / its contract width, every frame it is not Idle
		spin = {}, -- per card, sampled on entering Spin (turbo badge from pop-in, reel)
		hold = {}, -- per card, sampled on entering Hold (landed: the roll's truth, 1x)
		fly = {}, -- FlyIcon samples from Exit on
		views = {},
		viewAtStart = viewNow(),
		shown = { -- K.sampleShown, every frame of the playing card
			reduced = K.reducedNow(),
			earlyText = {},
			oddsFrames = 0,
			oddsTinted = {},
			switchFrames = 0,
			switchPlaceholder = 0,
			popInFrames = 0,
			popInHidden = 0,
			spinFrames = 0,
			spinNil = 0,
			spinSeq = {},
			spinNoModel = {},
			spinPortraitBad = {},
			figure = {},
			tileStart = {},
			drift = 0,
			slide = 0,
			landFrames = 0,
			wrong = {},
			noModel = 0,
			modelSwaps = 0,
		},
	}
	-- The card that plays it: the enlarged one for an emphasized roll or while the player has it open
	rec.playKey = (ev.emphasized or rec.viewAtStart == "Enlarged") and "Enlarged" or "Compact"
	table.insert(events.recs, rec)
	local limit = ev.t + durationFor(rarityOf(ev.id), ev.emphasized) + 3
	local last, lastView, holdAt, nominalW = {}, nil, {}, {}
	-- Client/RollToast queues a result that arrives while another plays: until that one ends, the card shows it, not ev.
	local playing = findPath("RollToast/Toast")
	local midPlay = { Spin = true, Land = true, Hold = true, Exit = true }
	local behind = playing and midPlay[playing:GetAttribute("Phase")] and playing:GetAttribute("RollSerial") or nil
	-- At a fast roll interval the rise to LAND_POP takes about 2 frames (TimeScale; 2x Auto-Roll), so land_pop_peak reads every
	-- write of the compact Body's Size while the card shows, not only a Heartbeat's AbsoluteSize.
	local landBody = playing and compactBody(playing)
	rec.landSize = 0
	local landConn = landBody
		and landBody:GetPropertyChangedSignal("Size"):Connect(function()
			local mine = not (behind and playing:GetAttribute("RollSerial") == behind)
			if mine and playing:GetAttribute("Phase") == "Land" and effectivelyVisible(playing) then
				rec.landSize = math.max(rec.landSize, landBody.Size.X.Scale)
			end
		end)
	local function sampleFly(now)
		local fly = K.findFly()
		if fly and effectivelyVisible(fly) then
			local x, y = centre(realRect(fly))
			local icon = fly:FindFirstChild(UiSpec.RollAnim.FlyIconView)
			rec.flyIcon = rec.flyIcon
				or {
					view = icon ~= nil and icon:IsA("ViewportFrame"),
					rig = K.figureOf(icon, ev.id) ~= nil,
					bust = K.bustProblems(icon, ev.id),
					w = fly.AbsoluteSize.X,
					h = fly.AbsoluteSize.Y,
				}
			table.insert(rec.fly, { t = now, x = x, y = y, text = allText(fly), clicks = K.takesClicks(fly) })
			return true
		end
		return false
	end
	local prevNow = nil -- the last frame the cards were read (rec.exitFrom, rec.lastSampleT)
	while os.clock() < limit do
		if events.rolls[#events.rolls] ~= ev then
			rec.interruptedAt = os.clock()
			break
		end
		if behind and playing:GetAttribute("RollSerial") == behind then
			RunService.Heartbeat:Wait()
			continue
		end
		local now = os.clock()
		rec.lastSampleT = prevNow
		prevNow = now
		-- The SWITCH of an emphasized roll, before its PopIn: the enlarged view opens on a figure, never on "?"
		if ev.emphasized and not rec.seen.Enlarged.PopIn then
			local opening = rollCards().Enlarged
			if opening and effectivelyVisible(opening) then
				rec.shown.switchFrames += 1
				if partShown(opening, "Placeholder") then
					rec.shown.switchPlaceholder += 1
				end
			end
		end
		local view = viewNow()
		if view ~= lastView then
			table.insert(rec.views, { view = tostring(view), t = now })
			lastView = view
		end
		for key, card in rollCards() do
			local phase = card:GetAttribute("Phase")
			if key == "Enlarged" and (phase == "PopIn" or phase == "Spin") then
				K.sampleOddsNeutral(rec, card)
			end
			if phase ~= last[key] then
				last[key] = phase
				table.insert(rec.phases[key], { phase = tostring(phase), t = now })
				rec.seen[key][tostring(phase)] = true
				if phase == "Exit" and rec.exitSerial[key] == nil then
					-- ui_toast (UiTest/ToastKeptPlaying): this serial replaced after Exit proves Idle was set
					rec.exitSerial[key] = card:GetAttribute("RollSerial")
					if key == rec.playKey then
						rec.exitFrom = rec.lastSampleT or ev.t -- not Exit then: its true start is later
					end
				end
				if phase == "PopIn" and rec.serial0[key] == nil then
					rec.serial0[key] = card:GetAttribute("RollSerial")
				end
				if phase == "Spin" and not rec.spin[key] then
					local badge, reel = partOf(card, "TurboBadge"), partOf(card, "Reel")
					rec.spin[key] = {
						badge = partShown(card, "TurboBadge"),
						badgeText = badge and allText(badge) or "",
						flames = partShown(card, "TurboFlames"),
						reelIds = reel and reel:GetAttribute("ReelIds"),
						view = view,
					}
				elseif phase == "Hold" and not rec.hold[key] then
					holdAt[key] = now
					local spec = CharacterCatalog.Get(ev.id)
					local toast = findPath("RollToast/Toast")
					local reel = partOf(card, "Reel")
					local grad = glowGradient(card)
					local compact = key == "Compact"
					local heldView = partOf(card, "Viewport")
					local otherKey = key == "Compact" and "Enlarged" or "Compact"
					local otherCard = rollCards()[otherKey]
					local otherView = partOf(otherCard, "Viewport")
					local hiddenRigs = {}
					for _, d in otherView and otherView:GetDescendants() or {} do
						if d:IsA("Model") then
							table.insert(hiddenRigs, tostring(d:GetAttribute("CharacterId")))
						end
					end
					rec.hold[key] = {
						-- docs/ROLL_ANIMATION_SPEC.md "Accuracy": the rolled character's own model, fully framed
						shownId = K.shownIdOf(card, key),
						-- The rig lives only in the visible body; the hidden one knows the character by ShownId alone
						hiddenRigs = hiddenRigs,
						hiddenShownId = otherCard and K.shownIdOf(otherCard, otherKey),
						model = K.modelProblems(heldView, partOf(card, "Placeholder"), ev.id),
						figure = K.bustProblems(heldView, ev.id),
						look = K.lookOf(heldView),
						-- The odds labels as landed: Odds on both cards (the enlarged one's is the alias of ResultOdds)
						odds = labelState(card, "Odds"),
						resultOdds = labelState(card, "ResultOdds"),
						rollId = card:GetAttribute("RollId"),
						serial = card:GetAttribute("RollSerial"),
						reelIds = reel and reel:GetAttribute("ReelIds"),
						-- The compact roll is only the model and its odds; the card checks apply to the enlarged card
						-- The enlarged card enters Hold still popped (LAND_POP settles early in Hold): its content-inside
						-- -the-card geometry is added once the body is back at 1x (geomPending below)
						problems = compact and compactProblems(card, ev)
							or (spec and cardProblems(card, ev, true) or { "roll id not in CharacterCatalog" }),
						geomPending = not compact and spec ~= nil,
						styles = (not compact and spec) and K.styleProblems(card, spec) or {},
						effects = (not compact and spec) and K.effectProblems(card, spec) or {},
						shape = compact and compactShapeProblems(card) or nil,
						layout = compact and compactLayoutProblems(card) or nil,
						autoOffShown = compact and partShown(card, UiSpec.Compact.AutoOff),
						glowRot = grad and grad.Rotation or false,
						view = view,
						showcase = showcaseState(),
						blur = blurState(),
						toastShown = toast ~= nil and effectivelyVisible(toast),
						real = realRect(card),
						nominal = nominalOf(card),
						live = key == "Compact" and liveVsNominal(card) or nil,
					}
				end
			end
			if key == rec.playKey and phase ~= nil and phase ~= "Idle" then
				nominalW[key] = nominalW[key] or math.max(nominalOf(card).w, 1)
				-- The compact roll grows / pops / shrinks on its Body; the enlarged card on itself
				local scaled = key == "Compact" and compactBody(card) or card
				table.insert(
					rec.ratios,
					{ phase = tostring(phase), r = scaled.AbsoluteSize.X / nominalW[key], t = now }
				)
				K.sampleShown(rec, card, key, tostring(phase), now)
			end
			local h = rec.hold[key]
			-- Settled (or leaving Hold, the latest resting moment: the enlarged card does not shrink on Exit)
			if h and h.geomPending and (phase ~= "Hold" or K.cardBodySettled(card)) then
				h.geomPending = false
				h.geomPhase = tostring(phase)
				for _, problem in contentOutside(card) do
					table.insert(h.problems, problem)
				end
			end
			if phase == "Hold" and h and h.glowRot2 == nil and now - holdAt[key] >= UiSpec.RollAnim.GlowTurnWait then
				local grad = glowGradient(card)
				h.glowRot2 = grad and grad.Rotation or false
			end
		end
		local seen = rec.seen[rec.playKey]
		if seen.Exit then
			sampleFly(now)
			if last[rec.playKey] == "Idle" then
				rec.idleAt = now
				break
			end
		end
		RunService.Heartbeat:Wait()
	end
	if rec.idleAt then
		local untilT = rec.idleAt + animNum("SWITCH") + UiSpec.RollAnim.SwitchGrace
		local flyShown = false
		local toast = findPath("RollToast/Toast")
		local toastShown = toast ~= nil and effectivelyVisible(toast)
		while os.clock() < untilT and events.rolls[#events.rolls] == ev do
			RunService.Heartbeat:Wait()
			-- A roll now plays for most of the interval: the next one may arrive inside this wait, and the toast and the
			-- FlyIcon it brings are not this roll's. Keep the last frame that still belongs to this roll.
			if events.rolls[#events.rolls] == ev then
				flyShown = sampleFly(os.clock())
				toastShown = toast ~= nil and effectivelyVisible(toast)
			end
		end
		rec.after = {
			complete = events.rolls[#events.rolls] == ev,
			view = viewNow(),
			showcase = showcaseState(),
			blur = blurState(),
			toastShown = toastShown,
			flyShown = flyShown,
		}
	end
	if landConn then
		landConn:Disconnect()
	end
	rec.lastSampleT = prevNow
	-- Owner ruling 2026-12-24 (ROLL_ANIMATION_SPEC 16; docs/BUGS.md toast-idle-cut-by-next-roll): the next RollResult
	-- stopped this record, but Client/RollToast queues it, so the playing card goes on. Follow only that card's Phase and
	-- RollSerial (nothing else is sampled) until this roll's serial is replaced, Idle shows, or the roll's length has
	-- passed: rec.tail, judged by ui_roll_anim rolls_never_cut_an_animation (UiTest/ToastKeptPlaying.NotCut).
	local tailCard = rollCards()[rec.playKey]
	local serial0 = rec.serial0[rec.playKey]
	if rec.interruptedAt and not rec.idleAt and tailCard and serial0 ~= nil then
		rec.tailPending = true
		task.spawn(function()
			local tail = { phases = {}, exitSerial = rec.exitSerial[rec.playKey], exitFrom = rec.exitFrom }
			local lastPhase = last[rec.playKey]
			local prevT = rec.lastSampleT or ev.t
			local untilT = os.clock() + durationFor(rarityOf(ev.id), ev.emphasized, ev.interval) + 2
			while true do
				local now = os.clock()
				local s, p = tailCard:GetAttribute("RollSerial"), tailCard:GetAttribute("Phase")
				tail.laterSerial, tail.laterPhase = s, p
				if s ~= serial0 then
					tail.replacedAt = now -- the true replacement is earlier
					break
				end
				if p ~= lastPhase then
					lastPhase = p
					table.insert(tail.phases, tostring(p))
					if p == "Exit" and tail.exitSerial == nil then
						tail.exitSerial = s
						tail.exitFrom = prevT
					end
					if p == "Idle" then
						break
					end
				end
				if now > untilT then
					break
				end
				prevT = now
				RunService.Heartbeat:Wait()
			end
			rec.tail = tail
			rec.tailPending = false
		end)
	end
	rec.done = true
end

-- An enlarged Hold sample's problems once its settled geometry is in (SampleRoll adds contentOutside when the body
-- is back at 1x, at the latest when Hold ends). A sample whose geometry never got measured reports that.
local function settledProblems(rec, hold)
	local deadline = os.clock() + holdFor("Secret") + 2
	while hold.geomPending and not rec.done and os.clock() < deadline do
		task.wait(0.05)
	end
	if hold.geomPending then
		local list = table.clone(hold.problems)
		table.insert(list, "card geometry not measured (no settled Hold frame)")
		return list
	end
	return hold.problems
end

local function recFor(ev)
	for i = #events.recs, 1, -1 do
		if events.recs[i].ev == ev then
			return events.recs[i]
		end
	end
	return nil
end

-- The phases of the playing card from its first PopIn up to the next Idle.
local function phaseSeq(rec, key)
	local out, started = {}, false
	for _, p in rec.phases[key] do
		started = started or p.phase == "PopIn"
		if started then
			table.insert(out, p)
			if p.phase == "Idle" then
				break
			end
		end
	end
	return out
end

local function seqNames(seq)
	local names = {}
	for _, p in seq do
		table.insert(names, p.phase)
	end
	return table.concat(names, ",")
end

-- The enlarged card's look on a landed roll: style, rarity effects and the slowly turning Glow gradient.
local function enlargedLookChecks(res, prefix, hold)
	checkList(res, prefix .. "card_style", hold.styles)
	checkList(res, prefix .. "rarity_effects_match", hold.effects)
	local r1, r2 = hold.glowRot, hold.glowRot2
	local turned = type(r1) == "number" and type(r2) == "number" and math.abs(r2 - r1) >= UiSpec.RollAnim.GlowTurnMin
	if K.reducedNow() then
		-- No loops under reduced motion (docs/ROLL_ANIMATION_SPEC.md "Phases")
		check(
			res,
			prefix .. "glow_gradient_still_reduced_motion",
			("%s -> %s"):format(tostring(r1), tostring(r2)),
			"unchanged",
			r1 == r2
		)
		return
	end
	check(
		res,
		prefix .. "glow_gradient_turns",
		("%s -> %s"):format(tostring(r1), tostring(r2)),
		("changes >= %g deg in %.1f s"):format(UiSpec.RollAnim.GlowTurnMin, UiSpec.RollAnim.GlowTurnWait),
		turned
	)
end

-- PopIn -> Spin -> Land -> Hold -> Exit -> Idle, each phase as long as RollAnimConfig says scaled by the TimeScale of
-- the interval this roll was sent with (+- PhaseTolerance).
local function phaseChecks(res, rec, key, prefix)
	local seq = phaseSeq(rec, key)
	local names = seqNames(seq)
	local want = table.concat(UiSpec.RollAnim.Phases, ",")
	check(res, prefix .. "phase_sequence", names == "" and "none" or names, want, names == want)
	if names ~= want then
		return false
	end
	local delay = seq[1].t - rec.ev.t
	local maxDelay = UiSpec.RollAnim.PhaseStart + (rec.ev.emphasized and animNum("SWITCH") or 0)
	check(res, prefix .. "phase_starts_after_roll", delay, "<= " .. maxDelay, delay <= maxDelay)
	local rarity = rarityOf(rec.ev.id)
	local scale = math.min(1, (rec.ev.interval or GachaConfig.ROLL_INTERVAL) / animNum("FIT_INTERVAL"))
	local wants = { animNum("POP"), animNum("SPIN"), animNum("LAND"), holdFor(rarity), animNum("EXIT") }
	for i, seconds in wants do
		wants[i] = seconds * scale
	end
	local tol = UiSpec.RollAnim.PhaseTolerance
	for i = 1, 5 do
		local d = seq[i + 1].t - seq[i].t
		local name = prefix .. "phase_" .. string.lower(seq[i].phase) .. "_seconds"
		local limit = ("%.2f +- %.2f%s"):format(wants[i], tol, seq[i].phase == "Hold" and (" (" .. rarity .. ")") or "")
		check(res, name, d, limit, math.abs(d - wants[i]) <= tol)
	end
	return true
end

-- The ids in a card's Reel.ReelIds as this roll was sampled.
function K.reelIdsOf(rec, key)
	local spin, hold = rec.spin[key], rec.hold[key]
	local raw = (spin and spin.reelIds) or (hold and hold.reelIds)
	local ids = {}
	if type(raw) == "string" then
		for id in string.gmatch(raw, "[^,]+") do
			table.insert(ids, (string.gsub(id, "^%s*(.-)%s*$", "%1")))
		end
	end
	return ids, raw
end

-- docs/ROLL_ANIMATION_SPEC.md "Accuracy" and "Phases", from K.sampleShown's frames: what ShownId and the Viewport held
-- from Spin through Exit, on the card that played the roll.
function K.shownChecks(res, rec, key, prefix)
	local s, cfg = rec.shown, UiSpec.RollAnim
	local function keysOf(set)
		local list = {}
		for name in set do
			table.insert(list, name)
		end
		return list
	end
	local wrong = keysOf(s.wrong)
	if s.landFrames == 0 then
		wrong = { "no Land, Hold or Exit frame sampled" }
	end
	checkList(res, prefix .. "shown_id_is_result_from_land", wrong)
	checkList(res, prefix .. "no_text_before_land", keysOf(s.earlyText))
	-- docs/ROLL_ANIMATION_SPEC.md "Land": UiMotion lands a tween at once under reduced motion, so the ring has no visible
	-- frame there (the spec's reduced rule keeps the same phases, the code draws no ring to measure)
	if not s.reduced then
		check(
			res,
			prefix .. "land_wave_on_land",
			("Land %s, last Hold frame %s"):format(tostring(s.waveLand), tostring(s.waveHoldEnd)),
			"Land < 0.5, last Hold frame >= 0.95 (UIStroke Transparency)",
			s.waveLand ~= nil and s.waveLand < 0.5 and s.waveHoldEnd ~= nil and s.waveHoldEnd >= 0.95
		)
	end
	-- White before Land, this roll and every roll sampled after a Mythic or Secret one
	local tinted, afterMoving = keysOf(s.oddsTinted), 0
	if s.oddsFrames == 0 then
		table.insert(tinted, "no PopIn or Spin frame sampled")
	end
	for i = 2, #events.recs do
		local before = rarityOf(events.recs[i - 1].ev.id)
		if before == "Mythic" or before == "Secret" then
			afterMoving += 1
			for _, colour in keysOf(events.recs[i].shown.oddsTinted) do
				table.insert(tinted, "after " .. before .. ": " .. colour)
			end
		end
	end
	check(
		res,
		prefix .. "spin_odds_neutral",
		("%s (%d rolls after a Mythic or Secret)"):format(table.concat(tinted, ", "), afterMoving),
		"plain white",
		#tinted == 0
	)
	check(
		res,
		prefix .. "viewport_visible_from_popin",
		("%d of %d PopIn frames hidden"):format(s.popInHidden, s.popInFrames),
		"0, at least 1 PopIn frame",
		s.popInFrames > 0 and s.popInHidden == 0
	)
	check(
		res,
		prefix .. "same_model_land_through_hold",
		("model %s, %d swaps, %d frames without it"):format(tostring(s.model ~= nil), s.modelSwaps, s.noModel),
		"model true, 0 swaps, 0 frames without it",
		s.model ~= nil and s.modelSwaps == 0 and s.noModel == 0
	)
	local seq = s.spinSeq
	if s.reduced then
		-- The cycle does not swap: the result appears at the end of Spin
		check(res, prefix .. "spin_no_swap_reduced_motion", #seq, "<= 1 ShownId", #seq <= 1)
	else
		local distinct = {}
		for _, slot in seq do
			distinct[slot.id] = true
		end
		local count = #keysOf(distinct)
		check(res, prefix .. "spin_cycles_characters", count, ">= " .. cfg.SpinMinShown, count >= cfg.SpinMinShown)
		check(
			res,
			prefix .. "spin_shown_id_always_set",
			("%d of %d frames without ShownId"):format(s.spinNil, s.spinFrames),
			"0, at least 1 Spin frame",
			s.spinFrames > 0 and s.spinNil == 0
		)
		checkList(res, prefix .. "spin_model_is_shown_character", keysOf(s.spinNoModel))
		checkList(res, prefix .. "spin_portrait_is_shown_character", keysOf(s.spinPortraitBad))
		-- The shown characters are the reel's, in its order (a very short slot may fall between two frames)
		local ids, nextIndex, offReel = K.reelIdsOf(rec, key), 1, {}
		for _, slot in seq do
			local at = table.find(ids, slot.id, nextIndex)
			if at then
				nextIndex = at + 1
				slot.reelIndex = at
			else
				table.insert(offReel, slot.id)
			end
		end
		checkList(res, prefix .. "spin_shows_reel_in_order", offReel)
		-- Each slot lasts longer than the one before it, judged on what the frames saw. A slot followed by a missed one
		-- reads too long, so only a slot whose successor was sampled counts. Neighbours differ by less than a frame's
		-- noise, so the pairs only catch a real reversal: the first-to-last trend is what proves the slow-down.
		local shorter, lengths, prev = {}, {}, nil
		for i, slot in seq do
			local following = seq[i + 1]
			if not following or (slot.reelIndex and following.reelIndex == slot.reelIndex + 1) then
				local length = (following and following.t or s.spinEnd) - slot.t
				if prev and slot.reelIndex == prev.index + 1 and length < prev.length - cfg.SlotJitter then
					table.insert(shorter, ("slot %d %.3f s after %.3f s"):format(i, length, prev.length))
				end
				prev = { index = slot.reelIndex or i, length = length }
				table.insert(lengths, length)
			end
		end
		local third = #lengths // 3
		local early, late = 0, 0
		for i = 1, third do
			early += lengths[i]
			late += lengths[#lengths + 1 - i]
		end
		if third == 0 or late < cfg.SlowDownRatio * early then
			table.insert(
				shorter,
				("%d slots measured, first third %.3f s, last third %.3f s"):format(#lengths, early, late)
			)
		end
		checkList(res, prefix .. "spin_swaps_slow_down", shorter)
		if s.spot and s.rest then
			s.drift = math.max(s.drift, math.abs(s.rest[1] - s.spot[1]), math.abs(s.rest[2] - s.spot[2]))
		end
		check(res, prefix .. "spin_fixed_spot", s.drift, "<= " .. cfg.SpotTolerance, s.drift <= cfg.SpotTolerance)
		check(res, prefix .. "spin_nothing_slides", s.slide, "<= " .. cfg.SpotTolerance, s.slide <= cfg.SpotTolerance)
		check(res, prefix .. "spin_no_speed_streaks", s.streaks == true, false, s.streaks ~= true)
	end
	local hold = rec.hold[key]
	checkList(res, prefix .. "hidden_body_holds_no_model", hold and hold.hiddenRigs or { "no Hold sample" })
	check(
		res,
		prefix .. "hidden_body_shown_id",
		tostring(hold and hold.hiddenShownId),
		rec.ev.id,
		hold ~= nil and hold.hiddenShownId == rec.ev.id
	)
	local heldLook = hold and hold.look or "no Hold sample"
	check(res, prefix .. "same_light_and_lens_spin_to_hold", heldLook, tostring(s.look), heldLook == s.look)
	local cut = table.clone(s.figure)
	for _, problem in hold and hold.figure or { "no Hold sample" } do
		table.insert(cut, problem)
	end
	checkList(res, prefix .. "bust_framing", cut)
end

-- Waits until the card's Phase is one of `wanted` for two frames running (geometry settled). False on timeout.
local function waitCardPhase(card, wanted, timeout)
	local deadline = os.clock() + timeout
	while card and os.clock() < deadline do
		if wanted[card:GetAttribute("Phase")] then
			RunService.Heartbeat:Wait()
			if wanted[card:GetAttribute("Phase")] then
				return true
			end
		end
		RunService.Heartbeat:Wait()
	end
	return false
end

---------------------------------------------------------------------------------------------------------------
-- Element sets per panel state

-- The layout is solved from the live (desktop) Visible values, so a view a phone never shows at open (UiSpec.PhoneViews
-- Hidden: Client/MarketUi shows the grid only, owner 2026-10-28) must be left out at a phone viewport.
function K.phoneHidden(path, vp)
	if not (vp and vp.Y <= UiResponsive.PHONE_MAX_HEIGHT) then
		return false
	end
	for _, root in UiSpec.PhoneViewsHidden do
		if path == root or string.sub(path, 1, #root + 1) == root .. "/" then
			return true
		end
	end
	return false
end

-- True while a full-screen overlay panel is open and a, b are in different ScreenGuis (UiSpec.FullScreenPanels: it may
-- cover other ScreenGuis, docs/HUD_LAYOUT_SPEC.md section 6).
function K.fullScreenCovers(a, b)
	local guiA, guiB = string.match(a, "^[^/]+"), string.match(b, "^[^/]+")
	if guiA ~= guiB then
		for panel in UiSpec.FullScreenPanels do
			local g, open = string.match(panel, "^[^/]+"), findPath(panel)
			if (g == guiA or g == guiB) and open and effectivelyVisible(open) then
				return true
			end
		end
	end
	return false
end

-- True when UiSpec.HiddenWhilePanelOpen hides the AlwaysOn element `path` while the panels in `open` are open.
local function hiddenByPanel(path, open, vp)
	local rule = UiSpec.HiddenWhilePanelOpen[path]
	if not rule then
		return false
	end
	if rule == "phone_band" then
		return #open > 0 and vp ~= nil and vp.Y <= UiSpec.HudPair.HideMaxHeight
	end
	local except = string.match(rule, "^other_than:(.+)$")
	for _, p in open do
		if rule == "any" or (except and p ~= except) then
			return true
		end
	end
	return false
end

-- True when UiSpec.HiddenWhileBossEvent hides `path` now (the player's BossEvent attribute is true).
function FX.hiddenByBossEvent(path)
	if not player:GetAttribute("BossEvent") then
		return false
	end
	for _, prefix in UiSpec.HiddenWhileBossEvent do
		if string.sub(path, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

-- Every element that is interactive or always on in the given state: AlwaysOn elements (minus the ones declared hidden
-- while that panel is open, UiSpec.HiddenWhilePanelOpen: ui_panels / ui_toast prove they really are hidden then), the
-- open panels and every button inside an open panel that is shown now (it and every ancestor up to the panel Visible:
-- view-switched parts such as ShopUi GiftPicker, DailyBoosts QuestTabs and the desktop-hidden Market Detail/Back are
-- not drawn, so they are measured when their view is open). At rest the compact roll's rect is reserved even between
-- rolls.
function K.shownInPanel(obj, panel)
	while obj and obj ~= panel do
		if obj:IsA("GuiObject") and not obj.Visible then
			return false
		end
		obj = obj.Parent
	end
	return true
end
local function elementsFor(open, vp)
	local list = {}
	for _, guiName in declaredGuis() do
		local g = UiSpec.Guis[guiName]
		for _, p in g.AlwaysOn or {} do
			local obj = findPath(guiName .. "/" .. p)
			local maxHidden = UiSpec.HiddenAtHeight[guiName .. "/" .. p]
			local hiddenAtHeight = maxHidden ~= nil and vp ~= nil and vp.Y <= maxHidden
			local path = guiName .. "/" .. p
			if obj and not hiddenAtHeight and not hiddenByPanel(path, open, vp) and not FX.hiddenByBossEvent(path) then
				table.insert(list, { path = guiName .. "/" .. p, obj = obj })
			end
		end
	end
	for _, p in open do
		local panel = panelBody(p)
		if panel then
			table.insert(list, { path = pathOf(panel), obj = panel, panel = true })
			for _, b in buttonsIn(panel) do
				if K.shownInPanel(b, panel) and not K.phoneHidden(pathOf(b), vp) then
					table.insert(list, { path = pathOf(b), obj = b })
				end
			end
		end
	end
	return list
end

local function underPath(path, root)
	return path == root or string.sub(path, 1, #root + 1) == root .. "/"
end

-- UiSpec.PanelCoversReadouts: the PanelSwitch panel and the read-out an element pair belongs to, or nil.
local function panelReadoutPair(a, b)
	for panelPath in UiSpec.PanelSwitch.Names do
		for _, readout in UiSpec.PanelCoversReadouts.Readouts do
			if underPath(a, panelPath) and underPath(b, readout) then
				return panelPath, readout
			elseif underPath(b, panelPath) and underPath(a, readout) then
				return panelPath, readout
			end
		end
	end
	return nil
end

-- nil when the panel draws over the read-out across the whole region (UiSpec.PanelCoversReadouts), else why not.
local function panelCoverProblem(panelPath, readoutPath, region, rectOf)
	local cfg = UiSpec.PanelCoversReadouts
	local panel, readout = findPath(panelPath), findPath(readoutPath)
	if not (panel and readout) then
		return "missing panel or read-out"
	end
	local pg, rg = guiOf(panel), guiOf(readout)
	if not (pg and rg and pg:IsA("ScreenGui") and rg:IsA("ScreenGui")) then
		return "not in ScreenGuis"
	end
	if pg.DisplayOrder <= rg.DisplayOrder then
		return ("panel DisplayOrder %d <= read-out %d"):format(pg.DisplayOrder, rg.DisplayOrder)
	end
	local surface = panel
	local paper = findPath(panelPath .. "/" .. cfg.ScrollPaper)
	local deeper = true
	if paper and paper:IsA("GuiObject") then
		surface, deeper = paper, false -- the handscroll's paper is what draws (UiSpec.PanelCoversReadouts.ScrollPaper)
	end
	while deeper do
		deeper = false
		for _, name in cfg.Surfaces do
			local child = surface:FindFirstChild(name)
			if child and child:IsA("GuiObject") then
				surface, deeper = child, true
				break
			end
		end
	end
	if not (surface:IsA("GuiObject") and effectivelyVisible(surface)) then
		return "panel surface not shown"
	end
	if surface.BackgroundTransparency > cfg.MaxSurfaceTransparency then
		return ("panel surface BackgroundTransparency %.2f > %.2f"):format(
			surface.BackgroundTransparency,
			cfg.MaxSurfaceTransparency
		)
	end
	local node = surface
	while node and not node:IsA("LayerCollector") do
		if node:IsA("CanvasGroup") and node.GroupTransparency > cfg.MaxSurfaceTransparency then
			return "panel faded by CanvasGroup " .. pathOf(node)
		end
		node = node.Parent
	end
	local sr = clipped(surface, rectOf)
	if not (sr and region and contains(sr, region)) then
		return "overlap " .. (region and rstr(region) or "?") .. " outside the opaque panel surface"
	end
	return nil
end

-- True when `top` draws above `bottom`: a higher ScreenGui DisplayOrder, or in one ScreenGui a descendant of it or a
-- higher ZIndex (Global) / a higher ZIndex of the two branches under their common ancestor (Sibling). Returns ok, why.
function K.drawsAbove(top, bottom)
	local gt, gb = guiOf(top), guiOf(bottom)
	if not (gt and gb and gt:IsA("ScreenGui") and gb:IsA("ScreenGui")) then
		return false, "not in ScreenGuis"
	end
	if gt ~= gb then
		return gt.DisplayOrder > gb.DisplayOrder,
			("%s DisplayOrder %d vs %s %d"):format(gt.Name, gt.DisplayOrder, gb.Name, gb.DisplayOrder)
	end
	if bottom:IsAncestorOf(top) then
		return true, "inside it"
	end
	if gt.ZIndexBehavior == Enum.ZIndexBehavior.Global then
		return top.ZIndex > bottom.ZIndex, ("ZIndex %d vs %d"):format(top.ZIndex, bottom.ZIndex)
	end
	if top:IsAncestorOf(bottom) then
		return false, "contains it"
	end
	local a = top
	while not a.Parent:IsAncestorOf(bottom) do
		a = a.Parent
	end
	local b = bottom
	while b.Parent ~= a.Parent do
		b = b.Parent
	end
	return a.ZIndex > b.ZIndex, ("%s ZIndex %d vs %s %d"):format(a.Name, a.ZIndex, b.Name, b.ZIndex)
end

-- Owner 2026-11-12 (design doc 4.42 "Overlap and dim"): an open panel may overlap a second-column HUD button
-- (UiSpec.SecondColumnButtons) where it draws above it. nil when a, b are not such a pair, else allowed, why-not.
function K.panelOverSecondColumn(a, b)
	for _, buttonPath in UiSpec.SecondColumnButtons do
		local other = (underPath(a, buttonPath) and b) or (underPath(b, buttonPath) and a)
		for _, panelPath in other and allPanels() or {} do
			if underPath(other, panelPath) then
				local panel, button = findPath(panelPath), findPath(buttonPath)
				if not (panel and button) then
					return false, "missing panel or button"
				end
				local ok, why = K.drawsAbove(panel, button)
				return ok, not ok and ("panel not above the button: " .. why) or nil
			end
		end
	end
	return nil
end

-- Design doc 4.42 phone band (owner 2026-12-08, UiSpec.PhoneBand): on a phone viewport an open panel may draw over the
-- HUD inside the band (Race anchor, TURBO, Money, weather). Only the permission to overlap is new: the panel must still
-- hide that HUD, drawn above it with its opaque surface over the whole overlap (panelCoverProblem, the read-out rule).
-- ra, rb: the pair's clipped rects; rectOf: the viewport's rect provider. nil when the pair is not one of these.
function K.panelOverPhoneHud(a, b, vp, ra, rb, rectOf)
	if not (vp and vp.Y <= UiSpec.PhoneBand.PhoneMaxHeight) then
		return nil
	end
	for _, hudPath in UiSpec.PhoneBand.Covers do
		local other = (underPath(a, hudPath) and b) or (underPath(b, hudPath) and a)
		for _, panelPath in other and allPanels() or {} do
			if underPath(other, panelPath) then
				local panel, hud = findPath(panelPath), findPath(hudPath)
				if not (panel and hud) then
					return false, "missing panel or HUD part"
				end
				local ok, why = K.drawsAbove(panel, hud)
				if not ok then
					return false, "panel not above the HUD on a phone: " .. why
				end
				local problem = panelCoverProblem(panelPath, hudPath, ra and rb and intersection(ra, rb), rectOf)
				return problem == nil, problem
			end
		end
	end
	return nil
end

-- a, b: element paths; ra, rb: their (clipped) rects; rectOf: the viewport's rect provider; vp: the viewport (the phone
-- band rule). Returns allowed, why-not.
function K.overlapAllowed(a, b, ra, rb, rectOf, vp)
	-- While a full-screen overlay panel is open (UiSpec.FullScreenPanels), its ScreenGui may cover other ScreenGuis
	-- (docs/HUD_LAYOUT_SPEC.md section 6); checked first, so its panel surface is not judged as a band panel's
	if K.fullScreenCovers(a, b) then
		return true
	end
	-- Owner 2026-11-12 (4.42): an open panel may overlap the Bosses / Team second column, drawn above it
	local second, secondWhy = K.panelOverSecondColumn(a, b)
	if second ~= nil then
		return second, secondWhy
	end
	local phone, phoneWhy = K.panelOverPhoneHud(a, b, vp, ra, rb, rectOf)
	if phone ~= nil then
		return phone, phoneWhy
	end
	local panelPath, readout = panelReadoutPair(a, b)
	if panelPath then
		local problem = panelCoverProblem(panelPath, readout, ra and rb and intersection(ra, rb), rectOf)
		return problem == nil, problem
	end
	-- Leave shows only in the boss event, where the columns hide (design doc 4.40): never shown together
	local other = (a == "RacerBossEvent/LeaveButton" and b) or (b == "RacerBossEvent/LeaveButton" and a)
	if other and (string.find(other, "^HudChrome/Grid/") or string.find(other, "^HudChrome/ShopColumn/")) then
		return true
	end
	for _, pair in UiSpec.AllowOverlap do
		if (pair[1] == a and pair[2] == b) or (pair[1] == b and pair[2] == a) then
			return true
		end
	end
	return false
end

function K.buttonsOf(elements)
	local list = {}
	for _, e in elements do
		if e.obj:IsA("GuiButton") then
			table.insert(list, e)
		end
	end
	return list
end

---------------------------------------------------------------------------------------------------------------
-- Scenarios

local S = {}

function S.ui_legacy_controls(res)
	if not legacyObserver then
		UiScenarios.Init()
	end
	legacyObserver.Run(res, false)
end

function S.ui_legacy_controls_resize(res)
	if not legacyObserver then
		UiScenarios.Init()
	end
	legacyObserver.Run(res, true)
end

function S.ui_motion(res)
	waitGuis()
	local cfg = UiSpec.Motion
	-- The press tick (AUDIO_SPEC 3): no engine HudPressSound; UiPress is a cue of bank keys; Press() alone plays it
	-- (deferred a frame), and a press whose handlers play a cue skips it.
	local retired = findPath(cfg.RetiredSound)
	check(res, "hud_press_sound_retired", retired and retired:GetFullName() or "none", "none", retired == nil)
	local feedbackModule = script.Parent.Parent:FindFirstChild("UiFeedback")
	local feedback = feedbackModule and require(feedbackModule)
	local row = feedback and feedback.Cues[cfg.PressCue]
	local keys = row and row.Variants or {}
	local wrongKeys = {}
	for _, key in cfg.PressKeys do
		if not table.find(keys, key) then
			table.insert(wrongKeys, key .. ": not a UiPress variant")
		end
	end
	checkList(res, "press_tick_is_bank_uipress", wrongKeys)
	local uiGroup = game:GetService("SoundService"):FindFirstChild("UiSfx")
	if feedback and type(feedback.Press) == "function" and uiGroup then
		-- Each play clones a Sound named after its cue into UiSfx (Client/UiFeedback): count the UiPress ones
		local made = 0
		local conn = uiGroup.ChildAdded:Connect(function(child)
			if child.Name == cfg.PressCue then
				made += 1
			end
		end)
		task.wait(0.1) -- clear of the cue cooldown
		feedback.Press()
		task.wait(cfg.PressWait)
		check(res, "press_tick_plays_alone", made, 1, made == 1)
		made = 0
		task.wait(0.1)
		feedback.Press()
		feedback.Play(cfg.PressSkipCue)
		task.wait(cfg.PressWait)
		check(res, "press_tick_skipped_with_a_cue", made, 0, made == 0)
		conn:Disconnect()
	else
		check(res, "press_tick_api", "missing", "UiFeedback.Press", false)
	end

	-- Render current dynamic quest rows so their RacerHover contract is covered.
	local switch = panelSwitch()
	local restore = setPanels({})
	if switch and type(switch.Action) == "function" then
		switch.Action("Quests")
		frames(2)
		if type(switch.Toggle) == "function" then
			switch.Toggle("Backpack")
			frames(2)
		end
	end
	local missing = {}
	local outlined = {}
	local targets = {}
	-- A target the real mouse rests on may legitimately sit at the documented hover / press scale
	local function hoverRestOk(target)
		local scale = target:FindFirstChild(cfg.Scale)
		return scale ~= nil
			and math.abs(scale.Scale - cfg.HoverScaleValue) <= 0.001
			and target.GuiState == Enum.GuiState.Hover
	end
	for _, descendant in playerGui:GetDescendants() do
		-- RacerMotion skips the full-screen click catchers (Backdrop, Toast, ItemMenu's Scrim): they never scale
		local eligible = descendant:IsA("GuiButton")
				and descendant.Name ~= "Backdrop"
				and descendant.Name ~= "Toast"
				and descendant.Name ~= "Scrim"
			or descendant:IsA("Frame")
				and (descendant:GetAttribute("CharacterId") ~= nil or descendant:GetAttribute("RacerHover") == true)
		if eligible then
			table.insert(targets, descendant)
		end
	end
	for _, target in targets do
		local scale = target:FindFirstChild(cfg.Scale)
		if not (scale and scale:IsA("UIScale")) then
			table.insert(missing, pathOf(target) .. ": no " .. cfg.Scale)
		elseif math.abs(scale.Scale - cfg.RestScale) > 0.001 and not hoverRestOk(target) then
			table.insert(missing, pathOf(target) .. ": " .. cfg.Scale .. " at rest is " .. scale.Scale)
		end
		for _, child in target:GetChildren() do
			if
				child.Name == cfg.ForbiddenHighlight
				or (child:IsA("UIStroke") and string.find(string.lower(child.Name), "hover", 1, true))
			then
				table.insert(outlined, pathOf(target) .. ": hover outline " .. child.Name)
			end
		end
	end
	check(res, "motion_targets_found", #targets, "> 0", #targets > 0)
	checkList(res, "buttons_and_hover_rows_have_shared_motion", missing)
	checkList(res, "hover_is_scale_only_no_outline", outlined)
	restore()
end

-- The client must be rendering for any geometry or label check to mean anything: count RenderStepped frames
-- during 1 s of Heartbeat time.
function S.ui_client_rendering(res)
	local count = 0
	local conn = RunService.RenderStepped:Connect(function()
		count += 1
	end)
	local deadline = os.clock() + 1
	while os.clock() < deadline do
		RunService.Heartbeat:Wait()
	end
	conn:Disconnect()
	if count >= 1 then
		notRendering = false
	end
	check(res, "client_rendering", count, ">= 1", count >= 1)
end

function S.ui_inventory(res)
	waitGuis()
	for _, name in declaredGuis() do
		local gui = playerGui:FindFirstChild(name)
		check(res, "gui_exists_" .. name, gui ~= nil, true, gui ~= nil and gui:IsA("ScreenGui"))
		if gui and gui:IsA("ScreenGui") then
			-- The UI scripts live in PlayerScripts and build their ScreenGui once: a reset would delete it for good
			check(res, "gui_survives_respawn_" .. name, gui.ResetOnSpawn, false, gui.ResetOnSpawn == false)
		end
	end
	local unknown = {}
	for _, gui in playerGui:GetChildren() do
		if
			gui:IsA("LayerCollector")
			and not UiSpec.Guis[gui.Name]
			and not UiSpec.IgnoreGuis[gui.Name]
			and not UiSpec.TransientGuis[gui.Name]
		then
			table.insert(unknown, gui.Name)
		end
	end
	checkList(res, "every_screengui_in_spec", unknown)
	local loadingLeft = playerGui:FindFirstChild("LoadingScreen") == nil
	check(res, "loading_screen_closed", loadingLeft, true, loadingLeft)
	-- Only when the harness caught the screen up (it closes after 8 s or more, usually before the harness starts)
	if FX.loading.seen then
		local b = FX.loading.backdrop or {}
		check(res, "loading_backdrop_image", b.isImage, true, b.isImage == true)
		check(res, "loading_backdrop_crop", b.crop, true, b.crop == true)
		check(res, "loading_backdrop_full_screen", b.covers, true, b.covers == true)
		check(res, "loading_backdrop_behind_logo_and_bar", b.behind, true, b.behind == true)
		-- The bar follows real progress: never goes back, and the text always says the fill's own percent
		local bad, last = {}, -1
		for i, r in FX.loading.readings do
			local want = string.format("Loading %d%%", math.floor(r.fill * 100))
			if r.fill < last or r.text ~= want then
				table.insert(bad, string.format("#%d %.3f %q", i, r.fill, r.text))
			end
			last = r.fill
		end
		check(res, "loading_bar_readings", #FX.loading.readings, ">= 1", #FX.loading.readings >= 1)
		checkList(res, "loading_bar_tracks_progress", bad)
	end
	-- Client scripts without a ScreenGui (UiSpec.ClientScripts), e.g. Client/RollAnnounce
	local folder = script.Parent.Parent
	for _, name in UiSpec.ClientScripts do
		local s = folder:FindFirstChild(name)
		check(
			res,
			"client_script_present_" .. name,
			s and s.ClassName or "missing",
			"LocalScript",
			s ~= nil and s:IsA("LocalScript")
		)
	end

	-- Every GuiButton is declared, and every declared button exists the expected number of times
	local counts, undeclared = {}, {}
	for _, b in allButtons() do
		local path = pathOf(b)
		local guiName = splitPath(path)[1]
		local rel = string.sub(path, #guiName + 2)
		-- RacerHud keeps the generated legacy RollControls subtree for compatibility with
		-- the UI asset, but it is not part of the live Racer UI inventory.
		local isLegacyRollControl = guiName == "RacerHud" and string.match(rel, "^RollControls/") ~= nil
		local matched = false
		for i, spec in UiSpec.Guis[guiName].Buttons or {} do
			if pathMatches(spec.Path, rel) then
				local key = guiName .. "#" .. i
				counts[key] = (counts[key] or 0) + 1
				matched = true
				break
			end
		end
		-- The generated HUD retains a hidden legacy RollControls subtree. It must stay hidden and is
		-- checked by ui_hitboxes, but it is not part of the live inventory.
		if not matched and not isLegacyRollControl and effectivelyVisible(b) then
			table.insert(undeclared, path)
		end
	end
	checkList(res, "every_button_in_spec", undeclared)
	for _, guiName in declaredGuis() do
		for i, spec in UiSpec.Guis[guiName].Buttons or {} do
			local want = 1
			if spec.Count == "catalog" then
				want = #CharacterCatalog.All()
			elseif spec.Count == "stats" then
				want = #GachaConfig.STATS
			elseif spec.Count == "upgrades" then
				want = #K.UpgradeTree.Tiles()
			elseif spec.Count == "duel_tracks" then
				want = UiDuel.OfferedTracks()
			elseif spec.Count == "starter_picks" then
				want = #CharacterCatalog.STARTER_PICKS
			elseif spec.Count == "tracks" then
				-- One per track in the chain (Checkpoints cards); "tracks" used to fall through to 1 (got 10, want 1)
				want = #K.TrackRegistry.Chain()
			end
			local got = counts[guiName .. "#" .. i] or 0
			-- "dynamic": the count depends on the view last rendered; ui_daily_boosts and its clicks count the rows
			if spec.Count ~= "dynamic" then
				check(res, "button_count_" .. guiName .. "/" .. spec.Path, got, want, got == want)
			end
		end
	end

	-- Every declared button has a click in UiSpec.Clicks (each stat row and at least one tile)
	local missing = {}
	for _, guiName in declaredGuis() do
		for _, spec in UiSpec.Guis[guiName].Buttons or {} do
			-- Dynamic controls with no guaranteed inventory entry are exercised
			-- structurally by the named scenario instead of inventing fixture state.
			if not spec.ClickCoverage and spec.Count == "stats" then
				for _, stat in GachaConfig.STATS do
					local path = string.gsub(spec.Path, "%*", stat)
					local found = false
					for _, c in UiSpec.Clicks do
						found = found or (c.Gui == guiName and c.Path == path)
					end
					if not found then
						table.insert(missing, guiName .. "/" .. path)
					end
				end
			elseif not spec.ClickCoverage then
				local found = false
				for _, c in UiSpec.Clicks do
					found = found or (c.Gui == guiName and pathMatches(spec.Path, c.Path))
					-- A PressFirst press is a real click on its Path too (the Many press before its Confirm)
					local first = c.Prepare and c.Prepare.PressFirst
					found = found or (first ~= nil and pathMatches(guiName .. "/" .. spec.Path, first.Path))
				end
				if not found then
					table.insert(missing, guiName .. "/" .. spec.Path)
				end
			end
		end
	end
	checkList(res, "every_button_has_a_click", missing)

	for _, guiName in declaredGuis() do
		local g = UiSpec.Guis[guiName]
		local gui = playerGui:FindFirstChild(guiName)
		if g.NonInteractive and gui then
			local bad = {}
			for _, d in gui:GetDescendants() do
				if d:IsA("GuiObject") and swallows(d) then
					table.insert(bad, pathOf(d))
				end
			end
			checkList(res, "non_interactive_" .. guiName, bad)
		end
		for _, partName in g.NonInteractiveParts or {} do
			local bad = {}
			local part = gui and gui:FindFirstChild(partName, true)
			if not part then
				table.insert(bad, guiName .. ": no " .. partName)
			else
				for _, d in { part, table.unpack(part:GetDescendants()) } do
					-- A declared button inside the part is a real control (BossDetails/Back, owner 2026-11-11 draft B)
					local rel = string.sub(pathOf(d), #guiName + 2)
					local declared = false
					for _, spec in d:IsA("GuiButton") and g.Buttons or {} do
						declared = declared or pathMatches(spec.Path, rel)
					end
					if d:IsA("GuiObject") and swallows(d) and not declared then
						table.insert(bad, pathOf(d))
					end
				end
			end
			checkList(res, "non_interactive_" .. guiName .. "_" .. partName, bad)
		end
	end
	-- Shop / Market / Daily dimmers let clicks through to the HUD (owner 2026-10-20)
	for _, p in UiSpec.ClickThroughBackdrops do
		local o = findPath(p)
		local value = o and (o.ClassName .. " Active=" .. tostring(o.Active)) or "missing"
		check(res, "backdrop_click_through_" .. p, value, "Frame Active=false", o ~= nil and not swallows(o))
	end
end

-- The enlarged view's AUTO button and hint at one viewport (contract): RollShowcase/AutoButton at least MinSize,
-- bottom centre with its bottom edge BottomGap px above the screen bottom, above the Hint, clear of the card; the Hint
-- clear of the card; the backdrop click points (corner, INDEX button) off the AUTO button and the card. (AUTO button /
-- hint vs the TURBO LUCK bar is retired, owner decision 2026-10-08: the HUD and its bar are hidden while the view is
-- open, which hud_hidden_while_showcase_open checks.)
function K.showcaseAutoButtonLayout(res, vpName, sim, vp, sgui, backdrop, cardRect)
	local cfg = UiSpec.Showcase.AutoButton
	local auto = sgui:FindFirstChild(cfg.Path)
	local hint = backdrop:FindFirstChild(UiSpec.Showcase.Hint)
	if not (auto and auto:IsA("GuiObject")) then
		check(res, "showcase_autobutton_present_" .. vpName, "missing", "RollShowcase/" .. cfg.Path, false)
		return
	end
	local ar = sim(auto)
	local root = rootRect(sgui, vp)
	local full = R(0, 0, vp.X, vp.Y)
	check(
		res,
		"autobutton_min_size_" .. vpName,
		("%dx%d"):format(math.floor(ar.w + 0.5), math.floor(ar.h + 0.5)),
		(">= %dx%d"):format(cfg.MinSize.X, cfg.MinSize.Y),
		ar.w >= cfg.MinSize.X - TOL and ar.h >= cfg.MinSize.Y - TOL
	)
	local cx = centre(ar)
	local midX = root.x + root.w / 2
	check(res, "autobutton_bottom_centre_x_" .. vpName, cx, midX, math.abs(cx - midX) <= TOL)
	local gap = full.y + full.h - (ar.y + ar.h)
	check(res, "autobutton_bottom_gap_" .. vpName, gap, cfg.BottomGap, math.abs(gap - cfg.BottomGap) <= TOL)
	check(res, "autobutton_inside_viewport_" .. vpName, rstr(ar), rstr(full), contains(full, ar))
	check(
		res,
		"autobutton_clear_of_card_" .. vpName,
		rstr(ar),
		"no overlap " .. rstr(cardRect),
		not intersects(ar, cardRect)
	)
	if hint and hint:IsA("GuiObject") then
		local hr = sim(hint)
		check(res, "autobutton_above_hint_" .. vpName, ar.y + ar.h, "<= " .. hr.y, ar.y + ar.h <= hr.y + TOL)
		check(
			res,
			"hint_clear_of_card_" .. vpName,
			rstr(hr),
			"no overlap " .. rstr(cardRect),
			not intersects(hr, cardRect)
		)
		check(res, "hint_inside_viewport_" .. vpName, rstr(hr), rstr(full), contains(full, hr))
	else
		check(res, "showcase_hint_present_" .. vpName, "missing", "Backdrop/" .. UiSpec.Showcase.Hint, false)
	end
	-- The backdrop clicks of UiSpec.Clicks must land on the backdrop: off the AUTO button (and off the card)
	local ci = UiSpec.Showcase.CornerInset
	local function inside(r, x, y)
		return x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
	end
	local onAuto = inside(ar, vp.X - ci, vp.Y - ci)
	check(res, "showcase_corner_off_autobutton_" .. vpName, onAuto, false, not onAuto)
	-- The INDEX click point (showcase_backdrop_over_index_button) must not reach INDEX or any HUD button while the
	-- view is open: it lands on the full-screen backdrop, or on the Active card (owner-approved uncapped card, it may
	-- cover the point at large viewports; the backdrop ignores presses over the card). It fails on the AUTO button, on
	-- a button inside the card, outside the backdrop, or when the showcase does not draw above INDEX's ScreenGui.
	local index = findPath(UiSpec.Hud.NavButtons[1])
	if index then
		local ix, iy = centre(sim(index))
		local where
		if inside(ar, ix, iy) then
			where = "autobutton"
		elseif not inside(sim(backdrop), ix, iy) then
			where = "off_backdrop"
		else
			local hudGui = guiOf(index)
			if
				hudGui
				and hudGui:IsA("ScreenGui")
				and hudGui.Enabled
				and not (sgui:IsA("ScreenGui") and sgui.DisplayOrder > hudGui.DisplayOrder)
			then
				where = "hud_above_showcase"
			elseif inside(cardRect, ix, iy) then
				where = "card"
				local card = sgui:FindFirstChild(UiSpec.Showcase.Card, true)
				if not (card and card:IsA("GuiObject") and swallows(card)) then
					where = "card_not_active"
				else
					for _, d in card:GetDescendants() do
						-- Visible within the card (the view is closed during ui_layout, so not effectivelyVisible)
						local shownInCard = d:IsA("GuiButton")
						local node = d
						while shownInCard and node and node ~= card do
							shownInCard = not node:IsA("GuiObject") or node.Visible
							node = node.Parent
						end
						if shownInCard and inside(sim(d), ix, iy) then
							where = "card_button:" .. pathOf(d)
							break
						end
					end
				end
			else
				where = "backdrop"
			end
		end
		check(
			res,
			"showcase_index_point_on_backdrop_" .. vpName,
			where,
			"backdrop or card",
			where == "backdrop" or where == "card"
		)
	end
end

-- Owner 2026-10-28 (UiSpec.HudPair, docs/HUD_LAYOUT_SPEC.md section 6): the Items / Upgrade pair stacks above the
-- LEVEL bar at viewport height <= StackMaxHeight, stays beside the bars elsewhere, and is never shrunk on desktop.
function K.hudPairChecks(res)
	local spec = UiSpec.HudPair
	local restore = setPanels({})
	local function byName(name)
		for _, vpSpec in UiSpec.Viewports do
			if vpSpec.Name == name then
				return vpSpec
			end
		end
		return nil
	end
	-- Rects of the pair and its neighbours at one viewport, or nil (with a failed check) when a node is missing.
	local function rectsAt(vpSpec, prefix)
		local rectOf = provider(vpSpec)
		local out = {}
		for _, key in { "Items", "Upgrade", "Level", "Turbo", "Money" } do
			local o = findPath(spec[key])
			if not (o and o:IsA("GuiObject")) then
				check(res, prefix .. "_present", spec[key], "GuiObject", false)
				return nil
			end
			out[key] = rectOf(o)
		end
		out.rectOf = rectOf
		return out
	end
	local function bottom(r)
		return r.y + r.h
	end
	-- Stacked: bottoms at or above Level top and Money top, no overlap with Clear, the brief's rects
	local function stacked(vpSpec, want)
		local tag = vpSpec.Name
		local r = rectsAt(vpSpec, "hud_pair_" .. tag)
		if not r then
			return
		end
		local low = math.max(bottom(r.Items), bottom(r.Upgrade))
		check(res, "hud_pair_above_level_" .. tag, low, "<= " .. r.Level.y, low <= r.Level.y + 0.5)
		check(res, "hud_pair_above_money_" .. tag, low, "<= " .. r.Money.y, low <= r.Money.y + 0.5)
		local hits = {}
		for _, key in { "Items", "Upgrade" } do
			for _, path in spec.Clear do
				local o = findPath(path)
				local other = o and o:IsA("GuiObject") and effectivelyVisible(o) and r.rectOf(o)
				if other and intersects(r[key], other) then
					table.insert(hits, ("%s %s x %s %s"):format(key, rstr(r[key]), path, rstr(other)))
				end
			end
		end
		checkList(res, "hud_pair_clear_" .. tag, hits)
		if want then
			for _, key in { "Items", "Upgrade" } do
				local got, w = r[key], want[key]
				local ok = math.abs(got.x - w.x0) <= spec.Tol
					and math.abs(got.x + got.w - w.x1) <= spec.Tol
					and math.abs(got.y - w.y0) <= spec.Tol
					and math.abs(got.y + got.h - w.y1) <= spec.Tol
				check(
					res,
					("hud_pair_%s_rect_%s"):format(string.lower(key), tag),
					rstr(got),
					("x %d..%d y %d..%d +-%d"):format(w.x0, w.x1, w.y0, w.y1, spec.Tol),
					ok
				)
			end
		end
	end
	-- Beside: Items right edge / Upgrade left edge SlotGap outside the bars, icon centre on the Level / Turbo gap
	local function beside(vpSpec)
		local tag = vpSpec.Name
		local r = rectsAt(vpSpec, "hud_pair_" .. tag)
		if not r then
			return
		end
		local left = math.min(r.Level.x, r.Turbo.x) - spec.SlotGap
		local right = math.max(r.Level.x + r.Level.w, r.Turbo.x + r.Turbo.w) + spec.SlotGap
		local gap = (bottom(r.Level) + r.Turbo.y) / 2
		local bad = {}
		if math.abs(r.Items.x + r.Items.w - left) > TOL then
			table.insert(bad, ("Items right %.1f want %.1f"):format(r.Items.x + r.Items.w, left))
		end
		if math.abs(r.Upgrade.x - right) > TOL then
			table.insert(bad, ("Upgrade left %.1f want %.1f"):format(r.Upgrade.x, right))
		end
		for _, key in { "Items", "Upgrade" } do
			local mid = r[key].y + spec.IconMid * r[key].h
			if math.abs(mid - gap) > TOL then
				table.insert(bad, ("%s icon centre y %.1f want %.1f"):format(key, mid, gap))
			end
		end
		checkList(res, "hud_pair_beside_bars_" .. tag, bad)
	end

	local live = viewport()
	for _, st in spec.Stacked do
		local vpSpec = byName(st.Viewport)
		if vpSpec then
			stacked(vpSpec, st)
		else
			check(res, "hud_pair_viewport_" .. st.Viewport, "missing", "in UiSpec.Viewports", false)
		end
	end
	for _, name in spec.Beside do
		local vpSpec = byName(name)
		if vpSpec then
			beside(vpSpec)
		else
			check(res, "hud_pair_viewport_" .. name, "missing", "in UiSpec.Viewports", false)
		end
	end
	-- The live screen by the same rule as its height
	if live.Y <= spec.StackMaxHeight then
		stacked({ Name = "current" }, nil)
	else
		beside({ Name = "current" })
	end
	-- Desktop: the pair's UIScale is exactly BottomScale (shrink factor 1), modelled and live
	for _, name in spec.Desktop do
		local vpSpec = byName(name)
		local slot = findPath(spec.Items)
		if vpSpec and slot then
			local k = hudPairScale(slot, { vp = vpSpec.Size, cache = {}, unsupported = {} })
			check(res, "hud_pair_unshrunk_" .. name, k, spec.BottomScale, k == spec.BottomScale)
		end
	end
	if live.Y > UiResponsive.PHONE_MAX_HEIGHT then
		local bad = {}
		for _, key in { "Items", "Upgrade" } do
			local slot = findPath(spec[key])
			local scale = slot and slot:FindFirstChild(UiResponsive.HudChrome.ScaleName)
			if not (scale and scale:IsA("UIScale")) then
				table.insert(bad, spec[key] .. ": no UIScale")
			elseif scale.Scale ~= spec.BottomScale then
				table.insert(bad, ("%s: Scale %s want %s"):format(spec[key], tostring(scale.Scale), spec.BottomScale))
			end
		end
		checkList(res, "hud_pair_unshrunk_current", bad)
	end
	restore()
end

-- The UIScale factor over a label at ctx.vp (the live values when ctx has no vp), own and ancestors.
function K.textScale(label, ctx)
	local s, node = 1, label
	while node and not node:IsA("LayerCollector") do
		if ctx.vp then
			s *= ownScale(node, ctx) * (FX.frameRatio(node, ctx) or 1) -- an Index frame's TextSizes are g.px too (live)
		else
			for _, child in node:GetChildren() do
				if child:IsA("UIScale") and not UiSpec.TransientScales[child.Name] then
					s *= child.Scale
				end
			end
		end
		node = node.Parent
	end
	return s
end

function S.ui_layout(res)
	waitGuis()
	-- Summon and the Bosses button show from rebirth 1 (c80e4de): the HUD is judged as it stands from then on, and
	-- RebirthLevel goes back at the end so later scenarios see the saved value.
	local unlocked, unlockErr = UiScenarios.RequestSetup("hud_unlock")
	if unlocked then
		local summon, by = findPath(UiSpec.Hud.Summon), os.clock() + UiScenarios.SETUP_WAIT
		while not (summon and summon.Visible) and os.clock() < by do
			task.wait(0.1)
			summon = findPath(UiSpec.Hud.Summon)
		end
		renderFrame()
	else
		stateMissing(res, "hud_unlock", "hud_unlock", unlockErr)
	end
	for _, state in K.STATES do
		local restore = setPanels(state.Open)
		for _, vpSpec in UiSpec.Viewports do
			local rectOf, vp, ctx = provider(vpSpec)
			local tag = state.Name .. "_" .. vpSpec.Name
			local elements = elementsFor(state.Open, vp)
			local rects = {}
			for _, e in elements do
				rects[e] = clipped(e.obj, rectOf)
			end

			-- 1. No two interactive / always-on elements overlap
			local overlaps = {}
			for i = 1, #elements do
				for j = i + 1, #elements do
					local a, b = elements[i], elements[j]
					local ra, rb = rects[a], rects[b]
					if
						ra
						and rb
						and not a.obj:IsAncestorOf(b.obj)
						and not b.obj:IsAncestorOf(a.obj)
						and intersects(ra, rb)
					then
						local allowed, why = K.overlapAllowed(a.path, b.path, ra, rb, rectOf, vp)
						if not allowed then
							table.insert(
								overlaps,
								a.path
									.. rstr(ra)
									.. " x "
									.. b.path
									.. rstr(rb)
									.. (why and (" (" .. why .. ")") or "")
							)
						end
					end
				end
			end
			checkList(res, "no_overlap_" .. tag, overlaps)

			-- 2. Everything inside the viewport, and below the top bar unless IgnoreGuiInset
			local outside = {}
			for _, e in elements do
				local r = rects[e]
				if r and not contains(rootRect(guiOf(e.obj), vp), r) then
					table.insert(outside, e.path .. rstr(r))
				end
			end
			checkList(res, "inside_viewport_" .. tag, outside)

			-- 3. No label's drawn text runs under a button (text that hides a button or is hidden by it)
			local buttons = K.buttonsOf(elements)
			local textHits = {}
			for _, e in elements do
				if not e.obj:IsA("GuiButton") then
					local labels = { e.obj }
					for _, d in e.obj:GetDescendants() do
						table.insert(labels, d)
					end
					for _, l in labels do
						if
							(l:IsA("TextLabel") or l:IsA("TextBox"))
							and effectivelyVisible(l)
							and not UiSpec.TransientLabels[l.Name] -- owner 2026-11-10: the "+$" float is exempt
							and not l:FindFirstAncestorWhichIsA("GuiButton")
							and not K.phoneHidden(pathOf(l), vp)
						then
							local lr = clipped(l, rectOf)
							local tr = lr and textRect(l, rectOf(l), K.textScale(l, ctx))
							tr = tr and intersection(tr, lr) or tr
							if tr then
								for _, b in buttons do
									local br = rects[b]
									if
										br
										and not b.obj:IsAncestorOf(l)
										and intersects(tr, br)
										and not K.fullScreenCovers(pathOf(l), b.path)
										-- Owner 2026-11-12 (4.42): panel text may lie over the Bosses / Team column, drawn above it
										and K.panelOverSecondColumn(pathOf(l), b.path) ~= true
									then
										-- A read-out's text under a panel button is fine only where the panel
										-- verifiably draws over the read-out (UiSpec.PanelCoversReadouts)
										local lp = pathOf(l)
										local panelPath, readout = panelReadoutPair(lp, b.path)
										local why = panelPath
											and panelCoverProblem(panelPath, readout, intersection(tr, br), rectOf)
										if not panelPath or why then
											table.insert(
												textHits,
												lp
													.. " text"
													.. rstr(tr)
													.. " x "
													.. b.path
													.. (why and (" (" .. why .. ")") or "")
											)
										end
									end
								end
							end
						end
					end
				end
			end
			checkList(res, "text_clear_of_buttons_" .. tag, textHits)

			if state.Name == "rest" then
				-- 4. Placement promised by the brief / CLAUDE.md
				local function rootOf(path)
					local o = findPath(path)
					return o and rootRect(guiOf(o), vp)
				end
				-- Settings sits in the top-right corner (UiSpec.TopControls; the Race button's top-centre place is
				-- checked below)
				local settings = findPath(UiSpec.TopControls.Settings)
				if settings then
					local r, root = rectOf(settings), rootOf(UiSpec.TopControls.Settings)
					local gap = root.x + root.w - (r.x + r.w)
					check(
						res,
						"settings_top_right_edge_" .. vpSpec.Name,
						gap,
						UiSpec.TopControls.SettingsMaxRightGap,
						gap >= -TOL and gap <= UiSpec.TopControls.SettingsMaxRightGap
					)
					local topGap = r.y - root.y
					check(
						res,
						"settings_top_right_top_" .. vpSpec.Name,
						topGap,
						UiSpec.TopControls.SettingsMaxTopGap,
						topGap >= -TOL and topGap <= UiSpec.TopControls.SettingsMaxTopGap
					)
				else
					check(res, "settings_top_right_" .. vpSpec.Name, "missing", "present", false)
				end
				-- retired: speed_group_centred_* (no Speed read-out, design doc 4.13, owner 2026-11-01)
				-- retired: auto_left_of_daily_*, auto_at_daily_height_* (Auto left the row, design doc 4.40)
				local offRow = {}
				for _, path in UiSpec.Hud.TopRow do
					local pill = findPath(path)
					if not pill then
						table.insert(offRow, path .. " missing")
					elseif not contains(rootOf(path), rectOf(pill)) then
						table.insert(offRow, path .. rstr(rectOf(pill)))
					end
				end
				checkList(res, "top_right_row_on_screen_" .. vpSpec.Name, offRow)
				-- The compact roll sits at the very top centre: it never runs into that row
				local toastAtTop, overRow = findPath("RollToast/Toast"), {}
				for _, path in UiSpec.Hud.TopRow do
					local pill = findPath(path)
					if toastAtTop and pill and intersects(rectOf(toastAtTop), rectOf(pill)) then
						table.insert(overRow, path .. rstr(rectOf(pill)) .. " x Toast" .. rstr(rectOf(toastAtTop)))
					end
				end
				if not toastAtTop then
					overRow = { "no RollToast/Toast" }
				end
				checkList(res, "toast_clear_of_top_right_row_" .. vpSpec.Name, overRow)
				-- Design doc 4.40 "HUD layout" (split L/R): NavButtons 1..ColumnSize are the left column (Index, Items,
				-- Rebirth) at most NavMaxLeftGap from the screen's left edge, the next RightColumnSize the right column (Quests,
				-- Shop; Market is a top-right pill) at most NavMaxLeftGap from its right edge. Each column shares one x and stacks top to bottom
				-- 0..ColumnGap apart (a phone's UIScale only shrinks it); every button is Cell x its holder's UIScale.
				local colSize, colGap = UiSpec.Hud.ColumnSize, UiSpec.Hud.ColumnGap
				local tileRects, gridWrong = {}, {}
				for i, path in UiSpec.Hud.NavButtons do
					local t = findPath(path)
					if t then
						tileRects[i] = rectOf(t)
					else
						table.insert(gridWrong, path .. " missing")
					end
				end
				local function gapOk(g)
					return g >= -TOL and g <= colGap + TOL
				end
				local wantButtons = colSize + UiSpec.Hud.RightColumnSize
				if #UiSpec.Hud.NavButtons ~= wantButtons then
					table.insert(gridWrong, ("%d NavButtons, want %d"):format(#UiSpec.Hud.NavButtons, wantButtons))
				end
				-- each column holds exactly its buttons (Market left the right column, design doc 4.40)
				for holderPath, want in
					{ [UiSpec.Hud.Grid] = colSize, [UiSpec.Hud.ShopColumn] = UiSpec.Hud.RightColumnSize }
				do
					local count = 0
					for _, c in findPath(holderPath) and findPath(holderPath):GetChildren() or {} do
						if c:IsA("GuiButton") then
							count += 1
						end
					end
					if count ~= want then
						table.insert(gridWrong, ("%s holds %d buttons, want %d"):format(holderPath, count, want))
					end
				end
				if #gridWrong == 0 then
					for i, r in tileRects do
						local path = UiSpec.Hud.NavButtons[i]
						local isLeft = i <= colSize
						local holder = isLeft and UiSpec.Hud.Grid or UiSpec.Hud.ShopColumn
						local want = UiSpec.Hud.Cell * (UiResponsive.HudChromeScale(holder, vp) or 1)
						if math.abs(r.w - want.X) > TOL or math.abs(r.h - want.Y) > TOL then
							table.insert(gridWrong, ("%s%s not the %gx%g cell"):format(path, rstr(r), want.X, want.Y))
						end
						if i ~= 1 and i ~= colSize + 1 then -- not the top of a column
							local above = tileRects[i - 1]
							local g = r.y - (above.y + above.h)
							if math.abs(r.x - above.x) > TOL or not gapOk(g) then
								table.insert(
									gridWrong,
									("%s%s not below %s%s (gap %g)"):format(
										path,
										rstr(r),
										UiSpec.Hud.NavButtons[i - 1],
										rstr(above),
										g
									)
								)
							end
						end
						local root = rootOf(path)
						if not contains(root, r) then
							table.insert(gridWrong, path .. rstr(r) .. " off screen")
						else
							local edgeGap = isLeft and r.x - root.x or root.x + root.w - (r.x + r.w)
							if edgeGap > UiSpec.Hud.NavMaxLeftGap + TOL then
								table.insert(
									gridWrong,
									("%s%s %g px from the %s edge, max %g"):format(
										path,
										rstr(r),
										edgeGap,
										isLeft and "left" or "right",
										UiSpec.Hud.NavMaxLeftGap
									)
								)
							end
						end
					end
				end
				checkList(res, "hud_grid_two_columns_" .. vpSpec.Name, gridWrong)
				local questsTile = findPath(UiSpec.Hud.Quests)
				if questsTile then
					local qr = rectOf(questsTile)
					check(
						res,
						"quests_on_screen_" .. vpSpec.Name,
						rstr(qr),
						"inside the screen",
						contains(rootOf(UiSpec.Hud.Quests), qr)
					)
				else
					check(res, "quests_on_screen_" .. vpSpec.Name, "missing", "present", false)
				end
				-- RacerHud/Race is hidden: this only holds the anchor the Toast and the panel bands read in place
				local toggle = findPath(UiSpec.Hud.Race)
				if toggle then
					local r, root = rectOf(toggle), rootOf(UiSpec.Hud.Race)
					local cx, cy = centre(r)
					local midX = root.x + root.w / 2
					check(res, "autorace_top_centre_x_" .. vpSpec.Name, cx, midX, math.abs(cx - midX) <= TOL)
					check(
						res,
						"autorace_below_topbar_" .. vpSpec.Name,
						cy,
						UiSpec.Hud.RaceTop,
						r.y >= UiSpec.Hud.RaceTop - TOL
					)
				else
					check(res, "autorace_top_centre_" .. vpSpec.Name, "missing", "present", false)
				end
				-- Rolls strip (spec section 5, owner's revision): only the TurboBar, bottom centre, its bottom edge
				-- BottomGap px above the screen bottom, BarSize. (The compact roll card moved to the top centre,
				-- docs/ROLL_ANIMATION_SPEC.md: the overlap checks above place it at its contract rect, ui_toast
				-- proves the live card sits there.)
				local turboBar = findPath(UiSpec.Hud.Turbo)
				if turboBar then
					local bb, root = rectOf(turboBar), rootOf(UiSpec.Hud.Turbo)
					local cx = centre(bb)
					local midX = root.x + root.w / 2
					check(res, "turbobar_bottom_centre_x_" .. vpSpec.Name, cx, midX, math.abs(cx - midX) <= TOL)
					local gap = root.y + root.h - (bb.y + bb.h)
					local phone = vp.Y <= 500
					local wantGap = phone and UiSpec.Hud.TurboBottomGap.Phone or UiSpec.Hud.TurboBottomGap.Desktop
					check(res, "turbo_bottom_gap_" .. vpSpec.Name, gap, wantGap, math.abs(gap - wantGap) <= TOL)
					check(res, "turbo_centred_" .. vpSpec.Name, cx, midX, math.abs(cx - midX) <= TOL)
				else
					check(res, "turbo_bottom_centre_" .. vpSpec.Name, "missing", "present", false)
				end
				-- The showcase (an overlay, closed at rest): backdrop full screen, card centred and on screen
				local sgui = playerGui:FindFirstChild(UiSpec.Showcase.Gui)
				local backdrop = sgui and sgui:FindFirstChild(UiSpec.Showcase.Backdrop)
				local card = sgui and sgui:FindFirstChild(UiSpec.Showcase.Card, true)
				if backdrop and card and backdrop:IsA("GuiObject") and card:IsA("GuiObject") then
					local sim = provider(vpSpec.Size and vpSpec or { Name = "current_sim", Size = vp })
					local br, cr = sim(backdrop), sim(card)
					local full = R(0, 0, vp.X, vp.Y)
					check(
						res,
						"showcase_backdrop_full_screen_" .. vpSpec.Name,
						rstr(br),
						rstr(full),
						contains(br, full)
					)
					local root = rootRect(sgui, vp)
					local ccx, ccy = centre(cr)
					local mx = centre(root)
					-- Contract: the generated card is centred at CardCentreScale of the viewport.
					local d = math.max(
						math.abs(ccx - mx),
						math.abs(ccy - (root.y + root.h * UiSpec.Showcase.CardCentreScale))
					)
					check(res, "showcase_card_centred_" .. vpSpec.Name, d, TOL, d <= TOL)
					check(
						res,
						"showcase_card_inside_viewport_" .. vpSpec.Name,
						rstr(cr),
						rstr(full),
						contains(full, cr)
					)
					-- (No ENLARGED_MAX cap: owner decision 2026-10-08, the card follows RollShowcase.ui.json x k.)
					local ci = UiSpec.Showcase.CornerInset
					local cornerOnCard = vp.X - ci >= cr.x
						and vp.X - ci <= cr.x + cr.w
						and vp.Y - ci >= cr.y
						and vp.Y - ci <= cr.y + cr.h
					check(res, "showcase_corner_off_card_" .. vpSpec.Name, cornerOnCard, false, not cornerOnCard)
					K.showcaseAutoButtonLayout(res, vpSpec.Name, sim, vp, sgui, backdrop, cr)
				else
					check(res, "showcase_backdrop_full_screen_" .. vpSpec.Name, "missing", "Backdrop and Card", false)
				end
				local shade = playerGui:FindFirstChild("LoserScreen")
				shade = shade and shade:FindFirstChildWhichIsA("GuiObject")
				if shade then
					local sim = provider(vpSpec.Size and vpSpec or { Name = "current_sim", Size = vp })
					local r = sim(shade)
					local full = R(0, 0, vp.X, vp.Y)
					local ok = math.abs(r.x) <= TOL and math.abs(r.y) <= TOL and contains(r, full)
					check(res, "loser_overlay_full_screen_" .. vpSpec.Name, rstr(r), rstr(full), ok)
				else
					check(res, "loser_overlay_full_screen_" .. vpSpec.Name, "missing", "present", false)
				end
			end
			-- An open panel never covers the top controls (Race top centre, Settings top right): both stay clickable
			-- (A full-screen overlay, UiSpec.FullScreenPanels, is exempt: docs/UPGRADE_TREE_SPEC.md section 5.)
			for _, panelPath in state.Open do
				local panel = panelBody(panelPath)
				for _, key in not UiSpec.FullScreenPanels[panelPath] and { "Race", "Settings" } or {} do
					-- Design doc 4.27, Client/HudChrome: at phone-band heights (<= 500) Auto hides under any open panel, so nothing is covered.
					if hiddenByPanel(UiSpec.TopControls[key], state.Open, vp) then
						continue
					end
					local name = "panel_clear_of_top_controls_" .. panelPath .. "_" .. key .. "_" .. vpSpec.Name
					local control = findPath(UiSpec.TopControls[key])
					if panel and control then
						local pr, cr = rectOf(panel), rectOf(control)
						check(res, name, rstr(pr) .. " x " .. rstr(cr), "no overlap", not intersects(pr, cr))
					else
						check(res, name, "missing", "present", false)
					end
				end
			end
			-- The four Racer panels sit in the PanelBand (docs/HUD_LAYOUT_SPEC.md sections 1 and 6, Client/PanelBand.Rect,
			-- read by RacerUiController.fitPanels): centred horizontally, Gap below the Race Face, Gap above the TURBO
			-- LUCK bar, inside the band (Gap clear of both icon columns and what sticks out of them, the wider margin on
			-- both sides, design doc 4.40 split L/R; above Money when Money reaches into it), centred vertically in the band.
			-- The duel panels sit in the same band (owner 2026-12-21, DUEL_SPEC 3 rewritten; they were held below Race and
			-- above TURBO until then) and are judged by the same checks.
			for _, panelPath in state.Open do
				local prefix = UiSpec.RacerPanelBand.Panels[panelPath] or UiSpec.Duel.Panels[panelPath]
				if prefix then
					local p = findPath(panelPath)
					local race, turbo = findPath(UiSpec.Hud.Race), findPath(UiSpec.Hud.Turbo)
					local nav = findPath(UiSpec.RacerPanelBand.Navigation)
					local raceBox, shop = findPath(UiSpec.Band.Race), findPath(UiSpec.RacerPanelBand.ShopColumn)
					local money = findPath(UiSpec.Band.Money)
					local tagV = "_" .. vpSpec.Name
					if p and race and turbo and nav and raceBox and shop and money then
						local gap = UiSpec.RacerPanelBand.Gap
						local r, root = rectOf(p), rootRect(guiOf(p), vp)
						local br, anchor = rectOf(turbo), rectOf(raceBox)
						local cx, cy = centre(r)
						-- the grid includes what sticks out of it (the Rebirth PointsBadge): every GuiObject descendant
						-- with Visible = true, as PanelBand.Rect reads it
						local function partsOf(holder)
							local parts = {}
							for _, d in holder:GetDescendants() do
								if d:IsA("GuiObject") and d.Visible then
									table.insert(parts, rectOf(d))
								end
							end
							return parts
						end
						local left, top, right, bottom = UiShopMarket.Band(vp, {
							Race = anchor,
							Turbo = br,
							Navigation = rectOf(nav),
							NavigationParts = partsOf(nav),
							ShopColumn = rectOf(shop),
							ShopColumnParts = partsOf(shop),
							Money = rectOf(money),
							MoneyShown = money:IsA("GuiObject") and money.Visible,
						})
						-- Design doc 4.40: panels centre in the band between the two columns
						local dx = math.abs(cx - (left + right) / 2)
						check(res, prefix .. "_centred_x" .. tagV, dx, TOL, dx <= TOL)
						-- Design doc 4.42 "Panel size": the band top (ReachUp over the Race anchor + Gap, PanelBand.Rect)
						local minTop = math.max(inset().Y + gap, anchor.y + anchor.h + gap - UiSpec.Band.ReachUp)
						local maxBottom = br.y - UiSpec.Band.ReachDown
						-- phones (4.42 as amended 2026-12-08, UiSpec.PhoneBand): inset + TopGap .. the bottom - BottomGap
						if vp.Y <= UiSpec.PhoneBand.PhoneMaxHeight then
							minTop = inset().Y + UiSpec.PhoneBand.TopGap
							maxBottom = vp.Y - UiSpec.PhoneBand.BottomGap
						end
						check(res, prefix .. "_below_autorace" .. tagV, r.y, ">= " .. minTop, r.y >= minTop - TOL)
						check(
							res,
							prefix .. "_above_turbo" .. tagV,
							r.y + r.h,
							"<= " .. maxBottom,
							r.y + r.h <= maxBottom + TOL
						)
						check(
							res,
							prefix .. "_clear_of_nav" .. tagV,
							("%s..%s"):format(math.floor(r.x + 0.5), math.floor(r.x + r.w + 0.5)),
							("%s..%s"):format(math.floor(left + 0.5), math.floor(right + 0.5)),
							r.x >= left - TOL and r.x + r.w <= right + TOL
						)
						check(
							res,
							prefix .. "_inside_band" .. tagV,
							rstr(r),
							rstr(R(left, top, right - left, bottom - top)),
							r.y >= top - TOL and r.y + r.h <= bottom + TOL
						)
						local mid = (top + bottom) / 2
						check(res, prefix .. "_band_centred_y" .. tagV, cy, mid, math.abs(cy - mid) <= TOL)
						if UiSpec.Duel.Panels[panelPath] then
							-- kept from the duel panels' own checks (before 2026-12-21)
							check(
								res,
								prefix .. "_positive_size" .. tagV,
								("%dx%d"):format(r.w, r.h),
								"positive area inside the viewport",
								r.w > 0 and r.h > 0 and contains(root, r)
							)
						end
						if prefix == "index_panel" then
							local rootBottom = root.y + root.h
							check(
								res,
								"index_panel_above_bottom" .. tagV,
								r.y + r.h,
								rootBottom,
								r.y + r.h <= rootBottom + TOL
							)
						end
					else
						check(
							res,
							prefix .. "_centred_x" .. tagV,
							"missing",
							"panel, Race, Turbo, Grid, ShopColumn, Money",
							false
						)
					end
				end
			end

			-- 5. The layout model handles every layout object it met (and matches the engine, below)
			if vpSpec.Size then
				local list = {}
				for path, what in ctx.unsupported do
					table.insert(list, path .. ":" .. what)
				end
				table.sort(list)
				checkList(res, "layout_model_supported_" .. tag, list)
			end
		end

		-- The solver agrees with the engine on the live viewport (so the other viewports can be trusted). Measured at
		-- rest: PanelSwitch's open motion (MotionScale 0.9 -> 1, Back easing, HUD_LAYOUT_SPEC section 10; on a Racer
		-- panel its layout UIScale times MotionK, UI audit A29) is the spec'd motion, not its layout (2026-10-28:
		-- RacerWelcome/Panel was caught at the 0.7% overshoot, 705x356 for 700x353, 4.97 px). Waits at most
		-- Waits.MotionRest; a motion that never rests still fails below.
		local function moving()
			for _, panelPath in state.Open do
				local p = findPath(panelPath)
				for _, o in p and { p, table.unpack(p:GetDescendants()) } or {} do
					if o.Name == "MotionScale" and o:IsA("UIScale") and math.abs(o.Scale - 1) > 1e-3 then
						return true
					end
					if o.Name == "MotionK" and o:IsA("NumberValue") and math.abs(o.Value - 1) > 1e-3 then
						return true
					end
				end
			end
			return false
		end
		local restBy = os.clock() + UiSpec.Waits.MotionRest
		repeat
			renderFrame()
		until not moving() or os.clock() > restBy
		-- A running pulse (the Bosses button's PulseScale while an event is joinable, 1.0-1.02) is feedback the model
		-- counts as 1 (UiSpec.TransientScales): every UiMotion.Pulse rests while UiTestHoldPulses is set (Studio seam),
		-- so the engine is measured at 1 too; the pulses run again after (lead's Studio run 2026-12-09, BossButton
		-- 86x96 engine vs 84x94 model)
		player:SetAttribute(K.UiMotion.HOLD_PULSES, true)
		-- The real mouse may rest on a HUD button: its HoverScale (RacerMotion, 1.035) is feedback the model counts as 1
		-- (UiSpec.TransientScales), so the engine is measured at 1 too and the hover is put back after
		local hovered = {}
		for _, o in playerGui:GetDescendants() do
			if o.Name == "HoverScale" and o:IsA("UIScale") and o.Scale ~= 1 then
				hovered[o] = o.Scale
				o.Scale = 1
			end
		end
		-- the pulse and hover scales on the measured elements and their ancestors are at rest, as the model counts them
		-- (MotionScale: the open panels' motion was waited for above). A hover tween put back to 1 may still be
		-- finishing: waited for briefly (Waits.MotionRest at most), then judged.
		local function unrested()
			local out, seen = {}, {}
			for _, e in elementsFor(state.Open) do
				local o = effectivelyVisible(e.obj) and e.obj or nil
				while o and not o:IsA("LayerCollector") do
					for _, s in o:GetChildren() do
						if
							not seen[s]
							and s:IsA("UIScale")
							and (s.Name == "PulseScale" or s.Name == "HoverScale")
							and math.abs(s.Scale - 1) > 1e-3
						then
							seen[s] = true
							table.insert(out, pathOf(s) .. (" %.3f"):format(s.Scale))
						end
					end
					o = o.Parent
				end
			end
			return out
		end
		local settleBy = os.clock() + UiSpec.Waits.MotionRest
		repeat
			renderFrame()
		until #unrested() == 0 or os.clock() > settleBy
		checkList(res, "transient_scales_at_rest_" .. state.Name, unrested())
		local sim = provider({ Name = "current_sim", Size = viewport() })
		local worst, worstPath = 0, "none"
		for _, e in elementsFor(state.Open) do
			-- The roll cards are placed at their contract rect here; liveVsNominal compares them with the engine
			if effectivelyVisible(e.obj) and not cardKind(e.obj) then
				local a, b = realRect(e.obj), sim(e.obj)
				local d = math.max(math.abs(a.x - b.x), math.abs(a.y - b.y), math.abs(a.w - b.w), math.abs(a.h - b.h))
				if d > worst then
					-- (both rects in the value, so a mismatch names where engine and model part)
					worst, worstPath = d, e.path .. " engine " .. rstr(a) .. " model " .. rstr(b)
				end
			end
		end
		check(
			res,
			"layout_model_matches_engine_" .. state.Name,
			worstPath .. " d=" .. tostring(worst),
			UiSpec.ModelDrift,
			worst <= UiSpec.ModelDrift
		)
		-- The runtime layouts the other variant is solved from (UiResponsive.RuntimeLayout) still match the live panel
		for _, panelPath in state.Open do
			local frame = findPath(panelPath)
			if frame and not UiResponsive.HasRuntimeLayout(panelPath) then
				frame = frame:FindFirstChild("Modal") -- DailyBoosts/ModalBackdrop opens DailyBoosts/ModalBackdrop/Modal
			end
			if frame and UiResponsive.HasRuntimeLayout(pathOf(frame)) then
				checkList(res, "runtime_model_matches_live_" .. state.Name, FX.runtimeDrift(frame))
			end
		end
		if worst > UiSpec.ModelDrift then
			check(res, "layout_model_worst_" .. state.Name, worstPath, "none", false)
		end
		for scale, value in hovered do
			if scale.Parent and scale.Scale == 1 then
				scale.Scale = value
			end
		end
		player:SetAttribute(K.UiMotion.HOLD_PULSES, nil) -- the pulses run again
		restore()
	end
	K.hudPairChecks(res)
	if unlocked then
		local rf = ReplicatedStorage:FindFirstChild("UiTestSetupRequest")
		if rf then
			pcall(rf.InvokeServer, rf, "restore:hud_unlock")
		end
		UiScenarios.Applied.hud_unlock = nil
	end
end

-- docs/HUD_LAYOUT_SPEC.md section 6 / UPGRADE_TREE_SPEC.md section 5: while a full-screen overlay panel
-- (UiSpec.FullScreenPanels) is open, a button of ANOTHER ScreenGui may lie under that overlay's ScreenGui.
function K.underOverlay(button, top, open)
	local g, tg = guiOf(button), guiOf(top)
	if g == tg then
		return false
	end
	for _, panelPath in open do
		local panel = UiSpec.FullScreenPanels[panelPath] and findPath(panelPath)
		if panel and effectivelyVisible(panel) and guiOf(panel) == tg then
			return true
		end
	end
	return false
end

function S.ui_hitboxes(res)
	waitGuis()
	local pad = UiSpec.MaxHitboxPadding

	-- Probe sanity: the engine query works in the coordinates used here, front-most first
	do
		local restore = setPanels({})
		local open = findPath(UiSpec.Hud.NavButtons[1])
		local ok = false
		if open then
			local cx, cy = centre(realRect(open))
			ok = table.find(hitsAt(cx, cy), open) ~= nil
		end
		check(res, "probe_coordinates_valid", ok, true, ok)
		restore()
		restore = setPanels({ "RacerIndex/Panel" })
		local close, panel = findPath("RacerIndex/Panel/Face/Header/Face/Close/Face"), findPath("RacerIndex/Panel")
		local order = false
		if close and panel then
			local cx, cy = centre(realRect(close))
			local hits = hitsAt(cx, cy)
			local ic, ip = table.find(hits, close), table.find(hits, panel)
			order = ic ~= nil and ip ~= nil and ic < ip
		end
		check(res, "probe_order_frontmost_first", order, true, order)
		restore()
	end

	for _, state in K.STATES do
		local restore = setPanels(state.Open)
		-- A roll caught in PopIn / Exit: the compact roll's Body scales through nothing there (POP, EXIT), so its Toast
		-- draws nothing and has no hit. And a Toast that just showed or hid is hit-tested by the last frame's layout.
		-- Measure it settled, unchanged for a frame; nothing below yields.
		local toast = findPath("RollToast/Toast")
		local settleBy = os.clock() + UiSpec.Waits.MotionRest
		while toast and os.clock() < settleBy do
			local phase, shown = toast:GetAttribute("Phase"), toast.Visible
			renderFrame()
			local same = phase == toast:GetAttribute("Phase") and shown == toast.Visible
			if same and phase ~= "PopIn" and phase ~= "Exit" then
				break
			end
		end
		local vp = viewport()
		local spill, padded, hiddenHit, covered, invisible, clippedHit, looks = {}, {}, {}, {}, {}, {}, {}
		for _, b in allButtons() do
			local path = pathOf(b)
			local r = realRect(b)
			local visible = effectivelyVisible(b)
			if visible then
				-- inside the visible parent (or the ScreenGui's area); a parent with no area is an anchor (UiSpec.Hitbox)
				local parent = b.Parent
				while
					parent:IsA("GuiObject")
					and (parent.AbsoluteSize.X <= 0 or parent.AbsoluteSize.Y <= 0)
					and parent.Parent
				do
					parent = parent.Parent
				end
				local artClose = b:FindFirstChild(UiSpec.Hitbox.ArtClose)
				-- (QuestAnimeStyle's close is itself an ImageButton showing the Index close art)
				FX.indexCloseArt = FX.indexCloseArt
					or require(script.Parent.Parent:WaitForChild("IndexAnimeStyle")).Art.Close
				if
					(artClose and artClose:IsA("ImageLabel")) or (b:IsA("ImageButton") and b.Image == FX.indexCloseArt)
				then
					local gui = b:FindFirstAncestorWhichIsA("LayerCollector")
					parent = gui or parent -- over the panel corner by design: judged inside the screen
				end
				local pr = parent:IsA("LayerCollector") and rootRect(parent, vp) or realRect(parent)
				if parent:IsA("ScrollingFrame") then
					-- Any scrolling parent (the panning Upgrades tree, the Backpack Items list, ...): the button must lie
					-- inside the full scrolled canvas, not the window. Off-window clicks remain checked below
					-- (clipped_buttons_not_clickable_*).
					pr = R(
						pr.x - parent.CanvasPosition.X,
						pr.y - parent.CanvasPosition.Y,
						math.max(pr.w, parent.AbsoluteCanvasSize.X),
						math.max(pr.h, parent.AbsoluteCanvasSize.Y)
					)
				end
				if not contains(pr, r) then
					table.insert(spill, path .. rstr(r) .. " outside " .. rstr(pr))
				end
				-- no bigger than what it shows
				local opaque = b.BackgroundTransparency < 0.95
					or (b:IsA("ImageButton") and b.Image ~= "" and b.ImageTransparency < 0.95)
				-- Only what can be SEEN and CLICKED counts: the hitbox and every part (and the button's own
				-- text) are cut by their ClipsDescendants ancestors first (a long reel strip inside a clipping
				-- window, a tree node half outside the panning Upgrades canvas). A button clipped away entirely
				-- is skipped here: clipped_buttons_not_clickable_* already proves it can not be clicked.
				local hitbox = clipped(b, realRect)
				if not opaque and hitbox then
					local content = nil
					if b:IsA("TextButton") then
						local tr = textRect(b, r)
						content = tr and intersection(tr, hitbox) or nil
					end
					local drawnParts = b:GetDescendants()
					if UiSpec.Hitbox.RowButtons[path] then
						drawnParts = {}
						for _, d in b.Parent:GetDescendants() do
							if d ~= b and not b:IsAncestorOf(d) then
								table.insert(drawnParts, d)
							end
						end
					end
					for _, d in drawnParts do
						if d:IsA("GuiObject") and effectivelyVisible(d) then
							local drawn = d.BackgroundTransparency < 0.95
								or ((d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text ~= "" and d.TextTransparency < 0.95)
								or ((d:IsA("ImageLabel") or d:IsA("ImageButton")) and d.Image ~= "" and d.ImageTransparency < 0.95)
								-- a ViewportFrame draws its 3D content over its whole rect (the compact roll's model)
								or (d:IsA("ViewportFrame") and d.ImageTransparency < 0.95)
							local seen = drawn and clipped(d, realRect)
							if seen then
								content = K.union(content, seen)
							end
						end
					end
					if not content then
						table.insert(padded, path .. " shows nothing")
					elseif hitbox.w > content.w + 2 * pad + TOL or hitbox.h > content.h + 2 * pad + TOL then
						table.insert(padded, path .. rstr(hitbox) .. " content" .. rstr(content))
					end
				end
				-- disabled buttons look disabled (no hover/press highlight)
				if not b.Active and b.AutoButtonColor then
					table.insert(looks, path .. " Active=false but AutoButtonColor=true")
				end
				-- topmost at its centre (unless clipped away by a scrolling grid)
				local cr = clipped(b, realRect)
				local cx, cy = centre(r)
				if cr and cx >= cr.x and cx <= cr.x + cr.w and cy >= cr.y and cy <= cr.y + cr.h then
					local top = nil
					for _, h in hitsAt(cx, cy) do
						if h:IsA("GuiObject") and swallows(h) then
							if not effectivelyVisible(h) then
								table.insert(invisible, pathOf(h) .. " over " .. path)
							else
								top = h
								break
							end
						end
					end
					if top == nil then
						table.insert(covered, path .. " not hit at its centre")
					elseif top ~= b and not b:IsAncestorOf(top) and not K.underOverlay(b, top, state.Open) then
						table.insert(covered, path .. " under " .. pathOf(top))
					end
				elseif r.w > 0 and r.h > 0 then
					if table.find(hitsAt(cx, cy), b) then
						table.insert(clippedHit, path .. " clickable outside its clip area")
					end
				end
			elseif r.w > 0 and r.h > 0 then
				local cx, cy = centre(r)
				if table.find(hitsAt(cx, cy), b) then
					table.insert(hiddenHit, path)
				end
			end
		end
		checkList(res, "hitbox_inside_parent_" .. state.Name, spill)
		checkList(res, "hitbox_padding_" .. state.Name, padded)
		checkList(res, "hidden_buttons_not_clickable_" .. state.Name, hiddenHit)
		checkList(res, "clipped_buttons_not_clickable_" .. state.Name, clippedHit)
		checkList(res, "button_topmost_at_centre_" .. state.Name, covered)
		checkList(res, "no_invisible_click_swallower_" .. state.Name, invisible)
		checkList(res, "disabled_buttons_look_disabled_" .. state.Name, looks)

		-- No transparent, unintended Active element anywhere on screen (a click sink with nothing drawn)
		local sinks = {}
		for _, guiName in declaredGuis() do
			local gui = playerGui:FindFirstChild(guiName)
			if gui and gui.Enabled then
				for _, d in gui:GetDescendants() do
					if d:IsA("GuiObject") and not d:IsA("GuiButton") and d.Active and effectivelyVisible(d) then
						local drawn = d.BackgroundTransparency < 0.95
							or ((d:IsA("TextLabel") or d:IsA("TextBox")) and d.Text ~= "" and d.TextTransparency < 0.95)
							or (d:IsA("ImageLabel") and d.Image ~= "" and d.ImageTransparency < 0.95)
						if not drawn and not d:IsA("ScrollingFrame") and not UiSpec.Hitbox.PanelBodies[pathOf(d)] then
							table.insert(sinks, pathOf(d))
						end
					end
				end
			end
		end
		checkList(res, "no_transparent_click_sink_" .. state.Name, sinks)
		restore()
	end
end

function S.ui_buttons(res)
	waitGuis()
	local toggle = findPath(UiSpec.Hud.Auto)
	if toggle then
		check(
			res,
			"autorace_label_matches_server",
			allText(toggle),
			UiSpec.Hud.AutoLabel,
			allText(toggle) == UiSpec.Hud.AutoLabel
		)
		local tint = K.autoTintSettled(toggle)
		check(res, "auto_pill_tint_matches_server", tint or "right", "right", tint == nil)
	else
		check(res, "autorace_label_matches_server", "missing", "present", false)
	end
	local oldRace = findPath(UiSpec.Band.Race)
	check(
		res,
		"old_race_button_hidden",
		oldRace and tostring(effectivelyVisible(oldRace)) or "missing",
		"false (the instance stays, as the layout anchor)",
		oldRace ~= nil and not effectivelyVisible(oldRace)
	)
	for index, path in UiSpec.Hud.NavButtons do
		local item = { path, UiSpec.Hud.NavLabels[index] }
		local b = findPath(item[1])
		local text = b and allText(b) or "missing"
		check(res, "label_" .. item[1], text, item[2], text == item[2])
	end
	-- Design doc 4.40 "Icon style" (Tab tilt): no tile frame. Every column button and the Auto / Upgrade pair is a
	-- transparent ImageButton (BackgroundTransparency 1, Image "") whose ImageLabel "Icon" shows its HudIcons entry
	local HudIcons = require(script.Parent.Parent:WaitForChild("RollToast"):WaitForChild("Ui"):WaitForChild("HudIcons"))
	local wrongArt = {}
	for _, path in UiSpec.Hud.IconButtons do
		local t = findPath(path)
		local name = string.match(path, "[^/]+$")
		local art = HudIcons[name] and HudIcons[name].Image or ""
		local icon = t and t:FindFirstChild("Icon")
		if not t then
			table.insert(wrongArt, path .. " missing")
		elseif not t:IsA("ImageButton") then
			table.insert(wrongArt, ("%s is a %s, not an ImageButton"):format(path, t.ClassName))
		elseif t.BackgroundTransparency ~= 1 or t.Image ~= "" then
			table.insert(
				wrongArt,
				('%s BackgroundTransparency %g Image %q, want 1 and ""'):format(path, t.BackgroundTransparency, t.Image)
			)
		elseif art == "" then
			table.insert(wrongArt, ("HudIcons.%s.Image is empty"):format(name))
		elseif not (icon and icon:IsA("ImageLabel")) then
			table.insert(wrongArt, path .. " has no ImageLabel Icon")
		elseif icon.Image ~= art then
			table.insert(wrongArt, ("%s/Icon Image %s, want HudIcons.%s %s"):format(path, icon.Image, name, art))
		end
	end
	checkList(res, "hud_icon_buttons_transparent", wrongArt)
	-- Design doc 4.40 (owner 2026-11-10): on keyboard each column button shows its keybind letter in a TextLabel Key, in
	-- the tile's top-right quarter, clear of the tile's label text
	if UserInputService.KeyboardEnabled then
		local keyLetters = { "X", "B", "R", "Q", "P", "G" } -- G: Summon tile (1ff09dd, design doc 4.45)
		local badKeys = {}
		for index, path in UiSpec.Hud.NavButtons do
			local tile = findPath(path)
			local key = tile and tile:FindFirstChild("Key", true)
			if not key or not key:IsA("TextLabel") then
				table.insert(badKeys, path .. " has no Key TextLabel")
			elseif not effectivelyVisible(key) or key.Text ~= keyLetters[index] then
				table.insert(
					badKeys,
					("%s Key %q visible %s, want %q"):format(
						path,
						key.Text,
						tostring(effectivelyVisible(key)),
						keyLetters[index]
					)
				)
			else
				local tr, kr = realRect(tile), realRect(key)
				local quarter = R(tr.x + tr.w / 2, tr.y, tr.w / 2, tr.h / 2)
				if not contains(quarter, kr) then
					table.insert(
						badKeys,
						("%s Key %s outside top-right quarter %s"):format(path, rstr(kr), rstr(quarter))
					)
				end
				for _, o in tile:GetDescendants() do
					if
						o ~= key
						and o.Name ~= "Badge"
						and o.Name ~= "PointsBadge"
						and (o:IsA("TextLabel") or o:IsA("TextButton"))
						and effectivelyVisible(o)
					then
						local lr = textRect(o, realRect(o), K.textScale(o, {}))
						if lr and intersects(lr, kr) then
							table.insert(
								badKeys,
								("%s Key %s overlaps label %s text %s"):format(path, rstr(kr), o.Name, rstr(lr))
							)
						end
					end
				end
			end
		end
		checkList(res, "hud_tile_keys", badKeys)
	end
	-- Design doc 4.40 "Market pill and Bosses button": TopRight holds exactly the Daily and Market pills and the
	-- Settings button, in that LayoutOrder (left to right)
	local topRight = findPath(UiSpec.Hud.TopRight)
	local topItems = {}
	for _, c in topRight and topRight:GetChildren() or {} do
		if c:IsA("GuiObject") then
			table.insert(topItems, c)
		end
	end
	table.sort(topItems, function(a, b)
		return a.LayoutOrder < b.LayoutOrder
	end)
	local topNames = {}
	for _, c in topItems do
		table.insert(topNames, c.Name)
	end
	local wantTop = table.concat(UiSpec.Hud.TopRightButtons, ", ")
	local gotTop = topRight and table.concat(topNames, ", ") or "missing"
	check(res, "top_right_only_daily_market_settings", gotTop, wantTop, gotTop == wantTop)
	-- The Market pill is built as the Daily pill: same class, size, colour, icon size, caption font and size; its icon
	-- HudIcons.Market, its caption "Market", no key letter shown (as Daily; the M key still opens it)
	local daily, market = findPath(UiSpec.Hud.Daily), findPath(UiSpec.Hud.Market)
	local pillWrong = {}
	if not (daily and market) then
		table.insert(pillWrong, (daily and "" or "Daily missing ") .. (market and "" or "Market missing"))
	else
		local function same(what, a, b)
			if a ~= b then
				table.insert(pillWrong, ("%s: Market %s, Daily %s"):format(what, tostring(b), tostring(a)))
			end
		end
		same("class", daily.ClassName, market.ClassName)
		same("Size", daily.Size, market.Size)
		same("BackgroundColor3", daily.BackgroundColor3, market.BackgroundColor3)
		same("BackgroundTransparency", daily.BackgroundTransparency, market.BackgroundTransparency)
		local di, mi = daily:FindFirstChild("Icon"), market:FindFirstChild("Icon")
		local dc, mc = daily:FindFirstChild("Caption"), market:FindFirstChild("Caption")
		if not (di and mi and dc and mc) then
			table.insert(pillWrong, "Icon / Caption missing on Daily or Market")
		else
			same("Icon Size", di.Size, mi.Size)
			same("Icon Position", di.Position, mi.Position)
			same("Caption Font", dc.Font, mc.Font)
			same("Caption TextSize", dc.TextSize, mc.TextSize)
			same("Caption TextColor3", dc.TextColor3, mc.TextColor3)
			if mi.Image ~= HudIcons.Market.Image then
				table.insert(
					pillWrong,
					("Icon Image %s, want HudIcons.Market %s"):format(mi.Image, HudIcons.Market.Image)
				)
			end
			if mc.Text ~= "Market" then
				table.insert(pillWrong, ("Caption %q, want %q"):format(mc.Text, "Market"))
			end
		end
		local key = market:FindFirstChild("Key", true)
		if key and effectivelyVisible(key) then
			table.insert(pillWrong, "Market shows a key letter (Daily shows none)")
		end
	end
	checkList(res, "market_pill_like_daily", pillWrong)
	local close = findPath("RacerIndex/Panel/Face/Header/Face/Close/Face")
	check(
		res,
		"index_close_inside_index_panel",
		close ~= nil and close:IsA("GuiButton"),
		true,
		close ~= nil and close:IsA("GuiButton")
	)

	-- Equip buttons: hidden on undiscovered tiles, "EQUIP"+enabled on owned tiles (Team slots 2, 3 too: the server swaps, design doc 4.2), "IN TEAM"+disabled on slot 1
	local team = K.teamIds()
	local wrong = {}
	for _, spec in CharacterCatalog.All() do
		local b = findPath("RacerIndex/Panel/Face/GridHost/Gallery/" .. spec.Id .. "/Equip")
		local label = b and b:FindFirstChild("Label")
		if not b then
			table.insert(wrong, spec.Id .. ": no Equip button")
		elseif not owned(spec.Id) then
			if b.Visible then
				table.insert(wrong, spec.Id .. ": undiscovered but Equip visible")
			end
		elseif team[1] == spec.Id then
			if not (b.Visible and label and label.Text == "IN TEAM" and b.Active == false) then
				table.insert(
					wrong,
					("%s: Team member shows %q Visible=%s Active=%s"):format(
						spec.Id,
						label and label.Text or "nil",
						tostring(b.Visible),
						tostring(b.Active)
					)
				)
			end
		elseif not (b.Visible and label and label.Text == "EQUIP" and b.Active == true) then
			table.insert(
				wrong,
				("%s: owned shows %q Visible=%s Active=%s"):format(
					spec.Id,
					label and label.Text or "nil",
					tostring(b.Visible),
					tostring(b.Active)
				)
			)
		end
	end
	checkList(res, "equip_buttons_match_server", wrong)

	-- "+" buttons: enabled only with free points, never for a disabled stat (Workshop)
	local points = attr("StatPoints") or 0
	local plusWrong = {}
	for _, stat in GachaConfig.STATS do
		local b = findPath("RacerStats/Panel/Face/StatsHost/Rows/" .. stat .. "/Plus")
		local want = points > 0 and not UiSpec.Guis.RacerStats.DisabledStats[stat]
		if not b then
			table.insert(plusWrong, stat .. ": no + button")
		elseif b.Active ~= want then
			table.insert(
				plusWrong,
				("%s: Active=%s want %s (StatPoints=%d)"):format(stat, tostring(b.Active), tostring(want), points)
			)
		end
	end
	checkList(res, "plus_buttons_match_server", plusWrong)
	-- retired: workshop_plus_matches_free_points (the Workshop stat point is retired, design doc 4.19, owner
	-- 2026-11-03); plus_buttons_match_server covers every GachaConfig.STATS row, Stamina included.
end

function S.ui_hud(res)
	waitGuis()
	local stats = player:WaitForChild("leaderstats", 10)
	local money = stats and stats:FindFirstChild("Money")
	local moneyValue = findPath(UiSpec.Hud.MoneyValue)
	check(res, "leaderstats_present", money ~= nil, true, money ~= nil)
	-- No Speed stat and no Speed read-out (design doc 4.13, owner 2026-11-01)
	local speedStat = stats and stats:FindFirstChild("Speed")
	check(res, "leaderstats_no_speed", speedStat ~= nil, false, speedStat == nil)
	local speedHud = findPath("RacerHud/Speed")
	check(res, "hud_no_speed_readout", speedHud and pathOf(speedHud) or "absent", "absent", speedHud == nil)
	check(res, "hud_labels_present", moneyValue ~= nil, true, moneyValue ~= nil)
	-- Owner 2026-11-10 (design doc 4.40): no run bank, so no UNBANKED line and no Unbanked attribute; no box or border
	-- behind Money or Gems; the Gems row sits directly under the Money number.
	local retired = {}
	for _, p in UiSpec.Hud.RetiredMoneyParts do
		if findPath(p) then
			table.insert(retired, p)
		end
	end
	local hudRoot = findPath("RacerHud")
	for _, l in hudRoot and hudRoot:GetDescendants() or {} do
		if l:IsA("TextLabel") and string.find(string.upper(l.Text), UiSpec.Hud.RetiredMoneyText, 1, true) then
			table.insert(retired, pathOf(l) .. " " .. l.Text)
		end
	end
	checkList(res, "unbanked_label_absent", retired)
	check(res, "unbanked_attribute_absent", tostring(attr("Unbanked")), "nil", attr("Unbanked") == nil)
	local gemsRow, gemsValue = findPath(UiSpec.Hud.Gems), findPath(UiSpec.Hud.GemsValue)
	check(
		res,
		"gems_value_present",
		gemsValue and gemsValue.ClassName or "missing",
		"TextLabel",
		gemsRow ~= nil and gemsValue ~= nil and gemsValue:IsA("TextLabel")
	)
	local hudPanel = findPath(UiSpec.Hud.Money)
	if hudPanel and moneyValue and gemsRow then
		-- Measured at rest: a payout Pops MoneyValue (UiMotion MotionScale, +12% for ~0.18 s, HUD_LAYOUT_SPEC section
		-- 10), the spec'd motion, not its layout. Waits (at most Waits.MotionRest s) until no MotionScale is off 1.
		local restBy = os.clock() + UiSpec.Waits.MotionRest
		repeat
			renderFrame()
			local m = moneyValue:FindFirstChild("MotionScale")
		until not (m and m:IsA("UIScale") and math.abs(m.Scale - 1) > 1e-3) or os.clock() > restBy
		local mv, gv = realRect(moneyValue), realRect(gemsRow)
		check(
			res,
			"gems_under_money",
			("gems y %d, x %d"):format(gv.y, gv.x),
			("y in [%d, %d], x %d +- %d"):format(
				mv.y + mv.h,
				mv.y + mv.h + UiSpec.Hud.GemsUnderGap,
				mv.x,
				UiSpec.Hud.GemsLeftTolerance
			),
			gv.y >= mv.y + mv.h - TOL
				and gv.y <= mv.y + mv.h + UiSpec.Hud.GemsUnderGap + TOL
				and math.abs(gv.x - mv.x) <= UiSpec.Hud.GemsLeftTolerance
		)
		local pr = realRect(hudPanel)
		local outside = {}
		for _, l in hudPanel:GetDescendants() do
			-- owner 2026-11-10: the transient "+$" float (UiSpec.TransientLabels) is exempt
			if
				l:IsA("TextLabel")
				and l.Visible
				and not UiSpec.TransientLabels[l.Name]
				and not contains(pr, realRect(l))
			then
				table.insert(outside, pathOf(l) .. rstr(realRect(l)) .. " outside " .. rstr(pr))
			end
		end
		checkList(res, "hud_labels_inside_panel", outside)
		-- No box (design doc 4.40; 4.46 "HUD look", owner 2026-11-24, both worlds: no option A lacquer plate):
		-- Money, Gems and everything in them draw no background and no border stroke (text outlines stay).
		local boxed, clickable = {}, {}
		for _, o in { hudPanel, table.unpack(hudPanel:GetDescendants()) } do
			if o:IsA("GuiObject") and o.BackgroundTransparency < 0.999 then
				table.insert(boxed, pathOf(o) .. " BackgroundTransparency " .. o.BackgroundTransparency)
			elseif o:IsA("UIStroke") and o.ApplyStrokeMode == Enum.ApplyStrokeMode.Border and o.Enabled then
				table.insert(boxed, pathOf(o) .. " border stroke")
			end
			if o:IsA("GuiButton") or (o:IsA("GuiObject") and o.Active) then
				table.insert(clickable, pathOf(o))
			end
		end
		checkList(res, "money_gems_no_box", boxed)
		checkList(res, "money_gems_non_interactive", clickable)
	end
	if not (money and moneyValue) then
		return
	end
	task.wait(UiSpec.Waits.HudSettle)
	-- The shown text is exactly HudFormat of a server value from the last HudLag s (the count-up may trail the
	-- server by about one 0.5 s step, docs/HUD_LAYOUT_SPEC.md section 9; never above it, never hand-formatted).
	-- Re-sampled every frame for up to HudFollow s. `read` gives the server value, `fmt` its text, `prefix` /
	-- `suffix` the fixed parts around it. Returns ok, shown text, wanted text.
	local function followsServer(label, read, fmt, prefix, suffix)
		local hist, want = {}, "?"
		local deadline = os.clock() + UiSpec.Waits.HudFollow
		repeat
			renderFrame()
			local now, v = os.clock(), read()
			if type(v) ~= "number" then
				return false, label.Text, "server value missing"
			end
			table.insert(hist, { t = now, v = v })
			local lo, hi = v, v
			for _, h in hist do
				if now - h.t <= UiSpec.Waits.HudLag then
					lo, hi = math.min(lo, h.v), math.max(hi, h.v)
				end
			end
			want = prefix .. fmt(v) .. suffix
			local text = label.Text
			for k = 0, 100 do
				if text == prefix .. fmt(lo + (hi - lo) * k / 100) .. suffix then
					return true, text, want
				end
			end
		until os.clock() > deadline
		return false, label.Text, want
	end
	if gemsValue then
		local ok, shownText, want = followsServer(gemsValue, function()
			return attr("Gems") or 0
		end, HudFormat.Short, "", "")
		check(res, "hud_gems_matches_server", shownText, want, ok)
	end
	local okMoney, moneyText, wantMoney = followsServer(moneyValue, function()
		return money.Value
	end, HudFormat.MoneyText, "", "")
	check(res, "hud_money_matches_server", moneyText, wantMoney, okMoney)
	-- Checkpoint payout notice (design doc 4.40): a RunEvent CashOut floats "Cashed out +$X" (the server's amount) by
	-- Money. Skipped with ReduceEffects (UiMotion.Float shows nothing then).
	if attr("ReduceEffects") ~= true then
		local notice = UiSpec.Hud.CashOutNotice
		local want = notice.Prefix .. HudFormat.MoneyText(notice.Amount)
		local ok, err = UiScenarios.RequestSetup("cash_out_notice")
		local seen = nil
		local deadline = os.clock() + notice.Wait
		while ok and not seen and os.clock() < deadline do
			renderFrame()
			for _, l in hudPanel and hudPanel:GetChildren() or {} do
				if l.Name == "MotionFloat" and l:IsA("TextLabel") and l.Text == want then
					seen = l
				end
			end
		end
		check(res, "cash_out_notice_by_money", seen and seen.Text or tostring(err or "none"), want, seen ~= nil)
	end
	local noGradient = {}
	for _, p in UiSpec.Hud.GradientLabels do
		local l = findPath(p)
		if not (l and l:FindFirstChildOfClass("UIGradient")) then
			table.insert(noGradient, p .. (l and "" or " (missing)"))
		end
	end
	checkList(res, "hud_counters_have_text_gradient", noGradient)
	-- Design doc 4.46 "HUD look" (owner 2026-11-24, both worlds): the 4.40 read-outs. Both numbers are in the
	-- game font with no kit role, and the Gems gradient is blue.
	local wrongLook = {}
	for _, p in UiSpec.Hud.GradientLabels do
		local l = findPath(p)
		if not l then
			table.insert(wrongLook, p .. " missing")
		elseif l.Font ~= UiSpec.Hud.ReadoutFont then
			table.insert(wrongLook, ("%s Font %s, want %s"):format(p, l.Font.Name, UiSpec.Hud.ReadoutFont.Name))
		elseif l:GetAttribute("AnimeRole") == "Dojo" then
			table.insert(wrongLook, p .. " has the kit font role (AnimeRole Dojo)")
		end
	end
	local gemsGradient = gemsValue and gemsValue:FindFirstChildOfClass("UIGradient")
	local keys = gemsGradient and gemsGradient.Color.Keypoints
	if
		not (
			keys
			and sameColour(keys[1].Value, UiSpec.Hud.GemsGradient[1])
			and sameColour(keys[#keys].Value, UiSpec.Hud.GemsGradient[2])
		)
	then
		table.insert(
			wrongLook,
			("%s gradient %s to %s, want blue %s to %s"):format(
				UiSpec.Hud.GemsValue,
				tostring(keys and keys[1].Value),
				tostring(keys and keys[#keys].Value),
				tostring(UiSpec.Hud.GemsGradient[1]),
				tostring(UiSpec.Hud.GemsGradient[2])
			)
		)
	end
	checkList(res, "hud_readouts_old_look", wrongLook)
	local toggle = findPath(UiSpec.Hud.Auto)
	check(
		res,
		"autorace_label_follows_server",
		toggle and allText(toggle),
		UiSpec.Hud.AutoLabel,
		toggle ~= nil and allText(toggle) == UiSpec.Hud.AutoLabel
	)
end

-- retired: ui_speed_dial, the speedometer (design doc 4.13, owner 2026-11-01)

-- Smooth motion (docs/WORLD_REDESIGN_SPEC.md section 2, owner 2026-10-28; contract in Server/ServerTest/RunnerTests
-- header): the server's rig is anchored and authoritative, and this client renders the visible runner (tag
-- VisibleRunner, Owner = this player's UserId) by interpolating along the path. While auto racing, every frame's step
-- must be about the runner's speed x dt: the IVS stutter (3.7, 0, 3.7, 0 studs per frame, a server pose replicated
-- every other frame) fails. The speed is the runner's own mean over the window (the cruise is exact).
-- K.stepsOff: how many frames of a window are off speed x dt (also ui_run_visual).
function K.stepsOff(steps, dts, speed, cfg)
	local bad = 0
	for i, step in steps do
		local want = speed * dts[i]
		if math.abs(step - want) > math.max(cfg.MinStepError, cfg.StepTolerance * want) then
			bad += 1
		end
	end
	return bad
end

function S.ui_runner_smooth(res)
	local cfg = UiSpec.RunnerSmooth
	if attr("AutoRacing") ~= true then
		stateMissing(res, "runner_no_stutter", "auto_racing")
		return
	end
	if not renderFrame() then
		stateMissing(res, "runner_no_stutter", "rendering", "the client renders no frames")
		return
	end
	local runner
	local deadline = os.clock() + cfg.Wait
	repeat
		for _, m in CollectionService:GetTagged(cfg.Tag) do
			if
				m:IsA("Model")
				and m:IsDescendantOf(Workspace)
				and m:GetAttribute("Owner") == player.UserId
				and m.PrimaryPart
			then
				runner = m
			end
		end
		if not runner then
			task.wait(0.1)
		end
	until runner or os.clock() > deadline
	check(res, "visible_runner_found", runner ~= nil, true, runner ~= nil)
	if not runner then
		return
	end
	-- Sampled on Heartbeat, after this frame's render step placed the runner: one step and one dt per frame. A step
	-- longer than TeleportStep is a restart / loop back to the start, which the contract snaps.
	local steps, dts = {}, {}
	local last = runner.PrimaryPart.Position
	local t0 = os.clock()
	repeat
		local dt = RunService.Heartbeat:Wait()
		local part = runner.PrimaryPart
		if not part then
			break
		end
		local step = (part.Position - last).Magnitude
		last = part.Position
		if step <= cfg.TeleportStep then
			table.insert(steps, step)
			table.insert(dts, dt)
		end
	until os.clock() - t0 >= cfg.SampleSeconds
	local path, time = 0, 0
	for i, step in steps do
		path += step
		time += dts[i]
	end
	local speed = time > 0 and path / time or 0
	check(
		res,
		"runner_moves",
		speed,
		("> %s studs/s over >= %d frames"):format(cfg.MinSpeed, cfg.MinFrames),
		speed > cfg.MinSpeed and #steps >= cfg.MinFrames
	)
	local bad = K.stepsOff(steps, dts, speed, cfg)
	local share = #steps > 0 and bad / #steps or 1
	check(
		res,
		"runner_no_stutter",
		("%d of %d frames off speed x dt"):format(bad, #steps),
		("<= %d%% of frames"):format(cfg.MaxBadShare * 100),
		#steps >= cfg.MinFrames and share <= cfg.MaxBadShare
	)
end

-- One theme (docs/HUD_LAYOUT_SPEC.md section 8, owner 2026-10-27): every TextLabel / TextButton in the game's
-- ScreenGuis (UiSpec.Guis: never Roblox's or the UiTest's own), shown or not, is FredokaOne; every multiplier token in
-- UiSpec.Theme.MultiLabels is HudFormat.Multi style ("x1.5": at most 2 decimals, no trailing zero) and no label
-- writes the old "25x".
-- No player-facing "car" wording (docs/WORLD_REDESIGN_SPEC.md section 2, owner 2026-10-29: "Characters",
-- never "Cars"): no text of any declared GUI contains the word car or cars, in any case. Instance names are not text.
function S.ui_no_car_wording(res)
	waitGuis()
	local bad = {}
	for _, name in declaredGuis() do
		local gui = playerGui:FindFirstChild(name)
		for _, o in gui and gui:GetDescendants() or {} do
			if
				(o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox"))
				and string.find(string.lower(o.Text), "%f[%a]cars?%f[%A]")
			then
				table.insert(bad, ("%s %q"):format(pathOf(o), o.Text))
			end
		end
	end
	checkList(res, "no_car_wording", bad)
end

-- Camera (docs/WORLD_REDESIGN_SPEC.md section 2, owner 2026-10-29): while racing the camera follows
-- the visible runner (tag VisibleRunner, Owner = this player): every frame of the window its focus is within
-- UiSpec.RunnerSmooth.CameraMaxOffset studs of the runner.
function S.ui_camera_follows_runner(res)
	local cfg = UiSpec.RunnerSmooth
	if attr("AutoRacing") ~= true then
		stateMissing(res, "camera_follows_runner", "auto_racing")
		return
	end
	local runner
	local deadline = os.clock() + cfg.Wait
	repeat
		for _, m in CollectionService:GetTagged(cfg.Tag) do
			if
				m:IsA("Model")
				and m:IsDescendantOf(Workspace)
				and m:GetAttribute("Owner") == player.UserId
				and m.PrimaryPart
			then
				runner = m
			end
		end
		if not runner then
			task.wait(0.1)
		end
	until runner or os.clock() > deadline
	check(res, "visible_runner_found", runner ~= nil, true, runner ~= nil)
	if not runner then
		return
	end
	local worst, n = 0, 0
	local t0 = os.clock()
	repeat
		RunService.Heartbeat:Wait()
		local camera, part = Workspace.CurrentCamera, runner.PrimaryPart
		if not (camera and part) then
			break
		end
		worst = math.max(worst, (camera.Focus.Position - part.Position).Magnitude)
		n += 1
	until os.clock() - t0 >= cfg.CameraSeconds
	check(
		res,
		"camera_follows_runner",
		worst,
		("<= %d studs over >= %d frames"):format(cfg.CameraMaxOffset, cfg.MinFrames),
		n >= cfg.MinFrames and worst <= cfg.CameraMaxOffset
	)
end

function S.ui_theme(res)
	waitGuis()
	local cfg = UiSpec.Theme
	local wrongFont, seenFont = {}, {}
	local function judgeFonts()
		frames(2)
		for _, name in declaredGuis() do
			local gui = playerGui:FindFirstChild(name)
			for _, o in gui and gui:GetDescendants() or {} do
				if
					(o:IsA("TextLabel") or o:IsA("TextButton"))
					and o.Text ~= ""
					and o.TextTransparency < 1
					and effectivelyVisible(o)
					and not FX.themeFont(o.FontFace.Family, name)
					and not seenFont[o]
				then
					seenFont[o] = true
					table.insert(
						wrongFont,
						pathOf(o) .. " " .. (string.match(o.FontFace.Family, "([^/]+)%.json$") or o.FontFace.Family)
					)
				end
			end
		end
	end
	local restoreFonts = setPanels({})
	judgeFonts()
	for _, panelPath in allPanels() do
		setPanels({ panelPath })
		judgeFonts()
	end
	restoreFonts()
	checkList(res, "theme_fonts_fredoka", wrongFont)
	local badMulti, found = {}, 0
	for _, spec in cfg.MultiLabels do
		local gui = playerGui:FindFirstChild(spec.Gui)
		local root = gui and (spec.Under and findPath(spec.Gui .. "/" .. spec.Under) or gui)
		for _, o in root and root:GetDescendants() or {} do
			if o.Name == spec.Name and o:IsA("TextLabel") and o.Text ~= "" then
				if string.find(o.Text, "%dx%f[%W]") then
					table.insert(badMulti, ("%s %q: number before x"):format(pathOf(o), o.Text))
				end
				for token in string.gmatch(o.Text, "x([%d%.]+)") do
					found += 1
					if not (string.match(token, "^%d+$") or string.match(token, "^%d+%.%d?[1-9]$")) then
						table.insert(badMulti, ("%s %q: x%s is not HudFormat.Multi"):format(pathOf(o), o.Text, token))
					end
				end
			end
		end
	end
	check(res, "theme_multi_labels_found", found, ">= 1", found >= 1)
	checkList(res, "theme_multi_format", badMulti)
end

-- The open Index is the character gallery (docs/HUD_LAYOUT_SPEC.md sections 1 and 3, UiSpec.IndexTabs): its GridHost is
-- shown and no consumables view or tab is (consumables live in the Backpack's Misc tab).
local function indexViewChecks(res, prefix)
	local cfg = UiSpec.IndexTabs
	local grid = findPath(cfg.GridHost)
	check(
		res,
		prefix .. "index_gallery_shown",
		grid and effectivelyVisible(grid),
		true,
		grid ~= nil and effectivelyVisible(grid)
	)
	local shown = {}
	for _, p in { cfg.ConsumablesTab, cfg.ConsumablesHost } do
		local o = findPath(p)
		if o and o:IsA("GuiObject") and effectivelyVisible(o) then
			table.insert(shown, p)
		end
	end
	checkList(res, prefix .. "index_no_consumables_view", shown)
end

function S.ui_index(res)
	waitGuis()
	local gui = playerGui:FindFirstChild("RacerIndex")
	local panel = findPath("RacerIndex/Panel")
	local open = findPath(UiSpec.Hud.NavButtons[1])
	check(
		res,
		"index_button_present",
		open ~= nil and open:IsA("GuiButton"),
		true,
		open ~= nil and open:IsA("GuiButton")
	)
	check(res, "index_panel_hidden_at_rest", panel and panel.Visible, false, panel ~= nil and panel.Visible == false)
	if not (gui and panel) then
		return
	end
	local restore = setPanels({ "RacerIndex/Panel" })
	local all = CharacterCatalog.All()
	local tiles, missing = {}, {}
	for _, spec in all do
		local tile = findPath("RacerIndex/Panel/Face/GridHost/Gallery/" .. spec.Id)
		if tile then
			table.insert(tiles, { spec = spec, tile = tile })
		else
			table.insert(missing, spec.Id)
		end
	end
	checkList(res, "one_tile_per_catalog_car", missing)
	local grid = findPath("RacerIndex/Panel/Face/GridHost/Gallery")
	local extra = {}
	if grid then
		for _, c in grid:GetChildren() do
			if c:IsA("GuiObject") and not CharacterCatalog.Get(c.Name) then
				table.insert(extra, c.Name)
			end
		end
	end
	checkList(res, "no_extra_tiles", extra)

	-- Visual order = catalog Order (reading order: rows top to bottom, left to right)
	local byPos = table.clone(tiles)
	table.sort(byPos, function(a, b)
		local ra, rb = realRect(a.tile), realRect(b.tile)
		if math.abs(ra.y - rb.y) > TOL then
			return ra.y < rb.y
		end
		return ra.x < rb.x
	end)
	local seen, want = {}, {}
	for i, t in byPos do
		seen[i] = t.spec.Id
	end
	for i, spec in all do
		want[i] = spec.Id
	end
	check(
		res,
		"tiles_in_catalog_order",
		table.concat(seen, ","),
		table.concat(want, ","),
		table.concat(seen, ",") == table.concat(want, ",")
	)

	local team = K.teamIds()
	local wrong = {}
	local anyFound, anyHidden, equippedTile = false, false, nil
	for _, t in tiles do
		local id, spec, tile = t.spec.Id, t.spec, t.tile
		local name, art, locked, equip =
			tile:FindFirstChild("CharacterName"),
			tile:FindFirstChild("Art"),
			tile:FindFirstChild("Locked"),
			tile:FindFirstChild("Equip")
		if owned(id) then
			anyFound = true
			if not (name and name.Text == spec.Name) then
				table.insert(wrong, id .. ": discovered but name is " .. tostring(name and name.Text))
			end
			if not (equip and effectivelyVisible(equip)) then
				table.insert(wrong, id .. ": discovered but no visible Equip")
			end
			if team[1] == id then
				equippedTile = t
			end
		else
			anyHidden = true
			if not (name and name.Text == "???") then
				table.insert(wrong, id .. ": undiscovered but name is " .. tostring(name and name.Text))
			end
			-- Owner 2026-10-20 (docs/CAR_EXPANSION_SPEC.md "Car icons"): the silhouette is the character's own model in a
			-- ViewportFrame (was the atlas ImageLabel), still black; with a portrait, that ImageLabel in black
			local wantClass = K.portraitImage(id) and "ImageLabel" or "ViewportFrame"
			if not (art and art:IsA(wantClass) and art.ImageColor3 == Color3.new(0, 0, 0)) then
				table.insert(wrong, id .. ": undiscovered art is not a silhouette")
			end
			if not (locked and locked:IsA("TextLabel") and locked.Text == "?" and effectivelyVisible(locked)) then
				table.insert(wrong, id .. ": undiscovered but lock marker is missing")
			end
			if equip and equip.Visible then
				table.insert(wrong, id .. ": undiscovered but Equip visible")
			end
		end
	end
	checkList(res, "tiles_match_gachadata", wrong)
	if not anyFound then
		stateMissing(res, "has_discovered_tile", "index_states", "no catalog character in GachaData")
	end
	if not anyHidden then
		stateMissing(res, "has_undiscovered_tile", "index_states", "every catalog character owned")
	end
	if equippedTile then
		local e = equippedTile.tile:FindFirstChild("Equip")
		local label = e and e:FindFirstChild("Label")
		local ok = e ~= nil
			and label ~= nil
			and label.Text == "IN TEAM"
			and e.Active == false
			and e.AutoButtonColor == false
		check(
			res,
			"equipped_tile_shows_equipped_and_is_disabled",
			label
				and ("%s Active=%s AutoButtonColor=%s"):format(
					label.Text,
					tostring(e.Active),
					tostring(e.AutoButtonColor)
				),
			"IN TEAM Active=false AutoButtonColor=false",
			ok
		)
	else
		stateMissing(
			res,
			"equipped_tile_shows_equipped_and_is_disabled",
			"index_states",
			"Team slot 1 is " .. tostring(team[1])
		)
	end
	-- Design doc 4.2 (the single equip puts a character on slot 1, the server swaps) and 4.22 (green = on the Team):
	-- Team slots 2 and 3 keep an active EQUIP and the green border; no other tile's border is green (docs/BUGS.md
	-- index-equip-on-team-members; the Backpack's check is backpack_characters_equipped_green)
	local laterSlots, borders = 0, {}
	for _, t in tiles do
		local id = t.spec.Id
		local slot = table.find(team, id)
		local stroke = t.tile:FindFirstChild("Stroke")
		local green = stroke ~= nil and stroke:IsA("UIStroke") and UiSpec.Backpack.Green(stroke.Color)
		if owned(id) and slot and slot > 1 then
			laterSlots += 1
			local e = t.tile:FindFirstChild("Equip")
			local label = e and e:FindFirstChild("Label")
			if not (e and effectivelyVisible(e) and e.Active == true and label and label.Text == "EQUIP") then
				table.insert(
					borders,
					("%s (slot %d): Equip %s Active=%s, want EQUIP Active=true"):format(
						id,
						slot,
						tostring(label and label.Text),
						tostring(e and e.Active)
					)
				)
			end
		end
		if owned(id) and (slot ~= nil) ~= green then
			table.insert(
				borders,
				id .. (slot and ": on the Team but border not green" or ": not on the Team, border green")
			)
		end
	end
	if laterSlots > 0 then
		checkList(res, "team_later_slots_equip_and_green", borders)
	else
		stateMissing(
			res,
			"team_later_slots_equip_and_green",
			"index_states",
			"no owned character on Team slot 2 or 3 (Team " .. table.concat(team, ",") .. ")"
		)
	end

	local unique = 0
	for _, spec in all do
		if owned(spec.Id) then
			unique += 1
		end
	end
	local progress = findPath("RacerIndex/Panel/Face/IndexProgress")
	local want2 = ("%d / %d"):format(unique, #all)
	check(
		res,
		"progress_matches_server",
		progress and progress.Text,
		want2,
		progress ~= nil and string.find(progress.Text, want2, 1, true) ~= nil
	)
	indexViewChecks(res, "index_open_")
	restore()
end

function S.ui_stats(res)
	waitGuis()
	local open = findPath(UiSpec.Hud.StatsTab)
	local panel = findPath("RacerStats/Panel")
	check(
		res,
		"stats_button_present",
		open ~= nil and open:IsA("GuiButton"),
		true,
		open ~= nil and open:IsA("GuiButton")
	)
	check(res, "stats_panel_hidden_at_rest", panel and panel.Visible, false, panel ~= nil and panel.Visible == false)
	if not (open and panel) then
		return
	end
	local points = attr("StatPoints") or 0
	local badge = findPath(UiSpec.Hud.PointsBadge)
	-- A kept roll can add a point just now (a World 2 save discovers often): the badge follows on its changed signal
	local by = os.clock() + 1
	while badge and badge.Text ~= tostring(points) and os.clock() < by do
		task.wait(0.05)
		points = attr("StatPoints") or 0
	end
	if points > 0 then
		local ok = badge ~= nil and effectivelyVisible(badge) and badge.Text == tostring(points)
		check(res, "badge_shows_free_points", badge and badge.Text, tostring(points), ok)
	else
		local ok = badge == nil or not effectivelyVisible(badge)
		check(res, "badge_hidden_at_zero", badge and effectivelyVisible(badge), false, ok)
	end

	local restore = setPanels({ "RacerStats/Panel" })
	local misplacedProfile = findPath("RacerStats/Panel/Face/PlayerProfile")
	local misplacedTabs = findPath("RacerStats/Panel/Face/Header/Face/CategoryTabs")
	check(
		res,
		"stats_is_allocation_only",
		misplacedProfile and pathOf(misplacedProfile)
			or misplacedTabs and pathOf(misplacedTabs)
			or "allocation rows only",
		"allocation rows only",
		misplacedProfile == nil and misplacedTabs == nil
	)
	local pts = findPath("RacerStats/Panel/Face/Header/Face/Points")
	check(res, "points_label_matches_server", pts and pts.Text, points, pts ~= nil and hasNumber(pts.Text, points))

	local rows, missing = {}, {}
	for _, stat in GachaConfig.STATS do
		local row = findPath("RacerStats/Panel/Face/StatsHost/Rows/" .. stat)
		if row and row:FindFirstChild("Plus") then
			table.insert(rows, { stat = stat, row = row })
		else
			table.insert(missing, stat)
		end
	end
	checkList(res, "one_row_per_stat", missing)
	local byY = table.clone(rows)
	table.sort(byY, function(a, b)
		return realRect(a.row).y < realRect(b.row).y
	end)
	local seen = {}
	for i, r in byY do
		seen[i] = r.stat
	end
	check(
		res,
		"rows_in_stats_order",
		table.concat(seen, ","),
		table.concat(GachaConfig.STATS, ","),
		table.concat(seen, ",") == table.concat(GachaConfig.STATS, ",")
	)

	local alloc = {}
	for _, stat in GachaConfig.STATS do
		alloc[stat] = attr("Alloc_" .. stat) or 0
	end
	local multis = GachaConfig.Multis(alloc)
	local wrong = {}
	for _, r in rows do
		local disabled = UiSpec.Guis.RacerStats.DisabledStats[r.stat]
		local v = r.row:FindFirstChild("Value")
		if not disabled then
			local okMulti, multi = multiIn(v and v.Text, multis[r.stat])
			if not (v and hasNumber(v.Text, alloc[r.stat]) and okMulti) then
				table.insert(
					wrong,
					("%s: %q should show %d pts and %s"):format(r.stat, v and v.Text or "nil", alloc[r.stat], multi)
				)
			end
		end
		local plus = r.row:FindFirstChild("Plus")
		local want = points > 0 and not disabled
		if plus.Active ~= want then
			table.insert(wrong, ("%s: + Active=%s want %s"):format(r.stat, tostring(plus.Active), tostring(want)))
		end
	end
	checkList(res, "rows_match_server", wrong)
	restore()
end

local function profileValue(rowName)
	local row = findPath(UiSpec.Settings.ProfileHost .. "/" .. rowName)
	local value = row and row:FindFirstChild("Value")
	return value and value:IsA("TextLabel") and value.Text or nil
end

function K.bestOwnedCharacter()
	local best = nil
	-- every world's characters: the Index and saves are shared, so World 2's profile counts World 1 rolls too
	for _, character in CharacterCatalog.Everything() do
		if owned(character.Id) and (best == nil or (character.Chance or 0) > (best.Chance or 0)) then
			best = character
		end
	end
	return best
end

function S.ui_settings_profile(res)
	waitGuis()
	local panel = findPath("RacerSettings/Panel")
	local settingsTab = findPath(UiSpec.Settings.SettingsTab)
	local profileTab = findPath(UiSpec.Settings.ProfileTab)
	local profileHost = findPath(UiSpec.Settings.ProfileHost)
	check(res, "settings_panel_present", panel ~= nil, true, panel ~= nil)
	check(
		res,
		"settings_category_tabs_present",
		settingsTab ~= nil and profileTab ~= nil,
		true,
		settingsTab ~= nil and settingsTab:IsA("GuiButton") and profileTab ~= nil and profileTab:IsA("GuiButton")
	)
	-- 408b545: the tab's own Text is transparent and the AnimeCaption over it shows the same words, so allText read
	-- them twice; judge the one visible label once (as the Daily quest tab test does).
	local function shownText(tab)
		local label = tab and (tab:FindFirstChild("AnimeCaption") or tab)
		return label and label:IsA("GuiObject") and label.Visible and label.Text or nil
	end
	check(
		res,
		"settings_tab_text",
		shownText(settingsTab) or "missing",
		"SETTINGS",
		shownText(settingsTab) == "SETTINGS"
	)
	check(
		res,
		"player_profile_tab_text",
		shownText(profileTab) or "missing",
		"PLAYER PROFILE",
		shownText(profileTab) == "PLAYER PROFILE"
	)
	check(
		res,
		"player_profile_present",
		profileHost ~= nil and profileHost:IsA("ScrollingFrame"),
		true,
		profileHost ~= nil and profileHost:IsA("ScrollingFrame")
	)
	if not (panel and settingsTab and profileTab and profileHost) then
		return
	end

	local restore = setPanels({ "RacerSettings/Panel" })
	local settingsGui = findPath("RacerSettings")
	local category = settingsGui and settingsGui:GetAttribute(UiSpec.Settings.CategoryAttribute)
	check(
		res,
		"settings_category_is_default",
		category,
		UiSpec.Settings.Categories.Settings,
		category == UiSpec.Settings.Categories.Settings
	)
	check(
		res,
		"profile_hidden_in_settings_category",
		effectivelyVisible(profileHost),
		false,
		not effectivelyVisible(profileHost)
	)
	for _, path in
		{
			"RacerSettings/Panel/Face/TrackCameraRow", -- SOUND moved to the AUDIO tab (4.58)
			"RacerSettings/Panel/Face/EffectsRow",
			"RacerSettings/Panel/Face/AutoRow",
		}
	do
		local row = findPath(path)
		check(
			res,
			"settings_control_visible_" .. string.lower(row and row.Name or path),
			row and effectivelyVisible(row),
			true,
			row ~= nil and effectivelyVisible(row)
		)
	end

	local profileMissing = {}
	for _, rowName in UiSpec.Settings.ProfileRows do
		local row = findPath(UiSpec.Settings.ProfileHost .. "/" .. rowName)
		if not (row and row:FindFirstChild("Name") and row:FindFirstChild("Value")) then
			table.insert(profileMissing, rowName)
		end
	end
	checkList(res, "profile_rows_present", profileMissing)

	local data = player:FindFirstChild("GachaData")
	-- The Speed row is the CRUISE row: the server's Cruise attribute in studs/s (no Speed stat, design doc 4.13)
	local cruise = attr("Cruise")
	local allocation = {}
	for _, stat in GachaConfig.STATS do
		allocation[stat] = attr("Alloc_" .. stat) or 0
	end
	local best = K.bestOwnedCharacter()
	local expected = {
		TotalRolls = HudFormat.SpeedText(attr("Rolls") or 0),
		BestRoll = HudFormat.Odds(best and best.Chance),
		CharactersDiscovered = HudFormat.SpeedText(data and #data:GetChildren() or 0),
		Speed = HudFormat.RateText(type(cruise) == "number" and cruise == cruise and cruise or 0),
		Luck = string.format("%s · %d pts", HudFormat.Multi(GachaConfig.Multis(allocation).Luck), allocation.Luck),
		-- the rank title (design doc 4.52, ASCENSION_SPEC 9.5)
		Ascension = require(ReplicatedStorage.Shared.AscensionLook).ProfileText(attr("Ascension")),
	}
	local mismatches = {}
	for rowName, want in expected do
		local got = profileValue(rowName)
		if got ~= want then
			table.insert(mismatches, ("%s=%q want %q"):format(rowName, got or "nil", want))
		end
	end
	local session = profileValue("SessionTime")
	if not (session and (string.match(session, "^%d+m %d%ds$") or string.match(session, "^%d+h %d%dm$"))) then
		table.insert(mismatches, ("SessionTime=%q"):format(session or "nil"))
	end
	checkList(res, "profile_values_match_player", mismatches)
	restore()
end

-- The compact roll card RollToast/Toast (docs/ROLL_ANIMATION_SPEC.md; it replaced the bottom-centre toast): a
-- TextButton with no text of its own, shown while a roll plays and clickable only then (Visible = false at rest:
-- no invisible hitbox), hidden while any panel is open, landed on the roll's truth and placed exactly at its
-- contract rect (top centre, K.compactTop) at every viewport.
function S.ui_toast(res)
	waitGuis()
	local toast = findPath("RollToast/Toast")
	check(res, "toast_present", toast ~= nil, true, toast ~= nil)
	if not toast then
		return
	end
	check(res, "toast_is_text_button", toast.ClassName, "TextButton", toast:IsA("TextButton"))
	local text = toast:IsA("TextButton") and toast.Text or "n/a"
	check(res, "toast_text_empty", text, "", text == "")
	local ap = toast.AnchorPoint
	check(res, "toast_anchor_top_centre", ("%g,%g"):format(ap.X, ap.Y), "0.5,0", ap.X == 0.5 and ap.Y == 0)
	local lim = toast:FindFirstChildWhichIsA("UISizeConstraint")
	local wantLim = ("%g..%g"):format(animNum("COMPACT_MIN"), animNum("COMPACT_MAX"))
	check(
		res,
		"toast_width_clamp",
		lim and ("%g..%g"):format(lim.MinSize.X, lim.MaxSize.X) or "no UISizeConstraint",
		wantLim,
		lim ~= nil and lim.MinSize.X == animNum("COMPACT_MIN") and lim.MaxSize.X == animNum("COMPACT_MAX")
	)
	if attr("AutoRoll") ~= true then
		stateMissing(res, "autoroll_on_for_toast", "auto_roll_on", "AutoRoll is " .. tostring(attr("AutoRoll")))
		return
	end
	K.checkBagRoom(res, "toast")

	-- Owner 2026-10-28 (docs/HUD_LAYOUT_SPEC.md section 6, replaces the 2026-10-20 wording): the compact roll HIDES
	-- while a panel is open, so it never covers a panel or takes its clicks: hidden and not clickable in every sampled
	-- frame, shown again when the panel closes. The roll keeps playing underneath and is not restarted.
	local switchModule = script.Parent.Parent:FindFirstChild(UiSpec.PanelSwitch.Module)
	local Switch = nil
	if switchModule and switchModule:IsA("ModuleScript") then
		local ok, m = pcall(require, switchModule)
		if ok and type(m) == "table" and type(m.Toggle) == "function" then
			Switch = m
		end
	end
	local function setPanel(p, open)
		local o = findPath(p)
		local name = UiSpec.PanelSwitch.Names[p]
		if o and o.Visible ~= open then
			if Switch and name then
				Switch.Toggle(name)
			else
				o.Visible = open
			end
		end
	end
	-- A Sakura page switches under the petal wash, UiTransition.Cover() s after the press (0.15 s, audit 2026-11-20,
	-- 112999f): until then the page is not shown yet, or still shown while closing, so reads wait for the wash.
	local transitionModule = script.Parent.Parent:FindFirstChild("UiTransition")
	local Transition = nil
	if transitionModule and transitionModule:IsA("ModuleScript") then
		local ok, m = pcall(require, transitionModule)
		if ok and type(m) == "table" and type(m.Cover) == "function" and type(m.Playing) == "function" then
			Transition = m
		end
	end
	local function waitWash()
		if Transition and Transition.Playing() then
			task.wait(Transition.Cover())
			RunService.Heartbeat:Wait() -- the switch's own task.delay(Cover) runs first
		end
	end
	local want = table.concat(UiSpec.RollAnim.Phases, ",")
	-- a record ending at Exit, then a replaced RollSerial, proves Idle (docs/BUGS.md toast-idle-cut-by-next-roll)
	local ToastKeptPlaying = require(script.Parent:WaitForChild("ToastKeptPlaying"))
	for _, p in allPanels() do
		local restorePanel = setPanels({})
		K.keepBagRoom(res)
		if waitNewRoll(UiSpec.Waits.RollToast) then
			local ev0 = events.rolls[#events.rolls]
			waitCardPhase(toast, { Spin = true }, animNum("POP") + 0.5)
			local serial0 = toast:GetAttribute("RollSerial")
			local shownBefore = effectivelyVisible(toast)
			setPanel(p, true)
			waitWash()
			local panelObj = findPath(p)
			local opened = panelObj ~= nil and panelObj.Visible
			-- PanelSwitch.Changed -> refreshToast runs as the panel's Visible changes: hidden in the next frame
			RunService.Heartbeat:Wait()
			local shownFrames, clickFrames, samples = 0, 0, 0
			local untilT = os.clock() + animNum("SPIN") + animNum("LAND")
			repeat
				samples += 1
				local shownNow = effectivelyVisible(toast)
				if shownNow then
					shownFrames += 1
				end
				-- GetGuiObjectsAtPosition keeps listing a just-hidden object for ~2 frames (live debugging
				-- 2026-10-28), though a hidden GuiObject takes no input: a hit counts only while it is shown
				-- (any shown frame already fails through shownFrames).
				local cx, cy = centre(realRect(toast))
				if shownNow and table.find(hitsAt(cx, cy), toast) then
					clickFrames += 1
				end
				RunService.Heartbeat:Wait()
			until os.clock() > untilT or toast:GetAttribute("Phase") == "Hold"
			check(
				res,
				"toast_hidden_while_" .. p .. "_open",
				("panel opened=%s, shown before=%s, %d of %d frames shown, %d clickable"):format(
					tostring(opened),
					tostring(shownBefore),
					shownFrames,
					samples,
					clickFrames
				),
				"panel opened=true, shown before=true, no sampled frame shown or clickable",
				opened and shownBefore and shownFrames == 0 and clickFrames == 0
			)
			setPanel(p, false)
			waitWash()
			frames(2)
			local phaseNow = toast:GetAttribute("Phase")
			local back = effectivelyVisible(toast)
			check(
				res,
				"toast_back_after_" .. p .. "_closes",
				("Phase %s, shown=%s"):format(tostring(phaseNow), tostring(back)),
				"roll still playing (not Idle), shown=true",
				phaseNow ~= "Idle" and back
			)
			local rec = recFor(ev0)
			local doneBy = os.clock() + durationFor(rarityOf(ev0.id), ev0.emphasized) + 2
			while rec and not rec.done and os.clock() < doneBy do
				task.wait(0.05)
			end
			-- docs/BUGS.md toast-idle-cut-by-next-roll: the record can end at Exit (the next RollResult stops it, and the
			-- queued play() follows setPhase("Idle") with no yield). Then read the card on: this roll's RollSerial replaced
			-- after its Exit proves Idle was set (UiTest/ToastKeptPlaying).
			local kept, keptGot = false, "no record"
			if rec then
				local phases = {}
				for _, ph in phaseSeq(rec, "Compact") do
					table.insert(phases, ph.phase)
				end
				local exitSerial = rec.exitSerial.Compact
				local laterSerial, laterPhase = toast:GetAttribute("RollSerial"), toast:GetAttribute("Phase")
				if phases[#phases] == "Exit" and exitSerial ~= nil then
					local laterBy = os.clock() + animNum("EXIT") * 2 + 2
					while laterSerial == exitSerial and laterPhase ~= "Idle" and os.clock() < laterBy do
						RunService.Heartbeat:Wait()
						laterSerial, laterPhase = toast:GetAttribute("RollSerial"), toast:GetAttribute("Phase")
					end
				end
				kept, keptGot = ToastKeptPlaying.Judge(phases, UiSpec.RollAnim.Phases, {
					interrupted = rec.interruptedAt ~= nil,
					serial0 = serial0,
					exitSerial = exitSerial,
					laterSerial = laterSerial,
					laterPhase = laterPhase,
				})
			end
			check(
				res,
				"toast_keeps_playing_while_" .. p .. "_toggles",
				keptGot,
				want .. " (or ...,Exit then this roll's RollSerial replaced, which proves Idle)",
				kept
			)
			local hold = rec and rec.hold.Compact
			local serial1 = hold and hold.serial
			check(
				res,
				"toast_not_restarted_by_" .. p,
				("RollSerial %s -> %s, RollId %s"):format(
					tostring(serial0),
					tostring(serial1),
					tostring(hold and hold.rollId)
				),
				("unchanged, RollId %s"):format(tostring(ev0.id)),
				type(serial0) == "number" and serial1 == serial0 and hold.rollId == ev0.id
			)
		else
			stateMissing(res, "toast_hidden_while_" .. p .. "_open", "auto_racing", UiSpec.NoRollWhy(player))
		end
		setPanel(p, true)
		if waitNewRoll(UiSpec.Waits.RollToast) then
			task.wait(UiSpec.Waits.ToastShown)
			frames(2)
			local shown = effectivelyVisible(toast)
			local cx, cy = centre(realRect(toast))
			local clickable = table.find(hitsAt(cx, cy), toast) ~= nil
			check(
				res,
				"toast_hidden_on_roll_while_" .. p .. "_open",
				("shown=%s, clickable=%s"):format(tostring(shown), tostring(clickable)),
				"shown=false, clickable=false",
				not shown and not clickable
			)
		else
			stateMissing(res, "toast_hidden_on_roll_while_" .. p .. "_open", "auto_racing", UiSpec.NoRollWhy(player))
		end
		setPanel(p, false)
		restorePanel()
	end

	-- With no panel open: shown on a roll (clickable), landed on the roll's truth at its contract rect, then gone
	-- (Visible = false, not clickable) once the roll's animation is over. Uses a roll with no other roll before
	-- that (8 tries: with Extra Rolls the rarest of each tick plays, and a Rare or better leaves no gap at the 2x interval).
	local restore = setPanels({})
	K.keepBagRoom(res)
	local ev, shownRec, holdRec, goneRec = nil, nil, nil, nil
	for _ = 1, 8 do
		if not waitNewRoll(UiSpec.Waits.RollToast) then
			break
		end
		local mine = events.rolls[#events.rolls]
		local n = #events.rolls
		local spec = CharacterCatalog.Get(mine.id)
		local rarity = spec and spec.Rarity or "Common"
		task.wait(math.max(0, UiSpec.Waits.ToastShown - (os.clock() - mine.t)))
		renderFrame()
		local x, y = centre(nominalOf(toast))
		local top = topAt(x, y)
		shownRec = { visible = effectivelyVisible(toast), drawn = drawsSomething(toast), top = top }
		-- Landed (Hold): the bare model and its odds show the roll, at 1x ("Compact = no card", owner decision 4)
		local landBy = mine.t + animNum("POP") + animNum("SPIN") + animNum("LAND") + 0.5
		local landed = waitCardPhase(toast, { Hold = true }, math.max(0.1, landBy - os.clock()))
		local odds = partOf(toast, "Odds")
		local colourProblem = "no Odds label"
		if odds and odds:IsA("TextLabel") then
			colourProblem = rarityColourProblem(odds, rarity)
		end
		holdRec = {
			colourProblem = colourProblem,
			landed = landed,
			odds = odds and odds:IsA("TextLabel") and odds.Text or "missing",
			oddsShown = odds ~= nil and odds:IsA("GuiObject") and effectivelyVisible(odds),
			autoOffShown = partShown(toast, UiSpec.Compact.AutoOff),
			problems = compactProblems(toast, mine),
			shape = compactShapeProblems(toast),
			layout = compactLayoutProblems(toast),
			placement = liveVsNominal(toast),
		}
		-- Idle ends the wait: at the 2x interval the next roll comes before the grace is over
		local goneAt = mine.t + durationFor(rarity, mine.emphasized, mine.interval) + UiSpec.Waits.ToastGoneGrace
		while os.clock() < goneAt and toast:GetAttribute("Phase") ~= "Idle" do
			RunService.Heartbeat:Wait()
		end
		frames(3) -- GetGuiObjectsAtPosition keeps listing a just-hidden gui for ~2 frames, though it takes no input
		local hit = false
		for _, h in hitsAt(x, y) do
			hit = hit or h == toast or h:IsDescendantOf(toast)
		end
		goneRec = { visible = effectivelyVisible(toast), hit = hit }
		ev = mine
		if #events.rolls == n and not mine.emphasized then
			break -- isolated: no other roll changed the card meanwhile
		end
		ev = nil
	end
	if not ev then
		stateMissing(
			res,
			"roll_result_received",
			"auto_racing",
			UiSpec.NoRollWhy(player, "no isolated Remotes.RollResult in " .. UiSpec.Waits.RollToast .. " s")
		)
		restore()
		return
	end
	local spec = CharacterCatalog.Get(ev.id)
	check(res, "roll_is_catalog_car", ev.id, "CharacterCatalog id", spec ~= nil)
	if not spec then
		restore()
		return
	end
	check(
		res,
		"toast_visible_after_roll",
		("Visible=%s drawn=%s"):format(tostring(shownRec.visible), tostring(shownRec.drawn)),
		("shown within %.1f s"):format(UiSpec.Waits.ToastShown),
		shownRec.visible and shownRec.drawn
	)
	local top = shownRec.top
	check(
		res,
		"toast_clickable_while_shown",
		top and pathOf(top) or "nothing",
		"RollToast/Toast",
		top ~= nil and (top == toast or toast:IsAncestorOf(top))
	)
	check(res, "toast_reached_hold", holdRec.landed, true, holdRec.landed == true)
	-- Owner decision 4: the compact roll shows the odds, not the character's name (CarName / NewBadge are checked on the
	-- enlarged card: showcase_card_is_latest_roll, showcase_updates_live, emphasized_card_matches_roll)
	local wantOdds = oddsText(spec.Chance, ev.luck)
	check(res, "toast_shows_odds", holdRec.odds, wantOdds, holdRec.odds == wantOdds and holdRec.oddsShown == true)
	checkList(res, "toast_is_no_card", holdRec.shape)
	checkList(res, "toast_model_over_odds", holdRec.layout)
	check(
		res,
		"toast_auto_off_caption_hidden_while_auto_on",
		holdRec.autoOffShown,
		false,
		holdRec.autoOffShown == false
	)
	check(
		res,
		"toast_in_rarity_colour",
		holdRec.colourProblem or "ok",
		spec.Rarity .. " colour (Secret: light text)",
		holdRec.colourProblem == nil
	)
	checkList(res, "toast_card_matches_roll", holdRec.problems)
	-- The placement (phase 1 of the build): the live card at its contract rect at every viewport and in the engine
	checkList(res, "toast_at_contract_rect", holdRec.placement)
	check(res, "toast_not_visible_after_fade", goneRec.visible, false, goneRec.visible == false)
	check(res, "faded_toast_not_clickable", goneRec.hit, false, goneRec.hit == false)
	restore()
end

-- The TURBO LUCK bar is part of RacerHud; the removed bottom roll controls must not return.
function S.ui_rolls(res)
	waitGuis()
	local every, luck = turboEvery(), turboLuck()
	local cfgOk = type(GachaConfig.TURBO_EVERY) == "number"
		and type(GachaConfig.TURBO_LUCK) == "number"
		and type(GachaConfig.IsTurbo) == "function"
		and type(GachaConfig.TurboProgress) == "function"
	check(res, "gacha_turbo_config_present", cfgOk, true, cfgOk)

	local gui = playerGui:FindFirstChild("RacerHud")
	local missing = {}
	for _, p in { UiSpec.Hud.Turbo, UiSpec.Hud.TurboFill, UiSpec.Hud.TurboLabel } do
		if not findPath(p) then
			table.insert(missing, p)
		end
	end
	checkList(res, "turbo_hud_parts_present", missing)
	local legacy = findPath("RacerHud/RollControls")
	check(
		res,
		"legacy_roll_controls_hidden",
		legacy and effectivelyVisible(legacy),
		false,
		legacy == nil or not effectivelyVisible(legacy)
	)
	if not gui then
		return
	end

	-- 1. Label and bar follow the server once settled
	local restore = setPanels({})
	-- A roll landing between the settle and the read moves TurboCount before the 0.2 s fill tween follows: read again
	-- when a roll came within FillQuiet s of the read (seen at the throttled background frame rate, full_run5)
	local stable, rolls, progress, frac
	for _ = 1, 3 do
		stable = K.waitRollsStable()
		renderFrame()
		rolls = attr("Rolls")
		progress = K.turboProgress(type(rolls) == "number" and rolls or 0)
		frac = fillFraction()
		if os.clock() - events.rollsChanged >= UiSpec.Turbo.FillQuiet and attr("Rolls") == rolls then
			break
		end
	end
	check(res, "rolls_settled_for_check", stable, true, stable)
	check(res, "rolls_attribute_present", typeof(rolls), "number", type(rolls) == "number")
	rolls = type(rolls) == "number" and rolls or 0
	local wantFrac = progress / every
	check(
		res,
		"turbo_fill_matches_progress",
		frac or "missing",
		("%.2f +- %.2f"):format(wantFrac, UiSpec.Turbo.FillTolerance),
		frac ~= nil and math.abs(frac - wantFrac) <= UiSpec.Turbo.FillTolerance
	)
	local barLabel = findPath(UiSpec.Hud.TurboLabel)
	local wantLabel = ("TURBO LUCK %d/%d"):format(progress, every)
	check(
		res,
		"turbo_label_matches_progress",
		barLabel and barLabel.Text or "missing",
		wantLabel,
		barLabel ~= nil and string.find(barLabel.Text, wantLabel, 1, true) ~= nil
	)
	local recentTurbo = false
	for _, rec in events.turbos do
		recentTurbo = recentTurbo or os.clock() - rec.ev.t < UiSpec.Waits.TurboPopHide
	end
	if not recentTurbo then
		local _, _, gone = popState()
		check(res, "turbo_pop_hidden_at_rest", gone, true, gone)
	end
	restore()

	-- 2. Turbo roll: TurboPop "x<TURBO_LUCK>" shows, hides again, the bar is empty again
	local function isolatedTurbo()
		for i = #events.turbos, 1, -1 do
			local rec = events.turbos[i]
			if rec.done and rec.isolated then
				return rec
			end
		end
		return nil
	end
	local rec = isolatedTurbo()
	if not rec then
		K.keepBagRoom(res)
		player:SetAttribute("UiTestWaiting", "turbo_roll")
		print(
			("[UITEST] WAIT turbo_roll up to %d s (ServerSetup turbo_next makes it quick)"):format(
				UiSpec.Waits.TurboRoll
			)
		)
		local deadline = os.clock() + UiSpec.Waits.TurboRoll + UiSpec.Waits.TurboPopHide
		while not rec and os.clock() < deadline do
			task.wait(0.1)
			rec = isolatedTurbo()
		end
		player:SetAttribute("UiTestWaiting", nil)
	end
	if not rec then
		check(
			res,
			"turbo_roll_received",
			("none in %d s"):format(UiSpec.Waits.TurboRoll),
			"RollResult with turboMulti > 1 every TURBO_EVERY rolls",
			false
		)
		return
	end
	check(res, "turbo_multi_is_turbo_luck", rec.ev.turboMulti, luck, rec.ev.turboMulti == luck)
	local wantPop = HudFormat.Multi(luck)
	check(
		res,
		"turbo_pop_shown_after_turbo",
		rec.shownText or "missing",
		("shown, contains %q within %.1f s"):format(wantPop, UiSpec.Waits.TurboPopShow),
		rec.shown == true and string.find(rec.shownText or "", wantPop, 1, true) ~= nil
	)
	check(res, "turbo_pop_hidden_after_turbo", rec.gone, true, rec.gone == true)
	-- Extra rolls count for Turbo (docs/MONETIZATION_SPEC.md "Extra rolls"), and GachaService.RollTick makes them before this
	-- roll's RollResult, so the bar may already hold them.
	local extras = rec.extras or 0
	local steps = extras + (rec.laterRolls or 0)
	local fillLimit = steps / turboEvery() + UiSpec.Turbo.FillTolerance
	check(
		res,
		"turbo_fill_empty_after_turbo",
		rec.fill or "missing",
		("<= %.2f (%d extras, %d later rolls)"):format(fillLimit, extras, rec.laterRolls or 0),
		rec.fill ~= nil and rec.fill <= fillLimit
	)
end

-- One roll on the compact card (docs/ROLL_ANIMATION_SPEC.md): PopIn -> Spin -> Land -> Hold -> Exit -> Idle with
-- RollAnimConfig's timings on a real RollResult, RollId / RollSerial / Reel.ReelIds / ShownId, every card part, the
-- rolled character's own model from the cycle through the landing, the land pop, the FlyIcon to INDEX, the turbo badge and flames from pop-in, rarity effects, and no roll covering one still
-- playing (the server's ExtraPause).
function S.ui_roll_anim(res)
	waitGuis()
	local cfg = anim()
	local missing = {}
	if not cfg then
		table.insert(missing, "module ReplicatedStorage.Shared." .. UiSpec.RollAnim.Module)
	else
		for _, name in UiSpec.RollAnim.Numbers do
			if type(cfg[name]) ~= "number" then
				table.insert(missing, name)
			end
		end
		for _, name in UiSpec.RollAnim.Vectors do
			if typeof(cfg[name]) ~= "Vector2" then
				table.insert(missing, name .. " (Vector2)")
			end
		end
		for _, name in UiSpec.RollAnim.Functions do
			if type(cfg[name]) ~= "function" then
				table.insert(missing, name .. "()")
			end
		end
	end
	checkList(res, "roll_anim_config_present", missing)
	-- docs/CHARACTER_GACHA_SPEC.md "Digital art portrait": red until the upload completes
	local noPortrait = {}
	for _, rollable in CharacterCatalog.Rollable() do
		if not K.portraitImage(rollable.Id) then
			table.insert(noPortrait, rollable.Id)
		end
	end
	checkList(res, "every_rollable_has_portrait", noPortrait)

	local toast = findPath("RollToast/Toast")
	local _, _, bigCard = showcaseParts()
	-- The compact roll is no card (owner decision 4): only its model parts exist, no card part at all
	checkList(res, "compact_is_no_card", compactShapeProblems(toast))
	for _, key in { "compact", "enlarged" } do
		local card = key == "compact" and toast or bigCard
		if key == "enlarged" then
			local absent = {}
			for _, name in UiSpec.Showcase.CardParts do
				if not partOf(card, name) then
					table.insert(absent, name)
				end
			end
			local view = partOf(card, "Viewport")
			if view and not view:IsA("ViewportFrame") then
				table.insert(absent, "Viewport is " .. view.ClassName .. ", want ViewportFrame")
			end
			if not card then
				absent = { "no card" }
			end
			checkList(res, "card_parts_present_" .. key, absent)
		end
		local phase = card and card:GetAttribute("Phase")
		check(
			res,
			"card_has_phase_attribute_" .. key,
			typeof(phase),
			"string (" .. table.concat(UiSpec.RollAnim.Phases, "|") .. ")",
			type(phase) == "string" and table.find(UiSpec.RollAnim.Phases, phase) ~= nil
		)
	end
	local rtGui = playerGui:FindFirstChild("RollToast")
	local view = rtGui and rtGui:GetAttribute(UiSpec.RollAnim.ViewAttr)
	check(res, "roll_view_attribute", tostring(view), "Compact|Enlarged", view == "Compact" or view == "Enlarged")

	if attr("AutoRoll") ~= true then
		stateMissing(res, "autoroll_on_for_anim", "auto_roll_on", "AutoRoll is " .. tostring(attr("AutoRoll")))
		return
	end
	K.checkBagRoom(res, "anim")
	local restore = setPanels({})

	-- 1. A whole compact roll, uninterrupted, started after this point
	local startN = #events.rolls
	local rec, lastDone = nil, nil
	local deadline = os.clock() + 3 * UiSpec.Waits.RollToast
	while not rec and os.clock() < deadline do
		task.wait(0.1)
		local done = 0
		for _, r in events.recs do
			if r.ev.n > startN and r.done then
				done += 1
				lastDone = r
				if not rec and r.playKey == "Compact" and r.idleAt and not r.ev.emphasized then
					rec = r
				end
			end
		end
		if done >= 3 then
			break
		end
	end
	if not rec then
		check(
			res,
			"roll_animation_completed",
			lastDone
					and (seqNames(phaseSeq(lastDone, "Compact")) .. (lastDone.interruptedAt and " (interrupted)" or ""))
				or UiSpec.NoRollWhy(player, "no RollResult"),
			"PopIn,Spin,Land,Hold,Exit,Idle on RollToast/Toast before the next roll",
			false
		)
		restore()
		return
	end
	local ev = rec.ev
	local spec = CharacterCatalog.Get(ev.id)
	-- The server sends the player's roll interval as RollResult's last argument (spec "Fit to the roll interval")
	local intervalPass = attr("Pass_auto_roll_2x") == true and 2 or 1 -- docs/MONETIZATION_SPEC.md: Interval / 2
	local intervalLow, intervalHigh =
		UiSpec.RollAnim.IntervalMin / intervalPass, GachaConfig.ROLL_INTERVAL / intervalPass
	check(
		res,
		"roll_result_sends_interval",
		tostring(ev.interval),
		("%g..%g"):format(intervalLow, intervalHigh),
		type(ev.interval) == "number" and ev.interval >= intervalLow and ev.interval <= intervalHigh
	)
	phaseChecks(res, rec, "Compact", "")
	K.shownChecks(res, rec, "Compact", "")
	local hold = rec.hold.Compact
	if not hold then
		check(res, "card_sampled_at_hold", "no Hold", "Hold", false)
		restore()
		return
	end
	check(res, "roll_id_matches_roll", tostring(hold.rollId), ev.id, hold.rollId == ev.id)
	-- Compact = the bare figure, its odds and its name (owner decision 4, spec "Views"). The card style, rarity effects and the turning
	-- Glow are checked on the enlarged card (showcase_card_style / emphasized_card_style and friends).
	checkList(res, "compact_matches_roll", hold.problems)
	checkList(res, "compact_is_no_card_at_hold", hold.shape or { "no sample" })
	checkList(res, "compact_model_over_odds", hold.layout or { "no sample" })

	-- Reel: REEL_CARS rollable ids, the last one the result
	local ids, reelIds = K.reelIdsOf(rec, "Compact")
	check(res, "reel_ids_count", #ids, animNum("REEL_CARS"), #ids == animNum("REEL_CARS"))
	check(res, "reel_ids_end_with_result", tostring(ids[#ids]), ev.id, ids[#ids] == ev.id)
	local notRollable = {}
	for _, id in ids do
		local s = CharacterCatalog.Get(id)
		if not (s and s.Rollable) then
			table.insert(notRollable, id)
		end
	end
	if #ids == 0 then
		notRollable = { "ReelIds " .. tostring(reelIds) }
	end
	checkList(res, "reel_ids_rollable_cars", notRollable)
	-- No two neighbours are the same, so the last filler differs from the result too (spec "Cycle characters")
	local repeats = {}
	for i = 2, #ids do
		if ids[i] == ids[i - 1] then
			table.insert(repeats, ids[i])
		end
	end
	checkList(res, "reel_ids_no_adjacent_repeat", repeats)

	-- Size: grows from 0 in PopIn, LAND_POP x in Land, back to 1x in Hold, shrinks in Exit
	local minPop, peakLand, worstHold, minExit = math.huge, 0, 0, math.huge
	local holdStart = nil
	for _, p in phaseSeq(rec, "Compact") do
		if p.phase == "Hold" then
			holdStart = p.t
		end
	end
	for _, s in rec.ratios do
		if s.phase == "PopIn" then
			minPop = math.min(minPop, s.r)
		elseif s.phase == "Land" or (s.phase == "Hold" and holdStart and s.t - holdStart < 0.05) then
			peakLand = math.max(peakLand, s.r)
		elseif s.phase == "Hold" then
			worstHold = math.max(worstHold, math.abs(s.r - 1))
		elseif s.phase == "Exit" then
			minExit = math.min(minExit, s.r)
		end
	end
	check(
		res,
		"popin_grows_from_zero",
		minPop == math.huge and "no PopIn sample" or minPop,
		"<= " .. UiSpec.RollAnim.PopInStartMax,
		minPop <= UiSpec.RollAnim.PopInStartMax
	)
	local pop = animNum("LAND_POP")
	check(
		res,
		"land_pop_peak",
		("Size %.3f, Heartbeat AbsoluteSize %.3f"):format(rec.landSize, peakLand),
		("Size %.2f +- %.2f"):format(pop, UiSpec.RollAnim.LandPopTolerance),
		math.abs(rec.landSize - pop) <= UiSpec.RollAnim.LandPopTolerance
	)
	check(
		res,
		"land_pop_settles_to_1x",
		worstHold,
		"<= " .. UiSpec.RollAnim.SettledTolerance,
		worstHold <= UiSpec.RollAnim.SettledTolerance
	)
	check(
		res,
		"exit_card_shrinks",
		minExit == math.huge and "no Exit sample" or minExit,
		"<= " .. UiSpec.RollAnim.ExitShrinkMax,
		minExit <= UiSpec.RollAnim.ExitShrinkMax
	)

	-- FlyIcon (a small character icon, no text) flies from the roll to the HUD INDEX button on Exit, takes no clicks, then
	-- is gone
	local target = findPath(UiSpec.RollAnim.FlyTarget)
	local fly = rec.fly
	check(res, "flyicon_shown_on_exit", #fly, ">= 1 sample", #fly >= 1)
	-- The live HUD's Index button, not a hidden generated node
	check(
		res,
		"flyicon_target_is_live",
		target and tostring(effectivelyVisible(target)) or "missing",
		"true",
		target ~= nil and effectivelyVisible(target)
	)
	if #fly >= 1 and target and spec then
		local texts = {}
		for _, f in fly do
			if f.text ~= "" and not table.find(texts, f.text) then
				table.insert(texts, f.text)
			end
		end
		checkList(res, "flyicon_has_no_text", texts)
		-- The icon is the rolled character itself (docs/ROLL_ANIMATION_SPEC.md "Phases": Exit)
		local icon = rec.flyIcon
		check(
			res,
			"flyicon_shows_rolled_character",
			icon and ("view=%s figure=%s"):format(tostring(icon.view), tostring(icon.rig)) or "no sample",
			"view=true figure=true",
			icon ~= nil and icon.view and icon.rig
		)
		checkList(res, "flyicon_bust_framing", icon and icon.bust or { "no sample" })
		local side = UiSpec.RollAnim.FlyIconSize
		check(
			res,
			"flyicon_size",
			icon and ("%gx%g"):format(icon.w, icon.h) or "no sample",
			("%gx%g"):format(side, side),
			icon ~= nil and math.abs(icon.w - side) <= TOL and math.abs(icon.h - side) <= TOL
		)
		local tr = realRect(target)
		local first, best = distToRect(fly[1].x, fly[1].y, tr), math.huge
		local clicks = false
		for _, f in fly do
			best = math.min(best, distToRect(f.x, f.y, tr))
			clicks = clicks or f.clicks
		end
		check(res, "flyicon_moves_toward_index", best, "< " .. first, best < first)
		check(res, "flyicon_reaches_index", best, "<= " .. UiSpec.RollAnim.FlyArrive, best <= UiSpec.RollAnim.FlyArrive)
		check(res, "flyicon_not_clickable", clicks, false, not clicks)
	elseif not target then
		check(res, "flyicon_target_present", "missing", UiSpec.RollAnim.FlyTarget, false)
	end
	local after = rec.after
	check(
		res,
		"flyicon_gone_after_exit",
		after and after.flyShown or "no sample after Idle",
		false,
		after ~= nil and after.flyShown == false
	)
	check(
		res,
		"compact_card_hidden_after_idle",
		after and after.toastShown or "no sample after Idle",
		false,
		after ~= nil and after.toastShown == false
	)
	local views = {}
	for _, v in rec.views do
		table.insert(views, v.view)
	end
	local allCompact = #views > 0
	for _, v in views do
		allCompact = allCompact and v == "Compact"
	end
	check(res, "normal_roll_stays_compact", table.concat(views, ","), "Compact", allCompact)

	-- 2. Turbo on the compact roll: no badge and no flames exist there (owner decision 4; the turbo badge and flames
	-- from pop-in are checked on the enlarged card: click showcase_card_click_stays_open,
	-- showcase_turbo_badge_from_popin)
	local turboRec = nil
	for i = #events.recs, 1, -1 do
		local r = events.recs[i]
		if not turboRec and r.done and r.ev.turboMulti > 1 and r.playKey == "Compact" and r.hold.Compact then
			turboRec = r
		end
	end
	if turboRec then
		checkList(res, "turbo_roll_compact_is_no_card", turboRec.hold.Compact.shape or { "no sample" })
	else
		stateMissing(res, "turbo_roll_compact_is_no_card", "turbo_next", "no turbo roll played on the compact roll")
	end

	-- 3. RollSerial +1 per RollResult received (pairs of rolls sampled on the same card). Sections 3 and 4 judge only the
	-- rolls this scenario received (after startN): the scenario runs alone or after others, and an earlier scenario's
	-- fixtures (forced panels, showcase, restore) must not count. Wait for a second roll sampled at Hold on the compact.
	local function ownRecs()
		local list, held = {}, 0
		for _, r in events.recs do
			if r.ev.n > startN then
				table.insert(list, r)
				if r.done and r.hold.Compact then
					held += 1
				end
			end
		end
		return list, held
	end
	local ownDeadline = os.clock() + 2 * UiSpec.Waits.RollToast
	while select(2, ownRecs()) < 2 and os.clock() < ownDeadline do
		task.wait(0.1)
	end
	local own = ownRecs()
	local prev, pairsSeen, serialBad = {}, 0, {}
	for _, r in own do
		for key, h in r.hold do
			local p = prev[key]
			if p and type(h.serial) == "number" and type(p.serial) == "number" then
				pairsSeen += 1
				if h.serial - p.serial ~= r.ev.n - p.n then
					table.insert(
						serialBad,
						("%s: roll %d serial %d after roll %d serial %d"):format(key, r.ev.n, h.serial, p.n, p.serial)
					)
				end
			elseif p and type(h.serial) ~= "number" then
				table.insert(serialBad, key .. ": RollSerial " .. tostring(h.serial))
			end
			prev[key] = { n = r.ev.n, serial = h.serial }
		end
	end
	if pairsSeen == 0 and #serialBad == 0 then
		serialBad = { "fewer than 2 rolls sampled at Hold on one card" }
	end
	checkList(res, "roll_serial_counts_roll_results", serialBad)

	-- 4. No roll animation is cut (owner ruling 2026-12-24, ROLL_ANIMATION_SPEC 16; docs/BUGS.md
	-- toast-idle-cut-by-next-roll). The server waits exactly the roll's Duration (ExtraPause), so the next RollResult
	-- often arrives during this roll's Exit; Client/RollToast queues it and plays it after Idle: not a cut. A record the
	-- next RollResult stopped is judged on its card read on (rec.tail): the whole PopIn..Idle, or PopIn..Exit then this
	-- roll's RollSerial replaced only after the Exit had room for its full length (UiTest/ToastKeptPlaying.NotCut). A
	-- next play() that starts inside PopIn, Spin, Land, Hold or Exit still fails.
	local ToastKeptPlaying = require(script.Parent:WaitForChild("ToastKeptPlaying"))
	local evaluated, covered = 0, {}
	for _, r in own do
		local seq = phaseSeq(r, r.playKey)
		if r.done and #seq > 0 then
			evaluated += 1
			if r.interruptedAt and not r.idleAt then
				local tailBy = os.clock() + durationFor(rarityOf(r.ev.id), r.ev.emphasized, r.ev.interval) + 3
				while r.tailPending and os.clock() < tailBy do
					task.wait(0.05)
				end
				local tail = r.tail or { phases = {} }
				local phases = {}
				for _, ph in seq do
					table.insert(phases, ph.phase)
				end
				for _, name in tail.phases do
					table.insert(phases, name)
				end
				local interval = r.ev.interval or GachaConfig.ROLL_INTERVAL
				local ok, got = ToastKeptPlaying.NotCut(phases, UiSpec.RollAnim.Phases, {
					interrupted = true,
					serial0 = r.serial0[r.playKey],
					exitSerial = tail.exitSerial,
					laterSerial = tail.laterSerial,
					laterPhase = tail.laterPhase,
					exitFrom = tail.exitFrom,
					replacedAt = tail.replacedAt,
					exitLength = animNum("EXIT") * math.min(1, interval / animNum("FIT_INTERVAL")),
				})
				if not ok then
					table.insert(covered, ("roll %d (%s, %s) cut: %s"):format(r.ev.n, r.ev.id, rarityOf(r.ev.id), got))
				end
			end
		end
	end
	if evaluated == 0 then
		covered = { "no roll animation recorded" }
	end
	checkList(res, "rolls_never_cut_an_animation", covered)
	restore()
end

-- The roll showcase at rest (closed): its parts exist, it draws above the HUD and nothing of it is visible or
-- clickable. Its open behaviour is checked by the showcase clicks (only a real toast click opens it).
function S.ui_showcase(res)
	waitGuis()
	local cfg = UiSpec.Showcase
	local gui, backdrop, card = showcaseParts()
	check(res, "showcase_gui_present", gui ~= nil, true, gui ~= nil and gui:IsA("ScreenGui"))
	if not gui then
		return
	end
	local state = showcaseState()
	check(res, "showcase_closed_at_rest", state, "closed", state == "closed")
	local blur = blurState()
	check(res, "showcase_blur_disabled_at_rest", blur, "disabled", blur == "disabled")
	checkList(res, "showcase_not_clickable_at_rest", showcaseHits())
	checkList(res, "normal_view_clickable_at_rest", alwaysOnCovered())

	check(
		res,
		"showcase_backdrop_is_text_button",
		backdrop and backdrop.ClassName or "missing",
		"TextButton",
		backdrop ~= nil and backdrop:IsA("TextButton")
	)
	if backdrop and backdrop:IsA("TextButton") then
		check(res, "showcase_backdrop_no_text", backdrop.Text, "", backdrop.Text == "")
		local t = backdrop.BackgroundTransparency
		check(
			res,
			"showcase_backdrop_transparency",
			t,
			("%.2f..%.2f"):format(cfg.BackdropTransparency.Min, cfg.BackdropTransparency.Max),
			t >= cfg.BackdropTransparency.Min and t <= cfg.BackdropTransparency.Max
		)
		local l = luminance(backdrop.BackgroundColor3)
		check(res, "showcase_backdrop_dark", l, "<= " .. cfg.BackdropMaxLuminance, l <= cfg.BackdropMaxLuminance)
	end
	check(
		res,
		"showcase_card_is_active_frame",
		card and ("%s Active=%s"):format(card.ClassName, tostring(card:IsA("GuiObject") and card.Active)) or "missing",
		"Frame Active=true",
		card ~= nil and card:IsA("Frame") and card.Active == true
	)
	local missing = {}
	for _, name in cfg.CardParts do
		local o = card and card:FindFirstChild(name, true)
		if not o then
			table.insert(missing, name)
		elseif name == "Viewport" and not o:IsA("ViewportFrame") then
			table.insert(missing, name .. " is " .. o.ClassName .. ", want ViewportFrame")
		end
	end
	checkList(res, "showcase_card_parts_present", missing)
	-- Nothing inside the card takes clicks except the card itself (a click on it must not close, nor do anything)
	local inner = {}
	if card then
		for _, d in card:GetDescendants() do
			if d:IsA("GuiObject") and d:IsA("GuiButton") then
				table.insert(inner, pathOf(d))
			end
		end
	end
	checkList(res, "showcase_card_has_no_buttons", inner)
	-- Same for the compact card: its parts never take a click of their own (the card itself is the button)
	local toast = findPath("RollToast/Toast")
	local innerToast = {}
	for _, d in toast and toast:GetDescendants() or {} do
		if d:IsA("GuiObject") and swallows(d) then
			table.insert(innerToast, pathOf(d))
		end
	end
	checkList(res, "toast_card_parts_not_clickable", innerToast)

	-- docs/ROLL_ANIMATION_SPEC.md: the hint, the AUTO button (label from the server's AutoRoll), the view state
	local hint = backdrop and backdrop:FindFirstChild(cfg.Hint)
	check(
		res,
		"showcase_hint_text",
		hint and hint:IsA("TextLabel") and hint.Text or "missing",
		cfg.HintText,
		hint ~= nil and hint:IsA("TextLabel") and hint.Text == cfg.HintText
	)
	local autoRoll = attr("AutoRoll")
	check(res, "autoroll_attribute_on", tostring(autoRoll), "true (on join; restored after tests)", autoRoll == true)
	local auto = gui:FindFirstChild(cfg.AutoButton.Path)
	check(
		res,
		"showcase_autobutton_is_text_button",
		auto and auto.ClassName or "missing",
		"TextButton",
		auto ~= nil and auto:IsA("TextButton")
	)
	local wantLabel = UiSpec.RollAnim.AutoButtonText[autoRoll == true]
	check(
		res,
		"autobutton_label_matches_server",
		auto and auto:IsA("TextButton") and auto.Text or "missing",
		wantLabel,
		auto ~= nil and auto:IsA("TextButton") and auto.Text == wantLabel
	)
	local rtGui = playerGui:FindFirstChild("RollToast")
	local view = rtGui and rtGui:GetAttribute(UiSpec.RollAnim.ViewAttr)
	check(res, "view_compact_at_rest", tostring(view), "Compact", view == "Compact")
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	for _, name in { "SetAutoRoll", UiSpec.Announce.Remote } do
		local r = remotes and remotes:FindFirstChild(name)
		check(
			res,
			"remote_present_" .. name,
			r and r.ClassName or "missing",
			"RemoteEvent",
			r ~= nil and r:IsA("RemoteEvent")
		)
	end

	-- Draws above every game UI but the loser screen (ui_loser keeps that one on top of the showcase)
	local highest, who = -math.huge, "none"
	for _, name in declaredGuis() do
		local other = playerGui:FindFirstChild(name)
		if
			name ~= cfg.Gui
			and not UiSpec.Guis[name].Overlay
			-- Closed popups, opened from the roll view on purpose (docs/BAG_AND_AUTOSELL_SPEC.md "UI"; Client/ItemMenu): nothing of theirs is drawn here.
			and name ~= "RollOptions"
			and name ~= "RacerItemMenu"
			-- Closed too: Enabled false until a boss event's return to spawn (Client/BossRewardPopup).
			and name ~= "RacerBossRewards"
			-- Closed too: World 2's arrival welcome, Enabled false once dismissed (Client/World2Welcome, DismissWelcome).
			and name ~= "World2Welcome"
			and other
			and other:IsA("ScreenGui")
			and other.DisplayOrder >= highest
		then
			highest, who = other.DisplayOrder, name
		end
	end
	check(
		res,
		"showcase_above_hud",
		gui.DisplayOrder,
		("> %s (%s)"):format(tostring(highest), who),
		gui.DisplayOrder > highest
	)
end

-- The race recap on the loser screen (docs/NPC_RACER_SPEC.md "Loser screen (owner 2026-10-27)", UiSpec.Loser), as
-- recordLose read it UiSpec.Loser.RecapAt s after the Result Lose, against that Result's Track / PlayerTime / NpcTime.
function K.loserRecapChecks(res, rec)
	local L = UiSpec.Loser
	local recap = rec.recap
	check(res, "loser_recap_sampled", recap ~= nil, "shown at " .. L.RecapAt .. " s", recap ~= nil)
	if not recap then
		return
	end
	local t, ev = recap.texts, rec.event or {}
	local missing = {}
	for _, name in L.Labels do
		if t[name] == nil then
			table.insert(missing, name)
		end
	end
	checkList(res, "loser_recap_labels_present", missing)
	local function has(name, want)
		return t[name] ~= nil and string.find(t[name], want, 1, true) ~= nil
	end
	check(res, "loser_banner_text", t.Banner, L.Banner.Text, has("Banner", L.Banner.Text))
	local track = type(ev.Track) == "number" and ev.Track or nil
	local npcName = t.NpcName
	if track and NpcConfig.Tracks[track] then
		local label = NpcConfig.For(track).Label
		check(
			res,
			"loser_npc_name",
			npcName,
			("exactly %q, never %q"):format(label, L.Generic),
			npcName == label and not string.find(npcName, L.Generic, 1, true)
		)
	else
		check(res, "loser_npc_name", npcName, "present", npcName ~= nil)
	end
	local titlePrefix = track and ("TRACK %d · "):format(track) or "TRACK "
	check(
		res,
		"loser_track_title",
		t.TrackTitle,
		titlePrefix .. "<Name>",
		t.TrackTitle ~= nil
			and string.sub(t.TrackTitle, 1, #titlePrefix) == titlePrefix
			and #t.TrackTitle > #titlePrefix
	)
	for _, row in { { "YourTime", ev.PlayerTime }, { "NpcTime", ev.NpcTime } } do
		local name, seconds = row[1], row[2]
		local want = type(seconds) == "number" and K.RaceProgressMap.FormatTime(seconds) or nil
		check(
			res,
			"loser_" .. string.lower(name),
			t[name],
			want and ("contains %s"):format(want) or "mm:ss.cc",
			t[name] ~= nil and string.find(t[name], L.Time) ~= nil and (want == nil or has(name, want))
		)
	end
	local gap = t.Gap and tonumber(string.match(t.Gap, "^%+([%d%.]+)s$"))
	local wantGap = type(ev.PlayerTime) == "number" and type(ev.NpcTime) == "number" and ev.PlayerTime - ev.NpcTime
	check(
		res,
		"loser_gap",
		t.Gap,
		wantGap and ("+%.2fs"):format(wantGap) or L.Gap,
		t.Gap ~= nil
			and string.match(t.Gap, L.Gap) ~= nil
			and (not wantGap or (gap ~= nil and math.abs(gap - wantGap) <= L.GapTolerance))
	)
	local pbOk = false
	for _, pattern in L.Pb do
		pbOk = pbOk or (t.Pb ~= nil and string.match(t.Pb, pattern) ~= nil)
	end
	check(res, "loser_pb", t.Pb, "PB -- or PB mm:ss.cc", pbOk)
	check(res, "loser_back_to", t.BackTo, "non-empty", t.BackTo ~= nil and t.BackTo ~= "")
	check(res, "loser_countdown_bar", recap.countdown, "Frame Countdown with Fill", recap.countdown == true)
	checkList(res, "loser_fonts_fredoka", recap.fonts)
end

function S.ui_loser(res)
	waitGuis()
	local gui = playerGui:FindFirstChild("LoserScreen")
	check(res, "loser_screen_present", gui ~= nil, true, gui ~= nil)
	if not gui then
		return
	end
	local recent = events.lastLose and os.clock() - events.lastLose < NpcConfig.LOSE_SCREEN_SECONDS + 0.5
	if not recent then
		check(res, "loser_screen_hidden_at_rest", gui.Enabled, false, gui.Enabled == false)
	end
	check(res, "loser_screen_ignores_inset", gui.IgnoreGuiInset, true, gui.IgnoreGuiInset == true)
	-- A declared overlay must draw over every other game UI, not tie with it
	local highest, who = -math.huge, "none"
	for _, name in declaredGuis() do
		local other = playerGui:FindFirstChild(name)
		-- RacerBossRewards: closed popup (Client/BossRewardPopup); loser_draws_above_all_guis judges it live if it is open.
		if
			name ~= "LoserScreen"
			and name ~= "RacerBossRewards"
			and other
			and other:IsA("ScreenGui")
			and other.DisplayOrder >= highest
		then
			highest, who = other.DisplayOrder, name
		end
	end
	check(res, "loser_screen_on_top", gui.DisplayOrder, ("> %d (%s)"):format(highest, who), gui.DisplayOrder > highest)

	-- A real Result Lose (ServerSetup lose_event): shown, on top of everything, hidden again after Reset/Start
	if #events.loses == 0 then
		UiScenarios.RequestSetup("lose_event") -- after the at-rest checks, so they still judge the screen at rest
	end
	local deadline = os.clock() + UiSpec.Waits.LoseEvent
	while #events.loses == 0 and os.clock() < deadline do
		task.wait(0.1)
	end
	local rec = events.loses[#events.loses]
	if not rec then
		stateMissing(res, "loser_shown_after_lose", "lose_event", "no NpcRace Result Lose received")
		return
	end
	deadline = os.clock() + NpcConfig.LOSE_SCREEN_SECONDS + UiSpec.Waits.LoseEvent
	while not rec.done and os.clock() < deadline do
		task.wait(0.1)
	end
	check(res, "loser_shown_after_lose", rec.shown, true, rec.shown == true)
	check(res, "loser_draws_above_all_guis", rec.order, "> " .. tostring(rec.highestOther), rec.onTop == true)
	checkList(res, "loser_covers_buttons_while_shown", rec.coverMissed or { "not sampled" })
	if rec.done then
		check(res, "loser_hidden_after_" .. string.lower(rec.after), rec.hiddenAfter, true, rec.hiddenAfter == true)
	else
		check(res, "loser_hidden_after_reset", "no Reset/Start/Stop after the Lose", "hidden", false)
	end
	K.loserRecapChecks(res, rec)
end

-- ui_plaza_on_foot (was ui_billboards' on-foot branch, which never ran: UiScenarios.Run asks for ui_billboards' Needs
-- auto_racing first, also on the fixture path, since fb3b1e02): the pedestal billboards (UiSpec.Billboards.BestRollStats),
-- the moved headers, no Potions header, and the outline track's runners.
function K.billboardsAtHub(res)
	local spawnArea = Workspace:WaitForChild("SpawnArea", UiSpec.Waits.GuiAppear)
	-- A GuiObject's rectangle lies inside its parent's, judged from UDim2 alone (a billboard's pixel size depends on
	-- the camera): scale edges within 0..1 and offsets that only pull inward. Each ancestor up to the billboard too.
	local function insideBillboard(label, bb)
		local o = label
		while o and o ~= bb do
			if not o:IsA("GuiObject") then
				return false
			end
			for _, axis in { "X", "Y" } do
				local p, s, a = o.Position[axis], o.Size[axis], o.AnchorPoint[axis]
				local lo = p.Scale - a * s.Scale
				local loOff = p.Offset - a * s.Offset
				if lo < -1e-3 or lo + s.Scale > 1 + 1e-3 or loOff < 0 or loOff + s.Offset > 0 then
					return false
				end
			end
			o = o.Parent
		end
		return o == bb
	end
	-- Checks one Stats billboard: BillboardGui, MaxDistance, each label present (text when a string is given) and
	-- inside, nothing clickable. `labels` maps label name -> expected text or true (any text).
	local function pedestalStats(prefix, bb, maxDistance, labels)
		local isBb = bb ~= nil and bb:IsA("BillboardGui")
		check(res, prefix .. "_present", bb and bb:GetFullName(), "BillboardGui", isBb)
		if not isBb then
			return
		end
		check(res, prefix .. "_max_distance", bb.MaxDistance, maxDistance, bb.MaxDistance == maxDistance)
		local bad = {}
		local names = {}
		for name in labels do
			table.insert(names, name)
		end
		table.sort(names)
		for _, name in names do
			local want = labels[name]
			local label = bb:FindFirstChild(name, true)
			if not (label and label:IsA("TextLabel")) then
				table.insert(bad, name .. ": no TextLabel")
			else
				if type(want) == "string" and label.Text ~= want then
					table.insert(bad, ("%s: text %q want %q"):format(name, label.Text, want))
				end
				if not insideBillboard(label, bb) then
					table.insert(bad, name .. ": outside the billboard")
				end
			end
		end
		checkList(res, prefix .. "_labels", bad)
		check(res, prefix .. "_not_clickable", bb.Active, false, not bb.Active and #buttonsIn(bb) == 0)
	end

	-- Workspace.StreamingEnabled streams the pedestal parts (and their billboards / prompts) out while the runner races
	-- far away. Ask for the area around each pedestal model (Player:RequestStreamAroundAsync: client-side, changes no
	-- game state) and wait for each part, so the check judges the pedestal, not the streaming radius.
	local function streamNear(model)
		if model and Workspace.StreamingEnabled then
			pcall(function()
				player:RequestStreamAroundAsync(model:GetPivot().Position, UiSpec.Waits.GuiAppear)
			end)
		end
	end
	local function waitIn(root, name)
		return root and root:WaitForChild(name, UiSpec.Waits.GuiAppear)
	end
	local best = spawnArea and spawnArea:FindFirstChild("BestRoll")
	streamNear(best)
	local bestPedestal = waitIn(best, "Pedestal")
	local bestStats = waitIn(bestPedestal, "Stats")
	pedestalStats(
		"best_roll_stats",
		bestStats,
		K.LeaderboardConfig.BEST_ROLL.TEXT_DISTANCE,
		-- the label is "Character" (WORLD_REDESIGN_SPEC: characters, not cars; SpawnArea / LeaderboardService, w1)
		{ Title = "BEST ROLL EVER", Odds = true, Character = true, Player = true }
	)
	local mount = waitIn(bestPedestal, "CharacterMount")
	check(
		res,
		"best_roll_stats_adornee",
		bestStats and bestStats:IsA("BillboardGui") and bestStats.Adornee and bestStats.Adornee:GetFullName(),
		"Pedestal.CharacterMount",
		mount ~= nil and bestStats ~= nil and bestStats:IsA("BillboardGui") and bestStats.Adornee == mount
	)
	-- WORLD_REDESIGN_SPEC 4.2 (owner 2026-11-25, fuller layout): the moved Index and Team altar keep their floating
	-- headers over them (Client/PlazaWayfinding). World (x, z); 8 studs: a header may hang over its building's front.
	-- Sakura Dojo Hub (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" items 1, 5, 6; WORLD_REDESIGN_SPEC 4.5; positions from
	-- assets/hub_draft/report.md "Positions (draft 2)", as ServerTest/HubDraft): Index, Market and Shop on the left, Quests, Team
	-- and Items on the right, the Sidekicks header over the altar court behind the spawn; the Items and Quests headers are new
	-- ("Yes, both"). Was Index (35.661, -76.055), Shop (-27.18, -79.481), Team (-35.0, 76.4) (hub layout H1).
	for key, at in
		{
			Index = Vector2.new(54.3, 84.0),
			Market = Vector2.new(110.2, 89.6),
			Shop = Vector2.new(133.3, 48.8),
			Quests = Vector2.new(-46.9, -64.8),
			Team = Vector2.new(-25.7, -90.4),
			Items = Vector2.new(4.1, -111.9),
			Sidekicks = Vector2.new(93.8, -87.1),
		}
	do
		local anchor = Workspace.Terrain:FindFirstChild("Wayfinding_" .. key)
		local p = anchor and anchor.WorldPosition
		local off = p and (Vector2.new(p.X, p.Z) - at).Magnitude or -1
		check(res, "header_" .. key .. "_over_moved_building", off, 8, p ~= nil and off <= 8)
	end
	local potionsHeader = Workspace.Terrain:FindFirstChild("Wayfinding_Potions")
	check(
		res,
		"header_no_Potions",
		potionsHeader and potionsHeader:GetFullName() or "none",
		"none",
		potionsHeader == nil
	)
	-- The lane's runners (hub layout H1's outline track, WORLD_REDESIGN_SPEC 4.4; Workspace.PlazaRunners while the camera is within
	-- 450 studs of the plaza): 3 rigs on the floor at hip height, on the lane and moving. A sky loop rig at y 30 fails. Since the
	-- Sakura Dojo Hub (owner 2026-11-30, item 10, WRS 4.5 "Runner lane") the lane follows the plateau's rim inside the railing
	-- and detours round the World Portal terrace's front and stairs (lead's choice, WRS 4.5): its centre line is
	-- Shared/HubLayout.LanePath() (world x, z, the spawn at (0, 0); docs/HUB_BUILD_CONTRACT.md), whose rim inset and detour
	-- HubTests.hub_layout judges (its inset ramps at the bank's edges: HubLayout.LaneInsetAt). Each runner within LANE_TOL of
	-- it: 1, the server's hub_lane_* tolerance and the old corner-list check's.
	do
		local LANE_TOL = 1
		local okLayout, HubLayout = pcall(function()
			return require(Shared:WaitForChild("HubLayout", 1))
		end)
		local okPath, lane = false, nil
		if okLayout and type(HubLayout) == "table" and type(HubLayout.LanePath) == "function" then
			okPath, lane = pcall(HubLayout.LanePath)
		end
		lane = okPath and type(lane) == "table" and #lane > 2 and lane or nil
		local function offLane(p)
			local nearest = math.huge
			for i, a in lane or {} do
				local ab = lane[i % #lane + 1] - a
				local t = ab.Magnitude > 0 and math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1) or 0
				nearest = math.min(nearest, (p - (a + ab * t)).Magnitude)
			end
			return nearest
		end
		local folder = Workspace:WaitForChild("PlazaRunners", UiSpec.Waits.GuiAppear)
		local rigs = {}
		for _, m in folder and folder:GetChildren() or {} do
			if m:IsA("Model") then
				table.insert(rigs, m)
			end
		end
		check(res, "plaza_runners_three", #rigs, 3, #rigs == 3)
		local before = {}
		for i, rig in rigs do
			before[i] = rig:GetPivot().Position
		end
		task.wait(0.25)
		local wrong = lane == nil and { "no Shared/HubLayout.LanePath()" } or {}
		for i, rig in rigs do
			local p = rig:GetPivot().Position
			local off, moved = offLane(Vector2.new(p.X, p.Z)), (p - before[i]).Magnitude
			if lane and (off > LANE_TOL or p.Y > 8 or moved < 1) then
				table.insert(wrong, ("%s: %.1f off the lane, y %.1f, moved %.1f"):format(rig.Name, off, p.Y, moved))
			end
		end
		checkList(res, "plaza_runners_on_outline_track", #rigs == 0 and { "no runners" } or wrong)
	end
end

-- Runs only through UiSpec.Progression.FixtureChecks (UiTestScenario) after the on_foot fixture: no Needs entry (Run would
-- ask for it and on_foot is not a client setup) and not in UiScenarios.Names (the main run races). StreamingEnabled streams
-- the hub out while the runner races, so these are judged with the avatar on foot at the walk spawn.
function S.ui_plaza_on_foot(res)
	local onFoot = player:GetAttribute("AutoRacing") ~= true
	check(res, "plaza_on_foot", onFoot and "on foot" or "auto racing", "on foot", onFoot)
	K.billboardsAtHub(res)
end

function S.ui_billboards(res)
	-- The main run (Needs auto_racing): the win pads beside the runner and the NPC label. The on-foot hub checks are
	-- ui_plaza_on_foot.
	local pads = CollectionService:GetTagged("WinPad")
	check(res, "win_pads_present", #pads, ">= 1", #pads >= 1)
	local wrong = {}
	for _, pad in pads do
		local bb = pad:FindFirstChild("WinText")
		local label = bb and bb:FindFirstChild("Amount")
		local cash = pad:GetAttribute("Cash")
		if not (bb and bb:IsA("BillboardGui")) then
			table.insert(wrong, pad:GetFullName() .. ": no WinText")
		else
			if bb.MaxDistance ~= TrackBuilder.WIN_TEXT_DISTANCE then
				table.insert(
					wrong,
					("%s: MaxDistance %s want %s"):format(
						pad:GetFullName(),
						tostring(bb.MaxDistance),
						tostring(TrackBuilder.WIN_TEXT_DISTANCE)
					)
				)
			end
			if not (label and label.Text == HudFormat.MoneyText(cash)) then
				table.insert(
					wrong,
					("%s: text %q want %s"):format(
						pad:GetFullName(),
						label and label.Text or "nil",
						HudFormat.MoneyText(cash)
					)
				)
			end
			if bb.Active or #buttonsIn(bb) > 0 then
				table.insert(wrong, pad:GetFullName() .. ": WinText is clickable")
			end
		end
	end
	checkList(res, "win_text_matches_pad", wrong)
	local function npcs()
		local list = {}
		for _, m in Workspace:GetChildren() do
			if m:IsA("Model") and m:GetAttribute("IsNpc") then
				table.insert(list, m)
			end
		end
		return list
	end
	local deadline = os.clock() + UiSpec.Waits.NpcStart
	local list = npcs()
	while #list == 0 and os.clock() < deadline do
		task.wait(0.25)
		list = npcs()
	end
	local indicatorGui = playerGui:FindFirstChild("NpcIndicator")
	local indicatorSpec = UiSpec.Guis.NpcIndicator
	local frame = indicatorGui and indicatorGui:FindFirstChild(indicatorSpec.Frame)
	local pointer = indicatorGui and indicatorGui:FindFirstChild(indicatorSpec.Pointer)
	if #list == 0 then
		local shown = (frame and frame.Visible) or (pointer and pointer.Visible)
		check(res, "npc_indicator_hidden_without_enemy", shown, false, not shown)
		stateMissing(res, "npc_on_track", "auto_racing", "no IsNpc model in " .. UiSpec.Waits.NpcStart .. " s")
		return
	end
	check(res, "one_npc_at_a_time", #list, 1, #list == 1)
	local npc = list[1]
	-- the indicator (design doc 4.26): the client's ScreenGui, the name over an arrow, its tip on the enemy's head
	local guiOk = indicatorGui ~= nil
		and indicatorGui:IsA("ScreenGui")
		and indicatorGui.ScreenInsets == Enum.ScreenInsets.None
		and indicatorGui.ResetOnSpawn == false
	check(
		res,
		"npc_indicator_gui",
		indicatorGui and indicatorGui.ClassName,
		"ScreenGui, ScreenInsets None, no reset",
		guiOk
	)
	-- SafeInsets would shift it from the viewport pixels it is placed in (notched screens)
	check(
		res,
		"npc_indicator_full_bleed",
		indicatorGui and indicatorGui.ScreenInsets.Name,
		"not DeviceSafeInsets",
		indicatorGui ~= nil and indicatorGui.ScreenInsets ~= Enum.ScreenInsets.DeviceSafeInsets
	)
	local frameOk = frame ~= nil and frame:IsA("Frame") and frame.AnchorPoint == Vector2.new(0.5, 1)
	check(res, "npc_indicator_frame", frame and frame.ClassName, "Frame, AnchorPoint 0.5,1", frameOk)
	if not frameOk then
		return
	end
	local text = frame:FindFirstChild(indicatorSpec.Label)
	local track = npc:GetAttribute("TrackNumber")
	local want = NpcConfig.For(track).Label
	local start = events.npcStart
	if start and start.Track == track and type(start.Label) == "string" then
		want = start.Label
	end
	check(res, "npc_label_text", text and text.Text, want, text ~= nil and text.Text == want)
	local arrow = frame:FindFirstChild(indicatorSpec.Arrow)
	check(
		res,
		"npc_label_arrow",
		arrow and arrow.ClassName,
		"TextLabel with text",
		arrow ~= nil and arrow:IsA("TextLabel") and arrow.Text ~= ""
	)
	-- the indicator and the pointer are each the name over the arrow, nothing else (design doc 4.26)
	local function extrasIn(parent, name, arrowLabel)
		local extras = {}
		for _, child in parent:GetChildren() do
			if child:IsA("GuiObject") and child ~= name and child ~= arrowLabel then
				table.insert(extras, child.Name)
			end
		end
		return extras
	end
	checkList(res, "npc_label_only_name_and_arrow", extrasIn(frame, text, arrow))
	local clickable = frame.Active
		or #buttonsIn(frame) > 0
		or pointer == nil
		or pointer.Active
		or #buttonsIn(pointer) > 0
	check(res, "npc_label_not_clickable", clickable, false, not clickable)
	-- Position's offset is the arrow tip in viewport pixels (AnchorPoint 0.5,1, ScreenInsets None). Not realRect: its
	-- top bar inset does not match this gui (Studio: 62 px off with the arrow on the head).
	local pointerText = pointer and pointer:FindFirstChild(indicatorSpec.Label)
	local pointerArrow = pointer and pointer:FindFirstChild(indicatorSpec.Arrow)
	local pointerOk = pointer ~= nil
		and pointer:IsA("Frame")
		and pointer.AnchorPoint == Vector2.new(0.5, 0.5)
		and pointerText ~= nil
		and pointerText:IsA("TextLabel")
		and pointerArrow ~= nil
		and pointerArrow:IsA("TextLabel")
	check(res, "npc_pointer_frame", pointer and pointer.ClassName, "Frame, AnchorPoint 0.5,0.5, Text, Arrow", pointerOk)
	if not pointerOk then
		return
	end
	checkList(res, "npc_pointer_only_name_and_arrow", extrasIn(pointer, pointerText, pointerArrow))
	local camera, head = Workspace.CurrentCamera, npc:FindFirstChild("Head") or npc.PrimaryPart
	local errors, wrongVisible = {}, 0
	local farErrors, inFrontSamples, behindSamples = {}, 0, 0
	local tipMin, tipMax = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
	local offScreenSamples, pointerTextBad, pointerOutside, offMargin, worstAim = 0, 0, 0, 0, 0
	-- One run measures every state with a Scriptable camera: the head swept across the screen near and far, in front
	-- of the camera but outside its view, and behind it. Read just after
	-- NpcRacerView's render step (Last): between frames the camera has moved on (Studio: 63 px, not 0.8).
	local saved = {
		CameraType = camera.CameraType,
		CameraSubject = camera.CameraSubject,
		CFrame = camera.CFrame,
		Focus = camera.Focus,
	}
	local phase, phaseUntil = "OnScreen", os.clock() + indicatorSpec.FrontWait
	local finished, sampleError = false, nil
	local sweepFrame = 0
	local function startPhase(name)
		phase, phaseUntil = name, os.clock() + indicatorSpec.FrontWait
	end
	local function aimCamera()
		if not (head and head.Parent) then
			return
		end
		local tanV = math.tan(math.rad(camera.FieldOfView / 2))
		local tanH = tanV * camera.ViewportSize.X / math.max(camera.ViewportSize.Y, 1)
		local away = indicatorSpec.CameraOffset
		if phase == "OnScreen" then
			-- Sweeps the head over the screen, so an indicator that stopped updating leaves it. Counted in frames, not
			-- samples: a position that puts the head off screen must not stop the sweep.
			sweepFrame += 1
			local i = sweepFrame
			local distances = indicatorSpec.CameraDistances
			away = away.Unit * distances[math.floor(i * #distances / indicatorSpec.Samples) % #distances + 1]
			local atEnemy = CFrame.lookAt(head.Position + away, head.Position)
			local yaw = math.atan(indicatorSpec.SweepX * math.sin(i * 0.7) * tanH)
			local pitch = math.atan(indicatorSpec.SweepY * math.cos(i * 1.1) * tanV)
			camera.CFrame = atEnemy * CFrame.Angles(pitch, yaw, 0)
			return
		end
		local atEnemy = CFrame.lookAt(head.Position + away, head.Position)
		-- Rolled, so the pointer aims in every direction
		if phase == "InFront" then
			-- Past the view's corner, still under 90 degrees: in front of the camera and outside it in any direction
			local turn = math.atan(indicatorSpec.OutsideView * math.sqrt(tanH * tanH + tanV * tanV))
			camera.CFrame = atEnemy * CFrame.Angles(0, turn, inFrontSamples * 0.7)
		else
			local turn = math.rad(120 + (behindSamples % indicatorSpec.Samples) * 120 / indicatorSpec.Samples)
			camera.CFrame = atEnemy * CFrame.Angles(0, turn, turn * 2)
		end
	end
	local function samplePointer(top)
		offScreenSamples += 1
		if camera.CFrame:PointToObjectSpace(top).Z < 0 then
			inFrontSamples += 1
		else
			behindSamples += 1
		end
		if pointerText.Text ~= want or pointerArrow.Text == "" then
			pointerTextBad += 1
		end
		-- Position and Size offsets, not Absolute values: the frame's pop scale must not count
		local viewSize, size = camera.ViewportSize, pointer.Size
		local x, y = pointer.Position.X.Offset, pointer.Position.Y.Offset
		local halfW, halfH = size.X.Offset / 2, size.Y.Offset / 2
		if x - halfW < 0 or x + halfW > viewSize.X or y - halfH < 0 or y + halfH > viewSize.Y then
			pointerOutside += 1
		end
		-- Signed distance from the margin rectangle's edge: its centre must lie on that edge
		local margin = indicatorSpec.PointerMargin
		local fromEdge =
			math.max(margin.Side - x, x - (viewSize.X - margin.Side), margin.Top - y, y - (viewSize.Y - margin.Bottom))
		if math.abs(fromEdge) > margin.Tolerance then
			offMargin += 1
		end
		local relative = camera.CFrame:PointToObjectSpace(top)
		local direction = Vector2.new(relative.X, -relative.Y)
		if direction.Magnitude > 0.01 then
			local wantRotation = math.deg(math.atan2(direction.Y, direction.X)) - 90
			worstAim = math.max(worstAim, math.abs((pointerArrow.Rotation - wantRotation + 180) % 360 - 180))
		end
	end
	local function sampleIndicator()
		if not (head and head.Parent and npc.Parent) then
			finished = true
			return
		end
		local top = head.Position + Vector3.new(0, head.Size.Y / 2 + indicatorSpec.GapStuds, 0)
		local viewSize = camera.ViewportSize
		local point = camera:WorldToViewportPoint(top)
		local onScreen = point.Z > 0
			and point.X >= 0
			and point.X <= viewSize.X
			and point.Y >= 0
			and point.Y <= viewSize.Y
		if frame.Visible ~= onScreen or pointer.Visible == onScreen then
			wrongVisible += 1
		end
		if onScreen then
			local tip = Vector2.new(frame.Position.X.Offset, frame.Position.Y.Offset)
			local tipError = (tip - Vector2.new(point.X, point.Y)).Magnitude
			table.insert(errors, tipError)
			tipMin, tipMax = tipMin:Min(tip), tipMax:Max(tip)
			if (camera.CFrame.Position - top).Magnitude >= indicatorSpec.FarDistance then
				table.insert(farErrors, tipError)
			end
		elseif pointer.Visible then
			samplePointer(top)
		end
		local farWanted = math.ceil(indicatorSpec.Samples / #indicatorSpec.CameraDistances)
		if phase == "OnScreen" and #errors >= indicatorSpec.Samples and #farErrors >= farWanted then
			startPhase("InFront")
		elseif phase == "InFront" and inFrontSamples >= indicatorSpec.Samples then
			startPhase("Behind")
		elseif phase == "Behind" and behindSamples >= indicatorSpec.Samples then
			finished = true
		end
	end
	local function guarded(step)
		return function()
			if finished then
				return
			end
			local ok, err = pcall(step)
			if not ok then
				finished, sampleError = true, err
			end
		end
	end
	camera.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep(indicatorSpec.CameraStep, Enum.RenderPriority.Camera.Value + 1, guarded(aimCamera))
	RunService:BindToRenderStep(indicatorSpec.SampleStep, Enum.RenderPriority.Last.Value + 1, guarded(sampleIndicator))
	while not finished do
		if os.clock() >= phaseUntil then
			if phase == "Behind" then
				break
			end
			startPhase(phase == "OnScreen" and "InFront" or "Behind")
		end
		task.wait()
	end
	RunService:UnbindFromRenderStep(indicatorSpec.CameraStep)
	RunService:UnbindFromRenderStep(indicatorSpec.SampleStep)
	camera.CameraType = saved.CameraType
	camera.CameraSubject = saved.CameraSubject
	camera.CFrame = saved.CFrame
	camera.Focus = saved.Focus
	if sampleError then
		error(sampleError)
	end
	if #errors == 0 and offScreenSamples == 0 then
		stateMissing(
			res,
			"npc_indicator_visible_only_in_front",
			"auto_racing",
			"no sample before the enemy left or FrontWait"
		)
	else
		-- One sample may lag when the head crosses the camera plane
		check(res, "npc_indicator_visible_only_in_front", wrongVisible, "<= 1", wrongVisible <= 1)
	end
	if #errors == 0 then
		stateMissing(res, "npc_indicator_follows_head", "auto_racing", "head never on screen")
		stateMissing(res, "npc_indicator_follows_head_spread", "auto_racing", "head never on screen")
	else
		table.sort(errors)
		local median = errors[math.ceil(#errors / 2)]
		check(
			res,
			"npc_indicator_follows_head",
			median,
			("<= %d px"):format(indicatorSpec.PositionTolerance),
			median <= indicatorSpec.PositionTolerance
		)
		-- The frame itself moved across the screen: a frozen indicator cannot pass on a head held still
		local spread = math.max(tipMax.X - tipMin.X, tipMax.Y - tipMin.Y)
		check(
			res,
			"npc_indicator_follows_head_spread",
			spread,
			(">= %d px"):format(indicatorSpec.MinSpread),
			spread >= indicatorSpec.MinSpread
		)
	end
	if #farErrors == 0 then
		stateMissing(res, "npc_indicator_no_distance_limit", "auto_racing", "head never on screen from far away")
	else
		table.sort(farErrors)
		local farMedian = farErrors[math.ceil(#farErrors / 2)]
		check(
			res,
			"npc_indicator_no_distance_limit",
			farMedian,
			("<= %d px from %d studs"):format(indicatorSpec.PositionTolerance, indicatorSpec.FarDistance),
			farMedian <= indicatorSpec.PositionTolerance
		)
	end
	if inFrontSamples == 0 then
		stateMissing(res, "npc_pointer_head_in_front_outside_view", "auto_racing", "no such sample")
	else
		check(res, "npc_pointer_head_in_front_outside_view", inFrontSamples, ">= 1", true)
	end
	if behindSamples == 0 then
		stateMissing(res, "npc_pointer_head_behind_camera", "auto_racing", "no such sample")
	else
		check(res, "npc_pointer_head_behind_camera", behindSamples, ">= 1", true)
	end
	if offScreenSamples == 0 then
		local why = "head never off screen"
		stateMissing(res, "npc_pointer_text", "auto_racing", why)
		stateMissing(res, "npc_pointer_on_screen", "auto_racing", why)
		stateMissing(res, "npc_pointer_aims_at_enemy", "auto_racing", why)
	else
		check(res, "npc_pointer_text", pointerTextBad, 0, pointerTextBad == 0)
		local outside = pointerOutside + offMargin
		check(res, "npc_pointer_on_screen", outside, "0 outside the viewport or off the margin rectangle", outside == 0)
		check(
			res,
			"npc_pointer_aims_at_enemy",
			worstAim,
			("<= %d deg"):format(indicatorSpec.AimTolerance),
			worstAim <= indicatorSpec.AimTolerance
		)
	end
end

-- The two panels are mutually exclusive through the real mechanism the buttons use (Client/PanelSwitch).
function S.ui_panels(res)
	waitGuis()
	-- UiTest lives in StarterPlayerScripts.Client, next to the UI scripts and PanelSwitch
	local module = script.Parent.Parent:WaitForChild(UiSpec.PanelSwitch.Module, 5)
	check(res, "panel_switch_present", module ~= nil, true, module ~= nil and module:IsA("ModuleScript"))
	if not (module and module:IsA("ModuleScript")) then
		return
	end
	local ok, Switch = pcall(require, module)
	check(res, "panel_switch_loads", ok, true, ok and type(Switch) == "table" and type(Switch.Toggle) == "function")
	if not (ok and type(Switch) == "table" and type(Switch.Toggle) == "function") then
		return
	end
	local panels = allPanels()
	local restore = setPanels({})
	local function openSet()
		frames(2)
		local list = {}
		for _, p in panels do
			local o = findPath(p)
			if o and o.Visible then
				table.insert(list, p)
			end
		end
		return table.concat(list, ",")
	end
	for _, p in panels do
		check(
			res,
			"panel_registered_" .. p,
			UiSpec.PanelSwitch.Names[p] ~= nil,
			true,
			UiSpec.PanelSwitch.Names[p] ~= nil
		)
	end
	-- Open each panel in turn from every other open panel: exactly the newly opened one is visible. A panel with no
	-- PanelSwitch name (panel_registered_* failed above) can not be opened through the switch, so it is left out of
	-- these loops; it stays red on panel_registered_*.
	local registered = {}
	for _, p in panels do
		if UiSpec.PanelSwitch.Names[p] then
			table.insert(registered, p)
		end
	end
	-- 1267f95: a Sakura page (Team, Summon) switches under the UiTransition wash, and PanelSwitch ignores a second press
	-- within OPEN_GUARD (0.3 s) while it plays. A person presses again once the page shows, so wait for the wash to end.
	local function toggle(name)
		Switch.Toggle(name)
		local wash = playerGui:FindFirstChild(UiSpec.Team.Transition)
		local by = os.clock() + 3
		while wash and wash:GetAttribute("Playing") == true and os.clock() < by do
			task.wait(0.05)
		end
	end
	for _, a in registered do
		for _, b in registered do
			if a ~= b then
				setPanels({})
				toggle(UiSpec.PanelSwitch.Names[a])
				local afterA = openSet()
				check(res, "open_" .. a .. "_alone", afterA, a, afterA == a)
				toggle(UiSpec.PanelSwitch.Names[b])
				waitHidden({ findPath(a) }) -- a's close motion (design doc 4.20)
				local afterB = openSet()
				check(res, "open_" .. b .. "_closes_" .. a, afterB, b, afterB == b)
				toggle(UiSpec.PanelSwitch.Names[b])
				waitHidden({ findPath(b) })
				local afterToggle = openSet()
				check(res, "toggle_" .. b .. "_closes_it", afterToggle, "", afterToggle == "")
			end
		end
	end
	if type(Switch.Close) == "function" then
		for _, p in registered do
			setPanels({})
			Switch.Toggle(UiSpec.PanelSwitch.Names[p])
			Switch.Close(UiSpec.PanelSwitch.Names[p])
			local closing = findPath(p)
			waitHidden(closing and { closing } or {})
			local after = openSet()
			check(res, "close_" .. p, after, "", after == "")
		end
		-- UI audit A29: one close preset for every panel, also those with a layout UIScale (they used to close at once):
		-- still Visible when Close returns, hidden within Waits.PanelClose, scale handle back at rest. Reduced: at once.
		if not (GuiService.ReducedMotionEnabled or player:GetAttribute("ReduceEffects") == true) then
			for _, p in registered do
				setPanels({ p })
				local panel = findPath(p)
				Switch.Close(UiSpec.PanelSwitch.Names[p])
				local stayed = panel.Visible
				local started = os.clock()
				waitHidden({ panel })
				local took = os.clock() - started
				local k = panel:FindFirstChild("MotionK")
				check(
					res,
					"close_motion_" .. p,
					("stayed=%s took=%.3f hidden=%s k=%s"):format(
						tostring(stayed),
						took,
						tostring(not panel.Visible),
						tostring(k and k.Value)
					),
					"stayed, hidden within " .. UiSpec.Waits.PanelClose .. " s, k at 1",
					stayed and not panel.Visible and (k == nil or math.abs(k.Value - 1) <= 1e-3)
				)
			end
		end
	end

	-- UiSpec.PanelDimmers (owner 2026-10-20, HUD_LAYOUT_SPEC section 6; design doc 4.42 "Overlap and dim", owner
	-- 2026-11-12): ONE world dim ScreenGui below the HUD, enabled while any panel or popup is open, at 35% black; no
	-- full-screen dark frame over the HUD; persistent controls stay drawn and pressable.
	local cfgDim = UiSpec.PanelDimmers
	setPanels({})
	local function waitUntil(cond)
		local deadline = os.clock() + UiSpec.HiddenWhilePanelOpenWait
		repeat
			frames(1)
		until cond() or os.clock() >= deadline
		return cond()
	end
	waitUntil(function()
		return playerGui:FindFirstChild(cfgDim.Gui) ~= nil
	end)
	local dimGui = playerGui:FindFirstChild(cfgDim.Gui)
	local dimFrame = findPath(cfgDim.Frame)
	check(
		res,
		"panel_dim_gui_present",
		dimGui and dimGui.ClassName or "missing",
		"ScreenGui",
		dimGui ~= nil and dimGui:IsA("ScreenGui")
	)
	check(
		res,
		"panel_dim_frame_present",
		dimFrame and dimFrame.ClassName or "missing",
		"Frame",
		dimFrame ~= nil and dimFrame:IsA("Frame")
	)
	local isDimGui = dimGui ~= nil and dimGui:IsA("ScreenGui")
	local function dimShown()
		return isDimGui and dimGui.Enabled and dimFrame ~= nil and dimFrame:IsA("GuiObject") and dimFrame.Visible
	end
	local function dimState()
		return isDimGui
				and ("Enabled=%s Dim Visible=%s"):format(
					tostring(dimGui.Enabled),
					tostring(dimFrame ~= nil and dimFrame.Visible)
				)
			or "no " .. cfgDim.Gui
	end
	if isDimGui then
		local restOff = waitUntil(function()
			return not dimGui.Enabled
		end)
		check(res, "panel_dim_disabled_at_rest", dimGui.Enabled, false, restOff)
		check(res, "panel_dim_ignores_inset", dimGui.IgnoreGuiInset, true, dimGui.IgnoreGuiInset == true)
		check(
			res,
			"panel_dim_display_order",
			dimGui.DisplayOrder,
			cfgDim.DisplayOrder,
			dimGui.DisplayOrder == cfgDim.DisplayOrder
		)
		for _, hudName in cfgDim.Below do
			local hud = playerGui:FindFirstChild(hudName)
			local order = hud and hud:IsA("ScreenGui") and hud.DisplayOrder or nil
			check(
				res,
				"panel_dim_below_" .. hudName,
				order or "missing",
				"> " .. tostring(dimGui.DisplayOrder),
				order ~= nil and order > dimGui.DisplayOrder
			)
		end
	end
	if dimFrame and dimFrame:IsA("GuiObject") then
		check(
			res,
			"panel_dim_non_interactive",
			("Active=%s Selectable=%s"):format(tostring(dimFrame.Active), tostring(dimFrame.Selectable)),
			"Active=false Selectable=false",
			not dimFrame.Active and not dimFrame.Selectable
		)
		local full = dimFrame.Size.X.Scale >= 1 and dimFrame.Size.Y.Scale >= 1 and dimFrame.Visible
		check(res, "panel_dim_full_screen", tostring(dimFrame.Size), "{1, 0}, {1, 0}", full)
	end
	local retired = {}
	for _, path in cfgDim.Retired do
		if findPath(path) then
			table.insert(retired, path)
		end
	end
	checkList(res, "panel_dim_old_veils_removed", retired)

	local dynamicPersistent = {}
	for _, rootPath in cfgDim.DynamicPersistentRoots do
		local root = findPath(rootPath)
		if root then
			for _, descendant in root:GetDescendants() do
				if descendant:IsA("GuiButton") and effectivelyVisible(descendant) then
					table.insert(dynamicPersistent, pathOf(descendant))
				end
			end
		end
	end
	local persistentPaths = {}
	for _, path in cfgDim.PersistentButtons do
		table.insert(persistentPaths, path)
	end
	for _, path in dynamicPersistent do
		table.insert(persistentPaths, path)
	end
	-- The lowest HUD DisplayOrder: a full-screen dark frame at or above it would be drawn over the HUD.
	local hudFloor = math.huge
	for _, hudName in cfgDim.Below do
		local hud = playerGui:FindFirstChild(hudName)
		if hud and hud:IsA("ScreenGui") then
			hudFloor = math.min(hudFloor, hud.DisplayOrder)
		end
	end
	local function darkVeils()
		local vp = viewport()
		local area = math.max(1, vp.X * vp.Y)
		local found = {}
		for _, g in playerGui:GetChildren() do
			if
				g:IsA("ScreenGui")
				and g.Enabled
				and g.Name ~= cfgDim.Gui
				and not cfgDim.VeilExempt[g.Name]
				and g.DisplayOrder >= hudFloor
			then
				for _, d in g:GetDescendants() do
					if
						d:IsA("GuiObject")
						and effectivelyVisible(d)
						and d.BackgroundTransparency < cfgDim.Veil.MaxTransparency
					then
						local cover = math.min(d.AbsoluteSize.X, vp.X) * math.min(d.AbsoluteSize.Y, vp.Y) / area
						if cover >= cfgDim.Veil.MinCoverage then
							table.insert(found, pathOf(d))
						end
					end
				end
			end
		end
		return found
	end
	for i, panelPath in registered do
		setPanels({ panelPath })
		frames(2)
		if isDimGui and UiSpec.HudHiddenPanels[panelPath] then
			check(res, "panel_dim_enabled_while_" .. panelPath, "exempt", "exempt (HUD hidden by the page)", true)
		elseif isDimGui then
			local on = waitUntil(dimShown)
			check(res, "panel_dim_enabled_while_" .. panelPath, dimState(), "Enabled, Dim shown", on)
		end
		-- Design doc 4.42 (owner 2026-11-12): 35% black while a panel is open (proposed; float32 rounding inside the slack)
		if i == 1 and dimFrame and dimFrame:IsA("GuiObject") then
			local t = dimFrame.BackgroundTransparency
			check(
				res,
				"panel_dim_transparency",
				t,
				("%.2f +- %.2f"):format(cfgDim.Transparency, cfgDim.TransparencySlack),
				math.abs(t - cfgDim.Transparency) <= cfgDim.TransparencySlack + 1e-6
			)
		end
		checkList(res, "no_dark_veil_over_hud_while_" .. panelPath, darkVeils())
		-- A full-screen overlay (UiSpec.FullScreenPanels) need not leave the HUD entries drawn or clickable
		local overlay = UiSpec.FullScreenPanels[panelPath]
		for _, buttonPath in if overlay then persistentPaths else {} do
			for _, rule in { "persistent_button_visible_", "persistent_button_clickable_" } do
				check(res, rule .. buttonPath .. "_while_" .. panelPath, "exempt", "exempt (full-screen overlay)", true)
			end
		end
		for _, buttonPath in if overlay then {} else persistentPaths do
			-- (UiSpec.HiddenWhilePanelOpen "phone_band": this entry hides by rule at a live phone-band viewport)
			if hiddenByPanel(buttonPath, { panelPath }, viewport()) then
				continue
			end
			local button = findPath(buttonPath)
			check(
				res,
				"persistent_button_visible_" .. buttonPath .. "_while_" .. panelPath,
				button and effectivelyVisible(button),
				true,
				button ~= nil and button:IsA("GuiButton") and effectivelyVisible(button)
			)
			if button and button:IsA("GuiButton") and effectivelyVisible(button) then
				-- HUD_LAYOUT_SPEC section 6: the HUD entries stay clickable over the world dim and any panel backdrop
				local top = topAt(centre(realRect(button)))
				local onTop = top ~= nil and (top == button or button:IsAncestorOf(top))
				check(
					res,
					"persistent_button_clickable_" .. buttonPath .. "_while_" .. panelPath,
					top and pathOf(top) or "nothing",
					buttonPath,
					onTop
				)
			end
		end
	end
	-- Panel A open, then B: the world dim stays enabled through the switch, never off in between
	for i, b in registered do
		local a = registered[(i - 2) % #registered + 1]
		if a ~= b and isDimGui and (UiSpec.HudHiddenPanels[a] or UiSpec.HudHiddenPanels[b]) then
			check(res, "panel_dim_no_flash_" .. a .. "_to_" .. b, "exempt", "exempt (HUD hidden by the page)", true)
		elseif a ~= b and isDimGui then
			setPanels({ a })
			waitUntil(dimShown)
			local gaps = 0
			Switch.Toggle(UiSpec.PanelSwitch.Names[b])
			local deadline = os.clock() + UiSpec.Waits.PanelMotion + 0.1
			repeat
				if not dimShown() then
					gaps += 1
				end
				frames(1)
			until os.clock() >= deadline
			check(
				res,
				"panel_dim_no_flash_" .. a .. "_to_" .. b,
				("off samples=%d"):format(gaps),
				"off samples=0",
				gaps == 0
			)
		end
	end
	setPanels({})
	if isDimGui then
		local off = waitUntil(function()
			return not dimGui.Enabled
		end)
		check(res, "panel_dim_disabled_after_close", dimGui.Enabled, false, off)
	end

	-- UiSpec.HiddenWhilePanelOpen: each declared element really is hidden while a panel that hides it is open (the
	-- overlap lists leave it out then), and shown again once no panel is open. ProgressionUi polls every 0.25 s, so
	-- each state is waited for (UiSpec.HiddenWhilePanelOpenWait). The compact roll is also checked during a playing
	-- roll by ui_toast (it hides under every panel, owner 2026-10-28).
	local function waitFor(cond)
		local deadline = os.clock() + UiSpec.HiddenWhilePanelOpenWait
		repeat
			frames(1)
		until cond() or os.clock() > deadline
		return cond()
	end
	local elems = {}
	for path in UiSpec.HiddenWhilePanelOpen do
		table.insert(elems, path)
	end
	table.sort(elems)
	setPanels({})
	local shownAtRest = {}
	waitFor(function()
		for _, path in elems do
			local o = findPath(path)
			if o and o:IsA("GuiObject") and path ~= "RollToast/Toast" and not effectivelyVisible(o) then
				return false
			end
		end
		return true
	end)
	for _, path in elems do
		local o = findPath(path)
		shownAtRest[path] = o ~= nil and o:IsA("GuiObject") and effectivelyVisible(o)
		check(res, "hidden_rule_element_present_" .. path, o ~= nil, true, o ~= nil and o:IsA("GuiObject"))
	end
	for _, panelPath in panels do
		setPanels({ panelPath })
		local function wantHidden(path)
			return UiSpec.HudHiddenPanels[panelPath] ~= nil or hiddenByPanel(path, { panelPath }, viewport())
		end
		waitFor(function()
			for _, path in elems do
				local o = findPath(path)
				if o and o:IsA("GuiObject") and wantHidden(path) and effectivelyVisible(o) then
					return false
				end
			end
			return true
		end)
		for _, path in elems do
			local o = findPath(path)
			if o and o:IsA("GuiObject") then
				local shown = effectivelyVisible(o)
				if wantHidden(path) then
					check(res, "hidden_while_open_" .. path .. "_" .. panelPath, shown, false, not shown)
				elseif shownAtRest[path] then
					check(res, "still_shown_while_open_" .. path .. "_" .. panelPath, shown, true, shown)
				end
			end
		end
	end
	restore()
end

-- An emphasized roll (RollResult 5th argument true; docs/ROLL_ANIMATION_SPEC.md): the view switches to Enlarged
-- at PopIn, the roll plays on the enlarged card at its contract size, the view goes back to Compact (closed, blur
-- off) after Exit because the player did not open it, and the roll is announced to everyone in RBXGeneral.
-- ServerSetup emphasized_next makes the next roll emphasized ('[UITEST] WAIT emphasized_roll').
function S.ui_roll_emphasized(res)
	waitGuis()
	if attr("AutoRoll") ~= true then
		stateMissing(res, "autoroll_on_for_emphasized", "auto_roll_on", "AutoRoll is " .. tostring(attr("AutoRoll")))
		return
	end
	local restore = setPanels({})
	local function find()
		for i = #events.recs, 1, -1 do
			if events.recs[i].ev.emphasized then
				return events.recs[i]
			end
		end
		return nil
	end
	local rec = find()
	if not rec then
		player:SetAttribute("UiTestWaiting", "emphasized_roll")
		task.spawn(UiScenarios.RequestSetup, "emphasized_next")
		print(
			("[UITEST] WAIT emphasized_roll up to %d s (run ServerSetup emphasized_next now)"):format(
				UiSpec.Waits.EmphasizedRoll
			)
		)
		local deadline = os.clock() + UiSpec.Waits.EmphasizedRoll
		while not rec and os.clock() < deadline do
			task.wait(0.1)
			rec = find()
		end
		player:SetAttribute("UiTestWaiting", nil)
	end
	if not rec then
		stateMissing(res, "emphasized_roll_received", "emphasized_next", "no RollResult with emphasized == true")
		restore()
		return
	end
	local ev = rec.ev
	local spec = CharacterCatalog.Get(ev.id)
	local deadline = os.clock() + durationFor(rarityOf(ev.id), true) + 5
	while not rec.done and os.clock() < deadline do
		task.wait(0.1)
	end
	check(res, "emphasized_roll_is_new", ev.isNew == true, true, ev.isNew == true)

	-- Switches to Enlarged at PopIn (already Enlarged when the enlarged card spins)
	local sp = rec.spin.Enlarged
	check(
		res,
		"emphasized_view_enlarged_at_popin",
		sp and tostring(sp.view) or "enlarged card never reached Spin",
		"Enlarged",
		sp ~= nil and sp.view == "Enlarged"
	)
	check(
		res,
		"emphasized_placeholder_hidden_in_switch",
		("%d of %d SWITCH frames"):format(rec.shown.switchPlaceholder, rec.shown.switchFrames),
		"0, at least 1 SWITCH frame",
		rec.shown.switchFrames > 0 and rec.shown.switchPlaceholder == 0
	)
	phaseChecks(res, rec, "Enlarged", "emphasized_")
	K.shownChecks(res, rec, "Enlarged", "emphasized_")
	local hold = rec.hold.Enlarged
	if hold then
		check(res, "emphasized_view_open_at_hold", hold.showcase, "open", hold.showcase == "open")
		check(res, "emphasized_blur_on_at_hold", hold.blur, "enabled", hold.blur == "enabled")
		check(res, "emphasized_compact_hidden", hold.toastShown, false, hold.toastShown == false)
		check(res, "emphasized_roll_id", tostring(hold.rollId), ev.id, hold.rollId == ev.id)
		checkList(res, "emphasized_card_matches_roll", settledProblems(rec, hold))
		enlargedLookChecks(res, "emphasized_", hold)
		check(
			res,
			"emphasized_card_at_contract_size",
			rstr(hold.real),
			rstr(hold.nominal),
			sameRect(hold.real, hold.nominal)
		)
	else
		check(res, "emphasized_card_sampled_at_hold", "no Hold on RollShowcase/Card", "Hold", false)
	end
	-- The enlarged card does not shrink at Exit (only the compact one does)
	local minExit = math.huge
	for _, s in rec.ratios do
		if s.phase == "Exit" then
			minExit = math.min(minExit, s.r)
		end
	end
	check(
		res,
		"emphasized_card_not_shrunk_on_exit",
		minExit == math.huge and "no Exit sample" or minExit,
		">= " .. (1 - UiSpec.RollAnim.SettledTolerance),
		minExit ~= math.huge and minExit >= 1 - UiSpec.RollAnim.SettledTolerance
	)
	-- Back to Compact SWITCH (+ grace) after Exit: view closed, blur off
	local after = rec.after
	check(
		res,
		"emphasized_back_to_compact",
		after and tostring(after.view) or "no sample after Idle",
		"Compact",
		after ~= nil and after.view == "Compact"
	)
	check(
		res,
		"emphasized_view_closed_after",
		after and after.showcase or "no sample after Idle",
		"closed",
		after ~= nil and after.showcase == "closed"
	)
	check(
		res,
		"emphasized_blur_off_after",
		after and after.blur or "no sample after Idle",
		"disabled",
		after ~= nil and after.blur == "disabled"
	)

	-- Global announcement: Remotes.RollAnnounce(userId, displayName, id, rolls) and the RBXGeneral system message
	local function findAnnounce()
		for _, a in events.announces do
			if a.id == ev.id and a.t >= ev.t - 1 and a.t <= ev.t + UiSpec.Waits.AnnounceWait then
				return a
			end
		end
		return nil
	end
	local wait = ev.t + UiSpec.Waits.AnnounceWait
	local ann = findAnnounce()
	while not ann and os.clock() < wait do
		task.wait(0.1)
		ann = findAnnounce()
	end
	check(res, "roll_announce_received", ann ~= nil, true, ann ~= nil)
	if not ann then
		restore()
		return
	end
	local wantRolls = type(ev.rolls) == "number" and ev.rolls or attr("Rolls")
	local argsOk = ann.userId == player.UserId
		and ann.displayName == player.DisplayName
		and ann.id == ev.id
		and ann.rolls == wantRolls
	check(
		res,
		"roll_announce_args",
		("%s,%s,%s,%s"):format(tostring(ann.userId), tostring(ann.displayName), tostring(ann.id), tostring(ann.rolls)),
		("%d,%s,%s,%s"):format(player.UserId, player.DisplayName, ev.id, tostring(wantRolls)),
		argsOk
	)
	local odds = HudFormat.Odds(spec and spec.Chance)
	local want = UiSpec.Announce.Format:format(
		player.DisplayName,
		spec and spec.Name or tostring(ev.id),
		odds,
		tonumber(ann.rolls) or 0
	)
	local function findChat()
		for _, m in events.chat do
			local plain = string.gsub(m.text or "", "<[^>]+>", "")
			if m.t >= ann.t - 0.5 and plain == want then
				return m
			end
		end
		return nil
	end
	local msg = findChat()
	wait = ann.t + UiSpec.Waits.AnnounceWait
	while not msg and os.clock() < wait do
		task.wait(0.1)
		msg = findChat()
	end
	local seen = {}
	for _, m in events.chat do
		if m.t >= ann.t - 0.5 then
			table.insert(seen, (string.gsub(m.text or "", "<[^>]+>", "")))
		end
	end
	check(
		res,
		"roll_announce_chat_message",
		msg and msg.text or (#seen > 0 and table.concat(seen, " | ") or "none"),
		want,
		msg ~= nil
	)
	if msg then
		check(
			res,
			"roll_announce_in_general_as_system",
			("%s system=%s"):format(msg.channel, tostring(msg.system)),
			UiSpec.Announce.Channel .. " system=true",
			msg.channel == UiSpec.Announce.Channel and msg.system == true
		)
	end
	restore()
end

-- Displayed odds (UiSpec.RollOdds): judges the two RollResults a roll_odds_* / weather_rain_roll fixture planted, the
-- compact one on RollToast/Toast and the emphasized one on RollShowcase/Card, from the samples SampleRoll took when
-- each card landed (Hold). Only reads; the fixture is the server's.
local function rollOddsFixture()
	local ok, fx = pcall(function()
		return HttpService:JSONDecode(attr(UiSpec.RollOdds.Attr))
	end)
	return (ok and type(fx) == "table" and UiSpec.RollOdds.Fixtures[fx.fixture]) and fx or nil
end

function K.rollOddsJudge(res)
	local cfg = UiSpec.RollOdds
	local fx = rollOddsFixture()
	if not fx then
		stateMissing(res, "roll_odds_fixture_present", "roll_odds_luck2", "no " .. cfg.Attr .. " attribute")
		return
	end
	local want = cfg.Fixtures[fx.fixture]
	local spec = CharacterCatalog.Get(fx.id)
	check(
		res,
		"roll_odds_fixture_car",
		("%s Chance=%s"):format(tostring(fx.id), tostring(spec and spec.Chance)),
		want.CatchAll and "the catch-all (Chance 1)" or "a catalog character with a Chance above 1",
		spec ~= nil and type(spec.Chance) == "number" and (spec.Chance == 1) == (want.CatchAll == true)
	)
	if not spec then
		return
	end
	local luckOk, luckLimit = fx.luck == want.Luck, tostring(want.Luck)
	if want.NoLuck then
		luckLimit = "nil (no 6th argument)"
	elseif want.ChanceTimes then
		local n = type(spec.Chance) == "number" and spec.Chance * want.ChanceTimes or nil
		luckOk, luckLimit = n ~= nil and fx.luck == n, tostring(n)
	elseif want.Event then
		-- Every other luck source is >= 1, so the luck of a roll during the event is at least the event's own
		local eventLuck = K.WeatherConfig.Events[want.Event].Luck
		luckOk, luckLimit = type(fx.luck) == "number" and fx.luck >= eventLuck, ">= " .. tostring(eventLuck)
	end
	check(res, "roll_odds_fixture_luck", fx.luck, luckLimit, luckOk)
	local wantText = oddsText(spec.Chance, fx.luck)

	local since = events.oddsFixtureAt or 0
	local function planted(emphasized)
		for i = #events.recs, 1, -1 do
			local ev = events.recs[i].ev
			-- The attribute's luck went through JSON: a fractional luck may differ in the last digits
			local sameLuck = ev.luck == fx.luck
				or (
					type(ev.luck) == "number"
					and type(fx.luck) == "number"
					and math.abs(ev.luck - fx.luck) <= 1e-6 * fx.luck
				)
			if ev.t >= since and ev.id == fx.id and ev.emphasized == emphasized and sameLuck then
				return events.recs[i]
			end
		end
		return nil
	end
	local deadline = os.clock() + cfg.Wait
	local views = { { Key = "Compact", Emphasized = false }, { Key = "Enlarged", Emphasized = true } }
	for _, view in views do
		local name = string.lower(view.Key)
		local rec = planted(view.Emphasized)
		while not (rec and (rec.hold[view.Key] or rec.done)) and os.clock() < deadline do
			task.wait(0.05)
			rec = planted(view.Emphasized)
		end
		check(
			res,
			"roll_odds_" .. name .. "_roll_received",
			rec and ("%s luck=%s"):format(tostring(rec.ev.id), tostring(rec.ev.luck)) or "none",
			("%s luck=%s emphasized=%s within %d s"):format(
				fx.id,
				tostring(fx.luck),
				tostring(view.Emphasized),
				cfg.Wait
			),
			rec ~= nil
		)
		local hold = rec and rec.hold[view.Key]
		check(res, "roll_odds_" .. name .. "_reached_hold", hold ~= nil, true, hold ~= nil)
		-- The fixture's precondition: no panel hid the roll (todo roll-odds-fixture-panels)
		if rec then
			local open = rec.ev.panelsOpen or {}
			checkList(res, "roll_odds_" .. name .. "_no_panel_open", open)
		end
		-- The odds shown belong to the character shown: its own model, ShownId the planted id
		if hold then
			checkList(res, "roll_odds_" .. name .. "_shows_rolled_model", hold.model)
			check(res, "roll_odds_" .. name .. "_shown_id", tostring(hold.shownId), fx.id, hold.shownId == fx.id)
		end
		if hold and view.Key == "Compact" then
			check(
				res,
				"roll_odds_compact_odds",
				hold.odds.text,
				wantText,
				hold.odds.text == wantText and hold.odds.shown == true
			)
		elseif hold then
			check(
				res,
				"roll_odds_enlarged_result_odds",
				hold.resultOdds.text,
				wantText,
				hold.resultOdds.text == wantText and hold.resultOdds.shown == true
			)
			check(res, "roll_odds_enlarged_odds_alias", hold.odds.text, wantText, hold.odds.text == wantText)
		end
	end
end

-- Judges the planted rolls, then puts back the panels the fixture closed (Init closes them when it is planted).
local function rollOddsChecks(res)
	if not events.oddsRestore and rollOddsFixture() then
		events.oddsRestore = setPanels({}) -- the harness started after the fixture: close them now
	end
	K.rollOddsJudge(res)
	local restore, deadline = events.oddsRestore, os.clock() + 5
	while restore == true and os.clock() < deadline do -- Init's close is still settling
		task.wait(0.05)
		restore = events.oddsRestore
	end
	events.oddsRestore = nil
	if type(restore) == "function" then
		restore()
	end
end

-- Runs only through UiSpec.Progression.FixtureChecks (UiTestScenario), after a roll_odds_* fixture.
function S.ui_roll_odds(res)
	waitGuis()
	rollOddsChecks(res)
end

-- Progression scenarios reuse the same geometry provider and limits as the existing suite.
local Progression = require(script.Parent.UiProgression)
local progressionChecks = Progression.Build({
	check = check,
	find = findPath,
	frames = frames,
	text = allText,
	visible = effectivelyVisible,
	provider = provider,
	rect = realRect,
	contains = contains,
	intersects = intersects,
	rstr = rstr,
	setPanels = setPanels,
	top = topAt,
	centre = centre,
	player = player,
	rollOddsFixture = rollOddsFixture,
	rollOdds = rollOddsChecks,
})
for name, fn in progressionChecks do
	S[name] = fn
end

local function copyChecksExcept(into, from, excluded)
	for _, record in from.checks do
		if not excluded[record.name] then
			table.insert(into.checks, record)
			if not record.pass then
				into.pass = false
			end
		end
	end
end

local progressionUpgrades = S.ui_upgrades
S.ui_upgrades = function(res)
	local legacy = newResult("ui_upgrades_current_entry")
	progressionUpgrades(legacy)
	copyChecksExcept(res, legacy, {
		upgrade_badge_present = true,
		upgrade_badge_visible_with_buyable = true,
		upgrade_badge_server_count = true,
	})
	local badge = findPath(UiSpec.Progression.UpgradeBadge)
	local count = player:GetAttribute("UpgradesBuyable") or 0
	check(
		res,
		"upgrade_badge_present",
		badge and badge.ClassName or "missing",
		"TextLabel",
		badge ~= nil and badge:IsA("TextLabel")
	)
	if badge and badge:IsA("TextLabel") then
		check(res, "upgrade_badge_visible_with_buyable", badge.Visible, count > 0, badge.Visible == (count > 0))
		if count > 0 then
			check(res, "upgrade_badge_server_count", badge.Text, tostring(count), badge.Text == tostring(count))
		end
	end
end

local progressionHud = S.ui_progression_hud
S.ui_progression_hud = function(res)
	local legacy = newResult("ui_progression_hud_current_entry")
	progressionHud(legacy)
	copyChecksExcept(res, legacy, {
		upgrade_button_width = true,
		upgrade_button_height = true,
		upgrade_button_top = true,
		upgrade_button_right = true,
		upgrade_button_present = true,
	})
	local entry = findPath(UiSpec.Progression.UpgradeEntry)
	check(
		res,
		"upgrade_entry_present_in_hud_chrome",
		entry and pathOf(entry) or "missing",
		UiSpec.Progression.UpgradeEntry,
		entry ~= nil and entry:IsA("GuiButton")
	)
end

-- Duel UI and Rebirth panel scenarios (their own modules, same helpers).
for name, fn in UiDuel.Build() do
	S[name] = fn
end
for name, fn in
	require(script.Parent.UiRunVisual).Build({
		check = check,
		checkList = checkList,
		stateMissing = stateMissing,
		renderFrame = renderFrame,
		stepsOff = K.stepsOff,
	})
do
	S[name] = fn
end
local extras = UiBoostsRebirth.Build({
	requestSetup = UiScenarios.RequestSetup,
	check = check,
	checkList = checkList,
	find = findPath,
	visible = effectivelyVisible,
	setPanels = setPanels,
	player = player,
	pathOf = pathOf,
	render = renderFrame,
	provider = provider,
	viewports = UiSpec.Viewports,
	contains = contains,
	intersects = intersects,
	rstr = rstr,
})
for name, fn in extras.Scenarios do
	S[name] = fn
end
-- Shop and Market (UiShopMarket): what they show, their geometry at every viewport, and the click post-conditions.
local shopMarket = UiShopMarket.Build({
	check = check,
	checkList = checkList,
	find = findPath,
	visible = effectivelyVisible,
	setPanels = setPanels,
	player = player,
	pathOf = pathOf,
	render = renderFrame,
	frames = frames,
	provider = provider,
	viewports = UiSpec.Viewports,
	contains = contains,
	intersects = intersects,
	rstr = rstr,
	realRect = realRect,
	topAt = topAt,
	allText = allText,
	viewport = viewport,
})
for name, fn in shopMarket.Scenarios do
	S[name] = fn
end
local contracts = require(script.Parent.UiContracts).Build({
	check = check,
	checkList = checkList,
	find = findPath,
	visible = effectivelyVisible,
	setPanels = setPanels,
	player = player,
	pathOf = pathOf,
	frames = frames,
	allText = allText,
	realRect = realRect,
	topAt = topAt,
	geometry = shopMarket.Geometry,
	switch = require(script.Parent.Parent.PanelSwitch),
})
for name, fn in contracts.Scenarios do
	S[name] = fn
end
-- The race progress map on a fresh Hud.Build in an isolated container, never the live HUD (UiRaceProgressMap;
-- docs/RACE_PROGRESS_MAP_SPEC.md "Look"). Its checks are copied into this run's result (L20b: was reached by nothing).
S.ui_race_progress_map = function(res)
	local r = require(script.Parent.UiRaceProgressMap).Run()
	for _, c in r.checks do
		check(res, c.name, c.value, c.limit, c.pass)
	end
end

-- Motion, safe area and gamepad focus (docs/HUD_LAYOUT_SPEC.md section 7; UiSpec.Accessibility)
local access = require(script.Parent.UiAccessibility).Build({
	timeScale = K.timeScale,
	check = check,
	checkList = checkList,
	stateMissing = stateMissing,
	find = findPath,
	frames = frames,
	visible = effectivelyVisible,
	rect = realRect,
	clipped = clipped,
	contains = contains,
	R = R,
	rstr = rstr,
	pathOf = pathOf,
	waitGuis = waitGuis,
	panelSwitch = panelSwitch,
	setPanels = setPanels,
	player = player,
	playerGui = playerGui,
	events = events,
	rollCards = rollCards,
	partOf = partOf,
	phaseSeq = phaseSeq,
	animNum = animNum,
})
for name, fn in access.Scenarios do
	S[name] = fn
end

-- UI feedback (design doc 4.33): ui_feedback and the After conditions of the sound clicks. In K: the 200-local limit.
K.feedback = require(script.Parent.UiFeedbackChecks).Build({
	check = check,
	checkList = checkList,
	stateMissing = stateMissing,
	frames = frames,
	waitGuis = waitGuis,
	requestSetup = UiScenarios.RequestSetup,
	player = player,
	playerGui = playerGui,
})
for name, fn in K.feedback.Scenarios do
	S[name] = fn
end
for cond, fn in K.feedback.After do
	access.After[cond] = fn
end

-- Enemy showdown and Defeated Enemies (design doc 4.28, 4.29). No new local: the chunk is at the 200-local limit.
for name, fn in
	require(script.Parent.UiShowdown).Build({
		check = check,
		checkList = checkList,
		stateMissing = stateMissing,
		find = findPath,
		visible = effectivelyVisible,
		rect = realRect,
		pathOf = pathOf,
		swallows = swallows,
		waitGuis = waitGuis,
		setPanels = setPanels,
		requestSetup = UiScenarios.RequestSetup,
		player = player,
		playerGui = playerGui,
		tolerance = TOL,
	}).Scenarios
do
	S[name] = fn
end

-- Sidekick art wiring (design doc 4.36, 4.37). No new local: the chunk is at the 200-local limit.
K.sidekicks = require(script.Parent.UiSidekicks).Build({
	check = check,
	checkList = checkList,
	find = findPath,
	visible = effectivelyVisible,
	rect = realRect,
	topAt = topAt,
	pathOf = pathOf,
	waitGuis = waitGuis,
	setPanels = setPanels,
	player = player,
})
for name, fn in K.sidekicks.Scenarios do
	S[name] = fn
end
for cond, fn in K.sidekicks.After do
	access.After[cond] = fn
end
-- Backpack Relics tab (design doc 4.38).
K.relics = require(script.Parent.UiRelics).Build({
	check = check,
	checkList = checkList,
	find = findPath,
	visible = effectivelyVisible,
	rect = realRect,
	topAt = topAt,
	pathOf = pathOf,
	waitGuis = waitGuis,
	setPanels = setPanels,
	player = player,
})
for name, fn in K.relics.Scenarios do
	S[name] = fn
end
for cond, fn in K.relics.After do
	access.After[cond] = fn
end

-- Boss event UI (design doc 4.37). No new local: the chunk is at the 200-local limit.
K.boss = require(script.Parent.UiBossEvent).Build({
	check = check,
	checkList = checkList,
	find = findPath,
	visible = effectivelyVisible,
	rect = realRect,
	waitGuis = waitGuis,
	setPanels = setPanels,
	requestSetup = UiScenarios.RequestSetup,
	player = player,
	drawsAbove = K.drawsAbove,
	top = topAt,
	centre = centre,
})
for name, fn in K.boss.Scenarios do
	S[name] = fn
end
for cond, fn in K.boss.After do
	access.After[cond] = fn
end
K.bossVfx = require(script.Parent.UiBossVfx).Build({
	check = check,
	checkList = checkList,
	requestSetup = UiScenarios.RequestSetup,
	player = player,
})
for name, fn in K.bossVfx.Scenarios do
	S[name] = fn
end

K.bossPaid = require(script.Parent.UiBossPaid).Build({
	check = check,
	find = findPath,
	visible = effectivelyVisible,
	waitGuis = waitGuis,
	requestSetup = UiScenarios.RequestSetup,
})
for name, fn in K.bossPaid.Scenarios do
	S[name] = fn
end
for cond, fn in K.bossPaid.After do
	access.After[cond] = fn
end

K.bossPhase2 = require(script.Parent.UiBossPhase2).Build({
	check = check,
	checkList = checkList,
	find = findPath,
	visible = effectivelyVisible,
	rect = realRect,
	topAt = topAt,
	waitGuis = waitGuis,
	requestSetup = UiScenarios.RequestSetup,
	player = player,
})
for name, fn in K.bossPhase2.Scenarios do
	S[name] = fn
end
for cond, fn in K.bossPhase2.After do
	access.After[cond] = fn
end
-- The Team button and Team panel (UiTeam; design doc 4.40, owner 2026-11-12). No new local: K.team.
K.team = require(script.Parent.UiTeam).Build({
	check = check,
	checkList = checkList,
	find = findPath,
	visible = effectivelyVisible,
	rect = realRect,
	topAt = topAt,
	centre = centre,
	drawsAbove = K.drawsAbove,
	setPanels = setPanels,
	waitGuis = waitGuis,
	requestSetup = UiScenarios.RequestSetup,
	player = player,
})
for name, fn in K.team.Scenarios do
	S[name] = fn
end
-- ui_team judges a save past the roll tutorial whatever ran before it: AutoRoll on (Needs), at least one roll landed and
-- the AutoRollTutorial spotlight gone (BossEventUi tutorialActive), else the scenario reports the missing state.
K.teamScenario = S.ui_team
S.ui_team = function(res)
	local deadline = os.clock() + UiSpec.Accessibility.RollWait
	local function past()
		local tutorial = playerGui:FindFirstChild("AutoRollTutorial")
		return attr("NeedsStarter") ~= true
			and attr("AutoRoll") == true
			and (attr("Rolls") or 0) > 0
			and not (tutorial and tutorial.Enabled)
	end
	while not past() and os.clock() < deadline do
		task.wait(0.1)
	end
	if not past() then
		stateMissing(
			res,
			"team_save_past_roll_tutorial",
			"auto_roll_on",
			("NeedsStarter %s, AutoRoll %s, Rolls %s"):format(
				tostring(attr("NeedsStarter")),
				tostring(attr("AutoRoll")),
				tostring(attr("Rolls"))
			)
		)
		return
	end
	K.teamScenario(res)
end
for cond, fn in K.team.After do
	access.After[cond] = fn
end
-- The Elf Mage, the second boss (UiBossMage; design doc 4.37 "Second boss"). No new local: K.bossMage.
K.bossMage = require(script.Parent.UiBossMage).Build({
	check = check,
	checkList = checkList,
	find = findPath,
	visible = effectivelyVisible,
	rect = realRect,
	waitGuis = waitGuis,
	requestSetup = UiScenarios.RequestSetup,
	player = player,
})
for name, fn in K.bossMage.Scenarios do
	S[name] = fn
end
for cond, fn in K.bossMage.After do
	access.After[cond] = fn
end
-- The Golden King, the third boss (UiBossKing; design doc 4.37 "Third boss"). No new local: K.bossKing.
K.bossKing = require(script.Parent.UiBossKing).Build({
	check = check,
	checkList = checkList,
	find = findPath,
	visible = effectivelyVisible,
	rect = realRect,
	waitGuis = waitGuis,
	requestSetup = UiScenarios.RequestSetup,
	player = player,
})
for name, fn in K.bossKing.Scenarios do
	S[name] = fn
end
for cond, fn in K.bossKing.After do
	access.After[cond] = fn
end
-- The rework's impact layer and the event's lighter auras (UiBossImpact; BOSS_EVENT_SPEC "Animation rework"). No new local.
K.bossImpact = require(script.Parent.UiBossImpact).Build({
	check = check,
	checkList = checkList,
	requestSetup = UiScenarios.RequestSetup,
	player = player,
})
for name, fn in K.bossImpact.Scenarios do
	S[name] = fn
end

K.sidekickFollow = require(script.Parent.UiSidekickFollow).Build({
	check = check,
	requestSetup = UiScenarios.RequestSetup,
	player = player,
})
for name, fn in K.sidekickFollow.Scenarios do
	S[name] = fn
end

K.lateModels = require(script.Parent.UiLateModels).Build({ check = check })
for name, fn in K.lateModels.Scenarios do
	S[name] = fn
end
K.world2 = require(script.Parent.UiWorld2).Build({ check = check })
for name, fn in K.world2.Scenarios do
	S[name] = fn
end
for cond, fn in K.world2.After do
	access.After[cond] = fn
end

K.squad = require(script.Parent.UiSquad).Build({ check = check })
for name, fn in K.squad.Scenarios do
	S[name] = fn
end
K.fixHud = require(script.Parent.UiFixHud).Build({ check = check, setPanels = setPanels })
for name, fn in K.fixHud.Scenarios do
	S[name] = fn
end
K.ascension = require(script.Parent.UiAscension).Build({
	check = check,
	setPanels = setPanels,
	requestSetup = UiScenarios.RequestSetup,
})
for name, fn in K.ascension.Scenarios do
	S[name] = fn
end
for cond, fn in K.ascension.After do
	access.After[cond] = fn
end
K.ghostRace = require(script.Parent.UiGhostRace).Build({ check = check })
for name, fn in K.ghostRace.Scenarios do
	S[name] = fn
end
K.relayRun = require(script.Parent.UiRelayRun).Build({ check = check })
for name, fn in K.relayRun.Scenarios do
	S[name] = fn
end
K.relayLobby = require(script.Parent.UiRelayLobby).Build({ check = check, checkList = checkList })
for name, fn in K.relayLobby.Scenarios do
	S[name] = fn
end
K.stars = require(script.Parent.UiStars).Build({ check = check, setPanels = setPanels })
for name, fn in K.stars.Scenarios do
	S[name] = fn
end
K.pulseHold = require(script.Parent.UiPulseHold).Build({ check = check })
for name, fn in K.pulseHold.Scenarios do
	S[name] = fn
end
K.neonTrim = require(script.Parent.UiNeonTrim).Build({ check = check })
for name, fn in K.neonTrim.Scenarios do
	S[name] = fn
end

K.bossGate = require(script.Parent.UiBossGate).Build({ check = check, requestSetup = UiScenarios.RequestSetup })
for name, fn in K.bossGate.Scenarios do
	S[name] = fn
end
K.portalMotion = require(script.Parent.UiPortalMotion).Build({ check = check })
for name, fn in K.portalMotion.Scenarios do
	S[name] = fn
end
K.bossGuide = require(script.Parent.UiBossGuide).Build({ check = check })
for name, fn in K.bossGuide.Scenarios do
	S[name] = fn
end
for cond, fn in K.bossGuide.After do
	access.After[cond] = fn
end

K.sidekickAttack = require(script.Parent.UiSidekickAttack).Build({
	check = check,
	requestSetup = UiScenarios.RequestSetup,
	player = player,
})
for name, fn in K.sidekickAttack.Scenarios do
	S[name] = fn
end
K.sidekickTutorial = require(script.Parent.UiSidekickTutorial).Build({
	check = check,
	find = findPath,
	visible = effectivelyVisible,
	rect = realRect,
	topAt = topAt,
	waitGuis = waitGuis,
	requestSetup = UiScenarios.RequestSetup,
	player = player,
})
for name, fn in K.sidekickTutorial.Scenarios do
	S[name] = fn
end
for cond, fn in K.sidekickTutorial.After do
	access.After[cond] = fn
end
-- UI audit 2026-11-29 (UiAuditUi; findings U01-U21). Names go before ui_roll_emphasized, which stays last.
K.audit = require(script.Parent.UiAuditUi).Build({
	check = check,
	checkList = checkList,
	find = findPath,
	visible = effectivelyVisible,
	rect = realRect,
	intersects = intersects,
	rstr = rstr,
	pathOf = pathOf,
	frames = frames,
	waitGuis = waitGuis,
	setPanels = setPanels,
	requestSetup = UiScenarios.RequestSetup,
	switch = require(script.Parent.Parent.PanelSwitch),
	player = player,
	playerGui = playerGui,
})
for name, fn in K.audit.Scenarios do
	S[name] = fn
end
for cond, fn in K.audit.After do
	access.After[cond] = fn
end
for _, name in K.audit.Names do
	table.insert(UiScenarios.Names, #UiScenarios.Names, name)
end
-- Lifecycle audit 2026-11-29, client findings LC-11 / LC-12 (LifecycleUiAuditTests). Its scenario fills its own result:
-- its checks are copied into the harness's. Name before ui_roll_emphasized, which stays last.
K.lifecycleUi = require(script.Parent.LifecycleUiAuditTests).Build({
	check = check,
	find = findPath,
	player = player,
	requestSetup = UiScenarios.RequestSetup,
})
for name, fn in K.lifecycleUi.Scenarios do
	S[name] = function(res)
		local own = fn(res)
		if type(own) == "table" and own ~= res then
			for _, record in own.checks or {} do
				table.insert(res.checks, record)
				if not record.pass then
					res.pass = false
				end
			end
		end
	end
	table.insert(UiScenarios.Names, #UiScenarios.Names, name)
end
for cond, fn in K.lifecycleUi.After do
	access.After[cond] = fn
end
UiScenarios.Needs.ui_runner_view_isolates_bad_rig = { "auto_racing" }
-- Audio settings (UiAudioSettings; design doc 4.58, AUDIO_SPEC 6, HUD_LAYOUT_SPEC 4 AUDIO tab). Names before
-- ui_roll_emphasized, which stays last.
K.audio = require(script.Parent.UiAudioSettings).Build({
	check = check,
	find = findPath,
	visible = effectivelyVisible,
	frames = frames,
})
for name, fn in K.audio.Scenarios do
	S[name] = fn
end
for cond, fn in K.audio.After do
	access.After[cond] = fn
end
for _, name in K.audio.Names do
	table.insert(UiScenarios.Names, #UiScenarios.Names, name)
end
-- Performance audit 2026-11-29 (UiPerfAuditUi; PERF-01, 07, 08, 09). Names go before ui_roll_emphasized, which stays last.
K.perf = require(script.Parent.UiPerfAuditUi).Build({ check = check })
for name, fn in K.perf.Scenarios do
	S[name] = fn
end
for _, name in K.perf.Names do
	table.insert(UiScenarios.Names, #UiScenarios.Names, name)
end
for cond, fn in K.perf.After do -- stream_hook_cheap_muted, mute_no_game_hook (the sound_off click)
	access.After[cond] = fn
end
-- docs/BUGS.md regression checks (goal leftovers, owner 2026-12-21): daily-status-never-clears, enemies-page-wrong-count
K.tagIn = require(script.Parent.UiTagIn).Build({ check = check })
for name, fn in K.tagIn.Scenarios do
	S[name] = fn
end
for _, name in K.tagIn.Names do
	table.insert(UiScenarios.Names, #UiScenarios.Names, name)
end
K.leftoverBugs = require(script.Parent.UiLeftoverBugs).Build({ check = check })
for name, fn in K.leftoverBugs.Scenarios do
	S[name] = fn
end
for _, name in K.leftoverBugs.Names do
	table.insert(UiScenarios.Names, #UiScenarios.Names, name)
end

-- bb96973 (D7): while this player's save is loading the guarded remotes answer false, "Data not loaded" and change
-- nothing; (D8) GetRollLuck answers nil and UseBoost "Please wait" to a second call inside their cooldowns (0.15 s and
-- 0.25 s). The cooldown pairs are sent at once, so they arrive well inside the window; one of each pair is refused.
S.ui_remote_guards = function(res)
	local remotes = ReplicatedStorage:WaitForChild("Remotes", 10)
	check(res, "remotes_folder", remotes ~= nil, true, remotes ~= nil)
	if not remotes then
		return
	end
	local function remote(name)
		-- the click spy renames the real one to UiTestOriginal_<name> while it is installed
		local rf = remotes:FindFirstChild("UiTestOriginal_" .. name) or remotes:FindFirstChild(name)
		return rf and rf:IsA("RemoteFunction") and rf or nil
	end
	local guarded = {
		{ "SetTeam", {} },
		{ "TeamQuickPick", {} },
		{ "QuestClaim", { false, "uitest_no_such_quest" } },
		{ "BuyUpgrade", { "uitest_no_such_tile" } },
		{ "MarketPurchase", { "Aura", "uitest_no_such_item" } },
		{ "MarketEquip", { "Aura", "uitest_no_such_item", 1 } },
	}
	local okSetup, err = UiScenarios.RequestSetup("data_loading")
	check(res, "setup_data_loading", okSetup and "ok" or tostring(err), "ok", okSetup == true)
	if okSetup then
		for _, case in guarded do
			local rf = remote(case[1])
			if not rf then
				check(res, "guard_" .. case[1] .. "_present", false, true, false)
				continue
			end
			local okCall, ok, message = pcall(rf.InvokeServer, rf, table.unpack(case[2]))
			local got = okCall and (tostring(ok) .. "," .. tostring(message)) or ("error " .. tostring(ok))
			check(
				res,
				"guard_" .. case[1] .. "_data_not_loaded",
				got,
				"false,Data not loaded",
				got == "false,Data not loaded"
			)
		end
	end
	pcall(
		ReplicatedStorage.UiTestSetupRequest.InvokeServer,
		ReplicatedStorage.UiTestSetupRequest,
		"restore:data_loading"
	)
	UiScenarios.Applied.data_loading = nil
	local deadline = os.clock() + UiScenarios.SETUP_WAIT
	while player:GetAttribute("DataLoaded") ~= true and os.clock() < deadline do
		task.wait(0.1)
	end
	check(
		res,
		"data_loaded_restored",
		player:GetAttribute("DataLoaded"),
		true,
		player:GetAttribute("DataLoaded") == true
	)

	-- both of a pair sent at once, after the previous calls' windows have passed
	local function pair(rf, ...)
		local args = table.pack(...)
		local out, done = {}, 0
		for i = 1, 2 do
			task.spawn(function()
				out[i] = table.pack(pcall(rf.InvokeServer, rf, table.unpack(args, 1, args.n)))
				done += 1
			end)
		end
		local stop = os.clock() + 10
		while done < 2 and os.clock() < stop do
			task.wait()
		end
		return out
	end
	local luck = remote("GetRollLuck")
	check(res, "luck_remote_present", luck ~= nil, true, luck ~= nil)
	if luck then
		task.wait(0.3)
		local out = pair(luck)
		local answered, refused = 0, 0
		for _, r in out do
			if r[1] and r[2] ~= nil then
				answered += 1
			elseif r[1] and r[2] == nil then
				refused += 1
			end
		end
		check(
			res,
			"luck_second_call_nil",
			("answered=%d nil=%d"):format(answered, refused),
			"answered=1 nil=1",
			answered == 1 and refused == 1
		)
	end
	local boost = remote("UseBoost")
	check(res, "boost_remote_present", boost ~= nil, true, boost ~= nil)
	if boost then
		task.wait(0.3)
		local out = pair(boost, "uitest_no_such_boost") -- an unknown id: nothing is used
		local waits = 0
		for _, r in out do
			if r[1] and r[2] == false and r[3] == "Please wait" then
				waits += 1
			end
		end
		check(res, "boost_second_call_please_wait", waits, 1, waits == 1)
	end
end

-- BoostDailyUi now owns Daily Rewards plus a reference-driven Daily/Weekly
-- quest browser; Backpack moved to RacerBackpack and its old Bag view is not a
-- valid contract anymore.
S.ui_daily_boosts = function(res)
	waitGuis()
	local cfg = UiSpec.DailyBoosts
	for _, part in
		{
			{ cfg.Panel, "Frame" },
			{ cfg.Title, "TextLabel" },
			{ cfg.Close, "TextButton" },
			{ cfg.Content, "ScrollingFrame" },
			{ cfg.QuestTabs, "Frame" },
			{ cfg.QuestDetail, "Frame" },
		}
	do
		local object = findPath(part[1])
		check(
			res,
			"daily_quests_part_" .. part[1],
			object and object.ClassName or "missing",
			part[2],
			object ~= nil and object:IsA(part[2])
		)
	end

	local restore = setPanels({})
	local switch = panelSwitch()
	if not (switch and type(switch.Action) == "function") then
		check(res, "daily_quests_action_available", false, true, false)
		restore()
		return
	end
	switch.Action("Quests")
	frames(2)
	local title = findPath(cfg.Title)
	local tabs = findPath(cfg.QuestTabs)
	local detail = findPath(cfg.QuestDetail)
	local content = findPath(cfg.Content)
	check(res, "quest_title", title and title.Text, cfg.QuestTitle, title ~= nil and title.Text == cfg.QuestTitle)
	check(res, "quest_tabs_visible", tabs and effectivelyVisible(tabs), true, tabs ~= nil and effectivelyVisible(tabs))
	for _, category in { "Daily", "Weekly" } do
		local tab = tabs and tabs:FindFirstChild(category)
		-- 408b545: the button's own Text is transparent and the AnimeCaption over it shows the same word, so allText
		-- read it twice ("DAILY DAILY"); judge the one visible label once.
		local label = tab and (tab:FindFirstChild("AnimeCaption") or tab)
		local shownText = label and label:IsA("GuiObject") and label.Visible and label.Text or nil
		check(
			res,
			"quest_tab_" .. string.lower(category),
			shownText or "missing",
			string.upper(category),
			tab ~= nil and tab:IsA("GuiButton") and shownText == string.upper(category)
		)
	end
	local rows = {}
	for _, quest in QuestConfig.Daily do
		local row = content and content:FindFirstChild(quest.Id)
		local claim = row and row:FindFirstChild("Claim")
		if not (row and row:IsA("TextButton") and claim and claim:IsA("TextButton")) then
			table.insert(rows, quest.Id .. ": missing TextButton row or Claim")
		end
	end
	checkList(res, "daily_quest_rows_and_claims", rows)
	if detail then
		local interactive = {}
		for _, descendant in detail:GetDescendants() do
			if
				descendant:IsA("GuiButton")
				or descendant:IsA("TextBox")
				or descendant:IsA("GuiObject") and descendant.Active
			then
				table.insert(interactive, pathOf(descendant))
			end
		end
		checkList(res, "quest_detail_read_only", interactive)
		-- Design doc 4.46: the panel unrolls from its centre and the detail card (right of centre) inks in once the
		-- paper reaches it, so its visibility is read once the open motion rests (4.20's open showed it at once).
		task.wait(UiSpec.Waits.PanelMotion)
		frames(1)
		local phone = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize.Y <= cfg.PhoneMaxHeight
		check(
			res,
			"quest_detail_phone_visibility",
			effectivelyVisible(detail),
			phone and false or true,
			effectivelyVisible(detail) == not phone
		)
	end
	restore()
end

-- The UiSpec.Clicks entries marked Manual (owner decision 2026-10-08), in order.
-- Panels only a server fixture opens (the duel_* fixtures fire Remotes.Duel at this client; nothing closes them
-- otherwise): closed locally through PanelSwitch after every scenario, click and full run, so no fixture leaves
-- one open for the next check (a left-over DuelUi InvitePanel was seen 2026-10-28). Fires nothing.
function UiScenarios.CloseFixturePanels()
	local switch = panelSwitch()
	for _, path in { UiSpec.Duel.Pick, UiSpec.Duel.Invite } do
		local object = findPath(path)
		local name = UiSpec.PanelSwitch.Names[path]
		if object and object:IsA("GuiObject") and object.Visible then
			if switch and name and type(switch.Close) == "function" then
				switch.Close(name)
			else
				object.Visible = false
			end
		end
	end
end

function UiScenarios.ManualClicks()
	local list = {}
	for _, c in UiSpec.Clicks do
		if c.Manual then
			table.insert(list, c)
		end
	end
	return list
end

-- The UiSpec.ManualScenarios entries ({ Name, Manual }), in order.
function UiScenarios.ManualScenarios()
	return UiSpec.ManualScenarios or {}
end

-- A run plays as a player with no gamepasses (UiTestSetup no_passes; RestoreSetups gives them back). Roll records from
-- before it may hold a pass owner's rolls, so the scenarios only judge the rolls after it. No scenario needs a pass.
function UiScenarios.PlayWithoutPasses()
	local ok, err = UiScenarios.RequestSetup("no_passes")
	if not ok then
		warn("[UITEST] no_passes setup failed, the run keeps this player's passes: " .. tostring(err))
	end
	table.clear(events.recs)
end

-- World 2's arrival welcome (Client/World2Welcome) opens on a save's first World 2 session, and a Studio test save is
-- welcomed every session: dismissed first, as a player does, so "rest" is the HUD. Local only, as its Close and OK.
-- ui_world2_welcome and the world2_welcome_* clicks open it again on purpose.
function UiScenarios.DismissWelcome()
	player:SetAttribute("World2WelcomeShow", nil)
end

-- The Daily Rewards popup (Client/BoostDailyUi) opens by itself once per UTC day while today's reward is unclaimed; it
-- counts as an open panel (docs/BUGS.md ui-harness-daily-popup). Closed before a run the way a player closes it
-- (PanelSwitch "Daily"). Its auto-open can be held for a long time (save not known, a new player's first run not over,
-- any panel or dimming popup open), so no wait is long enough (docs/BUGS.md ui-harness-daily-late-open): instead today's
-- auto-open is marked done on its ScreenGui (AutoShownDay, kept there so a UI test can set it), the state a player
-- reaches by closing it, so it cannot open in the middle of a scenario. "Daily" opens at once (no page wash), so the
-- auto-open marks the day and shows the popup in one step and none is ever half-way. Scenarios that check the Daily
-- view open it themselves (setPanels).
-- (No chunk-level local here: this chunk is at Luau's 200-local limit.)
function UiScenarios.DismissDaily()
	local gui = player:FindFirstChildOfClass("PlayerGui")
	local screen = gui and gui:FindFirstChild("DailyBoosts")
	local backdrop = screen and screen:FindFirstChild("ModalBackdrop")
	if not (backdrop and backdrop:IsA("GuiObject")) then
		return
	end
	-- Always, claimed or not: a later fixture that unclaims today (daily_unclaimed) must not re-arm the auto-open mid-run
	screen:SetAttribute("AutoShownDay", math.floor(os.time() / 86400))
	if backdrop.Visible then
		local switch = panelSwitch()
		if switch and type(switch.Close) == "function" then
			switch.Close("Daily")
		end
		waitHidden({ backdrop })
	end
end

function UiScenarios.Run(name)
	local res = newResult(name)
	local fn = S[name]
	if not fn then
		check(res, "scenario_exists", name, "known", false)
		return res
	end
	for _, id in UiScenarios.Needs[name] or {} do
		local ok, err = UiScenarios.RequestSetup(id)
		if not ok then
			res.setup_error = id .. ": " .. tostring(err) -- the scenario then reports state_missing:<id> itself
			-- audit 2026-11-29 T-13: a fixture that failed is a failed check, not only a field
			check(res, "setup_" .. id, tostring(err), "ok", false)
		end
	end
	-- audit 2026-11-29 T-12: an error in a scenario is a failed check and still runs the restore loop below.
	-- T-09: a scenario that recorded no check of its own (body skipped or emptied) fails.
	local before = #res.checks
	local ran, runErr = xpcall(fn, debug.traceback, res)
	-- ui_layout holds every pulse while it measures (UiMotion.HOLD_PULSES); an error mid-measure never leaves them held
	player:SetAttribute(K.UiMotion.HOLD_PULSES, nil)
	local own = #res.checks - before
	check(res, "scenario_ran", ran and "no error" or tostring(runErr), "no error", ran)
	check(res, "has_checks", own, ">= 1", own >= 1)
	for _, id in UiScenarios.Needs[name] or {} do
		local rf = ReplicatedStorage:FindFirstChild("UiTestSetupRequest")
		if FX.RESTORE_AFTER[id] and UiScenarios.Applied[id] and rf then
			pcall(rf.InvokeServer, rf, "restore:" .. id)
			UiScenarios.Applied[id] = nil
		end
	end
	for _, m in UiScenarios.ManualScenarios() do
		if m.Name == name then
			res.manual = m.Manual -- run by hand (UiSpec.ManualScenarios): same checks, marked as the manual one
		end
	end
	return res
end

---------------------------------------------------------------------------------------------------------------
-- Click protocol (see UiSpec.Clicks)

-- The click protocol's helpers live in one table: the chunk is at Luau's 200-local limit.
local Click = {}

function Click.readSpy()
	local folder = ReplicatedStorage:FindFirstChild("UiTestSpy")
	if not folder then
		return nil
	end
	local log = {}
	for name, raw in folder:GetAttributes() do
		-- Only the remote logs are JSON strings (progression_spy also sets the boolean ProgressionIntercepted)
		if type(raw) ~= "string" then
			continue
		end
		local ok, list = pcall(HttpService.JSONDecode, HttpService, raw)
		log[name] = {}
		if ok and type(list) == "table" then
			for _, entry in list do
				if entry.user == player.UserId then
					table.insert(log[name], entry.args or {})
				end
			end
		end
	end
	return log
end

function Click.attrSnapshot()
	local snap = {
		AutoRacing = attr("AutoRacing") == true,
		AutoRoll = attr("AutoRoll") == true,
		ReduceEffects = attr("ReduceEffects") == true,
		TopDownView = attr("TopDownView") == true,
		TrackCamera = attr("TrackCamera") ~= false, -- unset = ON (docs/CAMERA_SPEC.md)
		GhostRace = attr("GhostRace") ~= false, -- unset = ON (docs/GHOST_RACE_SPEC.md 7)
		EquippedCharacter = attr("EquippedCharacter"),
		StatPoints = attr("StatPoints") or 0,
		Checkpoint = attr("Checkpoint"), -- checkpoint_not_optimistic (was never captured: the check compared to nil)
		ProgressionMoney = player:FindFirstChild("leaderstats") and player.leaderstats.Money.Value,
		ProgressionOwned = player:FindFirstChild("Upgrades") and #player.Upgrades:GetChildren() or 0,
		-- The hex tree's zoom (UpgradeTreeView sets the RacerUpgrades attribute TreeZoom; tree_zoom_* clicks)
		TreeZoom = playerGui:FindFirstChild("RacerUpgrades") and playerGui.RacerUpgrades:GetAttribute("TreeZoom"),
	}
	for _, stat in GachaConfig.STATS do
		snap["Alloc_" .. stat] = attr("Alloc_" .. stat) or 0
	end
	extras.Snapshot(snap) -- shared progression/rebirth/daily attribute snapshot
	return snap
end

-- Shown to the player: visible and drawing something not faded out (the compact card has no text of its own).
function Click.shownNow(obj)
	return effectivelyVisible(obj) and drawsSomething(obj)
end

-- The compact card is fully popped in (its click point is on it) once it spins, lands or holds.
Click.POPPED = { Spin = true, Land = true, Hold = true }
function Click.poppedIn(obj)
	local phase = obj:GetAttribute("Phase")
	return phase == nil or Click.POPPED[phase] == true
end

-- Remotes fired between two spy readings, in order.
function Click.firedSince(preSpy)
	local fired = {}
	for name, list in Click.readSpy() or {} do
		local before = preSpy[name] and #preSpy[name] or 0
		for i = before + 1, #list do
			table.insert(fired, { name = name, args = list[i] })
		end
	end
	return fired
end

-- The PanelSwitch names of the declared panels this click opened: hidden before it, visible now (ClickRemotes).
function Click.openedPanels(prePanels)
	local opened = {}
	for _, p in allPanels() do
		local o = findPath(p)
		local name = UiSpec.PanelSwitch.Names[p]
		if name and prePanels[p] == false and o ~= nil and o.Visible then
			opened[name] = true
		end
	end
	return opened
end

-- A key press from UiSpec.Clicks (Key = "Escape", ...).
-- A LocalScript can not send a key (VirtualInputManager needs plugin security), so ui-tester presses it (KEY
-- protocol in UiSpec.Clicks). Prepare is honoured like a click (AttrIs / AttrNot / Showcase are required, Open /
-- Closed panels are set); the harness records the REAL InputBegan for that key, then checks Expect exactly: every
-- panel is as Expect.Panels says (the rest unchanged), the showcase is untouched unless Expect.Showcase says
-- otherwise, and exactly the Expect.Remote call (or none) went to the server.
function Click.runKey(spec, res)
	waitGuis()
	local prep = spec.Prepare or {}
	local index = table.find(UiSpec.Clicks, spec)
	local previous = index and index > 1 and ("click:" .. UiSpec.Clicks[index - 1].Id) or "none"
	for name, want in prep.AttrIs or {} do
		if attr(name) ~= want then
			stateMissing(
				res,
				"attribute_before_key_" .. name,
				previous,
				("%s is %s, want %s"):format(name, tostring(attr(name)), tostring(want))
			)
			return res
		end
	end
	for name, forbidden in prep.AttrNot or {} do
		if attr(name) == forbidden then
			stateMissing(
				res,
				"attribute_not_before_key_" .. name,
				previous,
				("%s is %s, must not be %s"):format(name, tostring(attr(name)), tostring(forbidden))
			)
			return res
		end
	end
	local preShowcase = showcaseState()
	if prep.Showcase ~= nil then
		local want = prep.Showcase and "open" or "closed"
		if preShowcase ~= want and not (want == "closed" and preShowcase == "missing") then
			stateMissing(res, "showcase_state_before_key", previous, "showcase is " .. preShowcase .. ", want " .. want)
			return res
		end
	end

	local restore = preparePanels(prep)
	frames(2)
	if prep.WaitSeconds then
		task.wait(prep.WaitSeconds)
	end
	-- The prepared panel really is open before the key (else the check below would prove nothing)
	for _, p in prep.Open or {} do
		local o = findPath(p)
		check(res, "prepared_open_" .. p, o and o.Visible, true, o ~= nil and o.Visible == true)
	end
	local preSpy = Click.readSpy()
	if not preSpy then
		stateMissing(res, "spy_installed", "spy", "ReplicatedStorage.UiTestSpy missing")
		restore()
		return res
	end
	local prePanels = {}
	for _, p in allPanels() do
		local o = findPath(p)
		prePanels[p] = o and o.Visible
	end

	local pressed, consumed = false, nil
	local conn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if not pressed and input.KeyCode.Name == spec.Key then
			pressed, consumed = true, gameProcessed
		end
	end)
	ReplicatedStorage:SetAttribute("UiTestClickDone", nil)
	player:SetAttribute("UiTestClickTarget", HttpService:JSONEncode({ id = spec.Id, key = spec.Key, done = spec.Id }))
	print("[UITEST] KEY " .. spec.Id .. " key=" .. spec.Key .. " done=" .. spec.Id)
	local deadline = os.clock() + UiSpec.Waits.ClickDone
	while ReplicatedStorage:GetAttribute("UiTestClickDone") ~= spec.Id and os.clock() < deadline do
		task.wait(0.05)
	end
	conn:Disconnect()
	player:SetAttribute("UiTestClickTarget", nil)
	local done = ReplicatedStorage:GetAttribute("UiTestClickDone") == spec.Id
	local menuOpen = GuiService.MenuIsOpen
	check(res, "key_performed", done, true, done)
	-- consumed = gameProcessedEvent (true when Roblox's own UI took the key); menu = GuiService.MenuIsOpen at the
	-- acknowledgement (ui-tester closes Roblox's menu before acknowledging). Both are info for a failing panel check.
	check(
		res,
		"key_pressed_" .. string.lower(spec.Key),
		pressed and ("pressed consumed=%s menu=%s"):format(tostring(consumed), tostring(menuOpen)) or "no InputBegan",
		"pressed",
		pressed
	)
	if not done then
		restore()
		return res
	end
	task.wait(UiSpec.Waits.ClickSettle)
	frames(2)

	local expect = spec.Expect
	for _, p in allPanels() do
		local o = findPath(p)
		local want = prePanels[p]
		if expect.Panels and expect.Panels[p] ~= nil then
			want = expect.Panels[p]
		end
		check(res, "panel_" .. p, o and o.Visible, want, o ~= nil and o.Visible == want)
	end
	local wantShowcase = preShowcase
	if expect.Showcase ~= nil then
		wantShowcase = expect.Showcase and "open" or "closed"
	end
	local nowShowcase = showcaseState()
	check(res, "showcase_after_key", nowShowcase, wantShowcase, nowShowcase == wantShowcase)
	-- a panel the key opened reports itself (PanelOpened, ANALYTICS_SPEC): that report is not the key's remote
	local fired = ClickRemotes.Split(Click.firedSince(preSpy), Click.openedPanels(prePanels))
	local names = {}
	for _, f in fired do
		table.insert(names, f.name)
	end
	local got = #names > 0 and table.concat(names, ",") or "nothing"
	if expect.Remote then
		check(
			res,
			"fires_" .. expect.Remote.Name,
			got,
			expect.Remote.Name,
			#fired == 1 and fired[1].name == expect.Remote.Name
		)
	else
		check(res, "fires_nothing", got, "nothing", #fired == 0)
	end
	-- Post-conditions of a key press (UiSpec.Clicks Key entries; gamepad ones come from UiAccessibility)
	for _, cond in expect.After or {} do
		if access.After[cond] then
			access.After[cond](res, { spec = spec })
		else
			check(res, "unknown_condition_" .. tostring(cond), cond, "known", false)
		end
	end
	restore()
	return res
end

function UiScenarios.RunClick(id)
	local spec = nil
	for _, c in UiSpec.Clicks do
		if c.Id == id then
			spec = c
		end
	end
	local res = newResult("click:" .. tostring(id))
	if not spec then
		check(res, "click_declared", id, "UiSpec.Clicks id", false)
		return res
	end
	if string.sub(id, 1, 15) == "effects_reduce_" then
		-- local only (never replicates): ui_reduce_effects_default no longer judges the low-end default after a choice
		Players.LocalPlayer:SetAttribute("UiTestEffectsChosen", true)
	end
	-- A MANUAL check (UiSpec.Clicks Manual) run by hand: same checks; the result says it is the manual one
	res.manual = spec.Manual
	if spec.Key then
		return Click.runKey(spec, res)
	end
	waitGuis()
	local prep = spec.Prepare or {}
	local index = table.find(UiSpec.Clicks, spec)
	local previous = index and index > 1 and ("click:" .. UiSpec.Clicks[index - 1].Id) or "none"

	-- Phone-only clicks (Prepare.PhoneOnly): the live game view must be phone height (UiSpec.PhoneMaxHeight)
	if prep.PhoneOnly and viewport().Y > UiSpec.PhoneMaxHeight then
		stateMissing(
			res,
			"phone_viewport_before_click",
			"phone_viewport",
			("viewport height %d > %d (resize the real game view, never emulate)"):format(
				viewport().Y,
				UiSpec.PhoneMaxHeight
			)
		)
		return res
	end
	-- Player attributes this click starts from (set by earlier clicks or ServerSetup, never forced here)
	for name, want in prep.AttrIs or {} do
		if attr(name) ~= want then
			stateMissing(
				res,
				"attribute_before_click_" .. name,
				previous,
				("%s is %s, want %s"):format(name, tostring(attr(name)), tostring(want))
			)
			return res
		end
	end
	for name, forbidden in prep.AttrNot or {} do
		if attr(name) == forbidden then
			stateMissing(
				res,
				"attribute_not_before_click_" .. name,
				previous,
				("%s is %s, must not be %s"):format(name, tostring(attr(name)), tostring(forbidden))
			)
			return res
		end
	end

	-- The showcase is never forced: it must already be in the state this click starts from
	local preShowcase = showcaseState()
	if prep.Showcase ~= nil then
		local want = prep.Showcase and "open" or "closed"
		-- A missing showcase gui counts as closed here (ui_showcase / ui_inventory fail on it)
		if preShowcase ~= want and not (want == "closed" and preShowcase == "missing") then
			stateMissing(
				res,
				"showcase_state_before_click",
				previous,
				"showcase is " .. preShowcase .. ", want " .. want
			)
			return res
		end
	end

	-- Resolve the target (tile tokens)
	local tileId = nil
	local path = spec.Path
	local team = K.teamIds()
	if string.find(path, "{discovered_unequipped}", 1, true) then
		-- not on the Team: the press adds a member; slot 1's tile is disabled (design doc 4.2, UI audit A14)
		for _, character in CharacterCatalog.All() do
			if not tileId and owned(character.Id) and not table.find(team, character.Id) then
				tileId = character.Id
			end
		end
		if not tileId then
			stateMissing(res, "target_tile", "index_states", "no owned catalog character off the Team")
			return res
		end
		path = string.gsub(path, "{discovered_unequipped}", tileId)
	elseif string.find(path, "{equipped}", 1, true) then
		-- a Team member: slot 1 is what EquippedCharacter names on foot (GachaService.Equip)
		if not (CharacterCatalog.Get(team[1]) and CharacterCatalog.Get(team[1]).Rollable) then
			stateMissing(res, "target_tile", "index_states", "Team slot 1 is " .. tostring(team[1]))
			return res
		end
		tileId = team[1]
		path = string.gsub(path, "{equipped}", tileId)
	end
	-- A bag tile's Entry (UiSpec.Backpack.EntryTokens) or the picker's first card: known only at the click.
	for token, source in UiSpec.Backpack.EntryTokens do
		if string.find(path, token, 1, true) then
			local entry = nil
			local deadline = os.clock() + UiScenarios.SETUP_WAIT
			repeat
				entry = source(player)
				if not entry then
					task.wait(0.1)
				end
			until entry or os.clock() > deadline
			if not entry then
				stateMissing(res, "target_entry", previous, "nothing for " .. token)
				return res
			end
			path = string.gsub(path, token, entry)
		end
	end
	local rowStat = spec.Gui == "RacerStats" and splitPath(path)[5] or nil
	-- A tree tile: RacerUpgrades Panel/Canvas/TreeWorld/<tile id> (scrolled into the canvas window below)
	local upgradeId = spec.Gui == "RacerUpgrades"
			and pathMatches(UiSpec.Progression.TreeWorld .. "/*", spec.Gui .. "/" .. path)
			and splitPath(path)[4]
		or nil
	-- Prepare.OpenFirst: the target only exists once its panel has opened and drawn (a bag tile named by its Entry).
	local earlyPanels = prep.OpenFirst and preparePanels(prep) or nil
	local button = findPath(spec.Gui .. "/" .. path)
	if prep.OpenFirst then
		local deadline = os.clock() + UiSpec.Waits.ClickSettle
		while not button and os.clock() < deadline do
			task.wait(0.05)
			button = findPath(spec.Gui .. "/" .. path)
		end
	end
	if not button and spec.Gui == UiSpec.Showcase.Gui and #splitPath(path) == 1 then
		local sg = playerGui:FindFirstChild(spec.Gui)
		button = sg and sg:FindFirstChild(path, true) -- the card may sit inside the backdrop
	end
	-- Prepare.PressFirst: the target may only exist once that popup has drawn (the Many confirmation's Confirm, a panel's
	-- red X): it is looked up again after the press.
	local lateTarget = button == nil and prep.PressFirst ~= nil
	if not lateTarget then
		check(res, "target_exists", spec.Gui .. "/" .. path, "present", button ~= nil)
	end
	if not button and not lateTarget then
		if earlyPanels then
			earlyPanels()
		end
		return res
	end

	-- Prepare panels and scroll
	-- Prepare.KeepPanels: the panels stay exactly as the previous click left them (no close / reopen, which would reset
	-- a view such as the Market detail pane) and are not restored; Prepare.LeavePanels: prepared as usual but left
	-- that way after the click, so the next KeepPanels click starts from it.
	local restorePanels = earlyPanels or prep.KeepPanels and function() end or preparePanels(prep)
	if prep.LeavePanels then
		restorePanels = function() end
	end
	local grid = upgradeId and findPath("RacerUpgrades/Panel/Canvas")
		or findPath("RacerIndex/Panel/Face/GridHost/Gallery")
	local savedCanvas = grid and grid.CanvasPosition
	local probe = nil
	frames(2)
	-- Opening a panel may re-render its view (the Backpack rebuilds its tiles on show): use the button there now
	if button and button.Parent == nil then
		button = findPath(spec.Gui .. "/" .. path) or button
	end
	if tileId and grid then
		local tile = findPath("RacerIndex/Panel/Face/GridHost/Gallery/" .. tileId)
		local rel = tile.AbsolutePosition.Y - grid.AbsolutePosition.Y + grid.CanvasPosition.Y
		grid.CanvasPosition = Vector2.new(0, math.max(0, rel - 8))
		frames(2)
	end
	if upgradeId and grid and grid:IsA("ScrollingFrame") then
		-- Pan the tree node to the middle of the window (clear of the chrome along the screen edges)
		local rel = button.AbsolutePosition - grid.AbsolutePosition + grid.CanvasPosition
		rel += button.AbsoluteSize / 2 - grid.AbsoluteSize / 2
		grid.CanvasPosition = Vector2.new(math.max(0, rel.X), math.max(0, rel.Y))
		frames(2)
	end
	-- Prepare.ScrollIntoView: the target's ScrollingFrame scrolled so the target is fully shown (put back after)
	local scroller = prep.ScrollIntoView and button and button:FindFirstAncestorWhichIsA("ScrollingFrame") or nil
	local savedScroll = scroller and scroller.CanvasPosition
	if scroller then
		local rel = button.AbsolutePosition - scroller.AbsolutePosition + scroller.CanvasPosition
		scroller.CanvasPosition = Vector2.new(math.max(0, rel.X - 8), math.max(0, rel.Y - 8))
		frames(2)
	end
	-- Prepare.SetText: typed / blanked texts (put back after)
	local savedTexts = {}
	for textPath, text in prep.SetText or {} do
		local o = findPath(textPath)
		if o and (o:IsA("TextBox") or o:IsA("TextLabel")) then
			table.insert(savedTexts, { o, o.Text })
			o.Text = text
		else
			check(res, "set_text_target_exists", textPath, "TextBox or TextLabel", false)
		end
	end
	-- Prepare.Before: a function run here, on this client (a client copy of a config, a watcher); what it returns runs at restore.
	local undoBefore = prep.Before and prep.Before() or nil
	local function restore()
		restorePanels()
		-- Prepare.EndPanels: the last click of a KeepPanels chain leaves exactly these panels open.
		if prep.EndPanels then
			applyPanelState(prep.EndPanels)
			frames(1)
		end
		if undoBefore then
			undoBefore()
			undoBefore = nil
		end
		if grid and savedCanvas then
			grid.CanvasPosition = savedCanvas
		end
		if scroller and savedScroll then
			scroller.CanvasPosition = savedScroll
		end
		for _, saved in savedTexts do
			saved[1].Text = saved[2]
		end
		table.clear(savedTexts)
		if probe then
			probe:Destroy()
			probe = nil
		end
	end
	if prep.WaitSeconds then
		task.wait(prep.WaitSeconds)
	end
	-- Prepare.PressFirst: a popup only a real press opens. Its one press goes out like a retry and is judged by the popup showing.
	if prep.PressFirst and not Click.shownNow(findPath(prep.PressFirst.Until)) then
		local opener = findPath(prep.PressFirst.Path)
		local done = id .. "#0"
		if not (opener and Click.shownNow(opener)) then
			stateMissing(res, "press_first_shown", previous, prep.PressFirst.Path .. " is not shown")
			restore()
			return res
		end
		ReplicatedStorage:SetAttribute("UiTestClickDone", nil)
		local ox, oy = centre(realRect(opener))
		local tl = inset()
		local tx, ty = math.floor(ox - tl.X + 0.5), math.floor(oy - tl.Y + 0.5)
		player:SetAttribute(
			"UiTestClickTarget",
			HttpService:JSONEncode({
				id = id,
				x = tx,
				y = ty,
				screenX = math.floor(ox + 0.5),
				screenY = math.floor(oy + 0.5),
				viewportX = math.floor(viewport().X + 0.5),
				viewportY = math.floor(viewport().Y + 0.5),
				insetY = math.floor(tl.Y + 0.5),
				done = done,
			})
		)
		print(("[UITEST] RETRY %s x=%d y=%d done=%s"):format(id, tx, ty, done))
		local deadline = os.clock() + UiSpec.Waits.ClickDone
		while ReplicatedStorage:GetAttribute("UiTestClickDone") ~= done and os.clock() < deadline do
			task.wait(0.1)
		end
		player:SetAttribute("UiTestClickTarget", nil)
		local openBy = os.clock() + UiSpec.Waits.ClickSettle
		while not Click.shownNow(findPath(prep.PressFirst.Until)) and os.clock() < openBy do
			task.wait(0.05)
		end
		local opened = Click.shownNow(findPath(prep.PressFirst.Until))
		check(res, "press_first_opens", opened, true, opened)
		if not opened then
			restore()
			return res
		end
		task.wait(UiSpec.Waits.PanelMotion) -- its pop has ended: the click point below is where it stays
	end
	if lateTarget then
		button = findPath(spec.Gui .. "/" .. path)
		check(res, "target_exists", spec.Gui .. "/" .. path, "present", button ~= nil)
		if not button then
			restore()
			return res
		end
	end
	if prep.LabelIs ~= nil then
		local actual = allText(button)
		if actual ~= prep.LabelIs then
			stateMissing(
				res,
				"label_before_click",
				previous,
				("%s shows %q, want %q"):format(pathOf(button), actual, prep.LabelIs)
			)
			restore()
			return res
		end
	end
	if prep.LabelHas ~= nil then
		local actual = allText(button)
		if not string.find(actual, prep.LabelHas, 1, true) then
			stateMissing(
				res,
				"label_has_before_click",
				previous,
				("%s shows %q, want it to contain %q"):format(pathOf(button), actual, prep.LabelHas)
			)
			restore()
			return res
		end
	end
	for textPath, want in prep.TextIs or {} do
		local o = findPath(textPath)
		local actual = o and (o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox")) and o.Text or "missing"
		if string.upper(actual) ~= string.upper(want) then
			stateMissing(res, "text_before_click", previous, ("%s shows %q, want %q"):format(textPath, actual, want))
			restore()
			return res
		end
	end
	if prep.TargetActive ~= nil then
		-- A view that re-renders (the Bag, once a second) replaces its buttons: read the one there now
		button = findPath(spec.Gui .. "/" .. path) or button
		if button.Active ~= prep.TargetActive then
			stateMissing(
				res,
				"target_active_before_click",
				spec.NeedSetup and spec.NeedSetup[1] or previous,
				("%s Active=%s, want %s"):format(pathOf(button), tostring(button.Active), tostring(prep.TargetActive))
			)
			restore()
			return res
		end
	end
	local preSpy = Click.readSpy()
	if not preSpy then
		stateMissing(res, "spy_installed", "spy", "ReplicatedStorage.UiTestSpy missing")
		restore()
		return res
	end
	-- A RemoteFunction this click invokes, or could invoke by mistake (Prepare.Intercept), must be the logging proxy
	local guarded = prep.Intercept
		or (
			spec.Expect.Remote
			and table.find(UiSpec.RemoteFunctions, spec.Expect.Remote.Name)
			and spec.Expect.Remote.Name
		)
	if guarded then
		-- One name or a list (Market Action: MarketPurchase and MarketEquip); every one must be the logging proxy
		local spyFolder = ReplicatedStorage:FindFirstChild("UiTestSpy")
		local ready = spyFolder ~= nil and spyFolder:GetAttribute("ProgressionIntercepted") == true
		local missingProxy = {}
		for _, name in (type(guarded) == "table" and guarded or { guarded }) do
			local remote = ReplicatedStorage.Remotes:FindFirstChild(name)
			if not (remote and remote:GetAttribute("UiTestIntercepted") == true) then
				ready = false
				table.insert(missingProxy, name)
			end
		end
		check(
			res,
			"purchase_intercepted_before_click",
			#missingProxy == 0 and ready or ("not intercepted: " .. table.concat(missingProxy, ", ")),
			true,
			ready == true
		)
		if not ready then
			restore()
			return res
		end
	end

	-- Where to click: the target's centre, a corner, an empty point, or another element's centre (the target must be
	-- topmost there; for "empty", nothing may be)
	local empty = spec.ClickAt == "empty"
	local function clickPoint()
		if empty then
			local vp, tl = viewport(), inset()
			local ci, step = UiSpec.Showcase.CornerInset, UiSpec.EmptyClickStep
			local body = panelBody(spec.Gui .. "/" .. path)
			local br = body and body ~= button and realRect(body) or nil
			for y = tl.Y + ci, vp.Y - ci, step do
				for x = ci, vp.X - ci, step do
					local inBody = br and x >= br.x and x <= br.x + br.w and y >= br.y and y <= br.y + br.h
					if not inBody and topAt(x, y) == nil then
						return x, y
					end
				end
			end
			return nil
		elseif spec.ClickAt == "corner" then
			local vp = viewport()
			local ci = UiSpec.Showcase.CornerInset
			return vp.X - ci, vp.Y - ci
		elseif type(spec.ClickAt) == "string" then
			local o = findPath(spec.ClickAt)
			if o then
				return centre(realRect(o))
			end
			return nil
		end
		-- The centre of the part that can be seen and clicked: a tile cut by its ScrollingFrame (or any
		-- ClipsDescendants ancestor) takes no click outside it (market_select_tile 2026-10-28 aimed at a clipped
		-- centre and hit nothing). Fully clipped: the plain centre, so target_topmost_before_click still fails.
		return centre(clipped(button, realRect) or realRect(button))
	end

	local attempts = 1 + (spec.Retries or 0)
	local pre, prePanels, done, press, cx, cy = nil, nil, false, nil, nil, nil
	local clickedAt = nil
	for attempt = 1, attempts do
		-- Wait for a fresh show of the target (the toast only shows after a RollResult, for ~1.6 s)
		if prep.WaitShown then
			local shown = false
			if waitNewRoll(UiSpec.Waits.RollToast) then
				local deadline = os.clock() + UiSpec.Waits.ToastShown
				repeat
					renderFrame()
					shown = Click.shownNow(button) and Click.poppedIn(button)
				until shown or os.clock() > deadline
			end
			if not shown then
				check(
					res,
					"target_shown_before_click",
					"not shown",
					("shown within %.1f s of a RollResult"):format(UiSpec.Waits.ToastShown),
					false
				)
				restore()
				return res
			end
		end

		if prep.RequireShown and not Click.shownNow(button) then
			stateMissing(res, "target_shown_before_click", previous, pathOf(button) .. " is not shown")
			restore()
			return res
		end
		pre = Click.attrSnapshot()
		if prep.SoundProbe and not probe then
			probe = Instance.new("Sound")
			probe.Name = "UiTestSoundProbe"
			probe.Volume = UiSpec.Settings.ProbeVolume
			probe.Parent = K.SoundService
			K.feedback.PrepareSound(prep.LabelIs) -- the sound_fixtures_* fixtures and pre-mute volumes
		end
		prePanels = {}
		for _, p in allPanels() do
			local o = findPath(p)
			prePanels[p] = o and o.Visible
		end
		-- (a re-rendered view replaced the button: aim at, and judge the press against, the one there now)
		button = findPath(spec.Gui .. "/" .. path) or button
		cx, cy = clickPoint()
		if not cx then
			check(res, "click_point_exists", spec.ClickAt, "present", false)
			restore()
			return res
		end
		local top = topAt(cx, cy)
		local lands = top ~= nil and (top == button or button:IsAncestorOf(top))
		if empty then
			lands = top == nil
		end
		if attempt == attempts or lands then
			check(
				res,
				"target_topmost_before_click",
				top and pathOf(top) or "nothing",
				empty and "nothing" or pathOf(button),
				lands
			)
		end

		-- Where the click really lands: recorded at the press (before Activated changes anything), in screen
		-- pixels. InputObject.Position is below the top bar, so the inset is added back.
		press = nil
		local pressConn = UserInputService.InputBegan:Connect(function(input)
			if
				not press
				and (
					input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch
				)
			then
				local tl = inset()
				local px, py = input.Position.X + tl.X, input.Position.Y + tl.Y
				button = findPath(spec.Gui .. "/" .. path) or button
				local hit = topAt(px, py)
				-- The press can be seen after Activated already opened what this click promises (the toast opens the
				-- RollShowcase Card over itself). Such a hit is the click's own result, not where it landed: judge
				-- the press by the probe taken just before the click, at the same point (within the 0.5 px the
				-- published click point was rounded by). Anything else that covers the button still fails.
				if hit and top and math.abs(px - cx) <= 1 and math.abs(py - cy) <= 1 then
					local showcaseGui = if spec.Expect.Showcase == true and preShowcase ~= "open"
						then showcaseParts()
						else nil
					local opened = showcaseGui ~= nil and showcaseGui:IsAncestorOf(hit)
					for p, want in spec.Expect.Panels or {} do
						local o = want == true and not prePanels[p] and findPath(p)
						opened = opened or (o and (o == hit or o:IsAncestorOf(hit))) or false
					end
					if opened then
						hit = top
					end
				elseif
					-- The toast opens the showcase on the press itself (RollToast toast.InputBegan, before this
					-- listener), hiding itself: nothing is left at the point. A showcase this press opened is its result.
					not hit
					and top
					and math.abs(px - cx) <= 1
					and math.abs(py - cy) <= 1
					and spec.Expect.Showcase == true
					and preShowcase == "closed"
					and showcaseState() ~= "closed"
				then
					hit = top
				end
				press = { x = px, y = py, hit = hit, targetShown = Click.shownNow(button), t = os.clock() }
				press.target = button
			end
		end)

		local doneValue = attempt == 1 and id or (id .. "#" .. attempt)
		ReplicatedStorage:SetAttribute("UiTestClickDone", nil)
		-- Published in user_mouse_input's space (see UiSpec.ClickSpace): screen pixels minus the top-bar inset
		local tl = inset()
		local tx, ty = math.floor(cx - tl.X + 0.5), math.floor(cy - tl.Y + 0.5)
		player:SetAttribute(
			"UiTestClickTarget",
			HttpService:JSONEncode({
				id = id,
				x = tx,
				y = ty,
				screenX = math.floor(cx + 0.5),
				screenY = math.floor(cy + 0.5),
				-- The space x, y were computed in (UiSpec.ClickNeedsUnemulatedView): ui-tester checks it first
				viewportX = math.floor(viewport().X + 0.5),
				viewportY = math.floor(viewport().Y + 0.5),
				insetY = math.floor(tl.Y + 0.5),
				done = doneValue,
			})
		)
		print(("[UITEST] %s %s x=%d y=%d done=%s"):format(attempt == 1 and "CLICK" or "RETRY", id, tx, ty, doneValue))
		local deadline = os.clock() + UiSpec.Waits.ClickDone
		while ReplicatedStorage:GetAttribute("UiTestClickDone") ~= doneValue and os.clock() < deadline do
			task.wait(0.1)
		end
		done = ReplicatedStorage:GetAttribute("UiTestClickDone") == doneValue
		player:SetAttribute("UiTestClickTarget", nil)
		pressConn:Disconnect()
		-- Retry only a click that came too late for a fading target and hit nothing else
		local missedFade = done and press ~= nil and press.hit == nil and press.targetShown == false
		-- RetryLostPress (one fixture: showcase_show_row): the press landed on the target but no remote was logged
		-- within ClickSettle (the Showcase list re-renders its rows, e.g. after a roll changes Copies, and a press on
		-- a row being replaced is lost). Retried only while NOTHING fired, so the final fires_* check stays exact.
		local lostPress = false
		if spec.RetryLostPress and attempt < attempts and done and press ~= nil and not missedFade then
			local onTarget = press.hit ~= nil and (press.hit == press.target or press.target:IsAncestorOf(press.hit))
			local function firedAny()
				for name, list in Click.readSpy() or {} do
					if #list > (preSpy[name] and #preSpy[name] or 0) then
						return true
					end
				end
				return false
			end
			local settleUntil = os.clock() + UiSpec.Waits.ClickSettle
			while onTarget and not firedAny() and os.clock() < settleUntil do
				task.wait(0.1)
			end
			lostPress = onTarget and not firedAny()
		end
		if lostPress then
			print(("[UITEST] LOST-PRESS %s: nothing fired, retrying"):format(id))
		end
		if not ((missedFade or lostPress) and attempt < attempts) then
			break
		end
		task.wait(UiSpec.Waits.ClickSettle) -- nothing happened; let the view settle before the next try
	end
	check(res, "click_performed", done, true, done)
	-- When the click happened: the press if it was seen, else now (the done acknowledgement)
	clickedAt = press and press.t or os.clock()
	if done then
		if press then
			-- press.target: the button at that path at the press (the same instance unless its view re-rendered)
			local landed = press.hit ~= nil and (press.hit == press.target or press.target:IsAncestorOf(press.hit))
			if empty then
				landed = press.hit == nil
			end
			check(
				res,
				"click_landed_on_button",
				("(%d,%d) %s"):format(
					math.floor(press.x + 0.5),
					math.floor(press.y + 0.5),
					press.hit and pathOf(press.hit) or "nothing"
				),
				empty and "nothing" or pathOf(button),
				landed
			)
		else
			-- No press event seen: fall back to the mouse position now (GetMouseLocation includes the top bar)
			local m = UserInputService:GetMouseLocation()
			local near = math.abs(m.X - cx) <= UiSpec.MaxHitboxPadding and math.abs(m.Y - cy) <= UiSpec.MaxHitboxPadding
			check(
				res,
				"click_landed_on_button",
				("mouse (%d,%d) no press seen"):format(math.floor(m.X), math.floor(m.Y)),
				("(%d,%d)"):format(math.floor(cx + 0.5), math.floor(cy + 0.5)),
				near
			)
		end
	end
	if not done then
		restore()
		return res
	end
	task.wait(UiSpec.Waits.ClickSettle)
	frames(2)

	local expect = spec.Expect
	-- Panels: exactly the expected ones changed
	for _, p in allPanels() do
		local o = findPath(p)
		local want = prePanels[p]
		if expect.Panels and expect.Panels[p] ~= nil then
			want = expect.Panels[p]
		end
		check(res, "panel_" .. p, o and o.Visible, want, o ~= nil and o.Visible == want)
	end
	-- Showcase: opened / closed as promised, otherwise untouched
	local wantShowcase = preShowcase
	if expect.Showcase ~= nil then
		wantShowcase = expect.Showcase and "open" or "closed"
	end
	local nowShowcase = showcaseState()
	check(res, "showcase_after_click", nowShowcase, wantShowcase, nowShowcase == wantShowcase)

	-- Remotes: exactly the promised call, or none. A panel the click opened reports itself (PanelOpened,
	-- ANALYTICS_SPEC "PanelOpened remote"): one such report per opened panel is not the click's remote (ClickRemotes).
	local postSpy = Click.readSpy() or {}
	local fired = {}
	for name, list in postSpy do
		local before = preSpy[name] and #preSpy[name] or 0
		for i = before + 1, #list do
			table.insert(fired, { name = name, args = list[i] })
		end
	end
	fired = ClickRemotes.Split(fired, Click.openedPanels(prePanels))
	local wantArg = nil
	if expect.Remote then
		local argSpec = expect.Remote.Arg
		if type(argSpec) == "string" and string.sub(argSpec, 1, 9) == "not_attr:" then
			wantArg = not (pre[string.sub(argSpec, 10)] == true)
		elseif argSpec == "tile_id" then
			wantArg = tileId
		elseif argSpec == "row_stat" then
			wantArg = rowStat
		elseif argSpec == "upgrade_id" then
			wantArg = upgradeId
		end
		local names = {}
		for _, f in fired do
			table.insert(names, f.name .. "(" .. tostring(f.args[1]) .. ")")
		end
		local want = expect.Remote.Name .. "(" .. tostring(wantArg) .. ")"
		local ok = #fired == 1 and fired[1].name == expect.Remote.Name and fired[1].args[1] == wantArg
		if expect.Remote.Args then
			-- The whole argument list, in order: exactly these values and no more
			local wantArgs, shown = {}, {}
			for i, v in expect.Remote.Args do
				wantArgs[i] = v
				shown[i] = tostring(wantArgs[i])
			end
			want = expect.Remote.Name .. "(" .. table.concat(shown, ", ") .. ")"
			names = {}
			for _, f in fired do
				local parts = {}
				for i = 1, #f.args do
					parts[i] = tostring(f.args[i])
				end
				table.insert(names, f.name .. "(" .. table.concat(parts, ", ") .. ")")
			end
			ok = #fired == 1 and fired[1].name == expect.Remote.Name and #fired[1].args == #wantArgs
			for i, v in wantArgs do
				ok = ok and fired[1].args[i] == v
			end
		end
		if expect.Remote.ArgsJson then
			-- A table argument (BossEventSetTeam's id list): the whole argument list compared as JSON
			want = expect.Remote.Name .. expect.Remote.ArgsJson
			names = {}
			for _, f in fired do
				table.insert(names, f.name .. HttpService:JSONEncode(f.args))
			end
			ok = #fired == 1 and names[1] == want
		end
		if ok and (expect.Remote.Arg == "upgrade_id" or expect.Remote.Arg == "none") then
			ok = #fired[1].args == (expect.Remote.Arg == "none" and 0 or 1)
		end
		check(res, "fires_" .. expect.Remote.Name, #names > 0 and table.concat(names, ",") or "nothing", want, ok)
	else
		local names = {}
		for _, f in fired do
			table.insert(names, f.name)
		end
		check(res, "fires_nothing", #names > 0 and table.concat(names, ",") or "nothing", "nothing", #fired == 0)
	end

	-- Post-conditions
	local toast = findPath("RollToast/Toast")
	for _, cond in expect.After or {} do
		if cond == "progression_not_optimistic" then
			local now = Click.attrSnapshot()
			for _, key in { "ProgressionMoney", "ProgressionOwned" } do
				check(res, "unchanged_" .. string.lower(key), now[key], pre[key], now[key] == pre[key])
			end
		elseif cond == "tree_zoomed_in" or cond == "tree_zoomed_out" then
			local sg = playerGui:FindFirstChild("RacerUpgrades")
			local now = sg and sg:GetAttribute("TreeZoom")
			local was = pre.TreeZoom
			local ok = type(now) == "number"
				and type(was) == "number"
				and (if cond == "tree_zoomed_in" then now > was else now < was)
			check(res, cond, now or "missing", (cond == "tree_zoomed_in" and "> " or "< ") .. tostring(was), ok)
		elseif cond == "autorace_label_follows_server" then
			check(res, cond, allText(button), UiSpec.Hud.AutoLabel, allText(button) == UiSpec.Hud.AutoLabel)
		elseif cond == "auto_pill_tint_follows_server" then
			local tint = K.autoTintSettled(button) or K.autoSpinProblem(button)
			check(res, cond, tint or "right", "right", tint == nil)
		elseif cond == "autoracing_is_arg" then
			check(res, cond, attr("AutoRacing") == true, wantArg, (attr("AutoRacing") == true) == wantArg)
		elseif cond == "sound_label_off" or cond == "sound_label_on" then
			local want = cond == "sound_label_off" and "OFF" or "ON"
			local actual = allText(button)
			check(res, cond, actual, want, actual == want)
		elseif cond == "sound_probe_muted" or cond == "sound_probe_restored" then
			-- Effective volume (Sound.Volume times its SoundGroup chain): the toggle may mute by either (lead 2026-11-30,
			-- PERF-08). The probe has no SoundGroup of its own, so its authored effective volume is ProbeVolume.
			local want = cond == "sound_probe_muted" and 0 or UiSpec.Settings.ProbeVolume
			local actual = probe and K.feedback.EffectiveVolume(probe)
			check(res, cond, actual, want, actual ~= nil and math.abs(actual - want) <= 0.001)
			if cond == "sound_probe_muted" then
				-- UI_FEEDBACK_SPEC 2: never writes Sound.Volume (lead 2026-11-30): muted, the probe keeps its authored
				-- raw Sound.Volume (ProbeVolume) within 0.001.
				local raw = probe and probe.Volume
				local authored = UiSpec.Settings.ProbeVolume
				check(
					res,
					"sound_probe_raw_volume_kept",
					raw,
					authored,
					raw ~= nil and math.abs(raw - authored) <= 0.001
				)
			end
		elseif cond == "reduce_effects_flipped" then
			local want = not pre.ReduceEffects
			check(res, cond, attr("ReduceEffects"), want, attr("ReduceEffects") == want)
		elseif cond == "effects_label_follows_attr" then
			local want = attr("ReduceEffects") == true and "ON" or "OFF"
			local actual = allText(button)
			check(res, cond, actual, want, actual == want)
		elseif cond == "top_down_flipped" then
			local want = not pre.TopDownView
			check(res, cond, attr("TopDownView"), want, attr("TopDownView") == want)
		elseif cond == "top_down_label_follows_attr" then
			local want = attr("TopDownView") == true and "ON" or "OFF"
			local actual = allText(button)
			check(res, cond, actual, want, actual == want)
		elseif cond == "track_camera_flipped" then
			local want = not pre.TrackCamera
			local now = attr("TrackCamera") ~= false
			check(res, cond, attr("TrackCamera"), want, now == want)
		elseif cond == "track_camera_label_follows_attr" then
			local want = attr("TrackCamera") ~= false and "ON" or "OFF"
			local actual = allText(button)
			check(res, cond, actual, want, actual == want)
		elseif cond == "ghost_flipped" then
			local want = not pre.GhostRace
			local now = attr("GhostRace") ~= false
			check(res, cond, attr("GhostRace"), want, now == want)
		elseif cond == "ghost_label_follows_attr" then
			local want = attr("GhostRace") ~= false and "ON" or "OFF"
			local actual = allText(button)
			check(res, cond, actual, want, actual == want)
		elseif cond == "settings_profile_category" then
			local gui = findPath("RacerSettings")
			local host = findPath(UiSpec.Settings.ProfileHost)
			local controlsHidden = true
			for _, rowPath in
				{
					"RacerSettings/Panel/Face/TrackCameraRow", -- SOUND moved to the AUDIO tab (4.58)
					"RacerSettings/Panel/Face/EffectsRow",
					"RacerSettings/Panel/Face/AutoRow",
				}
			do
				local row = findPath(rowPath)
				controlsHidden = controlsHidden and row ~= nil and not effectivelyVisible(row)
			end
			local category = gui and gui:GetAttribute(UiSpec.Settings.CategoryAttribute)
			check(
				res,
				cond,
				("category=%s profile=%s controlsHidden=%s"):format(
					tostring(category),
					tostring(host and effectivelyVisible(host)),
					tostring(controlsHidden)
				),
				"category=Profile profile=true controlsHidden=true",
				category == UiSpec.Settings.Categories.Profile
					and host ~= nil
					and effectivelyVisible(host)
					and controlsHidden
			)
		elseif cond == "settings_controls_category" then
			local gui = findPath("RacerSettings")
			local host = findPath(UiSpec.Settings.ProfileHost)
			local controlsShown = true
			for _, rowPath in
				{
					"RacerSettings/Panel/Face/TrackCameraRow", -- SOUND moved to the AUDIO tab (4.58)
					"RacerSettings/Panel/Face/EffectsRow",
					"RacerSettings/Panel/Face/AutoRow",
				}
			do
				local row = findPath(rowPath)
				controlsShown = controlsShown and row ~= nil and effectivelyVisible(row)
			end
			local category = gui and gui:GetAttribute(UiSpec.Settings.CategoryAttribute)
			check(
				res,
				cond,
				("category=%s profile=%s controlsShown=%s"):format(
					tostring(category),
					tostring(host and effectivelyVisible(host)),
					tostring(controlsShown)
				),
				"category=Settings profile=false controlsShown=true",
				category == UiSpec.Settings.Categories.Settings
					and host ~= nil
					and not effectivelyVisible(host)
					and controlsShown
			)
		elseif cond == "daily_rewards_view" then
			local title = findPath(UiSpec.DailyBoosts.Title)
			local tabs = findPath(UiSpec.DailyBoosts.QuestTabs)
			local claim = findPath(UiSpec.DailyBoosts.Content .. "/Claim")
			local ok = title ~= nil
				and string.find(title.Text, UiSpec.DailyBoosts.DailyTitle, 1, true) ~= nil
				and tabs ~= nil
				and not effectivelyVisible(tabs)
				and claim ~= nil
				and claim:IsA("TextButton")
			check(res, cond, ok, true, ok)
		elseif cond == "quests_daily_view" or cond == "quests_weekly_view" then
			local weekly = cond == "quests_weekly_view"
			local title = findPath(UiSpec.DailyBoosts.Title)
			local tabs = findPath(UiSpec.DailyBoosts.QuestTabs)
			local quest = (weekly and QuestConfig.Weekly or QuestConfig.Daily)[1]
			local row = quest and findPath(UiSpec.DailyBoosts.Content .. "/" .. quest.Id)
			local ok = title ~= nil
				and title.Text == UiSpec.DailyBoosts.QuestTitle
				and tabs ~= nil
				and effectivelyVisible(tabs)
				and row ~= nil
				and row:IsA("TextButton")
			check(res, cond, ok, true, ok)
		elseif cond == "quest_detail_selected" then
			local detail = findPath(UiSpec.DailyBoosts.QuestDetail)
			local name = detail and detail:FindFirstChild("Name")
			local expected = QuestConfig.Daily[1]
			local ok = name ~= nil and name:IsA("TextLabel") and expected ~= nil and name.Text == expected.Name
			check(res, cond, name and name.Text or "missing", expected and expected.Name or "daily quest", ok)
		elseif cond == "equipped_is_tile" then
			check(res, cond, attr("EquippedCharacter"), tileId, attr("EquippedCharacter") == tileId)
		elseif cond == "tile_shows_equipped" then
			local e = findPath("RacerIndex/Panel/Face/GridHost/Gallery/" .. tileId .. "/Equip")
			local label = e and e:FindFirstChild("Label")
			check(
				res,
				cond,
				label and label.Text,
				"IN TEAM",
				e ~= nil and label ~= nil and label.Text == "IN TEAM" and e.Active == false
			)
		elseif cond == "alloc_incremented" then
			local k = "Alloc_" .. rowStat
			check(res, cond, attr(k) or 0, pre[k] + 1, (attr(k) or 0) == pre[k] + 1)
		elseif cond == "points_decremented" then
			check(
				res,
				cond,
				attr("StatPoints") or 0,
				pre.StatPoints - 1,
				(attr("StatPoints") or 0) == pre.StatPoints - 1
			)
		elseif cond == "points_label_follows_server" then
			-- The header read-out follows the server's StatPoints (after the answer), with the declared wording
			local statsSpec = UiSpec.Guis.RacerStats
			local n = attr("StatPoints") or 0
			local want = ((n == 1) and statsSpec.PointsText.Singular or statsSpec.PointsText.Plural):format(n)
			local label = findPath(statsSpec.PointsLabel)
			local text = label and (label:IsA("TextLabel") or label:IsA("TextButton")) and label.Text or "missing"
			check(res, cond, text, want, text == want and label ~= nil and effectivelyVisible(label))
		elseif cond == "alloc_unchanged" then
			local k = "Alloc_" .. rowStat
			check(res, cond, attr(k) or 0, pre[k], (attr(k) or 0) == pre[k])
		elseif cond == "points_unchanged" then
			check(res, cond, attr("StatPoints") or 0, pre.StatPoints, (attr("StatPoints") or 0) == pre.StatPoints)
		elseif cond == "row_shows_alloc" then
			local v = findPath("RacerStats/Panel/Face/StatsHost/Rows/" .. rowStat .. "/Value")
			local n = attr("Alloc_" .. rowStat) or 0
			local a = {}
			for _, stat in GachaConfig.STATS do
				a[stat] = attr("Alloc_" .. stat) or 0
			end
			local okMulti, multi = multiIn(v and v.Text, GachaConfig.Multis(a)[rowStat])
			check(
				res,
				cond,
				v and v.Text,
				("%d pts %s"):format(n, multi),
				v ~= nil and hasNumber(v.Text, n) and okMulti
			)
		elseif cond == "showcase_card_is_latest_roll" then
			-- Opens on the latest roll (or a newer one that arrived during the settle: it updates live), checked
			-- once the enlarged card has landed (Hold) or rests (Idle)
			local _, _, card = showcaseParts()
			local settled = waitCardPhase(card, K.SETTLED, UiSpec.Waits.CardSettle)
			check(res, "showcase_card_settled", settled, true, settled)
			checkList(res, cond, showcaseCardProblems(events.rolls[#events.rolls]))
		elseif cond == "showcase_blur_on" then
			local b = blurState()
			check(res, cond, b, "enabled", b == "enabled")
		elseif cond == "showcase_blur_off" then
			local b = blurState()
			check(res, cond, b, "disabled", b == "disabled")
		elseif cond == "showcase_layout" then
			local gui, backdrop, card = showcaseParts()
			-- The card animates (SWITCH, PopIn, LAND_POP): measure it landed (Hold) or resting (Idle)
			waitCardPhase(card, K.SETTLED, UiSpec.Waits.CardSettle)
			local vp = viewport()
			local full = R(0, 0, vp.X, vp.Y)
			local br = backdrop and realRect(backdrop)
			check(
				res,
				"showcase_backdrop_full_screen",
				br and rstr(br) or "missing",
				rstr(full),
				br ~= nil and contains(br, full)
			)
			if card and card:IsA("GuiObject") then
				local cr = realRect(card)
				local root = rootRect(gui, vp)
				local ccx, ccy = centre(cr)
				local mx = centre(root)
				local d =
					math.max(math.abs(ccx - mx), math.abs(ccy - (root.y + root.h * UiSpec.Showcase.CardCentreScale)))
				check(res, "showcase_card_centred", d, TOL, d <= TOL)
				check(res, "showcase_card_inside_viewport", rstr(cr), rstr(full), contains(full, cr))
				-- The live enlarged card at its contract rect at every viewport and in the engine
				checkList(res, "showcase_card_at_contract_rect", liveVsNominal(card))
				local top = topAt(ccx, ccy)
				check(
					res,
					"showcase_card_topmost_at_centre",
					top and pathOf(top) or "nothing",
					pathOf(card),
					top ~= nil and (top == card or card:IsAncestorOf(top))
				)
			else
				check(res, "showcase_card_centred", "missing", "present", false)
			end
			local ci = UiSpec.Showcase.CornerInset
			local top = topAt(vp.X - ci, vp.Y - ci)
			check(
				res,
				"showcase_backdrop_topmost_at_corner",
				top and pathOf(top) or "nothing",
				backdrop and pathOf(backdrop) or "Backdrop",
				backdrop ~= nil and top == backdrop
			)
			local auto = gui and gui:FindFirstChild(UiSpec.Showcase.AutoButton.Path)
			local atop = auto and auto:IsA("GuiObject") and topAt(centre(realRect(auto)))
			check(
				res,
				"showcase_autobutton_topmost",
				atop and pathOf(atop) or "nothing",
				auto and pathOf(auto) or "RollShowcase/AutoButton",
				atop ~= nil and atop ~= false and (atop == auto or auto:IsAncestorOf(atop))
			)
			local hint = backdrop and backdrop:FindFirstChild(UiSpec.Showcase.Hint)
			local hintOk = hint ~= nil
				and hint:IsA("TextLabel")
				and hint.Text == UiSpec.Showcase.HintText
				and effectivelyVisible(hint)
				and hint.TextTransparency < 0.5
			check(
				res,
				"showcase_hint_shown",
				hint and hint:IsA("TextLabel") and hint.Text or "missing",
				UiSpec.Showcase.HintText,
				hintOk
			)
		elseif cond == "showcase_covers_buttons" then
			local gui = playerGui:FindFirstChild(UiSpec.Showcase.Gui)
			checkList(res, cond, gui and coversButtons(gui) or { "no " .. UiSpec.Showcase.Gui })
		elseif cond == "toast_hidden_while_showcase_open" then
			-- At once, and still after the next roll arrives while the showcase is open
			local now = toast ~= nil and not effectivelyVisible(toast)
			check(res, cond .. "_at_once", toast and effectivelyVisible(toast), false, now)
			if waitNewRoll(UiSpec.Waits.RollToast) then
				task.wait(UiSpec.Waits.ToastShown)
				frames(2)
				local later = toast ~= nil and not effectivelyVisible(toast)
				check(res, cond .. "_on_roll", toast and effectivelyVisible(toast), false, later)
			else
				stateMissing(res, cond .. "_on_roll", "auto_racing", UiSpec.NoRollWhy(player))
			end
		elseif cond == "showcase_updates_live_turbo" then
			-- The open card plays a TURBO roll that arrives after the click and lands on it, badge and flames shown
			-- from pop-in. turbo_next arms one, but setup + mouse click can take longer than ROLL_INTERVAL, so the
			-- armed roll may land before the click: then the next natural turbo roll (every TURBO_EVERY rolls,
			-- within Waits.TurboRoll) is used. Read from the roll recorder, so a later roll can not hide it.
			local since = clickedAt or os.clock()
			local function turboAfterClick()
				for _, e in events.rolls do
					if e.t >= since and e.turboMulti > 1 then
						return e
					end
				end
				return nil
			end
			local ev = turboAfterClick()
			local deadline = os.clock() + UiSpec.Waits.TurboRoll
			while not ev and os.clock() < deadline do
				task.wait(0.1)
				ev = turboAfterClick()
			end
			if not ev then
				stateMissing(
					res,
					"showcase_live_roll_is_turbo",
					"turbo_next",
					("no turbo RollResult within %d s of the click"):format(UiSpec.Waits.TurboRoll)
				)
			else
				local rec = recFor(ev)
				local landBy = os.clock() + durationFor(rarityOf(ev.id), ev.emphasized) + 1
				while rec and not rec.hold.Enlarged and not rec.done and os.clock() < landBy do
					task.wait(0.05)
				end
				local hold = rec and rec.hold.Enlarged
				check(res, "showcase_live_roll_landed", hold ~= nil, true, hold ~= nil)
				local sp = rec and rec.spin.Enlarged
				local want = "TURBO x" .. fmtNum(turboLuck())
				check(
					res,
					"showcase_turbo_badge_from_popin",
					sp and ("shown=%s flames=%s %q"):format(tostring(sp.badge), tostring(sp.flames), sp.badgeText)
						or "no Spin sample",
					"shown=true flames=true " .. want,
					sp ~= nil
						and sp.badge == true
						and sp.flames == true
						and string.find(sp.badgeText, want, 1, true) ~= nil
				)
				check(
					res,
					"showcase_still_open_on_roll",
					hold and hold.showcase or "no Hold sample",
					"open",
					hold ~= nil and hold.showcase == "open"
				)
				checkList(
					res,
					"showcase_updates_live",
					hold and settledProblems(rec, hold) or { "no Hold sample on RollShowcase/Card" }
				)
				if hold then
					local glowBy = os.clock() + UiSpec.RollAnim.GlowTurnWait + 1
					while hold.glowRot2 == nil and not rec.done and os.clock() < glowBy do
						task.wait(0.05)
					end
					enlargedLookChecks(res, "showcase_", hold)
				end
				check(res, "showcase_live_roll_turbo_multi", ev.turboMulti, turboLuck(), ev.turboMulti == turboLuck())
			end
		elseif cond == "showcase_result_stays_after_exit" then
			-- In the enlarged view the landed result stays (1x, the roll's truth) until the next PopIn
			local _, _, card = showcaseParts()
			local ev = events.rolls[#events.rolls]
			local idle = waitCardPhase(card, { Idle = true }, durationFor(rarityOf(ev and ev.id), false) + 1)
			check(res, "showcase_card_idle_after_exit", idle, true, idle)
			frames(2)
			local st = showcaseState()
			check(res, "showcase_still_open_after_exit", st, "open", st == "open")
			if card and card:IsA("GuiObject") then
				local r, nom = realRect(card), nominalOf(card)
				check(res, "showcase_card_not_shrunk_after_exit", rstr(r), rstr(nom), sameRect(r, nom))
			end
			checkList(res, "showcase_result_shown_after_exit", showcaseCardProblems(ev))
		elseif cond == "view_enlarged" or cond == "view_compact" then
			local want = cond == "view_enlarged" and "Enlarged" or "Compact"
			local gui = playerGui:FindFirstChild("RollToast")
			local v = gui and gui:GetAttribute(UiSpec.RollAnim.ViewAttr)
			check(res, cond, tostring(v), want, v == want)
		elseif cond == "autobutton_label_follows_server" then
			local auto = findPath(UiSpec.Showcase.Gui .. "/" .. UiSpec.Showcase.AutoButton.Path)
			local want = UiSpec.RollAnim.AutoButtonText[attr("AutoRoll") == true]
			local text = auto and auto:IsA("TextButton") and auto.Text or "missing"
			check(res, cond, text, want, text == want)
		elseif cond == "autoroll_is_arg" then
			check(res, cond, attr("AutoRoll") == true, wantArg, (attr("AutoRoll") == true) == wantArg)
		elseif cond == "no_rolls_while_auto_off" then
			local n0, r0 = #events.rolls, attr("Rolls")
			task.wait(GachaConfig.ROLL_INTERVAL + UiSpec.Waits.AutoOffWatch)
			local n1, r1 = #events.rolls, attr("Rolls")
			check(
				res,
				cond,
				("%d RollResult, Rolls %s -> %s"):format(n1 - n0, tostring(r0), tostring(r1)),
				"0 RollResult, Rolls unchanged",
				n1 == n0 and r1 == r0
			)
		elseif cond == "rolls_resume" then
			local ok = waitNewRoll(UiSpec.Waits.RollToast)
			check(res, cond, ok, true, ok)
		elseif cond == "toast_hidden_at_once" then
			check(res, cond, toast and effectivelyVisible(toast), false, toast ~= nil and not effectivelyVisible(toast))
		elseif cond == "toast_shows_auto_off" then
			-- AUTO off: the compact card stays shown at rest, at its contract rect, clickable, with the last result
			-- and the caption "AUTO OFF", and it does not hide when a roll interval passes
			if attr("AutoRoll") ~= false then
				stateMissing(
					res,
					cond,
					"click:showcase_auto_off",
					"AutoRoll is " .. tostring(attr("AutoRoll")) .. ", want false"
				)
				continue
			end
			frames(2)
			local shown = toast ~= nil and Click.shownNow(toast)
			check(res, "toast_shown_while_auto_off", shown, true, shown)
			local text = toast and allText(toast) or ""
			local cap = UiSpec.RollAnim.AutoOffCaption
			check(res, "toast_caption_auto_off", text, "contains " .. cap, string.find(text, cap, 1, true) ~= nil)
			check(
				res,
				"toast_auto_off_caption_shown",
				partShown(toast, UiSpec.Compact.AutoOff),
				true,
				partShown(toast, UiSpec.Compact.AutoOff)
			)
			-- The last result as the compact roll shows it: its own model, odds and name (spec "Accuracy", "Views")
			local last = events.rolls[#events.rolls]
			if last then
				checkList(res, "toast_auto_off_shows_last_result", compactProblems(toast, last))
			else
				local ph = partOf(toast, "Placeholder")
				local ok = ph ~= nil and ph:IsA("TextLabel") and ph.Text == "?" and effectivelyVisible(ph)
				check(res, "toast_auto_off_shows_last_result", ok, 'Placeholder "?" (no roll yet)', ok)
			end
			checkList(res, "toast_auto_off_is_no_card", compactShapeProblems(toast))
			if toast then
				local top = topAt(centre(nominalOf(toast)))
				check(
					res,
					"toast_clickable_while_auto_off",
					top and pathOf(top) or "nothing",
					"RollToast/Toast",
					top ~= nil and (top == toast or toast:IsAncestorOf(top))
				)
				checkList(res, "toast_auto_off_at_contract_rect", liveVsNominal(toast))
			end
			task.wait(GachaConfig.ROLL_INTERVAL + 0.5)
			frames(2)
			local still = toast ~= nil and Click.shownNow(toast)
			check(res, "toast_stays_while_auto_off", still, true, still)
		elseif cond == "hud_hidden_while_showcase_open" then
			-- CLAUDE.md "UI tests": the HUD hides while the roll showcase is open. Pass when its ScreenGui is
			-- disabled, or when nothing in it is effectively visible and drawing (any background, text or image
			-- less than 95 % transparent) and no button in it is shown (so no HUD button can take a press).
			for _, guiName in UiSpec.Showcase.HiddenGuis do
				local gui = playerGui:FindFirstChild(guiName)
				if not (gui and gui:IsA("LayerCollector")) then
					check(res, cond .. "_" .. guiName, "missing", "hidden", false)
					continue
				end
				local shown = {}
				if gui.Enabled then
					for _, d in gui:GetDescendants() do
						if d:IsA("GuiObject") and effectivelyVisible(d) then
							local draws = d.BackgroundTransparency < 0.95
								or d:IsA("GuiButton")
								or ((d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox")) and d.Text ~= "" and d.TextTransparency < 0.95)
								or ((d:IsA("ImageLabel") or d:IsA("ImageButton")) and d.Image ~= "" and d.ImageTransparency < 0.95)
								or (d:IsA("ViewportFrame") and d.ImageTransparency < 0.95)
							if draws then
								table.insert(shown, pathOf(d))
							end
						end
					end
				end
				checkList(res, cond .. "_" .. guiName, shown)
			end
		elseif cond == "normal_view_back" then
			checkList(res, "normal_view_buttons_clickable", alwaysOnCovered())
			checkList(res, "showcase_not_clickable_after_close", showcaseHits())
		elseif cond == "index_gallery_shown" then
			indexViewChecks(res, "")
		elseif access.After[cond] then
			access.After[cond](res, { pre = pre, spec = spec })
		elseif extras.After[cond] then
			extras.After[cond](res, { pre = pre })
		elseif contracts.After[cond] then
			contracts.After[cond](res, { pre = pre, spec = spec, path = path })
		elseif shopMarket.After[cond] then
			shopMarket.After[cond](res, { pre = pre, spec = spec, path = path })
		elseif Progression.After[cond] then
			-- weather icon / card (UiSpec.Weather)
			Progression.After[cond](
				res,
				{ pre = pre, wantArg = wantArg, argSpec = expect.Remote and expect.Remote.Arg }
			)
		else
			check(res, "unknown_condition_" .. tostring(cond), cond, "known", false)
		end
	end
	restore()
	return res
end

return UiScenarios
