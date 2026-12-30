--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type ExamResultInput = {
	packId: string,
	grade: number,
	semester: number,
	subject: string,
	examType: Types.ExamType,
	mode: Types.ExamMode,
	score: number,
	correctCount: number,
	totalCount: number,
	submittedAt: number,
}

export type TopicResultInput = {
	topic: string,
	isCorrect: boolean,
}

export type TopicStat = {
	correct: number,
	total: number,
}

export type WeakTopicEntry = {
	topic: string,
	correct: number,
	total: number,
	accuracy: number,
}

export type ExplorationBadge = {
	id: string,
	title: string,
	description: string?,
	progress: number,
	target: number,
	unlocked: boolean,
}

type ExplorationState = {
	visitedLandmarks: { [string]: boolean },
	dailyCompleted: boolean,
	activityBadges: { [string]: boolean },
	duelWins: number,
	duelBestStreak: number,
}

local SAVE_VERSION = 1
local MAX_RETRIES = 3
local RETRY_BASE_DELAY = 0.4
local SAVE_THROTTLE_SECONDS = 8
local BIND_TO_CLOSE_TIMEOUT = 15

local MIN_AUDIO_VOLUME = 0
local MAX_AUDIO_VOLUME = 1
local MIN_TEXT_SCALE = 0.85
local MAX_TEXT_SCALE = 1.35

local MASTER_SCORE_THRESHOLD = 80
local PERFECT_SCORE_THRESHOLD = 100
local DEFAULT_WEAK_TOPICS_LIMIT = 5
local MAX_VISITED_LANDMARKS = 32
local REMOTE_COOLDOWN_SECONDS = 0.4

local dataStore: DataStore? = nil
local useMemoryFallback = false
local warnedFallback = false
local initialized = false

local cache: { [number]: Types.PlayerSaveData } = {}
local topicStatsCache: { [number]: { [string]: TopicStat } } = {}
local explorationCache: { [number]: ExplorationState } = {}
local dirty: { [number]: boolean } = {}
local lastSaveAt: { [number]: number } = {}
local flushScheduled: { [number]: boolean } = {}
local saving: { [number]: boolean } = {}
local loading: { [number]: boolean } = {}
local lastRemoteInvokeAt: { [number]: { [string]: number } } = {}

local function allowRemoteInvoke(userId: number, actionKey: string): boolean
	local now = os.clock()
	local userMap = lastRemoteInvokeAt[userId]
	if userMap == nil then
		userMap = {}
		lastRemoteInvokeAt[userId] = userMap
	end
	local lastAt = userMap[actionKey]
	if lastAt ~= nil and (now - lastAt) < REMOTE_COOLDOWN_SECONDS then
		return false
	end
	userMap[actionKey] = now
	return true
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function enableMemoryFallback(reason: string): ()
	useMemoryFallback = true
	if not warnedFallback then
		warnedFallback = true
		warn(
			string.format(
				"[ReportService] DataStore tidak tersedia (%s). Menggunakan penyimpanan in-memory sementara (normal di Studio lokal / belum publish).",
				reason
			)
		)
	end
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

local function getStore(): DataStore?
	if useMemoryFallback then
		return nil
	end

	if dataStore ~= nil then
		return dataStore
	end

	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(Config.DATASTORE_NAME)
	end)

	if ok and result ~= nil then
		dataStore = result
		return dataStore
	end

	enableMemoryFallback(tostring(result))
	return nil
end

local function retryAsync(label: string, fn: () -> any): (boolean, any)
	if useMemoryFallback then
		return false, "memory_fallback"
	end

	local lastErr: any = "unknown error"
	for attempt = 1, MAX_RETRIES do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end

		lastErr = result
		local errText = tostring(result)
		if isApiAccessDisabledError(errText) then
			enableMemoryFallback(errText)
			return false, errText
		end

		if attempt < MAX_RETRIES then
			task.wait(RETRY_BASE_DELAY * attempt)
		end
	end

	warn(
		string.format(
			"[ReportService] %s gagal setelah %d percobaan: %s",
			label,
			MAX_RETRIES,
			tostring(lastErr)
		)
	)
	return false, lastErr
end

local function getPlayerKey(player: Player): string
	return "player_" .. tostring(player.UserId)
end

local function getUserKey(userId: number): string
	return "player_" .. tostring(userId)
end

local function clampPreferences(
	prefs: any,
	fallback: Types.PlayerPreferences?
): Types.PlayerPreferences
	local base = fallback or Config.DEFAULT_PREFERENCES
	local volume = base.audioVolume
	local scale = base.textScale

	if type(prefs) == "table" then
		if isFiniteNumber(prefs.audioVolume) then
			volume = math.clamp(prefs.audioVolume, MIN_AUDIO_VOLUME, MAX_AUDIO_VOLUME)
		end
		if isFiniteNumber(prefs.textScale) then
			scale = math.clamp(prefs.textScale, MIN_TEXT_SCALE, MAX_TEXT_SCALE)
		end
	end

	return {
		audioVolume = math.clamp(volume, MIN_AUDIO_VOLUME, MAX_AUDIO_VOLUME),
		textScale = math.clamp(scale, MIN_TEXT_SCALE, MAX_TEXT_SCALE),
	}
end

local function createDefaultSaveData(): Types.PlayerSaveData
	return {
		version = SAVE_VERSION,
		totalExams = 0,
		bestScores = {},
		achievements = {},
		preferences = table.clone(Config.DEFAULT_PREFERENCES),
		lastExamAt = nil,
	}
end

local function copyBestScore(entry: Types.BestScoreEntry): Types.BestScoreEntry
	return {
		packId = entry.packId,
		grade = entry.grade,
		semester = entry.semester,
		subject = entry.subject,
		examType = entry.examType,
		mode = entry.mode,
		score = entry.score,
		correctCount = entry.correctCount,
		totalCount = entry.totalCount,
		achievedAt = entry.achievedAt,
	}
end

local function deepCopySaveData(data: Types.PlayerSaveData): Types.PlayerSaveData
	local bestScoresCopy: { [string]: Types.BestScoreEntry } = {}
	for key, entry in pairs(data.bestScores) do
		bestScoresCopy[key] = copyBestScore(entry)
	end

	local achievementsCopy: { [string]: boolean } = {}
	for id, unlocked in pairs(data.achievements) do
		if unlocked == true then
			achievementsCopy[id] = true
		end
	end

	return {
		version = data.version,
		totalExams = data.totalExams,
		bestScores = bestScoresCopy,
		achievements = achievementsCopy,
		preferences = table.clone(data.preferences),
		lastExamAt = data.lastExamAt,
	}
end

local function sanitizeBestScore(raw: any): Types.BestScoreEntry?
	if type(raw) ~= "table" then
		return nil
	end
	if
		type(raw.packId) ~= "string"
		or not isFiniteNumber(raw.grade)
		or not isFiniteNumber(raw.semester)
		or type(raw.subject) ~= "string"
		or (raw.examType ~= "sts" and raw.examType ~= "sas" and raw.examType ~= "aspd_tka")
		or (raw.mode ~= "quick" and raw.mode ~= "quick_5" and raw.mode ~= "real")
		or not isFiniteNumber(raw.score)
		or not isFiniteNumber(raw.correctCount)
		or not isFiniteNumber(raw.totalCount)
		or not isFiniteNumber(raw.achievedAt)
	then
		return nil
	end

	return {
		packId = raw.packId,
		grade = raw.grade,
		semester = raw.semester,
		subject = raw.subject,
		examType = raw.examType :: Types.ExamType,
		mode = raw.mode :: Types.ExamMode,
		score = raw.score,
		correctCount = raw.correctCount,
		totalCount = raw.totalCount,
		achievedAt = raw.achievedAt,
	}
end

local function sanitizeTopicStats(raw: any): { [string]: TopicStat }
	local stats: { [string]: TopicStat } = {}
	if type(raw) ~= "table" then
		return stats
	end

	for topic, entry in pairs(raw) do
		if
			type(topic) == "string"
			and #topic > 0
			and type(entry) == "table"
			and isFiniteNumber(entry.total)
			and entry.total > 0
			and isFiniteNumber(entry.correct)
			and entry.correct >= 0
		then
			local total = math.floor(entry.total)
			local correct = math.clamp(math.floor(entry.correct), 0, total)
			stats[topic] = {
				correct = correct,
				total = total,
			}
		end
	end

	return stats
end

local function copyTopicStats(stats: { [string]: TopicStat }?): { [string]: TopicStat }
	local copy: { [string]: TopicStat } = {}
	if stats == nil then
		return copy
	end

	for topic, entry in pairs(stats) do
		copy[topic] = {
			correct = entry.correct,
			total = entry.total,
		}
	end

	return copy
end

local function mergeTopicStats(
	existingRaw: any,
	snapshotStats: { [string]: TopicStat }
): { [string]: TopicStat }
	local existing = sanitizeTopicStats(existingRaw)
	local merged = copyTopicStats(snapshotStats)

	for topic, entry in pairs(existing) do
		local current = merged[topic]
		if current == nil then
			merged[topic] = {
				correct = entry.correct,
				total = entry.total,
			}
		else
			local total = math.max(current.total, entry.total)
			local correct = math.clamp(math.max(current.correct, entry.correct), 0, total)
			merged[topic] = {
				correct = correct,
				total = total,
			}
		end
	end

	return merged
end

local function ensureTopicStats(userId: number): { [string]: TopicStat }
	local existing = topicStatsCache[userId]
	if existing ~= nil then
		return existing
	end

	local fresh: { [string]: TopicStat } = {}
	topicStatsCache[userId] = fresh
	return fresh
end

local function sanitizeNonNegInt(value: any): number
	if isFiniteNumber(value) and value >= 0 then
		return math.floor(value)
	end
	return 0
end

local function sanitizeExploration(raw: any): ExplorationState
	local state: ExplorationState = {
		visitedLandmarks = {},
		dailyCompleted = false,
		activityBadges = {},
		duelWins = 0,
		duelBestStreak = 0,
	}
	if type(raw) ~= "table" then
		return state
	end

	if type(raw.visitedLandmarks) == "table" then
		local count = 0
		for landmarkId, visited in pairs(raw.visitedLandmarks) do
			if count >= MAX_VISITED_LANDMARKS then
				break
			end
			if type(landmarkId) == "string" and #landmarkId > 0 and visited == true then
				state.visitedLandmarks[landmarkId] = true
				count += 1
			end
		end
	end

	if raw.dailyCompleted == true then
		state.dailyCompleted = true
	end

	if type(raw.activityBadges) == "table" then
		for badgeKey, unlocked in pairs(raw.activityBadges) do
			if type(badgeKey) == "string" and #badgeKey > 0 and unlocked == true then
				state.activityBadges[badgeKey] = true
			end
		end
	end

	state.duelWins = sanitizeNonNegInt(raw.duelWins)
	state.duelBestStreak = sanitizeNonNegInt(raw.duelBestStreak)

	return state
end

local function copyExploration(state: ExplorationState?): ExplorationState
	local copy: ExplorationState = {
		visitedLandmarks = {},
		dailyCompleted = false,
		activityBadges = {},
		duelWins = 0,
		duelBestStreak = 0,
	}
	if state == nil then
		return copy
	end

	for landmarkId, visited in pairs(state.visitedLandmarks) do
		if visited == true then
			copy.visitedLandmarks[landmarkId] = true
		end
	end
	copy.dailyCompleted = state.dailyCompleted == true
	for badgeKey, unlocked in pairs(state.activityBadges) do
		if unlocked == true then
			copy.activityBadges[badgeKey] = true
		end
	end
	copy.duelWins = sanitizeNonNegInt(state.duelWins)
	copy.duelBestStreak = sanitizeNonNegInt(state.duelBestStreak)
	return copy
end

local function mergeExploration(existingRaw: any, snapshot: ExplorationState): ExplorationState
	local existing = sanitizeExploration(existingRaw)
	local merged = copyExploration(snapshot)

	local visitedCount = 0
	for _, visited in pairs(merged.visitedLandmarks) do
		if visited == true then
			visitedCount += 1
		end
	end
	for landmarkId, visited in pairs(existing.visitedLandmarks) do
		if visitedCount >= MAX_VISITED_LANDMARKS then
			break
		end
		if visited == true and merged.visitedLandmarks[landmarkId] ~= true then
			merged.visitedLandmarks[landmarkId] = true
			visitedCount += 1
		end
	end
	if existing.dailyCompleted then
		merged.dailyCompleted = true
	end
	for badgeKey, unlocked in pairs(existing.activityBadges) do
		if unlocked == true then
			merged.activityBadges[badgeKey] = true
		end
	end
	merged.duelWins = math.max(merged.duelWins, existing.duelWins)
	merged.duelBestStreak = math.max(merged.duelBestStreak, existing.duelBestStreak)

	return merged
end

local function hasExplorationData(state: ExplorationState): boolean
	return state.dailyCompleted
		or next(state.visitedLandmarks) ~= nil
		or next(state.activityBadges) ~= nil
		or state.duelWins > 0
end

local function ensureExploration(userId: number): ExplorationState
	local existing = explorationCache[userId]
	if existing ~= nil then
		return existing
	end

	local fresh: ExplorationState = {
		visitedLandmarks = {},
		dailyCompleted = false,
		activityBadges = {},
		duelWins = 0,
		duelBestStreak = 0,
	}
	explorationCache[userId] = fresh
	return fresh
end

local function sanitizeSaveData(raw: any): Types.PlayerSaveData
	local data = createDefaultSaveData()
	if type(raw) ~= "table" then
		return data
	end

	if isFiniteNumber(raw.totalExams) and raw.totalExams >= 0 then
		data.totalExams = math.floor(raw.totalExams)
	end

	if isFiniteNumber(raw.lastExamAt) then
		data.lastExamAt = raw.lastExamAt
	end

	if type(raw.bestScores) == "table" then
		for key, entry in pairs(raw.bestScores) do
			if type(key) == "string" then
				local sanitized = sanitizeBestScore(entry)
				if sanitized ~= nil then
					data.bestScores[key] = sanitized
				end
			end
		end
	end

	if type(raw.achievements) == "table" then
		for id, unlocked in pairs(raw.achievements) do
			if type(id) == "string" and unlocked == true then
				data.achievements[id] = true
			end
		end
	end

	data.preferences = clampPreferences(raw.preferences, Config.DEFAULT_PREFERENCES)
	return data
end

local function mergeSaveData(existingRaw: any, snapshot: Types.PlayerSaveData): Types.PlayerSaveData
	local existing = sanitizeSaveData(existingRaw)
	local merged = deepCopySaveData(snapshot)

	merged.version = SAVE_VERSION
	merged.totalExams = math.max(existing.totalExams, snapshot.totalExams)

	if existing.lastExamAt ~= nil then
		if merged.lastExamAt == nil or existing.lastExamAt > merged.lastExamAt then
			merged.lastExamAt = existing.lastExamAt
		end
	end

	for key, entry in pairs(existing.bestScores) do
		local current = merged.bestScores[key]
		if
			current == nil
			or entry.score > current.score
			or (entry.score == current.score and entry.achievedAt > current.achievedAt)
		then
			merged.bestScores[key] = copyBestScore(entry)
		end
	end

	for id, unlocked in pairs(existing.achievements) do
		if unlocked == true then
			merged.achievements[id] = true
		end
	end

	merged.preferences = clampPreferences(snapshot.preferences, existing.preferences)
	return merged
end

local function ensureCache(userId: number): Types.PlayerSaveData
	local existing = cache[userId]
	if existing ~= nil then
		return existing
	end

	local fresh = createDefaultSaveData()
	cache[userId] = fresh
	return fresh
end

local persistUser: (userId: number, force: boolean) -> boolean

local function scheduleDeferredFlush(userId: number, delaySeconds: number): ()
	if flushScheduled[userId] or useMemoryFallback then
		return
	end

	flushScheduled[userId] = true
	task.delay(math.max(0.1, delaySeconds), function()
		flushScheduled[userId] = nil
		if cache[userId] ~= nil and dirty[userId] then
			persistUser(userId, false)
		end
	end)
end

persistUser = function(userId: number, force: boolean): boolean
	local data = cache[userId]
	if data == nil then
		return false
	end

	local store = getStore()
	if store == nil then
		dirty[userId] = false
		return true
	end

	if saving[userId] then
		dirty[userId] = true
		return false
	end

	local now = os.clock()
	local previousSave = lastSaveAt[userId]
	if not force and previousSave ~= nil then
		local elapsed = now - previousSave
		if elapsed < SAVE_THROTTLE_SECONDS then
			dirty[userId] = true
			scheduleDeferredFlush(userId, SAVE_THROTTLE_SECONDS - elapsed)
			return true
		end
	end

	local snapshot = deepCopySaveData(data)
	local topicSnapshot = copyTopicStats(topicStatsCache[userId])
	local explorationSnapshot = copyExploration(explorationCache[userId])
	local key = getUserKey(userId)

	saving[userId] = true
	dirty[userId] = false
	lastSaveAt[userId] = now

	local ok = retryAsync("UpdateAsync(" .. key .. ")", function()
		return store:UpdateAsync(key, function(oldData: any)
			local merged = mergeSaveData(oldData, snapshot)
			local mergedTopics = mergeTopicStats(
				if type(oldData) == "table" then oldData.topicStats else nil,
				topicSnapshot
			)
			if next(mergedTopics) ~= nil then
				(merged :: any).topicStats = mergedTopics
			end
			local mergedExploration = mergeExploration(
				if type(oldData) == "table" then oldData.exploration else nil,
				explorationSnapshot
			)
			if hasExplorationData(mergedExploration) then
				(merged :: any).exploration = mergedExploration
			end
			return merged
		end)
	end)

	saving[userId] = nil

	if not ok and not useMemoryFallback then
		dirty[userId] = true
		if Players:GetPlayerByUserId(userId) ~= nil then
			scheduleDeferredFlush(userId, SAVE_THROTTLE_SECONDS)
		end
		return false
	end

	if dirty[userId] and Players:GetPlayerByUserId(userId) ~= nil and not useMemoryFallback then
		scheduleDeferredFlush(userId, SAVE_THROTTLE_SECONDS)
	end

	return true
end

local function loadPlayer(player: Player): Types.PlayerSaveData
	local userId = player.UserId
	if loading[userId] then
		return ensureCache(userId)
	end

	local store = getStore()
	if store == nil then
		return ensureCache(userId)
	end

	loading[userId] = true
	local key = getPlayerKey(player)
	local ok, rawData = retryAsync("GetAsync(" .. key .. ")", function()
		return store:GetAsync(key)
	end)
	loading[userId] = nil

	local loaded = if ok then sanitizeSaveData(rawData) else createDefaultSaveData()
	local loadedTopics = if ok and type(rawData) == "table"
		then sanitizeTopicStats(rawData.topicStats)
		else {}
	local loadedExploration = if ok and type(rawData) == "table"
		then sanitizeExploration(rawData.exploration)
		else sanitizeExploration(nil)
	if Players:GetPlayerByUserId(userId) == nil then
		return loaded
	end

	local existingTopics = topicStatsCache[userId]
	if existingTopics ~= nil then
		topicStatsCache[userId] = mergeTopicStats(loadedTopics, existingTopics)
	else
		topicStatsCache[userId] = loadedTopics
	end

	local existingExploration = explorationCache[userId]
	if existingExploration ~= nil then
		explorationCache[userId] = mergeExploration(loadedExploration, existingExploration)
	else
		explorationCache[userId] = loadedExploration
	end

	local existing = cache[userId]
	if existing ~= nil then
		cache[userId] = mergeSaveData(loaded, existing)
	else
		cache[userId] = loaded
	end

	if dirty[userId] then
		task.spawn(persistUser, userId, false)
	end

	return cache[userId]
end

local function unlockAchievement(
	data: Types.PlayerSaveData,
	unlockedList: { string },
	achievementId: string
): ()
	if data.achievements[achievementId] ~= true then
		data.achievements[achievementId] = true
		table.insert(unlockedList, achievementId)
	end
end

local ReportService = {}

function ReportService.getSaveData(player: Player): Types.PlayerSaveData
	local data = ensureCache(player.UserId)
	return deepCopySaveData(data)
end

function ReportService.recordExamResult(
	player: Player,
	result: ExamResultInput
): (boolean, { string })
	local userId = player.UserId
	local data = ensureCache(userId)

	data.totalExams += 1
	data.lastExamAt = result.submittedAt

	local packKey = result.packId .. ":" .. result.mode
	local existingBest = data.bestScores[packKey]
	local isNewBest = existingBest == nil or result.score > existingBest.score

	if isNewBest then
		data.bestScores[packKey] = {
			packId = result.packId,
			grade = result.grade,
			semester = result.semester,
			subject = result.subject,
			examType = result.examType,
			mode = result.mode,
			score = result.score,
			correctCount = result.correctCount,
			totalCount = result.totalCount,
			achievedAt = result.submittedAt,
		}
	end

	local newlyUnlocked: { string } = {}
	unlockAchievement(data, newlyUnlocked, "first_exam")

	if result.score >= PERFECT_SCORE_THRESHOLD then
		unlockAchievement(data, newlyUnlocked, "perfect_score")
	end

	local gradeInt = math.floor(result.grade)
	if
		result.score >= MASTER_SCORE_THRESHOLD
		and gradeInt >= Config.MIN_GRADE
		and gradeInt <= Config.MAX_GRADE
	then
		unlockAchievement(data, newlyUnlocked, string.format("grade_%d_master", gradeInt))
	end

	if result.examType == "aspd_tka" then
		unlockAchievement(data, newlyUnlocked, "aspd_fighter")
	end

	dirty[userId] = true
	task.spawn(persistUser, userId, false)

	return isNewBest, newlyUnlocked
end

function ReportService.recordTopicResults(userId: number, results: { TopicResultInput }): ()
	if not isFiniteNumber(userId) or type(results) ~= "table" then
		return
	end

	local stats = ensureTopicStats(userId)
	local changed = false

	for _, entry in ipairs(results) do
		if type(entry) == "table" and type(entry.topic) == "string" and #entry.topic > 0 then
			local topic = entry.topic
			local stat = stats[topic]
			if stat == nil then
				stat = {
					correct = 0,
					total = 0,
				}
				stats[topic] = stat
			end

			stat.total += 1
			if entry.isCorrect == true then
				stat.correct += 1
			end
			changed = true
		end
	end

	if changed and cache[userId] ~= nil then
		dirty[userId] = true
		task.spawn(persistUser, userId, false)
	end
end

function ReportService.getWeakestTopics(userId: number, limit: number?): { WeakTopicEntry }
	local stats = topicStatsCache[userId]
	if stats == nil then
		return {}
	end

	local maxResults = if limit ~= nil
			and isFiniteNumber(limit)
			and limit >= 0
		then math.floor(limit)
		else DEFAULT_WEAK_TOPICS_LIMIT
	if maxResults == 0 then
		return {}
	end

	local entries: { WeakTopicEntry } = {}
	for topic, stat in pairs(stats) do
		if stat.total > 0 then
			table.insert(entries, {
				topic = topic,
				correct = stat.correct,
				total = stat.total,
				accuracy = stat.correct / stat.total,
			})
		end
	end

	table.sort(entries, function(a: WeakTopicEntry, b: WeakTopicEntry): boolean
		if a.accuracy ~= b.accuracy then
			return a.accuracy < b.accuracy
		end
		if a.total ~= b.total then
			return a.total > b.total
		end
		return a.topic < b.topic
	end)

	if #entries > maxResults then
		local trimmed: { WeakTopicEntry } = {}
		for i = 1, maxResults do
			table.insert(trimmed, entries[i])
		end
		return trimmed
	end

	return entries
end

function ReportService.recordLandmarkVisit(userId: number, landmarkId: string): boolean
	if not isFiniteNumber(userId) or type(landmarkId) ~= "string" or #landmarkId == 0 then
		return false
	end

	local state = ensureExploration(userId)
	if state.visitedLandmarks[landmarkId] == true then
		return false
	end

	local visitedCount = 0
	for _, visited in pairs(state.visitedLandmarks) do
		if visited == true then
			visitedCount += 1
		end
	end
	if visitedCount >= MAX_VISITED_LANDMARKS then
		return false
	end

	state.visitedLandmarks[landmarkId] = true
	if cache[userId] ~= nil then
		dirty[userId] = true
		task.spawn(persistUser, userId, false)
	end
	return true
end

function ReportService.recordDailyBadge(userId: number): boolean
	if not isFiniteNumber(userId) then
		return false
	end

	local state = ensureExploration(userId)
	if state.dailyCompleted then
		return false
	end

	state.dailyCompleted = true
	if cache[userId] ~= nil then
		dirty[userId] = true
		task.spawn(persistUser, userId, false)
	end
	return true
end

function ReportService.recordSchoolActivityBadge(userId: number, badgeKey: string): boolean
	if not isFiniteNumber(userId) or type(badgeKey) ~= "string" or #badgeKey == 0 then
		return false
	end

	local state = ensureExploration(userId)
	if state.activityBadges[badgeKey] == true then
		return false
	end

	state.activityBadges[badgeKey] = true
	if cache[userId] ~= nil then
		dirty[userId] = true
		task.spawn(persistUser, userId, false)
	end
	return true
end

function ReportService.recordDuelOutcome(
	userId: number,
	won: boolean,
	currentStreak: number
): { string }
	if not isFiniteNumber(userId) then
		return {}
	end

	local state = ensureExploration(userId)
	local newlyUnlocked: { string } = {}

	if state.activityBadges.penantang_ulung ~= true then
		state.activityBadges.penantang_ulung = true
		table.insert(newlyUnlocked, "penantang_ulung")
	end

	if won == true then
		state.duelWins += 1
	end

	state.duelBestStreak = math.max(state.duelBestStreak, sanitizeNonNegInt(currentStreak))

	if state.duelWins >= 5 and state.activityBadges.juara_duel_5 ~= true then
		state.activityBadges.juara_duel_5 = true
		table.insert(newlyUnlocked, "juara_duel_5")
	end

	if cache[userId] ~= nil then
		dirty[userId] = true
		task.spawn(persistUser, userId, false)
	end

	return newlyUnlocked
end

function ReportService.getExplorationBadges(userId: number): { ExplorationBadge }
	local state = explorationCache[userId]
	local visitedCount = 0
	local visitedMasjid = false
	local visitedToko = false
	local dailyUnlocked = false
	local rajinIbadahUnlocked = false
	local kutuBukuUnlocked = false
	local bugarOlahragaUnlocked = false
	local pramukaSiagaUnlocked = false
	local penantangUlungUnlocked = false
	local juaraDuel5Unlocked = false
	local penjagaDusunUnlocked = false
	local pemburuRahasiaUnlocked = false
	local pemancingCimponUnlocked = false
	local kaptenKlubUnlocked = false
	local masterMinigameUnlocked = false
	local wargaTeladanUnlocked = false
	local petaniCimponUnlocked = false
	local kokiBantulUnlocked = false
	local kurirTeladanUnlocked = false
	local kolektorKoperasiUnlocked = false
	local atletTamanUnlocked = false
	local sahabatCimponUnlocked = false
	local pembacaKoranUnlocked = false
	local pahlawanDusunUnlocked = false
	local pengirimSuratUnlocked = false
	local masterRahasia26Unlocked = false
	local duelWins = 0

	if state ~= nil then
		for landmarkId, visited in pairs(state.visitedLandmarks) do
			if visited == true then
				visitedCount += 1
				if landmarkId == "masjid_darussalam" then
					visitedMasjid = true
				elseif landmarkId == "toko_mbak_sati" then
					visitedToko = true
				end
			end
		end
		dailyUnlocked = state.dailyCompleted
		rajinIbadahUnlocked = state.activityBadges.rajin_ibadah == true
		kutuBukuUnlocked = state.activityBadges.kutu_buku == true
		bugarOlahragaUnlocked = state.activityBadges.bugar_olahraga == true
		pramukaSiagaUnlocked = state.activityBadges.pramuka_siaga == true
		penantangUlungUnlocked = state.activityBadges.penantang_ulung == true
		duelWins = sanitizeNonNegInt(state.duelWins)
		juaraDuel5Unlocked = state.activityBadges.juara_duel_5 == true or duelWins >= 5
		penjagaDusunUnlocked = state.activityBadges.penjaga_dusun_cimpon == true
		pemburuRahasiaUnlocked = state.activityBadges.pemburu_rahasia == true
		pemancingCimponUnlocked = state.activityBadges.pemancing_cimpon == true
		kaptenKlubUnlocked = state.activityBadges.kapten_klub == true
		masterMinigameUnlocked = state.activityBadges.master_minigame == true
		wargaTeladanUnlocked = state.activityBadges.warga_teladan == true
		petaniCimponUnlocked = state.activityBadges.petani_cimpon == true
		kokiBantulUnlocked = state.activityBadges.koki_bantul == true
		kurirTeladanUnlocked = state.activityBadges.kurir_teladan == true
		kolektorKoperasiUnlocked = state.activityBadges.kolektor_koperasi == true
		atletTamanUnlocked = state.activityBadges.atlet_taman == true
		sahabatCimponUnlocked = state.activityBadges.sahabat_cimpon == true
		pembacaKoranUnlocked = state.activityBadges.pembaca_koran == true
		pahlawanDusunUnlocked = state.activityBadges.pahlawan_dusun == true
		pengirimSuratUnlocked = state.activityBadges.pengirim_surat == true
		masterRahasia26Unlocked = state.activityBadges.master_rahasia_26 == true
	end

	if not dailyUnlocked then
		local saveData = cache[userId]
		if saveData ~= nil and saveData.totalExams >= 1 then
			dailyUnlocked = true
		end
	end

	return {
		{
			id = "penjelajah_cimpon",
			title = "Penjelajah Cimpon",
			progress = math.min(visitedCount, 4),
			target = 4,
			unlocked = visitedCount >= 4,
		},
		{
			id = "ziarah_masjid_darussalam",
			title = "Ziarah Masjid Darussalam",
			progress = if visitedMasjid then 1 else 0,
			target = 1,
			unlocked = visitedMasjid,
		},
		{
			id = "pengawas_proyek",
			title = "Pengawas Proyek",
			progress = if visitedToko then 1 else 0,
			target = 1,
			unlocked = visitedToko,
		},
		{
			id = "pejuang_harian",
			title = "Pejuang Harian",
			progress = if dailyUnlocked then 1 else 0,
			target = 1,
			unlocked = dailyUnlocked,
		},
		{
			id = "rajin_ibadah",
			title = "Rajin Ibadah",
			description = "Melaksanakan wudhu & shalat di Mushola atau Masjid Darussalam.",
			progress = if rajinIbadahUnlocked then 1 else 0,
			target = 1,
			unlocked = rajinIbadahUnlocked,
		},
		{
			id = "kutu_buku",
			title = "Sahabat Perpustakaan",
			description = "Meminjam dan membaca buku di Perpustakaan Tunas Ilmu.",
			progress = if kutuBukuUnlocked then 1 else 0,
			target = 1,
			unlocked = kutuBukuUnlocked,
		},
		{
			id = "bugar_olahraga",
			title = "Juara Olahraga",
			description = "Mengikuti senam dan latihan olahraga di halaman sekolah.",
			progress = if bugarOlahragaUnlocked then 1 else 0,
			target = 1,
			unlocked = bugarOlahragaUnlocked,
		},
		{
			id = "pramuka_siaga",
			title = "Pramuka Siaga",
			description = "Mengikuti latihan Pramuka dan sandi Morse/Semaphore di SDN Cimpon.",
			progress = if pramukaSiagaUnlocked then 1 else 0,
			target = 1,
			unlocked = pramukaSiagaUnlocked,
		},
		{
			id = "penantang_ulung",
			title = "Penantang Ulung",
			description = "Menyelesaikan pertandingan Duel Kuis 1v1 pertama.",
			progress = if penantangUlungUnlocked then 1 else 0,
			target = 1,
			unlocked = penantangUlungUnlocked,
		},
		{
			id = "juara_duel_5",
			title = "Juara Duel 5×",
			description = "Memenangkan 5 pertandingan Duel Kuis 1v1.",
			progress = math.min(duelWins, 5),
			target = 5,
			unlocked = juaraDuel5Unlocked,
		},
		{
			id = "penjaga_dusun_cimpon",
			title = "Penjaga Dusun Cimpon",
			description = "Menyelesaikan seluruh bab Main Story Arc Dusun Cimpon.",
			progress = if penjagaDusunUnlocked then 1 else 0,
			target = 1,
			unlocked = penjagaDusunUnlocked,
		},
		{
			id = "pemburu_rahasia",
			title = "Pemburu Rahasia",
			description = "Menemukan petunjuk dan menuntaskan misi rahasia Dusun Cimpon.",
			progress = if pemburuRahasiaUnlocked then 12 else 0,
			target = 12,
			unlocked = pemburuRahasiaUnlocked,
		},
		{
			id = "pemancing_cimpon",
			title = "Pemancing Cimpon",
			description = "Menangkap ikan di Kolam Pancing Nana sekitar Dusun Cimpon.",
			progress = if pemancingCimponUnlocked then 5 else 0,
			target = 5,
			unlocked = pemancingCimponUnlocked,
		},
		{
			id = "kapten_klub",
			title = "Kapten Klub",
			description = "Memimpin perolehan poin dan menjadi kapten klub sekolah.",
			progress = if kaptenKlubUnlocked then 1 else 0,
			target = 1,
			unlocked = kaptenKlubUnlocked,
		},
		{
			id = "master_minigame",
			title = "Master Mini-Game",
			description = "Mencapai skor terbaik pada mini-game edukasi SDN Cimpon.",
			progress = if masterMinigameUnlocked then 1 else 0,
			target = 1,
			unlocked = masterMinigameUnlocked,
		},
		{
			id = "warga_teladan",
			title = "Warga Teladan",
			description = "Berpartisipasi aktif dalam kegiatan gotong royong Dusun Cimpon.",
			progress = if wargaTeladanUnlocked then 3 else 0,
			target = 3,
			unlocked = wargaTeladanUnlocked,
		},
		{
			id = "petani_cimpon",
			title = "Petani Cimpon",
			description = "Memanen hasil tanaman di kebun atau sawah Dusun Cimpon.",
			progress = if petaniCimponUnlocked then 5 else 0,
			target = 5,
			unlocked = petaniCimponUnlocked,
		},
		{
			id = "koki_bantul",
			title = "Koki Cilik Bantul",
			description = "Memasak jajanan khas DIY di Dusun Cimpon.",
			progress = if kokiBantulUnlocked then 3 else 0,
			target = 3,
			unlocked = kokiBantulUnlocked,
		},
		{
			id = "kurir_teladan",
			title = "Kurir Teladan",
			description = "Mengantar paket warga di sekitar Dusun Cimpon.",
			progress = if kurirTeladanUnlocked then 3 else 0,
			target = 3,
			unlocked = kurirTeladanUnlocked,
		},
		{
			id = "kolektor_koperasi",
			title = "Kolektor Koperasi",
			description = "Mengoleksi alat tulis dari koperasi sekolah.",
			progress = if kolektorKoperasiUnlocked then 5 else 0,
			target = 5,
			unlocked = kolektorKoperasiUnlocked,
		},
		{
			id = "atlet_taman",
			title = "Atlet Taman",
			description = "Bermain aktif di taman bermain dan lapangan voli.",
			progress = if atletTamanUnlocked then 3 else 0,
			target = 3,
			unlocked = atletTamanUnlocked,
		},
		{
			id = "sahabat_cimpon",
			title = "Sahabat Cimpon",
			description = "Menjadi akrab dengan 3 warga Dusun Cimpon.",
			progress = if sahabatCimponUnlocked then 3 else 0,
			target = 3,
			unlocked = sahabatCimponUnlocked,
		},
		{
			id = "pembaca_koran",
			title = "Pembaca Koran",
			description = "Membaca edisi Koran Dusun Cimpon secara rutin.",
			progress = if pembacaKoranUnlocked then 3 else 0,
			target = 3,
			unlocked = pembacaKoranUnlocked,
		},
		{
			id = "pahlawan_dusun",
			title = "Pahlawan Dusun",
			description = "Membantu menyelesaikan drama harian warga Dusun Cimpon.",
			progress = if pahlawanDusunUnlocked then 2 else 0,
			target = 2,
			unlocked = pahlawanDusunUnlocked,
		},
		{
			id = "pengirim_surat",
			title = "Pengirim Surat",
			description = "Mengirim atau menerima surat melalui Balai Dusun Cimpon.",
			progress = if pengirimSuratUnlocked then 3 else 0,
			target = 3,
			unlocked = pengirimSuratUnlocked,
		},
		{
			id = "master_rahasia_26",
			title = "Detektif Legenda",
			description = "Mengungkap seluruh 26 misi rahasia di Dusun Cimpon.",
			progress = if masterRahasia26Unlocked then 26 else 0,
			target = 26,
			unlocked = masterRahasia26Unlocked,
		},
	}
end

function ReportService.savePreferences(
	player: Player,
	prefs: Types.PlayerPreferences
): (boolean, Types.PlayerPreferences)
	local userId = player.UserId
	local data = ensureCache(userId)

	if type(prefs) ~= "table" then
		return false, table.clone(data.preferences)
	end

	local clamped = clampPreferences(prefs, data.preferences)
	data.preferences = table.clone(clamped)

	dirty[userId] = true
	task.spawn(persistUser, userId, false)

	return true, table.clone(clamped)
end

local function onPlayerRemoving(player: Player): ()
	local userId = player.UserId
	if cache[userId] ~= nil then
		local waitDeadline = os.clock() + BIND_TO_CLOSE_TIMEOUT
		while saving[userId] and os.clock() < waitDeadline do
			task.wait(0.05)
		end

		if dirty[userId] then
			persistUser(userId, true)
		end
	end
	cache[userId] = nil
	topicStatsCache[userId] = nil
	explorationCache[userId] = nil
	dirty[userId] = nil
	lastSaveAt[userId] = nil
	flushScheduled[userId] = nil
	loading[userId] = nil
	lastRemoteInvokeAt[userId] = nil
end

local function onBindToClose(): ()
	if useMemoryFallback then
		return
	end

	local pending = 0
	for userId in pairs(cache) do
		if dirty[userId] or saving[userId] then
			pending += 1
			task.spawn(function()
				local waitDeadline = os.clock() + BIND_TO_CLOSE_TIMEOUT
				while saving[userId] and os.clock() < waitDeadline do
					task.wait(0.05)
				end
				if dirty[userId] then
					persistUser(userId, true)
				end
				pending -= 1
			end)
		end
	end

	local deadline = os.clock() + BIND_TO_CLOSE_TIMEOUT
	while pending > 0 and os.clock() < deadline do
		task.wait(0.1)
	end
end

function ReportService.init(remotes: any): ()
	if initialized then
		return
	end
	initialized = true

	Players.PlayerAdded:Connect(function(player: Player)
		loadPlayer(player)
	end)

	Players.PlayerRemoving:Connect(onPlayerRemoving)
	game:BindToClose(onBindToClose)

	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(loadPlayer, player)
	end

	remotes.GetReport.OnServerInvoke = function(player: Player)
		if not allowRemoteInvoke(player.UserId, "GetReport") then
			return nil
		end
		return ReportService.getSaveData(player)
	end

	remotes.SavePreferences.OnServerInvoke = function(player: Player, prefs: any)
		if not allowRemoteInvoke(player.UserId, "SavePreferences") then
			return false, table.clone(ensureCache(player.UserId).preferences)
		end
		return ReportService.savePreferences(player, prefs)
	end
end

return ReportService
