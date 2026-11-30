--!nonstrict
-- The one percent formatter for listed odds (docs/GAME_DESIGN_REQUIREMENTS.md 6 "Odds format", U23, owner 2026-11-30):
-- every surface that lists an outcome's odds (the Sidekick Details dialog, the summon page's rates, the Featured
-- Banner) writes it through here at Details' precision, so one outcome reads the same text everywhere. A list is
-- rounded by largest remainder so its shown numbers sum to exactly 100% (docs/SIDEKICK_SPEC.md "Panels"). Display only:
-- the server decides the odds.
local OddsFormat = {}

OddsFormat.UNITS = 10000 -- display steps per percent (4 decimals)
local UNITS = OddsFormat.UNITS

-- Display shares of `values` (percents summing to 100) in steps of 1/UNITS %, by largest remainder, so the shown numbers
-- sum to exactly 100% (SIDEKICK_SPEC "Panels", owner 2026-11-20). Returns integer step counts, same keys.
function OddsFormat.Shares(values)
	local total, out, order, used = 0, {}, {}, 0
	for key, value in values do
		total += value
		table.insert(order, key)
	end
	if total <= 0 then
		for key in values do
			out[key] = 0
		end
		return out
	end
	local frac = {}
	for _, key in order do
		local exact = values[key] / total * 100 * UNITS
		out[key] = math.floor(exact + 1e-7)
		frac[key] = exact - out[key]
		used += out[key]
	end
	table.sort(order, function(a, b)
		if frac[a] ~= frac[b] then
			return frac[a] > frac[b]
		end
		return tostring(a) < tostring(b)
	end)
	for i = 1, 100 * UNITS - used do
		local key = order[(i - 1) % #order + 1]
		out[key] += 1
	end
	return out
end

-- The shares of a list of { Row = SidekickConfig row, Odds = percent } items, by Row.Id.
function OddsFormat.ListSteps(list)
	local values = {}
	for _, item in list do
		values[item.Row.Id] = item.Odds or 0
	end
	return OddsFormat.Shares(values)
end

-- A step count as a percent: up to 4 decimals, at least 2 ("24.4997%", "12.00%", "0.001%").
function OddsFormat.Text(steps)
	local s = string.format("%.4f", (steps or 0) / UNITS)
	s = string.gsub(s, "0+$", "")
	local decimals = #(string.match(s, "%.(%d*)$") or "")
	return s .. string.rep("0", math.max(0, 2 - decimals)) .. "%"
end

-- A percent (0..100) at the same precision: rounded to the nearest step. A share already in steps (Shares / UNITS)
-- reads exactly as Text gives it.
function OddsFormat.Percent(odds)
	return OddsFormat.Text(math.floor((odds or 0) * UNITS + 0.5))
end

-- A percent with 3 significant digits in plain decimals, however small ("33.3%", "0.500%", "0.0000000301%"); 0 or
-- less reads "0%". The character roll Details (Client/RollOptions: roll view, luck Shop cards; MONETIZATION_SPEC) writes
-- every outcome through this: rare characters' odds go far below Text's 4 decimals and would read "0.00%" there.
function OddsFormat.Significant(percent)
	if percent <= 0 then
		return "0%"
	end
	local decimals = math.max(0, 2 - math.floor(math.log10(percent)))
	return string.format("%." .. decimals .. "f%%", percent)
end

return OddsFormat
