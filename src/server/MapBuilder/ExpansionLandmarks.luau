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

local ExpansionLandmarks = {}

local STUDS = Config.STUDS_PER_METER
local ROAD_Y: number = Config.ROAD_ELEVATION_M or 0.40
local GROUND_Y: number = ROAD_Y - 0.03

local PALETTE = table.freeze({
	WallWhite = Color3.fromRGB(242, 245, 248),
	AccentBlue = Color3.fromRGB(36, 108, 178),
	DeepBlue = Color3.fromRGB(24, 64, 118),
	LightBlue = Color3.fromRGB(168, 210, 238),
	MetalRoof = Color3.fromRGB(118, 134, 152),
	MetalRoofRidge = Color3.fromRGB(72, 90, 110),
	CanopyBlue = Color3.fromRGB(48, 124, 192),
	PlinthGrey = Color3.fromRGB(92, 96, 100),
	RecessDark = Color3.fromRGB(36, 40, 46),
	Bamboo = Color3.fromRGB(168, 132, 76),
	BambooDark = Color3.fromRGB(124, 92, 48),
	KentonganWood = Color3.fromRGB(112, 68, 36),
	KentonganSlit = Color3.fromRGB(28, 18, 12),
	BucketBlue = Color3.fromRGB(42, 122, 204),
	BucketRed = Color3.fromRGB(198, 62, 54),
	BucketYellow = Color3.fromRGB(228, 184, 48),
	RodColors = table.freeze({
		Color3.fromRGB(42, 46, 52),
		Color3.fromRGB(34, 102, 172),
		Color3.fromRGB(186, 56, 48),
		Color3.fromRGB(46, 136, 82),
		Color3.fromRGB(218, 178, 42),
		Color3.fromRGB(82, 86, 94),
	}),
})

local function makeCylinder(
	parent: Instance,
	name: string,
	lengthM: number,
	diameterM: number,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): Part
	local p = MapUtils.makePart(
		parent,
		name,
		Vector3.new(lengthM * STUDS, diameterM * STUDS, diameterM * STUDS),
		cframe,
		color,
		material,
		canCollide
	)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function makeVerticalCylinder(
	parent: Instance,
	name: string,
	heightM: number,
	diameterM: number,
	centerXM: number,
	baseYM: number,
	centerZM: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): Part
	local cf = CFrame.new(centerXM * STUDS, (baseYM + heightM / 2) * STUDS, centerZM * STUDS)
		* CFrame.Angles(0, 0, math.rad(90))
	return makeCylinder(parent, name, heightM, diameterM, cf, color, material, canCollide)
end

local function buildNanaPancing(parent: Instance, zone: MapUtils.ZoneDef): ()
	local m = zone.meters
	local x1, x2 = m.x_min, m.x_max
	local z1, z2 = m.z_min, m.z_max
	local cx = m.center_x_m
	local floorY = zone.floor_elevation_m or 0.55
	local wallH = zone.height_m or 3.6
	local roofEaveY = floorY + wallH

	local model = Instance.new("Model")
	model.Name = "NanaPancing"
	model:SetAttribute("IsEstimated", true)
	model:SetAttribute("LandmarkInfo", "Nana Pancing (Dusun Cimpon - koordinat estimasi)")
	model.Parent = parent

	-- Footprint plinth & front terrace slab
	local terraceDepth = 2.3
	local frontWallZ = z1 + terraceDepth

	MapUtils.makeBoxM(
		model,
		"PlinthBase",
		x1,
		z1,
		x2,
		z2,
		GROUND_Y,
		floorY - GROUND_Y,
		PALETTE.PlinthGrey,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Terrace tiled apron
	MapUtils.makeBoxM(
		model,
		"TerraceSlab",
		x1 + 0.1,
		z1 + 0.05,
		x2 - 0.1,
		frontWallZ,
		floorY,
		0.05,
		SchoolPalette.Exterior.TerracePillarWhite,
		SchoolPalette.Materials.Ceramic,
		true
	)

	-- Entry step along road-facing north edge (-Z)
	MapUtils.makeBoxM(
		model,
		"FrontStep",
		cx - 2.6,
		z1 - 0.35,
		cx + 2.6,
		z1,
		GROUND_Y,
		(floorY - GROUND_Y) * 0.55,
		SchoolPalette.Exterior.StairConcreteTread,
		SchoolPalette.Materials.Stair,
		true
	)

	-- Main kiosk body (clean white walls)
	local bx1, bx2 = x1 + 0.35, x2 - 0.35
	local bz1, bz2 = frontWallZ, z2 - 0.35
	MapUtils.makeBoxM(
		model,
		"KioskBody",
		bx1,
		bz1,
		bx2,
		bz2,
		floorY,
		wallH,
		PALETTE.WallWhite,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Blue lower dado band along front & sides
	MapUtils.makeBoxM(
		model,
		"DadoBand",
		bx1 - 0.04,
		bz1 - 0.04,
		bx2 + 0.04,
		bz2 + 0.04,
		floorY,
		0.95,
		PALETTE.AccentBlue,
		SchoolPalette.Materials.Wall,
		false
	)

	-- Blue upper trim fascia band under eave
	MapUtils.makeBoxM(
		model,
		"UpperFasciaBand",
		bx1 - 0.06,
		bz1 - 0.06,
		bx2 + 0.06,
		bz2 + 0.06,
		roofEaveY - 0.35,
		0.35,
		PALETTE.DeepBlue,
		SchoolPalette.Materials.Wall,
		false
	)

	-- Pitched metal roof (Enum.Material.Metal, NOT CorrugatedMetal)
	MapUtils.makeGableRoof(
		model,
		"KioskRoof",
		bx1,
		bz1,
		bx2,
		bz2,
		roofEaveY,
		1.35,
		0.55,
		false,
		PALETTE.MetalRoof,
		PALETTE.MetalRoofRidge,
		Enum.Material.Metal
	)

	-- Front shop facade details (facing -Z toward road)
	local doorX = bx1 + 2.1
	MapUtils.makeBoxM(
		model,
		"ShopDoorFrame",
		doorX - 0.65,
		bz1 - 0.08,
		doorX + 0.65,
		bz1 + 0.02,
		floorY,
		2.25,
		PALETTE.DeepBlue,
		SchoolPalette.Materials.Iron,
		false
	)
	MapUtils.makeBoxM(
		model,
		"ShopDoor",
		doorX - 0.55,
		bz1 - 0.1,
		doorX + 0.55,
		bz1 - 0.02,
		floorY + 0.04,
		2.12,
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.Wood,
		false
	)

	-- Display window & service counter on right/east half of front wall
	local winCenterX = cx + 1.4
	local winW = 4.2
	local winBottomY = floorY + 0.95
	MapUtils.makeBoxM(
		model,
		"DisplayRecess",
		winCenterX - winW / 2,
		bz1 - 0.06,
		winCenterX + winW / 2,
		bz1 + 0.02,
		winBottomY,
		1.35,
		PALETTE.RecessDark,
		SchoolPalette.Materials.Wall,
		false
	)
	MapUtils.makeWindow(
		model,
		"FrontDisplayWindow",
		CFrame.new(winCenterX * STUDS, (winBottomY + 0.675) * STUDS, (bz1 - 0.08) * STUDS),
		winW,
		1.35
	)
	-- Counter ledge below display window
	MapUtils.makeBoxM(
		model,
		"CounterLedge",
		winCenterX - winW / 2 - 0.15,
		bz1 - 0.45,
		winCenterX + winW / 2 + 0.15,
		bz1,
		winBottomY - 0.12,
		0.14,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)

	-- Small side windows for architectural polish
	MapUtils.makeWindow(
		model,
		"SideWindowWest",
		CFrame.new((bx1 - 0.05) * STUDS, (floorY + 1.65) * STUDS, (bz1 + 3.6) * STUDS)
			* CFrame.Angles(0, math.rad(90), 0),
		1.8,
		1.15
	)
	MapUtils.makeWindow(
		model,
		"SideWindowEast",
		CFrame.new((bx2 + 0.05) * STUDS, (floorY + 1.65) * STUDS, (bz1 + 3.6) * STUDS)
			* CFrame.Angles(0, math.rad(90), 0),
		1.8,
		1.15
	)

	-- Front terrace metal canopy (sloping gently toward -Z)
	local canopyEaveY = floorY + 2.65
	local canopyBackY = floorY + 3.05
	local canopyDepth = terraceDepth + 0.45
	local slopeLen = math.sqrt(canopyDepth * canopyDepth + (canopyBackY - canopyEaveY) ^ 2)
	local slopeAngle = math.atan2(canopyBackY - canopyEaveY, canopyDepth)

	MapUtils.makePart(
		model,
		"TerraceCanopy",
		Vector3.new((x2 - x1 - 0.1) * STUDS, 0.1 * STUDS, slopeLen * STUDS),
		CFrame.new(
			cx * STUDS,
			((canopyEaveY + canopyBackY) / 2) * STUDS,
			(bz1 - canopyDepth / 2) * STUDS
		) * CFrame.Angles(-slopeAngle, 0, 0),
		PALETTE.CanopyBlue,
		Enum.Material.Metal,
		true
	)

	-- 4 vertical terrace canopy support posts
	local postXs = { x1 + 0.45, cx - 2.3, cx + 2.3, x2 - 0.45 }
	for i, px in ipairs(postXs) do
		MapUtils.makeBoxM(
			model,
			"CanopyPost_" .. tostring(i),
			px - 0.06,
			z1 + 0.25,
			px + 0.06,
			z1 + 0.37,
			floorY + 0.05,
			canopyEaveY - floorY - 0.05,
			PALETTE.DeepBlue,
			SchoolPalette.Materials.Iron,
			true
		)
	end

	-- Prominent fascia signboard above the canopy edge (facing -Z toward road)
	local signBoard = MapUtils.makeSign(
		model,
		"NanaPancingSign",
		Vector3.new(6.2 * STUDS, 1.15 * STUDS, 0.14 * STUDS),
		CFrame.new(cx * STUDS, (canopyEaveY + 0.58) * STUDS, (z1 - 0.12) * STUDS),
		PALETTE.AccentBlue,
		PALETTE.WallWhite,
		"NANA PANCING\nAlat & Umpan Pancing",
		Enum.NormalId.Front,
		Enum.Font.GothamBold
	)
	signBoard:SetAttribute("IsEstimated", true)
	signBoard:SetAttribute("LandmarkInfo", "Nana Pancing (Dusun Cimpon - koordinat estimasi)")
	applySignImage(
		signBoard,
		Enum.NormalId.Front,
		AssetIds.BannersDanPapan.papan_nana_pancing,
		Color3.fromRGB(37, 83, 104)
	)

	-- Decorative light-blue border strip behind sign
	MapUtils.makeBoxM(
		model,
		"SignBackingFrame",
		cx - 3.2,
		z1 - 0.07,
		cx + 3.2,
		z1 + 0.02,
		canopyEaveY - 0.05,
		1.26,
		PALETTE.LightBlue,
		SchoolPalette.Materials.Aluminum,
		false
	)

	-- Upright fishing rod display rack on the west side of the front terrace
	local rackFolder = Instance.new("Model")
	rackFolder.Name = "FishingRodRack"
	rackFolder.Parent = model

	local rackX1 = x1 + 1.15
	local rackX2 = x1 + 3.15
	local rackZ = bz1 - 0.95
	local rackBaseY = floorY + 0.05

	-- Rack base & upper rail
	MapUtils.makeBoxM(
		rackFolder,
		"RackBase",
		rackX1,
		rackZ - 0.22,
		rackX2,
		rackZ + 0.22,
		rackBaseY,
		0.1,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		rackFolder,
		"RackLeftPost",
		rackX1 + 0.05,
		rackZ - 0.06,
		rackX1 + 0.15,
		rackZ + 0.06,
		rackBaseY + 0.1,
		1.05,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		rackFolder,
		"RackRightPost",
		rackX2 - 0.15,
		rackZ - 0.06,
		rackX2 - 0.05,
		rackZ + 0.06,
		rackBaseY + 0.1,
		1.05,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		rackFolder,
		"RackTopRail",
		rackX1,
		rackZ - 0.08,
		rackX2,
		rackZ + 0.08,
		rackBaseY + 1.0,
		0.1,
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.Wood,
		false
	)

	-- 6 upright fishing rods with cork handles
	local rodCount = #PALETTE.RodColors
	for i = 1, rodCount do
		local t = (i - 0.5) / rodCount
		local rx = rackX1 + 0.22 + t * (rackX2 - rackX1 - 0.44)
		local rodColor = PALETTE.RodColors[i]
		local rodHeight = 1.95 + (i % 3) * 0.22
		-- Cork handle
		makeVerticalCylinder(
			rackFolder,
			"RodHandle_" .. tostring(i),
			0.35,
			0.055,
			rx,
			rackBaseY + 0.1,
			rackZ,
			PALETTE.Bamboo,
			SchoolPalette.Materials.Wood,
			false
		)
		-- Main shaft
		makeVerticalCylinder(
			rackFolder,
			"RodShaft_" .. tostring(i),
			rodHeight - 0.35,
			0.032,
			rx,
			rackBaseY + 0.45,
			rackZ,
			rodColor,
			Enum.Material.Metal,
			false
		)
	end

	-- 3 colored bait buckets clustered on the east side of the terrace
	local bucketDefs = {
		{
			name = "BaitBucket_Blue",
			x = x2 - 1.35,
			z = bz1 - 0.85,
			color = PALETTE.BucketBlue,
			h = 0.46,
			d = 0.38,
		},
		{
			name = "BaitBucket_Red",
			x = x2 - 1.92,
			z = bz1 - 0.72,
			color = PALETTE.BucketRed,
			h = 0.42,
			d = 0.34,
		},
		{
			name = "BaitBucket_Yellow",
			x = x2 - 1.62,
			z = bz1 - 1.32,
			color = PALETTE.BucketYellow,
			h = 0.38,
			d = 0.32,
		},
	}
	for _, b in ipairs(bucketDefs) do
		makeVerticalCylinder(
			model,
			b.name,
			b.h,
			b.d,
			b.x,
			floorY + 0.05,
			b.z,
			b.color,
			Enum.Material.SmoothPlastic,
			true
		)
		-- Rim lid accent
		makeVerticalCylinder(
			model,
			b.name .. "_Rim",
			0.04,
			b.d + 0.03,
			b.x,
			floorY + 0.05 + b.h,
			b.z,
			PALETTE.WallWhite,
			Enum.Material.SmoothPlastic,
			false
		)
	end
end

local function buildPosRonda(parent: Instance, zone: MapUtils.ZoneDef): ()
	local m = zone.meters
	local x1, x2 = m.x_min, m.x_max
	local z1, z2 = m.z_min, m.z_max
	local cx = m.center_x_m
	local baseFloorY = zone.floor_elevation_m or 0.50
	local deckTopY = baseFloorY + 0.45
	local eaveY = GROUND_Y + (zone.height_m or 2.8)

	local model = Instance.new("Model")
	model.Name = "PosRondaCimpon"
	model:SetAttribute("IsEstimated", true)
	model:SetAttribute("LandmarkInfo", "Pos Ronda Cimpon (Dusun Cimpon - koordinat estimasi)")
	model.Parent = parent

	-- Concrete anchor pad on ground
	MapUtils.makeBoxM(
		model,
		"AnchorPad",
		x1 - 0.15,
		z1 - 0.15,
		x2 + 0.15,
		z2 + 0.15,
		GROUND_Y,
		0.1,
		PALETTE.PlinthGrey,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Elevated wooden/bamboo platform deck
	local px1, px2 = x1 + 0.25, x2 - 0.25
	local pz1, pz2 = z1 + 0.25, z2 - 0.25
	MapUtils.makeBoxM(
		model,
		"PlatformSkirt",
		px1 + 0.2,
		pz1 + 0.2,
		px2 - 0.2,
		pz2 - 0.2,
		GROUND_Y + 0.1,
		deckTopY - (GROUND_Y + 0.1) - 0.12,
		PALETTE.BambooDark,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		model,
		"PlatformDeck",
		px1,
		pz1,
		px2,
		pz2,
		deckTopY - 0.12,
		0.12,
		PALETTE.Bamboo,
		SchoolPalette.Materials.WoodPlanks,
		true
	)

	-- Front wooden entry step facing road (-Z)
	MapUtils.makeBoxM(
		model,
		"EntryStep",
		cx - 0.85,
		pz1 - 0.4,
		cx + 0.85,
		pz1,
		GROUND_Y + 0.1,
		(deckTopY - GROUND_Y - 0.1) * 0.5,
		PALETTE.BambooDark,
		SchoolPalette.Materials.WoodPlanks,
		true
	)

	-- 4 corner timber posts rising from anchor pad to eave
	local postSize = 0.18
	local corners = {
		{ name = "Post_NW", x = px1 + postSize / 2, z = pz1 + postSize / 2 },
		{ name = "Post_NE", x = px2 - postSize / 2, z = pz1 + postSize / 2 },
		{ name = "Post_SW", x = px1 + postSize / 2, z = pz2 - postSize / 2 },
		{ name = "Post_SE", x = px2 - postSize / 2, z = pz2 - postSize / 2 },
	}
	for _, c in ipairs(corners) do
		MapUtils.makeBoxM(
			model,
			c.name,
			c.x - postSize / 2,
			c.z - postSize / 2,
			c.x + postSize / 2,
			c.z + postSize / 2,
			GROUND_Y + 0.1,
			eaveY - (GROUND_Y + 0.1),
			SchoolPalette.Exterior.WoodFrame,
			SchoolPalette.Materials.Wood,
			true
		)
	end

	-- Top perimeter eave beams
	MapUtils.makeBoxM(
		model,
		"BeamNorth",
		px1,
		pz1,
		px2,
		pz1 + 0.14,
		eaveY - 0.16,
		0.16,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makeBoxM(
		model,
		"BeamSouth",
		px1,
		pz2 - 0.14,
		px2,
		pz2,
		eaveY - 0.16,
		0.16,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makeBoxM(
		model,
		"BeamWest",
		px1,
		pz1,
		px1 + 0.14,
		pz2,
		eaveY - 0.16,
		0.16,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makeBoxM(
		model,
		"BeamEast",
		px2 - 0.14,
		pz1,
		px2,
		pz2,
		eaveY - 0.16,
		0.16,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)

	-- Low backrest rails on West, East, and South sides (open front on North/-Z)
	local railY = deckTopY + 0.42
	MapUtils.makeBoxM(
		model,
		"BackRailSouth",
		px1 + 0.15,
		pz2 - 0.12,
		px2 - 0.15,
		pz2 - 0.04,
		railY,
		0.12,
		PALETTE.BambooDark,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		model,
		"BackRailWest",
		px1 + 0.04,
		pz1 + 0.15,
		px1 + 0.12,
		pz2 - 0.15,
		railY,
		0.12,
		PALETTE.BambooDark,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		model,
		"BackRailEast",
		px2 - 0.12,
		pz1 + 0.15,
		px2 - 0.04,
		pz2 - 0.15,
		railY,
		0.12,
		PALETTE.BambooDark,
		SchoolPalette.Materials.Wood,
		true
	)
	-- Lower horizontal rail bar
	MapUtils.makeBoxM(
		model,
		"BackRailSouthLow",
		px1 + 0.15,
		pz2 - 0.11,
		px2 - 0.15,
		pz2 - 0.05,
		deckTopY + 0.18,
		0.08,
		PALETTE.BambooDark,
		SchoolPalette.Materials.Wood,
		false
	)

	-- Terracotta pitched gable roof
	MapUtils.makeGableRoof(
		model,
		"PosRondaRoof",
		px1,
		pz1,
		px2,
		pz2,
		eaveY,
		1.05,
		0.55,
		false,
		SchoolPalette.Exterior.RoofTerracotta,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)

	-- Hanging wooden kentongan drum on front-east side
	local kentonganX = px2 - 0.72
	local kentonganZ = pz1 + 0.08
	local kentonganTopY = eaveY - 0.62
	-- Hanging rope/wire
	makeVerticalCylinder(
		model,
		"KentonganRope",
		0.48,
		0.03,
		kentonganX,
		kentonganTopY,
		kentonganZ,
		PALETTE.BambooDark,
		SchoolPalette.Materials.Wood,
		false
	)
	-- Main hollow-looking wooden drum
	makeVerticalCylinder(
		model,
		"KentonganDrum",
		0.68,
		0.22,
		kentonganX,
		kentonganTopY - 0.68,
		kentonganZ,
		PALETTE.KentonganWood,
		SchoolPalette.Materials.Wood,
		false
	)
	-- Vertical slit indicator on north face
	MapUtils.makeBoxM(
		model,
		"KentonganSlit",
		kentonganX - 0.025,
		kentonganZ - 0.115,
		kentonganX + 0.025,
		kentonganZ - 0.08,
		kentonganTopY - 0.56,
		0.42,
		PALETTE.KentonganSlit,
		SchoolPalette.Materials.Wood,
		false
	)
	-- Small wooden mallet hanging beside it
	makeVerticalCylinder(
		model,
		"KentonganMallet",
		0.32,
		0.045,
		kentonganX - 0.22,
		kentonganTopY - 0.52,
		kentonganZ,
		PALETTE.Bamboo,
		SchoolPalette.Materials.Wood,
		false
	)

	-- Small sign mounted under front eave facing -Z
	local posRondaSign = MapUtils.makeSign(
		model,
		"PosRondaSign",
		Vector3.new(2.2 * STUDS, 0.42 * STUDS, 0.08 * STUDS),
		CFrame.new((cx - 0.25) * STUDS, (eaveY - 0.12) * STUDS, (pz1 - 0.08) * STUDS),
		SchoolPalette.Exterior.SignBackground,
		SchoolPalette.Exterior.SignTextBlue,
		"POS RONDA CIMPON",
		Enum.NormalId.Front,
		Enum.Font.GothamBold
	)
	applySignImage(
		posRondaSign,
		Enum.NormalId.Front,
		AssetIds.BannersDanPapan.papan_pos_ronda,
		Color3.fromRGB(28, 78, 48)
	)
end

local function buildDirectionalSignpost(parent: Instance): ()
	local sx = 5.4
	local sz = 35.4

	local model = Instance.new("Model")
	model.Name = "PertigaanSignpost"
	model:SetAttribute("IsEstimated", true)
	model:SetAttribute("LandmarkInfo", "Penunjuk arah pertigaan Dusun Cimpon Selatan")
	model.Parent = parent

	-- Concrete base collar
	makeVerticalCylinder(
		model,
		"SignpostBase",
		0.22,
		0.36,
		sx,
		GROUND_Y,
		sz,
		PALETTE.PlinthGrey,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Wooden vertical post
	MapUtils.makeBoxM(
		model,
		"SignpostPole",
		sx - 0.07,
		sz - 0.07,
		sx + 0.07,
		sz + 0.07,
		GROUND_Y + 0.15,
		2.55,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)

	local signText = "← SDN CIMPON | → TOKO MBAK SATI / NANA PANCING"
	local boardY = GROUND_Y + 2.32
	local boardSize = Vector3.new(3.15 * STUDS, 0.56 * STUDS, 0.1 * STUDS)
	local boardCf = CFrame.new(sx * STUDS, boardY * STUDS, (sz - 0.09) * STUDS)

	MapUtils.makeSign(
		model,
		"SignBoardFront",
		boardSize,
		boardCf,
		SchoolPalette.Exterior.WoodDoor,
		PALETTE.WallWhite,
		signText,
		Enum.NormalId.Front,
		Enum.Font.GothamBold
	)

	-- Mirror sign on the back side for players approaching from the south
	MapUtils.makeSign(
		model,
		"SignBoardBack",
		boardSize,
		boardCf * CFrame.new(0, 0, 0.18 * STUDS) * CFrame.Angles(0, math.rad(180), 0),
		SchoolPalette.Exterior.WoodDoor,
		PALETTE.WallWhite,
		signText,
		Enum.NormalId.Front,
		Enum.Font.GothamBold
	)
end

function ExpansionLandmarks.build(parent: Folder, expandedDenah: any): ()
	local folder = MapUtils.ensureFolder(parent, "Landmarks")

	local nanaZone = MapUtils.getZoneById(expandedDenah, "nana_pancing")
	if nanaZone then
		buildNanaPancing(folder, nanaZone)
	end

	local posRondaZone = MapUtils.getZoneById(expandedDenah, "pos_ronda_cimpon")
	if posRondaZone then
		buildPosRonda(folder, posRondaZone)
	end

	buildDirectionalSignpost(folder)
end

return ExpansionLandmarks
