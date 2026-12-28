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

type ZoneDef = MapUtils.ZoneDef

local ExpansionShops = {}

local STUDS = Config.STUDS_PER_METER
local GROUND_BASE_Y = 0.0

local function makeCylinder(
	parent: Instance,
	name: string,
	radiusM: number,
	heightM: number,
	centerM: Vector3,
	color: Color3,
	material: Enum.Material,
	horizontalAlongX: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	-- Roblox Cylinder length axis is local X
	p.Size = Vector3.new(heightM * STUDS, radiusM * 2 * STUDS, radiusM * 2 * STUDS)
	local cf = CFrame.new(centerM.X * STUDS, centerM.Y * STUDS, centerM.Z * STUDS)
	if not horizontalAlongX then
		cf = cf * CFrame.Angles(0, 0, math.pi / 2)
	end
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Material = material
	p.Parent = parent
	return p
end

local function makeWoodenBench(
	parent: Instance,
	name: string,
	cx: number,
	cz: number,
	baseY: number,
	lengthM: number
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local wood = SchoolPalette.Exterior.WoodFrame
	local mat = SchoolPalette.Materials.Wood
	local seatY = baseY + 0.44
	local halfL = lengthM / 2

	MapUtils.makeBoxM(
		model,
		"Seat",
		cx - halfL,
		cz - 0.22,
		cx + halfL,
		cz + 0.22,
		seatY,
		0.07,
		wood,
		mat,
		true
	)
	MapUtils.makeBoxM(
		model,
		"LegL",
		cx - halfL + 0.12,
		cz - 0.18,
		cx - halfL + 0.22,
		cz + 0.18,
		baseY,
		0.44,
		wood,
		mat,
		true
	)
	MapUtils.makeBoxM(
		model,
		"LegR",
		cx + halfL - 0.22,
		cz - 0.18,
		cx + halfL - 0.12,
		cz + 0.18,
		baseY,
		0.44,
		wood,
		mat,
		true
	)
end

local function makeScooter(parent: Instance, cx: number, cz: number, baseY: number)
	local model = Instance.new("Model")
	model.Name = "ParkedScooter"
	model.Parent = parent

	local bodyColor = Color3.fromRGB(38, 108, 178)
	local darkColor = Color3.fromRGB(36, 38, 42)
	local metalMat = SchoolPalette.Materials.Iron
	local bodyMat = Enum.Material.SmoothPlastic

	-- Oriented roughly along X (front wheel towards -X)
	makeCylinder(
		model,
		"FrontWheel",
		0.24,
		0.12,
		Vector3.new(cx - 0.56, baseY + 0.24, cz),
		darkColor,
		SchoolPalette.Materials.Paving,
		true
	)
	makeCylinder(
		model,
		"RearWheel",
		0.24,
		0.12,
		Vector3.new(cx + 0.56, baseY + 0.24, cz),
		darkColor,
		SchoolPalette.Materials.Paving,
		true
	)
	-- Step-through deck
	MapUtils.makeBoxM(
		model,
		"Deck",
		cx - 0.36,
		cz - 0.18,
		cx + 0.30,
		cz + 0.18,
		baseY + 0.26,
		0.12,
		darkColor,
		bodyMat,
		true
	)
	-- Rear body & seat
	MapUtils.makeBoxM(
		model,
		"RearBody",
		cx + 0.12,
		cz - 0.20,
		cx + 0.72,
		cz + 0.20,
		baseY + 0.38,
		0.36,
		bodyColor,
		bodyMat,
		true
	)
	MapUtils.makeBoxM(
		model,
		"Seat",
		cx + 0.02,
		cz - 0.16,
		cx + 0.62,
		cz + 0.16,
		baseY + 0.74,
		0.10,
		darkColor,
		Enum.Material.Fabric,
		false
	)
	-- Front apron / leg shield
	MapUtils.makeBoxM(
		model,
		"FrontShield",
		cx - 0.60,
		cz - 0.19,
		cx - 0.30,
		cz + 0.19,
		baseY + 0.36,
		0.68,
		bodyColor,
		bodyMat,
		true
	)
	-- Handlebar
	MapUtils.makeBoxM(
		model,
		"Handlebar",
		cx - 0.48,
		cz - 0.32,
		cx - 0.40,
		cz + 0.32,
		baseY + 1.04,
		0.07,
		darkColor,
		metalMat,
		false
	)
	-- Headlight accent
	MapUtils.makeBoxM(
		model,
		"Headlight",
		cx - 0.63,
		cz - 0.10,
		cx - 0.58,
		cz + 0.10,
		baseY + 0.90,
		0.12,
		Color3.fromRGB(246, 244, 218),
		Enum.Material.SmoothPlastic,
		false
	)
end

local function buildTokoMbakSati(parent: Folder, zone: ZoneDef)
	local mz = zone.meters
	local floorY = zone.floor_elevation_m or 0.55
	local wallH = zone.height_m
	local x1, x2 = mz.x_min, mz.x_max
	local z1, z2 = mz.z_min, mz.z_max

	-- Building sits on the south side of pertigaan_cimpon_selatan, facing north (-Z)
	local bx1, bx2 = x1 + 0.6, x2 - 0.6
	local bz1, bz2 = z1 + 2.2, z2 - 0.6
	local bcx = (bx1 + bx2) / 2

	local model = Instance.new("Model")
	model.Name = "TokoMbakSati"
	model:SetAttribute("IsEstimated", true)
	model:SetAttribute("LandmarkInfo", "Toko Mbak Sati (Dusun Cimpon - koordinat estimasi)")
	model:SetAttribute("ZoneId", zone.id)
	model.Parent = parent

	local creamWall = Color3.fromRGB(242, 236, 214)
	local mintTrim = SchoolPalette.Exterior.MintWall
	local awningBlue = Color3.fromRGB(36, 134, 198)
	local awningGreen = Color3.fromRGB(52, 168, 98)

	-- Apron / plinth extending down to ground
	MapUtils.makeBoxM(
		model,
		"PlinthApron",
		x1,
		z1,
		x2,
		z2,
		GROUND_BASE_Y,
		floorY - GROUND_BASE_Y,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Main exterior-only body (cream upper, mint lower wainscot on front)
	MapUtils.makeBoxM(
		model,
		"MainWalls",
		bx1,
		bz1,
		bx2,
		bz2,
		floorY,
		wallH,
		creamWall,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		model,
		"FrontMintWainscot",
		bx1 - 0.04,
		bz1 - 0.06,
		bx2 + 0.04,
		bz1 + 0.06,
		floorY,
		1.05,
		mintTrim,
		SchoolPalette.Materials.Wall,
		false
	)

	-- Front wooden shop door panel behind counter
	MapUtils.makeBoxM(
		model,
		"ShopDoor",
		bcx - 1.1,
		bz1 - 0.08,
		bcx + 1.1,
		bz1 + 0.04,
		floorY,
		2.25,
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.Wood,
		true
	)

	-- Terracotta pitched gable roof (ridge along X)
	MapUtils.makeGableRoof(
		model,
		"GableRoof",
		bx1,
		bz1,
		bx2,
		bz2,
		floorY + wallH,
		1.65,
		0.55,
		false,
		SchoolPalette.Exterior.RoofTerracotta,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)

	-- Bright blue/green front awning canopy projecting over the veranda (-Z)
	local awningDepth = 2.05
	local awningZ = bz1 - awningDepth / 2
	local awningY = floorY + 2.55
	local awningW = (bx2 - bx1) + 0.6
	local awningPart = MapUtils.makePart(
		model,
		"FrontAwning",
		Vector3.new(awningW * STUDS, 0.14 * STUDS, awningDepth * STUDS),
		CFrame.new(bcx * STUDS, awningY * STUDS, awningZ * STUDS) * CFrame.Angles(-0.22, 0, 0),
		awningBlue,
		Enum.Material.SmoothPlastic,
		true
	)
	awningPart.Name = "FrontAwning"

	-- Alternating green stripe valence along front edge of awning
	MapUtils.makeBoxM(
		model,
		"AwningValenceGreen",
		bx1 - 0.3,
		bz1 - awningDepth - 0.04,
		bx2 + 0.3,
		bz1 - awningDepth + 0.08,
		floorY + 2.18,
		0.22,
		awningGreen,
		Enum.Material.SmoothPlastic,
		false
	)

	-- Awning support posts
	MapUtils.makeBoxM(
		model,
		"AwningPostL",
		bx1 + 0.15,
		bz1 - awningDepth + 0.10,
		bx1 + 0.27,
		bz1 - awningDepth + 0.22,
		floorY,
		2.32,
		SchoolPalette.Exterior.FenceBlackTrim,
		SchoolPalette.Materials.Iron,
		true
	)
	MapUtils.makeBoxM(
		model,
		"AwningPostR",
		bx2 - 0.27,
		bz1 - awningDepth + 0.10,
		bx2 - 0.15,
		bz1 - awningDepth + 0.22,
		floorY,
		2.32,
		SchoolPalette.Exterior.FenceBlackTrim,
		SchoolPalette.Materials.Iron,
		true
	)

	-- Signboard facing North (-Z, Enum.NormalId.Front)
	local signW = 5.4
	local signH = 1.05
	local signBoard = MapUtils.makeSign(
		model,
		"SignTokoMbakSati",
		Vector3.new(signW * STUDS, signH * STUDS, 0.14 * STUDS),
		CFrame.new(bcx * STUDS, (floorY + 2.86) * STUDS, (bz1 - awningDepth - 0.02) * STUDS),
		Color3.fromRGB(24, 108, 72),
		Color3.fromRGB(252, 248, 224),
		"TOKO MBAK SATI\nKelontong & Harian",
		Enum.NormalId.Front,
		Enum.Font.GothamBold
	)
	signBoard:SetAttribute("IsEstimated", true)
	applySignImage(
		signBoard,
		Enum.NormalId.Front,
		AssetIds.BannersDanPapan.papan_toko_mbak_sati,
		Color3.fromRGB(24, 108, 72)
	)
	local etX1, etX2 = bcx - 3.6, bcx - 0.6
	local etZ1, etZ2 = bz1 - 0.85, bz1 - 0.20
	MapUtils.makeBoxM(
		model,
		"EtalaseBase",
		etX1,
		etZ1,
		etX2,
		etZ2,
		floorY,
		0.45,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		model,
		"EtalaseGlass",
		etX1 + 0.05,
		etZ1 + 0.04,
		etX2 - 0.05,
		etZ2 - 0.04,
		floorY + 0.45,
		0.72,
		SchoolPalette.Exterior.WindowGlass,
		SchoolPalette.Materials.Glass,
		true,
		0.45
	)
	MapUtils.makeBoxM(
		model,
		"EtalaseTopFrame",
		etX1,
		etZ1,
		etX2,
		etZ2,
		floorY + 1.17,
		0.06,
		SchoolPalette.Exterior.GalvalumSilver,
		SchoolPalette.Materials.Aluminum,
		false
	)
	-- Simple snack/goods boxes inside etalase
	MapUtils.makeBoxM(
		model,
		"Goods1",
		etX1 + 0.25,
		etZ1 + 0.18,
		etX1 + 0.95,
		etZ2 - 0.18,
		floorY + 0.46,
		0.28,
		Color3.fromRGB(228, 86, 56),
		Enum.Material.SmoothPlastic,
		false
	)
	MapUtils.makeBoxM(
		model,
		"Goods2",
		etX1 + 1.15,
		etZ1 + 0.18,
		etX1 + 1.85,
		etZ2 - 0.18,
		floorY + 0.46,
		0.34,
		Color3.fromRGB(242, 198, 52),
		Enum.Material.SmoothPlastic,
		false
	)
	MapUtils.makeBoxM(
		model,
		"Goods3",
		etX1 + 2.05,
		etZ1 + 0.18,
		etX1 + 2.75,
		etZ2 - 0.18,
		floorY + 0.46,
		0.24,
		Color3.fromRGB(58, 168, 92),
		Enum.Material.SmoothPlastic,
		false
	)

	-- Rack for blue water gallons & green 3kg LPG gas cylinders (east side of veranda)
	local rkX1, rkX2 = bcx + 1.6, bcx + 4.0
	local rkZ1, rkZ2 = bz1 - 0.85, bz1 - 0.22
	MapUtils.makeBoxM(
		model,
		"UtilityRackShelf",
		rkX1,
		rkZ1,
		rkX2,
		rkZ2,
		floorY + 0.02,
		0.08,
		SchoolPalette.Exterior.FenceBlackTrim,
		SchoolPalette.Materials.Iron,
		true
	)
	MapUtils.makeBoxM(
		model,
		"UtilityRackMid",
		rkX1,
		rkZ1,
		rkX2,
		rkZ2,
		floorY + 0.68,
		0.06,
		SchoolPalette.Exterior.FenceBlackTrim,
		SchoolPalette.Materials.Iron,
		true
	)
	-- 3 blue water gallons on top shelf
	local gallonColor = Color3.fromRGB(48, 146, 224)
	for i = 0, 2 do
		local gx = rkX1 + 0.45 + i * 0.72
		makeCylinder(
			model,
			"WaterGallon_" .. tostring(i + 1),
			0.18,
			0.48,
			Vector3.new(gx, floorY + 0.98, (rkZ1 + rkZ2) / 2),
			gallonColor,
			Enum.Material.SmoothPlastic,
			false
		)
	end
	-- 2 green 3kg gas cylinders on bottom shelf
	local gasColor = Color3.fromRGB(114, 186, 68)
	for i = 0, 1 do
		local gx = rkX1 + 0.62 + i * 0.96
		makeCylinder(
			model,
			"GasCylinder_" .. tostring(i + 1),
			0.16,
			0.34,
			Vector3.new(gx, floorY + 0.27, (rkZ1 + rkZ2) / 2),
			gasColor,
			SchoolPalette.Materials.Iron,
			false
		)
	end

	-- Wooden bench outside on the west front apron
	makeWoodenBench(model, "FrontBench", x1 + 1.9, z1 + 1.0, floorY, 1.8)

	-- Simple parked scooter silhouette near the east front corner
	makeScooter(model, x2 - 1.5, z1 + 0.95, floorY)
end

local function buildWarungPojokCimpon(parent: Folder, zone: ZoneDef)
	local mz = zone.meters
	local floorY = zone.floor_elevation_m or 0.5
	local wallH = zone.height_m
	local x1, x2 = mz.x_min, mz.x_max
	local z1, z2 = mz.z_min, mz.z_max

	-- Building sits on the south side of pertigaan_cimpon_selatan, facing north (-Z)
	local bx1, bx2 = x1 + 0.6, x2 - 0.6
	local bz1, bz2 = z1 + 2.2, z2 - 0.6
	local bcx = (bx1 + bx2) / 2

	local model = Instance.new("Model")
	model.Name = "WarungPojokCimpon"
	model:SetAttribute("IsEstimated", true)
	model:SetAttribute("LandmarkInfo", "Warung Pojok Cimpon (Dusun Cimpon - koordinat estimasi)")
	model:SetAttribute("ZoneId", zone.id)
	model.Parent = parent

	local warmYellow = Color3.fromRGB(242, 204, 96)
	local terracottaWall = Color3.fromRGB(192, 94, 58)
	local metalAwningColor = Color3.fromRGB(178, 186, 194)

	-- Concrete apron / plinth down to ground
	MapUtils.makeBoxM(
		model,
		"PlinthApron",
		x1,
		z1,
		x2,
		z2,
		GROUND_BASE_Y,
		floorY - GROUND_BASE_Y,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Exterior-only main walls (warm yellow upper, terracotta wainscot)
	MapUtils.makeBoxM(
		model,
		"MainWalls",
		bx1,
		bz1,
		bx2,
		bz2,
		floorY,
		wallH,
		warmYellow,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		model,
		"TerracottaWainscot",
		bx1 - 0.04,
		bz1 - 0.05,
		bx2 + 0.04,
		bz2 + 0.04,
		floorY,
		1.0,
		terracottaWall,
		SchoolPalette.Materials.Wall,
		false
	)

	-- Serving window counter on front wall
	MapUtils.makeBoxM(
		model,
		"ServingCounter",
		bcx - 1.9,
		bz1 - 0.45,
		bcx + 1.9,
		bz1 + 0.04,
		floorY + 0.92,
		0.10,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		model,
		"ServingWindowBack",
		bcx - 1.8,
		bz1 - 0.06,
		bcx + 1.8,
		bz1 + 0.02,
		floorY + 1.02,
		1.12,
		Color3.fromRGB(58, 44, 34),
		SchoolPalette.Materials.Wood,
		false
	)

	-- Terracotta pitched gable roof (ridge along X)
	MapUtils.makeGableRoof(
		model,
		"GableRoof",
		bx1,
		bz1,
		bx2,
		bz2,
		floorY + wallH,
		1.45,
		0.5,
		false,
		SchoolPalette.Exterior.RoofTerracotta,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)

	-- Corrugated-style metal awning (Enum.Material.Metal with subtle rib strips)
	local awningDepth = 2.0
	local awningZ = bz1 - awningDepth / 2
	local awningY = floorY + 2.38
	local awningW = (bx2 - bx1) + 0.4
	local awningCf = CFrame.new(bcx * STUDS, awningY * STUDS, awningZ * STUDS)
		* CFrame.Angles(-0.20, 0, 0)
	MapUtils.makePart(
		model,
		"MetalAwning",
		Vector3.new(awningW * STUDS, 0.10 * STUDS, awningDepth * STUDS),
		awningCf,
		metalAwningColor,
		Enum.Material.Metal,
		true
	)
	for i = -3, 3 do
		local ribOffset = i * (awningW / 7.5)
		MapUtils.makePart(
			model,
			"AwningRib_" .. tostring(i + 4),
			Vector3.new(0.09 * STUDS, 0.05 * STUDS, awningDepth * STUDS),
			awningCf * CFrame.new(ribOffset * STUDS, 0.06 * STUDS, 0),
			Color3.fromRGB(150, 158, 166),
			Enum.Material.Metal,
			false
		)
	end

	-- Metal awning posts
	MapUtils.makeBoxM(
		model,
		"AwningPostL",
		bx1 + 0.12,
		bz1 - awningDepth + 0.08,
		bx1 + 0.22,
		bz1 - awningDepth + 0.18,
		floorY,
		2.18,
		SchoolPalette.Exterior.FenceBlackTrim,
		SchoolPalette.Materials.Iron,
		true
	)
	MapUtils.makeBoxM(
		model,
		"AwningPostR",
		bx2 - 0.22,
		bz1 - awningDepth + 0.08,
		bx2 - 0.12,
		bz1 - awningDepth + 0.18,
		floorY,
		2.18,
		SchoolPalette.Exterior.FenceBlackTrim,
		SchoolPalette.Materials.Iron,
		true
	)

	-- Sideboard menu sign facing North (-Z)
	local signBoard = MapUtils.makeSign(
		model,
		"SignWarungPojok",
		Vector3.new(4.8 * STUDS, 1.0 * STUDS, 0.14 * STUDS),
		CFrame.new(bcx * STUDS, (floorY + 2.68) * STUDS, (bz1 - awningDepth - 0.02) * STUDS),
		terracottaWall,
		Color3.fromRGB(255, 244, 210),
		"WARUNG POJOK CIMPON\nJajanan & Minuman",
		Enum.NormalId.Front,
		Enum.Font.GothamBold
	)
	signBoard:SetAttribute("IsEstimated", true)
	applySignImage(
		signBoard,
		Enum.NormalId.Front,
		AssetIds.BannersDanPapan.papan_warung_pojok,
		Color3.fromRGB(20, 56, 40)
	)
	local tblX = bcx - 0.6
	local tblZ = z1 + 1.15
	MapUtils.makeBoxM(
		model,
		"DiningTableTop",
		tblX - 1.0,
		tblZ - 0.36,
		tblX + 1.0,
		tblZ + 0.36,
		floorY + 0.72,
		0.07,
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		model,
		"DiningTableLegL",
		tblX - 0.85,
		tblZ - 0.24,
		tblX - 0.75,
		tblZ + 0.24,
		floorY,
		0.72,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		model,
		"DiningTableLegR",
		tblX + 0.75,
		tblZ - 0.24,
		tblX + 0.85,
		tblZ + 0.24,
		floorY,
		0.72,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)
	makeWoodenBench(model, "DiningBench", tblX, tblZ - 0.62, floorY, 1.9)

	-- Trash bin near east front corner
	makeCylinder(
		model,
		"TrashBin",
		0.22,
		0.62,
		Vector3.new(x2 - 1.0, floorY + 0.31, z1 + 0.85),
		Color3.fromRGB(48, 128, 66),
		Enum.Material.SmoothPlastic,
		false
	)
	makeCylinder(
		model,
		"TrashBinLid",
		0.24,
		0.08,
		Vector3.new(x2 - 1.0, floorY + 0.64, z1 + 0.85),
		SchoolPalette.Exterior.FenceBlackTrim,
		Enum.Material.SmoothPlastic,
		false
	)
end

function ExpansionShops.build(parent: Folder, expandedDenah: any)
	local folder = MapUtils.ensureFolder(parent, "ExpansionShops")

	local tokoZone = MapUtils.getZoneById(expandedDenah, "toko_mbak_sati")
	if tokoZone then
		buildTokoMbakSati(folder, tokoZone)
	end

	local warungZone = MapUtils.getZoneById(expandedDenah, "warung_pojok_cimpon")
	if warungZone then
		buildWarungPojokCimpon(folder, warungZone)
	end
end

return ExpansionShops
