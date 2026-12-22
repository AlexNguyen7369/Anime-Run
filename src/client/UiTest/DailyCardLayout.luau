--!nonstrict
-- ui_daily_cards' layout judgement of the seven Daily reward cards. Pure, no Instances: UiContracts passes the cards'
-- absolute rects and tools/lune/daily_cards_layout_test proves it offline against BoostDailyUi's own placeDaily and a
-- model of the retired phone layout.
--
-- Design doc 4.46 "Daily rewards" and HUD_LAYOUT_SPEC section 6 (owner 2026-12-22): the Daily panel has one layout on
-- every screen, the desktop one: Days 1 to 6 in three columns of two rows, Day 7 as a fourth column. Phones and short
-- windows included; there is no Day-7-below-the-grid phone layout. So no check here depends on the viewport.
local DailyCardLayout = {}

local function rectText(r)
	return ("(%d,%d %dx%d)"):format(r.X, r.Y, r.W, r.H)
end

-- rects[day] = { X, Y, W, H } in screen px (AbsolutePosition / AbsoluteSize) for days 1..7; tol: UiSpec.Tolerance.
-- Returns a list of { Name, Ok, Got, Want }, always the same names in the same order.
function DailyCardLayout.Judge(rects, tol)
	local out = {}
	local function add(name, ok, got, want)
		table.insert(out, { Name = name, Ok = ok == true, Got = got, Want = want })
	end
	local function sameLine(a, b)
		return math.abs(a.Y - b.Y) <= tol
	end
	local function near(a, b)
		return math.abs(a - b) <= tol
	end
	local d = rects
	local function pair(a, b)
		return ("Day%d %s, Day%d %s"):format(a, rectText(d[a]), b, rectText(d[b]))
	end
	-- Days 1-3 the first row, three columns (left to right), on every screen
	add("daily_live_first_row", sameLine(d[1], d[2]), pair(1, 2), "Day 1 and Day 2 on one row")
	add(
		"daily_live_columns",
		sameLine(d[1], d[3]) and d[1].X < d[2].X and d[2].X < d[3].X,
		pair(1, 3),
		"Days 1, 2, 3 on one row, left to right (three columns, phones included)"
	)
	-- Days 4-6 the second row, under Days 1-3 column by column
	local secondRow = sameLine(d[4], d[5]) and sameLine(d[4], d[6]) and d[4].Y >= d[1].Y + d[1].H - tol
	for day = 4, 6 do
		secondRow = secondRow and near(d[day].X, d[day - 3].X)
	end
	add("daily_live_second_row", secondRow, pair(4, 6), "Days 4, 5, 6 on one row under Days 1, 2, 3")
	-- Day 7 the fourth column: right of the grid, from the top of row one to the bottom of row two, taller than a day
	add(
		"daily_desktop_featured_beside_grid",
		d[7].X >= d[3].X + d[3].W - tol,
		pair(3, 7),
		"Day 7 right of Day 3 (the fourth column)"
	)
	add(
		"daily_desktop_featured_full_height",
		near(d[7].Y, d[1].Y) and near(d[7].Y + d[7].H, d[4].Y + d[4].H),
		("%s, Day4 %s"):format(pair(1, 7), rectText(d[4])),
		"Day 7 from Day 1's top to Day 4's bottom"
	)
	add("daily_desktop_featured_larger", d[7].H > d[1].H, pair(1, 7), "Day 7 taller than Day 1")
	return out
end

return DailyCardLayout
