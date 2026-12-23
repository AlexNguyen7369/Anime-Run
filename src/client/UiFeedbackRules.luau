--!nonstrict
-- The cue playback rules of Client/UiFeedback (docs/AUDIO_SPEC.md section 3), pure: no Instances, no services, so the
-- offline test (tools/lune/ui_feedback_rules_test) runs them as they are. UiFeedback owns the Sounds; this decides which
-- bank key plays, at what pitch and volume, and whether a play is dropped.
local Rules = {}

Rules.DEFAULT_COOLDOWN = 0.05 -- s between two plays of one cue (the old rate limit)
Rules.DEFAULT_VOICES = 1 -- Sounds of one cue at once; a new play stops the oldest
-- Signature stings (AUDIO_SPEC 3): no jitter and no variants, ever.
Rules.SIGNATURE = {
	RollCommon = true,
	RollUncommon = true,
	RollRare = true,
	RollEpic = true,
	RollLegendary = true,
	RollMythic = true,
	RollSecret = true,
	RollEternal = true,
	MetaRebirth = true,
	MetaAscension = true,
	MusStingVictory = true,
	MusStingRebirth = true,
	MusStingAscension = true,
}

-- The bank keys a row can play: its Variants, else its Sound (nil: a silent row).
function Rules.Keys(row)
	if row.Variants and #row.Variants > 0 then
		return row.Variants
	end
	return row.Sound and { row.Sound } or {}
end

-- A random variant that is not `last` (round-robin with no repeat). rand(n) returns an integer in 1..n.
function Rules.PickVariant(keys, last, rand)
	local n = #keys
	if n == 0 then
		return nil
	elseif n == 1 then
		return keys[1]
	end
	local pool = {}
	for _, key in keys do
		if key ~= last then
			table.insert(pool, key)
		end
	end
	if #pool == 0 then
		return keys[1]
	end
	return pool[rand(#pool)]
end

-- The tiered key `<Sound>_<tier>` (RaceCashOut_1..5, RaceCount_1..3): the tier is rounded and clamped to the keys the
-- bank has (bank[key] ~= nil); nil when none fits.
function Rules.TierKey(row, tier, bank)
	if not row.Sound or type(tier) ~= "number" or tier ~= tier then
		return nil
	end
	tier = math.floor(tier + 0.5)
	local max = row.Tiers or tier
	tier = math.clamp(tier, 1, math.max(1, max))
	local key = row.Sound .. "_" .. tier
	return bank[key] ~= nil and key or nil
end

-- Decides one play. state is the cue's own table (Last, LastAt), changed in place when the play goes ahead.
-- ctx: { Now = os.clock(), Rand = function(n) -> 1..n, Uniform = function() -> 0..1, Bank = AudioBank.Assets,
--        RarePlus = bool (ROLL SOUNDS = Rare+) }.
-- Returns a plan { Key, Pitch, Volume, Voices, Duck, Looped } or nil and why ("silent", "optin", "rare+",
-- "cooldown", "nokey").
function Rules.Plan(row, opts, state, ctx)
	opts = opts or {}
	local keys = Rules.Keys(row)
	if #keys == 0 then
		return nil, "silent"
	end
	if row.OptIn and not opts.Sound then
		return nil, "optin"
	end
	if row.RarePlusMutes and ctx.RarePlus then
		return nil, "rare+"
	end
	local cooldown = row.Cooldown or Rules.DEFAULT_COOLDOWN
	if state.LastAt and ctx.Now - state.LastAt < cooldown then
		return nil, "cooldown"
	end
	local key
	if opts.Off and row.OffSound then
		key = row.OffSound
	elseif opts.Tier ~= nil and row.Tiers then
		key = Rules.TierKey(row, opts.Tier, ctx.Bank)
	else
		key = Rules.PickVariant(keys, state.Last, ctx.Rand)
	end
	local entry = key and ctx.Bank[key]
	if not entry then
		return nil, "nokey"
	end
	state.Last, state.LastAt = key, ctx.Now
	local pitch = opts.Pitch or row.Pitch or 1
	local volume = row.Volume or entry.Volume or 0.5
	if not Rules.SIGNATURE[row.Sound or ""] then
		local pj, vj = row.PitchJitter or 0, row.VolJitter or 0
		if pj > 0 then
			pitch *= 1 + (ctx.Uniform() * 2 - 1) * pj
		end
		if vj > 0 then
			volume *= 10 ^ ((ctx.Uniform() * 2 - 1) * vj / 20)
		end
	end
	return {
		Key = key,
		Pitch = pitch,
		Volume = volume,
		Voices = row.Voices or Rules.DEFAULT_VOICES,
		Duck = row.Duck,
		Looped = row.Looped == true or entry.Looped == true,
		Group = row.Group,
	}
end

-- Voice limit: live is the cue's playing Sounds, oldest first ({ At = start time, ... }). Returns how many of the oldest
-- must stop so that one more fits under `voices`.
function Rules.Excess(live, voices)
	return math.max(0, #live - math.max(1, voices) + 1)
end

-- Merges cue modules (Core first, then the rest by name). A later module's row replaces an earlier one's; the names
-- replaced are returned so a test can list them.
function Rules.Merge(modules)
	local cues, replaced = {}, {}
	table.sort(modules, function(a, b)
		if a.Name == "Core" or b.Name == "Core" then
			return a.Name == "Core" and b.Name ~= "Core"
		end
		return a.Name < b.Name
	end)
	for _, m in modules do
		for cue, row in m.Cues do
			if cues[cue] then
				table.insert(replaced, m.Name .. ":" .. cue)
			end
			cues[cue] = row
		end
	end
	return cues, replaced
end

return Rules
