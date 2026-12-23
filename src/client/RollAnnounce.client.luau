--!nonstrict
-- Emphasized rolls in global chat (owner, 2026-10-02): the server (GachaService) fires Remotes.RollAnnounce to
-- everyone with the player, the character and their total rolls; this shows it as a system message in the general channel.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CharacterCatalog = require(Shared.CharacterCatalog)
local GachaConfig = require(Shared.GachaConfig)
local HudFormat = require(Shared.HudFormat)
local WeatherConfig = require(Shared.WeatherConfig)
local announceRemote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("RollAnnounce")
local UiFeedback = require(script.Parent:WaitForChild("UiFeedback"))

local function escape(str)
	return (tostring(str):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"))
end

local function general()
	local channels = TextChatService:FindFirstChild("TextChannels")
	return channels and channels:FindFirstChild("RBXGeneral")
end

announceRemote.OnClientEvent:Connect(function(rollerId, displayName, id, rolls, drop)
	local spec = CharacterCatalog.Get(id)
	-- docs/AUDIO_SPEC.md 4.1: everyone else on the server hears the big-roll chime (the roller has their own sting)
	if spec and rollerId ~= Players.LocalPlayer.UserId then
		UiFeedback.Play("RollAnnounce")
	end
	local channel = general()
	if not spec or not channel then
		return
	end
	local color = (GachaConfig.RARITY_COLORS[spec.Rarity] or Color3.new(1, 1, 1)):ToHex()
	if spec.Rarity == "Secret" then
		color = "FFFFFF"
	end
	-- An event drop (design doc 4.55, lead ruling 2026-12-16, text proposed): "<player>: <Name> dropped in <weather>
	-- weather! (1 in 400)", never "rolled" or the catalog odds.
	local dropLine = type(drop) == "string" and WeatherConfig.DropLine(drop, spec.Name)
	if dropLine then
		local rest = string.sub(dropLine, #spec.Name + 1)
		channel:DisplaySystemMessage(
			string.format(
				'%s: <font color="#%s"><b>%s</b></font>%s (%s)',
				escape(displayName),
				color,
				escape(spec.Name),
				escape(rest),
				WeatherConfig.DropOdds()
			)
		)
		return
	end
	local odds = HudFormat.Odds(spec.Chance)
	channel:DisplaySystemMessage(
		string.format(
			'%s rolled <font color="#%s"><b>%s</b></font> (%s)! Total rolls: %s',
			escape(displayName),
			color,
			escape(spec.Name),
			odds,
			tostring(math.floor(tonumber(rolls) or 0))
		)
	)
end)
