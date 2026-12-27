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

-- Stepped white pyramid cap base + sculpted vivid-lime lotus finial (June 2026 Street View)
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

	-- 3 stepped white pyramidal base tiers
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

	-- Lime pedestal neck ring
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

	-- Bulbous lime lotus body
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

	-- Upper tapered lime lotus bud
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

	-- Pointed finial tip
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

-- Vivid lime green fence pillar with bold black recessed vertical inlay + stepped white/lime finial
local function makeFencePillar(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	widthM: number,
	heightM: number,
	finialScale: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local hw = widthM / 2
	local trimCol = SchoolPalette.Exterior.FenceBlackTrim
	local limeCol = SchoolPalette.Exterior.VividLimeWall
	local neckH = 0.07

	-- Main vivid lime square pillar shaft
	MapUtils.makeBoxM(
		model,
		"Shaft",
		xM - hw,
		zM - hw,
		xM + hw,
		zM + hw,
		0,
		heightM - neckH,
		limeCol,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Bold black vertical inlay strip on East (+X) and West (-X) faces (June 2026 Street View)
	local stripW = widthM * 0.44
	local stripBaseY = 0.08
	local stripH = math.max(0.25, heightM - neckH - 0.24)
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
		heightM - neckH,
		neckH,
		trimCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	makeSteppedWhiteLimeFinial(model, "Finial", xM, heightM, zM, finialScale)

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

	-- Outer dark border frame on East face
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

	-- Main colored batik slab inside frame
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

	-- Geometric batik motif accents along panel span
	local innerSpan = iz2 - iz1
	local innerH = iy2 - iy1
	local midY = (iy1 + iy2) / 2
	local motifX = eastSurfaceX + 0.020

	if motifStyle == "parang" then
		-- Diagonal Javanese parang stripes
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
		-- Repeating diamond / kawung batik medallions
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

-- Classical sculpted black spindle/vase baluster (June 2026 Street View)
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
	-- Square foot plinth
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

	-- Lower bulbous vase belly
	makeVerticalCylinderM(parent, name .. "_Belly", xM, y, zM, 0.135, bellyH, col, mat, false)
	y = y + bellyH

	-- Narrow pinched waist
	makeVerticalCylinderM(parent, name .. "_Waist", xM, y, zM, 0.075, waistH, col, mat, false)
	y = y + waistH

	-- Upper flared neck
	makeVerticalCylinderM(parent, name .. "_Neck", xM, y, zM, 0.11, neckH, col, mat, false)
	y = y + neckH

	-- Square top capital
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

-- Courtyard & Compound Ground (June 2026 Street View: plain grey hex paving + faint white lines)
local function buildCompoundGround(parent: Folder, denah: any)
	local folder = MapUtils.ensureFolder(parent, "Courtyard")

	-- Full school compound slab ending cleanly at z = -22.7 behind Mushola & R. Alat Olahraga
	MapUtils.makeBoxM(
		folder,
		"CompoundPavingSlab",
		-20.0,
		-22.7,
		0.4,
		21.8,
		-0.35,
		0.35,
		SchoolPalette.Courtyard.HexPavingGrey,
		SchoolPalette.Materials.Paving,
		true
	)

	-- Subtle perimeter curb strips flush on paving
	MapUtils.makeBoxM(
		folder,
		"WestCurbBorder",
		-9.30,
		-15.05,
		-9.12,
		7.74,
		-0.01,
		0.014,
		SchoolPalette.Courtyard.HexPavingBorder,
		SchoolPalette.Materials.Plinth,
		false
	)
	MapUtils.makeBoxM(
		folder,
		"EastFenceBorder",
		-0.28,
		-22.7,
		0.40,
		17.1,
		-0.01,
		0.014,
		SchoolPalette.Courtyard.HexPavingBorder,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- Smooth light-grey concrete entrance apron connecting East asphalt road (x = 0.43)
	-- through main gate opening into courtyard (x = -1.6)
	local gate = MapUtils.getZoneById(denah, "gerbang_utama")
	local gateZMin = if gate then gate.meters.z_min else -2.37
	local gateZMax = if gate then gate.meters.z_max else 1.94
	MapUtils.makeBoxM(
		folder,
		"GateConcreteApron",
		-1.6,
		gateZMin - 0.12,
		0.43,
		gateZMax + 0.12,
		-0.005,
		0.014,
		SchoolPalette.Gate.ConcreteApron,
		SchoolPalette.Materials.Court,
		false
	)
	-- Subtle poured-concrete expansion joints across apron
	MapUtils.makeBoxM(
		folder,
		"ApronJointCenter",
		-1.6,
		(gateZMin + gateZMax) / 2 - 0.015,
		0.43,
		(gateZMin + gateZMax) / 2 + 0.015,
		0.002,
		0.009,
		SchoolPalette.Courtyard.HexPavingBorder,
		SchoolPalette.Materials.Plinth,
		false,
		0.45
	)
	MapUtils.makeBoxM(
		folder,
		"ApronJointMidX",
		-0.62,
		gateZMin - 0.12,
		-0.59,
		gateZMax + 0.12,
		0.002,
		0.009,
		SchoolPalette.Courtyard.HexPavingBorder,
		SchoolPalette.Materials.Plinth,
		false,
		0.45
	)

	-- Subtle faded white court boundary lines & center line painted directly on grey hex paving
	local linesFolder = MapUtils.ensureFolder(folder, "FadedCourtLines")
	local lx1, lx2 = -8.15, -1.35
	local lz1, lz2 = -13.20, 5.40
	local courtCenterX = (lx1 + lx2) / 2
	local courtCenterZ = (lz1 + lz2) / 2
	local lineCol = SchoolPalette.Courtyard.CourtLineWhite
	local lineMat = Enum.Material.SmoothPlastic
	local lineY = 0.002
	local lineH = 0.012
	local lineW = 0.08
	local lineTransp = 0.35

	-- Outer perimeter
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
	-- Center line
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
	-- Subtle attack lines
	local attackOffset = 2.8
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
	-- Subtle center circle
	local circleRadius = 1.25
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

	-- Concrete ceremony podium (2.0 x 1.6 x 0.30 m) on west-center side, clear of pots/bins
	local podium = Instance.new("Model")
	podium.Name = "CeremonyPodium"
	podium.Parent = folder

	local podCX, podCZ = -7.5, -4.2
	local podDepthX = 1.6
	local podWidthZ = 2.0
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

	-- White flagpole (~8.5 m) with black base beside the south edge of selasar_tengah (000848.png)
	local flagModel = Instance.new("Model")
	flagModel.Name = "Flagpole"
	flagModel.Parent = folder

	local fpX, fpZ = -8.8, 1.4
	MapUtils.makeBoxM(
		flagModel,
		"Base",
		fpX - 0.32,
		fpZ - 0.32,
		fpX + 0.32,
		fpZ + 0.32,
		0,
		0.40,
		SchoolPalette.Courtyard.FlagpoleBaseBlack,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		flagModel,
		"BaseTopPlate",
		fpX - 0.23,
		fpZ - 0.23,
		fpX + 0.23,
		fpZ + 0.23,
		0.40,
		0.06,
		SchoolPalette.Courtyard.FlagpoleBaseBlack,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- Telescoping white pole segments up to y = 8.5 m
	makeVerticalCylinderM(
		flagModel,
		"PoleLower",
		fpX,
		0.40,
		fpZ,
		0.105,
		3.00,
		SchoolPalette.Courtyard.FlagpoleWhite,
		SchoolPalette.Materials.Iron,
		true
	)
	makeVerticalCylinderM(
		flagModel,
		"PoleMid",
		fpX,
		3.40,
		fpZ,
		0.082,
		2.80,
		SchoolPalette.Courtyard.FlagpoleWhite,
		SchoolPalette.Materials.Iron,
		true
	)
	makeVerticalCylinderM(
		flagModel,
		"PoleUpper",
		fpX,
		6.20,
		fpZ,
		0.062,
		2.30,
		SchoolPalette.Courtyard.FlagpoleWhite,
		SchoolPalette.Materials.Iron,
		true
	)
	makeSphereM(
		flagModel,
		"PoleFinial",
		fpX,
		8.56,
		fpZ,
		0.13,
		SchoolPalette.SportEquipment.BasketRimOrange,
		SchoolPalette.Materials.Iron,
		false
	)
	-- Halyard rope
	makeVerticalCylinderM(
		flagModel,
		"HalyardRope",
		fpX + 0.075,
		1.30,
		fpZ,
		0.014,
		7.10,
		SchoolPalette.Exterior.TerracePillarWhite,
		Enum.Material.Fabric,
		false
	)
	-- Indonesian Red-and-White Flag gently waved in 3 segments
	local flagTopY = 8.32
	local flagHalfH = 0.52
	local segWidths = { 0.56, 0.54, 0.50 }
	local segAngles = { 0.06, -0.09, 0.11 }
	local curX = fpX + 0.085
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
			Vector3.new(w * STUDS, flagHalfH * STUDS, 0.028 * STUDS),
			CFrame.new(segCX * STUDS, (flagTopY - flagHalfH / 2) * STUDS, segCZ * STUDS) * rot,
			SchoolPalette.Courtyard.FlagRed,
			Enum.Material.Fabric,
			false
		)
		MapUtils.makePart(
			flagModel,
			"FlagWhite_" .. tostring(i),
			Vector3.new(w * STUDS, flagHalfH * STUDS, 0.028 * STUDS),
			CFrame.new(segCX * STUDS, (flagTopY - flagHalfH * 1.5) * STUDS, segCZ * STUDS) * rot,
			SchoolPalette.Courtyard.FlagWhite,
			Enum.Material.Fabric,
			false
		)
		curX = curX + math.cos(ang) * w
		curZ = curZ + math.sin(ang) * w
	end

	-- Low garden planter beds along inside of east fence (north & south of gate) + west corners
	local planterFolder = MapUtils.ensureFolder(folder, "PlanterBeds")
	local function makePlanter(
		name: string,
		x1: number,
		z1: number,
		x2: number,
		z2: number,
		lush: boolean
	)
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

		local lenX = (x2 - x1) - curbT * 2
		local lenZ = (z2 - z1) - curbT * 2
		local spacing = if lush then 0.62 else 0.55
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
			-- Flowering accents on lush east-fence garden beds (000848 & 000858)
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

	-- Lush garden strips inside east fence (north & south of gate, clear of open gate leaves)
	makePlanter("PlanterEastNorthNear", -1.12, -8.50, -0.22, -3.20, true)
	makePlanter("PlanterEastNorthFar", -1.12, -14.70, -0.22, -9.30, true)
	makePlanter("PlanterEastSouth", -1.12, 2.85, -0.22, 7.45, true)

	-- Neat corner planters along west courtyard edge (clear of doors, selasar, podium, flagpole)
	makePlanter("PlanterWestNorth", -9.20, -14.95, -8.45, -13.65, false)
	makePlanter("PlanterWestSouth", -9.20, 5.75, -8.45, 7.45, false)
end

-- Curved vivid-lime wing wall flanking the main gate with black curved coping & 3 tall vertical slots
local function makeWingWall(
	parent: Instance,
	name: string,
	xM: number,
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
	local slotBottomY = 0.56
	local slotWidth = 0.20
	local slotSpecs = {
		{ d = 0.52, topY = 1.94 },
		{ d = 1.06, topY = 1.80 },
		{ d = 1.60, topY = 1.64 },
	}

	local function zRange(d1: number, d2: number): (number, number)
		local a = zStartM + dirZ * d1
		local b = zStartM + dirZ * d2
		return math.min(a, b), math.max(a, b)
	end

	-- Smooth S-curve crest dropping from y = 2.38 m at gate pillar down to y = 1.86 m at outer wing pillar
	local function crestHeight(d: number): number
		local t = math.clamp(d / spanM, 0, 1)
		local smooth = t * t * (3 - 2 * t)
		return 2.38 - smooth * 0.52
	end

	-- Solid vivid lime lower wall all the way to ground
	local pz1, pz2 = zRange(0, spanM)
	MapUtils.makeBoxM(
		model,
		"LowerWall",
		xM - halfThick,
		pz1,
		xM + halfThick,
		pz2,
		0,
		slotBottomY,
		limeCol,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Vertical masonry piers between/outside the 3 tall vertical slots
	local maxSlotTop = 1.94
	local outerSlotEndD = slotSpecs[3].d + slotWidth / 2
	local pierRanges = {
		{ 0, slotSpecs[1].d - slotWidth / 2 },
		{ slotSpecs[1].d + slotWidth / 2, slotSpecs[2].d - slotWidth / 2 },
		{ slotSpecs[2].d + slotWidth / 2, slotSpecs[3].d - slotWidth / 2 },
		{ outerSlotEndD, spanM },
	}
	for i, r in ipairs(pierRanges) do
		local z1, z2 = zRange(r[1], r[2])
		local pierTop = if i == 4 then 1.80 else maxSlotTop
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

		-- Fill smoothly from top of piers/headers up to the S-curve crest with zero gaps or z-fighting
		local baseFillY = if dMid >= outerSlotEndD then 1.80 else maxSlotTop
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

		-- Sloped black coping cap segment along the graceful S-curve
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
	zStartM: number, -- inner edge attached to outer wing pillar
	dirZ: number, -- -1 for North, +1 for South
	spanM: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local halfThick = 0.12
	local limeCol = SchoolPalette.Exterior.VividLimeWall
	local trimCol = SchoolPalette.Exterior.FenceBlackTrim
	local winBottomY = 0.86
	local winTopY = 1.12
	local winW = 0.25

	local function zRange(d1: number, d2: number): (number, number)
		local a = zStartM + dirZ * d1
		local b = zStartM + dirZ * d2
		return math.min(a, b), math.max(a, b)
	end

	-- Gentle curve dropping from y = 1.78 m at outer wing pillar to y = 1.48 m at first fence pillar
	local function crestHeight(d: number): number
		local t = math.clamp(d / spanM, 0, 1)
		local smooth = t * t * (3 - 2 * t)
		return 1.78 - smooth * 0.30
	end

	local bz1, bz2 = zRange(0, spanM)
	-- Solid vivid lime lower wall
	MapUtils.makeBoxM(
		model,
		"LowerWall",
		xM - halfThick,
		bz1,
		xM + halfThick,
		bz2,
		0,
		winBottomY,
		limeCol,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Framed cream batik lower panel below the 3 small square cutouts
	makeBatikPanel(
		model,
		"LowerBatikCream",
		xM,
		halfThick,
		bz1 + 0.16,
		bz2 - 0.16,
		0.14,
		0.72,
		SchoolPalette.Exterior.BatikCream,
		"diamond"
	)

	-- 3 small square cutouts spaced evenly across the transition bay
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

	-- Upper wall slices + sloped black top coping cap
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

-- Black wrought-iron gate leaf hinged at (hingeX, hingeZ), swung cleanly open inward (-X)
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
	local baseY = 0.10
	local heightM = 1.72
	local topY = baseY + heightM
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
	leafPart("RailLowerBand", leafWidthM / 2, baseY + 0.38, leafWidthM, 0.04, thick * 0.9)
	leafPart("RailMid", leafWidthM / 2, baseY + heightM * 0.56, leafWidthM, 0.04, thick * 0.9)
	leafPart("RailTop", leafWidthM / 2, topY - 0.04, leafWidthM, 0.055, thick)

	local barCount = 11
	for i = 1, barCount do
		local along = (i / (barCount + 1)) * leafWidthM
		leafPart("Bar_" .. tostring(i), along, baseY + heightM / 2, 0.028, heightM - 0.08, 0.028)
		leafPart("Tip_" .. tostring(i), along, topY + 0.055, 0.038, 0.13, 0.038)
	end

	return model
end

-- Main Gate pillar: vivid lime shaft + black vertical accent strips + stepped white classical capital
local function makeMainGatePillar(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	widthM: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local hw = widthM / 2
	local limeCol = SchoolPalette.Exterior.VividLimeWall
	local trimCol = SchoolPalette.Exterior.FenceBlackTrim
	local whiteCol = SchoolPalette.Exterior.GateCapitalWhite

	-- Vivid lime green square shaft (y = 0 .. 2.60 m)
	MapUtils.makeBoxM(
		model,
		"Shaft",
		xM - hw,
		zM - hw,
		xM + hw,
		zM + hw,
		0,
		2.60,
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
		0.14,
		2.36,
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
		0.14,
		2.36,
		trimCol,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- Crisp black horizontal collar separating lime shaft from white classical capital (y = 2.60 .. 2.66 m)
	MapUtils.makeBoxM(
		model,
		"BlackNeckBand",
		xM - hw - 0.015,
		zM - hw - 0.015,
		xM + hw + 0.015,
		zM + hw + 0.015,
		2.60,
		0.06,
		trimCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Stepped white classical capital (y = 2.66 .. 3.15 m, matching 000848.png)
	local neckW = hw - 0.01
	MapUtils.makeBoxM(
		model,
		"CapitalNeck",
		xM - neckW,
		zM - neckW,
		xM + neckW,
		zM + neckW,
		2.66,
		0.25,
		whiteCol,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- Subtle fluted shadow band around capital neck
	MapUtils.makeBoxM(
		model,
		"CapitalAstragal",
		xM - hw - 0.02,
		zM - hw - 0.02,
		xM + hw + 0.02,
		zM + hw + 0.02,
		2.89,
		0.05,
		whiteCol,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- Stepped mid cornice
	local midW = hw + 0.06
	MapUtils.makeBoxM(
		model,
		"CapitalMidStep",
		xM - midW,
		zM - midW,
		xM + midW,
		zM + midW,
		2.94,
		0.10,
		whiteCol,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- Wide upper abacus directly under gate ceiling soffit
	local topW = hw + 0.11
	MapUtils.makeBoxM(
		model,
		"CapitalAbacus",
		xM - topW,
		zM - topW,
		xM + topW,
		zM + topW,
		3.04,
		0.11,
		whiteCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	return model
end

-- Two-tier Javanese Limasan / Joglo tiled gate roof with crisp white hip ridge ribs (000848.png)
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
	local tileMat = SchoolPalette.Materials.Roof
	local whiteRibCol = SchoolPalette.Exterior.GateCapitalWhite
	local fasciaCol = SchoolPalette.Exterior.GateWoodFascia
	local fasciaMat = SchoolPalette.Materials.WoodPlanks

	-- Wide white ceiling soffit directly atop the stepped white capitals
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

	-- Warm brown wood fascia trim framing all 4 sides of the soffit (y = 3.13 .. 3.38 m)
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
	-- Upper wood molding trim lip around fascia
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

	-- Helper to build a finely layered hipped tiled frustum (reads as authentic overlapping clay genteng courses)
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

	-- Tier 1: Lower gentler hipped skirt (y = 3.36 .. 3.86 m)
	local t1BaseW, t1BaseD = soffitSpanXM + 0.24, soffitSpanZM + 0.24
	local t1TopW, t1TopD = 1.66, 4.56
	local t1Y1, t1Y2 = 3.36, 3.86
	buildTiledTier("LowerSkirt", t1BaseW, t1BaseD, t1TopW, t1TopD, t1Y1, t1Y2, 7)

	-- Tier 2: Upper steeper limasan / joglo crown (y = 3.84 .. 4.74 m)
	local t2BaseW, t2BaseD = 1.62, 4.52
	local t2TopW, t2TopD = 0.22, 2.30
	local t2Y1, t2Y2 = 3.84, 4.74
	buildTiledTier("UpperCrown", t2BaseW, t2BaseD, t2TopW, t2TopD, t2Y1, t2Y2, 11)

	-- Crisp white ridge cap along top N-S ridge + small decorative ridge end tips (000848.png)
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
	-- Small stepped white ridge end accents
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

	-- 4 crisp diagonal white hip ribs on upper tier + 4 on lower skirt tier
	local corners = {
		{ sx = -1, sz = -1, tag = "NW" },
		{ sx = 1, sz = -1, tag = "NE" },
		{ sx = -1, sz = 1, tag = "SW" },
		{ sx = 1, sz = 1, tag = "SE" },
	}
	for _, c in ipairs(corners) do
		-- Lower tier diagonal hip rib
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

		-- Upper tier diagonal hip rib up to top ridge end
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

-- Hanging black LED running-text board suspended under the center of the gate soffit (000848.png)
local function buildGateLedBoard(
	parent: Instance,
	cxM: number,
	czM: number,
	soffitBaseYM: number
): Model
	local model = Instance.new("Model")
	model.Name = "LedRunningTextBoard"
	model.Parent = parent

	local boardX = cxM + 0.24
	local boardW = 2.26
	local boardH = 0.30
	local boardD = 0.14
	local boardTopY = 2.96
	local boardBottomY = boardTopY - boardH
	local boardCenterY = (boardBottomY + boardTopY) / 2

	-- Two steel suspension rods from soffit ceiling down to LED housing
	makeVerticalCylinderM(
		model,
		"RodNorth",
		boardX,
		boardTopY,
		czM - boardW * 0.36,
		0.035,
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
		czM + boardW * 0.36,
		0.035,
		soffitBaseYM - boardTopY,
		SchoolPalette.Gate.WroughtIronBlack,
		SchoolPalette.Materials.Iron,
		false
	)

	-- Slim black aluminum LED housing box
	local housing = MapUtils.makePart(
		model,
		"LedHousing",
		Vector3.new(boardD * STUDS, boardH * STUDS, boardW * STUDS),
		CFrame.new(boardX * STUDS, boardCenterY * STUDS, czM * STUDS),
		SchoolPalette.Exterior.LedSignBlack,
		SchoolPalette.Materials.Iron,
		false
	)

	-- Glowing red/amber LED running-text display on East (+X) face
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
	lbl.Text = "SD NEGERI CIMPON — KREATIF & INOVATIF"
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

local function buildMainGate(parent: Folder, denah: any): (number, number, number)
	local folder = MapUtils.ensureFolder(parent, "MainGate")

	local gate = MapUtils.getZoneById(denah, "gerbang_utama")
	local zNorth = if gate then gate.meters.z_min else -2.37
	local zSouth = if gate then gate.meters.z_max else 1.94
	local zCenter = (zNorth + zSouth) / 2
	local gateX = 0.0
	local pillarW = 0.58

	local northPillarZ = zNorth - pillarW / 2
	local southPillarZ = zSouth + pillarW / 2

	-- Two vivid-lime square pillars with black accent strips & stepped white classical capitals
	makeMainGatePillar(folder, "PillarNorth", gateX, northPillarZ, pillarW)
	makeMainGatePillar(folder, "PillarSouth", gateX, southPillarZ, pillarW)

	-- Wide white ceiling soffit + warm wood fascia + two-tier limasan/joglo tiled roof + white ribs
	local soffitBaseY = 3.15
	buildGateLimasanRoof(folder, gateX, zCenter, 2.40, 6.10, soffitBaseY)

	-- Hanging black LED running-text board under center of soffit
	buildGateLedBoard(folder, gateX, zCenter, soffitBaseY)

	-- Curved vivid-lime wing walls flanking North & South sides with 3 tall vertical slots & black coping
	local wingSpan = 2.40
	makeWingWall(folder, "WingWallNorth", gateX, northPillarZ - pillarW / 2, -1, wingSpan)
	makeWingWall(folder, "WingWallSouth", gateX, southPillarZ + pillarW / 2, 1, wingSpan)

	-- Outer wing pillars with black recessed vertical panel + stepped white base & lime lotus tip
	local outerWingPillarW = 0.44
	local outerWingPillarH = 1.90
	local northWingEndZ = northPillarZ - pillarW / 2 - wingSpan - outerWingPillarW / 2
	local southWingEndZ = southPillarZ + pillarW / 2 + wingSpan + outerWingPillarW / 2
	makeFencePillar(
		folder,
		"WingPillarNorth",
		gateX,
		northWingEndZ,
		outerWingPillarW,
		outerWingPillarH,
		1.02
	)
	makeFencePillar(
		folder,
		"WingPillarSouth",
		gateX,
		southWingEndZ,
		outerWingPillarW,
		outerWingPillarH,
		1.02
	)

	-- Two black wrought-iron gate leaves swung neatly open inward (-X)
	makeGateLeaf(folder, "GateLeafNorth", -0.26, zNorth + 0.04, 1.96, Vector3.new(-0.99, 0, 0.08))
	makeGateLeaf(folder, "GateLeafSouth", -0.26, zSouth - 0.04, 1.96, Vector3.new(-0.99, 0, -0.08))

	return northWingEndZ, southWingEndZ, outerWingPillarW
end

-- Vivid-lime fence bay with sculpted classical black balusters + framed batik lower panel + black top coping
local function makeBalusterBatikBay(
	parent: Instance,
	name: string,
	xM: number,
	z1: number,
	z2: number,
	panelColor: Color3,
	motifStyle: string
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local halfThick = 0.11
	local lowWallTopY = 0.78
	local sillTopY = 0.84
	local balusterTopY = 1.32
	local friezeTopY = 1.39
	local copingTopY = 1.50

	local limeCol = SchoolPalette.Exterior.VividLimeWall
	local trimCol = SchoolPalette.Exterior.FenceBlackTrim

	-- Lower vivid lime masonry wall
	MapUtils.makeBoxM(
		model,
		"LowerWall",
		xM - halfThick,
		z1,
		xM + halfThick,
		z2,
		0,
		lowWallTopY,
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
		0.14,
		0.66,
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

	-- Slim vivid lime upper frieze band right under black coping rail (000858 & 000905)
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

	-- Prominent black top coping rail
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

-- North perimeter boundary wall separating SDN Cimpon from Rumah Tetangga Utara (000914.png)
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
	local wallH = 1.56
	local copingH = 0.09

	-- Main concrete/plaster boundary wall
	MapUtils.makeBoxM(
		model,
		"WallBody",
		westEndXM,
		wallZM - halfThick,
		eastEndXM,
		wallZM + halfThick,
		0,
		wallH,
		SchoolPalette.Exterior.WeatheredWallGrey,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- Dark weathered top coping cap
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

	-- Structural concrete pilasters spaced along the north wall
	local span = eastEndXM - westEndXM
	local pilasterCount = 5
	for i = 1, pilasterCount do
		local px = westEndXM + ((i - 1) / pilasterCount) * span
		MapUtils.makeBoxM(
			model,
			"Pilaster_" .. tostring(i),
			px - 0.14,
			wallZM - halfThick - 0.03,
			px + 0.14,
			wallZM + halfThick + 0.03,
			0,
			wallH + copingH + 0.03,
			SchoolPalette.Exterior.WeatheredWallGrey,
			SchoolPalette.Materials.Plinth,
			true
		)
	end
end

local function buildEastPerimeterFence(
	parent: Folder,
	northWingEndZ: number,
	southWingEndZ: number,
	outerWingPillarW: number
)
	local folder = MapUtils.ensureFolder(parent, "EastPerimeterFence")
	local fenceX = 0.0
	local pillarW = 0.40
	local pillarH = 1.52
	local transSpan = 2.20

	-- NORTH SECTION: transition bay + 6 baluster/batik bays up to z = -22.60 (NE corner)
	local northEdge = northWingEndZ - outerWingPillarW / 2
	makeTransitionBay(folder, "NorthTransitionBay", fenceX, northEdge, -1, transSpan)

	local northTransEnd = northEdge - transSpan
	local northTransPillarZ = northTransEnd - pillarW / 2
	makeFencePillar(folder, "NorthPillar_0", fenceX, northTransPillarZ, pillarW, pillarH, 0.85)

	local northStart = northTransPillarZ - pillarW / 2
	local northCornerZ = -22.60
	local northBays = 6
	local northBayStep = (northStart - northCornerZ) / northBays

	-- Authentic June 2026 batik sequence going north (000848 -> 000858 -> 000905)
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
			pillarH,
			0.85
		)
	end

	-- North perimeter wall running West from NE corner (x = 0.0) to x = -16.5 behind Mushola & R. Alat Olahraga
	buildNorthPerimeterWall(folder, -22.68, -0.20, -16.5)

	-- SOUTH SECTION: transition bay + 4 baluster/batik bays stopping cleanly at z = 17.10 (parkiran_sepeda east wall)
	local southEdge = southWingEndZ + outerWingPillarW / 2
	makeTransitionBay(folder, "SouthTransitionBay", fenceX, southEdge, 1, transSpan)

	local southTransEnd = southEdge + transSpan
	local southTransPillarZ = southTransEnd + pillarW / 2
	makeFencePillar(folder, "SouthPillar_0", fenceX, southTransPillarZ, pillarW, pillarH, 0.85)

	local southStart = southTransPillarZ + pillarW / 2
	local southEndPillarZ = 16.90 -- outer south edge reaches 16.90 + 0.20 = 17.10 flush with parkiran_sepeda
	local southBays = 4
	local southBayStep = (southEndPillarZ - southStart) / southBays

	-- Authentic June 2026 batik sequence going south (000830 -> 000816)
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
			pillarH,
			0.85
		)
	end
end

-- 4 White Identity Signs mounted in a tight contiguous horizontal row south of the gate (000830.png)
local function buildIdentitySigns(parent: Folder)
	local folder = MapUtils.ensureFolder(parent, "IdentitySigns")
	local signFaceX = 0.05
	local postX = -0.18
	local bottomY = 1.98
	local heightM = 0.96
	local postCol = SchoolPalette.Gate.WroughtIronBlack
	local postMat = SchoolPalette.Materials.Iron

	local function makeContiguousSign(
		name: string,
		z1: number,
		z2: number,
		textColor: Color3,
		text: string,
		hasSraTriStripe: boolean
	)
		local m = Instance.new("Model")
		m.Name = name
		m.Parent = folder

		local cz = (z1 + z2) / 2
		local widthM = z2 - z1
		local cy = bottomY + heightM / 2

		-- Two slim black steel support posts tucked behind the fence with horizontal brackets
		for idx, pz in ipairs({ z1 + 0.22, z2 - 0.22 }) do
			makeVerticalCylinderM(
				m,
				"Post_" .. tostring(idx),
				postX,
				0,
				pz,
				0.045,
				bottomY + heightM * 0.90,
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
				bottomY + heightM * 0.78,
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

		-- Dark outer perimeter steel frame backing
		MapUtils.makeBoxM(
			m,
			"FrameBacking",
			signFaceX - 0.055,
			z1 - 0.025,
			signFaceX - 0.005,
			z2 + 0.025,
			bottomY - 0.025,
			heightM + 0.05,
			SchoolPalette.Exterior.FenceBlackTrim,
			SchoolPalette.Materials.Iron,
			false
		)

		-- East-facing (+X) white signboard with SurfaceGui text
		MapUtils.makeSign(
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

		-- Red / orange / green tri-color header accent bar on Sekolah Ramah Anak sign (000830.png)
		if hasSraTriStripe then
			local segW = widthM / 3
			local stripeY = bottomY + heightM - 0.08
			local stripeH = 0.08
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

	-- Tight contiguous horizontal row just south of the south wing wall (South -> North matching 000830.png)
	makeContiguousSign(
		"Sign1_KorwilKretek",
		11.48,
		13.36,
		SchoolPalette.Exterior.SignTextBlue,
		"KORWIL KRETEK\nSD NEGERI CIMPON",
		false
	)
	makeContiguousSign(
		"Sign2_Perpustakaan",
		9.54,
		11.42,
		SchoolPalette.Mushola.BrightGreenWall,
		"PERPUSTAKAAN\nTunas Ilmu\nSD NEGERI CIMPON",
		false
	)
	makeContiguousSign(
		"Sign3_TPUKS",
		7.60,
		9.48,
		SchoolPalette.Exterior.SignTextBlue,
		"TIM PELAKSANA UKS\n(TP-UKS)\nSD NEGERI CIMPON",
		false
	)
	makeContiguousSign(
		"Sign4_SekolahRamahAnak",
		5.66,
		7.54,
		SchoolPalette.Exterior.FadedRedText,
		"SEKOLAH RAMAH ANAK\nSD NEGERI CIMPON",
		true
	)
end

local function buildSpawnLocation(parent: Folder)
	local spawnPos = Vector3.new(-3.4, 0.05, -0.2) * STUDS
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
