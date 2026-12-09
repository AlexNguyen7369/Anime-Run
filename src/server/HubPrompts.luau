--!nonstrict
-- The hub's prompts, decided on the server (Sakura Dojo Hub, owner 2026-11-30: design doc 4.43 items 5, 6 and 8; WRS 4.5;
-- docs/HUB_BUILD_CONTRACT.md). A prompt the server answers (Shared/HubLayout.Prompts) is sent to the player who pressed it as
-- { Open = <panel>, Tab = <tab>? } or { Denied = <text> } through Remotes.HubPrompt; the client (Client/HubPrompts) only opens
-- what it is told or shows the text. Eligibility reads the server's own RebirthBest (the highest rebirth, design doc 4.52), never anything a client sends.
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HubLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HubLayout"))
local RebirthConfig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("RebirthConfig"))

local HubPrompts = {}
HubPrompts.REMOTE = "HubPrompt"

-- What pressing `promptName` gives `player`: { Open, Tab? }, { Denied } or nil (not a hub prompt). Extra arguments are ignored.
function HubPrompts.Decide(player, promptName)
	local row = type(promptName) == "string" and HubLayout.Prompts[promptName] or nil
	if not row or typeof(player) ~= "Instance" then
		return nil
	end
	if row.Rebirth then
		local need = HubLayout.Eligibility[row.Rebirth] or 0
		-- DD 4.52: the highest rebirth ever reached (RebirthBest), never the current level
		local level = RebirthConfig.Best(player:GetAttribute("RebirthBest"), player:GetAttribute("RebirthLevel"))
		if level < need then
			return { Denied = HubLayout.Denied[row.Rebirth] }
		end
	end
	return { Open = row.Open, Tab = row.Tab }
end

local function remote()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local event = remotes and remotes:FindFirstChild(HubPrompts.REMOTE)
	if remotes and not event then
		event = Instance.new("RemoteEvent")
		event.Name = HubPrompts.REMOTE
		event.Parent = remotes
	end
	return event
end

-- The seam the tests replace: sends the answer to that player only.
function HubPrompts.Send(player, result)
	local event = remote()
	if event and player:IsA("Player") then
		event:FireClient(player, result)
	end
end

-- ProximityPromptService.PromptTriggered: a hub prompt in the world is decided, then sent.
function HubPrompts.Triggered(prompt, player)
	if not (prompt and prompt:IsDescendantOf(workspace)) then
		return
	end
	local result = HubPrompts.Decide(player, prompt.Name)
	if result then
		HubPrompts.Send(player, result)
	end
end

local started = false
function HubPrompts.Start()
	if started then
		return
	end
	started = true
	remote()
	ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
		HubPrompts.Triggered(prompt, player)
	end)
end

return HubPrompts
