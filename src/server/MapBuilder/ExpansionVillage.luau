--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local ExpansionVillage = {}

local function makeFlatBox(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	baseY: number,
	heightM: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean
): Part
	local part = MapUtils.makeBoxM(
		parent,
		name,
		x1,
		z1,
		x2,
		z2,
		baseY,
		heightM,
		color,
		material,
		canCollide
	)
	part.CastShadow = false
	return part
end

-- Sawah Kecil NW Nana Pancing: green soil slab + neat N-S raised beds (bedengan), <= 30 parts
local function buildSawahKecilNana(parent: Folder, zone: MapUtils.ZoneDef): ()
	local m = zone.meters
	local baseY = zone.floor_elevation_m or 0.10
	local slabThickness = 0.20

	local model = Instance.new("Model")
	model.Name = "SawahKecilNana"
	model.Parent = parent

	-- 1. Main soil base slab
	makeFlatBox(
		model,
		"SoilSlab",
		m.x_min,
		m.z_min,
		m.x_max,
		m.z_max,
		baseY - slabThickness,
		slabThickness,
		SchoolPalette.Surroundings.SawahEarthBrown,
		SchoolPalette.Materials.Earth,
		true
	)

	-- 2-5. Low earth border bunds (pematang)
	local bundW = 0.35
	local bundH = 0.18
	makeFlatBox(
		model,
		"BundNorth",
		m.x_min,
		m.z_min,
		m.x_max,
		m.z_min + bundW,
		baseY,
		bundH,
		SchoolPalette.Surroundings.SawahEarthBrown,
		SchoolPalette.Materials.Earth,
		true
	)
	makeFlatBox(
		model,
		"BundSouth",
		m.x_min,
		m.z_max - bundW,
		m.x_max,
		m.z_max,
		baseY,
		bundH,
		SchoolPalette.Surroundings.SawahEarthBrown,
		SchoolPalette.Materials.Earth,
		true
	)
	makeFlatBox(
		model,
		"BundWest",
		m.x_min,
		m.z_min + bundW,
		m.x_min + bundW,
		m.z_max - bundW,
		baseY,
		bundH,
		SchoolPalette.Surroundings.SawahEarthBrown,
		SchoolPalette.Materials.Earth,
		true
	)
	makeFlatBox(
		model,
		"BundEast",
		m.x_max - bundW,
		m.z_min + bundW,
		m.x_max,
		m.z_max - bundW,
		baseY,
		bundH,
		SchoolPalette.Surroundings.SawahEarthBrown,
		SchoolPalette.Materials.Earth,
		true
	)

	-- 6-21. 8 neat N-S raised beds (soil ridge + green planted strip = 16 parts; total 21 parts)
	local bedCount = 8
	local innerX1 = m.x_min + 0.55
	local innerX2 = m.x_max - 0.55
	local bedZ1 = m.z_min + 0.60
	local bedZ2 = m.z_max - 0.60
	local pitchX = (innerX2 - innerX1) / bedCount
	local bedW = pitchX * 0.66
	local ridgeH = 0.14
	local cropH = 0.08

	for i = 1, bedCount do
		local cx = innerX1 + (i - 0.5) * pitchX
		local bx1 = cx - bedW / 2
		local bx2 = cx + bedW / 2

		makeFlatBox(
			model,
			"BedSoil_" .. tostring(i),
			bx1,
			bedZ1,
			bx2,
			bedZ2,
			baseY,
			ridgeH,
			SchoolPalette.Surroundings.SawahEarthBrown,
			SchoolPalette.Materials.Earth,
			false
		)

		local cropColor = if i % 2 == 1
			then SchoolPalette.Surroundings.SawahGreenYoung
			else SchoolPalette.Surroundings.SawahGreenDeep
		makeFlatBox(
			model,
			"BedCrop_" .. tostring(i),
			bx1 + 0.06,
			bedZ1 + 0.08,
			bx2 - 0.06,
			bedZ2 - 0.08,
			baseY + ridgeH,
			cropH,
			cropColor,
			SchoolPalette.Materials.Grass,
			false
		)
	end
end

-- Lahan Kosong & Pohon Timur: clean grass & soil ground base (0 houses; trees added in Phase 5)
local function buildLahanKosongTimur(parent: Folder, zone: MapUtils.ZoneDef): ()
	local m = zone.meters
	local baseY = zone.floor_elevation_m or 0.15
	local slabThickness = 0.25

	local model = Instance.new("Model")
	model.Name = "LahanKosongTimur"
	model.Parent = parent

	makeFlatBox(
		model,
		"GrassBase",
		m.x_min,
		m.z_min,
		m.x_max,
		m.z_max,
		baseY - slabThickness,
		slabThickness,
		SchoolPalette.Surroundings.SawahGreenYoung,
		SchoolPalette.Materials.Grass,
		true
	)

	-- Subtle ground variation (soil & deeper grass patches)
	local width = m.x_max - m.x_min
	local depth = m.z_max - m.z_min
	makeFlatBox(
		model,
		"SoilPatch_1",
		m.x_min + width * 0.10,
		m.z_min + depth * 0.12,
		m.x_min + width * 0.42,
		m.z_min + depth * 0.40,
		baseY,
		0.02,
		SchoolPalette.Surroundings.SawahEarthBrown,
		SchoolPalette.Materials.Earth,
		false
	)
	makeFlatBox(
		model,
		"GrassPatch_1",
		m.x_min + width * 0.48,
		m.z_min + depth * 0.18,
		m.x_min + width * 0.92,
		m.z_min + depth * 0.62,
		baseY,
		0.02,
		SchoolPalette.Surroundings.SawahGreenDeep,
		SchoolPalette.Materials.Grass,
		false
	)
	makeFlatBox(
		model,
		"SoilPatch_2",
		m.x_min + width * 0.56,
		m.z_min + depth * 0.68,
		m.x_min + width * 0.90,
		m.z_min + depth * 0.90,
		baseY,
		0.02,
		SchoolPalette.Surroundings.SawahEarthBrown,
		SchoolPalette.Materials.Earth,
		false
	)
	makeFlatBox(
		model,
		"GrassPatch_2",
		m.x_min + width * 0.08,
		m.z_min + depth * 0.52,
		m.x_min + width * 0.46,
		m.z_min + depth * 0.88,
		baseY,
		0.02,
		SchoolPalette.Surroundings.SawahGreenDeep,
		SchoolPalette.Materials.Grass,
		false
	)
end

-- Sawah Selatan SD: clean grass & soil ground base (0 houses; trees added in Phase 5)
local function buildSawahSelatanSD(parent: Folder, zone: MapUtils.ZoneDef): ()
	local m = zone.meters
	local baseY = zone.floor_elevation_m or 0.00
	local slabThickness = 0.25

	local model = Instance.new("Model")
	model.Name = "SawahSelatanSD"
	model.Parent = parent

	makeFlatBox(
		model,
		"SawahBase",
		m.x_min,
		m.z_min,
		m.x_max,
		m.z_max,
		baseY - slabThickness,
		slabThickness,
		SchoolPalette.Surroundings.SawahGreenYoung,
		SchoolPalette.Materials.Grass,
		true
	)

	-- Alternating deeper green paddy plots
	local midX = (m.x_min + m.x_max) / 2
	local midZ = (m.z_min + m.z_max) / 2
	local pad = 0.65

	makeFlatBox(
		model,
		"Plot_NW",
		m.x_min + pad,
		m.z_min + pad,
		midX - pad,
		midZ - pad,
		baseY,
		0.02,
		SchoolPalette.Surroundings.SawahGreenDeep,
		SchoolPalette.Materials.Grass,
		false
	)
	makeFlatBox(
		model,
		"Plot_SE",
		midX + pad,
		midZ + pad,
		m.x_max - pad,
		m.z_max - pad,
		baseY,
		0.02,
		SchoolPalette.Surroundings.SawahGreenDeep,
		SchoolPalette.Materials.Grass,
		false
	)

	-- Simple mud bunds dividing the field into quadrants
	local bundW = 0.45
	local bundH = 0.16
	makeFlatBox(
		model,
		"BundNS_Mid",
		midX - bundW / 2,
		m.z_min,
		midX + bundW / 2,
		m.z_max,
		baseY,
		bundH,
		SchoolPalette.Surroundings.SawahEarthBrown,
		SchoolPalette.Materials.Earth,
		true
	)
	makeFlatBox(
		model,
		"BundEW_Mid",
		m.x_min,
		midZ - bundW / 2,
		m.x_max,
		midZ + bundW / 2,
		baseY,
		bundH,
		SchoolPalette.Surroundings.SawahEarthBrown,
		SchoolPalette.Materials.Earth,
		true
	)
end

function ExpansionVillage.build(parent: Folder, expandedDenah: any): ()
	if not expandedDenah or not expandedDenah.zones then
		return
	end

	-- exterior_only houses (e.g. rumah_messi) are intentionally skipped here
	-- and built by ExpansionSamasSouth.luau to avoid duplicates.
	for _, zone in ipairs(expandedDenah.zones) do
		local z = zone :: MapUtils.ZoneDef
		if z.id == "sawah_kecil_nana" then
			buildSawahKecilNana(parent, z)
		elseif z.id == "lahan_kosong_timur" then
			buildLahanKosongTimur(parent, z)
		elseif z.id == "sawah_selatan_sd" then
			buildSawahSelatanSD(parent, z)
		end
	end
end

return ExpansionVillage
