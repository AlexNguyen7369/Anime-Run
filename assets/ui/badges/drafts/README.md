# Badge and Squad chip art: drafts for the owner (2026-12-08)

Drafts for design doc 4.51 (Badges) and 4.50 (Squad Bonus chip). The names and icons are **proposed**, and the owner
approves the icon art before any badge is created. Nothing here is uploaded to Roblox.

The art is drawn procedurally: no generators, no traced or downloaded artwork. Every image is drawn at 4x (2048 px)
and downscaled with Lanczos. To rebuild:

```
uv run --with pillow --with numpy python tools/badge_art/render_badges.py   # both variants + sheets (~2.5 min)
uv run --with pillow --with numpy python tools/badge_art/render_chip.py
```

The scripts are in `tools/badge_art/`:
- `art.py`: raster helpers.
- `emblems.py`: the seven emblems. Both variants share them, so line weights match.
- `render_badges.py`: the two styles and the contact sheets.
- `render_chip.py`: the Squad chip.

## Files

| File | What |
| --- | --- |
| `sheet_v1_hanko.png` | Contact sheet V1: all seven at 512, at 150 px, and a circular-crop preview on light and dark pages |
| `sheet_v2_neon.png` | Contact sheet V2, same layout |
| `v1_hanko/<badge>.png` | V1 "Hanko Medallion", 512x512 RGBA |
| `v2_neon/<badge>.png` | V2 "Neon Dojo", 512x512 RGBA |
| `squad_chip/squad_icon_128.png` | Squad chip emblem, 128x128 transparent, cream on a dark outline. It reads at 24-32 px |
| `squad_chip/squad_chip_mock_2x.png` | "SQUAD +20%" on the old HUD's dark round pill, at 2x (60 px tall) |
| `squad_chip/squad_chip_preview.png` | The icon at 24 / 32 / 64 px and the pill at 1x and 2x, on dark, sky and light grounds |

Badge files: `first_victory`, `track_ten_champion`, `reborn`, `boss_breaker`, `mythic_pull`, `rift_walker`,
`squad_up`.

Circle safety: every badge is a disc of radius 236 at 512, with nothing outside it. The render was checked: the
alpha is 0 beyond radius 240, so Roblox's circular crop removes nothing.

## Emblems

| Badge | Emblem |
| --- | --- |
| First Victory | A sprinter breaking a gold finish tape under a vermilion torii, with speed lines and a brush ground stroke |
| Track Ten Champion | A bold "10" (Luckiest Guy, a Roblox font) in a laurel wreath with a gold crown and a ribbon tie |
| Reborn | A sakura blossom with gold stamens inside two clockwise brush arrows, and one petal rising |
| Boss Breaker | A generic horned oni mask split by a crack. The crack is gold kintsugi in V1 and a pink neon line in V2 |
| Mythic Pull | A handscroll with a summon star on a 16-ray gold burst, with sparkles |
| Rift Walker | A blue-violet rift with a cyan core and shards, inside a ring of standing stones |
| Squad Up | Three busts (the front one larger) under three sakura petals and a gold arc |

None of them uses a real character, series symbol, logo or name (design doc section 5). The only text is "10".

## Variants

- **V1 Hanko Medallion** matches the Scroll Dojo panels (4.45 / 4.46).
  - Rim: a bevelled gold rim and a burgundy lacquer ring with five gold maki-e sakura.
  - Seal: a round vermilion hanko seal at 6 o'clock.
  - Centre: a thin gold bezel round a parchment centre with an inner shadow.
  - Emblems: brush-ink, with rough edges and dry-brush streaks. Accents are vermilion with hanko stamp grain; gold
    parts are leaf.
- **V2 Neon Dojo** matches the Sakura Dojo Hub's gold and thin neon trim (WRS 4.5).
  - Rim: the same gold rim and bezel.
  - Ring: black lacquer with an amber neon trim line, broken at the four compass points, with diagonal ticks.
  - Gem: a gold-set pink gem at 6 o'clock.
  - Centre: dark burgundy lacquer with a faint seigaiha wave pattern.
  - Emblems: lit bevelled gold with an amber glow and one neon pink accent.
  - Rift Walker swaps the trim and the gem to cyan (World 2, 4.47).

Both variants share the light (top-left), the rim, the bezel, the line weights and the emblem drawings.

## Palette

| Name | RGB | Source |
| --- | --- | --- |
| Vermilion | 200, 48, 44 (#C8302C) | UiTheme.Scroll.Accent |
| Sakura | 244, 145, 171 | UiTheme.Dojo.Sakura |
| Muted gold | 237, 183, 93 | UiTheme.Dojo.Gold (the middle of the gold ramp) |
| Cream | 255, 243, 216 | UiTheme.Dojo.Cream (chip icon, paper) |
| Burgundy | 87, 25, 44 | UiTheme.Dojo.Burgundy (V1 ring, 52-104 range) |
| Cyan | 46, 200, 208 | UiTheme.Dojo.Cyan (rift core, V2 Rift Walker trim) |
| Ink | 20-62, 14-40, 16-40 | brush ink range |
| Neon pink | 255, 92, 158 | V2 accent (proposed) |
| Neon amber | 255, 170, 64 | V2 trim (proposed) |
| Rift violet | 40-130, 18-110, 96-255 | rift ramp (proposed) |
| Pill fill | 32, 43, 71 | UiTheme.Colors.Panel |
| Pill outline | 18, 22, 43 | UiTheme.Outline |
| Chip "+20%" | 255, 214, 90 | UiTheme.Colors.Gold |

## Squad chip font

The chip uses **Fredoka Bold (700)**. It is the open (OFL) copy of Roblox's `Enum.Font.FredokaOne`, which the HUD
already uses (124 uses in `src/`). In game: `Enum.Font.FredokaOne`, white "SQUAD" and gold "+N%", with a 1.5 px
outline in (18, 22, 43). Fonts are in `tools/badge_art/fonts/` with their licences:
- Fredoka: OFL.
- Luckiest Guy: Apache 2.0.
