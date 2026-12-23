# Badges

Written 2026-12-08 from design doc 4.51 (owner 2026-12-08, approved with 4.50 Squad Bonus: "approve squad bonus and
badges, start implementing"). The design doc (`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never
contradicts it. Names and descriptions are **proposed**. Icons: V2 "Neon Dojo", approved by the owner 2026-12-08,
`assets/ui/badges/final/<key>.png`.

Code: `Shared/BadgeConfig` (keys, names, descriptions, ids), `Server/BadgeAwards` (the awards, the per-session cache,
the join check). Tests: `Server/ServerTest/BadgeTests.luau` `badges` (both worlds, offline and Studio).

## Rule (DD 4.51)

- "Roblox badges for milestones, awarded once by the server in both worlds (one universe, one badge set)."
- "Names and descriptions are generic (section 5: no real character or series names)."
- "Badge ids live in `Shared/BadgeConfig`; an id of 0 means "not created yet" and that badge is never awarded. The owner
  creates the badges (creation past Roblox's free daily allowance costs Robux, the owner's call)."
- "On join the server also awards any badge whose milestone the save already shows (rebirth >= 1, World 1 best track
  >= 10, a Mythic owned or in the Index), so existing players are not left out. A failed award is retried on the next
  trigger and never blocks play."

## The set

Every id is 0 until the owner creates the badge and pastes its id into `BadgeConfig.IDS`.

| Key | Display name (proposed) | Description (proposed, generic) | Server trigger | Join check (retro) | Id |
|---|---|---|---|---|---|
| `FirstVictory` | First Victory | Win your first race against a rival. | An NPC race won: `RaceService` `finishRace`, `win` true (`src/server/RaceService.luau:602`, `BadgeAwards.RaceWon`) | none (DD 4.51 lists none) | 0 |
| `TrackTenChampion` | Track Ten Champion | Beat Track 10 in the first world. | The same win, in World 1 (`WorldConfig.Id == 1`) on track number >= 10 (World 1 has 10 tracks, so Track 10) | World 1 best track >= 10: `BestTrack` in World 1, `World1BestTrack` (PlayerData's mirror) in World 2 | 0 |
| `Reborn` | Reborn | Rebirth for the first time. | `RebirthService.Rebirth` succeeds (`src/server/RebirthService.luau:106`, `BadgeAwards.Rebirthed`) | `RebirthBest` >= 1 (the highest rebirth reached, design doc 4.52; was `RebirthLevel`) | 0 |
| `BossBreaker` | Boss Breaker | Help defeat a boss in a boss event. | `BossEventService.End("Defeated")`: every player still in `Members` when the last stage's HP reaches 0 (`src/server/BossEventService.luau:1162`, `BadgeAwards.BossDefeated`) | none | 0 |
| `MythicPull` | Mythic Pull | Roll a Mythic character. | A character roll whose result is a rollable character of rarity `Mythic`, kept or auto sold (`GachaService` `rollOnce`, `src/server/GachaService.luau:477`, `BadgeAwards.Rolled`). Sidekick summons (`SidekickService`) never call it. | a rollable Mythic in `GachaData` (owned or discovered in the Index) | 0 |
| `RiftWalker` | Rift Walker | Arrive in the second world. | Join of the World 2 place (`WorldConfig.Id == 2`) once the save is loaded (`DataLoaded`) | the same check on join | 0 |
| `SquadUp` | Squad Up | Play with a friend in the same server. | The player attribute `SquadFriends` (DD 4.50, set by the Squad Bonus server) becomes > 0 | `SquadFriends` > 0 once the save is loaded | 0 |

Line numbers are the hook lines as of the code commit on `feature/alex/badges`.

## How an award runs

- `BadgeAwards.Award(player, key)`: returns at once when the key's id is 0 (or unknown), when this session already knows
  the player has it, or when an award of that key for that player is already in flight. Otherwise it runs, in
  `task.spawn` (gameplay never waits): `UserHasBadgeAsync` (once per player, badge and session; the answer is cached),
  then `AwardBadge` if not owned. Both are inside `pcall`.
- A `pcall` error or a `false` from `AwardBadge` marks nothing: the next trigger of that key tries again (DD 4.51).
  A `UserHasBadgeAsync` error is not cached either.
- A real new award (`AwardBadge` returned true) tells that player's client: `Remotes.BadgeAwarded:FireClient(player,
  key)` (made by `Server/Main` at start; server to client only, no handler), so `Client/AudioMoments` plays `MetaBadge`
  (DD 4.58, `docs/AUDIO_SPEC.md` 4.2; lead 2026-12-23). Never for a badge already owned (the join check included), a
  failed award or a repeated trigger. A notify error is caught and never undoes the award. Test seam: `BadgeAwards.Notify`.
- The cache is per server session, keyed by UserId, and dropped when the player leaves.
- The Roblox calls go through an adapter (`BadgeAwards.SetAdapter`): `{ Has = fn(userId, badgeId), Award = fn(userId,
  badgeId) }`. The default adapter is `BadgeService`; tests inject a fake and never reach the real one.
- Players: a real `Player` uses its `UserId`; a test fake (a Folder with a `UserId` attribute, `AcceptanceSupport
  .player`) uses that attribute. Anything else is ignored.
- `BadgeAwards.Start()` (from `Server/Main`, Boot step "BadgeAwards", not required, `src/server/Main.server.luau:446`) watches every player: the join
  check when `DataLoaded` turns true, Squad Up when `SquadFriends` changes, and the cache drop on leave.

## Readings (owner 2026-12-08, approved as recommended: "go ahesd off reccomended"; DD 4.51 "Readings")

1. Boss Breaker: "take part" is read as being in the event (`Members`) at the moment the boss is defeated, with any
   damage. A player who left before the defeat does not get it; no minimum damage share is asked.
2. First Victory: only an NPC race win counts. Duel wins (docs/DUEL_SPEC.md) and boss runs do not.
3. Mythic Pull: a Mythic roll counts even when auto sell sold it ("roll a Mythic character"). The Robux-exclusive runner
   (`punch_hero`, Mythic rarity, never rolled) does not count on join: the join check reads rollable Mythics only.
4. Rift Walker: awarded on a loaded join of the World 2 place (travel through the gate or an admin's `/world2` alike).
5. Track Ten Champion: no badge from a World 2 Track 10 win.

## Owner steps to create the badges (icon art approved 2026-12-08)

1. Creator Dashboard > the Anime Run experience (universe 10773557968) > Monetization or Engagement > Badges > Create
   a Badge, once per row above: name, description and the approved 512x512 icon
   `assets/ui/badges/final/<key>.png`. Roblox gives a few free badges a day;
   more cost Robux (the owner's call, DD 4.51).
2. Copy each badge's id (the number in its URL) into `src/shared/BadgeConfig.luau` `IDS`, under its key.
3. Commit, Studio-run `badges` in both worlds, and publish both places.

## Tests (`BadgeTests.badges`)

- An id of 0 never calls the adapter, for every key.
- Each key is awarded once per player per session, even after repeated triggers, and the session cache stops repeat
  calls; a second player gets their own award.
- `UserHasBadgeAsync` is called once per player and badge; an owned badge is never awarded again.
- A failed award (the adapter errors, or returns false) leaves the trigger unbroken (it returns, no error) and is
  retried on the next trigger, which then succeeds once.
- The join check awards Reborn, Track Ten Champion (World 1 `BestTrack`, World 2 `World1BestTrack`) and Mythic Pull
  from the save; nothing for a fresh save; never for the exclusive runner alone. Rift Walker only in World 2.
- The triggers: a race win (First Victory; Track Ten only in World 1 at track 10), a rebirth, a defeated boss's members,
  a Mythic roll (not a lower rarity), `SquadFriends` > 0 (not 0).
- Every name and description in `BadgeConfig` is free of the roster's real names (section 5) and every id is 0.
- Notify (`Remotes.BadgeAwarded`, 2026-12-23): once per real new award (also after a retried failure), never for an
  owned badge (the join check included) or a failed award; a notify error keeps the award. Client side:
  `tools/lune/audio_moments_test` (MetaBadge plays on the event, after the roll).
