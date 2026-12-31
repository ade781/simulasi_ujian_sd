--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

type ZoneDef = MapUtils.ZoneDef

local ExpansionShops = {}

local STUDS = Config.STUDS_PER_METER
local GROUND_BASE_Y = 0.0

-- Entire fenced lot bounds (front + backyard) in meters, per MAP_V6_COORDS.md Section 2.B
local LOT_X1 = 64.0
local LOT_X2 = 82.8
local LOT_Z1 = 67.4
local LOT_Z2 = 95.5
local FRONT_Z1 = 75.8
local FRONT_Z2 = LOT_Z2
local BACK_Z1 = LOT_Z1
local BACK_Z2 = FRONT_Z1

-- Post-fix Gang Masjid diagonal east edge: (63.4, 95.5) south -> (66.50, 55.0) north
local GANG_Z_SOUTH = 95.5
local GANG_Z_NORTH = 55.0
local GANG_EAST_SOUTH = 63.4
local GANG_EAST_NORTH = 66.50
-- Centerline offset east of gang_masjid east edge (0.60 m => >= 0.54 m outer post clearance)
local GANG_FENCE_OFFSET = 0.60

local function gangEastX(z: number): number
	local t = (GANG_Z_SOUTH - z) / (GANG_Z_SOUTH - GANG_Z_NORTH)
	return GANG_EAST_SOUTH + (GANG_EAST_NORTH - GANG_EAST_SOUTH) * t
end

local function westFenceX(z: number): number
	return math.max(LOT_X1, gangEastX(z) + GANG_FENCE_OFFSET)
end

local FENCE_H = 2.0
local FENCE_THICK = 0.08
local SLAB_BOTTOM_Y = 0.40
local SLAB_TOP_Y = 0.55

-- Openings so players can peek or walk inside
local GATE_X1 = 71.2
local GATE_X2 = 75.6 -- 4.4 m wide on South edge (Jl. Samas Kretek)
local SIDE_GAP_Z1 = 76.2
local SIDE_GAP_Z2 = 78.4 -- 2.2 m wide on West edge (Gang Masjid)

-- Exact 6-bay planned widths summing to 18.8 m
local BAY_WIDTHS = { 3.6, 3.6, 2.9, 2.9, 2.9, 2.9 }

local function buildFenceSegment(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	alongX: boolean
)
	local zinc = SchoolPalette.Construction.ConstructionZinc
	local frame = SchoolPalette.Exterior.FenceBlackTrim
	local length = if alongX then math.abs(x2 - x1) else math.abs(z2 - z1)
	local maxPanel = 4.6
	local count = math.max(1, math.ceil(length / maxPanel))
	local step = length / count
	local halfT = FENCE_THICK / 2

	for i = 0, count - 1 do
		if alongX then
			local px1 = x1 + i * step
			local px2 = px1 + step
			MapUtils.makeBoxM(
				parent,
				name .. "_Panel_" .. tostring(i + 1),
				px1,
				z1 - halfT,
				px2,
				z1 + halfT,
				GROUND_BASE_Y,
				FENCE_H,
				zinc,
				Enum.Material.Metal,
				true
			)
		else
			local pz1 = z1 + i * step
			local pz2 = pz1 + step
			MapUtils.makeBoxM(
				parent,
				name .. "_Panel_" .. tostring(i + 1),
				x1 - halfT,
				pz1,
				x1 + halfT,
				pz2,
				GROUND_BASE_Y,
				FENCE_H,
				zinc,
				Enum.Material.Metal,
				true
			)
		end
	end

	-- Support posts at segment ends and panel joints
	local postR = 0.06
	for i = 0, count do
		local t = i * step
		if alongX then
			local px = x1 + t
			MapUtils.makeBoxM(
				parent,
				name .. "_Post_" .. tostring(i + 1),
				px - postR,
				z1 - postR,
				px + postR,
				z1 + postR,
				GROUND_BASE_Y,
				FENCE_H + 0.08,
				frame,
				Enum.Material.Metal,
				true
			)
		else
			local pz = z1 + t
			MapUtils.makeBoxM(
				parent,
				name .. "_Post_" .. tostring(i + 1),
				x1 - postR,
				pz - postR,
				x1 + postR,
				pz + postR,
				GROUND_BASE_Y,
				FENCE_H + 0.08,
				frame,
				Enum.Material.Metal,
				true
			)
		end
	end

	-- Single top cap rail along segment
	if alongX then
		MapUtils.makeBoxM(
			parent,
			name .. "_TopRail",
			x1,
			z1 - 0.06,
			x2,
			z1 + 0.06,
			GROUND_BASE_Y + FENCE_H - 0.04,
			0.06,
			frame,
			Enum.Material.Metal,
			false,
			nil,
			false
		)
	else
		MapUtils.makeBoxM(
			parent,
			name .. "_TopRail",
			x1 - 0.06,
			z1,
			x1 + 0.06,
			z2,
			GROUND_BASE_Y + FENCE_H - 0.04,
			0.06,
			frame,
			Enum.Material.Metal,
			false,
			nil,
			false
		)
	end
end

local function buildDiagonalFenceSegment(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number
)
	local zinc = SchoolPalette.Construction.ConstructionZinc
	local frame = SchoolPalette.Exterior.FenceBlackTrim
	local p1 = Vector3.new(x1, 0, z1)
	local p2 = Vector3.new(x2, 0, z2)
	local totalLen = (p2 - p1).Magnitude
	local maxPanel = 4.6
	local count = math.max(1, math.ceil(totalLen / maxPanel))
	local stepLen = totalLen / count
	local panelY = GROUND_BASE_Y + FENCE_H / 2
	local postR = 0.06

	for i = 0, count - 1 do
		local a = p1:Lerp(p2, i / count)
		local b = p1:Lerp(p2, (i + 1) / count)
		local mid = (a + b) / 2
		local cf = CFrame.lookAt(
			Vector3.new(mid.X * STUDS, panelY * STUDS, mid.Z * STUDS),
			Vector3.new(b.X * STUDS, panelY * STUDS, b.Z * STUDS)
		)
		MapUtils.makePart(
			parent,
			name .. "_Panel_" .. tostring(i + 1),
			Vector3.new(FENCE_THICK * STUDS, FENCE_H * STUDS, stepLen * STUDS),
			cf,
			zinc,
			Enum.Material.Metal,
			true
		)
	end

	for i = 0, count do
		local p = p1:Lerp(p2, i / count)
		MapUtils.makeBoxM(
			parent,
			name .. "_Post_" .. tostring(i + 1),
			p.X - postR,
			p.Z - postR,
			p.X + postR,
			p.Z + postR,
			GROUND_BASE_Y,
			FENCE_H + 0.08,
			frame,
			Enum.Material.Metal,
			true
		)
	end

	local mid = (p1 + p2) / 2
	local railY = GROUND_BASE_Y + FENCE_H - 0.01
	local railCf = CFrame.lookAt(
		Vector3.new(mid.X * STUDS, railY * STUDS, mid.Z * STUDS),
		Vector3.new(p2.X * STUDS, railY * STUDS, p2.Z * STUDS)
	)
	MapUtils.makePart(
		parent,
		name .. "_TopRail",
		Vector3.new(0.12 * STUDS, 0.06 * STUDS, totalLen * STUDS),
		railCf,
		frame,
		Enum.Material.Metal,
		false,
		nil,
		false
	)
end

local function buildProjectFence(parent: Instance)
	local fence = Instance.new("Model")
	fence.Name = "ProjectZincFence"
	fence.Parent = parent

	local nwX = westFenceX(LOT_Z1)
	local gapZ1X = westFenceX(SIDE_GAP_Z1)
	local gapZ2X = westFenceX(SIDE_GAP_Z2)
	local swX = westFenceX(LOT_Z2)

	-- North edge (enclosing backyard Z = 67.4, flush with angled NW corner)
	buildFenceSegment(fence, "North", nwX, LOT_Z1, LOT_X2, LOT_Z1, true)
	-- East edge (full length Z = 67.4..95.5)
	buildFenceSegment(fence, "East", LOT_X2, LOT_Z1, LOT_X2, LOT_Z2, false)
	-- West edge angled parallel to Gang Masjid with 2.2 m side access gap
	buildDiagonalFenceSegment(fence, "WestNorth", nwX, LOT_Z1, gapZ1X, SIDE_GAP_Z1)
	buildDiagonalFenceSegment(fence, "WestSouth", gapZ2X, SIDE_GAP_Z2, swX, LOT_Z2)
	-- South edge (Jl. Samas Kretek) with 4.4 m project gate opening
	buildFenceSegment(fence, "SouthWest", swX, LOT_Z2, GATE_X1, LOT_Z2, true)
	buildFenceSegment(fence, "SouthEast", GATE_X2, LOT_Z2, LOT_X2, LOT_Z2, true)

	-- Partially open hinged project gate leaves on South edge
	local zinc = SchoolPalette.Construction.ConstructionZinc
	local frame = SchoolPalette.Exterior.FenceBlackTrim
	local leafW = (GATE_X2 - GATE_X1) / 2
	local leftCf = CFrame.new(
		GATE_X1 * STUDS,
		(GROUND_BASE_Y + FENCE_H / 2) * STUDS,
		LOT_Z2 * STUDS
	) * CFrame.Angles(0, math.rad(118), 0) * CFrame.new((leafW / 2) * STUDS, 0, 0)
	MapUtils.makePart(
		fence,
		"GateLeafWest",
		Vector3.new(leafW * STUDS, (FENCE_H - 0.1) * STUDS, FENCE_THICK * STUDS),
		leftCf,
		zinc,
		Enum.Material.Metal,
		true
	)
	MapUtils.makePart(
		fence,
		"GateLeafWestBar",
		Vector3.new(leafW * STUDS, 0.1 * STUDS, (FENCE_THICK + 0.04) * STUDS),
		leftCf * CFrame.new(0, (FENCE_H * 0.25) * STUDS, 0),
		frame,
		Enum.Material.Metal,
		false,
		nil,
		false
	)

	local rightCf = CFrame.new(
		GATE_X2 * STUDS,
		(GROUND_BASE_Y + FENCE_H / 2) * STUDS,
		LOT_Z2 * STUDS
	) * CFrame.Angles(0, math.rad(-102), 0) * CFrame.new((-leafW / 2) * STUDS, 0, 0)
	MapUtils.makePart(
		fence,
		"GateLeafEast",
		Vector3.new(leafW * STUDS, (FENCE_H - 0.1) * STUDS, FENCE_THICK * STUDS),
		rightCf,
		zinc,
		Enum.Material.Metal,
		true
	)
	MapUtils.makePart(
		fence,
		"GateLeafEastBar",
		Vector3.new(leafW * STUDS, 0.1 * STUDS, (FENCE_THICK + 0.04) * STUDS),
		rightCf * CFrame.new(0, (FENCE_H * 0.25) * STUDS, 0),
		frame,
		Enum.Material.Metal,
		false,
		nil,
		false
	)
end

local function buildFrontFoundation(parent: Instance): { number }
	local foundation = Instance.new("Model")
	foundation.Name = "FrontFoundation6Bay"
	foundation.Parent = parent

	local concreteColor = Color3.fromRGB(168, 170, 166)
	local subBaseColor = SchoolPalette.Exterior.DarkCharcoalPlinth
	local rebarColor = Color3.fromRGB(92, 62, 48)
	local woodColor = SchoolPalette.Exterior.WoodFrame

	-- Keep west slab edge inside the angled zinc fence at its northernmost point
	local foundationX1 = westFenceX(FRONT_Z1) + 0.12

	-- Compacted sub-base (Y = 0.00..0.40) + poured concrete foundation slab (Y = 0.40..0.55)
	MapUtils.makeBoxM(
		foundation,
		"SubBase",
		foundationX1,
		FRONT_Z1,
		LOT_X2 - 0.2,
		FRONT_Z2 - 0.2,
		GROUND_BASE_Y,
		SLAB_BOTTOM_Y - GROUND_BASE_Y,
		subBaseColor,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		foundation,
		"ConcreteSlab",
		foundationX1,
		FRONT_Z1,
		LOT_X2 - 0.2,
		FRONT_Z2 - 0.2,
		SLAB_BOTTOM_Y,
		SLAB_TOP_Y - SLAB_BOTTOM_Y,
		concreteColor,
		Enum.Material.Concrete,
		true
	)

	-- Exact 6-bay column X lines: K1=3.6, K2=3.6, K3=2.9, K4=2.9, K5=2.9, K6=2.9 (total 18.8 m)
	local colX: { number } = { LOT_X1 }
	local cursor = LOT_X1
	for _, w in ipairs(BAY_WIDTHS) do
		cursor += w
		table.insert(colX, cursor)
	end
	local rowZ = { 78.6, 84.8, 91.0 }
	-- Keep outer column faces neatly inside the angled west and east zinc fences
	local renderColX: { number } = table.clone(colX)
	renderColX[1] = westFenceX(rowZ[1]) + 0.50
	renderColX[#renderColX] = LOT_X2 - 0.45

	local sloofH = 0.26
	local sloofW = 0.28

	-- East-West continuous sloof beams
	for r, rz in ipairs(rowZ) do
		MapUtils.makeBoxM(
			foundation,
			"SloofEW_" .. tostring(r),
			renderColX[1] - sloofW / 2,
			rz - sloofW / 2,
			renderColX[#renderColX] + sloofW / 2,
			rz + sloofW / 2,
			SLAB_TOP_Y,
			sloofH,
			concreteColor,
			Enum.Material.Concrete,
			true
		)
	end

	-- North-South sloof tie beams per column line
	for c, cx in ipairs(renderColX) do
		MapUtils.makeBoxM(
			foundation,
			"SloofNS_" .. tostring(c),
			cx - sloofW / 2,
			rowZ[1] - sloofW / 2,
			cx + sloofW / 2,
			rowZ[#rowZ] + sloofW / 2,
			SLAB_TOP_Y,
			sloofH,
			concreteColor,
			Enum.Material.Concrete,
			true
		)
	end

	-- Staggered half-built concrete columns with protruding steel rebar rods
	local colHeights = {
		{ 1.7, 2.2, 2.6, 2.4, 1.9, 2.3, 1.8 },
		{ 2.1, 2.7, 2.4, 2.8, 2.2, 1.8, 2.0 },
		{ 1.8, 2.4, 2.9, 2.5, 2.1, 2.3, 1.6 },
	}
	local colHalf = 0.16
	local rebarOffsets = {
		{ -0.09, -0.09 },
		{ 0.09, -0.09 },
		{ 0.0, 0.09 },
	}

	for r, rz in ipairs(rowZ) do
		for c, cx in ipairs(renderColX) do
			local h = colHeights[r][c]
			MapUtils.makeBoxM(
				foundation,
				string.format("Col_R%d_C%d", r, c),
				cx - colHalf,
				rz - colHalf,
				cx + colHalf,
				rz + colHalf,
				SLAB_TOP_Y + sloofH,
				h,
				Color3.fromRGB(154, 156, 152),
				Enum.Material.Concrete,
				true
			)

			local topY = SLAB_TOP_Y + sloofH + h
			local rods = if r == 1 then 2 else 3
			for k = 1, rods do
				local ox = rebarOffsets[k][1]
				local oz = rebarOffsets[k][2]
				local rodH = 0.55 + ((c + r + k) % 3) * 0.16
				MapUtils.makeBoxM(
					foundation,
					string.format("Rebar_R%d_C%d_%d", r, c, k),
					cx + ox - 0.015,
					rz + oz - 0.015,
					cx + ox + 0.015,
					rz + oz + 0.015,
					topY,
					rodH,
					rebarColor,
					Enum.Material.Metal,
					false,
					nil,
					false
				)
			end
		end
	end

	-- Wooden formwork (bekisting) sleeves on two active columns
	for _, spec in ipairs({ { 3, 3 }, { 2, 4 } }) do
		local r, c = spec[1], spec[2]
		local cx, rz = renderColX[c], rowZ[r]
		local h = colHeights[r][c]
		local fwY = SLAB_TOP_Y + sloofH + h - 0.75
		local pad = colHalf + 0.03
		MapUtils.makeBoxM(
			foundation,
			string.format("FormworkN_%d_%d", r, c),
			cx - pad,
			rz - pad - 0.04,
			cx + pad,
			rz - pad,
			fwY,
			0.75,
			woodColor,
			Enum.Material.WoodPlanks,
			false,
			nil,
			false
		)
		MapUtils.makeBoxM(
			foundation,
			string.format("FormworkS_%d_%d", r, c),
			cx - pad,
			rz + pad,
			cx + pad,
			rz + pad + 0.04,
			fwY,
			0.75,
			woodColor,
			Enum.Material.WoodPlanks,
			false,
			nil,
			false
		)
		MapUtils.makeBoxM(
			foundation,
			string.format("FormworkW_%d_%d", r, c),
			cx - pad - 0.04,
			rz - pad,
			cx - pad,
			rz + pad,
			fwY,
			0.75,
			woodColor,
			Enum.Material.WoodPlanks,
			false,
			nil,
			false
		)
		MapUtils.makeBoxM(
			foundation,
			string.format("FormworkE_%d_%d", r, c),
			cx + pad,
			rz - pad,
			cx + pad + 0.04,
			rz + pad,
			fwY,
			0.75,
			woodColor,
			Enum.Material.WoodPlanks,
			false,
			nil,
			false
		)
	end

	return colX
end

local function buildBatterBoardOutline(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	baseY: number
)
	local wood = SchoolPalette.Construction.BambooScaffold
	local stringColor = SchoolPalette.Construction.HazardYellow
	local stakeH = 0.65
	local stringY = baseY + 0.48
	local corners = {
		{ x1, z1 },
		{ x2, z1 },
		{ x2, z2 },
		{ x1, z2 },
	}

	for i, c in ipairs(corners) do
		local cx, cz = c[1], c[2]
		MapUtils.makeBoxM(
			parent,
			name .. "_Stake_" .. tostring(i),
			cx - 0.04,
			cz - 0.04,
			cx + 0.04,
			cz + 0.04,
			baseY,
			stakeH,
			wood,
			Enum.Material.Wood,
			true,
			nil,
			false
		)
		-- Cross-board (patok galian)
		MapUtils.makeBoxM(
			parent,
			name .. "_BoardX_" .. tostring(i),
			cx - 0.35,
			cz - 0.025,
			cx + 0.35,
			cz + 0.025,
			baseY + 0.42,
			0.10,
			wood,
			Enum.Material.WoodPlanks,
			false,
			nil,
			false
		)
	end

	-- Taut string lines marking the planned footprint
	MapUtils.makeBoxM(
		parent,
		name .. "_StringN",
		x1,
		z1 - 0.015,
		x2,
		z1 + 0.015,
		stringY,
		0.03,
		stringColor,
		Enum.Material.SmoothPlastic,
		false,
		nil,
		false
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_StringS",
		x1,
		z2 - 0.015,
		x2,
		z2 + 0.015,
		stringY,
		0.03,
		stringColor,
		Enum.Material.SmoothPlastic,
		false,
		nil,
		false
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_StringW",
		x1 - 0.015,
		z1,
		x1 + 0.015,
		z2,
		stringY,
		0.03,
		stringColor,
		Enum.Material.SmoothPlastic,
		false,
		nil,
		false
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_StringE",
		x2 - 0.015,
		z1,
		x2 + 0.015,
		z2,
		stringY,
		0.03,
		stringColor,
		Enum.Material.SmoothPlastic,
		false,
		nil,
		false
	)
end

local function buildBackyardPrep(parent: Instance)
	local back = Instance.new("Model")
	back.Name = "BackyardPrepArea"
	back.Parent = parent

	local earthColor = SchoolPalette.Surroundings.SawahEarthBrown
	local dirtY = 0.08

	-- Cleared earth surface inside backyard fence (clipped to angled NW edge)
	MapUtils.makeBoxM(
		back,
		"BackyardDirt",
		westFenceX(BACK_Z1) + 0.1,
		BACK_Z1 + 0.1,
		LOT_X2 - 0.1,
		BACK_Z2,
		GROUND_BASE_Y,
		dirtY,
		earthColor,
		Enum.Material.Ground,
		true
	)

	-- Planned gazebo batter boards (patok galian) & string lines (cleared inside west fence)
	buildBatterBoardOutline(back, "PlannedGazebo", 67.0, 69.2, 71.0, 73.6, dirtY)
	-- Planned chicken coop batter boards & string lines
	buildBatterBoardOutline(back, "PlannedChickenCoop", 75.2, 69.0, 80.6, 73.2, dirtY)

	-- Blue tarp covering stacked materials between the two planned footprints
	MapUtils.makeBoxM(
		back,
		"MaterialStackBase",
		71.8,
		70.0,
		74.2,
		72.4,
		dirtY,
		0.65,
		SchoolPalette.Construction.BrickStackRed,
		Enum.Material.Brick,
		true
	)
	MapUtils.makeBoxM(
		back,
		"BlueTarpTop",
		71.65,
		69.85,
		74.35,
		72.55,
		dirtY + 0.63,
		0.08,
		SchoolPalette.Surroundings.BlueTarp,
		Enum.Material.Fabric,
		false,
		nil,
		false
	)
	MapUtils.makeBoxM(
		back,
		"BlueTarpSkirt",
		71.65,
		72.45,
		74.35,
		72.58,
		dirtY + 0.18,
		0.48,
		SchoolPalette.Surroundings.BlueTarp,
		Enum.Material.Fabric,
		false,
		nil,
		false
	)

	-- Excavated soil mound near north-west backyard corner (shifted inside angled west fence)
	MapUtils.makeBoxM(
		back,
		"SoilMoundBase",
		66.1,
		73.4,
		70.3,
		75.4,
		dirtY,
		0.42,
		Color3.fromRGB(108, 84, 58),
		Enum.Material.Ground,
		true
	)
	MapUtils.makeBoxM(
		back,
		"SoilMoundMid",
		66.7,
		73.7,
		69.7,
		75.1,
		dirtY + 0.42,
		0.36,
		Color3.fromRGB(122, 96, 68),
		Enum.Material.Ground,
		true
	)
	MapUtils.makeBoxM(
		back,
		"SoilMoundTop",
		67.3,
		74.0,
		69.0,
		74.8,
		dirtY + 0.78,
		0.24,
		earthColor,
		Enum.Material.Ground,
		true
	)
end

local function buildPlaceholderSlab(parent: Folder, zone: ZoneDef)
	local model = Instance.new("Model")
	model.Name = "TokoMbakSati"
	model:SetAttribute("ZoneId", zone.id)
	model:SetAttribute("UnderConstruction", false)
	model.Parent = parent

	MapUtils.makeBoxM(
		model,
		"PlaceholderSlab",
		LOT_X1,
		FRONT_Z1,
		LOT_X2,
		FRONT_Z2,
		GROUND_BASE_Y,
		SLAB_TOP_Y - GROUND_BASE_Y,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		Enum.Material.Concrete,
		true
	)
	MapUtils.makeSign(
		model,
		"PlaceholderSign",
		Vector3.new(6.0 * STUDS, 1.3 * STUDS, 0.14 * STUDS),
		CFrame.new(((LOT_X1 + LOT_X2) / 2) * STUDS, 1.8 * STUDS, (LOT_Z2 - 0.5) * STUDS),
		Color3.fromRGB(24, 108, 72),
		Color3.fromRGB(252, 248, 224),
		"TOKO MBAK SATI (Siap dibangun versi final)",
		Enum.NormalId.Back,
		Enum.Font.GothamBold
	)
end

local function buildTokoMbakSati(parent: Folder, zone: ZoneDef)
	if not Config.TOKO_SATI_UNDER_CONSTRUCTION then
		buildPlaceholderSlab(parent, zone)
		return
	end

	local model = Instance.new("Model")
	model.Name = "TokoMbakSati"
	model:SetAttribute("IsEstimated", true)
	model:SetAttribute("UnderConstruction", true)
	model:SetAttribute("LandmarkInfo", "Toko Mbak Sati — Sedang Dalam Pembangunan")
	model:SetAttribute("ZoneId", zone.id)
	model.Parent = parent

	buildProjectFence(model)
	local colX = buildFrontFoundation(model)
	buildBackyardPrep(model)

	-- Safely invoke companion construction props builder if present
	local propsMod = script.Parent:FindFirstChild("ExpansionConstructionProps")
	if propsMod and propsMod:IsA("ModuleScript") then
		local okReq, propsModule = pcall(require, propsMod)
		if okReq and type(propsModule) == "table" and type(propsModule.build) == "function" then
			local ctx = {
				lot = {
					xMin = LOT_X1,
					xMax = LOT_X2,
					zMin = LOT_Z1,
					zMax = LOT_Z2,
					frontZMin = FRONT_Z1,
					frontZMax = FRONT_Z2,
					backZMin = BACK_Z1,
					backZMax = BACK_Z2,
					floorY = SLAB_TOP_Y,
					groundY = GROUND_BASE_Y,
					gateX1 = GATE_X1,
					gateX2 = GATE_X2,
					sideGapZ1 = SIDE_GAP_Z1,
					sideGapZ2 = SIDE_GAP_Z2,
					gangZSouth = GANG_Z_SOUTH,
					gangZNorth = GANG_Z_NORTH,
					gangEastSouth = GANG_EAST_SOUTH,
					gangEastNorth = GANG_EAST_NORTH,
					westFenceOffset = GANG_FENCE_OFFSET,
				},
				zone = zone,
				bayWidths = BAY_WIDTHS,
				colX = colX,
			}
			local okBuild, err = pcall(propsModule.build, model, ctx)
			if not okBuild then
				warn("ExpansionConstructionProps.build failed: " .. tostring(err))
			end
		end
	end
end

function ExpansionShops.build(parent: Folder, expandedDenah: any)
	local folder = MapUtils.ensureFolder(parent, "ExpansionShops")

	local tokoZone = MapUtils.getZoneById(expandedDenah, "toko_mbak_sati")
	if tokoZone then
		buildTokoMbakSati(folder, tokoZone)
	end
end

return ExpansionShops
