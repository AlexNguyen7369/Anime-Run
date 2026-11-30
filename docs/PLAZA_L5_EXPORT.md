# Spawn layout L5: exported pieces (stream bg-spawn, 2026-11-29)

Status: meshes exported and checked in Blender. **Nothing is uploaded** and no game file is changed. The owner's word
(2026-11-29, "Yes, upload when green"): the set uploads after its Studio check with stand-in parts is green.
Rules: `docs/WORLD_REDESIGN_SPEC.md` 4.3 (owner 2026-11-29). Draft: `docs/SPAWN_LAYOUT_DRAFT.md` L5,
`tools/blender/plaza/draft_spawn_layouts.py`.

## Pieces

Set `l5`, exported by `tools/blender/plaza/export_plaza_l5.py` through `piece_export.run` (20,000-corner split, one
palette of 10 of 64 colours, `Glow_<name>` parts). Geometry is the approved draft's own; the drafts are imported, not edited.

| Key | What | Parts | Triangles | Placed | Hash |
|---|---|---|---|---|---|
| `TerraceDeck` | New. The deck (24 wide, 13.5 to 48 studs along the path, top y 3.4), both balustrades with their neon strip, the four bastions, the four steps to 56 studs, four stair lanterns | `Body`, `Glow_neonb`, `Glow_lamp` | 732 | 1 | `a27222dd12c50aad` |
| `PedestalBud` | New. An empty slot: the Saitamo plinth, a sleeping white glow, a sealed lotus bud on a gold collar | `Body`, `Glow_lampw` | 260 | 4 | `faf5daf26364e251` |
| `MainPath` | Changed. Today's path with its stones starting at 56 studs (was 27): the stones under the deck are gone, the one the stair foot crosses is cut there | `Body` | 156 | 1 | `e7c6fa71a757e1a2` |

1,148 triangles uploaded, 1,928 placed. `MainPath` keeps today's key, so it can stand in for today's mesh the way the
`SAME_KEY` pieces of `Shared/PlazaPieces` do; today's `MainPath` is in the other ledger (`plaza_assets.json`) and is not touched.

Not exported, placement only (same mesh):
- World Portal (`WorldGateLocked`, `WorldGateOpen`): plaza (-40, 110), hub-local (78, 30), facing the spawn.
- `LegendPedestal` (the Saitamo plinth): slot 1's place, still hidden (`PlazaPieces.EXCLUSIVE_PEDESTAL_LIVE` false), so slot 1
  shows a `PedestalBud`.
- `Showpiece` (the three terrace steps): unchanged; the deck stands over its gate side.

One difference from the draft, **proposed**: the lowest step's top is the floor's top (y 1.0) in the draft and would
flicker against the `Floor` part, so the export lifts that one face by 0.05 studs (`STEP_LIFT`).

## Placement table

`tools/blender/plaza/plaza_l5_layout.json` (generated; the export stops if a slot or the portal leaves 4.3's coordinates):
- `Placed`: `TerraceDeck`, `MainPath` and the four `PedestalBud` slots. Per row `Pos` (plaza x, y, z) and `Face` (plaza
  x, z), the frame `PlazaPieceAssets` uses; `HubLocal` (x + 118, y, z - 80); `CFrame`, hub-local, 12 numbers, equal to
  `Server/PlazaDressing`'s `frameOf` (`CFrame.lookAt(pos, pos - face)`). The import's 180 degree turn is `PlazaDressing`'s
  `IMPORT_TURN`, as for every plaza piece. Slots also carry `Slot`, `Along` / `Beside` the path and `StatueFeetY` (6.0).
- `Moved`: the two World Portal keys and `LegendPedestal` with their old places.
- `Deck`: the deck's numbers. `Collision`: 11 stand-in boxes for `SpawnArea` (deck, 4 steps, 2 rails, 4 bastions) as size
  and hub-local CFrame.

| Slot | Plaza (x, z) | Hub-local (x, z) | y |
|---|---|---|---|
| 1 (Saitamo, hidden: bud) | (-23.7, 0.9) | (94.3, -79.1) | 3.4 |
| 2 | (-31.1, 7.7) | (86.9, -72.3) | 3.4 |
| 3 | (-38.4, 14.5) | (79.6, -65.5) | 3.4 |
| 4 | (-45.7, 21.3) | (72.3, -58.7) | 3.4 |

## How to run

```
blender -b --factory-startup -P tools/blender/plaza/export_plaza_l5.py -- --check --reimport
python3 tools/blender/plaza/upload_pieces.py --dry
```

Writes `build/plaza/pieces/l5.json`, `TerraceDeck.glb`, `PedestalBud.glb`, `MainPath.glb`, the layout table,
`build/plaza/l5/piece_rows.luau` (the three rows `upload_pieces.py` would generate, `Asset = 0`) and the checks.
`build/` is not in git.

Dry run, 2026-11-29 (nothing sent, no ledger or table written):

```
UPLOAD MainPath 13060 bytes 156 tris e7c6fa71a757e1a2
UPLOAD PedestalBud 21576 bytes 260 tris faf5daf26364e251
UPLOAD TerraceDeck 50000 bytes 732 tris a27222dd12c50aad
```

Before a real run or `--registry`: `upload_pieces.py` writes `src/shared/PlazaPieceAssets.luau` from **every** set in
`build/plaza/pieces`, so build the other sets first (`build_gate_world.py`, `build_gate_boss.py`, `build_altar_pieces.py`,
`build_market_pieces.py`, `build_loop.py`), or the table loses their rows. `upload_plaza.py` has no dry mode and uploads
on a plain run: it was not run and is not needed (no L5 piece is in its ledger).

## Checks

- Per piece (`--check`, `build/plaza/pieces/check/`): draft mesh against re-imported GLB, mean difference 0.03, 0.05 and
  0.01 of 255; back faces seen 0.00% of pixels.
- Join view (`--reimport`, `build/plaza/l5/reimport_check.jpg`): left `assets/spawn_draft/L5_join.jpg`, right the L5 scene
  with the three GLBs re-imported at the table's places. Looked at: deck, rails, bastions, stairs, lanterns and path match
  the draft. The one difference is intended: slot 1 shows a bud, not the statue and its header (the pedestal stays hidden).
- Not checked here: Studio, collision, the import turn in game.
