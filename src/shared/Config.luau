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
}

return table.freeze(Config)
