--!nonstrict
-- The Elf Mage, the second boss (design doc 4.37 "Second boss", docs/BOSS_EVENT_SPEC.md "The Elf Mage"; boss-mage task T1). Owned
-- by ui-test-writer. Red first: written before Client/BossOsuUi and the per-boss UI. Driven by UiTestSetup boss_ui_* fixtures, as
-- UiBossEvent, plus boss_ui_boss:<id> (ReplicatedStorage BossEventBoss) and boss_ui_osu_spy (a logging Remotes.BossOsu).
--
-- Contract these checks assume beyond the brief (boss-mage-code-plan.md section 4; implementer: report a change, do not loosen):
--   Client/BossMageArenaView: the Folder MageArena has attribute Built, false when made, true once every piece is placed and the mesh
--     loads have finished or timed out, false once it leaves Workspace; the arena scans wait for it.
--   Shared/BossCatalog, Shared/BossMageArt (StaffIcon, OsuCircle, OsuRing, OsuHit, OsuMiss, StatusCrushed, Portrait), Shared/BossOsu,
--     BossDodge.Moment(index, boss).
--   Client/BossEventUi reads BossCatalog.Current() at use time: Warning text, BossBar/Title, Invite texts, TeamHud/RagaPortrait (the
--     name is kept) and BossesPanel Status follow BossEventBoss. BossBar/Status/Status_Crushed's Icon shows BossMageArt.StatusCrushed.
--   Client/BossDodgeUi: DodgeBar/Wheel.Image is BossCatalog.Current().DodgeIcon or RelicConfig.WheelArt; no bar on a Slam moment.
--   BossesPanel/BossDetails rows Mage_<relicId> per ChestOdds row, plus Mage_side_mage "<SidekickConfig.Get('side_mage').Name> 0.001%"
--     (BossEventUi chestLines, from RelicConfig.Chests[chest].SidekickId; design doc 4.38, owner 2026-11-11). No Mage_side_raga.
--   Client/BossOsuUi: ScreenGui RacerBossOsu with Circle1..Circle4 (GuiButtons) directly in it, each with a GuiObject Ring whose
--     AbsoluteSize closes from 3x to 1x the circle's over ApproachSeconds. Active under the Dodge bar's rule (BossEvent true, Fight,
--     BossEventStart set, no BossWaitEndsAt): a fixture cannot give the client a run, so "has a run" is not required here.
--     Circle k shows at moment - Lead_k - ApproachSeconds, with moment = BossEventStart + PrepSeconds + IntroSeconds +
--     BossDodge.Moment(index, "boss_mage") and Lead from BossOsu.Circles(LocalPlayer.UserId, BossEventStart, index).
--   TEST SEAM (a LocalScript cannot fire Activated): each Circle<k> holds a BindableEvent named Press; Press:Fire() runs exactly
--     what Activated runs (stamp = workspace:GetServerTimeNow(), InvokeServer(index, k, stamp)).
--   A press shows an image with BossMageArt.OsuHit or OsuMiss (by BossOsu.Judge) somewhere in RacerBossOsu. "Nice Dodge!" in gold
--     after a true, "Dodged" answer; otherwise BossDodge.HitText.Slam in red at the moment, in RacerBossOsu or RacerBossDodge.
--   Mage arena (Client/BossArenaView): workspace.BossArenaPreview holds Models ElfMage (with part Torso, the TargetPart) and Golem;
--     no BigRaga while BossEventBoss is boss_mage. Effects live in Folder BossEffects; BossVfxForce plays Lightning, Slam, Barrage.
--     The golem's BaseParts are all Transparency 1 outside the golem move.
--   DEBUG FIELD (BossMageVfx): when Lightning or Barrage plays, BossEffects gets string attribute LastStrikes, JSON
--     {"Move":"Lightning"|"Barrage","Strikes":[{"T":<s after the window start>,"Spots":[[x,z],...]},...]}: every strike of the
--     move as planned (the same with effects off), its bolts' or beams' floor spots in world X, Z. Lightning leaves one StrikeMark
--     part per bolt in BossEffects.
--   Stronger effects (owner 2026-11-12 after playing; design doc 4.37 "Elf Mage effects stronger", BOSS_EVENT_SPEC "Pose-tied
--     effect values", proposed), BaseParts under BossEffects; a "spawn" is a part taking the name (pooled parts are renamed):
--     Lightning, per strike, as many as its LastStrikes spots within a frame: StrikeFlash white (each channel >= 0.85) and
--     ShockRing purple; per bolt at least one BoltCore white (the core) and one Bolt purple (the glow layer); a ParticleEmitter
--     named Sparks under BossEffects during the strikes.
--     Barrage, per beam (as many as the strike's spots): BarrageBeamCore white and BarrageBeamEdge near-black (each channel
--     <= 0.2); a ParticleEmitter or BasePart named BarrageSmoke, dark, during the window.
--     MagicCircle: 16 on a sphere of about 45 studs round her Torso, each facing outward (LookVector within 30 deg of
--     outward), see the barrage watch; each BarrageBeam (the glow) starts within 6 studs of a circle centre.
--   Effects off (design doc 4.37 "Boss effects have no reduced version", BOSS_EVENT_SPEC "Effects setting", owner
--     2026-11-12): with ReduceEffects (or Roblox Reduced Motion) no boss visual effect at all under BossEffects (no visible
--     BasePart, enabled ParticleEmitter, Beam or Trail) except the strike marks (StrikeMark), a telegraph; LastStrikes still
--     logs the full strike plan (7 to 10 spots a strike).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cfg = require(Shared:WaitForChild("BossEventConfig"))
local RelicConfig = require(Shared:WaitForChild("RelicConfig"))
-- pcall: a BossDodge that fails to load (its pose modules) fails these scenarios, not the whole UI harness.
local _, BossDodge = pcall(require, Shared:WaitForChild("BossDodge"))

local MAGE = "boss_mage"
local ROOT = "RacerBossEvent"
local INVITE = ROOT .. "/Invite"
local HUD = ROOT .. "/TeamHud"
local WARNING = ROOT .. "/Warning"
local BAR = ROOT .. "/BossBar"
local BOSSES = ROOT .. "/BossesPanel"
local DODGE = "RacerBossDodge/DodgeBar"
local RESULT = "RacerBossDodge/Result"
local OSU = "RacerBossOsu"
local POPUP = "RacerBossRewards/Panel"

-- Owner 2026-11-11 (design doc 4.37) and the plan's proposed texts.
local NAME = "The Elf Mage"
local WARNING_TEXT = "The Elf Mage has awakened, take her down!!!"
local INVITE_TITLE = "THE ELF MAGE EVENT"
local INVITE_HINT = "Teleport to fight The Elf Mage before the timer ends"
local DEFEATED_TITLE = "The Elf Mage Defeated!"
local LIGHTNING_HIT = "You were struck by her lightning"
local SLAM_HIT = "The golem crushed you"
local SWEEP_HIT = "The golem swept you" -- BOSS_EVENT_SPEC "Texts" (proposed)
local DODGE_TEXT = "Nice Dodge!"
local DIAMETER, DIAMETER_PHONE = 0.145, 0.19 -- of the screen height (owner's 2026-11-11 easing, values proposed)
local GOLEM_NAME = "Stone Golem"
local GOLEM_FIRST, GOLEM_EVERY = 4.2, 6 -- s after BossMinionStart: attack k at 4.2 + 6 (k - 1), slam then sweep (proposed)
local CAPTIONS = { Slam = "Golem Slam! Hit every circle!", Sweep = "Golem Sweep! Hit every circle!" } -- proposed
local SPAWN_NOTE = "Each event picks one boss at random" -- owner 2026-11-11, draft B
local MAGE_CHEST = "relic_chest_mage"
local MINION = "RacerBossEvent/BossBar/MinionBar"
local CARDS = "RacerBossEvent/BossesPanel/Cards"
local MIDDLE = 0.2 -- the middle 60%: 20% margins on each side
local PHONE_MAX_HEIGHT = 500
local SHOW_SLACK = 0.15 -- s around a circle's appearance
local RING_START_MIN = 2.5 -- ring over circle when it shows (3x, a frame or two in)
local RING_BEAT_SLACK = 0.15
local STAMP_SLACK = 0.1 -- s between the press and the spied stamp
local SHOW_WAIT = 2
local BUILD_WAIT = 8
-- An arena's ready signal: its view (Client/Boss*ArenaView) sets the arena folder's attribute Built once every piece is placed and
-- the mesh loads have finished or timed out (its LOAD_TIMEOUT, 10 s), so a cold session waits on the loads: that timeout plus a
-- margin. A rebuilt arena is a new folder, made with Built false, so waiting on the new folder's Built is a fresh signal.
local MAGE_BUILT_WAIT = 15
-- Her colosseum C's budget (owner 2026-11-30, fixed; design doc 4.37 "Her colosseum, C"; BOSS_EVENT_SPEC "Colosseum C" Budget and
-- Test lines: the owner-approved change of PRIMITIVE_MAX, 1,150 primitive parts of the primitive build, to this budget, landing with
-- the mesh build): at most 220 placed mesh pieces, 90,000 mesh triangles (from the late table's recorded counts: Luau has no
-- triangle count on a MeshPart) and 12 lights. Flames, baked light pools and motes are counted apart.
local MAGE_ARENA_PIECES_MAX, MAGE_ARENA_TRIANGLES_MAX, MAGE_ARENA_LIGHTS_MAX = 220, 90000, 12
-- Her lanes and her space (scanMageArena): a deck sheet may stand MAGE_SLACK over the deck (plus the export's 0.025 half
-- thickness); MAGE_CEILING is the dome's spring (BossColosseum DOME_BASE), the dome she is lowered through stands above it.
local MAGE_SLACK, MAGE_CEILING = 0.325, 83
local MAGE_GLOW_TAG = "MageArenaGlow"
-- Her strike dim takes the arena's glow to at most this fraction (owner 2026-11-30 "glow dims with strike: yes"; how far is
-- proposed, 0.2 in the export; 0.4 is the room's own dim bound in ui_boss_mage_vfx).
local MAGE_GLOW_STRIKE_MAX = 0.4
local PEAK_WATCH = 1.5
-- Owner 2026-11-11 (BOSS_EVENT_SPEC "Strike window"): a strike every 0.15 s, 14 in the 2 s window, 7 to 10 bolts or beams each,
-- at spots over the centre, all lanes and the walkway (the same plan with effects off, BOSS_EVENT_SPEC "Effects setting").
local STRIKE_COUNT, STRIKE_EVERY, STRIKE_TIME_SLACK = 14, 0.15, 0.02
local PER_STRIKE_MIN, PER_STRIKE_MAX = 7, 10
local SCAN = 40

local Module = {}

local function optional(name, parent)
	local source = (parent or Shared):FindFirstChild(name)
	local ok, value = pcall(function()
		return source and require(source)
	end)
	return ok and type(value) == "table" and value or nil
end

function Module.Build(h)
	local scenarios, after = {}, {}
	local function check(res, name, got, want)
		h.check(res, name, got, want, got == want)
	end
	local function setup(res, request)
		local ok, err = h.requestSetup(request)
		if not ok then
			h.check(res, "setup_" .. request, tostring(err), "ok", false)
		end
	end
	local function state(res, phase, elapsed, hp, max, inEvent, damage)
		setup(
			res,
			("boss_ui_state:%s:%s:%s:%s:%s:%s"):format(
				phase,
				tostring(elapsed),
				tostring(hp or 0),
				tostring(max or 0),
				tostring(inEvent == true),
				tostring(damage or "none")
			)
		)
	end
	local function boss(res, id)
		setup(res, "boss_ui_boss:" .. (id or "none"))
	end
	local function shown(path)
		local object = h.find(path)
		return object ~= nil and object:IsA("GuiObject") and h.visible(object)
	end
	local function waitIs(fn, want, seconds)
		local deadline = os.clock() + (seconds or SHOW_WAIT)
		local value = fn()
		while value ~= want and os.clock() < deadline do
			task.wait(0.05)
			value = fn()
		end
		return value
	end
	local function waitShown(path, want, seconds)
		return waitIs(function()
			return shown(path)
		end, want, seconds)
	end
	local function hasText(path, text)
		local root = h.find(path)
		for _, d in root and root:GetDescendants() or {} do
			if (d:IsA("TextLabel") or d:IsA("TextButton")) and d.Text == text then
				return d
			end
		end
		return nil
	end
	local function textOf(path)
		local label = h.find(path)
		return label and (label:IsA("TextLabel") or label:IsA("TextButton")) and label.Text or ""
	end
	local function firstMoment(name)
		for index = 1, SCAN do
			local at, got = BossDodge.Moment(index, MAGE)
			if got == name then
				return index, at
			end
		end
		return nil
	end
	local function crossing(a, b)
		return a.x + a.w > b.x and b.x + b.w > a.x and a.y + a.h > b.y and b.y + b.h > a.y
	end

	-- Her colosseum C (owner 2026-11-30; design doc 4.37 "Her colosseum, C", 7 "Join size"; BOSS_EVENT_SPEC "Colosseum C";
	-- docs/ARENA_MAGE_C_EXPORT.md). Contract (implementer: report a change, do not loosen): workspace.BossArenaPreview holds a
	-- Folder or Model MageArena with every piece of her arena under it (not her model, the golem or BossEffects). Her late table
	-- ReplicatedStorage.LateData.BossMageArena (BossMageTests c_meshes) arrives with her event (UiTestSetup's boss_ui_ fixtures
	-- deliver it as a real event does); each row of its Meshes stands once per entry of Placed as BaseParts named its key: a
	-- MeshPart with MeshId rbxassetid://<Asset> when Asset > 0, a stand-in Part (not a MeshPart) of the row's Size when Asset is 0
	-- (the arena still works). The only other BaseParts under MageArena: the table's Primitives and Colliders by Name (the kerb and
	-- the floor collider, laid by the builder) and baked pool cards (attribute Pool = true); those are counted apart, as the
	-- budget counts flames, pools and motes apart. Pieces: the rows' BaseParts, <= 220; triangles: the rows' recorded Triangles
	-- per placed MeshPart, <= 90,000; lights: every Light under BossArenaPreview outside BossEffects (torches, the pool spot, her
	-- key, rim and staff), <= 12 (owner 2026-11-30, fixed).
	--   Glow (owner 2026-11-30: "glow dims with strike: yes", "arena glow follows REDUCED EFFECTS: yes"): CollectionService tag
	--   MageArenaGlow on every BasePart of a row with Glow = true, on every baked pool (one instance a Pools row, attribute Pool =
	--   true: a Decal, Texture or card) and on every Light whose table row has Role "Arena". Each tagged instance carries number
	--   attribute Glow: the fraction of its full strength it draws now (1 at rest). Her strike dim (BossVfxForce Lightning, the
	--   window ui_boss_mage_vfx's room watch reads) takes every tagged instance's Glow to at most MAGE_GLOW_STRIKE_MAX and the
	--   tagged Lights' Brightness to that fraction of their rest value or less (the fraction is proposed: 0.2 in the export); 1.2 s
	--   after the window they are back. Under REDUCED EFFECTS (ReduceEffects; Roblox Reduced Motion is the player's and not driven)
	--   the tagged pieces and pools are off: Glow 0, no tagged BasePart drawn as Neon, no tagged pool drawn.
	local function mageWaitFor(fn, seconds)
		local deadline = os.clock() + (seconds or BUILD_WAIT)
		local value = fn()
		while not value and os.clock() < deadline do
			task.wait(0.05)
			value = fn()
		end
		return value
	end
	local function inPreview(name)
		local folder = workspace:FindFirstChild("BossArenaPreview")
		return folder and folder:FindFirstChild(name, true)
	end
	local function mageArenaData(seconds)
		return mageWaitFor(function()
			local okData, data = pcall(function()
				return require(Shared:WaitForChild("LateData")).Peek("BossMageArena")
			end)
			return okData and type(data) == "table" and data or nil
		end, seconds)
	end
	local function assetDigits(text)
		return type(text) == "string" and string.match(text, "(%d+)%D*$") or nil
	end
	local function boxOf(part)
		local list, half = {}, part.Size / 2
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				for _, sz in { -1, 1 } do
					table.insert(list, part.CFrame:PointToWorldSpace(half * Vector3.new(sx, sy, sz)))
				end
			end
		end
		return list
	end
	-- Names of the table's builder parts (Primitives, Colliders), counted apart.
	local function apartNames(data)
		local names = {}
		for _, list in { type(data) == "table" and data.Primitives, type(data) == "table" and data.Colliders } do
			for _, row in type(list) == "table" and list or {} do
				if type(row) == "table" and type(row.Name) == "string" then
					names[row.Name] = true
				end
			end
		end
		return names
	end
	-- Her arena by its parts: { Pieces, Meshes, Apart, Unknown, OnLanes, InHerSpace, Lights }. Judged by each part's box as the
	-- server's c_meshes judges the table: nothing between MAGE_SLACK and MAGE_CEILING over the deck reaches into r < 126 (the lane
	-- band, 70 to 126, and inside it her space).
	local function scanMageArena(arena, Arena, data)
		local rows = type(data) == "table" and type(data.Meshes) == "table" and data.Meshes or {}
		local apart = apartNames(data)
		local out = { Pieces = 0, Meshes = 0, Apart = 0, Unknown = {}, OnLanes = {}, InHerSpace = {}, Lights = 0 }
		local inner, outer = Arena.InnerRadius, Arena.InnerRadius + Arena.Width
		for _, d in arena:GetDescendants() do
			if d:IsA("BasePart") then
				if rows[d.Name] == nil then
					if apart[d.Name] or d:GetAttribute("Pool") == true then
						out.Apart += 1
					else
						table.insert(out.Unknown, d.Name)
					end
				else
					out.Pieces += 1
					out.Meshes += d:IsA("MeshPart") and 1 or 0
					local rMin, rMax, top, bottom = math.huge, 0, -math.huge, math.huge
					for _, c in boxOf(d) do
						local r = Vector2.new(c.X - Arena.Center.X, c.Z - Arena.Center.Z).Magnitude
						rMin, rMax = math.min(rMin, r), math.max(rMax, r)
						top, bottom = math.max(top, c.Y), math.min(bottom, c.Y)
					end
					-- nearest distance from the axis to an upright box, exactly; a tilted one by its centre's reach
					if d.CFrame.UpVector.Y > 0.9999 then
						local o = d.CFrame:PointToObjectSpace(Vector3.new(Arena.Center.X, d.Position.Y, Arena.Center.Z))
						local half = d.Size / 2
						local dx, dz = math.max(0, math.abs(o.X) - half.X), math.max(0, math.abs(o.Z) - half.Z)
						rMin = math.min(rMin, math.sqrt(dx * dx + dz * dz))
					else
						local centre =
							Vector2.new(d.Position.X - Arena.Center.X, d.Position.Z - Arena.Center.Z).Magnitude
						rMin = math.min(rMin, math.max(0, centre - Vector2.new(d.Size.X, d.Size.Z).Magnitude / 2))
					end
					local inHeight = top > Arena.Y + MAGE_SLACK + 1e-3 and bottom < Arena.Y + MAGE_CEILING - 1e-3
					if inHeight and rMax > inner + 0.01 and rMin < outer - 0.01 then
						table.insert(out.OnLanes, d.Name)
					elseif inHeight and rMin < inner then
						table.insert(out.InHerSpace, d.Name)
					end
				end
			end
		end
		local folder = workspace:FindFirstChild("BossArenaPreview")
		local effects = folder and folder:FindFirstChild("BossEffects", true)
		for _, d in folder and folder:GetDescendants() or {} do
			if d:IsA("Light") and not (effects and d:IsDescendantOf(effects)) then
				out.Lights += 1
			end
		end
		return out
	end
	-- The C mesh contract (above): { Triangles, Unknown (MeshParts not from a row), Miscounted, WrongKind, Rows, Uploaded }.
	local function mageMeshContract(arena, data)
		local rows = type(data) == "table" and type(data.Meshes) == "table" and data.Meshes or {}
		local byId, seen, out =
			{}, {}, { Triangles = 0, Unknown = {}, Miscounted = {}, WrongKind = {}, Rows = 0, Uploaded = 0 }
		for key, row in rows do
			out.Rows += 1
			seen[key] = 0
			if type(row) == "table" and type(row.Asset) == "number" and row.Asset > 0 then
				byId[tostring(row.Asset)] = key
				out.Uploaded += 1
			end
		end
		for _, d in arena:GetDescendants() do
			if d:IsA("MeshPart") and d.MeshId ~= "" then
				local key = byId[assetDigits(d.MeshId) or ""]
				if key then
					out.Triangles += tonumber(rows[key].Triangles) or math.huge
				else
					table.insert(out.Unknown, d.Name .. ":" .. d.MeshId)
				end
			end
			if d:IsA("BasePart") and seen[d.Name] ~= nil then
				seen[d.Name] += 1
				local row = rows[d.Name]
				local uploaded = type(row.Asset) == "number" and row.Asset > 0
				local isMesh = d:IsA("MeshPart") and assetDigits(d.MeshId) == tostring(row.Asset)
				if uploaded ~= isMesh then
					table.insert(out.WrongKind, d.Name .. (uploaded and ":not_its_mesh" or ":mesh_not_stand_in"))
				elseif not uploaded and typeof(row.Size) == "Vector3" and (d.Size - row.Size).Magnitude > 0.05 then
					table.insert(out.WrongKind, d.Name .. ":stand_in_size")
				end
			end
		end
		for key, row in rows do
			local want = type(row) == "table" and type(row.Placed) == "table" and #row.Placed or -1
			if seen[key] ~= want then
				table.insert(out.Miscounted, ("%s:%d/%d"):format(key, seen[key], want))
			end
		end
		return out
	end
	-- The budget and geometry checks shared by ui_boss_mage_arena and its stand-in run.
	local function checkMageArena(res, tag, arena, Arena, data)
		local scan = scanMageArena(arena, Arena, data)
		h.check(
			res,
			tag .. "_pieces",
			scan.Pieces,
			"<= " .. MAGE_ARENA_PIECES_MAX,
			scan.Pieces > 0 and scan.Pieces <= MAGE_ARENA_PIECES_MAX
		)
		h.checkList(res, tag .. "_no_parts_outside_table", scan.Unknown)
		h.checkList(res, tag .. "_lanes_clear", scan.OnLanes)
		h.checkList(res, tag .. "_her_space_clear", scan.InHerSpace)
		h.check(
			res,
			tag .. "_lights",
			scan.Lights,
			"<= " .. MAGE_ARENA_LIGHTS_MAX,
			scan.Lights <= MAGE_ARENA_LIGHTS_MAX
		)
		local mesh = mageMeshContract(arena, data)
		h.check(res, tag .. "_mesh_rows", mesh.Rows, "> 0", mesh.Rows > 0)
		h.checkList(res, tag .. "_meshes_from_late_data", mesh.Unknown)
		h.checkList(res, tag .. "_rows_placed_once_each", mesh.Miscounted)
		h.checkList(res, tag .. "_mesh_or_stand_in", mesh.WrongKind)
		h.check(
			res,
			tag .. "_triangles",
			mesh.Triangles,
			"<= " .. MAGE_ARENA_TRIANGLES_MAX,
			mesh.Triangles <= MAGE_ARENA_TRIANGLES_MAX
		)
		return scan, mesh
	end

	-- Per-boss texts, the versus portrait and the Crushed status.
	function scenarios.ui_boss_mage(res)
		h.waitGuis()
		local Catalog, Art = optional("BossCatalog"), optional("BossMageArt")
		check(res, "mage_catalog_loads", Catalog ~= nil, true)
		check(res, "mage_art_loads", Art ~= nil, true)
		local hp = Cfg.HpPerPlayer
		local savedStatus = h.player:GetAttribute("BossStatus")
		local ok, err = xpcall(function()
			setup(res, "boss_ui_gear:2")
			state(res, "Idle", 0)
			boss(res, MAGE)
			state(res, "Prep", 5, 0, 0, false)
			check(res, "mage_invite_shown", waitShown(INVITE, true), true)
			check(
				res,
				"mage_invite_title",
				waitIs(function()
					return hasText(INVITE, INVITE_TITLE) ~= nil
				end, true),
				true
			)
			check(res, "mage_invite_hint", hasText(INVITE, INVITE_HINT) ~= nil, true)

			state(res, "Prep", 5, hp, hp, true, 1234)
			check(res, "mage_team_hud_shown", waitShown(HUD, true), true)
			local portrait = h.find(HUD .. "/RagaPortrait")
			check(
				res,
				"mage_versus_portrait",
				waitIs(function()
					return portrait and portrait.Image
				end, Art and Art.Portrait),
				Art and Art.Portrait
			)

			state(res, "Prep", Cfg.PrepSeconds - 0.5, hp, hp, true, 100)
			waitShown(HUD, true)
			state(res, "Fight", "keep", hp, hp, true, 100)
			check(res, "mage_bar_shown", waitShown(BAR, true), true)
			check(
				res,
				"mage_warning_text",
				waitIs(function()
					return hasText(WARNING, WARNING_TEXT) ~= nil
				end, true),
				true
			)
			check(
				res,
				"mage_bar_title",
				waitIs(function()
					return textOf(BAR .. "/Title")
				end, NAME),
				NAME
			)

			state(res, "Fight", Cfg.PrepSeconds + Cfg.IntroSeconds + 5, hp, hp, true, 100)
			local now = workspace:GetServerTimeNow()
			h.player:SetAttribute(
				"BossStatus",
				HttpService:JSONEncode({ { Id = "Crushed", EndsAt = now + 12, Count = 1 } })
			)
			local CELL = BAR .. "/Status/Status_Crushed"
			check(res, "mage_crushed_shown", waitShown(CELL, true), true)
			local cell = h.find(CELL)
			local icon, seconds = cell and cell:FindFirstChild("Icon"), cell and cell:FindFirstChild("Seconds")
			check(res, "mage_crushed_icon_is_image", icon ~= nil and icon:IsA("ImageLabel"), true)
			check(res, "mage_crushed_icon_art", icon and icon.Image, Art and Art.StatusCrushed)
			local text = seconds and seconds:IsA("TextLabel") and seconds.Text or ""
			check(res, "mage_crushed_seconds_format", string.match(text, "^%d+s$") ~= nil, true)
			h.player:SetAttribute("BossStatus", nil)

			-- Back to Big Raga: his texts return with the attribute.
			boss(res, nil)
			check(
				res,
				"raga_bar_title_back",
				waitIs(function()
					return textOf(BAR .. "/Title")
				end, "Big Raga"),
				"Big Raga"
			)
		end, debug.traceback)
		h.check(res, "mage_checks_completed", ok and "yes" or tostring(err), "yes", ok)
		h.player:SetAttribute("BossStatus", savedStatus)
		setup(res, "restore:boss_ui")
	end

	-- Every visible GuiObject under `path` sits inside BossesPanel's rect (2 px slack); returns the names that do not.
	local function outsidePanel(path)
		local panel, root = h.find(BOSSES), h.find(path)
		local out = {}
		if not (panel and root) then
			return { "missing " .. path }
		end
		local p = h.rect(panel)
		for _, d in root:GetDescendants() do
			if d:IsA("GuiObject") and h.visible(d) then
				local r = h.rect(d)
				if r.x < p.x - 2 or r.y < p.y - 2 or r.x + r.w > p.x + p.w + 2 or r.y + r.h > p.y + p.h + 2 then
					table.insert(out, d.Name)
				end
			end
		end
		return out
	end
	local function cardOf(id)
		return h.find(CARDS .. "/Card_" .. id)
	end
	-- The pill's words: its Text child draws them (Pill.Text itself may be blank).
	local function pillOf(card)
		local child = textOf(card .. "/Pill/Text")
		return child ~= "" and child or textOf(card .. "/Pill")
	end
	local function stateOf(id)
		local card = cardOf(id)
		return card and card:GetAttribute("State")
	end

	-- After the real press (UiSpec.Clicks boss_mage_button; her event in Prep, the player outside): her card is the live one.
	function after.boss_mage_panel_casting(res)
		check(res, "mage_panel_opens", waitShown(BOSSES, true), true)
		local card = CARDS .. "/Card_" .. MAGE
		check(
			res,
			"mage_card_live",
			waitIs(function()
				return stateOf(MAGE)
			end, "Live"),
			"Live"
		)
		check(res, "mage_card_large", cardOf(MAGE) and cardOf(MAGE):GetAttribute("Large"), true)
		check(res, "mage_card_tag_live", textOf(card .. "/Tag"), "LIVE")
		check(res, "mage_card_pill_left", string.match(pillOf(card), "^%d+:%d%d left$") ~= nil, true)
		check(res, "mage_card_go_shown", shown(card .. "/Go"), true)
		local go = h.find(card .. "/Go")
		check(res, "mage_card_go_active", go ~= nil and go.Active, true)
		check(res, "raga_card_other_in_her_event", stateOf("boss_raga"), "Other")
		check(res, "raga_card_dimmed_in_her_event", shown(CARDS .. "/Card_boss_raga/Dim"), true)
		check(res, "raga_card_no_go", shown(CARDS .. "/Card_boss_raga/Go"), false)
		check(res, "spawn_note_in_event", shown(BOSSES .. "/SpawnBox/SpawnNote"), true)
		local action = h.find(BOSSES .. "/BossAction")
		check(res, "spawn_action_inactive_in_event", action ~= nil and action.Active, false)
		h.checkList(res, "cards_inside_panel_live", outsidePanel(CARDS))
	end

	-- After the real press (UiSpec.Clicks boss_cards_next_mage): no event, her card announced next.
	function after.boss_cards_next_mage(res)
		check(res, "cards_panel_opens", waitShown(BOSSES, true), true)
		local card = CARDS .. "/Card_" .. MAGE
		check(
			res,
			"mage_card_next",
			waitIs(function()
				return stateOf(MAGE)
			end, "Next"),
			"Next"
		)
		check(res, "mage_card_next_large", cardOf(MAGE) and cardOf(MAGE):GetAttribute("Large"), true)
		check(res, "mage_card_tag_next", textOf(card .. "/Tag"), "NEXT")
		check(res, "mage_card_tag_shown", shown(card .. "/Tag"), true)
		local pill = pillOf(card)
		check(res, "mage_card_pill_next_event", string.match(pill, "^Next event in %d+:%d%d$") ~= nil, true)
		check(res, "mage_card_no_go_idle", shown(card .. "/Go"), false)
		check(res, "raga_card_other", stateOf("boss_raga"), "Other")
		check(res, "raga_card_not_large", cardOf("boss_raga") and cardOf("boss_raga"):GetAttribute("Large"), false)
		check(res, "raga_card_pill_not_this_time", pillOf(CARDS .. "/Card_boss_raga"), "Not this time")
		check(res, "raga_card_dimmed", shown(CARDS .. "/Card_boss_raga/Dim"), true)
		check(res, "raga_card_details_shown", shown(CARDS .. "/Card_boss_raga/Details"), true)
		check(res, "spawn_box_note", textOf(BOSSES .. "/SpawnBox/Note"), SPAWN_NOTE)
		check(res, "spawn_box_note_shown", shown(BOSSES .. "/SpawnBox/Note"), true)
		check(res, "spawn_note_hidden_idle", shown(BOSSES .. "/SpawnBox/SpawnNote"), false)
		check(res, "spawn_action_idle", textOf(BOSSES .. "/BossAction"), "Spawn boss 149 R$")
		h.checkList(res, "cards_inside_panel_next", outsidePanel(CARDS))
		h.checkList(res, "spawn_box_inside_panel", outsidePanel(BOSSES .. "/SpawnBox"))
	end

	-- After her card's Details press (UiSpec.Clicks boss_mage_details): her chest's table over the cards, no Big Raga line.
	function after.boss_mage_details_open(res)
		check(res, "mage_details_shown", waitShown(BOSSES .. "/BossDetails", true), true)
		local details = BOSSES .. "/BossDetails"
		local chest = RelicConfig.Chests[MAGE_CHEST]
		check(res, "mage_details_column_shown", shown(details .. "/Card_" .. MAGE_CHEST), true)
		check(res, "mage_details_title", textOf(details .. "/Title_" .. MAGE_CHEST), chest and chest.Name)
		check(res, "mage_details_raga_column_hidden", shown(details .. "/Title_relic_chest_raga"), false)
		local sum, off = 0, {}
		for _, row in RelicConfig.ChestOdds(MAGE_CHEST) do
			local path = details .. "/Mage_" .. row.Id
			local percent = tonumber(string.match(textOf(path), "([%d%.]+)%%"))
			h.check(res, "mage_details_odds_" .. row.Id, percent, row.Odds, percent == row.Odds)
			sum += percent or 0
			if not shown(path) then
				table.insert(off, row.Id)
			end
		end
		h.check(res, "mage_details_sum_100", sum, 100, math.abs(sum - 100) < 1e-6)
		h.checkList(res, "mage_details_rows_shown", off)
		local raga = {}
		for _, d in h.find(details) and h.find(details):GetDescendants() or {} do
			if d:IsA("TextLabel") and h.visible(d) and string.find(d.Text, "Big Raga", 1, true) then
				table.insert(raga, d.Name)
			end
		end
		h.checkList(res, "mage_details_no_raga_line", raga)
		h.checkList(res, "mage_details_inside_panel", outsidePanel(details))
	end

	-- The cards' built parts (BOSS_EVENT_SPEC "Bosses cards", draft B). States and texts are the Afters above: only a real press
	-- opens the popup.
	function scenarios.ui_boss_cards(res)
		h.waitGuis()
		local Catalog = optional("BossCatalog")
		check(res, "cards_catalog_loads", Catalog ~= nil, true)
		if not Catalog then
			return
		end
		check(res, "cards_frame_present", h.find(CARDS) ~= nil, true)
		check(res, "spawn_box_present", h.find(BOSSES .. "/SpawnBox") ~= nil, true)
		check(res, "spawn_box_note_text", textOf(BOSSES .. "/SpawnBox/Note"), SPAWN_NOTE)
		check(res, "details_back_present", h.find(BOSSES .. "/BossDetails/Back") ~= nil, true)
		for _, gone in { "Status", "DetailsHeading" } do
			check(res, "cards_replace_" .. gone, h.find(BOSSES .. "/" .. gone), nil)
		end
		for _, id in Catalog.Order do
			local row = Catalog.Get(id)
			local card = CARDS .. "/Card_" .. id
			check(res, "card_present_" .. id, h.find(card) ~= nil, true)
			for _, part in { "Portrait", "Title", "Phases", "Tag", "Pill", "Details", "Rewards", "Dim" } do
				check(res, ("card_%s_has_%s"):format(id, part), h.find(card .. "/" .. part) ~= nil, true)
			end
			local portrait = h.find(card .. "/Portrait")
			check(res, "card_portrait_" .. id, portrait and portrait:IsA("ImageLabel") and portrait.Image, row.Portrait)
			check(res, "card_title_" .. id, textOf(card .. "/Title"), row.Name)
			check(res, "card_phases_" .. id, textOf(card .. "/Phases"), row.Stages == 1 and "1 phase" or "2 phases")
			for _, chest in row.Chests or {} do
				local reward = h.find(card .. "/Rewards/Reward_" .. chest)
				check(res, ("card_%s_reward_%s"):format(id, chest), reward ~= nil, true)
				local count = reward and reward:FindFirstChild("Count", true)
				check(res, ("card_%s_reward_%s_count"):format(id, chest), count and count.Text, "1x")
			end
			check(res, "card_reward_money_" .. id, h.find(card .. "/Rewards/Reward_Money") ~= nil, true)
			check(res, "card_reward_gems_" .. id, h.find(card .. "/Rewards/Reward_Gems") ~= nil, row.Stages >= 2)
		end
		check(res, "card_mage_one_chest", h.find(CARDS .. "/Card_" .. MAGE .. "/Rewards/Reward_relic_chest_raga"), nil)
		-- Her chest's column in BossDetails, built once (texts are there before any press).
		local details = BOSSES .. "/BossDetails"
		check(res, "details_mage_column", h.find(details .. "/Card_" .. MAGE_CHEST) ~= nil, true)
		local sum = 0
		for _, row in RelicConfig.ChestOdds(MAGE_CHEST) do
			sum += tonumber(string.match(textOf(details .. "/Mage_" .. row.Id), "([%d%.]+)%%")) or 0
		end
		h.check(res, "details_mage_rows_sum_100", sum, 100, math.abs(sum - 100) < 1e-6)
		-- Design doc 4.38 (owner 2026-11-11): every chest rolls its own Sidekick, shown as its own odds row; never Raga's here.
		check(res, "details_mage_sidekick_row", h.find(details .. "/Mage_side_mage") ~= nil, true)
		check(
			res,
			"details_mage_sidekick_odds",
			string.find(textOf(details .. "/Mage_side_mage"), "0.001%", 1, true) ~= nil,
			true
		)
		check(res, "details_mage_no_raga_row", h.find(details .. "/Mage_side_raga"), nil)
	end

	-- The Stone Golem's bar under hers (BOSS_EVENT_SPEC "The Elf Mage": about 60% of her bar, proposed).
	function scenarios.ui_boss_golem(res)
		h.waitGuis()
		local hp = Cfg.HpPerPlayer
		local ok, err = xpcall(function()
			setup(res, "boss_ui_gear:2")
			state(res, "Idle", 0)
			boss(res, MAGE)
			state(res, "Fight", Cfg.PrepSeconds + Cfg.IntroSeconds + 5, hp, hp, true, 100)
			check(res, "golem_her_bar_shown", waitShown(BAR, true), true)
			check(res, "golem_bar_hidden_without_golem", shown(MINION), false)
			setup(res, "boss_ui_minion:640,1000")
			check(res, "golem_bar_shown", waitShown(MINION, true), true)
			check(
				res,
				"golem_bar_title",
				waitIs(function()
					return textOf(MINION .. "/Title")
				end, GOLEM_NAME),
				GOLEM_NAME
			)
			check(
				res,
				"golem_bar_value",
				waitIs(function()
					return textOf(MINION .. "/Value")
				end, "640/1,000"),
				"640/1,000"
			)
			check(res, "golem_bar_fill_present", h.find(MINION .. "/Track/Fill") ~= nil, true)
			check(res, "golem_her_bar_dims", waitShown(BAR .. "/Track/Dim", true), true)
			local bar, mini = h.find(BAR), h.find(MINION)
			if bar and mini then
				local a, b = h.rect(bar), h.rect(mini)
				h.check(res, "golem_bar_width_0_6", b.w, 0.6 * a.w, math.abs(b.w - 0.6 * a.w) <= 2)
				h.check(res, "golem_bar_height_0_6", b.h, 0.6 * a.h, math.abs(b.h - 0.6 * a.h) <= 2)
				local centre = (b.x + b.w / 2) - (a.x + a.w / 2)
				h.check(res, "golem_bar_centred", centre, "0 +- 2", math.abs(centre) <= 2)
				h.check(res, "golem_bar_under_hers", b.y, ">= " .. (a.y + a.h), b.y >= a.y + a.h - 1)
				for _, path in { BAR .. "/Status", ROOT .. "/DropList", ROOT .. "/LeaveButton" } do
					local other = h.find(path)
					if other and shown(path) then
						check(res, "golem_bar_clear_of_" .. path, crossing(b, h.rect(other)), false)
					end
				end
			end
			setup(res, "boss_ui_minion:none")
			check(res, "golem_bar_hides", waitShown(MINION, false), false)
			check(res, "golem_her_bar_dim_hides", waitShown(BAR .. "/Track/Dim", false), false)
		end, debug.traceback)
		h.check(res, "golem_checks_completed", ok and "yes" or tostring(err), "yes", ok)
		setup(res, "boss_ui_minion:none")
		state(res, "Idle", 0)
		setup(res, "restore:boss_ui")
	end

	-- Her staff on the Dodge bar; Raga keeps his wheel. No bar while the golem stands (her clock is stopped).
	function scenarios.ui_boss_mage_dodge(res)
		local Art = optional("BossMageArt")
		check(res, "mage_art_loads", Art ~= nil, true)
		local hp = Cfg.HpPerPlayer
		local lead = BossDodge.SweepFor(1) * 0.5
		local ok, err = xpcall(function()
			local index, at = firstMoment("Lightning")
			check(res, "mage_lightning_moment_found", index ~= nil, true)
			if index then
				state(res, "Idle", 0)
				boss(res, MAGE)
				state(res, "Fight", Cfg.PrepSeconds + Cfg.IntroSeconds + at - lead, hp, hp, true, 100)
				check(res, "mage_dodge_bar_shown", waitShown(DODGE, true, lead), true)
				local bar = h.find(DODGE)
				local wheel = bar and bar:FindFirstChild("Wheel")
				check(res, "mage_dodge_staff_icon", wheel and wheel.Image, Art and Art.StaffIcon)
				check(res, "mage_dodge_hit_shows", waitShown(RESULT, true, lead + 1), true)
				check(res, "mage_dodge_hit_words", textOf(RESULT), LIGHTNING_HIT)

				state(res, "Idle", 0)
				boss(res, MAGE)
				setup(res, "boss_ui_minion:640,1000")
				state(res, "Fight", Cfg.PrepSeconds + Cfg.IntroSeconds + at - lead, hp, hp, true, 100)
				check(res, "mage_no_dodge_bar_while_golem", waitShown(DODGE, true, lead + 0.5), false)
				setup(res, "boss_ui_minion:none")
			end
			state(res, "Idle", 0)
			boss(res, nil)
			local ragaAt = BossDodge.Moment(1)
			state(res, "Fight", Cfg.PrepSeconds + Cfg.IntroSeconds + ragaAt - lead, hp, hp, true, 100)
			check(res, "raga_dodge_bar_shown", waitShown(DODGE, true, lead), true)
			local bar = h.find(DODGE)
			local wheel = bar and bar:FindFirstChild("Wheel")
			check(res, "raga_dodge_wheel_art", wheel and wheel.Image, RelicConfig.WheelArt)
		end, debug.traceback)
		h.check(res, "mage_dodge_checks_completed", ok and "yes" or tostring(err), "yes", ok)
		setup(res, "boss_ui_minion:none")
		state(res, "Idle", 0)
		setup(res, "restore:boss_ui")
	end

	-- One golem attack's circles, watched frame by frame: attack k of a golem standing from now. presses[c] = seconds from circle
	-- c's beat to press it (nil: never pressed).
	local function watchAttack(res, Osu, k, presses, inWait)
		local hp = Cfg.HpPerPlayer
		state(res, "Idle", 0)
		boss(res, MAGE)
		state(res, "Fight", Cfg.PrepSeconds + Cfg.IntroSeconds + 40, hp, hp, true, 100)
		if inWait then
			setup(res, "boss_ui_wait:30") -- after the state: boss_ui_state:Idle clears it
		end
		local before = ReplicatedStorage:GetAttribute("BossMinionStart")
		setup(res, "boss_ui_minion:640,1000")
		local startAt = ReplicatedStorage:GetAttribute("BossMinionStart")
		local deadline = os.clock() + SHOW_WAIT
		while (type(startAt) ~= "number" or startAt == before) and os.clock() < deadline do
			task.wait(0.05)
			startAt = ReplicatedStorage:GetAttribute("BossMinionStart")
		end
		startAt = startAt or workspace:GetServerTimeNow()
		local name = k % 2 == 1 and "Slam" or "Sweep"
		local moment = startAt + GOLEM_FIRST + GOLEM_EVERY * (k - 1)
		local rows = Osu.Circles(h.player.UserId, startAt, k)
		local seen = { Shown = {}, Rect = {}, RingFirst = {}, RingBeat = {}, BeatGap = {}, Pressed = {}, Name = name }
		local Art = optional("BossMageArt") or {}
		local hitText = name == "Slam" and SLAM_HIT or SWEEP_HIT
		local function scanImages(root)
			for _, d in root and root:GetDescendants() or {} do
				if (d:IsA("ImageLabel") or d:IsA("ImageButton")) and h.visible(d) then
					seen.Hit = seen.Hit or (Art.OsuHit ~= nil and d.Image == Art.OsuHit)
					seen.Miss = seen.Miss or (Art.OsuMiss ~= nil and d.Image == Art.OsuMiss)
				end
			end
		end
		local function scanTexts(root)
			for _, d in root and root:GetDescendants() or {} do
				if d:IsA("TextLabel") and h.visible(d) then
					if d.Text == DODGE_TEXT then
						seen.Gold = seen.Gold or d.TextColor3
					elseif d.Text == hitText then
						seen.Red = seen.Red or d.TextColor3
					elseif d.Text == CAPTIONS[name] then
						seen.Caption = true
					elseif d.Text == CAPTIONS.Slam or d.Text == CAPTIONS.Sweep then
						seen.WrongCaption = d.Text
					end
				end
			end
		end
		while workspace:GetServerTimeNow() < moment + 1.2 do
			local now = workspace:GetServerTimeNow()
			local gui = h.find(OSU)
			seen.DodgeBar = seen.DodgeBar or shown(DODGE)
			for c, row in rows do
				local circle = h.find(OSU .. "/Circle" .. c)
				local beat = moment - row.Lead
				if circle and shown(OSU .. "/Circle" .. c) then
					local ring = circle:FindFirstChild("Ring")
					local ratio = ring
						and ring:IsA("GuiObject")
						and circle.AbsoluteSize.X > 0
						and ring.AbsoluteSize.X / circle.AbsoluteSize.X
					if not seen.Shown[c] then
						seen.Shown[c] = now
						seen.RingFirst[c] = ratio
					end
					local gap = math.abs(now - beat)
					if seen.BeatGap[c] == nil or gap < seen.BeatGap[c] then
						seen.BeatGap[c], seen.RingBeat[c], seen.Rect[c] = gap, ratio, h.rect(circle)
					end
				end
				local offset = presses[c]
				if offset and not seen.Pressed[c] and now >= beat + offset then
					local press = circle and circle:FindFirstChild("Press")
					seen.Pressed[c] = now
					if press and press:IsA("BindableEvent") then
						press:Fire()
					end
				end
			end
			seen.ExtraCircle = seen.ExtraCircle or shown(OSU .. "/Circle4")
			scanImages(gui)
			scanTexts(gui)
			scanTexts(h.find("RacerBossDodge"))
			RunService.Heartbeat:Wait()
		end
		return seen, rows, moment
	end

	local function spyLog()
		local raw = ReplicatedStorage:GetAttribute("UiTestBossOsuLog")
		local ok, list = pcall(HttpService.JSONDecode, HttpService, raw or "[]")
		return ok and list or {}
	end

	function scenarios.ui_boss_osu(res)
		h.waitGuis()
		local Osu, Art = optional("BossOsu"), optional("BossMageArt")
		check(res, "osu_module_loads", Osu ~= nil, true)
		check(res, "mage_art_loads", Art ~= nil, true)
		if not Osu then
			return
		end
		local ok, err = xpcall(function()
			setup(res, "boss_ui_osu_spy")
			check(
				res,
				"osu_gui_present",
				waitIs(function()
					return h.find(OSU) ~= nil
				end, true),
				true
			)

			-- The golem's first attack (its slam), all three on the beat: dodged.
			local seen, rows, moment = watchAttack(res, Osu, 1, { 0, 0, 0 })
			check(res, "osu_no_dodge_bar", seen.DodgeBar == true, false)
			check(res, "osu_three_circles_only", seen.ExtraCircle == true, false)
			check(res, "osu_caption_slam", seen.Caption == true, true)
			check(res, "osu_caption_not_sweep", seen.WrongCaption, nil)
			local view = workspace.CurrentCamera.ViewportSize
			local touchOnly = UserInputService.TouchEnabled
				and not UserInputService.MouseEnabled
				and not UserInputService.KeyboardEnabled
			local share = (view.Y < PHONE_MAX_HEIGHT or touchOnly) and DIAMETER_PHONE or DIAMETER
			local hud = {}
			for _, path in { BAR, MINION, ROOT .. "/DropList", ROOT .. "/LeaveButton", "RacerHud/Level/Team" } do
				local object = h.find(path)
				if object and shown(path) then
					hud[path] = h.rect(object)
				end
			end
			check(res, "osu_golem_bar_judged", hud[MINION] ~= nil, true)
			local lastShown = -math.huge
			for c = 1, 3 do
				local want = moment - rows[c].Lead - Osu.ApproachSeconds
				local got = seen.Shown[c]
				h.check(
					res,
					"osu_circle_" .. c .. "_appears_on_time",
					got and got - want or "never shown",
					"0 +- " .. SHOW_SLACK,
					got ~= nil and math.abs(got - want) <= SHOW_SLACK
				)
				check(res, "osu_circle_" .. c .. "_in_order", got ~= nil and got > lastShown, true)
				lastShown = got or lastShown
				local r = seen.Rect[c]
				if r then
					local px = share * view.Y
					h.check(res, "osu_circle_" .. c .. "_size", r.h, ">= " .. px, r.h >= px - 1 and r.w >= px - 1)
					local inside = r.x >= MIDDLE * view.X
						and r.x + r.w <= (1 - MIDDLE) * view.X
						and r.y >= MIDDLE * view.Y
						and r.y + r.h <= (1 - MIDDLE) * view.Y
					check(res, "osu_circle_" .. c .. "_in_middle_60", inside, true)
					for path, other in hud do
						check(res, "osu_circle_" .. c .. "_clear_of_" .. path, crossing(r, other), false)
					end
					for j = 1, c - 1 do
						local o = seen.Rect[j]
						if o then
							local d = (Vector2.new(r.x + r.w / 2, r.y + r.h / 2) - Vector2.new(
								o.x + o.w / 2,
								o.y + o.h / 2
							)).Magnitude
							local need = math.max(r.h, o.h)
							h.check(res, ("osu_circles_%d_%d_apart"):format(j, c), d, ">= " .. need, d >= need - 1)
						end
					end
				end
				local first, beat = seen.RingFirst[c], seen.RingBeat[c]
				h.check(
					res,
					"osu_ring_" .. c .. "_starts_wide",
					first or "no Ring",
					">= " .. RING_START_MIN,
					type(first) == "number" and first >= RING_START_MIN
				)
				h.check(
					res,
					"osu_ring_" .. c .. "_meets_circle_at_beat",
					beat or "no Ring",
					"1 +- " .. RING_BEAT_SLACK,
					type(beat) == "number" and math.abs(beat - 1) <= RING_BEAT_SLACK
				)
			end
			local log = spyLog()
			local per = {}
			for _, entry in log do
				per[entry[2]] = (per[entry[2]] or 0) + 1
				check(res, "osu_press_attack_" .. tostring(entry[2]), entry[1], 1)
				local pressed = seen.Pressed[entry[2]]
				h.check(
					res,
					"osu_press_stamp_" .. tostring(entry[2]),
					pressed and entry[3] and entry[3] - pressed or "none",
					"0 +- " .. STAMP_SLACK,
					pressed ~= nil and type(entry[3]) == "number" and math.abs(entry[3] - pressed) <= STAMP_SLACK
				)
			end
			for c = 1, 3 do
				check(res, "osu_press_once_circle_" .. c, per[c], 1)
			end
			check(res, "osu_hit_art_shown", seen.Hit == true, true)
			local gold = seen.Gold
			check(res, "osu_dodged_gold_text", gold ~= nil and gold.R > 0.85 and gold.G > 0.6 and gold.B < 0.45, true)
			check(res, "osu_dodged_no_hit_text", seen.Red ~= nil, false)

			-- The second attack (its sweep): one early press, one never pressed: missed and hit, sweep texts.
			setup(res, "boss_ui_osu_spy") -- a fresh log
			seen = watchAttack(res, Osu, 2, { 0, -0.45 })
			check(res, "osu_caption_sweep", seen.Caption == true, true)
			check(res, "osu_miss_art_shown", seen.Miss == true, true)
			local red = seen.Red
			check(res, "osu_miss_sweep_hit_text_red", red ~= nil and red.R > 0.9 and red.G < 0.3, true)
			check(res, "osu_miss_no_gold", seen.Gold ~= nil, false)
			log = spyLog()
			check(res, "osu_miss_presses_sent", #log, 2)
			check(res, "osu_miss_press_attack_2", log[1] and log[1][1], 2)

			-- In the wait: no circles.
			seen = watchAttack(res, Osu, 1, {}, true)
			check(res, "osu_hidden_in_wait", next(seen.Shown) ~= nil, false)
			setup(res, "boss_ui_wait:none")
		end, debug.traceback)
		h.check(res, "osu_checks_completed", ok and "yes" or tostring(err), "yes", ok)
		setup(res, "boss_ui_minion:none")
		state(res, "Idle", 0)
		setup(res, "restore:boss_ui")
	end

	function scenarios.ui_boss_mage_rewards(res)
		h.waitGuis()
		local ok, err = xpcall(function()
			setup(res, "boss_ui_gear:1")
			state(res, "Idle", 0)
			setup(res, "boss_phase2_rewards:Defeated:1234567:true:false:false:0.12:" .. MAGE)
			check(res, "mage_rewards_shown", waitShown(POPUP, true), true)
			check(
				res,
				"mage_rewards_title",
				waitIs(function()
					return textOf(POPUP .. "/Header/Title")
				end, DEFEATED_TITLE),
				DEFEATED_TITLE
			)
			-- Her chest's art, Phase 1's Money, no Gems (RELIC_SPEC "The Elf Mage's drops").
			local mageChest = POPUP .. "/Rewards/Chest_" .. MAGE_CHEST
			check(res, "mage_rewards_chest_shown", waitShown(mageChest, true), true)
			local art = h.find(mageChest)
			local chestRow = RelicConfig.Chests[MAGE_CHEST]
			check(res, "mage_rewards_chest_art", art and art.Image, chestRow and chestRow.Image)
			check(res, "mage_rewards_no_raga_chest", shown(POPUP .. "/Rewards/Chest_relic_chest_raga"), false)
			check(res, "mage_rewards_money_shown", shown(POPUP .. "/Rewards/Money"), true)
			check(res, "mage_rewards_no_gems", shown(POPUP .. "/Rewards/Gems"), false)
			setup(res, "boss_phase2_rewards:Defeated:1234567:true:false:false:0.12")
			check(
				res,
				"raga_rewards_title_kept",
				waitIs(function()
					return textOf(POPUP .. "/Header/Title")
				end, "Raga Defeated!"),
				"Raga Defeated!"
			)
			check(res, "raga_rewards_chest_kept", waitShown(POPUP .. "/Rewards/Chest_relic_chest_raga", true), true)
			check(res, "raga_rewards_no_mage_chest", shown(mageChest), false)
			boss(res, MAGE)
			state(res, "Fight", Cfg.PrepSeconds + Cfg.IntroSeconds + 5, Cfg.HpPerPlayer, Cfg.HpPerPlayer, true)
			waitShown(POPUP, false)
			-- Owner 2026-11-11: the drop list is hidden for now, for her too; her odds stay in the Bosses popup's Details.
			check(res, "mage_drop_list_hidden", waitShown(ROOT .. "/DropList", true), false)
			boss(res, nil)
		end, debug.traceback)
		h.check(res, "mage_rewards_checks_completed", ok and "yes" or tostring(err), "yes", ok)
		state(res, "Idle", 0)
		setup(res, "restore:boss_ui")
	end

	-- Her arena, the golem and her effects.
	function scenarios.ui_boss_mage_vfx(res)
		setup(res, "boss_ui_gear:2")
		local loaded, Poses = pcall(function()
			-- Design doc 7 "Join size": not at join; the boss setup publishes it, as a real event does.
			return require(
				ReplicatedStorage:WaitForChild("LateData", BUILD_WAIT):WaitForChild("BossMagePoses", BUILD_WAIT)
			)
		end)
		Poses = loaded and type(Poses) == "table" and Poses or nil
		check(res, "mage_poses_loads", Poses ~= nil, true)
		if not Poses then
			setup(res, "restore:boss_ui")
			return
		end
		local function inArena(name)
			local folder = workspace:FindFirstChild("BossArenaPreview")
			return folder and folder:FindFirstChild(name, true)
		end
		local function waitFor(fn, seconds)
			local deadline = os.clock() + seconds
			local value = fn()
			while not value and os.clock() < deadline do
				task.wait(0.05)
				value = fn()
			end
			return value
		end
		local function shownParts(model)
			local n = 0
			for _, d in model:GetDescendants() do
				if d:IsA("BasePart") and d.Transparency < 1 then
					n += 1
				end
			end
			return n
		end
		-- Seconds since the spawn at which `move` plays at local time from..to, and holds for `hold` s.
		local function timeOf(move, from, to, hold)
			for s = Cfg.IntroSeconds + 1, Cfg.IntroSeconds + 2 * Poses.CycleSeconds, 0.05 do
				local all = true
				for t = 0, hold, 0.25 do
					local name, localTime = Poses.Schedule(0, s + t)
					all = all and name == move and (t > 0 or (localTime >= from and localTime <= to))
				end
				if all then
					return s
				end
			end
			return nil
		end
		local function peak(name)
			ReplicatedStorage:SetAttribute("BossVfxForce", "")
			task.wait()
			ReplicatedStorage:SetAttribute("BossVfxForce", name)
			local most, stop = 0, os.clock() + PEAK_WATCH
			while os.clock() < stop do
				local effects = inArena("BossEffects")
				local n = 0
				for _, d in effects and effects:GetDescendants() or {} do
					if d:IsA("BasePart") or d:IsA("ParticleEmitter") or d:IsA("Beam") then
						n += 1
					end
				end
				most = math.max(most, n)
				task.wait(0.05)
			end
			return most
		end
		local savedReduce = h.player:GetAttribute("ReduceEffects")
		local ok, err = xpcall(function()
			setup(res, "boss_ui_gear:2")
			h.player:SetAttribute("ReduceEffects", nil)
			state(res, "Idle", 0)
			boss(res, MAGE)
			state(res, "Prep", 5, 4000, 4000, true, 100)
			local mage = waitFor(function()
				return inArena("ElfMage")
			end, BUILD_WAIT)
			local golem = waitFor(function()
				return inArena("Golem")
			end, BUILD_WAIT)
			check(res, "mage_model_present", mage ~= nil and mage:IsA("Model"), true)
			check(res, "golem_model_present", golem ~= nil and golem:IsA("Model"), true)
			check(res, "mage_target_part_present", mage ~= nil and mage:FindFirstChild("Torso", true) ~= nil, true)
			check(
				res,
				"raga_not_built_for_mage",
				waitFor(function()
					return inArena("BigRaga") == nil
				end, SHOW_WAIT),
				true
			)
			-- Her arena's budget (owner 2026-11-30, replaces PRIMITIVE_MAX's 1,150 primitive parts): the C pieces under MageArena
			-- (rows of her late table, meshes or stand-ins) <= 220 and > 0, triangles <= 90,000, lights <= 12; ui_boss_mage_arena
			-- checks the rest of the contract.
			local arenaFolder = inArena("MageArena")
			local arenaConfig = ((optional("BossArenaConfig") or {}).For or function() end)(MAGE)
			local arenaData = mageArenaData(SHOW_WAIT)
			check(res, "mage_arena_built", arenaFolder ~= nil, true)
			if arenaFolder and arenaConfig and arenaData then
				local scan = scanMageArena(arenaFolder, arenaConfig, arenaData)
				h.check(
					res,
					"arena_pieces",
					scan.Pieces,
					"<= " .. MAGE_ARENA_PIECES_MAX,
					scan.Pieces > 0 and scan.Pieces <= MAGE_ARENA_PIECES_MAX
				)
				local tris = mageMeshContract(arenaFolder, arenaData).Triangles
				h.check(
					res,
					"arena_triangles",
					tris,
					"<= " .. MAGE_ARENA_TRIANGLES_MAX,
					tris <= MAGE_ARENA_TRIANGLES_MAX
				)
				h.check(
					res,
					"arena_lights",
					scan.Lights,
					"<= " .. MAGE_ARENA_LIGHTS_MAX,
					scan.Lights <= MAGE_ARENA_LIGHTS_MAX
				)
			else
				h.check(
					res,
					"arena_pieces",
					"no MageArena or no BossMageArena table",
					"<= " .. MAGE_ARENA_PIECES_MAX,
					false
				)
			end
			if not (mage and golem) then
				return
			end

			-- The golem stands only while BossMinionStart is set (the miniboss), and crumbles in her golem_fall row.
			local idleAt = timeOf("idle", 0, math.huge, 1)
			local fallAt = timeOf("golem_fall", 0.2, 0.4, 0.25)
			check(res, "schedule_has_idle", idleAt ~= nil, true)
			check(res, "schedule_has_golem_fall", fallAt ~= nil, true)
			if idleAt then
				state(res, "Fight", Cfg.PrepSeconds + idleAt, 4000, 4000, true, 100)
				task.wait(0.4)
				check(res, "golem_hidden_without_minion", shownParts(golem), 0)
				setup(res, "boss_ui_minion:640,1000")
				check(res, "golem_shown_with_minion", waitFor(function()
					return shownParts(golem) > 0
				end, 2) == true, true)
				setup(res, "boss_ui_minion:none")
				check(res, "golem_hidden_after_minion", waitFor(function()
					return shownParts(golem) == 0
				end, 1) == true, true)
			end
			if fallAt then
				state(res, "Fight", Cfg.PrepSeconds + fallAt, 4000, 4000, true, 100)
				check(res, "golem_shown_in_its_fall", waitFor(function()
					return shownParts(golem) > 0
				end, 0.4) == true, true)
			end

			state(res, "Fight", Cfg.PrepSeconds + (idleAt or Cfg.IntroSeconds + 1), 4000, 4000, true, 100)
			-- Her strikes spread over the 2 s window (owner 2026-11-11): fewer bolts made by +0.1 s than by +2.1 s.
			local function boltCounts()
				local made, n, early = {}, 0, nil
				local start = os.clock()
				while os.clock() - start < 2.1 do
					local holder = inArena("BossEffects")
					for _, d in holder and holder:GetDescendants() or {} do
						if d.Name == "Bolt" and not made[d] then
							made[d] = true
							n += 1
						end
					end
					if early == nil and os.clock() - start >= 0.1 then
						early = n
					end
					task.wait()
				end
				return early or n, n
			end
			ReplicatedStorage:SetAttribute("BossVfxForce", "")
			task.wait()
			ReplicatedStorage:SetAttribute("BossVfxForce", "Lightning")
			local early, late = boltCounts()
			h.check(res, "lightning_strikes_spread", early, "< " .. late, late > 0 and early < late)
			-- The move's strikes as drawn, from the LastStrikes debug field (nil if it never came).
			local Arena = (optional("BossArenaConfig") or {}).For
			Arena = Arena and Arena(MAGE)
			check(res, "mage_arena_config_loads", Arena ~= nil, true)
			local function strikeLog(name)
				ReplicatedStorage:SetAttribute("BossVfxForce", "")
				task.wait()
				local holder = inArena("BossEffects")
				if holder then
					holder:SetAttribute("LastStrikes", nil)
				end
				ReplicatedStorage:SetAttribute("BossVfxForce", name)
				local raw = waitFor(function()
					local now = inArena("BossEffects")
					return now and now:GetAttribute("LastStrikes")
				end, SHOW_WAIT)
				local decoded, log = pcall(HttpService.JSONDecode, HttpService, raw or "")
				return decoded and type(log) == "table" and log or nil
			end
			-- Owner 2026-11-11: 14 strikes at 0, 0.15, ... 1.95 s; per strike `least`..`most` bolts or beams.
			local function checkStrikes(tag, name, log, least, most)
				check(res, tag .. "_strike_log", log ~= nil and log.Move, name)
				local list = log and log.Strikes or {}
				check(res, tag .. "_strike_count", #list, STRIKE_COUNT)
				local offTime, offCount, total = {}, {}, 0
				for k, strike in list do
					local want = STRIKE_EVERY * (k - 1)
					if type(strike.T) ~= "number" or math.abs(strike.T - want) > STRIKE_TIME_SLACK then
						table.insert(offTime, ("%d at %s, want %.2f"):format(k, tostring(strike.T), want))
					end
					local n = type(strike.Spots) == "table" and #strike.Spots or 0
					total += n
					if n < least or n > most then
						table.insert(offCount, ("%d has %d"):format(k, n))
					end
				end
				h.checkList(res, tag .. "_strikes_every_0_15", offTime)
				h.checkList(res, tag .. "_per_strike_" .. least .. "_to_" .. most, offCount)
				local lo, hi = STRIKE_COUNT * least, STRIKE_COUNT * most
				h.check(res, tag .. "_total", total, lo .. " to " .. hi, total >= lo and total <= hi)
				return list, total
			end
			-- Not clustered: spots in the centre, on the lanes and on the walkway, in every quarter, none past the wall.
			local function checkSpread(tag, list)
				if not Arena then
					return
				end
				local outer = Arena.InnerRadius + Arena.Width
				local zones, quarters, outside = {}, {}, {}
				for _, strike in list do
					for _, spot in type(strike.Spots) == "table" and strike.Spots or {} do
						local dx, dz = (spot[1] or 0) - Arena.Center.X, (spot[2] or 0) - Arena.Center.Z
						local r = math.sqrt(dx * dx + dz * dz)
						zones[r < Arena.InnerRadius and "centre" or r <= outer and "lanes" or "walkway"] = true
						quarters[(dx >= 0 and 1 or 0) + (dz >= 0 and 2 or 0)] = true
						if r > Arena.WallRadius then
							table.insert(outside, ("%.0f"):format(r))
						end
					end
				end
				for _, zone in { "centre", "lanes", "walkway" } do
					check(res, tag .. "_spots_reach_" .. zone, zones[zone] == true, true)
				end
				local quarterCount = 0
				for _ in quarters do
					quarterCount += 1
				end
				check(res, tag .. "_spots_every_quarter", quarterCount, 4)
				h.checkList(res, tag .. "_spots_inside_wall", outside)
			end
			local lightningLog = strikeLog("Lightning")
			local lightningList, bolts =
				checkStrikes("lightning", "Lightning", lightningLog, PER_STRIKE_MIN, PER_STRIKE_MAX)
			checkSpread("lightning", lightningList)
			-- A mark leads each bolt (owner 2026-11-11).
			local marks = 0
			for _, d in (inArena("BossEffects") or workspace):GetDescendants() do
				marks += d.Name == "StrikeMark" and 1 or 0
			end
			check(res, "lightning_mark_per_bolt", marks, bolts)
			local barrageList = checkStrikes("barrage", "Barrage", strikeLog("Barrage"), PER_STRIKE_MIN, PER_STRIKE_MAX)
			checkSpread("barrage", barrageList)
			-- The stronger look (owner 2026-11-12 after playing): per strike, spawns of each layer, grouped into strikes by time.
			local function spawnsOf(name, seconds)
				local out, before, extra, born = {}, {}, {}, os.clock()
				while os.clock() - born < seconds do
					local now = {}
					for _, d in (inArena("BossEffects") or workspace):GetDescendants() do
						if d.Name == name and d:IsA("BasePart") and d.Transparency < 1 then
							-- a pooled part reused for the next strike can be drawn in two sampled frames in a row (a throttled
							-- run missed strike 7's cores): each placement carries its own PoolSpawn serial (BossMageVfx.pooled)
							local serial = d:GetAttribute("PoolSpawn") or true
							now[d] = serial
							if before[d] ~= serial then
								table.insert(out, { T = os.clock() - born, Color = d.Color })
							end
						elseif d.Name == name and d:IsA("ParticleEmitter") then
							extra[d] = true
						end
					end
					before = now
					task.wait()
				end
				return out, extra
			end
			local function isWhite(c)
				return c.R >= 0.85 and c.G >= 0.85 and c.B >= 0.85
			end
			local function isPurple(c)
				return c.R >= 0.35 and c.B >= 0.6 and c.G <= 0.55 and c.B > c.G
			end
			local function isDark(c)
				return c.R <= 0.2 and c.G <= 0.2 and c.B <= 0.2
			end
			local function emitterDark(e)
				local k = e.Color.Keypoints
				return isDark(k[1].Value)
			end
			-- Plays `move` and watches one layer `name`; returns its spawns, its emitters and that same play's strike plan
			-- (LastStrikes: { T, Spots }). Times are from the force, as the strikes' T are from the window's start.
			local function play(move, name)
				ReplicatedStorage:SetAttribute("BossVfxForce", "")
				task.wait()
				local holder = inArena("BossEffects")
				if holder then
					holder:SetAttribute("LastStrikes", nil)
				end
				ReplicatedStorage:SetAttribute("BossVfxForce", move)
				local spawns, extra = spawnsOf(name, 2.6)
				local raw = inArena("BossEffects") and inArena("BossEffects"):GetAttribute("LastStrikes")
				local okLog, log = pcall(HttpService.JSONDecode, HttpService, raw or "")
				return spawns, extra, okLog and type(log) == "table" and log.Strikes or {}
			end
			-- Frame-rate independent (a Studio run at 15 fps split strikes by gaps): each spawn goes to the planned strike
			-- whose time T is nearest, if it falls in T - 0.05 to T + 0.12 (the bolts and beams draw at T, no flight);
			-- per planned strike, its spawns (all of `isColour`) against its spots: exactly (`exact`) or at least.
			local function perStrike(tag, spawns, strikes, isColour, exact)
				local bad, counts, wrongs, stray = {}, {}, {}, 0
				for _, row in spawns do
					local best, bestK = math.huge, nil
					for k, strike in strikes do
						local d = row.T - (strike.T or 0)
						if d >= -0.05 and d <= 0.12 and math.abs(d) < best then
							best, bestK = math.abs(d), k
						end
					end
					if bestK then
						counts[bestK] = (counts[bestK] or 0) + 1
						wrongs[bestK] = (wrongs[bestK] or 0) + (isColour(row.Color) and 0 or 1)
					else
						stray += 1
					end
				end
				if #strikes == 0 then
					table.insert(bad, "no strike plan logged")
				end
				for k, strike in strikes do
					local want = type(strike.Spots) == "table" and #strike.Spots or 0
					local n, wrong = counts[k] or 0, wrongs[k] or 0
					if (exact and n ~= want) or n < want or wrong > 0 then
						table.insert(bad, ("%d: %d for %d spots, %d off colour"):format(k, n, want, wrong))
					end
				end
				if exact and stray > 0 then
					table.insert(bad, ("%d outside every strike"):format(stray))
				end
				h.checkList(res, tag, bad)
			end
			-- Nothing visible left under BossEffects but the strike marks (a pass with effects off starts from a clean room).
			local function effectsLeft()
				for _, d in (inArena("BossEffects") or workspace):GetDescendants() do
					local mark = d.Name == "StrikeMark" or (d.Parent and d.Parent.Name == "StrikeMark")
					if
						not mark
						and (
							(d:IsA("BasePart") and d.Transparency < 1)
							or ((d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail")) and d.Enabled)
						)
					then
						return true
					end
				end
				return false
			end
			local function cleanStart(tag)
				ReplicatedStorage:SetAttribute("BossVfxForce", "")
				local by = os.clock() + 6
				while effectsLeft() and os.clock() < by do
					task.wait(0.05)
				end
				check(res, tag, not effectsLeft(), true)
			end
			for _, few in { false, true } do
				h.player:SetAttribute("ReduceEffects", few or nil)
				if few then
					cleanStart("reduced_look_clean_start")
				end
				local cores, _, coreStrikes = play("Lightning", "BoltCore")
				if few then -- effects off: no bolt at all (was plain bolts)
					check(res, "reduced_lightning_no_bolts", #cores, 0)
				else
					perStrike("lightning_white_core", cores, coreStrikes, isWhite, false)
				end
				local glow, _, glowStrikes = play("Lightning", "Bolt")
				local flashes, _, flashStrikes = play("Lightning", "StrikeFlash")
				local rings, _, ringStrikes = play("Lightning", "ShockRing")
				local _, sparks = play("Lightning", "Sparks")
				if few then
					check(res, "reduced_lightning_no_glow", #glow, 0)
					check(res, "reduced_lightning_no_shock_ring", #rings, 0)
					check(res, "reduced_lightning_no_sparks", next(sparks) ~= nil, false)
				else
					perStrike("lightning_purple_glow", glow, glowStrikes, isPurple, false)
					-- deep violet, not magenta (BOSS_EVENT_SPEC "Elf Mage strike lighting": about (110, 60, 210))
					perStrike("lightning_glow_deep_violet", glow, glowStrikes, function(c)
						return c.B >= 0.6 and c.R >= 0.3 and c.R <= 0.55 and c.G <= 0.35
					end, false)
					perStrike("lightning_hit_flash_white", flashes, flashStrikes, isWhite, true)
					perStrike("lightning_shock_ring_purple", rings, ringStrikes, isPurple, true)
					check(res, "lightning_sparks", next(sparks) ~= nil, true)
				end
				local beamCores, _, coreBarrage = play("Barrage", "BarrageBeamCore")
				local edges, _, edgeBarrage = play("Barrage", "BarrageBeamEdge")
				local smokeParts, smokeEmitters = play("Barrage", "BarrageSmoke")
				local smokeDark = #smokeParts > 0 or next(smokeEmitters) ~= nil
				for _, row in smokeParts do
					smokeDark = smokeDark and isDark(row.Color)
				end
				for e in smokeEmitters do
					smokeDark = smokeDark and emitterDark(e)
				end
				if few then
					check(res, "reduced_barrage_no_black_smoke", #smokeParts == 0 and next(smokeEmitters) == nil, true)
					check(res, "reduced_barrage_no_beams", #beamCores + #edges, 0)
				else
					perStrike("barrage_beam_white_core", beamCores, coreBarrage, isWhite, false)
					perStrike("barrage_beam_dark_edge", edges, edgeBarrage, isDark, false)
					check(res, "barrage_black_smoke", smokeDark, true)
					-- Zoltraak lasers (owner 2026-11-13, BOSS_EVENT_SPEC "Boss effects after playing"): a core spans its
					-- circle to the floor or wall in one frame (one end within 6 studs of a MagicCircle centre, the other
					-- within 4 of the floor or wall, or 250+ long); the 34-stud flying ray never does past 34 studs.
					-- Black mist: a BarrageBeamMist part with a dark ParticleEmitter, placed anew per beam. Smoke mound
					-- (owner 2026-11-13, BOSS_EVENT_SPEC "Additions"): a BarrageSmokeMound part with a dark grey
					-- ParticleEmitter, at most 3 studs over the floor, placed in T - 0.05 to T + 0.5 of every strike.
					ReplicatedStorage:SetAttribute("BossVfxForce", "")
					task.wait()
					local holder = inArena("BossEffects")
					if holder then
						holder:SetAttribute("LastStrikes", nil)
					end
					ReplicatedStorage:SetAttribute("BossVfxForce", "Barrage")
					local function onFloorOrWall(p)
						local flat = Vector2.new(p.X - Arena.Center.X, p.Z - Arena.Center.Z).Magnitude
						return math.abs(p.Y - Arena.Y) <= 4 or math.abs(flat - Arena.WallRadius) <= 4
					end
					local spans, spawned, before, mistAt, mistDark = {}, 0, {}, {}, true
					local moundAt, moundTimes, moundOk = {}, {}, true
					local born = os.clock()
					while Arena and os.clock() - born < 2.6 do
						local circles, now = {}, {}
						local all = (inArena("BossEffects") or workspace):GetDescendants()
						for _, d in all do
							if d:IsA("BasePart") and d.Name == "MagicCircle" then
								table.insert(circles, d.Position)
							end
						end
						for _, d in all do
							if d:IsA("BasePart") and d.Name == "BarrageBeamCore" and d.Transparency < 1 then
								local spawn = before[d]
								if not spawn then
									spawned += 1
									spawn = spawned
								end
								now[d] = spawn
								local half = d.CFrame.LookVector * d.Size.Z / 2
								local a, b = d.Position - half, d.Position + half
								for _, ends in { { a, b }, { b, a } } do
									local near = math.huge
									for _, c in circles do
										near = math.min(near, (c - ends[1]).Magnitude)
									end
									if near <= 6 and (onFloorOrWall(ends[2]) or d.Size.Z >= 250) then
										spans[spawn] = true
									end
								end
							elseif
								d:IsA("BasePart") and (d.Name == "BarrageBeamMist" or d.Name == "BarrageSmokeMound")
							then
								local e = d:FindFirstChildWhichIsA("ParticleEmitter", true)
								local key = tostring(d.Position)
								if e and d.Name == "BarrageBeamMist" then
									mistAt[key] = true
									mistDark = mistDark and emitterDark(e)
								elseif e and not moundAt[key] then
									moundAt[key] = true
									table.insert(moundTimes, os.clock() - born)
									local c = e.Color.Keypoints[1].Value
									moundOk = moundOk
										and c.R <= 0.45
										and c.G <= 0.45
										and c.B <= 0.45
										and d.Position.Y - Arena.Y <= 3
								end
							end
						end
						before = now
						task.wait()
					end
					local raw = inArena("BossEffects") and inArena("BossEffects"):GetAttribute("LastStrikes")
					local okLog, log = pcall(HttpService.JSONDecode, HttpService, raw or "")
					local strikes = okLog and type(log) == "table" and log.Strikes or {}
					local spanned, mists, unmounded = 0, 0, 0
					for _ in spans do
						spanned += 1
					end
					for _ in mistAt do
						mists += 1
					end
					for _, strike in strikes do
						local hit = false
						for _, t in moundTimes do
							hit = hit or (t >= (strike.T or 0) - 0.05 and t <= (strike.T or 0) + 0.5)
						end
						unmounded += hit and 0 or 1
					end
					h.check(
						res,
						"barrage_lasers_full_length",
						("%d of %d cores span circle to floor/wall"):format(spanned, spawned),
						">= 90%", -- frame-sampling slack: a 0.3 s laser may be missed at 15 fps
						spawned > 0 and spanned >= 0.9 * spawned
					)
					h.check(
						res,
						"barrage_beam_mist",
						("%d mist spots for %d beams, dark %s"):format(mists, spawned, tostring(mistDark)),
						"a dark BarrageBeamMist emitter placed per beam (>= half the beams)",
						mists > 0 and mists >= 0.5 * spawned and mistDark
					)
					h.check(
						res,
						"barrage_impact_smoke_mound",
						("%d of %d strikes without a mound, %d mounds, dark and low %s"):format(
							unmounded,
							#strikes,
							#moundTimes,
							tostring(moundOk)
						),
						"a dark grey BarrageSmokeMound <= 3 studs up at every strike",
						#strikes > 0 and unmounded == 0 and moundOk
					)
				end
			end
			h.player:SetAttribute("ReduceEffects", nil)
			-- The room dims for her strikes (owner 2026-11-12, design doc 4.37 "Elf Mage lighting for the strikes", BOSS_EVENT_SPEC
			-- "Elf Mage strike lighting", proposed). Contract: during the window either Lighting.Brightness is at most 40% of its
			-- value just before the move, or a ColorCorrectionEffect named BossStrikeDim (in Lighting or the camera) has Brightness
			-- at most -0.15; 1.2 s after the window (2.0 s from the force, plus its 0.5 s tail) Brightness is back within 0.15 and
			-- BossStrikeDim gone or above -0.02. Each lightning spot gets a violet PointLight (B >= 0.6, G <= 0.5, enabled,
			-- Brightness > 0) within 6 studs (XZ) and 12 studs of the floor, in T - 0.05 to T + 0.3 of its strike. With effects off
			-- the room is not dimmed (Brightness within 0.15, no BossStrikeDim under -0.02) and no such light.
			local Lighting = game:GetService("Lighting")
			local function dimEffect()
				local most = 0
				for _, root in { Lighting, workspace.CurrentCamera } do
					for _, d in root and root:GetChildren() or {} do
						if d:IsA("ColorCorrectionEffect") and d.Name == "BossStrikeDim" and d.Enabled then
							most = math.min(most, d.Brightness)
						end
					end
				end
				return most
			end
			local function roomWatch(move)
				cleanStart("room_" .. string.lower(move) .. "_clean_start")
				task.wait(1) -- the room settles back to its profile
				local base = Lighting.Brightness
				local holder = inArena("BossEffects")
				if holder then
					holder:SetAttribute("LastStrikes", nil)
				end
				ReplicatedStorage:SetAttribute("BossVfxForce", move)
				local born = os.clock()
				local w = { Base = base, Low = math.huge, Dim = 0, Lights = {} }
				while os.clock() - born < 2.0 do
					local t = os.clock() - born
					if t >= 0.3 then
						w.Low = math.min(w.Low, Lighting.Brightness)
						w.Dim = math.min(w.Dim, dimEffect())
					end
					for _, d in (inArena("BossEffects") or workspace):GetDescendants() do
						if d:IsA("PointLight") and d.Enabled and d.Brightness > 0 then
							local c, p = d.Color, d.Parent
							local at = p
								and (p:IsA("Attachment") and p.WorldPosition or (p:IsA("BasePart") and p.Position))
							if at and c.B >= 0.6 and c.G <= 0.5 then
								table.insert(w.Lights, { T = t, Position = at })
							end
						end
					end
					task.wait()
				end
				local raw = inArena("BossEffects") and inArena("BossEffects"):GetAttribute("LastStrikes")
				local okLog, log = pcall(HttpService.JSONDecode, HttpService, raw or "")
				w.Strikes = okLog and type(log) == "table" and log.Strikes or {}
				task.wait(math.max(0, 2.0 + 0.5 + 1.2 - (os.clock() - born)))
				w.After, w.AfterDim = Lighting.Brightness, dimEffect()
				return w
			end
			local function dimmed(w)
				return w.Low <= 0.4 * w.Base or w.Dim <= -0.15
			end
			for _, move in { "Lightning", "Barrage" } do
				local w = roomWatch(move)
				local tag = string.lower(move)
				h.check(
					res,
					tag .. "_room_dims",
					("brightness %.2f of %.2f, dim %.2f"):format(w.Low, w.Base, w.Dim),
					"<= 40% or dim <= -0.15",
					dimmed(w)
				)
				h.check(
					res,
					tag .. "_room_light_restored",
					("%.2f of %.2f, dim %.2f"):format(w.After, w.Base, w.AfterDim),
					"within 0.15, dim gone",
					math.abs(w.After - w.Base) <= 0.15 and w.AfterDim > -0.02
				)
				if move == "Lightning" then
					local missing = {}
					for k, strike in w.Strikes do
						for _, spot in type(strike.Spots) == "table" and strike.Spots or {} do
							local found = false
							for _, light in w.Lights do
								local dx, dz = light.Position.X - spot[1], light.Position.Z - spot[2]
								local dt = light.T - (strike.T or 0)
								found = found
									or (
										dt >= -0.05
										and dt <= 0.3
										and math.sqrt(dx * dx + dz * dz) <= 6
										and Arena ~= nil
										and light.Position.Y <= Arena.Y + 12
									)
							end
							if not found then
								table.insert(missing, ("%d at %.0f,%.0f"):format(k, spot[1], spot[2]))
							end
						end
					end
					check(res, "lightning_floor_light_strikes", #w.Strikes > 0, true)
					h.checkList(res, "lightning_floor_light", missing)
				end
			end
			h.player:SetAttribute("ReduceEffects", true)
			local offRoom = roomWatch("Lightning")
			h.check(
				res,
				"reduced_room_not_dimmed",
				("brightness %.2f of %.2f, dim %.2f, %d lights"):format(
					offRoom.Low,
					offRoom.Base,
					offRoom.Dim,
					#offRoom.Lights
				),
				"within 0.15, no dim, no floor light",
				offRoom.Low >= offRoom.Base - 0.15 and offRoom.Dim > -0.02 and #offRoom.Lights == 0
			)
			h.player:SetAttribute("ReduceEffects", nil)
			ReplicatedStorage:SetAttribute("BossVfxForce", "")
			ReplicatedStorage:SetAttribute("BossVfxForce", "")
			task.wait()
			ReplicatedStorage:SetAttribute("BossVfxForce", "Sweep")
			check(res, "sweep_makes_dust", waitFor(function()
				return inArena("SweepDust") ~= nil
			end, PEAK_WATCH) == true, true)
			local full = {}
			for _, name in { "Lightning", "Slam", "Sweep", "Barrage" } do
				full[name] = peak(name)
				h.check(res, "full_" .. string.lower(name) .. "_effects", full[name], "> 0", full[name] > 0)
			end
			-- Effects off (design doc 4.37 "Boss effects have no reduced version", BOSS_EVENT_SPEC "Effects setting", owner
			-- 2026-11-12; replaces "fewer" and 3 per strike): no effect drawn at all, the strike marks stay, and the strike log
			-- keeps the full plan.
			h.player:SetAttribute("ReduceEffects", true)
			local function effectsDrawn(name)
				cleanStart("reduced_" .. string.lower(name) .. "_clean_start") -- the full pass's effects gone first
				task.wait()
				ReplicatedStorage:SetAttribute("BossVfxForce", name)
				local most, markPeak, stop = 0, 0, os.clock() + PEAK_WATCH
				while os.clock() < stop do
					local n, m = 0, 0
					for _, d in (inArena("BossEffects") or workspace):GetDescendants() do
						local mark = d.Name == "StrikeMark" or (d.Parent and d.Parent.Name == "StrikeMark")
						if mark then
							m += d.Name == "StrikeMark" and 1 or 0
						elseif
							(d:IsA("BasePart") and d.Transparency < 1)
							or (d:IsA("ParticleEmitter") and d.Enabled)
							or (d:IsA("Beam") and d.Enabled)
							or (d:IsA("Trail") and d.Enabled)
						then
							n += 1
						end
					end
					most, markPeak = math.max(most, n), math.max(markPeak, m)
					task.wait(0.05)
				end
				return most, markPeak
			end
			for _, name in { "Lightning", "Slam", "Sweep", "Barrage" } do
				local drawn, markPeak = effectsDrawn(name)
				check(res, "reduced_" .. string.lower(name) .. "_no_effects", drawn, 0)
				if name == "Lightning" then
					h.check(res, "reduced_lightning_marks_stay", markPeak, "> 0", markPeak > 0)
				end
			end
			for _, name in { "Lightning", "Barrage" } do
				local tag = "reduced_" .. string.lower(name)
				checkStrikes(tag, name, strikeLog(name), PER_STRIKE_MIN, PER_STRIKE_MAX)
			end
			-- A Trail on her staff while it swings in lightning and barrage, none at rest, none under REDUCED EFFECTS
			-- (BOSS_EVENT_SPEC "Animation rework" "Impact layer"; task a5b-fx). Contract: an enabled Trail parented under the ElfMage's
			-- Staff part, or whose Attachment0 is, at some time in the move, from the schedule (BossVfxForce off).
			ReplicatedStorage:SetAttribute("BossVfxForce", nil)
			local staff = mage and mage:FindFirstChild("Staff", true)
			check(res, "mage_staff_part_present", staff ~= nil, true)
			local function staffTrailSeen(seconds)
				local stop = os.clock() + seconds
				repeat
					for _, d in workspace:GetDescendants() do
						if d:IsA("Trail") and d.Enabled then
							local a0 = d.Attachment0
							if d:IsDescendantOf(staff) or (a0 and a0:IsDescendantOf(staff)) then
								return true
							end
						end
					end
					task.wait(0.05)
				until os.clock() >= stop
				return false
			end
			if staff then
				for _, move in { "lightning", "barrage" } do
					local startAt = timeOf(move, 0, 0.1, 0)
					check(res, "schedule_has_" .. move, startAt ~= nil, true)
					if startAt then
						state(res, "Fight", Cfg.PrepSeconds + startAt, 4000, 4000, true, 100)
						check(res, "reduced_no_staff_trail_" .. move, staffTrailSeen(Poses.Moves[move].Duration), false)
					end
				end
				h.player:SetAttribute("ReduceEffects", nil)
				if idleAt then
					state(res, "Fight", Cfg.PrepSeconds + idleAt, 4000, 4000, true, 100)
					check(res, "no_staff_trail_at_rest", staffTrailSeen(1), false)
				end
				for _, move in { "lightning", "barrage" } do
					local startAt = timeOf(move, 0, 0.1, 0)
					if startAt then
						state(res, "Fight", Cfg.PrepSeconds + startAt, 4000, 4000, true, 100)
						check(res, "staff_trail_in_" .. move, staffTrailSeen(Poses.Moves[move].Duration), true)
					end
				end
			end
			-- Pose-tied effects (BOSS_EVENT_SPEC "Animation rework" bullet "Pose-tied effects"; task a5c), from the schedule with
			-- BossVfxForce off. Contract (implementer: report a change, do not loosen), instances under BossEffects:
			--   StaffCharge: a BasePart (or Attachment) holding the lightning's charge point, within 3 studs of the staff's tip
			--     (Bind.Staff.Tip on the live Staff part) at some frame of lightning 1.0 to 2.0 s. Not under REDUCED EFFECTS.
			--   MagicCircle (the barrage's circles, as now): each, at the frame it is first seen before 2.0 s, within 25 deg of the
			--     staff's pointing (grip joint to tip) from the tip; first seen one after another with peak sizes not decreasing.
			--     None with effects off (BOSS_EVENT_SPEC "Effects setting", owner 2026-11-12; was 3).
			--   SweepDust (as now): during the golem's sweep, first seen over time (not all in one frame), each within 10 studs (XZ)
			--     of the nearer fist (Golem FistL / FistR) when first seen. None with effects off (was 3 puffs).
			--   GolemRiseDust during the golem's rise (golem 0 to 1.4 s after BossMinionStart), GolemFallDust during her golem_fall
			--     row. Neither under REDUCED EFFECTS.
			--   LastStrikes stays as checked above.
			ReplicatedStorage:SetAttribute("BossVfxForce", nil)
			local AXES =
				CFrame.fromMatrix(Vector3.zero, Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 1, 0))
			local staffPart = mage and mage:FindFirstChild("Staff", true)
			local staffRow = Poses.Bind.Staff
			-- the staff's grip joint and tip in the world, from the live part (Client/BossRaga's frames, read back)
			local function staffEnds()
				local joint = staffPart.CFrame
					* AXES
					* CFrame.new(Vector3.new(staffRow.Center[1], staffRow.Center[2], staffRow.Center[3]) * Poses.Scale)
						:Inverse()
				local tip = joint:PointToWorldSpace(
					Vector3.new(staffRow.Tip[1], staffRow.Tip[2], staffRow.Tip[3]) * Poses.Scale
				)
				return joint.Position, tip
			end
			-- Every instance called `name` under BossEffects over `seconds`: { [instance] = { At (s from now), Position, Peak } },
			-- with `onFrame(instance, row)` on the frame it is first seen.
			local function watchNamed(name, seconds, onFrame)
				local seen, born = {}, os.clock()
				while os.clock() - born < seconds do
					for _, d in (inArena("BossEffects") or workspace):GetDescendants() do
						if d.Name == name and (d:IsA("BasePart") or d:IsA("Attachment")) then
							local at = d:IsA("Attachment") and d.WorldPosition or d.Position
							local row = seen[d]
							if not row then
								row = { At = os.clock() - born, Position = at, Peak = 0 }
								seen[d] = row
								if onFrame then
									onFrame(d, row)
								end
							end
							row.Peak = d:IsA("BasePart") and math.max(row.Peak, d.Size.X, d.Size.Y) or row.Peak
						end
					end
					task.wait()
				end
				return seen
			end
			local function count(seen)
				local n = 0
				for _ in seen do
					n += 1
				end
				return n
			end
			local lightningAt, barrageAt = timeOf("lightning", 0.75, 0.85, 0), timeOf("barrage", 0, 0.1, 0)
			check(res, "pose_schedule_found", lightningAt ~= nil and barrageAt ~= nil and staffPart ~= nil, true)
			for _, few in { false, true } do
				h.player:SetAttribute("ReduceEffects", few or nil)
				local tag = few and "reduced_" or ""
				if lightningAt and staffPart then
					state(res, "Fight", Cfg.PrepSeconds + lightningAt, 4000, 4000, true, 100)
					local nearest = math.huge
					local stop = os.clock() + 1.2 -- from 0.8 to 2.0 s
					while os.clock() < stop do
						local _, tip = staffEnds()
						for _, d in (inArena("BossEffects") or workspace):GetDescendants() do
							if d.Name == "StaffCharge" and (d:IsA("BasePart") or d:IsA("Attachment")) then
								local at = d:IsA("Attachment") and d.WorldPosition or d.Position
								nearest = math.min(nearest, (at - tip).Magnitude)
							end
						end
						task.wait()
					end
					if few then
						check(res, "reduced_no_lightning_charge", nearest == math.huge, true)
					else
						h.check(res, "lightning_charge_at_staff_tip", nearest, "<= 3", nearest <= 3)
					end
				end
				if barrageAt and staffPart then
					-- Owner 2026-11-12 morning (BOSS_EVENT_SPEC "Pose-tied effect values", proposed): the circles open one by one,
					-- 0.28 s apart from 0.3 s, all fully open before the beams fire at 2.0 s, 15 to 36 studs across. Watched from the
					-- move's start to 2.4 s; times are the move's local time (BossMagePoses.Schedule on the client's schedule start).
					-- Only this barrage's circles (a Studio run counted another's): start from a room with none, read the move's
					-- local time from the client's own schedule each frame, keep circles first seen inside this occurrence's 0 to
					-- 2.4 s, and if the schedule leaves it or jumps (another source), watch the next cycle's barrage instead.
					local function scheduleNow()
						local start = ReplicatedStorage:GetAttribute("BossScheduleStart")
							or (ReplicatedStorage:GetAttribute("BossEventStart") or 0) + Cfg.PrepSeconds
						return Poses.Schedule(start, workspace:GetServerTimeNow())
					end
					local function circlesLeft()
						for _, d in (inArena("BossEffects") or workspace):GetDescendants() do
							if d.Name == "MagicCircle" then
								return true
							end
						end
						return false
					end
					local clean = true
					local function observe(at)
						if idleAt then
							state(res, "Fight", Cfg.PrepSeconds + idleAt, 4000, 4000, true, 100)
						end
						local cleanBy = os.clock() + 6
						while circlesLeft() and os.clock() < cleanBy do
							task.wait(0.05)
						end
						clean = clean and not circlesLeft()
						state(res, "Fight", Cfg.PrepSeconds + at, 4000, 4000, true, 100)
						local beamFar, rows, firstBeam = {}, {}, math.huge
						local beamBefore = {}
						local entered = os.clock() + 2
						local move, t = scheduleNow()
						while not (move == "barrage" and t < 0.3) and os.clock() < entered do
							task.wait()
							move, t = scheduleNow()
						end
						if not (move == "barrage" and t < 0.3) then
							return false
						end
						local last = t
						while true do
							move, t = scheduleNow()
							if move ~= "barrage" or t < last - 1e-3 then
								return t >= 2.4 and move == "barrage", rows, beamFar, firstBeam
							end
							if t > 2.4 then
								return true, rows, beamFar, firstBeam
							end
							last = t
							-- Owner 2026-11-12 (BOSS_EVENT_SPEC "Pose-tied effect values": a sphere all around her, replaces
							-- the fan in front of the staff): each circle's place and facing seen from her torso, kept
							-- from its last frame in the window (it is fully open by then).
							local her = mage:FindFirstChild("Torso", true)
							local beamNow = {}
							for _, d in (inArena("BossEffects") or workspace):GetDescendants() do
								if d:IsA("BasePart") and d.Name == "MagicCircle" then
									local row = rows[d]
									if not row then
										row = { At = t, Peak = 0, Sizes = {} }
										rows[d] = row
									end
									local size = math.max(d.Size.X, d.Size.Y)
									row.Peak = math.max(row.Peak, size)
									table.insert(row.Sizes, { t, size })
									if her then
										local out = d.Position - her.Position
										row.Distance = out.Magnitude
										row.Facing = out.Magnitude > 0
												and math.deg(
													math.acos(
														math.clamp(math.abs(d.CFrame.LookVector:Dot(out.Unit)), 0, 1)
													)
												)
											or 180
										row.Front = her.CFrame.LookVector:Dot(out) > 0
										row.Above = out.Y > 0
									end
								elseif d:IsA("BasePart") and d.Name == "BarrageBeam" and d.Transparency < 1 then
									firstBeam = math.min(firstBeam, t)
									beamNow[d] = true
									if not beamBefore[d] then -- a beam drawn: its start end against the circles now
										local start = d.Position - d.CFrame.LookVector * d.Size.Z / 2
										local best = math.huge
										for circle in rows do
											if circle.Parent then
												best = math.min(best, (circle.Position - start).Magnitude)
											end
										end
										if best > 6 then
											table.insert(beamFar, ("%.1f"):format(best))
										end
									end
								end
							end
							beamBefore = beamNow
							task.wait()
						end
					end
					local watched, circleRows, beamFar, beamAt = observe(barrageAt)
					if not watched then
						watched, circleRows, beamFar, beamAt = observe(barrageAt + Poses.CycleSeconds)
					end
					check(res, tag .. "barrage_clean_start", clean, true)
					check(res, tag .. "barrage_window_watched", watched == true, true)
					circleRows, beamFar, beamAt = circleRows or {}, beamFar or {}, beamAt or math.huge
					local list = {}
					for _, row in circleRows do
						row.FullAt = math.huge -- first time at 98% of its peak
						for _, sample in row.Sizes do
							if sample[2] >= 0.98 * row.Peak then
								row.FullAt = math.min(row.FullAt, sample[1])
							end
						end
						table.insert(list, row)
					end
					table.sort(list, function(x, y)
						return x.At < y.At
					end)
					-- times increasing only: sizes vary across the sphere now (owner 2026-11-12, BOSS_EVENT_SPEC "Pose-tied
					-- effect values"; was also sizes not decreasing, small to large)
					local ordered, minGap = #list > 1, math.huge
					for i = 2, #list do
						ordered = ordered and list[i].At > list[i - 1].At
						minGap = math.min(minGap, list[i].At - list[i - 1].At)
					end
					local want = 16 -- owner 2026-11-12: a sphere of 16 (was 10)
					local offSphere, sides = {}, {}
					for _, row in list do
						if not row.Distance or row.Distance < 35 or row.Distance > 55 or row.Facing > 30 then
							table.insert(
								offSphere,
								("%.1f studs, facing %.0f deg"):format(row.Distance or -1, row.Facing or 180)
							)
						end
						if row.Distance then
							sides[row.Front and "front" or "back"] = true
							sides[row.Above and "above" or "below"] = true
						end
					end
					local missingSides = {}
					for _, side in { "front", "back", "above", "below" } do
						if not sides[side] then
							table.insert(missingSides, side)
						end
					end
					local beforeBeams, lastFull, smallest, largest = 0, -math.huge, math.huge, 0
					for _, row in list do
						beforeBeams += row.At < 2.0 and 1 or 0
						lastFull = math.max(lastFull, row.FullAt)
						smallest, largest = math.min(smallest, row.Peak), math.max(largest, row.Peak)
					end
					-- effects off (design doc 4.37 "Boss effects have no reduced version", BOSS_EVENT_SPEC "Effects setting"): no
					-- circles (was 3)
					if few then
						check(res, "reduced_no_barrage_circles", #list, 0)
					else
						check(res, tag .. "barrage_circles_seen", #list > 0, true)
						-- on a sphere of about 45 studs round her chest, facing outward (owner 2026-11-12; replaces
						-- barrage_circles_in_front_of_staff)
						h.checkList(res, tag .. "barrage_circles_on_sphere", offSphere)
						h.checkList(res, tag .. "barrage_circles_spread", missingSides)
						check(res, tag .. "barrage_circles_one_after_another", ordered, true)
						-- 0.08 s apart (owner 2026-11-12, the sphere; was 0.15 with a 0.12 floor), 0.05 with frame slack
						h.check(res, tag .. "barrage_circles_spaced", minGap, ">= 0.05", #list > 1 and minGap >= 0.05)
						h.checkList(res, tag .. "barrage_beam_from_circle", beamFar)
						h.check(
							res,
							tag .. "barrage_circles_all_open_before_beams",
							("%d of %d by 2.0 s, last full at %.2f, first beam at %.2f"):format(
								beforeBeams,
								want,
								lastFull,
								beamAt
							),
							("%d, full before the first beam and 2.0 s"):format(want),
							beforeBeams == want and lastFull <= math.min(beamAt, 2.0)
						)
						do
							h.check(
								res,
								"barrage_circles_bigger",
								("%.1f to %.1f"):format(smallest, largest),
								"smallest >= 22, largest >= 36", -- 24 to 40 studs (owner 2026-11-12, the sphere; was 30 to 70)
								#list > 0 and smallest >= 22 and largest >= 36
							)
						end
					end
				end
				-- The golem: its rise raises dust; its sweep's dust follows the fist; her golem_fall row raises dust.
				if golem then
					setup(res, "boss_ui_minion:640,1000")
					local rise = watchNamed("GolemRiseDust", 1.4)
					if few then
						check(res, "reduced_no_golem_rise_dust", count(rise), 0)
					else
						h.check(res, "golem_rise_dust", count(rise), "> 0", count(rise) > 0)
					end
					-- the second attack is the sweep: its track starts 7.6 s after the start (hit 10.2 s, 2.6 s into the track)
					ReplicatedStorage:SetAttribute("BossMinionStart", workspace:GetServerTimeNow() - 7.4)
					local far = {}
					local fists = { golem:FindFirstChild("FistL", true), golem:FindFirstChild("FistR", true) }
					local dust = watchNamed("SweepDust", 4.4, function(_, row)
						local best = math.huge
						for _, fist in fists do
							local d = (fist.Position - row.Position) * Vector3.new(1, 0, 1)
							best = math.min(best, d.Magnitude)
						end
						if best > 10 then
							table.insert(far, ("%.1f"):format(best))
						end
					end)
					local first, last = math.huge, -math.huge
					for _, row in dust do
						first, last = math.min(first, row.At), math.max(last, row.At)
					end
					check(res, tag .. "golem_fists_present", fists[1] ~= nil and fists[2] ~= nil, true)
					if few then -- effects off (BOSS_EVENT_SPEC "Effects setting"): no sweep dust (was 3 puffs)
						check(res, "reduced_no_sweep_dust", count(dust), 0)
					else
						check(res, "sweep_dust_seen", count(dust) > 0, true)
						h.checkList(res, "sweep_dust_follows_fist", far)
						h.check(res, "sweep_dust_over_time", last - first, ">= 0.3", last - first >= 0.3)
					end
					setup(res, "boss_ui_minion:none")
					local fallStart = timeOf("golem_fall", 0, 0.1, 0)
					check(res, "schedule_has_golem_fall_row", fallStart ~= nil, true)
					if fallStart then
						state(res, "Fight", Cfg.PrepSeconds + fallStart, 4000, 4000, true, 100)
						local fall = watchNamed("GolemFallDust", Poses.Moves.golem_fall.Duration)
						if few then
							check(res, "reduced_no_golem_fall_dust", count(fall), 0)
						else
							h.check(res, "golem_fall_dust", count(fall), "> 0", count(fall) > 0)
						end
					end
				end
			end
			h.player:SetAttribute("ReduceEffects", nil)
		end, debug.traceback)
		h.check(res, "mage_vfx_checks_completed", ok and "yes" or tostring(err), "yes", ok)
		ReplicatedStorage:SetAttribute("BossVfxForce", nil)
		h.player:SetAttribute("ReduceEffects", savedReduce)
		state(res, "Idle", 0)
		setup(res, "restore:boss_ui")
	end

	-- The jointed Elf Mage in game (design doc 4.37 "Animation rework", BOSS_EVENT_SPEC "Animation rework" Rigs; task a4-mage), as
	-- ui_boss_king_rig. Contract (implementer: report a change, do not loosen): workspace.BossArenaPreview holds Model ElfMage with
	-- BaseParts named as BossMagePoses.Bind: Torso, Head, Left/RightUpperArm, Left/RightLowerArm, Left/RightUpperLeg,
	-- Left/RightLowerLeg, TailL1..3, TailR1..3, Staff, and none of LeftArm, RightArm, LeftLeg, RightLeg, TailL, TailR. The staff's
	-- axis is its BasePart's longest side. Until the jointed meshes are uploaded the rig falls back to the old meshes on the upper
	-- segments, so rig_jointed_parts stays red then; the pose checks use only Head and Staff and still run. A sanity check that
	-- lightning plays on the jointed rig, not exact numbers: at 1.0 s (cast raise, key 3 at 0.95 s) the staff's upper end is above
	-- her head and the staff upright; at 2.05 s (the first strike, key 6 at 2.0 s "levelled at the arena") the staff is near level.
	-- Her colosseum C in game (contract above the helpers: MageArena, late meshes, budget, lanes and her space clear).
	function scenarios.ui_boss_mage_arena(res)
		local ok, err = xpcall(function()
			setup(res, "boss_ui_gear:2")
			state(res, "Idle", 0)
			boss(res, MAGE)
			state(res, "Prep", 5, 4000, 4000, true, 100)
			local Arena = ((optional("BossArenaConfig") or {}).For or function() end)(MAGE)
			check(res, "mage_arena_config_loads", Arena ~= nil, true)
			check(res, "mage_model_present", mageWaitFor(function()
				return inPreview("ElfMage")
			end) ~= nil, true)
			local data = mageArenaData()
			check(res, "mage_arena_late_data_arrived", data ~= nil, true)
			local arena = mageWaitFor(function()
				return inPreview("MageArena")
			end)
			check(res, "mage_arena_built", arena ~= nil and (arena:IsA("Folder") or arena:IsA("Model")), true)
			if not (arena and Arena and data) then
				return
			end
			-- Scan once the view says it is built (every piece placed, the mesh loads finished or timed out), not after a fixed wait.
			local built = mageWaitFor(function()
				return arena:GetAttribute("Built") == true
			end, MAGE_BUILT_WAIT)
			check(res, "mage_arena_built_in_time", built == true, true)
			local scan, mesh = checkMageArena(res, "mage_arena", arena, Arena, data)
			-- Every uploaded row stands as a mesh: with any upload, MeshParts are in the arena.
			h.check(
				res,
				"mage_arena_has_meshes_when_uploaded",
				scan.Meshes,
				mesh.Uploaded > 0 and "> 0" or "any",
				mesh.Uploaded == 0 or scan.Meshes > 0
			)
			-- Her parts and the golem's are not the arena's (they keep their own budgets).
			local mage = inPreview("ElfMage")
			check(res, "mage_model_not_in_arena", mage ~= nil and not mage:IsDescendantOf(arena), true)
		end, debug.traceback)
		h.check(res, "mage_arena_checks_completed", ok and "yes" or tostring(err), "yes", ok)
		state(res, "Idle", 0)
		setup(res, "restore:boss_ui")
	end

	-- Her arena with no upload (owner's standing rule, Shared/PlazaPieces stand-ins: a row with Asset 0 is not uploaded yet and the
	-- game keeps a stand-in there). Test side: every row of this client's BossMageArena table is set to Asset 0 (put back after)
	-- and the arena is built again (boss switch). Each row stands once per Placed as a stand-in Part named its key, of its Size, no
	-- MeshPart under MageArena; the arena still works: <= 220 pieces, lanes and her space clear. Then the ids go back.
	function scenarios.ui_boss_mage_arena_standins(res)
		local saved, data = {}, nil
		local function rebuilt(before)
			boss(res, "boss_king")
			mageWaitFor(function()
				return inPreview("MageArena") == nil
			end)
			boss(res, MAGE)
			local arena = mageWaitFor(function()
				local found = inPreview("MageArena")
				return found ~= before and found or nil
			end)
			-- a fresh Built: the new folder starts false (found ~= before), and only its own build sets it true
			local built = arena
				and mageWaitFor(function()
					return arena.Parent ~= nil and arena:GetAttribute("Built") == true
				end, MAGE_BUILT_WAIT)
			check(res, "mage_rebuild_built_in_time", built == true, true)
			return arena
		end
		local ok, err = xpcall(function()
			setup(res, "boss_ui_gear:2")
			state(res, "Idle", 0)
			boss(res, MAGE)
			state(res, "Prep", 5, 4000, 4000, true, 100)
			local Arena = ((optional("BossArenaConfig") or {}).For or function() end)(MAGE)
			check(res, "mage_arena_config_loads", Arena ~= nil, true)
			data = mageArenaData()
			check(res, "mage_arena_late_data_arrived", data ~= nil, true)
			local rows = data and type(data.Meshes) == "table" and data.Meshes or {}
			local count = 0
			for key, row in rows do
				count += 1
				if type(row) == "table" then
					saved[key] = row.Asset
					row.Asset = 0
				end
			end
			h.check(res, "mage_arena_mesh_rows", count, "> 0", count > 0)
			local first = mageWaitFor(function()
				return inPreview("MageArena")
			end)
			check(res, "mage_arena_built", first ~= nil, true)
			local arena = first and rebuilt(first)
			check(res, "standin_arena_built", arena ~= nil, true)
			if not (arena and Arena and count > 0) then
				return
			end
			local okPeek, now = pcall(function()
				return require(Shared:WaitForChild("LateData")).Peek("BossMageArena")
			end)
			check(res, "standin_table_kept", okPeek and rawequal(now, data), true) -- the build read the table set to Asset 0
			local scan = checkMageArena(res, "standin", arena, Arena, data)
			check(res, "standin_no_mesh_parts", scan.Meshes, 0)
			local uploaded = 0
			for key, asset in saved do
				rows[key].Asset = asset
				uploaded += (type(asset) == "number" and asset > 0) and 1 or 0
			end
			saved = {}
			local back = rebuilt(arena)
			check(res, "meshes_arena_rebuilt", back ~= nil, true)
			if back and uploaded > 0 then
				local meshes = scanMageArena(back, Arena, data).Meshes
				h.check(res, "meshes_back_after_ids", meshes, "> 0", meshes > 0)
				h.checkList(res, "meshes_back_mesh_or_stand_in", mageMeshContract(back, data).WrongKind)
			end
		end, debug.traceback)
		h.check(res, "mage_standin_checks_completed", ok and "yes" or tostring(err), "yes", ok)
		for key, asset in saved do
			local row = data and data.Meshes and data.Meshes[key]
			if row then
				row.Asset = asset
			end
		end
		state(res, "Idle", 0)
		setup(res, "restore:boss_ui")
	end

	-- Her arena's glow (contract above the helpers: tag MageArenaGlow, attribute Glow; strike dim and REDUCED EFFECTS).
	function scenarios.ui_boss_mage_arena_glow(res)
		local CollectionService = game:GetService("CollectionService")
		local savedReduce = h.player:GetAttribute("ReduceEffects")
		local function tagged()
			local folder = workspace:FindFirstChild("BossArenaPreview")
			local list = {}
			for _, d in CollectionService:GetTagged(MAGE_GLOW_TAG) do
				if folder and d:IsDescendantOf(folder) then
					table.insert(list, d)
				end
			end
			return list
		end
		local function poolDrawn(d)
			if d:IsA("BasePart") then
				return d.Transparency < 1
			elseif d:IsA("Decal") then -- Texture is a Decal
				return d.Transparency < 1
			elseif d:IsA("GuiObject") then
				local gui = d:FindFirstAncestorWhichIsA("LayerCollector")
				return gui ~= nil and gui.Enabled and d.Visible
			end
			return false
		end
		-- { Most = highest Glow seen, Least, Neon = tagged BaseParts drawn Neon, Pools = pools drawn, Lights = { [light] = Brightness } }
		local function glowNow()
			local out = { Most = -math.huge, Least = math.huge, Neon = 0, Pools = 0, Lights = {}, Missing = 0 }
			for _, d in tagged() do
				local level = d:GetAttribute("Glow")
				if type(level) ~= "number" then
					out.Missing += 1
				else
					out.Most, out.Least = math.max(out.Most, level), math.min(out.Least, level)
				end
				if d:GetAttribute("Pool") == true then
					out.Pools += poolDrawn(d) and 1 or 0
				elseif d:IsA("BasePart") and d.Material == Enum.Material.Neon and d.Transparency < 1 then
					out.Neon += 1
				end
				if d:IsA("Light") then
					out.Lights[d] = d.Enabled and d.Brightness or 0
				end
			end
			return out
		end
		local ok, err = xpcall(function()
			setup(res, "boss_ui_gear:2")
			h.player:SetAttribute("ReduceEffects", nil)
			state(res, "Idle", 0)
			boss(res, MAGE)
			state(res, "Prep", 5, 4000, 4000, true, 100)
			local data = mageArenaData()
			check(res, "mage_arena_late_data_arrived", data ~= nil, true)
			local arena = mageWaitFor(function()
				return inPreview("MageArena")
			end)
			check(res, "mage_arena_built", arena ~= nil, true)
			if not (arena and data) then
				return
			end
			local built = mageWaitFor(function()
				return arena:GetAttribute("Built") == true
			end, MAGE_BUILT_WAIT)
			check(res, "mage_glow_built_in_time", built == true, true)
			-- What should carry the tag, from the table.
			local rows = type(data.Meshes) == "table" and data.Meshes or {}
			local wantPieces, wantPools, wantLights = 0, 0, 0
			for _, row in rows do
				if type(row) == "table" and row.Glow == true and type(row.Placed) == "table" then
					wantPieces += #row.Placed
				end
			end
			for _ in type(data.Pools) == "table" and data.Pools or {} do
				wantPools += 1
			end
			for _, light in type(data.Lights) == "table" and data.Lights or {} do
				wantLights += type(light) == "table" and light.Role == "Arena" and 1 or 0
			end
			local pieces, pools, lights = 0, 0, 0
			for _, d in tagged() do
				if d:GetAttribute("Pool") == true then
					pools += 1
				elseif d:IsA("Light") then
					lights += 1
				elseif d:IsA("BasePart") and type(rows[d.Name]) == "table" and rows[d.Name].Glow == true then
					pieces += 1
				end
			end
			h.check(res, "glow_pieces_tagged", pieces, wantPieces, wantPieces > 0 and pieces == wantPieces)
			h.check(res, "glow_pools_tagged", pools, wantPools, wantPools > 0 and pools == wantPools)
			h.check(res, "glow_arena_lights_tagged", lights, wantLights, wantLights > 0 and lights == wantLights)
			local rest = glowNow()
			check(res, "glow_attribute_on_every_tagged", rest.Missing, 0)
			h.check(res, "glow_full_at_rest", rest.Least, ">= 0.99", rest.Least >= 0.99 and rest.Least < math.huge)
			h.check(res, "glow_neon_drawn_at_rest", rest.Neon, "> 0", rest.Neon > 0)
			h.check(res, "glow_pools_drawn_at_rest", rest.Pools, "> 0", rest.Pools > 0)

			-- Her strike dim: Lightning forced, in the fight (as ui_boss_mage_vfx's room watch).
			state(res, "Fight", Cfg.PrepSeconds + Cfg.IntroSeconds + 1, 4000, 4000, true, 100)
			task.wait(1)
			local before = glowNow()
			ReplicatedStorage:SetAttribute("BossVfxForce", "")
			task.wait()
			ReplicatedStorage:SetAttribute("BossVfxForce", "Lightning")
			local born, most, lightLow = os.clock(), -math.huge, {}
			while os.clock() - born < 2.0 do
				if os.clock() - born >= 0.5 and os.clock() - born <= 1.8 then
					local now = glowNow()
					most = math.max(most, now.Most)
					for light, b in now.Lights do
						lightLow[light] = math.min(lightLow[light] or math.huge, b)
					end
				end
				task.wait(0.05)
			end
			h.check(res, "glow_dims_with_strike", most, "<= " .. MAGE_GLOW_STRIKE_MAX, most <= MAGE_GLOW_STRIKE_MAX)
			local undimmed = {}
			for light, b in before.Lights do
				if b > 0 and (lightLow[light] or b) > MAGE_GLOW_STRIKE_MAX * b + 1e-3 then
					table.insert(undimmed, light.Name)
				end
			end
			h.checkList(res, "glow_arena_lights_dim_with_strike", undimmed)
			task.wait(math.max(0, 2.0 + 0.5 + 1.2 - (os.clock() - born)))
			local settled = glowNow()
			h.check(
				res,
				"glow_back_after_strike",
				settled.Least,
				">= 0.99",
				settled.Least >= 0.99 and settled.Least < math.huge
			)
			ReplicatedStorage:SetAttribute("BossVfxForce", "")

			-- REDUCED EFFECTS: the arena's glow off, and stays off; back with effects on.
			h.player:SetAttribute("ReduceEffects", true)
			task.wait(1)
			local seenOn, stop = false, os.clock() + 2
			local off = glowNow()
			while os.clock() < stop do
				local now = glowNow()
				seenOn = seenOn or now.Most > 0 or now.Neon > 0 or now.Pools > 0
				task.wait(0.05)
			end
			h.check(res, "glow_off_reduced", off.Most, "0", off.Most == 0 or off.Most == -math.huge)
			check(res, "glow_neon_off_reduced", off.Neon, 0)
			check(res, "glow_pools_off_reduced", off.Pools, 0)
			check(res, "glow_stays_off_reduced", seenOn, false)
			h.player:SetAttribute("ReduceEffects", nil)
			task.wait(1)
			local back = glowNow()
			h.check(res, "glow_back_with_effects", back.Least, ">= 0.99", back.Least >= 0.99 and back.Least < math.huge)
		end, debug.traceback)
		h.check(res, "mage_glow_checks_completed", ok and "yes" or tostring(err), "yes", ok)
		ReplicatedStorage:SetAttribute("BossVfxForce", "")
		h.player:SetAttribute("ReduceEffects", savedReduce)
		state(res, "Idle", 0)
		setup(res, "restore:boss_ui")
	end

	-- Her arena's real lights under REDUCED EFFECTS (owner 2026-11-30, design doc 4.37 "Her colosseum, C"): the 8 torches and the
	-- pool spot (table rows with Role "Arena") go off at once when ReduceEffects goes on, are not destroyed, and are on again at
	-- once when it goes off: at rest at their table brightness, mid-strike at the strike dim's level (their Glow reads it).
	function scenarios.ui_boss_mage_arena_lights_reduced(res)
		local savedReduce = h.player:GetAttribute("ReduceEffects")
		local AT_ONCE = 0.25 -- s: a few frames
		local ok, err = xpcall(function()
			setup(res, "boss_ui_gear:2")
			h.player:SetAttribute("ReduceEffects", nil)
			state(res, "Idle", 0)
			boss(res, MAGE)
			state(res, "Prep", 5, 4000, 4000, true, 100)
			local data = mageArenaData()
			check(res, "lights_late_data_arrived", data ~= nil, true)
			local arena = mageWaitFor(function()
				return inPreview("MageArena")
			end)
			check(res, "lights_arena_built", arena ~= nil, true)
			if not (arena and data) then
				return
			end
			local built = mageWaitFor(function()
				return arena:GetAttribute("Built") == true
			end, MAGE_BUILT_WAIT)
			check(res, "lights_built_in_time", built == true, true)
			-- The Arena rows by name, and their Light instances under BossArenaPreview (outside BossEffects).
			local restOf, want = {}, 0
			for _, row in type(data.Lights) == "table" and data.Lights or {} do
				if type(row) == "table" and row.Role == "Arena" and type(row.Name) == "string" then
					restOf[row.Name] = row.Brightness
					want += 1
				end
			end
			local folder = workspace:FindFirstChild("BossArenaPreview")
			local lights = {}
			for _, d in folder and folder:GetDescendants() or {} do
				if d:IsA("Light") and restOf[d.Name] ~= nil and not d:FindFirstAncestor("BossEffects") then
					table.insert(lights, d)
				end
			end
			h.check(res, "lights_arena_found", #lights, want, want > 0 and #lights == want)
			local function list(pred)
				local bad = {}
				for _, light in lights do
					if pred(light) then
						table.insert(bad, light.Name)
					end
				end
				return bad
			end
			local function within(seconds, pred)
				local deadline = os.clock() + seconds
				local bad = list(pred)
				while #bad > 0 and os.clock() < deadline do
					task.wait()
					bad = list(pred)
				end
				return bad
			end
			local function isLit(light)
				return light.Enabled
			end
			local function isDark(light)
				return not light.Enabled
			end
			local function notAtRest(light)
				local rest = restOf[light.Name]
				return not (light.Enabled and math.abs(light.Brightness - rest) <= 0.01 * math.max(rest, 1e-3))
			end
			h.checkList(res, "lights_on_at_rest", list(notAtRest))

			-- Toggle on, out of a strike: off at once, kept (not destroyed), and stays off.
			h.player:SetAttribute("ReduceEffects", true)
			h.checkList(res, "lights_off_at_once_reduced", within(AT_ONCE, isLit))
			h.checkList(
				res,
				"lights_kept_reduced",
				list(function(light)
					return not light:IsDescendantOf(workspace)
				end)
			)
			local stop, relit = os.clock() + 1.5, {}
			while os.clock() < stop do
				for _, name in list(isLit) do
					relit[name] = true
				end
				task.wait(0.05)
			end
			local relitList = {}
			for name in relit do
				table.insert(relitList, name)
			end
			h.checkList(res, "lights_stay_off_reduced", relitList)

			-- Toggle off: on again at once, at their table brightness.
			h.player:SetAttribute("ReduceEffects", nil)
			h.checkList(res, "lights_back_on_at_once", within(AT_ONCE, isDark))
			h.checkList(res, "lights_back_at_rest_brightness", within(1, notAtRest))

			-- Mid-strike: off at once, then on again at once at the strike dim's level (Glow is Brightness over rest).
			state(res, "Fight", Cfg.PrepSeconds + Cfg.IntroSeconds + 1, 4000, 4000, true, 100)
			task.wait(1)
			ReplicatedStorage:SetAttribute("BossVfxForce", "")
			task.wait()
			ReplicatedStorage:SetAttribute("BossVfxForce", "Lightning")
			task.wait(0.8)
			h.player:SetAttribute("ReduceEffects", true)
			h.checkList(res, "lights_off_at_once_mid_strike", within(AT_ONCE, isLit))
			task.wait(0.3)
			h.player:SetAttribute("ReduceEffects", nil)
			h.checkList(res, "lights_back_on_at_once_mid_strike", within(AT_ONCE, isDark))
			h.checkList(
				res,
				"lights_back_at_dim_level_mid_strike",
				within(AT_ONCE, function(light)
					local rest = restOf[light.Name]
					local glow = light:GetAttribute("Glow")
					local level = rest > 0 and math.clamp(light.Brightness / rest, 0, 1) or 1
					return type(glow) ~= "number" or math.abs(glow - level) > 0.05
				end)
			)
			ReplicatedStorage:SetAttribute("BossVfxForce", "")
			task.wait(2.0 + 0.5 + 1.2)
			h.checkList(res, "lights_at_rest_after_strike", within(1, notAtRest))
		end, debug.traceback)
		h.check(res, "mage_lights_checks_completed", ok and "yes" or tostring(err), "yes", ok)
		ReplicatedStorage:SetAttribute("BossVfxForce", "")
		h.player:SetAttribute("ReduceEffects", savedReduce)
		state(res, "Idle", 0)
		setup(res, "restore:boss_ui")
	end

	function scenarios.ui_boss_mage_rig(res)
		local JOINTED = {
			"Torso",
			"Head",
			"LeftUpperArm",
			"LeftLowerArm",
			"RightUpperArm",
			"RightLowerArm",
			"LeftUpperLeg",
			"LeftLowerLeg",
			"RightUpperLeg",
			"RightLowerLeg",
			"TailL1",
			"TailL2",
			"TailL3",
			"TailR1",
			"TailR2",
			"TailR3",
			"Staff",
		}
		local LIGHTNING_AT = 2.0 -- the Lightning event in lightning's local time (BossDodge's moment)
		local ok, err = xpcall(function()
			setup(res, "boss_ui_gear:2")
			state(res, "Idle", 0)
			boss(res, MAGE)
			state(res, "Prep", 5, 4000, 4000, true, 100)
			local deadline, mage = os.clock() + BUILD_WAIT, nil
			repeat
				local folder = workspace:FindFirstChild("BossArenaPreview")
				mage = folder and folder:FindFirstChild("ElfMage", true)
				if not mage then
					task.wait(0.05)
				end
			until mage or os.clock() > deadline
			check(res, "rig_mage_present", mage ~= nil and mage:IsA("Model"), true)
			if not mage then
				return
			end
			local missing = {}
			for _, name in JOINTED do
				local part = mage:FindFirstChild(name, true)
				if not (part and part:IsA("BasePart")) then
					table.insert(missing, name)
				end
			end
			h.checkList(res, "rig_jointed_parts", missing)
			for _, name in { "LeftArm", "RightArm", "LeftLeg", "RightLeg", "TailL", "TailR" } do
				check(res, "rig_no_unjointed_" .. name, mage:FindFirstChild(name, true), nil)
			end
			local index, at = firstMoment("Lightning")
			check(res, "rig_lightning_moment_found", index ~= nil, true)
			local staff, head = mage:FindFirstChild("Staff", true), mage:FindFirstChild("Head", true)
			check(
				res,
				"rig_staff_and_head",
				staff ~= nil and head ~= nil and staff:IsA("BasePart") and head:IsA("BasePart"),
				true
			)
			if not index or not (staff and head and staff:IsA("BasePart") and head:IsA("BasePart")) then
				return
			end
			-- lightning's local time `localTime`, then a few frames to pose: the staff's unit axis, its upper end's height above
			-- the top of her head's box.
			local function at_(localTime)
				state(
					res,
					"Fight",
					Cfg.PrepSeconds + Cfg.IntroSeconds + at - LIGHTNING_AT + localTime,
					4000,
					4000,
					true,
					100
				)
				task.wait(0.1)
				local size, cf = staff.Size, staff.CFrame
				local axis, length = cf.RightVector, size.X
				if size.Y > length then
					axis, length = cf.UpVector, size.Y
				end
				if size.Z > length then
					axis, length = cf.LookVector, size.Z
				end
				local top = staff.Position.Y + math.abs(axis.Y) * length / 2
				local headTop = -math.huge
				for _, x in { -0.5, 0.5 } do
					for _, y in { -0.5, 0.5 } do
						for _, z in { -0.5, 0.5 } do
							headTop = math.max(headTop, (head.CFrame * (head.Size * Vector3.new(x, y, z))).Y)
						end
					end
				end
				return axis, top - headTop
			end
			local castAxis, castAbove = at_(1.0)
			h.check(res, "rig_cast_staff_above_head", castAbove, "> 0", castAbove > 0)
			h.check(res, "rig_cast_staff_upright", math.abs(castAxis.Y), ">= 0.8", math.abs(castAxis.Y) >= 0.8)
			local strikeAxis = at_(2.05)
			h.check(res, "rig_strike_staff_level", math.abs(strikeAxis.Y), "<= 0.5", math.abs(strikeAxis.Y) <= 0.5)
		end, debug.traceback)
		h.check(res, "mage_rig_checks_completed", ok and "yes" or tostring(err), "yes", ok)
		state(res, "Idle", 0)
		setup(res, "restore:boss_ui")
	end

	return { Scenarios = scenarios, After = after }
end

return Module
