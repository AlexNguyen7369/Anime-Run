--!nonstrict
-- BRIEF: the relay lobby UI's pure rules (design doc 4.57; docs/RELAY_SPEC.md section 7, all proposed): the texts, the
-- 3-slot strip in leg order with its marks, who the host may invite, when START is lit, the busy check that hides
-- the start-pad prompt and the friend rows, and the Closed toasts (Shared/RelayLook). The drawn checks are the
-- Studio UI scenario ui_relay_lobby (Client/UiTest/UiRelayLobby).
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.relay_ui
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Tests = {}

function Tests.relay_ui()
	local r, flag = H.report("relay_ui")
	local look = H.module(Shared, "RelayLook")
	flag("look_module", look ~= nil)
	if not look then
		return r
	end

	-- the contract's numbers (RELAY_SPEC 1 and 6): 3 players, 2 invites, a 15 s accept card
	flag("max_players_3", look.MAX_PLAYERS == 3, look.MAX_PLAYERS, 3)
	flag("max_invites_2", look.MAX_INVITES == 2, look.MAX_INVITES, 2)
	flag("invite_seconds_15", look.INVITE_SECONDS == 15, look.INVITE_SECONDS, 15)
	-- design doc 4.42: buttons 40 tall in the frame's units (the duel card's 44 is not copied; docs/BUGS.md)
	flag("button_h_40", look.BUTTON_H == 40, look.BUTTON_H, 40)
	flag("row_h_40", look.ROW_H == 40, look.ROW_H, 40)

	-- section 7 texts
	local T = look.Text or {}
	local want = {
		Title = "RELAY RUN",
		InviteTitle = "RELAY INVITE",
		Start = "START",
		Leave = "LEAVE",
		Accept = "ACCEPT",
		Decline = "DECLINE",
		PromptAction = "Relay",
		PromptObject = "RELAY RUN",
		NoFriends = "NO FREE FRIENDS HERE",
		Full = "LOBBY FULL",
		Invite = "INVITE",
		Close = "X",
	}
	for key, value in want do
		flag("text_" .. key, T[key] == value, T[key], value)
	end
	local marks = look.Marks or {}
	for key, value in { Host = "HOST", Ready = "READY", Pending = "INVITED", Open = "OPEN" } do
		flag("mark_" .. key, marks[key] == value, marks[key], value)
	end
	flag("leg_text", type(look.LegText) == "function" and look.LegText(2) == "LEG 2", look.LegText and look.LegText(2))
	local inviteLine = type(look.InviteText) == "function" and look.InviteText("Kiro", 15)
	flag("invite_text", inviteLine == "Kiro invites you to a relay run (15 s)", inviteLine)
	local zeroLine = type(look.InviteText) == "function" and look.InviteText("Kiro", -3)
	flag("invite_text_never_negative", zeroLine == "Kiro invites you to a relay run (0 s)", zeroLine)

	-- Closed toasts, every reason a notice (lead 2026-12-16: Ended is sent only when no Result follows)
	local closed = {
		Declined = "RELAY DECLINED",
		Timeout = "NO ANSWER",
		HostLeft = "HOST LEFT",
		Busy = "PLAYER IS BUSY",
		NotFriend = "NOT A FRIEND",
		Full = "RELAY FULL",
		Ended = "RELAY ENDED",
		Whatever = "RELAY CLOSED",
	}
	local closedText = look.ClosedText or function()
		return "missing"
	end
	for reason, text in closed do
		flag("closed_" .. reason, closedText(reason) == text, closedText(reason), text)
	end
	flag("closed_nil_reason", closedText(nil) == "RELAY CLOSED", closedText(nil))

	-- the strip: leg order from Players, then Pending, then open; HOST for the host, READY, INVITED, OPEN
	local slots = look.Slots or function()
		return {}
	end
	local function marksOf(list)
		local out = {}
		for i, s in list do
			out[i] = ("%s:%s:%d"):format(tostring(s.UserId), tostring(s.Mark), s.Leg or 0)
		end
		return table.concat(out, ",")
	end
	local s1 = marksOf(slots({ Host = 10, Players = { 10 }, Pending = { 20 } }))
	flag("slots_host_pending_open", s1 == "10:HOST:1,20:INVITED:2,nil:OPEN:3", s1)
	local s2 = marksOf(slots({ Host = 10, Players = { 10, 30, 20 }, Pending = {} }))
	flag("slots_leg_order_kept", s2 == "10:HOST:1,30:READY:2,20:READY:3", s2)
	local s3 = marksOf(slots({ Host = 10, Players = { 10, 30 }, Pending = { 20 } }))
	flag("slots_ready_before_pending", s3 == "10:HOST:1,30:READY:2,20:INVITED:3", s3)
	local s4 = marksOf(slots(nil))
	flag("slots_no_lobby_open", s4 == "nil:OPEN:1,nil:OPEN:2,nil:OPEN:3", s4)
	local s5 = marksOf(slots({ Host = 10, Players = { 10, 30, 20, 40 }, Pending = { 50 } }))
	flag("slots_never_more_than_3", s5 == "10:HOST:1,30:READY:2,20:READY:3", s5)
	local s6 = marksOf(slots({ Host = 10, Players = "junk", Pending = { "x", 20 } }))
	flag("slots_junk_safe", s6 == "20:INVITED:1,nil:OPEN:2,nil:OPEN:3", s6)

	-- START: the host, with at least 1 friend accepted
	local canStart = look.CanStart or function()
		return nil
	end
	flag("start_host_alone_off", canStart({ Host = 10, Players = { 10 }, Pending = { 20 } }, 10) == false)
	flag("start_host_one_ready_on", canStart({ Host = 10, Players = { 10, 20 }, Pending = {} }, 10) == true)
	flag("start_not_host_off", canStart({ Host = 10, Players = { 10, 20 }, Pending = {} }, 20) == false)
	flag("start_no_lobby_off", canStart(nil, 10) == false)

	-- invites left: 2 with no lobby; 3 minus players minus pending
	local left = look.InvitesLeft or function()
		return -1
	end
	flag("invites_left_none_yet", left(nil) == 2, left(nil), 2)
	flag("invites_left_one_pending", left({ Host = 10, Players = { 10 }, Pending = { 20 } }) == 1)
	flag("invites_left_full", left({ Host = 10, Players = { 10, 20 }, Pending = { 30 } }) == 0)
	flag("invites_left_never_negative", left({ Host = 10, Players = { 10, 20, 30 }, Pending = { 40 } }) == 0)

	-- the busy check (RELAY_SPEC 2 step 3; the duel's): free only when loaded, on foot and in nothing else
	local isFree = look.IsFree or function()
		return nil
	end
	local base = { DataLoaded = true, RaceEvent = "Off" }
	flag("free_on_foot", isFree(base) == true)
	local busy = {
		not_loaded = { RaceEvent = "Off" },
		travelling = { DataLoaded = true, RaceEvent = "Off", Travelling = true },
		auto_racing = { DataLoaded = true, RaceEvent = "Off", AutoRacing = true },
		racing = { DataLoaded = true, RaceEvent = "Racing" },
		no_race_event = { DataLoaded = true },
		duel = { DataLoaded = true, RaceEvent = "Off", DuelActive = true },
		boss = { DataLoaded = true, RaceEvent = "Off", BossEvent = true },
		lobby = { DataLoaded = true, RaceEvent = "Off", RelayState = "Lobby" },
		relay_running = { DataLoaded = true, RaceEvent = "Off", RelayState = "Running" },
	}
	for name, attrs in busy do
		flag("busy_" .. name, isFree(attrs) == false)
	end

	-- the prompt: free, or already in a lobby (it opens the panel again); never while running
	local promptOn = look.PromptShown or function()
		return nil
	end
	flag("prompt_free", promptOn(base) == true)
	flag("prompt_lobby", promptOn({ DataLoaded = true, RaceEvent = "Off", RelayState = "Lobby" }) == true)
	flag("prompt_running_off", promptOn({ DataLoaded = true, RaceEvent = "Off", RelayState = "Running" }) == false)
	flag("prompt_racing_off", promptOn({ DataLoaded = true, RaceEvent = "Racing" }) == false)

	-- the picker: free friends not already in the lobby, by name then id; none when no invites are left
	local pickable = look.Pickable or function()
		return {}
	end
	local friends = {
		{ UserId = 31, Name = "Mika", Free = true },
		{ UserId = 22, Name = "Aki", Free = true },
		{ UserId = 23, Name = "Aki", Free = true },
		{ UserId = 40, Name = "Busy", Free = false },
		{ UserId = 50, Name = "Inlobby", Free = true },
		{ UserId = 60, Name = "Pend", Free = true },
	}
	local function ids(list)
		local out = {}
		for i, f in list do
			out[i] = tostring(f.UserId)
		end
		return table.concat(out, ",")
	end
	local p1 = ids(pickable(friends, nil))
	flag("pick_free_sorted", p1 == "22,23,50,31,60", p1)
	local p2 = ids(pickable(friends, { Host = 10, Players = { 10, 50 }, Pending = {} }))
	flag("pick_skips_lobby", p2 == "22,23,31,60", p2)
	local p3 = ids(pickable(friends, { Host = 10, Players = { 10 }, Pending = { 60 } }))
	flag("pick_skips_pending", p3 == "22,23,50,31", p3)
	local p4 = ids(pickable(friends, { Host = 10, Players = { 10, 50 }, Pending = { 60 } }))
	flag("pick_none_when_full", p4 == "", p4)
	local p5 = ids(pickable(friends, { Host = 10, Players = { 10 }, Pending = {} }, 10))
	flag("pick_host_sees_list", p5 == "22,23,50,31,60", p5)
	local p6 = ids(pickable(friends, { Host = 10, Players = { 10, 50 }, Pending = {} }, 50))
	flag("pick_guest_sees_none", p6 == "", p6)

	-- the picker shows for the host or before any lobby; a guest sees only the strip
	local showsPicker = look.ShowsPicker or function()
		return nil
	end
	flag("picker_no_lobby", showsPicker(nil, 10) == true)
	flag("picker_host", showsPicker({ Host = 10, Players = { 10 }, Pending = {} }, 10) == true)
	flag("picker_guest_off", showsPicker({ Host = 10, Players = { 10, 20 }, Pending = {} }, 20) == false)

	-- the start-pad prompts, one per pad: a pad that streams out drops its prompt, and coming back makes one new one
	local newSet = look.NewPromptSet
	flag(
		"prompt_set_module",
		newSet ~= nil
			and look.PromptAdd ~= nil
			and look.PromptDrop ~= nil
			and look.PromptOf ~= nil
			and look.PromptList ~= nil
	)
	if newSet and look.PromptAdd and look.PromptDrop and look.PromptOf and look.PromptList then
		local set = newSet()
		local padA, padB = { Name = "PadA" }, { Name = "PadB" }
		local a1, a2, b1 = { Name = "a1" }, { Name = "a2" }, { Name = "b1" }
		flag("prompt_set_empty", #look.PromptList(set) == 0, #look.PromptList(set), 0)
		flag("prompt_add_first", look.PromptAdd(set, padA, a1) == true)
		flag("prompt_add_dup_refused", look.PromptAdd(set, padA, a2) == false)
		flag("prompt_dup_keeps_first", look.PromptOf(set, padA) == a1)
		flag("prompt_add_other_pad", look.PromptAdd(set, padB, b1) == true)
		flag("prompt_list_two", #look.PromptList(set) == 2, #look.PromptList(set), 2)
		flag("prompt_drop_stale_ignored", look.PromptDrop(set, padA, a2) == false and look.PromptOf(set, padA) == a1)
		flag("prompt_drop_streamed_out", look.PromptDrop(set, padA, a1) == true and look.PromptOf(set, padA) == nil)
		flag("prompt_list_after_drop", #look.PromptList(set) == 1 and look.PromptList(set)[1] == b1)
		flag("prompt_drop_twice", look.PromptDrop(set, padA, a1) == false)
		flag("prompt_readd_after_drop", look.PromptAdd(set, padA, a2) == true and look.PromptOf(set, padA) == a2)
		local listed = look.PromptList(set)
		flag("prompt_list_no_dead", #listed == 2 and not table.find(listed, a1), #listed, 2)
		flag("prompt_drop_any", look.PromptDrop(set, padB) == true and #look.PromptList(set) == 1)
	end

	-- the accept card: ACCEPT answers yes, DECLINE or any other dismissal of a live card (another panel, Escape, X)
	-- answers no; a Closed, the timeout, Running or a reset closes it without an answer (PR #48 review)
	local cardSends = look.CardCloseSends or function()
		return "missing"
	end
	flag("card_accept_sends_yes", cardSends("Accept") == true)
	flag("card_decline_sends_no", cardSends("Decline") == false)
	flag("card_dismiss_sends_no", cardSends("Dismiss") == false)
	flag("card_closed_sends_nothing", cardSends("Closed") == nil)
	flag("card_timeout_sends_nothing", cardSends("Timeout") == nil)
	flag("card_running_sends_nothing", cardSends("Running") == nil)
	flag("card_reset_sends_nothing", cardSends("Reset") == nil)
	-- the answer needs an unanswered invite; a dismissal needs the card on screen (one held back behind another
	-- page's close guard never answers no by itself, and still answers yes on ACCEPT once it shows)
	local answer = look.CardAnswer or function()
		return "missing"
	end
	flag("card_answer_shown_dismiss", answer("Dismiss", true, true) == false)
	flag("card_answer_held_dismiss_none", answer("Dismiss", true, false) == nil)
	flag("card_answer_shown_accept", answer("Accept", true, true) == true)
	flag("card_answer_answered_none", answer("Accept", false, false) == nil and answer("Decline", false, true) == nil)
	flag("card_answer_timeout_none", answer("Timeout", true, true) == nil)
	-- what the card does when it shows: an unanswered invite goes live; one whose invite closed while the card was held
	-- back is shut (it never comes up); a card opened with no invite stays open (the duel card's way; ui_toast opens
	-- every panel) and, with nothing pending, sends nothing (card_answer_answered_none)
	local onShow = look.CardOnShow or function()
		return "missing"
	end
	flag("card_show_pending_live", onShow(true, false) == "live", onShow(true, false), "live")
	flag("card_show_closed_while_held_shut", onShow(false, true) == "shut", onShow(false, true), "shut")
	flag("card_show_no_invite_stays", onShow(false, false) == "keep", onShow(false, false), "keep")
	-- an unanswered invite always comes up, whatever an earlier invite's card left behind (RELAY_SPEC 7: only that
	-- held-back card is shut)
	flag("card_show_pending_wins_over_held", onShow(true, true) == "live", onShow(true, true), "live")
	-- closedWhileHeld, worked out as an invite closes: only an unanswered one whose card never went live and is not on
	-- screen (still held back); a dismissed live card (another panel, Escape) was not held, so a later open is not shut
	local held = look.CardClosedWhileHeld or function()
		return "missing"
	end
	flag("card_held_closed_while_waiting", held(true, false, false) == true, held(true, false, false), true)
	flag("card_held_not_after_live_dismiss", held(true, true, false) == false, held(true, true, false), false)
	flag(
		"card_held_not_when_answered_or_shown",
		held(false, false, false) == false and held(true, false, true) == false,
		tostring(held(false, false, false)) .. "/" .. tostring(held(true, false, true)),
		"false/false"
	)
	-- a live card on screen as its invite closes was never held back
	flag("card_held_not_live_on_screen", held(true, true, true) == false, held(true, true, true), false)

	-- a Lobby opens the panel only when it makes this player a member; later ones only redraw it
	local opens = look.LobbyOpensPanel or function()
		return "missing"
	end
	local hostLobby = { Host = 10, Players = { 10 }, Pending = { 20 } }
	local joined = { Host = 10, Players = { 10, 20 }, Pending = {} }
	local third = { Host = 10, Players = { 10, 20 }, Pending = { 30 } }
	flag("lobby_first_opens_host", opens(nil, hostLobby, 10) == true)
	flag("lobby_update_no_open_host", opens(hostLobby, joined, 10) == false)
	flag("lobby_pending_no_open", opens(nil, hostLobby, 20) == false)
	flag("lobby_accept_opens_guest", opens(hostLobby, joined, 20) == true)
	flag("lobby_update_no_open_guest", opens(joined, third, 20) == false)
	flag("lobby_other_no_open", opens(joined, third, 30) == false)

	return r
end

return Tests
