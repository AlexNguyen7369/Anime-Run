--!nonstrict
-- The Summon altar's summon moment for everyone near the court (owner 2026-11-30, design doc 4.43 "Sakura Dojo Hub" item 9,
-- M6 / SM1: "a 2-second summon moment plays when someone summons"). Display only: when Server/SidekickService completes a
-- summon (Gems or free), this fires Remotes.AltarSummoned (unreliable) to the players within RANGE studs of the court, with
-- the server time the moment started; Client/AltarMotionView plays it on receipt (the summoner too, through the same path).
-- Rate limit: a summon while a moment is still playing starts nothing (moments never stack). Nothing is saved or rewarded.
-- Offline-testable: the decision is pure (`Decide`), the world is read through seams (`Centre`, `Positions`, `Clock`, `Send`)
-- that a test replaces (Server/ServerTest/AltarMotionTests); no service is touched when the module loads.
local AltarBroadcast = {}

AltarBroadcast.REMOTE = "AltarSummoned"
AltarBroadcast.RANGE = 300 -- studs from the court's centre (proposed: the motion's own distance, Shared/AltarMotion)
AltarBroadcast.BUSY = 2 -- s: a moment plays this long (the full moment, SM1); summons inside it start nothing

local state = { LastAt = -math.huge }
AltarBroadcast.State = state

-- Pure: who sees a moment that a summon at `now` starts, or nil when none starts (one still playing, or no court here).
-- centre: Vector3 or nil; positions: { { Key = any, Position = Vector3 } }. Starts the moment (updates st) when it returns a list.
function AltarBroadcast.Decide(st, now, centre, positions)
	if not centre or now - st.LastAt < AltarBroadcast.BUSY then
		return nil
	end
	st.LastAt = now
	local out = {}
	for _, row in positions do
		if row.Position and (row.Position - centre).Magnitude <= AltarBroadcast.RANGE then
			table.insert(out, row.Key)
		end
	end
	return out
end

-- Seams (the live game) -------------------------------------------------------------------------------------------------
function AltarBroadcast.Clock()
	return workspace:GetServerTimeNow()
end

-- The court's centre: SidekickAltar (at the court's centre), else AltarCourt, under SpawnArea; nil before the hub's court
function AltarBroadcast.Centre()
	local area = workspace:FindFirstChild("SpawnArea")
	local court = area and area:FindFirstChild("AltarCourt")
	if not court then
		return nil
	end
	local target = area:FindFirstChild("SidekickAltar") or court
	if target:IsA("BasePart") then
		return target.Position
	elseif target:IsA("Model") then
		return target.PrimaryPart and target.PrimaryPart.Position or target:GetPivot().Position
	end
	return nil
end

function AltarBroadcast.Positions()
	local out = {}
	for _, player in game:GetService("Players"):GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			table.insert(out, { Key = player, Position = root.Position })
		end
	end
	return out
end

local remote = nil
function AltarBroadcast.Send(players, startedAt)
	if not remote then
		return
	end
	for _, player in players do
		remote:FireClient(player, startedAt)
	end
end

-- Server/SidekickService calls this once per completed summon (a 10x is one summon). Returns the recipients, or nil.
function AltarBroadcast.Summoned(_player)
	local now = AltarBroadcast.Clock()
	local players = AltarBroadcast.Decide(state, now, AltarBroadcast.Centre(), AltarBroadcast.Positions())
	if players and #players > 0 then
		AltarBroadcast.Send(players, now)
	end
	return players
end

-- Creates Remotes.AltarSummoned (an UnreliableRemoteEvent where the engine has one); server to client only, no handler
function AltarBroadcast.Start()
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local remotes = ReplicatedStorage:FindFirstChild("Remotes") or Instance.new("Folder")
	remotes.Name = "Remotes"
	remotes.Parent = ReplicatedStorage
	remote = remotes:FindFirstChild(AltarBroadcast.REMOTE)
	if not remote then
		local ok, made = pcall(Instance.new, "UnreliableRemoteEvent")
		remote = ok and made or Instance.new("RemoteEvent")
		remote.Name = AltarBroadcast.REMOTE
		remote.Parent = remotes
	end
end

return AltarBroadcast
