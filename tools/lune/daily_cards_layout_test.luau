--!nonstrict
-- Offline test of UiTest/DailyCardLayout, ui_daily_cards' card layout judgement (design doc 4.46 "Daily rewards" and
-- HUD_LAYOUT_SPEC section 6, owner 2026-12-22: one layout on every screen, Days 1-6 in three columns, Day 7 the fourth;
-- no phone layout). It runs BoostDailyUi's own placeDaily (its source cut from Client/BoostDailyUi.client.luau and run
-- with stand-in Instances) at the desktop frame and at the phone frame Studio W1 1271x406 takes, and a model of the
-- retired phone layout (BoostDailyUi before cd733fd4: two columns, Day 7 two wide below three rows).
-- Red first: the judgement fails on the retired phone layout and the retired phone checks (daily_live_columns expecting
-- false, daily_phone_day7_below_grid) fail on the real phone layout, as World 1 Studio reported; the judgement passes on
-- the real layout at every size.
-- Run from the repo root: `lune run tools/lune/daily_cards_layout_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd
local J = luau.load(fs.readFile(ROOT .. "/src/client/UiTest/DailyCardLayout.luau"), { debugName = "DailyCardLayout" })()

local TOL = 2 -- UiSpec.Tolerance
local DAYS = 7 -- DailyLoginConfig.Rewards

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("FAIL %s %s"):format(name, detail or ""))
	end
end

-- The numbers placeDaily reads, from their sources (AnimeSkin.Units, IndexAnimeStyle FRAME), not copied here.
local skin = fs.readFile(ROOT .. "/src/client/AnimeSkin.luau")
local unitsBlock = skin:match("Skin%.Units = (%b{})")
assert(unitsBlock, "AnimeSkin.Units not found")
local function unit(name)
	local v = unitsBlock:match("\n%s*" .. name .. " = (%d+),")
	assert(v, "AnimeSkin.Units." .. name .. " not found")
	return tonumber(v)
end
local frameBlock = fs.readFile(ROOT .. "/src/client/IndexAnimeStyle.luau"):match("local FRAME = (%b{})")
assert(frameBlock, "IndexAnimeStyle FRAME not found")
local function frame(name)
	return tonumber(frameBlock:match("[%s{]" .. name .. " = (%d+)"))
end
local Units = {
	Gap = unit("Gap"),
	Button = unit("Button"),
	Left = unit("Left"),
	Top = unit("Top"),
	PhoneTop = unit("PhoneTop"),
	Bottom = unit("Bottom"),
	Pad = unit("Pad"),
	Inner = unit("Inner"),
}

-- placeDaily's own source, cut from the client script
local daily = fs.readFile(ROOT .. "/src/client/BoostDailyUi.client.luau")
local first = daily:find("local function placeDaily(rect)", 1, true)
local last = daily:find("anime.OnDaily = placeDaily", 1, true)
assert(first and last, "placeDaily not found in BoostDailyUi.client.luau")
local placeSource = daily:sub(first, last - 1) .. "\nreturn placeDaily\n"

-- Stand-ins: UDim2 as plain records; an Instance-like table with FindFirstChild over named children.
local UDim2 = {}
function UDim2.new(xs, xo, ys, yo)
	return { XS = xs or 0, XO = xo or 0, YS = ys or 0, YO = yo or 0 }
end
function UDim2.fromOffset(x, y)
	return UDim2.new(0, x, 0, y)
end
local function node(name, children)
	local n = { Name = name, Children = children or {} }
	function n:FindFirstChild(child)
		return self.Children[child]
	end
	return n
end

-- Run the real placeDaily at frame units (w, h) and content top `top`, drawn at k px per unit (QuestAnimeStyle's
-- controller.Rect). Returns the seven cards' rects in screen px relative to the content area.
local function runPlaceDaily(w, h, top, k)
	local cards = {}
	for day = 1, DAYS do
		cards["Day" .. day] = node("Day" .. day)
	end
	local area = node("RewardCards", cards)
	local content = node("Content", { RewardCards = area, Claim = node("Claim") })
	local function px(x)
		return math.floor(x * k + 0.5)
	end
	local anime = {
		px = px,
		at = function(x, y)
			return UDim2.fromOffset(px(x), px(y))
		end,
		Role = function() end,
	}
	local gridW, gridH = w - 2 * Units.Left, h - top - Units.Bottom
	local rect =
		{ X = px(Units.Left), Y = px(top), W = px(gridW), H = px(gridH), k = k, Units = { W = gridW, H = gridH } }
	local env = setmetatable({
		content = content,
		anime = anime,
		AnimeSkin = { Units = Units },
		dailyConfig = { Rewards = table.create(DAYS, {}) },
		placeCard = function() end,
		UDim2 = UDim2,
	}, { __index = getfenv and getfenv() or _G })
	local placeDaily = luau.load(placeSource, { debugName = "placeDaily", environment = env })()
	placeDaily(rect)
	local rects = {}
	for day = 1, DAYS do
		local c = cards["Day" .. day]
		assert(c.Position and c.Size, "placeDaily did not place Day" .. day)
		assert(c.Position.XS == 0 and c.Size.XS == 0, "Day" .. day .. " uses Scale; the stand-in reads offsets only")
		rects[day] = { X = c.Position.XO, Y = c.Position.YO, W = c.Size.XO, H = c.Size.YO }
	end
	return rects
end

-- The retired phone layout (BoostDailyUi before cd733fd4, AnimeSkin.Compact()): two columns, Days 1-6 in three rows of
-- 97, Day 7 two columns wide and 120 tall below them, area 538 px wide.
local function retiredPhone()
	local W, gap, cardH, featuredH = 538, 12, 97, 120
	local colW = (W - gap) / 2
	local rects = {}
	for day = 1, DAYS - 1 do
		local i = day - 1
		rects[day] = { X = (i % 2) * (colW + gap), Y = math.floor(i / 2) * (cardH + gap), W = colW, H = cardH }
	end
	rects[DAYS] = { X = 0, Y = 3 * (cardH + gap), W = W, H = featuredH }
	return rects
end

local function judge(rects)
	local by = {}
	for _, c in J.Judge(rects, TOL) do
		by[c.Name] = c
	end
	return by
end
local NAMES = {
	"daily_live_first_row",
	"daily_live_columns",
	"daily_live_second_row",
	"daily_desktop_featured_beside_grid",
	"daily_desktop_featured_full_height",
	"daily_desktop_featured_larger",
}
local function allPass(label, rects)
	local by = judge(rects)
	for _, name in NAMES do
		local c = by[name]
		check(label .. "_" .. name, c ~= nil and c.Ok, c and (c.Got .. " | want " .. c.Want) or "missing")
	end
end
local function fails(label, rects, name)
	local c = judge(rects)[name]
	check(label .. "_" .. name .. "_fails", c ~= nil and not c.Ok, c and c.Got or "missing")
end

-- The judgement always names the same checks, and no retired phone check
local names = {}
for _, c in J.Judge(retiredPhone(), TOL) do
	table.insert(names, c.Name)
end
check("judge_names", table.concat(names, ",") == table.concat(NAMES, ","), table.concat(names, ","))

-- Green: the real placeDaily at the desktop frame and at the phone frame (W1 Studio 1271x406 is a phone viewport, so
-- QuestAnimeStyle hands placeDaily the phone frame), at several px scales
local W, H, PW, PH = frame("W"), frame("H"), frame("PhoneW"), frame("PhoneH")
local layouts = {
	desktop_k1 = runPlaceDaily(W, H, Units.Top, 1),
	desktop_k07 = runPlaceDaily(W, H, Units.Top, 0.7),
	phone_k1 = runPlaceDaily(PW, PH, Units.PhoneTop, 1),
	phone_k09 = runPlaceDaily(PW, PH, Units.PhoneTop, 0.9),
	phone_k06 = runPlaceDaily(PW, PH, Units.PhoneTop, 0.6),
}
for label, rects in layouts do
	allPass("real_" .. label, rects)
end

-- Red: the new judgement on the retired phone layout
local old = retiredPhone()
fails("retired_phone", old, "daily_live_columns")
fails("retired_phone", old, "daily_live_second_row")
fails("retired_phone", old, "daily_desktop_featured_beside_grid")
fails("retired_phone", old, "daily_desktop_featured_full_height")

-- Red: the retired phone checks on the real phone layout (Studio W1 1271x406: daily_live_columns true, limit false;
-- daily_phone_day7_below_grid false, limit true)
local function sameLine(a, b)
	return math.abs(a.Y - b.Y) <= TOL
end
for _, label in { "phone_k1", "phone_k09", "phone_k06" } do
	local r = layouts[label]
	check("retired_columns_check_red_on_real_" .. label, sameLine(r[1], r[3]) ~= false)
	check("retired_day7_below_check_red_on_real_" .. label, (r[7].Y >= r[6].Y + r[6].H - TOL) ~= true)
end
-- and the retired checks did pass on the retired layout (the model is the layout they were written for)
check("retired_checks_green_on_retired_layout", not sameLine(old[1], old[3]) and old[7].Y >= old[6].Y + old[6].H - TOL)

-- Mutations of the real layout, each must fail its check
local function mutate(rects, f)
	local copy = {}
	for day, r in rects do
		copy[day] = { X = r.X, Y = r.Y, W = r.W, H = r.H }
	end
	f(copy)
	return copy
end
local base = layouts.phone_k1
fails(
	"day3_dropped_a_row",
	mutate(base, function(r)
		r[3].Y += r[1].H + 12
	end),
	"daily_live_columns"
)
fails(
	"day2_day3_swapped",
	mutate(base, function(r)
		r[2].X, r[3].X = r[3].X, r[2].X
	end),
	"daily_live_columns"
)
fails(
	"day5_shifted_column",
	mutate(base, function(r)
		r[5].X += 20
	end),
	"daily_live_second_row"
)
fails(
	"day7_over_day3",
	mutate(base, function(r)
		r[7].X = r[3].X
	end),
	"daily_desktop_featured_beside_grid"
)
fails(
	"day7_one_row_tall",
	mutate(base, function(r)
		r[7].H = r[1].H
	end),
	"daily_desktop_featured_full_height"
)
fails(
	"day7_one_row_tall",
	mutate(base, function(r)
		r[7].H = r[1].H
	end),
	"daily_desktop_featured_larger"
)
fails(
	"day7_below_grid",
	mutate(base, function(r)
		r[7].Y = r[4].Y + r[4].H + 12
	end),
	"daily_desktop_featured_full_height"
)

print(("daily_cards_layout_test: pass=%d fail=%d"):format(pass, fail))
process.exit(fail == 0 and 0 or 1)
