# UI Scroll Dojo spec (design doc 4.46)

Status: owner approved the references 2026-11-20. Sizes, timings and colours stay **proposed** (tunable).

## Kit (`Client/DojoHandscroll`, built from `Client/DojoScroll` parts and `UiTheme.Scroll.Skins.Parchment`)
- Paper: parchment #EFE3C8, shade #E6D6B6; ink #2E1E16; accent vermilion #C8302C.
- Rollers: brown wood (#805430 to #52321A) at the left and right ends, about 26 px wide, caps 6 px past the paper.
- Edge strips: leather, 10 px, top and bottom of the paper.
- Title: brush wordmark (Permanent Marker), vertical vermilion kanji beside it. Close: a vermilion seal with an X.
- Tabs: paper tabs, the active one a red brush pill with cream text.
- Actions: cream wood tiles (TileTop/TileBottom/TileRim) for primary, outlined paper buttons for secondary.
- Cards: paper cards with a brown rim; rarity shows as a coloured strip and a hanko seal; drawn portrait art.
- Paid offers: burgundy cards with pink rims, gold Robux price, cream Buy pill.

## Motion
- Open 0.45 s, Quad out: both rollers from the centre to the edges; the paper is a clipping frame whose width follows
  the rollers; content inks in over 0.15 s as the paper passes it; controls are live once shown.
- Close 0.25 s, Quad in, the reverse.
- Reduced effects: 0.15 s fade.
- Summon and Team Select keep their own motion.

## Per-GUI layouts
Design doc 4.46 lists each layout. Reference frame per GUI (`assets/ui/scroll_redesign/drafts/<name>.html`, shots in
`drafts/shots/`): index, phone_index, backpack, shop, market, quests, daily, rebirth, stats, settings, settings_profile,
tracks, duel, starter, itemmenu, pickers, rolloptions, toasts, bosses, bossreward, bossinvite, bosshud, hud_a (reverted
2026-11-23, "too blocky and cluttered"; withdrawn 2026-11-24, see "HUD exception").
Not built: hud_b (this page's Scroll Dojo HUD option B, rejected; not the 2026-12-08 reskin option B), upgrades (the
Upgrades tree stays out of the Scroll Dojo kit; it is recoloured ink and gold by DD 4.46 "Neon dojo trim").

## Phone band (owner 2026-12-08, design doc 4.42 "Panel size"; numbers **proposed**)
Design doc 4.46 "every panel follows the same phone rules". On a phone (viewport height 500 or less, the same test as
`Client/AnimeSkin` and `Client/HudChrome`) the band every panel fills (`Client/PanelBand.Rect`) is taller:
- Top: the top inset + 8 px (`PHONE_TOP_GAP` 8), not the Race anchor's bottom - 24.
- Bottom: the screen bottom - 8 px (`PHONE_BOTTOM_GAP` 8), over the TURBO bar and the Money read-out while a panel is open.
- Left and right: unchanged, 8 px clear of the icon grid and the Shop column.
- The Auto / Upgrade pair hides while a panel is open at these heights (DD 4.27, owner 2026-12-09), so the band never
  covers it (before, it hid only at 400 or less, and screens 401-500 tall had the panel over it).
The frame keeps the phone units (650 x 420) and its aspect, so a taller band draws everything larger (on a 874 x 402
landscape phone about 1.8x). Desktop and tablets (taller than 500) are unchanged. Tests: `Scenarios.fix_pass`
(offline, `src/server/ServerTest/FixPassTests.luau`) and the Studio UI scenario `ui_fix_pass`.
- What an open panel may cover on a phone: only the HUD inside the band, that is the Race anchor, the TURBO bar, the Money
  read-out and the weather icon (`UiSpec.PhoneBand.Covers`), plus the active potion bottles (weather icon and potions:
  owner 2026-12-08, picked "Merge as built (Recommended)"; the potion exemption is approved but not yet in `Covers`,
  since no test opens a panel with a potion active on a phone), and only when it hides them: drawn above, its opaque surface over the whole overlap (the read-out rule). Every other overlap still fails
  `ui_layout`, and desktop checks are unchanged. `ui_layout` judges phone panels against this band (top inset + 8,
  bottom - 8) and its layout model (`UiShopMarket.Band`) uses the same rect.

## HUD exception (owner 2026-11-24, design doc 4.46 "HUD look")
- The always-on HUD is not part of this redesign, in World 1 and World 2 alike: it skips option A
  (`Client/HudPlaque` is removed; no Plaque, Seal or Lacquer dressing, no wooden Turbo bar, no kit fonts) and keeps its
  look from before this redesign. HUD option A (`hud_a` above) is withdrawn and kept as history. Panels, popups, toasts
  and the boss event UI are unchanged: they keep the handscroll and the kit in both worlds.

## Hookup
- Panels opt in with the `Handscroll` attribute; `PanelSwitch` then runs the unroll in place of `openMotion` /
  `closeMotion`. Summon, Team Select and Upgrades do not carry it.
- The shared skin changes at `AnimeSkin` and `PanelFrame`, keeping the instance names tests use (`PanelFrame`
  attribute, `Header`, `Title`, `Icon`, `Close`, `Face`).

## UI test rules (owner 2026-11-22)
- The per-panel header colour gradient check is removed: 4.46 headers have no fill.
- The panel "rounded" and "outline" checks are replaced by a handscroll check: each redesigned panel has a Handscroll
  with Paper and both rollers, and the paper shows at rest.
- The generated panel chrome model (Stats, Settings, Rebirth) in UiResponsive is updated with t3, when those headers
  move to the 4.46 layout.
- Roll result (owner 2026-11-22): stays without a card, as ROLL_ANIMATION_SPEC decision 4 says; only the NEW, +1 COPY
  and TURBO badges take the 4.46 look (the toasts frame's paper card is not built).
