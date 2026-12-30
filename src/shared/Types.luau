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

export type MonetizationPlaceholder = {
	gamePassId: number,
	devProductId: number,
	futureRobuxPrice: number,
}

export type CosmeticCategory = "bag" | "shoes" | "hat" | "theme" | "trail"

export type CosmeticItem = {
	id: string,
	label: string,
	category: CosmeticCategory,
	priceCoins: number,
	priceStars: number,
	colorHex: string,
	description: string,
	placeholder: MonetizationPlaceholder?,
}

export type ProfileV2 = {
	schemaVersion: number,
	xp: number,
	level: number,
	title: string,
	loginStreak: number,
	lastLoginDay: string,
	ownedCosmetics: { [string]: boolean },
	equippedCosmetics: { [string]: string },
	duelWins: number,
	duelLosses: number,
	duelStreak: number,
	tournamentWins: number,
	totalTournaments: number,
	unlockedTitles: { [string]: boolean },
	trophyIds: { string },
	lockerTheme: string,
	lockerDecor: { [string]: string },
	uniformPresets: { [string]: { uniformId: string, cosmetics: { [string]: string } } },
	storyChapter: number,
	completedQuests: { [string]: boolean },
	updatedAt: number,
}

export type DuelStatus = "idle" | "invited" | "countdown" | "playing" | "sudden_death" | "finished"

export type DuelQuestionClient = {
	index: number,
	prompt: string,
	options: { string },
	topic: string,
	grade: number,
	subject: string,
	difficulty: string,
	timeLimitSeconds: number,
}

export type DuelPlayerState = {
	userId: number,
	displayName: string,
	score: number,
	answeredCount: number,
	streak: number,
	connected: boolean,
}

export type DuelMatch = {
	matchId: string,
	status: DuelStatus,
	grade: number,
	subject: string,
	roundIndex: number,
	totalRounds: number,
	players: { DuelPlayerState },
	currentQuestion: DuelQuestionClient?,
	roundEndsAt: number,
	winnerUserId: number?,
	isSuddenDeath: boolean,
}

export type TournamentStatus = "idle" | "lobby" | "countdown" | "playing" | "finished"

export type TournamentStanding = {
	userId: number,
	displayName: string,
	score: number,
	correctCount: number,
	rank: number,
}

export type TournamentState = {
	tournamentId: string,
	status: TournamentStatus,
	grade: number,
	subject: string,
	roundIndex: number,
	totalRounds: number,
	standings: { TournamentStanding },
	participantCount: number,
	currentQuestion: DuelQuestionClient?,
	roundEndsAt: number,
	nextStartAt: number,
}

export type WeeklyRankEntry = {
	userId: number,
	displayName: string,
	weekKey: string,
	points: number,
	rank: number,
	updatedAt: number,
}

export type QuestKind = "daily" | "weekly" | "story"

export type QuestEventType =
	"exam_done"
	| "book_read"
	| "canteen_buy"
	| "worship"
	| "scout"
	| "sport"
	| "duel_win"
	| "tournament_join"
	| "npc_talk"
	| "landmark_visit"
	| "upacara"
	| "adaptive_done"
	| "fish_catch"
	| "farm_harvest"
	| "koperasi_buy"
	| "kitchen_cook"
	| "delivery_complete"
	| "playground_play"
	| "mail_sent"
	| "newspaper_read"
	| "drama_help"
	| "npc_gift"

export type QuestReward = {
	coins: number,
	stars: number,
	xp: number,
	badgeId: string?,
	titleId: string?,
}

export type QuestDef = {
	id: string,
	title: string,
	description: string,
	kind: QuestKind,
	eventType: QuestEventType,
	target: number,
	targetFilter: string?,
	chapter: number?,
	prerequisiteIds: { string }?,
	reward: QuestReward,
}

export type QuestState = {
	questId: string,
	progress: number,
	target: number,
	completed: boolean,
	claimed: boolean,
}

export type DialogChoice = {
	id: string,
	text: string,
	nextNodeId: string?,
	action: string?,
	actionArg: string?,
	requireQuestId: string?,
	requireUniformId: string?,
	requireMinLevel: number?,
}

export type DialogNode = {
	id: string,
	npcId: string,
	speaker: string,
	text: string,
	javaGreeting: string?,
	choices: { DialogChoice },
}

export type LockerConfig = {
	slotIndex: number,
	ownerUserId: number?,
	ownerName: string,
	theme: string,
	decor: { [string]: string },
	trophyIds: { string },
	equippedUniform: string,
	equippedCosmetics: { [string]: string },
}

export type QuestionDifficulty = "easy" | "medium" | "hard"

export type AdaptiveTopicStats = {
	key: string,
	grade: number,
	subject: string,
	topic: string,
	difficulty: QuestionDifficulty,
	correct: number,
	total: number,
	accuracy: number,
	lastSeenAt: number,
}

export type WeatherId = "cerah" | "berawan" | "gerimis" | "hujan_ringan" | "pelangi"

export type WeatherState = {
	id: WeatherId,
	label: string,
	isRaining: boolean,
	startedAt: number,
	endsAt: number,
	fishingRareBonus: number,
	cycleIndex: number,
}

export type NpcRoutineSlot = {
	startHour: number,
	endHour: number,
	activity: string,
	nodeId: string,
	escortTargetId: string?,
	dialogTag: string?,
}

export type NpcFamilyDef = {
	id: string,
	surname: string,
	homeNode: string,
	memberIds: { string },
	summary: string,
}

export type NpcLifeDef = {
	id: string,
	name: string,
	familyId: string,
	relation: string,
	role: string,
	homeNode: string,
	rainOverrideNode: string,
	walkSpeed: number,
	escortTargetId: string?,
	schedule: { NpcRoutineSlot },
	shirtColor: string?,
	pantsColor: string?,
	skinColor: string?,
	isChild: boolean?,
}

export type NpcRuntimeSnapshot = {
	id: string,
	name: string,
	familyId: string,
	relation: string,
	role: string,
	activity: string,
	currentNode: string,
	targetNode: string,
	isSheltering: boolean,
	isRigActive: boolean,
	escortTargetId: string?,
}

export type SecretMissionStatus = "undiscovered" | "active" | "completed" | "claimed"

export type SecretMissionTriggerType =
	"dialog_choice"
	| "clue_inspect"
	| "weather_talk"
	| "time_talk"
	| "newspaper_clue"
	| "affinity_talk"
	| "cook_gift"

export type SecretMissionDef = {
	id: string,
	title: string,
	hint: string,
	description: string,
	triggerType: SecretMissionTriggerType,
	npcId: string?,
	nodeId: string?,
	requiredWeather: WeatherId?,
	requiredHourMin: number?,
	requiredHourMax: number?,
	clueId: string?,
	requiredAffinity: number?,
	recipeId: string?,
	rewardCoins: number,
	rewardStars: number,
	rewardXp: number,
	badgeId: string?,
}

-- Server omits title/description while status is "undiscovered"
export type SecretMissionState = {
	id: string,
	status: SecretMissionStatus,
	progress: number,
	target: number,
	discoveredAt: number?,
	completedAt: number?,
	title: string?,
	description: string?,
}

export type FishingRarity = "common" | "uncommon" | "rare" | "legendary"

export type FishingSpeciesDef = {
	id: string,
	name: string,
	rarity: FishingRarity,
	coinValue: number,
	xpValue: number,
	minRodTier: number,
	rainBoost: boolean,
}

export type FishingRodDef = {
	id: string,
	name: string,
	tier: number,
	coinPrice: number,
	biteSpeedMult: number,
	rareBonus: number,
}

export type FishingState = {
	rodTier: number,
	ownedRods: { string },
	totalCaught: number,
	fishBag: { [string]: number },
	bestSpeciesId: string?,
	activeCast: boolean,
	biteReadyInSec: number?,
	biteExpiresInSec: number?,
}

export type GotongRoyongState = {
	active: boolean,
	eventId: string,
	progress: number,
	goal: number,
	remainingProps: number,
	participants: number,
	playerContributed: number,
	endsAt: number,
}

export type ClubId = "pramuka" | "sains_mipa" | "seni_karawitan" | "olahraga"

export type ClubRankId = "anggota" | "pengurus" | "kapten"

export type ClubDef = {
	id: ClubId,
	name: string,
	shortLabel: string,
	mentorNpcId: string,
	description: string,
	pinId: string,
}

export type ClubState = {
	clubId: ClubId?,
	joinedAt: number,
	lastSwitchAt: number,
	totalPoints: number,
	weeklyPoints: number,
	rank: ClubRankId,
	unlockedPins: { string },
}

export type ClubRankEntry = {
	rank: number,
	userId: number,
	displayName: string,
	clubId: ClubId,
	points: number,
	weekId: string,
}

export type MiniGameId = "aksara_jawa" | "math_sprint" | "ipas_chain" | "bind_spell"

-- Sent to client without answer key
export type MiniGameQuestionClient = {
	id: string,
	gameId: MiniGameId,
	prompt: string,
	options: { string },
	grade: number,
	hint: string?,
}

export type MiniGameSessionState = {
	sessionId: string,
	gameId: MiniGameId,
	grade: number,
	questionIndex: number,
	totalQuestions: number,
	score: number,
	combo: number,
	startedAt: number,
}

export type MiniGameStatsEntry = {
	bestScore: number,
	plays: number,
	lastPlayedDay: string,
	rewardsToday: number,
}

export type ProfileV3 = {
	schemaVersion: number,
	xp: number,
	level: number,
	title: string,
	loginStreak: number,
	lastLoginDay: string,
	ownedCosmetics: { [string]: boolean },
	equippedCosmetics: { [string]: string },
	duelWins: number,
	duelLosses: number,
	duelStreak: number,
	tournamentWins: number,
	totalTournaments: number,
	unlockedTitles: { [string]: boolean },
	trophyIds: { string },
	lockerTheme: string,
	lockerDecor: { [string]: string },
	uniformPresets: { [string]: { uniformId: string, cosmetics: { [string]: string } } },
	storyChapter: number,
	completedQuests: { [string]: boolean },
	updatedAt: number,
	secretMissions: {
		[string]: {
			status: SecretMissionStatus,
			progress: number,
			discoveredAt: number?,
			completedAt: number?,
		},
	},
	fishing: {
		rodTier: number,
		ownedRods: { string },
		totalCaught: number,
		fishBag: { [string]: number },
		bestSpeciesId: string?,
	},
	club: {
		clubId: ClubId?,
		joinedAt: number,
		lastSwitchAt: number,
		totalPoints: number,
		weeklyPoints: number,
		weekId: string,
		rank: ClubRankId,
		unlockedPins: { string },
	},
	miniGames: { [string]: MiniGameStatsEntry },
	gotongRoyong: {
		totalActions: number,
		eventsCompleted: number,
	},
	npcAffinity: { [string]: number },
}

export type CropDef = {
	id: string,
	name: string,
	seedCost: number,
	sellValue: number,
	growSec: number,
	xpValue: number,
}

export type FarmPlotState = {
	index: number,
	cropId: string?,
	plantedAt: number?,
	watered: boolean,
	readyAt: number?,
	remainingSec: number?,
}

export type FarmState = {
	plots: { FarmPlotState },
	cropBag: { [string]: number },
	totalHarvested: number,
}

export type KoperasiItemDef = {
	id: string,
	name: string,
	coinPrice: number,
	xpBonus: number,
	coinBonus: number,
	category: string,
}

export type KoperasiState = {
	ownedIds: { string },
	equippedId: string?,
	xpBonus: number,
	coinBonus: number,
}

export type RecipeDef = {
	id: string,
	name: string,
	cropIngredients: { [string]: number },
	fishIngredients: { [string]: number },
	baseCoinCost: number,
	sellValue: number,
	xpValue: number,
	isWarm: boolean,
	speedBuff: number,
}

export type KitchenState = {
	dishBag: { [string]: number },
	totalCooked: number,
	activeBuffName: string?,
	buffRemainingSec: number,
}

export type DeliveryJob = {
	jobId: string,
	itemLabel: string,
	pickupNode: string,
	dropoffNode: string,
	recipientName: string,
	distanceM: number,
	rewardCoins: number,
	rewardXp: number,
	acceptedAt: number?,
	expiresAt: number?,
	minTravelSec: number,
}

export type DeliveryState = {
	activeJob: DeliveryJob?,
	completedCount: number,
	combo: number,
	cooldownRemainingSec: number,
}

export type PlaygroundGameState = {
	active: boolean,
	gameType: string,
	score: number,
	cooldownRemainingSec: number,
}

export type ProfileV4 = {
	schemaVersion: number,
	xp: number,
	level: number,
	title: string,
	loginStreak: number,
	lastLoginDay: string,
	ownedCosmetics: { [string]: boolean },
	equippedCosmetics: { [string]: string },
	duelWins: number,
	duelLosses: number,
	duelStreak: number,
	tournamentWins: number,
	totalTournaments: number,
	unlockedTitles: { [string]: boolean },
	trophyIds: { string },
	lockerTheme: string,
	lockerDecor: { [string]: string },
	uniformPresets: { [string]: { uniformId: string, cosmetics: { [string]: string } } },
	storyChapter: number,
	completedQuests: { [string]: boolean },
	updatedAt: number,
	secretMissions: {
		[string]: {
			status: SecretMissionStatus,
			progress: number,
			discoveredAt: number?,
			completedAt: number?,
		},
	},
	fishing: {
		rodTier: number,
		ownedRods: { string },
		totalCaught: number,
		fishBag: { [string]: number },
		bestSpeciesId: string?,
	},
	club: {
		clubId: ClubId?,
		joinedAt: number,
		lastSwitchAt: number,
		totalPoints: number,
		weeklyPoints: number,
		weekId: string,
		rank: ClubRankId,
		unlockedPins: { string },
	},
	miniGames: { [string]: MiniGameStatsEntry },
	gotongRoyong: {
		totalActions: number,
		eventsCompleted: number,
	},
	npcAffinity: { [string]: number },
	farm: {
		plots: {
			{
				cropId: string?,
				plantedAt: number?,
				watered: boolean,
				readyAt: number?,
			}
		},
		cropBag: { [string]: number },
		totalHarvested: number,
	},
	koperasi: {
		ownedIds: { string },
		equippedId: string?,
	},
	kitchen: {
		dishBag: { [string]: number },
		totalCooked: number,
	},
	delivery: {
		completedCount: number,
		combo: number,
		lastCompletedAt: number,
	},
}

export type NpcAffinityTier = "kenal" | "akrab" | "sahabat" | "keluarga"

export type NpcMemoryEntry = {
	affinity: number,
	tier: NpcAffinityTier,
	talkCount: number,
	lastTalkDay: number,
	lastTopic: string,
	lastGiftDay: number,
	giftsGiven: number,
	birthdayClaimedCycle: number,
}

export type NewspaperArticle = {
	id: string,
	category: string,
	headline: string,
	body: string,
	relatedNpcId: string?,
	secretClueId: string?,
}

export type NewspaperEdition = {
	dayNumber: number,
	editionTitle: string,
	weatherSummary: string,
	marketNote: string,
	articles: { NewspaperArticle },
	readToday: boolean,
	clueClaimedToday: boolean,
}

export type VillageDramaEvent = {
	active: boolean,
	scenarioId: string,
	title: string,
	description: string,
	nodeId: string,
	progress: number,
	goal: number,
	participants: number,
	playerContributed: number,
	endsAt: number,
}

export type MailMessage = {
	id: string,
	fromName: string,
	fromNpcId: string?,
	presetId: string,
	body: string,
	rewardCoins: number,
	rewardXp: number,
	sentAt: number,
	claimed: boolean,
}

export type ProfileV5 = {
	schemaVersion: number,
	xp: number,
	level: number,
	title: string,
	loginStreak: number,
	lastLoginDay: string,
	ownedCosmetics: { [string]: boolean },
	equippedCosmetics: { [string]: string },
	duelWins: number,
	duelLosses: number,
	duelStreak: number,
	tournamentWins: number,
	totalTournaments: number,
	unlockedTitles: { [string]: boolean },
	trophyIds: { string },
	lockerTheme: string,
	lockerDecor: { [string]: string },
	uniformPresets: { [string]: { uniformId: string, cosmetics: { [string]: string } } },
	storyChapter: number,
	completedQuests: { [string]: boolean },
	updatedAt: number,
	secretMissions: {
		[string]: {
			status: SecretMissionStatus,
			progress: number,
			discoveredAt: number?,
			completedAt: number?,
		},
	},
	fishing: {
		rodTier: number,
		ownedRods: { string },
		totalCaught: number,
		fishBag: { [string]: number },
		bestSpeciesId: string?,
	},
	club: {
		clubId: ClubId?,
		joinedAt: number,
		lastSwitchAt: number,
		totalPoints: number,
		weeklyPoints: number,
		weekId: string,
		rank: ClubRankId,
		unlockedPins: { string },
	},
	miniGames: { [string]: MiniGameStatsEntry },
	gotongRoyong: {
		totalActions: number,
		eventsCompleted: number,
	},
	npcAffinity: { [string]: number },
	farm: {
		plots: {
			{
				cropId: string?,
				plantedAt: number?,
				watered: boolean,
				readyAt: number?,
			}
		},
		cropBag: { [string]: number },
		totalHarvested: number,
	},
	koperasi: {
		ownedIds: { string },
		equippedId: string?,
	},
	kitchen: {
		dishBag: { [string]: number },
		totalCooked: number,
	},
	delivery: {
		completedCount: number,
		combo: number,
		lastCompletedAt: number,
	},
	npcMemory: { [string]: NpcMemoryEntry },
	newspaperReadDays: { [string]: boolean },
	newspaperClueDays: { [string]: boolean },
	dramaParticipation: {
		helpedCount: number,
		eventsCompleted: number,
	},
	mailInbox: { MailMessage },
	birthdayClaims: { [string]: number },
}

local Types = {}

return table.freeze(Types)
