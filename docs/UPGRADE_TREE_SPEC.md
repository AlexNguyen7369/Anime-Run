# Upgrade tree: numbers and rules

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/shared/UpgradeConfig.luau:2`, `src/server/ServerTest/Scenarios.luau:6065`, `:11472`, `:11513`, `:11577`,
`src/client/UiTest/UiProgression.luau:70`, `src/client/UiTest/UiSpec.luau:1174`, `:2785`, `:2807`, `:2914`,
`src/client/UiTest/UiScenarios.luau:5067`, `:5321`.

This file holds the numbers and the rules. How the tree is built (hex layout, node graph, code paths, save format,
UI parts): `docs/UPGRADE_TREE_DESIGN.md`. That file points here for every number and does not repeat them.

The upgrade tree is carried over from IVS (car -> character rename only). Money buys tiles; tiles are never lost
(rebirth keeps them, section 6). DD 2 step 7 (line 31): "Money buys upgrades; rebirth needs and resets Money for luck,
speed and a stat point (4.14)."

Status words used below: **fixed** = a DD line with no marker; **placeholder** = the DD marks it so; owner (code) = an
owner date recorded only in a code comment, not in the DD; **proposed** = no owner ruling found.

## 1. Tiles

- One tile per tier of each branch. Tile id `<branch>_<tier>` (e.g. `luck_3`). Ids are permanent save keys: never
  renamed or reused (`src/shared/UpgradeConfig.luau:4`).
- `start` is owned by everyone and never saved (`src/shared/UpgradeConfig.luau:8`).
- A tile needs the tile before it: tier 1 needs the branch's `Parent`, tier n needs tier n-1
  (`src/shared/UpgradeTree.luau:31`). Display name: branch name and a Roman numeral, e.g. "Luck III"
  (`src/shared/UpgradeTree.luau:27`).
- 8 branches, 39 tiles (`src/shared/UpgradeConfig.luau:25-118`; pinned by `Scenarios.luau:11478-11480`):

| Branch (id) | Tiers | Effect per owned tier | Weight | Parent | Status | Code |
|---|---|---|---|---|---|---|
| Money (`money`) | 5 | +0.10 added to the Money multi (track winnings) | 1 | `start` | +10%, 5 tiers **fixed**, DD 4.13 line 185; weight owner (code) | `UpgradeConfig.luau:26-35` |
| Luck (`luck`) | 5 | +0.50 added to the Luck multi (every roll) | 1.2 | `start` | owner (code, 2026-10-02) | `UpgradeConfig.luau:36-45` |
| Roll Speed (`rollspeed`) | 5 | roll interval / (1 + 0.15), compounding | 1.5 | `start` | owner (code, 2026-10-22) | `UpgradeConfig.luau:46-55` |
| Turbo (`turbo`) | 4 | sets the turbo roll (section 4) | 2 | `rollspeed_1` | owner (code, 2026-10-12) | `UpgradeConfig.luau:56-71` |
| Speed (`speed`) | 5 | +0.10 cruise, added to the Speed stat point part | 1 | `start` | **placeholder**, DD 4.13 lines 182-183 | `UpgradeConfig.luau:72-83` |
| Walkspeed (`walkspeed`) | 5 | on-foot WalkSpeed 20 / 25 / 31 / 39 / 49 (base 16) | 0.5 | `start` | owner (code, 2026-10-02) | `UpgradeConfig.luau:19`, `:84-93` |
| Stamina (`stamina`) | 5 | +0.10 stamina, added to the Stamina stat point part | 1 | `start` | **placeholder**, DD 4.6 lines 118-120 | `UpgradeConfig.luau:94-105` |
| Inventory (`inventory`) | 5 | +50 bag spaces | 1 | `walkspeed_1` | 50 per tier, 5 tiers **fixed**, DD 4.41 line 580 (ECON-10); weight owner (code) | `UpgradeConfig.luau:106-117` |

DD quotes:
- Speed, DD 4.13 (lines 182-183): "Upgrade tree **Speed** branch: each owned tier adds +% cruise to the character,
  additive with the Speed stat points (placeholder +10% per tier, 5 tiers, +50% max)."
- Money, DD 4.13 (line 185): "Upgrade tree **Money** branch (owner 2026-11-03): +10% Money per tier, 5 tiers."
- Stamina, DD 4.6 (lines 118-120): "each owned tier adds +% stamina to every character, added to the Stamina stat
  points' part: `1 + 0.05 x Alloc_Stamina + tree bonus` (placeholder +10% per tier, 5 tiers, +50% max). Priced like
  the Speed branch (weight 1, placeholder). It sits on the free hex direction off Start."
- Inventory, DD 4.41 (line 580): "A new upgrade tree Inventory branch adds 50 per tier (5 tiers; owner 2026-11-04,
  fixed, as `BAG_AND_AUTOSELL_SPEC` says: ECON-10, owner 2026-11-30, approved as recommended)." Bag cap:
  `docs/BAG_AND_AUTOSELL_SPEC.md` "Space" (80 + 100 with + Inventory + 50 per tier, 430 at most).
- Roll Speed floor, DD 4.39 (line 556): "2x Auto-Roll: halves the roll interval, so the 2 s floor of Roll Speed tiers
  (`MIN_ROLL_INTERVAL`) becomes 1 s for its owners."

How the effects combine:
- Money, Luck, Speed, Stamina and Inventory bonuses are summed over owned tiles (`src/shared/UpgradeTree.luau:137-153`).
  Money and Luck are added into the additive `1 + points x per point + bonus` part (`src/shared/GachaConfig.luau:184-197`,
  `src/server/GachaService.luau:988-1000`). Speed goes into `RaceConfig.SpeedMulti`'s additive part together with the
  rebirth +5% per level (DD 4.13 lines 189-190; `src/server/GachaService.luau:942`). Stamina goes into the stamina
  multi (`src/server/GachaService.luau:919-926`). Inventory adds bag spaces (`src/server/GachaService.luau:323-329`).
- Roll interval = 3 s / product(1 + 0.15 per owned Roll Speed tier), never below 2 s
  (`src/shared/UpgradeConfig.luau:16-17`, `src/shared/UpgradeTree.luau:157-167`): 2.609, 2.268, then 2.0 s. Tiers III to
  V hit the 2 s floor and change nothing today (pinned: `Scenarios.luau:11521`). Base 3 s: DD 3 (line 42) "Auto-roll
  every 3 s (placeholder)". 2x Auto-Roll halves the result (`src/server/GachaService.luau:1154-1159`).
- Walkspeed: the highest owned tier's value replaces the base 16 (`src/shared/UpgradeTree.luau:177-180`).
- Turbo: section 4.

## 2. Prices

- Price = `PayoutCurve.Cost(BASE_PRICE x Weight, PriceDepth)` = `NiceRound(150 x Weight x Ratio(depth)^1.5)`
  (`src/shared/UpgradeTree.luau:81-88`, `src/shared/PayoutCurve.luau:52-54`). `BASE_PRICE` = 150
  (`src/shared/UpgradeConfig.luau:11`), `COST_POWER` = 1.5 (`src/shared/PayoutCurve.luau:8`), `Ratio` = the track
  payout ratio ($100, then x10 / x7.5 alternating, DD 3 line 38). `NiceRound` = two significant figures, halves up
  (`src/shared/PayoutCurve.luau:43-49`). Owner 2026-10-27 per code comment (`src/shared/UpgradeConfig.luau:10`); the DD
  has no line for it.
- Depth = steps from Start: tier n of a branch off Start is depth n; a branch off another tile adds that tile's depth
  (`src/shared/UpgradeTree.luau:21`, `:28`). Turbo uses its own `PriceDepth` 2, 4, 6, 7
  (`src/shared/UpgradeConfig.luau:64`).
- Prices (pinned by `Scenarios.luau:11501-11512`):

| Branch | I | II | III | IV | V |
|---|---|---|---|---|---|
| Money | 150 | 4,700 | 97,000 | 3,100,000 | 63,000,000 |
| Luck | 180 | 5,700 | 120,000 | 3,700,000 | 76,000,000 |
| Roll Speed | 230 | 7,100 | 150,000 | 4,600,000 | 95,000,000 |
| Turbo | 9,500 | 6,200,000 | 4,000,000,000 | 82,000,000,000 | - |
| Speed | 150 | 4,700 | 97,000 | 3,100,000 | 63,000,000 |
| Walkspeed | 75 | 2,400 | 49,000 | 1,500,000 | 32,000,000 |
| Stamina | 150 | 4,700 | 97,000 | 3,100,000 | 63,000,000 |
| Inventory | 4,700 | 97,000 | 3,100,000 | 63,000,000 | 2,000,000,000 |

- The Stamina branch is "priced like the Speed branch (weight 1, placeholder)" (DD 4.6 line 120). The other weights
  (Money 1, Luck 1.2, Roll Speed 1.5, Turbo 2, Walkspeed 0.5, Inventory 1) are owner (code) values.
- Early tier prices are on the DD list "Not changed, waiting on the owner" (DD change log, 2026-11-20 entry, line 1346).

## 3. Tier gate

- A tile of tier 3 or more needs `BestTrack >= min(tier - 1, number of tracks)`
  (`src/shared/UpgradeConfig.luau:13-14`, `src/shared/UpgradeTree.luau:91-98`). Tiers 1 and 2 are never gated. Turbo
  gates by its own tier, not by its depth (pinned: `Scenarios.luau:12621`).
- So tier III needs Track 2 beaten, IV Track 3, V Track 4. The track count comes from the chain the server builds
  (`src/server/Main.server.luau:218`); with 0 tracks the gate is open (`src/server/UpgradeService.luau:25`).
- `BestTrack` only goes up. RaceService raises it on a won track (NPC mode) or a finished one (no NPC)
  (`src/server/RaceService.luau:103-109`, `src/server/UpgradeService.luau:218-227`). A frozen (Travelling) player's
  finish does not raise it (`src/server/RaceService.luau:106`).
- Owner (code, 2026-10-02). "Speed III BestTrack 2 gate" is on the DD list "Not changed, waiting on the owner"
  (change log, 2026-11-20 entry, line 1346).

## 4. Turbo

- Every roll moves the turbo bar. With no Turbo tier the turbo roll is every 10th roll at x30 luck
  (`src/shared/UpgradeConfig.luau:20`). DD 3 (line 42): "turbo luck every 10th roll x30 (placeholder; x10 until
  2026-11-20)".
- Turbo tiers replace the base rhythm with their own. The highest owned tier wins (`src/shared/UpgradeTree.luau:170-174`):

| Tier | Turbo roll luck multi | Every N rolls | Status |
|---|---|---|---|
| none | x30 | 10 | **placeholder**, DD 3 line 42 |
| Turbo I | x50 | 50 | owner (code, 2026-10-12) |
| Turbo II | x200 | 200 | owner (code, 2026-10-12) |
| Turbo III | x500 | 500 | owner (code, 2026-10-12) |
| Turbo IV | x1000 | 1000 | owner (code, 2026-10-12) |

  Source: `src/shared/UpgradeConfig.luau:65-70`; pinned `Scenarios.luau:11513-11519` ("Owner, 2026-10-12 ...
  replaces x10/15, x50/25, x100/40, x1000/100").
- Turbo forks off Roll Speed I, so it is never the first purchase (`src/shared/UpgradeConfig.luau:61`).
- The bar is `TurboCount`, rolls since the last turbo roll, saved. A roll is turbo when `TurboCount + 1 >= Every`; then
  the count goes to 0 (`src/server/UpgradeService.luau:158-172`). Buying a tier keeps the progress, capped at
  `Every - 1` (`src/server/UpgradeService.luau:118-124`).
- A roll that does not happen (full bag, auto sell off) does not move the bar: `docs/BAG_AND_AUTOSELL_SPEC.md` "Full bag".

## 5. UI rules

- The tree is a full-screen overlay (owner 2026-10-26, `src/client/UiTest/UiSpec.luau:1174-1183`): while it is open,
  its ScreenGui may cover anything in other ScreenGuis and the panel band rules do not apply. Overlaps inside it stay
  checked.
- Look: DD 4.46 (lines 803-804): "Not in scope (owner 2026-11-20): the Upgrades tree keeps today's look, full-screen
  layout and open motion." Owner 2026-12-08 (DD 4.46, "neon dojo trim"): recoloured from navy and cyan to ink and gold;
  layout, hexes, open motion and behaviour stay (`docs/UI_NEON_TRIM_SPEC.md`).
- Exit and HUD: DD 4.33 (line 417, "owner to review"): "Upgrades has no EXIT and hides the HUD buttons while open".
  The tree closes only through its Close (X) button (`src/client/UiTest/UiSpec.luau:2790-2791`). The columns and bars
  hide while it is open; the Auto / Upgrade pair stays, as DD 4.27 (line 360) keeps it drawn on desktop
  (`src/client/HudChrome.client.luau:606-611`).
- Each tile's click box is 100 x 106 (NODE_HEIGHT = row step), so neighbouring tiles never overlap (owner 2026-10-26,
  `src/client/UiTest/UiSpec.luau:2807-2809`, `src/client/RollToast/Ui/UpgradeTreeView.luau:13`).
- A tile's price line shows, from the server's state (`src/client/RollToast/Ui/UpgradeTreeView.luau:221-243`):

| State (`CanBuy` reason) | Price line | Colour |
|---|---|---|
| owned | OWNED | green |
| locked (previous tile missing) | blank; the title is a large "?" | - |
| gated | "Reach Track N" | red |
| buyable | the price | green (60, 255, 60) |
| not enough Money | the price | red |

  A buyable price is green if affordable, red if not (`src/client/UiTest/UiProgression.luau:70`).
- Colours (owner 2026-12-08, "neon dojo trim", DD 4.46; values **proposed**, `docs/UI_NEON_TRIM_SPEC.md` section 1):
  every colour of the tree comes from `Shared/UpgradeTreeLook`, which is built from `UiTheme` tokens; the view
  (`src/client/RollToast/Ui/UpgradeTreeView.luau`) holds no colour of its own. The generated chrome
  (`src/client/Ui/RacerUpgrades.luau`, no layout edits; colours come from UiTheme, owner 2026-12-09) still bakes
  its old colours; the view repaints those parts from the look when it binds. Navy becomes `Trim.Ink` / `Trim.InkDeep`, cyan becomes `Trim.Gold`; everything else stays.

| Part | Before | Now |
|---|---|---|
| Backdrop behind the tree (`Panel`, 0.38 transparent) | navy (7, 15, 24) | `Trim.InkDeep` |
| Hex shadow | navy (10, 19, 38) | `Trim.InkDeep` |
| Hex face, not owned (buyable, short, gated, locked) | dark navy (27, 33, 46) | `Trim.Ink` |
| Hex face, owned, and the START hex | cyan (30, 216, 255) | `Trim.Gold` |
| Hex edge, buyable | cyan | `Trim.Gold` |
| Hex edge, owned and START | white | white (`Palette.White`), unchanged |
| Hex edge, short, gated, locked | grey (82, 90, 100) | the same grey, unchanged |
| Price text | green (`Palette.Money`) / red (255, 105, 105) | unchanged |
| Title and Money plates | `Palette.PanelDeep` (navy) | `Trim.Ink` |
| Zoom + button face | cyan gradient | `Trim.Gold` |
| Zoom + and - button shadows | navy-blue (18, 81, 123) and (41, 48, 85) | `Trim.InkDeep` |
| Zoom - face, Close (X), detail card, text and outlines | as before | unchanged |

  States stay told apart: owned by its gold face and white edge; buyable by its ink face, gold edge and green price;
  short (not enough Money) and gated by the ink face, the grey edge and the red price; locked by the large "?" and no
  price. There is no separate "maxed" state: a branch whose last tile is owned shows that tile as owned. The edges of
  buyable, short, gated and locked tiles have a contrast of at least 2.5 over their ink face (the old grey edge on navy
  was 2.3), and an owned gold face at least 2.5 over the ink face; the owned white edge on gold stays low (about 1.75,
  as on cyan before), since an owned tile reads by its face. Tests: `UpgradeLookTests`
  `upgrade_tree_look` (offline, the look and its tokens) and the UI scenario `ui_upgrades_trim` (Studio, the drawn tree
  and its unchanged layout).
- The HUD Upgrade button's badge counts the tiles that can be bought now (`UpgradesBuyable`,
  `src/server/UpgradeService.luau:123`, `src/client/HudChrome.client.luau:504`).
- The client never assumes a purchase: it asks, then redraws from the server's state
  (`src/client/ProgressionUi.client.luau:273-288`).

## 6. Server rules

- The server decides every purchase. `Remotes.BuyUpgrade(tileId)` returns ok, reason; the client never sends a price
  (`src/server/UpgradeService.luau:5`, `:301-306`).
- Refusal order (`src/server/UpgradeService.luau:186-215`, `src/shared/UpgradeTree.luau:102-123`): "Data not loaded"
  (save not loaded yet, a failed load plays on unsaved; also while the player is frozen as `Travelling`, WORLD2_SPEC
  "Undecided arrival", W2-02, owner 2026-11-30; `src/server/UpgradeService.luau:283-286`, `:302-304`, commit c4bc1f5c),
  "cooldown" (within 0.15 s of the last accepted request,
  **proposed**), "unknown", "owned", "locked", "gated", "money". A refusal changes nothing.
- A purchase takes the exact price from Money once and grants the tile. With exact Money on (`BigMoney.LIVE` true,
  DD 4.41 "Exact big Money and Gems", owner 2026-11-30) the price goes through `MoneyService.Spend`, exact past 2^53;
  a balance short of the price there is refused as "money" with nothing taken (`src/server/UpgradeService.luau:195-203`;
  commit 0d39cb1b, live since 5501ff57).
- Saved: `Upgrades` (sorted tile ids), `BestTrack`, `TurboCount` (DD 7 lines 1070-1071). Unknown ids are kept and never
  count (`src/server/UpgradeService.luau:246-276`). `Upgrades` and `TurboCount` are shared across worlds; `BestTrack`
  is per world (DD 4.47 lines 864-865).
- Rebirth keeps every tile, `BestTrack` and `TurboCount` (pinned: `Phase2Tests.luau:1108-1115`). DD 4.14 (line 215):
  "Rebirth resets Money."
- Admin `/wipe` clears the tree (`src/server/AdminService.luau:600`).

## Open

- The DD has no line for the Luck, Roll Speed, Turbo and Walkspeed branches, `BASE_PRICE` 150, the weights other than
  Stamina's, the price formula or the tier gate. Their owner dates (2026-10-02, 2026-10-12, 2026-10-22, 2026-10-27)
  are only in code comments (`src/shared/UpgradeConfig.luau:2`, `:10`; `Scenarios.luau:11441`, `:11481`). Not a
  conflict; the owner may want them recorded in the DD. No ruling id.
- DD change log line 1346 (2026-11-20 entry) lists "Speed III BestTrack 2 gate" and "early tier prices" as "Not changed, waiting on the
  owner". The code keeps the gate of section 3 and the prices of section 2. No ruling id.
- World 2: the gate reads that world's own `BestTrack` (`src/server/UpgradeService.luau:95`), so tier III+ tiles a
  player does not own yet stay gated in World 2 until its tracks are beaten. Asked in `docs/OWNER_QUESTIONS.md`
  2026-11-24 item 4, unanswered. Owned tiles keep working.
- Comment only: `src/shared/UpgradeConfig.luau:109` says the Inventory branch's "5 tiers and Weight are placeholders"
  and cites "design doc 4.36". DD 4.41 (line 580) fixes "50 per tier (5 tiers ...)" (ECON-10). The code values match;
  the comment's "5 tiers ... placeholders" and section number disagree with the DD.
- Roll Speed III, IV and V cost Money but change nothing: the 2 s floor (DD 4.39 line 556) is reached after tier II
  (`src/shared/UpgradeTree.luau:166`). Not a conflict; question for the owner whether that is meant. No ruling id.
