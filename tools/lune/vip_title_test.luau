--!nonstrict
-- Offline test of Client/VipTitle (design doc 4.35, the VIP pass's title; owner 2026-11-09: hidden while the player
-- runs). A player with the pass (attribute Pass_vip) gets one BillboardGui "VipTitle" over the head reading VIP; a
-- player without it gets none. The title is disabled while AutoRacing or BossEvent is set and shown again after;
-- attribute changes and a respawn never stack a second title. The chat tag ([VIP] prefix) is given only to a sender
-- with the pass. Controls: a player without the pass, and the pass bought mid-session.
-- VipTitle runs with stubbed services and fake instances (Parent links children, attributes fire their signals).
-- Run from the repo root: `lune run tools/lune/vip_title_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd
local SOURCE = fs.readFile(ROOT .. "/src/client/VipTitle.client.luau")

local pass, fail = 0, 0
local function check(name, ok, detail)
	if ok then
		pass += 1
	else
		fail += 1
		print(("  FAIL %s %s"):format(name, detail ~= nil and tostring(detail) or ""))
	end
end

local function signal()
	local s = { handlers = {} }
	function s:Connect(fn)
		table.insert(self.handlers, fn)
		return { Disconnect = function() end }
	end
	function s:Fire(...)
		for _, fn in self.handlers do
			fn(...)
		end
	end
	return s
end

-- A fake Instance: setting Parent links it into the parent's children, as the engine does.
local function instance(className, name)
	local self = { ClassName = className, Name = name or className, children = {} }
	local fields = { Parent = nil }
	local obj = setmetatable({}, {
		__index = function(_, k)
			if k == "Parent" then
				return fields.Parent
			end
			return self[k]
		end,
		__newindex = function(t, k, v)
			if k == "Parent" then
				if fields.Parent then
					local list = fields.Parent.children
					for i, c in list do
						if c == t then
							table.remove(list, i)
							break
						end
					end
				end
				fields.Parent = v
				if v then
					table.insert(v.children, t)
				end
			else
				self[k] = v
			end
		end,
	})
	function self.FindFirstChild(_, n)
		for _, c in self.children do
			if c.Name == n then
				return c
			end
		end
		return nil
	end
	function self.WaitForChild(me, n)
		return me:FindFirstChild(n)
	end
	return obj
end

local function newPlayer(userId, attributes)
	local attrs = attributes or {}
	local changed = {}
	local p = { UserId = userId, CharacterAdded = signal(), Character = nil }
	function p.GetAttribute(_, n)
		return attrs[n]
	end
	function p.SetAttribute(_, n, v)
		attrs[n] = v
		if changed[n] then
			changed[n]:Fire()
		end
	end
	function p.GetAttributeChangedSignal(_, n)
		changed[n] = changed[n] or signal()
		return changed[n]
	end
	function p.Spawn(me)
		local character = instance("Model", "Character")
		instance("Part", "Head").Parent = character
		me.Character = character
		me.CharacterAdded:Fire(character)
		return character
	end
	return p
end

local function load(players)
	local Players = { PlayerAdded = signal() }
	function Players.GetPlayers()
		return players
	end
	function Players.GetPlayerByUserId(_, id)
		for _, p in players do
			if p.UserId == id then
				return p
			end
		end
		return nil
	end
	local chat = {}
	local shared = { WorldLabel = { Tag = function() end } }
	local replicated = {
		WaitForChild = function(_, n)
			assert(n == "Shared", n)
			return {
				WaitForChild = function(_, m)
					return shared[m]
				end,
			}
		end,
	}
	local services = { Players = Players, ReplicatedStorage = replicated, TextChatService = chat }
	local env = setmetatable({
		game = {
			GetService = function(_, n)
				return services[n]
			end,
		},
		require = function(m)
			return m
		end,
		Instance = {
			new = function(className)
				return instance(className)
			end,
		},
		Color3 = {
			fromRGB = function(r, g, b)
				return { r, g, b }
			end,
		},
		UDim2 = {
			fromOffset = function(x, y)
				return { x, y }
			end,
			fromScale = function(x, y)
				return { x, y }
			end,
		},
		Vector3 = {
			new = function(x, y, z)
				return { x, y, z }
			end,
		},
		Enum = { Font = { FredokaOne = "FredokaOne" } },
		task = {
			spawn = function(fn, ...)
				fn(...)
			end,
		},
	}, { __index = _G })
	luau.load(SOURCE, { debugName = "VipTitle", environment = env })()
	return Players, chat
end

local function titles(player)
	local head = player.Character and player.Character:FindFirstChild("Head")
	local n, board = 0, nil
	for _, c in head and head.children or {} do
		if c.Name == "VipTitle" then
			n += 1
			board = c
		end
	end
	return n, board
end

-- A VIP player and a player without the pass, both on foot.
do
	local vip, plain = newPlayer(1, { Pass_vip = true }), newPlayer(2, {})
	local Players, chat = load({ vip, plain })
	vip:Spawn()
	plain:Spawn()
	local n, board = titles(vip)
	check("vip_has_one_title", n == 1, n)
	local label = board and board.children[1]
	check("vip_title_reads_VIP", label ~= nil and label.Text == "VIP", label and label.Text)
	check("vip_title_shown_on_foot", board ~= nil and board.Enabled == true, board and board.Enabled)
	check("plain_has_no_title", (titles(plain)) == 0, (titles(plain)))

	-- hidden while running (owner 2026-11-09), shown again after; no second title from the changes
	vip:SetAttribute("AutoRacing", true)
	check("hidden_while_auto_racing", board.Enabled == false, board.Enabled)
	vip:SetAttribute("AutoRacing", false)
	check("shown_after_auto_race", board.Enabled == true, board.Enabled)
	vip:SetAttribute("BossEvent", true)
	check("hidden_in_boss_event", board.Enabled == false, board.Enabled)
	vip:SetAttribute("BossEvent", false)
	check("shown_after_boss_event", board.Enabled == true, board.Enabled)
	check("changes_never_stack", (titles(vip)) == 1, (titles(vip)))

	-- a respawn gets a fresh head and exactly one title on it
	vip:Spawn()
	check("respawn_one_title", (titles(vip)) == 1, (titles(vip)))

	-- the chat tag: only a sender with the pass
	local hook = chat.OnIncomingMessage
	check("chat_hook_set", type(hook) == "function")
	if type(hook) == "function" then
		local got = hook({ TextSource = { UserId = 1 }, PrefixText = "Ann:" })
		check(
			"vip_chat_prefix",
			got ~= nil
				and string.find(got.PrefixText, "[VIP]", 1, true) ~= nil
				and string.find(got.PrefixText, "Ann:", 1, true) ~= nil,
			got and got.PrefixText
		)
		check("plain_chat_untouched", hook({ TextSource = { UserId = 2 }, PrefixText = "Bo:" }) == nil)
		check("system_chat_untouched", hook({ TextSource = nil, PrefixText = "" }) == nil)
	end

	-- the pass bought mid-session: the title appears without a respawn
	plain:SetAttribute("Pass_vip", true)
	check("bought_mid_session_gets_title", (titles(plain)) == 1, (titles(plain)))
	local _ = Players
end

-- Already running when the pass is seen: the title is made but stays hidden until the run ends.
do
	local runner = newPlayer(3, { Pass_vip = true, AutoRacing = true })
	load({ runner })
	runner:Spawn()
	local n, board = titles(runner)
	check("running_vip_title_made", n == 1, n)
	check("running_vip_title_hidden", board ~= nil and board.Enabled == false, board and board.Enabled)
end

print(("[VIP_TITLE] pass=%d fail=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
