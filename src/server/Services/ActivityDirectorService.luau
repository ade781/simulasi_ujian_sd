--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type ActivityId =
	"upacara"
	| "olahraga"
	| "pramuka"
	| "kantin"
	| "shalat"
	| "perpustakaan"
	| "gotong_royong"

export type ActivityMode = "lengkap" | "ringkas"
export type ControlAction = "next" | "speed" | "skip" | "stop"

export type ActivityRundownState = {
	active: boolean,
	activityId: string,
	title: string,
	mode: string,
	stepIndex: number,
	totalSteps: number,
	stepId: string,
	stepTitle: string,
	speaker: string,
	subtitle: string,
	speedMult: number,
	progress: number,
}

export type ControlResult = {
	ok: boolean,
	message: string,
	state: ActivityRundownState,
}

export type ActivityCatalogItem = {
	id: ActivityId,
	title: string,
	totalSteps: number,
	lengkapDurationSec: number,
	ringkasDurationSec: number,
}

type FormationId =
	"upacara"
	| "upacara_bubar"
	| "olahraga_wide"
	| "olahraga_bubar"
	| "pramuka_angkare"
	| "pramuka_bubar"
	| "kantin_queue"
	| "kantin_tables"
	| "kantin_return"
	| "shalat_approach"
	| "shalat_wudhu"
	| "shalat_shaf"
	| "shalat_return"
	| "perpus_walk"
	| "perpus_read"
	| "perpus_return"
	| "gotong_gather"
	| "gotong_spread"
	| "gotong_inspect"
	| "gotong_return"

type StepDef = {
	id: string,
	title: string,
	speaker: string,
	subtitles: { string },
	durationLengkap: number,
	durationRingkas: number,
	pose: string,
	officerPose: string?,
	flagBearersPose: string?,
	leaderFaceEast: boolean?,
	formation: FormationId,
	triggerFlagRaise: boolean?,
	useDynamicSong: boolean?,
	useMorseHint: boolean?,
}

type ActivityDef = {
	id: ActivityId,
	title: string,
	courtyardOwner: Types.CourtyardOwner?,
	rewardCoins: number,
	rewardStars: number,
	questEvent: string?,
	steps: { StepDef },
}

type NpcActivityOverride = {
	pos: Vector3,
	posM: Vector3,
	yaw: number,
	pose: string,
	activity: string,
	snap: boolean,
}

type CeremonyServiceLike = {
	triggerFlagRaise: ((durationSec: number?) -> ())?,
}

type ScoutSportServiceLike = {
	triggerPropsSwap: ((owner: Types.CourtyardOwner) -> ())?,
	getMorseChallenge: (() -> { code: string, hint: string, answer: string })?,
}

type NpcLifeServiceLike = {
	getRosterIds: (() -> { string })?,
	getSnapshots: (() -> { Types.NpcRuntimeSnapshot })?,
	setActivityOverrides: ((overrides: { [string]: NpcActivityOverride }) -> ())?,
	clearActivityOverrides: (() -> ())?,
}

type EconomyServiceLike = {
	awardActivity: ((
		userId: number,
		activityId: string,
		coins: number,
		stars: number,
		cooldownSeconds: number?
	) -> Types.ActivityRewardResult)?,
}

type SchoolScheduleServiceLike = {
	getCourtyardOwner: (() -> Types.CourtyardOwner)?,
}

type QuestServiceLike = {
	recordEvent: ((
		userId: number,
		eventType: string,
		filterValue: string?,
		amount: number?
	) -> number)?,
}

type DirectorDeps = {
	remotes: any?,
	mapRoot: Folder?,
	ceremonyService: CeremonyServiceLike?,
	scoutSportService: ScoutSportServiceLike?,
	npcLifeService: NpcLifeServiceLike?,
	economyService: EconomyServiceLike?,
	schoolScheduleService: SchoolScheduleServiceLike?,
	questService: QuestServiceLike?,
}

type UpacaraRoles = {
	pembina: string?,
	pemimpin: string?,
	pengibar: { string },
	mc: string?,
	pembacaUud: string?,
	pembacaPancasila: string?,
	pembacaDoa: string?,
	dirigen: string?,
	siswa: { string },
}

local STUDS_PER_METER = Config.STUDS_PER_METER
local BROADCAST_MIN_INTERVAL_SEC = 0.5
local REWARD_COOLDOWN_SECONDS = 30
local MIN_ATTEND_SECONDS_FOR_REWARD = 4.0
local MAX_COURTYARD_STUDENTS = 18

-- Yaw convention: CFrame.Angles(0, yaw, 0) LookVector is (-sin(yaw), 0, -cos(yaw))
local YAW_EAST = -math.pi * 0.5
local YAW_WEST = math.pi * 0.5
local YAW_NORTH = 0
local YAW_SOUTH = math.pi

-- Upacara coordinates (meters), aligned 1:1 with CeremonyBuilder Role Markers
local PODIUM_POS_M = Vector3.new(-10.44, 0.30, -5.55)
local PEMIMPIN_POS_M = Vector3.new(-8.65, 0.0, -5.55)
local FLAGPOLE_POS_M = Vector3.new(-10.74, 0.0, 1.58)
local PENGIBAR_POS_M: { Vector3 } = table.freeze({
	Vector3.new(-9.75, 0.0, 1.58),
	Vector3.new(-9.75, 0.0, 0.90),
	Vector3.new(-9.75, 0.0, 2.26),
})
local MC_POS_M = Vector3.new(-9.95, 0.0, -3.70)
local UUD_POS_M = Vector3.new(-9.95, 0.0, -8.25)
local PANCASILA_POS_M = Vector3.new(-9.95, 0.0, -7.40)
local DOA_POS_M = Vector3.new(-9.95, 0.0, -9.10)
local DIRIGEN_POS_M = Vector3.new(-9.95, 0.0, -2.75)

-- Fallback NPC roster matching NpcLifeService defaults if getRosterIds is unavailable
local FALLBACK_ROSTER_IDS: { string } = table.freeze({
	"kepala_sekolah",
	"guru_kelas",
	"ibu_kantin",
	"petugas_perpus",
	"pembina_pramuka",
	"guru_olahraga",
	"penjaga_masjid",
	"penjaga_sekolah",
	"mandor_proyek",
	"pemilik_nana_pancing",
})

local VALID_ACTIVITY_IDS: { [string]: ActivityId } = table.freeze({
	upacara = "upacara",
	olahraga = "olahraga",
	pramuka = "pramuka",
	kantin = "kantin",
	istirahat = "kantin",
	shalat = "shalat",
	perpustakaan = "perpustakaan",
	gotong_royong = "gotong_royong",
})

local INDONESIA_RAYA_LINES: { string } = table.freeze({
	"♪ Indonesia tanah airku, tanah tumpah darahku ♪",
	"♪ Di sanalah aku berdiri, jadi pandu ibuku ♪",
	"♪ Indonesia kebangsaanku, bangsa dan tanah airku ♪",
	"♪ Marilah kita berseru, Indonesia bersatu! ♪",
	"♪ Hiduplah tanahku, hiduplah negeriku, bangsaku, rakyatku semuanya ♪",
	"♪ Bangunlah jiwanya, bangunlah badannya, untuk Indonesia Raya! ♪",
	"♪ Indonesia Raya, merdeka! Merdeka! Tanahku, negeriku yang kucinta ♪",
	"♪ Indonesia Raya, merdeka! Merdeka! Hiduplah Indonesia Raya! ♪",
})

type PatrioticSong = {
	title: string,
	lines: { string },
}

local PATRIOTIC_SONGS: { PatrioticSong } = table.freeze({
	table.freeze({
		title = "Garuda Pancasila",
		lines = table.freeze({
			"[Garuda Pancasila] ♪ Garuda Pancasila, akulah pendukungmu ♪",
			"[Garuda Pancasila] ♪ Patriot proklamasi, sedia berkorban untukmu ♪",
			"[Garuda Pancasila] ♪ Pancasila dasar negara, rakyat adil makmur sentosa ♪",
			"[Garuda Pancasila] ♪ Pribadi bangsaku, ayo maju maju! Ayo maju maju! ♪",
		}),
	}),
	table.freeze({
		title = "Halo-Halo Bandung",
		lines = table.freeze({
			"[Halo-Halo Bandung] ♪ Halo-halo Bandung, Ibu kota Periangan ♪",
			"[Halo-Halo Bandung] ♪ Halo-halo Bandung, kota kenang-kenangan ♪",
			"[Halo-Halo Bandung] ♪ Sudah lama beta tidak berjumpa dengan kau ♪",
			"[Halo-Halo Bandung] ♪ Sekarang telah menjadi lautan api, mari bung rebut kembali! ♪",
		}),
	}),
	table.freeze({
		title = "Maju Tak Gentar",
		lines = table.freeze({
			"[Maju Tak Gentar] ♪ Maju tak gentar, membela yang benar ♪",
			"[Maju Tak Gentar] ♪ Maju tak gentar, hak kita diserang ♪",
			"[Maju Tak Gentar] ♪ Maju serentak, mengusir penyerang ♪",
			"[Maju Tak Gentar] ♪ Maju serentak, tentu kita menang! ♪",
		}),
	}),
})

local ACTIVITIES: { [ActivityId]: ActivityDef } = table.freeze({
	upacara = {
		id = "upacara",
		title = "Upacara Bendera SD Negeri Cimpon",
		courtyardOwner = "upacara",
		rewardCoins = 20,
		rewardStars = 2,
		questEvent = "upacara",
		steps = {
			{
				id = "persiapan",
				title = "Persiapan & Barisan",
				speaker = "Pemimpin Upacara",
				subtitles = {
					"Seluruh peserta upacara disiapkan! Luruskan barisan per kelas.",
					"Lencang depan... gerak! Tegak... gerak! Istirahat di tempat... gerak!",
				},
				durationLengkap = 12,
				durationRingkas = 6,
				pose = "stand",
				officerPose = "stand",
				leaderFaceEast = true,
				formation = "upacara",
			},
			{
				id = "penghormatan_awal",
				title = "Penghormatan kepada Pembina Upacara",
				speaker = "Pemimpin Upacara",
				subtitles = {
					"Kepada Pembina Upacara... hormat... gerak!",
					"Tegak... gerak! Laporan kesiapan upacara dimulai.",
				},
				durationLengkap = 10,
				durationRingkas = 5,
				pose = "salute",
				officerPose = "salute",
				leaderFaceEast = false,
				formation = "upacara",
			},
			{
				id = "pengibaran",
				title = "Pengibaran Bendera Merah Putih",
				speaker = "Dirigen & Paduan Suara",
				subtitles = INDONESIA_RAYA_LINES,
				durationLengkap = 34,
				durationRingkas = 14,
				pose = "salute",
				officerPose = "salute",
				flagBearersPose = "flag_pull",
				leaderFaceEast = false,
				formation = "upacara",
				triggerFlagRaise = true,
			},
			{
				id = "mengheningkan_cipta",
				title = "Mengheningkan Cipta",
				speaker = "Pembina Upacara",
				subtitles = {
					"Untuk mengenang jasa para pahlawan bangsa, mengheningkan cipta... mulai!",
					"Tundukkan kepala sejenak dengan khidmat, doakan para pahlawan kita.",
					"Mengheningkan cipta... selesai.",
				},
				durationLengkap = 16,
				durationRingkas = 7,
				pose = "bow",
				officerPose = "bow",
				leaderFaceEast = false,
				formation = "upacara",
			},
			{
				id = "pancasila",
				title = "Pembacaan Teks Pancasila",
				speaker = "Pembaca Pancasila",
				subtitles = {
					"Pancasila: 1. Ketuhanan Yang Maha Esa.",
					"2. Kemanusiaan yang Adil dan Beradab.",
					"3. Persatuan Indonesia.",
					"4. Kerakyatan yang Dipimpin oleh Hikmat Kebijaksanaan dalam Permusyawaratan/Perwakilan.",
					"5. Keadilan Sosial bagi Seluruh Rakyat Indonesia.",
				},
				durationLengkap = 16,
				durationRingkas = 7,
				pose = "stand",
				officerPose = "stand",
				leaderFaceEast = false,
				formation = "upacara",
			},
			{
				id = "uud_1945",
				title = "Pembukaan UUD 1945",
				speaker = "Pembaca UUD 1945",
				subtitles = {
					"Alinea 1: Bahwa sesungguhnya kemerdekaan itu ialah hak segala bangsa dan oleh sebab itu penjajahan di atas dunia harus dihapuskan.",
					"Alinea 2: Dan perjuangan pergerakan kemerdekaan Indonesia telah sampailah kepada saat yang berbahagia dengan selamat sentosa.",
					"Alinea 3: Atas berkat rahmat Allah Yang Maha Kuasa dan dengan didorongkan oleh keinginan luhur supaya berkehidupan kebangsaan yang bebas.",
					"Alinea 4: Kemudian daripada itu untuk membentuk suatu Pemerintah Negara Indonesia yang melindungi segenap bangsa Indonesia dan mencerdaskan kehidupan bangsa.",
				},
				durationLengkap = 24,
				durationRingkas = 9,
				pose = "stand",
				officerPose = "stand",
				leaderFaceEast = false,
				formation = "upacara",
			},
			{
				id = "amanat",
				title = "Amanat Pembina Upacara",
				speaker = "Pembina Upacara",
				subtitles = {
					"Assalamu'alaikum dan selamat pagi anak-anak SD Negeri Cimpon yang Bapak banggakan!",
					"Menjelang ujian, rajinlah membaca di perpustakaan dan berlatih soal dengan jujur dan percaya diri.",
					"Disiplin waktu, hormati guru serta orang tua, dan jaga kerukunan antar teman.",
					"Mari bersama menjaga kebersihan kelas dan halaman sekolah kita. Tetap semangat belajar!",
				},
				durationLengkap = 28,
				durationRingkas = 11,
				pose = "stand",
				officerPose = "stand",
				leaderFaceEast = false,
				formation = "upacara",
			},
			{
				id = "lagu_wajib",
				title = "Menyanyikan Lagu Wajib Nasional",
				speaker = "Dirigen",
				subtitles = {
					"Mari menyanyikan lagu wajib nasional dengan lantang dan penuh semangat!",
				},
				durationLengkap = 18,
				durationRingkas = 7,
				pose = "stand",
				officerPose = "stand",
				leaderFaceEast = false,
				formation = "upacara",
				useDynamicSong = true,
			},
			{
				id = "doa",
				title = "Pembacaan Doa",
				speaker = "Pembaca Doa",
				subtitles = {
					"Marilah kita berdoa menurut agama dan kepercayaan masing-masing. Berdoa... mulai.",
					"Ya Tuhan, bimbinglah kami menjadi pelajar berilmu, berakhlak mulia, dan berbakti kepada bangsa. Aamiin.",
				},
				durationLengkap = 12,
				durationRingkas = 5,
				pose = "pray",
				officerPose = "pray",
				leaderFaceEast = false,
				formation = "upacara",
			},
			{
				id = "penutup_bubar",
				title = "Laporan Penutup & Bubar Jalan",
				speaker = "Pemimpin Upacara",
				subtitles = {
					"Upacara telah selesai! Penghormatan kepada Pembina Upacara... selesai.",
					"Tanpa penghormatan... bubar jalan! Siswa kembali ke kelas dengan tertib.",
				},
				durationLengkap = 10,
				durationRingkas = 4,
				pose = "walk",
				officerPose = "stand",
				leaderFaceEast = true,
				formation = "upacara_bubar",
			},
		},
	},
	olahraga = {
		id = "olahraga",
		title = "Senam & Olahraga Pagi",
		courtyardOwner = "olahraga",
		rewardCoins = 14,
		rewardStars = 1,
		questEvent = "sport",
		steps = {
			{
				id = "panggilan",
				title = "Panggilan ke Lapangan",
				speaker = "Pak Guru Olahraga",
				subtitles = {
					"Anak-anak, segera berkumpul di lapangan dengan seragam olahraga!",
				},
				durationLengkap = 8,
				durationRingkas = 4,
				pose = "stand",
				formation = "olahraga_wide",
			},
			{
				id = "baris_renggang",
				title = "Baris Renggang",
				speaker = "Pak Guru Olahraga",
				subtitles = {
					"Rentangkan kedua tangan ke samping! Pastikan jarak aman antar teman.",
				},
				durationLengkap = 10,
				durationRingkas = 5,
				pose = "stand",
				formation = "olahraga_wide",
			},
			{
				id = "pemanasan",
				title = "Pemanasan Otot & Sendi",
				speaker = "Pak Guru Olahraga",
				subtitles = {
					"Mulai dari kepala, bahu, pinggang, sampai lutut. Hitung 1 sampai 8!",
					"Putar lengan ke depan dan belakang secara perlahan agar otot siap bergerak.",
				},
				durationLengkap = 14,
				durationRingkas = 7,
				pose = "exercise",
				formation = "olahraga_wide",
			},
			{
				id = "senam_inti",
				title = "Senam Inti Pelajar",
				speaker = "Pak Guru Olahraga",
				subtitles = {
					"Gerakan inti! Jalan di tempat, lompat bintang ringan, dan ayunkan tangan penuh semangat!",
					"Ayo jaga ritme napas! Olahraga rutin bikin badan sehat dan belajar makin fokus!",
				},
				durationLengkap = 18,
				durationRingkas = 9,
				pose = "exercise",
				formation = "olahraga_wide",
			},
			{
				id = "pendinginan_bubar",
				title = "Pendinginan & Bubar",
				speaker = "Pak Guru Olahraga",
				subtitles = {
					"Tarik napas dalam melalui hidung... hembuskan pelan melalui mulut.",
					"Bagus sekali! Silakan minum air putih dan kembali ke kelas dengan tertib.",
				},
				durationLengkap = 10,
				durationRingkas = 5,
				pose = "walk",
				formation = "olahraga_bubar",
			},
		},
	},
	pramuka = {
		id = "pramuka",
		title = "Ekstrakurikuler Pramuka",
		courtyardOwner = "pramuka",
		rewardCoins = 16,
		rewardStars = 2,
		questEvent = "scout",
		steps = {
			{
				id = "panggilan",
				title = "Panggilan Regu Pramuka",
				speaker = "Kak Pembina Pramuka",
				subtitles = {
					"Salam Pramuka! Seluruh anggota siaga & penggalang kumpul di lapangan!",
				},
				durationLengkap = 9,
				durationRingkas = 4,
				pose = "stand",
				formation = "pramuka_angkare",
			},
			{
				id = "angkare",
				title = "Formasi Angkare (Tapal Kuda)",
				speaker = "Kak Pembina Pramuka",
				subtitles = {
					"Bentuk formasi Angkare setengah lingkaran menghadap Kak Pembina!",
					"Rapatkan posisi regu, tegak siap, dan tunjukkan semangat disiplin.",
				},
				durationLengkap = 12,
				durationRingkas = 6,
				pose = "salute",
				formation = "pramuka_angkare",
			},
			{
				id = "pembukaan_dasa_dharma",
				title = "Pembukaan & Dasa Dharma",
				speaker = "Pemimpin Regu",
				subtitles = {
					"Dasa Dharma Pramuka: Takwa kepada Tuhan YME, cinta alam & kasih sayang sesama manusia.",
					"Patriot sopan kesatria, patuh suka bermusyawarah, rela menolong & tabah.",
					"Rajin terampil gembira, hemat cermat bersahaja, disiplin berani setia, suci dalam pikiran, perkataan, dan perbuatan!",
				},
				durationLengkap = 18,
				durationRingkas = 9,
				pose = "stand",
				formation = "pramuka_angkare",
			},
			{
				id = "sandi_morse",
				title = "Sesi Sandi Morse",
				speaker = "Kak Pembina Pramuka",
				subtitles = {
					"Latihan Sandi Morse! Perhatikan titik (.) dan garis (-) dari peluit Kak Pembina.",
				},
				durationLengkap = 16,
				durationRingkas = 8,
				pose = "stand",
				formation = "pramuka_angkare",
				useMorseHint = true,
			},
			{
				id = "penutup_bubar",
				title = "Penutupan & Bubar",
				speaker = "Kak Pembina Pramuka",
				subtitles = {
					"Latihan selesai! Tetap amalkan Trisatya dan Dasa Dharma di rumah dan sekolah.",
					"Tepuk Pramuka... prok-prok-prok! Bubar jalan dengan tertib.",
				},
				durationLengkap = 10,
				durationRingkas = 5,
				pose = "walk",
				formation = "pramuka_bubar",
			},
		},
	},
	kantin = {
		id = "kantin",
		title = "Istirahat & Kantin Sehat",
		courtyardOwner = nil,
		rewardCoins = 10,
		rewardStars = 1,
		questEvent = "canteen_buy",
		steps = {
			{
				id = "bel_istirahat",
				title = "Bel Istirahat Berbunyi",
				speaker = "Bel Sekolah",
				subtitles = {
					"Teng... teng... teng! Waktu istirahat tiba, rapikan buku sebelum keluar kelas.",
				},
				durationLengkap = 8,
				durationRingkas = 4,
				pose = "walk",
				formation = "kantin_queue",
			},
			{
				id = "antre_kantin",
				title = "Antre Berjarak di Kantin",
				speaker = "Ibu Kantin",
				subtitles = {
					"Antre rapi dan berjarak ya, Nak. Budayakan antre dan ucapkan tolong serta terima kasih.",
				},
				durationLengkap = 16,
				durationRingkas = 8,
				pose = "stand",
				formation = "kantin_queue",
			},
			{
				id = "jajan_ngobrol",
				title = "Jajan Sehat & Mengobrol",
				speaker = "Ibu Kantin",
				subtitles = {
					"Selamat menikmati jajanan sehat! Jangan lupa buang bungkus makanan ke tempat sampah.",
					"Ngobrol santai bersama teman sambil mengisi energi untuk pelajaran berikutnya.",
				},
				durationLengkap = 18,
				durationRingkas = 9,
				pose = "sit",
				formation = "kantin_tables",
			},
			{
				id = "bel_masuk",
				title = "Bel Masuk Kelas",
				speaker = "Bel Sekolah",
				subtitles = {
					"Teng... teng! Waktu istirahat selesai, silakan kembali ke kelas masing-masing.",
				},
				durationLengkap = 10,
				durationRingkas = 5,
				pose = "walk",
				formation = "kantin_return",
			},
		},
	},
	shalat = {
		id = "shalat",
		title = "Wudhu & Shalat Dzuhur Berjamaah",
		courtyardOwner = nil,
		rewardCoins = 16,
		rewardStars = 2,
		questEvent = "worship",
		steps = {
			{
				id = "panggilan",
				title = "Panggilan Adzan Dzuhur",
				speaker = "Pak Marbot Darussalam",
				subtitles = {
					"Allahu Akbar... waktu shalat Dzuhur telah tiba. Mari menuju mushola dengan tenang.",
				},
				durationLengkap = 9,
				durationRingkas = 4,
				pose = "stand",
				formation = "shalat_approach",
			},
			{
				id = "menuju_wudhu",
				title = "Menuju Tempat Wudhu",
				speaker = "Bapak Kepala Sekolah",
				subtitles = {
					"Berjalan tertib tanpa berlarian dan lepaskan alas kaki di batas suci.",
				},
				durationLengkap = 11,
				durationRingkas = 5,
				pose = "walk",
				formation = "shalat_approach",
			},
			{
				id = "ambil_wudhu",
				title = "Mengambil Wudhu",
				speaker = "Pak Marbot Darussalam",
				subtitles = {
					"Berwudhu dengan tertib dan hemat air. Mulailah dengan basmalah dan niat.",
				},
				durationLengkap = 14,
				durationRingkas = 7,
				pose = "stand",
				formation = "shalat_wudhu",
			},
			{
				id = "shaf_mushola",
				title = "Shaf Mushola & Shalat Dzuhur",
				speaker = "Pak Marbot Darussalam",
				subtitles = {
					"Luruskan dan rapatkan shaf menghadap kiblat. Shalat Dzuhur berjamaah dimulai.",
					"Khusyuk mengikuti imam dan jaga ketenangan di dalam mushola.",
				},
				durationLengkap = 20,
				durationRingkas = 10,
				pose = "pray",
				formation = "shalat_shaf",
			},
			{
				id = "doa_bubar",
				title = "Dzikir, Doa & Bubar",
				speaker = "Pak Marbot Darussalam",
				subtitles = {
					"Alhamdulillah, shalat Dzuhur selesai. Semoga kita diberi ilmu yang bermanfaat.",
					"Silakan kembali ke kelas dengan tertib dan menjaga ketenangan.",
				},
				durationLengkap = 11,
				durationRingkas = 6,
				pose = "walk",
				formation = "shalat_return",
			},
		},
	},
	perpustakaan = {
		id = "perpustakaan",
		title = "Kunjungan Perpustakaan & Literasi",
		courtyardOwner = nil,
		rewardCoins = 12,
		rewardStars = 1,
		questEvent = "book_read",
		steps = {
			{
				id = "panggilan",
				title = "Panggilan Literasi",
				speaker = "Ibu Petugas Perpus",
				subtitles = {
					"Mari berkunjung ke perpustakaan! Buku adalah jendela ilmu bagi kita semua.",
				},
				durationLengkap = 8,
				durationRingkas = 4,
				pose = "stand",
				formation = "perpus_walk",
			},
			{
				id = "jalan_perpus",
				title = "Berjalan ke Perpustakaan",
				speaker = "Ibu Guru Kelas",
				subtitles = {
					"Berbaris rapi menuju serambi perpustakaan dan jaga suara tetap pelan.",
				},
				durationLengkap = 10,
				durationRingkas = 5,
				pose = "walk",
				formation = "perpus_walk",
			},
			{
				id = "baca_diskusi",
				title = "Membaca & Diskusi Ringan",
				speaker = "Ibu Petugas Perpus",
				subtitles = {
					"Pilih buku favoritmu, catat hal penting, dan berdiskusilah dengan sopan.",
					"Membaca 15 menit sehari membantu memahami soal cerita ujian dengan mudah!",
				},
				durationLengkap = 20,
				durationRingkas = 10,
				pose = "sit",
				formation = "perpus_read",
			},
			{
				id = "selesai",
				title = "Merapikan Buku & Selesai",
				speaker = "Ibu Petugas Perpus",
				subtitles = {
					"Kembalikan buku ke rak semula dengan rapi. Terima kasih sudah gemar membaca!",
				},
				durationLengkap = 10,
				durationRingkas = 5,
				pose = "walk",
				formation = "perpus_return",
			},
		},
	},
	gotong_royong = {
		id = "gotong_royong",
		title = "Gotong Royong Kebersihan Sekolah",
		courtyardOwner = nil,
		rewardCoins = 15,
		rewardStars = 2,
		questEvent = nil,
		steps = {
			{
				id = "arahan_pembina",
				title = "Arahan Pembina",
				speaker = "Pak Penjaga Sekolah",
				subtitles = {
					"Kebersihan sebagian dari iman! Bagi tugas: menyapu halaman, memungut daun, dan memilah sampah.",
				},
				durationLengkap = 10,
				durationRingkas = 5,
				pose = "stand",
				formation = "gotong_gather",
			},
			{
				id = "menyebar_bersih",
				title = "Aksi Membersihkan Halaman",
				speaker = "Pak Penjaga Sekolah",
				subtitles = {
					"Menyebar ke sudut halaman! Pisahkan sampah organik dan anorganik di tempatnya.",
					"Dengan bergotong royong, pekerjaan berat terasa ringan dan cepat selesai!",
				},
				durationLengkap = 22,
				durationRingkas = 11,
				pose = "sweep",
				formation = "gotong_spread",
			},
			{
				id = "cek_kebersihan",
				title = "Pemeriksaan Kebersihan",
				speaker = "Ibu Guru Kelas",
				subtitles = {
					"Cek kembali kolong meja selasar dan sekitar taman. Pastikan tidak ada sampah tertinggal!",
				},
				durationLengkap = 14,
				durationRingkas = 7,
				pose = "stand",
				formation = "gotong_inspect",
			},
			{
				id = "apresiasi_bubar",
				title = "Apresiasi & Bubar",
				speaker = "Bapak Kepala Sekolah",
				subtitles = {
					"Luar biasa! Halaman SD Negeri Cimpon kini bersih dan asri. Cuci tangan pakai sabun ya!",
				},
				durationLengkap = 10,
				durationRingkas = 5,
				pose = "walk",
				formation = "gotong_return",
			},
		},
	},
})

local ActivityDirectorService = {}

local depsRef: DirectorDeps = {}
local heartbeatConn: RBXScriptConnection? = nil

local isActive = false
local activeActivityId: ActivityId = "upacara"
local activeMode: ActivityMode = "lengkap"
local activeStepIndex = 0
local stepElapsed = 0
local totalRunElapsed = 0
local speedMult = 1
local broadcastAccumulator = 0
local lastBroadcastAt = -math.huge
local previousCourtyardOwner: Types.CourtyardOwner? = nil
local didSwapProps = false
local currentSong: PatrioticSong = PATRIOTIC_SONGS[1]
local currentMorseHint: string = "... --- ... (Petunjuk: sinyal darurat internasional!)"
local cachedRosterIds: { string } = {}
local cachedRoles: UpacaraRoles = {
	pembina = nil,
	pemimpin = nil,
	pengibar = {},
	mc = nil,
	pembacaUud = nil,
	pembacaPancasila = nil,
	pembacaDoa = nil,
	dirigen = nil,
	siswa = {},
}
local participantsAttendedSec: { [number]: number } = {}
local rewardsAwarded = false
local activeFlagRaisedForStep = false

local function safeRequireSibling(moduleName: string): any?
	local parent = script.Parent
	if parent == nil then
		return nil
	end
	local inst = parent:FindFirstChild(moduleName)
	if inst == nil or not inst:IsA("ModuleScript") then
		return nil
	end
	local ok, loaded = pcall(require, inst)
	if ok and type(loaded) == "table" then
		return loaded
	end
	return nil
end

local function getCeremonyService(): CeremonyServiceLike?
	if depsRef.ceremonyService ~= nil then
		return depsRef.ceremonyService
	end
	local loaded = safeRequireSibling("CeremonyService")
	if loaded ~= nil then
		depsRef.ceremonyService = loaded :: CeremonyServiceLike
	end
	return depsRef.ceremonyService
end

local function getScoutSportService(): ScoutSportServiceLike?
	if depsRef.scoutSportService ~= nil then
		return depsRef.scoutSportService
	end
	local loaded = safeRequireSibling("ScoutSportService")
	if loaded ~= nil then
		depsRef.scoutSportService = loaded :: ScoutSportServiceLike
	end
	return depsRef.scoutSportService
end

local function getNpcLifeService(): NpcLifeServiceLike?
	if depsRef.npcLifeService ~= nil then
		return depsRef.npcLifeService
	end
	local loaded = safeRequireSibling("NpcLifeService")
	if loaded ~= nil then
		depsRef.npcLifeService = loaded :: NpcLifeServiceLike
	end
	return depsRef.npcLifeService
end

local function getEconomyService(): EconomyServiceLike?
	if depsRef.economyService ~= nil then
		return depsRef.economyService
	end
	local loaded = safeRequireSibling("EconomyService")
	if loaded ~= nil then
		depsRef.economyService = loaded :: EconomyServiceLike
	end
	return depsRef.economyService
end

local function getScheduleService(): SchoolScheduleServiceLike?
	if depsRef.schoolScheduleService ~= nil then
		return depsRef.schoolScheduleService
	end
	local loaded = safeRequireSibling("SchoolScheduleService")
	if loaded ~= nil then
		depsRef.schoolScheduleService = loaded :: SchoolScheduleServiceLike
	end
	return depsRef.schoolScheduleService
end

local function getQuestService(): QuestServiceLike?
	if depsRef.questService ~= nil then
		return depsRef.questService
	end
	local loaded = safeRequireSibling("QuestService")
	if loaded ~= nil then
		depsRef.questService = loaded :: QuestServiceLike
	end
	return depsRef.questService
end

local function getBroadcastRemote(): RemoteEvent?
	local remotes = depsRef.remotes
	if type(remotes) == "table" then
		local evt = remotes.ActivityRundownUpdated
		if typeof(evt) == "Instance" and evt:IsA("RemoteEvent") then
			return evt
		end
	end
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	if folder ~= nil then
		local evt = folder:FindFirstChild("ActivityRundownUpdated")
		if evt ~= nil and evt:IsA("RemoteEvent") then
			return evt
		end
	end
	return nil
end

local function facingYaw(fromX: number, fromZ: number, targetX: number, targetZ: number): number
	local dx = targetX - fromX
	local dz = targetZ - fromZ
	if math.abs(dx) < 1e-4 and math.abs(dz) < 1e-4 then
		return YAW_WEST
	end
	return math.atan2(-dx, -dz)
end

local function makeOverride(
	posM: Vector3,
	yaw: number,
	pose: string,
	activityLabel: string,
	snap: boolean
): NpcActivityOverride
	return {
		pos = posM * STUDS_PER_METER,
		posM = posM,
		yaw = yaw,
		pose = pose,
		activity = activityLabel,
		snap = snap,
	}
end

local function resolveRosterIds(): { string }
	local npcService = getNpcLifeService()
	if npcService ~= nil then
		if type(npcService.getRosterIds) == "function" then
			local ok, raw = pcall(npcService.getRosterIds)
			if ok and type(raw) == "table" and #raw > 0 then
				local out: { string } = {}
				for _, id in ipairs(raw) do
					if type(id) == "string" and #id > 0 then
						table.insert(out, id)
					end
				end
				if #out > 0 then
					return out
				end
			end
		end
		if type(npcService.getSnapshots) == "function" then
			local ok, snaps = pcall(npcService.getSnapshots)
			if ok and type(snaps) == "table" and #snaps > 0 then
				local out: { string } = {}
				for _, snap in ipairs(snaps) do
					if type(snap) == "table" and type(snap.id) == "string" and #snap.id > 0 then
						table.insert(out, snap.id)
					end
				end
				if #out > 0 then
					return out
				end
			end
		end
	end
	return table.clone(FALLBACK_ROSTER_IDS)
end

local function pickRoleId(
	preferred: { string },
	used: { [string]: boolean },
	pool: { string }
): string?
	local poolSet: { [string]: boolean } = {}
	for _, id in ipairs(pool) do
		poolSet[id] = true
	end
	for _, id in ipairs(preferred) do
		if poolSet[id] and not used[id] then
			used[id] = true
			return id
		end
	end
	for _, id in ipairs(pool) do
		if not used[id] then
			used[id] = true
			return id
		end
	end
	return nil
end

local function assignUpacaraRoles(roster: { string }): UpacaraRoles
	local used: { [string]: boolean } = {}

	local pembina = pickRoleId({ "kepala_sekolah", "guru_kelas" }, used, roster)
	local pemimpin =
		pickRoleId({ "pembina_pramuka", "guru_olahraga", "penjaga_sekolah" }, used, roster)
	local mc = pickRoleId({ "guru_kelas", "petugas_perpus", "ibu_kantin" }, used, roster)
	local pembacaUud = pickRoleId({ "petugas_perpus", "guru_kelas" }, used, roster)
	local pembacaPancasila = pickRoleId({ "penjaga_sekolah", "pembina_pramuka" }, used, roster)
	local pembacaDoa = pickRoleId({ "penjaga_masjid", "kepala_sekolah" }, used, roster)
	local dirigen = pickRoleId({ "guru_olahraga", "ibu_kantin" }, used, roster)

	local pengibar: { string } = {}
	for _ = 1, 3 do
		local picked =
			pickRoleId({ "mandor_proyek", "pemilik_nana_pancing", "ibu_kantin" }, used, roster)
		if picked ~= nil then
			table.insert(pengibar, picked)
		end
	end

	-- Remaining NPCs fill symmetric student rows (prefer siswa/anak/murid ids first)
	local siswaPreferred: { string } = {}
	local siswaOthers: { string } = {}
	for _, id in ipairs(roster) do
		if not used[id] then
			local lower = string.lower(id)
			if
				string.find(lower, "siswa", 1, true) ~= nil
				or string.find(lower, "anak", 1, true) ~= nil
				or string.find(lower, "murid", 1, true) ~= nil
			then
				table.insert(siswaPreferred, id)
			else
				table.insert(siswaOthers, id)
			end
		end
	end

	local siswa: { string } = {}
	for _, id in ipairs(siswaPreferred) do
		if #siswa >= MAX_COURTYARD_STUDENTS then
			break
		end
		table.insert(siswa, id)
	end
	for _, id in ipairs(siswaOthers) do
		if #siswa >= MAX_COURTYARD_STUDENTS then
			break
		end
		table.insert(siswa, id)
	end

	return {
		pembina = pembina,
		pemimpin = pemimpin,
		pengibar = pengibar,
		mc = mc,
		pembacaUud = pembacaUud,
		pembacaPancasila = pembacaPancasila,
		pembacaDoa = pembacaDoa,
		dirigen = dirigen,
		siswa = siswa,
	}
end

local function buildUpacaraOverrides(
	step: StepDef,
	snap: boolean
): { [string]: NpcActivityOverride }
	local out: { [string]: NpcActivityOverride } = {}
	local label = step.title
	local officerPose = step.officerPose or step.pose
	local flagPose = step.flagBearersPose or officerPose
	local leaderYaw = if step.leaderFaceEast then YAW_EAST else YAW_WEST
	local isBubar = step.formation == "upacara_bubar"

	if cachedRoles.pembina ~= nil then
		out[cachedRoles.pembina] = makeOverride(PODIUM_POS_M, YAW_EAST, officerPose, label, snap)
	end
	if cachedRoles.pemimpin ~= nil then
		out[cachedRoles.pemimpin] =
			makeOverride(PEMIMPIN_POS_M, leaderYaw, officerPose, label, snap)
	end
	for i, npcId in ipairs(cachedRoles.pengibar) do
		local posM = PENGIBAR_POS_M[i] or PENGIBAR_POS_M[1]
		local yaw = facingYaw(posM.X, posM.Z, FLAGPOLE_POS_M.X, FLAGPOLE_POS_M.Z)
		out[npcId] = makeOverride(posM, yaw, flagPose, label, snap)
	end
	if cachedRoles.mc ~= nil then
		out[cachedRoles.mc] = makeOverride(MC_POS_M, YAW_EAST, officerPose, label, snap)
	end
	if cachedRoles.pembacaUud ~= nil then
		out[cachedRoles.pembacaUud] = makeOverride(UUD_POS_M, YAW_EAST, officerPose, label, snap)
	end
	if cachedRoles.pembacaPancasila ~= nil then
		out[cachedRoles.pembacaPancasila] =
			makeOverride(PANCASILA_POS_M, YAW_EAST, officerPose, label, snap)
	end
	if cachedRoles.pembacaDoa ~= nil then
		out[cachedRoles.pembacaDoa] = makeOverride(DOA_POS_M, YAW_EAST, officerPose, label, snap)
	end
	if cachedRoles.dirigen ~= nil then
		out[cachedRoles.dirigen] = makeOverride(DIRIGEN_POS_M, YAW_EAST, officerPose, label, snap)
	end

	-- Symmetric student formation inside X = -6.8..-3.2, Z = -9.5..0.5 (facing West)
	local siswaList = cachedRoles.siswa
	local count = #siswaList
	local cols = if count <= 4 then 2 else 3
	local rows = math.max(1, math.ceil(count / cols))
	local xMin = if cols == 2 then -6.2 else -6.8
	local xStep = if cols == 2 then 2.0 else 1.8
	local zSpan = math.min(10.0, math.max(0, (rows - 1) * 2.0))
	local zStep = if rows > 1 then zSpan / (rows - 1) else 0
	local zStart = -4.5 - zSpan * 0.5

	for idx, npcId in ipairs(siswaList) do
		if isBubar then
			local lane = (idx - 1) % 3
			local targetZ = if lane == 0 then -8.5 elseif lane == 1 then -1.3 else 6.0
			local offsetX = -11.4 + math.floor((idx - 1) / 3) * 0.9
			out[npcId] = makeOverride(
				Vector3.new(offsetX, 0.0, targetZ),
				YAW_WEST,
				"walk",
				"Kembali ke kelas",
				false
			)
		else
			local col = (idx - 1) % cols
			local row = math.floor((idx - 1) / cols)
			local posM = Vector3.new(xMin + col * xStep, 0.0, zStart + row * zStep)
			out[npcId] = makeOverride(posM, YAW_WEST, step.pose, label, snap)
		end
	end

	return out
end

local function buildGenericFormationOverrides(
	step: StepDef,
	snap: boolean
): { [string]: NpcActivityOverride }
	local out: { [string]: NpcActivityOverride } = {}
	local label = step.title
	local roster = cachedRosterIds
	local count = #roster
	local form = step.formation

	for idx, npcId in ipairs(roster) do
		local i0 = idx - 1
		local posM: Vector3
		local yaw: number
		local pose = step.pose

		if form == "olahraga_wide" then
			if idx == 1 then
				posM = Vector3.new(-8.8, 0.0, -4.5)
				yaw = YAW_EAST
			else
				local sIdx = i0 - 1
				local cols = 3
				local col = sIdx % cols
				local row = math.floor(sIdx / cols)
				local totalRows = math.max(1, math.ceil((count - 1) / cols))
				local zM = -4.5 + (row - (totalRows - 1) * 0.5) * 2.2
				posM = Vector3.new(-6.6 + col * 2.1, 0.0, zM)
				yaw = YAW_WEST
			end
		elseif form == "pramuka_angkare" then
			local leaderX = -8.6
			local leaderZ = -4.5
			if idx == 1 then
				posM = Vector3.new(leaderX, 0.0, leaderZ)
				yaw = YAW_EAST
			else
				local memberIdx = i0 - 1
				local totalMembers = math.max(1, count - 1)
				local ring = if memberIdx < 9 then 0 else 1
				local localIdx = if ring == 0 then memberIdx else memberIdx - 9
				local ringTotal = if ring == 0
					then math.min(9, totalMembers)
					else math.max(1, totalMembers - 9)
				local radius = 3.2 + ring * 1.9
				local halfArc = math.rad(82)
				local angle = if ringTotal == 1
					then 0
					else -halfArc + (localIdx / (ringTotal - 1)) * (2 * halfArc)
				local xM = leaderX + math.cos(angle) * radius
				local zM = leaderZ + math.sin(angle) * radius
				posM = Vector3.new(xM, 0.0, zM)
				yaw = facingYaw(xM, zM, leaderX, leaderZ)
			end
		elseif form == "kantin_queue" then
			local line = i0 % 2
			local slot = math.floor(i0 / 2)
			posM = Vector3.new(-21.2 + slot * 1.5, 0.45, -2.0 + line * 1.5)
			yaw = YAW_WEST
		elseif form == "kantin_tables" then
			local col = i0 % 3
			local row = math.floor(i0 / 3)
			posM = Vector3.new(-23.2 + col * 1.8, 0.45, -3.2 + row * 1.7)
			yaw = if col == 0 then YAW_EAST else YAW_WEST
		elseif form == "shalat_approach" then
			local col = i0 % 2
			local row = math.floor(i0 / 2)
			posM = Vector3.new(-6.6 + col * 1.6, 0.0, -15.5 - row * 1.5)
			yaw = YAW_NORTH
		elseif form == "shalat_wudhu" then
			local col = i0 % 3
			local row = math.floor(i0 / 3)
			posM = Vector3.new(-8.0 + col * 1.6, 0.0, -18.5 - row * 1.4)
			yaw = YAW_WEST
		elseif form == "shalat_shaf" then
			local perShaf = 5
			local shaf = math.floor(i0 / perShaf)
			local posInShaf = i0 % perShaf
			posM = Vector3.new(-8.2 + shaf * 1.7, 0.0, -21.5 + posInShaf * 1.4)
			yaw = YAW_WEST
		elseif form == "perpus_walk" then
			local col = i0 % 2
			local row = math.floor(i0 / 2)
			posM = Vector3.new(-6.8 + col * 1.6, 0.0, 5.5 + row * 1.4)
			yaw = YAW_SOUTH
		elseif form == "perpus_read" then
			local col = i0 % 3
			local row = math.floor(i0 / 3)
			posM = Vector3.new(-8.2 + col * 1.8, 0.0, 8.2 + row * 1.5)
			yaw = YAW_SOUTH
		elseif form == "gotong_gather" then
			local col = i0 % 3
			local row = math.floor(i0 / 3)
			posM = Vector3.new(-7.4 + col * 1.8, 0.0, -6.5 + row * 1.8)
			yaw = YAW_WEST
		elseif form == "gotong_spread" then
			local spreadX = { -9.0, -6.2, -3.5, -8.5, -4.2, -6.8, -9.8, -3.0 }
			local spreadZ = { -11.5, -9.5, -10.5, -4.0, -3.5, 1.5, 2.5, 0.8 }
			local slot = (i0 % #spreadX) + 1
			local extraRing = math.floor(i0 / #spreadX)
			posM =
				Vector3.new(spreadX[slot] + extraRing * 0.9, 0.0, spreadZ[slot] - extraRing * 0.9)
			yaw = (i0 * 1.1) % (math.pi * 2)
		elseif form == "gotong_inspect" then
			local col = i0 % 4
			local row = math.floor(i0 / 4)
			posM = Vector3.new(-7.8 + col * 1.7, 0.0, -5.8 + row * 1.9)
			yaw = YAW_WEST
		else
			-- Return / bubar lines toward classroom terrace
			local lane = i0 % 3
			local targetZ = if lane == 0 then -8.5 elseif lane == 1 then -1.3 else 6.0
			local offsetX = -11.4 + math.floor(i0 / 3) * 0.9
			posM = Vector3.new(offsetX, 0.0, targetZ)
			yaw = YAW_WEST
			pose = "walk"
		end

		out[npcId] = makeOverride(posM, yaw, pose, label, snap)
	end

	return out
end

local function applyStepFormation(activityDef: ActivityDef, step: StepDef, snap: boolean): ()
	local npcService = getNpcLifeService()
	if npcService == nil or type(npcService.setActivityOverrides) ~= "function" then
		return
	end

	local overrides = if activityDef.id == "upacara"
		then buildUpacaraOverrides(step, snap)
		else buildGenericFormationOverrides(step, snap)

	local ok, err = pcall(npcService.setActivityOverrides, overrides)
	if not ok then
		warn(
			string.format(
				"[ActivityDirectorService] setActivityOverrides failed: %s",
				tostring(err)
			)
		)
	end
end

local function clearNpcOverrides(): ()
	local npcService = getNpcLifeService()
	if npcService ~= nil and type(npcService.clearActivityOverrides) == "function" then
		local ok, err = pcall(npcService.clearActivityOverrides)
		if not ok then
			warn(
				string.format(
					"[ActivityDirectorService] clearActivityOverrides failed: %s",
					tostring(err)
				)
			)
		end
	end
end

local function getStepDuration(step: StepDef, mode: ActivityMode): number
	if mode == "ringkas" then
		return step.durationRingkas
	end
	return step.durationLengkap
end

local function getStepSubtitles(step: StepDef): { string }
	if step.useDynamicSong then
		return currentSong.lines
	end
	if step.useMorseHint then
		return {
			"Latihan Sandi Morse! Perhatikan titik (.) dan garis (-) dari peluit Kak Pembina.",
			currentMorseHint,
		}
	end
	return step.subtitles
end

local function buildStateSnapshot(): ActivityRundownState
	local def = ACTIVITIES[activeActivityId]
	if not isActive or def == nil or activeStepIndex < 1 or activeStepIndex > #def.steps then
		return {
			active = false,
			activityId = activeActivityId,
			title = if def ~= nil then def.title else "",
			mode = activeMode,
			stepIndex = 0,
			totalSteps = if def ~= nil then #def.steps else 0,
			stepId = "",
			stepTitle = "",
			speaker = "",
			subtitle = "",
			speedMult = speedMult,
			progress = if isActive then 0 else 1,
		}
	end

	local step = def.steps[activeStepIndex]
	local stepDur = math.max(getStepDuration(step, activeMode), 0.1)
	local stepFrac = math.clamp(stepElapsed / stepDur, 0, 1)
	local totalSteps = #def.steps
	local overallProgress = math.clamp(((activeStepIndex - 1) + stepFrac) / totalSteps, 0, 1)

	local subtitles = getStepSubtitles(step)
	local lineCount = math.max(#subtitles, 1)
	local lineIdx = math.clamp(math.floor(stepFrac * lineCount) + 1, 1, lineCount)
	local subtitle = subtitles[lineIdx] or ""

	return {
		active = true,
		activityId = def.id,
		title = def.title,
		mode = activeMode,
		stepIndex = activeStepIndex,
		totalSteps = totalSteps,
		stepId = step.id,
		stepTitle = step.title,
		speaker = step.speaker,
		subtitle = subtitle,
		speedMult = speedMult,
		progress = overallProgress,
	}
end

local function broadcastState(force: boolean): ()
	local evt = getBroadcastRemote()
	if evt == nil then
		return
	end
	local now = os.clock()
	if not force and (now - lastBroadcastAt) < BROADCAST_MIN_INTERVAL_SEC then
		return
	end
	lastBroadcastAt = now
	evt:FireAllClients(buildStateSnapshot())
end

local function restoreCourtyardProps(): ()
	if not didSwapProps then
		return
	end
	didSwapProps = false
	local scoutService = getScoutSportService()
	if scoutService == nil or type(scoutService.triggerPropsSwap) ~= "function" then
		return
	end
	local restoreOwner: Types.CourtyardOwner = previousCourtyardOwner or "none"
	local scheduleService = getScheduleService()
	if scheduleService ~= nil and type(scheduleService.getCourtyardOwner) == "function" then
		local ok, currentOwner = pcall(scheduleService.getCourtyardOwner)
		if ok and type(currentOwner) == "string" then
			restoreOwner = currentOwner :: Types.CourtyardOwner
		end
	end
	pcall(scoutService.triggerPropsSwap, restoreOwner)
end

local function awardProportionalRewards(completedFully: boolean): ()
	if rewardsAwarded then
		return
	end
	rewardsAwarded = true

	local def = ACTIVITIES[activeActivityId]
	if def == nil then
		return
	end

	local ratio = if completedFully
		then 1.0
		else math.clamp(activeStepIndex / math.max(#def.steps, 1), 0.25, 1.0)
	local coins = math.max(1, math.floor(def.rewardCoins * ratio + 0.5))
	local stars = if completedFully
		then def.rewardStars
		else math.max(0, math.floor(def.rewardStars * ratio))

	local economy = getEconomyService()
	local quest = getQuestService()

	for userId, attendedSec in pairs(participantsAttendedSec) do
		if
			completedFully
			or attendedSec >= MIN_ATTEND_SECONDS_FOR_REWARD
			or activeStepIndex >= 2
		then
			if economy ~= nil and type(economy.awardActivity) == "function" then
				pcall(
					economy.awardActivity,
					userId,
					"rundown_" .. def.id,
					coins,
					stars,
					REWARD_COOLDOWN_SECONDS
				)
			end
			if
				completedFully
				and def.questEvent ~= nil
				and quest ~= nil
				and type(quest.recordEvent) == "function"
			then
				pcall(quest.recordEvent, userId, def.questEvent, def.id, 1)
			end
		end
	end
end

local function disconnectHeartbeat(): ()
	if heartbeatConn ~= nil then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
end

local function finishActivity(completedFully: boolean, awardRewards: boolean): ()
	if awardRewards then
		awardProportionalRewards(completedFully)
	end

	disconnectHeartbeat()
	isActive = false
	activeStepIndex = 0
	stepElapsed = 0
	totalRunElapsed = 0
	speedMult = 1
	broadcastAccumulator = 0
	activeFlagRaisedForStep = false
	table.clear(participantsAttendedSec)

	clearNpcOverrides()
	restoreCourtyardProps()
	broadcastState(true)
end

local function enterStep(index: number, snapFormation: boolean): ()
	local def = ACTIVITIES[activeActivityId]
	if def == nil then
		finishActivity(false, false)
		return
	end
	if index > #def.steps then
		finishActivity(true, true)
		return
	end

	activeStepIndex = index
	stepElapsed = 0
	activeFlagRaisedForStep = false

	local step = def.steps[index]
	applyStepFormation(def, step, snapFormation)

	if step.triggerFlagRaise and not activeFlagRaisedForStep then
		activeFlagRaisedForStep = true
		local ceremony = getCeremonyService()
		if ceremony ~= nil and type(ceremony.triggerFlagRaise) == "function" then
			local stepDur = getStepDuration(step, activeMode) / speedMult
			pcall(ceremony.triggerFlagRaise, stepDur)
		end
	end

	broadcastState(true)
end

local function ensureHeartbeat(): ()
	if heartbeatConn ~= nil then
		return
	end
	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		if not isActive then
			disconnectHeartbeat()
			return
		end

		local scaledDt = dt * speedMult
		stepElapsed += scaledDt
		totalRunElapsed += dt
		broadcastAccumulator += dt

		for userId, prev in pairs(participantsAttendedSec) do
			participantsAttendedSec[userId] = prev + dt
		end

		local def = ACTIVITIES[activeActivityId]
		if def == nil or activeStepIndex < 1 or activeStepIndex > #def.steps then
			finishActivity(false, false)
			return
		end

		local step = def.steps[activeStepIndex]
		local stepDur = getStepDuration(step, activeMode)
		if stepElapsed >= stepDur then
			enterStep(activeStepIndex + 1, false)
			return
		end

		if broadcastAccumulator >= BROADCAST_MIN_INTERVAL_SEC then
			broadcastAccumulator = 0
			broadcastState(false)
		end
	end)
end

local function recordParticipant(player: Player?): ()
	if typeof(player) == "Instance" and player:IsA("Player") then
		if participantsAttendedSec[player.UserId] == nil then
			participantsAttendedSec[player.UserId] = 0
		end
	end
end

function ActivityDirectorService.getCatalog(): { ActivityCatalogItem }
	local order: { ActivityId } = {
		"upacara",
		"olahraga",
		"pramuka",
		"kantin",
		"shalat",
		"perpustakaan",
		"gotong_royong",
	}
	local out: { ActivityCatalogItem } = table.create(#order)
	for _, id in ipairs(order) do
		local def = ACTIVITIES[id]
		local lengkapSum = 0
		local ringkasSum = 0
		for _, step in ipairs(def.steps) do
			lengkapSum += step.durationLengkap
			ringkasSum += step.durationRingkas
		end
		table.insert(out, {
			id = def.id,
			title = def.title,
			totalSteps = #def.steps,
			lengkapDurationSec = lengkapSum,
			ringkasDurationSec = ringkasSum,
		})
	end
	return out
end

function ActivityDirectorService.getState(): ActivityRundownState
	return buildStateSnapshot()
end

function ActivityDirectorService.isActive(): boolean
	return isActive
end

function ActivityDirectorService.startActivity(
	player: Player?,
	rawActivityId: string,
	rawMode: string?
): ControlResult
	if type(rawActivityId) ~= "string" then
		return {
			ok = false,
			message = "ID kegiatan tidak valid.",
			state = buildStateSnapshot(),
		}
	end
	local parsedId = VALID_ACTIVITY_IDS[string.lower(rawActivityId)]
	if parsedId == nil then
		return {
			ok = false,
			message = "Kegiatan sekolah tidak dikenal.",
			state = buildStateSnapshot(),
		}
	end

	local mode: ActivityMode = if rawMode == "ringkas" then "ringkas" else "lengkap"

	if isActive and activeActivityId == parsedId then
		recordParticipant(player)
		return {
			ok = true,
			message = "Kegiatan sedang berlangsung. Kamu sudah tercatat sebagai peserta!",
			state = buildStateSnapshot(),
		}
	end

	-- Cleanly finish any previous activity before starting a new one
	if isActive then
		finishActivity(false, false)
	end

	local def = ACTIVITIES[parsedId]
	activeActivityId = parsedId
	activeMode = mode
	isActive = true
	speedMult = 1
	stepElapsed = 0
	totalRunElapsed = 0
	broadcastAccumulator = 0
	rewardsAwarded = false
	table.clear(participantsAttendedSec)
	recordParticipant(player)

	-- Pick patriotic song & Morse challenge for variety
	currentSong = PATRIOTIC_SONGS[math.random(1, #PATRIOTIC_SONGS)]
	local scoutService = getScoutSportService()
	if scoutService ~= nil and type(scoutService.getMorseChallenge) == "function" then
		local ok, challenge = pcall(scoutService.getMorseChallenge)
		if ok and type(challenge) == "table" and type(challenge.code) == "string" then
			currentMorseHint = string.format(
				"Sandi Morse: %s — Petunjuk: %s",
				challenge.code,
				tostring(challenge.hint or "Tebak kata Pramuka!")
			)
		end
	end

	-- Sync courtyard props cleanly for olahraga / pramuka
	if
		def.courtyardOwner ~= nil
		and scoutService ~= nil
		and type(scoutService.triggerPropsSwap) == "function"
	then
		local scheduleService = getScheduleService()
		if scheduleService ~= nil and type(scheduleService.getCourtyardOwner) == "function" then
			local ok, owner = pcall(scheduleService.getCourtyardOwner)
			if ok and type(owner) == "string" then
				previousCourtyardOwner = owner :: Types.CourtyardOwner
			end
		end
		didSwapProps = true
		pcall(scoutService.triggerPropsSwap, def.courtyardOwner)
	else
		didSwapProps = false
		previousCourtyardOwner = nil
	end

	-- Build NPC roster and upacara roles
	cachedRosterIds = resolveRosterIds()
	if parsedId == "upacara" then
		cachedRoles = assignUpacaraRoles(cachedRosterIds)
	end

	enterStep(1, true)
	ensureHeartbeat()

	return {
		ok = true,
		message = string.format("Memulai %s (%s).", def.title, mode),
		state = buildStateSnapshot(),
	}
end

function ActivityDirectorService.control(player: Player?, rawAction: string): ControlResult
	if not isActive then
		return {
			ok = false,
			message = "Tidak ada kegiatan yang sedang berlangsung.",
			state = buildStateSnapshot(),
		}
	end

	recordParticipant(player)

	if rawAction == "next" then
		local def = ACTIVITIES[activeActivityId]
		if def ~= nil and activeStepIndex < #def.steps then
			enterStep(activeStepIndex + 1, false)
			return {
				ok = true,
				message = "Melompat ke langkah berikutnya.",
				state = buildStateSnapshot(),
			}
		end
		finishActivity(true, true)
		return {
			ok = true,
			message = "Kegiatan selesai!",
			state = buildStateSnapshot(),
		}
	elseif rawAction == "speed" or rawAction == "toggle_speed" then
		speedMult = if speedMult == 1 then 2 else 1
		broadcastState(true)
		return {
			ok = true,
			message = string.format("Kecepatan rundown: %dx.", speedMult),
			state = buildStateSnapshot(),
		}
	elseif rawAction == "skip" or rawAction == "stop" then
		local hadEnoughAttendance = activeStepIndex >= 2
			or totalRunElapsed >= MIN_ATTEND_SECONDS_FOR_REWARD
		finishActivity(false, hadEnoughAttendance)
		return {
			ok = true,
			message = if rawAction == "skip"
				then "Kegiatan dilewati ke penutup."
				else "Kegiatan dihentikan.",
			state = buildStateSnapshot(),
		}
	end

	return {
		ok = false,
		message = "Perintah kontrol tidak dikenal.",
		state = buildStateSnapshot(),
	}
end

function ActivityDirectorService.start(deps: any?): ()
	depsRef = if type(deps) == "table" then deps :: DirectorDeps else {}
	disconnectHeartbeat()
	isActive = false
	activeStepIndex = 0
	stepElapsed = 0
	totalRunElapsed = 0
	speedMult = 1
	broadcastAccumulator = 0
	lastBroadcastAt = -math.huge
	rewardsAwarded = false
	didSwapProps = false
	previousCourtyardOwner = nil
	table.clear(participantsAttendedSec)
end

function ActivityDirectorService.stop(): ()
	if isActive then
		finishActivity(false, false)
	else
		disconnectHeartbeat()
	end
	depsRef = {}
end

return ActivityDirectorService
