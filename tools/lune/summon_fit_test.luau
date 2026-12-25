--!nonstrict
-- Offline test of Shared/SummonFit, the Summon page's text boxes at the 13 px floor (owner ruling 2026-12-24 to
-- docs/OWNER_QUESTIONS.md "Summon page small text boxes at the 13 px floor"; docs/BUGS.md summon-scroll-text-floor;
-- design doc 4.42, 4.45 "Summon 1:1 reference"). At the canvas scale of each window the UI tests use (ResponsiveScale =
-- min(w / 1600, h / 900), Client/SidekickUi fit()):
--   every text box holds its lines at 13 px (design px x k >= 13 per line);
--   where the reference already holds every line (desktop), the layout is the reference, 1:1;
--   grown boxes do not run into their neighbours: the column under the enso stays in order and on the paper, the gem
--   packs and More hang in order above the balance, the slips end above the summon tiles, the tiles on the canvas;
--   Client/SummonScroll places those boxes from SummonFit.Layout and Client/SidekickUi lays the page out again (page.Fit)
--   before it places it, on every scale.
-- Red first: the reference itself (SummonFit.Ref, the layout before the ruling) fails the line check at 1271 x 599 and on
-- the phones (reference_* checks below assert that, so the line check is known to bite).
-- Run from the repo root: `lune run tools/lune/summon_fit_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd
local Fit = luau.load(fs.readFile(ROOT .. "/src/shared/SummonFit.luau"), { debugName = "SummonFit" })()

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("FAIL %s %s"):format(name, detail or ""))
	end
end

local WINDOWS = {
	{ "desktop_1920x1080", 1920, 1080 },
	{ "design_1600x900", 1600, 900 },
	{ "w2_1271x599", 1271, 599 },
	{ "short_1271x406", 1271, 406 },
	{ "phone_874x402", 874, 402 },
	{ "phone_667x375", 667, 375 },
}

local function holds(t, k)
	return t.H * k >= Fit.FLOOR * t.Lines - 1e-6
end
local function bottomOf(r)
	return r[2] + r[4]
end

for _, w in WINDOWS do
	local tag, k = w[1], math.min(w[2] / 1600, w[3] / 900)
	local L = Fit.Layout(k)
	local short = {}
	for _, t in Fit.Texts(L) do
		if not holds(t, k) then
			table.insert(short, ("%s %.1fpx"):format(t.Name, t.H * k))
		end
	end
	check(tag .. "_every_text_holds_a_13px_line", #short == 0, table.concat(short, ", "))

	-- the reference: which boxes it leaves short at this k
	local ref = Fit.Layout(100) -- at a huge scale nothing grows: the reference layout
	local refShort = 0
	for _, t in Fit.Texts(ref) do
		if not holds(t, k) then
			refShort += 1
		end
	end
	if k >= 1 then
		check(tag .. "_reference_holds", refShort == 0, refShort .. " short")
		-- desktop unchanged: the same layout as the reference, number for number
		local same = true
		local function same_(a, b, path)
			if type(a) == "table" then
				for key, v in a do
					if key ~= "k" and key ~= "Line" then
						same_(v, b[key], path .. "." .. tostring(key))
					end
				end
			elseif type(a) == "number" and math.abs(a - b) > 1e-6 then
				same = false
				print("  differs " .. path, a, b)
			elseif type(a) ~= "number" and a ~= b then
				same = false
				print("  differs " .. path, a, b)
			end
		end
		same_(L, ref, "L")
		check(tag .. "_layout_is_reference", same)
	else
		check(tag .. "_reference_short_red_before", refShort > 0, refShort .. " short")
	end

	-- the column under the enso: in order, clear of each other, on the paper
	local order = {
		{ "Subtitle", L.Subtitle },
		{ "FeatName", L.FeatName },
		{ "FeatRate", L.FeatRate },
		{ "Brush", L.Brush },
		{ "Block", L.RateRule },
		{ "Buttons", { 0, L.Buttons.Y, 0, L.Buttons.H } },
	}
	for i = 2, #order do
		local a, b = order[i - 1], order[i]
		check(
			tag .. "_column_" .. a[1] .. "_above_" .. b[1],
			bottomOf(a[2]) <= b[2][2],
			("%.1f > %.1f"):format(bottomOf(a[2]), b[2][2])
		)
	end
	check(tag .. "_tagline_above_enso", bottomOf(L.Tagline) <= 232 and bottomOf(L.Subtitle) <= 232)
	check(tag .. "_head_below_wordmark", L.Subtitle[2] >= 182 and L.Tagline[2] >= 182)
	check(tag .. "_rates_in_block", bottomOf(L.Rates) <= bottomOf(L.RateRule))
	check(tag .. "_pity_in_block", bottomOf(L.Pity[2].Card) <= bottomOf(L.RateRule))
	check(tag .. "_pity_rows_apart", bottomOf(L.Pity[1].Card) <= L.Pity[2].Title[2])
	check(
		tag .. "_buttons_on_paper",
		L.Buttons.Y + L.Buttons.H <= Fit.PAPER_BOTTOM,
		("%d > %d"):format(L.Buttons.Y + L.Buttons.H, Fit.PAPER_BOTTOM)
	)
	check(tag .. "_seal_bottom_kept", bottomOf(L.Timer) == bottomOf(Fit.Ref.Timer))
	check(tag .. "_ends_in_above_time", L.EndsIn.Y + L.EndsIn.H <= 1e-9 and L.TimerPad.Top > 0)

	-- the right column: packs, More, slips, tiles
	check(tag .. "_offer2_below_offer1", bottomOf(L.Offers[1]) <= L.Offers[2][2])
	check(tag .. "_more_below_offer2", bottomOf(L.Offers[2]) <= L.More[2])
	check(tag .. "_cord_spans_gap", L.Cords[2] == L.Offers[2][2] - bottomOf(L.Offers[1]))
	check(tag .. "_more_above_slips", bottomOf(L.More) <= L.Balance[2])
	check(tag .. "_slips_lower_band", L.Balance[2] >= 650 and L.Free[2] >= 650)
	check(tag .. "_slips_above_tiles", bottomOf(L.Balance) <= L.Tile.Y and bottomOf(L.Free) <= L.Tile.Y)
	check(tag .. "_tiles_on_canvas", L.Tile.Y + L.Tile.H <= Fit.CANVAS_H)
	local parts = L.OfferParts
	check(tag .. "_offer_rows_in_order", parts.Title[1] + parts.Title[2] <= parts.Luck[1] + 1e-9)
	check(tag .. "_offer_luck_above_row", parts.Luck[1] + parts.Luck[2] <= parts.Buy[1] + 1e-9)
	check(tag .. "_offer_rows_in_card", parts.Buy[1] + parts.Buy[2] <= 1 and parts.Price[1] + parts.Price[2] <= 1)
	check(
		tag .. "_more_rows_in_card",
		L.MoreParts.Caption[1] + L.MoreParts.Caption[2] <= L.MoreParts.Arrow[1] + 1e-9
			and L.MoreParts.Arrow[1] + L.MoreParts.Arrow[2] <= 1
	)
	local tile = L.Tile
	check(
		tag .. "_tile_rows_in_order",
		tile.Glyph[1] + tile.Glyph[2] <= tile.Label[1] + 1e-9
			and tile.Label[1] + tile.Label[2] <= tile.Cost[1] + 1e-9
			and tile.Cost[1] + tile.Cost[2] <= 1
	)
	check(tag .. "_featured_bottom_kept", bottomOf(L.Featured) == bottomOf(Fit.Ref.Featured))
end

-- Client/SummonScroll places the ruled boxes from SummonFit.Layout (not its own numbers), and Client/SidekickUi lays the
-- page out again at each scale before placing it (its fit() reads the DesignPosition SummonScroll sets).
do
	local page = fs.readFile(ROOT .. "/src/client/SummonScroll.luau")
	local sidekick = fs.readFile(ROOT .. "/src/client/SidekickUi.client.luau")
	check("scroll_requires_fit", page:find('require(shared:WaitForChild("SummonFit"))', 1, true) ~= nil)
	check("scroll_lays_out_from_fit", page:find("local L = SummonFit.Layout(k)", 1, true) ~= nil)
	check("scroll_exposes_fit", page:find("page.Fit = layout", 1, true) ~= nil)
	for _, name in
		{
			"Subtitle",
			"Tagline",
			"Kanji",
			"Timer",
			"FeatName",
			"FeatRate",
			"Brush",
			"RateRule",
			"Rates",
			"Balance",
			"Free",
			"More",
			"Featured",
		}
	do
		check("scroll_places_" .. name, page:find("L." .. name, 1, true) ~= nil)
	end
	-- the old fixed places are gone
	for _, old in
		{
			"place(tagline, 250, 200, 147, 20, true)",
			"place(subtitle, 67, 196, 220, 26, true)",
			"place(title_, 236, y, 104, 18, true)",
			"place(count, 340, y, 57, 18, true)",
			"place(featRate, 151, 490, 164, 27, true)",
			"place(timer, 306, 410, 90, 54, true)",
		}
	do
		check("scroll_no_fixed_" .. old:match("place%((%w+)"), page:find(old, 1, true) == nil)
	end
	local fit = sidekick:match("local function fit%(%)(.-)\nend") or ""
	local relayout = fit:find("page.Fit(canvas.ResponsiveScale.Scale)", 1, true)
	local placing = fit:find('GetAttribute("DesignPosition")', 1, true)
	check("sidekick_fit_relays_out_first", relayout ~= nil and placing ~= nil and relayout < placing)
end

print(("summon_fit_test: pass %d, fail %d"):format(pass, fail))
if fail > 0 then
	process.exit(1)
end
