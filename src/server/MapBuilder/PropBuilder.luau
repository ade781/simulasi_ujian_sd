--!strict

local MapUtils = require(script.Parent.MapUtils)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local PropBuilder = {}

local STUDS = MapUtils.m(1)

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

	-- Wheels (Cylinder axis is local X, so wheels naturally roll along local Z)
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

	-- Floorboard deck & lower chassis
	MapUtils.makePart(
		model,
		"Deck",
		Vector3.new(0.38 * STUDS, 0.10 * STUDS, 0.72 * STUDS),
		localCF(origin, 0, 0.28, -0.02),
		trimDark,
		Enum.Material.SmoothPlastic,
		true
	)

	-- Rear body panel
	MapUtils.makePart(
		model,
		"RearBody",
		Vector3.new(0.42 * STUDS, 0.34 * STUDS, 0.68 * STUDS),
		localCF(origin, 0, 0.48, 0.38),
		bodyColor,
		Enum.Material.SmoothPlastic,
		true
	)
	-- Rear fender & taillight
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

	-- Exhaust muffler on right side
	makeCylinder(
		model,
		"Exhaust",
		Vector3.new(0.46 * STUDS, 0.09 * STUDS, 0.09 * STUDS),
		localCF(origin, 0.24, 0.27, 0.48) * CFrame.Angles(0, math.pi / 2, math.rad(-12)),
		trimDark,
		Enum.Material.Metal,
		false
	)

	-- Seat
	MapUtils.makePart(
		model,
		"Seat",
		Vector3.new(0.32 * STUDS, 0.10 * STUDS, 0.64 * STUDS),
		localCF(origin, 0, 0.70, 0.32),
		seatColor,
		Enum.Material.SmoothPlastic,
		true
	)

	-- Front apron / leg shield
	MapUtils.makePart(
		model,
		"FrontShield",
		Vector3.new(0.40 * STUDS, 0.60 * STUDS, 0.22 * STUDS),
		localCF(origin, 0, 0.58, -0.40) * CFrame.Angles(math.rad(14), 0, 0),
		bodyColor,
		Enum.Material.SmoothPlastic,
		true
	)
	-- Front mudguard
	MapUtils.makePart(
		model,
		"FrontFender",
		Vector3.new(0.18 * STUDS, 0.08 * STUDS, 0.30 * STUDS),
		localCF(origin, 0, 0.46, -0.58) * CFrame.Angles(math.rad(10), 0, 0),
		bodyColor,
		Enum.Material.SmoothPlastic,
		false
	)
	-- Headlight lens
	MapUtils.makePart(
		model,
		"Headlight",
		Vector3.new(0.22 * STUDS, 0.10 * STUDS, 0.04 * STUDS),
		localCF(origin, 0, 0.76, -0.54) * CFrame.Angles(math.rad(-10), 0, 0),
		Color3.fromRGB(246, 244, 218),
		Enum.Material.Neon,
		false
	)

	-- Fork legs & steering stem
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

	-- Handlebars & grips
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

	-- Mirror stalks & mirror heads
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

	-- Kickstand angled from chassis bottom to ground on left side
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

	-- Thin bicycle wheels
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

	-- Tubular frame bars
	local tube = 0.036 * STUDS
	-- Seat tube (from bottom bracket at (0, 0.30, 0.06) up to (0, 0.72, 0.16))
	MapUtils.makePart(
		model,
		"SeatTube",
		Vector3.new(tube, 0.48 * STUDS, tube),
		localCF(origin, 0, 0.52, 0.11) * CFrame.Angles(math.rad(14), 0, 0),
		frameColor,
		Enum.Material.Metal,
		false
	)
	-- Down tube
	MapUtils.makePart(
		model,
		"DownTube",
		Vector3.new(tube, 0.58 * STUDS, tube),
		localCF(origin, 0, 0.50, -0.15) * CFrame.Angles(math.rad(-46), 0, 0),
		frameColor,
		Enum.Material.Metal,
		false
	)
	-- Top tube
	MapUtils.makePart(
		model,
		"TopTube",
		Vector3.new(tube, tube, 0.50 * STUDS),
		localCF(origin, 0, 0.69, -0.11),
		frameColor,
		Enum.Material.Metal,
		false
	)
	-- Rear stay connecting hub to seat cluster
	MapUtils.makePart(
		model,
		"RearStay",
		Vector3.new(0.065 * STUDS, 0.03 * STUDS, 0.44 * STUDS),
		localCF(origin, 0, 0.30, 0.28),
		frameColor,
		Enum.Material.Metal,
		false
	)
	-- Front fork & stem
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
	-- Handlebars & grips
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

	-- Saddle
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

	-- Clustered low-poly foliage balls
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

	-- Two iron side legs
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

	-- Wooden seat planks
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
	-- Wooden backrest slat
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

	-- Steel base frame & support bar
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

	-- Two bins (Organic left, Inorganic right)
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

	-- 4 steel legs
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

	-- Trough sink basin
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

	-- Backsplash & header sign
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

	-- 2 faucets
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

	-- Soap dispenser bottle in the center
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

-- Build a small green steel-frame garden gazebo / umbrella canopy with bench underneath
-- (June 2026 Street View 000816.png, 000822.png — front-east garden corner of sayap_selatan)
local function buildGardenGazebo(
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
	local halfPost = 0.74
	local postH = 2.05
	local postT = 0.055

	-- Flush low paving stone pad under the gazebo
	MapUtils.makeBoxM(
		model,
		"FloorPad",
		posX - 0.84,
		posZ - 0.84,
		posX + 0.84,
		posZ + 0.84,
		baseY,
		0.03,
		padColor,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- 4 slender green steel corner posts + base foot plates
	local corners = {
		{ tag = "NW", ox = -halfPost, oz = -halfPost },
		{ tag = "NE", ox = halfPost, oz = -halfPost },
		{ tag = "SW", ox = -halfPost, oz = halfPost },
		{ tag = "SE", ox = halfPost, oz = halfPost },
	}
	for _, c in ipairs(corners) do
		local px = posX + c.ox
		local pz = posZ + c.oz
		MapUtils.makeBoxM(
			model,
			"Foot_" .. c.tag,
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
			"Post_" .. c.tag,
			Vector3.new(postT * STUDS, postH * STUDS, postT * STUDS),
			CFrame.new(px * STUDS, (baseY + 0.03 + postH / 2) * STUDS, pz * STUDS),
			green,
			SchoolPalette.Materials.Iron,
			true
		)
	end

	-- Top perimeter steel tie rails + crisp valance trim along all 4 sides
	local eaveY = baseY + 0.03 + postH
	local railSpan = halfPost * 2 + postT
	MapUtils.makePart(
		model,
		"TopRailNorth",
		Vector3.new(railSpan * STUDS, 0.055 * STUDS, 0.045 * STUDS),
		CFrame.new(posX * STUDS, (eaveY - 0.03) * STUDS, (posZ - halfPost) * STUDS),
		green,
		SchoolPalette.Materials.Iron,
		false
	)
	MapUtils.makePart(
		model,
		"TopRailSouth",
		Vector3.new(railSpan * STUDS, 0.055 * STUDS, 0.045 * STUDS),
		CFrame.new(posX * STUDS, (eaveY - 0.03) * STUDS, (posZ + halfPost) * STUDS),
		green,
		SchoolPalette.Materials.Iron,
		false
	)
	MapUtils.makePart(
		model,
		"TopRailWest",
		Vector3.new(0.045 * STUDS, 0.055 * STUDS, railSpan * STUDS),
		CFrame.new((posX - halfPost) * STUDS, (eaveY - 0.03) * STUDS, posZ * STUDS),
		green,
		SchoolPalette.Materials.Iron,
		false
	)
	MapUtils.makePart(
		model,
		"TopRailEast",
		Vector3.new(0.045 * STUDS, 0.055 * STUDS, railSpan * STUDS),
		CFrame.new((posX + halfPost) * STUDS, (eaveY - 0.03) * STUDS, posZ * STUDS),
		green,
		SchoolPalette.Materials.Iron,
		false
	)

	-- Outer umbrella eave valance skirt (~1.76 x 1.76 m)
	local canopyW = 1.76
	local valanceH = 0.11
	local halfCanopy = canopyW / 2
	MapUtils.makePart(
		model,
		"ValanceN",
		Vector3.new(canopyW * STUDS, valanceH * STUDS, 0.03 * STUDS),
		CFrame.new(posX * STUDS, (eaveY - 0.02) * STUDS, (posZ - halfCanopy) * STUDS),
		greenTrim,
		Enum.Material.SmoothPlastic,
		false
	)
	MapUtils.makePart(
		model,
		"ValanceS",
		Vector3.new(canopyW * STUDS, valanceH * STUDS, 0.03 * STUDS),
		CFrame.new(posX * STUDS, (eaveY - 0.02) * STUDS, (posZ + halfCanopy) * STUDS),
		greenTrim,
		Enum.Material.SmoothPlastic,
		false
	)
	MapUtils.makePart(
		model,
		"ValanceW",
		Vector3.new(0.03 * STUDS, valanceH * STUDS, canopyW * STUDS),
		CFrame.new((posX - halfCanopy) * STUDS, (eaveY - 0.02) * STUDS, posZ * STUDS),
		greenTrim,
		Enum.Material.SmoothPlastic,
		false
	)
	MapUtils.makePart(
		model,
		"ValanceE",
		Vector3.new(0.03 * STUDS, valanceH * STUDS, canopyW * STUDS),
		CFrame.new((posX + halfCanopy) * STUDS, (eaveY - 0.02) * STUDS, posZ * STUDS),
		greenTrim,
		Enum.Material.SmoothPlastic,
		false
	)

	-- Low green 4-sided pyramid / umbrella canopy (8 smooth tapered tiers + apex finial)
	local roofH = 0.48
	local tiers = 8
	for i = 1, tiers do
		local t = (i - 1) / tiers
		local tierW = canopyW * (1 - t * 0.88)
		local tierH = roofH / tiers
		MapUtils.makePart(
			model,
			"CanopyTier_" .. tostring(i),
			Vector3.new(tierW * STUDS, (tierH + 0.02) * STUDS, tierW * STUDS),
			CFrame.new(posX * STUDS, (eaveY + (i - 0.5) * tierH) * STUDS, posZ * STUDS),
			if i % 2 == 0 then green else greenTrim,
			Enum.Material.SmoothPlastic,
			false
		)
	end
	makeBall(
		model,
		"CanopyFinial",
		0.13 * STUDS,
		CFrame.new(posX * STUDS, (eaveY + roofH + 0.04) * STUDS, posZ * STUDS),
		greenTrim,
		SchoolPalette.Materials.Iron,
		false
	)

	-- Compact wooden garden bench tucked neatly underneath (facing North toward courtyard)
	local benchOrigin = CFrame.new(posX * STUDS, (baseY + 0.03) * STUDS, (posZ + 0.24) * STUDS)
	local benchLen = 1.08
	local seatY = 0.42
	for _, side in ipairs({ -0.42, 0.42 }) do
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

-- Build south concrete irrigation ditch, culvert road bridge parapets & parked roadside motorbike
-- (June 2026 Street View 000758.png, 000809.png)
local function buildSouthIrrigationDitch(parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "SelokanSelatan"
	model.Parent = parent

	local wallCol = SchoolPalette.Exterior.WeatheredWallGrey
	local parapetCol = SchoolPalette.Courtyard.PodiumConcrete
	local bedCol = SchoolPalette.Exterior.StairConcreteRiser
	local capCol = SchoolPalette.Exterior.StairConcreteTread
	local waterCol = SchoolPalette.Surroundings.DitchWater

	-- Open concrete channel segments West (-10.0..0.14) and East (4.34..12.0) of the road culvert
	local segments = {
		{ tag = "West", x1 = -10.0, x2 = 0.14, wallH = 0.28 },
		{ tag = "East", x1 = 4.34, x2 = 12.0, wallH = 0.26 },
	}
	for _, seg in ipairs(segments) do
		-- North and south concrete side retaining walls
		MapUtils.makeBoxM(
			model,
			"WallNorth_" .. seg.tag,
			seg.x1,
			21.85,
			seg.x2,
			22.08,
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
			22.84,
			seg.x2,
			23.07,
			-0.06,
			seg.wallH,
			wallCol,
			SchoolPalette.Materials.Plinth,
			true
		)
		-- Recessed channel floor bed
		MapUtils.makeBoxM(
			model,
			"ChannelBed_" .. seg.tag,
			seg.x1,
			22.08,
			seg.x2,
			22.84,
			-0.05,
			0.04,
			bedCol,
			SchoolPalette.Materials.Plinth,
			true
		)
		-- Subtle recessed ditch water strip
		MapUtils.makeBoxM(
			model,
			"DitchWater_" .. seg.tag,
			seg.x1 + 0.04,
			22.12,
			seg.x2 - 0.04,
			22.80,
			-0.01,
			0.04,
			waterCol,
			Enum.Material.Glass,
			false,
			0.25
		)
	end

	-- Low concrete bridge parapet curb on West road edge (south end of bicycle shed, 000809.png)
	MapUtils.makeBoxM(
		model,
		"BridgeParapetWest",
		-0.10,
		21.75,
		0.14,
		23.22,
		-0.05,
		0.54,
		parapetCol,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"BridgeParapetWestCap",
		-0.12,
		21.73,
		0.16,
		23.24,
		0.49,
		0.05,
		capCol,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- Concrete wing abutment block on the southwest corner of the bridge (000809.png)
	MapUtils.makeBoxM(
		model,
		"BridgeWingSW",
		-0.42,
		22.88,
		-0.10,
		23.24,
		-0.05,
		0.36,
		wallCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Matching low concrete bridge parapet curb on East road edge (000758.png, 000809.png)
	MapUtils.makeBoxM(
		model,
		"BridgeParapetEast",
		4.32,
		21.75,
		4.56,
		23.22,
		-0.05,
		0.40,
		parapetCol,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"BridgeParapetEastCap",
		4.30,
		21.73,
		4.58,
		23.24,
		0.35,
		0.05,
		capCol,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Dark culvert mouth shadows beneath the road bridge edges
	MapUtils.makeBoxM(
		model,
		"CulvertMouthWest",
		0.12,
		22.12,
		0.22,
		22.80,
		-0.02,
		0.22,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		false
	)
	MapUtils.makeBoxM(
		model,
		"CulvertMouthEast",
		4.24,
		22.12,
		4.34,
		22.80,
		-0.02,
		0.22,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- Flush concrete culvert deck edge seams across asphalt road
	MapUtils.makeBoxM(
		model,
		"BridgeSeamNorth",
		0.24,
		21.82,
		4.28,
		21.92,
		0.018,
		0.010,
		capCol,
		SchoolPalette.Materials.Plinth,
		false
	)
	MapUtils.makeBoxM(
		model,
		"BridgeSeamSouth",
		0.24,
		23.00,
		4.28,
		23.10,
		0.018,
		0.010,
		capCol,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- 1 parked roadside motorbike near south-east corner of bike shed (000758.png)
	buildScooter(
		model,
		"MotorPinggirJalan",
		0.44,
		22.00,
		0.02,
		math.rad(168),
		Color3.fromRGB(46, 48, 52)
	)

	return model
end

-- Build crisp painted white 'X' cross markings flush on the front asphalt road
-- (June 2026 Street View 000758, 000809, 000858, 000921)
local function buildRoadXMarkings(parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "RoadXMarkings"
	model.Parent = parent

	local roadCenterX = 2.36
	local markY = 0.03
	local barLen = 1.38
	local barW = 0.16
	local barThick = 0.012
	local markColor = SchoolPalette.Surroundings.RoadMarkingWhite

	for i, zM in ipairs({ 21.0, -12.0, -24.0 }) do
		MapUtils.makePart(
			model,
			"RoadX_" .. tostring(i) .. "_A",
			Vector3.new(barW * STUDS, barThick * STUDS, barLen * STUDS),
			CFrame.new(roadCenterX * STUDS, markY * STUDS, zM * STUDS)
				* CFrame.Angles(0, math.rad(45), 0),
			markColor,
			Enum.Material.SmoothPlastic,
			false
		)
		MapUtils.makePart(
			model,
			"RoadX_" .. tostring(i) .. "_B",
			Vector3.new(barW * STUDS, barThick * STUDS, barLen * STUDS),
			CFrame.new(roadCenterX * STUDS, (markY + 0.002) * STUDS, zM * STUDS)
				* CFrame.Angles(0, math.rad(-45), 0),
			markColor,
			Enum.Material.SmoothPlastic,
			false
		)
	end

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

-- Build outdoor Papan Rapor & Info Sekolah beside the main gate with ReportPrompt
local function buildReportBoard(parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "PapanRaporSekolah"
	model.Parent = parent

	-- Positioned just beside the main gate inside the courtyard, angled toward the gate walkway
	local origin = CFrame.new(-1.8 * STUDS, 0, 2.8 * STUDS) * CFrame.Angles(0, math.rad(-27), 0)
	local woodColor = SchoolPalette.Exterior.WoodFrame
	local roofColor = SchoolPalette.Exterior.RoofTerracotta
	local boardBg = Color3.fromRGB(244, 242, 232)
	local plinthColor = SchoolPalette.Exterior.DarkCharcoalPlinth

	-- Concrete foot pads & wooden posts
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

	-- Main board frame & panel
	MapUtils.makePart(
		model,
		"BoardFrame",
		Vector3.new(1.56 * STUDS, 1.12 * STUDS, 0.10 * STUDS),
		localCF(origin, 0, 1.40, 0),
		woodColor,
		SchoolPalette.Materials.Wood,
		true
	)

	local boardPanel = MapUtils.makeSign(
		model,
		"BoardPanel",
		Vector3.new(1.42 * STUDS, 0.98 * STUDS, 0.04 * STUDS),
		localCF(origin, 0, 1.40, -0.05),
		boardBg,
		SchoolPalette.Exterior.SignTextBlue,
		"PAPAN RAPOR\n& INFO SEKOLAH\n\nSD Negeri Cimpon",
		Enum.NormalId.Front
	)

	-- Subtle decorative colored header strip & sample report cards pinned below
	MapUtils.makePart(
		model,
		"HeaderStrip",
		Vector3.new(1.42 * STUDS, 0.08 * STUDS, 0.05 * STUDS),
		localCF(origin, 0, 1.85, -0.055),
		SchoolPalette.Gate.TurquoiseFinial,
		Enum.Material.SmoothPlastic,
		false
	)

	-- Small protective terracotta awning roof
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
	prompt.ObjectText = "Papan Rapor"
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = boardPanel

	return model
end

-- Build the hanging brass/iron school bell mounted on the terrace corner near ruang_guru
local function buildSchoolBell(parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "SchoolBellStand"
	model.Parent = parent

	local postX = -9.12
	local postZ = 1.58
	local bellX = -8.80
	local brassColor = Color3.fromRGB(206, 168, 72)
	local ironColor = SchoolPalette.Gate.WroughtIronBlack

	-- Concrete base & vertical mounting post so the bell is solidly anchored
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
	-- Horizontal bracket arm extending east + diagonal brace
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
	-- Hanging chain rod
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
	-- Flared lower rim
	makeCylinder(
		model,
		"SchoolBellRim",
		Vector3.new(0.07 * STUDS, 0.34 * STUDS, 0.34 * STUDS),
		CFrame.new(bellX * STUDS, 2.02 * STUDS, postZ * STUDS) * CFrame.Angles(0, 0, math.pi / 2),
		brassColor,
		SchoolPalette.Materials.Silver,
		false
	)
	-- Clapper ball underneath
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

-- Build the bicycle rack & 6 student bicycles inside parkiran_sepeda
local function buildBikeParking(parent: Instance, denah: any): Model
	local model = Instance.new("Model")
	model.Name = "ParkiranSepedaProps"
	model.Parent = parent

	local zone = MapUtils.getZoneById(denah, "parkiran_sepeda")
	local baseY = (if zone and zone.floor_elevation_m then zone.floor_elevation_m else 0.0) + 0.06
	local rackColor = SchoolPalette.Mushola.TowerSteel

	-- Metal bike rack running East-West along the south edge (z = 20.55)
	local rackZ = 20.55
	local rackX1 = -7.65
	local rackX2 = -0.85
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

	-- Secondary side rail along the west edge
	local westRailX = -8.35
	MapUtils.makePart(
		model,
		"RackWestRail",
		Vector3.new(0.05 * STUDS, 0.05 * STUDS, 2.70 * STUDS),
		CFrame.new(westRailX * STUDS, (baseY + 0.56) * STUDS, 19.25 * STUDS),
		rackColor,
		SchoolPalette.Materials.Iron,
		true
	)
	for _, pz in ipairs({ 17.95, 20.55 }) do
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

	-- 6 student bicycles in varied colors parked side-by-side facing North
	local bikes = {
		{ x = -7.0, color = Color3.fromRGB(44, 112, 196), label = "Blue" },
		{ x = -5.9, color = Color3.fromRGB(198, 52, 48), label = "Red" },
		{ x = -4.8, color = Color3.fromRGB(58, 152, 82), label = "Green" },
		{ x = -3.7, color = Color3.fromRGB(228, 186, 48), label = "Yellow" },
		{ x = -2.6, color = Color3.fromRGB(238, 240, 242), label = "White" },
		{ x = -1.5, color = Color3.fromRGB(226, 118, 42), label = "Orange" },
	}
	for i, bike in ipairs(bikes) do
		-- Wheel slot uprights gripping the rear tire
		for _, off in ipairs({ -0.06, 0.06 }) do
			MapUtils.makePart(
				model,
				"RackSlot_" .. tostring(i),
				Vector3.new(0.03 * STUDS, 0.42 * STUDS, 0.03 * STUDS),
				CFrame.new((bike.x + off) * STUDS, (baseY + 0.22) * STUDS, rackZ * STUDS),
				rackColor,
				SchoolPalette.Materials.Iron,
				false
			)
		end
		buildBicycle(model, "StudentBike_" .. bike.label, bike.x, 19.95, baseY, 0, bike.color)
	end

	return model
end

function PropBuilder.build(parent: Folder, denah: any)
	-- 1. Teacher Motorcycles in selasar_tengah (Parkir Motor Guru)
	local selasarFolder = MapUtils.ensureFolder(parent, "MotorGuru")
	local selasarZone = MapUtils.getZoneById(denah, "selasar_tengah")
	local selasarY = (
		if selasarZone and selasarZone.floor_elevation_m then selasarZone.floor_elevation_m else 0.0
	) + 0.05

	-- Parked along NORTH (z = -2.35) and SOUTH (z = 0.42) edges, clear of west ramp & >2.1m center lane open
	buildScooter(
		selasarFolder,
		"MotorGuru_Black",
		-11.2,
		-2.35,
		selasarY,
		math.pi / 2,
		Color3.fromRGB(38, 40, 44)
	)
	buildScooter(
		selasarFolder,
		"MotorGuru_Maroon",
		-13.3,
		-2.35,
		selasarY,
		math.pi / 2,
		Color3.fromRGB(118, 34, 42)
	)
	buildScooter(
		selasarFolder,
		"MotorGuru_Navy",
		-12.2,
		0.42,
		selasarY,
		math.pi / 2,
		Color3.fromRGB(36, 58, 108)
	)

	-- 2. Student Bicycles in parkiran_sepeda (clear of East lime wall & South weathered wall)
	buildBikeParking(parent, denah)

	-- 3. Terrace Props along Sayap Barat (clear of stairs, podium at (-7.5,-4.2) & Mushola canopy)
	local terraceFolder = MapUtils.ensureFolder(parent, "TerraceProps")

	local potPositions = {
		{ name = "Pot_Kelas3North", x = -8.65, z = -12.95 },
		{ name = "Pot_Bench1North", x = -7.15, z = -9.95 },
		{ name = "Pot_Bench1South", x = -7.15, z = -7.25 },
		{ name = "Pot_Kelas5South", x = -8.75, z = -6.95 },
		{ name = "Pot_RuangGuruNorth", x = -7.15, z = 1.75 },
		{ name = "Pot_MusholaCorner", x = -4.25, z = -14.65 },
	}
	for _, pot in ipairs(potPositions) do
		buildPottedPlant(terraceFolder, pot.name, pot.x, pot.z, 0.0)
	end

	-- 2 wooden waiting benches facing East into the courtyard
	buildBench(terraceFolder, "WaitingBench_North", -7.05, -8.60, 0.0, -math.pi / 2)
	buildBench(terraceFolder, "WaitingBench_South", -7.05, 4.85, 0.0, -math.pi / 2)

	-- 4. Courtyard & School Props
	local courtyardFolder = MapUtils.ensureFolder(parent, "CourtyardProps")

	-- Trash bin stations near selasar_tengah and sayap_selatan (clear of ceremony podium & planters)
	buildTrashBinPair(courtyardFolder, "TrashBins_Selasar", -8.90, -2.55, 0.0, -math.pi / 2)
	buildTrashBinPair(courtyardFolder, "TrashBins_Perpustakaan", -6.70, 7.25, 0.0, 0)

	-- Hand-washing sink station near west-north terrace edge (clear of Mushola canopy & stairs)
	buildHandWashingStation(courtyardFolder, "TempatCuciTangan", -7.05, -13.35, 0.0, -math.pi / 2)

	-- Small green garden gazebo / umbrella canopy in front-east corner of sayap_selatan (000816, 000822)
	buildGardenGazebo(courtyardFolder, "GazeboTaman", -2.25, 6.00, 0.0)

	-- Outdoor Papan Rapor & Info Sekolah beside the main gate
	buildReportBoard(courtyardFolder)

	-- 5. School Bell Prop mounted on terrace corner near ruang_guru
	buildSchoolBell(terraceFolder)

	-- 6. June 2026 Street View Roadside & South Ditch Props
	local streetFolder = MapUtils.ensureFolder(parent, "StreetViewProps")
	buildSouthIrrigationDitch(streetFolder)
	buildRoadXMarkings(streetFolder)
	buildTrafficCone(streetFolder, "GateTrafficCone", 0.75, 2.40, 0.02)
end

return PropBuilder
