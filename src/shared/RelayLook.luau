--!nonstrict
-- The relay lobby UI's pure rules (design doc 4.57; docs/RELAY_SPEC.md section 7, all proposed): texts, the 3-slot
-- strip, who the host may invite, START, the busy check and the Closed toasts. Display only: Client/RelayUi draws
-- from these, and the server checks every Remotes.Relay request again (RELAY_SPEC 6). Tested offline by
-- Scenarios.relay_ui (ServerTest/RelayUiTests).
local RelayLook = {}

RelayLook.MAX_PLAYERS = 3 -- the host and up to 2 friends (design doc 4.57)
RelayLook.MAX_INVITES = RelayLook.MAX_PLAYERS - 1
RelayLook.INVITE_SECONDS = 15 -- the accept card when Invited carries no Seconds (RELAY_SPEC 6; the duel card's 15 s)
RelayLook.PROMPT_DISTANCE = 12 -- studs, the start-pad prompt
RelayLook.BUTTON_H = 40 -- frame units: design doc 4.42 "Buttons 40 tall" (not the duel card's 44, docs/BUGS.md)
RelayLook.ROW_H = 40 -- frame units: a friend row is a button too

RelayLook.Text = {
	Title = "RELAY RUN",
	InviteTitle = "RELAY INVITE",
	Start = "START",
	Leave = "LEAVE",
	Accept = "ACCEPT",
	Decline = "DECLINE",
	Close = "X",
	PromptAction = "Relay",
	PromptObject = "RELAY RUN",
	NoFriends = "NO FREE FRIENDS HERE",
	Full = "LOBBY FULL",
	Invite = "INVITE",
}

RelayLook.Marks = { Host = "HOST", Ready = "READY", Pending = "INVITED", Open = "OPEN" }

local CLOSED = {
	Declined = "RELAY DECLINED",
	Timeout = "NO ANSWER",
	HostLeft = "HOST LEFT",
	Busy = "PLAYER IS BUSY",
	NotFriend = "NOT A FRIEND",
	Full = "RELAY FULL",
	Ended = "RELAY ENDED", -- sent only when no Result follows (lead 2026-12-16)
}
RelayLook.ClosedDefault = "RELAY CLOSED"
RelayLook.QuietReasons = {} -- none: every Closed is a notice to its receiver (RELAY_SPEC 7)

function RelayLook.LegText(n)
	return ("LEG %d"):format(n)
end

function RelayLook.InviteText(hostName, seconds)
	return ("%s invites you to a relay run (%d s)"):format(tostring(hostName), math.max(0, math.ceil(seconds or 0)))
end

-- The toast for a Closed reason, or nil for a quiet one (none so far).
function RelayLook.ClosedText(reason)
	if RelayLook.QuietReasons[reason] then
		return nil
	end
	return CLOSED[reason] or RelayLook.ClosedDefault
end

-- The user ids of a list from a message, numbers only (anything else is dropped).
local function idList(list)
	local out = {}
	if type(list) == "table" then
		for _, id in list do
			if type(id) == "number" then
				table.insert(out, id)
			end
		end
	end
	return out
end

-- The lobby's accepted players (leg order) and pending invites, cleaned.
function RelayLook.Members(lobby)
	if type(lobby) ~= "table" then
		return {}, {}
	end
	return idList(lobby.Players), idList(lobby.Pending)
end

-- The strip: MAX_PLAYERS slots { UserId, Mark, Leg }, from Players (leg order), then Pending, then open.
function RelayLook.Slots(lobby)
	local players, pending = RelayLook.Members(lobby)
	local host = type(lobby) == "table" and lobby.Host or nil
	local slots = {}
	for _, id in players do
		if #slots < RelayLook.MAX_PLAYERS then
			local mark = id == host and RelayLook.Marks.Host or RelayLook.Marks.Ready
			table.insert(slots, { UserId = id, Mark = mark, Leg = #slots + 1 })
		end
	end
	for _, id in pending do
		if #slots < RelayLook.MAX_PLAYERS then
			table.insert(slots, { UserId = id, Mark = RelayLook.Marks.Pending, Leg = #slots + 1 })
		end
	end
	while #slots < RelayLook.MAX_PLAYERS do
		table.insert(slots, { UserId = nil, Mark = RelayLook.Marks.Open, Leg = #slots + 1 })
	end
	return slots
end

-- START is lit for the host once at least 1 friend has accepted.
function RelayLook.CanStart(lobby, me)
	local players = RelayLook.Members(lobby)
	return type(lobby) == "table" and lobby.Host == me and #players >= 2
end

-- Invites the host may still send: 2 before any lobby, else MAX_PLAYERS minus players minus pending (never below 0).
function RelayLook.InvitesLeft(lobby)
	if type(lobby) ~= "table" then
		return RelayLook.MAX_INVITES
	end
	local players, pending = RelayLook.Members(lobby)
	return math.max(0, RelayLook.MAX_PLAYERS - math.max(#players, 1) - #pending)
end

-- The picker shows for the host, or before any lobby.
function RelayLook.ShowsPicker(lobby, me)
	return type(lobby) ~= "table" or lobby.Host == me
end

-- The busy check (RELAY_SPEC 2 step 3, the duel's): attrs holds a player's replicated attributes.
function RelayLook.IsFree(attrs)
	return attrs.DataLoaded == true
		and attrs.Travelling ~= true
		and attrs.AutoRacing ~= true
		and attrs.RaceEvent == "Off"
		and attrs.DuelActive ~= true
		and attrs.BossEvent ~= true
		and attrs.RelayState == nil
end

-- The start-pad prompt shows while free, or in a lobby (it opens the panel again).
function RelayLook.PromptShown(attrs)
	if attrs.RelayState == "Lobby" then
		return true
	end
	return RelayLook.IsFree(attrs)
end

-- The picker's rows: free friends ({ UserId, Name, Free }) not in the lobby or pending, by name then id. None when no
-- invites are left or when `me` is given and is not the host.
function RelayLook.Pickable(friends, lobby, me)
	if me ~= nil and not RelayLook.ShowsPicker(lobby, me) then
		return {}
	end
	if RelayLook.InvitesLeft(lobby) <= 0 then
		return {}
	end
	local players, pending = RelayLook.Members(lobby)
	local out = {}
	for _, f in friends or {} do
		if
			type(f) == "table"
			and f.Free == true
			and type(f.UserId) == "number"
			and not table.find(players, f.UserId)
			and not table.find(pending, f.UserId)
		then
			table.insert(out, f)
		end
	end
	table.sort(out, function(a, b)
		local an, bn = tostring(a.Name), tostring(b.Name)
		if an ~= bn then
			return an < bn
		end
		return a.UserId < b.UserId
	end)
	return out
end

-- The accept card's answer when it closes (RELAY_SPEC 7): ACCEPT yes; DECLINE or any other dismissal of a live card
-- (another panel opening, Escape, the X: "Dismiss") no; a Closed, the timeout, Running or a reset none (nil).
local CARD_SENDS = { Accept = true, Decline = false, Dismiss = false }
function RelayLook.CardCloseSends(how)
	return CARD_SENDS[how]
end

-- The answer a closing card sends: only for an unanswered invite (`pending`), and a dismissal only when the card is on
-- screen (`shown`; one held back behind another page's close guard is not dismissed). nil sends nothing.
function RelayLook.CardAnswer(how, pending, shown)
	if not pending or (how == "Dismiss" and not shown) then
		return nil
	end
	return RelayLook.CardCloseSends(how)
end

-- What the accept card does as it shows: "live" for an unanswered invite (`pending`); "shut" when its invite closed while
-- the card was held back behind another page's close guard (`closedWhileHeld`: it never comes up); otherwise "keep", a
-- card opened with no invite (the UI tests open every panel), which stays open as the duel card does and sends nothing.
function RelayLook.CardOnShow(pending, closedWhileHeld)
	if pending then
		return "live"
	elseif closedWhileHeld then
		return "shut"
	end
	return "keep"
end

-- As an invite closes: whether its card was still held back (unanswered `pending`, never `live`, not `open` on screen),
-- so the delayed open that may still come is shut. A dismissed live card was never held back.
function RelayLook.CardClosedWhileHeld(pending, live, open)
	return pending == true and not live and not open
end

-- Whether `me` is one of the lobby's players (pending invitees are not).
function RelayLook.IsMember(lobby, me)
	local players = RelayLook.Members(lobby)
	return table.find(players, me) ~= nil
end

-- A Lobby message opens the Relay panel only when it makes `me` a member (the host's first, or a guest's accept);
-- later ones only redraw it.
function RelayLook.LobbyOpensPanel(before, after, me)
	return RelayLook.IsMember(after, me) and not RelayLook.IsMember(before, me)
end

-- The start-pad prompts, one per pad (RELAY_SPEC 7): PromptAdd refuses a second prompt for a pad; PromptDrop forgets a
-- pad's prompt when it is gone (the pad streamed out or was destroyed), only if it is still that prompt (any, when
-- none is given); PromptList is the live prompts the busy check turns on and off.
function RelayLook.NewPromptSet()
	return { byPad = {} }
end

function RelayLook.PromptOf(set, pad)
	return set.byPad[pad]
end

function RelayLook.PromptAdd(set, pad, prompt)
	if set.byPad[pad] ~= nil then
		return false
	end
	set.byPad[pad] = prompt
	return true
end

function RelayLook.PromptDrop(set, pad, prompt)
	local have = set.byPad[pad]
	if have == nil or (prompt ~= nil and have ~= prompt) then
		return false
	end
	set.byPad[pad] = nil
	return true
end

function RelayLook.PromptList(set)
	local out = {}
	for _, prompt in set.byPad do
		table.insert(out, prompt)
	end
	return out
end

-- The replicated attributes RelayLook.IsFree reads.
RelayLook.BUSY_ATTRIBUTES =
	{ "DataLoaded", "Travelling", "AutoRacing", "RaceEvent", "DuelActive", "BossEvent", "RelayState" }

function RelayLook.Attributes(player)
	local out = {}
	for _, name in RelayLook.BUSY_ATTRIBUTES do
		out[name] = player:GetAttribute(name)
	end
	return out
end

return RelayLook
