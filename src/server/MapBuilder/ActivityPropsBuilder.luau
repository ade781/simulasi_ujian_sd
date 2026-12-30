--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))

local MapUtils = require(script.Parent.MapUtils)

local ActivityPropsBuilder = {}

local STUDS = Config.STUDS_PER_METER
local STASH_FOLDER_NAME = "ActivityPropsStash"
local OLAHRAGA_MODEL_NAME = "OlahragaProps"
local PRAMUKA_MODEL_NAME = "PramukaProps"

local function ensureStash(): Folder
	return MapUtils.ensureFolder(ServerStorage, STASH_FOLDER_NAME)
end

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
	canCollide: boolean?,
	castShadow: boolean?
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
	if castShadow ~= nil then
		p.CastShadow = castShadow
	end
	p.Parent = parent
	return p
end

local function makeBeamBetweenM(
	parent: Instance,
	name: string,
	p1M: Vector3,
	p2M: Vector3,
	thicknessM: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?,
	castShadow: boolean?
): Part
	local delta = p2M - p1M
	local midM = (p1M + p2M) / 2
	local p = MapUtils.makePart(
		parent,
		name,
		Vector3.new(thicknessM * STUDS, thicknessM * STUDS, delta.Magnitude * STUDS),
		CFrame.lookAt(midM * STUDS, p2M * STUDS),
		color,
		material,
		canCollide
	)
	if castShadow ~= nil then
		p.CastShadow = castShadow
	end
	return p
end

local function makeTrainingCone(
	parent: Instance,
	name: string,
	cxM: number,
	baseYM: number,
	czM: number
): Model
	local cone = Instance.new("Model")
	cone.Name = name
	cone.Parent = parent

	local orange = SchoolPalette.Activities.SportConeOrange
	local white = SchoolPalette.Courtyard.FlagWhite

	local base = MapUtils.makeBoxM(
		cone,
		"ConeBase",
		cxM - 0.14,
		czM - 0.14,
		cxM + 0.14,
		czM + 0.14,
		baseYM,
		0.035,
		orange,
		Enum.Material.SmoothPlastic,
		false
	)
	base.CastShadow = false

	local tiers = {
		{ y = 0.035, h = 0.09, d = 0.20, col = orange },
		{ y = 0.125, h = 0.08, d = 0.155, col = white },
		{ y = 0.205, h = 0.09, d = 0.115, col = orange },
		{ y = 0.295, h = 0.075, d = 0.075, col = orange },
	}
	for i, tier in ipairs(tiers) do
		makeVerticalCylinderM(
			cone,
			"ConeTier_" .. tostring(i),
			cxM,
			baseYM + tier.y,
			czM,
			tier.d,
			tier.h,
			tier.col,
			Enum.Material.SmoothPlastic,
			false,
			false
		)
	end

	return cone
end

local function makeSportsBall(
	parent: Instance,
	name: string,
	cxM: number,
	baseYM: number,
	czM: number,
	diameterM: number,
	primaryColor: Color3,
	stripeColor: Color3
): Part
	local centerY = (baseYM + diameterM / 2) * STUDS
	local ball = Instance.new("Part")
	ball.Name = name
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(diameterM * STUDS, diameterM * STUDS, diameterM * STUDS)
	ball.CFrame = CFrame.new(cxM * STUDS, centerY, czM * STUDS)
	ball.Anchored = true
	ball.CanCollide = false
	ball.CastShadow = false
	ball.TopSurface = Enum.SurfaceType.Smooth
	ball.BottomSurface = Enum.SurfaceType.Smooth
	ball.Color = primaryColor
	ball.Material = Enum.Material.SmoothPlastic
	ball.Parent = parent

	-- Equator color accent ring for recognizable two-tone ball look
	local band = Instance.new("Part")
	band.Name = name .. "_Stripe"
	band.Shape = Enum.PartType.Cylinder
	band.Size = Vector3.new(
		diameterM * 0.26 * STUDS,
		diameterM * 1.02 * STUDS,
		diameterM * 1.02 * STUDS
	)
	band.CFrame = CFrame.new(cxM * STUDS, centerY, czM * STUDS)
		* CFrame.Angles(math.rad(25), math.rad(15), math.rad(90))
	band.Anchored = true
	band.CanCollide = false
	band.CastShadow = false
	band.TopSurface = Enum.SurfaceType.Smooth
	band.BottomSurface = Enum.SurfaceType.Smooth
	band.Color = stripeColor
	band.Material = Enum.Material.SmoothPlastic
	band.Parent = parent

	return ball
end

local function buildOlahragaProps(parent: Instance, baseY: number): Model
	local model = Instance.new("Model")
	model.Name = OLAHRAGA_MODEL_NAME
	model.Parent = parent

	-- 1) 8 orange training cones in 2 slalom rows (X = -7.6..-5.6, Z = -10.5..-3.0)
	local conesFolder = MapUtils.ensureFolder(model, "SlalomCones")
	local coneXs = { -7.5, -5.5 }
	local coneZs = { -10.5, -8.0, -5.5, -3.0 }
	local coneIdx = 0
	for _, cx in ipairs(coneXs) do
		for _, cz in ipairs(coneZs) do
			coneIdx += 1
			makeTrainingCone(conesFolder, "TrainingCone_" .. tostring(coneIdx), cx, baseY, cz)
		end
	end

	-- 2) 4 blue exercise mats (SmoothPlastic, flush on paving, X = -4.2..-2.5, Z = -10.2..-4.2)
	local matsFolder = MapUtils.ensureFolder(model, "ExerciseMats")
	local matBlue = SchoolPalette.Activities.SportMatBlue
	local matTrim = Color3.fromRGB(34, 94, 168)
	local matPositions = {
		{ x = -3.9, z = -9.2 },
		{ x = -2.8, z = -9.2 },
		{ x = -3.9, z = -6.0 },
		{ x = -2.8, z = -6.0 },
	}
	for i, pos in ipairs(matPositions) do
		local mat = MapUtils.makeBoxM(
			matsFolder,
			"ExerciseMat_" .. tostring(i),
			pos.x - 0.38,
			pos.z - 0.90,
			pos.x + 0.38,
			pos.z + 0.90,
			baseY,
			0.025,
			matBlue,
			Enum.Material.SmoothPlastic,
			false
		)
		mat.CastShadow = false

		-- Subtle rolled bolster lip at north edge of mat
		local roll = MapUtils.makeBoxM(
			matsFolder,
			"ExerciseMatTrim_" .. tostring(i),
			pos.x - 0.38,
			pos.z - 0.90,
			pos.x + 0.38,
			pos.z - 0.78,
			baseY + 0.025,
			0.015,
			matTrim,
			Enum.Material.SmoothPlastic,
			false
		)
		roll.CastShadow = false
	end

	-- 3) 2 sports balls (red-white & yellow-blue, Shape = Ball, CanCollide = false)
	local ballsFolder = MapUtils.ensureFolder(model, "SportsBalls")
	makeSportsBall(
		ballsFolder,
		"BallRedWhite",
		-4.35,
		baseY,
		-3.2,
		0.28,
		SchoolPalette.Courtyard.FlagWhite,
		SchoolPalette.Courtyard.FlagRed
	)
	makeSportsBall(
		ballsFolder,
		"BallYellowBlue",
		-3.25,
		baseY,
		-2.4,
		0.28,
		SchoolPalette.Construction.HazardYellow,
		SchoolPalette.Activities.SportMatBlue
	)

	-- 4) Coach equipment stand + SportPrompt (south end of activity zone, X = -5.4, Z = 0.6)
	local stand = Instance.new("Model")
	stand.Name = "CoachEquipmentStand"
	stand.Parent = model

	local sx = -5.4
	local sz = 0.6
	local metalDark = SchoolPalette.Exterior.FenceBlackTrim
	local woodTop = SchoolPalette.Interior.DeskDarkWood

	-- 4 tubular legs
	for i, offset in ipairs({
		{ -0.52, -0.26 },
		{ 0.52, -0.26 },
		{ -0.52, 0.26 },
		{ 0.52, 0.26 },
	}) do
		MapUtils.makeBoxM(
			stand,
			"StandLeg_" .. tostring(i),
			sx + offset[1] - 0.03,
			sz + offset[2] - 0.03,
			sx + offset[1] + 0.03,
			sz + offset[2] + 0.03,
			baseY,
			0.82,
			metalDark,
			SchoolPalette.Materials.Iron,
			true
		)
	end

	-- Lower equipment shelf
	MapUtils.makeBoxM(
		stand,
		"StandLowerShelf",
		sx - 0.52,
		sz - 0.26,
		sx + 0.52,
		sz + 0.26,
		baseY + 0.24,
		0.04,
		SchoolPalette.Exterior.GalvalumSilver,
		SchoolPalette.Materials.Iron,
		true
	)

	-- Main tabletop body (hosts SportPrompt)
	local standBody = MapUtils.makeBoxM(
		stand,
		"StandTableTop",
		sx - 0.58,
		sz - 0.32,
		sx + 0.58,
		sz + 0.32,
		baseY + 0.82,
		0.06,
		woodTop,
		SchoolPalette.Materials.Wood,
		true
	)

	-- Front blue-orange coach board facing South (+Z)
	local sportSign = MapUtils.makeSign(
		stand,
		"CoachStandSign",
		Vector3.new(1.06 * STUDS, 0.44 * STUDS, 0.04 * STUDS),
		CFrame.new(sx * STUDS, (baseY + 0.56) * STUDS, (sz + 0.31) * STUDS),
		SchoolPalette.Activities.SportMatBlue,
		SchoolPalette.Courtyard.FlagWhite,
		"SENAM & OLAHRAGA\nSDN CIMPON",
		Enum.NormalId.Back,
		Enum.Font.GothamBold
	)
	sportSign.CastShadow = false

	-- Coach clipboard & cone stack accent on tabletop (non-colliding)
	local clipboard = MapUtils.makeBoxM(
		stand,
		"CoachClipboard",
		sx - 0.38,
		sz - 0.14,
		sx - 0.14,
		sz + 0.16,
		baseY + 0.88,
		0.02,
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.Wood,
		false
	)
	clipboard.CastShadow = false
	local paper = MapUtils.makeBoxM(
		stand,
		"CoachChecklist",
		sx - 0.35,
		sz - 0.10,
		sx - 0.17,
		sz + 0.13,
		baseY + 0.90,
		0.008,
		SchoolPalette.Courtyard.FlagWhite,
		Enum.Material.SmoothPlastic,
		false
	)
	paper.CastShadow = false
	makeTrainingCone(stand, "SpareMiniCone", sx + 0.30, baseY + 0.88, sz)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SportPrompt"
	prompt.ActionText = "Ikuti Olahraga"
	prompt.ObjectText = "Senam & Olahraga"
	prompt.MaxActivationDistance = 14
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("ActivityId", "olahraga")
	prompt.Parent = standBody

	stand.PrimaryPart = standBody
	model.PrimaryPart = standBody
	return model
end

local function buildScoutTent(parent: Instance, cx: number, cz: number, baseY: number): Model
	local tent = Instance.new("Model")
	tent.Name = "TendaRegu"
	tent.Parent = parent

	local khaki = SchoolPalette.Activities.ScoutKhaki
	local khakiShade = Color3.fromRGB(164, 140, 96)
	local brown = SchoolPalette.Activities.ScoutBrown
	local bamboo = SchoolPalette.Construction.BambooScaffold

	local halfW = 1.15 -- X half-width (2.3m total)
	local halfL = 1.45 -- Z half-length (2.9m total)
	local ridgeH = 1.72
	local slopeLen = math.sqrt(halfW * halfW + ridgeH * ridgeH) + 0.14
	local slopeAngle = math.atan2(ridgeH, halfW)

	-- Groundsheet floor tarp flush on paving
	local tarp = MapUtils.makeBoxM(
		tent,
		"TentFloorTarp",
		cx - halfW,
		cz - halfL,
		cx + halfW,
		cz + halfL,
		baseY,
		0.025,
		brown,
		Enum.Material.SmoothPlastic,
		false
	)
	tarp.CastShadow = false

	-- 2 angled canvas A-frame roofs (West & East slopes)
	local roofMidY = baseY + ridgeH / 2
	MapUtils.makePart(
		tent,
		"TentRoofWest",
		Vector3.new(slopeLen * STUDS, 0.05 * STUDS, (halfL * 2 + 0.18) * STUDS),
		CFrame.new((cx - halfW / 2) * STUDS, roofMidY * STUDS, cz * STUDS)
			* CFrame.Angles(0, 0, slopeAngle),
		khaki,
		Enum.Material.Fabric,
		true
	)
	MapUtils.makePart(
		tent,
		"TentRoofEast",
		Vector3.new(slopeLen * STUDS, 0.05 * STUDS, (halfL * 2 + 0.18) * STUDS),
		CFrame.new((cx + halfW / 2) * STUDS, roofMidY * STUDS, cz * STUDS)
			* CFrame.Angles(0, 0, -slopeAngle),
		khaki,
		Enum.Material.Fabric,
		true
	)

	-- Rear closed canvas flap (North end, stepped panels inside A-frame)
	local backZ = cz - halfL + 0.03
	for i = 1, 4 do
		local frac = (i - 0.5) / 4
		local tierW = halfW * 2 * (1 - frac * 0.82)
		local tierH = ridgeH / 4
		MapUtils.makeBoxM(
			tent,
			"TentRearFlap_" .. tostring(i),
			cx - tierW / 2,
			backZ - 0.02,
			cx + tierW / 2,
			backZ + 0.02,
			baseY + (i - 1) * tierH,
			tierH + 0.03,
			khakiShade,
			Enum.Material.Fabric,
			false
		)
	end

	-- Bamboo vertical end poles + ridge pole
	makeVerticalCylinderM(
		tent,
		"BambooPoleNorth",
		cx,
		baseY,
		cz - halfL - 0.04,
		0.065,
		ridgeH + 0.14,
		bamboo,
		SchoolPalette.Materials.Wood,
		true
	)
	makeVerticalCylinderM(
		tent,
		"BambooPoleSouth",
		cx,
		baseY,
		cz + halfL + 0.04,
		0.065,
		ridgeH + 0.14,
		bamboo,
		SchoolPalette.Materials.Wood,
		true
	)
	local ridgePole = Instance.new("Part")
	ridgePole.Name = "BambooRidgePole"
	ridgePole.Shape = Enum.PartType.Cylinder
	ridgePole.Size = Vector3.new((halfL * 2 + 0.34) * STUDS, 0.065 * STUDS, 0.065 * STUDS)
	ridgePole.CFrame = CFrame.new(cx * STUDS, (baseY + ridgeH + 0.04) * STUDS, cz * STUDS)
		* CFrame.Angles(0, math.rad(90), 0)
	ridgePole.Anchored = true
	ridgePole.CanCollide = false
	ridgePole.TopSurface = Enum.SurfaceType.Smooth
	ridgePole.BottomSurface = Enum.SurfaceType.Smooth
	ridgePole.Color = bamboo
	ridgePole.Material = SchoolPalette.Materials.Wood
	ridgePole.Parent = tent

	-- 4 wooden corner stakes + taut guy-lines (non-colliding)
	local ropeColor = Color3.fromRGB(224, 212, 184)
	for i, corner in ipairs({
		{ sx = -1, sz = -1 },
		{ sx = 1, sz = -1 },
		{ sx = -1, sz = 1 },
		{ sx = 1, sz = 1 },
	}) do
		local eaveM = Vector3.new(cx + corner.sx * halfW, baseY + 0.10, cz + corner.sz * halfL)
		local stakeX = cx + corner.sx * (halfW + 0.42)
		local stakeZ = cz + corner.sz * (halfL + 0.25)
		local stakeTopM = Vector3.new(stakeX, baseY + 0.18, stakeZ)

		makeBeamBetweenM(
			tent,
			"GuyRope_" .. tostring(i),
			eaveM,
			stakeTopM,
			0.014,
			ropeColor,
			Enum.Material.Fabric,
			false,
			false
		)
		local stake = MapUtils.makePart(
			tent,
			"TentStake_" .. tostring(i),
			Vector3.new(0.04 * STUDS, 0.24 * STUDS, 0.04 * STUDS),
			CFrame.new(stakeX * STUDS, (baseY + 0.10) * STUDS, stakeZ * STUDS)
				* CFrame.Angles(0, 0, math.rad(-corner.sx * 18)),
			brown,
			SchoolPalette.Materials.Wood,
			false
		)
		stake.CastShadow = false
	end

	return tent
end

local function buildScoutPoleRackAndFlags(
	parent: Instance,
	cx: number,
	cz: number,
	baseY: number
): Model
	local rack = Instance.new("Model")
	rack.Name = "ScoutPoleRackAndSemaphore"
	rack.Parent = parent

	local bamboo = SchoolPalette.Construction.BambooScaffold
	local ropeDark = SchoolPalette.Activities.ScoutBrown
	local flagRed = SchoolPalette.Courtyard.FlagRed
	local flagYellow = SchoolPalette.Construction.HazardYellow

	-- Twin crossed bamboo A-legs at north and south ends + horizontal crossbar
	for i, dz in ipairs({ -0.58, 0.58 }) do
		makeBeamBetweenM(
			rack,
			"RackLegA_" .. tostring(i),
			Vector3.new(cx - 0.36, baseY, cz + dz),
			Vector3.new(cx + 0.20, baseY + 1.18, cz + dz),
			0.055,
			bamboo,
			SchoolPalette.Materials.Wood,
			false,
			false
		)
		makeBeamBetweenM(
			rack,
			"RackLegB_" .. tostring(i),
			Vector3.new(cx + 0.36, baseY, cz + dz),
			Vector3.new(cx - 0.20, baseY + 1.18, cz + dz),
			0.055,
			bamboo,
			SchoolPalette.Materials.Wood,
			false,
			false
		)
		-- Lashing knot collar
		makeVerticalCylinderM(
			rack,
			"RackLashing_" .. tostring(i),
			cx,
			baseY + 0.72,
			cz + dz,
			0.11,
			0.08,
			ropeDark,
			Enum.Material.Fabric,
			false,
			false
		)
	end

	makeBeamBetweenM(
		rack,
		"RackCrossbar",
		Vector3.new(cx, baseY + 0.78, cz - 0.72),
		Vector3.new(cx, baseY + 0.78, cz + 0.72),
		0.055,
		bamboo,
		SchoolPalette.Materials.Wood,
		false,
		false
	)

	-- 2 red-yellow semaphore flags on crossed poles (CanCollide = false, CastShadow = false)
	local flagSpecs = {
		{ name = "SemaphoreFlag_1", dz = -0.34, tiltZ = 22 },
		{ name = "SemaphoreFlag_2", dz = 0.34, tiltZ = -22 },
	}
	for _, spec in ipairs(flagSpecs) do
		local poleBaseM = Vector3.new(cx, baseY + 0.52, cz + spec.dz)
		local rad = math.rad(spec.tiltZ)
		local poleLen = 1.18
		local poleTopM = poleBaseM
			+ Vector3.new(math.sin(rad) * poleLen, math.cos(rad) * poleLen, 0)

		makeBeamBetweenM(
			rack,
			spec.name .. "_Pole",
			poleBaseM,
			poleTopM,
			0.032,
			bamboo,
			SchoolPalette.Materials.Wood,
			false,
			false
		)

		-- Square semaphore cloth split into bold red & yellow halves
		local flagCF = CFrame.new((poleTopM + Vector3.new(0, -0.22, 0.24)) * STUDS)
			* CFrame.Angles(0, math.rad(12), math.rad(spec.tiltZ * 0.4))
		local redHalf = MapUtils.makePart(
			rack,
			spec.name .. "_Red",
			Vector3.new(0.016 * STUDS, 0.21 * STUDS, 0.42 * STUDS),
			flagCF * CFrame.new(0, 0.105 * STUDS, 0),
			flagRed,
			Enum.Material.Fabric,
			false
		)
		redHalf.CastShadow = false

		local yellowHalf = MapUtils.makePart(
			rack,
			spec.name .. "_Yellow",
			Vector3.new(0.016 * STUDS, 0.21 * STUDS, 0.42 * STUDS),
			flagCF * CFrame.new(0, -0.105 * STUDS, 0),
			flagYellow,
			Enum.Material.Fabric,
			false
		)
		yellowHalf.CastShadow = false
	end

	return rack
end

local function buildCampfire(parent: Instance, cx: number, cz: number, baseY: number): Model
	local fire = Instance.new("Model")
	fire.Name = "ApiUnggunSimulasi"
	fire.Parent = parent

	-- Dark ash bed flush on paving
	makeVerticalCylinderM(
		fire,
		"AshBed",
		cx,
		baseY,
		cz,
		1.15,
		0.03,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		false,
		false
	)

	-- Ring of 10 grey stones
	local stoneCount = 10
	local ringR = 0.60
	for i = 1, stoneCount do
		local angle = (i / stoneCount) * math.pi * 2
		local sx = cx + math.cos(angle) * ringR
		local sz = cz + math.sin(angle) * ringR
		local stoneCol = if i % 2 == 0
			then SchoolPalette.Courtyard.HexPavingBorder
			else SchoolPalette.Exterior.StairConcreteRiser
		local stone = MapUtils.makePart(
			fire,
			"RingStone_" .. tostring(i),
			Vector3.new(0.24 * STUDS, 0.16 * STUDS, 0.20 * STUDS),
			CFrame.new(sx * STUDS, (baseY + 0.08) * STUDS, sz * STUDS)
				* CFrame.Angles(0, -angle, 0),
			stoneCol,
			Enum.Material.Slate,
			true
		)
		stone.CastShadow = false
	end

	-- Stacked wood logs in teepee formation
	local logWood = SchoolPalette.Interior.DeskDarkWood
	local logCount = 6
	for i = 1, logCount do
		local angle = (i / logCount) * math.pi * 2 + 0.2
		local p1 = Vector3.new(
			cx + math.cos(angle) * 0.42,
			baseY + 0.05,
			cz + math.sin(angle) * 0.42
		)
		local p2 = Vector3.new(
			cx - math.cos(angle) * 0.08,
			baseY + 0.56,
			cz - math.sin(angle) * 0.08
		)
		makeBeamBetweenM(
			fire,
			"CampfireLog_" .. tostring(i),
			p1,
			p2,
			0.095,
			logWood,
			SchoolPalette.Materials.Wood,
			false,
			false
		)
	end

	-- Warm orange Neon glow ember core (strictly non-damaging visual prop)
	local emberCore = Instance.new("Part")
	emberCore.Name = "WarmEmberGlow"
	emberCore.Shape = Enum.PartType.Ball
	emberCore.Size = Vector3.new(0.38 * STUDS, 0.30 * STUDS, 0.38 * STUDS)
	emberCore.CFrame = CFrame.new(cx * STUDS, (baseY + 0.20) * STUDS, cz * STUDS)
	emberCore.Anchored = true
	emberCore.CanCollide = false
	emberCore.CastShadow = false
	emberCore.Color = SchoolPalette.Activities.CampfireWarm
	emberCore.Material = Enum.Material.Neon
	emberCore.Parent = fire

	local upperFlame = MapUtils.makePart(
		fire,
		"WarmFlameTip",
		Vector3.new(0.20 * STUDS, 0.28 * STUDS, 0.20 * STUDS),
		CFrame.new(cx * STUDS, (baseY + 0.38) * STUDS, cz * STUDS)
			* CFrame.Angles(0, math.rad(45), 0),
		Color3.fromRGB(255, 196, 72),
		Enum.Material.Neon,
		false
	)
	upperFlame.CastShadow = false

	local light = Instance.new("PointLight")
	light.Color = SchoolPalette.Activities.CampfireWarm
	light.Brightness = 1.6
	light.Range = 18
	light.Shadows = false
	light.Parent = emberCore

	return fire
end

local function buildPramukaProps(parent: Instance, baseY: number): Model
	local model = Instance.new("Model")
	model.Name = PRAMUKA_MODEL_NAME
	model.Parent = parent

	-- 1) Classic khaki A-frame mini scout tent (tenda regu)
	buildScoutTent(model, -6.7, -8.5, baseY)

	-- 2) Crossed bamboo scout poles rack + 2 red-yellow semaphore flags
	buildScoutPoleRackAndFlags(model, -3.4, -8.3, baseY)

	-- 3) Simulated stone-ring campfire (non-damaging)
	buildCampfire(model, -5.3, -3.8, baseY)

	-- 4) Signboard via MapUtils.makeSign + ScoutPrompt (south end, X = -5.4, Z = 0.6)
	local signModel = Instance.new("Model")
	signModel.Name = "PramukaSignboard"
	signModel.Parent = model

	local sx = -5.4
	local sz = 0.6
	local boardW = 1.65
	local boardH = 0.72
	local boardBaseY = baseY + 0.92
	local scoutBrown = SchoolPalette.Activities.ScoutBrown
	local bamboo = SchoolPalette.Construction.BambooScaffold

	-- Twin grounded bamboo posts
	for i, dx in ipairs({ -boardW / 2 - 0.05, boardW / 2 + 0.05 }) do
		makeVerticalCylinderM(
			signModel,
			"SignPost_" .. tostring(i),
			sx + dx,
			baseY,
			sz,
			0.07,
			boardBaseY + boardH + 0.14,
			bamboo,
			SchoolPalette.Materials.Wood,
			true
		)
	end

	-- Wooden backing frame (hosts ScoutPrompt)
	local frame = MapUtils.makeBoxM(
		signModel,
		"SignBoardFrame",
		sx - boardW / 2 - 0.04,
		sz - 0.04,
		sx + boardW / 2 + 0.04,
		sz + 0.04,
		boardBaseY - 0.04,
		boardH + 0.08,
		scoutBrown,
		SchoolPalette.Materials.Wood,
		true
	)

	-- Front sign face facing South (+Z = Enum.NormalId.Back)
	local signPart = MapUtils.makeSign(
		signModel,
		"PramukaTitleSign",
		Vector3.new(boardW * STUDS, boardH * STUDS, 0.03 * STUDS),
		CFrame.new(sx * STUDS, (boardBaseY + boardH / 2) * STUDS, (sz + 0.045) * STUDS),
		scoutBrown,
		Color3.fromRGB(250, 244, 224),
		"PRAMUKA SIAGA & PENGGALANG\nSDN CIMPON",
		Enum.NormalId.Back,
		Enum.Font.GothamBold
	)
	signPart.CastShadow = false

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ScoutPrompt"
	prompt.ActionText = "Latihan Pramuka"
	prompt.ObjectText = "Ekstrakurikuler Pramuka"
	prompt.MaxActivationDistance = 14
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("ActivityId", "pramuka")
	prompt.Parent = frame

	signModel.PrimaryPart = frame
	model.PrimaryPart = frame
	return model
end

function ActivityPropsBuilder.setActiveOwner(
	activityRoot: Folder,
	owner: Types.CourtyardOwner
)
	local stash = ensureStash()
	local olahraga = activityRoot:FindFirstChild(OLAHRAGA_MODEL_NAME)
		or stash:FindFirstChild(OLAHRAGA_MODEL_NAME)
	local pramuka = activityRoot:FindFirstChild(PRAMUKA_MODEL_NAME)
		or stash:FindFirstChild(PRAMUKA_MODEL_NAME)

	if owner == "olahraga" then
		if olahraga then
			olahraga.Parent = activityRoot
		end
		if pramuka then
			pramuka.Parent = stash
		end
	elseif owner == "pramuka" then
		if pramuka then
			pramuka.Parent = activityRoot
		end
		if olahraga then
			olahraga.Parent = stash
		end
	else
		if olahraga then
			olahraga.Parent = stash
		end
		if pramuka then
			pramuka.Parent = stash
		end
	end

	activityRoot:SetAttribute("ActiveCourtyardOwner", owner)
end

function ActivityPropsBuilder.build(parent: Folder, denah: any): Folder
	local halaman = MapUtils.getZoneById(denah, "halaman")
	assert(halaman ~= nil, "Missing required zone in denah: halaman")

	local baseY = halaman.floor_elevation_m or 0.0
	local stash = ensureStash()

	-- Clean any stale copies on rebuild so there are never duplicate models
	for _, container in ipairs({ parent, stash }) do
		local oldOlahraga = container:FindFirstChild(OLAHRAGA_MODEL_NAME)
		if oldOlahraga then
			oldOlahraga:Destroy()
		end
		local oldPramuka = container:FindFirstChild(PRAMUKA_MODEL_NAME)
		if oldPramuka then
			oldPramuka:Destroy()
		end
	end

	-- Default on build: store both models in ServerStorage.ActivityPropsStash
	buildOlahragaProps(stash, baseY)
	buildPramukaProps(stash, baseY)
	ActivityPropsBuilder.setActiveOwner(parent, "none")

	return parent
end

return ActivityPropsBuilder
