--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type ServerDuelQuestion = {
	id: string,
	client: Types.DuelQuestionClient,
	correctIndex: number,
	explanation: string,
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
	difficulty: string,
	shuffleOptions: boolean,
}

local QUESTIONS_FOLDER_NAME = "QuestionsData"
local MIN_OPTIONS = 2
local MAX_OPTIONS = 4
local DEFAULT_TOPIC = "Umum"
local DEFAULT_DIFFICULTY = "medium"
local DEFAULT_TIME_LIMIT_SECONDS = Config.DUEL_CONFIG.roundSeconds

local BASE_CORRECT_SCORE = 100
local MAX_SPEED_BONUS = 50
local ANSWER_GRACE_SECONDS = 0.75

local FALLBACK_QUESTIONS: { NormalizedQuestion } = {
	{
		id = "fb_mtk_01",
		prompt = "Hasil dari 7 x 8 adalah ...",
		options = { "54", "56", "63", "48" },
		correctIndex = 2,
		explanation = "7 dikali 8 sama dengan 56.",
		topic = "Perkalian",
		grade = 3,
		subject = "matematika",
		difficulty = "easy",
		shuffleOptions = true,
	},
	{
		id = "fb_mtk_02",
		prompt = "Pecahan yang senilai dengan 1/2 adalah ...",
		options = { "2/4", "2/3", "3/4", "1/4" },
		correctIndex = 1,
		explanation = "Pembilang dan penyebut 1/2 dikali 2 menghasilkan 2/4.",
		topic = "Pecahan",
		grade = 4,
		subject = "matematika",
		difficulty = "medium",
		shuffleOptions = true,
	},
	{
		id = "fb_bind_01",
		prompt = "Sinonim kata 'rajin' adalah ...",
		options = { "Malas", "Giat", "Lelah", "Cepat" },
		correctIndex = 2,
		explanation = "Sinonim adalah kata yang memiliki arti sama. Rajin bersinonim dengan giat.",
		topic = "Sinonim",
		grade = 3,
		subject = "bahasa_indonesia",
		difficulty = "easy",
		shuffleOptions = true,
	},
	{
		id = "fb_bind_02",
		prompt = "Lawan kata (antonim) dari 'tinggi' adalah ...",
		options = { "Besar", "Panjang", "Rendah", "Lebar" },
		correctIndex = 3,
		explanation = "Antonim kata tinggi adalah rendah.",
		topic = "Antonim",
		grade = 4,
		subject = "bahasa_indonesia",
		difficulty = "medium",
		shuffleOptions = true,
	},
	{
		id = "fb_ipas_01",
		prompt = "Bagian tumbuhan yang menjadi tempat utama fotosintesis adalah ...",
		options = { "Akar", "Batang", "Bunga", "Daun" },
		correctIndex = 4,
		explanation = "Daun mengandung klorofil yang digunakan untuk proses fotosintesis.",
		topic = "Fotosintesis",
		grade = 4,
		subject = "ipas",
		difficulty = "easy",
		shuffleOptions = true,
	},
	{
		id = "fb_ipas_02",
		prompt = "Planet yang terletak paling dekat dengan Matahari adalah ...",
		options = { "Merkurius", "Venus", "Bumi", "Mars" },
		correctIndex = 1,
		explanation = "Merkurius adalah planet pertama dan paling dekat dengan Matahari.",
		topic = "Tata Surya",
		grade = 5,
		subject = "ipas",
		difficulty = "medium",
		shuffleOptions = true,
	},
	{
		id = "fb_ppkn_01",
		prompt = "Simbol sila pertama Pancasila adalah ...",
		options = { "Rantai", "Pohon beringin", "Bintang", "Kepala banteng" },
		correctIndex = 3,
		explanation = "Sila pertama Ketuhanan Yang Maha Esa dilambangkan dengan bintang.",
		topic = "Simbol Pancasila",
		grade = 3,
		subject = "pendidikan_pancasila",
		difficulty = "easy",
		shuffleOptions = true,
	},
	{
		id = "fb_bjw_01",
		prompt = "Tembung 'makan' ing basa Jawa krama alus yaiku ...",
		options = { "Turu", "Dhahar", "Mlaku", "Lunga" },
		correctIndex = 2,
		explanation = "Ing basa Jawa krama alus, 'makan' diarani dhahar.",
		topic = "Basa Krama",
		grade = 4,
		subject = "bahasa_jawa",
		difficulty = "medium",
		shuffleOptions = true,
	},
}

local rng = Random.new()
local questionBank: { NormalizedQuestion } = {}
local loaded = false
local started = false

local function isFiniteNumber(value: any): boolean
	return typeof(value) == "number"
		and value == value
		and value ~= math.huge
		and value ~= -math.huge
end

local function isIntegerInRange(value: any, minVal: number, maxVal: number): boolean
	return isFiniteNumber(value)
		and value == math.floor(value)
		and value >= minVal
		and value <= maxVal
end

local function isNonEmptyString(value: any): boolean
	return typeof(value) == "string" and string.match(value, "%S") ~= nil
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

local function parseQuestion(
	rawQ: any,
	packId: string,
	packGrade: number,
	packSubject: string,
	index: number
): NormalizedQuestion?
	if typeof(rawQ) ~= "table" then
		return nil
	end

	local id = if isNonEmptyString(rawQ.id)
		then rawQ.id :: string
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
	if typeof(rawOptions) ~= "table" then
		return nil
	end

	local optionCount = #rawOptions
	if optionCount < MIN_OPTIONS or optionCount > MAX_OPTIONS then
		return nil
	end

	local options: { string } = {}
	for optIdx = 1, optionCount do
		local opt = rawOptions[optIdx]
		if not isNonEmptyString(opt) then
			return nil
		end
		table.insert(options, opt :: string)
	end

	-- JSON packs store 0-based correct_index; Luau packs may provide 1-based correctIndex.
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

	local explanation = if typeof(rawQ.explanation) == "string" then rawQ.explanation else ""
	local topic = if isNonEmptyString(rawQ.topic) then rawQ.topic :: string else DEFAULT_TOPIC
	local grade = if isIntegerInRange(rawQ.grade, Config.MIN_GRADE, Config.MAX_GRADE)
		then rawQ.grade :: number
		else packGrade
	local subject = if isNonEmptyString(rawQ.subject) then rawQ.subject :: string else packSubject
	local difficulty = DEFAULT_DIFFICULTY
	if isNonEmptyString(rawQ.difficulty) then
		difficulty = rawQ.difficulty :: string
	end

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
)
	local ok, raw = pcall(require, mod)
	if not ok then
		warn(
			string.format(
				"[DuelQuestionProvider] Failed to require %s: %s",
				mod:GetFullName(),
				tostring(raw)
			)
		)
		return
	end

	if typeof(raw) ~= "table" then
		return
	end

	local grade = raw.grade
	if not isIntegerInRange(grade, Config.MIN_GRADE, Config.MAX_GRADE) then
		return
	end

	local subject = raw.subject
	if not isNonEmptyString(subject) then
		return
	end

	local rawQuestions = raw.questions
	if typeof(rawQuestions) ~= "table" then
		return
	end

	local packId = mod.Name
	if isNonEmptyString(raw.packId) then
		packId = raw.packId :: string
	elseif isNonEmptyString(raw.pack_id) then
		packId = raw.pack_id :: string
	end

	for idx = 1, #rawQuestions do
		local normalized = parseQuestion(
			rawQuestions[idx],
			packId,
			grade :: number,
			subject :: string,
			idx
		)
		if normalized ~= nil and not seenIds[normalized.id] then
			seenIds[normalized.id] = true
			table.insert(out, normalized)
		end
	end
end

local function cloneFallbackBank(): { NormalizedQuestion }
	local out: { NormalizedQuestion } = {}
	for _, q in FALLBACK_QUESTIONS do
		table.insert(out, {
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
		})
	end
	return out
end

local function filterCandidates(
	grade: number?,
	subject: string?,
	usedIds: { [string]: boolean }?
): { NormalizedQuestion }
	local candidates: { NormalizedQuestion } = {}
	for _, q in questionBank do
		if usedIds ~= nil and usedIds[q.id] then
			continue
		end
		if grade ~= nil and q.grade ~= grade then
			continue
		end
		if subject ~= nil and q.subject ~= subject then
			continue
		end
		table.insert(candidates, q)
	end
	return candidates
end

local function selectNormalizedQuestion(
	grade: number,
	subject: string,
	usedIds: { [string]: boolean }?
): NormalizedQuestion
	local wantedGrade: number? = if isIntegerInRange(grade, Config.MIN_GRADE, Config.MAX_GRADE)
		then grade
		else nil
	local wantedSubject: string? = if isNonEmptyString(subject)
		and subject ~= "all"
		and subject ~= "*"
		then subject
		else nil

	local candidates = filterCandidates(wantedGrade, wantedSubject, usedIds)
	if #candidates == 0 and wantedGrade ~= nil and wantedSubject ~= nil then
		candidates = filterCandidates(nil, wantedSubject, usedIds)
	end
	if #candidates == 0 and wantedGrade ~= nil then
		candidates = filterCandidates(wantedGrade, nil, usedIds)
	end
	if #candidates == 0 then
		candidates = filterCandidates(nil, nil, usedIds)
	end
	if #candidates == 0 then
		candidates = filterCandidates(wantedGrade, wantedSubject, nil)
	end
	if #candidates == 0 and wantedSubject ~= nil then
		candidates = filterCandidates(nil, wantedSubject, nil)
	end
	if #candidates == 0 and wantedGrade ~= nil then
		candidates = filterCandidates(wantedGrade, nil, nil)
	end
	if #candidates == 0 then
		candidates = questionBank
	end

	return candidates[rng:NextInteger(1, #candidates)]
end

local DuelQuestionProvider = {}

function DuelQuestionProvider.loadQuestions(): number
	local nextBank: { NormalizedQuestion } = {}
	local seenIds: { [string]: boolean } = {}

	local folder = ServerStorage:FindFirstChild(QUESTIONS_FOLDER_NAME)
	if folder ~= nil then
		local modules: { ModuleScript } = {}
		collectModuleScripts(folder, modules)
		for _, mod in modules do
			parsePack(mod, seenIds, nextBank)
		end
	end

	if #nextBank == 0 then
		warn(
			"[DuelQuestionProvider] No questions loaded from ServerStorage.QuestionsData; "
				.. "using curated fallback bank."
		)
		nextBank = cloneFallbackBank()
	end

	questionBank = nextBank
	loaded = true
	return #questionBank
end

function DuelQuestionProvider.start(): ()
	if started then
		return
	end
	started = true
	DuelQuestionProvider.loadQuestions()
end

function DuelQuestionProvider.pickRoundQuestion(
	grade: number,
	subject: string,
	usedIds: { [string]: boolean },
	roundIndex: number,
	timeLimitSeconds: number
): ServerDuelQuestion
	if not loaded or #questionBank == 0 then
		DuelQuestionProvider.loadQuestions()
	end

	local safeUsedIds: { [string]: boolean }? = if typeof(usedIds) == "table" then usedIds else nil
	local picked = selectNormalizedQuestion(grade, subject, safeUsedIds)
	if safeUsedIds ~= nil then
		safeUsedIds[picked.id] = true
	end

	local optionsCopy = table.clone(picked.options)
	local correctIndex = picked.correctIndex

	if picked.shuffleOptions then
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

	local safeRoundIndex = if isFiniteNumber(roundIndex) and roundIndex >= 1
		then math.floor(roundIndex)
		else 1
	local safeTimeLimit = if isFiniteNumber(timeLimitSeconds) and timeLimitSeconds > 0
		then timeLimitSeconds
		else DEFAULT_TIME_LIMIT_SECONDS

	local clientPayload: Types.DuelQuestionClient = {
		index = safeRoundIndex,
		prompt = picked.prompt,
		options = optionsCopy,
		topic = picked.topic,
		grade = picked.grade,
		subject = picked.subject,
		difficulty = picked.difficulty,
		timeLimitSeconds = safeTimeLimit,
	}

	return {
		id = picked.id,
		client = clientPayload,
		correctIndex = correctIndex,
		explanation = picked.explanation,
	}
end

function DuelQuestionProvider.scoreAnswer(
	correctIndex: number,
	answerIndex: number,
	elapsedSeconds: number,
	timeLimitSeconds: number
): (boolean, number)
	if not isIntegerInRange(correctIndex, 1, MAX_OPTIONS) then
		return false, 0
	end
	if not isIntegerInRange(answerIndex, 1, MAX_OPTIONS) then
		return false, 0
	end
	if not isFiniteNumber(elapsedSeconds) or not isFiniteNumber(timeLimitSeconds) then
		return false, 0
	end
	if timeLimitSeconds <= 0 then
		return false, 0
	end
	if elapsedSeconds > (timeLimitSeconds + ANSWER_GRACE_SECONDS) then
		return false, 0
	end
	if answerIndex ~= correctIndex then
		return false, 0
	end

	local clampedElapsed = math.clamp(elapsedSeconds, 0, timeLimitSeconds)
	local speedRatio = math.clamp(1 - (clampedElapsed / timeLimitSeconds), 0, 1)
	local speedBonus = math.floor(speedRatio * MAX_SPEED_BONUS)
	return true, BASE_CORRECT_SCORE + speedBonus
end

function DuelQuestionProvider.toClientQuestion(q: ServerDuelQuestion): Types.DuelQuestionClient
	return {
		index = q.client.index,
		prompt = q.client.prompt,
		options = table.clone(q.client.options),
		topic = q.client.topic,
		grade = q.client.grade,
		subject = q.client.subject,
		difficulty = q.client.difficulty,
		timeLimitSeconds = q.client.timeLimitSeconds,
	}
end

return DuelQuestionProvider
