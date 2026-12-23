--!nonstrict
-- The Index card's name row at the 13 px floor (design doc 4.42; docs/BUGS.md index-card-name-width; leftovers L36, lead
-- 2026-12-21 option c; all values proposed). L13b sized the card's boxes for one line at the smallest resting scales
-- judged (desktop 0.608 at 1271 x 599, phones 0.7), but not their width: a name wider than its box at 13 px wraps to a
-- second line the 1-line box cannot hold (World 2's 12-letter names). The name row grows by one Name height per extra
-- line, up to NAME_LINES, for the longest name the Gallery lists, at the judged scale; the art field keeps its size.
-- Text widths are BossHudFit's generous estimate (0.72 em a letter). Pure math: Client/IndexAnimeStyle lays the cards
-- out with it, the ui_layout grid model (UiTest/UiResponsive.Grids) mirrors it, Scenarios.index_card_fit judges it.
local BossHudFit = require(script.Parent.BossHudFit)

local Fit = {}

Fit.FLOOR = 13 -- px (design doc 4.42 "Nothing under 13 px"; the card name's floor, IndexAnimeStyle CARD.Floor.Name)
Fit.NAME_LINES = 2 -- proposed: a card name may wrap to this many lines
-- Client/IndexAnimeStyle CARD and fitGallery (units): checked equal by tools/lune/ui_theme_check section 15.
Fit.Name = { Desktop = 22, Phone = 19 } -- one line's row
Fit.Scale = { Desktop = 0.608, Phone = 0.7 } -- the smallest resting scales judged
Fit.FrameW = { Desktop = 1200, Phone = 650 } -- Client/AnimeSkin.Units W / PhoneW
Fit.Columns = { Desktop = 7, Phone = 3 }
Fit.HostMargin, Fit.Inset, Fit.Between, Fit.MaxWidth, Fit.Pad = 112, 14, 12, 178, 12

-- The Gallery's cell width in units (IndexAnimeStyle fitGallery at the frame's width).
function Fit.CellWidth(variant)
	local cols = Fit.Columns[variant]
	local width = Fit.FrameW[variant] - Fit.HostMargin - Fit.Inset
	return math.min(Fit.MaxWidth, math.floor((width - (cols - 1) * Fit.Between) / cols))
end

-- Lines the longest of `names` takes in the name box at 13 px, at the judged scale; and that name.
function Fit.NameLines(names, variant)
	local widthPx = (Fit.CellWidth(variant) - 2 * Fit.Pad) * Fit.Scale[variant]
	local most, which = 1, nil
	for _, name in names do
		local lines = BossHudFit.Lines(name, widthPx, Fit.FLOOR)
		if lines > most then
			most, which = lines, name
		end
	end
	return most, which
end

-- Units the card (and its name row) grows by for these names: one Name height per line past the first, at most
-- NAME_LINES lines.
function Fit.Grow(names, variant)
	local lines = math.min(Fit.NameLines(names, variant), Fit.NAME_LINES)
	return Fit.Name[variant] * (lines - 1)
end

-- The names the Gallery lists: this world's Index characters (Shared/CharacterCatalog.All).
function Fit.GalleryNames(catalog, world)
	local names = {}
	for _, spec in catalog.All(world) do
		table.insert(names, spec.Name or spec.Id)
	end
	return names
end

-- The Index's other card pages (docs/BUGS.md index-sidekick-relic-card-name-width, leftovers L37; proposed): the
-- SidekicksPage and RelicsPage tiles take the same card (IndexAnimeStyle fitPage) at RacerComponents fitCells' width
-- (7 across, 3 on a phone, no cap: the same 143 / 166 units at these frames). Their names are longer (Relics to 20
-- letters), so each page grows by its own longest name, with its own most lines.
Fit.PageLines = { Gallery = 2, SidekicksPage = 3, RelicsPage = 4 } -- proposed: the most lines a name may take
function Fit.GrowFor(names, variant, most)
	local lines = math.min(Fit.NameLines(names, variant), most)
	return Fit.Name[variant] * (lines - 1)
end
-- The names a card page lists in `world`: SidekicksPage the world's summon set and the boss drops (RacerComponents
-- SidekicksPage), RelicsPage every boss's relics (RelicsPage); nil for any other page.
function Fit.PageNames(page, world, sidekicks, relics)
	local names, seen = {}, {}
	local function add(row)
		local name = row.Name or row.Id
		if not seen[name] then
			seen[name] = true
			table.insert(names, name)
		end
	end
	if page == "SidekicksPage" then
		for _, list in { sidekicks.Lists[world] or sidekicks.List, sidekicks.BossDrops } do
			for _, row in list do
				add(row)
			end
		end
	elseif page == "RelicsPage" then
		for _, boss in relics.Order do
			for _, row in relics.Bosses[boss] do
				add(row)
			end
		end
	else
		return nil
	end
	return names
end
function Fit.PageGrow(page, world, variant, sidekicks, relics)
	local names = Fit.PageNames(page, world, sidekicks, relics)
	return names and Fit.GrowFor(names, variant, Fit.PageLines[page]) or 0
end

return Fit
