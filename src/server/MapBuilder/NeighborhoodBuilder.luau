--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MapUtils = require(script.Parent.MapUtils)
local SchoolPalette =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SchoolPalette"))

local NeighborhoodBuilder = {}

local STUDS = MapUtils.m(1)

local PALETTE_EXTRA = table.freeze({
	BaseGrass = Color3.fromRGB(98, 134, 72),
	RoadShoulder = Color3.fromRGB(134, 126, 110),
	AlleySurface = Color3.fromRGB(118, 114, 106),
	DirtPath = Color3.fromRGB(132, 110, 84),
	DirtYardLight = Color3.fromRGB(148, 124, 94),
	BundEarth = Color3.fromRGB(106, 88, 62),
	PaddyWaterSheen = Color3.fromRGB(122, 152, 146),
	UtilityPole = Color3.fromRGB(116, 118, 116),
	PoleBandWhite = Color3.fromRGB(238, 238, 234),
	PowerCable = Color3.fromRGB(36, 38, 40),
	InsulatorWhite = Color3.fromRGB(224, 226, 228),
	HouseWallWhite = Color3.fromRGB(240, 238, 230),
	HouseWallSage = Color3.fromRGB(214, 222, 206),
	HousePlinth = Color3.fromRGB(96, 98, 96),
	FenceCream = Color3.fromRGB(218, 214, 202),
	BambooShade = Color3.fromRGB(124, 96, 58),
	MaroonGroove = Color3.fromRGB(78, 24, 22),
	VentDark = Color3.fromRGB(48, 50, 52),
	TileGrout = Color3.fromRGB(194, 198, 196),
	GarageWall = Color3.fromRGB(212, 210, 202),
	GarageBaseBand = Color3.fromRGB(88, 94, 98),
	GarageRoof = Color3.fromRGB(116, 96, 84),
	GarageSteel = Color3.fromRGB(64, 68, 72),
	MosqueWhite = Color3.fromRGB(246, 246, 242),
	MosqueTrimGreen = Color3.fromRGB(48, 132, 86),
	MosqueFinialGold = Color3.fromRGB(218, 188, 86),
	SignBlue = Color3.fromRGB(28, 84, 156),
	FoliageLight = Color3.fromRGB(86, 144, 68),
	FoliageDark = Color3.fromRGB(58, 108, 50),
	BananaStem = Color3.fromRGB(124, 152, 76),
	BananaMidrib = Color3.fromRGB(148, 182, 74),
	PalmTrunkLight = Color3.fromRGB(154, 142, 122),
	PalmRingDark = Color3.fromRGB(114, 100, 82),
	PalmCrownGreen = Color3.fromRGB(88, 138, 62),
	CoconutColor = Color3.fromRGB(102, 78, 46),
	BucketYellow = Color3.fromRGB(214, 186, 62),
	TireRubber = Color3.fromRGB(34, 36, 38),
	MetalChrome = Color3.fromRGB(196, 200, 204),
	FlowerPurple = Color3.fromRGB(174, 92, 196),
	FlowerRed = Color3.fromRGB(208, 62, 68),
	FlowerYellow = Color3.fromRGB(238, 202, 66),
	PotTerracotta = Color3.fromRGB(168, 88, 62),
	PotSage = Color3.fromRGB(118, 146, 128),
	PotCharcoal = Color3.fromRGB(72, 74, 78),
})

local function makeWedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean
): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Size = size
	w.CFrame = cframe
	w.Anchored = true
	w.CanCollide = canCollide
	w.Color = color
	w.Material = material
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Parent = parent
	return w
end

local function makeCylinder(
	parent: Instance,
	name: string,
	heightStuds: number,
	diameterStuds: number,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	transparency: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	-- Roblox Cylinder axis is local X; rotate so axis aligns with local Y of `cframe`
	p.Size = Vector3.new(heightStuds, diameterStuds, diameterStuds)
	p.CFrame = cframe * CFrame.Angles(0, 0, math.pi / 2)
	p.Anchored = true
	p.CanCollide = canCollide
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function makeBall(
	parent: Instance,
	name: string,
	diameterStuds: number,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	transparency: number?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(diameterStuds, diameterStuds, diameterStuds)
	p.CFrame = cframe
	p.Anchored = true
	p.CanCollide = canCollide
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Create solid triangular gable wall infills so pitched roofs close cleanly
local function makeGableInfill(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	eaveY: number,
	pitchHeightM: number,
	ridgeAlongZ: boolean,
	color: Color3,
	material: Enum.Material
): ()
	local wallThick = 0.22

	if ridgeAlongZ then
		local halfSpan = (x2 - x1) / 2
		local ends =
			{ { z = z1 + wallThick / 2, suffix = "N" }, { z = z2 - wallThick / 2, suffix = "S" } }
		for _, e in ipairs(ends) do
			local wCenter = Vector3.new(
				(x1 + halfSpan / 2) * STUDS,
				(eaveY + pitchHeightM / 2) * STUDS,
				e.z * STUDS
			)
			local wCf = CFrame.fromMatrix(
				wCenter,
				Vector3.new(0, 0, -1),
				Vector3.new(0, 1, 0),
				Vector3.new(1, 0, 0)
			)
			makeWedge(
				parent,
				name .. "_" .. e.suffix .. "W",
				Vector3.new(wallThick * STUDS, pitchHeightM * STUDS, halfSpan * STUDS),
				wCf,
				color,
				material,
				false
			)
			local eCenter = Vector3.new(
				(x2 - halfSpan / 2) * STUDS,
				(eaveY + pitchHeightM / 2) * STUDS,
				e.z * STUDS
			)
			local eCf = CFrame.fromMatrix(
				eCenter,
				Vector3.new(0, 0, 1),
				Vector3.new(0, 1, 0),
				Vector3.new(-1, 0, 0)
			)
			makeWedge(
				parent,
				name .. "_" .. e.suffix .. "E",
				Vector3.new(wallThick * STUDS, pitchHeightM * STUDS, halfSpan * STUDS),
				eCf,
				color,
				material,
				false
			)
		end
	else
		local halfSpan = (z2 - z1) / 2
		local ends =
			{ { x = x1 + wallThick / 2, suffix = "W" }, { x = x2 - wallThick / 2, suffix = "E" } }
		for _, e in ipairs(ends) do
			local nCenter = Vector3.new(
				e.x * STUDS,
				(eaveY + pitchHeightM / 2) * STUDS,
				(z1 + halfSpan / 2) * STUDS
			)
			local nCf = CFrame.fromMatrix(
				nCenter,
				Vector3.new(1, 0, 0),
				Vector3.new(0, 1, 0),
				Vector3.new(0, 0, 1)
			)
			makeWedge(
				parent,
				name .. "_" .. e.suffix .. "N",
				Vector3.new(wallThick * STUDS, pitchHeightM * STUDS, halfSpan * STUDS),
				nCf,
				color,
				material,
				false
			)
			local sCenter = Vector3.new(
				e.x * STUDS,
				(eaveY + pitchHeightM / 2) * STUDS,
				(z2 - halfSpan / 2) * STUDS
			)
			local sCf = CFrame.fromMatrix(
				sCenter,
				Vector3.new(-1, 0, 0),
				Vector3.new(0, 1, 0),
				Vector3.new(0, 0, -1)
			)
			makeWedge(
				parent,
				name .. "_" .. e.suffix .. "S",
				Vector3.new(wallThick * STUDS, pitchHeightM * STUDS, halfSpan * STUDS),
				sCf,
				color,
				material,
				false
			)
		end
	end
end

local function makeCableSpan(
	parent: Instance,
	name: string,
	pA: Vector3,
	pB: Vector3,
	sagStuds: number,
	segments: number
): ()
	local prev = pA
	for i = 1, segments do
		local t = i / segments
		local nextPt = pA:Lerp(pB, t)
		local sag = 4 * t * (1 - t) * sagStuds
		nextPt = Vector3.new(nextPt.X, nextPt.Y - sag, nextPt.Z)
		local delta = nextPt - prev
		local len = delta.Magnitude
		local mid = (prev + nextPt) / 2
		MapUtils.makePart(
			parent,
			name .. "_" .. tostring(i),
			Vector3.new(0.032 * STUDS, 0.032 * STUDS, len),
			CFrame.lookAt(mid, nextPt),
			PALETTE_EXTRA.PowerCable,
			Enum.Material.Metal,
			false
		)
		prev = nextPt
	end
end

local function makePottedPlant(
	parent: Instance,
	name: string,
	xM: number,
	baseYM: number,
	zM: number,
	potColor: Color3,
	flowerColor: Color3?,
	scale: number
): ()
	local pot = Instance.new("Model")
	pot.Name = name
	pot.Parent = parent

	local potH = 0.24 * scale
	local potD = 0.24 * scale
	-- Tapered lower pot + rim
	makeCylinder(
		pot,
		"PotBody",
		potH * STUDS,
		potD * 0.88 * STUDS,
		CFrame.new(xM * STUDS, (baseYM + potH / 2) * STUDS, zM * STUDS),
		potColor,
		Enum.Material.SmoothPlastic,
		false
	)
	makeCylinder(
		pot,
		"PotRim",
		0.05 * scale * STUDS,
		potD * 1.05 * STUDS,
		CFrame.new(xM * STUDS, (baseYM + potH - 0.02 * scale) * STUDS, zM * STUDS),
		potColor,
		Enum.Material.SmoothPlastic,
		false
	)
	-- Foliage cluster
	local foliageY = baseYM + potH + 0.14 * scale
	makeBall(
		pot,
		"FoliageMain",
		0.34 * scale * STUDS,
		CFrame.new(xM * STUDS, foliageY * STUDS, zM * STUDS),
		SchoolPalette.Courtyard.TreeFoliage,
		SchoolPalette.Materials.Grass,
		false
	)
	makeBall(
		pot,
		"FoliageSide",
		0.24 * scale * STUDS,
		CFrame.new(
			(xM - 0.09 * scale) * STUDS,
			(foliageY + 0.06 * scale) * STUDS,
			(zM + 0.08 * scale) * STUDS
		),
		PALETTE_EXTRA.FoliageLight,
		SchoolPalette.Materials.Grass,
		false
	)

	if flowerColor then
		local bloomOffsets = {
			{ ox = 0.08, oy = 0.14, oz = -0.05, d = 0.11 },
			{ ox = -0.07, oy = 0.17, oz = 0.07, d = 0.10 },
			{ ox = 0.01, oy = 0.20, oz = 0.01, d = 0.09 },
		}
		for i, bo in ipairs(bloomOffsets) do
			makeBall(
				pot,
				"Bloom_" .. tostring(i),
				bo.d * scale * STUDS,
				CFrame.new(
					(xM + bo.ox * scale) * STUDS,
					(foliageY + bo.oy * scale) * STUDS,
					(zM + bo.oz * scale) * STUDS
				),
				flowerColor,
				Enum.Material.SmoothPlastic,
				false
			)
		end
	end
end

local function makeBougainvilleaShrub(
	parent: Instance,
	name: string,
	xM: number,
	baseYM: number,
	zM: number,
	scale: number
): ()
	local shrub = Instance.new("Model")
	shrub.Name = name
	shrub.Parent = parent

	-- Concrete/terracotta ground planter pot
	makeCylinder(
		shrub,
		"Planter",
		0.34 * scale * STUDS,
		0.42 * scale * STUDS,
		CFrame.new(xM * STUDS, (baseYM + 0.17 * scale) * STUDS, zM * STUDS),
		PALETTE_EXTRA.PotTerracotta,
		SchoolPalette.Materials.Plinth,
		false
	)
	-- Green leafy base bush
	local leafOffsets = {
		{ ox = 0, oy = 0.50, oz = 0, d = 0.62, col = PALETTE_EXTRA.FoliageDark },
		{ ox = -0.18, oy = 0.66, oz = 0.18, d = 0.48, col = SchoolPalette.Courtyard.TreeFoliage },
		{ ox = 0.14, oy = 0.72, oz = -0.16, d = 0.46, col = PALETTE_EXTRA.FoliageLight },
	}
	for i, lo in ipairs(leafOffsets) do
		makeBall(
			shrub,
			"Leaves_" .. tostring(i),
			lo.d * scale * STUDS,
			CFrame.new(
				(xM + lo.ox * scale) * STUDS,
				(baseYM + lo.oy * scale) * STUDS,
				(zM + lo.oz * scale) * STUDS
			),
			lo.col,
			SchoolPalette.Materials.Grass,
			false
		)
	end
	-- Vibrant pink bougainvillea blossom clusters (matching 000921.png)
	local blooms = {
		{ ox = -0.24, oy = 0.78, oz = 0.12, d = 0.24 },
		{ ox = -0.14, oy = 0.92, oz = -0.14, d = 0.22 },
		{ ox = 0.08, oy = 0.86, oz = 0.22, d = 0.23 },
		{ ox = 0.18, oy = 0.70, oz = -0.04, d = 0.20 },
		{ ox = -0.02, oy = 1.00, oz = 0.04, d = 0.21 },
	}
	for i, bl in ipairs(blooms) do
		makeBall(
			shrub,
			"Bougainvillea_" .. tostring(i),
			bl.d * scale * STUDS,
			CFrame.new(
				(xM + bl.ox * scale) * STUDS,
				(baseYM + bl.oy * scale) * STUDS,
				(zM + bl.oz * scale) * STUDS
			),
			SchoolPalette.Surroundings.BougainvilleaPink,
			Enum.Material.SmoothPlastic,
			false
		)
	end
end

local function makeBicycle(
	parent: Instance,
	name: string,
	xM: number,
	baseYM: number,
	zM: number,
	yawRad: number,
	frameColor: Color3
): ()
	local bike = Instance.new("Model")
	bike.Name = name
	bike.Parent = parent

	local rootCf = CFrame.new(xM * STUDS, baseYM * STUDS, zM * STUDS)
		* CFrame.Angles(0, yawRad, 0)
		* CFrame.Angles(0, 0, math.rad(8))

	local wheelR = 0.31
	local wheelBase = 0.96
	local rearZ = wheelBase / 2
	local frontZ = -wheelBase / 2

	-- Front & rear wheels (cylinders laid sideways along local X)
	for _, w in ipairs({ { tag = "Front", z = frontZ }, { tag = "Rear", z = rearZ } }) do
		local tire = Instance.new("Part")
		tire.Name = w.tag .. "Tire"
		tire.Shape = Enum.PartType.Cylinder
		tire.Size = Vector3.new(0.06 * STUDS, wheelR * 2 * STUDS, wheelR * 2 * STUDS)
		tire.CFrame = rootCf * CFrame.new(0, wheelR * STUDS, w.z * STUDS)
		tire.Anchored = true
		tire.CanCollide = false
		tire.Color = PALETTE_EXTRA.TireRubber
		tire.Material = Enum.Material.Rubber
		tire.Parent = bike

		local rim = Instance.new("Part")
		rim.Name = w.tag .. "Rim"
		rim.Shape = Enum.PartType.Cylinder
		rim.Size = Vector3.new(0.07 * STUDS, wheelR * 1.45 * STUDS, wheelR * 1.45 * STUDS)
		rim.CFrame = tire.CFrame
		rim.Anchored = true
		rim.CanCollide = false
		rim.Color = PALETTE_EXTRA.MetalChrome
		rim.Material = Enum.Material.Metal
		rim.Parent = bike
	end

	-- Main diamond frame tubes
	MapUtils.makePart(
		bike,
		"TopTube",
		Vector3.new(0.04 * STUDS, 0.04 * STUDS, 0.56 * STUDS),
		rootCf * CFrame.new(0, 0.72 * STUDS, -0.04 * STUDS) * CFrame.Angles(math.rad(-8), 0, 0),
		frameColor,
		Enum.Material.Metal,
		false
	)
	MapUtils.makePart(
		bike,
		"DownTube",
		Vector3.new(0.045 * STUDS, 0.045 * STUDS, 0.62 * STUDS),
		rootCf * CFrame.new(0, 0.54 * STUDS, -0.10 * STUDS) * CFrame.Angles(math.rad(-42), 0, 0),
		frameColor,
		Enum.Material.Metal,
		false
	)
	MapUtils.makePart(
		bike,
		"SeatPost",
		Vector3.new(0.04 * STUDS, 0.56 * STUDS, 0.04 * STUDS),
		rootCf * CFrame.new(0, 0.62 * STUDS, 0.20 * STUDS) * CFrame.Angles(math.rad(14), 0, 0),
		frameColor,
		Enum.Material.Metal,
		false
	)
	MapUtils.makePart(
		bike,
		"FrontFork",
		Vector3.new(0.05 * STUDS, 0.68 * STUDS, 0.05 * STUDS),
		rootCf
			* CFrame.new(0, 0.62 * STUDS, frontZ * 0.85 * STUDS)
			* CFrame.Angles(math.rad(16), 0, 0),
		frameColor,
		Enum.Material.Metal,
		false
	)
	-- Saddle & handlebars
	MapUtils.makePart(
		bike,
		"Saddle",
		Vector3.new(0.14 * STUDS, 0.06 * STUDS, 0.24 * STUDS),
		rootCf * CFrame.new(0, 0.90 * STUDS, 0.24 * STUDS),
		PALETTE_EXTRA.TireRubber,
		Enum.Material.SmoothPlastic,
		false
	)
	MapUtils.makePart(
		bike,
		"Handlebar",
		Vector3.new(0.54 * STUDS, 0.035 * STUDS, 0.04 * STUDS),
		rootCf * CFrame.new(0, 0.95 * STUDS, frontZ * 0.68 * STUDS),
		PALETTE_EXTRA.MetalChrome,
		Enum.Material.Metal,
		false
	)
end

local function makeMotorbike(
	parent: Instance,
	name: string,
	xM: number,
	baseYM: number,
	zM: number,
	yawRad: number,
	bodyColor: Color3
): ()
	local moto = Instance.new("Model")
	moto.Name = name
	moto.Parent = parent

	local rootCf = CFrame.new(xM * STUDS, baseYM * STUDS, zM * STUDS)
		* CFrame.Angles(0, yawRad, 0)
		* CFrame.Angles(0, 0, math.rad(7))

	local wheelR = 0.28
	for _, w in ipairs({ { tag = "Front", z = -0.60 }, { tag = "Rear", z = 0.60 } }) do
		local tire = Instance.new("Part")
		tire.Name = w.tag .. "Wheel"
		tire.Shape = Enum.PartType.Cylinder
		tire.Size = Vector3.new(0.13 * STUDS, wheelR * 2 * STUDS, wheelR * 2 * STUDS)
		tire.CFrame = rootCf * CFrame.new(0, wheelR * STUDS, w.z * STUDS)
		tire.Anchored = true
		tire.CanCollide = false
		tire.Color = PALETTE_EXTRA.TireRubber
		tire.Material = Enum.Material.Rubber
		tire.Parent = moto

		local rim = Instance.new("Part")
		rim.Name = w.tag .. "Rim"
		rim.Shape = Enum.PartType.Cylinder
		rim.Size = Vector3.new(0.14 * STUDS, wheelR * 1.15 * STUDS, wheelR * 1.15 * STUDS)
		rim.CFrame = tire.CFrame
		rim.Anchored = true
		rim.CanCollide = false
		rim.Color = PALETTE_EXTRA.MetalChrome
		rim.Material = Enum.Material.Metal
		rim.Parent = moto
	end

	-- Chassis, leg shield fairing, rear cowling, seat, handlebars & exhaust
	MapUtils.makePart(
		moto,
		"Chassis",
		Vector3.new(0.28 * STUDS, 0.28 * STUDS, 1.15 * STUDS),
		rootCf * CFrame.new(0, 0.48 * STUDS, 0.05 * STUDS),
		bodyColor,
		Enum.Material.SmoothPlastic,
		true
	)
	MapUtils.makePart(
		moto,
		"FrontShield",
		Vector3.new(0.36 * STUDS, 0.64 * STUDS, 0.24 * STUDS),
		rootCf * CFrame.new(0, 0.68 * STUDS, -0.45 * STUDS) * CFrame.Angles(math.rad(16), 0, 0),
		bodyColor,
		Enum.Material.SmoothPlastic,
		false
	)
	MapUtils.makePart(
		moto,
		"Seat",
		Vector3.new(0.30 * STUDS, 0.14 * STUDS, 0.72 * STUDS),
		rootCf * CFrame.new(0, 0.72 * STUDS, 0.24 * STUDS),
		PALETTE_EXTRA.TireRubber,
		Enum.Material.SmoothPlastic,
		false
	)
	MapUtils.makePart(
		moto,
		"Headlight",
		Vector3.new(0.22 * STUDS, 0.14 * STUDS, 0.18 * STUDS),
		rootCf * CFrame.new(0, 0.98 * STUDS, -0.48 * STUDS),
		PALETTE_EXTRA.HouseWallWhite,
		Enum.Material.SmoothPlastic,
		false
	)
	MapUtils.makePart(
		moto,
		"Handlebar",
		Vector3.new(0.68 * STUDS, 0.05 * STUDS, 0.06 * STUDS),
		rootCf * CFrame.new(0, 1.00 * STUDS, -0.40 * STUDS),
		PALETTE_EXTRA.TireRubber,
		Enum.Material.Metal,
		false
	)
	MapUtils.makePart(
		moto,
		"Exhaust",
		Vector3.new(0.09 * STUDS, 0.10 * STUDS, 0.76 * STUDS),
		rootCf
			* CFrame.new(0.18 * STUDS, 0.34 * STUDS, 0.42 * STUDS)
			* CFrame.Angles(math.rad(-10), 0, 0),
		PALETTE_EXTRA.MetalChrome,
		Enum.Material.Metal,
		false
	)
end

local function makeBananaCluster(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	scale: number,
	seedYaw: number
): ()
	local cluster = Instance.new("Model")
	cluster.Name = name
	cluster.Parent = parent

	local stems = {
		{ ox = 0.0, oz = 0.0, h = 2.65, d = 0.18, tilt = 0.05, yaw = seedYaw },
		{ ox = 0.38, oz = 0.24, h = 2.15, d = 0.15, tilt = 0.14, yaw = seedYaw + 2.1 },
		{ ox = -0.32, oz = 0.28, h = 1.85, d = 0.14, tilt = 0.16, yaw = seedYaw + 4.2 },
	}

	for sIdx, st in ipairs(stems) do
		local stemH = st.h * scale
		local basePos = Vector3.new((xM + st.ox * scale) * STUDS, 0, (zM + st.oz * scale) * STUDS)
		local leanDir = Vector3.new(math.cos(st.yaw), 0, math.sin(st.yaw))
		local upDir = (Vector3.new(0, 1, 0) + leanDir * st.tilt).Unit
		local topPos = basePos + upDir * (stemH * STUDS)
		local midPos = (basePos + topPos) / 2
		local ref = if math.abs(upDir.Y) < 0.99 then Vector3.new(0, 1, 0) else Vector3.new(1, 0, 0)
		local right = upDir:Cross(ref).Unit
		local back = right:Cross(upDir).Unit
		local stemCf = CFrame.fromMatrix(midPos, right, upDir, back)

		makeCylinder(
			cluster,
			"Pseudostem_" .. tostring(sIdx),
			stemH * STUDS,
			st.d * scale * STUDS,
			stemCf,
			PALETTE_EXTRA.BananaStem,
			SchoolPalette.Materials.Grass,
			sIdx == 1
		)

		-- 6 wide curved drooping green banana leaf blades radiating from stem crown
		local leafCount = 6
		for l = 1, leafCount do
			local leafYaw = st.yaw + (l - 1) * (math.pi * 2 / leafCount) + (sIdx * 0.4)
			local lDir = Vector3.new(math.cos(leafYaw), 0, math.sin(leafYaw))
			local risePitch = if l % 2 == 0 then 0.52 else 0.28
			local innerLen = (0.95 + (l % 2) * 0.22) * scale * STUDS
			local outerLen = (0.85 + ((l + 1) % 2) * 0.18) * scale * STUDS
			local bladeW = 0.44 * scale * STUDS

			local innerEnd = topPos
				+ (lDir * math.cos(risePitch) + Vector3.new(0, math.sin(risePitch), 0))
					* innerLen
			local innerMid = (topPos + innerEnd) / 2
			local leafCol = if l % 2 == 0
				then SchoolPalette.Surroundings.BananaLeafGreen
				else PALETTE_EXTRA.FoliageLight

			MapUtils.makePart(
				cluster,
				"LeafInner_" .. tostring(sIdx) .. "_" .. tostring(l),
				Vector3.new(bladeW, 0.045 * STUDS, innerLen),
				CFrame.lookAt(innerMid, innerEnd),
				leafCol,
				SchoolPalette.Materials.Grass,
				false
			)
			-- Bright pale midrib along inner leaf
			MapUtils.makePart(
				cluster,
				"Midrib_" .. tostring(sIdx) .. "_" .. tostring(l),
				Vector3.new(0.055 * scale * STUDS, 0.06 * STUDS, innerLen * 0.96),
				CFrame.lookAt(innerMid, innerEnd),
				PALETTE_EXTRA.BananaMidrib,
				Enum.Material.SmoothPlastic,
				false
			)

			-- Outer drooping banana leaf tip
			local droopPitch = -0.58
			local outerEnd = innerEnd
				+ (lDir * math.cos(droopPitch) + Vector3.new(0, math.sin(droopPitch), 0))
					* outerLen
			local outerMid = (innerEnd + outerEnd) / 2
			MapUtils.makePart(
				cluster,
				"LeafOuter_" .. tostring(sIdx) .. "_" .. tostring(l),
				Vector3.new(bladeW * 0.86, 0.04 * STUDS, outerLen),
				CFrame.lookAt(outerMid, outerEnd),
				SchoolPalette.Surroundings.BananaLeafGreen,
				SchoolPalette.Materials.Grass,
				false
			)
		end
	end
end

local function makeOrnamentalPalm(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	heightM: number,
	yawSeed: number
): ()
	local palm = Instance.new("Model")
	palm.Name = name
	palm.Parent = parent

	-- Low circular concrete planter rim flush on courtyard
	makeCylinder(
		palm,
		"PlanterRing",
		0.18 * STUDS,
		0.56 * STUDS,
		CFrame.new(xM * STUDS, 0.09 * STUDS, zM * STUDS),
		SchoolPalette.Exterior.StairConcreteRiser,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Slender ringed palm trunk (matching 000858.png & 000905.png)
	local trunkH = heightM - 0.65
	local segs = 6
	local segH = trunkH / segs
	for i = 1, segs do
		local yBase = (i - 1) * segH
		local d = 0.16 - (i - 1) * 0.008
		makeCylinder(
			palm,
			"TrunkSeg_" .. tostring(i),
			segH * STUDS,
			d * STUDS,
			CFrame.new(xM * STUDS, (yBase + segH / 2) * STUDS, zM * STUDS),
			PALETTE_EXTRA.PalmTrunkLight,
			SchoolPalette.Materials.Wood,
			i <= 2
		)
		-- Distinct palm leaf-scar ring collar
		makeCylinder(
			palm,
			"Ring_" .. tostring(i),
			0.035 * STUDS,
			(d + 0.018) * STUDS,
			CFrame.new(xM * STUDS, (yBase + segH) * STUDS, zM * STUDS),
			PALETTE_EXTRA.PalmRingDark,
			SchoolPalette.Materials.Wood,
			false
		)
	end

	-- Smooth green crownshaft
	makeCylinder(
		palm,
		"Crownshaft",
		0.65 * STUDS,
		0.13 * STUDS,
		CFrame.new(xM * STUDS, (trunkH + 0.325) * STUDS, zM * STUDS),
		PALETTE_EXTRA.PalmCrownGreen,
		Enum.Material.SmoothPlastic,
		false
	)

	-- 9 graceful slender radiating palm fronds
	local crownPos = Vector3.new(xM * STUDS, (trunkH + 0.62) * STUDS, zM * STUDS)
	local frondCount = 9
	for f = 1, frondCount do
		local yaw = yawSeed + (f - 1) * (math.pi * 2 / frondCount)
		local dir = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
		local pitchUp = if f % 3 == 0 then 0.72 elseif f % 2 == 0 then 0.48 else 0.24
		local innerLen = 1.05 * STUDS
		local outerLen = 0.95 * STUDS
		local col = if f % 2 == 0
			then SchoolPalette.Surroundings.BananaLeafGreen
			else PALETTE_EXTRA.FoliageLight

		local innerEnd = crownPos
			+ (dir * math.cos(pitchUp) + Vector3.new(0, math.sin(pitchUp), 0)) * innerLen
		local innerMid = (crownPos + innerEnd) / 2
		MapUtils.makePart(
			palm,
			"FrondInner_" .. tostring(f),
			Vector3.new(0.28 * STUDS, 0.04 * STUDS, innerLen),
			CFrame.lookAt(innerMid, innerEnd),
			col,
			SchoolPalette.Materials.Grass,
			false
		)

		local droop = -0.32
		local outerEnd = innerEnd
			+ (dir * math.cos(droop) + Vector3.new(0, math.sin(droop), 0)) * outerLen
		local outerMid = (innerEnd + outerEnd) / 2
		MapUtils.makePart(
			palm,
			"FrondOuter_" .. tostring(f),
			Vector3.new(0.20 * STUDS, 0.035 * STUDS, outerLen),
			CFrame.lookAt(outerMid, outerEnd),
			SchoolPalette.Surroundings.CoconutFrond,
			SchoolPalette.Materials.Grass,
			false
		)
	end
end

local function makeShadeTree(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	scale: number,
	leanYaw: number
): ()
	local tree = Instance.new("Model")
	tree.Name = name
	tree.Parent = parent

	local leanDir = Vector3.new(math.cos(leanYaw), 0, math.sin(leanYaw))
	local trunkH = 2.6 * scale
	local basePos = Vector3.new(xM * STUDS, 0, zM * STUDS)
	local upDir = (Vector3.new(0, 1, 0) + leanDir * 0.14).Unit
	local topPos = basePos + upDir * (trunkH * STUDS)
	local midPos = (basePos + topPos) / 2
	local ref = if math.abs(upDir.Y) < 0.99 then Vector3.new(0, 1, 0) else Vector3.new(1, 0, 0)
	local right = upDir:Cross(ref).Unit
	local back = right:Cross(upDir).Unit

	makeCylinder(
		tree,
		"Trunk",
		trunkH * STUDS,
		0.34 * scale * STUDS,
		CFrame.fromMatrix(midPos, right, upDir, back),
		SchoolPalette.Courtyard.TreeTrunk,
		SchoolPalette.Materials.Wood,
		true
	)

	-- Spreading tropical leafy canopy domes
	local blobs = {
		{ ox = 0.0, oy = 1.15, oz = 0.0, d = 2.75, col = SchoolPalette.Courtyard.TreeFoliage },
		{ ox = 1.05, oy = 0.85, oz = 0.55, d = 2.15, col = PALETTE_EXTRA.FoliageLight },
		{ ox = -0.95, oy = 0.90, oz = 0.45, d = 2.10, col = PALETTE_EXTRA.FoliageDark },
		{ ox = 0.25, oy = 0.80, oz = -1.05, d = 2.05, col = SchoolPalette.Courtyard.TreeFoliage },
		{ ox = -0.45, oy = 1.65, oz = -0.35, d = 1.85, col = PALETTE_EXTRA.FoliageLight },
		{ ox = 0.65, oy = 1.50, oz = 0.25, d = 1.70, col = PALETTE_EXTRA.FoliageDark },
	}
	for i, b in ipairs(blobs) do
		local pos = topPos
			+ Vector3.new(b.ox * scale * STUDS, b.oy * scale * STUDS, b.oz * scale * STUDS)
		makeBall(
			tree,
			"Canopy_" .. tostring(i),
			b.d * scale * STUDS,
			CFrame.new(pos),
			b.col,
			SchoolPalette.Materials.Grass,
			false
		)
	end
end

local function buildBaseGround(parent: Folder): ()
	local folder = MapUtils.ensureFolder(parent, "BaseGround")
	-- Top strictly at y = -0.05m so courtyard (0.0m) & road (0.02m) sit cleanly above
	MapUtils.makeBoxM(
		folder,
		"VillageGrassBase",
		-80,
		-80,
		80,
		80,
		-1.25,
		1.20,
		PALETTE_EXTRA.BaseGrass,
		SchoolPalette.Materials.Grass,
		true
	)
end

local function buildRoadSign(parent: Instance, xM: number, zM: number): ()
	local sign = Instance.new("Model")
	sign.Name = "RuralRoadSign"
	sign.Parent = parent

	makeCylinder(
		sign,
		"Pole",
		2.8 * STUDS,
		0.08 * STUDS,
		CFrame.new(xM * STUDS, 1.4 * STUDS, zM * STUDS),
		SchoolPalette.Mushola.TowerSteel,
		Enum.Material.Metal,
		true
	)
	MapUtils.makePart(
		sign,
		"Frame",
		Vector3.new(0.08 * STUDS, 0.72 * STUDS, 1.68 * STUDS),
		CFrame.new((xM - 0.04) * STUDS, 2.55 * STUDS, zM * STUDS),
		SchoolPalette.Exterior.SignBackground,
		Enum.Material.SmoothPlastic,
		false
	)
	MapUtils.makeSign(
		sign,
		"Board",
		Vector3.new(0.05 * STUDS, 0.62 * STUDS, 1.56 * STUDS),
		CFrame.new((xM - 0.075) * STUDS, 2.55 * STUDS, zM * STUDS),
		PALETTE_EXTRA.SignBlue,
		SchoolPalette.Exterior.SignBackground,
		"DUSUN CIMPON\nTIRTOSARI - KRETEK",
		Enum.NormalId.Left,
		Enum.Font.GothamBold
	)
end

local function buildUtilityPole(
	parent: Instance,
	name: string,
	poleX: number,
	poleZ: number,
	heightM: number,
	isRustySteel: boolean,
	withCrossarm: boolean
): ()
	local poleModel = Instance.new("Model")
	poleModel.Name = name
	poleModel.Parent = parent

	local shaftCol = if isRustySteel
		then SchoolPalette.Surroundings.RustyPole
		else PALETTE_EXTRA.UtilityPole
	local shaftMat = if isRustySteel
		then Enum.Material.CorrodedMetal
		else SchoolPalette.Materials.Plinth
	local diam = if isRustySteel then 0.16 else 0.22

	-- Concrete collar base
	MapUtils.makeBoxM(
		poleModel,
		"Base",
		poleX - 0.14,
		poleZ - 0.14,
		poleX + 0.14,
		poleZ + 0.14,
		-0.05,
		0.36,
		SchoolPalette.Exterior.StairConcreteRiser,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- Main shaft
	makeCylinder(
		poleModel,
		"Shaft",
		heightM * STUDS,
		diam * STUDS,
		CFrame.new(poleX * STUDS, (heightM / 2) * STUDS, poleZ * STUDS),
		shaftCol,
		shaftMat,
		true
	)

	-- Iconic white band accents on rusty rural poles (matching 000816.png & 000914.png)
	if isRustySteel then
		for idx, bandY in ipairs({ 1.45, 1.85 }) do
			makeCylinder(
				poleModel,
				"WhiteBand_" .. tostring(idx),
				0.24 * STUDS,
				(diam + 0.012) * STUDS,
				CFrame.new(poleX * STUDS, bandY * STUDS, poleZ * STUDS),
				PALETTE_EXTRA.PoleBandWhite,
				Enum.Material.SmoothPlastic,
				false
			)
		end
	end

	local topY = heightM - 0.5
	if withCrossarm then
		MapUtils.makeBoxM(
			poleModel,
			"Crossarm",
			poleX - 0.72,
			poleZ - 0.055,
			poleX + 0.72,
			poleZ + 0.055,
			topY - 0.10,
			0.11,
			SchoolPalette.Mushola.TowerSteel,
			Enum.Material.Metal,
			false
		)
		for j, ox in ipairs({ -0.58, 0, 0.58 }) do
			makeCylinder(
				poleModel,
				"Insulator_" .. tostring(j),
				0.16 * STUDS,
				0.08 * STUDS,
				CFrame.new((poleX + ox) * STUDS, (topY + 0.10) * STUDS, poleZ * STUDS),
				PALETTE_EXTRA.InsulatorWhite,
				Enum.Material.SmoothPlastic,
				false
			)
		end
	else
		-- Simple side bracket insulator for slender roadside cable pole
		MapUtils.makeBoxM(
			poleModel,
			"TopBracket",
			poleX - 0.24,
			poleZ - 0.05,
			poleX + 0.24,
			poleZ + 0.05,
			topY - 0.06,
			0.08,
			SchoolPalette.Mushola.TowerSteel,
			Enum.Material.Metal,
			false
		)
	end
end

local function buildFrontRoad(parent: Folder): ()
	local folder = MapUtils.ensureFolder(parent, "JalanDepan")

	-- Compacted gravel/dirt shoulders flanking the asphalt
	MapUtils.makeBoxM(
		folder,
		"ShoulderWest",
		-0.25,
		-70,
		0.43,
		70,
		-0.095,
		0.10,
		PALETTE_EXTRA.RoadShoulder,
		SchoolPalette.Materials.Earth,
		true
	)
	-- East shoulder split cleanly around Gang Timur (z = 21.5 .. 24.5)
	MapUtils.makeBoxM(
		folder,
		"ShoulderEastNorth",
		4.15,
		-70,
		5.05,
		21.5,
		-0.095,
		0.10,
		PALETTE_EXTRA.RoadShoulder,
		SchoolPalette.Materials.Earth,
		true
	)
	MapUtils.makeBoxM(
		folder,
		"ShoulderEastSouth",
		4.15,
		24.5,
		5.05,
		70,
		-0.095,
		0.10,
		PALETTE_EXTRA.RoadShoulder,
		SchoolPalette.Materials.Earth,
		true
	)

	-- Main north-south asphalt road: x = 0.43 .. 4.15, z = -70 .. 70, top strictly at y = 0.02
	MapUtils.makeBoxM(
		folder,
		"AsphaltRoad",
		0.43,
		-70,
		4.15,
		70,
		-0.10,
		0.12,
		SchoolPalette.Surroundings.RoadAsphalt,
		SchoolPalette.Materials.Asphalt,
		true
	)

	-- East side alley (Gang Timur) branching east at z = 21.5 .. 24.5, x = 4.15 .. 35.0 (000758.png)
	local alleyFolder = MapUtils.ensureFolder(folder, "GangTimur")
	MapUtils.makeBoxM(
		alleyFolder,
		"AlleySurface",
		4.15,
		21.5,
		35.0,
		24.5,
		-0.10,
		0.115,
		PALETTE_EXTRA.AlleySurface,
		SchoolPalette.Materials.Asphalt,
		true
	)
	MapUtils.makeBoxM(
		alleyFolder,
		"AlleyVergeNorth",
		4.15,
		21.1,
		35.0,
		21.5,
		-0.095,
		0.10,
		PALETTE_EXTRA.RoadShoulder,
		SchoolPalette.Materials.Earth,
		true
	)
	MapUtils.makeBoxM(
		alleyFolder,
		"AlleyVergeSouth",
		4.15,
		24.5,
		35.0,
		24.9,
		-0.095,
		0.10,
		PALETTE_EXTRA.RoadShoulder,
		SchoolPalette.Materials.Earth,
		true
	)
	-- Low concrete culvert edge lips at the alley junction (visible in 000758 & 000809)
	MapUtils.makeBoxM(
		alleyFolder,
		"JunctionCulvertN",
		4.20,
		21.15,
		4.78,
		21.42,
		-0.05,
		0.22,
		SchoolPalette.Exterior.StairConcreteRiser,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		alleyFolder,
		"JunctionCulvertS",
		4.20,
		24.58,
		4.78,
		24.85,
		-0.05,
		0.22,
		SchoolPalette.Exterior.StairConcreteRiser,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Subtle dashed white center line
	local centerX = (0.43 + 4.15) / 2
	local dashesFolder = MapUtils.ensureFolder(folder, "CenterLineDashes")
	local z = -67.5
	local dashIdx = 1
	while z < 66.5 do
		MapUtils.makeBoxM(
			dashesFolder,
			"Dash_" .. tostring(dashIdx),
			centerX - 0.05,
			z,
			centerX + 0.05,
			z + 2.1,
			0.021,
			0.012,
			SchoolPalette.Surroundings.RoadMarkingWhite,
			Enum.Material.SmoothPlastic,
			false
		)
		z += 4.8
		dashIdx += 1
	end

	-- East roadside utility poles + crossarms + overhead power cables (clear of Gang Timur)
	local polesFolder = MapUtils.ensureFolder(folder, "UtilityPoles")
	local eastPoleX = 4.55
	local eastPoles = {
		{ z = -56.0, rusty = false },
		{ z = -40.0, rusty = true },
		{ z = -23.6, rusty = false },
		{ z = -8.2, rusty = true },
		{ z = 4.3, rusty = false },
		{ z = 20.6, rusty = true },
		{ z = 36.5, rusty = false },
		{ z = 54.0, rusty = true },
	}
	local eastHeight = 7.9
	local eastWireY = eastHeight - 0.35
	local wireOffsetsX = { -0.58, 0, 0.58 }

	for i, ep in ipairs(eastPoles) do
		buildUtilityPole(
			polesFolder,
			"EastPole_" .. tostring(i),
			eastPoleX,
			ep.z,
			eastHeight,
			ep.rusty,
			true
		)
		if i < #eastPoles then
			local nextZ = eastPoles[i + 1].z
			for j, ox in ipairs(wireOffsetsX) do
				local a = Vector3.new((eastPoleX + ox) * STUDS, eastWireY * STUDS, ep.z * STUDS)
				local b = Vector3.new((eastPoleX + ox) * STUDS, eastWireY * STUDS, nextZ * STUDS)
				makeCableSpan(
					polesFolder,
					"EastCable_" .. tostring(i) .. "_" .. tostring(j),
					a,
					b,
					1.25,
					4
				)
			end
		end
	end

	-- West roadside rusty red-white utility poles (matching 000816.png & 000914.png!)
	-- Placed right outside school wall corner (z = -23.0) & Perpustakaan fence (z = 9.8)
	local westPoleX = 0.34
	local westPoleZs = { -38.0, -23.0, 9.8, 25.5 }
	local westHeight = 7.0
	local westWireY = westHeight - 0.52

	for i, wz in ipairs(westPoleZs) do
		buildUtilityPole(
			polesFolder,
			"WestRustyPole_" .. tostring(i),
			westPoleX,
			wz,
			westHeight,
			true,
			false
		)
		if i < #westPoleZs then
			local nextZ = westPoleZs[i + 1]
			for j, ox in ipairs({ -0.14, 0.14 }) do
				local a = Vector3.new((westPoleX + ox) * STUDS, westWireY * STUDS, wz * STUDS)
				local b = Vector3.new((westPoleX + ox) * STUDS, westWireY * STUDS, nextZ * STUDS)
				makeCableSpan(
					polesFolder,
					"WestCable_" .. tostring(i) .. "_" .. tostring(j),
					a,
					b,
					1.35,
					4
				)
			end
		end
	end

	-- Rural Bantul road signboard (gate-edge traffic cone is built in PropBuilder)
	buildRoadSign(folder, 4.72, -23.4)
end

local function buildSawahBarat(parent: Folder): ()
	local folder = MapUtils.ensureFolder(parent, "SawahBarat")

	-- Narrow back dirt walkway between school back wall (x = -19.57) and sawah edge
	MapUtils.makeBoxM(
		folder,
		"BackDirtPath",
		-20.95,
		-32,
		-19.55,
		26,
		-0.08,
		0.09,
		PALETTE_EXTRA.DirtPath,
		SchoolPalette.Materials.Earth,
		true
	)

	-- Terraced paddy grid: x = -55 .. -20.85, z = -45 .. 45
	local cols = { -55.0, -46.5, -38.0, -29.5, -20.85 }
	local rows = { -45.0, -30.0, -15.0, 0.0, 15.0, 30.0, 45.0 }
	local bundWidth = 0.42
	local colors = {
		SchoolPalette.Surroundings.SawahGreenYoung,
		SchoolPalette.Surroundings.SawahGreenDeep,
		SchoolPalette.Surroundings.SawahEarthBrown,
	}

	local plotIdx = 1
	for c = 1, #cols - 1 do
		for r = 1, #rows - 1 do
			local x1, x2 = cols[c], cols[c + 1]
			local z1, z2 = rows[r], rows[r + 1]
			local plotTopY = 0.04 + (c - 1) * 0.035 + ((r % 2) * 0.02)
			local colorIndex = ((c * 2 + r) % 3) + 1
			local plotColor = colors[colorIndex]
			local isMuddy = colorIndex == 3
			local mat = if isMuddy
				then SchoolPalette.Materials.Earth
				else SchoolPalette.Materials.Grass

			MapUtils.makeBoxM(
				folder,
				"PaddyPlot_" .. tostring(plotIdx),
				x1 + bundWidth / 2,
				z1 + bundWidth / 2,
				x2 - bundWidth / 2,
				z2 - bundWidth / 2,
				-0.12,
				plotTopY + 0.12,
				plotColor,
				mat,
				true
			)

			if isMuddy then
				MapUtils.makeBoxM(
					folder,
					"PaddyWater_" .. tostring(plotIdx),
					x1 + bundWidth / 2 + 0.25,
					z1 + bundWidth / 2 + 0.25,
					x2 - bundWidth / 2 - 0.25,
					z2 - bundWidth / 2 - 0.25,
					plotTopY + 0.005,
					0.02,
					PALETTE_EXTRA.PaddyWaterSheen,
					Enum.Material.Glass,
					false,
					0.55
				)
			elseif c == #cols - 1 and r >= 2 and r <= 5 then
				local stripColor = if colorIndex == 1
					then SchoolPalette.Surroundings.SawahGreenDeep
					else SchoolPalette.Surroundings.SawahGreenYoung
				for s = 1, 3 do
					local sz = z1 + (z2 - z1) * (s / 4)
					MapUtils.makeBoxM(
						folder,
						"PaddyRow_" .. tostring(plotIdx) .. "_" .. tostring(s),
						x1 + 0.6,
						sz - 0.32,
						x2 - 0.6,
						sz + 0.32,
						plotTopY,
						0.12,
						stripColor,
						SchoolPalette.Materials.Grass,
						false
					)
				end
			end

			plotIdx += 1
		end
	end

	for i, bx in ipairs(cols) do
		MapUtils.makeBoxM(
			folder,
			"BundNS_" .. tostring(i),
			bx - bundWidth / 2,
			-45.2,
			bx + bundWidth / 2,
			45.2,
			-0.08,
			0.34,
			PALETTE_EXTRA.BundEarth,
			SchoolPalette.Materials.Earth,
			true
		)
	end
	for i, bz in ipairs(rows) do
		MapUtils.makeBoxM(
			folder,
			"BundEW_" .. tostring(i),
			-55.2,
			bz - bundWidth / 2,
			-20.65,
			bz + bundWidth / 2,
			-0.08,
			0.34,
			PALETTE_EXTRA.BundEarth,
			SchoolPalette.Materials.Earth,
			true
		)
	end
end

local function buildVillageHouse(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorElev: number,
	wallHeight: number,
	frontFacingWest: boolean,
	wallColor: Color3,
	withFence: boolean
): ()
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local verandaDepth = 1.45
	local bodyX1 = if frontFacingWest then x1 + verandaDepth else x1
	local bodyX2 = if frontFacingWest then x2 else x2 - verandaDepth
	local frontX = if frontFacingWest then bodyX1 else bodyX2
	local verandaEdgeX = if frontFacingWest then x1 else x2
	local faceSign = if frontFacingWest then -1 else 1
	local midZ = (z1 + z2) / 2
	local roofEaveY = floorElev + wallHeight
	local roofPitch = 1.75

	MapUtils.makeBoxM(
		model,
		"Plinth",
		x1,
		z1,
		x2,
		z2,
		-0.08,
		floorElev + 0.08,
		PALETTE_EXTRA.HousePlinth,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"Body",
		bodyX1,
		z1,
		bodyX2,
		z2,
		floorElev,
		wallHeight,
		wallColor,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		model,
		"BaseSkirt",
		bodyX1 - 0.03,
		z1 - 0.03,
		bodyX2 + 0.03,
		z2 + 0.03,
		floorElev,
		0.45,
		SchoolPalette.Exterior.StairConcreteRiser,
		SchoolPalette.Materials.Plinth,
		false
	)

	local colCount = 3
	for i = 0, colCount - 1 do
		local cz = z1 + 0.45 + (z2 - z1 - 0.9) * (i / (colCount - 1))
		MapUtils.makeBoxM(
			model,
			"VerandaCol_" .. tostring(i + 1),
			verandaEdgeX - 0.14,
			cz - 0.14,
			verandaEdgeX + 0.14,
			cz + 0.14,
			floorElev,
			wallHeight - 0.15,
			PALETTE_EXTRA.HouseWallWhite,
			SchoolPalette.Materials.Wall,
			true
		)
	end
	MapUtils.makeBoxM(
		model,
		"VerandaBeam",
		verandaEdgeX - 0.16,
		z1,
		verandaEdgeX + 0.16,
		z2,
		roofEaveY - 0.25,
		0.25,
		PALETTE_EXTRA.HouseWallWhite,
		SchoolPalette.Materials.Wall,
		false
	)

	MapUtils.makeBoxM(
		model,
		"EntryStep",
		verandaEdgeX + faceSign * 0.25 - 0.22,
		midZ - 0.85,
		verandaEdgeX + faceSign * 0.25 + 0.22,
		midZ + 0.85,
		-0.05,
		floorElev * 0.55 + 0.05,
		SchoolPalette.Exterior.StairConcreteTread,
		SchoolPalette.Materials.Stair,
		true
	)

	local doorCf =
		CFrame.new((frontX + faceSign * 0.04) * STUDS, (floorElev + 1.05) * STUDS, midZ * STUDS)
	MapUtils.makePart(
		model,
		"FrontDoor",
		Vector3.new(0.14 * STUDS, 2.1 * STUDS, 1.05 * STUDS),
		doorCf,
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.Wood,
		false
	)
	local windowRot = if frontFacingWest then math.pi / 2 else -math.pi / 2
	if (z2 - z1) >= 6.5 then
		for _, offZ in ipairs({ -2.2, 2.2 }) do
			if midZ + offZ > z1 + 0.9 and midZ + offZ < z2 - 0.9 then
				MapUtils.makeWindow(
					model,
					"FrontWindow_" .. (if offZ < 0 then "N" else "S"),
					CFrame.new(
						(frontX + faceSign * 0.05) * STUDS,
						(floorElev + 1.55) * STUDS,
						(midZ + offZ) * STUDS
					) * CFrame.Angles(0, windowRot, 0),
					1.5,
					1.2
				)
			end
		end
	end

	MapUtils.makeGableRoof(
		model,
		"Roof",
		x1,
		z1,
		x2,
		z2,
		roofEaveY,
		roofPitch,
		0.55,
		true,
		SchoolPalette.Surroundings.HouseRoofTerracotta,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)
	makeGableInfill(
		model,
		"GableWall",
		x1,
		z1,
		x2,
		z2,
		roofEaveY,
		roofPitch,
		true,
		wallColor,
		SchoolPalette.Materials.Wall
	)

	if withFence then
		local fenceX = verandaEdgeX + faceSign * 0.45
		local openingHalf = 1.15
		if midZ - openingHalf > z1 + 0.2 then
			MapUtils.makeBoxM(
				model,
				"YardFenceNorth",
				fenceX - 0.1,
				z1,
				fenceX + 0.1,
				midZ - openingHalf,
				-0.05,
				0.95,
				PALETTE_EXTRA.FenceCream,
				SchoolPalette.Materials.Wall,
				true
			)
		end
		if z2 > midZ + openingHalf + 0.2 then
			MapUtils.makeBoxM(
				model,
				"YardFenceSouth",
				fenceX - 0.1,
				midZ + openingHalf,
				fenceX + 0.1,
				z2,
				-0.05,
				0.95,
				PALETTE_EXTRA.FenceCream,
				SchoolPalette.Materials.Wall,
				true
			)
		end
		for _, pz in ipairs({ midZ - openingHalf, midZ + openingHalf }) do
			MapUtils.makeBoxM(
				model,
				"FencePillar",
				fenceX - 0.18,
				pz - 0.18,
				fenceX + 0.18,
				pz + 0.18,
				-0.05,
				1.25,
				PALETTE_EXTRA.HouseWallWhite,
				SchoolPalette.Materials.Wall,
				true
			)
		end
	end
end

-- Block 1 (South-East, 000758.png): Open grassy & dry straw empty lot + wild bushes (NO solid house!)
local function buildLahanKosongSelatan(
	parent: Instance,
	x1: number,
	z1: number,
	x2: number,
	_z2: number
): ()
	local model = Instance.new("Model")
	model.Name = "LahanKosongSelatan"
	model.Parent = parent

	-- Keep Gang Timur (z = 21.5 .. 24.5) strictly clear; main open lot occupies z = z1 .. 21.1
	local lotZ1 = math.max(13.4, z1)
	local lotZ2 = 21.1
	local lotX1 = math.max(4.55, x1)
	local lotX2 = math.max(15.6, x2)

	-- Base lush wild grass turf
	MapUtils.makeBoxM(
		model,
		"OvergrownGrassBase",
		lotX1,
		lotZ1,
		lotX2,
		lotZ2,
		-0.06,
		0.11,
		SchoolPalette.Surroundings.SawahGreenDeep,
		SchoolPalette.Materials.Grass,
		true
	)

	-- Uneven green grass mounds & dry straw hay patches (matching 000758.png foreground)
	local strawPatches = {
		{
			x1 = 4.7,
			z1 = 16.2,
			x2 = 8.4,
			z2 = 20.6,
			h = 0.09,
			col = SchoolPalette.Surroundings.DryStraw,
		},
		{
			x1 = 5.4,
			z1 = 14.3,
			x2 = 9.2,
			z2 = 16.9,
			h = 0.08,
			col = SchoolPalette.Surroundings.DryStraw,
		},
		{
			x1 = 8.2,
			z1 = 17.6,
			x2 = 11.4,
			z2 = 20.8,
			h = 0.10,
			col = SchoolPalette.Surroundings.DryStraw,
		},
		{
			x1 = 7.4,
			z1 = 14.0,
			x2 = 13.8,
			z2 = 17.8,
			h = 0.13,
			col = SchoolPalette.Surroundings.SawahGreenYoung,
		},
		{
			x1 = 10.6,
			z1 = 17.2,
			x2 = 15.4,
			z2 = 20.9,
			h = 0.14,
			col = SchoolPalette.Surroundings.SawahGreenDeep,
		},
	}
	for i, sp in ipairs(strawPatches) do
		local isStraw = sp.col == SchoolPalette.Surroundings.DryStraw
		MapUtils.makeBoxM(
			model,
			(if isStraw then "DryStraw_" else "GrassPatch_") .. tostring(i),
			sp.x1,
			sp.z1,
			sp.x2,
			sp.z2,
			0.02,
			sp.h,
			sp.col,
			if isStraw then SchoolPalette.Materials.Earth else SchoolPalette.Materials.Grass,
			false
		)
	end

	-- Scattered dry straw clumps near the roadside edge
	local strawClumps = {
		{ x = 5.3, z = 19.6, d = 0.85 },
		{ x = 6.5, z = 18.4, d = 0.95 },
		{ x = 7.8, z = 19.9, d = 0.78 },
		{ x = 6.2, z = 16.0, d = 0.72 },
		{ x = 9.4, z = 19.1, d = 0.88 },
	}
	for i, cl in ipairs(strawClumps) do
		makeBall(
			model,
			"StrawClump_" .. tostring(i),
			cl.d * STUDS,
			CFrame.new(cl.x * STUDS, 0.12 * STUDS, cl.z * STUDS),
			SchoolPalette.Surroundings.DryStraw,
			SchoolPalette.Materials.Grass,
			false
		)
	end

	-- Wild irregular shrubs across the overgrown plot
	local wildShrubs = {
		{ x = 8.4, z = 15.2, d = 1.35, col = SchoolPalette.Surroundings.SawahGreenDeep },
		{ x = 9.6, z = 17.2, d = 1.50, col = PALETTE_EXTRA.FoliageDark },
		{ x = 11.4, z = 15.0, d = 1.65, col = SchoolPalette.Courtyard.TreeFoliage },
		{ x = 13.4, z = 17.6, d = 1.80, col = PALETTE_EXTRA.FoliageDark },
		{ x = 14.5, z = 19.6, d = 1.55, col = SchoolPalette.Surroundings.SawahGreenDeep },
		{ x = 7.2, z = 20.3, d = 0.95, col = PALETTE_EXTRA.FoliageLight },
	}
	for i, sh in ipairs(wildShrubs) do
		makeBall(
			model,
			"WildBush_" .. tostring(i),
			sh.d * STUDS,
			CFrame.new(sh.x * STUDS, (sh.d * 0.30) * STUDS, sh.z * STUDS),
			sh.col,
			SchoolPalette.Materials.Grass,
			false
		)
	end

	-- Low weathered concrete corner wall marking the north boundary with seberang_kanopi_galvalum
	MapUtils.makeBoxM(
		model,
		"NorthLotBoundaryWall",
		4.85,
		13.28,
		11.6,
		13.48,
		-0.05,
		1.05,
		SchoolPalette.Exterior.WeatheredWallGrey,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Narrow grass strip south of Gang Timur before Masjid Darussalam
	MapUtils.makeBoxM(
		model,
		"SouthAlleyGrassStrip",
		4.85,
		24.9,
		14.8,
		25.75,
		-0.06,
		0.10,
		SchoolPalette.Surroundings.SawahGreenDeep,
		SchoolPalette.Materials.Grass,
		true
	)
end

-- Block 2 (East, opposite Library — 000816 & 000822): Grey fence + tall galvalum carport canopy + bamboo fence + motorbike
local function buildKanopiGalvalumHouse(
	parent: Instance,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorElev: number,
	wallHeight: number
): ()
	local model = Instance.new("Model")
	model.Name = "SeberangKanopiGalvalum"
	model.Parent = parent

	local fenceX = x1 + 0.08
	local canopyX1 = x1 + 0.02
	local canopyX2 = x1 + 4.95
	local canopyZ1 = z1 + 0.45
	local canopyZ2 = z2 - 0.35
	local houseX1 = canopyX2 - 0.25
	local houseX2 = math.max(x2 + 0.6, houseX1 + 4.5)

	-- Compacted yard floor under carport
	MapUtils.makeBoxM(
		model,
		"CarportYardFloor",
		fenceX + 0.08,
		z1,
		houseX1 + 0.1,
		z2,
		-0.06,
		0.12,
		PALETTE_EXTRA.DirtYardLight,
		SchoolPalette.Materials.Earth,
		true
	)

	-- Grey concrete perimeter wall along west road edge with dark grey pilasters (000816 & 000822)
	MapUtils.makeBoxM(
		model,
		"GreyWallPlinth",
		fenceX - 0.11,
		z1,
		fenceX + 0.11,
		z2,
		-0.05,
		0.30,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"GreyPerimeterWall",
		fenceX - 0.09,
		z1,
		fenceX + 0.09,
		z2,
		0.25,
		0.98,
		SchoolPalette.Surroundings.GreyFenceWall,
		SchoolPalette.Materials.Wall,
		true
	)
	local pilasterCount = 5
	for i = 0, pilasterCount - 1 do
		local pz = z1 + 0.14 + (z2 - z1 - 0.28) * (i / (pilasterCount - 1))
		MapUtils.makeBoxM(
			model,
			"DarkPilaster_" .. tostring(i + 1),
			fenceX - 0.15,
			pz - 0.14,
			fenceX + 0.15,
			pz + 0.14,
			-0.05,
			1.34,
			SchoolPalette.Exterior.StairConcreteRiser,
			SchoolPalette.Materials.Plinth,
			true
		)
	end

	-- Tall open galvalum carport canopy on slender steel posts (sloping west toward road)
	local westEaveY = 2.74
	local eastEaveY = 3.18
	local spanX = canopyX2 - canopyX1
	local spanZ = canopyZ2 - canopyZ1
	local riseY = eastEaveY - westEaveY
	local slopeLen = math.sqrt(spanX * spanX + riseY * riseY)
	local slopeAngle = math.atan2(riseY, spanX)
	local roofCenterX = (canopyX1 + canopyX2) / 2
	local roofCenterY = (westEaveY + eastEaveY) / 2
	local roofCenterZ = (canopyZ1 + canopyZ2) / 2

	MapUtils.makePart(
		model,
		"GalvalumRoofSheet",
		Vector3.new(slopeLen * STUDS, 0.07 * STUDS, spanZ * STUDS),
		CFrame.new(roofCenterX * STUDS, roofCenterY * STUDS, roofCenterZ * STUDS)
			* CFrame.Angles(0, 0, slopeAngle),
		SchoolPalette.Exterior.GalvalumSilver,
		Enum.Material.Metal,
		true
	)
	-- Corrugated steel purlin ribs under the galvalum roof
	for r = 1, 5 do
		local t = (r - 0.5) / 5
		local rx = canopyX1 + spanX * t
		local ry = westEaveY + riseY * t - 0.06
		MapUtils.makePart(
			model,
			"Purlin_" .. tostring(r),
			Vector3.new(0.06 * STUDS, 0.07 * STUDS, spanZ * STUDS),
			CFrame.new(rx * STUDS, ry * STUDS, roofCenterZ * STUDS),
			SchoolPalette.Mushola.TowerSteel,
			Enum.Material.Metal,
			false
		)
	end
	-- Slender steel carport posts (west row resting along fence, east row inside yard)
	local postZs = { canopyZ1 + 0.35, roofCenterZ, canopyZ2 - 0.35 }
	for i, pz in ipairs(postZs) do
		makeCylinder(
			model,
			"WestCanopyPost_" .. tostring(i),
			westEaveY * STUDS,
			0.075 * STUDS,
			CFrame.new((fenceX + 0.14) * STUDS, (westEaveY / 2) * STUDS, pz * STUDS),
			SchoolPalette.Mushola.TowerSteel,
			Enum.Material.Metal,
			true
		)
		makeCylinder(
			model,
			"EastCanopyPost_" .. tostring(i),
			eastEaveY * STUDS,
			0.08 * STUDS,
			CFrame.new((canopyX2 - 0.25) * STUDS, (eastEaveY / 2) * STUDS, pz * STUDS),
			SchoolPalette.Mushola.TowerSteel,
			Enum.Material.Metal,
			true
		)
	end

	-- Rustic woven bamboo fence inside the carport yard (matching 000822.png!)
	local bambooFolder = MapUtils.ensureFolder(model, "BambooFence")
	local bambooX = canopyX2 - 0.85
	local bambooZ1 = canopyZ1 + 0.5
	local bambooZ2 = canopyZ2 - 0.3
	local bambooH = 1.62
	-- Horizontal bamboo cross-rails
	for rIdx, ry in ipairs({ 0.38, 0.92, 1.46 }) do
		MapUtils.makeBoxM(
			bambooFolder,
			"RailNS_" .. tostring(rIdx),
			bambooX - 0.05,
			bambooZ1,
			bambooX + 0.05,
			bambooZ2,
			ry,
			0.07,
			PALETTE_EXTRA.BambooShade,
			SchoolPalette.Materials.Wood,
			false
		)
	end
	-- Dense vertical bamboo slats
	local slatZ = bambooZ1
	local slatIdx = 1
	while slatZ <= bambooZ2 do
		local col = if slatIdx % 2 == 0
			then SchoolPalette.Surroundings.BambooFence
			else PALETTE_EXTRA.BambooShade
		MapUtils.makeBoxM(
			bambooFolder,
			"SlatNS_" .. tostring(slatIdx),
			bambooX - 0.035,
			slatZ,
			bambooX + 0.035,
			slatZ + 0.14,
			0.04,
			bambooH + ((slatIdx % 3) * 0.04),
			col,
			SchoolPalette.Materials.WoodPlanks,
			slatIdx % 4 == 1
		)
		slatZ += 0.19
		slatIdx += 1
	end
	-- Short return bamboo fence along south edge
	MapUtils.makeBoxM(
		bambooFolder,
		"BambooSouthPanel",
		fenceX + 0.5,
		bambooZ2 - 0.05,
		bambooX,
		bambooZ2 + 0.05,
		0.04,
		1.45,
		SchoolPalette.Surroundings.BambooFence,
		SchoolPalette.Materials.WoodPlanks,
		true
	)

	-- Parked motorbike silhouette + yellow village drum under carport (000822.png)
	makeMotorbike(
		model,
		"ParkedMotorbike",
		fenceX + 2.35,
		0.06,
		z1 + 3.4,
		math.rad(68),
		SchoolPalette.Gate.WroughtIronBlack
	)
	makeCylinder(
		model,
		"YellowDrum",
		0.56 * STUDS,
		0.40 * STUDS,
		CFrame.new((fenceX + 2.8) * STUDS, 0.34 * STUDS, (z1 + 5.1) * STUDS),
		PALETTE_EXTRA.BucketYellow,
		Enum.Material.SmoothPlastic,
		false
	)

	-- Terracotta-roofed village house behind the carport
	buildVillageHouse(
		model,
		"MainHouse",
		houseX1,
		z1 + 0.15,
		houseX2,
		z2 - 0.15,
		floorElev,
		wallHeight,
		true,
		SchoolPalette.Surroundings.HouseWallCream,
		false
	)

	-- Shade tree peeking beside south-west corner of carport (visible on right of 000822.png)
	makeShadeTree(model, "CarportCornerTree", fenceX + 1.45, z2 - 0.55, 0.88, 2.2)
end

-- Block 3 (East, opposite Gate — 000830.png): White-grey fence + terracotta balusters + potted flowers on fence + white canopy
local function buildBalusterHouse(
	parent: Instance,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorElev: number,
	wallHeight: number
): ()
	local model = Instance.new("Model")
	model.Name = "SeberangRumah2"
	model.Parent = parent

	local fenceX = x1 - 0.14
	local porchX1 = fenceX + 0.12
	local houseX1 = x1 + 2.55
	local houseX2 = math.max(x2, houseX1 + 6.0)
	local gateGapZ1 = z1 + 0.45
	local gateGapZ2 = z1 + 1.95

	-- Concrete front yard / veranda floor behind baluster fence
	MapUtils.makeBoxM(
		model,
		"FrontYardFloor",
		porchX1,
		z1,
		houseX1 + 0.1,
		z2,
		-0.06,
		floorElev + 0.06,
		SchoolPalette.Mushola.WhiteCeramicFloor,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- White-grey perimeter fence with terracotta-red classic balusters (000830.png)
	local fenceFolder = MapUtils.ensureFolder(model, "BalusterFence")
	local bayEdges = { gateGapZ2, gateGapZ2 + 2.25, gateGapZ2 + 4.5, gateGapZ2 + 6.75, z2 - 0.15 }

	-- North gate pillar before opening
	MapUtils.makeBoxM(
		fenceFolder,
		"GatePillarNorth",
		fenceX - 0.17,
		z1,
		fenceX + 0.17,
		gateGapZ1,
		-0.05,
		1.42,
		PALETTE_EXTRA.HouseWallWhite,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Build continuous bays south of entry opening
	for b = 1, #bayEdges - 1 do
		local bz1 = bayEdges[b]
		local bz2 = bayEdges[b + 1]
		-- Pillar at bay start
		MapUtils.makeBoxM(
			fenceFolder,
			"FencePillar_" .. tostring(b),
			fenceX - 0.17,
			bz1 - 0.16,
			fenceX + 0.17,
			bz1 + 0.16,
			-0.05,
			1.36,
			PALETTE_EXTRA.HouseWallWhite,
			SchoolPalette.Materials.Plinth,
			true
		)
		MapUtils.makeBoxM(
			fenceFolder,
			"PillarCap_" .. tostring(b),
			fenceX - 0.21,
			bz1 - 0.20,
			fenceX + 0.21,
			bz1 + 0.20,
			1.31,
			0.10,
			SchoolPalette.Surroundings.GreyFenceWall,
			SchoolPalette.Materials.Plinth,
			false
		)

		-- Solid white-grey lower base wall & top railing beam
		MapUtils.makeBoxM(
			fenceFolder,
			"LowerWall_" .. tostring(b),
			fenceX - 0.11,
			bz1 + 0.16,
			fenceX + 0.11,
			bz2 - 0.16,
			-0.05,
			0.58,
			PALETTE_EXTRA.HouseWallWhite,
			SchoolPalette.Materials.Wall,
			true
		)
		MapUtils.makeBoxM(
			fenceFolder,
			"TopRail_" .. tostring(b),
			fenceX - 0.14,
			bz1 + 0.14,
			fenceX + 0.14,
			bz2 - 0.14,
			1.04,
			0.13,
			SchoolPalette.Surroundings.GreyFenceWall,
			SchoolPalette.Materials.Plinth,
			true
		)

		-- Terracotta-red classic turned balusters (6 per bay)
		local balCount = 6
		local span = (bz2 - 0.22) - (bz1 + 0.22)
		for k = 1, balCount do
			local balZ = (bz1 + 0.22) + span * ((k - 0.5) / balCount)
			makeCylinder(
				fenceFolder,
				"BalShaft_" .. tostring(b) .. "_" .. tostring(k),
				0.52 * STUDS,
				0.10 * STUDS,
				CFrame.new(fenceX * STUDS, 0.79 * STUDS, balZ * STUDS),
				SchoolPalette.Surroundings.TerracottaBaluster,
				SchoolPalette.Materials.Plinth,
				false
			)
			makeBall(
				fenceFolder,
				"BalBulb_" .. tostring(b) .. "_" .. tostring(k),
				0.16 * STUDS,
				CFrame.new(fenceX * STUDS, 0.74 * STUDS, balZ * STUDS),
				SchoolPalette.Surroundings.TerracottaBaluster,
				SchoolPalette.Materials.Plinth,
				false
			)
		end
	end
	-- End pillar at south edge
	local endZ = bayEdges[#bayEdges]
	MapUtils.makeBoxM(
		fenceFolder,
		"FencePillarEnd",
		fenceX - 0.17,
		endZ - 0.16,
		fenceX + 0.17,
		endZ + 0.16,
		-0.05,
		1.36,
		PALETTE_EXTRA.HouseWallWhite,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Row of 8 colorful potted plants/flowers perched right on top of the fence top rail (000830.png!)
	local potsFolder = MapUtils.ensureFolder(model, "FenceFlowerPots")
	local potSpecs = {
		{
			z = gateGapZ2 + 0.65,
			pot = PALETTE_EXTRA.PotTerracotta,
			fl = SchoolPalette.Surroundings.BougainvilleaPink,
		},
		{ z = gateGapZ2 + 1.55, pot = PALETTE_EXTRA.PotSage, fl = PALETTE_EXTRA.FlowerPurple },
		{ z = gateGapZ2 + 2.95, pot = PALETTE_EXTRA.PotCharcoal, fl = PALETTE_EXTRA.FlowerRed },
		{
			z = gateGapZ2 + 3.85,
			pot = PALETTE_EXTRA.PotTerracotta,
			fl = PALETTE_EXTRA.FlowerYellow,
		},
		{
			z = gateGapZ2 + 5.15,
			pot = PALETTE_EXTRA.PotSage,
			fl = SchoolPalette.Surroundings.BougainvilleaPink,
		},
		{ z = gateGapZ2 + 6.10, pot = PALETTE_EXTRA.PotCharcoal, fl = PALETTE_EXTRA.FlowerPurple },
		{ z = gateGapZ2 + 7.45, pot = PALETTE_EXTRA.PotTerracotta, fl = PALETTE_EXTRA.FlowerRed },
		{ z = gateGapZ2 + 8.40, pot = PALETTE_EXTRA.PotSage, fl = nil },
	}
	for i, ps in ipairs(potSpecs) do
		if ps.z < endZ - 0.2 then
			makePottedPlant(
				potsFolder,
				"FencePot_" .. tostring(i),
				fenceX,
				1.17,
				ps.z,
				ps.pot,
				ps.fl,
				1.0
			)
		end
	end

	-- Low white sloped veranda canopy extending from house to fence (000830.png)
	local canX1 = fenceX + 0.08
	local canX2 = houseX1 + 0.25
	local canW = canX2 - canX1
	local canZ1 = z1 + 0.1
	local canZ2 = z2 - 0.1
	local canWestY = 2.18
	local canEastY = 2.66
	local canRise = canEastY - canWestY
	local canSlopeLen = math.sqrt(canW * canW + canRise * canRise)
	local canAngle = math.atan2(canRise, canW)

	MapUtils.makePart(
		model,
		"WhiteVerandaCanopy",
		Vector3.new(canSlopeLen * STUDS, 0.08 * STUDS, (canZ2 - canZ1) * STUDS),
		CFrame.new(
			((canX1 + canX2) / 2) * STUDS,
			((canWestY + canEastY) / 2) * STUDS,
			((canZ1 + canZ2) / 2) * STUDS
		) * CFrame.Angles(0, 0, canAngle),
		SchoolPalette.Exterior.PvcWhite,
		Enum.Material.SmoothPlastic,
		true
	)
	-- White fascia/gutter lip along west canopy edge
	MapUtils.makeBoxM(
		model,
		"WhiteCanopyGutter",
		canX1 - 0.06,
		canZ1,
		canX1 + 0.08,
		canZ2,
		canWestY - 0.10,
		0.14,
		SchoolPalette.Exterior.PvcWhite,
		Enum.Material.SmoothPlastic,
		false
	)
	-- Slender white veranda support posts
	for i, pz in ipairs({ z1 + 0.4, z1 + 3.8, z1 + 7.2, z2 - 0.4 }) do
		MapUtils.makeBoxM(
			model,
			"CanopyPost_" .. tostring(i),
			canX1 + 0.12,
			pz - 0.05,
			canX1 + 0.22,
			pz + 0.05,
			floorElev,
			canWestY - floorElev,
			SchoolPalette.Exterior.PvcWhite,
			Enum.Material.Metal,
			false
		)
	end

	-- Village house behind white canopy
	buildVillageHouse(
		model,
		"MainHouse",
		houseX1,
		z1 + 0.1,
		houseX2,
		z2 - 0.1,
		floorElev,
		wallHeight - 0.2,
		true,
		PALETTE_EXTRA.HouseWallWhite,
		false
	)
end

-- Block 4 (East, opposite Mushola — 000921.png): Maroon folding iron doors, thick rough concrete pillars & beam, white tiled porch, bougainvillea
local function buildMaroonDoorShopHouse(
	parent: Instance,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorElev: number,
	wallHeight: number
): ()
	local model = Instance.new("Model")
	model.Name = "SeberangRumah1"
	model.Parent = parent

	local porchX1 = x1 - 0.18
	local wallX = x1 + 2.25
	local houseX2 = math.max(x2, wallX + 6.2)
	local roofEaveY = floorElev + wallHeight - 0.35

	-- White-tiled porch floor (matching 000921.png)
	MapUtils.makeBoxM(
		model,
		"PorchConcreteBase",
		porchX1,
		z1,
		houseX2,
		z2,
		-0.08,
		floorElev + 0.04,
		PALETTE_EXTRA.HousePlinth,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"WhiteTiledPorch",
		porchX1 + 0.06,
		z1 + 0.08,
		wallX + 0.1,
		z2 - 0.08,
		floorElev - 0.04,
		0.05,
		SchoolPalette.Mushola.WhiteCeramicFloor,
		SchoolPalette.Materials.Ceramic,
		true
	)
	-- Subtle tile grout grid lines across the white porch floor
	local groutZ = z1 + 1.0
	local gIdx = 1
	while groutZ < z2 - 0.5 do
		MapUtils.makeBoxM(
			model,
			"TileGrout_" .. tostring(gIdx),
			porchX1 + 0.10,
			groutZ - 0.015,
			wallX,
			groutZ + 0.015,
			floorElev + 0.011,
			0.006,
			PALETTE_EXTRA.TileGrout,
			Enum.Material.SmoothPlastic,
			false
		)
		groutZ += 0.9
		gIdx += 1
	end

	-- Main house/shop body shell behind porch
	MapUtils.makeBoxM(
		model,
		"ShopBody",
		wallX,
		z1,
		houseX2,
		z2,
		floorElev,
		wallHeight - 0.35,
		PALETTE_EXTRA.HouseWallSage,
		SchoolPalette.Materials.Wall,
		true
	)
	-- Lower tiled dado skirt along front wall piers
	MapUtils.makeBoxM(
		model,
		"FrontWallDado",
		wallX - 0.04,
		z1,
		wallX + 0.04,
		z2,
		floorElev,
		0.85,
		SchoolPalette.Surroundings.GreyFenceWall,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- Thick rough-textured concrete veranda pillars (000921.png!)
	local pillarX = porchX1 + 0.22
	local pillarCount = 5
	local beamBottomY = floorElev + 2.48
	local beamH = 0.42
	for i = 0, pillarCount - 1 do
		local pz = z1 + 0.45 + (z2 - z1 - 0.90) * (i / (pillarCount - 1))
		-- Chunky weathered concrete base plinth
		MapUtils.makeBoxM(
			model,
			"RoughPillarBase_" .. tostring(i + 1),
			pillarX - 0.23,
			pz - 0.23,
			pillarX + 0.23,
			pz + 0.23,
			-0.05,
			0.75,
			SchoolPalette.Exterior.StairConcreteRiser,
			SchoolPalette.Materials.Plinth,
			true
		)
		-- Thick rough concrete shaft
		MapUtils.makeBoxM(
			model,
			"RoughPillar_" .. tostring(i + 1),
			pillarX - 0.18,
			pz - 0.18,
			pillarX + 0.18,
			pz + 0.18,
			0.68,
			beamBottomY - 0.68,
			SchoolPalette.Surroundings.RoughConcretePillar,
			Enum.Material.Concrete,
			true
		)
	end

	-- Heavy horizontal rough concrete veranda beam spanning all pillars (000921.png!)
	MapUtils.makeBoxM(
		model,
		"HeavyConcreteBeam",
		pillarX - 0.22,
		z1 - 0.05,
		pillarX + 0.22,
		z2 + 0.05,
		beamBottomY,
		beamH,
		SchoolPalette.Surroundings.RoughConcretePillar,
		Enum.Material.Concrete,
		true
	)
	-- Corrugated veranda roof linking main roof eave down to the concrete beam
	local verW = wallX - pillarX + 0.35
	local verRise = roofEaveY - (beamBottomY + beamH)
	local verSlopeLen = math.sqrt(verW * verW + verRise * verRise)
	local verAngle = math.atan2(verRise, verW)
	MapUtils.makePart(
		model,
		"VerandaEaveRoof",
		Vector3.new(verSlopeLen * STUDS, 0.09 * STUDS, (z2 - z1 + 0.4) * STUDS),
		CFrame.new(
			((pillarX - 0.15 + wallX + 0.2) / 2) * STUDS,
			((beamBottomY + beamH + roofEaveY) / 2) * STUDS,
			((z1 + z2) / 2) * STUDS
		) * CFrame.Angles(0, 0, verAngle),
		SchoolPalette.Exterior.AsbestosGrey,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Maroon vertical folding iron doors (2 wide shop bays, 000921.png!)
	local doorsFolder = MapUtils.ensureFolder(model, "MaroonFoldingDoors")
	local doorBays = {
		{ z1 = z1 + 1.1, z2 = z1 + 4.3 },
		{ z1 = z1 + 5.1, z2 = z1 + 8.3 },
	}
	for bIdx, bay in ipairs(doorBays) do
		-- Back maroon iron sheet
		MapUtils.makeBoxM(
			doorsFolder,
			"FoldingDoorBack_" .. tostring(bIdx),
			wallX - 0.07,
			bay.z1,
			wallX + 0.02,
			bay.z2,
			floorElev,
			2.32,
			SchoolPalette.Surroundings.MaroonFoldingDoor,
			Enum.Material.Metal,
			false
		)
		-- Top & bottom iron track channels
		MapUtils.makeBoxM(
			doorsFolder,
			"TrackTop_" .. tostring(bIdx),
			wallX - 0.11,
			bay.z1 - 0.05,
			wallX + 0.03,
			bay.z2 + 0.05,
			floorElev + 2.30,
			0.09,
			PALETTE_EXTRA.MaroonGroove,
			Enum.Material.Metal,
			false
		)
		-- Vertical accordion ribs & dark grooves
		local ribZ = bay.z1 + 0.12
		local rIdx = 1
		while ribZ < bay.z2 - 0.08 do
			MapUtils.makeBoxM(
				doorsFolder,
				"Rib_" .. tostring(bIdx) .. "_" .. tostring(rIdx),
				wallX - 0.11,
				ribZ,
				wallX - 0.06,
				ribZ + 0.13,
				floorElev + 0.04,
				2.24,
				if rIdx % 2 == 0
					then SchoolPalette.Surroundings.MaroonFoldingDoor
					else PALETTE_EXTRA.MaroonGroove,
				Enum.Material.Metal,
				false
			)
			ribZ += 0.18
			rIdx += 1
		end
	end

	-- Southern residential window, wood door, porch bench & parked bicycle (visible in 000921.png)
	local southMidZ = z2 - 2.4
	MapUtils.makePart(
		model,
		"SouthHouseDoor",
		Vector3.new(0.14 * STUDS, 2.1 * STUDS, 1.0 * STUDS),
		CFrame.new((wallX - 0.04) * STUDS, (floorElev + 1.05) * STUDS, (southMidZ - 1.1) * STUDS),
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makeWindow(
		model,
		"SouthHouseWindow",
		CFrame.new((wallX - 0.05) * STUDS, (floorElev + 1.52) * STUDS, (southMidZ + 0.7) * STUDS)
			* CFrame.Angles(0, math.pi / 2, 0),
		1.55,
		1.15
	)
	-- Wooden veranda bench & bicycle resting on white tiled porch
	MapUtils.makeBoxM(
		model,
		"PorchBench",
		wallX - 0.65,
		z1 + 8.8,
		wallX - 0.12,
		z1 + 10.6,
		floorElev,
		0.46,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)
	makeBicycle(
		model,
		"PorchBicycle",
		wallX - 0.72,
		floorElev + 0.01,
		z1 + 8.5,
		math.rad(165),
		SchoolPalette.Surroundings.MaroonFoldingDoor
	)

	-- Terracotta tiled gable roof (north transverse gable bay with twin triangular attic vents, 000921.png!)
	local northBayZ2 = z1 + 7.6
	local gablePitch = 2.05
	MapUtils.makeGableRoof(
		model,
		"NorthShopRoof",
		wallX - 0.2,
		z1,
		houseX2,
		northBayZ2,
		roofEaveY,
		gablePitch,
		0.55,
		false,
		SchoolPalette.Surroundings.HouseRoofTerracotta,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)
	makeGableInfill(
		model,
		"NorthShopGableWall",
		wallX - 0.2,
		z1,
		houseX2,
		northBayZ2,
		roofEaveY,
		gablePitch,
		false,
		SchoolPalette.Surroundings.RoughConcretePillar,
		Enum.Material.Concrete
	)
	-- Twin recessed dark triangular attic vents on the west-facing gable peak (matching 000921.png)
	local northCenterZ = (z1 + northBayZ2) / 2
	for _, side in ipairs({
		{ tag = "N", dz = -0.82, dirZ = 1 },
		{ tag = "S", dz = 0.82, dirZ = -1 },
	}) do
		local vCf = CFrame.fromMatrix(
			Vector3.new(
				(wallX - 0.22) * STUDS,
				(roofEaveY + 0.76) * STUDS,
				(northCenterZ + side.dz) * STUDS
			),
			Vector3.new(side.dirZ, 0, 0),
			Vector3.new(0, 1, 0),
			Vector3.new(0, 0, side.dirZ)
		)
		makeWedge(
			model,
			"AtticVent_" .. side.tag,
			Vector3.new(0.16 * STUDS, 0.72 * STUDS, 1.15 * STUDS),
			vCf,
			PALETTE_EXTRA.VentDark,
			Enum.Material.SmoothPlastic,
			false
		)
	end

	-- Southern section terracotta gable roof
	MapUtils.makeGableRoof(
		model,
		"SouthWingRoof",
		wallX - 0.2,
		northBayZ2 - 0.1,
		houseX2,
		z2,
		roofEaveY,
		1.85,
		0.55,
		true,
		SchoolPalette.Surroundings.HouseRoofTerracotta,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)
	makeGableInfill(
		model,
		"SouthWingGableWall",
		wallX - 0.2,
		northBayZ2 - 0.1,
		houseX2,
		z2,
		roofEaveY,
		1.85,
		true,
		PALETTE_EXTRA.HouseWallSage,
		SchoolPalette.Materials.Wall
	)

	-- Pink bougainvillea flowering shrubs in pots beside the rough concrete veranda pillars (000921.png!)
	local bougSpots = {
		{ z = z1 + 1.15, s = 0.95 },
		{ z = z1 + 4.45, s = 0.90 },
		{ z = z1 + 7.75, s = 0.86 },
		{ z = z1 + 11.15, s = 0.92 },
	}
	for i, bs in ipairs(bougSpots) do
		makeBougainvilleaShrub(
			model,
			"Bougainvillea_" .. tostring(i),
			porchX1 - 0.08,
			0.0,
			bs.z,
			bs.s
		)
	end
end

local function buildSuroGarage(
	parent: Instance,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorElev: number,
	wallHeight: number
): ()
	local model = Instance.new("Model")
	model.Name = "SuroGarage"
	model.Parent = parent

	local midZ = (z1 + z2) / 2
	local roofEaveY = floorElev + wallHeight
	local wallT = 0.25

	MapUtils.makeBoxM(
		model,
		"FloorPad",
		x1 - 0.8,
		z1,
		x2,
		z2,
		-0.08,
		floorElev + 0.08,
		SchoolPalette.Courtyard.ParkingConcrete,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"BackWall",
		x2 - wallT,
		z1,
		x2,
		z2,
		floorElev,
		wallHeight,
		PALETTE_EXTRA.GarageWall,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		model,
		"NorthWall",
		x1,
		z1,
		x2,
		z1 + wallT,
		floorElev,
		wallHeight,
		PALETTE_EXTRA.GarageWall,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		model,
		"SouthWall",
		x1,
		z2 - wallT,
		x2,
		z2,
		floorElev,
		wallHeight,
		PALETTE_EXTRA.GarageWall,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		model,
		"BaseBandBack",
		x2 - wallT - 0.03,
		z1,
		x2 + 0.03,
		z2,
		floorElev,
		0.85,
		PALETTE_EXTRA.GarageBaseBand,
		SchoolPalette.Materials.Plinth,
		false
	)

	local postZs = { z1 + 0.16, midZ, z2 - 0.16 }
	for i, pz in ipairs(postZs) do
		MapUtils.makeBoxM(
			model,
			"BayPost_" .. tostring(i),
			x1 - 0.12,
			pz - 0.12,
			x1 + 0.12,
			pz + 0.12,
			floorElev,
			wallHeight,
			PALETTE_EXTRA.GarageSteel,
			Enum.Material.Metal,
			true
		)
	end
	MapUtils.makeBoxM(
		model,
		"HeaderFascia",
		x1 - 0.18,
		z1,
		x1 + 0.18,
		z2,
		roofEaveY - 0.65,
		0.65,
		PALETTE_EXTRA.GarageSteel,
		Enum.Material.Metal,
		false
	)
	MapUtils.makeBoxM(
		model,
		"Workbench",
		x2 - 1.15,
		z1 + 1.1,
		x2 - 0.35,
		z1 + 3.8,
		floorElev,
		0.88,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeGableRoof(
		model,
		"Roof",
		x1,
		z1,
		x2,
		z2,
		roofEaveY,
		1.35,
		0.55,
		true,
		PALETTE_EXTRA.GarageRoof,
		PALETTE_EXTRA.GarageSteel,
		Enum.Material.Metal
	)
	makeGableInfill(
		model,
		"GableWall",
		x1,
		z1,
		x2,
		z2,
		roofEaveY,
		1.35,
		true,
		PALETTE_EXTRA.GarageWall,
		SchoolPalette.Materials.Wall
	)
	MapUtils.makeSign(
		model,
		"GarageSign",
		Vector3.new(0.12 * STUDS, 0.72 * STUDS, 4.2 * STUDS),
		CFrame.new((x1 - 0.24) * STUDS, (roofEaveY - 0.32) * STUDS, midZ * STUDS),
		Color3.fromRGB(224, 92, 34),
		SchoolPalette.Exterior.SignBackground,
		"SURO GARAGE",
		Enum.NormalId.Left,
		Enum.Font.GothamBlack
	)
end

local function buildMasjidDarussalam(
	parent: Instance,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorElev: number,
	wallHeight: number
): ()
	local model = Instance.new("Model")
	model.Name = "MasjidDarussalam"
	model.Parent = parent

	local midX = (x1 + x2) / 2
	local midZ = (z1 + z2) / 2
	local serambiDepth = 2.0
	local hallX1 = x1 + serambiDepth
	local roofY = floorElev + wallHeight

	MapUtils.makeBoxM(
		model,
		"Podium",
		x1,
		z1,
		x2,
		z2,
		-0.08,
		floorElev + 0.08,
		PALETTE_EXTRA.MosqueWhite,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeStairs(
		model,
		"FrontStairs",
		Vector3.new(x1 - 1.1, 0, midZ),
		3.6,
		1.1,
		floorElev,
		3,
		Vector3.new(1, 0, 0)
	)
	MapUtils.makeBoxM(
		model,
		"MainHall",
		hallX1,
		z1 + 0.35,
		x2 - 0.2,
		z2 - 0.35,
		floorElev,
		wallHeight,
		PALETTE_EXTRA.MosqueWhite,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		model,
		"BaseTrim",
		hallX1 - 0.04,
		z1 + 0.31,
		x2 - 0.16,
		z2 - 0.31,
		floorElev,
		0.55,
		PALETTE_EXTRA.MosqueTrimGreen,
		SchoolPalette.Materials.Wall,
		false
	)
	for i = 0, 3 do
		local cz = z1 + 0.8 + (z2 - z1 - 1.6) * (i / 3)
		MapUtils.makeBoxM(
			model,
			"SerambiPillar_" .. tostring(i + 1),
			x1 + 0.25,
			cz - 0.18,
			x1 + 0.61,
			cz + 0.18,
			floorElev,
			wallHeight,
			PALETTE_EXTRA.MosqueTrimGreen,
			SchoolPalette.Materials.Wall,
			true
		)
	end
	MapUtils.makeBoxM(
		model,
		"RoofSlab",
		x1 - 0.2,
		z1 - 0.1,
		x2 + 0.2,
		z2 + 0.1,
		roofY,
		0.45,
		PALETTE_EXTRA.MosqueWhite,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"RoofCornice",
		x1 - 0.26,
		z1 - 0.16,
		x2 + 0.26,
		z2 + 0.16,
		roofY + 0.42,
		0.32,
		PALETTE_EXTRA.MosqueTrimGreen,
		SchoolPalette.Materials.Wall,
		false
	)
	for _, offZ in ipairs({ -2.4, 2.4 }) do
		MapUtils.makeWindow(
			model,
			"HallWindow_" .. (if offZ < 0 then "N" else "S"),
			CFrame.new((hallX1 - 0.06) * STUDS, (floorElev + 2.2) * STUDS, (midZ + offZ) * STUDS)
				* CFrame.Angles(0, math.pi / 2, 0),
			1.6,
			2.1
		)
	end
	MapUtils.makePart(
		model,
		"MainDoor",
		Vector3.new(0.16 * STUDS, 2.4 * STUDS, 1.8 * STUDS),
		CFrame.new((hallX1 - 0.05) * STUDS, (floorElev + 1.2) * STUDS, midZ * STUDS),
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.Wood,
		false
	)

	local domeX = (hallX1 + x2) / 2
	local domeBaseY = roofY + 0.72
	makeCylinder(
		model,
		"DomeDrum",
		1.15 * STUDS,
		5.2 * STUDS,
		CFrame.new(domeX * STUDS, (domeBaseY + 0.575) * STUDS, midZ * STUDS),
		PALETTE_EXTRA.MosqueWhite,
		SchoolPalette.Materials.Wall,
		false
	)
	makeCylinder(
		model,
		"DomeRing",
		0.25 * STUDS,
		5.45 * STUDS,
		CFrame.new(domeX * STUDS, (domeBaseY + 1.1) * STUDS, midZ * STUDS),
		PALETTE_EXTRA.MosqueTrimGreen,
		SchoolPalette.Materials.Wall,
		false
	)
	makeBall(
		model,
		"MainDome",
		5.1 * STUDS,
		CFrame.new(domeX * STUDS, (domeBaseY + 1.2) * STUDS, midZ * STUDS),
		SchoolPalette.Surroundings.MosqueDomeGreen,
		Enum.Material.SmoothPlastic,
		false
	)
	makeCylinder(
		model,
		"DomeFinial",
		1.5 * STUDS,
		0.14 * STUDS,
		CFrame.new(domeX * STUDS, (domeBaseY + 4.35) * STUDS, midZ * STUDS),
		PALETTE_EXTRA.MosqueFinialGold,
		Enum.Material.Metal,
		false
	)
	makeBall(
		model,
		"DomeFinialOrb",
		0.36 * STUDS,
		CFrame.new(domeX * STUDS, (domeBaseY + 3.95) * STUDS, midZ * STUDS),
		PALETTE_EXTRA.MosqueFinialGold,
		Enum.Material.Metal,
		false
	)

	local minX = x1 + 0.9
	local minZ = z1 + 0.9
	MapUtils.makeBoxM(
		model,
		"MinaretShaft",
		minX - 0.65,
		minZ - 0.65,
		minX + 0.65,
		minZ + 0.65,
		floorElev,
		10.2,
		PALETTE_EXTRA.MosqueWhite,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		model,
		"MinaretBalcony",
		minX - 0.92,
		minZ - 0.92,
		minX + 0.92,
		minZ + 0.92,
		floorElev + 8.6,
		0.38,
		PALETTE_EXTRA.MosqueTrimGreen,
		SchoolPalette.Materials.Wall,
		false
	)
	makeBall(
		model,
		"MinaretDome",
		1.45 * STUDS,
		CFrame.new(minX * STUDS, (floorElev + 10.25) * STUDS, minZ * STUDS),
		SchoolPalette.Surroundings.MosqueDomeGreen,
		Enum.Material.SmoothPlastic,
		false
	)
	makeCylinder(
		model,
		"MinaretFinial",
		1.1 * STUDS,
		0.1 * STUDS,
		CFrame.new(minX * STUDS, (floorElev + 11.4) * STUDS, minZ * STUDS),
		PALETTE_EXTRA.MosqueFinialGold,
		Enum.Material.Metal,
		false
	)
	MapUtils.makeSign(
		model,
		"MasjidSign",
		Vector3.new(0.14 * STUDS, 0.85 * STUDS, 5.2 * STUDS),
		CFrame.new((x1 - 0.30) * STUDS, (roofY + 0.3) * STUDS, midZ * STUDS),
		PALETTE_EXTRA.MosqueTrimGreen,
		SchoolPalette.Exterior.SignBackground,
		"MASJID DARUSSALAM",
		Enum.NormalId.Left,
		Enum.Font.GothamBold
	)
	MapUtils.makeBoxM(
		model,
		"NorthEntryBand",
		midX - 1.5,
		z1 - 0.05,
		midX + 1.5,
		z1 + 0.35,
		floorElev + wallHeight - 0.5,
		0.35,
		PALETTE_EXTRA.MosqueTrimGreen,
		SchoolPalette.Materials.Wall,
		false
	)
end

-- North Neighbor House outside school north wall (z < -22.7, matching 000914.png!)
local function buildNorthNeighborHouse(parent: Folder, denah: any): ()
	local model = Instance.new("Model")
	model.Name = "BangunanUtaraNeighbor"
	model.Parent = parent

	local bu = MapUtils.getZoneById(denah, "bangunan_utara")
	local x1 = if bu then bu.meters.x_min else -14.62
	local z1 = if bu then bu.meters.z_min else -29.03
	local x2 = if bu then bu.meters.x_max else -5.05
	local z2 = if bu then bu.meters.z_max else -23.66
	local floorElev = if bu and bu.floor_elevation_m then bu.floor_elevation_m else 0.20
	local wallHeight = if bu and bu.height_m then bu.height_m else 3.0

	-- Open dirt front yard outside school's north perimeter wall (z < -22.75)
	MapUtils.makeBoxM(
		model,
		"OpenDirtFrontYard",
		-15.6,
		-32.4,
		0.25,
		-22.76,
		-0.08,
		0.095,
		SchoolPalette.Surroundings.SawahEarthBrown,
		SchoolPalette.Materials.Earth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"DirtYardDustPatch",
		-5.2,
		-30.2,
		-0.1,
		-23.2,
		0.01,
		0.012,
		PALETTE_EXTRA.DirtYardLight,
		SchoolPalette.Materials.Earth,
		false
	)
	-- Low white plaster north-east boundary wall visible in background of 000914.png
	MapUtils.makeBoxM(
		model,
		"NorthYardWall",
		-6.8,
		-32.3,
		0.05,
		-32.05,
		-0.05,
		1.15,
		PALETTE_EXTRA.HouseWallWhite,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Light-blue exterior house body facing East (+X) toward the dirt yard & road
	local verandaDepth = 1.45
	local bodyX2 = x2 - verandaDepth
	local midZ = (z1 + z2) / 2
	local roofEaveY = floorElev + wallHeight

	MapUtils.makeBoxM(
		model,
		"HousePlinth",
		x1,
		z1,
		x2,
		z2,
		-0.06,
		floorElev + 0.06,
		PALETTE_EXTRA.HousePlinth,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"HouseBody",
		x1,
		z1,
		bodyX2,
		z2,
		floorElev,
		wallHeight,
		SchoolPalette.Surroundings.NeighborLightBlue,
		SchoolPalette.Materials.Wall,
		true
	)
	-- Light-blue & white veranda pillars (matching 000914.png!)
	for i = 0, 2 do
		local cz = z1 + 0.45 + (z2 - z1 - 0.90) * (i / 2)
		MapUtils.makeBoxM(
			model,
			"VerandaPillarLow_" .. tostring(i + 1),
			x2 - 0.24,
			cz - 0.14,
			x2,
			cz + 0.14,
			floorElev,
			1.05,
			SchoolPalette.Surroundings.NeighborLightBlue,
			SchoolPalette.Materials.Wall,
			true
		)
		MapUtils.makeBoxM(
			model,
			"VerandaPillarTop_" .. tostring(i + 1),
			x2 - 0.24,
			cz - 0.14,
			x2,
			cz + 0.14,
			floorElev + 1.05,
			wallHeight - 1.20,
			PALETTE_EXTRA.HouseWallWhite,
			SchoolPalette.Materials.Wall,
			true
		)
	end
	MapUtils.makeBoxM(
		model,
		"VerandaBeam",
		x2 - 0.26,
		z1,
		x2 + 0.02,
		z2,
		roofEaveY - 0.22,
		0.22,
		PALETTE_EXTRA.HouseWallWhite,
		SchoolPalette.Materials.Wall,
		false
	)

	-- Brown wooden front door & framed glass windows facing East (+X)
	MapUtils.makePart(
		model,
		"FrontWoodDoor",
		Vector3.new(0.14 * STUDS, 2.05 * STUDS, 1.02 * STUDS),
		CFrame.new((bodyX2 + 0.04) * STUDS, (floorElev + 1.025) * STUDS, midZ * STUDS),
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.Wood,
		false
	)
	for _, offZ in ipairs({ -1.65, 1.65 }) do
		MapUtils.makeWindow(
			model,
			"FrontWindow_" .. (if offZ < 0 then "N" else "S"),
			CFrame.new((bodyX2 + 0.05) * STUDS, (floorElev + 1.48) * STUDS, (midZ + offZ) * STUDS)
				* CFrame.Angles(0, -math.pi / 2, 0),
			1.25,
			1.15
		)
	end

	-- Pitched terracotta tiled roof + solid gable infills
	MapUtils.makeGableRoof(
		model,
		"HouseRoof",
		x1,
		z1,
		x2,
		z2,
		roofEaveY,
		1.65,
		0.52,
		false,
		SchoolPalette.Surroundings.HouseRoofTerracotta,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)
	makeGableInfill(
		model,
		"HouseGable",
		x1,
		z1,
		x2,
		z2,
		roofEaveY,
		1.65,
		false,
		SchoolPalette.Surroundings.NeighborLightBlue,
		SchoolPalette.Materials.Wall
	)

	-- Handcart (gerobak) covered in a bright blue tarp in the dirt yard (000914.png!)
	local cart = Instance.new("Model")
	cart.Name = "BlueTarpCart"
	cart.Parent = model

	local cartCX, cartCZ = -2.85, -24.45
	-- Wooden chassis & two wheels peeking beneath tarp
	MapUtils.makeBoxM(
		cart,
		"CartFrame",
		cartCX - 0.95,
		cartCZ - 0.55,
		cartCX + 0.95,
		cartCZ + 0.55,
		0.38,
		0.14,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)
	for _, wz in ipairs({ cartCZ - 0.62, cartCZ + 0.62 }) do
		local wheel = Instance.new("Part")
		wheel.Name = "CartWheel"
		wheel.Shape = Enum.PartType.Cylinder
		wheel.Size = Vector3.new(0.09 * STUDS, 0.56 * STUDS, 0.56 * STUDS)
		wheel.CFrame = CFrame.new(cartCX * STUDS, 0.30 * STUDS, wz * STUDS)
			* CFrame.Angles(0, math.pi / 2, 0)
		wheel.Anchored = true
		wheel.CanCollide = false
		wheel.Color = PALETTE_EXTRA.TireRubber
		wheel.Material = Enum.Material.Rubber
		wheel.Parent = cart
	end
	-- Draped bright blue tarp over cargo mound (multi-faceted fabric cover)
	MapUtils.makeBoxM(
		cart,
		"BlueTarpMain",
		cartCX - 1.05,
		cartCZ - 0.62,
		cartCX + 1.05,
		cartCZ + 0.62,
		0.32,
		0.78,
		SchoolPalette.Surroundings.BlueTarp,
		Enum.Material.Fabric,
		true
	)
	MapUtils.makePart(
		cart,
		"BlueTarpRidge",
		Vector3.new(1.85 * STUDS, 0.34 * STUDS, 1.08 * STUDS),
		CFrame.new(cartCX * STUDS, 1.22 * STUDS, cartCZ * STUDS) * CFrame.Angles(0, 0, math.rad(-4)),
		SchoolPalette.Surroundings.BlueTarp,
		Enum.Material.Fabric,
		false
	)
	MapUtils.makePart(
		cart,
		"BlueTarpFrontDrape",
		Vector3.new(0.28 * STUDS, 0.85 * STUDS, 1.28 * STUDS),
		CFrame.new((cartCX + 1.08) * STUDS, 0.64 * STUDS, cartCZ * STUDS)
			* CFrame.Angles(0, 0, math.rad(-14)),
		SchoolPalette.Surroundings.BlueTarp,
		Enum.Material.Fabric,
		false
	)
	MapUtils.makePart(
		cart,
		"BlueTarpBackDrape",
		Vector3.new(0.28 * STUDS, 0.82 * STUDS, 1.26 * STUDS),
		CFrame.new((cartCX - 1.06) * STUDS, 0.62 * STUDS, cartCZ * STUDS)
			* CFrame.Angles(0, 0, math.rad(12)),
		SchoolPalette.Surroundings.BlueTarp,
		Enum.Material.Fabric,
		false
	)

	-- Tropical shade tree & parked bicycle beside it in the dirt yard (000914.png!)
	makeShadeTree(model, "PohonTeduhUtara", -1.65, -26.35, 1.05, 0.55)
	makeBicycle(
		model,
		"SepedaTetangga",
		-0.90,
		0.02,
		-28.1,
		math.rad(118),
		SchoolPalette.Gate.WroughtIronBlack
	)
end

local function buildEastNeighborhood(parent: Folder, denah: any): ()
	local folder = MapUtils.ensureFolder(parent, "NeighborhoodEast")

	-- 1. South empty grassy/straw lot (000758.png) — NO solid house here
	local lk = MapUtils.getZoneById(denah, "lahan_kosong_selatan")
	if lk then
		buildLahanKosongSelatan(
			folder,
			lk.meters.x_min,
			lk.meters.z_min,
			lk.meters.x_max,
			lk.meters.z_max
		)
	else
		buildLahanKosongSelatan(folder, 4.3, 13.66, 14.84, 25.48)
	end

	-- 2. Grey fence + tall galvalum carport canopy + woven bamboo fence + motorbike (000816 & 000822)
	local kg = MapUtils.getZoneById(denah, "seberang_kanopi_galvalum")
	if kg then
		buildKanopiGalvalumHouse(
			folder,
			kg.meters.x_min,
			kg.meters.z_min,
			kg.meters.x_max,
			kg.meters.z_max,
			kg.floor_elevation_m or 0.15,
			kg.height_m or 3.6
		)
	else
		buildKanopiGalvalumHouse(folder, 4.73, 4.52, 13.76, 13.12, 0.15, 3.6)
	end

	-- 3. White-grey fence + terracotta balusters + 8 potted flowers + white veranda canopy (000830)
	local r2 = MapUtils.getZoneById(denah, "seberang_rumah_2")
	if r2 then
		buildBalusterHouse(
			folder,
			r2.meters.x_min,
			r2.meters.z_min,
			r2.meters.x_max,
			r2.meters.z_max,
			r2.floor_elevation_m or 0.25,
			r2.height_m or 4.0
		)
	else
		buildBalusterHouse(folder, 5.16, -7.31, 13.76, 3.98, 0.25, 4.0)
	end

	-- 4. Maroon folding iron doors + rough concrete pillars & beam + white tiled porch + bougainvillea (000921)
	local r1 = MapUtils.getZoneById(denah, "seberang_rumah_1")
	if r1 then
		buildMaroonDoorShopHouse(
			folder,
			r1.meters.x_min,
			r1.meters.z_min,
			r1.meters.x_max,
			r1.meters.z_max,
			r1.floor_elevation_m or 0.25,
			r1.height_m or 4.0
		)
	else
		buildMaroonDoorShopHouse(folder, 5.16, -22.37, 13.76, -8.39, 0.25, 4.0)
	end

	-- 5. Suro Garage (north-east workshop shell)
	local sg = MapUtils.getZoneById(denah, "suro_garage")
	if sg then
		buildSuroGarage(
			folder,
			sg.meters.x_min,
			sg.meters.z_min,
			sg.meters.x_max,
			sg.meters.z_max,
			sg.floor_elevation_m or 0.2,
			sg.height_m or 3.8
		)
	else
		buildSuroGarage(folder, 5.81, -33.12, 13.55, -24.52, 0.2, 3.8)
	end

	-- 6. Masjid Darussalam (southeast landmark with green dome & minaret)
	local md = MapUtils.getZoneById(denah, "masjid_darussalam")
	if md then
		buildMasjidDarussalam(
			folder,
			md.meters.x_min,
			md.meters.z_min,
			md.meters.x_max,
			md.meters.z_max,
			md.floor_elevation_m or 0.5,
			md.height_m or 5.0
		)
	else
		buildMasjidDarussalam(folder, 8.39, 25.81, 19.14, 35.7, 0.5, 5.0)
	end

	-- Distant skyline filler houses (strictly outside active school & east Street View plots)
	buildVillageHouse(
		folder,
		"NeighborEastNorth",
		5.9,
		-46.5,
		13.4,
		-37.0,
		0.25,
		3.6,
		true,
		SchoolPalette.Surroundings.HouseWallCream,
		false
	)
	buildVillageHouse(
		folder,
		"NeighborWestNorth",
		-15.2,
		-43.5,
		-5.4,
		-34.5,
		0.25,
		3.6,
		false,
		SchoolPalette.Surroundings.HouseWallCream,
		false
	)
	buildVillageHouse(
		folder,
		"NeighborWestSouth",
		-14.2,
		28.5,
		-4.2,
		37.8,
		0.25,
		3.7,
		false,
		PALETTE_EXTRA.HouseWallWhite,
		false
	)
end

-- Refined slender, feathery, organic Glodokan Tiang (Polyalthia longifolia) — no bulky square blocks!
local function makeGlodokanTree(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	scale: number
): ()
	local tree = Instance.new("Model")
	tree.Name = name
	tree.Parent = parent

	-- Low compact planter curb
	makeCylinder(
		tree,
		"PlanterCurb",
		0.20 * STUDS,
		0.84 * STUDS,
		CFrame.new(xM * STUDS, 0.10 * STUDS, zM * STUDS),
		SchoolPalette.Exterior.StairConcreteRiser,
		SchoolPalette.Materials.Plinth,
		true
	)
	makeCylinder(
		tree,
		"PlanterSoil",
		0.16 * STUDS,
		0.66 * STUDS,
		CFrame.new(xM * STUDS, 0.12 * STUDS, zM * STUDS),
		PALETTE_EXTRA.BundEarth,
		SchoolPalette.Materials.Earth,
		false
	)

	-- Slender vertical trunk reaching up inside the feathery foliage spire
	local trunkH = 5.4 * scale
	makeCylinder(
		tree,
		"Trunk",
		trunkH * STUDS,
		0.18 * scale * STUDS,
		CFrame.new(xM * STUDS, (trunkH / 2) * STUDS, zM * STUDS),
		SchoolPalette.Courtyard.TreeTrunk,
		SchoolPalette.Materials.Wood,
		true
	)

	-- 8 tapered slender octagonal/multi-spray leaf tiers (tall narrow cypress-like Glodokan silhouette)
	local tiers = {
		{ y = 1.75, d = 0.96, h = 0.88, col = PALETTE_EXTRA.FoliageDark, spray = 4 },
		{ y = 2.45, d = 1.06, h = 0.92, col = SchoolPalette.Courtyard.TreeFoliage, spray = 4 },
		{ y = 3.15, d = 1.02, h = 0.90, col = PALETTE_EXTRA.FoliageLight, spray = 4 },
		{ y = 3.85, d = 0.92, h = 0.88, col = SchoolPalette.Courtyard.TreeFoliage, spray = 4 },
		{ y = 4.55, d = 0.80, h = 0.84, col = PALETTE_EXTRA.FoliageDark, spray = 3 },
		{ y = 5.20, d = 0.66, h = 0.78, col = PALETTE_EXTRA.FoliageLight, spray = 3 },
		{ y = 5.82, d = 0.48, h = 0.70, col = SchoolPalette.Courtyard.TreeFoliage, spray = 3 },
		{ y = 6.38, d = 0.30, h = 0.62, col = PALETTE_EXTRA.FoliageLight, spray = 2 },
	}
	for i, tier in ipairs(tiers) do
		local cy = tier.y * scale * STUDS
		local coreD = tier.d * scale * STUDS
		-- Organic rounded tapered inner crown core
		makeBall(
			tree,
			"Core_" .. tostring(i),
			coreD,
			CFrame.new(xM * STUDS, cy, zM * STUDS),
			tier.col,
			SchoolPalette.Materials.Grass,
			false
		)
		-- Feathery downward-angled weeping leaf sprays around the tier (octagonal organic outline)
		local yawBase = i * 0.78
		for s = 1, tier.spray do
			local yaw = yawBase + (s - 1) * (math.pi * 2 / tier.spray)
			local dist = tier.d * 0.34 * scale * STUDS
			local sx = xM * STUDS + math.cos(yaw) * dist
			local sz = zM * STUDS + math.sin(yaw) * dist
			local sprayCol = if (i + s) % 2 == 0
				then PALETTE_EXTRA.FoliageLight
				else SchoolPalette.Courtyard.TreeFoliage
			MapUtils.makePart(
				tree,
				"LeafSpray_" .. tostring(i) .. "_" .. tostring(s),
				Vector3.new(
					tier.d * 0.44 * scale * STUDS,
					tier.h * 0.82 * scale * STUDS,
					tier.d * 0.24 * scale * STUDS
				),
				CFrame.new(sx, cy - 0.10 * scale * STUDS, sz) * CFrame.Angles(0, -yaw, math.rad(16)),
				sprayCol,
				SchoolPalette.Materials.Grass,
				false,
				0.08
			)
		end
	end
end

local function makeCoconutPalm(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	heightScale: number,
	leanYaw: number,
	leanAmount: number
): ()
	local palm = Instance.new("Model")
	palm.Name = name
	palm.Parent = parent

	local segments = 6
	local segLen = 1.55 * heightScale * STUDS
	local basePos = Vector3.new(xM * STUDS, 0, zM * STUDS)
	local leanDir = Vector3.new(math.cos(leanYaw), 0, math.sin(leanYaw))

	local curPos = basePos
	for i = 1, segments do
		local t = (i - 0.5) / segments
		local tilt = leanAmount * (0.4 + t * 0.9)
		local segDir = (Vector3.new(0, 1, 0) + leanDir * tilt).Unit
		local nextPos = curPos + segDir * segLen
		local mid = (curPos + nextPos) / 2
		local diam = (0.40 - (i - 1) * 0.032) * STUDS
		local up = segDir
		local ref = if math.abs(up.Y) < 0.99 then Vector3.new(0, 1, 0) else Vector3.new(1, 0, 0)
		local right = up:Cross(ref).Unit
		local back = right:Cross(up).Unit
		local cf = CFrame.fromMatrix(mid, right, up, back)

		makeCylinder(
			palm,
			"TrunkSeg_" .. tostring(i),
			segLen * 1.06,
			diam,
			cf,
			SchoolPalette.Surroundings.CoconutTrunk,
			SchoolPalette.Materials.Wood,
			i == 1
		)
		curPos = nextPos
	end

	for c = 1, 3 do
		local ang = (c - 1) * (math.pi * 2 / 3) + leanYaw
		local offset = Vector3.new(math.cos(ang), -0.35, math.sin(ang)) * (0.36 * STUDS)
		makeBall(
			palm,
			"Coconut_" .. tostring(c),
			0.32 * STUDS,
			CFrame.new(curPos + offset),
			PALETTE_EXTRA.CoconutColor,
			Enum.Material.SmoothPlastic,
			false
		)
	end

	local frondCount = 8
	for f = 1, frondCount do
		local yaw = (f - 1) * (math.pi * 2 / frondCount) + leanYaw * 0.5
		local dir = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
		local frondPitch = if f % 2 == 0 then 0.34 else 0.16
		local innerLen = 2.0 * heightScale * STUDS
		local outerLen = 1.9 * heightScale * STUDS
		local col = if f % 2 == 0
			then SchoolPalette.Surroundings.CoconutFrond
			else PALETTE_EXTRA.FoliageLight

		local innerEnd = curPos
			+ (dir * math.cos(frondPitch) + Vector3.new(0, math.sin(frondPitch), 0)) * innerLen
		local innerMid = (curPos + innerEnd) / 2
		MapUtils.makePart(
			palm,
			"FrondInner_" .. tostring(f),
			Vector3.new(0.68 * STUDS, 0.08 * STUDS, innerLen),
			CFrame.lookAt(innerMid, innerEnd),
			col,
			SchoolPalette.Materials.Grass,
			false
		)

		local droopPitch = -0.38
		local outerEnd = innerEnd
			+ (dir * math.cos(droopPitch) + Vector3.new(0, math.sin(droopPitch), 0)) * outerLen
		local outerMid = (innerEnd + outerEnd) / 2
		MapUtils.makePart(
			palm,
			"FrondOuter_" .. tostring(f),
			Vector3.new(0.46 * STUDS, 0.06 * STUDS, outerLen),
			CFrame.lookAt(outerMid, outerEnd),
			SchoolPalette.Surroundings.CoconutFrond,
			SchoolPalette.Materials.Grass,
			false
		)
	end
end

local function makeBushCluster(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	scale: number
): ()
	local bush = Instance.new("Model")
	bush.Name = name
	bush.Parent = parent

	local blobs = {
		{ ox = 0, oz = 0, d = 1.15, col = SchoolPalette.Courtyard.TreeFoliage },
		{ ox = 0.55, oz = 0.25, d = 0.85, col = PALETTE_EXTRA.FoliageLight },
		{ ox = -0.5, oz = -0.22, d = 0.92, col = PALETTE_EXTRA.FoliageDark },
	}
	for i, b in ipairs(blobs) do
		local d = b.d * scale * STUDS
		makeBall(
			bush,
			"Leaf_" .. tostring(i),
			d,
			CFrame.new((xM + b.ox * scale) * STUDS, d * 0.34, (zM + b.oz * scale) * STUDS),
			b.col,
			SchoolPalette.Materials.Grass,
			false
		)
	end
end

local function buildVegetation(parent: Folder): ()
	local folder = MapUtils.ensureFolder(parent, "Vegetation")

	-- Refined slender organic Glodokan trees inside east fence & south garden edge
	-- Strictly clear of classroom doors, stairs, planters, flagpole, podium, and Mushola canopy
	local glodokanSpots = {
		{ x = -0.95, z = -13.5, s = 0.88 },
		{ x = -0.95, z = -8.5, s = 0.92 },
		{ x = -0.95, z = -4.5, s = 0.84 },
		{ x = -0.95, z = 4.8, s = 0.88 },
		{ x = -7.45, z = 7.4, s = 0.78 },
	}
	for i, sp in ipairs(glodokanSpots) do
		makeGlodokanTree(folder, "Glodokan_" .. tostring(i), sp.x, sp.z, sp.s)
	end

	-- 2 slender ornamental palms (PalemHalaman, 000858 & 000905) inside north courtyard near east fence
	-- Strictly clear of Mushola canopy (x = -8.6..-0.35, z = -22.6..-15.2) & planters
	makeOrnamentalPalm(folder, "PalemHalaman_1", -2.15, -13.75, 4.0, 0.4)
	makeOrnamentalPalm(folder, "PalemHalaman_2", -2.15, -10.85, 3.65, 1.9)

	-- Banana tree clusters (PohonPisang, 000758 & 000809):
	-- South ditch beside parkiran_sepeda + inside lahan_kosong_selatan
	local bananaSpots = {
		-- Along south ditch next to parkiran_sepeda (z > 22.2)
		{ x = -1.8, z = 22.55, s = 0.95, yaw = 0.3 },
		{ x = -4.4, z = 22.75, s = 1.05, yaw = 1.4 },
		{ x = -7.1, z = 22.55, s = 0.98, yaw = 2.6 },
		{ x = -9.6, z = 22.85, s = 0.90, yaw = 0.9 },
		-- Inside lahan_kosong_selatan (clear of Gang Timur z = 21.5..24.5)
		{ x = 10.2, z = 16.0, s = 1.02, yaw = 1.1 },
		{ x = 12.6, z = 17.8, s = 1.12, yaw = 2.4 },
		{ x = 13.8, z = 15.0, s = 0.96, yaw = 0.5 },
		{ x = 11.6, z = 19.9, s = 0.94, yaw = 3.2 },
		-- South-east verge beside Gang Timur
		{ x = 9.4, z = 25.15, s = 0.88, yaw = 1.8 },
	}
	for i, bs in ipairs(bananaSpots) do
		makeBananaCluster(folder, "PohonPisang_" .. tostring(i), bs.x, bs.z, bs.s, bs.yaw)
	end

	-- Coconut palms rising behind east houses, lahan_kosong_selatan, west sawah & north neighbor
	local palmSpots = {
		-- Behind east houses & lahan_kosong_selatan (matching 000758.png tall palms!)
		{ x = 16.5, z = -30.5, s = 1.05, yaw = 2.6, lean = 0.22 },
		{ x = 17.8, z = -18.5, s = 1.15, yaw = 3.1, lean = 0.25 },
		{ x = 16.2, z = -10.5, s = 0.95, yaw = 2.2, lean = 0.18 },
		{ x = 17.4, z = -1.5, s = 1.10, yaw = 2.9, lean = 0.24 },
		{ x = 16.6, z = 14.8, s = 1.14, yaw = 2.5, lean = 0.20 },
		{ x = 18.8, z = 17.6, s = 1.22, yaw = 2.8, lean = 0.22 },
		{ x = 16.4, z = 20.1, s = 1.08, yaw = 2.3, lean = 0.18 },
		{ x = 22.4, z = 27.5, s = 1.12, yaw = 3.4, lean = 0.22 },
		-- Behind north neighbor & north-west corner
		{ x = -15.8, z = -31.8, s = 1.02, yaw = 0.8, lean = 0.22 },
		{ x = -18.5, z = -33.5, s = 0.95, yaw = 1.6, lean = 0.18 },
		-- Behind west sawah
		{ x = -47.5, z = -34.0, s = 1.12, yaw = 0.3, lean = 0.22 },
		{ x = -48.5, z = -18.0, s = 1.04, yaw = -0.2, lean = 0.24 },
		{ x = -49.0, z = -2.0, s = 1.18, yaw = 0.4, lean = 0.20 },
		{ x = -47.8, z = 16.0, s = 1.06, yaw = -0.5, lean = 0.22 },
		{ x = -46.5, z = 34.0, s = 1.00, yaw = 0.1, lean = 0.20 },
		{ x = -22.2, z = 24.5, s = 0.96, yaw = -0.8, lean = 0.18 },
	}
	for i, sp in ipairs(palmSpots) do
		makeCoconutPalm(folder, "CoconutPalm_" .. tostring(i), sp.x, sp.z, sp.s, sp.yaw, sp.lean)
	end

	-- Low bush clusters along outer perimeter edges & sawah fringe
	local bushSpots = {
		{ x = -17.5, z = -26.0, s = 1.05 },
		{ x = -16.8, z = 21.8, s = 1.00 },
		{ x = -11.8, z = 23.2, s = 0.95 },
		{ x = 5.4, z = -23.6, s = 0.82 },
		{ x = 5.2, z = 4.25, s = 0.72 },
		{ x = -21.2, z = -12.0, s = 0.85 },
		{ x = -21.2, z = 4.0, s = 0.90 },
		{ x = -21.2, z = 18.0, s = 0.85 },
	}
	for i, sp in ipairs(bushSpots) do
		makeBushCluster(folder, "Bush_" .. tostring(i), sp.x, sp.z, sp.s)
	end
end

local function configureLightingAndStreaming(): ()
	pcall(function()
		Lighting.ClockTime = 7.5
		Lighting.Brightness = 2.6
		Lighting.ColorShift_Top = Color3.fromRGB(255, 240, 210)
		Lighting.ColorShift_Bottom = Color3.fromRGB(165, 190, 215)
		Lighting.Ambient = Color3.fromRGB(122, 138, 152)
		Lighting.OutdoorAmbient = Color3.fromRGB(152, 174, 196)
		Lighting.GlobalShadows = true
		Lighting.ShadowSoftness = 0.25
		Lighting.GeographicLatitude = -8.0
	end)
	pcall(function()
		Lighting.EnvironmentDiffuseScale = 0.8
		Lighting.EnvironmentSpecularScale = 0.5
	end)

	for _, name in ipairs({
		"NeighborhoodMorningAtmosphere",
		"NeighborhoodMorningColor",
		"NeighborhoodMorningBloom",
	}) do
		local old = Lighting:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end

	pcall(function()
		local atm = Instance.new("Atmosphere")
		atm.Name = "NeighborhoodMorningAtmosphere"
		atm.Density = 0.26
		atm.Offset = 0.15
		atm.Color = Color3.fromRGB(205, 224, 242)
		atm.Decay = Color3.fromRGB(190, 206, 220)
		atm.Glare = 0.15
		atm.Haze = 1.1
		atm.Parent = Lighting
	end)

	pcall(function()
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "NeighborhoodMorningColor"
		cc.Brightness = 0.02
		cc.Contrast = 0.08
		cc.Saturation = 0.08
		cc.TintColor = Color3.fromRGB(255, 250, 242)
		cc.Parent = Lighting
	end)

	pcall(function()
		local bloom = Instance.new("BloomEffect")
		bloom.Name = "NeighborhoodMorningBloom"
		bloom.Intensity = 0.22
		bloom.Size = 18
		bloom.Threshold = 1.8
		bloom.Parent = Lighting
	end)

	pcall(function()
		Workspace.StreamingEnabled = true
	end)
end

function NeighborhoodBuilder.build(parent: Folder, denah: any): ()
	local root = MapUtils.ensureFolder(parent, "Neighborhood")

	buildBaseGround(root)
	buildFrontRoad(root)
	buildSawahBarat(root)
	buildNorthNeighborHouse(root, denah)
	buildEastNeighborhood(root, denah)
	buildVegetation(root)
	configureLightingAndStreaming()
end

return NeighborhoodBuilder
