# HUD icons on a gold plinth: drafts for the owner (2026-12-08)

Neon dojo trim (owner's pick 2026-12-08, design doc 4.40 and 4.46, `docs/UI_NEON_TRIM_SPEC.md` section 3 step 1): every
Tab tilt icon that stands on the slanted cyan tab now stands on a gold plinth of the same shape and slant. Approved by the
owner 2026-12-08 ("approve plinths as is"); finals in `assets/ui/hud_neon_plinth/`. Not uploaded yet.

Rebuild (about 5 s):

```
uv run --with pillow --with numpy python tools/hud_plinth_art/render_plinths.py
```

## How it is made

The work is procedural, with no generators and no traced or downloaded art. The source is `assets/ui/hud_tabtilt/`.

Each object is kept pixel for pixel. Only the tab's cyan pixels are repainted:
- The tab is found by colour, including its blends with the dark outline.
- Only pixels inside the tab band are used. For every icon except Team, only pixels where today's shared tab paints
  cyan are used, so blue objects such as Index's cards stay as they are.
- Team has its own tab, which is repainted the same way.

The new paint is gold:
- The light top stripe becomes a pale gold highlight, (255, 238, 176).
- The body gradient runs from deep gold (178, 124, 40) to just above UiTheme.Trim.Gold (232, 190, 96).
- A soft diagonal sheen, the same on every icon, gives the subtle bevel.

The outline, shape and slant are unchanged. There are no frames, tiles or glow. A check confirms that no pixel above the
tab band changed and that no cyan is left.

## Files

| File | HUD key (Client/RollToast/Ui/HudIcons) |
| --- | --- |
| `Index.png`, `Items.png`, `Rebirth.png` | left column |
| `Quests.png`, `Shop.png` | right column |
| `Boss.png`, `Team_N3.png` | Bosses and Team (second column) |
| `AutoPlay.png`, `Upgrade.png` | Auto and Upgrade, the bottom pair (`AutoArrows.png` has no tab, so it is unchanged) |
| `Stats.png` | Stats |
| `Gem.png` | Gem, and Summon (which uses the Gem art) |
| `sheet_neon_plinth.png` | contact sheet: today and the gold plinth side by side at 256 px, then the whole set at 72 px (desktop) and 50 px (phone scale) over sky and dark grounds, with labels |

All icons are 512x512 RGBA, the same as the sources.

Not redrawn (spec 1): the small icons inside the Daily, Market and Settings pills (`Daily.png`, `Market.png`,
`Settings.png`), and the unused Team variants N1 and N2.

## Note for the owner

Upgrade's yellow arrow now stands on gold. Its dark outline keeps it readable at 72 and 50 px, but it is the
lowest-contrast icon of the set.
