# Sakura Dojo Hub: boards set (leaderboards + gamepass pedestals)

Owner review round only. Nothing is exported or uploaded. Rules: design doc 4.43 "Sakura Dojo Hub" items 2 and 3,
WORLD_REDESIGN_SPEC 4.5. Sizes are **proposed**.
Builder: `tools/blender/hub/boards/build_boards.py`. It uses `build_plaza.M` and works with `piece_export.run`; a test
export went to the scratchpad and all pieces pass its checks.

```
blender -b --factory-startup -P tools/blender/hub/boards/build_boards.py -- [--world 1|2] [--shots a,b] [--small] [--export DIR]
```

## Pieces
1 stud = 1 Blender unit, Z up, front faces -Y. Each piece's origin is its own ground centre.

| Piece | Size W x D x H (studs) | Tris (model) | Tris (after piece_export two-siding) |
|---|---|---|---|
| Board_MoneyEarned / Board_Rolls / Board_RarestCharacter (each) | 15.6 x 3.8 x 20.8 (frame body 13.8 wide; eave tips 15.6) | 648 | 650 |
| Panel_MoneyEarned / Panel_Rolls / Panel_RarestCharacter (each) | **10.0 x 0.2 x 12.5** | 12 | 12 |
| LeaderboardPlinth (4 lanterns, plaque) | 52.0 x 8.0 x 3.9 (top at 3.4) | 876 | about 904 |
| GamepassPedestal1/2/3 (each) | 7.0 across flats x 2.5 tall | 296 | 344 |
| Move_Aura1/2/3 (each) | 5.7 hoop, 10 degree tilt | 160 | 320 |
| GamepassWall (crest, end lanterns) | 41.1 x 2.3 x 8.5 (wall 4.4 tall) | 538 | about 549 |
| **Total** | | **4,762** | **about 5,430** (budget 6,000, proposed) |

- Leaderboard row: board centres 16 apart on the plinth top (z 3.4), 0.4 behind the plinth centre line. Pedestal row:
  centres 11 apart (7 across plus a 4 gap), with the wall 6.2 behind them.
- **Panel_<Id>**: a 10 x 12.5 x 0.2 box. Its centre in the board frame is (0, -0.1, 7.85) in Blender, so its front face
  is at y -0.2 and its centre stands 11.25 above the ground on the plinth. It is a flat cream part (#F6ECD2), so in
  Studio it can be a plain Part of that size carrying the SurfaceGui (Face Front).
- Palette: 21 body colours in one set palette. Glow parts: `Glow_lamp` #FFD460, `Glow_trim` #FFC94A (gold neon under
  the board eaves and the wall coping), `Glow_aura_purple` #A75BFF, `Glow_aura_orange` #FF8A1E, `Glow_aura_blue` #2F7BFF.
- World 2 (Rift Shrine) uses the same shapes and changes only these: `Glow_trim` cyan #3CE6FF, the roof slate bluer
  (#3E3A55 / #4E4A68), the plaque field indigo (#2B2F6E), and `Glow_lamp` warm #FFB765. The auras are unchanged.

## Moving parts and Fx locators (game side)
- `Move_Aura1..3`: each floating hoop has its origin at the hoop centre, 4.3 above the ground and 1.8 above the
  pedestal top. The client spins it slowly. Pedestal 1's top is clear, so a statue can stand inside its hoop later.
- Fx empties carry a `what` property. Positions are in `stats_w1.json`. In the renders the pedestal set sits at x +90
  so both sets fit one scene.
  - `Fx_CrownSparkle_<Id>` (3): twinkles round each crown.
  - `Fx_AuraShimmer1..3`: soft rising wisps and motes in the ring colour. The translucent diamonds in the renders
    stand in for this.
  - `Fx_CrestSparkle`: glints on the diamond.
  - `Fx_PlaqueGlint`: a slow gold sweep across the plaque.
  - `Fx_LanternGlow_*` and `Fx_WallLantern*`: light flicker only.

## Proposed panel layout (SurfaceGui "Board", PixelsPerStud 50, so 500 x 625 px)
`LeaderboardService.render` looks for `SpawnArea/Leaderboards/Board_<Id>`, then a direct child named `Board` (the
SurfaceGui), then labels `Row1`..`Row10` found recursively. The title is static.

- 10 px padding.
- Title band, 84 px: a gold ribbon (#F2B53A on #E3A532) with the board title in dark brown, centred.
- 8 px gap.
- `Row1`..`Row3`, 68 px each: a crown-coloured bar (gold, silver, bronze), a round rank badge "#n" and larger text
  (about 36 px) in the darker crown colour.
- `Row4`..`Row10`, 44 px each: smaller brown text (about 26 px) on alternating cream stripes.
- Each row shows the name on the left and the value on the right. Today `rowText` writes one string
  ("1. Name  value"); to get two columns, render would need Rank, Name and Value children per row. That is a code
  change; the single label still works with the present code.
- Empty board: `Row1` shows "No data yet" (NO_DATA).
- The mocks `panel_mock_<Id>.png` (1000 x 1250) show this layout with placeholder names Player1-10.

## Reference vs own choices
- **Taken from the reference:** gabled wooden frames with gold trim, a crown per board (gold, silver, bronze), cream
  panels, lanterns between the boards, a stone base, octagonal stone and gold plinths with dark face insets, coloured
  auras in purple, orange and blue, a low stone wall behind with a plaque.
- **Own choices:**
  - The shared crown-and-laurel plaque is on the plinth front, because a header above the boards would break the
    20-stud height.
  - Small slate tile roofs, gold medallions in the gables, and a red jewel on each crown.
  - The diamond-and-laurel crest sits on the wall's centre.
  - The aura is a glowing inset ring on the top, a thin glow line round the gold lip, and a floating `Move_Aura` hoop
    in place of the reference's figure-wrapping swirl.
  - A gold nameplate on each pedestal's front marks the side that faces the spawn.
- No figures, no lotus bud, no text in any mesh.

## Open questions for the owner
1. Should the reference's "LEADERBOARDS" and "GAMEPASSES" titles float as headers (game UI, like Items and Quests), or
   is the emblem plaque enough?
2. Should the panel show two columns (name left, value right) as mocked? That needs Rank, Name and Value children
   per row in `LeaderboardService.render`.
3. Which end of the pedestal row is pedestal 1, the hidden Saitamo place? The model has purple, orange, blue from left
   to right as seen from the front, as in the reference, and numbers them 1-3 in that order.
4. Are the boards fine at 20.8 tall (crown tip) and 15.6 wide at the eave tips, or should they be trimmed to exactly
   14 x 20?
5. The Most Rolls rows use `HudFormat.SpeedText`, which is only number formatting ("48,210"). Is that fine, or should
   the board add a "rolls" suffix?

## Files
- Renders (1600 x 900):
  - `boards_hero`, `boards_side`, `board_<Id>_hero` (x3), `board_panel_closeup`, `boards_scale`, `boards_turntable`
  - `pedestals_hero`, `pedestals_side`, `pedestals_closeup`, `pedestals_top`, `pedestals_scale`,
    `pedestals_turntable`
  - World 2: `boards_hero_w2`, `board_panel_closeup_w2`, `pedestals_hero_w2`
- Panel mocks: `panel_mock_MoneyEarned.png`, `panel_mock_Rolls.png`, `panel_mock_RarestCharacter.png`.
- Stats: `stats_w1.json`, `stats_w2.json` (tris, sizes, palette, Fx positions, panel layout).
