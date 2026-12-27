--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local ExteriorBuilder = {}

local STUDS = MapUtils.m(1)

-- Place a cylinder oriented vertically along the Y axis (Roblox Cylinder axis is local X)
local function makeVerticalCylinderM(
	parent: Instance,
	name: string,
	cxM: number,
	baseYM: number,
	czM: number,
	diameterM: number,
	heightM: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(heightM * STUDS, diameterM * STUDS, diameterM * STUDS)
	p.CFrame = CFrame.new(cxM * STUDS, (baseYM + heightM / 2) * STUDS, czM * STUDS)
		* CFrame.Angles(0, 0, math.rad(90))
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Material = material
	p.CanCollide = if canCollide == nil then true else canCollide
	p.Parent = parent
	return p
end

local function makeSphereM(
	parent: Instance,
	name: string,
	cxM: number,
	cyM: number,
	czM: number,
	diameterM: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(diameterM * STUDS, diameterM * STUDS, diameterM * STUDS)
	p.CFrame = CFrame.new(cxM * STUDS, cyM * STUDS, czM * STUDS)
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Material = material
	p.CanCollide = if canCollide == nil then true else canCollide
	p.Parent = parent
	return p
end

-- Sculpted turquoise lotus-bud finial (mahkota toska, photo 09)
local function makeTurquoiseFinial(
	parent: Instance,
	name: string,
	cxM: number,
	baseYM: number,
	czM: number,
	scale: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local col = SchoolPalette.Gate.TurquoiseFinial
	local mat = SchoolPalette.Materials.Plinth

	-- Square pedestal base
	local baseW = 0.28 * scale
	local baseH = 0.08 * scale
	MapUtils.makeBoxM(
		model,
		"Pedestal",
		cxM - baseW / 2,
		czM - baseW / 2,
		cxM + baseW / 2,
		czM + baseW / 2,
		baseYM,
		baseH,
		col,
		mat,
		false
	)
	-- Neck ring
	local neckY = baseYM + baseH
	makeVerticalCylinderM(
		model,
		"NeckRing",
		cxM,
		neckY,
		czM,
		0.20 * scale,
		0.07 * scale,
		col,
		mat,
		false
	)
	-- Lower bulbous lotus body
	local bodyY = neckY + 0.05 * scale
	local bodyDiam = 0.28 * scale
	local bodyH = 0.26 * scale
	local body = Instance.new("Part")
	body.Name = "LotusBody"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(bodyDiam * STUDS, bodyH * STUDS, bodyDiam * STUDS)
	body.CFrame = CFrame.new(cxM * STUDS, (bodyY + bodyH / 2) * STUDS, czM * STUDS)
	body.Anchored = true
	body.Color = col
	body.Material = mat
	body.CanCollide = false
	body.Parent = model
	-- Upper lotus bud taper
	local budY = bodyY + bodyH * 0.72
	local budDiam = 0.16 * scale
	local budH = 0.18 * scale
	local bud = Instance.new("Part")
	bud.Name = "LotusBud"
	bud.Shape = Enum.PartType.Ball
	bud.Size = Vector3.new(budDiam * STUDS, budH * STUDS, budDiam * STUDS)
	bud.CFrame = CFrame.new(cxM * STUDS, (budY + budH / 2) * STUDS, czM * STUDS)
	bud.Anchored = true
	bud.Color = col
	bud.Material = mat
	bud.CanCollide = false
	bud.Parent = model
	-- Finial tip
	makeSphereM(model, "Tip", cxM, budY + budH + 0.02 * scale, czM, 0.07 * scale, col, mat, false)

	return model
end

local function makePillar(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	widthM: number,
	heightM: number,
	hasFinial: boolean,
	finialScale: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local hw = widthM / 2
	local plinthH = 0.42
	local capH = 0.16

	-- Black concrete plinth base
	local pw = hw + 0.04
	MapUtils.makeBoxM(
		model,
		"Plinth",
		xM - pw,
		zM - pw,
		xM + pw,
		zM + pw,
		0,
		plinthH,
		SchoolPalette.Gate.PlinthBlack,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Main mint square shaft
	local shaftH = math.max(0.4, heightM - plinthH - capH)
	MapUtils.makeBoxM(
		model,
		"Shaft",
		xM - hw,
		zM - hw,
		xM + hw,
		zM + hw,
		plinthH,
		shaftH,
		SchoolPalette.Gate.MintGreen,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Subtle decorative vertical inset panel on East & West faces
	local insetW = widthM * 0.48
	local insetH = math.max(0.25, shaftH - 0.36)
	local insetBaseY = plinthH + 0.18
	MapUtils.makeBoxM(
		model,
		"TrimEast",
		xM + hw - 0.01,
		zM - insetW / 2,
		xM + hw + 0.02,
		zM + insetW / 2,
		insetBaseY,
		insetH,
		SchoolPalette.Exterior.MintWallShade,
		SchoolPalette.Materials.Wall,
		false
	)
	MapUtils.makeBoxM(
		model,
		"TrimWest",
		xM - hw - 0.02,
		zM - insetW / 2,
		xM - hw + 0.01,
		zM + insetW / 2,
		insetBaseY,
		insetH,
		SchoolPalette.Exterior.MintWallShade,
		SchoolPalette.Materials.Wall,
		false
	)

	-- Stepped mint cap slab
	local cw = hw + 0.07
	MapUtils.makeBoxM(
		model,
		"CapLower",
		xM - cw * 0.92,
		zM - cw * 0.92,
		xM + cw * 0.92,
		zM + cw * 0.92,
		heightM - capH,
		capH * 0.5,
		SchoolPalette.Gate.MintGreen,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"CapUpper",
		xM - cw,
		zM - cw,
		xM + cw,
		zM + cw,
		heightM - capH * 0.5,
		capH * 0.5,
		SchoolPalette.Gate.MintGreen,
		SchoolPalette.Materials.Plinth,
		true
	)

	if hasFinial then
		makeTurquoiseFinial(model, "Finial", xM, heightM, zM, finialScale)
	end

	return model
end

local function buildCompoundGround(parent: Folder, denah: any)
	local folder = MapUtils.ensureFolder(parent, "Courtyard")

	-- Thick ground slab covering the full school compound (x = -20.0 .. 0.4, z = -29.5 .. 22.0)
	-- Top surface flush at y = 0.0
	MapUtils.makeBoxM(
		folder,
		"CompoundPavingSlab",
		-20.0,
		-29.5,
		0.4,
		22.0,
		-0.35,
		0.35,
		SchoolPalette.Courtyard.HexPavingGrey,
		SchoolPalette.Materials.Paving,
		true
	)

	-- Subtle perimeter border curb strips (flush, non-colliding)
	MapUtils.makeBoxM(
		folder,
		"WestCurbBorder",
		-9.30,
		-15.05,
		-9.12,
		7.74,
		-0.01,
		0.015,
		SchoolPalette.Courtyard.HexPavingBorder,
		SchoolPalette.Materials.Plinth,
		false
	)
	MapUtils.makeBoxM(
		folder,
		"EastFenceBorder",
		-0.28,
		-29.5,
		0.40,
		22.0,
		-0.01,
		0.015,
		SchoolPalette.Courtyard.HexPavingBorder,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- Subtle paving entrance apron through main gate
	local gate = MapUtils.getZoneById(denah, "gerbang_utama")
	local gateZMin = if gate then gate.meters.z_min else -2.37
	local gateZMax = if gate then gate.meters.z_max else 1.94
	MapUtils.makeBoxM(
		folder,
		"GateEntranceApron",
		-1.2,
		gateZMin,
		0.43,
		gateZMax,
		-0.005,
		0.012,
		SchoolPalette.Courtyard.ParkingConcrete,
		SchoolPalette.Materials.Court,
		false
	)

	-- 2024 green sports court rectangle centered inside halaman (x = -8.2 .. -1.2, z = -13.5 .. 5.5)
	local courtFolder = MapUtils.ensureFolder(folder, "SportsCourt")
	local cx1, cx2 = -8.2, -1.2
	local cz1, cz2 = -13.5, 5.5
	local courtCenterX = (cx1 + cx2) / 2
	local courtCenterZ = (cz1 + cz2) / 2

	MapUtils.makeBoxM(
		courtFolder,
		"GreenSurface",
		cx1,
		cz1,
		cx2,
		cz2,
		-0.005,
		0.02,
		SchoolPalette.Courtyard.SportsCourtGreen,
		SchoolPalette.Materials.Court,
		false
	)

	-- Crisp white court boundary lines & markings
	local lineCol = SchoolPalette.Courtyard.CourtLineWhite
	local lineMat = Enum.Material.SmoothPlastic
	local lineY = 0.005
	local lineH = 0.016
	local lineW = 0.09
	local lx1, lx2 = cx1 + 0.16, cx2 - 0.16
	local lz1, lz2 = cz1 + 0.16, cz2 - 0.16

	-- Outer perimeter
	MapUtils.makeBoxM(
		courtFolder,
		"LineNorth",
		lx1,
		lz1,
		lx2,
		lz1 + lineW,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false
	)
	MapUtils.makeBoxM(
		courtFolder,
		"LineSouth",
		lx1,
		lz2 - lineW,
		lx2,
		lz2,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false
	)
	MapUtils.makeBoxM(
		courtFolder,
		"LineWest",
		lx1,
		lz1,
		lx1 + lineW,
		lz2,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false
	)
	MapUtils.makeBoxM(
		courtFolder,
		"LineEast",
		lx2 - lineW,
		lz1,
		lx2,
		lz2,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false
	)

	-- Center line
	MapUtils.makeBoxM(
		courtFolder,
		"LineCenter",
		lx1,
		courtCenterZ - lineW / 2,
		lx2,
		courtCenterZ + lineW / 2,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false
	)

	-- Volleyball / badminton attack lines
	local attackOffset = 3.0
	MapUtils.makeBoxM(
		courtFolder,
		"LineAttackNorth",
		lx1,
		courtCenterZ - attackOffset - lineW / 2,
		lx2,
		courtCenterZ - attackOffset + lineW / 2,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false
	)
	MapUtils.makeBoxM(
		courtFolder,
		"LineAttackSouth",
		lx1,
		courtCenterZ + attackOffset - lineW / 2,
		lx2,
		courtCenterZ + attackOffset + lineW / 2,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false
	)

	-- Goal / key boxes at north and south ends
	local keyHalfW = 1.65
	local keyDepth = 2.0
	-- North key box
	MapUtils.makeBoxM(
		courtFolder,
		"KeyNorthLeft",
		courtCenterX - keyHalfW,
		lz1,
		courtCenterX - keyHalfW + lineW,
		lz1 + keyDepth,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false
	)
	MapUtils.makeBoxM(
		courtFolder,
		"KeyNorthRight",
		courtCenterX + keyHalfW - lineW,
		lz1,
		courtCenterX + keyHalfW,
		lz1 + keyDepth,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false
	)
	MapUtils.makeBoxM(
		courtFolder,
		"KeyNorthFront",
		courtCenterX - keyHalfW,
		lz1 + keyDepth - lineW,
		courtCenterX + keyHalfW,
		lz1 + keyDepth,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false
	)
	-- South key box
	MapUtils.makeBoxM(
		courtFolder,
		"KeySouthLeft",
		courtCenterX - keyHalfW,
		lz2 - keyDepth,
		courtCenterX - keyHalfW + lineW,
		lz2,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false
	)
	MapUtils.makeBoxM(
		courtFolder,
		"KeySouthRight",
		courtCenterX + keyHalfW - lineW,
		lz2 - keyDepth,
		courtCenterX + keyHalfW,
		lz2,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false
	)
	MapUtils.makeBoxM(
		courtFolder,
		"KeySouthFront",
		courtCenterX - keyHalfW,
		lz2 - keyDepth,
		courtCenterX + keyHalfW,
		lz2 - keyDepth + lineW,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false
	)

	-- Center circle (segmented crisp white ring)
	local circleRadius = 1.35
	local segments = 24
	local segLen = (2 * math.pi * circleRadius / segments) + 0.04
	for i = 1, segments do
		local angle = (i - 0.5) * (2 * math.pi / segments)
		local px = courtCenterX + math.cos(angle) * circleRadius
		local pz = courtCenterZ + math.sin(angle) * circleRadius
		local cf = CFrame.new(px * STUDS, (lineY + lineH / 2) * STUDS, pz * STUDS)
			* CFrame.Angles(0, -angle, 0)
		MapUtils.makePart(
			courtFolder,
			"CenterCircleSeg_" .. tostring(i),
			Vector3.new(lineW * STUDS, lineH * STUDS, segLen * STUDS),
			cf,
			lineCol,
			lineMat,
			false
		)
	end

	-- Center spot dot
	makeVerticalCylinderM(
		courtFolder,
		"CenterSpot",
		courtCenterX,
		lineY,
		courtCenterZ,
		0.22,
		lineH,
		lineCol,
		lineMat,
		false
	)

	-- Ceremony podium (concrete low block ~2.2 x 1.8 x 0.35 m, west-center facing East, photo 10)
	local podium = Instance.new("Model")
	podium.Name = "CeremonyPodium"
	podium.Parent = folder

	local podCX, podCZ = -7.45, -4.0
	local podDepthX = 1.8
	local podWidthZ = 2.2
	local podH = 0.35
	-- Dark lower skirt
	MapUtils.makeBoxM(
		podium,
		"PlinthSkirt",
		podCX - podDepthX / 2,
		podCZ - podWidthZ / 2,
		podCX + podDepthX / 2,
		podCZ + podWidthZ / 2,
		0,
		0.08,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- Main concrete block
	MapUtils.makeBoxM(
		podium,
		"Body",
		podCX - podDepthX / 2,
		podCZ - podWidthZ / 2,
		podCX + podDepthX / 2,
		podCZ + podWidthZ / 2,
		0.08,
		podH - 0.12,
		SchoolPalette.Courtyard.PodiumConcrete,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- Slight top lip cap
	MapUtils.makeBoxM(
		podium,
		"TopCap",
		podCX - podDepthX / 2 - 0.03,
		podCZ - podWidthZ / 2 - 0.03,
		podCX + podDepthX / 2 + 0.03,
		podCZ + podWidthZ / 2 + 0.03,
		podH - 0.04,
		0.04,
		SchoolPalette.Courtyard.PodiumConcrete,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- Ceremony mic stand just in front (east) of podium (photo 10)
	local micX, micZ = podCX + podDepthX / 2 + 0.25, podCZ
	makeVerticalCylinderM(
		podium,
		"MicBase",
		micX,
		0.01,
		micZ,
		0.26,
		0.04,
		SchoolPalette.Gate.WroughtIronBlack,
		SchoolPalette.Materials.Iron,
		false
	)
	makeVerticalCylinderM(
		podium,
		"MicPole",
		micX,
		0.05,
		micZ,
		0.03,
		1.38,
		SchoolPalette.Gate.WroughtIronBlack,
		SchoolPalette.Materials.Iron,
		false
	)
	makeSphereM(
		podium,
		"MicHead",
		micX,
		1.46,
		micZ,
		0.08,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Iron,
		false
	)

	-- White flagpole (~9.5 m) with black square concrete base (0.7 x 0.7 x 0.45 m)
	-- Beside west terrace edge near ruang_guru / kelas_5 (photos 02, 10)
	local flagModel = Instance.new("Model")
	flagModel.Name = "Flagpole"
	flagModel.Parent = folder

	local fpX, fpZ = -8.55, 1.45
	MapUtils.makeBoxM(
		flagModel,
		"Base",
		fpX - 0.35,
		fpZ - 0.35,
		fpX + 0.35,
		fpZ + 0.35,
		0,
		0.45,
		SchoolPalette.Courtyard.FlagpoleBaseBlack,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		flagModel,
		"BaseTopPlate",
		fpX - 0.26,
		fpZ - 0.26,
		fpX + 0.26,
		fpZ + 0.26,
		0.45,
		0.06,
		SchoolPalette.Courtyard.FlagpoleBaseBlack,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- Telescoping white pole segments to y = 9.5 m
	makeVerticalCylinderM(
		flagModel,
		"PoleLower",
		fpX,
		0.45,
		fpZ,
		0.11,
		3.55,
		SchoolPalette.Courtyard.FlagpoleWhite,
		SchoolPalette.Materials.Iron,
		true
	)
	makeVerticalCylinderM(
		flagModel,
		"PoleMid",
		fpX,
		4.00,
		fpZ,
		0.085,
		3.20,
		SchoolPalette.Courtyard.FlagpoleWhite,
		SchoolPalette.Materials.Iron,
		true
	)
	makeVerticalCylinderM(
		flagModel,
		"PoleUpper",
		fpX,
		7.20,
		fpZ,
		0.065,
		2.30,
		SchoolPalette.Courtyard.FlagpoleWhite,
		SchoolPalette.Materials.Iron,
		true
	)
	makeSphereM(
		flagModel,
		"PoleFinial",
		fpX,
		9.56,
		fpZ,
		0.14,
		SchoolPalette.SportEquipment.BasketRimOrange,
		SchoolPalette.Materials.Iron,
		false
	)

	-- Halyard rope
	makeVerticalCylinderM(
		flagModel,
		"HalyardRope",
		fpX + 0.08,
		1.35,
		fpZ,
		0.015,
		8.05,
		SchoolPalette.Exterior.TerracePillarWhite,
		Enum.Material.Fabric,
		false
	)

	-- Indonesian Red-and-White Flag (Sang Saka Merah Putih) near top, gently waved in 3 segments
	local flagTopY = 9.30
	local flagHalfH = 0.56
	local segWidths = { 0.60, 0.58, 0.55 }
	local segAngles = { 0.06, -0.10, 0.12 }
	local curX = fpX + 0.09
	local curZ = fpZ
	for i = 1, 3 do
		local w = segWidths[i]
		local ang = segAngles[i]
		local segCX = curX + math.cos(ang) * (w / 2)
		local segCZ = curZ + math.sin(ang) * (w / 2)
		local rot = CFrame.Angles(0, -ang, 0)
		MapUtils.makePart(
			flagModel,
			"FlagRed_" .. tostring(i),
			Vector3.new(w * STUDS, flagHalfH * STUDS, 0.03 * STUDS),
			CFrame.new(segCX * STUDS, (flagTopY - flagHalfH / 2) * STUDS, segCZ * STUDS) * rot,
			SchoolPalette.Courtyard.FlagRed,
			Enum.Material.Fabric,
			false
		)
		MapUtils.makePart(
			flagModel,
			"FlagWhite_" .. tostring(i),
			Vector3.new(w * STUDS, flagHalfH * STUDS, 0.03 * STUDS),
			CFrame.new(segCX * STUDS, (flagTopY - flagHalfH * 1.5) * STUDS, segCZ * STUDS) * rot,
			SchoolPalette.Courtyard.FlagWhite,
			Enum.Material.Fabric,
			false
		)
		curX = curX + math.cos(ang) * w
		curZ = curZ + math.sin(ang) * w
	end

	-- Low concrete planter beds along courtyard edge (west terrace corners & mushola corner)
	local planterFolder = MapUtils.ensureFolder(folder, "PlanterBeds")
	local function makePlanter(name: string, x1: number, z1: number, x2: number, z2: number)
		local pModel = Instance.new("Model")
		pModel.Name = name
		pModel.Parent = planterFolder

		local curbT = 0.09
		local curbH = 0.28
		local curbCol = SchoolPalette.Courtyard.PodiumConcrete
		local curbMat = SchoolPalette.Materials.Plinth

		-- 4 low concrete curb walls
		MapUtils.makeBoxM(pModel, "CurbN", x1, z1, x2, z1 + curbT, 0, curbH, curbCol, curbMat, true)
		MapUtils.makeBoxM(pModel, "CurbS", x1, z2 - curbT, x2, z2, 0, curbH, curbCol, curbMat, true)
		MapUtils.makeBoxM(
			pModel,
			"CurbW",
			x1,
			z1 + curbT,
			x1 + curbT,
			z2 - curbT,
			0,
			curbH,
			curbCol,
			curbMat,
			true
		)
		MapUtils.makeBoxM(
			pModel,
			"CurbE",
			x2 - curbT,
			z1 + curbT,
			x2,
			z2 - curbT,
			0,
			curbH,
			curbCol,
			curbMat,
			true
		)
		-- Soil fill
		MapUtils.makeBoxM(
			pModel,
			"Soil",
			x1 + curbT,
			z1 + curbT,
			x2 - curbT,
			z2 - curbT,
			0,
			curbH - 0.06,
			SchoolPalette.Surroundings.SawahEarthBrown,
			SchoolPalette.Materials.Earth,
			true
		)
		-- Low manicured shrubs along the bed
		local lenX = (x2 - x1) - curbT * 2
		local lenZ = (z2 - z1) - curbT * 2
		local count = math.max(2, math.floor(math.max(lenX, lenZ) / 0.55))
		for i = 1, count do
			local t = (i - 0.5) / count
			local sx = if lenX >= lenZ then (x1 + curbT + lenX * t) else (x1 + x2) / 2
			local sz = if lenZ > lenX then (z1 + curbT + lenZ * t) else (z1 + z2) / 2
			local d = 0.34 + (i % 2) * 0.08
			makeSphereM(
				pModel,
				"Shrub_" .. tostring(i),
				sx,
				curbH + d * 0.25,
				sz,
				d,
				SchoolPalette.Courtyard.TreeFoliage,
				SchoolPalette.Materials.Grass,
				false
			)
		end
	end

	-- Clear of doors, selasar_tengah, and sports court
	makePlanter("PlanterWestNorth", -9.20, -15.05, -8.40, -13.65)
	makePlanter("PlanterWestSouth", -9.20, 5.65, -8.40, 7.45)
	makePlanter("PlanterMusholaSW", -8.80, -15.10, -7.20, -14.35)
	makePlanter("PlanterMusholaSE", -3.20, -15.10, -1.60, -14.35)
	makePlanter("PlanterPerpusCorner", -2.20, 6.90, -0.70, 7.62)
end

-- Curved wing wall flanking the main gate with 3 vertical ventilation slot cutouts (photo 09)
local function makeWingWall(
	parent: Instance,
	name: string,
	xM: number,
	zStartM: number, -- inner edge attached to main gate pillar
	dirZ: number, -- -1 for North wing, +1 for South wing
	spanM: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local halfThick = 0.14
	local plinthH = 0.38
	local slotBottomY = 0.88
	local slotTopY = 1.92
	local slotWidth = 0.23
	local slotCenters = { 0.56, 1.08, 1.60 } -- distance from gate pillar along wing

	local function zRange(d1: number, d2: number): (number, number)
		local a = zStartM + dirZ * d1
		local b = zStartM + dirZ * d2
		return math.min(a, b), math.max(a, b)
	end

	-- Smooth S-curve top height from y = 2.86 near gate pillar down to y = 2.08 at outer wing pillar
	local function crestHeight(d: number): number
		local t = math.clamp(d / spanM, 0, 1)
		local smooth = t * t * (3 - 2 * t)
		return 2.86 - smooth * 0.78
	end

	-- Solid black plinth along full wing wall
	local pz1, pz2 = zRange(0, spanM)
	MapUtils.makeBoxM(
		model,
		"Plinth",
		xM - halfThick - 0.02,
		pz1,
		xM + halfThick + 0.02,
		pz2,
		0,
		plinthH,
		SchoolPalette.Gate.PlinthBlack,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Solid mint wall below slots
	MapUtils.makeBoxM(
		model,
		"LowerWall",
		xM - halfThick,
		pz1,
		xM + halfThick,
		pz2,
		plinthH,
		slotBottomY - plinthH,
		SchoolPalette.Gate.MintGreen,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Vertical piers between/outside the 3 ventilation slots
	local pierRanges = {
		{ 0, slotCenters[1] - slotWidth / 2 },
		{ slotCenters[1] + slotWidth / 2, slotCenters[2] - slotWidth / 2 },
		{ slotCenters[2] + slotWidth / 2, slotCenters[3] - slotWidth / 2 },
		{ slotCenters[3] + slotWidth / 2, spanM },
	}
	for i, r in ipairs(pierRanges) do
		local z1, z2 = zRange(r[1], r[2])
		MapUtils.makeBoxM(
			model,
			"Pier_" .. tostring(i),
			xM - halfThick,
			z1,
			xM + halfThick,
			z2,
			slotBottomY,
			slotTopY - slotBottomY,
			SchoolPalette.Gate.MintGreen,
			SchoolPalette.Materials.Wall,
			true
		)
	end

	-- Dark inner trim borders inside each vertical slot for crisp architectural depth
	for i, sc in ipairs(slotCenters) do
		local sz1, sz2 = zRange(sc - slotWidth / 2, sc + slotWidth / 2)
		MapUtils.makeBoxM(
			model,
			"SlotTrimBottom_" .. tostring(i),
			xM - halfThick,
			sz1,
			xM + halfThick,
			sz2,
			slotBottomY,
			0.04,
			SchoolPalette.Exterior.MintWallShade,
			SchoolPalette.Materials.Plinth,
			false
		)
		MapUtils.makeBoxM(
			model,
			"SlotTrimTop_" .. tostring(i),
			xM - halfThick,
			sz1,
			xM + halfThick,
			sz2,
			slotTopY - 0.04,
			0.04,
			SchoolPalette.Exterior.MintWallShade,
			SchoolPalette.Materials.Plinth,
			false
		)
	end

	-- Curved upper mint crest segments + coping rail above slotTopY
	local slices = 10
	local sliceD = spanM / slices
	for i = 1, slices do
		local d1 = (i - 1) * sliceD
		local d2 = i * sliceD
		local dMid = (d1 + d2) / 2
		local topY = crestHeight(dMid)
		local z1, z2 = zRange(d1, d2)
		MapUtils.makeBoxM(
			model,
			"UpperWall_" .. tostring(i),
			xM - halfThick,
			z1,
			xM + halfThick,
			z2,
			slotTopY,
			math.max(0.12, topY - slotTopY),
			SchoolPalette.Gate.MintGreen,
			SchoolPalette.Materials.Wall,
			true
		)
		-- Stepped curved coping lip
		local h1 = crestHeight(d1)
		local h2 = crestHeight(d2)
		local segSlopeLen = math.sqrt(sliceD * sliceD + (h2 - h1) * (h2 - h1)) + 0.04
		local pitch = math.atan2(h2 - h1, sliceD) * dirZ
		local midZ = (z1 + z2) / 2
		local midY = (h1 + h2) / 2 + 0.05
		MapUtils.makePart(
			model,
			"Coping_" .. tostring(i),
			Vector3.new((halfThick * 2 + 0.08) * STUDS, 0.11 * STUDS, segSlopeLen * STUDS),
			CFrame.new(xM * STUDS, midY * STUDS, midZ * STUDS) * CFrame.Angles(-pitch, 0, 0),
			SchoolPalette.Gate.MintGreen,
			SchoolPalette.Materials.Plinth,
			false
		)
	end

	return model
end

-- Black wrought-iron gate leaf hinged at (hingeX, hingeZ), swung cleanly open inward
local function makeGateLeaf(
	parent: Instance,
	name: string,
	hingeX: number,
	hingeZ: number,
	leafWidthM: number,
	swingDirection: Vector3 -- unit horizontal direction leaf extends from hinge when open
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local col = SchoolPalette.Gate.WroughtIronBlack
	local mat = SchoolPalette.Materials.Iron
	local baseY = 0.12
	local heightM = 1.88
	local topY = baseY + heightM
	local thick = 0.055

	local dir = Vector3.new(swingDirection.X, 0, swingDirection.Z).Unit
	local right = Vector3.new(-dir.Z, 0, dir.X)

	local function leafPart(
		pName: string,
		alongM: number,
		centerYM: number,
		lenAlongM: number,
		sizeYM: number,
		sizeThickM: number
	)
		local posM = Vector3.new(hingeX, centerYM, hingeZ) + dir * alongM
		local cf = CFrame.fromMatrix(posM * STUDS, right, Vector3.new(0, 1, 0), -dir)
		MapUtils.makePart(
			model,
			pName,
			Vector3.new(sizeThickM * STUDS, sizeYM * STUDS, lenAlongM * STUDS),
			cf,
			col,
			mat,
			true
		)
	end

	-- Outer vertical stiles
	leafPart("StileHinge", 0.03, baseY + heightM / 2, 0.06, heightM, thick)
	leafPart("StileOuter", leafWidthM - 0.03, baseY + heightM / 2, 0.06, heightM, thick)

	-- Horizontal rails
	leafPart("RailBottom", leafWidthM / 2, baseY + 0.04, leafWidthM, 0.06, thick)
	leafPart("RailLowerBand", leafWidthM / 2, baseY + 0.42, leafWidthM, 0.045, thick * 0.9)
	leafPart("RailMid", leafWidthM / 2, baseY + heightM * 0.56, leafWidthM, 0.045, thick * 0.9)
	leafPart("RailTop", leafWidthM / 2, topY - 0.04, leafWidthM, 0.06, thick)

	-- Vertical iron bars + pointed spear tips
	local barCount = 12
	for i = 1, barCount do
		local along = (i / (barCount + 1)) * leafWidthM
		leafPart("Bar_" .. tostring(i), along, baseY + heightM / 2, 0.03, heightM - 0.08, 0.03)
		leafPart("Tip_" .. tostring(i), along, topY + 0.06, 0.04, 0.14, 0.04)
	end

	return model
end

local function buildMainGate(parent: Folder, denah: any)
	local folder = MapUtils.ensureFolder(parent, "MainGate")

	local gate = MapUtils.getZoneById(denah, "gerbang_utama")
	local zNorth = if gate then gate.meters.z_min else -2.37
	local zSouth = if gate then gate.meters.z_max else 1.94
	local zCenter = (zNorth + zSouth) / 2
	local gateX = 0.0
	local pillarW = 0.56
	local pillarH = 3.45

	local northPillarZ = zNorth - pillarW / 2
	local southPillarZ = zSouth + pillarW / 2

	-- Two sturdy mint-green square gate pillars with turquoise lotus finials
	makePillar(folder, "PillarNorth", gateX, northPillarZ, pillarW, pillarH, true, 1.25)
	makePillar(folder, "PillarSouth", gateX, southPillarZ, pillarW, pillarH, true, 1.25)

	-- Overhead mint-green concrete beam connecting the two pillars (y = 2.95 .. 3.55 m)
	local beamHalfThick = 0.25
	local beamBottomY = 2.95
	local beamTopY = 3.55
	MapUtils.makeBoxM(
		folder,
		"OverheadBeam",
		gateX - beamHalfThick,
		northPillarZ,
		gateX + beamHalfThick,
		southPillarZ,
		beamBottomY,
		beamTopY - beamBottomY,
		SchoolPalette.Gate.MintGreen,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- Slight top coping lip across beam
	MapUtils.makeBoxM(
		folder,
		"OverheadCoping",
		gateX - beamHalfThick - 0.04,
		northPillarZ,
		gateX + beamHalfThick + 0.04,
		southPillarZ,
		beamTopY,
		0.12,
		SchoolPalette.Gate.MintGreen,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Gentle arched underside soffit haunches at both corners
	local archSteps = 5
	local haunchSpan = 0.90
	local haunchDrop = 0.36
	for _, side in ipairs({
		{ zInner = zNorth, dir = 1, name = "North" },
		{ zInner = zSouth, dir = -1, name = "South" },
	}) do
		for i = 1, archSteps do
			local t = (i - 1) / archSteps
			local dropH = haunchDrop * (1 - t) * (1 - t)
			if dropH > 0.03 then
				local za = side.zInner + side.dir * (t * haunchSpan)
				local zb = side.zInner + side.dir * ((t + 1 / archSteps) * haunchSpan)
				MapUtils.makeBoxM(
					folder,
					"ArchHaunch" .. side.name .. "_" .. tostring(i),
					gateX - beamHalfThick + 0.01,
					math.min(za, zb),
					gateX + beamHalfThick - 0.01,
					math.max(za, zb),
					beamBottomY - dropH,
					dropH + 0.02,
					SchoolPalette.Gate.MintGreen,
					SchoolPalette.Materials.Plinth,
					false
				)
			end
		end
	end

	-- Blue raised text signs on both East (+X) and West (-X) faces of overhead beam
	local signW = (zSouth - zNorth) - 0.08
	local signH = 0.46
	local signCenterY = (beamBottomY + beamTopY) / 2
	MapUtils.makeSign(
		folder,
		"ArchSignEast",
		Vector3.new(0.06 * STUDS, signH * STUDS, signW * STUDS),
		CFrame.new((gateX + beamHalfThick + 0.03) * STUDS, signCenterY * STUDS, zCenter * STUDS),
		SchoolPalette.Gate.MintGreen,
		SchoolPalette.Gate.ArchTextBlue,
		"SELAMAT DATANG DI SDN CIMPON",
		Enum.NormalId.Right,
		Enum.Font.GothamBold
	)
	MapUtils.makeSign(
		folder,
		"ArchSignWest",
		Vector3.new(0.06 * STUDS, signH * STUDS, signW * STUDS),
		CFrame.new((gateX - beamHalfThick - 0.03) * STUDS, signCenterY * STUDS, zCenter * STUDS),
		SchoolPalette.Gate.MintGreen,
		SchoolPalette.Gate.ArchTextBlue,
		"SELAMAT DATANG DI SDN CIMPON",
		Enum.NormalId.Left,
		Enum.Font.GothamBold
	)

	-- Round hanging lamp suspended underneath arch center (soft PointLight)
	local lampModel = Instance.new("Model")
	lampModel.Name = "HangingLamp"
	lampModel.Parent = folder

	makeVerticalCylinderM(
		lampModel,
		"Rod",
		gateX,
		2.66,
		zCenter,
		0.04,
		0.30,
		SchoolPalette.Gate.WroughtIronBlack,
		SchoolPalette.Materials.Iron,
		false
	)
	makeVerticalCylinderM(
		lampModel,
		"Shade",
		gateX,
		2.64,
		zCenter,
		0.36,
		0.06,
		SchoolPalette.Gate.WroughtIronBlack,
		SchoolPalette.Materials.Iron,
		false
	)
	local globe = makeSphereM(
		lampModel,
		"Globe",
		gateX,
		2.54,
		zCenter,
		0.24,
		SchoolPalette.Gate.LampGlobe,
		SchoolPalette.Materials.Lamp,
		false
	)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 236, 194)
	light.Brightness = 1.6
	light.Range = 18
	light.Shadows = true
	light.Parent = globe

	-- Curved wing walls flanking both north and south sides with 3 vertical ventilation slots
	local wingSpan = 2.60
	makeWingWall(folder, "WingWallNorth", gateX, northPillarZ - pillarW / 2, -1, wingSpan)
	makeWingWall(folder, "WingWallSouth", gateX, southPillarZ + pillarW / 2, 1, wingSpan)

	-- Outer wing pillars with turquoise lotus finials
	local outerWingPillarW = 0.44
	local outerWingPillarH = 2.28
	local northWingEndZ = northPillarZ - pillarW / 2 - wingSpan - outerWingPillarW / 2
	local southWingEndZ = southPillarZ + pillarW / 2 + wingSpan + outerWingPillarW / 2
	makePillar(
		folder,
		"WingPillarNorth",
		gateX,
		northWingEndZ,
		outerWingPillarW,
		outerWingPillarH,
		true,
		0.95
	)
	makePillar(
		folder,
		"WingPillarSouth",
		gateX,
		southWingEndZ,
		outerWingPillarW,
		outerWingPillarH,
		true,
		0.95
	)

	-- Two black wrought-iron gate leaves swung open cleanly inward (-X) so players walk right through
	makeGateLeaf(folder, "GateLeafNorth", -0.22, zNorth + 0.04, 2.02, Vector3.new(-0.99, 0, 0.10))
	makeGateLeaf(folder, "GateLeafSouth", -0.22, zSouth - 0.04, 2.02, Vector3.new(-0.99, 0, -0.10))

	return northWingEndZ, southWingEndZ, outerWingPillarW
end

-- Standard wrought-iron & mint fence bay between two pillars
local function makeRailingFenceBay(
	parent: Instance,
	name: string,
	xM: number,
	z1: number,
	z2: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local plinthH = 0.36
	local lowWallTopY = 0.88
	local railTopY = 1.66
	local capTopY = 1.82
	local ironCol = SchoolPalette.Gate.WroughtIronBlack
	local ironMat = SchoolPalette.Materials.Iron

	-- Black plinth
	MapUtils.makeBoxM(
		model,
		"Plinth",
		xM - 0.14,
		z1,
		xM + 0.14,
		z2,
		0,
		plinthH,
		SchoolPalette.Gate.PlinthBlack,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- Lower mint wall
	MapUtils.makeBoxM(
		model,
		"LowerWall",
		xM - 0.11,
		z1,
		xM + 0.11,
		z2,
		plinthH,
		lowWallTopY - plinthH,
		SchoolPalette.Gate.MintGreen,
		SchoolPalette.Materials.Wall,
		true
	)
	-- Solid mint coping beam on top
	MapUtils.makeBoxM(
		model,
		"TopBeam",
		xM - 0.13,
		z1,
		xM + 0.13,
		z2,
		railTopY,
		capTopY - railTopY,
		SchoolPalette.Gate.MintGreen,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Wrought-iron horizontal bars
	MapUtils.makeBoxM(
		model,
		"IronBottom",
		xM - 0.03,
		z1,
		xM + 0.03,
		z2,
		lowWallTopY,
		0.06,
		ironCol,
		ironMat,
		true
	)
	MapUtils.makeBoxM(
		model,
		"IronMid",
		xM - 0.035,
		z1,
		xM + 0.035,
		z2,
		(lowWallTopY + railTopY) / 2 - 0.025,
		0.05,
		ironCol,
		ironMat,
		false
	)
	MapUtils.makeBoxM(
		model,
		"IronTop",
		xM - 0.03,
		z1,
		xM + 0.03,
		z2,
		railTopY - 0.06,
		0.06,
		ironCol,
		ironMat,
		true
	)

	-- Vertical wrought-iron balusters
	local span = z2 - z1
	local balCount = math.max(4, math.floor(span / 0.20))
	for i = 1, balCount - 1 do
		local bz = z1 + (i / balCount) * span
		MapUtils.makeBoxM(
			model,
			"Baluster_" .. tostring(i),
			xM - 0.02,
			bz - 0.02,
			xM + 0.02,
			bz + 0.02,
			lowWallTopY + 0.04,
			railTopY - lowWallTopY - 0.08,
			ironCol,
			ironMat,
			false
		)
	end

	return model
end

-- Solid transition wall with 3 small dark square cutout windows (matching photo 09)
local function makeSquareWindowFenceBay(
	parent: Instance,
	name: string,
	xM: number,
	z1: number,
	z2: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local plinthH = 0.36
	local winBottomY = 0.96
	local winTopY = 1.32
	local wallTopY = 1.80
	local capTopY = 1.94
	local halfThick = 0.12

	-- Black plinth
	MapUtils.makeBoxM(
		model,
		"Plinth",
		xM - 0.14,
		z1,
		xM + 0.14,
		z2,
		0,
		plinthH,
		SchoolPalette.Gate.PlinthBlack,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- Mint wall below square windows
	MapUtils.makeBoxM(
		model,
		"LowerWall",
		xM - halfThick,
		z1,
		xM + halfThick,
		z2,
		plinthH,
		winBottomY - plinthH,
		SchoolPalette.Gate.MintGreen,
		SchoolPalette.Materials.Wall,
		true
	)
	-- Mint wall above square windows
	MapUtils.makeBoxM(
		model,
		"UpperWall",
		xM - halfThick,
		z1,
		xM + halfThick,
		z2,
		winTopY,
		wallTopY - winTopY,
		SchoolPalette.Gate.MintGreen,
		SchoolPalette.Materials.Wall,
		true
	)
	-- Top coping cap
	MapUtils.makeBoxM(
		model,
		"TopCap",
		xM - 0.15,
		z1,
		xM + 0.15,
		z2,
		wallTopY,
		capTopY - wallTopY,
		SchoolPalette.Gate.MintGreen,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- 3 square dark cutout windows spaced evenly
	local span = z2 - z1
	local winW = 0.32
	local step = span / 3
	local cursor = z1
	for i = 1, 3 do
		local center = z1 + (i - 0.5) * step
		local wStart = center - winW / 2
		local wEnd = center + winW / 2
		if wStart > cursor then
			MapUtils.makeBoxM(
				model,
				"Pier_" .. tostring(i),
				xM - halfThick,
				cursor,
				xM + halfThick,
				wStart,
				winBottomY,
				winTopY - winBottomY,
				SchoolPalette.Gate.MintGreen,
				SchoolPalette.Materials.Wall,
				true
			)
		end
		-- Dark recessed window frame perimeter
		MapUtils.makeBoxM(
			model,
			"WinFrameB_" .. tostring(i),
			xM - halfThick,
			wStart,
			xM + halfThick,
			wEnd,
			winBottomY,
			0.04,
			SchoolPalette.Gate.PlinthBlack,
			SchoolPalette.Materials.Plinth,
			false
		)
		MapUtils.makeBoxM(
			model,
			"WinFrameT_" .. tostring(i),
			xM - halfThick,
			wStart,
			xM + halfThick,
			wEnd,
			winTopY - 0.04,
			0.04,
			SchoolPalette.Gate.PlinthBlack,
			SchoolPalette.Materials.Plinth,
			false
		)
		cursor = wEnd
	end
	if cursor < z2 then
		MapUtils.makeBoxM(
			model,
			"Pier_4",
			xM - halfThick,
			cursor,
			xM + halfThick,
			z2,
			winBottomY,
			winTopY - winBottomY,
			SchoolPalette.Gate.MintGreen,
			SchoolPalette.Materials.Wall,
			true
		)
	end

	return model
end

local function buildEastPerimeterFence(
	parent: Folder,
	northWingEndZ: number,
	southWingEndZ: number,
	outerWingPillarW: number
)
	local folder = MapUtils.ensureFolder(parent, "EastPerimeterFence")
	local fenceX = 0.0
	local pillarW = 0.42
	local pillarH = 2.02

	-- NORTH SECTION: from north wing pillar up to z = -29.3
	local northEdge = northWingEndZ - outerWingPillarW / 2
	local northTransEnd = northEdge - 2.60
	makeSquareWindowFenceBay(folder, "NorthTransitionSlots", fenceX, northTransEnd, northEdge)

	local northTransPillarZ = northTransEnd - pillarW / 2
	makePillar(folder, "NorthPillar_0", fenceX, northTransPillarZ, pillarW, pillarH, true, 0.85)

	local northStart = northTransPillarZ - pillarW / 2
	local northLimit = -29.29
	local northBays = 7
	local northBayStep = (northStart - northLimit) / northBays
	for i = 1, northBays do
		local bayZMax = northStart - (i - 1) * northBayStep
		local bayZMin = northStart - i * northBayStep + pillarW / 2
		local nextPillarZ = northStart - i * northBayStep
		makeRailingFenceBay(
			folder,
			"NorthBay_" .. tostring(i),
			fenceX,
			bayZMin,
			bayZMax - (if i == 1 then 0 else pillarW / 2)
		)
		makePillar(
			folder,
			"NorthPillar_" .. tostring(i),
			fenceX,
			nextPillarZ,
			pillarW,
			pillarH,
			true,
			0.85
		)
	end

	-- Small corner return wall heading west at north-east corner
	MapUtils.makeBoxM(
		folder,
		"NorthCornerReturnPlinth",
		-2.2,
		northLimit - 0.14,
		0.14,
		northLimit + 0.14,
		0,
		0.36,
		SchoolPalette.Gate.PlinthBlack,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		folder,
		"NorthCornerReturnWall",
		-2.2,
		northLimit - 0.11,
		0.11,
		northLimit + 0.11,
		0.36,
		1.44,
		SchoolPalette.Gate.MintGreen,
		SchoolPalette.Materials.Wall,
		true
	)

	-- SOUTH SECTION: from south wing pillar down to Perpustakaan end (z = 16.90), open gap for bike parking, corner pillar at z = 21.75
	local southEdge = southWingEndZ + outerWingPillarW / 2
	local southTransEnd = southEdge + 2.60
	makeSquareWindowFenceBay(folder, "SouthTransitionSlots", fenceX, southEdge, southTransEnd)

	local southTransPillarZ = southTransEnd + pillarW / 2
	makePillar(folder, "SouthPillar_0", fenceX, southTransPillarZ, pillarW, pillarH, true, 0.85)

	local southStart = southTransPillarZ + pillarW / 2
	local southPerpusEnd = 16.90
	local southBays = 3
	local southBayStep = (southPerpusEnd - southStart) / southBays
	for i = 1, southBays do
		local bayZMin = southStart + (i - 1) * southBayStep + (if i == 1 then 0 else pillarW / 2)
		local nextPillarZ = southStart + i * southBayStep
		local bayZMax = nextPillarZ - pillarW / 2
		makeRailingFenceBay(folder, "SouthBay_" .. tostring(i), fenceX, bayZMin, bayZMax)
		makePillar(
			folder,
			"SouthPillar_" .. tostring(i),
			fenceX,
			nextPillarZ,
			pillarW,
			pillarH,
			true,
			0.85
		)
	end

	-- Bike parking opening (z = 17.11 .. 20.80 clear) with sturdy south-east corner pillar
	local southCornerZ = 21.75
	makePillar(folder, "SouthCornerPillar", fenceX, southCornerZ, pillarW, pillarH, true, 0.85)
	MapUtils.makeBoxM(
		folder,
		"SouthCornerStubPlinth",
		fenceX - 0.14,
		20.85,
		fenceX + 0.14,
		southCornerZ - pillarW / 2,
		0,
		0.36,
		SchoolPalette.Gate.PlinthBlack,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		folder,
		"SouthCornerStubWall",
		fenceX - 0.11,
		20.85,
		fenceX + 0.11,
		southCornerZ - pillarW / 2,
		0.36,
		1.30,
		SchoolPalette.Gate.MintGreen,
		SchoolPalette.Materials.Wall,
		true
	)
end

-- Identity signs facing East road just south of the main gate (photo 09)
local function buildIdentitySigns(parent: Folder)
	local folder = MapUtils.ensureFolder(parent, "IdentitySigns")
	local signX = -0.35
	local postCol = SchoolPalette.Gate.WroughtIronBlack
	local postMat = SchoolPalette.Materials.Iron

	local function makeFramedSignOnPosts(
		name: string,
		z1: number,
		z2: number,
		bottomY: number,
		heightM: number,
		bgColor: Color3,
		borderColor: Color3,
		textColor: Color3,
		text: string
	)
		local m = Instance.new("Model")
		m.Name = name
		m.Parent = folder

		local cz = (z1 + z2) / 2
		local widthM = z2 - z1
		local cy = bottomY + heightM / 2

		-- Two steel support posts anchored to ground
		makeVerticalCylinderM(
			m,
			"PostNorth",
			signX - 0.04,
			0,
			z1 + 0.25,
			0.06,
			bottomY + heightM * 0.85,
			postCol,
			postMat,
			true
		)
		makeVerticalCylinderM(
			m,
			"PostSouth",
			signX - 0.04,
			0,
			z2 - 0.25,
			0.06,
			bottomY + heightM * 0.85,
			postCol,
			postMat,
			true
		)

		-- Outer frame backing
		MapUtils.makeBoxM(
			m,
			"FrameBacking",
			signX - 0.04,
			z1 - 0.04,
			signX + 0.02,
			z2 + 0.04,
			bottomY - 0.04,
			heightM + 0.08,
			borderColor,
			Enum.Material.SmoothPlastic,
			false
		)

		-- East-facing SurfaceGui signboard
		MapUtils.makeSign(
			m,
			"BoardFace",
			Vector3.new(0.05 * STUDS, heightM * STUDS, widthM * STUDS),
			CFrame.new((signX + 0.03) * STUDS, cy * STUDS, cz * STUDS),
			bgColor,
			textColor,
			text,
			Enum.NormalId.Right,
			Enum.Font.GothamBold
		)
	end

	-- 1. Sekolah Ramah Anak sign closest to south wing pillar
	makeFramedSignOnPosts(
		"SekolahRamahAnakSign",
		5.75,
		7.95,
		2.02,
		1.02,
		SchoolPalette.Exterior.SignBackground,
		SchoolPalette.Courtyard.SportsCourtGreen,
		SchoolPalette.Exterior.SignTextBlue,
		"SEKOLAH RAMAH ANAK\nSD NEGERI CIMPON"
	)

	-- Accent color header stripe on Sekolah Ramah Anak board
	MapUtils.makeBoxM(
		folder,
		"SRAHeaderStripe",
		signX + 0.055,
		5.75,
		signX + 0.075,
		7.95,
		2.97,
		0.07,
		SchoolPalette.SportEquipment.ConeOrange,
		Enum.Material.SmoothPlastic,
		false
	)

	-- 2. Main white identity signboard row
	makeFramedSignOnPosts(
		"SchoolIdentityBoard",
		8.65,
		11.85,
		1.96,
		1.08,
		SchoolPalette.Exterior.SignBackground,
		SchoolPalette.Gate.TurquoiseFinial,
		SchoolPalette.Exterior.SignTextBlue,
		"SD NEGERI CIMPON\nNPSN 20400659\nTERAKREDITASI A"
	)

	-- 3. Perpustakaan Tunas Ilmu small board
	makeFramedSignOnPosts(
		"LibraryBoard",
		12.05,
		14.20,
		1.96,
		1.08,
		SchoolPalette.Exterior.SignBackground,
		SchoolPalette.Mushola.BrightGreenWall,
		SchoolPalette.Mushola.BrightGreenWall,
		"PERPUSTAKAAN\nTUNAS ILMU"
	)
end

local function buildSpawnLocation(parent: Folder)
	local spawnPos = Vector3.new(-1.6, 0.05, -0.2) * STUDS
	local targetWest = spawnPos + Vector3.new(-1, 0, 0)

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "MainSpawn"
	spawn.Size = Vector3.new(1.2 * STUDS, 0.1 * STUDS, 1.2 * STUDS)
	spawn.CFrame = CFrame.lookAt(spawnPos, targetWest)
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Enabled = true
	spawn.Parent = parent
end

function ExteriorBuilder.build(parent: Folder, denah: any)
	buildCompoundGround(parent, denah)
	local northWingEndZ, southWingEndZ, outerWingPillarW = buildMainGate(parent, denah)
	buildEastPerimeterFence(parent, northWingEndZ, southWingEndZ, outerWingPillarW)
	buildIdentitySigns(parent)
	buildSpawnLocation(parent)
end

return ExteriorBuilder
