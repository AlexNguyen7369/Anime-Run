--!nonstrict
-- Offline test of Client/PanelSwitch's delayed opens (docs/BUGS.md panelswitch-delayed-open-not-cancelled): a page asked
-- for behind another page's close guard opens after ForceClose, and a Sakura page opens under the petal wash, each after
-- UiTransition.Cover() seconds. A Close of that page, or an open of another page, in that window cancels the delayed
-- open: the page never shows, and no open sound or PanelOpened report fires for it. Controls: with nothing in the
-- window, both delayed opens still happen.
-- PanelSwitch runs with stubbed services and siblings (reduced motion, no gamepad, a manual task.delay clock), on fake
-- panels whose Visible fires its changed signal as an Instance does.
-- Run from the repo root: `lune run tools/lune/panel_switch_test`. Exit 1 on any failing check.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local ROOT = process.env.ROOT or process.cwd
local SOURCE = fs.readFile(ROOT .. "/src/client/PanelSwitch.luau")
local COVER = 0.15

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

-- One fresh PanelSwitch per case: module state (afterGuard, wanted) must not leak between cases.
local function load()
	local now = 0
	local delayed = {}
	local log = { opened = {}, sounds = 0, shown = {} }
	local blob
	blob = setmetatable({}, {
		__index = function()
			return blob
		end,
		__call = function()
			return blob
		end,
	})
	local siblings = {
		UiFeedback = {
			Play = function(name)
				if name == "PanelOpen" then
					log.sounds += 1
				end
			end,
		},
		UiMotion = {
			Reduced = function()
				return true
			end,
			Cascade = function() end,
		},
		InputLock = { Hold = function() end, Release = function() end },
		UiTransition = {
			Cover = function()
				return COVER
			end,
			Play = function()
				return true -- the wash plays and covers the switch
			end,
			Playing = function()
				return false
			end,
		},
		DojoHandscroll = {
			Get = function()
				return nil
			end,
		},
	}
	local parent = {}
	function parent:WaitForChild(name)
		return { _module = assert(siblings[name], "no stub " .. name) }
	end
	local remote = {
		IsA = function(_, c)
			return c == "RemoteEvent"
		end,
		FireServer = function(_, name)
			table.insert(log.opened, name)
		end,
	}
	local services = {
		ContextActionService = blob,
		GuiService = blob,
		UserInputService = { InputBegan = signal(), PreferredInput = "Mouse" },
		ReplicatedStorage = {
			FindFirstChild = function(_, k)
				return k == "Remotes"
						and {
							FindFirstChild = function(_, n)
								return n == "PanelOpened" and remote or nil
							end,
						}
					or nil
			end,
		},
	}
	local env = setmetatable({
		script = { Parent = parent },
		require = function(token)
			return token._module
		end,
		game = {
			GetService = function(_, name)
				return assert(services[name], "no stub service " .. name)
			end,
		},
		Enum = setmetatable({ PreferredInput = { Gamepad = "Gamepad" } }, {
			__index = function()
				return blob
			end,
		}),
		TweenInfo = blob,
		Instance = {
			new = function(class)
				assert(class == "BindableEvent", "unexpected Instance.new " .. tostring(class))
				local s = signal()
				return {
					Event = s,
					Fire = function(_, ...)
						s:Fire(...)
					end,
				}
			end,
		},
		task = {
			delay = function(t, fn)
				table.insert(delayed, { At = now + t, Fn = fn })
			end,
			defer = function(fn)
				fn()
			end,
		},
	}, { __index = _G })
	local PanelSwitch = luau.load(SOURCE, { debugName = "PanelSwitch.luau", environment = env })()

	local function panel(name)
		local changed = signal()
		local state = { Visible = false }
		local p = setmetatable({
			Name = name,
			GetPropertyChangedSignal = function()
				return changed
			end,
			GetAttribute = function()
				return nil
			end,
			GetDescendants = function()
				return {}
			end,
			FindFirstChild = function()
				return nil
			end,
			IsA = function(_, c)
				return c == "GuiObject" or c == "Frame"
			end,
		}, {
			__index = function(_, k)
				return state[k]
			end,
			__newindex = function(_, k, v)
				local old = state[k]
				state[k] = v
				if k == "Visible" and old ~= v then
					if v then
						log.shown[name] = (log.shown[name] or 0) + 1
					end
					changed:Fire()
				end
			end,
		})
		return p
	end

	-- Moves the clock on by `t` seconds, running every delayed call that falls due (in order).
	local function advance(t)
		now += t
		while true do
			table.sort(delayed, function(a, b)
				return a.At < b.At
			end)
			local first = delayed[1]
			if not first or first.At > now then
				break
			end
			table.remove(delayed, 1)
			first.Fn()
		end
	end
	return PanelSwitch, panel, advance, log
end

local pass, fail = 0, 0
local function flag(name, ok, value, want)
	if ok then
		pass += 1
	else
		fail += 1
		print(("FAIL %s (got %s, want %s)"):format(name, tostring(value), tostring(want)))
	end
end

local function count(list, name)
	local n = 0
	for _, v in list do
		n += v == name and 1 or 0
	end
	return n
end

-- A page with an unsaved draft (Team, its close guard asks first) is open; the invite card is asked for behind it, then
-- the guard's answer force-closes Team. `between(PS)` runs in the 0.15 s before the invite's delayed open.
local function guarded(between)
	local PS, panel, advance, log = load()
	local team, invite, shop = panel("Team"), panel("Invite"), panel("Shop")
	PS.Register("Team", team)
	PS.Register("Invite", invite)
	PS.Register("Shop", shop)
	PS.Toggle("Team")
	local asking = true
	PS.SetCloseGuard("Team", function()
		return asking
	end)
	local queued = PS.Toggle("Invite") == false and not invite.Visible
	asking = false
	PS.ForceClose("Team")
	if between then
		between(PS)
	end
	advance(COVER + 0.01)
	return { Team = team, Invite = invite, Shop = shop, Queued = queued, Log = log }
end

-- Control: nothing in the window, the invite opens after the wash.
local r = guarded(nil)
flag("control_guarded_queued", r.Queued == true, r.Queued, true)
flag("control_guarded_opens_after_force_close", r.Invite.Visible == true and not r.Team.Visible, r.Invite.Visible, true)
flag("control_guarded_reports_once", count(r.Log.opened, "Invite") == 1, count(r.Log.opened, "Invite"), 1)

-- The bug: the caller closes the invite (it ended) inside the window.
r = guarded(function(PS)
	PS.Close("Invite")
end)
flag("close_in_window_never_shows", (r.Log.shown.Invite or 0) == 0, r.Log.shown.Invite or 0, 0)
flag("close_in_window_no_report", count(r.Log.opened, "Invite") == 0, count(r.Log.opened, "Invite"), 0)
flag("close_in_window_still_closed", r.Invite.Visible == false and r.Team.Visible == false, r.Invite.Visible, false)

-- Another page opens inside the window: it stays, the invite never shows.
r = guarded(function(PS)
	PS.Toggle("Shop")
end)
flag("other_open_in_window_stays", r.Shop.Visible == true, r.Shop.Visible, true)
flag("other_open_in_window_invite_never_shows", (r.Log.shown.Invite or 0) == 0, r.Log.shown.Invite or 0, 0)
flag("other_open_in_window_no_invite_report", count(r.Log.opened, "Invite") == 0, count(r.Log.opened, "Invite"), 0)

-- A Sakura page (accent) opens under the wash: its Visible turns true only after Cover().
local function covered(between)
	local PS, panel, advance, log = load()
	local a, b = panel("PageA"), panel("PageB")
	PS.Register("PageA", a, "accent")
	PS.Register("PageB", b, "accent")
	PS.Toggle("PageA")
	local early = a.Visible
	if between then
		between(PS)
	end
	advance(COVER + 0.01)
	return { A = a, B = b, Early = early, Log = log }
end

r = covered(nil)
flag("control_covered_waits_for_wash", r.Early == false, r.Early, false)
flag("control_covered_opens", r.A.Visible == true and r.Log.sounds == 1, r.A.Visible, true)

r = covered(function(PS)
	PS.Close("PageA")
end)
flag("covered_close_in_window_never_shows", (r.Log.shown.PageA or 0) == 0, r.Log.shown.PageA or 0, 0)
flag("covered_close_in_window_no_sound", r.Log.sounds == 0, r.Log.sounds, 0)
flag("covered_close_in_window_is_closed", r.A.Visible == false, r.A.Visible, false)

r = covered(function(PS)
	PS.Toggle("PageB")
end)
flag("covered_other_open_in_window_wins", r.B.Visible == true and r.A.Visible == false, r.B.Visible, true)
flag("covered_other_open_a_never_shows", (r.Log.shown.PageA or 0) == 0, r.Log.shown.PageA or 0, 0)
flag(
	"covered_other_open_one_report",
	#r.Log.opened == 1 and r.Log.opened[1] == "PageB",
	table.concat(r.Log.opened, ","),
	"PageB"
)

print(("[panel_switch_test] passed=%d failed=%d"):format(pass, fail))
process.exit(fail > 0 and 1 or 0)
