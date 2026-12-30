--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local AssetIds = require(Shared:WaitForChild("AssetIds"))

local MapUtils = require(script.Parent.MapUtils)

local function applySignImage(
	part: BasePart,
	face: Enum.NormalId,
	assetId: string,
	bg: Color3?
): boolean
	if assetId == "" then
		return false
	end

	for _, child in ipairs(part:GetChildren()) do
		if child:IsA("SurfaceGui") and child.Face == face then
			child:Destroy()
		end
	end

	if bg ~= nil then
		part.Color = bg
	end

	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignImageGui_" .. face.Name
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 64
	gui.LightInfluence = 0.25
	gui.AlwaysOnTop = false
	gui.Parent = part

	local img = Instance.new("ImageLabel")
	img.Name = "SignImage"
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundTransparency = if bg ~= nil then 0 else 1
	if bg ~= nil then
		img.BackgroundColor3 = bg
	end
	img.BorderSizePixel = 0
	img.Image = assetId
	img.ScaleType = Enum.ScaleType.Fit
	img.Parent = gui

	return true
end

local STUDS = Config.STUDS_PER_METER
local DEFAULT_ELEV = Config.FLOOR_ELEVATION_M
local DEFAULT_STEPS = Config.STEP_COUNT_DEFAULT

local WALL_T = 0.18
local HALF_WALL_T = WALL_T / 2
local BASEBOARD_H = 0.36
local BASEBOARD_OUT = 0.025
local SLAB_H = 0.08
local DOOR_W = 1.10
local DOOR_H = 2.15
local BOVEN_H = 0.44
-- Synced shared constants from Config.luau (v5 wider terraces & verandas)
local TERRACE_DEPTH_M = Config.TERRACE_DEPTH_M
local MUSHOLA_EAST_VERANDA_M = Config.MUSHOLA_EAST_VERANDA_M
local MUSHOLA_SOUTH_VERANDA_M = Config.MUSHOLA_SOUTH_VERANDA_M
local LIBRARY_PORCH_M = Config.LIBRARY_PORCH_M
local TOILET_STALL_DEPTH_M = 2.00

local ROOF_MATERIAL = Enum.Material.Slate

local PLAQUE_TEXT: { [string]: string } = {
	ruang_alat_olahraga = "R. ALAT OLAHRAGA",
	kelas_3 = "KELAS 3",
	kelas_4 = "KELAS 4",
	kelas_5 = "KELAS 5",
	ruang_guru = "R. GURU / R. TAMU",
	kelas_6 = "KELAS 6",
	kelas_2 = "KELAS 2",
	kelas_1 = "KELAS 1",
}

local SchoolBuilder = {}

local function getZone(denah: any, id: string): MapUtils.ZoneDef
	local z = MapUtils.getZoneById(denah, id)
	assert(z ~= nil, "Missing zone in denah: " .. id)
	return z
end

local function makeZoneModel(parent: Instance, zone: MapUtils.ZoneDef): Model
	local model = Instance.new("Model")
	model.Name = zone.id
	model:SetAttribute("ZoneId", zone.id)
	model:SetAttribute("Category", zone.category)
	model:SetAttribute("FloorElevationM", zone.floor_elevation_m or 0)
	if zone.grade ~= nil then
		model:SetAttribute("Grade", zone.grade)
	end
	model.Parent = parent
	return model
end

-- Create a triangular WedgePart oriented with its high face pointing along `flatDir`
local function makeWedgeM(
	parent: Instance,
	name: string,
	centerX: number,
	centerZ: number,
	baseY: number,
	widthM: number,
	depthM: number,
	heightM: number,
	flatDir: Vector3,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): WedgePart
	local dir = Vector3.new(flatDir.X, 0, flatDir.Z).Unit
	local right = Vector3.new(dir.Z, 0, -dir.X)
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Anchored = true
	w.CanCollide = if canCollide == nil then false else canCollide
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Color = color
	w.Material = material
	w.Size = Vector3.new(widthM * STUDS, heightM * STUDS, depthM * STUDS)
	w.CFrame = CFrame.fromMatrix(
		Vector3.new(centerX * STUDS, (baseY + heightM / 2) * STUDS, centerZ * STUDS),
		right,
		Vector3.new(0, 1, 0),
		dir
	)
	w.Parent = parent
	return w
end

-- Create a cylinder Part positioned in meter coordinates
local function makeCylinderM(
	parent: Instance,
	name: string,
	posM: Vector3,
	lengthM: number,
	diameterM: number,
	rotAngles: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): Part
	local p = MapUtils.makePart(
		parent,
		name,
		Vector3.new(lengthM * STUDS, diameterM * STUDS, diameterM * STUDS),
		CFrame.new(posM.X * STUDS, posM.Y * STUDS, posM.Z * STUDS) * rotAngles,
		color,
		material,
		canCollide
	)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Ceramic floor slab with subtle grout grid lines so floors never look blindingly pure white
local function makeCeramicFloorWithGrout(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	topYM: number,
	tileColor: Color3,
	tileStepM: number?
)
	MapUtils.makeBoxM(
		parent,
		name,
		x1,
		z1,
		x2,
		z2,
		topYM - SLAB_H,
		SLAB_H,
		tileColor,
		SchoolPalette.Materials.Ceramic,
		true
	)

	local step = tileStepM or 1.0
	local groutW = 0.016
	local groutH = 0.004
	local groutY = topYM + 0.0005
	local groutColor = SchoolPalette.Interior.FloorCeramicGrout

	local x = x1 + step
	local gx = 0
	while x < x2 - 0.12 do
		gx += 1
		MapUtils.makeBoxM(
			parent,
			name .. "_GroutX_" .. tostring(gx),
			x - groutW / 2,
			z1 + 0.04,
			x + groutW / 2,
			z2 - 0.04,
			groutY,
			groutH,
			groutColor,
			SchoolPalette.Materials.Ceramic,
			false
		)
		x += step
	end

	local z = z1 + step
	local gz = 0
	while z < z2 - 0.12 do
		gz += 1
		MapUtils.makeBoxM(
			parent,
			name .. "_GroutZ_" .. tostring(gz),
			x1 + 0.04,
			z - groutW / 2,
			x2 - 0.04,
			z + groutW / 2,
			groutY,
			groutH,
			groutColor,
			SchoolPalette.Materials.Ceramic,
			false
		)
		z += step
	end
end

-- Concrete stairs with sloped side cheeks (matching June 2026 Sayap Barat photo 000858)
local function makeStairsWithCheeks(
	parent: Instance,
	name: string,
	bottomCenterM: Vector3,
	widthM: number,
	runDepthM: number,
	riseHeightM: number,
	steps: number,
	direction: Vector3
): Model
	local stairModel = MapUtils.makeStairs(
		parent,
		name,
		bottomCenterM,
		widthM,
		runDepthM,
		riseHeightM,
		steps,
		direction
	)

	local flatDir = Vector3.new(direction.X, 0, direction.Z).Unit
	local right = Vector3.new(flatDir.Z, 0, -flatDir.X)
	local cheekT = 0.12
	local baseH = 0.10
	local slopeH = math.max(0.08, riseHeightM - 0.02)
	local midM = bottomCenterM + flatDir * (runDepthM / 2)

	for _, side in ipairs({ -1, 1 }) do
		local sideTag = if side < 0 then "L" else "R"
		local cheekCenter = midM + right * (side * (widthM / 2 + cheekT / 2))
		local baseCF = CFrame.fromMatrix(
			Vector3.new(
				cheekCenter.X * STUDS,
				(bottomCenterM.Y + baseH / 2) * STUDS,
				cheekCenter.Z * STUDS
			),
			right,
			Vector3.new(0, 1, 0),
			flatDir
		)
		MapUtils.makePart(
			stairModel,
			"CheekBase_" .. sideTag,
			Vector3.new(cheekT * STUDS, baseH * STUDS, runDepthM * STUDS),
			baseCF,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Stair,
			true
		)
		makeWedgeM(
			stairModel,
			"CheekSlope_" .. sideTag,
			cheekCenter.X,
			cheekCenter.Z,
			bottomCenterM.Y + baseH,
			cheekT,
			runDepthM,
			slopeH,
			flatDir,
			SchoolPalette.Exterior.StairConcreteRiser,
			SchoolPalette.Materials.Stair,
			true
		)
	end

	return stairModel
end

-- Crisp pitched terracotta gable roof with Slate surface, horizontal tile courses, ridge caps, and wood fascia
local function makeDetailedGableRoof(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	eaveY: number,
	pitchHeightM: number,
	overhangM: number,
	ridgeAlongZ: boolean,
	roofColor: Color3,
	ridgeColor: Color3
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local ox1, ox2 = x1 - overhangM, x2 + overhangM
	local oz1, oz2 = z1 - overhangM, z2 + overhangM
	local cx = (ox1 + ox2) / 2
	local cz = (oz1 + oz2) / 2
	local spanX = ox2 - ox1
	local spanZ = oz2 - oz1
	local thickness = 0.16
	local fasciaColor = SchoolPalette.Exterior.WoodFrame
	local fasciaMat = SchoolPalette.Materials.Wood

	if ridgeAlongZ then
		local halfSpan = spanX / 2
		local slopeLen = math.sqrt(halfSpan * halfSpan + pitchHeightM * pitchHeightM)
		local angle = math.atan2(pitchHeightM, halfSpan)
		local wy = eaveY + pitchHeightM / 2

		-- West & East main terracotta roof slopes
		local westCF = CFrame.new((cx - halfSpan / 2) * STUDS, wy * STUDS, cz * STUDS)
			* CFrame.Angles(0, 0, angle)
		local eastCF = CFrame.new((cx + halfSpan / 2) * STUDS, wy * STUDS, cz * STUDS)
			* CFrame.Angles(0, 0, -angle)

		MapUtils.makePart(
			model,
			"SlopeWest",
			Vector3.new(slopeLen * STUDS, thickness * STUDS, spanZ * STUDS),
			westCF,
			roofColor,
			ROOF_MATERIAL,
			true
		)
		MapUtils.makePart(
			model,
			"SlopeEast",
			Vector3.new(slopeLen * STUDS, thickness * STUDS, spanZ * STUDS),
			eastCF,
			roofColor,
			ROOF_MATERIAL,
			true
		)

		-- Subtle horizontal roof tile course battens on both slopes (clean genteng texture read)
		local courseCount = 6
		for c = 1, courseCount do
			local frac = (c / (courseCount + 1)) - 0.5
			local offsetAlong = frac * slopeLen
			local proudY = thickness / 2 + 0.012
			MapUtils.makePart(
				model,
				"TileCourseW_" .. tostring(c),
				Vector3.new(0.06 * STUDS, 0.024 * STUDS, (spanZ - 0.04) * STUDS),
				westCF * CFrame.new(offsetAlong * STUDS, proudY * STUDS, 0),
				ridgeColor,
				ROOF_MATERIAL,
				false
			)
			MapUtils.makePart(
				model,
				"TileCourseE_" .. tostring(c),
				Vector3.new(0.06 * STUDS, 0.024 * STUDS, (spanZ - 0.04) * STUDS),
				eastCF * CFrame.new(offsetAlong * STUDS, proudY * STUDS, 0),
				ridgeColor,
				ROOF_MATERIAL,
				false
			)
		end

		-- Continuous terracotta ridge cap (genteng wuwungan) + subtle collar joints
		local ridgeY = eaveY + pitchHeightM + 0.06
		MapUtils.makePart(
			model,
			"RidgeBeam",
			Vector3.new(0.32 * STUDS, 0.22 * STUDS, (spanZ + 0.06) * STUDS),
			CFrame.new(cx * STUDS, ridgeY * STUDS, cz * STUDS),
			ridgeColor,
			ROOF_MATERIAL,
			false
		)
		local ridgeTileStep = 3.2
		local rz = oz1 + 1.2
		local rIdx = 0
		while rz < oz2 - 0.8 do
			rIdx += 1
			MapUtils.makePart(
				model,
				"RidgeCapCollar_" .. tostring(rIdx),
				Vector3.new(0.36 * STUDS, 0.25 * STUDS, 0.22 * STUDS),
				CFrame.new(cx * STUDS, (ridgeY + 0.015) * STUDS, rz * STUDS),
				ridgeColor,
				ROOF_MATERIAL,
				false
			)
			rz += ridgeTileStep
		end

		-- Dark wood eave fascia boards (lisplang) along East & West eaves
		MapUtils.makeBoxM(
			model,
			"FasciaEast",
			ox2 - 0.05,
			oz1,
			ox2 + 0.03,
			oz2,
			eaveY - 0.20,
			0.22,
			fasciaColor,
			fasciaMat,
			false
		)
		MapUtils.makeBoxM(
			model,
			"FasciaWest",
			ox1 - 0.03,
			oz1,
			ox1 + 0.05,
			oz2,
			eaveY - 0.20,
			0.22,
			fasciaColor,
			fasciaMat,
			false
		)

		-- Sloped wood bargeboards on far North & far South gable ends
		for _, gEnd in ipairs({
			{ tag = "North", z = oz1 + 0.03 },
			{ tag = "South", z = oz2 - 0.03 },
		}) do
			MapUtils.makePart(
				model,
				"BargeW_" .. gEnd.tag,
				Vector3.new((slopeLen + 0.08) * STUDS, 0.20 * STUDS, 0.07 * STUDS),
				CFrame.new((cx - halfSpan / 2) * STUDS, (wy - 0.03) * STUDS, gEnd.z * STUDS)
					* CFrame.Angles(0, 0, angle),
				fasciaColor,
				fasciaMat,
				false
			)
			MapUtils.makePart(
				model,
				"BargeE_" .. gEnd.tag,
				Vector3.new((slopeLen + 0.08) * STUDS, 0.20 * STUDS, 0.07 * STUDS),
				CFrame.new((cx + halfSpan / 2) * STUDS, (wy - 0.03) * STUDS, gEnd.z * STUDS)
					* CFrame.Angles(0, 0, -angle),
				fasciaColor,
				fasciaMat,
				false
			)
		end
	else
		local halfSpan = spanZ / 2
		local slopeLen = math.sqrt(halfSpan * halfSpan + pitchHeightM * pitchHeightM)
		local angle = math.atan2(pitchHeightM, halfSpan)
		local wy = eaveY + pitchHeightM / 2

		local northCF = CFrame.new(cx * STUDS, wy * STUDS, (cz - halfSpan / 2) * STUDS)
			* CFrame.Angles(-angle, 0, 0)
		local southCF = CFrame.new(cx * STUDS, wy * STUDS, (cz + halfSpan / 2) * STUDS)
			* CFrame.Angles(angle, 0, 0)

		MapUtils.makePart(
			model,
			"SlopeNorth",
			Vector3.new(spanX * STUDS, thickness * STUDS, slopeLen * STUDS),
			northCF,
			roofColor,
			ROOF_MATERIAL,
			true
		)
		MapUtils.makePart(
			model,
			"SlopeSouth",
			Vector3.new(spanX * STUDS, thickness * STUDS, slopeLen * STUDS),
			southCF,
			roofColor,
			ROOF_MATERIAL,
			true
		)

		local courseCount = 6
		for c = 1, courseCount do
			local frac = (c / (courseCount + 1)) - 0.5
			local offsetAlong = frac * slopeLen
			local proudY = thickness / 2 + 0.012
			MapUtils.makePart(
				model,
				"TileCourseN_" .. tostring(c),
				Vector3.new((spanX - 0.04) * STUDS, 0.024 * STUDS, 0.06 * STUDS),
				northCF * CFrame.new(0, proudY * STUDS, offsetAlong * STUDS),
				ridgeColor,
				ROOF_MATERIAL,
				false
			)
			MapUtils.makePart(
				model,
				"TileCourseS_" .. tostring(c),
				Vector3.new((spanX - 0.04) * STUDS, 0.024 * STUDS, 0.06 * STUDS),
				southCF * CFrame.new(0, proudY * STUDS, offsetAlong * STUDS),
				ridgeColor,
				ROOF_MATERIAL,
				false
			)
		end

		local ridgeY = eaveY + pitchHeightM + 0.06
		MapUtils.makePart(
			model,
			"RidgeBeam",
			Vector3.new((spanX + 0.06) * STUDS, 0.22 * STUDS, 0.32 * STUDS),
			CFrame.new(cx * STUDS, ridgeY * STUDS, cz * STUDS),
			ridgeColor,
			ROOF_MATERIAL,
			false
		)

		MapUtils.makeBoxM(
			model,
			"FasciaNorth",
			ox1,
			oz1 - 0.03,
			ox2,
			oz1 + 0.05,
			eaveY - 0.20,
			0.22,
			fasciaColor,
			fasciaMat,
			false
		)
		MapUtils.makeBoxM(
			model,
			"FasciaSouth",
			ox1,
			oz2 - 0.05,
			ox2,
			oz2 + 0.03,
			eaveY - 0.20,
			0.22,
			fasciaColor,
			fasciaMat,
			false
		)

		for _, gEnd in ipairs({
			{ tag = "West", x = ox1 + 0.03 },
			{ tag = "East", x = ox2 - 0.03 },
		}) do
			MapUtils.makePart(
				model,
				"BargeN_" .. gEnd.tag,
				Vector3.new(0.07 * STUDS, 0.20 * STUDS, (slopeLen + 0.08) * STUDS),
				CFrame.new(gEnd.x * STUDS, (wy - 0.03) * STUDS, (cz - halfSpan / 2) * STUDS)
					* CFrame.Angles(-angle, 0, 0),
				fasciaColor,
				fasciaMat,
				false
			)
			MapUtils.makePart(
				model,
				"BargeS_" .. gEnd.tag,
				Vector3.new(0.07 * STUDS, 0.20 * STUDS, (slopeLen + 0.08) * STUDS),
				CFrame.new(gEnd.x * STUDS, (wy - 0.03) * STUDS, (cz + halfSpan / 2) * STUDS)
					* CFrame.Angles(angle, 0, 0),
				fasciaColor,
				fasciaMat,
				false
			)
		end
	end

	return model
end

-- Close both ends of a gable roof with triangular wall wedges
local function addGableEnds(
	parent: Instance,
	namePrefix: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	eaveY: number,
	pitchHeightM: number,
	ridgeAlongZ: boolean,
	color: Color3,
	material: Enum.Material,
	eastColorOverride: Color3?
)
	local t = WALL_T
	local cx = (x1 + x2) / 2
	local cz = (z1 + z2) / 2
	if ridgeAlongZ then
		local halfSpan = (x2 - x1) / 2
		for _, side in ipairs({
			{ tag = "North", z = z1 + t / 2 },
			{ tag = "South", z = z2 - t / 2 },
		}) do
			makeWedgeM(
				parent,
				namePrefix .. "_" .. side.tag .. "W",
				cx - halfSpan / 2,
				side.z,
				eaveY,
				t,
				halfSpan,
				pitchHeightM,
				Vector3.new(1, 0, 0),
				color,
				material
			)
			makeWedgeM(
				parent,
				namePrefix .. "_" .. side.tag .. "E",
				cx + halfSpan / 2,
				side.z,
				eaveY,
				t,
				halfSpan,
				pitchHeightM,
				Vector3.new(-1, 0, 0),
				color,
				material
			)
		end
	else
		local halfSpan = (z2 - z1) / 2
		for _, side in ipairs({
			{ tag = "West", x = x1 + t / 2, col = color },
			{ tag = "East", x = x2 - t / 2, col = eastColorOverride or color },
		}) do
			makeWedgeM(
				parent,
				namePrefix .. "_" .. side.tag .. "N",
				side.x,
				cz - halfSpan / 2,
				eaveY,
				t,
				halfSpan,
				pitchHeightM,
				Vector3.new(0, 0, 1),
				side.col,
				material
			)
			makeWedgeM(
				parent,
				namePrefix .. "_" .. side.tag .. "S",
				side.x,
				cz + halfSpan / 2,
				eaveY,
				t,
				halfSpan,
				pitchHeightM,
				Vector3.new(0, 0, -1),
				side.col,
				material
			)
		end
	end
end

-- Two-tone wall running along Z (constant X center = wallX)
-- `extPositiveX`: true if exterior faces +X (East), false if exterior faces -X (West)
local function makeWallAlongZ(
	parent: Instance,
	name: string,
	wallX: number,
	z1: number,
	z2: number,
	baseY: number,
	heightM: number,
	extPositiveX: boolean,
	extColor: Color3,
	intColor: Color3,
	withBaseboard: boolean?
)
	if z2 - z1 < 0.04 or heightM < 0.04 then
		return
	end
	local mat = SchoolPalette.Materials.Wall
	local extX1, extX2, intX1, intX2
	if extPositiveX then
		extX1, extX2 = wallX, wallX + HALF_WALL_T
		intX1, intX2 = wallX - HALF_WALL_T, wallX
	else
		extX1, extX2 = wallX - HALF_WALL_T, wallX
		intX1, intX2 = wallX, wallX + HALF_WALL_T
	end
	MapUtils.makeBoxM(
		parent,
		name .. "_Ext",
		extX1,
		z1,
		extX2,
		z2,
		baseY,
		heightM,
		extColor,
		mat,
		true
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_Int",
		intX1,
		z1,
		intX2,
		z2,
		baseY,
		heightM,
		intColor,
		mat,
		true
	)

	if withBaseboard and heightM > BASEBOARD_H + 0.1 then
		local bx1 = if extPositiveX then extX2 else extX1 - BASEBOARD_OUT
		local bx2 = if extPositiveX then extX2 + BASEBOARD_OUT else extX1
		MapUtils.makeBoxM(
			parent,
			name .. "_Base",
			bx1,
			z1,
			bx2,
			z2,
			baseY,
			BASEBOARD_H,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			false
		)
	end
end

-- Two-tone wall running along X (constant Z center = wallZ)
-- `extPositiveZ`: true if exterior faces +Z (South), false if exterior faces -Z (North)
local function makeWallAlongX(
	parent: Instance,
	name: string,
	wallZ: number,
	x1: number,
	x2: number,
	baseY: number,
	heightM: number,
	extPositiveZ: boolean,
	extColor: Color3,
	intColor: Color3,
	withBaseboard: boolean?
)
	if x2 - x1 < 0.04 or heightM < 0.04 then
		return
	end
	local mat = SchoolPalette.Materials.Wall
	local extZ1, extZ2, intZ1, intZ2
	if extPositiveZ then
		extZ1, extZ2 = wallZ, wallZ + HALF_WALL_T
		intZ1, intZ2 = wallZ - HALF_WALL_T, wallZ
	else
		extZ1, extZ2 = wallZ - HALF_WALL_T, wallZ
		intZ1, intZ2 = wallZ, wallZ + HALF_WALL_T
	end
	MapUtils.makeBoxM(
		parent,
		name .. "_Ext",
		x1,
		extZ1,
		x2,
		extZ2,
		baseY,
		heightM,
		extColor,
		mat,
		true
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_Int",
		x1,
		intZ1,
		x2,
		intZ2,
		baseY,
		heightM,
		intColor,
		mat,
		true
	)

	if withBaseboard and heightM > BASEBOARD_H + 0.1 then
		local bz1 = if extPositiveZ then extZ2 else extZ1 - BASEBOARD_OUT
		local bz2 = if extPositiveZ then extZ2 + BASEBOARD_OUT else extZ1
		MapUtils.makeBoxM(
			parent,
			name .. "_Base",
			x1,
			bz1,
			x2,
			bz2,
			baseY,
			BASEBOARD_H,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			false
		)
	end
end

-- Horizontal brown wood boven louver transom directly above a doorway (matching 06_interior_kelas_depan.jpg)
local function makeDoorBovenAlongZ(
	parent: Instance,
	name: string,
	wallX: number,
	za: number,
	zb: number,
	baseY: number,
	bovenH: number
)
	local frameD = WALL_T + 0.06
	local frameT = 0.06
	-- Recessed translucent glass pane
	MapUtils.makeBoxM(
		parent,
		name .. "_Glass",
		wallX - 0.02,
		za + frameT,
		wallX + 0.02,
		zb - frameT,
		baseY + frameT,
		bovenH - frameT * 2,
		SchoolPalette.Exterior.WindowGlass,
		SchoolPalette.Materials.Glass,
		false,
		0.5
	)
	-- Side & top wood trim
	MapUtils.makeBoxM(
		parent,
		name .. "_Top",
		wallX - frameD / 2,
		za,
		wallX + frameD / 2,
		zb,
		baseY + bovenH - frameT,
		frameT,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_L",
		wallX - frameD / 2,
		za,
		wallX + frameD / 2,
		za + frameT,
		baseY,
		bovenH,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_R",
		wallX - frameD / 2,
		zb - frameT,
		wallX + frameD / 2,
		zb,
		baseY,
		bovenH,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)
	-- 3 horizontal wood louver slats
	for s = 1, 3 do
		local sy = baseY + (bovenH * s) / 4
		MapUtils.makeBoxM(
			parent,
			name .. "_Slat" .. tostring(s),
			wallX - frameD * 0.42,
			za + frameT,
			wallX + frameD * 0.42,
			zb - frameT,
			sy - 0.015,
			0.03,
			SchoolPalette.Exterior.WoodFrame,
			SchoolPalette.Materials.Wood,
			false
		)
	end
end

local function makeDoorBovenAlongX(
	parent: Instance,
	name: string,
	wallZ: number,
	xa: number,
	xb: number,
	baseY: number,
	bovenH: number
)
	local frameD = WALL_T + 0.06
	local frameT = 0.06
	MapUtils.makeBoxM(
		parent,
		name .. "_Glass",
		xa + frameT,
		wallZ - 0.02,
		xb - frameT,
		wallZ + 0.02,
		baseY + frameT,
		bovenH - frameT * 2,
		SchoolPalette.Exterior.WindowGlass,
		SchoolPalette.Materials.Glass,
		false,
		0.5
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_Top",
		xa,
		wallZ - frameD / 2,
		xb,
		wallZ + frameD / 2,
		baseY + bovenH - frameT,
		frameT,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_L",
		xa,
		wallZ - frameD / 2,
		xa + frameT,
		wallZ + frameD / 2,
		baseY,
		bovenH,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_R",
		xb - frameT,
		wallZ - frameD / 2,
		xb,
		wallZ + frameD / 2,
		baseY,
		bovenH,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)
	for s = 1, 3 do
		local sy = baseY + (bovenH * s) / 4
		MapUtils.makeBoxM(
			parent,
			name .. "_Slat" .. tostring(s),
			xa + frameT,
			wallZ - frameD * 0.42,
			xb - frameT,
			wallZ + frameD * 0.42,
			sy - 0.015,
			0.03,
			SchoolPalette.Exterior.WoodFrame,
			SchoolPalette.Materials.Wood,
			false
		)
	end
end

-- Wall along Z with optional doorway (+ boven louver transom) and optional window openings
local function makeWallAlongZWithOpenings(
	parent: Instance,
	name: string,
	wallX: number,
	z1: number,
	z2: number,
	baseY: number,
	heightM: number,
	extPositiveX: boolean,
	extColor: Color3,
	intColor: Color3,
	doorCenterZ: number?,
	doorWidthM: number?,
	windows: {
		{
			centerZ: number,
			widthM: number,
			sillM: number,
			heightM: number,
		}
	},
	withDoorBoven: boolean?
)
	type Opening = { a: number, b: number, kind: string, sill: number, h: number }
	local openings: { Opening } = {}
	if doorCenterZ ~= nil then
		local dw = doorWidthM or DOOR_W
		table.insert(openings, {
			a = doorCenterZ - dw / 2,
			b = doorCenterZ + dw / 2,
			kind = "door",
			sill = 0,
			h = DOOR_H,
		})
	end
	for _, w in ipairs(windows) do
		table.insert(openings, {
			a = w.centerZ - w.widthM / 2,
			b = w.centerZ + w.widthM / 2,
			kind = "window",
			sill = w.sillM,
			h = w.heightM,
		})
	end
	table.sort(openings, function(o1, o2)
		return o1.a < o2.a
	end)

	local cursor = z1
	local idx = 0
	for _, op in ipairs(openings) do
		idx += 1
		local oa = math.max(z1, op.a)
		local ob = math.min(z2, op.b)
		if oa - cursor > 0.05 then
			makeWallAlongZ(
				parent,
				name .. "_Seg" .. tostring(idx),
				wallX,
				cursor,
				oa,
				baseY,
				heightM,
				extPositiveX,
				extColor,
				intColor,
				true
			)
		end
		if op.kind == "door" then
			local useBoven = if withDoorBoven == nil then true else withDoorBoven
			local extraBoven = if useBoven and heightM > op.h + BOVEN_H + 0.15 then BOVEN_H else 0
			local lintelY = baseY + op.h + extraBoven
			if baseY + heightM - lintelY > 0.05 then
				makeWallAlongZ(
					parent,
					name .. "_DoorLintel" .. tostring(idx),
					wallX,
					oa,
					ob,
					lintelY,
					baseY + heightM - lintelY,
					extPositiveX,
					extColor,
					intColor,
					false
				)
			end
			local frameT = 0.07
			local frameD = WALL_T + 0.06
			MapUtils.makeBoxM(
				parent,
				name .. "_DoorFrameL" .. tostring(idx),
				wallX - frameD / 2,
				oa,
				wallX + frameD / 2,
				oa + frameT,
				baseY,
				op.h,
				SchoolPalette.Exterior.WoodFrame,
				SchoolPalette.Materials.Wood,
				false
			)
			MapUtils.makeBoxM(
				parent,
				name .. "_DoorFrameR" .. tostring(idx),
				wallX - frameD / 2,
				ob - frameT,
				wallX + frameD / 2,
				ob,
				baseY,
				op.h,
				SchoolPalette.Exterior.WoodFrame,
				SchoolPalette.Materials.Wood,
				false
			)
			MapUtils.makeBoxM(
				parent,
				name .. "_DoorFrameT" .. tostring(idx),
				wallX - frameD / 2,
				oa,
				wallX + frameD / 2,
				ob,
				baseY + op.h - frameT,
				frameT,
				SchoolPalette.Exterior.WoodFrame,
				SchoolPalette.Materials.Wood,
				false
			)
			if extraBoven > 0 then
				makeDoorBovenAlongZ(
					parent,
					name .. "_DoorBoven" .. tostring(idx),
					wallX,
					oa,
					ob,
					baseY + op.h,
					extraBoven
				)
			end
		elseif op.kind == "window" then
			if op.sill > 0.05 then
				makeWallAlongZ(
					parent,
					name .. "_WinSill" .. tostring(idx),
					wallX,
					oa,
					ob,
					baseY,
					op.sill,
					extPositiveX,
					extColor,
					intColor,
					true
				)
			end
			local topY = baseY + op.sill + op.h
			if baseY + heightM - topY > 0.05 then
				makeWallAlongZ(
					parent,
					name .. "_WinHead" .. tostring(idx),
					wallX,
					oa,
					ob,
					topY,
					baseY + heightM - topY,
					extPositiveX,
					extColor,
					intColor,
					false
				)
			end
			local winCenterZ = (oa + ob) / 2
			local winCenterY = baseY + op.sill + op.h / 2
			local winCF = CFrame.new(wallX * STUDS, winCenterY * STUDS, winCenterZ * STUDS)
				* CFrame.Angles(0, math.rad(90), 0)
			MapUtils.makeWindow(parent, name .. "_Win" .. tostring(idx), winCF, ob - oa, op.h)
		end
		cursor = ob
	end

	if z2 - cursor > 0.05 then
		makeWallAlongZ(
			parent,
			name .. "_End",
			wallX,
			cursor,
			z2,
			baseY,
			heightM,
			extPositiveX,
			extColor,
			intColor,
			true
		)
	end
end

-- Wall along X with optional doorway (+ boven louver transom) and optional windows
local function makeWallAlongXWithOpenings(
	parent: Instance,
	name: string,
	wallZ: number,
	x1: number,
	x2: number,
	baseY: number,
	heightM: number,
	extPositiveZ: boolean,
	extColor: Color3,
	intColor: Color3,
	doorCenterX: number?,
	doorWidthM: number?,
	windows: {
		{
			centerX: number,
			widthM: number,
			sillM: number,
			heightM: number,
		}
	},
	withDoorBoven: boolean?
)
	type Opening = { a: number, b: number, kind: string, sill: number, h: number }
	local openings: { Opening } = {}
	if doorCenterX ~= nil then
		local dw = doorWidthM or DOOR_W
		table.insert(openings, {
			a = doorCenterX - dw / 2,
			b = doorCenterX + dw / 2,
			kind = "door",
			sill = 0,
			h = DOOR_H,
		})
	end
	for _, w in ipairs(windows) do
		table.insert(openings, {
			a = w.centerX - w.widthM / 2,
			b = w.centerX + w.widthM / 2,
			kind = "window",
			sill = w.sillM,
			h = w.heightM,
		})
	end
	table.sort(openings, function(o1, o2)
		return o1.a < o2.a
	end)

	local cursor = x1
	local idx = 0
	for _, op in ipairs(openings) do
		idx += 1
		local oa = math.max(x1, op.a)
		local ob = math.min(x2, op.b)
		if oa - cursor > 0.05 then
			makeWallAlongX(
				parent,
				name .. "_Seg" .. tostring(idx),
				wallZ,
				cursor,
				oa,
				baseY,
				heightM,
				extPositiveZ,
				extColor,
				intColor,
				true
			)
		end
		if op.kind == "door" then
			local useBoven = if withDoorBoven == nil then true else withDoorBoven
			local extraBoven = if useBoven and heightM > op.h + BOVEN_H + 0.15 then BOVEN_H else 0
			local lintelY = baseY + op.h + extraBoven
			if baseY + heightM - lintelY > 0.05 then
				makeWallAlongX(
					parent,
					name .. "_DoorLintel" .. tostring(idx),
					wallZ,
					oa,
					ob,
					lintelY,
					baseY + heightM - lintelY,
					extPositiveZ,
					extColor,
					intColor,
					false
				)
			end
			local frameT = 0.07
			local frameD = WALL_T + 0.06
			MapUtils.makeBoxM(
				parent,
				name .. "_DoorFrameL" .. tostring(idx),
				oa,
				wallZ - frameD / 2,
				oa + frameT,
				wallZ + frameD / 2,
				baseY,
				op.h,
				SchoolPalette.Exterior.WoodFrame,
				SchoolPalette.Materials.Wood,
				false
			)
			MapUtils.makeBoxM(
				parent,
				name .. "_DoorFrameR" .. tostring(idx),
				ob - frameT,
				wallZ - frameD / 2,
				ob,
				wallZ + frameD / 2,
				baseY,
				op.h,
				SchoolPalette.Exterior.WoodFrame,
				SchoolPalette.Materials.Wood,
				false
			)
			MapUtils.makeBoxM(
				parent,
				name .. "_DoorFrameT" .. tostring(idx),
				oa,
				wallZ - frameD / 2,
				ob,
				wallZ + frameD / 2,
				baseY + op.h - frameT,
				frameT,
				SchoolPalette.Exterior.WoodFrame,
				SchoolPalette.Materials.Wood,
				false
			)
			if extraBoven > 0 then
				makeDoorBovenAlongX(
					parent,
					name .. "_DoorBoven" .. tostring(idx),
					wallZ,
					oa,
					ob,
					baseY + op.h,
					extraBoven
				)
			end
		elseif op.kind == "window" then
			if op.sill > 0.05 then
				makeWallAlongX(
					parent,
					name .. "_WinSill" .. tostring(idx),
					wallZ,
					oa,
					ob,
					baseY,
					op.sill,
					extPositiveZ,
					extColor,
					intColor,
					true
				)
			end
			local topY = baseY + op.sill + op.h
			if baseY + heightM - topY > 0.05 then
				makeWallAlongX(
					parent,
					name .. "_WinHead" .. tostring(idx),
					wallZ,
					oa,
					ob,
					topY,
					baseY + heightM - topY,
					extPositiveZ,
					extColor,
					intColor,
					false
				)
			end
			local winCenterX = (oa + ob) / 2
			local winCenterY = baseY + op.sill + op.h / 2
			local winCF = CFrame.new(winCenterX * STUDS, winCenterY * STUDS, wallZ * STUDS)
			MapUtils.makeWindow(parent, name .. "_Win" .. tostring(idx), winCF, ob - oa, op.h)
		end
		cursor = ob
	end

	if x2 - cursor > 0.05 then
		makeWallAlongX(
			parent,
			name .. "_End",
			wallZ,
			cursor,
			x2,
			baseY,
			heightM,
			extPositiveZ,
			extColor,
			intColor,
			true
		)
	end
end

-- Classroom partition wall along X with 2 wide wood-framed pass-through window openings
-- (matching 07_interior_kelas_sekat.jpg while keeping a solid center pier behind the South whiteboard)
local function makePartitionWallWithOpenings(
	parent: Instance,
	name: string,
	wallZ: number,
	x1: number,
	x2: number,
	baseY: number,
	heightM: number,
	wallColor: Color3
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local spanX = x2 - x1
	local cx = (x1 + x2) / 2
	-- Solid center pier (~2.60 m) holds South whiteboard + Garuda + Presiden + Wapres solidly;
	-- two wide wood-framed partition window openings flank it on West and East (clear of LemariKelas & WallClock)
	local centerPierHalf = 1.32
	local edgeMarginW = 1.02
	local edgeMarginE = 0.36
	local westA = math.max(x1 + 0.30, x1 + edgeMarginW)
	local westB = cx - centerPierHalf
	local eastA = cx + centerPierHalf + 0.42
	local eastB = x2 - edgeMarginE

	-- Guard if a narrower room ever called this
	if spanX < 5.2 or westB - westA < 0.9 or eastB - eastA < 0.9 then
		makeWallAlongX(
			model,
			"SolidFallback",
			wallZ,
			x1,
			x2,
			baseY,
			heightM,
			true,
			wallColor,
			wallColor,
			false
		)
		return
	end

	local sillH = 0.92
	local openTopH = math.min(heightM - 0.38, 2.58)
	local openH = openTopH - sillH
	local frameT = 0.09
	local frameD = WALL_T + 0.05
	local woodColor = SchoolPalette.Interior.PartitionWoodFrame
	local woodMat = SchoolPalette.Materials.Wood

	local openings = {
		{ a = westA, b = westB, tag = "W" },
		{ a = eastA, b = eastB, tag = "E" },
	}

	local cursor = x1
	for idx, op in ipairs(openings) do
		if op.a - cursor > 0.04 then
			makeWallAlongX(
				model,
				"Pier_" .. tostring(idx),
				wallZ,
				cursor,
				op.a,
				baseY,
				heightM,
				true,
				wallColor,
				wallColor,
				false
			)
		end

		-- Solid cream lower wall below sill
		makeWallAlongX(
			model,
			"SillWall_" .. op.tag,
			wallZ,
			op.a,
			op.b,
			baseY,
			sillH,
			true,
			wallColor,
			wallColor,
			false
		)

		-- Solid cream lintel wall above opening
		if heightM - openTopH > 0.04 then
			makeWallAlongX(
				model,
				"LintelWall_" .. op.tag,
				wallZ,
				op.a,
				op.b,
				baseY + openTopH,
				heightM - openTopH,
				true,
				wallColor,
				wallColor,
				false
			)
		end

		-- Chunky dark-brown wood partition frame around all 4 edges (07_interior_kelas_sekat.jpg)
		MapUtils.makeBoxM(
			model,
			"FrameL_" .. op.tag,
			op.a,
			wallZ - frameD / 2,
			op.a + frameT,
			wallZ + frameD / 2,
			baseY + sillH,
			openH,
			woodColor,
			woodMat,
			true
		)
		MapUtils.makeBoxM(
			model,
			"FrameR_" .. op.tag,
			op.b - frameT,
			wallZ - frameD / 2,
			op.b,
			wallZ + frameD / 2,
			baseY + sillH,
			openH,
			woodColor,
			woodMat,
			true
		)
		MapUtils.makeBoxM(
			model,
			"FrameTop_" .. op.tag,
			op.a,
			wallZ - frameD / 2,
			op.b,
			wallZ + frameD / 2,
			baseY + openTopH - frameT,
			frameT,
			woodColor,
			woodMat,
			true
		)
		MapUtils.makeBoxM(
			model,
			"FrameSill_" .. op.tag,
			op.a - 0.02,
			wallZ - (frameD + 0.04) / 2,
			op.b + 0.02,
			wallZ + (frameD + 0.04) / 2,
			baseY + sillH,
			frameT * 0.85,
			woodColor,
			woodMat,
			true
		)

		cursor = op.b
	end

	if x2 - cursor > 0.04 then
		makeWallAlongX(
			model,
			"Pier_End",
			wallZ,
			cursor,
			x2,
			baseY,
			heightM,
			true,
			wallColor,
			wallColor,
			false
		)
	end
end

-- Swung-open wood door leaf placed inside doorway so players walk straight in
local function makeOpenDoorLeaf(
	parent: Instance,
	name: string,
	hingePosM: Vector3,
	widthM: number,
	heightM: number,
	yawDeg: number
)
	local leafT = 0.06
	local hingeCF = CFrame.new(
		hingePosM.X * STUDS,
		(hingePosM.Y + heightM / 2) * STUDS,
		hingePosM.Z * STUDS
	) * CFrame.Angles(0, math.rad(yawDeg), 0)
	MapUtils.makePart(
		parent,
		name,
		Vector3.new(leafT * STUDS, (heightM - 0.04) * STUDS, (widthM - 0.06) * STUDS),
		hingeCF * CFrame.new(0, 0, (widthM / 2) * STUDS),
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.Wood,
		false
	)
end

-- Terrace column:
-- "white_green_stripe" = White shaft with vivid-green vertical stripes, black base collar & batik center accents
-- "vivid_lime" = Vivid lime column with black base collar (Mushola inner veranda, photos 000905 & 000914)
local function makeTerracePillar(
	parent: Instance,
	name: string,
	cxM: number,
	czM: number,
	baseYM: number,
	heightM: number,
	style: "white_green_stripe" | "vivid_lime"
)
	local colSize = 0.28
	local half = colSize / 2
	local mainColor = if style == "white_green_stripe"
		then SchoolPalette.Exterior.TerracePillarWhite
		else SchoolPalette.Exterior.VividLimeWall

	MapUtils.makeBoxM(
		parent,
		name,
		cxM - half,
		czM - half,
		cxM + half,
		czM + half,
		baseYM,
		heightM,
		mainColor,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Black base collar
	local baseHalf = 0.165
	MapUtils.makeBoxM(
		parent,
		name .. "_Collar",
		cxM - baseHalf,
		czM - baseHalf,
		cxM + baseHalf,
		czM + baseHalf,
		baseYM,
		0.26,
		SchoolPalette.Exterior.FenceBlackTrim,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- Top neck capital collar
	if heightM > 1.6 then
		local capCol = if style == "white_green_stripe"
			then SchoolPalette.Exterior.VividLimeWall
			else SchoolPalette.Exterior.VividLimeShade
		MapUtils.makeBoxM(
			parent,
			name .. "_Cap",
			cxM - 0.16,
			czM - 0.16,
			cxM + 0.16,
			czM + 0.16,
			baseYM + heightM - 0.12,
			0.12,
			capCol,
			SchoolPalette.Materials.Wall,
			false
		)
	end

	-- Vertical green stripe + subtle batik inlay on white-with-green-stripe terrace pillars
	if style == "white_green_stripe" and heightM > 1.8 then
		local panelBot = baseYM + 0.36
		local panelTop = baseYM + heightM - 0.24
		local panelH = panelTop - panelBot
		if panelH > 0.60 then
			-- Vivid green vertical stripe band on all 4 pillar faces
			local stripeOut = half + 0.008
			local stripeHalfW = 0.068
			MapUtils.makeBoxM(
				parent,
				name .. "_GreenStripeEW",
				cxM - stripeOut,
				czM - stripeHalfW,
				cxM + stripeOut,
				czM + stripeHalfW,
				panelBot,
				panelH,
				SchoolPalette.Exterior.PillarPatternStripe,
				SchoolPalette.Materials.Wall,
				false
			)
			MapUtils.makeBoxM(
				parent,
				name .. "_GreenStripeNS",
				cxM - stripeHalfW,
				czM - stripeOut,
				cxM + stripeHalfW,
				czM + stripeOut,
				panelBot,
				panelH,
				SchoolPalette.Exterior.PillarPatternStripe,
				SchoolPalette.Materials.Wall,
				false
			)

			-- Cream inner batik vertical ribbon inside the green stripe (strict offset, zero Z-fighting)
			local creamOut = half + 0.014
			local creamHalfW = 0.042
			MapUtils.makeBoxM(
				parent,
				name .. "_BatikCreamEW",
				cxM - creamOut,
				czM - creamHalfW,
				cxM + creamOut,
				czM + creamHalfW,
				panelBot + 0.06,
				panelH - 0.12,
				SchoolPalette.Exterior.BatikCream,
				SchoolPalette.Materials.Wall,
				false
			)
			MapUtils.makeBoxM(
				parent,
				name .. "_BatikCreamNS",
				cxM - creamHalfW,
				czM - creamOut,
				cxM + creamHalfW,
				czM + creamOut,
				panelBot + 0.06,
				panelH - 0.12,
				SchoolPalette.Exterior.BatikCream,
				SchoolPalette.Materials.Wall,
				false
			)

			-- Repeating geometric batik motif ticks along center strip
			local motifOut = half + 0.019
			local motifHalfW = 0.030
			local motifColors = {
				SchoolPalette.Exterior.BatikCharcoal,
				SchoolPalette.Exterior.BatikPink,
				SchoolPalette.Exterior.BatikBlue,
			}
			local motifCount = math.max(4, math.floor(panelH / 0.36))
			local stepH = (panelH - 0.20) / motifCount
			for m = 1, motifCount do
				local my = panelBot + 0.10 + (m - 0.5) * stepH
				local mCol = motifColors[((m - 1) % #motifColors) + 1]
				MapUtils.makeBoxM(
					parent,
					name .. "_MotifEW_" .. tostring(m),
					cxM - motifOut,
					czM - motifHalfW,
					cxM + motifOut,
					czM + motifHalfW,
					my - 0.048,
					0.096,
					mCol,
					SchoolPalette.Materials.Wall,
					false
				)
				MapUtils.makeBoxM(
					parent,
					name .. "_MotifNS_" .. tostring(m),
					cxM - motifHalfW,
					czM - motifOut,
					cxM + motifHalfW,
					czM + motifOut,
					my - 0.048,
					0.096,
					mCol,
					SchoolPalette.Materials.Wall,
					false
				)
			end
		end
	end
end

-- Crisp white eternit ceiling panels with brown wood grid battens (~1.05 m grid + perimeter crown)
-- Matches 06_interior_kelas_depan.jpg
local function makeCeilingWithGrid(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	ceilingYM: number
)
	local slabT = 0.08
	MapUtils.makeBoxM(
		parent,
		name,
		x1,
		z1,
		x2,
		z2,
		ceilingYM,
		slabT,
		SchoolPalette.Interior.CeilingEternitWhite,
		SchoolPalette.Materials.Ceiling,
		true
	)

	local battenW = 0.045
	local battenH = 0.028
	local battenY = ceilingYM - battenH
	local battenCol = SchoolPalette.Interior.CeilingEternitGrid
	local battenMat = SchoolPalette.Materials.Wood
	local gridStep = 1.05

	-- Perimeter crown wood battens along all 4 walls
	MapUtils.makeBoxM(
		parent,
		name .. "_CrownN",
		x1 + 0.06,
		z1 + 0.06,
		x2 - 0.06,
		z1 + 0.06 + battenW,
		battenY,
		battenH,
		battenCol,
		battenMat,
		false
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_CrownS",
		x1 + 0.06,
		z2 - 0.06 - battenW,
		x2 - 0.06,
		z2 - 0.06,
		battenY,
		battenH,
		battenCol,
		battenMat,
		false
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_CrownW",
		x1 + 0.06,
		z1 + 0.06,
		x1 + 0.06 + battenW,
		z2 - 0.06,
		battenY,
		battenH,
		battenCol,
		battenMat,
		false
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_CrownE",
		x2 - 0.06 - battenW,
		z1 + 0.06,
		x2 - 0.06,
		z2 - 0.06,
		battenY,
		battenH,
		battenCol,
		battenMat,
		false
	)

	-- Longitudinal & transverse brown wood eternit grid battens
	local x = x1 + gridStep
	local gx = 0
	while x < x2 - 0.25 do
		gx += 1
		MapUtils.makeBoxM(
			parent,
			name .. "_GridX_" .. tostring(gx),
			x - battenW / 2,
			z1 + 0.08,
			x + battenW / 2,
			z2 - 0.08,
			battenY,
			battenH,
			battenCol,
			battenMat,
			false
		)
		x += gridStep
	end

	local z = z1 + gridStep
	local gz = 0
	while z < z2 - 0.25 do
		gz += 1
		MapUtils.makeBoxM(
			parent,
			name .. "_GridZ_" .. tostring(gz),
			x1 + 0.08,
			z - battenW / 2,
			x2 - 0.08,
			z + battenW / 2,
			battenY,
			battenH,
			battenCol,
			battenMat,
			false
		)
		z += gridStep
	end
end

-- Clean hollow stepped 4-sided pyramid (tajug) or shallow hipped eave skirt
-- Zero overlapping corner wedges; tapers cleanly from outer (w0, d0) at baseYM to (w1, d1) at baseYM + heightM
local function makeHollowSteppedPyramid(
	parent: Instance,
	name: string,
	cxM: number,
	czM: number,
	w0: number,
	d0: number,
	w1: number,
	d1: number,
	baseYM: number,
	heightM: number,
	layers: number,
	bandT: number,
	color: Color3,
	material: Enum.Material
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local lh = heightM / layers
	for i = 1, layers do
		local t = (i - 1) / math.max(1, layers - 1)
		local w = w0 + (w1 - w0) * t
		local d = d0 + (d1 - d0) * t
		local y = baseYM + (i - 1) * lh
		local h = lh + 0.05
		local x1 = cxM - w / 2
		local x2 = cxM + w / 2
		local z1 = czM - d / 2
		local z2 = czM + d / 2
		local effBand = math.min(bandT, math.min(w, d) * 0.45)

		MapUtils.makeBoxM(
			model,
			"TierN_" .. tostring(i),
			x1,
			z1,
			x2,
			z1 + effBand,
			y,
			h,
			color,
			material,
			false
		)
		MapUtils.makeBoxM(
			model,
			"TierS_" .. tostring(i),
			x1,
			z2 - effBand,
			x2,
			z2,
			y,
			h,
			color,
			material,
			false
		)
		MapUtils.makeBoxM(
			model,
			"TierW_" .. tostring(i),
			x1,
			z1 + effBand,
			x1 + effBand,
			z2 - effBand,
			y,
			h,
			color,
			material,
			false
		)
		MapUtils.makeBoxM(
			model,
			"TierE_" .. tostring(i),
			x2 - effBand,
			z1 + effBand,
			x2,
			z2 - effBand,
			y,
			h,
			color,
			material,
			false
		)
	end

	return model
end

-- Build a single sub-wing of Sayap Barat rooms (without roof; ONE continuous roof spans the entire Sayap Barat!)
local function buildWestWingRooms(
	parent: Folder,
	wingName: string,
	denah: any,
	orderedIds: { string },
	partitionOpeningPairs: { [string]: boolean }
)
	local wingFolder = MapUtils.ensureFolder(parent, wingName)
	local firstZone = getZone(denah, orderedIds[1])
	local wallH = firstZone.height_m
	local extColor = SchoolPalette.Exterior.VividLimeWall

	for i, id in ipairs(orderedIds) do
		local z = getZone(denah, id)
		local zm = z.meters
		local roomElev = z.floor_elevation_m or DEFAULT_ELEV
		local frontWallX = zm.x_max - TERRACE_DEPTH_M
		local model = makeZoneModel(wingFolder, z)
		local intColor = if id == "ruang_guru"
			then SchoolPalette.Interior.OfficeWallCream
			else SchoolPalette.Interior.ClassroomWallPaleMint

		-- Dark charcoal elevated plinth (0 .. roomElev - SLAB_H)
		MapUtils.makeBoxM(
			model,
			"Plinth",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			0,
			roomElev - SLAB_H,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			true
		)
		-- Textured dark plinth facing strip along courtyard edge (photo 000858)
		MapUtils.makeBoxM(
			model,
			"PlinthFace",
			zm.x_max - 0.01,
			zm.z_min,
			zm.x_max + 0.018,
			zm.z_max,
			0.04,
			roomElev - SLAB_H - 0.08,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			ROOF_MATERIAL,
			false
		)

		-- Warm grey-cream ceramic floor with subtle grout grid (room + terrace)
		makeCeramicFloorWithGrout(
			model,
			"FloorCeramic",
			zm.x_min,
			zm.z_min,
			zm.x_max - 0.14,
			zm.z_max,
			roomElev,
			SchoolPalette.Interior.FloorCreamCeramic,
			1.0
		)

		-- Terrace edge concrete nosing stripe
		MapUtils.makeBoxM(
			model,
			"TerraceEdge",
			zm.x_max - 0.14,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			roomElev - SLAB_H,
			SLAB_H,
			SchoolPalette.Exterior.StairConcreteTread,
			SchoolPalette.Materials.Stair,
			true
		)

		-- East front wall (doorway with boven louvers + wide 3-leaf brown wood windows) & West back wall
		local doorZ = zm.center_z_m
		local isClassroom = z.category == "kelas"
		local eastWindows = {}
		local westWindows = {}
		if isClassroom then
			-- Poin 5: ALL 6 classroom doors on SOUTH-EAST side near front wall
			doorZ = zm.z_max - 1.35
			-- 2 clean wide East windows arranged evenly north of the SE doorway
			local winStart = zm.z_min + 1.0
			local winEnd = doorZ - 1.25
			local winSpan = winEnd - winStart
			local winW = math.min(1.55, winSpan * 0.42)
			table.insert(eastWindows, {
				centerZ = winStart + winSpan * 0.24,
				widthM = winW,
				sillM = 0.92,
				heightM = 1.42,
			})
			table.insert(eastWindows, {
				centerZ = winStart + winSpan * 0.76,
				widthM = winW,
				sillM = 0.92,
				heightM = 1.42,
			})
			table.insert(westWindows, {
				centerZ = zm.z_min + zm.depth_m * 0.30,
				widthM = 2.05,
				sillM = 0.92,
				heightM = 1.42,
			})
			table.insert(westWindows, {
				centerZ = zm.z_min + zm.depth_m * 0.72,
				widthM = 2.05,
				sillM = 0.92,
				heightM = 1.42,
			})
		elseif zm.depth_m >= 5.5 then
			doorZ = zm.z_min + zm.depth_m * 0.30
			table.insert(eastWindows, {
				centerZ = zm.z_min + zm.depth_m * 0.72,
				widthM = 2.25,
				sillM = 0.92,
				heightM = 1.42,
			})
			table.insert(westWindows, {
				centerZ = zm.z_min + zm.depth_m * 0.30,
				widthM = 2.05,
				sillM = 0.92,
				heightM = 1.42,
			})
			table.insert(westWindows, {
				centerZ = zm.z_min + zm.depth_m * 0.72,
				widthM = 2.05,
				sillM = 0.92,
				heightM = 1.42,
			})
		elseif zm.depth_m >= 4.0 then
			doorZ = zm.z_min + zm.depth_m * 0.36
			table.insert(eastWindows, {
				centerZ = zm.z_min + zm.depth_m * 0.74,
				widthM = 1.55,
				sillM = 0.92,
				heightM = 1.38,
			})
			table.insert(westWindows, {
				centerZ = zm.center_z_m,
				widthM = 1.95,
				sillM = 0.92,
				heightM = 1.38,
			})
		else
			doorZ = zm.center_z_m
			table.insert(westWindows, {
				centerZ = zm.center_z_m,
				widthM = 1.35,
				sillM = 1.20,
				heightM = 0.92,
			})
		end

		local doorWidth = if id == "ruang_guru" then 1.30 else DOOR_W
		makeWallAlongZWithOpenings(
			model,
			"EastWall",
			frontWallX,
			zm.z_min,
			zm.z_max,
			roomElev,
			wallH,
			true,
			extColor,
			intColor,
			doorZ,
			doorWidth,
			eastWindows,
			true
		)
		makeOpenDoorLeaf(
			model,
			"DoorLeaf",
			Vector3.new(frontWallX - 0.14, roomElev, doorZ - doorWidth / 2 + 0.05),
			doorWidth,
			DOOR_H,
			-78
		)

		makeWallAlongZWithOpenings(
			model,
			"WestWall",
			zm.x_min + HALF_WALL_T,
			zm.z_min,
			zm.z_max,
			roomElev,
			wallH,
			false,
			extColor,
			intColor,
			nil,
			nil,
			westWindows,
			false
		)

		-- Solid outer end walls on the first and last room of each sub-wing
		if i == 1 then
			makeWallAlongX(
				model,
				"NorthEndWall",
				zm.z_min + HALF_WALL_T,
				zm.x_min,
				frontWallX,
				roomElev,
				wallH,
				false,
				extColor,
				intColor,
				true
			)
		end
		if i == #orderedIds then
			makeWallAlongX(
				model,
				"SouthEndWall",
				zm.z_max - HALF_WALL_T,
				zm.x_min,
				frontWallX,
				roomElev,
				wallH,
				true,
				extColor,
				intColor,
				true
			)
		end

		-- Crisp white eternit ceiling panels with brown wood grid battens inside room + terrace soffit
		local ceilingY = roomElev + wallH - 0.08
		makeCeilingWithGrid(model, "Ceiling", zm.x_min, zm.z_min, frontWallX, zm.z_max, ceilingY)
		MapUtils.makeBoxM(
			model,
			"TerraceCeiling",
			frontWallX,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			ceilingY,
			0.08,
			SchoolPalette.Interior.CeilingEternitWhite,
			SchoolPalette.Materials.Ceiling,
			true
		)

		-- White-with-green-stripe terrace pillars with black base collars & batik accents
		local pillarX = zm.x_max - 0.16
		local pillarH = wallH - 0.08
		if i == 1 then
			makeTerracePillar(
				model,
				"Pillar_Start",
				pillarX,
				zm.z_min + 0.18,
				roomElev,
				pillarH,
				"white_green_stripe"
			)
		end
		-- Intermediate pillar on full classrooms (aligned with pier between East windows, clear of SE doorway & stairs)
		if zm.depth_m >= 6.0 then
			local midPillarZ = if isClassroom
				then ((zm.z_min + 1.0) + (doorZ - 1.25)) / 2
				else zm.z_min + zm.depth_m * 0.56
			makeTerracePillar(
				model,
				"Pillar_Mid",
				pillarX,
				midPillarZ,
				roomElev,
				pillarH,
				"white_green_stripe"
			)
		end
		makeTerracePillar(
			model,
			"Pillar_End",
			pillarX,
			zm.z_max - 0.18,
			roomElev,
			pillarH,
			"white_green_stripe"
		)

		-- 4-step concrete stairs with sloped side cheeks rising West onto terrace
		local stairWidth = if id == "ruang_guru" then 2.25 else 1.55
		local stairRun = 1.15
		makeStairsWithCheeks(
			model,
			"Stairs",
			Vector3.new(zm.x_max + stairRun, 0, doorZ),
			stairWidth,
			stairRun,
			roomElev,
			DEFAULT_STEPS,
			Vector3.new(-1, 0, 0)
		)

		-- Room plaque above door facing East (sits cleanly above door boven transom)
		local plaqueLabel = PLAQUE_TEXT[id] or z.label
		MapUtils.makeSign(
			model,
			"DoorPlaque",
			Vector3.new(0.06 * STUDS, 0.32 * STUDS, 1.38 * STUDS),
			CFrame.new(
				(frontWallX + 0.13) * STUDS,
				(roomElev + DOOR_H + BOVEN_H + 0.24) * STUDS,
				doorZ * STUDS
			),
			SchoolPalette.Exterior.SignBackground,
			SchoolPalette.Exterior.SignTextBlue,
			plaqueLabel,
			Enum.NormalId.Right
		)

		-- Shared North-South partition wall to next room:
		-- Between kelas_3/kelas_4 and kelas_4/kelas_5: 2 wide wood-framed partition window openings (07_interior_kelas_sekat.jpg)
		if i < #orderedIds then
			local nextId = orderedIds[i + 1]
			local pairKey = id .. "_" .. nextId
			if partitionOpeningPairs[pairKey] then
				makePartitionWallWithOpenings(
					wingFolder,
					"Partition_" .. pairKey,
					zm.z_max,
					zm.x_min + WALL_T,
					frontWallX - HALF_WALL_T,
					roomElev,
					wallH - 0.08,
					intColor
				)
			else
				local nextColor = if nextId == "ruang_guru"
					then SchoolPalette.Interior.OfficeWallCream
					else SchoolPalette.Interior.ClassroomWallPaleMint
				makeWallAlongX(
					wingFolder,
					"Partition_" .. pairKey,
					zm.z_max,
					zm.x_min + WALL_T,
					frontWallX - HALF_WALL_T,
					roomElev,
					wallH - 0.08,
					true,
					nextColor,
					intColor,
					false
				)
			end
		end
	end
end

-- Selasar Tengah: open passage underneath the ONE continuous Sayap Barat terracotta roof,
-- concrete ramp West to back corridor (Y = 0.45 m), and hanging East-facing "SD CIMPON BERCERMIN" banner (photo 000848)
local function buildSelasarTengah(parent: Folder, denah: any, wingEaveY: number)
	local z = getZone(denah, "selasar_tengah")
	local zm = z.meters
	local model = makeZoneModel(parent, z)
	local soffitY = wingEaveY - 0.08

	-- Ground-level concrete slab
	MapUtils.makeBoxM(
		model,
		"FloorConcrete",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		0,
		0.05,
		SchoolPalette.Courtyard.ParkingConcrete,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Sloped concrete ramp rising Westward from Y = 0.0 m up to back service corridor Y = 0.45 m
	local rampRun = 2.40
	local rampWidth = zm.depth_m - 0.48
	MapUtils.makeRamp(
		model,
		"BackRamp",
		Vector3.new(zm.x_min + rampRun, 0.0, zm.center_z_m),
		rampWidth,
		rampRun,
		0.45,
		Vector3.new(-1, 0, 0),
		SchoolPalette.Exterior.StairConcreteTread,
		SchoolPalette.Materials.Stair
	)

	-- Framing terrace pillars at corners rising cleanly to the continuous Sayap Barat soffit (zero gap!)
	local pxList = { zm.x_min + 0.18, zm.x_max - 0.16 }
	local pzList = { zm.z_min + 0.20, zm.z_max - 0.20 }
	for ix, px in ipairs(pxList) do
		for iz, pz in ipairs(pzList) do
			makeTerracePillar(
				model,
				"Pillar_" .. tostring(ix) .. "_" .. tostring(iz),
				px,
				pz,
				0,
				soffitY,
				if ix == 2 then "white_green_stripe" else "vivid_lime"
			)
		end
	end

	-- Continuous white eternit soffit under the unbroken terracotta gable roof (no flat protruding green deck!)
	MapUtils.makeBoxM(
		model,
		"SelasarCeiling",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		soffitY,
		0.08,
		SchoolPalette.Interior.CeilingEternitWhite,
		SchoolPalette.Materials.Ceiling,
		true
	)

	-- Hanging East-facing "SELAMAT DATANG / SD CIMPON / BERCERMIN" banner with blue & red accent bars (photo 000848)
	local boardX = zm.x_max - 0.18
	local boardW = math.min(3.55, zm.depth_m - 0.90)
	local boardH = 0.92
	local boardCenterY = 2.95
	local boardT = 0.10

	local board = MapUtils.makePart(
		model,
		"WelcomeBoard",
		Vector3.new(boardT * STUDS, boardH * STUDS, boardW * STUDS),
		CFrame.new(boardX * STUDS, boardCenterY * STUDS, zm.center_z_m * STUDS),
		SchoolPalette.Exterior.SignBackground,
		Enum.Material.SmoothPlastic,
		false
	)

	-- Horizontal blue & red border bars on East face (strict proud offsets, zero Z-fighting)
	local barX1 = boardX + boardT / 2
	local barX2 = barX1 + 0.018
	local barZ1 = zm.center_z_m - boardW / 2
	local barZ2 = zm.center_z_m + boardW / 2
	local boardTopY = boardCenterY + boardH / 2
	local boardBotY = boardCenterY - boardH / 2

	MapUtils.makeBoxM(
		model,
		"BoardTopBarBlue",
		barX1,
		barZ1,
		barX2,
		barZ2,
		boardTopY - 0.08,
		0.08,
		SchoolPalette.Exterior.SignTextBlue,
		SchoolPalette.Materials.Wall,
		false
	)
	MapUtils.makeBoxM(
		model,
		"BoardTopBarRed",
		barX1,
		barZ1,
		barX2,
		barZ2,
		boardTopY - 0.13,
		0.05,
		SchoolPalette.Courtyard.FlagRed,
		SchoolPalette.Materials.Wall,
		false
	)
	MapUtils.makeBoxM(
		model,
		"BoardBotBarRed",
		barX1,
		barZ1,
		barX2,
		barZ2,
		boardBotY + 0.08,
		0.05,
		SchoolPalette.Courtyard.FlagRed,
		SchoolPalette.Materials.Wall,
		false
	)
	MapUtils.makeBoxM(
		model,
		"BoardBotBarBlue",
		barX1,
		barZ1,
		barX2,
		barZ2,
		boardBotY,
		0.08,
		SchoolPalette.Exterior.SignTextBlue,
		SchoolPalette.Materials.Wall,
		false
	)

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Right
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 42
	gui.AlwaysOnTop = false
	gui.Parent = board

	local holder = Instance.new("Frame")
	holder.Size = UDim2.fromScale(0.92, 0.68)
	holder.Position = UDim2.fromScale(0.04, 0.16)
	holder.BackgroundTransparency = 1
	holder.Parent = gui

	local lines = {
		{
			text = "SELAMAT DATANG",
			posY = 0.0,
			sizeY = 0.28,
			color = SchoolPalette.Courtyard.FlagRed,
			font = Enum.Font.GothamBold,
		},
		{
			text = "SD CIMPON",
			posY = 0.27,
			sizeY = 0.28,
			color = SchoolPalette.Exterior.SignTextBlue,
			font = Enum.Font.GothamBold,
		},
		{
			text = "BERCERMIN",
			posY = 0.54,
			sizeY = 0.46,
			color = SchoolPalette.Exterior.SignTextBlue,
			font = Enum.Font.GothamBlack,
		},
	}
	for idx, line in ipairs(lines) do
		local lbl = Instance.new("TextLabel")
		lbl.Name = "Line_" .. tostring(idx)
		lbl.Size = UDim2.fromScale(1, line.sizeY)
		lbl.Position = UDim2.fromScale(0, line.posY)
		lbl.BackgroundTransparency = 1
		lbl.Text = line.text
		lbl.TextColor3 = line.color
		lbl.TextScaled = true
		lbl.Font = line.font
		lbl.Parent = holder
	end

	-- Two steel hanger rods suspending banner from continuous eave header
	local rodOffset = boardW * 0.36
	for _, dz in ipairs({ -rodOffset, rodOffset }) do
		MapUtils.makeBoxM(
			model,
			"BoardRod",
			boardX - 0.03,
			zm.center_z_m + dz - 0.03,
			boardX + 0.03,
			zm.center_z_m + dz + 0.03,
			boardTopY,
			soffitY - boardTopY + 0.02,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Iron,
			false
		)
	end

	-- Large, high-contrast architectural "MADE BY ADE7" plaque #2 on East courtyard header/fascia
	-- Positioned cleanly above WelcomeBoard (which ends at Y = 3.41 m) with zero overlap
	local creditW = 3.20
	local creditH = 0.70
	local creditY = 3.96
	local creditX = zm.x_max + 0.12
	local creditT = 0.08
	local creditFramePad = 0.06

	MapUtils.makeBoxM(
		model,
		"CreatorPlaqueFrame",
		creditX - creditT / 2 - 0.02,
		zm.center_z_m - creditW / 2 - creditFramePad,
		creditX + creditT / 2 - 0.01,
		zm.center_z_m + creditW / 2 + creditFramePad,
		creditY - creditH / 2 - creditFramePad,
		creditH + creditFramePad * 2,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Iron,
		false
	)
	local creatorPlaque = MapUtils.makeSign(
		model,
		"CreatorPlaqueADE7",
		Vector3.new(creditT * STUDS, creditH * STUDS, creditW * STUDS),
		CFrame.new(creditX * STUDS, creditY * STUDS, zm.center_z_m * STUDS),
		SchoolPalette.Exterior.SignTextBlue,
		SchoolPalette.Exterior.SignBackground,
		Config.CREATOR_CREDIT,
		Enum.NormalId.Right,
		Enum.Font.GothamBlack
	)
	applySignImage(
		creatorPlaque,
		Enum.NormalId.Right,
		AssetIds.BannersDanPapan.mural_made_by_ade7,
		Color3.fromRGB(198, 227, 204)
	)
	-- Steel mount brackets attaching plaque firmly behind it to the eave header beam
	for _, dz in ipairs({ -creditW * 0.34, creditW * 0.34 }) do
		MapUtils.makeBoxM(
			model,
			"CreatorPlaqueBracket",
			zm.x_max - 0.12,
			zm.center_z_m + dz - 0.04,
			creditX - creditT / 2,
			zm.center_z_m + dz + 0.04,
			creditY - 0.10,
			0.16,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Iron,
			false
		)
	end
end

-- Unified Sayap Barat builder: Utara + Selasar Tengah + Selatan under ONE continuous terracotta pitched roof!
local function buildSayapBarat(parent: Folder, denah: any)
	local northIds = { "ruang_alat_olahraga", "kelas_3", "kelas_4", "kelas_5" }
	local southIds = { "ruang_guru", "kelas_6", "kelas_2", "kelas_1" }

	local firstZone = getZone(denah, northIds[1])
	local lastZone = getZone(denah, southIds[#southIds])
	local xMin = firstZone.meters.x_min
	local xMax = firstZone.meters.x_max
	local zStart = firstZone.meters.z_min
	local zEnd = lastZone.meters.z_max
	local elev = firstZone.floor_elevation_m or DEFAULT_ELEV
	local wallH = firstZone.height_m
	local eaveY = elev + wallH

	-- Build rooms with 2 wide wood-framed partition window openings between kelas_3/4 and kelas_4/5
	buildWestWingRooms(parent, "SayapBaratUtara", denah, northIds, {
		kelas_3_kelas_4 = true,
		kelas_4_kelas_5 = true,
	})
	buildWestWingRooms(parent, "SayapBaratSelatan", denah, southIds, {})
	buildSelasarTengah(parent, denah, eaveY)

	-- ONE continuous uninterrupted terracotta pitched gable roof spanning ruang_alat_olahraga.z_min -> kelas_1.z_max
	local roofFolder = MapUtils.ensureFolder(parent, "SayapBaratRoof")
	local pitchH = 2.15
	makeDetailedGableRoof(
		roofFolder,
		"SayapBarat_ContinuousRoof",
		xMin,
		zStart,
		xMax,
		zEnd,
		eaveY,
		pitchH,
		0.50,
		true,
		SchoolPalette.Exterior.RoofTerracotta,
		SchoolPalette.Exterior.RoofTerracottaRidge
	)
	-- Only TWO outer gable end triangles (far North & far South) — zero protruding green gable over selasar_tengah!
	addGableEnds(
		roofFolder,
		"SayapBarat_GableEnds",
		xMin,
		zStart,
		xMax,
		zEnd,
		eaveY,
		pitchH,
		true,
		SchoolPalette.Exterior.VividLimeWall,
		SchoolPalette.Materials.Wall
	)
	-- Continuous vivid-lime East eave header beam spanning cleanly across all rooms + selasar_tengah
	MapUtils.makeBoxM(
		roofFolder,
		"SayapBarat_HeaderEast",
		xMax - 0.26,
		zStart,
		xMax,
		zEnd,
		eaveY - 0.22,
		0.22,
		SchoolPalette.Exterior.VividLimeShade,
		SchoolPalette.Materials.Wall,
		false
	)

	-- Lightweight rain-gutter, fascia drip trim, and corner downspouts along Sayap Barat eaves (29 parts, no collide/shadow)
	local gutterOverhang = 0.50
	local gZ1 = zStart - gutterOverhang
	local gZ2 = zEnd + gutterOverhang
	local gMidZ = (gZ1 + gZ2) / 2
	local gLenZ = gZ2 - gZ1
	local gutterX = xMax + gutterOverhang + 0.09
	local gutterY = eaveY - 0.15
	local gutterD = 0.15
	local pvcCol = SchoolPalette.Exterior.PvcWhite
	local pvcMat = SchoolPalette.Materials.Wall
	local bracketCol = SchoolPalette.Exterior.DarkCharcoalPlinth
	local bracketMat = SchoolPalette.Materials.Iron
	local fasciaTrimCol = SchoolPalette.Exterior.WoodFrame
	local fasciaTrimMat = SchoolPalette.Materials.Wood

	local function noShadow(p: BasePart): BasePart
		p.CastShadow = false
		return p
	end

	local gutterFolder = MapUtils.ensureFolder(roofFolder, "SayapBaratGutterTrim")

	-- East horizontal PVC rain gutter + drip fascia lip + end caps
	noShadow(
		makeCylinderM(
			gutterFolder,
			"GutterEast",
			Vector3.new(gutterX, gutterY, gMidZ),
			gLenZ,
			gutterD,
			CFrame.Angles(0, math.rad(90), 0),
			pvcCol,
			pvcMat,
			false
		)
	)
	noShadow(
		MapUtils.makeBoxM(
			gutterFolder,
			"FasciaDripLipEast",
			xMax + gutterOverhang + 0.02,
			gZ1,
			xMax + gutterOverhang + 0.13,
			gZ2,
			eaveY - 0.06,
			0.05,
			fasciaTrimCol,
			fasciaTrimMat,
			false
		)
	)
	for _, cap in ipairs({ { tag = "N", z = gZ1 }, { tag = "S", z = gZ2 } }) do
		noShadow(
			MapUtils.makeBoxM(
				gutterFolder,
				"GutterCapEast_" .. cap.tag,
				gutterX - gutterD / 2,
				cap.z - 0.02,
				gutterX + gutterD / 2,
				cap.z + 0.02,
				gutterY - gutterD / 2,
				gutterD,
				pvcCol,
				pvcMat,
				false
			)
		)
	end

	-- 8 evenly spaced gutter hanger brackets tying gutter to East fascia
	local bracketCount = 8
	for b = 1, bracketCount do
		local bz = gZ1 + (b - 0.5) * (gLenZ / bracketCount)
		noShadow(
			MapUtils.makeBoxM(
				gutterFolder,
				"GutterBracket_" .. tostring(b),
				xMax + gutterOverhang + 0.02,
				bz - 0.025,
				gutterX + gutterD / 2 + 0.01,
				bz + 0.025,
				gutterY - gutterD / 2 - 0.015,
				gutterD + 0.03,
				bracketCol,
				bracketMat,
				false
			)
		)
	end

	-- Subtle West eave bottom drip trim rail
	noShadow(
		MapUtils.makeBoxM(
			gutterFolder,
			"FasciaDripRailWest",
			xMin - gutterOverhang - 0.06,
			gZ1,
			xMin - gutterOverhang + 0.02,
			gZ2,
			eaveY - 0.22,
			0.05,
			fasciaTrimCol,
			fasciaTrimMat,
			false
		)
	)

	-- Two corner downspouts tucked just outside North & South gable faces (clear of doors, signs, stairs, seats)
	local pipeX = xMax - 0.16
	local pipeD = 0.11
	for _, endSpec in ipairs({
		{ tag = "North", z = zStart - 0.08 },
		{ tag = "South", z = zEnd + 0.08 },
	}) do
		local dz = endSpec.z
		local armLen = gutterX - pipeX
		local armY = gutterY - 0.04
		local downBaseY = 0.08
		local downH = armY - downBaseY

		local elbowTop = noShadow(
			MapUtils.makePart(
				gutterFolder,
				"DownspoutElbowTop_" .. endSpec.tag,
				Vector3.new(
					(gutterD + 0.02) * STUDS,
					(gutterD + 0.02) * STUDS,
					(gutterD + 0.02) * STUDS
				),
				CFrame.new(gutterX * STUDS, gutterY * STUDS, dz * STUDS),
				pvcCol,
				pvcMat,
				false
			)
		)
		elbowTop.Shape = Enum.PartType.Ball

		noShadow(
			makeCylinderM(
				gutterFolder,
				"DownspoutArm_" .. endSpec.tag,
				Vector3.new((gutterX + pipeX) / 2, armY, dz),
				armLen,
				pipeD,
				CFrame.new(),
				pvcCol,
				pvcMat,
				false
			)
		)

		local elbowIn = noShadow(
			MapUtils.makePart(
				gutterFolder,
				"DownspoutElbowIn_" .. endSpec.tag,
				Vector3.new(
					(pipeD + 0.02) * STUDS,
					(pipeD + 0.02) * STUDS,
					(pipeD + 0.02) * STUDS
				),
				CFrame.new(pipeX * STUDS, armY * STUDS, dz * STUDS),
				pvcCol,
				pvcMat,
				false
			)
		)
		elbowIn.Shape = Enum.PartType.Ball

		noShadow(
			makeCylinderM(
				gutterFolder,
				"DownspoutPipe_" .. endSpec.tag,
				Vector3.new(pipeX, downBaseY + downH / 2, dz),
				downH,
				pipeD,
				CFrame.Angles(0, 0, math.rad(90)),
				pvcCol,
				pvcMat,
				false
			)
		)

		for sIdx, sy in ipairs({ elev + 0.90, elev + 2.35 }) do
			noShadow(
				MapUtils.makeBoxM(
					gutterFolder,
					"DownspoutStrap_" .. endSpec.tag .. "_" .. tostring(sIdx),
					pipeX - pipeD / 2 - 0.02,
					dz - pipeD / 2 - 0.02,
					pipeX + pipeD / 2 + 0.02,
					dz + pipeD / 2 + 0.02,
					sy - 0.03,
					0.06,
					bracketCol,
					bracketMat,
					false
				)
			)
		end

		local elbowBot = noShadow(
			MapUtils.makePart(
				gutterFolder,
				"DownspoutElbowBot_" .. endSpec.tag,
				Vector3.new(
					(pipeD + 0.02) * STUDS,
					(pipeD + 0.02) * STUDS,
					(pipeD + 0.02) * STUDS
				),
				CFrame.new(pipeX * STUDS, downBaseY * STUDS, dz * STUDS),
				pvcCol,
				pvcMat,
				false
			)
		)
		elbowBot.Shape = Enum.PartType.Ball

		noShadow(
			makeCylinderM(
				gutterFolder,
				"DownspoutSpout_" .. endSpec.tag,
				Vector3.new(pipeX + 0.11, downBaseY, dz),
				0.22,
				pipeD,
				CFrame.new(),
				pvcCol,
				pvcMat,
				false
			)
		)
	end
end

-- Back service wing (v6: 6.50 m deep, floor_elevation_m = 0.45 m):
-- - Dapur: solid closed West, North & East walls (NO West back door); entered strictly via North doorway from Kantin.
-- - Kantin: NO East wall (open-front directly onto Selasar Tengah ramp), NO West back door,
--   North doorway into Dapur, South open passage into the 2.30 m East hallway beside UKS.
-- - UKS: directly South of Kantin, solid West exterior wall, East door + glass window + "UKS" red-cross signboard
--   facing East into the open 2.30 m hallway leading South to Toilet / WC.
-- - Toilet / WC: 8 compact stalls (4 Putra + 4 Putri) on West side (2.00 m deep) with solid closed West exterior wall,
--   ALL doors & group header signs facing EAST into the open 4.50 m North-South hallway.
local function buildBackArea(parent: Folder, denah: any)
	local backFolder = MapUtils.ensureFolder(parent, "AreaBelakang")
	local extColor = SchoolPalette.Exterior.VividLimeWall
	local intColor = SchoolPalette.Interior.ClassroomWallPaleMint
	local uksWallColor = Color3.fromRGB(236, 245, 240)
	local redCrossColor = Color3.fromRGB(210, 38, 38)

	local dapurZone = getZone(denah, "dapur")
	local kantinZone = getZone(denah, "kantin")
	local uksZone = getZone(denah, "uks")
	local toiletZone = getZone(denah, "toilet_belakang")

	local wingMinX = dapurZone.meters.x_min
	local wingMaxX = kantinZone.meters.x_max
	local wingCenterX = (wingMinX + wingMaxX) / 2
	local wingWidth = wingMaxX - wingMinX
	local wingMinZ = dapurZone.meters.z_min
	local wingMaxZ = toiletZone.meters.z_max
	local wingElev = dapurZone.floor_elevation_m or 0.45
	local wingH = dapurZone.height_m

	-- DAPUR
	do
		local z = dapurZone
		local zm = z.meters
		local elev = z.floor_elevation_m or 0.45
		local h = z.height_m
		local model = makeZoneModel(backFolder, z)

		MapUtils.makeBoxM(
			model,
			"Plinth",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			0,
			elev - SLAB_H,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			true
		)
		makeCeramicFloorWithGrout(
			model,
			"Floor",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			elev,
			SchoolPalette.Interior.FloorCreamCeramic,
			1.0
		)

		-- Solid closed West exterior wall (NO West back door)
		makeWallAlongZ(
			model,
			"WestWall",
			zm.x_min + HALF_WALL_T,
			zm.z_min,
			zm.z_max,
			elev,
			h,
			false,
			extColor,
			intColor,
			true
		)
		-- Solid closed North exterior wall with small high ventilation window (no exterior door)
		makeWallAlongXWithOpenings(
			model,
			"NorthWall",
			zm.z_min + HALF_WALL_T,
			zm.x_min,
			zm.x_max,
			elev,
			h,
			false,
			extColor,
			intColor,
			nil,
			nil,
			{ { centerX = zm.center_x_m, widthM = 1.40, sillM = 1.65, heightM = 0.65 } },
			false
		)
		-- Solid closed East exterior wall with small high ventilation window (no exterior door)
		makeWallAlongZWithOpenings(
			model,
			"EastWall",
			zm.x_max - HALF_WALL_T,
			zm.z_min,
			zm.z_max,
			elev,
			h,
			true,
			extColor,
			intColor,
			nil,
			nil,
			{ { centerZ = zm.center_z_m, widthM = 1.15, sillM = 1.65, heightM = 0.65 } },
			false
		)
		makeCeilingWithGrid(
			model,
			"Ceiling",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			elev + h - 0.08
		)

		-- Sign above the South interior doorway facing into Kantin
		MapUtils.makeSign(
			model,
			"SignDapur",
			Vector3.new(1.20 * STUDS, 0.32 * STUDS, 0.06 * STUDS),
			CFrame.new(
				zm.center_x_m * STUDS,
				(elev + DOOR_H + 0.24) * STUDS,
				(zm.z_max + 0.13) * STUDS
			),
			SchoolPalette.Exterior.SignBackground,
			SchoolPalette.Exterior.SignTextBlue,
			"DAPUR",
			Enum.NormalId.Back
		)
	end

	-- KANTIN
	do
		local z = kantinZone
		local zm = z.meters
		local elev = z.floor_elevation_m or 0.45
		local h = z.height_m
		local model = makeZoneModel(backFolder, z)

		MapUtils.makeBoxM(
			model,
			"Plinth",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			0,
			elev - SLAB_H,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			true
		)
		makeCeramicFloorWithGrout(
			model,
			"Floor",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			elev,
			SchoolPalette.Interior.FloorCreamCeramic,
			1.0
		)

		-- Shared North wall with Dapur: doorway entering Dapur directly from Kantin
		makeWallAlongXWithOpenings(
			model,
			"NorthSharedWall",
			zm.z_min,
			zm.x_min,
			zm.x_max,
			elev,
			h,
			false,
			intColor,
			intColor,
			zm.center_x_m,
			1.15,
			{},
			false
		)
		makeOpenDoorLeaf(
			model,
			"DapurDoorLeaf",
			Vector3.new(zm.center_x_m - 0.54, elev, zm.z_min - 0.12),
			1.10,
			DOOR_H,
			-12
		)

		-- Solid closed West exterior wall (NO West back door!)
		makeWallAlongZ(
			model,
			"WestWall",
			zm.x_min + HALF_WALL_T,
			zm.z_min,
			zm.z_max,
			elev,
			h,
			false,
			extColor,
			intColor,
			true
		)

		-- NO East wall! Open-front directly onto the back of Selasar Tengah ramp.
		-- Corner support posts & East header beam carry the ceiling/roof cleanly.
		for idx, pz in ipairs({ zm.z_min + 0.14, zm.z_max - 0.14 }) do
			makeTerracePillar(
				model,
				"EastOpenPost_" .. tostring(idx),
				zm.x_max - 0.16,
				pz,
				elev,
				h - 0.08,
				"vivid_lime"
			)
		end
		MapUtils.makeBoxM(
			model,
			"EastOpenHeader",
			zm.x_max - 0.28,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			elev + h - 0.26,
			0.26,
			SchoolPalette.Exterior.VividLimeShade,
			SchoolPalette.Materials.Wall,
			false
		)

		-- South open passage/archway into the 2.30 m East hallway beside UKS
		-- (West side x_min .. uksZone.x_max is closed by uks.NorthWall)
		MapUtils.makeBoxM(
			model,
			"SouthArchHeader",
			uksZone.meters.x_max,
			zm.z_max - 0.16,
			zm.x_max,
			zm.z_max,
			elev + h - 0.26,
			0.26,
			SchoolPalette.Exterior.VividLimeShade,
			SchoolPalette.Materials.Wall,
			false
		)

		makeCeilingWithGrid(
			model,
			"Ceiling",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			elev + h - 0.08
		)

		MapUtils.makeSign(
			model,
			"SignEast",
			Vector3.new(0.06 * STUDS, 0.38 * STUDS, 2.25 * STUDS),
			CFrame.new((zm.x_max + 0.04) * STUDS, (elev + h - 0.13) * STUDS, zm.center_z_m * STUDS),
			SchoolPalette.Exterior.SignBackground,
			SchoolPalette.Exterior.SignTextBlue,
			"KANTIN SEKOLAH",
			Enum.NormalId.Right
		)
	end

	-- UKS (Unit Kesehatan Sekolah) — directly South of Kantin, open 2.30 m hallway on East side
	do
		local z = uksZone
		local zm = z.meters
		local elev = z.floor_elevation_m or 0.45
		local h = z.height_m
		local model = makeZoneModel(backFolder, z)
		local frontWallX = zm.x_max - HALF_WALL_T

		-- Seamless plinth & ceramic floor across UKS + the 2.30 m East hallway (x = zm.x_min .. wingMaxX)
		MapUtils.makeBoxM(
			model,
			"Plinth",
			zm.x_min,
			zm.z_min,
			wingMaxX,
			zm.z_max,
			0,
			elev - SLAB_H,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			true
		)
		makeCeramicFloorWithGrout(
			model,
			"Floor",
			zm.x_min,
			zm.z_min,
			wingMaxX,
			zm.z_max,
			elev,
			SchoolPalette.Interior.FloorCreamCeramic,
			1.0
		)

		-- Solid closed West exterior wall (NO back exit!)
		makeWallAlongZ(
			model,
			"WestWall",
			zm.x_min + HALF_WALL_T,
			zm.z_min,
			zm.z_max,
			elev,
			h,
			false,
			extColor,
			uksWallColor,
			true
		)
		-- Shared North partition wall with Kantin (solid for patient privacy)
		makeWallAlongX(
			model,
			"NorthWall",
			zm.z_min,
			zm.x_min,
			zm.x_max,
			elev,
			h,
			false,
			intColor,
			uksWallColor,
			false
		)
		-- Shared South wall with Toilet / WC (covers stalls + side facing the 4.50 m toilet hallway)
		makeWallAlongX(
			model,
			"SouthWall",
			zm.z_max,
			zm.x_min,
			zm.x_max,
			elev,
			h,
			true,
			extColor,
			uksWallColor,
			true
		)

		-- East wall facing the open 2.30 m hallway: doorway + small glass window
		local doorZ = zm.z_min + 2.05
		local doorW = DOOR_W
		makeWallAlongZWithOpenings(
			model,
			"EastWall",
			frontWallX,
			zm.z_min,
			zm.z_max,
			elev,
			h,
			true,
			extColor,
			uksWallColor,
			doorZ,
			doorW,
			{
				{
					centerZ = zm.z_min + 4.55,
					widthM = 1.25,
					sillM = 1.05,
					heightM = 1.05,
				},
			},
			false
		)
		makeOpenDoorLeaf(
			model,
			"DoorLeaf",
			Vector3.new(frontWallX - 0.12, elev, doorZ - doorW / 2 + 0.05),
			doorW,
			DOOR_H,
			-78
		)

		-- Crisp "UKS" + red-cross signboard above East doorway
		local signY = elev + DOOR_H + 0.28
		local signX = frontWallX + 0.12
		-- White square plate with bold 3D red cross emblem (North side of signboard)
		MapUtils.makeBoxM(
			model,
			"UksCrossBadge",
			signX - 0.03,
			doorZ - 0.64,
			signX + 0.03,
			doorZ - 0.28,
			signY - 0.18,
			0.36,
			SchoolPalette.Exterior.SignBackground,
			SchoolPalette.Materials.Wall,
			false
		)
		MapUtils.makeBoxM(
			model,
			"UksCrossVert",
			signX + 0.03,
			doorZ - 0.495,
			signX + 0.044,
			doorZ - 0.425,
			signY - 0.12,
			0.24,
			redCrossColor,
			SchoolPalette.Materials.Wall,
			false
		)
		MapUtils.makeBoxM(
			model,
			"UksCrossHoriz",
			signX + 0.03,
			doorZ - 0.58,
			signX + 0.044,
			doorZ - 0.34,
			signY - 0.035,
			0.07,
			redCrossColor,
			SchoolPalette.Materials.Wall,
			false
		)
		-- Crisp "UKS" text signboard next to the red-cross emblem
		MapUtils.makeSign(
			model,
			"SignUks",
			Vector3.new(0.06 * STUDS, 0.36 * STUDS, 0.88 * STUDS),
			CFrame.new(signX * STUDS, signY * STUDS, (doorZ + 0.20) * STUDS),
			SchoolPalette.Exterior.SignBackground,
			redCrossColor,
			"UKS",
			Enum.NormalId.Right,
			Enum.Font.GothamBlack
		)

		-- East colonnade support post & header beam along hallway edge
		MapUtils.makeBoxM(
			model,
			"HallPost_Mid",
			wingMaxX - 0.24,
			zm.center_z_m - 0.08,
			wingMaxX - 0.08,
			zm.center_z_m + 0.08,
			elev,
			h - 0.08,
			SchoolPalette.Exterior.VividLimeWall,
			SchoolPalette.Materials.Wall,
			true
		)
		MapUtils.makeBoxM(
			model,
			"EastHallHeader",
			wingMaxX - 0.28,
			zm.z_min,
			wingMaxX,
			zm.z_max,
			elev + h - 0.26,
			0.26,
			SchoolPalette.Exterior.VividLimeShade,
			SchoolPalette.Materials.Wall,
			false
		)

		-- Seamless eternit ceiling across UKS + 2.30 m East hallway
		makeCeilingWithGrid(
			model,
			"Ceiling",
			zm.x_min,
			zm.z_min,
			wingMaxX,
			zm.z_max,
			elev + h - 0.08
		)
	end

	-- TOILET / WC (8 compact stalls 2.00 m deep on West side: 4 Putra + 4 Putri,
	-- ALL doors facing EAST into the wide open 4.50 m hallway)
	do
		local z = toiletZone
		local zm = z.meters
		local elev = z.floor_elevation_m or 0.45
		local h = z.height_m
		local model = makeZoneModel(backFolder, z)
		local frontWallX = zm.x_min + TOILET_STALL_DEPTH_M

		MapUtils.makeBoxM(
			model,
			"Plinth",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			0,
			elev - SLAB_H,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			true
		)
		makeCeramicFloorWithGrout(
			model,
			"Floor",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			elev,
			SchoolPalette.Interior.FloorCreamCeramic,
			1.0
		)

		-- Solid closed West exterior wall (NO West entrance!)
		makeWallAlongZ(
			model,
			"WestWall",
			zm.x_min + HALF_WALL_T,
			zm.z_min,
			zm.z_max,
			elev,
			h,
			false,
			extColor,
			intColor,
			true
		)
		-- North side of stalls is closed cleanly by uks.SouthWall (zero Z-fighting).
		-- South wall encloses the stalls while leaving the 4.50 m East hallway open at the South end.
		makeWallAlongX(
			model,
			"SouthWall",
			zm.z_max - HALF_WALL_T,
			zm.x_min,
			frontWallX,
			elev,
			h,
			true,
			extColor,
			intColor,
			true
		)

		local cubicleCount = 8
		local cubLen = zm.depth_m / cubicleCount
		for c = 1, cubicleCount do
			local cz1 = zm.z_min + (c - 1) * cubLen
			local cz2 = cz1 + cubLen
			local doorZ = (cz1 + cz2) / 2
			local doorW = 0.85

			-- Stall front wall faces EAST (+X) into the wide open 4.50 m North-South hallway
			makeWallAlongZWithOpenings(
				model,
				"CubicleFront_" .. tostring(c),
				frontWallX,
				cz1,
				cz2,
				elev,
				h,
				true,
				extColor,
				intColor,
				doorZ,
				doorW,
				{},
				false
			)
			-- Door leaf hinged inward (West side of stall wall) so hallway stays completely clear
			makeOpenDoorLeaf(
				model,
				"CubicleDoor_" .. tostring(c),
				Vector3.new(frontWallX - 0.12, elev, doorZ - doorW / 2 + 0.04),
				doorW,
				DOOR_H - 0.10,
				-72
			)
			if c < cubicleCount then
				makeWallAlongX(
					model,
					"CubicleDiv_" .. tostring(c),
					cz2,
					zm.x_min + WALL_T,
					frontWallX - HALF_WALL_T,
					elev,
					h,
					true,
					intColor,
					intColor,
					false
				)
			end
			-- Clean colonnade support posts along East edge of hallway every 2 stalls
			if c % 2 == 1 then
				MapUtils.makeBoxM(
					model,
					"WalkPost_" .. tostring(c),
					zm.x_max - 0.24,
					cz1 + 0.08,
					zm.x_max - 0.08,
					cz1 + 0.24,
					elev,
					h,
					SchoolPalette.Exterior.VividLimeWall,
					SchoolPalette.Materials.Wall,
					true
				)
			end
		end
		MapUtils.makeBoxM(
			model,
			"WalkPost_End",
			zm.x_max - 0.24,
			zm.z_max - 0.24,
			zm.x_max - 0.08,
			zm.z_max - 0.08,
			elev,
			h,
			SchoolPalette.Exterior.VividLimeWall,
			SchoolPalette.Materials.Wall,
			true
		)

		-- Visual divider fin between Putra (stalls 1-4) and Putri (stalls 5-8)
		local groupMidZ = zm.center_z_m
		MapUtils.makeBoxM(
			model,
			"GenderDividerFin",
			frontWallX,
			groupMidZ - 0.07,
			frontWallX + 0.18,
			groupMidZ + 0.07,
			elev,
			h - 0.08,
			SchoolPalette.Exterior.VividLimeShade,
			SchoolPalette.Materials.Wall,
			false
		)

		-- Clean eternit ceiling spanning stalls + open 4.50 m East hallway
		makeCeilingWithGrid(
			model,
			"Ceiling",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			elev + h - 0.08
		)

		-- Putra (North 4 stalls) & Putri (South 4 stalls) header signs facing EAST into the hallway
		MapUtils.makeSign(
			model,
			"SignPutra",
			Vector3.new(0.06 * STUDS, 0.34 * STUDS, 2.35 * STUDS),
			CFrame.new(
				(frontWallX + 0.12) * STUDS,
				(elev + DOOR_H + 0.30) * STUDS,
				(zm.z_min + zm.depth_m * 0.25) * STUDS
			),
			SchoolPalette.Exterior.SignBackground,
			Color3.fromRGB(28, 86, 168),
			"TOILET PUTRA (L)",
			Enum.NormalId.Right
		)
		MapUtils.makeSign(
			model,
			"SignPutri",
			Vector3.new(0.06 * STUDS, 0.34 * STUDS, 2.35 * STUDS),
			CFrame.new(
				(frontWallX + 0.12) * STUDS,
				(elev + DOOR_H + 0.30) * STUDS,
				(zm.z_min + zm.depth_m * 0.75) * STUDS
			),
			SchoolPalette.Exterior.SignBackground,
			Color3.fromRGB(184, 52, 108),
			"TOILET PUTRI (P)",
			Enum.NormalId.Right
		)
		-- Entrance header sign facing North along the 2.30 m hallway sightline from Kantin/UKS
		MapUtils.makeSign(
			model,
			"SignNorthHallway",
			Vector3.new(1.55 * STUDS, 0.34 * STUDS, 0.06 * STUDS),
			CFrame.new(
				((uksZone.meters.x_max + zm.x_max) / 2) * STUDS,
				(elev + h - 0.18) * STUDS,
				(zm.z_min + 0.06) * STUDS
			),
			SchoolPalette.Exterior.SignBackground,
			SchoolPalette.Exterior.SignTextBlue,
			"TOILET / WC",
			Enum.NormalId.Front
		)
	end

	-- ONE continuous seamless sloped terracotta roof spanning Dapur, Kantin, UKS, and Toilet / WC
	local rise = 0.60
	local run = wingWidth + 0.55
	local slopeLen = math.sqrt(run * run + rise * rise)
	local angle = math.atan2(rise, run)
	local wingSpanZ = wingMaxZ - wingMinZ
	local wingMidZ = (wingMinZ + wingMaxZ) / 2
	MapUtils.makePart(
		backFolder,
		"AreaBelakang_ContinuousRoof",
		Vector3.new(slopeLen * STUDS, 0.14 * STUDS, (wingSpanZ + 0.40) * STUDS),
		CFrame.new(
			(wingCenterX - 0.12) * STUDS,
			(wingElev + wingH + rise / 2) * STUDS,
			wingMidZ * STUDS
		) * CFrame.Angles(0, 0, angle),
		SchoolPalette.Exterior.RoofTerracotta,
		ROOF_MATERIAL,
		true
	)
	-- Continuous wood fascia board along West exterior eave
	local westFasciaX = wingCenterX - 0.12 - run / 2
	MapUtils.makeBoxM(
		backFolder,
		"AreaBelakang_FasciaWest",
		westFasciaX - 0.04,
		wingMinZ - 0.20,
		westFasciaX + 0.04,
		wingMaxZ + 0.20,
		wingElev + wingH - 0.18,
		0.20,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)
end

-- Mushola (June 2026 photos 000905 & 000914):
-- Elevated 0.65 m, vivid lime walls & inner pillars, wide white ceramic veranda floor extending East to eastFenceX - 0.12,
-- clean hollow 4-sided dark asbestos eave skirt (ZERO floating corner wedges!), 2-tier terracotta tajug roof +
-- spherical silver dome + crescent moon finial, ribbed silver-white galvalum canopy on slim galvanized steel posts,
-- bold white horizontal PVC gutter + SE elbow downspout, and roofed water tank tower behind NW corner.
local function buildMushola(parent: Folder, denah: any)
	local z = getZone(denah, "mushola")
	local zm = z.meters
	local elev = z.floor_elevation_m or DEFAULT_ELEV
	local wallH = 3.55
	local model = makeZoneModel(parent, z)

	-- Derive East fence line dynamically from denah (NEVER hardcode old 9.3 px/m coordinates!)
	local halamanZone = MapUtils.getZoneById(denah, "halaman")
	local gerbangZone = MapUtils.getZoneById(denah, "gerbang_utama")
	local eastFenceX = if halamanZone ~= nil
		then halamanZone.meters.x_max
		elseif gerbangZone ~= nil then gerbangZone.meters.center_x_m
		else zm.x_max + 2.25
	local canopyEastX = eastFenceX - 0.12

	local extWallColor = SchoolPalette.Exterior.VividLimeWall
	local intWallColor = SchoolPalette.Mushola.BrightGreenWall
	local roomX1 = zm.x_min
	local roomX2 = zm.x_max - MUSHOLA_EAST_VERANDA_M
	local roomZ1 = zm.z_min
	local roomZ2 = zm.z_max - MUSHOLA_SOUTH_VERANDA_M
	local roomW = roomX2 - roomX1
	local roomD = roomZ2 - roomZ1

	-- Elevated dark charcoal plinth under full mushola + wide East veranda up to fence
	MapUtils.makeBoxM(
		model,
		"Plinth",
		zm.x_min,
		zm.z_min,
		canopyEastX,
		zm.z_max,
		0,
		elev - SLAB_H,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- Wide white ceramic floor extending continuously across prayer hall & East veranda (photos 000905 & 000914)
	makeCeramicFloorWithGrout(
		model,
		"FloorWhiteCeramic",
		zm.x_min,
		zm.z_min,
		canopyEastX,
		zm.z_max,
		elev,
		SchoolPalette.Mushola.WhiteCeramicFloor,
		0.85
	)

	-- Enclosed prayer hall walls
	local doorZ = (roomZ1 + roomZ2) / 2
	local southDoorX = (roomX1 + roomX2) / 2
	makeWallAlongZWithOpenings(
		model,
		"EastWall",
		roomX2,
		roomZ1,
		roomZ2,
		elev,
		wallH,
		true,
		extWallColor,
		intWallColor,
		doorZ,
		1.35,
		{
			{ centerZ = roomZ1 + roomD * 0.22, widthM = 1.45, sillM = 0.85, heightM = 1.38 },
			{ centerZ = roomZ2 - roomD * 0.22, widthM = 1.45, sillM = 0.85, heightM = 1.38 },
		},
		true
	)
	makeOpenDoorLeaf(
		model,
		"DoorLeafEast",
		Vector3.new(roomX2 - 0.14, elev, doorZ - 0.62),
		1.35,
		DOOR_H,
		-80
	)

	makeWallAlongZWithOpenings(
		model,
		"WestWall",
		roomX1 + HALF_WALL_T,
		roomZ1,
		roomZ2,
		elev,
		wallH,
		false,
		extWallColor,
		intWallColor,
		nil,
		nil,
		{ { centerZ = doorZ, widthM = 1.85, sillM = 0.90, heightM = 1.35 } },
		false
	)
	makeWallAlongXWithOpenings(
		model,
		"NorthWall",
		roomZ1 + HALF_WALL_T,
		roomX1,
		roomX2,
		elev,
		wallH,
		false,
		extWallColor,
		intWallColor,
		nil,
		nil,
		{ { centerX = southDoorX, widthM = 1.85, sillM = 0.90, heightM = 1.35 } },
		false
	)
	makeWallAlongXWithOpenings(
		model,
		"SouthWall",
		roomZ2,
		roomX1,
		roomX2,
		elev,
		wallH,
		true,
		extWallColor,
		intWallColor,
		southDoorX,
		1.25,
		{
			{ centerX = roomX1 + roomW * 0.22, widthM = 1.35, sillM = 0.88, heightM = 1.35 },
			{ centerX = roomX2 - roomW * 0.22, widthM = 1.35, sillM = 0.88, heightM = 1.35 },
		},
		true
	)
	makeOpenDoorLeaf(
		model,
		"DoorLeafSouth",
		Vector3.new(southDoorX - 0.58, elev, roomZ2 - 0.14),
		1.25,
		DOOR_H,
		168
	)

	-- Recessed eternit coffered ceiling inside hollow tajug (sits cleanly above InteriorBuilder CeilingLamp at elev+3.95)
	makeCeilingWithGrid(
		model,
		"Ceiling",
		roomX1 + 0.55,
		roomZ1 + 0.55,
		roomX2 - 0.55,
		roomZ2 - 0.55,
		elev + z.height_m - 0.10
	)

	-- Inner row of vivid lime square veranda columns along Mushola east edge (photos 000905 & 000914)
	local innerColX = zm.x_max - 0.16
	local innerColH = 2.86
	local innerColZs = {
		zm.z_min + 0.24,
		zm.z_min + zm.depth_m * 0.35,
		zm.z_min + zm.depth_m * 0.67,
		zm.z_max - 0.24,
	}
	for idx, pz in ipairs(innerColZs) do
		makeTerracePillar(
			model,
			"VerandaPillar_" .. tostring(idx),
			innerColX,
			pz,
			elev,
			innerColH,
			"vivid_lime"
		)
	end

	-- Vivid lime veranda eave header beam over inner columns
	MapUtils.makeBoxM(
		model,
		"VerandaBeamEast",
		innerColX - 0.14,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		elev + innerColH - 0.18,
		0.18,
		SchoolPalette.Exterior.VividLimeShade,
		SchoolPalette.Materials.Wall,
		false
	)

	-- South courtyard 4-step staircases (positions derived dynamically from Mushola & veranda geometry)
	makeStairsWithCheeks(
		model,
		"StairsSouthMain",
		Vector3.new(southDoorX, 0, zm.z_max + 1.15),
		2.10,
		1.15,
		elev,
		DEFAULT_STEPS,
		Vector3.new(0, 0, -1)
	)
	local verandaStairX = (zm.x_max + canopyEastX) / 2
	makeStairsWithCheeks(
		model,
		"StairsSouthVeranda",
		Vector3.new(verandaStairX, 0, zm.z_max + 1.12),
		1.25,
		1.12,
		elev,
		DEFAULT_STEPS,
		Vector3.new(0, 0, -1)
	)

	-- Sign above East door
	MapUtils.makeSign(
		model,
		"DoorPlaque",
		Vector3.new(0.06 * STUDS, 0.34 * STUDS, 1.38 * STUDS),
		CFrame.new((roomX2 + 0.13) * STUDS, (elev + DOOR_H + BOVEN_H + 0.20) * STUDS, doorZ * STUDS),
		SchoolPalette.Exterior.SignBackground,
		SchoolPalette.Exterior.SignTextBlue,
		"MUSHOLA",
		Enum.NormalId.Right
	)

	-- Clean 4-sided hollow dark-grey asbestos lower veranda eave skirt (ZERO overlapping corner wedges!)
	local tajugBaseY = elev + wallH
	local apronLowY = elev + innerColH + 0.04
	local apronH = tajugBaseY - apronLowY
	local apronX1 = zm.x_min - 0.45
	local apronX2 = zm.x_max + 0.18
	local apronZ1 = zm.z_min - 0.45
	local apronZ2 = zm.z_max + 0.32
	local apronCX = (apronX1 + apronX2) / 2
	local apronCZ = (apronZ1 + apronZ2) / 2
	local apronW = apronX2 - apronX1
	local apronD = apronZ2 - apronZ1

	local tajugLowerW = roomW * 0.94
	local tajugLowerD = roomD * 0.90

	makeHollowSteppedPyramid(
		model,
		"AsbestosLowerEave",
		apronCX,
		apronCZ,
		apronW,
		apronD,
		tajugLowerW,
		tajugLowerD,
		apronLowY,
		apronH,
		6,
		0.55,
		SchoolPalette.Mushola.AsbestosEave,
		ROOF_MATERIAL
	)

	-- Clean warm brown wood fascia trim framing all 4 edges of the lower asbestos eave (photos 000905 & 000914)
	local fasciaCol = SchoolPalette.Exterior.GateWoodFascia
	local fasciaMat = SchoolPalette.Materials.Wood
	MapUtils.makeBoxM(
		model,
		"AsbestosFasciaEast",
		apronX2 - 0.06,
		apronZ1,
		apronX2 + 0.03,
		apronZ2,
		apronLowY - 0.14,
		0.20,
		fasciaCol,
		fasciaMat,
		false
	)
	MapUtils.makeBoxM(
		model,
		"AsbestosFasciaWest",
		apronX1 - 0.03,
		apronZ1,
		apronX1 + 0.06,
		apronZ2,
		apronLowY - 0.14,
		0.20,
		fasciaCol,
		fasciaMat,
		false
	)
	MapUtils.makeBoxM(
		model,
		"AsbestosFasciaSouth",
		apronX1,
		apronZ2 - 0.06,
		apronX2,
		apronZ2 + 0.03,
		apronLowY - 0.14,
		0.20,
		fasciaCol,
		fasciaMat,
		false
	)
	MapUtils.makeBoxM(
		model,
		"AsbestosFasciaNorth",
		apronX1,
		apronZ1 - 0.03,
		apronX2,
		apronZ1 + 0.06,
		apronLowY - 0.14,
		0.20,
		fasciaCol,
		fasciaMat,
		false
	)

	-- Crisp ribbed silver-white Galvalum Canopy extending East from inner pillars to eastFenceX - 0.12 (photos 000905 & 000914)
	local canopyModel = Instance.new("Model")
	canopyModel.Name = "GalvalumCanopy"
	canopyModel.Parent = model

	local canX1 = innerColX
	local canX2 = canopyEastX + 0.04
	local canZ1 = zm.z_min - 0.25
	local canZ2 = zm.z_max + 0.22
	local canHighY = elev + innerColH - 0.04
	local canLowY = elev + 2.38
	local canSpanX = canX2 - canX1
	local canDropY = canHighY - canLowY
	local canSlopeLen = math.sqrt(canSpanX * canSpanX + canDropY * canDropY)
	local canAngle = math.atan2(canDropY, canSpanX)
	local canMidX = (canX1 + canX2) / 2
	local canMidY = (canHighY + canLowY) / 2
	local canMidZ = (canZ1 + canZ2) / 2

	-- Main silver-white galvalum sheet deck
	MapUtils.makePart(
		canopyModel,
		"CanopyDeck",
		Vector3.new(canSlopeLen * STUDS, 0.07 * STUDS, (canZ2 - canZ1) * STUDS),
		CFrame.new(canMidX * STUDS, canMidY * STUDS, canMidZ * STUDS)
			* CFrame.Angles(0, 0, -canAngle),
		SchoolPalette.Mushola.GalvalumCanopy,
		SchoolPalette.Materials.Aluminum,
		true
	)

	-- Crisp ribbed silver-white corrugations running East-West along the galvalum canopy
	local ribZ = canZ1 + 0.18
	local ribIdx = 0
	while ribZ < canZ2 - 0.12 do
		ribIdx += 1
		local ribColor = if ribIdx % 2 == 0
			then SchoolPalette.Exterior.PvcWhite
			else SchoolPalette.Mushola.MustakaSilver
		MapUtils.makePart(
			canopyModel,
			"GalvalumRib_" .. tostring(ribIdx),
			Vector3.new((canSlopeLen - 0.04) * STUDS, 0.034 * STUDS, 0.075 * STUDS),
			CFrame.new(canMidX * STUDS, (canMidY + 0.048) * STUDS, ribZ * STUDS)
				* CFrame.Angles(0, 0, -canAngle),
			ribColor,
			SchoolPalette.Materials.Aluminum,
			false
		)
		ribZ += 0.28
	end

	-- Slim galvanized outer steel posts near East fence supporting the outer canopy edge + purlin
	local outerPostX = canopyEastX - 0.08
	local outerPostH = canLowY - elev - 0.04
	for idx, pz in ipairs(innerColZs) do
		MapUtils.makeBoxM(
			canopyModel,
			"SteelPost_" .. tostring(idx),
			outerPostX - 0.045,
			pz - 0.045,
			outerPostX + 0.045,
			pz + 0.045,
			elev,
			outerPostH,
			SchoolPalette.Mushola.MustakaSilver,
			SchoolPalette.Materials.Aluminum,
			true
		)
	end
	MapUtils.makeBoxM(
		canopyModel,
		"SteelPurlinEast",
		outerPostX - 0.05,
		canZ1 + 0.05,
		outerPostX + 0.05,
		canZ2 - 0.05,
		elev + outerPostH - 0.06,
		0.08,
		SchoolPalette.Mushola.MustakaSilver,
		SchoolPalette.Materials.Aluminum,
		false
	)
	for idx, pz in ipairs(innerColZs) do
		MapUtils.makePart(
			canopyModel,
			"SteelRafter_" .. tostring(idx),
			Vector3.new(canSlopeLen * STUDS, 0.07 * STUDS, 0.07 * STUDS),
			CFrame.new(canMidX * STUDS, (canMidY - 0.07) * STUDS, pz * STUDS)
				* CFrame.Angles(0, 0, -canAngle),
			SchoolPalette.Mushola.MustakaSilver,
			SchoolPalette.Materials.Aluminum,
			false
		)
	end

	-- Bold white horizontal PVC gutter along East edge + South return + SE elbow downspout (photo 000905)
	local gutterX = canX2 + 0.05
	local gutterY = canLowY - 0.08
	local gutterD = 0.22
	makeCylinderM(
		canopyModel,
		"PvcGutterEast",
		Vector3.new(gutterX, gutterY, canMidZ),
		(canZ2 - canZ1) + 0.14,
		gutterD,
		CFrame.Angles(0, math.rad(90), 0),
		SchoolPalette.Mushola.PvcGutter,
		SchoolPalette.Materials.Wall,
		false
	)
	local southGutterZ = canZ2 + 0.04
	makeCylinderM(
		canopyModel,
		"PvcGutterSouth",
		Vector3.new(canMidX, canMidY - 0.08, southGutterZ),
		canSlopeLen + 0.08,
		gutterD * 0.85,
		CFrame.Angles(0, 0, -canAngle),
		SchoolPalette.Mushola.PvcGutter,
		SchoolPalette.Materials.Wall,
		false
	)
	local elbowBall = MapUtils.makePart(
		canopyModel,
		"PvcElbowSE",
		Vector3.new((gutterD + 0.03) * STUDS, (gutterD + 0.03) * STUDS, (gutterD + 0.03) * STUDS),
		CFrame.new(gutterX * STUDS, gutterY * STUDS, southGutterZ * STUDS),
		SchoolPalette.Mushola.PvcGutter,
		SchoolPalette.Materials.Wall,
		false
	)
	elbowBall.Shape = Enum.PartType.Ball

	local downH = gutterY - 0.08
	makeCylinderM(
		canopyModel,
		"PvcDownspoutSE",
		Vector3.new(gutterX, 0.08 + downH / 2, southGutterZ),
		downH,
		0.15,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Mushola.PvcGutter,
		SchoolPalette.Materials.Wall,
		false
	)

	-- Clean 2-tier Javanese tajug terracotta roof (dynamically scaled to v4 prayer hall dimensions)
	local tajugCX = apronCX
	local tajugCZ = apronCZ
	local lowerH = 1.85
	local neckW = tajugLowerW * 0.44
	local neckD = tajugLowerD * 0.42
	local neckH = 0.36
	local upperBaseW = neckW * 1.18
	local upperBaseD = neckD * 1.18
	local upperH = 1.38

	makeHollowSteppedPyramid(
		model,
		"TajugLower",
		tajugCX,
		tajugCZ,
		tajugLowerW,
		tajugLowerD,
		neckW * 0.96,
		neckD * 0.96,
		tajugBaseY - 0.04,
		lowerH,
		8,
		0.52,
		SchoolPalette.Mushola.RoofTerracotta,
		ROOF_MATERIAL
	)
	-- Short clerestory neck between lower & upper tajug tiers
	MapUtils.makeBoxM(
		model,
		"TajugNeck",
		tajugCX - neckW / 2,
		tajugCZ - neckD / 2,
		tajugCX + neckW / 2,
		tajugCZ + neckD / 2,
		tajugBaseY + lowerH - 0.08,
		neckH,
		SchoolPalette.Exterior.VividLimeShade,
		SchoolPalette.Materials.Wall,
		false
	)
	makeHollowSteppedPyramid(
		model,
		"TajugUpper",
		tajugCX,
		tajugCZ,
		upperBaseW,
		upperBaseD,
		0.64,
		0.64,
		tajugBaseY + lowerH + neckH - 0.12,
		upperH,
		7,
		0.45,
		SchoolPalette.Mushola.RoofTerracotta,
		ROOF_MATERIAL
	)

	-- Silver dome (kubah) + spire + crescent moon (mustaka / bulan-sabit) finial (photos 000905 & 000914)
	local peakY = tajugBaseY + lowerH + neckH - 0.12 + upperH
	local domeSilver = SchoolPalette.Mushola.MustakaSilver
	local silverMat = SchoolPalette.Materials.Silver

	local domeBase = makeCylinderM(
		model,
		"MustakaDrum",
		Vector3.new(tajugCX, peakY + 0.14, tajugCZ),
		0.28,
		0.76,
		CFrame.Angles(0, 0, math.rad(90)),
		domeSilver,
		silverMat,
		false
	)
	domeBase.Reflectance = 0.25

	local domeR = 0.48
	local domeY = peakY + 0.24 + domeR * 0.82
	local domeOrb = MapUtils.makePart(
		model,
		"MustakaDome",
		Vector3.new((domeR * 2) * STUDS, (domeR * 1.85) * STUDS, (domeR * 2) * STUDS),
		CFrame.new(tajugCX * STUDS, domeY * STUDS, tajugCZ * STUDS),
		domeSilver,
		silverMat,
		false
	)
	domeOrb.Shape = Enum.PartType.Ball
	domeOrb.Reflectance = 0.35

	local spireBaseY = domeY + domeR * 0.86
	makeCylinderM(
		model,
		"MustakaCap",
		Vector3.new(tajugCX, spireBaseY + 0.06, tajugCZ),
		0.12,
		0.25,
		CFrame.Angles(0, 0, math.rad(90)),
		domeSilver,
		silverMat,
		false
	)
	local spireH = 0.40
	makeCylinderM(
		model,
		"MustakaSpire",
		Vector3.new(tajugCX, spireBaseY + 0.10 + spireH / 2, tajugCZ),
		spireH,
		0.055,
		CFrame.Angles(0, 0, math.rad(90)),
		domeSilver,
		silverMat,
		false
	)

	-- Crescent moon (bulan-sabit) finial curving upward in the Y-Z plane (clear profile from East road)
	local crescentCenterY = spireBaseY + 0.10 + spireH + 0.24
	local crescentR = 0.25
	local crescentSegs = 7
	for s = 1, crescentSegs do
		local frac = (s - 0.5) / crescentSegs
		local theta = -math.pi / 2 + (frac - 0.5) * math.rad(230)
		local cz = tajugCZ + math.cos(theta) * crescentR
		local cy = crescentCenterY + math.sin(theta) * crescentR
		local distFromMid = math.abs(frac - 0.5) * 2
		local thickness = 0.088 - distFromMid * 0.052
		local segLen = 0.15
		local tangentAngle = theta + math.pi / 2
		local seg = MapUtils.makePart(
			model,
			"CrescentSeg_" .. tostring(s),
			Vector3.new(0.048 * STUDS, thickness * STUDS, segLen * STUDS),
			CFrame.new(tajugCX * STUDS, cy * STUDS, cz * STUDS) * CFrame.Angles(-tangentAngle, 0, 0),
			domeSilver,
			silverMat,
			false
		)
		seg.Reflectance = 0.35
	end

	-- Roofed steel Water Tank Tower (MenaraToren) holding blue water tank behind NW corner (photo 000914)
	local towerModel = Instance.new("Model")
	towerModel.Name = "MenaraToren"
	towerModel.Parent = model

	local tx = zm.x_min - 1.05
	local tz = zm.z_min - 1.05
	local halfSpan = 0.52
	local platY = 4.95
	local legT = 0.11
	local steel = SchoolPalette.Mushola.TowerSteel
	local steelMat = SchoolPalette.Materials.Iron

	for lx = -1, 1, 2 do
		for lz = -1, 1, 2 do
			local legX = tx + lx * halfSpan
			local legZ = tz + lz * halfSpan
			MapUtils.makeBoxM(
				towerModel,
				"Leg",
				legX - legT / 2,
				legZ - legT / 2,
				legX + legT / 2,
				legZ + legT / 2,
				0,
				platY,
				steel,
				steelMat,
				true
			)
		end
	end

	for _, by in ipairs({ 1.65, 3.25, platY - 0.12 }) do
		MapUtils.makeBoxM(
			towerModel,
			"BraceN",
			tx - halfSpan,
			tz - halfSpan - 0.03,
			tx + halfSpan,
			tz - halfSpan + 0.03,
			by,
			0.08,
			steel,
			steelMat,
			false
		)
		MapUtils.makeBoxM(
			towerModel,
			"BraceS",
			tx - halfSpan,
			tz + halfSpan - 0.03,
			tx + halfSpan,
			tz + halfSpan + 0.03,
			by,
			0.08,
			steel,
			steelMat,
			false
		)
		MapUtils.makeBoxM(
			towerModel,
			"BraceW",
			tx - halfSpan - 0.03,
			tz - halfSpan,
			tx - halfSpan + 0.03,
			tz + halfSpan,
			by,
			0.08,
			steel,
			steelMat,
			false
		)
		MapUtils.makeBoxM(
			towerModel,
			"BraceE",
			tx + halfSpan - 0.03,
			tz - halfSpan,
			tx + halfSpan + 0.03,
			tz + halfSpan,
			by,
			0.08,
			steel,
			steelMat,
			false
		)
	end

	MapUtils.makeBoxM(
		towerModel,
		"Platform",
		tx - halfSpan - 0.16,
		tz - halfSpan - 0.16,
		tx + halfSpan + 0.16,
		tz + halfSpan + 0.16,
		platY,
		0.14,
		SchoolPalette.Exterior.WeatheredWallGrey,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Blue cylindrical water tank (Toren Biru)
	local tankH = 1.50
	local tankD = 1.18
	makeCylinderM(
		towerModel,
		"WaterTankBlue",
		Vector3.new(tx, platY + 0.14 + tankH / 2, tz),
		tankH,
		tankD,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Mushola.WaterTowerBlue,
		SchoolPalette.Materials.Wall,
		true
	)
	makeCylinderM(
		towerModel,
		"WaterTankCap",
		Vector3.new(tx, platY + 0.14 + tankH + 0.05, tz),
		0.14,
		tankD + 0.08,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Mushola.WaterTowerBlue,
		SchoolPalette.Materials.Wall,
		false
	)

	local shelterPostSpan = halfSpan + 0.10
	local shelterPostH = tankH + 0.46
	local roofBaseY = platY + 0.14 + shelterPostH
	for lx = -1, 1, 2 do
		for lz = -1, 1, 2 do
			local px = tx + lx * shelterPostSpan
			local pz = tz + lz * shelterPostSpan
			MapUtils.makeBoxM(
				towerModel,
				"ShelterPost",
				px - 0.045,
				pz - 0.045,
				px + 0.045,
				pz + 0.045,
				platY + 0.14,
				shelterPostH,
				SchoolPalette.Exterior.WeatheredWallGrey,
				SchoolPalette.Materials.Plinth,
				false
			)
		end
	end
	MapUtils.makeBoxM(
		towerModel,
		"ShelterBeam",
		tx - shelterPostSpan - 0.06,
		tz - shelterPostSpan - 0.06,
		tx + shelterPostSpan + 0.06,
		tz + shelterPostSpan + 0.06,
		roofBaseY - 0.08,
		0.09,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)
	makeHollowSteppedPyramid(
		towerModel,
		"ShelterRoof",
		tx,
		tz,
		2.10,
		2.10,
		0.36,
		0.36,
		roofBaseY,
		0.72,
		5,
		0.35,
		SchoolPalette.Exterior.RoofNorthLightGrey,
		ROOF_MATERIAL
	)
	MapUtils.makeBoxM(
		towerModel,
		"ShelterRidgeCap",
		tx - 0.24,
		tz - 0.14,
		tx + 0.24,
		tz + 0.14,
		roofBaseY + 0.70,
		0.09,
		SchoolPalette.Exterior.AsbestosGrey,
		ROOF_MATERIAL,
		false
	)
end

-- Underwater Ocean Mural on the East exterior wall of Perpustakaan Tunas Ilmu (photo 000816)
-- Strictly-increasing X depth layers (CanCollide = false) guarantee zero Z-fighting.
local function addOceanMuralOnEastWall(
	parent: Instance,
	wallOuterX: number,
	z1: number,
	z2: number,
	baseY: number,
	muralH: number
)
	local mural = Instance.new("Model")
	mural.Name = "OceanDolphinMural"
	mural.Parent = parent

	local spanZ = z2 - z1
	local mat = SchoolPalette.Materials.Wall

	-- Layer 1: Deep ocean lower body + light blue wavy upper horizon
	local l1X1 = wallOuterX + 0.008
	local l1X2 = wallOuterX + 0.022
	MapUtils.makeBoxM(
		mural,
		"OceanDeepBase",
		l1X1,
		z1,
		l1X2,
		z2,
		baseY,
		muralH * 0.58,
		SchoolPalette.Exterior.OceanMuralDeep,
		mat,
		false
	)
	MapUtils.makeBoxM(
		mural,
		"OceanLightUpper",
		l1X1,
		z1,
		l1X2,
		z2,
		baseY + muralH * 0.56,
		muralH * 0.42,
		SchoolPalette.Exterior.OceanMuralLight,
		mat,
		false
	)

	-- Stepped wavy crest silhouette along top of ocean mural
	local waveSegs = 14
	local waveStepZ = spanZ / waveSegs
	for i = 1, waveSegs do
		local wz1 = z1 + (i - 1) * waveStepZ
		local wz2 = wz1 + waveStepZ
		local waveBump = 0.06 + 0.13 * (0.5 + 0.5 * math.sin(i * 1.15))
		MapUtils.makeBoxM(
			mural,
			"WaveCrest_" .. tostring(i),
			l1X1,
			wz1,
			l1X2,
			wz2,
			baseY + muralH * 0.96,
			waveBump,
			SchoolPalette.Exterior.OceanMuralLight,
			mat,
			false
		)
	end

	-- Mid-water lighter wave swirl band (Layer 1.5)
	local l15X1 = wallOuterX + 0.024
	local l15X2 = wallOuterX + 0.034
	for i = 1, 6 do
		local wz = z1 + ((i - 0.5) / 6) * spanZ
		local wh = 0.18 + (i % 2) * 0.08
		MapUtils.makeBoxM(
			mural,
			"MidWave_" .. tostring(i),
			l15X1,
			wz - spanZ * 0.08,
			l15X2,
			wz + spanZ * 0.08,
			baseY + muralH * 0.50 + ((i % 3) - 1) * 0.12,
			wh,
			SchoolPalette.Exterior.OceanMuralLight,
			mat,
			false
		)
	end

	-- Layer 2: Sandy seabed & coral rock mounds along bottom
	local l2X1 = wallOuterX + 0.036
	local l2X2 = wallOuterX + 0.048
	local sandHills = {
		{ frac = 0.10, w = 1.90, h = 0.48 },
		{ frac = 0.30, w = 2.25, h = 0.62 },
		{ frac = 0.52, w = 2.05, h = 0.45 },
		{ frac = 0.74, w = 2.20, h = 0.58 },
		{ frac = 0.91, w = 1.75, h = 0.42 },
	}
	for idx, hill in ipairs(sandHills) do
		local hz = z1 + spanZ * hill.frac
		MapUtils.makeBoxM(
			mural,
			"CoralSand_" .. tostring(idx),
			l2X1,
			math.max(z1, hz - hill.w / 2),
			l2X2,
			math.min(z2, hz + hill.w / 2),
			baseY,
			hill.h,
			SchoolPalette.Exterior.CoralSand,
			mat,
			false
		)
	end

	-- Layer 3: Branching coral reefs & spotted sea rocks
	local l3X1 = wallOuterX + 0.050
	local l3X2 = wallOuterX + 0.062
	local coralClusters = {
		{ frac = 0.18, y = 0.34, color = SchoolPalette.Exterior.MintWall, scale = 1.05 },
		{ frac = 0.42, y = 0.30, color = SchoolPalette.Exterior.BatikPink, scale = 0.90 },
		{ frac = 0.64, y = 0.36, color = SchoolPalette.Exterior.MintWall, scale = 1.00 },
		{ frac = 0.84, y = 0.28, color = SchoolPalette.SportEquipment.ConeOrange, scale = 0.85 },
	}
	for idx, c in ipairs(coralClusters) do
		local cz = z1 + spanZ * c.frac
		local cy = baseY + c.y
		for b = -2, 2 do
			local tiltDeg = b * 22
			local frondH = (0.62 - math.abs(b) * 0.08) * c.scale
			MapUtils.makePart(
				mural,
				"CoralFrond_" .. tostring(idx) .. "_" .. tostring(b + 3),
				Vector3.new(0.014 * STUDS, frondH * STUDS, 0.095 * STUDS),
				CFrame.new(
					((l3X1 + l3X2) / 2) * STUDS,
					(cy + frondH * 0.45) * STUDS,
					(cz + b * 0.15 * c.scale) * STUDS
				) * CFrame.Angles(math.rad(tiltDeg), 0, 0),
				c.color,
				mat,
				false
			)
		end
	end
	for s = 1, 12 do
		local sz = z1 + ((s - 0.5) / 12) * spanZ
		local sy = baseY + 0.14 + (s % 3) * 0.10
		MapUtils.makeBoxM(
			mural,
			"CoralSpot_" .. tostring(s),
			l3X1,
			sz - 0.075,
			l3X2,
			sz + 0.075,
			sy,
			0.095,
			SchoolPalette.Exterior.BatikCharcoal,
			mat,
			false
		)
	end

	-- Layer 4: 3 Stylized Leaping Dark Dolphins with white belly stripes (photo 000816)
	local dolphinX = wallOuterX + 0.072
	local bellyX = wallOuterX + 0.082
	local dolphins = {
		{ frac = 0.28, yOff = 1.26, pitchDeg = 14, dirZ = 1, scale = 1.12 },
		{ frac = 0.54, yOff = 1.20, pitchDeg = -28, dirZ = -1, scale = 0.98 },
		{ frac = 0.78, yOff = 1.34, pitchDeg = 10, dirZ = 1, scale = 0.92 },
	}
	for idx, d in ipairs(dolphins) do
		local dz = z1 + spanZ * d.frac
		local dy = baseY + d.yOff
		local sc = d.scale
		local pitch = math.rad(d.pitchDeg)
		local bodyCF = CFrame.new(dolphinX * STUDS, dy * STUDS, dz * STUDS)
			* CFrame.Angles(pitch, 0, 0)

		MapUtils.makePart(
			mural,
			"DolphinBody_" .. tostring(idx),
			Vector3.new(0.016 * STUDS, (0.35 * sc) * STUDS, (1.22 * sc) * STUDS),
			bodyCF,
			SchoolPalette.Exterior.DolphinDark,
			mat,
			false
		)
		MapUtils.makePart(
			mural,
			"DolphinSnout_" .. tostring(idx),
			Vector3.new(0.015 * STUDS, (0.16 * sc) * STUDS, (0.40 * sc) * STUDS),
			bodyCF * CFrame.new(0, (-0.04 * sc) * STUDS, (0.70 * d.dirZ * sc) * STUDS),
			SchoolPalette.Exterior.DolphinDark,
			mat,
			false
		)
		MapUtils.makePart(
			mural,
			"DolphinTail_" .. tostring(idx),
			Vector3.new(0.015 * STUDS, (0.18 * sc) * STUDS, (0.50 * sc) * STUDS),
			bodyCF
				* CFrame.new(0, (-0.06 * sc) * STUDS, (-0.74 * d.dirZ * sc) * STUDS)
				* CFrame.Angles(math.rad(-14 * d.dirZ), 0, 0),
			SchoolPalette.Exterior.DolphinDark,
			mat,
			false
		)
		MapUtils.makePart(
			mural,
			"DolphinFluke_" .. tostring(idx),
			Vector3.new(0.014 * STUDS, (0.35 * sc) * STUDS, (0.15 * sc) * STUDS),
			bodyCF
				* CFrame.new(0, (-0.12 * sc) * STUDS, (-0.96 * d.dirZ * sc) * STUDS)
				* CFrame.Angles(math.rad(18 * d.dirZ), 0, 0),
			SchoolPalette.Exterior.DolphinDark,
			mat,
			false
		)
		MapUtils.makePart(
			mural,
			"DolphinDorsal_" .. tostring(idx),
			Vector3.new(0.014 * STUDS, (0.25 * sc) * STUDS, (0.22 * sc) * STUDS),
			bodyCF
				* CFrame.new(0, (0.23 * sc) * STUDS, (-0.08 * d.dirZ * sc) * STUDS)
				* CFrame.Angles(math.rad(-25 * d.dirZ), 0, 0),
			SchoolPalette.Exterior.DolphinDark,
			mat,
			false
		)
		MapUtils.makePart(
			mural,
			"DolphinFlipper_" .. tostring(idx),
			Vector3.new(0.014 * STUDS, (0.22 * sc) * STUDS, (0.14 * sc) * STUDS),
			bodyCF
				* CFrame.new(0, (-0.22 * sc) * STUDS, (0.14 * d.dirZ * sc) * STUDS)
				* CFrame.Angles(math.rad(28 * d.dirZ), 0, 0),
			SchoolPalette.Exterior.DolphinDark,
			mat,
			false
		)
		MapUtils.makePart(
			mural,
			"DolphinBelly_" .. tostring(idx),
			Vector3.new(0.012 * STUDS, (0.13 * sc) * STUDS, (0.96 * sc) * STUDS),
			CFrame.new(bellyX * STUDS, dy * STUDS, dz * STUDS)
				* CFrame.Angles(pitch, 0, 0)
				* CFrame.new(0, (-0.10 * sc) * STUDS, (0.04 * d.dirZ * sc) * STUDS),
			SchoolPalette.Exterior.SignBackground,
			mat,
			false
		)
	end

	-- Striped tropical reef fish (black-and-white angelfish & orange clownfish, photo 000816)
	local fishList = {
		{
			frac = 0.08,
			yOff = 0.90,
			body = SchoolPalette.Exterior.SignBackground,
			stripe = SchoolPalette.Exterior.DolphinDark,
		},
		{
			frac = 0.13,
			yOff = 0.72,
			body = SchoolPalette.Exterior.SignBackground,
			stripe = SchoolPalette.Exterior.DolphinDark,
		},
		{
			frac = 0.44,
			yOff = 0.74,
			body = SchoolPalette.SportEquipment.ConeOrange,
			stripe = SchoolPalette.Exterior.SignBackground,
		},
		{
			frac = 0.48,
			yOff = 0.60,
			body = SchoolPalette.SportEquipment.ConeOrange,
			stripe = SchoolPalette.Exterior.SignBackground,
		},
		{
			frac = 0.88,
			yOff = 0.86,
			body = SchoolPalette.Exterior.SignBackground,
			stripe = SchoolPalette.Exterior.DolphinDark,
		},
	}
	for idx, f in ipairs(fishList) do
		local fz = z1 + spanZ * f.frac
		local fy = baseY + f.yOff
		MapUtils.makeBoxM(
			mural,
			"FishBody_" .. tostring(idx),
			dolphinX - 0.006,
			fz - 0.14,
			dolphinX + 0.006,
			fz + 0.14,
			fy - 0.085,
			0.17,
			f.body,
			mat,
			false
		)
		MapUtils.makeBoxM(
			mural,
			"FishTail_" .. tostring(idx),
			dolphinX - 0.005,
			fz - 0.22,
			dolphinX + 0.005,
			fz - 0.14,
			fy - 0.105,
			0.21,
			f.stripe,
			mat,
			false
		)
		MapUtils.makeBoxM(
			mural,
			"FishStripe_" .. tostring(idx),
			bellyX - 0.004,
			fz - 0.032,
			bellyX + 0.004,
			fz + 0.032,
			fy - 0.085,
			0.17,
			f.stripe,
			mat,
			false
		)
	end
end

-- Sayap Selatan: Perpustakaan Tunas Ilmu (photos 000809 & 000816)
-- Upper East gable wall = pale pastel mint (MintWall, NOT neon lime!) with 3 dark vertical louver vents,
-- bold "SD CIMPON" lettering, underwater ocean dolphin mural, North entrance porch with 4 steps & sign.
local function buildLibrary(parent: Folder, denah: any)
	local z = getZone(denah, "sayap_selatan")
	local zm = z.meters
	local elev = z.floor_elevation_m or DEFAULT_ELEV
	local h = z.height_m
	local model = makeZoneModel(parent, z)

	local extColor = SchoolPalette.Exterior.VividLimeWall
	local eastUpperColor = SchoolPalette.Exterior.MintWall
	local intColor = SchoolPalette.Interior.LibraryWallLimeGreen
	local frontWallZ = zm.z_min + LIBRARY_PORCH_M

	MapUtils.makeBoxM(
		model,
		"Plinth",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		0,
		elev - SLAB_H,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)
	makeCeramicFloorWithGrout(
		model,
		"FloorCeramic",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		elev,
		SchoolPalette.Interior.FloorCreamCeramic,
		1.0
	)

	-- North front wall (entrance faces -Z courtyard)
	local doorX = zm.center_x_m
	makeWallAlongXWithOpenings(
		model,
		"NorthWall",
		frontWallZ,
		zm.x_min,
		zm.x_max,
		elev,
		h,
		false,
		extColor,
		intColor,
		doorX,
		1.40,
		{
			{ centerX = zm.x_min + zm.width_m * 0.22, widthM = 2.05, sillM = 0.90, heightM = 1.40 },
			{ centerX = zm.x_max - zm.width_m * 0.22, widthM = 2.05, sillM = 0.90, heightM = 1.40 },
		},
		true
	)
	makeOpenDoorLeaf(
		model,
		"DoorLeaf",
		Vector3.new(doorX - 0.65, elev, frontWallZ + 0.14),
		1.40,
		DOOR_H,
		12
	)

	-- South wall
	makeWallAlongXWithOpenings(
		model,
		"SouthWall",
		zm.z_max - HALF_WALL_T,
		zm.x_min,
		zm.x_max,
		elev,
		h,
		true,
		extColor,
		intColor,
		nil,
		nil,
		{
			{ centerX = zm.x_min + zm.width_m * 0.26, widthM = 2.05, sillM = 0.95, heightM = 1.32 },
			{ centerX = zm.x_max - zm.width_m * 0.26, widthM = 2.05, sillM = 0.95, heightM = 1.32 },
		},
		false
	)
	-- West wall
	makeWallAlongZWithOpenings(
		model,
		"WestWall",
		zm.x_min + HALF_WALL_T,
		frontWallZ,
		zm.z_max,
		elev,
		h,
		false,
		extColor,
		intColor,
		nil,
		nil,
		{ { centerZ = (frontWallZ + zm.z_max) / 2, widthM = 2.20, sillM = 0.95, heightM = 1.35 } },
		false
	)

	-- SOLID East wall facing road: pale pastel mint (MintWall) upper wall + underwater ocean dolphin mural
	makeWallAlongZ(
		model,
		"EastWall",
		zm.x_max - HALF_WALL_T,
		frontWallZ,
		zm.z_max,
		elev,
		h,
		true,
		eastUpperColor,
		intColor,
		false
	)

	-- Underwater ocean dolphin mural covering lower 2.25 m of East exterior wall
	addOceanMuralOnEastWall(model, zm.x_max, frontWallZ + 0.06, zm.z_max - 0.06, elev, 2.25)

	-- Bold "SD CIMPON" lettering painted on pale pastel mint upper East wall facing the road (photos 000809 & 000816)
	MapUtils.makeSign(
		model,
		"RoadSignEast",
		Vector3.new(0.03 * STUDS, 0.88 * STUDS, 5.80 * STUDS),
		CFrame.new(
			(zm.x_max + 0.025) * STUDS,
			(elev + 2.88) * STUDS,
			((frontWallZ + zm.z_max) / 2) * STUDS
		),
		eastUpperColor,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		"SD CIMPON",
		Enum.NormalId.Right,
		Enum.Font.GothamBlack
	)

	-- Eternit grid ceiling inside library & porch soffit
	local ceilingY = elev + h - 0.08
	makeCeilingWithGrid(model, "Ceiling", zm.x_min, frontWallZ, zm.x_max, zm.z_max, ceilingY)
	MapUtils.makeBoxM(
		model,
		"PorchCeiling",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		frontWallZ,
		ceilingY,
		0.08,
		SchoolPalette.Interior.CeilingEternitWhite,
		SchoolPalette.Materials.Ceiling,
		true
	)

	-- White-with-green-stripe porch pillars
	local porchPillarH = h - 0.08
	makeTerracePillar(
		model,
		"PorchPillarW",
		zm.x_min + 0.22,
		zm.z_min + 0.20,
		elev,
		porchPillarH,
		"white_green_stripe"
	)
	makeTerracePillar(
		model,
		"PorchPillarMidW",
		doorX - 1.55,
		zm.z_min + 0.20,
		elev,
		porchPillarH,
		"white_green_stripe"
	)
	makeTerracePillar(
		model,
		"PorchPillarMidE",
		doorX + 1.55,
		zm.z_min + 0.20,
		elev,
		porchPillarH,
		"white_green_stripe"
	)
	makeTerracePillar(
		model,
		"PorchPillarE",
		zm.x_max - 0.22,
		zm.z_min + 0.20,
		elev,
		porchPillarH,
		"white_green_stripe"
	)

	-- Arched canopy over North entrance porch
	local canopyR = 1.75
	local canopyCenterY = elev + h - 0.35
	local archZ1 = zm.z_min - 0.65
	local archZ2 = zm.z_min + 0.65
	local segs = 9
	for s = 1, segs do
		local t1 = (s - 1) / segs
		local t2 = s / segs
		local tm = (t1 + t2) / 2
		local a1 = math.pi * (1 - t1)
		local a2 = math.pi * (1 - t2)
		local x1a = doorX + math.cos(a1) * canopyR
		local y1a = canopyCenterY + math.sin(a1) * (canopyR * 0.42)
		local x2a = doorX + math.cos(a2) * canopyR
		local y2a = canopyCenterY + math.sin(a2) * (canopyR * 0.42)
		local segLen = math.sqrt((x2a - x1a) ^ 2 + (y2a - y1a) ^ 2) + 0.08
		local tilt = math.atan2(y2a - y1a, x2a - x1a)
		MapUtils.makePart(
			model,
			"ArchCanopy_" .. tostring(s),
			Vector3.new(segLen * STUDS, 0.16 * STUDS, (archZ2 - archZ1) * STUDS),
			CFrame.new(
				(doorX + math.cos(math.pi * (1 - tm)) * canopyR) * STUDS,
				(canopyCenterY + math.sin(math.pi * (1 - tm)) * (canopyR * 0.42)) * STUDS,
				((archZ1 + archZ2) / 2) * STUDS
			) * CFrame.Angles(0, 0, tilt),
			SchoolPalette.Exterior.CanopyMint,
			SchoolPalette.Materials.Wall,
			true
		)
	end

	-- Sign facing North onto courtyard
	local librarySign = MapUtils.makeSign(
		model,
		"LibrarySignNorth",
		Vector3.new(3.10 * STUDS, 0.44 * STUDS, 0.08 * STUDS),
		CFrame.new(
			doorX * STUDS,
			(elev + DOOR_H + BOVEN_H + 0.30) * STUDS,
			(zm.z_min - 0.62) * STUDS
		),
		SchoolPalette.Exterior.SignBackground,
		SchoolPalette.Exterior.SignTextBlue,
		"PERPUSTAKAAN TUNAS ILMU",
		Enum.NormalId.Front
	)
	applySignImage(
		librarySign,
		Enum.NormalId.Front,
		AssetIds.LibrarySigns.banner_perpustakaan_tunas_ilmu,
		Color3.fromRGB(238, 232, 206)
	)

	-- 4 dark grey concrete steps with sloped side cheeks on North entrance
	makeStairsWithCheeks(
		model,
		"StairsNorth",
		Vector3.new(doorX, 0, zm.z_min - 1.15),
		2.65,
		1.15,
		elev,
		DEFAULT_STEPS,
		Vector3.new(0, 0, 1)
	)

	-- Terracotta gable roof (ridge East-West) using clean Slate material + pale pastel mint East gable
	local pitchH = 2.25
	local eaveY = elev + h
	makeDetailedGableRoof(
		model,
		"Roof",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		eaveY,
		pitchH,
		0.50,
		false,
		SchoolPalette.Exterior.RoofTerracotta,
		SchoolPalette.Exterior.RoofTerracottaRidge
	)
	addGableEnds(
		model,
		"Gable",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		eaveY,
		pitchH,
		false,
		extColor,
		SchoolPalette.Materials.Wall,
		eastUpperColor
	)

	-- 3 dark vertical louver vents near the East gable peak (matching photo 000809)
	for v = -1, 1 do
		local vz = zm.center_z_m + v * 0.54
		local vh = if v == 0 then 0.72 else 0.48
		local vBaseY = eaveY + 0.68
		MapUtils.makeBoxM(
			model,
			"EastGableVent_" .. tostring(v + 2),
			zm.x_max - 0.01,
			vz - 0.13,
			zm.x_max + 0.025,
			vz + 0.13,
			vBaseY,
			vh,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			false
		)
		-- Crisp louver slat lines inside each vent
		local slatCount = if v == 0 then 4 else 3
		for sl = 1, slatCount do
			local sy = vBaseY + (vh * sl) / (slatCount + 1)
			MapUtils.makeBoxM(
				model,
				"EastGableVentSlat_" .. tostring(v + 2) .. "_" .. tostring(sl),
				zm.x_max + 0.025,
				vz - 0.12,
				zm.x_max + 0.04,
				vz + 0.12,
				sy - 0.015,
				0.03,
				eastUpperColor,
				SchoolPalette.Materials.Wall,
				false
			)
		end
	end
end

-- Parkiran Sepeda Selatan (photo 000809):
-- Floor at Y = 0.0 m (0.40 m lower than East road Y = +0.40 m), vivid lime East wall with
-- 4 crisp horizontal dark ventilation slots, weathered cement grey South wall facing ditch with
-- dark mossy lower band + 4 upper vents + faded red/blue "SELAMAT DATANG DI SDN CIMPON" lettering,
-- slanted corrugated grey asbestos roof pitching gently Southward.
local function buildBikeParking(parent: Folder, denah: any)
	local z = getZone(denah, "parkiran_sepeda")
	local zm = z.meters
	local h = z.height_m
	local model = makeZoneModel(parent, z)

	local northRoofY = h + 0.35
	local southRoofY = h - 0.15

	-- Ground-level concrete floor at Y = 0.0 m (0.40 m below East road)
	MapUtils.makeBoxM(
		model,
		"FloorConcrete",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		0,
		0.06,
		SchoolPalette.Courtyard.ParkingConcrete,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- East road-facing wall: vivid lime green with 4 crisp horizontal dark ventilation slots (photo 000809)
	local eastWallX = zm.x_max - HALF_WALL_T
	local eastWallH = southRoofY
	local slotBotY = 1.76
	local slotTopY = 1.90
	local slotCount = 4

	MapUtils.makeBoxM(
		model,
		"EastWallLower",
		eastWallX - HALF_WALL_T,
		zm.z_min,
		eastWallX + HALF_WALL_T,
		zm.z_max,
		0.06,
		slotBotY - 0.06,
		SchoolPalette.Exterior.VividLimeWall,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		model,
		"EastWallUpper",
		eastWallX - HALF_WALL_T,
		zm.z_min,
		eastWallX + HALF_WALL_T,
		zm.z_max,
		slotTopY,
		eastWallH - slotTopY,
		SchoolPalette.Exterior.VividLimeWall,
		SchoolPalette.Materials.Wall,
		true
	)
	-- Triangular vivid-lime pitch infill closing the gap under the slanted asbestos roof
	makeWedgeM(
		model,
		"EastWallPitchFill",
		eastWallX,
		zm.center_z_m,
		eastWallH,
		WALL_T,
		zm.depth_m,
		northRoofY - southRoofY,
		Vector3.new(0, 0, -1),
		SchoolPalette.Exterior.VividLimeWall,
		SchoolPalette.Materials.Wall,
		true
	)

	-- 4 crisp horizontal dark ventilation slots + lime piers between them
	local marginZ = 0.55
	local usableZ = zm.depth_m - marginZ * 2
	local slotLen = 0.54
	local pierGap = (usableZ - slotCount * slotLen) / (slotCount - 1)
	local cursorZ = zm.z_min
	for s = 1, slotCount do
		local sa = zm.z_min + marginZ + (s - 1) * (slotLen + pierGap)
		local sb = sa + slotLen
		if sa - cursorZ > 0.02 then
			MapUtils.makeBoxM(
				model,
				"EastWallPier_" .. tostring(s),
				eastWallX - HALF_WALL_T,
				cursorZ,
				eastWallX + HALF_WALL_T,
				sa,
				slotBotY,
				slotTopY - slotBotY,
				SchoolPalette.Exterior.VividLimeWall,
				SchoolPalette.Materials.Wall,
				true
			)
		end
		MapUtils.makeBoxM(
			model,
			"EastVentShadow_" .. tostring(s),
			eastWallX - 0.03,
			sa,
			eastWallX + 0.03,
			sb,
			slotBotY,
			slotTopY - slotBotY,
			SchoolPalette.Exterior.FenceBlackTrim,
			SchoolPalette.Materials.Plinth,
			false
		)
		cursorZ = sb
	end
	if zm.z_max - cursorZ > 0.02 then
		MapUtils.makeBoxM(
			model,
			"EastWallPier_End",
			eastWallX - HALF_WALL_T,
			cursorZ,
			eastWallX + HALF_WALL_T,
			zm.z_max,
			slotBotY,
			slotTopY - slotBotY,
			SchoolPalette.Exterior.VividLimeWall,
			SchoolPalette.Materials.Wall,
			true
		)
	end

	-- South wall facing irrigation ditch: weathered cement grey + dark mossy lower band + 4 vents + faded vintage lettering (photo 000809)
	local southWallZ = zm.z_max - HALF_WALL_T
	local southSlotBot = 1.96
	local southSlotTop = 2.08
	local weatheredCol = SchoolPalette.Exterior.WeatheredWallGrey
	local weatheredMat = SchoolPalette.Materials.Plinth

	MapUtils.makeBoxM(
		model,
		"SouthWallLower",
		zm.x_min,
		southWallZ - HALF_WALL_T,
		zm.x_max - WALL_T,
		southWallZ + HALF_WALL_T,
		0.06,
		southSlotBot - 0.06,
		weatheredCol,
		weatheredMat,
		true
	)
	-- Dark mossy/water-stained weathered lower band + subtle patina patches along bottom of South wall
	MapUtils.makeBoxM(
		model,
		"SouthWallWeatherBase",
		zm.x_min,
		zm.z_max,
		zm.x_max - WALL_T,
		zm.z_max + 0.014,
		0.06,
		0.52,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		weatheredMat,
		false
	)
	for p = 1, 5 do
		local px1 = zm.x_min + (p - 0.85) * ((zm.width_m - WALL_T) / 5)
		local px2 = px1 + 1.15
		local patchH = 0.24 + (p % 3) * 0.14
		MapUtils.makeBoxM(
			model,
			"SouthWallMossPatch_" .. tostring(p),
			px1,
			zm.z_max,
			math.min(zm.x_max - WALL_T - 0.05, px2),
			zm.z_max + 0.011,
			0.58,
			patchH,
			SchoolPalette.Exterior.StairConcreteRiser,
			weatheredMat,
			false
		)
	end

	MapUtils.makeBoxM(
		model,
		"SouthWallUpper",
		zm.x_min,
		southWallZ - HALF_WALL_T,
		zm.x_max - WALL_T,
		southWallZ + HALF_WALL_T,
		southSlotTop,
		southRoofY - southSlotTop,
		weatheredCol,
		weatheredMat,
		true
	)

	-- 4 small horizontal dark vent slots near upper edge of South wall
	local sSpanX = zm.width_m - WALL_T
	local sMarginX = 1.45
	local sSlotW = 0.62
	local sGapX = (sSpanX - sMarginX * 2 - 4 * sSlotW) / 3
	local cursorX = zm.x_min
	for s = 1, 4 do
		local sa = zm.x_min + sMarginX + (s - 1) * (sSlotW + sGapX)
		local sb = sa + sSlotW
		if sa - cursorX > 0.02 then
			MapUtils.makeBoxM(
				model,
				"SouthWallPier_" .. tostring(s),
				cursorX,
				southWallZ - HALF_WALL_T,
				sa,
				southWallZ + HALF_WALL_T,
				southSlotBot,
				southSlotTop - southSlotBot,
				weatheredCol,
				weatheredMat,
				true
			)
		end
		MapUtils.makeBoxM(
			model,
			"SouthVentShadow_" .. tostring(s),
			sa,
			southWallZ - 0.03,
			sb,
			southWallZ + 0.03,
			southSlotBot,
			southSlotTop - southSlotBot,
			SchoolPalette.Exterior.FenceBlackTrim,
			weatheredMat,
			false
		)
		cursorX = sb
	end
	if (zm.x_max - WALL_T) - cursorX > 0.02 then
		MapUtils.makeBoxM(
			model,
			"SouthWallPier_End",
			cursorX,
			southWallZ - HALF_WALL_T,
			zm.x_max - WALL_T,
			southWallZ + HALF_WALL_T,
			southSlotBot,
			southSlotTop - southSlotBot,
			weatheredCol,
			weatheredMat,
			true
		)
	end

	-- Faded red & dusty blue "SELAMAT DATANG / DI SDN CIMPON" lettering on South exterior wall (photo 000809)
	local signW = math.min(7.80, sSpanX - 1.10)
	local signH = 1.18
	local southSignBoard = MapUtils.makePart(
		model,
		"SouthWelcomeWallText",
		Vector3.new(signW * STUDS, signH * STUDS, 0.016 * STUDS),
		CFrame.new(
			((zm.x_min + zm.x_max - WALL_T) / 2) * STUDS,
			1.28 * STUDS,
			(zm.z_max + 0.022) * STUDS
		),
		weatheredCol,
		weatheredMat,
		false,
		1
	)
	if
		not applySignImage(
			southSignBoard,
			Enum.NormalId.Back,
			AssetIds.BannersDanPapan.spanduk_selamat_datang,
			nil
		)
	then
		local sGui = Instance.new("SurfaceGui")
		sGui.Face = Enum.NormalId.Back
		sGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sGui.PixelsPerStud = 35
		sGui.AlwaysOnTop = false
		sGui.Parent = southSignBoard

		local line1 = Instance.new("TextLabel")
		line1.Name = "Line1"
		line1.Size = UDim2.fromScale(0.94, 0.46)
		line1.Position = UDim2.fromScale(0.03, 0.04)
		line1.BackgroundTransparency = 1
		line1.Text = "SELAMAT DATANG"
		line1.TextColor3 = SchoolPalette.Exterior.FadedRedText
		line1.TextScaled = true
		line1.Font = Enum.Font.GothamBlack
		line1.Parent = sGui

		local line2 = Instance.new("TextLabel")
		line2.Name = "Line2"
		line2.Size = UDim2.fromScale(0.90, 0.44)
		line2.Position = UDim2.fromScale(0.05, 0.50)
		line2.BackgroundTransparency = 1
		line2.Text = "DI SDN CIMPON"
		line2.TextColor3 = Color3.fromRGB(72, 102, 130)
		line2.TextScaled = true
		line2.Font = Enum.Font.GothamBlack
		line2.Parent = sGui
	end

	-- Low protective wheel curb on West end (North side stays open for bike entry)
	MapUtils.makeBoxM(
		model,
		"CurbWest",
		zm.x_min,
		zm.z_min,
		zm.x_min + 0.16,
		zm.z_max - WALL_T,
		0.06,
		0.14,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Slim steel support posts along the open North edge holding up the slanted asbestos roof
	local northPostXs = {
		zm.x_min + 0.18,
		zm.x_min + zm.width_m * 0.34,
		zm.x_min + zm.width_m * 0.67,
	}
	for idx, px in ipairs(northPostXs) do
		MapUtils.makeBoxM(
			model,
			"NorthPost_" .. tostring(idx),
			px - 0.07,
			zm.z_min + 0.08,
			px + 0.07,
			zm.z_min + 0.22,
			0.06,
			northRoofY - 0.06,
			SchoolPalette.Mushola.TowerSteel,
			SchoolPalette.Materials.Iron,
			true
		)
	end
	MapUtils.makeBoxM(
		model,
		"BeamNorth",
		zm.x_min,
		zm.z_min + 0.10,
		zm.x_max,
		zm.z_min + 0.22,
		northRoofY - 0.10,
		0.11,
		SchoolPalette.Mushola.TowerSteel,
		SchoolPalette.Materials.Iron,
		false
	)

	-- Slanted corrugated dark-grey asbestos roof pitching gently Southward (photo 000809)
	local roofRise = northRoofY - southRoofY
	local roofSpanZ = zm.depth_m + 0.58
	local roofSlopeLen = math.sqrt(roofSpanZ * roofSpanZ + roofRise * roofRise)
	local roofAngle = math.atan2(roofRise, roofSpanZ)
	local roofMidY = (northRoofY + southRoofY) / 2 + 0.06

	MapUtils.makePart(
		model,
		"AsbestosRoof",
		Vector3.new((zm.width_m + 0.45) * STUDS, 0.09 * STUDS, roofSlopeLen * STUDS),
		CFrame.new(zm.center_x_m * STUDS, roofMidY * STUDS, (zm.center_z_m + 0.04) * STUDS)
			* CFrame.Angles(roofAngle, 0, 0),
		SchoolPalette.Exterior.AsbestosGrey,
		ROOF_MATERIAL,
		true
	)
	local ribX = zm.x_min - 0.10
	local ribIdx = 0
	while ribX < zm.x_max + 0.12 do
		ribIdx += 1
		MapUtils.makePart(
			model,
			"AsbestosRib_" .. tostring(ribIdx),
			Vector3.new(0.08 * STUDS, 0.032 * STUDS, (roofSlopeLen - 0.04) * STUDS),
			CFrame.new(ribX * STUDS, (roofMidY + 0.055) * STUDS, (zm.center_z_m + 0.04) * STUDS)
				* CFrame.Angles(roofAngle, 0, 0),
			SchoolPalette.Exterior.StairConcreteRiser,
			ROOF_MATERIAL,
			false
		)
		ribX += 0.44
	end
end

function SchoolBuilder.build(parent: Folder, denah: any)
	local schoolFolder = MapUtils.ensureFolder(parent, "SchoolBuildings")

	buildSayapBarat(schoolFolder, denah)
	buildBackArea(schoolFolder, denah)
	-- Note: bangunan_utara is Rumah Tetangga Utara (exterior_only), built by NeighborhoodBuilder
	buildMushola(schoolFolder, denah)
	buildLibrary(schoolFolder, denah)
	buildBikeParking(schoolFolder, denah)
end

return SchoolBuilder
