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

local ExteriorBuilder = {}

local STUDS = Config.STUDS_PER_METER

type LayoutMetrics = {
	roadXMin: number,
	roadY: number,
	fenceX: number,
	gateXMin: number,
	gateXMax: number,
	gateZMin: number,
	gateZMax: number,
	gateCenterZ: number,
	gatePillarW: number,
	northGatePillarZ: number,
	southGatePillarZ: number,
	gateOpenZMin: number,
	gateOpenZMax: number,
	backMinX: number,
	northMinZ: number,
	southParkZMin: number,
	southParkZMax: number,
	southParkXMax: number,
	halaman: MapUtils.ZoneDef,
	selasar: MapUtils.ZoneDef,
	kelas4: MapUtils.ZoneDef?,
	kelas5: MapUtils.ZoneDef?,
	kelas6: MapUtils.ZoneDef?,
	ruangGuru: MapUtils.ZoneDef?,
	mushola: MapUtils.ZoneDef,
	olahraga: MapUtils.ZoneDef,
	sayapSelatan: MapUtils.ZoneDef,
	parkiran: MapUtils.ZoneDef,
}

local function requireZone(denah: any, id: string): MapUtils.ZoneDef
	local z = MapUtils.getZoneById(denah, id)
	assert(z ~= nil, "Missing required zone in denah: " .. id)
	return z
end

local function computeLayout(denah: any): LayoutMetrics
	local jalan = requireZone(denah, "jalan_depan")
	local gerbang = requireZone(denah, "gerbang_utama")
	local halaman = requireZone(denah, "halaman")
	local selasar = requireZone(denah, "selasar_tengah")
	local mushola = requireZone(denah, "mushola")
	local olahraga = requireZone(denah, "ruang_alat_olahraga")
	local sayapSelatan = requireZone(denah, "sayap_selatan")
	local parkiran = requireZone(denah, "parkiran_sepeda")

	local dapur = MapUtils.getZoneById(denah, "dapur")
	local kantin = MapUtils.getZoneById(denah, "kantin")
	local toilet = MapUtils.getZoneById(denah, "toilet_belakang")

	local backMinX = olahraga.meters.x_min
	for _, z in ipairs({ dapur, kantin, toilet }) do
		if z ~= nil and z.meters.x_min < backMinX then
			backMinX = z.meters.x_min
		end
	end

	local roadXMin = jalan.meters.x_min
	local roadY = jalan.floor_elevation_m or Config.ROAD_ELEVATION_M
	local fenceX = roadXMin - 0.30

	local gatePillarW = 0.58
	local gateZMin = gerbang.meters.z_min
	local gateZMax = gerbang.meters.z_max
	local northGatePillarZ = gateZMin + gatePillarW / 2
	local southGatePillarZ = gateZMax - gatePillarW / 2
	local gateOpenZMin = gateZMin + gatePillarW
	local gateOpenZMax = gateZMax - gatePillarW

	return {
		roadXMin = roadXMin,
		roadY = roadY,
		fenceX = fenceX,
		gateXMin = gerbang.meters.x_min,
		gateXMax = gerbang.meters.x_max,
		gateZMin = gateZMin,
		gateZMax = gateZMax,
		gateCenterZ = gerbang.meters.center_z_m,
		gatePillarW = gatePillarW,
		northGatePillarZ = northGatePillarZ,
		southGatePillarZ = southGatePillarZ,
		gateOpenZMin = gateOpenZMin,
		gateOpenZMax = gateOpenZMax,
		backMinX = backMinX,
		northMinZ = math.min(mushola.meters.z_min, olahraga.meters.z_min),
		southParkZMin = parkiran.meters.z_min,
		southParkZMax = parkiran.meters.z_max,
		southParkXMax = parkiran.meters.x_max,
		halaman = halaman,
		selasar = selasar,
		kelas4 = MapUtils.getZoneById(denah, "kelas_4"),
		kelas5 = MapUtils.getZoneById(denah, "kelas_5"),
		kelas6 = MapUtils.getZoneById(denah, "kelas_6"),
		ruangGuru = MapUtils.getZoneById(denah, "ruang_guru"),
		mushola = mushola,
		olahraga = olahraga,
		sayapSelatan = sayapSelatan,
		parkiran = parkiran,
	}
end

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

-- Place a beam connecting two 3D points in meters (used for crisp limasan white hip ribs)
local function makeBeamBetweenM(
	parent: Instance,
	name: string,
	p1M: Vector3,
	p2M: Vector3,
	widthM: number,
	heightM: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): Part
	local delta = p2M - p1M
	local lenM = delta.Magnitude
	local midM = (p1M + p2M) / 2
	local cf = CFrame.lookAt(midM * STUDS, p2M * STUDS)
	return MapUtils.makePart(
		parent,
		name,
		Vector3.new(widthM * STUDS, heightM * STUDS, (lenM + 0.04) * STUDS),
		cf,
		color,
		material,
		if canCollide == nil then false else canCollide
	)
end

-- Stepped white pyramid cap base + sculpted vivid-lime lotus finial (000858 & 000905)
local function makeSteppedWhiteLimeFinial(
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

	local whiteCol = SchoolPalette.Gate.FinialWhiteBase
	local limeCol = SchoolPalette.Gate.FinialLimeTip
	local mat = SchoolPalette.Materials.Plinth

	local tiers = {
		{ w = 0.50 * scale, h = 0.055 * scale },
		{ w = 0.39 * scale, h = 0.055 * scale },
		{ w = 0.28 * scale, h = 0.055 * scale },
	}
	local curY = baseYM
	for i, tier in ipairs(tiers) do
		local hw = tier.w / 2
		MapUtils.makeBoxM(
			model,
			"WhiteBase_" .. tostring(i),
			cxM - hw,
			czM - hw,
			cxM + hw,
			czM + hw,
			curY,
			tier.h,
			whiteCol,
			mat,
			false
		)
		curY = curY + tier.h
	end

	local neckH = 0.045 * scale
	makeVerticalCylinderM(
		model,
		"LimeNeck",
		cxM,
		curY,
		czM,
		0.20 * scale,
		neckH,
		limeCol,
		mat,
		false
	)
	curY = curY + neckH * 0.7

	local bodyDiam = 0.22 * scale
	local bodyH = 0.16 * scale
	local body = Instance.new("Part")
	body.Name = "LotusBody"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.new(bodyDiam * STUDS, bodyH * STUDS, bodyDiam * STUDS)
	body.CFrame = CFrame.new(cxM * STUDS, (curY + bodyH / 2) * STUDS, czM * STUDS)
	body.Anchored = true
	body.TopSurface = Enum.SurfaceType.Smooth
	body.BottomSurface = Enum.SurfaceType.Smooth
	body.Color = limeCol
	body.Material = mat
	body.CanCollide = false
	body.Parent = model

	local budY = curY + bodyH * 0.65
	local budDiam = 0.13 * scale
	local budH = 0.14 * scale
	local bud = Instance.new("Part")
	bud.Name = "LotusBud"
	bud.Shape = Enum.PartType.Ball
	bud.Size = Vector3.new(budDiam * STUDS, budH * STUDS, budDiam * STUDS)
	bud.CFrame = CFrame.new(cxM * STUDS, (budY + budH / 2) * STUDS, czM * STUDS)
	bud.Anchored = true
	bud.TopSurface = Enum.SurfaceType.Smooth
	bud.BottomSurface = Enum.SurfaceType.Smooth
	bud.Color = limeCol
	bud.Material = mat
	bud.CanCollide = false
	bud.Parent = model

	makeSphereM(
		model,
		"LotusTip",
		cxM,
		budY + budH + 0.01 * scale,
		czM,
		0.055 * scale,
		limeCol,
		mat,
		false
	)

	return model
end

-- Vivid lime green fence pillar seated on retaining plinth (Y = -0.15 .. roadY) up to topYM
local function makeFencePillar(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	widthM: number,
	roadYM: number,
	topYM: number,
	finialScale: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local hw = widthM / 2
	local trimCol = SchoolPalette.Exterior.FenceBlackTrim
	local limeCol = SchoolPalette.Exterior.VividLimeWall
	local plinthCol = SchoolPalette.Exterior.DarkCharcoalPlinth
	local neckH = 0.07

	-- Concrete/charcoal retaining plinth base bridging lower courtyard (-0.15 m) to road level (roadYM)
	MapUtils.makeBoxM(
		model,
		"RetainingPlinth",
		xM - hw - 0.02,
		zM - hw - 0.02,
		xM + hw + 0.02,
		zM + hw + 0.02,
		-0.15,
		roadYM + 0.15,
		plinthCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Main vivid lime square pillar shaft above road level
	local shaftH = math.max(0.40, topYM - neckH - roadYM)
	MapUtils.makeBoxM(
		model,
		"Shaft",
		xM - hw,
		zM - hw,
		xM + hw,
		zM + hw,
		roadYM,
		shaftH,
		limeCol,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Bold black vertical inlay strip on East (+X) and West (-X) faces (000858 & 000905)
	local stripW = widthM * 0.44
	local stripBaseY = roadYM + 0.08
	local stripH = math.max(0.25, shaftH - 0.18)
	MapUtils.makeBoxM(
		model,
		"BlackStripEast",
		xM + hw - 0.005,
		zM - stripW / 2,
		xM + hw + 0.018,
		zM + stripW / 2,
		stripBaseY,
		stripH,
		trimCol,
		SchoolPalette.Materials.Plinth,
		false
	)
	MapUtils.makeBoxM(
		model,
		"BlackStripWest",
		xM - hw - 0.018,
		zM - stripW / 2,
		xM - hw + 0.005,
		zM + stripW / 2,
		stripBaseY,
		stripH,
		trimCol,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- Black horizontal neck molding under the white finial base
	local nw = hw + 0.025
	MapUtils.makeBoxM(
		model,
		"BlackNeckCollar",
		xM - nw,
		zM - nw,
		xM + nw,
		zM + nw,
		topYM - neckH,
		neckH,
		trimCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	makeSteppedWhiteLimeFinial(model, "Finial", xM, topYM, zM, finialScale)

	return model
end

-- Framed decorative batik lower panel centered on the East face of each fence bay
local function makeBatikPanel(
	parent: Instance,
	name: string,
	xM: number,
	halfThickM: number,
	z1: number,
	z2: number,
	y1: number,
	y2: number,
	panelColor: Color3,
	motifStyle: string
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local frameCol = SchoolPalette.Exterior.FenceBlackTrim
	local isLightBg = (panelColor == SchoolPalette.Exterior.BatikCream)
	local accentCol = if isLightBg
		then SchoolPalette.Exterior.BatikCharcoal
		else SchoolPalette.Exterior.BatikCream
	local secondaryCol = if panelColor == SchoolPalette.Exterior.BatikBlue
		then SchoolPalette.Exterior.PvcWhite
		elseif
			panelColor == SchoolPalette.Exterior.BatikPink
		then SchoolPalette.Exterior.BatikCharcoal
		else SchoolPalette.Exterior.BatikCream

	local eastSurfaceX = xM + halfThickM
	local borderT = 0.035

	MapUtils.makeBoxM(
		model,
		"FrameTop",
		eastSurfaceX - 0.005,
		z1,
		eastSurfaceX + 0.024,
		z2,
		y2 - borderT,
		borderT,
		frameCol,
		SchoolPalette.Materials.Plinth,
		false
	)
	MapUtils.makeBoxM(
		model,
		"FrameBottom",
		eastSurfaceX - 0.005,
		z1,
		eastSurfaceX + 0.024,
		z2,
		y1,
		borderT,
		frameCol,
		SchoolPalette.Materials.Plinth,
		false
	)
	MapUtils.makeBoxM(
		model,
		"FrameNorth",
		eastSurfaceX - 0.005,
		z1,
		eastSurfaceX + 0.024,
		z1 + borderT,
		y1 + borderT,
		y2 - y1 - borderT * 2,
		frameCol,
		SchoolPalette.Materials.Plinth,
		false
	)
	MapUtils.makeBoxM(
		model,
		"FrameSouth",
		eastSurfaceX - 0.005,
		z2 - borderT,
		eastSurfaceX + 0.024,
		z2,
		y1 + borderT,
		y2 - y1 - borderT * 2,
		frameCol,
		SchoolPalette.Materials.Plinth,
		false
	)

	local iz1, iz2 = z1 + borderT, z2 - borderT
	local iy1, iy2 = y1 + borderT, y2 - borderT
	MapUtils.makeBoxM(
		model,
		"PanelBg",
		eastSurfaceX - 0.005,
		iz1,
		eastSurfaceX + 0.016,
		iz2,
		iy1,
		iy2 - iy1,
		panelColor,
		SchoolPalette.Materials.Wall,
		false
	)

	local innerSpan = iz2 - iz1
	local innerH = iy2 - iy1
	local midY = (iy1 + iy2) / 2
	local motifX = eastSurfaceX + 0.020

	if motifStyle == "parang" then
		local stripeCount = math.max(4, math.floor(innerSpan / 0.24))
		for i = 1, stripeCount do
			local mz = iz1 + ((i - 0.5) / stripeCount) * innerSpan
			local col = if i % 2 == 0 then accentCol else secondaryCol
			MapUtils.makePart(
				model,
				"Parang_" .. tostring(i),
				Vector3.new(0.010 * STUDS, (innerH * 0.86) * STUDS, 0.055 * STUDS),
				CFrame.new(motifX * STUDS, midY * STUDS, mz * STUDS)
					* CFrame.Angles(math.rad(32), 0, 0),
				col,
				SchoolPalette.Materials.Wall,
				false
			)
		end
	else
		local medallionCount = math.max(3, math.floor(innerSpan / 0.32))
		local medSize = math.min(innerH * 0.56, (innerSpan / medallionCount) * 0.52)
		for i = 1, medallionCount do
			local mz = iz1 + ((i - 0.5) / medallionCount) * innerSpan
			MapUtils.makePart(
				model,
				"DiamondOuter_" .. tostring(i),
				Vector3.new(0.010 * STUDS, medSize * STUDS, medSize * STUDS),
				CFrame.new(motifX * STUDS, midY * STUDS, mz * STUDS)
					* CFrame.Angles(math.rad(45), 0, 0),
				accentCol,
				SchoolPalette.Materials.Wall,
				false
			)
			MapUtils.makePart(
				model,
				"DiamondInner_" .. tostring(i),
				Vector3.new(0.012 * STUDS, (medSize * 0.45) * STUDS, (medSize * 0.45) * STUDS),
				CFrame.new((motifX + 0.002) * STUDS, midY * STUDS, mz * STUDS)
					* CFrame.Angles(math.rad(45), 0, 0),
				if motifStyle == "kawung" then secondaryCol else panelColor,
				SchoolPalette.Materials.Wall,
				false
			)
		end
	end

	-- Subtle clean inset border on West (courtyard) side
	local westSurfaceX = xM - halfThickM
	MapUtils.makeBoxM(
		model,
		"WestPanelInset",
		westSurfaceX - 0.012,
		iz1,
		westSurfaceX + 0.004,
		iz2,
		iy1,
		iy2 - iy1,
		SchoolPalette.Exterior.VividLimeShade,
		SchoolPalette.Materials.Wall,
		false
	)

	return model
end

-- Classical sculpted black spindle/vase baluster (000858 & 000905)
local function makeSculptedBaluster(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	baseYM: number,
	heightM: number
)
	local col = SchoolPalette.Exterior.FenceBlackTrim
	local mat = SchoolPalette.Materials.Plinth

	local footH = heightM * 0.14
	local bellyH = heightM * 0.30
	local waistH = heightM * 0.14
	local neckH = heightM * 0.26
	local capH = heightM * 0.16

	local y = baseYM
	MapUtils.makeBoxM(
		parent,
		name .. "_Foot",
		xM - 0.06,
		zM - 0.06,
		xM + 0.06,
		zM + 0.06,
		y,
		footH,
		col,
		mat,
		false
	)
	y = y + footH

	makeVerticalCylinderM(parent, name .. "_Belly", xM, y, zM, 0.135, bellyH, col, mat, false)
	y = y + bellyH

	makeVerticalCylinderM(parent, name .. "_Waist", xM, y, zM, 0.075, waistH, col, mat, false)
	y = y + waistH

	makeVerticalCylinderM(parent, name .. "_Neck", xM, y, zM, 0.11, neckH, col, mat, false)
	y = y + neckH

	MapUtils.makeBoxM(
		parent,
		name .. "_Cap",
		xM - 0.06,
		zM - 0.06,
		xM + 0.06,
		zM + 0.06,
		y,
		capH,
		col,
		mat,
		false
	)
end

-- Sloped Concrete Gate Entrance Ramp descending smoothly Westward from Road (Y = +0.40 m) into Courtyard (Y = 0.00 m)
local function buildGateEntranceRamp(parent: Folder, layout: LayoutMetrics)
	local rampModel = Instance.new("Model")
	rampModel.Name = "GateConcreteApron"
	rampModel.Parent = parent

	local roadY = layout.roadY
	local roadXMin = layout.roadXMin
	local rampWestX = layout.gateXMin - 2.40
	local rampTopLipX = roadXMin - 0.06
	local rampRun = math.max(2.0, rampTopLipX - rampWestX)
	local rampZMin = layout.gateOpenZMin - 0.04
	local rampZMax = layout.gateOpenZMax + 0.04
	local rampWidth = rampZMax - rampZMin
	local rampCenterZ = (rampZMin + rampZMax) / 2
	local apronCol = SchoolPalette.Gate.ConcreteApron
	local curbCol = SchoolPalette.Courtyard.PodiumConcrete
	local apronMat = SchoolPalette.Materials.Court

	-- Top threshold lip flush with East asphalt road (Y = +0.40 m)
	MapUtils.makeBoxM(
		rampModel,
		"RoadEdgeTopLip",
		rampTopLipX - 0.02,
		rampZMin - 0.08,
		roadXMin + 0.14,
		rampZMax + 0.08,
		-0.12,
		roadY + 0.12,
		apronCol,
		apronMat,
		true
	)

	-- Main walkable concrete wedge sloping smoothly DOWN Westward into courtyard (Y = 0.40 -> 0.00 m)
	MapUtils.makeRamp(
		rampModel,
		"EntranceRampSlab",
		Vector3.new(rampWestX, 0.0, rampCenterZ),
		rampWidth,
		rampRun,
		roadY,
		Vector3.new(1, 0, 0),
		apronCol,
		apronMat
	)

	-- Neat concrete side curbs flanking the ramp from courtyard toe up to the West face of gate pillars
	local curbEastX = layout.fenceX - layout.gatePillarW / 2
	local curbRun = math.max(1.2, curbEastX - rampWestX)
	local curbSlopeH = roadY * (curbRun / rampRun)
	local curbW = 0.14
	local curbLipH = 0.06

	for _, side in ipairs({
		{ tag = "North", z = rampZMin - curbW / 2 },
		{ tag = "South", z = rampZMax + curbW / 2 },
	}) do
		-- Low flat concrete base strip under curb
		MapUtils.makeBoxM(
			rampModel,
			"RampCurbBase_" .. side.tag,
			rampWestX,
			side.z - curbW / 2,
			curbEastX,
			side.z + curbW / 2,
			0.0,
			curbLipH,
			curbCol,
			SchoolPalette.Materials.Plinth,
			true
		)
		-- Sloped curb wedge matching the ramp incline
		MapUtils.makeRamp(
			rampModel,
			"RampCurbSlope_" .. side.tag,
			Vector3.new(rampWestX, curbLipH, side.z),
			curbW,
			curbRun,
			curbSlopeH,
			Vector3.new(1, 0, 0),
			curbCol,
			SchoolPalette.Materials.Plinth
		)
	end

	-- Flat concrete toe apron blending smoothly onto hex paving at Y = 0.00 m
	MapUtils.makeBoxM(
		rampModel,
		"CourtyardToeApron",
		rampWestX - 0.55,
		rampZMin - 0.14,
		rampWestX + 0.02,
		rampZMax + 0.14,
		-0.005,
		0.014,
		apronCol,
		apronMat,
		false
	)
	-- Subtle poured-concrete expansion joint at toe
	MapUtils.makeBoxM(
		rampModel,
		"ApronToeJoint",
		rampWestX - 0.03,
		rampZMin - 0.14,
		rampWestX,
		rampZMax + 0.14,
		0.002,
		0.009,
		SchoolPalette.Courtyard.HexPavingBorder,
		SchoolPalette.Materials.Plinth,
		false,
		0.45
	)
end

-- Courtyard & Compound Ground (Y = 0.00 m, plain grey hex paving + faint white lines + ceremony podium)
local function buildCompoundGround(parent: Folder, layout: LayoutMetrics)
	local folder = MapUtils.ensureFolder(parent, "Courtyard")
	local hal = layout.halaman.meters

	-- Full school compound slab derived dynamically from denah (top strictly at Y = 0.00 m)
	local slabX1 = layout.backMinX - 0.50
	local slabX2 = layout.roadXMin
	local slabZ1 = layout.northMinZ - 0.25
	local slabZ2 = layout.southParkZMax + 0.20

	MapUtils.makeBoxM(
		folder,
		"CompoundPavingSlab",
		slabX1,
		slabZ1,
		slabX2,
		slabZ2,
		-0.35,
		0.35,
		SchoolPalette.Courtyard.HexPavingGrey,
		SchoolPalette.Materials.Paving,
		true
	)

	-- Subtle perimeter curb strips flush on courtyard paving
	MapUtils.makeBoxM(
		folder,
		"WestCurbBorder",
		hal.x_min - 0.02,
		hal.z_min,
		hal.x_min + 0.18,
		hal.z_max,
		-0.01,
		0.014,
		SchoolPalette.Courtyard.HexPavingBorder,
		SchoolPalette.Materials.Plinth,
		false
	)
	MapUtils.makeBoxM(
		folder,
		"EastFenceBorder",
		layout.fenceX - 0.36,
		layout.northMinZ - 0.15,
		layout.roadXMin,
		layout.southParkZMin,
		-0.01,
		0.014,
		SchoolPalette.Courtyard.HexPavingBorder,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- Sloped concrete gate entrance ramp descending from higher East road (0.40 m) into courtyard (0.00 m)
	buildGateEntranceRamp(folder, layout)

	-- Subtle faded white court boundary lines & center line painted directly on grey hex paving
	local linesFolder = MapUtils.ensureFolder(folder, "FadedCourtLines")
	local lx1 = hal.x_min + 1.85
	local lx2 = hal.x_max - 1.65
	local lz1 = hal.z_min + 2.15
	local lz2 = hal.z_max - 2.60
	local courtCenterX = (lx1 + lx2) / 2
	local courtCenterZ = (lz1 + lz2) / 2
	local lineCol = SchoolPalette.Courtyard.CourtLineWhite
	local lineMat = Enum.Material.SmoothPlastic
	local lineY = 0.002
	local lineH = 0.012
	local lineW = 0.08
	local lineTransp = 0.35

	MapUtils.makeBoxM(
		linesFolder,
		"LineNorth",
		lx1,
		lz1,
		lx2,
		lz1 + lineW,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false,
		lineTransp
	)
	MapUtils.makeBoxM(
		linesFolder,
		"LineSouth",
		lx1,
		lz2 - lineW,
		lx2,
		lz2,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false,
		lineTransp
	)
	MapUtils.makeBoxM(
		linesFolder,
		"LineWest",
		lx1,
		lz1,
		lx1 + lineW,
		lz2,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false,
		lineTransp
	)
	MapUtils.makeBoxM(
		linesFolder,
		"LineEast",
		lx2 - lineW,
		lz1,
		lx2,
		lz2,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false,
		lineTransp
	)
	MapUtils.makeBoxM(
		linesFolder,
		"LineCenter",
		lx1,
		courtCenterZ - lineW / 2,
		lx2,
		courtCenterZ + lineW / 2,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false,
		lineTransp
	)

	local attackOffset = 3.0
	MapUtils.makeBoxM(
		linesFolder,
		"LineAttackNorth",
		lx1,
		courtCenterZ - attackOffset - lineW / 2,
		lx2,
		courtCenterZ - attackOffset + lineW / 2,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false,
		lineTransp
	)
	MapUtils.makeBoxM(
		linesFolder,
		"LineAttackSouth",
		lx1,
		courtCenterZ + attackOffset - lineW / 2,
		lx2,
		courtCenterZ + attackOffset + lineW / 2,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false,
		lineTransp
	)

	local circleRadius = 1.45
	local segments = 20
	local segLen = (2 * math.pi * circleRadius / segments) + 0.03
	for i = 1, segments do
		local angle = (i - 0.5) * (2 * math.pi / segments)
		local px = courtCenterX + math.cos(angle) * circleRadius
		local pz = courtCenterZ + math.sin(angle) * circleRadius
		local cf = CFrame.new(px * STUDS, (lineY + lineH / 2) * STUDS, pz * STUDS)
			* CFrame.Angles(0, -angle, 0)
		MapUtils.makePart(
			linesFolder,
			"CenterCircleSeg_" .. tostring(i),
			Vector3.new(lineW * STUDS, lineH * STUDS, segLen * STUDS),
			cf,
			lineCol,
			lineMat,
			false,
			lineTransp
		)
	end

	-- Concrete ceremony podium (2.0 x 1.6 x 0.30 m) cleanly west-center of halaman, clear of stairs & selasar
	local podium = Instance.new("Model")
	podium.Name = "CeremonyPodium"
	podium.Parent = folder

	local podCX = hal.x_min + 2.15
	local podCZ = layout.selasar.meters.z_min - 1.55
	local podDepthX = 1.60
	local podWidthZ = 2.00
	local podH = 0.30

	MapUtils.makeBoxM(
		podium,
		"PlinthSkirt",
		podCX - podDepthX / 2,
		podCZ - podWidthZ / 2,
		podCX + podDepthX / 2,
		podCZ + podWidthZ / 2,
		0,
		0.07,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		podium,
		"Body",
		podCX - podDepthX / 2,
		podCZ - podWidthZ / 2,
		podCX + podDepthX / 2,
		podCZ + podWidthZ / 2,
		0.07,
		podH - 0.11,
		SchoolPalette.Courtyard.PodiumConcrete,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		podium,
		"TopCap",
		podCX - podDepthX / 2 - 0.025,
		podCZ - podWidthZ / 2 - 0.025,
		podCX + podDepthX / 2 + 0.025,
		podCZ + podWidthZ / 2 + 0.025,
		podH - 0.04,
		0.04,
		SchoolPalette.Courtyard.PodiumConcrete,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Low garden planter beds along inside of east fence (north & south of gate) + west corners
	local planterFolder = MapUtils.ensureFolder(folder, "PlanterBeds")
	local function makePlanter(
		name: string,
		x1: number,
		z1: number,
		x2: number,
		z2: number,
		lush: boolean,
		faceWest: boolean
	)
		if x2 - x1 < 0.35 or z2 - z1 < 0.35 then
			return
		end
		local pModel = Instance.new("Model")
		pModel.Name = name
		pModel.Parent = planterFolder

		local curbT = 0.08
		local curbH = 0.24
		local curbCol = SchoolPalette.Courtyard.PodiumConcrete
		local curbMat = SchoolPalette.Materials.Plinth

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
		MapUtils.makeBoxM(
			pModel,
			"Soil",
			x1 + curbT,
			z1 + curbT,
			x2 - curbT,
			z2 - curbT,
			0,
			curbH - 0.05,
			SchoolPalette.Surroundings.SawahEarthBrown,
			SchoolPalette.Materials.Earth,
			true
		)

		-- Crisp courtyard-facing curb coping, base skirt & flush drainage border (non-colliding, shadow-free)
		local dir = if faceWest then -1 else 1
		local edgeX = if faceWest then x1 else x2
		local capX1 = if faceWest then edgeX - 0.025 else edgeX - curbT - 0.015
		local capX2 = if faceWest then edgeX + curbT + 0.015 else edgeX + 0.025
		local capPart = MapUtils.makeBoxM(
			pModel,
			"CurbCopingLip",
			capX1,
			z1 - 0.02,
			capX2,
			z2 + 0.02,
			curbH,
			0.03,
			curbCol,
			curbMat,
			false
		)
		capPart.CastShadow = false

		local skirtX1 = math.min(edgeX, edgeX + dir * 0.022)
		local skirtX2 = math.max(edgeX, edgeX + dir * 0.022)
		local skirtPart = MapUtils.makeBoxM(
			pModel,
			"CurbBaseAccent",
			skirtX1,
			z1,
			skirtX2,
			z2,
			0.008,
			0.048,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			curbMat,
			false
		)
		skirtPart.CastShadow = false

		local drainX1 = math.min(edgeX + dir * 0.022, edgeX + dir * 0.145)
		local drainX2 = math.max(edgeX + dir * 0.022, edgeX + dir * 0.145)
		local drainPart = MapUtils.makeBoxM(
			pModel,
			"DrainageBorder",
			drainX1,
			z1 - 0.04,
			drainX2,
			z2 + 0.04,
			0.001,
			0.011,
			SchoolPalette.Courtyard.HexPavingBorder,
			curbMat,
			false
		)
		drainPart.CastShadow = false

		local lenX = (x2 - x1) - curbT * 2
		local lenZ = (z2 - z1) - curbT * 2
		local spacing = if lush then 0.68 else 0.58
		local count = math.max(2, math.floor(math.max(lenX, lenZ) / spacing))
		for i = 1, count do
			local t = (i - 0.5) / count
			local sx = if lenX >= lenZ then (x1 + curbT + lenX * t) else (x1 + x2) / 2
			local sz = if lenZ > lenX then (z1 + curbT + lenZ * t) else (z1 + z2) / 2
			local d = if lush then (0.48 + (i % 3) * 0.14) else (0.34 + (i % 2) * 0.08)
			local foliageCol = if i % 2 == 0
				then SchoolPalette.Courtyard.TreeFoliage
				else SchoolPalette.Surroundings.SawahGreenYoung
			makeSphereM(
				pModel,
				"Shrub_" .. tostring(i),
				sx,
				curbH + d * 0.36,
				sz,
				d,
				foliageCol,
				SchoolPalette.Materials.Grass,
				false
			)
			if lush and (i % 2 == 1) then
				local flowerCol = if i % 4 == 1
					then SchoolPalette.Surroundings.BougainvilleaPink
					else SchoolPalette.Exterior.BatikCream
				makeSphereM(
					pModel,
					"Flower_" .. tostring(i),
					sx - 0.12,
					curbH + d * 0.62,
					sz + 0.08,
					0.16,
					flowerCol,
					SchoolPalette.Materials.Grass,
					false
				)
			end
		end
	end

	-- Lush garden strips inside east retaining fence (clear of gate leaves, ramp, Mushola canopy & gazebo)
	local eastPlX1 = layout.fenceX - 1.15
	local eastPlX2 = layout.fenceX - 0.22
	makePlanter(
		"PlanterEastNorthNear",
		eastPlX1,
		layout.gateZMin - 8.20,
		eastPlX2,
		layout.gateZMin - 2.10,
		true,
		true
	)
	makePlanter(
		"PlanterEastNorthFar",
		eastPlX1,
		hal.z_min + 1.20,
		eastPlX2,
		layout.gateZMin - 9.00,
		true,
		true
	)
	makePlanter(
		"PlanterEastSouth",
		eastPlX1,
		layout.gateZMax + 2.10,
		eastPlX2,
		layout.sayapSelatan.meters.z_min - 2.90,
		true,
		true
	)

	-- Neat corner planters along west courtyard edge (strictly clear of every stair & doorway)
	if layout.kelas4 ~= nil then
		makePlanter(
			"PlanterWestNorth",
			hal.x_min + 0.14,
			layout.kelas4.meters.z_min + 0.10,
			hal.x_min + 0.88,
			layout.kelas4.meters.z_min + 1.35,
			false,
			false
		)
	end
	if layout.ruangGuru ~= nil and layout.kelas6 ~= nil then
		makePlanter(
			"PlanterWestSouth",
			hal.x_min + 0.14,
			layout.ruangGuru.meters.z_max + 0.20,
			hal.x_min + 0.88,
			layout.kelas6.meters.center_z_m - 1.45,
			false,
			false
		)
	end
end

-- Curved vivid-lime wing wall flanking the main gate with retaining plinth, black coping & 3 tall vertical slots
local function makeWingWall(
	parent: Instance,
	name: string,
	xM: number,
	roadYM: number,
	roadXMin: number,
	zStartM: number,
	dirZ: number,
	spanM: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local halfThick = 0.13
	local limeCol = SchoolPalette.Exterior.VividLimeWall
	local shadeCol = SchoolPalette.Exterior.VividLimeShade
	local trimCol = SchoolPalette.Exterior.FenceBlackTrim
	local plinthCol = SchoolPalette.Exterior.DarkCharcoalPlinth
	local slotBottomY = roadYM + 0.56
	local slotWidth = 0.20
	local slotSpecs = {
		{ d = 0.52, topY = roadYM + 1.94 },
		{ d = 1.06, topY = roadYM + 1.80 },
		{ d = 1.60, topY = roadYM + 1.64 },
	}

	local function zRange(d1: number, d2: number): (number, number)
		local a = zStartM + dirZ * d1
		local b = zStartM + dirZ * d2
		return math.min(a, b), math.max(a, b)
	end

	-- Smooth S-curve crest dropping from roadY + 2.38 m at gate pillar down to roadY + 1.86 m at outer wing pillar
	local function crestHeight(d: number): number
		local t = math.clamp(d / spanM, 0, 1)
		local smooth = t * t * (3 - 2 * t)
		return roadYM + 2.38 - smooth * 0.52
	end

	local pz1, pz2 = zRange(0, spanM)

	-- Retaining plinth bridging lower courtyard (-0.15 m) to higher road level (roadYM)
	MapUtils.makeBoxM(
		model,
		"RetainingPlinth",
		xM - halfThick - 0.04,
		pz1,
		roadXMin + 0.02,
		pz2,
		-0.15,
		roadYM + 0.15,
		plinthCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Solid vivid lime lower wall above road level
	MapUtils.makeBoxM(
		model,
		"LowerWall",
		xM - halfThick,
		pz1,
		xM + halfThick,
		pz2,
		roadYM,
		slotBottomY - roadYM,
		limeCol,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Vertical masonry piers between/outside the 3 tall vertical slots
	local maxSlotTop = roadYM + 1.94
	local outerSlotEndD = slotSpecs[3].d + slotWidth / 2
	local pierRanges = {
		{ 0, slotSpecs[1].d - slotWidth / 2 },
		{ slotSpecs[1].d + slotWidth / 2, slotSpecs[2].d - slotWidth / 2 },
		{ slotSpecs[2].d + slotWidth / 2, slotSpecs[3].d - slotWidth / 2 },
		{ outerSlotEndD, spanM },
	}
	for i, r in ipairs(pierRanges) do
		local z1, z2 = zRange(r[1], r[2])
		local pierTop = if i == 4 then (roadYM + 1.80) else maxSlotTop
		MapUtils.makeBoxM(
			model,
			"Pier_" .. tostring(i),
			xM - halfThick,
			z1,
			xM + halfThick,
			z2,
			slotBottomY,
			pierTop - slotBottomY,
			limeCol,
			SchoolPalette.Materials.Wall,
			true
		)
	end

	-- Fill wall above each stepped slot up to maxSlotTop + subtle dark reveal edges
	for i, spec in ipairs(slotSpecs) do
		local sz1, sz2 = zRange(spec.d - slotWidth / 2, spec.d + slotWidth / 2)
		if maxSlotTop > spec.topY + 0.01 then
			MapUtils.makeBoxM(
				model,
				"SlotHeader_" .. tostring(i),
				xM - halfThick,
				sz1,
				xM + halfThick,
				sz2,
				spec.topY,
				maxSlotTop - spec.topY,
				limeCol,
				SchoolPalette.Materials.Wall,
				true
			)
		end
		MapUtils.makeBoxM(
			model,
			"SlotSill_" .. tostring(i),
			xM - halfThick,
			sz1,
			xM + halfThick,
			sz2,
			slotBottomY,
			0.035,
			shadeCol,
			SchoolPalette.Materials.Plinth,
			false
		)
		MapUtils.makeBoxM(
			model,
			"SlotLintel_" .. tostring(i),
			xM - halfThick,
			sz1,
			xM + halfThick,
			sz2,
			spec.topY - 0.035,
			0.035,
			shadeCol,
			SchoolPalette.Materials.Plinth,
			false
		)
	end

	-- Curved upper lime infill slices + crisp black curved coping cap
	local slices = 12
	local sliceD = spanM / slices
	for i = 1, slices do
		local d1 = (i - 1) * sliceD
		local d2 = i * sliceD
		local dMid = (d1 + d2) / 2
		local h1 = crestHeight(d1)
		local h2 = crestHeight(d2)
		local topY = (h1 + h2) / 2
		local z1, z2 = zRange(d1, d2)

		local baseFillY = if dMid >= outerSlotEndD then (roadYM + 1.80) else maxSlotTop
		if topY > baseFillY + 0.01 then
			MapUtils.makeBoxM(
				model,
				"UpperSpandrel_" .. tostring(i),
				xM - halfThick,
				z1,
				xM + halfThick,
				z2,
				baseFillY,
				topY - baseFillY,
				limeCol,
				SchoolPalette.Materials.Wall,
				true
			)
		end

		local segSlopeLen = math.sqrt(sliceD * sliceD + (h2 - h1) * (h2 - h1)) + 0.05
		local pitch = math.atan2(h2 - h1, sliceD) * dirZ
		local midZ = (z1 + z2) / 2
		local midY = topY + 0.045
		MapUtils.makePart(
			model,
			"BlackCoping_" .. tostring(i),
			Vector3.new((halfThick * 2 + 0.07) * STUDS, 0.10 * STUDS, segSlopeLen * STUDS),
			CFrame.new(xM * STUDS, midY * STUDS, midZ * STUDS) * CFrame.Angles(-pitch, 0, 0),
			trimCol,
			SchoolPalette.Materials.Plinth,
			true
		)
	end

	return model
end

-- Transition bay right outside each wing wall: 3 small square cutouts above a framed cream batik panel (000848.png)
local function makeTransitionBay(
	parent: Instance,
	name: string,
	xM: number,
	roadYM: number,
	roadXMin: number,
	zStartM: number,
	dirZ: number,
	spanM: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local halfThick = 0.12
	local limeCol = SchoolPalette.Exterior.VividLimeWall
	local trimCol = SchoolPalette.Exterior.FenceBlackTrim
	local plinthCol = SchoolPalette.Exterior.DarkCharcoalPlinth
	local winBottomY = roadYM + 0.86
	local winTopY = roadYM + 1.12
	local winW = 0.25

	local function zRange(d1: number, d2: number): (number, number)
		local a = zStartM + dirZ * d1
		local b = zStartM + dirZ * d2
		return math.min(a, b), math.max(a, b)
	end

	local function crestHeight(d: number): number
		local t = math.clamp(d / spanM, 0, 1)
		local smooth = t * t * (3 - 2 * t)
		return roadYM + 1.78 - smooth * 0.30
	end

	local bz1, bz2 = zRange(0, spanM)

	-- Retaining plinth base bridging courtyard (-0.15 m) to road (roadYM)
	MapUtils.makeBoxM(
		model,
		"RetainingPlinth",
		xM - halfThick - 0.04,
		bz1,
		roadXMin + 0.02,
		bz2,
		-0.15,
		roadYM + 0.15,
		plinthCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Solid vivid lime lower wall above road level
	MapUtils.makeBoxM(
		model,
		"LowerWall",
		xM - halfThick,
		bz1,
		xM + halfThick,
		bz2,
		roadYM,
		winBottomY - roadYM,
		limeCol,
		SchoolPalette.Materials.Wall,
		true
	)

	makeBatikPanel(
		model,
		"LowerBatikCream",
		xM,
		halfThick,
		bz1 + 0.16,
		bz2 - 0.16,
		roadYM + 0.14,
		roadYM + 0.72,
		SchoolPalette.Exterior.BatikCream,
		"diamond"
	)

	local step = spanM / 3
	local cursor = 0
	for i = 1, 3 do
		local centerD = (i - 0.5) * step
		local dA = centerD - winW / 2
		local dB = centerD + winW / 2
		if dA > cursor then
			local pz1, pz2 = zRange(cursor, dA)
			MapUtils.makeBoxM(
				model,
				"Pier_" .. tostring(i),
				xM - halfThick,
				pz1,
				xM + halfThick,
				pz2,
				winBottomY,
				winTopY - winBottomY,
				limeCol,
				SchoolPalette.Materials.Wall,
				true
			)
		end
		local wz1, wz2 = zRange(dA, dB)
		MapUtils.makeBoxM(
			model,
			"SquareFrameB_" .. tostring(i),
			xM - halfThick,
			wz1,
			xM + halfThick,
			wz2,
			winBottomY,
			0.03,
			trimCol,
			SchoolPalette.Materials.Plinth,
			false
		)
		MapUtils.makeBoxM(
			model,
			"SquareFrameT_" .. tostring(i),
			xM - halfThick,
			wz1,
			xM + halfThick,
			wz2,
			winTopY - 0.03,
			0.03,
			trimCol,
			SchoolPalette.Materials.Plinth,
			false
		)
		cursor = dB
	end
	if cursor < spanM then
		local pz1, pz2 = zRange(cursor, spanM)
		MapUtils.makeBoxM(
			model,
			"Pier_4",
			xM - halfThick,
			pz1,
			xM + halfThick,
			pz2,
			winBottomY,
			winTopY - winBottomY,
			limeCol,
			SchoolPalette.Materials.Wall,
			true
		)
	end

	local slices = 8
	local sliceD = spanM / slices
	for i = 1, slices do
		local d1 = (i - 1) * sliceD
		local d2 = i * sliceD
		local h1 = crestHeight(d1)
		local h2 = crestHeight(d2)
		local topY = (h1 + h2) / 2
		local z1, z2 = zRange(d1, d2)
		MapUtils.makeBoxM(
			model,
			"UpperWall_" .. tostring(i),
			xM - halfThick,
			z1,
			xM + halfThick,
			z2,
			winTopY,
			math.max(0.10, topY - winTopY),
			limeCol,
			SchoolPalette.Materials.Wall,
			true
		)
		local segSlopeLen = math.sqrt(sliceD * sliceD + (h2 - h1) * (h2 - h1)) + 0.04
		local pitch = math.atan2(h2 - h1, sliceD) * dirZ
		local midZ = (z1 + z2) / 2
		MapUtils.makePart(
			model,
			"BlackCoping_" .. tostring(i),
			Vector3.new((halfThick * 2 + 0.06) * STUDS, 0.095 * STUDS, segSlopeLen * STUDS),
			CFrame.new(xM * STUDS, (topY + 0.045) * STUDS, midZ * STUDS)
				* CFrame.Angles(-pitch, 0, 0),
			trimCol,
			SchoolPalette.Materials.Plinth,
			true
		)
	end

	return model
end

-- Black wrought-iron gate leaf hinged at pillar height (Y = 0.35 .. 1.90 m), swung cleanly open inward
local function makeGateLeaf(
	parent: Instance,
	name: string,
	hingeX: number,
	hingeZ: number,
	leafWidthM: number,
	swingDirection: Vector3
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local col = SchoolPalette.Gate.WroughtIronBlack
	local mat = SchoolPalette.Materials.Iron
	local baseY = 0.35
	local topY = 1.90
	local heightM = topY - baseY
	local thick = 0.05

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

	leafPart("StileHinge", 0.03, baseY + heightM / 2, 0.06, heightM, thick)
	leafPart("StileOuter", leafWidthM - 0.03, baseY + heightM / 2, 0.06, heightM, thick)
	leafPart("RailBottom", leafWidthM / 2, baseY + 0.04, leafWidthM, 0.055, thick)
	leafPart("RailLowerBand", leafWidthM / 2, baseY + 0.36, leafWidthM, 0.04, thick * 0.9)
	leafPart("RailMid", leafWidthM / 2, baseY + heightM * 0.58, leafWidthM, 0.04, thick * 0.9)
	leafPart("RailTop", leafWidthM / 2, topY - 0.04, leafWidthM, 0.055, thick)

	local barCount = 11
	for i = 1, barCount do
		local along = (i / (barCount + 1)) * leafWidthM
		leafPart("Bar_" .. tostring(i), along, baseY + heightM / 2, 0.028, heightM - 0.08, 0.028)
		leafPart("Tip_" .. tostring(i), along, topY + 0.05, 0.038, 0.12, 0.038)
	end

	return model
end

-- Main Gate pillar: retaining plinth (-0.15..roadY) + vivid lime shaft + black accents + stepped white classical capital up to soffitY (3.45 m)
local function makeMainGatePillar(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	widthM: number,
	roadYM: number,
	soffitYM: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local hw = widthM / 2
	local limeCol = SchoolPalette.Exterior.VividLimeWall
	local trimCol = SchoolPalette.Exterior.FenceBlackTrim
	local whiteCol = SchoolPalette.Exterior.GateCapitalWhite
	local plinthCol = SchoolPalette.Exterior.DarkCharcoalPlinth

	local capitalTotalH = 0.53
	local collarH = 0.06
	local shaftTopY = soffitYM - capitalTotalH - collarH
	local shaftH = shaftTopY - roadYM

	-- Dark charcoal concrete base plinth bridging courtyard (-0.15 m) to road (roadYM)
	MapUtils.makeBoxM(
		model,
		"RetainingBase",
		xM - hw - 0.025,
		zM - hw - 0.025,
		xM + hw + 0.025,
		zM + hw + 0.025,
		-0.15,
		roadYM + 0.15,
		plinthCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Vivid lime green square shaft (roadY .. shaftTopY)
	MapUtils.makeBoxM(
		model,
		"Shaft",
		xM - hw,
		zM - hw,
		xM + hw,
		zM + hw,
		roadYM,
		shaftH,
		limeCol,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Black vertical accent strips on East & West faces
	local stripW = 0.10
	MapUtils.makeBoxM(
		model,
		"BlackAccentEast",
		xM + hw - 0.005,
		zM - stripW / 2,
		xM + hw + 0.015,
		zM + stripW / 2,
		roadYM + 0.12,
		shaftH - 0.24,
		trimCol,
		SchoolPalette.Materials.Plinth,
		false
	)
	MapUtils.makeBoxM(
		model,
		"BlackAccentWest",
		xM - hw - 0.015,
		zM - stripW / 2,
		xM - hw + 0.005,
		zM + stripW / 2,
		roadYM + 0.12,
		shaftH - 0.24,
		trimCol,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- Crisp black horizontal collar separating lime shaft from white classical capital
	MapUtils.makeBoxM(
		model,
		"BlackNeckBand",
		xM - hw - 0.015,
		zM - hw - 0.015,
		xM + hw + 0.015,
		zM + hw + 0.015,
		shaftTopY,
		collarH,
		trimCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Stepped white classical capital (GateCapitalWhite) rising cleanly to soffitYM = 3.45 m
	local capBaseY = shaftTopY + collarH
	local neckW = hw - 0.01
	MapUtils.makeBoxM(
		model,
		"CapitalNeck",
		xM - neckW,
		zM - neckW,
		xM + neckW,
		zM + neckW,
		capBaseY,
		0.26,
		whiteCol,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"CapitalAstragal",
		xM - hw - 0.02,
		zM - hw - 0.02,
		xM + hw + 0.02,
		zM + hw + 0.02,
		capBaseY + 0.26,
		0.05,
		whiteCol,
		SchoolPalette.Materials.Plinth,
		true
	)
	local midW = hw + 0.06
	MapUtils.makeBoxM(
		model,
		"CapitalMidStep",
		xM - midW,
		zM - midW,
		xM + midW,
		zM + midW,
		capBaseY + 0.31,
		0.11,
		whiteCol,
		SchoolPalette.Materials.Plinth,
		true
	)
	local topW = hw + 0.11
	MapUtils.makeBoxM(
		model,
		"CapitalAbacus",
		xM - topW,
		zM - topW,
		xM + topW,
		zM + topW,
		capBaseY + 0.42,
		0.11,
		whiteCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	return model
end

-- Two-tier Javanese Limasan tile gate roof (GateRoofDarkTile, Slate) with white hip ribs & warm wood fascia (000848.png)
local function buildGateLimasanRoof(
	parent: Instance,
	cxM: number,
	czM: number,
	soffitSpanXM: number,
	soffitSpanZM: number,
	soffitBaseYM: number
): Model
	local model = Instance.new("Model")
	model.Name = "LimasanRoof"
	model.Parent = parent

	local tileCol = SchoolPalette.Exterior.GateRoofDarkTile
	local tileMat = Enum.Material.Slate
	local whiteRibCol = SchoolPalette.Exterior.GateCapitalWhite
	local fasciaCol = SchoolPalette.Exterior.GateWoodFascia
	local fasciaMat = SchoolPalette.Materials.WoodPlanks

	-- White ceiling soffit directly atop the stepped white capitals (Y = 3.45 m)
	local soffitH = 0.12
	MapUtils.makeBoxM(
		model,
		"CeilingSoffit",
		cxM - soffitSpanXM / 2,
		czM - soffitSpanZM / 2,
		cxM + soffitSpanXM / 2,
		czM + soffitSpanZM / 2,
		soffitBaseYM,
		soffitH,
		SchoolPalette.Exterior.PvcWhite,
		SchoolPalette.Materials.Ceiling,
		true
	)

	-- Warm brown wood fascia trim framing all 4 sides of the soffit
	local fasciaY = soffitBaseYM - 0.02
	local fasciaH = 0.25
	local fasciaT = 0.09
	local fx1 = cxM - soffitSpanXM / 2 - fasciaT
	local fx2 = cxM + soffitSpanXM / 2 + fasciaT
	local fz1 = czM - soffitSpanZM / 2 - fasciaT
	local fz2 = czM + soffitSpanZM / 2 + fasciaT

	MapUtils.makeBoxM(
		model,
		"FasciaEast",
		fx2 - fasciaT,
		fz1,
		fx2,
		fz2,
		fasciaY,
		fasciaH,
		fasciaCol,
		fasciaMat,
		true
	)
	MapUtils.makeBoxM(
		model,
		"FasciaWest",
		fx1,
		fz1,
		fx1 + fasciaT,
		fz2,
		fasciaY,
		fasciaH,
		fasciaCol,
		fasciaMat,
		true
	)
	MapUtils.makeBoxM(
		model,
		"FasciaNorth",
		fx1 + fasciaT,
		fz1,
		fx2 - fasciaT,
		fz1 + fasciaT,
		fasciaY,
		fasciaH,
		fasciaCol,
		fasciaMat,
		true
	)
	MapUtils.makeBoxM(
		model,
		"FasciaSouth",
		fx1 + fasciaT,
		fz2 - fasciaT,
		fx2 - fasciaT,
		fz2,
		fasciaY,
		fasciaH,
		fasciaCol,
		fasciaMat,
		true
	)
	local lipY = fasciaY + fasciaH - 0.05
	MapUtils.makeBoxM(
		model,
		"FasciaEaveTrim",
		fx1 - 0.03,
		fz1 - 0.03,
		fx2 + 0.03,
		fz2 + 0.03,
		lipY,
		0.06,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)

	local function buildTiledTier(
		tierName: string,
		baseW: number,
		baseD: number,
		topW: number,
		topD: number,
		yStart: number,
		yEnd: number,
		courses: number
	)
		local totalH = yEnd - yStart
		local courseH = totalH / courses
		for i = 1, courses do
			local t = (i - 1) / courses
			local w = baseW + (topW - baseW) * t
			local d = baseD + (topD - baseD) * t
			local cy = yStart + (i - 0.5) * courseH
			MapUtils.makePart(
				model,
				tierName .. "_Course_" .. tostring(i),
				Vector3.new(w * STUDS, (courseH + 0.025) * STUDS, d * STUDS),
				CFrame.new(cxM * STUDS, cy * STUDS, czM * STUDS),
				tileCol,
				tileMat,
				false
			)
		end
	end

	-- Tier 1: Lower gentler hipped skirt
	local t1BaseW, t1BaseD = soffitSpanXM + 0.24, soffitSpanZM + 0.24
	local t1TopW, t1TopD = soffitSpanXM * 0.69, soffitSpanZM * 0.74
	local t1Y1, t1Y2 = soffitBaseYM + 0.21, soffitBaseYM + 0.73
	buildTiledTier("LowerSkirt", t1BaseW, t1BaseD, t1TopW, t1TopD, t1Y1, t1Y2, 7)

	-- Tier 2: Upper steeper limasan / joglo crown
	local t2BaseW, t2BaseD = t1TopW - 0.04, t1TopD - 0.04
	local t2TopW, t2TopD = 0.22, math.max(2.20, soffitSpanZM * 0.38)
	local t2Y1, t2Y2 = t1Y2 - 0.02, t1Y2 + 0.90
	buildTiledTier("UpperCrown", t2BaseW, t2BaseD, t2TopW, t2TopD, t2Y1, t2Y2, 11)

	-- Crisp white ridge cap along top N-S ridge + stepped ridge end tips
	local ridgeY = t2Y2 + 0.05
	MapUtils.makeBoxM(
		model,
		"WhiteTopRidge",
		cxM - 0.11,
		czM - t2TopD / 2 - 0.06,
		cxM + 0.11,
		czM + t2TopD / 2 + 0.06,
		t2Y2 - 0.02,
		0.15,
		whiteRibCol,
		SchoolPalette.Materials.Plinth,
		false
	)
	for _, endSign in ipairs({ -1, 1 }) do
		local rz = czM + endSign * (t2TopD / 2 + 0.04)
		MapUtils.makeBoxM(
			model,
			"RidgeTip_" .. (if endSign < 0 then "N" else "S"),
			cxM - 0.09,
			rz - 0.09,
			cxM + 0.09,
			rz + 0.09,
			t2Y2 + 0.12,
			0.10,
			whiteRibCol,
			SchoolPalette.Materials.Plinth,
			false
		)
	end

	-- 8 crisp diagonal white hip ribs (4 lower skirt + 4 upper crown)
	local corners = {
		{ sx = -1, sz = -1, tag = "NW" },
		{ sx = 1, sz = -1, tag = "NE" },
		{ sx = -1, sz = 1, tag = "SW" },
		{ sx = 1, sz = 1, tag = "SE" },
	}
	for _, c in ipairs(corners) do
		local pLowOuter = Vector3.new(
			cxM + c.sx * (t1BaseW / 2 + 0.01),
			t1Y1 + 0.03,
			czM + c.sz * (t1BaseD / 2 + 0.01)
		)
		local pMidCorner = Vector3.new(
			cxM + c.sx * (t2BaseW / 2 + 0.01),
			t1Y2 + 0.02,
			czM + c.sz * (t2BaseD / 2 + 0.01)
		)
		makeBeamBetweenM(
			model,
			"LowerHipRib_" .. c.tag,
			pLowOuter,
			pMidCorner,
			0.11,
			0.11,
			whiteRibCol,
			SchoolPalette.Materials.Plinth,
			false
		)

		local pRidgeEnd = Vector3.new(cxM, ridgeY, czM + c.sz * (t2TopD / 2))
		makeBeamBetweenM(
			model,
			"UpperHipRib_" .. c.tag,
			pMidCorner,
			pRidgeEnd,
			0.12,
			0.12,
			whiteRibCol,
			SchoolPalette.Materials.Plinth,
			false
		)
	end

	return model
end

-- Slim black LED running-text box tucked neatly right under the front roof beam (000848.png)
local function buildGateLedBoard(
	parent: Instance,
	cxM: number,
	czM: number,
	soffitBaseYM: number
): Model
	local model = Instance.new("Model")
	model.Name = "LedRunningTextBoard"
	model.Parent = parent

	local boardX = cxM + 0.42
	local boardW = 2.40
	local boardH = 0.24
	local boardD = 0.12
	local boardTopY = soffitBaseYM - 0.05
	local boardBottomY = boardTopY - boardH
	local boardCenterY = (boardBottomY + boardTopY) / 2

	-- Short suspension brackets tucking the box snugly under the front soffit beam
	makeVerticalCylinderM(
		model,
		"RodNorth",
		boardX,
		boardTopY,
		czM - boardW * 0.38,
		0.03,
		soffitBaseYM - boardTopY,
		SchoolPalette.Gate.WroughtIronBlack,
		SchoolPalette.Materials.Iron,
		false
	)
	makeVerticalCylinderM(
		model,
		"RodSouth",
		boardX,
		boardTopY,
		czM + boardW * 0.38,
		0.03,
		soffitBaseYM - boardTopY,
		SchoolPalette.Gate.WroughtIronBlack,
		SchoolPalette.Materials.Iron,
		false
	)

	local housing = MapUtils.makePart(
		model,
		"LedHousing",
		Vector3.new(boardD * STUDS, boardH * STUDS, boardW * STUDS),
		CFrame.new(boardX * STUDS, boardCenterY * STUDS, czM * STUDS),
		SchoolPalette.Exterior.LedSignBlack,
		SchoolPalette.Materials.Iron,
		false
	)

	local gui = Instance.new("SurfaceGui")
	gui.Name = "LedDisplayEast"
	gui.Face = Enum.NormalId.Right
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 42
	gui.LightInfluence = 0
	gui.Brightness = 2
	gui.AlwaysOnTop = false
	gui.Parent = housing

	local bgFrame = Instance.new("Frame")
	bgFrame.Size = UDim2.fromScale(1, 1)
	bgFrame.BackgroundColor3 = SchoolPalette.Exterior.LedSignBlack
	bgFrame.BorderSizePixel = 0
	bgFrame.Parent = gui

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Text = "SD NEGERI CIMPON • KREATIF & INOVATIF"
	lbl.TextColor3 = SchoolPalette.Exterior.LedTextRed
	lbl.TextScaled = true
	lbl.TextWrapped = false
	lbl.Font = Enum.Font.Code
	lbl.Parent = bgFrame

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.04, 0)
	pad.PaddingRight = UDim.new(0.04, 0)
	pad.PaddingTop = UDim.new(0.14, 0)
	pad.PaddingBottom = UDim.new(0.14, 0)
	pad.Parent = lbl

	return model
end

local function buildMainGate(parent: Folder, layout: LayoutMetrics): (number, number, number)
	local folder = MapUtils.ensureFolder(parent, "MainGate")

	local gateX = layout.fenceX
	local roadY = layout.roadY
	local pillarW = layout.gatePillarW
	local soffitBaseY = 3.45 -- 3.45 m above courtyard, 3.05 m above road (000848.png)

	-- Two vivid-lime square pillars with black vertical strips & stepped classical white capitals
	makeMainGatePillar(
		folder,
		"PillarNorth",
		gateX,
		layout.northGatePillarZ,
		pillarW,
		roadY,
		soffitBaseY
	)
	makeMainGatePillar(
		folder,
		"PillarSouth",
		gateX,
		layout.southGatePillarZ,
		pillarW,
		roadY,
		soffitBaseY
	)

	-- Limasan dark reddish-brown tile roof (Slate) with white hip ribs & warm wood fascia
	local soffitSpanZ = (layout.gateZMax - layout.gateZMin) + 1.00
	buildGateLimasanRoof(folder, gateX, layout.gateCenterZ, 2.40, soffitSpanZ, soffitBaseY)

	-- Slim black LED running-text box tucked right under the front roof beam
	buildGateLedBoard(folder, gateX, layout.gateCenterZ, soffitBaseY)

	-- Curved vivid-lime wing walls with 3 tall vertical cutout slots flanking the gate
	local wingSpan = 2.40
	makeWingWall(
		folder,
		"WingWallNorth",
		gateX,
		roadY,
		layout.roadXMin,
		layout.northGatePillarZ - pillarW / 2,
		-1,
		wingSpan
	)
	makeWingWall(
		folder,
		"WingWallSouth",
		gateX,
		roadY,
		layout.roadXMin,
		layout.southGatePillarZ + pillarW / 2,
		1,
		wingSpan
	)

	-- Outer wing pillars with retaining plinth, black vertical inlay & stepped white/lime lotus finial
	local outerWingPillarW = 0.44
	local outerWingTopY = roadY + 1.90
	local northWingEndZ = layout.northGatePillarZ - pillarW / 2 - wingSpan - outerWingPillarW / 2
	local southWingEndZ = layout.southGatePillarZ + pillarW / 2 + wingSpan + outerWingPillarW / 2
	makeFencePillar(
		folder,
		"WingPillarNorth",
		gateX,
		northWingEndZ,
		outerWingPillarW,
		roadY,
		outerWingTopY,
		1.02
	)
	makeFencePillar(
		folder,
		"WingPillarSouth",
		gateX,
		southWingEndZ,
		outerWingPillarW,
		roadY,
		outerWingTopY,
		1.02
	)

	-- Open black wrought-iron double gates hinged at pillar height (Y = 0.35..1.90 m), clear of sloped ramp & curbs
	local hingeX = gateX - pillarW / 2 - 0.01
	local leafWidth = math.min(2.05, (layout.gateOpenZMax - layout.gateOpenZMin) * 0.46)
	makeGateLeaf(
		folder,
		"GateLeafNorth",
		hingeX,
		layout.gateOpenZMin + 0.04,
		leafWidth,
		Vector3.new(-1, 0, 0)
	)
	makeGateLeaf(
		folder,
		"GateLeafSouth",
		hingeX,
		layout.gateOpenZMax - 0.04,
		leafWidth,
		Vector3.new(-1, 0, 0)
	)

	return northWingEndZ, southWingEndZ, outerWingPillarW
end

-- Vivid-lime fence bay on concrete retaining plinth (-0.15..roadY) rising to Y = 1.90 m (1.50 m above road)
local function makeBalusterBatikBay(
	parent: Instance,
	name: string,
	xM: number,
	roadYM: number,
	roadXMin: number,
	z1: number,
	z2: number,
	panelColor: Color3,
	motifStyle: string
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local halfThick = 0.11
	local lowWallTopY = roadYM + 0.78
	local sillTopY = roadYM + 0.84
	local balusterTopY = roadYM + 1.32
	local friezeTopY = roadYM + 1.39
	local copingTopY = roadYM + 1.50 -- Y = 1.90 m above courtyard, 1.50 m above road

	local limeCol = SchoolPalette.Exterior.VividLimeWall
	local trimCol = SchoolPalette.Exterior.FenceBlackTrim
	local plinthCol = SchoolPalette.Exterior.DarkCharcoalPlinth

	-- Concrete/charcoal retaining base bridging Y = -0.15 m to roadY (0.40 m)
	MapUtils.makeBoxM(
		model,
		"RetainingPlinth",
		xM - halfThick - 0.04,
		z1,
		roadXMin + 0.02,
		z2,
		-0.15,
		roadYM + 0.15,
		plinthCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Lower vivid lime masonry wall above road level
	MapUtils.makeBoxM(
		model,
		"LowerWall",
		xM - halfThick,
		z1,
		xM + halfThick,
		z2,
		roadYM,
		lowWallTopY - roadYM,
		limeCol,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Framed decorative batik lower panel centered below baluster bay
	makeBatikPanel(
		model,
		"BatikPanel",
		xM,
		halfThick,
		z1 + 0.15,
		z2 - 0.15,
		roadYM + 0.14,
		roadYM + 0.66,
		panelColor,
		motifStyle
	)

	-- Black baluster sill ledge
	MapUtils.makeBoxM(
		model,
		"BalusterSill",
		xM - halfThick - 0.015,
		z1,
		xM + halfThick + 0.015,
		z2,
		lowWallTopY,
		sillTopY - lowWallTopY,
		trimCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Sculpted classical black balusters evenly spaced inside bay
	local span = z2 - z1
	local balCount = math.max(5, math.floor(span / 0.27))
	local balH = balusterTopY - sillTopY
	for i = 1, balCount do
		local bz = z1 + ((i - 0.5) / balCount) * span
		makeSculptedBaluster(model, "Baluster_" .. tostring(i), xM, bz, sillTopY, balH)
	end

	-- Invisible collision blocker across baluster window so avatars cannot squeeze through
	MapUtils.makeBoxM(
		model,
		"BalusterCollision",
		xM - 0.08,
		z1,
		xM + 0.08,
		z2,
		sillTopY,
		balH,
		trimCol,
		SchoolPalette.Materials.Plinth,
		true,
		1
	)

	-- Slim vivid lime upper frieze band right under black coping rail
	MapUtils.makeBoxM(
		model,
		"UpperLimeFrieze",
		xM - halfThick - 0.005,
		z1,
		xM + halfThick + 0.005,
		z2,
		balusterTopY,
		friezeTopY - balusterTopY,
		limeCol,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Prominent black top coping rail at Y = 1.90 m
	MapUtils.makeBoxM(
		model,
		"BlackTopCoping",
		xM - halfThick - 0.03,
		z1,
		xM + halfThick + 0.03,
		z2,
		friezeTopY,
		copingTopY - friezeTopY,
		trimCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	return model
end

-- North perimeter boundary wall separating SDN Cimpon from bangunan_utara
local function buildNorthPerimeterWall(
	parent: Folder,
	wallZM: number,
	eastEndXM: number,
	westEndXM: number
)
	local model = Instance.new("Model")
	model.Name = "NorthPerimeterWall"
	model.Parent = parent

	local halfThick = 0.09
	local wallH = 1.75
	local copingH = 0.09

	MapUtils.makeBoxM(
		model,
		"WallBody",
		westEndXM,
		wallZM - halfThick,
		eastEndXM,
		wallZM + halfThick,
		-0.10,
		wallH + 0.10,
		SchoolPalette.Exterior.WeatheredWallGrey,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"WallCoping",
		westEndXM,
		wallZM - halfThick - 0.02,
		eastEndXM,
		wallZM + halfThick + 0.02,
		wallH,
		copingH,
		SchoolPalette.Exterior.FenceBlackTrim,
		SchoolPalette.Materials.Plinth,
		true
	)

	local span = eastEndXM - westEndXM
	local pilasterCount = math.max(5, math.floor(span / 3.8))
	for i = 0, pilasterCount do
		local px = westEndXM + (i / pilasterCount) * span
		MapUtils.makeBoxM(
			model,
			"Pilaster_" .. tostring(i + 1),
			px - 0.14,
			wallZM - halfThick - 0.03,
			px + 0.14,
			wallZM + halfThick + 0.03,
			-0.10,
			wallH + copingH + 0.13,
			SchoolPalette.Exterior.WeatheredWallGrey,
			SchoolPalette.Materials.Plinth,
			true
		)
	end
end

local function buildEastPerimeterFence(
	parent: Folder,
	layout: LayoutMetrics,
	northWingEndZ: number,
	southWingEndZ: number,
	outerWingPillarW: number
)
	local folder = MapUtils.ensureFolder(parent, "EastPerimeterFence")
	local fenceX = layout.fenceX
	local roadY = layout.roadY
	local roadXMin = layout.roadXMin
	local pillarW = 0.40
	local pillarTopY = roadY + 1.50 -- Y = 1.90 m above courtyard, 1.50 m above road
	local transSpan = 2.20

	-- NORTH SECTION: transition bay + baluster/batik bays up to NE corner (mushola.z_min - 0.15)
	local northEdge = northWingEndZ - outerWingPillarW / 2
	makeTransitionBay(
		folder,
		"NorthTransitionBay",
		fenceX,
		roadY,
		roadXMin,
		northEdge,
		-1,
		transSpan
	)

	local northTransEnd = northEdge - transSpan
	local northTransPillarZ = northTransEnd - pillarW / 2
	makeFencePillar(
		folder,
		"NorthPillar_0",
		fenceX,
		northTransPillarZ,
		pillarW,
		roadY,
		pillarTopY,
		0.85
	)

	local northStart = northTransPillarZ - pillarW / 2
	local northCornerZ = layout.northMinZ - 0.15
	local northTotalSpan = math.max(3.0, northStart - northCornerZ)
	local northBays = math.max(5, math.floor(northTotalSpan / 3.0 + 0.5))
	local northBayStep = northTotalSpan / northBays

	local northBatikSeq = {
		{ col = SchoolPalette.Exterior.BatikBlue, style = "kawung" },
		{ col = SchoolPalette.Exterior.BatikCream, style = "diamond" },
		{ col = SchoolPalette.Exterior.BatikCharcoal, style = "parang" },
		{ col = SchoolPalette.Exterior.BatikPink, style = "kawung" },
		{ col = SchoolPalette.Exterior.BatikCream, style = "diamond" },
		{ col = SchoolPalette.Exterior.BatikCharcoal, style = "parang" },
	}

	for i = 1, northBays do
		local bayZMax = northStart - (i - 1) * northBayStep - (if i == 1 then 0 else pillarW / 2)
		local nextPillarZ = northStart - i * northBayStep
		local bayZMin = nextPillarZ + pillarW / 2
		local batik = northBatikSeq[((i - 1) % #northBatikSeq) + 1]
		makeBalusterBatikBay(
			folder,
			"NorthBay_" .. tostring(i),
			fenceX,
			roadY,
			roadXMin,
			bayZMin,
			bayZMax,
			batik.col,
			batik.style
		)
		makeFencePillar(
			folder,
			"NorthPillar_" .. tostring(i),
			fenceX,
			nextPillarZ,
			pillarW,
			roadY,
			pillarTopY,
			0.85
		)
	end

	-- North perimeter wall along z = mushola.z_min - 0.15 separating school from bangunan_utara
	buildNorthPerimeterWall(
		folder,
		northCornerZ,
		fenceX - pillarW / 2,
		layout.olahraga.meters.x_min - 0.25
	)

	-- SOUTH SECTION: transition bay + baluster/batik bays stopping cleanly at parkiran_sepeda.z_min
	local southEdge = southWingEndZ + outerWingPillarW / 2
	makeTransitionBay(
		folder,
		"SouthTransitionBay",
		fenceX,
		roadY,
		roadXMin,
		southEdge,
		1,
		transSpan
	)

	local southTransEnd = southEdge + transSpan
	local southTransPillarZ = southTransEnd + pillarW / 2
	makeFencePillar(
		folder,
		"SouthPillar_0",
		fenceX,
		southTransPillarZ,
		pillarW,
		roadY,
		pillarTopY,
		0.85
	)

	local southStart = southTransPillarZ + pillarW / 2
	local southEndPillarZ = layout.southParkZMin - pillarW / 2
	local southTotalSpan = math.max(3.0, southEndPillarZ - southStart)
	local southBays = math.max(4, math.floor(southTotalSpan / 3.0 + 0.5))
	local southBayStep = southTotalSpan / southBays

	local southBatikSeq = {
		{ col = SchoolPalette.Exterior.BatikCharcoal, style = "parang" },
		{ col = SchoolPalette.Exterior.BatikCream, style = "diamond" },
		{ col = SchoolPalette.Exterior.BatikCharcoal, style = "parang" },
		{ col = SchoolPalette.Exterior.BatikPink, style = "kawung" },
	}

	for i = 1, southBays do
		local bayZMin = southStart + (i - 1) * southBayStep + (if i == 1 then 0 else pillarW / 2)
		local nextPillarZ = southStart + i * southBayStep
		local bayZMax = nextPillarZ - pillarW / 2
		local batik = southBatikSeq[((i - 1) % #southBatikSeq) + 1]
		makeBalusterBatikBay(
			folder,
			"SouthBay_" .. tostring(i),
			fenceX,
			roadY,
			roadXMin,
			bayZMin,
			bayZMax,
			batik.col,
			batik.style
		)
		makeFencePillar(
			folder,
			"SouthPillar_" .. tostring(i),
			fenceX,
			nextPillarZ,
			pillarW,
			roadY,
			pillarTopY,
			0.85
		)
	end

	-- Neat corner tie bridging the South end pillar to parkiran_sepeda East wall
	if layout.southParkXMax > fenceX + pillarW / 2 then
		MapUtils.makeBoxM(
			folder,
			"SouthParkiranTiePlinth",
			fenceX,
			layout.southParkZMin - 0.16,
			layout.southParkXMax,
			layout.southParkZMin + 0.04,
			-0.15,
			roadY + 0.15,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			true
		)
		MapUtils.makeBoxM(
			folder,
			"SouthParkiranTieWall",
			fenceX,
			layout.southParkZMin - 0.14,
			layout.southParkXMax,
			layout.southParkZMin + 0.02,
			roadY,
			pillarTopY - roadY,
			SchoolPalette.Exterior.VividLimeWall,
			SchoolPalette.Materials.Wall,
			true
		)
	end
end

-- 4 Prominent White Steel-Framed School Signboards mounted cleanly behind South Front Fence (000830.png)
local function buildIdentitySigns(
	parent: Folder,
	layout: LayoutMetrics,
	southWingEndZ: number,
	outerWingPillarW: number
)
	local folder = MapUtils.ensureFolder(parent, "IdentitySigns")
	local signFaceX = layout.fenceX + 0.04
	local postX = layout.fenceX - 0.24
	local bottomY = layout.roadY + 1.62 -- Y = 2.02 m above courtyard (cleanly above 1.90 m fence coping)
	local heightM = 1.06
	local postCol = SchoolPalette.Gate.WroughtIronBlack
	local postMat = SchoolPalette.Materials.Iron

	local function makeContiguousSign(
		name: string,
		z1: number,
		z2: number,
		textColor: Color3,
		text: string,
		hasSraTriStripe: boolean,
		imageId: string?,
		imageBg: Color3?
	)
		local m = Instance.new("Model")
		m.Name = name
		m.Parent = folder

		local cz = (z1 + z2) / 2
		local widthM = z2 - z1
		local cy = bottomY + heightM / 2

		for idx, pz in ipairs({ z1 + 0.24, z2 - 0.24 }) do
			makeVerticalCylinderM(
				m,
				"Post_" .. tostring(idx),
				postX,
				0,
				pz,
				0.05,
				bottomY + heightM * 0.92,
				postCol,
				postMat,
				true
			)
			MapUtils.makeBoxM(
				m,
				"BracketUpper_" .. tostring(idx),
				postX,
				pz - 0.025,
				signFaceX - 0.01,
				pz + 0.025,
				bottomY + heightM * 0.80,
				0.04,
				postCol,
				postMat,
				false
			)
			MapUtils.makeBoxM(
				m,
				"BracketLower_" .. tostring(idx),
				postX,
				pz - 0.025,
				signFaceX - 0.01,
				pz + 0.025,
				bottomY + heightM * 0.16,
				0.04,
				postCol,
				postMat,
				false
			)
		end

		-- Steel perimeter frame backing
		MapUtils.makeBoxM(
			m,
			"FrameBacking",
			signFaceX - 0.055,
			z1 - 0.03,
			signFaceX - 0.005,
			z2 + 0.03,
			bottomY - 0.03,
			heightM + 0.06,
			SchoolPalette.Exterior.FenceBlackTrim,
			SchoolPalette.Materials.Iron,
			false
		)

		-- East-facing (+X) crisp white signboard facing the road
		local boardFace = MapUtils.makeSign(
			m,
			"BoardFace",
			Vector3.new(0.04 * STUDS, heightM * STUDS, widthM * STUDS),
			CFrame.new((signFaceX + 0.01) * STUDS, cy * STUDS, cz * STUDS),
			SchoolPalette.Exterior.SignBackground,
			textColor,
			text,
			Enum.NormalId.Right,
			Enum.Font.GothamBold
		)
		local hasImage = if imageId ~= nil
			then applySignImage(boardFace, Enum.NormalId.Right, imageId, imageBg)
			else false

		if hasSraTriStripe and not hasImage then
			local segW = widthM / 3
			local stripeY = bottomY + heightM - 0.085
			local stripeH = 0.085
			local stripes = {
				{ zA = z1, zB = z1 + segW, col = SchoolPalette.Courtyard.FlagRed },
				{
					zA = z1 + segW,
					zB = z1 + segW * 2,
					col = SchoolPalette.SportEquipment.ConeOrange,
				},
				{ zA = z1 + segW * 2, zB = z2, col = SchoolPalette.Mushola.BrightGreenWall },
			}
			for sIdx, st in ipairs(stripes) do
				MapUtils.makeBoxM(
					m,
					"SRAHeaderAccent_" .. tostring(sIdx),
					signFaceX + 0.026,
					st.zA,
					signFaceX + 0.042,
					st.zB,
					stripeY,
					stripeH,
					st.col,
					Enum.Material.SmoothPlastic,
					false
				)
			end
		end
	end

	-- Position contiguous row cleanly between South Gate Wing Wall and Perpustakaan (000830.png)
	local rowNorthZ = southWingEndZ + outerWingPillarW / 2 + 0.90
	local boardW = 2.24
	local gap = 0.08

	local signs = {
		{
			name = "Sign4_SekolahRamahAnak",
			color = SchoolPalette.Exterior.FadedRedText,
			text = "SEKOLAH RAMAH ANAK\nSD NEGERI CIMPON",
			triStripe = true,
			imageId = AssetIds.BannersDanPapan.spanduk_sekolah_ramah_anak,
			imageBg = Color3.fromRGB(247, 239, 225),
		},
		{
			name = "Sign3_TPUKS",
			color = SchoolPalette.Exterior.SignTextBlue,
			text = "TIM PELAKSANA UKS\n(TP-UKS)\nSD NEGERI CIMPON",
			triStripe = false,
		},
		{
			name = "Sign2_Perpustakaan",
			color = SchoolPalette.Mushola.BrightGreenWall,
			text = "PERPUSTAKAAN TUNAS ILMU\nSD NEGERI CIMPON",
			triStripe = false,
		},
		{
			name = "Sign1_SDNCimpon",
			color = SchoolPalette.Exterior.SignTextBlue,
			text = "SD NEGERI CIMPON\nNPSN 20400659\nKalurahan Tirtosari, Kretek, Bantul",
			triStripe = false,
		},
	}

	for i, s in ipairs(signs) do
		local z1 = rowNorthZ + (i - 1) * (boardW + gap)
		local z2 = z1 + boardW
		makeContiguousSign(s.name, z1, z2, s.color, s.text, s.triStripe, s.imageId, s.imageBg)
	end
end

local function buildSpawnLocation(parent: Folder, layout: LayoutMetrics)
	local spawnX = layout.gateXMin - 4.0
	local spawnPos = Vector3.new(spawnX, 0.05, layout.gateCenterZ) * STUDS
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
	local layout = computeLayout(denah)
	buildCompoundGround(parent, layout)
	local northWingEndZ, southWingEndZ, outerWingPillarW = buildMainGate(parent, layout)
	buildEastPerimeterFence(parent, layout, northWingEndZ, southWingEndZ, outerWingPillarW)
	buildIdentitySigns(parent, layout, southWingEndZ, outerWingPillarW)
	buildSpawnLocation(parent, layout)
end

return ExteriorBuilder
