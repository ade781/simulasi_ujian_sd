--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local QUESTIONS_FOLDER_NAME = "QuestionsData"
local PASSING_SCORE = 75
local DEFAULT_REAL_DURATION_MINUTES = 60
local QUICK_5_QUESTION_COUNT = 5
local QUICK_5_DURATION_MINUTES = 5
local EXAM_REMOTE_COOLDOWN_SECONDS = 0.4
local SUBMIT_NETWORK_GRACE_SECONDS = 15
local MAX_KOPERASI_XP_BONUS = 0.15

type LoadedQuestion = {
	data: Types.ServerQuestion,
	shuffleOptions: boolean,
}

type LoadedPack = {
	packId: string,
	grade: number,
	semester: number,
	subject: string,
	subjectLabel: string,
	examType: Types.ExamType,
	examTypeLabel: string,
	title: string,
	durationMinutes: number,
	realQuestionCount: number,
	quickQuestionCount: number,
	quickDurationMinutes: number,
	questions: { LoadedQuestion },
}

type SessionItem = {
	questionId: string,
	question: string,
	options: { string },
	correctIndex: number,
	explanation: string,
}

type ActiveSession = {
	sessionId: string,
	player: Player,
	packId: string,
	title: string,
	grade: number,
	semester: number,
	subject: string,
	examType: Types.ExamType,
	mode: Types.ExamMode | "quick_5",
	startedAt: number,
	durationSeconds: number,
	endsAt: number,
	items: { SessionItem },
	submitted: boolean,
}

local SUBJECT_LABELS: { [string]: string } = {}
for _, def in Config.SUBJECTS do
	SUBJECT_LABELS[def.code] = def.label
end

local EXAM_TYPE_DEFS: { [string]: Config.ExamTypeDef } = {}
for _, def in Config.EXAM_TYPES do
	EXAM_TYPE_DEFS[def.code] = def
end

local rng = Random.new()

local packsById: { [string]: LoadedPack } = {}
local packsByKey: { [string]: LoadedPack } = {}
local orderedPacks: { LoadedPack } = {}
local activeSessions: { [number]: ActiveSession } = {}
local lastCallAt: { [number]: { [string]: number } } = {}

local reportServiceRef: any = nil
local remotesRef: any = nil
local warnedMissingData = false
local playerRemovingConnected = false

local function isIntegerInRange(value: any, minVal: number, maxVal: number): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
		and value == math.floor(value)
		and value >= minVal
		and value <= maxVal
end

local function isNonEmptyString(value: any): boolean
	return typeof(value) == "string" and string.match(value, "%S") ~= nil
end

local function isValidExamType(value: any): boolean
	return value == "sts" or value == "sas" or value == "aspd_tka"
end

local function isValidExamMode(value: any): boolean
	return value == "quick" or value == "quick_5" or value == "real"
end

local function checkCooldown(player: Player, actionName: string): boolean
	local now = os.clock()
	local userId = player.UserId
	local userMap = lastCallAt[userId]
	if userMap == nil then
		userMap = {}
		lastCallAt[userId] = userMap
	end
	local last = userMap[actionName]
	if last ~= nil and (now - last) < EXAM_REMOTE_COOLDOWN_SECONDS then
		return false
	end
	userMap[actionName] = now
	return true
end

local function makePackKey(
	grade: number,
	semester: number,
	subject: string,
	examType: string
): string
	return string.format("g%d_s%d_%s_%s", grade, semester, subject, examType)
end

local function collectModuleScripts(root: Instance, out: { ModuleScript })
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

local function getDefaultQuickDuration(grade: number): number
	local byGrade = Config.QUICK_MODE.durationMinutesByGrade
	return byGrade[grade] or 10
end

local function parseQuestion(rawQ: any, moduleName: string, index: number): LoadedQuestion?
	if typeof(rawQ) ~= "table" then
		warn(
			string.format(
				"[ExamService] %s questions[%d] is not a table; skipped",
				moduleName,
				index
			)
		)
		return nil
	end

	local id = rawQ.id
	if not isNonEmptyString(id) then
		warn(
			string.format(
				"[ExamService] %s questions[%d] missing valid id; skipped",
				moduleName,
				index
			)
		)
		return nil
	end

	local promptText: string? = nil
	if isNonEmptyString(rawQ.prompt) then
		promptText = rawQ.prompt :: string
	elseif isNonEmptyString(rawQ.question) then
		promptText = rawQ.question :: string
	end
	if promptText == nil then
		warn(
			string.format(
				"[ExamService] %s question '%s' missing prompt/question; skipped",
				moduleName,
				id
			)
		)
		return nil
	end

	local rawOptions = rawQ.options
	if typeof(rawOptions) ~= "table" or #rawOptions < 2 then
		warn(
			string.format(
				"[ExamService] %s question '%s' has invalid options; skipped",
				moduleName,
				id
			)
		)
		return nil
	end

	local options: { string } = {}
	for optIdx = 1, #rawOptions do
		local opt = rawOptions[optIdx]
		if not isNonEmptyString(opt) then
			warn(
				string.format(
					"[ExamService] %s question '%s' options[%d] must be a non-empty string; skipped",
					moduleName,
					id,
					optIdx
				)
			)
			return nil
		end
		table.insert(options, opt :: string)
	end

	-- JSON packs store 0-based correct_index (0..3); convert to 1-based Luau index (1..4).
	local rawCorrectIndex = rawQ.correct_index
	if not isIntegerInRange(rawCorrectIndex, 0, #options - 1) then
		warn(
			string.format(
				"[ExamService] %s question '%s' has invalid 0-based correct_index; skipped",
				moduleName,
				id
			)
		)
		return nil
	end
	local correctIndex = (rawCorrectIndex :: number) + 1

	local explanation = ""
	if typeof(rawQ.explanation) == "string" then
		explanation = rawQ.explanation
	end

	local topic: string? = nil
	if isNonEmptyString(rawQ.topic) then
		topic = rawQ.topic :: string
	end

	local difficulty: string? = nil
	if isNonEmptyString(rawQ.difficulty) then
		difficulty = rawQ.difficulty :: string
	end

	local imageRef: string? = nil
	if isNonEmptyString(rawQ.image_ref) then
		imageRef = rawQ.image_ref :: string
	end

	local imageAlt: string? = nil
	if isNonEmptyString(rawQ.image_alt) then
		imageAlt = rawQ.image_alt :: string
	end

	local imageUrl: string? = nil
	if isNonEmptyString(rawQ.imageUrl) then
		imageUrl = rawQ.imageUrl :: string
	end

	local shuffleOptions = rawQ.shuffle_options ~= false

	return {
		data = {
			id = id :: string,
			question = promptText,
			options = options,
			correct_index = correctIndex,
			explanation = explanation,
			topic = topic,
			difficulty = difficulty,
			imageUrl = imageUrl,
			imageRef = imageRef,
			imageAlt = imageAlt,
		},
		shuffleOptions = shuffleOptions,
	}
end

local function parsePack(mod: ModuleScript): LoadedPack?
	local ok, raw = pcall(require, mod)
	if not ok then
		warn(
			string.format(
				"[ExamService] Failed to require %s: %s",
				mod:GetFullName(),
				tostring(raw)
			)
		)
		return nil
	end

	if typeof(raw) ~= "table" then
		warn(string.format("[ExamService] %s did not return a table; skipped", mod:GetFullName()))
		return nil
	end

	local grade = raw.grade
	if not isIntegerInRange(grade, Config.MIN_GRADE, Config.MAX_GRADE) then
		warn(string.format("[ExamService] %s has invalid grade; skipped", mod:GetFullName()))
		return nil
	end

	local semester = raw.semester
	if not isIntegerInRange(semester, 1, 2) then
		warn(string.format("[ExamService] %s has invalid semester; skipped", mod:GetFullName()))
		return nil
	end

	local subject = raw.subject
	if not isNonEmptyString(subject) then
		warn(string.format("[ExamService] %s missing valid subject; skipped", mod:GetFullName()))
		return nil
	end

	local rawExamType = if raw.exam_type ~= nil then raw.exam_type else raw.examType
	if not isValidExamType(rawExamType) then
		warn(string.format("[ExamService] %s has invalid exam_type; skipped", mod:GetFullName()))
		return nil
	end
	local examType = rawExamType :: Types.ExamType

	local examDef = EXAM_TYPE_DEFS[examType]
	if examDef ~= nil and examDef.onlyGrade ~= nil and grade ~= examDef.onlyGrade then
		warn(
			string.format(
				"[ExamService] %s uses '%s' outside grade %d; skipped",
				mod:GetFullName(),
				examType,
				examDef.onlyGrade
			)
		)
		return nil
	end

	local rawQuestions = raw.questions
	if typeof(rawQuestions) ~= "table" then
		warn(string.format("[ExamService] %s missing questions list; skipped", mod:GetFullName()))
		return nil
	end

	local questions: { LoadedQuestion } = {}
	local seenQuestionIds: { [string]: boolean } = {}
	for idx = 1, #rawQuestions do
		local parsed = parseQuestion(rawQuestions[idx], mod.Name, idx)
		if parsed ~= nil then
			if seenQuestionIds[parsed.data.id] then
				warn(
					string.format(
						"[ExamService] %s duplicate question id '%s'; skipped",
						mod.Name,
						parsed.data.id
					)
				)
			else
				seenQuestionIds[parsed.data.id] = true
				table.insert(questions, parsed)
			end
		end
	end

	if #questions == 0 then
		warn(string.format("[ExamService] %s has 0 valid questions; skipped", mod:GetFullName()))
		return nil
	end

	local subjectLabel = SUBJECT_LABELS[subject :: string] or (subject :: string)
	if isNonEmptyString(raw.subject_label) then
		subjectLabel = raw.subject_label :: string
	end

	local examTypeLabel = if examDef ~= nil then examDef.label else examType
	if isNonEmptyString(raw.exam_label) then
		examTypeLabel = raw.exam_label :: string
	end

	local packId = string.format(
		"k%d_%s_s%d_%s",
		grade :: number,
		subject :: string,
		semester :: number,
		examType
	)
	if isNonEmptyString(raw.pack_id) then
		packId = raw.pack_id :: string
	elseif isNonEmptyString(raw.packId) then
		packId = raw.packId :: string
	end

	local title = string.format(
		"%s - %s Kelas %d Sem %d",
		examTypeLabel,
		subjectLabel,
		grade :: number,
		semester :: number
	)
	if isNonEmptyString(raw.title) then
		title = raw.title :: string
	end

	local realMode = if typeof(raw.real_mode) == "table" then raw.real_mode else nil
	local quickMode = if typeof(raw.quick_mode) == "table" then raw.quick_mode else nil

	local realQuestionCount = #questions
	if realMode ~= nil and isIntegerInRange(realMode.question_count, 1, 1000) then
		realQuestionCount = realMode.question_count :: number
	end

	local durationMinutes = DEFAULT_REAL_DURATION_MINUTES
	if realMode ~= nil and isIntegerInRange(realMode.duration_minutes, 1, 600) then
		durationMinutes = realMode.duration_minutes :: number
	elseif isIntegerInRange(raw.durationMinutes, 1, 600) then
		durationMinutes = raw.durationMinutes :: number
	end

	local quickQuestionCount = Config.QUICK_MODE.questionCount
	if quickMode ~= nil and isIntegerInRange(quickMode.question_count, 1, 1000) then
		quickQuestionCount = quickMode.question_count :: number
	end

	local quickDurationMinutes = getDefaultQuickDuration(grade :: number)
	if quickMode ~= nil and isIntegerInRange(quickMode.duration_minutes, 1, 600) then
		quickDurationMinutes = quickMode.duration_minutes :: number
	end

	return {
		packId = packId,
		grade = grade :: number,
		semester = semester :: number,
		subject = subject :: string,
		subjectLabel = subjectLabel,
		examType = examType,
		examTypeLabel = examTypeLabel,
		title = title,
		durationMinutes = durationMinutes,
		realQuestionCount = realQuestionCount,
		quickQuestionCount = quickQuestionCount,
		quickDurationMinutes = quickDurationMinutes,
		questions = questions,
	}
end

local function loadAllPacks()
	packsById = {}
	packsByKey = {}
	orderedPacks = {}

	local folder = ServerStorage:FindFirstChild(QUESTIONS_FOLDER_NAME)
	if folder == nil then
		if not warnedMissingData then
			warnedMissingData = true
			warn(
				string.format(
					"[ExamService] ServerStorage.%s not found; exam catalog will be empty.",
					QUESTIONS_FOLDER_NAME
				)
			)
		end
		return
	end

	local modules: { ModuleScript } = {}
	collectModuleScripts(folder, modules)

	if #modules == 0 then
		if not warnedMissingData then
			warnedMissingData = true
			warn(
				string.format(
					"[ExamService] ServerStorage.%s contains no question packs yet.",
					QUESTIONS_FOLDER_NAME
				)
			)
		end
		return
	end

	for _, mod in modules do
		local pack = parsePack(mod)
		if pack ~= nil then
			local key = makePackKey(pack.grade, pack.semester, pack.subject, pack.examType)
			if packsById[pack.packId] ~= nil then
				warn(
					string.format(
						"[ExamService] Duplicate packId '%s' in %s; skipped",
						pack.packId,
						mod:GetFullName()
					)
				)
				continue
			end
			if packsByKey[key] ~= nil then
				warn(
					string.format(
						"[ExamService] Duplicate pack key '%s' in %s; skipped",
						key,
						mod:GetFullName()
					)
				)
				continue
			end
			packsById[pack.packId] = pack
			packsByKey[key] = pack
			table.insert(orderedPacks, pack)
		end
	end

	table.sort(orderedPacks, function(a: LoadedPack, b: LoadedPack): boolean
		if a.grade ~= b.grade then
			return a.grade < b.grade
		end
		if a.semester ~= b.semester then
			return a.semester < b.semester
		end
		if a.examType ~= b.examType then
			return a.examType < b.examType
		end
		return a.subject < b.subject
	end)
end

local function fireNotice(player: Player, payload: { [string]: any })
	if remotesRef ~= nil and remotesRef.ExamNotice ~= nil then
		remotesRef.ExamNotice:FireClient(player, payload)
	end
end

local function shuffleIndices(count: number): { number }
	local indices: { number } = {}
	for i = 1, count do
		indices[i] = i
	end
	for i = count, 2, -1 do
		local j = rng:NextInteger(1, i)
		indices[i], indices[j] = indices[j], indices[i]
	end
	return indices
end

local function getKoperasiXpBonus(userId: number): number
	local koperasiModule = if script.Parent ~= nil
		then script.Parent:FindFirstChild("KoperasiService")
		else nil
	if koperasiModule == nil or not koperasiModule:IsA("ModuleScript") then
		return 0
	end
	local okReq, koperasiService = pcall(require, koperasiModule)
	if
		not okReq
		or typeof(koperasiService) ~= "table"
		or typeof(koperasiService.getStudyBonus) ~= "function"
	then
		return 0
	end
	local okBonus, bonusRes = pcall(koperasiService.getStudyBonus, userId)
	if not okBonus then
		return 0
	end
	local rawXpBonus = if typeof(bonusRes) == "number"
		then bonusRes
		elseif typeof(bonusRes) == "table" and typeof(bonusRes.xpBonus) == "number"
			then bonusRes.xpBonus
		else 0
	if rawXpBonus ~= rawXpBonus or math.abs(rawXpBonus) == math.huge then
		return 0
	end
	return math.clamp(rawXpBonus, 0, MAX_KOPERASI_XP_BONUS)
end

local ExamService = {}

function ExamService.getCatalog(gradeFilter: number?): { Types.ExamCatalogEntry }
	local filterGrade: number? = nil
	if gradeFilter ~= nil and isIntegerInRange(gradeFilter, Config.MIN_GRADE, Config.MAX_GRADE) then
		filterGrade = gradeFilter
	end

	local entries: { Types.ExamCatalogEntry } = {}
	for _, pack in orderedPacks do
		if filterGrade ~= nil and pack.grade ~= filterGrade then
			continue
		end
		table.insert(entries, {
			packId = pack.packId,
			grade = pack.grade,
			semester = pack.semester,
			subject = pack.subject,
			subjectLabel = pack.subjectLabel,
			examType = pack.examType,
			examTypeLabel = pack.examTypeLabel,
			title = pack.title,
			questionCount = #pack.questions,
			durationMinutes = pack.durationMinutes,
			quickQuestionCount = math.min(pack.quickQuestionCount, #pack.questions),
			quickDurationMinutes = pack.quickDurationMinutes,
		})
	end

	return entries
end

function ExamService.startExam(
	player: Player,
	req: Types.ExamRequest
): (boolean, Types.ExamSessionPayload | string)
	if not checkCooldown(player, "StartExam") then
		return false, "Terlalu cepat. Mohon tunggu sebentar sebelum mencoba lagi."
	end

	if typeof(req) ~= "table" then
		return false, "Permintaan ujian tidak valid."
	end

	local grade = req.grade
	if not isIntegerInRange(grade, Config.MIN_GRADE, Config.MAX_GRADE) then
		return false, "Kelas harus berupa angka 1 sampai 6."
	end

	local semester = req.semester
	if not isIntegerInRange(semester, 1, 2) then
		return false, "Semester harus 1 atau 2."
	end

	local subject = req.subject
	if not isNonEmptyString(subject) then
		return false, "Mata pelajaran tidak valid."
	end

	local examType = req.examType
	if not isValidExamType(examType) then
		return false, "Jenis ujian tidak valid."
	end

	if examType == "aspd_tka" and grade ~= 6 then
		return false, "Try Out / TKA / TKAD (ASPD) hanya tersedia untuk Kelas 6."
	end

	local mode: any = req.mode
	if not isValidExamMode(mode) then
		return false, "Mode ujian harus 'quick', 'quick_5', atau 'real'."
	end

	local pack = packsByKey[makePackKey(grade, semester, subject, examType)]
	if pack == nil then
		return false, "Paket soal belum tersedia untuk pilihan ini."
	end

	local totalAvailable = #pack.questions
	if totalAvailable == 0 then
		return false, "Paket soal ini belum memiliki pertanyaan."
	end

	local targetCount = if mode == "quick_5"
		then QUICK_5_QUESTION_COUNT
		elseif mode == "quick" then pack.quickQuestionCount
		else pack.realQuestionCount
	local pickCount = math.min(targetCount, totalAvailable)
	local pickedOrder = shuffleIndices(totalAvailable)

	local sessionItems: { SessionItem } = {}
	local clientQuestions: { Types.ClientQuestion } = {}

	for idx = 1, pickCount do
		local loadedQ = pack.questions[pickedOrder[idx]]
		local q = loadedQ.data
		local optionsCopy = table.clone(q.options)
		local correctIndex = q.correct_index

		if loadedQ.shuffleOptions then
			for i = #optionsCopy, 2, -1 do
				local j = rng:NextInteger(1, i)
				optionsCopy[i], optionsCopy[j] = optionsCopy[j], optionsCopy[i]
				if correctIndex == i then
					correctIndex = j
				elseif correctIndex == j then
					correctIndex = i
				end
			end
		end

		table.insert(sessionItems, {
			questionId = q.id,
			question = q.question,
			options = optionsCopy,
			correctIndex = correctIndex,
			explanation = q.explanation,
		})

		-- Never send correct_index or explanation to the client before submission.
		table.insert(clientQuestions, {
			id = q.id,
			question = q.question,
			options = table.clone(optionsCopy),
			topic = q.topic,
			difficulty = q.difficulty,
			imageUrl = q.imageUrl,
			imageRef = q.imageRef,
			imageAlt = q.imageAlt,
		})
	end

	local durationMinutes = if mode == "quick_5"
		then QUICK_5_DURATION_MINUTES
		elseif mode == "quick" then pack.quickDurationMinutes
		else pack.durationMinutes
	local durationSeconds = durationMinutes * 60
	local startedAt = os.time()
	local endsAt = startedAt + durationSeconds
	local sessionId = HttpService:GenerateGUID(false)

	activeSessions[player.UserId] = {
		sessionId = sessionId,
		player = player,
		packId = pack.packId,
		title = pack.title,
		grade = pack.grade,
		semester = pack.semester,
		subject = pack.subject,
		examType = pack.examType,
		mode = mode,
		startedAt = startedAt,
		durationSeconds = durationSeconds,
		endsAt = endsAt,
		items = sessionItems,
		submitted = false,
	}

	fireNotice(player, {
		kind = "start",
		sessionId = sessionId,
		title = pack.title,
		message = string.format(
			"Selamat mengerjakan %s (%d soal, %d menit). Baca soal dengan teliti dan semoga sukses!",
			pack.title,
			pickCount,
			durationMinutes
		),
	})

	local payload: Types.ExamSessionPayload = {
		sessionId = sessionId,
		packId = pack.packId,
		title = pack.title,
		grade = pack.grade,
		semester = pack.semester,
		subject = pack.subject,
		examType = pack.examType,
		mode = mode,
		startedAt = startedAt,
		endsAt = endsAt,
		durationSeconds = durationSeconds,
		questions = clientQuestions,
	}

	return true, payload
end

function ExamService.submitExam(
	player: Player,
	sessionId: string,
	answers: { [string]: number }
): (boolean, Types.ExamResultPayload | string)
	if not checkCooldown(player, "SubmitExam") then
		return false, "Terlalu cepat. Mohon tunggu sebentar sebelum mencoba lagi."
	end

	if not isNonEmptyString(sessionId) then
		return false, "ID sesi ujian tidak valid."
	end

	local session = activeSessions[player.UserId]
	if session == nil or session.player ~= player or session.sessionId ~= sessionId then
		return false, "Sesi ujian tidak ditemukan atau sudah berakhir."
	end

	if session.submitted then
		return false, "Ujian ini sudah dikumpulkan sebelumnya."
	end

	local answersMap: { [string]: any } = {}
	if answers ~= nil then
		if typeof(answers) ~= "table" then
			return false, "Format jawaban tidak valid."
		end
		answersMap = answers :: { [string]: any }
	end

	-- Clear session before yielding into persistence to prevent double-submit races.
	session.submitted = true
	activeSessions[player.UserId] = nil

	local correctCount = 0
	local review: { Types.ExamReviewItem } = {}

	for _, item in session.items do
		local rawSelected = answersMap[item.questionId]
		local selectedIndex: number? = nil
		if isIntegerInRange(rawSelected, 1, #item.options) then
			selectedIndex = rawSelected :: number
		end

		local isCorrect = selectedIndex == item.correctIndex
		if isCorrect then
			correctCount += 1
		end

		table.insert(review, {
			questionId = item.questionId,
			question = item.question,
			options = table.clone(item.options),
			selectedIndex = selectedIndex,
			correctIndex = item.correctIndex,
			isCorrect = isCorrect,
			explanation = item.explanation,
		})
	end

	local totalCount = #session.items
	local score = if totalCount > 0 then math.round((correctCount / totalCount) * 100) else 0
	local passed = score >= PASSING_SCORE
	local submittedAt = os.time()
	local timedOut = session.endsAt > 0
		and submittedAt > (session.endsAt + SUBMIT_NETWORK_GRACE_SECONDS)
	local elapsedSeconds = math.max(0, submittedAt - session.startedAt)

	local result: Types.ExamResultPayload = {
		sessionId = session.sessionId,
		packId = session.packId,
		title = session.title,
		grade = session.grade,
		semester = session.semester,
		subject = session.subject,
		examType = session.examType,
		mode = session.mode :: any,
		score = score,
		correctCount = correctCount,
		totalCount = totalCount,
		elapsedSeconds = elapsedSeconds,
		submittedAt = submittedAt,
		passed = passed,
		isNewBest = false,
		unlockedAchievements = {},
		review = review,
	}
	local resultAny: any = result
	resultAny.timedOut = timedOut

	if reportServiceRef ~= nil and typeof(reportServiceRef.recordExamResult) == "function" then
		local ok, ret1, ret2 = pcall(reportServiceRef.recordExamResult, player, result)
		if not ok then
			warn(string.format("[ExamService] recordExamResult failed: %s", tostring(ret1)))
		elseif typeof(ret1) == "boolean" then
			result.isNewBest = ret1
			if typeof(ret2) == "table" then
				result.unlockedAchievements = ret2 :: { string }
			end
		elseif typeof(ret1) == "table" then
			if typeof(ret1.isNewBest) == "boolean" then
				result.isNewBest = ret1.isNewBest
			end
			if typeof(ret1.unlockedAchievements) == "table" then
				result.unlockedAchievements = ret1.unlockedAchievements :: { string }
			end
		end
	end

	local economyModule = if script.Parent ~= nil
		then script.Parent:FindFirstChild("EconomyService")
		else nil
	if economyModule ~= nil and economyModule:IsA("ModuleScript") then
		local okReq, economyService = pcall(require, economyModule)
		if
			okReq
			and typeof(economyService) == "table"
			and typeof(economyService.awardActivity) == "function"
		then
			local coinsReward = math.clamp(math.floor(10 + score * 0.15), 10, 25)
			local starsReward = if score >= 70 then 1 else 0
			local okAward, awardErr = pcall(
				economyService.awardActivity,
				player.UserId,
				"exam_" .. session.mode,
				coinsReward,
				starsReward,
				5
			)
			if not okAward then
				warn(string.format("[ExamService] awardActivity failed: %s", tostring(awardErr)))
			end
		elseif not okReq then
			warn(
				string.format(
					"[ExamService] Failed to require EconomyService: %s",
					tostring(economyService)
				)
			)
		end
	end

	local progressionModule = if script.Parent ~= nil
		then script.Parent:FindFirstChild("ProgressionService")
		else nil
	if progressionModule ~= nil and progressionModule:IsA("ModuleScript") then
		local okProg, progressionService = pcall(require, progressionModule)
		if
			okProg
			and typeof(progressionService) == "table"
			and typeof(progressionService.recordExamOutcome) == "function"
		then
			local okRecord, recordErr = pcall(
				progressionService.recordExamOutcome,
				player.UserId,
				score,
				session.grade,
				session.examType
			)
			if not okRecord then
				warn(
					string.format(
						"[ExamService] recordExamOutcome failed: %s",
						tostring(recordErr)
					)
				)
			else
				local xpBonus = getKoperasiXpBonus(player.UserId)
				if xpBonus > 0 and typeof(progressionService.addXp) == "function" then
					local baseXp = Config.XP_LEVEL_CONFIG.examBaseXp + math.floor(score * 0.5)
					local bonusXp = math.floor(baseXp * xpBonus + 0.5)
					if bonusXp > 0 then
						local okBonus, bonusErr = pcall(
							progressionService.addXp,
							player.UserId,
							bonusXp,
							"koperasi_exam_bonus"
						)
						if not okBonus then
							warn(
								string.format(
									"[ExamService] addXp(koperasi_exam_bonus) failed: %s",
									tostring(bonusErr)
								)
							)
						end
					end
				end
			end
		elseif not okProg then
			warn(
				string.format(
					"[ExamService] Failed to require ProgressionService: %s",
					tostring(progressionService)
				)
			)
		end
	end

	local dailyRecorded = false
	local dailyModule = if script.Parent ~= nil
		then script.Parent:FindFirstChild("DailyChallengeService")
		else nil
	if dailyModule ~= nil and dailyModule:IsA("ModuleScript") then
		local okDaily, dailyService = pcall(require, dailyModule)
		if
			okDaily
			and typeof(dailyService) == "table"
			and typeof(dailyService.recordCompletion) == "function"
		then
			local okRec, recErr = pcall(dailyService.recordCompletion, player.UserId, score)
			if okRec then
				dailyRecorded = true
			else
				warn(
					string.format(
						"[ExamService] recordCompletion failed: %s",
						tostring(recErr)
					)
				)
			end
		elseif not okDaily then
			warn(
				string.format(
					"[ExamService] Failed to require DailyChallengeService: %s",
					tostring(dailyService)
				)
			)
		end
	end
	if not dailyRecorded then
		local questModule = if script.Parent ~= nil
			then script.Parent:FindFirstChild("QuestService")
			else nil
		if questModule ~= nil and questModule:IsA("ModuleScript") then
			local okQuest, questService = pcall(require, questModule)
			if
				okQuest
				and typeof(questService) == "table"
				and typeof(questService.recordEvent) == "function"
			then
				local okEvt, evtErr = pcall(
					questService.recordEvent,
					player.UserId,
					"exam_done",
					session.examType,
					1
				)
				if not okEvt then
					warn(
						string.format(
							"[ExamService] recordEvent(exam_done) failed: %s",
							tostring(evtErr)
						)
					)
				end
			end
		end
	end

	if score >= 60 then
		local clubModule = if script.Parent ~= nil
			then script.Parent:FindFirstChild("ClubService")
			else nil
		if clubModule ~= nil and clubModule:IsA("ModuleScript") then
			local okClub, clubService = pcall(require, clubModule)
			if
				okClub
				and typeof(clubService) == "table"
				and typeof(clubService.addPoints) == "function"
			then
				local clubPoints = if score >= 85 then 20 else 10
				local okAdd, addErr = pcall(
					clubService.addPoints,
					player.UserId,
					clubPoints,
					"exam_finish"
				)
				if not okAdd then
					warn(string.format("[ExamService] addPoints failed: %s", tostring(addErr)))
				end
			elseif not okClub then
				warn(
					string.format(
						"[ExamService] Failed to require ClubService: %s",
						tostring(clubService)
					)
				)
			end
		end
	end

	local closingMessage = if passed
		then string.format(
			"Terima kasih telah menyelesaikan %s! Nilaimu %d/100 (Lulus). Pertahankan prestasimu!",
			session.title,
			score
		)
		else string.format(
			"Terima kasih telah menyelesaikan %s! Nilaimu %d/100. Ayo pelajari pembahasan dan coba lagi!",
			session.title,
			score
		)

	fireNotice(player, {
		kind = "finish",
		sessionId = session.sessionId,
		title = session.title,
		score = score,
		passed = passed,
		timedOut = timedOut,
		message = closingMessage,
	})

	return true, result
end

function ExamService.init(reportService: any, remotes: any): ()
	reportServiceRef = reportService
	remotesRef = remotes

	loadAllPacks()

	if not playerRemovingConnected then
		playerRemovingConnected = true
		Players.PlayerRemoving:Connect(function(player: Player)
			activeSessions[player.UserId] = nil
			lastCallAt[player.UserId] = nil
		end)
	end

	if remotes ~= nil then
		remotes.GetExamCatalog.OnServerInvoke = function(player: Player, gradeFilter: number?)
			if not checkCooldown(player, "GetExamCatalog") then
				return nil
			end
			if typeof(gradeFilter) == "number" then
				return ExamService.getCatalog(gradeFilter)
			end
			return ExamService.getCatalog(nil)
		end

		remotes.StartExam.OnServerInvoke = function(player: Player, req: Types.ExamRequest)
			return ExamService.startExam(player, req)
		end

		remotes.SubmitExam.OnServerInvoke = function(
			player: Player,
			sessionId: string,
			answers: { [string]: number }
		)
			return ExamService.submitExam(player, sessionId, answers)
		end
	end
end

return ExamService
