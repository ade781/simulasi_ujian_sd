--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared:WaitForChild("AssetIds"))
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local MapUtils = require(script.Parent.MapUtils)

type ZoneDef = MapUtils.ZoneDef

local InteriorBuilder = {}

local STUDS = Config.STUDS_PER_METER
local TERRACE_INSET_M = Config.TERRACE_DEPTH_M
local LIBRARY_PORCH_M = Config.LIBRARY_PORCH_M
local MUSHOLA_EAST_VERANDA_M = Config.MUSHOLA_EAST_VERANDA_M
local MUSHOLA_SOUTH_VERANDA_M = Config.MUSHOLA_SOUTH_VERANDA_M
local WALL_MARGIN_M = 0.22

local CORK_BOARD_BG = Color3.fromRGB(168, 128, 84)
local TAPE_COLOR = Color3.fromRGB(246, 238, 198)
local WAINSCOT_CAP = Color3.fromRGB(112, 76, 44)
local PLAQUE_GREEN = Color3.fromRGB(24, 72, 46)
local CALLIGRAPHY_BG = Color3.fromRGB(20, 62, 42)
local CARD_COLORS = {
	Color3.fromRGB(252, 242, 206),
	Color3.fromRGB(224, 242, 252),
	Color3.fromRGB(252, 228, 228),
	Color3.fromRGB(228, 248, 224),
	Color3.fromRGB(242, 232, 252),
	Color3.fromRGB(252, 236, 212),
}
local ART_ACCENTS = {
	Color3.fromRGB(224, 78, 66),
	Color3.fromRGB(56, 136, 208),
	Color3.fromRGB(72, 168, 84),
	Color3.fromRGB(232, 174, 48),
	Color3.fromRGB(148, 88, 178),
	Color3.fromRGB(226, 122, 54),
}

local SHELF_SIGN_ASSETS: { [string]: string } = {
	["CERITA RAKYAT"] = AssetIds.LibrarySigns.rak_cerita_rakyat_fabel,
	["FIKSI & CERPEN"] = AssetIds.LibrarySigns.rak_cerita_rakyat_fabel,
	["SAINS & IPAS"] = AssetIds.LibrarySigns.rak_sains_ensiklopedia,
	["SEJARAH & BUDAYA"] = AssetIds.LibrarySigns.rak_bahasa_jawa_budaya,
	["BAHASA JAWA"] = AssetIds.LibrarySigns.rak_bahasa_jawa_budaya,
	["KOLEKSI UMUM"] = AssetIds.LibrarySigns.rak_buku_pelajaran_sd,
}

type PosterSpec = {
	title: string,
	body: string,
	bg: Color3,
	fg: Color3,
	assetKey: string?,
}

type GradeDecorSpec = {
	wainscotColor: Color3,
	madingTitle: string,
	cards: { string },
	posters: { PosterSpec },
	hasCreatorPlaque: boolean?,
}

local GRADE_DECOR: { [number]: GradeDecorSpec } = {
	[1] = {
		wainscotColor = Color3.fromRGB(178, 206, 118),
		madingTitle = "HASIL MEWARNAI & KOLASE",
		cards = { "Apel", "Kucing", "Rumah", "Matahari", "Pohon", "Bunga" },
		posters = {
			{
				title = "HURUF A–Z",
				body = "A B C D E F G\nH I J K L M N\nO P Q R S T U\nV W X Y Z",
				bg = Color3.fromRGB(255, 248, 216),
				fg = Color3.fromRGB(152, 62, 28),
				assetKey = "poster_k1_huruf_az",
			},
			{
				title = "ANGKA 1–20",
				body = "1 2 3 4 5\n6 7 8 9 10\n11 12 13 14 15\n16 17 18 19 20",
				bg = Color3.fromRGB(226, 246, 255),
				fg = Color3.fromRGB(24, 88, 142),
				assetKey = "poster_k1_angka_1_20",
			},
			{
				title = "HARI & BULAN",
				body = "Senin–Minggu\nJan • Feb • Mar\nApr • Mei • Jun\nJul–Desember",
				bg = Color3.fromRGB(232, 250, 226),
				fg = Color3.fromRGB(36, 108, 48),
				assetKey = "poster_k1_hari_bulan",
			},
			{
				title = "JADWAL PIKET KLS 1",
				body = "Sen: Regu A\nSel: Regu B • Rab: C\nKam: Regu D\nJum: Kerja Bakti",
				bg = Color3.fromRGB(255, 236, 228),
				fg = Color3.fromRGB(136, 48, 48),
			},
		},
	},
	[2] = {
		wainscotColor = Color3.fromRGB(142, 188, 216),
		madingTitle = "CERITA BERGAMBAR & ORIGAMI",
		cards = { "Kancil", "Origami Kapal", "Kelinci", "Taman", "Keluarga", "Pelangi" },
		posters = {
			{
				title = "PENJUMLAHAN & PENGURANGAN",
				body = "5 + 4 = 9\n12 + 8 = 20\n15 - 6 = 9\nLatihan Teliti!",
				bg = Color3.fromRGB(228, 244, 255),
				fg = Color3.fromRGB(28, 76, 138),
				assetKey = "poster_k1_angka_1_20",
			},
			{
				title = "BANGUN DATAR",
				body = "Persegi • Segitiga\nLingkaran\nPersegi Panjang\nTrapesium",
				bg = Color3.fromRGB(252, 244, 218),
				fg = Color3.fromRGB(122, 74, 24),
				assetKey = "poster_k2_bangun_datar",
			},
			{
				title = "DONGENG FABEL",
				body = "Si Kancil & Buaya\nSemut & Belalang\nKelinci & Kura-kura\nPesan Moral Baik",
				bg = Color3.fromRGB(236, 250, 236),
				fg = Color3.fromRGB(38, 102, 58),
				assetKey = "poster_k1_hari_bulan",
			},
			{
				title = "JADWAL PIKET KLS 2",
				body = "Sen: Kelompok 1\nSel: Kelompok 2\nRab: 3 • Kam: 4\nJum: Bersih Bersama",
				bg = Color3.fromRGB(246, 234, 252),
				fg = Color3.fromRGB(92, 46, 128),
			},
		},
	},
	[3] = {
		wainscotColor = Color3.fromRGB(134, 182, 146),
		madingTitle = "PENGAMATAN TUMBUHAN & PUISI",
		cards = { "Daun", "Bunga", "Puisi Ibu", "Akar", "Musim", "Pantai" },
		hasCreatorPlaque = true,
		posters = {
			{
				title = "TABEL PERKALIAN 1–10",
				body = "2×5=10 • 3×4=12\n4×6=24 • 5×7=35\n6×8=48 • 7×9=63\nHafalkan Setiap Hari",
				bg = Color3.fromRGB(232, 248, 234),
				fg = Color3.fromRGB(28, 92, 52),
				assetKey = "poster_k3_tabel_perkalian",
			},
			{
				title = "ARAH MATA ANGIN",
				body = "U: Utara • S: Selatan\nT: Timur • B: Barat\nTL • TG • BD • BL\nKompas Sekolah",
				bg = Color3.fromRGB(228, 242, 254),
				fg = Color3.fromRGB(26, 72, 126),
				assetKey = "poster_k3_arah_mata_angin",
			},
			{
				title = "PETA LINGKUNGAN SEKOLAH",
				body = "Utara: Mushola\nBarat: Sawah\nTimur: Jalan Desa\nSelatan: Perpustakaan",
				bg = Color3.fromRGB(252, 246, 222),
				fg = Color3.fromRGB(108, 72, 28),
			},
			{
				title = "JADWAL PIKET KLS 3",
				body = "Sen: Baris Barat\nSel: Baris Tengah\nRab: Baris Timur\nKam–Jum: Bersama",
				bg = Color3.fromRGB(252, 236, 232),
				fg = Color3.fromRGB(132, 46, 46),
			},
		},
	},
	[4] = {
		wainscotColor = Color3.fromRGB(78, 128, 86),
		madingTitle = "LAPORAN IPAS & BATIK SISWA",
		cards = { "Batik Parang", "Kupu-kupu", "Joglo", "Magnet", "Energi", "Pantun" },
		posters = {
			{
				title = "PECAHAN & SUDUT",
				body = "1/2 = 0,5 = 50%\n1/4 = 0,25 = 25%\nSiku-siku = 90°\nLurus = 180°",
				bg = Color3.fromRGB(234, 248, 238),
				fg = Color3.fromRGB(26, 86, 46),
				assetKey = "poster_k4_pecahan_sudut",
			},
			{
				title = "DAUR HIDUP HEWAN",
				body = "Telur → Ulat\n→ Kepompong\n→ Kupu-kupu\nMetamorfosis Sempurna",
				bg = Color3.fromRGB(254, 246, 218),
				fg = Color3.fromRGB(122, 72, 22),
				assetKey = "poster_k4_daur_hidup",
			},
			{
				title = "RUMAH ADAT NUSANTARA",
				body = "Joglo (DIY/Jateng)\nGadang (Sumbar)\nTongkonan (Sulsel)\nHonai (Papua)",
				bg = Color3.fromRGB(228, 244, 252),
				fg = Color3.fromRGB(28, 72, 122),
				assetKey = "poster_budaya_rumah_joglo",
			},
			{
				title = "JADWAL PIKET KLS 4",
				body = "Sen: Regu Melati\nSel: Regu Mawar\nRab: Regu Kenanga\nKam–Jum: Regu Bakti",
				bg = Color3.fromRGB(246, 238, 252),
				fg = Color3.fromRGB(86, 44, 118),
			},
		},
	},
	[5] = {
		wainscotColor = Color3.fromRGB(92, 124, 152),
		madingTitle = "ESAI PAHLAWAN & SIKLUS AIR",
		cards = { "Siklus Air", "Diponegoro", "Jaringan", "Tumbuhan", "Cerpen", "Peta" },
		posters = {
			{
				title = "SISTEM PENCERNAAN",
				body = "Mulut → Kerongkongan\n→ Lambung → Usus Halus\n→ Usus Besar\nMakan Makanan Sehat!",
				bg = Color3.fromRGB(226, 242, 254),
				fg = Color3.fromRGB(24, 68, 118),
				assetKey = "poster_k5_sistem_pencernaan",
			},
			{
				title = "RANTAI MAKANAN",
				body = "Padi (Produsen)\n→ Belalang → Katak\n→ Ular → Elang\n→ Pengurai",
				bg = Color3.fromRGB(232, 248, 232),
				fg = Color3.fromRGB(32, 92, 46),
				assetKey = "poster_k5_rantai_makanan",
			},
			{
				title = "PETA INDONESIA",
				body = "Sumatera • Jawa\nKalimantan • Sulawesi\nBali • Nusa Tenggara\nMaluku • Papua",
				bg = Color3.fromRGB(252, 246, 224),
				fg = Color3.fromRGB(112, 72, 26),
				assetKey = "poster_k5_peta_indonesia",
			},
			{
				title = "JADWAL PIKET KLS 5",
				body = "Sen: Tim Garuda\nSel: Tim Elang\nRab: Tim Merpati\nKam–Jum: Tim Rajawali",
				bg = Color3.fromRGB(250, 234, 236),
				fg = Color3.fromRGB(132, 44, 52),
			},
		},
	},
	[6] = {
		wainscotColor = Color3.fromRGB(122, 118, 66),
		madingTitle = "PROYEK SAINS & KALIGRAFI/BATIK",
		cards = { "Surya", "Kawung", "Listrik", "Pidato", "Kerucut", "Puisi" },
		posters = {
			{
				title = "TARGET TKA / TKAD 2026",
				body = "Fokus • Jujur • Teliti\nLatihan Soal Harian\nManajemen Waktu Ujian\nSiap Lulus Terbaik!",
				bg = Color3.fromRGB(254, 244, 212),
				fg = Color3.fromRGB(118, 68, 18),
				assetKey = "poster_k6_target_tka_2026",
			},
			{
				title = "TATA SURYA",
				body = "Merkurius • Venus\nBumi • Mars • Jupiter\nSaturnus • Uranus\nNeptunus",
				bg = Color3.fromRGB(224, 236, 252),
				fg = Color3.fromRGB(26, 52, 112),
				assetKey = "poster_k6_tata_surya",
			},
			{
				title = "AKSARA JAWA",
				body = "HA NA CA RA KA\nDA TA SA WA LA\nPA DHA JA YA NYA\nMA GA BA THA NGA",
				bg = Color3.fromRGB(246, 240, 222),
				fg = Color3.fromRGB(88, 56, 24),
				assetKey = "poster_k6_aksara_jawa",
			},
			{
				title = "RUMUS LUAS & VOLUME",
				body = "L○ = πr² • K○ = 2πr\nV Kubus = s³\nV Balok = p × l × t\nV Tabung = πr²t",
				bg = Color3.fromRGB(232, 248, 238),
				fg = Color3.fromRGB(28, 86, 48),
				assetKey = "poster_k6_rumus_luas_volume",
			},
			{
				title = "JADWAL PIKET KLS 6",
				body = "Sen: Regu A • Sel: B\nRab: Regu C • Kam: D\nJum: Bersih Sekolah\nSiap Menjadi Teladan",
				bg = Color3.fromRGB(252, 234, 228),
				fg = Color3.fromRGB(128, 46, 38),
			},
		},
	},
}

local GOLD_COLOR = Color3.fromRGB(214, 178, 62)
local FRAME_DARK = Color3.fromRGB(64, 46, 32)
local PORTRAIT_BG = Color3.fromRGB(242, 238, 228)
local PORTRAIT_SUIT = Color3.fromRGB(38, 42, 48)
local PORTRAIT_SKIN = Color3.fromRGB(206, 168, 134)
local CLOCK_FACE = Color3.fromRGB(248, 248, 246)
local CALENDAR_RED = Color3.fromRGB(196, 46, 42)
local LAMP_WARM = Color3.fromRGB(255, 244, 214)
local LAMP_LIGHT = Color3.fromRGB(255, 246, 224)
local PORCELAIN_WHITE = Color3.fromRGB(242, 244, 246)
local WATER_COLOR = Color3.fromRGB(116, 188, 224)
local BAK_TILE = Color3.fromRGB(154, 206, 224)
local MIHRAB_GREEN = Color3.fromRGB(36, 118, 68)
local SHAF_GOLD = Color3.fromRGB(202, 176, 112)
local METAL_RACK = Color3.fromRGB(96, 102, 108)
local SOFA_FABRIC = Color3.fromRGB(76, 106, 92)
local BOOK_COLORS = {
	Color3.fromRGB(132, 46, 44), -- Muted burgundy cloth
	Color3.fromRGB(38, 72, 114), -- Deep navy cloth
	Color3.fromRGB(48, 98, 66), -- Forest linen
	Color3.fromRGB(178, 134, 52), -- Warm ochre
	Color3.fromRGB(92, 68, 108), -- Dusty plum
	Color3.fromRGB(164, 86, 54), -- Terracotta buckram
	Color3.fromRGB(44, 102, 106), -- Muted teal
	Color3.fromRGB(108, 86, 62), -- Cocoa brown
	Color3.fromRGB(78, 102, 124), -- Slate blue
	Color3.fromRGB(118, 126, 74), -- Olive cloth
	Color3.fromRGB(156, 112, 82), -- Warm tan
	Color3.fromRGB(64, 68, 76), -- Charcoal cloth
}

local function getFloorY(z: ZoneDef): number
	return (z.floor_elevation_m or Config.FLOOR_ELEVATION_M) + 0.08
end

local function applySurfaceImage(
	part: BasePart,
	face: Enum.NormalId,
	assetId: string?,
	scaleType: Enum.ScaleType?,
	bgColor: Color3?
): boolean
	if assetId == nil or assetId == "" then
		return false
	end
	for _, child in ipairs(part:GetChildren()) do
		if child:IsA("SurfaceGui") and child.Face == face then
			child:Destroy()
		end
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = "ImageSurfaceGui"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 64
	gui.LightInfluence = 0.25
	gui.AlwaysOnTop = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = part

	local img = Instance.new("ImageLabel")
	img.Name = "SurfaceImage"
	img.Size = UDim2.fromScale(1, 1)
	img.Position = UDim2.fromScale(0, 0)
	img.BackgroundColor3 = bgColor or Color3.fromRGB(248, 244, 232)
	img.BackgroundTransparency = 0
	img.BorderSizePixel = 0
	img.Image = assetId
	img.ScaleType = scaleType or Enum.ScaleType.Fit
	img.Parent = gui

	return true
end

local function getCeilingY(z: ZoneDef): number
	return (z.floor_elevation_m or Config.FLOOR_ELEVATION_M) + z.height_m
end

local function makeRoomModel(parent: Folder, name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return model
end

local function makeCylinderM(
	parent: Instance,
	name: string,
	posM: Vector3,
	lengthM: number,
	diameterM: number,
	rotAngles: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?,
	transparency: number?
): Part
	local p = MapUtils.makePart(
		parent,
		name,
		Vector3.new(lengthM * STUDS, diameterM * STUDS, diameterM * STUDS),
		CFrame.new(posM.X * STUDS, posM.Y * STUDS, posM.Z * STUDS) * rotAngles,
		color,
		material,
		canCollide,
		transparency
	)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function addCeilingLamp(
	parent: Instance,
	name: string,
	cxM: number,
	czM: number,
	ceilingYM: number,
	brightness: number,
	rangeStuds: number
): Part
	local lamp = makeCylinderM(
		parent,
		name,
		Vector3.new(cxM, ceilingYM - 0.04, czM),
		0.08,
		0.38,
		CFrame.Angles(0, 0, math.rad(90)),
		LAMP_WARM,
		SchoolPalette.Materials.Lamp,
		false
	)
	local light = Instance.new("PointLight")
	light.Color = LAMP_LIGHT
	light.Brightness = brightness
	light.Range = rangeStuds
	light.Shadows = false
	light.Parent = lamp
	return lamp
end

-- Lower wall wainscoting band with dark-wood cap trim along a wall segment (non-colliding interior trim)
local function makeWainscoting(
	model: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorY: number,
	heightM: number,
	color: Color3
)
	if math.abs(x2 - x1) < 0.02 or math.abs(z2 - z1) < 0.02 then
		return
	end
	MapUtils.makeBoxM(
		model,
		name .. "_Band",
		x1,
		z1,
		x2,
		z2,
		floorY,
		heightM,
		color,
		SchoolPalette.Materials.Wall,
		false
	)
	MapUtils.makeBoxM(
		model,
		name .. "_Cap",
		x1 - 0.008,
		z1 - 0.008,
		x2 + 0.008,
		z2 + 0.008,
		floorY + heightM,
		0.055,
		WAINSCOT_CAP,
		SchoolPalette.Materials.Wood,
		false
	)
end

-- Framed educational poster facing along `faceNormal` (using Enum.NormalId.Front on a CFrame.lookAt part)
local function makeDecorativePoster(
	model: Instance,
	name: string,
	posM: Vector3,
	widthM: number,
	heightM: number,
	faceNormal: Vector3,
	bgColor: Color3,
	textColor: Color3,
	title: string,
	body: string,
	assetId: string?
): Model
	local posterModel = Instance.new("Model")
	posterModel.Name = name
	posterModel.Parent = model

	local n = faceNormal.Unit
	local cf = CFrame.lookAt(posM * STUDS, (posM + n) * STUDS)
	MapUtils.makePart(
		posterModel,
		"Frame",
		Vector3.new((widthM + 0.06) * STUDS, (heightM + 0.06) * STUDS, 0.03 * STUDS),
		cf,
		FRAME_DARK,
		SchoolPalette.Materials.Wood,
		false
	)
	local sheetCF = cf * CFrame.new(0, 0, -0.02 * STUDS)
	local sheetSize = Vector3.new(widthM * STUDS, heightM * STUDS, 0.02 * STUDS)
	if assetId ~= nil and assetId ~= "" then
		local sheet = MapUtils.makePart(
			posterModel,
			"Sheet",
			sheetSize,
			sheetCF,
			bgColor,
			SchoolPalette.Materials.Ceramic,
			false
		)
		applySurfaceImage(sheet, Enum.NormalId.Front, assetId, Enum.ScaleType.Fit, bgColor)
	else
		local text = if body ~= "" then (title .. "\n" .. body) else title
		MapUtils.makeSign(
			posterModel,
			"Sheet",
			sheetSize,
			sheetCF,
			bgColor,
			textColor,
			text,
			Enum.NormalId.Front,
			Enum.Font.GothamBold
		)
	end
	return posterModel
end

-- Wood-framed cork/felt Mading Hasil Karya Siswa with 6-8 colorful pinned student sheets + tape strips
local function makeStudentWorkBoard(
	model: Instance,
	name: string,
	posM: Vector3,
	widthM: number,
	heightM: number,
	faceNormal: Vector3,
	title: string,
	cardSpecs: { string },
	madingId: string?,
	promptObjectText: string?
): Model
	local boardModel = Instance.new("Model")
	boardModel.Name = name
	boardModel.Parent = model

	local n = faceNormal.Unit
	local cf = CFrame.lookAt(posM * STUDS, (posM + n) * STUDS)
	MapUtils.makePart(
		boardModel,
		"OuterFrame",
		Vector3.new((widthM + 0.10) * STUDS, (heightM + 0.10) * STUDS, 0.05 * STUDS),
		cf,
		FRAME_DARK,
		SchoolPalette.Materials.Wood,
		false
	)
	local corkBacking = MapUtils.makePart(
		boardModel,
		"CorkBacking",
		Vector3.new(widthM * STUDS, heightM * STUDS, 0.03 * STUDS),
		cf * CFrame.new(0, 0, -0.022 * STUDS),
		CORK_BOARD_BG,
		SchoolPalette.Materials.Carpet,
		false
	)
	if madingId ~= nil then
		local madingPrompt = Instance.new("ProximityPrompt")
		madingPrompt.Name = "MadingPrompt"
		madingPrompt.ActionText = "Lihat Mading"
		madingPrompt.ObjectText = promptObjectText or title
		madingPrompt.RequiresLineOfSight = true
		madingPrompt.MaxActivationDistance = 9
		madingPrompt.HoldDuration = 0
		madingPrompt:SetAttribute("MadingId", madingId)
		madingPrompt.Parent = corkBacking

		local madingAssetId = AssetIds.Mading[madingId]
		local madingScale = if (widthM / heightM) > 2.5
			then Enum.ScaleType.Fit
			else Enum.ScaleType.Crop
		if
			applySurfaceImage(
				corkBacking,
				Enum.NormalId.Front,
				madingAssetId,
				madingScale,
				CORK_BOARD_BG
			)
		then
			return boardModel
		end
	end
	-- Header banner strip along top of the mading board
	local headerH = 0.22
	MapUtils.makeSign(
		boardModel,
		"Header",
		Vector3.new((widthM - 0.12) * STUDS, headerH * STUDS, 0.02 * STUDS),
		cf * CFrame.new(0, (heightM / 2 - headerH / 2 - 0.04) * STUDS, -0.038 * STUDS),
		PLAQUE_GREEN,
		GOLD_COLOR,
		title,
		Enum.NormalId.Front,
		Enum.Font.GothamBold
	)

	-- Grid of colorful pinned student assignment/artwork sheets
	local count = math.max(1, #cardSpecs)
	local cols = if count >= 7 then 4 else 3
	local rows = math.ceil(count / cols)
	local usableW = widthM - 0.20
	local usableH = heightM - headerH - 0.18
	local cellW = usableW / cols
	local cellH = usableH / rows
	local cardW = cellW * 0.84
	local cardH = cellH * 0.82
	local gridTopY = heightM / 2 - headerH - 0.10

	for i, cardTitle in ipairs(cardSpecs) do
		local idx0 = i - 1
		local col = idx0 % cols
		local row = math.floor(idx0 / cols)
		local lx = -usableW / 2 + (col + 0.5) * cellW
		local ly = gridTopY - (row + 0.5) * cellH
		local tilt = if i % 2 == 0 then math.rad(1.8) else math.rad(-1.6)
		local cardCF = cf
			* CFrame.new(lx * STUDS, ly * STUDS, -0.040 * STUDS)
			* CFrame.Angles(0, 0, tilt)
		local paperCol = CARD_COLORS[((i - 1) % #CARD_COLORS) + 1]
		local artCol = ART_ACCENTS[((i - 1) % #ART_ACCENTS) + 1]

		MapUtils.makeSign(
			boardModel,
			"Card_" .. tostring(i),
			Vector3.new(cardW * STUDS, cardH * STUDS, 0.015 * STUDS),
			cardCF,
			paperCol,
			Color3.fromRGB(48, 44, 40),
			cardTitle,
			Enum.NormalId.Front,
			Enum.Font.GothamMedium
		)
		-- Small colorful artwork swatch inside bottom half of card
		MapUtils.makePart(
			boardModel,
			"Art_" .. tostring(i),
			Vector3.new((cardW * 0.62) * STUDS, (cardH * 0.30) * STUDS, 0.012 * STUDS),
			cardCF * CFrame.new(0, (-cardH * 0.24) * STUDS, -0.008 * STUDS),
			artCol,
			SchoolPalette.Materials.Ceramic,
			false
		)
		-- Tiny sticky tape strip at top center of sheet
		MapUtils.makePart(
			boardModel,
			"Tape_" .. tostring(i),
			Vector3.new((cardW * 0.28) * STUDS, 0.032 * STUDS, 0.012 * STUDS),
			cardCF * CFrame.new(0, (cardH / 2 - 0.01) * STUDS, -0.010 * STUDS),
			TAPE_COLOR,
			SchoolPalette.Materials.Ceramic,
			false
		)
	end

	return boardModel
end

-- Large gold-and-dark-green framed "MADE BY ADE7" creator plaque
local function makeCreatorPlaque(
	model: Instance,
	name: string,
	posM: Vector3,
	widthM: number,
	heightM: number,
	faceNormal: Vector3
)
	local plaque = Instance.new("Model")
	plaque.Name = name
	plaque.Parent = model

	local n = faceNormal.Unit
	local cf = CFrame.lookAt(posM * STUDS, (posM + n) * STUDS)
	MapUtils.makePart(
		plaque,
		"OuterWoodFrame",
		Vector3.new((widthM + 0.14) * STUDS, (heightM + 0.14) * STUDS, 0.06 * STUDS),
		cf,
		FRAME_DARK,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makePart(
		plaque,
		"GoldTrim",
		Vector3.new((widthM + 0.06) * STUDS, (heightM + 0.06) * STUDS, 0.04 * STUDS),
		cf * CFrame.new(0, 0, -0.025 * STUDS),
		GOLD_COLOR,
		SchoolPalette.Materials.Silver,
		false
	)
	local plaqueAssetId = AssetIds.BannersDanPapan.mural_made_by_ade7
	local plaqueSize = Vector3.new(widthM * STUDS, heightM * STUDS, 0.03 * STUDS)
	local plaqueCF = cf * CFrame.new(0, 0, -0.04 * STUDS)
	if plaqueAssetId ~= "" then
		local face = MapUtils.makePart(
			plaque,
			"PlaqueFace",
			plaqueSize,
			plaqueCF,
			PLAQUE_GREEN,
			SchoolPalette.Materials.Ceramic,
			false
		)
		applySurfaceImage(
			face,
			Enum.NormalId.Front,
			plaqueAssetId,
			Enum.ScaleType.Crop,
			PLAQUE_GREEN
		)
	else
		MapUtils.makeSign(
			plaque,
			"PlaqueFace",
			plaqueSize,
			plaqueCF,
			PLAQUE_GREEN,
			GOLD_COLOR,
			Config.CREATOR_CREDIT,
			Enum.NormalId.Front,
			Enum.Font.GothamBlack
		)
	end
end

local function addCeilingFan(parent: Instance, cxM: number, czM: number, ceilingYM: number)
	local fanModel = Instance.new("Model")
	fanModel.Name = "CeilingFan"
	fanModel.Parent = parent

	local rodLen = 0.42
	local fanY = ceilingYM - rodLen

	-- Ceiling canopy and downrod
	makeCylinderM(
		fanModel,
		"Mount",
		Vector3.new(cxM, ceilingYM - 0.04, czM),
		0.08,
		0.22,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Interior.WhiteboardAluminum,
		SchoolPalette.Materials.Aluminum,
		false
	)
	makeCylinderM(
		fanModel,
		"Downrod",
		Vector3.new(cxM, ceilingYM - rodLen / 2, czM),
		rodLen,
		0.045,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Interior.WhiteboardAluminum,
		SchoolPalette.Materials.Aluminum,
		false
	)
	makeCylinderM(
		fanModel,
		"Hub",
		Vector3.new(cxM, fanY, czM),
		0.08,
		0.26,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Exterior.TerracePillarWhite,
		SchoolPalette.Materials.Ceramic,
		false
	)

	-- Crossed blade bars sharing the exact center so spinning each BasePart named CeilingFanBlade works cleanly
	MapUtils.makePart(
		fanModel,
		"CeilingFanBlade",
		Vector3.new(1.52 * STUDS, 0.025 * STUDS, 0.14 * STUDS),
		CFrame.new(cxM * STUDS, fanY * STUDS, czM * STUDS),
		SchoolPalette.Exterior.TerracePillarWhite,
		SchoolPalette.Materials.Ceramic,
		false
	)
	MapUtils.makePart(
		fanModel,
		"CeilingFanBlade",
		Vector3.new(0.14 * STUDS, 0.025 * STUDS, 1.52 * STUDS),
		CFrame.new(cxM * STUDS, fanY * STUDS, czM * STUDS),
		SchoolPalette.Exterior.TerracePillarWhite,
		SchoolPalette.Materials.Ceramic,
		false
	)
end

local function makeWallCalendarSouthWall(
	parent: Instance,
	centerXM: number,
	centerYM: number,
	wallZM: number
)
	local calModel = Instance.new("Model")
	calModel.Name = "KalenderDinding"
	calModel.Parent = parent

	local calW = 0.44
	local calH = 0.58
	-- Top spiral / clamp hanger strip
	MapUtils.makePart(
		calModel,
		"Clamp",
		Vector3.new((calW + 0.02) * STUDS, 0.04 * STUDS, 0.03 * STUDS),
		CFrame.new(centerXM * STUDS, (centerYM + calH / 2 + 0.01) * STUDS, wallZM * STUDS),
		FRAME_DARK,
		SchoolPalette.Materials.Iron,
		false
	)
	local calAssetId = AssetIds.Props2D.prop_kalender_dinding
	if calAssetId ~= "" then
		local sheet = MapUtils.makePart(
			calModel,
			"Sheet",
			Vector3.new(calW * STUDS, calH * STUDS, 0.02 * STUDS),
			CFrame.new(centerXM * STUDS, centerYM * STUDS, (wallZM - 0.012) * STUDS),
			CLOCK_FACE,
			SchoolPalette.Materials.Ceramic,
			false
		)
		applySurfaceImage(sheet, Enum.NormalId.Front, calAssetId, Enum.ScaleType.Fit, CLOCK_FACE)
	else
		-- Red header strip facing North (-Z)
		MapUtils.makePart(
			calModel,
			"HeaderBand",
			Vector3.new(calW * STUDS, 0.11 * STUDS, 0.02 * STUDS),
			CFrame.new(
				centerXM * STUDS,
				(centerYM + calH / 2 - 0.055) * STUDS,
				(wallZM - 0.012) * STUDS
			),
			CALENDAR_RED,
			SchoolPalette.Materials.Ceramic,
			false
		)
		-- Printed calendar sheet facing North (-Z)
		MapUtils.makeSign(
			calModel,
			"Sheet",
			Vector3.new(calW * STUDS, (calH - 0.11) * STUDS, 0.02 * STUDS),
			CFrame.new(centerXM * STUDS, (centerYM - 0.055) * STUDS, (wallZM - 0.012) * STUDS),
			CLOCK_FACE,
			Color3.fromRGB(44, 52, 64),
			"KALENDER\nS  S  R  K  J  S\n1  2  3  4  5  6\n8  9 10 11 12 13\n15 16 17 18 19 20",
			Enum.NormalId.Front,
			Enum.Font.GothamMedium
		)
	end
end

local function makeCornerFlag(parent: Instance, cxM: number, czM: number, floorY: number)
	local flagModel = Instance.new("Model")
	flagModel.Name = "BenderaSudut"
	flagModel.Parent = parent

	local wood = SchoolPalette.Interior.DeskDarkWood
	local woodMat = SchoolPalette.Materials.Wood

	-- Stepped wooden pedestal base
	MapUtils.makeBoxM(
		flagModel,
		"BaseBottom",
		cxM - 0.18,
		czM - 0.18,
		cxM + 0.18,
		czM + 0.18,
		floorY,
		0.07,
		wood,
		woodMat,
		true
	)
	MapUtils.makeBoxM(
		flagModel,
		"BaseTop",
		cxM - 0.11,
		czM - 0.11,
		cxM + 0.11,
		czM + 0.11,
		floorY + 0.07,
		0.07,
		SchoolPalette.Interior.ChairDarkWood,
		woodMat,
		true
	)

	-- Wooden flag pole with gold finial
	local poleH = 2.02
	makeCylinderM(
		flagModel,
		"Pole",
		Vector3.new(cxM, floorY + 0.14 + poleH / 2, czM),
		poleH,
		0.036,
		CFrame.Angles(0, 0, math.rad(90)),
		wood,
		woodMat,
		false
	)
	local finial = MapUtils.makePart(
		flagModel,
		"Finial",
		Vector3.new(0.08 * STUDS, 0.08 * STUDS, 0.08 * STUDS),
		CFrame.new(cxM * STUDS, (floorY + 0.14 + poleH + 0.04) * STUDS, czM * STUDS),
		GOLD_COLOR,
		SchoolPalette.Materials.Silver,
		false
	)
	finial.Shape = Enum.PartType.Ball

	-- Draped Indonesian Red-White cloth panels angled neatly into room center (+X, -Z from SW corner)
	local flagTopY = floorY + 0.14 + poleH - 0.06
	local drapeH = 0.86
	local drapeCenterY = flagTopY - drapeH / 2
	local drapeCF = CFrame.new(cxM * STUDS, drapeCenterY * STUDS, czM * STUDS)
		* CFrame.Angles(0, math.rad(-35), 0)

	MapUtils.makePart(
		flagModel,
		"FlagRed",
		Vector3.new(0.24 * STUDS, drapeH * STUDS, 0.03 * STUDS),
		drapeCF * CFrame.new(0.14 * STUDS, 0, -0.02 * STUDS) * CFrame.Angles(0, 0, math.rad(-6)),
		SchoolPalette.Courtyard.FlagRed,
		SchoolPalette.Materials.Carpet,
		false
	)
	MapUtils.makePart(
		flagModel,
		"FlagWhite",
		Vector3.new(0.24 * STUDS, (drapeH - 0.04) * STUDS, 0.03 * STUDS),
		drapeCF
			* CFrame.new(0.32 * STUDS, -0.03 * STUDS, -0.04 * STUDS)
			* CFrame.Angles(0, 0, math.rad(-10)),
		SchoolPalette.Courtyard.FlagWhite,
		SchoolPalette.Materials.Carpet,
		false
	)
end

local function makeFramedPortraitSouthWall(
	parent: Instance,
	name: string,
	centerXM: number,
	centerYM: number,
	wallZM: number,
	widthM: number,
	heightM: number,
	label: string,
	isEmblem: boolean
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	-- Outer dark frame mounted on South interior wall facing North (-Z)
	MapUtils.makePart(
		model,
		"Frame",
		Vector3.new(widthM * STUDS, heightM * STUDS, 0.04 * STUDS),
		CFrame.new(centerXM * STUDS, centerYM * STUDS, wallZM * STUDS),
		FRAME_DARK,
		SchoolPalette.Materials.Wood,
		false
	)
	-- Inner cream backing facing North (-Z)
	local innerZ = wallZM - 0.025
	MapUtils.makePart(
		model,
		"Canvas",
		Vector3.new((widthM - 0.06) * STUDS, (heightM - 0.06) * STUDS, 0.02 * STUDS),
		CFrame.new(centerXM * STUDS, centerYM * STUDS, innerZ * STUDS),
		if isEmblem then Color3.fromRGB(252, 246, 224) else PORTRAIT_BG,
		SchoolPalette.Materials.Ceramic,
		false
	)

	if isEmblem then
		-- Stylized Garuda Pancasila gold emblem
		MapUtils.makePart(
			model,
			"Wings",
			Vector3.new(0.30 * STUDS, 0.20 * STUDS, 0.02 * STUDS),
			CFrame.new(centerXM * STUDS, (centerYM + 0.04) * STUDS, (innerZ - 0.015) * STUDS),
			GOLD_COLOR,
			SchoolPalette.Materials.Silver,
			false
		)
		MapUtils.makePart(
			model,
			"Shield",
			Vector3.new(0.12 * STUDS, 0.14 * STUDS, 0.025 * STUDS),
			CFrame.new(centerXM * STUDS, (centerYM + 0.01) * STUDS, (innerZ - 0.02) * STUDS),
			Color3.fromRGB(186, 46, 42),
			SchoolPalette.Materials.Ceramic,
			false
		)
	else
		-- Clean minimalist portrait silhouette
		makeCylinderM(
			model,
			"Head",
			Vector3.new(centerXM, centerYM + 0.07, innerZ - 0.015),
			0.02,
			0.11,
			CFrame.Angles(0, math.rad(90), 0),
			PORTRAIT_SKIN,
			SchoolPalette.Materials.Ceramic,
			false
		)
		MapUtils.makePart(
			model,
			"Shoulders",
			Vector3.new(0.20 * STUDS, 0.14 * STUDS, 0.02 * STUDS),
			CFrame.new(centerXM * STUDS, (centerYM - 0.06) * STUDS, (innerZ - 0.015) * STUDS),
			PORTRAIT_SUIT,
			SchoolPalette.Materials.Ceramic,
			false
		)
	end

	-- Caption strip at bottom of frame facing North (-Z)
	MapUtils.makeSign(
		model,
		"Caption",
		Vector3.new((widthM - 0.08) * STUDS, 0.08 * STUDS, 0.02 * STUDS),
		CFrame.new(
			centerXM * STUDS,
			(centerYM - heightM / 2 + 0.07) * STUDS,
			(innerZ - 0.02) * STUDS
		),
		FRAME_DARK,
		Color3.fromRGB(246, 244, 236),
		label,
		Enum.NormalId.Front,
		Enum.Font.GothamBold
	)
end

local function makeWallClockSouthWall(
	parent: Instance,
	centerXM: number,
	centerYM: number,
	wallZM: number
)
	local clockModel = Instance.new("Model")
	clockModel.Name = "WallClock"
	clockModel.Parent = parent

	makeCylinderM(
		clockModel,
		"Rim",
		Vector3.new(centerXM, centerYM, wallZM),
		0.05,
		0.36,
		CFrame.Angles(0, math.rad(90), 0),
		FRAME_DARK,
		SchoolPalette.Materials.Wood,
		false
	)
	local face = makeCylinderM(
		clockModel,
		"Face",
		Vector3.new(centerXM, centerYM, wallZM - 0.02),
		0.03,
		0.30,
		CFrame.Angles(0, math.rad(90), 0),
		CLOCK_FACE,
		SchoolPalette.Materials.Ceramic,
		false
	)
	if
		applySurfaceImage(
			face,
			Enum.NormalId.Right,
			AssetIds.Props2D.prop_jam_dinding_0700,
			Enum.ScaleType.Fit,
			CLOCK_FACE
		)
	then
		local imgGui = face:FindFirstChild("ImageSurfaceGui")
		local imgLabel = if imgGui then imgGui:FindFirstChild("SurfaceImage") else nil
		if imgLabel and imgLabel:IsA("ImageLabel") then
			local corner = Instance.new("UICorner")
			corner.CornerRadius = UDim.new(0.5, 0)
			corner.Parent = imgLabel
		end
		return
	end
	-- Clock hands (set around 08:00 exam start time)
	MapUtils.makePart(
		clockModel,
		"HourHand",
		Vector3.new(0.02 * STUDS, 0.09 * STUDS, 0.02 * STUDS),
		CFrame.new((centerXM + 0.03) * STUDS, (centerYM - 0.02) * STUDS, (wallZM - 0.04) * STUDS)
			* CFrame.Angles(0, 0, math.rad(60)),
		FRAME_DARK,
		SchoolPalette.Materials.Iron,
		false
	)
	MapUtils.makePart(
		clockModel,
		"MinuteHand",
		Vector3.new(0.015 * STUDS, 0.12 * STUDS, 0.02 * STUDS),
		CFrame.new(centerXM * STUDS, (centerYM + 0.05) * STUDS, (wallZM - 0.045) * STUDS),
		FRAME_DARK,
		SchoolPalette.Materials.Iron,
		false
	)
end

local function makeCabinet(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorY: number,
	heightM: number,
	facing: "East" | "West" | "North" | "South"
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local wood = SchoolPalette.Interior.DeskDarkWood
	local mat = SchoolPalette.Materials.Wood

	MapUtils.makeBoxM(model, "Body", x1, z1, x2, z2, floorY, heightM, wood, mat, true)
	-- Crown trim lip
	MapUtils.makeBoxM(
		model,
		"TopTrim",
		x1 - 0.02,
		z1 - 0.02,
		x2 + 0.02,
		z2 + 0.02,
		floorY + heightM,
		0.05,
		SchoolPalette.Interior.ChairDarkWood,
		mat,
		false
	)

	-- Center door seam and handles
	if facing == "East" or facing == "West" then
		local midZ = (z1 + z2) / 2
		local faceX = if facing == "East" then x2 + 0.01 else x1 - 0.01
		MapUtils.makeBoxM(
			model,
			"DoorSeam",
			faceX - 0.01,
			midZ - 0.012,
			faceX + 0.01,
			midZ + 0.012,
			floorY + 0.08,
			heightM - 0.16,
			FRAME_DARK,
			mat,
			false
		)
		for _, offsetZ in ipairs({ -0.06, 0.06 }) do
			MapUtils.makeBoxM(
				model,
				"Handle",
				faceX - 0.02,
				midZ + offsetZ - 0.015,
				faceX + 0.02,
				midZ + offsetZ + 0.015,
				floorY + 0.92,
				0.12,
				GOLD_COLOR,
				SchoolPalette.Materials.Silver,
				false
			)
		end
	else
		local midX = (x1 + x2) / 2
		local faceZ = if facing == "South" then z2 + 0.01 else z1 - 0.01
		MapUtils.makeBoxM(
			model,
			"DoorSeam",
			midX - 0.012,
			faceZ - 0.01,
			midX + 0.012,
			faceZ + 0.01,
			floorY + 0.08,
			heightM - 0.16,
			FRAME_DARK,
			mat,
			false
		)
		for _, offsetX in ipairs({ -0.06, 0.06 }) do
			MapUtils.makeBoxM(
				model,
				"Handle",
				midX + offsetX - 0.015,
				faceZ - 0.02,
				midX + offsetX + 0.015,
				faceZ + 0.02,
				floorY + 0.92,
				0.12,
				GOLD_COLOR,
				SchoolPalette.Materials.Silver,
				false
			)
		end
	end
end

local function makeChair(
	parent: Instance,
	name: string,
	cxM: number,
	czM: number,
	floorY: number,
	faceDir: Vector3,
	seatHeightM: number
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local wood = SchoolPalette.Interior.ChairDarkWood
	local mat = SchoolPalette.Materials.Wood
	local w = 0.42
	local d = 0.40
	local flat = Vector3.new(faceDir.X, 0, faceDir.Z).Unit
	local right = Vector3.new(-flat.Z, 0, flat.X)
	local baseCF = CFrame.fromMatrix(
		Vector3.new(cxM * STUDS, floorY * STUDS, czM * STUDS),
		right,
		Vector3.new(0, 1, 0),
		-flat
	)

	-- Seat plank
	MapUtils.makePart(
		model,
		"SeatPlank",
		Vector3.new(w * STUDS, 0.035 * STUDS, d * STUDS),
		baseCF * CFrame.new(0, (seatHeightM - 0.018) * STUDS, 0),
		wood,
		mat,
		true
	)
	-- 4 legs
	local lx = (w / 2 - 0.035) * STUDS
	local lz = (d / 2 - 0.035) * STUDS
	for _, sx in ipairs({ -lx, lx }) do
		for _, sz in ipairs({ -lz, lz }) do
			MapUtils.makePart(
				model,
				"Leg",
				Vector3.new(0.04 * STUDS, (seatHeightM - 0.02) * STUDS, 0.04 * STUDS),
				baseCF * CFrame.new(sx, ((seatHeightM - 0.02) / 2) * STUDS, sz),
				wood,
				mat,
				true
			)
		end
	end
	-- Backrest posts and slat (at +Z local = rear of chair)
	local backH = 0.36
	for _, sx in ipairs({ -lx, lx }) do
		MapUtils.makePart(
			model,
			"BackPost",
			Vector3.new(0.04 * STUDS, backH * STUDS, 0.04 * STUDS),
			baseCF * CFrame.new(sx, (seatHeightM + backH / 2) * STUDS, lz),
			wood,
			mat,
			false
		)
	end
	MapUtils.makePart(
		model,
		"BackSlat",
		Vector3.new(w * STUDS, 0.14 * STUDS, 0.03 * STUDS),
		baseCF * CFrame.new(0, (seatHeightM + backH - 0.09) * STUDS, lz),
		wood,
		mat,
		false
	)
end

local function makeTeacherDesk(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorY: number,
	facing: "East" | "West" | "North" | "South"
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local wood = SchoolPalette.Interior.DeskDarkWood
	local mat = SchoolPalette.Materials.Wood
	local deskH = 0.74
	local midX = (x1 + x2) / 2
	local midZ = (z1 + z2) / 2

	-- Desktop
	MapUtils.makeBoxM(model, "Top", x1, z1, x2, z2, floorY + deskH - 0.04, 0.04, wood, mat, true)

	if facing == "East" or facing == "West" then
		-- Side panels (North & South)
		MapUtils.makeBoxM(
			model,
			"SideN",
			x1 + 0.02,
			z1 + 0.02,
			x2 - 0.02,
			z1 + 0.07,
			floorY,
			deskH - 0.04,
			wood,
			mat,
			true
		)
		MapUtils.makeBoxM(
			model,
			"SideS",
			x1 + 0.02,
			z2 - 0.07,
			x2 - 0.02,
			z2 - 0.02,
			floorY,
			deskH - 0.04,
			wood,
			mat,
			true
		)
		-- Modesty panel on student-facing side
		if facing == "East" then
			MapUtils.makeBoxM(
				model,
				"ModestyPanel",
				x2 - 0.08,
				z1 + 0.05,
				x2 - 0.03,
				z2 - 0.05,
				floorY + 0.06,
				deskH - 0.10,
				wood,
				mat,
				true
			)
		else
			MapUtils.makeBoxM(
				model,
				"ModestyPanel",
				x1 + 0.03,
				z1 + 0.05,
				x1 + 0.08,
				z2 - 0.05,
				floorY + 0.06,
				deskH - 0.10,
				wood,
				mat,
				true
			)
		end
		-- Small stack of books on desktop
		MapUtils.makeBoxM(
			model,
			"Ledger",
			midX - 0.14,
			midZ + 0.12,
			midX + 0.14,
			midZ + 0.34,
			floorY + deskH,
			0.035,
			Color3.fromRGB(48, 92, 146),
			SchoolPalette.Materials.Ceramic,
			false
		)
		MapUtils.makeBoxM(
			model,
			"Notebook",
			midX - 0.12,
			midZ + 0.15,
			midX + 0.12,
			midZ + 0.31,
			floorY + deskH + 0.035,
			0.025,
			Color3.fromRGB(224, 212, 178),
			SchoolPalette.Materials.Ceramic,
			false
		)

		-- Chair behind desk
		local chairX = if facing == "East" then x1 - 0.28 else x2 + 0.28
		local chairDir = if facing == "East" then Vector3.new(1, 0, 0) else Vector3.new(-1, 0, 0)
		makeChair(model, "TeacherChair", chairX, midZ, floorY, chairDir, 0.45)
	else
		-- Side panels (West & East)
		MapUtils.makeBoxM(
			model,
			"SideW",
			x1 + 0.02,
			z1 + 0.02,
			x1 + 0.07,
			z2 - 0.02,
			floorY,
			deskH - 0.04,
			wood,
			mat,
			true
		)
		MapUtils.makeBoxM(
			model,
			"SideE",
			x2 - 0.07,
			z1 + 0.02,
			x2 - 0.02,
			z2 - 0.02,
			floorY,
			deskH - 0.04,
			wood,
			mat,
			true
		)
		-- Modesty panel on student-facing side
		if facing == "North" then
			MapUtils.makeBoxM(
				model,
				"ModestyPanel",
				x1 + 0.05,
				z1 + 0.03,
				x2 - 0.05,
				z1 + 0.08,
				floorY + 0.06,
				deskH - 0.10,
				wood,
				mat,
				true
			)
		else
			MapUtils.makeBoxM(
				model,
				"ModestyPanel",
				x1 + 0.05,
				z2 - 0.08,
				x2 - 0.05,
				z2 - 0.03,
				floorY + 0.06,
				deskH - 0.10,
				wood,
				mat,
				true
			)
		end
		-- Small stack of books on desktop
		MapUtils.makeBoxM(
			model,
			"Ledger",
			x1 + 0.12,
			midZ - 0.14,
			x1 + 0.36,
			midZ + 0.14,
			floorY + deskH,
			0.035,
			Color3.fromRGB(48, 92, 146),
			SchoolPalette.Materials.Ceramic,
			false
		)
		MapUtils.makeBoxM(
			model,
			"Notebook",
			x1 + 0.15,
			midZ - 0.12,
			x1 + 0.33,
			midZ + 0.12,
			floorY + deskH + 0.035,
			0.025,
			Color3.fromRGB(224, 212, 178),
			SchoolPalette.Materials.Ceramic,
			false
		)

		-- Chair behind desk
		local chairZ = if facing == "North" then z2 + 0.28 else z1 - 0.28
		local chairDir = if facing == "North" then Vector3.new(0, 0, -1) else Vector3.new(0, 0, 1)
		makeChair(model, "TeacherChair", midX, chairZ, floorY, chairDir, 0.45)
	end
end

-- Build a double wooden student desk (facing South +Z toward the whiteboard) with 2 ExamSeats
local function makeStudentDoubleDesk(
	parent: Instance,
	deskName: string,
	centerXM: number,
	deskFrontZM: number,
	floorY: number,
	grade: number,
	roomId: string,
	seatIndexWest: number,
	seatIndexEast: number
)
	local model = Instance.new("Model")
	model.Name = deskName
	model.Parent = parent

	local wood = SchoolPalette.Interior.DeskDarkWood
	local chairWood = SchoolPalette.Interior.ChairDarkWood
	local mat = SchoolPalette.Materials.Wood

	local deskDepth = 0.44
	local deskWidth = 1.12
	local deskH = 0.68
	local gap = 0.06
	local benchDepth = 0.25
	local benchH = 0.40

	-- Desktop sits on the South (+Z) side of the desk-bench unit
	local x1 = centerXM - deskWidth / 2
	local x2 = centerXM + deskWidth / 2
	local z2 = deskFrontZM
	local z1 = deskFrontZM - deskDepth

	-- Desktop
	MapUtils.makeBoxM(
		model,
		"Desktop",
		x1,
		z1,
		x2,
		z2,
		floorY + deskH - 0.035,
		0.035,
		wood,
		mat,
		true
	)
	-- Front modesty panel (facing South +Z toward whiteboard)
	MapUtils.makeBoxM(
		model,
		"ModestyPanel",
		x1 + 0.04,
		z2 - 0.055,
		x2 - 0.04,
		z2 - 0.02,
		floorY + 0.22,
		deskH - 0.255,
		wood,
		mat,
		true
	)
	-- Under-desk shelf
	MapUtils.makeBoxM(
		model,
		"Shelf",
		x1 + 0.04,
		z1 + 0.04,
		x2 - 0.04,
		z2 - 0.05,
		floorY + 0.52,
		0.025,
		wood,
		mat,
		true
	)
	-- 4 desk legs
	for _, lx in ipairs({ x1 + 0.025, x2 - 0.065 }) do
		for _, lz in ipairs({ z1 + 0.025, z2 - 0.065 }) do
			MapUtils.makeBoxM(
				model,
				"Leg",
				lx,
				lz,
				lx + 0.04,
				lz + 0.04,
				floorY,
				deskH - 0.035,
				wood,
				mat,
				true
			)
		end
	end

	-- Wooden bench behind the desk (North -Z side)
	local bz2 = z1 - gap
	local bz1 = bz2 - benchDepth
	MapUtils.makeBoxM(
		model,
		"BenchTop",
		x1 + 0.02,
		bz1,
		x2 - 0.02,
		bz2,
		floorY + benchH - 0.035,
		0.035,
		chairWood,
		mat,
		true
	)
	-- Backrest on the North edge of the bench
	MapUtils.makeBoxM(
		model,
		"BenchBack",
		x1 + 0.04,
		bz1,
		x2 - 0.04,
		bz1 + 0.03,
		floorY + benchH + 0.16,
		0.14,
		chairWood,
		mat,
		false
	)
	for _, lx in ipairs({ x1 + 0.06, x2 - 0.10 }) do
		for _, lz in ipairs({ bz1 + 0.02, bz2 - 0.06 }) do
			MapUtils.makeBoxM(
				model,
				"BenchLeg",
				lx,
				lz,
				lx + 0.04,
				lz + 0.04,
				floorY,
				benchH - 0.035,
				chairWood,
				mat,
				true
			)
		end
	end
	-- Backrest support posts
	for _, lx in ipairs({ x1 + 0.06, x2 - 0.10 }) do
		MapUtils.makeBoxM(
			model,
			"BackPost",
			lx,
			bz1,
			lx + 0.035,
			bz1 + 0.035,
			floorY + benchH,
			0.28,
			chairWood,
			mat,
			false
		)
	end

	-- Two ExamSeats on the bench facing South (+Z) straight at the whiteboard
	local seatCenterZ = (bz1 + bz2) / 2
	local seatSpecs = {
		{ offsetX = -0.28, idx = seatIndexWest },
		{ offsetX = 0.28, idx = seatIndexEast },
	}
	for _, spec in ipairs(seatSpecs) do
		local seatPos = Vector3.new(
			(centerXM + spec.offsetX) * STUDS,
			(floorY + benchH + 0.04) * STUDS,
			seatCenterZ * STUDS
		)
		local seat = Instance.new("Seat")
		seat.Name = "ExamSeat"
		seat.Anchored = true
		seat.CanCollide = false
		seat.Transparency = 1
		seat.Size = Vector3.new(0.38 * STUDS, 0.08 * STUDS, 0.36 * STUDS)
		seat.CFrame = CFrame.lookAt(seatPos, seatPos + Vector3.new(0, 0, 1))
		seat:SetAttribute("IsExamDesk", true)
		seat:SetAttribute("Grade", grade)
		seat:SetAttribute("RoomId", roomId)
		seat:SetAttribute("SeatIndex", spec.idx)
		seat:SetAttribute("ForPlayer", spec.idx <= 4)
		seat.Parent = model

		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "ExamPrompt"
		prompt.ActionText = "Duduk & Mulai Ujian"
		prompt.ObjectText = "Kelas " .. tostring(grade)
		prompt.MaxActivationDistance = Config.EXAM_PROMPT_MAX_DISTANCE
		prompt.RequiresLineOfSight = true
		prompt.HoldDuration = 0
		prompt.Parent = seat
	end
end

-- Lightweight classroom micro-details (6 parts/room, CanCollide=false, CastShadow=false)
local function addClassroomMicroDetails(
	model: Model,
	deskX2: number,
	deskMidZ: number,
	cornerX: number,
	cornerZ: number,
	floorY: number,
	grade: number
)
	-- Ceramic corner potted plant (3 parts)
	local pot = makeCylinderM(
		model,
		"CornerPlantPot",
		Vector3.new(cornerX, floorY + 0.12, cornerZ),
		0.24,
		0.22,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Exterior.CoralSand,
		SchoolPalette.Materials.Ceramic,
		false
	)
	pot.CastShadow = false

	local soil = makeCylinderM(
		model,
		"CornerPlantSoil",
		Vector3.new(cornerX, floorY + 0.235, cornerZ),
		0.03,
		0.185,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Surroundings.SawahEarthBrown,
		SchoolPalette.Materials.Earth,
		false
	)
	soil.CastShadow = false

	local foliage = MapUtils.makePart(
		model,
		"CornerPlantFoliage",
		Vector3.new(0.28 * STUDS, 0.28 * STUDS, 0.28 * STUDS),
		CFrame.new(cornerX * STUDS, (floorY + 0.36) * STUDS, cornerZ * STUDS),
		SchoolPalette.Courtyard.TreeFoliage,
		SchoolPalette.Materials.Grass,
		false
	)
	foliage.Shape = Enum.PartType.Ball
	foliage.CastShadow = false

	-- Neat stacked textbook bundle on the empty east corner of MejaGuru (3 parts)
	local stackX = deskX2 - 0.20
	local baseY = floorY + 0.74
	local bookSpecs = {
		{ size = Vector3.new(0.22, 0.032, 0.16), yaw = -4 },
		{ size = Vector3.new(0.20, 0.028, 0.15), yaw = 5 },
		{ size = Vector3.new(0.18, 0.026, 0.14), yaw = -2 },
	}
	for i, spec in ipairs(bookSpecs) do
		local h = spec.size.Y
		local color = BOOK_COLORS[((grade + i - 1) % #BOOK_COLORS) + 1]
		local book = MapUtils.makePart(
			model,
			"DeskTextbook_" .. tostring(i),
			spec.size * STUDS,
			CFrame.new(stackX * STUDS, (baseY + h / 2) * STUDS, deskMidZ * STUDS)
				* CFrame.Angles(0, math.rad(spec.yaw), 0),
			color,
			SchoolPalette.Materials.Ceramic,
			false
		)
		book.CastShadow = false
		baseY += h
	end
end

local function buildClassroom(parent: Folder, z: ZoneDef)
	local grade = z.grade or 1
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)

	local xInnerMin = mt.x_min + WALL_MARGIN_M
	local xInnerMax = mt.x_max - TERRACE_INSET_M - 0.20
	local zInnerMin = mt.z_min + WALL_MARGIN_M
	local zInnerMax = mt.z_max - WALL_MARGIN_M
	local cz = (zInnerMin + zInnerMax) / 2
	local cx = (xInnerMin + xInnerMax) / 2

	-- Wide aluminum-framed whiteboard on SOUTH interior wall (zInnerMax) facing North (-Z)
	local wbZ = zInnerMax - 0.04
	local wbW = 2.80
	local wbH = 1.20
	local wbCenterY = floorY + 1.52

	-- Aluminum frame
	MapUtils.makePart(
		model,
		"WhiteboardFrame",
		Vector3.new((wbW + 0.08) * STUDS, (wbH + 0.08) * STUDS, 0.05 * STUDS),
		CFrame.new(cx * STUDS, wbCenterY * STUDS, wbZ * STUDS),
		SchoolPalette.Interior.WhiteboardAluminum,
		SchoolPalette.Materials.Aluminum,
		false
	)
	-- Whiteboard surface facing North (-Z)
	MapUtils.makeSign(
		model,
		"Whiteboard",
		Vector3.new(wbW * STUDS, wbH * STUDS, 0.03 * STUDS),
		CFrame.new(cx * STUDS, wbCenterY * STUDS, (wbZ - 0.025) * STUDS),
		SchoolPalette.Interior.WhiteboardSurface,
		Color3.fromRGB(54, 72, 92),
		"KELAS " .. tostring(grade) .. "\nSemangat Belajar & Ujian!",
		Enum.NormalId.Front,
		Enum.Font.GothamMedium
	)
	-- Marker tray along bottom of whiteboard
	local trayY = wbCenterY - wbH / 2 - 0.04
	local trayZ = wbZ - 0.06
	MapUtils.makePart(
		model,
		"MarkerTray",
		Vector3.new(wbW * STUDS, 0.035 * STUDS, 0.11 * STUDS),
		CFrame.new(cx * STUDS, trayY * STUDS, trayZ * STUDS),
		SchoolPalette.Interior.WhiteboardAluminum,
		SchoolPalette.Materials.Aluminum,
		false
	)
	-- Colorful board markers & felt eraser resting on the tray
	local trayTopY = trayY + 0.0175
	local markerSpecs = {
		{ name = "MarkerBlack", offsetX = -0.52, color = Color3.fromRGB(34, 36, 40) },
		{ name = "MarkerBlue", offsetX = -0.30, color = Color3.fromRGB(36, 98, 184) },
		{ name = "MarkerRed", offsetX = -0.08, color = Color3.fromRGB(198, 46, 46) },
	}
	for _, mSpec in ipairs(markerSpecs) do
		makeCylinderM(
			model,
			mSpec.name,
			Vector3.new(cx + mSpec.offsetX, trayTopY + 0.012, trayZ - 0.005),
			0.14,
			0.022,
			CFrame.new(),
			mSpec.color,
			SchoolPalette.Materials.Ceramic,
			false
		)
	end
	MapUtils.makePart(
		model,
		"WhiteboardEraserPad",
		Vector3.new(0.14 * STUDS, 0.016 * STUDS, 0.055 * STUDS),
		CFrame.new((cx + 0.36) * STUDS, (trayTopY + 0.008) * STUDS, (trayZ - 0.005) * STUDS),
		Color3.fromRGB(54, 58, 62),
		SchoolPalette.Materials.Carpet,
		false
	)
	MapUtils.makePart(
		model,
		"WhiteboardEraserBody",
		Vector3.new(0.14 * STUDS, 0.028 * STUDS, 0.055 * STUDS),
		CFrame.new((cx + 0.36) * STUDS, (trayTopY + 0.030) * STUDS, (trayZ - 0.005) * STUDS),
		Color3.fromRGB(48, 114, 178),
		SchoolPalette.Materials.Ceramic,
		false
	)

	-- Garuda Pancasila (center), Presiden (west/left), Wapres (east/right) above whiteboard on South wall
	local portraitY = floorY + 2.50
	makeFramedPortraitSouthWall(
		model,
		"GarudaFrame",
		cx,
		portraitY + 0.05,
		wbZ,
		0.46,
		0.50,
		"GARUDA",
		true
	)
	makeFramedPortraitSouthWall(
		model,
		"PresidenFrame",
		cx - 0.74,
		portraitY,
		wbZ,
		0.36,
		0.44,
		"PRESIDEN",
		false
	)
	makeFramedPortraitSouthWall(
		model,
		"WapresFrame",
		cx + 0.74,
		portraitY,
		wbZ,
		0.36,
		0.44,
		"WAPRES",
		false
	)

	-- Wall clock mounted east of whiteboard & wall calendar west of whiteboard on South wall
	makeWallClockSouthWall(model, cx + 1.95, floorY + 2.38, wbZ)
	makeWallCalendarSouthWall(model, cx - 2.05, floorY + 1.65, wbZ)

	-- Standing Indonesian Red-White flag tucked cleanly in South-West front corner (completely clear of SE doorway)
	makeCornerFlag(model, xInnerMin + 0.28, zInnerMax - 0.30, floorY)

	-- Teacher desk & chair (MejaGuru) near South-West front corner facing North (-Z), clear of flag & whiteboard
	makeTeacherDesk(
		model,
		"MejaGuru",
		xInnerMin + 0.62,
		zInnerMax - 1.10,
		xInnerMin + 1.66,
		zInnerMax - 0.56,
		floorY,
		"North"
	)

	-- Wooden class cabinet (LemariKelas) tucked neatly in NW corner facing South (+Z)
	makeCabinet(
		model,
		"LemariKelas",
		xInnerMin + 0.12,
		zInnerMin + 0.08,
		xInnerMin + 1.06,
		zInnerMin + 0.52,
		floorY,
		1.86,
		"South"
	)

	-- Educational posters (5S & 18 Karakter) on North interior wall facing South (+Z)
	-- Plus unique grade-specific wainscoting, Mading Hasil Karya Siswa, and posters
	local xInnerMaxWall = mt.x_max - TERRACE_INSET_M - 0.18
	local decor = GRADE_DECOR[grade] or GRADE_DECOR[1]
	local wainH = 0.95
	local wainT = 0.035

	-- Lower wall wainscoting along West, North, and South walls (plus East front wall segments)
	makeWainscoting(
		model,
		"WainscotWest",
		xInnerMin,
		zInnerMin,
		xInnerMin + wainT,
		zInnerMax,
		floorY,
		wainH,
		decor.wainscotColor
	)
	makeWainscoting(
		model,
		"WainscotNorth",
		xInnerMin,
		zInnerMin,
		xInnerMaxWall,
		zInnerMin + wainT,
		floorY,
		wainH,
		decor.wainscotColor
	)
	makeWainscoting(
		model,
		"WainscotSouth",
		xInnerMin,
		zInnerMax - wainT,
		xInnerMaxWall,
		zInnerMax,
		floorY,
		wainH,
		decor.wainscotColor
	)

	-- Unique student work board (Mading Hasil Karya Siswa) on West interior wall facing East
	makeStudentWorkBoard(
		model,
		"MadingKaryaSiswa",
		Vector3.new(xInnerMin + 0.06, floorY + 1.66, cz - 0.20),
		2.85,
		1.32,
		Vector3.new(1, 0, 0),
		decor.madingTitle,
		decor.cards,
		"mading_kelas_" .. tostring(grade),
		"Mading Kelas " .. tostring(grade)
	)

	-- North (back) wall educational posters & optional big creator plaque in Kelas 3
	if decor.hasCreatorPlaque then
		-- BIG FRAMED "MADE BY ADE7" PLAQUE #1 prominently centered on Kelas 3 North wall facing South (+Z)
		makeCreatorPlaque(
			model,
			"MadeByAde7Plaque",
			Vector3.new(cx + 0.20, floorY + 2.38, zInnerMin + 0.07),
			2.40,
			0.72,
			Vector3.new(0, 0, 1)
		)
	end

	-- Arrange grade-specific educational posters cleanly across the North interior wall
	local posterCount = #decor.posters
	local posterStartX = xInnerMin + 1.72
	local posterEndX = xInnerMaxWall - 0.65
	local posterSpan = math.max(1.2, posterEndX - posterStartX)
	local posterW = math.min(0.92, (posterSpan / math.max(1, posterCount)) - 0.16)
	local posterH = 0.86
	local posterY = if decor.hasCreatorPlaque then floorY + 1.44 else floorY + 1.72

	for i, pSpec in ipairs(decor.posters) do
		local frac = if posterCount > 1 then (i - 1) / (posterCount - 1) else 0.5
		local px = posterStartX + posterW / 2 + frac * math.max(0.1, posterSpan - posterW)
		local posterAssetId = if pSpec.assetKey
			then AssetIds.PostersKelas[pSpec.assetKey] or AssetIds.PostersRuangan[pSpec.assetKey]
			else nil
		makeDecorativePoster(
			model,
			"GradePoster_" .. tostring(i),
			Vector3.new(px, posterY, zInnerMin + 0.06),
			posterW,
			posterH,
			Vector3.new(0, 0, 1),
			pSpec.bg,
			pSpec.fg,
			pSpec.title,
			pSpec.body,
			posterAssetId
		)
	end

	-- Keep classic 5S & 18 Karakter posters on West wall flanking the Mading board (clear of corners)
	if mt.depth_m >= 7.0 then
		makeDecorativePoster(
			model,
			"EduPoster5S",
			Vector3.new(xInnerMin + 0.06, floorY + 1.68, zInnerMin + 1.00),
			0.76,
			0.92,
			Vector3.new(1, 0, 0),
			Color3.fromRGB(238, 248, 236),
			Color3.fromRGB(36, 98, 56),
			"5S & TATA TERTIB",
			"Senyum • Salam\nSapa • Sopan • Santun\nJaga Kebersihan Kelas",
			AssetIds.PostersRuangan.poster_hemat_air_listrik
		)
		makeDecorativePoster(
			model,
			"EduPosterKarakter",
			Vector3.new(xInnerMin + 0.06, floorY + 1.68, zInnerMax - 1.55),
			0.76,
			0.92,
			Vector3.new(1, 0, 0),
			Color3.fromRGB(244, 246, 254),
			Color3.fromRGB(34, 64, 128),
			"18 KARAKTER",
			"Religius • Jujur\nDisiplin • Kerja Keras\nMandiri • Cinta Tanah Air",
			AssetIds.PostersKelas.poster_pancasila
		)
	end

	-- Full true-1:1 SD classroom desk grid facing SOUTH (+Z): 3 columns E-W cleanly inside TERRACE_INSET_M = 2.40
	-- Front row sits at zInnerMax - 1.75 so the South-East doorway (z_max - 1.35) opens into a wide unobstructed front aisle
	-- kelas_3, 4, 5 (depth_m = 7.43 m): 4 rows = 12 double desks = 24 ExamSeats
	-- kelas_1, 2, 6 (depth_m = 6.57 m): 3 rows = 9 double desks = 18 ExamSeats
	local colCentersX = { cx - 1.98, cx, cx + 1.98 }
	local rowFrontZs: { number }
	if mt.depth_m >= 7.0 then
		rowFrontZs = { zInnerMax - 1.75, zInnerMax - 2.86, zInnerMax - 3.97, zInnerMax - 5.08 }
	else
		rowFrontZs = { zInnerMax - 1.75, zInnerMax - 2.90, zInnerMax - 4.05 }
	end

	-- Seat indices 1..4 are the 4 front-most easily accessible aisle seats (ForPlayer = true)
	local deskIdx = 0
	for rowIdx, frontZ in ipairs(rowFrontZs) do
		local rowSeatPairs: { { number } }
		if rowIdx == 1 then
			rowSeatPairs = { { 5, 1 }, { 2, 3 }, { 4, 6 } }
		else
			local base = (rowIdx - 1) * 6
			rowSeatPairs = {
				{ base + 1, base + 2 },
				{ base + 3, base + 4 },
				{ base + 5, base + 6 },
			}
		end

		for colIdx, colX in ipairs(colCentersX) do
			deskIdx += 1
			local pair = rowSeatPairs[colIdx]
			makeStudentDoubleDesk(
				model,
				"StudentDesk_" .. tostring(deskIdx),
				colX,
				frontZ,
				floorY,
				grade,
				z.id,
				pair[1],
				pair[2]
			)
		end
	end

	-- Proctor patrol waypoints along unobstructed SE-doorway front aisle (zInnerMax - 1.15) and East-center aisle (cx + 1.07)
	local wpFolder = Instance.new("Folder")
	wpFolder.Name = "PatrolWaypoints"
	wpFolder.Parent = model

	local waypointPositions = {
		Vector2.new(cx - 1.07, zInnerMax - 1.15),
		Vector2.new(cx + 1.07, zInnerMax - 1.15),
		Vector2.new(cx + 1.07, cz),
		Vector2.new(cx + 1.07, zInnerMin + 0.65),
	}
	for i, wpPos in ipairs(waypointPositions) do
		local wp = MapUtils.makePart(
			wpFolder,
			"WP_" .. tostring(i),
			Vector3.new(0.4, 0.2, 0.4),
			CFrame.new(wpPos.X * STUDS, (floorY + 0.12) * STUDS, wpPos.Y * STUDS),
			Color3.fromRGB(255, 255, 0),
			Enum.Material.SmoothPlastic,
			false,
			1
		)
		wp:SetAttribute("Order", i)
	end

	-- Ceiling fan (center) & 2 soft non-glare ceiling lamps scaled for the full-size classroom
	addCeilingFan(model, cx, cz, ceilingY - 0.08)
	addCeilingLamp(model, "CeilingLamp_W", cx - 1.85, cz, ceilingY - 0.08, 0.45, 28)
	addCeilingLamp(model, "CeilingLamp_E", cx + 1.85, cz, ceilingY - 0.08, 0.45, 28)

	-- Tiny NE corner potted plant & teacher desk textbook bundle (6 parts/room, 36 total)
	addClassroomMicroDetails(
		model,
		xInnerMin + 1.66,
		zInnerMax - 0.83,
		xInnerMaxWall - 0.24,
		zInnerMin + 0.24,
		floorY,
		grade
	)
end

local function buildRuangGuru(parent: Folder, z: ZoneDef)
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)

	local xInnerMin = mt.x_min + WALL_MARGIN_M
	local xInnerMax = mt.x_max - TERRACE_INSET_M - 0.20
	local zInnerMin = mt.z_min + WALL_MARGIN_M
	local zInnerMax = mt.z_max - WALL_MARGIN_M
	local cz = (zInnerMin + zInnerMax) / 2
	local cx = (xInnerMin + xInnerMax) / 2

	-- Wall data boards on West wall facing East
	local boardX = xInnerMin + 0.05
	MapUtils.makeSign(
		model,
		"JadwalKegiatanBoard",
		Vector3.new(0.04 * STUDS, 0.80 * STUDS, 1.04 * STUDS),
		CFrame.new(boardX * STUDS, (floorY + 1.68) * STUDS, (zInnerMin + 0.72) * STUDS),
		SchoolPalette.Interior.WhiteboardSurface,
		Color3.fromRGB(28, 64, 118),
		"JADWAL KEGIATAN\n• Upacara Senin\n• Literasi Pagi\n• KBM & Ujian",
		Enum.NormalId.Right,
		Enum.Font.GothamBold
	)
	MapUtils.makeSign(
		model,
		"DataIndukBoard",
		Vector3.new(0.04 * STUDS, 0.80 * STUDS, 1.04 * STUDS),
		CFrame.new(boardX * STUDS, (floorY + 1.68) * STUDS, cz * STUDS),
		Color3.fromRGB(244, 248, 240),
		Color3.fromRGB(36, 92, 54),
		"DATA INDUK HIDUP\nNPSN: 20400659\nAkreditasi: A\n±124 Siswa • 9 Guru",
		Enum.NormalId.Right,
		Enum.Font.GothamBold
	)
	MapUtils.makeSign(
		model,
		"ProgramKepsekBoard",
		Vector3.new(0.04 * STUDS, 0.80 * STUDS, 1.04 * STUDS),
		CFrame.new(boardX * STUDS, (floorY + 1.68) * STUDS, (zInnerMax - 0.72) * STUDS),
		Color3.fromRGB(252, 248, 234),
		Color3.fromRGB(112, 68, 32),
		"PROGRAM KERJA\nKEPALA SEKOLAH\nKurikulum Merdeka\nRamah Anak",
		Enum.NormalId.Right,
		Enum.Font.GothamBold
	)

	-- Papan Rapor Sekolah on North wall with ReportPrompt
	local reportX = xInnerMin + 1.70
	local reportBoard = MapUtils.makeSign(
		model,
		"PapanRapor",
		Vector3.new(1.30 * STUDS, 0.88 * STUDS, 0.05 * STUDS),
		CFrame.new(reportX * STUDS, (floorY + 1.62) * STUDS, (zInnerMin + 0.06) * STUDS),
		SchoolPalette.Interior.WhiteboardSurface,
		Color3.fromRGB(28, 72, 134),
		"PAPAN RAPOR\nSD NEGERI CIMPON\n(Lihat Nilai & Lencana)",
		Enum.NormalId.Back,
		Enum.Font.GothamBold
	)
	-- Wood border behind Papan Rapor
	MapUtils.makePart(
		model,
		"PapanRaporFrame",
		Vector3.new(1.38 * STUDS, 0.96 * STUDS, 0.04 * STUDS),
		CFrame.new(reportX * STUDS, (floorY + 1.62) * STUDS, (zInnerMin + 0.04) * STUDS),
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		false
	)
	local reportPrompt = Instance.new("ProximityPrompt")
	reportPrompt.Name = "ReportPrompt"
	reportPrompt.ActionText = "Lihat Rapor"
	reportPrompt.ObjectText = "Papan Rapor Sekolah"
	reportPrompt.MaxActivationDistance = Config.EXAM_PROMPT_MAX_DISTANCE
	reportPrompt.RequiresLineOfSight = true
	reportPrompt.HoldDuration = 0
	reportPrompt.Parent = reportBoard

	-- Wooden trophy cabinet (R. TAMU) on North-East wall (clear of East doorway)
	local cabX1 = xInnerMax - 1.85
	local cabX2 = xInnerMax - 0.45
	local cabZ1 = zInnerMin + 0.06
	local cabZ2 = zInnerMin + 0.46
	local cabModel = Instance.new("Model")
	cabModel.Name = "TrophyCabinet"
	cabModel.Parent = model

	MapUtils.makeBoxM(
		cabModel,
		"Back",
		cabX1,
		cabZ1,
		cabX2,
		cabZ1 + 0.05,
		floorY,
		1.88,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		cabModel,
		"SideW",
		cabX1,
		cabZ1,
		cabX1 + 0.05,
		cabZ2,
		floorY,
		1.88,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		cabModel,
		"SideE",
		cabX2 - 0.05,
		cabZ1,
		cabX2,
		cabZ2,
		floorY,
		1.88,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		cabModel,
		"Base",
		cabX1,
		cabZ1,
		cabX2,
		cabZ2,
		floorY,
		0.55,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	for _, shelfY in ipairs({ floorY + 0.96, floorY + 1.40, floorY + 1.84 }) do
		MapUtils.makeBoxM(
			cabModel,
			"Shelf",
			cabX1,
			cabZ1,
			cabX2,
			cabZ2,
			shelfY,
			0.04,
			SchoolPalette.Interior.DeskDarkWood,
			SchoolPalette.Materials.Wood,
			true
		)
	end
	MapUtils.makeSign(
		cabModel,
		"CabinetSign",
		Vector3.new(0.96 * STUDS, 0.24 * STUDS, 0.04 * STUDS),
		CFrame.new(((cabX1 + cabX2) / 2) * STUDS, (floorY + 2.02) * STUDS, (cabZ2 - 0.02) * STUDS),
		SchoolPalette.Exterior.SignBackground,
		SchoolPalette.Exterior.SignTextBlue,
		"R. TAMU",
		Enum.NormalId.Back,
		Enum.Font.GothamBold
	)
	-- Golden trophy cups on shelves
	for _, shelfY in ipairs({ floorY + 0.59, floorY + 1.00, floorY + 1.44 }) do
		for i = 0, 2 do
			local tx = cabX1 + 0.28 + i * 0.42
			local tz = (cabZ1 + cabZ2) / 2 + 0.04
			makeCylinderM(
				cabModel,
				"TrophyBase",
				Vector3.new(tx, shelfY + 0.04, tz),
				0.08,
				0.11,
				CFrame.Angles(0, 0, math.rad(90)),
				FRAME_DARK,
				SchoolPalette.Materials.Wood,
				false
			)
			makeCylinderM(
				cabModel,
				"TrophyCup",
				Vector3.new(tx, shelfY + 0.18, tz),
				0.20,
				0.14,
				CFrame.Angles(0, 0, math.rad(90)),
				GOLD_COLOR,
				SchoolPalette.Materials.Silver,
				false
			)
		end
	end

	-- Two teacher work desks & chairs arranged neatly on West-Center half
	makeTeacherDesk(
		model,
		"GuruDesk_1",
		xInnerMin + 1.05,
		cz - 1.25,
		xInnerMin + 1.65,
		cz - 0.15,
		floorY,
		"East"
	)
	makeTeacherDesk(
		model,
		"GuruDesk_2",
		xInnerMin + 1.05,
		cz + 0.25,
		xInnerMin + 1.65,
		cz + 1.35,
		floorY,
		"East"
	)

	-- Guest sofa + coffee table (South-East area, clear of East doorway)
	local sofaX1 = xInnerMax - 2.25
	local sofaX2 = xInnerMax - 0.65
	local sofaZ1 = zInnerMax - 0.72
	local sofaZ2 = zInnerMax - 0.14
	MapUtils.makeBoxM(
		model,
		"SofaBase",
		sofaX1,
		sofaZ1,
		sofaX2,
		sofaZ2,
		floorY,
		0.38,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		model,
		"SofaCushion",
		sofaX1 + 0.04,
		sofaZ1 + 0.02,
		sofaX2 - 0.04,
		sofaZ2 - 0.08,
		floorY + 0.38,
		0.10,
		SOFA_FABRIC,
		SchoolPalette.Materials.Carpet,
		true
	)
	MapUtils.makeBoxM(
		model,
		"SofaBack",
		sofaX1 + 0.04,
		sofaZ2 - 0.14,
		sofaX2 - 0.04,
		sofaZ2 - 0.02,
		floorY + 0.38,
		0.44,
		SOFA_FABRIC,
		SchoolPalette.Materials.Carpet,
		true
	)
	-- Coffee table
	MapUtils.makeBoxM(
		model,
		"CoffeeTable",
		sofaX1 + 0.24,
		sofaZ1 - 0.72,
		sofaX2 - 0.24,
		sofaZ1 - 0.20,
		floorY,
		0.44,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)

	-- Wainscot trim & administrative posters (Visi Misi, Struktur Guru, Kalender Pendidikan, Peta Bantul)
	local officeWain = Color3.fromRGB(142, 168, 138)
	makeWainscoting(
		model,
		"WainscotWest",
		xInnerMin,
		zInnerMin,
		xInnerMin + 0.035,
		zInnerMax,
		floorY,
		0.95,
		officeWain
	)
	makeWainscoting(
		model,
		"WainscotNorth",
		xInnerMin,
		zInnerMin,
		xInnerMax,
		zInnerMin + 0.035,
		floorY,
		0.95,
		officeWain
	)
	makeWainscoting(
		model,
		"WainscotSouth",
		xInnerMin,
		zInnerMax - 0.035,
		xInnerMax,
		zInnerMax,
		floorY,
		0.95,
		officeWain
	)
	makeDecorativePoster(
		model,
		"PosterVisiMisi",
		Vector3.new(cx - 0.45, floorY + 1.72, zInnerMax - 0.06),
		1.06,
		0.90,
		Vector3.new(0, 0, -1),
		Color3.fromRGB(238, 248, 236),
		Color3.fromRGB(28, 86, 46),
		"VISI & MISI SEKOLAH",
		"Berakhlak Mulia • Berprestasi\nBerbudaya Lingkungan\n& Ramah Anak",
		AssetIds.PostersRuangan.poster_guru_visi_misi
	)
	makeDecorativePoster(
		model,
		"PosterStrukturGuru",
		Vector3.new(cx + 0.78, floorY + 1.72, zInnerMax - 0.06),
		1.06,
		0.90,
		Vector3.new(0, 0, -1),
		Color3.fromRGB(232, 244, 254),
		Color3.fromRGB(26, 66, 122),
		"STRUKTUR ORGANISASI GURU",
		"Kepala Sekolah\nGuru Kelas 1–6\nGuru PAI & PJOK",
		AssetIds.PostersRuangan.poster_guru_struktur_organisasi
	)
	makeDecorativePoster(
		model,
		"PosterKalenderPendidikan",
		Vector3.new(xInnerMin + 2.95, floorY + 1.66, zInnerMin + 0.06),
		0.92,
		0.84,
		Vector3.new(0, 0, 1),
		Color3.fromRGB(254, 246, 222),
		Color3.fromRGB(118, 68, 24),
		"KALENDER PENDIDIKAN",
		"Sem 1: Jul–Des\nSem 2: Jan–Jun\nSTS • SAS • ASPD/TKA"
	)
	makeDecorativePoster(
		model,
		"PosterPetaBantul",
		Vector3.new(xInnerMin + 0.65, floorY + 1.66, zInnerMax - 0.06),
		0.96,
		0.84,
		Vector3.new(0, 0, -1),
		Color3.fromRGB(228, 248, 244),
		Color3.fromRGB(24, 88, 82),
		"PETA KABUPATEN BANTUL",
		"DIY • Kapanewon\nSD Negeri Cimpon\nNPSN 20400659"
	)

	addCeilingFan(model, cx, cz, ceilingY - 0.08)
	addCeilingLamp(model, "CeilingLamp_W", cx - 1.75, cz, ceilingY - 0.08, 0.45, 26)
	addCeilingLamp(model, "CeilingLamp_E", cx + 1.75, cz, ceilingY - 0.08, 0.45, 26)
end

local function addBookReaderPrompt(
	target: BasePart,
	actionText: string?,
	objectText: string?,
	shelfCategory: string?
)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BookReaderPrompt"
	prompt.ActionText = actionText or "Baca Buku"
	prompt.ObjectText = objectText or "Perpustakaan Tunas Ilmu"
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 9
	prompt.HoldDuration = 0
	if shelfCategory and shelfCategory ~= "" then
		prompt:SetAttribute("ShelfCategory", shelfCategory)
		target:SetAttribute("ShelfCategory", shelfCategory)
	end
	prompt.Parent = target
end

local BOOK_PAGE_CREAM = Color3.fromRGB(240, 232, 210)
local BOOK_SPINE_BAND = Color3.fromRGB(236, 224, 188)

local function makeDetailedBookRow(
	parent: Instance,
	rowName: string,
	alongZ: boolean,
	facing: "East" | "West" | "North" | "South",
	fixedCoord: number,
	spanStart: number,
	spanEnd: number,
	baseY: number,
	depthM: number,
	seed: number
)
	local cursor = spanStart
	local bookIdx = 0
	local usableLen = spanEnd - spanStart
	local leanSlotA = 3 + (seed % 3)
	local leanSlotB = math.max(leanSlotA + 4, 9 + (seed % 2))

	local dirSign = if facing == "East" or facing == "South" then 1 else -1

	while cursor < spanEnd - 0.085 do
		bookIdx += 1
		local hHash = (bookIdx * 17 + seed * 31) % 97
		local wHash = (bookIdx * 23 + seed * 13) % 53

		local thickness = 0.044 + (wHash % 5) * 0.011
		if cursor + thickness > spanEnd then
			break
		end
		local heightM = 0.23 + (hHash % 6) * 0.022
		local bookDepth = depthM - 0.035 - ((hHash % 3) * 0.014)
		local col = BOOK_COLORS[((bookIdx * 3 + seed * 5) % #BOOK_COLORS) + 1]
		local isLeaning = (bookIdx == leanSlotA or bookIdx == leanSlotB)
			and usableLen > 1.2
			and (cursor + thickness + 0.09 < spanEnd)
		local tiltDeg = if isLeaning then (if bookIdx == leanSlotA then 14 else -13) else 0
		local tiltRad = math.rad(tiltDeg)

		local posAlong = cursor + thickness / 2
		if isLeaning then
			posAlong += 0.022
		end
		local protrude = (dirSign * (depthM / 2 - bookDepth / 2))
			- (dirSign * ((hHash % 3) * 0.008))
		local centerY = baseY + heightM / 2
		if isLeaning then
			centerY = baseY + (heightM / 2) * math.cos(tiltRad)
		end

		local bookCF: CFrame
		local bookSize: Vector3
		local pageCF: CFrame
		local pageSize: Vector3
		if alongZ then
			bookCF = CFrame.new((fixedCoord + protrude) * STUDS, centerY * STUDS, posAlong * STUDS)
				* CFrame.Angles(tiltRad, 0, 0)
			bookSize = Vector3.new(bookDepth * STUDS, heightM * STUDS, thickness * STUDS)
			pageSize = Vector3.new(
				(bookDepth - 0.022) * STUDS,
				0.018 * STUDS,
				math.max(0.03, (thickness - 0.014) * STUDS)
			)
			pageCF = bookCF * CFrame.new(0, (heightM / 2 - 0.004) * STUDS, 0)
		else
			bookCF = CFrame.new(posAlong * STUDS, centerY * STUDS, (fixedCoord + protrude) * STUDS)
				* CFrame.Angles(0, 0, tiltRad)
			bookSize = Vector3.new(thickness * STUDS, heightM * STUDS, bookDepth * STUDS)
			pageSize = Vector3.new(
				math.max(0.03, (thickness - 0.014) * STUDS),
				0.018 * STUDS,
				(bookDepth - 0.022) * STUDS
			)
			pageCF = bookCF * CFrame.new(0, (heightM / 2 - 0.004) * STUDS, 0)
		end

		local bookPart = MapUtils.makePart(
			parent,
			rowName .. "_B" .. tostring(bookIdx),
			bookSize,
			bookCF,
			col,
			SchoolPalette.Materials.Ceramic,
			false
		)
		bookPart.CastShadow = false

		-- Cream page-block edge peeking cleanly at top of book
		local pageTop = MapUtils.makePart(
			parent,
			rowName .. "_P" .. tostring(bookIdx),
			pageSize,
			pageCF,
			BOOK_PAGE_CREAM,
			SchoolPalette.Materials.Ceramic,
			false
		)
		pageTop.CastShadow = false

		-- Crisp library spine label strip on alternating books
		if bookIdx % 2 == 0 then
			local bandOffsetY = (heightM * 0.16) * STUDS
			local bandSize: Vector3
			local bandCF: CFrame
			if alongZ then
				bandSize = Vector3.new(
					0.010 * STUDS,
					0.032 * STUDS,
					math.max(0.03, (thickness - 0.012) * STUDS)
				)
				bandCF = bookCF
					* CFrame.new((dirSign * (bookDepth / 2 + 0.002)) * STUDS, bandOffsetY, 0)
			else
				bandSize = Vector3.new(
					math.max(0.03, (thickness - 0.012) * STUDS),
					0.032 * STUDS,
					0.010 * STUDS
				)
				bandCF = bookCF
					* CFrame.new(0, bandOffsetY, (dirSign * (bookDepth / 2 + 0.002)) * STUDS)
			end
			local bandPart = MapUtils.makePart(
				parent,
				rowName .. "_L" .. tostring(bookIdx),
				bandSize,
				bandCF,
				BOOK_SPINE_BAND,
				SchoolPalette.Materials.Ceramic,
				false
			)
			bandPart.CastShadow = false
		end

		local gap = if isLeaning then 0.058 elseif bookIdx % 7 == 0 then 0.048 else 0.014
		cursor += thickness + gap
	end
end

local function makeShelfCategorySign(
	parent: Instance,
	name: string,
	centerX: number,
	centerZ: number,
	shelfTopY: number,
	facing: "East" | "West" | "North" | "South",
	title: string,
	accentColor: Color3
)
	local signW = 1.48
	local signH = 0.28
	local signThick = 0.045
	local signY = shelfTopY + 0.24
	local alongZ = facing == "East" or facing == "West"
	local signSize = if alongZ
		then Vector3.new(signThick * STUDS, signH * STUDS, signW * STUDS)
		else Vector3.new(signW * STUDS, signH * STUDS, signThick * STUDS)

	local forwardShift = 0.06
	local sx = centerX
	local sz = centerZ
	local normalFace = Enum.NormalId.Front
	if facing == "East" then
		sx += forwardShift
		normalFace = Enum.NormalId.Right
	elseif facing == "West" then
		sx -= forwardShift
		normalFace = Enum.NormalId.Left
	elseif facing == "North" then
		sz -= forwardShift
		normalFace = Enum.NormalId.Front
	elseif facing == "South" then
		sz += forwardShift
		normalFace = Enum.NormalId.Back
	end

	local board = MapUtils.makePart(
		parent,
		name,
		signSize,
		CFrame.new(sx * STUDS, signY * STUDS, sz * STUDS),
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		false
	)

	-- Accent top trim strip
	local trimSize = if alongZ
		then Vector3.new((signThick + 0.015) * STUDS, 0.04 * STUDS, (signW + 0.04) * STUDS)
		else Vector3.new((signW + 0.04) * STUDS, 0.04 * STUDS, (signThick + 0.015) * STUDS)
	MapUtils.makePart(
		parent,
		name .. "_Trim",
		trimSize,
		CFrame.new(sx * STUDS, (signY + signH / 2 + 0.015) * STUDS, sz * STUDS),
		accentColor,
		SchoolPalette.Materials.Ceramic,
		false
	)

	-- Two neat brass mounting rods anchoring signboard onto the top of the bookshelf
	for _, off in ipairs({ -signW * 0.34, signW * 0.34 }) do
		local rx = if alongZ then sx else sx + off
		local rz = if alongZ then sz + off else sz
		MapUtils.makePart(
			parent,
			name .. "_Rod",
			Vector3.new(0.025 * STUDS, 0.14 * STUDS, 0.025 * STUDS),
			CFrame.new(rx * STUDS, (shelfTopY + 0.07) * STUDS, rz * STUDS),
			Color3.fromRGB(72, 74, 78),
			SchoolPalette.Materials.Iron,
			false
		)
	end

	if
		applySurfaceImage(
			board,
			normalFace,
			SHELF_SIGN_ASSETS[title],
			Enum.ScaleType.Fit,
			accentColor
		)
	then
		return
	end

	local gui = Instance.new("SurfaceGui")
	gui.Name = "CategoryGui"
	gui.Face = normalFace
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 96
	gui.LightInfluence = 0.25
	gui.Parent = board

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = accentColor
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.94, 0.84)
	label.Position = UDim2.fromScale(0.03, 0.08)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.Text = title
	label.TextColor3 = Color3.fromRGB(252, 250, 244)
	label.TextScaled = true
	label.Parent = bg
end

local function buildBookshelf(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorY: number,
	facing: "East" | "West" | "North" | "South",
	categoryLabel: string?,
	categoryKey: string?,
	accentColor: Color3?
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	if categoryKey and categoryKey ~= "" then
		model:SetAttribute("ShelfCategory", categoryKey)
	end

	local wood = SchoolPalette.Interior.DeskDarkWood
	local darkBack = Color3.fromRGB(72, 48, 28)
	local mat = SchoolPalette.Materials.Wood
	local h = 2.02
	local plankT = 0.045
	local sideT = 0.05
	local alongZ = facing == "East" or facing == "West"

	-- Outer recessed back panel acts as main solid collision & prompt anchor
	local backThick = 0.045
	local backX1, backX2, backZ1, backZ2 = x1, x2, z1, z2
	if facing == "East" then
		backX2 = x1 + backThick
	elseif facing == "West" then
		backX1 = x2 - backThick
	elseif facing == "North" then
		backZ1 = z2 - backThick
	else
		backZ2 = z1 + backThick
	end
	local framePart = MapUtils.makeBoxM(
		model,
		"BackPanel",
		backX1,
		backZ1,
		backX2,
		backZ2,
		floorY,
		h,
		darkBack,
		mat,
		true
	)

	-- Invisible snug collider across full bookshelf footprint for accurate walking collision
	local collider =
		MapUtils.makeBoxM(model, "Frame", x1, z1, x2, z2, floorY, h, wood, mat, true, 1)
	collider.CastShadow = false

	-- Left/Right end cheeks + plinth base + crown top
	if alongZ then
		MapUtils.makeBoxM(model, "SideA", x1, z1, x2, z1 + sideT, floorY, h, wood, mat, false)
		MapUtils.makeBoxM(model, "SideB", x1, z2 - sideT, x2, z2, floorY, h, wood, mat, false)
	else
		MapUtils.makeBoxM(model, "SideA", x1, z1, x1 + sideT, z2, floorY, h, wood, mat, false)
		MapUtils.makeBoxM(model, "SideB", x2 - sideT, z1, x2, z2, floorY, h, wood, mat, false)
	end
	MapUtils.makeBoxM(model, "BasePlinth", x1, z1, x2, z2, floorY, 0.11, wood, mat, false)
	MapUtils.makeBoxM(
		model,
		"TopCrown",
		x1 - (if alongZ then 0.02 else 0),
		z1 - (if alongZ then 0 else 0.02),
		x2 + (if alongZ then 0.02 else 0),
		z2 + (if alongZ then 0 else 0.02),
		floorY + h - 0.06,
		0.06,
		wood,
		mat,
		false
	)

	-- Shelf divider planks and varied standing books
	local shelfLevels = { 0.12, 0.56, 1.00, 1.44 }
	local seedBase = 0
	for idx = 1, #name do
		seedBase += string.byte(name, idx) * idx
	end

	local shelfDepth = (if alongZ then (x2 - x1) else (z2 - z1)) - backThick - 0.03
	local fixedCoord = if facing == "East"
		then x1 + backThick + shelfDepth / 2 + 0.01
		elseif facing == "West" then x2 - backThick - shelfDepth / 2 - 0.01
		elseif facing == "North" then z2 - backThick - shelfDepth / 2 - 0.01
		else z1 + backThick + shelfDepth / 2 + 0.01
	local spanStart = (if alongZ then z1 else x1) + sideT + 0.04
	local spanEnd = (if alongZ then z2 else x2) - sideT - 0.04

	for sIdx, level in ipairs(shelfLevels) do
		if sIdx > 1 then
			MapUtils.makeBoxM(
				model,
				"ShelfPlank_" .. tostring(sIdx),
				x1,
				z1,
				x2,
				z2,
				floorY + level - plankT,
				plankT,
				wood,
				mat,
				false
			)
		end
		makeDetailedBookRow(
			model,
			"Row" .. tostring(sIdx),
			alongZ,
			facing,
			fixedCoord,
			spanStart,
			spanEnd,
			floorY + level,
			shelfDepth,
			seedBase + sIdx * 7
		)
	end

	-- Hanging category signboard above shelf + interactive BookReaderPrompt
	if categoryLabel and categoryLabel ~= "" then
		makeShelfCategorySign(
			model,
			"CategorySign",
			(x1 + x2) / 2,
			(z1 + z2) / 2,
			floorY + h,
			facing,
			categoryLabel,
			accentColor or Color3.fromRGB(36, 98, 62)
		)
		addBookReaderPrompt(framePart, "Pilih Buku: " .. categoryLabel, categoryLabel, categoryKey)
	end

	return model
end

local function makeMicroscopeProp(parent: Instance, name: string, posM: Vector3, yawDeg: number)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	local cf = CFrame.new(posM.X * STUDS, posM.Y * STUDS, posM.Z * STUDS)
		* CFrame.Angles(0, math.rad(yawDeg), 0)
	local metalDark = Color3.fromRGB(48, 54, 62)
	local silver = SchoolPalette.Mushola.MustakaSilver

	-- Base plate
	MapUtils.makePart(
		model,
		"Base",
		Vector3.new(0.18 * STUDS, 0.03 * STUDS, 0.24 * STUDS),
		cf * CFrame.new(0, 0.015 * STUDS, 0),
		metalDark,
		SchoolPalette.Materials.Iron,
		false
	)
	-- Curved/angled vertical arm
	MapUtils.makePart(
		model,
		"Arm",
		Vector3.new(0.038 * STUDS, 0.28 * STUDS, 0.045 * STUDS),
		cf * CFrame.new(0, 0.16 * STUDS, -0.07 * STUDS) * CFrame.Angles(math.rad(-14), 0, 0),
		SchoolPalette.Exterior.TerracePillarWhite,
		SchoolPalette.Materials.Ceramic,
		false
	)
	-- Specimen stage
	MapUtils.makePart(
		model,
		"Stage",
		Vector3.new(0.13 * STUDS, 0.018 * STUDS, 0.13 * STUDS),
		cf * CFrame.new(0, 0.12 * STUDS, 0.03 * STUDS),
		metalDark,
		SchoolPalette.Materials.Iron,
		false
	)
	-- Angled body tube & eyepiece
	local tube = MapUtils.makePart(
		model,
		"BodyTube",
		Vector3.new(0.22 * STUDS, 0.048 * STUDS, 0.048 * STUDS),
		cf * CFrame.new(0, 0.28 * STUDS, 0.02 * STUDS) * CFrame.Angles(0, 0, math.rad(72)),
		silver,
		SchoolPalette.Materials.Silver,
		false
	)
	tube.Shape = Enum.PartType.Cylinder
	local eyepiece = MapUtils.makePart(
		model,
		"Eyepiece",
		Vector3.new(0.06 * STUDS, 0.038 * STUDS, 0.038 * STUDS),
		cf * CFrame.new(0, 0.38 * STUDS, -0.015 * STUDS) * CFrame.Angles(0, 0, math.rad(72)),
		metalDark,
		SchoolPalette.Materials.Iron,
		false
	)
	eyepiece.Shape = Enum.PartType.Cylinder
end

local function makeErlenmeyerFlask(
	parent: Instance,
	name: string,
	posM: Vector3,
	liquidColor: Color3,
	scale: number?
)
	local s = scale or 1.0
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	-- Stacked tapered cylinders for crisp glass conical body + colored liquid inside
	local tiers = {
		{ y = 0.03, h = 0.06, d = 0.16, liq = true },
		{ y = 0.085, h = 0.055, d = 0.13, liq = true },
		{ y = 0.135, h = 0.05, d = 0.095, liq = false },
		{ y = 0.195, h = 0.08, d = 0.048, liq = false },
	}
	for idx, tier in ipairs(tiers) do
		makeCylinderM(
			model,
			"Glass_" .. tostring(idx),
			Vector3.new(posM.X, posM.Y + tier.y * s, posM.Z),
			tier.h * s,
			tier.d * s,
			CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(224, 244, 250),
			SchoolPalette.Materials.Glass,
			false,
			0.55
		)
		if tier.liq then
			makeCylinderM(
				model,
				"Liquid_" .. tostring(idx),
				Vector3.new(posM.X, posM.Y + (tier.y - 0.004) * s, posM.Z),
				(tier.h - 0.008) * s,
				(tier.d - 0.022) * s,
				CFrame.Angles(0, 0, math.rad(90)),
				liquidColor,
				SchoolPalette.Materials.Ceramic,
				false,
				0.15
			)
		end
	end
end

local function makeTestTubeRack(parent: Instance, name: string, posM: Vector3)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	local wood = SchoolPalette.Interior.DeskDarkWood
	local mat = SchoolPalette.Materials.Wood

	local rackW = 0.42
	local rackD = 0.10
	local rackH = 0.16
	MapUtils.makeBoxM(
		model,
		"Base",
		posM.X - rackW / 2,
		posM.Z - rackD / 2,
		posM.X + rackW / 2,
		posM.Z + rackD / 2,
		posM.Y,
		0.022,
		wood,
		mat,
		false
	)
	MapUtils.makeBoxM(
		model,
		"TopBar",
		posM.X - rackW / 2,
		posM.Z - rackD / 2,
		posM.X + rackW / 2,
		posM.Z + rackD / 2,
		posM.Y + rackH - 0.022,
		0.022,
		wood,
		mat,
		false
	)
	for _, sx in ipairs({ -rackW / 2 + 0.014, rackW / 2 - 0.014 }) do
		MapUtils.makeBoxM(
			model,
			"Post",
			posM.X + sx - 0.014,
			posM.Z - rackD / 2 + 0.01,
			posM.X + sx + 0.014,
			posM.Z + rackD / 2 - 0.01,
			posM.Y + 0.022,
			rackH - 0.044,
			wood,
			mat,
			false
		)
	end

	local tubeColors = {
		Color3.fromRGB(224, 66, 62),
		Color3.fromRGB(52, 134, 212),
		Color3.fromRGB(64, 178, 88),
		Color3.fromRGB(238, 188, 52),
		Color3.fromRGB(154, 86, 188),
	}
	for i, col in ipairs(tubeColors) do
		local tx = posM.X - 0.14 + (i - 1) * 0.07
		makeCylinderM(
			model,
			"Tube_" .. tostring(i),
			Vector3.new(tx, posM.Y + 0.115, posM.Z),
			0.19,
			0.032,
			CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(228, 246, 252),
			SchoolPalette.Materials.Glass,
			false,
			0.55
		)
		makeCylinderM(
			model,
			"Liquid_" .. tostring(i),
			Vector3.new(tx, posM.Y + 0.075, posM.Z),
			0.095,
			0.022,
			CFrame.Angles(0, 0, math.rad(90)),
			col,
			SchoolPalette.Materials.Ceramic,
			false,
			0.10
		)
	end
end

local function makeLabGlobe(parent: Instance, name: string, posM: Vector3, floorY: number)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	-- Pedestal stand
	MapUtils.makeBoxM(
		model,
		"Stand",
		posM.X - 0.24,
		posM.Z - 0.24,
		posM.X + 0.24,
		posM.Z + 0.24,
		floorY,
		0.82,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	local topY = floorY + 0.82
	makeCylinderM(
		model,
		"BaseDisk",
		Vector3.new(posM.X, topY + 0.025, posM.Z),
		0.05,
		0.28,
		CFrame.Angles(0, 0, math.rad(90)),
		GOLD_COLOR,
		SchoolPalette.Materials.Silver,
		false
	)
	makeCylinderM(
		model,
		"AxisRod",
		Vector3.new(posM.X, topY + 0.26, posM.Z),
		0.48,
		0.026,
		CFrame.Angles(0, 0, math.rad(76)),
		GOLD_COLOR,
		SchoolPalette.Materials.Silver,
		false
	)
	local globeY = topY + 0.30
	local globe = MapUtils.makePart(
		model,
		"GlobeBall",
		Vector3.new(0.42 * STUDS, 0.42 * STUDS, 0.42 * STUDS),
		CFrame.new(posM.X * STUDS, globeY * STUDS, posM.Z * STUDS),
		Color3.fromRGB(48, 128, 206),
		SchoolPalette.Materials.Ceramic,
		false
	)
	globe.Shape = Enum.PartType.Ball
	-- Stylized green land patches wrapping globe
	local patches = {
		{ offset = Vector3.new(0.14, 0.06, 0.12), size = Vector3.new(0.14, 0.14, 0.12) },
		{ offset = Vector3.new(-0.15, -0.04, 0.10), size = Vector3.new(0.13, 0.16, 0.10) },
		{ offset = Vector3.new(0.04, 0.10, -0.16), size = Vector3.new(0.16, 0.12, 0.10) },
		{ offset = Vector3.new(-0.08, -0.08, -0.14), size = Vector3.new(0.12, 0.10, 0.12) },
	}
	for i, patch in ipairs(patches) do
		local p = MapUtils.makePart(
			model,
			"Continent_" .. tostring(i),
			patch.size * STUDS,
			CFrame.new(
				(posM.X + patch.offset.X) * STUDS,
				(globeY + patch.offset.Y) * STUDS,
				(posM.Z + patch.offset.Z) * STUDS
			),
			Color3.fromRGB(76, 168, 86),
			SchoolPalette.Materials.Ceramic,
			false
		)
		p.Shape = Enum.PartType.Ball
	end
end

local function buildRuangAlatLab(parent: Instance, mt: any, floorY: number, ceilingY: number)
	local labModel = Instance.new("Model")
	labModel.Name = "RuangAlatLab"
	labModel.Parent = parent

	-- Exact SW corner of sayap_selatan requested in Revision v6 (3.70 m wide x 4.08 m deep)
	local x1 = mt.x_min + 0.22
	local x2 = mt.x_min + 3.92
	local z1 = mt.z_max - 4.30
	local z2 = mt.z_max - 0.22
	local cxLab = (x1 + x2) / 2
	local czLab = (z1 + z2) / 2
	local wallH = ceilingY - floorY - 0.08
	local wallT = 0.14
	local wallColor = Color3.fromRGB(224, 238, 232)
	local doorW = 1.25
	local doorH = 2.18
	local doorZ = czLab

	-- Subtle cool-grey ceramic lab floor pad slightly above room floor to visually distinguish the lab
	MapUtils.makeBoxM(
		labModel,
		"LabFloorMat",
		x1 + 0.02,
		z1 + 0.02,
		x2 - 0.02,
		z2 - 0.02,
		floorY,
		0.015,
		Color3.fromRGB(212, 222, 218),
		SchoolPalette.Materials.Ceramic,
		false
	)

	-- North partition wall with viewing window (1.40 m wide, sill 1.05 m) so players can peek inside
	local winA = cxLab - 0.70
	local winB = cxLab + 0.70
	MapUtils.makeBoxM(
		labModel,
		"NorthWall_W",
		x1,
		z1,
		winA,
		z1 + wallT,
		floorY,
		wallH,
		wallColor,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		labModel,
		"NorthWall_E",
		winB,
		z1,
		x2,
		z1 + wallT,
		floorY,
		wallH,
		wallColor,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		labModel,
		"NorthWall_Sill",
		winA,
		z1,
		winB,
		z1 + wallT,
		floorY,
		1.05,
		wallColor,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		labModel,
		"NorthWall_Head",
		winA,
		z1,
		winB,
		z1 + wallT,
		floorY + 2.20,
		wallH - 2.20,
		wallColor,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		labModel,
		"NorthWindowGlass",
		winA,
		z1 + wallT * 0.4,
		winB,
		z1 + wallT * 0.6,
		floorY + 1.05,
		1.15,
		SchoolPalette.Exterior.WindowGlass,
		SchoolPalette.Materials.Glass,
		false,
		0.65
	)
	-- Wood window frame trim
	for _, fx in ipairs({ winA, winB - 0.05 }) do
		MapUtils.makeBoxM(
			labModel,
			"NorthWinTrim",
			fx,
			z1 - 0.01,
			fx + 0.05,
			z1 + wallT + 0.01,
			floorY + 1.05,
			1.15,
			FRAME_DARK,
			SchoolPalette.Materials.Wood,
			false
		)
	end

	-- East partition wall with clean open doorway facing East into the reading area
	local doorA = doorZ - doorW / 2
	local doorB = doorZ + doorW / 2
	MapUtils.makeBoxM(
		labModel,
		"EastWall_N",
		x2 - wallT,
		z1,
		x2,
		doorA,
		floorY,
		wallH,
		wallColor,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		labModel,
		"EastWall_S",
		x2 - wallT,
		doorB,
		x2,
		z2,
		floorY,
		wallH,
		wallColor,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		labModel,
		"EastWall_Header",
		x2 - wallT,
		doorA,
		x2,
		doorB,
		floorY + doorH,
		wallH - doorH,
		wallColor,
		SchoolPalette.Materials.Wall,
		true
	)
	-- Wood door frame trim
	MapUtils.makeBoxM(
		labModel,
		"DoorFrame_N",
		x2 - wallT - 0.02,
		doorA,
		x2 + 0.02,
		doorA + 0.06,
		floorY,
		doorH,
		FRAME_DARK,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makeBoxM(
		labModel,
		"DoorFrame_S",
		x2 - wallT - 0.02,
		doorB - 0.06,
		x2 + 0.02,
		doorB,
		floorY,
		doorH,
		FRAME_DARK,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makeBoxM(
		labModel,
		"DoorFrame_Top",
		x2 - wallT - 0.02,
		doorA,
		x2 + 0.02,
		doorB,
		floorY + doorH - 0.06,
		0.06,
		FRAME_DARK,
		SchoolPalette.Materials.Wood,
		false
	)

	-- Overhead signboard facing East above the doorway
	MapUtils.makeSign(
		labModel,
		"LabSignboard",
		Vector3.new(0.05 * STUDS, 0.34 * STUDS, 1.56 * STUDS),
		CFrame.new((x2 + 0.04) * STUDS, (floorY + doorH + 0.28) * STUDS, doorZ * STUDS),
		Color3.fromRGB(24, 92, 108),
		Color3.fromRGB(250, 252, 252),
		"RUANG ALAT LAB",
		Enum.NormalId.Right,
		Enum.Font.GothamBold
	)

	-- 1. Metal/wood storage rack along North inner wall
	local rx1 = x1 + 0.22
	local rx2 = x1 + 2.35
	local rz1 = z1 + 0.18
	local rz2 = z1 + 0.58
	for _, px in ipairs({ rx1, (rx1 + rx2) / 2 - 0.025, rx2 - 0.05 }) do
		for _, pz in ipairs({ rz1, rz2 - 0.05 }) do
			MapUtils.makeBoxM(
				labModel,
				"LabRackPost",
				px,
				pz,
				px + 0.05,
				pz + 0.05,
				floorY + 0.015,
				1.86,
				METAL_RACK,
				SchoolPalette.Materials.Iron,
				true
			)
		end
	end
	for _, shY in ipairs({ floorY + 0.28, floorY + 0.86, floorY + 1.44 }) do
		MapUtils.makeBoxM(
			labModel,
			"LabRackShelf",
			rx1,
			rz1,
			rx2,
			rz2,
			shY,
			0.035,
			SchoolPalette.Interior.DeskDarkWood,
			SchoolPalette.Materials.Wood,
			true
		)
	end
	-- Reagent bottles & boxed science kits on storage shelves
	local kitColors = {
		Color3.fromRGB(52, 134, 198),
		Color3.fromRGB(72, 168, 92),
		Color3.fromRGB(224, 152, 48),
		Color3.fromRGB(198, 68, 64),
	}
	for i, kCol in ipairs(kitColors) do
		local kx = rx1 + 0.16 + (i - 1) * 0.46
		MapUtils.makeBoxM(
			labModel,
			"ScienceKit_" .. tostring(i),
			kx,
			rz1 + 0.08,
			kx + 0.34,
			rz2 - 0.08,
			floorY + 0.315,
			0.24,
			kCol,
			SchoolPalette.Materials.Ceramic,
			false
		)
	end
	makeErlenmeyerFlask(
		labModel,
		"ShelfFlask_1",
		Vector3.new(rx1 + 0.40, floorY + 0.895, (rz1 + rz2) / 2),
		Color3.fromRGB(56, 178, 224),
		0.95
	)
	makeErlenmeyerFlask(
		labModel,
		"ShelfFlask_2",
		Vector3.new(rx1 + 0.82, floorY + 0.895, (rz1 + rz2) / 2),
		Color3.fromRGB(238, 174, 48),
		0.90
	)
	makeErlenmeyerFlask(
		labModel,
		"ShelfFlask_3",
		Vector3.new(rx1 + 1.24, floorY + 0.895, (rz1 + rz2) / 2),
		Color3.fromRGB(92, 196, 98),
		1.00
	)

	-- 2. Low wooden supply counter along South-West corner (clear of South window)
	local sx1 = x1 + 0.22
	local sx2 = x1 + 1.92
	local sz1 = z2 - 0.56
	local sz2 = z2 - 0.16
	MapUtils.makeBoxM(
		labModel,
		"SupplyCabinet",
		sx1,
		sz1,
		sx2,
		sz2,
		floorY + 0.015,
		0.84,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	makeErlenmeyerFlask(
		labModel,
		"CounterFlask_1",
		Vector3.new(sx1 + 0.38, floorY + 0.855, (sz1 + sz2) / 2),
		Color3.fromRGB(218, 86, 152),
		0.95
	)
	makeErlenmeyerFlask(
		labModel,
		"CounterFlask_2",
		Vector3.new(sx1 + 0.72, floorY + 0.855, (sz1 + sz2) / 2),
		Color3.fromRGB(72, 134, 224),
		0.90
	)

	-- 3. Main Lab Prep Table with microscopes, flasks, test tube rack, magnifying glass & bar magnets
	local tx1 = x1 + 0.38
	local tx2 = x1 + 2.18
	local tz1 = z1 + 1.56
	local tz2 = z1 + 2.40
	local tableH = 0.78
	local topY = floorY + tableH
	MapUtils.makeBoxM(
		labModel,
		"LabPrepTop",
		tx1,
		tz1,
		tx2,
		tz2,
		topY - 0.045,
		0.045,
		PORCELAIN_WHITE,
		SchoolPalette.Materials.Ceramic,
		true
	)
	for _, lx in ipairs({ tx1 + 0.05, tx2 - 0.10 }) do
		for _, lz in ipairs({ tz1 + 0.05, tz2 - 0.10 }) do
			MapUtils.makeBoxM(
				labModel,
				"LabPrepLeg",
				lx,
				lz,
				lx + 0.05,
				lz + 0.05,
				floorY + 0.015,
				tableH - 0.06,
				METAL_RACK,
				SchoolPalette.Materials.Iron,
				true
			)
		end
	end

	-- Two microscopes
	makeMicroscopeProp(labModel, "Microscope_1", Vector3.new(tx1 + 0.36, topY, tz1 + 0.42), 20)
	makeMicroscopeProp(labModel, "Microscope_2", Vector3.new(tx1 + 0.82, topY, tz1 + 0.40), -18)

	-- Test tube rack with 5 colored tubes
	makeTestTubeRack(labModel, "TestTubeRack", Vector3.new(tx1 + 1.44, topY, tz1 + 0.24))

	-- Erlenmeyer flasks with colorful liquids
	makeErlenmeyerFlask(
		labModel,
		"PrepFlask_Cyan",
		Vector3.new(tx1 + 1.24, topY, tz2 - 0.24),
		Color3.fromRGB(58, 198, 224),
		1.0
	)
	makeErlenmeyerFlask(
		labModel,
		"PrepFlask_Green",
		Vector3.new(tx1 + 1.48, topY, tz2 - 0.22),
		Color3.fromRGB(78, 196, 98),
		0.88
	)
	makeErlenmeyerFlask(
		labModel,
		"PrepFlask_Amber",
		Vector3.new(tx1 + 1.66, topY, tz2 - 0.36),
		Color3.fromRGB(238, 168, 48),
		0.95
	)

	-- Magnifying glass resting flat on prep table
	local mgPos = Vector3.new(tx1 + 0.56, topY + 0.016, tz2 - 0.22)
	makeCylinderM(
		labModel,
		"MagnifierRim",
		mgPos,
		0.02,
		0.14,
		CFrame.Angles(0, 0, math.rad(90)),
		METAL_RACK,
		SchoolPalette.Materials.Silver,
		false
	)
	makeCylinderM(
		labModel,
		"MagnifierLens",
		mgPos,
		0.016,
		0.115,
		CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(214, 242, 250),
		SchoolPalette.Materials.Glass,
		false,
		0.55
	)
	MapUtils.makePart(
		labModel,
		"MagnifierHandle",
		Vector3.new(0.16 * STUDS, 0.022 * STUDS, 0.028 * STUDS),
		CFrame.new((mgPos.X + 0.13) * STUDS, mgPos.Y * STUDS, (mgPos.Z + 0.04) * STUDS)
			* CFrame.Angles(0, math.rad(-18), 0),
		FRAME_DARK,
		SchoolPalette.Materials.Wood,
		false
	)

	-- Classic red/blue bar magnets pair
	for idx, offZ in ipairs({ 0, 0.085 }) do
		local mx = tx1 + 0.96
		local mz = tz2 - 0.28 + offZ
		MapUtils.makeBoxM(
			labModel,
			"MagnetRed_" .. tostring(idx),
			mx,
			mz,
			mx + 0.09,
			mz + 0.042,
			topY,
			0.026,
			Color3.fromRGB(204, 46, 42),
			SchoolPalette.Materials.Iron,
			false
		)
		MapUtils.makeBoxM(
			labModel,
			"MagnetBlue_" .. tostring(idx),
			mx + 0.09,
			mz,
			mx + 0.18,
			mz + 0.042,
			topY,
			0.026,
			Color3.fromRGB(42, 92, 186),
			SchoolPalette.Materials.Iron,
			false
		)
	end

	-- 4. Spinning globe on wooden corner stand in North-East corner
	makeLabGlobe(labModel, "GlobeIPA", Vector3.new(x2 - 0.56, floorY, z1 + 0.62), floorY)

	-- 5. Poster Keselamatan Laboratorium on East inner wall facing West into the lab
	makeDecorativePoster(
		labModel,
		"PosterKeselamatanLab",
		Vector3.new(x2 - wallT - 0.04, floorY + 1.66, z1 + 0.72),
		0.92,
		0.88,
		Vector3.new(-1, 0, 0),
		Color3.fromRGB(254, 248, 224),
		Color3.fromRGB(154, 48, 36),
		"KESELAMATAN LAB",
		"• Hati-hati Benda Kaca\n• Gunakan Alat dengan Rapi\n• Laporkan Tumpahan\n• Cuci Tangan Setelah Praktik",
		AssetIds.PostersRuangan.poster_lab_keselamatan_ipa
	)

	addCeilingLamp(labModel, "CeilingLamp_Lab", cxLab, czLab, ceilingY - 0.08, 0.50, 22)
end

local function makeLibraryReadingChair(
	parent: Instance,
	name: string,
	cxM: number,
	czM: number,
	floorY: number,
	faceDir: Vector3,
	seatHeightM: number
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local wood = SchoolPalette.Interior.ChairDarkWood
	local mat = SchoolPalette.Materials.Wood
	local w = 0.42
	local d = 0.40
	local flat = Vector3.new(faceDir.X, 0, faceDir.Z).Unit
	local right = Vector3.new(-flat.Z, 0, flat.X)
	local baseCF = CFrame.fromMatrix(
		Vector3.new(cxM * STUDS, floorY * STUDS, czM * STUDS),
		right,
		Vector3.new(0, 1, 0),
		-flat
	)

	-- Real Seat instance so players can comfortably sit and read
	local seat = Instance.new("Seat")
	seat.Name = "SeatPlank"
	seat.Size = Vector3.new(w * STUDS, 0.04 * STUDS, d * STUDS)
	seat.CFrame = baseCF * CFrame.new(0, (seatHeightM - 0.02) * STUDS, 0)
	seat.Anchored = true
	seat.CanCollide = true
	seat.Color = wood
	seat.Material = mat
	seat.TopSurface = Enum.SurfaceType.Smooth
	seat.BottomSurface = Enum.SurfaceType.Smooth
	seat.Parent = model

	local sitPrompt = Instance.new("ProximityPrompt")
	sitPrompt.Name = "SitReadPrompt"
	sitPrompt.ActionText = "Duduk & Baca"
	sitPrompt.ObjectText = "Kursi Baca"
	sitPrompt.MaxActivationDistance = 7
	sitPrompt.RequiresLineOfSight = false
	sitPrompt.HoldDuration = 0
	sitPrompt.Parent = seat

	-- Soft muted sage fabric seat pad
	MapUtils.makePart(
		model,
		"SeatPad",
		Vector3.new((w - 0.05) * STUDS, 0.026 * STUDS, (d - 0.05) * STUDS),
		baseCF * CFrame.new(0, (seatHeightM + 0.012) * STUDS, 0),
		Color3.fromRGB(112, 148, 114),
		SchoolPalette.Materials.Carpet,
		false
	)

	local lx = (w / 2 - 0.035) * STUDS
	local lz = (d / 2 - 0.035) * STUDS
	for _, sx in ipairs({ -lx, lx }) do
		for _, sz in ipairs({ -lz, lz }) do
			MapUtils.makePart(
				model,
				"Leg",
				Vector3.new(0.04 * STUDS, (seatHeightM - 0.02) * STUDS, 0.04 * STUDS),
				baseCF * CFrame.new(sx, ((seatHeightM - 0.02) / 2) * STUDS, sz),
				wood,
				mat,
				true
			)
		end
	end

	local backH = 0.36
	for _, sx in ipairs({ -lx, lx }) do
		MapUtils.makePart(
			model,
			"BackPost",
			Vector3.new(0.04 * STUDS, backH * STUDS, 0.04 * STUDS),
			baseCF * CFrame.new(sx, (seatHeightM + backH / 2) * STUDS, lz),
			wood,
			mat,
			false
		)
	end
	MapUtils.makePart(
		model,
		"BackSlat",
		Vector3.new((w - 0.04) * STUDS, 0.14 * STUDS, 0.03 * STUDS),
		baseCF * CFrame.new(0, (seatHeightM + backH - 0.09) * STUDS, lz),
		wood,
		mat,
		false
	)
end

local function buildPojokBaca(parent: Instance, floorY: number)
	local corner = Instance.new("Model")
	corner.Name = "PojokBaca"
	corner.Parent = parent

	-- Placed cleanly in the open SE corner (clear of Table 4, Bookshelf_E3, and RuangAlatLab!)
	local mx1, mx2 = -3.95, -1.95
	local mz1, mz2 = 19.60, 21.55
	local matCX = (mx1 + mx2) / 2
	local matCZ = (mz1 + mz2) / 2

	-- Woven cream-green floor mat
	MapUtils.makeBoxM(
		corner,
		"MatBorder",
		mx1,
		mz1,
		mx2,
		mz2,
		floorY,
		0.018,
		Color3.fromRGB(84, 134, 88),
		SchoolPalette.Materials.Carpet,
		false
	)
	MapUtils.makeBoxM(
		corner,
		"MatCenter",
		mx1 + 0.12,
		mz1 + 0.12,
		mx2 - 0.12,
		mz2 - 0.12,
		floorY + 0.004,
		0.018,
		Color3.fromRGB(234, 224, 198),
		SchoolPalette.Materials.Carpet,
		false
	)
	for sIdx = 1, 5 do
		local sz = mz1 + 0.28 + (sIdx - 1) * 0.34
		MapUtils.makeBoxM(
			corner,
			"MatStripe_" .. tostring(sIdx),
			mx1 + 0.14,
			sz,
			mx2 - 0.14,
			sz + 0.07,
			floorY + 0.007,
			0.017,
			if sIdx % 2 == 0 then Color3.fromRGB(168, 196, 154) else Color3.fromRGB(214, 200, 168),
			SchoolPalette.Materials.Carpet,
			false
		)
	end

	-- 4 soft rounded reading cushions (real Seat instances!)
	local cushionSpecs = {
		{ x = mx1 + 0.48, z = mz1 + 0.48, col = Color3.fromRGB(108, 152, 108) },
		{ x = mx2 - 0.48, z = mz1 + 0.48, col = Color3.fromRGB(196, 154, 78) },
		{ x = mx1 + 0.48, z = mz2 - 0.48, col = Color3.fromRGB(86, 138, 146) },
		{ x = mx2 - 0.48, z = mz2 - 0.48, col = Color3.fromRGB(186, 108, 86) },
	}
	for cIdx, cSpec in ipairs(cushionSpecs) do
		local toCenter = Vector3.new(matCX - cSpec.x, 0, matCZ - cSpec.z).Unit
		local right = Vector3.new(-toCenter.Z, 0, toCenter.X)
		local seatCF = CFrame.fromMatrix(
			Vector3.new(cSpec.x * STUDS, (floorY + 0.085) * STUDS, cSpec.z * STUDS),
			right,
			Vector3.new(0, 1, 0),
			-toCenter
		)

		local cushionSeat = Instance.new("Seat")
		cushionSeat.Name = "CushionSeat_" .. tostring(cIdx)
		cushionSeat.Size = Vector3.new(0.58 * STUDS, 0.14 * STUDS, 0.58 * STUDS)
		cushionSeat.CFrame = seatCF
		cushionSeat.Anchored = true
		cushionSeat.CanCollide = true
		cushionSeat.Transparency = 1
		cushionSeat.TopSurface = Enum.SurfaceType.Smooth
		cushionSeat.BottomSurface = Enum.SurfaceType.Smooth
		cushionSeat.Parent = corner

		local sitPrompt = Instance.new("ProximityPrompt")
		sitPrompt.Name = "SitReadPrompt"
		sitPrompt.ActionText = "Duduk & Baca"
		sitPrompt.ObjectText = "Bantal Pojok Baca"
		sitPrompt.MaxActivationDistance = 7
		sitPrompt.RequiresLineOfSight = false
		sitPrompt.HoldDuration = 0
		sitPrompt.Parent = cushionSeat

		-- Puffy rounded cylinder body + piped center button
		local puff = makeCylinderM(
			corner,
			"CushionPuff_" .. tostring(cIdx),
			Vector3.new(cSpec.x, floorY + 0.08, cSpec.z),
			0.14,
			0.62,
			CFrame.Angles(0, 0, math.rad(90)),
			cSpec.col,
			SchoolPalette.Materials.Carpet,
			false
		)
		puff.CastShadow = true
		local button = makeCylinderM(
			corner,
			"CushionButton_" .. tostring(cIdx),
			Vector3.new(cSpec.x, floorY + 0.155, cSpec.z),
			0.025,
			0.12,
			CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(246, 238, 214),
			SchoolPalette.Materials.Carpet,
			false
		)
		button.CastShadow = false
	end

	-- Tiny wooden tray + 2 picture books in the center of the mat
	MapUtils.makePart(
		corner,
		"CenterTray",
		Vector3.new(0.50 * STUDS, 0.06 * STUDS, 0.42 * STUDS),
		CFrame.new(matCX * STUDS, (floorY + 0.05) * STUDS, matCZ * STUDS),
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makePart(
		corner,
		"CenterBook_1",
		Vector3.new(0.28 * STUDS, 0.032 * STUDS, 0.22 * STUDS),
		CFrame.new((matCX - 0.04) * STUDS, (floorY + 0.095) * STUDS, (matCZ - 0.02) * STUDS)
			* CFrame.Angles(0, math.rad(14), 0),
		Color3.fromRGB(164, 86, 54),
		SchoolPalette.Materials.Ceramic,
		false
	)
	MapUtils.makePart(
		corner,
		"CenterBook_2",
		Vector3.new(0.25 * STUDS, 0.028 * STUDS, 0.20 * STUDS),
		CFrame.new((matCX + 0.03) * STUDS, (floorY + 0.126) * STUDS, (matCZ + 0.03) * STUDS)
			* CFrame.Angles(0, math.rad(-18), 0),
		Color3.fromRGB(48, 98, 66),
		SchoolPalette.Materials.Ceramic,
		false
	)

	-- Low miniature forward-facing children's picture-book rack below South window sill (0.95 m)
	local rackX1, rackX2 = -3.75, -2.15
	local rackZ1, rackZ2 = 21.72, 22.14
	local rackCX = (rackX1 + rackX2) / 2
	local rackWood = Color3.fromRGB(178, 134, 82)
	local rackPart = MapUtils.makeBoxM(
		corner,
		"MiniPictureBookRack",
		rackX1,
		rackZ1,
		rackX2,
		rackZ2,
		floorY,
		0.76,
		rackWood,
		SchoolPalette.Materials.Wood,
		true
	)
	addBookReaderPrompt(rackPart, "Pilih Buku: Pojok Baca", "Rak Buku Anak")

	-- Sloped front face trim & 2 forward-facing picture book ledges
	for tIdx, tierY in ipairs({ 0.22, 0.48 }) do
		MapUtils.makeBoxM(
			corner,
			"RackLedge_" .. tostring(tIdx),
			rackX1 + 0.05,
			rackZ1 - 0.06,
			rackX2 - 0.05,
			rackZ1 + 0.02,
			floorY + tierY,
			0.035,
			SchoolPalette.Interior.DeskDarkWood,
			SchoolPalette.Materials.Wood,
			false
		)
		for bIdx = 1, 5 do
			local bx = rackX1 + 0.18 + (bIdx - 1) * 0.30
			local bColor = BOOK_COLORS[((bIdx * 2 + tIdx * 3) % #BOOK_COLORS) + 1]
			MapUtils.makePart(
				corner,
				"PicBook_" .. tostring(tIdx) .. "_" .. tostring(bIdx),
				Vector3.new(0.22 * STUDS, 0.24 * STUDS, 0.028 * STUDS),
				CFrame.new(bx * STUDS, (floorY + tierY + 0.14) * STUDS, (rackZ1 - 0.03) * STUDS)
					* CFrame.Angles(math.rad(-12), 0, 0),
				bColor,
				SchoolPalette.Materials.Ceramic,
				false
			)
		end
	end

	-- Cheerful header plaque on the miniature rack
	MapUtils.makeSign(
		corner,
		"PojokBacaSign",
		Vector3.new(1.24 * STUDS, 0.18 * STUDS, 0.035 * STUDS),
		CFrame.new(rackCX * STUDS, (floorY + 0.85) * STUDS, (rackZ1 + 0.18) * STUDS),
		Color3.fromRGB(54, 118, 72),
		Color3.fromRGB(252, 248, 232),
		"POJOK BACA",
		Enum.NormalId.Front,
		Enum.Font.GothamBlack
	)
end

local function buildGuestbookProps(
	parent: Instance,
	deskCX: number,
	deskCZ: number,
	deskTopY: number
)
	local ledgerModel = Instance.new("Model")
	ledgerModel.Name = "BukuTamuLedger"
	ledgerModel.Parent = parent

	-- Open hardcover ledger base facing South toward librarian / tilted slightly for visitors
	local cover = MapUtils.makePart(
		ledgerModel,
		"LedgerCover",
		Vector3.new(0.62 * STUDS, 0.026 * STUDS, 0.42 * STUDS),
		CFrame.new((deskCX - 0.18) * STUDS, (deskTopY + 0.013) * STUDS, (deskCZ - 0.02) * STUDS)
			* CFrame.Angles(0, math.rad(-8), 0),
		Color3.fromRGB(118, 36, 36),
		SchoolPalette.Materials.Ceramic,
		false
	)
	local guestPrompt = Instance.new("ProximityPrompt")
	guestPrompt.Name = "GuestbookPrompt"
	guestPrompt.ActionText = "Buku Tamu & Sirkulasi"
	guestPrompt.ObjectText = "Meja Pustakawan"
	guestPrompt.MaxActivationDistance = 9
	guestPrompt.RequiresLineOfSight = false
	guestPrompt.HoldDuration = 0
	guestPrompt.Parent = cover

	-- Left & right cream open pages
	for _, side in ipairs({ -1, 1 }) do
		local page = MapUtils.makePart(
			ledgerModel,
			if side < 0 then "LeftPage" else "RightPage",
			Vector3.new(0.285 * STUDS, 0.022 * STUDS, 0.375 * STUDS),
			cover.CFrame
				* CFrame.new((side * 0.145) * STUDS, 0.020 * STUDS, 0)
				* CFrame.Angles(0, 0, math.rad(-side * 4)),
			BOOK_PAGE_CREAM,
			SchoolPalette.Materials.Ceramic,
			false
		)
		local pGui = Instance.new("SurfaceGui")
		pGui.Face = Enum.NormalId.Top
		pGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		pGui.PixelsPerStud = 120
		pGui.LightInfluence = 0.35
		pGui.Parent = page

		local header = Instance.new("TextLabel")
		header.Size = UDim2.fromScale(0.9, 0.22)
		header.Position = UDim2.fromScale(0.05, 0.05)
		header.BackgroundTransparency = 1
		header.Font = Enum.Font.GothamBold
		header.Text = if side < 0 then "BUKU TAMU" else "SIRKULASI"
		header.TextColor3 = Color3.fromRGB(78, 52, 34)
		header.TextScaled = true
		header.Parent = pGui

		for lineIdx = 1, 5 do
			local rule = Instance.new("Frame")
			rule.Size = UDim2.fromScale(0.84, 0.02)
			rule.Position = UDim2.fromScale(0.08, 0.28 + lineIdx * 0.115)
			rule.BackgroundColor3 = Color3.fromRGB(186, 174, 152)
			rule.BorderSizePixel = 0
			rule.Parent = pGui
		end
	end

	-- Red ribbon bookmark down the center gutter
	MapUtils.makePart(
		ledgerModel,
		"BookmarkRibbon",
		Vector3.new(0.022 * STUDS, 0.014 * STUDS, 0.44 * STUDS),
		cover.CFrame * CFrame.new(0, 0.028 * STUDS, 0.02 * STUDS),
		Color3.fromRGB(172, 42, 42),
		SchoolPalette.Materials.Carpet,
		false
	)

	-- Ink stamp pad & wooden handle stamp beside the ledger
	local padX = deskCX + 0.34
	local padZ = deskCZ - 0.04
	MapUtils.makePart(
		ledgerModel,
		"StampPadCase",
		Vector3.new(0.18 * STUDS, 0.03 * STUDS, 0.13 * STUDS),
		CFrame.new(padX * STUDS, (deskTopY + 0.015) * STUDS, padZ * STUDS),
		Color3.fromRGB(54, 58, 66),
		SchoolPalette.Materials.Iron,
		false
	)
	MapUtils.makePart(
		ledgerModel,
		"StampPadInk",
		Vector3.new(0.15 * STUDS, 0.012 * STUDS, 0.10 * STUDS),
		CFrame.new(padX * STUDS, (deskTopY + 0.032) * STUDS, padZ * STUDS),
		Color3.fromRGB(32, 46, 108),
		SchoolPalette.Materials.Carpet,
		false
	)
	MapUtils.makePart(
		ledgerModel,
		"StampBase",
		Vector3.new(0.09 * STUDS, 0.035 * STUDS, 0.06 * STUDS),
		CFrame.new((padX + 0.18) * STUDS, (deskTopY + 0.018) * STUDS, padZ * STUDS),
		Color3.fromRGB(68, 72, 78),
		SchoolPalette.Materials.Ceramic,
		false
	)
	makeCylinderM(
		ledgerModel,
		"StampHandle",
		Vector3.new(padX + 0.18, deskTopY + 0.075, padZ),
		0.09,
		0.038,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		false
	)

	-- Neat stack of returned library books on East corner of desk
	for bIdx, bSpec in ipairs({
		{ w = 0.28, d = 0.21, col = Color3.fromRGB(38, 72, 114), yaw = 6 },
		{ w = 0.26, d = 0.19, col = Color3.fromRGB(48, 98, 66), yaw = -8 },
		{ w = 0.24, d = 0.18, col = Color3.fromRGB(178, 134, 52), yaw = 4 },
	}) do
		MapUtils.makePart(
			ledgerModel,
			"ReturnBook_" .. tostring(bIdx),
			Vector3.new(bSpec.w * STUDS, 0.036 * STUDS, bSpec.d * STUDS),
			CFrame.new(
				(deskCX + 0.68) * STUDS,
				(deskTopY + 0.018 + (bIdx - 1) * 0.036) * STUDS,
				(deskCZ + 0.06) * STUDS
			) * CFrame.Angles(0, math.rad(bSpec.yaw), 0),
			bSpec.col,
			SchoolPalette.Materials.Ceramic,
			false
		)
	end
end

local function buildPerpustakaan(parent: Folder, z: ZoneDef)
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)

	-- Match SchoolBuilder LIBRARY_PORCH_M synced from Config on North side so nothing clips the front wall
	local xInnerMin = mt.x_min + 0.25
	local xInnerMax = mt.x_max - 0.25
	local zInnerMin = mt.z_min + LIBRARY_PORCH_M + 0.22
	local zInnerMax = mt.z_max - 0.25
	local cx = (xInnerMin + xInnerMax) / 2
	local cz = (zInnerMin + zInnerMax) / 2

	-- Wainscot trim around Perpustakaan interior (warm leaf green + wood cap)
	local libWain = Color3.fromRGB(118, 174, 114)
	makeWainscoting(
		model,
		"WainscotWest",
		xInnerMin,
		zInnerMin,
		xInnerMin + 0.035,
		zInnerMax,
		floorY,
		0.86,
		libWain
	)
	makeWainscoting(
		model,
		"WainscotEast",
		xInnerMax - 0.035,
		zInnerMin,
		xInnerMax,
		zInnerMax,
		floorY,
		0.86,
		libWain
	)
	makeWainscoting(
		model,
		"WainscotSouth",
		xInnerMin,
		zInnerMax - 0.035,
		xInnerMax,
		zInnerMax,
		floorY,
		0.86,
		libWain
	)

	-- Bookshelves arranged symmetrically WITHOUT blocking any South/West window or SW RuangAlatLab!
	-- West wall window spans center ± 1.10 m, so keep Bookshelf_W1 North of that window
	local westWinCenterZ = (mt.z_min + LIBRARY_PORCH_M + mt.z_max) / 2
	buildBookshelf(
		model,
		"Bookshelf_W1",
		xInnerMin + 0.06,
		zInnerMin + 0.35,
		xInnerMin + 0.48,
		westWinCenterZ - 1.35,
		floorY,
		"East",
		"CERITA RAKYAT",
		"cerita_rakyat",
		Color3.fromRGB(15, 118, 110)
	)
	-- Relocated shelf cleanly along the North exterior wall of RuangAlatLab facing North
	buildBookshelf(
		model,
		"Bookshelf_N_Lab",
		mt.x_min + 1.05,
		mt.z_max - 4.74,
		mt.x_min + 3.45,
		mt.z_max - 4.32,
		floorY,
		"North",
		"FIKSI & CERPEN",
		"fiksi",
		Color3.fromRGB(180, 83, 9)
	)

	-- South shelf BETWEEN RuangAlatLab East wall and the East South window
	buildBookshelf(
		model,
		"Bookshelf_S1",
		cx - 1.32,
		zInnerMax - 0.48,
		cx + 1.32,
		zInnerMax - 0.06,
		floorY,
		"North",
		"SAINS & IPAS",
		"sains",
		Color3.fromRGB(29, 78, 216)
	)

	-- 3 tall wooden bookshelves along the SOLID East wall (facing West, away from glass)
	buildBookshelf(
		model,
		"Bookshelf_E1",
		xInnerMax - 0.48,
		zInnerMin + 1.95,
		xInnerMax - 0.06,
		zInnerMin + 3.95,
		floorY,
		"West",
		"SEJARAH & BUDAYA",
		"sejarah_budaya",
		Color3.fromRGB(153, 27, 27)
	)
	buildBookshelf(
		model,
		"Bookshelf_E2",
		xInnerMax - 0.48,
		zInnerMin + 4.35,
		xInnerMax - 0.06,
		zInnerMin + 6.35,
		floorY,
		"West",
		"BAHASA JAWA",
		"bahasa_jawa",
		Color3.fromRGB(120, 53, 15)
	)
	buildBookshelf(
		model,
		"Bookshelf_E3",
		xInnerMax - 0.48,
		zInnerMin + 6.75,
		xInnerMax - 0.06,
		zInnerMin + 8.75,
		floorY,
		"West",
		"KOLEKSI UMUM",
		nil,
		Color3.fromRGB(48, 98, 66)
	)

	-- Enclosed Ruang Alat Lab in SW corner of Perpustakaan Tunas Ilmu
	buildRuangAlatLab(model, mt, floorY, ceilingY)

	-- Rich literacy displays raised cleanly above hanging shelf category signboards
	makeStudentWorkBoard(
		model,
		"MadingLiterasi",
		Vector3.new(cx, floorY + 2.80, zInnerMax - 0.08),
		2.50,
		0.72,
		Vector3.new(0, 0, -1),
		"MADING LITERASI & RESENSI SISWA",
		{ "Cerita Rakyat", "Dongeng", "Puisi", "Resensi Buku", "Fabel", "Komik Edu" },
		"mading_perpus",
		"Mading Perpustakaan"
	)
	makeDecorativePoster(
		model,
		"PosterJendelaDunia",
		Vector3.new(xInnerMax - 0.07, floorY + 2.84, zInnerMin + 2.95),
		1.45,
		0.56,
		Vector3.new(-1, 0, 0),
		Color3.fromRGB(254, 246, 212),
		Color3.fromRGB(36, 92, 48),
		"BUKU ADALAH JENDELA DUNIA",
		"Membaca Membuka Wawasan & Masa Depan",
		AssetIds.PostersRuangan.poster_budaya_rumah_joglo
	)
	makeDecorativePoster(
		model,
		"PosterPohonLiterasi",
		Vector3.new(xInnerMax - 0.07, floorY + 2.84, zInnerMin + 5.35),
		1.45,
		0.56,
		Vector3.new(-1, 0, 0),
		Color3.fromRGB(232, 248, 232),
		Color3.fromRGB(32, 102, 48),
		"POHON LITERASI",
		"1 Daun = 1 Buku Selesai Dibaca",
		AssetIds.PostersRuangan.poster_budaya_batik_parang
	)
	makeDecorativePoster(
		model,
		"PosterBukuFavorit",
		Vector3.new(xInnerMax - 0.07, floorY + 2.84, zInnerMin + 7.75),
		1.45,
		0.56,
		Vector3.new(-1, 0, 0),
		Color3.fromRGB(228, 244, 254),
		Color3.fromRGB(26, 72, 128),
		"DAFTAR BUKU FAVORIT",
		"Ensiklopedia • Cerita Nusantara • Sains SD",
		AssetIds.PostersRuangan.poster_budaya_batik_kawung
	)
	makeDecorativePoster(
		model,
		"PosterAturanPerpus",
		Vector3.new(xInnerMin + 0.07, floorY + 2.82, zInnerMin + 1.55),
		1.12,
		0.58,
		Vector3.new(1, 0, 0),
		Color3.fromRGB(252, 238, 232),
		Color3.fromRGB(122, 48, 42),
		"ATURAN PERPUSTAKAAN",
		"• Tenang & Rapi\n• Kembalikan Buku ke Rak",
		AssetIds.PostersRuangan.poster_budaya_gamelan_jawa
	)

	-- 4 low wooden reading tables positioned cleanly to open space for the SE Pojok Baca corner
	local tableSpecs = {
		{ x = mt.x_min + 3.40, z = zInnerMin + 2.74, hasPrompt = true },
		{ x = cx + 0.935, z = zInnerMin + 2.84, hasPrompt = true },
		{ x = cx + 0.935, z = zInnerMin + 5.14, hasPrompt = true },
		{ x = cx + 0.935, z = zInnerMin + 7.39, hasPrompt = true },
	}
	for tIdx, spec in ipairs(tableSpecs) do
		local tableCX = spec.x
		local tz = spec.z
		local tName = "ReadingTable_" .. tostring(tIdx)
		local tablePart = MapUtils.makeBoxM(
			model,
			tName,
			tableCX - 0.82,
			tz - 0.46,
			tableCX + 0.82,
			tz + 0.46,
			floorY + 0.54,
			0.04,
			SchoolPalette.Interior.DeskDarkWood,
			SchoolPalette.Materials.Wood,
			true
		)
		if spec.hasPrompt then
			addBookReaderPrompt(tablePart, "Pilih Buku", "Meja Baca")
		end
		for _, lx in ipairs({ tableCX - 0.74, tableCX + 0.70 }) do
			for _, lz in ipairs({ tz - 0.38, tz + 0.34 }) do
				MapUtils.makeBoxM(
					model,
					tName .. "_Leg",
					lx,
					lz,
					lx + 0.05,
					lz + 0.05,
					floorY,
					0.54,
					SchoolPalette.Interior.DeskDarkWood,
					SchoolPalette.Materials.Wood,
					true
				)
			end
		end
		-- Small hardcover book prop with cream pages on table
		MapUtils.makeBoxM(
			model,
			tName .. "_Book",
			tableCX - 0.16,
			tz - 0.12,
			tableCX + 0.16,
			tz + 0.12,
			floorY + 0.58,
			0.03,
			BOOK_COLORS[(tIdx % #BOOK_COLORS) + 1],
			SchoolPalette.Materials.Ceramic,
			false
		)
		MapUtils.makeBoxM(
			model,
			tName .. "_BookPages",
			tableCX - 0.14,
			tz - 0.10,
			tableCX + 0.14,
			tz + 0.10,
			floorY + 0.60,
			0.015,
			BOOK_PAGE_CREAM,
			SchoolPalette.Materials.Ceramic,
			false
		)
		-- 4 interactive reading chairs (Seat + SitReadPrompt) around each table
		makeLibraryReadingChair(
			model,
			tName .. "_ChairN1",
			tableCX - 0.42,
			tz - 0.72,
			floorY,
			Vector3.new(0, 0, 1),
			0.34
		)
		makeLibraryReadingChair(
			model,
			tName .. "_ChairN2",
			tableCX + 0.42,
			tz - 0.72,
			floorY,
			Vector3.new(0, 0, 1),
			0.34
		)
		makeLibraryReadingChair(
			model,
			tName .. "_ChairS1",
			tableCX - 0.42,
			tz + 0.72,
			floorY,
			Vector3.new(0, 0, -1),
			0.34
		)
		makeLibraryReadingChair(
			model,
			tName .. "_ChairS2",
			tableCX + 0.42,
			tz + 0.72,
			floorY,
			Vector3.new(0, 0, -1),
			0.34
		)
	end

	-- Cozy Pojok Baca lesehan reading corner in sunlit SE area
	buildPojokBaca(model, floorY)

	-- Circulation desk cleanly inside North-East area (clear of North doorway)
	local deskX1 = xInnerMax - 2.95
	local deskX2 = xInnerMax - 1.05
	local deskZ1 = zInnerMin + 0.65
	local deskZ2 = zInnerMin + 1.25
	local deskCX = (deskX1 + deskX2) / 2
	local deskCZ = (deskZ1 + deskZ2) / 2
	local circulationDesk = MapUtils.makeBoxM(
		model,
		"CirculationDesk",
		deskX1,
		deskZ1,
		deskX2,
		deskZ2,
		floorY,
		0.90,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	local libraryDeskPrompt = Instance.new("ProximityPrompt")
	libraryDeskPrompt.Name = "LibraryDeskPrompt"
	libraryDeskPrompt.ActionText = "Pinjam & Baca Buku"
	libraryDeskPrompt.ObjectText = "Perpustakaan Tunas Ilmu"
	libraryDeskPrompt.RequiresLineOfSight = false
	libraryDeskPrompt.MaxActivationDistance = 12
	libraryDeskPrompt.HoldDuration = 0
	libraryDeskPrompt:SetAttribute("ActivityId", "perpustakaan")
	libraryDeskPrompt.Parent = circulationDesk
	buildGuestbookProps(model, deskCX, deskCZ, floorY + 0.90)
	MapUtils.makeSign(
		model,
		"LibrarySign",
		Vector3.new(1.50 * STUDS, 0.36 * STUDS, 0.04 * STUDS),
		CFrame.new(deskCX * STUDS, (floorY + 0.56) * STUDS, (deskZ1 - 0.02) * STUDS),
		SchoolPalette.Interior.LibraryWallLimeGreen,
		Color3.fromRGB(248, 250, 246),
		"PERPUSTAKAAN\nTUNAS ILMU",
		Enum.NormalId.Front,
		Enum.Font.GothamBold
	)
	makeLibraryReadingChair(
		model,
		"LibrarianChair",
		deskCX,
		deskZ2 + 0.38,
		floorY,
		Vector3.new(0, 0, -1),
		0.45
	)

	addCeilingFan(model, cx - 2.20, cz, ceilingY - 0.08)
	addCeilingFan(model, cx + 2.20, cz, ceilingY - 0.08)
	addCeilingLamp(model, "CeilingLamp_NW", cx - 2.40, cz - 2.00, ceilingY - 0.08, 0.45, 28)
	addCeilingLamp(model, "CeilingLamp_NE", cx + 2.40, cz - 2.00, ceilingY - 0.08, 0.45, 28)
	addCeilingLamp(model, "CeilingLamp_SW", cx - 2.40, cz + 2.00, ceilingY - 0.08, 0.45, 28)
	addCeilingLamp(model, "CeilingLamp_SE", cx + 2.40, cz + 2.00, ceilingY - 0.08, 0.45, 28)
end

local function buildMushola(parent: Folder, z: ZoneDef)
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)

	-- Keep carpet cleanly inside the enclosed prayer hall (synced veranda insets from Config)
	local x1 = mt.x_min + 0.25
	local x2 = mt.x_max - MUSHOLA_EAST_VERANDA_M - 0.20
	local z1 = mt.z_min + 0.25
	local z2 = mt.z_max - MUSHOLA_SOUTH_VERANDA_M - 0.20
	local cz = (z1 + z2) / 2
	local cx = (x1 + x2) / 2

	-- Rich green/wood wainscoting inside Mushola
	local musholaWain = Color3.fromRGB(58, 128, 76)
	makeWainscoting(model, "WainscotWest", x1, z1, x1 + 0.035, z2, floorY, 0.92, musholaWain)
	makeWainscoting(model, "WainscotNorth", x1, z1, x2, z1 + 0.035, floorY, 0.92, musholaWain)
	makeWainscoting(model, "WainscotSouth", x1, z2 - 0.035, x2, z2, floorY, 0.92, musholaWain)

	-- Full red prayer carpet
	local prayerCarpet = MapUtils.makeBoxM(
		model,
		"PrayerCarpet",
		x1 + 0.18,
		z1 + 0.22,
		x2 - 0.14,
		z2 - 0.22,
		floorY,
		0.03,
		SchoolPalette.Mushola.CarpetRed,
		SchoolPalette.Materials.Carpet,
		false
	)
	prayerCarpet:SetAttribute("WorshipPromptType", "shalat")

	-- Non-intrusive wudhu water tap anchor on Mushola East veranda (North-East wall)
	local wudhuWallX = mt.x_max - MUSHOLA_EAST_VERANDA_M
	local wudhuTap = MapUtils.makeBoxM(
		model,
		"WudhuFaucetAnchor",
		wudhuWallX + 0.08,
		z1 + 0.25,
		wudhuWallX + 0.32,
		z1 + 0.45,
		floorY + 0.68,
		0.14,
		SchoolPalette.Mushola.MustakaSilver,
		SchoolPalette.Materials.Silver,
		false
	)
	wudhuTap:SetAttribute("WorshipPromptType", "wudhu")

	-- Gold-cream shaf (prayer row) stripes running North-South facing West (Qibla)
	local rowX = x1 + 1.10
	while rowX < x2 - 0.42 do
		MapUtils.makeBoxM(
			model,
			"ShafLine",
			rowX,
			z1 + 0.22,
			rowX + 0.05,
			z2 - 0.22,
			floorY + 0.031,
			0.008,
			SHAF_GOLD,
			SchoolPalette.Materials.Carpet,
			false
		)
		rowX += 1.10
	end

	-- Green-and-gold mihrab arch trim on West (Qibla) wall
	local mihrabX = mt.x_min + 0.22
	MapUtils.makePart(
		model,
		"MihrabPanel",
		Vector3.new(0.06 * STUDS, 2.45 * STUDS, 1.72 * STUDS),
		CFrame.new(mihrabX * STUDS, (floorY + 1.22) * STUDS, cz * STUDS),
		MIHRAB_GREEN,
		SchoolPalette.Materials.Ceramic,
		false
	)
	for _, pz in ipairs({ cz - 0.88, cz + 0.88 }) do
		MapUtils.makePart(
			model,
			"MihrabPillar",
			Vector3.new(0.14 * STUDS, 2.18 * STUDS, 0.14 * STUDS),
			CFrame.new((mihrabX + 0.04) * STUDS, (floorY + 1.09) * STUDS, pz * STUDS),
			SchoolPalette.Mushola.BrightGreenWall,
			SchoolPalette.Materials.Ceramic,
			false
		)
		MapUtils.makePart(
			model,
			"MihrabCap",
			Vector3.new(0.16 * STUDS, 0.10 * STUDS, 0.16 * STUDS),
			CFrame.new((mihrabX + 0.04) * STUDS, (floorY + 2.20) * STUDS, pz * STUDS),
			GOLD_COLOR,
			SchoolPalette.Materials.Silver,
			false
		)
	end
	-- Stepped arch crown trim in gold
	MapUtils.makePart(
		model,
		"MihrabArchBase",
		Vector3.new(0.14 * STUDS, 0.14 * STUDS, 1.94 * STUDS),
		CFrame.new((mihrabX + 0.04) * STUDS, (floorY + 2.32) * STUDS, cz * STUDS),
		GOLD_COLOR,
		SchoolPalette.Materials.Silver,
		false
	)
	MapUtils.makePart(
		model,
		"MihrabArchPeak",
		Vector3.new(0.14 * STUDS, 0.22 * STUDS, 1.18 * STUDS),
		CFrame.new((mihrabX + 0.04) * STUDS, (floorY + 2.50) * STUDS, cz * STUDS),
		GOLD_COLOR,
		SchoolPalette.Materials.Silver,
		false
	)
	MapUtils.makePart(
		model,
		"MihrabFinial",
		Vector3.new(0.12 * STUDS, 0.22 * STUDS, 0.44 * STUDS),
		CFrame.new((mihrabX + 0.04) * STUDS, (floorY + 2.68) * STUDS, cz * STUDS),
		GOLD_COLOR,
		SchoolPalette.Materials.Silver,
		false
	)

	-- Stepped wooden mimbar (pulpit) beside mihrab on North-West side facing East
	local mimbarModel = Instance.new("Model")
	mimbarModel.Name = "Mimbar"
	mimbarModel.Parent = model
	local mx1 = x1 + 0.16
	local mx2 = x1 + 0.88
	local mz1 = cz - 2.05
	local mz2 = cz - 1.25
	MapUtils.makeBoxM(
		mimbarModel,
		"Platform",
		mx1,
		mz1,
		mx2,
		mz2,
		floorY + 0.03,
		0.22,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		mimbarModel,
		"FrontPodium",
		mx2 - 0.18,
		mz1 + 0.04,
		mx2,
		mz2 - 0.04,
		floorY + 0.25,
		0.92,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		mimbarModel,
		"TopDesk",
		mx2 - 0.28,
		mz1 + 0.02,
		mx2 + 0.04,
		mz2 - 0.02,
		floorY + 1.17,
		0.05,
		SchoolPalette.Interior.ChairDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		mimbarModel,
		"GoldTrim",
		mx2 - 0.01,
		mz1 + 0.14,
		mx2 + 0.02,
		mz2 - 0.14,
		floorY + 0.66,
		0.14,
		GOLD_COLOR,
		SchoolPalette.Materials.Silver,
		false
	)

	-- Wooden mushaf shelf tucked neatly against North-West corner
	local shelfX1 = x1 + 0.06
	local shelfX2 = x1 + 0.46
	local shelfZ1 = z1 + 0.28
	local shelfZ2 = z1 + 1.65
	MapUtils.makeBoxM(
		model,
		"MushafShelf",
		shelfX1,
		shelfZ1,
		shelfX2,
		shelfZ2,
		floorY,
		1.20,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	for i = 0, 5 do
		MapUtils.makeBoxM(
			model,
			"Mushaf_" .. tostring(i),
			shelfX1 + 0.08,
			shelfZ1 + 0.14 + i * 0.19,
			shelfX2 + 0.02,
			shelfZ1 + 0.27 + i * 0.19,
			floorY + 0.90,
			0.22,
			if i % 2 == 0 then MIHRAB_GREEN else Color3.fromRGB(142, 46, 46),
			SchoolPalette.Materials.Ceramic,
			false
		)
	end
	-- Wooden lectern (rekal) on South side of mihrab
	MapUtils.makeBoxM(
		model,
		"LecternBase",
		x1 + 0.45,
		cz + 1.15,
		x1 + 0.85,
		cz + 1.55,
		floorY + 0.03,
		0.32,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)

	-- 3 Gold-Framed Calligraphy Panels above/flanking the Mihrab on West (Qibla) wall
	local calSpecs = {
		{ name = "Calligraphy_Allah", z = cz + 1.55, text = "ALLAH\nالله" },
		{
			name = "Calligraphy_Center",
			z = cz,
			text = "بِسْمِ اللّٰهِ الرَّحْمٰنِ الرَّحِيْمِ",
		},
		{ name = "Calligraphy_Muhammad", z = cz - 1.55, text = "MUHAMMAD\nمحمد" },
	}
	for idx, cSpec in ipairs(calSpecs) do
		local py = if idx == 2 then floorY + 3.05 else floorY + 2.38
		local pw = if idx == 2 then 1.85 else 0.72
		local ph = if idx == 2 then 0.56 else 0.72
		local pcf = CFrame.lookAt(
			Vector3.new(mihrabX + 0.06, py, cSpec.z) * STUDS,
			Vector3.new(mihrabX + 1.06, py, cSpec.z) * STUDS
		)
		MapUtils.makePart(
			model,
			cSpec.name .. "_Frame",
			Vector3.new((pw + 0.10) * STUDS, (ph + 0.10) * STUDS, 0.04 * STUDS),
			pcf,
			GOLD_COLOR,
			SchoolPalette.Materials.Silver,
			false
		)
		local panelSize = Vector3.new(pw * STUDS, ph * STUDS, 0.03 * STUDS)
		local panelCF = pcf * CFrame.new(0, 0, -0.025 * STUDS)
		if idx == 2 and AssetIds.PostersRuangan.poster_mushola_bismillah ~= "" then
			local panel = MapUtils.makePart(
				model,
				cSpec.name,
				panelSize,
				panelCF,
				CALLIGRAPHY_BG,
				SchoolPalette.Materials.Ceramic,
				false
			)
			applySurfaceImage(
				panel,
				Enum.NormalId.Front,
				AssetIds.PostersRuangan.poster_mushola_bismillah,
				Enum.ScaleType.Fit,
				CALLIGRAPHY_BG
			)
		else
			MapUtils.makeSign(
				model,
				cSpec.name,
				panelSize,
				panelCF,
				CALLIGRAPHY_BG,
				GOLD_COLOR,
				cSpec.text,
				Enum.NormalId.Front,
				Enum.Font.GothamBold
			)
		end
	end

	-- Islamic educational posters on North & South interior walls
	makeDecorativePoster(
		model,
		"PosterWudhu",
		Vector3.new(cx - 1.15, floorY + 1.72, z1 + 0.06),
		1.02,
		0.86,
		Vector3.new(0, 0, 1),
		Color3.fromRGB(234, 248, 242),
		Color3.fromRGB(22, 86, 54),
		"TATA CARA WUDHU",
		"Niat • Cuci Tangan\nBerkumur • Wajah\nLengan • Kepala • Kaki",
		AssetIds.PostersRuangan.poster_mushola_tata_wudhu
	)
	makeDecorativePoster(
		model,
		"PosterSholat",
		Vector3.new(cx + 1.15, floorY + 1.72, z1 + 0.06),
		1.02,
		0.86,
		Vector3.new(0, 0, 1),
		Color3.fromRGB(252, 246, 224),
		Color3.fromRGB(36, 78, 42),
		"TATA CARA SHOLAT",
		"Niat • Takbir • Al-Fatihah\nRukuk • I'tidal • Sujud\nTahiyat • Salam",
		AssetIds.PostersRuangan.poster_mushola_tata_sholat
	)
	makeDecorativePoster(
		model,
		"PosterAsmaulHusna",
		Vector3.new(cx - 1.15, floorY + 1.72, z2 - 0.06),
		1.02,
		0.86,
		Vector3.new(0, 0, -1),
		Color3.fromRGB(232, 246, 236),
		Color3.fromRGB(24, 82, 48),
		"ASMAUL HUSNA",
		"Ar-Rahman • Ar-Rahim\nAl-Malik • Al-Quddus\nAs-Salam • Al-Mu'min",
		AssetIds.PostersRuangan.poster_mushola_doa_belajar
	)
	makeDecorativePoster(
		model,
		"PosterJadwalSholat",
		Vector3.new(cx + 1.15, floorY + 1.72, z2 - 0.06),
		1.02,
		0.86,
		Vector3.new(0, 0, -1),
		Color3.fromRGB(228, 242, 254),
		Color3.fromRGB(26, 68, 118),
		"JADWAL WAKTU SHOLAT",
		"Subuh • Dzuhur\nAshar • Maghrib\nIsya • Dhuha Sekolah"
	)

	addCeilingFan(model, cx, cz, ceilingY - 0.30)
	addCeilingLamp(model, "CeilingLamp_N", cx, cz - 1.80, ceilingY - 0.25, 0.45, 30)
	addCeilingLamp(model, "CeilingLamp_S", cx, cz + 1.80, ceilingY - 0.25, 0.45, 30)
end

local function buildRuangAlatOlahraga(parent: Folder, z: ZoneDef)
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)

	local xInnerMin = mt.x_min + WALL_MARGIN_M
	local xInnerMax = mt.x_max - TERRACE_INSET_M - 0.20
	local zInnerMin = mt.z_min + WALL_MARGIN_M
	local zInnerMax = mt.z_max - WALL_MARGIN_M
	local cx = (xInnerMin + xInnerMax) / 2
	local cz = (zInnerMin + zInnerMax) / 2

	-- Wide metal storage rack against North wall
	local rx1 = xInnerMin + 0.40
	local rx2 = xInnerMin + 3.60
	local rz1 = zInnerMin + 0.08
	local rz2 = zInnerMin + 0.56
	for _, px in ipairs({ rx1, (rx1 + rx2) / 2 - 0.025, rx2 - 0.05 }) do
		for _, pz in ipairs({ rz1, rz2 - 0.05 }) do
			MapUtils.makeBoxM(
				model,
				"RackPost",
				px,
				pz,
				px + 0.05,
				pz + 0.05,
				floorY,
				1.88,
				METAL_RACK,
				SchoolPalette.Materials.Iron,
				true
			)
		end
	end
	for _, shY in ipairs({ floorY + 0.26, floorY + 0.86, floorY + 1.46 }) do
		MapUtils.makeBoxM(
			model,
			"RackShelf",
			rx1,
			rz1,
			rx2,
			rz2,
			shY,
			0.04,
			METAL_RACK,
			SchoolPalette.Materials.Iron,
			true
		)
	end

	-- Colorful sports balls on rack shelves
	local ballSpecs = {
		{
			x = rx1 + 0.38,
			y = floorY + 0.42,
			color = Color3.fromRGB(242, 242, 240),
			name = "SoccerBall_1",
		},
		{
			x = rx1 + 0.80,
			y = floorY + 0.42,
			color = Color3.fromRGB(242, 242, 240),
			name = "SoccerBall_2",
		},
		{
			x = rx1 + 1.25,
			y = floorY + 0.42,
			color = Color3.fromRGB(218, 102, 34),
			name = "BasketBall_1",
		},
		{
			x = rx1 + 1.95,
			y = floorY + 0.42,
			color = Color3.fromRGB(218, 102, 34),
			name = "BasketBall_2",
		},
		{
			x = rx1 + 2.40,
			y = floorY + 0.42,
			color = Color3.fromRGB(218, 102, 34),
			name = "BasketBall_3",
		},
		{
			x = rx1 + 0.50,
			y = floorY + 1.02,
			color = Color3.fromRGB(238, 206, 56),
			name = "VolleyBall_1",
		},
		{
			x = rx1 + 0.95,
			y = floorY + 1.02,
			color = Color3.fromRGB(52, 118, 194),
			name = "VolleyBall_2",
		},
		{
			x = rx1 + 1.95,
			y = floorY + 1.02,
			color = Color3.fromRGB(238, 206, 56),
			name = "VolleyBall_3",
		},
		{
			x = rx1 + 2.45,
			y = floorY + 1.02,
			color = Color3.fromRGB(52, 118, 194),
			name = "VolleyBall_4",
		},
	}
	for _, b in ipairs(ballSpecs) do
		local ball = MapUtils.makePart(
			model,
			b.name,
			Vector3.new(0.24 * STUDS, 0.24 * STUDS, 0.24 * STUDS),
			CFrame.new(b.x * STUDS, b.y * STUDS, ((rz1 + rz2) / 2) * STUDS),
			b.color,
			SchoolPalette.Materials.Ceramic,
			false
		)
		ball.Shape = Enum.PartType.Ball
	end

	-- Stacked orange cones on floor (clear of East doorway)
	for stackIdx, sx in ipairs({ rx2 + 0.45, rx2 + 0.90 }) do
		for i = 0, 3 do
			local coneY = floorY + 0.08 + i * 0.09
			makeCylinderM(
				model,
				"Cone_" .. tostring(stackIdx) .. "_" .. tostring(i),
				Vector3.new(sx, coneY, rz1 + 0.28),
				0.14,
				0.24 - i * 0.035,
				CFrame.Angles(0, 0, math.rad(90)),
				SchoolPalette.SportEquipment.ConeOrange,
				SchoolPalette.Materials.Ceramic,
				false
			)
		end
	end

	-- Rolled blue and green gym mats near South-West floor
	local matSpecs = {
		{
			x = xInnerMin + 1.25,
			z = zInnerMax - 0.30,
			y = floorY + 0.14,
			color = Color3.fromRGB(48, 108, 178),
			name = "GymMatBlue",
		},
		{
			x = xInnerMin + 1.25,
			z = zInnerMax - 0.64,
			y = floorY + 0.14,
			color = Color3.fromRGB(58, 148, 88),
			name = "GymMatGreen",
		},
		{
			x = xInnerMin + 3.05,
			z = zInnerMax - 0.30,
			y = floorY + 0.14,
			color = Color3.fromRGB(198, 68, 56),
			name = "GymMatRed",
		},
	}
	for _, mSpec in ipairs(matSpecs) do
		makeCylinderM(
			model,
			mSpec.name,
			Vector3.new(mSpec.x, mSpec.y, mSpec.z),
			1.50,
			0.26,
			CFrame.new(),
			mSpec.color,
			SchoolPalette.Materials.Carpet,
			true
		)
	end

	-- Wainscot trim & PJOK posters inside Ruang Alat Olahraga
	local sportWain = Color3.fromRGB(118, 126, 132)
	makeWainscoting(
		model,
		"WainscotWest",
		xInnerMin,
		zInnerMin,
		xInnerMin + 0.035,
		zInnerMax,
		floorY,
		0.88,
		sportWain
	)
	makeWainscoting(
		model,
		"WainscotSouth",
		xInnerMin,
		zInnerMax - 0.035,
		xInnerMax,
		zInnerMax,
		floorY,
		0.88,
		sportWain
	)
	makeDecorativePoster(
		model,
		"PosterCabangOlahraga",
		Vector3.new(xInnerMin + 1.60, floorY + 1.68, zInnerMax - 0.06),
		1.15,
		0.86,
		Vector3.new(0, 0, -1),
		Color3.fromRGB(228, 244, 254),
		Color3.fromRGB(26, 72, 128),
		"CABANG OLAHRAGA SD",
		"Sepak Bola • Bola Voli\nBasket • Bulu Tangkis\nAtletik & Senam"
	)
	makeDecorativePoster(
		model,
		"PosterPemanasanPJOK",
		Vector3.new(xInnerMin + 3.20, floorY + 1.68, zInnerMax - 0.06),
		1.15,
		0.86,
		Vector3.new(0, 0, -1),
		Color3.fromRGB(238, 248, 232),
		Color3.fromRGB(36, 98, 48),
		"PEMANASAN PJOK",
		"• Peregangan Kepala\n• Bahu & Lengan\n• Pinggang & Kaki",
		AssetIds.PostersRuangan.poster_pjok_pemanasan
	)

	addCeilingLamp(model, "CeilingLamp_W", cx - 1.80, cz, ceilingY - 0.08, 0.45, 24)
	addCeilingLamp(model, "CeilingLamp_E", cx + 1.80, cz, ceilingY - 0.08, 0.45, 24)
end

local function buildKantin(parent: Folder, z: ZoneDef)
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)
	local cx = (mt.x_min + mt.x_max) / 2
	local cz = (mt.z_min + mt.z_max) / 2

	-- 6.50 m wide open-East Kantin: solid West wall (no back door), North doorway to Dapur, South passage to Toilet East hallway
	-- Serving counter sits along the North-West/West-Center side with glass snack display, keeping East entrance wide open
	local counterX1 = mt.x_min + 0.32
	local counterX2 = mt.x_min + 2.85
	local counterZ1 = mt.z_min + 0.34
	local counterZ2 = mt.z_min + 0.96

	MapUtils.makeBoxM(
		model,
		"CounterBase",
		counterX1,
		counterZ1,
		counterX2,
		counterZ2,
		floorY,
		0.84,
		SchoolPalette.Exterior.TerracePillarWhite,
		SchoolPalette.Materials.Ceramic,
		true
	)
	MapUtils.makeBoxM(
		model,
		"CounterTop",
		counterX1 - 0.04,
		counterZ1 - 0.04,
		counterX2 + 0.04,
		counterZ2 + 0.04,
		floorY + 0.84,
		0.05,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	-- Glass snack display case on top of serving counter
	MapUtils.makeBoxM(
		model,
		"DisplayGlass",
		counterX1 + 0.16,
		counterZ1 + 0.08,
		counterX1 + 1.48,
		counterZ2 - 0.08,
		floorY + 0.89,
		0.42,
		Color3.fromRGB(224, 244, 248),
		SchoolPalette.Materials.Glass,
		false,
		0.55
	)

	-- Snack jars on countertop
	local jarColors = {
		Color3.fromRGB(224, 154, 48),
		Color3.fromRGB(198, 68, 56),
		Color3.fromRGB(76, 158, 72),
		Color3.fromRGB(186, 128, 72),
	}
	for i, jCol in ipairs(jarColors) do
		local jx = counterX1 + 1.65 + (i - 1) * 0.24
		local jz = (counterZ1 + counterZ2) / 2
		makeCylinderM(
			model,
			"SnackJar_" .. tostring(i),
			Vector3.new(jx, floorY + 1.00, jz),
			0.22,
			0.16,
			CFrame.Angles(0, 0, math.rad(90)),
			jCol,
			SchoolPalette.Materials.Glass,
			false,
			0.25
		)
		makeCylinderM(
			model,
			"JarLid_" .. tostring(i),
			Vector3.new(jx, floorY + 1.12, jz),
			0.03,
			0.17,
			CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(218, 58, 52),
			SchoolPalette.Materials.Ceramic,
			false
		)
	end

	-- 3 neat wooden dining tables + benches inside the wide 6.50 m kantin (leaving East walkway & North Dapur door clear)
	local tableSpecs = {
		{ x1 = mt.x_min + 0.55, x2 = mt.x_min + 1.95, z = mt.z_min + 2.45 },
		{ x1 = mt.x_min + 0.55, x2 = mt.x_min + 1.95, z = mt.z_min + 4.25 },
		{ x1 = mt.x_min + 2.65, x2 = mt.x_min + 4.05, z = mt.z_min + 3.45 },
	}
	for tIdx, tSpec in ipairs(tableSpecs) do
		local tableX1 = tSpec.x1
		local tableX2 = tSpec.x2
		local tz = tSpec.z
		local tName = "KantinTable_" .. tostring(tIdx)
		MapUtils.makeBoxM(
			model,
			tName,
			tableX1,
			tz - 0.36,
			tableX2,
			tz + 0.36,
			floorY + 0.68,
			0.04,
			SchoolPalette.Interior.DeskDarkWood,
			SchoolPalette.Materials.Wood,
			true
		)
		for _, lx in ipairs({ tableX1 + 0.06, tableX2 - 0.11 }) do
			for _, lz in ipairs({ tz - 0.30, tz + 0.25 }) do
				MapUtils.makeBoxM(
					model,
					tName .. "_Leg",
					lx,
					lz,
					lx + 0.05,
					lz + 0.05,
					floorY,
					0.68,
					SchoolPalette.Interior.DeskDarkWood,
					SchoolPalette.Materials.Wood,
					true
				)
			end
		end
		-- Two benches flanking North & South of each dining table
		for bSide, bz in ipairs({ tz - 0.62, tz + 0.62 }) do
			local bName = "KantinBench_" .. tostring(tIdx) .. "_" .. tostring(bSide)
			MapUtils.makeBoxM(
				model,
				bName,
				tableX1 + 0.08,
				bz - 0.14,
				tableX2 - 0.08,
				bz + 0.14,
				floorY + 0.40,
				0.04,
				SchoolPalette.Interior.ChairDarkWood,
				SchoolPalette.Materials.Wood,
				true
			)
			for _, lx in ipairs({ tableX1 + 0.16, tableX2 - 0.22 }) do
				MapUtils.makeBoxM(
					model,
					bName .. "_Leg",
					lx,
					bz - 0.10,
					lx + 0.05,
					bz + 0.10,
					floorY,
					0.40,
					SchoolPalette.Interior.ChairDarkWood,
					SchoolPalette.Materials.Wood,
					true
				)
			end
		end
	end

	-- Kantin signage & Menu Sehat / Jajanan Bersih posters on the solid West wall
	makeWainscoting(
		model,
		"WainscotWest",
		mt.x_min + 0.22,
		mt.z_min + 0.22,
		mt.x_min + 0.255,
		mt.z_max - 0.22,
		floorY,
		0.85,
		Color3.fromRGB(214, 168, 72)
	)
	makeDecorativePoster(
		model,
		"PapanMenuSehat",
		Vector3.new(mt.x_min + 0.27, floorY + 1.66, mt.z_min + 1.95),
		1.42,
		0.88,
		Vector3.new(1, 0, 0),
		Color3.fromRGB(254, 246, 212),
		Color3.fromRGB(92, 52, 16),
		"MENU SEHAT & HARGA",
		"Soto Ayam Rp 5.000\nNasi Rames Rp 5.000\nEs Teh / Susu Rp 2.000\nBuah Potong Rp 2.000",
		AssetIds.PostersRuangan.poster_kantin_menu_sehat
	)
	makeDecorativePoster(
		model,
		"PosterJajananBersih",
		Vector3.new(mt.x_min + 0.27, floorY + 1.66, mt.z_min + 3.85),
		1.32,
		0.88,
		Vector3.new(1, 0, 0),
		Color3.fromRGB(232, 248, 232),
		Color3.fromRGB(28, 92, 46),
		"JAJANAN BERSIH & SEHAT",
		"Bebas Pengawet\nCuci Tangan Sebelum Makan\nBuang Sampah di Tempatnya",
		AssetIds.PostersRuangan.poster_kantin_pilah_sampah
	)

	addCeilingLamp(model, "CeilingLamp_W", cx - 1.25, cz, ceilingY - 0.08, 0.45, 24)
	addCeilingLamp(model, "CeilingLamp_E", cx + 1.25, cz, ceilingY - 0.08, 0.45, 24)
end

local function buildDapur(parent: Folder, z: ZoneDef)
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)
	local cx = (mt.x_min + mt.x_max) / 2
	local cz = (mt.z_min + mt.z_max) / 2

	-- Wide 6.50 m Dapur (accessed from Kantin North doorway): sink, stove, prep counter & dish rack
	local sx1 = mt.x_min + 0.24
	local sx2 = mt.x_min + 0.90
	local sz1 = mt.z_min + 0.35
	local sz2 = mt.z_max - 0.35
	local sinkCounter = MapUtils.makeBoxM(
		model,
		"SinkCounter",
		sx1,
		sz1,
		sx2,
		sz2,
		floorY,
		0.84,
		SchoolPalette.Exterior.TerracePillarWhite,
		SchoolPalette.Materials.Ceramic,
		true
	)
	local kitchenPrompt = Instance.new("ProximityPrompt")
	kitchenPrompt.Name = "KitchenPrompt"
	kitchenPrompt.ObjectText = "Dapur Sekolah"
	kitchenPrompt.ActionText = "Masak Jajanan DIY"
	kitchenPrompt.MaxActivationDistance = 10
	kitchenPrompt.RequiresLineOfSight = false
	kitchenPrompt.Parent = sinkCounter
	MapUtils.makeBoxM(
		model,
		"SinkBasin",
		sx1 + 0.12,
		cz - 0.42,
		sx2 - 0.08,
		cz + 0.42,
		floorY + 0.80,
		0.06,
		METAL_RACK,
		SchoolPalette.Materials.Silver,
		false
	)
	makeCylinderM(
		model,
		"Faucet",
		Vector3.new(sx1 + 0.12, floorY + 0.98, cz),
		0.22,
		0.04,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Mushola.MustakaSilver,
		SchoolPalette.Materials.Silver,
		false
	)

	-- Stove & prep counter along North wall
	local nx1 = mt.x_min + 1.25
	local nx2 = mt.x_max - 1.25
	local nz1 = mt.z_min + 0.26
	local nz2 = mt.z_min + 0.90
	MapUtils.makeBoxM(
		model,
		"StoveCounter",
		nx1,
		nz1,
		nx2,
		nz2,
		floorY,
		0.84,
		SchoolPalette.Exterior.TerracePillarWhite,
		SchoolPalette.Materials.Ceramic,
		true
	)
	-- Two-burner stove top
	MapUtils.makeBoxM(
		model,
		"StoveBody",
		nx1 + 0.25,
		nz1 + 0.12,
		nx1 + 1.15,
		nz2 - 0.12,
		floorY + 0.84,
		0.08,
		METAL_RACK,
		SchoolPalette.Materials.Iron,
		true
	)
	for _, bx in ipairs({ nx1 + 0.48, nx1 + 0.92 }) do
		makeCylinderM(
			model,
			"StoveBurner",
			Vector3.new(bx, floorY + 0.93, (nz1 + nz2) / 2),
			0.03,
			0.18,
			CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(36, 38, 42),
			SchoolPalette.Materials.Iron,
			false
		)
	end
	makeCylinderM(
		model,
		"CookingPot_1",
		Vector3.new(nx1 + 0.48, floorY + 1.02, (nz1 + nz2) / 2),
		0.18,
		0.26,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Mushola.MustakaSilver,
		SchoolPalette.Materials.Silver,
		false
	)
	-- Dish rack on East side of North counter
	MapUtils.makeBoxM(
		model,
		"DishRack",
		nx2 - 0.95,
		nz1 + 0.14,
		nx2 - 0.15,
		nz2 - 0.14,
		floorY + 0.84,
		0.26,
		SchoolPalette.Exterior.PvcWhite,
		SchoolPalette.Materials.Ceramic,
		false
	)

	-- Prep table along East wall
	local px1 = mt.x_max - 0.94
	local px2 = mt.x_max - 0.24
	local pz1 = mt.z_min + 0.35
	local pz2 = mt.z_max - 0.35
	MapUtils.makeBoxM(
		model,
		"PrepTable",
		px1,
		pz1,
		px2,
		pz2,
		floorY,
		0.84,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)

	makeDecorativePoster(
		model,
		"PosterKeamananPangan",
		Vector3.new(cx, floorY + 1.66, mt.z_min + 0.26),
		1.55,
		0.82,
		Vector3.new(0, 0, 1),
		Color3.fromRGB(234, 248, 238),
		Color3.fromRGB(26, 86, 48),
		"KEAMANAN PANGAN & HIGIENITAS",
		"• Cuci Tangan & Peralatan\n• Tutup Makanan Rapat\n• Jaga Kebersihan Dapur",
		AssetIds.PostersRuangan.poster_dapur_pangan_aman
	)

	addCeilingLamp(model, "CeilingLamp", cx, cz, ceilingY - 0.08, 0.45, 22)
end

local function makeMedicalBed(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorY: number
)
	local bed = Instance.new("Model")
	bed.Name = name
	bed.Parent = parent

	local whiteMetal = Color3.fromRGB(240, 244, 246)
	local metalMat = SchoolPalette.Materials.Aluminum
	local mattressBlue = Color3.fromRGB(224, 238, 248)
	local blanketBlue = Color3.fromRGB(72, 146, 206)
	local midZ = (z1 + z2) / 2
	local frameY = floorY + 0.44

	-- 4 white metal legs
	for _, lx in ipairs({ x1 + 0.04, x2 - 0.08 }) do
		for _, lz in ipairs({ z1 + 0.04, z2 - 0.08 }) do
			MapUtils.makeBoxM(
				bed,
				"Leg",
				lx,
				lz,
				lx + 0.04,
				lz + 0.04,
				floorY,
				0.44,
				whiteMetal,
				metalMat,
				true
			)
		end
	end
	-- Metal bed frame platform
	MapUtils.makeBoxM(bed, "Frame", x1, z1, x2, z2, frameY, 0.06, whiteMetal, metalMat, true)
	-- Headboard (West wall) & lower footboard (East)
	MapUtils.makeBoxM(
		bed,
		"Headboard",
		x1,
		z1,
		x1 + 0.05,
		z2,
		floorY + 0.44,
		0.56,
		whiteMetal,
		metalMat,
		true
	)
	MapUtils.makeBoxM(
		bed,
		"Footboard",
		x2 - 0.05,
		z1,
		x2,
		z2,
		floorY + 0.44,
		0.34,
		whiteMetal,
		metalMat,
		true
	)
	-- Light blue-white mattress
	MapUtils.makeBoxM(
		bed,
		"Mattress",
		x1 + 0.06,
		z1 + 0.04,
		x2 - 0.06,
		z2 - 0.04,
		frameY + 0.06,
		0.14,
		mattressBlue,
		SchoolPalette.Materials.Carpet,
		true
	)
	-- White pillow at West head end
	MapUtils.makeBoxM(
		bed,
		"Pillow",
		x1 + 0.12,
		midZ - 0.28,
		x1 + 0.44,
		midZ + 0.28,
		frameY + 0.20,
		0.09,
		PORCELAIN_WHITE,
		SchoolPalette.Materials.Carpet,
		false
	)
	-- Folded blue blanket neatly across East foot end
	MapUtils.makeBoxM(
		bed,
		"Blanket",
		x2 - 0.72,
		z1 + 0.05,
		x2 - 0.07,
		z2 - 0.05,
		frameY + 0.20,
		0.05,
		blanketBlue,
		SchoolPalette.Materials.Carpet,
		false
	)
end

local function buildUks(parent: Folder, z: ZoneDef)
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)

	local xInnerMin = mt.x_min + WALL_MARGIN_M
	local xInnerMax = mt.x_max - WALL_MARGIN_M
	local zInnerMin = mt.z_min + WALL_MARGIN_M
	local zInnerMax = mt.z_max - WALL_MARGIN_M
	local cx = (xInnerMin + xInnerMax) / 2
	local cz = (zInnerMin + zInnerMax) / 2

	-- Soft light-mint wainscot trim around UKS interior walls (West, North, South)
	local uksWain = Color3.fromRGB(162, 214, 198)
	makeWainscoting(
		model,
		"WainscotWest",
		xInnerMin,
		zInnerMin,
		xInnerMin + 0.035,
		zInnerMax,
		floorY,
		0.92,
		uksWain
	)
	makeWainscoting(
		model,
		"WainscotNorth",
		xInnerMin,
		zInnerMin,
		xInnerMax,
		zInnerMin + 0.035,
		floorY,
		0.92,
		uksWain
	)
	makeWainscoting(
		model,
		"WainscotSouth",
		xInnerMin,
		zInnerMax - 0.035,
		xInnerMax,
		zInnerMax,
		floorY,
		0.92,
		uksWain
	)

	-- 2 Medical beds aligned neatly along the West wall facing East
	makeMedicalBed(
		model,
		"PatientBed_1",
		xInnerMin + 0.08,
		zInnerMin + 0.85,
		xInnerMin + 1.98,
		zInnerMin + 1.80,
		floorY
	)
	makeMedicalBed(
		model,
		"PatientBed_2",
		xInnerMin + 0.08,
		zInnerMax - 1.80,
		xInnerMin + 1.98,
		zInnerMax - 0.85,
		floorY
	)

	-- Small white bedside stools beside each bed
	MapUtils.makeBoxM(
		model,
		"BedsideStool_1",
		xInnerMin + 0.14,
		zInnerMin + 0.36,
		xInnerMin + 0.56,
		zInnerMin + 0.74,
		floorY,
		0.52,
		PORCELAIN_WHITE,
		SchoolPalette.Materials.Ceramic,
		true
	)
	MapUtils.makeBoxM(
		model,
		"BedsideStool_2",
		xInnerMin + 0.14,
		zInnerMax - 0.74,
		xInnerMin + 0.56,
		zInnerMax - 0.36,
		floorY,
		0.52,
		PORCELAIN_WHITE,
		SchoolPalette.Materials.Ceramic,
		true
	)

	-- Hanging privacy curtain divider between the two beds
	makeCylinderM(
		model,
		"CurtainRail",
		Vector3.new(xInnerMin + 1.12, floorY + 2.15, cz),
		2.16,
		0.032,
		CFrame.new(),
		SchoolPalette.Mushola.MustakaSilver,
		SchoolPalette.Materials.Silver,
		false
	)
	MapUtils.makeBoxM(
		model,
		"PrivacyCurtain",
		xInnerMin + 0.12,
		cz - 0.02,
		xInnerMin + 2.10,
		cz + 0.02,
		floorY + 0.58,
		1.55,
		Color3.fromRGB(236, 248, 244),
		SchoolPalette.Materials.Carpet,
		false
	)

	-- Kotak / Lemari Obat P3K on North wall with bold red cross emblem
	local cabX1 = cx - 0.12
	local cabX2 = cx + 0.68
	local cabZ1 = zInnerMin + 0.04
	local cabZ2 = zInnerMin + 0.34
	MapUtils.makeBoxM(
		model,
		"LemariObatP3K",
		cabX1,
		cabZ1,
		cabX2,
		cabZ2,
		floorY + 1.18,
		0.82,
		PORCELAIN_WHITE,
		SchoolPalette.Materials.Ceramic,
		true
	)
	local crossX = (cabX1 + cabX2) / 2
	local crossY = floorY + 1.59
	local redCross = Color3.fromRGB(206, 38, 38)
	MapUtils.makeBoxM(
		model,
		"P3KCrossH",
		crossX - 0.16,
		cabZ2,
		crossX + 0.16,
		cabZ2 + 0.02,
		crossY - 0.055,
		0.11,
		redCross,
		SchoolPalette.Materials.Ceramic,
		false
	)
	MapUtils.makeBoxM(
		model,
		"P3KCrossV",
		crossX - 0.055,
		cabZ2,
		crossX + 0.055,
		cabZ2 + 0.02,
		crossY - 0.16,
		0.32,
		redCross,
		SchoolPalette.Materials.Ceramic,
		false
	)

	-- Height / Weight Scale (Timbangan Badan) near South-East corner (clear of doorway)
	local scaleX = xInnerMax - 0.62
	local scaleZ = zInnerMax - 0.42
	MapUtils.makeBoxM(
		model,
		"TimbanganBase",
		scaleX - 0.22,
		scaleZ - 0.24,
		scaleX + 0.22,
		scaleZ + 0.24,
		floorY,
		0.08,
		PORCELAIN_WHITE,
		SchoolPalette.Materials.Aluminum,
		true
	)
	MapUtils.makeBoxM(
		model,
		"TimbanganPad",
		scaleX - 0.16,
		scaleZ - 0.18,
		scaleX + 0.16,
		scaleZ + 0.18,
		floorY + 0.08,
		0.015,
		Color3.fromRGB(58, 66, 72),
		SchoolPalette.Materials.Carpet,
		false
	)
	MapUtils.makeBoxM(
		model,
		"TimbanganRod",
		scaleX - 0.025,
		scaleZ + 0.18,
		scaleX + 0.025,
		scaleZ + 0.23,
		floorY + 0.08,
		1.86,
		SchoolPalette.Mushola.MustakaSilver,
		SchoolPalette.Materials.Aluminum,
		false
	)
	MapUtils.makeBoxM(
		model,
		"TimbanganSlider",
		scaleX - 0.10,
		scaleZ - 0.04,
		scaleX + 0.10,
		scaleZ + 0.24,
		floorY + 1.62,
		0.035,
		redCross,
		SchoolPalette.Materials.Ceramic,
		false
	)

	-- Small health officer desk & chair along South wall (facing North, East doorway clear)
	makeTeacherDesk(
		model,
		"MejaPetugasUKS",
		cx - 0.56,
		zInnerMax - 0.68,
		cx + 0.54,
		zInnerMax - 0.14,
		floorY,
		"North"
	)

	-- 4 Health Posters: P3K, PHBS SEKOLAH, GIZI SEIMBANG, KEBERSIHAN GIGI
	makeDecorativePoster(
		model,
		"PosterP3K",
		Vector3.new(xInnerMin + 0.06, floorY + 1.72, zInnerMin + 1.32),
		1.12,
		0.86,
		Vector3.new(1, 0, 0),
		Color3.fromRGB(254, 242, 242),
		Color3.fromRGB(168, 34, 34),
		"P3K — PERTOLONGAN PERTAMA",
		"• Tenang & Aman\n• Bersihkan Luka\n• Kompres / Balut Rapi\n• Hubungi Guru UKS",
		AssetIds.PostersRuangan.poster_uks_kotak_p3k
	)
	makeDecorativePoster(
		model,
		"PosterPHBS",
		Vector3.new(xInnerMin + 0.06, floorY + 1.72, zInnerMax - 1.32),
		1.12,
		0.86,
		Vector3.new(1, 0, 0),
		Color3.fromRGB(232, 248, 242),
		Color3.fromRGB(24, 96, 68),
		"PHBS SEKOLAH",
		"• Cuci Tangan Sabun\n• Jajan Sehat & Bersih\n• Buang Sampah Rapi\n• Olahraga Teratur",
		AssetIds.PostersRuangan.poster_uks_cuci_tangan
	)
	makeDecorativePoster(
		model,
		"PosterGiziSeimbang",
		Vector3.new(xInnerMin + 0.96, floorY + 1.66, zInnerMin + 0.06),
		1.06,
		0.86,
		Vector3.new(0, 0, 1),
		Color3.fromRGB(254, 248, 224),
		Color3.fromRGB(36, 98, 48),
		"GIZI SEIMBANG",
		"Makanan Pokok • Lauk Pauk\nSayuran • Buah-buahan\nMinum Air Putih Cukup",
		AssetIds.PostersRuangan.poster_uks_isi_piringku
	)
	makeDecorativePoster(
		model,
		"PosterKebersihanGigi",
		Vector3.new(cx, floorY + 1.66, zInnerMax - 0.06),
		1.06,
		0.86,
		Vector3.new(0, 0, -1),
		Color3.fromRGB(232, 246, 254),
		Color3.fromRGB(26, 76, 126),
		"KEBERSIHAN GIGI",
		"Sikat Gigi 2x Sehari\nKurangi Makanan Manis\nPeriksa Gigi Rutin",
		AssetIds.PostersRuangan.poster_uks_kebersihan_gigi
	)

	addCeilingLamp(model, "CeilingLamp_N", cx, cz - 1.55, ceilingY - 0.08, 0.45, 22)
	addCeilingLamp(model, "CeilingLamp_S", cx, cz + 1.55, ceilingY - 0.08, 0.45, 22)
end

local function buildToilet(parent: Folder, z: ZoneDef)
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)

	-- Match Revision v6 layout: 8 compact stalls (z_min = 7.57..23.43, depth 2.00 m from x_min to x_min + 2.00)
	-- ALL facing EAST into the open hallway; 4 Putra (L) & 4 Putri (P)
	local stallMinX = mt.x_min + 0.22
	local stallMaxX = mt.x_min + 2.00
	local hallwayMidX = (stallMaxX + mt.x_max) * 0.5
	local cubicleCount = 8
	local stallDepth = mt.depth_m / cubicleCount

	for i = 1, cubicleCount do
		local sz1 = mt.z_min + (i - 1) * stallDepth
		local sz2 = sz1 + stallDepth
		local midZ = (sz1 + sz2) / 2
		local isPutra = i <= 4

		-- Compact porcelain squat toilet base block (South-West side of stall, facing East hallway)
		MapUtils.makeBoxM(
			model,
			"SquatBase_" .. tostring(i),
			stallMinX + 0.20,
			sz2 - 0.86,
			stallMinX + 1.00,
			sz2 - 0.30,
			floorY,
			0.11,
			PORCELAIN_WHITE,
			SchoolPalette.Materials.Ceramic,
			true
		)
		MapUtils.makeBoxM(
			model,
			"SquatSlot_" .. tostring(i),
			stallMinX + 0.34,
			sz2 - 0.65,
			stallMinX + 0.86,
			sz2 - 0.51,
			floorY + 0.105,
			0.02,
			Color3.fromRGB(54, 58, 62),
			SchoolPalette.Materials.Ceramic,
			false
		)

		-- Compact tiled water bak (bak mandi) tucked neatly in North-West corner of stall
		local bx1 = stallMinX + 0.14
		local bx2 = stallMinX + 0.78
		local bz1 = sz1 + 0.18
		local bz2 = sz1 + 0.78
		MapUtils.makeBoxM(
			model,
			"BakMandi_" .. tostring(i),
			bx1,
			bz1,
			bx2,
			bz2,
			floorY,
			0.58,
			BAK_TILE,
			SchoolPalette.Materials.Ceramic,
			true
		)
		MapUtils.makeBoxM(
			model,
			"BakWater_" .. tostring(i),
			bx1 + 0.05,
			bz1 + 0.05,
			bx2 - 0.05,
			bz2 - 0.05,
			floorY + 0.52,
			0.04,
			WATER_COLOR,
			SchoolPalette.Materials.Glass,
			false,
			0.35
		)
		-- Small plastic gayung bucket sitting neatly on the rim of the water bak
		local gayungColor = if isPutra
			then Color3.fromRGB(52, 124, 206)
			else Color3.fromRGB(218, 92, 146)
		makeCylinderM(
			model,
			"Gayung_" .. tostring(i),
			Vector3.new(bx2 - 0.12, floorY + 0.635, bz2 - 0.12),
			0.11,
			0.14,
			CFrame.Angles(0, 0, math.rad(90)),
			gayungColor,
			SchoolPalette.Materials.Ceramic,
			false
		)
		MapUtils.makePart(
			model,
			"GayungHandle_" .. tostring(i),
			Vector3.new(0.12 * STUDS, 0.025 * STUDS, 0.03 * STUDS),
			CFrame.new((bx2 - 0.01) * STUDS, (floorY + 0.66) * STUDS, (bz2 - 0.12) * STUDS),
			gayungColor,
			SchoolPalette.Materials.Ceramic,
			false
		)

		-- Overhead L / P label above each stall door facing East into the hallway
		local labelText = if isPutra then "L" else "P"
		local badgeBg = if isPutra
			then Color3.fromRGB(36, 98, 178)
			else Color3.fromRGB(196, 68, 118)
		MapUtils.makeSign(
			model,
			"StallLabel_" .. tostring(i),
			Vector3.new(0.04 * STUDS, 0.30 * STUDS, 0.42 * STUDS),
			CFrame.new((stallMaxX + 0.11) * STUDS, (floorY + 2.28) * STUDS, midZ * STUDS),
			badgeBg,
			Color3.fromRGB(250, 252, 255),
			labelText,
			Enum.NormalId.Right,
			Enum.Font.GothamBlack
		)
	end

	-- 4 evenly spaced hallway ceiling lamps along the long East hallway
	for k = 1, 4 do
		local lampZ = mt.z_min + (k - 0.5) * (mt.depth_m / 4)
		addCeilingLamp(
			model,
			"CeilingLamp_" .. tostring(k),
			hallwayMidX,
			lampZ,
			ceilingY - 0.08,
			0.45,
			24
		)
	end

	-- Hygiene posters mounted clearly along the East hallway wall above stall dividers (zero door/label overlap)
	makeDecorativePoster(
		model,
		"PosterCuciTangan",
		Vector3.new(stallMaxX + 0.10, floorY + 2.30, mt.z_min + stallDepth * 2.0),
		1.28,
		0.56,
		Vector3.new(1, 0, 0),
		Color3.fromRGB(228, 244, 254),
		Color3.fromRGB(24, 72, 128),
		"CUCI TANGAN 6 LANGKAH",
		"1. Telapak  2. Punggung\n3. Sela Jari  4. Mengunci\n5. Ibu Jari  6. Ujung Jari",
		AssetIds.PostersRuangan.poster_uks_cuci_tangan
	)
	makeDecorativePoster(
		model,
		"PosterJagaKebersihan",
		Vector3.new(stallMaxX + 0.10, floorY + 2.30, mt.z_min + stallDepth * 6.0),
		1.28,
		0.56,
		Vector3.new(1, 0, 0),
		Color3.fromRGB(234, 248, 236),
		Color3.fromRGB(28, 92, 48),
		"JAGA KEBERSIHAN TOILET",
		"Siram Bersih Setelah Pakai\nHemat Air • Matikan Keran",
		AssetIds.PostersRuangan.poster_hemat_air_listrik
	)
end

function InteriorBuilder.build(parent: Folder, denah: any)
	for _, rawZone in ipairs(denah.zones) do
		local z = rawZone :: ZoneDef
		if z.category == "kelas" then
			buildClassroom(parent, z)
		elseif z.id == "ruang_guru" then
			buildRuangGuru(parent, z)
		elseif z.id == "sayap_selatan" then
			buildPerpustakaan(parent, z)
		elseif z.id == "mushola" then
			buildMushola(parent, z)
		elseif z.id == "ruang_alat_olahraga" then
			buildRuangAlatOlahraga(parent, z)
		elseif z.id == "kantin" then
			buildKantin(parent, z)
		elseif z.id == "dapur" then
			buildDapur(parent, z)
		elseif z.id == "uks" then
			buildUks(parent, z)
		elseif z.id == "toilet_belakang" then
			buildToilet(parent, z)
		end
	end
end

return InteriorBuilder
