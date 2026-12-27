--!strict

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

local Config = {
	GAME_TITLE = "Simulasi Ujian SD (Bantul, DIY)",
	MIN_GRADE = 1,
	MAX_GRADE = 6,
	STUDS_PER_METER = 3.57,

	SEMESTERS = { 1, 2 },

	EXAM_TYPES = {
		{ code = "sts", label = "UTS / STS" },
		{ code = "sas", label = "UAS / SAS" },
		{ code = "aspd_tka", label = "Try Out / ASPD / TKA Daerah", onlyGrade = 6 },
	} :: { ExamTypeDef },

	SUBJECTS = {
		{ code = "matematika", label = "Matematika" },
		{ code = "bahasa_indonesia", label = "Bahasa Indonesia" },
		{ code = "ipas", label = "IPAS", note = "Kelas 1-2 pengenalan sekitar/tematik" },
		{ code = "pendidikan_pancasila", label = "Pendidikan Pancasila" },
		{ code = "bahasa_inggris", label = "Bahasa Inggris" },
		{ code = "bahasa_jawa", label = "Bahasa Jawa", note = "Muatan Lokal DIY/Bantul" },
		{ code = "pai", label = "PAI", note = "Pendidikan Agama Islam" },
		{ code = "sbdp", label = "SBdP / Seni Budaya" },
		{ code = "pjok", label = "PJOK / Penjas" },
	} :: { SubjectDef },

	QUICK_MODE = {
		questionCount = 10,
		durationMinutesByGrade = {
			[1] = 10,
			[2] = 10,
			[3] = 10,
			[4] = 12,
			[5] = 12,
			[6] = 12,
		},
	},
}

return table.freeze(Config)
