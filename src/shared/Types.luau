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

local Types = {}

return table.freeze(Types)
