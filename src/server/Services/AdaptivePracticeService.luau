--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type AdaptiveMode = "remedial" | "enrichment" | "balanced"

export type ClientAdaptiveQuestion = {
	id: string,
	prompt: string,
	options: { string },
	topic: string,
	grade: number,
	subject: string,
	difficulty: Types.QuestionDifficulty,
}

export type SessionSummary = {
	sessionId: string,
	grade: number,
	subject: string,
	mode: AdaptiveMode,
	correctCount: number,
	totalCount: number,
	accuracy: number,
	coinsAwarded: number,
	xpAwarded: number,
	completedAt: number,
}

export type StartSessionResult = {
	ok: boolean,
	message: string,
	sessionId: string?,
	mode: AdaptiveMode?,
	questions: { ClientAdaptiveQuestion }?,
}

export type SubmitAnswerResult = {
	ok: boolean,
	message: string?,
	isCorrect: boolean?,
	correctIndex: number?,
	explanation: string?,
	completed: boolean?,
	sessionSummary: SessionSummary?,
}

export type AdaptiveStatsPayload = {
	stats: { Types.AdaptiveTopicStats },
	recommendedMode: AdaptiveMode,
	weakTopics: { string },
	masteredTopics: { string },
}

type NormalizedQuestion = {
	id: string,
	prompt: string,
	options: { string },
	correctIndex: number,
	explanation: string,
	topic: string,
	grade: number,
	subject: string,
	difficulty: Types.QuestionDifficulty,
	shuffleOptions: boolean,
}

type SessionQuestion = {
	id: string,
	prompt: string,
	options: { string },
	correctIndex: number,
	explanation: string,
	topic: string,
	grade: number,
	subject: string,
	difficulty: Types.QuestionDifficulty,
	answered: boolean,
}

type ActiveSession = {
	sessionId: string,
	userId: number,
	grade: number,
	subject: string,
	mode: AdaptiveMode,
	totalCount: number,
	answeredCount: number,
	correctCount: number,
	startedAt: number,
	completed: boolean,
	rewardsGranted: boolean,
	questions: { [string]: SessionQuestion },
}

type StatsMap = { [string]: Types.AdaptiveTopicStats }

type TopicAggregate = {
	topic: string,
	correct: number,
	total: number,
}

local PERSISTENCE_NAMESPACE = "adaptive_v4"
local QUESTIONS_FOLDER_NAME = "QuestionsData"

local DEFAULT_TOPIC = "Umum"
local DEFAULT_DIFFICULTY: Types.QuestionDifficulty = "medium"

local MIN_OPTIONS = 2
local MAX_OPTIONS = 4
local MIN_SESSION_COUNT = 3
local MAX_SESSION_COUNT = 10
local DEFAULT_SESSION_COUNT = 5
local MAX_TRACKED_ENTRIES = 200

local REMEDIAL_THRESHOLD = 0.70
local ENRICHMENT_THRESHOLD = 0.75

local SESSION_REWARD_COINS = 10
local SESSION_REWARD_XP = 20
local COMPLETION_REWARD_COOLDOWN_SECONDS = 60
local DAILY_REWARD_CAP = 10
local MAX_KOPERASI_XP_BONUS = 0.15

type RewardTracker = {
	lastRewardAt: number,
	dayKey: string,
	rewardedToday: number,
}

local VALID_DIFFICULTIES: { [string]: boolean } = {
	easy = true,
	medium = true,
	hard = true,
}

local VALID_MODES: { [string]: boolean } = {
	remedial = true,
	enrichment = true,
	balanced = true,
}

local FALLBACK_QUESTIONS: { NormalizedQuestion } = {
	{
		id = "adp_fb_mtk_01",
		prompt = "Hasil dari 6 x 7 adalah ...",
		options = { "36", "42", "48", "49" },
		correctIndex = 2,
		explanation = "6 dikali 7 sama dengan 42.",
		topic = "Perkalian",
		grade = 3,
		subject = "matematika",
		difficulty = "easy",
		shuffleOptions = true,
	},
	{
		id = "adp_fb_mtk_02",
		prompt = "Hasil dari 3/4 + 1/4 adalah ...",
		options = { "1", "2/4", "4/8", "3/8" },
		correctIndex = 1,
		explanation = "Penyebut sama (4): (3 + 1)/4 = 4/4 = 1.",
		topic = "Pecahan",
		grade = 4,
		subject = "matematika",
		difficulty = "medium",
		shuffleOptions = true,
	},
	{
		id = "adp_fb_bind_01",
		prompt = "Lawan kata (antonim) dari kata 'rajin' adalah ...",
		options = { "Giat", "Tekun", "Malas", "Cepat" },
		correctIndex = 3,
		explanation = "Antonim kata rajin adalah malas.",
		topic = "Antonim",
		grade = 3,
		subject = "bahasa_indonesia",
		difficulty = "easy",
		shuffleOptions = true,
	},
	{
		id = "adp_fb_ipas_01",
		prompt = "Proses pembuatan makanan pada tumbuhan hijau disebut ...",
		options = { "Respirasi", "Fotosintesis", "Penguapan", "Penyerbukan" },
		correctIndex = 2,
		explanation = "Tumbuhan membuat makanan di daun melalui proses fotosintesis.",
		topic = "Fotosintesis",
		grade = 4,
		subject = "ipas",
		difficulty = "medium",
		shuffleOptions = true,
	},
	{
		id = "adp_fb_ppkn_01",
		prompt = "Sikap menghargai perbedaan pendapat saat musyawarah sesuai sila ke-...",
		options = { "Satu", "Dua", "Tiga", "Empat" },
		correctIndex = 4,
		explanation = "Musyawarah untuk mufakat merupakan nilai sila keempat Pancasila.",
		topic = "Pancasila",
		grade = 5,
		subject = "pendidikan_pancasila",
		difficulty = "hard",
		shuffleOptions = true,
	},
	{
		id = "adp_fb_bjw_01",
		prompt = "Tembung 'turu' yen diowahi dadi basa krama alus yaiku ...",
		options = { "Sare", "Dhahar", "Tindak", "Kondur" },
		correctIndex = 1,
		explanation = "Ing basa Jawa krama alus, tembung 'turu' iku 'sare'.",
		topic = "Basa Krama",
		grade = 5,
		subject = "bahasa_jawa",
		difficulty = "hard",
		shuffleOptions = true,
	},
}

local rng = Random.new()
local started = false
local bankLoaded = false
local sessionCounter = 0
local removingConn: RBXScriptConnection? = nil

local questionBank: { NormalizedQuestion } = {}
local activeSessions: { [number]: ActiveSession } = {}
local statsCache: { [number]: StatsMap } = {}
local loadedUsers: { [number]: boolean } = {}
local rewardTrackers: { [number]: RewardTracker } = {}
local serviceCache: { [string]: any } = {}
local serviceLookupFailed: { [string]: boolean } = {}

local AdaptivePracticeService = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function isIntegerInRange(value: any, minVal: number, maxVal: number): boolean
	return isFiniteNumber(value)
		and value == math.floor(value)
		and value >= minVal
		and value <= maxVal
end

local function isNonEmptyString(value: any): boolean
	return type(value) == "string" and string.match(value, "%S") ~= nil
end

local function trimString(value: string): string
	return (string.gsub(value, "^%s*(.-)%s*$", "%1"))
end

local function normalizeSubject(value: any): string?
	if not isNonEmptyString(value) then
		return nil
	end
	local trimmed = string.lower(trimString(value :: string))
	if #trimmed == 0 or trimmed == "all" or trimmed == "*" then
		return nil
	end
	return trimmed
end

local function normalizeDifficulty(value: any): Types.QuestionDifficulty
	if isNonEmptyString(value) then
		local lower = string.lower(trimString(value :: string))
		if VALID_DIFFICULTIES[lower] then
			return lower :: Types.QuestionDifficulty
		end
	end
	return DEFAULT_DIFFICULTY
end

local function normalizeMode(value: any): AdaptiveMode
	if isNonEmptyString(value) then
		local lower = string.lower(trimString(value :: string))
		if VALID_MODES[lower] then
			return lower :: AdaptiveMode
		end
	end
	return "balanced"
end

local function sanitizeUserId(player: any): number?
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return nil
	end
	local uid = player.UserId
	if not isFiniteNumber(uid) then
		return nil
	end
	local floored = math.floor(uid)
	if floored == 0 then
		return nil
	end
	return floored
end

local function makeStatKey(
	grade: number,
	subject: string,
	topic: string,
	difficulty: Types.QuestionDifficulty
): string
	return string.format("%d|%s|%s|%s", grade, subject, topic, difficulty)
end

local function makeTopicKey(grade: number, subject: string, topic: string): string
	return string.format("%d|%s|%s", grade, subject, topic)
end

local function generateSessionId(): string
	sessionCounter += 1
	local ok, guid = pcall(function()
		return HttpService:GenerateGUID(false)
	end)
	if ok and type(guid) == "string" and #guid > 0 then
		return "adp_" .. guid
	end
	return string.format("adp_%d_%d", os.time(), sessionCounter)
end

local function getSiblingService(moduleName: string): any?
	local cached = serviceCache[moduleName]
	if cached ~= nil then
		return cached
	end
	if serviceLookupFailed[moduleName] then
		return nil
	end

	local parent = script.Parent
	if parent == nil then
		return nil
	end
	local moduleInst = parent:FindFirstChild(moduleName)
	if moduleInst == nil or not moduleInst:IsA("ModuleScript") then
		return nil
	end

	local ok, mod = pcall(require, moduleInst)
	if ok and type(mod) == "table" then
		serviceCache[moduleName] = mod
		return mod
	end

	serviceLookupFailed[moduleName] = true
	warn(
		string.format(
			"[AdaptivePracticeService] Gagal memuat %s: %s",
			moduleName,
			tostring(mod)
		)
	)
	return nil
end

local function collectModuleScripts(root: Instance, out: { ModuleScript }): ()
	for _, child in root:GetChildren() do
		if string.sub(child.Name, 1, 1) == "_" then
			continue
		end
		if child:IsA("ModuleScript") then
			table.insert(out, child)
		elseif child:IsA("Folder") then
			collectModuleScripts(child, out)
		end
	end
end

local function parseQuestion(
	rawQ: any,
	packId: string,
	packGrade: number,
	packSubject: string,
	index: number
): NormalizedQuestion?
	if type(rawQ) ~= "table" then
		return nil
	end

	local id = if isNonEmptyString(rawQ.id)
		then trimString(rawQ.id :: string)
		else string.format("%s_q%d", packId, index)

	local promptText: string? = nil
	if isNonEmptyString(rawQ.prompt) then
		promptText = rawQ.prompt :: string
	elseif isNonEmptyString(rawQ.question) then
		promptText = rawQ.question :: string
	end
	if promptText == nil then
		return nil
	end

	local rawOptions = rawQ.options
	if type(rawOptions) ~= "table" then
		return nil
	end

	local optionCount = #rawOptions
	if optionCount < MIN_OPTIONS or optionCount > MAX_OPTIONS then
		return nil
	end

	local options: { string } = table.create(optionCount)
	for optIdx = 1, optionCount do
		local opt = rawOptions[optIdx]
		if not isNonEmptyString(opt) then
			return nil
		end
		options[optIdx] = opt :: string
	end

	-- JSON question packs store 0-based correct_index; Luau packs may use 1-based correctIndex.
	local correctIndex: number? = nil
	if rawQ.correct_index ~= nil then
		if isIntegerInRange(rawQ.correct_index, 0, optionCount - 1) then
			correctIndex = (rawQ.correct_index :: number) + 1
		end
	elseif rawQ.correctIndex ~= nil then
		if isIntegerInRange(rawQ.correctIndex, 1, optionCount) then
			correctIndex = rawQ.correctIndex :: number
		end
	end
	if correctIndex == nil then
		return nil
	end

	local explanation = if type(rawQ.explanation) == "string" then rawQ.explanation else ""
	local topic = if isNonEmptyString(rawQ.topic)
		then trimString(rawQ.topic :: string)
		else DEFAULT_TOPIC
	local grade = if isIntegerInRange(rawQ.grade, Config.MIN_GRADE, Config.MAX_GRADE)
		then rawQ.grade :: number
		else packGrade
	local rawSubject = normalizeSubject(rawQ.subject)
	local subject = rawSubject or packSubject
	local difficulty = normalizeDifficulty(rawQ.difficulty)

	return {
		id = id,
		prompt = promptText,
		options = options,
		correctIndex = correctIndex,
		explanation = explanation,
		topic = topic,
		grade = grade,
		subject = subject,
		difficulty = difficulty,
		shuffleOptions = rawQ.shuffle_options ~= false,
	}
end

local function parsePack(
	mod: ModuleScript,
	seenIds: { [string]: boolean },
	out: { NormalizedQuestion }
): ()
	local ok, raw = pcall(require, mod)
	if not ok then
		warn(
			string.format(
				"[AdaptivePracticeService] Gagal require %s: %s",
				mod:GetFullName(),
				tostring(raw)
			)
		)
		return
	end
	if type(raw) ~= "table" then
		return
	end

	local grade = raw.grade
	if not isIntegerInRange(grade, Config.MIN_GRADE, Config.MAX_GRADE) then
		return
	end

	local subject = normalizeSubject(raw.subject)
	if subject == nil then
		return
	end

	local rawQuestions = raw.questions
	if type(rawQuestions) ~= "table" then
		return
	end

	local packId = mod.Name
	if isNonEmptyString(raw.packId) then
		packId = raw.packId :: string
	elseif isNonEmptyString(raw.pack_id) then
		packId = raw.pack_id :: string
	end

	for idx = 1, #rawQuestions do
		local normalized = parseQuestion(rawQuestions[idx], packId, grade :: number, subject, idx)
		if normalized ~= nil and not seenIds[normalized.id] then
			seenIds[normalized.id] = true
			table.insert(out, normalized)
		end
	end
end

local function cloneFallbackBank(): { NormalizedQuestion }
	local out: { NormalizedQuestion } = table.create(#FALLBACK_QUESTIONS)
	for i, q in ipairs(FALLBACK_QUESTIONS) do
		out[i] = {
			id = q.id,
			prompt = q.prompt,
			options = table.clone(q.options),
			correctIndex = q.correctIndex,
			explanation = q.explanation,
			topic = q.topic,
			grade = q.grade,
			subject = q.subject,
			difficulty = q.difficulty,
			shuffleOptions = q.shuffleOptions,
		}
	end
	return out
end

local function loadQuestionBank(): ()
	local nextBank: { NormalizedQuestion } = {}
	local seenIds: { [string]: boolean } = {}

	local folder = ServerStorage:FindFirstChild(QUESTIONS_FOLDER_NAME)
	if folder ~= nil then
		local modules: { ModuleScript } = {}
		collectModuleScripts(folder, modules)
		for _, mod in ipairs(modules) do
			parsePack(mod, seenIds, nextBank)
		end
	end

	if #nextBank == 0 then
		warn(
			"[AdaptivePracticeService] QuestionsData kosong atau tidak ditemukan; "
				.. "memakai bank cadangan 6 soal."
		)
		nextBank = cloneFallbackBank()
	end

	questionBank = nextBank
	bankLoaded = true
end

local function ensureQuestionBank(): ()
	if not bankLoaded or #questionBank == 0 then
		loadQuestionBank()
	end
end

local function createDefaultStatsMap(): StatsMap
	return {}
end

local function cloneStatEntry(entry: Types.AdaptiveTopicStats): Types.AdaptiveTopicStats
	return {
		key = entry.key,
		grade = entry.grade,
		subject = entry.subject,
		topic = entry.topic,
		difficulty = entry.difficulty,
		correct = entry.correct,
		total = entry.total,
		accuracy = entry.accuracy,
		lastSeenAt = entry.lastSeenAt,
	}
end

local function cloneStatsMap(source: StatsMap): StatsMap
	local copy: StatsMap = {}
	for key, entry in pairs(source) do
		copy[key] = cloneStatEntry(entry)
	end
	return copy
end

local function pruneStatsMap(stats: StatsMap): ()
	local list: { Types.AdaptiveTopicStats } = {}
	for _, entry in pairs(stats) do
		table.insert(list, entry)
	end
	if #list <= MAX_TRACKED_ENTRIES then
		return
	end

	table.sort(list, function(a: Types.AdaptiveTopicStats, b: Types.AdaptiveTopicStats): boolean
		if a.lastSeenAt ~= b.lastSeenAt then
			return a.lastSeenAt < b.lastSeenAt
		end
		return a.key < b.key
	end)

	local excess = #list - MAX_TRACKED_ENTRIES
	for i = 1, excess do
		stats[list[i].key] = nil
	end
end

local function sanitizeStatsMap(raw: any): StatsMap
	local clean: StatsMap = {}
	if type(raw) ~= "table" then
		return clean
	end

	for _, entry in pairs(raw) do
		if type(entry) ~= "table" then
			continue
		end
		local grade = entry.grade
		if not isIntegerInRange(grade, Config.MIN_GRADE, Config.MAX_GRADE) then
			continue
		end
		local subject = normalizeSubject(entry.subject)
		if subject == nil then
			continue
		end
		local topic = if isNonEmptyString(entry.topic)
			then trimString(entry.topic :: string)
			else DEFAULT_TOPIC
		local difficulty = normalizeDifficulty(entry.difficulty)
		local total = if isFiniteNumber(entry.total) and entry.total >= 0
			then math.floor(entry.total)
			else 0
		if total <= 0 then
			continue
		end
		local rawCorrect = if isFiniteNumber(entry.correct) and entry.correct >= 0
			then math.floor(entry.correct)
			else 0
		local correct = math.clamp(rawCorrect, 0, total)
		local lastSeenAt = if isFiniteNumber(entry.lastSeenAt) and entry.lastSeenAt > 0
			then math.floor(entry.lastSeenAt)
			else 0
		local key = makeStatKey(grade :: number, subject, topic, difficulty)

		local existing = clean[key]
		if existing == nil or lastSeenAt >= existing.lastSeenAt then
			clean[key] = {
				key = key,
				grade = grade :: number,
				subject = subject,
				topic = topic,
				difficulty = difficulty,
				correct = correct,
				total = total,
				accuracy = correct / total,
				lastSeenAt = lastSeenAt,
			}
		end
	end

	pruneStatsMap(clean)
	return clean
end

local function ensureUserStats(userId: number): StatsMap
	local cached = statsCache[userId]
	if cached ~= nil and loadedUsers[userId] then
		return cached
	end

	local dp = getSiblingService("DataPersistenceService")
	if dp ~= nil and type(dp.load) == "function" and not loadedUsers[userId] then
		loadedUsers[userId] = true
		local ok, raw = pcall(
			dp.load,
			PERSISTENCE_NAMESPACE,
			userId,
			createDefaultStatsMap,
			sanitizeStatsMap
		)
		if ok and type(raw) == "table" then
			local sanitized = sanitizeStatsMap(raw)
			statsCache[userId] = sanitized
			return sanitized
		end
		warn(
			string.format(
				"[AdaptivePracticeService] Gagal load stats userId=%d: %s",
				userId,
				tostring(raw)
			)
		)
	end

	loadedUsers[userId] = true
	if statsCache[userId] == nil then
		statsCache[userId] = {}
	end
	return statsCache[userId]
end

local function applyStatResult(
	stats: StatsMap,
	grade: number,
	subject: string,
	topic: string,
	difficulty: Types.QuestionDifficulty,
	isCorrect: boolean,
	nowTime: number
): ()
	local key = makeStatKey(grade, subject, topic, difficulty)
	local existing = stats[key]
	if existing == nil then
		existing = {
			key = key,
			grade = grade,
			subject = subject,
			topic = topic,
			difficulty = difficulty,
			correct = 0,
			total = 0,
			accuracy = 0,
			lastSeenAt = nowTime,
		}
		stats[key] = existing
	end

	existing.total += 1
	if isCorrect then
		existing.correct += 1
	end
	existing.accuracy = existing.correct / existing.total
	existing.lastSeenAt = nowTime

	pruneStatsMap(stats)
end

local function recordTopicOutcome(
	userId: number,
	grade: number,
	subject: string,
	topic: string,
	difficulty: Types.QuestionDifficulty,
	isCorrect: boolean
): ()
	local nowTime = os.time()
	local current = ensureUserStats(userId)
	local dp = getSiblingService("DataPersistenceService")

	if dp ~= nil and type(dp.update) == "function" then
		local ok, updateOk, updatedVal = pcall(
			dp.update,
			PERSISTENCE_NAMESPACE,
			userId,
			function(raw: any): StatsMap
				local working = if type(raw) == "table"
					then sanitizeStatsMap(raw)
					else cloneStatsMap(current)
				applyStatResult(working, grade, subject, topic, difficulty, isCorrect, nowTime)
				return working
			end
		)
		if ok and type(updatedVal) == "table" then
			local sanitized = sanitizeStatsMap(updatedVal)
			statsCache[userId] = sanitized
			if not updateOk then
				warn(
					string.format(
						"[AdaptivePracticeService] Update stats tertunda userId=%d.",
						userId
					)
				)
			end
			return
		end
		warn(
			string.format(
				"[AdaptivePracticeService] Gagal update stats userId=%d: %s",
				userId,
				tostring(if ok then updatedVal else updateOk)
			)
		)
	end

	applyStatResult(current, grade, subject, topic, difficulty, isCorrect, nowTime)
	statsCache[userId] = current
end

local function buildTopicAccuracyMap(
	stats: StatsMap,
	gradeFilter: number?,
	subjectFilter: string?
): { [string]: number }
	local aggregates: { [string]: TopicAggregate } = {}
	for _, entry in pairs(stats) do
		if gradeFilter ~= nil and entry.grade ~= gradeFilter then
			continue
		end
		if subjectFilter ~= nil and entry.subject ~= subjectFilter then
			continue
		end
		local tKey = makeTopicKey(entry.grade, entry.subject, entry.topic)
		local agg = aggregates[tKey]
		if agg == nil then
			agg = { topic = entry.topic, correct = 0, total = 0 }
			aggregates[tKey] = agg
		end
		agg.correct += entry.correct
		agg.total += entry.total
	end

	local out: { [string]: number } = {}
	for tKey, agg in pairs(aggregates) do
		if agg.total > 0 then
			out[tKey] = agg.correct / agg.total
		end
	end
	return out
end

local function shuffleList<T>(list: { T }): ()
	for i = #list, 2, -1 do
		local j = rng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

local function collectPool(
	gradeFilter: number?,
	subjectFilter: string?,
	seenIds: { [string]: boolean }
): { NormalizedQuestion }
	local out: { NormalizedQuestion } = {}
	for _, q in ipairs(questionBank) do
		if seenIds[q.id] then
			continue
		end
		if gradeFilter ~= nil and q.grade ~= gradeFilter then
			continue
		end
		if subjectFilter ~= nil and q.subject ~= subjectFilter then
			continue
		end
		table.insert(out, q)
	end
	return out
end

local function buildCandidatePool(
	grade: number,
	subject: string,
	targetCount: number
): { NormalizedQuestion }
	local pool: { NormalizedQuestion } = {}
	local seenIds: { [string]: boolean } = {}

	local function appendFrom(gFilter: number?, sFilter: string?): ()
		local extra = collectPool(gFilter, sFilter, seenIds)
		for _, q in ipairs(extra) do
			seenIds[q.id] = true
			table.insert(pool, q)
		end
	end

	appendFrom(grade, subject)
	if #pool < targetCount then
		appendFrom(nil, subject)
	end
	if #pool < targetCount then
		appendFrom(grade, nil)
	end
	if #pool < targetCount then
		appendFrom(nil, nil)
	end

	return pool
end

local function pickAdaptiveQuestions(
	grade: number,
	subject: string,
	mode: AdaptiveMode,
	count: number,
	stats: StatsMap
): { NormalizedQuestion }
	local pool = buildCandidatePool(grade, subject, count)
	if #pool == 0 then
		return {}
	end

	local desired = math.min(count, #pool)
	local topicAcc = buildTopicAccuracyMap(stats, nil, nil)

	-- Randomize before bucketing so ties break cleanly across sessions.
	shuffleList(pool)

	local picked: { NormalizedQuestion } = {}
	local usedIds: { [string]: boolean } = {}

	local function takeFrom(bucket: { NormalizedQuestion }, limit: number): ()
		for _, q in ipairs(bucket) do
			if #picked >= limit then
				return
			end
			if not usedIds[q.id] then
				usedIds[q.id] = true
				table.insert(picked, q)
			end
		end
	end

	if mode == "remedial" then
		local weakEasyMed: { NormalizedQuestion } = {}
		local weakOther: { NormalizedQuestion } = {}
		local generalEasyMed: { NormalizedQuestion } = {}
		local rest: { NormalizedQuestion } = {}

		for _, q in ipairs(pool) do
			local acc = topicAcc[makeTopicKey(q.grade, q.subject, q.topic)]
			local isWeak = acc ~= nil and acc < REMEDIAL_THRESHOLD
			local isEasyMed = q.difficulty == "easy" or q.difficulty == "medium"
			if isWeak and isEasyMed then
				table.insert(weakEasyMed, q)
			elseif isWeak then
				table.insert(weakOther, q)
			elseif isEasyMed then
				table.insert(generalEasyMed, q)
			else
				table.insert(rest, q)
			end
		end

		local function sortWeakFirst(a: NormalizedQuestion, b: NormalizedQuestion): boolean
			local accA = topicAcc[makeTopicKey(a.grade, a.subject, a.topic)] or 1
			local accB = topicAcc[makeTopicKey(b.grade, b.subject, b.topic)] or 1
			if accA ~= accB then
				return accA < accB
			end
			return a.difficulty == "easy" and b.difficulty ~= "easy"
		end

		table.sort(weakEasyMed, sortWeakFirst)
		table.sort(weakOther, sortWeakFirst)

		takeFrom(weakEasyMed, desired)
		takeFrom(weakOther, desired)
		takeFrom(generalEasyMed, desired)
		takeFrom(rest, desired)
	elseif mode == "enrichment" then
		local masteredHard: { NormalizedQuestion } = {}
		local masteredOther: { NormalizedQuestion } = {}
		local otherHard: { NormalizedQuestion } = {}
		local rest: { NormalizedQuestion } = {}

		for _, q in ipairs(pool) do
			local acc = topicAcc[makeTopicKey(q.grade, q.subject, q.topic)]
			local isMastered = acc ~= nil and acc >= ENRICHMENT_THRESHOLD
			if isMastered and q.difficulty == "hard" then
				table.insert(masteredHard, q)
			elseif isMastered then
				table.insert(masteredOther, q)
			elseif q.difficulty == "hard" then
				table.insert(otherHard, q)
			else
				table.insert(rest, q)
			end
		end

		takeFrom(masteredHard, desired)
		takeFrom(masteredOther, desired)
		takeFrom(otherHard, desired)
		takeFrom(rest, desired)
	else
		local weakBucket: { NormalizedQuestion } = {}
		local generalBucket: { NormalizedQuestion } = {}

		for _, q in ipairs(pool) do
			local acc = topicAcc[makeTopicKey(q.grade, q.subject, q.topic)]
			if acc ~= nil and acc < REMEDIAL_THRESHOLD then
				table.insert(weakBucket, q)
			else
				table.insert(generalBucket, q)
			end
		end

		local weakTarget = math.min(#weakBucket, math.ceil(desired / 2))
		takeFrom(weakBucket, weakTarget)
		takeFrom(generalBucket, desired)
		takeFrom(weakBucket, desired)
	end

	shuffleList(picked)
	return picked
end

local function getUtcDayKey(nowTime: number): string
	return os.date("!%Y-%m-%d", nowTime) :: string
end

local function canGrantCompletionReward(userId: number, correctCount: number): boolean
	if correctCount < 1 then
		return false
	end
	local nowTime = os.time()
	local dayKey = getUtcDayKey(nowTime)
	local tracker = rewardTrackers[userId]
	if tracker == nil then
		return true
	end
	if tracker.dayKey ~= dayKey then
		tracker.dayKey = dayKey
		tracker.rewardedToday = 0
	end
	if tracker.rewardedToday >= DAILY_REWARD_CAP then
		return false
	end
	if
		tracker.lastRewardAt > 0
		and (nowTime - tracker.lastRewardAt) < COMPLETION_REWARD_COOLDOWN_SECONDS
	then
		return false
	end
	return true
end

local function markCompletionRewardGranted(userId: number): ()
	local nowTime = os.time()
	local dayKey = getUtcDayKey(nowTime)
	local tracker = rewardTrackers[userId]
	if tracker == nil then
		rewardTrackers[userId] = {
			lastRewardAt = nowTime,
			dayKey = dayKey,
			rewardedToday = 1,
		}
		return
	end
	if tracker.dayKey ~= dayKey then
		tracker.dayKey = dayKey
		tracker.rewardedToday = 0
	end
	tracker.lastRewardAt = nowTime
	tracker.rewardedToday += 1
end

local function getKoperasiXpBonus(userId: number): number
	local koperasi = getSiblingService("KoperasiService")
	if koperasi == nil or type(koperasi.getStudyBonus) ~= "function" then
		return 0
	end
	local ok, res = pcall(koperasi.getStudyBonus, userId)
	if not ok then
		return 0
	end
	local rawXpBonus = if type(res) == "number"
		then res
		elseif type(res) == "table" and type(res.xpBonus) == "number"
			then res.xpBonus
		else 0
	if not isFiniteNumber(rawXpBonus) then
		return 0
	end
	return math.clamp(rawXpBonus, 0, MAX_KOPERASI_XP_BONUS)
end

local function grantCompletionRewards(
	userId: number,
	sessionId: string,
	subject: string
): (number, number)
	local coinsAwarded = 0
	local xpAwarded = 0

	local economy = getSiblingService("EconomyService")
	if economy ~= nil and type(economy.awardActivity) == "function" then
		local ok, res = pcall(
			economy.awardActivity,
			userId,
			"adaptive_" .. sessionId,
			SESSION_REWARD_COINS,
			0,
			nil
		)
		if ok and type(res) == "table" and res.ok == true then
			coinsAwarded = SESSION_REWARD_COINS
		elseif not ok then
			warn(
				string.format(
					"[AdaptivePracticeService] awardActivity gagal userId=%d: %s",
					userId,
					tostring(res)
				)
			)
		end
	end

	local progression = getSiblingService("ProgressionService")
	if progression ~= nil and type(progression.addXp) == "function" then
		local xpToGrant = SESSION_REWARD_XP
		local xpBonus = getKoperasiXpBonus(userId)
		if xpBonus > 0 then
			xpToGrant += math.floor(SESSION_REWARD_XP * xpBonus + 0.5)
		end
		local ok, res = pcall(progression.addXp, userId, xpToGrant, "adaptive_practice")
		if ok and type(res) == "table" and res.ok == true then
			xpAwarded = xpToGrant
		elseif not ok then
			warn(
				string.format(
					"[AdaptivePracticeService] addXp gagal userId=%d: %s",
					userId,
					tostring(res)
				)
			)
		end
	end

	local quests = getSiblingService("QuestService")
	if quests ~= nil and type(quests.recordEvent) == "function" then
		local ok, err = pcall(quests.recordEvent, userId, "adaptive_done", subject, 1)
		if not ok then
			warn(
				string.format(
					"[AdaptivePracticeService] QuestService.recordEvent gagal userId=%d: %s",
					userId,
					tostring(err)
				)
			)
		end
	end

	return coinsAwarded, xpAwarded
end

function AdaptivePracticeService.start(): ()
	if started then
		return
	end
	started = true

	ensureQuestionBank()

	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			local userId = player.UserId
			activeSessions[userId] = nil
			statsCache[userId] = nil
			loadedUsers[userId] = nil
			rewardTrackers[userId] = nil

			local dp = getSiblingService("DataPersistenceService")
			if dp ~= nil and type(dp.flushUser) == "function" then
				pcall(dp.flushUser, userId)
			end
		end)
	end
end

function AdaptivePracticeService.startSession(
	player: Player,
	grade: any,
	subject: any,
	mode: any?,
	count: any?
): StartSessionResult
	local userId = sanitizeUserId(player)
	if userId == nil then
		return {
			ok = false,
			message = "Pemain tidak valid.",
		}
	end

	if not isIntegerInRange(grade, Config.MIN_GRADE, Config.MAX_GRADE) then
		return {
			ok = false,
			message = "Kelas tidak valid.",
		}
	end

	local cleanSubject = normalizeSubject(subject)
	if cleanSubject == nil then
		return {
			ok = false,
			message = "Mata pelajaran tidak valid.",
		}
	end

	local resolvedMode = normalizeMode(mode)
	local requestedCount = DEFAULT_SESSION_COUNT
	if isFiniteNumber(count) then
		requestedCount =
			math.clamp(math.floor(count :: number), MIN_SESSION_COUNT, MAX_SESSION_COUNT)
	end

	ensureQuestionBank()
	local stats = ensureUserStats(userId)
	local selected = pickAdaptiveQuestions(
		grade :: number,
		cleanSubject,
		resolvedMode,
		requestedCount,
		stats
	)
	if #selected == 0 then
		return {
			ok = false,
			message = "Soal latihan adaptif belum tersedia.",
		}
	end

	local sessionId = generateSessionId()
	local sessionQuestions: { [string]: SessionQuestion } = {}
	local clientQuestions: { ClientAdaptiveQuestion } = table.create(#selected)

	for i, q in ipairs(selected) do
		local optionsCopy = table.clone(q.options)
		local correctIndex = q.correctIndex

		if q.shuffleOptions then
			for optIdx = #optionsCopy, 2, -1 do
				local swapIdx = rng:NextInteger(1, optIdx)
				optionsCopy[optIdx], optionsCopy[swapIdx] =
					optionsCopy[swapIdx], optionsCopy[optIdx]
				if correctIndex == optIdx then
					correctIndex = swapIdx
				elseif correctIndex == swapIdx then
					correctIndex = optIdx
				end
			end
		end

		sessionQuestions[q.id] = {
			id = q.id,
			prompt = q.prompt,
			options = optionsCopy,
			correctIndex = correctIndex,
			explanation = q.explanation,
			topic = q.topic,
			grade = q.grade,
			subject = q.subject,
			difficulty = q.difficulty,
			answered = false,
		}

		clientQuestions[i] = {
			id = q.id,
			prompt = q.prompt,
			options = table.clone(optionsCopy),
			topic = q.topic,
			grade = q.grade,
			subject = q.subject,
			difficulty = q.difficulty,
		}
	end

	activeSessions[userId] = {
		sessionId = sessionId,
		userId = userId,
		grade = grade :: number,
		subject = cleanSubject,
		mode = resolvedMode,
		totalCount = #selected,
		answeredCount = 0,
		correctCount = 0,
		startedAt = os.time(),
		completed = false,
		rewardsGranted = false,
		questions = sessionQuestions,
	}

	return {
		ok = true,
		message = "Sesi latihan adaptif dimulai.",
		sessionId = sessionId,
		mode = resolvedMode,
		questions = clientQuestions,
	}
end

function AdaptivePracticeService.submitAnswer(
	player: Player,
	sessionId: any,
	questionId: any,
	answerIndex: any
): SubmitAnswerResult
	local userId = sanitizeUserId(player)
	if userId == nil then
		return {
			ok = false,
			message = "Pemain tidak valid.",
		}
	end

	if not isNonEmptyString(sessionId) or not isNonEmptyString(questionId) then
		return {
			ok = false,
			message = "Parameter jawaban tidak valid.",
		}
	end

	local session = activeSessions[userId]
	if session == nil or session.sessionId ~= sessionId or session.completed then
		return {
			ok = false,
			message = "Sesi latihan adaptif tidak ditemukan atau sudah selesai.",
		}
	end

	local question = session.questions[questionId :: string]
	if question == nil then
		return {
			ok = false,
			message = "Pertanyaan tidak termasuk dalam sesi ini.",
		}
	end

	if question.answered then
		return {
			ok = false,
			message = "Pertanyaan ini sudah dijawab.",
		}
	end

	if
		not isIntegerInRange(answerIndex, 1, MAX_OPTIONS)
		or (answerIndex :: number) > #question.options
	then
		return {
			ok = false,
			message = "Pilihan jawaban harus berupa angka bulat 1 sampai 4.",
		}
	end

	question.answered = true
	session.answeredCount += 1

	local isCorrect = (answerIndex :: number) == question.correctIndex
	if isCorrect then
		session.correctCount += 1
	end

	recordTopicOutcome(
		userId,
		question.grade,
		question.subject,
		question.topic,
		question.difficulty,
		isCorrect
	)

	local completed = session.answeredCount >= session.totalCount
	local summary: SessionSummary? = nil

	if completed and not session.rewardsGranted then
		session.completed = true
		session.rewardsGranted = true
		activeSessions[userId] = nil

		local coinsAwarded = 0
		local xpAwarded = 0
		if canGrantCompletionReward(userId, session.correctCount) then
			markCompletionRewardGranted(userId)
			coinsAwarded, xpAwarded =
				grantCompletionRewards(userId, session.sessionId, session.subject)
		end

		summary = {
			sessionId = session.sessionId,
			grade = session.grade,
			subject = session.subject,
			mode = session.mode,
			correctCount = session.correctCount,
			totalCount = session.totalCount,
			accuracy = if session.totalCount > 0
				then session.correctCount / session.totalCount
				else 0,
			coinsAwarded = coinsAwarded,
			xpAwarded = xpAwarded,
			completedAt = os.time(),
		}
	end

	return {
		ok = true,
		isCorrect = isCorrect,
		correctIndex = question.correctIndex,
		explanation = question.explanation,
		completed = completed,
		sessionSummary = summary,
	}
end

function AdaptivePracticeService.getStats(
	player: Player,
	grade: any?,
	subject: any?
): AdaptiveStatsPayload
	local userId = sanitizeUserId(player)
	if userId == nil then
		return {
			stats = {},
			recommendedMode = "balanced",
			weakTopics = {},
			masteredTopics = {},
		}
	end

	local gradeFilter: number? = if isIntegerInRange(grade, Config.MIN_GRADE, Config.MAX_GRADE)
		then grade :: number
		else nil
	local subjectFilter = normalizeSubject(subject)

	local allStats = ensureUserStats(userId)
	local statsList: { Types.AdaptiveTopicStats } = {}
	local aggregates: { [string]: TopicAggregate } = {}

	for _, entry in pairs(allStats) do
		if gradeFilter ~= nil and entry.grade ~= gradeFilter then
			continue
		end
		if subjectFilter ~= nil and entry.subject ~= subjectFilter then
			continue
		end

		table.insert(statsList, cloneStatEntry(entry))

		local tKey = makeTopicKey(entry.grade, entry.subject, entry.topic)
		local agg = aggregates[tKey]
		if agg == nil then
			agg = { topic = entry.topic, correct = 0, total = 0 }
			aggregates[tKey] = agg
		end
		agg.correct += entry.correct
		agg.total += entry.total
	end

	table.sort(
		statsList,
		function(a: Types.AdaptiveTopicStats, b: Types.AdaptiveTopicStats): boolean
			if a.accuracy ~= b.accuracy then
				return a.accuracy < b.accuracy
			end
			if a.total ~= b.total then
				return a.total > b.total
			end
			return a.key < b.key
		end
	)

	local weakSet: { [string]: boolean } = {}
	local masteredSet: { [string]: boolean } = {}
	local totalCorrect = 0
	local totalAnswered = 0

	for _, agg in pairs(aggregates) do
		if agg.total > 0 then
			local acc = agg.correct / agg.total
			totalCorrect += agg.correct
			totalAnswered += agg.total
			if acc < REMEDIAL_THRESHOLD then
				weakSet[agg.topic] = true
			elseif acc >= ENRICHMENT_THRESHOLD then
				masteredSet[agg.topic] = true
			end
		end
	end

	local weakTopics: { string } = {}
	for topic in pairs(weakSet) do
		table.insert(weakTopics, topic)
	end
	table.sort(weakTopics)

	local masteredTopics: { string } = {}
	for topic in pairs(masteredSet) do
		table.insert(masteredTopics, topic)
	end
	table.sort(masteredTopics)

	local recommendedMode: AdaptiveMode = "balanced"
	if #weakTopics > 0 then
		recommendedMode = "remedial"
	elseif
		#masteredTopics > 0
		and totalAnswered > 0
		and (totalCorrect / totalAnswered) >= ENRICHMENT_THRESHOLD
	then
		recommendedMode = "enrichment"
	end

	return {
		stats = statsList,
		recommendedMode = recommendedMode,
		weakTopics = weakTopics,
		masteredTopics = masteredTopics,
	}
end

return AdaptivePracticeService
