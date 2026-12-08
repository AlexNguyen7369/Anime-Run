# Squad Bonus

Spec for design doc 4.50 "Squad Bonus" (owner 2026-12-08). The design doc (`docs/GAME_DESIGN_REQUIREMENTS.md`) is the
top rule; this spec never contradicts it. Values marked **placeholder** or **proposed** are tunable; the rest is 4.50.

Related: luck parts (`src/server/GachaService.luau` `GachaService.Luck`, `GachaConfig.Multis`), VIP's +10% Luck (DD
4.39), luck never affects summons (DD 4.36), roll Details (DD section 6), HUD look (DD 4.46 "HUD look"), the badge
"Squad Up" that reads this bonus (DD 4.51, `docs/BADGES_SPEC.md`, not part of this spec).

## 1. Rule (DD 4.50)

- A player's Roblox friends in the same server raise that player's character-roll Luck by `GachaConfig.FRIEND_LUCK`
  (0.1, **placeholder**) per friend present, counting at most `GachaConfig.FRIEND_CAP` (3, **placeholder**) friends.
  0 / 1 / 2 / 3 / 4+ friends give +0 / +10 / +20 / +30 / +30%.
- Luck only. It never touches cruise (DD 4.13), Money, Gems or Sidekick summons (DD 4.36 "Luck never affects summons").
- The server decides. Nothing is saved. World 1 and World 2 behave the same (one source tree, no world branch).

## 2. Counting friends (server, `src/server/SquadService.luau`)

- Friend check: `Player:IsFriendsWith(other.UserId)`. It yields and can fail, so it runs inside `pcall`; an error, or
  any answer other than `true`, counts as "not a friend".
- Cache: a successful answer is kept per pair of players for the session (both directions: friendship is mutual) and
  dropped when either player leaves. An error is **not** cached, so the next count asks again (**proposed**; the
  conservative reading of "an error counts as not a friend": that count only).
- Recount when:
  - a player joins (`Players.PlayerAdded`): the new player and every other player in the server;
  - a player leaves (`Players.PlayerRemoving`): every other player in the server, never counting the one leaving
    (Roblox still lists the leaving player in `GetPlayers` while `PlayerRemoving` runs);
  - every `SquadService.REFRESH_SECONDS` (60 s, **proposed**) for every player, as a slow catch-all (a friendship
    made or ended during the session, an error earlier).
- Count = the number of other players in the server the player is friends with. A player is never their own friend.
- Attribute: `SquadFriends` on the Player = `min(count, FRIEND_CAP)`, a whole number from 0 to 3. It is first written
  when the player's first count finishes (0 included); until then it is missing, which reads as 0 everywhere. Read
  by the luck (below) and the client (display only).
- Overlapping recounts of one player (a join and a leave close together): only the latest one writes the attribute.

## 3. Luck (server, `GachaService`)

- `GachaConfig.SquadLuck(friends)` = `FRIEND_LUCK x min(friends, FRIEND_CAP)`; a non-number, NaN, negative or
  fractional count is cleaned to a whole number from 0 (0 for anything that is not a usable number).
- The value is added to the **additive** Luck part of `GachaConfig.Multis` (`1 + points + tree + VIP + Lucky + Relics
  + Squad`), the same part as VIP's +10%. So it stacks with the rebirth luck multi, luck potions, weather and admin
  luck exactly as VIP does: they multiply the whole additive part.
- Unlike VIP, it is not paid luck: it is added whatever the player's paid random items policy (DD section 6 limits
  paid luck only). See question Q2.
- `GachaService.Luck` is the only place it enters. Sidekick summons never read `GachaService.Luck` (DD 4.36), so
  summons are unchanged.

## 4. Shown (client, display only)

- **Details** (`src/client/RollOptions.luau`): the roll Details luck line reads
  `Your luck: x<luck>   Turbo roll: x<turbo>   Squad Bonus: +<N>%` while `SquadFriends > 0`, else as today. The odds
  rows already use the server's `GetRollLuck`, which includes the bonus (DD section 6: odds at the current luck).
  The Details popup shows one total luck, no per-source list today; see question Q1.
- **HUD chip** (`src/client/SquadChip.client.luau`): since 2026-12-08 its pill takes the other pills' DD 4.46 "Neon dojo
  trim" colours (`docs/UI_NEON_TRIM_SPEC.md`), which replace the dark fill below. A small "SQUAD +N%" round pill with an icon on its left, in
  the old HUD's look (DD 4.46 "HUD look": the dark round pill of the top-right pills and the World label: dark
  (18, 18, 21) at 0.12 transparency, fully round corners, white FredokaOne text with a `UiTheme.Outline` outline; the "+N%" in the HUD gold
  `UiTheme.Palette.Gold`, as in the chip art the owner approved 2026-12-08).
  - Position (**proposed**; lead's phone check 2026-12-08 found the first spot, centred over the Turbo bar, on top
    of TeamHud's team row, which sits in the retired LEVEL bar's place over the bar): level with the Turbo bar, 8 px to
    its right, stepping right past anything in the way (on desktop the Upgrade button, so the chip sits just right of
    it); if that leaves the screen, the same to the left; if that fails too, centred above the bar, stepping up past
    the team row. Never more than 140 px from the Turbo bar. Clear of: the team row (portraits, glow, stamina arcs and
    seconds, bonus badge, marker, info card), the Turbo bar, Speed, Money, Gems, the Auto / Upgrade pair, the weather
    icon and potion bottles, and every visible touch button (Roblox's `TouchGui` controls and `ContextActionGui`
    buttons). Rechecked every 0.2 s (the active portrait grows and bobs); a spot that is still clear is kept. If no spot
    is clear it sits right of the bar, and `ui_squad_chip` reports it. Scaled with the Turbo bar (22 px tall at full
    size, width fits the text).
  - Hidden while `SquadFriends` is 0 or missing. No existing HUD element moves or resizes.
  - Icon: an `ImageLabel` showing `assets/ui/squad/squad_icon_128.png` (approved by the owner 2026-12-08); empty
    until the image is uploaded and its id is set.
- **Toast** (`TeamToast` `Message`, the same plate as the travel toast): when `SquadFriends` changes to a value above
  the last shown one, "A FRIEND JOINED! SQUAD +N%"; below it, "A FRIEND LEFT. SQUAD +N%" (or "SQUAD BONUS OFF" at 0)
  (text **proposed**). The first value after joining toasts only when above 0 ("SQUAD +N%: FRIENDS HERE"). A fourth
  friend arriving changes nothing shown (the count is capped), so no toast.

## 5. Tests

- Offline (`src/server/ServerTest/SquadTests.luau`, scenario `squad`, both worlds, pinned in
  `tools/lune/offline_suite.luau`): 0 / 1 / 3 / 5 friends give +0 / +10 / +30 / +30% Luck; summon cost and odds read
  nothing from it; it stacks with rebirth, a luck potion and weather exactly as VIP's additive part does; non-friends do
  not count; a friend leaving lowers the count; an `IsFriendsWith` error counts as not a friend; the attribute is capped
  and nothing is saved.
- Studio (lead): the chip and toast on desktop and on a phone viewport, both worlds; two real friends in a live server
  if one is available (Studio test players cannot be friends).

## 6. Open questions for the owner

- Answered (owner 2026-12-08, verbatim "go ahead with reccomended": keep as built): Q1 Details keeps one luck line with "Squad Bonus: +N%" added, no full per-source
  list; Q2 the Squad Bonus goes to every player, policy-restricted ones included; Q3 the chip position and toast text stay
  as built (values still **proposed**, tunable). The questions were:
- Q1: Details has no per-source luck list today, only one total. This build adds "Squad Bonus: +N%" to the luck line.
  Should Details list every luck source (rebirth, VIP, potions, weather, Relics, Squad)?
- Q2: VIP's +10% Luck is off for players whose policy restricts paid random items. The Squad Bonus is free, so this
  build gives it to every player. Confirm.
- Q3: Chip position (beside the Turbo bar, see section 4) and the toast text are proposed (the icon art was approved 2026-12-08).
- Q4 (answered by the owner 2026-12-08, "keep the dark grey pill"): the chip keeps the 4.46 dark pill (18, 18, 21) at
  0.12, not the mock's navy. Superseded the same day by design doc 4.46 "Neon dojo trim": the chip's pill takes the
  lacquer plum, gold rim and glow of the other pills (`docs/UI_NEON_TRIM_SPEC.md`).
