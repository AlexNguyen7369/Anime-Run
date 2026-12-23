--!nonstrict
-- Offline test of Client/AdminChat (docs/ADMIN_COMMANDS_SPEC.md; Server/AdminService, Remotes.AdminMessage): each line
-- of the server's reply is one system message in RBXSystem, prefixed [Admin], with &, < and > escaped so a reply that
-- echoes a typed name or argument cannot inject rich text. A non-string or empty payload shows nothing. Under legacy
-- chat (or with no RBXSystem channel) the reply is printed instead. Controls: plain text passes through unchanged.
-- AdminChat runs with stubbed services and a fake remote.
-- Run from the repo root: `lune run tools/lune/admin_chat_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd
local SOURCE = fs.readFile(ROOT .. "/src/client/AdminChat.client.luau")

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail ~= nil and tostring(detail) or ""))
	end
end

local Enum = { ChatVersion = { TextChatService = "TextChatService", LegacyChatService = "LegacyChatService" } }

-- One AdminChat per case. version: the ChatVersion; channel: whether TextChannels.RBXSystem exists.
local function load(version, channel)
	local handlers = {}
	local remote = { OnClientEvent = {
		Connect = function(_, fn)
			table.insert(handlers, fn)
		end,
	} }
	local shown, printed = {}, {}
	local system = {
		DisplaySystemMessage = function(_, text)
			table.insert(shown, text)
		end,
	}
	local channels = {
		FindFirstChild = function(_, n)
			return channel and n == "RBXSystem" and system or nil
		end,
	}
	local chat = {
		ChatVersion = version,
		FindFirstChild = function(_, n)
			return n == "TextChannels" and channels or nil
		end,
	}
	local replicated = {
		WaitForChild = function(_, n)
			assert(n == "Remotes", n)
			return {
				WaitForChild = function(_, m)
					assert(m == "AdminMessage", m)
					return remote
				end,
			}
		end,
	}
	local services = { ReplicatedStorage = replicated, TextChatService = chat }
	local env = setmetatable({
		game = {
			GetService = function(_, n)
				return services[n]
			end,
		},
		Enum = Enum,
		print = function(text)
			table.insert(printed, text)
		end,
	}, { __index = _G })
	luau.load(SOURCE, { debugName = "AdminChat", environment = env })()
	local function fire(message)
		for _, fn in handlers do
			fn(message)
		end
	end
	return fire, shown, printed
end

do
	local fire, shown, printed = load(Enum.ChatVersion.TextChatService, true)
	fire("Gave 500 Money to Ann")
	check("plain_one_message", #shown == 1, #shown)
	check(
		"plain_prefixed_admin",
		shown[1] ~= nil and string.find(shown[1], "[Admin]", 1, true) == 1 + #'<font color="#FFD54A">' and true or false,
		shown[1]
	)
	check(
		"plain_text_unchanged",
		shown[1] ~= nil and string.sub(shown[1], -#"Gave 500 Money to Ann") == "Gave 500 Money to Ann",
		shown[1]
	)

	-- rich text in a reply (a typed player name or argument echoed back) is escaped, never rendered
	table.clear(shown)
	fire('No player <font size="80">x</font> & co')
	local text = shown[1] or ""
	local body = string.gsub(text, '^<font color="#FFD54A">%[Admin%]</font> ', "")
	check("escaped_lt", string.find(body, "<", 1, true) == nil, body)
	check("escaped_gt", string.find(body, ">", 1, true) == nil, body)
	check("escaped_amp", string.find(body, "&amp; co", 1, true) ~= nil, body)
	check("escaped_reads_back", string.find(body, '&lt;font size="80"&gt;x&lt;/font&gt;', 1, true) ~= nil, body)

	-- one system message per line; blank lines dropped
	table.clear(shown)
	fire("line one\n\nline two\n")
	check("multiline_two_messages", #shown == 2, #shown)
	check("multiline_order", shown[2] ~= nil and string.sub(shown[2], -#"line two") == "line two", shown[2])

	-- bad payloads show nothing
	table.clear(shown)
	fire("")
	fire(nil)
	fire(42)
	fire({ "x" })
	check("bad_payloads_ignored", #shown == 0 and #printed == 0, #shown + #printed)
end

-- legacy chat, or no RBXSystem channel: printed instead
do
	local fire, shown, printed = load(Enum.ChatVersion.LegacyChatService, true)
	fire("Reset Ann")
	check("legacy_printed", #shown == 0 and printed[1] == "[Admin] Reset Ann", printed[1])
	local fire2, shown2, printed2 = load(Enum.ChatVersion.TextChatService, false)
	fire2("Reset Bo")
	check("no_channel_printed", #shown2 == 0 and printed2[1] == "[Admin] Reset Bo", printed2[1])
end

print(("[ADMIN_CHAT] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
