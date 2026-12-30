--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type ServiceDeps = {
	remotes: any?,
	dataPersistence: any?,
	economyService: any?,
	progressionService: any?,
	clubService: any?,
	reportService: any?,
}

type ServerMiniGameQuestion = {
	id: string,
	gameId: Types.MiniGameId,
	grade: number,
	prompt: string,
	options: { string },
	correctIndex: number,
	hint: string?,
	explanation: string,
}

type ActiveSession = {
	sessionId: string,
	userId: number,
	gameId: Types.MiniGameId,
	grade: number,
	questions: { ServerMiniGameQuestion },
	questionIndex: number,
	score: number,
	correctCount: number,
	combo: number,
	maxCombo: number,
	startedAt: number,
	rewardEligible: boolean,
}

local MINIGAME_CONFIG = Config.MINIGAME_CONFIG
local QUESTIONS_PER_SESSION = MINIGAME_CONFIG.questionsPerSession
local DAILY_REWARD_CAP = MINIGAME_CONFIG.dailyRewardCapPerGame
local SESSION_COOLDOWN_SEC = MINIGAME_CONFIG.sessionCooldownSec
local COIN_PER_CORRECT = MINIGAME_CONFIG.coinPerCorrect
local XP_PER_CORRECT = MINIGAME_CONFIG.xpPerCorrect
local CLUB_POINTS_PER_FINISH = MINIGAME_CONFIG.clubPointsPerFinish
local COMBO_BONUS_CAP = MINIGAME_CONFIG.comboBonusCap

local BASE_POINTS_PER_CORRECT = 10
local SESSION_TTL_SEC = 600
local MASTER_BADGE_ID = "master_minigame"
local MASTER_BADGE_PLAYS = 10
local DATA_FOLDER_NAME = "MiniGamesData"
local DATA_ITEM_NAME = "minigames_v5"
local MIN_EXPLANATION_LEN = 25

local VALID_GAME_IDS: { [string]: boolean } = {}
local gameNameById: { [string]: string } = {}
for _, gameDef in ipairs(MINIGAME_CONFIG.games) do
	VALID_GAME_IDS[gameDef.id] = true
	gameNameById[gameDef.id] = gameDef.name
end

-- Compact embedded fallback (4 questions per game) used when ServerStorage data is absent.
local FALLBACK_QUESTIONS: { ServerMiniGameQuestion } = {
	{
		id = "fb_aj_01",
		gameId = "aksara_jawa",
		grade = 1,
		prompt = "Aksara Jawa nglegena 'ꦲ' dibaca ...",
		options = { "ha", "na", "ca", "ra" },
		correctIndex = 0,
		hint = "Huruf pertama urutan dentawyanjana.",
		explanation = "Aksara 'ꦲ' merupakan huruf pertama carakan Jawa yang dibaca ha atau a.",
	},
	{
		id = "fb_aj_02",
		gameId = "aksara_jawa",
		grade = 2,
		prompt = "Aksara Jawa nglegena 'ꦤ' dibaca ...",
		options = { "ka", "na", "da", "ta" },
		correctIndex = 1,
		hint = "Tepat setelah huruf ha dalam carakan.",
		explanation = "Dalam urutan ha-na-ca-ra-ka, aksara 'ꦤ' menempati posisi kedua (na).",
	},
	{
		id = "fb_aj_03",
		gameId = "aksara_jawa",
		grade = 3,
		prompt = "Sandhangan wulu pada aksara Jawa mengubah vokal menjadi ...",
		options = { "u", "e", "i", "o" },
		correctIndex = 2,
		hint = "Lingkaran kecil di atas aksara utama.",
		explanation = "Sandhangan wulu ditulis di atas aksara untuk menghasilkan bunyi vokal i.",
	},
	{
		id = "fb_aj_04",
		gameId = "aksara_jawa",
		grade = 4,
		prompt = "Sandhangan panyigeg untuk bunyi akhir '-ng' adalah ...",
		options = { "layar", "wignyan", "pangkon", "cecak" },
		correctIndex = 3,
		hint = "Bentuknya kecil menyerupai koma di atas.",
		explanation = "Cecak diletakkan di atas aksara untuk menambahkan bunyi sengau -ng.",
	},
	{
		id = "fb_ms_01",
		gameId = "math_sprint",
		grade = 1,
		prompt = "Hasil dari 7 + 5 adalah ...",
		options = { "12", "11", "13", "14" },
		correctIndex = 0,
		hint = "Lengkapi 7 menjadi 10 lalu tambah sisanya.",
		explanation = "7 ditambah 3 menjadi 10, lalu ditambah 2 lagi sehingga hasilnya 12.",
	},
	{
		id = "fb_ms_02",
		gameId = "math_sprint",
		grade = 2,
		prompt = "Hasil perkalian 6 × 4 adalah ...",
		options = { "20", "24", "22", "26" },
		correctIndex = 1,
		hint = "Jumlahkan angka 6 sebanyak empat kali.",
		explanation = "6 × 4 = 6 + 6 + 6 + 6 = 24 pada perkalian bilangan cacah dasar.",
	},
	{
		id = "fb_ms_03",
		gameId = "math_sprint",
		grade = 3,
		prompt = "Hasil pembagian 56 ÷ 8 adalah ...",
		options = { "6", "8", "7", "9" },
		correctIndex = 2,
		hint = "Cari bilangan yang dikali 8 menjadi 56.",
		explanation = "Karena 8 × 7 = 56, maka hasil pembagian 56 ÷ 8 sama dengan 7.",
	},
	{
		id = "fb_ms_04",
		gameId = "math_sprint",
		grade = 4,
		prompt = "Hasil dari 1/2 + 1/4 adalah ...",
		options = { "2/6", "1/4", "2/4", "3/4" },
		correctIndex = 3,
		hint = "Samakan kedua penyebut menjadi 4.",
		explanation = "Ubah 1/2 menjadi 2/4, lalu 2/4 ditambah 1/4 menghasilkan pecahan 3/4.",
	},
	{
		id = "fb_ip_01",
		gameId = "ipas_chain",
		grade = 1,
		prompt = "Bagian tumbuhan yang menyerap air dari tanah adalah ...",
		options = { "akar", "daun", "bunga", "buah" },
		correctIndex = 0,
		hint = "Tumbuh tersembunyi di dalam tanah.",
		explanation = "Akar menopang tumbuhan dan menyerap air beserta mineral dari tanah.",
	},
	{
		id = "fb_ip_02",
		gameId = "ipas_chain",
		grade = 2,
		prompt = "Perubahan wujud dari air cair menjadi es batu disebut ...",
		options = { "mencair", "membeku", "menguap", "menyublim" },
		correctIndex = 1,
		hint = "Terjadi saat air didinginkan di lemari es.",
		explanation = "Membeku adalah perubahan wujud dari cair ke padat karena melepas panas.",
	},
	{
		id = "fb_ip_03",
		gameId = "ipas_chain",
		grade = 3,
		prompt = "Perubahan energi saat kipas angin menyala adalah ...",
		options = {
			"listrik menjadi panas",
			"kimia menjadi gerak",
			"listrik menjadi gerak",
			"cahaya menjadi bunyi",
		},
		correctIndex = 2,
		hint = "Baling-baling berputar setelah dialiri listrik.",
		explanation = "Kipas angin mengubah energi listrik menjadi energi gerak "
			.. "pada baling-baling.",
	},
	{
		id = "fb_ip_04",
		gameId = "ipas_chain",
		grade = 4,
		prompt = "Gaya yang menarik benda jatuh ke tanah disebut ...",
		options = { "gaya gesek", "gaya magnet", "gaya pegas", "gaya gravitasi" },
		correctIndex = 3,
		hint = "Berasal dari tarikan massa planet Bumi.",
		explanation = "Gaya gravitasi Bumi menarik seluruh benda bermassa menuju pusat Bumi.",
	},
	{
		id = "fb_bs_01",
		gameId = "bind_spell",
		grade = 1,
		prompt = "Penulisan kata baku tempat membeli obat adalah ...",
		options = { "apotek", "apotik", "apoteek", "apotheek" },
		correctIndex = 0,
		hint = "Huruf kelima menggunakan vokal 'e'.",
		explanation = "Menurut KBBI, penulisan baku yang benar adalah apotek, bukan apotik.",
	},
	{
		id = "fb_bs_02",
		gameId = "bind_spell",
		grade = 2,
		prompt = "Antonim (lawan kata) dari 'luas' adalah ...",
		options = { "besar", "sempit", "panjang", "tinggi" },
		correctIndex = 1,
		hint = "Kebalikan dari ruangan yang lapang.",
		explanation = "Lawan kata dari luas atau lapang dalam Bahasa Indonesia adalah sempit.",
	},
	{
		id = "fb_bs_03",
		gameId = "bind_spell",
		grade = 3,
		prompt = "Penulisan kata baku yang tepat adalah ...",
		options = { "aktifitas", "activitas", "aktivitas", "aktipitas" },
		correctIndex = 2,
		hint = "Gunakan konsonan 'v' bukan 'f'.",
		explanation = "Berdasarkan KBBI, bentuk baku yang tepat adalah aktivitas memakai huruf v.",
	},
	{
		id = "fb_bs_04",
		gameId = "bind_spell",
		grade = 4,
		prompt = "Penulisan kata baku dari 'jadwal' kegiatan adalah ...",
		options = { "jadual", "jadwaal", "jatwal", "jadwal" },
		correctIndex = 3,
		hint = "Gunakan huruf 'w', bukan huruf 'u'.",
		explanation = "Bentuk baku dalam Bahasa Indonesia menurut KBBI adalah kata jadwal.",
	},
}

local MiniGameService = {}

local started = false
local bankLoaded = false
local depsRef: ServiceDeps = {}
local serviceCache: { [string]: any } = {}
local removingConn: RBXScriptConnection? = nil

local questionBankByGame: { [string]: { ServerMiniGameQuestion } } = {}
local activeSessions: { [number]: ActiveSession } = {}
local lastSessionAt: { [number]: number } = {}
local statsCache: { [number]: { [string]: Types.MiniGameStatsEntry } } = {}
local sessionSeq = 0
local rng = Random.new()

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function isValidPlayer(player: any): boolean
	return typeof(player) == "Instance"
		and player:IsA("Player")
		and isFiniteNumber(player.UserId)
		and player.UserId > 0
end

local function getUtcDayKey(nowTime: number?): string
	local ts = if nowTime ~= nil and isFiniteNumber(nowTime)
		then math.floor(nowTime)
		else os.time()
	return tostring(os.date("!%Y-%m-%d", ts))
end

local function getSiblingService(name: string, injected: any?): any?
	if type(injected) == "table" then
		return injected
	end
	local cached = serviceCache[name]
	if cached ~= nil then
		return if cached == false then nil else cached
	end
	local parent = script.Parent
	if parent == nil then
		return nil
	end
	local mod = parent:FindFirstChild(name)
	if mod == nil or not mod:IsA("ModuleScript") then
		return nil
	end
	local ok, loaded = pcall(require, mod)
	if ok and type(loaded) == "table" then
		serviceCache[name] = loaded
		return loaded
	end
	serviceCache[name] = false
	return nil
end

local function decodeDataInstance(inst: Instance?): any?
	if inst == nil then
		return nil
	end
	if inst:IsA("ModuleScript") then
		local ok, decoded = pcall(require, inst)
		if ok and type(decoded) == "table" then
			return decoded
		end
	elseif inst:IsA("StringValue") and #inst.Value > 0 then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, inst.Value)
		if ok and type(decoded) == "table" then
			return decoded
		end
	end
	return nil
end

local function sanitizeQuestion(raw: any, fallbackGameId: string?): ServerMiniGameQuestion?
	if type(raw) ~= "table" then
		return nil
	end
	local gameId = if type(raw.gameId) == "string" then raw.gameId else fallbackGameId
	if type(gameId) ~= "string" or not VALID_GAME_IDS[gameId] then
		return nil
	end
	if type(raw.id) ~= "string" or #raw.id == 0 then
		return nil
	end
	if type(raw.prompt) ~= "string" or #raw.prompt == 0 then
		return nil
	end
	if type(raw.options) ~= "table" or #raw.options ~= 4 then
		return nil
	end
	local opts: { string } = table.create(4)
	for i = 1, 4 do
		if type(raw.options[i]) ~= "string" or #raw.options[i] == 0 then
			return nil
		end
		opts[i] = raw.options[i]
	end
	local rawIdx = raw.correctIndex
	if not isFiniteNumber(rawIdx) then
		return nil
	end
	local idx = math.floor(rawIdx)
	if idx ~= rawIdx or idx < 0 or idx > 3 then
		return nil
	end
	local grade = if isFiniteNumber(raw.grade)
		then math.clamp(math.floor(raw.grade), Config.MIN_GRADE, Config.MAX_GRADE)
		else 1
	local explanation = if type(raw.explanation) == "string" then raw.explanation else ""
	if #explanation < MIN_EXPLANATION_LEN then
		return nil
	end
	local hint: string? = if type(raw.hint) == "string" and #raw.hint > 0 then raw.hint else nil
	return {
		id = raw.id,
		gameId = gameId :: Types.MiniGameId,
		grade = grade,
		prompt = raw.prompt,
		options = opts,
		correctIndex = idx,
		hint = hint,
		explanation = explanation,
	}
end

local function resetQuestionBuckets(): ()
	table.clear(questionBankByGame)
	for gameId in pairs(VALID_GAME_IDS) do
		questionBankByGame[gameId] = {}
	end
end

local function appendQuestion(q: ServerMiniGameQuestion): ()
	local bucket = questionBankByGame[q.gameId]
	if bucket == nil then
		bucket = {}
		questionBankByGame[q.gameId] = bucket
	end
	table.insert(bucket, q)
end

local function loadQuestionBank(): ()
	if bankLoaded then
		return
	end
	bankLoaded = true
	resetQuestionBuckets()

	local folder = ServerStorage:FindFirstChild(DATA_FOLDER_NAME)
	local dataInst = if folder ~= nil then folder:FindFirstChild(DATA_ITEM_NAME) else nil
	local raw = decodeDataInstance(dataInst)
	local loadedCount = 0

	if type(raw) == "table" then
		if type(raw.games) == "table" then
			for gameId, list in pairs(raw.games) do
				if VALID_GAME_IDS[gameId] and type(list) == "table" then
					for _, item in ipairs(list) do
						local q = sanitizeQuestion(item, gameId)
						if q ~= nil then
							appendQuestion(q)
							loadedCount += 1
						end
					end
				end
			end
		elseif type(raw.questions) == "table" then
			for _, item in ipairs(raw.questions) do
				local q = sanitizeQuestion(item, nil)
				if q ~= nil then
					appendQuestion(q)
					loadedCount += 1
				end
			end
		end
	end

	-- Ensure every game has questions; backfill from embedded fallback if empty.
	local fallbackByGame: { [string]: { ServerMiniGameQuestion } } = {}
	for _, q in ipairs(FALLBACK_QUESTIONS) do
		local bucket = fallbackByGame[q.gameId]
		if bucket == nil then
			bucket = {}
			fallbackByGame[q.gameId] = bucket
		end
		table.insert(bucket, q)
	end

	local usedFallback = false
	for gameId in pairs(VALID_GAME_IDS) do
		if #(questionBankByGame[gameId] or {}) == 0 then
			usedFallback = true
			for _, q in ipairs(fallbackByGame[gameId] or {}) do
				appendQuestion(q)
			end
		end
	end

	if loadedCount == 0 and usedFallback then
		warn("[MiniGameService] Menggunakan bank soal fallback internal (minigames_v5).")
	end
end

local function cloneStatsMap(
	raw: { [string]: Types.MiniGameStatsEntry }?
): { [string]: Types.MiniGameStatsEntry }
	local out: { [string]: Types.MiniGameStatsEntry } = {}
	if type(raw) ~= "table" then
		return out
	end
	for gameId, entry in pairs(raw) do
		if type(gameId) == "string" and type(entry) == "table" then
			out[gameId] = {
				bestScore = if isFiniteNumber(entry.bestScore) and entry.bestScore > 0
					then math.floor(entry.bestScore)
					else 0,
				plays = if isFiniteNumber(entry.plays) and entry.plays > 0
					then math.floor(entry.plays)
					else 0,
				lastPlayedDay = if type(entry.lastPlayedDay) == "string"
					then entry.lastPlayedDay
					else "",
				rewardsToday = if isFiniteNumber(entry.rewardsToday) and entry.rewardsToday > 0
					then math.floor(entry.rewardsToday)
					else 0,
			}
		end
	end
	return out
end

local function getOrLoadStats(userId: number): { [string]: Types.MiniGameStatsEntry }
	local cached = statsCache[userId]
	if cached ~= nil then
		return cached
	end
	local dp = getSiblingService("DataPersistenceService", depsRef.dataPersistence)
	if dp ~= nil and type(dp.getProfileV2) == "function" then
		local ok, profile = pcall(dp.getProfileV2, userId)
		if ok and type(profile) == "table" and type(profile.miniGames) == "table" then
			local cloned = cloneStatsMap(profile.miniGames)
			statsCache[userId] = cloned
			return cloned
		end
	end
	local empty: { [string]: Types.MiniGameStatsEntry } = {}
	statsCache[userId] = empty
	return empty
end

local function getRewardsTodayForGame(
	statsMap: { [string]: Types.MiniGameStatsEntry },
	gameId: string,
	todayKey: string
): number
	local entry = statsMap[gameId]
	if entry == nil or entry.lastPlayedDay ~= todayKey then
		return 0
	end
	return entry.rewardsToday
end

local function shuffleList<T>(list: { T }): ()
	for i = #list, 2, -1 do
		local j = rng:NextInteger(1, i)
		list[i], list[j] = list[j], list[i]
	end
end

local function selectSessionQuestions(
	gameId: Types.MiniGameId,
	targetGrade: number?,
	count: number
): { ServerMiniGameQuestion }
	local pool = questionBankByGame[gameId] or {}
	local targetCount = math.min(count, #pool)
	if targetCount == 0 then
		return {}
	end

	local ordered: { ServerMiniGameQuestion } = table.clone(pool)
	shuffleList(ordered)

	if targetGrade ~= nil then
		table.sort(ordered, function(a: ServerMiniGameQuestion, b: ServerMiniGameQuestion): boolean
			return math.abs(a.grade - targetGrade) < math.abs(b.grade - targetGrade)
		end)
	end

	local picked: { ServerMiniGameQuestion } = table.create(targetCount)
	for i = 1, targetCount do
		picked[i] = ordered[i]
	end
	shuffleList(picked)
	return picked
end

-- Client payload strictly omits answer key and explanation.
local function toClientQuestion(q: ServerMiniGameQuestion): Types.MiniGameQuestionClient
	return {
		id = q.id,
		gameId = q.gameId,
		prompt = q.prompt,
		options = table.clone(q.options),
		grade = q.grade,
		hint = q.hint,
	}
end

local function toSessionState(session: ActiveSession): Types.MiniGameSessionState
	return {
		sessionId = session.sessionId,
		gameId = session.gameId,
		grade = session.grade,
		questionIndex = session.questionIndex,
		totalQuestions = #session.questions,
		score = session.score,
		combo = session.combo,
		startedAt = session.startedAt,
	}
end

local function makeSessionId(userId: number): string
	sessionSeq += 1
	return string.format("mg_%d_%d_%d", userId, os.time(), sessionSeq)
end

local function persistCompletion(
	userId: number,
	gameId: Types.MiniGameId,
	finalScore: number,
	todayKey: string
): (boolean, boolean, number, number)
	local dp = getSiblingService("DataPersistenceService", depsRef.dataPersistence)
	local rewardEligible = false
	local isNewBest = false
	local totalPlays = 0
	local rewardsToday = 0

	if dp ~= nil and type(dp.updateProfileV3) == "function" then
		local callOk, _saveOk, updatedProfile = pcall(
			dp.updateProfileV3,
			userId,
			function(profile: Types.ProfileV3): Types.ProfileV3
				local mgMap = if type(profile.miniGames) == "table"
					then profile.miniGames
					else {}
				local cur = mgMap[gameId]
				local prevBest = if type(cur) == "table" and isFiniteNumber(cur.bestScore)
					then math.floor(cur.bestScore)
					else 0
				local prevPlays = if type(cur) == "table" and isFiniteNumber(cur.plays)
					then math.floor(cur.plays)
					else 0
				local prevDay = if type(cur) == "table" and type(cur.lastPlayedDay) == "string"
					then cur.lastPlayedDay
					else ""
				local prevRewardsToday = if prevDay == todayKey
						and type(cur) == "table"
						and isFiniteNumber(cur.rewardsToday)
					then math.floor(cur.rewardsToday)
					else 0

				local eligible = prevRewardsToday < DAILY_REWARD_CAP
				local nextRewardsToday = if eligible
					then prevRewardsToday + 1
					else prevRewardsToday
				local nextBest = math.max(prevBest, finalScore)

				isNewBest = finalScore > prevBest
				rewardEligible = eligible
				rewardsToday = nextRewardsToday

				mgMap[gameId] = {
					bestScore = nextBest,
					plays = prevPlays + 1,
					lastPlayedDay = todayKey,
					rewardsToday = nextRewardsToday,
				}
				profile.miniGames = mgMap

				local sumPlays = 0
				for _, entry in pairs(mgMap) do
					if type(entry) == "table" and isFiniteNumber(entry.plays) then
						sumPlays += math.max(0, math.floor(entry.plays))
					end
				end
				totalPlays = sumPlays
				return profile
			end
		)

		if callOk then
			if type(updatedProfile) == "table" and type(updatedProfile.miniGames) == "table" then
				statsCache[userId] = cloneStatsMap(updatedProfile.miniGames)
			end
			return rewardEligible, isNewBest, totalPlays, rewardsToday
		end
	end

	-- Fallback in-memory tracking when DataPersistenceService is unavailable.
	local localStats = getOrLoadStats(userId)
	local cur = localStats[gameId]
	local prevBest = if cur ~= nil then cur.bestScore else 0
	local prevPlays = if cur ~= nil then cur.plays else 0
	local prevRewardsToday = getRewardsTodayForGame(localStats, gameId, todayKey)
	rewardEligible = prevRewardsToday < DAILY_REWARD_CAP
	rewardsToday = if rewardEligible then prevRewardsToday + 1 else prevRewardsToday
	isNewBest = finalScore > prevBest
	localStats[gameId] = {
		bestScore = math.max(prevBest, finalScore),
		plays = prevPlays + 1,
		lastPlayedDay = todayKey,
		rewardsToday = rewardsToday,
	}
	for _, entry in pairs(localStats) do
		totalPlays += entry.plays
	end
	return rewardEligible, isNewBest, totalPlays, rewardsToday
end

function MiniGameService.start(deps: ServiceDeps?): ()
	if deps ~= nil then
		depsRef = deps
	end
	loadQuestionBank()
	if started then
		return
	end
	started = true

	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			local uid = player.UserId
			activeSessions[uid] = nil
			lastSessionAt[uid] = nil
			statsCache[uid] = nil
		end)
	end
end

function MiniGameService.startSession(
	player: Player,
	gameId: string,
	grade: number?
): (boolean, any)
	if not isValidPlayer(player) then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end
	loadQuestionBank()

	if type(gameId) ~= "string" or not VALID_GAME_IDS[gameId] then
		return false,
			{
				ok = false,
				reason = "invalid_game",
				message = "Mini-game tidak ditemukan.",
			}
	end

	local validGrade: number? = nil
	if grade ~= nil then
		if not isFiniteNumber(grade) then
			return false, { ok = false, reason = "invalid_grade", message = "Kelas tidak valid." }
		end
		validGrade = math.clamp(math.floor(grade), Config.MIN_GRADE, Config.MAX_GRADE)
	end

	local uid = math.floor(player.UserId)
	local nowClock = os.clock()
	local prevStart = lastSessionAt[uid]
	if prevStart ~= nil and (nowClock - prevStart) < SESSION_COOLDOWN_SEC then
		local remaining = math.max(1, math.ceil(SESSION_COOLDOWN_SEC - (nowClock - prevStart)))
		return false,
			{
				ok = false,
				reason = "cooldown",
				cooldownRemaining = remaining,
				message = string.format(
					"Tunggu %d detik sebelum memulai sesi baru.",
					remaining
				),
			}
	end

	local typedGameId = gameId :: Types.MiniGameId
	local questions = selectSessionQuestions(typedGameId, validGrade, QUESTIONS_PER_SESSION)
	if #questions == 0 then
		return false,
			{
				ok = false,
				reason = "no_questions",
				message = "Soal mini-game belum tersedia.",
			}
	end

	local todayKey = getUtcDayKey()
	local statsMap = getOrLoadStats(uid)
	local rewardsToday = getRewardsTodayForGame(statsMap, typedGameId, todayKey)
	local rewardEligible = rewardsToday < DAILY_REWARD_CAP

	local session: ActiveSession = {
		sessionId = makeSessionId(uid),
		userId = uid,
		gameId = typedGameId,
		grade = validGrade or 0,
		questions = questions,
		questionIndex = 1,
		score = 0,
		correctCount = 0,
		combo = 0,
		maxCombo = 0,
		startedAt = os.time(),
		rewardEligible = rewardEligible,
	}

	activeSessions[uid] = session
	lastSessionAt[uid] = nowClock

	return true,
		{
			ok = true,
			gameName = gameNameById[typedGameId] or typedGameId,
			session = toSessionState(session),
			question = toClientQuestion(questions[1]),
			rewardEligible = rewardEligible,
			rewardsToday = rewardsToday,
			dailyRewardCap = DAILY_REWARD_CAP,
		}
end

function MiniGameService.submitAnswer(
	player: Player,
	sessionId: string,
	optionIndex: number
): (boolean, any)
	if not isValidPlayer(player) then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end
	if type(sessionId) ~= "string" or #sessionId == 0 then
		return false, { ok = false, reason = "invalid_session", message = "ID sesi tidak valid." }
	end
	if not isFiniteNumber(optionIndex) then
		return false, { ok = false, reason = "invalid_option", message = "Pilihan tidak valid." }
	end
	local optIdx = math.floor(optionIndex)
	if optIdx ~= optionIndex or optIdx < 0 or optIdx > 3 then
		return false,
			{
				ok = false,
				reason = "invalid_option",
				message = "Pilihan jawaban harus 0 sampai 3.",
			}
	end

	local uid = math.floor(player.UserId)
	local session = activeSessions[uid]
	if session == nil or session.sessionId ~= sessionId then
		return false,
			{
				ok = false,
				reason = "session_not_found",
				message = "Sesi mini-game tidak ditemukan atau sudah berakhir.",
			}
	end

	if (os.time() - session.startedAt) > SESSION_TTL_SEC then
		activeSessions[uid] = nil
		return false,
			{
				ok = false,
				reason = "session_expired",
				message = "Sesi mini-game telah kedaluwarsa.",
			}
	end

	local currentQ = session.questions[session.questionIndex]
	if currentQ == nil then
		activeSessions[uid] = nil
		return false,
			{
				ok = false,
				reason = "session_finished",
				message = "Sesi mini-game sudah selesai.",
			}
	end

	local isCorrect = (optIdx == currentQ.correctIndex)
	local pointsEarned = 0
	if isCorrect then
		session.correctCount += 1
		session.combo += 1
		if session.combo > session.maxCombo then
			session.maxCombo = session.combo
		end
		local comboBonus = math.min(math.max(0, session.combo - 1), COMBO_BONUS_CAP)
		pointsEarned = BASE_POINTS_PER_CORRECT + comboBonus
		session.score += pointsEarned
	else
		session.combo = 0
	end

	local totalQuestions = #session.questions
	local finished = session.questionIndex >= totalQuestions

	if not finished then
		session.questionIndex += 1
		local nextQ = session.questions[session.questionIndex]
		return true,
			{
				ok = true,
				isCorrect = isCorrect,
				correctIndex = currentQ.correctIndex,
				explanation = currentQ.explanation,
				pointsEarned = pointsEarned,
				finished = false,
				session = toSessionState(session),
				nextQuestion = toClientQuestion(nextQ),
			}
	end

	-- Finalize session before awarding rewards to prevent double-submit exploits.
	activeSessions[uid] = nil
	local todayKey = getUtcDayKey()
	local rewardEligible, isNewBest, totalPlays, rewardsToday =
		persistCompletion(uid, session.gameId, session.score, todayKey)

	local coinsAwarded = 0
	local xpAwarded = 0
	local clubPointsAwarded = 0

	if rewardEligible then
		local comboBonus = math.min(math.max(0, session.maxCombo - 1), COMBO_BONUS_CAP)
		if session.correctCount > 0 then
			coinsAwarded = session.correctCount * COIN_PER_CORRECT + comboBonus
			xpAwarded = session.correctCount * XP_PER_CORRECT + comboBonus
		end

		if coinsAwarded > 0 then
			local economy = getSiblingService("EconomyService", depsRef.economyService)
			if economy ~= nil and type(economy.awardActivity) == "function" then
				pcall(economy.awardActivity, uid, "minigame_" .. session.gameId, coinsAwarded, 0, 0)
			end
		end

		if xpAwarded > 0 then
			local prog = getSiblingService("ProgressionService", depsRef.progressionService)
			if prog ~= nil and type(prog.addXp) == "function" then
				pcall(prog.addXp, uid, xpAwarded, "minigame_finish")
			end
		end

		if CLUB_POINTS_PER_FINISH > 0 then
			local club = getSiblingService("ClubService", depsRef.clubService)
			if club ~= nil and type(club.addPoints) == "function" then
				local okClub, added = pcall(
					club.addPoints,
					uid,
					CLUB_POINTS_PER_FINISH,
					"minigame_finish"
				)
				if okClub and added == true then
					clubPointsAwarded = CLUB_POINTS_PER_FINISH
				end
			end
		end
	end

	local badgeUnlocked: string? = nil
	if totalPlays >= MASTER_BADGE_PLAYS then
		local report = getSiblingService("ReportService", depsRef.reportService)
		if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
			local okBadge, awarded = pcall(
				report.recordSchoolActivityBadge,
				uid,
				MASTER_BADGE_ID
			)
			if okBadge and awarded == true then
				badgeUnlocked = MASTER_BADGE_ID
			end
		end
	end

	return true,
		{
			ok = true,
			isCorrect = isCorrect,
			correctIndex = currentQ.correctIndex,
			explanation = currentQ.explanation,
			pointsEarned = pointsEarned,
			finished = true,
			session = toSessionState(session),
			summary = {
				sessionId = session.sessionId,
				gameId = session.gameId,
				score = session.score,
				correctCount = session.correctCount,
				totalQuestions = totalQuestions,
				maxCombo = session.maxCombo,
				isNewBest = isNewBest,
				rewardEligible = rewardEligible,
				rewardsToday = rewardsToday,
				dailyRewardCap = DAILY_REWARD_CAP,
				coinsAwarded = coinsAwarded,
				xpAwarded = xpAwarded,
				clubPointsAwarded = clubPointsAwarded,
				totalPlays = totalPlays,
				badgeUnlocked = badgeUnlocked,
			},
		}
end

function MiniGameService.getStats(userId: number): { [string]: Types.MiniGameStatsEntry }
	if not isFiniteNumber(userId) or userId <= 0 then
		return {}
	end
	local uid = math.floor(userId)
	local todayKey = getUtcDayKey()
	local raw = getOrLoadStats(uid)
	local out: { [string]: Types.MiniGameStatsEntry } = {}
	for _, gameDef in ipairs(MINIGAME_CONFIG.games) do
		local entry = raw[gameDef.id]
		if entry ~= nil then
			local isToday = entry.lastPlayedDay == todayKey
			out[gameDef.id] = {
				bestScore = entry.bestScore,
				plays = entry.plays,
				lastPlayedDay = entry.lastPlayedDay,
				rewardsToday = if isToday then entry.rewardsToday else 0,
			}
		else
			out[gameDef.id] = {
				bestScore = 0,
				plays = 0,
				lastPlayedDay = "",
				rewardsToday = 0,
			}
		end
	end
	return out
end

function MiniGameService.stop(): ()
	started = false
	if removingConn ~= nil then
		removingConn:Disconnect()
		removingConn = nil
	end
	table.clear(activeSessions)
	table.clear(lastSessionAt)
	table.clear(statsCache)
	table.clear(serviceCache)
end

return MiniGameService
