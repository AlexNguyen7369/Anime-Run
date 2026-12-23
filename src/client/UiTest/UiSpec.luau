--!nonstrict
-- The expected UI inventory for the UI test harness (UiScenarios). Owned by ui-test-writer; never loosen a value
-- here to get a green run.
--
-- Owner decision 2026-10-06: Isaac's Racer UI (Client/RollToast + Client/RollToast/Ui/*, generated from
-- ui/specs/*.ui.json and baked into StarterGui) is THE UI spec. The old ScreenGuis (SpeedHud, AutoRaceButton,
-- IndexUi, StatsUi, RollUi) were replaced and must not come back. Numbers come from CLAUDE.md, the config modules
-- (RollAnimConfig, GachaConfig, TrackBuilder, NpcConfig) and the Racer UI spec files
-- (ui/specs/*.ui.json, their generated layout is mirrored in UiResponsive), never from measured pixels.
--
-- Paths are "/"-separated child names starting at the ScreenGui ("RacerHud/Race/Face"). "*" matches any one child
-- name (one Equip button per index tile, one "+" per stat row); "**" matches any number of child names (zero or more:
-- cards found by name at any depth under their section).

local UiSpec = {}

local MarketConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("MarketConfig"))
local TEAM_SIZE = 3 -- both worlds (design doc 4.2, 4.47)
-- A MarketConfig item's Name (a readable placeholder when the id is gone, so the spec still loads and the click fails)
local function marketName(kind, id)
	local item = MarketConfig.Get(kind, id)
	return item and item.Name or ("missing MarketConfig " .. kind .. " " .. id)
end

-- Pixel tolerance for geometry comparisons (rounding of AbsolutePosition / AbsoluteSize).
UiSpec.Tolerance = 1
-- ui_layout layout_model_matches_engine: the model rounds each offset on its own (Index-frame px at a resting UIScale in
-- 0.01 steps) while the engine rounds the sum, so a nested node may land up to 1.5 px from the engine.
UiSpec.ModelDrift = 1.5

-- A button may be at most this many px larger than its visible content on each side (only matters for buttons
-- whose background is invisible: an opaque background IS the visible content).
UiSpec.MaxHitboxPadding = 8
-- ui_hitboxes exceptions, each a shipped design:
--  RowButtons: a transparent button laid under a row of drawn parts that takes the row's click; its content is its
--    parent's drawn parts. RacerHud/Level/Team/OpenTeam (design doc 4.45, 1267f95 / 112999f: Team Setup opens from the
--    team row, the circles keep their own hover card).
--  PanelBodies: an Active frame that is the panel's face over its drawn chrome (AnimeChrome behind it), so a click on
--    the panel never reaches the world. RacerIndex/Panel/Face (cd733fd, the Index frame).
--  Art closes (a close button holding AnimeSkin's AnimeCloseArt, or an ImageButton showing the Index close art like
--    QuestAnimeStyle's; 5541c3f / cd733fd / c56aaf3) sit over the panel's top-right corner by design: they must stay on
--    screen instead of inside their parent.
--  A parent with no area (a zero-height Header or Tabs anchor of the Index frame) is an anchor, not a box: a button is
--    judged against the nearest ancestor that has an area.
UiSpec.Hitbox = {
	RowButtons = { ["RacerHud/Level/Team/OpenTeam"] = true },
	PanelBodies = { ["RacerIndex/Panel/Face"] = true },
	ArtClose = "AnimeCloseArt",
}

-- Viewports the layout is checked at. "current" is the live Studio viewport (engine AbsolutePosition: the emulated
-- phone screen under Device emulation, the real game view at a desktop size with Device = none); the others
-- are solved with the same layout rules (UDim2, AnchorPoint, UISizeConstraint, UIScale, UIPadding, UIListLayout,
-- UIGridLayout, ScrollingFrame canvas, top-bar inset) and the Racer UI's own responsive rules (UiResponsive: phone
-- variant at ViewportSize.Y <= 500, UIScale k per height).
-- phone_landscape is a common Roblox phone in landscape (844x390, iPhone 12-14 class); phone_small_landscape the
-- smallest common one (667x375, iPhone SE / 8 class).
UiSpec.Viewports = {
	{ Name = "current" },
	{ Name = "desktop_1080p", Size = Vector2.new(1920, 1080) },
	{ Name = "laptop_768p", Size = Vector2.new(1366, 768) },
	{ Name = "hd_720p", Size = Vector2.new(1280, 720) },
	{ Name = "tablet_4x3", Size = Vector2.new(1024, 768) },
	{ Name = "phone_landscape", Size = Vector2.new(844, 390) },
	{ Name = "phone_small_landscape", Size = Vector2.new(667, 375) },
}

-- UIScale objects that are transient visual feedback, not layout: Racer UI's hover / press scale
-- (Client/RollToast/Ui/RacerMotion, 1.035 on hover, 0.97 while pressed) and Client/UiMotion's MotionScale (Pop, the
-- PanelSwitch open scale 0.92 -> 1; docs/HUD_LAYOUT_SPEC.md section 10). Geometry is measured with them at 1x, after
-- the open motion settled (UiSpec.Waits.PanelMotion).
UiSpec.TransientScales = { HoverScale = true, MotionScale = true, PulseScale = true } -- PulseScale: RacerSecondColumn/BossButton
-- Labels that are transient feedback, not layout: Client/UiMotion.Float's "+$" float (MotionFloat, gone after 1.15 s).
-- Owner 2026-11-10: exempt from text_clear_of_buttons and hud_labels_inside_panel. Only MotionFloat.
UiSpec.TransientLabels = { MotionFloat = true }

-- Roblox's own top-bar buttons. The Racer UI guis ignore the inset (IgnoreGuiInset = true), so nothing of theirs may
-- sit on the area Roblox's buttons use: the live GuiService.TopbarInset (everything left of Min.X / right of Max.X in
-- the top band is Roblox's) and, always, the reserved rect of the Racer UI spec (ui/specs/*.ui.json theme.reserved
-- "RobloxTopBar", x 0..360, y 0..58).
UiSpec.TopBar = { Reserved = { X = 0, Y = 0, W = 360, H = 58 } }

-- Every ScreenGui the game creates in PlayerGui. Anything else found in PlayerGui must be in IgnoreGuis
-- (Roblox-created) or the inventory check fails: a new UI must be added here, with its buttons.
--   AlwaysOn   elements shown all the time (HUD buttons, read-outs, the compact roll's area): never overlap each other
--   Readouts   the AlwaysOn elements that are display only (never take a click; a modal panel may cover them)
--   Panels     pop-up panels, hidden at rest, opened by a button (the panel is the outer Frame PanelSwitch toggles)
--   Buttons    every GuiButton: what it must DO when clicked
--              Does = "toggle_panel" | "open_panel" | "close_panel" | "remote" | "open_overlay" | "close_overlay"
--                     | "local" ("open_panel": opens it, a second click leaves it open; only its Close hides it)
--              Count = exact number expected for "*" patterns ("duel_tracks": the Tracks of the latest PickTrack
--              message, 0 before any; "dynamic": depends on the view last rendered, its scenario / clicks count it);
--              Label = the text it must show
--   Overlay    a declared full-screen overlay (may cover everything while shown)
--   NonInteractive  nothing inside may be Active or a GuiButton (must never swallow clicks)
--   NonInteractiveParts  paths (from the gui) of parts of an otherwise interactive gui that must not swallow clicks
UiSpec.Guis = {
	-- The HUD (ui/specs/RacerHud.ui.json). Roll entry is the top-centre compact
	-- animation; its enlarged showcase owns the AUTO toggle.
	RacerHud = {
		Source = "Client/RollToast/RacerUiController (Ui/RacerHud)",
		-- retired: the Speed read-out / speedometer RacerHud/Speed (design doc 4.13, owner 2026-11-01)
		-- retired as a button: Race, now hidden, only the layout anchor (docs/ROLL_ANIMATION_SPEC.md "Auto toggle")
		AlwaysOn = {
			"Money",
			"Turbo",
		},
		Readouts = { "Money", "Turbo" },
		NonInteractiveParts = { "Money", "Turbo" },
		Buttons = {
			-- Design doc 4.45 (owner 2026-11-17): TeamHud's OpenTeam covers the team minibar and opens Team Setup
			{ Path = "**/OpenTeam", Does = "toggle_panel", Panel = "RacerTeam/Panel" },
		},
	},
	-- Current persistent HUD entry points (docs/HUD_LAYOUT_SPEC.md). The generated
	-- RacerHud navigation/settings nodes remain hidden compatibility assets and are
	-- deliberately absent from this live inventory.
	HudChrome = {
		Source = "Client/HudChrome",
		AlwaysOn = {
			"Grid/Index",
			"Grid/Items",
			"Grid/Rebirth",
			"Grid/Rebirth/Badge",
			"ShopColumn/Quests",
			"ShopColumn/Shop",
			"ShopColumn/Summon", -- design doc 4.45 (owner 2026-11-17)
			"TopRight/Market",
			"AutoSlot/Auto",
			"UpgradeSlot/Upgrade",
			"TopRight/Daily",
			"TopRight/Settings",
		},
		Readouts = { "Grid/Rebirth/Badge" },
		Buttons = {
			{ Path = "Grid/Index", Does = "toggle_panel", Panel = "RacerIndex/Panel", Text = "Index" },
			{ Path = "Grid/Items", Does = "toggle_panel", Panel = "RacerBackpack/Panel", Text = "Items" },
			{ Path = "Grid/Rebirth", Does = "toggle_panel", Panel = "RacerRebirth/Panel", Text = "Rebirth" },
			{ Path = "ShopColumn/Shop", Does = "toggle_panel", Panel = "ShopUi/Backdrop", Text = "Shop" },
			-- Design doc 4.45 (owner 2026-11-17): under Shop, key G, attribute Panel "Sidekicks"; opens the summon page
			{ Path = "ShopColumn/Summon", Does = "toggle_panel", Panel = "RacerSidekicks/Canvas", Text = "Summon" },
			{ Path = "UpgradeSlot/Upgrade", Does = "toggle_panel", Panel = "RacerUpgrades/Panel", Text = "Upgrade" },
			{
				Path = "AutoSlot/Auto",
				Does = "remote",
				Remote = "SetAutoRace",
				Arg = "not_attr:AutoRacing", -- the opposite of the current AutoRacing attribute
				Text = "Auto", -- in every state (docs/ROLL_ANIMATION_SPEC.md "Auto toggle")
			},
			{
				Path = "TopRight/Daily",
				Does = "toggle_panel",
				Panel = "DailyBoosts/ModalBackdrop",
				Label = "Daily before claim; countdown after claim",
			},
			{ Path = "ShopColumn/Quests", Does = "toggle_panel", Panel = "DailyBoosts/ModalBackdrop", Text = "Quests" },
			{ Path = "TopRight/Market", Does = "toggle_panel", Panel = "MarketUi/Backdrop", Text = "Market" },
			{ Path = "TopRight/Settings", Does = "toggle_panel", Panel = "RacerSettings/Panel" },
		},
	},
	-- CAR INDEX modal (ui/specs/RacerIndex.ui.json; tiles built by Components.BakeIndex)
	RacerIndex = {
		Source = "Client/RollToast/RacerUiController (Ui/RacerIndex, Ui/RacerComponents)",
		Panels = { "Panel" },
		Buttons = {
			{
				Path = "Panel/Face/Header/Face/Close/Face",
				Does = "close_panel",
				Panel = "RacerIndex/Panel",
				Text = "X",
			},
			{
				Path = "Panel/Face/GridHost/Gallery/*/Equip",
				Does = "remote",
				Remote = "EquipCharacter",
				Arg = "tile_id", -- THAT tile's character id
				Count = "catalog", -- one per CharacterCatalog.All()
				DisabledWhen = "team_slot_1", -- only Team slot 1 shows "IN TEAM" and fires nothing; slots 2, 3 swap (design doc 4.2, UI audit A14)
				HiddenWhen = "undiscovered", -- undiscovered tiles have no Equip button
			},
		},
	},
	-- STATS modal (ui/specs/RacerStats.ui.json; rows built by Components.BakeStats)
	RacerStats = {
		Source = "Client/RollToast/RacerUiController (Ui/RacerStats, Ui/RacerComponents)",
		Panels = { "Panel" },
		Buttons = {
			{
				Path = "Panel/Face/Header/Face/Close/Face",
				Does = "close_panel",
				Panel = "RacerStats/Panel",
				Text = "X",
			},
			{
				Path = "Panel/Face/StatsHost/Rows/*/Plus",
				Does = "remote",
				Remote = "AllocateStat",
				Arg = "row_stat", -- THAT row's stat
				Count = "stats", -- one per GachaConfig.STATS
				DisabledWhen = "no_points_or_disabled_stat",
			},
			{
				-- The ASCEND tab (design doc 4.52, ASCENSION_SPEC 9.1): opens the Rebirth panel on its ASCEND view
				Path = "Panel/Face/Header/Face/RebirthTabs/AscendTab",
				Does = "local",
				Effect = "ascend_view",
				Count = "dynamic",
				ClickCoverage = "ui_ascension",
			},
		},
		DisabledStats = {}, -- Every implemented stat accepts allocation with free points.
		-- The header's free-points read-out (RacerStats.ui.json "1 FREE POINT"): exactly the server's StatPoints,
		-- singular for 1, plural otherwise ("0 FREE POINTS", "1 FREE POINT", "3 FREE POINTS").
		PointsLabel = "RacerStats/Panel/Face/Header/Face/Points",
		PointsText = { Singular = "%d FREE POINT", Plural = "%d FREE POINTS" },
	},
	-- SETTINGS modal (ui/specs/RacerSettings.ui.json): local preferences plus the read-only Player Profile category.
	RacerSettings = {
		Source = "Client/RollToast/RacerUiController (Ui/RacerSettings)",
		Panels = { "Panel" },
		Buttons = {
			{
				Path = "Panel/Face/Header/Face/Close/Face",
				Does = "close_panel",
				Panel = "RacerSettings/Panel",
				Text = "X",
			},
			{
				Path = "Panel/Face/Header/Face/CategoryTabs/SettingsTab",
				Does = "local",
				Effect = "settings_category",
				Text = "SETTINGS",
			},
			{
				-- The AUDIO tab (design doc 4.58, HUD_LAYOUT_SPEC 4, proposed): SOUND, the four sliders, ROLL SOUNDS
				Path = "Panel/Face/Header/Face/CategoryTabs/AudioTab",
				Does = "local",
				Effect = "audio_category",
				Text = "AUDIO",
			},
			{
				Path = "Panel/Face/Header/Face/CategoryTabs/ProfileTab",
				Does = "local",
				Effect = "profile_category",
				Text = "PLAYER PROFILE",
			},
			{
				-- The mute, saved (AudioSettings.Muted, design doc 4.58; SetAudioSettings ("Muted", on)): every Sound's
				-- effective volume (Volume times its SoundGroup chain) goes to 0, new ones too, with no whole-game
				-- DescendantAdded hook (lead 2026-11-30, PERF-08); label "OFF" while muted. In the AUDIO tab.
				Path = "Panel/Face/SoundRow/Face/SoundToggle/Face",
				Does = "remote",
				Remote = "SetAudioSettings",
				Effect = "mute",
				Label = "UiSpec.Settings.SoundText[not muted]",
			},
			{
				-- MASTER slider (AUDIO tab): the whole track is the hit box; drag shows at once, release sends
				-- SetAudioSettings ("Master", value 0-1 in 5 % steps). Driven through AudioSettings by ui_audio_settings.
				Path = "Panel/Face/MasterRow/Face/MasterSlider/Track",
				Does = "remote",
				Remote = "SetAudioSettings",
				ClickCoverage = "ui_audio_settings",
			},
			{
				-- MUSIC slider (AUDIO tab): the whole track is the hit box; drag shows at once, release sends
				-- SetAudioSettings ("Music", value 0-1 in 5 % steps). Driven through AudioSettings by ui_audio_settings.
				Path = "Panel/Face/MusicRow/Face/MusicSlider/Track",
				Does = "remote",
				Remote = "SetAudioSettings",
				ClickCoverage = "ui_audio_settings",
			},
			{
				-- SFX slider (AUDIO tab): the whole track is the hit box; drag shows at once, release sends
				-- SetAudioSettings ("Sfx", value 0-1 in 5 % steps). Driven through AudioSettings by ui_audio_settings.
				Path = "Panel/Face/SfxRow/Face/SfxSlider/Track",
				Does = "remote",
				Remote = "SetAudioSettings",
				ClickCoverage = "ui_audio_settings",
			},
			{
				-- AMBIENCE slider (AUDIO tab): the whole track is the hit box; drag shows at once, release sends
				-- SetAudioSettings ("Ambience", value 0-1 in 5 % steps). Driven through AudioSettings by ui_audio_settings.
				Path = "Panel/Face/AmbienceRow/Face/AmbienceSlider/Track",
				Does = "remote",
				Remote = "SetAudioSettings",
				ClickCoverage = "ui_audio_settings",
			},
			{
				-- ROLL SOUNDS pill (AUDIO tab): SetAudioSettings ("RollSounds", "All"); the picked one green
				Path = "Panel/Face/RollSoundsRow/Face/RollSoundsPill/All",
				Does = "remote",
				Remote = "SetAudioSettings",
				ClickCoverage = "ui_audio_settings",
			},
			{
				-- ROLL SOUNDS pill (AUDIO tab): SetAudioSettings ("RollSounds", "Rare+"); the picked one green
				Path = "Panel/Face/RollSoundsRow/Face/RollSoundsPill/RarePlus",
				Does = "remote",
				Remote = "SetAudioSettings",
				ClickCoverage = "ui_audio_settings",
			},
			{
				-- LocalPlayer attribute ReduceEffects (no shake, no flashes); label "ON" while effects are reduced
				Path = "Panel/Face/EffectsRow/Face/EffectsToggle/Face",
				Does = "local",
				Effect = "attr:ReduceEffects",
				Label = "UiSpec.Settings.EffectsText[ReduceEffects]",
			},
			{
				-- Session-local bird's-eye camera preference used while auto-racing
				Path = "Panel/Face/AutoRow/Face/AutoToggle/Face",
				Does = "local",
				Effect = "attr:TopDownView",
				Label = "TOP-DOWN VIEW [TopDownView]",
			},
			{
				-- LocalPlayer attribute TrackCamera (docs/CAMERA_SPEC.md), session-local; unset = ON
				Path = "Panel/Face/TrackCameraRow/Face/TrackCameraToggle/Face",
				Does = "local",
				Effect = "attr:TrackCamera",
				Label = "TRACK CAMERA [TrackCamera]",
			},
			{
				-- LocalPlayer attribute GhostRace (design doc 4.54, docs/GHOST_RACE_SPEC.md 7), session-local; unset = ON
				Path = "Panel/Face/GhostRow/Face/GhostToggle/Face",
				Does = "local",
				Effect = "attr:GhostRace",
				Label = "GHOST [GhostRace]",
			},
			{
				-- Opens Client/RollOptions' Auto Sell popup, the only way in (owner 2026-11-09)
				Path = "Panel/Face/AutoSellRow/Face/AutoSellToggle/Face",
				Does = "local",
			},
		},
	},
	-- REBIRTH modal, rebuilt (owner 2026-10-15, docs/REBIRTH_SPEC.md "Panel"): every node comes from
	-- ui/specs/RacerRebirth.ui.json (RebirthButton is a generated "button" node, so its clickable part is
	-- RebirthButton/Face and its text RebirthButton/Face/RebirthButtonLabel); RacerUiController only binds the live
	-- values. The old ComingSoon label and the runtime Status label are gone. UiSpec.Rebirth holds the nodes and texts.
	RacerRebirth = {
		Source = "Client/RollToast/RacerUiController (Ui/RacerRebirth)",
		Panels = { "Panel" },
		Buttons = {
			{
				Path = "Panel/Face/Header/Face/Close/Face",
				Does = "close_panel",
				Panel = "RacerRebirth/Panel",
				Text = "X",
			},
			{
				-- Asks the server (RemoteFunction Rebirth, no argument: the server decides everything). Disabled
				-- (Active false, fires nothing) below the level milestone. Rebirth milestones continue indefinitely.
				Path = "Panel/Face/RebirthButton/Face",
				Does = "remote",
				Remote = "Rebirth",
				Arg = "none",
				Text = "REBIRTH",
				DisabledWhen = "not_eligible",
			},
			-- Ascension (design doc 4.52, ASCENSION_SPEC 9): the ASCEND tab (shown from RebirthBest 20 or rank 1, so its
			-- count depends on the save) switches the panel to the ASCEND view; the view's button opens the confirm card,
			-- whose CONFIRM asks the server (RemoteFunction Ascend, no argument) and CANCEL closes it. Pressed through the
			-- real clicks ascend_* (the tab, ASCEND, CANCEL); CONFIRM through the panel's test seam in ui_ascension
			-- (Remotes.Ascend intercepted by ascend_spy in both).
			{
				Path = "Panel/Face/Header/Face/RebirthTabs/AscendTab",
				Does = "local",
				Effect = "ascend_view",
				Count = "dynamic",
			},
			{
				Path = "Panel/Face/Ascension/AscendButton",
				Does = "local",
				Effect = "ascend_confirm",
			},
			{
				Path = "Panel/Face/Ascension/Confirm/ConfirmButton",
				Does = "remote",
				Remote = "Ascend",
				Arg = "none",
				ClickCoverage = "ui_ascension",
			},
			{
				Path = "Panel/Face/Ascension/Confirm/CancelButton",
				Does = "local",
				Effect = "ascend_cancel",
			},
		},
	},
	-- The compact roll (docs/ROLL_ANIMATION_SPEC.md): top centre, directly UNDER the Race button. With no panel
	-- open its area is always reserved (the overlap checks place it there even while hidden between rolls); while any
	-- panel is open it is hidden (UiSpec.HiddenWhilePanelOpen, owner decision 2026-10-08). It is a button only while
	-- shown (Visible = false at rest: no invisible hitbox; shown at rest only while AutoRoll is false, with "AUTO OFF").
	-- Text is "": its parts draw it.
	-- Starter choice popup (design doc 4.21, 4.24): Enabled only for a new player. A save with rolls never sees it, so
	-- its Choose buttons are covered by ui_starter_pick (structure, no pick) and ServerTest Phase2Tests starter_pick_*.
	StarterPick = {
		Source = "Client/StarterPick",
		Overlay = true,
		Buttons = {
			{
				Path = "Dim/Panel/Cards/*/Choose",
				Does = "remote",
				Remote = "PickStarter",
				Count = "starter_picks",
				ClickCoverage = "ui_starter_pick",
				Text = "CHOOSE",
			},
		},
	},
	RollToast = {
		Source = "Client/RollToast",
		AlwaysOn = { "Toast" },
		Buttons = {
			{
				Path = "Toast",
				Does = "open_overlay",
				Overlay = "RollShowcase",
				Label = "the bare character art and Odds of the latest RollResult (no card)",
			},
		},
		NonInteractiveParts = { "FlyIcon" },
	},
	-- The enlarged view (ui/specs/RollShowcase.ui.json + parts added by Client/RollToast). An Overlay: exempt from the
	-- overlap rules while open; at rest nothing of it may be visible or clickable. UiSpec.Showcase holds its parts.
	RollShowcase = {
		Source = "Client/RollToast (Ui/RollShowcase)",
		Overlay = true,
		Buttons = {
			{ Path = "Backdrop", Does = "close_overlay", Overlay = "RollShowcase" }, -- a click off the card closes
			{
				Path = "AutoButton",
				Does = "remote",
				Remote = "SetAutoRoll",
				Arg = "not_attr:AutoRoll", -- does NOT close the view
				Label = "UiSpec.AutoRollText.Showcase[AutoRoll]",
			},
		},
	},
	LoserScreen = {
		Source = "Client/NpcRacerView",
		Overlay = true,
		Buttons = {},
		NonInteractive = true,
	},
	-- The world dim behind open panels (UiSpec.PanelDimmers); below the HUD, never takes a click.
	PanelDim = {
		Source = "Client/HudChrome",
		Buttons = {},
		NonInteractive = true,
	},
	-- "<Name> TAG IN!" / "TEAM EXHAUSTED +$X" toast (TEAM_AND_STAMINA_SPEC "HUD"): TextLabel Toast, hidden at rest.
	TeamToast = {
		Source = "Client/TeamToast",
		Buttons = {},
		NonInteractive = true,
	},
	-- "NEW BEST 0:12.34" (design doc 4.54, docs/GHOST_RACE_SPEC.md 6): TextLabel Toast, disabled at rest; judged by
	-- ui_ghost_race (UiGhostRace).
	GhostToast = {
		Source = "Client/GhostRun",
		Buttons = {},
		NonInteractive = true,
	},
	-- Squad Bonus chip beside the Turbo bar (design doc 4.50, docs/SQUAD_BONUS_SPEC.md): Frame Chip, display only, hidden
	-- with no bonus; judged by ui_squad_chip (UiSquad).
	SquadChip = {
		Source = "Client/SquadChip",
		Buttons = {},
		NonInteractive = true,
	},
	-- "CHECKPOINT BONUS x1.2 · $paid" (design doc 4.15): CanvasGroup Popup > TextLabel Bonus, hidden at rest.
	CheckpointBonusPopup = {
		Source = "Client/CheckpointBonusPopup",
		Buttons = {},
		NonInteractive = true,
	},
	-- Biome name on entering a new biome (design doc 4.17): CanvasGroup Popup > TextLabel BiomeName, hidden at rest.
	BiomeWelcome = {
		Source = "Client/BiomeWelcome",
		Buttons = {},
		NonInteractive = true,
	},
}

-- The ScreenGuis the Racer UI replaced (owner decision 2026-10-06): their scripts are disabled and they must not be
-- in PlayerGui (two HUDs at once). RacerHudConcept is an unused concept draft (ui/concept-draft): never shipped.
UiSpec.RemovedGuis = { "SpeedHud", "AutoRaceButton", "IndexUi", "StatsUi", "RollUi", "RacerHudConcept" }
UiSpec.LegacyControls = {
	Path = "RacerHud/RollControls",
	PhoneMaxHeight = 500,
	ResizeScenario = "ui_legacy_controls_resize",
	ResizeProtocol = "After RacerUiReady, resize real game viewport desktop (>500 high) -> phone (<=500) -> desktop. "
		.. "Wait at least two rendered frames at each size. Run ui_legacy_controls_resize with UiTestScenario; "
		.. "no observed resize is a failure, not a pass. Restore the original viewport afterwards.",
}

-- Scenarios ui-tester's tools can not perform (same rule as UiSpec.Clicks Manual, owner decision 2026-10-08): not in
-- UiScenarios.Names; the harness lists them as "[UITEST] MANUAL <name> reason=..." (not a pass, not a failure, never
-- blocking the gate). The owner runs them by hand with UiTestScenario (steps in the dashboard's Needs-you list); the
-- scenario still checks everything when run and fails without an observed resize.
UiSpec.ManualScenarios = {
	{
		Name = UiSpec.LegacyControls.ResizeScenario,
		Manual = "needs the real game viewport resized desktop (>500 high) -> phone (<=500) -> desktop; with the "
			.. "Device Simulator off automation can not resize the Studio game view (MCP has no window-resize input)",
	},
}

-- Labels whose text follows a server attribute (each button names what it shows).
UiSpec.AutoRollText = {
	Showcase = { [true] = "AUTO: ON", [false] = "AUTO: OFF" }, -- RollShowcase/AutoButton
}
UiSpec.Settings = {
	Title = "SETTINGS",
	CategoryAttribute = "Category",
	Categories = { Settings = "Settings", Audio = "Audio", Profile = "Profile" },
	SettingsTab = "RacerSettings/Panel/Face/Header/Face/CategoryTabs/SettingsTab",
	AudioTab = "RacerSettings/Panel/Face/Header/Face/CategoryTabs/AudioTab",
	ProfileTab = "RacerSettings/Panel/Face/Header/Face/CategoryTabs/ProfileTab",
	ProfileHost = "RacerSettings/Panel/Face/PlayerProfile",
	ProfileRows = { "TotalRolls", "BestRoll", "CharactersDiscovered", "Speed", "Luck", "SessionTime", "Ascension" },
	SoundText = { [true] = "ON", [false] = "OFF" }, -- [sound on]
	EffectsText = { [true] = "ON", [false] = "OFF" }, -- [ReduceEffects]
	ProbeVolume = 0.5, -- the test's own Sound (created and destroyed by the sound clicks) must follow the toggle
}
-- The Rebirth panel (ui_rebirth, clicks rebirth_*), rebuilt from the owner's reference image (2026-10-15,
-- docs/REBIRTH_SPEC.md "Panel"). Numbers come from Shared/RebirthConfig (NextMultiplier,
-- POINTS_PER_REBIRTH, Requirements(RebirthLevel).Money), leaderstats.Money and the RebirthLevel attribute, never
-- from the panel's pixels. Hidden = true: the node must NOT be shown (no node uses it now: SpeedReward is back, each
-- rebirth level gives +5% cruise, owner 2026-11-03, design doc 4.14).
-- Nodes are found BY NAME under the panel (the generator decides where the Face frames go): each must exist exactly
-- once below its Parent node (Parent "Panel" = RacerRebirth/Panel), be shown while the panel is open, lie inside its
-- Parent's rect and inside the panel at every UiSpec.Viewports entry, and have a row in UiResponsive.Nodes (so the
-- phone variant is really simulated) unless its Size and Position are scale-only (then it is the same at every variant). Class: the instance's class. Text: exact text; Contains: every piece must be
-- in the text; Colour: the heading's TextColor3 family (UiSpec.Rebirth.Colours).
UiSpec.Rebirth = {
	Panel = "RacerRebirth/Panel",
	Title = "RacerRebirth/Panel/Face/Header/Face/RebirthTabs/RebirthTab", -- the tab replaces the title (design doc 4.40)
	TitleText = "REBIRTH",
	Nodes = {
		{ Name = "Header", Parent = "Panel", Class = "Frame" },
		-- Overhangs: the Index-frame title sits over the header's top edge by design (c56aaf3, RacerUiController
		-- indexFrame places it at (168, -23, W - 266, 76)); it is judged apart from Close, not inside Header / Panel.
		{ Name = "Title", Parent = "Header", Class = "TextLabel", Overhangs = true },
		{ Name = "Close", Parent = "Header", Class = "Frame" },
		{ Name = "Warning", Parent = "Panel", Class = "Frame" },
		-- Design doc 4.46 rebirth frame: headings in ink and vermilion on the paper (was the 4.42 gold).
		{ Name = "WarningTitle", Parent = "Warning", Class = "TextLabel", Text = "WARNING", Colour = "vermilion" },
		{
			Name = "WarningText",
			Parent = "Warning",
			Class = "TextLabel",
			-- Rebirth resets Money only (design doc 4.14, owner 2026-11-01)
			Contains = { "Rebirth resets your Money", "(Robux purchases stay)" },
		},
		{ Name = "Rewards", Parent = "Panel", Class = "Frame" },
		{
			Name = "RewardsTitle",
			Parent = "Rewards",
			Class = "TextLabel",
			Text = "NEXT REBIRTH", -- UI audit A25: these are the next rebirth's rewards
			Colour = "ink", -- design doc 4.46: ink on paper (was the 4.42 gold)
		},
		{ Name = "LuckReward", Parent = "Rewards", Class = "Frame" },
		{ Name = "SpeedReward", Parent = "Rewards", Class = "Frame" },
		{ Name = "PointReward", Parent = "Rewards", Class = "Frame" },
		{ Name = "LuckRewardIcon", Parent = "LuckReward", Class = "ImageLabel" },
		{ Name = "LuckRewardCaption", Parent = "LuckReward", Class = "TextLabel" },
		{ Name = "SpeedRewardIcon", Parent = "SpeedReward", Class = "ImageLabel" },
		{ Name = "SpeedRewardCaption", Parent = "SpeedReward", Class = "TextLabel" },
		{ Name = "PointRewardIcon", Parent = "PointReward", Class = "ImageLabel" },
		{ Name = "PointRewardCaption", Parent = "PointReward", Class = "TextLabel" },
		{ Name = "Requirements", Parent = "Panel", Class = "Frame" },
		{
			Name = "RequirementsTitle",
			Parent = "Requirements",
			Class = "TextLabel",
			Text = "REQUIREMENTS",
			Colour = "ink", -- design doc 4.46: ink on paper (was the 4.42 gold)
		},
		{ Name = "Bar", Parent = "Requirements", Class = "Frame" },
		{ Name = "Fill", Parent = "Bar", Class = "Frame" },
		{ Name = "BarText", Parent = "Bar", Class = "TextLabel" },
		{ Name = "RebirthButton", Parent = "Panel", Class = "Frame" },
	},
	-- Each reward tile <Name> holds <Name>Icon (ImageLabel with a non-empty Image) and <Name>Caption (TextLabel), not
	-- overlapping (node ids are unique in the generator, so the tile name is the prefix; both are listed in Nodes).
	-- Caption = Format with the NEXT rebirth's gain: Multiplier tiles use RebirthConfig.NextMultiplier(RebirthLevel)
	-- = the luck multi of RebirthLevel + 1 (design doc 4.14), the NEXT TOTAL (x1.5 at level 0, x2 at level 1 ... x10, then x10 per
	-- rebirth to x100b at 20, the last; owner 2026-10-27 rev. 4, docs/REBIRTH_SPEC.md "Panel"), Next tiles call
	-- RebirthConfig[Next](RebirthLevel + 1), Points tiles RebirthConfig.NextPoints(RebirthLevel, RebirthBest), others read
	-- RebirthConfig[Config]. Percent: the value is shown x100, rounded.
	Tiles = {
		-- %s = HudFormat.Multi(next multiplier) ("x7.5", HUD spec section 8, owner 2026-10-27; was "x%.2f")
		{ Name = "LuckReward", Multiplier = true, Format = "%s Luck" },
		{ Name = "SpeedReward", Next = "SpeedBonus", Percent = true, Format = "+%d%% Speed" }, -- owner 2026-11-03
		-- the points the next rebirth gives: none until the level passes RebirthBest (design doc 4.52, RebirthConfig.NextPoints)
		{ Name = "PointReward", Points = true, Format = "+%d Stat Point", Plural = "+%d Stat Points" },
	},
	-- Phones (afff07c): these sections scroll in RebirthMiddle, from Rewards' top to the REBIRTH button's bottom, left of
	-- the button. There a node is judged by what the scroll window shows of it: clipped to that window for the panel
	-- and overlap checks, left out when scrolled out of view entirely.
	PhoneScrolled = { Rewards = true, Requirements = true },
	-- The panel's sections, shown together: no two may overlap (at every viewport).
	Sections = { "Header", "Warning", "Rewards", "Requirements", "RebirthButton" },
	-- Groups of nodes inside one section, shown together: no two of a group may overlap (at every viewport).
	Disjoint = {
		{ "Title", "Close" },
		{ "WarningTitle", "WarningText" },
		{ "RewardsTitle", "LuckReward", "SpeedReward", "PointReward" },
		{ "RequirementsTitle", "Bar" },
		{ "LuckRewardIcon", "LuckRewardCaption" },
		{ "SpeedRewardIcon", "SpeedRewardCaption" },
		{ "PointRewardIcon", "PointRewardCaption" },
	},
	BarFormat = "%s / %s", -- HudFormat.MoneyText(leaderstats.Money) / MoneyText(RebirthConfig.Requirements(RebirthLevel).Money)
	FillTolerance = 0.03, -- |Fill width / Fill parent width - clamp(Money / required, 0, 1)|
	-- Gone with the rebuild: no descendant of the panel may carry these names.
	Removed = { "ComingSoon", "Status" },
	Button = "RacerRebirth/Panel/Face/RebirthButton/Face",
	ButtonLabel = "RebirthButtonLabel", -- the generated label inside the button's Face
	ButtonText = "REBIRTH",
	-- What the button may show besides ButtonText: the server's replies (RebirthService.Rebirth, REBIRTH_SPEC item 4).
	-- "%s" = HudFormat.MoneyText(required Money). A label also passes when it starts with "REBIRTH COMPLETE".
	ButtonReplies = {
		"Reach %s",
		"Stop Auto before rebirthing",
		"Please wait",
		"Data not loaded",
		"Stats not ready",
		"Travelling", -- W2-02: a travelling player (Server/WorldTravel's freeze); shown as is
	},
	-- What the rebirth_travelling_reply_readable click's Prepare.Before saw of ButtonLabel: every Text it took from before the
	-- click (the reply reverts to ButtonText 2.5 s after the answer, often before an After runs past Waits.ClickSettle).
	-- Texts = { string }; Missing = true when the label was not found.
	ReplyWatch = {},
	-- TextColor3 / BackgroundColor3 families (0..1 channels): gold = the 4.42 heading colour (AnimeSkin Section role,
	-- UI audit G11, c56aaf3; were red, yellow, purple); green = the 4.42 met bar fill; ink and vermilion = the 4.46
	-- headings and met bar fill.
	Colours = {
		gold = function(c)
			return c.R >= 0.8 and c.G >= 0.6 and c.B <= 0.45 and c.R >= c.G
		end,
		red = function(c)
			return c.R >= 0.6 and c.G <= 0.45 and c.B <= 0.45
		end,
		yellow = function(c)
			return c.R >= 0.6 and c.G >= 0.6 and c.B <= 0.45
		end,
		purple = function(c)
			return c.R >= 0.4 and c.B >= 0.5 and c.G <= c.R - 0.15 and c.G <= c.B - 0.15
		end,
		green = function(c)
			return c.G >= 0.5 and c.G >= c.R + 0.15 and c.G >= c.B + 0.15
		end,
		-- Design doc 4.46: ink (#2E1E16) and vermilion (#C8302C), both readable on the parchment (#EFE3C8).
		ink = function(c)
			return math.max(c.R, c.G, c.B) <= 0.4 and c.R >= c.B
		end,
		vermilion = function(c)
			return c.R >= 0.7 and c.G <= 0.3 and c.B <= 0.3
		end,
	},
}
-- The HUD (ui/specs/RacerHud.ui.json). Gaps are the spec's offsets (they are not scaled by the UIScale k).
UiSpec.Hud = {
	Race = "RacerHud/Race/Face", -- hidden: geometry only, the anchor the Toast and the panel bands read
	-- docs/ROLL_ANIMATION_SPEC.md "Auto toggle": a tile in the bottom pair, label "Auto" in every state (design doc 4.40)
	Auto = "HudChrome/AutoSlot/Auto",
	Daily = "HudChrome/TopRight/Daily",
	AutoLabel = "Auto",
	AutoTintWait = 2, -- s: past the 1 s pending lock, the icon shows AutoRacing
	-- Design doc 4.40 "HUD layout" (split L/R): Quests and Shop are the right column, top to bottom; Market is a
	-- top-right pill (4.40 "Market pill and Bosses button", owner 2026-11-10)
	Shop = "HudChrome/ShopColumn/Shop",
	Quests = "HudChrome/ShopColumn/Quests",
	Market = "HudChrome/TopRight/Market",
	Grid = "HudChrome/Grid", -- the left column: Index, Items, Rebirth
	Summon = "HudChrome/ShopColumn/Summon", -- design doc 4.45 (owner 2026-11-17): under Shop, key G
	ShopColumn = "HudChrome/ShopColumn", -- the right column: Quests, Shop, Summon
	ColumnSize = 3, -- buttons in the left column: NavButtons 1-3; the rest (4-6) are the right column
	RightColumnSize = 3,
	ColumnGap = 8, -- px between stacked buttons (each holder's UIListLayout Padding; a phone's UIScale only shrinks it)
	Cell = Vector2.new(84, 94), -- one button before its holder's UIScale: a 72 px icon + 12, the icon + a 22 px label
	-- retired: GridColumns / GridGap (the 2-column block) and GoldTiles (the gold-frame tile art), owner 2026-11-10
	-- Design doc 4.40 "Icon style": every column button and the Auto / Upgrade pair are a transparent ImageButton
	-- (BackgroundTransparency 1, Image "") whose ImageLabel "Icon" shows the HudIcons entry of the button's name. No
	-- option A wood (a child Frame "Plaque", design doc 4.46) in either world: 4.46 "HUD look", owner 2026-11-24
	IconButtons = {
		"HudChrome/Grid/Index",
		"HudChrome/Grid/Items",
		"HudChrome/Grid/Rebirth",
		"HudChrome/ShopColumn/Quests",
		"HudChrome/ShopColumn/Shop",
		"HudChrome/ShopColumn/Summon",
		"HudChrome/AutoSlot/Auto",
		"HudChrome/UpgradeSlot/Upgrade",
	},
	TopRight = "HudChrome/TopRight",
	TopRightButtons = { "Daily", "Market", "Settings" }, -- exactly these GuiObjects, in this LayoutOrder (design doc 4.40)
	-- Design doc 4.40: Stats is a tab of the Rebirth panel, one strip in each panel's header
	StatsTab = "RacerRebirth/Panel/Face/Header/Face/RebirthTabs/StatsTab",
	TopRow = {
		"HudChrome/TopRight/Daily",
		"HudChrome/TopRight/Market",
		"HudChrome/TopRight/Settings",
	},
	RaceLabel = "RacerHud/Race/Face/RaceLabel",
	RaceTop = 72, -- px from the screen top (IgnoreGuiInset) to the Race button's top edge, below the top bar
	NavButtons = {
		"HudChrome/Grid/Index",
		"HudChrome/Grid/Items",
		"HudChrome/Grid/Rebirth",
		"HudChrome/ShopColumn/Quests",
		"HudChrome/ShopColumn/Shop",
		"HudChrome/ShopColumn/Summon",
	},
	-- Design doc 4.40 split L/R, top to bottom: Index, Items, Rebirth on the LEFT edge; Quests, Shop on the RIGHT
	-- (4.45, owner 2026-11-17: Summon under Shop)
	NavLabels = { "Index", "Items", "Rebirth", "Quests", "Shop", "Summon" },
	NavMaxLeftGap = 32, -- px from the screen's left edge to the left column (and the right edge to the right column)
	-- retired: Speed, SpeedIcon, SpeedDial, SpeedValue (the speedometer and cruise read-out, design doc 4.13, owner 2026-11-01)
	Money = "RacerHud/Money",
	MoneyValue = "RacerHud/Money/MoneyValue",
	-- Owner 2026-11-10 (design doc 4.40): no box or border behind Money or Gems, no UNBANKED line (the run bank is
	-- gone); the Gems row sits directly under MoneyValue, inside Money. Retired paths must stay absent. Owner 2026-11-24
	-- (design doc 4.46 "HUD look", both worlds): option A's lacquer plates (MoneyLacquer, GemsLacquer, 4.46)
	-- are retired with it, so nothing inside Money draws a box.
	Gems = "RacerHud/Money/Gems",
	GemsValue = "RacerHud/Money/Gems/GemsValue",
	RetiredMoneyParts = {
		"RacerHud/Money/MoneyPlate",
		"RacerHud/Money/Unbanked",
		"RacerHud/Gems",
		"RacerHud/Money/MoneyLacquer",
		"RacerHud/Money/Gems/GemsLacquer",
	},
	-- The 4.40 read-outs: the game font (no kit font: not Permanent Marker, not Kalam) and a blue Gems gradient, top
	-- to bottom (option A's was gold).
	ReadoutFont = Enum.Font.FredokaOne, -- UiTheme.Font
	GemsGradient = { Color3.fromRGB(150, 235, 255), Color3.fromRGB(50, 130, 255) },
	RetiredMoneyText = "UNBANKED", -- no HUD label starts with it
	GemsUnderGap = 16, -- px: most the Gems row's top may sit below MoneyValue's bottom
	GemsLeftTolerance = 8, -- px: Gems row's left edge vs MoneyValue's left edge
	-- The checkpoint payout notice (UiTestSetup cash_out_notice): a MotionFloat under Money with this text.
	CashOutNotice = { Amount = 1234, Prefix = "Cashed out +", Wait = 1 },
	-- Counters with a text gradient (section 9): a UIGradient child on each.
	GradientLabels = { "RacerHud/Money/MoneyValue", "RacerHud/Money/Gems/GemsValue" },
	Turbo = "RacerHud/Turbo",
	TurboFill = "RacerHud/Turbo/Face/TurboFill",
	TurboLabel = "RacerHud/Turbo/Face/TurboLabel",
	TurboBottomGap = { Desktop = 22, Phone = 16 }, -- px from the screen bottom to the TURBO LUCK bar's bottom edge
	Settings = "HudChrome/TopRight/Settings",
	PointsBadge = "HudChrome/Grid/Rebirth/Badge",
	BottomGap = { Desktop = 22, Phone = 16 }, -- px: Money (bottom left) and TURBO bar bottom edges
	SideGap = { Desktop = 22, Phone = 12 }, -- px: Money's left edge from the screen side
}

-- The top controls (owner-approved layout, CLAUDE.md + ui/specs/RacerHud.ui.json, reconfirmed 2026-10-08): the Auto
-- pill (docs/ROLL_ANIMATION_SPEC.md "Auto toggle"; ui_layout autorace_top_centre_x / autorace_below_topbar now hold
-- its hidden anchor RacerHud/Race in place) and Settings in the top-right corner (ui.json: AnchorPoint (1, 0), Position (1, -12, 0, 12)). Both stay reachable while
-- any pop-up panel is open: no open panel may cover either of them (ui_layout panel_clear_of_top_controls_*).
UiSpec.TopControls = {
	Race = UiSpec.Hud.Auto,
	Settings = UiSpec.Hud.Settings,
	SettingsMaxRightGap = 32, -- px from the screen's right edge to Settings' right edge
	SettingsMaxTopGap = 32, -- px from the screen's top edge (IgnoreGuiInset) to Settings' top edge
}

-- TURBO LUCK bar (ui/specs/RacerHud.ui.json "Live turbo progress meter"): the server's TurboCount / TurboEvery
-- (upgrade tree; fallback GachaConfig TurboProgress(Rolls) / TURBO_EVERY before they arrive). A turbo roll shows
-- "TURBO x<multi>!" (multi = the RollResult's, = the player's TurboMulti attribute) then the bar is back to 0.
UiSpec.Turbo = {
	LabelFormat = "TURBO LUCK %d/%d",
	PopFormat = "TURBO x%s!",
	FillTolerance = 0.03, -- |Fill width / bar width - TurboCount / TurboEvery|
	FillQuiet = 0.3, -- s since the last roll before the fill is judged (RacerUiController's tween is 0.2 s, its snap 0.25 s)
	FallbackMulti = 30, -- UpgradeConfig.BASE_TURBO.Multi (no Turbo tier owned; 10 before c80e4de)
}

-- Pop-up panels are mutually exclusive: opening one hides the others (Client/PanelSwitch, used by the buttons).
-- Names maps each declared panel to its PanelSwitch name. ui_panels and the open_*_while_*_open clicks enforce it.
UiSpec.PanelSwitch = {
	Module = "PanelSwitch", -- ModuleScript in StarterPlayerScripts.Client
	Names = {
		["RacerIndex/Panel"] = "Index",
		["RacerStats/Panel"] = "Stats",
		["RacerSettings/Panel"] = "Settings",
		["RacerRebirth/Panel"] = "Rebirth",
		["RacerBackpack/Panel"] = "Backpack",
		["RacerUpgrades/Panel"] = "Upgrades",
		["ShopUi/Backdrop"] = "Shop",
		["DailyBoosts/ModalBackdrop"] = "Daily",
		["MarketUi/Backdrop"] = "Market",
		["CheckpointUi/Panel"] = "Checkpoints",
		["RacerSidekicks/Canvas"] = "Sidekicks", -- the galaxy summon screen (owner 2026-11-12)
		["RacerTeam/Panel"] = "Team", -- design doc 4.40 (owner 2026-11-12): the Team panel (UiTeam)
	},
}

-- Money market (Client/MarketUi; docs/HUD_LAYOUT_SPEC.md section 2 "Market", owner 2026-10-16: the Backpack look).
-- Backdrop is the full-screen dim, NON-interactive Frame (owner 2026-10-20, docs/HUD_LAYOUT_SPEC.md section 6: HUD
-- tiles stay clickable while it is open; a click on empty screen that no GUI processed closes it, click
-- close_market_outside); Panel holds Header (square red X),
-- side Tabs (one per MarketConfig.Items kind), the tile Grid of the selected kind and the Detail pane of the selected
-- tile. UiSpec.Market holds the parts; ui_market and the market_* clicks check them.
UiSpec.Guis.MarketUi = {
	Source = "Client/MarketUi",
	Panels = { "Backdrop" },
	Buttons = {
		{ Path = "Backdrop/Panel/Header/Close", Does = "close_panel", Panel = "MarketUi/Backdrop", Text = "X" },
		{ Path = "Backdrop/Panel/Tabs/TrailTab", Does = "local", Effect = "market_tab:Trail" },
		{ Path = "Backdrop/Panel/Tabs/AuraTab", Does = "local", Effect = "market_tab:Aura" },
		{ Path = "Backdrop/Panel/Tabs/PotionTab", Does = "local", Effect = "market_tab:Potion" },
		{
			-- One tile per MarketConfig.Items[<shown kind>] entry, named <Kind>_<Id> (ui_market counts them)
			Path = "Backdrop/Panel/Grid/*",
			Does = "local",
			Effect = "market_select", -- Detail shows THAT tile's item
			Count = "dynamic",
		},
		{
			-- BUY (not owned, and every potion) invokes MarketPurchase(kind, id) for the item the Detail pane shows.
			-- An owned trail / aura shows the team slot buttons; Action stays below MAX_COPIES copies (u4, Client/SlotPicker).
			Path = "Backdrop/Panel/Detail/Action",
			Does = "remote",
			Remote = "MarketPurchase",
			Arg = "detail_kind_id",
			Label = "UiSpec.Market.ActionText",
		},
		{
			-- Replace the old EQUIP / EQUIPPED Action (design doc 4.13: one aura and one trail per team slot): Slot<n>
			-- invokes MarketEquip(kind, id, n), or MarketEquip(kind, nil, n) when the item is already on slot n.
			-- ui_market checks their state for the owned item it shows.
			Path = "Backdrop/Panel/Detail/Slots/*",
			Does = "remote",
			Remote = "MarketEquip",
			Arg = "slot_kind_id",
			Count = "dynamic",
			ClickCoverage = "ui_market",
		},
	},
}

UiSpec.Guis.RacerBackpack = {
	Source = "Client/BackpackUi",
	Panels = { "Panel" },
	Buttons = {
		{ Path = "Panel/Header/Close", Does = "close_panel", Panel = "RacerBackpack/Panel", Text = "X" },
		{ Path = "Panel/Tabs/MiscTab", Does = "local", Effect = "backpack_category", Text = "Misc" },
		{ Path = "Panel/Tabs/TrailsTab", Does = "local", Effect = "backpack_category", Text = "Trails" },
		{ Path = "Panel/Tabs/AurasTab", Does = "local", Effect = "backpack_category", Text = "Auras" },
		-- Owner 2026-10-20 (docs/HUD_LAYOUT_SPEC.md section 3): the Characters tab (was Cars, WORLD_REDESIGN_SPEC
		-- section 1) lists the owned characters (UiSpec.Backpack).
		{ Path = "Panel/Tabs/CharactersTab", Does = "local", Effect = "backpack_category", Text = "Characters" },
		{ Path = "Panel/Tabs/SidekicksTab", Does = "local", Effect = "backpack_category", Text = "Sidekicks" },
		{ Path = "Panel/Tabs/RelicsTab", Does = "local", Effect = "backpack_category", Text = "Relics" },
		-- Characters tab: both open a confirmation (Client/ItemMenu, design doc 4.41); the sale itself is its Yes.
		{ Path = "Panel/SellSpares", Does = "local" },
		{ Path = "Panel/Header/Toolbar/MassSell", Does = "local" },
		{ Path = "Panel/MassBar/SelectAll", Does = "local" },
		{ Path = "Panel/MassBar/Sell", Does = "local" },
		{ Path = "Panel/MassBar/Cancel", Does = "local" },
		-- Characters tab only (design doc 4.22): cycles Rarity / Speed / Stamina; default order stays RarityOrder.
		{
			Path = "Panel/Header/Toolbar/Sort",
			Does = "local",
			Effect = "backpack_sort",
			ClickCoverage = "ui_backpack_characters",
		},
		{
			-- Misc tiles invoke UseBoost(id); Trails / Auras / Characters tiles only pick the item (no remote); on the
			-- Trails / Auras tabs the slot buttons below put it on a slot (u4, Client/SlotPicker). Owner 2026-11-12 (4.40):
			-- the Characters tab has no team slot buttons; the Team panel (RacerTeam, UiTeam) sets the Team.
			Path = "Panel/Items/*",
			Does = "remote",
			Remote = "UseBoost",
			Arg = "item_id",
			Count = "dynamic",
			ClickCoverage = "ui_motion_dynamic",
		},
		{
			-- Replace the old tile equip: Slot<n> invokes MarketEquip(kind, id or nil, n) (Trails / Auras). Owner
			-- 2026-11-12 (4.40): not shown on the Characters tab (ui_backpack_characters backpack_characters_no_team_slots).
			Path = "Panel/Slots/*",
			Does = "remote",
			Remote = "MarketEquip",
			Arg = "slot",
			Count = "dynamic",
			ClickCoverage = "ui_backpack_characters",
		},
	},
}

-- Team Setup page (design doc 4.45, owner 2026-11-17, replaces layout A of 4.40; docs/TEAM_AND_STAMINA_SPEC.md "Team Setup
-- page", docs/team_setup_contract.md). UiSpec.Team holds the parts and UiTeam the contract; the team_* clicks edit a local
-- draft and Deploy sends it through the real SetTeam.
UiSpec.Guis.RacerTeam = {
	Source = "Client/TeamUi",
	Panels = { "Panel" },
	Buttons = {
		{ Path = "Panel/Header/Close", Does = "close_panel", Panel = "RacerTeam/Panel", Text = "X" },
		{ Path = "Panel/Header/BonusButton", Does = "local", Effect = "team_bonus_popover" },
		-- Altar<n> selects that slot; Remove (shown on the selected occupied altar) takes its member off the draft
		{ Path = "Panel/Altars/*", Does = "local", Effect = "team_select_altar", Count = "dynamic" },
		{ Path = "Panel/Altars/*/Remove", Does = "local", Effect = "team_draft_remove", Count = "dynamic" },
		-- Ledger rows (owner 2026-11-19, 4.45 T2, 4106ece): a tap on Row<n> picks that slot, as a tap on Altar<n> does
		{ Path = "Panel/LedgerRows/*", Does = "local", Effect = "team_select_altar", Count = "dynamic" },
		{ Path = "Panel/Tray/Tabs/Characters", Does = "local", Effect = "team_tab" },
		{ Path = "Panel/Tray/Tabs/Sidekicks", Does = "local", Effect = "team_tab" },
		{ Path = "Panel/Tray/Sort", Does = "local", Effect = "team_sort", ClickCoverage = "ui_team" },
		-- A roster card puts the character on the selected altar in the draft (no remote); on the Sidekicks tab a card
		-- then an occupied altar invokes SidekickEquip at once.
		{ Path = "Panel/Tray/Roster/*", Does = "local", Effect = "team_pick", Count = "dynamic" },
		-- Quick Setup: TeamQuickPick(draft) fills the draft's empty slots; Deploy: SetTeam(draft). RemoteFunctions: the
		-- team_* clicks judge the Team the server answers with (UiTeam After hooks).
		{ Path = "Panel/QuickSetup", Does = "remote", Remote = "TeamQuickPick", Arg = "draft" },
		{ Path = "Panel/Deploy", Does = "remote", Remote = "SetTeam", Arg = "draft" },
		{ Path = "Panel/ConfirmClose/Deploy", Does = "remote", Remote = "SetTeam", Arg = "draft" },
		{ Path = "Panel/ConfirmClose/Discard", Does = "close_panel", Panel = "RacerTeam/Panel" },
	},
}
-- The shared Sakura transition (Client/UiTransition) and the Team Setup tooltip (Client/UiTooltip): display only.
UiSpec.Guis.UiTransition = { Source = "Client/UiTransition", Overlay = true, Buttons = {}, NonInteractive = true }
UiSpec.Guis.UiTooltip = { Source = "Client/UiTooltip", Buttons = {}, NonInteractive = true }

-- Robux Shop (Client/ShopUi; docs/GAMEPASS_SHOP_SPEC.md, owner rewrite 2026-10-16). Cards are found BY NAME under
-- their section ("**" = any depth): the spec fixes the names, not the wrapper frames. UiSpec.Shop holds the parts.
UiSpec.Guis.ShopUi = {
	Source = "Client/ShopUi",
	Panels = { "Backdrop" },
	Buttons = {
		{ Path = "Backdrop/Panel/Close", Does = "close_panel", Panel = "ShopUi/Backdrop", Text = "X" },
		{
			-- Codes: sends the Input text to the server (RemoteFunction RedeemCode); Status shows the reply
			Path = "Backdrop/Panel/Items/Codes/**/Redeem",
			Does = "remote",
			Remote = "RedeemCode",
			Arg = "input_text",
		},
		{
			-- Every price button. Id 0: "Coming soon", a click does nothing; id > 0: PromptGamePassPurchase /
			-- PromptProductPurchase (Roblox's own prompt, no game remote). ui_shop counts them per section.
			Path = "Backdrop/Panel/Items/**/Buy",
			Does = "local",
			Effect = "prompt_purchase_or_nothing",
			Count = "dynamic",
		},
	},
}

-- The Shop's parts (docs/GAMEPASS_SHOP_SPEC.md section 1). Sections are direct children of Items, top to bottom in
-- this order. Cards: a Frame named by the item Id somewhere under its section, holding exactly one "Buy" TextButton:
-- Gamepasses = MonetizationConfig.Gamepasses, Potions = Products with Section
-- "Potions" plus the Bundle banner (Frame "Bundle", the Section "Bundle" product), ServerLuck = Section "ServerLuck".
UiSpec.Shop = {
	Gui = "ShopUi",
	Panel = "ShopUi/Backdrop/Panel",
	Close = "ShopUi/Backdrop/Panel/Close",
	CloseText = "X",
	Items = "ShopUi/Backdrop/Panel/Items",
	-- No Featured section: gamepass cars are removed and there are no gamepass characters (design doc section 4.1,
	-- owner 2026-10-28; CharacterCatalog.Passes() is always empty).
	Sections = { "Gamepasses", "Potions", "ServerLuck", "Codes", "Thanks" },
	SectionTitles = { Gamepasses = "Gamepasses", Potions = "Potions", Codes = "Codes" },
	Bundle = "Bundle",
	BuyName = "Buy",
	ComingSoon = "Coming soon", -- id 0 (GamepassId / ProductId)
	-- MonetizationConfig.PaidLuck while PaidRandomRestricted is not false (Client/ShopUi refreshBlocked, design doc section 6)
	Restricted = "Not available",
	-- An owned gamepass character (attribute Pass_<characterId>): its Featured button equips it (docs/GAMEPASS_CARS_SPEC.md, owner
	-- 2026-10-20, later than GAMEPASS_SHOP_SPEC section 2's "Owned"): "Equipped" while it is EquippedCharacter, else "Equip".
	OwnedCharacter = { Equip = "Equip", Equipped = "Equipped" },
	ThanksText = "Thanks for your support!",
	Codes = { Input = "Input", Redeem = "Redeem", Status = "Status" },
	-- The text the redeem click types: never a real code (Server/CodeConfig keys are upper case words; this has a
	-- prefix no code uses), so the real RedeemCode answers "Invalid code" and saves nothing.
	TestCode = "UITEST-NOT-A-CODE",
	-- What Status may show after the redeem click: the server's replies for a bad code (SHOP_PURCHASES_SPEC 3)
	BadCodeReplies = { "Invalid code", "Please wait", "Data not loaded" },
	ReplyWait = 4, -- s for the reply to show
}

-- The Market's parts (docs/HUD_LAYOUT_SPEC.md section 2 "Market"). Tab -> MarketConfig.Items kind; tiles are
-- Grid/<Kind>_<Id>; Detail parts by name directly under Detail.
UiSpec.Market = {
	Gui = "MarketUi",
	Panel = "MarketUi/Backdrop/Panel",
	Header = "MarketUi/Backdrop/Panel/Header",
	Close = "MarketUi/Backdrop/Panel/Header/Close",
	CloseText = "X",
	Tabs = "MarketUi/Backdrop/Panel/Tabs",
	TabKinds = { TrailTab = "Trail", AuraTab = "Aura", PotionTab = "Potion" },
	TabOrder = { "TrailTab", "AuraTab", "PotionTab" }, -- top to bottom (side tabs)
	Grid = "MarketUi/Backdrop/Panel/Grid",
	TileFormat = "%s_%s", -- Kind, Id
	Detail = "MarketUi/Backdrop/Panel/Detail",
	DetailParts = {
		{ Name = "Name", Class = "TextLabel" },
		{ Name = "Rarity", Class = "TextLabel" },
		{ Name = "Preview", Class = "ViewportFrame" },
		-- Since the Market restyle (016c467) Price is a Frame row; its TextLabel "Value" (PriceText) holds the text
		{ Name = "Price", Class = "Frame" },
		{ Name = "Description", Class = "TextLabel" },
		{ Name = "Action", Class = "TextButton" },
	},
	-- Action label for the shown item: BUY shows for potions and for trails / auras below MAX_COPIES copies. EQUIP /
	-- EQUIPPED retired: an owned trail / aura also shows Slots; Action hides at the cap (design doc 4.13).
	ActionText = { Buy = "BUY" },
	Slots = "Slots", -- Detail/Slots: one TextButton Slot<n> per team slot (MarketConfig.SLOTS), Title "SLOT n" / "REMOVE n"
	SlotTitle = "SLOT %d", -- slot n does not hold the shown item
	SlotRemoveTitle = "REMOVE %d", -- slot n holds it (attribute MarketConfig.SlotAttribute(n, kind) == id)
	-- The tile the market_select_tile click picks (a potion: shown to every player, never owned-only); not the first
	-- potion, so selecting it really changes Detail.
	SelectKind = "Potion",
	SelectId = "SpeedII",
	-- The price text inside Detail/Price
	PriceText = "Value",
	-- Owner 2026-10-28 (docs/HUD_LAYOUT_SPEC.md section 6): on phones (viewport height <= PhoneMaxHeight) the Market
	-- shows its Grid only (Detail hidden); tapping a tile swaps Grid for Detail, whose Back button (a TextButton whose
	-- label contains BackText) swaps back. Desktop keeps Grid and Detail side by side.
	PhoneMaxHeight = 500,
	Back = "MarketUi/Backdrop/Panel/Detail/Back",
	BackText = "BACK",
	-- Client/MarketUi fitTabs: a UIScale "Scale" in each side tab (not on the rail), fitted to the rail's height.
	-- Mirrored so the layout solver models it at every viewport (UiScenarios marketTabScale). PhoneMin: Market and
	-- Backpack, on phones (height <= PhoneMaxHeight) the tabs may shrink to it so every tab stays inside the rail
	-- (6365809, section 6 no overlap).
	TabFit = { ScaleName = "Scale", RailWidth = 96, TabSize = 96, Gap = 10, Min = 0.4, PhoneMin = 0.1, Max = 1 },
}

-- Panels fitted by Client/PanelBand.Fit (docs/HUD_LAYOUT_SPEC.md: between the left grid and the Shop column, below the
-- Race button, above the TURBO LUCK bar and the Money read-out). Value = the panel's max width (mirrored from the
-- client's Band.Fit call; the band rule itself is the spec). The layout solver fits them like PanelBand does, and an
-- AnimeAspect constraint on one of them like the engine does (UiShopMarket.BandFit ratio).
-- PanelFrame.Attach: the frame's width, AnimeSkin.Units.W (design doc 4.42 "Wider panels"); BoostDailyUi: MaxWidth 1200.
UiSpec.BandPanels = {
	["ShopUi/Backdrop/Panel"] = 1200,
	["MarketUi/Backdrop/Panel"] = 1200,
	["CheckpointUi/Panel"] = 1200,
	["DailyBoosts/ModalBackdrop/Modal"] = 1200,
	["RacerBackpack/Panel"] = 1200, -- its frame is 670 tall, not 620 (4.46 Items; UiResponsive.FrameHeights)
	-- the duel panels (owner 2026-12-21, DUEL_SPEC 3 rewritten: in the shared band like every other panel)
	["DuelUi/PickPanel"] = 1200,
	["DuelUi/InvitePanel"] = 1200,
	["RelayUi/RelayPanel"] = 1200, -- Client/RelayUi: AnimeSkin.Units.W (docs/RELAY_SPEC.md section 7, 2026-12-21)
	["RelayUi/InvitePanel"] = 1200,
	-- retired: RacerTeam/Panel, Team Setup is a full-screen page (design doc 4.45, owner 2026-11-17)
	-- retired: RacerWelcome/Panel, no offline credit (design doc 4.19, owner 2026-11-03)
}
UiSpec.Band = {
	Race = "RacerHud/Race", -- hidden: stays the band's anchor (docs/ROLL_ANIMATION_SPEC.md "Auto toggle")
	Turbo = "RacerHud/Turbo",
	Grid = "HudChrome/Grid",
	ShopColumn = "HudChrome/ShopColumn", -- design doc 4.40 split L/R: the band stops Gap short of the right column too
	Money = "RacerHud/Money",
	Gap = 8,
	-- Design doc 4.42 "Panel size" (Client/PanelBand REACH_UP / REACH_DOWN): the band top rises this far over the
	-- hidden Race anchor's bottom + Gap (never above inset + Gap), and its bottom sits this far above the TURBO bar.
	ReachUp = 24,
	ReachDown = 4,
	-- No minimum size: PanelBand.Fit never makes a panel larger than the band (HUD_LAYOUT_SPEC section 6, no overlap;
	-- the old 240x160 floor pushed panels over the Race button on short phones, e72e9fc).
}

-- Owner 2026-10-28 (design doc 4.27): at viewport height <= StackMaxHeight the Items / Upgrade
-- pair stacks ABOVE the LEVEL bar (both bottoms at or above the Level top and the Money top) and overlaps none of
-- Clear; elsewhere it stays beside the bars (Auto right edge = bars left - SlotGap, Upgrade left = bars right +
-- SlotGap, icon centre on the gap between Level and Turbo). On desktop the pair is never shrunk (pair UIScale =
-- BottomScale exactly); tablet_4x3 may shrink (design doc 4.27). Expected rects at 667x375 from the brief (screen pixels, +-Tol).
UiSpec.HudPair = {
	-- The slot holders (one CELL each, scaled by their UIScale "Scale"), not the buttons inside
	Auto = "HudChrome/AutoSlot",
	Items = "HudChrome/AutoSlot", -- design doc 4.40: Auto took the slot Items left; hudPairChecks still reads it under this key
	Upgrade = "HudChrome/UpgradeSlot",
	Level = "RacerHud/Level",
	Turbo = "RacerHud/Turbo",
	Money = "RacerHud/Money",
	-- retired: RacerHud/Speed (design doc 4.13, owner 2026-11-01). RacerHud/Level stays: it is the team row's frame (TeamHud)
	Clear = {
		"RacerHud/Money",
		"RacerHud/Level",
		"RacerHud/Turbo",
		"HudChrome/Grid",
		"HudChrome/ShopColumn",
	},
	StackMaxHeight = 400,
	HideMaxHeight = 500, -- DD 4.27 (owner 2026-12-09): the pair hides under an open panel here (PanelBandMath.PHONE_MAX_HEIGHT)
	SlotGap = 10,
	BottomScale = 0.75,
	IconMid = 36 / 94, -- HudChrome ICON_MID = ICON / 2 / CELL.Y, ICON 72, CELL.Y 94 (design doc 4.40)
	Tol = 2,
	Stacked = {
		-- 844x390 is <= StackMaxHeight, so it stacks like 667x375 (it was listed in Beside against this table's own rule).
		{
			Viewport = "phone_landscape",
			Items = { x0 = 273, x1 = 316, y0 = 228, y1 = 276 },
			Upgrade = { x0 = 528, x1 = 571, y0 = 228, y1 = 276 },
		},
		-- Upgrade x was outside the Speed read-out (482..525); Speed is retired (design doc 4.13, owner 2026-11-01), so
		-- it sits StackGap outside the bars.
		{
			Viewport = "phone_small_landscape",
			Items = { x0 = 187, x1 = 229, y0 = 217, y1 = 264 },
			Upgrade = { x0 = 435, x1 = 478, y0 = 217, y1 = 264 },
		},
	},
	Beside = { "hd_720p", "tablet_4x3" },
	-- tablet_4x3 is not here: phone and tablet shrink the pair until it clears Money, desktop never (owner 2026-10-28)
	Desktop = { "desktop_1080p", "laptop_768p", "hd_720p" },
}

-- CLAUDE.md: panels open BELOW the Race (Auto Race) button and end ABOVE the bottom TURBO LUCK bar. The progression
-- panel (Upgrades) keeps its rule: below the Race button by this margin (and in the PanelBand,
-- Band.Gap below it; the compact roll hides under panels, owner 2026-10-28), and this far above the TURBO bar
-- (ui_progression_layout).
UiSpec.PanelTopMargin = 4

-- The four Racer panels (owner decision 2026-10-08; band since docs/HUD_LAYOUT_SPEC.md 2026-10-15 sections 1 and 6:
-- RacerUiController.fitPanels reads Client/PanelBand.Rect, the Shop / Market band): centred in the band, Gap px below
-- the Race Face's bottom, Gap px above the TURBO LUCK bar's top, inside the band (past the icon grid and the Shop
-- column, the wider margin on both sides, above Money when Money reaches into it), centred vertically in it, their
-- UIScale shrinking below the generated k only when the band is too small. ui_layout <panel>_centred_x /
-- _below_autorace / _above_turbo / _clear_of_nav / _inside_band / _band_centred_y check it at every viewport.
UiSpec.RacerPanelBand = {
	Panels = {
		["RacerIndex/Panel"] = "index_panel",
		["RacerStats/Panel"] = "stats_panel",
		["RacerSettings/Panel"] = "settings_panel",
		["RacerRebirth/Panel"] = "rebirth_panel",
	},
	Gap = 8,
	Navigation = "HudChrome/Grid",
	ShopColumn = "HudChrome/ShopColumn", -- design doc 4.40 split L/R: the band's right edge (PanelBand.Rect)
}

-- Elements that are intentionally HIDDEN while a pop-up panel is open (for example,
-- the old daily/market controls): they are left out of the overlap lists in that
-- state, and ui_panels proves they really are hidden (Visible false) then.
-- When = "any": any PanelSwitch panel open; "other_than:<panel>": any panel but that one; "phone_band": any panel open
-- at a viewport where the phone band reaches the screen bottom (height <= UiSpec.HudPair.HideMaxHeight).
-- Elements hidden at a viewport height at or under the value whatever is open: Client/BoostDailyUi refreshChrome shows
-- Status only while ViewportSize.Y > 500 and no panel is open (the panel half is HiddenWhilePanelOpen below).
UiSpec.HiddenAtHeight = { ["DailyBoosts/Status"] = 500 }
UiSpec.HiddenWhilePanelOpen = {
	["DailyBoosts/Status"] = "any",
	-- Owner 2026-10-28 (docs/HUD_LAYOUT_SPEC.md section 6): the compact roll hides under every panel
	["RollToast/Toast"] = "any",
	-- Auto / Upgrade sit where an open panel goes wherever the phone band reaches the screen bottom (height <=
	-- UiSpec.HudPair.HideMaxHeight, DD 4.27 owner 2026-12-09; was the stacked heights only): Client/HudChrome hides them
	-- there while any panel is open. "phone_band" holds at those viewports only.
	["HudChrome/AutoSlot/Auto"] = "phone_band",
	["HudChrome/UpgradeSlot/Upgrade"] = "phone_band",
	-- The team row with its OpenTeam button (DD 4.27, owner 2026-12-21): the same phone-band rule, Client/TeamHud through
	-- the same PanelBandMath.HideUnderPanel
	["RacerHud/Level/Team"] = "phone_band",
}
-- Design doc 4.40 (owner 2026-11-10, docs/BOSS_EVENT_SPEC.md): while the local player's attribute BossEvent is true,
-- Client/HudChrome hides both columns (the six tiles under these prefixes); TopRight and Auto / Upgrade stay. Owner
-- 2026-11-12 (4.40): the Team button of the second column hides with them (UiBossEvent mirrors BossButton's states).
UiSpec.HiddenWhileBossEvent = { "HudChrome/Grid/", "HudChrome/ShopColumn/", "RacerSecondColumn/TeamButton" }
-- ProgressionUi applies its visibility on a 0.25 s poll: the checks wait up to this long for it.
UiSpec.HiddenWhilePanelOpenWait = 1

-- Owner 2026-10-20 (docs/HUD_LAYOUT_SPEC.md section 6, replaces the per-HUD veils): a panel never dims the whole
-- screen. Client/HudChrome makes ONE ScreenGui `Gui` (DisplayOrder `DisplayOrder`, IgnoreGuiInset) holding the
-- non-interactive full-screen Frame `Dim`; the ScreenGui is Enabled only while a panel or popup is open. It draws below
-- every ScreenGui in `Below` (strictly lower DisplayOrder), so the HUD stays fully bright and clickable. The old
-- veils in `Retired` must be gone. While a panel is open, no visible GuiObject in an enabled ScreenGui other than
-- `Gui` (and the declared `VeilExempt` full-screen overlays) may cover at least `Veil.MinCoverage` of the viewport
-- with BackgroundTransparency below `Veil.MaxTransparency` (that would be a full-screen dark frame over the HUD).
-- Owner 2026-11-12 (design doc 4.42 "Overlap and dim"): the same dim shows for EVERY panel and popup without exception
-- (the PanelSwitch panels in ui_panels; the Bosses popup in ui_boss_event, the boss rewards popup in ui_boss_rewards)
-- and is lighter: Dim BackgroundTransparency `Transparency` +- `TransparencySlack` while open (35% black, proposed).
UiSpec.PanelDimmers = {
	Gui = "PanelDim",
	Frame = "PanelDim/Dim",
	DisplayOrder = 0,
	Below = { "HudChrome", "RacerHud", "RollToast", "RacerProgression" },
	Transparency = 0.65, -- 35% black (proposed)
	TransparencySlack = 0.02,
	Retired = {
		"HudChrome/PanelDimmer",
		"RacerHud/PanelDimmer",
		"RollToast/PanelDimmer",
		"RacerProgression/PanelDimmer",
	},
	VeilExempt = {
		RollShowcase = true,
		LoserScreen = true,
		RacerUpgrades = true,
		UiTransition = true,
		RacerTeam = true,
	},
	Veil = { MinCoverage = 0.9, MaxTransparency = 0.95 },
	PersistentButtons = {
		"HudChrome/Grid/Index",
		"HudChrome/Grid/Items",
		"HudChrome/Grid/Rebirth",
		"HudChrome/ShopColumn/Quests",
		"HudChrome/ShopColumn/Shop",
		"HudChrome/ShopColumn/Summon",
		"HudChrome/AutoSlot/Auto",
		"HudChrome/UpgradeSlot/Upgrade",
		"HudChrome/TopRight/Daily",
		"HudChrome/TopRight/Market",
		"HudChrome/TopRight/Settings",
		"RacerProgression/WeatherIcon",
	},
	DynamicPersistentRoots = { "RacerProgression/PotionStatus" },
}

UiSpec.Motion = {
	-- docs/AUDIO_SPEC.md 3 (2026-12-23): the press tick is the bank's UiPress (Client/UiFeedback.Press, UiSfx), skipped
	-- when the same press plays a cue; the engine volume_slider.ogg Sound (HudPressSound under PlayerGui) is retired.
	RetiredSound = "HudPressSound",
	PressCue = "UiPress",
	PressKeys = { "UiPress_1", "UiPress_2", "UiPress_3" },
	PressSkipCue = "TabSwitch", -- a cue with a sound, played in the same frame as the press: the tick must not play
	PressWait = 0.3, -- s for the deferred tick to start
	Scale = "HoverScale",
	-- Owner 2026-10-27 (docs/HUD_LAYOUT_SPEC.md section 1, design doc "HUD art and hover"): hover is scale-only,
	-- "slight enlargement (1.035), never a white outlined button box". Every target carries HoverScale at rest 1;
	-- no target may carry the old hover outline (ForbiddenHighlight) or any UIStroke whose name contains "Hover".
	RestScale = 1,
	HoverScaleValue = 1.035,
	ForbiddenHighlight = "RacerHoverHighlight",
}

-- Owner 2026-10-26 (docs/UPGRADE_TREE_SPEC.md section 5, docs/HUD_LAYOUT_SPEC.md sections 1 and 6): like the roll
-- showcase, these panels are full-screen overlays. While one is open, everything in its ScreenGui may cover any
-- element of another ScreenGui (the HUD entries need not be drawn or clickable), and the panel band rules
-- (below roll / race, above turbo) do not apply. Overlaps INSIDE its ScreenGui (tile vs tile, tile vs chrome) and
-- every other panel's rules stay checked.
-- Owner 2026-11-17 (design doc 4.45): Team Setup is a full-screen page over the blossom-shrine scene.
UiSpec.FullScreenPanels = {
	["RacerUpgrades/Panel"] = true,
	["RacerTeam/Panel"] = true,
	["RacerSidekicks/Canvas"] = true, -- the full-screen summon stage (c4580fb, SIDEKICK_SPEC; design doc 4.45)
}
-- Full-screen pages that turn the HUD ScreenGuis off while open (Client/SidekickUi HUD_NAMES, c4580fb: the summon stage
-- covers the world). The world dim lives inside HudChrome, so it is off too; ui_panels expects the HUD hidden there.
UiSpec.HudHiddenPanels = { ["RacerSidekicks/Canvas"] = true }

-- Owner 2026-11-12 (design doc 4.42 "Overlap and dim"): an open panel may overlap the second left column (Bosses, and
-- Team once its button has a path), drawn above it (ui_layout no_overlap_* / text_clear_of_buttons_* allow it only
-- when the panel's ScreenGui has the higher DisplayOrder). The first column and the right column stay checked.
UiSpec.SecondColumnButtons = { "RacerSecondColumn/BossButton", "RacerSecondColumn/TeamButton" }

-- Design doc 4.42 "Panel size", phones (owner 2026-12-08 change log, "Taller band on phones"; UI_SCROLL_SPEC "Phone
-- band"): at viewport height <= PhoneMaxHeight the band runs from inset + Gap to the bottom - PhoneBottomGap, between the
-- two icon columns, so an open panel may draw over the HUD that sits in that strip: the Race anchor, the TURBO bar, the
-- Money read-out and the weather icon. Only these, only on phones, and the panel must hide them (drawn above, its opaque
-- surface over the whole overlap, as for a read-out); anything else fails.
UiSpec.PhoneBand = {
	PhoneMaxHeight = 500,
	TopGap = 8,
	BottomGap = 8,
	Covers = {
		"RacerHud/Race",
		"RacerHud/Turbo",
		"RacerHud/Money",
		"RacerProgression/WeatherIcon", -- owner 2026-12-08 ("Merge as built"): the phone band may cover it
	},
}

-- Overlaps that are allowed: a modal panel may cover a read-out (Money), never a button or the TURBO bar.
UiSpec.AllowOverlap = {}
for _, panel in { "RacerIndex/Panel", "RacerStats/Panel", "RacerSettings/Panel", "RacerRebirth/Panel" } do
	table.insert(UiSpec.AllowOverlap, { panel, "RacerHud/Money" })
end

-- A PanelSwitch panel (every entry of UiSpec.PanelSwitch.Names, incl. the progression panels) AND everything inside it
-- may overlap these read-outs (not interactive), but ONLY where the panel really draws over them (ui_layout verifies
-- it for every such overlap, panel and button alike): the panel's ScreenGui has a higher DisplayOrder than the
-- read-out's, and the overlap lies inside the panel's opaque, shown surface whose BackgroundTransparency is at most
-- MaxSurfaceTransparency, with no CanvasGroup fading it. The surface: from the PanelSwitch node, step into the first
-- child named in Surfaces while there is one (Racer panels: Panel/Face; Shop / Market: the transparent Backdrop ->
-- Panel; Daily: ModalBackdrop -> Modal), so a full-screen transparent Backdrop is never read as the surface.
-- A read-out drawn above a panel button is never allowed.
UiSpec.PanelCoversReadouts = {
	-- Money (and MoneyValue / Gems inside it) is a display-only read-out like Speed (2026-10-08, gate run 5).
	Readouts = { "RacerHud/Money" },
	Surfaces = { "Panel", "Modal", "Face" },
	-- Design doc 4.46: a scroll panel's painted surface is its handscroll paper (Client/DojoHandscroll, parented to the
	-- panel), full size and opaque at rest; the Index clears its Face over it (IndexAnimeStyle), so the paper is judged
	-- whenever the panel has one. It is held to the same rules (shown, opaque, over the whole overlap).
	ScrollPaper = "Handscroll/Paper",
	MaxSurfaceTransparency = 0.05,
}

-- The enlarged view (RollShowcase ScreenGui). Card parts are found by name anywhere in RollShowcase/Card.
UiSpec.Showcase = {
	Gui = "RollShowcase",
	Backdrop = "Backdrop", -- full-screen TextButton, no text, dark, BackgroundTransparency ~0.35
	BackdropTransparency = { Min = 0.2, Max = 0.5 },
	BackdropMaxLuminance = 0.3,
	Card = "Card", -- Frame, Active (a click on it does NOT close)
	-- ScreenGuis hidden while the view is open (CLAUDE.md "UI tests": the HUD hides while the roll showcase is open;
	-- hud_hidden_while_showcase_open: Enabled false, or nothing in it visible and drawing, no button shown)
	HiddenGuis = { "RacerHud" },
	Body = "Card/CardBody/Face", -- the animated card body (PopIn grows it, LAND_POP pops it)
	CardCentreScale = 0.46, -- RollShowcase.ui.json positions the card centre at 46% of the viewport height
	-- Every part the enlarged card must have (presence; Racer UI names)...
	CardParts = {
		"Glow",
		"Ring",
		"Burst",
		"Reel",
		"Viewport",
		"Placeholder",
		"Flare",
		"ResultName",
		"ResultSpeed",
		"ResultRarity",
		"ResultOdds",
		"NewBadge",
		"TurboBadge",
		"TurboFlames",
		"RollHeader", -- stays as an instance, hidden
		"LandWave",
		"Shard1",
		"Shard2",
		"Shard3",
		"Shard4",
		"Facet",
	},
	-- The stacked figure, odds and name may spill past the invisible card (design doc 4.31: no visible card): while shown
	-- they stay on screen and clear of AutoButton and Hint.
	ScreenBoundParts = { "Viewport", "ResultName", "ResultOdds" },
	-- ...and the content parts that must lie inside the card while shown (effects such as Burst may spill out)
	ContentParts = {
		"ResultSpeed",
		"ResultRarity",
		"NewBadge",
		"TurboBadge",
		"ScrapBadge",
	},
	-- %s = HudFormat.RateText(RaceConfig.Cruise(spec)): the card shows cruise, the character SpeedMulti never enters it
	-- (design doc 4.13, owner 2026-11-01; was "%s SPEED" of HudFormat.Multi(SpeedMulti))
	SpeedText = "%s",
	-- The contract alias (Aliases.Speed, also named SpeedMulti): "Cruise " .. RateText(cruise) (was "Speed x25")
	SpeedAliasText = "Cruise %s",
	TurboBadgeText = "TURBO x%s", -- %s = the roll's turbo multi
	-- Duplicates are kept as copies and pay $0 (docs/WORKSHOP_SPEC.md "5b. Showcase", owner 2026-10-22): the card's
	-- ScrapBadge shows this on a duplicate roll (never a Money amount), and is hidden on a new character. RollResult's
	-- 5th argument (scrapMoney) must be 0.
	CopyBadge = "ScrapBadge",
	CopyBadgeText = "+1 COPY",
	GoldOdds = Color3.fromRGB(255, 200, 60), -- contract: Legendary and rarer show gold odds
	SecretMinLuminance = 0.5, -- Secret's colour is near-black: its Rarity / Odds text must still read (light)
	NameStrokeMaxLuminance = 0.3, -- ResultName: a DARK UIStroke outline
	ResultNameStrokeMaxLuminance = 0.3, -- compatibility probe name for the same ResultName outline
	Blur = "RollShowcaseBlur", -- BlurEffect in Lighting: Enabled while open, disabled when closed
	CornerInset = 24, -- px: the backdrop click lands this far in from the bottom-right corner (clear of the card)
	Hint = "Hint", -- Backdrop/Hint
	HintText = "Tap anywhere to close",
	-- RollShowcase/AutoButton: bottom centre, AnchorPoint (0.5, 1), bottom edge BottomGap px above the screen bottom
	-- (Racer UI: 38, below the card on small phones; the HUD and its TURBO bar are hidden while the view is open),
	-- above the Hint, clear of the card, at least MinSize (tap-sized on a phone)
	AutoButton = { Path = "AutoButton", MinSize = Vector2.new(160, 44), BottomGap = 38 },
	Takeover = "Takeover", -- Secret only: full-screen frame in RollShowcase during its hold
}

-- The compact roll RollToast/Toast ("Compact = no card", owner decision 4): an invisible background, a transparent
-- Body filling it with ONLY the bare figure, its odds and its name (docs/ROLL_ANIMATION_SPEC.md "Views"). Top to
-- bottom: the figure with the AUTO OFF caption over its top (RollAnimConfig.COMPACT_HEIGHT tall, at most
-- COMPACT_SCREEN_SHARE of the screen height), the odds, the name; Toast height = figure height + ExtraHeight.
UiSpec.Compact = {
	Body = "Body",
	Parts = { "Body", "Reel", "LandWave", "Viewport", "Placeholder", "Odds", "CharacterName" },
	Forbidden = { -- must not EXIST anywhere in RollToast/Toast (not just be hidden)
		"Glow",
		"SpeedMulti",
		"ResultSpeed",
		"Rarity",
		"ResultRarity",
		"NewBadge",
		"TurboBadge",
		"TurboFlames",
		"Ring",
		"Burst",
		"Flare",
	},
	AutoOff = "AutoOff", -- caption part, shown only while AutoRoll is false
	CaptionBand = 0, -- px above the figure: AUTO OFF overlays its top (a band was a dead click area)
	TextBand = 20, -- px each for the odds and the name under the figure
	ExtraHeight = 40, -- odds band (20) + name band (20)
	SplitTolerance = 0.02, -- proportional tolerance for Roblox's layout rounding
	-- Phones (viewport height <= PhoneBand.PhoneMaxHeight): the roll's bottom within this share of the screen height
	-- (docs/HUD_LAYOUT_SPEC.md section 5 "Compact roll" phone limits, owner 2026-12-08, proposed; RollToast COMPACT_PHONE_BAND)
	PhoneShare = 0.3,
}

-- The roll animation (docs/ROLL_ANIMATION_SPEC.md). Numbers are read from Shared/RollAnimConfig; Fallback is the
-- spec's table, used only to keep computing the other checks while the module is missing
-- (roll_anim_config_present fails then).
UiSpec.RollAnim = {
	Module = "RollAnimConfig",
	Fallback = {
		POP = 0.12,
		SPIN = 1.5,
		LAND = 0.2,
		EXIT = 0.2,
		SWITCH = 0.3,
		FIT_INTERVAL = 2.8,
		HOLD = {
			Common = 0.5,
			Uncommon = 0.5,
			Rare = 0.6,
			Epic = 0.75,
			Legendary = 1.5,
			Mythic = 2.5,
			Secret = 4,
			Eternal = 5, -- design doc 4.47
		},
		REEL_CARS = 16,
		LAND_POP = 1.15,
		COMPACT_WIDTH = 0.12,
		COMPACT_MIN = 100,
		COMPACT_MAX = 230,
		COMPACT_HEIGHT = 110,
		COMPACT_SCREEN_SHARE = 0.3,
		COMPACT_TOP = 8,
		COMPACT_GAP = 8,
		ENLARGED_FACTOR = 3,
		ENLARGED_WIDTH = 0.6, -- the enlarged card no longer derives from the compact size
		-- ENLARGED_MAX (780x336) and PANEL_TOP are retired (owner decisions 2026-10-08): the enlarged card follows
		-- ui/specs/RollShowcase.ui.json with no cap, and the Racer panels are fitted in the Race..TURBO band.
	},
	Numbers = {
		"POP",
		"SPIN",
		"LAND",
		"EXIT",
		"SWITCH",
		"FIT_INTERVAL",
		"REEL_CARS",
		"LAND_POP",
		"COMPACT_WIDTH",
		"COMPACT_MIN",
		"COMPACT_MAX",
		"COMPACT_HEIGHT",
		"COMPACT_SCREEN_SHARE",
		"COMPACT_TOP",
		"COMPACT_GAP",
		"ENLARGED_FACTOR",
		"ENLARGED_WIDTH",
	},
	Vectors = {},
	Functions = { "Hold", "Duration", "ExtraPause", "Reel", "TimeScale", "SpinSlots" },
	Phases = { "PopIn", "Spin", "Land", "Hold", "Exit", "Idle" }, -- one roll, in this order
	PhaseTolerance = 0.1, -- s, per phase length (frame quantisation at both ends)
	PhaseStart = 0.2, -- s from the RollResult to PopIn (+ SWITCH for an emphasized roll)
	-- s: RollResult's last argument, the player's roll interval, is in IntervalMin..ROLL_INTERVAL, both halved by the 2x Auto-Roll pass
	-- (docs/MONETIZATION_SPEC.md, GachaService.RollInterval)
	IntervalMin = 2,
	ShownAttr = "ShownId", -- body attribute: the character on screen in every phase after PopIn
	SpinMinShown = 2, -- distinct ShownId values during Spin (not under reduced motion)
	SlotJitter = 0.04, -- s: two frames' slack when comparing the length of two Spin slots
	SlowDownRatio = 1.5, -- sampled mean slot length, last third of Spin / first third (about 3 at SLOT_GROWTH 1.12)
	SpotTolerance = 3, -- px: the figure's resting centre (MotionScale at 1) stays this close during Spin (no sliding)
	FigureFitSlack = 1.05, -- a Head box corner may pass the view edge by this factor: the box is wider than its mesh
	BustTorsoHalf = 1.2, -- studs: the torso's capped half height, whose bottom is where the figure must stop showing
	BustFadeMin = 0.9, -- the Viewport's BottomFade transparency at that bottom, when it lies inside the view
	LandPopTolerance = 0.06, -- peak body width / nominal within LAND_POP +- this during Land
	SettledTolerance = 0.02, -- body width / nominal within 1 +- this during Hold (back to 1x)
	PopInStartMax = 0.25, -- the body grows from 0: its smallest width during PopIn <= this x nominal
	ExitShrinkMax = 0.5, -- the compact body shrinks on Exit: its smallest width during Exit <= this x nominal
	GlowTurnWait = 0.2, -- s between two Glow UIGradient.Rotation samples in Hold (it must have turned)
	GlowTurnMin = 0.5, -- degrees
	FlyIcon = "FlyIcon", -- a small icon of the rolled character: no text, takes no clicks
	FlyIconView = "Icon", -- ViewportFrame under FlyIcon, showing the rolled character's Portrait or, with none, its rig
	FlyIconSize = 44, -- px, square
	FlyTarget = "HudChrome/Grid/Index",
	FlyArrive = 24, -- px: the FlyIcon centre comes at least this close to the target's rectangle
	SwitchGrace = 0.2, -- s after SWITCH for the view to be back to Compact after an emphasized roll
	ViewAttr = "View", -- RollToast ScreenGui attribute: "Compact" | "Enlarged"
	AutoOffCaption = "AUTO OFF",
	AutoButtonText = { [true] = "AUTO: ON", [false] = "AUTO: OFF" },
}

-- Global announcement of an emphasized roll (Remotes.RollAnnounce -> Client/RollAnnounce -> RBXGeneral).
UiSpec.Announce = {
	Remote = "RollAnnounce",
	Channel = "RBXGeneral",
	Format = "%s rolled %s (%s)! Total rolls: %d", -- DisplayName, Character Name, odds, Rolls after the roll
}

-- Client scripts that build no ScreenGui but must exist (StarterPlayerScripts.Client).
UiSpec.ClientScripts = { "RollAnnounce", "BossPrepRun", "AscensionGlow" } -- BossPrepRun: display only, judged by nothing here yet; AscensionGlow: ui_ascension

-- Remotes the UI fires or listens to (ReplicatedStorage.Remotes, RemoteEvents).
UiSpec.Remotes = {
	"SetAutoRace",
	"SetAutoRoll",
	"EquipCharacter",
	"AllocateStat",
	"RollResult",
	"RollAnnounce",
	"NpcRace",
	"Duel",
	"BagFullHit",
}

-- Created by Roblox, not the game: an explicit list of engine ScreenGui names (never a pattern or wildcard).
-- ProximityPrompts: the engine's default ProximityPrompt UI created on first prompt shown.
-- Game ScreenGuis that exist only for a moment, so gui_exists_* cannot ask for them: Client/first LoadingScreen (every
-- join, gone once loaded; ui_inventory proves it left) and Client/ArrivalFlow's skip button for the first-join reveal.
-- Parts of a panel a phone does not show when it opens (K.phoneHidden in UiScenarios). The phone Market detail view
-- (its own layout, after a tap) is not solved here: it needs a real phone-height view (Prepare.PhoneOnly clicks).
UiSpec.PhoneViewsHidden = { "MarketUi/Backdrop/Panel/Detail" }
-- BagFullTip (Client/BagFullTip, commit c80e4de, design doc 4.41): waits disabled until the session's first BAG FULL,
-- shows for 6 s and is destroyed; judged by ui_bag_full.
-- Display-only guis made late or on first use, so gui_exists_* cannot ask for them either: TrackLoadingLabel (f7b25ee,
-- the "Loading next track" notice), SidekickAltarLock (cb67aab, the plaza altar's lock BillboardGui, made once the plaza
-- streams in) and BossVfxScreen (60657fc, BossVfx's screen-edge flashes, made on the first boss attack). StaminaBar
-- (Client/StaminaBar attach: one BillboardGui per visible runner, parented to PlayerGui while it runs) and SummonFx
-- (Client/SummonAltarFx build: the altar ring/beam ScreenGui, made on the first summon reveal). ReadOnlyNotice
-- (Client/ReadOnlyNotice, D-09, design doc 7 "Read-only session"): exists only while DataReadOnly is set, built at once
-- and kept until the player leaves; judged by ui_data_read_only_notice_shown (UiSpec.ReadOnlyNotice).
UiSpec.TransientGuis = {
	LoadingScreen = true,
	ArrivalReveal = true,
	RacerSidekickReveal = true,
	BagFullTip = true,
	TrackLoadingLabel = true,
	SidekickAltarLock = true,
	BossVfxScreen = true,
	StaminaBar = true,
	SummonFx = true,
	ReadOnlyNotice = true,
}

-- The read-only session notice (Client/ReadOnlyNotice; docs/GAME_DESIGN_REQUIREMENTS.md 7 "Read-only session", D-09,
-- owner 2026-11-30): ScreenGui `Gui` only while DataReadOnly is true, over every panel and popup (DisplayOrder 63; the
-- boss rewards popup is 62), display only. Text is the wording **proposed** in the design doc.
UiSpec.ReadOnlyNotice = {
	Gui = "ReadOnlyNotice",
	DisplayOrder = 63,
	Message = "Plate/Message",
	Text = "This server runs an older version. Your progress here will not be saved. Rejoin to play on the latest version.",
}

UiSpec.IgnoreGuis = {
	Freecam = true,
	BubbleChat = true,
	Chat = true,
	TouchGui = true,
	RbxCameraUI = true,
	ProximityPrompts = true,
	-- Client/UiMotion's display-only overlay, made on first use (ui_feedback judges its pieces)
	UiFx = true,
}

-- The enemy indicator (design doc 4.26, docs/NPC_RIVAL_SPEC.md): a ScreenGui that Client/NpcRacerView moves to the head
-- each frame. Frame "Indicator" (AnchorPoint 0.5,1: its bottom middle is the arrow tip) > TextLabels "Text" and "Arrow".
-- Frame "Pointer" (AnchorPoint 0.5,0.5) > the same TextLabels: shown instead while the head is off screen.
UiSpec.Guis.NpcIndicator = {
	Source = "Client/NpcRacerView",
	Buttons = {},
	NonInteractive = true,
	ScreenInsets = "None", -- its Position is in viewport pixels
	Frame = "Indicator",
	Pointer = "Pointer",
	Label = "Text", -- NpcConfig.For(track).Label
	Arrow = "Arrow",
	GapStuds = 0.4, -- NpcRacerView INDICATOR_GAP: the arrow tip above the top of the head
	Samples = 30, -- frames sampled in each state: head on screen, in front but outside the view, behind the camera
	SampleStep = "UiTestNpcIndicatorSample", -- temporary BindToRenderStep name
	CameraStep = "UiTestNpcIndicatorCamera", -- temporary BindToRenderStep name
	CameraOffset = Vector3.new(0, 6, 20), -- studs: the test camera from the enemy's head
	CameraDistances = { 15, 80, 600 }, -- studs, a third of the sweep frames at each, repeating
	FarDistance = 500, -- studs: samples this far prove there is no distance limit
	SweepX = 0.7, -- share of the half screen the head sweeps over
	SweepY = 0.6,
	OutsideView = 1.2, -- how far past the view's corner the head sits when in front of the camera
	MinSpread = 150, -- px: the arrow tip must cover this on screen across the samples
	PointerMargin = { Side = 175, Top = 60, Bottom = 175, Tolerance = 3 }, -- NpcRacerView POINTER_MARGIN, px
	FrontWait = 15, -- s per state: sampling stops here; no sample at all reports state_missing, not a pass
	PositionTolerance = 12, -- px, median of the samples: allows one frame of lag on a moving enemy
	AimTolerance = 5, -- degrees, worst sample: the pointer's arrow against the enemy's direction on screen
}

-- Enemy showdown (design doc 4.28): Frame or CanvasGroup "Banner" > TextLabels and ViewportFrame below, hidden at rest.
-- Timing is a placeholder in the rule: these are test limits on "short", not the banner's own durations.
UiSpec.Guis.EnemyShowdown = {
	Source = "Client/EnemyShowdown",
	Buttons = {},
	NonInteractive = true,
	Banner = "Banner",
	Vs = "Vs",
	EnemyName = "EnemyName", -- NpcConfig.For(track).Label
	TrackName = "TrackName", -- contains BiomeThemes[spec.Biome].DisplayName
	Defeated = "Defeated",
	Portrait = "Portrait",
	ShowWait = 3, -- s: the banner must show its state this soon after the event (a model portrait may load first)
	MaxShown = 8, -- s: one banner must hide by itself within this
}

-- Defeated Enemies page (design doc 4.29): somewhere under RacerIndex/Panel, one tile per NpcConfig track.
UiSpec.DefeatedEnemies = {
	Page = "EnemiesPage",
	TileFormat = "Enemy%d",
	TilePattern = "Enemy(%d+)",
	Beaten = "Beaten", -- boolean tile attribute
	TimeAttr = "UiTestBestTime%d", -- LocalPlayer attribute: the time UiTestSetup defeated_states gave track n
	FillWait = 3, -- s: tiles must match BestTrack and the race bests this soon after the Index opens
}

UiSpec.Billboards = {
	WinText = {
		Tag = "WinPad",
		Label = "Amount",
		MaxDistance = "TrackBuilder.WIN_TEXT_DISTANCE",
		Text = "HudFormat.MoneyText(Cash)",
	},
	-- Best Roll Ever pedestal (docs/LEADERBOARD_SPEC.md section 3a): Workspace.SpawnArea.BestRoll.Pedestal.Stats.
	-- Odds / Character / Player follow the RarestCharacter board (server); here only that they exist. Title is fixed.
	BestRollStats = {
		Path = "SpawnArea/BestRoll/Pedestal/Stats", -- under Workspace
		Adornee = "CharacterMount", -- Pedestal.CharacterMount
		-- true = must exist, any text; "Character" (was Car: characters, not cars, WORLD_REDESIGN_SPEC, w1)
		Labels = { Title = "BEST ROLL EVER", Odds = true, Character = true, Player = true },
		MaxDistance = "LeaderboardConfig.BEST_ROLL.TEXT_DISTANCE", -- 150
	},
}

-- Seconds to wait for live events the checks need.
UiSpec.Waits = {
	GuiAppear = 15, -- each ScreenGui must exist in PlayerGui within this
	LoadingScreen = 95, -- s: LoadingScreen must be gone by then (its own safety limit is 90 s, design doc 4.24)
	HudSettle = 2.5, -- HUD counters must reach the server value within this
	-- s: a panel's open motion (scale 0.9 -> 1, 0.2 s, one preset for every panel, UI audit A29) and its tile cascade
	-- (about 0.55 s), or a handscroll panel's unroll (0.45 s) and ink-in (0.15 s), have settled; setPanels and its restore
	-- wait this after (re)opening any panel unless motion is reduced (HUD spec section 10)
	PanelMotion = 0.65,
	-- s: a closed panel plays its close motion (0.12 s, every panel; design doc 4.20) at most this long before Visible
	-- must be false
	PanelClose = 0.3,
	HudLag = 0.5, -- s: a HUD counter may show any server value from this long ago up to now (count-up, HUD spec 9)
	HudFollow = 2, -- s: ui_hud re-samples a counter every frame for this long before it fails
	RollsStable = 15, -- allow the turbo meter to settle after the latest server roll
	RollToast = 12, -- a Remotes.RollResult must arrive within this (GachaConfig.ROLL_INTERVAL = 3 s)
	ToastShown = 0.3, -- the compact roll must be showing (Visible, drawn) this soon after a RollResult
	ToastGoneGrace = 0.3, -- and Visible = false this long after RollAnimConfig's roll length
	CardSettle = 4, -- a card must reach Phase Hold or Idle (1x, geometry measurable) within this
	AutoOffWatch = 1, -- with AutoRoll false, no RollResult for ROLL_INTERVAL + this
	EmphasizedRoll = 25, -- ui_roll_emphasized waits this long for an emphasized roll (ServerSetup emphasized_next)
	AnnounceWait = 3, -- the RollAnnounce event and its RBXGeneral message arrive this soon after the roll
	NpcStart = 20, -- an NPC must be on track (or start) within this while auto racing
	ClickDone = 60, -- click protocol: ui-tester must click within this
	ClickSettle = 1.5, -- after the click, the server answer must show within this (Race has a 1 s pending lock)
	MotionRest = 3, -- s ui_hud waits for a payout Pop (UiMotion MotionScale) to settle before measuring the Money plate
	LoseEvent = 30, -- ui_loser waits this long for a Result Lose (ServerSetup lose_event)
	LoserShowGrace = 0.2, -- the loser screen must be shown this soon after the Lose
	LoserHideGrace = 0.5, -- and hidden this soon after the next Reset / Start / Stop
	TurboRoll = 35, -- a turbo roll comes every TurboEvery (10) rolls x ROLL_INTERVAL (3 s) = 30 s at most
	TurboPopShow = 0.5, -- the TURBO label must show "TURBO x<multi>!" this soon after a turbo RollResult
	TurboPopHide = 2, -- and be back to "TURBO LUCK 0/<every>" (bar empty) this soon after it
	TurboFillSettle = 1.5, -- s after a turbo RollResult: the pop holds the bar full 1.2 s, then a 0.2 s tween empties it (RacerUiController)
	TurboBeforeNext = 0.1, -- s: a faster roll interval (2x Auto-Roll) reads that this long before its next roll: the pop lasts 1.2 s
	TurboStable = 6, -- ui_turbo waits at most this long for a moment HudSettle s after the last turbo change
}

--[[
Server-side setup. Done by src/server/ServerTest/UiTestSetup.server.luau (Studio only, live modules), triggered by
ui-tester on the SERVER datamodel (a client cannot: client attribute changes do not replicate):
  1. ReplicatedStorage:SetAttribute("UiTestSetup", "<id>:<nonce>")   (a fresh nonce every time)
  2. wait until ReplicatedStorage:GetAttribute("UiTestSetupDone") == "<id>:<nonce>"
  3. ReplicatedStorage:GetAttribute("UiTestSetupError") must be nil/empty, otherwise the step failed
The client harness never changes saved state. In a full run (UiTestRun) it asks for the states its scenarios need
itself (UiScenarios.Needs: auto_racing, auto_roll_on, lose_event, emphasized_next, run_visual) through the Studio-only
RemoteFunction ReplicatedStorage.UiTestSetupRequest, and puts them back after the run; every other setup is still
triggered from the server datamodel as above. Checks
whose state is missing fail with value "state_missing:<Id>".
]]
UiSpec.ServerSetup = {
	{
		Id = "snapshot",
		When = "before UiTestRun and before any click (it is the baseline: never listed in a click's NeedSetup), and "
			.. "again after every 'restore' before the next fixture or click",
		What = "Remembers the player's GachaService snapshot, AutoRacing and AutoRoll so 'restore' can put them back. "
			.. "A second 'snapshot' before 'restore' is a no-op (the first baseline is kept); 'restore' consumes it, so "
			.. "take a fresh 'snapshot' before each fixture that follows a restore.",
	},
	{
		Id = "spy",
		When = "before any click (UiSpec.Clicks)",
		What = "Creates ReplicatedStorage.UiTestSpy: one attribute per RemoteEvent, a JSON list of "
			.. "{ user = UserId, args = {...} } per OnServerEvent. The real handlers still run.",
	},
	{
		Id = "no_passes",
		When = "before UiTestRun (PlayWithoutPasses asks for it) and first in the showcase clicks' NeedSetup",
		What = "Takes every Pass_<id> off this player and makes PassService own none, so the UI is judged as a player with no "
			.. "gamepasses. Ownership is never saved; 'restore:no_passes' puts them back.",
	},
	{
		Id = "index_states",
		When = "before UiTestRun (ui_index needs a discovered, an undiscovered AND an equipped catalog tile)",
		What = "Owns every catalog character but the rarest (stays '???'), equips the first owned one, fills Team "
			.. "slots 2 and 3 with owned characters (team_later_slots_equip_and_green), sets every Alloc_* to 0 so "
			.. "StatPoints = FreePoints >= 1. 'restore:index_states' puts the saved Team back with the rest.",
	},
	{
		Id = "stat_points",
		When = "before each allocate_* click that expects a fire",
		What = "Same allocation reset as index_states: StatPoints >= 1.",
	},
	{ Id = "no_stat_points", When = "before click allocate_no_points", What = "StatPoints == 0." },
	{
		Id = "auto_racing",
		When = "before UiTestRun and the showcase clicks (NPC on track, auto-rolls)",
		What = "Puts the player in auto race (AutoRacing == true). Empties spares if the bag is half full (design doc 4.41), and, if still full (a save with more distinct characters than the bag holds), takes whole entries off the end until it is below half full, never Team, BossTeam, equipped or event-only ones (ServerTest/BagRoom), until its restore.",
	},
	{
		Id = "run_visual",
		When = "asked for by ui_run_visual itself (UiScenarios.Needs) and by UiRunVisual.Capture; the rig commands "
			.. "run_visual_rig, run_visual_swap and run_visual_clear only reach UiTestSetupRequest",
		What = "A straight route of its own (RunRoutes/UiRunVisualRoute) and one rig at a time built for no Player "
			.. "(Owner = 0), with the real RunnerFactory and RunnerEffects.Apply on a Folder's slot attributes. Reads "
			.. "and writes no Team, owned item or Money. 'restore:run_visual' removes the rig and the route.",
	},
	{
		Id = "on_foot",
		When = "before the on_foot fixture runs (UiSpec.Progression.FixtureChecks) and first in the NeedSetup of "
			.. "every click whose After pins Money (progression_not_optimistic: a racing runner's pad payouts would move "
			.. "it mid-check); needs 'snapshot' first",
		What = "Stops auto race (AutoRacing == false, avatar on foot at the walk spawn, no runner). 'restore' puts "
			.. "AutoRacing back.",
	},
	{
		Id = "cash_out_notice",
		When = "during ui_hud (asked for by the scenario)",
		What = "Fires RunEvent { Kind = 'CashOut', Amount = UiSpec.Hud.CashOutNotice.Amount, Track = 1 } to this "
			.. "client only, shaped like RaceService's checkpoint payout; Money is not touched.",
	},
	{
		Id = "lose_event",
		When = "just before or during UiTestRun (ui_loser waits Waits.LoseEvent s for it)",
		What = "Fires NpcRace { Type = 'Result', Result = 'Lose' } to this client, then Reset/Start after "
			.. "NpcConfig.LOSE_SCREEN_SECONDS, like a real loss.",
	},
	{
		Id = "showdown_start",
		When = "during ui_showdown (asked for by the scenario)",
		What = "Fires NpcRace { Type = 'Start' } for the player's current track to this client only, shaped like "
			.. "RaceService's. The real run's state is never touched.",
	},
	{
		Id = "showdown_win",
		When = "during ui_showdown, after showdown_start (asked for by the scenario)",
		What = "Fires NpcRace Result Win for showdown_start's track, then Start for the next track in the same frame, "
			.. "like a real win. To this client only; banks nothing and changes no saved state.",
	},
	{
		Id = "sidekick_states",
		When = "asked for by ui_sidekicks; first after 'spy' in the sidekicks_* clicks' NeedSetup",
		What = "Bag holds one of every Sidekick in List and BossDrops, nothing worn, auto-sell off, Gems for a 10x, "
			.. "rebirth at the unlock. 'restore' (or restore:sidekick_states) puts all of it back.",
	},
	{
		Id = "sidekick_tutorial_ready",
		When = "asked for by ui_sidekick_tutorial; after 'spy' in the sidekick_tutorial_* clicks' NeedSetup",
		What = "Rebirth at the unlock, free summon unused, empty Bag, no Gems, Rolls at least 1, on foot. Steps "
			.. "sidekick_tutorial:rebirth:<n> and sidekick_tutorial:block:<run|duel|showdown|boss|off>. 'restore' (or "
			.. "restore:sidekick_tutorial) puts all of it back and restarts a run it stopped.",
	},
	{
		Id = "sidekick_pity_due",
		When = "before click sidekicks_details_guaranteed, after 'spy'",
		What = "sidekick_states with SidekickPity at PityCount - 1 (the Mythic is due). 'restore' (or restore:sidekick_states) "
			.. "puts it back. Player attribute UiTestPityBefore = '<mythic>:<legendary>' holds the counts it found.",
	},
	{
		Id = "sidekick_legendary_due",
		When = "before clicks sidekicks_details_legendary_due and sidekicks_featured_legendary_due, after 'spy'",
		What = "sidekick_states with SidekickPity 0 and SidekickLegendaryPity at LegendaryPityCount - 1 (the Legendary is "
			.. "due). UiTestPityBefore as sidekick_pity_due. 'restore' (or restore:sidekick_states) puts it back.",
	},
	{
		Id = "sidekick_big_reveal",
		When = "before click sidekicks_reveal_big, after 'spy'",
		What = "sidekick_states, and the next 10 server rolls are scripted: the rotation's Mythic 5th, its Secret 9th, the rest its "
			.. "first Common. Player attribute UiTestRevealIds lists them. 'restore' (or restore:sidekick_states) puts it back.",
	},
	{
		Id = "sidekick_follow_*",
		When = "asked for by ui_sidekick_follow and ui_sidekick_attack, one step at a time",
		What = "Stops this player's run, then builds a rig of theirs (Owner = UserId) far above the world, drawn by "
			.. "the real RunnerView, and Sidekicks worn per character. Steps: start, wear:<character>:<id|none>, swap:<character>, "
			.. "run:<speed>, stop, crowd:<n> (rigs with no Player, attribute FollowerFixtureId), hits:<userId|me>:<id>:<damage>,... "
			.. "(ui_sidekick_attack: a fake Remotes.BossHits batch to this client, no damage dealt), end. "
			.. "restore:sidekick_follow puts all of it back and restarts a run it stopped.",
	},
	{
		Id = "relic_states",
		When = "asked for by ui_relics; first after 'spy' in the relics_tab, relics_take_off and relics_character_badge clicks' NeedSetup",
		What = "Bag holds one of every Big Raga Relic, the first worn by Team slot 1's character. New entries each time. "
			.. "'restore' (or restore:relic_states) puts all of it back.",
	},
	{
		Id = "relic_states_bare",
		When = "first after 'spy' in the relics_equip click's NeedSetup",
		What = "As relic_states with nothing worn. 'restore' puts all of it back.",
	},
	{
		Id = "defeated_states",
		When = "before the ui_defeated fixture run (UiSpec.Progression.FixtureChecks); needs 'snapshot' first",
		What = "Racing and rolls paused, BestTrack = 2 and race bests for Tracks 1 and 2; each time also on the "
			.. "LocalPlayer attribute UiSpec.DefeatedEnemies.TimeAttr. 'restore' puts all of it back.",
	},
	{
		Id = "turbo_next",
		When = "before click showcase_card_click_stays_open; optional for UiTestRun ('[UITEST] WAIT turbo_roll')",
		What = "Makes the next auto roll a turbo roll. Turbo now follows the upgrade tree's TurboCount / TurboEvery "
			.. "(UpgradeService: turbo when TurboCount + 1 >= TurboEvery), so it must set TurboCount = TurboEvery - 1 "
			.. "(setting Rolls alone no longer does it). Without it the checks wait up to Waits.TurboRoll for a "
			.. "natural turbo roll. 'restore' puts it back.",
	},
	{
		Id = "emphasized_next",
		When = "during UiTestRun when the harness prints '[UITEST] WAIT emphasized_roll'; needs 'snapshot' first",
		What = "Takes every rollable character away until the next roll happened (emphasized, new), then gives exactly the "
			.. "characters owned before back.",
	},
	{
		Id = "auto_roll_off",
		When = "in the NeedSetup of the clicks whose After pins Money (progression_not_optimistic), after on_foot; "
			.. "needs 'snapshot' first",
		What = "Turns auto-rolling off (AutoRoll = false): an auto-roll's duplicate sale moves Money mid-check. 'restore' "
			.. "puts AutoRoll back to the 'snapshot' value.",
	},
	{
		Id = "quiet",
		When = "asked for by ui_boss_guide itself (UiScenarios.Needs); put back right after it (restore:quiet)",
		What = "AutoRoll off and auto racing stopped, so only the scenario itself could move Rolls, Money or Gems.",
	},
	{
		Id = "auto_roll_on",
		When = "before UiTestRun if AutoRoll is false (a scenario fails with state_missing:auto_roll_on)",
		What = "Turns auto-rolling back on (AutoRoll = true). Empties spares if the bag is half full (design doc 4.41), and, if still full (a save with more distinct characters than the bag holds), takes whole entries off the end until it is below half full, never Team, BossTeam, equipped or event-only ones (ServerTest/BagRoom), until its restore.",
	},
	{
		Id = "restore",
		When = "after the run and the clicks",
		What = "Applies the 'snapshot', restores AutoRacing and AutoRoll and removes UiTestSpy. It CONSUMES the "
			.. "snapshot (deliberately: a kept baseline would survive into a later session and make its 'snapshot' a "
			.. "no-op, restoring stale money/characters). Any fixture after a restore needs a fresh 'snapshot' first, else "
			.. "it errors 'snapshot required'. Restore can stop auto race, and RunnerService then holds the avatar at the "
			.. "walk spawn for ~2 s.",
	},
}

-- Click coordinates: UiTestClickTarget.x/y and the "[UITEST] CLICK" line are in mcp user_mouse_input's space:
-- pixels from the top-left of the area BELOW the top bar (= AbsolutePosition of an inset-respecting ScreenGui).
-- user_mouse_input adds the top-bar inset itself. screenX/screenY (window pixels, top bar included) are given
-- for reference only. The driver presses (x, y) exactly as published, also when y is negative: a target in the top
-- bar row of an IgnoreGuiInset gui (the HUD's TopRight pills) has y = its screen y - inset < 0, and pressing
-- screenY instead would land one inset too low (L35, Studio pass 2: (980, -29) landed on the Daily pill).
-- The harness then checks where the press REALLY landed (UserInputService.InputBegan position, top bar added back;
-- fallback GetMouseLocation) and that the target button was topmost there.
UiSpec.ClickSpace = "below_topbar"
-- Mouse clicks need an UNEMULATED game view. Under Studio device emulation (e.g. 750x361 phone) the emulated screen is
-- drawn scaled inside the Studio viewport, and user_mouse_input's coordinates are NOT mapped through that transform
-- (seen 2026-10-08: target (67,38) was pressed at (683,97)), so every click lands somewhere else. Protocol:
--  1. Geometry / state scenarios (UiTestRun, UiTestScenario) may run under emulation (phone checks need it).
--  2. Before the first UiTestClick ui-tester turns device emulation OFF (Studio Test tab > Device: none / "Actual
--     resolution"), waits two frames, and only then starts the clicks. Clicks are never run under emulation.
--  3. UiTestClickTarget carries viewportX / viewportY (Camera.ViewportSize the harness computed x, y in) and
--     insetY. ui-tester compares them with the Studio game view it is clicking in; on a mismatch it stops and reports
--     "click space mismatch", it does not click. The harness still verifies where the press really landed
--     (click_landed_on_button), so a wrong space can never pass as a click on the target.
UiSpec.ClickNeedsUnemulatedView = true
-- Phone-height clicks (Prepare.PhoneOnly, e.g. the compact phone Market): ui-tester resizes the REAL game view to a
-- height <= PhoneMaxHeight (UiSpec.LegacyControls.ResizeProtocol, no emulation), runs them, then restores the view.
UiSpec.PhoneMaxHeight = 500

--[[
Clicks ui-tester performs with mcp__Roblox_Studio__user_mouse_input (a LocalScript can not fire Activated).
Protocol, per click (run them in THIS order; several build on the previous one):
 1. ui-tester runs the click's NeedSetup ids through the UiTestSetup protocol (UiSpec.ServerSetup), sets ReplicatedStorage
    attributes UiTestClickDone = nil and UiTestClick = nil, then UiTestClick = Id (Server datamodel).
 2. the harness prepares (opens/closes Prepare panels, scrolls the target tile into view, waits for the target to be
    shown when Prepare.WaitShown), then publishes the LocalPlayer attribute
    UiTestClickTarget = JSON { id, x, y, screenX, screenY, done } (x, y in UiSpec.ClickSpace) and prints
    "[UITEST] CLICK <id> x=<x> y=<y> done=<done>".
 3. ui-tester clicks (x, y) once AT ONCE (the compact roll is only shown ~1.6 s), then sets ReplicatedStorage attribute
    UiTestClickDone = <done> (Server datamodel). <done> is the Id on the first attempt, "<Id>#<n>" on retry n.
    After the click ui-tester moves the mouse away from the UI (e.g. the screen centre-right) so no hover remains.
 4. Retries (only clicks with Retries): if the press landed while the target was not shown (the roll had faded) and
    nothing else took it, the harness prints "[UITEST] RETRY <id> x=<x> y=<y> done=<id>#<n>" and publishes a new
    UiTestClickTarget; ui-tester repeats step 3. A press that lands on ANOTHER clickable element is never retried.
    A click with RetryLostPress is also retried (same RETRY line) when its press landed on the target and no remote
    was logged within ClickSettle; it is never retried once anything fired.
 5. the harness waits ClickSettle, checks Expect and prints "[UITEST] {"scenario":"click:<id>",...}" and mirrors it
    into the LocalPlayer attribute UiTestClickResult. Then it restores the panels it touched (never the showcase:
    only real clicks open or close it).
Prepare:
 Open / Closed  declared panels forced visible / hidden before the click
 WaitShown      wait (Waits.RollToast) for the target to be shown by a real RollResult before publishing
 RequireShown   the target must already be shown (no roll is waited for), else state_missing:<previous click id>
 AttrIs         { [attribute] = value } the LocalPlayer must have before the click, else state_missing
 AttrNot        { [attribute] = value } the LocalPlayer must NOT have before the click, else state_missing
 Showcase       required showcase state before the click (true = open); never forced
 SoundProbe     the harness creates its own Sound (Volume UiSpec.Settings.ProbeVolume) before the click and
                destroys it after the checks; before a click that mutes (LabelIs "ON") UiFeedbackChecks also makes
                the sound_fixtures_* Sounds and records pre-mute volumes (removed after sound_fixtures_restored)
 TargetActive   the target's Active before the click (true / false), else state_missing: a disabled-button click is
                never sent to a button that turned out enabled, and the other way round
 Intercept      a RemoteFunction that must be intercepted (ServerSetup progression_spy) before the click is published,
                even when Expect.Remote is false: the click may never reach the real handler (Rebirth, DailyClaim,
                UseBoost change saved state)
 Intercept may also be a list of RemoteFunction names (each must be intercepted)
 LabelIs        the target's label text before the click (else state_missing: the previous click did not land)
 LabelHas       a piece the target's label text must contain before the click (else state_missing)
 TextIs         { [path] = text } labels that must show that text (case-insensitive) before the click, else
                state_missing (the earlier click that sets it up did not land)
 SetText        { [path] = text } TextBox / TextLabel texts the harness sets before the click (typing into a box);
                put back afterwards
 ScrollIntoView the harness scrolls the target's ScrollingFrame so the target is fully shown; put back afterwards
 WaitSeconds    extra wait before publishing
 KeepPanels     no panel is closed, reopened or restored: the click starts from the view the previous click left
                (Market Detail after a phone card click; a reopen would reset it)
 LeavePanels    panels prepared as usual but NOT restored after the click (the next click uses KeepPanels)
 OpenFirst      panels are prepared before the target is looked up: it only exists once its panel has drawn (a bag tile)
 EndPanels      { paths } exactly these panels are left open after the click: the end of a KeepPanels chain
 Before         a function run on this client before the click; what it returns runs after the checks
 PressFirst     { Path, Until } a popup only a real press opens: unless Until already shows, the harness first publishes a target
                on Path and prints a RETRY line with done=<Id>#0; ui-tester handles it as step 4, then the click goes on
ClickAt: where to click when it is not the target's centre: "corner" (UiSpec.Showcase.CornerInset px in from the
 bottom-right corner, off the card) or a "<Gui>/<Path>" whose centre is used. The target must be topmost there.
 "empty": the target is a click-through panel (UiSpec.ClickThroughBackdrops); the harness picks the first point of a
 UiSpec.EmptyClickStep px grid (scanned row by row from the top-left, below the top bar, CornerInset in from every
 edge) that lies outside the panel's UiSpec.PanelBody and where NOTHING takes a click (no GuiButton, TextBox or
 Active object). Nothing may be topmost there before the click, and the press must land on nothing.
Key: instead of Gui/Path, a key press ("Escape"). The harness prints "[UITEST] KEY <id> key=<key> done=<done>" and
 publishes UiTestClickTarget = JSON { id, key, done }; ui-tester presses that key once in the game view (Roblox Studio
 MCP keyboard input; the Studio window must have focus), closes Roblox's own menu if the key opened it (the harness
 records GuiService.MenuIsOpen in the result's info), then sets UiTestClickDone = <done> as for a click.
Manual = "<reason>": a check ui-tester's tools can not perform (owner decision 2026-10-08). ui-tester does NOT run
 it and reports it as MANUAL (not a pass, not a failure; it never blocks the gate). The owner performs it by hand
 (steps in the dashboard's Needs-you list) with the same protocol; the harness still checks Expect when it is run.
Expect:
 Panels   = { [panelPath] = visibleAfter }  (every other declared panel must keep its visibility)
 Showcase = true/false: showcase open after the click (default: unchanged)
 Remote   = { Name, Arg } exactly one call of that remote and no other remote; Remote = false: no remote at all.
            A panel the click opens reports itself with Remotes.PanelOpened(<its PanelSwitch name>) (ANALYTICS_SPEC
            "PanelOpened remote"): one such report per opened panel is not counted (Client/UiTest/ClickRemotes, L35);
            any other report still is
            { Name, Args = { ... } }: the call's whole argument list, in order
            { Name, ArgsJson = "[...]" }: the same as JSON, for a table argument
 After    = post-conditions once the server / UI answered
]]
local CLOSED = {
	"RacerIndex/Panel",
	"RacerStats/Panel",
	"RacerSettings/Panel",
	"RacerRebirth/Panel",
	"RacerBackpack/Panel",
	"ShopUi/Backdrop",
	"MarketUi/Backdrop",
}
local function only(open)
	local closed = {}
	for _, p in CLOSED do
		if p ~= open then
			table.insert(closed, p)
		end
	end
	return { Open = { open }, Closed = closed, Showcase = false }
end
local CLOSE = "Panel/Face/Header/Face/Close/Face"
local ESCAPE_MANUAL =
	"VirtualInput::SendKey: Escape is permanently bound to a CoreGUI core action (MCP can not send it)"

UiSpec.Clicks = {
	{
		Id = "open_market",
		Gui = "HudChrome",
		Path = "TopRight/Market",
		Prepare = { Closed = CLOSED },
		Expect = { Panels = { ["MarketUi/Backdrop"] = true }, Remote = false },
	},
	{
		-- Owner 2026-10-20: the Backdrop is no button; a click on empty screen (nothing Active there, outside the
		-- Panel) is unprocessed and PanelFrame.CloseOnOutsideClick closes the Market
		Id = "close_market_outside",
		Gui = "MarketUi",
		Path = "Backdrop",
		ClickAt = "empty",
		Prepare = only("MarketUi/Backdrop"),
		Expect = { Panels = { ["MarketUi/Backdrop"] = false }, Remote = false },
	},
	{
		Id = "close_market",
		Gui = "MarketUi",
		Path = "Backdrop/Panel/Header/Close",
		Prepare = only("MarketUi/Backdrop"),
		Expect = { Panels = { ["MarketUi/Backdrop"] = false }, Remote = false },
	},
	-- Tabs switch the grid (and nothing else: no remote, the panel stays open)
	{
		Id = "market_tab_aura",
		Gui = "MarketUi",
		Path = "Backdrop/Panel/Tabs/AuraTab",
		Prepare = only("MarketUi/Backdrop"),
		Expect = { Panels = { ["MarketUi/Backdrop"] = true }, Remote = false, After = { "market_grid_shows_aura" } },
	},
	{
		Id = "market_tab_trail",
		Gui = "MarketUi",
		Path = "Backdrop/Panel/Tabs/TrailTab",
		Prepare = only("MarketUi/Backdrop"),
		Expect = { Panels = { ["MarketUi/Backdrop"] = true }, Remote = false, After = { "market_grid_shows_trail" } },
	},
	{
		Id = "market_tab_potion",
		Gui = "MarketUi",
		Path = "Backdrop/Panel/Tabs/PotionTab",
		Prepare = only("MarketUi/Backdrop"),
		Expect = { Panels = { ["MarketUi/Backdrop"] = true }, Remote = false, After = { "market_grid_shows_potion" } },
	},
	-- A tile click selects: Detail shows THAT item; nothing is bought or equipped
	{
		Id = "market_select_tile",
		Gui = "MarketUi",
		Path = "Backdrop/Panel/Grid/Potion_SpeedII",
		Prepare = (function()
			local p = only("MarketUi/Backdrop")
			p.ScrollIntoView = true -- the harness then aims at the tile's visible (clip-cut) centre
			return p
		end)(),
		Expect = { Panels = { ["MarketUi/Backdrop"] = true }, Remote = false, After = { "market_detail_shows_tile" } },
	},
	-- Runs right after market_select_tile at every game view (desktop: Detail beside the Grid; phone: the tile
	-- tap opened the Detail view), before the phone-only clicks below that go back to the Grid.
	-- BUY on the selected potion invokes MarketPurchase("Potion", "SpeedII") once; the real handler never runs
	-- (Intercept: ServerSetup progression_spy must proxy MarketPurchase and MarketEquip, else the click is refused).
	{
		Id = "market_action_buy",
		Gui = "MarketUi",
		Path = "Backdrop/Panel/Detail/Action",
		Prepare = {
			Open = { "MarketUi/Backdrop" },
			Closed = CLOSED,
			Showcase = false,
			Intercept = { "MarketPurchase", "MarketEquip" },
			LabelIs = "BUY",
			TextIs = { ["MarketUi/Backdrop/Panel/Detail/Name"] = marketName("Potion", "SpeedII") },
		},
		NeedSetup = { "spy", "progression_spy" },
		Expect = {
			Panels = { ["MarketUi/Backdrop"] = true },
			Remote = { Name = "MarketPurchase", Args = { "Potion", "SpeedII" } },
		},
	},
	-- Phone Market (owner 2026-10-28, HUD_LAYOUT_SPEC section 6): a tile tap swaps the Grid for the Detail view
	-- (nothing bought), and Back swaps back; run in this order at a phone-height game view (Prepare.PhoneOnly).
	{
		Id = "market_phone_tile_opens_detail",
		Gui = "MarketUi",
		Path = "Backdrop/Panel/Grid/Potion_SpeedII",
		Prepare = (function()
			local p = only("MarketUi/Backdrop")
			p.PhoneOnly = true
			p.LeavePanels = true
			-- As market_select_tile: the tile is scrolled into the phone grid's window (it starts below the fold at
			-- <= 500 px) and looked up after the Market drew its grid (MarketUi builds tiles on open).
			p.ScrollIntoView = true
			p.OpenFirst = true
			return p
		end)(),
		Expect = {
			Panels = { ["MarketUi/Backdrop"] = true },
			Remote = false,
			After = { "market_phone_detail_view", "market_detail_shows_tile" },
		},
	},
	{
		Id = "market_phone_back",
		Gui = "MarketUi",
		Path = "Backdrop/Panel/Detail/Back",
		Prepare = { KeepPanels = true, Showcase = false, PhoneOnly = true, RequireShown = true },
		Expect = { Panels = { ["MarketUi/Backdrop"] = true }, Remote = false, After = { "market_phone_grid_view" } },
	},
	-- Shop and Market follow PanelSwitch: opening one from the HUD closes the panel that was open
	{
		Id = "open_market_while_stats_open",
		Gui = "HudChrome",
		Path = "TopRight/Market",
		Prepare = only("RacerStats/Panel"),
		Expect = { Panels = { ["MarketUi/Backdrop"] = true, ["RacerStats/Panel"] = false }, Remote = false },
	},
	{
		Id = "open_shop",
		Gui = "HudChrome",
		Path = "ShopColumn/Shop",
		Prepare = { Closed = CLOSED, Showcase = false },
		Expect = { Panels = { ["ShopUi/Backdrop"] = true }, Remote = false },
	},
	{
		-- Owner 2026-10-20: as close_market_outside, for the Shop
		Id = "close_shop_outside",
		Gui = "ShopUi",
		Path = "Backdrop",
		ClickAt = "empty",
		Prepare = only("ShopUi/Backdrop"),
		Expect = { Panels = { ["ShopUi/Backdrop"] = false }, Remote = false },
	},
	{
		Id = "close_shop",
		Gui = "ShopUi",
		Path = "Backdrop/Panel/Close",
		Prepare = only("ShopUi/Backdrop"),
		Expect = { Panels = { ["ShopUi/Backdrop"] = false }, Remote = false },
	},
	{
		Id = "open_shop_while_index_open",
		Gui = "HudChrome",
		Path = "ShopColumn/Shop",
		Prepare = only("RacerIndex/Panel"),
		Expect = { Panels = { ["ShopUi/Backdrop"] = true, ["RacerIndex/Panel"] = false }, Remote = false },
	},
	-- Id 0 price buttons ("Coming soon") do nothing: no remote, the Shop stays open (LabelHas refuses the click if
	-- the item got a real id, so no real purchase prompt is ever opened by the suite). ec228cf gave every gamepass and
	-- the Potion Bundle a real id, so the two clicks press the Server Luck tiers, the products still at id 0
	-- (MonetizationConfig; the ids stay as the clicks' names).
	{
		Id = "shop_gamepass_coming_soon",
		Gui = "ShopUi",
		Path = "Backdrop/Panel/Items/ServerLuck/**/server_luck_2x/Buy",
		Prepare = (function()
			local p = only("ShopUi/Backdrop")
			p.LabelHas = "Coming soon"
			p.ScrollIntoView = true
			return p
		end)(),
		Expect = { Panels = { ["ShopUi/Backdrop"] = true }, Remote = false, After = { "shop_no_purchase_prompt" } },
	},
	{
		Id = "shop_bundle_coming_soon",
		Gui = "ShopUi",
		Path = "Backdrop/Panel/Items/ServerLuck/**/server_luck_4x/Buy",
		Prepare = (function()
			local p = only("ShopUi/Backdrop")
			p.LabelHas = "Coming soon"
			p.ScrollIntoView = true
			return p
		end)(),
		Expect = { Panels = { ["ShopUi/Backdrop"] = true }, Remote = false, After = { "shop_no_purchase_prompt" } },
	},
	-- Redeem sends the typed text to the real RedeemCode (a bad code: the server answers "Invalid code" and saves
	-- nothing) and Status shows the server's reply. SetText types the code and blanks Status before the click.
	-- progression_spy logs RedeemCode and hands a "UITEST-" code to the real ShopService.Redeem, so the click asks
	-- for it itself and expects exactly that one call (alone it saw no call; after market_action_buy left the proxy
	-- in place it saw RedeemCode and failed a "nothing fired" expectation).
	{
		Id = "shop_redeem_invalid_code",
		Gui = "ShopUi",
		Path = "Backdrop/Panel/Items/Codes/**/Redeem",
		NeedSetup = { "spy", "progression_spy" },
		Prepare = (function()
			local p = only("ShopUi/Backdrop")
			p.ScrollIntoView = true
			p.Intercept = "RedeemCode"
			p.SetText = {
				["ShopUi/Backdrop/Panel/Items/Codes/**/Input"] = UiSpec.Shop.TestCode,
				["ShopUi/Backdrop/Panel/Items/Codes/**/Status"] = "",
			}
			return p
		end)(),
		Expect = {
			Panels = { ["ShopUi/Backdrop"] = true },
			Remote = { Name = "RedeemCode", Args = { UiSpec.Shop.TestCode } },
			After = { "shop_redeem_status_from_server" },
		},
	},
	-- Panels: each opens with its HUD button, closes with a second click and with its X
	{
		Id = "open_index",
		Gui = "HudChrome",
		Path = "Grid/Index",
		Prepare = { Closed = CLOSED, Showcase = false },
		NeedSetup = { "spy" },
		Expect = { Panels = { ["RacerIndex/Panel"] = true }, Remote = false },
	},
	{
		Id = "toggle_index_closed",
		Gui = "HudChrome",
		Path = "Grid/Index",
		Prepare = only("RacerIndex/Panel"),
		Expect = { Panels = { ["RacerIndex/Panel"] = false }, Remote = false },
	},
	{
		Id = "close_index",
		Gui = "RacerIndex",
		Path = CLOSE,
		Prepare = only("RacerIndex/Panel"),
		Expect = { Panels = { ["RacerIndex/Panel"] = false }, Remote = false },
	},
	{
		Id = "open_stats",
		Gui = "RacerRebirth",
		Path = "Panel/Face/Header/Face/RebirthTabs/StatsTab",
		Prepare = only("RacerRebirth/Panel"),
		Expect = { Panels = { ["RacerStats/Panel"] = true, ["RacerRebirth/Panel"] = false }, Remote = false },
	},
	{
		Id = "stats_tab_back_to_rebirth",
		Gui = "RacerStats",
		Path = "Panel/Face/Header/Face/RebirthTabs/RebirthTab",
		Prepare = only("RacerStats/Panel"),
		Expect = { Panels = { ["RacerRebirth/Panel"] = true, ["RacerStats/Panel"] = false }, Remote = false },
	},
	{
		Id = "toggle_stats_closed",
		Gui = "HudChrome",
		Path = "Grid/Rebirth",
		Prepare = only("RacerStats/Panel"),
		Expect = { Panels = { ["RacerStats/Panel"] = false }, Remote = false },
	},
	{
		Id = "close_stats",
		Gui = "RacerStats",
		Path = CLOSE,
		Prepare = only("RacerStats/Panel"),
		Expect = { Panels = { ["RacerStats/Panel"] = false }, Remote = false },
	},
	{
		Id = "open_settings",
		Gui = "HudChrome",
		Path = "TopRight/Settings",
		Prepare = { Closed = CLOSED, Showcase = false },
		Expect = { Panels = { ["RacerSettings/Panel"] = true }, Remote = false },
	},
	{
		Id = "toggle_settings_closed",
		Gui = "HudChrome",
		Path = "TopRight/Settings",
		Prepare = only("RacerSettings/Panel"),
		Expect = { Panels = { ["RacerSettings/Panel"] = false }, Remote = false },
	},
	{
		Id = "close_settings",
		Gui = "RacerSettings",
		Path = CLOSE,
		Prepare = only("RacerSettings/Panel"),
		Expect = { Panels = { ["RacerSettings/Panel"] = false }, Remote = false },
	},
	{
		Id = "settings_open_profile",
		Gui = "RacerSettings",
		Path = "Panel/Face/Header/Face/CategoryTabs/ProfileTab",
		Prepare = only("RacerSettings/Panel"),
		Expect = {
			Panels = { ["RacerSettings/Panel"] = true },
			Remote = false,
			After = { "settings_profile_category" },
		},
	},
	{
		Id = "settings_show_audio",
		Gui = "RacerSettings",
		Path = "Panel/Face/Header/Face/CategoryTabs/AudioTab",
		Prepare = only("RacerSettings/Panel"),
		Expect = {
			Panels = { ["RacerSettings/Panel"] = true },
			Remote = false,
			After = { "settings_audio_category" },
		},
	},
	{
		Id = "settings_show_controls",
		Gui = "RacerSettings",
		Path = "Panel/Face/Header/Face/CategoryTabs/SettingsTab",
		Prepare = only("RacerSettings/Panel"),
		Expect = {
			Panels = { ["RacerSettings/Panel"] = true },
			Remote = false,
			After = { "settings_controls_category" },
		},
	},
	{
		Id = "open_rebirth",
		Gui = "HudChrome",
		Path = "Grid/Rebirth",
		Prepare = { Closed = CLOSED, Showcase = false },
		Expect = { Panels = { ["RacerRebirth/Panel"] = true }, Remote = false },
	},
	{
		Id = "toggle_rebirth_closed",
		Gui = "HudChrome",
		Path = "Grid/Rebirth",
		Prepare = only("RacerRebirth/Panel"),
		Expect = { Panels = { ["RacerRebirth/Panel"] = false }, Remote = false },
	},
	{
		Id = "close_rebirth",
		Gui = "RacerRebirth",
		Path = CLOSE,
		Prepare = only("RacerRebirth/Panel"),
		Expect = { Panels = { ["RacerRebirth/Panel"] = false }, Remote = false },
	},
	-- Mutually exclusive through the real buttons (the HUD button must be reachable while another panel is open)
	{
		Id = "open_rebirth_while_index_open",
		Gui = "HudChrome",
		Path = "Grid/Rebirth",
		Prepare = only("RacerIndex/Panel"),
		Expect = { Panels = { ["RacerRebirth/Panel"] = true, ["RacerIndex/Panel"] = false }, Remote = false },
	},
	{
		Id = "open_index_while_stats_open",
		Gui = "HudChrome",
		Path = "Grid/Index",
		Prepare = only("RacerStats/Panel"),
		Expect = { Panels = { ["RacerIndex/Panel"] = true, ["RacerStats/Panel"] = false }, Remote = false },
	},
	{
		Id = "open_settings_while_stats_open",
		Gui = "HudChrome",
		Path = "TopRight/Settings",
		Prepare = only("RacerStats/Panel"),
		Expect = { Panels = { ["RacerSettings/Panel"] = true, ["RacerStats/Panel"] = false }, Remote = false },
	},
	{
		Id = "open_rebirth_while_settings_open",
		Gui = "HudChrome",
		Path = "Grid/Rebirth",
		Prepare = only("RacerSettings/Panel"),
		Expect = { Panels = { ["RacerRebirth/Panel"] = true, ["RacerSettings/Panel"] = false }, Remote = false },
	},
	{
		Id = "open_index_while_rebirth_open",
		Gui = "HudChrome",
		Path = "Grid/Index",
		Prepare = only("RacerRebirth/Panel"),
		Expect = { Panels = { ["RacerIndex/Panel"] = true, ["RacerRebirth/Panel"] = false }, Remote = false },
	},
	-- Escape closes whichever panel is open (RacerUiController: InputBegan Escape -> PanelSwitch.Close for all four).
	-- A script can not send a key, and the Studio MCP can not send Escape either, so these are MANUAL (owner decision
	-- 2026-10-08): the owner presses Escape by hand with the Key protocol.
	{
		Id = "escape_closes_index",
		Key = "Escape",
		Manual = ESCAPE_MANUAL,
		Prepare = only("RacerIndex/Panel"),
		NeedSetup = { "spy" },
		Expect = { Panels = { ["RacerIndex/Panel"] = false }, Remote = false },
	},
	{
		Id = "escape_closes_stats",
		Key = "Escape",
		Manual = ESCAPE_MANUAL,
		Prepare = only("RacerStats/Panel"),
		NeedSetup = { "spy" },
		Expect = { Panels = { ["RacerStats/Panel"] = false }, Remote = false },
	},
	{
		Id = "escape_closes_settings",
		Key = "Escape",
		Manual = ESCAPE_MANUAL,
		Prepare = only("RacerSettings/Panel"),
		NeedSetup = { "spy" },
		Expect = { Panels = { ["RacerSettings/Panel"] = false }, Remote = false },
	},
	{
		Id = "escape_closes_rebirth",
		Key = "Escape",
		Manual = ESCAPE_MANUAL,
		Prepare = only("RacerRebirth/Panel"),
		NeedSetup = { "spy" },
		Expect = { Panels = { ["RacerRebirth/Panel"] = false }, Remote = false },
	},
	-- Auto tile: fires SetAutoRace(not AutoRacing); the label stays "Auto", the icon follows the server, not the click
	{
		Id = "auto_race_toggle",
		Gui = "HudChrome",
		Path = "AutoSlot/Auto",
		Prepare = { Closed = CLOSED, Showcase = false },
		NeedSetup = { "spy" },
		Expect = {
			Remote = { Name = "SetAutoRace", Arg = "not_attr:AutoRacing" },
			After = { "autorace_label_follows_server", "autoracing_is_arg", "auto_pill_tint_follows_server" },
		},
	},
	{
		Id = "auto_race_toggle_back",
		Gui = "HudChrome",
		Path = "AutoSlot/Auto",
		Prepare = { Closed = CLOSED, Showcase = false, WaitSeconds = 1.5 }, -- past the 1 s pending lock
		NeedSetup = { "spy" },
		Expect = {
			Remote = { Name = "SetAutoRace", Arg = "not_attr:AutoRacing" },
			After = { "autorace_label_follows_server", "autoracing_is_arg", "auto_pill_tint_follows_server" },
		},
	},
	-- Index: Equip fires EquipCharacter with THAT tile's id; the equipped tile fires nothing
	{
		Id = "equip_discovered_tile",
		Gui = "RacerIndex",
		Path = "Panel/Face/GridHost/Gallery/{discovered_unequipped}/Equip",
		Prepare = only("RacerIndex/Panel"),
		-- on_foot: only an equip on foot changes the Team, and the tile's IN TEAM follows slot 1 (design doc 4.2, UI audit A14)
		NeedSetup = { "on_foot", "spy", "index_states" },
		Expect = {
			Remote = { Name = "EquipCharacter", Arg = "tile_id" },
			After = { "equipped_is_tile", "tile_shows_equipped" },
		},
	},
	{
		Id = "equip_equipped_tile",
		Gui = "RacerIndex",
		Path = "Panel/Face/GridHost/Gallery/{equipped}/Equip",
		Prepare = only("RacerIndex/Panel"),
		NeedSetup = { "spy", "index_states" },
		Expect = { Remote = false, After = { "tile_shows_equipped" } },
	},
	-- Stats: "+" fires AllocateStat with THAT row's stat; no points fires nothing. The Workshop point is retired and
	-- Stamina is the fourth stat (design doc 4.19 / 4.6, owner 2026-11-03), so allocate_workshop* became allocate_stamina*.
	{
		Id = "allocate_speed",
		Gui = "RacerStats",
		Path = "Panel/Face/StatsHost/Rows/Speed/Plus",
		Prepare = only("RacerStats/Panel"),
		NeedSetup = { "spy", "stat_points" },
		Expect = {
			Remote = { Name = "AllocateStat", Arg = "row_stat" },
			After = { "alloc_incremented", "points_decremented", "row_shows_alloc", "points_label_follows_server" },
		},
	},
	{
		Id = "allocate_money",
		Gui = "RacerStats",
		Path = "Panel/Face/StatsHost/Rows/Money/Plus",
		Prepare = only("RacerStats/Panel"),
		NeedSetup = { "spy", "stat_points" },
		Expect = {
			Remote = { Name = "AllocateStat", Arg = "row_stat" },
			After = { "alloc_incremented", "points_decremented", "row_shows_alloc", "points_label_follows_server" },
		},
	},
	{
		Id = "allocate_luck",
		Gui = "RacerStats",
		Path = "Panel/Face/StatsHost/Rows/Luck/Plus",
		Prepare = only("RacerStats/Panel"),
		NeedSetup = { "spy", "stat_points" },
		Expect = {
			Remote = { Name = "AllocateStat", Arg = "row_stat" },
			After = { "alloc_incremented", "points_decremented", "row_shows_alloc", "points_label_follows_server" },
		},
	},
	{
		Id = "allocate_stamina",
		Gui = "RacerStats",
		Path = "Panel/Face/StatsHost/Rows/Stamina/Plus",
		Prepare = only("RacerStats/Panel"),
		NeedSetup = { "spy", "stat_points" },
		Expect = {
			Remote = { Name = "AllocateStat", Arg = "row_stat" },
			After = { "alloc_incremented", "points_decremented", "row_shows_alloc", "points_label_follows_server" },
		},
	},
	{
		Id = "allocate_stamina_no_points",
		Gui = "RacerStats",
		Path = "Panel/Face/StatsHost/Rows/Stamina/Plus",
		Prepare = only("RacerStats/Panel"),
		NeedSetup = { "spy", "no_stat_points" },
		Expect = { Remote = false, After = { "alloc_unchanged", "points_unchanged", "row_shows_alloc" } },
	},
	{
		Id = "allocate_no_points",
		Gui = "RacerStats",
		Path = "Panel/Face/StatsHost/Rows/Speed/Plus",
		Prepare = only("RacerStats/Panel"),
		NeedSetup = { "spy", "no_stat_points" },
		Expect = { Remote = false, After = { "alloc_unchanged", "points_unchanged" } },
	},
	-- Settings: local preferences (no remote), each clicked twice so the session is left as it was
	{
		Id = "sound_off",
		Gui = "RacerSettings",
		Path = "Panel/Face/SoundRow/Face/SoundToggle/Face",
		-- SOUND is in the AUDIO tab (design doc 4.58): the tab is pressed first; the click saves Muted
		Prepare = {
			Open = { "RacerSettings/Panel" },
			Showcase = false,
			SoundProbe = true,
			LabelIs = "ON",
			PressFirst = { Path = UiSpec.Settings.AudioTab, Until = "RacerSettings/Panel/Face/SoundRow" },
		},
		NeedSetup = { "spy" },
		-- sound_fixtures_muted, stream_hook_cheap_muted, mute_no_game_hook: lead 2026-11-30 (PERF-08), see UiFeedbackChecks
		-- and UiPerfAuditUi
		Expect = {
			Remote = { Name = "SetAudioSettings", Args = { "Muted", true } },
			After = {
				"sound_saved_muted",
				"sound_label_off",
				"sound_probe_muted",
				"cue_sounds_muted",
				"sound_fixtures_muted",
				"mute_no_game_hook",
				"stream_hook_cheap_muted",
			},
		},
	},
	{
		Id = "sound_on",
		Gui = "RacerSettings",
		Path = "Panel/Face/SoundRow/Face/SoundToggle/Face",
		-- SOUND is in the AUDIO tab (design doc 4.58): the tab is pressed first; the click saves Muted
		Prepare = {
			Open = { "RacerSettings/Panel" },
			Showcase = false,
			SoundProbe = true,
			LabelIs = "OFF",
			PressFirst = { Path = UiSpec.Settings.AudioTab, Until = "RacerSettings/Panel/Face/SoundRow" },
		},
		NeedSetup = { "spy" },
		Expect = {
			Remote = { Name = "SetAudioSettings", Args = { "Muted", false } },
			After = {
				"sound_saved_unmuted",
				"sound_label_on",
				"sound_probe_restored",
				"cue_sounds_restored",
				"sound_fixtures_restored",
			},
		},
	},
	{
		Id = "effects_reduce_on",
		Gui = "RacerSettings",
		Path = "Panel/Face/EffectsRow/Face/EffectsToggle/Face",
		Prepare = { Open = { "RacerSettings/Panel" }, Showcase = false, AttrNot = { ReduceEffects = true } },
		NeedSetup = { "spy" },
		Expect = { Remote = false, After = { "reduce_effects_flipped", "effects_label_follows_attr" } },
	},
	{
		Id = "effects_reduce_off",
		Gui = "RacerSettings",
		Path = "Panel/Face/EffectsRow/Face/EffectsToggle/Face",
		Prepare = { Open = { "RacerSettings/Panel" }, Showcase = false, AttrIs = { ReduceEffects = true } },
		NeedSetup = { "spy" },
		Expect = { Remote = false, After = { "reduce_effects_flipped", "effects_label_follows_attr" } },
	},
	{
		Id = "top_down_on",
		Gui = "RacerSettings",
		Path = "Panel/Face/AutoRow/Face/AutoToggle/Face",
		Prepare = {
			Open = { "RacerSettings/Panel" },
			Showcase = false,
			AttrNot = { TopDownView = true },
			LabelIs = "OFF",
		},
		NeedSetup = { "spy" },
		Expect = { Remote = false, After = { "top_down_flipped", "top_down_label_follows_attr" } },
	},
	{
		Id = "top_down_off",
		Gui = "RacerSettings",
		Path = "Panel/Face/AutoRow/Face/AutoToggle/Face",
		Prepare = {
			Open = { "RacerSettings/Panel" },
			Showcase = false,
			AttrIs = { TopDownView = true },
			LabelIs = "ON",
		},
		NeedSetup = { "spy" },
		Expect = { Remote = false, After = { "top_down_flipped", "top_down_label_follows_attr" } },
	},
	-- Track camera (design doc 4.12, docs/CAMERA_SPEC.md): LocalPlayer attribute TrackCamera, unset = ON
	{
		Id = "track_camera_off",
		Gui = "RacerSettings",
		Path = "Panel/Face/TrackCameraRow/Face/TrackCameraToggle/Face",
		Prepare = {
			Open = { "RacerSettings/Panel" },
			Showcase = false,
			AttrNot = { TrackCamera = false },
			LabelIs = "ON",
		},
		NeedSetup = { "spy" },
		Expect = { Remote = false, After = { "track_camera_flipped", "track_camera_label_follows_attr" } },
	},
	{
		Id = "track_camera_on",
		Gui = "RacerSettings",
		Path = "Panel/Face/TrackCameraRow/Face/TrackCameraToggle/Face",
		Prepare = {
			Open = { "RacerSettings/Panel" },
			Showcase = false,
			AttrIs = { TrackCamera = false },
			LabelIs = "OFF",
		},
		NeedSetup = { "spy" },
		Expect = { Remote = false, After = { "track_camera_flipped", "track_camera_label_follows_attr" } },
	},
	-- Ghost races (design doc 4.54, docs/GHOST_RACE_SPEC.md 7): LocalPlayer attribute GhostRace, unset = ON
	{
		Id = "ghost_off",
		Gui = "RacerSettings",
		Path = "Panel/Face/GhostRow/Face/GhostToggle/Face",
		Prepare = {
			Open = { "RacerSettings/Panel" },
			Showcase = false,
			AttrNot = { GhostRace = false },
			LabelIs = "ON",
		},
		NeedSetup = { "spy" },
		Expect = { Remote = false, After = { "ghost_flipped", "ghost_label_follows_attr" } },
	},
	{
		Id = "ghost_on",
		Gui = "RacerSettings",
		Path = "Panel/Face/GhostRow/Face/GhostToggle/Face",
		Prepare = {
			Open = { "RacerSettings/Panel" },
			Showcase = false,
			AttrIs = { GhostRace = false },
			LabelIs = "OFF",
		},
		NeedSetup = { "spy" },
		Expect = { Remote = false, After = { "ghost_flipped", "ghost_label_follows_attr" } },
	},
	-- Compact roll -> enlarged view (docs/ROLL_ANIMATION_SPEC.md). Run these eleven in this order, with
	-- auto_racing active and AutoRoll on; 'restore' afterwards puts AutoRoll back too. Each needs no_passes first: the creator's
	-- passes make the roll interval 1.5 s and the result is gone before the after-exit checks (UiTestRun plays without passes too).
	{
		Id = "open_showcase_from_toast",
		Gui = "RollToast",
		Path = "Toast",
		Prepare = { Closed = CLOSED, Showcase = false, WaitShown = true, AttrIs = { AutoRoll = true } },
		Retries = 4,
		NeedSetup = { "no_passes", "spy", "auto_racing" },
		Expect = {
			Showcase = true,
			Remote = false,
			After = {
				"view_enlarged",
				"showcase_card_is_latest_roll",
				"showcase_blur_on",
				"showcase_layout",
				"hud_hidden_while_showcase_open",
				"weather_icon_hidden_while_showcase_open",
				"autobutton_label_follows_server",
				"toast_hidden_while_showcase_open",
			},
		},
	},
	{
		Id = "showcase_card_click_stays_open",
		Gui = "RollShowcase",
		Path = "Card", -- an Active Frame, not a button: the click must be swallowed by the card, not the backdrop
		Prepare = { Showcase = true },
		NeedSetup = { "no_passes", "spy", "turbo_next" }, -- the next auto roll is a turbo roll
		Expect = {
			Showcase = true,
			Remote = false,
			After = {
				"showcase_blur_on",
				"view_enlarged",
				"showcase_updates_live_turbo",
				"showcase_result_stays_after_exit",
				"toast_hidden_while_showcase_open",
			},
		},
	},
	-- Closes the view after rolls played on the open card (the turbo roll above). Ordered here, right after a click
	-- that leaves the showcase open, because Prepare.Showcase is never forced (it used to follow top_down_off with
	-- nothing opening the view, so it could only report state_missing).
	{
		Id = "showcase_backdrop_closes_after_rolls",
		Gui = "RollShowcase",
		Path = "Backdrop",
		ClickAt = "corner",
		Prepare = { Showcase = true },
		NeedSetup = { "no_passes", "spy" },
		Expect = {
			Showcase = false,
			Remote = false,
			After = { "showcase_blur_off", "view_compact", "normal_view_back", "weather_icon_shown_after_showcase" },
		},
	},
	{
		-- Reopen for the AUTO clicks below: the compact roll is the only entry point (AUTO is intentionally only
		-- reachable from RollShowcase/AutoButton after clicking the compact top-centre RollToast animation)
		Id = "open_showcase_from_toast_after_close",
		Gui = "RollToast",
		Path = "Toast",
		Prepare = { Closed = CLOSED, Showcase = false, WaitShown = true, AttrIs = { AutoRoll = true } },
		Retries = 4,
		NeedSetup = { "no_passes", "spy" },
		Expect = {
			Showcase = true,
			Remote = false,
			After = {
				"view_enlarged",
				"showcase_card_is_latest_roll",
				"showcase_blur_on",
				"hud_hidden_while_showcase_open",
				"weather_icon_hidden_while_showcase_open",
			},
		},
	},
	{
		Id = "showcase_auto_off",
		Gui = "RollShowcase",
		Path = "AutoButton",
		Prepare = { Showcase = true, AttrIs = { AutoRoll = true } },
		NeedSetup = { "no_passes", "spy" },
		Expect = {
			Showcase = true,
			Remote = { Name = "SetAutoRoll", Arg = "not_attr:AutoRoll" },
			After = {
				"autoroll_is_arg",
				"autobutton_label_follows_server",
				"view_enlarged",
				"showcase_blur_on",
				"no_rolls_while_auto_off",
			},
		},
	},
	{
		Id = "showcase_backdrop_closes",
		Gui = "RollShowcase",
		Path = "Backdrop",
		ClickAt = "corner",
		Prepare = { Showcase = true },
		NeedSetup = { "no_passes", "spy" },
		Expect = {
			Showcase = false,
			Remote = false,
			After = {
				"showcase_blur_off",
				"view_compact",
				"toast_shows_auto_off",
				"normal_view_back",
				"weather_icon_shown_after_showcase",
			},
		},
	},
	{
		-- With AUTO off the compact roll stays shown, so the enlarged view (and its AUTO button) is always reachable
		Id = "open_showcase_from_auto_off_toast",
		Gui = "RollToast",
		Path = "Toast",
		Prepare = { Closed = CLOSED, Showcase = false, RequireShown = true, AttrIs = { AutoRoll = false } },
		NeedSetup = { "no_passes", "spy" },
		Expect = {
			Showcase = true,
			Remote = false,
			After = { "view_enlarged", "showcase_blur_on", "toast_hidden_at_once", "autobutton_label_follows_server" },
		},
	},
	{
		Id = "showcase_auto_on",
		Gui = "RollShowcase",
		Path = "AutoButton",
		Prepare = { Showcase = true, AttrIs = { AutoRoll = false } },
		NeedSetup = { "no_passes", "spy" },
		Expect = {
			Showcase = true,
			Remote = { Name = "SetAutoRoll", Arg = "not_attr:AutoRoll" },
			After = { "autoroll_is_arg", "autobutton_label_follows_server", "view_enlarged", "rolls_resume" },
		},
	},
	{
		-- The backdrop covers the INDEX button (the HUD is hidden): clicking there closes the view, opens nothing
		Id = "showcase_backdrop_over_index_button",
		Gui = "RollShowcase",
		Path = "Backdrop",
		ClickAt = "HudChrome/Grid/Index",
		Prepare = { Showcase = true },
		NeedSetup = { "no_passes", "spy" },
		Expect = {
			Showcase = false,
			Panels = { ["RacerIndex/Panel"] = false },
			Remote = false,
			After = { "showcase_blur_off", "view_compact", "normal_view_back", "weather_icon_shown_after_showcase" },
		},
	},
	{
		Id = "open_showcase_from_toast_again",
		Gui = "RollToast",
		Path = "Toast",
		Prepare = { Closed = CLOSED, Showcase = false, WaitShown = true, AttrIs = { AutoRoll = true } },
		Retries = 4,
		NeedSetup = { "no_passes", "spy" },
		Expect = {
			Showcase = true,
			Remote = false,
			After = { "view_enlarged", "showcase_card_is_latest_roll", "showcase_blur_on" },
		},
	},
	{
		Id = "showcase_backdrop_closes_again",
		Gui = "RollShowcase",
		Path = "Backdrop",
		ClickAt = "corner",
		Prepare = { Showcase = true },
		NeedSetup = { "no_passes", "spy" },
		Expect = {
			Showcase = false,
			Remote = false,
			After = { "showcase_blur_off", "view_compact", "normal_view_back", "weather_icon_shown_after_showcase" },
		},
	},
}

-- Progression contract agreed with main, 2026-10-07. These are additions to the Racer UI gate.
UiSpec.Guis.RacerProgression = {
	Source = "Client/ProgressionUi",
	-- Upgrade moved to HudChrome. Weather and active potion controls remain
	-- persistent on this layer and are dimmed, never removed, over panels.
	AlwaysOn = { "WeatherIcon" },
	Buttons = {
		{
			Path = "WeatherIcon",
			Does = "local",
			Effect = "toggle:RacerProgression/WeatherIcon/Card",
			Label = "WeatherConfig.Events[WeatherEvent].Icon (the clear icon when no weather is active)",
		},
		{
			Path = "PotionStatus/*",
			Does = "local",
			Effect = "potion_detail",
			Count = "dynamic",
			ClickCoverage = "ui_motion_dynamic",
		},
	},
}
-- Weather icon (docs/WEATHER_EVENTS_SPEC.md "Weather icon", design doc "Weather events"; owner 2026-10-13). Checked by
-- ui_weather (every weather_* fixture), the weather_card_* clicks and the showcase clicks' weather_icon_* conditions.
UiSpec.Weather = {
	Banner = "RacerProgression/WeatherBanner", -- the old text banner: must not exist
	Icon = "RacerProgression/WeatherIcon", -- TextButton, Text = WeatherConfig.Events[id].Icon
	Card = "RacerProgression/WeatherIcon/Card", -- Frame, hidden by default; shown on hover, toggled by a click
	Labels = { "Title", "Stats", "Time" }, -- TextLabels directly under the Card
	IconSize = Vector2.new(44, 44),
	-- Bottom-right corner: the icon's right and bottom edges are on screen and at most this far from the screen's
	-- edges (the HUD's other corner controls sit 12 to 22 px in; the showcase's corner click uses 24)
	CornerMargin = 24,
	-- Phones (viewport height <= UiResponsive.PHONE_MAX_HEIGHT): keep the
	-- weather status clear of the HudChrome top-right pills.
	-- The bottom limit is unchanged. Gap is the spec's 8 px edge gap (the solver's model, UiResponsive.Progression).
	PhoneRight = 140,
	Gap = 8,
	MarketButton = "HudChrome/TopRight/Market", -- the top-right pill (design doc 4.40, owner 2026-11-10)
	ClearId = "clear", -- shown for WeatherEvent "" as well
	ClearTitle = "CLEAR",
	-- Stats = WeatherConfig.Describe(id): every multiplier that is not 1, in this order, joined by Separator
	StatParts = {
		{ Key = "Luck", Text = "LUCK x" },
		{ Key = "Money", Text = "MONEY x" },
		{ Key = "NpcSpeed", Text = "NPC SPEED x" },
	},
	Separator = " • ",
	NoBonus = "NO BONUS",
	TimeText = "^(%d+)s left$", -- "" when no weather is active
	TimeTolerance = 1, -- s between the shown countdown and ceil(WeatherEndsAt - server time)
}
-- The hex upgrade tree (Client/ProgressionUi + Client/RollToast/Ui/UpgradeTreeView; chrome generated from
-- ui/specs/RacerUpgrades.ui.json into Client/Ui/RacerUpgrades). The chrome (TreeTitle, Close, ZoomTools, Details,
-- Balance) sits directly in the ScreenGui; the tree is Panel/Canvas (a clipping ScrollingFrame panned by drag and the
-- wheel) / TreeWorld (UIScale TreeZoom) holding the Start node and one TextButton per UpgradeTree tile, named by its
-- id. Every tile UpgradeTree.Tiles() defines (docs/UPGRADE_TREE_SPEC.md section 1, Walkspeed included) must be there.
UiSpec.Guis.RacerUpgrades = {
	Source = "Client/ProgressionUi",
	Panels = { "Panel" },
	Buttons = {
		{ Path = "Close/Face", Does = "close_panel", Panel = "RacerUpgrades/Panel", Text = "X" },
		-- retired: ZoomTools/Exit/Face, held hidden, one way out (UI audit A30; ui_upgrades upgrades_exit_hidden)
		{ Path = "ZoomTools/ZoomIn/Face", Does = "local", Effect = "tree_zoom_in", Text = "+" },
		{ Path = "ZoomTools/ZoomOut/Face", Does = "local", Effect = "tree_zoom_out", Text = "-" },
		-- The tree's root node (START / UPGRADES): owned by everyone, a click fires nothing (click upgrade_start_inert).
		{ Path = "Panel/Canvas/TreeWorld/Start", Does = "local", Effect = "none" },
		{
			Path = "Panel/Canvas/TreeWorld/*",
			Does = "remote",
			Remote = "BuyUpgrade",
			Arg = "upgrade_id",
			Count = "upgrades",
		},
	},
}
-- retired: RacerWelcome (the offline welcome) and UiSpec.OfflineDouble: no offline credit and no Robux double (design doc 4.19, owner 2026-11-03)
UiSpec.Progression = {
	-- Owner 2026-10-26 (UPGRADE_TREE_SPEC section 5): the click box is 100 x 106 (NODE_HEIGHT = STEP_Y), so
	-- neighbouring tiles' click areas never overlap.
	TileSize = Vector2.new(100, 106),
	AffordableColour = Color3.fromRGB(60, 255, 60), -- section 5: an affordable price is green
	Canvas = "RacerUpgrades/Panel/Canvas",
	TreeWorld = "RacerUpgrades/Panel/Canvas/TreeWorld",
	UpgradeEntry = "HudChrome/UpgradeSlot/Upgrade",
	UpgradeBadge = "HudChrome/UpgradeSlot/Upgrade/Badge",
}
-- retired: RacerWorkshop/Panel (Dojos removed, design doc 4.43, owner 2026-11-11)
for _, name in { "Upgrades" } do
	local path = "Racer" .. name .. "/Panel"
	UiSpec.PanelSwitch.Names[path] = name
	table.insert(CLOSED, path)
	table.insert(UiSpec.AllowOverlap, { path, "RacerHud/Money" })
end
table.insert(UiSpec.ClientScripts, "ProgressionUi")
-- RemoteFunctions the UI invokes. ServerSetup progression_spy replaces every one with a logging proxy that returns
-- false, "money" (the real handlers never run): Rebirth, UseBoost and DailyClaim would change saved state.
UiSpec.RemoteFunctions = {
	"BuyUpgrade",
	"Rebirth",
	"UseBoost",
	"DailyClaim",
	"QuestClaim",
	-- Market (Client/MarketUi Detail/Action) and Shop codes (Client/ShopUi Redeem)
	"MarketPurchase",
	"MarketEquip",
	"RedeemCode",
	-- Checkpoints (Client/CheckpointUi Cards/*) and gifting (Client/GiftPicker Confirm): the checkpoint_* and
	-- gift_* clicks Intercept them, so progression_spy must proxy them too
	"SetCheckpoint",
	"PrepareGift",
	-- Boss event (Client/BossEventUi): the boss_* clicks must never really join or leave
	"BossEventTeleport",
	"BossEventSetTeam",
	"BossEventLeave",
	"BossEventPrepRun",
	-- Paid spawn: the boss_paid_* clicks must never really prompt or start
	"BossBuy",
	"BossUseCredit",
	-- The Elf Mage's rhythm circles (Client/BossOsuUi): never a real press
	"BossOsu",
}
for _, item in
	{
		{
			Id = "progression_spy",
			What = "Intercepts BuyUpgrade and the other UiSpec.RemoteFunctions, logs args, returns false, money; real handlers never run. Snapshot first; restore always.",
		},
		{
			Id = "progression_buyable",
			What = "Unsaved fixture: empty tree, Money 100000, BestTrack 0; refresh badge. Snapshot required.",
		},
		{ Id = "progression_no_money", What = "Same tree fixture, Money 0. Snapshot required." },
		-- retired: offline_welcome, offline_double_open (design doc 4.19, owner 2026-11-03)
	}
do
	item.When = "before the corresponding progression scenario/click; restore afterwards"
	table.insert(UiSpec.ServerSetup, item)
end
for _, name in { "Upgrades" } do
	local path = "Racer" .. name .. "/Panel"
	table.insert(UiSpec.Clicks, {
		Id = "close_" .. string.lower(name),
		Gui = "Racer" .. name,
		Path = name == "Upgrades" and "Close/Face" or "Panel/Close",
		Prepare = only(path),
		NeedSetup = { "spy" },
		Expect = { Panels = { [path] = false }, Remote = false },
	})
end
-- retired: claim_welcome and offline_double_click (design doc 4.19, owner 2026-11-03)
-- retired: exit_upgrades: EXIT is hidden, nothing to press (UI audit A30); ui_upgrades upgrades_exit_hidden pins that
-- + then - (run in this order, so the tree zoom ends where it started): the RacerUpgrades attribute TreeZoom
-- (UpgradeTreeView zoom()) rises after + and falls after -, the panel stays open, nothing is sent to the server.
for _, zoom in { "in", "out" } do
	table.insert(UiSpec.Clicks, {
		Id = "tree_zoom_" .. zoom,
		Gui = "RacerUpgrades",
		Path = zoom == "in" and "ZoomTools/ZoomIn/Face" or "ZoomTools/ZoomOut/Face",
		Prepare = only("RacerUpgrades/Panel"),
		NeedSetup = { "spy" },
		Expect = {
			Panels = { ["RacerUpgrades/Panel"] = true },
			Remote = false,
			After = { "tree_zoomed_" .. zoom },
		},
	})
end
table.insert(UiSpec.Clicks, {
	Id = "upgrade_start_inert",
	Gui = "RacerUpgrades",
	Path = "Panel/Canvas/TreeWorld/Start",
	Prepare = only("RacerUpgrades/Panel"),
	NeedSetup = { "on_foot", "auto_roll_off", "spy", "progression_spy" },
	Expect = { Panels = { ["RacerUpgrades/Panel"] = true }, Remote = false, After = { "progression_not_optimistic" } },
})
table.insert(UiSpec.Clicks, {
	Id = "open_upgrades",
	Gui = "HudChrome",
	Path = "UpgradeSlot/Upgrade",
	Prepare = { Closed = CLOSED, Showcase = false },
	NeedSetup = { "spy" },
	Expect = { Panels = { ["RacerUpgrades/Panel"] = true }, Remote = false },
})
-- No toggle_upgrades_closed click: the tree is a full-screen overlay that need not leave the HUD tiles clickable
-- (docs/UPGRADE_TREE_SPEC.md section 5, HUD_LAYOUT_SPEC.md sections 1 and 6, owner 2026-10-26); it closes through
-- its own Close (close_upgrades) button.
-- The weather Card toggles on a click (tap): the first click shows it, the second hides it, even while the pointer
-- still rests on the icon (hover shows it again only on the next MouseEnter). Run the two in this order.
for _, open in { true, false } do
	table.insert(UiSpec.Clicks, {
		Id = open and "weather_card_open" or "weather_card_close",
		Gui = "RacerProgression",
		Path = "WeatherIcon",
		Prepare = { Closed = CLOSED, Showcase = false },
		NeedSetup = { "weather_rain", "spy" },
		Expect = { Remote = false, After = { open and "weather_card_shown" or "weather_card_hidden" } },
	})
end
table.insert(UiSpec.Clicks, {
	Id = "buy_upgrade",
	Gui = "RacerUpgrades",
	Path = "Panel/Canvas/TreeWorld/money_1",
	Prepare = only("RacerUpgrades/Panel"),
	NeedSetup = { "on_foot", "auto_roll_off", "progression_buyable", "spy", "progression_spy" },
	Expect = { Remote = { Name = "BuyUpgrade", Arg = "upgrade_id" }, After = { "progression_not_optimistic" } },
})
table.insert(UiSpec.Clicks, {
	Id = "upgrade_no_money",
	Gui = "RacerUpgrades",
	Path = "Panel/Canvas/TreeWorld/money_1",
	Prepare = only("RacerUpgrades/Panel"),
	NeedSetup = { "on_foot", "auto_roll_off", "progression_no_money", "spy", "progression_spy" },
	Expect = { Remote = false, After = { "progression_not_optimistic" } },
})
for _, item in
	{
		-- retired: offline_zero (design doc 4.19, owner 2026-11-03)
		{ Id = "weather_rain", What = "Replicates rain with 180 seconds remaining; run ui_weather." },
		{ Id = "weather_night", What = "Replicates night with 180 seconds remaining; run ui_weather." },
		{ Id = "weather_gold", What = "Replicates gold with 180 seconds remaining; run ui_weather." },
		{ Id = "weather_aurora", What = "Replicates aurora with 180 seconds remaining; run ui_weather." },
		{
			Id = "weather_clear",
			What = "Replicates no event; run ui_weather: the icon stays, with the Clear icon and an empty Time.",
		},
		{
			Id = "weather_clear_event",
			What = "Replicates the weather id 'clear' with 180 seconds remaining; run ui_weather.",
		},
		-- Displayed odds (UiSpec.RollOdds): each plants two RollResults at the test client only (nothing is rolled,
		-- granted or paid) and turns AutoRoll off until 'restore'
		{
			Id = "roll_odds_luck2",
			What = "Plants a character with a Chance at luck 2; display remains base rarity; run ui_roll_odds.",
		},
		{ Id = "roll_odds_round", What = "Same character at luck 3; display remains base rarity; run ui_roll_odds." },
		{
			Id = "roll_odds_clamp",
			What = "Same character at extreme luck; display remains base rarity; run ui_roll_odds.",
		},
		{ Id = "roll_odds_luck1", What = "Same character at luck 1 (base odds); run ui_roll_odds." },
		{ Id = "roll_odds_no_luck", What = "Same character with NO 6th argument (base odds); run ui_roll_odds." },
		{
			Id = "roll_odds_catchall",
			What = "The catch-all character (Chance 1) at luck 2 ('1 in 1'); run ui_roll_odds.",
		},
		{
			Id = "weather_rain_roll",
			What = "weather_rain, then plants the Rain character (else a character with a Chance) at the luck the server gives this "
				.. "player during Rain (GachaService.Luck x WeatherConfig rain Luck); run ui_weather.",
		},
	}
do
	item.When = "after a FRESH snapshot (restore consumes it); run stated scenario with UiTestScenario attribute, "
		.. "then restore."
	table.insert(UiSpec.ServerSetup, item)
end
-- Required additional fixture runs: UiTestScenario invokes exactly one existing check without the long roll suite.
--[[
Fixture run protocol (ui-tester), per FixtureChecks entry, in order:
  1. SERVER datamodel: run Setup through the UiTestSetup protocol above (UiTestSetup / UiTestSetupDone, check
     UiTestSetupError).
  2. SERVER datamodel: ReplicatedStorage:SetAttribute("UiTestScenario", nil), then "UiTestScenario" = Scenario
     (ReplicatedStorage attributes replicate server -> client; the client harness listens for the change).
  3. Read the result on the CLIENT, never on the server: the harness prints "[UITEST] {json}" for the scenario in the
     console (Output) and sets the LocalPlayer attribute "UiTestScenarioResult" = that JSON. Client attribute changes
     do NOT replicate, so Players.<name>:GetAttribute("UiTestScenarioResult") read on the SERVER datamodel is always
     nil/stale: read it with execute_luau in the CLIENT datamodel (Players.LocalPlayer), or read the console line.
     The same holds for every result attribute the client harness sets on LocalPlayer: "UiTestResult" (full run),
     "UiTestClickResult" and "UiTestClickTarget" (clicks).
     After the JSON line a lone scenario or click also prints a short "[UITEST] RESULT <scenario> pass=<bool>
     checks=<n> fail=<n> chars=<json length> fails=<up to 8 failing check names>" line (L31): tools/studio/read_owed
     uses it when the full line can not be read back from the Output.
  4. Before step 2 of the next fixture, clear the stale result on the client (or compare the JSON's "scenario" and wait
     for a new value) so a previous run's result is not taken for this one.
  5. Restore the setup (snapshot restore) after the scenario's result arrived.
]]
UiSpec.Progression.FixtureChecks = {
	-- retired: ui_speed_dial and ui_speed_float on foot (no speedometer, no Speed stat: design doc 4.13, owner 2026-11-01)
	-- World billboards read parts near the hub: with StreamingEnabled they exist only while the
	-- avatar stands there (on_foot = at the walk spawn in the hub), not while the main run races the chain
	-- (was ui_billboards, whose Needs auto_racing made the on-foot branch unreachable)
	{ Setup = "on_foot", Scenario = "ui_plaza_on_foot" },
	-- Design doc 4.29: beaten and locked enemy tiles side by side, with known best times
	{ Setup = "defeated_states", Scenario = "ui_defeated" },
	-- retired: ui_offline_welcome, ui_offline_double, ui_offline_zero (design doc 4.19, owner 2026-11-03)
	{ Setup = "weather_rain", Scenario = "ui_weather" },
	{ Setup = "weather_night", Scenario = "ui_weather" },
	{ Setup = "weather_gold", Scenario = "ui_weather" },
	{ Setup = "weather_aurora", Scenario = "ui_weather" },
	{ Setup = "weather_clear", Scenario = "ui_weather" },
	{ Setup = "weather_clear_event", Scenario = "ui_weather" },
	{ Setup = "weather_rain_roll", Scenario = "ui_weather" },
	{ Setup = "roll_odds_luck2", Scenario = "ui_roll_odds" },
	{ Setup = "roll_odds_round", Scenario = "ui_roll_odds" },
	{ Setup = "roll_odds_clamp", Scenario = "ui_roll_odds" },
	{ Setup = "roll_odds_luck1", Scenario = "ui_roll_odds" },
	{ Setup = "roll_odds_no_luck", Scenario = "ui_roll_odds" },
	{ Setup = "roll_odds_catchall", Scenario = "ui_roll_odds" },
}

--[[
Displayed odds (docs/WEATHER_EVENTS_SPEC.md "Displayed odds"; docs/ROLL_ANIMATION_SPEC.md). RollResult's 6th
argument is the roll's server luck for compatibility, but both Odds labels (RollToast/Toast `Odds`; RollShowcase/Card
`ResultOdds` and its alias `Odds`) show the catalog rarity with `HudFormat.Odds(Chance)`. The catch-all character (Chance 1)
shows "1 in 1". The Index and the roll announcement keep the base odds.

Each fixture sets the player attribute Attr = JSON { fixture, id, luck (absent when not sent), nonce }, waits for a
roll that may still be playing, then fires RollResult(id, false, 1, false, 0, luck) (compact) and, one animation
later, RollResult(id, false, 1, true, 0, luck) (emphasized: plays on the enlarged card). 'restore' clears Attr.
]]
UiSpec.RollOdds = {
	Attr = "UiTestRollOdds",
	Wait = 30, -- s for both planted rolls to land (the fixture first waits out the longest roll animation)
	-- The luck each fixture must send. Luck = that number; ChanceTimes = the character's Chance x it; NoLuck = no 6th
	-- argument; Event = at least that WeatherConfig event's Luck. CatchAll = the character has no Chance.
	Fixtures = {
		roll_odds_luck2 = { Luck = 2 },
		roll_odds_round = { Luck = 3 },
		roll_odds_clamp = { ChanceTimes = 4 },
		roll_odds_luck1 = { Luck = 1 },
		roll_odds_no_luck = { NoLuck = true },
		roll_odds_catchall = { Luck = 2, CatchAll = true },
		weather_rain_roll = { Event = "rain" },
	},
}

---------------------------------------------------------------------------------------------------------------
-- Rebirth clicks (gap closed 2026-10-13). progression_spy intercepts the Rebirth RemoteFunction, so no click here can
-- really rebirth; Prepare.Intercept refuses to publish the click otherwise.
for _, item in
	{
		{
			Id = "rebirth_eligible",
			What = "leaderstats.Money = RebirthConfig.Requirements(RebirthLevel).Money (the RebirthButton turns "
				.. "enabled). Snapshot required; restore puts Money back.",
		},
		{
			Id = "rebirth_not_eligible",
			What = "leaderstats.Money = that requirement - 1 (the RebirthButton is disabled). Snapshot required.",
		},
	}
do
	item.When =
		"before the rebirth_* click of the same name, after 'snapshot', 'spy' and 'progression_spy'; restore after"
	table.insert(UiSpec.ServerSetup, item)
end
local function rebirthPrepare(active)
	local prep = only("RacerRebirth/Panel")
	prep.Intercept = "Rebirth"
	prep.TargetActive = active
	return prep
end
table.insert(UiSpec.Clicks, {
	Id = "rebirth_disabled_fires_nothing",
	Gui = "RacerRebirth",
	Path = "Panel/Face/RebirthButton/Face",
	Prepare = rebirthPrepare(false),
	NeedSetup = { "rebirth_not_eligible", "spy", "progression_spy" },
	Expect = { Remote = false, After = { "rebirth_not_optimistic" } },
})
table.insert(UiSpec.Clicks, {
	Id = "rebirth_asks_server",
	Gui = "RacerRebirth",
	Path = "Panel/Face/RebirthButton/Face",
	Prepare = rebirthPrepare(true),
	NeedSetup = { "rebirth_eligible", "spy", "progression_spy" },
	Expect = { Remote = { Name = "Rebirth", Arg = "none" }, After = { "rebirth_not_optimistic" } },
})
---------------------------------------------------------------------------------------------------------------
-- Ascension clicks (design doc 4.52, ASCENSION_SPEC 9.1 and 9.3): the ASCEND tab, the ASCEND button and CANCEL, pressed
-- for real, in this order (a KeepPanels chain). The view's state is local attributes the first click's Before sets
-- (RebirthBest and RebirthLevel at the top level, rank 3) and the last one's restore puts back; the client only
-- displays them. ascend_spy intercepts Remotes.Ascend, so nothing here can Ascend (CONFIRM is pressed in ui_ascension,
-- through the panel's seam, with the same proxy).
table.insert(UiSpec.ServerSetup, {
	Id = "ascend_spy",
	What = 'Remotes.Ascend becomes a logging proxy that answers false, "Please wait" (ReplicatedStorage.UiTestAscendSpy '
		.. "Calls). restore:ascend_spy, or the full restore, puts the real remote back.",
	When = "before ui_ascension, ui_ascension_phone and the ascend_* clicks; restore after",
})
UiSpec.AscensionClicks = { Saved = nil }
local ASCEND_ATTRS = { RebirthLevel = 20, RebirthBest = 20, Ascension = 3, AscensionPoints = 3 }
local function ascendState()
	local player = game:GetService("Players").LocalPlayer
	local saved = UiSpec.AscensionClicks.Saved
	if not saved then
		saved = {}
		for name in ASCEND_ATTRS do
			saved[name] = { player:GetAttribute(name) }
		end
		UiSpec.AscensionClicks.Saved = saved
	end
	for name, value in ASCEND_ATTRS do
		player:SetAttribute(name, value)
	end
end
local function ascendRestore()
	local player = game:GetService("Players").LocalPlayer
	for name, box in UiSpec.AscensionClicks.Saved or {} do
		player:SetAttribute(name, box[1])
	end
	UiSpec.AscensionClicks.Saved = nil
end
table.insert(UiSpec.Clicks, {
	Id = "ascend_tab_opens_view",
	Gui = "RacerRebirth",
	Path = "Panel/Face/Header/Face/RebirthTabs/AscendTab",
	Prepare = (function()
		local prep = only("RacerRebirth/Panel")
		prep.Before = function()
			ascendState()
			task.wait(0.2) -- the tab shows on the attribute change
			return nil
		end
		prep.LeavePanels = true
		return prep
	end)(),
	NeedSetup = { "ascend_spy" },
	Expect = { Remote = false, After = { "ascend_view_shown" } },
})
table.insert(UiSpec.Clicks, {
	Id = "ascend_button_opens_confirm",
	Gui = "RacerRebirth",
	Path = "Panel/Face/Ascension/AscendButton",
	Prepare = {
		KeepPanels = true,
		LeavePanels = true,
		TargetActive = true,
		Before = function()
			ascendState()
			return nil
		end,
	},
	NeedSetup = { "ascend_spy" },
	Expect = { Remote = false, After = { "ascend_confirm_shown" } },
})
table.insert(UiSpec.Clicks, {
	Id = "ascend_cancel_closes",
	Gui = "RacerRebirth",
	Path = "Panel/Face/Ascension/Confirm/CancelButton",
	Prepare = {
		KeepPanels = true,
		EndPanels = {},
		Before = function()
			return ascendRestore
		end,
	},
	NeedSetup = { "ascend_spy" },
	Expect = { Remote = false, After = { "ascend_confirm_closed" } },
})
-- W2-02 (fa-econ2; WORLD2_SPEC "Undecided arrival"): a travelling player's rebirth is refused with "Travelling"
-- (RebirthService.Rebirth). The intercepted Rebirth answers that (ServerSetup rebirth_reply_travelling) and the button's
-- label must show it as readable text that UiSpec.Rebirth.ButtonReplies allows.
table.insert(UiSpec.ServerSetup, {
	Id = "rebirth_reply_travelling",
	What = 'The intercepted Rebirth RemoteFunction answers false, "Travelling" (RebirthService.Rebirth\'s reply to a '
		.. "travelling player) instead of the made-up reply. Gone on restore (with the spy folder).",
	When = "after 'rebirth_eligible', 'spy' and 'progression_spy', before the rebirth_travelling_reply_readable click; "
		.. "restore after",
})
-- The reply shows for 2.5 s only (RacerUiController), so this notes every ButtonLabel Text from before the click on.
local function watchRebirthReply()
	local watch = UiSpec.Rebirth.ReplyWatch
	table.clear(watch)
	watch.Texts = {}
	local node = game:GetService("Players").LocalPlayer:FindFirstChild("PlayerGui")
	for piece in string.gmatch(UiSpec.Rebirth.Button, "[^/]+") do
		node = node and node:FindFirstChild(piece)
	end
	local label = node and node:FindFirstChild(UiSpec.Rebirth.ButtonLabel, true)
	if not (label and label:IsA("TextLabel")) then
		watch.Missing = true
		return nil
	end
	local connection = label:GetPropertyChangedSignal("Text"):Connect(function()
		table.insert(watch.Texts, label.Text)
	end)
	return function()
		connection:Disconnect()
	end
end
local rebirthTravellingPrepare = rebirthPrepare(true)
rebirthTravellingPrepare.Before = watchRebirthReply
table.insert(UiSpec.Clicks, {
	Id = "rebirth_travelling_reply_readable",
	Gui = "RacerRebirth",
	Path = "Panel/Face/RebirthButton/Face",
	Prepare = rebirthTravellingPrepare,
	NeedSetup = { "rebirth_eligible", "spy", "progression_spy", "rebirth_reply_travelling" },
	Expect = {
		Remote = { Name = "Rebirth", Arg = "none" },
		After = { "rebirth_not_optimistic", "rebirth_travelling_reply_shown" },
	},
})

---------------------------------------------------------------------------------------------------------------
-- Daily rewards and quests share one PanelSwitch panel. Their persistent entry
-- buttons live in HudChrome; this ScreenGui owns only the panel and status.
UiSpec.Guis.DailyBoosts = {
	Source = "Client/BoostDailyUi",
	AlwaysOn = { "Status" },
	Readouts = { "Status" },
	NonInteractiveParts = { "Status" },
	Panels = { "ModalBackdrop" },
	Buttons = {
		{
			-- Kept but hidden under the art close in both views (QuestAnimeStyle, 5541c3f): no click can reach it, so the
			-- close clicks press AnimeQuests/Close (close_daily_modal, close_quests_modal).
			Path = "ModalBackdrop/Modal/Close",
			Does = "close_panel",
			Panel = "DailyBoosts/ModalBackdrop",
			Text = "×",
			ClickCoverage = "close_daily_modal",
		},
		{
			-- QuestAnimeStyle (5541c3f): the Quests view's art close, in place of the modal's Close while Quests show
			Path = "ModalBackdrop/Modal/AnimeQuests/Close",
			Does = "close_panel",
			Panel = "DailyBoosts/ModalBackdrop",
		},
		{
			Path = "ModalBackdrop/Modal/QuestTabs/Daily",
			Does = "local",
			Effect = "daily_quest_category",
			Text = "DAILY",
		},
		{
			Path = "ModalBackdrop/Modal/QuestTabs/Weekly",
			Does = "local",
			Effect = "weekly_quest_category",
			Text = "WEEKLY",
		},
		{
			Path = "ModalBackdrop/Modal/Content/*",
			Does = "local",
			Effect = "select_quest",
			Count = "dynamic",
		},
		{
			Path = "ModalBackdrop/Modal/Content/*/Claim",
			Does = "remote",
			Remote = "QuestClaim",
			Arg = "quest_id",
			Count = "dynamic",
			DisabledWhen = "incomplete_or_claimed",
		},
		{
			Path = "ModalBackdrop/Modal/Content/Claim",
			Does = "remote",
			Remote = "DailyClaim",
			Arg = "none",
			Count = "dynamic", -- Daily view only: exactly one (daily_shows_server_streak)
			DisabledWhen = "claimed_today",
		},
	},
}
-- Panels whose toggled Frame is a see-through, click-through dimmer: the overlap / top-control checks use this child
-- (the drawn, opaque panel) instead of the full-screen dimmer.
UiSpec.PanelBody = {
	["DailyBoosts/ModalBackdrop"] = "Modal",
	["MarketUi/Backdrop"] = "Panel",
	["ShopUi/Backdrop"] = "Panel",
}
table.insert(UiSpec.AllowOverlap, { "DailyBoosts/ModalBackdrop", "RacerHud/Money" })
-- Full-screen dimmers of the Shop, Market and Daily panels (owner 2026-10-20, docs/HUD_LAYOUT_SPEC.md section 6 and
-- docs/GAMEPASS_SHOP_SPEC.md): never a GuiButton, Active = false, so the HUD tiles behind stay clickable
-- (button_topmost_at_centre_shop_open / market_open / daily_boosts_open) and only their PanelBody takes clicks.
UiSpec.ClickThroughBackdrops = { "ShopUi/Backdrop", "MarketUi/Backdrop", "DailyBoosts/ModalBackdrop" }
UiSpec.EmptyClickStep = 40 -- px grid for ClickAt = "empty"
UiSpec.DailyBoosts = {
	Daily = "HudChrome/TopRight/Daily",
	Quests = "HudChrome/ShopColumn/Quests",
	Status = "DailyBoosts/Status",
	Panel = "DailyBoosts/ModalBackdrop",
	Title = "DailyBoosts/ModalBackdrop/Modal/Title",
	Close = "DailyBoosts/ModalBackdrop/Modal/Close",
	Content = "DailyBoosts/ModalBackdrop/Modal/Content",
	Modal = "DailyBoosts/ModalBackdrop/Modal", -- the PanelFrame panel its handscroll unrolls (UiSpec.SharedFrames Daily)
	-- the count line on the frame's footer plate (design doc 4.42, owner 2026-11-10; replaced Content/NextReward)
	Footer = "DailyBoosts/ModalBackdrop/Modal/AnimeQuests/Footer",
	QuestTabs = "DailyBoosts/ModalBackdrop/Modal/QuestTabs",
	QuestDetail = "DailyBoosts/ModalBackdrop/Modal/QuestDetail",
	DailyTitle = "DAILY REWARDS",
	QuestTitle = "QUESTS",
	DailyText = { [false] = "Daily", [true] = "%d:%02d:%02d" },
	TimerTolerance = 2, -- s between the shown timer and 86400 - os.time() % 86400
	DayRow = "Day%d", -- one reward card per DailyLoginConfig.Rewards entry with descendant text "DAY <n>"
	DayText = "DAY %d",
	DoneMark = "✓",
	ClaimText = { [false] = "CLAIM DAY %d", [true] = "CLAIMED TODAY" }, -- [claimed today]; %d = min(streak + 1, 7)
	-- The Quests view only (ui_daily_boosts quest_detail_phone_visibility). The Daily rewards cards have no phone layout:
	-- design doc 4.46 "Daily rewards", owner 2026-12-22 (ui_daily_cards, UiTest/DailyCardLayout).
	PhoneMaxHeight = 500,
	-- Backpack owns potion presentation (its Misc tab; HUD_LAYOUT_SPEC section 3): the potions_* clicks judge it there.
	-- The potion the boost_owned fixture gives (two of it, none running): its tile is Items/<id>, the click snapshot holds
	-- its Boost_ / BoostUntil_ attributes.
	FixtureBoost = "LuckI",
	PotionBottles = "RacerProgression/PotionStatus", -- the active bottles, <Category>Potion (HUD_LAYOUT_SPEC section 5)
}
table.insert(CLOSED, "DailyBoosts/ModalBackdrop")
for _, item in
	{
		{
			Id = "daily_unclaimed",
			What = "DailyLast = -1: today's reward can be claimed (no auto-open: DismissDaily marked today shown).",
		},
		{ Id = "daily_claimed", What = "DailyLast = today's UTC day: CLAIMED TODAY, the button counts down." },
		{
			Id = "boost_owned",
			What = "Unsaved Boost_LuckI = 2, BoostUntil_LuckI = 0 (UiSpec.DailyBoosts.FixtureBoost): the Backpack's "
				.. "Misc tab has its tile and no bottle runs for it.",
		},
	}
do
	item.When = "before the daily_* / potions_* click that names it, after 'snapshot'; restore puts the attributes back"
	table.insert(UiSpec.ServerSetup, item)
end
local DAILY = "DailyBoosts/ModalBackdrop"
table.insert(UiSpec.Clicks, {
	Id = "open_backpack",
	Gui = "HudChrome",
	Path = "Grid/Items",
	Prepare = { Closed = CLOSED, Showcase = false },
	NeedSetup = { "spy" },
	Expect = { Panels = { ["RacerBackpack/Panel"] = true }, Remote = false },
})
table.insert(UiSpec.Clicks, {
	Id = "close_backpack",
	Gui = "RacerBackpack",
	Path = "Panel/Header/Close",
	Prepare = only("RacerBackpack/Panel"),
	Expect = { Panels = { ["RacerBackpack/Panel"] = false }, Remote = false },
})
-- Potions (HUD_LAYOUT_SPEC section 3: a potion tile asks the server to use one). A chain before the tab loop, which ends
-- on Characters: the Misc tab shows the server's inventory, then a use is only asked for, never shown before the server
-- says so (UseBoost is a RemoteFunction progression_spy proxies; the refused reply leaves Count and the bottles as they were).
table.insert(UiSpec.Clicks, {
	Id = "potions_misc_tab",
	Gui = "RacerBackpack",
	Path = "Panel/Tabs/MiscTab",
	Prepare = (function()
		local prepare = only("RacerBackpack/Panel")
		prepare.OpenFirst, prepare.LeavePanels, prepare.RequireShown = true, true, true
		return prepare
	end)(),
	NeedSetup = { "boost_owned", "spy", "progression_spy" },
	Expect = {
		Panels = { ["RacerBackpack/Panel"] = true },
		Remote = false,
		After = { "bag_shows_server_inventory" },
	},
})
table.insert(UiSpec.Clicks, {
	Id = "potions_use",
	Gui = "RacerBackpack",
	Path = "Panel/Items/" .. UiSpec.DailyBoosts.FixtureBoost,
	Prepare = { KeepPanels = true, Showcase = false, RequireShown = true, Intercept = "UseBoost", EndPanels = {} },
	NeedSetup = { "boost_owned", "spy", "progression_spy" },
	Expect = {
		Panels = { ["RacerBackpack/Panel"] = true },
		Remote = { Name = "UseBoost", Args = { UiSpec.DailyBoosts.FixtureBoost } },
		After = { "boost_not_optimistic", "bag_shows_server_inventory" },
	},
})
-- Before the tab loop, which ends on Characters. Bag art needs entries, so it has its own fixture.
table.insert(UiSpec.Clicks, {
	Id = "sidekicks_bag_art",
	Gui = "RacerBackpack",
	Path = "Panel/Tabs/SidekicksTab",
	Prepare = only("RacerBackpack/Panel"),
	NeedSetup = { "spy", "sidekick_states" },
	Expect = { Panels = { ["RacerBackpack/Panel"] = true }, Remote = false, After = { "sidekicks_bag_art" } },
})
-- Before the tab loop too. Equip and Take off act on the Relics view, which relics_tab just opened (the session keeps the
-- tab); the badge click leaves on Characters, which the loop ends on anyway.
table.insert(UiSpec.Clicks, {
	Id = "relics_tab",
	Gui = "RacerBackpack",
	Path = "Panel/Tabs/RelicsTab",
	Prepare = only("RacerBackpack/Panel"),
	NeedSetup = { "spy", "relic_states" },
	Expect = { Panels = { ["RacerBackpack/Panel"] = true }, Remote = false, After = { "relics_tab" } },
})
-- Tiles open Client/ItemMenu (design doc 4.36, 4.38). One flow is a chain: a tile click leaves the Backpack open, each step keeps the
-- panels, the last closes them. RelicEquip and RelicSell stay out of UiSpec.RemoteFunctions, like SidekickSummon: these clicks
-- equip and sell for real, on relic_states' fixture, and are judged After. {relic_first} and the others: UiSpec.Backpack.EntryTokens.
local BAG_PANEL = "RacerBackpack/Panel"
-- `steps`: { id, gui, path, after, extra Prepare fields }; the first is the opening click, with its NeedSetup in `need`.
function UiSpec.AddMenuChain(need, panel, steps)
	for i, step in steps do
		local prepare = { KeepPanels = true, Showcase = false, RequireShown = true }
		if i == 1 then
			prepare = only(panel)
			prepare.OpenFirst, prepare.LeavePanels, prepare.RequireShown = true, true, true
		elseif i == #steps then
			prepare.EndPanels = {}
		end
		for key, value in step[5] or {} do
			prepare[key] = value
		end
		table.insert(UiSpec.Clicks, {
			Id = step[1],
			Gui = step[2],
			Path = step[3],
			ClickAt = step[6],
			Prepare = prepare,
			NeedSetup = i == 1 and need or { "spy" },
			Expect = { Panels = { [panel] = true }, Remote = false, After = step[4] and { step[4] } or nil },
		})
	end
end
local MENU = "RacerItemMenu"
UiSpec.AddMenuChain({ "spy", "relic_states_bare" }, BAG_PANEL, {
	{ "relics_menu_tile", "RacerBackpack", "Panel/Items/{relic_first}", "item_menu_free" },
	{ "relics_picker_open", MENU, "Menu/Equip", "item_picker_shown" },
	{ "relics_picker_close", MENU, "Picker/Close", "item_menu_closed" },
})
UiSpec.AddMenuChain({ "spy" }, BAG_PANEL, {
	{ "relics_equip_tile", "RacerBackpack", "Panel/Items/{relic_first}" },
	{ "relics_equip_menu", MENU, "Menu/Equip" },
	{ "relics_equip", MENU, "Picker/Characters/{owned_first}", "relics_equip" },
})
UiSpec.AddMenuChain({ "spy", "relic_states" }, BAG_PANEL, {
	{ "relics_worn_tile", "RacerBackpack", "Panel/Items/{relic_worn}", "item_menu_worn" },
	{ "relics_sell_worn", MENU, "Menu/Sell", "item_menu_stays", { TargetActive = false } },
	{ "relics_take_off", MENU, "Menu/Equip", "relics_take_off" },
})
UiSpec.AddMenuChain({ "spy", "relic_states_bare" }, BAG_PANEL, {
	{ "relics_sell_tile", "RacerBackpack", "Panel/Items/{relic_first}" },
	{ "relics_sell_menu", MENU, "Menu/Sell", "item_confirm_shown" },
	{ "relics_sell_cancel", MENU, "Confirm/Cancel", "item_menu_closed" },
})
UiSpec.AddMenuChain({ "spy" }, BAG_PANEL, {
	{ "relics_sell_again_tile", "RacerBackpack", "Panel/Items/{relic_first}" },
	{ "relics_sell_again_menu", MENU, "Menu/Sell" },
	{ "relics_sell", MENU, "Confirm/Yes", "relics_sold" },
})
-- The same menu from a Sidekick tile; its sale is judged by the sidekicks scenario on the server.
UiSpec.AddMenuChain({ "spy", "sidekick_states" }, BAG_PANEL, {
	{ "sidekicks_menu_tab", "RacerBackpack", "Panel/Tabs/SidekicksTab" }, -- the Bag kept relics_tab's view
	{ "sidekicks_menu_tile", "RacerBackpack", "Panel/Items/{sidekick_first}", "item_menu_free" },
	{ "sidekicks_menu_sell", MENU, "Menu/Sell", "item_confirm_shown" },
	{ "sidekicks_menu_cancel", MENU, "Confirm/Cancel", "item_menu_closed" },
})
table.insert(UiSpec.Clicks, {
	Id = "relics_character_badge",
	Gui = "RacerBackpack",
	Path = "Panel/Tabs/CharactersTab",
	Prepare = only("RacerBackpack/Panel"),
	NeedSetup = { "spy", "relic_states" },
	Expect = { Panels = { ["RacerBackpack/Panel"] = true }, Remote = false, After = { "relics_character_badge" } },
})
-- Characters last: the Backpack keeps the Characters view for the backpack_pick_character click below.
for _, tab in { "Misc", "Trails", "Auras", "Sidekicks", "Relics", "Characters" } do
	table.insert(UiSpec.Clicks, {
		Id = "backpack_" .. string.lower(tab),
		Gui = "RacerBackpack",
		Path = "Panel/Tabs/" .. tab .. "Tab",
		Prepare = only("RacerBackpack/Panel"),
		Expect = {
			Panels = { ["RacerBackpack/Panel"] = true },
			Remote = false,
			After = tab == "Characters" and { "backpack_characters_grid" } or nil,
		},
	})
end
-- Sell and Mass sell (design doc 4.41), from the Characters view the loop ended on. No sale here: the real ones are the server's `bag`.
UiSpec.AddMenuChain({ "spy", "bag_spares" }, BAG_PANEL, {
	{ "backpack_sell_spares", "RacerBackpack", "Panel/SellSpares", "item_stepper_shown" },
	{ "backpack_sell_spares_cancel", MENU, "Confirm/Cancel", "item_menu_closed" },
	{ "backpack_mass_enter", "RacerBackpack", "Panel/Header/Toolbar/MassSell", "mass_mode_shown" },
	{ "backpack_mass_all", "RacerBackpack", "Panel/MassBar/SelectAll", "mass_all_selected" },
	{ "backpack_mass_sell", "RacerBackpack", "Panel/MassBar/Sell", "item_confirm_shown" },
	{ "backpack_mass_sell_cancel", MENU, "Confirm/Cancel", "item_menu_closed" },
	{ "backpack_mass_cancel", "RacerBackpack", "Panel/MassBar/Cancel", "mass_mode_left" },
})
UiSpec.Clicks[#UiSpec.Clicks].NeedSetup = { "spy", "bag_spares_clear" }
for _, item in
	{
		{
			Id = "bag_spares",
			What = "2 Copies on every owned character; bag_spares_clear or 'restore' puts them back.",
		},
		{ Id = "bag_spares_clear", What = "Copies as they stood before bag_spares." },
		{ Id = "bag_full_hit", What = "Fires Remotes.BagFullHit to this client, as a blocked auto-roll try does." },
		{
			Id = "bag_full_sold",
			What = "A bag at its cap with auto sell on at a huge N, so the real auto-roll loop sells each roll; bag_spares_clear puts it back.",
		},
	}
do
	item.When = "the backpack_* sale clicks and ui_bag_full"
	table.insert(UiSpec.ServerSetup, item)
end
-- Backpack Characters tiles (c1 / u4): a tile click only picks the character, nothing is sent (owner 2026-11-12, 4.40: the
-- team slot buttons left for the Team panel, UiSpec.Team). Retired: a tile click firing EquipCharacter and the "equipped tile fires nothing"
-- click backpack_equipped_car (the Team of 3 replaced the single equip, design doc 4.2).
table.insert(UiSpec.Clicks, {
	Id = "backpack_pick_character",
	Gui = "RacerBackpack",
	Path = "Panel/Items/{discovered_unequipped}",
	Prepare = {
		Open = { "RacerBackpack/Panel" },
		Closed = only("RacerBackpack/Panel").Closed,
		Showcase = false,
		ScrollIntoView = true,
	},
	NeedSetup = { "spy", "index_states" },
	Expect = { Remote = false, After = { "backpack_characters_grid" } },
})
-- QuestAnimeStyle (5541c3f) dresses the Daily view too: its art close AnimeQuests/Close shows there and the modal's own
-- Close stays hidden under it. So the Daily close is pressed in the Daily view, opened by a real press on the pill.
table.insert(UiSpec.Clicks, {
	Id = "close_daily_modal",
	Gui = "DailyBoosts",
	Path = "ModalBackdrop/Modal/AnimeQuests/Close",
	Prepare = {
		Closed = CLOSED,
		Showcase = false,
		PressFirst = { Path = "HudChrome/TopRight/Daily", Until = "DailyBoosts/ModalBackdrop/Modal/AnimeQuests/Close" },
	},
	NeedSetup = { "spy" },
	Expect = { Panels = { [DAILY] = false }, Remote = false },
})
table.insert(UiSpec.Clicks, {
	Id = "open_daily",
	Gui = "HudChrome",
	Path = "TopRight/Daily",
	Prepare = { Closed = CLOSED, Showcase = false },
	NeedSetup = { "daily_unclaimed", "spy", "progression_spy" },
	-- daily_shows_server_streak: the cards' completion marks and Claim follow DailyStreak / DailyLast (L20b: in no click since the fork)
	Expect = {
		Panels = { [DAILY] = true },
		Remote = false,
		After = { "daily_rewards_view", "daily_shows_server_streak" },
	},
})
table.insert(UiSpec.Clicks, {
	Id = "daily_claim",
	Gui = "DailyBoosts",
	Path = "ModalBackdrop/Modal/Content/Claim",
	-- ScrollIntoView (L35): at a short window (World 1 1271x406) the cards keep their 140 floor and CLAIM sits below the
	-- fold of the Content ScrollingFrame (BoostDailyUi placeDaily, "the area scrolls"); Studio pass 2 aimed at screen
	-- y 438 of 406 and hit nothing. A player scrolls to it: phones keep the desktop layout (design doc 4.46 "Daily
	-- rewards", owner 2026-12-22), and placeDaily keeps its 140 card floor there, so the area scrolls.
	Prepare = {
		Open = { DAILY },
		Showcase = false,
		Intercept = "DailyClaim",
		TargetActive = true,
		ScrollIntoView = true,
	},
	NeedSetup = { "daily_unclaimed", "spy", "progression_spy" },
	Expect = {
		Remote = { Name = "DailyClaim", Arg = "none" },
		After = { "daily_not_optimistic", "daily_rewards_view" },
	},
})
table.insert(UiSpec.Clicks, {
	Id = "open_daily_claimed",
	Gui = "HudChrome",
	Path = "TopRight/Daily",
	-- Starts closed (the Daily pill toggles: pressing it with Daily open closes it), then the click opens it
	Prepare = { Closed = CLOSED, Showcase = false },
	NeedSetup = { "daily_claimed", "spy", "progression_spy" },
	-- daily_shows_server_streak: the cards' completion marks and Claim follow DailyStreak / DailyLast (L20b: in no click since the fork)
	Expect = {
		Panels = { [DAILY] = true },
		Remote = false,
		After = { "daily_rewards_view", "daily_shows_server_streak" },
	},
})
table.insert(UiSpec.Clicks, {
	Id = "daily_claim_claimed_fires_nothing",
	Gui = "DailyBoosts",
	Path = "ModalBackdrop/Modal/Content/Claim",
	-- the same CLAIM below the fold on a short window as daily_claim (L35)
	Prepare = {
		Open = { DAILY },
		Showcase = false,
		Intercept = "DailyClaim",
		TargetActive = false,
		ScrollIntoView = true,
	},
	NeedSetup = { "daily_claimed", "spy", "progression_spy" },
	Expect = { Remote = false, After = { "daily_not_optimistic" } },
})
-- The Quests view's own close (QuestAnimeStyle art close): opened by a real press on the Quests button first.
table.insert(UiSpec.Clicks, {
	Id = "close_quests_modal",
	Gui = "DailyBoosts",
	Path = "ModalBackdrop/Modal/AnimeQuests/Close",
	Prepare = {
		Closed = CLOSED,
		Showcase = false,
		PressFirst = {
			Path = "HudChrome/ShopColumn/Quests",
			Until = "DailyBoosts/ModalBackdrop/Modal/AnimeQuests/Close",
		},
	},
	NeedSetup = { "spy" },
	Expect = { Panels = { [DAILY] = false }, Remote = false },
})
table.insert(UiSpec.Clicks, {
	Id = "open_quests",
	Gui = "HudChrome",
	Path = "ShopColumn/Quests",
	Prepare = { Closed = CLOSED, Showcase = false },
	NeedSetup = { "spy" },
	Expect = { Panels = { [DAILY] = true }, Remote = false, After = { "quests_daily_view" } },
})
for _, category in { "Weekly", "Daily" } do
	table.insert(UiSpec.Clicks, {
		Id = "quests_" .. string.lower(category) .. "_tab",
		Gui = "DailyBoosts",
		Path = "ModalBackdrop/Modal/QuestTabs/" .. category,
		Prepare = { Open = { DAILY }, Showcase = false },
		NeedSetup = { "spy" },
		Expect = {
			Panels = { [DAILY] = true },
			Remote = false,
			After = { "quests_" .. string.lower(category) .. "_view" },
		},
	})
end
table.insert(UiSpec.Clicks, {
	Id = "select_daily_quest",
	Gui = "DailyBoosts",
	Path = "ModalBackdrop/Modal/Content/daily_races",
	Prepare = { Open = { DAILY }, Showcase = false },
	NeedSetup = { "spy" },
	Expect = { Panels = { [DAILY] = true }, Remote = false, After = { "quest_detail_selected" } },
})
-- docs/QUESTS_SPEC.md: the server decides progress and claims. quest_incomplete / quest_complete set today's
-- daily_races quest (UiSpec.ServerSetup); Intercept keeps the real claim (a potion reward) from ever running.
-- BoostDailyUi draws the quest rows only when the Quests view opens (showQuests reads QuestDailyProgress then), so a
-- fixture set while rows are drawn leaves them stale: each claim click reopens the view by a real press on the pill.
local QUEST_REOPEN =
	{ Path = "HudChrome/ShopColumn/Quests", Until = "DailyBoosts/ModalBackdrop/Modal/AnimeQuests/Close" }
for _, item in
	{
		{ Id = "quest_incomplete", What = "Today's daily_races quest unclaimed at progress 0: its Claim is disabled." },
		{ Id = "quest_complete", What = "Today's daily_races quest unclaimed at its Target: its Claim is enabled." },
	}
do
	item.When = "before the quest_claim_* click that names it, after 'snapshot'; restore applies the quest snapshot"
	table.insert(UiSpec.ServerSetup, item)
end
table.insert(UiSpec.Clicks, {
	Id = "quest_claim_disabled_fires_nothing",
	Gui = "DailyBoosts",
	Path = "ModalBackdrop/Modal/Content/daily_races/Claim",
	Prepare = {
		Closed = CLOSED,
		Showcase = false,
		PressFirst = QUEST_REOPEN,
		Intercept = "QuestClaim",
		TargetActive = false,
	},
	NeedSetup = { "quest_incomplete", "spy", "progression_spy" },
	Expect = { Panels = { [DAILY] = true }, Remote = false },
})
-- A completable quest's Claim asks the server for THAT quest: QuestClaim(weekly = false, "daily_races"), once
table.insert(UiSpec.Clicks, {
	Id = "quest_claim_asks_server",
	Gui = "DailyBoosts",
	Path = "ModalBackdrop/Modal/Content/daily_races/Claim",
	Prepare = {
		Closed = CLOSED,
		Showcase = false,
		PressFirst = QUEST_REOPEN,
		Intercept = "QuestClaim",
		TargetActive = true,
	},
	NeedSetup = { "quest_complete", "spy", "progression_spy" },
	Expect = { Panels = { [DAILY] = true }, Remote = { Name = "QuestClaim", Args = { false, "daily_races" } } },
})

---------------------------------------------------------------------------------------------------------------
-- Duels (docs/DUEL_SPEC.md section 3, Client/DuelUi; written 2026-10-13 BEFORE the UI exists: red until it is built).
-- ScreenGui DuelUi (IgnoreGuiInset): PickPanel (Title, Opponent, Tracks/Track<n>, Close), InvitePanel (Title, Text,
-- Accept, Decline), Countdown and Toast (TextLabels, never Active). The server drives it with ONE table argument on
-- Remotes.Duel.OnClientEvent; the buttons answer with Remotes.Duel:FireServer("Pick", n) / ("Respond", boolean).
UiSpec.Guis.DuelUi = {
	Source = "Client/DuelUi",
	AlwaysOn = { "Toast" }, -- its place is kept free of every always-on element even while it is hidden
	Readouts = { "Toast" },
	NonInteractiveParts = { "Countdown", "Toast" },
	Panels = { "PickPanel", "InvitePanel" },
	Buttons = {
		{ Path = "PickPanel/Close", Does = "close_panel", Panel = "DuelUi/PickPanel", Text = "X" },
		{
			Path = "PickPanel/Tracks/*",
			Does = "remote",
			Remote = "Duel",
			Args = "Pick, <that button's track number>",
			Count = "duel_tracks",
			Label = "TRACK <n>",
		},
		{ Path = "InvitePanel/Accept", Does = "remote", Remote = "Duel", Args = "Respond, true", Text = "ACCEPT" },
		{ Path = "InvitePanel/Decline", Does = "remote", Remote = "Duel", Args = "Respond, false", Text = "DECLINE" },
	},
}
UiSpec.Duel = {
	Gui = "DuelUi",
	Remote = "Duel",
	Pick = "DuelUi/PickPanel",
	Invite = "DuelUi/InvitePanel",
	Countdown = "DuelUi/Countdown",
	Toast = "DuelUi/Toast",
	PickTitle = "PICK A TRACK",
	OpponentText = "vs %s",
	TrackName = "Track%d", -- DuelUi/PickPanel/Tracks/<TrackName>
	TrackText = "TRACK %d",
	CloseText = "X",
	InviteTitle = "DUEL REQUEST",
	InviteText = "%s challenges you on Track %d",
	AcceptText = "ACCEPT",
	DeclineText = "DECLINE",
	GoText = "GO!", -- from ServerStart (workspace:GetServerTimeNow()); before it the whole seconds left: 3, 2, 1
	GoSeconds = 1, -- the Countdown hides about this long after GO!
	ResultText = { Win = "YOU WIN!", Lose = "YOU LOSE", Draw = "DRAW" },
	CancelText = {
		Declined = "DUEL DECLINED",
		InviteTimeout = "NO ANSWER",
		PickTimeout = "DUEL CANCELLED",
		-- The opponent left an invite, a countdown or a race: the toast stays (design doc 4.49, owner 2026-11-30). A target
		-- leaving while being picked is Reason "TargetLeft": no toast (UiSpec.Duel.QuietReasons, ui_duel_pick_target_left_quiet).
		Left = "OPPONENT LEFT",
		NotOnFoot = "PLAYER IS RACING",
		Busy = "PLAYER IS BUSY",
		Cooldown = "WAIT A MOMENT",
		NotLoaded = "PLAYER NOT READY",
	},
	CancelDefault = "DUEL CANCELLED", -- any other Reason
	-- Cancelled reasons that close the duel panels with no toast (design doc 4.49, owner 2026-11-30: a target who leaves
	-- while being picked cancels the request quietly).
	QuietReasons = { TargetLeft = true },
	ToastSeconds = 3, -- the Toast hides this long after a Result / Cancelled
	ShowGrace = 0.3, -- s after a message for the UI to show its state
	Grace = 0.75, -- s around the "about 1 s" / "3 s" hide times
	BoundaryGuard = 0.25, -- s around each whole second of the countdown where either text is accepted
	-- The panels' check prefixes. Since the owner's 2026-12-21 answer (DUEL_SPEC 3) they sit in the shared panel band
	-- (design doc 4.42 "Panel size"; the phone band on phones), are UiSpec.BandPanels, and ui_layout judges them with
	-- the band checks at every viewport: <prefix>_centred_x (in the band), _below_autorace / _above_turbo (the band's
	-- limits), _clear_of_nav, _inside_band, _band_centred_y and _positive_size.
	Panels = { ["DuelUi/PickPanel"] = "duel_pick_panel", ["DuelUi/InvitePanel"] = "duel_invite_panel" },
	-- The server fixtures' message content (UiTestSetup duel_*)
	Fixture = { Opponent = "UiTestRival", Tracks = { 1, 2, 3 }, Track = 2, SecondTracks = { 2 } },
	PrepAttr = "UiTestDuelPrep", -- player attribute "<PanelSwitch name>:<nonce>": the harness opens that panel first
	ProbeField = "UiTestPanelProbe", -- extra message field (ignored by the game): the harness opens that panel
	ProbeAt = 1, -- s after the message
}
for path, name in { ["DuelUi/PickPanel"] = "DuelPick", ["DuelUi/InvitePanel"] = "DuelInvite" } do
	UiSpec.PanelSwitch.Names[path] = name
	table.insert(UiSpec.AllowOverlap, { path, "RacerHud/Money" })
end
table.insert(CLOSED, "DuelUi/PickPanel")
table.insert(CLOSED, "DuelUi/InvitePanel")
UiSpec.HiddenWhilePanelOpen["DuelUi/Toast"] = "any" -- contract: the result toast hides when a panel opens
table.insert(UiSpec.ClientScripts, "DuelUi")
do
	local what = {
		duel_pick = "PickTrack { Opponent, Tracks = Fixture.Tracks }.",
		duel_pick_replaced = "PickTrack with Fixture.Tracks, then PickTrack with Fixture.SecondTracks (old buttons go).",
		duel_pick_over_index = "Asks the harness to open the Index panel (PrepAttr), then PickTrack.",
		duel_invite = "Invite { Opponent, Track = Fixture.Track }.",
		duel_invite_over_stats = "Asks the harness to open the Stats panel (PrepAttr), then Invite.",
		duel_invite_over_pick = "PickTrack, then Invite: the two duel panels are never open together.",
		duel_countdown = "Invite, then Countdown { Track, ServerStart = now + DuelConfig.COUNTDOWN }.",
		duel_result_win = "PickTrack, then Result Win.",
		duel_result_lose = "PickTrack, then Result Lose.",
		duel_result_draw = "PickTrack, then Result Draw.",
		duel_toast_panel = "Result Win with ProbeField = 'Index': the harness opens Index while the toast shows.",
		duel_cancel_unknown = "Invite, then Cancelled with a Reason the UI does not know.",
	}
	for reason in UiSpec.Duel.CancelText do
		what["duel_cancel_" .. string.lower(reason)] = "Invite, then Cancelled { Reason = '" .. reason .. "' }."
	end
	local ids = {}
	for id in what do
		table.insert(ids, id)
	end
	table.sort(ids)
	-- Fixture run protocol as UiSpec.Progression.FixtureChecks: Setup, then UiTestScenario = Scenario, read the result
	-- on the client. No snapshot needed (the fixtures only fire Remotes.Duel at the test client). ui_duel judges the
	-- LATEST duel message the client received, from samples its recorder took by itself, so a slow trigger is fine;
	-- wait for the result (up to 12 s: the countdown and the 3 s toast are watched to their end).
	UiSpec.Duel.FixtureChecks = {}
	for _, id in ids do
		table.insert(UiSpec.ServerSetup, {
			Id = id,
			When = "then run ui_duel with UiTestScenario (UiSpec.Duel.FixtureChecks)",
			What = "Fires Remotes.Duel at the test client only (0.6 s between messages): " .. what[id],
		})
		table.insert(UiSpec.Duel.FixtureChecks, { Setup = id, Scenario = "ui_duel" })
	end
	-- Not a ui_duel fixture (ui_duel would wait for a toast): UiAuditUi ui_duel_pick_target_left_quiet runs it itself.
	table.insert(UiSpec.ServerSetup, {
		Id = "duel_pick_target_left",
		When = "requested by UiAuditUi ui_duel_pick_target_left_quiet",
		What = "Fires Remotes.Duel at the test client only (0.6 s apart): PickTrack, then Cancelled { Reason = 'TargetLeft' }.",
	})
	-- With the real Track buttons present (a script can not create them), the generic geometry rules again
	table.insert(UiSpec.Duel.FixtureChecks, { Setup = "duel_pick", Scenario = "ui_inventory" })
	table.insert(UiSpec.Duel.FixtureChecks, { Setup = "duel_pick", Scenario = "ui_layout" })
	table.insert(UiSpec.Duel.FixtureChecks, { Setup = "duel_pick", Scenario = "ui_hitboxes" })
end
local function duelClick(click)
	if not click.Key then
		click.Gui = click.Gui or "DuelUi"
	end
	click.Prepare = click.Prepare or { Showcase = false, RequireShown = true } -- the fixture opened it, never forced
	table.insert(UiSpec.Clicks, click)
end
duelClick({
	Id = "duel_pick_track",
	Path = "PickPanel/Tracks/Track2",
	NeedSetup = { "spy", "duel_pick" },
	Expect = { Panels = { ["DuelUi/PickPanel"] = false }, Remote = { Name = "Duel", Args = { "Pick", 2 } } },
})
-- U05 (design doc 4.49, owner 2026-11-30, approved as recommended): "Closing the track picker without a pick (X, Escape or
-- another panel) cancels the request at once". Was Remote = false; the close now sends the Duel "Cancel" action.
duelClick({
	Id = "duel_pick_close",
	Path = "PickPanel/Close",
	NeedSetup = { "spy", "duel_pick" },
	Expect = { Panels = { ["DuelUi/PickPanel"] = false }, Remote = { Name = "Duel", Args = { "Cancel" } } },
})
duelClick({
	Id = "duel_accept",
	Path = "InvitePanel/Accept",
	NeedSetup = { "spy", "duel_invite" },
	Expect = { Panels = { ["DuelUi/InvitePanel"] = false }, Remote = { Name = "Duel", Args = { "Respond", true } } },
})
duelClick({
	Id = "duel_decline",
	Path = "InvitePanel/Decline",
	NeedSetup = { "spy", "duel_invite" },
	Expect = { Panels = { ["DuelUi/InvitePanel"] = false }, Remote = { Name = "Duel", Args = { "Respond", false } } },
})
-- Mutually exclusive through the real buttons: a HUD panel button stays reachable over a duel panel and closes it
duelClick({
	Id = "open_index_while_duel_pick_open",
	Gui = "HudChrome",
	Path = "Grid/Index",
	Prepare = only("DuelUi/PickPanel"),
	NeedSetup = { "spy" },
	-- U05 (design doc 4.49): another panel closing the picker cancels the request too (was Remote = false)
	Expect = {
		Panels = { ["RacerIndex/Panel"] = true, ["DuelUi/PickPanel"] = false },
		Remote = { Name = "Duel", Args = { "Cancel" } },
	},
})
duelClick({
	Id = "open_settings_while_duel_invite_open",
	Gui = "HudChrome",
	Path = "TopRight/Settings",
	Prepare = only("DuelUi/InvitePanel"),
	NeedSetup = { "spy" },
	Expect = { Panels = { ["RacerSettings/Panel"] = true, ["DuelUi/InvitePanel"] = false }, Remote = false },
})
for _, panel in { "PickPanel", "InvitePanel" } do
	duelClick({
		Id = "escape_closes_duel_" .. string.lower((string.gsub(panel, "Panel", ""))),
		Key = "Escape",
		Manual = ESCAPE_MANUAL,
		Prepare = only("DuelUi/" .. panel),
		NeedSetup = { "spy" },
		-- U05 (design doc 4.49): Escape on the picker cancels the request (was Remote = false); the invite is unchanged
		Expect = {
			Panels = { ["DuelUi/" .. panel] = false },
			Remote = panel == "PickPanel" and { Name = "Duel", Args = { "Cancel" } } or false,
		},
	})
end
-- Owner-approved 2026-10-20 contracts. Existing limits and click contracts above stay intact.
-- Backpack (docs/HUD_LAYOUT_SPEC.md section 3, owner 2026-10-20) and character icons (docs/CAR_EXPANSION_SPEC.md "Car icons
-- and model detail"). Checked by ui_backpack_characters and ui_character_icons (UiContracts) and the backpack_*
-- clicks. Cars -> Characters, car models -> runner rigs (docs/WORLD_REDESIGN_SPEC.md section 1, ruling 2026-10-28).
-- ui_backpack_characters measures the live engine rects and tags its geometry checks with the live variant (_desktop, or
-- _phone at ViewportSize.Y <= PhoneMaxHeight): ui-tester runs it at a desktop size AND at phone landscape
-- (UiSpec.LegacyControls.ResizeProtocol sizes); both sets of check names must appear and pass.
local CatalogForTokens =
	require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("CharacterCatalog"))
local function decodeAttribute(player, name)
	local raw = player:GetAttribute(name)
	return type(raw) == "string" and game:GetService("HttpService"):JSONDecode(raw) or {}
end
UiSpec.Backpack = {
	Panel = "RacerBackpack/Panel",
	Tabs = "RacerBackpack/Panel/Tabs",
	-- Client/BackpackUi fitTabs: six tabs need a tighter rail gap than Market.TabFit.Gap, tightest at phone heights (Market.PhoneMaxHeight).
	TabFit = { Gap = 6, PhoneGap = 2 },
	Items = "RacerBackpack/Panel/Items",
	Empty = "RacerBackpack/Panel/Empty",
	Slots = "RacerBackpack/Panel/Slots", -- slot buttons Slot1..3 (Client/SlotPicker; u4): Trails / Auras only since 2026-11-12
	TabOrder = { "Misc", "Trails", "Auras", "Characters", "Sidekicks", "Relics" }, -- left to right on one row; button <Name>Tab, label text <Name>
	-- Path tokens of the click machinery: a tile's name known only at the click. Each returns it, or nil while it has not arrived.
	EntryTokens = {
		["{relic_first}"] = function(player)
			local bag = decodeAttribute(player, "RelicBag")
			return bag[1] and bag[1].Entry
		end,
		["{relic_worn}"] = function(player)
			local _, entry = next(decodeAttribute(player, "RelicGear"))
			return entry
		end,
		["{sidekick_first}"] = function(player)
			local bag = decodeAttribute(player, "SidekickBag")
			return bag[1] and bag[1].Entry
		end,
		["{owned_first}"] = function(player)
			local data = player:FindFirstChild("GachaData")
			for _, spec in CatalogForTokens.All() do
				if data and data:FindFirstChild(spec.Id) then
					return spec.Id -- ItemMenu's picker: catalog order
				end
			end
			return nil
		end,
	},
	CharactersTab = "RacerBackpack/Panel/Tabs/CharactersTab",
	-- Least rare first (the spec's list, not read from GachaConfig), then catalog Order.
	RarityOrder = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Secret", "Eternal" },
	PhoneMaxHeight = 500,
	MaxDecimals = 6, -- digits after the point in a tile's cruise "<n> studs/s" (no float noise)
	ModelWait = 5, -- s for a tile's ViewportFrame to receive its runner rig
	-- Tile border (the tile's UIStroke): green on Team members (SlotPicker.Equipped), never green on the others; the
	-- picked tile's border is white instead (c1 / u4).
	Green = function(c)
		return c.G > c.R + 0.25 and c.G > c.B + 0.25
	end,
	-- A character card (Client/RosterCard, Backpack and Team roster alike; owner 2026-11-12, 4.40): a shown Badge with
	-- text stays clear of the card's category dot (RacerComponents.CardFace TextLabel "Category"), both inside the card.
	-- rect(gui) -> { x, y, w, h } on screen. Returns a problem line, or nil.
	BadgeDotProblem = function(card, rect, visible)
		local badge, dot = card:FindFirstChild("Badge"), card:FindFirstChild("Category")
		if not (badge and badge:IsA("TextLabel") and visible(badge) and badge.Text ~= "") then
			return nil
		end
		if not (dot and dot:IsA("GuiObject") and visible(dot)) then
			return card.Name .. ": Badge shown, no shown category dot Category"
		end
		local c, b, d = rect(card), rect(badge), rect(dot)
		local function show(r)
			return ("(%.0f,%.0f %.0fx%.0f)"):format(r.x, r.y, r.w, r.h)
		end
		local function inside(r)
			return r.x >= c.x - 1 and r.y >= c.y - 1 and r.x + r.w <= c.x + c.w + 1 and r.y + r.h <= c.y + c.h + 1
		end
		if b.x < d.x + d.w and d.x < b.x + b.w and b.y < d.y + d.h and d.y < b.y + b.h then
			return ("%s: Badge%s x Category%s"):format(card.Name, show(b), show(d))
		elseif not (inside(b) and inside(d)) then
			return ("%s: Badge%s or Category%s outside the card%s"):format(card.Name, show(b), show(d), show(c))
		end
		return nil
	end,
	IndexGallery = "RacerIndex/Panel/Face/GridHost/Gallery",
}

-- Team Setup page (design doc 4.45, owner 2026-11-17; docs/TEAM_AND_STAMINA_SPEC.md "Team Setup page",
-- docs/team_setup_contract.md). Replaces layout A of 4.40. UiTeam holds the contract. Three altars Altar1..3 in Altars,
-- the Footer, the roster Tray, Quick Setup and Deploy; edits are a local draft, Deploy sends one SetTeam. The rules of
-- choosing a team are TEAM_AND_STAMINA_SPEC "Team".
local TEAM_ROOT = "RacerTeam/Panel"
UiSpec.Team = {
	Button = "RacerSecondColumn/TeamButton",
	Panel = TEAM_ROOT,
	Title = TEAM_ROOT .. "/Header/Title",
	TitleText = "TEAM SETUP", -- compared upper-cased
	Close = TEAM_ROOT .. "/Header/Close",
	BonusButton = TEAM_ROOT .. "/Header/BonusButton",
	BonusPopover = TEAM_ROOT .. "/BonusPopover", -- Name, Effect, Total; hidden until BonusButton is pressed
	Dots = TEAM_ROOT .. "/Dots", -- Dot1..3: BackgroundTransparency < 0.5 when that draft slot is filled
	Altars = TEAM_ROOT .. "/Altars", -- Altar1..3 TextButtons, left to right
	Ledger = TEAM_ROOT .. "/LedgerRows", -- Row1..3: Seal, Portrait, Name, Rarity, Cruise (owner 2026-11-19, 4.45 T2)
	Footer = TEAM_ROOT .. "/Footer", -- TeamName, Status, Count, Progress/Fill
	Tray = TEAM_ROOT .. "/Tray",
	Tabs = TEAM_ROOT .. "/Tray/Tabs", -- Characters, Sidekicks (attribute Active on the shown tab)
	Roster = TEAM_ROOT .. "/Tray/Roster",
	Sort = TEAM_ROOT .. "/Tray/Sort",
	Search = TEAM_ROOT .. "/Tray/Search",
	QuickSetup = TEAM_ROOT .. "/QuickSetup",
	Deploy = TEAM_ROOT .. "/Deploy", -- attribute Enabled false while draft == saved Team or the draft is empty
	ConfirmClose = TEAM_ROOT .. "/ConfirmClose", -- Deploy, Discard; shown on a dirty close
	Tooltip = "UiTooltip/Tip", -- Title, Rarity, Body
	Transition = "UiTransition", -- ScreenGui with Paper; attribute Playing while it runs
	InputLockAttr = "PageInputLocked", -- LocalPlayer attribute while Team or Sidekicks is open
	Summon = "HudChrome/ShopColumn/Summon",
	SummonKey = "G", -- proposed (design doc 4.45)
	SummonPanel = "RacerSidekicks/Canvas",
	Gone = { "BestTeam" }, -- no descendant of Panel has this name (Quick Setup replaced it, 4.45)
	GoneDirect = { "Slots", "Bonus" }, -- layout A's parts: no child of Panel has these names any more
	SlotLabels = { "SLOT 1", "SLOT 2", "SLOT 3" }, -- owner 2026-11-17 (4.45); both worlds (4.47)
	FullScreenTol = 2, -- px: Panel AbsoluteSize against its ScreenGui's
	TeamName = "Team 1",
	Ready = "Ready",
	Unsaved = "Unsaved changes",
	CountText = "%d / " .. TEAM_SIZE, -- owner 2026-11-19 (4.45 T2)
	PlusText = "+",
	AddText = "Add Character",
	RemoveText = "Remove",
	PanelSwitchName = "Team",
	Key = "T", -- proposed (owner 2026-11-12)
	Label = "Team",
	NoBonus = "No team bonus",
	-- Notices, word for word (server GachaService.SetTeam); shown in Footer/Status on a refused Deploy
	RunNotice = "Stop running to change your Team",
	FixtureAttr = "UiTestTeamIds", -- ServerSetup team_states: "A,B,C", the Team is A,B
	Hold = 0.6, -- s a draft-only or refused change must leave the saved Team as it was
	DeployClose = 1.2, -- s: a successful Deploy plays the altar activation and closes (about 1 s)
	-- Plaza prompts (Shared/SpawnArea; Client/PlazaPrompts maps them to PanelSwitch)
	Prompts = { OpenTeam = "Team", OpenSidekicks = "Summon" },
}
-- Path tokens of the team_* clicks: the team_states fixture's three ids (A, B on the Team, C off it).
for i, token in { "{team_a}", "{team_b}", "{team_c}" } do
	UiSpec.Backpack.EntryTokens[token] = function(player)
		local ids = player:GetAttribute(UiSpec.Team.FixtureAttr)
		return type(ids) == "string" and string.split(ids, ",")[i] or nil
	end
end
for _, item in
	{
		{
			Id = "team_states",
			What = "index_states, then on foot with Team = A,B of three owned rollable ids A,B,C off the Dojo squad; "
				.. "player attribute UiTestTeamIds = 'A,B,C'. team_states_clear (or restore:team_states) puts the Team back.",
		},
		{ Id = "team_states_clear", What = "The Team as it stood before team_states; UiTestTeamIds cleared." },
	}
do
	item.When = "ui_team and the team_* clicks"
	table.insert(UiSpec.ServerSetup, item)
end
local TEAM_PANEL = UiSpec.Team.Panel
table.insert(UiSpec.Clicks, {
	Id = "open_team",
	Gui = "RacerSecondColumn",
	Path = "TeamButton",
	Prepare = { Closed = CLOSED, Showcase = false },
	NeedSetup = { "spy" },
	Expect = { Panels = { [TEAM_PANEL] = true }, Remote = false, After = { "team_dim_on" } },
})
-- Owner 2026-11-20 (4.40, 4.45): Team Setup is full screen and covers the Team button, so the button does not close it; the
-- page's own Close does. Before the press the harness notes what is frontmost over the Team button (UiSpec.Team.CoverWatch).
UiSpec.Team.CoverWatch = {}
table.insert(UiSpec.Clicks, {
	Id = "team_button_closes",
	Gui = "RacerTeam",
	Path = "Panel/Header/Close",
	Prepare = (function()
		local prepare = only(TEAM_PANEL)
		prepare.Before = function()
			local watch = UiSpec.Team.CoverWatch
			table.clear(watch)
			local gui = game:GetService("Players").LocalPlayer.PlayerGui
			local button = gui.RacerSecondColumn.TeamButton
			local c = button.AbsolutePosition + button.AbsoluteSize / 2
			local front = nil -- the frontmost object that takes a click there, in a shown ScreenGui (as the harness's topAt)
			for _, o in gui:GetGuiObjectsAtPosition(c.X, c.Y) do
				local screen = o:FindFirstAncestorWhichIsA("ScreenGui")
				local takes = o:IsA("GuiButton") or o:IsA("TextBox") or o.Active
				if not front and takes and screen and screen.Enabled then
					front = o
				end
			end
			watch.Front = front and front:GetFullName() or "nothing"
			watch.Covered = front ~= nil and front:IsDescendantOf(gui.RacerTeam)
			return nil
		end
		return prepare
	end)(),
	NeedSetup = { "spy" },
	Expect = { Panels = { [TEAM_PANEL] = false }, Remote = false, After = { "team_page_covers_button" } },
})
table.insert(UiSpec.Clicks, {
	Id = "close_team",
	Gui = "RacerTeam",
	Path = "Panel/Header/Close",
	Prepare = only(TEAM_PANEL),
	NeedSetup = { "spy" },
	Expect = { Panels = { [TEAM_PANEL] = false }, Remote = false },
})
table.insert(UiSpec.Clicks, {
	Id = "team_key_t",
	Key = UiSpec.Team.Key,
	Prepare = { Closed = CLOSED, Showcase = false },
	NeedSetup = { "spy" },
	Expect = { Panels = { [TEAM_PANEL] = true }, Remote = false },
})
-- The editor flow (TEAM_AND_STAMINA_SPEC "Team Setup page"): tap an altar, then a card; the draft never sends. Deploy
-- invokes the real SetTeam and, on success, closes the page (about 1 s, inside ClickSettle). Every chain starts from
-- team_states (saved Team A,B). A step marked CLOSES expects the panel closed after it.
local PICK = { ScrollIntoView = true }
local CLOSES = {}
local function teamChain(need, steps)
	UiSpec.AddMenuChain(need, TEAM_PANEL, steps)
	for _, click in UiSpec.Clicks do
		if CLOSES[click.Id] then
			click.Expect.Panels[TEAM_PANEL] = false
		end
	end
end
local TEAM_NEED = { "spy", "team_states" }
CLOSES.team_deploy_abc = true
teamChain(TEAM_NEED, {
	{ "team_select_altar3", "RacerTeam", "Panel/Altars/Altar3", "team_altar3_selected" },
	{ "team_put_c", "RacerTeam", "Panel/Tray/Roster/{team_c}", "team_draft_abc", PICK }, -- draft only: Team still A,B
	{ "team_deploy_abc", "RacerTeam", "Panel/Deploy", "team_is_abc" },
})
-- Swap, then Remove, then Deploy: A on altar 2 swaps with B (draft B,A); Remove on altar 2 leaves B.
CLOSES.team_deploy_b = true
teamChain(TEAM_NEED, {
	{ "team_swap_select_altar2", "RacerTeam", "Panel/Altars/Altar2" },
	{ "team_swap_a", "RacerTeam", "Panel/Tray/Roster/{team_a}", "team_draft_ba", PICK },
	{ "team_remove_select_altar2", "RacerTeam", "Panel/Altars/Altar2", "team_remove_shown" },
	{ "team_remove_a", "RacerTeam", "Panel/Altars/Altar2/Remove", "team_draft_b" },
	{ "team_deploy_b", "RacerTeam", "Panel/Deploy", "team_is_b" },
})
-- Never fewer than 1 member: an empty draft turns Deploy off and a press saves nothing. The draft is still dirty, so
-- the chain ends through the 4.45 close question (Close, then Discard): a teardown close would leave ConfirmClose up.
CLOSES.team_empty_discard = true
teamChain(TEAM_NEED, {
	{ "team_empty_select_altar2", "RacerTeam", "Panel/Altars/Altar2" },
	{ "team_empty_remove_b", "RacerTeam", "Panel/Altars/Altar2/Remove" },
	{ "team_empty_select_altar1", "RacerTeam", "Panel/Altars/Altar1" },
	{ "team_empty_remove_a", "RacerTeam", "Panel/Altars/Altar1/Remove", "team_draft_empty" },
	{ "team_empty_deploy", "RacerTeam", "Panel/Deploy", "team_empty_kept" },
	{ "team_empty_close", "RacerTeam", "Panel/Header/Close", "team_confirm_shown" },
	{ "team_empty_discard", "RacerTeam", "Panel/ConfirmClose/Discard", "team_discarded" },
})
-- During a run SetTeam refuses: the page stays open, the draft is kept and Footer/Status shows the server's notice.
-- The kept draft is dirty: Close then Discard end the chain (as team_empty).
CLOSES.team_run_discard = true
teamChain({ "spy", "team_states", "auto_racing" }, {
	{ "team_run_select_altar3", "RacerTeam", "Panel/Altars/Altar3" },
	{ "team_run_put_c", "RacerTeam", "Panel/Tray/Roster/{team_c}", nil, PICK },
	{ "team_run_deploy", "RacerTeam", "Panel/Deploy", "team_locked_in_run" },
	{ "team_run_close", "RacerTeam", "Panel/Header/Close", "team_confirm_shown" },
	{ "team_run_discard", "RacerTeam", "Panel/ConfirmClose/Discard", "team_discarded" },
})
-- Quick Setup: with the draft at A only, TeamQuickPick fills slots 2 and 3 (draft only); Deploy saves exactly that draft.
CLOSES.team_quick_deploy = true
teamChain(TEAM_NEED, {
	{ "team_quick_select_altar2", "RacerTeam", "Panel/Altars/Altar2" },
	{ "team_quick_remove_b", "RacerTeam", "Panel/Altars/Altar2/Remove", "team_draft_a" },
	{ "team_quick_setup", "RacerTeam", "Panel/QuickSetup", "team_quick_filled" },
	{ "team_quick_deploy", "RacerTeam", "Panel/Deploy", "team_is_quick" },
})
-- Dirty close: Close asks Deploy or Discard and the page stays open; Discard closes and keeps the saved Team.
CLOSES.team_dirty_discard = true
teamChain(TEAM_NEED, {
	{ "team_dirty_select_altar3", "RacerTeam", "Panel/Altars/Altar3" },
	{ "team_dirty_put_c", "RacerTeam", "Panel/Tray/Roster/{team_c}", nil, PICK },
	{ "team_dirty_close", "RacerTeam", "Panel/Header/Close", "team_confirm_shown" },
	{ "team_dirty_discard", "RacerTeam", "Panel/ConfirmClose/Discard", "team_discarded" },
})
-- ... and its Deploy deploys, then closes.
CLOSES.team_confirm_deploy = true
teamChain(TEAM_NEED, {
	{ "team_confirm_select_altar3", "RacerTeam", "Panel/Altars/Altar3" },
	{ "team_confirm_put_c", "RacerTeam", "Panel/Tray/Roster/{team_c}", nil, PICK },
	{ "team_confirm_close", "RacerTeam", "Panel/Header/Close", "team_confirm_shown" },
	{ "team_confirm_deploy", "RacerTeam", "Panel/ConfirmClose/Deploy", "team_is_abc" },
})
-- 112999f: Back (PanelSwitch.Back, the path gamepad B and Escape take) on the question closes it, the page and draft stay;
-- a second Close asks again and Discard closes.
CLOSES.team_back_discard = true
teamChain(TEAM_NEED, {
	{ "team_back_select_altar3", "RacerTeam", "Panel/Altars/Altar3" },
	{ "team_back_put_c", "RacerTeam", "Panel/Tray/Roster/{team_c}", nil, PICK },
	{ "team_back_close", "RacerTeam", "Panel/Header/Close", "team_confirm_back" },
	{ "team_back_close_again", "RacerTeam", "Panel/Header/Close", "team_confirm_shown" },
	{ "team_back_discard", "RacerTeam", "Panel/ConfirmClose/Discard", "team_discarded" },
})
-- 112999f: the Sidekicks page asked for over a dirty draft opens once Discard answers the question.
CLOSES.team_sidekicks_discard = true
teamChain(TEAM_NEED, {
	{ "team_sidekicks_select_altar3", "RacerTeam", "Panel/Altars/Altar3" },
	{ "team_sidekicks_put_c", "RacerTeam", "Panel/Tray/Roster/{team_c}", "team_ask_sidekicks", PICK },
	{ "team_sidekicks_discard", "RacerTeam", "Panel/ConfirmClose/Discard", "team_discard_opens_sidekicks" },
})
for _, click in UiSpec.Clicks do
	if click.Id == "team_sidekicks_discard" then
		click.Expect.Panels[UiSpec.Team.SummonPanel] = true
	end
end
-- The Team Bonus popover and the tray tabs (no remote, the saved Team untouched).
teamChain(TEAM_NEED, {
	-- The ledger's paper inks in after the scroll unrolls (4.45 "Hanging-scroll look": ink-in from 0.5 s), so the View
	-- link draws nothing just after the page opens: wait for it before the first press.
	{ "team_bonus_open", "RacerTeam", "Panel/Header/BonusButton", "team_bonus_shown", { WaitSeconds = 1.5 } },
	{ "team_bonus_close", "RacerTeam", "Panel/Header/BonusButton", "team_bonus_hidden" },
	-- 4.45 T2: a ledger row tap picks its slot like the altar (draft untouched, so the chain stays clean)
	{ "team_ledger_row3", "RacerTeam", "Panel/LedgerRows/Row3", "team_altar3_selected" },
	{ "team_tab_sidekicks", "RacerTeam", "Panel/Tray/Tabs/Sidekicks", "team_tab_sidekicks_active" },
	{ "team_tab_characters", "RacerTeam", "Panel/Tray/Tabs/Characters", "team_tab_characters_active" },
})

-- Entry points (design doc 4.45): the Summon button (and G) opens the summon page; the team minibar opens Team Setup.
table.insert(UiSpec.Clicks, {
	Id = "open_summon",
	Gui = "HudChrome",
	Path = "ShopColumn/Summon",
	Prepare = { Closed = CLOSED, Showcase = false },
	NeedSetup = { "spy" },
	Expect = { Panels = { [UiSpec.Team.SummonPanel] = true }, Remote = false },
})
table.insert(UiSpec.Clicks, {
	Id = "summon_key_g",
	Key = UiSpec.Team.SummonKey,
	Prepare = { Closed = CLOSED, Showcase = false },
	NeedSetup = { "spy" },
	Expect = { Panels = { [UiSpec.Team.SummonPanel] = true }, Remote = false },
})
table.insert(UiSpec.Clicks, {
	Id = "open_team_minibar",
	Gui = "RacerHud",
	Path = "**/OpenTeam",
	Prepare = { Closed = CLOSED, Showcase = false },
	NeedSetup = { "spy" },
	Expect = { Panels = { [TEAM_PANEL] = true }, Remote = false, After = { "team_dim_on" } },
})

-- docs/CHARACTER_GACHA_SPEC.md "Launch cast" + "Bleech series" + "Villains": 44 rollable characters (the starter is not in the Index)
UiSpec.CharacterCast = {
	Count = 44,
	Rarities = { Common = 1, Uncommon = 7, Rare = 7, Epic = 9, Legendary = 9, Mythic = 9, Secret = 2 },
	-- spec "Event-only characters": also in the Index with their odds; not part of Count / Rarities
	Events = { ds_water = "rain", jk_night = "night", sea_gold = "gold" },
	CatchAll = "sea_navigator", -- the one Chance = 1 (owner 2026-11-03: every rollable character has a number)
}
-- Each world's Index cast (L20c): Catalog.All() is the place's world only, so ui_catalog_manifest compares with that
-- world's row. World 2: docs/CHARACTER_GACHA_SPEC.md "World 2 cast", docs/WORLD2_SPEC.md "Cast in game" (43 characters,
-- no event-only ones; Server/ServerTest/World2CastTests CAST).
UiSpec.CharacterCastByWorld = {
	[1] = UiSpec.CharacterCast,
	[2] = {
		Count = 43,
		Rarities = { Common = 1, Uncommon = 5, Rare = 6, Epic = 8, Legendary = 9, Mythic = 10, Eternal = 4 },
		Events = {},
		CatchAll = "punch_rider",
	},
}

-- Sidekick summon screen (Client/SidekickUi, assets/studio/RacerSidekicks.rbxm; design doc 4.36, docs/SIDEKICK_SPEC.md "Summon
-- presentation", owner 2026-11-12): the full-screen galaxy Canvas. Opened at the plaza altar, and by Reopen in tutorial step 1.
UiSpec.Guis.RacerSidekicks = {
	Source = "Client/SidekickUi",
	Panels = { "Canvas" },
	Buttons = {
		{ Path = "Canvas/Close", Does = "close_panel", Panel = "RacerSidekicks/Canvas" },
		{ Path = "Canvas/Chances", Does = "local" }, -- "Details" (owner 2026-11-19): the odds dialog (section 6)
		{ Path = "Canvas/Banner1", Does = "local" }, -- the featured banner opens Details too
		{ Path = "Canvas/Info", Does = "local" },
		{ Path = "Canvas/More", Does = "local" },
		{ Path = "Canvas/AutoSell", Does = "local" },
		-- The reference-sheet panels (91113d3, Client/SummonPanels; the old Canvas/Modal no longer opens): each panel's red X.
		{ Path = "Canvas/SummonPanels/*/Header/Close", Does = "local" },
		-- Rows and footer buttons of the panels (Keep / Sell, Save, More's rows, gem packs): Auto-Sell reaches the server
		-- in ui_sidekicks, the packs are judged there.
		{
			Path = "Canvas/SummonPanels/*/*/*",
			Does = "remote",
			Remote = "SidekickAutoSell|GemPackBuy",
			Count = "dynamic",
			ClickCoverage = "ui_sidekicks",
		},
		-- A real press prompts a Robux purchase; ui_sidekicks judges which pack each card sells.
		{ Path = "Canvas/Offer1/Buy", Does = "remote", Remote = "GemPackBuy", ClickCoverage = "ui_sidekicks" },
		{ Path = "Canvas/Offer2/Buy", Does = "remote", Remote = "GemPackBuy", ClickCoverage = "ui_sidekicks" },
		-- Auto keeps summoning while Gems last, so no click run presses it; ui_sidekicks sees it on the screen.
		{ Path = "Canvas/Auto", Does = "remote", Remote = "SidekickSummon", ClickCoverage = "ui_sidekicks" },
		-- Hidden by Client/SidekickUi: extra banners are left out on purpose (SIDEKICK_SPEC "Summon page").
		{ Path = "Canvas/Banner2", Does = "local", ClickCoverage = "ui_sidekicks" },
		{ Path = "Canvas/Banner3", Does = "local", ClickCoverage = "ui_sidekicks" },
		{ Path = "Canvas/Banner4", Does = "local", ClickCoverage = "ui_sidekicks" },
		{ Path = "Canvas/Once", Does = "remote", Remote = "SidekickSummon", Arg = "count" },
		{ Path = "Canvas/Many", Does = "remote", Remote = "SidekickSummon", Arg = "count" },
		-- Shown only while the free summon is unused (design doc 4.36)
		{ Path = "Canvas/AutoFuse", Does = "remote", Remote = "SidekickFreeSummon", Count = "dynamic" },
		-- The rbxm's own open button: always hidden (the galaxy look stays on the summon page, design doc 4.36)
		{
			Path = "Reopen",
			Does = "open_panel",
			Panel = "RacerSidekicks/Canvas",
			ClickCoverage = "ui_sidekick_tutorial",
		},
	},
}
-- Sidekick tutorial (Client/SidekickTutorial; design doc 4.36, 4.21). UiSidekickTutorial holds the contract and judges its fit:
-- it is an overlay, enabled only while showing. GoButton shows in step 1 only (SIDEKICK_SPEC "Tutorial on the galaxy screen").
UiSpec.Guis.SidekickTutorial = {
	Source = "Client/SidekickTutorial",
	Overlay = true,
	Buttons = {
		{ Path = "Layer/Card/GoButton", Does = "open_panel", Panel = "RacerSidekicks/Canvas", Count = "dynamic" },
	},
}
table.insert(UiSpec.ClientScripts, "SidekickTutorial")
UiSpec.Guis.CheckpointUi = {
	Source = "Client/CheckpointUi",
	Panels = { "Panel" },
	Buttons = {
		{ Path = "Panel/Header/Close", Does = "close_panel", Panel = "CheckpointUi/Panel", Text = "X" },
		-- Design doc 4.15 (owner 2026-11-04): an open, non-current card calls SetCheckpoint(its track); a locked or the
		-- current card fires nothing
		{
			Path = "Panel/Cards/*",
			Does = "remote",
			Remote = "SetCheckpoint",
			Arg = "card_track",
			DisabledWhen = "locked_or_current",
			Count = "tracks",
		},
	},
}
UiSpec.Checkpoints = {
	Panel = "CheckpointUi/Panel",
	Cards = "CheckpointUi/Panel/Cards",
	LockTransparency = 0.4,
	Prompt = "OpenCheckpoints",
	PanelTheme = "Checkpoints", -- PanelFrame.Attach theme (owner 2026-10-20)
	-- Card labels (design doc 4.15, owner 2026-11-04)
	SpeedPrefix = "RECOMMENDED SPEED ", -- .. HudFormat.SpeedText(NpcConfig.RecommendedSpeed(n))
	EnemyPrefix = "ENEMY ", -- .. NpcConfig.For(n).Label
	ChipText = "YOUR CHECKPOINT",
	CardMinWidthShare = 0.8, -- "long horizontal cards": this test's reading of most of the list's width
}
table.insert(CLOSED, UiSpec.Checkpoints.Panel)
for _, fixture in
	{
		{ Id = "checkpoint_locked", What = "Unsaved Checkpoint=1, BestTrack=0; Track 2 locked. Pause racing/rolls." },
		{ Id = "checkpoint_open", What = "Unsaved Checkpoint=1, BestTrack=2; Track 2 selectable. Pause racing/rolls." },
	}
do
	fixture.When = "After snapshot; restore all attributes afterwards. Owned by server fixture writer."
	table.insert(UiSpec.ServerSetup, fixture)
end
-- Checkpoint clicks (design doc 4.15): an open card picks its track; the current and a locked card pick nothing.
for _, case in
	{
		-- Current card
		{
			Id = "checkpoint_selected_no_remote",
			Path = "Panel/Cards/Track_1",
			Best = 0,
			Setup = "checkpoint_locked",
		},
		-- Locked card: clickable, picks nothing
		{
			Id = "checkpoint_locked_no_remote",
			Path = "Panel/Cards/Track_2",
			Best = 0,
			Setup = "checkpoint_locked",
		},
		-- Open card
		{
			Id = "checkpoint_select_track",
			Path = "Panel/Cards/Track_2",
			Best = 2,
			Setup = "checkpoint_open",
			Remote = { Name = "SetCheckpoint", Args = { 2 } },
		},
	}
do
	local prepare = {
		Open = { UiSpec.Checkpoints.Panel },
		Showcase = false,
		AttrIs = { Checkpoint = 1, BestTrack = case.Best },
		Intercept = "SetCheckpoint", -- refuse the click unless the server logging proxy is installed
		ScrollIntoView = true,
	}
	table.insert(UiSpec.Clicks, {
		Id = case.Id,
		Gui = "CheckpointUi",
		Path = case.Path,
		Prepare = prepare,
		NeedSetup = { case.Setup, "spy", "progression_spy" },
		Expect = {
			Panels = { [UiSpec.Checkpoints.Panel] = true },
			Remote = case.Remote or false,
			After = { "checkpoint_not_optimistic" },
		},
	})
end
table.insert(UiSpec.Clicks, {
	Id = "checkpoint_close",
	Gui = "CheckpointUi",
	Path = "Panel/Header/Close",
	Prepare = only(UiSpec.Checkpoints.Panel),
	NeedSetup = { "spy" },
	Expect = { Panels = { [UiSpec.Checkpoints.Panel] = false }, Remote = false },
})
table.insert(UiSpec.Clicks, {
	Id = "checkpoint_switch_to_index",
	Gui = "HudChrome",
	Path = "Grid/Index",
	Prepare = only(UiSpec.Checkpoints.Panel),
	NeedSetup = { "spy" },
	Expect = { Panels = { [UiSpec.Checkpoints.Panel] = false, ["RacerIndex/Panel"] = true }, Remote = false },
})
table.insert(UiSpec.Clicks, {
	Id = "checkpoint_escape",
	Key = "Escape",
	Manual = ESCAPE_MANUAL,
	Prepare = only(UiSpec.Checkpoints.Panel),
	NeedSetup = { "spy" },
	Expect = { Panels = { [UiSpec.Checkpoints.Panel] = false }, Remote = false },
})

-- Header/Icon/Title and a single Close. Daily/Quests and Shop keep their public Close path.
-- Daily/Quests share the same modal, so both actions must be inspected, not just whichever opened last.
UiSpec.SharedFrames = {
	{
		Action = "Daily",
		Panel = "DailyBoosts/ModalBackdrop/Modal",
		Close = "Close",
		Title = "DAILY REWARDS",
		Colour = "red",
	},
	{
		Action = "Quests",
		Panel = "DailyBoosts/ModalBackdrop/Modal",
		Close = "Close",
		Title = "QUESTS",
		Colour = "blue",
	},
	{ Action = "Shop", Panel = "ShopUi/Backdrop/Panel", Close = "Close", Title = "Shop", Colour = "purple" },
	{
		Action = "Market",
		Panel = "MarketUi/Backdrop/Panel",
		Close = "Header/Close",
		Title = "Market",
		Colour = "orange",
	},
}

-- Potion cards and Bundle use separate gift product IDs. Account-bound/server-wide cards still explain why
-- gifting is disabled. The scenario counts one Gift per card, independently of the wildcard inventory.
table.insert(UiSpec.Guis.ShopUi.Buttons, {
	Path = "Backdrop/Panel/Items/**/Gift",
	Does = "local",
	Effect = "gift_recipient_picker_or_disabled_reason",
	Count = "dynamic",
})
UiSpec.Gifts = {
	Button = "Gift",
	Reasons = { Account = "account", Server = "server", Unavailable = "unavailable" },
	-- Owner 2026-12-08 (GAMEPASS_SHOP_SPEC section 2): a no-gift section's heading or note says this instead of a pill
	NoGifting = "no gifting",
}
table.insert(UiSpec.Clicks, {
	Id = "gift_account_bound_disabled",
	Gui = "ShopUi",
	Path = "Backdrop/Panel/Items/Gamepasses/**/vip/Gift",
	Prepare = {
		Open = { "ShopUi/Backdrop" },
		Showcase = false,
		TargetActive = false,
		ScrollIntoView = true,
		Intercept = "PrepareGift",
	},
	NeedSetup = { "spy", "progression_spy" },
	Expect = { Remote = false, After = { "shop_no_purchase_prompt" } },
})

-- Index header (reconcile 2026-10-27, Isaac's INVENTORY tabs, ccea607). docs/HUD_LAYOUT_SPEC.md sections 1 and 3:
-- Index opens its existing panel and stays the discovery gallery of every character; consumables live in the Backpack's
-- Misc tab (the old Bag is gone). The generated header keeps one visible tab, CharactersTab, which shows the character gallery
-- and asks the server nothing; the CONSUMABLES tab and its host stay hidden (ui_index index_no_consumables_view).
UiSpec.IndexTabs = {
	CharactersTab = "RacerIndex/Panel/Face/Header/Face/CharactersTab",
	ConsumablesTab = "RacerIndex/Panel/Face/Header/Face/ConsumablesTab",
	GridHost = "RacerIndex/Panel/Face/GridHost",
	ConsumablesHost = "RacerIndex/Panel/Face/ConsumablesHost",
}
-- Sidekicks page in the Index (owner 2026-11-05, design doc 4.36). A copy of the Enemies tab's shape; before
-- index_cars_tab so the Index ends on Characters.
table.insert(UiSpec.Guis.RacerIndex.Buttons, {
	Path = "Panel/Face/Header/Face/SidekicksTab/Face",
	Does = "local",
	Effect = "index_sidekicks_shown",
})
table.insert(UiSpec.Clicks, {
	Id = "index_sidekicks_tab",
	Gui = "RacerIndex",
	Path = "Panel/Face/Header/Face/SidekicksTab/Face",
	Prepare = only("RacerIndex/Panel"),
	NeedSetup = { "spy" },
	Expect = { Panels = { ["RacerIndex/Panel"] = true }, Remote = false },
})
-- Relics page in the Index (owner 2026-11-05, design doc 4.38), the same shape. An owned tile on either page opens Client/ItemMenu.
table.insert(UiSpec.Guis.RacerIndex.Buttons, {
	Path = "Panel/Face/Header/Face/RelicsTab/Face",
	Does = "local",
	Effect = "index_relics_shown",
})
table.insert(UiSpec.Guis.RacerIndex.Buttons, {
	Path = "Panel/Face/GridHost/RelicsPage/*",
	Does = "local",
	Count = "dynamic",
})
table.insert(UiSpec.Guis.RacerIndex.Buttons, {
	Path = "Panel/Face/GridHost/SidekicksPage/*",
	Does = "local",
	Count = "dynamic",
	ClickCoverage = "ui_sidekicks",
})
UiSpec.AddMenuChain({ "spy", "relic_states" }, "RacerIndex/Panel", {
	{ "index_relics_tab", "RacerIndex", "Panel/Face/Header/Face/RelicsTab/Face", "index_relics_page" },
	{
		"index_relics_tile",
		"RacerIndex",
		"Panel/Face/GridHost/RelicsPage/"
			.. require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("RelicConfig")).Bosses.big_raga[1].Id,
		"item_menu_shown",
	},
	-- ItemMenu's Scrim is a 0.55-transparent dimmer with no text (a3c19af), which Click.shownNow never counts as drawn:
	-- index_relics_tile's item_menu_shown proves the menu is up, and the press must still land on the Scrim topmost.
	{ "index_relics_scrim", MENU, "Scrim", "item_menu_closed", { RequireShown = false }, "corner" },
})
table.insert(UiSpec.Guis.RacerIndex.Buttons, {
	Path = "Panel/Face/Header/Face/CharactersTab/Face",
	Does = "local",
	Effect = "index_gallery_shown",
})
table.insert(UiSpec.Clicks, {
	Id = "index_cars_tab",
	Gui = "RacerIndex",
	Path = "Panel/Face/Header/Face/CharactersTab/Face",
	Prepare = only("RacerIndex/Panel"),
	NeedSetup = { "spy" },
	Expect = { Panels = { ["RacerIndex/Panel"] = true }, Remote = false, After = { "index_gallery_shown" } },
})

-- Motion, safe area and gamepad (docs/HUD_LAYOUT_SPEC.md section 7, owner 2026-10-26; design doc "Owner decision,
-- 2026-10-26 (accessibility and devices)"). Scenarios: ui_reduced_motion, ui_safe_insets, ui_panel_focus (in
-- UiScenarios.Names) and the manual ui_safe_insets_notch / ui_gamepad_focus (UiSpec.ManualScenarios).
UiSpec.Accessibility = {
	MotionModule = "UiMotion", -- ModuleScript in StarterPlayerScripts.Client; Reduced() is the one check
	ReduceAttr = "ReduceEffects", -- the in-game REDUCED EFFECTS toggle (LocalPlayer attribute, set by the client)
	ProbeSeconds = 2, -- the probe tween's length when motion is NOT reduced
	RollWait = 20, -- s to wait for the next auto roll while motion is reduced (ROLL_INTERVAL 3 s + one animation)
	-- Full-screen ScreenGuis that may bleed under a notch (section 7 "Exempt"); every other player ScreenGui uses
	-- ScreenInsets = DeviceSafeInsets
	FullBleed = { PanelDim = true, LoserScreen = true, RollShowcase = true, NpcIndicator = true, RelayFlash = true }, -- NpcIndicator: placed in viewport pixels; RelayFlash: the relay hand-off veil (Client/RelayRun)
	ProbeGui = "UiTestInsetProbe", -- a ScreenGui the test adds to PlayerGui for one frame (late guis get insets too)
	-- Gamepad focus: a HUD button selected before a panel opens; closing must give the selection back to it
	RestoreTarget = "HudChrome/Grid/Index",
	-- Transparent full-screen click-catchers are not "visible buttons" (HUD_LAYOUT_SPEC section 6)
	NotFocusable = { Backdrop = true },
	FocusFrames = 4, -- rendered frames after Toggle before the selection is judged (PanelSwitch defers it)
	ButtonB = Enum.KeyCode.ButtonB,
}
-- retired: UiSpec.SpeedFloat, the Speed gain float (no Speed stat, design doc 4.13, owner 2026-11-01)
UiSpec.ManualScenarios = UiSpec.ManualScenarios or {}
table.insert(UiSpec.ManualScenarios, {
	Name = "ui_safe_insets_notch",
	Manual = "needs a phone with a notch / rounded corners in Studio's Device Simulator (e.g. iPhone 14 landscape): "
		.. "a desktop window has no unsafe area, so the safe-area rect equals the screen there",
})
table.insert(UiSpec.ManualScenarios, {
	Name = "ui_gamepad_focus",
	Manual = "needs UserInputService.PreferredInput = Gamepad (Studio Controller Emulator on, one gamepad input "
		.. "sent first); scripts and the MCP can not make the preferred input a gamepad",
})
-- Gamepad presses (Key protocol; ui-tester's MCP sends no gamepad input, so MANUAL): with the Controller Emulator on,
-- the owner opens the panel with the gamepad, then presses the button.
local GAMEPAD_MANUAL = "needs a gamepad button press (Studio Controller Emulator); MCP and scripts can not send one"
table.insert(UiSpec.Clicks, {
	Id = "gamepad_b_closes_index",
	Key = "ButtonB",
	Manual = GAMEPAD_MANUAL,
	Prepare = only("RacerIndex/Panel"),
	NeedSetup = { "spy" },
	Expect = { Panels = { ["RacerIndex/Panel"] = false }, Remote = false },
})
-- Selection trap: DPadUp from the panel's top-left button would leave the panel toward the Race button above it;
-- the panel stays open and the selection stays inside it (After gamepad_selection_in_panel).
table.insert(UiSpec.Clicks, {
	Id = "gamepad_dpad_up_stays_in_index",
	Key = "DPadUp",
	Manual = GAMEPAD_MANUAL,
	Prepare = only("RacerIndex/Panel"),
	NeedSetup = { "spy" },
	Expect = { Panels = { ["RacerIndex/Panel"] = true }, Remote = false, After = { "gamepad_selection_in_panel" } },
})

-- UI visual pass (owner 2026-10-27): docs/HUD_LAYOUT_SPEC.md sections 8-10, docs/NPC_RACER_SPEC.md "Loser screen",
-- docs/RACE_PROGRESS_MAP_SPEC.md "Look". Numbers are measurement tolerances, not layout values.
-- retired: UiSpec.SpeedDial, the speedometer (design doc 4.13, owner 2026-11-01)
-- ui_runner_smooth (docs/WORLD_REDESIGN_SPEC.md section 2, owner 2026-10-28): measurement tolerances, not game values
UiSpec.RunnerSmooth = {
	Tag = "VisibleRunner", -- CollectionService tag of the runner the client renders (contract: Server/ServerTest/RunnerTests)
	Wait = 5, -- s: while AutoRacing the visible runner must exist within this
	SampleSeconds = 3, -- frames watched
	MinFrames = 30, -- an unmeasured window never passes
	MinSpeed = 1, -- studs/s: the runner really moves
	TeleportStep = 60, -- studs: a single-frame step longer than this is a restart / loop (snapped by contract)
	StepTolerance = 0.5, -- a frame's step may differ from speed x dt by this share...
	MinStepError = 0.05, -- ...or this many studs, whichever is larger
	MaxBadShare = 0.05, -- share of frames allowed off (frame hitches); the IVS stutter is 50 %
	CameraSeconds = 2, -- ui_camera_follows_runner: frames watched
	CameraMaxOffset = 8, -- studs between the camera focus and the visible runner ("within a few studs")
}
-- ui_run_visual (core c3, owner 2026-11-04; UiRunVisual). Measurement limits, not game values. Pose numbers (SWING, BOB,
-- STRIDE, NINJA) are never copied here: the scenario measures them from RunnerVisual on an unparented clone.
UiSpec.RunVisual = {
	Route = "UiRunVisualRoute", -- Server/ServerTest/UiTestSetup RUN_VISUAL.ROUTE: straight, flat, RunRoutes folder
	RigPrefix = "UiRunVisualRig",
	Meshes = { "Head", "Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg" }, -- design doc 5, RunnerFactory.PARTS without Trim
	-- Runtime: about 40 rows x (SampleSeconds + settle + fetch) + 2 swaps; the owner's limit is about 5 minutes
	SampleSeconds = 2, -- each row's window; at 60 fps this is 120 frames and 7 or more strides
	MaxSeconds = 270, -- s: no new row starts after this; models_covered then fails, naming the shortfall
	ModelsWait = 60, -- s for CharacterModels Ready (a fresh server loads 39 assets)
	-- s at most for one model's PreloadAsync before its run starts, then again for the drawn copy's fetches to end
	-- (PreloadAsync returns before a MeshPart's fetch starts). Still Loading after that, or Failure: mesh_loaded is red.
	PreloadSeconds = 5,
	SettleSeconds = 0.3, -- s the drawn copy must not be rebuilt before its run is judged (rig parts replicate over frames)
	FoeSpeed = 48, -- studs/s for foe_ models (no catalog cruise); the doc's NPC band `16 x 1.51^(n-1)` at n = about 4
	ProbeSteps = 64, -- stride phases the pose is measured at per rig
	-- Frame glitches. Root steps use UiSpec.RunnerSmooth's rule (StepTolerance, MinStepError, MaxBadShare, MinFrames)
	BackwardTolerance = 0.01, -- studs along the route: float noise only; RunnerView's correction never turns a step back
	-- A limb's frame change against the Torso may be JointRateFactor x (pose's largest rate x this frame's stride phase,
	-- from STRIDE / MAX_CADENCE / SWING / BOB) + the minimum. 2: watch's stamp and RunnerView's read of os.clock are separate
	-- PreSimulation connections, so a hitch inside a frame moves one gap by up to a frame. 1 went red on a cold first row
	-- (2026-11-04, db_green 13.5 deg, 4 frames) and on no other row.
	JointRateFactor = 2,
	JointMinDegrees = 1.5,
	JointMinStuds = 0.02,
	-- A rest or T pose: all four limbs within RestDegrees of the Torso. A stride crosses it for 1 frame: at the slowest
	-- cruise (19 studs/s) the cadence is 3.4 /s, so 0.36 rad per frame at 60 fps against a band of 0.05 rad.
	RestDegrees = 1,
	MaxRestFrames = 2,
	-- A lost animation frame: no limb moved. The peak of a stride still moves a limb > 0.1 deg per frame at 240 fps.
	StuckDegrees = 0.01,
	StuckStuds = 0.001,
	MaxStuckFrames = 2,
	-- Render steps per Heartbeat below this: Studio is not the front window (15 fps against 60). Stuck-frame and swap
	-- failures then name the throttle as their cause. A front window draws about 1 per Heartbeat.
	MinRenderShare = 0.75,
	PhaseShare = 0.7, -- RightLeg's mid crossings against 2 per stride (the window's edges and hitches lose a few)
	SwingShare = 0.8, -- RightLeg's measured swing against the pose's own (0.92 even when sampled at 30 fps)
	-- Mesh bugs
	ScaleTolerance = 0.01, -- studs (or model scale): sizes come from CharacterModelAssets x RunnerFactory.SCALE exactly
	LimbBoundHips = 1.5, -- x RunnerFactory.HIP_HEIGHT: farthest limb centre from the Torso in either pose is 1 x HIP_HEIGHT
	FootRestTolerance = 0.05, -- studs: standing, the leg box bottom is exactly on the ground (all legs are 2 studs high)
	FootTolerance = 0.1, -- studs off the range the pose itself gives the leg box over a stride
	FootSinkLimit = 0.35, -- studs under the ground at most: the deepest boot box (1.96 x SCALE) swung 40 deg reaches 0.13
	-- Aura and trail. Effect radii unscaled by RunnerFactory.SCALE: known cosmetic note, not a failure.
	AttachmentTolerance = 0.05, -- studs: RunnerEffectTests' 0.001 is too small for float noise thousands of studs out
	OriginClear = 1, -- studs: the route is high above the origin, so an attachment this near it has lost its part
	MinRibbonWidth = 0.05, -- studs between a trail's attachments, RunnerEffectTests MIN_RIBBON_WIDTH
	-- Slot swap
	SwapSeconds = 1,
	SwapMinFrames = 15,
	SwapMaxBadFrames = 1, -- the rebuild's frame may hitch; the distance itself carries on
	-- Capture helper (UiRunVisual.Capture). Offsets in the runner's own space: x right, y up, forward is -z.
	CaptureViews = {
		front = Vector3.new(0, 0.5, -8),
		side = Vector3.new(8, 0.5, 0),
		back = Vector3.new(0, 0.5, 8),
	},
	CaptureFloor = Vector3.new(400, 1, 400),
	CaptureSpeed = 40, -- studs/s: lays the trail, and the 12000 stud route lasts 5 minutes before it loops
	CaptureWarmSeconds = 1.5, -- s for particles and the trail to build up on a new run
	CaptureFrames = 3, -- rendered frames before a new view or phase counts as shown
}
-- Every TextLabel / TextButton in the game's ScreenGuis (not UiSpec.IgnoreGuis, not the UiTest's own) uses this font
-- family (section 8: FredokaOne everywhere; Enum.Font.FredokaOne's FontFace family is ".../FredokaOne.json").
-- 5541c3f / cd733fd: the AnimeSkin Index look sets GothamSSm (Heavy Italic titles, Bold body) game-wide, so it is
-- accepted too, and so are the hanging-scroll pages' fonts (design doc 4.45, UiTheme.Scroll: Titillium Web body,
-- Permanent Marker headings, Kalam Bold on Summon's parchment). FontFamilies is the accepted list; FontFamily stays the
-- first entry for older readers. ui_theme judges the text a player can see: every drawn label (Text set, not fully
-- transparent) while each declared panel is open in turn (AnimeSkin sets a hidden panel's fonts at its first layout).
UiSpec.Theme = {
	FontFamily = "Fredoka",
	FontFamilies = { "Fredoka", "GothamSSm", "TitilliumWeb", "PermanentMarker", "Kalam" },
	-- Per-gui extras. RacerTeam: the Team Select night dojo (design doc 4.45, approved 2026-11-20 from the Studio draft
	-- tools/studio/team_select_draft.luau, whose header, crumb and nameplates are Nunito Heavy / Heavy Italic; Client/TeamUi
	-- NUN / NUNI keep them). Only that gui may use Nunito.
	GuiFontFamilies = { RacerTeam = { "Nunito" } },
	-- Every multiplier token is HudFormat.Multi style: "x" + digits, at most 2 decimals, no trailing zero after the
	-- point; never the old "25x" (number before x). Labels that show a multi (ui_theme theme_multi_format):
	-- The roll card, index tiles and Backpack character tiles show cruise in studs/s now, not a multi (design doc 4.13,
	-- owner 2026-11-01): replaced by the labels that still show a multi.
	MultiLabels = {
		{ Gui = "RacerRebirth", Name = "LuckRewardCaption" }, -- "x1.5 Luck"
		{ Gui = "MarketUi", Name = "Rarity", Under = "Backdrop/Panel/Detail" }, -- "Trail  •  x1.2 cruise for its slot"
	},
}
-- The loser recap (docs/NPC_RACER_SPEC.md "Loser screen (owner 2026-10-27)"): TextLabels anywhere under LoserScreen.
UiSpec.Loser = {
	RecapAt = 1.2, -- s after the Result Lose: the rows have appeared (they appear one after another); < LOSE_SCREEN_SECONDS
	Banner = { Name = "Banner", Text = "YOU LOST" }, -- the banner's text contains this
	Labels = { "Banner", "NpcName", "TrackTitle", "YourTime", "NpcTime", "Gap", "Pb", "BackTo" },
	Time = "%d%d:%d%d%.%d%d", -- mm:ss.cc inside YourTime / NpcTime (RaceProgressMap.FormatTime of the Result's times)
	Gap = "^%+%d+%.%d%ds$", -- "+1.32s"
	GapTolerance = 0.011, -- s: the gap vs Result PlayerTime - NpcTime
	Pb = { "^PB %-%-$", "^PB %d%d:%d%d%.%d%d$" },
	Countdown = "Countdown", -- Frame with child Fill
	Generic = "The NPC", -- never shown when NpcConfig.Tracks has the track
}
-- docs/RACE_PROGRESS_MAP_SPEC.md "Look": Path2D route lines (UiRaceProgressMap).
UiSpec.RaceMapLook = {
	Lines = { "RouteOutline", "RouteDriven", "RouteAhead" },
	-- Spec 3: two nested CanvasGroups, each with a UIGradient edge fade; the lines sit in the inner one.
	FadeGroup = "RouteFade", -- in the canvas: fades the left / right edges
	FadeGroupInner = "RouteFadeY", -- in RouteFade: fades the top / bottom edges, holds the lines
	StatusPill = "StatusPill", -- spec 3 "The status is a pill": a round Frame beside (behind) the status text
	ViewSpan = 260, -- studs over the canvas height (proposed; Client/RaceProgressMap VIEW_SPAN)
	HillFixture = "Hill", -- Shared.Tracks module used when the place's chain has no hill (World 2)
	Status = { "^AHEAD %d+%.%ds$", "^BEHIND %d+%.%ds$", "^EVEN$" },
}

-- ui_feedback (design doc 4.33, docs/UI_FEEDBACK_SPEC.md; UiFeedbackChecks). Timings and caps are the spec's proposed
-- values: a change there moves them here.
UiSpec.Feedback = {
	Module = "UiFeedback", -- ModuleScript in StarterPlayerScripts.Client
	Folder = "AudioBank", -- ReplicatedStorage copy of ServerStorage.AudioBank (docs/AUDIO_SPEC.md 1)
	Group = "UiSfx", -- SoundGroup under SoundService: each cue play clones its bank Sound in here
	FxGui = "UiFx",
	ProbeGui = "UiTestFeedbackProbe", -- the test's own guis, destroyed at the end of the scenario
	ServerSetup = "audio_bank_report",
	ServerAttr = "UiTestAudioBank", -- ReplicatedStorage attribute: JSON list { Name, Class, SoundId }
	ReportWait = 5, -- s for that attribute to replicate
	LoadWait = 20, -- s for the folder, the group and every Sound's TimeLength
	RateCue = "Toggle", -- a cue with a sound, no motion and the default cooldown
	RateLimit = 0.05, -- UiFeedbackRules.DEFAULT_COOLDOWN
	VariantCue = "RaceStep", -- round-robin: never the same key twice in a row (AUDIO_SPEC 3)
	VariantPlays = 8,
	VoicesCue = "MoneyBig", -- Voices = 3: never more than that many at once
	RarePlusCue = "RollCommon", -- ROLL SOUNDS = Rare+ silences it (Shared/AudioSettings, Lane A)
	MuteProbeCue = "RaceRunWind", -- a looped cue held across the sound_off / sound_on clicks
	MuteFreshCue = "TabSwitch", -- played while muted: silent at once
	PlayedWait = 0.3, -- s for Sound.Played to arrive
	MaxPieces = 24,
	BurstGone = 1, -- s: a Burst's pieces are gone
	PiecesGone = 1.5, -- s: an Impact, a 3-coin Fly and Bursts together (Fly 0.58 s at most, Burst 0.45 s)
	SlamStart = 1.5,
	SlamRest = 0.2,
	SampleSeconds = 0.5, -- s a Slam or a Pop is sampled
	PopPeak = 1.05, -- the gui's on-screen width grows at least this much (Pop is +12%)
}
table.insert(UiSpec.ServerSetup, {
	Id = "audio_bank_report",
	When = "asked for by ui_feedback through UiTestSetupRequest",
	What = "Publishes what ServerStorage.AudioBank holds as ReplicatedStorage attribute UiTestAudioBank.",
})

local SIDEKICKS = "RacerSidekicks/Canvas"
table.insert(UiSpec.Clicks, {
	Id = "close_sidekicks",
	Gui = "RacerSidekicks",
	Path = "Canvas/Close",
	Prepare = only(SIDEKICKS),
	Expect = { Panels = { [SIDEKICKS] = false }, Remote = false },
})
-- Details opens the odds per rarity (section 6, owner 2026-11-20); the Featured tile opens Featured Banner (SIDEKICK_SPEC
-- "Panels", 91113d3).
for id, click in
	{
		sidekicks_details_button = { "Chances", "sidekicks_details_open" },
		sidekicks_details_tap = { "Banner1", "sidekicks_featured_open" },
	}
do
	table.insert(UiSpec.Clicks, {
		Id = id,
		Gui = "RacerSidekicks",
		Path = "Canvas/" .. click[1],
		Prepare = only(SIDEKICKS),
		NeedSetup = { "spy", "sidekick_states" },
		Expect = { Panels = { [SIDEKICKS] = true }, Remote = false, After = { click[2] } },
	})
end
-- With the Mythic due: Details shows the guaranteed odds (design doc section 6, pity shows the updated odds).
table.insert(UiSpec.Clicks, {
	Id = "sidekicks_details_guaranteed",
	Gui = "RacerSidekicks",
	Path = "Canvas/Chances",
	Prepare = only(SIDEKICKS),
	NeedSetup = { "spy", "sidekick_pity_due" },
	Expect = {
		Panels = { [SIDEKICKS] = true },
		Remote = false,
		After = { "sidekicks_details_guaranteed", "sidekicks_pity_odds_details_mythic" },
	},
})
-- Pity odds on every surface (design doc 6, owner 2026-11-30, "Both show pity odds"): with a tier due the summon page's
-- rates, Details and the Featured Banner all read the odds the next summon rolls at (SidekickConfig.ShownOdds). Each After
-- puts the pity counts back to what the fixture found.
for id, click in
	{
		sidekicks_details_legendary_due = {
			"Chances",
			"sidekick_legendary_due",
			{ "sidekicks_details_guaranteed_legendary", "sidekicks_pity_odds_details_legendary" },
		},
		sidekicks_featured_mythic_due = { "Banner1", "sidekick_pity_due", { "sidekicks_pity_odds_featured_mythic" } },
		sidekicks_featured_legendary_due = {
			"Banner1",
			"sidekick_legendary_due",
			{ "sidekicks_pity_odds_featured_legendary" },
		},
	}
do
	table.insert(UiSpec.Clicks, {
		Id = id,
		Gui = "RacerSidekicks",
		Path = "Canvas/" .. click[1],
		Prepare = only(SIDEKICKS),
		NeedSetup = { "spy", click[2] },
		Expect = { Panels = { [SIDEKICKS] = true }, Remote = false, After = click[3] },
	})
end
table.insert(UiSpec.Clicks, {
	Id = "sidekicks_autosell_open",
	Gui = "RacerSidekicks",
	Path = "Canvas/AutoSell",
	Prepare = only(SIDEKICKS),
	NeedSetup = { "spy", "sidekick_states" },
	Expect = { Panels = { [SIDEKICKS] = true }, Remote = false, After = { "sidekicks_autosell_open" } },
})
table.insert(UiSpec.Clicks, {
	Id = "sidekicks_more_gems",
	Gui = "RacerSidekicks",
	Path = "Canvas/More",
	Prepare = only(SIDEKICKS),
	NeedSetup = { "spy" },
	Expect = { Panels = { [SIDEKICKS] = true }, Remote = false, After = { "sidekicks_more_gems" } },
})
table.insert(UiSpec.Clicks, {
	Id = "sidekicks_info",
	Gui = "RacerSidekicks",
	Path = "Canvas/Info",
	Prepare = only(SIDEKICKS),
	Expect = { Panels = { [SIDEKICKS] = true }, Remote = false },
})
-- The panel Info opens (Summon Info, 91113d3) closes on its red X, the screen stays. Info is pressed first for real (PressFirst):
-- the X only exists once a panel is drawn.
table.insert(UiSpec.Clicks, {
	Id = "sidekicks_dialog_dismiss",
	Gui = "RacerSidekicks",
	Path = "Canvas/SummonPanels/SummonInfo/Header/Close",
	Prepare = (function()
		local prepare = only(SIDEKICKS)
		prepare.WaitSeconds = 1.5 -- the page opens under the Sakura wash (1267f95): its buttons show after it
		prepare.PressFirst = { Path = SIDEKICKS .. "/Info", Until = SIDEKICKS .. "/SummonPanels" }
		return prepare
	end)(),
	Expect = { Panels = { [SIDEKICKS] = true }, Remote = false, After = { "sidekicks_panel_closed" } },
})
-- A real summon on fixture Gems: the reveal needs its results. SidekickSummon is deliberately not in
-- UiSpec.RemoteFunctions (progression_spy would block it), so the spy logs no remote here. Each reveal stays until its
-- Tap is pressed at the end, so each summon click has a close click right after it. The screen steps aside behind the reveal
-- (it closes and comes back after): a summon click leaves the page hidden behind the reveal and its close brings it back
-- (SIDEKICK_SPEC "Summon reveal": the summon page steps aside while it plays); the After checks judge the rest.
local REVEAL_CLOSE = { KeepPanels = true, Showcase = false }
table.insert(UiSpec.Clicks, {
	Id = "sidekicks_reveal_models",
	Gui = "RacerSidekicks",
	Path = "Canvas/Once",
	Prepare = only(SIDEKICKS),
	NeedSetup = { "spy", "sidekick_states" },
	Expect = { Panels = { [SIDEKICKS] = false }, Remote = false, After = { "sidekicks_reveal_models" } },
})
table.insert(UiSpec.Clicks, {
	Id = "sidekicks_reveal_close",
	Gui = "RacerSidekickReveal",
	Path = "Tap",
	Prepare = REVEAL_CLOSE,
	Expect = { Panels = { [SIDEKICKS] = true }, Remote = false, After = { "sidekicks_reveal_closed" } },
})
table.insert(UiSpec.Clicks, {
	Id = "sidekicks_reveal_big",
	Gui = "RacerSidekicks",
	-- Many asks first (SIDEKICK_SPEC "Panels", 91113d3 ConfirmMany): Many is pressed for real, then its Confirm sends the 10x.
	Path = "Canvas/SummonPanels/SummonConfirmation/Buttons/Confirm",
	Prepare = (function()
		local prepare = only(SIDEKICKS)
		prepare.WaitSeconds = 1.5 -- the page opens under the Sakura wash (1267f95): its buttons show after it
		prepare.PressFirst = { Path = SIDEKICKS .. "/Many", Until = SIDEKICKS .. "/SummonPanels" }
		return prepare
	end)(),
	NeedSetup = { "spy", "sidekick_big_reveal" },
	Expect = { Panels = { [SIDEKICKS] = false }, Remote = false, After = { "sidekicks_reveal_big" } },
})
table.insert(UiSpec.Clicks, {
	Id = "sidekicks_reveal_big_close",
	Gui = "RacerSidekickReveal",
	Path = "Tap",
	Prepare = REVEAL_CLOSE,
	Expect = { Panels = { [SIDEKICKS] = true }, Remote = false, After = { "sidekicks_reveal_closed" } },
})
-- Tutorial (UiSidekickTutorial): step 1's GoButton, step 2's free summon, the result's reveal, then the equip step.
table.insert(UiSpec.Clicks, {
	Id = "sidekick_tutorial_go",
	Gui = "SidekickTutorial",
	Path = "Layer/Card/GoButton",
	-- WaitSeconds: the tutorial's spotlight settles after the Sakura wash (1267f95), as team_bonus_open waits.
	-- The summon page closed: GoButton (step 1) shows only while it is (SidekickTutorial `goButton.Visible = not open`); with
	-- the page left open step 2 aims at FreeSummon and its Active Top strip, which swallows clicks by design
	-- (TutorialSpotlight), lies over the card.
	Prepare = (function()
		local prepare = only()
		table.insert(prepare.Closed, SIDEKICKS)
		prepare.WaitSeconds = 1.5
		return prepare
	end)(),
	NeedSetup = { "spy", "sidekick_tutorial_ready" },
	Expect = { Panels = { [SIDEKICKS] = true }, Remote = false, After = { "sidekick_tutorial_go" } },
})
table.insert(UiSpec.Clicks, {
	Id = "sidekick_tutorial_free",
	Gui = "RacerSidekicks",
	Path = "Canvas/AutoFuse",
	Prepare = (function()
		local prepare = only(SIDEKICKS)
		prepare.WaitSeconds = 1.5 -- the page opens under the Sakura wash (1267f95): the button settles after it
		return prepare
	end)(),
	NeedSetup = { "spy", "sidekick_tutorial_ready" },
	Expect = { Panels = { [SIDEKICKS] = false }, Remote = false, After = { "sidekick_tutorial_free" } },
})
table.insert(UiSpec.Clicks, {
	Id = "sidekick_tutorial_result_close",
	Gui = "RacerSidekickReveal",
	Path = "Tap",
	Prepare = REVEAL_CLOSE,
	Expect = { Remote = false, After = { "sidekick_tutorial_equip" } }, -- the page stays aside: the equip step follows
})

-- The click menu for Sidekicks and Relics, and the sale confirmation (Client/ItemMenu; design doc 4.36, 4.41). A module the Backpack
-- and the Index require, so it is no ClientScript. Enabled only while it shows; the chains above press it.
UiSpec.Guis.RacerItemMenu = {
	Source = "Client/ItemMenu",
	Buttons = {
		{ Path = "Scrim", Does = "local" },
		{ Path = "Menu/Equip", Does = "local" },
		{ Path = "Menu/Sell", Does = "local" },
		{ Path = "Menu/Open", Does = "remote", Remote = "RelicOpenChest" },
		{ Path = "Confirm/Yes", Does = "remote", Remote = "RelicSell|SidekickSell|SellSpares|SellSparesMany" },
		{ Path = "Confirm/Cancel", Does = "local" },
		{ Path = "Confirm/Stepper/Less", Does = "local", ClickCoverage = "ui_relics" },
		{ Path = "Confirm/Stepper/More", Does = "local", ClickCoverage = "ui_relics" },
		{ Path = "Confirm/Stepper/Max", Does = "local", ClickCoverage = "ui_relics" },
		{ Path = "Picker/Close", Does = "local" },
		{ Path = "Picker/Characters/*", Does = "remote", Remote = "RelicEquip|SidekickEquip", Count = "dynamic" },
	},
}
-- The extra rolls' toast and the full bag's red text (Client/RollExtras; ui_bag_full). Auto sell is in Settings only (owner 2026-11-09).
UiSpec.Guis.RollExtras = {
	Source = "Client/RollExtras",
	NonInteractiveParts = { "Toast", "BagFull" },
	Buttons = {},
}
-- Its popups (Client/RollOptions): Auto Sell, opened from Settings only; the roll odds Details.
UiSpec.Guis.RollOptions = {
	Source = "Client/RollOptions",
	Buttons = {
		{ Path = "AutoSell/Close", Does = "local" },
		{ Path = "AutoSell/Toggle", Does = "local", ClickCoverage = "ui_bag_full" },
		{ Path = "AutoSell/Save", Does = "remote", Remote = "SetAutoSell", ClickCoverage = "ui_bag_full" },
		{ Path = "Details/Close", Does = "local", ClickCoverage = "ui_rolls" },
		{ Path = "Details/Normal", Does = "local", ClickCoverage = "ui_rolls" },
		{ Path = "Details/Turbo", Does = "local", ClickCoverage = "ui_rolls" },
	},
}
for _, click in
	{
		{
			Id = "roll_auto_sell_open",
			Gui = "RacerSettings",
			Path = "Panel/Face/AutoSellRow/Face/AutoSellToggle/Face",
			Prepare = only("RacerSettings/Panel"),
			NeedSetup = { "spy" },
			Expect = { Remote = false, After = { "auto_sell_popup_open" } },
		},
		{
			Id = "roll_auto_sell_close",
			Gui = "RollOptions",
			Path = "AutoSell/Close",
			Prepare = { Showcase = false, RequireShown = true },
			NeedSetup = { "spy" },
			Expect = { Remote = false, After = { "auto_sell_popup_closed" } },
		},
	}
do
	table.insert(UiSpec.Clicks, click)
end

-- Boss event UI (Client/BossEventUi; design doc 4.37, docs/BOSS_EVENT_SPEC.md). UiBossEvent holds the contract. Only the
-- LeaveButton is AlwaysOn, for ui_layout's every-viewport fit: Panels must be PanelSwitch ones, and the Invite must not close
-- with them, so Invite and TeamHud are judged by ui_boss. EditTeamButton follows the live Team row, so it is theirs too. BossesPanel
-- opens over the HUD by design. BossButton is AlwaysOn too (owner 2026-11-05): its top-left place
-- is kept free of every always-on element even while it is hidden. BossBar and DropList are not AlwaysOn: BossEventUi sizes them
-- for the live screen, so the solver cannot place them at another viewport, and the bar takes the hidden roll's place by design.
-- ui_boss judges their overlap on the engine's rects (checkDropList, checkFit).
UiSpec.BossEvent = {
	Pick = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("CharacterCatalog")).Rollable()[1].Id, -- boss_ui_gear wears it
	WarningWatch = {}, -- what the boss_close_no_pick click's Prepare.Before saw of TeamWarning: it has faded before an After runs
}
-- Design doc 4.42 (owner 2026-11-12): only the second column (Bosses, Team) goes under panels, so it has its own ScreenGui
-- RacerSecondColumn (ResetOnSpawn false, ignores the inset, DisplayOrder below every panel's and above the world dim);
-- RacerBossEvent keeps one DisplayOrder whether or not a panel is open (UiBossEvent second_column_*, event_gui_order_*).
UiSpec.Guis.RacerSecondColumn = {
	Source = "Client/BossEventUi",
	AlwaysOn = { "BossButton", "TeamButton" },
	Buttons = {
		{ Path = "BossButton", Does = "local", Label = "Bosses" }, -- only toggles BossesPanel, in every state (owner 2026-11-05)
		-- Design doc 4.40 (owner 2026-11-12): the Team button below it opens and closes the Team panel (UiTeam)
		{ Path = "TeamButton", Does = "toggle_panel", Panel = "RacerTeam/Panel", Label = "Team" },
	},
}
UiSpec.Guis.RacerBossEvent = {
	Source = "Client/BossEventUi",
	AlwaysOn = { "LeaveButton" },
	NonInteractiveParts = { "Warning", "BossBar", "DropList", "BossDetails" },
	Buttons = {
		{ Path = "Invite/TeleportButton", Does = "remote", Remote = "BossEventTeleport" },
		{ Path = "Invite/DeclineButton", Does = "local" },
		{ Path = "BossesPanel/BossAction", Does = "remote", Remote = "BossEventTeleport|BossUseCredit|BossBuy" },
		{ Path = "BossesPanel/Header/CloseButton", Does = "local" },
		-- Bosses cards (owner 2026-11-11, draft B): Go on the live boss's card, Details on every card, Back over the cards.
		{ Path = "BossesPanel/Cards/*/Go", Does = "remote", Remote = "BossEventTeleport", Count = "dynamic" },
		{ Path = "BossesPanel/Cards/*/Details", Does = "local", Count = "dynamic" },
		{ Path = "BossesPanel/BossDetails/Back", Does = "local" },
		{ Path = "TeamHud/Header/CloseButton", Does = "remote", Remote = "BossEventPrepRun" },
		{ Path = "EditTeamButton", Does = "local" },
		{
			Path = "TeamHud/List/*",
			Does = "remote",
			Remote = "BossEventSetTeam",
			Arg = "ids in slot order",
			Count = "dynamic",
		},
		{ Path = "LeaveButton", Does = "remote", Remote = "BossEventLeave" },
	},
}
UiSpec.HiddenWhilePanelOpen["RacerBossEvent/LeaveButton"] = "any"
table.insert(UiSpec.ClientScripts, "BossEventUi")
for _, item in
	{
		{
			Id = "boss_ui_invite",
			What = "Two characters with a Sidekick, a fresh event in Prep at 5 s, the player outside it.",
		},
		{
			Id = "boss_ui_invite_locked",
			What = "No Sidekick at all, a fresh event in Prep at 5 s, the player outside it.",
		},
		{
			Id = "boss_ui_prep_in",
			What = "Two characters with a Sidekick, a fresh event in Prep at 5 s, BossEvent true and BossTeamDamage set.",
		},
		{
			Id = "boss_ui_fight_in",
			What = "As boss_ui_prep_in, in Fight after the intro. Attributes only: nobody really joins, 'restore' clears "
				.. "them and puts the characters and Sidekicks back.",
		},
		{ Id = "boss_ui_idle", What = "One character with a Sidekick, no event, no BossCredit." },
		{ Id = "boss_ui_credit", What = "As boss_ui_idle, holding one BossCredit." },
		{ Id = "boss_ui_restricted", What = "As boss_ui_idle, with PaidRandomRestricted." },
		{
			Id = "boss_ui_past_close",
			What = "Two characters with a Sidekick, an event past teleport close, the player outside it.",
		},
	}
do
	item.When = "before the boss_* clicks (NeedSetup); ui_boss uses boss_ui_gear:<n> and boss_ui_state:<...> instead"
	table.insert(UiSpec.ServerSetup, item)
end
-- The Invite is up for 3 s of its own (BossEventConfig.InviteSeconds): BOSS_PREPARE presses inside that. The spy refuses Teleport, so
-- nobody joins and the BossButton stays. The BossButton only toggles BossesPanel; a BossAction click opens it first (BOSS_POPUP).
local BOSS_PREPARE = { Showcase = false, RequireShown = true, WaitSeconds = 0.5 }
local function bossPopup(extra)
	local prepare = {
		Showcase = false,
		RequireShown = true,
		WaitSeconds = 0.5,
		PressFirst = { Path = "RacerSecondColumn/BossButton", Until = "RacerBossEvent/BossesPanel" },
	}
	for key, value in extra do
		prepare[key] = value
	end
	return prepare
end
local function bossButtonPrepare(wait)
	return {
		Showcase = false,
		RequireShown = true,
		WaitSeconds = wait,
		Intercept = { "BossEventTeleport", "BossBuy", "BossUseCredit" },
	}
end
-- TeamWarning fades before an After runs (Waits.ClickSettle), so this notes it as it comes and goes.
local function watchTeamWarning()
	local watch = UiSpec.BossEvent.WarningWatch
	table.clear(watch)
	local label = game:GetService("Players").LocalPlayer.PlayerGui.RacerBossEvent.TeamHud.TeamWarning
	local connection = label:GetPropertyChangedSignal("Visible"):Connect(function()
		if label.Visible then
			watch.ShownAt, watch.Text, watch.Transparency = os.clock(), label.Text, label.TextTransparency
			task.defer(function() -- after BossEventUi's own Visible handler, whatever the connection order
				-- (was `label.Visible and Note.Visible or nil`: a hidden Note read as nil, never false)
				if label.Visible then
					watch.NoteShown = label.Parent.Note.Visible
				end
			end)
		else
			watch.HiddenAt = os.clock()
		end
	end)
	return function()
		connection:Disconnect()
	end
end
-- Client copy of the config only: nothing is prompted, and restore puts it back.
local function comingSoon()
	local spawnProduct = require(
		game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("MonetizationConfig")
	).BossSpawn
	local realId = spawnProduct.ProductId
	spawnProduct.ProductId = 0
	return function()
		spawnProduct.ProductId = realId
	end
end
for _, click in
	{
		{
			Id = "boss_teleport_locked",
			Path = "Invite/TeleportButton",
			Prepare = {
				Showcase = false,
				RequireShown = true,
				WaitSeconds = 0.5,
				TargetActive = false,
				Intercept = "BossEventTeleport",
			},
			NeedSetup = { "spy", "progression_spy", "boss_ui_invite_locked" },
			Expect = { Remote = false, After = { "boss_refused_keeps_button" } },
		},
		{
			Id = "boss_teleport",
			Path = "Invite/TeleportButton",
			Prepare = BOSS_PREPARE,
			NeedSetup = { "spy", "progression_spy", "boss_ui_invite" },
			Expect = { Remote = { Name = "BossEventTeleport", Args = {} }, After = { "boss_refused_keeps_button" } },
		},
		{
			Id = "boss_decline",
			Path = "Invite/DeclineButton",
			Prepare = {
				Showcase = false,
				RequireShown = true,
				WaitSeconds = 0.5,
				Intercept = "BossEventTeleport",
			},
			NeedSetup = { "spy", "progression_spy", "boss_ui_invite" },
			Expect = { Remote = false, After = { "boss_invite_hidden" } },
		},
		-- Owner 2026-11-05: in an event too, the button never teleports.
		{
			-- After the Invite closed by itself: the popup is centred too, over it.
			Id = "boss_button",
			Path = "BossButton",
			Prepare = bossButtonPrepare(3.5),
			NeedSetup = { "spy", "progression_spy", "boss_ui_invite" },
			Expect = { Remote = false, After = { "boss_panel_raging" } },
		},
		{
			Id = "boss_button_closes",
			Path = "BossButton",
			Prepare = bossButtonPrepare(0.5),
			NeedSetup = { "spy", "progression_spy" },
			Expect = { Remote = false, After = { "boss_panel_closed" } },
		},
		{
			-- Pressed after the Invite closed by itself, so its own locked prompt is not what the After sees.
			Id = "boss_button_locked",
			Path = "BossButton",
			Prepare = bossButtonPrepare(3.5),
			NeedSetup = { "spy", "progression_spy", "boss_ui_invite_locked" },
			Expect = { Remote = false, After = { "boss_button_prompts_for_sidekick" } },
		},
		{
			Id = "boss_action_locked",
			Path = "BossesPanel/Cards/Card_boss_raga/Go",
			Prepare = bossPopup({
				WaitSeconds = 3.5,
				LabelIs = "Go",
				TargetActive = false,
				Intercept = "BossEventTeleport",
			}),
			NeedSetup = { "spy", "progression_spy", "boss_ui_invite_locked" },
			Expect = { Remote = false, After = { "boss_button_prompts_for_sidekick" } },
		},
		{
			Id = "boss_action_go",
			Path = "BossesPanel/Cards/Card_boss_raga/Go",
			Prepare = bossPopup({ WaitSeconds = 3.5, LabelIs = "Go", TargetActive = true }),
			NeedSetup = { "spy", "progression_spy", "boss_ui_invite" },
			Expect = { Remote = { Name = "BossEventTeleport", Args = {} }, After = { "boss_refused_keeps_button" } },
		},
		{
			Id = "boss_action_past_close",
			Path = "BossesPanel/Cards/Card_boss_raga/Go",
			Prepare = bossPopup({ LabelIs = "Go", TargetActive = false, Intercept = "BossEventTeleport" }),
			NeedSetup = { "spy", "progression_spy", "boss_ui_past_close" },
			Expect = { Remote = false, After = { "boss_go_closed" } },
		},
		{
			Id = "boss_close_no_pick",
			Path = "TeamHud/Header/CloseButton",
			Prepare = { Showcase = false, RequireShown = true, WaitSeconds = 0.5, Before = watchTeamWarning },
			NeedSetup = { "spy", "progression_spy", "boss_ui_prep_in" },
			Expect = { Remote = false, After = { "boss_team_warning" } },
		},
		{
			Id = "boss_pick_character",
			Path = "TeamHud/List/" .. UiSpec.BossEvent.Pick,
			Prepare = BOSS_PREPARE,
			NeedSetup = { "spy", "progression_spy", "boss_ui_prep_in" },
			Expect = {
				Remote = { Name = "BossEventSetTeam", ArgsJson = '[["' .. UiSpec.BossEvent.Pick .. '"]]' },
				After = { "boss_slot1_filled" },
			},
		},
		-- The pick above still stands: no new fixture, so the same event. The spy refuses PrepRun; the HUD closes all the same.
		{
			Id = "boss_close_with_pick",
			Path = "TeamHud/Header/CloseButton",
			Prepare = BOSS_PREPARE,
			NeedSetup = { "spy", "progression_spy" },
			Expect = { Remote = { Name = "BossEventPrepRun", Args = {} }, After = { "boss_hud_closed" } },
		},
		{
			Id = "boss_edit_team",
			Path = "EditTeamButton",
			Prepare = BOSS_PREPARE,
			NeedSetup = { "spy", "progression_spy" },
			Expect = { Remote = false, After = { "boss_hud_reopened" } },
		},
		{
			Id = "boss_leave",
			Path = "LeaveButton",
			Prepare = BOSS_PREPARE,
			NeedSetup = { "spy", "progression_spy", "boss_ui_fight_in" },
			Expect = { Remote = { Name = "BossEventLeave", Args = {} } },
		},
		{
			Id = "boss_paid_details",
			Path = "BossButton",
			Prepare = bossButtonPrepare(0.5),
			NeedSetup = { "spy", "progression_spy", "boss_ui_idle" },
			Expect = { Remote = false, After = { "boss_paid_details_open" } },
		},
		-- Owner 2026-11-11 (Bosses cards): the odds open from a card's Details, over the cards, and Back closes them.
		{
			Id = "boss_paid_details_press",
			Path = "BossesPanel/Cards/Card_boss_raga/Details",
			Prepare = bossPopup({}),
			NeedSetup = { "spy", "progression_spy", "boss_ui_idle" },
			Expect = { Remote = false, After = { "boss_paid_details_shown", "boss_details_both_tables" } },
		},
		{
			Id = "boss_paid_details_back",
			Path = "BossesPanel/BossDetails/Back",
			Prepare = BOSS_PREPARE,
			NeedSetup = { "spy", "progression_spy" },
			Expect = { Remote = false, After = { "boss_details_closed" } },
		},
		{
			Id = "boss_paid_use_credit",
			Path = "BossesPanel/BossAction",
			Prepare = bossPopup({ LabelIs = "Spawn boss (ready)", TargetActive = true }),
			NeedSetup = { "spy", "progression_spy", "boss_ui_credit" },
			Expect = { Remote = { Name = "BossUseCredit", Args = {} } },
		},
		{
			-- The real id is set, so a press asks to buy; Intercept keeps the real prompt from opening. The spy refuses it.
			Id = "boss_paid_buy",
			Path = "BossesPanel/BossAction",
			Prepare = bossPopup({ LabelIs = "Spawn boss 149 R$", TargetActive = true, Intercept = "BossBuy" }),
			NeedSetup = { "spy", "progression_spy", "boss_ui_idle" },
			Expect = { Remote = { Name = "BossBuy", Args = {} }, After = { "boss_paid_refusal_shown" } },
		},
		{
			Id = "boss_paid_restricted",
			Path = "BossesPanel/BossAction",
			Prepare = bossPopup({ LabelIs = "Spawn boss 149 R$", TargetActive = true, Intercept = "BossBuy" }),
			NeedSetup = { "spy", "progression_spy", "boss_ui_restricted" },
			Expect = { Remote = false, After = { "boss_paid_error_shown" } },
		},
		{
			Id = "boss_paid_coming_soon",
			Path = "BossesPanel/BossAction",
			Prepare = bossPopup({
				LabelIs = "Coming soon",
				TargetActive = false,
				Intercept = "BossBuy",
				Before = comingSoon,
			}),
			NeedSetup = { "spy", "progression_spy", "boss_ui_idle" },
			Expect = { Remote = false },
		},
		-- These three end with nothing of this popup open for what runs next.
		{
			Id = "boss_panel_closes",
			Path = "BossButton",
			Prepare = bossButtonPrepare(0.5),
			NeedSetup = { "spy", "progression_spy" },
			Expect = { Remote = false, After = { "boss_panel_closed" } },
		},
		{
			Id = "boss_panel_close_button",
			Path = "BossesPanel/Header/CloseButton",
			Prepare = bossPopup({}),
			NeedSetup = { "spy", "progression_spy" },
			Expect = { Remote = false, After = { "boss_panel_closed" } },
		},
		{
			Id = "boss_panel_outside_click",
			Path = "BossesPanel",
			ClickAt = "empty",
			Prepare = bossPopup({}),
			NeedSetup = { "spy", "progression_spy" },
			Expect = { Remote = false, After = { "boss_panel_closed" } },
		},
	}
do
	click.Gui = click.Path == "BossButton" and "RacerSecondColumn" or "RacerBossEvent" -- 4.42: the second column has its own gui
	table.insert(UiSpec.Clicks, click)
end
-- The Elf Mage's Bosses popup line (design doc 4.37 "Second boss"; UiBossMage). Opens, then closes, so nothing stays open after.
for _, click in
	{
		{
			Id = "boss_mage_button",
			Path = "BossButton",
			Prepare = bossButtonPrepare(3.5),
			NeedSetup = { "spy", "progression_spy", "boss_ui_invite_mage" },
			Expect = { Remote = false, After = { "boss_mage_panel_casting" } },
		},
		{
			Id = "boss_mage_panel_closes",
			Path = "BossButton",
			Prepare = bossButtonPrepare(0.5),
			NeedSetup = { "spy", "progression_spy" },
			Expect = { Remote = false, After = { "boss_panel_closed" } },
		},
		-- Bosses cards, no event, The Elf Mage next (ui_boss_cards; BOSS_EVENT_SPEC "Bosses cards"): her card large, then her
		-- Details over the cards, then Back. The last click closes the popup for what runs next.
		{
			Id = "boss_cards_next_mage",
			Path = "BossButton",
			Prepare = bossButtonPrepare(0.5),
			NeedSetup = { "spy", "progression_spy", "boss_ui_idle_next_mage" },
			Expect = { Remote = false, After = { "boss_cards_next_mage" } },
		},
		{
			Id = "boss_mage_details",
			Path = "BossesPanel/Cards/Card_boss_mage/Details",
			Prepare = bossPopup({}),
			NeedSetup = { "spy", "progression_spy" },
			Expect = { Remote = false, After = { "boss_mage_details_open" } },
		},
		{
			Id = "boss_mage_details_back",
			Path = "BossesPanel/BossDetails/Back",
			Prepare = BOSS_PREPARE,
			NeedSetup = { "spy", "progression_spy" },
			Expect = { Remote = false, After = { "boss_details_closed" } },
		},
		{
			Id = "boss_cards_closes",
			Path = "BossButton",
			Prepare = bossButtonPrepare(0.5),
			NeedSetup = { "spy", "progression_spy" },
			Expect = { Remote = false, After = { "boss_panel_closed" } },
		},
	}
do
	click.Gui = click.Path == "BossButton" and "RacerSecondColumn" or "RacerBossEvent" -- 4.42: the second column has its own gui
	table.insert(UiSpec.Clicks, click)
end
table.insert(UiSpec.ServerSetup, {
	Id = "boss_ui_invite_mage",
	When = "before the boss_mage_button click (NeedSetup)",
	What = "As boss_ui_invite, with ReplicatedStorage attribute BossEventBoss = boss_mage. 'restore' clears it.",
})
table.insert(UiSpec.ServerSetup, {
	Id = "boss_ui_boss:<id>",
	When = "asked for by ui_boss_mage, ui_boss_mage_dodge, ui_boss_osu and ui_boss_mage_vfx",
	What = "Sets ReplicatedStorage attribute BossEventBoss to <id> ('none' clears it). boss_ui_state:Idle and restore:boss_ui "
		.. "clear it too.",
})
table.insert(UiSpec.ServerSetup, {
	Id = "boss_ui_osu_spy",
	When = "asked for by ui_boss_osu",
	What = "Replaces Remotes.BossOsu with a logging stand-in: { k, circle, stamp } per call into ReplicatedStorage attribute "
		.. "UiTestBossOsuLog; it answers true, and true, Dodged for circle 3. restore:boss_ui puts the real remote back.",
})
table.insert(UiSpec.ServerSetup, {
	Id = "boss_ui_minion:<hp>,<max>",
	When = "asked for by ui_boss_golem, ui_boss_osu, ui_boss_mage_dodge and ui_boss_mage_vfx",
	What = "Sets ReplicatedStorage BossMinionHp, BossMinionMaxHp and BossMinionStart (now): the Stone Golem stands. "
		.. "boss_ui_minion:none, boss_ui_state:Idle and restore:boss_ui clear them.",
})
table.insert(UiSpec.ServerSetup, {
	Id = "boss_ui_next:<id>",
	When = "asked for by ui_boss_cards",
	What = "Sets ReplicatedStorage BossEventNextBoss to <id> ('none' clears it). boss_ui_state:Idle and restore:boss_ui clear it.",
})
table.insert(UiSpec.ServerSetup, {
	Id = "boss_ui_idle_next_mage",
	When = "before the boss_cards_next_mage click (NeedSetup)",
	What = "As boss_ui_idle, with ReplicatedStorage BossEventNextBoss = boss_mage. 'restore' clears it.",
})
-- The Golden King's Bosses popup line (design doc 4.37 "Third boss"; UiBossKing), as the mage's: opens, Details, Back, closes.
for _, click in
	{
		{
			Id = "boss_king_button",
			Path = "BossButton",
			Prepare = bossButtonPrepare(3.5),
			NeedSetup = { "spy", "progression_spy", "boss_ui_invite_king" },
			Expect = { Remote = false, After = { "boss_king_panel_judging" } },
		},
		{
			Id = "boss_king_panel_closes",
			Path = "BossButton",
			Prepare = bossButtonPrepare(0.5),
			NeedSetup = { "spy", "progression_spy" },
			Expect = { Remote = false, After = { "boss_panel_closed" } },
		},
		{
			Id = "boss_cards_next_king",
			Path = "BossButton",
			Prepare = bossButtonPrepare(0.5),
			NeedSetup = { "spy", "progression_spy", "boss_ui_idle_next_king" },
			Expect = { Remote = false, After = { "boss_cards_next_king" } },
		},
		{
			Id = "boss_king_details",
			Path = "BossesPanel/Cards/Card_boss_king/Details",
			Prepare = bossPopup({}),
			NeedSetup = { "spy", "progression_spy" },
			Expect = { Remote = false, After = { "boss_king_details_open" } },
		},
		{
			Id = "boss_king_details_back",
			Path = "BossesPanel/BossDetails/Back",
			Prepare = BOSS_PREPARE,
			NeedSetup = { "spy", "progression_spy" },
			Expect = { Remote = false, After = { "boss_details_closed" } },
		},
		{
			Id = "boss_king_cards_closes",
			Path = "BossButton",
			Prepare = bossButtonPrepare(0.5),
			NeedSetup = { "spy", "progression_spy" },
			Expect = { Remote = false, After = { "boss_panel_closed" } },
		},
	}
do
	click.Gui = click.Path == "BossButton" and "RacerSecondColumn" or "RacerBossEvent" -- 4.42: as the mage's loop
	table.insert(UiSpec.Clicks, click)
end
table.insert(UiSpec.ServerSetup, {
	Id = "boss_ui_invite_king",
	When = "before the boss_king_button click (NeedSetup)",
	What = "As boss_ui_invite, with ReplicatedStorage attribute BossEventBoss = boss_king. 'restore' clears it.",
})
table.insert(UiSpec.ServerSetup, {
	Id = "boss_ui_idle_next_king",
	When = "before the boss_cards_next_king click (NeedSetup)",
	What = "As boss_ui_idle, with ReplicatedStorage BossEventNextBoss = boss_king. 'restore' clears it.",
})

-- The rewards popup and chests (docs/BOSS_EVENT_SPEC.md "Rewards", docs/RELIC_SPEC.md "Chests").
UiSpec.Guis.RacerBossRewards = {
	Source = "Client/BossRewardPopup",
	Buttons = { { Path = "Panel/Header/CloseButton", Does = "local" } },
}
-- The dodge prompt (Client/BossDodgeUi; docs/BOSS_EVENT_SPEC.md "Dodge bar"), shown only at an attack's moment: ui_boss_dodge judges it.
UiSpec.Guis.RacerBossDodge = {
	Source = "Client/BossDodgeUi",
	Buttons = { { Path = "DodgeBar/Bar", Does = "remote", Remote = "BossDodge", ClickCoverage = "ui_boss_dodge" } },
}
-- The rhythm circles (Client/BossOsuUi; BOSS_EVENT_SPEC "The Elf Mage"), shown only before a golem attack: ui_boss_osu judges them
-- (UiBossMage). 3 circles since the owner's 2026-11-11 easing.
UiSpec.Guis.RacerBossOsu = {
	Source = "Client/BossOsuUi",
	NonInteractiveParts = { "Timer", "Caption" },
	Buttons = {},
}
table.insert(UiSpec.ClientScripts, "BossOsuUi")
for k = 1, 3 do -- shown only around a golem attack, so "dynamic": ui_boss_osu counts them
	table.insert(
		UiSpec.Guis.RacerBossOsu.Buttons,
		{ Path = "Circle" .. k, Does = "remote", Remote = "BossOsu", Count = "dynamic", ClickCoverage = "ui_boss_osu" }
	)
end
-- How far the camera is from what it follows. A runner in a full run moves 24 studs/s (and BossWaitCamera.homeFrame carries the
-- camera with it), so the boss camera checks read this, not a world position. No subject: math.huge, which no home check accepts.
function UiSpec.CameraReach(camera)
	local subject = camera.CameraSubject
	local part = subject and (subject:IsA("Humanoid") and subject.RootPart or subject:IsA("BasePart") and subject)
	return part and (camera.CFrame.Position - part.Position).Magnitude or math.huge
end
-- A missing RollResult's reason: a full bag stops every roll (design doc 4.41), so a failure names it instead of only the silence.
function UiSpec.NoRollWhy(player, text)
	local why = text or "no Remotes.RollResult"
	if player:GetAttribute("BagFull") == true then
		why ..= (": bag full %s/%s, design doc 4.41"):format(
			tostring(player:GetAttribute("BagUsed")),
			tostring(player:GetAttribute("BagCap"))
		)
	end
	return why
end
UiSpec.RelicChest = {
	Watch = {}, -- what the chest open click's Prepare.Before saw of the reveal's chest: a press's After comes too late for its first moves
}
table.insert(UiSpec.ServerSetup, {
	Id = "relic_chest_states",
	When = "first after 'spy' in the relics_chest_tab click's NeedSetup",
	What = "As relic_states_bare, plus 2 relic_chest_raga and 1 relic_chest_adapted. 'restore' puts all of it back.",
})
table.insert(UiSpec.ServerSetup, {
	Id = "boss_rewards_open",
	When = "before the boss_rewards_close click (NeedSetup)",
	What = "One BossRewards message to this client: Defeated, both stages paid, Share 0.12. Display only, nothing is granted.",
})
table.insert(UiSpec.ServerSetup, {
	Id = "boss_phase2_*",
	When = "asked for by ui_boss_phase2 and ui_boss_rewards, one step at a time",
	What = "boss_phase2_stage:<stage>:<ends in s|none>:<scream ends in s|none>:<schedule start s ago|none>, the attributes only; "
		.. "boss_phase2_rewards:<outcome>:<damage>:<stage1>:<stage2>:<short>[:<share 0..1>], one BossRewards message "
		.. "(no share part: no Share in it; an optional 7th part sets the summary's Boss id). "
		.. "restore:boss_ui clears the attributes.",
})
do
	-- A reveal's chest image: on every frame from the press, where it stands.
	local function watchChest()
		local watch = UiSpec.RelicChest.Watch
		table.clear(watch)
		local gui = game:GetService("Players").LocalPlayer.PlayerGui
		local connection = game:GetService("RunService").Heartbeat:Connect(function()
			local reveal = gui:FindFirstChild("RacerSidekickReveal")
			local chest = reveal and reveal:FindFirstChild("Chest", true)
			if chest and chest:IsA("ImageLabel") and chest.Visible then
				local at = chest.AbsolutePosition
				watch.First = watch.First or at
				watch.Image = chest.Image
				watch.Samples = (watch.Samples or 0) + 1
				watch.Drift = math.max(watch.Drift or 0, (at - watch.First).Magnitude)
			end
		end)
		return function()
			connection:Disconnect()
		end
	end
	UiSpec.AddMenuChain({ "spy", "relic_chest_states" }, BAG_PANEL, {
		{ "relics_chest_tab", "RacerBackpack", "Panel/Tabs/RelicsTab", "chest_tiles" },
		{ "relics_chest_tile", "RacerBackpack", "Panel/Items/relic_chest_raga", "chest_menu" },
		{ "relics_chest_open", MENU, "Menu/Open", "chest_opening", { Before = watchChest } },
	})
	table.insert(UiSpec.Clicks, {
		Id = "relics_chest_reveal_close",
		Gui = "RacerSidekickReveal",
		Path = "Tap",
		Prepare = { KeepPanels = true, Showcase = false },
		Expect = { Remote = false, After = { "chest_reveal_closed" } },
	})
	-- The Bag keeps its last tab for the session: relics_chest_tab left it on Relics, and a UiTestRun in the same Play
	-- judges ui_backpack_characters backpack_opens_on_characters (UI audit A13). Back to Characters, as the tab loop ends.
	table.insert(UiSpec.Clicks, {
		Id = "relics_chest_back_to_characters",
		Gui = "RacerBackpack",
		Path = "Panel/Tabs/CharactersTab",
		Prepare = only(BAG_PANEL),
		Expect = { Panels = { [BAG_PANEL] = true }, Remote = false, After = { "backpack_characters_grid" } },
	})
	local rewardsPrepare = only()
	rewardsPrepare.RequireShown, rewardsPrepare.WaitSeconds = true, 0.5
	table.insert(UiSpec.Clicks, {
		Id = "boss_rewards_close",
		Gui = "RacerBossRewards",
		Path = "Panel/Header/CloseButton",
		Prepare = rewardsPrepare,
		NeedSetup = { "spy", "boss_rewards_open" },
		Expect = { Remote = false, After = { "boss_rewards_closed" } },
	})
end

-- Gojio's conversation at the boss gate (docs/BOSS_GUIDE_SPEC.md; UiBossGuide). A PanelSwitch panel: one at a time with the rest.
UiSpec.Guis.BossGuideUi = {
	Source = "Client/BossGuideUi",
	Panels = { "Panel" },
	Buttons = {
		{ Path = "Panel/CloseButton", Does = "close_panel", Panel = "BossGuideUi/Panel" },
		{ Path = "Panel/Next", Does = "local" },
	},
}
UiSpec.PanelSwitch.Names["BossGuideUi/Panel"] = "BossGuide"
UiSpec.Hitbox.PanelBodies["BossGuideUi/Panel"] = true
table.insert(CLOSED, "BossGuideUi/Panel")
for _, c in
	{
		{ "boss_guide_close", "Panel/CloseButton", false, "boss_guide_closed" },
		{ "boss_guide_next", "Panel/Next", true, "boss_guide_advanced" },
	}
do
	table.insert(UiSpec.Clicks, {
		Id = c[1],
		Gui = "BossGuideUi",
		Path = c[2],
		Prepare = only("BossGuideUi/Panel"),
		NeedSetup = { "spy" },
		Expect = { Panels = { ["BossGuideUi/Panel"] = c[3] }, Remote = false, After = { c[4] } },
	})
end

-- World awareness (docs/WORLD2_SPEC.md "World HUD", "Welcome"; UiWorld2 judges both). WorldHud/WorldLabel is display
-- only and placed from HudChrome's live rects, so it is not AlwaysOn (the viewport solver can not model it).
UiSpec.Guis.WorldHud = { Source = "Client/WorldHud", Buttons = {}, NonInteractive = true }
-- World2Welcome exists only in World 2 (Client/World2Welcome builds nothing in World 1), so it is declared there only.
-- Its Panel is an Active face over the IndexFrame chrome (PanelBodies). The harness dismisses the real arrival welcome
-- before a run (UiScenarios.DismissWelcome), as a player would; these clicks reopen it (Before) and press Close / OK.
if require(game:GetService("ReplicatedStorage").Shared.WorldConfig).Id == 2 then
	UiSpec.Guis.World2Welcome = {
		Source = "Client/World2Welcome",
		Buttons = { { Path = "Panel/CloseButton", Does = "local" }, { Path = "Panel/OK", Does = "local" } },
	}
	UiSpec.Hitbox.PanelBodies["World2Welcome/Panel"] = true
	local function openWelcome()
		local player = game:GetService("Players").LocalPlayer
		local gui = player.PlayerGui:FindFirstChild("World2Welcome")
		local before = player:GetAttribute("World2WelcomeShow")
		if gui then
			gui:SetAttribute("Done", nil) -- test seam (UiWorld2): shows again this session
		end
		player:SetAttribute("World2WelcomeShow", true)
		return function()
			player:SetAttribute("World2WelcomeShow", before)
		end
	end
	for _, c in { { "world2_welcome_close", "Panel/CloseButton" }, { "world2_welcome_ok", "Panel/OK" } } do
		local prepare = only()
		prepare.Before, prepare.WaitSeconds = openWelcome, 1 -- the 0.45 s unroll has finished
		table.insert(UiSpec.Clicks, {
			Id = c[1],
			Gui = "World2Welcome",
			Path = c[2],
			Prepare = prepare,
			Expect = { Remote = false, After = { "world2_welcome_closed" } },
		})
	end
end

-- UI audit 2026-11-29 (Client/UiTest/UiAuditUi): clicks judged by its After conditions.
-- U16: a refused BuyUpgrade (the progression_spy proxy answers false, "money") gives the tile its Active back.
table.insert(UiSpec.Clicks, {
	Id = "ui_upgrade_refused_tile_recovers",
	Gui = "RacerUpgrades",
	Path = "Panel/Canvas/TreeWorld/money_1",
	Prepare = only("RacerUpgrades/Panel"),
	NeedSetup = { "on_foot", "auto_roll_off", "progression_buyable", "spy", "progression_spy" },
	Expect = {
		Remote = { Name = "BuyUpgrade", Arg = "upgrade_id" },
		After = { "progression_not_optimistic", "upgrade_refused_tile_recovers" },
	},
})
-- U17: the Settings footer counts the shown tab's lines.
table.insert(UiSpec.Clicks, {
	Id = "ui_settings_footer_follows_tab",
	Gui = "RacerSettings",
	Path = "Panel/Face/Header/Face/CategoryTabs/ProfileTab",
	Prepare = only("RacerSettings/Panel"),
	Expect = {
		Panels = { ["RacerSettings/Panel"] = true },
		Remote = false,
		After = { "settings_profile_category", "settings_footer_follows_tab" },
	},
})

-- Lifecycle audit 2026-11-29 (Client/UiTest/LifecycleUiAuditTests, LC-11): its click, right after shop_redeem_invalid_code,
-- with the Shop prepared alone (only) plus the module's own Prepare fields.
do
	local click = table.clone(require(script.Parent:WaitForChild("LifecycleUiAuditTests")).Click)
	local prep = only("ShopUi/Backdrop")
	for key, value in click.Prepare do
		if key ~= "Open" then
			prep[key] = value
		end
	end
	click.Prepare = prep
	local at = #UiSpec.Clicks + 1
	for i, c in UiSpec.Clicks do
		if c.Id == "shop_redeem_invalid_code" then
			at = i + 1
		end
	end
	table.insert(UiSpec.Clicks, at, click)
end

-- Relay run, in-run client (design doc 4.57, docs/RELAY_SPEC.md 2 steps 3-5 and 6; Client/RelayRun). ScreenGui RelayRun,
-- display only: Banner (TextLabel Text, "LEG n of m — <name>") while the LocalPlayer's RelayState is "Running"; Flash
-- (a 1 s hand-off flash at each Handoff after the first, design doc 4.57 (a): display only, no pause); Result (the
-- card at the end: Title, Won, Banked). Spectators' cameras follow the runner whose Owner is RelayActive (4.12); no
-- ghost while RelayState is set (4.54). Judged by ui_relay_run / ui_relay_run_phone (UiRelayRun). Values **proposed**.
UiSpec.Guis.RelayRun = { Source = "Client/RelayRun", Buttons = {}, NonInteractive = true }
-- The hand-off flash's veil: its own ScreenGui under every other one (lead 2026-12-16, option A), full screen.
UiSpec.Guis.RelayFlash = { Source = "Client/RelayRun", Overlay = true, Buttons = {}, NonInteractive = true }
UiSpec.RelayRun = {
	Gui = "RelayRun",
	Module = "RelayRun", -- StarterPlayerScripts.Client.RelayRun: OnMessage(msg), FollowUserId(), Reset()
	Banner = "RelayRun/Banner",
	BannerText = "RelayRun/Banner/Text",
	Flash = "RelayRun/Flash", -- the HAND-OFF! text, at 0.4 height
	VeilGui = "RelayFlash", -- ScreenGui, DisplayOrder under every other ScreenGui in PlayerGui
	Veil = "RelayFlash/Veil",
	-- Studio-only seams to the real handlers: a fake NpcRace event / RunEvent (BindableEvents)
	LoserScreen = "LoserScreen", -- ScreenGui, Enabled while the loser recap shows
	RaceEventSeam = "LoserScreen/RaceEventTest",
	TeamToast = "TeamToast/Toast",
	RunEventSeam = "TeamToast/RunEventTest",
	ExhaustedPrefix = "TEAM EXHAUSTED",
	Result = "RelayRun/Result",
	ResultTitle = "RelayRun/Result/Title",
	ResultWon = "RelayRun/Result/Won",
	ResultBanked = "RelayRun/Result/Banked",
	BannerFormat = "LEG %d of %d — %s", -- RELAY_SPEC 2 step 3
	UnknownName = "Racer", -- a runner no longer in the server
	TitleWon = "RELAY COMPLETE", -- the last team exhausted
	TitleLost = "RELAY LOST", -- a track lost
	TitleFailed = "RELAY ENDED", -- Result.Failed: a track build failure, or no player could be seated (RELAY_SPEC 6) (lead 2026-12-16, proposed)
	TitleOut = "YOU'RE OUT", -- Result.Out: taken out (Stop, death or Leave) while the others run on (lead 2026-12-16)
	WonFormat = "Tracks won: %d",
	BankedFormat = "Banked: %s", -- HudFormat.MoneyText
	FlashSeconds = 1, -- design doc 4.57 (a)
	ResultSeconds = 6, -- s the card shows before it hides by itself (proposed)
	Grace = 0.5, -- s around the show and hide times
	TextFloor = 13, -- px on screen, design doc 4.42
	OutlineFloor = 16, -- px on screen: no outline under it (design doc 4.42)
	CameraFrames = 30, -- render frames for the camera to take or give back the runner
	FakeUserId = -99057, -- the fake other relay runner the scenario draws (no real player has a negative id)
	PhoneMaxHeight = 500,
}
---------------------------------------------------------------------------------------------------------------
-- Relay lobby (design doc 4.57; docs/RELAY_SPEC.md sections 6 and 7, all proposed; Client/RelayUi, Shared/RelayLook).
-- ScreenGui RelayUi: RelayPanel (Title, Close, Strip/Slot1..3 with Leg / Name / Mark, Friends/Friend_<userId> rows,
-- Empty, Start, Leave), InvitePanel (Title, Text, Accept, Decline), Toast (TextLabel, never Active), and the Studio test
-- seam RelayTest (Feed, Press; attributes Offline, Sent). The server drives it with Remotes.Relay messages (Kind
-- Invited / Lobby / Closed); the buttons answer with Remotes.Relay:FireServer("Invite", userId) / ("Respond", boolean) /
-- ("Start") / ("Leave"). The buttons need lobby state the fixtures can not make: ui_relay_lobby presses them through
-- the seam with sends logged, not fired.
UiSpec.Guis.RelayUi = {
	Source = "Client/RelayUi",
	NonInteractiveParts = { "Toast" },
	Panels = { "RelayPanel", "InvitePanel" },
	Buttons = {
		{
			Path = "RelayPanel/Close",
			Does = "close_panel",
			Panel = "RelayUi/RelayPanel",
			Text = "X",
			ClickCoverage = "ui_relay_lobby",
		},
		{
			Path = "RelayPanel/Friends/*",
			Does = "remote",
			Remote = "Relay",
			Args = "Invite, <that row's userId>",
			Count = "dynamic",
			ClickCoverage = "ui_relay_lobby",
		},
		{
			Path = "RelayPanel/Start",
			Does = "remote",
			Remote = "Relay",
			Args = "Start (lit only with a friend ready)",
			Text = "START",
			ClickCoverage = "ui_relay_lobby",
		},
		{
			Path = "RelayPanel/Leave",
			Does = "remote",
			Remote = "Relay",
			Args = "Leave",
			Text = "LEAVE",
			ClickCoverage = "ui_relay_lobby",
		},
		{
			Path = "InvitePanel/Accept",
			Does = "remote",
			Remote = "Relay",
			Args = "Respond, true",
			Text = "ACCEPT",
			ClickCoverage = "ui_relay_lobby",
		},
		{
			Path = "InvitePanel/Decline",
			Does = "remote",
			Remote = "Relay",
			Args = "Respond, false",
			Text = "DECLINE",
			ClickCoverage = "ui_relay_lobby",
		},
	},
}
for path, name in { ["RelayUi/RelayPanel"] = "Relay", ["RelayUi/InvitePanel"] = "RelayInvite" } do
	UiSpec.PanelSwitch.Names[path] = name
	table.insert(UiSpec.AllowOverlap, { path, "RacerHud/Money" })
end
table.insert(CLOSED, "RelayUi/RelayPanel")
table.insert(CLOSED, "RelayUi/InvitePanel")
-- RelayUi/Toast hides when any other panel opens, but stays over the Relay panel (a declined invite is shown to the host
-- in the open lobby, RELAY_SPEC 7): judged by ui_relay_lobby, so it is not in HiddenWhilePanelOpen ("any" would be wrong).
table.insert(UiSpec.ClientScripts, "RelayUi")
table.insert(UiSpec.Remotes, "Relay") -- Server/RelayService (RELAY_SPEC 6)

return UiSpec
