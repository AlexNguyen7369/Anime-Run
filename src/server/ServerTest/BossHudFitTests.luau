--!nonstrict
-- BRIEF: the boss Team HUD's text at the 13 px floor (docs/BOSS_EVENT_SPEC.md "Team HUD"; design doc 4.42; docs/BUGS.md
-- boss-prep-text-fits). Studio ui_boss found TeamHud.Note and every List cell's CharacterName not fitting at 1271 x 599
-- once the shared chrome floored text at 13 px (L13): the boxes were sized in units for any scale. Shared/BossHudFit now
-- sizes the grid's cells and the footer plate from the frame's scale; this judges it at the windows the UI tests use, the
-- HUD's scale from Shared/PanelBandMath.Rect and BossHudFit.Popup as Client/BossEventUi computes it, over every
-- character name (Shared/CharacterCatalog.Everything) and the note and warning texts the client shows.
-- Phones (owner ruling 2026-12-24, "Boss Team HUD on phones"): the same text checks as desktop; the grid gives way (it
-- wraps into rows that scroll up and down, fewer shown, BossHudFit.Grid) so the grown plate fits under it, and the slots'
-- band keeps the height the base phone cell left it (the portraits keep their sizes). Before the ruling phones kept the
-- base cell and plate: names_wrap_at_most_2, name_row_holds_lines, note_plate_holds_lines and the phone_ checks were red.
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.boss_hud_fit
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Tests = {}

-- Client/BossEventUi (checked by tools/lune/ui_theme_check section 13): the texts and the HUD's width.
local NOTE_TEXT = "Only characters with Sidekicks can be equipped for bosses"
local TEAM_WARNING_TEXT = "Select a character first"
local FRAME = { W = 1200, H = 620, PhoneW = 650, PhoneH = 420 } -- Client/AnimeSkin.Units
local HUD_WIDTH = 820 * FRAME.W / 920 -- 820 * WIDE
local CONTENT = { Left = 56, Top = 164, PhoneTop = 144, Bottom = 82, Gap = 12, Inner = 8, Bleed = 4 } -- AnimeSkin.Units
local MIN_BAND_PX = 40 -- BOSS_EVENT_SPEC "Team HUD" (proposed): the slots' row keeps this much px for the portraits

-- The windows (the same HUD fixtures as Scenarios.duel_band): a landscape phone, a short and the W2 Studio window, a desktop.
local WINDOWS = {
	{
		Name = "phone_874x402",
		ViewportX = 874,
		ViewportY = 402,
		Inset = 58,
		GridRight = 84,
		ShopLeft = 790,
		RaceBottom = 70,
		TurboTop = 250,
	},
	{
		Name = "short_1271x406",
		ViewportX = 1271,
		ViewportY = 406,
		Inset = 58,
		GridRight = 84,
		ShopLeft = 1187,
		RaceBottom = 70,
		TurboTop = 254,
	},
	{
		Name = "w2_1271x599",
		ViewportX = 1271,
		ViewportY = 599,
		Inset = 58,
		GridRight = 102,
		ShopLeft = 1169,
		RaceBottom = 53.93,
		TurboTop = 419.17,
	},
	{
		Name = "desktop_1920x1080",
		ViewportX = 1920,
		ViewportY = 1080,
		Inset = 58,
		GridRight = 150,
		ShopLeft = 1770,
		RaceBottom = 140,
		TurboTop = 960,
	},
}

function Tests.boss_hud_fit()
	local r, flag = H.report("boss_hud_fit")
	local band, fit, catalog =
		H.module(Shared, "PanelBandMath"), H.module(Shared, "BossHudFit"), H.module(Shared, "CharacterCatalog")
	flag("modules", band ~= nil and fit ~= nil and catalog ~= nil, "PanelBandMath, BossHudFit, CharacterCatalog")
	if not (band and fit and catalog) then
		return r
	end
	local names = {}
	for _, spec in catalog.Everything() do
		table.insert(names, spec.Name or spec.Id)
	end
	flag("names_found", #names >= 50, #names, ">= 50")
	local line = fit.LINE_EM * fit.FLOOR -- px: one line at the floor
	local function round(x)
		return math.floor(x * 100 + 0.5) / 100
	end
	for _, m in WINDOWS do
		local left, top, right, bottom = band.Rect(m)
		local small = band.IsPhone(m.ViewportY)
		local fw, fh = small and FRAME.PhoneW or FRAME.W, small and FRAME.PhoneH or FRAME.H
		local wPx, hPx = fit.Popup(HUD_WIDTH, left, top, right, bottom, fw, fh)
		local k = math.min(wPx / fw, hPx / fh)
		local tag = m.Name .. "_"
		-- the grid's cells: every name on at most NAME_LINES lines at 13 px, the name row as tall as its lines
		local cell = fit.CellSize(k, names, small)
		local worst, worstName = 0, ""
		for _, name in names do
			local lines = fit.Lines(name, (cell.W - 2 * fit.Cell.Pad) * k, fit.FLOOR)
			if lines > worst then
				worst, worstName = lines, name
			end
		end
		local contentW = fw - 2 * CONTENT.Left
		local plate = fit.PlateSize(k, { NOTE_TEXT, TEAM_WARNING_TEXT }, fw, contentW, small)
		local contentH = fh - (small and CONTENT.PhoneTop or CONTENT.Top) - CONTENT.Bottom
		local grid = fit.Grid(
			small,
			contentH,
			cell.H,
			plate,
			{ Gap = CONTENT.Gap, Inner = CONTENT.Inner, Bleed = CONTENT.Bleed, Bottom = CONTENT.Bottom }
		)
		-- every window, phones too (owner ruling 2026-12-24, "Boss Team HUD on phones"): names and the note at 13 px fit
		flag(
			tag .. "names_wrap_at_most_2",
			worst <= fit.NAME_LINES,
			("%d lines (%s)"):format(worst, worstName),
			fit.NAME_LINES
		)
		flag(
			tag .. "name_row_holds_lines",
			cell.Caption * k >= worst * line - 0.01,
			round(cell.Caption * k),
			round(worst * line)
		)
		-- the footer plate: the note and the warning at 13 px, inside the frame, below the grid
		for name, text in { note = NOTE_TEXT, warning = TEAM_WARNING_TEXT } do
			local lines = fit.Lines(text, (plate.W - 2 * fit.Plate.Pad) * k, fit.FLOOR)
			flag(
				tag .. name .. "_plate_holds_lines",
				plate.H * k >= lines * line - 0.01,
				round(plate.H * k),
				round(lines * line)
			)
		end
		flag(
			tag .. "plate_inside_frame",
			plate.X >= 0 and plate.X + plate.W <= fw,
			("%s..%s"):format(round(plate.X), round(plate.X + plate.W)),
			fw
		)
		-- the grid's bottom (CONTENT.Bottom + Raise above the frame's bottom) is clear of the plate's top
		flag(
			tag .. "plate_below_grid",
			plate.Bottom + plate.H <= CONTENT.Bottom + grid.Raise,
			plate.Bottom + plate.H,
			CONTENT.Bottom + grid.Raise
		)
		-- the band, the grid and the gap between fill the content, nothing past it
		flag(
			tag .. "band_grid_fill_content",
			math.abs(grid.Band + CONTENT.Gap + grid.ListH + grid.Raise - contentH) < 0.01,
			round(grid.Band + CONTENT.Gap + grid.ListH + grid.Raise),
			contentH
		)
		-- the slots' row above the grid keeps room for the portraits
		flag(tag .. "slots_row_room", grid.Band * k >= MIN_BAND_PX, round(grid.Band * k), MIN_BAND_PX)
		if small then
			-- the grid gives way (it scrolls, fewer rows shown); the portraits keep the band the base phone cell left them
			local oldBand = contentH - (fit.Cell.Phone.H + 2 * CONTENT.Bleed + CONTENT.Inner) - CONTENT.Gap
			flag(tag .. "phone_band_kept", grid.Band == oldBand, grid.Band, oldBand)
			flag(tag .. "phone_grid_scrolls_rows", grid.Scroll == "Y", grid.Scroll, "Y")
			flag(tag .. "phone_grid_shows_cells", grid.ListH > 2 * CONTENT.Bleed, grid.ListH, "> " .. 2 * CONTENT.Bleed)
		else
			-- desktop unchanged: one row as tall as its cells and the sideways scrollbar, scrolling sideways
			local gridH = cell.H + 2 * CONTENT.Bleed + CONTENT.Inner
			flag(
				tag .. "desktop_grid_one_row",
				grid.Scroll == "X" and grid.ListH == gridH and grid.Raise == 0,
				("%s %s"):format(grid.Scroll, tostring(grid.ListH)),
				("X %d"):format(gridH)
			)
		end
	end
	return r
end

return Tests
