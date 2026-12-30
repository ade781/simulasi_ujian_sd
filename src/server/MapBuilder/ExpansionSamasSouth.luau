--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local ExpansionSamasSouth = {}

local STUDS = Config.STUDS_PER_METER
local ROAD_Y: number = Config.ROAD_ELEVATION_M or 0.40
local GROUND_Y: number = ROAD_Y - 0.03

local PALETTE = table.freeze({
	-- Mie Ayam & Bakso Merapi 2 (warm red & cream)
	MerapiWallCream = Color3.fromRGB(244, 232, 210),
	MerapiRed = Color3.fromRGB(178, 46, 38),
	MerapiRedDark = Color3.fromRGB(134, 32, 26),
	MerapiSignBg = Color3.fromRGB(168, 36, 30),
	MerapiSignText = Color3.fromRGB(254, 240, 198),
	MerapiGold = Color3.fromRGB(224, 178, 62),
	-- Bangunan Antara Sati & Nana (neutral sage/cream narrow ruko)
	AntaraWall = Color3.fromRGB(222, 224, 212),
	AntaraDado = Color3.fromRGB(118, 132, 120),
	AntaraTrim = Color3.fromRGB(82, 92, 86),
	AntaraRoof = Color3.fromRGB(128, 108, 96),
	AntaraRoofRidge = Color3.fromRGB(92, 74, 64),
	-- Toko Putra Cell (bright blue & white)
	CellWallWhite = Color3.fromRGB(244, 248, 252),
	CellBlue = Color3.fromRGB(22, 108, 206),
	CellBlueDeep = Color3.fromRGB(14, 64, 142),
	CellCyanTrim = Color3.fromRGB(84, 186, 242),
	CellRoof = Color3.fromRGB(108, 128, 148),
	CellRoofRidge = Color3.fromRGB(64, 82, 102),
	-- Rumah Messi Cluster (Bantul village houses)
	VillageCream = Color3.fromRGB(238, 228, 206),
	VillageDado = Color3.fromRGB(166, 152, 132),
	VillagePaleBlue = Color3.fromRGB(204, 222, 232),
	VillageBlueDado = Color3.fromRGB(114, 144, 162),
	VillageFence = Color3.fromRGB(186, 184, 174),
	VillageFenceCap = Color3.fromRGB(124, 118, 110),
	-- Shared
	PlinthGrey = Color3.fromRGB(96, 100, 104),
	ConcreteApron = Color3.fromRGB(166, 166, 162),
	WindowGlass = Color3.fromRGB(162, 198, 216),
	DoorWood = Color3.fromRGB(118, 76, 44),
	FrameDark = Color3.fromRGB(72, 50, 34),
	MetalDark = Color3.fromRGB(58, 64, 72),
})

type Bounds = {
	x1: number,
	z1: number,
	x2: number,
	z2: number,
}

local function getBounds(
	denah: any,
	id: string,
	dx1: number,
	dz1: number,
	dx2: number,
	dz2: number
): Bounds
	if denah and type(denah.zones) == "table" then
		local z = MapUtils.getZoneById(denah, id)
		if z and z.meters then
			return {
				x1 = z.meters.x_min,
				z1 = z.meters.z_min,
				x2 = z.meters.x_max,
				z2 = z.meters.z_max,
			}
		end
	end
	return { x1 = dx1, z1 = dz1, x2 = dx2, z2 = dz2 }
end

local function makeBox(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	baseY: number,
	heightM: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	castShadow: boolean?
): Part
	local p =
		MapUtils.makeBoxM(parent, name, x1, z1, x2, z2, baseY, heightM, color, material, canCollide)
	p.CastShadow = if castShadow == nil then canCollide else castShadow
	return p
end

local function makeRoof(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	eaveY: number,
	pitchH: number,
	overhang: number,
	ridgeAlongZ: boolean,
	color: Color3,
	ridgeColor: Color3,
	material: Enum.Material
): Model
	local roof = MapUtils.makeGableRoof(
		parent,
		name,
		x1,
		z1,
		x2,
		z2,
		eaveY,
		pitchH,
		overhang,
		ridgeAlongZ,
		color,
		ridgeColor,
		material
	)
	for _, desc in ipairs(roof:GetDescendants()) do
		if desc:IsA("BasePart") then
			desc.CanCollide = false
			desc.CastShadow = false
		end
	end
	return roof
end

local function addWindow(
	parent: Instance,
	name: string,
	cx: number,
	bottomY: number,
	zFront: number,
	widthM: number,
	heightM: number,
	frameColor: Color3,
	facingZ: boolean?
): ()
	local isZ = if facingZ == nil then true else facingZ
	local d = 0.08
	if isZ then
		makeBox(
			parent,
			name .. "_Frame",
			cx - widthM / 2,
			zFront - d / 2,
			cx + widthM / 2,
			zFront + d / 2,
			bottomY,
			heightM,
			frameColor,
			SchoolPalette.Materials.Wood,
			false,
			false
		)
		local glass = makeBox(
			parent,
			name .. "_Glass",
			cx - widthM / 2 + 0.1,
			zFront + 0.02,
			cx + widthM / 2 - 0.1,
			zFront + 0.06,
			bottomY + 0.1,
			heightM - 0.2,
			PALETTE.WindowGlass,
			SchoolPalette.Materials.Glass,
			false,
			false
		)
		glass.Transparency = 0.35
		makeBox(
			parent,
			name .. "_Mullion",
			cx - 0.04,
			zFront + 0.03,
			cx + 0.04,
			zFront + 0.08,
			bottomY + 0.06,
			heightM - 0.12,
			frameColor,
			SchoolPalette.Materials.Wood,
			false,
			false
		)
	else
		makeBox(
			parent,
			name .. "_Frame",
			zFront - d / 2,
			cx - widthM / 2,
			zFront + d / 2,
			cx + widthM / 2,
			bottomY,
			heightM,
			frameColor,
			SchoolPalette.Materials.Wood,
			false,
			false
		)
		local glass = makeBox(
			parent,
			name .. "_Glass",
			zFront - 0.06,
			cx - widthM / 2 + 0.1,
			zFront + 0.06,
			cx + widthM / 2 - 0.1,
			bottomY + 0.1,
			heightM - 0.2,
			PALETTE.WindowGlass,
			SchoolPalette.Materials.Glass,
			false,
			false
		)
		glass.Transparency = 0.35
		makeBox(
			parent,
			name .. "_Mullion",
			zFront - 0.08,
			cx - 0.04,
			zFront + 0.08,
			cx + 0.04,
			bottomY + 0.06,
			heightM - 0.12,
			frameColor,
			SchoolPalette.Materials.Wood,
			false,
			false
		)
	end
end

local function addDoor(
	parent: Instance,
	name: string,
	cx: number,
	floorY: number,
	zFront: number,
	widthM: number,
	heightM: number,
	frameColor: Color3,
	doorColor: Color3
): ()
	makeBox(
		parent,
		name .. "_Frame",
		cx - widthM / 2 - 0.08,
		zFront - 0.03,
		cx + widthM / 2 + 0.08,
		zFront + 0.07,
		floorY,
		heightM + 0.08,
		frameColor,
		SchoolPalette.Materials.Wood,
		false,
		false
	)
	makeBox(
		parent,
		name .. "_Panel",
		cx - widthM / 2,
		zFront + 0.02,
		cx + widthM / 2,
		zFront + 0.10,
		floorY + 0.02,
		heightM - 0.02,
		doorColor,
		SchoolPalette.Materials.Wood,
		false,
		false
	)
end

local function makeSlopedCanopy(
	parent: Instance,
	name: string,
	x1: number,
	x2: number,
	backZ: number,
	frontZ: number,
	backY: number,
	frontY: number,
	color: Color3,
	material: Enum.Material
): Part
	local depth = math.abs(frontZ - backZ)
	local dy = backY - frontY
	local slopeLen = math.sqrt(depth * depth + dy * dy)
	local angle = math.atan2(dy, depth)
	local cx = (x1 + x2) / 2
	local cz = (backZ + frontZ) / 2
	local cy = (backY + frontY) / 2
	local p = MapUtils.makePart(
		parent,
		name,
		Vector3.new((x2 - x1) * STUDS, 0.10 * STUDS, slopeLen * STUDS),
		CFrame.new(cx * STUDS, cy * STUDS, cz * STUDS) * CFrame.Angles(angle, 0, 0),
		color,
		material,
		false
	)
	p.CastShadow = false
	return p
end

local function buildMieAyamBaksoMerapi2(parent: Folder, denah: any): ()
	local b = getBounds(denah, "mie_ayam_bakso_merapi_2", 34.0, 78.5, 55.5, 94.0)
	local r = getBounds(denah, "mie_ayam_merapi_belakang", 41.0, 68.5, 56.5, 76.5)

	local model = Instance.new("Model")
	model.Name = "MieAyamBaksoMerapi2"
	local landmarkInfo = "Mie Ayam & Bakso Merapi 2 (Jl. Samas Kretek)"
	model:SetAttribute("LandmarkInfo", landmarkInfo)
	model:SetAttribute("ZoneId", "mie_ayam_bakso_merapi_2")
	model.Parent = parent

	local floorY = ROAD_Y + 0.18
	local wallH = 3.8
	local eaveY = floorY + wallH
	local terraceDepth = 2.8
	local frontWallZ = b.z2 - terraceDepth
	local cx = (b.x1 + b.x2) / 2

	-- Main plinth & terrace
	makeBox(
		model,
		"Plinth",
		b.x1,
		b.z1,
		b.x2,
		b.z2,
		GROUND_Y,
		floorY - GROUND_Y,
		PALETTE.PlinthGrey,
		SchoolPalette.Materials.Plinth,
		true,
		false
	)
	makeBox(
		model,
		"TerraceSlab",
		b.x1 + 0.15,
		frontWallZ,
		b.x2 - 0.15,
		b.z2 - 0.05,
		floorY,
		0.04,
		PALETTE.ConcreteApron,
		SchoolPalette.Materials.Ceramic,
		true,
		false
	)
	makeBox(
		model,
		"FrontStep",
		cx - 4.0,
		b.z2,
		cx + 4.0,
		b.z2 + 0.35,
		GROUND_Y,
		(floorY - GROUND_Y) * 0.55,
		PALETTE.ConcreteApron,
		SchoolPalette.Materials.Stair,
		true,
		false
	)

	-- Main building shell (warm cream + red bands)
	local bx1, bx2 = b.x1 + 0.4, b.x2 - 0.4
	local bz1, bz2 = b.z1 + 0.3, frontWallZ
	makeBox(
		model,
		"MainBody",
		bx1,
		bz1,
		bx2,
		bz2,
		floorY,
		wallH,
		PALETTE.MerapiWallCream,
		SchoolPalette.Materials.Wall,
		true,
		true
	)
	makeBox(
		model,
		"LowerRedBand",
		bx1 - 0.04,
		bz1 - 0.04,
		bx2 + 0.04,
		bz2 + 0.04,
		floorY,
		1.0,
		PALETTE.MerapiRed,
		SchoolPalette.Materials.Wall,
		false,
		false
	)
	makeBox(
		model,
		"UpperRedFascia",
		bx1 - 0.06,
		bz1 - 0.06,
		bx2 + 0.06,
		bz2 + 0.06,
		eaveY - 0.42,
		0.42,
		PALETTE.MerapiRedDark,
		SchoolPalette.Materials.Wall,
		false,
		false
	)

	makeRoof(
		model,
		"MainRoof",
		bx1,
		bz1,
		bx2,
		bz2,
		eaveY,
		1.85,
		0.65,
		false,
		SchoolPalette.Exterior.RoofTerracotta,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)

	-- Front canopy facing +Z
	local canopyFrontY = floorY + 2.7
	local canopyBackY = floorY + 3.2
	makeSlopedCanopy(
		model,
		"TerraceCanopy",
		b.x1 + 0.1,
		b.x2 - 0.1,
		bz2,
		b.z2 + 0.45,
		canopyBackY,
		canopyFrontY,
		PALETTE.MerapiRed,
		Enum.Material.Metal
	)

	local postXs = { b.x1 + 0.6, cx - 4.2, cx + 4.2, b.x2 - 0.6 }
	for i, px in ipairs(postXs) do
		makeBox(
			model,
			"CanopyPost_" .. tostring(i),
			px - 0.07,
			b.z2 - 0.36,
			px + 0.07,
			b.z2 - 0.22,
			floorY + 0.04,
			canopyFrontY - floorY - 0.04,
			PALETTE.MerapiRedDark,
			SchoolPalette.Materials.Iron,
			true,
			true
		)
	end

	-- Signboard facing South (+Z)
	makeBox(
		model,
		"SignBacking",
		cx - 4.6,
		b.z2 + 0.02,
		cx + 4.6,
		b.z2 + 0.10,
		canopyFrontY - 0.08,
		1.42,
		PALETTE.MerapiGold,
		SchoolPalette.Materials.Aluminum,
		false,
		false
	)
	local signBoard = MapUtils.makeSign(
		model,
		"MerapiSign",
		Vector3.new(8.9 * STUDS, 1.24 * STUDS, 0.12 * STUDS),
		CFrame.new(cx * STUDS, (canopyFrontY + 0.63) * STUDS, (b.z2 + 0.16) * STUDS),
		PALETTE.MerapiSignBg,
		PALETTE.MerapiSignText,
		"MIE AYAM & BAKSO\nMERAPI 2",
		Enum.NormalId.Back,
		Enum.Font.GothamBold
	)
	signBoard.CastShadow = false
	signBoard:SetAttribute("LandmarkInfo", landmarkInfo)

	-- Facade door, windows, and serving counter
	addDoor(model, "MainDoor", cx, floorY, bz2, 1.7, 2.35, PALETTE.FrameDark, PALETTE.DoorWood)
	addWindow(model, "FrontWinWest", b.x1 + 4.6, floorY + 1.0, bz2, 3.8, 1.35, PALETTE.FrameDark)
	addWindow(model, "FrontWinEast", b.x2 - 4.6, floorY + 1.0, bz2, 3.8, 1.35, PALETTE.FrameDark)
	makeBox(
		model,
		"ServingCounter",
		b.x2 - 6.7,
		bz2,
		b.x2 - 2.5,
		bz2 + 0.55,
		floorY + 0.04,
		0.88,
		PALETTE.MerapiRedDark,
		SchoolPalette.Materials.Wood,
		true,
		false
	)
	makeBox(
		model,
		"ServingCounterTop",
		b.x2 - 6.8,
		bz2,
		b.x2 - 2.4,
		bz2 + 0.62,
		floorY + 0.92,
		0.08,
		PALETTE.MerapiWallCream,
		SchoolPalette.Materials.Ceramic,
		false,
		false
	)
	addWindow(
		model,
		"SideWinWest",
		(bz1 + bz2) / 2,
		floorY + 1.3,
		bx1,
		2.6,
		1.2,
		PALETTE.FrameDark,
		false
	)
	addWindow(
		model,
		"SideWinEast",
		(bz1 + bz2) / 2,
		floorY + 1.3,
		bx2,
		2.6,
		1.2,
		PALETTE.FrameDark,
		false
	)

	-- Rear wing (mie_ayam_merapi_belakang)
	local rx1, rx2 = r.x1 + 0.3, r.x2 - 0.3
	local rz1, rz2 = r.z1 + 0.25, r.z2 - 0.2
	local rearH = 3.2
	makeBox(
		model,
		"RearPlinth",
		r.x1,
		r.z1,
		r.x2,
		r.z2,
		GROUND_Y,
		floorY - GROUND_Y,
		PALETTE.PlinthGrey,
		SchoolPalette.Materials.Plinth,
		true,
		false
	)
	makeBox(
		model,
		"RearBody",
		rx1,
		rz1,
		rx2,
		rz2,
		floorY,
		rearH,
		PALETTE.MerapiWallCream,
		SchoolPalette.Materials.Wall,
		true,
		true
	)
	makeBox(
		model,
		"RearDado",
		rx1 - 0.03,
		rz1 - 0.03,
		rx2 + 0.03,
		rz2 + 0.03,
		floorY,
		0.85,
		PALETTE.MerapiRed,
		SchoolPalette.Materials.Wall,
		false,
		false
	)
	makeRoof(
		model,
		"RearRoof",
		rx1,
		rz1,
		rx2,
		rz2,
		floorY + rearH,
		1.35,
		0.5,
		false,
		SchoolPalette.Exterior.RoofTerracotta,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)
	-- Breezeway connector between rear wing and main building (flush between plinths)
	if b.z1 > r.z2 then
		makeBox(
			model,
			"ConnectorSlab",
			rx1 + 2.0,
			r.z2,
			bx2 - 0.8,
			b.z1,
			GROUND_Y,
			floorY - GROUND_Y,
			PALETTE.ConcreteApron,
			SchoolPalette.Materials.Concrete,
			true,
			false
		)
	end
	makeBox(
		model,
		"ConnectorCanopy",
		rx1 + 1.8,
		rz2 - 0.1,
		bx2 - 0.6,
		bz1 + 0.1,
		floorY + 2.75,
		0.1,
		PALETTE.MerapiRedDark,
		Enum.Material.Metal,
		false,
		false
	)
	addDoor(
		model,
		"RearSideDoor",
		(rx1 + rx2) / 2,
		floorY,
		rz2,
		1.2,
		2.1,
		PALETTE.FrameDark,
		PALETTE.DoorWood
	)
end

local function buildBangunanAntaraSatiNana(parent: Folder, denah: any): ()
	local b = getBounds(denah, "bangunan_antara_sati_nana", 83.5, 82.5, 89.5, 94.5)

	local model = Instance.new("Model")
	model.Name = "BangunanAntaraSatiNana"
	model:SetAttribute("ZoneId", "bangunan_antara_sati_nana")
	model.Parent = parent

	local floorY = ROAD_Y + 0.14
	local wallH = 3.6
	local terraceDepth = 2.0
	local frontWallZ = b.z2 - terraceDepth
	local cx = (b.x1 + b.x2) / 2

	makeBox(
		model,
		"Plinth",
		b.x1,
		b.z1,
		b.x2,
		b.z2,
		GROUND_Y,
		floorY - GROUND_Y,
		PALETTE.PlinthGrey,
		SchoolPalette.Materials.Plinth,
		true,
		false
	)
	makeBox(
		model,
		"TerraceSlab",
		b.x1 + 0.1,
		frontWallZ,
		b.x2 - 0.1,
		b.z2 - 0.05,
		floorY,
		0.04,
		PALETTE.ConcreteApron,
		SchoolPalette.Materials.Ceramic,
		true,
		false
	)
	makeBox(
		model,
		"FrontStep",
		cx - 1.8,
		b.z2,
		cx + 1.8,
		b.z2 + 0.3,
		GROUND_Y,
		(floorY - GROUND_Y) * 0.55,
		PALETTE.ConcreteApron,
		SchoolPalette.Materials.Stair,
		true,
		false
	)

	local bx1, bx2 = b.x1 + 0.25, b.x2 - 0.25
	local bz1, bz2 = b.z1 + 0.25, frontWallZ
	makeBox(
		model,
		"Body",
		bx1,
		bz1,
		bx2,
		bz2,
		floorY,
		wallH,
		PALETTE.AntaraWall,
		SchoolPalette.Materials.Wall,
		true,
		true
	)
	makeBox(
		model,
		"LowerDado",
		bx1 - 0.03,
		bz1 - 0.03,
		bx2 + 0.03,
		bz2 + 0.03,
		floorY,
		0.9,
		PALETTE.AntaraDado,
		SchoolPalette.Materials.Wall,
		false,
		false
	)
	makeBox(
		model,
		"UpperTrim",
		bx1 - 0.05,
		bz1 - 0.05,
		bx2 + 0.05,
		bz2 + 0.05,
		floorY + wallH - 0.3,
		0.3,
		PALETTE.AntaraTrim,
		SchoolPalette.Materials.Wall,
		false,
		false
	)

	makeRoof(
		model,
		"Roof",
		bx1,
		bz1,
		bx2,
		bz2,
		floorY + wallH,
		1.25,
		0.45,
		true,
		PALETTE.AntaraRoof,
		PALETTE.AntaraRoofRidge,
		SchoolPalette.Materials.Roof
	)

	local awningFrontY = floorY + 2.55
	makeSlopedCanopy(
		model,
		"FrontAwning",
		b.x1 + 0.1,
		b.x2 - 0.1,
		bz2,
		b.z2 + 0.3,
		floorY + 2.9,
		awningFrontY,
		PALETTE.AntaraTrim,
		Enum.Material.Metal
	)
	for i, px in ipairs({ b.x1 + 0.35, b.x2 - 0.35 }) do
		makeBox(
			model,
			"AwningPost_" .. tostring(i),
			px - 0.05,
			b.z2 - 0.3,
			px + 0.05,
			b.z2 - 0.2,
			floorY + 0.04,
			awningFrontY - floorY - 0.04,
			PALETTE.MetalDark,
			SchoolPalette.Materials.Iron,
			true,
			true
		)
	end

	addDoor(model, "Door", bx1 + 1.45, floorY, bz2, 1.15, 2.2, PALETTE.FrameDark, PALETTE.DoorWood)
	addWindow(model, "FrontWindow", bx2 - 1.75, floorY + 1.0, bz2, 1.9, 1.25, PALETTE.FrameDark)
end

local function buildTokoPutraCell(parent: Folder, denah: any): ()
	local b = getBounds(denah, "toko_putra_cell", 106.5, 83.0, 122.0, 94.5)

	local model = Instance.new("Model")
	model.Name = "TokoPutraCell"
	local landmarkInfo = "Toko Putra Cell — Pulsa & Aksesoris (Jl. Samas Kretek)"
	model:SetAttribute("LandmarkInfo", landmarkInfo)
	model:SetAttribute("ZoneId", "toko_putra_cell")
	model.Parent = parent

	local floorY = ROAD_Y + 0.16
	local wallH = 3.7
	local eaveY = floorY + wallH
	local terraceDepth = 2.4
	local frontWallZ = b.z2 - terraceDepth
	local cx = (b.x1 + b.x2) / 2

	makeBox(
		model,
		"Plinth",
		b.x1,
		b.z1,
		b.x2,
		b.z2,
		GROUND_Y,
		floorY - GROUND_Y,
		PALETTE.PlinthGrey,
		SchoolPalette.Materials.Plinth,
		true,
		false
	)
	makeBox(
		model,
		"TerraceSlab",
		b.x1 + 0.12,
		frontWallZ,
		b.x2 - 0.12,
		b.z2 - 0.05,
		floorY,
		0.04,
		PALETTE.CellWallWhite,
		SchoolPalette.Materials.Ceramic,
		true,
		false
	)
	makeBox(
		model,
		"FrontStep",
		cx - 3.2,
		b.z2,
		cx + 3.2,
		b.z2 + 0.35,
		GROUND_Y,
		(floorY - GROUND_Y) * 0.55,
		PALETTE.ConcreteApron,
		SchoolPalette.Materials.Stair,
		true,
		false
	)

	local bx1, bx2 = b.x1 + 0.35, b.x2 - 0.35
	local bz1, bz2 = b.z1 + 0.3, frontWallZ
	makeBox(
		model,
		"Body",
		bx1,
		bz1,
		bx2,
		bz2,
		floorY,
		wallH,
		PALETTE.CellWallWhite,
		SchoolPalette.Materials.Wall,
		true,
		true
	)
	makeBox(
		model,
		"LowerBlueBand",
		bx1 - 0.04,
		bz1 - 0.04,
		bx2 + 0.04,
		bz2 + 0.04,
		floorY,
		0.92,
		PALETTE.CellBlue,
		SchoolPalette.Materials.Wall,
		false,
		false
	)
	makeBox(
		model,
		"UpperBlueFascia",
		bx1 - 0.06,
		bz1 - 0.06,
		bx2 + 0.06,
		bz2 + 0.06,
		eaveY - 0.4,
		0.4,
		PALETTE.CellBlueDeep,
		SchoolPalette.Materials.Wall,
		false,
		false
	)
	-- Side accent pilasters on front facade
	makeBox(
		model,
		"AccentStripeWest",
		bx1 - 0.05,
		bz2 - 0.45,
		bx1 + 0.65,
		bz2 + 0.08,
		floorY,
		wallH,
		PALETTE.CellBlue,
		SchoolPalette.Materials.Wall,
		false,
		false
	)
	makeBox(
		model,
		"AccentStripeEast",
		bx2 - 0.65,
		bz2 - 0.45,
		bx2 + 0.05,
		bz2 + 0.08,
		floorY,
		wallH,
		PALETTE.CellBlue,
		SchoolPalette.Materials.Wall,
		false,
		false
	)

	makeRoof(
		model,
		"Roof",
		bx1,
		bz1,
		bx2,
		bz2,
		eaveY,
		1.45,
		0.55,
		false,
		PALETTE.CellRoof,
		PALETTE.CellRoofRidge,
		Enum.Material.Metal
	)

	local canopyFrontY = floorY + 2.65
	makeSlopedCanopy(
		model,
		"TerraceCanopy",
		b.x1 + 0.1,
		b.x2 - 0.1,
		bz2,
		b.z2 + 0.4,
		floorY + 3.1,
		canopyFrontY,
		PALETTE.CellBlue,
		Enum.Material.Metal
	)

	local postXs = { b.x1 + 0.55, cx - 3.2, cx + 3.2, b.x2 - 0.55 }
	for i, px in ipairs(postXs) do
		makeBox(
			model,
			"CanopyPost_" .. tostring(i),
			px - 0.06,
			b.z2 - 0.36,
			px + 0.06,
			b.z2 - 0.24,
			floorY + 0.04,
			canopyFrontY - floorY - 0.04,
			PALETTE.CellBlueDeep,
			SchoolPalette.Materials.Iron,
			true,
			true
		)
	end

	-- Signboard facing South (+Z)
	makeBox(
		model,
		"SignBacking",
		cx - 4.1,
		b.z2 + 0.02,
		cx + 4.1,
		b.z2 + 0.10,
		canopyFrontY - 0.06,
		1.32,
		PALETTE.CellCyanTrim,
		SchoolPalette.Materials.Aluminum,
		false,
		false
	)
	local signBoard = MapUtils.makeSign(
		model,
		"PutraCellSign",
		Vector3.new(7.9 * STUDS, 1.16 * STUDS, 0.12 * STUDS),
		CFrame.new(cx * STUDS, (canopyFrontY + 0.60) * STUDS, (b.z2 + 0.16) * STUDS),
		PALETTE.CellBlue,
		PALETTE.CellWallWhite,
		"TOKO PUTRA CELL\nPulsa & Aksesoris",
		Enum.NormalId.Back,
		Enum.Font.GothamBold
	)
	signBoard.CastShadow = false
	signBoard:SetAttribute("LandmarkInfo", landmarkInfo)

	-- Shopfront door, display windows & counter ledge
	addDoor(model, "ShopDoor", cx, floorY, bz2, 1.6, 2.3, PALETTE.CellBlueDeep, PALETTE.WindowGlass)
	addWindow(
		model,
		"DisplayWinWest",
		b.x1 + 3.8,
		floorY + 0.92,
		bz2,
		3.3,
		1.4,
		PALETTE.CellBlueDeep
	)
	addWindow(
		model,
		"DisplayWinEast",
		b.x2 - 3.8,
		floorY + 0.92,
		bz2,
		3.3,
		1.4,
		PALETTE.CellBlueDeep
	)
	makeBox(
		model,
		"CounterLedge",
		b.x1 + 2.0,
		bz2,
		b.x1 + 5.6,
		bz2 + 0.45,
		floorY + 0.85,
		0.12,
		PALETTE.CellCyanTrim,
		SchoolPalette.Materials.Ceramic,
		false,
		false
	)
	addWindow(
		model,
		"SideWinWest",
		(bz1 + bz2) / 2,
		floorY + 1.25,
		bx1,
		2.2,
		1.15,
		PALETTE.CellBlueDeep,
		false
	)
end

local function buildVillageHouseShell(
	parent: Instance,
	prefix: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	wallColor: Color3,
	dadoColor: Color3
): ()
	local floorY = ROAD_Y + 0.12
	local wallH = 3.2
	local eaveY = floorY + wallH
	local terraceDepth = 1.9
	local frontWallZ = z2 - terraceDepth
	local cx = (x1 + x2) / 2

	makeBox(
		parent,
		prefix .. "_Plinth",
		x1,
		z1,
		x2,
		z2,
		GROUND_Y,
		floorY - GROUND_Y,
		PALETTE.PlinthGrey,
		SchoolPalette.Materials.Plinth,
		true,
		false
	)
	makeBox(
		parent,
		prefix .. "_Terrace",
		x1 + 0.1,
		frontWallZ,
		x2 - 0.1,
		z2 - 0.05,
		floorY,
		0.04,
		PALETTE.ConcreteApron,
		SchoolPalette.Materials.Ceramic,
		true,
		false
	)

	local bx1, bx2 = x1 + 0.25, x2 - 0.25
	local bz1, bz2 = z1 + 0.25, frontWallZ
	makeBox(
		parent,
		prefix .. "_Body",
		bx1,
		bz1,
		bx2,
		bz2,
		floorY,
		wallH,
		wallColor,
		SchoolPalette.Materials.Wall,
		true,
		true
	)
	makeBox(
		parent,
		prefix .. "_Dado",
		bx1 - 0.03,
		bz1 - 0.03,
		bx2 + 0.03,
		bz2 + 0.03,
		floorY,
		0.85,
		dadoColor,
		SchoolPalette.Materials.Wall,
		false,
		false
	)

	makeRoof(
		parent,
		prefix .. "_Roof",
		bx1,
		bz1,
		bx2,
		bz2,
		eaveY,
		1.65,
		0.55,
		false,
		SchoolPalette.Surroundings.HouseRoofTerracotta,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)

	local canopyY = floorY + 2.45
	makeSlopedCanopy(
		parent,
		prefix .. "_PorchCanopy",
		cx - 3.6,
		cx + 3.6,
		bz2,
		z2 + 0.25,
		floorY + 2.8,
		canopyY,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)
	for i, px in ipairs({ cx - 3.2, cx + 3.2 }) do
		makeBox(
			parent,
			prefix .. "_PorchPost_" .. tostring(i),
			px - 0.09,
			z2 - 0.34,
			px + 0.09,
			z2 - 0.16,
			floorY + 0.04,
			canopyY - floorY - 0.04,
			wallColor,
			SchoolPalette.Materials.Wall,
			true,
			true
		)
	end

	addDoor(
		parent,
		prefix .. "_Door",
		cx,
		floorY,
		bz2,
		1.25,
		2.15,
		PALETTE.FrameDark,
		PALETTE.DoorWood
	)
	addWindow(parent, prefix .. "_WinW", cx - 2.6, floorY + 1.0, bz2, 1.8, 1.2, PALETTE.FrameDark)
	addWindow(parent, prefix .. "_WinE", cx + 2.6, floorY + 1.0, bz2, 1.8, 1.2, PALETTE.FrameDark)
end

local function buildRumahMessiCluster(parent: Folder, denah: any): ()
	local b = getBounds(denah, "rumah_messi", -31.0, 76.5, -5.0, 93.5)

	local model = Instance.new("Model")
	model.Name = "RumahMessiCluster"
	model:SetAttribute("ZoneId", "rumah_messi")
	model.Parent = parent

	-- Tidy yard surface
	makeBox(
		model,
		"YardBase",
		b.x1,
		b.z1,
		b.x2,
		b.z2,
		GROUND_Y - 0.08,
		0.08,
		SchoolPalette.Surroundings.SawahGreenYoung,
		SchoolPalette.Materials.Grass,
		true,
		false
	)

	-- Two Bantul village houses facing South (+Z)
	buildVillageHouseShell(
		model,
		"HouseWest",
		b.x1 + 0.8,
		b.z1 + 1.0,
		b.x1 + 12.4,
		b.z2 - 3.3,
		PALETTE.VillageCream,
		PALETTE.VillageDado
	)
	buildVillageHouseShell(
		model,
		"HouseEast",
		b.x1 + 14.4,
		b.z1 + 1.3,
		b.x2 - 0.8,
		b.z2 - 3.7,
		PALETTE.VillagePaleBlue,
		PALETTE.VillageBlueDado
	)

	-- Low front fence along South edge (Z = 93.2) with two entry openings
	local fz = b.z2 - 0.3
	local fenceH = 1.05
	local wallT = 0.22
	local segments = {
		{ name = "W", x1 = b.x1, x2 = b.x1 + 5.2 },
		{ name = "Mid", x1 = b.x1 + 8.2, x2 = b.x1 + 18.2 },
		{ name = "E", x1 = b.x1 + 21.2, x2 = b.x2 },
	}
	for _, seg in ipairs(segments) do
		makeBox(
			model,
			"FenceWall_" .. seg.name,
			seg.x1,
			fz - wallT / 2,
			seg.x2,
			fz + wallT / 2,
			GROUND_Y,
			fenceH,
			PALETTE.VillageFence,
			SchoolPalette.Materials.Plinth,
			true,
			false
		)
		makeBox(
			model,
			"FenceCap_" .. seg.name,
			seg.x1,
			fz - wallT / 2 - 0.04,
			seg.x2,
			fz + wallT / 2 + 0.04,
			GROUND_Y + fenceH,
			0.09,
			PALETTE.VillageFenceCap,
			SchoolPalette.Materials.Plinth,
			false,
			false
		)
	end

	local pillarXs = { b.x1 + 0.16, b.x1 + 5.2, b.x1 + 8.2, b.x1 + 18.2, b.x1 + 21.2, b.x2 - 0.16 }
	for i, px in ipairs(pillarXs) do
		makeBox(
			model,
			"FencePillar_" .. tostring(i),
			px - 0.18,
			fz - 0.18,
			px + 0.18,
			fz + 0.18,
			GROUND_Y,
			fenceH + 0.28,
			PALETTE.VillageFenceCap,
			SchoolPalette.Materials.Plinth,
			true,
			false
		)
	end

	-- Short side fence returns & entry aprons
	makeBox(
		model,
		"FenceSideW",
		b.x1,
		b.z2 - 4.2,
		b.x1 + wallT,
		fz,
		GROUND_Y,
		fenceH,
		PALETTE.VillageFence,
		SchoolPalette.Materials.Plinth,
		true,
		false
	)
	makeBox(
		model,
		"FenceSideE",
		b.x2 - wallT,
		b.z2 - 4.2,
		b.x2,
		fz,
		GROUND_Y,
		fenceH,
		PALETTE.VillageFence,
		SchoolPalette.Materials.Plinth,
		true,
		false
	)
	makeBox(
		model,
		"DrivePathW",
		b.x1 + 5.4,
		b.z2 - 3.3,
		b.x1 + 8.0,
		b.z2 + 0.1,
		GROUND_Y,
		0.05,
		PALETTE.ConcreteApron,
		SchoolPalette.Materials.Concrete,
		false,
		false
	)
	makeBox(
		model,
		"DrivePathE",
		b.x1 + 18.4,
		b.z2 - 3.7,
		b.x1 + 21.0,
		b.z2 + 0.1,
		GROUND_Y,
		0.05,
		PALETTE.ConcreteApron,
		SchoolPalette.Materials.Concrete,
		false,
		false
	)
end

function ExpansionSamasSouth.build(parent: Folder, expandedDenah: any): ()
	local folder = MapUtils.ensureFolder(parent, "ExpansionSamasSouth")
	buildMieAyamBaksoMerapi2(folder, expandedDenah)
	buildBangunanAntaraSatiNana(folder, expandedDenah)
	buildTokoPutraCell(folder, expandedDenah)
	buildRumahMessiCluster(folder, expandedDenah)
end

return ExpansionSamasSouth
