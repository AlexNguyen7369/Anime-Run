# Analytics spec

Rule: design doc section 7 "Analytics" (owner 2026-12-09, verbatim "go ahead with recommended, start analytics and
ascension", proposal 1 of the long-term proposals page, tracking approved as listed):

> the server sends Roblox `AnalyticsService` events: an onboarding funnel (spawn, starter pick, first roll, first race,
> first race won, first Sidekick, first rebirth, first Ascension; then team full, first loss and first upgrade, owner
> 2026-12-16), economy events for every Gem and Money source and sink, and a few custom events (panel opened, boss
> event entered, duel started; relay started and relay finished, from the relay spec the owner approved 2026-12-16,
> 4.57). Display and gameplay never change;
> events never block or fail a game action. No personal data beyond what Roblox attaches.

Every event name, step name, transaction type, item id, field value, limit and interval below is **proposed**.

API, limits and naming follow Roblox's AnalyticsService guide (the "Instrument Analytics" skill: API reference,
economy, funnel and custom events, patterns). In short:
- `AnalyticsService` sends only from the server and only from a published place. Studio play-tests are dropped.
- Calls:
  - `LogEconomyEvent(player, flowType, currency, amount, endingBalance, transactionType, itemSku?, customFields?)`
  - `LogOnboardingFunnelStepEvent(player, step, stepName?, customFields?)`
  - `LogCustomEvent(player, eventName, value?, customFields?)`
- `amount` is always positive. `endingBalance` is the balance after the transaction.
- Limits, per place: 10 currencies, 10 funnels (one reserved for onboarding), 100 steps per funnel, 100 custom event
  names, 3 custom fields (`CustomField01..03`, string values), 8,000 field-value combinations.
- The rate is 120 + 20 x CCU events a minute for the whole place; events past it are dropped silently.

## 1. Where it lives

- `src/server/AnalyticsEvents.luau` is the only module that talks to `AnalyticsService`. Services call its functions
  after their action went through.
  - Every function runs inside `pcall` and sends from `task.spawn`. A failing or yielding service therefore never
    blocks, errors or changes the action that called it.
  - Nothing is sent for a bad amount (0, negative, NaN, infinite, not a number), an unknown currency or a non-player.
  - Tests swap the service for a recording fake (`SetAdapter`).
- Only the `Player` and server values are sent: amounts, balances, ids from the game's own catalogs, and panel names.
  No names, chat or user text.
- `Main.server.luau` starts it (`Required = false`):
  - the `Remotes.PanelOpened` remote;
  - the payout flush every 60 s;
  - a flush when a player leaves.

## 2. Onboarding funnel (`LogOnboardingFunnelStepEvent`)

| Step | Name | Sent when | Where |
|---|---|---|---|
| 1 | `Joined` | A brand new save loads in World 1. This is the "spawn": the moment the starter popup is set up | `GachaService.luau:743` (`CheckStarter`) |
| 2 | `Starter Picked` | The starter pick is accepted | `GachaService.luau:766` (`PickStarter`) |
| 3 | `First Roll` | The roll that makes `Rolls` 1 | `GachaService.luau:462` (`rollOnce`) |
| 4 | `First Race` | An NPC race finish, won or lost, in World 1 by a player whose `BestTrack` is 0 (`finishRace` runs only for NPC races, so a duel finish never counts) | `RaceService.luau:554` (`finishRace`) |
| 5 | `First Race Won` | The same finish, won | `RaceService.luau:556` |
| 6 | `First Sidekick` | A summon that keeps a Sidekick while `SidekickFreeUsed` is still false: the free summon, or a paid one before it | `SidekickService.luau:142` (`summon`) |
| 7 | `First Rebirth` | A rebirth to level 1 by a player whose `Ascension` attribute is 0 | `RebirthService.luau:109` → `AnalyticsEvents.luau:332` (`Rebirthed`) |
| 8 | `First Ascension` | An Ascension to rank 1 | `AnalyticsEvents.luau:341` (`Ascended`, from `AscensionService.Ascend`) |
| 9 | `Team Full` | The first time a team holds 3 characters (owner 2026-12-16), in World 1, by a player with no rebirth (PR #47 review, 2026-12-16) (**proposed**) | `GachaService.luau:796` (`SetTeam`), `GachaService.luau:426` (`FillTeam`, a kept roll), both through `teamFullStep` (`:395`) |
| 10 | `First Loss` | The first NPC race lost, in World 1, by a player with no rebirth (owner 2026-12-16, **proposed**) | `RaceService.luau:567` (`finishRace`) |
| 11 | `First Upgrade` | The first upgrade-tree purchase by a player with no rebirth (owner 2026-12-16, **proposed**) | `UpgradeService.luau:207` (`Buy`) |

Step numbers never change meaning. A new step is added at the end, because the dashboard keeps its history by number.

### How "first" is known (no new saved key)

Each step is sent only when the saved data shows that the step is reached for the first time:
- a save with no characters (step 1);
- the one accepted starter pick (step 2);
- `Rolls` going from 0 to 1 (step 3);
- `BestTrack` 0 (steps 4 and 5);
- `SidekickFreeUsed` false (step 6);
- level 1 with no Ascension (step 7);
- rank 1 (step 8);
- a team change (`SetTeam`, or a kept roll filling a slot, `FillTeam`) that takes the team from fewer than 3
  characters to 3, in World 1, by a player whose `RebirthBest` is 0; a load never counts, so a save that already holds
  a full team never sends it, and a veteran who refills a team never does either (step 9, World 1 and no rebirth
  since the PR #47 review, 2026-12-16, **proposed**);
- a World 1 NPC race lost (not frozen) by a player whose `RebirthBest` is 0, so neither a rebirth nor an Ascension has
  happened (step 10);
- an upgrade-tree purchase that takes the player's bought tiles from none to one, by a player whose `RebirthBest` is 0
  (step 11).
- "No rebirth" (steps 9, 10 and 11) is `AnalyticsEvents.NeverReborn`: `RebirthBest` 0 and `RebirthLevel` 0 (the level
  is checked too for a player whose `RebirthBest` is not set yet; `RebirthBest` is never below it).

`AnalyticsEvents.Step` also sends each step at most once per player per server session.

Repeats can still happen in a few cases, but only across sessions:
- a player who joins and leaves before picking a starter (step 1);
- a player who loses races but never wins one (step 4);
- a paid summon and then the free one (step 6);
- a player who empties a full team and fills it again in a later session (step 9);
- a player who loses races in more than one session before a first rebirth (step 10).

Roblox's onboarding funnel counts each step once per player and ignores repeats, so a repeat only costs one event of
the rate budget. This is why no saved key was added. The save list in design doc 7 is the owner's rule (CORE-11), and
`VERSION` stays 19. Agent 1's Ascension branch already adds `Ascension`, `AscensionPoints` and `RebirthBest`.

Owner question (`docs/OWNER_QUESTIONS.md` 2026-12-09):
- A player who started before analytics shipped can reach a later step (most often step 8, `First Ascension`) without
  ever sending the earlier ones.
- Roblox then completes the earlier steps for them, so the later steps of the funnel count players who never were new.
- A small saved key (for example `Onboarding = { step = true }`, additive) would let the server send steps only for
  players whose step 1 was sent. That needs the owner, because it adds a saved key.
- Until then, read the funnel against step 1, which counts only brand new saves.

## 3. Economy events (`LogEconomyEvent`)

Two currencies (of 10): `Money` (the leaderstat) and `Gems` (the player attribute). The ending balance is the shown
balance after the change. Past 2^53 that is the nearest double, the same number the HUD shows. Transaction types are
Roblox's enum names: `Gameplay`, `Shop`, `IAP`.

"Batched" rows happen many times a minute for an idle runner. For those, the server adds up the amounts per player and
per row, and sends one event every 60 s and when the player leaves. That event carries the balance at the time it is
sent. Everything else is sent at once.

### Money sources

| Source | Type | Item | Batched | Change / event |
|---|---|---|---|---|
| Race win pay (NPC race, `payOut`) | Gameplay | `RaceWin` | yes | `RaceService.luau:401` / `:405` |
| Race pad pay (run with no NPC, `payPads`) | Gameplay | `RacePad` | yes | `RaceService.luau:664` / `:666` |
| Roll sold by auto sell | Shop | `AutoSell` | yes | `GachaService.luau:468` / `:470` |
| Spare sale, one character (`SellSpares`) | Shop | `SellSpares` | no | `GachaService.luau:595` / `:599` |
| Spare sale, many (`SellSparesMany`) | Shop | `SellSpares` | no | `GachaService.luau:646` / `:650` |
| Relic sale | Shop | `SellRelic` | no | `RelicService.luau:161` / `:165` |
| Boss stage 1 pay | Gameplay | `BossStage1` | no | `BossEventService.luau:342` / `:344` |

The amount is what `MoneyService.Award` reports as paid. At the Money cap that is the room left, and $0 sends nothing.

### Money sinks

| Sink | Type | Item | Change / event |
|---|---|---|---|
| Market aura or trail | Shop | `<Kind>:<id>` (e.g. `Aura:azure_aura`) | `MarketService.luau:86` (exact) and `:94` / `:96` |
| Potion (Shop page and Market potions) | Shop | potion id | `BoostService.luau:159` and `:166` / `:168` |
| Upgrade tile | Shop | tile id | `UpgradeService.luau:197` and `:202` / `:204` |
| Rebirth (the reset takes the whole balance) | Gameplay | `Rebirth` | `RebirthService.luau:104` / `:109` (`AnalyticsEvents.Rebirthed`) |
| Ascension (the reset takes Money, design doc 4.52) | Gameplay | `Ascension` | hook `AnalyticsEvents.Ascended`, wired at integration |

### Gems sources

| Source | Type | Item | Batched | Change / event |
|---|---|---|---|---|
| Race win and first clear (one event for their sum) | Gameplay | `RaceWin` | yes | `RaceService.luau:604` / `:605` |
| Quest claim | Gameplay | quest id (e.g. `daily_races`) | no | `QuestService.luau:155` / `:156` |
| Summon sold by Sidekick auto sell | Shop | `SidekickAutoSell` | no | `SidekickService.luau:150` / `:151` |
| Sidekick hand sell | Shop | `SellSidekick` | no | `SidekickService.luau:234` / `:235` |
| Boss stage 2 pay | Gameplay | `BossStage2` | no | `BossEventService.luau:348` / `:350` |
| Robux Gem pack | IAP | pack id (`gems_1000` ...) | no | `ShopService.luau:245` / `:247` |

A Gem pack is logged inside its receipt's grant, only after the Gems were added. A repeat of a receipt that was already
granted never reaches the grant, so it is never logged twice. This is the guide's "Source (IAP)" event. It is not a
duplicate of the Monetization dashboard: it records what the Robux bought.

### Gems sinks

| Sink | Type | Item | Change / event |
|---|---|---|---|
| Sidekick summon, 1x or 10x | Shop | `Summon1`, `Summon10` | `SidekickService.luau:137` / `:140` |

The free summon costs 0 and sends no economy event.

### Not economy events

- These pay no Money and no Gems:
  - daily login: potions and a rare character (`DailyLoginService.luau:104-111`);
  - codes: potions (`ShopService.Redeem`, `CodeConfig.luau:3` "Codes never pay Money");
  - gifts and the Robux potion products: potions (`GiftService`, `ShopService.ProcessReceipt`).
  - Potions are not a tracked currency (proposed: they could become a third currency later).
- Admin commands (`AdminService.luau:237-289`, `:578-579`) are not player economy and are not logged.
- The one-time Workshop refund that a save older than VERSION 19 gets at load (`PlayerData.luau:277`, design doc 4.43) is
  not logged. It is part of loading the save, not a new payout, and every save it applies to was already migrated
  before analytics shipped (proposed reading).

`tools/lune/analytics_check.luau` fails if any other Money or Gems change in `src/server` has no `AnalyticsEvents`
call after it, unless it carries the tag "analytics: not logged" with a reason. It skips `MoneyService`, the load in
`PlayerData`, `AdminService` and the tests.

## 4. Custom events (`LogCustomEvent`, value 1)

| Event | Field 01 | Sent when | Where |
|---|---|---|---|
| `PanelOpened` | `Panel - <name>` | A client reports a panel it opened (below) | `AnalyticsEvents.PanelOpened` |
| `BossEventEntered` | `Boss - <boss id>` | A boss event join went through (also a rejoin) | `BossEventService.luau:921` |
| `DuelStarted` | `Track - <n>` | An accepted duel starts its countdown: one event for each of the two players | `DuelService.luau:239-240` |
| `RelayStarted` | `Players - <n>` | A relay run starts (design doc 4.57; **proposed**): one event for each relay player | `RelayService.luau:576` |
| `RelayFinished` | `Tracks - <n>` | A relay ends for a player (taken out or the end): tracks won so far, once for each relay player (**proposed**) | `RelayService.luau:355` |

### PanelOpened remote

- `Client/PanelSwitch` fires `Remotes.PanelOpened` (a RemoteEvent) with the panel's registered name whenever a
  registered panel opens. The call is inside `pcall`, and display does not change.
- The server sends `PanelOpened` only when all of these hold:
  - the player's save has loaded (`DataLoaded`);
  - the name is in `AnalyticsEvents.PANELS`: `Backpack`, `BossGuide`, `Checkpoints`, `Daily`, `DuelInvite`,
    `DuelPick`, `Index`, `Market`, `Rebirth`, `Relay`, `RelayInvite`, `Settings`, `Shop`, `Sidekicks`, `Stats`, `Team`, `Upgrades`;
  - the same panel was not reported by this player in the last 10 s (`PANEL_REPEAT`);
  - the player sent fewer than 6 in the last 60 s (`PANEL_PER_MINUTE`).
- Anything else is dropped without an answer: junk types, unknown names, a 10,000-character string.
- `analytics_check` fails if a panel registered in `src/client` is missing from the list.
- The remote is in `RemoteGuardTests.HANDLERS`.

## 5. Budget

- Names:
  - currencies: 2 of 10;
  - funnels: only onboarding, 1 of 10;
  - steps: 11 of 100;
  - custom event names: 5 of 100.
- Field values, all from fixed lists: 17 panels, the boss catalog, the track numbers.
- Item ids, all from catalogs: quest ids, pack ids, potion ids, tile ids, Market items, and fixed names.
- Rate, per player per minute:
  - at most 4 batched payout events (race Money, pad Money, auto sell Money, race Gems);
  - at most 6 panel events;
  - the player's own purchases, sales and claims.
  - That is well under the 20 a minute each player adds to the place's limit, except during a burst of hand sales.

## 6. Tests

- `src/server/ServerTest/AnalyticsTests.luau`, scenario `Scenarios.analytics`, offline with `FRAMES=1` in both worlds.
  It uses a recording fake `AnalyticsService` and checks:
  - Every source and sink above, through the real services, fires once with the right currency, amount, type, item
    and ending balance.
  - A refused action sends nothing.
  - Batched rows send their sum once at the flush.
  - Each funnel step fires once. Step 1 fires for new saves only. Steps 4 and 5 fire in World 1 only. Step 7 does not
    fire after an Ascension.
    Step 9 fires on the change that fills the third team slot only; steps 10 and 11 not for a reborn player; step
    11 not for a save that already owns a tile; a refused action sends no step.
  - A failing service never throws, and a spare sale still pays.
  - The panel remote's guard and rate limit hold.
- `tools/lune/analytics_check.luau`: the source scan in section 3 and the panel list in section 4.
- `RemoteGuardTests.remote_guards`: the new remote's loading and junk guards.

## 7. Integration (feature/alex/asc-server)

The Ascend action calls `AnalyticsEvents.Ascended(player, newRank, moneyTaken)` after it goes through. `moneyTaken` is
the Money the reset took, and step 8 is rank 1.

`AnalyticsEvents.Rebirthed` reads the `Ascension` player attribute, so a rebirth back to level 1 after an Ascension is
not a first rebirth. If Ascension saves its rank under another attribute name, or `RebirthBest` is the better test,
change it there.
