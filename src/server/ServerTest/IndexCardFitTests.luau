--!nonstrict
-- BRIEF: the Index card's name at the 13 px floor (design doc 4.42; docs/BUGS.md index-card-name-width; leftovers L36).
-- Studio ui_fix_text_floor index_card_text_fits_at_floor failed in World 2 at 1271 x 599: L13b's name box holds one
-- 13 px line at the judged scale, and World 2's longest names (12 letters) take two in the card's width. Shared/
-- IndexCardFit grows the Gallery's name row (and cell) for the longest name listed; this judges every world's Gallery
-- names at the judged scales (desktop 0.608, phones 0.7); tools/lune/ui_theme_check section 15 guards the art field.
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.index_card_fit
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Tests = {}

function Tests.index_card_fit()
	local r, flag = H.report("index_card_fit")
	local fit, catalog, worlds =
		H.module(Shared, "IndexCardFit"), H.module(Shared, "CharacterCatalog"), H.module(Shared, "WorldConfig")
	flag("modules", fit ~= nil and catalog ~= nil and worlds ~= nil, "IndexCardFit, CharacterCatalog, WorldConfig")
	if not (fit and catalog and worlds) then
		return r
	end
	for world = 1, worlds.COUNT do
		local names = fit.GalleryNames(catalog, world)
		flag(("world%d_names_found"):format(world), #names >= 10, #names, ">= 10")
		for _, variant in { "Desktop", "Phone" } do
			local tag = ("world%d_%s_"):format(world, string.lower(variant))
			local scale, one = fit.Scale[variant], fit.Name[variant]
			local lines, longest = fit.NameLines(names, variant)
			flag(
				tag .. "names_at_most_2_lines",
				lines <= fit.NAME_LINES,
				("%d (%s)"):format(lines, tostring(longest)),
				2
			)
			-- the row holds its lines: one line's row (section 10: Name x scale >= 13 px) per line
			local row = one + fit.Grow(names, variant)
			flag(
				tag .. "name_row_holds_lines",
				row * scale >= lines * fit.FLOOR - 0.01,
				("%.2f px"):format(row * scale),
				("%d px"):format(lines * fit.FLOOR)
			)
			flag(tag .. "grow_whole_lines", fit.Grow(names, variant) % one == 0, fit.Grow(names, variant), one)
		end
	end
	-- Anchored to what Studio saw, not to the fit's own estimate (adoption review): lead's Studio pass 2 at 0252289f, World 2
	-- at 1271 x 599 (desktop, scale 0.608), ui_fix_text_floor index_card_text_fits_at_floor: World 2's names wrapped to a
	-- second line the 1-line row could not hold. The fit must see that wrap and grow World 2's desktop row by a line.
	if worlds.COUNT >= 2 then
		local grow2 = fit.Grow(fit.GalleryNames(catalog, 2), "Desktop")
		flag("world2_desktop_grows_as_studio_saw", grow2 >= fit.Name.Desktop, grow2, (">= %d"):format(fit.Name.Desktop))
	end
	-- the cell widths the fit assumes are fitGallery's (7 across capped at 178; 3 on a phone)
	flag("cell_width_desktop", fit.CellWidth("Desktop") == 143, fit.CellWidth("Desktop"), 143)
	flag("cell_width_phone", fit.CellWidth("Phone") == 166, fit.CellWidth("Phone"), 166)
	return r
end

return Tests
