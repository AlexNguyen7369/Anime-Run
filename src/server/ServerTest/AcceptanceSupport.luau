--!nonstrict
-- Shared acceptance fixtures: detached data copies model DataStore commit/rollback boundaries.
local Support = {}

function Support.module(parent, name)
	local source = parent:FindFirstChild(name)
	local ok, value = pcall(function()
		return source and require(source)
	end)
	return ok and type(value) == "table" and value or nil
end

-- Design doc 7 "Join size": the big client-only modules wait in ServerStorage.LateData until an event publishes them.
function Support.lateData(name)
	local folder = game:GetService("ServerStorage"):FindFirstChild("LateData")
	return folder and Support.module(folder, name)
end

-- The character a test should drive in this place for World 1's `id`. In World 2 a World 1 character runs at a tenth
-- of its cruise (design doc 4.47), so a scenario that crosses the track chain with one takes ten times as long: there
-- the stand-in is this world's rollable character with the nearest cruise. World 1, and ids that run the same in both
-- worlds (the starter and the starter picks), get `id` back.
function Support.worldChar(id)
	local Shared = game:GetService("ReplicatedStorage").Shared
	local Catalog, RaceConfig = require(Shared.CharacterCatalog), require(Shared.RaceConfig)
	local spec = Catalog.Get(id)
	if not spec or RaceConfig.Cruise(spec) == RaceConfig.Cruise(spec, nil, 1) then
		return id
	end
	local want, best, gap = RaceConfig.Cruise(spec, nil, 1), id, math.huge
	for _, other in Catalog.All() do
		local cruise = RaceConfig.Cruise(other)
		if other.Rollable and cruise == RaceConfig.Cruise(other, nil, 1) and math.abs(cruise - want) < gap then
			best, gap = other.Id, math.abs(cruise - want)
		end
	end
	return best
end

-- Audit 2026-11-29 T-18: a production table patched by a test (a seam, a config value) is recorded with its original value
-- so the harness can put it back after every scenario even when the test errors part way. A test still restores what
-- it patched; Support.restoreAll() (Harness, after each scenario) returns how many entries it had to put back.
local patches = {}
function Support.patch(tbl, key, value)
	for _, row in patches do
		if row[1] == tbl and row[2] == key then
			tbl[key] = value
			return row[3]
		end
	end
	local old = tbl[key]
	table.insert(patches, { tbl, key, old })
	tbl[key] = value
	return old
end
-- Entries whose current value is not the original any more.
function Support.pending()
	local n = 0
	for _, row in patches do
		n += row[1][row[2]] ~= row[3] and 1 or 0
	end
	return n
end
function Support.restoreAll()
	local restored = Support.pending()
	for i = #patches, 1, -1 do
		local row = patches[i]
		row[1][row[2]] = row[3]
	end
	table.clear(patches)
	return restored
end

-- Test isolation (lead 2026-12-21, W2 run: shop_purchases found no loaded real player): the session's REAL players
-- (Players:GetPlayers(); fake players are Folders) keep the load state they had before a scenario. snapshot() before it,
-- realPlayersRestore(snap) after: puts back DataLoaded / DataFailed on every real player still here and returns how many
-- it had to put back plus their names, so the harness fails that scenario (as patches_restored) and later ones are spared.
local LOAD_KEYS = { "DataLoaded", "DataFailed" }
function Support.realPlayersSnapshot()
	local snap = {}
	for _, player in game:GetService("Players"):GetPlayers() do
		local row = {}
		for _, key in LOAD_KEYS do
			row[key] = player:GetAttribute(key)
		end
		snap[player] = row
	end
	return snap
end
function Support.realPlayersRestore(snap)
	local changed, names = 0, {}
	for player, row in snap do
		-- a join load still running before the scenario (neither loaded nor failed) decides on its own: never put back
		local decided = row.DataLoaded == true or row.DataFailed == true
		if decided and player.Parent then
			for _, key in LOAD_KEYS do
				local now = player:GetAttribute(key)
				if now ~= row[key] then
					changed += 1
					table.insert(
						names,
						("%s.%s=%s (was %s)"):format(player.Name, key, tostring(now), tostring(row[key]))
					)
					player:SetAttribute(key, row[key])
				end
			end
		end
	end
	return changed, table.concat(names, ", ")
end

function Support.report(name)
	local result = { scenario = name, pass = true, checks = {}, metrics = {} }
	local function flag(label, ok, value, limit)
		table.insert(result.checks, {
			name = label,
			pass = ok == true,
			value = value == nil and (ok and 1 or 0) or value,
			limit = limit or 1,
		})
		result.pass = result.pass and ok == true
	end
	return result, flag
end

-- The placeholder runner rig (docs/WORLD_REDESIGN_SPEC.md section 2): a Model with Head, Torso, 2 parts named *Arm*,
-- 2 named *Leg*, no VehicleSeat / Seat and no part named *wheel*. Display models (pedestals, tiles) use the same rig.
function Support.isRig(model)
	if not (typeof(model) == "Instance" and model:IsA("Model")) then
		return false
	end
	local arms, legs, carParts = 0, 0, 0
	for _, d in model:GetDescendants() do
		if d:IsA("Seat") or d:IsA("VehicleSeat") then
			carParts += 1
		elseif d:IsA("BasePart") then
			if string.find(string.lower(d.Name), "wheel", 1, true) then
				carParts += 1
			elseif string.find(d.Name, "Arm", 1, true) then
				arms += 1
			elseif string.find(d.Name, "Leg", 1, true) then
				legs += 1
			end
		end
	end
	local head, torso = model:FindFirstChild("Head", true), model:FindFirstChild("Torso", true)
	return head ~= nil
		and head:IsA("BasePart")
		and torso ~= nil
		and torso:IsA("BasePart")
		and arms == 2
		and legs == 2
		and carParts == 0
end

-- The display model a pedestal / holder shows: child "Runner" (or the IVS name "Car", kept as a test seam).
function Support.shown(holder)
	return holder and (holder:FindFirstChild("Runner") or holder:FindFirstChild("Car")) or nil
end

function Support.copy(value)
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for key, item in value do
		out[key] = Support.copy(item)
	end
	return out
end

function Support.same(a, b)
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for key, value in a do
		if not Support.same(value, b[key]) then
			return false
		end
	end
	for key in b do
		if a[key] == nil then
			return false
		end
	end
	return true
end

function Support.store(records)
	local store = { data = Support.copy(records or {}), updates = 0, writes = 0 }
	function store:GetAsync(key)
		if self.fail then
			error("acceptance read failure")
		end
		return Support.copy(self.data[key])
	end
	function store:SetAsync()
		error("acceptance requires atomic UpdateAsync")
	end
	function store:UpdateAsync(key, transform)
		self.updates += 1
		if self.fail then
			error("acceptance store failure")
		end
		-- A callback may run again after a conflict, without committing its first proposed value.
		if self.retry then
			transform(Support.copy(self.data[key]))
		end
		local value = transform(Support.copy(self.data[key]))
		if self.inspect then
			self.inspect(key, value)
		end
		if self.failAfterTransform then
			error("acceptance commit failure")
		end
		if value ~= nil then
			self.writes += 1
			self.data[key] = Support.copy(value)
		end
		return Support.copy(value)
	end
	return store
end

function Support.player(cleanup, id)
	local player = Instance.new("Folder")
	player.Name = "ServerTestAcceptance_" .. id
	player:SetAttribute("UserId", id)
	player.Parent = workspace
	table.insert(cleanup, player)
	return player
end

-- WCAG contrast of two colours
function Support.contrast(a, b)
	local function light(c)
		local y = 0
		for channel, weight in { R = 0.2126, G = 0.7152, B = 0.0722 } do
			local x = c[channel]
			y += weight * (if x <= 0.04045 then x / 12.92 else ((x + 0.055) / 1.055) ^ 2.4)
		end
		return y
	end
	local x, y = light(a), light(b)
	return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05)
end

return Support
