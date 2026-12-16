# Ascension

Written 2026-12-09 from design doc 4.52 (owner 2026-12-09, verbatim "go ahead with recommended, start analytics and
ascension"), its change log lines of the same day and the owner's three readings of the same day (4.52 as amended at
9a1db756: "Keep them", "x2 Luck per rank", "Shared, Ascend anywhere"). The design doc (`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top
rule; this spec never contradicts it. Every number added here is **proposed** unless the rule states it.

This is the contract between the server (agent 1, `feature/alex/asc-server`) and the UI (agent 2,
`feature/alex/asc-ui`). Code: `Shared/AscensionConfig`, `Server/AscensionService`. Tests:
`Server/ServerTest/AscensionTests.luau` `ascension` (offline, both worlds).

## 1. Rule (DD 4.52)

- A player at rebirth level 20 (`RebirthConfig.MAX_LEVEL`) may Ascend, in either world, from a third Rebirth panel tab
  "ASCEND", after a confirm step that lists what resets and what stays. The server decides.
- Ascending resets the rebirth level to 0 and Money to 0. Everything else stays: characters, the Index and Copies, the
  Bag, Sidekicks and summon pity, Relics, Gems, potions, the upgrade tree, stat points and their allocation, owned auras
  and trails, quests, badges, best track and checkpoints, World 2 access and settings.
- `RebirthBest` (the highest rebirth level ever reached, saved): stat points from rebirth (4.14), the World 2 gate (4.47),
  the rebirth gates of 4.36 (Summon and Bosses HUD, summon vendor, Boss Gate) and every other unlock or badge that reads
  the rebirth level use it. Only the rebirth Luck total, the rebirth cruise bonus and the next rebirth's cost use the
  current level.
- Each rank multiplies the character-roll Luck total by 2 (**proposed**), up to rank 10 (**proposed**). Luck only: no
  cruise, never summons, never Money or Gems. It shows in the roll's Details luck line (section 6).
- Each Ascension gives 1 Ascension point (saved). Perks bought with points never add speed. Perk list (DD 4.52, owner
  2026-12-16, "implement all", recommendation 1 as recommended; costs and sizes **proposed**): "Bag +10" (1 point, +10
  character Bag spaces, up to 5 times) and three Ascension trails (violet, gold, prism; 1 / 2 / 3 points, owned once,
  equipped in the normal trail slots like Market trails). Spent points and owned perks are saved in `AscensionPerks`
  (VERSION 21). Points never refund. Shown in a "PERKS" section of the ASCEND tab. Server: section 11; UI: 9.7.
- Shown: a coloured rank glow on the runner per rank (**proposed**; display only, not a 4.13 aura), a title on the
  profile, and a fourth plaza board "HIGHEST ASCENSION" (store `LB_Ascension_v1`) on the same plinth as the other three
  (placement and model **proposed**).
- `Ascension`, `AscensionPoints` and `RebirthBest` are shared across worlds like Rebirth (4.47).
- Saved data gains `Ascension`, `AscensionPoints` and `RebirthBest` with a `PlayerData` VERSION bump to 20 (old saves:
  `RebirthBest` = the saved rebirth level, the others 0).

## 2. AscensionConfig (`src/shared/AscensionConfig.luau`)

| Name | Value | Status |
|---|---|---|
| `MAX_RANK` | 10 | **proposed** (DD 4.52) |
| `LUCK_PER_RANK` | 2 | **proposed** (DD 4.52) |
| `POINTS_PER_ASCENSION` | 1 | DD 4.52 |
| `REMOTE` | `"Ascend"` | name |
| `REMOTE_COOLDOWN` | 0.5 s | **proposed** (as Rebirth's) |
| `CleanRank(rank)` | whole number in 0..`MAX_RANK`, anything else 0 | |
| `CleanCount(n)` | whole number >= 0, anything else 0 | |
| `LuckMulti(rank)` | `LUCK_PER_RANK ^ CleanRank(rank)`; 1 at rank 0 | |
| `CanAscend(level, rank)` | `CleanLevel(level) >= RebirthConfig.MAX_LEVEL and CleanRank(rank) < MAX_RANK` | |
| `Reasons` | the refusal strings of section 5 | **proposed** wording |

Rank titles and rank glow colours are not in `AscensionConfig`: they are the UI's (section 9, `Shared/AscensionLook`).

## 3. Saved keys (`PlayerData`, VERSION 20)

| Key | Type | Default (a save without it) |
|---|---|---|
| `Ascension` | whole number, 0 to `MAX_RANK` | 0 |
| `AscensionPoints` | whole number >= 0 | 0 |
| `RebirthBest` | whole number >= 0 | the saved `RebirthLevel` |

- Load: `RebirthBest = max(CleanCount(saved.RebirthBest), RebirthConfig.CleanLevel(saved.RebirthLevel))`, so it is never
  below the level, whatever the save says.
- Save: all three are written from the player's attributes beside `RebirthLevel`.
- VERSION 19 -> 20 (DD 4.52 and section 7; `docs/SAVE_SPEC.md` section 4): a server on an older build plays a VERSION 20
  save read-only (DD 7 "Read-only session") instead of writing a save without the three keys.
- Shared across worlds: all three are top-level keys, none is in `WorldConfig.PROGRESS_KEYS`, so `WorldSave.Fold` never
  moves them under `Worlds.W2`; Ascend works the same in both places.
- `StatAlloc` is trimmed against index points + `RebirthConfig.Points(RebirthBest)` (`GachaService.Apply`), so an
  Ascended player's spent points stay.

## 4. Player attributes (server-set, replicated)

| Attribute | Meaning |
|---|---|
| `Ascension` | the rank, 0..`MAX_RANK` |
| `AscensionPoints` | unspent Ascension points |
| `RebirthBest` | the highest rebirth level ever reached; never goes down (an admin `/wipe` resets it, section 8) |
| `RebirthLevel` | unchanged: the current rebirth level |
| `LuckMulti` | unchanged: the rebirth Luck total of the current level (the UI multiplies by `AscensionConfig.LuckMulti(Ascension)` to show the full rebirth and Ascension part) |

## 5. Remote

`ReplicatedStorage.Remotes.Ascend`, a `RemoteFunction`. No arguments (anything sent is ignored). The server checks, in
this order, and replies `false, reason` with these exact strings (`AscensionConfig.Reasons`):

| Check | Reply |
|---|---|
| a second request within `REMOTE_COOLDOWN` | `false, "Please wait"` |
| save not loaded, or failed | `false, "Data not loaded"` |
| `Travelling` (World travel freeze) | `false, "Travelling"` |
| `AutoRacing` on | `false, "Stop Auto before ascending"` (as Rebirth) |
| no `leaderstats.Money` | `false, "Stats not ready"` |
| rebirth level below `RebirthConfig.MAX_LEVEL` | `false, "Reach rebirth 20"` |
| rank already `MAX_RANK` | `false, "Max ascension"` |

On success: `RebirthBest = max(RebirthBest, RebirthLevel)`, `RebirthLevel = 0`, Money = 0, `Ascension += 1`,
`AscensionPoints += POINTS_PER_ASCENSION`, stat points and multipliers refreshed; reply `true, newRank`. Nothing else
changes (characters, copies, Team, Bag, Sidekicks, Relics, Gems, potions, quests, upgrades, best tracks, World 2 access,
`MoneyEarned`, `DuelWins`, settings). A refused request changes nothing.

## 6. Who reads which level

Current level (`RebirthLevel`), DD 4.52's three exceptions:

| Reader | Use |
|---|---|
| `RebirthConfig.LuckMulti` in `GachaService.Luck`, `GachaService.RefreshMultipliers`, `GachaService.Setup` | rebirth Luck total |
| `RebirthConfig.SpeedBonus` in `GachaService.CruiseFor` | rebirth cruise bonus |
| `RebirthConfig.Requirements` / `CanRebirth` in `RebirthService` and the Rebirth panel | next rebirth's cost |
| `RebirthService.Rebirth` | the rebirth itself (level + 1); also raises `RebirthBest` |
| `RebirthService.Setup` | the player list's `Rebirth` stat (shows the current level) |
| `RebirthConfig.MoneyMulti` in `GachaService.MoneyMulti` | always 1 (no rebirth Money multi); left on the current level |
| Client `RacerUiController` `refreshRebirth`, footer "REBIRTH LEVEL n" | cost, next rewards and the shown level |

`RebirthBest` (every unlock, count or badge; checked with `grep -rn RebirthLevel src`):

| Reader | Was | Now |
|---|---|---|
| `GachaService.EarnedPoints` (stat points from rebirth, 4.14) | `RebirthConfig.Points(RebirthLevel)` | `Points(RebirthBest)` |
| `GachaService.Apply` (saved `StatAlloc` trim) | `Points(saved.RebirthLevel)` | `Points(max(saved.RebirthBest, saved.RebirthLevel))` |
| `GachaService` attribute watch | refresh on `RebirthLevel` | also on `RebirthBest` and `Ascension` |
| `WorldTravel.CanEnter` (World 2 gate, 4.47) | `RebirthLevel < GATE_REBIRTH` | `RebirthBest` |
| `HubPrompts.Decide` (rebirth-gated hub prompts) | `RebirthLevel` | `RebirthBest` |
| `SidekickService` unlock (4.36) | `RebirthLevel >= UnlockRebirth` | `RebirthBest` |
| `BadgeAwards.Rebirthed`, `BadgeAwards.JoinCheck` (Reborn, 4.51) | `RebirthLevel >= 1` | `RebirthBest` |
| `AdminService` `/rebirth n` | sets `RebirthLevel` | also raises `RebirthBest` to n (never lowers it) |
| `AdminService` `/wipe` | `RebirthLevel = 0` | also `RebirthBest`, `Ascension`, `AscensionPoints` = 0 (**proposed**: a wipe is a full test reset) |
| Client `HudChrome` (Summon tile, 4.36) | `RebirthLevel` | `RebirthBest` |
| Client `BackpackUi` (Sidekicks / Relics tabs) | `RebirthLevel` | `RebirthBest` |
| Client `SidekickUi`, `SidekickTutorial` (unlock) | `RebirthLevel` | `RebirthBest` |
| Client `BossEventUi` (Bosses button), `BossGuideUi` (`BossGuideConfig.Talks`) | `RebirthLevel` | `RebirthBest` |
| Client `BossGateView` (`BossGateConfig.IsOpen`, unused argument) | `RebirthLevel` | `RebirthBest` |
| Client `PlazaWayfinding` (early hints) | `RebirthLevel` | `RebirthBest` |
| Client `PortalMotionView` (World 2 portal open look, `WorldConfig.MeetsGateRule`) | `RebirthLevel` | `RebirthBest` |

## 7. Luck

`GachaService.Luck` (character rolls and the `GetRollLuck` remote) = the old total x
`AscensionConfig.LuckMulti(Ascension)`. Summons never read it (`SidekickService` uses the listed odds and pity only,
4.36). The roll Details luck line (`Client/RollOptions`) names it while the rank is above 0, as it names Squad Bonus:
`Ascension: x<LuckMulti>` (wording **proposed**), and rereads the luck when `Ascension` changes.

## 8. Board

`LeaderboardConfig.Boards` gains `{ Id = "Ascension", Title = "HIGHEST ASCENSION", Store = "LB_Ascension_v1" }`, and
`LIVE_BOARDS` lists it, so scores (the rank, written when above 0) are written and read. A row's value reads `Rank n`
(**proposed**).

DD 4.52 puts it on the same plinth as the other three (amending 4.43 item 2). Art (owner 2026-12-09, "the leaderboard
art is also approved"; renders `assets/hub_pieces/boards_asc/`, builder `tools/blender/hub/boards/build_boards.py`):

- `Board_Ascension` is the same gabled board as the other three (15.6 wide at the eaves, 20.8 tall) with a violet crown
  (the set's gem colour #A85BE0) and its `Panel_Ascension` (10 x 12.5 x 0.2). Read left to right from the spawn:
  MONEY EARNED, MOST ROLLS, RAREST CHARACTER, HIGHEST ASCENSION (config order).
- One `LeaderboardPlinth` for four: 66 wide at the top, 68 x 8 with its lower step, 4 lanterns (none at the centre,
  where the plaque stands). After the four-board export and upload, `HubPieceAssets` LeaderboardRow: board and panel
  `At` x -24 / -8 / 8 / 24 (y 3.4, z -0.4); until then it holds the three-board row's -16 / 0 / 16.
- Until that upload `Server/PlazaDressing.BoardRowReady` is false (the plinth and every placed board's `Board_<Id>`
  must be uploaded), so no LeaderboardRow mesh loads: the four stand-in signs show (each with its SurfaceGui), and the
  three uploaded board meshes wait, since they would not line up with the four-board row.
- `LeaderboardConfig.BOARD.Spacing` stays 16; `Shared/SpawnArea` centres the row on its frame whatever the count
  (`-(i - (n + 1) / 2) * Spacing`), so the stand-in signs stand under the meshes.

Placement (owner 2026-12-09, verbatim "A: move ~9 studs (Recommended)"; all values **proposed**): a 68 x 8 row fails
the L1 spot's clearances (1.8 from the runner lane, 0.0 from the court ring, against 3 and 4; at L1 at most about 57
wide fits), so the row moves to world **(0.30, -124.33)**, yaw 0, facing the spawn (`HubLayout.Positions.Leaderboards`,
`HubLayout.Sizes.Leaderboards` 68 x 8, `HubRemodel` both worlds). Clearances there (68 x 8): runner lane 3.6, court
ring 4.2, Items stall 4.3, rim 10.8, roads 49.6 (World 1). The boards' plaza and the closed `items - court gate 270`
path are re-exported from `tools/blender/plaza/remodel_sakura_hub_d4.py` with the new spot; the closed path's last leg
meets the row square on through the post nearest the row's centre on the Items side (2 off the centre: the inner post
of the board there) and stops 1 behind the row's line. The clearance tests measure the real plinth (68 x 8), not the
old 47 x 8 row of eaves.

## 9. UI (agent 2)

Written by agent 2 on `feature/alex/asc-ui` (lead 2026-12-09). Every wording, colour, title and size here (except the 9.4 titles and colours, approved by the owner 2026-12-09) is
**proposed**. Code: `Client/RollToast/RacerUiController` (the tab and the view), `Shared/AscensionLook` (the pure rules,
titles and colours), `Client/AscensionGlow` (the rank glow). Tests: `Server/ServerTest/AscensionUiTests.luau`
`ascension_ui` (offline, both worlds) and the Studio UI scenarios `ui_ascension` and `ui_ascension_phone`
(`Client/UiTest/UiAscension`).

### 9.1 The ASCEND tab

- A third tab, "ASCEND", in both worlds (DD 4.52, owner 2026-12-09 "Shared, Ascend anywhere"), in the Rebirth panel's tab strip (after REBIRTH and STATS), in both strips (the Rebirth and
  the Stats panel). It is shown once `RebirthBest >= RebirthConfig.MAX_LEVEL` or `Ascension >= 1`
  (`AscensionLook.TabVisible`); hidden before. Two tabs keep their width; with three, each takes a third of the row less the two 8-unit gaps.
- ASCEND is a view of the Rebirth panel (as Settings / Player Profile), not a new panel: it switches the panel's
  content, and the panel opens on the REBIRTH view every time. From the Stats panel it opens the Rebirth panel on the
  ASCEND view. The HUD Rebirth tile still closes the panel from any view.
- The look is the Rebirth panel's (design doc 4.46 handscroll and neon dojo trim): slips with a tint bar, gold section
  headings, the vermilion action button.

### 9.2 The ASCEND view

| Part | Shows |
|---|---|
| Rank plate (gold tint) | `ASCENSION RANK <rank> / <MAX_RANK>`, the rank title (9.4; "No title yet" at rank 0), `<points> ASCENSION POINT(S)` |
| ASCENDING GIVES | `x<LUCK_PER_RANK> Luck (Ascension x<LuckMulti(rank + 1)>)` (the Ascension factor only: the rebirth Luck total starts again from rebirth 0) and `+<POINTS_PER_ASCENSION> Ascension Point(s)` |
| Resets / Stays | under a `WHEN YOU ASCEND` heading (desktop; phones keep the room for the status line), stacked at the top of the right column: `RESETS: Rebirth level, Money` and `STAYS: Everything else, stat points and World 2 included` (DD 4.52 as read by the owner 2026-12-09: everything but the rebirth level and Money stays) |
| Status line | `Reach rebirth 20 to Ascend (now <level>)` below the level; `Ready to Ascend` when allowed; `Max ascension reached` at `MAX_RANK`; a server reply for 2.5 s after a press |
| ASCEND button | active only when `AscensionConfig.CanAscend(RebirthLevel, Ascension)`; label `ASCEND`, `MAX` at `MAX_RANK` |

The numbers come from `AscensionConfig` and the player's attributes; the client never decides an Ascend.

### 9.3 Confirm step

- Tests: real clicks `ascend_tab_opens_view`, `ascend_button_opens_confirm`, `ascend_cancel_closes` (UiSpec.Clicks);
  CONFIRM through the panel's Studio test seam in `ui_ascension`. Both with `Remotes.Ascend` intercepted (`ascend_spy`).
- Pressing the active ASCEND button opens a confirm card over the view's content (nothing is sent yet):
  `ASCEND TO RANK <rank + 1>?`, the RESETS and STAYS lines, a line saying that the rebirth Luck and speed bonus
  restart at level 0 (owner 2026-12-09, section 10; wording **proposed**), and two buttons, `CONFIRM` (vermilion) and `CANCEL`.
- CANCEL closes the card and sends nothing. CONFIRM invokes `Remotes.Ascend` once with no argument and closes the card;
  the button is idle until the reply, which shows on the status line (`ASCENDED!` on `true`, the reason string on
  `false`). Leaving the view or closing the panel closes the card.

### 9.4 Rank titles and rank glow colours (`Shared/AscensionLook`)

Approved by the owner 2026-12-09 ("go ahead with recommended", section 10).

| Rank | Title | Glow colour |
|---|---|---|
| 1 | Ascended | (235, 240, 255) moon white |
| 2 | Risen | (90, 220, 140) jade |
| 3 | Skyborn | (80, 180, 255) sky |
| 4 | Starwalker | (160, 110, 255) violet |
| 5 | Stormbound | (60, 230, 230) storm cyan |
| 6 | Emberheart | (255, 130, 50) ember |
| 7 | Sunforged | (255, 210, 60) sun gold |
| 8 | Bloomsoul | (255, 120, 190) blossom |
| 9 | Starstrider | (200, 40, 70) crimson |
| 10 | Transcendent | (255, 245, 200) radiant |

Titles are original words, no anime name (design doc 5). Rank 0: no title, no glow.

### 9.5 Rank glow and title

- Rank glow (DD 4.52): client only, display only, not a 4.13 aura: never bought, never equipped, not in the aura
  slots, the Bag or the Market, no cruise. Every shown runner (`RunnerVisual.TAG` copies, any player's) whose owner's
  `Ascension` is above 0 carries `AscensionGlow` on its torso: a soft rising particle glow and a small light in the
  rank's colour. It follows `Ascension` changes and is gone at rank 0. Reduced motion (Roblox setting or REDUCED
  EFFECTS) keeps the light and stops the particles.
- Title: the Settings Player Profile gains a row `ASCENSION`: `Rank <rank> · <title>`, or `None yet` at rank 0.

### 9.6 Phones

The ASCEND view follows the phone Rebirth layout (fix pass 2026-12-08): nothing scrolls, two columns (rank plate and
gives on the left; resets, status and button on the right), every text 13 px or more on screen (design doc 4.42). The
phone content area (194 design units tall) cannot hold the STAYS line beside the rest at 13 px, so on phones the
STAYS line shows on the confirm card only (full width, over the content, its two buttons side by side); the confirm
step is where design doc 4.52 requires the list. Where even the left column does not fit (a small phone scale), the
ASCENDING GIVES heading is dropped and its two cards stay.

### 9.7 PERKS (DD 4.52 perk list, owner 2026-12-16; every wording, size and colour **proposed**)

- The ASCEND view gains a `PERKS` button (vermilion when a perk is affordable, idle otherwise): on desktop at the
  bottom of the left column, under the GIVES cards; on phones beside the ASCEND button (each half the right column).
  It is shown whenever the ASCEND tab is.
- Pressing it opens the PERKS page over the view's content, the same way the confirm card does (an opaque gold slip
  over the whole content, last sibling, nothing under it takes a press). Nothing scrolls, desktop and phone:
  - header row: the `PERKS` heading, `<n> POINT(S) TO SPEND` (the unspent `AscensionPoints`; a server reply replaces it
    for 2.5 s after a press) and a `BACK` button on the right that closes the page;
  - four perk rows, one under another, config order (`AscensionConfig.PERKS`), each one line: the perk's name, an info
    line (`+10 Bag spaces · <n>/5 bought` for Bag +10, `Trail · equip it from the Backpack` for a trail), the cost
    (`<cost> PT` / `PTS`) and a `BUY` button on the right (`AscensionLook.PerkCard`). The PERKS button is vermilion
    when any perk can be bought (`AscensionLook.AnyPerkAffordable`).
  - The button reads `BUY` (vermilion, active) when `AscensionConfig.CanBuyPerk` allows it, `BUY` idle when points are
    short, `OWNED` for an owned trail and `MAX` for a perk bought `Max` times.
  - A buy takes two presses (points never refund): the first turns that card's button into `SURE?` for 3 s, the
    second sends `Remotes.AscensionPerkBuy(perkId)` once; the button is idle until the reply.
- Leaving the ASCEND view, closing the panel or opening the confirm card closes the page.
- Studio scenarios: `ui_ascension` (desktop) and `ui_ascension_phone` open the page through the panel's test seam
  (`Perks`, `PerksBack`, `BuyPerk:<id>`) and judge: page over the whole content and opaque, four cards inside it, no
  overlap, every text >= 13 px on screen, buttons inside their rows, BACK closes it; the buy is intercepted
  (`ascend_spy` also proxies `Remotes.AscensionPerkBuy`, attribute `PerkCalls`, answering `false, "Please wait"`).

## 10. Owner answers (2026-12-09, "go ahead with recommended", PR #42 review page)

1. Fourth board: commission the art (a wider plinth and a fourth board mesh, drafts for approval). Until it lands,
   `HIGHEST ASCENSION` is written and read but has no sign (no stand-in). (Art approved and placed 2026-12-09, section 8.)
2. The rank titles and glow colours of 9.4 are approved.
3. Ascend stays refused while Auto racing ("Stop Auto before ascending"), as Rebirth is.
4. The confirm card says that the rebirth Luck and speed bonus restart at level 0 (9.3; wording **proposed**).
5. What Ascension points buy: answered 2026-12-16 (DD 4.52 perk list; section 11, 9.7).

Not on the review page, still **proposed**: `/wipe` (admin) also resets `RebirthBest`, `Ascension` and
`AscensionPoints` (a wipe is a full test reset).

## 11. Perks (DD 4.52 perk list, owner 2026-12-16)

Written 2026-12-16 from DD 4.52 (owner 2026-12-16, "implement all", recommendation 1 as recommended) and the
2026-12-16 change log line. Costs, sizes, colours, names and wordings are **proposed** unless DD 4.52 states them.

### 11.1 `AscensionConfig.PERKS`

| Id | Name | Kind | Cost (points) | Max buys | Gives |
|---|---|---|---|---|---|
| `bag_plus_10` | Bag +10 | `Bag` | 1 | 5 | +10 character Bag spaces per buy (`Bag = 10`) |
| `ascension_violet_trail` | Violet Ascension Trail | `Trail` | 1 | 1 | a trail, colour (160, 110, 255), accent (235, 220, 255) |
| `ascension_gold_trail` | Gold Ascension Trail | `Trail` | 2 | 1 | a trail, colour (255, 205, 60), accent (255, 248, 200) |
| `ascension_prism_trail` | Prism Ascension Trail | `Trail` | 3 | 1 | a trail, colour (255, 255, 255), accent (190, 160, 255); its effect in every hue |

Costs, the Bag size and the buy caps are DD 4.52's (**proposed** there); colours, names and ids are **proposed** here.
Ids are new and never a Market id. All four together cost 11 points, more than the 10 a player can ever earn
(`MAX_RANK` x `POINTS_PER_ASCENSION`): a player picks.

| Name | Value | Status |
|---|---|---|
| `PERK_REMOTE` | `"AscensionPerkBuy"` | name |
| `PERK_COOLDOWN` | 0.5 s | **proposed** (as `REMOTE_COOLDOWN`) |
| `Perk(id)` | the `PERKS` row, nil for any other value | |
| `CleanPerks(saved)` | `{ Spent, Owned = { [id] = count } }`: unknown ids dropped, counts whole and in 0..`Max`, `Spent` = max(`CleanCount(saved.Spent)`, the cost of what is owned) | |
| `BagBonus(owned)` | sum of `Bag` x count over owned Bag perks (0..50) | |
| `CanBuyPerk(points, count, id)` | `true` or `false, reason` (11.3 order after the session checks) | |

### 11.2 Saved key `AscensionPerks` (`PlayerData` VERSION 21)

- `AscensionPerks = { Spent = <whole number>, Owned = { [perkId] = <count> } }`; a save without it (VERSION 20 and
  older) loads as `{ Spent = 0, Owned = {} }` (DD 4.52: old saves start empty). The only bump of this change: VERSION 20
  -> 21; a server on an older build plays a VERSION 21 save read-only (DD 7 "Read-only session").
- Load: `AscensionService.ApplyPerks(player, saved)`, called by `PlayerData` **before** `MarketService.Apply`, so an
  equipped Ascension trail in `SlotItems` finds its copy and stays on its slot.
- Save: `AscensionService.PerksSnapshot(player)` from the attributes.
- Shared across worlds like the other Ascension keys: top level, not in `WorldConfig.PROGRESS_KEYS`.
- Unspent points stay in `AscensionPoints`; `Spent` only grows; spent + unspent = points ever earned.
- `/wipe` (admin) also resets `AscensionPerks` (with the other Ascension keys, a full test reset; **proposed**).

### 11.3 Remote `Remotes.AscensionPerkBuy(perkId)` (RemoteFunction)

Checks in this order; each refusal replies `false, reason` and changes nothing (`AscensionConfig.Reasons`):

| Check | Reply |
|---|---|
| a second request within `PERK_COOLDOWN` | `"Please wait"` |
| save not loaded, or failed | `"Data not loaded"` |
| `Travelling` | `"Travelling"` |
| `perkId` not a `PERKS` id (any type) | `"Unknown perk"` |
| bought `Max` times already | `"Already owned"` (a trail, `Max` 1) or `"Max bought"` |
| unspent `AscensionPoints` below `Cost` | `"Not enough points"` |

On success: `AscensionPoints -= Cost`, `Spent += Cost`, the perk's count + 1; reply `true, <new count>`. Points never
refund: there is no sell or refund path. Auto racing does not block a buy (it resets nothing).

### 11.4 Attributes (server-set, replicated)

| Attribute | Meaning |
|---|---|
| `AscensionPerk_<id>` | times bought (nil at 0) |
| `AscensionSpent` | points spent |
| `OwnTrail_<trail id>` | 1 for an owned Ascension trail (the Market's copy attribute, so `MarketConfig.Copies` counts it) |

### 11.5 Bag

`GachaService.BagCap` = `BagConfig.Cap(pass, tree, AscensionConfig.BagBonus(owned))`: +10 per Bag +10 bought, so 50 at
most on top of `docs/BAG_AND_AUTOSELL_SPEC.md`'s cap. `BagCap` refreshes on a buy.

### 11.6 Trails

- Each Ascension trail is a trail item: `MarketConfig.Get("Trail", id)` finds it (`Perk = true`, `SpeedMulti = 1`,
  no `Price`), but it is not in `MarketConfig.Items.Trail`, so the Market never lists or sells it
  (`MarketService.Purchase` refuses it: "Already owned or unavailable") and `OwnedTrails` never saves it (ownership
  is `AscensionPerks`). Owned once: copies 1.
- Equipped exactly like a Market trail: `Remotes.MarketEquip("Trail", id, slot)`, `Slot<n>Trail`, `SlotItems`; the
  Backpack's Trails tab lists it (`MarketConfig.Wearable("Trail")` = the Market's trails, then the owned Ascension
  trails); `RunnerEffects` builds it with the same ribbon and emitter builder from its profile (a band, a core,
  rising sparks and dust in its colours; the prism one in every hue).
- Never speed (DD 4.52): `SpeedMulti = 1`, so `RaceConfig.ItemCruiseMulti` is 1 and cruise is the same with or without
  it.

### 11.7 Tests

Server `Server/ServerTest/AscensionPerkTests.luau` `ascension_perks` (offline, both worlds): config rows, buy, caps,
not enough points, unknown perk, refusals change nothing, rate limit, Bag size, trail ownership and equip, no cruise,
Market never sells them, migration 20 -> 21, round trip, junk cleaned, `/wipe`. UI rules: `ascension_ui`
(`AscensionLook.PerkCard`, page texts). Studio: `ui_ascension`, `ui_ascension_phone` (9.7).
