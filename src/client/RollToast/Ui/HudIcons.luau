--!nonstrict
-- HUD icons: the Tab tilt set (design doc 4.40, owner 2026-11-10), source PNGs assets/ui/hud_tabtilt/; each comment
-- names its uploaded Decal. Auto uses the AutoPlay art (Tab tilt has no whole Auto icon).
-- Standalone transparent images, no atlas rectangles.
return {
	-- Tab tilt: hud_tabtilt/Shop.png, Decal 110580195719414
	-- Neon dojo gold plinth (owner approved 2026-12-08, UI_NEON_TRIM_SPEC 3 step 1): hud_neon_plinth/Shop.png, uploaded 2026-12-09 (was 77923693818307)
	Shop = { Image = "rbxassetid://82949421246440" },
	-- Tab tilt: hud_tabtilt/Items.png, Decal 78892919732157
	-- Neon dojo gold plinth (owner approved 2026-12-08, UI_NEON_TRIM_SPEC 3 step 1): hud_neon_plinth/Items.png, uploaded 2026-12-09 (was 136513915327711)
	Items = { Image = "rbxassetid://70990064135672" },
	-- Tab tilt: hud_tabtilt/Index.png, Decal 132282595074039
	-- Neon dojo gold plinth (owner approved 2026-12-08, UI_NEON_TRIM_SPEC 3 step 1): hud_neon_plinth/Index.png, uploaded 2026-12-09 (was 91719313688362)
	Index = { Image = "rbxassetid://89820184212695" },
	-- Tab tilt: hud_tabtilt/Upgrade.png, Decal 129349138813136
	-- Neon dojo gold plinth (owner approved 2026-12-08, UI_NEON_TRIM_SPEC 3 step 1): hud_neon_plinth/Upgrade.png, uploaded 2026-12-09 (was 118850768375463)
	Upgrade = { Image = "rbxassetid://92535784381552" },
	-- Tab tilt: hud_tabtilt/Stats.png, Decal 73954775657229
	-- Neon dojo gold plinth (owner approved 2026-12-08, UI_NEON_TRIM_SPEC 3 step 1): hud_neon_plinth/Stats.png, uploaded 2026-12-09 (was 81847846244460)
	Stats = { Image = "rbxassetid://101581703607818" },
	-- Tab tilt: hud_tabtilt/Rebirth.png, Decal 85715725860894
	-- Neon dojo gold plinth (owner approved 2026-12-08, UI_NEON_TRIM_SPEC 3 step 1): hud_neon_plinth/Rebirth.png, uploaded 2026-12-09 (was 121256395009677)
	Rebirth = { Image = "rbxassetid://76296627106941" },
	-- Tab tilt: hud_tabtilt/Daily.png, Decal 83054825153265
	Daily = { Image = "rbxassetid://131962436360313" },
	-- Tab tilt: hud_tabtilt/Quests.png, Decal 79061962625846
	-- Neon dojo gold plinth (owner approved 2026-12-08, UI_NEON_TRIM_SPEC 3 step 1): hud_neon_plinth/Quests.png, uploaded 2026-12-09 (was 90087117762301)
	Quests = { Image = "rbxassetid://110862513639190" },
	-- Tab tilt: hud_tabtilt/Market.png, Decal 98688871503572
	Market = { Image = "rbxassetid://105239292796755" },
	-- Tab tilt: hud_tabtilt/Settings.png, Decal 134508580763362
	Settings = { Image = "rbxassetid://75526281382537" },
	-- Tab tilt: hud_tabtilt/Gem.png, Decal 70694025124718
	-- Neon dojo gold plinth (owner approved 2026-12-08, UI_NEON_TRIM_SPEC 3 step 1): hud_neon_plinth/Gem.png, uploaded 2026-12-09 (was 115837117925526)
	Gem = { Image = "rbxassetid://115631203143040" },
	-- Tab tilt has no whole Auto icon: HudChrome draws AutoPlay under AutoArrows. Point Auto at AutoPlay's Image id.
	Auto = { Image = "rbxassetid://117988993522518" }, -- the AutoPlay plinth image
	-- Tab tilt: hud_tabtilt/AutoArrows.png, Decal 123515801089798 (arrows alone, centred on the image)
	AutoArrows = { Image = "rbxassetid://71294529066561" },
	-- Tab tilt: hud_tabtilt/AutoPlay.png, Decal 108577153797017 (tab and still green triangle)
	-- Neon dojo gold plinth (owner approved 2026-12-08, UI_NEON_TRIM_SPEC 3 step 1): hud_neon_plinth/AutoPlay.png, uploaded 2026-12-09 (was 85172904732896)
	AutoPlay = { Image = "rbxassetid://117988993522518" },
	-- Design doc 4.40 boss popup icon (the purple horned mask). Tab tilt: hud_tabtilt/Boss.png, Decal 101005378032856
	-- Neon dojo gold plinth (owner approved 2026-12-08, UI_NEON_TRIM_SPEC 3 step 1): hud_neon_plinth/Boss.png, uploaded 2026-12-09 (was 137818614263751)
	Boss = { Image = "rbxassetid://74103836613734" },
	-- Design doc 4.40 Team button, icon 1 "Trio", variant N3 (owner 2026-11-12): assets/ui/hud_tabtilt/Team_N3.png, tools/blender/hud_icon_assets.json.
	-- Neon dojo gold plinth (owner approved 2026-12-08, UI_NEON_TRIM_SPEC 3 step 1): hud_neon_plinth/Team_N3.png, uploaded 2026-12-09 (was 89758623094700)
	Team = { Image = "rbxassetid://125724473461220" },
	-- Summon button (design doc 4.45): the Gem icon until a Summon Tab tilt icon is drawn and uploaded.
	Summon = { Image = "rbxassetid://115631203143040" }, -- the Gem plinth image
	-- Squad Bonus chip (design doc 4.50, owner approved the art 2026-12-08): assets/ui/squad/squad_icon_128.png.
	-- Uploaded 2026-12-09 (owner "go ahead with uploads").
	Squad = { Image = "rbxassetid://99943163768786" },
}
