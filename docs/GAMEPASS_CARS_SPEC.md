# Gamepass Characters (IVS "gamepass cars", retired)

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/client/UiTest/UiContracts.luau:651`, `src/client/UiTest/UiSpec.luau:853`.

Name: the file keeps its IVS name. IVS sold some cars only through gamepasses; in Anime Run a car is a character
(DD 3: "rename only: car -> character"), so this spec is about characters sold through a gamepass. Passes as a whole:
`docs/MONETIZATION_SPEC.md` and `docs/GAMEPASS_SHOP_SPEC.md`.

## 1. Status: retired

- DD 4.1 (lines 56-58, owner 2026-10-28): "IVS cars and car-only features are not part of Anime Run (owner
  2026-10-28): the 111 IVS car entries, car models (the car body included), gamepass cars, the Ember Wyvern dragon and
  the Singularity orb are removed."
- There are no gamepass characters. `CharacterCatalog.Passes()` always returns an empty list
  (`src/shared/CharacterCatalog.luau:157-161`: "Kept for the old character API: there are no gamepass characters, so
  always empty."). Test `no_pass_characters` pins it (`src/server/ServerTest/CatalogTests.luau:237-238`).
- The Shop has no Featured section of character cards (`src/client/UiTest/UiSpec.luau:843-845`;
  `src/client/UiTest/UiShopMarket.luau:509`: "retired: the Featured gamepass-car cards").

## 2. The one pass that grants a character: Saitamo

Saitamo is not a gamepass character in the IVS sense. It is an exclusive runner granted by the `exclusive_runner`
pass and then owned like any other character:

- DD 4.39 (line 563): "Saitamo (999 Robux): an exclusive runner, only from this pass, never rolled, based on a real
  character under section 5. ... Base cruise 350, Balanced, Mythic look (**proposed**), stamina 6 s (**proposed**
  ...), no Series, not in the Index (**proposed**)."
- Catalog entry `punch_hero`, `Rollable = false` (`src/shared/CharacterCatalog.luau:69-86`).
- When `Pass_exclusive_runner` is set, `GachaService.GrantExclusive` adds a normal `GachaData` entry if the player has
  none (`src/server/GachaService.luau:39`, `:123-125`, `:301-308`). From then on it is an ordinary owned character: it
  shows in the Bag's Characters tab through `GachaData`, joins teams and is equipped like any other. A refunded pass
  keeps the runner in the save (MONETIZATION_SPEC "Saitamo").
- It is never listed through `Pass_<characterId>`: the attribute is `Pass_exclusive_runner` (a pass id), not
  `Pass_punch_hero`.
- The spawn pedestal is hidden for now (DD change log line 1126, owner 2026-11-29: "remove saitama gamepass pedastal,
  can keep in game files for later addition"); the pass, model and code stay.

## 3. "The Backpack Cars tab lists owned gamepass cars"

The IVS rule cited by `src/client/UiTest/UiContracts.luau:651`. Today:

- The Bag's character tab is "Characters" (`src/client/BackpackUi.client.luau:2`). It lists the characters in
  `GachaData`, every world's (DD 4.47).
- The UI contract still adds any character from `Catalog.Passes()` whose `Pass_<characterId>` attribute is true
  (`src/client/UiTest/UiContracts.luau:649-665`). The list is empty, so this adds nothing.

## 4. What the code still has (dormant)

| Part | Where | Note |
|---|---|---|
| `CharacterCatalog.Passes()` | `src/shared/CharacterCatalog.luau:157-161` | always empty |
| Contract loop over `Catalog.Passes()` | `src/client/UiTest/UiContracts.luau:661-665` | adds nothing |
| `UiSpec.Shop.OwnedCharacter` ("Equip" / "Equipped") | `src/client/UiTest/UiSpec.luau:853-855` | IVS Featured button text; no card uses it |
| `ownedNow` branch of `priceProblems` | `src/client/UiTest/UiShopMarket.luau:377-388` | every caller passes `false` |

## Open

- None found. (The dormant test-side leftovers in section 4 do not conflict with DD 4.1, since nothing reaches them.
  Removing them is a clean-up for the owner to approve.)
