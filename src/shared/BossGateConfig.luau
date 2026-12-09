--!nonstrict
-- The boss gate and its guide share one layout (WORLD_REDESIGN_SPEC 4.2, owner 2026-11-25): where the gate stands, and where
-- the gate's prompt and the guide's (Gojio, Server/BossGuide) stand so one never shows over the other. Positions are world
-- (x, z); a gate-local offset is (right, toward the spawn) in studs with the gate facing the spawn. Every number but the
-- approved spot is proposed.
local HubLayout = require(script.Parent.HubLayout)
local WorldConfig = require(script.Parent.WorldConfig)

local BossGateConfig = {}

-- The gate's switch, per world. While false nothing of the gate is built: no model, prompt or attribute. The moved Index, Team
-- altar and statue do not depend on it. The guide needs this one and his own (BossGuideConfig.IsLive). On in both worlds since
-- the Sakura Dojo Hub (item 8, owner 2026-11-30); was World 2 only (owner 2026-11-26).
BossGateConfig.LIVE_IN = { [1] = true, [2] = true }
BossGateConfig.LIVE = BossGateConfig.LIVE_IN[WorldConfig.Id] == true

-- On its terrace in the back-left corner past the Shop (remodel draft 4, B1, owner 2026-12-02, design doc 4.43 item 13;
-- Shared/HubLayout Positions.BossGate); was the ahead-left terrace (-13.9, 111.1) (item 8), before that S4 (2.5, 94.8)
BossGateConfig.SPOT = HubLayout.Positions.BossGate
BossGateConfig.SHIFT = 0 -- studs toward the spawn (the terrace holds it whole)
BossGateConfig.POS = BossGateConfig.SPOT * (1 - BossGateConfig.SHIFT / BossGateConfig.SPOT.Magnitude)
BossGateConfig.SIZE = Vector3.new(35.3, 37, 29.6) -- draft A's box, full size (draft_boss_gate.py report)

BossGateConfig.PROMPT = "OpenBosses"
BossGateConfig.PROMPT_OFFSET = Vector2.new(0, 10)
BossGateConfig.PROMPT_DISTANCE = 10
-- The guide stands outside the gate's frame; its prompt and the gate's are further apart than both reaches together
BossGateConfig.GUIDE_PROMPT = "TalkBossGuide"
BossGateConfig.GUIDE_OFFSET = Vector2.new(21, 6)
BossGateConfig.GUIDE_PROMPT_DISTANCE = 8

-- The mesh slots: Shared/PlazaAssets keys of the later upload. Until both are there the Parts stand-in shows.
BossGateConfig.MESH = { Closed = "BossGateClosed", Open = "BossGateOpen" }

-- ReplicatedStorage attribute (Server/BossGate): true while a boss event is active
BossGateConfig.OPEN_ATTRIBUTE = "BossGateOpen"
-- ReplicatedStorage attribute (Server/PlazaDressing): true once the open mesh's body stands in place of the whole open mesh, so
-- the clients build the leaves and the fire (Client/PortalMotionView; design doc 4.48, PORTAL_MOTION_SPEC "Uploads")
BossGateConfig.SPLIT_ATTRIBUTE = "BossGateSplit"
-- CollectionService tags of the stand-in's parts, shown while the gate is closed / open for this player (Client/BossGateView)
BossGateConfig.CLOSED_TAG = "BossGateClosedPart"
BossGateConfig.OPEN_TAG = "BossGateOpenPart"

-- A gate-local offset in world (x, z).
function BossGateConfig.At(offset)
	local toSpawn = -BossGateConfig.POS.Unit
	local right = Vector2.new(-toSpawn.Y, toSpawn.X)
	return BossGateConfig.POS + right * offset.X + toSpawn * offset.Y
end

-- Open look (Client/BossGateView): the gate is on and an event is active, for every player whatever their rebirth (owner
-- 2026-12-02, "boss gate open for everyone", Sakura Dojo Hub item 8); the prompt keeps its rebirth-2 lock (PromptOpens,
-- Server/HubPrompts). `rebirth` is not used any more (kept in the signature).
function BossGateConfig.IsOpen(active, _rebirth)
	return BossGateConfig.LIVE and active == true
end

-- The gate's prompt opens the Bosses popup for a player at rebirth 2 or more, with or without an event (the teleport is only in
-- the event window); below it Server/HubPrompts sends the denied message (Sakura Dojo Hub item 8, WRS 4.5 "Build answers").
-- `rebirth` is the server's replicated RebirthBest (the highest rebirth, design doc 4.52); the popup needs its button shown and no panel over it. `active` is
-- not used any more (kept in the signature).
function BossGateConfig.PromptOpens(prompt, buttonVisible, panelOpen, _active, rebirth)
	return prompt.Name == BossGateConfig.PROMPT
		and prompt:IsDescendantOf(workspace)
		and buttonVisible
		and not panelOpen
		and BossGateConfig.LIVE
		and (rebirth or 0) >= HubLayout.Eligibility.BossGate
end

return BossGateConfig
