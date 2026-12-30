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
	}
end

local Remotes = {
	FOLDER_NAME = FOLDER_NAME,
	NAMES = NAMES,
	ensureAll = ensureAll,
	waitForAll = waitForAll,
}

return table.freeze(Remotes)
