--!nonstrict
-- Layout model input for the UI tests (owned by ui-test-writer): the desktop / phone layout of every generated node of
-- the baked Racer UI, copied from the Bind() sections of src/client/RollToast/Ui/*.luau (themselves generated from
-- ui/specs/*.ui.json). Those modules switch every node to its Phone props when the camera viewport is at most
-- PHONE_MAX_HEIGHT px tall and scale each UIScale'd node by k (below), so the solver needs both variants to place the
-- UI at a viewport the Studio window is not at.
-- This is NOT a limit: it describes the implementation so other viewports can be simulated. ui_layout checks it
-- against the live properties on the current viewport (responsive_model_matches_live) and fails when the UI changes
-- without this file being regenerated (python3 over the Bind() sections; ui-test-writer does it).
-- Regenerated 2026-10-06 from the Racer UI (spec hashes RacerHud 20a92c4ea76e, RacerIndex ab7f1fe08591, RacerStats
-- 53ff23d7d9f8, RacerSettings f7eec9b472c5, RollShowcase 1039b947bbd9); RacerRebirth rows regenerated 2026-10-15
-- from the rebuilt panel (spec hash e3e844a47fa5; its Fill has no layout row: scale-only, the same at every
-- variant). RacerHud/Settings has a UIScale but no layout row: its UDim2 is the baked one at every viewport.
-- Regenerated 2026-10-26 (ui-test-writer) from the Bind() sections of RacerHud 8087703805de, RacerIndex 80e4155a1165,
-- RacerStats d5878e28e2b7, RacerSettings 7c95f76829b1, RacerRebirth be16091fd518, RollShowcase 461182e58416 and
-- Client/Ui/RacerUpgrades 5c3ab6a967ca (adds Level, RaceMap, RollControls, the Index tabs and the tree chrome).
-- Client/HudChrome's runtime layout (not generated) is modelled by hand below (Model.HudChrome).
-- The solver (UiScenarios simRect) uses a node's variant props from Nodes only at a viewport of the OTHER variant than
-- the live one (on the live variant it reads the live properties, so a live deviation still shows), and the generated
-- UIScale (ScaleAt) at every simulated viewport; hover / press UIScales (UiSpec.TransientScales) count as 1.

local Model = {}
-- Client/IndexAnimeStyle.Frame (design doc 4.42 "Wider panels"): every panel frame's size in design units.
local Skin = require(script.Parent.Parent:WaitForChild("AnimeSkin"))
local Units = Skin.Units

-- The generated fit(): phone = ViewportSize.Y <= PHONE_MAX_HEIGHT;
-- k = phone and clamp(Y / 390, 0.85, 1.15) or clamp(Y / 720, 0.6, 1.4); UIScale.Scale = k x the node's zoom.
Model.PHONE_MAX_HEIGHT = 500
Model.Desktop = { Ref = 720, Min = 0.6, Max = 1.4 }
Model.Phone = { Ref = 390, Min = 0.85, Max = 1.15 }

local generated = {
	Scales = {
		["RacerHud/Race"] = { Desktop = 1, Phone = 1 },
		["RacerHud/RaceMap"] = { Desktop = 1, Phone = 1 },
		["RacerHud/Navigation"] = { Desktop = 1, Phone = 1 },
		["RacerHud/Money"] = { Desktop = 1, Phone = 1 },
		["RacerHud/Level"] = { Desktop = 1, Phone = 1 },
		["RacerHud/Turbo"] = { Desktop = 1, Phone = 1 },
		["RacerHud/RollControls"] = { Desktop = 1, Phone = 1 },
		["RacerHud/Settings"] = { Desktop = 1, Phone = 1 },
		["RacerIndex/Panel"] = { Desktop = 1, Phone = 1 },
		["RacerStats/Panel"] = { Desktop = 1, Phone = 1 },
		["RacerSettings/Panel"] = { Desktop = 1, Phone = 1 },
		["RacerRebirth/Panel"] = { Desktop = 1, Phone = 1 },
		["RollShowcase/Card"] = { Desktop = 1, Phone = 1 },
		["RacerUpgrades/TreeTitle"] = { Desktop = 1, Phone = 1 },
		["RacerUpgrades/Close"] = { Desktop = 1, Phone = 1 },
		["RacerUpgrades/ZoomTools"] = { Desktop = 1, Phone = 1 },
		["RacerUpgrades/Details"] = { Desktop = 1, Phone = 1 },
		["RacerUpgrades/Balance"] = { Desktop = 1, Phone = 1 },
	},
	Nodes = {
		["RacerHud/Race"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 72),
				Size = UDim2.fromOffset(180, 48),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 72),
				Size = UDim2.fromOffset(160, 48),
				Visible = true,
			},
		},
		["RacerHud/Race/Face/RaceLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 24,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 20,
				Visible = true,
			},
		},
		["RacerHud/RaceMap"] = {
			Desktop = {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -112, 0, 68), -- clear of the Quests tile (UI audit A20)
				Size = UDim2.fromOffset(360, 260),
				Visible = false,
			},
			Phone = {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -74, 0, 64),
				Size = UDim2.fromOffset(250, 184),
				Visible = false,
			},
		},
		["RacerHud/RaceMap/RaceMapTitle"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 2),
				Size = UDim2.fromOffset(344, 22),
				TextSize = 16,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 2),
				Size = UDim2.fromOffset(234, 18),
				TextSize = 12,
				Visible = true,
			},
		},
		["RacerHud/RaceMap/RaceMapStatus"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 25),
				Size = UDim2.fromOffset(344, 18),
				TextSize = 14,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 25),
				Size = UDim2.fromOffset(234, 16),
				TextSize = 11,
				Visible = true,
			},
		},
		["RacerHud/RaceMap/RaceMapCanvas"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(10, 44),
				Size = UDim2.fromOffset(340, 196),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 38),
				Size = UDim2.fromOffset(234, 132),
				Visible = true,
			},
		},
		["RacerHud/RaceMap/RaceMapTime"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 236),
				Size = UDim2.fromOffset(124, 22),
				TextSize = 13,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 166),
				Size = UDim2.fromOffset(112, 16),
				TextSize = 10,
				Visible = true,
			},
		},
		["RacerHud/RaceMap/RaceMapPB"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(134, 236),
				Size = UDim2.fromOffset(124, 22),
				TextSize = 13,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(124, 166),
				Size = UDim2.fromOffset(118, 16),
				TextSize = 10,
				Visible = true,
			},
		},
		["RacerHud/Navigation"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 22, 0.45, 0),
				Size = UDim2.fromOffset(160, 226),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 12, 0.44, 0),
				Size = UDim2.fromOffset(118, 200),
				Visible = true,
			},
		},
		["RacerHud/Navigation/Index"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(160, 54),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(118, 48),
				Visible = true,
			},
		},
		["RacerHud/Navigation/Index/Face/IndexLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 27,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 23,
				Visible = true,
			},
		},
		["RacerHud/Navigation/Stats"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 84),
				Size = UDim2.fromOffset(160, 54),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 74),
				Size = UDim2.fromOffset(118, 48),
				Visible = true,
			},
		},
		["RacerHud/Navigation/Stats/Face/StatsLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 27,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 23,
				Visible = true,
			},
		},
		["RacerHud/Navigation/Rebirth"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 168),
				Size = UDim2.fromOffset(160, 54),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 148),
				Size = UDim2.fromOffset(118, 48),
				Visible = true,
			},
		},
		["RacerHud/Navigation/Rebirth/Face/RebirthLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 27,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 23,
				Visible = true,
			},
		},
		-- retired: RacerHud/Speed and its SpeedDial / SpeedIcon / SpeedValue (RacerUiController destroys it, design doc 4.13, owner 2026-11-01)
		["RacerHud/Money"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, 22, 1, -22),
				Size = UDim2.fromOffset(282, 120),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 1),
				Position = UDim2.new(0, 12, 1, -16),
				Size = UDim2.fromOffset(200, 92),
				Visible = true,
			},
		},
		["RacerHud/Money/MoneyIcon"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(90, 90),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(56, 56),
				Visible = true,
			},
		},
		-- retired: RacerHud/Money/MoneyPlate and RacerHud/Money/Unbanked (owner 2026-11-10, design doc 4.40; ui_hud
		-- checks they stay absent)
		["RacerHud/Money/MoneyValue"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(102, 31),
				Size = UDim2.fromOffset(180, 42),
				TextSize = 40,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(68, 17),
				Size = UDim2.fromOffset(132, 34),
				TextSize = 32,
				Visible = true,
			},
		},
		["RacerHud/Level"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -60),
				Size = UDim2.fromOffset(250, 32),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -52),
				Size = UDim2.fromOffset(200, 30),
				Visible = true,
			},
		},
		["RacerHud/Level/Face/LevelLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(250, 32),
				TextSize = 18,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(200, 30),
				TextSize = 16,
				Visible = true,
			},
		},
		["RacerHud/Turbo"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -22),
				Size = UDim2.fromOffset(250, 32),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -16),
				Size = UDim2.fromOffset(200, 30),
				Visible = true,
			},
		},
		["RacerHud/Turbo/Face/TurboLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(250, 32),
				TextSize = 20,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(200, 30),
				TextSize = 18,
				Visible = true,
			},
		},
		["RacerHud/RollControls"] = {
			Desktop = {
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, -22, 1, -22),
				Size = UDim2.fromOffset(220, 54),
				Visible = false,
			},
			Phone = {
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, -12, 1, -16),
				Size = UDim2.fromOffset(194, 48),
				Visible = false,
			},
		},
		["RacerHud/RollControls/RollView"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(104, 54),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(90, 48),
				Visible = true,
			},
		},
		["RacerHud/RollControls/RollView/Face/RollViewLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 25,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 22,
				Visible = true,
			},
		},
		["RacerHud/RollControls/AutoRoll"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(124, 0),
				Size = UDim2.fromOffset(96, 54),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(108, 0),
				Size = UDim2.fromOffset(86, 48),
				Visible = true,
			},
		},
		["RacerHud/RollControls/AutoRoll/Face/AutoRollLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 23,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 20,
				Visible = true,
			},
		},
		["RacerIndex/Panel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.55, 0.52),
				Size = UDim2.fromOffset(780, 524),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.62, 0.56),
				Size = UDim2.fromOffset(500, 280),
				Visible = true,
			},
		},
		["RacerIndex/Panel/Face/Header"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 12),
				Size = UDim2.fromOffset(756, 64),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 8),
				Size = UDim2.fromOffset(484, 48),
				Visible = true,
			},
		},
		["RacerIndex/Panel/Face/Header/Face/CharactersTab"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(18, 8),
				Size = UDim2.fromOffset(190, 48),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 0),
				Size = UDim2.fromOffset(140, 48),
				Visible = true,
			},
		},
		["RacerIndex/Panel/Face/Header/Face/CharactersTab/Face/CharactersTabLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 25,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 22,
				Visible = true,
			},
		},
		["RacerIndex/Panel/Face/Header/Face/ConsumablesTab"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(228, 8),
				Size = UDim2.fromOffset(270, 48),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(168, 0),
				Size = UDim2.fromOffset(214, 48),
				Visible = true,
			},
		},
		["RacerIndex/Panel/Face/Header/Face/ConsumablesTab/Face/ConsumablesTabLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 23,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 20,
				Visible = true,
			},
		},
		["RacerIndex/Panel/Face/Header/Face/Close"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(692, 6),
				Size = UDim2.fromOffset(52, 52),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(428, 0),
				Size = UDim2.fromOffset(48, 48),
				Visible = true,
			},
		},
		["RacerIndex/Panel/Face/Header/Face/Close/Face/CloseLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 26,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 24,
				Visible = true,
			},
		},
		["RacerIndex/Panel/Face/IndexProgress"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(16, 92),
				Size = UDim2.fromOffset(748, 26),
				TextSize = 21,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 72),
				Size = UDim2.fromOffset(476, 22),
				TextSize = 18,
				Visible = true,
			},
		},
		["RacerIndex/Panel/Face/GridHost"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(16, 134),
				Size = UDim2.fromOffset(748, 374),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 100),
				Size = UDim2.fromOffset(476, 168),
				Visible = true,
			},
		},
		["RacerIndex/Panel/Face/ConsumablesHost"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(16, 134),
				Size = UDim2.fromOffset(748, 374),
				Visible = false,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 100),
				Size = UDim2.fromOffset(476, 168),
				Visible = false,
			},
		},
		["RacerStats/Panel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.55, 0.52),
				Size = UDim2.fromOffset(680, 472),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.62, 0.56),
				Size = UDim2.fromOffset(500, 280),
				Visible = true,
			},
		},
		["RacerStats/Panel/Face/Header"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 12),
				Size = UDim2.fromOffset(656, 64),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 8),
				Size = UDim2.fromOffset(484, 48),
				Visible = true,
			},
		},
		["RacerStats/Panel/Face/Header/Face/Title"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 0),
				Size = UDim2.fromOffset(230, 64),
				TextSize = 34,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 0),
				Size = UDim2.fromOffset(200, 48),
				TextSize = 25,
				Visible = true,
			},
		},
		["RacerStats/Panel/Face/Header/Face/Close"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(592, 6),
				Size = UDim2.fromOffset(52, 52),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(428, 0),
				Size = UDim2.fromOffset(48, 48),
				Visible = true,
			},
		},
		["RacerStats/Panel/Face/Header/Face/Close/Face/CloseLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 26,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 24,
				Visible = true,
			},
		},
		["RacerStats/Panel/Face/Header/Face/Points"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(258, 20),
				Size = UDim2.fromOffset(310, 26),
				TextSize = 22,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(220, 15),
				Size = UDim2.fromOffset(184, 22),
				TextSize = 18,
				Visible = true,
			},
		},
		["RacerStats/Panel/Face/StatsHost"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(16, 98),
				Size = UDim2.fromOffset(648, 358),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 76),
				Size = UDim2.fromOffset(476, 192),
				Visible = true,
			},
		},
		["RacerSettings/Panel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.55, 0.52),
				Size = UDim2.fromOffset(600, 440), -- +1 row (78) for TrackCameraRow
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.62, 0.56),
				Size = UDim2.fromOffset(500, 348), -- +1 row (68) for TrackCameraRow
				Visible = true,
			},
		},
		["RacerSettings/Panel/Face/Header"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 12),
				Size = UDim2.fromOffset(576, 64),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 8),
				Size = UDim2.fromOffset(484, 48),
				Visible = true,
			},
		},
		["RacerSettings/Panel/Face/Header/Face/Title"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 0),
				Size = UDim2.fromOffset(470, 64),
				TextSize = 34,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 0),
				Size = UDim2.fromOffset(382, 48),
				TextSize = 25,
				Visible = true,
			},
		},
		["RacerSettings/Panel/Face/Header/Face/Close"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(512, 6),
				Size = UDim2.fromOffset(52, 52),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(428, 0),
				Size = UDim2.fromOffset(48, 48),
				Visible = true,
			},
		},
		["RacerSettings/Panel/Face/Header/Face/Close/Face/CloseLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 26,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 24,
				Visible = true,
			},
		},
		["RacerSettings/Panel/Face/SoundRow"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(16, 100),
				Size = UDim2.fromOffset(568, 60),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 74),
				Size = UDim2.fromOffset(476, 50),
				Visible = true,
			},
		},
		["RacerSettings/Panel/Face/SoundRow/Face/SoundName"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 0),
				Size = UDim2.fromOffset(400, 60),
				TextSize = 25,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 0),
				Size = UDim2.fromOffset(338, 50),
				TextSize = 20,
				Visible = true,
			},
		},
		["RacerSettings/Panel/Face/SoundRow/Face/SoundToggle"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(436, 6),
				Size = UDim2.fromOffset(116, 48),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(356, 1),
				Size = UDim2.fromOffset(108, 48),
				Visible = true,
			},
		},
		["RacerSettings/Panel/Face/SoundRow/Face/SoundToggle/Face/SoundToggleLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 23,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 21,
				Visible = true,
			},
		},
		["RacerSettings/Panel/Face/EffectsRow"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(16, 178),
				Size = UDim2.fromOffset(568, 60),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 142),
				Size = UDim2.fromOffset(476, 50),
				Visible = true,
			},
		},
		["RacerSettings/Panel/Face/EffectsRow/Face/EffectsName"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 0),
				Size = UDim2.fromOffset(400, 60),
				TextSize = 25,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 0),
				Size = UDim2.fromOffset(338, 50),
				TextSize = 20,
				Visible = true,
			},
		},
		["RacerSettings/Panel/Face/EffectsRow/Face/EffectsToggle"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(436, 6),
				Size = UDim2.fromOffset(116, 48),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(356, 1),
				Size = UDim2.fromOffset(108, 48),
				Visible = true,
			},
		},
		["RacerSettings/Panel/Face/EffectsRow/Face/EffectsToggle/Face/EffectsToggleLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 23,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 21,
				Visible = true,
			},
		},
		["RacerSettings/Panel/Face/AutoRow"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(16, 256),
				Size = UDim2.fromOffset(568, 60),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 210),
				Size = UDim2.fromOffset(476, 50),
				Visible = true,
			},
		},
		["RacerSettings/Panel/Face/AutoRow/Face/AutoName"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 0),
				Size = UDim2.fromOffset(400, 60),
				TextSize = 25,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 0),
				Size = UDim2.fromOffset(338, 50),
				TextSize = 20,
				Visible = true,
			},
		},
		["RacerSettings/Panel/Face/AutoRow/Face/AutoToggle"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(436, 6),
				Size = UDim2.fromOffset(116, 48),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(356, 1),
				Size = UDim2.fromOffset(108, 48),
				Visible = true,
			},
		},
		["RacerSettings/Panel/Face/AutoRow/Face/AutoToggle/Face/AutoToggleLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 23,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 21,
				Visible = true,
			},
		},
		["RacerRebirth/Panel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.55, 0.52),
				Size = UDim2.fromOffset(600, 414),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.62, 0.56),
				Size = UDim2.fromOffset(500, 276),
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Header"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 12),
				Size = UDim2.fromOffset(576, 64),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 8),
				Size = UDim2.fromOffset(484, 48),
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Header/Face/Title"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 0),
				Size = UDim2.fromOffset(470, 64),
				TextSize = 34,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 0),
				Size = UDim2.fromOffset(382, 48),
				TextSize = 25,
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Header/Face/Close"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(512, 6),
				Size = UDim2.fromOffset(52, 52),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(428, 0),
				Size = UDim2.fromOffset(48, 48),
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Header/Face/Close/Face/CloseLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 26,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 24,
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Warning"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 84),
				Size = UDim2.fromOffset(576, 82),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 58),
				Size = UDim2.fromOffset(484, 50),
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Warning/WarningTitle"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(576, 30),
				TextSize = 28,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(484, 20),
				TextSize = 18,
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Warning/WarningText"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 32),
				Size = UDim2.fromOffset(576, 48),
				TextSize = 19,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 20),
				Size = UDim2.fromOffset(484, 30),
				TextSize = 12,
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Rewards"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 170),
				Size = UDim2.fromOffset(576, 148),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 110),
				Size = UDim2.fromOffset(484, 100),
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Rewards/RewardsTitle"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(576, 30),
				TextSize = 26,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(484, 20),
				TextSize = 16,
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Rewards/LuckReward"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 34),
				Size = UDim2.fromOffset(176, 112),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 22),
				Size = UDim2.fromOffset(150, 76),
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Rewards/LuckReward/Face/LuckRewardIcon"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 8),
				Size = UDim2.fromOffset(62, 62),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 4),
				Size = UDim2.fromOffset(40, 40),
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Rewards/LuckReward/Face/LuckRewardCaption"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(6, 76),
				Size = UDim2.fromOffset(164, 28),
				TextSize = 18,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(4, 48),
				Size = UDim2.fromOffset(142, 22),
				TextSize = 14,
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Rewards/SpeedReward"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(200, 34),
				Size = UDim2.fromOffset(176, 112),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(167, 22),
				Size = UDim2.fromOffset(150, 76),
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Rewards/SpeedReward/Face/SpeedRewardIcon"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 8),
				Size = UDim2.fromOffset(62, 62),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 4),
				Size = UDim2.fromOffset(40, 40),
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Rewards/SpeedReward/Face/SpeedRewardCaption"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(6, 76),
				Size = UDim2.fromOffset(164, 28),
				TextSize = 18,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(4, 48),
				Size = UDim2.fromOffset(142, 22),
				TextSize = 14,
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Rewards/PointReward"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(388, 34),
				Size = UDim2.fromOffset(176, 112),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(326, 22),
				Size = UDim2.fromOffset(150, 76),
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Rewards/PointReward/Face/PointRewardIcon"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 8),
				Size = UDim2.fromOffset(62, 62),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 4),
				Size = UDim2.fromOffset(40, 40),
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Rewards/PointReward/Face/PointRewardCaption"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(6, 76),
				Size = UDim2.fromOffset(164, 28),
				TextSize = 18,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(4, 48),
				Size = UDim2.fromOffset(142, 22),
				TextSize = 14,
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Requirements"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 324),
				Size = UDim2.fromOffset(376, 80),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 212),
				Size = UDim2.fromOffset(304, 58),
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Requirements/RequirementsTitle"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(376, 28),
				TextSize = 24,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(304, 18),
				TextSize = 15,
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Requirements/Bar"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 36),
				Size = UDim2.fromOffset(360, 40),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 22),
				Size = UDim2.fromOffset(300, 34),
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/Requirements/Bar/Face/BarText"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(360, 40),
				TextSize = 20,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(300, 34),
				TextSize = 16,
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/RebirthButton"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(400, 356),
				Size = UDim2.fromOffset(176, 48),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(320, 232),
				Size = UDim2.fromOffset(172, 38),
				Visible = true,
			},
		},
		["RacerRebirth/Panel/Face/RebirthButton/Face/RebirthButtonLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 24,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 20,
				Visible = true,
			},
		},
		["RollShowcase/Card"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.46),
				Size = UDim2.fromOffset(760, 320),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.46),
				Size = UDim2.fromOffset(540, 224),
				Visible = true,
			},
		},
		["RollShowcase/Card/CardBody"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(760, 320),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromOffset(540, 224),
				Visible = true,
			},
		},
		["RollShowcase/Card/CardBody/Face/RollHeader"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 12),
				Size = UDim2.fromOffset(736, 54),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(10, 10),
				Size = UDim2.fromOffset(520, 44),
				Visible = true,
			},
		},
		["RollShowcase/Card/CardBody/Face/RollHeader/Face/RollTitle"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 5),
				Size = UDim2.fromOffset(330, 44),
				TextSize = 28,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 2),
				Size = UDim2.fromOffset(280, 38),
				TextSize = 24,
				Visible = true,
			},
		},
		["RollShowcase/Card/CardBody/Face/PreviewRunner"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(18, 84),
				Size = UDim2.fromOffset(300, 220),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(8, 68),
				Size = UDim2.fromOffset(220, 144),
				Visible = true,
			},
		},
		["RollShowcase/Card/CardBody/Face/ResultName"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(334, 88),
				Size = UDim2.fromOffset(406, 46),
				TextSize = 32,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(236, 72),
				Size = UDim2.fromOffset(294, 30),
				TextSize = 26,
				Visible = true,
			},
		},
		["RollShowcase/Card/CardBody/Face/ResultSpeed"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(334, 150),
				Size = UDim2.fromOffset(406, 32),
				TextSize = 23,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(236, 112),
				Size = UDim2.fromOffset(294, 26),
				TextSize = 18,
				Visible = true,
			},
		},
		["RollShowcase/Card/CardBody/Face/ResultRarity"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(334, 198),
				Size = UDim2.fromOffset(406, 32),
				TextSize = 25,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(236, 150),
				Size = UDim2.fromOffset(294, 26),
				TextSize = 20,
				Visible = true,
			},
		},
		["RollShowcase/Card/CardBody/Face/ResultOdds"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(334, 242),
				Size = UDim2.fromOffset(406, 26),
				TextSize = 19,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(236, 184),
				Size = UDim2.fromOffset(294, 24),
				TextSize = 17,
				Visible = true,
			},
		},
		["RacerUpgrades/TreeTitle"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 68),
				Size = UDim2.fromOffset(250, 38),
				TextSize = 28,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0.5, 0),
				Position = UDim2.new(0.5, 0, 0, 62),
				Size = UDim2.fromOffset(200, 30),
				TextSize = 22,
				Visible = true,
			},
		},
		["RacerUpgrades/Close"] = {
			Desktop = {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -22, 0, 72),
				Size = UDim2.fromOffset(52, 52),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -12, 0, 64),
				Size = UDim2.fromOffset(48, 48),
				Visible = true,
			},
		},
		["RacerUpgrades/Close/Face/CloseLabel"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 32,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(0, 0),
				Size = UDim2.fromScale(1, 1),
				TextSize = 28,
				Visible = true,
			},
		},
		["RacerUpgrades/ZoomTools"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.new(0, 22, 0.46, 0),
				Size = UDim2.fromOffset(120, 132),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.new(0, 12, 0.4, 0),
				Size = UDim2.fromOffset(120, 132),
				Visible = true,
			},
		},
		["RacerUpgrades/Details"] = {
			Desktop = {
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, -24, 1, -92),
				Size = UDim2.fromOffset(280, 146),
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, -12, 1, -78),
				Size = UDim2.fromOffset(220, 122),
				Visible = true,
			},
		},
		["RacerUpgrades/Details/Face/DetailTitle"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 12),
				Size = UDim2.new(1, -24, 0, 30),
				TextSize = 21,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 12),
				Size = UDim2.new(1, -24, 0, 24),
				TextSize = 16,
				Visible = true,
			},
		},
		["RacerUpgrades/Details/Face/DetailBonus"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 52),
				Size = UDim2.new(1, -24, 0, 26),
				TextSize = 17,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 46),
				Size = UDim2.new(1, -24, 0, 22),
				TextSize = 14,
				Visible = true,
			},
		},
		["RacerUpgrades/Details/Face/DetailStatus"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 96),
				Size = UDim2.new(1, -24, 0, 28),
				TextSize = 19,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0, 0),
				Position = UDim2.fromOffset(12, 82),
				Size = UDim2.new(1, -24, 0, 24),
				TextSize = 15,
				Visible = true,
			},
		},
		["RacerUpgrades/Balance"] = {
			Desktop = {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -22),
				Size = UDim2.fromOffset(260, 42),
				TextSize = 28,
				Visible = true,
			},
			Phone = {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -14),
				Size = UDim2.fromOffset(200, 34),
				TextSize = 22,
				Visible = true,
			},
		},
	},
}

-- UIScale (named "UIScale", the generated one) on each node: zoom per variant
Model.Scales = generated.Scales
-- Layout props per variant (AnchorPoint, Position, Size, TextSize, Visible when present)
Model.Nodes = generated.Nodes

-- Runtime changes the scripts make on top of the generated layout:
-- retired: the Speed group centring (DynamicX) and Model.SpeedRule / SpeedGroup (design doc 4.13, owner 2026-11-01)

-- The generated per-height k of a zoom-1 node (the generated fit(), also used by RacerUiController.fitPanels).
function Model.K(viewport)
	local fit = viewport.Y <= Model.PHONE_MAX_HEIGHT and Model.Phone or Model.Desktop
	return math.clamp(viewport.Y / fit.Ref, fit.Min, fit.Max)
end

-- RacerUiController.fitPanels, every Heartbeat, for each Racer panel's outer Frame. Since the PanelBand merge it reads
-- Client/PanelBand.Rect (docs/HUD_LAYOUT_SPEC.md sections 1 and 6: below the Race button, above the TURBO LUCK bar
-- and the Money read-out, between the left grid and the Shop column), the same band as the Shop / Market:
--   band = { left, top, right, bottom } (UiShopMarket.Band, screen pixels, inset included),
--   width = right - left, height = bottom - top;
--   its UIScale = max(MinScale, min(k, width / Size.X.Offset, height / Size.Y.Offset)) (Size = generated variant size);
--   AnchorPoint (0.5, 0.5), Position UDim2.fromOffset((left + right) / 2, top + height / 2).
Model.RacerPanels = {
	Paths = { "RacerIndex/Panel", "RacerStats/Panel", "RacerSettings/Panel", "RacerRebirth/Panel" },
	Gap = 8,
	MinScale = 0.3,
}
function Model.IsRacerPanel(path)
	return table.find(Model.RacerPanels.Paths, path) ~= nil
end
-- The Navigation column's right edge as RacerUiController.fitPanels and ProgressionUi read it: Navigation's own rect
-- and the rects of its GuiObject descendants with Visible = true (the descendant's own flag, as the game reads it).
-- navigation = rect, parts = { rect, ... } (may be nil or empty).
function Model.ColumnRight(navigation, parts)
	local right = navigation.x + navigation.w
	for _, r in parts or {} do
		right = math.max(right, r.x + r.w)
	end
	return right
end

-- The panel frame's width and height in design units at a viewport (AnimeSkin.Units: 1200 x 620, phone 650 x 420).
-- path (optional): a panel whose IndexFrame asks for a taller desktop frame (AnimeSkin.IndexFrame parts.H).
Model.FrameHeights = {
	["RacerBackpack/Panel"] = 670, -- design doc 4.46 Items: 50 taller (Client/BackpackUi PanelFrame.Attach FrameH)
}
function Model.FrameSize(viewport, path)
	if Model.VariantOf(viewport) == "Phone" then
		return Units.PhoneW, Units.PhoneH
	end
	return Units.W, path and Model.FrameHeights[path] or Units.H
end

-- band = { left, top, right, bottom } (UiShopMarket.Band). The panel's Size is the frame's (IndexAnimeStyle layout and
-- RacerUiController indexFrame set it to AnimeSkin.Units at runtime, not the generated variant Size).
-- Returns { AnchorPoint, Position, Size, Scale, Band = { top, bottom, side } }.
function Model.RacerPanelFit(viewport, band)
	local left, top, right, bottom = band[1], band[2], band[3], band[4]
	local width, height = right - left, bottom - top
	local frameW, frameH = Model.FrameSize(viewport)
	local size = UDim2.fromOffset(frameW, frameH)
	local scale = math.max(Model.RacerPanels.MinScale, math.min(Model.K(viewport), width / frameW, height / frameH))
	return {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset((left + right) / 2, top + height / 2),
		Size = size,
		Scale = scale,
		Band = { top = top, bottom = bottom, side = left },
	}
end
-- The runtime layouts that replace the generated rects inside these panels, for a viewport the window is not at. They
-- read the camera (phone or not) and the panel's resting scale, so the live properties only describe the live window,
-- and the generated phone rows (Nodes) are the authored ones those layouts overwrite. Ported from:
--   RacerIndex: Client/IndexAnimeStyle layout(); RacerStats / RacerSettings / RacerRebirth: RollToast/RacerUiController
--   indexFrame() and its three content functions; DailyBoosts (Daily view): Client/QuestAnimeStyle layout() and
--   BoostDailyUi placeDaily / placeCard.
-- RuntimeLayout(frame, input) -> { [instance] = { Position, Size, AnchorPoint, Padding } } or nil for any other frame.
-- input.Small: the phone layout; input.Scale: the Racer panel's resting UIScale (BaseScale, 0.01 steps), or the Daily
-- modal's k (its px / frame units). ui_layout checks it against the live properties (runtime_model_matches_live_*).
local function find(root, rel)
	local node = root
	for _, name in string.split(rel, "/") do
		node = node and node:FindFirstChild(name)
	end
	return node
end
local function placeProps(x, y, w, h)
	return { AnchorPoint = Vector2.zero, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h) }
end
local TOKEN, SPACE = Skin.Size, Skin.Space
local RUNTIME = {}
-- RacerUiController's TEXT_FLOOR (design doc 4.42) and floorBox: a text box's height in units that holds 13 px (2 to
-- spare) at the panel's resting scale, grown about its middle.
local TEXT_FLOOR = 13
local function floorBox(scale, y, h)
	local need = math.ceil((TEXT_FLOOR + 2) / scale)
	if h >= need then
		return y, h
	end
	return y - math.floor((need - h) / 2), need
end
local function racerChrome(out, frame, small, units)
	local W, H = small and Units.PhoneW or Units.W, small and Units.PhoneH or Units.H
	local g = { W = W, H = H, Tabs = small and 90 or 98, Top = small and 144 or 164, u = units }
	g.Height = H - g.Top - 82
	local function put(rel, props)
		local node = find(frame, rel)
		if node then
			out[node] = props
		end
		return node
	end
	g.put = put
	-- 4.46 header (RacerUiController indexFrame, as AnimeSkin.IndexFrame): band 0 to 98, logo, title, seal close, rule
	put("Face/Header", placeProps(0, 0, W, 98))
	put("Face/Header/Face/Title", {
		AnchorPoint = Vector2.zero,
		Position = UDim2.fromOffset(108, 12),
		Size = UDim2.new(1, -228, 0, 72),
	})
	put("Face/Header/Face/AnimeLogo", placeProps(28, 14, 70, 70))
	put("Face/Header/Face/Close", {
		AnchorPoint = Vector2.zero,
		Position = UDim2.new(1, -92, 0, 16),
		Size = UDim2.fromOffset(64, 64),
	})
	put("Face/HeaderRule", {
		AnchorPoint = Vector2.zero,
		Position = UDim2.fromOffset(28, 90),
		Size = UDim2.new(1, -56, 0, 3),
	})
	function g.tabsRow(rel)
		local strip = put(rel, placeProps(56, g.Tabs, W - 112, 40))
		-- two tabs; three share the row in thirds (the Rebirth strip's ASCEND tab, ASCENSION_SPEC 9.1)
		local shown = 0
		for _, tab in strip and strip:GetChildren() or {} do
			if tab:IsA("TextButton") and tab.Visible then
				shown += 1
			end
		end
		-- the strip less the list's gaps, shared (RacerUiController tabsRow); two tabs: (W - 120) / 2 as before
		local n = math.max(2, shown)
		local list = strip and strip:FindFirstChildOfClass("UIListLayout")
		local padding = list and list.Padding.Offset or 8
		local width = math.min(300, math.floor((W - 112 - (n - 1) * padding) / n))
		for _, tab in strip and strip:GetChildren() or {} do
			if tab:IsA("TextButton") then
				out[tab] = { Size = UDim2.fromOffset(width, 40) }
				local badge = tab:FindFirstChild("Badge")
				if badge then
					out[badge] = { Size = UDim2.fromOffset(units(24), units(24)) }
				end
			end
		end
	end
	-- The count line and its lacquer FooterPlate sibling, centred on it (its width follows the text: place only). The
	-- line grows about its middle to hold 13 px at the panel's scale (RacerUiController floorBox, fix-hud-3).
	function g.footer(rel, scale)
		local x, w = math.floor(W * 303 / 920), math.floor(W * 312 / 920)
		local y, h = floorBox(scale, H - 60, 28)
		local line = put(rel, placeProps(x, y, w, h))
		local plate = line and line.Parent:FindFirstChild("FooterPlate")
		if plate then
			out[plate] = { Position = UDim2.fromOffset(x + w / 2, y + h / 2) }
		end
	end
	return g
end
local function racerUnits(small, baseScale)
	return function(px)
		local onScreen = small and math.floor(px * 0.75 + 0.5) or px -- AnimeSkin.Px (PHONE_SCALE)
		return math.floor(onScreen / baseScale + 0.5)
	end
end
RUNTIME["RacerIndex/Panel"] = function(out, frame, input)
	local small = input.Small
	local w, h = small and Units.PhoneW or Units.W, small and Units.PhoneH or Units.H
	local function put(rel, position, size)
		local node = find(frame, rel)
		if node then
			out[node] = { Position = position, Size = size }
		end
	end
	put("Face/Header", UDim2.fromOffset(56, small and 90 or 98), UDim2.fromOffset(w - 112, 44))
	local width = (w - 136) / 4
	for i, name in { "CharactersTab", "EnemiesTab", "SidekicksTab", "RelicsTab" } do
		put("Face/Header/Face/" .. name, UDim2.fromOffset((i - 1) * (width + 8), 0), UDim2.fromOffset(width, 40))
	end
	-- 4.46: the seal close, 64 x 64 at the frame's (w - 92, 16), in the tab band's coordinates (IndexAnimeStyle.Apply)
	put("Face/Header/Face/Close", UDim2.fromOffset(w - 148, 16 - (small and 90 or 98)), UDim2.fromOffset(64, 64))
	local top = small and 144 or 164
	put("Face/GridHost", UDim2.fromOffset(56, top), UDim2.fromOffset(w - 112, h - top - 82))
	put("Face/IndexProgress", UDim2.fromOffset(w * 303 / 920, h - 60), UDim2.fromOffset(w * 312 / 920, 28))
	-- 4.46: GridPlate and ProgressPlate are gone; the lacquer FooterPlate centres on the count line (its width follows
	-- the text, so only its place is modelled)
	local plate = find(frame, "Face/FooterPlate")
	if plate then
		out[plate] = { Position = UDim2.fromOffset(w * 303 / 920 + w * 156 / 920, h - 60 + 14) }
	end
end
RUNTIME["RacerStats/Panel"] = function(out, frame, input)
	local u = racerUnits(input.Small, input.Scale)
	local g = racerChrome(out, frame, input.Small, u)
	g.tabsRow("Face/Header/Face/RebirthTabs")
	local width = g.W - 112
	g.put("Face/StatsHost", placeProps(56, g.Top, width, g.Height))
	g.footer("Face/Header/Face/Points", input.Scale)
	local list = find(frame, "Face/StatsHost/Rows")
	local rows = {}
	for _, row in list and list:GetChildren() or {} do
		if row:IsA("GuiObject") then
			table.insert(rows, row)
		end
	end
	if #rows == 0 then
		return
	end
	local gap, inner = u(SPACE.Gap), u(SPACE.Inner)
	local listLayout = list:FindFirstChildOfClass("UIListLayout")
	if listLayout then
		out[listLayout] = { Padding = UDim.new(0, gap) }
	end
	local rowH = math.floor((g.Height - gap * (#rows - 1)) / #rows)
	local pad, lineGap, barH = inner, u(4), u(6)
	local textH = rowH - 2 * pad - 2 * lineGap - barH
	-- rows grow to hold 13 px lines (RacerUiController, fix-hud-3)
	local lineMin = math.ceil((TEXT_FLOOR + 2) / input.Scale)
	local nameH = math.max(math.floor(textH * 0.55), lineMin)
	local lineH = math.max(textH - math.floor(textH * 0.55), lineMin)
	rowH = math.max(rowH, 2 * pad + 2 * lineGap + barH + nameH + lineH)
	local slant = u(24)
	local artSize = rowH - 2 * pad
	local plusSize = math.min(u(SPACE.Button), rowH - 2 * inner)
	local x = slant + artSize + pad
	local areaW = width - x - slant - plusSize - pad
	local descW = math.floor(areaW * 0.5)
	for _, row in rows do
		out[row] = { Size = UDim2.new(1, 0, 0, rowH) }
		local function put(name, props)
			local node = row:FindFirstChild(name)
			if node then
				out[node] = props
			end
		end
		put("Art", placeProps(slant, pad, artSize, artSize))
		put("Plus", {
			AnchorPoint = Vector2.zero,
			Position = UDim2.new(1, -(plusSize + slant), 0, math.floor((rowH - plusSize) / 2)),
			Size = UDim2.fromOffset(plusSize, plusSize),
		})
		put("StatName", placeProps(x, pad, areaW, nameH))
		put("Description", placeProps(x, pad + nameH + lineGap, descW, lineH))
		put("Value", placeProps(x + descW, pad + nameH + lineGap, areaW - descW, lineH))
		put("Accent", placeProps(x, pad + nameH + lineGap + lineH + lineGap, areaW, barH))
	end
end
RUNTIME["RacerSettings/Panel"] = function(out, frame, input)
	local u = racerUnits(input.Small, input.Scale)
	local g = racerChrome(out, frame, input.Small, u)
	g.tabsRow("Face/Header/Face/CategoryTabs")
	local left, width = 56 + u(SPACE.Inset), g.W - 112 - 2 * u(SPACE.Inset)
	-- SETTINGS and AUDIO rows (design doc 4.58, HUD_LAYOUT_SPEC 4: SOUND moved to AUDIO); both share the longer list's
	-- row height. A slider takes 55 % of the row, the ROLL SOUNDS pill two switch widths, a switch one.
	local lists = {
		{ "Effects", "Auto", "TrackCamera", "Ghost", "AutoSell" }, -- + GHOST (design doc 4.54)
		{ "Sound", "Master", "Music", "Sfx", "Ambience", "RollSounds" },
	}
	local most = math.max(#lists[1], #lists[2])
	local gap = u(SPACE.Gap)
	local rowH = math.floor((g.Height - (most - 1) * gap) / most)
	local toggleH = math.min(u(SPACE.ButtonSmall), rowH - u(SPACE.Inner))
	local toggleW = 2 * toggleH
	local slant = math.floor(rowH / 2) + u(SPACE.Inner)
	local SLIDERS = { Master = true, Music = true, Sfx = true, Ambience = true }
	for _, keys in lists do
		for i, key in keys do
			local row = key .. "Row"
			local controlW = if SLIDERS[key]
				then math.floor(width * 0.55)
				elseif key == "RollSounds" then 2 * toggleW + u(SPACE.Inner)
				else toggleW
			g.put("Face/" .. row, placeProps(left, g.Top + (i - 1) * (rowH + gap), width, rowH))
			g.put(
				"Face/" .. row .. "/Face/" .. key .. "Name",
				placeProps(slant, 0, width - 2 * slant - controlW - u(SPACE.Inner), rowH)
			)
			if not SLIDERS[key] and key ~= "RollSounds" then
				g.put(
					"Face/" .. row .. "/Face/" .. key .. "Toggle",
					placeProps(width - slant - toggleW, math.floor((rowH - toggleH) / 2), toggleW, toggleH)
				)
			end
		end
	end
	g.footer("Face/AnimeFooterLine", input.Scale)
	local host = g.put("Face/PlayerProfile", placeProps(left, g.Top, width, g.Height))
	local plates = {}
	for _, row in host and host:GetChildren() or {} do
		if row:IsA("Frame") then
			table.insert(plates, row)
		end
	end
	if #plates == 0 then
		return
	end
	-- 4.46 settings_profile: cards in two columns (seven cards since ASCENSION, ASCENSION_SPEC 9.5: four rows), the name
	-- over the value
	local pad = u(SPACE.Pad) -- gap: the rows' 12 above
	local cardW = math.floor((width - gap) / 2)
	local gridRows = math.ceil(#plates / 2)
	local cardH = math.floor((g.Height - (gridRows - 1) * gap) / gridRows)
	local textX = pad + u(SPACE.Inner)
	local textW = cardW - textX - pad
	-- cards grow to hold 13 px lines (RacerUiController, fix-hud-3)
	local lineMin = math.ceil((TEXT_FLOOR + 2) / input.Scale)
	local nameH = math.max(math.floor((cardH - 2 * pad) * 0.4), lineMin)
	cardH = math.max(cardH, 2 * pad + nameH + lineMin)
	for _, row in plates do
		local i = row.LayoutOrder - 1
		out[row] = placeProps(i % 2 * (cardW + gap), math.floor(i / 2) * (cardH + gap), cardW, cardH)
		local name, value = row:FindFirstChild("Name"), row:FindFirstChild("Value")
		if name then
			out[name] = placeProps(textX, pad, textW, nameH)
		end
		if value then
			out[value] = placeProps(textX, pad + nameH, textW, cardH - 2 * pad - nameH)
		end
	end
end
RUNTIME["RacerRebirth/Panel"] = function(out, frame, input)
	local u = racerUnits(input.Small, input.Scale)
	local g = racerChrome(out, frame, input.Small, u)
	g.tabsRow("Face/Header/Face/RebirthTabs")
	g.footer("Face/AnimeFooterLine", input.Scale)
	local left, width = 56 + u(SPACE.Inset), g.W - 112 - 2 * u(SPACE.Inset)
	local gap, inner, pad = u(SPACE.Gap), u(SPACE.Inner), u(SPACE.Pad)
	local headH, lineH = u(TOKEN.Section + 4), u(TOKEN.Body + 4)
	local bottom = g.Top + g.Height
	local warnH, headW = 2 * lineH, u(150)
	g.put("Face/Warning", placeProps(left, g.Top, width, warnH))
	-- the title clear of the plate's tint bar (RacerUiController, UI fix pass 2026-12-08): its right edge + inner
	local tintBar = find(frame, "Face/Warning/AnimePlate")
	local titleX = (tintBar and tintBar.Position.X.Offset + tintBar.Size.X.Offset or 0) + inner
	g.put("Face/Warning/WarningTitle", placeProps(titleX, math.floor((warnH - headH) / 2), headW, headH))
	g.put("Face/Warning/WarningText", placeProps(titleX + headW + gap, 0, width - titleX - headW - gap, warnH))
	local buttonW, buttonH, barH = u(160), u(SPACE.Button), u(SPACE.ButtonSmall)
	local reqW, reqH = width - buttonW - gap, headH + inner + barH
	local reqTop = bottom - reqH
	g.put("Face/Requirements", placeProps(left, reqTop, reqW, reqH))
	g.put("Face/Requirements/RequirementsTitle", placeProps(0, 0, reqW, headH))
	g.put("Face/Requirements/Bar", placeProps(0, headH + inner, reqW, barH))
	g.put("Face/Requirements/Bar/Face/BarText", placeProps(0, 0, reqW, barH))
	g.put("Face/RebirthButton", placeProps(left + width - buttonW, bottom - buttonH, buttonW, buttonH))
	local rewardsTop = g.Top + warnH + gap
	local cardH = math.max(0, reqTop - gap - rewardsTop - headH - inner)
	local cardW = math.floor((width - 2 * gap) / 3)
	local stepX, stepY, rewardsH = cardW + gap, 0, headH + inner + cardH
	-- Phones (fix-hud-4, lead's iPhone run 2026-12-08: a 102 px scroll list held 184 px): nothing scrolls. Under the
	-- warning, the three rewards are stacked one-line rows (13 px text, 6 to spare) in the left column; REQUIREMENTS
	-- and its bar top the right column, the narrower REBIRTH button under them.
	local iconPad = inner
	if input.Small then
		local colW, small = math.floor((width - gap) / 2), math.floor(inner / 2)
		cardH = math.max(lineH, math.ceil((TEXT_FLOOR + 6) / input.Scale))
		cardW, stepX, stepY, iconPad = colW, 0, cardH + small, small
		rewardsH = headH + inner + 3 * cardH + 2 * small
		reqW = width - colW - gap
		buttonW = u(110)
		-- too short to stack REQUIREMENTS over REBIRTH: REBIRTH beside them (RacerUiController)
		if reqH + gap + buttonH > bottom - rewardsTop then
			reqW = math.max(0, reqW - buttonW - gap)
		end
		g.put("Face/Requirements", placeProps(left + colW + gap, rewardsTop, reqW, reqH))
		g.put("Face/Requirements/RequirementsTitle", placeProps(0, 0, reqW, headH))
		g.put("Face/Requirements/Bar", placeProps(0, headH + inner, reqW, barH))
		g.put("Face/Requirements/Bar/Face/BarText", placeProps(0, 0, reqW, barH))
		g.put("Face/RebirthButton", placeProps(left + width - buttonW, bottom - buttonH, buttonW, buttonH))
		width = colW
	end
	local iconSize = math.max(0, cardH - 2 * iconPad)
	g.put("Face/Rewards", placeProps(left, rewardsTop, width, rewardsH))
	g.put("Face/Rewards/RewardsTitle", placeProps(0, 0, width, headH))
	for i, name in { "LuckReward", "SpeedReward", "PointReward" } do
		local card = "Face/Rewards/" .. name
		g.put(card, placeProps((i - 1) * stepX, headH + inner + (i - 1) * stepY, cardW, cardH))
		g.put(card .. "/Face/" .. name .. "Icon", placeProps(pad, iconPad, iconSize, iconSize))
		local x = pad + iconSize + inner
		g.put(card .. "/Face/" .. name .. "Caption", placeProps(x, 0, cardW - x - pad, cardH))
	end
end
-- Only the Daily view (QuestAnimeStyle active, BoostDailyUi's RewardCards built); the Quests view is not modelled.
RUNTIME["DailyBoosts/ModalBackdrop/Modal"] = function(out, modal, input)
	local layer, content = modal:FindFirstChild("AnimeQuests"), modal:FindFirstChild("Content")
	local area = content and content:FindFirstChild("RewardCards")
	if not (layer and layer.Visible and area) then
		return
	end
	local small, k = input.Small, input.Scale
	local W, H = small and Units.PhoneW or Units.W, small and Units.PhoneH or Units.H
	local function px(x)
		return math.floor(x * k + 0.5)
	end
	local function at(x, y)
		return UDim2.fromOffset(px(x), px(y))
	end
	local function put(node, position, size)
		if node then
			out[node] = { Position = position, Size = size }
		end
	end
	local banner = layer:FindFirstChild("Banner")
	-- 4.46 header (QuestAnimeStyle layout, as AnimeSkin.IndexFrame's): band 0 to 98, logo, title, seal close inside it
	put(banner, UDim2.new(), UDim2.new(1, 0, 0, px(98)))
	put(banner and banner:FindFirstChild("Logo"), at(28, 14), at(70, 70))
	put(banner and banner:FindFirstChild("Title"), at(108, 12), at(W - 228, 72))
	put(layer:FindFirstChild("Close"), at(W - 92, 16), at(64, 64))
	put(layer:FindFirstChild("Footer"), at(W * 303 / 920, H - 60), at(W * 312 / 920, 28))
	local top = small and 144 or 164
	local gridW, gridH = W - 112, H - top - 82
	put(content, UDim2.fromOffset(px(56), px(top)), UDim2.fromOffset(px(gridW), px(gridH)))
	local gap = Units.Gap
	local colW = (gridW - 3 * gap) / 4
	local cardH = math.max((gridH - gap - Units.Button - gap) / 2, 140)
	local areaH = 2 * cardH + gap
	put(area, UDim2.new(), at(gridW, areaH))
	local days = 0
	while area:FindFirstChild("Day" .. (days + 1)) do
		days += 1
	end
	local size = Skin.UnitSize
	for day = 1, days do
		local card = area:FindFirstChild("Day" .. day)
		local i, h = day - 1, cardH
		if day == days then
			h = areaH
			put(card, at(3 * (colW + gap), 0), at(colW, areaH))
		else
			put(card, at(i % 3 * (colW + gap), math.floor(i / 3) * (cardH + gap)), at(colW, cardH))
		end
		local iconTop = Units.Pad + size.Item + Units.Inner
		local iconH = math.max(0, h - iconTop - Units.Inner - size.Caption - Units.Pad)
		put(card:FindFirstChild("Label"), at(Units.Pad, Units.Pad), UDim2.new(1, -px(2 * Units.Pad), 0, px(size.Item)))
		for _, name in { "RewardIcon", "Completion" } do
			put(card:FindFirstChild(name), at(Units.Pad, iconTop), UDim2.new(1, -px(2 * Units.Pad), 0, px(iconH)))
		end
		put(
			card:FindFirstChild("RewardText"),
			UDim2.new(0, px(Units.Pad), 1, -px(Units.Pad + size.Caption)),
			UDim2.new(1, -px(2 * Units.Pad), 0, px(size.Caption))
		)
	end
	put(content:FindFirstChild("Claim"), at(0, areaH + gap), at(gridW, Units.Button))
end
function Model.HasRuntimeLayout(path)
	return RUNTIME[path] ~= nil
end
function Model.RuntimeLayout(frame, path, input)
	local layout = RUNTIME[path]
	if not layout then
		return nil
	end
	local out = {}
	layout(out, frame, input)
	return out
end

-- Client/RollToast copies PreviewRunner's Position / Size into these enlarged-card parts (fitRollArt, on every viewport
-- change).
Model.Follow = {
	["RollShowcase/Card/CardBody/Face/Reel"] = "RollShowcase/Card/CardBody/Face/PreviewRunner",
	["RollShowcase/Card/CardBody/Face/Viewport"] = "RollShowcase/Card/CardBody/Face/PreviewRunner",
}
-- The roll bodies animate (PopIn grows them from 0, LAND_POP, the compact Exit shrink); at rest (Hold / Idle) they
-- fill their card centred. The solver always places them at this rest geometry.
Model.Animated = {
	["RollShowcase/Card/CardBody/Face"] = {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
	},
	["RollToast/Toast/Body"] = {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
	},
}
-- RollShowcase/Card is tweened from the compact roll's rect to its layout rect when the view opens (SWITCH) and
-- back when it closes; the solver places it at its layout rect (Nodes) once settled.
-- The Index grid cells per viewport, in design pixels (the panel's generated UIScale applies on top). The GridHost is
-- Client/IndexAnimeStyle's: the frame width (FrameSize) - HostMargin. Cell width =
-- min(MaxWidth, floor((host width - Inset - (columns - 1) * Gap) / columns)), height CellHeight.
-- Gallery: IndexAnimeStyle fitGallery (7 across, 3 on a phone). The other tabs' pages: RacerComponents fitCells
-- (INDEX_COLUMNS, INDEX_GAP, INDEX_CELL_HEIGHT, no MaxWidth).
local PAGE_CELLS = {
	HostMargin = 112,
	Inset = 14,
	Gap = 12,
	MaxWidth = math.huge,
	CellHeight = { Desktop = 168, Phone = 168 },
	Columns = { Desktop = 7, Phone = 3 },
}
local CARD_PAGE_CELLS = table.clone(PAGE_CELLS)
CARD_PAGE_CELLS.CellHeight = { Desktop = 200, Phone = 175 }
Model.Grids = {
	["RacerIndex/Panel/Face/GridHost/Gallery"] = {
		HostMargin = 112,
		Inset = 14,
		Gap = 12, -- IndexAnimeStyle.Card.Between (4.42 "12 between cards and rows"; was 16)
		MaxWidth = 178,
		-- IndexAnimeStyle.Card (lead 2026-12-21, taller card: the odds and multi 14 px, name 13 px, 4.42 padding 12; was 176 / 150)
		CellHeight = { Desktop = 200, Phone = 175 },
		-- plus the name row's growth for this world's names (Shared/IndexCardFit.Grow; BUGS index-card-name-width)
		Grow = { Desktop = 0, Phone = 0 },
		Columns = { Desktop = 7, Phone = 3 },
	},
	["RacerIndex/Panel/Face/GridHost/EnemiesPage"] = PAGE_CELLS,
	-- their tiles take the Index card (IndexAnimeStyle fitPage), so its height; width as fitCells
	-- each page plus its own name growth (Shared/IndexCardFit.PageGrow; BUGS index-sidekick-relic-card-name-width)
	["RacerIndex/Panel/Face/GridHost/SidekicksPage"] = table.clone(CARD_PAGE_CELLS),
	["RacerIndex/Panel/Face/GridHost/RelicsPage"] = table.clone(CARD_PAGE_CELLS),
}
do
	local shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
	local fit = require(shared:WaitForChild("IndexCardFit"))
	local names = fit.GalleryNames(require(shared:WaitForChild("CharacterCatalog")))
	local gallery = Model.Grids["RacerIndex/Panel/Face/GridHost/Gallery"]
	for _, variant in { "Desktop", "Phone" } do
		gallery.Grow[variant] = fit.Grow(names, variant)
	end
	local world = require(shared:WaitForChild("WorldConfig")).Id
	local sidekicks, relics =
		require(shared:WaitForChild("SidekickConfig")), require(shared:WaitForChild("RelicConfig"))
	for _, page in { "SidekicksPage", "RelicsPage" } do
		local cells = Model.Grids["RacerIndex/Panel/Face/GridHost/" .. page]
		cells.Grow = {}
		for _, variant in { "Desktop", "Phone" } do
			cells.Grow[variant] = fit.PageGrow(page, world, variant, sidekicks, relics)
		end
	end
end

-- Which generated variant a viewport uses (the generated fit(): phone = ViewportSize.Y <= PHONE_MAX_HEIGHT).
function Model.VariantOf(viewport)
	return viewport.Y <= Model.PHONE_MAX_HEIGHT and "Phone" or "Desktop"
end

-- The generated UIScale.Scale of a node at a viewport (k x the node's zoom), or nil when the node has no generated
-- UIScale. UIScale scales a GuiObject about its AnchorPoint (Position stays) and its descendants with it.
function Model.ScaleAt(path, viewport)
	local zoom = Model.Scales[path]
	if not zoom then
		return nil
	end
	local variant = Model.VariantOf(viewport)
	local fit = variant == "Phone" and Model.Phone or Model.Desktop
	return math.clamp(viewport.Y / fit.Ref, fit.Min, fit.Max) * zoom[variant]
end

-- A UIScale'd top-level node's screen rect at a viewport: its generated variant UDim2 in `root` (default: the whole
-- viewport, an IgnoreGuiInset ScreenGui), its size scaled about its AnchorPoint. dynamicX replaces Position.X.
function Model.ScaledHudRect(path, viewport, dynamicX, root)
	root = root or { x = 0, y = 0, w = viewport.X, h = viewport.Y }
	local node = Model.Nodes[path][Model.VariantOf(viewport)]
	local scale = Model.ScaleAt(path, viewport) or 1
	local width = (root.w * node.Size.X.Scale + node.Size.X.Offset) * scale
	local height = (root.h * node.Size.Y.Scale + node.Size.Y.Offset) * scale
	local px = dynamicX or node.Position.X
	return {
		x = root.x + root.w * px.Scale + px.Offset - node.AnchorPoint.X * width,
		y = root.y + root.h * node.Position.Y.Scale + node.Position.Y.Offset - node.AnchorPoint.Y * height,
		w = width,
		h = height,
	}
end

-- Race Face fills the generated Race wrapper. Its UIScale changes at each hypothetical viewport,
-- independently of the live Studio camera, so dependent compact/panel geometry must use this rectangle.
function Model.RaceFaceRect(viewport)
	return Model.ScaledHudRect("RacerHud/Race", viewport)
end

-- The enlarged roll card (RollShowcase/Card) settled: the generated variant (Client/RollToast cardTargetSize() sets
-- the same Size per variant, CARD_POS the same Position) scaled by its generated UIScale about its centre.
function Model.CardRect(viewport, root)
	return Model.ScaledHudRect("RollShowcase/Card", viewport, nil, root)
end

-- Client/HudChrome refresh() (docs/HUD_LAYOUT_SPEC.md section 1), every 0.25 s and on every PanelSwitch change:
--   each tile holder (Grid, ShopColumn, AutoSlot, UpgradeSlot) has a UIScale "Scale" = (phone and Phone or 1) x
--   (BottomScale for the bottom pair); TopRight's UIScale "Scale" = phone and BarPhone or 1 (phone = viewport height
--   <= PHONE_MAX_HEIGHT). Grid / ShopColumn take HolderPositions[variant]. AutoSlot's Position =
--   fromOffset(left - SlotGap, gap), UpgradeSlot's = fromOffset(right + SlotGap, gap), where left / right are the
--   outer edges of RacerHud/Level and RacerHud/Turbo together and gap = (Level bottom + Turbo top) / 2, in screen
--   pixels (HudChrome ignores the inset). The pair is Visible only when Level and Turbo exist.
--   Owner 2026-10-28 (section 6): at viewport height <= StackMaxHeight the pair stacks ABOVE the bars instead:
--   AnchorPoint (1, 1) / (0, 1), bottom y = min(Level top, Money top) - StackGap, AutoSlot x = left - StackGap,
--   UpgradeSlot x = right + StackGap (Money only when visible; the Speed read-out is gone, design doc 4.13, owner 2026-11-01).
Model.HudChrome = {
	Phone = 0.68,
	BottomScale = 0.75,
	BarPhone = 0.8,
	SlotGap = 10,
	ScaleName = "Scale",
	HolderPositions = {
		["HudChrome/Grid"] = { Desktop = UDim2.new(0, 14, 0.5, -24), Phone = UDim2.new(0, 8, 0.5, -20) },
		["HudChrome/ShopColumn"] = { Desktop = UDim2.new(1, -14, 0.5, -24), Phone = UDim2.new(1, -8, 0.5, -20) },
	},
	Slots = { ["HudChrome/AutoSlot"] = "left", ["HudChrome/UpgradeSlot"] = "right" },
	Level = "RacerHud/Level",
	Turbo = "RacerHud/Turbo",
	Bar = "HudChrome/TopRight",
	-- Owner 2026-10-28 (docs/HUD_LAYOUT_SPEC.md section 6): the bottom pair shrinks about its anchor until its cell
	-- (Cell x k, anchored at (1 | 0, IconMid)) clears every visible Blocker; steps of Step x base, floor Floor x base.
	Cell = Vector2.new(84, 94), -- HudChrome CELL = (ICON + 12, ICON + LABEL), ICON 72, LABEL 22 (design doc 4.40, 4.46 "HUD look")
	IconMid = 36 / 94, -- ICON_MID = ICON / 2 / CELL.Y
	Step = 0.02,
	Floor = 0.3,
	Blockers = { "RacerHud/Money" },
	StackMaxHeight = 400, -- HudChrome STACK_MAX_HEIGHT (phone_small, owner 2026-10-28)
	StackGap = 6,
	Money = "RacerHud/Money",
}
-- Client/BossEventUi placeBossButton (design doc 4.40 "Market pill and Bosses button"): BossButton is HudChrome's
-- Cell x k (k = phone and HudChrome.Phone or 1, owner 2026-11-11), written into its Size (its first UIScale is
-- PulseScale). Owner 2026-11-12, from a screenshot (replaces the 2026-11-11 placement under the top bar and the same
-- day's top-bar idea): a second column right of the Grid, Gap px past its right edge (Grid x + Cell.X x k), half a row
-- down: centred on the gap between Index and Items, (GridGap + Cell.Y) x k / 2 above the Grid's middle (Grid anchor
-- (0, 0.5)). Gap is proposed. Its ScreenGui ignores the inset; its Icon is in scale.
Model.BossButton = { Path = "RacerSecondColumn/BossButton", Grid = "HudChrome/Grid", Gap = 8, GridGap = 8 }
-- BossButton's Size and Position at a viewport (`_inset`, the live GuiService.TopbarInset, unused since 2026-11-12).
function Model.BossButtonPlace(viewport, _inset)
	local cfg, hud = Model.BossButton, Model.HudChrome
	local k = viewport.Y <= Model.PHONE_MAX_HEIGHT and hud.Phone or 1
	local grid = hud.HolderPositions[cfg.Grid][Model.VariantOf(viewport)]
	local mid = viewport.Y * grid.Y.Scale + grid.Y.Offset - (cfg.GridGap + hud.Cell.Y) * k / 2
	local x = grid.X.Offset + hud.Cell.X * k + cfg.Gap
	return UDim2.fromOffset(hud.Cell.X * k, hud.Cell.Y * k), UDim2.fromOffset(x, mid - hud.Cell.Y * k / 2)
end
-- Design doc 4.40 (owner 2026-11-12): the Team button sits in the same second column, directly below the Bosses button,
-- half a row down from Items: centred on the gap between Items and Rebirth, (GridGap + Cell.Y) x k / 2 below the Grid's
-- middle; same cell size and left edge as BossButton. Same ScreenGui (RacerSecondColumn, ignores the inset).
Model.TeamButton = { Path = "RacerSecondColumn/TeamButton" }
-- TeamButton's Size and Position at a viewport.
function Model.TeamButtonPlace(viewport)
	local cfg, hud = Model.BossButton, Model.HudChrome
	local k = viewport.Y <= Model.PHONE_MAX_HEIGHT and hud.Phone or 1
	local grid = hud.HolderPositions[cfg.Grid][Model.VariantOf(viewport)]
	local mid = viewport.Y * grid.Y.Scale + grid.Y.Offset + (cfg.GridGap + hud.Cell.Y) * k / 2
	local x = grid.X.Offset + hud.Cell.X * k + cfg.Gap
	return UDim2.fromOffset(hud.Cell.X * k, hud.Cell.Y * k), UDim2.fromOffset(x, mid - hud.Cell.Y * k / 2)
end
-- HudChrome's UIScale "Scale" factor of the node at `path` at a viewport, or nil when it is not a HudChrome holder.
function Model.HudChromeScale(path, viewport)
	local cfg = Model.HudChrome
	local phone = viewport.Y <= Model.PHONE_MAX_HEIGHT
	if path == cfg.Bar then
		return phone and cfg.BarPhone or 1
	end
	if cfg.HolderPositions[path] or cfg.Slots[path] then
		return (phone and cfg.Phone or 1) * (cfg.Slots[path] and cfg.BottomScale or 1)
	end
	return nil
end
-- The bottom pair's unshrunk placement: { [slot path] = { Position = Vector2 (screen offsets), Anchor = Vector2 } }
-- from the Level / Turbo screen rects and `shown` = { [path] = rect } of the visible Blockers (Money).
function Model.HudChromePair(viewport, level, turbo, shown)
	local cfg = Model.HudChrome
	local left = math.min(level.x, turbo.x)
	local right = math.max(level.x + level.w, turbo.x + turbo.w)
	local out = {}
	if viewport.Y <= cfg.StackMaxHeight then
		local money = shown[cfg.Money]
		local y = math.min(level.y, money and money.y or math.huge) - cfg.StackGap
		for path, side in cfg.Slots do
			if side == "left" then
				out[path] = {
					Position = Vector2.new(left - cfg.StackGap, y),
					Anchor = Vector2.new(1, 1),
				}
			else
				out[path] = {
					Position = Vector2.new(right + cfg.StackGap, y),
					Anchor = Vector2.new(0, 1),
				}
			end
		end
		return out
	end
	local gap = (level.y + level.h + turbo.y) / 2
	for path, side in cfg.Slots do
		if side == "left" then
			out[path] = { Position = Vector2.new(left - cfg.SlotGap, gap), Anchor = Vector2.new(1, cfg.IconMid) }
		else
			out[path] = { Position = Vector2.new(right + cfg.SlotGap, gap), Anchor = Vector2.new(0, cfg.IconMid) }
		end
	end
	return out
end
-- The bottom pair's shrunk UIScale (HudChrome refresh, owner 2026-10-28): the base pair scale lowered in Step
-- steps until both cells (about their anchors) clear every visible blocker rect, never below Floor x base.
function Model.HudChromePairScale(viewport, level, turbo, shown)
	local cfg = Model.HudChrome
	local base = (viewport.Y <= Model.PHONE_MAX_HEIGHT and cfg.Phone or 1) * cfg.BottomScale
	local pair = Model.HudChromePair(viewport, level, turbo, shown)
	local function clear(k)
		local w, h = cfg.Cell.X * k, cfg.Cell.Y * k
		for _, slot in pair do
			local x = slot.Position.X - slot.Anchor.X * w
			local y = slot.Position.Y - slot.Anchor.Y * h
			for _, b in shown do
				if x < b.x + b.w and x + w > b.x and y < b.y + b.h and y + h > b.y then
					return false
				end
			end
		end
		return true
	end
	local k = base
	while k > base * cfg.Floor and not clear(k) do
		k -= base * cfg.Step
	end
	return k
end
-- The bottom pair's Position (UDim2 screen offsets) and AnchorPoint, or nil for other paths.
function Model.HudChromeSlot(path, viewport, level, turbo, shown)
	if not Model.HudChrome.Slots[path] then
		return nil
	end
	local slot = Model.HudChromePair(viewport, level, turbo, shown)[path]
	return UDim2.fromOffset(slot.Position.X, slot.Position.Y), slot.Anchor
end
-- AutomaticSize nodes whose content does not depend on the viewport (fixed TextSize captions in HudChrome's pills):
-- the solver measures their size live (AbsoluteSize divided by the live UIScale factors, i.e. design pixels) and
-- applies the simulated viewport's UIScale factors to it. Patterns as in UiSpec button paths ("*" = one segment).
Model.LiveAutoSize = { "HudChrome/TopRight", "HudChrome/TopRight/*", "HudChrome/TopRight/*/Caption" }
-- UIScales that are player state, not viewport layout (UpgradeTreeView's TreeZoom: + / - buttons and the mouse
-- wheel): read live at every viewport.
Model.LiveScales = { TreeZoom = true }

-- ProgressionUi's Heartbeat fit rules. Model input only: panel clearance and overlap limits remain in UiSpec.
function Model.Progression(path, viewport, _dependencies)
	-- retired: R4 RacerProgression/WorkshopRate (no idle gain, design doc 4.19, owner 2026-11-03)
	if path == "RacerProgression/WeatherIcon" then
		-- It replaced WeatherBanner (owner 2026-10-13, docs/WEATHER_EVENTS_SPEC.md "Weather icon"): 44 x 44, 8 px
		-- from the right and bottom edges; on phones its right edge is 140 px in, left of the Market button.
		local phone = viewport.Y <= Model.PHONE_MAX_HEIGHT
		return {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, phone and -140 or -8, 1, -8),
			Size = UDim2.fromOffset(44, 44),
		}
	end
	return nil
end

return Model
