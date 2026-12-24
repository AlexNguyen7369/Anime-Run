--!nonstrict
-- The Summon page's text boxes at the 13 px floor (owner ruling 2026-12-24 to docs/OWNER_QUESTIONS.md "Summon page small
-- text boxes at the 13 px floor"; docs/BUGS.md summon-scroll-text-floor; design doc 4.42 "Nothing under 13 px", 4.45
-- "Summon 1:1 reference"). The page is drawn in design px (1600 x 900) and shown at the canvas's ResponsiveScale k (0.666
-- at 1271 x 599, 0.447 on a 874 x 402 phone). A box whose text share is shorter than one 13 px line at k (13 / k design
-- px) grows until it holds one; the texts are unchanged, every other size stays the reference's, and a neighbour moves
-- only when a grown box would reach it. At k where every box already holds its line (desktop) this is the 1:1 layout.
-- Pure math, no Instances: Client/SummonScroll lays the page out with Layout(k), tools/lune/summon_fit_test judges it.
-- All values proposed.
local Fit = {}

Fit.FLOOR = 13 -- px (design doc 4.42)
Fit.PAPER_BOTTOM = 776 -- design px: the scroll's paper ends here (SummonScroll: paper y 101..776)
Fit.CANVAS_H = 900

-- The reference (the 1:1 layout, Client/SummonScroll as approved 2026-11-20): rects { x, y, w, h } in design px.
Fit.Ref = {
	Kanji = { 364, 116, 36, 72 }, -- two lines
	Subtitle = { 67, 196, 220, 26 },
	Tagline = { 250, 200, 147, 20 },
	Timer = { 306, 410, 90, 54 }, -- its bottom stays at the enso's lower right
	FeatName = { 65, 454, 332, 32 },
	FeatRate = { 151, 490, 164, 27 },
	Brush = { 68, 528, 328, 3 },
	Block = 542, -- the rates, the rule between and the pity counters start here
	BlockH = 132,
	Rates = { 67, 150 }, -- x, w
	RateRule = { 226, 2 },
	Pity = {
		Y = { 544, 620 },
		TitleX = 236,
		TitleW = 104,
		CountX = 340,
		CountW = 57,
		H = 18,
		CardGap = 8,
		CardW = 161,
		CardH = 8,
	},
	Buttons = { Y = 700, H = 50 },
	Seal = 26, -- Details' red seal (DojoScroll.PaperButton), its kanji 0.8 of it
	Offer = { X = 1394, W = 189, Y = { 118, 227 }, H = 95, Cord = { 30, 14 } },
	More = { 1394, 336, 189, 79 },
	MoreCord = 16,
	Balance = { 1423, 655, 146, 44 },
	BalancePad = 8, -- top and bottom
	Free = { 1250, 655, 160, 44 },
	Tiles = { Y = 736, W = 148, H = 130 },
	Featured = { 758, 549, 240, 44 },
	Rarity = 27, -- the stage's Rarity labels (template)
}
-- Text shares of a box (the part of its height the text gets).
Fit.Share = {
	Pill = 0.68, -- DojoScroll.Pill: 0.16 padding top and bottom
	Paper = 0.66, -- DojoScroll.PaperButton's label
	Seal = 0.8,
	Unit = 0.8, -- the balance's "gems", of the slip's padded height
	Free = 0.6, -- the free summon slip: 0.2 padding top and bottom
	Featured = 0.72, -- 0.14 padding top and bottom
}

-- Design px one 13 px line takes at k.
function Fit.Line(k)
	return Fit.FLOOR / k
end

-- A box of ref px whose share holds `lines` lines at k: the ref, or the least whole px that holds them.
local function grow(ref, k, share, lines)
	local need = (lines or 1) * Fit.FLOOR / k / (share or 1)
	if ref >= need - 1e-9 then
		return ref
	end
	return math.ceil(need - 1e-9)
end
-- A height in px (not whole) that holds one line at k: the ref or the line.
local function atLeast(ref, k)
	return math.max(ref, Fit.FLOOR / k)
end

local function rect(x, y, w, h)
	return { x, y, w, h }
end

-- The layout at scale k. Rects are { x, y, w, h } in design px (whole px for what SummonScroll places by offset); inner
-- parts are shares (UDim scale) of their box.
function Fit.Layout(k)
	local R = Fit.Ref
	local L = { k = k, Line = Fit.Line(k) }

	-- Head: the kanji (two lines), the banner name and the tagline grow about their centres (the enso is far below).
	local kanji = R.Kanji
	L.Kanji = rect(kanji[1], kanji[2], kanji[3], grow(kanji[4], k, 1, 2))
	for _, name in { "Subtitle", "Tagline" } do
		local r = R[name]
		local h = grow(r[4], k)
		L[name] = rect(r[1], r[2] - math.floor((h - r[4]) / 2), r[3], h)
	end

	-- The red seal: "Ends in" over the time. The reference's parts in px (of its 54): a top margin, Ends in, a gap, the
	-- time's padded box, the bottom padding. Each text part grows to a line; the seal grows upward (its bottom kept).
	local t = R.Timer
	local timeRef = 0.54 * t[4]
	local endsRef = 0.64 * timeRef
	local gapRef = 0.68 * timeRef - endsRef
	local topRef = 0.4 * t[4] - gapRef - endsRef
	local bottomRef = 0.06 * t[4]
	local timeH, endsH = atLeast(timeRef, k), atLeast(endsRef, k)
	local sealH = math.max(t[4], math.ceil(topRef + endsH + gapRef + timeH + bottomRef - 1e-9))
	L.Timer = rect(t[1], t[2] + t[4] - sealH, t[3], sealH)
	L.TimerPad = { Top = (sealH - bottomRef - timeH) / sealH, Bottom = bottomRef / sealH }
	-- EndsIn is placed in the time's padded box (UIPadding moves children): above it, as tall as endsH.
	L.EndsIn = { Y = -(gapRef + endsH) / timeH, H = endsH / timeH }
	L.TimeH, L.EndsH = timeH, endsH

	-- The column under the enso, top to bottom: the name, the rate pill, the brush rule, the rates and pity counters,
	-- the three paper buttons. Each keeps its reference y unless the one above, grown, reaches it (then it sits MIN_GAP
	-- below that one).
	local f = R.FeatName
	L.FeatName = rect(f[1], f[2], f[3], grow(f[4], k))
	local bottom = f[2] + L.FeatName[4]
	local p = R.FeatRate
	local pillH = grow(p[4], k, Fit.Share.Pill)
	local pillY = math.max(p[2], bottom + 4)
	L.FeatRate = rect(p[1], pillY, p[3], pillH)
	bottom = pillY + pillH
	local b = R.Brush
	local brushY = math.max(b[2], bottom + 4)
	L.Brush = rect(b[1], brushY, b[3], b[4])
	bottom = brushY + b[4]
	local blockY = math.max(R.Block, bottom + 4)
	-- The rates: five rows, each as tall as a line at least, the reference's 2.64 px between rows.
	local rowRef, pitchRef = 0.18 * R.BlockH, R.BlockH / 5
	local rowH = atLeast(rowRef, k)
	local pitch = math.max(pitchRef, rowH + (pitchRef - rowRef))
	local ratesH = math.ceil(5 * pitch - 1e-9)
	L.RateRow = { Pitch = pitch / ratesH, H = rowH / ratesH, Px = rowH }
	-- The pity counters: title and count a line tall at least, the bar 8 below, the second counter at its reference
	-- offset or 8 below the first bar.
	local pity = R.Pity
	local pityH = grow(pity.H, k)
	local first = pity.Y[1] - R.Block
	local second = math.max(pity.Y[2] - R.Block, first + pityH + pity.CardGap + pity.CardH + 8)
	local pityEnd = second + pityH + pity.CardGap + pity.CardH
	local blockH = math.max(R.BlockH, ratesH, pityEnd)
	L.Rates = rect(R.Rates[1], blockY, R.Rates[2], ratesH)
	L.RateRule = rect(R.RateRule[1], blockY, R.RateRule[2], blockH)
	L.Pity = {}
	for i, offset in { first, second } do
		local y = blockY + offset
		L.Pity[i] = {
			Title = rect(pity.TitleX, y, pity.TitleW, pityH),
			Count = rect(pity.CountX, y, pity.CountW, pityH),
			Card = rect(pity.TitleX, y + pityH + pity.CardGap, pity.CardW, pity.CardH),
		}
	end
	bottom = blockY + blockH
	local buttonH = grow(R.Buttons.H, k, Fit.Share.Paper)
	L.Buttons = { Y = math.max(R.Buttons.Y, bottom + 8), H = buttonH }
	L.Seal = grow(R.Seal, k, Fit.Share.Seal)

	-- The gem packs hang on one cord: each card's rows (title, luck, then the price beside the Buy pill) a line tall at
	-- least; a grown card pushes the next one (and More) down, and the cord between them is as long as the gap.
	local o = R.Offer
	local H0 = o.H
	local top, titleH, luckH = 0.04 * H0, atLeast(0.3 * H0, k), atLeast(0.24 * H0, k)
	local rowTop = top + titleH + luckH + 0.04 * H0
	local buyH, priceH = math.max(0.28 * H0, Fit.FLOOR / k / Fit.Share.Pill), atLeast(0.26 * H0, k)
	local priceTop = rowTop + 0.02 * H0
	local offerH = math.max(H0, math.ceil(math.max(rowTop + buyH, priceTop + priceH) + 0.1 * H0 - 1e-9))
	L.OfferParts = {
		Title = { top / offerH, titleH / offerH },
		Luck = { (top + titleH) / offerH, luckH / offerH },
		Price = { priceTop / offerH, priceH / offerH },
		Buy = { rowTop / offerH, buyH / offerH },
	}
	L.Offers, L.Cords = {}, {}
	local above = nil
	for i, y in o.Y do
		local at = above and math.max(y, above + o.Cord[2]) or y
		L.Offers[i] = rect(o.X, at, o.W, offerH)
		L.Cords[i] = above and at - above or o.Cord[1]
		above = at + offerH
	end
	local m = R.More
	local capTop, capH = 0.06 * m[4], atLeast(0.38 * m[4], k)
	local arrowTop = math.max(0.52 * m[4], capTop + capH + (0.52 - 0.44) * m[4])
	local arrowH = math.max(0.34 * m[4], Fit.FLOOR / k / Fit.Share.Pill)
	local moreH = math.max(m[4], math.ceil(arrowTop + arrowH + 0.14 * m[4] - 1e-9))
	local moreY = math.max(m[2], above + o.Cord[2])
	L.More = rect(m[1], moreY, m[3], moreH)
	L.MoreCord = R.MoreCord + (moreY - m[2]) - (above - (o.Y[2] + H0))
	L.MoreParts = { Caption = { capTop / moreH, capH / moreH }, Arrow = { arrowTop / moreH, arrowH / moreH } }

	-- The balance and free summon slips grow downward (they stay in the lower band, y >= 650, that follows the screen's
	-- height); the summon tiles under them keep their y.
	local bal = R.Balance
	local pad = 2 * R.BalancePad
	local inside = math.max(bal[4] - pad, Fit.FLOOR / k, Fit.FLOOR / k / Fit.Share.Unit)
	L.Balance = rect(bal[1], bal[2], bal[3], math.max(bal[4], math.ceil(pad + inside - 1e-9)))
	local fr = R.Free
	L.Free = rect(fr[1], fr[2], fr[3], grow(fr[4], k, Fit.Share.Free))

	-- A summon tile: glyph, label and cost rows at their reference px, the label and cost a line tall at least; a grown
	-- row pushes the ones under it, and the tile grows downward.
	local T = R.Tiles
	local labelTop, labelH = 0.475 * T.H, atLeast(0.23 * T.H, k)
	local costTop = math.max(0.725 * T.H, labelTop + labelH + (0.725 - 0.705) * T.H)
	local costH = atLeast(0.17 * T.H, k)
	local tileH = math.max(T.H, math.ceil(costTop + costH + (1 - 0.895) * T.H - 1e-9))
	L.Tile = {
		Y = T.Y,
		H = tileH,
		Grown = tileH ~= T.H or labelH ~= 0.23 * T.H or costH ~= 0.17 * T.H,
		Glyph = { 0.03 * T.H / tileH, 0.43 * T.H / tileH },
		Label = { labelTop / tileH, labelH / tileH },
		Cost = { costTop / tileH, costH / tileH },
		Seams = { (labelTop - 0.01 * T.H) / tileH, (costTop - 0.015 * T.H) / tileH },
	}
	L.CostPx, L.LabelPx = costH, labelH

	-- The stage: "Featured!" grows upward (its bottom stays above the Mythic's name); the Rarity labels grow downward.
	local fe = R.Featured
	local featuredH = grow(fe[4], k, Fit.Share.Featured)
	L.Featured = rect(fe[1], fe[2] + fe[4] - featuredH, fe[3], featuredH)
	L.RarityH = grow(R.Rarity, k)
	return L
end

-- Every text the layout places, with the design px its text gets and its lines: { Name, H, Lines }. One 13 px line at k
-- needs H * k >= 13 * Lines (what tools/lune/summon_fit_test judges).
function Fit.Texts(L)
	local S = Fit.Share
	local out = {}
	local function add(name, h, lines)
		table.insert(out, { Name = name, H = h, Lines = lines or 1 })
	end
	add("Kanji", L.Kanji[4], 2)
	add("Subtitle", L.Subtitle[4])
	add("Tagline", L.Tagline[4])
	add("Timer", L.TimeH)
	add("EndsIn", L.EndsH)
	add("FeatName", L.FeatName[4])
	add("FeatRate", L.FeatRate[4] * S.Pill)
	add("RateName", L.RateRow.Px)
	add("RateValue", L.RateRow.Px)
	for i, row in L.Pity do
		add("Pity" .. i, row.Title[4])
		add("PityCount" .. i, row.Count[4])
	end
	add("PaperLabel", L.Buttons.H * S.Paper)
	add("SealKanji", L.Seal * S.Seal)
	for i, offer in L.Offers do
		local h = offer[4]
		add("Offer" .. i .. "Title", L.OfferParts.Title[2] * h)
		add("Offer" .. i .. "Luck", L.OfferParts.Luck[2] * h)
		add("Offer" .. i .. "Price", L.OfferParts.Price[2] * h)
		add("Offer" .. i .. "BuyPill", L.OfferParts.Buy[2] * h * S.Pill)
	end
	add("MoreCaption", L.MoreParts.Caption[2] * L.More[4])
	add("ArrowPill", L.MoreParts.Arrow[2] * L.More[4] * S.Pill)
	local inside = L.Balance[4] - 2 * Fit.Ref.BalancePad
	add("Balance", inside)
	add("BalanceUnit", inside * S.Unit)
	add("AutoFuse", L.Free[4] * S.Free)
	add("TileGlyph", L.Tile.Glyph[2] * L.Tile.H)
	add("TileLabel", L.Tile.Label[2] * L.Tile.H)
	add("TileCost", L.Tile.Cost[2] * L.Tile.H)
	add("Featured", L.Featured[4] * S.Featured)
	add("Rarity", L.RarityH)
	return out
end

return Fit
