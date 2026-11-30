-- Source checks no server scenario can make (Script.Source is not readable offline). Reads the sources as text.
--   U23 leftover (fa-econ2; design doc 6 "Odds format", MONETIZATION_SPEC character Details): Client/RollOptions writes
--     its odds through Shared/OddsFormat.Significant and keeps no formatter of its own (no math.log10, no percentText).
--   W2-02 (fa-econ2; WORLD2_SPEC "Undecided arrival"): every literal reply RebirthService.Rebirth can return is in
--     UiSpec.Rebirth.ButtonReplies (what the Rebirth button may show), or in NOT_ON_BUTTON with the reason it never shows.
-- Run from the repo root:  lune run tools/lune/reply_format_check       exit 1 on any failed check.
local fs = require("@lune/fs")
local process = require("@lune/process")

-- Replies the button never shows, each with its reason (checked below where the source can say so).
local NOT_ON_BUTTON = {
	["Max rebirth"] = "at the last rebirth the button is inactive and reads MAX (RacerUiController refreshRebirth)",
}

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
		print(("  PASS %s"):format(name))
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail and tostring(detail) or ""))
	end
end

local function read(path)
	return fs.readFile(path)
end

-- Code only: comments dropped, so a comment naming the old formatter does not count.
local function code(source)
	source = string.gsub(source, "%-%-%[(=*)%[.-%]%1%]", "")
	return (string.gsub(source, "%-%-[^\n]*", ""))
end

-- U23: the roll Details formatter ------------------------------------------------------------------------------------
local roll = code(read("src/client/RollOptions.luau"))
check(
	"roll_options_requires_odds_format",
	string.find(roll, "require%([^\n]-OddsFormat") ~= nil,
	"Client/RollOptions does not require Shared/OddsFormat"
)
check(
	"roll_options_uses_odds_format_significant",
	string.find(roll, "OddsFormat%.Significant%(") ~= nil,
	"no OddsFormat.Significant( call in Client/RollOptions"
)
check(
	"roll_options_no_own_formatter",
	string.find(roll, "math%.log10") == nil and string.find(roll, "function%s+percentText") == nil,
	("math.log10=%s percentText=%s"):format(
		tostring(string.find(roll, "math%.log10") ~= nil),
		tostring(string.find(roll, "function%s+percentText") ~= nil)
	)
)

-- W2-02: the rebirth replies against UiSpec.Rebirth.ButtonReplies -----------------------------------------------------
local service = code(read("src/server/RebirthService.luau"))
local body = string.match(service, "function RebirthService%.Rebirth%(.-\nend\n")
check("rebirth_function_found", body ~= nil, "function RebirthService.Rebirth not found")
local replies = {}
for literal, rest in string.gmatch(body or "", 'return%s+false%s*,%s*"([^"]*)"([^\n]*)') do
	-- "Reach " .. HudFormat.MoneyText(...) is ButtonReplies' "Reach %s"
	table.insert(replies, string.match(rest, "^%s*%.%.") and literal .. "%s" or literal)
end
check("rebirth_replies_found", #replies >= 6, ("%d literal replies"):format(#replies))

local spec = read("src/client/UiTest/UiSpec.luau")
local block = string.match(spec, "ButtonReplies%s*=%s*(%b{})")
check("button_replies_found", block ~= nil, "UiSpec ButtonReplies not found")
local allowed = {}
for literal in string.gmatch(block or "", '"([^"]*)"') do
	allowed[literal] = true
end
local missing = {}
for _, reply in replies do
	if not allowed[reply] and not NOT_ON_BUTTON[reply] then
		table.insert(missing, reply)
	end
end
check("rebirth_replies_in_button_replies", #missing == 0, "missing from ButtonReplies: " .. table.concat(missing, ", "))

-- NOT_ON_BUTTON's reason still holds: the client paints MAX at the last rebirth and keeps the button inactive there
local ui = code(read("src/client/RollToast/RacerUiController.luau"))
check(
	"rebirth_max_reply_never_on_button",
	string.find(ui, 'maxed and "MAX"', 1, true) ~= nil
		and string.find(ui, "eligible = not maxed and", 1, true) ~= nil
		and string.find(ui, "Active = active", 1, true) ~= nil,
	NOT_ON_BUTTON["Max rebirth"] .. ": not found in RacerUiController"
)

print(("[LUNE] reply_format_check pass=%d fail=%d"):format(pass, fail))
process.exit(fail == 0 and 0 or 1)
