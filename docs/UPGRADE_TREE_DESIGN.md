# Upgrade tree: design (layout, node graph, code, save, UI)

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/shared/UpgradeConfig.luau:3`, `src/shared/UpgradeTree.luau:3`, `src/server/UpgradeService.luau:2`,
`src/server/Main.server.luau:218`, `src/server/ServerTest/Scenarios.luau:4068`, `:6121`, `:11472`, `:11576`.

This file says how the tree is built. Every number and rule (bonuses, prices, gate, turbo tiers, UI colours, refusal
reasons) lives in `docs/UPGRADE_TREE_SPEC.md`; where a number is needed here, this file names the spec section instead
of repeating it. Carried over from IVS (car -> character rename only).

## Tree layout

- A hex grid in axial coordinates (q, r), Start at (0, 0) (`src/shared/UpgradeConfig.luau:22-24`).
- A branch has an `Origin` and a `Direction`. Tier n sits at `Origin + n x Direction`
  (`src/shared/UpgradeTree.luau:29-30`). A branch off Start has Origin (0, 0); a fork has its parent tile's position.
- The six directions off Start are all taken, so two branches fork off a tier I tile:

| Branch | Parent | Origin | Direction | Tier I at |
|---|---|---|---|---|
| Money | Start | (0, 0) | (-1, 0) | (-1, 0) |
| Luck | Start | (0, 0) | (0, -1) | (0, -1) |
| Roll Speed | Start | (0, 0) | (1, -1) | (1, -1) |
| Turbo | Roll Speed I | (1, -1) | (1, 0) | (2, -1) |
| Speed | Start | (0, 0) | (0, 1) | (0, 1) |
| Walkspeed | Start | (0, 0) | (-1, 1) | (-1, 1) |
| Stamina | Start | (0, 0) | (1, 0) | (1, 0) |
| Inventory | Walkspeed I | (-1, 1) | (-1, 0) | (-2, 1) |

  Source: `src/shared/UpgradeConfig.luau:25-118`. DD 4.6 (line 120) places Stamina: "It sits on the free hex direction
  off Start." The Inventory fork: `docs/BAG_AND_AUTOSELL_SPEC.md` "Upgrade tree". Every tile position is unique and
  each tier I touches its parent (pinned by the `upgrades_hex_*` checks in `Scenarios.luau`).

## Node graph

- Each tile is `{ Id, Branch, Tier, Name, Depth, PriceDepth, Q, R, Parent }`, built once from the config
  (`src/shared/UpgradeTree.luau:17-37`). Callers get copies.
- Edges: tier 1 -> its branch `Parent`; tier n -> tier n-1 (`src/shared/UpgradeTree.luau:31`). A tile is buyable only
  when its parent is owned ("locked" otherwise, `docs/UPGRADE_TREE_SPEC.md` section 6).
- `Depth` = parent depth + tier (Start = 0). It sets the price unless the branch gives its own `PriceDepth` (Turbo)
  (`src/shared/UpgradeTree.luau:21`, `:28`, `:33`).

## Prices

- Formula and table: `docs/UPGRADE_TREE_SPEC.md` section 2. The code path: `UpgradeTree.Price` ->
  `PayoutCurve.Cost(BASE_PRICE x Weight, PriceDepth)` (`src/shared/UpgradeTree.luau:81-88`). The UI reads the same
  function; it never holds its own price.

## Turbo

- Tiers and multis: `docs/UPGRADE_TREE_SPEC.md` section 4.
- The turbo rhythm comes from the saved `TurboCount` (rolls since the last turbo roll), not from `Rolls`
  (`src/server/UpgradeService.luau:156-172`). `GachaService.Roll` calls `UpgradeService.AdvanceTurbo` once per roll and
  multiplies that roll's luck by its answer (`src/server/GachaService.luau:448`).
- The player attributes `TurboCount`, `TurboEvery` and `TurboMulti` drive the TURBO bar (display only).

## Where the effects plug in

| Effect | Read by | Code |
|---|---|---|
| Money | `GachaService.MoneyMulti` (track payouts) | `src/server/GachaService.luau:885-901`, `:988-994` |
| Luck | `GachaService.Luck` (every roll) | `src/server/GachaService.luau:996-1007` |
| Speed | `GachaService.CruiseFor` -> `RaceConfig.SpeedMulti` | `src/server/GachaService.luau:933-949`, `src/shared/RaceConfig.luau:41-51` |
| Stamina | `GachaService.StaminaMulti` (read at run start) | `src/server/GachaService.luau:919-926` |
| Inventory | `GachaService.BagCap` -> `BagConfig.Cap` | `src/server/GachaService.luau:323-329`, `src/shared/BagConfig.luau:35-37` |
| Roll Speed | `GachaService.RollInterval` (auto-roll loop) | `src/server/GachaService.luau:1154-1159` |
| Turbo | `UpgradeService.AdvanceTurbo` in `GachaService.Roll` | `src/server/GachaService.luau:448` |
| Walkspeed | `RunnerService` on spawn and on change | `src/server/RunnerService.luau:143-149`, `:671` |

- `UpgradeService.OnChanged(fn)` runs listeners after tiles or `BestTrack` change (`src/server/UpgradeService.luau:74-77`):
  GachaService refreshes cruise and the bag (`src/server/GachaService.luau:150`, `:1271`), RunnerService re-applies
  WalkSpeed.
- UpgradeService requires only shared modules at load, because GachaService, MoneyService and RunnerService require it
  (`src/server/UpgradeService.luau:6-7`). With exact Money on (`BigMoney.LIVE`, DD 4.41) `Buy` requires
  `MoneyService` late, inside the call, to take the price through `MoneyService.Spend`
  (`src/server/UpgradeService.luau:195-203`; commit 0d39cb1b, live since 5501ff57).

## Data and save

- Live state on the player: `player.Upgrades`, one StringValue per owned tile (Name = Value = tile id); attributes
  `BestTrack`, `TurboCount`, `TurboEvery`, `TurboMulti`, `UpgradesBuyable` (`src/server/UpgradeService.luau:2-4`).
- Save format (added at PlayerData VERSION 4): `{ Upgrades = { id, ... } sorted, BestTrack = n, TurboCount = n }`
  (`src/server/UpgradeService.luau:229-244`; written at `src/server/PlayerData.luau:589-591`). Today's save is VERSION
  19 (DD 7 line 1067).
- Load: junk gives a fresh tree; unknown ids are kept but never count; ids longer than 64 or duplicates are dropped
  (`src/server/UpgradeService.luau:246-276`). A save without `TurboCount` (VERSION 3) continues the old bar at
  `Rolls % 10` (`src/server/UpgradeService.luau:269-272`).
- World 2: `BestTrack` is per world, `Upgrades` and `TurboCount` are shared (DD 4.47 lines 864-865;
  `src/shared/WorldConfig.luau:19`).

## Remote

- `Remotes.BuyUpgrade` (RemoteFunction), created by `UpgradeService.Start` (`src/server/UpgradeService.luau:288-315`).
- Argument: the tile id only. Reply: `ok, reason`. Refusal reasons and their order: `docs/UPGRADE_TREE_SPEC.md`
  section 6. Only buyable tiles fire the remote (a gated tile shows "Reach Track N" and is inactive); a refusal reason
  is shown as is in the Details status (`src/client/ProgressionUi.client.luau:282-283`).
- `Main` hands in the chain length with `UpgradeService.SetTrackCount(#chain)` before `Start`
  (`src/server/Main.server.luau:218-219`), so UpgradeService never requires RaceService.

## UI

- Client code: `Client/ProgressionUi` (state, clicks, refresh) and `Client/RollToast/Ui/UpgradeTreeView` (drawing);
  chrome generated from `ui/specs/RacerUpgrades.ui.json` (`src/client/UiTest/UiSpec.luau:2781-2785`).
- Parts: `RacerUpgrades` ScreenGui with TreeTitle, Close, ZoomTools (+ and -), Details and Balance in the ScreenGui;
  `Panel/Canvas` (a clipping ScrollingFrame) / `TreeWorld` (UIScale `TreeZoom`) holds the Start node and one TextButton
  per tile, named by its id.
- Node placement: x = `WORLD / 2 + STEP_X x (q + r / 2)`, y = `WORLD / 2 + STEP_Y x r`, with `WORLD` 1800, `STEP_X`
  122, `STEP_Y` 106, node 100 x 106 (`src/client/RollToast/Ui/UpgradeTreeView.luau:11-13`, `:192-193`). The node size is
  the UI rule of `docs/UPGRADE_TREE_SPEC.md` section 5; the other sizes are **proposed**.
- Each node: a hex shadow, edge and face, the branch icon, the tile name and a price line
  (`src/client/RollToast/Ui/UpgradeTreeView.luau:189-207`). Face, edge and price colours come from
  `Shared/UpgradeTreeLook` `Look.Tile(owned, canBuy, reason)` (`src/shared/UpgradeTreeLook.luau:23-45`; painted at
  `UpgradeTreeView.luau:231-235`): owned faces are gold (`Trim.Gold`), others dark ink (`Trim.Ink`); the edge is white
  when owned, gold when buyable, muted grey otherwise (neon dojo trim, 2026-12-08, `docs/UI_NEON_TRIM_SPEC.md` 1; was
  cyan faces and edges in the view itself; amended to the code (owner 2026-12-24, "go ahead with your rulings to the questions")). Price line text and colour: spec section 5.
- Details pane: on hover or click, the tile's name, its effect ("+10% Money", "+50 bag spaces", "Turbo x50 / 50
  rolls", "20 WalkSpeed") and its status ("OWNED", "Previous upgrade required", "Reach Track N", "BUY • $price",
  "Not enough Money") (`src/client/RollToast/Ui/UpgradeTreeView.luau:162-188`, `:235-239`). After a buy, the server's
  reply text replaces the status.
- Pan by drag (mouse or touch); zoom with + / - and the mouse wheel around the pointer, 0.15 to 1.6 in steps of 0.16,
  opening at 0.8 and centred on Start (`src/client/RollToast/Ui/UpgradeTreeView.luau:11`, `:256-321`). A 12-size blur
  covers the world while open (`:312-321`). These numbers are **proposed**.
- Open from the HUD Upgrade button (badge: spec section 5); close with the X or Escape
  (`src/client/ProgressionUi.client.luau:256-260`, `:325-331`).

## Phase 2 plan

The original plan text is not in the repo. The steps below are rebuilt from the code and its test comments, in the
order the code shows them, so the test citation "Phase 2 plan step 7" resolves. Phase 1 was the pure rules
(`UpgradeConfig`, `UpgradeTree`; `Scenarios.luau:11471-11475`).

1. `UpgradeService` state: `Setup`, `Owned`, the `Upgrades` folder and attributes.
2. Purchase: `Buy` with the refusal order of spec section 6, the exact price taken once.
3. The remote `BuyUpgrade` with its cooldown and the not-loaded refusal.
4. Gate input: `SetTrackCount` from `Main`, `ReachTrack` from RaceService.
5. Effects: Money, Luck, Speed and Stamina bonuses, roll interval and Turbo in GachaService (table above).
6. Walkspeed through RunnerService and `OnChanged`.
7. Save: PlayerData VERSION 4 saves `Upgrades`, `BestTrack`, `TurboCount` through `Snapshot` / `Apply` ("Data and
   save" above; pinned by `Scenarios.luau:4067-4078`).
8. UI: the tree panel, its badge and the click contracts (UI section above).

## Open

- None found. Code-vs-DD items and questions on the numbers are in `docs/UPGRADE_TREE_SPEC.md` "Open".
- Display only, no DD rule: `UpgradeTreeView` has no icon entry for the Inventory branch
  (`src/client/RollToast/Ui/UpgradeTreeView.luau:15-23`), so its nodes fall back to the speed icon
  (`src/client/RollToast/Ui/RacerComponents.luau:123`).
