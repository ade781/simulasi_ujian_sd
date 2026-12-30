--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local ExpansionRoadsV6 = {}

local STUDS_PER_METER = Config.STUDS_PER_METER
local ROAD_Y: number = Config.ROAD_ELEVATION_M or 0.40
local SHOULDER_Y = ROAD_Y - 0.04
local ACCESS_ROAD_Y = 0.38
local FOOTPATH_Y = 0.30
local SLAB_THICKNESS_M = 0.25
local SHOULDER_W_M = 0.45

-- Exact match to ExpansionBuilder Jl. Samas Kretek palette
local DIRT_SHOULDER_COLOR = Color3.fromRGB(136, 126, 108)
local ROAD_MARKING_COLOR = Color3.fromRGB(238, 224, 152)
local ALLEY_PAVING_COLOR = Color3.fromRGB(144, 140, 132)

local function makeBoxM(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	topY: number,
	thicknessM: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	castShadow: boolean
): Part
	local sizeM = Vector3.new(math.abs(x2 - x1), thicknessM, math.abs(z2 - z1))
	local centerM = Vector3.new((x1 + x2) / 2, topY - thicknessM / 2, (z1 + z2) / 2)
	return MapUtils.makePart(
		parent,
		name,
		sizeM * STUDS_PER_METER,
		CFrame.new(centerM * STUDS_PER_METER),
		color,
		material,
		canCollide,
		0,
		castShadow
	)
end

-- Total parts: 13 (budget <= 14)
function ExpansionRoadsV6.build(parent: Folder, _denah: any?)
	-- 1. East extension of Jl. Samas Kretek (x=132.0..170.0, z=95.5..102.5, topY=0.40)
	makeBoxM(
		parent,
		"JlSamasTimurExt_Asphalt",
		132.0,
		95.5,
		170.0,
		102.5,
		ROAD_Y,
		SLAB_THICKNESS_M,
		SchoolPalette.Surroundings.RoadAsphalt,
		SchoolPalette.Materials.Asphalt,
		true,
		true
	)

	-- Center dashed line matching ExpansionBuilder phase (last west dash: 126.0..129.2)
	local zCenter = 99.0
	local dashHalfW = 0.07
	local dashLen = 3.2
	local dashStep = 8.0
	local dashIdx = 0
	local x = 134.0
	while x + dashLen <= 169.5 do
		dashIdx += 1
		makeBoxM(
			parent,
			"JlSamasTimurExt_Dash_" .. tostring(dashIdx),
			x,
			zCenter - dashHalfW,
			x + dashLen,
			zCenter + dashHalfW,
			ROAD_Y + 0.025,
			0.02,
			ROAD_MARKING_COLOR,
			Enum.Material.SmoothPlastic,
			false,
			false
		)
		x += dashStep
	end

	-- Dirt verges split cleanly around the north sawah spur (148.4..151.6) and south access road (132.5..139.5)
	makeBoxM(
		parent,
		"JlSamasTimurExt_VergeNorthWest",
		132.0,
		95.5 - SHOULDER_W_M,
		148.4,
		95.5,
		SHOULDER_Y,
		SLAB_THICKNESS_M,
		DIRT_SHOULDER_COLOR,
		SchoolPalette.Materials.Earth,
		false,
		false
	)
	makeBoxM(
		parent,
		"JlSamasTimurExt_VergeNorthEast",
		151.6,
		95.5 - SHOULDER_W_M,
		170.0,
		95.5,
		SHOULDER_Y,
		SLAB_THICKNESS_M,
		DIRT_SHOULDER_COLOR,
		SchoolPalette.Materials.Earth,
		false,
		false
	)
	makeBoxM(
		parent,
		"JlSamasTimurExt_VergeSouth",
		139.5,
		102.5,
		170.0,
		102.5 + SHOULDER_W_M,
		SHOULDER_Y,
		SLAB_THICKNESS_M,
		DIRT_SHOULDER_COLOR,
		SchoolPalette.Materials.Earth,
		false,
		false
	)

	-- 2. South access road to Balai Dusun Cimpon (x=44.5..51.5, z=102.5..116.0, topY=0.38)
	makeBoxM(
		parent,
		"BalaiDusunAccessRoad",
		44.5,
		102.5,
		51.5,
		116.0,
		ACCESS_ROAD_Y,
		SLAB_THICKNESS_M,
		SchoolPalette.Surroundings.RoadAsphalt,
		SchoolPalette.Materials.Asphalt,
		true,
		true
	)

	-- 3. South access road to Taman Bermain & Voli (x=132.5..139.5, z=102.5..114.0, topY=0.38)
	makeBoxM(
		parent,
		"TamanBermainAccessRoad",
		132.5,
		102.5,
		139.5,
		114.0,
		ACCESS_ROAD_Y,
		SLAB_THICKNESS_M,
		SchoolPalette.Surroundings.RoadAsphalt,
		SchoolPalette.Materials.Asphalt,
		true,
		true
	)

	-- 4. East footpath to Hamparan Sawah Besar: putra_east_mid (124.0, 77.5) -> (132.0, 77.5)
	makeBoxM(
		parent,
		"SawahFootpathWest",
		124.0,
		76.3,
		132.0,
		78.7,
		FOOTPATH_Y,
		SLAB_THICKNESS_M,
		ALLEY_PAVING_COLOR,
		Enum.Material.Concrete,
		true,
		true
	)

	-- 5. North spur from jl_samas_timur_ext (150.0, 95.5) -> (150.0, 92.0)
	makeBoxM(
		parent,
		"SawahFootpathSouth",
		148.4,
		92.0,
		151.6,
		95.5,
		FOOTPATH_Y,
		SLAB_THICKNESS_M,
		ALLEY_PAVING_COLOR,
		Enum.Material.Concrete,
		true,
		true
	)
end

return ExpansionRoadsV6
