# Ascension

Written 2026-12-09 from design doc 4.52 (owner 2026-12-09, verbatim "go ahead with recommended, start analytics and
ascension") and its change log line of the same day. The design doc (`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top
rule; this spec never contradicts it. Every number added here is **proposed** unless the rule states it.

This is the contract between the server (agent 1, `feature/alex/asc-server`) and the UI (agent 2,
`feature/alex/asc-ui`). Code: `Shared/AscensionConfig`, `Server/AscensionService`. Tests:
`Server/ServerTest/AscensionTests.luau` `ascension` (offline, both worlds).

## 1. Rule (DD 4.52)

- A player at rebirth level 20 (`RebirthConfig.MAX_LEVEL`) may Ascend, from a third Rebirth panel tab "ASCEND", after a
  confirm step that lists what resets and what stays. The server decides.
- Ascending resets the rebirth level to 0 and Money to 0. It keeps characters, the Bag, Sidekicks, Relics, Gems,
  potions, quests, badges, World 2 access and every saved setting.
- `RebirthBest` (the highest rebirth level ever reached, saved): stat points from rebirth (4.14), the World 2 gate (4.47)
  and every other unlock or badge that reads the rebirth level use it. Only the rebirth Luck total, the rebirth cruise
  bonus and the next rebirth's cost use the current level.
- Each rank multiplies the character-roll Luck total by 2 (**proposed**), up to rank 10 (**proposed**). Luck only: no
  cruise, never summons, never Money or Gems. It shows in the roll's Details luck line (section 6).
- Each Ascension gives 1 Ascension point (saved). Perks come later and need the owner; until then points are saved and
  shown.
- Shown: a coloured runner aura per rank (**proposed**), a title on the profile, and a "HIGHEST ASCENSION" board (store
  `LB_Ascension_v1`).
- Saved data gains `Ascension`, `AscensionPoints` and `RebirthBest` (old saves: `RebirthBest` = the saved rebirth level,
  the others 0).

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

Rank titles and aura colours are not in `AscensionConfig`: they are the UI's (section 9, `Shared/AscensionLook`).

## 3. Saved keys (`PlayerData`, VERSION 20)

| Key | Type | Default (a save without it) |
|---|---|---|
| `Ascension` | whole number, 0 to `MAX_RANK` | 0 |
| `AscensionPoints` | whole number >= 0 | 0 |
| `RebirthBest` | whole number >= 0 | the saved `RebirthLevel` |

- Load: `RebirthBest = max(CleanCount(saved.RebirthBest), RebirthConfig.CleanLevel(saved.RebirthLevel))`, so it is never
  below the level, whatever the save says.
- Save: all three are written from the player's attributes beside `RebirthLevel`.
- VERSION 19 -> 20 (`docs/SAVE_SPEC.md` section 4): a server on an older build plays a VERSION 20 save read-only
  (DD 7 "Read-only session") instead of writing a save without the three keys. Owner question 1 (section 10).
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
now on. `Placed = false`: no sign is built in the hub (`Shared/SpawnArea` skips it) until the owner places a fourth
board (owner question 2). A row's value reads `Rank n` (**proposed**).

## 9. UI (agent 2)

Agent 2 writes this section on `feature/alex/asc-ui`: the ASCEND tab, the confirm step, the aura, the title, phones,
all values **proposed**.

## 10. Owner questions

1. Design doc section 7 says "Save (`PlayerData` VERSION 19; the shipped list is the rule ...)" and its key list does not
   yet name `Ascension`, `AscensionPoints` and `RebirthBest`, which 4.52 adds. This build bumps the save to VERSION 20
   (the lead's call, 2026-12-09) so an older server plays these saves read-only. Please confirm, and add the three keys
   and VERSION 20 to section 7.
2. Where does the fourth board stand on the hub? Until then `HIGHEST ASCENSION` is written and read but has no sign.
3. Ascend is refused while Auto racing ("Stop Auto before ascending"), as Rebirth is. Keep it?
