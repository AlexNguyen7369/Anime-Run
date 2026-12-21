--!nonstrict
-- BRIEF: docs/BUGS.md ui-bagfull-fixture-shared-roster. The UI harness save owns more distinct characters than the bag
-- holds (the roster is shared across worlds, design doc 4.47; each owned character takes 1 slot, BAG_AND_AUTOSELL_SPEC),
-- so zeroing spares alone left it full and five UI scenarios failed their setup. ServerTest/BagRoom must then take
-- distinct entries off the end of the sorted list, never a Team or BossTeam member, the equipped character or an
-- event-only character, and the harness restore must give every one back.
-- Offline: lune run tools/lune/server_scenarios <1|2> Scenarios.bag_room
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Server = script.Parent.Parent
local H = require(script.Parent.AcceptanceSupport)
local BagRoom = require(script.Parent.BagRoom)
local CharacterCatalog = require(Shared.CharacterCatalog)
local GachaService = require(Server.GachaService)
local PassService = require(Server.PassService)
local Tests = {}

function Tests.bag_room()
	local r, flag = H.report("bag_room")
	local G = GachaService
	local p = Instance.new("Folder")
	p.Name = "ServerTestBagRoom"
	p.Parent = Workspace
	local ok, err = pcall(function()
		G.Setup(p)
		PassService.Setup(p)
		-- The harness save's shape: every catalog character plus padding ids (kept as unknown ids, as a save from the
		-- other world's cast is) to 89 distinct, against the base cap of 80, with spare copies on some.
		local ids, rollable = {}, {}
		for _, spec in CharacterCatalog.All() do
			table.insert(ids, spec.Id)
			if not spec.Event and spec.Chance then
				table.insert(rollable, spec.Id)
			end
		end
		local n = 0
		while #ids < 89 do
			n += 1
			table.insert(ids, ("zz_bagroom_%02d"):format(n))
		end
		table.sort(ids)
		local copies = {}
		for i = 1, 5 do
			copies[rollable[i]] = 3
		end
		local team = { rollable[1], rollable[2], rollable[3] }
		-- A character certain to be removed (the last rollable one by id, past the padding's reach) carries spares and,
		-- in World 2, Awakening stars, so a restore that dropped a removed entry's attributes shows
		table.sort(rollable)
		local marked = rollable[#rollable]
		copies[marked] = 4
		G.Apply(p, { Cars = ids, Copies = copies, Team = team, Awakening = { [marked] = 1 } })
		-- Protected ids sit at the end of the sorted list, where removal starts
		local boss = { ids[#ids], ids[#ids - 2] }
		p:SetAttribute("BossTeam", table.concat(boss, ","))
		p:SetAttribute("EquippedCharacter", team[1])
		local protected = { [ids[#ids]] = true, [ids[#ids - 2]] = true }
		for _, id in team do
			protected[id] = true
		end
		for _, spec in CharacterCatalog.All() do
			if spec.Event then
				protected[spec.Id] = true
			end
		end
		local snap = G.Snapshot(p)
		local cap = G.BagCap(p)
		flag("fixture_over_cap", G.BagUsed(p) > cap, G.BagUsed(p), cap)
		G.RefreshBag(p)

		-- The state a restore must give back: every id, its Copies and (World 2) its Stars
		local function sameAsSnapshot()
			local bad = {}
			local now = G.Snapshot(p)
			if #now.Cars ~= #snap.Cars then
				table.insert(bad, ("%d characters, want %d"):format(#now.Cars, #snap.Cars))
			end
			for _, id in snap.Cars do
				if G.Copies(p, id) ~= (snap.Copies[id] or 0) then
					table.insert(bad, id .. " copies " .. G.Copies(p, id))
				end
				if G.Stars(p, id) ~= ((snap.Awakening or {})[id] or 0) then
					table.insert(bad, id .. " stars " .. G.Stars(p, id))
				end
			end
			return bad
		end

		local before, removed = {}, {}
		local made, why = pcall(BagRoom.Make, p, G, before, removed)
		flag("bag_room_made", made and not G.BagFull(p), made and G.BagUsed(p) or tostring(why), cap)
		flag("bag_room_half_free", G.BagUsed(p) * 2 < cap, G.BagUsed(p), cap / 2)
		local kept = {}
		for _, entry in p.GachaData:GetChildren() do
			kept[entry.Name] = true
		end
		local lost = {}
		for id in protected do
			if not kept[id] then
				table.insert(lost, id)
			end
		end
		flag("bag_room_keeps_protected", #lost == 0, table.concat(lost, ","), "")
		-- From the end: every removed id sorts after every kept, unprotected id
		local lastKept, firstRemoved = "", nil
		for _, id in ids do
			if kept[id] and not protected[id] then
				lastKept = id > lastKept and id or lastKept
			elseif not kept[id] then
				firstRemoved = firstRemoved and (id < firstRemoved and id or firstRemoved) or id
			end
		end
		flag("bag_room_from_the_end", firstRemoved == nil or firstRemoved > lastKept, firstRemoved or "none", lastKept)
		flag("fixture_marked_removed", not kept[marked], marked, "removed")

		-- A fixture's own restore (restore:auto_racing / auto_roll_on): no Apply, BagRoom.Restore alone
		local back = BagRoom.Restore(p, G, before, removed)
		local own = sameAsSnapshot()
		flag("bag_room_fixture_restore_complete", #own == 0, table.concat(own, "; "), "")
		flag("bag_room_fixture_restore_asserts", pcall(BagRoom.Restored, p, snap, back))

		-- The full 'restore': Apply(snapshot), then BagRoom.Restore, then BagRoom.Restored
		before, removed = {}, {}
		BagRoom.Make(p, G, before, removed)
		G.Apply(p, snap)
		back = BagRoom.Restore(p, G, before, removed)
		local full = sameAsSnapshot()
		flag("bag_room_full_restore_complete", #full == 0, table.concat(full, "; "), "")
		flag("bag_room_restore_count", pcall(BagRoom.Restored, p, snap, back), #p.GachaData:GetChildren(), #snap.Cars)
		p.GachaData:FindFirstChild(ids[1]):Destroy()
		flag("bag_room_restore_mismatch_errors", not pcall(BagRoom.Restored, p, snap, back))
	end)
	flag("bag_room_no_runtime_error", ok, nil, ok and 1 or tostring(err))
	p:Destroy()
	return r
end

return Tests
