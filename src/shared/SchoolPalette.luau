--!strict

-- Palette and material helpers derived from SD Negeri Cimpon reference photos (02-11),
-- 2024 visual notes, June 2026 Google Street View colors, and the elevated plinth floor specification.

local Exterior = table.freeze({
	MintWall = Color3.fromRGB(168, 208, 174),
	MintWallShade = Color3.fromRGB(142, 186, 150),
	VividLimeWall = Color3.fromRGB(112, 208, 52),
	VividLimeShade = Color3.fromRGB(88, 178, 40),
	DarkCharcoalPlinth = Color3.fromRGB(62, 66, 68),
	StairConcreteTread = Color3.fromRGB(108, 112, 116),
	StairConcreteRiser = Color3.fromRGB(82, 86, 90),
	TerracePillarWhite = Color3.fromRGB(238, 240, 236),
	TerracePillarMint = Color3.fromRGB(158, 202, 166),
	PillarPatternStripe = Color3.fromRGB(76, 134, 96),
	WoodFrame = Color3.fromRGB(101, 67, 42),
	WoodDoor = Color3.fromRGB(118, 78, 46),
	RoofTerracotta = Color3.fromRGB(163, 82, 56),
	RoofTerracottaRidge = Color3.fromRGB(136, 66, 44),
	RoofNorthLightGrey = Color3.fromRGB(186, 190, 194),
	CanopyMint = Color3.fromRGB(154, 198, 164),
	MuralBlue = Color3.fromRGB(64, 132, 188),
	SignBackground = Color3.fromRGB(246, 248, 246),
	SignTextBlue = Color3.fromRGB(32, 72, 136),
	WindowGlass = Color3.fromRGB(178, 212, 224),
	FenceBlackTrim = Color3.fromRGB(36, 38, 40),
	GateRoofDarkTile = Color3.fromRGB(122, 54, 44),
	GateWoodFascia = Color3.fromRGB(152, 84, 44),
	GateCapitalWhite = Color3.fromRGB(224, 228, 224),
	LedSignBlack = Color3.fromRGB(22, 24, 26),
	LedTextRed = Color3.fromRGB(255, 72, 58),
	GalvalumSilver = Color3.fromRGB(204, 212, 220),
	AsbestosGrey = Color3.fromRGB(112, 114, 112),
	PvcWhite = Color3.fromRGB(238, 240, 242),
	BatikBlue = Color3.fromRGB(62, 138, 212),
	BatikPink = Color3.fromRGB(206, 128, 134),
	BatikCream = Color3.fromRGB(226, 214, 188),
	BatikCharcoal = Color3.fromRGB(54, 52, 50),
	OceanMuralDeep = Color3.fromRGB(28, 112, 212),
	OceanMuralLight = Color3.fromRGB(72, 162, 232),
	DolphinDark = Color3.fromRGB(38, 48, 62),
	CoralSand = Color3.fromRGB(218, 198, 168),
	WeatheredWallGrey = Color3.fromRGB(182, 186, 180),
	FadedRedText = Color3.fromRGB(148, 46, 40),
	GazeboGreen = Color3.fromRGB(56, 138, 72),
})

local Interior = table.freeze({
	ClassroomWallPaleMint = Color3.fromRGB(204, 212, 188),
	ClassroomWallLeafGreen = Color3.fromRGB(168, 192, 152),
	OfficeWallCream = Color3.fromRGB(214, 204, 180),
	LibraryWallLimeGreen = Color3.fromRGB(162, 194, 154),
	FloorCreamCeramic = Color3.fromRGB(186, 174, 152),
	FloorCeramicGrout = Color3.fromRGB(138, 126, 108),
	CeilingEternitWhite = Color3.fromRGB(218, 214, 202),
	CeilingEternitGrid = Color3.fromRGB(132, 98, 64),
	DeskDarkWood = Color3.fromRGB(108, 72, 42),
	ChairDarkWood = Color3.fromRGB(98, 64, 38),
	PartitionWoodFrame = Color3.fromRGB(110, 74, 44),
	WhiteboardSurface = Color3.fromRGB(246, 248, 250),
	WhiteboardAluminum = Color3.fromRGB(184, 190, 196),
	ChalkboardDarkGreen = Color3.fromRGB(46, 78, 56),
})

local Courtyard = table.freeze({
	HexPavingGrey = Color3.fromRGB(162, 164, 162),
	HexPavingBorder = Color3.fromRGB(128, 130, 128),
	SportsCourtGreen = Color3.fromRGB(68, 146, 92),
	CourtLineWhite = Color3.fromRGB(242, 244, 240),
	PodiumConcrete = Color3.fromRGB(190, 192, 188),
	FlagpoleWhite = Color3.fromRGB(240, 242, 242),
	FlagpoleBaseBlack = Color3.fromRGB(44, 46, 48),
	ParkingConcrete = Color3.fromRGB(148, 150, 148),
	TreeTrunk = Color3.fromRGB(94, 74, 56),
	TreeFoliage = Color3.fromRGB(74, 128, 62),
	FlagRed = Color3.fromRGB(206, 42, 42),
	FlagWhite = Color3.fromRGB(248, 248, 248),
})

local Gate = table.freeze({
	MintGreen = Color3.fromRGB(112, 208, 52),
	TurquoiseFinial = Color3.fromRGB(42, 138, 122),
	WroughtIronBlack = Color3.fromRGB(40, 42, 44),
	PlinthBlack = Color3.fromRGB(54, 58, 60),
	ArchTextBlue = Color3.fromRGB(28, 68, 134),
	LampGlobe = Color3.fromRGB(248, 242, 214),
	FinialWhiteBase = Color3.fromRGB(220, 224, 220),
	FinialLimeTip = Color3.fromRGB(108, 188, 68),
	ConcreteApron = Color3.fromRGB(168, 166, 160),
})

local Mushola = table.freeze({
	BrightGreenWall = Color3.fromRGB(98, 178, 96),
	CarpetRed = Color3.fromRGB(142, 34, 34),
	MustakaSilver = Color3.fromRGB(204, 210, 216),
	RoofTerracotta = Color3.fromRGB(156, 78, 52),
	WaterTowerBlue = Color3.fromRGB(42, 118, 196),
	TowerSteel = Color3.fromRGB(82, 88, 94),
	WhiteCeramicFloor = Color3.fromRGB(172, 182, 174),
	GalvalumCanopy = Color3.fromRGB(204, 212, 220),
	AsbestosEave = Color3.fromRGB(108, 110, 108),
	PvcGutter = Color3.fromRGB(238, 240, 242),
})

local Surroundings = table.freeze({
	RoadAsphalt = Color3.fromRGB(110, 108, 104),
	RoadMarkingWhite = Color3.fromRGB(236, 236, 232),
	SawahGreenYoung = Color3.fromRGB(118, 168, 72),
	SawahGreenDeep = Color3.fromRGB(78, 128, 56),
	SawahEarthBrown = Color3.fromRGB(118, 94, 68),
	HouseWallCream = Color3.fromRGB(232, 224, 204),
	HouseRoofTerracotta = Color3.fromRGB(168, 88, 58),
	CoconutTrunk = Color3.fromRGB(108, 86, 62),
	CoconutFrond = Color3.fromRGB(68, 122, 54),
	MosqueDomeGreen = Color3.fromRGB(64, 148, 102),
	MaroonFoldingDoor = Color3.fromRGB(132, 46, 42),
	TerracottaBaluster = Color3.fromRGB(142, 74, 62),
	RoughConcretePillar = Color3.fromRGB(146, 144, 138),
	GreyFenceWall = Color3.fromRGB(178, 184, 180),
	BambooFence = Color3.fromRGB(144, 114, 72),
	NeighborLightBlue = Color3.fromRGB(164, 202, 214),
	BlueTarp = Color3.fromRGB(48, 102, 178),
	BougainvilleaPink = Color3.fromRGB(214, 86, 128),
	BananaLeafGreen = Color3.fromRGB(98, 154, 48),
	DryStraw = Color3.fromRGB(178, 158, 112),
	RustyPole = Color3.fromRGB(122, 72, 52),
	DitchWater = Color3.fromRGB(76, 92, 68),
})

local SportEquipment = table.freeze({
	GoalPostWhite = Color3.fromRGB(242, 244, 244),
	GoalNetWhite = Color3.fromRGB(224, 226, 228),
	VolleyPoleBlue = Color3.fromRGB(48, 108, 178),
	VolleyNetBlack = Color3.fromRGB(42, 44, 46),
	BasketBoardWhite = Color3.fromRGB(244, 244, 242),
	BasketRimOrange = Color3.fromRGB(214, 96, 36),
	ConeOrange = Color3.fromRGB(236, 112, 34),
})

local Mosque = table.freeze({
	MosqueCeramicGreen = Color3.fromRGB(48, 134, 88),
	MosqueEmeraldDome = Color3.fromRGB(34, 128, 86),
	MosqueCeramicWhite = Color3.fromRGB(234, 236, 232),
	MosqueTeak = Color3.fromRGB(112, 72, 42),
	MosqueCalligraphyGold = Color3.fromRGB(214, 174, 62),
})

local Construction = table.freeze({
	ConstructionZinc = Color3.fromRGB(162, 170, 176),
	BambooScaffold = Color3.fromRGB(156, 126, 78),
	HazardYellow = Color3.fromRGB(236, 188, 32),
	HazardBlack = Color3.fromRGB(36, 36, 38),
	BrickStackRed = Color3.fromRGB(166, 78, 56),
	CementBagGrey = Color3.fromRGB(158, 156, 148),
	SandPileTan = Color3.fromRGB(196, 174, 132),
})

local Activities = table.freeze({
	ScoutKhaki = Color3.fromRGB(186, 162, 114),
	ScoutBrown = Color3.fromRGB(110, 74, 44),
	SportConeOrange = Color3.fromRGB(238, 112, 32),
	SportMatBlue = Color3.fromRGB(48, 122, 204),
	CampfireWarm = Color3.fromRGB(255, 148, 42),
})

local UIv4 = table.freeze({
	PrimaryIndigo = Color3.fromRGB(67, 56, 202),
	PrimaryIndigoDark = Color3.fromRGB(49, 46, 129),
	PrimaryTeal = Color3.fromRGB(13, 148, 136),
	PrimaryTealLight = Color3.fromRGB(45, 212, 191),
	GoldTrophy = Color3.fromRGB(234, 179, 8),
	GoldTrophyLight = Color3.fromRGB(253, 224, 71),
	EmeraldSuccess = Color3.fromRGB(16, 185, 129),
	EmeraldSuccessDark = Color3.fromRGB(5, 150, 105),
	CrimsonDanger = Color3.fromRGB(220, 38, 38),
	CrimsonDangerLight = Color3.fromRGB(248, 113, 113),
	CreamCard = Color3.fromRGB(252, 249, 242),
	CreamCardBorder = Color3.fromRGB(226, 218, 202),
	SlateMuted = Color3.fromRGB(100, 116, 139),
	SlateText = Color3.fromRGB(30, 41, 59),
	DarkBackdrop = Color3.fromRGB(15, 23, 42),
	DarkSurface = Color3.fromRGB(30, 41, 59),
	DuelPlayerA = Color3.fromRGB(37, 99, 235),
	DuelPlayerB = Color3.fromRGB(225, 29, 72),
	QuestStory = Color3.fromRGB(147, 51, 234),
	QuestDaily = Color3.fromRGB(14, 165, 233),
	QuestWeekly = Color3.fromRGB(217, 119, 6),
})

local UIv5 = table.freeze({
	WeatherCerah = Color3.fromRGB(251, 191, 36),
	WeatherBerawan = Color3.fromRGB(148, 163, 184),
	WeatherGerimis = Color3.fromRGB(96, 165, 250),
	WeatherHujan = Color3.fromRGB(37, 99, 235),
	WeatherPelangi = Color3.fromRGB(236, 72, 153),
	ClubPramuka = Color3.fromRGB(180, 118, 56),
	ClubSains = Color3.fromRGB(14, 165, 233),
	ClubSeni = Color3.fromRGB(168, 85, 247),
	ClubOlahraga = Color3.fromRGB(249, 115, 22),
	SecretGold = Color3.fromRGB(250, 204, 21),
	SecretBg = Color3.fromRGB(28, 22, 42),
	SecretBorder = Color3.fromRGB(161, 98, 7),
	SecretText = Color3.fromRGB(254, 243, 199),
	WaterDeep = Color3.fromRGB(15, 76, 129),
	WaterFoam = Color3.fromRGB(224, 242, 254),
	RarityCommon = Color3.fromRGB(148, 163, 184),
	RarityUncommon = Color3.fromRGB(34, 197, 94),
	RarityRare = Color3.fromRGB(59, 130, 246),
	RarityLegendary = Color3.fromRGB(245, 158, 11),
	ComboFire = Color3.fromRGB(255, 98, 24),
	CorrectSoft = Color3.fromRGB(187, 247, 208),
	WrongSoft = Color3.fromRGB(254, 202, 202),
	GotongGreen = Color3.fromRGB(22, 163, 74),
	PanelDark = Color3.fromRGB(17, 24, 39),
	PanelSurface = Color3.fromRGB(31, 41, 55),
	TextPrimary = Color3.fromRGB(248, 250, 252),
	TextMuted = Color3.fromRGB(148, 163, 184),
})

local UIv6 = table.freeze({
	SoilDry = Color3.fromRGB(146, 108, 72),
	SoilWet = Color3.fromRGB(78, 52, 34),
	CropReady = Color3.fromRGB(234, 179, 8),
	CropGrow = Color3.fromRGB(74, 194, 78),
	KoperasiTeal = Color3.fromRGB(15, 118, 110),
	KoperasiGold = Color3.fromRGB(217, 155, 18),
	KoperasiBg = Color3.fromRGB(240, 253, 250),
	KitchenWarm = Color3.fromRGB(234, 88, 12),
	KitchenSpice = Color3.fromRGB(185, 28, 28),
	KitchenCream = Color3.fromRGB(255, 247, 237),
	RainBonusGold = Color3.fromRGB(250, 204, 21),
	DeliveryBlue = Color3.fromRGB(37, 99, 235),
	DeliveryUrgent = Color3.fromRGB(220, 38, 38),
	PlaygroundGreen = Color3.fromRGB(34, 197, 94),
	HallWood = Color3.fromRGB(120, 72, 38),
	HallRoof = Color3.fromRGB(154, 68, 46),
	HallCream = Color3.fromRGB(250, 243, 224),
})

local UIv7 = table.freeze({
	TierKenal = Color3.fromRGB(148, 163, 184),
	TierAkrab = Color3.fromRGB(56, 189, 248),
	TierSahabat = Color3.fromRGB(34, 197, 94),
	TierKeluarga = Color3.fromRGB(245, 158, 11),
	NewsPaperBg = Color3.fromRGB(245, 239, 224),
	NewsInk = Color3.fromRGB(34, 30, 26),
	NewsBorder = Color3.fromRGB(140, 126, 104),
	NewsAccent = Color3.fromRGB(156, 42, 36),
	DramaOrange = Color3.fromRGB(234, 88, 12),
	DramaBg = Color3.fromRGB(42, 26, 20),
	MailTeal = Color3.fromRGB(15, 118, 110),
	MailCream = Color3.fromRGB(252, 248, 235),
	BirthdayPink = Color3.fromRGB(236, 72, 153),
	SecretLegendGold = Color3.fromRGB(250, 204, 21),
})

export type SurfaceStyle = {
	color: Color3,
	material: Enum.Material,
}

local Materials = table.freeze({
	Wall = Enum.Material.SmoothPlastic,
	Plinth = Enum.Material.Concrete,
	Stair = Enum.Material.Concrete,
	Wood = Enum.Material.Wood,
	WoodPlanks = Enum.Material.WoodPlanks,
	Roof = Enum.Material.Brick,
	Ceramic = Enum.Material.SmoothPlastic,
	Ceiling = Enum.Material.SmoothPlastic,
	Paving = Enum.Material.Cobblestone,
	Court = Enum.Material.Concrete,
	Iron = Enum.Material.Metal,
	Aluminum = Enum.Material.Metal,
	Silver = Enum.Material.Metal,
	Asphalt = Enum.Material.Asphalt,
	Grass = Enum.Material.Grass,
	Earth = Enum.Material.Ground,
	Carpet = Enum.Material.Fabric,
	Glass = Enum.Material.Glass,
	Lamp = Enum.Material.Neon,
})

local function applyStyle(part: BasePart, color: Color3, material: Enum.Material): BasePart
	part.Color = color
	part.Material = material
	return part
end

local function makeStyle(color: Color3, material: Enum.Material): SurfaceStyle
	return table.freeze({
		color = color,
		material = material,
	})
end

local SchoolPalette = {
	Exterior = Exterior,
	Interior = Interior,
	Courtyard = Courtyard,
	Gate = Gate,
	Mushola = Mushola,
	Surroundings = Surroundings,
	SportEquipment = SportEquipment,
	Mosque = Mosque,
	Construction = Construction,
	Activities = Activities,
	UIv4 = UIv4,
	UIv5 = UIv5,
	UIv6 = UIv6,
	UIv7 = UIv7,
	Materials = Materials,
	applyStyle = applyStyle,
	makeStyle = makeStyle,
}

return table.freeze(SchoolPalette)
