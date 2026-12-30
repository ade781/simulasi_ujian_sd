--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared:WaitForChild("AssetIds"))
local Config = require(Shared:WaitForChild("Config"))

local AudioController = require(script.Parent:WaitForChild("AudioController"))

type StudentCard = {
	title: string,
	badge: string,
	credit: string,
	summary: string,
	paperColor: Color3,
	accentColor: Color3,
	pinColor: Color3,
}

type MadingBoardSpec = {
	id: string,
	title: string,
	subtitle: string,
	themeColor: Color3,
	cards: { StudentCard },
}

local GUI_NAME = "PosterViewerUI"
local MIN_TOUCH_SIZE = 44

local Colors = table.freeze({
	Backdrop = Color3.fromRGB(16, 22, 18),
	HeaderBg = Color3.fromRGB(34, 88, 60),
	HeaderSub = Color3.fromRGB(210, 236, 218),
	WoodFrame = Color3.fromRGB(112, 74, 42),
	WoodFrameDark = Color3.fromRGB(78, 50, 28),
	CorkBg = Color3.fromRGB(196, 154, 102),
	CorkInner = Color3.fromRGB(182, 140, 88),
	TapeColor = Color3.fromRGB(246, 236, 198),
	Ink = Color3.fromRGB(40, 34, 28),
	InkMuted = Color3.fromRGB(92, 80, 68),
	ZoomBg = Color3.fromRGB(251, 246, 236),
	CloseBg = Color3.fromRGB(255, 255, 255),
	CloseText = Color3.fromRGB(156, 46, 46),
	White = Color3.fromRGB(255, 255, 255),
	Primary = Color3.fromRGB(38, 118, 72),
})

local BOARDS: { [string]: MadingBoardSpec } = {
	mading_kelas_1 = {
		id = "mading_kelas_1",
		title = "HASIL MEWARNAI & KOLASE",
		subtitle = "Kelas 1 • " .. Config.SCHOOL_NAME,
		themeColor = Color3.fromRGB(112, 152, 58),
		cards = {
			{
				title = "Apel",
				badge = "MEWARNAI",
				credit = "Karya Siswa Kelas 1 • Regu A",
				summary = "Gambar apel merah segar lengkap dengan daun hijau dari teknik arsir krayon yang rapi.",
				paperColor = Color3.fromRGB(255, 246, 242),
				accentColor = Color3.fromRGB(204, 62, 58),
				pinColor = Color3.fromRGB(220, 68, 56),
			},
			{
				title = "Kucing",
				badge = "KOLASE",
				credit = "Karya Siswa Kelas 1 • Regu B",
				summary = "Kolase kertas lipat berbentuk kucing belang yang lucu memakai potongan kertas warna-warni.",
				paperColor = Color3.fromRGB(255, 251, 232),
				accentColor = Color3.fromRGB(198, 128, 36),
				pinColor = Color3.fromRGB(234, 178, 42),
			},
			{
				title = "Rumah",
				badge = "GAMBAR",
				credit = "Karya Siswa Kelas 1 • Regu C",
				summary = "Sketsa rumah mungil beratap segitiga dengan halaman bersih, pagar kayu, dan jalan setapak.",
				paperColor = Color3.fromRGB(236, 248, 255),
				accentColor = Color3.fromRGB(52, 118, 176),
				pinColor = Color3.fromRGB(48, 134, 212),
			},
			{
				title = "Matahari",
				badge = "KRAYON",
				credit = "Karya Siswa Kelas 1 • Regu D",
				summary = "Matahari tersenyum di pagi hari yang cerah dengan perpaduan warna kuning dan jingga hangat.",
				paperColor = Color3.fromRGB(255, 249, 224),
				accentColor = Color3.fromRGB(214, 138, 24),
				pinColor = Color3.fromRGB(228, 92, 52),
			},
			{
				title = "Pohon",
				badge = "KOLASE",
				credit = "Karya Siswa Kelas 1 • Kelompok Pagi",
				summary = "Kolase daun kering yang ditempel membentuk pohon rindang di depan halaman sekolah.",
				paperColor = Color3.fromRGB(236, 250, 236),
				accentColor = Color3.fromRGB(48, 132, 66),
				pinColor = Color3.fromRGB(46, 158, 76),
			},
			{
				title = "Bunga",
				badge = "MEWARNAI",
				credit = "Karya Siswa Kelas 1 • Kelompok Ceria",
				summary = "Bunga taman lima kelopak berwarna cerah sebagai latihan mengenal warna primer dan sekunder.",
				paperColor = Color3.fromRGB(252, 240, 250),
				accentColor = Color3.fromRGB(168, 74, 146),
				pinColor = Color3.fromRGB(186, 78, 160),
			},
		},
	},
	mading_kelas_2 = {
		id = "mading_kelas_2",
		title = "CERITA BERGAMBAR & ORIGAMI",
		subtitle = "Kelas 2 • " .. Config.SCHOOL_NAME,
		themeColor = Color3.fromRGB(62, 128, 174),
		cards = {
			{
				title = "Kancil",
				badge = "CERITA",
				credit = "Karya Siswa Kelas 2 • Regu 1",
				summary = "Komik pendek 4 panel tentang Si Kancil yang cerdik dan suka menolong teman di hutan.",
				paperColor = Color3.fromRGB(255, 250, 234),
				accentColor = Color3.fromRGB(182, 114, 42),
				pinColor = Color3.fromRGB(220, 82, 56),
			},
			{
				title = "Origami Kapal",
				badge = "ORIGAMI",
				credit = "Karya Siswa Kelas 2 • Regu 2",
				summary = "Lipatan kertas origami berbentuk kapal layar biru yang ditempel di atas latar laut bergelombang.",
				paperColor = Color3.fromRGB(232, 246, 255),
				accentColor = Color3.fromRGB(42, 108, 172),
				pinColor = Color3.fromRGB(52, 134, 210),
			},
			{
				title = "Kelinci",
				badge = "FABEL",
				credit = "Karya Siswa Kelas 2 • Regu 3",
				summary = "Cerita bergambar tentang kelinci rajin yang berbagi wortel segar kepada sahabatnya.",
				paperColor = Color3.fromRGB(255, 244, 246),
				accentColor = Color3.fromRGB(192, 82, 112),
				pinColor = Color3.fromRGB(222, 92, 124),
			},
			{
				title = "Taman",
				badge = "GAMBAR",
				credit = "Karya Siswa Kelas 2 • Regu 4",
				summary = "Ilustrasi taman sekolah yang rapi dengan bangku baca, pot bunga, dan tong sampah terpilah.",
				paperColor = Color3.fromRGB(236, 250, 238),
				accentColor = Color3.fromRGB(46, 134, 72),
				pinColor = Color3.fromRGB(52, 158, 86),
			},
			{
				title = "Keluarga",
				badge = "CERITA",
				credit = "Karya Siswa Kelas 2 • Kelompok Harmoni",
				summary = "Tulisan tangan rapi mengenai kegiatan membersihkan rumah bersama keluarga setiap hari Minggu.",
				paperColor = Color3.fromRGB(246, 240, 254),
				accentColor = Color3.fromRGB(108, 72, 162),
				pinColor = Color3.fromRGB(132, 84, 194),
			},
			{
				title = "Pelangi",
				badge = "ORIGAMI",
				credit = "Karya Siswa Kelas 2 • Kelompok Bintang",
				summary = "Hiasan lengkung tujuh warna pelangi dari potongan kertas lipat seusai hujan sore di desa.",
				paperColor = Color3.fromRGB(255, 248, 228),
				accentColor = Color3.fromRGB(204, 122, 24),
				pinColor = Color3.fromRGB(232, 168, 38),
			},
		},
	},
	mading_kelas_3 = {
		id = "mading_kelas_3",
		title = "PENGAMATAN TUMBUHAN & PUISI",
		subtitle = "Kelas 3 • " .. Config.SCHOOL_NAME,
		themeColor = Color3.fromRGB(64, 132, 86),
		cards = {
			{
				title = "Daun",
				badge = "IPAS",
				credit = "Pengamatan Siswa Kelas 3 • Baris Barat",
				summary = "Perbandingan tulang daun menyirip, menjari, sejajar, dan melengkung dari kebun sekolah.",
				paperColor = Color3.fromRGB(236, 250, 236),
				accentColor = Color3.fromRGB(46, 128, 62),
				pinColor = Color3.fromRGB(46, 152, 74),
			},
			{
				title = "Bunga",
				badge = "IPAS",
				credit = "Pengamatan Siswa Kelas 3 • Baris Tengah",
				summary = "Sketsa bagian bunga lengkap: kelopak, mahkota, benang sari, dan putik beserta fungsinya.",
				paperColor = Color3.fromRGB(255, 244, 248),
				accentColor = Color3.fromRGB(184, 72, 118),
				pinColor = Color3.fromRGB(214, 82, 132),
			},
			{
				title = "Puisi Ibu",
				badge = "PUISI",
				credit = "Karya Sastra Kelas 3 • Baris Timur",
				summary = "Puisi tiga bait yang hangat tentang terima kasih kepada ibu atas doa dan kasih sayang setiap hari.",
				paperColor = Color3.fromRGB(255, 250, 234),
				accentColor = Color3.fromRGB(178, 112, 34),
				pinColor = Color3.fromRGB(224, 164, 42),
			},
			{
				title = "Akar",
				badge = "IPAS",
				credit = "Pengamatan Siswa Kelas 3 • Kelompok Tunas",
				summary = "Laporan ringkas perbedaan akar tunggang dan akar serabut dalam menyerap air tanah.",
				paperColor = Color3.fromRGB(246, 240, 232),
				accentColor = Color3.fromRGB(122, 82, 48),
				pinColor = Color3.fromRGB(168, 108, 56),
			},
			{
				title = "Musim",
				badge = "PUISI",
				credit = "Karya Sastra Kelas 3 • Kelompok Rintik",
				summary = "Pantun dan puisi singkat mengenai musim hujan yang menyuburkan sawah hijau di Bantul.",
				paperColor = Color3.fromRGB(232, 246, 255),
				accentColor = Color3.fromRGB(48, 108, 162),
				pinColor = Color3.fromRGB(52, 134, 206),
			},
			{
				title = "Pantai",
				badge = "CERITA",
				credit = "Karya Sastra Kelas 3 • Kelompok Angin",
				summary = "Cerita pengalaman berwisata ke pesisir selatan DIY dan menjaga kebersihan pasir pantai.",
				paperColor = Color3.fromRGB(236, 248, 252),
				accentColor = Color3.fromRGB(36, 132, 146),
				pinColor = Color3.fromRGB(42, 156, 168),
			},
		},
	},
	mading_kelas_4 = {
		id = "mading_kelas_4",
		title = "LAPORAN IPAS & BATIK SISWA",
		subtitle = "Kelas 4 • " .. Config.SCHOOL_NAME,
		themeColor = Color3.fromRGB(54, 114, 68),
		cards = {
			{
				title = "Batik Parang",
				badge = "BATIK",
				credit = "Karya SBdP Kelas 4 • Regu Melati",
				summary = "Latihan menggambar motif diagonal Batik Parang khas Yogyakarta dengan warna soga dan krem.",
				paperColor = Color3.fromRGB(252, 246, 234),
				accentColor = Color3.fromRGB(126, 78, 38),
				pinColor = Color3.fromRGB(184, 118, 48),
			},
			{
				title = "Kupu-kupu",
				badge = "IPAS",
				credit = "Laporan IPAS Kelas 4 • Regu Mawar",
				summary = "Diagram metamorfosis sempurna kupu-kupu: telur, ulat, kepompong, hingga kupu-kupu dewasa.",
				paperColor = Color3.fromRGB(255, 250, 228),
				accentColor = Color3.fromRGB(194, 128, 22),
				pinColor = Color3.fromRGB(228, 166, 36),
			},
			{
				title = "Joglo",
				badge = "BUDAYA",
				credit = "Laporan IPS Kelas 4 • Regu Kenanga",
				summary = "Poster rumah adat Joglo DIY lengkap dengan bagian pendopo, pringgitan, dan sokoguru.",
				paperColor = Color3.fromRGB(246, 240, 232),
				accentColor = Color3.fromRGB(116, 72, 42),
				pinColor = Color3.fromRGB(162, 92, 52),
			},
			{
				title = "Magnet",
				badge = "IPAS",
				credit = "Eksperimen Kelas 4 • Regu Bakti",
				summary = "Hasil uji benda magnetis dan nonmagnetis menggunakan magnet batang di meja percobaan kelas.",
				paperColor = Color3.fromRGB(254, 238, 238),
				accentColor = Color3.fromRGB(184, 48, 48),
				pinColor = Color3.fromRGB(214, 58, 58),
			},
			{
				title = "Energi",
				badge = "IPAS",
				credit = "Laporan IPAS Kelas 4 • Kelompok Surya",
				summary = "Contoh perubahan energi listrik menjadi cahaya, panas, dan gerak dalam kehidupan sehari-hari.",
				paperColor = Color3.fromRGB(232, 248, 242),
				accentColor = Color3.fromRGB(36, 126, 98),
				pinColor = Color3.fromRGB(42, 152, 114),
			},
			{
				title = "Pantun",
				badge = "BAHASA",
				credit = "Karya Bahasa Kelas 4 • Kelompok Ramah",
				summary = "Kumpulan pantun nasihat berima a-b-a-b tentang rajin membaca, jujur, dan sopan santun.",
				paperColor = Color3.fromRGB(236, 244, 255),
				accentColor = Color3.fromRGB(54, 98, 168),
				pinColor = Color3.fromRGB(64, 124, 206),
			},
		},
	},
	mading_kelas_5 = {
		id = "mading_kelas_5",
		title = "ESAI PAHLAWAN & SIKLUS AIR",
		subtitle = "Kelas 5 • " .. Config.SCHOOL_NAME,
		themeColor = Color3.fromRGB(64, 100, 134),
		cards = {
			{
				title = "Siklus Air",
				badge = "IPAS",
				credit = "Poster IPAS Kelas 5 • Tim Garuda",
				summary = "Skema penguapan (evaporasi), pengembunan (kondensasi), hujan (presipitasi), dan peresapan tanah.",
				paperColor = Color3.fromRGB(230, 244, 255),
				accentColor = Color3.fromRGB(42, 106, 166),
				pinColor = Color3.fromRGB(48, 132, 212),
			},
			{
				title = "Diponegoro",
				badge = "SEJARAH",
				credit = "Esai Pahlawan Kelas 5 • Tim Elang",
				summary = "Biografi singkat Pangeran Diponegoro dari Yogyakarta dan keteladanan semangat keberaniannya.",
				paperColor = Color3.fromRGB(252, 246, 234),
				accentColor = Color3.fromRGB(132, 82, 34),
				pinColor = Color3.fromRGB(194, 118, 42),
			},
			{
				title = "Jaringan",
				badge = "SAINS",
				credit = "Catatan IPAS Kelas 5 • Tim Merpati",
				summary = "Ringkasan jaring-jaring makanan di ekosistem sawah mulai dari padi sampai burung elang.",
				paperColor = Color3.fromRGB(234, 250, 236),
				accentColor = Color3.fromRGB(44, 128, 66),
				pinColor = Color3.fromRGB(52, 156, 78),
			},
			{
				title = "Tumbuhan",
				badge = "SAINS",
				credit = "Laporan IPAS Kelas 5 • Tim Rajawali",
				summary = "Bagaimana tumbuhan hijau berfotosintesis memakai cahaya matahari, air, dan karbon dioksida.",
				paperColor = Color3.fromRGB(240, 252, 234),
				accentColor = Color3.fromRGB(72, 134, 48),
				pinColor = Color3.fromRGB(84, 162, 56),
			},
			{
				title = "Cerpen",
				badge = "LITERASI",
				credit = "Karya Bahasa Kelas 5 • Kelompok Pena",
				summary = "Cerpen bertema persahabatan di kelas lima dan kerja sama saat mengerjakan proyek sekolah.",
				paperColor = Color3.fromRGB(248, 242, 254),
				accentColor = Color3.fromRGB(112, 74, 156),
				pinColor = Color3.fromRGB(138, 92, 192),
			},
			{
				title = "Peta",
				badge = "IPS",
				credit = "Tugas IPS Kelas 5 • Kelompok Kompas",
				summary = "Peta letak geografis Indonesia beserta garis pantai, batas pulau besar, dan ibu kota provinsi.",
				paperColor = Color3.fromRGB(255, 248, 228),
				accentColor = Color3.fromRGB(182, 122, 28),
				pinColor = Color3.fromRGB(224, 154, 38),
			},
		},
	},
	mading_kelas_6 = {
		id = "mading_kelas_6",
		title = "PROYEK SAINS & KALIGRAFI/BATIK",
		subtitle = "Kelas 6 • Persiapan TKA / TKAD • " .. Config.SCHOOL_NAME,
		themeColor = Color3.fromRGB(112, 108, 52),
		cards = {
			{
				title = "Surya",
				badge = "SAINS",
				credit = "Proyek Kelas 6 • Kelompok Astronomi",
				summary = "Urutan delapan planet mengelilingi Matahari beserta ciri khas planet dalam dan planet luar.",
				paperColor = Color3.fromRGB(232, 240, 254),
				accentColor = Color3.fromRGB(48, 78, 152),
				pinColor = Color3.fromRGB(62, 104, 196),
			},
			{
				title = "Kawung",
				badge = "BATIK",
				credit = "Karya Seni Kelas 6 • Kelompok Budaya",
				summary = "Motif Batik Kawung geometris bernuansa cokelat soga yang melambangkan keadilan dan kesucian.",
				paperColor = Color3.fromRGB(252, 246, 232),
				accentColor = Color3.fromRGB(122, 76, 36),
				pinColor = Color3.fromRGB(178, 114, 48),
			},
			{
				title = "Listrik",
				badge = "SAINS",
				credit = "Eksperimen Kelas 6 • Kelompok Rangkaian",
				summary = "Perbedaan rangkaian listrik seri dan paralel serta pentingnya menghemat energi listrik.",
				paperColor = Color3.fromRGB(255, 250, 224),
				accentColor = Color3.fromRGB(194, 132, 18),
				pinColor = Color3.fromRGB(228, 168, 32),
			},
			{
				title = "Pidato",
				badge = "BAHASA",
				credit = "Naskah Terbaik Kelas 6 • Latihan Ujian",
				summary = "Teks pidato singkat tentang semangat belajar jujur, disiplin waktu, dan siap menghadapi TKA/TKAD.",
				paperColor = Color3.fromRGB(234, 248, 240),
				accentColor = Color3.fromRGB(36, 124, 72),
				pinColor = Color3.fromRGB(48, 154, 88),
			},
			{
				title = "Kerucut",
				badge = "MATEMATIKA",
				credit = "Rangkuman Kelas 6 • Tim Hitung",
				summary = "Jaring-jaring bangun ruang kerucut, tabung, dan kubus lengkap dengan contoh rumus volume.",
				paperColor = Color3.fromRGB(254, 238, 236),
				accentColor = Color3.fromRGB(184, 62, 54),
				pinColor = Color3.fromRGB(216, 72, 64),
			},
			{
				title = "Puisi",
				badge = "SASTRA",
				credit = "Antologi Perpisahan • Siswa Kelas 6",
				summary = "Untaian kenangan enam tahun belajar di SD Negeri Cimpon dan harapan meraih cita-cita tinggi.",
				paperColor = Color3.fromRGB(246, 240, 254),
				accentColor = Color3.fromRGB(112, 72, 158),
				pinColor = Color3.fromRGB(138, 88, 194),
			},
		},
	},
	mading_perpus = {
		id = "mading_perpus",
		title = "MADING LITERASI & RESENSI SISWA",
		subtitle = "Perpustakaan Tunas Ilmu • " .. Config.SCHOOL_NAME,
		themeColor = Color3.fromRGB(38, 114, 76),
		cards = {
			{
				title = "Cerita Rakyat",
				badge = "NUSANTARA",
				credit = "Pojok Literasi • Rekomendasi Minggu Ini",
				summary = "Kumpulan kisah nusantara dari Yogyakarta hingga Papua yang kaya pesan gotong royong.",
				paperColor = Color3.fromRGB(255, 248, 232),
				accentColor = Color3.fromRGB(178, 108, 34),
				pinColor = Color3.fromRGB(224, 152, 42),
			},
			{
				title = "Dongeng",
				badge = "BACAAAN",
				credit = "Pojok Literasi • Pilihan Kelas 1–3",
				summary = "Dongeng pengantar imajinasi yang mengajarkan kejujuran, kerja keras, dan rasa syukur.",
				paperColor = Color3.fromRGB(254, 242, 246),
				accentColor = Color3.fromRGB(184, 72, 112),
				pinColor = Color3.fromRGB(216, 86, 132),
			},
			{
				title = "Puisi",
				badge = "SASTRA",
				credit = "Klub Baca • Karya Pilihan Siswa",
				summary = "Puisi pendek bertema persahabatan, keindahan sawah pagi, dan semangat ke sekolah.",
				paperColor = Color3.fromRGB(236, 246, 255),
				accentColor = Color3.fromRGB(48, 106, 168),
				pinColor = Color3.fromRGB(58, 132, 206),
			},
			{
				title = "Resensi Buku",
				badge = "RESENSI",
				credit = "Klub Baca • Duta Literasi",
				summary = "Ulasan singkat buku favorit lengkap dengan alasan mengapa teman-teman perlu membacanya.",
				paperColor = Color3.fromRGB(234, 250, 238),
				accentColor = Color3.fromRGB(38, 126, 72),
				pinColor = Color3.fromRGB(48, 154, 86),
			},
			{
				title = "Fabel",
				badge = "FABEL",
				credit = "Pojok Literasi • Favorit Pembaca",
				summary = "Kisah dunia satwa yang menghibur sambil menyelipkan pesan moral mudah dipahami.",
				paperColor = Color3.fromRGB(246, 242, 254),
				accentColor = Color3.fromRGB(112, 74, 158),
				pinColor = Color3.fromRGB(142, 92, 196),
			},
			{
				title = "Komik Edu",
				badge = "KOMIK",
				credit = "Pojok Literasi • Ilmu Populer",
				summary = "Komik sains ringan yang menjelaskan cara kerja alam, lingkungan sehat, dan hemat energi.",
				paperColor = Color3.fromRGB(255, 244, 236),
				accentColor = Color3.fromRGB(196, 86, 48),
				pinColor = Color3.fromRGB(224, 102, 56),
			},
		},
	},
}

local PosterViewerUI = {}

local initialized = false
local isOpenState = false
local isImageZoomed = false
local zoomedCard: StudentCard? = nil
local onCloseCallback: (() -> ())? = nil

local modalRoot: Frame? = nil
local headerFrame: Frame? = nil
local headerTitleGroup: Frame? = nil
local headerTitleLabel: TextLabel? = nil
local headerSubtitleLabel: TextLabel? = nil
local headerCloseBtn: TextButton? = nil
local contentOuterFrame: Frame? = nil
local boardFrame: Frame? = nil
local imageView: Frame? = nil
local imageHintLabel: TextLabel? = nil
local imageScroll: ScrollingFrame? = nil
local highResImage: ImageLabel? = nil
local zoomToggleBtn: TextButton? = nil
local corkScroll: ScrollingFrame? = nil
local corkGrid: UIGridLayout? = nil
local cardDetailOverlay: Frame? = nil
local detailAccentStrip: Frame? = nil
local detailBadgeLabel: TextLabel? = nil
local detailTitleLabel: TextLabel? = nil
local detailCreditLabel: TextLabel? = nil
local detailSummaryLabel: TextLabel? = nil
local activeGui: ScreenGui? = nil

local connections: { RBXScriptConnection } = {}

local function addCorner(parent: GuiObject, radiusPx: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
	return corner
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color
	stroke.Thickness = thickness or 1
	stroke.Parent = parent
	return stroke
end

local function addPadding(
	parent: GuiObject,
	top: number,
	right: number,
	bottom: number,
	left: number
): UIPadding
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, top)
	padding.PaddingRight = UDim.new(0, right)
	padding.PaddingBottom = UDim.new(0, bottom)
	padding.PaddingLeft = UDim.new(0, left)
	padding.Parent = parent
	return padding
end

local function makeLabel(
	parent: Instance,
	text: string,
	textSize: number,
	color: Color3,
	font: Enum.Font,
	xAlign: Enum.TextXAlignment?
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextSize = textSize
	label.TextColor3 = color
	label.Font = font
	label.TextXAlignment = xAlign or Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Parent = parent
	return label
end

local function makeButton(
	parent: Instance,
	text: string,
	bgColor: Color3,
	textColor: Color3,
	textSize: number,
	font: Enum.Font?
): TextButton
	local button = Instance.new("TextButton")
	button.AutoButtonColor = true
	button.BackgroundColor3 = bgColor
	button.BorderSizePixel = 0
	button.Text = text
	button.TextColor3 = textColor
	button.TextSize = textSize
	button.Font = font or Enum.Font.GothamBold
	button.Parent = parent
	return button
end

local function playClick()
	AudioController.playSfx("ui_click")
end

local function normalizeAssetId(raw: any): string
	if type(raw) == "number" and raw > 0 then
		return "rbxassetid://" .. tostring(math.floor(raw))
	end
	if type(raw) == "string" then
		local trimmed = string.gsub(raw, "^%s*(.-)%s*$", "%1")
		if trimmed == "" then
			return ""
		end
		if string.match(trimmed, "^%d+$") then
			return "rbxassetid://" .. trimmed
		end
		return trimmed
	end
	return ""
end

local function getMadingAssetId(madingId: string): string
	local madingTable = (AssetIds :: any).Mading
	if type(madingTable) == "table" then
		return normalizeAssetId(madingTable[madingId])
	end
	return ""
end

local function resolveBoard(madingId: string): MadingBoardSpec
	local spec = BOARDS[madingId]
	if spec then
		return spec
	end
	return BOARDS.mading_perpus
end

local function clearChildren(container: GuiObject)
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function updateCorkGridCellSize()
	local scroll = corkScroll
	local grid = corkGrid
	if not scroll or not grid then
		return
	end

	-- Subtract horizontal UIPadding (14 + 14) plus scrollbar thickness (6)
	local innerWidth = scroll.AbsoluteSize.X - 34
	if innerWidth <= 0 then
		return
	end

	local gap = if innerWidth < 320 then 10 else 12
	local cols = 1
	if innerWidth >= 660 then
		cols = 3
	elseif innerWidth >= 400 then
		cols = 2
	end

	local cellWidth = math.floor((innerWidth - gap * (cols - 1)) / cols)
	local cellHeight = if scroll.AbsoluteSize.Y > 0 and scroll.AbsoluteSize.Y < 260
		then 168
		else 176
	grid.CellSize = UDim2.fromOffset(math.max(cellWidth, 160), cellHeight)
	grid.CellPadding = UDim2.fromOffset(gap, gap)
end

local function updateResponsiveLayout()
	local gui = activeGui
	if not gui then
		return
	end

	local vp = gui.AbsoluteSize
	local isShort = vp.Y > 0 and vp.Y < 480
	local isNarrow = vp.X > 0 and vp.X < 480
	local isTiny = vp.X > 0 and vp.X < 360

	local headerHeight = if isShort then 46 else 52
	if headerFrame then
		headerFrame.Size = UDim2.new(1, 0, 0, headerHeight)
	end
	if contentOuterFrame then
		contentOuterFrame.Position = UDim2.fromOffset(0, headerHeight)
		contentOuterFrame.Size = UDim2.new(1, 0, 1, -headerHeight)
	end
	if headerCloseBtn then
		headerCloseBtn.Size = UDim2.fromOffset(if isTiny then 72 else 84, MIN_TOUCH_SIZE)
	end
	local titleRightReserve = if isTiny then 96 else 112
	if headerTitleGroup then
		if isShort then
			headerTitleGroup.Position = UDim2.fromOffset(14, 3)
			headerTitleGroup.Size = UDim2.new(1, -titleRightReserve, 1, -6)
		else
			headerTitleGroup.Position = UDim2.fromOffset(16, 5)
			headerTitleGroup.Size = UDim2.new(1, -titleRightReserve, 1, -10)
		end
	end
	if headerTitleLabel then
		headerTitleLabel.TextSize = if isShort then 15 else 17
		headerTitleLabel.Size = UDim2.new(1, 0, 0, if isShort then 21 else 23)
	end
	if headerSubtitleLabel then
		headerSubtitleLabel.TextSize = if isShort then 11 else 12
		headerSubtitleLabel.Position = UDim2.fromOffset(0, if isShort then 21 else 23)
		headerSubtitleLabel.Size = UDim2.new(1, 0, 0, if isShort then 16 else 17)
	end
	if zoomToggleBtn then
		zoomToggleBtn.Size = UDim2.fromOffset(if isTiny then 120 else 150, MIN_TOUCH_SIZE)
		zoomToggleBtn.TextSize = if isTiny then 12 else 13
	end
	if imageHintLabel then
		imageHintLabel.Text = if isNarrow
			then "Geser saat diperbesar"
			else "Poster resolusi tinggi — geser saat diperbesar"
		imageHintLabel.Size = UDim2.new(1, if isTiny then -142 else -174, 1, 0)
	end

	updateCorkGridCellSize()
end

local function closeCardZoom()
	zoomedCard = nil
	if cardDetailOverlay then
		cardDetailOverlay.Visible = false
	end
end

local function openCardZoom(card: StudentCard)
	playClick()
	zoomedCard = card
	if not cardDetailOverlay then
		return
	end
	if detailAccentStrip then
		detailAccentStrip.BackgroundColor3 = card.accentColor
	end
	if detailBadgeLabel then
		detailBadgeLabel.Text = card.badge
		detailBadgeLabel.TextColor3 = card.accentColor
	end
	if detailTitleLabel then
		detailTitleLabel.Text = card.title
	end
	if detailCreditLabel then
		detailCreditLabel.Text = card.credit
	end
	if detailSummaryLabel then
		detailSummaryLabel.Text = card.summary
	end
	cardDetailOverlay.Visible = true
end

local function applyImageZoom()
	local img = highResImage
	local scroll = imageScroll
	local btn = zoomToggleBtn
	if not img or not scroll then
		return
	end

	if isImageZoomed then
		img.Size = UDim2.fromScale(1.65, 1.65)
		img.ScaleType = Enum.ScaleType.Fit
		scroll.CanvasSize = UDim2.fromScale(1.65, 1.65)
		if btn then
			btn.Text = "Sesuaikan (1×)"
		end
	else
		img.Size = UDim2.fromScale(1, 1)
		img.ScaleType = Enum.ScaleType.Fit
		scroll.CanvasSize = UDim2.fromScale(1, 1)
		scroll.CanvasPosition = Vector2.new(0, 0)
		if btn then
			btn.Text = "Perbesar (1.6×)"
		end
	end
end

local function renderCorkBoard(spec: MadingBoardSpec)
	local scroll = corkScroll
	if not scroll then
		return
	end
	clearChildren(scroll)

	for index, cardData in ipairs(spec.cards) do
		local slot = Instance.new("Frame")
		slot.Name = "CardSlot_" .. tostring(index)
		slot.LayoutOrder = index
		slot.BackgroundTransparency = 1
		slot.Parent = scroll

		local paperBtn = Instance.new("TextButton")
		paperBtn.Name = "PinnedCard_" .. tostring(index)
		paperBtn.AutoButtonColor = true
		paperBtn.AnchorPoint = Vector2.new(0.5, 0.5)
		paperBtn.Position = UDim2.fromScale(0.5, 0.5)
		paperBtn.Size = UDim2.new(1, -6, 1, -8)
		paperBtn.BackgroundColor3 = cardData.paperColor
		paperBtn.BorderSizePixel = 0
		paperBtn.Text = ""
		paperBtn.Rotation = if index % 2 == 0 then 1.2 else -1.2
		addCorner(paperBtn, 8)
		addStroke(paperBtn, cardData.accentColor, 1.5)
		paperBtn.Parent = slot

		-- Small tape strip + pushpin at top center
		local tape = Instance.new("Frame")
		tape.Name = "Tape"
		tape.AnchorPoint = Vector2.new(0.5, 0.5)
		tape.Position = UDim2.new(0.5, 0, 0, 2)
		tape.Size = UDim2.fromOffset(44, 12)
		tape.BackgroundColor3 = Colors.TapeColor
		tape.BackgroundTransparency = 0.25
		tape.BorderSizePixel = 0
		tape.Rotation = if index % 2 == 0 then -3 else 3
		tape.ZIndex = 3
		addCorner(tape, 2)
		tape.Parent = paperBtn

		local pin = Instance.new("Frame")
		pin.Name = "PushPin"
		pin.AnchorPoint = Vector2.new(0.5, 0.5)
		pin.Position = UDim2.new(0.5, 0, 0, 4)
		pin.Size = UDim2.fromOffset(12, 12)
		pin.BackgroundColor3 = cardData.pinColor
		pin.BorderSizePixel = 0
		pin.ZIndex = 4
		addCorner(pin, 6)
		addStroke(pin, Color3.fromRGB(255, 255, 255), 1)
		pin.Parent = paperBtn

		-- Colored top accent band
		local topBand = Instance.new("Frame")
		topBand.Name = "AccentBand"
		topBand.Size = UDim2.new(1, 0, 0, 8)
		topBand.BackgroundColor3 = cardData.accentColor
		topBand.BorderSizePixel = 0
		topBand.Parent = paperBtn

		local inner = Instance.new("Frame")
		inner.Name = "Inner"
		inner.Position = UDim2.fromOffset(0, 12)
		inner.Size = UDim2.new(1, 0, 1, -12)
		inner.BackgroundTransparency = 1
		inner.Parent = paperBtn
		addPadding(inner, 6, 12, 10, 12)

		local innerLayout = Instance.new("UIListLayout")
		innerLayout.FillDirection = Enum.FillDirection.Vertical
		innerLayout.Padding = UDim.new(0, 5)
		innerLayout.SortOrder = Enum.SortOrder.LayoutOrder
		innerLayout.Parent = inner

		local badge = makeLabel(
			inner,
			cardData.badge,
			10,
			Colors.White,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		badge.LayoutOrder = 1
		badge.BackgroundTransparency = 0
		badge.BackgroundColor3 = cardData.accentColor
		badge.AutomaticSize = Enum.AutomaticSize.X
		badge.Size = UDim2.fromOffset(0, 18)
		addCorner(badge, 5)
		addPadding(badge, 0, 7, 0, 7)

		local titleLbl = makeLabel(
			inner,
			cardData.title,
			16,
			Colors.Ink,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		titleLbl.LayoutOrder = 2
		titleLbl.Size = UDim2.new(1, 0, 0, 22)
		titleLbl.TextTruncate = Enum.TextTruncate.AtEnd

		local summaryLbl = makeLabel(
			inner,
			cardData.summary,
			12,
			Colors.InkMuted,
			Enum.Font.Gotham,
			Enum.TextXAlignment.Left
		)
		summaryLbl.LayoutOrder = 3
		summaryLbl.Size = UDim2.new(1, 0, 0, 56)
		summaryLbl.TextWrapped = true
		summaryLbl.TextYAlignment = Enum.TextYAlignment.Top
		summaryLbl.TextTruncate = Enum.TextTruncate.AtEnd
		summaryLbl.LineHeight = 1.25

		local hintLbl = makeLabel(
			inner,
			"Ketuk untuk perbesar ›",
			11,
			cardData.accentColor,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		hintLbl.LayoutOrder = 4
		hintLbl.Size = UDim2.new(1, 0, 0, 16)

		paperBtn.Activated:Connect(function()
			openCardZoom(cardData)
		end)
	end

	updateCorkGridCellSize()
end

local function buildModal(gui: ScreenGui)
	local root = Instance.new("Frame")
	root.Name = "ModalRoot"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.ZIndex = 10
	root.Parent = gui
	modalRoot = root

	-- Translucent backdrop without BlurEffect
	local backdrop = Instance.new("TextButton")
	backdrop.Name = "Backdrop"
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Colors.Backdrop
	backdrop.BackgroundTransparency = 0.26
	backdrop.BorderSizePixel = 0
	backdrop.ZIndex = 10
	backdrop.Parent = root
	backdrop.Activated:Connect(function()
		playClick()
		PosterViewerUI.close()
	end)

	local window = Instance.new("Frame")
	window.Name = "PosterWindow"
	window.AnchorPoint = Vector2.new(0.5, 0.5)
	window.Position = UDim2.fromScale(0.5, 0.5)
	window.Size = UDim2.fromScale(0.95, 0.92)
	window.BackgroundColor3 = Colors.WoodFrame
	window.BorderSizePixel = 0
	window.ClipsDescendants = true
	window.ZIndex = 11
	addCorner(window, 16)
	addStroke(window, Colors.WoodFrameDark, 2)
	window.Parent = root

	local maxSize = Instance.new("UISizeConstraint")
	maxSize.MaxSize = Vector2.new(1020, 720)
	maxSize.MinSize = Vector2.new(280, 220)
	maxSize.Parent = window

	-- Dark-green school header matching ReportUI
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 52)
	header.BackgroundColor3 = Colors.HeaderBg
	header.BorderSizePixel = 0
	header.ZIndex = 12
	header.Parent = window
	headerFrame = header

	local titleGroup = Instance.new("Frame")
	titleGroup.Name = "TitleGroup"
	titleGroup.BackgroundTransparency = 1
	titleGroup.Position = UDim2.fromOffset(16, 5)
	titleGroup.Size = UDim2.new(1, -112, 1, -10)
	titleGroup.Parent = header
	headerTitleGroup = titleGroup

	local titleLbl = makeLabel(
		titleGroup,
		"MADING SEKOLAH",
		17,
		Colors.White,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	titleLbl.Size = UDim2.new(1, 0, 0, 23)
	titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
	headerTitleLabel = titleLbl

	local subLbl = makeLabel(
		titleGroup,
		Config.SCHOOL_NAME,
		12,
		Colors.HeaderSub,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	subLbl.Position = UDim2.fromOffset(0, 23)
	subLbl.Size = UDim2.new(1, 0, 0, 17)
	subLbl.TextTruncate = Enum.TextTruncate.AtEnd
	headerSubtitleLabel = subLbl

	local closeBtn = makeButton(header, "Tutup", Colors.CloseBg, Colors.CloseText, 14)
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -12, 0.5, 0)
	closeBtn.Size = UDim2.fromOffset(84, MIN_TOUCH_SIZE)
	addCorner(closeBtn, 10)
	closeBtn.Activated:Connect(function()
		playClick()
		PosterViewerUI.close()
	end)
	headerCloseBtn = closeBtn

	-- Inner framed cork board area
	local contentOuter = Instance.new("Frame")
	contentOuter.Name = "ContentOuter"
	contentOuter.Position = UDim2.fromOffset(0, 52)
	contentOuter.Size = UDim2.new(1, 0, 1, -52)
	contentOuter.BackgroundTransparency = 1
	contentOuter.ZIndex = 12
	contentOuter.Parent = window
	addPadding(contentOuter, 12, 12, 12, 12)
	contentOuterFrame = contentOuter

	-- Interactive cork board grid view
	local cork = Instance.new("Frame")
	cork.Name = "CorkBoardView"
	cork.Size = UDim2.fromScale(1, 1)
	cork.BackgroundColor3 = Colors.CorkBg
	cork.BorderSizePixel = 0
	cork.ClipsDescendants = true
	addCorner(cork, 10)
	addStroke(cork, Colors.WoodFrameDark, 2)
	cork.Parent = contentOuter
	boardFrame = cork

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "CardsScroll"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Colors.WoodFrameDark
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.fromScale(0, 0)
	scroll.Parent = cork
	addPadding(scroll, 14, 14, 16, 14)
	corkScroll = scroll

	local grid = Instance.new("UIGridLayout")
	grid.FillDirection = Enum.FillDirection.Horizontal
	grid.HorizontalAlignment = Enum.HorizontalAlignment.Left
	grid.VerticalAlignment = Enum.VerticalAlignment.Top
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.CellPadding = UDim2.fromOffset(14, 14)
	grid.CellSize = UDim2.fromOffset(220, 178)
	grid.Parent = scroll
	corkGrid = grid

	table.insert(
		connections,
		scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateCorkGridCellSize)
	)

	-- High-res uploaded PNG view (shown automatically when AssetIds.Mading[id] is non-empty)
	local imgContainer = Instance.new("Frame")
	imgContainer.Name = "HighResImageView"
	imgContainer.Size = UDim2.fromScale(1, 1)
	imgContainer.BackgroundColor3 = Colors.CorkInner
	imgContainer.BorderSizePixel = 0
	imgContainer.Visible = false
	addCorner(imgContainer, 10)
	addStroke(imgContainer, Colors.WoodFrameDark, 2)
	imgContainer.Parent = contentOuter
	imageView = imgContainer

	local imgToolbar = Instance.new("Frame")
	imgToolbar.Name = "ImageToolbar"
	imgToolbar.Size = UDim2.new(1, 0, 0, 50)
	imgToolbar.BackgroundColor3 = Colors.WoodFrameDark
	imgToolbar.BorderSizePixel = 0
	imgToolbar.Parent = imgContainer

	local zBtn = makeButton(imgToolbar, "Perbesar (1.6×)", Colors.White, Colors.Primary, 13)
	zBtn.Name = "ZoomToggleButton"
	zBtn.AnchorPoint = Vector2.new(1, 0.5)
	zBtn.Position = UDim2.new(1, -10, 0.5, 0)
	zBtn.Size = UDim2.fromOffset(150, MIN_TOUCH_SIZE)
	addCorner(zBtn, 8)
	zBtn.Activated:Connect(function()
		playClick()
		isImageZoomed = not isImageZoomed
		applyImageZoom()
	end)
	zoomToggleBtn = zBtn

	local imgHint = makeLabel(
		imgToolbar,
		"Poster resolusi tinggi — geser saat diperbesar",
		12,
		Colors.White,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	imgHint.Position = UDim2.fromOffset(12, 0)
	imgHint.Size = UDim2.new(1, -174, 1, 0)
	imgHint.TextTruncate = Enum.TextTruncate.AtEnd
	imageHintLabel = imgHint

	local imgScroll = Instance.new("ScrollingFrame")
	imgScroll.Name = "ImageScroll"
	imgScroll.Position = UDim2.fromOffset(0, 50)
	imgScroll.Size = UDim2.new(1, 0, 1, -50)
	imgScroll.BackgroundTransparency = 1
	imgScroll.BorderSizePixel = 0
	imgScroll.ScrollBarThickness = 6
	imgScroll.CanvasSize = UDim2.fromScale(1, 1)
	imgScroll.Parent = imgContainer
	imageScroll = imgScroll

	local imgLabel = Instance.new("ImageLabel")
	imgLabel.Name = "PosterImage"
	imgLabel.Size = UDim2.fromScale(1, 1)
	imgLabel.BackgroundTransparency = 1
	imgLabel.ScaleType = Enum.ScaleType.Fit
	imgLabel.Parent = imgScroll
	highResImage = imgLabel

	-- Zoomed student artwork card detail overlay (inside the cork board)
	local detailOverlay = Instance.new("Frame")
	detailOverlay.Name = "CardDetailOverlay"
	detailOverlay.Size = UDim2.fromScale(1, 1)
	detailOverlay.BackgroundColor3 = Colors.Backdrop
	detailOverlay.BackgroundTransparency = 0.35
	detailOverlay.Visible = false
	detailOverlay.ZIndex = 20
	detailOverlay.Parent = contentOuter
	addCorner(detailOverlay, 10)
	cardDetailOverlay = detailOverlay

	local detailCard = Instance.new("Frame")
	detailCard.Name = "DetailPaper"
	detailCard.AnchorPoint = Vector2.new(0.5, 0.5)
	detailCard.Position = UDim2.fromScale(0.5, 0.5)
	detailCard.Size = UDim2.fromScale(0.92, 0.88)
	detailCard.BackgroundColor3 = Colors.ZoomBg
	detailCard.BorderSizePixel = 0
	detailCard.ClipsDescendants = true
	detailCard.ZIndex = 21
	addCorner(detailCard, 12)
	addStroke(detailCard, Colors.WoodFrame, 2)
	detailCard.Parent = detailOverlay

	local detailMax = Instance.new("UISizeConstraint")
	detailMax.MinSize = Vector2.new(240, 180)
	detailMax.MaxSize = Vector2.new(540, 340)
	detailMax.Parent = detailCard

	local accent = Instance.new("Frame")
	accent.Name = "AccentStrip"
	accent.Size = UDim2.new(1, 0, 0, 10)
	accent.BackgroundColor3 = Colors.Primary
	accent.BorderSizePixel = 0
	accent.Parent = detailCard
	detailAccentStrip = accent

	local detailBody = Instance.new("ScrollingFrame")
	detailBody.Name = "Body"
	detailBody.Position = UDim2.fromOffset(0, 10)
	detailBody.Size = UDim2.new(1, 0, 1, -74)
	detailBody.BackgroundTransparency = 1
	detailBody.BorderSizePixel = 0
	detailBody.ScrollBarThickness = 4
	detailBody.AutomaticCanvasSize = Enum.AutomaticSize.Y
	detailBody.CanvasSize = UDim2.fromOffset(0, 0)
	detailBody.Parent = detailCard
	addPadding(detailBody, 12, 18, 12, 18)

	local detailLayout = Instance.new("UIListLayout")
	detailLayout.FillDirection = Enum.FillDirection.Vertical
	detailLayout.Padding = UDim.new(0, 8)
	detailLayout.SortOrder = Enum.SortOrder.LayoutOrder
	detailLayout.Parent = detailBody

	local dBadge = makeLabel(
		detailBody,
		"KARYA",
		11,
		Colors.Primary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	dBadge.LayoutOrder = 1
	dBadge.Size = UDim2.new(1, 0, 0, 18)
	detailBadgeLabel = dBadge

	local dTitle = makeLabel(
		detailBody,
		"Judul Karya",
		22,
		Colors.Ink,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	dTitle.LayoutOrder = 2
	dTitle.Size = UDim2.fromScale(1, 0)
	dTitle.AutomaticSize = Enum.AutomaticSize.Y
	dTitle.TextWrapped = true
	detailTitleLabel = dTitle

	local dCredit = makeLabel(
		detailBody,
		"",
		13,
		Colors.InkMuted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	dCredit.LayoutOrder = 3
	dCredit.Size = UDim2.fromScale(1, 0)
	dCredit.AutomaticSize = Enum.AutomaticSize.Y
	dCredit.TextWrapped = true
	detailCreditLabel = dCredit

	local dSummary =
		makeLabel(detailBody, "", 16, Colors.Ink, Enum.Font.Gotham, Enum.TextXAlignment.Left)
	dSummary.LayoutOrder = 4
	dSummary.Size = UDim2.fromScale(1, 0)
	dSummary.AutomaticSize = Enum.AutomaticSize.Y
	dSummary.TextWrapped = true
	dSummary.LineHeight = 1.4
	detailSummaryLabel = dSummary

	local backToBoardBtn =
		makeButton(detailCard, "‹ Kembali ke Papan", Colors.Primary, Colors.White, 14)
	backToBoardBtn.Name = "BackToBoardButton"
	backToBoardBtn.AnchorPoint = Vector2.new(0.5, 1)
	backToBoardBtn.Position = UDim2.new(0.5, 0, 1, -12)
	backToBoardBtn.Size = UDim2.fromOffset(188, MIN_TOUCH_SIZE)
	addCorner(backToBoardBtn, 10)
	backToBoardBtn.Activated:Connect(function()
		playClick()
		closeCardZoom()
	end)
end

local function cleanupConnections()
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
end

function PosterViewerUI.init(): ()
	local localPlayer = Players.LocalPlayer
	if not localPlayer then
		return
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	cleanupConnections()
	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 40
	gui.Parent = playerGui
	activeGui = gui
	table.insert(connections, gui.Destroying:Connect(cleanupConnections))

	buildModal(gui)
	updateResponsiveLayout()

	table.insert(
		connections,
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateResponsiveLayout)
	)

	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed or not isOpenState then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape then
				playClick()
				if zoomedCard ~= nil then
					closeCardZoom()
				else
					PosterViewerUI.close()
				end
			end
		end)
	)

	initialized = true
end

function PosterViewerUI.setOnClose(cb: (() -> ())?): ()
	onCloseCallback = cb
end

function PosterViewerUI.open(madingId: string): ()
	if not initialized or not modalRoot then
		return
	end

	local spec = resolveBoard(madingId)
	isImageZoomed = false
	closeCardZoom()

	if headerTitleLabel then
		headerTitleLabel.Text = spec.title
	end
	if headerSubtitleLabel then
		headerSubtitleLabel.Text = spec.subtitle
	end

	local assetId = getMadingAssetId(spec.id)
	if assetId ~= "" and highResImage and imageView and boardFrame then
		highResImage.Image = assetId
		applyImageZoom()
		imageView.Visible = true
		boardFrame.Visible = false
	else
		if imageView then
			imageView.Visible = false
		end
		if boardFrame then
			boardFrame.Visible = true
		end
		renderCorkBoard(spec)
	end

	isOpenState = true
	modalRoot.Visible = true
	updateResponsiveLayout()
end

function PosterViewerUI.close(): ()
	local wasOpen = isOpenState
	closeCardZoom()
	isOpenState = false
	if modalRoot then
		modalRoot.Visible = false
	end
	if wasOpen and onCloseCallback then
		onCloseCallback()
	end
end

function PosterViewerUI.isOpen(): boolean
	return isOpenState
end

return PosterViewerUI
