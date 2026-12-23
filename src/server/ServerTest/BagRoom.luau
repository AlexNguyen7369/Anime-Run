--!nonstrict
-- The UI harness's bag room (Server/ServerTest/UiTestSetup makeBagRoom), apart from the setup script so it runs offline
-- (BagRoomTests.bag_room, lune server_scenarios). A full bag stops every roll (design doc 4.41) and a full run's rolls
-- fill it, so auto_racing and auto_roll_on make room from half full (placeholder: a scenario's rolls must fit).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CharacterCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("CharacterCatalog"))
local BagRoom = {}

-- Ids the harness never takes out of the bag: the Team, the BossTeam, the equipped character and event-only characters.
local function protectedIds(player, G)
	local keep = {}
	for _, id in G.TeamList(player) do
		keep[id] = true
	end
	for _, id in string.split(player:GetAttribute("BossTeam") or "", ",") do
		keep[id] = true
	end
	local equipped = player:GetAttribute("EquippedCharacter")
	if equipped then
		keep[equipped] = true
	end
	for _, spec in CharacterCatalog.All() do
		if spec.Event then
			keep[spec.Id] = true
		end
	end
	return keep
end

-- Makes room in player's bag: spare copies first, then (still full) whole entries as below. G: Server/GachaService.
-- before: { [id] = Copies } and removed: a list (the entries taken out, unparented with every attribute) the caller keeps
-- for its restore (BagRoom.Readd, then the Copies). Returns true when it acted. Errors when still full.
function BagRoom.Make(player, G, before, removed)
	if G.BagUsed(player) * 2 < G.BagCap(player) then
		return false
	end
	for _, entry in player:WaitForChild("GachaData"):GetChildren() do
		before[entry.Name] = before[entry.Name] or entry:GetAttribute("Copies") or 0
		entry:SetAttribute("Copies", 0)
	end
	G.RefreshBag(player)
	-- Still full with no spares: the save owns more distinct characters than the bag holds (the shared roster, design doc
	-- 4.47). Take whole entries off the end of the sorted list, never a protected one, until the bag is below half full
	-- again (the room this function makes); every restore gives them back (BagRoom.Restore).
	if G.BagFull(player) then
		local keep = protectedIds(player, G)
		local data = player.GachaData
		local names = {}
		for _, entry in data:GetChildren() do
			table.insert(names, entry.Name)
		end
		table.sort(names)
		for i = #names, 1, -1 do
			if G.BagUsed(player) * 2 < G.BagCap(player) then
				break
			end
			local entry = not keep[names[i]] and data:FindFirstChild(names[i])
			if entry then
				entry.Parent = nil -- kept whole (Copies, Stars) for BagRoom.Readd
				table.insert(removed, entry)
			end
		end
		G.RefreshBag(player)
	end
	if G.BagFull(player) then
		error(("bag full with no spares: %d/%d"):format(G.BagUsed(player), G.BagCap(player)))
	end
	return true
end

-- Puts back every entry Make took out that the bag does not hold again (a full restore's Apply may already have rebuilt
-- it from the snapshot: that one stays). Returns the ids put back.
function BagRoom.Readd(player, G, removed)
	local data = player:FindFirstChild("GachaData")
	local back = {}
	for _, entry in removed do
		local now = data and data:FindFirstChild(entry.Name)
		if data and not now then
			entry.Parent = data
			table.insert(back, entry.Name)
		else
			-- Already back (rolled again, or rebuilt by a full restore's Apply): keep that one, but not below the Stars
			-- the removed one held (Copies come back from `before`)
			local stars = entry:GetAttribute("Stars")
			if now and stars and (now:GetAttribute("Stars") or 0) < stars then
				now:SetAttribute("Stars", stars)
			end
			entry:Destroy()
		end
	end
	table.clear(removed)
	G.RefreshBag(player)
	return back
end

-- A bag-room fixture's restore (its own, and the full 'restore' after its Apply): the removed entries back (Readd), then
-- every recorded Copies. before / removed: as given to Make, or nil. Returns the ids put back.
function BagRoom.Restore(player, G, before, removed)
	local back = removed and BagRoom.Readd(player, G, removed) or {}
	local data = player:FindFirstChild("GachaData")
	for name, copies in before or {} do
		local entry = data and data:FindFirstChild(name)
		if entry then
			entry:SetAttribute("Copies", copies)
		end
	end
	G.RefreshBag(player)
	return back
end

-- After the harness restore: errors unless the bag holds exactly the snapshot's characters (snap: GachaService.Snapshot)
-- plus `extra` ids (the ones BagRoom.Readd put back, which a snapshot taken after Make does not list).
function BagRoom.Restored(player, snap, readded)
	local data = player:FindFirstChild("GachaData")
	local have, missing, extra = {}, {}, {}
	for _, entry in data and data:GetChildren() or {} do
		have[entry.Name] = true
	end
	local want = {}
	for _, id in readded or {} do
		want[id] = true
	end
	for _, id in snap.Cars do
		want[id] = true
		if not have[id] then
			table.insert(missing, id)
		end
	end
	for id in have do
		if not want[id] then
			table.insert(extra, id)
		end
	end
	if #missing > 0 or #extra > 0 then
		error(("bag not restored: missing %s; extra %s"):format(table.concat(missing, ","), table.concat(extra, ",")))
	end
end

return BagRoom
