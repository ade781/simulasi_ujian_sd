--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local ExpansionBuilder = {}

local ROAD_Y: number = Config.ROAD_ELEVATION_M or 0.40
local ALLEY_Y: number = ROAD_Y - 0.03
local SHOULDER_Y: number = ROAD_Y - 0.04
local SLAB_THICKNESS_M = 0.25

local COLORS = table.freeze({
	DirtShoulder = Color3.fromRGB(136, 126, 108),
	AlleyPaving = Color3.fromRGB(144, 140, 132),
	CurbConcrete = Color3.fromRGB(138, 140, 138),
	DitchConcrete = Color3.fromRGB(122, 124, 120),
	UtilityPole = Color3.fromRGB(116, 118, 116),
	PoleBandWhite = Color3.fromRGB(236, 238, 234),
	CrossarmMetal = Color3.fromRGB(92, 96, 100),
	Insulator = Color3.fromRGB(224, 226, 228),
	PowerCable = Color3.fromRGB(36, 38, 40),
})

local function buildUtilityPoles(parent: Folder, zone: MapUtils.ZoneDef)
	local m = zone.meters
	local polesFolder = MapUtils.ensureFolder(parent, "UtilityPoles")
	local poleZ = m.z_min - 0.55
	local poleHeightM = 7.2
	local spacingM = 18.0
	local startX = m.x_min + 4.0
	local endX = m.x_max - 4.0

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

		local topPos = Vector3.new(
			MapUtils.m(x),
			MapUtils.m(armY + 0.21),
			MapUtils.m(poleZ)
		)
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

local function buildJalanSelatan(parent: Folder, zone: MapUtils.ZoneDef)
	local m = zone.meters
	local folder = MapUtils.ensureFolder(parent, "JalanSelatanLanjutan")

	MapUtils.makeBoxM(
		folder,
		"Asphalt",
		m.x_min,
		m.z_min,
		m.x_max,
		m.z_max,
		ROAD_Y - SLAB_THICKNESS_M,
		SLAB_THICKNESS_M,
		SchoolPalette.Surroundings.RoadAsphalt,
		SchoolPalette.Materials.Asphalt,
		true
	)

	-- Subtle dirt shoulders on west and east edges
	local shoulderW = 0.45
	local westShoulder = MapUtils.makeBoxM(
		folder,
		"ShoulderWest",
		m.x_min - shoulderW,
		m.z_min,
		m.x_min,
		m.z_max,
		SHOULDER_Y - SLAB_THICKNESS_M,
		SLAB_THICKNESS_M,
		COLORS.DirtShoulder,
		SchoolPalette.Materials.Earth,
		true
	)
	westShoulder.CastShadow = false

	local eastShoulder = MapUtils.makeBoxM(
		folder,
		"ShoulderEast",
		m.x_max,
		m.z_min,
		m.x_max + shoulderW,
		m.z_max,
		SHOULDER_Y - SLAB_THICKNESS_M,
		SLAB_THICKNESS_M,
		COLORS.DirtShoulder,
		SchoolPalette.Materials.Earth,
		true
	)
	eastShoulder.CastShadow = false

	-- Concrete drainage ditch along the west edge
	local ditchEast = m.x_min - shoulderW
	local ditchWidth = 0.7
	local ditchWest = ditchEast - ditchWidth
	local wallThick = 0.12
	local ditchFloorY = ROAD_Y - 0.42
	local wallTopY = ROAD_Y - 0.02

	MapUtils.makeBoxM(
		folder,
		"DitchFloor",
		ditchWest,
		m.z_min,
		ditchEast,
		m.z_max,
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
		m.z_min,
		ditchWest + wallThick,
		m.z_max,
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
		m.z_min,
		ditchEast,
		m.z_max,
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
		m.z_min,
		ditchEast - wallThick,
		m.z_max,
		ditchFloorY,
		0.12,
		SchoolPalette.Surroundings.DitchWater,
		Enum.Material.SmoothPlastic,
		false,
		0.2
	)
	water.CastShadow = false
end

local function buildPertigaanTimur(parent: Folder, zone: MapUtils.ZoneDef)
	local m = zone.meters
	local folder = MapUtils.ensureFolder(parent, "PertigaanCimponSelatan")

	MapUtils.makeBoxM(
		folder,
		"Asphalt",
		m.x_min,
		m.z_min,
		m.x_max,
		m.z_max,
		ROAD_Y - SLAB_THICKNESS_M,
		SLAB_THICKNESS_M,
		SchoolPalette.Surroundings.RoadAsphalt,
		SchoolPalette.Materials.Asphalt,
		true
	)

	local shoulderW = 0.4
	local northShoulder = MapUtils.makeBoxM(
		folder,
		"ShoulderNorth",
		m.x_min,
		m.z_min - shoulderW,
		m.x_max,
		m.z_min,
		SHOULDER_Y - SLAB_THICKNESS_M,
		SLAB_THICKNESS_M,
		COLORS.DirtShoulder,
		SchoolPalette.Materials.Earth,
		true
	)
	northShoulder.CastShadow = false

	local southShoulder = MapUtils.makeBoxM(
		folder,
		"ShoulderSouth",
		m.x_min,
		m.z_max,
		m.x_max,
		m.z_max + shoulderW,
		SHOULDER_Y - SLAB_THICKNESS_M,
		SLAB_THICKNESS_M,
		COLORS.DirtShoulder,
		SchoolPalette.Materials.Earth,
		true
	)
	southShoulder.CastShadow = false

	buildUtilityPoles(folder, zone)
end

local function buildAlley(parent: Folder, zone: MapUtils.ZoneDef)
	local m = zone.meters
	local folder = MapUtils.ensureFolder(parent, zone.id)

	MapUtils.makeBoxM(
		folder,
		"Paving",
		m.x_min,
		m.z_min,
		m.x_max,
		m.z_max,
		ALLEY_Y - SLAB_THICKNESS_M,
		SLAB_THICKNESS_M,
		COLORS.AlleyPaving,
		SchoolPalette.Materials.Paving,
		true
	)

	local curbT = 0.14
	local alongZ = m.depth_m >= m.width_m
	if alongZ then
		local curbW = MapUtils.makeBoxM(
			folder,
			"CurbWest",
			m.x_min - curbT,
			m.z_min,
			m.x_min,
			m.z_max,
			ALLEY_Y - 0.15,
			0.17,
			COLORS.CurbConcrete,
			Enum.Material.Concrete,
			true
		)
		curbW.CastShadow = false

		local curbE = MapUtils.makeBoxM(
			folder,
			"CurbEast",
			m.x_max,
			m.z_min,
			m.x_max + curbT,
			m.z_max,
			ALLEY_Y - 0.15,
			0.17,
			COLORS.CurbConcrete,
			Enum.Material.Concrete,
			true
		)
		curbE.CastShadow = false
	else
		local curbN = MapUtils.makeBoxM(
			folder,
			"CurbNorth",
			m.x_min,
			m.z_min - curbT,
			m.x_max,
			m.z_min,
			ALLEY_Y - 0.15,
			0.17,
			COLORS.CurbConcrete,
			Enum.Material.Concrete,
			true
		)
		curbN.CastShadow = false

		local curbS = MapUtils.makeBoxM(
			folder,
			"CurbSouth",
			m.x_min,
			m.z_max,
			m.x_max,
			m.z_max + curbT,
			ALLEY_Y - 0.15,
			0.17,
			COLORS.CurbConcrete,
			Enum.Material.Concrete,
			true
		)
		curbS.CastShadow = false
	end
end

local function buildSubModule(
	parent: Folder,
	moduleName: string,
	folderName: string,
	expandedDenah: any
)
	local mod = script.Parent:FindFirstChild(moduleName)
	if not mod or not mod:IsA("ModuleScript") then
		warn("[ExpansionBuilder] Missing sibling module: " .. moduleName)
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

	local jalanSelatan = MapUtils.getZoneById(expandedDenah, "jalan_selatan_lanjutan")
	if jalanSelatan then
		buildJalanSelatan(roadsFolder, jalanSelatan)
	end

	local pertigaan = MapUtils.getZoneById(expandedDenah, "pertigaan_cimpon_selatan")
	if pertigaan then
		buildPertigaanTimur(roadsFolder, pertigaan)
	end

	for _, alleyId in ipairs({
		"gang_kampung_timur_1",
		"gang_kampung_timur_2",
		"gang_kampung_timur_3",
	}) do
		local alleyZone = MapUtils.getZoneById(expandedDenah, alleyId)
		if alleyZone then
			buildAlley(roadsFolder, alleyZone)
		end
	end

	buildSubModule(parent, "ExpansionShops", "Shops", expandedDenah)
	buildSubModule(parent, "ExpansionLandmarks", "Landmarks", expandedDenah)
	buildSubModule(parent, "ExpansionVillage", "Village", expandedDenah)
end

return ExpansionBuilder
