--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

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

local NeighborhoodBuilder = {}

local STUDS = MapUtils.m(1)
local ROAD_Y: number = Config.ROAD_ELEVATION_M or 0.40
local GROUND_Y: number = ROAD_Y - 0.03 -- 0.37 m village grass/earth just below road asphalt
local SAWAH_Y: number = -0.25

type LayoutBounds = {
	roadX1: number,
	roadX2: number,
	roadCenterX: number,
	schoolXMin: number,
	schoolXMax: number,
	schoolZMin: number,
	schoolZMax: number,
	halamanXMin: number,
	halamanXMax: number,
	halamanZMin: number,
	halamanZMax: number,
	gerbangZMin: number,
	gerbangZMax: number,
	musholaZMin: number,
	musholaZMax: number,
	perpusXMin: number,
	perpusZMin: number,
	perpusZMax: number,
	parkiranZMax: number,
	ditchZ1: number,
	ditchZ2: number,
	gangTimurZ1: number,
	gangTimurZ2: number,
	gangUtaraZ1: number,
	gangUtaraZ2: number,
	gangDalamX1: number,
	gangDalamX2: number,
}

type HouseStyle = {
	roofType: string, -- "gable" | "limasan"
	ridgeAlongZ: boolean,
	facing: string, -- "W" | "E" | "N" | "S"
	wallColor: Color3,
	roofColor: Color3?,
	withYardWall: boolean?,
	withMotorbike: boolean?,
	withClothesline: boolean?,
	withPots: boolean?,
	floorOffsetM: number?,
	wallHeightM: number?,
}

local PALETTE_EXTRA = table.freeze({
	BaseGrass = Color3.fromRGB(96, 134, 68),
	KebunGrass = Color3.fromRGB(86, 126, 58),
	RoadWheelWear = Color3.fromRGB(96, 94, 90),
	RoadPatchLight = Color3.fromRGB(122, 118, 112),
	RoadShoulder = Color3.fromRGB(136, 126, 108),
	AlleySurface = Color3.fromRGB(144, 140, 132),
	DirtPath = Color3.fromRGB(132, 110, 84),
	DirtYardLight = Color3.fromRGB(150, 128, 98),
	BundEarth = Color3.fromRGB(108, 88, 62),
	UtilityPole = Color3.fromRGB(116, 118, 116),
	PoleBandWhite = Color3.fromRGB(238, 238, 234),
	PowerCable = Color3.fromRGB(36, 38, 40),
	InsulatorWhite = Color3.fromRGB(224, 226, 228),
	HouseWallWhite = Color3.fromRGB(240, 238, 230),
	HouseWallSage = Color3.fromRGB(206, 218, 198),
	HouseWallPeach = Color3.fromRGB(236, 212, 190),
	HouseWallBlueGrey = Color3.fromRGB(196, 210, 218),
	HouseWallOchre = Color3.fromRGB(228, 210, 174),
	HouseRoofAged = Color3.fromRGB(142, 74, 52),
	HouseRoofDarkTile = Color3.fromRGB(124, 62, 46),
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
	WorkshopBlue = Color3.fromRGB(38, 92, 158),
	WorkshopYellow = Color3.fromRGB(232, 186, 46),
	SignBlue = Color3.fromRGB(28, 84, 156),
	FoliageLight = Color3.fromRGB(88, 146, 68),
	FoliageDark = Color3.fromRGB(56, 106, 48),
	BananaStem = Color3.fromRGB(124, 152, 76),
	BananaMidrib = Color3.fromRGB(148, 182, 74),
	PalmTrunkLight = Color3.fromRGB(154, 142, 122),
	PalmRingDark = Color3.fromRGB(114, 100, 82),
	PalmCrownGreen = Color3.fromRGB(88, 138, 62),
	CoconutColor = Color3.fromRGB(102, 78, 46),
	BucketYellow = Color3.fromRGB(214, 186, 62),
	TireDark = Color3.fromRGB(34, 36, 38),
	MetalChrome = Color3.fromRGB(196, 200, 204),
	FlowerPurple = Color3.fromRGB(174, 92, 196),
	FlowerRed = Color3.fromRGB(208, 62, 68),
	FlowerYellow = Color3.fromRGB(238, 202, 66),
	PotTerracotta = Color3.fromRGB(168, 88, 62),
	PotSage = Color3.fromRGB(118, 146, 128),
	PotCharcoal = Color3.fromRGB(72, 74, 78),
	ShirtBlue = Color3.fromRGB(76, 134, 198),
	ShirtWhite = Color3.fromRGB(238, 240, 242),
	ShirtRed = Color3.fromRGB(196, 72, 72),
	PlankWood = Color3.fromRGB(158, 114, 72),
})

local function computeLayoutBounds(denah: any): LayoutBounds
	local jalan = MapUtils.getZoneById(denah, "jalan_depan")
	local halaman = MapUtils.getZoneById(denah, "halaman")
	local gerbang = MapUtils.getZoneById(denah, "gerbang_utama")
	local mushola = MapUtils.getZoneById(denah, "mushola")
	local perpus = MapUtils.getZoneById(denah, "sayap_selatan")
	local parkiran = MapUtils.getZoneById(denah, "parkiran_sepeda")
	local dapur = MapUtils.getZoneById(denah, "dapur")
	local kantin = MapUtils.getZoneById(denah, "kantin")
	local toilet = MapUtils.getZoneById(denah, "toilet_belakang")
	local r1 = MapUtils.getZoneById(denah, "seberang_rumah_1")
	local sg = MapUtils.getZoneById(denah, "suro_garage")
	local lk = MapUtils.getZoneById(denah, "lahan_kosong_selatan")

	local roadX1 = if jalan then jalan.meters.x_min else 0.57
	local roadX2 = if jalan then jalan.meters.x_max else 5.14
	local minWest = -28.21
	for _, z in ipairs({ dapur, kantin, toilet }) do
		if z and z.meters.x_min < minWest then
			minWest = z.meters.x_min
		end
	end

	local musholaZMin = if mushola then mushola.meters.z_min else -30.0
	local musholaZMax = if mushola then mushola.meters.z_max else -20.29
	local parkiranZMax = if parkiran then parkiran.meters.z_max else 28.57
	local schoolZMin = musholaZMin - 0.30
	local schoolZMax = parkiranZMax + 0.30

	local ditchZ1 = parkiranZMax + 0.14
	local ditchZ2 = ditchZ1 + 1.18

	-- Gang Timur branches East through lahan_kosong_selatan right opposite parkiran_sepeda
	local lkZ1 = if lk then lk.meters.z_min else 18.14
	local gangTimurZ1 = math.max(lkZ1 + 5.2, 23.6)
	local gangTimurZ2 = gangTimurZ1 + 3.0

	-- Gang Utara branches East between seberang_rumah_1 and suro_garage
	local r1ZMin = if r1 then r1.meters.z_min else -29.71
	local sgZMax = if sg then sg.meters.z_max else -32.57
	local gangUtaraMid = (r1ZMin + sgZMax) / 2
	local gangUtaraZ1 = gangUtaraMid - 1.1
	local gangUtaraZ2 = gangUtaraMid + 1.1

	return {
		roadX1 = roadX1,
		roadX2 = roadX2,
		roadCenterX = (roadX1 + roadX2) / 2,
		schoolXMin = minWest - 0.50,
		schoolXMax = roadX1,
		schoolZMin = schoolZMin,
		schoolZMax = schoolZMax,
		halamanXMin = if halaman then halaman.meters.x_min else -12.29,
		halamanXMax = if halaman then halaman.meters.x_max else -0.29,
		halamanZMin = if halaman then halaman.meters.z_min else -20.0,
		halamanZMax = if halaman then halaman.meters.z_max else 10.29,
		gerbangZMin = if gerbang then gerbang.meters.z_min else -3.14,
		gerbangZMax = if gerbang then gerbang.meters.z_max else 2.57,
		musholaZMin = musholaZMin,
		musholaZMax = musholaZMax,
		perpusXMin = if perpus then perpus.meters.x_min else -12.0,
		perpusZMin = if perpus then perpus.meters.z_min else 10.29,
		perpusZMax = if perpus then perpus.meters.z_max else 22.57,
		parkiranZMax = parkiranZMax,
		ditchZ1 = ditchZ1,
		ditchZ2 = ditchZ2,
		gangTimurZ1 = gangTimurZ1,
		gangTimurZ2 = gangTimurZ2,
		gangUtaraZ1 = gangUtaraZ1,
		gangUtaraZ2 = gangUtaraZ2,
		gangDalamX1 = 32.4,
		gangDalamX2 = 34.8,
	}
end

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

-- Lightweight 4-part framed window for background kampung houses (saves ~50% parts vs MapUtils.makeWindow)
local function makeSimpleWindow(
	parent: Instance,
	name: string,
	cframe: CFrame,
	widthM: number,
	heightM: number
): ()
	local w = widthM * STUDS
	local h = heightM * STUDS
	local d = 0.16 * STUDS
	MapUtils.makePart(
		parent,
		name .. "_Frame",
		Vector3.new(w, h, d * 0.7),
		cframe,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makePart(
		parent,
		name .. "_Glass",
		Vector3.new(w * 0.84, h * 0.80, d),
		cframe,
		SchoolPalette.Exterior.WindowGlass,
		SchoolPalette.Materials.Glass,
		false,
		0.4
	)
	MapUtils.makePart(
		parent,
		name .. "_MullionV",
		Vector3.new(0.06 * STUDS, h * 0.84, d * 1.1),
		cframe,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)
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

-- Authentic Javanese Limasan (4-sloped hipped) roof with crisp ridge cap (non-colliding for perf)
local function makeLimasanRoof(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	eaveY: number,
	pitchHeightM: number,
	overhangM: number,
	color: Color3,
	ridgeColor: Color3
): ()
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local ox1, ox2 = x1 - overhangM, x2 + overhangM
	local oz1, oz2 = z1 - overhangM, z2 + overhangM
	local cx = (ox1 + ox2) / 2
	local cz = (oz1 + oz2) / 2
	local spanX = ox2 - ox1
	local spanZ = oz2 - oz1

	local tiers = 5
	local layerH = pitchHeightM / tiers
	for i = 1, tiers do
		local t = (i - 1) / tiers
		local shrinkX = if spanX >= spanZ then 1 - t * 0.56 else 1 - t * 0.80
		local shrinkZ = if spanZ > spanX then 1 - t * 0.56 else 1 - t * 0.80
		MapUtils.makePart(
			model,
			"LimasanTier_" .. tostring(i),
			Vector3.new(spanX * shrinkX * STUDS, (layerH + 0.06) * STUDS, spanZ * shrinkZ * STUDS),
			CFrame.new(cx * STUDS, (eaveY + (i - 0.5) * layerH) * STUDS, cz * STUDS),
			color,
			SchoolPalette.Materials.Roof,
			false
		)
	end

	-- Crisp top ridge beam along the longer axis
	local ridgeLenX = if spanX >= spanZ then spanX * 0.42 else 0.30
	local ridgeLenZ = if spanZ > spanX then spanZ * 0.42 else 0.30
	MapUtils.makePart(
		model,
		"LimasanRidge",
		Vector3.new(ridgeLenX * STUDS, 0.22 * STUDS, ridgeLenZ * STUDS),
		CFrame.new(cx * STUDS, (eaveY + pitchHeightM + 0.06) * STUDS, cz * STUDS),
		ridgeColor,
		SchoolPalette.Materials.Roof,
		false
	)
end

-- Non-colliding gable roof wrapper for neighborhood houses (saves physics cost on mobile)
local function makeHouseGableRoof(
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
	color: Color3,
	ridgeColor: Color3,
	material: Enum.Material
): ()
	local roofModel = MapUtils.makeGableRoof(
		parent,
		name,
		x1,
		z1,
		x2,
		z2,
		eaveY,
		pitchHeightM,
		overhangM,
		ridgeAlongZ,
		color,
		ridgeColor,
		material
	)
	for _, desc in ipairs(roofModel:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.CanCollide = false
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
	makeCylinder(
		pot,
		"PotBody",
		potH * STUDS,
		potD * 0.92 * STUDS,
		CFrame.new(xM * STUDS, (baseYM + potH / 2) * STUDS, zM * STUDS),
		potColor,
		Enum.Material.SmoothPlastic,
		false
	)
	local foliageY = baseYM + potH + 0.14 * scale
	makeBall(
		pot,
		"Foliage",
		0.34 * scale * STUDS,
		CFrame.new(xM * STUDS, foliageY * STUDS, zM * STUDS),
		SchoolPalette.Courtyard.TreeFoliage,
		SchoolPalette.Materials.Grass,
		false
	)
	if flowerColor then
		for i, bo in ipairs({
			{ ox = 0.08, oy = 0.14, oz = -0.05, d = 0.12 },
			{ ox = -0.07, oy = 0.18, oz = 0.07, d = 0.11 },
		}) do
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
	for i, lo in ipairs({
		{ ox = 0, oy = 0.50, oz = 0, d = 0.62, col = PALETTE_EXTRA.FoliageDark },
		{ ox = -0.16, oy = 0.68, oz = 0.16, d = 0.48, col = SchoolPalette.Courtyard.TreeFoliage },
	}) do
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
	for i, bl in ipairs({
		{ ox = -0.22, oy = 0.78, oz = 0.10, d = 0.25 },
		{ ox = -0.12, oy = 0.94, oz = -0.12, d = 0.23 },
		{ ox = 0.10, oy = 0.84, oz = 0.18, d = 0.24 },
		{ ox = 0.02, oy = 0.98, oz = 0.02, d = 0.21 },
	}) do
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
	local rearZ = 0.48
	local frontZ = -0.48

	for _, w in ipairs({ { tag = "Front", z = frontZ }, { tag = "Rear", z = rearZ } }) do
		local tire = Instance.new("Part")
		tire.Name = w.tag .. "Tire"
		tire.Shape = Enum.PartType.Cylinder
		tire.Size = Vector3.new(0.06 * STUDS, wheelR * 2 * STUDS, wheelR * 2 * STUDS)
		tire.CFrame = rootCf * CFrame.new(0, wheelR * STUDS, w.z * STUDS)
		tire.Anchored = true
		tire.CanCollide = false
		tire.Color = PALETTE_EXTRA.TireDark
		tire.Material = Enum.Material.Plastic
		tire.Parent = bike

		local rim = Instance.new("Part")
		rim.Name = w.tag .. "Rim"
		rim.Shape = Enum.PartType.Cylinder
		rim.Size = Vector3.new(0.07 * STUDS, wheelR * 1.42 * STUDS, wheelR * 1.42 * STUDS)
		rim.CFrame = tire.CFrame
		rim.Anchored = true
		rim.CanCollide = false
		rim.Color = PALETTE_EXTRA.MetalChrome
		rim.Material = Enum.Material.Metal
		rim.Parent = bike
	end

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
	MapUtils.makePart(
		bike,
		"Saddle",
		Vector3.new(0.14 * STUDS, 0.06 * STUDS, 0.24 * STUDS),
		rootCf * CFrame.new(0, 0.90 * STUDS, 0.24 * STUDS),
		PALETTE_EXTRA.TireDark,
		Enum.Material.Plastic,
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
		tire.Color = PALETTE_EXTRA.TireDark
		tire.Material = Enum.Material.Plastic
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

	MapUtils.makePart(
		moto,
		"Chassis",
		Vector3.new(0.28 * STUDS, 0.28 * STUDS, 1.15 * STUDS),
		rootCf * CFrame.new(0, 0.48 * STUDS, 0.05 * STUDS),
		bodyColor,
		Enum.Material.SmoothPlastic,
		false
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
		PALETTE_EXTRA.TireDark,
		Enum.Material.Plastic,
		false
	)
	MapUtils.makePart(
		moto,
		"Handlebar",
		Vector3.new(0.68 * STUDS, 0.05 * STUDS, 0.06 * STUDS),
		rootCf * CFrame.new(0, 1.00 * STUDS, -0.40 * STUDS),
		PALETTE_EXTRA.TireDark,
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

local function makeClothesline(
	parent: Instance,
	name: string,
	xM: number,
	baseYM: number,
	zM: number,
	alongZ: boolean
): ()
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local span = 2.6
	local h = 1.65
	local half = span / 2
	local p1 = if alongZ
		then Vector3.new(xM, baseYM + h, zM - half)
		else Vector3.new(xM - half, baseYM + h, zM)
	local p2 = if alongZ
		then Vector3.new(xM, baseYM + h, zM + half)
		else Vector3.new(xM + half, baseYM + h, zM)

	for i, pt in ipairs({ p1, p2 }) do
		makeCylinder(
			model,
			"Pole_" .. tostring(i),
			h * STUDS,
			0.06 * STUDS,
			CFrame.new(pt.X * STUDS, (baseYM + h / 2) * STUDS, pt.Z * STUDS),
			SchoolPalette.Surroundings.BambooFence,
			SchoolPalette.Materials.Wood,
			false
		)
	end

	local lineSize = if alongZ
		then Vector3.new(0.025 * STUDS, 0.025 * STUDS, span * STUDS)
		else Vector3.new(span * STUDS, 0.025 * STUDS, 0.025 * STUDS)
	MapUtils.makePart(
		model,
		"Line",
		lineSize,
		CFrame.new(xM * STUDS, (baseYM + h - 0.06) * STUDS, zM * STUDS),
		PALETTE_EXTRA.HouseWallWhite,
		Enum.Material.Plastic,
		false
	)

	local clothes = { PALETTE_EXTRA.ShirtBlue, PALETTE_EXTRA.ShirtWhite, PALETTE_EXTRA.ShirtRed }
	for i, col in ipairs(clothes) do
		local t = -0.65 + (i - 1) * 0.65
		local cx = if alongZ then xM else xM + t
		local cz = if alongZ then zM + t else zM
		local clothSize = if alongZ
			then Vector3.new(0.05 * STUDS, 0.62 * STUDS, 0.46 * STUDS)
			else Vector3.new(0.46 * STUDS, 0.62 * STUDS, 0.05 * STUDS)
		MapUtils.makePart(
			model,
			"Laundry_" .. tostring(i),
			clothSize,
			CFrame.new(cx * STUDS, (baseYM + h - 0.39) * STUDS, cz * STUDS),
			col,
			Enum.Material.Fabric,
			false
		)
	end
end

local function makeBananaCluster(
	parent: Instance,
	name: string,
	xM: number,
	baseYM: number,
	zM: number,
	scale: number,
	seedYaw: number
): ()
	local cluster = Instance.new("Model")
	cluster.Name = name
	cluster.Parent = parent

	local stems = {
		{ ox = 0.0, oz = 0.0, h = 2.65, d = 0.18, tilt = 0.06, yaw = seedYaw },
		{ ox = 0.36, oz = 0.24, h = 2.05, d = 0.15, tilt = 0.15, yaw = seedYaw + 2.2 },
	}

	for sIdx, st in ipairs(stems) do
		local stemH = st.h * scale
		local basePos =
			Vector3.new((xM + st.ox * scale) * STUDS, baseYM * STUDS, (zM + st.oz * scale) * STUDS)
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
			false
		)

		local leafCount = 5
		for l = 1, leafCount do
			local leafYaw = st.yaw + (l - 1) * (math.pi * 2 / leafCount) + (sIdx * 0.45)
			local lDir = Vector3.new(math.cos(leafYaw), 0, math.sin(leafYaw))
			local risePitch = if l % 2 == 0 then 0.50 else 0.26
			local innerLen = (0.95 + (l % 2) * 0.20) * scale * STUDS
			local outerLen = (0.82 + ((l + 1) % 2) * 0.16) * scale * STUDS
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
			local droopPitch = -0.56
			local outerEnd = innerEnd
				+ (lDir * math.cos(droopPitch) + Vector3.new(0, math.sin(droopPitch), 0))
					* outerLen
			local outerMid = (innerEnd + outerEnd) / 2
			MapUtils.makePart(
				cluster,
				"LeafOuter_" .. tostring(sIdx) .. "_" .. tostring(l),
				Vector3.new(bladeW * 0.84, 0.04 * STUDS, outerLen),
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
	baseYM: number,
	zM: number,
	heightM: number,
	yawSeed: number
): ()
	local palm = Instance.new("Model")
	palm.Name = name
	palm.Parent = parent

	makeCylinder(
		palm,
		"PlanterRing",
		0.18 * STUDS,
		0.56 * STUDS,
		CFrame.new(xM * STUDS, (baseYM + 0.09) * STUDS, zM * STUDS),
		SchoolPalette.Exterior.StairConcreteRiser,
		SchoolPalette.Materials.Plinth,
		true
	)

	local trunkH = heightM - 0.65
	local segs = 5
	local segH = trunkH / segs
	for i = 1, segs do
		local yBase = baseYM + (i - 1) * segH
		local d = 0.16 - (i - 1) * 0.008
		makeCylinder(
			palm,
			"TrunkSeg_" .. tostring(i),
			segH * STUDS,
			d * STUDS,
			CFrame.new(xM * STUDS, (yBase + segH / 2) * STUDS, zM * STUDS),
			PALETTE_EXTRA.PalmTrunkLight,
			SchoolPalette.Materials.Wood,
			i == 1
		)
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

	makeCylinder(
		palm,
		"Crownshaft",
		0.65 * STUDS,
		0.13 * STUDS,
		CFrame.new(xM * STUDS, (baseYM + trunkH + 0.325) * STUDS, zM * STUDS),
		PALETTE_EXTRA.PalmCrownGreen,
		Enum.Material.SmoothPlastic,
		false
	)

	local crownPos = Vector3.new(xM * STUDS, (baseYM + trunkH + 0.62) * STUDS, zM * STUDS)
	local frondCount = 8
	for f = 1, frondCount do
		local yaw = yawSeed + (f - 1) * (math.pi * 2 / frondCount)
		local dir = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
		local pitchUp = if f % 3 == 0 then 0.72 elseif f % 2 == 0 then 0.48 else 0.24
		local innerLen = 1.05 * STUDS
		local outerLen = 0.92 * STUDS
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
	baseYM: number,
	zM: number,
	scale: number,
	leanYaw: number
): ()
	local tree = Instance.new("Model")
	tree.Name = name
	tree.Parent = parent

	local leanDir = Vector3.new(math.cos(leanYaw), 0, math.sin(leanYaw))
	local trunkH = 2.7 * scale
	local basePos = Vector3.new(xM * STUDS, baseYM * STUDS, zM * STUDS)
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

	local blobs = {
		{ ox = 0.0, oy = 1.15, oz = 0.0, d = 2.85, col = SchoolPalette.Courtyard.TreeFoliage },
		{ ox = 1.10, oy = 0.85, oz = 0.55, d = 2.20, col = PALETTE_EXTRA.FoliageLight },
		{ ox = -1.00, oy = 0.90, oz = 0.45, d = 2.15, col = PALETTE_EXTRA.FoliageDark },
		{ ox = 0.25, oy = 0.82, oz = -1.05, d = 2.10, col = SchoolPalette.Courtyard.TreeFoliage },
		{ ox = -0.35, oy = 1.65, oz = -0.25, d = 1.90, col = PALETTE_EXTRA.FoliageLight },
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

-- Refined slender, naturally tapered Glodokan Tiang (Polyalthia longifolia) — graceful spire silhouette
local function makeGlodokanTree(
	parent: Instance,
	name: string,
	xM: number,
	baseYM: number,
	zM: number,
	scale: number
): ()
	local tree = Instance.new("Model")
	tree.Name = name
	tree.Parent = parent

	makeCylinder(
		tree,
		"PlanterCurb",
		0.18 * STUDS,
		0.76 * STUDS,
		CFrame.new(xM * STUDS, (baseYM + 0.09) * STUDS, zM * STUDS),
		SchoolPalette.Exterior.StairConcreteRiser,
		SchoolPalette.Materials.Plinth,
		true
	)
	makeCylinder(
		tree,
		"PlanterSoil",
		0.15 * STUDS,
		0.60 * STUDS,
		CFrame.new(xM * STUDS, (baseYM + 0.105) * STUDS, zM * STUDS),
		PALETTE_EXTRA.BundEarth,
		SchoolPalette.Materials.Earth,
		false
	)

	local trunkH = 5.6 * scale
	makeCylinder(
		tree,
		"Trunk",
		trunkH * STUDS,
		0.15 * scale * STUDS,
		CFrame.new(xM * STUDS, (baseYM + trunkH / 2) * STUDS, zM * STUDS),
		SchoolPalette.Courtyard.TreeTrunk,
		SchoolPalette.Materials.Wood,
		true
	)

	-- 7 gracefully tapered narrow weeping tiers (organic rounded core + slender drooping sprays)
	local tiers = {
		{ y = 1.85, d = 0.86, h = 0.84, col = PALETTE_EXTRA.FoliageDark, spray = 4 },
		{ y = 2.55, d = 0.94, h = 0.88, col = SchoolPalette.Courtyard.TreeFoliage, spray = 4 },
		{ y = 3.28, d = 0.88, h = 0.86, col = PALETTE_EXTRA.FoliageLight, spray = 4 },
		{ y = 4.00, d = 0.78, h = 0.82, col = SchoolPalette.Courtyard.TreeFoliage, spray = 3 },
		{ y = 4.68, d = 0.64, h = 0.76, col = PALETTE_EXTRA.FoliageDark, spray = 3 },
		{ y = 5.32, d = 0.48, h = 0.68, col = PALETTE_EXTRA.FoliageLight, spray = 3 },
		{ y = 5.90, d = 0.30, h = 0.58, col = SchoolPalette.Courtyard.TreeFoliage, spray = 2 },
	}
	for i, tier in ipairs(tiers) do
		local cy = (baseYM + tier.y * scale) * STUDS
		local coreD = tier.d * scale * STUDS
		-- Slightly elongated vertical ovoid core for slender cypress-like taper
		local core = Instance.new("Part")
		core.Name = "Core_" .. tostring(i)
		core.Shape = Enum.PartType.Ball
		core.Size = Vector3.new(coreD, coreD * 1.28, coreD)
		core.CFrame = CFrame.new(xM * STUDS, cy, zM * STUDS)
		core.Anchored = true
		core.CanCollide = false
		core.Color = tier.col
		core.Material = SchoolPalette.Materials.Grass
		core.Parent = tree

		local yawBase = i * 0.85
		for s = 1, tier.spray do
			local yaw = yawBase + (s - 1) * (math.pi * 2 / tier.spray)
			local dist = tier.d * 0.34 * scale * STUDS
			local sx = xM * STUDS + math.cos(yaw) * dist
			local sz = zM * STUDS + math.sin(yaw) * dist
			local sprayCol = if (i + s) % 2 == 0
				then PALETTE_EXTRA.FoliageLight
				else SchoolPalette.Courtyard.TreeFoliage
			local spray = Instance.new("Part")
			spray.Name = "Droop_" .. tostring(i) .. "_" .. tostring(s)
			spray.Shape = Enum.PartType.Ball
			spray.Size = Vector3.new(
				tier.d * 0.42 * scale * STUDS,
				tier.h * 0.92 * scale * STUDS,
				tier.d * 0.36 * scale * STUDS
			)
			spray.CFrame = CFrame.new(sx, cy - 0.14 * scale * STUDS, sz)
				* CFrame.Angles(0, -yaw, math.rad(14))
			spray.Anchored = true
			spray.CanCollide = false
			spray.Color = sprayCol
			spray.Material = SchoolPalette.Materials.Grass
			spray.Parent = tree
		end
	end
end

local function makeCoconutPalm(
	parent: Instance,
	name: string,
	xM: number,
	baseYM: number,
	zM: number,
	heightScale: number,
	leanYaw: number,
	leanAmount: number
): ()
	local palm = Instance.new("Model")
	palm.Name = name
	palm.Parent = parent

	local segments = 5
	local segLen = 1.75 * heightScale * STUDS
	local basePos = Vector3.new(xM * STUDS, baseYM * STUDS, zM * STUDS)
	local leanDir = Vector3.new(math.cos(leanYaw), 0, math.sin(leanYaw))

	local curPos = basePos
	for i = 1, segments do
		local t = (i - 0.5) / segments
		local tilt = leanAmount * (0.4 + t * 0.9)
		local segDir = (Vector3.new(0, 1, 0) + leanDir * tilt).Unit
		local nextPos = curPos + segDir * segLen
		local mid = (curPos + nextPos) / 2
		local diam = (0.38 - (i - 1) * 0.034) * STUDS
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
		local offset = Vector3.new(math.cos(ang), -0.35, math.sin(ang)) * (0.35 * STUDS)
		makeBall(
			palm,
			"Coconut_" .. tostring(c),
			0.30 * STUDS,
			CFrame.new(curPos + offset),
			PALETTE_EXTRA.CoconutColor,
			Enum.Material.SmoothPlastic,
			false
		)
	end

	local frondCount = 7
	for f = 1, frondCount do
		local yaw = (f - 1) * (math.pi * 2 / frondCount) + leanYaw * 0.5
		local dir = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
		local frondPitch = if f % 2 == 0 then 0.34 else 0.16
		local innerLen = 2.0 * heightScale * STUDS
		local outerLen = 1.85 * heightScale * STUDS
		local col = if f % 2 == 0
			then SchoolPalette.Surroundings.CoconutFrond
			else PALETTE_EXTRA.FoliageLight

		local innerEnd = curPos
			+ (dir * math.cos(frondPitch) + Vector3.new(0, math.sin(frondPitch), 0)) * innerLen
		local innerMid = (curPos + innerEnd) / 2
		MapUtils.makePart(
			palm,
			"FrondInner_" .. tostring(f),
			Vector3.new(0.66 * STUDS, 0.08 * STUDS, innerLen),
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
			Vector3.new(0.44 * STUDS, 0.06 * STUDS, outerLen),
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
	baseYM: number,
	zM: number,
	scale: number
): ()
	local bush = Instance.new("Model")
	bush.Name = name
	bush.Parent = parent

	for i, b in ipairs({
		{ ox = 0, oz = 0, d = 1.10, col = SchoolPalette.Courtyard.TreeFoliage },
		{ ox = 0.50, oz = 0.24, d = 0.82, col = PALETTE_EXTRA.FoliageLight },
		{ ox = -0.48, oz = -0.20, d = 0.88, col = PALETTE_EXTRA.FoliageDark },
	}) do
		local d = b.d * scale * STUDS
		makeBall(
			bush,
			"Leaf_" .. tostring(i),
			d,
			CFrame.new(
				(xM + b.ox * scale) * STUDS,
				baseYM * STUDS + d * 0.34,
				(zM + b.oz * scale) * STUDS
			),
			b.col,
			SchoolPalette.Materials.Grass,
			false
		)
	end
end

-- Base terrain with crisp cutout around the lower Y=0.0m school compound & lower Y=-0.25m western sawah!
local function buildBaseGround(parent: Folder, bounds: LayoutBounds): ()
	local folder = MapUtils.ensureFolder(parent, "BaseGround")

	-- 1. School compound under-base strictly at top Y = -0.05 m (never buries Y = 0.0 m courtyard!)
	MapUtils.makeBoxM(
		folder,
		"SchoolCompoundUnderBase",
		bounds.schoolXMin,
		bounds.schoolZMin,
		bounds.schoolXMax,
		bounds.schoolZMax,
		-1.25,
		1.20,
		PALETTE_EXTRA.BaseGrass,
		SchoolPalette.Materials.Grass,
		true
	)

	-- 2. East Village Ground (x = roadX2 .. 86, z = -86 .. 86) at top Y = GROUND_Y (0.37 m)
	MapUtils.makeBoxM(
		folder,
		"EastVillageGround",
		bounds.roadX2,
		-86,
		86,
		86,
		-1.25,
		GROUND_Y + 1.25,
		PALETTE_EXTRA.BaseGrass,
		SchoolPalette.Materials.Grass,
		true
	)

	-- 3. North Village Ground (West of road, North of school north wall) at top Y = GROUND_Y (0.37 m)
	MapUtils.makeBoxM(
		folder,
		"NorthVillageGround",
		bounds.schoolXMin,
		-86,
		bounds.roadX1,
		bounds.schoolZMin,
		-1.25,
		GROUND_Y + 1.25,
		PALETTE_EXTRA.BaseGrass,
		SchoolPalette.Materials.Grass,
		true
	)

	-- 4. South Village Ground (West of road, South of irrigation ditch) at top Y = GROUND_Y (0.37 m)
	MapUtils.makeBoxM(
		folder,
		"SouthVillageGround",
		bounds.schoolXMin,
		bounds.ditchZ2,
		bounds.roadX1,
		86,
		-1.25,
		GROUND_Y + 1.25,
		PALETTE_EXTRA.KebunGrass,
		SchoolPalette.Materials.Grass,
		true
	)

	-- 5. Under-ditch soil floor between school south edge and SouthVillageGround (top at Y = -0.15 m)
	MapUtils.makeBoxM(
		folder,
		"SouthDitchBasinFloor",
		bounds.schoolXMin,
		bounds.schoolZMax,
		bounds.roadX1,
		bounds.ditchZ2,
		-1.25,
		1.10,
		PALETTE_EXTRA.BundEarth,
		SchoolPalette.Materials.Earth,
		true
	)

	-- 6. West Sawah Basin (x = -86 .. schoolXMin, z = -86 .. 86) at top Y = SAWAH_Y (-0.25 m)
	MapUtils.makeBoxM(
		folder,
		"WestSawahBasin",
		-86,
		-86,
		bounds.schoolXMin,
		86,
		-1.45,
		SAWAH_Y + 1.45,
		PALETTE_EXTRA.BundEarth,
		SchoolPalette.Materials.Earth,
		true
	)

	-- Subtle earthen embankment transitions along the West edge of North & South elevated village ground
	for idx, seg in ipairs({
		{ z1 = -82, z2 = bounds.schoolZMin },
		{ z1 = bounds.ditchZ2, z2 = 82 },
	}) do
		MapUtils.makeBoxM(
			folder,
			"WestEmbankment_" .. tostring(idx),
			bounds.schoolXMin - 0.85,
			seg.z1,
			bounds.schoolXMin + 0.05,
			seg.z2,
			SAWAH_Y - 0.05,
			0.35,
			PALETTE_EXTRA.BundEarth,
			SchoolPalette.Materials.Earth,
			true
		)
	end
end

local function buildRoadSign(parent: Instance, xM: number, baseYM: number, zM: number): ()
	local sign = Instance.new("Model")
	sign.Name = "RuralRoadSign"
	sign.Parent = parent

	makeCylinder(
		sign,
		"Pole",
		2.8 * STUDS,
		0.08 * STUDS,
		CFrame.new(xM * STUDS, (baseYM + 1.4) * STUDS, zM * STUDS),
		SchoolPalette.Mushola.TowerSteel,
		Enum.Material.Metal,
		true
	)
	MapUtils.makePart(
		sign,
		"Frame",
		Vector3.new(0.08 * STUDS, 0.72 * STUDS, 1.68 * STUDS),
		CFrame.new((xM - 0.04) * STUDS, (baseYM + 2.55) * STUDS, zM * STUDS),
		SchoolPalette.Exterior.SignBackground,
		Enum.Material.SmoothPlastic,
		false
	)
	local board = MapUtils.makeSign(
		sign,
		"Board",
		Vector3.new(0.05 * STUDS, 0.62 * STUDS, 1.56 * STUDS),
		CFrame.new((xM - 0.075) * STUDS, (baseYM + 2.55) * STUDS, zM * STUDS),
		PALETTE_EXTRA.SignBlue,
		SchoolPalette.Exterior.SignBackground,
		"DUSUN CIMPON\nTIRTOSARI - KRETEK",
		Enum.NormalId.Left,
		Enum.Font.GothamBold
	)
	applySignImage(
		board,
		Enum.NormalId.Left,
		AssetIds.BannersDanPapan.rambu_kawasan_sekolah,
		Color3.fromRGB(252, 212, 34)
	)
end

local function buildUtilityPole(
	parent: Instance,
	name: string,
	poleX: number,
	baseYM: number,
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

	MapUtils.makeBoxM(
		poleModel,
		"Base",
		poleX - 0.14,
		poleZ - 0.14,
		poleX + 0.14,
		poleZ + 0.14,
		baseYM - 0.10,
		0.38,
		SchoolPalette.Exterior.StairConcreteRiser,
		SchoolPalette.Materials.Plinth,
		true
	)
	makeCylinder(
		poleModel,
		"Shaft",
		heightM * STUDS,
		diam * STUDS,
		CFrame.new(poleX * STUDS, (baseYM + heightM / 2) * STUDS, poleZ * STUDS),
		shaftCol,
		shaftMat,
		true
	)

	if isRustySteel then
		for idx, bandOffset in ipairs({ 1.45, 1.88 }) do
			makeCylinder(
				poleModel,
				"WhiteBand_" .. tostring(idx),
				0.24 * STUDS,
				(diam + 0.012) * STUDS,
				CFrame.new(poleX * STUDS, (baseYM + bandOffset) * STUDS, poleZ * STUDS),
				PALETTE_EXTRA.PoleBandWhite,
				Enum.Material.SmoothPlastic,
				false
			)
		end
	end

	local topY = baseYM + heightM - 0.50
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

-- Plain weathered rural Bantul asphalt road at Y = +0.40 m (ZERO white center lines, ZERO "X" marks!)
local function buildFrontRoadAndLanes(parent: Folder, bounds: LayoutBounds): ()
	local folder = MapUtils.ensureFolder(parent, "JalanDepan")
	local roadZMin = -80
	local roadZMax = 74

	-- Main north-south asphalt road: top strictly at Y = ROAD_Y (0.40 m)
	MapUtils.makeBoxM(
		folder,
		"AsphaltRoad",
		bounds.roadX1,
		roadZMin,
		bounds.roadX2,
		roadZMax,
		-0.25,
		ROAD_Y + 0.25,
		SchoolPalette.Surroundings.RoadAsphalt,
		SchoolPalette.Materials.Asphalt,
		true
	)

	-- Subtle rural wheel-wear tone variation (two soft darkened tire tracks + weathered patches, NO markings!)
	local trackWidth = 0.62
	local leftTrackX = bounds.roadX1 + (bounds.roadX2 - bounds.roadX1) * 0.28
	local rightTrackX = bounds.roadX1 + (bounds.roadX2 - bounds.roadX1) * 0.72
	for idx, tx in ipairs({ leftTrackX, rightTrackX }) do
		MapUtils.makeBoxM(
			folder,
			"WheelWearTrack_" .. tostring(idx),
			tx - trackWidth / 2,
			roadZMin + 2,
			tx + trackWidth / 2,
			roadZMax - 2,
			ROAD_Y - 0.002,
			0.006,
			PALETTE_EXTRA.RoadWheelWear,
			SchoolPalette.Materials.Asphalt,
			false
		)
	end
	local wearPatches = {
		{ x1 = bounds.roadX1 + 0.4, x2 = bounds.roadX2 - 1.2, z1 = -26.0, z2 = -19.0 },
		{ x1 = bounds.roadX1 + 1.1, x2 = bounds.roadX2 - 0.5, z1 = -6.0, z2 = 2.0 },
		{ x1 = bounds.roadX1 + 0.6, x2 = bounds.roadX2 - 0.8, z1 = 16.0, z2 = 23.0 },
		{ x1 = bounds.roadX1 + 0.9, x2 = bounds.roadX2 - 0.6, z1 = 31.0, z2 = 38.0 },
	}
	for i, wp in ipairs(wearPatches) do
		MapUtils.makeBoxM(
			folder,
			"AsphaltPatch_" .. tostring(i),
			wp.x1,
			wp.z1,
			wp.x2,
			wp.z2,
			ROAD_Y - 0.001,
			0.005,
			PALETTE_EXTRA.RoadPatchLight,
			SchoolPalette.Materials.Asphalt,
			false
		)
	end

	-- Dusty sandy-earth shoulders on West side strictly outside school compound (never overlapping courtyard/gate!)
	MapUtils.makeBoxM(
		folder,
		"ShoulderWestNorth",
		bounds.roadX1 - 0.75,
		roadZMin,
		bounds.roadX1,
		bounds.schoolZMin,
		GROUND_Y - 0.04,
		0.06,
		PALETTE_EXTRA.RoadShoulder,
		SchoolPalette.Materials.Earth,
		true
	)
	MapUtils.makeBoxM(
		folder,
		"ShoulderWestSouth",
		bounds.roadX1 - 0.75,
		bounds.ditchZ2,
		bounds.roadX1,
		roadZMax,
		GROUND_Y - 0.04,
		0.06,
		PALETTE_EXTRA.RoadShoulder,
		SchoolPalette.Materials.Earth,
		true
	)

	-- Dusty sandy-earth shoulders on East side split cleanly around Gang Utara & Gang Timur
	local eastShoulderSpans = {
		{ tag = "North", z1 = roadZMin, z2 = bounds.gangUtaraZ1 },
		{ tag = "Mid", z1 = bounds.gangUtaraZ2, z2 = bounds.gangTimurZ1 },
		{ tag = "South", z1 = bounds.gangTimurZ2, z2 = roadZMax },
	}
	for _, sp in ipairs(eastShoulderSpans) do
		MapUtils.makeBoxM(
			folder,
			"ShoulderEast_" .. sp.tag,
			bounds.roadX2,
			sp.z1,
			bounds.roadX2 + 0.88,
			sp.z2,
			GROUND_Y - 0.04,
			0.06,
			PALETTE_EXTRA.RoadShoulder,
			SchoolPalette.Materials.Earth,
			true
		)
	end

	-- Concrete kampung village alleys branching East & weaving through Row 2/3 blocks
	local lanesFolder = MapUtils.ensureFolder(folder, "GangKampung")

	-- Gang Timur (main East village lane through lahan_kosong_selatan)
	MapUtils.makeBoxM(
		lanesFolder,
		"GangTimurSurface",
		bounds.roadX2,
		bounds.gangTimurZ1,
		58.0,
		bounds.gangTimurZ2,
		GROUND_Y - 0.06,
		0.085,
		PALETTE_EXTRA.AlleySurface,
		SchoolPalette.Materials.Plinth,
		true
	)
	for idx, vz in ipairs({
		{ z1 = bounds.gangTimurZ1 - 0.35, z2 = bounds.gangTimurZ1 },
		{ z1 = bounds.gangTimurZ2, z2 = bounds.gangTimurZ2 + 0.35 },
	}) do
		MapUtils.makeBoxM(
			lanesFolder,
			"GangTimurVerge_" .. tostring(idx),
			bounds.roadX2,
			vz.z1,
			58.0,
			vz.z2,
			GROUND_Y - 0.04,
			0.055,
			PALETTE_EXTRA.RoadShoulder,
			SchoolPalette.Materials.Earth,
			true
		)
	end
	-- Concrete junction culvert lips at Gang Timur entrance (000758 & 000809)
	MapUtils.makeBoxM(
		lanesFolder,
		"GangTimurCurbN",
		bounds.roadX2 + 0.04,
		bounds.gangTimurZ1 - 0.32,
		bounds.roadX2 + 0.68,
		bounds.gangTimurZ1 - 0.04,
		GROUND_Y,
		0.22,
		SchoolPalette.Exterior.StairConcreteRiser,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		lanesFolder,
		"GangTimurCurbS",
		bounds.roadX2 + 0.04,
		bounds.gangTimurZ2 + 0.04,
		bounds.roadX2 + 0.68,
		bounds.gangTimurZ2 + 0.32,
		GROUND_Y,
		0.22,
		SchoolPalette.Exterior.StairConcreteRiser,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Gang Utara (narrow concrete lane between seberang_rumah_1 and suro_garage leading to Bengkel LAS & Row 2/3)
	MapUtils.makeBoxM(
		lanesFolder,
		"GangUtaraSurface",
		bounds.roadX2,
		bounds.gangUtaraZ1,
		58.0,
		bounds.gangUtaraZ2,
		GROUND_Y - 0.06,
		0.085,
		PALETTE_EXTRA.AlleySurface,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Gang Dalam (North-South interior kampung lane separating Row 2 and Row 3 houses)
	MapUtils.makeBoxM(
		lanesFolder,
		"GangDalamSurface",
		bounds.gangDalamX1,
		-64.0,
		bounds.gangDalamX2,
		56.0,
		GROUND_Y - 0.06,
		0.085,
		PALETTE_EXTRA.AlleySurface,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Gang Tengah (narrow East-West lane bisecting Row 3 residential block)
	MapUtils.makeBoxM(
		lanesFolder,
		"GangTengahSurface",
		bounds.gangDalamX2,
		-2.4,
		58.0,
		-0.2,
		GROUND_Y - 0.06,
		0.085,
		PALETTE_EXTRA.AlleySurface,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Utility Poles & Sagging Overhead Power Cables along the elevated road (Y = ROAD_Y)
	local polesFolder = MapUtils.ensureFolder(folder, "UtilityPoles")
	local eastPoleX = bounds.roadX2 + 0.48
	local eastPoles = {
		{ z = -66.0, rusty = false },
		{ z = -48.5, rusty = true },
		{ z = -33.2, rusty = false },
		{ z = -15.0, rusty = true },
		{ z = 4.6, rusty = false },
		{ z = 22.8, rusty = true },
		{ z = 39.0, rusty = false },
		{ z = 58.0, rusty = true },
	}
	local eastHeight = 7.9
	local eastWireY = ROAD_Y + eastHeight - 0.35
	local wireOffsetsX = { -0.58, 0, 0.58 }

	for i, ep in ipairs(eastPoles) do
		buildUtilityPole(
			polesFolder,
			"EastPole_" .. tostring(i),
			eastPoleX,
			ROAD_Y,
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
					1.20,
					4
				)
			end
		end
	end

	-- West roadside rusty steel poles with white bands (000816 & 000914), strictly clear of gate & Mushola canopy!
	local westPoleX = bounds.roadX1 - 0.14
	local westPoleZs = {
		-49.0,
		bounds.musholaZMin - 0.55,
		bounds.perpusZMin + 2.2,
		bounds.ditchZ2 + 1.8,
		52.0,
	}
	local westHeight = 7.0
	local westWireY = ROAD_Y + westHeight - 0.52

	for i, wz in ipairs(westPoleZs) do
		buildUtilityPole(
			polesFolder,
			"WestRustyPole_" .. tostring(i),
			westPoleX,
			ROAD_Y,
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
					1.30,
					4
				)
			end
		end
	end

	-- Rural Dusun Cimpon road signboard on East verge north of seberang_rumah_1
	buildRoadSign(folder, bounds.roadX2 + 0.58, ROAD_Y, bounds.gangUtaraZ1 - 0.9)
end

-- Concrete East-West irrigation ditch (selokan) right south of parkiran_sepeda (000809.png)
local function buildSouthIrrigationDitch(parent: Folder, bounds: LayoutBounds): ()
	local model = Instance.new("Model")
	model.Name = "SelokanSelatanNeighborhood"
	model.Parent = parent

	local wallCol = SchoolPalette.Exterior.WeatheredWallGrey
	local parapetCol = SchoolPalette.Courtyard.PodiumConcrete
	local bedCol = SchoolPalette.Exterior.StairConcreteRiser
	local capCol = SchoolPalette.Exterior.StairConcreteTread
	local waterCol = SchoolPalette.Surroundings.DitchWater

	local z1 = bounds.ditchZ1
	local z2 = bounds.ditchZ2
	local wallT = 0.20

	-- Open concrete channel segments West (to sawah) and East (into kebun/lahan) of the road culvert
	local segments = {
		{ tag = "West", x1 = bounds.schoolXMin - 1.2, x2 = bounds.roadX1 - 0.04 },
		{ tag = "East", x1 = bounds.roadX2 + 0.04, x2 = bounds.roadX2 + 13.5 },
	}
	for _, seg in ipairs(segments) do
		-- North & South concrete retaining walls bridging down from ROAD_Y (0.40 m) to bed (-0.14 m)
		MapUtils.makeBoxM(
			model,
			"WallNorth_" .. seg.tag,
			seg.x1,
			z1,
			seg.x2,
			z1 + wallT,
			-0.16,
			ROAD_Y + 0.14,
			wallCol,
			SchoolPalette.Materials.Plinth,
			true
		)
		MapUtils.makeBoxM(
			model,
			"WallSouth_" .. seg.tag,
			seg.x1,
			z2 - wallT,
			seg.x2,
			z2,
			-0.16,
			ROAD_Y + 0.14,
			wallCol,
			SchoolPalette.Materials.Plinth,
			true
		)
		-- Channel floor bed & recessed ditch water at Y = -0.05 m
		MapUtils.makeBoxM(
			model,
			"Bed_" .. seg.tag,
			seg.x1,
			z1 + wallT,
			seg.x2,
			z2 - wallT,
			-0.16,
			0.06,
			bedCol,
			SchoolPalette.Materials.Plinth,
			true
		)
		MapUtils.makeBoxM(
			model,
			"Water_" .. seg.tag,
			seg.x1 + 0.04,
			z1 + wallT + 0.03,
			seg.x2 - 0.04,
			z2 - wallT - 0.03,
			-0.10,
			0.05,
			waterCol,
			Enum.Material.Glass,
			false,
			0.25
		)
	end

	-- Concrete roadside culvert kerbs on West & East road edges over the ditch (matching 000809.png!)
	for _, side in ipairs({
		{ tag = "West", x1 = bounds.roadX1 - 0.24, x2 = bounds.roadX1 + 0.02 },
		{ tag = "East", x1 = bounds.roadX2 - 0.02, x2 = bounds.roadX2 + 0.24 },
	}) do
		MapUtils.makeBoxM(
			model,
			"CulvertKerb_" .. side.tag,
			side.x1,
			z1 - 0.14,
			side.x2,
			z2 + 0.14,
			ROAD_Y - 0.04,
			0.36,
			parapetCol,
			SchoolPalette.Materials.Plinth,
			true
		)
		MapUtils.makeBoxM(
			model,
			"CulvertCap_" .. side.tag,
			side.x1 - 0.02,
			z1 - 0.16,
			side.x2 + 0.02,
			z2 + 0.16,
			ROAD_Y + 0.32,
			0.05,
			capCol,
			SchoolPalette.Materials.Plinth,
			true
		)
	end
	-- Southwest concrete wing abutment (visible at lower left of 000809.png)
	MapUtils.makeBoxM(
		model,
		"CulvertWingSW",
		bounds.roadX1 - 0.62,
		z2 - 0.24,
		bounds.roadX1 - 0.24,
		z2 + 0.16,
		ROAD_Y - 0.12,
		0.32,
		wallCol,
		SchoolPalette.Materials.Plinth,
		true
	)
end

-- Authentic Kretek/Bantul agricultural fields West of school (ground Y = -0.25 m, textured crop rows & gubuk sawah)
local function buildSawahBarat(parent: Folder, bounds: LayoutBounds): ()
	local folder = MapUtils.ensureFolder(parent, "SawahBarat")
	local sawahEastEdge = bounds.schoolXMin - 1.35

	-- Back earthen service path & narrow irrigation stream right along school back wall
	MapUtils.makeBoxM(
		folder,
		"BackEarthenPath",
		bounds.schoolXMin - 0.60,
		bounds.schoolZMin - 2.0,
		bounds.schoolXMin + 0.05,
		bounds.schoolZMax + 1.0,
		SAWAH_Y - 0.02,
		0.22,
		PALETTE_EXTRA.DirtPath,
		SchoolPalette.Materials.Earth,
		true
	)
	MapUtils.makeBoxM(
		folder,
		"SawahIrrigationStream",
		sawahEastEdge + 0.08,
		-50.0,
		bounds.schoolXMin - 0.62,
		50.0,
		SAWAH_Y - 0.04,
		0.06,
		SchoolPalette.Surroundings.DitchWater,
		Enum.Material.Glass,
		false,
		0.30
	)
	-- Rustic wooden plank footbridge across the narrow sawah stream behind Selasar Tengah
	MapUtils.makeBoxM(
		folder,
		"SawahFootbridge",
		sawahEastEdge - 0.25,
		-2.2,
		bounds.schoolXMin - 0.35,
		-0.5,
		SAWAH_Y + 0.14,
		0.09,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.WoodPlanks,
		true
	)

	-- Agricultural plot grid (matching 01_satelit_google_maps.jpg striped rice & shallot/vegetable beds!)
	local cols = { -70.0, -59.5, -49.0, -38.5, sawahEastEdge }
	local rows = { -50.0, -34.0, -18.0, -2.0, 14.0, 30.0, 48.0 }
	local bundW = 0.52

	local plotIdx = 1
	for c = 1, #cols - 1 do
		for r = 1, #rows - 1 do
			local x1, x2 = cols[c], cols[c + 1]
			local z1, z2 = rows[r], rows[r + 1]
			local px1 = x1 + bundW / 2
			local px2 = x2 - bundW / 2
			local pz1 = z1 + bundW / 2
			local pz2 = z2 - bundW / 2
			local mode = (c * 2 + r) % 3 -- 0: young rice, 1: deep rice, 2: raised Bantul shallot/vegetable beds
			local plotY = SAWAH_Y + 0.02 + ((c % 2) * 0.03)

			if mode == 2 then
				-- Rich brown tilled soil base with raised lush green vegetable/shallot beds
				MapUtils.makeBoxM(
					folder,
					"VegPlotBase_" .. tostring(plotIdx),
					px1,
					pz1,
					px2,
					pz2,
					SAWAH_Y - 0.08,
					(plotY - SAWAH_Y) + 0.08,
					SchoolPalette.Surroundings.SawahEarthBrown,
					SchoolPalette.Materials.Earth,
					true
				)
				local bedCount = 4
				local dz = (pz2 - pz1 - 0.8) / bedCount
				for b = 1, bedCount do
					local bz1 = pz1 + 0.4 + (b - 1) * dz
					local bz2 = bz1 + dz * 0.62
					MapUtils.makeBoxM(
						folder,
						"CropBed_" .. tostring(plotIdx) .. "_" .. tostring(b),
						px1 + 0.45,
						bz1,
						px2 - 0.45,
						bz2,
						plotY,
						0.16,
						if (b + c) % 2 == 0
							then SchoolPalette.Surroundings.SawahGreenYoung
							else SchoolPalette.Surroundings.SawahGreenDeep,
						SchoolPalette.Materials.Grass,
						false
					)
				end
			else
				local baseCol = if mode == 0
					then SchoolPalette.Surroundings.SawahGreenYoung
					else SchoolPalette.Surroundings.SawahGreenDeep
				local rowCol = if mode == 0
					then SchoolPalette.Surroundings.SawahGreenDeep
					else SchoolPalette.Surroundings.SawahGreenYoung
				MapUtils.makeBoxM(
					folder,
					"RicePlot_" .. tostring(plotIdx),
					px1,
					pz1,
					px2,
					pz2,
					SAWAH_Y - 0.08,
					(plotY - SAWAH_Y) + 0.12,
					baseCol,
					SchoolPalette.Materials.Grass,
					true
				)
				-- Add textured planted rice rows on the near & mid columns for crisp visual depth
				if c >= 2 then
					for s = 1, 3 do
						local sz = pz1 + (pz2 - pz1) * (s / 4)
						MapUtils.makeBoxM(
							folder,
							"RiceStrip_" .. tostring(plotIdx) .. "_" .. tostring(s),
							px1 + 0.55,
							sz - 0.42,
							px2 - 0.55,
							sz + 0.42,
							plotY + 0.04,
							0.14,
							rowCol,
							SchoolPalette.Materials.Grass,
							false
						)
					end
				end
			end

			plotIdx += 1
		end
	end

	-- Raised earthen walking bunds (galengan) between plots
	for i, bx in ipairs(cols) do
		MapUtils.makeBoxM(
			folder,
			"GalenganNS_" .. tostring(i),
			bx - bundW / 2,
			-50.2,
			bx + bundW / 2,
			48.2,
			SAWAH_Y - 0.05,
			0.34,
			PALETTE_EXTRA.BundEarth,
			SchoolPalette.Materials.Earth,
			true
		)
	end
	for i, bz in ipairs(rows) do
		MapUtils.makeBoxM(
			folder,
			"GalenganEW_" .. tostring(i),
			-70.2,
			bz - bundW / 2,
			sawahEastEdge + 0.25,
			bz + bundW / 2,
			SAWAH_Y - 0.05,
			0.34,
			PALETTE_EXTRA.BundEarth,
			SchoolPalette.Materials.Earth,
			true
		)
	end

	-- Rustic bamboo/wood farmer shelter (Gubuk / Saung Sawah) overlooking the paddies
	local gubuk = Instance.new("Model")
	gubuk.Name = "GubukSawah"
	gubuk.Parent = folder
	local gx1, gz1 = -39.6, 12.6
	local gx2, gz2 = -36.8, 15.2
	local gBaseY = SAWAH_Y + 0.12
	local deckY = gBaseY + 0.72
	local eaveY = deckY + 1.85

	-- 4 bamboo stilts & slatted bamboo sitting platform
	for idx, pt in ipairs({
		{ x = gx1 + 0.15, z = gz1 + 0.15 },
		{ x = gx2 - 0.15, z = gz1 + 0.15 },
		{ x = gx1 + 0.15, z = gz2 - 0.15 },
		{ x = gx2 - 0.15, z = gz2 - 0.15 },
	}) do
		makeCylinder(
			gubuk,
			"Stilt_" .. tostring(idx),
			(eaveY - gBaseY) * STUDS,
			0.11 * STUDS,
			CFrame.new(pt.x * STUDS, ((gBaseY + eaveY) / 2) * STUDS, pt.z * STUDS),
			SchoolPalette.Surroundings.BambooFence,
			SchoolPalette.Materials.Wood,
			true
		)
	end
	MapUtils.makeBoxM(
		gubuk,
		"BambooDeck",
		gx1,
		gz1,
		gx2,
		gz2,
		deckY - 0.10,
		0.12,
		SchoolPalette.Surroundings.BambooFence,
		SchoolPalette.Materials.WoodPlanks,
		true
	)
	MapUtils.makeBoxM(
		gubuk,
		"BackRail",
		gx1,
		gz1,
		gx1 + 0.09,
		gz2,
		deckY + 0.42,
		0.08,
		PALETTE_EXTRA.BambooShade,
		SchoolPalette.Materials.Wood,
		false
	)
	makeHouseGableRoof(
		gubuk,
		"GubukRoof",
		gx1,
		gz1,
		gx2,
		gz2,
		eaveY,
		0.95,
		0.45,
		true,
		PALETTE_EXTRA.HouseRoofAged,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)
end

-- Versatile, authentic rural Javanese kampung house builder (supports gable & limasan roofs, all 4 facings, yard walls & props)
local function buildKampungHouse(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	baseGroundY: number,
	style: HouseStyle
): ()
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local floorOffset = style.floorOffsetM or 0.24
	local floorY = baseGroundY + floorOffset
	local wallH = style.wallHeightM or 3.35
	local verandaD = 1.40
	local roofEaveY = floorY + wallH
	local roofPitch = 1.70
	local roofColor = style.roofColor or SchoolPalette.Surroundings.HouseRoofTerracotta

	local bodyX1, bodyX2, bodyZ1, bodyZ2 = x1, x2, z1, z2
	if style.facing == "W" then
		bodyX1 = x1 + verandaD
	elseif style.facing == "E" then
		bodyX2 = x2 - verandaD
	elseif style.facing == "N" then
		bodyZ1 = z1 + verandaD
	else
		bodyZ2 = z2 - verandaD
	end

	-- Plinth + Main Body + Dark Base Skirt
	MapUtils.makeBoxM(
		model,
		"Plinth",
		x1,
		z1,
		x2,
		z2,
		baseGroundY - 0.12,
		floorOffset + 0.12,
		PALETTE_EXTRA.HousePlinth,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"Body",
		bodyX1,
		bodyZ1,
		bodyX2,
		bodyZ2,
		floorY,
		wallH,
		style.wallColor,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		model,
		"BaseSkirt",
		bodyX1 - 0.03,
		bodyZ1 - 0.03,
		bodyX2 + 0.03,
		bodyZ2 + 0.03,
		floorY,
		0.45,
		SchoolPalette.Exterior.StairConcreteRiser,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- Front Veranda Columns, Beam, Door, Entry Step & Framed Windows
	local midX = (x1 + x2) / 2
	local midZ = (z1 + z2) / 2
	if style.facing == "W" or style.facing == "E" then
		local edgeX = if style.facing == "W" then x1 + 0.14 else x2 - 0.14
		local frontX = if style.facing == "W" then bodyX1 else bodyX2
		local sign = if style.facing == "W" then -1 else 1
		local winRot = if style.facing == "W" then math.pi / 2 else -math.pi / 2

		for i = 0, 2 do
			local cz = z1 + 0.45 + (z2 - z1 - 0.90) * (i / 2)
			MapUtils.makeBoxM(
				model,
				"Col_" .. tostring(i + 1),
				edgeX - 0.13,
				cz - 0.13,
				edgeX + 0.13,
				cz + 0.13,
				floorY,
				wallH - 0.16,
				PALETTE_EXTRA.HouseWallWhite,
				SchoolPalette.Materials.Wall,
				true
			)
		end
		MapUtils.makeBoxM(
			model,
			"VerandaBeam",
			edgeX - 0.15,
			z1,
			edgeX + 0.15,
			z2,
			roofEaveY - 0.24,
			0.24,
			PALETTE_EXTRA.HouseWallWhite,
			SchoolPalette.Materials.Wall,
			false
		)
		MapUtils.makeBoxM(
			model,
			"EntryStep",
			edgeX + sign * 0.24 - 0.22,
			midZ - 0.85,
			edgeX + sign * 0.24 + 0.22,
			midZ + 0.85,
			baseGroundY - 0.05,
			floorOffset * 0.55 + 0.05,
			SchoolPalette.Exterior.StairConcreteTread,
			SchoolPalette.Materials.Stair,
			true
		)
		MapUtils.makePart(
			model,
			"FrontDoor",
			Vector3.new(0.14 * STUDS, 2.05 * STUDS, 1.02 * STUDS),
			CFrame.new((frontX + sign * 0.04) * STUDS, (floorY + 1.025) * STUDS, midZ * STUDS),
			SchoolPalette.Exterior.WoodDoor,
			SchoolPalette.Materials.Wood,
			false
		)
		if (z2 - z1) >= 6.2 then
			for _, offZ in ipairs({ -2.15, 2.15 }) do
				if midZ + offZ > z1 + 0.85 and midZ + offZ < z2 - 0.85 then
					makeSimpleWindow(
						model,
						"Win_" .. (if offZ < 0 then "N" else "S"),
						CFrame.new(
							(frontX + sign * 0.05) * STUDS,
							(floorY + 1.50) * STUDS,
							(midZ + offZ) * STUDS
						) * CFrame.Angles(0, winRot, 0),
						1.45,
						1.18
					)
				end
			end
		end

		if style.withYardWall then
			local fenceX = edgeX + sign * 1.15
			local gap = 1.15
			if midZ - gap > z1 + 0.2 then
				MapUtils.makeBoxM(
					model,
					"YardWallN",
					fenceX - 0.10,
					z1,
					fenceX + 0.10,
					midZ - gap,
					baseGroundY - 0.05,
					1.02,
					PALETTE_EXTRA.FenceCream,
					SchoolPalette.Materials.Wall,
					true
				)
			end
			if z2 > midZ + gap + 0.2 then
				MapUtils.makeBoxM(
					model,
					"YardWallS",
					fenceX - 0.10,
					midZ + gap,
					fenceX + 0.10,
					z2,
					baseGroundY - 0.05,
					1.02,
					PALETTE_EXTRA.FenceCream,
					SchoolPalette.Materials.Wall,
					true
				)
			end
			for idx, pz in ipairs({ midZ - gap, midZ + gap }) do
				MapUtils.makeBoxM(
					model,
					"GatePost_" .. tostring(idx),
					fenceX - 0.17,
					pz - 0.17,
					fenceX + 0.17,
					pz + 0.17,
					baseGroundY - 0.05,
					1.28,
					PALETTE_EXTRA.HouseWallWhite,
					SchoolPalette.Materials.Plinth,
					true
				)
			end
		end

		if style.withMotorbike then
			makeMotorbike(
				model,
				"Scooter",
				edgeX + sign * 0.72,
				baseGroundY + 0.02,
				z1 + 1.65,
				if style.facing == "W" then math.rad(78) else math.rad(-78),
				SchoolPalette.Surroundings.MaroonFoldingDoor
			)
		end
		if style.withPots then
			makePottedPlant(
				model,
				"PorchPot1",
				edgeX - sign * 0.18,
				floorY,
				z1 + 1.35,
				PALETTE_EXTRA.PotTerracotta,
				PALETTE_EXTRA.FlowerRed,
				0.95
			)
			makePottedPlant(
				model,
				"PorchPot2",
				edgeX - sign * 0.18,
				floorY,
				z2 - 1.35,
				PALETTE_EXTRA.PotSage,
				SchoolPalette.Surroundings.BougainvilleaPink,
				0.95
			)
		end
		if style.withClothesline then
			makeClothesline(model, "Jemuran", edgeX + sign * 1.45, baseGroundY, z2 - 2.0, true)
		end
	else
		-- North or South facing house
		local edgeZ = if style.facing == "N" then z1 + 0.14 else z2 - 0.14
		local frontZ = if style.facing == "N" then bodyZ1 else bodyZ2
		local sign = if style.facing == "N" then -1 else 1
		local winRot = if style.facing == "N" then 0 else math.pi

		for i = 0, 2 do
			local cx = x1 + 0.45 + (x2 - x1 - 0.90) * (i / 2)
			MapUtils.makeBoxM(
				model,
				"Col_" .. tostring(i + 1),
				cx - 0.13,
				edgeZ - 0.13,
				cx + 0.13,
				edgeZ + 0.13,
				floorY,
				wallH - 0.16,
				PALETTE_EXTRA.HouseWallWhite,
				SchoolPalette.Materials.Wall,
				true
			)
		end
		MapUtils.makeBoxM(
			model,
			"VerandaBeam",
			x1,
			edgeZ - 0.15,
			x2,
			edgeZ + 0.15,
			roofEaveY - 0.24,
			0.24,
			PALETTE_EXTRA.HouseWallWhite,
			SchoolPalette.Materials.Wall,
			false
		)
		MapUtils.makeBoxM(
			model,
			"EntryStep",
			midX - 0.85,
			edgeZ + sign * 0.24 - 0.22,
			midX + 0.85,
			edgeZ + sign * 0.24 + 0.22,
			baseGroundY - 0.05,
			floorOffset * 0.55 + 0.05,
			SchoolPalette.Exterior.StairConcreteTread,
			SchoolPalette.Materials.Stair,
			true
		)
		MapUtils.makePart(
			model,
			"FrontDoor",
			Vector3.new(1.02 * STUDS, 2.05 * STUDS, 0.14 * STUDS),
			CFrame.new(midX * STUDS, (floorY + 1.025) * STUDS, (frontZ + sign * 0.04) * STUDS),
			SchoolPalette.Exterior.WoodDoor,
			SchoolPalette.Materials.Wood,
			false
		)
		if (x2 - x1) >= 6.2 then
			for _, offX in ipairs({ -2.15, 2.15 }) do
				if midX + offX > x1 + 0.85 and midX + offX < x2 - 0.85 then
					makeSimpleWindow(
						model,
						"Win_" .. (if offX < 0 then "W" else "E"),
						CFrame.new(
							(midX + offX) * STUDS,
							(floorY + 1.50) * STUDS,
							(frontZ + sign * 0.05) * STUDS
						) * CFrame.Angles(0, winRot, 0),
						1.45,
						1.18
					)
				end
			end
		end

		if style.withYardWall then
			local fenceZ = edgeZ + sign * 1.15
			local gap = 1.15
			if midX - gap > x1 + 0.2 then
				MapUtils.makeBoxM(
					model,
					"YardWallW",
					x1,
					fenceZ - 0.10,
					midX - gap,
					fenceZ + 0.10,
					baseGroundY - 0.05,
					1.02,
					PALETTE_EXTRA.FenceCream,
					SchoolPalette.Materials.Wall,
					true
				)
			end
			if x2 > midX + gap + 0.2 then
				MapUtils.makeBoxM(
					model,
					"YardWallE",
					midX + gap,
					fenceZ - 0.10,
					x2,
					fenceZ + 0.10,
					baseGroundY - 0.05,
					1.02,
					PALETTE_EXTRA.FenceCream,
					SchoolPalette.Materials.Wall,
					true
				)
			end
			for idx, px in ipairs({ midX - gap, midX + gap }) do
				MapUtils.makeBoxM(
					model,
					"GatePost_" .. tostring(idx),
					px - 0.17,
					fenceZ - 0.17,
					px + 0.17,
					fenceZ + 0.17,
					baseGroundY - 0.05,
					1.28,
					PALETTE_EXTRA.HouseWallWhite,
					SchoolPalette.Materials.Plinth,
					true
				)
			end
		end

		if style.withMotorbike then
			makeMotorbike(
				model,
				"Scooter",
				x1 + 1.75,
				baseGroundY + 0.02,
				edgeZ + sign * 0.72,
				if style.facing == "N" then math.rad(15) else math.rad(165),
				PALETTE_EXTRA.WorkshopBlue
			)
		end
		if style.withClothesline then
			makeClothesline(model, "Jemuran", x2 - 2.0, baseGroundY, edgeZ + sign * 1.35, false)
		end
	end

	-- Roof (Javanese Limasan or Terracotta Gable)
	if style.roofType == "limasan" then
		makeLimasanRoof(
			model,
			"Roof",
			x1,
			z1,
			x2,
			z2,
			roofEaveY,
			roofPitch + 0.15,
			0.55,
			roofColor,
			SchoolPalette.Exterior.RoofTerracottaRidge
		)
	else
		makeHouseGableRoof(
			model,
			"Roof",
			x1,
			z1,
			x2,
			z2,
			roofEaveY,
			roofPitch,
			0.55,
			style.ridgeAlongZ,
			roofColor,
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
			style.ridgeAlongZ,
			style.wallColor,
			SchoolPalette.Materials.Wall
		)
	end
end

-- East Row 1 Block 1 (000758.png): Wild grass, dry straw patches, banana & coconut groves flanking Gang Timur
local function buildLahanKosongSelatan(
	parent: Instance,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	bounds: LayoutBounds
): ()
	local model = Instance.new("Model")
	model.Name = "LahanKosongSelatan"
	model.Parent = parent

	local lotX1 = math.max(bounds.roadX2 + 0.55, x1)
	local lotX2 = math.max(19.4, x2)

	-- North green strip between seberang_kanopi_galvalum and Gang Timur
	local northZ2 = bounds.gangTimurZ1 - 0.36
	if northZ2 > z1 + 0.5 then
		MapUtils.makeBoxM(
			model,
			"NorthGrassLot",
			lotX1,
			z1,
			lotX2,
			northZ2,
			GROUND_Y - 0.04,
			0.10,
			SchoolPalette.Surroundings.SawahGreenDeep,
			SchoolPalette.Materials.Grass,
			true
		)
		-- Low weathered boundary wall along north edge bordering seberang_kanopi_galvalum
		MapUtils.makeBoxM(
			model,
			"NorthBoundaryWall",
			lotX1 + 0.15,
			z1 - 0.18,
			lotX1 + 8.5,
			z1 + 0.04,
			GROUND_Y - 0.04,
			1.12,
			SchoolPalette.Exterior.WeatheredWallGrey,
			SchoolPalette.Materials.Plinth,
			true
		)
	end

	-- Main South-East overgrown grass & dry straw lot (south of Gang Timur, 000758.png foreground!)
	local southZ1 = bounds.gangTimurZ2 + 0.36
	local southZ2 = math.max(southZ1 + 5.5, z2)
	MapUtils.makeBoxM(
		model,
		"SouthWildGrassBase",
		lotX1,
		southZ1,
		lotX2,
		southZ2,
		GROUND_Y - 0.04,
		0.10,
		SchoolPalette.Surroundings.SawahGreenDeep,
		SchoolPalette.Materials.Grass,
		true
	)

	-- Dry straw hay patches & wild grass mounds (matching 000758.png)
	local patches = {
		{
			x1 = lotX1 + 0.2,
			z1 = southZ1 + 0.5,
			x2 = lotX1 + 4.8,
			z2 = southZ2 - 0.4,
			h = 0.09,
			straw = true,
		},
		{
			x1 = lotX1 + 4.2,
			z1 = southZ1 + 1.8,
			x2 = lotX1 + 8.4,
			z2 = southZ2 - 0.8,
			h = 0.08,
			straw = true,
		},
		{
			x1 = lotX1 + 6.5,
			z1 = southZ1 + 0.4,
			x2 = lotX2 - 0.4,
			z2 = southZ2 - 0.5,
			h = 0.13,
			straw = false,
		},
	}
	for i, sp in ipairs(patches) do
		MapUtils.makeBoxM(
			model,
			(if sp.straw then "DryStraw_" else "WildGrass_") .. tostring(i),
			sp.x1,
			sp.z1,
			sp.x2,
			sp.z2,
			GROUND_Y + 0.04,
			sp.h,
			if sp.straw
				then SchoolPalette.Surroundings.DryStraw
				else SchoolPalette.Surroundings.SawahGreenYoung,
			if sp.straw then SchoolPalette.Materials.Earth else SchoolPalette.Materials.Grass,
			false
		)
	end

	for i, cl in ipairs({
		{ x = lotX1 + 1.4, z = southZ1 + 2.4, d = 0.90 },
		{ x = lotX1 + 3.1, z = southZ1 + 4.2, d = 0.98 },
		{ x = lotX1 + 5.2, z = southZ1 + 3.0, d = 0.86 },
		{ x = lotX1 + 2.5, z = southZ2 - 1.2, d = 0.82 },
	}) do
		makeBall(
			model,
			"StrawClump_" .. tostring(i),
			cl.d * STUDS,
			CFrame.new(cl.x * STUDS, (GROUND_Y + 0.14) * STUDS, cl.z * STUDS),
			SchoolPalette.Surroundings.DryStraw,
			SchoolPalette.Materials.Grass,
			false
		)
	end

	for i, sh in ipairs({
		{ x = lotX1 + 4.2, z = z1 + 2.2, d = 1.45, col = PALETTE_EXTRA.FoliageDark },
		{ x = lotX1 + 8.8, z = z1 + 2.8, d = 1.65, col = SchoolPalette.Courtyard.TreeFoliage },
		{ x = lotX1 + 7.5, z = southZ1 + 2.2, d = 1.60, col = PALETTE_EXTRA.FoliageDark },
		{
			x = lotX1 + 10.6,
			z = southZ1 + 4.4,
			d = 1.85,
			col = SchoolPalette.Surroundings.SawahGreenDeep,
		},
		{
			x = lotX1 + 12.2,
			z = southZ2 - 1.6,
			d = 1.70,
			col = SchoolPalette.Courtyard.TreeFoliage,
		},
	}) do
		makeBall(
			model,
			"WildBush_" .. tostring(i),
			sh.d * STUDS,
			CFrame.new(sh.x * STUDS, (GROUND_Y + sh.d * 0.30) * STUDS, sh.z * STUDS),
			sh.col,
			SchoolPalette.Materials.Grass,
			false
		)
	end
end

-- East Row 1 Block 2 (000816 & 000822): Grey plaster wall + tall galvalum carport canopy + bamboo fence + motorbike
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

	local baseY = ROAD_Y
	local houseFloorY = math.max(baseY + 0.15, floorElev)
	local fenceX = x1
	local canopyX1 = x1 - 0.05
	local canopyX2 = x1 + 5.20
	local canopyZ1 = z1 + 0.45
	local canopyZ2 = z2 - 0.35
	local houseX1 = canopyX2 - 0.20
	local houseX2 = math.max(x2 + 0.8, houseX1 + 6.2)

	MapUtils.makeBoxM(
		model,
		"CarportYardFloor",
		fenceX + 0.08,
		z1,
		houseX1 + 0.1,
		z2,
		baseY - 0.08,
		0.12,
		PALETTE_EXTRA.DirtYardLight,
		SchoolPalette.Materials.Earth,
		true
	)

	-- Grey-white plaster perimeter wall with dark charcoal plinth & dark grey vertical bands (000816 & 000822)
	MapUtils.makeBoxM(
		model,
		"GreyWallPlinth",
		fenceX - 0.11,
		z1,
		fenceX + 0.11,
		z2,
		baseY - 0.06,
		0.32,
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
		baseY + 0.26,
		1.02,
		SchoolPalette.Surroundings.GreyFenceWall,
		SchoolPalette.Materials.Wall,
		true
	)
	local pilasterCount = 5
	for i = 0, pilasterCount - 1 do
		local pz = z1 + 0.18 + (z2 - z1 - 0.36) * (i / (pilasterCount - 1))
		MapUtils.makeBoxM(
			model,
			"DarkPilaster_" .. tostring(i + 1),
			fenceX - 0.15,
			pz - 0.15,
			fenceX + 0.15,
			pz + 0.15,
			baseY - 0.06,
			1.38,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			true
		)
	end

	-- Tall galvalum metal carport canopy on slender steel posts (sloping west toward road)
	local westEaveY = baseY + 2.76
	local eastEaveY = baseY + 3.22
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
		false
	)
	for r = 1, 4 do
		local t = (r - 0.5) / 4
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
	for i, pz in ipairs({ canopyZ1 + 0.35, roofCenterZ, canopyZ2 - 0.35 }) do
		makeCylinder(
			model,
			"WestCanopyPost_" .. tostring(i),
			(westEaveY - baseY) * STUDS,
			0.075 * STUDS,
			CFrame.new((fenceX + 0.14) * STUDS, ((baseY + westEaveY) / 2) * STUDS, pz * STUDS),
			SchoolPalette.Mushola.TowerSteel,
			Enum.Material.Metal,
			true
		)
		makeCylinder(
			model,
			"EastCanopyPost_" .. tostring(i),
			(eastEaveY - baseY) * STUDS,
			0.08 * STUDS,
			CFrame.new((canopyX2 - 0.25) * STUDS, ((baseY + eastEaveY) / 2) * STUDS, pz * STUDS),
			SchoolPalette.Mushola.TowerSteel,
			Enum.Material.Metal,
			true
		)
	end

	-- Rustic woven bamboo backyard fence (matching 000822.png!)
	local bambooFolder = MapUtils.ensureFolder(model, "BambooFence")
	local bambooX = canopyX2 - 0.85
	local bambooZ1 = canopyZ1 + 0.5
	local bambooZ2 = canopyZ2 - 0.3
	local bambooH = 1.62
	for rIdx, ry in ipairs({ 0.38, 0.92, 1.46 }) do
		MapUtils.makeBoxM(
			bambooFolder,
			"RailNS_" .. tostring(rIdx),
			bambooX - 0.05,
			bambooZ1,
			bambooX + 0.05,
			bambooZ2,
			baseY + ry,
			0.07,
			PALETTE_EXTRA.BambooShade,
			SchoolPalette.Materials.Wood,
			false
		)
	end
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
			slatZ + 0.18,
			baseY + 0.04,
			bambooH + ((slatIdx % 3) * 0.04),
			col,
			SchoolPalette.Materials.WoodPlanks,
			slatIdx % 5 == 1
		)
		slatZ += 0.26
		slatIdx += 1
	end
	MapUtils.makeBoxM(
		bambooFolder,
		"BambooSouthPanel",
		fenceX + 0.5,
		bambooZ2 - 0.05,
		bambooX,
		bambooZ2 + 0.05,
		baseY + 0.04,
		1.45,
		SchoolPalette.Surroundings.BambooFence,
		SchoolPalette.Materials.WoodPlanks,
		true
	)

	-- Parked motorbike & yellow plastic village drum/bucket (000822.png)
	makeMotorbike(
		model,
		"ParkedMotorbike",
		fenceX + 2.45,
		baseY + 0.04,
		z1 + 3.6,
		math.rad(68),
		SchoolPalette.Gate.WroughtIronBlack
	)
	makeCylinder(
		model,
		"YellowDrum",
		0.58 * STUDS,
		0.42 * STUDS,
		CFrame.new((fenceX + 2.95) * STUDS, (baseY + 0.33) * STUDS, (z1 + 5.6) * STUDS),
		PALETTE_EXTRA.BucketYellow,
		Enum.Material.SmoothPlastic,
		false
	)

	-- Shaded Javanese house behind the carport
	buildKampungHouse(model, "MainHouse", houseX1, z1 + 0.2, houseX2, z2 - 0.2, baseY, {
		roofType = "gable",
		ridgeAlongZ = true,
		facing = "W",
		wallColor = SchoolPalette.Surroundings.HouseWallCream,
		floorOffsetM = houseFloorY - baseY,
		wallHeightM = wallHeight,
	})

	-- Shade tree peeking beside southwest corner of carport (visible on right of 000822.png)
	makeShadeTree(model, "CarportCornerTree", fenceX + 1.65, baseY, z2 - 0.65, 0.92, 2.2)
end

-- East Row 1 Block 3 (000830.png): White-grey wall + terracotta balusters + 9 potted flowers + white veranda canopy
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

	local baseY = ROAD_Y
	local floorOffset = math.max(0.20, floorElev - baseY)
	local porchFloorY = baseY + floorOffset
	local fenceX = x1 - 0.24
	local porchX1 = fenceX + 0.12
	local houseX1 = x1 + 2.65
	local houseX2 = math.max(x2 + 0.4, houseX1 + 6.8)
	local gateGapZ1 = z1 + 0.50
	local gateGapZ2 = z1 + 2.15

	MapUtils.makeBoxM(
		model,
		"FrontYardFloor",
		porchX1,
		z1,
		houseX1 + 0.1,
		z2,
		baseY - 0.08,
		floorOffset + 0.08,
		SchoolPalette.Mushola.WhiteCeramicFloor,
		SchoolPalette.Materials.Plinth,
		true
	)

	local fenceFolder = MapUtils.ensureFolder(model, "BalusterFence")
	local bayCount = 5
	local baySpan = (z2 - 0.20 - gateGapZ2) / bayCount

	MapUtils.makeBoxM(
		fenceFolder,
		"GatePillarNorth",
		fenceX - 0.17,
		z1,
		fenceX + 0.17,
		gateGapZ1,
		baseY - 0.06,
		1.42,
		PALETTE_EXTRA.HouseWallWhite,
		SchoolPalette.Materials.Plinth,
		true
	)

	for b = 1, bayCount do
		local bz1 = gateGapZ2 + (b - 1) * baySpan
		local bz2 = bz1 + baySpan

		MapUtils.makeBoxM(
			fenceFolder,
			"FencePillar_" .. tostring(b),
			fenceX - 0.17,
			bz1 - 0.16,
			fenceX + 0.17,
			bz1 + 0.16,
			baseY - 0.06,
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
			baseY + 1.30,
			0.10,
			SchoolPalette.Surroundings.GreyFenceWall,
			SchoolPalette.Materials.Plinth,
			false
		)
		MapUtils.makeBoxM(
			fenceFolder,
			"LowerWall_" .. tostring(b),
			fenceX - 0.11,
			bz1 + 0.16,
			fenceX + 0.11,
			bz2 - 0.16,
			baseY - 0.06,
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
			baseY + 1.04,
			0.13,
			SchoolPalette.Surroundings.GreyFenceWall,
			SchoolPalette.Materials.Plinth,
			true
		)

		-- Terracotta red-brown balusters (5 per bay)
		local balCount = 5
		local span = (bz2 - 0.22) - (bz1 + 0.22)
		for k = 1, balCount do
			local balZ = (bz1 + 0.22) + span * ((k - 0.5) / balCount)
			makeCylinder(
				fenceFolder,
				"BalShaft_" .. tostring(b) .. "_" .. tostring(k),
				0.52 * STUDS,
				0.10 * STUDS,
				CFrame.new(fenceX * STUDS, (baseY + 0.79) * STUDS, balZ * STUDS),
				SchoolPalette.Surroundings.TerracottaBaluster,
				SchoolPalette.Materials.Plinth,
				false
			)
			makeBall(
				fenceFolder,
				"BalBulb_" .. tostring(b) .. "_" .. tostring(k),
				0.16 * STUDS,
				CFrame.new(fenceX * STUDS, (baseY + 0.74) * STUDS, balZ * STUDS),
				SchoolPalette.Surroundings.TerracottaBaluster,
				SchoolPalette.Materials.Plinth,
				false
			)
		end
	end

	local endZ = z2 - 0.20
	MapUtils.makeBoxM(
		fenceFolder,
		"FencePillarEnd",
		fenceX - 0.17,
		endZ - 0.16,
		fenceX + 0.17,
		endZ + 0.16,
		baseY - 0.06,
		1.36,
		PALETTE_EXTRA.HouseWallWhite,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- 9 colorful potted plants/flowers lined up on top of the baluster wall (000830.png!)
	local potsFolder = MapUtils.ensureFolder(model, "FenceFlowerPots")
	local potColors =
		{ PALETTE_EXTRA.PotTerracotta, PALETTE_EXTRA.PotSage, PALETTE_EXTRA.PotCharcoal }
	local flowerColors: { Color3? } = {
		SchoolPalette.Surroundings.BougainvilleaPink,
		PALETTE_EXTRA.FlowerPurple,
		PALETTE_EXTRA.FlowerRed,
		PALETTE_EXTRA.FlowerYellow,
		SchoolPalette.Surroundings.BougainvilleaPink,
		PALETTE_EXTRA.FlowerPurple,
		PALETTE_EXTRA.FlowerRed,
		nil,
		PALETTE_EXTRA.FlowerYellow,
	}
	local potStart = gateGapZ2 + 0.65
	local potSpan = (endZ - 0.65) - potStart
	for i = 1, 9 do
		local pz = potStart + potSpan * ((i - 1) / 8)
		makePottedPlant(
			potsFolder,
			"FencePot_" .. tostring(i),
			fenceX,
			baseY + 1.17,
			pz,
			potColors[((i - 1) % #potColors) + 1],
			flowerColors[i],
			1.0
		)
	end

	-- Low white sloped veranda canopy extending from house to baluster wall (000830.png)
	local canX1 = fenceX + 0.08
	local canX2 = houseX1 + 0.25
	local canW = canX2 - canX1
	local canZ1 = z1 + 0.1
	local canZ2 = z2 - 0.1
	local canWestY = baseY + 2.20
	local canEastY = baseY + 2.70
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
		false
	)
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
	for i = 0, 3 do
		local pz = z1 + 0.5 + (z2 - z1 - 1.0) * (i / 3)
		MapUtils.makeBoxM(
			model,
			"CanopyPost_" .. tostring(i + 1),
			canX1 + 0.12,
			pz - 0.05,
			canX1 + 0.22,
			pz + 0.05,
			porchFloorY,
			canWestY - porchFloorY,
			SchoolPalette.Exterior.PvcWhite,
			Enum.Material.Metal,
			false
		)
	end

	buildKampungHouse(model, "MainHouse", houseX1, z1 + 0.1, houseX2, z2 - 0.1, baseY, {
		roofType = "gable",
		ridgeAlongZ = true,
		facing = "W",
		wallColor = PALETTE_EXTRA.HouseWallWhite,
		floorOffsetM = floorOffset,
		wallHeightM = wallHeight - 0.25,
	})
end

-- East Row 1 Block 4 (000921.png): Maroon folding iron doors, rough concrete columns & beam, white tiled porch, stacked planks, bicycle, pink bougainvillea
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

	local baseY = ROAD_Y
	local floorOffset = math.max(0.22, floorElev - baseY)
	local porchFloorY = baseY + floorOffset
	local porchX1 = x1 - 0.35
	local wallX = x1 + 2.30
	local houseX2 = math.max(x2 + 0.5, wallX + 7.2)
	local bodyH = wallHeight - 0.35
	local roofEaveY = porchFloorY + bodyH

	MapUtils.makeBoxM(
		model,
		"PorchConcreteBase",
		porchX1,
		z1,
		houseX2,
		z2,
		baseY - 0.10,
		floorOffset + 0.06,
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
		porchFloorY - 0.04,
		0.05,
		SchoolPalette.Mushola.WhiteCeramicFloor,
		SchoolPalette.Materials.Ceramic,
		true
	)

	-- Subtle tile grout lines across the white porch floor
	local groutZ = z1 + 1.2
	local gIdx = 1
	while groutZ < z2 - 0.6 do
		MapUtils.makeBoxM(
			model,
			"TileGrout_" .. tostring(gIdx),
			porchX1 + 0.10,
			groutZ - 0.015,
			wallX,
			groutZ + 0.015,
			porchFloorY + 0.011,
			0.006,
			PALETTE_EXTRA.TileGrout,
			Enum.Material.SmoothPlastic,
			false
		)
		groutZ += 1.25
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
		porchFloorY,
		bodyH,
		PALETTE_EXTRA.HouseWallSage,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		model,
		"FrontWallDado",
		wallX - 0.04,
		z1,
		wallX + 0.04,
		z2,
		porchFloorY,
		0.85,
		SchoolPalette.Surroundings.GreyFenceWall,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- Thick rough-textured concrete veranda pillars & heavy overhead lintel beam (000921.png!)
	local pillarX = porchX1 + 0.24
	local pillarCount = 5
	local beamBottomY = porchFloorY + 2.48
	local beamH = 0.44
	for i = 0, pillarCount - 1 do
		local pz = z1 + 0.50 + (z2 - z1 - 1.00) * (i / (pillarCount - 1))
		MapUtils.makeBoxM(
			model,
			"RoughPillarBase_" .. tostring(i + 1),
			pillarX - 0.24,
			pz - 0.24,
			pillarX + 0.24,
			pz + 0.24,
			baseY - 0.06,
			0.82,
			SchoolPalette.Exterior.StairConcreteRiser,
			SchoolPalette.Materials.Plinth,
			true
		)
		MapUtils.makeBoxM(
			model,
			"RoughPillar_" .. tostring(i + 1),
			pillarX - 0.19,
			pz - 0.19,
			pillarX + 0.19,
			pz + 0.19,
			baseY + 0.74,
			beamBottomY - (baseY + 0.74),
			SchoolPalette.Surroundings.RoughConcretePillar,
			Enum.Material.Concrete,
			true
		)
	end
	MapUtils.makeBoxM(
		model,
		"HeavyConcreteBeam",
		pillarX - 0.24,
		z1 - 0.08,
		pillarX + 0.24,
		z2 + 0.08,
		beamBottomY,
		beamH,
		SchoolPalette.Surroundings.RoughConcretePillar,
		Enum.Material.Concrete,
		true
	)

	-- Veranda eave roof linking main roof down to heavy concrete beam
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
		false
	)

	-- 2 wide bays of maroon folding iron shop doors (000921.png!)
	local doorsFolder = MapUtils.ensureFolder(model, "MaroonFoldingDoors")
	local doorBays = {
		{ z1 = z1 + 1.4, z2 = z1 + 5.2 },
		{ z1 = z1 + 6.2, z2 = z1 + 10.0 },
	}
	for bIdx, bay in ipairs(doorBays) do
		MapUtils.makeBoxM(
			doorsFolder,
			"FoldingDoorBack_" .. tostring(bIdx),
			wallX - 0.07,
			bay.z1,
			wallX + 0.02,
			bay.z2,
			porchFloorY,
			2.34,
			SchoolPalette.Surroundings.MaroonFoldingDoor,
			Enum.Material.Metal,
			false
		)
		MapUtils.makeBoxM(
			doorsFolder,
			"TrackTop_" .. tostring(bIdx),
			wallX - 0.11,
			bay.z1 - 0.05,
			wallX + 0.03,
			bay.z2 + 0.05,
			porchFloorY + 2.32,
			0.09,
			PALETTE_EXTRA.MaroonGroove,
			Enum.Material.Metal,
			false
		)
		local ribZ = bay.z1 + 0.15
		local rIdx = 1
		while ribZ < bay.z2 - 0.10 do
			MapUtils.makeBoxM(
				doorsFolder,
				"Rib_" .. tostring(bIdx) .. "_" .. tostring(rIdx),
				wallX - 0.11,
				ribZ,
				wallX - 0.06,
				ribZ + 0.16,
				porchFloorY + 0.04,
				2.26,
				if rIdx % 2 == 0
					then SchoolPalette.Surroundings.MaroonFoldingDoor
					else PALETTE_EXTRA.MaroonGroove,
				Enum.Material.Metal,
				false
			)
			ribZ += 0.25
			rIdx += 1
		end
	end

	-- Stacked wooden planks/boards leaning near north shop corner (matching left side of 000921.png!)
	for p = 1, 4 do
		MapUtils.makePart(
			model,
			"StackedPlank_" .. tostring(p),
			Vector3.new(0.06 * STUDS, 1.15 * STUDS, 0.34 * STUDS),
			CFrame.new(
				(wallX - 0.45 - p * 0.07) * STUDS,
				(porchFloorY + 0.56) * STUDS,
				(z1 + 0.65 + p * 0.16) * STUDS
			) * CFrame.Angles(math.rad(12), math.rad(16), math.rad(-18)),
			PALETTE_EXTRA.PlankWood,
			SchoolPalette.Materials.WoodPlanks,
			false
		)
	end

	-- Southern residential wood door, window, wooden porch bench & parked bicycle (000921.png!)
	local southMidZ = z2 - 3.0
	MapUtils.makePart(
		model,
		"SouthHouseDoor",
		Vector3.new(0.14 * STUDS, 2.1 * STUDS, 1.02 * STUDS),
		CFrame.new((wallX - 0.04) * STUDS, (porchFloorY + 1.05) * STUDS, (southMidZ - 1.3) * STUDS),
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makeWindow(
		model,
		"SouthHouseWindow",
		CFrame.new((wallX - 0.05) * STUDS, (porchFloorY + 1.52) * STUDS, (southMidZ + 0.85) * STUDS)
			* CFrame.Angles(0, math.pi / 2, 0),
		1.55,
		1.15
	)
	MapUtils.makeBoxM(
		model,
		"PorchBench",
		wallX - 0.65,
		z1 + 10.6,
		wallX - 0.12,
		z1 + 12.6,
		porchFloorY,
		0.46,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)
	makeBicycle(
		model,
		"PorchBicycle",
		wallX - 0.78,
		porchFloorY + 0.01,
		z1 + 10.2,
		math.rad(165),
		SchoolPalette.Surroundings.MaroonFoldingDoor
	)

	-- Stepped terracotta roofs: north transverse gable with twin triangular attic vents + south longitudinal gable
	local northBayZ2 = z1 + 9.4
	local gablePitch = 2.10
	makeHouseGableRoof(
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
	local northCenterZ = (z1 + northBayZ2) / 2
	for _, side in ipairs({
		{ tag = "N", dz = -0.95, dirZ = 1 },
		{ tag = "S", dz = 0.95, dirZ = -1 },
	}) do
		local vCf = CFrame.fromMatrix(
			Vector3.new(
				(wallX - 0.22) * STUDS,
				(roofEaveY + 0.80) * STUDS,
				(northCenterZ + side.dz) * STUDS
			),
			Vector3.new(side.dirZ, 0, 0),
			Vector3.new(0, 1, 0),
			Vector3.new(0, 0, side.dirZ)
		)
		makeWedge(
			model,
			"AtticVent_" .. side.tag,
			Vector3.new(0.16 * STUDS, 0.76 * STUDS, 1.25 * STUDS),
			vCf,
			PALETTE_EXTRA.VentDark,
			Enum.Material.SmoothPlastic,
			false
		)
	end

	makeHouseGableRoof(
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
		PALETTE_EXTRA.HouseRoofAged,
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

	-- 5 lush pink bougainvillea planters along the street edge beside the concrete columns (000921.png!)
	for i = 0, 4 do
		local bz = z1 + 1.25 + (z2 - z1 - 2.50) * (i / 4)
		makeBougainvilleaShrub(
			model,
			"Bougainvillea_" .. tostring(i + 1),
			porchX1 - 0.10,
			baseY,
			bz,
			0.92
		)
	end
end

-- East Row 1 Block 5: Detailed Suro Garage rural workshop (open service canopy, workbench, spare tires, scooters)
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

	local baseY = ROAD_Y
	local floorOffset = math.max(0.18, floorElev - baseY)
	local padY = baseY + floorOffset
	local midZ = (z1 + z2) / 2
	local roofEaveY = padY + wallHeight
	local wallT = 0.25

	-- Concrete workshop pad & front service apron extending toward road
	MapUtils.makeBoxM(
		model,
		"FloorPad",
		x1 - 1.65,
		z1,
		x2,
		z2,
		baseY - 0.10,
		floorOffset + 0.10,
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
		padY,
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
		padY,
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
		padY,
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
		padY,
		0.90,
		PALETTE_EXTRA.GarageBaseBand,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- Steel service canopy posts & fascia
	for i, pz in ipairs({ z1 + 0.18, midZ, z2 - 0.18 }) do
		MapUtils.makeBoxM(
			model,
			"BayPost_" .. tostring(i),
			x1 - 0.12,
			pz - 0.12,
			x1 + 0.12,
			pz + 0.12,
			padY,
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
		roofEaveY - 0.68,
		0.68,
		PALETTE_EXTRA.GarageSteel,
		Enum.Material.Metal,
		false
	)
	-- Front overhanging metal service awning
	MapUtils.makePart(
		model,
		"FrontServiceCanopy",
		Vector3.new(2.0 * STUDS, 0.07 * STUDS, (z2 - z1 + 0.4) * STUDS),
		CFrame.new((x1 - 0.95) * STUDS, (roofEaveY - 0.85) * STUDS, midZ * STUDS)
			* CFrame.Angles(0, 0, math.rad(10)),
		SchoolPalette.Exterior.GalvalumSilver,
		Enum.Material.Metal,
		false
	)

	-- Workshop props: workbench, red tool chest, stacked spare tires (Plastic), oil drum, 2 parked scooters
	MapUtils.makeBoxM(
		model,
		"Workbench",
		x2 - 1.25,
		z1 + 1.0,
		x2 - 0.35,
		z1 + 4.2,
		padY,
		0.88,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		model,
		"ToolChest",
		x2 - 1.15,
		z1 + 1.3,
		x2 - 0.55,
		z1 + 2.1,
		padY + 0.88,
		0.52,
		PALETTE_EXTRA.FlowerRed,
		Enum.Material.Metal,
		false
	)
	for t = 1, 3 do
		makeCylinder(
			model,
			"SpareTire_" .. tostring(t),
			0.22 * STUDS,
			0.62 * STUDS,
			CFrame.new(
				(x2 - 0.95) * STUDS,
				(padY + 0.11 + (t - 1) * 0.22) * STUDS,
				(z2 - 1.4) * STUDS
			),
			PALETTE_EXTRA.TireDark,
			Enum.Material.Plastic,
			false
		)
	end
	makeCylinder(
		model,
		"OilDrum",
		0.88 * STUDS,
		0.56 * STUDS,
		CFrame.new((x2 - 0.95) * STUDS, (padY + 0.44) * STUDS, (z2 - 2.6) * STUDS),
		PALETTE_EXTRA.WorkshopBlue,
		Enum.Material.Metal,
		true
	)
	makeMotorbike(
		model,
		"ServiceScooter_1",
		x1 + 2.4,
		padY,
		midZ - 1.2,
		math.rad(82),
		PALETTE_EXTRA.WorkshopBlue
	)
	makeMotorbike(
		model,
		"ServiceScooter_2",
		x1 + 2.1,
		padY,
		midZ + 2.0,
		math.rad(105),
		SchoolPalette.Gate.WroughtIronBlack
	)

	makeHouseGableRoof(
		model,
		"Roof",
		x1,
		z1,
		x2,
		z2,
		roofEaveY,
		1.45,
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
		1.45,
		true,
		PALETTE_EXTRA.GarageWall,
		SchoolPalette.Materials.Wall
	)
	local garageSign = MapUtils.makeSign(
		model,
		"GarageSign",
		Vector3.new(0.12 * STUDS, 0.78 * STUDS, 4.6 * STUDS),
		CFrame.new((x1 - 0.26) * STUDS, (roofEaveY - 0.34) * STUDS, midZ * STUDS),
		Color3.fromRGB(224, 92, 34),
		SchoolPalette.Exterior.SignBackground,
		"SURO GARAGE",
		Enum.NormalId.Left,
		Enum.Font.GothamBlack
	)
	applySignImage(
		garageSign,
		Enum.NormalId.Left,
		AssetIds.BannersDanPapan.papan_suro_garage,
		Color3.fromRGB(29, 30, 28)
	)
end

-- North-East landmark from Google Maps (01_satelit_google_maps.jpg): Bengkel LAS dan Servis Elektronik
local function buildBengkelLasElektronik(
	parent: Instance,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	baseY: number
): ()
	local model = Instance.new("Model")
	model.Name = "BengkelLasDanServisElektronik"
	model.Parent = parent

	local floorOffset = 0.20
	local padY = baseY + floorOffset
	local wallH = 3.50
	local roofEaveY = padY + wallH
	local bayX1 = x1
	local shopX1 = x1 + 3.40
	local midZ = (z1 + z2) / 2

	-- Concrete workshop apron & main shop building
	MapUtils.makeBoxM(
		model,
		"WorkshopPad",
		bayX1 - 0.5,
		z1,
		x2,
		z2,
		baseY - 0.10,
		floorOffset + 0.10,
		SchoolPalette.Courtyard.ParkingConcrete,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"ShopBody",
		shopX1,
		z1,
		x2,
		z2,
		padY,
		wallH,
		PALETTE_EXTRA.HouseWallBlueGrey,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		model,
		"BaseBand",
		shopX1 - 0.04,
		z1,
		x2 + 0.04,
		z2,
		padY,
		0.75,
		PALETTE_EXTRA.WorkshopBlue,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- Tall metal welding bay canopy extending West toward Gang Dalam
	local westY = padY + 2.85
	local eastY = padY + 3.30
	local spanX = shopX1 - bayX1 + 0.3
	local rise = eastY - westY
	local slopeLen = math.sqrt(spanX * spanX + rise * rise)
	MapUtils.makePart(
		model,
		"MetalWorkshopCanopy",
		Vector3.new(slopeLen * STUDS, 0.08 * STUDS, (z2 - z1 + 0.5) * STUDS),
		CFrame.new(((bayX1 + shopX1) / 2) * STUDS, ((westY + eastY) / 2) * STUDS, midZ * STUDS)
			* CFrame.Angles(0, 0, math.atan2(rise, spanX)),
		SchoolPalette.Exterior.GalvalumSilver,
		Enum.Material.Metal,
		false
	)
	for i, pz in ipairs({ z1 + 0.35, midZ, z2 - 0.35 }) do
		makeCylinder(
			model,
			"CanopyPost_" .. tostring(i),
			(westY - padY) * STUDS,
			0.10 * STUDS,
			CFrame.new((bayX1 + 0.15) * STUDS, ((padY + westY) / 2) * STUDS, pz * STUDS),
			PALETTE_EXTRA.GarageSteel,
			Enum.Material.Metal,
			true
		)
	end

	-- Welding & electronics repair props: steel table, gas cylinders, stacked iron bars, repair desk
	MapUtils.makeBoxM(
		model,
		"WeldingTable",
		bayX1 + 1.2,
		z1 + 1.5,
		bayX1 + 2.4,
		z1 + 4.0,
		padY,
		0.86,
		PALETTE_EXTRA.GarageSteel,
		Enum.Material.Metal,
		true
	)
	for idx, gc in ipairs({
		{ z = z1 + 5.1, col = PALETTE_EXTRA.WorkshopBlue, h = 1.38 },
		{ z = z1 + 5.6, col = PALETTE_EXTRA.FlowerRed, h = 1.18 },
	}) do
		makeCylinder(
			model,
			"GasCylinder_" .. tostring(idx),
			gc.h * STUDS,
			0.26 * STUDS,
			CFrame.new((shopX1 - 0.35) * STUDS, (padY + gc.h / 2) * STUDS, gc.z * STUDS),
			gc.col,
			Enum.Material.Metal,
			false
		)
	end
	MapUtils.makeBoxM(
		model,
		"ElectronicsBench",
		shopX1 - 1.15,
		z2 - 4.2,
		shopX1 - 0.15,
		z2 - 1.2,
		padY,
		0.85,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		model,
		"RepairMonitor",
		shopX1 - 0.90,
		z2 - 3.2,
		shopX1 - 0.35,
		z2 - 2.3,
		padY + 0.85,
		0.52,
		PALETTE_EXTRA.TireDark,
		Enum.Material.Plastic,
		false
	)
	makeMotorbike(
		model,
		"CustomerScooter",
		bayX1 + 1.55,
		padY,
		z2 - 1.8,
		math.rad(62),
		SchoolPalette.Surroundings.MaroonFoldingDoor
	)

	-- Main terracotta gable roof over shop rear + bold workshop sign facing West
	makeHouseGableRoof(
		model,
		"ShopRoof",
		shopX1,
		z1,
		x2,
		z2,
		roofEaveY,
		1.65,
		0.55,
		true,
		PALETTE_EXTRA.HouseRoofDarkTile,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)
	makeGableInfill(
		model,
		"ShopGable",
		shopX1,
		z1,
		x2,
		z2,
		roofEaveY,
		1.65,
		true,
		PALETTE_EXTRA.HouseWallBlueGrey,
		SchoolPalette.Materials.Wall
	)
	local bengkelSign = MapUtils.makeSign(
		model,
		"BengkelSign",
		Vector3.new(0.14 * STUDS, 0.95 * STUDS, 5.6 * STUDS),
		CFrame.new((bayX1 - 0.05) * STUDS, (westY + 0.18) * STUDS, midZ * STUDS),
		PALETTE_EXTRA.WorkshopBlue,
		PALETTE_EXTRA.WorkshopYellow,
		"BENGKEL LAS & SERVIS ELEKTRONIK",
		Enum.NormalId.Left,
		Enum.Font.GothamBlack
	)
	applySignImage(
		bengkelSign,
		Enum.NormalId.Left,
		AssetIds.BannersDanPapan.papan_bengkel_las,
		Color3.fromRGB(224, 224, 220)
	)
end

-- North Side of School (z < -31 m, base ground Y = ROAD_Y = 0.40 m): bangunan_utara (000914.png) + 5 more north houses!
local function buildNorthNeighborhood(parent: Folder, denah: any, bounds: LayoutBounds): ()
	local folder = MapUtils.ensureFolder(parent, "NeighborhoodNorth")

	local bu = MapUtils.getZoneById(denah, "bangunan_utara")
	local x1 = if bu then bu.meters.x_min else -19.43
	local z1 = if bu then bu.meters.z_min else -38.57
	local x2 = if bu then bu.meters.x_max else -6.71
	local z2 = if bu then bu.meters.z_max else -31.43
	local floorElev = if bu and bu.floor_elevation_m then bu.floor_elevation_m else 0.60
	local wallHeight = if bu and bu.height_m then bu.height_m else 3.0

	local buModel = Instance.new("Model")
	buModel.Name = "BangunanUtaraNeighbor"
	buModel.Parent = folder

	local baseY = ROAD_Y
	local floorOffset = math.max(0.18, floorElev - baseY)
	local houseFloorY = baseY + floorOffset

	-- Open dirt front yard outside school's north perimeter wall (z <= schoolZMin, top at Y = ROAD_Y)
	MapUtils.makeBoxM(
		buModel,
		"OpenDirtFrontYard",
		x1 - 1.6,
		z1 - 2.6,
		bounds.roadX1 - 0.02,
		bounds.schoolZMin - 0.05,
		baseY - 0.10,
		0.11,
		SchoolPalette.Surroundings.SawahEarthBrown,
		SchoolPalette.Materials.Earth,
		true
	)
	MapUtils.makeBoxM(
		buModel,
		"DirtYardDustPatch",
		x2 - 0.3,
		z1 - 1.4,
		bounds.roadX1 - 0.35,
		bounds.schoolZMin - 0.45,
		baseY + 0.005,
		0.014,
		PALETTE_EXTRA.DirtYardLight,
		SchoolPalette.Materials.Earth,
		false
	)
	-- Low white plaster north boundary wall visible in background of 000914.png
	MapUtils.makeBoxM(
		buModel,
		"NorthYardWall",
		x2 - 1.5,
		z1 - 2.45,
		bounds.roadX1 - 0.45,
		z1 - 2.20,
		baseY - 0.05,
		1.18,
		PALETTE_EXTRA.HouseWallWhite,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Light-blue exterior house facing East (+X) toward dirt yard & road (000914.png!)
	local verandaDepth = 1.50
	local bodyX2 = x2 - verandaDepth
	local midZ = (z1 + z2) / 2
	local roofEaveY = houseFloorY + wallHeight

	MapUtils.makeBoxM(
		buModel,
		"HousePlinth",
		x1,
		z1,
		x2,
		z2,
		baseY - 0.08,
		floorOffset + 0.08,
		PALETTE_EXTRA.HousePlinth,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		buModel,
		"HouseBody",
		x1,
		z1,
		bodyX2,
		z2,
		houseFloorY,
		wallHeight,
		SchoolPalette.Surroundings.NeighborLightBlue,
		SchoolPalette.Materials.Wall,
		true
	)
	for i = 0, 2 do
		local cz = z1 + 0.45 + (z2 - z1 - 0.90) * (i / 2)
		MapUtils.makeBoxM(
			buModel,
			"VerandaPillarLow_" .. tostring(i + 1),
			x2 - 0.24,
			cz - 0.14,
			x2,
			cz + 0.14,
			houseFloorY,
			1.05,
			SchoolPalette.Surroundings.NeighborLightBlue,
			SchoolPalette.Materials.Wall,
			true
		)
		MapUtils.makeBoxM(
			buModel,
			"VerandaPillarTop_" .. tostring(i + 1),
			x2 - 0.24,
			cz - 0.14,
			x2,
			cz + 0.14,
			houseFloorY + 1.05,
			wallHeight - 1.20,
			PALETTE_EXTRA.HouseWallWhite,
			SchoolPalette.Materials.Wall,
			true
		)
	end
	MapUtils.makeBoxM(
		buModel,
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
	MapUtils.makePart(
		buModel,
		"FrontWoodDoor",
		Vector3.new(0.14 * STUDS, 2.05 * STUDS, 1.02 * STUDS),
		CFrame.new((bodyX2 + 0.04) * STUDS, (houseFloorY + 1.025) * STUDS, midZ * STUDS),
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.Wood,
		false
	)
	for _, offZ in ipairs({ -1.95, 1.95 }) do
		MapUtils.makeWindow(
			buModel,
			"FrontWindow_" .. (if offZ < 0 then "N" else "S"),
			CFrame.new((bodyX2 + 0.05) * STUDS, (houseFloorY + 1.48) * STUDS, (midZ + offZ) * STUDS)
				* CFrame.Angles(0, -math.pi / 2, 0),
			1.35,
			1.15
		)
	end
	makeHouseGableRoof(
		buModel,
		"HouseRoof",
		x1,
		z1,
		x2,
		z2,
		roofEaveY,
		1.75,
		0.52,
		false,
		SchoolPalette.Surroundings.HouseRoofTerracotta,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)
	makeGableInfill(
		buModel,
		"HouseGable",
		x1,
		z1,
		x2,
		z2,
		roofEaveY,
		1.75,
		false,
		SchoolPalette.Surroundings.NeighborLightBlue,
		SchoolPalette.Materials.Wall
	)

	-- Handcart (gerobak) draped in bright blue tarp in the open dirt yard (000914.png!)
	local cart = Instance.new("Model")
	cart.Name = "BlueTarpCart"
	cart.Parent = buModel
	local cartCX = x2 + 2.65
	local cartCZ = z2 - 0.55
	MapUtils.makeBoxM(
		cart,
		"CartFrame",
		cartCX - 0.95,
		cartCZ - 0.55,
		cartCX + 0.95,
		cartCZ + 0.55,
		baseY + 0.38,
		0.14,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)
	for idx, wz in ipairs({ cartCZ - 0.62, cartCZ + 0.62 }) do
		local wheel = Instance.new("Part")
		wheel.Name = "CartWheel_" .. tostring(idx)
		wheel.Shape = Enum.PartType.Cylinder
		wheel.Size = Vector3.new(0.09 * STUDS, 0.56 * STUDS, 0.56 * STUDS)
		wheel.CFrame = CFrame.new(cartCX * STUDS, (baseY + 0.30) * STUDS, wz * STUDS)
			* CFrame.Angles(0, math.pi / 2, 0)
		wheel.Anchored = true
		wheel.CanCollide = false
		wheel.Color = PALETTE_EXTRA.TireDark
		wheel.Material = Enum.Material.Plastic
		wheel.Parent = cart
	end
	MapUtils.makeBoxM(
		cart,
		"BlueTarpMain",
		cartCX - 1.05,
		cartCZ - 0.62,
		cartCX + 1.05,
		cartCZ + 0.62,
		baseY + 0.32,
		0.78,
		SchoolPalette.Surroundings.BlueTarp,
		Enum.Material.Fabric,
		true
	)
	MapUtils.makePart(
		cart,
		"BlueTarpRidge",
		Vector3.new(1.85 * STUDS, 0.34 * STUDS, 1.08 * STUDS),
		CFrame.new(cartCX * STUDS, (baseY + 1.22) * STUDS, cartCZ * STUDS)
			* CFrame.Angles(0, 0, math.rad(-4)),
		SchoolPalette.Surroundings.BlueTarp,
		Enum.Material.Fabric,
		false
	)
	MapUtils.makePart(
		cart,
		"BlueTarpFrontDrape",
		Vector3.new(0.28 * STUDS, 0.85 * STUDS, 1.28 * STUDS),
		CFrame.new((cartCX + 1.08) * STUDS, (baseY + 0.64) * STUDS, cartCZ * STUDS)
			* CFrame.Angles(0, 0, math.rad(-14)),
		SchoolPalette.Surroundings.BlueTarp,
		Enum.Material.Fabric,
		false
	)

	-- Tropical shade tree & parked bicycle in the open dirt front yard (000914.png!)
	makeShadeTree(buModel, "PohonTeduhUtara", x2 + 4.15, baseY, z2 - 2.35, 1.08, 0.55)
	makeBicycle(
		buModel,
		"SepedaTetangga",
		bounds.roadX1 - 1.35,
		baseY + 0.02,
		z1 + 0.95,
		math.rad(118),
		SchoolPalette.Gate.WroughtIronBlack
	)

	-- 5 additional North neighbor houses on both West & East sides of the road (z = -70 .. -42 m)
	buildKampungHouse(folder, "NorthWestHouse_1", -20.0, -52.5, -7.2, -42.2, GROUND_Y, {
		roofType = "limasan",
		ridgeAlongZ = true,
		facing = "E",
		wallColor = SchoolPalette.Surroundings.HouseWallCream,
		withYardWall = true,
		withPots = true,
	})
	buildKampungHouse(folder, "NorthWestHouse_2", -20.5, -65.5, -7.6, -55.2, GROUND_Y, {
		roofType = "gable",
		ridgeAlongZ = true,
		facing = "E",
		wallColor = PALETTE_EXTRA.HouseWallSage,
		roofColor = PALETTE_EXTRA.HouseRoofAged,
		withMotorbike = true,
		withClothesline = true,
	})
	buildKampungHouse(folder, "NorthWestHouse_3", -20.2, -76.5, -8.0, -68.0, GROUND_Y, {
		roofType = "limasan",
		ridgeAlongZ = false,
		facing = "E",
		wallColor = PALETTE_EXTRA.HouseWallWhite,
	})
	buildKampungHouse(folder, "NorthEastHouse_1", 7.6, -57.0, 18.4, -46.5, GROUND_Y, {
		roofType = "limasan",
		ridgeAlongZ = true,
		facing = "W",
		wallColor = PALETTE_EXTRA.HouseWallPeach,
		withYardWall = true,
		withPots = true,
	})
	buildKampungHouse(folder, "NorthEastHouse_2", 7.5, -69.5, 18.2, -59.2, GROUND_Y, {
		roofType = "gable",
		ridgeAlongZ = true,
		facing = "W",
		wallColor = PALETTE_EXTRA.HouseWallBlueGrey,
		roofColor = PALETTE_EXTRA.HouseRoofDarkTile,
		withYardWall = true,
		withMotorbike = true,
	})
end

-- South Side of School (z > parkiran_sepeda.z_max, ZERO Mosque — rural Bantul kampung homes & kebun!)
local function buildSouthNeighborhood(parent: Folder, bounds: LayoutBounds): ()
	local folder = MapUtils.ensureFolder(parent, "NeighborhoodSouth")

	-- South-West side directly south of SD: NO buildings! Pure green kebun & rural open land matching user report
	local kebunZ1 = bounds.ditchZ2 + 0.25
	local kebunZ2 = 63.0
	MapUtils.makeBoxM(
		folder,
		"KebunSelatanBarat",
		bounds.schoolXMin - 1.5,
		kebunZ1,
		bounds.roadX1 - 0.75,
		kebunZ2,
		GROUND_Y - 0.02,
		0.08,
		SchoolPalette.Surroundings.SawahGreenYoung,
		SchoolPalette.Materials.Grass,
		true
	)
	-- Subtle agricultural plot strips south of SD
	for i = 0, 2 do
		local pz1 = kebunZ1 + 1.5 + i * 9.5
		MapUtils.makeBoxM(
			folder,
			"PetakKebunSelatan_" .. tostring(i + 1),
			bounds.schoolXMin + 0.8,
			pz1,
			bounds.roadX1 - 2.2,
			pz1 + 7.2,
			GROUND_Y + 0.06,
			0.03,
			if i % 2 == 0
				then SchoolPalette.Surroundings.SawahGreenDeep
				else SchoolPalette.Surroundings.SawahGreenYoung,
			SchoolPalette.Materials.Grass,
			false
		)
	end

	-- 2 South-East kampung homes (East of road, z = 35.5 .. 61.5 m)
	buildKampungHouse(folder, "SouthEastKampung_1", 7.5, 35.6, 18.6, 46.6, GROUND_Y, {
		roofType = "limasan",
		ridgeAlongZ = true,
		facing = "W",
		wallColor = SchoolPalette.Surroundings.HouseWallCream,
		withYardWall = true,
		withPots = true,
	})
	buildKampungHouse(folder, "SouthEastKampung_2", 7.6, 49.2, 18.8, 60.4, GROUND_Y, {
		roofType = "gable",
		ridgeAlongZ = true,
		facing = "W",
		wallColor = PALETTE_EXTRA.HouseWallSage,
		roofColor = PALETTE_EXTRA.HouseRoofAged,
		withYardWall = true,
		withMotorbike = true,
		withClothesline = true,
	})
end

-- Dense East Dusun Cimpon Village: Row 1 (Street View 2026) + Row 2 & Row 3 (18 kampung houses + Bengkel LAS!)
local function buildEastNeighborhood(parent: Folder, denah: any, bounds: LayoutBounds): ()
	local folder = MapUtils.ensureFolder(parent, "NeighborhoodEast")

	-- === EAST ROW 1 (Roadside Street View 2026 blocks derived dynamically from denah) ===
	local lk = MapUtils.getZoneById(denah, "lahan_kosong_selatan")
	if lk then
		buildLahanKosongSelatan(
			folder,
			lk.meters.x_min,
			lk.meters.z_min,
			lk.meters.x_max,
			lk.meters.z_max,
			bounds
		)
	else
		buildLahanKosongSelatan(folder, 5.71, 18.14, 19.71, 33.86, bounds)
	end

	local kg = MapUtils.getZoneById(denah, "seberang_kanopi_galvalum")
	if kg then
		buildKanopiGalvalumHouse(
			folder,
			kg.meters.x_min,
			kg.meters.z_min,
			kg.meters.x_max,
			kg.meters.z_max,
			kg.floor_elevation_m or 0.55,
			kg.height_m or 3.6
		)
	else
		buildKanopiGalvalumHouse(folder, 6.29, 6.0, 18.29, 17.43, 0.55, 3.6)
	end

	local r2 = MapUtils.getZoneById(denah, "seberang_rumah_2")
	if r2 then
		buildBalusterHouse(
			folder,
			r2.meters.x_min,
			r2.meters.z_min,
			r2.meters.x_max,
			r2.meters.z_max,
			r2.floor_elevation_m or 0.65,
			r2.height_m or 4.0
		)
	else
		buildBalusterHouse(folder, 6.86, -9.71, 18.29, 5.29, 0.65, 4.0)
	end

	local r1 = MapUtils.getZoneById(denah, "seberang_rumah_1")
	if r1 then
		buildMaroonDoorShopHouse(
			folder,
			r1.meters.x_min,
			r1.meters.z_min,
			r1.meters.x_max,
			r1.meters.z_max,
			r1.floor_elevation_m or 0.65,
			r1.height_m or 4.0
		)
	else
		buildMaroonDoorShopHouse(folder, 6.86, -29.71, 18.29, -11.14, 0.65, 4.0)
	end

	local sg = MapUtils.getZoneById(denah, "suro_garage")
	if sg then
		buildSuroGarage(
			folder,
			sg.meters.x_min,
			sg.meters.z_min,
			sg.meters.x_max,
			sg.meters.z_max,
			sg.floor_elevation_m or 0.60,
			sg.height_m or 3.8
		)
	else
		buildSuroGarage(folder, 7.71, -44.0, 18.0, -32.57, 0.60, 3.8)
	end

	-- === EAST ROW 2 (Dense Kampung Cimpon Residential Block, x = 20.5 .. 31.2 m) ===
	local row2Folder = MapUtils.ensureFolder(folder, "KampungEastRow2")
	local row2Specs: { { name: string, x1: number, z1: number, x2: number, z2: number, style: HouseStyle } } =
		{
			{
				name = "EastR2_N2",
				x1 = 20.6,
				z1 = -59.5,
				x2 = 31.0,
				z2 = -49.5,
				style = {
					roofType = "limasan",
					ridgeAlongZ = true,
					facing = "E",
					wallColor = SchoolPalette.Surroundings.HouseWallCream,
					withClothesline = true,
				},
			},
			{
				name = "EastR2_N1",
				x1 = 20.5,
				z1 = -46.8,
				x2 = 31.2,
				z2 = -34.2,
				style = {
					roofType = "gable",
					ridgeAlongZ = false,
					facing = "S",
					wallColor = PALETTE_EXTRA.HouseWallSage,
					roofColor = PALETTE_EXTRA.HouseRoofAged,
					withYardWall = true,
				},
			},
			{
				name = "EastR2_M1",
				x1 = 20.5,
				z1 = -28.6,
				x2 = 31.0,
				z2 = -19.2,
				style = {
					roofType = "limasan",
					ridgeAlongZ = true,
					facing = "N",
					wallColor = PALETTE_EXTRA.HouseWallWhite,
					withPots = true,
				},
			},
			{
				name = "EastR2_M2",
				x1 = 20.8,
				z1 = -17.2,
				x2 = 31.2,
				z2 = -7.8,
				style = {
					roofType = "gable",
					ridgeAlongZ = true,
					facing = "E",
					wallColor = PALETTE_EXTRA.HouseWallPeach,
					withYardWall = true,
				},
			},
			{
				name = "EastR2_M3",
				x1 = 20.5,
				z1 = -5.8,
				x2 = 31.0,
				z2 = 3.8,
				style = {
					roofType = "limasan",
					ridgeAlongZ = true,
					facing = "E",
					wallColor = SchoolPalette.Surroundings.HouseWallCream,
					roofColor = PALETTE_EXTRA.HouseRoofDarkTile,
					withMotorbike = true,
				},
			},
			{
				name = "EastR2_M4",
				x1 = 20.8,
				z1 = 5.8,
				x2 = 31.2,
				z2 = 15.0,
				style = {
					roofType = "gable",
					ridgeAlongZ = true,
					facing = "E",
					wallColor = PALETTE_EXTRA.HouseWallBlueGrey,
					withClothesline = true,
				},
			},
			{
				name = "EastR2_M5",
				x1 = 20.5,
				z1 = 16.4,
				x2 = 31.0,
				z2 = 22.4,
				style = {
					roofType = "gable",
					ridgeAlongZ = false,
					facing = "S",
					wallColor = PALETTE_EXTRA.HouseWallOchre,
					roofColor = PALETTE_EXTRA.HouseRoofAged,
					withYardWall = true,
				},
			},
			{
				name = "EastR2_S1",
				x1 = 20.8,
				z1 = 28.0,
				x2 = 31.2,
				z2 = 38.2,
				style = {
					roofType = "limasan",
					ridgeAlongZ = false,
					facing = "N",
					wallColor = PALETTE_EXTRA.HouseWallWhite,
					withMotorbike = true,
				},
			},
			{
				name = "EastR2_S2",
				x1 = 20.5,
				z1 = 41.0,
				x2 = 31.2,
				z2 = 52.0,
				style = {
					roofType = "gable",
					ridgeAlongZ = true,
					facing = "E",
					wallColor = PALETTE_EXTRA.HouseWallSage,
					withYardWall = true,
					withClothesline = true,
				},
			},
		}
	for _, spec in ipairs(row2Specs) do
		buildKampungHouse(
			row2Folder,
			spec.name,
			spec.x1,
			spec.z1,
			spec.x2,
			spec.z2,
			GROUND_Y,
			spec.style
		)
	end

	-- === EAST ROW 3 (Outer Kampung Blocks + Bengkel LAS dan Servis Elektronik, x = 36.2 .. 58.0 m) ===
	local row3Folder = MapUtils.ensureFolder(folder, "KampungEastRow3")

	-- Bengkel LAS dan Servis Elektronik (matching Google Maps NE pin!)
	buildBengkelLasElektronik(row3Folder, 36.2, -53.5, 48.8, -41.5, GROUND_Y)

	local row3Specs: { { name: string, x1: number, z1: number, x2: number, z2: number, style: HouseStyle } } =
		{
			{
				name = "EastR3_N2",
				x1 = 36.5,
				z1 = -64.5,
				x2 = 48.2,
				z2 = -55.4,
				style = {
					roofType = "gable",
					ridgeAlongZ = true,
					facing = "W",
					wallColor = SchoolPalette.Surroundings.HouseWallCream,
				},
			},
			{
				name = "EastR3_N1",
				x1 = 36.5,
				z1 = -39.6,
				x2 = 49.0,
				z2 = -33.2,
				style = {
					roofType = "limasan",
					ridgeAlongZ = false,
					facing = "S",
					wallColor = PALETTE_EXTRA.HouseWallPeach,
					roofColor = PALETTE_EXTRA.HouseRoofAged,
				},
			},
			{
				name = "EastR3_M1",
				x1 = 36.2,
				z1 = -28.4,
				x2 = 48.0,
				z2 = -18.2,
				style = {
					roofType = "limasan",
					ridgeAlongZ = true,
					facing = "W",
					wallColor = PALETTE_EXTRA.HouseWallWhite,
					withYardWall = true,
					withPots = true,
				},
			},
			{
				name = "EastR3_M2",
				x1 = 36.5,
				z1 = -16.0,
				x2 = 49.2,
				z2 = -4.2,
				style = {
					roofType = "limasan",
					ridgeAlongZ = true,
					facing = "W",
					wallColor = SchoolPalette.Surroundings.HouseWallCream,
					roofColor = PALETTE_EXTRA.HouseRoofDarkTile,
					withMotorbike = true,
				},
			},
			{
				name = "EastR3_M3",
				x1 = 36.2,
				z1 = 1.6,
				x2 = 48.6,
				z2 = 11.8,
				style = {
					roofType = "gable",
					ridgeAlongZ = true,
					facing = "W",
					wallColor = PALETTE_EXTRA.HouseWallSage,
					withClothesline = true,
				},
			},
			{
				name = "EastR3_M4",
				x1 = 36.5,
				z1 = 13.8,
				x2 = 48.2,
				z2 = 22.4,
				style = {
					roofType = "limasan",
					ridgeAlongZ = false,
					facing = "S",
					wallColor = PALETTE_EXTRA.HouseWallBlueGrey,
					roofColor = PALETTE_EXTRA.HouseRoofAged,
				},
			},
			{
				name = "EastR3_S1",
				x1 = 36.2,
				z1 = 28.2,
				x2 = 49.0,
				z2 = 39.2,
				style = {
					roofType = "limasan",
					ridgeAlongZ = false,
					facing = "N",
					wallColor = PALETTE_EXTRA.HouseWallOchre,
					withYardWall = true,
				},
			},
			{
				name = "EastR3_S2",
				x1 = 36.5,
				z1 = 41.8,
				x2 = 48.8,
				z2 = 52.8,
				style = {
					roofType = "gable",
					ridgeAlongZ = true,
					facing = "W",
					wallColor = PALETTE_EXTRA.HouseWallPeach,
				},
			},
			{
				name = "EastR4_BackdropN",
				x1 = 50.8,
				z1 = -25.0,
				x2 = 59.5,
				z2 = -14.5,
				style = {
					roofType = "limasan",
					ridgeAlongZ = true,
					facing = "W",
					wallColor = PALETTE_EXTRA.HouseWallWhite,
					roofColor = PALETTE_EXTRA.HouseRoofAged,
				},
			},
			{
				name = "EastR4_BackdropS",
				x1 = 50.8,
				z1 = 5.0,
				x2 = 59.5,
				z2 = 16.5,
				style = {
					roofType = "gable",
					ridgeAlongZ = true,
					facing = "W",
					wallColor = SchoolPalette.Surroundings.HouseWallCream,
				},
			},
		}
	for _, spec in ipairs(row3Specs) do
		buildKampungHouse(
			row3Folder,
			spec.name,
			spec.x1,
			spec.z1,
			spec.x2,
			spec.z2,
			GROUND_Y,
			spec.style
		)
	end
end

-- Refined Courtyard Greenery, Ditch Banana Groves, Village Tropical Trees & Western Horizon Treeline
local function buildVegetation(parent: Folder, bounds: LayoutBounds): ()
	local folder = MapUtils.ensureFolder(parent, "Vegetation")

	-- 1. Slender tapered Glodokan Tiang trees dynamically placed inside East fence (Y = 0.0 m)
	-- Strictly clear of Mushola canopy (z <= musholaZMax), Gate (gerbangZMin..gerbangZMax), Perpustakaan signs & stairs!
	local fenceInnerX = bounds.halamanXMax - 0.85
	local glodokanSpots = {
		{ x = fenceInnerX, z = bounds.halamanZMin + 2.4, s = 0.90 },
		{ x = fenceInnerX, z = bounds.halamanZMin + 7.8, s = 0.94 },
		{ x = fenceInnerX, z = bounds.gerbangZMin - 2.6, s = 0.86 },
		{ x = fenceInnerX, z = bounds.gerbangZMax + 3.4, s = 0.88 },
		{ x = bounds.perpusXMin + 2.2, z = bounds.halamanZMax - 0.95, s = 0.80 },
	}
	for i, sp in ipairs(glodokanSpots) do
		makeGlodokanTree(folder, "Glodokan_" .. tostring(i), sp.x, 0.0, sp.z, sp.s)
	end

	-- 2. Two slender ornamental palms (PalemHalaman, 000858 & 000905) in NE courtyard (Y = 0.0 m)
	makeOrnamentalPalm(
		folder,
		"PalemHalaman_1",
		bounds.halamanXMax - 2.25,
		0.0,
		bounds.halamanZMin + 2.1,
		4.0,
		0.4
	)
	makeOrnamentalPalm(
		folder,
		"PalemHalaman_2",
		bounds.halamanXMax - 2.25,
		0.0,
		bounds.halamanZMin + 5.7,
		3.65,
		1.9
	)

	-- 3. Neat low flowering shrub beds tucked along the inside of the East fence (Y = 0.0 m, clear of gate & signs)
	local shrubBedFolder = MapUtils.ensureFolder(folder, "EastFenceShrubBeds")
	local shrubZs = {
		bounds.halamanZMin + 5.0,
		bounds.halamanZMin + 10.6,
		bounds.gerbangZMax + 1.5,
		bounds.halamanZMax - 1.7,
	}
	local bedFlowers = {
		SchoolPalette.Surroundings.BougainvilleaPink,
		PALETTE_EXTRA.FlowerYellow,
		PALETTE_EXTRA.FlowerRed,
		PALETTE_EXTRA.FlowerPurple,
	}
	for i, sz in ipairs(shrubZs) do
		local sx = bounds.halamanXMax - 0.52
		MapUtils.makeBoxM(
			shrubBedFolder,
			"BedCurb_" .. tostring(i),
			sx - 0.24,
			sz - 0.72,
			sx + 0.24,
			sz + 0.72,
			0.0,
			0.18,
			SchoolPalette.Exterior.StairConcreteRiser,
			SchoolPalette.Materials.Plinth,
			true
		)
		for k = -1, 1 do
			makeBall(
				shrubBedFolder,
				"Shrub_" .. tostring(i) .. "_" .. tostring(k + 2),
				0.48 * STUDS,
				CFrame.new(sx * STUDS, 0.32 * STUDS, (sz + k * 0.40) * STUDS),
				if k == 0 then SchoolPalette.Courtyard.TreeFoliage else PALETTE_EXTRA.FoliageLight,
				SchoolPalette.Materials.Grass,
				false
			)
		end
		makeBall(
			shrubBedFolder,
			"Blossom_" .. tostring(i),
			0.22 * STUDS,
			CFrame.new((sx - 0.05) * STUDS, 0.50 * STUDS, sz * STUDS),
			bedFlowers[i],
			Enum.Material.SmoothPlastic,
			false
		)
	end

	-- 4. Lush banana groves along south irrigation ditch bank & inside lahan_kosong_selatan (000758 & 000809)
	local bananaSpots = {
		-- Along south ditch bank right south of parkiran_sepeda (Y = GROUND_Y)
		{ x = -2.2, y = GROUND_Y, z = bounds.ditchZ2 + 0.75, s = 0.96, yaw = 0.3 },
		{ x = -5.6, y = GROUND_Y, z = bounds.ditchZ2 + 0.90, s = 1.06, yaw = 1.4 },
		{ x = -9.2, y = GROUND_Y, z = bounds.ditchZ2 + 0.70, s = 0.98, yaw = 2.6 },
		{ x = -13.0, y = GROUND_Y, z = bounds.ditchZ2 + 1.05, s = 0.92, yaw = 0.9 },
		-- Inside lahan_kosong_selatan (north & south of Gang Timur)
		{ x = 11.4, y = GROUND_Y, z = 20.6, s = 1.04, yaw = 1.1 },
		{ x = 15.6, y = GROUND_Y, z = 21.2, s = 1.12, yaw = 2.4 },
		{ x = 14.5, y = GROUND_Y, z = 29.5, s = 1.05, yaw = 0.5 },
		{ x = 17.8, y = GROUND_Y, z = 31.8, s = 0.98, yaw = 3.2 },
		-- Between East kampung compounds & south-east gardens
		{ x = 19.6, y = GROUND_Y, z = 47.6, s = 0.96, yaw = 1.8 },
		{ x = 33.4, y = GROUND_Y, z = 39.8, s = 1.02, yaw = 2.1 },
		{ x = 19.6, y = GROUND_Y, z = -31.2, s = 0.94, yaw = 0.7 },
	}
	for i, bs in ipairs(bananaSpots) do
		makeBananaCluster(folder, "PohonPisang_" .. tostring(i), bs.x, bs.y, bs.z, bs.s, bs.yaw)
	end

	-- 5. Lush Mango & Tropical Shade Trees weaving through the Dusun Cimpon village blocks & western treeline
	local shadeTreeSpots = {
		-- Between East Row 1, Row 2, and Row 3 compounds (matching lush green canopy in 01_satelit_google_maps.jpg!)
		{ x = 19.4, y = GROUND_Y, z = -47.5, s = 1.18, yaw = 0.4 },
		{ x = 19.5, y = GROUND_Y, z = -18.5, s = 1.12, yaw = 1.6 },
		{ x = 19.5, y = GROUND_Y, z = -4.0, s = 1.24, yaw = 2.5 },
		{ x = 19.6, y = GROUND_Y, z = 14.5, s = 1.15, yaw = 3.0 },
		{ x = 33.6, y = GROUND_Y, z = -56.0, s = 1.25, yaw = 0.9 },
		{ x = 33.6, y = GROUND_Y, z = -29.0, s = 1.18, yaw = 2.1 },
		{ x = 33.6, y = GROUND_Y, z = -10.5, s = 1.26, yaw = 1.2 },
		{ x = 33.6, y = GROUND_Y, z = 12.0, s = 1.20, yaw = 2.8 },
		{ x = 33.6, y = GROUND_Y, z = 31.5, s = 1.22, yaw = 0.6 },
		{ x = 51.2, y = GROUND_Y, z = -44.0, s = 1.32, yaw = 1.9 },
		{ x = 51.5, y = GROUND_Y, z = -6.0, s = 1.28, yaw = 2.4 },
		{ x = 51.0, y = GROUND_Y, z = 29.0, s = 1.30, yaw = 0.8 },
		{ x = 51.5, y = GROUND_Y, z = 47.0, s = 1.25, yaw = 3.1 },
		-- South-East & South-West residential garden trees (replacing deleted mosque with village greenery!)
		{ x = 14.2, y = GROUND_Y, z = 34.4, s = 1.16, yaw = 1.5 },
		{ x = 20.0, y = GROUND_Y, z = 39.2, s = 1.22, yaw = 2.7 },
		{ x = -17.5, y = GROUND_Y, z = 34.2, s = 1.15, yaw = 0.5 },
		{ x = -5.4, y = GROUND_Y, z = 49.6, s = 1.08, yaw = 1.8 },
		-- North residential garden trees
		{ x = -22.2, y = GROUND_Y, z = -40.5, s = 1.20, yaw = 0.9 },
		{ x = -22.5, y = GROUND_Y, z = -56.0, s = 1.24, yaw = 2.3 },
		{ x = 19.6, y = GROUND_Y, z = -58.5, s = 1.18, yaw = 1.4 },
		-- Rich Western Horizon Treeline behind Sawah Barat (Y = SAWAH_Y)
		{ x = -66.5, y = SAWAH_Y, z = -44.0, s = 1.42, yaw = 0.4 },
		{ x = -68.0, y = SAWAH_Y, z = -26.0, s = 1.48, yaw = 1.7 },
		{ x = -67.0, y = SAWAH_Y, z = -8.0, s = 1.38, yaw = 2.6 },
		{ x = -68.5, y = SAWAH_Y, z = 10.0, s = 1.45, yaw = 0.8 },
		{ x = -66.5, y = SAWAH_Y, z = 28.0, s = 1.40, yaw = 2.1 },
		{ x = -67.5, y = SAWAH_Y, z = 44.0, s = 1.36, yaw = 1.2 },
	}
	for i, ts in ipairs(shadeTreeSpots) do
		makeShadeTree(folder, "ShadeTree_" .. tostring(i), ts.x, ts.y, ts.z, ts.s, ts.yaw)
	end

	-- 6. Tall Coconut Palms rising over the East kampung rooftops, lahan_kosong_selatan & Western sawah horizon
	local palmSpots = {
		-- Behind East houses & lahan_kosong_selatan (matching 000758.png tall palms!)
		{ x = 19.8, y = GROUND_Y, z = -37.0, s = 1.08, yaw = 2.6, lean = 0.22 },
		{ x = 19.6, y = GROUND_Y, z = -23.0, s = 1.14, yaw = 3.1, lean = 0.24 },
		{ x = 19.4, y = GROUND_Y, z = -10.5, s = 1.02, yaw = 2.2, lean = 0.18 },
		{ x = 19.8, y = GROUND_Y, z = 4.6, s = 1.12, yaw = 2.9, lean = 0.22 },
		{ x = 16.8, y = GROUND_Y, z = 19.5, s = 1.16, yaw = 2.5, lean = 0.20 },
		{ x = 19.2, y = GROUND_Y, z = 28.8, s = 1.22, yaw = 2.8, lean = 0.22 },
		{ x = 17.5, y = GROUND_Y, z = 32.8, s = 1.10, yaw = 2.3, lean = 0.18 },
		{ x = 28.5, y = GROUND_Y, z = 54.5, s = 1.16, yaw = 3.3, lean = 0.22 },
		{ x = 35.0, y = GROUND_Y, z = -39.0, s = 1.18, yaw = 2.4, lean = 0.20 },
		{ x = 50.2, y = GROUND_Y, z = -31.0, s = 1.20, yaw = 2.8, lean = 0.22 },
		{ x = 50.5, y = GROUND_Y, z = 18.0, s = 1.15, yaw = 3.0, lean = 0.20 },
		-- Behind North & South neighbor homes
		{ x = -22.8, y = GROUND_Y, z = -34.5, s = 1.08, yaw = 0.8, lean = 0.22 },
		{ x = -23.5, y = GROUND_Y, z = -47.5, s = 1.04, yaw = 1.6, lean = 0.18 },
		{ x = -22.0, y = GROUND_Y, z = 44.0, s = 1.10, yaw = 1.2, lean = 0.20 },
		{ x = 19.5, y = GROUND_Y, z = 55.0, s = 1.12, yaw = 2.5, lean = 0.22 },
		-- Western Sawah horizon coconut palms (Y = SAWAH_Y)
		{ x = -58.5, y = SAWAH_Y, z = -38.0, s = 1.16, yaw = 0.3, lean = 0.22 },
		{ x = -60.0, y = SAWAH_Y, z = -19.0, s = 1.10, yaw = -0.2, lean = 0.24 },
		{ x = -61.5, y = SAWAH_Y, z = 0.0, s = 1.20, yaw = 0.4, lean = 0.20 },
		{ x = -59.5, y = SAWAH_Y, z = 20.0, s = 1.12, yaw = -0.5, lean = 0.22 },
		{ x = -58.0, y = SAWAH_Y, z = 38.0, s = 1.08, yaw = 0.1, lean = 0.20 },
	}
	for i, sp in ipairs(palmSpots) do
		makeCoconutPalm(
			folder,
			"CoconutPalm_" .. tostring(i),
			sp.x,
			sp.y,
			sp.z,
			sp.s,
			sp.yaw,
			sp.lean
		)
	end

	-- 7. Low tropical bush accents along perimeter edges & sawah fringe
	local bushSpots = {
		{ x = bounds.schoolXMin - 0.9, y = SAWAH_Y, z = -22.0, s = 0.95 },
		{ x = bounds.schoolXMin - 0.9, y = SAWAH_Y, z = -6.0, s = 0.92 },
		{ x = bounds.schoolXMin - 0.9, y = SAWAH_Y, z = 12.0, s = 0.96 },
		{ x = bounds.schoolXMin - 0.9, y = SAWAH_Y, z = 26.0, s = 0.90 },
		{ x = bounds.roadX2 + 1.0, y = GROUND_Y, z = -30.5, s = 0.80 },
		{ x = bounds.roadX2 + 1.0, y = GROUND_Y, z = 5.6, s = 0.78 },
		{ x = -16.0, y = GROUND_Y, z = bounds.ditchZ2 + 1.1, s = 1.05 },
		{ x = -22.5, y = GROUND_Y, z = bounds.ditchZ2 + 1.2, s = 1.08 },
	}
	for i, sp in ipairs(bushSpots) do
		makeBushCluster(folder, "Bush_" .. tostring(i), sp.x, sp.y, sp.z, sp.s)
	end
end

local function configureLightingAndStreaming(): ()
	pcall(function()
		Lighting.ClockTime = 7.5
		Lighting.Brightness = 1.85
		Lighting.ColorShift_Top = Color3.fromRGB(255, 240, 210)
		Lighting.ColorShift_Bottom = Color3.fromRGB(165, 190, 215)
		Lighting.Ambient = Color3.fromRGB(110, 120, 128)
		Lighting.OutdoorAmbient = Color3.fromRGB(138, 152, 166)
		Lighting.GlobalShadows = true
		Lighting.ShadowSoftness = 0.25
		Lighting.GeographicLatitude = -8.0
	end)
	pcall(function()
		Lighting.EnvironmentDiffuseScale = 0.45
		Lighting.EnvironmentSpecularScale = 0.30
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
		atm.Density = 0.32
		atm.Offset = 0.13
		atm.Color = Color3.fromRGB(202, 222, 240)
		atm.Decay = Color3.fromRGB(188, 206, 224)
		atm.Glare = 0.15
		atm.Haze = 1.72
		atm.Parent = Lighting
	end)

	pcall(function()
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "NeighborhoodMorningColor"
		cc.Brightness = 0.0
		cc.Contrast = 0.06
		cc.Saturation = 0.08
		cc.TintColor = Color3.fromRGB(255, 250, 242)
		cc.Parent = Lighting
	end)

	pcall(function()
		local bloom = Instance.new("BloomEffect")
		bloom.Name = "NeighborhoodMorningBloom"
		bloom.Intensity = 0.06
		bloom.Size = 18
		bloom.Threshold = 2.5
		bloom.Parent = Lighting
	end)

	pcall(function()
		Workspace.StreamingEnabled = true
	end)
end

function NeighborhoodBuilder.build(parent: Folder, denah: any): ()
	local root = MapUtils.ensureFolder(parent, "Neighborhood")
	local bounds = computeLayoutBounds(denah)

	buildBaseGround(root, bounds)
	buildFrontRoadAndLanes(root, bounds)
	buildSouthIrrigationDitch(root, bounds)
	buildSawahBarat(root, bounds)
	buildNorthNeighborhood(root, denah, bounds)
	buildSouthNeighborhood(root, bounds)
	buildEastNeighborhood(root, denah, bounds)
	buildVegetation(root, bounds)
	configureLightingAndStreaming()
end

return NeighborhoodBuilder
