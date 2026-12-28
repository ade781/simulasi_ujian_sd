--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local PropBuilder = {}

local STUDS = Config.STUDS_PER_METER

local function requireZone(denah: any, id: string): MapUtils.ZoneDef
	local z = MapUtils.getZoneById(denah, id)
	assert(z ~= nil, "Missing required zone in denah: " .. id)
	return z
end

local function makeCylinder(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): Part
	local p = MapUtils.makePart(parent, name, size, cframe, color, material, canCollide)
	p.Shape = Enum.PartType.Cylinder
	return p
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
	canCollide: boolean?
): Part
	return makeCylinder(
		parent,
		name,
		Vector3.new(heightM * STUDS, diameterM * STUDS, diameterM * STUDS),
		CFrame.new(cxM * STUDS, (baseYM + heightM / 2) * STUDS, czM * STUDS)
			* CFrame.Angles(0, 0, math.pi / 2),
		color,
		material,
		canCollide
	)
end

local function makeBall(
	parent: Instance,
	name: string,
	diameterStuds: number,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): Part
	local p = MapUtils.makePart(
		parent,
		name,
		Vector3.new(diameterStuds, diameterStuds, diameterStuds),
		cframe,
		color,
		material,
		canCollide
	)
	p.Shape = Enum.PartType.Ball
	return p
end

-- Helper: convert local meter offset to world CFrame relative to a ground-anchored pivot
local function localCF(baseCF: CFrame, xM: number, yM: number, zM: number): CFrame
	return baseCF * CFrame.new(xM * STUDS, yM * STUDS, zM * STUDS)
end

-- Build a stylized low-poly Indonesian matic scooter facing local -Z
local function buildScooter(
	parent: Instance,
	name: string,
	posX: number,
	posZ: number,
	baseY: number,
	yawRad: number,
	bodyColor: Color3
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local origin = CFrame.new(posX * STUDS, baseY * STUDS, posZ * STUDS)
		* CFrame.Angles(0, yawRad, 0)
	local tireColor = Color3.fromRGB(36, 38, 40)
	local rimColor = Color3.fromRGB(190, 194, 198)
	local trimDark = Color3.fromRGB(50, 52, 56)
	local seatColor = Color3.fromRGB(44, 42, 42)
	local chromeColor = Color3.fromRGB(204, 208, 212)

	local wheelR = 0.23
	local tireW = 0.11
	local frontZ = -0.58
	local rearZ = 0.56

	makeCylinder(
		model,
		"FrontWheel",
		Vector3.new(tireW * STUDS, wheelR * 2 * STUDS, wheelR * 2 * STUDS),
		localCF(origin, 0, wheelR, frontZ),
		tireColor,
		Enum.Material.Plastic,
		true
	)
	makeCylinder(
		model,
		"FrontRim",
		Vector3.new((tireW + 0.015) * STUDS, wheelR * 1.05 * STUDS, wheelR * 1.05 * STUDS),
		localCF(origin, 0, wheelR, frontZ),
		rimColor,
		Enum.Material.Metal,
		false
	)
	makeCylinder(
		model,
		"RearWheel",
		Vector3.new(tireW * STUDS, wheelR * 2 * STUDS, wheelR * 2 * STUDS),
		localCF(origin, 0, wheelR, rearZ),
		tireColor,
		Enum.Material.Plastic,
		true
	)
	makeCylinder(
		model,
		"RearRim",
		Vector3.new((tireW + 0.015) * STUDS, wheelR * 1.05 * STUDS, wheelR * 1.05 * STUDS),
		localCF(origin, 0, wheelR, rearZ),
		rimColor,
		Enum.Material.Metal,
		false
	)

	MapUtils.makePart(
		model,
		"Deck",
		Vector3.new(0.38 * STUDS, 0.10 * STUDS, 0.72 * STUDS),
		localCF(origin, 0, 0.28, -0.02),
		trimDark,
		Enum.Material.SmoothPlastic,
		true
	)
	MapUtils.makePart(
		model,
		"RearBody",
		Vector3.new(0.42 * STUDS, 0.34 * STUDS, 0.68 * STUDS),
		localCF(origin, 0, 0.48, 0.38),
		bodyColor,
		Enum.Material.SmoothPlastic,
		true
	)
	MapUtils.makePart(
		model,
		"RearFender",
		Vector3.new(0.20 * STUDS, 0.22 * STUDS, 0.18 * STUDS),
		localCF(origin, 0, 0.40, 0.76) * CFrame.Angles(math.rad(-25), 0, 0),
		trimDark,
		Enum.Material.SmoothPlastic,
		false
	)
	MapUtils.makePart(
		model,
		"Taillight",
		Vector3.new(0.24 * STUDS, 0.07 * STUDS, 0.04 * STUDS),
		localCF(origin, 0, 0.59, 0.73),
		Color3.fromRGB(208, 42, 42),
		Enum.Material.Neon,
		false
	)
	makeCylinder(
		model,
		"Exhaust",
		Vector3.new(0.46 * STUDS, 0.09 * STUDS, 0.09 * STUDS),
		localCF(origin, 0.24, 0.27, 0.48) * CFrame.Angles(0, math.pi / 2, math.rad(-12)),
		trimDark,
		Enum.Material.Metal,
		false
	)
	MapUtils.makePart(
		model,
		"Seat",
		Vector3.new(0.32 * STUDS, 0.10 * STUDS, 0.64 * STUDS),
		localCF(origin, 0, 0.70, 0.32),
		seatColor,
		Enum.Material.SmoothPlastic,
		true
	)
	MapUtils.makePart(
		model,
		"FrontShield",
		Vector3.new(0.40 * STUDS, 0.60 * STUDS, 0.22 * STUDS),
		localCF(origin, 0, 0.58, -0.40) * CFrame.Angles(math.rad(14), 0, 0),
		bodyColor,
		Enum.Material.SmoothPlastic,
		true
	)
	MapUtils.makePart(
		model,
		"FrontFender",
		Vector3.new(0.18 * STUDS, 0.08 * STUDS, 0.30 * STUDS),
		localCF(origin, 0, 0.46, -0.58) * CFrame.Angles(math.rad(10), 0, 0),
		bodyColor,
		Enum.Material.SmoothPlastic,
		false
	)
	MapUtils.makePart(
		model,
		"Headlight",
		Vector3.new(0.22 * STUDS, 0.10 * STUDS, 0.04 * STUDS),
		localCF(origin, 0, 0.76, -0.54) * CFrame.Angles(math.rad(-10), 0, 0),
		Color3.fromRGB(246, 244, 218),
		Enum.Material.Neon,
		false
	)
	MapUtils.makePart(
		model,
		"ForkLeft",
		Vector3.new(0.045 * STUDS, 0.42 * STUDS, 0.045 * STUDS),
		localCF(origin, -0.09, 0.42, -0.52) * CFrame.Angles(math.rad(16), 0, 0),
		chromeColor,
		Enum.Material.Metal,
		false
	)
	MapUtils.makePart(
		model,
		"ForkRight",
		Vector3.new(0.045 * STUDS, 0.42 * STUDS, 0.045 * STUDS),
		localCF(origin, 0.09, 0.42, -0.52) * CFrame.Angles(math.rad(16), 0, 0),
		chromeColor,
		Enum.Material.Metal,
		false
	)
	MapUtils.makePart(
		model,
		"SteeringHead",
		Vector3.new(0.24 * STUDS, 0.14 * STUDS, 0.14 * STUDS),
		localCF(origin, 0, 0.94, -0.34),
		bodyColor,
		Enum.Material.SmoothPlastic,
		false
	)
	MapUtils.makePart(
		model,
		"Handlebar",
		Vector3.new(0.64 * STUDS, 0.04 * STUDS, 0.04 * STUDS),
		localCF(origin, 0, 0.94, -0.31),
		chromeColor,
		Enum.Material.Metal,
		false
	)
	MapUtils.makePart(
		model,
		"GripLeft",
		Vector3.new(0.12 * STUDS, 0.055 * STUDS, 0.055 * STUDS),
		localCF(origin, -0.28, 0.94, -0.31),
		trimDark,
		Enum.Material.Plastic,
		false
	)
	MapUtils.makePart(
		model,
		"GripRight",
		Vector3.new(0.12 * STUDS, 0.055 * STUDS, 0.055 * STUDS),
		localCF(origin, 0.28, 0.94, -0.31),
		trimDark,
		Enum.Material.Plastic,
		false
	)

	for _, side in ipairs({ -1, 1 }) do
		MapUtils.makePart(
			model,
			if side < 0 then "MirrorStalkL" else "MirrorStalkR",
			Vector3.new(0.02 * STUDS, 0.19 * STUDS, 0.02 * STUDS),
			localCF(origin, side * 0.24, 1.05, -0.31) * CFrame.Angles(0, 0, side * math.rad(-20)),
			chromeColor,
			Enum.Material.Metal,
			false
		)
		MapUtils.makePart(
			model,
			if side < 0 then "MirrorL" else "MirrorR",
			Vector3.new(0.12 * STUDS, 0.075 * STUDS, 0.03 * STUDS),
			localCF(origin, side * 0.30, 1.14, -0.31),
			trimDark,
			Enum.Material.SmoothPlastic,
			false
		)
	end

	MapUtils.makePart(
		model,
		"Kickstand",
		Vector3.new(0.025 * STUDS, 0.28 * STUDS, 0.025 * STUDS),
		localCF(origin, -0.21, 0.12, 0.08) * CFrame.Angles(math.rad(10), 0, math.rad(-24)),
		trimDark,
		Enum.Material.Metal,
		false
	)

	return model
end

-- Build a lightweight stylized student bicycle facing local -Z
local function buildBicycle(
	parent: Instance,
	name: string,
	posX: number,
	posZ: number,
	baseY: number,
	yawRad: number,
	frameColor: Color3
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local origin = CFrame.new(posX * STUDS, baseY * STUDS, posZ * STUDS)
		* CFrame.Angles(0, yawRad, 0)
	local tireColor = Color3.fromRGB(36, 38, 40)
	local metalColor = Color3.fromRGB(188, 192, 196)
	local seatColor = Color3.fromRGB(48, 44, 42)

	local wheelR = 0.30
	local tireW = 0.045
	local frontZ = -0.49
	local rearZ = 0.49

	makeCylinder(
		model,
		"FrontWheel",
		Vector3.new(tireW * STUDS, wheelR * 2 * STUDS, wheelR * 2 * STUDS),
		localCF(origin, 0, wheelR, frontZ),
		tireColor,
		Enum.Material.Plastic,
		true
	)
	makeCylinder(
		model,
		"FrontRim",
		Vector3.new((tireW + 0.008) * STUDS, wheelR * 1.72 * STUDS, wheelR * 1.72 * STUDS),
		localCF(origin, 0, wheelR, frontZ),
		metalColor,
		Enum.Material.Metal,
		false
	)
	makeCylinder(
		model,
		"RearWheel",
		Vector3.new(tireW * STUDS, wheelR * 2 * STUDS, wheelR * 2 * STUDS),
		localCF(origin, 0, wheelR, rearZ),
		tireColor,
		Enum.Material.Plastic,
		true
	)
	makeCylinder(
		model,
		"RearRim",
		Vector3.new((tireW + 0.008) * STUDS, wheelR * 1.72 * STUDS, wheelR * 1.72 * STUDS),
		localCF(origin, 0, wheelR, rearZ),
		metalColor,
		Enum.Material.Metal,
		false
	)

	local tube = 0.036 * STUDS
	MapUtils.makePart(
		model,
		"SeatTube",
		Vector3.new(tube, 0.48 * STUDS, tube),
		localCF(origin, 0, 0.52, 0.11) * CFrame.Angles(math.rad(14), 0, 0),
		frameColor,
		Enum.Material.Metal,
		false
	)
	MapUtils.makePart(
		model,
		"DownTube",
		Vector3.new(tube, 0.58 * STUDS, tube),
		localCF(origin, 0, 0.50, -0.15) * CFrame.Angles(math.rad(-46), 0, 0),
		frameColor,
		Enum.Material.Metal,
		false
	)
	MapUtils.makePart(
		model,
		"TopTube",
		Vector3.new(tube, tube, 0.50 * STUDS),
		localCF(origin, 0, 0.69, -0.11),
		frameColor,
		Enum.Material.Metal,
		false
	)
	MapUtils.makePart(
		model,
		"RearStay",
		Vector3.new(0.065 * STUDS, 0.03 * STUDS, 0.44 * STUDS),
		localCF(origin, 0, 0.30, 0.28),
		frameColor,
		Enum.Material.Metal,
		false
	)
	MapUtils.makePart(
		model,
		"FrontFork",
		Vector3.new(0.06 * STUDS, 0.58 * STUDS, 0.035 * STUDS),
		localCF(origin, 0, 0.56, -0.41) * CFrame.Angles(math.rad(16), 0, 0),
		frameColor,
		Enum.Material.Metal,
		false
	)
	MapUtils.makePart(
		model,
		"Stem",
		Vector3.new(0.032 * STUDS, 0.18 * STUDS, 0.032 * STUDS),
		localCF(origin, 0, 0.87, -0.34),
		metalColor,
		Enum.Material.Metal,
		false
	)
	MapUtils.makePart(
		model,
		"Handlebars",
		Vector3.new(0.50 * STUDS, 0.03 * STUDS, 0.03 * STUDS),
		localCF(origin, 0, 0.94, -0.33),
		metalColor,
		Enum.Material.Metal,
		false
	)
	MapUtils.makePart(
		model,
		"GripLeft",
		Vector3.new(0.09 * STUDS, 0.042 * STUDS, 0.042 * STUDS),
		localCF(origin, -0.22, 0.94, -0.33),
		seatColor,
		Enum.Material.Plastic,
		false
	)
	MapUtils.makePart(
		model,
		"GripRight",
		Vector3.new(0.09 * STUDS, 0.042 * STUDS, 0.042 * STUDS),
		localCF(origin, 0.22, 0.94, -0.33),
		seatColor,
		Enum.Material.Plastic,
		false
	)
	MapUtils.makePart(
		model,
		"Saddle",
		Vector3.new(0.14 * STUDS, 0.06 * STUDS, 0.24 * STUDS),
		localCF(origin, 0, 0.78, 0.18),
		seatColor,
		Enum.Material.SmoothPlastic,
		false
	)

	return model
end

-- Build white flagpole (~8.5 m) with black base & Indonesian Merah Putih flag (000848.png)
local function buildFlagpole(parent: Instance, fpX: number, fpZ: number): Model
	local flagModel = Instance.new("Model")
	flagModel.Name = "TiangBendera"
	flagModel.Parent = parent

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
	makeBall(
		flagModel,
		"PoleFinial",
		0.13 * STUDS,
		CFrame.new(fpX * STUDS, 8.56 * STUDS, fpZ * STUDS),
		SchoolPalette.SportEquipment.BasketRimOrange,
		SchoolPalette.Materials.Iron,
		false
	)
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

	return flagModel
end

-- Build a terracotta potted plant with layered green foliage cluster
local function buildPottedPlant(
	parent: Instance,
	name: string,
	posX: number,
	posZ: number,
	baseY: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local potColor = Color3.fromRGB(168, 92, 62)
	local rimColor = Color3.fromRGB(184, 106, 72)
	local soilColor = Color3.fromRGB(82, 62, 46)
	local leafDeep = Color3.fromRGB(58, 122, 54)
	local leafBright = Color3.fromRGB(84, 154, 68)

	local potH = 0.42
	MapUtils.makePart(
		model,
		"PotBody",
		Vector3.new(0.40 * STUDS, potH * STUDS, 0.40 * STUDS),
		CFrame.new(posX * STUDS, (baseY + potH / 2) * STUDS, posZ * STUDS),
		potColor,
		Enum.Material.Brick,
		true
	)
	MapUtils.makePart(
		model,
		"PotRim",
		Vector3.new(0.48 * STUDS, 0.08 * STUDS, 0.48 * STUDS),
		CFrame.new(posX * STUDS, (baseY + potH + 0.02) * STUDS, posZ * STUDS),
		rimColor,
		Enum.Material.Brick,
		true
	)
	MapUtils.makePart(
		model,
		"Soil",
		Vector3.new(0.38 * STUDS, 0.04 * STUDS, 0.38 * STUDS),
		CFrame.new(posX * STUDS, (baseY + potH + 0.045) * STUDS, posZ * STUDS),
		soilColor,
		Enum.Material.Ground,
		false
	)

	makeBall(
		model,
		"FoliageCenter",
		0.48 * STUDS,
		CFrame.new(posX * STUDS, (baseY + 0.72) * STUDS, posZ * STUDS),
		leafDeep,
		Enum.Material.Grass,
		false
	)
	makeBall(
		model,
		"FoliageTop",
		0.34 * STUDS,
		CFrame.new((posX + 0.06) * STUDS, (baseY + 0.94) * STUDS, (posZ - 0.05) * STUDS),
		leafBright,
		Enum.Material.Grass,
		false
	)
	makeBall(
		model,
		"FoliageSideA",
		0.30 * STUDS,
		CFrame.new((posX - 0.14) * STUDS, (baseY + 0.66) * STUDS, (posZ + 0.12) * STUDS),
		leafBright,
		Enum.Material.Grass,
		false
	)
	makeBall(
		model,
		"FoliageSideB",
		0.28 * STUDS,
		CFrame.new((posX + 0.15) * STUDS, (baseY + 0.64) * STUDS, (posZ - 0.11) * STUDS),
		leafDeep,
		Enum.Material.Grass,
		false
	)

	return model
end

-- Build a simple wooden waiting bench facing local -Z
local function buildBench(
	parent: Instance,
	name: string,
	posX: number,
	posZ: number,
	baseY: number,
	yawRad: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local origin = CFrame.new(posX * STUDS, baseY * STUDS, posZ * STUDS)
		* CFrame.Angles(0, yawRad, 0)
	local woodColor = SchoolPalette.Exterior.WoodDoor
	local ironColor = SchoolPalette.Gate.WroughtIronBlack
	local len = 1.50
	local seatY = 0.44

	for _, side in ipairs({ -0.60, 0.60 }) do
		MapUtils.makePart(
			model,
			if side < 0 then "LegLeft" else "LegRight",
			Vector3.new(0.06 * STUDS, seatY * STUDS, 0.42 * STUDS),
			localCF(origin, side, seatY / 2, 0),
			ironColor,
			SchoolPalette.Materials.Iron,
			true
		)
		MapUtils.makePart(
			model,
			if side < 0 then "BackSupportLeft" else "BackSupportRight",
			Vector3.new(0.05 * STUDS, 0.42 * STUDS, 0.05 * STUDS),
			localCF(origin, side, seatY + 0.20, 0.19) * CFrame.Angles(math.rad(10), 0, 0),
			ironColor,
			SchoolPalette.Materials.Iron,
			false
		)
	end

	MapUtils.makePart(
		model,
		"SeatPlankFront",
		Vector3.new(len * STUDS, 0.05 * STUDS, 0.20 * STUDS),
		localCF(origin, 0, seatY + 0.025, -0.11),
		woodColor,
		SchoolPalette.Materials.WoodPlanks,
		true
	)
	MapUtils.makePart(
		model,
		"SeatPlankBack",
		Vector3.new(len * STUDS, 0.05 * STUDS, 0.20 * STUDS),
		localCF(origin, 0, seatY + 0.025, 0.11),
		woodColor,
		SchoolPalette.Materials.WoodPlanks,
		true
	)
	MapUtils.makePart(
		model,
		"Backrest",
		Vector3.new(len * STUDS, 0.20 * STUDS, 0.045 * STUDS),
		localCF(origin, 0, seatY + 0.30, 0.20) * CFrame.Angles(math.rad(10), 0, 0),
		woodColor,
		SchoolPalette.Materials.WoodPlanks,
		true
	)

	return model
end

-- Build a dual trash bin station (Organic green + Inorganic yellow) facing local -Z
local function buildTrashBinPair(
	parent: Instance,
	name: string,
	posX: number,
	posZ: number,
	baseY: number,
	yawRad: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local origin = CFrame.new(posX * STUDS, baseY * STUDS, posZ * STUDS)
		* CFrame.Angles(0, yawRad, 0)
	local standColor = SchoolPalette.Gate.WroughtIronBlack
	local greenBin = Color3.fromRGB(58, 152, 74)
	local yellowBin = Color3.fromRGB(224, 184, 42)

	MapUtils.makePart(
		model,
		"FrameBase",
		Vector3.new(0.76 * STUDS, 0.06 * STUDS, 0.36 * STUDS),
		localCF(origin, 0, 0.03, 0),
		standColor,
		SchoolPalette.Materials.Iron,
		true
	)
	MapUtils.makePart(
		model,
		"StandPost",
		Vector3.new(0.045 * STUDS, 0.72 * STUDS, 0.045 * STUDS),
		localCF(origin, 0, 0.36, 0.12),
		standColor,
		SchoolPalette.Materials.Iron,
		false
	)

	local bins = {
		{ name = "OrganicBin", x = -0.19, color = greenBin, label = "ORGANIK" },
		{ name = "InorganicBin", x = 0.19, color = yellowBin, label = "ANORGANIK" },
	}
	for _, b in ipairs(bins) do
		MapUtils.makePart(
			model,
			b.name,
			Vector3.new(0.30 * STUDS, 0.48 * STUDS, 0.28 * STUDS),
			localCF(origin, b.x, 0.32, 0),
			b.color,
			Enum.Material.SmoothPlastic,
			true
		)
		MapUtils.makePart(
			model,
			b.name .. "Lid",
			Vector3.new(0.32 * STUDS, 0.08 * STUDS, 0.30 * STUDS),
			localCF(origin, b.x, 0.59, 0),
			b.color,
			Enum.Material.SmoothPlastic,
			false
		)
		MapUtils.makeSign(
			model,
			b.name .. "Label",
			Vector3.new(0.24 * STUDS, 0.10 * STUDS, 0.02 * STUDS),
			localCF(origin, b.x, 0.38, -0.145),
			Color3.fromRGB(246, 248, 246),
			Color3.fromRGB(28, 34, 38),
			b.label,
			Enum.NormalId.Front
		)
	end

	return model
end

-- Build a Sekolah Ramah Anak hand-washing sink station facing local -Z
local function buildHandWashingStation(
	parent: Instance,
	name: string,
	posX: number,
	posZ: number,
	baseY: number,
	yawRad: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local origin = CFrame.new(posX * STUDS, baseY * STUDS, posZ * STUDS)
		* CFrame.Angles(0, yawRad, 0)
	local standColor = SchoolPalette.Mushola.TowerSteel
	local ceramicWhite = Color3.fromRGB(242, 246, 248)
	local faucetSilver = SchoolPalette.Mushola.MustakaSilver
	local accentBlue = Color3.fromRGB(48, 126, 198)

	local w = 1.32
	local d = 0.48
	local basinY = 0.72

	for _, lx in ipairs({ -0.56, 0.56 }) do
		for _, lz in ipairs({ -0.18, 0.18 }) do
			MapUtils.makePart(
				model,
				"Leg",
				Vector3.new(0.05 * STUDS, basinY * STUDS, 0.05 * STUDS),
				localCF(origin, lx, basinY / 2, lz),
				standColor,
				SchoolPalette.Materials.Iron,
				true
			)
		end
	end

	MapUtils.makePart(
		model,
		"BasinBase",
		Vector3.new(w * STUDS, 0.14 * STUDS, d * STUDS),
		localCF(origin, 0, basinY, 0),
		ceramicWhite,
		SchoolPalette.Materials.Ceramic,
		true
	)
	MapUtils.makePart(
		model,
		"BasinFrontRim",
		Vector3.new(w * STUDS, 0.10 * STUDS, 0.05 * STUDS),
		localCF(origin, 0, basinY + 0.10, -d / 2 + 0.025),
		ceramicWhite,
		SchoolPalette.Materials.Ceramic,
		true
	)
	MapUtils.makePart(
		model,
		"WaterTint",
		Vector3.new((w - 0.12) * STUDS, 0.02 * STUDS, (d - 0.14) * STUDS),
		localCF(origin, 0, basinY + 0.075, -0.02),
		Color3.fromRGB(168, 214, 232),
		Enum.Material.Glass,
		false,
		0.45
	)

	MapUtils.makePart(
		model,
		"Backsplash",
		Vector3.new(w * STUDS, 0.52 * STUDS, 0.06 * STUDS),
		localCF(origin, 0, basinY + 0.32, d / 2 - 0.03),
		accentBlue,
		Enum.Material.SmoothPlastic,
		true
	)
	MapUtils.makeSign(
		model,
		"SinkHeader",
		Vector3.new(1.10 * STUDS, 0.20 * STUDS, 0.025 * STUDS),
		localCF(origin, 0, basinY + 0.45, d / 2 - 0.07),
		ceramicWhite,
		SchoolPalette.Exterior.SignTextBlue,
		"CUCI TANGAN",
		Enum.NormalId.Front
	)

	for _, fx in ipairs({ -0.34, 0.34 }) do
		MapUtils.makePart(
			model,
			"FaucetPipe",
			Vector3.new(0.035 * STUDS, 0.16 * STUDS, 0.035 * STUDS),
			localCF(origin, fx, basinY + 0.18, d / 2 - 0.09),
			faucetSilver,
			SchoolPalette.Materials.Silver,
			false
		)
		MapUtils.makePart(
			model,
			"FaucetSpout",
			Vector3.new(0.03 * STUDS, 0.03 * STUDS, 0.16 * STUDS),
			localCF(origin, fx, basinY + 0.25, d / 2 - 0.15),
			faucetSilver,
			SchoolPalette.Materials.Silver,
			false
		)
	end

	makeCylinder(
		model,
		"SoapBottle",
		Vector3.new(0.14 * STUDS, 0.08 * STUDS, 0.08 * STUDS),
		localCF(origin, 0, basinY + 0.16, d / 2 - 0.12) * CFrame.Angles(0, 0, math.pi / 2),
		Color3.fromRGB(64, 178, 128),
		Enum.Material.SmoothPlastic,
		false
	)

	return model
end

-- Build the green octagonal courtyard gazebo right in front of Perpustakaan (000816.png)
local function buildOctagonalGazebo(
	parent: Instance,
	name: string,
	posX: number,
	posZ: number,
	baseY: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local green = SchoolPalette.Exterior.GazeboGreen
	local greenTrim = Color3.fromRGB(42, 108, 56)
	local padColor = SchoolPalette.Courtyard.PodiumConcrete
	local radius = 0.96
	local postH = 2.08
	local postT = 0.055

	-- Flush octagonal paving stone pad (2 crossed rectangles rotated 45 deg)
	for i, rotDeg in ipairs({ 0, 45 }) do
		MapUtils.makePart(
			model,
			"FloorPad_" .. tostring(i),
			Vector3.new((radius * 1.92) * STUDS, 0.03 * STUDS, (radius * 1.92) * STUDS),
			CFrame.new(posX * STUDS, (baseY + 0.015) * STUDS, posZ * STUDS)
				* CFrame.Angles(0, math.rad(rotDeg), 0),
			padColor,
			SchoolPalette.Materials.Plinth,
			false
		)
	end

	-- 8 octagonal perimeter steel posts + top ring beams + valance
	local eaveY = baseY + 0.03 + postH
	local postRadius = radius * 0.88
	local sideLen = 2 * postRadius * math.sin(math.pi / 8)
	local valanceLen = 2 * (radius * 1.06) * math.sin(math.pi / 8) + 0.03

	for i = 1, 8 do
		local ang = (i - 0.5) * (math.pi / 4)
		local px = posX + math.cos(ang) * postRadius
		local pz = posZ + math.sin(ang) * postRadius

		-- Place structural posts on alternate vertices (4 main steel posts, matching 000816.png)
		if i % 2 == 1 then
			MapUtils.makeBoxM(
				model,
				"Foot_" .. tostring(i),
				px - 0.06,
				pz - 0.06,
				px + 0.06,
				pz + 0.06,
				baseY + 0.03,
				0.04,
				greenTrim,
				SchoolPalette.Materials.Iron,
				false
			)
			MapUtils.makePart(
				model,
				"Post_" .. tostring(i),
				Vector3.new(postT * STUDS, postH * STUDS, postT * STUDS),
				CFrame.new(px * STUDS, (baseY + 0.03 + postH / 2) * STUDS, pz * STUDS),
				green,
				SchoolPalette.Materials.Iron,
				true
			)
		end

		-- Octagonal top perimeter tie beam & valance panel along each of the 8 edges
		local edgeAng = i * (math.pi / 4)
		local midR = postRadius * math.cos(math.pi / 8)
		local ex = posX + math.cos(edgeAng) * midR
		local ez = posZ + math.sin(edgeAng) * midR
		MapUtils.makePart(
			model,
			"TopRail_" .. tostring(i),
			Vector3.new(0.045 * STUDS, 0.055 * STUDS, (sideLen + 0.04) * STUDS),
			CFrame.new(ex * STUDS, (eaveY - 0.03) * STUDS, ez * STUDS)
				* CFrame.Angles(0, -edgeAng, 0),
			green,
			SchoolPalette.Materials.Iron,
			false
		)

		local valR = (radius * 1.06) * math.cos(math.pi / 8)
		local vx = posX + math.cos(edgeAng) * valR
		local vz = posZ + math.sin(edgeAng) * valR
		MapUtils.makePart(
			model,
			"Valance_" .. tostring(i),
			Vector3.new(0.03 * STUDS, 0.11 * STUDS, valanceLen * STUDS),
			CFrame.new(vx * STUDS, (eaveY - 0.02) * STUDS, vz * STUDS)
				* CFrame.Angles(0, -edgeAng, 0),
			greenTrim,
			Enum.Material.SmoothPlastic,
			false
		)
	end

	-- Octagonal green tiered umbrella canopy + apex finial
	local roofH = 0.56
	local tiers = 8
	for i = 1, tiers do
		local t = (i - 1) / tiers
		local tierW = (radius * 2.12) * (1 - t * 0.88)
		local tierH = roofH / tiers
		local tierY = eaveY + (i - 0.5) * tierH
		local col = if i % 2 == 0 then green else greenTrim
		for rIdx, rotDeg in ipairs({ 0, 45 }) do
			MapUtils.makePart(
				model,
				string.format("CanopyTier_%d_%d", i, rIdx),
				Vector3.new(tierW * STUDS, (tierH + 0.02) * STUDS, tierW * STUDS),
				CFrame.new(posX * STUDS, tierY * STUDS, posZ * STUDS)
					* CFrame.Angles(0, math.rad(rotDeg), 0),
				col,
				Enum.Material.SmoothPlastic,
				false
			)
		end
	end

	makeBall(
		model,
		"CanopyFinial",
		0.14 * STUDS,
		CFrame.new(posX * STUDS, (eaveY + roofH + 0.04) * STUDS, posZ * STUDS),
		greenTrim,
		SchoolPalette.Materials.Iron,
		false
	)

	-- Compact wooden bench tucked neatly inside gazebo
	local benchOrigin = CFrame.new(posX * STUDS, (baseY + 0.03) * STUDS, (posZ + 0.24) * STUDS)
	local benchLen = 1.12
	local seatY = 0.42
	for _, side in ipairs({ -0.44, 0.44 }) do
		MapUtils.makePart(
			model,
			if side < 0 then "BenchLegL" else "BenchLegR",
			Vector3.new(0.05 * STUDS, seatY * STUDS, 0.34 * STUDS),
			localCF(benchOrigin, side, seatY / 2, 0),
			greenTrim,
			SchoolPalette.Materials.Iron,
			true
		)
	end
	MapUtils.makePart(
		model,
		"BenchSeat",
		Vector3.new(benchLen * STUDS, 0.05 * STUDS, 0.36 * STUDS),
		localCF(benchOrigin, 0, seatY + 0.025, 0),
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.WoodPlanks,
		true
	)

	return model
end

-- Build south concrete irrigation ditch & culvert road bridge parapets derived dynamically from denah
local function buildSouthIrrigationDitch(
	parent: Instance,
	parkiran: MapUtils.ZoneDef,
	jalan: MapUtils.ZoneDef
): Model
	local model = Instance.new("Model")
	model.Name = "SelokanSelatan"
	model.Parent = parent

	local wallCol = SchoolPalette.Exterior.WeatheredWallGrey
	local parapetCol = SchoolPalette.Courtyard.PodiumConcrete
	local bedCol = SchoolPalette.Exterior.StairConcreteRiser
	local capCol = SchoolPalette.Exterior.StairConcreteTread
	local waterCol = SchoolPalette.Surroundings.DitchWater

	local roadY = jalan.floor_elevation_m or Config.ROAD_ELEVATION_M
	local roadXMin = jalan.meters.x_min
	local roadXMax = jalan.meters.x_max
	local ditchZ1 = parkiran.meters.z_max + 0.28
	local ditchZ2 = ditchZ1 + 0.96

	local segments = {
		{ tag = "West", x1 = parkiran.meters.x_min, x2 = roadXMin - 0.10, wallH = 0.30 },
		{ tag = "East", x1 = roadXMax + 0.10, x2 = roadXMax + 7.50, wallH = 0.28 },
	}
	for _, seg in ipairs(segments) do
		MapUtils.makeBoxM(
			model,
			"WallNorth_" .. seg.tag,
			seg.x1,
			ditchZ1,
			seg.x2,
			ditchZ1 + 0.22,
			-0.06,
			seg.wallH,
			wallCol,
			SchoolPalette.Materials.Plinth,
			true
		)
		MapUtils.makeBoxM(
			model,
			"WallSouth_" .. seg.tag,
			seg.x1,
			ditchZ2 - 0.22,
			seg.x2,
			ditchZ2,
			-0.06,
			seg.wallH,
			wallCol,
			SchoolPalette.Materials.Plinth,
			true
		)
		MapUtils.makeBoxM(
			model,
			"ChannelBed_" .. seg.tag,
			seg.x1,
			ditchZ1 + 0.22,
			seg.x2,
			ditchZ2 - 0.22,
			-0.05,
			0.04,
			bedCol,
			SchoolPalette.Materials.Plinth,
			true
		)
		MapUtils.makeBoxM(
			model,
			"DitchWater_" .. seg.tag,
			seg.x1 + 0.04,
			ditchZ1 + 0.26,
			seg.x2 - 0.04,
			ditchZ2 - 0.26,
			-0.01,
			0.04,
			waterCol,
			Enum.Material.Glass,
			false,
			0.25
		)
	end

	-- Road culvert bridge parapets rising neatly above roadY
	MapUtils.makeBoxM(
		model,
		"BridgeParapetWest",
		roadXMin - 0.22,
		ditchZ1 - 0.10,
		roadXMin + 0.02,
		ditchZ2 + 0.14,
		-0.05,
		roadY + 0.44,
		parapetCol,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"BridgeParapetWestCap",
		roadXMin - 0.24,
		ditchZ1 - 0.12,
		roadXMin + 0.04,
		ditchZ2 + 0.16,
		roadY + 0.39,
		0.05,
		capCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	MapUtils.makeBoxM(
		model,
		"BridgeParapetEast",
		roadXMax - 0.02,
		ditchZ1 - 0.10,
		roadXMax + 0.22,
		ditchZ2 + 0.14,
		-0.05,
		roadY + 0.38,
		parapetCol,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"BridgeParapetEastCap",
		roadXMax - 0.04,
		ditchZ1 - 0.12,
		roadXMax + 0.24,
		ditchZ2 + 0.16,
		roadY + 0.33,
		0.05,
		capCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Dark culvert mouths under road bridge
	MapUtils.makeBoxM(
		model,
		"CulvertMouthWest",
		roadXMin - 0.04,
		ditchZ1 + 0.24,
		roadXMin + 0.08,
		ditchZ2 - 0.24,
		-0.02,
		0.24,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		false
	)
	MapUtils.makeBoxM(
		model,
		"CulvertMouthEast",
		roadXMax - 0.08,
		ditchZ1 + 0.24,
		roadXMax + 0.04,
		ditchZ2 - 0.24,
		-0.02,
		0.24,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		false
	)

	return model
end

-- Build a standalone orange safety traffic cone with white reflective collar (000830.png)
local function buildTrafficCone(
	parent: Instance,
	name: string,
	posX: number,
	posZ: number,
	baseY: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local orange = SchoolPalette.SportEquipment.ConeOrange
	local white = SchoolPalette.Courtyard.FlagWhite
	local baseCol = SchoolPalette.Gate.WroughtIronBlack

	MapUtils.makeBoxM(
		model,
		"Base",
		posX - 0.18,
		posZ - 0.18,
		posX + 0.18,
		posZ + 0.18,
		baseY,
		0.05,
		baseCol,
		Enum.Material.Plastic,
		false
	)

	local tiers = {
		{ d = 0.26, h = 0.18, y = 0.05, col = orange },
		{ d = 0.21, h = 0.14, y = 0.23, col = orange },
		{ d = 0.17, h = 0.11, y = 0.37, col = white },
		{ d = 0.13, h = 0.18, y = 0.48, col = orange },
	}
	for i, tier in ipairs(tiers) do
		makeCylinder(
			model,
			"ConeTier_" .. tostring(i),
			Vector3.new(tier.h * STUDS, tier.d * STUDS, tier.d * STUDS),
			CFrame.new(posX * STUDS, (baseY + tier.y + tier.h / 2) * STUDS, posZ * STUDS)
				* CFrame.Angles(0, 0, math.pi / 2),
			tier.col,
			Enum.Material.SmoothPlastic,
			false
		)
	end

	return model
end

-- Build large architectural monument plaque "SIMULASI SDN CIMPON / MADE BY ADE7" (#3)
-- positioned cleanly at the NW front courtyard corner of Perpustakaan Tunas Ilmu facing NW
local function buildAde7LibraryMonument(parent: Instance, sayapSelatan: MapUtils.ZoneDef): Model
	local model = Instance.new("Model")
	model.Name = "CreatorMonument_Perpustakaan"
	model.Parent = parent

	-- Placed cleanly at the NW courtyard corner in front of Perpustakaan (clear of porch, stairs & gazebo)
	local monX = sayapSelatan.meters.x_min + 2.70
	local monZ = sayapSelatan.meters.z_min - 2.54
	local origin = CFrame.new(monX * STUDS, 0, monZ * STUDS) * CFrame.Angles(0, math.rad(32), 0)

	local stoneBaseCol = SchoolPalette.Exterior.DarkCharcoalPlinth
	local stoneTrimCol = SchoolPalette.Courtyard.PodiumConcrete
	local darkGreenCol = Color3.fromRGB(20, 48, 36)
	local metalFrameCol = SchoolPalette.Exterior.FenceBlackTrim
	local goldCol = Color3.fromRGB(232, 192, 76)
	local textWhite = Color3.fromRGB(246, 248, 244)

	local boardW = 2.80
	local boardH = 1.10
	local baseH = 0.24
	local plinthH = 0.36
	local boardBottomY = baseH + plinthH

	-- Stepped concrete base pad
	MapUtils.makePart(
		model,
		"MonumentBasePad",
		Vector3.new(3.26 * STUDS, baseH * STUDS, 0.56 * STUDS),
		localCF(origin, 0, baseH / 2, 0),
		stoneBaseCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Concrete pedestal plinth under sign board
	MapUtils.makePart(
		model,
		"MonumentPlinth",
		Vector3.new(3.04 * STUDS, plinthH * STUDS, 0.38 * STUDS),
		localCF(origin, 0, baseH + plinthH / 2, 0),
		stoneTrimCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Gold base reveal strip above pedestal
	MapUtils.makePart(
		model,
		"GoldBaseStrip",
		Vector3.new(3.00 * STUDS, 0.045 * STUDS, 0.40 * STUDS),
		localCF(origin, 0, boardBottomY + 0.01, 0),
		goldCol,
		SchoolPalette.Materials.Iron,
		false
	)

	-- Flanking dark-green steel & stone frame pillars with gold caps
	for _, side in ipairs({ -1, 1 }) do
		local px = side * (boardW / 2 + 0.11)
		local pTag = if side < 0 then "L" else "R"
		MapUtils.makePart(
			model,
			"FramePillar_" .. pTag,
			Vector3.new(0.18 * STUDS, (boardH + 0.16) * STUDS, 0.28 * STUDS),
			localCF(origin, px, boardBottomY + (boardH + 0.16) / 2, 0),
			metalFrameCol,
			SchoolPalette.Materials.Iron,
			true
		)
		MapUtils.makePart(
			model,
			"PillarGoldCap_" .. pTag,
			Vector3.new(0.22 * STUDS, 0.06 * STUDS, 0.32 * STUDS),
			localCF(origin, px, boardBottomY + boardH + 0.19, 0),
			goldCol,
			SchoolPalette.Materials.Iron,
			false
		)
	end

	-- Main dark-green framed backing core
	local boardCenterY = boardBottomY + boardH / 2 + 0.04
	MapUtils.makePart(
		model,
		"SignBacking",
		Vector3.new((boardW + 0.08) * STUDS, (boardH + 0.08) * STUDS, 0.18 * STUDS),
		localCF(origin, 0, boardCenterY, 0),
		metalFrameCol,
		SchoolPalette.Materials.Iron,
		true
	)

	-- Top protective cornice cap with gold trim line
	MapUtils.makePart(
		model,
		"TopCornice",
		Vector3.new((boardW + 0.30) * STUDS, 0.10 * STUDS, 0.30 * STUDS),
		localCF(origin, 0, boardBottomY + boardH + 0.13, 0),
		metalFrameCol,
		SchoolPalette.Materials.Iron,
		true
	)
	MapUtils.makePart(
		model,
		"GoldTopStrip",
		Vector3.new((boardW + 0.04) * STUDS, 0.04 * STUDS, 0.20 * STUDS),
		localCF(origin, 0, boardBottomY + boardH + 0.055, 0),
		goldCol,
		SchoolPalette.Materials.Iron,
		false
	)

	-- Front face (NW) large bold title panel
	local plaqueText = "SIMULASI SDN CIMPON\n" .. Config.CREATOR_CREDIT
	MapUtils.makeSign(
		model,
		"PlaqueFace_Front",
		Vector3.new(boardW * STUDS, boardH * STUDS, 0.05 * STUDS),
		localCF(origin, 0, boardCenterY, -0.095),
		darkGreenCol,
		goldCol,
		plaqueText,
		Enum.NormalId.Front,
		Enum.Font.GothamBold
	)

	-- Subtle white-on-dark-green back face for players leaving Perpustakaan
	MapUtils.makeSign(
		model,
		"PlaqueFace_Back",
		Vector3.new(boardW * STUDS, boardH * STUDS, 0.05 * STUDS),
		localCF(origin, 0, boardCenterY, 0.095),
		darkGreenCol,
		textWhite,
		plaqueText,
		Enum.NormalId.Back,
		Enum.Font.GothamBold
	)

	return model
end

-- Build outdoor PapanPengumuman (Welcome & Report Card Board) near the gate/courtyard side with ReportPrompt
local function buildBulletinBoard(parent: Instance, gerbang: MapUtils.ZoneDef): Model
	local model = Instance.new("Model")
	model.Name = "PapanPengumuman"
	model.Parent = parent

	-- Placed cleanly south of the sloped gate ramp & open South gate leaf, angled toward arriving players
	local boardX = gerbang.meters.x_min - 1.35
	local boardZ = gerbang.meters.z_max + 1.45
	local origin = CFrame.new(boardX * STUDS, 0, boardZ * STUDS)
		* CFrame.Angles(0, math.rad(-28), 0)

	local woodColor = SchoolPalette.Exterior.WoodFrame
	local roofColor = SchoolPalette.Exterior.RoofTerracotta
	local boardBg = Color3.fromRGB(244, 242, 232)
	local plinthColor = SchoolPalette.Exterior.DarkCharcoalPlinth

	for _, side in ipairs({ -0.68, 0.68 }) do
		MapUtils.makePart(
			model,
			if side < 0 then "FootL" else "FootR",
			Vector3.new(0.24 * STUDS, 0.10 * STUDS, 0.24 * STUDS),
			localCF(origin, side, 0.05, 0),
			plinthColor,
			SchoolPalette.Materials.Plinth,
			true
		)
		MapUtils.makePart(
			model,
			if side < 0 then "PostL" else "PostR",
			Vector3.new(0.11 * STUDS, 1.95 * STUDS, 0.11 * STUDS),
			localCF(origin, side, 1.02, 0),
			woodColor,
			SchoolPalette.Materials.Wood,
			true
		)
	end

	MapUtils.makePart(
		model,
		"BoardFrame",
		Vector3.new(1.56 * STUDS, 1.16 * STUDS, 0.10 * STUDS),
		localCF(origin, 0, 1.40, 0),
		woodColor,
		SchoolPalette.Materials.Wood,
		true
	)

	local boardPanel = MapUtils.makeSign(
		model,
		"BoardPanel",
		Vector3.new(1.42 * STUDS, 0.84 * STUDS, 0.04 * STUDS),
		localCF(origin, 0, 1.47, -0.05),
		boardBg,
		SchoolPalette.Exterior.SignTextBlue,
		"PAPAN PENGUMUMAN & RAPOR\nSD NEGERI CIMPON\n\nSelamat Datang di Simulasi Ujian SD",
		Enum.NormalId.Front
	)

	-- Colored header strip
	MapUtils.makePart(
		model,
		"HeaderStrip",
		Vector3.new(1.42 * STUDS, 0.07 * STUDS, 0.05 * STUDS),
		localCF(origin, 0, 1.89, -0.055),
		SchoolPalette.Gate.TurquoiseFinial,
		Enum.Material.SmoothPlastic,
		false
	)

	-- Neat footer bar showing school identity (distinct from the 3 big MADE BY ADE7 plaques)
	MapUtils.makeSign(
		model,
		"FooterCredit",
		Vector3.new(1.42 * STUDS, 0.16 * STUDS, 0.045 * STUDS),
		localCF(origin, 0, 0.96, -0.052),
		Color3.fromRGB(28, 44, 36),
		Color3.fromRGB(224, 246, 228),
		"SDN CIMPON • NPSN " .. Config.SCHOOL_NPSN,
		Enum.NormalId.Front,
		Enum.Font.GothamBold
	)

	-- Protective terracotta awning roof
	MapUtils.makePart(
		model,
		"AwningFront",
		Vector3.new(1.78 * STUDS, 0.08 * STUDS, 0.44 * STUDS),
		localCF(origin, 0, 2.08, -0.14) * CFrame.Angles(math.rad(-18), 0, 0),
		roofColor,
		SchoolPalette.Materials.Roof,
		false
	)
	MapUtils.makePart(
		model,
		"AwningBack",
		Vector3.new(1.78 * STUDS, 0.08 * STUDS, 0.44 * STUDS),
		localCF(origin, 0, 2.08, 0.14) * CFrame.Angles(math.rad(18), 0, 0),
		roofColor,
		SchoolPalette.Materials.Roof,
		false
	)

	-- ProximityPrompt for opening digital Report Card & Stickers
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ReportPrompt"
	prompt.ActionText = "Lihat Rapor & Stiker"
	prompt.ObjectText = "Papan Pengumuman"
	prompt.MaxActivationDistance = Config.EXAM_PROMPT_MAX_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = boardPanel

	return model
end

-- Build the hanging brass/iron school bell beside ruang_guru south pillar (never blocking SD CIMPON BERCERMIN)
local function buildSchoolBell(parent: Instance, ruangGuru: MapUtils.ZoneDef): Model
	local model = Instance.new("Model")
	model.Name = "SchoolBellStand"
	model.Parent = parent

	local postX = ruangGuru.meters.x_max + 0.24
	local postZ = ruangGuru.meters.z_max - 0.25
	local bellX = postX + 0.32
	local brassColor = Color3.fromRGB(206, 168, 72)
	local ironColor = SchoolPalette.Gate.WroughtIronBlack

	MapUtils.makePart(
		model,
		"BellPostBase",
		Vector3.new(0.24 * STUDS, 0.12 * STUDS, 0.24 * STUDS),
		CFrame.new(postX * STUDS, 0.06 * STUDS, postZ * STUDS),
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makePart(
		model,
		"BellPost",
		Vector3.new(0.10 * STUDS, 2.65 * STUDS, 0.10 * STUDS),
		CFrame.new(postX * STUDS, 1.38 * STUDS, postZ * STUDS),
		ironColor,
		SchoolPalette.Materials.Iron,
		true
	)
	MapUtils.makePart(
		model,
		"BellBracket",
		Vector3.new(0.42 * STUDS, 0.07 * STUDS, 0.07 * STUDS),
		CFrame.new(((postX + bellX) / 2 + 0.02) * STUDS, 2.58 * STUDS, postZ * STUDS),
		ironColor,
		SchoolPalette.Materials.Iron,
		false
	)
	MapUtils.makePart(
		model,
		"BellBrace",
		Vector3.new(0.045 * STUDS, 0.36 * STUDS, 0.045 * STUDS),
		CFrame.new((postX + 0.13) * STUDS, 2.45 * STUDS, postZ * STUDS)
			* CFrame.Angles(0, 0, math.rad(-45)),
		ironColor,
		SchoolPalette.Materials.Iron,
		false
	)
	MapUtils.makePart(
		model,
		"BellChain",
		Vector3.new(0.03 * STUDS, 0.28 * STUDS, 0.03 * STUDS),
		CFrame.new(bellX * STUDS, 2.42 * STUDS, postZ * STUDS),
		ironColor,
		SchoolPalette.Materials.Iron,
		false
	)

	-- Primary brass bell part (must be named "SchoolBell")
	makeCylinder(
		model,
		"SchoolBell",
		Vector3.new(0.26 * STUDS, 0.26 * STUDS, 0.26 * STUDS),
		CFrame.new(bellX * STUDS, 2.16 * STUDS, postZ * STUDS) * CFrame.Angles(0, 0, math.pi / 2),
		brassColor,
		SchoolPalette.Materials.Silver,
		false
	)
	makeCylinder(
		model,
		"SchoolBellRim",
		Vector3.new(0.07 * STUDS, 0.34 * STUDS, 0.34 * STUDS),
		CFrame.new(bellX * STUDS, 2.02 * STUDS, postZ * STUDS) * CFrame.Angles(0, 0, math.pi / 2),
		brassColor,
		SchoolPalette.Materials.Silver,
		false
	)
	makeBall(
		model,
		"SchoolBellClapper",
		0.09 * STUDS,
		CFrame.new(bellX * STUDS, 1.98 * STUDS, postZ * STUDS),
		ironColor,
		SchoolPalette.Materials.Iron,
		false
	)

	return model
end

-- Build the bicycle rack & 6 student bicycles dynamically inside parkiran_sepeda (Y = 0.0 m)
local function buildBikeParking(parent: Instance, parkiran: MapUtils.ZoneDef): Model
	local model = Instance.new("Model")
	model.Name = "ParkiranSepedaProps"
	model.Parent = parent

	local zm = parkiran.meters
	local baseY = (parkiran.floor_elevation_m or 0.0) + 0.06
	local rackColor = SchoolPalette.Mushola.TowerSteel

	-- Metal bike rack running East-West along the south edge inside parkiran_sepeda
	local rackZ = zm.z_max - 1.15
	local rackX1 = zm.x_min + 1.40
	local rackX2 = zm.x_max - 1.50
	local rackLen = rackX2 - rackX1
	local rackCenterX = (rackX1 + rackX2) / 2

	MapUtils.makePart(
		model,
		"RackSouthBottomRail",
		Vector3.new(rackLen * STUDS, 0.05 * STUDS, 0.05 * STUDS),
		CFrame.new(rackCenterX * STUDS, (baseY + 0.04) * STUDS, rackZ * STUDS),
		rackColor,
		SchoolPalette.Materials.Iron,
		true
	)
	MapUtils.makePart(
		model,
		"RackSouthTopRail",
		Vector3.new(rackLen * STUDS, 0.05 * STUDS, 0.05 * STUDS),
		CFrame.new(rackCenterX * STUDS, (baseY + 0.56) * STUDS, (rackZ + 0.14) * STUDS),
		rackColor,
		SchoolPalette.Materials.Iron,
		true
	)
	for _, px in ipairs({ rackX1, rackCenterX, rackX2 }) do
		MapUtils.makePart(
			model,
			"RackSouthPost",
			Vector3.new(0.06 * STUDS, 0.58 * STUDS, 0.06 * STUDS),
			CFrame.new(px * STUDS, (baseY + 0.29) * STUDS, (rackZ + 0.14) * STUDS),
			rackColor,
			SchoolPalette.Materials.Iron,
			true
		)
	end

	-- Secondary side rail along the west edge of parkiran_sepeda
	local westRailX = zm.x_min + 0.55
	local westRailZ1 = zm.z_min + 1.30
	local westRailZ2 = rackZ
	MapUtils.makePart(
		model,
		"RackWestRail",
		Vector3.new(0.05 * STUDS, 0.05 * STUDS, (westRailZ2 - westRailZ1) * STUDS),
		CFrame.new(
			westRailX * STUDS,
			(baseY + 0.56) * STUDS,
			((westRailZ1 + westRailZ2) / 2) * STUDS
		),
		rackColor,
		SchoolPalette.Materials.Iron,
		true
	)
	for _, pz in ipairs({ westRailZ1, westRailZ2 }) do
		MapUtils.makePart(
			model,
			"RackWestPost",
			Vector3.new(0.06 * STUDS, 0.58 * STUDS, 0.06 * STUDS),
			CFrame.new(westRailX * STUDS, (baseY + 0.29) * STUDS, pz * STUDS),
			rackColor,
			SchoolPalette.Materials.Iron,
			true
		)
	end

	-- 6 student bicycles evenly spaced along the rack facing North (0 rad)
	local bikeSpecs = {
		{ color = Color3.fromRGB(44, 112, 196), label = "Blue" },
		{ color = Color3.fromRGB(198, 52, 48), label = "Red" },
		{ color = Color3.fromRGB(58, 152, 82), label = "Green" },
		{ color = Color3.fromRGB(228, 186, 48), label = "Yellow" },
		{ color = Color3.fromRGB(238, 240, 242), label = "White" },
		{ color = Color3.fromRGB(226, 118, 42), label = "Orange" },
	}
	local bikeSpanStart = rackX1 + 0.85
	local bikeSpanEnd = rackX2 - 0.85
	local bikeZ = rackZ - 0.52

	for i, bike in ipairs(bikeSpecs) do
		local t = if #bikeSpecs > 1 then (i - 1) / (#bikeSpecs - 1) else 0.5
		local bx = bikeSpanStart + (bikeSpanEnd - bikeSpanStart) * t
		for _, off in ipairs({ -0.06, 0.06 }) do
			MapUtils.makePart(
				model,
				"RackSlot_" .. tostring(i),
				Vector3.new(0.03 * STUDS, 0.42 * STUDS, 0.03 * STUDS),
				CFrame.new((bx + off) * STUDS, (baseY + 0.22) * STUDS, rackZ * STUDS),
				rackColor,
				SchoolPalette.Materials.Iron,
				false
			)
		end
		buildBicycle(model, "StudentBike_" .. bike.label, bx, bikeZ, baseY, 0, bike.color)
	end

	return model
end

function PropBuilder.build(parent: Folder, denah: any)
	local selasar = requireZone(denah, "selasar_tengah")
	local ruangGuru = requireZone(denah, "ruang_guru")
	local kelas4 = requireZone(denah, "kelas_4")
	local kelas5 = requireZone(denah, "kelas_5")
	local kelas6 = requireZone(denah, "kelas_6")
	local mushola = requireZone(denah, "mushola")
	local sayapSelatan = requireZone(denah, "sayap_selatan")
	local parkiran = requireZone(denah, "parkiran_sepeda")
	local gerbang = requireZone(denah, "gerbang_utama")
	local jalan = requireZone(denah, "jalan_depan")

	-- 1. Teacher Motorcycles neatly parked inside selasar_tengah (Y = 0.0 m, >2.0 m center lane clear)
	local selasarFolder = MapUtils.ensureFolder(parent, "MotorGuru")
	local selasarY = (selasar.floor_elevation_m or 0.0) + 0.05
	local selCX = selasar.meters.center_x_m
	local selNorthZ = selasar.meters.z_min + 0.90
	local selSouthZ = selasar.meters.z_max - 0.90

	buildScooter(
		selasarFolder,
		"MotorGuru_Black",
		selCX + 1.60,
		selNorthZ,
		selasarY,
		math.pi / 2,
		Color3.fromRGB(38, 40, 44)
	)
	buildScooter(
		selasarFolder,
		"MotorGuru_Maroon",
		selCX - 0.90,
		selNorthZ,
		selasarY,
		math.pi / 2,
		Color3.fromRGB(118, 34, 42)
	)
	buildScooter(
		selasarFolder,
		"MotorGuru_Navy",
		selCX + 0.35,
		selSouthZ,
		selasarY,
		math.pi / 2,
		Color3.fromRGB(36, 58, 108)
	)

	-- 2. Student Bicycles neatly lined up inside parkiran_sepeda (Y = 0.0 m)
	buildBikeParking(parent, parkiran)

	-- 3. Terrace Edge Props along Sayap Barat (strictly clear of every stair, doorway & podium)
	local terraceFolder = MapUtils.ensureFolder(parent, "TerraceProps")
	local westEdgeX = selasar.meters.x_max + 0.45

	-- Bench 1 centered in the wide clear gap between Kelas 4 stairs & Kelas 5 stairs
	local benchNorthZ = (kelas4.meters.z_max + kelas5.meters.z_min) / 2
	buildBench(terraceFolder, "WaitingBench_North", westEdgeX, benchNorthZ, 0.0, -math.pi / 2)

	-- Bench 2 in the clear gap between Ruang Guru stairs (z_max ~ 4.84) & Kelas 6 stairs (z_min ~ 7.59)
	local benchSouthZ = kelas6.meters.z_min + 0.25
	buildBench(terraceFolder, "WaitingBench_South", westEdgeX, benchSouthZ, 0.0, -math.pi / 2)

	-- Terracotta flower pots neatly flanking benches & corners, clear of stairs & walkways
	local potPositions = {
		{ name = "Pot_BenchNorth_N", x = westEdgeX, z = benchNorthZ - 1.35 },
		{ name = "Pot_BenchNorth_S", x = westEdgeX, z = benchNorthZ + 1.05 },
		{ name = "Pot_Kelas5South", x = westEdgeX, z = kelas5.meters.z_max - 2.15 },
		{
			name = "Pot_MusholaSW",
			x = mushola.meters.x_min + 0.65,
			z = mushola.meters.z_max + 0.45,
		},
		{
			name = "Pot_PerpusNW",
			x = sayapSelatan.meters.x_min + 0.45,
			z = sayapSelatan.meters.z_min - 0.45,
		},
		{
			name = "Pot_PerpusNE",
			x = sayapSelatan.meters.x_max - 0.55,
			z = sayapSelatan.meters.z_min - 0.45,
		},
	}
	for _, pot in ipairs(potPositions) do
		buildPottedPlant(terraceFolder, pot.name, pot.x, pot.z, 0.0)
	end

	-- School Bell Stand beside Ruang Guru south pillar (never blocking SD CIMPON BERCERMIN)
	buildSchoolBell(terraceFolder, ruangGuru)

	-- 4. Courtyard Landmarks & Amenities
	local courtyardFolder = MapUtils.ensureFolder(parent, "CourtyardProps")

	-- White flagpole (TiangBendera) beside selasar_tengah / ruang_guru terrace edge, clear of stairs & podium
	buildFlagpole(courtyardFolder, selasar.meters.x_max + 1.55, selasar.meters.z_max + 0.15)

	-- Hand-washing sink stations (CuciTangan) aligned along terrace & Perpustakaan edges, clear of stairs
	buildHandWashingStation(
		courtyardFolder,
		"CuciTangan_Utara",
		westEdgeX,
		kelas4.meters.z_min + 0.45,
		0.0,
		-math.pi / 2
	)
	buildHandWashingStation(
		courtyardFolder,
		"CuciTangan_Selatan",
		sayapSelatan.meters.x_min + 1.65,
		sayapSelatan.meters.z_min - 0.45,
		0.0,
		0
	)

	-- Dual trash bin pairs near Selasar Tengah & Perpustakaan
	buildTrashBinPair(
		courtyardFolder,
		"TrashBins_Selasar",
		westEdgeX - 0.03,
		selasar.meters.z_min - 0.85,
		0.0,
		-math.pi / 2
	)
	buildTrashBinPair(
		courtyardFolder,
		"TrashBins_Perpustakaan",
		sayapSelatan.meters.x_max - 1.00,
		sayapSelatan.meters.z_min - 0.45,
		0.0,
		0
	)

	-- Large architectural "MADE BY ADE7" monument (#3) at NW front courtyard corner of Perpustakaan
	buildAde7LibraryMonument(courtyardFolder, sayapSelatan)

	-- Green octagonal courtyard gazebo right in front of Perpustakaan (000816.png)
	buildOctagonalGazebo(
		courtyardFolder,
		"GazeboPerpus",
		sayapSelatan.meters.x_max - 2.30,
		sayapSelatan.meters.z_min - 1.85,
		0.0
	)

	-- School bulletin board (PapanPengumuman) near gate/courtyard side with ReportPrompt
	buildBulletinBoard(courtyardFolder, gerbang)

	-- 5. Roadside & South Ditch Props (at true ROAD_ELEVATION_M = 0.40 m)
	local streetFolder = MapUtils.ensureFolder(parent, "StreetViewProps")
	buildSouthIrrigationDitch(streetFolder, parkiran, jalan)

	local roadY = jalan.floor_elevation_m or Config.ROAD_ELEVATION_M
	buildTrafficCone(
		streetFolder,
		"GateTrafficCone",
		jalan.meters.x_min + 0.55,
		gerbang.meters.z_max + 1.80,
		roadY
	)
end

return PropBuilder
