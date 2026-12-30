--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

type StoredRecord = {
	lastCompletedDay: string?,
	streak: number,
	bestScore: number,
	lastScore: number?,
}

type QuestServiceLike = {
	recordEvent: (
		userId: number,
		eventType: string,
		filterValue: string?,
		amount: number?
	) -> number,
}

local MIN_SCORE = 0
local MAX_SCORE = 100
local SECONDS_PER_DAY = 86400
local WIB_OFFSET_SECONDS = 7 * 3600

local started = false
local useMemoryFallback = false
local warnedFallback = false
local dataStore: DataStore? = nil

local records: { [number]: StoredRecord } = {}
local loadedUsers: { [number]: boolean } = {}
local removingConn: RBXScriptConnection? = nil
local cachedQuestService: QuestServiceLike? = nil

local function safeRequireSibling(moduleName: string): any
	local parent = script.Parent
	if parent == nil then
		return nil
	end

	local moduleInst = parent:FindFirstChild(moduleName)
	if moduleInst == nil or not moduleInst:IsA("ModuleScript") then
		return nil
	end

	local ok, loaded = pcall(require, moduleInst)
	if not ok or type(loaded) ~= "table" then
		warn(
			string.format(
				"[DailyChallengeService] Failed to require %s: %s",
				moduleName,
				tostring(loaded)
			)
		)
		return nil
	end

	return loaded
end

local function recordQuestEvent(
	userId: number,
	eventType: string,
	filterValue: string?,
	amount: number?
): ()
	local questService = cachedQuestService
	if questService == nil then
		local loaded = safeRequireSibling("QuestService")
		if loaded == nil or type(loaded.recordEvent) ~= "function" then
			return
		end
		questService = loaded :: QuestServiceLike
		cachedQuestService = questService
	end

	local ok, err = pcall(questService.recordEvent, userId, eventType, filterValue, amount)
	if not ok then
		warn(string.format("[DailyChallengeService] recordEvent failed: %s", tostring(err)))
	end
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function sanitizeUserId(userId: any): number?
	if not isFiniteNumber(userId) then
		return nil
	end
	return math.floor(userId)
end

local function isApiAccessDisabledError(errText: string): boolean
	local lower = string.lower(errText)
	return string.find(lower, "studio access", 1, true) ~= nil
		or string.find(lower, "api services", 1, true) ~= nil
		or string.find(lower, "must publish", 1, true) ~= nil
		or string.find(lower, "unpublished", 1, true) ~= nil
		or string.find(lower, "cannot store", 1, true) ~= nil
		or string.find(lower, "not allowed", 1, true) ~= nil
		or string.find(lower, "notallowed", 1, true) ~= nil
		or string.find(lower, "403", 1, true) ~= nil
end

local function enableMemoryFallback(reason: string): ()
	useMemoryFallback = true
	if not warnedFallback then
		warnedFallback = true
		warn(
			string.format(
				"[DailyChallengeService] DataStore tidak tersedia (%s). Menggunakan penyimpanan in-memory sementara.",
				reason
			)
		)
	end
end

local function getStoreName(): string
	return string.format("%s_DailyChallenge", Config.DATASTORE_NAME)
end

local function getStore(): DataStore?
	if useMemoryFallback then
		return nil
	end

	if dataStore ~= nil then
		return dataStore
	end

	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(getStoreName())
	end)

	if ok and result ~= nil then
		dataStore = result
		return dataStore
	end

	enableMemoryFallback(tostring(result))
	return nil
end

local function getWibDayKey(unixTime: number?): string
	local targetTime = if unixTime ~= nil and isFiniteNumber(unixTime) then unixTime else os.time()
	local dt = os.date("!*t", math.floor(targetTime) + WIB_OFFSET_SECONDS) :: any
	return string.format("%04d-%02d-%02d", dt.year, dt.month, dt.day)
end

local function getDayKeys(): (string, string)
	local now = os.time()
	return getWibDayKey(now), getWibDayKey(now - SECONDS_PER_DAY)
end

local function createDefaultRecord(): StoredRecord
	return {
		lastCompletedDay = nil,
		streak = 0,
		bestScore = 0,
		lastScore = nil,
	}
end

local function sanitizeRecord(raw: any): StoredRecord
	local clean = createDefaultRecord()
	if type(raw) ~= "table" then
		return clean
	end

	if
		type(raw.lastCompletedDay) == "string"
		and string.match(raw.lastCompletedDay, "^%d%d%d%d%-%d%d%-%d%d$") ~= nil
	then
		clean.lastCompletedDay = raw.lastCompletedDay
	end

	if isFiniteNumber(raw.streak) and raw.streak >= 0 then
		clean.streak = math.floor(raw.streak)
	end

	if isFiniteNumber(raw.bestScore) then
		clean.bestScore = math.clamp(raw.bestScore, MIN_SCORE, MAX_SCORE)
	end

	if isFiniteNumber(raw.lastScore) then
		clean.lastScore = math.clamp(raw.lastScore, MIN_SCORE, MAX_SCORE)
	end

	return clean
end

local function getRecordKey(userId: number): string
	return "daily_" .. tostring(userId)
end

local function ensureRecord(userId: number): StoredRecord
	local existing = records[userId]
	if existing ~= nil then
		return existing
	end

	local record = createDefaultRecord()
	if not loadedUsers[userId] then
		loadedUsers[userId] = true
		local store = getStore()
		if store ~= nil then
			local ok, rawOrErr = pcall(function()
				return store:GetAsync(getRecordKey(userId))
			end)
			if ok then
				record = sanitizeRecord(rawOrErr)
			else
				local errText = tostring(rawOrErr)
				if isApiAccessDisabledError(errText) then
					enableMemoryFallback(errText)
				else
					warn(
						string.format(
							"[DailyChallengeService] Gagal memuat data userId=%d: %s",
							userId,
							errText
						)
					)
				end
			end
		end
	end

	records[userId] = record
	return record
end

local function buildState(record: StoredRecord): Types.DailyChallengeState
	local today, yesterday = getDayKeys()
	local completedToday = record.lastCompletedDay == today
	local streakAlive = completedToday or record.lastCompletedDay == yesterday
	return {
		dayKey = today,
		completedToday = completedToday,
		streak = if streakAlive then record.streak else 0,
		bestScore = record.bestScore,
		lastScore = record.lastScore,
	}
end

local function persistRecord(userId: number, record: StoredRecord): ()
	local store = getStore()
	if store == nil then
		return
	end

	local snapshot: StoredRecord = {
		lastCompletedDay = record.lastCompletedDay,
		streak = record.streak,
		bestScore = record.bestScore,
		lastScore = record.lastScore,
	}

	local ok, err = pcall(function()
		store:SetAsync(getRecordKey(userId), snapshot)
	end)

	if not ok then
		local errText = tostring(err)
		if isApiAccessDisabledError(errText) then
			enableMemoryFallback(errText)
		else
			warn(
				string.format(
					"[DailyChallengeService] Gagal menyimpan data userId=%d: %s",
					userId,
					errText
				)
			)
		end
	end
end

local DailyChallengeService = {}

function DailyChallengeService.start(): ()
	if started then
		return
	end
	started = true

	getStore()

	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			local userId = player.UserId
			records[userId] = nil
			loadedUsers[userId] = nil
		end)
	end
end

function DailyChallengeService.getState(userId: number): Types.DailyChallengeState
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return buildState(createDefaultRecord())
	end

	local record = ensureRecord(safeUserId)
	return buildState(record)
end

function DailyChallengeService.recordCompletion(
	userId: number,
	score: number
): Types.DailyChallengeState
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return buildState(createDefaultRecord())
	end

	local safeScore = if isFiniteNumber(score) then math.clamp(score, MIN_SCORE, MAX_SCORE) else 0
	local record = ensureRecord(safeUserId)
	local today, yesterday = getDayKeys()

	if record.lastCompletedDay == today then
		if record.streak < 1 then
			record.streak = 1
		end
	elseif record.lastCompletedDay == yesterday then
		record.streak += 1
	else
		record.streak = 1
	end

	record.lastCompletedDay = today
	record.lastScore = safeScore
	if safeScore > record.bestScore then
		record.bestScore = safeScore
	end

	persistRecord(safeUserId, record)
	recordQuestEvent(safeUserId, "exam_done", "daily", 1)
	return buildState(record)
end

return DailyChallengeService
