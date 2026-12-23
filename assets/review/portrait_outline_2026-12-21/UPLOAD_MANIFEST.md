# Upload manifest: portrait outline re-render (2026-12-21)

Not uploaded. For the lead. Owner approval: docs/OWNER_QUESTIONS.md "Portrait outlines after the blob fix" (ANSWERED 2026-12-21).

106 files for 76 ids: 73 portrait.png, 33 head.png. Every file below differs from its ledger hash in
tools/blender/portrait_assets.json, so upload_portraits.py uploads exactly these and nothing else of these ids.

## Steps
1. Check first, no network: `python3 tools/blender/portrait/upload_portraits.py --dry-run dan_hex dan_idol dan_medium dan_psychic dan_turbo db_green db_hero db_perfect db_prince db_scholar db_tyrant ds_boar ds_flame ds_hero ds_sister ds_thunder ds_upper fr_axe fr_cut fr_hero fr_scales fr_staff jk_king jk_nails jk_patch jk_shadows jk_strongest jk_vessel kaiju_blade kaiju_captain kaiju_hero kaiju_ice kaiju_nine leaf_avenger leaf_copycat leaf_crow leaf_hero leaf_medic leaf_rings mha_blast mha_decay mha_float mha_hero mha_icefire mha_symbol punch_cyborg punch_fist punch_monster punch_psychic punch_rider punch_serpent punch_speed saw_blood saw_bomb saw_control saw_fox saw_hero saw_nervous sea_captain sea_cook sea_flame sea_navigator sea_shark sea_swords sea_thunder solo_ant solo_beast solo_flame solo_mage solo_monarch solo_vice soul_fang soul_healer soul_hollow soul_lord soul_substitute`
   expect `DRY Portrait {'upload': 73, ...}` and `DRY Head {'upload': 33, ...}`.
2. Upload (ROBLOX_OPEN_CLOUD_KEY with legacy-asset:manage, ROBLOX_CREATOR_ID):
   `python3 tools/blender/portrait/upload_portraits.py dan_hex dan_idol dan_medium dan_psychic dan_turbo db_green db_hero db_perfect db_prince db_scholar db_tyrant ds_boar ds_flame ds_hero ds_sister ds_thunder ds_upper fr_axe fr_cut fr_hero fr_scales fr_staff jk_king jk_nails jk_patch jk_shadows jk_strongest jk_vessel kaiju_blade kaiju_captain kaiju_hero kaiju_ice kaiju_nine leaf_avenger leaf_copycat leaf_crow leaf_hero leaf_medic leaf_rings mha_blast mha_decay mha_float mha_hero mha_icefire mha_symbol punch_cyborg punch_fist punch_monster punch_psychic punch_rider punch_serpent punch_speed saw_blood saw_bomb saw_control saw_fox saw_hero saw_nervous sea_captain sea_cook sea_flame sea_navigator sea_shark sea_swords sea_thunder solo_ant solo_beast solo_flame solo_mage solo_monarch solo_vice soul_fang soul_healer soul_hollow soul_lord soul_substitute`
   Step column below: 1 = uploaded in the Portrait pass, 2 = in the Head pass (same command). It writes new Decal and Image
   ids into the ledger and regenerates src/shared/CharacterPortraits.luau and CharacterHeads.luau; commit those three.
   Name the ids: a run with no ids would also upload boss_golem, boss_king and boss_mage portrait and head, which are not
   in this ledger (they ship through their own upload scripts).
3. Studio: the Index, Roll and Team minibar show the new art for a few ids (e.g. sea_thunder, solo_ant, punch_serpent).

Current asset id = the ledger's Image (HeadImage for head.png), the id the game shows today; Decal = its wrapping Decal.

| id | file | current asset id | current Decal | old sha256 | new sha256 | step |
|---|---|---|---|---|---|---|
| dan_hex | assets/characters_avatar/dan_hex/head.png | 101712047296251 | - | 1478ab8e83e4 | 98983adb1ccf | 2 |
| dan_hex | assets/characters_avatar/dan_hex/portrait.png | 70719572806202 | - | 31c37b4483d0 | a4399f7e7e22 | 1 |
| dan_idol | assets/characters_avatar/dan_idol/portrait.png | 119977799985812 | - | bee359d6798c | b2ef78118454 | 1 |
| dan_medium | assets/characters_avatar/dan_medium/portrait.png | 113275672001028 | - | 07ac77835a58 | 3d1b8978741d | 1 |
| dan_psychic | assets/characters_avatar/dan_psychic/portrait.png | 98276300243111 | - | 38a6f72f2503 | 0e9035b52595 | 1 |
| dan_turbo | assets/characters_avatar/dan_turbo/head.png | 74616716265341 | - | 09c6ab650682 | 2c180be433f3 | 2 |
| dan_turbo | assets/characters_avatar/dan_turbo/portrait.png | 97254132259630 | - | 7b79d841cf76 | ddf158ad4a19 | 1 |
| db_green | assets/characters_avatar/db_green/portrait.png | 118419808613069 | 76008424004248 | 0021e5b6dfba | d8eb77199c27 | 1 |
| db_hero | assets/characters_avatar/db_hero/head.png | 92661277103716 | 71682967614882 | 171d1f95b839 | d112e7461e61 | 2 |
| db_hero | assets/characters_avatar/db_hero/portrait.png | 137781963353576 | 92674791885432 | cfbc2c524165 | cb94ebfa671f | 1 |
| db_perfect | assets/characters_avatar/db_perfect/portrait.png | 88470385999665 | 97452626742443 | 9d1a604fc97e | 2268f0c31647 | 1 |
| db_prince | assets/characters_avatar/db_prince/portrait.png | 125092339100300 | 125716912757928 | 3fa8f159dbee | f358265f10e2 | 1 |
| db_scholar | assets/characters_avatar/db_scholar/portrait.png | 120353843014967 | 112624569640375 | d4fff4c3d76b | 28921dbe4633 | 1 |
| db_tyrant | assets/characters_avatar/db_tyrant/portrait.png | 118091073989124 | 103597567439963 | 484d1893740f | 068d2d9d0338 | 1 |
| ds_boar | assets/characters_avatar/ds_boar/portrait.png | 101838971449829 | 99046661927090 | 9a0d1e77481d | a884b4562711 | 1 |
| ds_flame | assets/characters_avatar/ds_flame/portrait.png | 135164133694402 | 118321982672926 | 290dc00b73bc | ae1740ce1c7c | 1 |
| ds_hero | assets/characters_avatar/ds_hero/portrait.png | 72910030384625 | 83959160755330 | e07da72e6c22 | 0825f663b15e | 1 |
| ds_sister | assets/characters_avatar/ds_sister/head.png | 82720248466166 | 122808888045531 | 3534d65c0690 | 58726cc9989c | 2 |
| ds_sister | assets/characters_avatar/ds_sister/portrait.png | 81751577539298 | 122647579706722 | 1c7ef175b366 | 86ff260b960d | 1 |
| ds_thunder | assets/characters_avatar/ds_thunder/portrait.png | 80613824009496 | 104091913177021 | 35c98cb8f06a | 52005457d025 | 1 |
| ds_upper | assets/characters_avatar/ds_upper/head.png | 93748463687737 | 107070509373613 | 44e56270e451 | 4baea6d7f874 | 2 |
| ds_upper | assets/characters_avatar/ds_upper/portrait.png | 88728976271086 | 130969769177358 | b93e1995c1fc | 41de90520f65 | 1 |
| fr_axe | assets/characters_avatar/fr_axe/head.png | 125149670097765 | - | 562a8c6858a5 | 76f584cbf008 | 2 |
| fr_axe | assets/characters_avatar/fr_axe/portrait.png | 85472316289237 | - | 9f7dc550b967 | 841da6d15b43 | 1 |
| fr_cut | assets/characters_avatar/fr_cut/portrait.png | 114321929506904 | - | b8ee8ffd45ab | 87b5d3bc8b5d | 1 |
| fr_hero | assets/characters_avatar/fr_hero/portrait.png | 85829282528578 | - | e9cc492125cc | 4ffb45245504 | 1 |
| fr_scales | assets/characters_avatar/fr_scales/head.png | 82457293687167 | - | fb278a2a0ec9 | 094a0e4415d4 | 2 |
| fr_staff | assets/characters_avatar/fr_staff/portrait.png | 130552724824672 | - | 398986bc97f2 | d730b5077e0c | 1 |
| jk_king | assets/characters_avatar/jk_king/portrait.png | 129284942844024 | 109494166130349 | f3b3890fd253 | d95e56218702 | 1 |
| jk_nails | assets/characters_avatar/jk_nails/portrait.png | 77317257071400 | 88215063977210 | ed68bf690bd1 | b8d27d86bf75 | 1 |
| jk_patch | assets/characters_avatar/jk_patch/head.png | 139119893183434 | 137754502422184 | 0cca9b14e921 | d51f119185f9 | 2 |
| jk_shadows | assets/characters_avatar/jk_shadows/portrait.png | 84404505532753 | 116090691830134 | 4a9004908c4d | 21401ae110f1 | 1 |
| jk_strongest | assets/characters_avatar/jk_strongest/head.png | 95549278578566 | 125158941240857 | 4586d69a1ade | 2a76965a5858 | 2 |
| jk_strongest | assets/characters_avatar/jk_strongest/portrait.png | 139165956672293 | 124645913805799 | b749553aa79e | 555c804e36f9 | 1 |
| jk_vessel | assets/characters_avatar/jk_vessel/portrait.png | 100812368366017 | 129573210071636 | 36f37f5ae849 | 83bbd7dd2afd | 1 |
| kaiju_blade | assets/characters_avatar/kaiju_blade/portrait.png | 77554048959021 | - | 872f297a191c | 0f0ecd4ed53e | 1 |
| kaiju_captain | assets/characters_avatar/kaiju_captain/head.png | 131442284126411 | - | 0e43178a3b6b | 00d4ba0134c4 | 2 |
| kaiju_captain | assets/characters_avatar/kaiju_captain/portrait.png | 105560118578695 | - | 12f61b651766 | 0e20bdc6ecd1 | 1 |
| kaiju_hero | assets/characters_avatar/kaiju_hero/head.png | 85240446488958 | - | 2cde6521d389 | f16b88ce0269 | 2 |
| kaiju_hero | assets/characters_avatar/kaiju_hero/portrait.png | 94736931627068 | - | e3d3423d9ad6 | a13cc42dffb2 | 1 |
| kaiju_ice | assets/characters_avatar/kaiju_ice/portrait.png | 138540983361753 | - | 615de4605e05 | 04101d070de4 | 1 |
| kaiju_nine | assets/characters_avatar/kaiju_nine/head.png | 92964406960741 | - | 8992cfe2465a | feb4453e48bb | 2 |
| kaiju_nine | assets/characters_avatar/kaiju_nine/portrait.png | 138894074534138 | - | 22b377e2490c | 171aff0f6c5e | 1 |
| leaf_avenger | assets/characters_avatar/leaf_avenger/head.png | 79568991192769 | 139416088521984 | 8deae81363a9 | f403d209c15a | 2 |
| leaf_avenger | assets/characters_avatar/leaf_avenger/portrait.png | 131498472278107 | 87095988223066 | 4efa06649790 | 907baf60a48c | 1 |
| leaf_copycat | assets/characters_avatar/leaf_copycat/portrait.png | 82545573841834 | 117316593524855 | f48f038855a8 | 6b22458d02ba | 1 |
| leaf_crow | assets/characters_avatar/leaf_crow/head.png | 101832017263331 | 87111089887578 | 57457c5483dd | 9d97836260af | 2 |
| leaf_hero | assets/characters_avatar/leaf_hero/head.png | 98387005419781 | 114900920138795 | 21381db29f9f | 08256b5c5773 | 2 |
| leaf_hero | assets/characters_avatar/leaf_hero/portrait.png | 108972507236859 | 117584767273591 | a3af40772d8e | 263b6e668af1 | 1 |
| leaf_medic | assets/characters_avatar/leaf_medic/head.png | 87362314279473 | 137832554079380 | bebab0e3013a | 7f6ba7bc999f | 2 |
| leaf_medic | assets/characters_avatar/leaf_medic/portrait.png | 102944583945803 | 133666131929473 | d9851d3a1768 | 8e3e0c728108 | 1 |
| leaf_rings | assets/characters_avatar/leaf_rings/portrait.png | 80283339120276 | 76644037585334 | 211ae09a0164 | be768967bc88 | 1 |
| mha_blast | assets/characters_avatar/mha_blast/portrait.png | 128420753144544 | 79885160498489 | 9ab305948342 | 39df543a26a7 | 1 |
| mha_decay | assets/characters_avatar/mha_decay/portrait.png | 134541451133520 | 106850511068299 | 14a7fa784ae2 | f8272bab9319 | 1 |
| mha_float | assets/characters_avatar/mha_float/portrait.png | 81859683789860 | 72655030943365 | f95e85c0f552 | ec35bb1a4a56 | 1 |
| mha_hero | assets/characters_avatar/mha_hero/portrait.png | 105851056230609 | 86097332553183 | 47c23cc42afd | bfb69ae08942 | 1 |
| mha_icefire | assets/characters_avatar/mha_icefire/portrait.png | 92142251570326 | 70391578061962 | 1a3497fd4724 | c9735abb05c6 | 1 |
| mha_symbol | assets/characters_avatar/mha_symbol/head.png | 83018071556826 | 92711123676582 | 532b13511d06 | 6eb05cad9dd3 | 2 |
| mha_symbol | assets/characters_avatar/mha_symbol/portrait.png | 119531960093620 | 126750286744183 | c827f8b04d91 | ae6958f64236 | 1 |
| punch_cyborg | assets/characters_avatar/punch_cyborg/head.png | 109521402709164 | - | 3394b858cb64 | aa63c781bfed | 2 |
| punch_cyborg | assets/characters_avatar/punch_cyborg/portrait.png | 138067090474389 | - | 8189c99699b2 | e18c000628dd | 1 |
| punch_fist | assets/characters_avatar/punch_fist/portrait.png | 133023496300304 | - | d27720478556 | f34c39f3641f | 1 |
| punch_monster | assets/characters_avatar/punch_monster/head.png | 129717494949817 | - | cc399182f9d9 | 92dd6c233a10 | 2 |
| punch_monster | assets/characters_avatar/punch_monster/portrait.png | 102101178171408 | - | d54a95dfef1c | a21b00276614 | 1 |
| punch_psychic | assets/characters_avatar/punch_psychic/head.png | 71117932547788 | - | 4e1d49a4d881 | ee9f81330c71 | 2 |
| punch_psychic | assets/characters_avatar/punch_psychic/portrait.png | 126550953477568 | - | 58e415d524f6 | 8033654f5db4 | 1 |
| punch_rider | assets/characters_avatar/punch_rider/portrait.png | 98980053458077 | - | f4ca01ef6b99 | d4760e852c10 | 1 |
| punch_serpent | assets/characters_avatar/punch_serpent/head.png | 92082535143107 | - | 91a55dfb7340 | 014003f7735e | 2 |
| punch_serpent | assets/characters_avatar/punch_serpent/portrait.png | 106248845220560 | - | a19491d729ba | 478bc25f571f | 1 |
| punch_speed | assets/characters_avatar/punch_speed/portrait.png | 88736201691023 | - | 37423e2c593e | e716efca8025 | 1 |
| saw_blood | assets/characters_avatar/saw_blood/portrait.png | 78159777977480 | 79025712326799 | 26a94291a02f | 026d8df07766 | 1 |
| saw_bomb | assets/characters_avatar/saw_bomb/portrait.png | 71101948040852 | 75629773019931 | 62a6944ca45a | abb21ddf6404 | 1 |
| saw_control | assets/characters_avatar/saw_control/head.png | 109960706382830 | 85085397717105 | 62b441d6aa6e | 4d7024ca3cfc | 2 |
| saw_control | assets/characters_avatar/saw_control/portrait.png | 139929139817643 | 81453500412770 | a4154bafab72 | 14f0a42116dc | 1 |
| saw_fox | assets/characters_avatar/saw_fox/portrait.png | 107780820781840 | 76858291005911 | fa0571f00b66 | 2aec79bf1e1d | 1 |
| saw_hero | assets/characters_avatar/saw_hero/head.png | 113806576301399 | 113690925750884 | 6944aeb12a76 | 7c12ba80b9f3 | 2 |
| saw_hero | assets/characters_avatar/saw_hero/portrait.png | 89908465139103 | 94442633875665 | 17e2ae288790 | 2efb948faa2e | 1 |
| saw_nervous | assets/characters_avatar/saw_nervous/portrait.png | 104288283691447 | 131498918060005 | c1f6536930d0 | 77d31d9dc529 | 1 |
| sea_captain | assets/characters_avatar/sea_captain/head.png | 76266086001329 | 139143885825608 | dc51242cfc45 | 3b2567619bb4 | 2 |
| sea_captain | assets/characters_avatar/sea_captain/portrait.png | 128766675288301 | 110467950109719 | 438e89fae8be | 298a872f089d | 1 |
| sea_cook | assets/characters_avatar/sea_cook/head.png | 137938772423604 | 124025764532576 | 81b2b76795dc | 1b854099662f | 2 |
| sea_cook | assets/characters_avatar/sea_cook/portrait.png | 110413980923992 | 133781995796057 | c5f8a8fdf25b | 2d7ccc799654 | 1 |
| sea_flame | assets/characters_avatar/sea_flame/portrait.png | 126713211696842 | 126937315765997 | eb1977d7f25e | 0ce7ee612a2b | 1 |
| sea_navigator | assets/characters_avatar/sea_navigator/head.png | 95216047220764 | 70373540650379 | dcff4403ae6d | 1d10233ce61c | 2 |
| sea_navigator | assets/characters_avatar/sea_navigator/portrait.png | 134242343094840 | 123089731968215 | cd55c28ed959 | d6d6265a8255 | 1 |
| sea_shark | assets/characters_avatar/sea_shark/head.png | 92113769656133 | 73979433233881 | 15ef70a686ee | a1dbba2f036e | 2 |
| sea_shark | assets/characters_avatar/sea_shark/portrait.png | 73830211580090 | 101391389826524 | 8c5cbed98ce2 | eb7b75372065 | 1 |
| sea_swords | assets/characters_avatar/sea_swords/portrait.png | 114356597905824 | 97283384187930 | 340718181779 | 1f25312d8970 | 1 |
| sea_thunder | assets/characters_avatar/sea_thunder/head.png | 94066208181840 | 90670395242023 | a1164e879c45 | 99530fd72b2e | 2 |
| sea_thunder | assets/characters_avatar/sea_thunder/portrait.png | 72613724415866 | 82430431843209 | 4fdceb22e5ee | 48d4d2a156d7 | 1 |
| solo_ant | assets/characters_avatar/solo_ant/head.png | 106656008345925 | - | 990efddf4c8f | bb327dff44c5 | 2 |
| solo_ant | assets/characters_avatar/solo_ant/portrait.png | 84593589349641 | - | 1c63ad5ed70c | addb5ec8adde | 1 |
| solo_beast | assets/characters_avatar/solo_beast/portrait.png | 121613744123412 | 92895029110836 | 4cc7896bc5c0 | cb3532dbc1af | 1 |
| solo_flame | assets/characters_avatar/solo_flame/head.png | 103388816060502 | - | 9bfc02e43837 | 5bd9265282c0 | 2 |
| solo_flame | assets/characters_avatar/solo_flame/portrait.png | 88686264372725 | - | 3f19868a95ec | e8974e59097c | 1 |
| solo_mage | assets/characters_avatar/solo_mage/head.png | 89778721488768 | 71083987461644 | 56bd5f18f82b | 956e10fd70d5 | 2 |
| solo_mage | assets/characters_avatar/solo_mage/portrait.png | 120021176329765 | 96162319702117 | eb279b5da9c9 | ff64f3387435 | 1 |
| solo_monarch | assets/characters_avatar/solo_monarch/portrait.png | 116328840187847 | 123525733278132 | fc726846926c | a36524ded4cf | 1 |
| solo_vice | assets/characters_avatar/solo_vice/portrait.png | 79846174838927 | 76458868866898 | 2920393e9658 | 08ce16a9f886 | 1 |
| soul_fang | assets/characters_avatar/soul_fang/portrait.png | 127313402182981 | 126302842413456 | 4a0515c4e3f9 | 0736357f6052 | 1 |
| soul_healer | assets/characters_avatar/soul_healer/head.png | 126493286105679 | 103773872246744 | cf5539f32564 | 2fbbef456821 | 2 |
| soul_healer | assets/characters_avatar/soul_healer/portrait.png | 97896090254145 | 93833263282434 | c93b83ef14da | 4e0b8c45bd81 | 1 |
| soul_hollow | assets/characters_avatar/soul_hollow/portrait.png | 96695161302335 | 126942153822430 | fef41976f0ef | 86b2a097a0f5 | 1 |
| soul_lord | assets/characters_avatar/soul_lord/portrait.png | 132057447771553 | 112618952946400 | 2e24533c6db2 | 591b6cd2354d | 1 |
| soul_substitute | assets/characters_avatar/soul_substitute/head.png | 126019585018799 | 119213781691824 | def481a32b6a | f1446fb1fa49 | 2 |
| soul_substitute | assets/characters_avatar/soul_substitute/portrait.png | 92459751107090 | 92918979955136 | fe347ae9632e | d547af101022 | 1 |
