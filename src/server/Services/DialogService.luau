--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type NpcMeta = {
	familyId: string,
	surname: string,
	relation: string,
	role: string,
	activity: string,
	weatherId: Types.WeatherId,
	isRaining: boolean,
	isSheltering: boolean,
}

export type MemoryMeta = {
	tier: Types.NpcAffinityTier,
	affinity: number,
	favoriteGiftId: string?,
	isBirthdayToday: boolean,
}

export type DialogStartResult = {
	ok: boolean,
	message: string,
	node: Types.DialogNode?,
	npcMeta: NpcMeta?,
	memoryMeta: MemoryMeta?,
}

export type DialogChooseResult = {
	ok: boolean,
	message: string,
	node: Types.DialogNode?,
	rewardGranted: boolean?,
	uiHint: string?,
	secretTriggered: string?,
	clubHintId: string?,
	giftNpcId: string?,
	npcMeta: NpcMeta?,
	memoryMeta: MemoryMeta?,
}

type ActiveSession = {
	npcId: string,
	nodeId: string,
}

type StoredDialogData = {
	claimedTrivia: { [string]: boolean },
}

local PERSISTENCE_NAMESPACE = "dialogs_v4"
local TRIVIA_REWARD_COINS = 10
local TRIVIA_REWARD_XP = 15
local AFFINITY_GAIN_AMOUNT = 5
local AFFINITY_MIN = 0
local AFFINITY_MAX = 100
local AFFINITY_COOLDOWN_SEC = 60

local VALID_UI_HINTS: { [string]: boolean } = {
	canteen = true,
	library = true,
	wardrobe = true,
	duel = true,
	tournament = true,
	club = true,
	npc_memory = true,
	village_mail = true,
	village_drama = true,
}

local VALID_V5_SCHEMA_VERSIONS: { [number]: boolean } = {
	[5] = true,
	[7] = true,
}

local TIER_LABELS: { [string]: string } = {
	kenal = "Kenal",
	akrab = "Akrab",
	sahabat = "Sahabat",
	keluarga = "Keluarga",
}

local DEFAULT_TOPIC_SUMMARY = "obrolan pertama kita"
local DEFAULT_TIER_LABEL = "Kenal"

local ACTION_UI_HINT_MAP: { [string]: string } = {
	open_canteen = "canteen",
	open_library = "library",
	open_uniform = "wardrobe",
	open_wardrobe = "wardrobe",
	open_duel = "duel",
	open_tournament = "tournament",
}

local KEY_NPC_ORDER: { string } = {
	"kepala_sekolah",
	"guru_kelas",
	"ibu_kantin",
	"petugas_perpus",
	"pembina_pramuka",
	"guru_olahraga",
	"penjaga_masjid",
	"mandor_proyek",
	"pemilik_nana_pancing",
	"penjaga_sekolah",
}

local DEFAULT_DIALOGS: { Types.DialogNode } = {
	-- 1. kepala_sekolah
	{
		id = "kepala_sekolah_root",
		npcId = "kepala_sekolah",
		speaker = "Kepala Sekolah",
		javaGreeting = "Sugeng enjang, Nak!",
		text = "Selamat datang di SD Negeri Cimpon (NPSN 20400659). "
			.. "Ada yang bisa Bapak/Ibu bantu hari ini?",
		choices = {
			{
				id = "tanya_info",
				text = "Ceritakan tentang SD Negeri Cimpon.",
				nextNodeId = "kepala_sekolah_info",
			},
			{
				id = "ikut_trivia",
				text = "Saya siap jawab kuis singkat sekolah!",
				nextNodeId = "kepala_sekolah_trivia",
			},
			{
				id = "buka_turnamen",
				text = "Saya ingin ikut Turnamen Kuis sekolah.",
				action = "open_panel",
				actionArg = "tournament",
				requireMinLevel = 2,
			},
			{
				id = "tutup",
				text = "Matur nuwun, saya lanjut belajar dulu.",
			},
		},
	},
	{
		id = "kepala_sekolah_info",
		npcId = "kepala_sekolah",
		speaker = "Kepala Sekolah",
		javaGreeting = "Monggo dipun mirengaken.",
		text = "SD Negeri Cimpon berada di Dusun Cimpon, Bantul, DIY. "
			.. "Kita selalu menjaga disiplin, sopan santun, dan semangat belajar.",
		choices = {
			{
				id = "ke_trivia",
				text = "Boleh coba kuis singkatnya?",
				nextNodeId = "kepala_sekolah_trivia",
			},
			{
				id = "kembali",
				text = "Kembali ke awal.",
				nextNodeId = "kepala_sekolah_root",
			},
			{
				id = "tutup",
				text = "Siap, matur nuwun!",
			},
		},
	},
	{
		id = "kepala_sekolah_trivia",
		npcId = "kepala_sekolah",
		speaker = "Kepala Sekolah",
		text = "Kuis cepat! Apa sikap utama saat mengikuti upacara bendera pagi?",
		choices = {
			{
				id = "jwb_salah",
				text = "Mengobrol dengan teman di barisan.",
				nextNodeId = "kepala_sekolah_salah",
			},
			{
				id = "jwb_benar",
				text = "Berdiri tegap, tertib, dan penuh hormat.",
				nextNodeId = "kepala_sekolah_benar",
				action = "trivia_reward",
				actionArg = "trivia_kepala_sekolah_upacara",
			},
		},
	},
	{
		id = "kepala_sekolah_benar",
		npcId = "kepala_sekolah",
		speaker = "Kepala Sekolah",
		javaGreeting = "Leres sanget!",
		text = "Pintar sekali! Disiplin saat upacara melatih tanggung jawab dan rasa cinta "
			.. "tanah air.",
		choices = {
			{
				id = "tutup",
				text = "Matur nuwun, Pak/Bu!",
			},
		},
	},
	{
		id = "kepala_sekolah_salah",
		npcId = "kepala_sekolah",
		speaker = "Kepala Sekolah",
		text = "Belum tepat, Nak. Saat upacara kita harus tenang, berdiri tegap, "
			.. "dan mendengarkan amanat dengan tertib.",
		choices = {
			{
				id = "coba_lagi",
				text = "Saya coba jawab lagi.",
				nextNodeId = "kepala_sekolah_trivia",
			},
			{
				id = "tutup",
				text = "Baik, saya ingat pesannya.",
			},
		},
	},

	-- 2. guru_kelas
	{
		id = "guru_kelas_root",
		npcId = "guru_kelas",
		speaker = "Guru Kelas",
		javaGreeting = "Sugeng enjang, para siswa!",
		text = "Sudah siap menghadapi simulasi ujian hari ini? "
			.. "Jangan lupa berdoa dan baca soal dengan teliti ya.",
		choices = {
			{
				id = "tips_ujian",
				text = "Minta tips mengerjakan ujian, Bu/Pak.",
				nextNodeId = "guru_kelas_tips",
			},
			{
				id = "kuis_kelas",
				text = "Coba kuis cepat dari Guru Kelas.",
				nextNodeId = "guru_kelas_trivia",
			},
			{
				id = "buka_duel",
				text = "Saya mau latihan Duel Kuis dengan teman!",
				action = "open_panel",
				actionArg = "duel",
			},
			{
				id = "tutup",
				text = "Siap, saya masuk kelas sekarang.",
			},
		},
	},
	{
		id = "guru_kelas_tips",
		npcId = "guru_kelas",
		speaker = "Guru Kelas",
		text = "Kerjakan soal yang paling mudah terlebih dahulu, periksa kembali hitunganmu, "
			.. "dan jaga waktu ujian agar tidak terburu-buru.",
		choices = {
			{
				id = "buka_turnamen",
				text = "Tantang diri di Turnamen Kuis!",
				action = "open_panel",
				actionArg = "tournament",
				requireMinLevel = 2,
			},
			{
				id = "kembali",
				text = "Kembali.",
				nextNodeId = "guru_kelas_root",
			},
			{
				id = "tutup",
				text = "Matur nuwun atas tipsnya!",
			},
		},
	},
	{
		id = "guru_kelas_trivia",
		npcId = "guru_kelas",
		speaker = "Guru Kelas",
		text = "Hitung cepat: berapa hasil dari 12 × 3?",
		choices = {
			{
				id = "jwb_32",
				text = "32",
				nextNodeId = "guru_kelas_salah",
			},
			{
				id = "jwb_36",
				text = "36",
				nextNodeId = "guru_kelas_benar",
				action = "trivia_reward",
				actionArg = "trivia_guru_kelas_kali",
			},
		},
	},
	{
		id = "guru_kelas_benar",
		npcId = "guru_kelas",
		speaker = "Guru Kelas",
		javaGreeting = "Bagus tenan!",
		text = "Betul, 12 × 3 sama dengan 36. Terus asah kemampuan berhitungmu setiap hari!",
		choices = {
			{
				id = "tutup",
				text = "Siap, matur nuwun!",
			},
		},
	},
	{
		id = "guru_kelas_salah",
		npcId = "guru_kelas",
		speaker = "Guru Kelas",
		text = "Hampir benar! Coba tambahkan 12 + 12 + 12 pelan-pelan ya.",
		choices = {
			{
				id = "coba_lagi",
				text = "Ulangi kuisnya.",
				nextNodeId = "guru_kelas_trivia",
			},
			{
				id = "tutup",
				text = "Baik, saya hitung lagi nanti.",
			},
		},
	},

	-- 3. ibu_kantin
	{
		id = "ibu_kantin_root",
		npcId = "ibu_kantin",
		speaker = "Ibu Kantin",
		javaGreeting = "Sugeng siang, monggo mampir!",
		text = "Selamat datang di kantin sekolah. Jajanan hari ini segar semua, "
			.. "mau jajan sehat atau ngobrol sebentar?",
		choices = {
			{
				id = "lihat_menu",
				text = "Mau lihat menu kantin, Bu.",
				action = "open_panel",
				actionArg = "canteen",
			},
			{
				id = "kuis_gizi",
				text = "Jawab kuis jajanan sehat!",
				nextNodeId = "ibu_kantin_trivia",
			},
			{
				id = "pesan_hemat",
				text = "Minta tips jajan hemat di sekolah.",
				nextNodeId = "ibu_kantin_hemat",
			},
			{
				id = "tutup",
				text = "Matur nuwun, Bu. Nanti saya mampir lagi.",
			},
		},
	},
	{
		id = "ibu_kantin_hemat",
		npcId = "ibu_kantin",
		speaker = "Ibu Kantin",
		text = "Beli secukupnya sesuai kebutuhan, buang bungkus jajanan ke tempat sampah, "
			.. "dan sisihkan sebagian koin untuk keperluan belajar.",
		choices = {
			{
				id = "buka_kantin",
				text = "Lihat menu kantin sekarang.",
				action = "open_panel",
				actionArg = "canteen",
			},
			{
				id = "tutup",
				text = "Siap, matur nuwun, Bu!",
			},
		},
	},
	{
		id = "ibu_kantin_trivia",
		npcId = "ibu_kantin",
		speaker = "Ibu Kantin",
		text = "Sebelum makan jajanan di kantin, apa kebiasaan sehat yang harus dilakukan?",
		choices = {
			{
				id = "jwb_cuci",
				text = "Cuci tangan bersih dengan sabun.",
				nextNodeId = "ibu_kantin_benar",
				action = "trivia_reward",
				actionArg = "trivia_ibu_kantin_cuci_tangan",
			},
			{
				id = "jwb_langsung",
				text = "Langsung makan sambil berlari.",
				nextNodeId = "ibu_kantin_salah",
			},
		},
	},
	{
		id = "ibu_kantin_benar",
		npcId = "ibu_kantin",
		speaker = "Ibu Kantin",
		javaGreeting = "Pinter banget, Nak!",
		text = "Benar sekali! Cuci tangan mencegah kuman masuk ke perut agar badan tetap sehat.",
		choices = {
			{
				id = "buka_kantin",
				text = "Sekarang mau pilih jajanan.",
				action = "open_panel",
				actionArg = "canteen",
			},
			{
				id = "tutup",
				text = "Matur nuwun, Bu!",
			},
		},
	},
	{
		id = "ibu_kantin_salah",
		npcId = "ibu_kantin",
		speaker = "Ibu Kantin",
		text = "Waduh, jangan ya. Makan sambil berlari bisa tersedak dan tangan kotor "
			.. "membawa kuman.",
		choices = {
			{
				id = "coba_lagi",
				text = "Coba jawab ulang.",
				nextNodeId = "ibu_kantin_trivia",
			},
			{
				id = "tutup",
				text = "Baik, saya ingat selalu.",
			},
		},
	},

	-- 4. petugas_perpus
	{
		id = "petugas_perpus_root",
		npcId = "petugas_perpus",
		speaker = "Petugas Perpustakaan",
		javaGreeting = "Sugeng rawuh ing perpustakaan!",
		text = "Selamat datang di Perpustakaan SD Negeri Cimpon. "
			.. "Silakan membaca dengan tenang dan jaga kerapian buku ya.",
		choices = {
			{
				id = "buka_perpus",
				text = "Buka rak buku perpustakaan.",
				action = "open_panel",
				actionArg = "library",
			},
			{
				id = "kuis_literasi",
				text = "Coba kuis literasi singkat.",
				nextNodeId = "petugas_perpus_trivia",
			},
			{
				id = "bonus_literasi",
				text = "Pesan khusus bagi pembaca aktif.",
				nextNodeId = "petugas_perpus_bonus",
				requireQuestId = "story_ch2_baca_buku_pertama",
			},
			{
				id = "tutup",
				text = "Matur nuwun, saya mau baca pelan-pelan.",
			},
		},
	},
	{
		id = "petugas_perpus_bonus",
		npcId = "petugas_perpus",
		speaker = "Petugas Perpustakaan",
		text = "Wah, kamu sudah menyelesaikan bacaan pertamamu! "
			.. "Cobalah merangkum isi cerita dengan bahasamu sendiri agar makin paham.",
		choices = {
			{
				id = "buka_perpus",
				text = "Baca buku berikutnya.",
				action = "open_panel",
				actionArg = "library",
			},
			{
				id = "tutup",
				text = "Siap, terima kasih!",
			},
		},
	},
	{
		id = "petugas_perpus_trivia",
		npcId = "petugas_perpus",
		speaker = "Petugas Perpustakaan",
		text = "Apa etika utama saat berada di dalam ruang perpustakaan?",
		choices = {
			{
				id = "jwb_teriak",
				text = "Bercanda dan berbicara keras-keras.",
				nextNodeId = "petugas_perpus_salah",
			},
			{
				id = "jwb_tenang",
				text = "Membaca dengan tenang dan merapikan buku.",
				nextNodeId = "petugas_perpus_benar",
				action = "trivia_reward",
				actionArg = "trivia_petugas_perpus_etika",
			},
		},
	},
	{
		id = "petugas_perpus_benar",
		npcId = "petugas_perpus",
		speaker = "Petugas Perpustakaan",
		javaGreeting = "Sae sanget!",
		text = "Tepat sekali! Suasana tenang membuat semua siswa nyaman membaca.",
		choices = {
			{
				id = "buka_perpus",
				text = "Lihat koleksi buku.",
				action = "open_panel",
				actionArg = "library",
			},
			{
				id = "tutup",
				text = "Matur nuwun!",
			},
		},
	},
	{
		id = "petugas_perpus_salah",
		npcId = "petugas_perpus",
		speaker = "Petugas Perpustakaan",
		text = "Belum tepat ya. Berbicara keras bisa mengganggu teman yang sedang fokus membaca.",
		choices = {
			{
				id = "coba_lagi",
				text = "Saya jawab lagi.",
				nextNodeId = "petugas_perpus_trivia",
			},
			{
				id = "tutup",
				text = "Baik, saya akan tenang di sini.",
			},
		},
	},

	-- 5. pembina_pramuka
	{
		id = "pembina_pramuka_root",
		npcId = "pembina_pramuka",
		speaker = "Pembina Pramuka",
		javaGreeting = "Salam Pramuka! Sugeng siang!",
		text = "Siap berlatih kemandirian dan kerja sama di halaman sekolah?",
		choices = {
			{
				id = "ganti_seragam",
				text = "Mau ganti ke Seragam Pramuka.",
				action = "open_panel",
				actionArg = "wardrobe",
			},
			{
				id = "kuis_pramuka",
				text = "Ikut kuis Pramuka!",
				nextNodeId = "pembina_pramuka_trivia",
			},
			{
				id = "pesan_regu",
				text = "Minta tugas khusus anggota berseragam Pramuka.",
				nextNodeId = "pembina_pramuka_regu",
				requireUniformId = "pramuka",
			},
			{
				id = "tutup",
				text = "Siap, salam Pramuka!",
			},
		},
	},
	{
		id = "pembina_pramuka_regu",
		npcId = "pembina_pramuka",
		speaker = "Pembina Pramuka",
		text = "Mantap, seragam Pramukamu rapi! Bantu temanmu menjaga barisan "
			.. "dan kebersihan halaman setelah kegiatan selesai.",
		choices = {
			{
				id = "tutup",
				text = "Siap dilaksanakan, Kak!",
			},
		},
	},
	{
		id = "pembina_pramuka_trivia",
		npcId = "pembina_pramuka",
		speaker = "Pembina Pramuka",
		text = "Berapa jumlah janji sikap dalam Dasa Darma Pramuka?",
		choices = {
			{
				id = "jwb_8",
				text = "8 darma",
				nextNodeId = "pembina_pramuka_salah",
			},
			{
				id = "jwb_10",
				text = "10 darma",
				nextNodeId = "pembina_pramuka_benar",
				action = "trivia_reward",
				actionArg = "trivia_pembina_pramuka_dasa",
			},
		},
	},
	{
		id = "pembina_pramuka_benar",
		npcId = "pembina_pramuka",
		speaker = "Pembina Pramuka",
		javaGreeting = "Leres! Mantap!",
		text = "Betul! Kata Dasa berarti sepuluh. Semoga sikapmu selalu sesuai Dasa Darma.",
		choices = {
			{
				id = "tutup",
				text = "Matur nuwun, Kak!",
			},
		},
	},
	{
		id = "pembina_pramuka_salah",
		npcId = "pembina_pramuka",
		speaker = "Pembina Pramuka",
		text = "Belum pas, Dik. Ingat arti kata 'Dasa' dalam bahasa Jawa/Sansekerta ya.",
		choices = {
			{
				id = "coba_lagi",
				text = "Ulangi jawabannya.",
				nextNodeId = "pembina_pramuka_trivia",
			},
			{
				id = "tutup",
				text = "Siap, nanti saya hafalkan.",
			},
		},
	},

	-- 6. guru_olahraga
	{
		id = "guru_olahraga_root",
		npcId = "guru_olahraga",
		speaker = "Guru Olahraga",
		javaGreeting = "Sugeng enjang, tetep semangat!",
		text = "Badan sehat bikin belajar makin fokus! "
			.. "Jangan lupa pemanasan sebelum mulai olahraga ya.",
		choices = {
			{
				id = "ganti_olahraga",
				text = "Ganti ke Seragam Olahraga.",
				action = "open_panel",
				actionArg = "wardrobe",
			},
			{
				id = "kuis_pjok",
				text = "Jawab kuis kebugaran!",
				nextNodeId = "guru_olahraga_trivia",
			},
			{
				id = "tips_atlet",
				text = "Tips tambahan untuk yang pakai Seragam Olahraga.",
				nextNodeId = "guru_olahraga_atlet",
				requireUniformId = "olahraga",
			},
			{
				id = "tutup",
				text = "Siap, Pak/Bu! Saya mau bergerak dulu.",
			},
		},
	},
	{
		id = "guru_olahraga_atlet",
		npcId = "guru_olahraga",
		speaker = "Guru Olahraga",
		text = "Keren, sudah memakai Seragam Olahraga! Atur napas teratur dan "
			.. "lakukan pendinginan setelah berlari.",
		choices = {
			{
				id = "tutup",
				text = "Matur nuwun atas arahannya!",
			},
		},
	},
	{
		id = "guru_olahraga_trivia",
		npcId = "guru_olahraga",
		speaker = "Guru Olahraga",
		text = "Mengapa kita perlu melakukan pemanasan sebelum berolahraga?",
		choices = {
			{
				id = "jwb_cedera",
				text = "Menyiapkan otot agar terhindar dari cedera.",
				nextNodeId = "guru_olahraga_benar",
				action = "trivia_reward",
				actionArg = "trivia_guru_olahraga_pemanasan",
			},
			{
				id = "jwb_capek",
				text = "Supaya cepat merasa lelah dan tidur.",
				nextNodeId = "guru_olahraga_salah",
			},
		},
	},
	{
		id = "guru_olahraga_benar",
		npcId = "guru_olahraga",
		speaker = "Guru Olahraga",
		javaGreeting = "Jos gandos!",
		text = "Tepat! Pemanasan melenturkan otot dan sendi supaya olahraga lebih aman.",
		choices = {
			{
				id = "tutup",
				text = "Siap, matur nuwun!",
			},
		},
	},
	{
		id = "guru_olahraga_salah",
		npcId = "guru_olahraga",
		speaker = "Guru Olahraga",
		text = "Kurang tepat ya. Pemanasan justru membantu tubuh siap bergerak dengan aman.",
		choices = {
			{
				id = "coba_lagi",
				text = "Saya coba lagi.",
				nextNodeId = "guru_olahraga_trivia",
			},
			{
				id = "tutup",
				text = "Baik, Pak/Bu.",
			},
		},
	},

	-- 7. penjaga_masjid
	{
		id = "penjaga_masjid_root",
		npcId = "penjaga_masjid",
		speaker = "Penjaga Masjid",
		javaGreeting = "Assalamu'alaikum, sugeng rawuh!",
		text = "Selamat datang di sekitar Masjid Darussalam Dusun Cimpon. "
			.. "Mari jaga ketenangan dan kebersihan tempat ibadah bersama-sama.",
		choices = {
			{
				id = "adab_masjid",
				text = "Bagaimana adab saat masuk masjid?",
				nextNodeId = "penjaga_masjid_adab",
			},
			{
				id = "kuis_adab",
				text = "Coba kuis adab & kebersihan.",
				nextNodeId = "penjaga_masjid_trivia",
			},
			{
				id = "tutup",
				text = "Matur nuwun, Pak. Wa'alaikumsalam.",
			},
		},
	},
	{
		id = "penjaga_masjid_adab",
		npcId = "penjaga_masjid",
		speaker = "Penjaga Masjid",
		text = "Berwudhu dengan hemat air, lepas alas kaki di tempatnya, "
			.. "jangan berlari di dalam masjid, dan jaga suara tetap pelan.",
		choices = {
			{
				id = "kembali",
				text = "Kembali.",
				nextNodeId = "penjaga_masjid_root",
			},
			{
				id = "tutup",
				text = "Insya Allah saya laksanakan.",
			},
		},
	},
	{
		id = "penjaga_masjid_trivia",
		npcId = "penjaga_masjid",
		speaker = "Penjaga Masjid",
		text = "Saat berwudhu, bagaimana sikap yang baik dalam menggunakan air?",
		choices = {
			{
				id = "jwb_boros",
				text = "Membuka keran penuh agar cepat selesai.",
				nextNodeId = "penjaga_masjid_salah",
			},
			{
				id = "jwb_hemat",
				text = "Menggunakan air secukupnya dan tidak boros.",
				nextNodeId = "penjaga_masjid_benar",
				action = "trivia_reward",
				actionArg = "trivia_penjaga_masjid_wudhu",
			},
		},
	},
	{
		id = "penjaga_masjid_benar",
		npcId = "penjaga_masjid",
		speaker = "Penjaga Masjid",
		javaGreeting = "Alhamdulillah, leres!",
		text = "Benar sekali, Nak. Hemat air adalah sikap terpuji yang harus dibiasakan.",
		choices = {
			{
				id = "tutup",
				text = "Matur nuwun, Pak!",
			},
		},
	},
	{
		id = "penjaga_masjid_salah",
		npcId = "penjaga_masjid",
		speaker = "Penjaga Masjid",
		text = "Belum tepat, Nak. Jangan membuang air berlebihan saat berwudhu ya.",
		choices = {
			{
				id = "coba_lagi",
				text = "Saya jawab lagi.",
				nextNodeId = "penjaga_masjid_trivia",
			},
			{
				id = "tutup",
				text = "Baik, saya ingat selalu.",
			},
		},
	},

	-- 8. mandor_proyek (Toko Mbak Sati MUST remain under construction with seng fence intact)
	{
		id = "mandor_proyek_root",
		npcId = "mandor_proyek",
		speaker = "Mandor Proyek",
		javaGreeting = "Sugeng siang, ati-ati nggih!",
		text = "Toko Mbak Sati saat ini masih sedang dalam pembangunan. "
			.. "Pagar seng proyek tetap tertutup utuh demi keselamatan warga dan anak-anak.",
		choices = {
			{
				id = "tanya_proyek",
				text = "Kenapa pagar seng proyeknya tidak boleh dimasuki?",
				nextNodeId = "mandor_proyek_info",
			},
			{
				id = "kuis_keselamatan",
				text = "Jawab kuis keselamatan proyek!",
				nextNodeId = "mandor_proyek_trivia",
			},
			{
				id = "lapor_tinjauan",
				text = "Saya sudah mengamati area proyek dari luar pagar.",
				nextNodeId = "mandor_proyek_apresiasi",
				requireQuestId = "story_ch4_tinjau_toko_mbak_sati",
			},
			{
				id = "tutup",
				text = "Siap, Pak. Saya tetap di luar pagar.",
			},
		},
	},
	{
		id = "mandor_proyek_info",
		npcId = "mandor_proyek",
		speaker = "Mandor Proyek",
		text = "Di dalam pagar seng proyek Toko Mbak Sati masih ada pekerjaan fondasi, "
			.. "material bangunan, dan alat kerja. Anak-anak wajib mengamati dari luar saja.",
		choices = {
			{
				id = "kembali",
				text = "Kembali.",
				nextNodeId = "mandor_proyek_root",
			},
			{
				id = "tutup",
				text = "Matur nuwun, Pak Mandor.",
			},
		},
	},
	{
		id = "mandor_proyek_apresiasi",
		npcId = "mandor_proyek",
		speaker = "Mandor Proyek",
		text = "Terima kasih sudah tertib mengamati Toko Mbak Sati yang sedang dalam "
			.. "pembangunan dari luar pagar seng. Tetap hati-hati di tepi jalan ya!",
		choices = {
			{
				id = "tutup",
				text = "Siap, selalu utamakan keselamatan!",
			},
		},
	},
	{
		id = "mandor_proyek_trivia",
		npcId = "mandor_proyek",
		speaker = "Mandor Proyek",
		text = "Apa yang harus dilakukan siswa saat melewati area proyek yang berpagar seng?",
		choices = {
			{
				id = "jwb_aman",
				text = "Tetap di luar pagar dan tidak bermain dekat proyek.",
				nextNodeId = "mandor_proyek_benar",
				action = "trivia_reward",
				actionArg = "trivia_mandor_proyek_aman",
			},
			{
				id = "jwb_masuk",
				text = "Masuk ke dalam pagar untuk melihat dari dekat.",
				nextNodeId = "mandor_proyek_salah",
			},
		},
	},
	{
		id = "mandor_proyek_benar",
		npcId = "mandor_proyek",
		speaker = "Mandor Proyek",
		javaGreeting = "Leres banget, Nak!",
		text = "Sip! Area proyek Toko Mbak Sati yang masih dibangun memang hanya untuk "
			.. "pekerja bersertifikat dengan perlengkapan keselamatan.",
		choices = {
			{
				id = "tutup",
				text = "Matur nuwun, Pak!",
			},
		},
	},
	{
		id = "mandor_proyek_salah",
		npcId = "mandor_proyek",
		speaker = "Mandor Proyek",
		text = "Jangan ya, Nak! Itu berbahaya. Pagar seng proyek sengaja dipasang utuh "
			.. "agar semua warga aman.",
		choices = {
			{
				id = "coba_lagi",
				text = "Coba jawab lagi.",
				nextNodeId = "mandor_proyek_trivia",
			},
			{
				id = "tutup",
				text = "Baik, saya patuhi aturannya.",
			},
		},
	},

	-- 9. pemilik_nana_pancing
	{
		id = "pemilik_nana_pancing_root",
		npcId = "pemilik_nana_pancing",
		speaker = "Pemilik Nana Pancing",
		javaGreeting = "Sugeng rawuh ing Nana Pancing!",
		text = "Halo, adik pelajar dari Dusun Cimpon! Hati-hati saat melintas di tepi "
			.. "Jl. Samas Kretek ya. Mau ngobrol tentang lingkungan sekitar?",
		choices = {
			{
				id = "tanya_cerita",
				text = "Apa pelajaran dari hobi memancing?",
				nextNodeId = "pemilik_nana_pancing_cerita",
			},
			{
				id = "kuis_sungai",
				text = "Coba kuis menjaga lingkungan air!",
				nextNodeId = "pemilik_nana_pancing_trivia",
			},
			{
				id = "tutup",
				text = "Matur nuwun, saya lanjut jalan dulu.",
			},
		},
	},
	{
		id = "pemilik_nana_pancing_cerita",
		npcId = "pemilik_nana_pancing",
		speaker = "Pemilik Nana Pancing",
		text = "Memancing melatih kesabaran dan ketenangan, sama seperti mengerjakan "
			.. "soal ujian yang butuh ketelitian dan tidak tergesa-gesa.",
		choices = {
			{
				id = "kembali",
				text = "Kembali.",
				nextNodeId = "pemilik_nana_pancing_root",
			},
			{
				id = "tutup",
				text = "Betul juga, terima kasih!",
			},
		},
	},
	{
		id = "pemilik_nana_pancing_trivia",
		npcId = "pemilik_nana_pancing",
		speaker = "Pemilik Nana Pancing",
		text = "Supaya ikan tetap sehat, bagaimana cara kita menjaga sungai dan kolam?",
		choices = {
			{
				id = "jwb_sampah",
				text = "Membuang bungkus makanan ke aliran air.",
				nextNodeId = "pemilik_nana_pancing_salah",
			},
			{
				id = "jwb_bersih",
				text = "Tidak membuang sampah ke sungai atau selokan.",
				nextNodeId = "pemilik_nana_pancing_benar",
				action = "trivia_reward",
				actionArg = "trivia_nana_pancing_air",
			},
		},
	},
	{
		id = "pemilik_nana_pancing_benar",
		npcId = "pemilik_nana_pancing",
		speaker = "Pemilik Nana Pancing",
		javaGreeting = "Apik tenan!",
		text = "Mantap! Air yang bersih menjaga ekosistem ikan dan lingkungan Dusun Cimpon.",
		choices = {
			{
				id = "tutup",
				text = "Matur nuwun!",
			},
		},
	},
	{
		id = "pemilik_nana_pancing_salah",
		npcId = "pemilik_nana_pancing",
		speaker = "Pemilik Nana Pancing",
		text = "Wah, sampah bisa mencemari air dan membahayakan ikan. "
			.. "Yuk biasakan buang sampah pada tempatnya!",
		choices = {
			{
				id = "coba_lagi",
				text = "Coba jawab lagi.",
				nextNodeId = "pemilik_nana_pancing_trivia",
			},
			{
				id = "tutup",
				text = "Siap, saya jaga kebersihan.",
			},
		},
	},

	-- 10. penjaga_sekolah
	{
		id = "penjaga_sekolah_root",
		npcId = "penjaga_sekolah",
		speaker = "Penjaga Sekolah",
		javaGreeting = "Sugeng enjang, ati-ati nggih!",
		text = "Pagi ini lingkungan sekolah bersih dan aman. "
			.. "Pastikan datang tepat waktu dan jaga kerapian seragammu ya.",
		choices = {
			{
				id = "cek_seragam",
				text = "Saya mau merapikan seragam di lemari.",
				action = "open_panel",
				actionArg = "wardrobe",
			},
			{
				id = "kuis_aturan",
				text = "Ikut kuis aturan gerbang sekolah!",
				nextNodeId = "penjaga_sekolah_trivia",
			},
			{
				id = "sapa_batik",
				text = "Lihat pujian khusus Seragam Batik Bantul.",
				nextNodeId = "penjaga_sekolah_batik",
				requireUniformId = "batik_bantul",
			},
			{
				id = "tutup",
				text = "Matur nuwun, Pak. Saya siap belajar.",
			},
		},
	},
	{
		id = "penjaga_sekolah_batik",
		npcId = "penjaga_sekolah",
		speaker = "Penjaga Sekolah",
		text = "Wah, gagah dan rapi sekali memakai Seragam Batik Bantul! "
			.. "Kita bangga melestarikan budaya daerah sendiri.",
		choices = {
			{
				id = "tutup",
				text = "Matur nuwun, Pak!",
			},
		},
	},
	{
		id = "penjaga_sekolah_trivia",
		npcId = "penjaga_sekolah",
		speaker = "Penjaga Sekolah",
		text = "Saat menyeberang di depan gerbang menuju jalan raya, apa yang wajib dilakukan?",
		choices = {
			{
				id = "jwb_tengok",
				text = "Berhenti, tengok kanan-kiri, lalu jalan hati-hati.",
				nextNodeId = "penjaga_sekolah_benar",
				action = "trivia_reward",
				actionArg = "trivia_penjaga_sekolah_jalan",
			},
			{
				id = "jwb_lari",
				text = "Langsung berlari cepat tanpa menoleh.",
				nextNodeId = "penjaga_sekolah_salah",
			},
		},
	},
	{
		id = "penjaga_sekolah_benar",
		npcId = "penjaga_sekolah",
		speaker = "Penjaga Sekolah",
		javaGreeting = "Leres sanget!",
		text = "Bagus sekali! Keselamatan di jalan adalah hal nomor satu.",
		choices = {
			{
				id = "tutup",
				text = "Matur nuwun, Pak!",
			},
		},
	},
	{
		id = "penjaga_sekolah_salah",
		npcId = "penjaga_sekolah",
		speaker = "Penjaga Sekolah",
		text = "Bahaya itu, Nak! Selalu berhenti sejenak dan tengok kanan-kiri sebelum "
			.. "menyeberang jalan.",
		choices = {
			{
				id = "coba_lagi",
				text = "Ulangi kuisnya.",
				nextNodeId = "penjaga_sekolah_trivia",
			},
			{
				id = "tutup",
				text = "Baik, saya ingat selalu.",
			},
		},
	},
}

local started = false
local removingConn: RBXScriptConnection? = nil

local nodesById: { [string]: Types.DialogNode } = {}
local rootNodeByNpcId: { [string]: string } = {}
local npcOrder: { string } = {}

local activeSessions: { [number]: ActiveSession } = {}
local loadedUsers: { [number]: boolean } = {}
local triviaMemoryCache: { [number]: StoredDialogData } = {}
local activeTriviaClaims: { [number]: boolean } = {}
local affinityCooldowns: { [number]: { [string]: number } } = {}

local serviceCache: { [string]: any } = {}
local serviceLookupFailed: { [string]: boolean } = {}
local injectedNpcLifeService: any? = nil
local injectedNpcMemoryService: any? = nil
local injectedSecretMissionService: any? = nil
local injectedPersistenceService: any? = nil

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function sanitizeUserId(userId: any): number?
	if not isFiniteNumber(userId) then
		return nil
	end
	local uid = math.floor(userId)
	if uid == 0 then
		return nil
	end
	return uid
end

local function getSiblingService(moduleName: string): any?
	local cached = serviceCache[moduleName]
	if cached ~= nil then
		return cached
	end
	if serviceLookupFailed[moduleName] then
		return nil
	end

	local parent = script.Parent
	if parent == nil then
		return nil
	end
	local moduleInst = parent:FindFirstChild(moduleName)
	if moduleInst == nil or not moduleInst:IsA("ModuleScript") then
		return nil
	end

	local ok, mod = pcall(require, moduleInst)
	if ok and type(mod) == "table" then
		serviceCache[moduleName] = mod
		return mod
	end

	serviceLookupFailed[moduleName] = true
	warn(string.format("[DialogService] Gagal memuat %s: %s", moduleName, tostring(mod)))
	return nil
end

local function getNpcLifeService(): any?
	if injectedNpcLifeService ~= nil then
		return injectedNpcLifeService
	end
	return getSiblingService("NpcLifeService")
end

local function getNpcMemoryService(): any?
	if injectedNpcMemoryService ~= nil then
		return injectedNpcMemoryService
	end
	return getSiblingService("NpcMemoryService")
end

local function getSecretMissionService(): any?
	if injectedSecretMissionService ~= nil then
		return injectedSecretMissionService
	end
	return getSiblingService("SecretMissionService")
end

local function getPersistenceService(): any?
	if injectedPersistenceService ~= nil then
		return injectedPersistenceService
	end
	return getSiblingService("DataPersistenceService")
end

local function getWeatherLabel(weatherId: any): string
	local states = Config.WEATHER_CONFIG.states
	if type(weatherId) == "string" then
		local entry = states[weatherId :: Types.WeatherId]
		if entry ~= nil and type(entry.label) == "string" and #entry.label > 0 then
			return entry.label
		end
	end
	return "Cerah"
end

local function formatDialogHour(hour: any): string
	if not isFiniteNumber(hour) then
		return "pagi ini"
	end
	local totalMinutes = math.floor(math.clamp(hour, 0, 24) * 60 + 0.5)
	local hh = math.floor(totalMinutes / 60) % 24
	local mm = totalMinutes % 60
	return string.format("%02d:%02d", hh, mm)
end

local function nonEmptyString(value: any, fallback: string): string
	if type(value) == "string" and #value > 0 then
		return value
	end
	return fallback
end

local function resolveTierId(rawTier: any, affinity: number): Types.NpcAffinityTier
	if type(rawTier) == "string" then
		local lowered = string.lower(rawTier)
		if TIER_LABELS[lowered] ~= nil then
			return lowered :: Types.NpcAffinityTier
		end
	end
	local resolved: Types.NpcAffinityTier = "kenal"
	local highestMin = -1
	for _, tierDef in ipairs(Config.NPC_MEMORY_CONFIG.tiers) do
		if affinity >= tierDef.minAffinity and tierDef.minAffinity > highestMin then
			highestMin = tierDef.minAffinity
			resolved = tierDef.id
		end
	end
	return resolved
end

local function resolveTierLabel(memory: any?): string
	if type(memory) ~= "table" then
		return DEFAULT_TIER_LABEL
	end
	local affinity = if isFiniteNumber(memory.affinity)
		then math.clamp(math.floor(memory.affinity), 0, Config.NPC_MEMORY_CONFIG.maxAffinity)
		else 0
	local tierId = resolveTierId(memory.tier, affinity)
	return TIER_LABELS[tierId] or DEFAULT_TIER_LABEL
end

local function interpolateDialogText(
	text: string,
	ctx: any?,
	fallbackName: string?,
	memory: any?
): string
	if string.find(text, "{", 1, true) == nil then
		return text
	end
	local hasCtx = type(ctx) == "table"
	local hasMem = type(memory) == "table"
	local safeName = nonEmptyString(
		if hasCtx then ctx.name else nil,
		nonEmptyString(fallbackName, "Warga Cimpon")
	)
	local safeFamily = nonEmptyString(
		if hasCtx then ctx.surname else nil,
		nonEmptyString(if hasCtx then ctx.familyId else nil, "Cimpon")
	)
	local safeActivity = nonEmptyString(if hasCtx then ctx.activity else nil, "beraktivitas")
	local safeWeather = if hasCtx then getWeatherLabel(ctx.weatherId) else "Cerah"
	local safeTime = if hasCtx then formatDialogHour(ctx.hour) else "pagi ini"
	local safeStatusAkrab = resolveTierLabel(memory)
	local safeLastTopic = nonEmptyString(
		if hasMem then memory.lastTopic else nil,
		DEFAULT_TOPIC_SUMMARY
	)

	local tokens: { [string]: string } = {
		nama_npc = safeName,
		keluarga = safeFamily,
		aktivitas = safeActivity,
		cuaca = safeWeather,
		waktu = safeTime,
		status_akrab = safeStatusAkrab,
		kenangan_terakhir = safeLastTopic,
	}

	local result = string.gsub(text, "{([%a_]+)}", function(key: string): string
		local replacement = tokens[key]
		if replacement ~= nil then
			return replacement
		end
		return ""
	end)
	return result
end

local function getNpcContextSafe(npcId: string): any?
	local npcLife = getNpcLifeService()
	if npcLife == nil or type(npcLife.getNpcContext) ~= "function" then
		return nil
	end
	local ok, ctx = pcall(npcLife.getNpcContext, npcId)
	if ok and type(ctx) == "table" then
		return ctx
	end
	return nil
end

local function getNpcMemorySafe(userId: number, npcId: string): any?
	local npcMemory = getNpcMemoryService()
	if npcMemory == nil or type(npcMemory.getMemory) ~= "function" then
		return nil
	end
	local ok, mem = pcall(npcMemory.getMemory, userId, npcId)
	if ok and type(mem) == "table" then
		return mem
	end
	return nil
end

local function isNpcBirthdayToday(memory: any?, ctx: any?): boolean
	if type(memory) == "table" and type(memory.isBirthdayToday) == "boolean" then
		return memory.isBirthdayToday
	end
	if type(ctx) ~= "table" or not isFiniteNumber(ctx.birthdayDay) or ctx.birthdayDay < 1 then
		return false
	end
	local schedule = getSiblingService("SchoolScheduleService")
	if schedule == nil or type(schedule.getState) ~= "function" then
		return false
	end
	local ok, state = pcall(schedule.getState)
	if not ok or type(state) ~= "table" or not isFiniteNumber(state.dayNumber) then
		return false
	end
	local cycle = math.max(1, math.floor(Config.NPC_MEMORY_CONFIG.birthdayCycleDays))
	local dayMod = ((math.floor(state.dayNumber) - 1) % cycle) + 1
	local bdayMod = ((math.floor(ctx.birthdayDay) - 1) % cycle) + 1
	return dayMod == bdayMod
end

local function buildMemoryMeta(memory: any?, ctx: any?): MemoryMeta?
	local hasMem = type(memory) == "table"
	local hasCtx = type(ctx) == "table"
	local favoriteGiftId: string? = nil
	if hasMem and type(memory.favoriteGiftId) == "string" and #memory.favoriteGiftId > 0 then
		favoriteGiftId = memory.favoriteGiftId
	elseif hasCtx and type(ctx.favoriteGiftId) == "string" and #ctx.favoriteGiftId > 0 then
		favoriteGiftId = ctx.favoriteGiftId
	end
	local hasBirthday = hasCtx and isFiniteNumber(ctx.birthdayDay) and ctx.birthdayDay >= 1
	if not hasMem and favoriteGiftId == nil and not hasBirthday then
		return nil
	end
	local affinity = if hasMem and isFiniteNumber(memory.affinity)
		then math.clamp(math.floor(memory.affinity), 0, Config.NPC_MEMORY_CONFIG.maxAffinity)
		else 0
	return {
		tier = resolveTierId(if hasMem then memory.tier else nil, affinity),
		affinity = affinity,
		favoriteGiftId = favoriteGiftId,
		isBirthdayToday = isNpcBirthdayToday(memory, ctx),
	}
end

local function buildNpcMeta(ctx: any?): NpcMeta?
	if type(ctx) ~= "table" then
		return nil
	end
	local weatherStates = Config.WEATHER_CONFIG.states
	local weatherId: Types.WeatherId = "cerah"
	if
		type(ctx.weatherId) == "string"
		and weatherStates[ctx.weatherId :: Types.WeatherId] ~= nil
	then
		weatherId = ctx.weatherId :: Types.WeatherId
	end
	return {
		familyId = nonEmptyString(ctx.familyId, "kel_cimpon"),
		surname = nonEmptyString(ctx.surname, "Cimpon"),
		relation = nonEmptyString(ctx.relation, "Warga"),
		role = nonEmptyString(ctx.role, "Warga Sekolah"),
		activity = nonEmptyString(ctx.activity, "Beraktivitas"),
		weatherId = weatherId,
		isRaining = ctx.isRaining == true,
		isSheltering = ctx.isSheltering == true,
	}
end

local function tryIncrementAffinity(userId: number, npcId: string): (boolean, number?, string)
	local now = os.clock()
	local bucket = affinityCooldowns[userId]
	if bucket == nil then
		bucket = {}
		affinityCooldowns[userId] = bucket
	end
	local prevAt = bucket[npcId]
	if prevAt ~= nil and (now - prevAt) < AFFINITY_COOLDOWN_SEC then
		local remain = math.ceil(AFFINITY_COOLDOWN_SEC - (now - prevAt))
		return false, nil, string.format("Tunggu %d detik sebelum menyapa akrab lagi.", remain)
	end

	local npcMemory = getNpcMemoryService()
	if npcMemory ~= nil and type(npcMemory.addAffinityBonus) == "function" then
		-- Reserve cooldown before yielding into persistence to prevent spam double-increments.
		bucket[npcId] = now
		local ok, added = pcall(npcMemory.addAffinityBonus, userId, npcId, AFFINITY_GAIN_AMOUNT)
		if not ok or added ~= true then
			bucket[npcId] = prevAt
			return false, nil, "Gagal menyimpan kedekatan NPC saat ini."
		end
		local mem = getNpcMemorySafe(userId, npcId)
		local nextValue: number? = if mem ~= nil and isFiniteNumber(mem.affinity)
			then math.clamp(math.floor(mem.affinity), AFFINITY_MIN, AFFINITY_MAX)
			else nil
		if nextValue ~= nil then
			return true,
				nextValue,
				string.format(
					"Kedekatan bertambah +%d (%d/%d).",
					AFFINITY_GAIN_AMOUNT,
					nextValue,
					AFFINITY_MAX
				)
		end
		return true, nil, string.format("Kedekatan bertambah +%d.", AFFINITY_GAIN_AMOUNT)
	end

	local dp = getPersistenceService()
	if dp == nil or type(dp.updateProfileV3) ~= "function" then
		return false, nil, "Layanan kedekatan NPC belum tersedia."
	end

	-- Reserve cooldown before yielding into persistence to prevent spam double-increments.
	bucket[npcId] = now
	local nextValue: number? = nil
	local pcallOk, updateOk = pcall(dp.updateProfileV3, userId, function(profile: any)
		if type(profile) ~= "table" then
			return profile
		end
		if type(profile.npcAffinity) ~= "table" then
			profile.npcAffinity = {}
		end
		local current = if isFiniteNumber(profile.npcAffinity[npcId])
			then math.floor(profile.npcAffinity[npcId])
			else 0
		local clamped = math.clamp(current + AFFINITY_GAIN_AMOUNT, AFFINITY_MIN, AFFINITY_MAX)
		profile.npcAffinity[npcId] = clamped
		nextValue = clamped
		return profile
	end)

	if not pcallOk or updateOk ~= true or nextValue == nil then
		bucket[npcId] = prevAt
		return false, nil, "Gagal menyimpan kedekatan NPC saat ini."
	end

	return true,
		nextValue,
		string.format(
			"Kedekatan bertambah +%d (%d/%d).",
			AFFINITY_GAIN_AMOUNT,
			nextValue,
			AFFINITY_MAX
		)
end

local function tryTriggerSecret(player: Player, npcId: string, missionHint: string?): string?
	local secret = getSecretMissionService()
	if secret == nil or type(secret.tryTriggerByDialog) ~= "function" then
		return nil
	end
	local ok, result = pcall(secret.tryTriggerByDialog, player, npcId, missionHint)
	if not ok then
		warn(
			string.format(
				"[DialogService] tryTriggerByDialog gagal npc=%s: %s",
				npcId,
				tostring(result)
			)
		)
		return nil
	end
	if type(result) == "string" and #result > 0 then
		return result
	end
	if type(result) == "table" and result.ok == true then
		return nonEmptyString(result.message, "Misi rahasia ditemukan!")
	end
	if result == true then
		return "Misi rahasia ditemukan!"
	end
	return nil
end

local function cloneChoice(choice: Types.DialogChoice): Types.DialogChoice
	return {
		id = choice.id,
		text = choice.text,
		nextNodeId = choice.nextNodeId,
		action = choice.action,
		actionArg = choice.actionArg,
		requireQuestId = choice.requireQuestId,
		requireUniformId = choice.requireUniformId,
		requireMinLevel = choice.requireMinLevel,
	}
end

local function sanitizeChoice(raw: any): Types.DialogChoice?
	if type(raw) ~= "table" then
		return nil
	end
	if
		type(raw.id) ~= "string"
		or #raw.id == 0
		or type(raw.text) ~= "string"
		or #raw.text == 0
	then
		return nil
	end

	return {
		id = raw.id,
		text = raw.text,
		nextNodeId = if type(raw.nextNodeId) == "string" and #raw.nextNodeId > 0
			then raw.nextNodeId
			else nil,
		action = if type(raw.action) == "string" and #raw.action > 0 then raw.action else nil,
		actionArg = if type(raw.actionArg) == "string" and #raw.actionArg > 0
			then raw.actionArg
			else nil,
		requireQuestId = if type(raw.requireQuestId) == "string" and #raw.requireQuestId > 0
			then raw.requireQuestId
			else nil,
		requireUniformId = if type(raw.requireUniformId) == "string"
				and #raw.requireUniformId > 0
			then raw.requireUniformId
			else nil,
		requireMinLevel = if isFiniteNumber(raw.requireMinLevel) and raw.requireMinLevel > 0
			then math.floor(raw.requireMinLevel)
			else nil,
	}
end

local function sanitizeNode(raw: any): Types.DialogNode?
	if type(raw) ~= "table" then
		return nil
	end
	if
		type(raw.id) ~= "string"
		or #raw.id == 0
		or type(raw.npcId) ~= "string"
		or #raw.npcId == 0
		or type(raw.speaker) ~= "string"
		or #raw.speaker == 0
		or type(raw.text) ~= "string"
		or type(raw.choices) ~= "table"
	then
		return nil
	end

	local choices: { Types.DialogChoice } = {}
	local seenChoiceIds: { [string]: boolean } = {}
	for _, rawChoice in ipairs(raw.choices) do
		local choice = sanitizeChoice(rawChoice)
		if choice ~= nil and not seenChoiceIds[choice.id] then
			seenChoiceIds[choice.id] = true
			table.insert(choices, choice)
		end
	end

	return {
		id = raw.id,
		npcId = raw.npcId,
		speaker = raw.speaker,
		text = raw.text,
		javaGreeting = if type(raw.javaGreeting) == "string" and #raw.javaGreeting > 0
			then raw.javaGreeting
			else nil,
		choices = choices,
	}
end

local function indexDialogNodes(nodes: { Types.DialogNode }): ()
	table.clear(nodesById)
	table.clear(rootNodeByNpcId)
	table.clear(npcOrder)

	local seenNpc: { [string]: boolean } = {}
	for _, node in ipairs(nodes) do
		if nodesById[node.id] == nil then
			nodesById[node.id] = node
			if not seenNpc[node.npcId] then
				seenNpc[node.npcId] = true
				table.insert(npcOrder, node.npcId)
			end
			if rootNodeByNpcId[node.npcId] == nil or node.id == node.npcId .. "_root" then
				rootNodeByNpcId[node.npcId] = node.id
			end
		end
	end
end

local function decodeDataInstance(inst: Instance?): any?
	if inst == nil then
		return nil
	end
	if inst:IsA("ModuleScript") then
		local ok, decoded = pcall(require, inst)
		if ok and type(decoded) == "table" then
			return decoded
		end
	elseif inst:IsA("StringValue") and #inst.Value > 0 then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, inst.Value)
		if ok and type(decoded) == "table" then
			return decoded
		end
	end
	return nil
end

local function loadDialogs(): ()
	local candidateNodes: { Types.DialogNode }? = nil
	local startNodesOverride: { [string]: string }? = nil
	local dialogsData = ServerStorage:FindFirstChild("DialogsData")
	local decoded: any? = nil
	if dialogsData ~= nil and dialogsData:IsA("Folder") then
		local v5Inst = dialogsData:FindFirstChild("dialogs_v5")
		if v5Inst ~= nil then
			local v5Decoded = decodeDataInstance(v5Inst)
			if type(v5Decoded) == "table" then
				local ver = v5Decoded.schema_version
				if ver == nil or (type(ver) == "number" and VALID_V5_SCHEMA_VERSIONS[ver]) then
					decoded = v5Decoded
				else
					warn(
						string.format(
							"[DialogService] schema_version dialogs_v5 tidak didukung: %s",
							tostring(ver)
						)
					)
				end
			end
		end
		if decoded == nil then
			decoded = decodeDataInstance(dialogsData:FindFirstChild("dialogs_v4"))
		end
	else
		decoded = decodeDataInstance(dialogsData)
	end
	if type(decoded) == "table" then
		if type(decoded.start_nodes) == "table" then
			local map: { [string]: string } = {}
			for npcId, nodeId in pairs(decoded.start_nodes) do
				if
					type(npcId) == "string"
					and #npcId > 0
					and type(nodeId) == "string"
					and #nodeId > 0
				then
					map[npcId] = nodeId
				end
			end
			startNodesOverride = map
		end

		local list = if type(decoded.nodes) == "table" then decoded.nodes else decoded
		local parsed: { Types.DialogNode } = {}
		local seenIds: { [string]: boolean } = {}
		for _, rawNode in pairs(list) do
			local node = sanitizeNode(rawNode)
			if node ~= nil and not seenIds[node.id] then
				seenIds[node.id] = true
				table.insert(parsed, node)
			end
		end
		if #parsed > 0 then
			candidateNodes = parsed
		end
	end

	indexDialogNodes(candidateNodes or DEFAULT_DIALOGS)
	if startNodesOverride ~= nil then
		for npcId, nodeId in pairs(startNodesOverride) do
			local node = nodesById[nodeId]
			if node ~= nil and node.npcId == npcId then
				rootNodeByNpcId[npcId] = nodeId
			end
		end
	end
end

local function createDefaultDialogData(): StoredDialogData
	return {
		claimedTrivia = {},
	}
end

local function sanitizeDialogData(raw: any): StoredDialogData
	local clean: StoredDialogData = {
		claimedTrivia = {},
	}
	if type(raw) == "table" and type(raw.claimedTrivia) == "table" then
		for key, claimed in pairs(raw.claimedTrivia) do
			if type(key) == "string" and #key > 0 and claimed == true then
				clean.claimedTrivia[key] = true
			end
		end
	end
	return clean
end

local function cloneDialogData(data: StoredDialogData): StoredDialogData
	local copy: { [string]: boolean } = {}
	for key, claimed in pairs(data.claimedTrivia) do
		if claimed then
			copy[key] = true
		end
	end
	return { claimedTrivia = copy }
end

local function ensureDialogDataLoaded(userId: number): StoredDialogData
	local dp = getSiblingService("DataPersistenceService")
	if dp ~= nil and type(dp.load) == "function" then
		if not loadedUsers[userId] then
			loadedUsers[userId] = true
			local ok, raw = pcall(
				dp.load,
				PERSISTENCE_NAMESPACE,
				userId,
				createDefaultDialogData,
				sanitizeDialogData
			)
			if ok and type(raw) == "table" then
				local clean = sanitizeDialogData(raw)
				triviaMemoryCache[userId] = cloneDialogData(clean)
				return clean
			end
		end
	end

	local existing = triviaMemoryCache[userId]
	if existing ~= nil then
		return existing
	end
	local created = createDefaultDialogData()
	triviaMemoryCache[userId] = created
	return created
end

-- Marks triviaKey before calling reward services so concurrent picks cannot double-claim.
local function tryClaimTriviaKey(userId: number, triviaKey: string): (boolean, boolean)
	if activeTriviaClaims[userId] then
		return false, false
	end
	activeTriviaClaims[userId] = true

	ensureDialogDataLoaded(userId)

	local alreadyClaimed = false
	local dp = getSiblingService("DataPersistenceService")
	if dp ~= nil and type(dp.update) == "function" then
		local evaluated = false
		local pcallOk, updateOk, resultData = pcall(
			dp.update,
			PERSISTENCE_NAMESPACE,
			userId,
			function(raw: any)
				alreadyClaimed = false
				local clean = sanitizeDialogData(raw)
				evaluated = true
				if clean.claimedTrivia[triviaKey] == true then
					alreadyClaimed = true
					return clean
				end
				clean.claimedTrivia[triviaKey] = true
				return clean
			end
		)
		if pcallOk and evaluated then
			local clean = sanitizeDialogData(resultData)
			triviaMemoryCache[userId] = cloneDialogData(clean)
			activeTriviaClaims[userId] = nil
			if alreadyClaimed then
				return false, true
			end
			return updateOk == true, false
		end
	end

	local localData = sanitizeDialogData(triviaMemoryCache[userId])
	if localData.claimedTrivia[triviaKey] == true then
		activeTriviaClaims[userId] = nil
		return false, true
	end
	localData.claimedTrivia[triviaKey] = true
	triviaMemoryCache[userId] = localData
	activeTriviaClaims[userId] = nil
	return true, false
end

local function isChoiceVisible(userId: number, choice: Types.DialogChoice): boolean
	if choice.requireQuestId ~= nil then
		local quest = getSiblingService("QuestService")
		if quest == nil or type(quest.isQuestCompleted) ~= "function" then
			return false
		end
		local ok, completed = pcall(quest.isQuestCompleted, userId, choice.requireQuestId)
		if not ok or completed ~= true then
			return false
		end
	end

	if choice.requireUniformId ~= nil then
		local economy = getSiblingService("EconomyService")
		if economy == nil or type(economy.getProfile) ~= "function" then
			return false
		end
		local ok, profile = pcall(economy.getProfile, userId)
		if not ok or type(profile) ~= "table" then
			return false
		end
		if profile.equippedUniform ~= choice.requireUniformId then
			return false
		end
	end

	if choice.requireMinLevel ~= nil then
		local progression = getSiblingService("ProgressionService")
		if progression == nil or type(progression.getProfile) ~= "function" then
			return false
		end
		local ok, profile = pcall(progression.getProfile, userId)
		if not ok or type(profile) ~= "table" then
			return false
		end
		local level = if isFiniteNumber(profile.level) then profile.level else 0
		if level < choice.requireMinLevel then
			return false
		end
	end

	return true
end

local function buildClientNode(
	userId: number,
	node: Types.DialogNode,
	ctx: any?,
	memory: any?
): Types.DialogNode
	local visibleChoices: { Types.DialogChoice } = {}
	for _, choice in ipairs(node.choices) do
		if isChoiceVisible(userId, choice) then
			local cloned = cloneChoice(choice)
			cloned.text = interpolateDialogText(cloned.text, ctx, node.speaker, memory)
			table.insert(visibleChoices, cloned)
		end
	end

	local greeting: string? = nil
	if node.javaGreeting ~= nil then
		greeting = interpolateDialogText(node.javaGreeting, ctx, node.speaker, memory)
	end

	return {
		id = node.id,
		npcId = node.npcId,
		speaker = node.speaker,
		text = interpolateDialogText(node.text, ctx, node.speaker, memory),
		javaGreeting = greeting,
		choices = visibleChoices,
	}
end

local function grantTriviaReward(userId: number, triviaKey: string): boolean
	local economy = getSiblingService("EconomyService")
	local coinGranted = false
	if economy ~= nil and type(economy.awardActivity) == "function" then
		local ok, result = pcall(
			economy.awardActivity,
			userId,
			"dialog_" .. triviaKey,
			TRIVIA_REWARD_COINS,
			0,
			nil
		)
		if ok and type(result) == "table" and result.ok == true then
			coinGranted = true
		elseif not ok then
			warn(
				string.format(
					"[DialogService] awardActivity gagal userId=%d key=%s: %s",
					userId,
					triviaKey,
					tostring(result)
				)
			)
		end
	end

	local progression = getSiblingService("ProgressionService")
	local xpGranted = false
	if progression ~= nil and type(progression.addXp) == "function" then
		local ok, result = pcall(
			progression.addXp,
			userId,
			TRIVIA_REWARD_XP,
			"dialog_" .. triviaKey
		)
		if ok and type(result) == "table" and result.ok == true then
			xpGranted = true
		elseif not ok then
			warn(
				string.format(
					"[DialogService] addXp gagal userId=%d key=%s: %s",
					userId,
					triviaKey,
					tostring(result)
				)
			)
		end
	end

	return coinGranted or xpGranted
end

local function ensureLoaded(): ()
	if next(nodesById) == nil then
		loadDialogs()
	end
end

local DialogService = {}

DialogService.interpolateDialogText = interpolateDialogText

function DialogService.start(deps: any?): ()
	if type(deps) == "table" then
		if deps.npcLifeService ~= nil then
			injectedNpcLifeService = deps.npcLifeService
		end
		if deps.npcMemoryService ~= nil then
			injectedNpcMemoryService = deps.npcMemoryService
		end
		if deps.secretMissionService ~= nil then
			injectedSecretMissionService = deps.secretMissionService
		end
		if deps.dataPersistenceService ~= nil then
			injectedPersistenceService = deps.dataPersistenceService
		end
	end
	if started then
		return
	end
	started = true

	loadDialogs()

	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			local userId = player.UserId
			activeSessions[userId] = nil
			activeTriviaClaims[userId] = nil
			affinityCooldowns[userId] = nil
			loadedUsers[userId] = nil
			triviaMemoryCache[userId] = nil
			local dp = getPersistenceService()
			if dp ~= nil and type(dp.flushUser) == "function" then
				pcall(dp.flushUser, userId)
			end
		end)
	end
end

function DialogService.getNpcIds(): { string }
	ensureLoaded()
	local result: { string } = {}
	local included: { [string]: boolean } = {}
	for _, npcId in ipairs(KEY_NPC_ORDER) do
		if rootNodeByNpcId[npcId] ~= nil then
			included[npcId] = true
			table.insert(result, npcId)
		end
	end
	for _, npcId in ipairs(npcOrder) do
		if not included[npcId] then
			table.insert(result, npcId)
		end
	end
	return result
end

function DialogService.startDialog(player: Player, npcId: string): DialogStartResult
	ensureLoaded()

	local userId = if player ~= nil then sanitizeUserId(player.UserId) else nil
	if userId == nil then
		return {
			ok = false,
			message = "Pemain tidak valid.",
			node = nil,
		}
	end

	if type(npcId) ~= "string" or #npcId == 0 then
		return {
			ok = false,
			message = "NPC tidak valid.",
			node = nil,
		}
	end

	local rootNodeId = rootNodeByNpcId[npcId]
	local rootNode = if rootNodeId ~= nil then nodesById[rootNodeId] else nil
	if rootNode == nil then
		return {
			ok = false,
			message = "Dialog NPC tidak ditemukan.",
			node = nil,
		}
	end

	activeSessions[userId] = {
		npcId = npcId,
		nodeId = rootNode.id,
	}

	local quest = getSiblingService("QuestService")
	if quest ~= nil and type(quest.recordEvent) == "function" then
		pcall(quest.recordEvent, userId, "npc_talk", npcId, 1)
	end

	local npcMemory = getNpcMemoryService()
	if npcMemory ~= nil and type(npcMemory.recordTalk) == "function" then
		pcall(npcMemory.recordTalk, userId, npcId, rootNode.id)
	end

	local ctx = getNpcContextSafe(npcId)
	local memory = getNpcMemorySafe(userId, npcId)

	return {
		ok = true,
		message = "Dialog dimulai.",
		node = buildClientNode(userId, rootNode, ctx, memory),
		npcMeta = buildNpcMeta(ctx),
		memoryMeta = buildMemoryMeta(memory, ctx),
	}
end

function DialogService.chooseOption(
	player: Player,
	nodeId: string,
	choiceId: string
): DialogChooseResult
	ensureLoaded()

	local userId = if player ~= nil then sanitizeUserId(player.UserId) else nil
	if userId == nil then
		return {
			ok = false,
			message = "Pemain tidak valid.",
			node = nil,
			rewardGranted = nil,
			uiHint = nil,
		}
	end

	if
		type(nodeId) ~= "string"
		or #nodeId == 0
		or type(choiceId) ~= "string"
		or #choiceId == 0
	then
		return {
			ok = false,
			message = "Pilihan dialog tidak valid.",
			node = nil,
			rewardGranted = nil,
			uiHint = nil,
		}
	end

	local session = activeSessions[userId]
	if session == nil or session.nodeId ~= nodeId then
		return {
			ok = false,
			message = "Sesi dialog tidak sesuai atau sudah berakhir.",
			node = nil,
			rewardGranted = nil,
			uiHint = nil,
		}
	end

	local currentNode = nodesById[session.nodeId]
	if currentNode == nil or currentNode.npcId ~= session.npcId then
		activeSessions[userId] = nil
		return {
			ok = false,
			message = "Node dialog tidak ditemukan.",
			node = nil,
			rewardGranted = nil,
			uiHint = nil,
		}
	end

	local selectedChoice: Types.DialogChoice? = nil
	for _, choice in ipairs(currentNode.choices) do
		if choice.id == choiceId then
			selectedChoice = choice
			break
		end
	end

	local ctx = getNpcContextSafe(session.npcId)
	local npcMeta = buildNpcMeta(ctx)
	local memory = getNpcMemorySafe(userId, session.npcId)

	if selectedChoice == nil or not isChoiceVisible(userId, selectedChoice) then
		return {
			ok = false,
			message = "Pilihan dialog tidak tersedia.",
			node = buildClientNode(userId, currentNode, ctx, memory),
			rewardGranted = nil,
			uiHint = nil,
			npcMeta = npcMeta,
			memoryMeta = buildMemoryMeta(memory, ctx),
		}
	end

	local rewardGranted: boolean? = nil
	local uiHint: string? = nil
	local secretTriggered: string? = nil
	local clubHintId: string? = nil
	local giftNpcId: string? = nil
	local message = "OK."

	if selectedChoice.action == "trivia_reward" then
		local triviaKey = selectedChoice.actionArg
			or string.format("%s:%s", currentNode.id, selectedChoice.id)
		local claimed, alreadyClaimed = tryClaimTriviaKey(userId, triviaKey)
		if claimed then
			grantTriviaReward(userId, triviaKey)
			rewardGranted = true
			message = string.format(
				"Jawaban benar! +%d koin dan +%d XP.",
				TRIVIA_REWARD_COINS,
				TRIVIA_REWARD_XP
			)
		elseif alreadyClaimed then
			rewardGranted = false
			message = "Jawaban benar! Hadiah kuis ini sudah pernah kamu klaim sebelumnya."
		else
			rewardGranted = false
			message = "Gagal memproses hadiah kuis saat ini."
		end
	elseif selectedChoice.action == "open_panel" then
		local arg = selectedChoice.actionArg
		if arg ~= nil and VALID_UI_HINTS[arg] then
			uiHint = arg
			message = "Membuka panel."
		end
	elseif selectedChoice.action == "quest_talk" then
		local quest = getSiblingService("QuestService")
		if quest ~= nil and type(quest.recordEvent) == "function" then
			local targetNpc = selectedChoice.actionArg or session.npcId
			pcall(quest.recordEvent, userId, "npc_talk", targetNpc, 1)
		end
		message = "Percakapan tercatat."
	elseif selectedChoice.action == "trigger_secret" then
		secretTriggered = tryTriggerSecret(player, session.npcId, selectedChoice.actionArg)
		if secretTriggered ~= nil then
			message = secretTriggered
		end
	elseif selectedChoice.action == "npc_affinity" then
		local _, _, affinityMsg = tryIncrementAffinity(userId, session.npcId)
		message = affinityMsg
		memory = getNpcMemorySafe(userId, session.npcId)
	elseif selectedChoice.action == "club_info" then
		uiHint = "club"
		clubHintId = selectedChoice.actionArg
		message = "Membuka info ekstrakurikuler."
	elseif selectedChoice.action == "gift_prompt" then
		uiHint = "npc_memory"
		giftNpcId = session.npcId
		message = "Membuka pilihan hadiah NPC."
	elseif selectedChoice.action == "mail_hint" then
		uiHint = "village_mail"
		message = "Membuka kotak surat dusun."
	elseif selectedChoice.action == "drama_help" then
		uiHint = "village_drama"
		message = "Membuka kegiatan warga dusun."
	elseif selectedChoice.action ~= nil and ACTION_UI_HINT_MAP[selectedChoice.action] ~= nil then
		uiHint = ACTION_UI_HINT_MAP[selectedChoice.action]
		message = "Membuka panel."
	end

	local nextNode: Types.DialogNode? = nil
	if selectedChoice.nextNodeId ~= nil then
		local candidate = nodesById[selectedChoice.nextNodeId]
		if candidate ~= nil and candidate.npcId == session.npcId then
			activeSessions[userId] = {
				npcId = session.npcId,
				nodeId = candidate.id,
			}
			nextNode = buildClientNode(userId, candidate, ctx, memory)
		else
			activeSessions[userId] = nil
		end
	else
		activeSessions[userId] = nil
	end

	return {
		ok = true,
		message = message,
		node = nextNode,
		rewardGranted = rewardGranted,
		uiHint = uiHint,
		secretTriggered = secretTriggered,
		clubHintId = clubHintId,
		giftNpcId = giftNpcId,
		npcMeta = npcMeta,
		memoryMeta = buildMemoryMeta(memory, ctx),
	}
end

return DialogService
