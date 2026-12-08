# Daily and weekly quests

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/server/Main.server.luau`, `src/server/ServerTest/UiTestSetup.server.luau`,
`src/client/UiTest/UiSpec.luau`.

Design doc rules:

- DD 4.42, lines 592-595 (owner 2026-11-09): "Quests uses the same look with the same art and text treatment (owner
  2026-11-09): the Quests logo and title in the banner, DAILY and WEEKLY as art tabs, quests as slanted plates tinted by
  state (ready, in progress, claimed), the detail on an angular card, and a footer counting ready and claimed quests.
  Same footprint and proportions as the Index. Code: `Client/QuestAnimeStyle`." "Display only: the server still
  decides every quest number and claim."
- DD 4.46, line 829 (Scroll Dojo look, game-wide): "Quests: ready, in progress and claimed rows; a claimed row gets a
  seal; a thin progress bar per row."
- DD 4.35, lines 428-430: Gems come from five sources, among them "daily and weekly tasks (`QuestConfig`)".
- DD 4.33, line 417: "Quests has a claimable badge."
- DD 4.31, line 410: "Quests moves from the top-right row to an icon button directly above Shop"; DD 4.40, line 575 (replacing
  line 574): "the right column holds Quests and Shop".
- DD 7, lines 1071-1072: the saved quest keys are `QuestDailyKey`, `QuestWeeklyKey`, `QuestDaily`, `QuestWeekly`,
  `QuestDailyClaimed`, `QuestWeeklyClaimed`.
- Change log 2026-11-20 (line 1342): "Quest names "Finish 3 races" / "Finish 20 races" -> "Win 3 races" / "Win 20
  races": the count was always track wins."

## Quests

`src/shared/QuestConfig.luau:9-66`. Ids are permanent save keys (`src/shared/QuestConfig.luau:2`). Gems per quest:
`GemConfig.Daily` 5 and `GemConfig.Weekly` 25 (`src/shared/GemConfig.luau:5-6`; `docs/SIDEKICK_SPEC.md` "Gems",
**placeholder** per DD 4.35:432).

| Id | Period | Metric | Target | Name | Potion reward | Gems |
|---|---|---|---|---|---|---|
| `daily_races` | daily | Races | 3 | Win 3 races | Luck I x1 | 5 |
| `daily_rolls` | daily | Rolls | 5 | Complete 5 rolls | Money I x1 | 5 |
| `daily_discover` | daily | Discoveries | 1 | Discover 1 character | Speed I x1 | 5 |
| `weekly_races` | weekly | Races | 20 | Win 20 races | Money I x2 | 25 |
| `weekly_discover` | weekly | Discoveries | 5 | Discover 5 characters | Luck I x2 | 25 |
| `weekly_potions` | weekly | Potions | 3 | Use 3 potions | Speed I x2 | 25 |

Targets, potion rewards and the quest list are **proposed**; Gem amounts are **placeholders** (above). Names are
fixed where the change log rules them ("Win 3 races", "Win 20 races"), else **proposed**.

## Periods

- Daily quests reset at 00:00 UTC: period key `floor(now / 86400)` (`src/shared/QuestConfig.luau:7`, `:73`).
- Weekly quests reset at Monday 00:00 UTC: key `floor((now + 3 days) / 604800)` (`src/shared/QuestConfig.luau:8`,
  `:71`).
- When the key changes, that period's progress and claims start empty (`src/server/QuestService.luau:42-51`). The
  reset happens on the player's next progress, claim, load or save (`src/server/QuestService.luau:55`, `:87`, `:103`,
  `:138`).
- `QuestConfig.SecondsUntil` gives the seconds to the next reset (`src/shared/QuestConfig.luau:76-81`).

| Number | Value | Status |
|---|---|---|
| Daily period | 86,400 s, from 00:00 UTC | **proposed** |
| Weekly period | 604,800 s, from Monday 00:00 UTC | **proposed** |

## Progress

The server counts every metric; a metric adds 1 to each unclaimed quest of that metric in both periods, capped at
the quest's target (`src/server/QuestService.luau:98-117`).

| Metric | Counted when | Where |
|---|---|---|
| Races | the runner wins a track against its enemy (not while travelling) | `src/server/RaceService.luau:487-493` |
| Rolls | every roll, an auto-sold roll included | `src/server/GachaService.luau:419` |
| Discoveries | a roll gives a character the player did not own | `src/server/GachaService.luau:420-422` |
| Potions | the player uses a potion | `src/server/BoostService.luau:134` |

## Claims

- `Remotes.QuestClaim` (RemoteFunction) takes `(weekly: boolean, id: string)` (`src/server/QuestService.luau:167-179`).
- Refused with a reason, changing nothing (`src/server/QuestService.luau:128-150`, `:162-178`): before the save loads
  or while World travel holds the player frozen (`Travelling`, W2-02, `docs/WORLD2_SPEC.md` "Undecided arrival")
  ("Data not loaded"; a failed load plays on unsaved), bad arguments ("Invalid quest"), a second call within
  `REMOTE_COOLDOWN` ("Please wait"), an unknown id ("Unknown quest"), already claimed ("Already claimed"), progress
  under the target ("Quest incomplete").
- A claim marks the quest claimed, adds the potion reward to the player's potions and pays the Gems
  (`src/server/QuestService.luau:151-155`). Each quest is claimed at most once per period.

| Number | Value | Where | Status |
|---|---|---|---|
| `REMOTE_COOLDOWN` | 0.2 s between two claims | `src/server/QuestService.luau:11` | **proposed** |

## Save and replication

- Saved keys (DD 7, lines 1071-1072): `QuestDailyKey`, `QuestWeeklyKey` (period keys), `QuestDaily`, `QuestWeekly`
  (id -> progress), `QuestDailyClaimed`, `QuestWeeklyClaimed` (id -> 1) (`src/server/QuestService.luau:85-96`;
  `src/server/PlayerData.luau:558`, `:592-597`).
- On load, saved maps are cleaned (string ids, whole counts >= 0) (`src/server/QuestService.luau:13-23`, `:73-83`;
  `src/server/PlayerData.luau:291`). A player with no save starts at the current periods (`src/server/QuestService.luau:25-40`,
  `src/server/PlayerData.luau:237`).
- Replicated as player attributes `QuestDailyKey`, `QuestWeeklyKey`, and JSON strings `QuestDailyProgress`,
  `QuestWeeklyProgress`, `QuestDailyClaimed`, `QuestWeeklyClaimed` (`src/server/QuestService.luau:53-62`).
- `QuestService` is a required boot step (`src/server/Main.server.luau:378`).

## UI

Display only (DD 4.42:595). `Client/BoostDailyUi` draws the Quests view of the shared Daily modal;
`Client/QuestAnimeStyle` gives it the Scroll Dojo look (DD 4.46) on the Index frame
(`src/client/QuestAnimeStyle.luau:1-17`).

- Opened from the Quests button in the right column (`HudChrome/ShopColumn/Quests`, key Q); a second press closes it
  (`src/client/HudChrome.client.luau:168`, `:179`; `src/client/BoostDailyUi.client.luau:832-844`). New 2026-11-30 (owner,
  DD 4.43 "Sakura Dojo Hub" item 6): a Quests board in the hub whose prompt opens the Quests panel, with a QUESTS header
  (`docs/WORLD_REDESIGN_SPEC.md` 4.5); not built yet.
- DAILY and WEEKLY tabs (`src/client/BoostDailyUi.client.luau:155-166`, `:818-831`).
- One row per quest: name, "<current> / <target> • <reward>", and a button "CLAIM" (active), "IN PROGRESS" or "CLAIMED"
  (UI fix pass 2026-12-08: was "LOCKED", which misnamed DD 4.42 / 4.46's in-progress state; the wording is **proposed**).
  Rows are tinted by state: Ready, Progress, Claimed (`src/client/BoostDailyUi.client.luau:715-791`;
  `src/client/QuestAnimeStyle.luau:12-17`, colours **placeholder**).
- A detail card for the selected row: "DAILY QUEST" / "WEEKLY QUEST", the name, a progress bar with
  "<current> / <target>  (<pct>%)", and "REWARD • x<n> <potion> • <gems> Gems" (`src/client/BoostDailyUi.client.luau:660-682`).
  Hidden on phones (`src/client/BoostDailyUi.client.luau:348`).
- Footer: "<n> READY · <claimed> / <total> CLAIMED" (`src/client/BoostDailyUi.client.luau:792`).
- A claim calls `QuestClaim` and shows "Claimed <potion>" or the server's reason (`src/client/BoostDailyUi.client.luau:777-790`).
  An open view redraws when the quest attributes change (`src/client/BoostDailyUi.client.luau:801-816`).
- The HUD Quests button shows a badge with the number of claimable quests, from the same attributes
  (`src/client/HudChrome.client.luau:472-494`, `:604-610`).

## Tests

- UI: `quest_incomplete` and `quest_complete` fixtures (today's `daily_races` at 0 or at its target) and the
  `quest_claim_*` clicks (`src/server/ServerTest/UiTestSetup.server.luau:1542-1550`;
  `src/client/UiTest/UiSpec.luau:3310-3320`).
- Server: quest claims and their Gems in `src/server/ServerTest/GemTests.luau` (`:21-26`). No server test reads the
  saved quest keys by name.

## Open

- Question, DD 4.42:594 "Same footprint and proportions as the Index". On phones the quest detail card is hidden
  (`src/client/BoostDailyUi.client.luau:348`); the Index layout on phones was not compared. Owner to confirm this is
  allowed.
