# UI bug audit (client), commit a1e72285

Read-only audit by code trace. Nothing was run in Studio, so no finding was seen on screen. "Confirmed by trace" means
every step of the path was read in the code (client, and server where server state is claimed). "Plausible" means the
code path is traced but the visible result depends on engine behaviour, timing or a measured width that was not run.
Offline tools (lune, selene, stylua) cannot exercise these paths and were not used as evidence.

Counts: critical 0, high 1, medium 10, low 14 (25 findings).

Test conventions used below (from the repo): a scenario is `function scenarios.ui_<name>(res)` in a
`src/client/UiTest/Ui<Area>.luau` module built with `Module.Build(h)`, checks are `h.check(res, name, value, limit, pass)`,
the name is added to `UiScenarios.Names`, server state comes from a fixture in
`src/server/ServerTest/UiTestSetup.server.luau`, and device-only scenarios go in `UiSpec.ManualScenarios`. Viewport names
are `UiSpec.Viewports` entries: "current" (live Studio view), `phone_landscape` 844x390, `phone_small_landscape` 667x375.
Every test below fails today by the trace and passes once the one-line fix is in.

Areas with no finding: ResetOnSpawn (every ScreenGui and BillboardGui sets it false), double binding of
MouseButton1Click plus Activated (none), HudFormat number formatting (NaN, negative, inf, 999.96k rollover handled),
timers (no "0:60" or negatives), boss overlays and camera after an abnormal event end, server-built billboards
(TextScaled, MaxDistance set), PanelSwitch open/close/guard state machine.

---

## High

### U01 Daily Rewards shows the wrong day after a missed day
- Severity: high. Confidence: confirmed by trace (client and server).
- File: src/client/BoostDailyUi.client.luau:564-576 (also :537, :596); server rule src/server/DailyLoginService.luau:99.
- Cause: the server restarts the streak at Day 1 unless `DailyLast == today - 1`; the client draws sealed cards, the
  glowing card, the footer and the button from `DailyStreak + 1` without looking at `DailyLast`.
- Steps: claim three days in a row, skip one UTC day, join. The popup shows Days 1-3 sealed, Day 4 glowing, "CLAIM DAY 4".
  Press it: the reply is "Claimed Day 1" and the Day 1 potion is granted. With streak 6 the popup promises Day 7
  "GUARANTEED RARE" and pays Day 1.
- Fix: derive the shown day from the same rule as the server (streak counts only when DailyLast is yesterday or today).
- Test: `ui_daily_missed_day_shows_day_1`, in src/client/UiTest/UiBoostsRebirth.luau, viewport "current".
  Fixture sets DailyStreak 6 and DailyLast = today - 2. Open Daily.
  Assert `DailyBoosts/ModalBackdrop/Modal/Content/Claim.Text == "CLAIM DAY 1"` and no `RewardCards/Day1..Day7` card
  shows its completed seal.

## Medium

### U02 RacerHud reappears under the open Upgrades tree on the next roll
- Severity: medium. Confidence: confirmed by trace.
- File: src/client/RollToast/init.client.luau:860-862 (overrides src/client/RollToast/RacerUiController.luau:1286).
- Cause: RacerUiController hides RacerHud while "Upgrades" is open, but `refreshToast` sets `hud.Enabled = true` on
  every roll phase with no Upgrades check; the tree's background is 0.38 transparent, so the HUD shows through.
- Steps: auto roll on, open Upgrades, wait one roll (2-3 s). Money, Gems, the TURBO LUCK bar and the team row come back
  behind the tree and stay until it closes.
- Fix: keep the Upgrades condition in the one place that writes RacerHud.Enabled.
- Test: `ui_upgrades_hud_stays_hidden`, src/client/UiTest/UiProgression.luau, viewport "current".
  Open "Upgrades" with auto roll on, wait until `RollToast` attribute `Phase` has left and returned to "Idle" once.
  Assert `PlayerGui.RacerHud.Enabled == false` at every sampled frame while `PanelSwitch.IsOpen("Upgrades")`.

### U03 Rebirth footer "REBIRTH LEVEL n" is stale after a rebirth
- Severity: medium. Confidence: confirmed by trace (after rebirth); plausible (reads 0 for a returning player on join).
- File: src/client/RollToast/RacerUiController.luau:1086 (triggers at :1020-1028; listener at :579 does not cover it).
- Cause: the footer text is written only in the layout callback, which runs on size, position and viewport changes, not
  on `RebirthLevel`.
- Steps: open Rebirth, press REBIRTH. Rewards and bar move to the next level; the footer still shows the old level, also
  after closing and reopening, until the window is resized.
- Fix: rewrite the footer in `refreshRebirth`.
- Test: `ui_rebirth_footer_follows_level`, src/client/UiTest/UiBoostsRebirth.luau, viewport "current".
  With Rebirth open, fixture changes RebirthLevel 0 to 3, wait 2 frames.
  Assert the `RacerRebirth` panel's `AnimeFooterLine.Text == "REBIRTH LEVEL 3"`.

### U04 An emphasized roll opens the roll view on top of an open panel
- Severity: medium. Confidence: confirmed by trace. How to resolve it is an owner choice.
- File: src/client/RollToast/init.client.luau:995-998 and :1208-1210.
- Cause: `openEnlarged` closes only Index, Stats, Settings and Rebirth; Shop, Market, Daily, Backpack, Team,
  Checkpoints, Upgrades, Sidekicks and the duel panels stay open under RollShowcase (DisplayOrder 14) and its
  full-screen Backdrop takes their taps.
- Steps: leave Shop (or Team Setup, Backpack, the Summon page) open with auto roll on and land an emphasized roll. The
  roll view covers the panel; a tap meant for the panel hits "Tap anywhere to close"; the panel is still open after.
- Fix: one rule for every registered panel (close, defer or stay compact).
- Test: `ui_emphasized_roll_never_over_panel`, src/client/UiTest/UiContracts.luau, viewport "current".
  Open "Shop", fire the existing emphasized RollResult fixture.
  Assert never both `PlayerGui.RollShowcase.Enabled == true` and `PanelSwitch.AnyOpen() == true` during the roll.

### U05 Closing the duel track picker does not cancel the request
- Severity: medium. Confidence: confirmed by trace (client and server).
- File: src/client/DuelUi.client.luau:305-307; server src/server/DuelService.luau:142-143, :237, :350-353.
- Cause: X, Escape or opening another panel closes PickPanel silently; the server has no cancel action, so both players
  stay in a duel record until PICK_TIMEOUT (15 s).
- Steps: A holds the Duel prompt on B, the PICK A TRACK panel opens, A presses X and challenges again. A sees "PLAYER IS
  BUSY" although nobody duels, then about 15 s later a "DUEL CANCELLED" toast with no panel open. A third player
  challenging B in that window is refused the same way.
- Fix: send a cancel when the picker closes without a pick.
- Test: `ui_duel_pick_close_cancels`, src/client/UiTest/UiDuel.luau, viewport "current" (remote spy).
  Show PickPanel through the PickTrack fixture, press `DuelUi/PickPanel/Close`.
  Assert the spy recorded one Duel remote call with a cancel action within 0.5 s.

### U06 Gamepad cannot reach the item menu, confirm dialog or picker opened from the Backpack
- Severity: medium (gamepad only). Confidence: confirmed by trace of the code; selection-group behaviour not run.
- File: src/client/ItemMenu.luau:76-82 (no SelectedObject write anywhere in the file); src/client/PanelSwitch.luau:143.
- Cause: opening the Backpack traps selection in its panel; ItemMenu lives in its own ScreenGui `RacerItemMenu`, never
  takes the selection and the Backpack has no Back hook, so B closes the whole Backpack.
- Steps (gamepad): open Items, press A on a Sidekick. The menu shows but the D-pad stays on the tiles; Equip and Sell
  cannot be reached; B closes the Backpack. Equip, sell, open chest, sell spares, awaken and mass sell cannot be finished.
- Fix: move the selection into the menu on open and register a Back that closes it first.
- Test: `ui_item_menu_gamepad_focus`, added to the manual `ui_gamepad_focus` group in src/client/UiTest/UiAccessibility.luau,
  viewport "current" with PreferredInput Gamepad.
  Open Backpack, press a Sidekick tile.
  Assert `GuiService.SelectedObject:IsDescendantOf(PlayerGui.RacerItemMenu)`; then ButtonB and assert
  `RacerItemMenu.Enabled == false` and `PanelSwitch.IsOpen("Backpack") == true`.

### U07 A duel invite held back by Team Setup's unsaved-draft question opens later as a dead panel
- Severity: medium. Confidence: confirmed by trace.
- File: src/client/PanelSwitch.luau:388-390 and :464-473; src/client/DuelUi.client.luau:175-181, :222-226.
- Cause: Toggle("DuelInvite") stops on Team's close guard and stores it in `afterGuard`; the invite's timeout and the
  server's Cancelled call `PanelSwitch.Close`, which does nothing for a panel that is not open and does not clear
  `afterGuard`; `ForceClose("Team")` later opens it.
- Steps: B opens Team and changes a slot without deploying. A challenges B. B sees the Deploy / Discard question appear
  by itself and no request. After more than 16 s B presses Discard: the DUEL REQUEST panel opens for an invite the server
  already cancelled; ACCEPT does nothing.
- Fix: Close on a pending `afterGuard` name drops it.
- Test: `ui_duel_invite_not_shown_after_expiry`, src/client/UiTest/UiDuel.luau, viewport "current".
  Team open with a draft change, fire the Invite fixture, fire Cancelled (InviteTimeout), press Team's Discard, wait 1 s.
  Assert `DuelUi/InvitePanel.Visible == false`.

### U08 Daily popup auto-opens at 00:00 UTC over anything and closes the player's panel
- Severity: medium. Confidence: confirmed by trace.
- File: src/client/BoostDailyUi.client.luau:852-854 (showDaily at :549-556 calls PanelSwitch.Toggle("Daily")).
- Cause: the once-a-second loop checks only new-player and data-loaded holds; not an open panel, a boss event, a duel,
  the roll view or the Sidekick reveal.
- Steps: be in the Summon page, Shop, Backpack or a boss event at 00:00:00 UTC having claimed the day before. Within 1 s
  the open panel closes and Daily Rewards opens. With an unsaved Team draft the Deploy / Discard question appears by
  itself and Daily is not auto-shown again that day.
- Fix: hold the auto-open while `PanelSwitch.Dimmed()` or an event attribute is set, and only then record the day.
- Test: `ui_daily_auto_open_waits_for_panel`, src/client/UiTest/UiBoostsRebirth.luau, viewport "current".
  Open "Shop", fixture sets DailyLast = today - 1 (unclaimed) with the auto-shown day cleared, wait 2.5 s.
  Assert `PanelSwitch.IsOpen("Shop") == true` and `DailyBoosts/ModalBackdrop.Visible == false`.

### U09 Open Quests view never redraws; HUD badge and panel disagree
- Severity: medium. Confidence: confirmed by trace.
- File: src/client/BoostDailyUi.client.luau:691-692 (the file's only attribute listener, :830, is AutoRacing).
- Cause: quest progress is read once when the view is drawn; nothing listens to `QuestDailyProgress` /
  `QuestWeeklyProgress` / the Claimed attributes, while HudChrome's badge does.
- Steps: with auto race on and a Races quest one short, open Quests and leave it open. On the win the Quests tile badge
  shows 1, but the open row still reads "n-1 / n" with a grey LOCKED button and the footer says "0 READY".
- Fix: redraw the Quests view when the quest attributes change while it is shown.
- Test: `ui_quests_open_view_follows_progress`, src/client/UiTest/UiBoostsRebirth.luau, viewport "current".
  Open Quests (Daily tab), fixture raises one quest's progress to its target, wait 0.5 s.
  Assert that quest row's `Claim.Active == true` and its `Progress.Text` shows target / target.

### U10 "Full-bleed" dims and overlays do not reach under a notch
- Severity: medium (notched phones). Confidence: plausible (engine rule: IgnoreGuiInset = true is DeviceSafeInsets;
  only ScreenInsets = None covers the whole window, as the repo's own NpcIndicator comment says).
- File: src/client/SafeInsets.client.luau:7-12; guis at src/client/HudChrome.client.luau:112-117 (PanelDim),
  src/client/NpcRacerView.client.luau:162-167 (LoserScreen), RollShowcase.
- Cause: SafeInsets only skips the FULL_BLEED names; nothing sets them to `ScreenInsets.None` (only NpcIndicator does),
  so they stay inside the safe area. The same holds for covers that are not in the list at all: the UiTransition wash,
  the LoadingScreen, ArrivalFlow's cover and the Daily / StarterPick backdrops.
- Steps: on a notched phone in landscape open any panel: the world dim stops short of the notch side, leaving an undimmed
  strip; the loser screen, roll view dim, page wash and loading screen show the world in the same strip.
- Fix: set ScreenInsets None on the full-bleed guis and on the covering layers.
- Test: `full_bleed_guis_cover_screen`, a check added to the manual `ui_safe_insets_notch` scenario in
  src/client/UiTest/UiAccessibility.luau, viewport: Device Simulator iPhone 14 landscape.
  For each name in `UiSpec.Accessibility.FullBleed`, assert the gui's `AbsoluteSize` equals the AbsoluteSize of a probe
  ScreenGui with `ScreenInsets = None` (within 0.5 px).

### U11 Gamepad: Auto Sell popup from Settings is outside the trapped selection, with no Back path
- Severity: medium (gamepad only). Confidence: plausible (code traced; selection-group behaviour not run).
- File: src/client/RollToast/RacerUiController.luau:608; src/client/RollOptions.luau:47-51, :185; src/client/PanelSwitch.luau:143.
- Cause: the popup is in ScreenGui `RollOptions`, not registered with PanelSwitch, takes no selection and has no B or
  Escape handler. The Details popup and the enlarged roll view have the same gap.
- Steps (gamepad): Settings, AUTO SELL. The popup opens, the D-pad keeps moving inside Settings. Press B: Settings
  closes and the popup stays on screen.
- Fix: give RollOptions popups the selection on open and a Back that closes them first.
- Test: `ui_roll_options_gamepad_focus`, manual `ui_gamepad_focus` group in src/client/UiTest/UiAccessibility.luau,
  viewport "current" with PreferredInput Gamepad.
  Open Settings, activate the AutoSellRow toggle.
  Assert `GuiService.SelectedObject:IsDescendantOf(PlayerGui.RollOptions.AutoSell)`; ButtonB; assert
  `RollOptions.AutoSell.Visible == false` and `PanelSwitch.IsOpen("Settings") == true`.

## Low

### U12 "Loading next track" and "CHECKPOINT BONUS" draw on the same spot together
- Confidence: confirmed by trace (positions and server order).
- File: src/client/CheckpointBonusPopup.client.luau:23; src/client/TrackLoadingLabel.client.luau:19; server
  src/server/RaceService.luau:513-519.
- Steps: on a fresh server win a bonus track while the next track is still building. The white loading text lies across
  the red bonus pill (both centred at 30% height, 640 px wide, DisplayOrder 2). On a phone in landscape the biome slip
  (0.22) and "TAG IN!" (0.38) also reach into the pill, since the gaps are screen fractions and the heights are pixels
  (plausible).
- Fix: give the two labels separate rows.
- Test: `ui_bonus_and_loading_do_not_overlap`, src/client/UiTest/UiContracts.luau, viewports "current" and
  `phone_landscape`. Show both (Result fixture with Bonus > 1, runner attribute RunHold set).
  Assert `not h.intersects(rect(CheckpointBonusPopup/Popup), rect(TrackLoadingLabel/Loading))`.

### U13 Daily and Quest CLAIM stay live during the request
- Confidence: confirmed by trace.
- File: src/client/BoostDailyUi.client.luau:607-625 and :761-774; server src/server/DailyLoginService.luau:86-95.
- Steps: double-tap CLAIM on a ready quest: the reward lands and the reply line then reads "Please wait" with the
  refusal sound. On a slow link, tap CLAIM, close the popup and open Shop: the late answer closes Shop and reopens Daily.
- Fix: clear `claim.Active` before InvokeServer and redraw only if the view is still shown.
- Test: `ui_daily_claim_double_tap`, src/client/UiTest/UiBoostsRebirth.luau, viewport "current" (remote spy).
  Press `Content/Claim` twice within 0.1 s. Assert the spy saw exactly 1 DailyClaim call and `Modal/Reply.Text` starts
  with "Claimed Day".

### U14 Summon Auto Sell: double tap on Save reports failure although it saved
- Confidence: confirmed by trace.
- File: src/client/SummonPanels.luau:693-699; server cooldown src/server/SidekickService.luau:436-439.
- Steps: Summon page, Auto Sell, change one rarity, double-tap Save. The second call is refused by the 0.25 s cooldown and
  the toast reads "Could not update Auto Sell" with the Denied cue; the change is saved.
- Fix: a busy flag across the InvokeServer.
- Test: `ui_sidekick_autosell_double_save`, src/client/UiTest/UiSidekicks.luau, viewport "current" (remote spy).
  Change one row, press `Buttons/Save` twice within 0.1 s. Assert exactly 1 SidekickAutoSell call and the last toast
  text is "Auto Sell Saved!".

### U15 Backpack copies badge is off by one and stale while rolls land
- Confidence: confirmed by trace.
- File: src/client/BackpackUi.client.luau:504-505 (redraw triggers :1089-1090); meaning of Copies at
  src/server/GachaService.luau:280 (spares, 0 for one owned).
- Steps: own exactly 2 of a character: its card has no "x" badge while the footer offers "SELL 1 SPARE"; with 3 owned
  the badge says "x2". With the Characters tab open and auto roll on, badges do not change as duplicates land, and in
  Mass sell a card whose first spare arrived after the draw stays dimmed and refuses selection.
- Fix: badge from Copies + 1 and redraw on the entry's Copies change.
- Test: `ui_backpack_copies_badge`, src/client/UiTest/UiContracts.luau, viewport "current".
  Fixture gives a character Copies = 1, open Backpack Characters; assert `Items/<id>/Badge.Text == "x2"`. Then set
  Copies = 2 with the grid open, wait 0.5 s; assert "x3".

### U16 A refused BuyUpgrade leaves the tile switched off
- Confidence: confirmed by trace (client path).
- File: src/client/ProgressionUi.client.luau:277-284.
- Steps: with no income, buy one tile and press a second buyable tile inside 0.15 s (or lose one request). The feedback
  shows the raw reason "cooldown" and the tile no longer responds until Money next changes.
- Fix: call `refresh()` after the answer.
- Test: `ui_upgrade_refused_tile_recovers`, src/client/UiTest/UiProgression.luau, viewport "current" (spy proxy answering
  `false, "cooldown"`). Press a buyable tile. Assert that tile's `Button.Active == true` 0.5 s after the answer.

### U17 Settings footer count does not follow the tab
- Confidence: confirmed by trace.
- File: src/client/RollToast/RacerUiController.luau:1253 (tab switch at :382-394).
- Steps: open Settings, press PLAYER PROFILE: the footer still reads "5 SETTINGS".
- Fix: rewrite the footer in `setSettingsCategory`.
- Test: `ui_settings_footer_follows_tab`, src/client/UiTest/UiContracts.luau, viewport "current".
  Press `CategoryTabs/ProfileTab`. Assert the `RacerSettings` panel's `AnimeFooterLine.Text` ends with "PROFILE LINES".

### U18 Boss dodge bar tells gamepad players "Press SPACE"
- Confidence: confirmed by trace.
- File: src/client/BossDodgeUi.client.luau:318-319 (ButtonA bound at :338).
- Steps: join a boss fight with a gamepad as the last input, or on console. The subtitle reads "Press SPACE when the bar
  hits the white!".
- Fix: pick the hint from the preferred input.
- Test: `ui_boss_dodge_hint_gamepad`, src/client/UiTest/UiBossEvent.luau, manual, PreferredInput Gamepad.
  Start a dodge prompt. Assert `RacerBossDodge/DodgeBar/Subtitle.Text` does not contain "SPACE".

### U19 Reduced Motion not honoured by two raw tweens
- Confidence: confirmed by trace.
- File: src/client/BossPrepRun.client.luau:78 (Back-eased growth of the "!" mark); src/client/RollExtras.client.luau:95-96
  (1 s BAG FULL fade).
- Steps: turn REDUCED EFFECTS on and watch the team when the boss spawns: the red "!" marks still bounce from 14x28 to
  40x80 px.
- Fix: use `UiMotion.Create`.
- Test: `reduced_alert_mark_lands_at_once`, a check in `ui_reduced_motion` in src/client/UiTest/UiAccessibility.luau,
  viewport "current". With ReduceEffects true, add a mark. Assert `AlertMark.Size == UDim2.fromOffset(40, 80)` on the
  next frame.

### U20 Looping pulses latch the Reduced setting at creation
- Confidence: confirmed by trace (toggle case); plausible (low-end default set after the spotlight is built).
- File: src/client/UiMotion.luau:147-149; src/client/TutorialSpotlight.luau:82.
- Steps: turn REDUCED EFFECTS on, then trigger the bag-full tip or the Sidekick tutorial: the gold ring's stroke still
  pulses between 4 and 7 px, because the endless tween was created at script start.
- Fix: start the ring pulse when the spotlight shows and stop it when the setting turns on.
- Test: `reduced_tutorial_ring_still`, a check in `ui_reduced_motion`, src/client/UiTest/UiAccessibility.luau, viewport
  "current". Set ReduceEffects true after join, show the BagFullTip spotlight, sample 1 s.
  Assert `BagFullTip/Layer/Ring/Line.Thickness` keeps one value.

### U21 Duel toast text overflows its 200 px plate
- Confidence: plausible (width estimated at 215-240 px, not measured).
- File: src/client/DuelUi.client.luau:143-151 (strings at :264-273).
- Steps: hold the Duel prompt on a player who is racing: "PLAYER IS RACING" (25 px, no TextScaled, wrap or truncate)
  runs past both edges of the plate; "PLAYER NOT READY" likewise.
- Fix: size the plate to the text or scale the text.
- Test: `ui_duel_toast_text_fits`, src/client/UiTest/UiDuel.luau, viewports "current" and `phone_small_landscape`.
  For every `cancelText` value shown through the Cancelled fixture, assert `Toast.TextBounds.X <= Toast.AbsoluteSize.X - 16`.

### U22 Boss invite pops underneath an open Bosses popup
- Confidence: plausible (order and sizes traced; exact overlap depends on the viewport).
- File: src/client/BossEventUi.client.luau:1846 (parents at :227 and :739).
- Steps: at rebirth 1+, open Bosses and wait for the next event to become joinable: the 3 s invite with Teleport /
  Decline shows behind the Bosses popup.
- Fix: skip the invite while the Bosses popup is open.
- Test: `invite_not_under_bosses_popup`, a check in `ui_boss` in src/client/UiTest/UiBossEvent.luau, viewport "current".
  Open BossesPanel, set the joinable fixture. Assert not (`Invite.Visible` and `BossesPanel.Visible` and their rects intersect).

### U23 The same Sidekick odds are shown in three formats
- Confidence: confirmed by trace.
- File: src/client/SummonScroll.luau:58; src/client/SummonPanels.luau:154 and :365.
- Steps: compare the Summon page's rarity rates with Details and the Featured Banner: "72.5%" against "72.498%" against
  "0.50%" style; the page rates do not sum to 100.
- Fix: one percent formatter.
- Test: `ui_sidekick_odds_one_format`, src/client/UiTest/UiSidekicks.luau, viewport "current".
  Assert each `Canvas/Rates/<Rarity>/Value.Text` equals the Details panel's text for the same rarity.

### U24 Shop Redeem has no pcall around InvokeServer
- Confidence: plausible (needs the call to error).
- File: src/client/ShopUi.client.luau:514-525.
- Steps: press Redeem while the call fails: `redeem.Active` stays false and the button is dead for the session.
- Fix: wrap the call in pcall as the other handlers do.
- Test: `ui_shop_redeem_survives_error`, src/client/UiTest/UiShopMarket.luau, viewport "current" (spy proxy that errors).
  Press Redeem. Assert `Codes/Box/Redeem.Active == true` afterwards.

### U25 Auto-roll tutorial card can end at scale 0
- Confidence: plausible (one-frame race).
- File: src/client/AutoRollTutorial.client.luau:76-79; src/client/TutorialSpotlight.luau:248-257.
- Steps: finish the tutorial, then turn AUTO off again before the first roll: the shade and hole can return with no
  instruction card, because Reset sets the scale to 1 without cancelling the closing tween.
- Fix: cancel the closing tween in Reset.
- Test: `ui_autoroll_tutorial_card_scale`, src/client/UiTest/UiContracts.luau, viewport "current".
  Run the done sequence, re-show the spotlight, wait 0.5 s. Assert `AutoRollTutorial/Layer` card's `CardScale.Scale == 1`.

---

## Not reported
- Server side, outside this dimension: at DailyStreak 7 the server pays Day 7 again every following day
  (src/server/DailyLoginService.luau:99); the UI matches it.
- Panel position on notched phones (PanelBand mixes AbsolutePosition with gui-relative offsets): depends on engine
  coordinates under DeviceSafeInsets; could not be traced offline.
- Gamepad cannot press the boss rhythm circles: already an open owner question (docs/OWNER_QUESTIONS.md item 11).
- docs/BUGS.md open items (daily-status-never-clears, loading-shared-model) were skipped as known.
- No portrait viewport is tested and the repo sets no orientation; portrait layout was not judged.
