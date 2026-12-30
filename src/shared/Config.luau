--!strict

local Types = require(script.Parent.Types)

export type SubjectDef = {
	code: string,
	label: string,
	note: string?,
}

export type ExamTypeDef = {
	code: string,
	label: string,
	onlyGrade: number?,
}

export type RgbColor = {
	r: number,
	g: number,
	b: number,
}

export type ScheduleSlotDef = {
	id: string,
	label: string,
	startHour: number,
	endHour: number,
	courtyardOwner: "none" | "upacara" | "olahraga" | "pramuka",
}

export type CanteenItemDef = {
	id: string,
	label: string,
	price: number,
	description: string,
}

export type UniformDef = {
	id: string,
	label: string,
	price: number,
	top: RgbColor,
	bottom: RgbColor,
	accent: RgbColor,
}

export type LoginStreakRewardDef = {
	day: number,
	coins: number,
	stars: number,
	xp: number,
}

export type StudentTitleDef = {
	id: string,
	label: string,
	description: string,
}

export type CosmeticCategory = "bag" | "shoes" | "hat" | "theme" | "trail"

export type MonetizationPlaceholderDef = {
	gamePassId: number,
	devProductId: number,
	futureRobuxPrice: number,
}

export type CosmeticItemDef = {
	id: string,
	label: string,
	category: CosmeticCategory,
	coinPrice: number,
	starPrice: number,
	color: RgbColor,
	accent: RgbColor,
	placeholder: MonetizationPlaceholderDef,
}

export type WeatherStateConfig = {
	label: string,
	isRaining: boolean,
	brightnessDelta: number,
	fogEndFactor: number,
	fishingRareBonus: number,
}

export type MiniGameDef = {
	id: Types.MiniGameId,
	name: string,
	shortLabel: string,
	description: string,
}

local EMPTY_MONETIZATION_PLACEHOLDER: MonetizationPlaceholderDef = table.freeze({
	gamePassId = 0,
	devProductId = 0,
	futureRobuxPrice = 0,
})

local Config = {
	GAME_TITLE = "Simulasi Ujian SD (Bantul, DIY)",
	SCHOOL_NAME = "SD Negeri Cimpon",
	SCHOOL_NPSN = "20400659",
	MIN_GRADE = 1,
	MAX_GRADE = 6,
	STUDS_PER_METER = 4.25,
	FLOOR_ELEVATION_M = 0.65,
	ROAD_ELEVATION_M = 0.40,
	STEP_COUNT_DEFAULT = 4,
	TERRACE_DEPTH_M = 2.40,
	MUSHOLA_EAST_VERANDA_M = 2.20,
	MUSHOLA_SOUTH_VERANDA_M = 1.20,
	LIBRARY_PORCH_M = 2.30,
	CREATOR_CREDIT = "MADE BY ADE7",
	DATASTORE_NAME = "SimulasiUjianSD_v1",
	EXAM_PROMPT_MAX_DISTANCE = 7,
	EXPANSION_ENABLED = true,
	EXPANSION_BOUNDS_M = table.freeze({
		xMin = -55.0,
		xMax = 135.0,
		zMin = -75.0,
		zMax = 112.0,
	}),
	TOKO_SATI_UNDER_CONSTRUCTION = true,
	MOSQUE_ENABLED = true,
	MAP_VERSION = "v6",
	STREAMING_MIN_RADIUS_M = 48,
	STREAMING_TARGET_RADIUS_M = 110,

	DAY_CYCLE_SECONDS = 360,
	SCHOOL_DAY_START_HOUR = 7.0,
	SCHOOL_DAY_END_HOUR = 13.5,

	SCHOOL_SCHEDULE_SLOTS = table.freeze({
		table.freeze({
			id = "upacara",
			label = "Upacara Bendera",
			startHour = 7.0,
			endHour = 7.5,
			courtyardOwner = "upacara",
		}),
		table.freeze({
			id = "pelajaran_1",
			label = "Jam Pelajaran 1",
			startHour = 7.5,
			endHour = 9.5,
			courtyardOwner = "none",
		}),
		table.freeze({
			id = "istirahat",
			label = "Istirahat & Kantin",
			startHour = 9.5,
			endHour = 10.0,
			courtyardOwner = "none",
		}),
		table.freeze({
			id = "olahraga",
			label = "Jam Pelajaran 2 & Olahraga",
			startHour = 10.0,
			endHour = 11.5,
			courtyardOwner = "olahraga",
		}),
		table.freeze({
			id = "shalat_dzuhur",
			label = "Wudhu & Shalat Dzuhur",
			startHour = 11.5,
			endHour = 12.25,
			courtyardOwner = "none",
		}),
		table.freeze({
			id = "pramuka",
			label = "Ekstrakurikuler Pramuka",
			startHour = 12.25,
			endHour = 13.5,
			courtyardOwner = "pramuka",
		}),
	}) :: { ScheduleSlotDef },

	CANTEEN_MENU = table.freeze({
		table.freeze({
			id = "es_teh",
			label = "Es Teh Manis",
			price = 5,
			description = "Teh manis dingin segar khas kantin SD.",
		}),
		table.freeze({
			id = "cilok_bumbu",
			label = "Cilok Bumbu Kacang",
			price = 8,
			description = "Cilok kenyal dengan siraman bumbu kacang gurih.",
		}),
		table.freeze({
			id = "bakwan_hangat",
			label = "Bakwan Hangat",
			price = 6,
			description = "Gorengan sayur renyah baru diangkat dari wajan.",
		}),
		table.freeze({
			id = "soto_ayam",
			label = "Soto Ayam",
			price = 15,
			description = "Soto ayam kuah bening hangat khas Bantul.",
		}),
		table.freeze({
			id = "nasi_kucing",
			label = "Nasi Kucing",
			price = 12,
			description = "Nasi bungkus porsi pelajar dengan sambal teri.",
		}),
		table.freeze({
			id = "susu_cokelat",
			label = "Susu Cokelat",
			price = 10,
			description = "Susu cokelat dingin untuk tambahan energi belajar.",
		}),
	}) :: { CanteenItemDef },

	UNIFORMS = table.freeze({
		table.freeze({
			id = "merah_putih",
			label = "Seragam Merah Putih",
			price = 0,
			top = table.freeze({ r = 245, g = 245, b = 245 }),
			bottom = table.freeze({ r = 178, g = 34, b = 34 }),
			accent = table.freeze({ r = 200, g = 40, b = 40 }),
		}),
		table.freeze({
			id = "olahraga",
			label = "Seragam Olahraga",
			price = 25,
			top = table.freeze({ r = 34, g = 139, b = 200 }),
			bottom = table.freeze({ r = 30, g = 46, b = 78 }),
			accent = table.freeze({ r = 245, g = 196, b = 48 }),
		}),
		table.freeze({
			id = "batik_bantul",
			label = "Seragam Batik Bantul",
			price = 40,
			top = table.freeze({ r = 122, g = 74, b = 44 }),
			bottom = table.freeze({ r = 178, g = 34, b = 34 }),
			accent = table.freeze({ r = 218, g = 165, b = 72 }),
		}),
		table.freeze({
			id = "pramuka",
			label = "Seragam Pramuka",
			price = 50,
			top = table.freeze({ r = 206, g = 168, b = 114 }),
			bottom = table.freeze({ r = 92, g = 58, b = 33 }),
			accent = table.freeze({ r = 196, g = 32, b = 32 }),
		}),
	}) :: { UniformDef },

	SEMESTERS = table.freeze({ 1, 2 }),

	EXAM_TYPES = table.freeze({
		{ code = "sts", label = "UTS / STS" },
		{ code = "sas", label = "UAS / SAS" },
		{ code = "aspd_tka", label = "Try Out / TKA / TKAD (ASPD)", onlyGrade = 6 },
	}) :: { ExamTypeDef },

	SUBJECTS = table.freeze({
		{ code = "matematika", label = "Matematika" },
		{ code = "bahasa_indonesia", label = "Bahasa Indonesia" },
		{ code = "ipas", label = "IPAS", note = "Kelas 1-2 pengenalan sekitar/tematik" },
		{ code = "pendidikan_pancasila", label = "Pendidikan Pancasila" },
		{ code = "bahasa_inggris", label = "Bahasa Inggris" },
		{ code = "bahasa_jawa", label = "Bahasa Jawa", note = "Muatan Lokal DIY/Bantul" },
		{ code = "pai", label = "PAI", note = "Pendidikan Agama Islam" },
		{ code = "sbdp", label = "SBdP / Seni Budaya" },
		{ code = "pjok", label = "PJOK / Penjas" },
	}) :: { SubjectDef },

	QUICK_MODE = table.freeze({
		questionCount = 10,
		durationMinutesByGrade = table.freeze({
			[1] = 10,
			[2] = 10,
			[3] = 10,
			[4] = 12,
			[5] = 12,
			[6] = 12,
		}),
	}),

	REAL_MODE_DEFAULTS = table.freeze({
		minQuestionCount = 25,
		aspdQuestionCount = 35,
	}),

	PRACTICE_MODE = table.freeze({
		questionCount = 10,
		unlimitedTime = true,
	}),

	ROOM_GRADE_MAP = table.freeze({
		kelas_1 = 1,
		kelas_2 = 2,
		kelas_3 = 3,
		kelas_4 = 4,
		kelas_5 = 5,
		kelas_6 = 6,
	}),

	DEFAULT_PREFERENCES = table.freeze({
		audioVolume = 0.7,
		textScale = 1.0,
	}) :: Types.PlayerPreferences,

	ACHIEVEMENTS = table.freeze({
		{
			id = "first_exam",
			title = "Ujian Pertama",
			description = "Menyelesaikan simulasi ujian pertama di SD Negeri Cimpon.",
		},
		{
			id = "perfect_score",
			title = "Nilai Sempurna",
			description = "Meraih skor 100 pada sebuah paket ujian.",
		},
		{
			id = "grade_1_master",
			title = "Juara Kelas 1",
			description = "Meraih skor minimal 80 pada ujian Kelas 1.",
		},
		{
			id = "grade_2_master",
			title = "Juara Kelas 2",
			description = "Meraih skor minimal 80 pada ujian Kelas 2.",
		},
		{
			id = "grade_3_master",
			title = "Juara Kelas 3",
			description = "Meraih skor minimal 80 pada ujian Kelas 3.",
		},
		{
			id = "grade_4_master",
			title = "Juara Kelas 4",
			description = "Meraih skor minimal 80 pada ujian Kelas 4.",
		},
		{
			id = "grade_5_master",
			title = "Juara Kelas 5",
			description = "Meraih skor minimal 80 pada ujian Kelas 5.",
		},
		{
			id = "grade_6_master",
			title = "Juara Kelas 6",
			description = "Meraih skor minimal 80 pada ujian Kelas 6.",
		},
		{
			id = "aspd_fighter",
			title = "Pejuang ASPD",
			description = "Menyelesaikan Try Out / TKA / TKAD (ASPD) Kelas 6.",
		},
	}) :: { Types.AchievementDef },

	-- Explicitly keep cross-server APIs and live Robux disabled in Batch v4.
	CROSS_SERVER_APIS_ENABLED = false,
	LIVE_ROBUX_ENABLED = false,

	XP_LEVEL_CONFIG = table.freeze({
		maxLevel = 50,
		baseXp = 100,
		stepXp = 35,
		examBaseXp = 40,
		duelWinXp = 50,
		duelLoseXp = 15,
		tournamentJoinXp = 30,
		tournamentWinXp = 120,
		questDailyXp = 35,
		questWeeklyXp = 100,
		questStoryXp = 150,
	}),

	LOGIN_STREAK_REWARDS = table.freeze({
		table.freeze({ day = 1, coins = 10, stars = 0, xp = 20 }),
		table.freeze({ day = 2, coins = 15, stars = 0, xp = 30 }),
		table.freeze({ day = 3, coins = 20, stars = 1, xp = 40 }),
		table.freeze({ day = 4, coins = 25, stars = 1, xp = 50 }),
		table.freeze({ day = 5, coins = 35, stars = 1, xp = 65 }),
		table.freeze({ day = 6, coins = 45, stars = 2, xp = 80 }),
		table.freeze({ day = 7, coins = 75, stars = 3, xp = 120 }),
	}) :: { LoginStreakRewardDef },

	STUDENT_TITLES = table.freeze({
		table.freeze({
			id = "siswa_baru",
			label = "Siswa Baru",
			description = "Gelar awal bagi setiap pelajar SD Negeri Cimpon.",
		}),
		table.freeze({
			id = "juara_kelas",
			label = "Juara Kelas",
			description = "Meraih skor tinggi pada simulasi ujian kelas.",
		}),
		table.freeze({
			id = "penjelajah_cimpon",
			label = "Penjelajah Cimpon",
			description = "Menjelajahi berbagai sudut sekolah dan dusun Cimpon.",
		}),
		table.freeze({
			id = "bintang_literasi",
			label = "Bintang Literasi",
			description = "Tekun membaca dan belajar di Perpustakaan.",
		}),
		table.freeze({
			id = "duelist_cilik",
			label = "Duelist Cilik",
			description = "Berani menguji ketangkasan di mode Duel Kuis.",
		}),
		table.freeze({
			id = "penjaga_dusun_cimpon",
			label = "Penjaga Dusun Cimpon",
			description = "Menuntaskan misi cerita dan menjaga lingkungan sekolah.",
		}),
		table.freeze({
			id = "detektif_dusun_cimpon",
			label = "Detektif Dusun Cimpon",
			description = "Menemukan dan menyelesaikan misi rahasia di Dusun Cimpon.",
		}),
	}) :: { StudentTitleDef },

	COSMETIC_CATALOG = table.freeze({
		table.freeze({
			id = "bag_kanvas_cimpon",
			label = "Tas Kanvas Cimpon",
			category = "bag",
			coinPrice = 0,
			starPrice = 0,
			color = table.freeze({ r = 56, g = 104, b = 78 }),
			accent = table.freeze({ r = 232, g = 224, b = 202 }),
			placeholder = EMPTY_MONETIZATION_PLACEHOLDER,
		}),
		table.freeze({
			id = "bag_ransel_merah",
			label = "Ransel Merah SD",
			category = "bag",
			coinPrice = 35,
			starPrice = 0,
			color = table.freeze({ r = 186, g = 38, b = 42 }),
			accent = table.freeze({ r = 246, g = 246, b = 244 }),
			placeholder = EMPTY_MONETIZATION_PLACEHOLDER,
		}),
		table.freeze({
			id = "bag_batik_parang",
			label = "Tas Batik Parang",
			category = "bag",
			coinPrice = 60,
			starPrice = 2,
			color = table.freeze({ r = 122, g = 74, b = 44 }),
			accent = table.freeze({ r = 218, g = 165, b = 72 }),
			placeholder = EMPTY_MONETIZATION_PLACEHOLDER,
		}),
		table.freeze({
			id = "shoes_hitam_sekolah",
			label = "Sepatu Hitam Sekolah",
			category = "shoes",
			coinPrice = 0,
			starPrice = 0,
			color = table.freeze({ r = 38, g = 40, b = 44 }),
			accent = table.freeze({ r = 232, g = 234, b = 238 }),
			placeholder = EMPTY_MONETIZATION_PLACEHOLDER,
		}),
		table.freeze({
			id = "shoes_sneakers_putih",
			label = "Sneakers Putih Sport",
			category = "shoes",
			coinPrice = 40,
			starPrice = 0,
			color = table.freeze({ r = 244, g = 246, b = 248 }),
			accent = table.freeze({ r = 37, g = 99, b = 235 }),
			placeholder = EMPTY_MONETIZATION_PLACEHOLDER,
		}),
		table.freeze({
			id = "shoes_merah_bintang",
			label = "Sepatu Bintang Merah",
			category = "shoes",
			coinPrice = 55,
			starPrice = 2,
			color = table.freeze({ r = 196, g = 44, b = 44 }),
			accent = table.freeze({ r = 245, g = 196, b = 48 }),
			placeholder = EMPTY_MONETIZATION_PLACEHOLDER,
		}),
		table.freeze({
			id = "hat_topi_merah_putih",
			label = "Topi Merah Putih",
			category = "hat",
			coinPrice = 20,
			starPrice = 0,
			color = table.freeze({ r = 186, g = 34, b = 38 }),
			accent = table.freeze({ r = 246, g = 246, b = 246 }),
			placeholder = EMPTY_MONETIZATION_PLACEHOLDER,
		}),
		table.freeze({
			id = "hat_baret_pramuka",
			label = "Baret Pramuka",
			category = "hat",
			coinPrice = 45,
			starPrice = 1,
			color = table.freeze({ r = 104, g = 66, b = 38 }),
			accent = table.freeze({ r = 228, g = 182, b = 62 }),
			placeholder = EMPTY_MONETIZATION_PLACEHOLDER,
		}),
		table.freeze({
			id = "hat_caping_bantul",
			label = "Caping Petani Bantul",
			category = "hat",
			coinPrice = 50,
			starPrice = 2,
			color = table.freeze({ r = 198, g = 166, b = 104 }),
			accent = table.freeze({ r = 98, g = 68, b = 42 }),
			placeholder = EMPTY_MONETIZATION_PLACEHOLDER,
		}),
		table.freeze({
			id = "theme_cimpon_klasik",
			label = "Tema Cimpon Klasik",
			category = "theme",
			coinPrice = 0,
			starPrice = 0,
			color = table.freeze({ r = 13, g = 148, b = 136 }),
			accent = table.freeze({ r = 252, g = 249, b = 242 }),
			placeholder = EMPTY_MONETIZATION_PLACEHOLDER,
		}),
		table.freeze({
			id = "theme_indigo_prestasi",
			label = "Tema Indigo Prestasi",
			category = "theme",
			coinPrice = 45,
			starPrice = 1,
			color = table.freeze({ r = 67, g = 56, b = 202 }),
			accent = table.freeze({ r = 45, g = 212, b = 191 }),
			placeholder = EMPTY_MONETIZATION_PLACEHOLDER,
		}),
		table.freeze({
			id = "theme_emas_juara",
			label = "Tema Emas Juara",
			category = "theme",
			coinPrice = 80,
			starPrice = 3,
			color = table.freeze({ r = 234, g = 179, b = 8 }),
			accent = table.freeze({ r = 30, g = 41, b = 59 }),
			placeholder = EMPTY_MONETIZATION_PLACEHOLDER,
		}),
		table.freeze({
			id = "trail_bintang_emas",
			label = "Jejak Bintang Emas",
			category = "trail",
			coinPrice = 50,
			starPrice = 2,
			color = table.freeze({ r = 245, g = 196, b = 48 }),
			accent = table.freeze({ r = 254, g = 240, b = 138 }),
			placeholder = EMPTY_MONETIZATION_PLACEHOLDER,
		}),
		table.freeze({
			id = "trail_daun_sawah",
			label = "Jejak Daun Sawah",
			category = "trail",
			coinPrice = 45,
			starPrice = 1,
			color = table.freeze({ r = 74, g = 178, b = 84 }),
			accent = table.freeze({ r = 186, g = 230, b = 128 }),
			placeholder = EMPTY_MONETIZATION_PLACEHOLDER,
		}),
		table.freeze({
			id = "trail_pelangi_ceria",
			label = "Jejak Pelangi Ceria",
			category = "trail",
			coinPrice = 75,
			starPrice = 3,
			color = table.freeze({ r = 14, g = 165, b = 233 }),
			accent = table.freeze({ r = 244, g = 114, b = 182 }),
			placeholder = EMPTY_MONETIZATION_PLACEHOLDER,
		}),
	}) :: { CosmeticItemDef },

	MONETIZATION_PLACEHOLDERS = table.freeze({
		enabled = false,
		vipGamePassId = 0,
		starterPackDevProductId = 0,
		doubleXpGamePassId = 0,
	}),

	DUEL_CONFIG = table.freeze({
		totalRounds = 5,
		roundSeconds = 15,
		countdownSeconds = 3,
		inviteTimeoutSeconds = 20,
		inviteCooldownSeconds = 5,
		suddenDeathMaxRounds = 3,
		winCoins = 25,
		loseCoins = 8,
		winStars = 1,
	}),

	TOURNAMENT_CONFIG = table.freeze({
		totalRounds = 6,
		roundSeconds = 12,
		lobbySeconds = 15,
		minPlayers = 1,
		maxPlayers = 20,
		firstPlaceCoins = 60,
		secondPlaceCoins = 35,
		thirdPlaceCoins = 20,
		joinCoins = 10,
		firstPlaceStars = 3,
	}),

	-- Batch v5: Admin allowlist, living NPCs, weather, fishing, gotong royong, clubs, minigames.
	ADMIN_USER_IDS = table.freeze({}) :: { number },
	NPC_LIFE_V5_ENABLED = true,
	MAX_ACTIVE_NPC_RIGS = 18,
	NPC_LOD_SPAWN_RADIUS_M = 52,
	NPC_LOD_DESPAWN_RADIUS_M = 64,
	NPC_SIM_TICK_SEC = 0.75,

	WEATHER_CONFIG = table.freeze({
		cycle = table.freeze({
			"cerah",
			"berawan",
			"gerimis",
			"hujan_ringan",
			"pelangi",
		}) :: { Types.WeatherId },
		phaseDurationSec = 75,
		stateDurations = table.freeze({
			cerah = 90,
			berawan = 65,
			gerimis = 60,
			hujan_ringan = 75,
			pelangi = 45,
		}),
		states = table.freeze({
			cerah = table.freeze({
				label = "Cerah",
				isRaining = false,
				brightnessDelta = 0.0,
				fogEndFactor = 1.0,
				fishingRareBonus = 0.0,
			}),
			berawan = table.freeze({
				label = "Berawan",
				isRaining = false,
				brightnessDelta = -0.35,
				fogEndFactor = 0.85,
				fishingRareBonus = 0.05,
			}),
			gerimis = table.freeze({
				label = "Gerimis",
				isRaining = true,
				brightnessDelta = -0.65,
				fogEndFactor = 0.65,
				fishingRareBonus = 0.15,
			}),
			hujan_ringan = table.freeze({
				label = "Hujan Ringan",
				isRaining = true,
				brightnessDelta = -0.95,
				fogEndFactor = 0.5,
				fishingRareBonus = 0.25,
			}),
			pelangi = table.freeze({
				label = "Pelangi",
				isRaining = false,
				brightnessDelta = 0.2,
				fogEndFactor = 1.05,
				fishingRareBonus = 0.18,
			}),
		}) :: { [Types.WeatherId]: WeatherStateConfig },
	}),

	FISHING_CONFIG = table.freeze({
		spotCenterM = table.freeze({ x = 98.0, y = 0.37, z = 106.5 }),
		biteWaitMinSec = 2.5,
		biteWaitMaxSec = 6.0,
		biteWindowSec = 3.0,
		maxBagTotal = 100,
		rods = table.freeze({
			table.freeze({
				id = "joran_bambu",
				name = "Joran Bambu",
				tier = 1,
				coinPrice = 0,
				biteSpeedMult = 1.0,
				rareBonus = 0.0,
			}),
			table.freeze({
				id = "joran_fiberglass",
				name = "Joran Fiberglass",
				tier = 2,
				coinPrice = 180,
				biteSpeedMult = 1.25,
				rareBonus = 0.12,
			}),
			table.freeze({
				id = "joran_karbon",
				name = "Joran Karbon",
				tier = 3,
				coinPrice = 450,
				biteSpeedMult = 1.55,
				rareBonus = 0.25,
			}),
		}) :: { Types.FishingRodDef },
		species = table.freeze({
			table.freeze({
				id = "wader",
				name = "Wader Kali",
				rarity = "common",
				coinValue = 6,
				xpValue = 8,
				minRodTier = 1,
				rainBoost = false,
			}),
			table.freeze({
				id = "lele",
				name = "Lele Lokal",
				rarity = "common",
				coinValue = 8,
				xpValue = 10,
				minRodTier = 1,
				rainBoost = true,
			}),
			table.freeze({
				id = "nila",
				name = "Nila Hitam",
				rarity = "common",
				coinValue = 9,
				xpValue = 10,
				minRodTier = 1,
				rainBoost = false,
			}),
			table.freeze({
				id = "mujaer",
				name = "Mujaer Bantul",
				rarity = "common",
				coinValue = 8,
				xpValue = 9,
				minRodTier = 1,
				rainBoost = false,
			}),
			table.freeze({
				id = "tawes",
				name = "Tawes Opak",
				rarity = "uncommon",
				coinValue = 14,
				xpValue = 15,
				minRodTier = 1,
				rainBoost = false,
			}),
			table.freeze({
				id = "bader",
				name = "Bader Putih",
				rarity = "uncommon",
				coinValue = 15,
				xpValue = 16,
				minRodTier = 1,
				rainBoost = true,
			}),
			table.freeze({
				id = "gurame",
				name = "Gurame Padang",
				rarity = "uncommon",
				coinValue = 18,
				xpValue = 18,
				minRodTier = 2,
				rainBoost = false,
			}),
			table.freeze({
				id = "gabus",
				name = "Gabus Kutuk",
				rarity = "rare",
				coinValue = 28,
				xpValue = 26,
				minRodTier = 2,
				rainBoost = true,
			}),
			table.freeze({
				id = "patin",
				name = "Patin Sungai",
				rarity = "rare",
				coinValue = 30,
				xpValue = 28,
				minRodTier = 2,
				rainBoost = false,
			}),
			table.freeze({
				id = "sidat",
				name = "Sidat Progo",
				rarity = "rare",
				coinValue = 36,
				xpValue = 34,
				minRodTier = 2,
				rainBoost = true,
			}),
			table.freeze({
				id = "koi_merapi",
				name = "Koi Merapi",
				rarity = "legendary",
				coinValue = 60,
				xpValue = 55,
				minRodTier = 3,
				rainBoost = true,
			}),
			table.freeze({
				id = "mas_kencana",
				name = "Mas Kencana",
				rarity = "legendary",
				coinValue = 75,
				xpValue = 70,
				minRodTier = 3,
				rainBoost = true,
			}),
		}) :: { Types.FishingSpeciesDef },
	}),

	GOTONG_ROYONG_CONFIG = table.freeze({
		maxActiveProps = 12,
		goalActions = 18,
		durationSec = 180,
		cooldownSec = 300,
		rewardCoins = 25,
		rewardStars = 2,
		rewardXp = 40,
		rewardClubPoints = 15,
	}),

	CLUB_CONFIG = table.freeze({
		switchCooldownSec = 300,
		weeklyStorePrefix = "CLUB_",
		ranks = table.freeze({
			pengurusPoints = 100,
			kaptenPoints = 350,
		}),
		clubs = table.freeze({
			table.freeze({
				id = "pramuka",
				name = "Ekskul Pramuka",
				shortLabel = "Pramuka",
				mentorNpcId = "pembina_pramuka",
				description = "Latihan kemandirian, sandi, dan kepedulian dusun.",
				pinId = "pin_pramuka",
			}),
			table.freeze({
				id = "sains_mipa",
				name = "Klub Sains & MIPA",
				shortLabel = "Sains MIPA",
				mentorNpcId = "guru_kelas",
				description = "Eksperimen sederhana, hitungan cepat, dan logika.",
				pinId = "pin_sains_mipa",
			}),
			table.freeze({
				id = "seni_karawitan",
				name = "Seni & Karawitan",
				shortLabel = "Karawitan",
				mentorNpcId = "petugas_perpus",
				description = "Pelestarian aksara Jawa, tembang, dan budaya DIY.",
				pinId = "pin_seni_karawitan",
			}),
			table.freeze({
				id = "olahraga",
				name = "Klub Olahraga",
				shortLabel = "Olahraga",
				mentorNpcId = "guru_olahraga",
				description = "Ketangkasan fisik, sportivitas, dan kebugaran.",
				pinId = "pin_olahraga",
			}),
		}) :: { Types.ClubDef },
	}),

	MINIGAME_CONFIG = table.freeze({
		questionsPerSession = 5,
		dailyRewardCapPerGame = 6,
		sessionCooldownSec = 8,
		coinPerCorrect = 4,
		xpPerCorrect = 6,
		clubPointsPerFinish = 8,
		comboBonusCap = 10,
		games = table.freeze({
			table.freeze({
				id = "aksara_jawa",
				name = "Tebak Aksara Jawa",
				shortLabel = "Aksara Jawa",
				description = "Latihan membaca dan mencocokkan aksara Jawa dasar.",
			}),
			table.freeze({
				id = "math_sprint",
				name = "Math Sprint",
				shortLabel = "Math Sprint",
				description = "Hitung cepat penjumlahan, perkalian, dan pecahan.",
			}),
			table.freeze({
				id = "ipas_chain",
				name = "Rantai IPAS",
				shortLabel = "Rantai IPAS",
				description = "Uji konsep alam, energi, dan ekosistem sekitar DIY.",
			}),
			table.freeze({
				id = "bind_spell",
				name = "Ejaan Bahasa",
				shortLabel = "Ejaan Bahasa",
				description = "Pilih ejaan baku dan kosakata Bahasa Indonesia.",
			}),
		}) :: { MiniGameDef },
	}),

	SECRET_MISSION_CONFIG = table.freeze({
		totalMissions = 12,
		maxCluesActive = 12,
		badgeId = "pemburu_rahasia",
		title = "Detektif Dusun Cimpon",
	}),
}

return table.freeze(Config)
