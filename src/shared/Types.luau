--!strict

export type ExamMode = "quick" | "real" | "practice" | "quick_5"
export type ExamType = "sts" | "sas" | "aspd_tka"

export type ExamRequest = {
	grade: number,
	semester: number,
	subject: string,
	examType: ExamType,
	mode: ExamMode,
}

export type ClientQuestion = {
	id: string,
	question: string,
	options: { string },
	topic: string?,
	difficulty: string?,
	imageUrl: string?,
	imageRef: string?,
	imageAlt: string?,
}

export type ServerQuestion = {
	id: string,
	question: string,
	options: { string },
	correct_index: number,
	explanation: string,
	topic: string?,
	difficulty: string?,
	imageUrl: string?,
	imageRef: string?,
	imageAlt: string?,
}

export type QuestionPack = {
	packId: string,
	grade: number,
	semester: number,
	subject: string,
	examType: ExamType,
	title: string,
	durationMinutes: number,
	questions: { ServerQuestion },
}

export type ExamCatalogEntry = {
	packId: string,
	grade: number,
	semester: number,
	subject: string,
	subjectLabel: string,
	examType: ExamType,
	examTypeLabel: string,
	title: string,
	questionCount: number,
	durationMinutes: number,
	quickQuestionCount: number,
	quickDurationMinutes: number,
}

export type ExamSessionPayload = {
	sessionId: string,
	packId: string,
	title: string,
	grade: number,
	semester: number,
	subject: string,
	examType: ExamType,
	mode: ExamMode,
	startedAt: number,
	endsAt: number,
	durationSeconds: number,
	questions: { ClientQuestion },
}

export type ExamReviewItem = {
	questionId: string,
	question: string,
	options: { string },
	selectedIndex: number?,
	correctIndex: number,
	isCorrect: boolean,
	explanation: string,
}

export type ExamResultPayload = {
	sessionId: string,
	packId: string,
	title: string,
	grade: number,
	semester: number,
	subject: string,
	examType: ExamType,
	mode: ExamMode,
	score: number,
	correctCount: number,
	totalCount: number,
	elapsedSeconds: number,
	submittedAt: number,
	passed: boolean,
	timedOut: boolean?,
	isNewBest: boolean,
	unlockedAchievements: { string },
	review: { ExamReviewItem },
}

export type BestScoreEntry = {
	packId: string,
	grade: number,
	semester: number,
	subject: string,
	examType: ExamType,
	mode: ExamMode,
	score: number,
	correctCount: number,
	totalCount: number,
	achievedAt: number,
}

export type PlayerPreferences = {
	audioVolume: number,
	textScale: number,
}

export type PlayerSaveData = {
	version: number,
	totalExams: number,
	bestScores: { [string]: BestScoreEntry },
	achievements: { [string]: boolean },
	preferences: PlayerPreferences,
	lastExamAt: number?,
}

export type AchievementDef = {
	id: string,
	title: string,
	description: string,
}

export type TopicStat = {
	topic: string,
	correct: number,
	total: number,
	accuracy: number,
}

export type LeaderboardEntry = {
	userId: number,
	displayName: string,
	grade: number,
	bestScore: number,
	updatedAt: number,
}

export type DenahZone = {
	id: string,
	name: string,
	zoneType: string,
	grade: number?,
	floorLevel: number?,
	position: { x: number, y: number, z: number },
	size: { x: number, y: number, z: number },
	rotationDeg: number?,
	note: string?,
}

export type DailyChallengeState = {
	dayKey: string,
	completedToday: boolean,
	streak: number,
	bestScore: number,
	lastScore: number?,
}

export type LandmarkVisit = {
	id: string,
	label: string,
	visitedAt: number,
}

export type BadgeProgress = {
	id: string,
	title: string,
	description: string,
	unlocked: boolean,
	progress: number,
	target: number,
}

export type MinimapPin = {
	id: string,
	label: string,
	xM: number,
	zM: number,
	colorHex: string,
	kind: string,
}

export type ScheduleSlotId =
	"upacara"
	| "pelajaran_1"
	| "istirahat"
	| "olahraga"
	| "shalat_dzuhur"
	| "pramuka"

export type CourtyardOwner = "none" | "upacara" | "olahraga" | "pramuka"

export type ScheduleSlotDef = {
	id: ScheduleSlotId,
	label: string,
	startHour: number,
	endHour: number,
	courtyardOwner: CourtyardOwner,
	description: string,
}

export type ScheduleState = {
	slotId: ScheduleSlotId,
	slotLabel: string,
	courtyardOwner: CourtyardOwner,
	clockHour: number,
	clockText: string,
	slotProgress: number,
	dayNumber: number,
}

export type UniformId = "merah_putih" | "pramuka" | "batik_bantul" | "olahraga"

export type CanteenItemDef = {
	id: string,
	label: string,
	price: number,
	description: string,
	energyBoost: number,
}

export type UniformDef = {
	id: UniformId,
	label: string,
	price: number,
	topColor: { number },
	bottomColor: { number },
	accentColor: { number },
}

export type EconomyProfile = {
	coins: number,
	disciplineStars: number,
	ownedUniforms: { [string]: boolean },
	equippedUniform: UniformId,
	snacksBought: number,
}

export type ActivityRewardResult = {
	ok: boolean,
	message: string,
	coinsAdded: number,
	starsAdded: number,
	totalCoins: number,
	totalStars: number,
}

local Types = {}

return table.freeze(Types)
