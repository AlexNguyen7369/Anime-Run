# HUD Layout

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/client/HudChrome.client.luau`, `src/client/SafeInsets.client.luau`, `src/client/PanelBand.luau`,
`src/client/PanelSwitch.luau`, `src/client/PopupFocus.luau`, `src/client/PanelFrame.luau`, `src/client/UiMotion.luau`,
`src/shared/UiTheme.luau`, `src/shared/HudFormat.luau`, `src/client/ProgressionUi.client.luau`,
`src/client/BackpackUi.client.luau`, `src/client/MarketUi.client.luau`, `src/client/ShopUi.client.luau`,
`src/client/BoostDailyUi.client.luau`, `src/client/DuelUi.client.luau`, `src/client/NpcRacerView.client.luau`,
`src/client/RaceProgressMap.luau`, `src/client/RollToast/init.client.luau`,
`src/client/RollToast/RacerUiController.luau`, `src/client/RollToast/Ui/InventoryTabs.luau`, the UI harness
(`src/client/UiTest/UiSpec.luau`, `UiScenarios.luau`, `UiResponsive.luau`, `UiShopMarket.luau`, `UiContracts.luau`,
`UiAccessibility.luau`, `UiProgression.luau`, `UiBoostsRebirth.luau`) and `src/server/ServerTest/Scenarios.luau`.
The design doc names it in DD 4.46 "HUD look" (line 854).

Many code comments carry owner dates from October 2026 (the IVS fork period). Those dates are kept here as history.
Where the design doc does not hold the number, it is **proposed**.

Names from IVS: the Backpack is the player-facing "Items" (DD 4.40); "Racer" panels and `RacerHud` are the generated
IVS screens, kept by name.

## 1. HUD entries

DD 4.40 (line 574): "one column on the left edge holds Index, Items and Rebirth, top to bottom; one column on the right
edge holds Quests, Shop and Market. Daily and Settings stay as the top-right pills, Auto and Upgrade stay as the bottom
pair beside the LEVEL / TURBO LUCK bars, all with the Tab tilt icons. The red count badge stays at the icon's top-left (sakura pink since 2026-12-08, DD 4.46 "Neon dojo trim").
Panels (4.42) centre between the two columns, 8 px clear of each." DD 4.40 (line 575) then moves Market out: "the
right column holds Quests and Shop". DD 4.45 (line 686) adds "a new Summon button in the right column under Shop (key
letter G, **proposed**)".

`Client/HudChrome` builds every entry (one ScreenGui `HudChrome`, DisplayOrder 1, IgnoreGuiInset,
`src/client/HudChrome.client.luau:113-118`):

| Entry | Holder | Ref |
|---|---|---|
| Index, Items, Rebirth | `Grid`, left edge, anchor (0, 0.5), offset (14, -24) | `HudChrome.client.luau:163`, `:173-176` |
| Quests, Shop, Summon | `ShopColumn`, right edge, anchor (1, 0.5), offset (-14, -24) | `:164-165`, `:177-179` |
| Auto, Upgrade | `AutoSlot`, `UpgradeSlot`, beside the LEVEL / TURBO bars | `:169-170`, `:180-181` |
| Daily, Market, Settings | `TopRight` pills, 12 px from the right, 7 px down | `:292-298`, `:347-360` |
| Bosses, Team | second column, `RacerSecondColumn` ScreenGui | `src/client/BossEventUi.client.luau:223-228`, `:1079-1100` |

Sizes (DD 4.40: "Sizes and gaps are **proposed**"):

| Value | Code | Ref |
|---|---|---|
| Icon | 72 px square (**proposed**) | `HudChrome.client.luau:54` |
| Label band | 22 px, label text 19 px, outline 2.5 (**proposed**) | `:55`, `:218`, `:223` |
| Gap in a column | 8 px (**proposed**) | `:56` |
| Cell | icon + 12 wide, icon + label tall (84 x 94) (**proposed**) | `:57` |
| Bottom pair scale | 0.75 of a column cell (**proposed**) | `:171` |
| Badge | 26 px red circle, white 2 px ring, centred at (12, 8) on the icon's top-left | `:90-110` |
| Key letter | 16 px white, outline 2, top-right of the cell | `:230-245` |
| Bosses / Team gap | 8 px right of the left column (**proposed**) | `BossEventUi.client.luau:74` |

Rules the code keeps:
- Key letters (DD 4.40): Index X, Items B, Rebirth R, Quests Q, Shop P, Market M; Summon G (**proposed**, DD 4.45)
  (`HudChrome.client.luau:184-192`). Letters show only while a keyboard is the last input (`:258-271`). A key acts only
  when a click on the button could: not while the HUD, its row or the button is hidden (`:275-289`).
- The Bosses and Team buttons sit in a second column right of the left column, Bosses level with the Index / Items
  gap and Team level with the Items / Rebirth gap, with the column buttons' cell, icon and label sizes, phone scale
  included (DD 4.40 line 575; `BossEventUi.client.luau:1079-1096`).
- Summon and Bosses show from rebirth 1 (DD 4.36 line 438; `SidekickConfig.HudFromRebirth = 1`,
  `src/shared/SidekickConfig.luau:11`; `HudChrome.client.luau:250-255`).
- Badges: Upgrade counts `UpgradesBuyable`, Quests counts claimable quests, Rebirth counts free `StatPoints` (the stat
  point badge of DD 4.40 line 567), Daily shows "!" until today's claim (`HudChrome.client.luau:503-521`). A badge
  that appears pops and plays `BadgeNew`; a shown badge pulses (DD 4.20) (`:363-371`, `:470-481`).
- Auto (DD 4.40 line 570): green in both states; while `AutoRacing` is on the arrows spin round the still triangle; no
  spin during the 1 s press lock; it only fires `Remotes.SetAutoRace` (`:389-467`). Spin 200 deg/s, ease 3.5/s and the
  triangle's 8% breathing are **proposed** (`:412-414`). Under reduced motion a still ring replaces the spin (`:430`).
- In a boss event both columns hide; the pills and the Auto / Upgrade pair stay (DD 4.40 line 574;
  `HudChrome.client.luau:609-611`). The Team button hides with them (`UiSpec.luau:1108`).
- While the full-screen Upgrades tree is open the columns and the pills hide; the pair stays (`HudChrome.client.luau:606-611`).
  While the roll showcase is up the whole `HudChrome` hides (`:603-605`).
- Hover is scale only: hover 1.035, press 0.97, release back to 1, never an outline box. DD 4.20 (line 269):
  "hover grows, press shrinks, release pops back (sizes stay the HUD layout rule's 1.035 / 0.97, orchestrator
  default); disabled buttons do not move." Code: `src/client/RollToast/Ui/RacerMotion.luau:62`, `:76`;
  `UiSpec.luau:1170`.
- The look of every entry is the DD 4.46 "HUD look" (line 844): "the 4.40 Tab tilt icons with white outlined labels
  and key letters and no tile frame, dark round top-right pills, Money and Gems as gradient numbers with no plate ...
  Positions, sizes, key letters, badges and behaviour do not change (4.40, `HUD_LAYOUT_SPEC`)." Recoloured since
  2026-12-08 by DD 4.46 "Neon dojo trim" (`docs/UI_NEON_TRIM_SPEC.md`); positions and sizes here are unchanged.
- The Index is character discovery (DD 4.22, 4.29, 4.36, 4.38): its tabs are CHARACTERS, ENEMIES, SIDEKICKS and RELICS;
  consumables are used from the Items Misc tab, so the generated CONSUMABLES tab stays hidden and empty
  (`src/client/RollToast/Ui/InventoryTabs.luau:2-5`).
- `HudChrome` refreshes every 0.25 s and on every `PanelSwitch` change (`HudChrome.client.luau:625-634`).

## 2. Panels from the HUD, and "Market"

- A HUD entry only opens its panel through `PanelSwitch.Action` (`HudChrome.client.luau:225-229`, `:342-344`); the
  panel's own script owns everything else. Opening one registered panel closes the others (`src/client/PanelSwitch.luau:381-438`).
- Hand-built panels take the shared frame `PanelFrame.Attach` (`src/client/PanelFrame.luau:131`): the panel is marked
  `PanelFrame`, takes the opaque theme body and, since DD 4.46, the Scroll Dojo handscroll (`PanelFrame.luau:2-3`).
  Users: Market (`src/client/MarketUi.client.luau:599-600`), Shop (`src/client/ShopUi.client.luau:718-719`),
  Checkpoints (`src/client/UiTest/UiContracts.luau:88-89`), Daily (`src/client/BoostDailyUi.client.luau:129`).
- One frame for every panel and popup: DD 4.42 "Wider panels" (line 601): "every panel and popup frame is 1200 x 620
  design units". Code: `src/client/IndexAnimeStyle.luau:32` (`W = 1200, H = 620`; phone frame 650 x 420, **proposed**).
  The Items panel is 50 units taller (DD 4.46 "Items", **proposed**; `UiSpec.luau:989`).
- The look of every panel and popup is DD 4.46 (Scroll Dojo); this spec rules only where they sit (section 6).

**Market** (DD 4.40 line 575, DD 4.46 "Market"): a top-right pill styled exactly like the Daily pill, same size
(`HudChrome.client.luau:356-359`), opening the Market panel: art tabs for the `MarketConfig.Items` kinds (Aura,
Trail, Potion), a tile grid and a detail card (`MarketUi.client.luau:2-4`, `:105`; `src/shared/MarketConfig.luau:8-86`).
Buying and equipping go to the server (`MarketPurchase`, `MarketEquip`). On phones the grid and the detail card swap
(section 6).

## 3. Items (Backpack) and the Index header

- Items tabs: Misc (potions), Trails, Auras, Characters, Sidekicks, Relics (`src/client/BackpackUi.client.luau:137`).
  It opens on Characters (`:265`). Sidekicks and Relics show from rebirth 1 (DD 4.36 line 438; `:1172`).
- A potion tile asks the server to use one; a trail or aura tile picks it and the team slot buttons put it on a slot
  (DD 4.13 per-slot auras and trails); a character tile shows its details and spares; the Team is set in the Team
  panel, not here (DD 4.40 line 575, 4.45) (`BackpackUi.client.luau:2-8`).
- Character cards are the shared card of DD 4.22 (`Client/RosterCard`), least rare first by default.
- Tabs may shrink on phones to fit the rail. DD 4.27 (line 361): "Backpack tabs may shrink on phones to fit the rail,
  as Market's do (minimum scale 0.1)." Code mirror: `UiSpec.luau:976` (`PhoneMin = 0.1`, desktop `Min = 0.4`,
  **proposed**).
- The Index header tabs: section 1.

## 4. Settings look

Every Settings toggle is an ON / OFF switch on a dark track, ON green on the right, OFF muted on the left (off is not
an error); the whole track is the hit box (`src/client/RollToast/RacerUiController.luau:256-274`). The switch look
follows DD 4.46 ("Settings (lacquer ON / OFF switches)"). Colours and sizes are **proposed**.
- Audio rows (DD 4.58) sit in their own AUDIO category tab between SETTINGS and PLAYER PROFILE (lead 2026-12-23,
  **proposed**: 11 rows on one tab break the phone row height): SOUND (moved from SETTINGS), MASTER, MUSIC, SFX,
  AMBIENCE, ROLL SOUNDS. MASTER, MUSIC, SFX, AMBIENCE are lacquer sliders (dark track, green fill, round knob, value
  "70 %" at the right, step 5); ROLL SOUNDS is a two-segment pill (ALL / RARE+), the picked one green. Look and sizes
  **proposed**; owner reviews from a Studio capture.

## 5. Top-right pills and the bottom-right status strip

- Pills (DD 4.40): Daily, Market, Settings, left to right, in a row 12 px from the right edge and 7 px down, 8 px
  apart, 44 px tall, round, coloured by `docs/UI_NEON_TRIM_SPEC.md` (was dark (18, 18, 21) at 0.12 before 2026-12-08), (`HudChrome.client.luau:292-318`). Daily and
  Market are 146 px wide, so the "23:59:59" countdown never resizes the row (`:309`, `:347-359`); Settings is a
  44 px round button (`:360`). All **proposed**.
- The Daily caption reads "Daily" while today's reward is unclaimed, else the time to the next UTC day
  (`:507-521`).
- Phones (viewport height 500 or less) scale the row by 0.8 (**proposed**, `:529`).
- Bottom-right status strip (`src/client/ProgressionUi.client.luau:123-150`): the weather icon sits 8 px from the
  right edge (140 px on phones, **proposed**); active potion bottles sit in a row left of it (52 px further in),
  each 64 x 74 (**proposed**, `:166`), one bottle per category showing the strongest active tier. Under each bottle
  its time left: "1h 5m", "9m 33s", "42s" (`:154-163`). The server owns the expiry attributes.

- Run lane (UI fix pass; approved, owner 2026-12-08, picked "Merge as built (Recommended)", design doc 4.46 "HUD look" exceptions; it moves and may
  shrink a HUD element; every value **proposed**): during a race the race map
  card (`RacerHud/RaceMap`: its title row, the progress canvas with the YOU and rival markers, TIME and PB) sits in a
  lane on the right: its top 8 px under the World label (under the pills where there is no World label), its right edge
  8 px left of the right column, never into the centre third of the screen (where the runner is) and 8 px above the
  Turbo bar. Where the lane is smaller than the card, the card scales down, to no less than 0.4 of its size
  (`src/client/RaceProgressMap.luau:488-547`). Screen space only: rivals' billboards are not judged.
- Compact roll (`RollToast` `fitCompact`): it stays at the top centre. Phone limits (approved,
  owner 2026-12-08, picked "Merge as built (Recommended)"; **proposed**): on phones (viewport height 500 or less) its bottom
  stays within the top 30 % of the screen (the figure shrinks to fit), and while the race map shows, its right edge
  stays 8 px left of the card (`src/client/RollToast/init.client.luau:46-47`, `:1464-1484`).
- Team row stamina seconds (`TeamHud`; approved, owner 2026-12-08, picked "Merge as built (Recommended)",
  design doc 4.40; **proposed**): the number moves from the circle's
  bottom-left to its left middle (12 px out), whole, off the Turbo bar and the Auto button; a frame where the active
  circle's growth would still bring it onto either lifts it 2 px clear.
- The three items above were lead proposals in `docs/OWNER_QUESTIONS.md` "2026-12-08 UI fix pass", answered by the owner the same day.

## 6. The panel band, overlap and dim

**Band.** DD 4.42 "Panel size" (line 600): "the band a panel fills reaches 24 px above the hidden Race anchor and
4 px above the TURBO bar (`Client/PanelBand` REACH_UP / REACH_DOWN, placeholders), still 8 px clear of the icon grid
and the Shop column". `Client/PanelBand.Rect` (`src/client/PanelBand.luau:15-67`) measures the HUD and hands the numbers
to `Shared/PanelBandMath.Rect` (`src/shared/PanelBandMath.luau:30-43`), which runs offline:

| Edge | Rule | Ref |
|---|---|---|
| Left / right | 8 px (`GAP`) past the wider of the two columns' inner edges (badges and letters included), same margin both sides so the panel stays centred | `PanelBandMath.luau:9`, `:32-33`; columns measured at `PanelBand.luau:29-42` |
| Top | Race anchor bottom + 8 - 24 (`REACH_UP`, **placeholder**), never above the inset + 8 | `PanelBandMath.luau:10`, `:41` |
| Bottom | TURBO bar top - 4 (`REACH_DOWN`, **placeholder**); above the Money read-out where it reaches into the band | `PanelBandMath.luau:11`, `:37-42`; Money at `PanelBand.luau:46-56` |
| Phone (viewport height <= 500, `PanelBandMath.IsPhone`) | Top: inset + 8; bottom: screen bottom - 8 (over the TURBO bar and Money); left and right as above (owner 2026-12-08, numbers **proposed**, `docs/UI_SCROLL_SPEC.md` "Phone band") | `PanelBandMath.luau:12-17`, `:34-36` |

`Band.Fit` keeps a panel centred in the band, at most its max width, never larger than the band and with no minimum
size (`PanelBand.luau:79-94`). The generated Racer panels use the same rect with their own UIScale
(`RacerUiController.luau:2101-2134`, `fitPanels`). Band panels: `UiSpec.luau:979-997`.

**Footer plates under a panel UIScale (2026-12-09).** A footer lacquer plate (`IndexAnimeStyle` `Dojo.FooterPlate`:
Rebirth, Stats, Settings, Index, Quests) is sized in its panel's units from the text's screen px divided by the UIScales
above it (`UiTheme.FooterPlateUnits`, `UiTheme.FooterPlateHeightUnits`): pad x 2 of plate each side of the text, and never
under 3 px above and below on screen (**proposed**). Before this the plate added screen px to units and was narrower than
its text under a UIScale below about 0.72 (lead's Studio run: "REBIRTH LEVEL 20" 88 px on a 78 px plate at 1271x601).
Checks: `tools/lune/ui_theme_check` section 6, Studio `ui_fix_footer_plate` (2 px or more a side, **proposed**).

**Exempt.** Full-screen pages are not in the band and may cover the HUD: the Upgrades tree, Team Setup and the
Summon page (`UiSpec.luau:1180-1184`; DD 4.33 "Upgrades has no EXIT and hides the HUD buttons while open"; DD 4.45).

**Overlap and dim.** DD 4.42 (line 596): "an open panel or popup may overlap the HUD buttons of the second left
column (Bosses, Team) and draws above them ... Every open panel and popup dims the world behind it, lightly: the
existing world dim (owner 2026-10-20, `Client/HudChrome` `PanelDim`: under the HUD, so the HUD stays bright and its
buttons stay pressable) now shows for every panel and popup without exception, at 35% black (**proposed**)".
- `PanelDim` is one ScreenGui at DisplayOrder 0 with a full-screen, non-interactive Frame at transparency 0.65
  (`HudChrome.client.luau:119-134`). It is on while `PanelSwitch.Dimmed()` holds: a registered panel is open or a
  popup registered with `PanelSwitch.DimWith` shows (`src/client/PanelSwitch.luau:58-76`; `HudChrome.client.luau:612`).
- The second column has its own ScreenGui at DisplayOrder 1, under every panel's (2 and up) and above the dim
  (`BossEventUi.client.luau:221-228`).
- The read-only session notice (DD 7 D-09, owner 2026-11-30) is its own ScreenGui `ReadOnlyNotice` at DisplayOrder 63,
  over every panel and popup, a plate at the top centre that never takes a click; it exists only while the session is
  read-only (`src/client/ReadOnlyNotice.client.luau:1-16`; sizes **proposed**). Rules: `docs/SAVE_SPEC.md` section 5.
- A panel's own backdrop is a non-interactive Frame, so the HUD stays clickable; a click that no GUI handled closes
  the panel (DD 4.33 "panels close on outside click (Duel excluded)"; `src/client/PanelFrame.luau:199-201`).
  Transparent full-screen click-catchers are not "visible buttons" (`UiSpec.luau:4580-4581`).

**Hidden while a panel is open.**
- The compact roll hides while any panel is open; the roll keeps playing (`src/client/RollToast/init.client.luau:854-870`).
- The Daily `Status` line hides while a panel is open and at heights of 500 or less; a claim's answer shows inside
  the panel instead (`BoostDailyUi.client.luau:260`, `:370-374`).
- The Daily panel has one layout on every screen: the desktop one (three columns of Days 1 to 6, Day 7 as a fourth),
  also on phones and short windows; no Day-7-below-the-grid phone layout (DD 4.46 "Daily rewards", owner 2026-12-22;
  `BoostDailyUi.client.luau` `placeDaily`).
- The Daily panel's footer plate shows the count line (DD 4.46 "Daily rewards", owner 2026-12-24, "go ahead with your rulings to the questions"; wording
  **proposed**), from `dailyFooter` (`src/client/BoostDailyUi.client.luau:560-574`), with n of the 7 days: before
  today's claim `string.format("DAY %d OF %d · CLAIM TODAY'S REWARD!", nextDay, days)`; after it
  `string.format("DAY %d OF %d · NEXT REWARD IN %dh %02dm", streak, days, hours, minutes)` (the time to the next UTC
  day; streak at least 1). Example: "DAY 3 OF 7 · NEXT REWARD IN 5h 07m".
- The Auto / Upgrade pair: DD 4.27: it stacks at viewport height 400 or less (`StackMaxHeight`) and hides while a
  panel is open at 500 or less (`PanelBandMath.PHONE_MAX_HEIGHT`, the phone band; owner 2026-12-09, was 400). Taller
  screens keep it drawn. Code: `HudChrome.client.luau` (`stacked`, `hideUnderPanel`); tests: `UiSpec.HiddenWhilePanelOpen`
  "phone_band".
- The team row (`TeamHud`, the three circles above TURBO LUCK, with `RacerHud/Level/Team/OpenTeam`): DD 4.27, owner
  2026-12-21: hides while a panel is open at viewport height 500 or less (`PanelBandMath.PHONE_MAX_HEIGHT`), and shows
  again when the panel closes; taller screens keep it drawn. Tests: `UiSpec.HiddenWhilePanelOpen` and `ui_hitboxes`.

**Phones and tablets.** DD 4.27: "Phone and tablet HUDs shrink; desktop never does ... The Auto / Upgrade
pair (4.40) may shrink on 4:3 tablets."
- Phone = viewport height 500 or less (`PhoneMaxHeight`). The columns scale by 0.68 and sit 8 px from the edges,
  offset -20 (**proposed**) (`HudChrome.client.luau:522-531`).
- Pair beside the bars (taller than 400): each icon centred on the gap between LEVEL and TURBO, 10 px outside them
  (**proposed**) (`:574-579`). Stacked (400 or less): above the bars, bottom 6 px over the LEVEL top or the Money
  top, 6 px outside the bars (**proposed**) (`:564-573`).
- The pair shrinks about its anchor in 2% steps until it clears Money and Gems, never below 30% of its scale
  (**proposed**) (`:580-601`). Where nothing overlaps (desktop) it keeps its scale.
- Phone Market: the grid only; tapping a tile swaps in the detail card, whose BACK swaps back. Desktop shows both
  (`MarketUi.client.luau:288-289`; `UiSpec.luau:966-971`).

**Chat.** The Roblox chat window starts collapsed so it never covers the left column; the chat button opens it. On
join the client keeps collapsing it until it has stayed closed for 3 s, at most 30 s (`HudChrome.client.luau:30-49`).

## 7. Safe area, gamepad focus and reduced motion

- **Safe area.** Every player ScreenGui uses `ScreenInsets = DeviceSafeInsets`, set as it is added
  (`src/client/SafeInsets.client.luau:10-20`).
- **Exempt.** Full-screen dims and overlays bleed edge to edge (`ScreenInsets.None`): `PanelDim`, `LoserScreen`,
  `RollShowcase`, `NpcIndicator`, `RelayFlash` (the relay hand-off veil, `docs/RELAY_SPEC.md` 7) (`SafeInsets.client.luau:8`;
  `UiSpec.Accessibility.FullBleed`, `UiSpec.luau:4576`).
- **Gamepad focus.** On gamepad an opened panel takes the selection and keeps it inside (a selection group); B goes
  through the panel's Back; closing gives the previous selection back (`PanelSwitch.luau:78-169`). Popups outside the
  switch (`Client/ItemMenu`, `Client/RollOptions`) do the same through `Client/PopupFocus`
  (`src/client/PopupFocus.luau:1-4`). Mouse, touch and keyboard are untouched. Escape backs out of an open registered
  panel (`PanelSwitch.luau:563-569`).
- **Reduced motion.** DD 4.20 (line 265): "every animation goes through `Client/UiMotion`, so Roblox Reduced Motion and
  the in-game REDUCED EFFECTS land it at once." `UiMotion.Reduced()` is the one check (`src/client/UiMotion.luau:27-29`);
  `UiMotion.Create` makes a reduced tween take 0 s (`:32-34`). DD 4.20 "Low-end default" (line 276) sets REDUCED
  EFFECTS on at first for low graphics or small touch screens.

## 8. Theme and number formats

**Theme.** One token set, `Shared/UiTheme` (`src/shared/UiTheme.luau:1-9`): font FredokaOne, outline (18, 22, 43),
corner radii 8 / 12 / 16. The palette is **placeholder** (`:11-63`). `UiTheme.Apply` puts code-built screens on
FredokaOne and the token radii, now and for later children (`:301-307`), but leaves any text carrying an `AnimeRole`
attribute alone (`:283-285`): panels, popups, toasts and banners take the DD 4.46 Scroll Dojo fonts ("Permanent
Marker titles, Kalam Bold buttons, Titillium Web body"). FredokaOne stays the HUD font (DD 4.46 "HUD look").
`UiTheme.Plate` (navy gradient, coloured glow edge) and `UiTheme.Body` (opaque panel body) are the shared surfaces
(`:225-247`).

**Numbers.** Every number goes through `Shared/HudFormat`; nothing is formatted by hand.

| Helper | Output | Ref |
|---|---|---|
| `Short` | 3 significant digits, lowercase suffixes k m b t qd qt sx sp oc no dc, "1.2e45" past them, "inf" | `src/shared/HudFormat.luau:40-60` |
| `MoneyText` | "$999" below 1k, "$1.2m" from `SUFFIX_FROM` = 1e3 (**placeholder**) | `:20`, `:63-68` |
| `SpeedText` | full digits with commas below `SPEED_SUFFIX_FROM` = 1e6 (**placeholder**), then `Short` | `:21`, `:25-30` |
| `Multi` | "x1.5", "x2", "x1.25" (2 decimals, trailing zeros cut); from 1000 "x1k", "x100b"; bad input "x1" | `:71-79` |
| `Odds` | "1 in 1,000", "1 in 2.5qd"; with luck, chance / luck, never below 1 in 1; bad input "1 in ?" | `:84-92` |
| `RateText` | "42 studs/s" | `:100-102` |

Bad input (NaN, negative, infinite) shows 0, "$0" or "x1". Counts in bags are shortened the same way ("x1.2k").
The Speed stat and its read-out are retired (DD 4.13, owner 2026-11-01); `SpeedText` stays for plain counts and
cruise, and `GainText` (section 10) is kept but has no live caller.

**Odds format.** DD 6 (line 1052, U23, owner 2026-11-30, approved as recommended): "the odds of an outcome are
written as a percentage wherever they are listed (Details, the summon page's rates, the Featured Banner), through one
shared formatter at Details' precision, so one outcome reads the same text on every surface; a list is rounded so it
sums to exactly 100%. The "1 in N" text on Index tiles stays (`MONETIZATION_SPEC`)." `HudFormat.Odds` is the "1 in N"
text. The percent lists go through `Shared/OddsFormat` (4 decimals, largest-remainder shares; `src/shared/OddsFormat.luau`):
the summon page's rates (`src/client/SummonScroll.luau:105-106`) and the Sidekick Details and Featured Banner
(`src/client/SummonPanels.luau:119-129`, `:374`, `:486`). DD 6 (line 1056, owner 2026-11-30, "Both show pity odds"):
while a pity tier is due, those surfaces show the pity odds the next summon rolls at (`SidekickConfig.ShownOdds`,
`src/shared/SidekickConfig.luau:365-394`); otherwise the rotation's base odds. The character roll's Details keeps its
own formatter (section "Open").

## 9. Read-outs

- Money and Gems are gradient numbers with no box, Gems directly under Money, bottom-left (DD 4.40 line 576; DD 4.46
  "HUD look"). Code: the generated plate and the UNBANKED row are removed and `MoneyValue` takes a light-green to
  `MoneyDeep` gradient (`RacerUiController.luau:63-68`); Gems are blue (`:69-71`).
- The shown numbers count up towards the server's values through `HudFormat.Approach` (`RacerUiController.luau:2167-2179`):
  smooth, at rate 8 per second (**placeholder**, `HudFormat.luau:6`), never overshooting, never counting down while
  the value rises. The text may trail the server by about one 0.5 s step, never lead it (`UiScenarios.luau:5858-5859`).
- A payout shows "Cashed out +$X" by the Money counter (DD 4.40 line 576; DD 2 step 4).

## 10. Motion presets

DD 4.20 (lines 264-275) and DD 4.33 rule the motion; its timings are **proposed** placeholders. `Client/UiMotion`
presets, each landing at once while reduced (`UiMotion.luau:36-37`):

| Preset | Code | Ref |
|---|---|---|
| Panel open | scale 0.9 -> 1, Back easing, fade in, 0.2 s; list items cascade 0.03 s apart, at most 12 | `PanelSwitch.luau:176-178`, `:274`; `UiMotion.luau:265-278` |
| Panel close | scale to 0.95, fade out, 0.12 s, then hide | `PanelSwitch.luau:176`, `:312` |
| Scroll Dojo panel | unrolls from its centre (DD 4.46 line 811); reduced: a short fade | `PanelSwitch.luau:263-267` |
| Pop | grows 12% in 0.07 s, back in 0.11 s (about 0.18 s) | `UiMotion.luau:67-92` |
| SlideIn | from an offset, Back easing, 0.25 s, with fade | `:94-112` |
| Pulse | loops to a goal and back; stops while reduced, and in Studio while the LocalPlayer attribute `UiTestHoldPulses` is set (ui_layout measures under it) | `:156-162` |
| Float | "+$1.2m" rises 46 px and fades over 1.1 s, removed at 1.15 s | `:359-387` |
| Slam | from scale 1.5 to rest, Back easing, 0.18 s | `:389-406` |
| Fill | bar tween 0.2 s | `:408-415` |

- A red badge pops when its count changes, never every refresh (`HudChrome.client.luau:469-481`).
- DD 4.46 (line 811) replaces 4.20's panel open and close "for every redesigned panel and popup". A panel without a
  handscroll still uses the 0.9 / 0.95 scale.
- Banners: the duel result is a mini banner, green on a win, red on a loss, navy otherwise
  (`src/client/DuelUi.client.luau:165-170`); the loser card keeps the 1200 x 620 aspect
  (`src/client/NpcRacerView.client.luau:161-164`). Their look is DD 4.46 (paper slips, lacquer plates).
- `HudFormat.GainText`: one decimal below 10 (".0" dropped), else `SpeedText` (`HudFormat.luau:32-38`). Dormant with
  the Speed read-out (DD 4.13).
- An exit animation never delays a hide that must be instant (`src/client/RaceProgressMap.luau:336`).

## Open
- Market key letter: DD 4.40 line 575 "Its key letter M stays". The code keeps M as a key but draws no letter on
  the Market pill, as on Daily (`src/client/HudChrome.client.luau:267`). Owner question: should the pill show the M?
- Fixed (commit c4bc1f5c): U23 (owner 2026-11-30, DD 6 line 1052). The summon page's rates, the Sidekick Details and
  the Featured Banner write odds through the one formatter `Shared/OddsFormat` at Details' precision
  (`src/client/SummonScroll.luau:105-106`, `src/client/SummonPanels.luau:128`, `:374`, `:486`); tests
  `sidekick_odds_one_format_rates`, `sidekick_odds_one_format_featured` (`src/client/UiTest/UiSidekicks.luau:1272`,
  `:1285`). Done pending owner (commit b6ccdac5): the character roll's Details (`Client/RollOptions`) now
  writes every outcome through `OddsFormat.Significant` (`src/shared/OddsFormat.luau:69-78`, `src/client/RollOptions.luau:299`):
  its own Details precision, 3 significant digits however small, so no rollable character reads "0.00%" (today's text,
  **proposed** precision). Checks `odds_significant_*` (MonetizationTests), `reply_format_check`, Studio
  `ui_roll_odds_one_format`. Owner question (`docs/OWNER_QUESTIONS.md` "2026-11-30 fa-econ2"): `OddsFormat` now has two
  precisions (4 decimals for Sidekicks, 3 significant digits for characters); does that meet DD 6 "one shared
  formatter at Details' precision"? Also: `GachaConfig.OddsPercents` gives row 1 the remainder and `Significant`
  rounds it again, so the shown character list may not sum to exactly 100% (DD 6 "a list is rounded so it sums to
  exactly 100%"); not checked by a run.
- Counter count-down: DD 4.20 line 272 "HUD counters (Money, Gems) count up / down over ~0.3 s". Code counts up only
  and snaps down at once (`src/shared/HudFormat.luau:116-118`). No ruling.
- Dim for every panel: DD 4.42 line 596 "now shows for every panel and popup without exception". Code turns the
  world dim off while the Summon page is open (`src/client/HudChrome.client.luau:612`), and `Client/ItemMenu` uses its
  own 45% `Scrim` instead of `PanelDim` (`src/client/ItemMenu.luau:85-88`). No ruling; the Summon page is full screen,
  so the first may be moot.
- Tablets: DD 4.27 line 359 "Phone and tablet HUDs shrink". Code shrinks the columns and pills only at viewport
  height 500 or less (`HudChrome.client.luau:523-529`); a tablet taller than 500 keeps full size, only the Auto /
  Upgrade pair may shrink. Question for the owner: is that the rule?
- Panel open scale (comment only, from `docs/OWNER_QUESTIONS.md`): DD 4.20 line 267 "scale 0.9 -> 1". Code uses 0.9
  (`src/client/PanelSwitch.luau:274`; `UiSpec.luau:1578`), but the comment at `src/client/UiTest/UiSpec.luau:70`
  still says 0.92. No behaviour differs.
