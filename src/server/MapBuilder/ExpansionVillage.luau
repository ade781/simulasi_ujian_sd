--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local ExpansionVillage = {}

local STUDS = Config.STUDS_PER_METER
local ROAD_Y: number = Config.ROAD_ELEVATION_M or 0.40
local GROUND_Y: number = ROAD_Y - 0.03

local WALL_PALETTE: { Color3 } = table.freeze({
	SchoolPalette.Surroundings.HouseWallCream,
	Color3.fromRGB(204, 224, 200), -- soft mint
	Color3.fromRGB(238, 214, 192), -- warm peach
	Color3.fromRGB(240, 238, 230), -- cream white
	SchoolPalette.Surroundings.NeighborLightBlue,
})

local ROOF_PALETTE: { Color3 } = table.freeze({
	SchoolPalette.Surroundings.HouseRoofTerracotta,
	SchoolPalette.Exterior.RoofTerracotta,
	Color3.fromRGB(144, 74, 52),
})

local function hashId(id: string): number
	local h = 0
	for i = 1, #id do
		h = (h * 31 + string.byte(id, i)) % 65536
	end
	return h
end

local function getFacing(z: MapUtils.ZoneDef): string
	local m = z.meters
	if m.x_min < 34 and m.z_min < 40 then
		return "E"
	elseif m.z_min >= 54 then
		return "N"
	elseif m.x_min >= 38 and m.z_max <= 0 then
		return "S"
	elseif m.x_min >= 38 and m.z_min >= 0 and m.z_max <= 14 then
		return "N"
	elseif m.x_min >= 38 and m.z_min >= 15 and m.z_max <= 35 then
		return "S"
	end
	return "W"
end

-- Build a lightweight exterior-only Bantul village house shell (10 parts/house)
local function buildVillageHouse(parent: Folder, zone: MapUtils.ZoneDef): ()
	local m = zone.meters
	local h = hashId(zone.id)
	local wallColor = WALL_PALETTE[(h % #WALL_PALETTE) + 1]
	local roofColor = ROOF_PALETTE[((h // 7) % #ROOF_PALETTE) + 1]
	local facing = getFacing(zone)

	local floorY = zone.floor_elevation_m or 0.55
	local wallH = math.max(2.8, zone.height_m - 0.55)
	local eaveY = floorY + wallH
	local pitchH = 1.45

	local model = Instance.new("Model")
	model.Name = zone.id
	model.Parent = parent

	-- Inset house body from zone bounds to leave a narrow front yard strip
	local padX = 1.2
	local padZ = 1.2
	local bx1, bx2 = m.x_min + padX, m.x_max - padX
	local bz1, bz2 = m.z_min + padZ, m.z_max - padZ
	if facing == "E" then
		bx2 -= 1.0
	elseif facing == "W" then
		bx1 += 1.0
	elseif facing == "S" then
		bz2 -= 1.0
	else
		bz1 += 1.0
	end

	-- 1. Plinth base
	MapUtils.makeBoxM(
		model,
		"Plinth",
		bx1 - 0.25,
		bz1 - 0.25,
		bx2 + 0.25,
		bz2 + 0.25,
		GROUND_Y,
		math.max(0.20, floorY - GROUND_Y),
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- 2. Main wall shell
	MapUtils.makeBoxM(
		model,
		"Body",
		bx1,
		bz1,
		bx2,
		bz2,
		floorY,
		wallH,
		wallColor,
		SchoolPalette.Materials.Wall,
		true
	)

	-- 3-5. Terracotta gable roof (non-colliding for mobile performance)
	local ridgeAlongZ = (bz2 - bz1) >= (bx2 - bx1)
	local roof = MapUtils.makeGableRoof(
		model,
		"Roof",
		bx1,
		bz1,
		bx2,
		bz2,
		eaveY,
		pitchH,
		0.55,
		ridgeAlongZ,
		roofColor,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)
	for _, desc in ipairs(roof:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.CanCollide = false
		end
	end

	-- 6-8. Simple door + 2 window rectangles on front facade
	-- 9-10. Low front yard fence split with an entrance gap
	local cx = (bx1 + bx2) / 2
	local cz = (bz1 + bz2) / 2
	local doorW, doorH = 1.15, 2.05
	local winW, winH = 1.25, 1.15
	local winBaseY = floorY + 0.95
	local fenceH = 0.80
	local fenceT = 0.22
	local fenceColor = Color3.fromRGB(214, 210, 198)

	if facing == "E" or facing == "W" then
		local fx = if facing == "E" then bx2 + 0.04 else bx1 - 0.04
		local yardX = if facing == "E" then m.x_max - 0.35 else m.x_min + 0.35
		local offset = math.min(2.6, (bz2 - bz1) * 0.30)

		MapUtils.makePart(
			model,
			"Door",
			Vector3.new(0.10 * STUDS, doorH * STUDS, doorW * STUDS),
			CFrame.new(fx * STUDS, (floorY + doorH / 2) * STUDS, cz * STUDS),
			SchoolPalette.Exterior.WoodDoor,
			SchoolPalette.Materials.Wood,
			false
		)
		MapUtils.makePart(
			model,
			"WindowL",
			Vector3.new(0.08 * STUDS, winH * STUDS, winW * STUDS),
			CFrame.new(fx * STUDS, (winBaseY + winH / 2) * STUDS, (cz - offset) * STUDS),
			SchoolPalette.Exterior.WindowGlass,
			SchoolPalette.Materials.Glass,
			false,
			0.35
		)
		MapUtils.makePart(
			model,
			"WindowR",
			Vector3.new(0.08 * STUDS, winH * STUDS, winW * STUDS),
			CFrame.new(fx * STUDS, (winBaseY + winH / 2) * STUDS, (cz + offset) * STUDS),
			SchoolPalette.Exterior.WindowGlass,
			SchoolPalette.Materials.Glass,
			false,
			0.35
		)
		MapUtils.makeBoxM(
			model,
			"FrontFenceL",
			yardX - fenceT / 2,
			m.z_min + 0.6,
			yardX + fenceT / 2,
			cz - 1.3,
			GROUND_Y,
			fenceH,
			fenceColor,
			SchoolPalette.Materials.Plinth,
			true
		)
		MapUtils.makeBoxM(
			model,
			"FrontFenceR",
			yardX - fenceT / 2,
			cz + 1.3,
			yardX + fenceT / 2,
			m.z_max - 0.6,
			GROUND_Y,
			fenceH,
			fenceColor,
			SchoolPalette.Materials.Plinth,
			true
		)
	else
		local fz = if facing == "S" then bz2 + 0.04 else bz1 - 0.04
		local yardZ = if facing == "S" then m.z_max - 0.35 else m.z_min + 0.35
		local offset = math.min(2.8, (bx2 - bx1) * 0.30)

		MapUtils.makePart(
			model,
			"Door",
			Vector3.new(doorW * STUDS, doorH * STUDS, 0.10 * STUDS),
			CFrame.new(cx * STUDS, (floorY + doorH / 2) * STUDS, fz * STUDS),
			SchoolPalette.Exterior.WoodDoor,
			SchoolPalette.Materials.Wood,
			false
		)
		MapUtils.makePart(
			model,
			"WindowL",
			Vector3.new(winW * STUDS, winH * STUDS, 0.08 * STUDS),
			CFrame.new((cx - offset) * STUDS, (winBaseY + winH / 2) * STUDS, fz * STUDS),
			SchoolPalette.Exterior.WindowGlass,
			SchoolPalette.Materials.Glass,
			false,
			0.35
		)
		MapUtils.makePart(
			model,
			"WindowR",
			Vector3.new(winW * STUDS, winH * STUDS, 0.08 * STUDS),
			CFrame.new((cx + offset) * STUDS, (winBaseY + winH / 2) * STUDS, fz * STUDS),
			SchoolPalette.Exterior.WindowGlass,
			SchoolPalette.Materials.Glass,
			false,
			0.35
		)
		MapUtils.makeBoxM(
			model,
			"FrontFenceL",
			m.x_min + 0.6,
			yardZ - fenceT / 2,
			cx - 1.3,
			yardZ + fenceT / 2,
			GROUND_Y,
			fenceH,
			fenceColor,
			SchoolPalette.Materials.Plinth,
			true
		)
		MapUtils.makeBoxM(
			model,
			"FrontFenceR",
			cx + 1.3,
			yardZ - fenceT / 2,
			m.x_max - 0.6,
			yardZ + fenceT / 2,
			GROUND_Y,
			fenceH,
			fenceColor,
			SchoolPalette.Materials.Plinth,
			true
		)
	end
end

local function makeCoconutTree(
	parent: Instance,
	name: string,
	xM: number,
	baseYM: number,
	zM: number
): ()
	local trunkH = 6.2
	MapUtils.makePart(
		parent,
		name .. "_Trunk",
		Vector3.new(0.42 * STUDS, trunkH * STUDS, 0.42 * STUDS),
		CFrame.new(xM * STUDS, (baseYM + trunkH / 2) * STUDS, zM * STUDS)
			* CFrame.Angles(0, 0, math.rad(5)),
		SchoolPalette.Surroundings.CoconutTrunk,
		SchoolPalette.Materials.Wood,
		false
	)
	local topX = xM - math.sin(math.rad(5)) * (trunkH / 2)
	local topY = baseYM + trunkH - 0.1
	for i = 1, 3 do
		local yaw = (i - 1) * (math.pi * 2 / 3)
		local frond = MapUtils.makePart(
			parent,
			name .. "_Frond_" .. tostring(i),
			Vector3.new(0.95 * STUDS, 0.18 * STUDS, 3.8 * STUDS),
			CFrame.new(topX * STUDS, topY * STUDS, zM * STUDS)
				* CFrame.Angles(0, yaw, 0)
				* CFrame.new(0, 0, 1.45 * STUDS)
				* CFrame.Angles(math.rad(16), 0, 0),
			SchoolPalette.Surroundings.CoconutFrond,
			SchoolPalette.Materials.Grass,
			false
		)
		frond.CastShadow = false
	end
end

local function makeBananaTree(
	parent: Instance,
	name: string,
	xM: number,
	baseYM: number,
	zM: number
): ()
	local stemH = 2.6
	MapUtils.makePart(
		parent,
		name .. "_Stem",
		Vector3.new(0.32 * STUDS, stemH * STUDS, 0.32 * STUDS),
		CFrame.new(xM * STUDS, (baseYM + stemH / 2) * STUDS, zM * STUDS),
		Color3.fromRGB(124, 152, 76),
		SchoolPalette.Materials.Wood,
		false
	)
	local topY = baseYM + stemH
	for i = 1, 2 do
		local yaw = (i - 1) * math.pi + 0.5
		local leaf = MapUtils.makePart(
			parent,
			name .. "_Leaf_" .. tostring(i),
			Vector3.new(0.85 * STUDS, 0.12 * STUDS, 2.5 * STUDS),
			CFrame.new(xM * STUDS, topY * STUDS, zM * STUDS)
				* CFrame.Angles(0, yaw, 0)
				* CFrame.new(0, 0.1 * STUDS, 0.9 * STUDS)
				* CFrame.Angles(math.rad(20), 0, 0),
			SchoolPalette.Surroundings.BananaLeafGreen,
			SchoolPalette.Materials.Grass,
			false
		)
		leaf.CastShadow = false
	end
end

local function makeMangoTree(
	parent: Instance,
	name: string,
	xM: number,
	baseYM: number,
	zM: number
): ()
	local trunkH = 3.2
	MapUtils.makePart(
		parent,
		name .. "_Trunk",
		Vector3.new(0.55 * STUDS, trunkH * STUDS, 0.55 * STUDS),
		CFrame.new(xM * STUDS, (baseYM + trunkH / 2) * STUDS, zM * STUDS),
		SchoolPalette.Courtyard.TreeTrunk,
		SchoolPalette.Materials.Wood,
		false
	)
	local canopy = MapUtils.makePart(
		parent,
		name .. "_Canopy",
		Vector3.new(4.4 * STUDS, 3.6 * STUDS, 4.4 * STUDS),
		CFrame.new(xM * STUDS, (baseYM + trunkH + 1.2) * STUDS, zM * STUDS),
		SchoolPalette.Courtyard.TreeFoliage,
		SchoolPalette.Materials.Grass,
		false
	)
	canopy.Shape = Enum.PartType.Ball
	canopy.CastShadow = false
end

local function buildSawahTimurSelatan(parent: Folder, zone: MapUtils.ZoneDef): ()
	local m = zone.meters
	local sawahY = zone.floor_elevation_m or 0.10
	local slabBottom = sawahY - 0.15

	local model = Instance.new("Model")
	model.Name = zone.id
	model.Parent = parent

	-- Main green rice paddy slab
	MapUtils.makeBoxM(
		model,
		"SawahSlab",
		m.x_min,
		m.z_min,
		m.x_max,
		m.z_max,
		slabBottom,
		sawahY - slabBottom,
		SchoolPalette.Surroundings.SawahGreenYoung,
		SchoolPalette.Materials.Grass,
		true
	)

	-- Alternating deeper green paddy patches for visual texture
	local midX = (m.x_min + m.x_max) / 2
	local rowStep = (m.z_max - m.z_min) / 4
	for row = 0, 3 do
		local rz1 = m.z_min + row * rowStep + 0.45
		local rz2 = rz1 + rowStep - 0.90
		local isWest = (row % 2 == 0)
		local patch = MapUtils.makeBoxM(
			model,
			"Plot_" .. tostring(row + 1),
			if isWest then m.x_min + 0.45 else midX + 0.25,
			rz1,
			if isWest then midX - 0.25 else m.x_max - 0.45,
			rz2,
			sawahY,
			0.03,
			SchoolPalette.Surroundings.SawahGreenDeep,
			SchoolPalette.Materials.Grass,
			false
		)
		patch.CastShadow = false
	end

	-- Raised mud bunds (pematang sawah) subdividing the paddy
	local bundW = 0.48
	local bundH = 0.20
	for i = 0, 4 do
		local bz = m.z_min + i * rowStep
		MapUtils.makeBoxM(
			model,
			"BundEW_" .. tostring(i),
			m.x_min,
			bz - bundW / 2,
			m.x_max,
			bz + bundW / 2,
			sawahY,
			bundH,
			SchoolPalette.Surroundings.SawahEarthBrown,
			SchoolPalette.Materials.Earth,
			true
		)
	end
	for _, bx in ipairs({ m.x_min + bundW / 2, midX, m.x_max - bundW / 2 }) do
		MapUtils.makeBoxM(
			model,
			"BundNS_" .. tostring(math.floor(bx)),
			bx - bundW / 2,
			m.z_min,
			bx + bundW / 2,
			m.z_max,
			sawahY,
			bundH,
			SchoolPalette.Surroundings.SawahEarthBrown,
			SchoolPalette.Materials.Earth,
			true
		)
	end

	-- Simple horizon trees along the outer edges (East & South)
	makeCoconutTree(model, "Coconut_1", m.x_max - 1.2, sawahY, m.z_min + 6.0)
	makeCoconutTree(model, "Coconut_2", m.x_max - 1.4, sawahY, m.z_min + 22.0)
	makeCoconutTree(model, "Coconut_3", m.x_max - 1.2, sawahY, m.z_min + 38.0)
	makeMangoTree(model, "Mango_1", m.x_max - 2.4, sawahY, m.z_max - 2.4)
	makeMangoTree(model, "Mango_2", m.x_min + 6.0, sawahY, m.z_max - 1.8)
	makeBananaTree(model, "Banana_1", m.x_min + 15.0, sawahY, m.z_max - 1.6)
	makeBananaTree(model, "Banana_2", m.x_max - 1.6, sawahY, m.z_min + 14.0)
	makeBananaTree(model, "Banana_3", m.x_max - 1.5, sawahY, m.z_min + 30.0)
end

function ExpansionVillage.build(parent: Folder, expandedDenah: any): ()
	if not expandedDenah or not expandedDenah.zones then
		return
	end

	local housesFolder = MapUtils.ensureFolder(parent, "RumahWargaTimur")
	local sawahFolder = MapUtils.ensureFolder(parent, "SawahTimur")

	for _, zone in ipairs(expandedDenah.zones) do
		local z = zone :: MapUtils.ZoneDef
		if z.category == "rumah_warga" then
			buildVillageHouse(housesFolder, z)
		elseif z.id == "sawah_timur_selatan" then
			buildSawahTimurSelatan(sawahFolder, z)
		end
	end
end

return ExpansionVillage
