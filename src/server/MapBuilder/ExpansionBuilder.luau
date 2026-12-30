--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local ExpansionBuilder = {}

local ROAD_Y: number = Config.ROAD_ELEVATION_M or 0.40
local SHOULDER_Y: number = ROAD_Y - 0.04
local GANG_MASJID_Y = 0.15
local SLAB_THICKNESS_M = 0.25

-- Map v6 road geometry (meters, origin = center of SDN Cimpon main gate)
local J1_BOUNDS = table.freeze({
	xMin = 0.57,
	xMax = 5.14,
	zMin = 36.0,
	zMax = 95.5,
})

local J2_BOUNDS = table.freeze({
	xMin = -52.0,
	xMax = 132.0,
	zMin = 95.5,
	zMax = 102.5,
})

-- Exact Gang Masjid polygon: (60.5,95.5)-(63.4,95.5)-(66.5,55.0)-(63.6,55.0)
local G1_SOUTH_M = Vector2.new(61.95, 95.5)
local G1_NORTH_M = Vector2.new(65.05, 55.0)
local G1_WIDTH_M = 2.9

local COLORS = table.freeze({
	DirtShoulder = Color3.fromRGB(136, 126, 108),
	RoadMarking = Color3.fromRGB(238, 224, 152),
	AlleyPaving = Color3.fromRGB(144, 140, 132),
	DitchConcrete = Color3.fromRGB(122, 124, 120),
	UtilityPole = Color3.fromRGB(116, 118, 116),
	PoleBandWhite = Color3.fromRGB(236, 238, 234),
	CrossarmMetal = Color3.fromRGB(92, 96, 100),
	Insulator = Color3.fromRGB(224, 226, 228),
	PowerCable = Color3.fromRGB(36, 38, 40),
})

local SUBMODULES = table.freeze({
	{ moduleName = "ExpansionShops", folderName = "Shops", optional = false },
	{ moduleName = "ExpansionLandmarks", folderName = "Landmarks", optional = false },
	{ moduleName = "ExpansionVillage", folderName = "Village", optional = false },
	{ moduleName = "ExpansionMosque", folderName = "Mosque", optional = true },
	{ moduleName = "ExpansionSamasSouth", folderName = "SamasSouth", optional = true },
	{ moduleName = "ExpansionVegetation", folderName = "Vegetation", optional = true },
})

local function buildUtilityPoles(parent: Folder, xMin: number, xMax: number, zMin: number)
	local polesFolder = MapUtils.ensureFolder(parent, "UtilityPoles")
	local poleZ = zMin - 0.55
	local poleHeightM = 7.2
	local spacingM = 26.0
	local startX = xMin + 6.0
	local endX = xMax - 6.0

	local prevTopPos: Vector3? = nil
	local index = 0
	local x = startX
	while x <= endX do
		index += 1
		local poleName = "Pole_" .. tostring(index)
		local pole = MapUtils.makeBoxM(
			polesFolder,
			poleName,
			x - 0.11,
			poleZ - 0.11,
			x + 0.11,
			poleZ + 0.11,
			SHOULDER_Y - 0.15,
			poleHeightM + 0.15,
			COLORS.UtilityPole,
			Enum.Material.Concrete,
			true
		)
		pole.CastShadow = true

		local band = MapUtils.makeBoxM(
			polesFolder,
			poleName .. "_Band",
			x - 0.12,
			poleZ - 0.12,
			x + 0.12,
			poleZ + 0.12,
			SHOULDER_Y + 1.0,
			0.35,
			COLORS.PoleBandWhite,
			Enum.Material.Plastic,
			false
		)
		band.CastShadow = false

		local armY = SHOULDER_Y + poleHeightM - 0.45
		local arm = MapUtils.makeBoxM(
			polesFolder,
			poleName .. "_Crossarm",
			x - 0.05,
			poleZ - 0.65,
			x + 0.05,
			poleZ + 0.65,
			armY,
			0.09,
			COLORS.CrossarmMetal,
			Enum.Material.Metal,
			false
		)
		arm.CastShadow = false

		for offsetIdx, zOffset in ipairs({ -0.5, 0.5 }) do
			local ins = MapUtils.makeBoxM(
				polesFolder,
				poleName .. "_Ins_" .. tostring(offsetIdx),
				x - 0.06,
				poleZ + zOffset - 0.06,
				x + 0.06,
				poleZ + zOffset + 0.06,
				armY + 0.09,
				0.12,
				COLORS.Insulator,
				Enum.Material.Plastic,
				false
			)
			ins.CastShadow = false
		end

		local topPos = Vector3.new(MapUtils.m(x), MapUtils.m(armY + 0.21), MapUtils.m(poleZ))
		if prevTopPos then
			local delta = topPos - prevTopPos
			local dist = delta.Magnitude
			local mid = (prevTopPos + topPos) / 2
			for wireIdx, zShift in ipairs({ -0.5, 0.5 }) do
				local shift = Vector3.new(0, 0, MapUtils.m(zShift))
				local cable = MapUtils.makePart(
					polesFolder,
					"Cable_" .. tostring(index - 1) .. "_" .. tostring(wireIdx),
					Vector3.new(0.08, 0.08, dist),
					CFrame.lookAt(mid + shift, topPos + shift),
					COLORS.PowerCable,
					Enum.Material.Metal,
					false
				)
				cable.CastShadow = false
			end
		end
		prevTopPos = topPos
		x += spacingM
	end
end

-- J1: Jalan Depan SDN Cimpon south extension (Z = 36.0..95.5 m)
local function buildJalanDepanSelatan(parent: Folder)
	local folder = MapUtils.ensureFolder(parent, "jalan_depan_selatan")
	local xMin, xMax = J1_BOUNDS.xMin, J1_BOUNDS.xMax
	local zMin, zMax = J1_BOUNDS.zMin, J1_BOUNDS.zMax

	MapUtils.makeBoxM(
		folder,
		"Asphalt",
		xMin,
		zMin,
		xMax,
		zMax,
		ROAD_Y - SLAB_THICKNESS_M,
		SLAB_THICKNESS_M,
		SchoolPalette.Surroundings.RoadAsphalt,
		SchoolPalette.Materials.Asphalt,
		true
	)

	-- Subtle dirt shoulders (non-colliding, shadowless)
	local shoulderW = 0.45
	local westShoulder = MapUtils.makeBoxM(
		folder,
		"ShoulderWest",
		xMin - shoulderW,
		zMin,
		xMin,
		zMax,
		SHOULDER_Y - SLAB_THICKNESS_M,
		SLAB_THICKNESS_M,
		COLORS.DirtShoulder,
		SchoolPalette.Materials.Earth,
		false
	)
	westShoulder.CastShadow = false

	local eastShoulder = MapUtils.makeBoxM(
		folder,
		"ShoulderEast",
		xMax,
		zMin,
		xMax + shoulderW,
		zMax,
		SHOULDER_Y - SLAB_THICKNESS_M,
		SLAB_THICKNESS_M,
		COLORS.DirtShoulder,
		SchoolPalette.Materials.Earth,
		false
	)
	eastShoulder.CastShadow = false

	-- Concrete drainage ditch along the west edge
	local ditchEast = xMin - shoulderW
	local ditchWidth = 0.7
	local ditchWest = ditchEast - ditchWidth
	local wallThick = 0.12
	local ditchFloorY = ROAD_Y - 0.42
	local wallTopY = ROAD_Y - 0.02

	MapUtils.makeBoxM(
		folder,
		"DitchFloor",
		ditchWest,
		zMin,
		ditchEast,
		zMax,
		ditchFloorY - 0.1,
		0.1,
		COLORS.DitchConcrete,
		Enum.Material.Concrete,
		true
	)

	local westWall = MapUtils.makeBoxM(
		folder,
		"DitchWallWest",
		ditchWest,
		zMin,
		ditchWest + wallThick,
		zMax,
		ditchFloorY,
		wallTopY - ditchFloorY,
		COLORS.DitchConcrete,
		Enum.Material.Concrete,
		true
	)
	westWall.CastShadow = false

	local eastWall = MapUtils.makeBoxM(
		folder,
		"DitchWallEast",
		ditchEast - wallThick,
		zMin,
		ditchEast,
		zMax,
		ditchFloorY,
		wallTopY - ditchFloorY,
		COLORS.DitchConcrete,
		Enum.Material.Concrete,
		true
	)
	eastWall.CastShadow = false

	local water = MapUtils.makeBoxM(
		folder,
		"DitchWater",
		ditchWest + wallThick,
		zMin,
		ditchEast - wallThick,
		zMax,
		ditchFloorY,
		0.12,
		SchoolPalette.Surroundings.DitchWater,
		Enum.Material.SmoothPlastic,
		false,
		0.2
	)
	water.CastShadow = false
end

-- J2: Jl. Samas Kretek (2-lane arterial road, X = -52.0..132.0 m, Z = 95.5..102.5 m)
local function buildJlSamasKretek(parent: Folder)
	local folder = MapUtils.ensureFolder(parent, "jl_samas_kretek")
	local xMin, xMax = J2_BOUNDS.xMin, J2_BOUNDS.xMax
	local zMin, zMax = J2_BOUNDS.zMin, J2_BOUNDS.zMax
	local zCenter = (zMin + zMax) / 2

	MapUtils.makeBoxM(
		folder,
		"Asphalt",
		xMin,
		zMin,
		xMax,
		zMax,
		ROAD_Y - SLAB_THICKNESS_M,
		SLAB_THICKNESS_M,
		SchoolPalette.Surroundings.RoadAsphalt,
		SchoolPalette.Materials.Asphalt,
		true
	)

	-- Thin shoulders along north and south edges
	local shoulderW = 0.45
	local northShoulder = MapUtils.makeBoxM(
		folder,
		"ShoulderNorth",
		xMin,
		zMin - shoulderW,
		xMax,
		zMin,
		SHOULDER_Y - SLAB_THICKNESS_M,
		SLAB_THICKNESS_M,
		COLORS.DirtShoulder,
		SchoolPalette.Materials.Earth,
		false
	)
	northShoulder.CastShadow = false

	local southShoulder = MapUtils.makeBoxM(
		folder,
		"ShoulderSouth",
		xMin,
		zMax,
		xMax,
		zMax + shoulderW,
		SHOULDER_Y - SLAB_THICKNESS_M,
		SLAB_THICKNESS_M,
		COLORS.DirtShoulder,
		SchoolPalette.Materials.Earth,
		false
	)
	southShoulder.CastShadow = false

	-- Dashed center line markings (lightweight spacing: 3.2 m dash / 8.0 m pitch)
	local dashLen = 3.2
	local dashHalfW = 0.07
	local dashStep = 8.0
	local dashIdx = 0
	local x = xMin + 2.0
	while x + dashLen <= xMax - 1.0 do
		dashIdx += 1
		local dash = MapUtils.makeBoxM(
			folder,
			"CenterDash_" .. tostring(dashIdx),
			x,
			zCenter - dashHalfW,
			x + dashLen,
			zCenter + dashHalfW,
			ROAD_Y + 0.005,
			0.02,
			COLORS.RoadMarking,
			Enum.Material.SmoothPlastic,
			false
		)
		dash.CastShadow = false
		x += dashStep
	end

	buildUtilityPoles(folder, xMin, xMax, zMin)
end

-- G1: Gang Masjid concrete slab connecting (62.0, 95.5) up to (65.05, 55.0)
local function buildGangMasjid(parent: Folder)
	local folder = MapUtils.ensureFolder(parent, "gang_masjid")
	local delta = G1_NORTH_M - G1_SOUTH_M
	local lengthM = delta.Magnitude
	local centerY = MapUtils.m(GANG_MASJID_Y - SLAB_THICKNESS_M / 2)

	local startPos = Vector3.new(MapUtils.m(G1_SOUTH_M.X), centerY, MapUtils.m(G1_SOUTH_M.Y))
	local endPos = Vector3.new(MapUtils.m(G1_NORTH_M.X), centerY, MapUtils.m(G1_NORTH_M.Y))
	local midPos = (startPos + endPos) / 2

	MapUtils.makePart(
		folder,
		"ConcreteSlab",
		Vector3.new(MapUtils.m(G1_WIDTH_M), MapUtils.m(SLAB_THICKNESS_M), MapUtils.m(lengthM)),
		CFrame.lookAt(midPos, endPos),
		COLORS.AlleyPaving,
		Enum.Material.Concrete,
		true
	)
end

local function buildSubModule(
	parent: Folder,
	moduleName: string,
	folderName: string,
	optional: boolean,
	expandedDenah: any
)
	local mod = script.Parent:FindFirstChild(moduleName)
	if not mod or not mod:IsA("ModuleScript") then
		if not optional then
			warn("[ExpansionBuilder] Missing sibling module: " .. moduleName)
		end
		return
	end
	local ok, builder = pcall(require, mod)
	if not ok or type(builder) ~= "table" or type(builder.build) ~= "function" then
		warn("[ExpansionBuilder] Failed to load " .. moduleName .. ": " .. tostring(builder))
		return
	end
	local folder = MapUtils.ensureFolder(parent, folderName)
	builder.build(folder, expandedDenah)
end

function ExpansionBuilder.build(parent: Folder, expandedDenah: any)
	if type(expandedDenah) ~= "table" or type(expandedDenah.zones) ~= "table" then
		warn("[ExpansionBuilder] Invalid expandedDenah payload")
		return
	end

	local roadsFolder = MapUtils.ensureFolder(parent, "RoadsAndAlleys")
	buildJalanDepanSelatan(roadsFolder)
	buildJlSamasKretek(roadsFolder)
	buildGangMasjid(roadsFolder)

	for _, entry in ipairs(SUBMODULES) do
		buildSubModule(parent, entry.moduleName, entry.folderName, entry.optional, expandedDenah)
	end
end

return ExpansionBuilder
