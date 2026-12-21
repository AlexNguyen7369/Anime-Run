--!nonstrict
-- BRIEF: the Index's Sidekick and Relic card pages at the 13 px floor (design doc 4.42; docs/BUGS.md
-- index-sidekick-relic-card-name-width; leftovers L37). Their tiles take the Index card at the Gallery's width, and their
-- names are longer (Relics to 20 characters, Gojio's Sixfold Eyes), so Shared/IndexCardFit.PageGrow grows each page's
-- name row and cell for its own longest name, up to its PageLines. Judged for every world at the judged scales (desktop 0.608, phones 0.7).
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.index_card_pages_fit
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Tests = {}

local MIN_EM = 0.45 -- a narrow lower bound on any face's average letter width (not the fit's estimate)

function Tests.index_card_pages_fit()
	local r, flag = H.report("index_card_pages_fit")
	local fit, sidekicks, relics, worlds =
		H.module(Shared, "IndexCardFit"),
		H.module(Shared, "SidekickConfig"),
		H.module(Shared, "RelicConfig"),
		H.module(Shared, "WorldConfig")
	flag(
		"modules",
		fit and sidekicks and relics and worlds and true or false,
		"IndexCardFit, SidekickConfig, RelicConfig, WorldConfig"
	)
	if not (fit and sidekicks and relics and worlds and fit.PageGrow) then
		flag("page_grow_present", fit ~= nil and fit.PageGrow ~= nil, "IndexCardFit.PageGrow")
		return r
	end
	for world = 1, worlds.COUNT do
		for _, page in { "SidekicksPage", "RelicsPage" } do
			local names = fit.PageNames(page, world, sidekicks, relics)
			local short = ("world%d_%s_"):format(world, page == "SidekicksPage" and "sidekicks" or "relics")
			flag(short .. "names_found", names ~= nil and #names >= 5, names and #names or 0, ">= 5")
			for _, variant in { "Desktop", "Phone" } do
				local tag = short .. string.lower(variant) .. "_"
				local scale, one = fit.Scale[variant], fit.Name[variant]
				local lines, longest = fit.NameLines(names or {}, variant)
				local most = fit.PageLines[page]
				flag(tag .. "names_within_lines", lines <= most, ("%d (%s)"):format(lines, tostring(longest)), most)
				local grow = fit.PageGrow(page, world, variant, sidekicks, relics)
				flag(
					tag .. "name_row_holds_lines",
					(one + grow) * scale >= lines * fit.FLOOR - 0.01,
					("%.2f px"):format((one + grow) * scale),
					("%d px"):format(lines * fit.FLOOR)
				)
				-- Independent of the fit's 0.72 em estimate (BossHudFit.Lines): no wrap puts more than the box's width of
				-- glyphs on a line, so a name's letters (spaces and marks left out) at a narrow MIN_EM need at least
				-- ceil(letters / box) lines; the grown row holds that many at 13 px.
				local box = (fit.CellWidth(variant) - 2 * fit.Pad) * scale
				local least, which = 1, nil
				for _, name in names or {} do
					local letters = #string.gsub(name, "[%s%p]", "")
					local need = math.ceil(letters * MIN_EM * fit.FLOOR / box)
					if need > least then
						least, which = need, name
					end
				end
				flag(
					tag .. "name_row_holds_narrow_lower_bound",
					(one + grow) * scale >= least * fit.FLOOR - 0.01,
					("%.2f px"):format((one + grow) * scale),
					("%d px (%d lines: %s)"):format(least * fit.FLOOR, least, tostring(which))
				)
			end
		end
	end
	-- Anchored outside the fit's own estimate: the longest Relic name, at a narrow 0.45 em a letter, is still wider than
	-- the desktop name box at 13 px, so it takes 2 lines or more in any face and the Relic page must grow.
	local relicNames = fit.PageNames("RelicsPage", 1, sidekicks, relics)
	local widest = ""
	for _, name in relicNames do
		if #name > #widest then
			widest = name
		end
	end
	local box = (fit.CellWidth("Desktop") - 2 * fit.Pad) * fit.Scale.Desktop
	flag(
		"relic_longest_wider_than_box",
		#widest * MIN_EM * fit.FLOOR > box,
		("%s %.1f px"):format(widest, #widest * MIN_EM * fit.FLOOR),
		("> %.1f"):format(box)
	)
	local grow = fit.PageGrow("RelicsPage", 1, "Desktop", sidekicks, relics)
	flag("relics_desktop_grows", grow >= fit.Name.Desktop, grow, (">= %d"):format(fit.Name.Desktop))
	return r
end

return Tests
