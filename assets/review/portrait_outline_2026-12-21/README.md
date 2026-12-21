# Portrait outline fix: before and after (2026-12-21)

For owner review. docs/BUGS.md portrait-outline-blobs; tools/blender/portrait/render_portrait.py `enclosed()`.
Nothing under assets/characters_avatar or assets/portraits was replaced and nothing was uploaded; re-rendering
and re-uploading the changed portraits is a separate owner-approved step.

`portrait_outline_before_after.png`: the 8 most changed portraits, one row each, top to bottom: sea_thunder,
solo_ant, leaf_hero, solo_flame, punch_monster, solo_monarch, punch_serpent, kaiju_nine. Left is the old render,
right the new one, both at 256 px; light green is transparent.

Would change (77; the count covers portrait.png and head.png together, since head renders use the same pocket test): dan_hex, dan_idol, dan_medium, dan_psychic, dan_turbo, db_green, db_hero, db_perfect, db_prince, db_scholar, db_tyrant, ds_boar, ds_flame, ds_hero, ds_sister, ds_thunder, ds_upper, fr_axe, fr_cut, fr_hero, fr_scales, fr_staff, jk_king, jk_nails, jk_patch, jk_shadows, jk_strongest, jk_vessel, kaiju_blade, kaiju_captain, kaiju_hero, kaiju_ice, kaiju_nine, leaf_avenger, leaf_copycat, leaf_crow, leaf_hero, leaf_medic, leaf_rings, mha_blast, mha_decay, mha_float, mha_hero, mha_icefire, mha_symbol, punch_cyborg, punch_fist, punch_monster, punch_psychic, punch_rider, punch_serpent, punch_speed, punch_void, saw_blood, saw_bomb, saw_control, saw_fox, saw_hero, saw_nervous, sea_captain, sea_cook, sea_flame, sea_navigator, sea_shark, sea_swords, sea_thunder, solo_ant, solo_beast, solo_flame, solo_mage, solo_monarch, solo_vice, soul_fang, soul_healer, soul_hollow, soul_lord, soul_substitute.

Unchanged (10): dan_granny, fr_gold, fr_great, fr_mage, jk_volcano, kaiju_axe, saw_katana, solo_blade, solo_goliath, soul_ice. Not rendered (no model data): ds_water, jk_night, sea_gold.
