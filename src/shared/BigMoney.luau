--!nonstrict
-- Exact whole amounts for Money and Gems past 2^53 (docs/BIG_MONEY_DESIGN.md, design doc 4.41 "Huge balances": a wider
-- format designed and brought to the owner before any save change). Pure: no Instances, no services.
--
-- A value is an immutable table: little-endian limbs in base 10^7 plus a sign. Every limb product stays below 2^53, so
-- each step is exact in a double. The save keeps a value as a decimal string (BigMoney.toString / BigMoney.parse).
-- Functions take a BigMoney, a whole number (any whole double, also past 2^53: it is converted exactly) or a decimal
-- string, and return a BigMoney unless named otherwise.
--
-- Rounding rules (owner decisions, docs/BIG_MONEY_DESIGN.md "Rounding"):
--   toNumber: the nearest double, ties to even (the value the leaderstat and the Gems attribute show).
--   scale(a, m): m is read to 6 decimals (round half up), then the product rounds toward zero (whole dollars only).
--
-- BigMoney.LIVE: false keeps every Money and Gems path on its old double arithmetic (nothing changes in game). True
-- routes MoneyService, the spend sites and the save through this module. Only the owner turns it on.
local BigMoney = {}

BigMoney.LIVE = false

local BASE = 10000000 -- 10^7
local BASE_DIGITS = 7
local MAX_STRING = 40 -- a decimal longer than this is refused (the 1e30 cap has 31 digits)
local TWO53 = 2 ^ 53
local SCALE_UNITS = 1000000 -- a multiplier is read to 6 decimals

local Big = {}
Big.__index = Big

local function make(limbs, neg)
	local n = #limbs
	while n > 0 and limbs[n] == 0 do
		limbs[n] = nil
		n -= 1
	end
	limbs.neg = n > 0 and neg == true
	return setmetatable(limbs, Big)
end

-- Magnitudes (arrays of limbs, no sign) --------------------------------------------------------------------------------

local function magCompare(a, b)
	if #a ~= #b then
		return #a < #b and -1 or 1
	end
	for i = #a, 1, -1 do
		if a[i] ~= b[i] then
			return a[i] < b[i] and -1 or 1
		end
	end
	return 0
end

local function magAdd(a, b)
	local out, carry = {}, 0
	for i = 1, math.max(#a, #b) do
		local t = (a[i] or 0) + (b[i] or 0) + carry
		if t >= BASE then
			out[i], carry = t - BASE, 1
		else
			out[i], carry = t, 0
		end
	end
	if carry > 0 then
		out[#out + 1] = carry
	end
	return out
end

-- a - b for a >= b
local function magSub(a, b)
	local out, borrow = {}, 0
	for i = 1, #a do
		local t = a[i] - (b[i] or 0) - borrow
		if t < 0 then
			out[i], borrow = t + BASE, 1
		else
			out[i], borrow = t, 0
		end
	end
	return out
end

-- a * d for a whole 0 <= d <= BASE
local function magMulSmall(a, d)
	local out, carry = {}, 0
	for i = 1, #a do
		local t = a[i] * d + carry -- < 10^14 + 10^7
		local low = t % BASE
		out[i] = low
		carry = (t - low) / BASE
	end
	while carry > 0 do
		local low = carry % BASE
		out[#out + 1] = low
		carry = (carry - low) / BASE
	end
	return out
end

-- floor(a / d) and the remainder, for a whole 1 <= d <= BASE
local function magDivSmall(a, d)
	local out, rem = {}, 0
	for i = #a, 1, -1 do
		local t = rem * BASE + a[i] -- < d * 10^7 <= 10^14
		rem = t % d
		out[i] = (t - rem) / d
	end
	return out, rem
end

local function magMul(a, b)
	local out = {}
	for i = 1, #a + #b do
		out[i] = 0
	end
	for i = 1, #a do
		local carry = 0
		local ai = a[i]
		for j = 1, #b do
			local t = out[i + j - 1] + ai * b[j] + carry -- < 10^7 + 10^14 + 10^7
			local low = t % BASE
			out[i + j - 1] = low
			carry = (t - low) / BASE
		end
		local k = i + #b
		while carry > 0 do
			local t = out[k] + carry
			local low = t % BASE
			out[k] = low
			carry = (t - low) / BASE
			k += 1
		end
	end
	return out
end

-- Whole 0 <= x < 2^53 as limbs
local function magFromSmall(x)
	local out = {}
	while x > 0 do
		local low = x % BASE
		out[#out + 1] = low
		x = (x - low) / BASE
	end
	return out
end

-- Value of limbs as a double by Horner: exact while the value is below 2^53 (every partial is at most the value).
local function magHorner(a)
	local v = 0
	for i = #a, 1, -1 do
		v = v * BASE + a[i]
	end
	return v
end

-- floor(a / 2^s) and whether anything nonzero was shifted out
local function magShiftRight(a, s)
	local sticky = false
	while s > 0 do
		local step = math.min(s, 20)
		local rem
		a, rem = magDivSmall(a, 2 ^ step)
		local n = #a
		while n > 0 and a[n] == 0 do
			a[n] = nil
			n -= 1
		end
		sticky = sticky or rem ~= 0
		s -= step
	end
	return a, sticky
end

local function magShiftLeft(a, s)
	while s > 0 do
		local step = math.min(s, 20)
		a = magMulSmall(a, 2 ^ step)
		s -= step
	end
	return a
end

local MAG_TWO53 = magFromSmall(TWO53 - 1) -- compared with <=: values up to 2^53 - 1 convert by Horner
local MAG_TWO54 = magMulSmall(magAdd(MAG_TWO53, { 1 }), 2)
local MAG_TWO53_EXACT = magAdd(MAG_TWO53, { 1 })

-- Constructors ---------------------------------------------------------------------------------------------------------

-- A BigMoney from a whole finite number (exact, also past 2^53), a decimal string ("-"? digits), or a BigMoney.
-- nil for anything else (a fraction, NaN, inf, junk text).
function BigMoney.from(x)
	if getmetatable(x) == Big then
		return x
	end
	if type(x) == "number" then
		if x ~= x or x == math.huge or x == -math.huge or x ~= math.floor(x) then
			return nil
		end
		local neg = x < 0
		local m = math.abs(x)
		if m < TWO53 then
			return make(magFromSmall(m), neg)
		end
		local mantissa, e = math.frexp(m) -- m = mantissa * 2^e, 0.5 <= mantissa < 1
		local whole = mantissa * TWO53 -- exact whole < 2^53
		return make(magShiftLeft(magFromSmall(whole), e - 53), neg)
	end
	if type(x) == "string" then
		return BigMoney.parse(x)
	end
	return nil
end

-- A BigMoney from a saved decimal string, or nil if it is not one ("-"? then 1 to 40 digits, nothing else).
function BigMoney.parse(s)
	if type(s) ~= "string" or #s > MAX_STRING then
		return nil
	end
	local sign, digits = string.match(s, "^(%-?)(%d+)$")
	if not digits then
		return nil
	end
	digits = string.match(digits, "^0*(%d-)$")
	local out = {}
	local i = #digits
	while i >= 1 do
		local from = math.max(1, i - BASE_DIGITS + 1)
		out[#out + 1] = tonumber(string.sub(digits, from, i))
		i = from - 1
	end
	return make(out, sign == "-")
end

local function big(x)
	local v = BigMoney.from(x)
	if v == nil then
		error("BigMoney: not a whole amount: " .. tostring(x), 3)
	end
	return v
end

BigMoney.ZERO = make({}, false)

function BigMoney.is(x)
	return getmetatable(x) == Big
end

-- Reading ----------------------------------------------------------------------------------------------------------------

-- Exact decimal text ("-" for a negative value), the form the save keeps.
function BigMoney.toString(a)
	a = big(a)
	local n = #a
	if n == 0 then
		return "0"
	end
	local parts = { (a.neg and "-" or "") .. string.format("%d", a[n]) }
	for i = n - 1, 1, -1 do
		parts[#parts + 1] = string.format("%07d", a[i])
	end
	return table.concat(parts)
end
Big.__tostring = BigMoney.toString

-- The nearest double, ties to even: exact below 2^53, and toNumber(from(x)) == x for every whole double x.
function BigMoney.toNumber(a)
	if type(a) == "number" then
		return a
	end
	a = big(a)
	local sign = a.neg and -1 or 1
	if magCompare(a, MAG_TWO53) <= 0 then
		return sign * magHorner(a)
	end
	-- q2 = floor(|a| / 2^s) with 2^53 <= q2 < 2^54: its low bit is the rounding bit, the rest the 53-bit result.
	local _, e = math.frexp(magHorner(a)) -- close to the bit length; corrected below
	local s = math.max(e - 54, 0)
	local q2, sticky
	for _ = 1, 4 do
		q2, sticky = magShiftRight(a, s)
		if magCompare(q2, MAG_TWO54) >= 0 then
			s += 1
		elseif magCompare(q2, MAG_TWO53_EXACT) < 0 then
			s -= 1
		else
			break
		end
	end
	local roundBit = q2[1] % 2 -- base 10^7 is even: the number's parity is its lowest limb's
	local q = magHorner((magDivSmall(q2, 2))) -- < 2^53: exact
	if roundBit == 1 and (sticky or q % 2 == 1) then
		q += 1
	end
	return sign * math.ldexp(q, s + 1)
end

-- Text with thousands separators, e.g. "9,007,199,254,740,993" (for an exact read-out; the HUD shows HudFormat text).
function BigMoney.commas(a)
	local s = BigMoney.toString(a)
	local sign, digits = string.match(s, "^(%-?)(%d+)$")
	local head = #digits % 3
	local groups = {}
	if head > 0 then
		groups[1] = string.sub(digits, 1, head)
	end
	for i = head + 1, #digits, 3 do
		groups[#groups + 1] = string.sub(digits, i, i + 2)
	end
	return sign .. table.concat(groups, ",")
end

-- Arithmetic -------------------------------------------------------------------------------------------------------------

function BigMoney.compare(a, b)
	a, b = big(a), big(b)
	if a.neg ~= b.neg then
		return a.neg and -1 or 1
	end
	local c = magCompare(a, b)
	return a.neg and -c or c
end

function BigMoney.eq(a, b)
	return BigMoney.compare(a, b) == 0
end

function BigMoney.lt(a, b)
	return BigMoney.compare(a, b) < 0
end

function BigMoney.le(a, b)
	return BigMoney.compare(a, b) <= 0
end

function BigMoney.isZero(a)
	return #big(a) == 0
end

function BigMoney.isNegative(a)
	return big(a).neg == true
end

local function signedAdd(a, aNeg, b, bNeg)
	if aNeg == bNeg then
		return make(magAdd(a, b), aNeg)
	end
	local c = magCompare(a, b)
	if c == 0 then
		return BigMoney.ZERO
	elseif c > 0 then
		return make(magSub(a, b), aNeg)
	end
	return make(magSub(b, a), bNeg)
end

function BigMoney.add(a, b)
	a, b = big(a), big(b)
	return signedAdd(a, a.neg, b, b.neg)
end

function BigMoney.sub(a, b)
	a, b = big(a), big(b)
	return signedAdd(a, a.neg, b, not b.neg)
end

function BigMoney.mul(a, b)
	a, b = big(a), big(b)
	return make(magMul(a, b), a.neg ~= b.neg)
end

function BigMoney.min(a, b)
	return BigMoney.compare(a, b) <= 0 and big(a) or big(b)
end

function BigMoney.max(a, b)
	return BigMoney.compare(a, b) >= 0 and big(a) or big(b)
end

-- a held inside [lo, hi]
function BigMoney.clamp(a, lo, hi)
	return BigMoney.min(BigMoney.max(a, lo), hi)
end

-- a times the multiplier m (a finite number, 0 <= m < 9e9), whole dollars: m is read to 6 decimals, half up (so 1.1,
-- 0.7 and 3 x 2.2 are the decimals they are written as, not their binary doubles), then the product rounds toward
-- zero. nil for a bad multiplier.
function BigMoney.scale(a, m)
	a = big(a)
	if type(m) ~= "number" or m ~= m or m < 0 or m * SCALE_UNITS >= TWO53 then
		return nil
	end
	local units = math.floor(m * SCALE_UNITS + 0.5)
	local product = magMul(a, magFromSmall(units))
	return make((magDivSmall(product, SCALE_UNITS)), a.neg)
end

return BigMoney
