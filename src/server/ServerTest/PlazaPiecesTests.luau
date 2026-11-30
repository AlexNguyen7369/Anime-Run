--!nonstrict
-- BRIEF: WORLD_REDESIGN_SPEC 4.2, the spawn pieces' code before and after their upload (Shared/PlazaPieces, Shared/PlazaPieceAssets,
-- Server/PlazaDressing, Shared/SpawnArea). off_*: with every Asset 0 the plaza is today's: the dressing plan is PlazaAssets'
-- own, no new stand-in, look, touch part, tag or merchant. on_*: with ids filled in (made up, put back after) each piece stands once,
-- by world and state, the old mesh and sign of its place go, and the stand-in is hidden only by a loaded mesh.
-- Not covered: loading, how anything looks, walking against the collision parts, the client scripts' wiring.
-- Offline: lune run tools/lune/server_scenarios <1|2> PlazaPiecesTests.plaza_pieces
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local H = require(script.Parent.AcceptanceSupport)
local Shared = ReplicatedStorage.Shared
local Tests = {}

local KEYS = {
	"WorldGateLocked",
	"WorldGateOpen",
	"BossGateClosed",
	"BossGateOpen",
	"AltarGreatLotusLocked",
	"AltarGreatLotusUnlocked",
	"AltarTwinRoofLocked",
	"AltarTwinRoofUnlocked",
	"SHOPStall",
	"MarketStall",
	"IndexBoard",
	"SenseiDais",
}
-- Rows hub layout H1 removes (owner 2026-11-30, design doc 4.43 "Hub layout H1" 4 and 5): the potion stall and the sky loop
local GONE = { "POTIONSStall", "SkyLoop" }

-- The merchants' poses: where a limb's end stands in the approved draft (tools/blender/plaza/draft_merchants.py turn() on (0, 0, -1), in the built
-- rig's studs from its feet), as (-x, z, y): right, up, back of the rig
local LIMB_ENDS = {
	ShopStall = {
		RightArm = Vector3.new(1.895, 2.889, -1.588),
		LeftArm = Vector3.new(-1.602, 2.852, -1.625),
	},
	Marketplace = {
		RightArm = Vector3.new(1.718, 2.892, -1.635),
		LeftArm = Vector3.new(-1.718, 2.892, -1.635),
	},
	IndexBoard = {
		LeftArm = Vector3.new(-1.472, 2.973, -1.715),
		RightArm = Vector3.new(1.538, 2.024, -0.278),
	},
	CheckpointNpc = {
		RightArm = Vector3.new(2.004, 5.659, -0.939),
		LeftArm = Vector3.new(-1.935, 2.135, 0.484),
		RightLeg = Vector3.new(0.709, 0.011, 0),
		LeftLeg = Vector3.new(-0.709, 0.011, 0),
	},
}

-- Spawn layout L5 (owner 2026-11-29, WORLD_REDESIGN_SPEC 4.3 "Pedestal slots"): plaza (x, z) of the four slots, the slots'
-- floor y, and the spot tolerance of plaza_build / spawn_area (2.5)
local L5_SLOTS =
	{ Vector2.new(-23.7, 0.9), Vector2.new(-31.1, 7.7), Vector2.new(-38.4, 14.5), Vector2.new(-45.7, 21.3) }
local L5_SLOT_FLOOR = 3.4
local L5_POS_TOL = 2.5
-- WORLD_REDESIGN_SPEC 4.3 Facing (owner 2026-11-30 "Face the path"): every slot turns toward the walkway as drafted
-- (draft_spawn_layouts.py ped_face "path": toward the path, 0.55 back toward the spawn); 0.98 as plaza_build's facing checks
local L5_SLOT_FACE = (Vector2.new(0.6805, 0.7328) - Vector2.new(-84, 78).Unit * 0.55).Unit
local L5_FACE_MIN = 0.98

-- The Boss Gate's open mesh in parts (owner 2026-11-29 "Swinging doors", design doc 4.48): the static body stands in BossGateOpen's
-- place, the leaves and the fire move on the client (Client/PortalMotionView)
local SPLIT = { "BossGateOpenBody", "BossGateLeafL", "BossGateLeafR", "BossGateFireSheet" }

local function find(root, class, name)
	for _, d in root and root:GetDescendants() or {} do
		if d:IsA(class) and (name == nil or d.Name == name) then
			return d
		end
	end
	return nil
end

local function count(list, key)
	local n, row = 0, nil
	for _, r in list do
		if r.Key == key then
			n, row = n + 1, r
		end
	end
	return n, row
end

function Tests.plaza_pieces()
	local r, flag = H.report("plaza_pieces")
	local Pieces = H.module(Shared, "PlazaPieces")
	flag("module", Pieces ~= nil)
	if not Pieces then
		return r
	end
	local Layout, SpawnArea = require(Shared.PlazaAssets), require(Shared.SpawnArea)
	local WorldConfig, Boss = require(Shared.WorldConfig), require(Shared.BossGateConfig)
	local oldWorld, oldOpen, oldLive = WorldConfig.Id, WorldConfig.GATE_OPEN, Boss.LIVE
	local oldMerchants = Pieces.MERCHANTS_LIVE
	local ids = {}
	for key, row in Pieces.Assets do
		ids[key] = row.Asset
	end
	local function fill(n)
		for _, row in Pieces.Assets do
			row.Asset = n
		end
	end
	-- The Boss Gate's open mesh in parts (design doc 4.48, PORTAL_MOTION_SPEC "Uploads"): Shared/PortalPieceAssets
	local portal = Pieces.PortalAssets or {}
	local portalIds = {}
	for key, row in portal do
		portalIds[key] = row.Asset
	end
	local function fillSplit(n)
		for _, key in SPLIT do
			if portal[key] then
				portal[key].Asset = n
			end
		end
	end
	local function restore()
		for key, row in Pieces.Assets do
			row.Asset = ids[key]
		end
		for key, row in portal do
			row.Asset = portalIds[key]
		end
		WorldConfig.Id, WorldConfig.GATE_OPEN, Boss.LIVE = oldWorld, oldOpen, oldLive
		Pieces.MERCHANTS_LIVE = oldMerchants
	end
	local ok, err = xpcall(function()
		for _, key in KEYS do
			local row = Pieces.Assets[key]
			flag("row_" .. key, row ~= nil and type(row.Asset) == "number" and next(row.Parts) ~= nil)
		end
		for _, key in GONE do
			flag("no_row_" .. key, Pieces.Assets[key] == nil and Layout.Assets[key] == nil)
		end
		-- owner 2026-11-25: 17.5 on the lotus, 25 on the roof stage, Kakashe the smaller one; today's altar keeps 7
		for world, size in { 17.5, 25 } do
			WorldConfig.Id = world
			fill(0)
			flag("altar_model_size_before_w" .. world, Pieces.AltarModelSize() == 7, Pieces.AltarModelSize(), 7)
			fill(1)
			flag("altar_model_size_w" .. world, Pieces.AltarModelSize() == size, Pieces.AltarModelSize(), size)
		end
		for name, row in H.module(Shared, "PlazaMerchants") do
			local want = name == "CheckpointNpc" and 0.75 or 1
			flag("merchant_scale_" .. name, row.Scale == want, row.Scale or -1, want)
		end
		-- the locked Mythic is not near-black any more; today's altar keeps its look. No contrast limit (owner 2026-11-25, question 31).
		for world = 1, 2 do
			WorldConfig.Id = world
			fill(0)
			local old = Pieces.LockedLook and Pieces.LockedLook()
			flag(
				"locked_look_before_w" .. world,
				old ~= nil and old.Color == Color3.fromRGB(24, 22, 30) and old.Transparency == 0.25
			)
			fill(1)
			local new = Pieces.LockedLook and Pieces.LockedLook()
			local approved = world == 1 and Color3.fromRGB(74, 66, 92) or Color3.fromRGB(132, 120, 152) -- owner 2026-11-25
			flag(
				"locked_colour_approved_w" .. world,
				new ~= nil and new.Color == approved,
				new and tostring(new.Color),
				tostring(approved)
			)
			local dark = new and H.contrast(Color3.fromRGB(24, 22, 30), new.Color) or 0
			flag("locked_look_not_near_black_w" .. world, dark >= 1.5, dark, 1.5)
		end
		WorldConfig.Id = oldWorld
		-- sky_loop_posts retired 2026-11-30: hub layout H1 removes the sky loop and its posts (design doc 4.43 "Hub layout H1" 5)
		local loop = Pieces.Assets.SkyLoop
		flag(
			"sky_loop_gone",
			loop == nil and Layout.LoopRadius == nil and Layout.LoopHeight == nil,
			loop and "SkyLoop row" or tostring(Layout.LoopRadius),
			"nil"
		)
		-- the uploads carry Blender's number on repeated names (seen in Studio 2026-11-25: "Body.001", "Glow_g_cyan.003")
		flag(
			"part_name_number",
			Pieces.PartName("Body.001") == "Body" and Pieces.PartName("Glow_g_cyan.003") == "Glow_g_cyan"
		)
		flag("part_name_plain", Pieces.PartName("Body") == "Body" and Pieces.PartName("Glow_e1") == "Glow_e1")
		flag(
			"part_missing_not_complete",
			Pieces.Complete({ Parts = { Body = 1, Glow_a = 1 } }, { Glow_a = {} }) == false
		)
		flag("parts_all_complete", Pieces.Complete({ Parts = { Body = 1 } }, { Body = {} }))
		flag("merchants_on", oldMerchants == true) -- owner 2026-11-25: "merchants can be added already to merge"
		-- owner 2026-11-29 (design doc change log "for now, remove saitama gamepass pedastal", and L5 "stays hidden"): shipped off
		flag(
			"exclusive_pedestal_hidden",
			Pieces.EXCLUSIVE_PEDESTAL_LIVE == false,
			tostring(Pieces.EXCLUSIVE_PEDESTAL_LIVE),
			"false"
		)
		-- owner 2026-11-26: "Ensure boss gate added to world 2 location, gate A of approved gate blends": on in World 2 only
		flag("boss_gate_on_in_world2_only", oldLive == (oldWorld == 2), tostring(oldLive), tostring(oldWorld == 2))
		local gateRows = Pieces.Assets.BossGateClosed and Pieces.Assets.BossGateOpen
		flag(
			"boss_gate_uploaded",
			gateRows ~= nil and ids.BossGateClosed == 125398438490160 and ids.BossGateOpen == 85973554587379,
			tostring(ids.BossGateClosed) .. " " .. tostring(ids.BossGateOpen),
			"125398438490160 85973554587379"
		)

		for _, world in { 1, 2 } do
			WorldConfig.Id = world
			local w = "w" .. world .. "_"

			-- Nothing uploaded: today's plaza
			fill(0)
			Boss.LIVE = false
			local off = Pieces.Plan(Layout, false)
			-- today's rows, less the exclusive pedestal while it is hidden (owner 2026-11-29)
			local todays = {}
			for _, row in Layout.Placed do
				if not (row.Key == "LegendPedestal" and not Pieces.EXCLUSIVE_PEDESTAL_LIVE) then
					table.insert(todays, row)
				end
			end
			local pedestalShown = false
			for _, row in off.Placed do
				pedestalShown = pedestalShown or row.Key == "LegendPedestal"
			end
			flag(w .. "exclusive_pedestal_follows_switch", pedestalShown == Pieces.EXCLUSIVE_PEDESTAL_LIVE)
			-- audit 2026-11-29 T-26: the owner's switch itself is pinned (design doc line 342, 4.24 rule; change log line 1140, owner 2026-11-29: hidden from
			-- the spawn in both worlds "for now"); turning it back on needs the owner and a rule entry first
			flag(
				w .. "exclusive_pedestal_hidden_owner_2026_11_29",
				Pieces.EXCLUSIVE_PEDESTAL_LIVE == false and not pedestalShown
			)
			local same = #off.Placed == #todays and #off.Signs == #Layout.Signs
			for i, row in todays do
				local got = off.Placed[i]
				same = same and got.Key == row.Key and got.Pos == row.Pos and got.Face == row.Face and got.Tag == nil
			end
			for i, row in Layout.Signs do
				same = same and off.Signs[i].Text == row.Text and off.Signs[i].Pos == row.Pos
			end
			for key, row in Layout.Assets do
				same = same and off.Assets[key] == row
			end
			for key in off.Assets do
				same = same and Layout.Assets[key] ~= nil
			end
			flag(w .. "off_plan_is_todays", same)
			local area = SpawnArea.Build(CFrame.new())
			local altar, gate = area:FindFirstChild("SidekickAltar"), area:FindFirstChild("WorldGate")
			flag(w .. "off_no_look", altar:GetAttribute("Look") == nil)
			flag(w .. "off_no_lock_spot", find(altar, "Attachment", "LockSpot") == nil)
			flag(
				w .. "off_gate_is_the_ring",
				gate.Portal.Shape == Enum.PartType.Cylinder and find(gate, "Part", "Ring") ~= nil
			)
			flag(w .. "off_no_merchant", find(area, "Model", "Merchant") == nil)
			-- A gate off and ids there: still no boss gate
			fill(1)
			local silent = Pieces.Plan(Layout, false)
			flag(
				w .. "on_boss_gate_off_not_planned",
				count(silent.Placed, "BossGateOpen") + count(silent.Placed, "BossGateClosed") == 0
			)
			flag(w .. "on_boss_gate_off_not_loaded", silent.Assets.BossGateOpen == nil)
			Boss.LIVE = true

			-- The open mesh in parts: once all four parts are uploaded, the body stands with the open tag in place of BossGateOpen
			-- (never both), and the gate's stand-in waits for every part; one part missing keeps BossGateOpen whole
			flag(
				w .. "split_rows",
				Pieces.PortalAssets ~= nil and portal.BossGateOpenBody ~= nil and portal.BossGateLeafL ~= nil
			)
			fillSplit(1)
			local split = Pieces.Plan(Layout, false)
			local nBody, body = count(split.Placed, "BossGateOpenBody")
			flag(w .. "split_body_open_tag", nBody == 1 and body.Tag == Boss.OPEN_TAG, nBody, 1)
			flag(
				w .. "split_no_whole_open_mesh",
				count(split.Placed, "BossGateOpen") == 0 and split.Assets.BossGateOpen == nil
			)
			local nClosed = count(split.Placed, "BossGateClosed")
			flag(w .. "split_closed_stays", nClosed == 1, nClosed, 1)
			local moving = 0
			for _, key in { "BossGateLeafL", "BossGateLeafR", "BossGateFireSheet" } do
				moving += count(split.Placed, key)
			end
			flag(w .. "split_moving_parts_not_placed", moving == 0, moving, 0)
			local gateNeeds = {}
			for _, key in split.Replaces.BossGate or {} do
				gateNeeds[key] = true
			end
			local all = gateNeeds.BossGateClosed == true
			for _, key in SPLIT do
				all = all and gateNeeds[key] == true and split.Assets[key] ~= nil
			end
			flag(w .. "split_waits_for_every_part", all)
			flag(w .. "split_named", split.GateSplit ~= nil and Pieces.Loaded(split.GateSplit, gateNeeds))
			local noFire = table.clone(gateNeeds)
			noFire.BossGateFireSheet = nil
			flag(w .. "split_part_missing_not_loaded", Pieces.Loaded(body and body.Needs, noFire) == false)
			if portal.BossGateLeafR then
				portal.BossGateLeafR.Asset = 0
			end
			local partial = Pieces.Plan(Layout, false)
			flag(
				w .. "split_partial_keeps_whole_mesh",
				count(partial.Placed, "BossGateOpen") == 1
					and count(partial.Placed, "BossGateOpenBody") == 0
					and partial.GateSplit == nil
			)
			fillSplit(0)

			for _, locked in { true, false } do
				local plan = Pieces.Plan(Layout, locked)
				local key = w .. (locked and "locked_" or "open_")
				local lockedGate, openGate = count(plan.Placed, "WorldGateLocked"), count(plan.Placed, "WorldGateOpen")
				flag(key .. "one_world_gate", lockedGate == (locked and 1 or 0) and openGate == (locked and 0 or 1))
				local mine, theirs = "AltarGreatLotus", "AltarTwinRoof"
				if world == 2 then
					mine, theirs = theirs, mine
				end
				for _, state in { "Locked", "Unlocked" } do
					local n, row = count(plan.Placed, mine .. state)
					flag(key .. "altar_" .. state, n == 1 and row.Tag == Pieces.ALTAR_TAGS[state], n, 1)
					flag(
						key .. "no_other_altar_" .. state,
						count(plan.Placed, theirs .. state) == 0 and plan.Assets[theirs .. state] == nil
					)
				end
				for state, tag in { Closed = Boss.CLOSED_TAG, Open = Boss.OPEN_TAG } do
					local n, row = count(plan.Placed, "BossGate" .. state)
					flag(key .. "boss_" .. state, n == 1 and row.Tag == tag, n, 1)
				end
				for _, name in { "SHOPStall", "MarketStall", "IndexBoard", "SenseiDais" } do
					local n = count(plan.Placed, name)
					flag(key .. "once_" .. name, n == 1 and plan.Assets[name] == Pieces.Assets[name], n, 1)
				end
				-- hub layout H1: the potion stall and the sky loop stand nowhere
				for _, name in GONE do
					local n = count(plan.Placed, name)
					flag(key .. "no_" .. name, n == 0 and plan.Assets[name] == nil, n, 0)
				end
				flag(
					key .. "no_old_market_sign",
					count(plan.Placed, "MarketSign") == 0 and plan.Assets.MarketSign == nil
				)
				flag(
					key .. "other_meshes_stay",
					count(plan.Placed, "HeroTorii") == 1 and count(plan.Placed, "Lantern") == 4
				)
				-- four since hub layout H1 removed the POTIONS sign (was signs_stay_five)
				local potions = 0
				for _, sign in plan.Signs do
					potions += sign.Text == "POTIONS" and 1 or 0
				end
				flag(key .. "signs_stay_four", #plan.Signs == #Layout.Signs and #plan.Signs == 4, #plan.Signs, 4)
				flag(key .. "no_potions_sign", potions == 0, potions, 0)
				-- Spawn layout L5 (owner 2026-11-29, WORLD_REDESIGN_SPEC 4.3 "Pedestal slots", design doc 4.43 "Balcony prow" 3): all
				-- four slots are built as sealed lotus buds, slot 1 too while the Saitamo pedestal is hidden. Contract (proposed): one
				-- placed row whose Key holds "Bud" on each slot, standing on the slot's floor (y 3.4) or over it.
				for i, slot in L5_SLOTS do
					local buds, face = 0, -1
					for _, row in plan.Placed do
						local on = typeof(row.Pos) == "Vector3"
							and (Vector2.new(row.Pos.X, row.Pos.Z) - slot).Magnitude <= L5_POS_TOL
							and row.Pos.Y >= L5_SLOT_FLOOR - 0.1
						if on and string.find(row.Key, "Bud", 1, true) then
							buds += 1
							local f = typeof(row.Face) == "Vector3" and Vector2.new(row.Face.X, row.Face.Z)
							face = f and f.Magnitude > 1e-3 and f.Unit:Dot(L5_SLOT_FACE) or -1
						end
					end
					flag(key .. "l5_slot" .. i .. "_bud", buds == 1, buds, 1)
					flag(key .. "l5_slot" .. i .. "_faces_path", face >= L5_FACE_MIN, face, L5_FACE_MIN)
				end
				-- a stand-in is hidden only when all its meshes loaded; a half-loaded pair stands nowhere
				local half = { [mine .. "Locked"] = true, BossGateOpen = true }
				for _, row in plan.Placed do
					if row.Key == mine .. "Locked" or row.Key == "BossGateOpen" then
						flag(key .. "half_pair_not_placed_" .. row.Key, Pieces.Loaded(row.Needs, half) == false)
					end
				end
				flag(key .. "half_pair_keeps_altar", Pieces.Loaded(plan.Replaces.SidekickAltar, half) == false)
				flag(key .. "half_pair_keeps_boss_gate", Pieces.Loaded(plan.Replaces.BossGate, half) == false)
				for name, needs in plan.Replaces do
					flag(key .. "hides_by_mesh_" .. name, #needs > 0 and Pieces.Loaded(needs, {}) == false)
				end
			end
			flag(w .. "altar_shown_once", Pieces.ALTAR_TAGS.Locked ~= Pieces.ALTAR_TAGS.Unlocked)

			-- The stand-ins of the filled table
			local on = SpawnArea.Build(CFrame.new())
			local onAltar = on:FindFirstChild("SidekickAltar")
			flag(
				w .. "on_look",
				onAltar:GetAttribute("Look") == (world == 1 and "GreatLotus" or "TwinRoof"),
				tostring(onAltar:GetAttribute("Look"))
			)
			flag(w .. "on_lock_spot", find(onAltar, "Attachment", "LockSpot") ~= nil)
			local spot = find(onAltar, "Attachment", "ModelSpot")
			local stand = world == 1 and 10.3 or 8.55 -- what the draft's model stands on, studs over the floor
			local want = 1 + stand + (world == 1 and 17.5 or 25) / 2
			flag(
				w .. "on_model_stands",
				spot ~= nil and math.abs(spot.WorldCFrame.Position.Y - want) < 0.05,
				spot and spot.WorldCFrame.Position.Y,
				want
			)
			flag(w .. "on_altar_prompt", find(onAltar, "ProximityPrompt", "OpenSidekicks") ~= nil)
			local widest, tiers = 0, 0
			for _, d in onAltar:GetDescendants() do
				if d:IsA("BasePart") and d.Name == "Tier" then
					tiers += d.CanCollide ~= false and 1 or 0
					widest = math.max(widest, d.Size.X, d.Size.Y, d.Size.Z)
				end
			end
			flag(w .. "on_altar_tiers_collide", tiers >= 3 and widest >= (world == 1 and 36.7 or 60), widest)
			flag(w .. "on_gate_not_the_ring", find(on.WorldGate, "Part", "Ring") == nil)
			for name, old in { ShopStall = "Curtain", Marketplace = "Curtain", IndexBoard = "Post" } do
				local model = on:FindFirstChild(name)
				flag(
					w .. "on_new_stand_in_" .. name,
					model:FindFirstChild("Deck") ~= nil and model:FindFirstChild(old) == nil
				)
			end
			for stall, prompt in
				{
					ShopStall = "OpenShop",
					Marketplace = "OpenMarket",
					IndexBoard = "OpenIndex",
				}
			do
				local model = on:FindFirstChild(stall)
				flag(w .. "on_prompt_" .. stall, find(model, "ProximityPrompt", prompt) ~= nil)
				flag(w .. "on_marker_" .. stall, find(model, "Attachment", "MerchantSpot") ~= nil)
			end
			-- hub layout H1 (owner 2026-11-30): no potion stall, prompt or keeper in either world
			flag(w .. "on_no_PotionsStall", on:FindFirstChild("PotionsStall") == nil)
			flag(w .. "on_no_prompt_OpenPotions", find(on, "ProximityPrompt", "OpenPotions") == nil)
			local pad = false
			for _, d in on.Marketplace:GetDescendants() do
				pad = pad or CollectionService:HasTag(d, "MarketPad")
			end
			flag(w .. "on_market_pad_tag", pad)

			-- Merchants: one switch, and only on stalls that are there
			local Merchants = H.module(script.Parent.Parent, "PlazaMerchantRigs")
			flag(w .. "merchant_service", Merchants ~= nil)
			if Merchants then
				Pieces.MERCHANTS_LIVE = false -- the switch off, for this check only
				Merchants.Stand(on)
				flag(w .. "merchants_off_none", find(on, "Model", "Merchant") == nil)
				Pieces.MERCHANTS_LIVE = oldMerchants -- as shipped
				fill(0)
				Merchants.Stand(on)
				flag(w .. "merchants_need_the_stalls", find(on, "Model", "Merchant") == nil)
				fill(1)
				Merchants.Stand(on)
				Merchants.Stand(on) -- twice: still one each
				local n, loose = 0, 0
				for _, m in on:GetDescendants() do
					if m:IsA("Model") and m.Name == "Merchant" then
						n += 1
						for _, d in m:GetDescendants() do
							if
								d:IsA("BasePart")
								and not (
									d.Anchored
									and d.CanCollide == false
									and d.CanTouch == false
									and d.CanQuery == false
								)
							then
								loose += 1
							end
							loose += (d:IsA("Script") or d:IsA("ProximityPrompt")) and 1 or 0
						end
					end
				end
				-- four since hub layout H1 removed the Potions keeper (was merchants_on_five)
				flag(w .. "merchants_on_four", n == 4, n, 4)
				flag(w .. "merchants_static", loose == 0, loose, 0)
				-- posed as the draft, standing at the marker, at the row's scale
				for name, row in H.module(Shared, "PlazaMerchants") do
					local service = on:FindFirstChild(name)
					local rig = service and service:FindFirstChild("Merchant")
					local marker = find(service, "Attachment", "MerchantSpot")
					if not (rig and marker) then
						flag(w .. "merchant_posed_" .. name, false)
						continue
					end
					flag(w .. "merchant_posed_" .. name, next(row.Pose or {}) ~= nil)
					-- on: it stands at its marker. Every posed limb is over the marker's floor, within the rig's reach (3 studs a
					-- scale) and above it (offline PivotTo moves nothing, but the pose sets each posed limb from the marker)
					local feet = marker.WorldCFrame * CFrame.Angles(0, math.rad(row.Yaw or 0), 0)
					local worst, limbs = 0, 0
					for limb in row.Pose or {} do
						local part = rig:FindFirstChild(limb)
						local at = part and feet:PointToObjectSpace(part.CFrame.Position)
						limbs += 1
						worst = math.max(worst, at and at.Y > 0 and Vector2.new(at.X, at.Z).Magnitude or math.huge)
					end
					flag(w .. "on_merchant_stands_" .. name, limbs > 0 and worst <= 3 * row.Scale, worst, 3 * row.Scale)
					flag(w .. "on_merchant_in_its_service_" .. name, rig.Parent == service)
					local frame = marker.WorldCFrame * CFrame.Angles(0, math.rad(row.Yaw or 0), 0)
					for limb, at in LIMB_ENDS[name] or {} do
						local part = rig:FindFirstChild(limb)
						local tip = part.CFrame * Vector3.new(0, -row.Scale, 0) -- half of the built limb's 2 studs
						local away = (frame:PointToObjectSpace(tip) - at * row.Scale).Magnitude
						flag(w .. "merchant_" .. name .. "_" .. limb, away < 0.01, away, 0.01)
					end
					local label = rig:FindFirstChild("NameLabel")
					local hidden = label ~= nil and label.Enabled == false
					flag(w .. "merchant_label_" .. name, hidden == (name == "CheckpointNpc"))
				end
				flag(w .. "merchants_dummy_gone", on.CheckpointNpc:FindFirstChild("Rig") == nil)
				-- docs/BUGS.md merchant-names-cover-signs (lead, Studio 2026-11-25): a merchant's floating name never covers its
				-- stall's sign. Each name and sign as seen from the spawn and from 20, 30 and 40 studs in front of the stall (straight
				-- on and 30 degrees each side; eye 4.4, 8 or 12 studs over the floor: the head, the camera behind it, a raised camera).
				-- A label sized in pixels is judged on a phone, 400 px tall, 70 degrees field of view.
				local plan = Pieces.Plan(Layout, false)
				local hub = Vector3.new(118, 0, -80) -- SpawnArea.CENTRE: area (built at the origin) = world + this
				local SIGN_OF = {
					ShopStall = "SHOP",
					Marketplace = "MARKET",
					IndexBoard = "RUNNER INDEX",
				}
				local spawnPart = on:FindFirstChild("Spawn", true)
				local function project(eye, look, p)
					local right = look:Cross(Vector3.yAxis).Unit
					local up = right:Cross(look)
					local d = p - eye
					local z = d:Dot(look)
					return Vector2.new(d:Dot(right) / z, d:Dot(up) / z)
				end
				local function bounds(eye, look, points)
					local lo, hi = Vector2.new(math.huge, math.huge), Vector2.new(-math.huge, -math.huge)
					for _, p in points do
						local q = project(eye, look, p)
						lo, hi = lo:Min(q), hi:Max(q)
					end
					return lo, hi
				end
				for name, sign in SIGN_OF do
					local service = on:FindFirstChild(name)
					local rig = service and service:FindFirstChild("Merchant")
					local label = rig and rig:FindFirstChild("NameLabel")
					local marker = find(service, "Attachment", "MerchantSpot")
					local row = H.module(Shared, "PlazaMerchants")[name]
					local s
					for _, r0 in plan.Signs do
						if r0.Text == sign then
							s = r0
						end
					end
					if not (label and marker and s) then
						flag(w .. "merchant_name_clear_" .. name, false, "missing", "label, marker, sign")
						continue
					end
					local signAt = s.Pos + hub
					local sw, sh = math.max(#s.Text * s.Size * 0.72, 2), s.Size * 1.3 -- PlazaDressing sign()
					local signRight = s.Face:Cross(Vector3.yAxis).Unit
					local signPts = {}
					for _, c in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
						table.insert(signPts, signAt + signRight * c[1] * sw / 2 + Vector3.yAxis * c[2] * sh / 2)
					end
					-- where the label stands: its attachment, else the head of a rig standing at the marker
					local adornee = label.Adornee
					local centre = (adornee and adornee:IsA("Attachment") and adornee.WorldCFrame.Position)
						or (marker.WorldCFrame.Position + Vector3.new(0, 4.5 * row.Scale, 0))
					centre += (label.StudsOffsetWorldSpace or Vector3.zero) + (label.StudsOffset or Vector3.zero)
					local floorY = marker.WorldCFrame.Position.Y - row.Feet.Y
					local front = marker.WorldCFrame.LookVector
					local eyes, raisedSide = {}, {}
					for _, up in { 4.4, 8, 12 } do
						table.insert(eyes, spawnPart.CFrame.Position + Vector3.new(0, up, 0))
					end
					for _, dist in { 20, 30, 40 } do
						for _, deg in { -30, 0, 30 } do
							local dir = CFrame.Angles(0, math.rad(deg), 0):VectorToWorldSpace(front)
							for _, up in { 4.4, 8, 12 } do
								local e = marker.WorldCFrame.Position + dir * dist
								table.insert(eyes, Vector3.new(e.X, floorY + up, e.Z))
								raisedSide[#eyes] = up == 12 and deg ~= 0
							end
						end
					end
					-- Owner 2026-11-26 (Marketplace): "Readable, rare overlap": Rengoko's name is the same readable size as the
					-- others and may touch the MARKET sign from high side camera angles near the stall, never from the spawn or at
					-- player eye height. Only there, and only in the raised (eye 12) side (30 degree) views, may it overlap.
					local mayTouch = name == "Marketplace"
					local worst, overlaps, allowed = math.huge, 0, 0
					for i, eye in eyes do
						local look = (centre - eye).Unit
						local dist = (centre - eye).Magnitude
						local studsPerPx = 2 * dist * math.tan(math.rad(35)) / 400
						local w0 = label.Size.X.Scale + label.Size.X.Offset * studsPerPx
						local h0 = label.Size.Y.Scale + label.Size.Y.Offset * studsPerPx
						local right = look:Cross(Vector3.yAxis).Unit
						local up = right:Cross(look)
						local namePts = {}
						for _, c in { { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } } do
							table.insert(namePts, centre + right * c[1] * w0 / 2 + up * c[2] * h0 / 2)
						end
						local nLo, nHi = bounds(eye, look, namePts)
						local sLo, sHi = bounds(eye, look, signPts)
						-- the gap between the two screen boxes (negative: they overlap), in the view's units
						local gap = math.max(sLo.X - nHi.X, nLo.X - sHi.X, sLo.Y - nHi.Y, nLo.Y - sHi.Y)
						worst = math.min(worst, gap)
						if gap <= 0 and mayTouch and raisedSide[i] then
							allowed += 1
						elseif gap <= 0 then
							overlaps += 1
						end
					end
					flag(
						w .. "merchant_name_clear_" .. name,
						overlaps == 0,
						("%d of %d views overlap (%d allowed raised side views)"):format(overlaps, #eyes, allowed),
						"0"
					)
					flag(
						w .. "merchant_name_in_studs_" .. name,
						label.Size.X.Offset == 0 and label.Size.Y.Offset == 0,
						tostring(label.Size),
						"studs"
					)
					-- owner 2026-11-25 "Readable from spawn": the name at least READABLE_PX tall from the spawn (the head, eye 4.4) on a 1080
					-- px screen at 70 degrees field of view (proposed), its box wide enough for its letters, and its bottom over the
					-- merchant's hair, so the hair never covers it. Hair tops: studs over the feet at Scale 1, measured from the built
					-- meshes (draft_merchants.py load(), 2026-11-26).
					local READABLE_PX = 16
					local HAIR = { sea_navigator = 6.236, ds_flame = 6.96, fr_mage = 6.239 }
					local h1 = label.Size.Y.Scale
					local fromSpawn = (centre - (spawnPart.CFrame.Position + Vector3.new(0, 4.4, 0))).Magnitude
					local px = h1 / (2 * fromSpawn * math.tan(math.rad(35))) * 1080
					flag(w .. "merchant_name_readable_" .. name, px >= READABLE_PX, ("%.1f px"):format(px), READABLE_PX)
					local text = label:FindFirstChild("Name")
					local letters = text and #text.Text or 0
					flag(
						w .. "merchant_name_fits_text_" .. name,
						letters > 0 and label.Size.X.Scale >= h1 * 0.6 * letters,
						label.Size.X.Scale,
						h1 * 0.6 * letters
					)
					-- Over the hair, or in front of it: from none of the 30 views does a line to the name (5 x 3 points) pass through
					-- the box round the hair (feet frame at Scale 1, X across, Z to the back; measured as HAIR: everything over the
					-- head's centre)
					local HAIR_BOX = { ds_flame = { Vector3.new(-1.74, 5, -0.98), Vector3.new(1.74, 6.96, 1.48) } }
					local bottom = centre.Y - h1 / 2
					local hair = marker.WorldCFrame.Position.Y + (HAIR[row.Id] or math.huge) * row.Scale
					local hidden = 0
					local hairBox = HAIR_BOX[row.Id]
					if bottom < hair + 0.1 and hairBox then
						local feet = marker.WorldCFrame * CFrame.Angles(0, math.rad(row.Yaw or 0), 0)
						local lo, hi = hairBox[1] * row.Scale, hairBox[2] * row.Scale
						local function through(a, b) -- the segment a-b (feet frame) meets the box
							local t0, t1 = 0, 1
							for _, axis in { "X", "Y", "Z" } do
								local d = b[axis] - a[axis]
								if math.abs(d) < 1e-9 then
									if a[axis] < lo[axis] or a[axis] > hi[axis] then
										return false
									end
								else
									local u, v = (lo[axis] - a[axis]) / d, (hi[axis] - a[axis]) / d
									t0, t1 = math.max(t0, math.min(u, v)), math.min(t1, math.max(u, v))
									if t0 > t1 then
										return false
									end
								end
							end
							return true
						end
						for _, eye in eyes do
							local look = (centre - eye).Unit
							local right = look:Cross(Vector3.yAxis).Unit
							local up = right:Cross(look)
							local a = feet:PointToObjectSpace(eye)
							for gx = -2, 2 do
								for gy = -1, 1 do
									local p = centre + right * gx / 2 * label.Size.X.Scale / 2 + up * gy * h1 / 2
									hidden += through(a, feet:PointToObjectSpace(p)) and 1 or 0
								end
							end
						end
					end
					flag(
						w .. "merchant_name_over_hair_" .. name,
						bottom >= hair + 0.1 or (hairBox ~= nil and hidden == 0),
						("%.2f over the hair, %d hidden points"):format(bottom - hair, hidden),
						"0.1 over or 0 hidden"
					)
				end
			end
		end

		-- The locked and unlocked altar, one shown
		local Look = H.module(Shared, "PlazaPieceLook")
		flag("look_module", Look ~= nil)
		if Look and not workspace:FindFirstChild("SpawnArea") then
			local made = {}
			for state, tag in Pieces.ALTAR_TAGS do
				for _, name in { "Body", "Glow_g_pink" } do
					local part = Instance.new("Part")
					part.Name = name
					CollectionService:AddTag(part, tag)
					part.Parent = workspace
					local light = Instance.new("PointLight")
					light.Range = 18
					light.Parent = part
					table.insert(made, { part, state, name, light })
				end
			end
			for _, locked in { true, false } do
				Look.Altar(locked)
				for _, m in made do
					local shown = (m[2] == "Locked") == locked
					flag(
						("look_%s_%s_%s"):format(locked and "locked" or "unlocked", m[2], m[3]),
						m[1].Transparency == (shown and 0 or 1) and m[1].CastShadow == (shown and m[3] == "Body")
					)
					-- by its range: REDUCED EFFECTS (Client/BiomeEnvironment) owns Enabled and Brightness
					local range = shown and 18 or 0
					flag(
						("look_%s_%s_%s_light"):format(locked and "locked" or "unlocked", m[2], m[3]),
						m[4].Range == range,
						m[4].Range,
						range
					)
				end
			end
			for _, m in made do
				m[1]:Destroy()
			end
		end
	end, debug.traceback)
	restore()
	flag("plaza_pieces_completed", ok, ok and 1 or tostring(err))
	return r
end

return Tests
