# Sakura Dojo Hub: merchant stalls (owner review round)

Rules: design doc 4.43 "Sakura Dojo Hub" item 6 (and items 7, 11), WORLD_REDESIGN_SPEC 4.5 "Stalls". Sizes and colours are
**proposed**. Builder: `tools/blender/hub/stalls/build_stalls.py` (Blender 5.2, headless). No export or upload yet;
`pieces()` returns `[(key, M)]` for `piece_export.run("stalls", ...)` later. The keeper code is reused from
`tools/blender/plaza/draft_merchants.py` (imported, not edited), and the kit comes from `draft_markets.py` / `build_plaza.py`.

```
blender -b --factory-startup -P tools/blender/hub/stalls/build_stalls.py -- W1          # golden hour, every shot
blender -b --factory-startup -P tools/blender/hub/stalls/build_stalls.py -- W2          # World 2 palette: heroes + lineup
blender -b --factory-startup -P tools/blender/hub/stalls/build_stalls.py -- W1 --tris   # counts, sizes, keeper clip check
```

Renders (1600x900): `W1/<Stall>_1hero` (3/4 view with the keeper), `_2front`, `_3side`, `_4scale` (5-stud capsule),
`_5turntable` (4 angles), `W1/lineup.jpg` (left trio Index, Market, Shop | right trio Quests, Team, Items),
`W2/<Stall>_1hero` and `W2/lineup.jpg`. Sign text and sparkles in the renders are render context only: the game writes the
text, and particles are client-side.

## Pieces

Every stall is about 22 wide x 14 deep. Its front is -Y (it faces the spawn), and its floor top is local z 0 (game y 1).
Each has one blank flat sign board on the stall. The floating header is game UI and is not part of these meshes. Thin
neon trim runs along the roof or awning edge only, and there are no wall screens. Counter tops are at 3.8 and keeper
steps at 1.5, as in the approved set B.

| Piece | Look | Size w x d x h (studs) | Tris (keeper excluded) | Glow parts |
|---|---|---|---|---|
| IndexBoard (restyled) | red lacquer card house, framed card posters on both front piers, a lit card wall inside, blue scalloped awning, dark tiled roof | 23.7 x 14.6 x 14.9 | 1,724 | trim_gold, lamp |
| MarketStall (restyled) | purple and white striped awning, plaster storehouse with a dark tiled roof, aura goods on the counter (halos, gem bowls, trail ribbon), gem tables either side | 22.1 x 14.8 x 13.6 | 1,916 (incl. Move_AuraRing 352) | trim_gold, aura_w/a/v, pot_p |
| ShopStall (restyled) | dark shop house and dark roof framed by ice-blue crystal clusters (sides and roof corners), caskets on back ledges, crystal-seamed counter | 25.2 x 14.8 x 14.6 (crystals reach past 22) | 1,815 (incl. Move_FloatGem 12) | trim_gold, ice_g |
| QuestsBoard (new) | gold-framed cork noticeboard under a small tiled gable roof, 6 pinned quest scrolls (ticks and lines, no text), a 12 x 1.5 sign plaque, a writing desk on the right, a stone lantern | 23.2 x 14.1 x 13.2 | 1,554 | trim_gold, lamp |
| TeamStall (new) | purple stall on the Team altar's slab (an elongated octagon: dark wood, cyan rim light, pink top, five-petal sakura emblem on the front apron), 3 generic busts on gold, purple and green plinths | 22.3 x 14.5 x 13.4 | 1,338 | trim_gold, rim, lamp |
| ItemsStall (new) | red and yellow striped awning, 15 bottles on 3 back shelves, 4 big potions on the counter, a gold chest on the left | 22.3 x 14.2 x 13.0 | 1,594 | trim_gold, lamp, pot_v/p/g/b/o |
| **Total** | | | **9,941** (budget 14,000, proposed) | |

The set's body palette uses 47 of 64 colours. Every Body part is far under 20,000 tris.

**Moving parts** (client, off under Reduced Motion / REDUCED EFFECTS): `Move_AuraRing` (Market, two rings behind the
keeper, a slow turn) and `Move_FloatGem` (Shop, a gem bobbing and turning over its stand at the counter's right end).

**Fx locators** (empties, with a note in their `fx` property; stand-in sparkles drawn in the renders):
- `Fx_CardGlint` (Index): gold glints off the card wall.
- `Fx_AuraShimmer` (Market): violet sparkles round the aura ring.
- `Fx_CrystalSparkle_L` and `_R` (Shop): ice-blue sparkles off the clusters.
- `Fx_NewQuestGlint` (Quests): a glint on the newest scroll.
- `Fx_PetalSwirl` (Team): petals rising off the emblem.
- `Fx_PotionBubbles` (Items): bubbles over the big potions.

**World 2** uses the same meshes. The gold roof trim glow (`trim_gold`) turns cyan #3CE6FF, the lighting
is dusk, and the Team rim stays cyan. Body colours are unchanged, as World 2 does today (Shared/PlazaLook only swaps glow
colours).

## Keepers (roster rigs, posed as draft_merchants.py does; not in the meshes)

| Stall | Keeper | Status |
|---|---|---|
| Index | fr_mage (Frierin), at the left with the lectern under her left hand (approved offset) | approved cast |
| Market | ds_flame (Rengoko), behind the counter | approved cast |
| Shop | sea_navigator (Nammi), behind the counter | approved cast |
| Items | leaf_medic (Sakara), the former Potions keeper | owner-approved 2026-11-30 |
| Quests | fr_hero (Himmal), an adventurer at the quest desk | owner-approved 2026-11-30 |
| Team | sea_captain (Lufy), a crew captain, standing between the busts | owner-approved 2026-11-30 |

The keeper clip check (`--tris`) is clean, apart from hands resting on counters and soles on their step. Rig tris run
from 4,084 to 7,980 each.

## From the reference vs our choice

- **From the reference:** Items (striped red and yellow awning, potion bottles, gold box at the side); Quests
  (gold-framed noticeboard, small tiled roof, pinned checklists); Team (purple stall, three white busts); Index (red
  front, blue band, card posters); Market (purple and white striped awning, goods on the counter); Shop (dark roof,
  ice-blue crystal clusters).
- **Our choice:**
  - The keepers, and the desk beside the Quests board.
  - Team's slab shape: the 4.45 octagonal altar slab stretched to the stall's footprint, with its emblem on the apron.
  - Bust plinth colours taken from Team Setup's gold, purple and green slots.
  - Market keeps its approved aura goods instead of the reference's food.
  - Shop keeps the approved caskets.
  - Index keeps the approved lectern spot.
    - The moving parts and Fx spots.

## Owner decisions (2026-11-30, review approved)

1. Keepers: Items leaf_medic, Quests fr_hero, Team sea_captain (with the approved Index, Market and Shop cast).
2. Shop stays about 25 wide with its crystal clusters.
3. Team busts: plain egg heads on gold, purple and green plinths, accepted.
4. Moving parts: the Market aura ring turns and the Shop gem floats; both stop under REDUCED EFFECTS / Reduced Motion
   (client, design doc 4.20).
5. Quests sign plaque enlarged to 12 x 1.5 (gold frame 12.5 x 1.9); the board drops 0.3 to make room.
6. Neon roof-edge trim is gold in World 1 on every stall (owner's pick for the whole hub); in World 2 it is cyan.
