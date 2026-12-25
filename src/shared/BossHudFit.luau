--!nonstrict
-- The boss Team HUD's sizes from the frame's scale (docs/BOSS_EVENT_SPEC.md "Team HUD", all values proposed; docs/BUGS.md
-- boss-prep-text-fits). Every text there reads at 13 px or more (design doc 4.42), so a box drawn small must grow in
-- units: the grid's cells (a character's name on up to NAME_LINES lines) and the footer plate (the note, and the red
-- warning in turn). Pure math, no Instances: Client/BossEventUi lays the HUD out with it and Scenarios.boss_hud_fit and
-- tools/lune/boss_hud_phone_test judge it offline at the windows the UI tests use.
local Fit = {}

Fit.FLOOR = 13 -- px (design doc 4.42 "Nothing under 13 px")
Fit.CHAR_EM = 0.72 -- proposed: a generous average advance, both faces (Caption's Titillium, Item's Gotham), in em
Fit.LINE_EM = 1.6 -- proposed: a generous line height in em
Fit.NAME_LINES = 2 -- proposed: a name may wrap to this many lines in its cell
-- Phones grow too (owner ruling 2026-12-24, "Boss Team HUD on phones"): the cells hold their names and the plate its
-- note at 13 px, as on desktop. There the GRID gives way: the slots' band keeps its old phone height (the portraits keep
-- their sizes), the plate takes the room it needs, and the grid gets what is left and scrolls (Fit.Grid).
Fit.PLATE_GAP = 4 -- units, proposed: between the phone grid's bottom and the grown plate's top

-- Units (the HUD's own, Client/BossEventUi; desktop / phone). The phone cell is where a phone's cell starts growing.
Fit.Cell = {
	Desktop = { W = 96, H = 100 },
	Phone = { W = 64, H = 68 },
	Caption = 22, -- Client/AnimeSkin.UnitSize.Caption: the name row's least height
	Pad = 8, -- Client/AnimeSkin.Units.Inner: inside a card
	Step = 4,
}
Fit.Plate = {
	X = 303 / 920, -- Client/AnimeSkin.IndexFrame's footer plate: a share of the frame's width
	W = 312 / 920,
	H = 28, -- units
	Bottom = 32, -- units from the frame's bottom to the plate's bottom (IndexFrame: top at 60, 28 tall)
	Pad = 12, -- units inside each end
}

-- The popup's px size (Client/BossEventUi fitPopup): at most `width`, the frame's aspect, its chrome (40 units past each
-- side, 70 above, 30 below) inside the rect.
function Fit.Popup(width, left, top, right, bottom, frameW, frameH)
	width = math.floor(
		math.max(1, math.min(width, (right - left) * frameW / (frameW + 80), (bottom - top) * frameW / (frameH + 100)))
	)
	return width, math.floor(width * frameH / frameW)
end

function Fit.Width(text, px)
	return #text * Fit.CHAR_EM * px
end

-- Lines the text takes at px size in widthPx, wrapped by words (a word wider than the line takes its own lines).
function Fit.Lines(text, widthPx, px)
	local space = Fit.CHAR_EM * px
	local lines, used = 0, nil
	for word in string.gmatch(text, "%S+") do
		local w = Fit.Width(word, px)
		if used and used + space + w <= widthPx then
			used += space + w
		else
			local own = math.max(1, math.ceil(w / math.max(widthPx, 1)))
			lines += own
			used = w - (own - 1) * widthPx
		end
	end
	return math.max(lines, 1)
end

local function lineUnits(lines, k)
	return math.ceil(lines * Fit.LINE_EM * Fit.FLOOR / k)
end

-- A grid cell at scale k (px per unit) for these names: { W, H, Caption, Lines } in units. The head keeps the area the
-- base cell gives it; the cell widens until every name takes at most NAME_LINES lines.
function Fit.CellSize(k, names, small)
	local base, pad = small and Fit.Cell.Phone or Fit.Cell.Desktop, Fit.Cell.Pad
	local w, lines = base.W, 1
	for _ = 1, 400 do
		lines = 1
		for _, name in names do
			lines = math.max(lines, Fit.Lines(name, (w - 2 * pad) * k, Fit.FLOOR))
		end
		if lines <= Fit.NAME_LINES then
			break
		end
		w += Fit.Cell.Step
	end
	local caption = math.max(Fit.Cell.Caption, lineUnits(lines, k))
	local head = base.H - Fit.Cell.Caption - 3 * pad
	return { W = w, H = math.max(base.H, head + caption + 3 * pad), Caption = caption, Lines = lines }
end

-- The footer plate at scale k in a frame frameW units wide whose content is contentW wide, for these texts (shown one at a
-- time): { X, W, H, Bottom, Lines } in units, centred on the frame's plate. It widens to fit the longest text on one
-- line, up to the content width, then grows as tall as its lines.
function Fit.PlateSize(k, texts, frameW, contentW, _small) -- phones grow too (2026-12-24)
	local p = Fit.Plate
	local centre = (p.X + p.W / 2) * frameW
	local need = 0
	for _, text in texts do
		need = math.max(need, math.ceil(Fit.Width(text, Fit.FLOOR) / k) + 2 * p.Pad)
	end
	local w = math.min(math.max(p.W * frameW, need), contentW)
	local lines = 1
	for _, text in texts do
		lines = math.max(lines, Fit.Lines(text, (w - 2 * p.Pad) * k, Fit.FLOOR))
	end
	return { X = centre - w / 2, W = w, H = math.max(p.H, lineUnits(lines, k)), Bottom = p.Bottom, Lines = lines }
end

-- The band (the slots, VS, Raga and the stats) over the grid, in units, for content contentH tall whose bottom is
-- units.Bottom above the frame's bottom; units = { Gap, Inner, Bleed, Bottom } (AnimeSkin.Units, the list's bleed).
-- Returns { Band, ListH, Raise, Scroll }: the band's height, the grid's (List's) height, how far the grid's bottom sits
-- above the content's bottom, and the grid's scroll axis.
-- Desktop: a one-row grid, as tall as its cells plus the sideways scrollbar, under the band (unchanged).
-- Phone (owner ruling 2026-12-24): the band keeps the height the base phone cell left it, the grid's bottom rises clear of
-- the grown plate (PLATE_GAP), and the grid takes what is left: rows that wrap and scroll up and down, fewer of them
-- shown (less than one when a cell is taller than that room).
function Fit.Grid(small, contentH, cellH, plate, units)
	local gap, inner, bleed = units.Gap, units.Inner, units.Bleed
	if not small then
		local gridH = cellH + 2 * bleed + inner -- the cells and the sideways scrollbar
		return { Band = contentH - gridH - gap, ListH = gridH, Raise = 0, Scroll = "X" }
	end
	local band = contentH - (Fit.Cell.Phone.H + 2 * bleed + inner) - gap
	local raise = math.max(0, plate.Bottom + plate.H + Fit.PLATE_GAP - units.Bottom)
	return { Band = band, ListH = math.max(0, contentH - raise - band - gap), Raise = raise, Scroll = "Y" }
end

return Fit
