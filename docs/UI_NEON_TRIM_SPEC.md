# UI Neon Dojo Trim (design doc 4.40, 4.46 "Neon dojo trim")

Written 2026-12-08 from the owner's pick of option B on the reskin page
(https://claude.ai/artifact/2b61M9mRQB1peP3mjivq3t), verbatim: "neon dojo trim". The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it. Every colour, size and glow value
here is **proposed**.

## 1. What changes (recolour only)

| Element | Today | Neon dojo trim |
| --- | --- | --- |
| Top-right pills (Daily, Market, Settings), World label, Squad chip (4.50) | dark (18, 18, 21) at 0.12 | lacquer plum, thin gold rim, soft gold neon glow on the edge; their small icons stay as they are (no plinth inside a pill) |
| Team circles | dark circles | lacquer plum, thin gold rim, no glow; the team ring keeps its colours |
| Team bonus plate, info card | dark plates | **proposed** (not named by option B): lacquer plum and thin gold rim like the circles, no glow |
| Turbo bar track | generated dark track | lacquer plum, gold rim, soft gold glow |
| Turbo bar fill | today's fill | gradient gold to vermilion |
| Alert dots (red count badges) | red | sakura pink, white count |
| 4.40 icon tabs | slanted cyan art tab | slanted gold plinth, same shape and slant (new art) |
| Upgrades tree | navy and cyan | ink and gold; layout, hexes, motion unchanged |

Proposed tokens, added to `Shared/UiTheme` (no new literals in client code):
- `UiTheme.Trim.Lacquer` (58, 22, 40), `Trim.LacquerTransparency` 0.1
- `UiTheme.Trim.Gold` (232, 190, 96), `Trim.RimThickness` 1.5
- `UiTheme.Trim.Glow` gold at 0.55 transparency, 6 px soft edge (an image glow behind the shape, not a second frame)
- `UiTheme.Trim.FillFrom` gold (255, 214, 90), `Trim.FillTo` vermilion (200, 48, 44)
- `UiTheme.Trim.Alert` sakura (255, 122, 168)
- Upgrades: `Trim.Ink` (22, 18, 24) and `Trim.InkDeep` (12, 10, 14) for navy, `Trim.Gold` for cyan

## 2. What does not change

- Every shape, position, size, key letter, badge, label and behaviour of the HUD (4.40, `HUD_LAYOUT_SPEC`, 4.46 "HUD
  look"). No new frames, tiles or plates (the owner's 2026-11-23 "too blocky and cluttered" verdict on option A).
- Money green and Gems blue gradients, white labels with the dark outline, Fredoka.
- Every panel, page and popup keeps the Scroll Dojo kit (the Upgrades tree, never in that kit, is only recoloured).
- World 2 is the same as World 1 (4.47).
- The server decides every number; this is display only.

## 3. Order of work

1. Plinth art: every Tab tilt icon that stands on a tab today (the left and right columns, Bosses and Team, Auto and
   Upgrade, Summon, and any other Tab tilt icon in `HudIcons`) redrawn on a gold plinth; the pills' small icons are not
   redrawn. Drafts to the owner, then upload (the owner or an allowed tool).
2. HUD recolour behind tokens, with UI tests that read the tokens (pills, circles, Turbo track and fill, alert dots,
   glow present and not covering text, label contrast over the bright sky).
3. Upgrades tree recolour behind tokens, with its UI test.
4. Studio screenshots, desktop and iPhone 17 Pro, both worlds, to the owner before the PR.

## 4. Owner questions

- Q1: the glow costs some legibility over bright sky; if a screenshot shows it, drop the glow on the pills and keep it
  only on the Turbo bar?
- Q2: the team bonus plate and the info card take the circles' lacquer and rim (proposed above), or stay dark?
