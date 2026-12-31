--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"
local DEFAULT_WAIT_TIMEOUT = 15

local NAMES = table.freeze({
	GetExamCatalog = "GetExamCatalog",
	StartExam = "StartExam",
	SubmitExam = "SubmitExam",
	GetReport = "GetReport",
	SavePreferences = "SavePreferences",
	ExamNotice = "ExamNotice",
	PickupBook = "PickupBook",
	MarkBookRead = "MarkBookRead",
	ToggleBookmark = "ToggleBookmark",
	GetLibraryState = "GetLibraryState",
	SignGuestbook = "SignGuestbook",
	GetDailyChallenge = "GetDailyChallenge",
	RecordLandmarkVisit = "RecordLandmarkVisit",
	GetExplorationBadges = "GetExplorationBadges",
	GetSchoolSchedule = "GetSchoolSchedule",
	ScheduleChanged = "ScheduleChanged",
	GetEconomyProfile = "GetEconomyProfile",
	BuyCanteenItem = "BuyCanteenItem",
	EquipUniform = "EquipUniform",
	TriggerSchoolActivity = "TriggerSchoolActivity",
	-- Batch v4: Progression / Cosmetics (C->S RF)
	GetProfileV2 = "GetProfileV2",
	BuyCosmetic = "BuyCosmetic",
	EquipCosmetic = "EquipCosmetic",
	ClaimDailyLogin = "ClaimDailyLogin",
	-- Batch v4: Duel 1v1 (RF C->S, DuelStateChanged RE S->C)
	DuelInvite = "DuelInvite",
	DuelRespond = "DuelRespond",
	DuelJoinQueue = "DuelJoinQueue",
	DuelLeaveQueue = "DuelLeaveQueue",
	DuelSubmitAnswer = "DuelSubmitAnswer",
	DuelStateChanged = "DuelStateChanged",
	-- Batch v4: Tournament / Weekly Leaderboard / Social
	-- (RF C->S, TournamentStateChanged RE S->C, RecordSocialInvite RE C->S)
	TournamentJoin = "TournamentJoin",
	TournamentSubmitAnswer = "TournamentSubmitAnswer",
	TournamentGetState = "TournamentGetState",
	TournamentStateChanged = "TournamentStateChanged",
	GetWeeklyLeaderboard = "GetWeeklyLeaderboard",
	RecordSocialInvite = "RecordSocialInvite",
	-- Batch v4: Quests / Story (RF C->S, QuestUpdated RE S->C)
	GetQuests = "GetQuests",
	ClaimQuestReward = "ClaimQuestReward",
	QuestUpdated = "QuestUpdated",
	GetStoryState = "GetStoryState",
	-- Batch v4: Dialogs (C->S RF)
	DialogStart = "DialogStart",
	DialogChoose = "DialogChoose",
	-- Batch v4: Locker (C->S RF)
	GetLockerState = "GetLockerState",
	SaveLockerConfig = "SaveLockerConfig",
	SaveUniformPreset = "SaveUniformPreset",
	-- Batch v4: Adaptive Practice (C->S RF)
	AdaptiveStartSession = "AdaptiveStartSession",
	AdaptiveSubmitAnswer = "AdaptiveSubmitAnswer",
	AdaptiveGetStats = "AdaptiveGetStats",
	-- Batch v5: NPC & Secret (RF C->S: 1.0/0.5/0.5s, RE S->C)
	GetNpcLifeSnapshot = "GetNpcLifeSnapshot",
	InspectSecretClue = "InspectSecretClue",
	GetSecretMissions = "GetSecretMissions",
	NpcLifeUpdated = "NpcLifeUpdated",
	SecretMissionEvent = "SecretMissionEvent",
	-- Batch v5: Weather & World (RF C->S: 0.5/0.5/0.3/0.5/0.5/0.4s, RE S->C)
	GetWeatherState = "GetWeatherState",
	WeatherChanged = "WeatherChanged",
	FishingCast = "FishingCast",
	FishingReel = "FishingReel",
	FishingSellAll = "FishingSellAll",
	FishingGetState = "FishingGetState",
	FishingBuyRod = "FishingBuyRod",
	GotongRoyongAction = "GotongRoyongAction",
	GotongRoyongUpdated = "GotongRoyongUpdated",
	-- Batch v5: Clubs (RF C->S: 0.5/1.0/1.0s)
	ClubGetState = "ClubGetState",
	ClubJoin = "ClubJoin",
	ClubGetLeaderboard = "ClubGetLeaderboard",
	-- Batch v5: Mini-Games (RF C->S: 0.8/0.4/0.5s)
	MiniGameStart = "MiniGameStart",
	MiniGameSubmit = "MiniGameSubmit",
	MiniGameGetStats = "MiniGameGetStats",
	-- Batch v6: Farm (RF C->S)
	FarmGetState = "FarmGetState",
	FarmPlant = "FarmPlant",
	FarmWater = "FarmWater",
	FarmHarvest = "FarmHarvest",
	FarmSell = "FarmSell",
	-- Batch v6: Koperasi (RF C->S)
	KoperasiGetCatalog = "KoperasiGetCatalog",
	KoperasiBuy = "KoperasiBuy",
	KoperasiEquip = "KoperasiEquip",
	-- Batch v6: Kitchen (RF C->S)
	KitchenGetRecipes = "KitchenGetRecipes",
	KitchenCook = "KitchenCook",
	KitchenEatOrSell = "KitchenEatOrSell",
	-- Batch v6: Delivery (RF C->S, DeliveryUpdated RE S->C)
	DeliveryGetJob = "DeliveryGetJob",
	DeliveryAccept = "DeliveryAccept",
	DeliveryComplete = "DeliveryComplete",
	DeliveryCancel = "DeliveryCancel",
	DeliveryUpdated = "DeliveryUpdated",
	-- Batch v6: Village Hall & Playground (RF C->S)
	VillageHallGetInfo = "VillageHallGetInfo",
	PlaygroundAction = "PlaygroundAction",
	-- Batch v7: NPC Memory (RF C->S)
	GetNpcMemory = "GetNpcMemory",
	GiftNpcItem = "GiftNpcItem",
	NpcBirthdayClaim = "NpcBirthdayClaim",
	-- Batch v7: Newspaper (RF C->S, NewspaperUpdated RE S->C)
	GetNewspaper = "GetNewspaper",
	ClaimNewspaperClue = "ClaimNewspaperClue",
	NewspaperUpdated = "NewspaperUpdated",
	-- Batch v7: Drama (RF C->S, VillageDramaUpdated RE S->C)
	GetVillageDrama = "GetVillageDrama",
	JoinVillageDrama = "JoinVillageDrama",
	VillageDramaUpdated = "VillageDramaUpdated",
	-- Batch v7: Mail & Hall & Secret (RF C->S)
	GetVillageMail = "GetVillageMail",
	SendVillageMail = "SendVillageMail",
	ClaimMailReward = "ClaimMailReward",
	GetVillageHallState = "GetVillageHallState",
	SecretV7Sync = "SecretV7Sync",
	-- Dynamic Activity Rundown (RF C->S, RE S->C)
	StartActivityRundown = "StartActivityRundown",
	ControlActivityRundown = "ControlActivityRundown",
	ActivityRundownUpdated = "ActivityRundownUpdated",
})

export type RemoteSet = {
	folder: Folder,
	GetExamCatalog: RemoteFunction,
	StartExam: RemoteFunction,
	SubmitExam: RemoteFunction,
	GetReport: RemoteFunction,
	SavePreferences: RemoteFunction,
	ExamNotice: RemoteEvent,
	PickupBook: RemoteEvent,
	MarkBookRead: RemoteEvent,
	ToggleBookmark: RemoteEvent,
	GetLibraryState: RemoteFunction,
	SignGuestbook: RemoteFunction,
	GetDailyChallenge: RemoteFunction,
	RecordLandmarkVisit: RemoteEvent,
	GetExplorationBadges: RemoteFunction,
	GetSchoolSchedule: RemoteFunction,
	ScheduleChanged: RemoteEvent,
	GetEconomyProfile: RemoteFunction,
	BuyCanteenItem: RemoteFunction,
	EquipUniform: RemoteFunction,
	TriggerSchoolActivity: RemoteFunction,
	-- Progression / Cosmetics
	GetProfileV2: RemoteFunction,
	BuyCosmetic: RemoteFunction,
	EquipCosmetic: RemoteFunction,
	ClaimDailyLogin: RemoteFunction,
	-- Duel 1v1
	DuelInvite: RemoteFunction,
	DuelRespond: RemoteFunction,
	DuelJoinQueue: RemoteFunction,
	DuelLeaveQueue: RemoteFunction,
	DuelSubmitAnswer: RemoteFunction,
	DuelStateChanged: RemoteEvent,
	-- Tournament / Weekly Leaderboard / Social
	TournamentJoin: RemoteFunction,
	TournamentSubmitAnswer: RemoteFunction,
	TournamentGetState: RemoteFunction,
	TournamentStateChanged: RemoteEvent,
	GetWeeklyLeaderboard: RemoteFunction,
	RecordSocialInvite: RemoteEvent,
	-- Quests / Story
	GetQuests: RemoteFunction,
	ClaimQuestReward: RemoteFunction,
	QuestUpdated: RemoteEvent,
	GetStoryState: RemoteFunction,
	-- Dialogs
	DialogStart: RemoteFunction,
	DialogChoose: RemoteFunction,
	-- Locker
	GetLockerState: RemoteFunction,
	SaveLockerConfig: RemoteFunction,
	SaveUniformPreset: RemoteFunction,
	-- Adaptive Practice
	AdaptiveStartSession: RemoteFunction,
	AdaptiveSubmitAnswer: RemoteFunction,
	AdaptiveGetStats: RemoteFunction,
	-- NPC & Secret (Batch v5)
	GetNpcLifeSnapshot: RemoteFunction,
	InspectSecretClue: RemoteFunction,
	GetSecretMissions: RemoteFunction,
	NpcLifeUpdated: RemoteEvent,
	SecretMissionEvent: RemoteEvent,
	-- Weather & World (Batch v5)
	GetWeatherState: RemoteFunction,
	WeatherChanged: RemoteEvent,
	FishingCast: RemoteFunction,
	FishingReel: RemoteFunction,
	FishingSellAll: RemoteFunction,
	FishingGetState: RemoteFunction,
	FishingBuyRod: RemoteFunction,
	GotongRoyongAction: RemoteFunction,
	GotongRoyongUpdated: RemoteEvent,
	-- Clubs (Batch v5)
	ClubGetState: RemoteFunction,
	ClubJoin: RemoteFunction,
	ClubGetLeaderboard: RemoteFunction,
	-- Mini-Games (Batch v5)
	MiniGameStart: RemoteFunction,
	MiniGameSubmit: RemoteFunction,
	MiniGameGetStats: RemoteFunction,
	-- Farm (Batch v6)
	FarmGetState: RemoteFunction,
	FarmPlant: RemoteFunction,
	FarmWater: RemoteFunction,
	FarmHarvest: RemoteFunction,
	FarmSell: RemoteFunction,
	-- Koperasi (Batch v6)
	KoperasiGetCatalog: RemoteFunction,
	KoperasiBuy: RemoteFunction,
	KoperasiEquip: RemoteFunction,
	-- Kitchen (Batch v6)
	KitchenGetRecipes: RemoteFunction,
	KitchenCook: RemoteFunction,
	KitchenEatOrSell: RemoteFunction,
	-- Delivery (Batch v6)
	DeliveryGetJob: RemoteFunction,
	DeliveryAccept: RemoteFunction,
	DeliveryComplete: RemoteFunction,
	DeliveryCancel: RemoteFunction,
	DeliveryUpdated: RemoteEvent,
	-- Village Hall & Playground (Batch v6)
	VillageHallGetInfo: RemoteFunction,
	PlaygroundAction: RemoteFunction,
	-- NPC Memory (Batch v7)
	GetNpcMemory: RemoteFunction,
	GiftNpcItem: RemoteFunction,
	NpcBirthdayClaim: RemoteFunction,
	-- Newspaper (Batch v7)
	GetNewspaper: RemoteFunction,
	ClaimNewspaperClue: RemoteFunction,
	NewspaperUpdated: RemoteEvent,
	-- Drama (Batch v7)
	GetVillageDrama: RemoteFunction,
	JoinVillageDrama: RemoteFunction,
	VillageDramaUpdated: RemoteEvent,
	-- Mail & Hall & Secret (Batch v7)
	GetVillageMail: RemoteFunction,
	SendVillageMail: RemoteFunction,
	ClaimMailReward: RemoteFunction,
	GetVillageHallState: RemoteFunction,
	SecretV7Sync: RemoteFunction,
	-- Dynamic Activity Rundown
	StartActivityRundown: RemoteFunction,
	ControlActivityRundown: RemoteFunction,
	ActivityRundownUpdated: RemoteEvent,
}

local function ensureFolder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing ~= nil then
		assert(existing:IsA("Folder"), `Expected ReplicatedStorage.{FOLDER_NAME} to be a Folder`)
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = ReplicatedStorage
	return folder
end

local function ensureRemoteFunction(folder: Folder, name: string): RemoteFunction
	local existing = folder:FindFirstChild(name)
	if existing ~= nil then
		assert(existing:IsA("RemoteFunction"), `Expected {name} to be a RemoteFunction`)
		return existing
	end

	local remote = Instance.new("RemoteFunction")
	remote.Name = name
	remote.Parent = folder
	return remote
end

local function ensureRemoteEvent(folder: Folder, name: string): RemoteEvent
	local existing = folder:FindFirstChild(name)
	if existing ~= nil then
		assert(existing:IsA("RemoteEvent"), `Expected {name} to be a RemoteEvent`)
		return existing
	end

	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = folder
	return remote
end

local function waitForRemoteFunction(folder: Folder, name: string, timeout: number): RemoteFunction
	local child = folder:WaitForChild(name, timeout)
	assert(child ~= nil, `Timed out waiting for RemoteFunction {FOLDER_NAME}.{name}`)
	assert(child:IsA("RemoteFunction"), `Expected {FOLDER_NAME}.{name} to be a RemoteFunction`)
	return child
end

local function waitForRemoteEvent(folder: Folder, name: string, timeout: number): RemoteEvent
	local child = folder:WaitForChild(name, timeout)
	assert(child ~= nil, `Timed out waiting for RemoteEvent {FOLDER_NAME}.{name}`)
	assert(child:IsA("RemoteEvent"), `Expected {FOLDER_NAME}.{name} to be a RemoteEvent`)
	return child
end

local function ensureAll(): RemoteSet
	assert(RunService:IsServer(), "Remotes.ensureAll() may only be called on the server")

	local folder = ensureFolder()
	return {
		folder = folder,
		GetExamCatalog = ensureRemoteFunction(folder, NAMES.GetExamCatalog),
		StartExam = ensureRemoteFunction(folder, NAMES.StartExam),
		SubmitExam = ensureRemoteFunction(folder, NAMES.SubmitExam),
		GetReport = ensureRemoteFunction(folder, NAMES.GetReport),
		SavePreferences = ensureRemoteFunction(folder, NAMES.SavePreferences),
		ExamNotice = ensureRemoteEvent(folder, NAMES.ExamNotice),
		PickupBook = ensureRemoteEvent(folder, NAMES.PickupBook),
		MarkBookRead = ensureRemoteEvent(folder, NAMES.MarkBookRead),
		ToggleBookmark = ensureRemoteEvent(folder, NAMES.ToggleBookmark),
		GetLibraryState = ensureRemoteFunction(folder, NAMES.GetLibraryState),
		SignGuestbook = ensureRemoteFunction(folder, NAMES.SignGuestbook),
		GetDailyChallenge = ensureRemoteFunction(folder, NAMES.GetDailyChallenge),
		RecordLandmarkVisit = ensureRemoteEvent(folder, NAMES.RecordLandmarkVisit),
		GetExplorationBadges = ensureRemoteFunction(folder, NAMES.GetExplorationBadges),
		GetSchoolSchedule = ensureRemoteFunction(folder, NAMES.GetSchoolSchedule),
		ScheduleChanged = ensureRemoteEvent(folder, NAMES.ScheduleChanged),
		GetEconomyProfile = ensureRemoteFunction(folder, NAMES.GetEconomyProfile),
		BuyCanteenItem = ensureRemoteFunction(folder, NAMES.BuyCanteenItem),
		EquipUniform = ensureRemoteFunction(folder, NAMES.EquipUniform),
		TriggerSchoolActivity = ensureRemoteFunction(folder, NAMES.TriggerSchoolActivity),
		-- Progression / Cosmetics
		GetProfileV2 = ensureRemoteFunction(folder, NAMES.GetProfileV2),
		BuyCosmetic = ensureRemoteFunction(folder, NAMES.BuyCosmetic),
		EquipCosmetic = ensureRemoteFunction(folder, NAMES.EquipCosmetic),
		ClaimDailyLogin = ensureRemoteFunction(folder, NAMES.ClaimDailyLogin),
		-- Duel 1v1
		DuelInvite = ensureRemoteFunction(folder, NAMES.DuelInvite),
		DuelRespond = ensureRemoteFunction(folder, NAMES.DuelRespond),
		DuelJoinQueue = ensureRemoteFunction(folder, NAMES.DuelJoinQueue),
		DuelLeaveQueue = ensureRemoteFunction(folder, NAMES.DuelLeaveQueue),
		DuelSubmitAnswer = ensureRemoteFunction(folder, NAMES.DuelSubmitAnswer),
		DuelStateChanged = ensureRemoteEvent(folder, NAMES.DuelStateChanged),
		-- Tournament / Weekly Leaderboard / Social
		TournamentJoin = ensureRemoteFunction(folder, NAMES.TournamentJoin),
		TournamentSubmitAnswer = ensureRemoteFunction(folder, NAMES.TournamentSubmitAnswer),
		TournamentGetState = ensureRemoteFunction(folder, NAMES.TournamentGetState),
		TournamentStateChanged = ensureRemoteEvent(folder, NAMES.TournamentStateChanged),
		GetWeeklyLeaderboard = ensureRemoteFunction(folder, NAMES.GetWeeklyLeaderboard),
		RecordSocialInvite = ensureRemoteEvent(folder, NAMES.RecordSocialInvite),
		-- Quests / Story
		GetQuests = ensureRemoteFunction(folder, NAMES.GetQuests),
		ClaimQuestReward = ensureRemoteFunction(folder, NAMES.ClaimQuestReward),
		QuestUpdated = ensureRemoteEvent(folder, NAMES.QuestUpdated),
		GetStoryState = ensureRemoteFunction(folder, NAMES.GetStoryState),
		-- Dialogs
		DialogStart = ensureRemoteFunction(folder, NAMES.DialogStart),
		DialogChoose = ensureRemoteFunction(folder, NAMES.DialogChoose),
		-- Locker
		GetLockerState = ensureRemoteFunction(folder, NAMES.GetLockerState),
		SaveLockerConfig = ensureRemoteFunction(folder, NAMES.SaveLockerConfig),
		SaveUniformPreset = ensureRemoteFunction(folder, NAMES.SaveUniformPreset),
		-- Adaptive Practice
		AdaptiveStartSession = ensureRemoteFunction(folder, NAMES.AdaptiveStartSession),
		AdaptiveSubmitAnswer = ensureRemoteFunction(folder, NAMES.AdaptiveSubmitAnswer),
		AdaptiveGetStats = ensureRemoteFunction(folder, NAMES.AdaptiveGetStats),
		-- NPC & Secret (Batch v5)
		GetNpcLifeSnapshot = ensureRemoteFunction(folder, NAMES.GetNpcLifeSnapshot),
		InspectSecretClue = ensureRemoteFunction(folder, NAMES.InspectSecretClue),
		GetSecretMissions = ensureRemoteFunction(folder, NAMES.GetSecretMissions),
		NpcLifeUpdated = ensureRemoteEvent(folder, NAMES.NpcLifeUpdated),
		SecretMissionEvent = ensureRemoteEvent(folder, NAMES.SecretMissionEvent),
		-- Weather & World (Batch v5)
		GetWeatherState = ensureRemoteFunction(folder, NAMES.GetWeatherState),
		WeatherChanged = ensureRemoteEvent(folder, NAMES.WeatherChanged),
		FishingCast = ensureRemoteFunction(folder, NAMES.FishingCast),
		FishingReel = ensureRemoteFunction(folder, NAMES.FishingReel),
		FishingSellAll = ensureRemoteFunction(folder, NAMES.FishingSellAll),
		FishingGetState = ensureRemoteFunction(folder, NAMES.FishingGetState),
		FishingBuyRod = ensureRemoteFunction(folder, NAMES.FishingBuyRod),
		GotongRoyongAction = ensureRemoteFunction(folder, NAMES.GotongRoyongAction),
		GotongRoyongUpdated = ensureRemoteEvent(folder, NAMES.GotongRoyongUpdated),
		-- Clubs (Batch v5)
		ClubGetState = ensureRemoteFunction(folder, NAMES.ClubGetState),
		ClubJoin = ensureRemoteFunction(folder, NAMES.ClubJoin),
		ClubGetLeaderboard = ensureRemoteFunction(folder, NAMES.ClubGetLeaderboard),
		-- Mini-Games (Batch v5)
		MiniGameStart = ensureRemoteFunction(folder, NAMES.MiniGameStart),
		MiniGameSubmit = ensureRemoteFunction(folder, NAMES.MiniGameSubmit),
		MiniGameGetStats = ensureRemoteFunction(folder, NAMES.MiniGameGetStats),
		-- Farm (Batch v6)
		FarmGetState = ensureRemoteFunction(folder, NAMES.FarmGetState),
		FarmPlant = ensureRemoteFunction(folder, NAMES.FarmPlant),
		FarmWater = ensureRemoteFunction(folder, NAMES.FarmWater),
		FarmHarvest = ensureRemoteFunction(folder, NAMES.FarmHarvest),
		FarmSell = ensureRemoteFunction(folder, NAMES.FarmSell),
		-- Koperasi (Batch v6)
		KoperasiGetCatalog = ensureRemoteFunction(folder, NAMES.KoperasiGetCatalog),
		KoperasiBuy = ensureRemoteFunction(folder, NAMES.KoperasiBuy),
		KoperasiEquip = ensureRemoteFunction(folder, NAMES.KoperasiEquip),
		-- Kitchen (Batch v6)
		KitchenGetRecipes = ensureRemoteFunction(folder, NAMES.KitchenGetRecipes),
		KitchenCook = ensureRemoteFunction(folder, NAMES.KitchenCook),
		KitchenEatOrSell = ensureRemoteFunction(folder, NAMES.KitchenEatOrSell),
		-- Delivery (Batch v6)
		DeliveryGetJob = ensureRemoteFunction(folder, NAMES.DeliveryGetJob),
		DeliveryAccept = ensureRemoteFunction(folder, NAMES.DeliveryAccept),
		DeliveryComplete = ensureRemoteFunction(folder, NAMES.DeliveryComplete),
		DeliveryCancel = ensureRemoteFunction(folder, NAMES.DeliveryCancel),
		DeliveryUpdated = ensureRemoteEvent(folder, NAMES.DeliveryUpdated),
		-- Village Hall & Playground (Batch v6)
		VillageHallGetInfo = ensureRemoteFunction(folder, NAMES.VillageHallGetInfo),
		PlaygroundAction = ensureRemoteFunction(folder, NAMES.PlaygroundAction),
		-- NPC Memory (Batch v7)
		GetNpcMemory = ensureRemoteFunction(folder, NAMES.GetNpcMemory),
		GiftNpcItem = ensureRemoteFunction(folder, NAMES.GiftNpcItem),
		NpcBirthdayClaim = ensureRemoteFunction(folder, NAMES.NpcBirthdayClaim),
		-- Newspaper (Batch v7)
		GetNewspaper = ensureRemoteFunction(folder, NAMES.GetNewspaper),
		ClaimNewspaperClue = ensureRemoteFunction(folder, NAMES.ClaimNewspaperClue),
		NewspaperUpdated = ensureRemoteEvent(folder, NAMES.NewspaperUpdated),
		-- Drama (Batch v7)
		GetVillageDrama = ensureRemoteFunction(folder, NAMES.GetVillageDrama),
		JoinVillageDrama = ensureRemoteFunction(folder, NAMES.JoinVillageDrama),
		VillageDramaUpdated = ensureRemoteEvent(folder, NAMES.VillageDramaUpdated),
		-- Mail & Hall & Secret (Batch v7)
		GetVillageMail = ensureRemoteFunction(folder, NAMES.GetVillageMail),
		SendVillageMail = ensureRemoteFunction(folder, NAMES.SendVillageMail),
		ClaimMailReward = ensureRemoteFunction(folder, NAMES.ClaimMailReward),
		GetVillageHallState = ensureRemoteFunction(folder, NAMES.GetVillageHallState),
		SecretV7Sync = ensureRemoteFunction(folder, NAMES.SecretV7Sync),
		-- Dynamic Activity Rundown
		StartActivityRundown = ensureRemoteFunction(folder, NAMES.StartActivityRundown),
		ControlActivityRundown = ensureRemoteFunction(folder, NAMES.ControlActivityRundown),
		ActivityRundownUpdated = ensureRemoteEvent(folder, NAMES.ActivityRundownUpdated),
	}
end

local function waitForAll(timeoutSeconds: number?): RemoteSet
	assert(RunService:IsClient(), "Remotes.waitForAll() may only be called on the client")

	local timeout = timeoutSeconds or DEFAULT_WAIT_TIMEOUT
	local folderInst = ReplicatedStorage:WaitForChild(FOLDER_NAME, timeout)
	assert(folderInst ~= nil, `Timed out waiting for ReplicatedStorage.{FOLDER_NAME}`)
	assert(folderInst:IsA("Folder"), `Expected ReplicatedStorage.{FOLDER_NAME} to be a Folder`)

	return {
		folder = folderInst,
		GetExamCatalog = waitForRemoteFunction(folderInst, NAMES.GetExamCatalog, timeout),
		StartExam = waitForRemoteFunction(folderInst, NAMES.StartExam, timeout),
		SubmitExam = waitForRemoteFunction(folderInst, NAMES.SubmitExam, timeout),
		GetReport = waitForRemoteFunction(folderInst, NAMES.GetReport, timeout),
		SavePreferences = waitForRemoteFunction(folderInst, NAMES.SavePreferences, timeout),
		ExamNotice = waitForRemoteEvent(folderInst, NAMES.ExamNotice, timeout),
		PickupBook = waitForRemoteEvent(folderInst, NAMES.PickupBook, timeout),
		MarkBookRead = waitForRemoteEvent(folderInst, NAMES.MarkBookRead, timeout),
		ToggleBookmark = waitForRemoteEvent(folderInst, NAMES.ToggleBookmark, timeout),
		GetLibraryState = waitForRemoteFunction(folderInst, NAMES.GetLibraryState, timeout),
		SignGuestbook = waitForRemoteFunction(folderInst, NAMES.SignGuestbook, timeout),
		GetDailyChallenge = waitForRemoteFunction(folderInst, NAMES.GetDailyChallenge, timeout),
		RecordLandmarkVisit = waitForRemoteEvent(folderInst, NAMES.RecordLandmarkVisit, timeout),
		GetExplorationBadges = waitForRemoteFunction(
			folderInst,
			NAMES.GetExplorationBadges,
			timeout
		),
		GetSchoolSchedule = waitForRemoteFunction(folderInst, NAMES.GetSchoolSchedule, timeout),
		ScheduleChanged = waitForRemoteEvent(folderInst, NAMES.ScheduleChanged, timeout),
		GetEconomyProfile = waitForRemoteFunction(folderInst, NAMES.GetEconomyProfile, timeout),
		BuyCanteenItem = waitForRemoteFunction(folderInst, NAMES.BuyCanteenItem, timeout),
		EquipUniform = waitForRemoteFunction(folderInst, NAMES.EquipUniform, timeout),
		TriggerSchoolActivity = waitForRemoteFunction(
			folderInst,
			NAMES.TriggerSchoolActivity,
			timeout
		),
		-- Progression / Cosmetics
		GetProfileV2 = waitForRemoteFunction(folderInst, NAMES.GetProfileV2, timeout),
		BuyCosmetic = waitForRemoteFunction(folderInst, NAMES.BuyCosmetic, timeout),
		EquipCosmetic = waitForRemoteFunction(folderInst, NAMES.EquipCosmetic, timeout),
		ClaimDailyLogin = waitForRemoteFunction(folderInst, NAMES.ClaimDailyLogin, timeout),
		-- Duel 1v1
		DuelInvite = waitForRemoteFunction(folderInst, NAMES.DuelInvite, timeout),
		DuelRespond = waitForRemoteFunction(folderInst, NAMES.DuelRespond, timeout),
		DuelJoinQueue = waitForRemoteFunction(folderInst, NAMES.DuelJoinQueue, timeout),
		DuelLeaveQueue = waitForRemoteFunction(folderInst, NAMES.DuelLeaveQueue, timeout),
		DuelSubmitAnswer = waitForRemoteFunction(folderInst, NAMES.DuelSubmitAnswer, timeout),
		DuelStateChanged = waitForRemoteEvent(folderInst, NAMES.DuelStateChanged, timeout),
		-- Tournament / Weekly Leaderboard / Social
		TournamentJoin = waitForRemoteFunction(folderInst, NAMES.TournamentJoin, timeout),
		TournamentSubmitAnswer = waitForRemoteFunction(
			folderInst,
			NAMES.TournamentSubmitAnswer,
			timeout
		),
		TournamentGetState = waitForRemoteFunction(folderInst, NAMES.TournamentGetState, timeout),
		TournamentStateChanged = waitForRemoteEvent(
			folderInst,
			NAMES.TournamentStateChanged,
			timeout
		),
		GetWeeklyLeaderboard = waitForRemoteFunction(
			folderInst,
			NAMES.GetWeeklyLeaderboard,
			timeout
		),
		RecordSocialInvite = waitForRemoteEvent(folderInst, NAMES.RecordSocialInvite, timeout),
		-- Quests / Story
		GetQuests = waitForRemoteFunction(folderInst, NAMES.GetQuests, timeout),
		ClaimQuestReward = waitForRemoteFunction(folderInst, NAMES.ClaimQuestReward, timeout),
		QuestUpdated = waitForRemoteEvent(folderInst, NAMES.QuestUpdated, timeout),
		GetStoryState = waitForRemoteFunction(folderInst, NAMES.GetStoryState, timeout),
		-- Dialogs
		DialogStart = waitForRemoteFunction(folderInst, NAMES.DialogStart, timeout),
		DialogChoose = waitForRemoteFunction(folderInst, NAMES.DialogChoose, timeout),
		-- Locker
		GetLockerState = waitForRemoteFunction(folderInst, NAMES.GetLockerState, timeout),
		SaveLockerConfig = waitForRemoteFunction(folderInst, NAMES.SaveLockerConfig, timeout),
		SaveUniformPreset = waitForRemoteFunction(folderInst, NAMES.SaveUniformPreset, timeout),
		-- Adaptive Practice
		AdaptiveStartSession = waitForRemoteFunction(
			folderInst,
			NAMES.AdaptiveStartSession,
			timeout
		),
		AdaptiveSubmitAnswer = waitForRemoteFunction(
			folderInst,
			NAMES.AdaptiveSubmitAnswer,
			timeout
		),
		AdaptiveGetStats = waitForRemoteFunction(folderInst, NAMES.AdaptiveGetStats, timeout),
		-- NPC & Secret (Batch v5)
		GetNpcLifeSnapshot = waitForRemoteFunction(folderInst, NAMES.GetNpcLifeSnapshot, timeout),
		InspectSecretClue = waitForRemoteFunction(folderInst, NAMES.InspectSecretClue, timeout),
		GetSecretMissions = waitForRemoteFunction(folderInst, NAMES.GetSecretMissions, timeout),
		NpcLifeUpdated = waitForRemoteEvent(folderInst, NAMES.NpcLifeUpdated, timeout),
		SecretMissionEvent = waitForRemoteEvent(folderInst, NAMES.SecretMissionEvent, timeout),
		-- Weather & World (Batch v5)
		GetWeatherState = waitForRemoteFunction(folderInst, NAMES.GetWeatherState, timeout),
		WeatherChanged = waitForRemoteEvent(folderInst, NAMES.WeatherChanged, timeout),
		FishingCast = waitForRemoteFunction(folderInst, NAMES.FishingCast, timeout),
		FishingReel = waitForRemoteFunction(folderInst, NAMES.FishingReel, timeout),
		FishingSellAll = waitForRemoteFunction(folderInst, NAMES.FishingSellAll, timeout),
		FishingGetState = waitForRemoteFunction(folderInst, NAMES.FishingGetState, timeout),
		FishingBuyRod = waitForRemoteFunction(folderInst, NAMES.FishingBuyRod, timeout),
		GotongRoyongAction = waitForRemoteFunction(folderInst, NAMES.GotongRoyongAction, timeout),
		GotongRoyongUpdated = waitForRemoteEvent(folderInst, NAMES.GotongRoyongUpdated, timeout),
		-- Clubs (Batch v5)
		ClubGetState = waitForRemoteFunction(folderInst, NAMES.ClubGetState, timeout),
		ClubJoin = waitForRemoteFunction(folderInst, NAMES.ClubJoin, timeout),
		ClubGetLeaderboard = waitForRemoteFunction(folderInst, NAMES.ClubGetLeaderboard, timeout),
		-- Mini-Games (Batch v5)
		MiniGameStart = waitForRemoteFunction(folderInst, NAMES.MiniGameStart, timeout),
		MiniGameSubmit = waitForRemoteFunction(folderInst, NAMES.MiniGameSubmit, timeout),
		MiniGameGetStats = waitForRemoteFunction(folderInst, NAMES.MiniGameGetStats, timeout),
		-- Farm (Batch v6)
		FarmGetState = waitForRemoteFunction(folderInst, NAMES.FarmGetState, timeout),
		FarmPlant = waitForRemoteFunction(folderInst, NAMES.FarmPlant, timeout),
		FarmWater = waitForRemoteFunction(folderInst, NAMES.FarmWater, timeout),
		FarmHarvest = waitForRemoteFunction(folderInst, NAMES.FarmHarvest, timeout),
		FarmSell = waitForRemoteFunction(folderInst, NAMES.FarmSell, timeout),
		-- Koperasi (Batch v6)
		KoperasiGetCatalog = waitForRemoteFunction(folderInst, NAMES.KoperasiGetCatalog, timeout),
		KoperasiBuy = waitForRemoteFunction(folderInst, NAMES.KoperasiBuy, timeout),
		KoperasiEquip = waitForRemoteFunction(folderInst, NAMES.KoperasiEquip, timeout),
		-- Kitchen (Batch v6)
		KitchenGetRecipes = waitForRemoteFunction(folderInst, NAMES.KitchenGetRecipes, timeout),
		KitchenCook = waitForRemoteFunction(folderInst, NAMES.KitchenCook, timeout),
		KitchenEatOrSell = waitForRemoteFunction(folderInst, NAMES.KitchenEatOrSell, timeout),
		-- Delivery (Batch v6)
		DeliveryGetJob = waitForRemoteFunction(folderInst, NAMES.DeliveryGetJob, timeout),
		DeliveryAccept = waitForRemoteFunction(folderInst, NAMES.DeliveryAccept, timeout),
		DeliveryComplete = waitForRemoteFunction(folderInst, NAMES.DeliveryComplete, timeout),
		DeliveryCancel = waitForRemoteFunction(folderInst, NAMES.DeliveryCancel, timeout),
		DeliveryUpdated = waitForRemoteEvent(folderInst, NAMES.DeliveryUpdated, timeout),
		-- Village Hall & Playground (Batch v6)
		VillageHallGetInfo = waitForRemoteFunction(folderInst, NAMES.VillageHallGetInfo, timeout),
		PlaygroundAction = waitForRemoteFunction(folderInst, NAMES.PlaygroundAction, timeout),
		-- NPC Memory (Batch v7)
		GetNpcMemory = waitForRemoteFunction(folderInst, NAMES.GetNpcMemory, timeout),
		GiftNpcItem = waitForRemoteFunction(folderInst, NAMES.GiftNpcItem, timeout),
		NpcBirthdayClaim = waitForRemoteFunction(folderInst, NAMES.NpcBirthdayClaim, timeout),
		-- Newspaper (Batch v7)
		GetNewspaper = waitForRemoteFunction(folderInst, NAMES.GetNewspaper, timeout),
		ClaimNewspaperClue = waitForRemoteFunction(folderInst, NAMES.ClaimNewspaperClue, timeout),
		NewspaperUpdated = waitForRemoteEvent(folderInst, NAMES.NewspaperUpdated, timeout),
		-- Drama (Batch v7)
		GetVillageDrama = waitForRemoteFunction(folderInst, NAMES.GetVillageDrama, timeout),
		JoinVillageDrama = waitForRemoteFunction(folderInst, NAMES.JoinVillageDrama, timeout),
		VillageDramaUpdated = waitForRemoteEvent(folderInst, NAMES.VillageDramaUpdated, timeout),
		-- Mail & Hall & Secret (Batch v7)
		GetVillageMail = waitForRemoteFunction(folderInst, NAMES.GetVillageMail, timeout),
		SendVillageMail = waitForRemoteFunction(folderInst, NAMES.SendVillageMail, timeout),
		ClaimMailReward = waitForRemoteFunction(folderInst, NAMES.ClaimMailReward, timeout),
		GetVillageHallState = waitForRemoteFunction(folderInst, NAMES.GetVillageHallState, timeout),
		SecretV7Sync = waitForRemoteFunction(folderInst, NAMES.SecretV7Sync, timeout),
		-- Dynamic Activity Rundown
		StartActivityRundown = waitForRemoteFunction(
			folderInst,
			NAMES.StartActivityRundown,
			timeout
		),
		ControlActivityRundown = waitForRemoteFunction(
			folderInst,
			NAMES.ControlActivityRundown,
			timeout
		),
		ActivityRundownUpdated = waitForRemoteEvent(
			folderInst,
			NAMES.ActivityRundownUpdated,
			timeout
		),
	}
end

local Remotes = {
	FOLDER_NAME = FOLDER_NAME,
	NAMES = NAMES,
	ensureAll = ensureAll,
	waitForAll = waitForAll,
}

return table.freeze(Remotes)
