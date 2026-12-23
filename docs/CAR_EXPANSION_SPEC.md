# Car expansion: character icons and model detail

Written from the code on 2026-11-30 for owner review (CORE-05; DD 7 "Missing specs"). The design doc
(`docs/GAME_DESIGN_REQUIREMENTS.md`) is the top rule; this spec never contradicts it.
Open refreshed against the integrated code (0a7ca41f) on 2026-11-30.

Cited by: `src/client/UiTest/UiContracts.luau:653`, `src/client/UiTest/UiSpec.luau:3906`,
`src/client/UiTest/UiScenarios.luau:6300`.

Name mapping: the file keeps its IVS name. In IVS it covered car icons and car model detail; in Anime Run car ->
character, so it covers the art each character shows on its Index and Backpack card (DD 3 header, "rename only: car ->
character"; `src/client/UiTest/UiSpec.luau:3908`).

## Rule

- DD 4.1 (lines 56-58): "IVS cars and car-only features are not part of Anime Run (owner 2026-10-28): the 111 IVS car
  entries, car models (the car body included), gamepass cars, the Ember Wyvern dragon and the Singularity orb are
  removed. Characters run as a placeholder anime runner rig on the race rail (4.10)." Car icons and car art keys are on
  the scrap list (`docs/WORLD_REDESIGN_SPEC.md` section 1).
- DD 4.22 (lines 297-303): Index tiles and Backpack Characters tiles share one card, with "the character's upper body
  filling the card". "Index: undiscovered cards stay a black silhouette with "?", rarity and public odds; discovered
  cards add name, cruise, category and Equip. Catalog order is unchanged."
- DD 4.46 (line 822): "Index: Characters tab; locked entries as silhouettes".
- `docs/CHARACTER_GACHA_SPEC.md` "Digital art portrait" (owner 2026-11-04): "The portrait is how a character or enemy
  appears everywhere it is previewed in the UI: the roll animation, the Index and its Enemies page, the Backpack, the
  starter choice and the enemy showdown banner ... The 3D model stays in the world (runners, plaza, enemies racing) and
  where a preview must show a live effect (Market aura and trail detail)."

## Car icons and model detail

What a card's art (`Art`) is today:

| Case | Art | Code |
|---|---|---|
| The character has a registered portrait (its own, the one of the model it wears, or for an enemy the wearer's) | `ImageLabel` of `portrait.png` | `src/client/RollToast/Ui/RacerComponents.luau:194-204`, `:229-233` |
| No portrait yet | `ViewportFrame` holding the character's runner rig (`RunnerFactory.build(id)`), framed on the upper body | `src/client/RollToast/Ui/RacerComponents.luau:145-189`, `:234` |

- The rig in the ViewportFrame is a Model with Head, Torso, 2 arms and 2 legs, attribute `CharacterId` = id, and nothing
  car-shaped (`src/client/UiTest/UiContracts.luau:682-684`; `docs/WORLD_REDESIGN_SPEC.md` section 2). Its name label is
  removed; the card shows the name (`src/client/RollToast/Ui/RacerComponents.luau:153-156`).
- Portrait size on a card: the top 3/4, `fromScale(1, 0.75)` (`CARD_PORTRAIT_HEIGHT`, **placeholder**,
  `src/client/RollToast/Ui/RacerComponents.luau:39`). On an Index tile `IndexAnimeStyle` sets the portrait 0.86 of
  the card wide, from just below the art field's top (about 2/55 of its height) to its rarity strip (DD 4.46 Index frame; `src/client/IndexAnimeStyle.luau:738-740`;
  since 2026-12-21 the art field is a fixed height in the taller card, `IndexAnimeStyle.Card`, docs/BUGS.md
  index-card-text-under-13). Sizes are **proposed** (DD
  4.22: "Sizes, colours and cell counts are **proposed** placeholders").
- Used by: the Index gallery (`Components.BakeIndex`, `src/client/RollToast/Ui/RacerComponents.luau:335`), Backpack
  cards (`src/client/RosterCard.luau:118`), the item menu picker (`src/client/ItemMenu.luau:452`). The Team page, the
  starter choice and the roll toast read `Components.PortraitImage` directly.

## Car icons (silhouette)

- Index, undiscovered (owner 2026-10-20 per `src/client/UiTest/UiScenarios.luau:6300`): the art is the character's own
  art made black (`ImageColor3` = black), a ViewportFrame of its rig or, with a portrait, that ImageLabel. A "?" lock
  marker shows, the name reads "???", Equip and the category are hidden, rarity and odds show
  (`src/client/RollToast/Ui/RacerComponents.luau:335-348`, `src/client/RollToast/RacerUiController.luau:1152-1172`).
- Index, discovered: the art is drawn in full colour (`ImageColor3` = white); name, cruise, category and Equip show
  (`src/client/RollToast/RacerUiController.luau:1155-1172`).
- Backpack cards list owned characters only, so they never show a silhouette.
- Checks: `ui_character_icons` (`index_tiles_runner_art`, `index_silhouette_state`,
  `src/client/UiTest/UiContracts.luau:1048-1089`), `ui_backpack_characters` and the `index_states` checks in
  `ui_index` (`src/client/UiTest/UiScenarios.luau:6211`). A tile's rig must arrive within `ModelWait` 5 s
  (`src/client/UiTest/UiSpec.luau:3956`, **proposed**).

## Open

- An undiscovered Index card also shows "???" in its name line (`src/client/RollToast/Ui/RacerComponents.luau:346`,
  `src/client/RollToast/RacerUiController.luau:1155`; required by `src/client/UiTest/UiScenarios.luau:6296-6298`).
  DD 4.22 (line 302) lists "a black silhouette with "?", rarity and public odds" and adds the name only when
  discovered. The "???" reveals nothing, but the DD does not list it. Owner to confirm. No ruling id.
