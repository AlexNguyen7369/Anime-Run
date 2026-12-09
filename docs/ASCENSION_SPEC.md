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
- Each Ascension gives 1 Ascension point (saved). Perks come later and need the owner; until then points are saved and
  shown.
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

`LeaderboardConfig.Boards` gains `{ Id = "Ascension", Title = "HIGHEST ASCENSION", Store = "LB_Ascension_v1",
Placed = false }`, and `LIVE_BOARDS` lists it, so scores (the rank, written when above 0) are written and read from
now on. A row's value reads `Rank n` (**proposed**).

DD 4.52 puts it on the same plinth as the other three (amending 4.43 item 2; placement and model **proposed**). The
plinth and the three board meshes are one Blender row (`Server/PlazaDressing`, `HubPieceAssets` LeaderboardRow: boards at
-16 / 0 / 16), so a fourth needs a wider plinth and a fourth board mesh, an art step for the owner to approve. Until it
lands, `Placed = false` keeps `Shared/SpawnArea` from building a stand-in sign off the end of the plinth.

## 9. UI (agent 2)

Agent 2 writes this section on `feature/alex/asc-ui`: the ASCEND tab, the confirm step, the aura, the title, phones,
all values **proposed**.

## 10. Owner questions

1. The fourth board's place on the plinth: the plinth and the three board meshes are one Blender row, so the board needs
   a wider plinth and a fourth mesh (drafts for approval). Until then `HIGHEST ASCENSION` is written and read but has no
   sign.
2. Ascend is refused while Auto racing ("Stop Auto before ascending"), as Rebirth is. Keep it?
3. `/wipe` (admin) also resets `RebirthBest`, `Ascension` and `AscensionPoints` (**proposed**: a wipe is a full test
   reset). Keep it?
