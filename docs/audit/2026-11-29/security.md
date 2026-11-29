# Anime Run: security and exploit-resistance audit

Commit a1e72285, read-only. Scope: every client-reachable entry point in `src/server` (RemoteEvent, RemoteFunction,
ProximityPrompt, Touched, chat command, MarketplaceService callbacks). All paths are relative to `/home/dev/Anime-Run`.

Method: each handler was read end to end, with the functions it calls. Nothing was run in Studio. `selene src` was run
(0 errors, 19 warnings). The lune scenarios were not run. Every finding below is a code trace; none was reproduced on a
live server. Two findings (S-01, S-04) depend on an engine behaviour that the repo cannot show: that a client with an
exploit executor can fire `PromptGamePassPurchaseFinished` / `PromptProductPurchaseFinished` on the server. That is a
widely documented Roblox weakness, but I mark those two "handler confirmed by trace, engine step plausible".

Count: 1 critical, 1 high, 3 medium, 10 low.

## 1. Entry points and pass/fail per check

Legend: P = pass, F = fail (finding id), n/a = no such input. "Loaded" = refuses before the save has loaded.
"Trust" = a client-supplied value decides currency, speed, stamina, reward, roll, purchase, damage or destination.

### RemoteEvents with a server listener

| Remote | Handler | Types / range | NaN, inf, negative, huge | Ownership | Rate limit | Loaded | Trust | Error / yield | Verdict |
|---|---|---|---|---|---|---|---|---|---|
| SetAutoRace(enabled) | RunnerService.luau:555 | P boolean only | n/a | P own player | P 0.75 s | P | P | P | P (S-15 churn, low) |
| Duel(action, value) | DuelService.luau:344 | P "Pick"+number, "Respond"+boolean | P pick checked against server list | P A picks, B answers | P 0.25 s | P | P | P | F S-08, S-09 (low) |
| SetAutoSell(on, chance) | GachaService.luau:1164 | P boolean, whole 1..1e18 | P CleanChance | P | P 0.15 s | P | P setting only | P | P |
| SetAutoRoll(on) | GachaService.luau:1216 | P boolean | n/a | P | P 0.15 s | P | P | P | P |
| EquipCharacter(id) | GachaService.luau:1221 | P string, catalog, owned | n/a | P owns() | P 0.15 s | P | **F speed** | P | **F S-02 (high)** |
| AllocateStat(stat) | GachaService.luau:1226 | P string in PER_POINT | n/a | P | P 0.15 s | P | P server counts points | P | P |

Server-to-client only (no server listener, a client FireServer is dropped): RollResult, RollAnnounce, ExtraRolls,
BagFullHit, RunEvent, NpcRace, BossHits, BossEventChat, AdminMessage, MarketOpen. P.

### RemoteFunctions

| Remote | Handler | Types / range | NaN, inf, negative, huge | Ownership | Rate limit | Loaded | Trust | Error / yield | Verdict |
|---|---|---|---|---|---|---|---|---|---|
| BuyUpgrade(tileId) | UpgradeService.luau:284 | P string, known tile | n/a | P | P 0.15 s | P | P server price | P | P |
| PurchaseBoost(id) | BoostService.luau:164 | P known item | n/a | P | P | P | P server price | P | P |
| UseBoost(id) | BoostService.luau:169 | P | n/a | P count >= 1 | P | P | P | P | P |
| MarketPurchase(kind, id) | MarketService.luau:155 | P | n/a | P | P 0.25 s | P | P server price | P | P |
| MarketEquip(kind, id, slot) | MarketService.luau:167 | P kind, whole slot 1..3 | P | P copies >= 1 | P | P | P | P | P |
| Rebirth() | RebirthService.luau:99 | n/a | n/a | P | P 0.5 s | P | P | P | P |
| DailyClaim() | DailyLoginService.luau:117 | n/a | n/a | P | P | P | P server day | P | P |
| QuestClaim(weekly, id) | QuestService.luau:171 | P boolean, string | n/a | P | P | P | P server progress | P | P |
| SetCheckpoint(n) | CheckpointService.luau:40 | P whole 1..BestTrack+1 | P | P | P 0.5 s | P | P | P | P |
| RedeemCode(text) | ShopService.luau:372 | P string <= 32 | n/a | P once per save | P 2 s | P | P | P | P |
| BossBuy() | ShopService.luau:383 | n/a | n/a | P | P 0.25 s | P | P | yields on PolicyService each press | F S-11 (low) |
| GemPackBuy(packId) | ShopService.luau:383 | P id compared to catalogue | n/a | P | P 0.25 s | P | P | same | F S-11 (low) |
| BossUseCredit() | ShopService.luau:383 | n/a | n/a | P saved credit | P | P | P | P | P |
| PrepareGift(productId, recipientId) | GiftService.luau:245 | P | P validId | P recipient in server, not self | P 2 s after checks | P | P server grants | DataStore write per call | F S-06 (low) |
| SellSpares(id, count) | GachaService.luau:1172 | P whole 1..copies | P | P | P 0.15 s | P | P server price | P | P |
| SellSparesMany(ids) | GachaService.luau:1181 | **F size check is `#ids` only** | n/a | P | P 0.15 s | P | P | P | F S-07 (low) |
| Awaken(id) | GachaService.luau:1194 | P | n/a | P | P | P | P | P | P |
| AwakenPreview(id) | GachaService.luau:1195 | P | n/a | P | P | n/a read-only | P | P | P |
| GetRollLuck() | GachaService.luau:1208 | n/a | n/a | P | P | n/a read-only | P | P | P |
| PickStarter(id) | GachaService.luau:1235 | P in STARTER_PICKS | n/a | P once, NeedsStarter | none (cheap, one use) | P via NeedsStarter | P | P | P |
| SetTeam(ids) | GachaService.luau:1241 | P 1..3 distinct owned, number keys | n/a | P | P 0.5 s | P | P | P | P |
| TeamQuickPick(draft) | GachaService.luau:1257 | P | n/a | P | P 0.5 s | P | P read-only | P | P |
| SidekickSummon(count) | SidekickService.luau:450 | P 1 or 10 only | P | P Gems checked and spent together | P 0.25 s | P | P server cost and odds | P | P |
| SidekickFreeSummon() | SidekickService.luau:451 | n/a | n/a | P once | P | P | P | P | P |
| SidekickSell(entry) | SidekickService.luau:452 | P entry looked up in own bag | n/a | P | P | P | P | P | P |
| SidekickAutoSell(rarity, on) | SidekickService.luau:453 | P known rarities, booleans | n/a | P | P | P | P | P | P |
| SidekickEquip(characterId, entry) | SidekickService.luau:454 | P | n/a | P | P | P | **F boss damage** | P | **F S-03 (medium)** |
| RelicEquip(characterId, entry) | RelicService.luau:210 | P | n/a | P | P | P | **F boss damage** | P | **F S-03 (medium)** |
| RelicSell(entry) | RelicService.luau:211 | P | n/a | P not worn | P | P | P | P | P |
| RelicOpenChest(entry) | RelicService.luau:212 | P | n/a | P | P | P | P server roll | P | P |
| BossEventTeleport() | BossEventService.luau:1240 | n/a | n/a | P needs a geared character | P 0.25 s | P | P server lane | P | F S-10 (low) |
| BossEventSetTeam(ids) | BossEventService.luau:1243 | P | n/a | P owned and geared | P | P | P | P | P |
| BossEventPrepRun() | BossEventService.luau:1244 | n/a | n/a | P member only | P | P | P display | P | P |
| BossDodge(index, stamp) | BossEventService.luau:1245 | P | P NaN and inf refused; a huge whole index errors inside the call only | P member, one press per moment | P | P | **F client stamp** | error contained in the invoke | F S-05 (low) |
| BossOsu(k, circle, stamp) | BossEventService.luau:1246 | P | P | P one stamp per circle | none by design, bounded by its own checks | P | **F client stamp** | P | F S-05 (low) |
| BossEventLeave() | BossEventService.luau:1250 | n/a | n/a | P | P | P | P | P | F S-10 (low) |

No handler calls `InvokeClient`, so no client can hang the server.

### Other trust crossings

| Entry | Handler | Check | Verdict |
|---|---|---|---|
| MarketplaceService.ProcessReceipt | ShopService.luau:220, GiftService.luau:175 | Purchase id recorded and saved in the same UpdateAsync as the grant; in-flight and unsaved ids handled; unknown product and unloaded player answer NotProcessedYet; gift route, mailbox and tombstone de-duplicate by purchase id; session lock in PlayerData | P (S-14 edge, low) |
| PromptGamePassPurchaseFinished | PassService.luau:112 | **`purchased` is trusted, no UserOwnsGamePassAsync** | **F S-01 (critical)** |
| PromptProductPurchaseFinished | GiftService.luau:259 | **`userId` and `purchased` trusted to cancel a pending gift** | **F S-04 (medium)** |
| ProximityPrompt DuelPrompt | DuelService.luau:319 | Server checks loaded, on foot, busy, 10 s cooldown. No consent before B is locked | F S-08 (low) |
| ProximityPrompt MarketPad | MarketService.luau:182 | Only opens the panel on that client | P |
| Other prompts (Gojio, checkpoint, plaza, boss gate) | client only | No server handler; nothing granted | P |
| Touched StartPad | RunnerService.luau:572 | Player from own character, alive, visible, cooldown, not in event | P |
| Touched WinPad | MoneyService.luau:137 | Needs a part under a Model with a server-set `Owner` attribute; runners are anchored and server-owned; 5 s per pad | P |
| Touched WorldGate | WorldTravel.luau:413 | CanEnter on the server; World 2 re-checks on arrival and sends back | P |
| Chat / TextChatCommand admin commands | AdminService.luau:813, 825 | Every command passes `IsAdmin` (config ids, creator, group rank 255); Studio bypass needs `RunService:IsStudio()` | P |
| Test code in a live server | Main.server.luau:3, UiTestSetup.server.luau:20, Harness.server.luau | Main destroys ServerTest outside Studio; UiTestSetup returns early; Harness has no guard of its own | F S-12 (low) |
| Save, session lock | PlayerData.luau:181-488 | UpdateAsync lock, refused writes when another server holds it, never writes before load | P |

## 2. Findings

### S-01 (critical) Game passes are granted on a client-relayed signal
- File: `src/server/PassService.luau:112-117`. Consequence path: `src/server/GachaService.luau:123-125` and `303-308`.
- Exploit: from an executor, `MarketplaceService:SignalPromptGamePassPurchaseFinished(LocalPlayer, 2067692445, true)`
  (repeat for each id in `MonetizationConfig` PASS_IDS). The server handler sets `Pass_<id> = true` with no ownership
  check. Gain: all 10 passes for the session (2x Money, +3 Luck, +2 rolls per tick, 2x roll speed, VIP, +100 bag,
  +25 % stamina). `Pass_exclusive_runner` also triggers `GrantExclusive`, which writes the 999 Robux Saitamo runner into
  `GachaData`; it is then saved for good (the code comment says a refunded pass keeps the runner).
- Confidence: handler confirmed by trace. The client's ability to fire the signal is plausible (engine behaviour, not
  in the repo).
- Test: `passes_finished_signal_needs_ownership`, in `src/server/ServerTest/MonetizationTests.luau`, scenario `passes`.
  Needs the handler exposed as `PassService.PurchaseFinished(player, gamepassId, purchased)` (flag
  `passes_finished_api_exists` fails today). Arrange: `PassService.SetOwnerCheck(function() return false end)`, fake
  player Folder with `DataLoaded = true`. Act: `PassService.PurchaseFinished(p, 2067692445, true)`. Assert:
  `PassService.Owns(p, "exclusive_runner") == false` and
  `p.GachaData:FindFirstChild(CharacterCatalog.EXCLUSIVE_ID) == nil`. Second half: owner check returns true, same call,
  assert `Owns == true`.
- Fix in one line: on the signal, set the attribute only after `UserOwnsGamePassAsync` (the existing `ownerCheck`) says true.

### S-02 (high) EquipCharacter during a run replaces the slot's fixed cruise with any owned character's live cruise
- Files: `src/server/RaceService.luau:584-592` (`setCruise`), `src/server/GachaService.luau:588-606` (`Equip`) and
  `1221-1225` (remote), `src/server/RunnerService.luau:444-455` and `585-587` (attribute change calls `run:Refresh`).
- Exploit: while auto racing (or in a duel), `Remotes.EquipCharacter:FireServer("<fastest owned id, not the running slot's>")`.
  `Equip` skips the Team change while `AutoRacing` but still sets `EquippedCharacter`. `setCruise` sees
  `id ~= team[run.Slot]` and takes `GachaService.Cruise(player, run.Slot)`: the equipped character's cruise, computed
  live. Stamina keeps draining from the slot's own bar (`seconds[slot]`, RaceService.luau:804). On each swap the server
  resets `EquippedCharacter`; the client fires again (0.15 s cooldown). Gain: the fastest character runs on all three
  stamina bars, and a Speed potion or aura change made mid-run applies at once, against the "fixed at run start" rule
  (design doc 4.13, comment at RaceService.luau:570). More tracks won per run means more Money, Gems, BestTrack and
  gate progress; duels are affected the same way. The branch exists for admin `/kami`.
- Confidence: confirmed by trace.
- Test: `equip_mid_run_keeps_slot_cruise`, in `src/server/ServerTest/StaminaTests.luau`, scenario `stamina` (fake player
  Folder, `newFakeCharacter`). Arrange: player owns slow `A` and fast `B`, Team `{A}`, `RunnerService.Attach`. Act:
  `GachaService.Equip(p, B)` (what the remote calls). Assert:
  `RunnerService.GetRun(p).TargetSpeed == GachaService.CruiseFor(p, A, 1)` and
  `p:GetAttribute("EquippedCharacter") == A`. Today TargetSpeed equals B's cruise. Keep a second flag that an
  `AdminKami` player equipping `CharacterCatalog.KAMI_ID` still gets Kami's cruise.
- Fix in one line: `GachaService.Equip` refuses while `AutoRacing` unless the id is the admin Kami.

### S-03 (medium) Sidekick and Relic can be moved between characters during a boss fight; each hit reads live gear
- Files: `src/server/BossEventService.luau:524-532` (`slotHit`), `564-566` (`hitSpacing`), `1133-1144` (hit loop);
  `src/server/SidekickService.luau:253-276`; `src/server/RelicService.luau:99-125`. Neither Equip checks `BossEvent`.
- Exploit: join with three characters, one wearing the best Sidekick and two wearing junk. Slots hit 0.5 s apart
  (`HitEverySeconds` 1.5 over 3 slots). Before each slot's hit call
  `Remotes.SidekickEquip:InvokeServer(<that slot's character>, <best entry>)` (cooldown 0.25 s), and the same with
  `RelicEquip` for the best Damage Relic. Every slot then deals the best Sidekick's Damage times the best Relic's
  multi. Gain: up to about three times the team damage, so the 5 % share for chests, Money and Gems is reached with
  one good item, and bosses fall faster. The team is validated only at `BossEventSetTeam` and at the lock.
- Confidence: confirmed by trace (timing feasibility not run).
- Test: `boss_gear_locked_in_event`, in `src/server/ServerTest/BossEventTests.luau` (inside `Tests.make`). Arrange: an
  event past preparation with a member whose team is `{c1, c2}`, `c1` wearing strong entry `e1`, `c2` wearing weak `e2`.
  Record `d = BossEventService.RecordHit(p, 2)`. Act: `SidekickService.Equip(p, c2, e1)`. Assert: the call returns
  `false` and a new `BossEventService.RecordHit(p, 2) == d`. Same pair of assertions for `RelicService.Equip`.
- Fix in one line: refuse Sidekick and Relic equips while the player's `BossEvent` attribute is true (or snapshot gear at the lock).

### S-04 (medium) A forged "purchase not finished" signal cancels another player's pending gift
- File: `src/server/GiftService.luau:259-263` (signal), `161-173` (`Cancel`), `191-197` (receipt with no pending returns nil).
- Exploit: `MarketplaceService:SignalPromptProductPurchaseFinished(<victim UserId>, <gift product id>, false)` while
  the victim has the Roblox purchase prompt open. `Cancel` removes the victim's pending route. The victim then pays;
  `ProcessReceipt` finds no pending gift and answers NotProcessedYet on every retry, so the Robux are held and the gift
  never arrives. Each forged signal is also one DataStore write on `GiftRoutes_v1`.
- Confidence: handler confirmed by trace; the forged signal is plausible (engine behaviour).
- Test: `gift_forged_cancel_keeps_route`, in `src/server/ServerTest/GiftTests.luau`, scenario `gifting`. Needs the
  handler exposed as `GiftService.PromptFinished(userId, productId, purchased)` (api flag fails today). Arrange:
  `service.Prepare(sender, product.Id, recipient.UserId) == true`. Act:
  `service.PromptFinished(sender.UserId, product.GiftProductId, false)`. Assert:
  `service.ProcessReceipt({ PlayerId = sender.UserId, ProductId = product.GiftProductId, PurchaseId = "p1" }) == Enum.ProductPurchaseDecision.PurchaseGranted`.
  Today the receipt answers NotProcessedYet.
- Fix in one line: do not delete the route on the client-relayed signal; let an unpaid pending gift be replaced by the next Prepare or expire.

### S-05 (low) Dodge bar and rhythm circles accept a client time stamp
- File: `src/server/BossEventService.luau:890-932` (`Dodge`), `938-985` (`Osu`); constants at `48-49`.
- Exploit: the spot is `BossDodge.Spot(userId, StartAt, index, stage)`, all known to the client. A script calls
  `Remotes.BossDodge:InvokeServer(index, <any time inside the window>)` up to 0.5 s after the window closed and it
  counts; `BossOsu` never checks where the click landed. Gain: every move dodged, so no stamina cost or status stacks.
- Confidence: confirmed by trace. The spec ("Dodge bar") accepts this trust on purpose; listed so the owner sees it.
- Test: `boss_dodge_late_stamp_refused`, in `src/server/ServerTest/BossEventTests.luau`. With `SetClock` at
  `to + 0.2` (after the spot's window, before the moment), call `BossEventService.Dodge(p, index, to - 0.01)`. Assert
  `ok == false` and `reason == "Missed"`. Today it returns true.
- Fix in one line: judge the press by the server's arrival time, with a latency allowance.

### S-06 (low) PrepareGift writes to the DataStore every 2 s even when it changes nothing
- File: `src/server/GiftService.luau:134-149`.
- Exploit: with a pending gift already stored, loop `Remotes.PrepareGift:InvokeServer("potion_luck_pack", <any loaded player's id>)`.
  The transform returns the unchanged record, which is still a write: 30 writes a minute per client against the
  server's shared budget, which player saves also use.
- Confidence: confirmed by trace; the effect on save throttling is plausible.
- Test: `gift_pending_prepare_no_write`, in `GiftTests.luau`, scenario `gifting`. The fake store counts transforms that
  return a non-nil value. After one accepted `Prepare`, advance past COOLDOWN and call `Prepare` again. Assert the write
  count did not rise and the call returns `false, "Finish your pending gift first"`.
- Fix in one line: return nil from the transform when a live pending gift blocks the new one.

### S-07 (low) SellSparesMany iterates a dictionary of any size
- File: `src/server/GachaService.luau:524-547`. The bound is `#ids`, which is 0 for a table with string keys.
- Exploit: `Remotes.SellSparesMany:InvokeServer(<dictionary of 200,000 strings>)` every 0.15 s. The loop walks every
  entry (catalogue lookup and a `seen` insert each). Gain: server CPU only.
- Confidence: confirmed by trace.
- Test: `bag_sell_many_refuses_dictionary`, in `src/server/ServerTest/MonetizationTests.luau`, scenario `bag`. Call
  `GachaService.SellSparesMany(p, { a = ownedIdWithSpares })`. Assert `ok == false`, `reason == "Invalid list"`, Money
  and Copies unchanged. Today it sells.
- Fix in one line: count the entries while iterating and refuse non-number keys or more than the catalogue size.

### S-08 (low) A duel request locks the target without consent
- File: `src/server/DuelService.luau:132-154`, `319-324`.
- Exploit: trigger the Duel prompt on a victim and never pick. The victim is "Busy" for 15 s (PICK_TIMEOUT) and is not
  told; the requester's cooldown is 10 s, so repeating keeps the victim unable to duel anyone. Picking instead sends an
  invite popup every 10 s. No block list.
- Confidence: confirmed by trace.
- Test: `duel_target_free_while_picking`, in `src/server/ServerTest/DuelTests.luau`, scenario `duel`. `Request(a, b)`
  then, before any pick, `Request(c, b)`. Assert the second returns `true` (or that `StateOf(b) == "None"`). Today it
  returns `false, "Busy"`.
- Fix in one line: mark only the requester busy until the track is picked.

### S-09 (low) DuelWins can be traded
- File: `src/server/DuelService.luau:113-129`, `245-251`.
- Exploit: two accounts duel; the loser fires `Remotes.SetAutoRace:FireServer(false)` during the countdown. The other
  gets `DuelWins + 1` in a few seconds, about 5 wins a minute. No stake and no board today (design doc 4.16), so the
  gain is the shown count only.
- Confidence: confirmed by trace.
- Test: `duel_countdown_forfeit_no_win`, in `DuelTests.luau`. Accept a duel, forfeit during "Countdown". Assert both
  players' `DuelWins` are unchanged. Today the opponent gains 1. Owner decision: this changes a rule in DUEL_SPEC.
- Fix in one line: a forfeit before the release ends the duel with no win.

### S-10 (low) A member who leaves before 3:00 takes their HP share away but their damage stays
- File: `src/server/BossEventService.luau:989-999`.
- Exploit: a second account joins, deals damage for about two minutes, then calls `Remotes.BossEventLeave:InvokeServer()`
  at 2:59. `Hp` drops by `HpPerPlayer` (7,500) on top of the damage already dealt, down to 1. The main account faces a
  boss weakened for free and still needs only 5 % of the reduced max HP.
- Confidence: confirmed by trace.
- Test: `boss_leave_gives_back_own_damage`, in `BossEventTests.luau`. Two members, B deals 3,000, B leaves at
  JoinSeconds - 1. Assert `State().Hp == 7500 - damageOf(A)`. Today it is `7500 - damageOf(A) - 3000`.
- Fix in one line: on such a leave set `Hp` to the remaining members' HP minus the remaining members' own damage.

### S-11 (low) BossBuy and GemPackBuy call PolicyService on every press
- File: `src/server/ShopService.luau:276-286`, `297-334`, cooldown at `21`.
- Exploit: loop `Remotes.GemPackBuy:InvokeServer("x")` 4 times a second: one `GetPolicyInfoForPlayerAsync` each, before
  the pack id is even looked up.
- Confidence: call path confirmed by trace; cost depends on Roblox's own caching (plausible).
- Test: `shop_policy_read_once_per_player`, in `src/server/ServerTest/BossPaidTests.luau`. `ShopService.SetPolicy` with
  a counting stub; call `ShopService.PromptGems(p, "nope")` five times. Assert the stub ran at most once.
- Fix in one line: validate the pack first and reuse the `PaidRandomRestricted` attribute PassService already keeps.

### S-12 (low) Harness.server.luau has no Studio guard of its own
- File: `src/server/ServerTest/Harness.server.luau:163-171` (no `IsStudio` anywhere in the file).
- Risk: it depends on `Main.server.luau:3-13` destroying the folder first. Script start order is not fixed; if the
  harness starts first it loads every test module in a live server before it is destroyed. Its trigger attribute is
  server-side, so a client cannot start a run.
- Confidence: plausible.
- Test: `harness_scripts_guard_studio`, an offline source check in the style of `boss_hits_no_server_listener`
  (`BossEventTests.luau:1578`): for every `*.server.luau` under `ServerTest`, assert the source contains
  `IsStudio()` before its first `require`. Harness.server.luau fails today.
- Fix in one line: `if not RunService:IsStudio() then return end` at the top.

### S-13 (low) BossDodge with a huge whole index raises an error
- File: `src/server/BossEventService.luau:907` calling `src/shared/BossDodge.luau:106-112`.
- Exploit: `Remotes.BossDodge:InvokeServer(2^60, os.time())` as an event member: `list[...]` is nil and the invoke
  errors. Nothing else changes; noise in the server log only.
- Confidence: plausible (float rounding decides whether the row is nil).
- Test: `boss_dodge_huge_index_refused`, in `BossEventTests.luau`: `pcall(BossEventService.Dodge, p, 2^60, 0)` returns
  `true, false, "Invalid press"`.
- Fix in one line: refuse an index above the last moment of the event.

### S-14 (low) A late gift receipt can route to a newer pending gift of the same product
- File: `src/server/GiftService.luau:138-146`, `190-203`.
- Case: a pending gift older than 10 minutes with no purchase id is replaced by a new Prepare for another recipient.
  If the first purchase's receipt arrives afterwards, it matches on ProductId alone and goes to the second recipient.
- Confidence: plausible (needs a purchase that takes over 10 minutes).
- Test: `gift_late_receipt_not_rerouted`, in `GiftTests.luau`: Prepare to R1, advance the clock 601 s, Prepare to R2,
  process a receipt, assert the mailbox entry's `RecipientId` is R2 only when the receipt belongs to the second prompt
  (needs the token carried in the prompt, so today's API cannot tell them apart: the flag fails).
- Fix in one line: keep a replaced pending gift in a short list instead of overwriting it.

### S-15 (low) SetAutoRace toggling builds and destroys a runner every 0.75 s
- File: `src/server/RunnerService.luau:555-565`, `271-317`.
- Exploit: `Remotes.SetAutoRace:FireServer(true/false)` in a loop: each On builds a rig with effects and replicates it,
  each Off starts a 2 s per-frame hold loop. Several clients doing this cost server and replication time.
- Confidence: cost path confirmed by trace; impact plausible.
- Test: `auto_toggle_burst_limited`, in `Scenarios.luau`, scenario `auto_toggle`: 10 accepted toggles sent 0.8 s apart
  must produce at most 4 runner builds (count `RunnerRig` tags added). Today 5.
- Fix in one line: a longer cooldown after repeated toggles.

## 3. Checked and found sound
- Money, Gems, rolls, luck, stamina, race results, boss damage and rewards are computed on the server; no remote
  carries an amount. `BossHits` has no server listener (an existing test asserts this).
- `ProcessReceipt`: one owner (ShopService), gift receipts routed first, grant and purchase id saved in one write,
  retry answered from the saved id list, unknown products never acknowledged.
- Session lock on load and save; no write before load; a newer-version save is read-only.
- Admin commands: every one behind `IsAdmin`; the Studio bypass cannot be reached in a live server.
- World 2: the gate rule is checked on the server at the gate and again on arrival, so a client-side teleport is sent back.
- No `InvokeClient` anywhere on the server.
