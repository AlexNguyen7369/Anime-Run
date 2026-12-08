# Gifts

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: no code file cites this spec yet. DD 7 (DD:1088-1089) asks for it: "A gift spec (`docs/GIFT_SPEC.md`:
pending gifts, the `Open` list and `Released` flag, the 600 s pending timeout, receipts and `RECEIPT_DAYS`) is
written the same way." Code: `src/server/GiftService.luau`, `src/server/GiftMailbox.luau`,
`src/server/PlayerData.luau` (mailbox), `src/client/GiftPicker.luau`, `src/client/ShopUi.client.luau` (Gift buttons),
`src/shared/MonetizationConfig.luau` (gift product ids). Tests: `src/server/ServerTest/GiftTests.luau`.

Related: `docs/MONETIZATION_SPEC.md` "Restricted players" (ECON-06), `docs/SAVE_SPEC.md` 2d (saved gift fields),
`docs/SHOP_PURCHASES_SPEC.md` (ordinary receipts).

"DD" below is `docs/GAME_DESIGN_REQUIREMENTS.md`. Code refs are repo-relative `path:line`.

## 1. What can be gifted

A player buys a potion product with Robux for another player in the same server. The recipient gets the potions.

- Giftable: the four potion packs and the potion bundle. Each has its own gift product id, apart from its Buy id, so a
  delayed ordinary receipt never uses up a gift (`src/shared/MonetizationConfig.luau:160-173`).
- `GiftService.Product` accepts only `Potions` and `Bundle` products whose grants are known potion ids, 1 to 1000 each
  (`src/server/GiftService.luau:54-75`).
- Not giftable: gamepasses ("Account-bound • no gifting", `src/client/ShopUi.client.luau:349`, no Gift pill `:594-603`),
  Server Luck ("Server-wide • no gifting" `:464`, no Gift pill `:594-603`; refused by the server, `GiftTests.luau:51`), gem packs and the boss spawn (no gift id).
- A gift lands even when the recipient's bag is full. DD 4.41 (DD:581): "Only rolling is blocked: passes, daily
  rewards, codes and gifts still land."
- Paid-luck gifts and restricted players: `docs/MONETIZATION_SPEC.md` "Restricted players" (ECON-06, owner
  2026-11-30, approved as recommended): "for a paid-luck product (`MonetizationConfig.PaidLuck`) a restricted buyer's
  Gift button shows the same message and never prompts, the server refuses `GiftService.Prepare` with "Not available
  on your account", and a paid-luck gift to a restricted recipient is refused the same way." `PaidLuck` lists
  `potion_luck_pack` and `potion_bundle` among the giftable products (`src/shared/MonetizationConfig.luau:60`).
  Code: section 2 (server) and section 5 (Gift button).

## 2. Preparing a gift (the pending gift)

The client calls the `PrepareGift` remote with the product id and the recipient's UserId. The server checks it, saves a
pending gift, then opens the Roblox prompt (`src/server/GiftService.luau:339-356`). No client price or grant is used.

`GiftService.Prepare` (`src/server/GiftService.luau:119-216`) refuses, in this order:

| Reply | When | Code |
|---|---|---|
| "Gift unavailable" | unknown or not giftable product | `:128-130` |
| "Data not loaded" | buyer not loaded, failed, or travelling | `:45-50`, `:131-133` |
| "Choose another player" | bad UserId or the buyer themself | `:134-136` |
| "Recipient must be in this server with loaded data" | recipient not here, not loaded, or travelling | `:137-140` |
| "Not available on your account" | a paid-luck product (`MonetizationConfig.PaidLuck`) and the buyer or the recipient has `PaidRandomRestricted` = true (ECON-06) | `:15`, `:141-151` |
| "Please wait" | a request in flight, or less than `COOLDOWN` since the last | `:153-155` |
| "Finish your pending gift first" | an unresolved gift blocks it (below) | `:206-208`, `:212-214` |
| "Could not save gift; try again" | the route write failed | `:209-211` |

On success the reply is the gift product id, and the remote prompts it; a prompt that fails cancels the pending gift
and replies "Purchase prompt unavailable" (`:348-354`). Otherwise the client is told "Complete the Roblox purchase to
send your gift" (`:355`).

The pending gift is `{ Token, ProductId, Product, RecipientId, SenderId, Grants, At }` (`:158-166`). It is saved in the
DataStore `GiftRoutes_v1` under `Buyer_<UserId>` as `Pending` (`:39-44`, `:115-117`, `:201`).

| Number | Value | Status | Code |
|---|---|---|---|
| `COOLDOWN` | 2 s between Prepare calls of one buyer | **proposed** | `src/server/GiftService.luau:12` |
| `PENDING_TIMEOUT` | 600 s: an unpaid pending gift older than this stops blocking | named in DD 7 (DD:1089) "the 600 s pending timeout" | `:13` |
| `RECEIPT_DAYS` | 90 days | fixed, DD 4.13 (DD:202) "expires after `RECEIPT_DAYS` (90)" | `:14` |
| Grant count per potion | 1 to 1000 | **proposed** | `:62`, `src/server/GiftMailbox.luau:13` |

### One unresolved gift per product (D-05, S-14)

DD 4.13 (DD:202, owner 2026-11-29, D-05): "A receipt always reaches the recipient chosen when that purchase was
prepared: a buyer has at most one unresolved gift per product; a new gift of the same product to a different recipient
is refused with "Finish your pending gift first" until the earlier one resolves or expires after `RECEIPT_DAYS` (90)."
S-14 (owner 2026-11-30, approved as recommended) keeps this design; it landed with the `Open` list.

How the code applies it (`src/server/GiftService.luau:167-203`):

1. A pending gift that is paid (`PurchaseId` set), or unpaid and younger than `PENDING_TIMEOUT` and not `Released`,
   blocks every new gift (`:173-184`).
2. Otherwise the old pending gift is stale. A stale gift, or any `Open` entry, that is unpaid, of the same product and
   for a different recipient blocks the new gift (`:185-197`). A `Released` pending gift never blocks.
3. A stale pending gift that is not `Released` moves to the `Open` list, because it may still be paid; the new gift
   becomes `Pending` (`:198-201`).

### The `Open` list

- `Open` holds timed-out pending gifts replaced by a newer one. A late receipt for one of them still routes to its own
  recipient (`src/server/GiftService.luau:92-93`, `:198-200`).
- An `Open` entry is dropped `RECEIPT_DAYS` after its `At`, or once its receipt is delivered (`:94-101`, `:319-323`).

### The `Released` flag

- `PromptProductPurchaseFinished` with "not purchased" marks the buyer's unpaid pending gift `Released = true`
  (`src/server/GiftService.luau:233-262`, `:357`). It never removes a route, because a client can relay that signal.
  It acts only for a buyer in this server and a giftable product, and writes nothing when there is no such pending
  gift.
- A `Released` pending gift stops blocking at once and is replaced by the next Prepare without joining `Open`
  (`:178`, `:187`, `:198`). Until then a receipt that still arrives for it routes as before.
- `GiftService.Cancel` removes an unpaid pending gift outright. Only the server calls it, when the prompt itself
  fails (`:218-231`, `:352`).

## 3. Receipts and routing

`ShopService.ProcessReceipt` hands every receipt to `GiftService.ProcessReceipt` first; a non-gift product returns nil
and is handled as an ordinary receipt (`src/server/ShopService.luau:248-252`; `src/server/GiftService.luau:264-267`).

For a gift product (`src/server/GiftService.luau:264-337`):

1. Route. In `GiftRoutes_v1`, a `PurchaseId` already in `Receipts` keeps its route. A new one binds to the first
   unresolved gift of its product: `Pending` first, then `Open` in order. The route is the gift plus `PurchaseId` and
   `At`, stored in `Receipts[PurchaseId]` (`:272-298`). No match: `NotProcessedYet`, so Roblox retries (`:299-302`).
2. Deposit. `PlayerData.EnqueueGift` writes the gift into the recipient's save mailbox (section 4). A failure answers
   `NotProcessedYet` (`:303-311`).
3. Clear. The gift with that `Token` leaves `Pending` and `Open`. A failure answers `NotProcessedYet`; the retry is safe
   because the mailbox is keyed by `PurchaseId` (`:312-329`).
4. If the recipient is loaded in this server, a save claims the gift now (`:330-335`). Then `PurchaseGranted`.

Route receipts are pruned `RECEIPT_DAYS` after their `At`; one with no `At` (an older record) gets the current time
(`src/server/GiftService.luau:76-91`). The buyer is never given anything; ordinary `Receipts` in the buyer's save are not
used for gifts (`docs/SAVE_SPEC.md` 2a).

## 4. Mailbox and claim

- `PlayerData.EnqueueGift(userId, purchaseId, gift)` adds `GiftMailbox[purchaseId] = gift + At` to the recipient's
  `PlayerStats_v2` record with one `UpdateAsync`. It touches no other field and not the session lock, so it works for
  an offline recipient. A `purchaseId` already there is not written again (`src/server/PlayerData.luau:410-441`).
- Claim: every save runs `GiftMailbox.Merge`. Each mailbox entry not yet in the session's known `GiftReceipts` adds its
  potions to `Boosts` and is marked in `GiftReceipts` in the same write. No grant happens inside the transform
  (`src/server/GiftMailbox.luau:20-47`, `src/server/PlayerData.luau:616`, `:640`). An entry that would lift a potion past
  1,000,000 (**proposed**) waits (`src/server/GiftMailbox.luau:28-34`).
- The known receipts come from the load and from each successful save (`src/server/PlayerData.luau:296`, `:670`), so a
  failed claim save is applied once by a later save.
- A load that finds a mailbox saves at once to claim it (`src/server/PlayerData.luau:402-406`).
- Tombstones: a claimed entry and its receipt are pruned together `GIFT_TOMBSTONE_DAYS` = 90 days (**proposed**) after
  its `At` (`src/server/PlayerData.luau:49`, `:443-462`).
- `/newplayer` keeps `GiftMailbox` and `GiftReceipts` (DD 4.13, DD:202 "Only pending gifts and their receipts stay, so a
  paid gift is not lost or paid twice"; `src/server/PlayerData.luau:732-769`).

## 5. UI

- A Gift button sits beside Buy on each potion pack and the bundle. It is gold when the product has both a ProductId
  and a GiftProductId, and greyed with a reason caption ("Gift unavailable • coming soon") otherwise
  (`src/client/ShopUi.client.luau:543-602`).
- A paid-luck product's Gift (ECON-06) is also greyed, never prompts and shows the Buy's "Not available" caption while
  the buyer's `PaidRandomRestricted` is not false; it redraws when the attribute changes
  (`src/client/ShopUi.client.luau:245-246`, `:553-591`).

- The gift picker (`src/client/GiftPicker.luau`) covers the Shop panel: title "Send a gift", the product and its
  Roblox price, the other players in the server sorted by name, a status line and "Confirm gift"
  (`:31-56`, `:80-126`, `:184-201`).
- Status texts: "Choose a player", "No other players in this server", "Send to @<name>?", "Recipient left; choose
  another player", "Gift request failed; try again", or the server's reply (`:50`, `:117`, `:123`, `:154`, `:168`).
- Back rolls the scroll up and closes it (DD 4.46; `:133-138`).

## 6. Test harness

DD 4.24 (DD:354) "Harness saves": "gift routes go to memory". `GiftService.IsolateForTests` sends the session's routes
to an in-memory store, never to `GiftRoutes_v1` (`src/server/GiftService.luau:19-29`). Test seams: `SetStore`,
`SetPlayers`, `SetMailbox` (`:20-35`).

## Open

- Fixed (commit c4bc1f5c): ECON-06 (owner 2026-11-30). `GiftService.Prepare` refuses a paid-luck gift from or to a
  player whose `PaidRandomRestricted` is true with "Not available on your account" (`src/server/GiftService.luau:141-151`),
  and the paid-luck Gift button is greyed with "Not available" and never prompts while the buyer is restricted
  (`src/client/ShopUi.client.luau:547-591`); test `gift_refused_for_restricted_paid_luck`
  (`src/server/ServerTest/GiftTests.luau:200`). Still open, question only: the server refuses only on `true`, so while
  the attribute is not yet set (policy not read yet) the server would accept the gift; the button treats that state as
  restricted (`src/client/ShopUi.client.luau:567-569`). MONETIZATION_SPEC says a failed read counts as restricted; it does not name
  the not-yet-read state.
- Question (no ruling), DD 4.13 (DD:202) "A receipt always reaches the recipient chosen when that purchase was
  prepared". A `Released` pending gift is replaced by the next Prepare without joining `Open` and without the
  same-recipient check (`src/server/GiftService.luau:187`, `:198`). If a receipt still arrives for it after a new gift
  of the same product to another player was prepared, it binds to the new gift's recipient (`:279-295`). This needs a
  paid purchase reported as "not purchased" (or a relayed signal, `:233-235`). Should a `Released` gift join `Open`
  like a timed-out one?
