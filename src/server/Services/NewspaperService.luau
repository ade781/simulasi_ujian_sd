--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type Deps = {
	remotes: any?,
	mapRoot: Instance?,
	dataPersistenceService: any?,
	schoolScheduleService: any?,
	weatherService: any?,
	economyService: any?,
	progressionService: any?,
	questService: any?,
	reportService: any?,
	secretMissionService: any?,
}

export type EditionSummary = {
	dayNumber: number,
	editionTitle: string,
	headline: string,
	weatherSummary: string,
	marketNote: string,
}

local NEWSPAPER_CONFIG = Config.NEWSPAPER_CONFIG
local ARTICLES_PER_EDITION = math.max(1, math.floor(NEWSPAPER_CONFIG.articlesPerEdition))
local READ_REWARD_COINS = math.max(0, math.floor(NEWSPAPER_CONFIG.readRewardCoins))
local READ_REWARD_XP = math.max(0, math.floor(NEWSPAPER_CONFIG.readRewardXp))
local CLUE_REWARD_COINS = math.max(0, math.floor(NEWSPAPER_CONFIG.clueRewardCoins))
local CLUE_REWARD_XP = math.max(0, math.floor(NEWSPAPER_CONFIG.clueRewardXp))

local MAX_DAY_ENTRIES = 30
local MAX_ID_LENGTH = 64
local BADGE_READ_DAYS_TARGET = 3
local TITLE_READ_DAYS_TARGET = 7
local BADGE_PEMBACA_ID = "pembaca_koran"
local TITLE_PEWARTA_ID = "pewarta_cimpon"
local CLUE_CATEGORY = "rahasia_petunjuk"
local DATA_FOLDER_NAME = "NewspaperData"
local DATA_MODULE_NAME = "templates_v7"

local WEATHER_SUMMARIES: { [string]: string } = {
	cerah = "Langit Dusun Cimpon cerah bersahabat, cocok untuk upacara dan berkebun.",
	berawan = "Awan tipis menaungi lapangan SDN Cimpon, udara terasa sejuk.",
	gerimis = "Gerimis lembut membasahi sawah Bantul, bawa payung saat pulang sekolah.",
	hujan_ringan = "Hujan ringan turun di Cimpon; warga berteduh di serambi balai dan masjid.",
	pelangi = "Pelangi tampak di atas sawah timur Cimpon setelah hujan reda!",
}

local MARKET_NOTES: { string } = {
	"Harga bibit kangkung dan bayam di kebun sekolah stabil pagi ini.",
	"Jajanan sehat di kantin SDN Cimpon siap melayani waktu istirahat.",
	"Koleksi alat tulis di Koperasi Siswa lengkap untuk latihan ujian.",
	"Ikan wader dan lele segar ramai dicari pemancing sekitar Kali Cimpon.",
	"Toko Mbak Sati masih dalam tahap pembangunan; harap patuhi rambu proyek.",
}

-- Safe in-memory fallback used when ServerStorage.NewspaperData.templates_v7 is absent.
local FALLBACK_ARTICLES: { Types.NewspaperArticle } = {
	{
		id = "news_fb_upacara",
		category = "berita_sekolah",
		headline = "Semangat Upacara Pagi di SDN Cimpon",
		body = "Siswa kelas 1 sampai 6 berbaris tertib di halaman sekolah mengikuti "
			.. "upacara bendera dengan penuh disiplin.",
		relatedNpcId = "kepala_sekolah",
	},
	{
		id = "news_fb_proyek_sati",
		category = "kabar_dusun",
		headline = "Pembangunan Toko Mbak Sati Masih Berjalan",
		body = "Mandor proyek mengingatkan warga dan siswa agar berhati-hati karena "
			.. "area Toko Mbak Sati masih dalam tahap pembangunan.",
		relatedNpcId = "mandor_proyek",
	},
	{
		id = "news_fb_panen_sawah",
		category = "cuaca_pertanian",
		headline = "Lahan Kebun & Sawah Cimpon Mulai Menghijau",
		body = "Penyiraman rutin setiap pagi membantu tanaman kangkung, bayam, dan "
			.. "padi tumbuh subur di tanah subur Bantul.",
		relatedNpcId = "pak_budi",
	},
	{
		id = "news_fb_kantin_sehat",
		category = "kuliner_pasar",
		headline = "Menu Hangat Kantin Ramai Saat Istirahat",
		body = "Soto ayam dan bakwan hangat buatan Ibu Kantin menjadi favorit siswa "
			.. "untuk menambah energi belajar sebelum jam kedua.",
		relatedNpcId = "ibu_kantin",
	},
	{
		id = "news_fb_lomba_literasi",
		category = "berita_sekolah",
		headline = "Pojok Baca Perpustakaan Tambah Cerita Rakyat",
		body = "Petugas perpustakaan mengajak siswa membaca tenang dan merangkum "
			.. "cerita daerah Bantul untuk melatih literasi.",
		relatedNpcId = "petugas_perpus",
	},
	{
		id = "news_fb_clue_perpus",
		category = "rahasia_petunjuk",
		headline = "Catatan Kecil di Serambi Perpustakaan",
		body = "Kabar warga menyebut ada secarik catatan lama dekat pintu perpus. "
			.. "Periksa petunjuk ini untuk hadiah penemuan harian!",
		relatedNpcId = "petugas_perpus",
		secretClueId = "clue_koran_perpus",
	},
	{
		id = "news_fb_clue_mushola",
		category = "rahasia_petunjuk",
		headline = "Jejak Kucing Mungil Dekat Mushola",
		body = "Penjaga sekolah melihat jejak kaki kucing kecil di sekitar serambi "
			.. "mushola. Klaim petunjuk koran hari ini sebelum edisi berganti!",
		relatedNpcId = "penjaga_sekolah",
		secretClueId = "clue_koran_mushola",
	},
	{
		id = "news_fb_clue_loker",
		category = "rahasia_petunjuk",
		headline = "Kilau Misterius di Deretan Loker Siswa",
		body = "Ada cerita tentang gantungan kunci tua yang muncul dekat loker. "
			.. "Amati berita ini untuk mencatat petunjuk rahasia dusun.",
		relatedNpcId = "guru_kelas",
		secretClueId = "clue_koran_loker",
	},
}

local NewspaperService = {}

local started = false
local removingConn: RBXScriptConnection? = nil
local inFlightUsers: { [number]: boolean } = {}
local depsRef: Deps = {}
local serviceCache: { [string]: any } = {}
local templatesLoaded = false
local templatePool: { Types.NewspaperArticle } = {}
local marketNotesPool: { string } = {}
local weatherSummariesPool: { [string]: string } = {}
local cachedEdition: Types.NewspaperEdition? = nil

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function normalizeDayNumber(rawDay: any): number
	if not isFiniteNumber(rawDay) then
		return 1
	end
	return math.max(1, math.floor(rawDay))
end

local function sanitizeUserId(userId: any): number?
	if not isFiniteNumber(userId) then
		return nil
	end
	local floored = math.floor(userId)
	if floored == 0 then
		return nil
	end
	return floored
end

local function validatePlayer(player: any): number?
	if player == nil then
		return nil
	end
	local kind = typeof(player)
	if kind ~= "Instance" and kind ~= "table" then
		return nil
	end
	return sanitizeUserId(player.UserId)
end

local function validateId(rawId: any): string?
	if type(rawId) ~= "string" or #rawId == 0 or #rawId > MAX_ID_LENGTH then
		return nil
	end
	local trimmed = string.gsub(rawId, "^%s*(.-)%s*$", "%1")
	if #trimmed == 0 then
		return nil
	end
	return trimmed
end

local function copyArticle(article: Types.NewspaperArticle): Types.NewspaperArticle
	return {
		id = article.id,
		category = article.category,
		headline = article.headline,
		body = article.body,
		relatedNpcId = article.relatedNpcId,
		secretClueId = article.secretClueId,
	}
end

local function copyEdition(
	edition: Types.NewspaperEdition,
	readToday: boolean,
	clueClaimedToday: boolean
): Types.NewspaperEdition
	local articlesCopy: { Types.NewspaperArticle } = table.create(#edition.articles)
	for i, article in ipairs(edition.articles) do
		articlesCopy[i] = copyArticle(article)
	end
	return {
		dayNumber = edition.dayNumber,
		editionTitle = edition.editionTitle,
		weatherSummary = edition.weatherSummary,
		marketNote = edition.marketNote,
		articles = articlesCopy,
		readToday = readToday,
		clueClaimedToday = clueClaimedToday,
	}
end

local function resolveService(name: string, depOverride: any?): any?
	if type(depOverride) == "table" then
		return depOverride
	end
	local cached = serviceCache[name]
	if cached ~= nil then
		return if cached == false then nil else cached
	end
	local parent = script.Parent
	if parent == nil then
		return nil
	end
	local moduleScript = parent:FindFirstChild(name)
	if moduleScript == nil or not moduleScript:IsA("ModuleScript") then
		return nil
	end
	local ok, loaded = pcall(require, moduleScript)
	if ok and type(loaded) == "table" then
		serviceCache[name] = loaded
		return loaded
	end
	serviceCache[name] = false
	return nil
end

local function getDataPersistence(): any?
	return resolveService("DataPersistenceService", depsRef.dataPersistenceService)
end

local function getSchedule(): any?
	return resolveService("SchoolScheduleService", depsRef.schoolScheduleService)
end

local function getWeather(): any?
	return resolveService("WeatherService", depsRef.weatherService)
end

local function getEconomy(): any?
	return resolveService("EconomyService", depsRef.economyService)
end

local function getProgression(): any?
	return resolveService("ProgressionService", depsRef.progressionService)
end

local function getQuest(): any?
	return resolveService("QuestService", depsRef.questService)
end

local function getReport(): any?
	return resolveService("ReportService", depsRef.reportService)
end

local function getSecretMission(): any?
	return resolveService("SecretMissionService", depsRef.secretMissionService)
end

local function getCurrentDayNumber(): number
	local schedule = getSchedule()
	if schedule ~= nil and type(schedule.getState) == "function" then
		local ok, state = pcall(schedule.getState)
		if ok and type(state) == "table" and isFiniteNumber(state.dayNumber) then
			return normalizeDayNumber(state.dayNumber)
		end
	end
	return 1
end

local function getCurrentWeatherId(): string
	local weather = getWeather()
	if weather ~= nil then
		if type(weather.getCurrentWeather) == "function" then
			local ok, weatherId = pcall(weather.getCurrentWeather)
			if ok and type(weatherId) == "string" and #weatherId > 0 then
				return weatherId
			end
		elseif type(weather.getState) == "function" then
			local ok, state = pcall(weather.getState)
			if ok and type(state) == "table" and type(state.id) == "string" then
				return state.id
			end
		end
	end
	return "cerah"
end

local function getWeatherSummary(weatherId: string): string
	local fromData = weatherSummariesPool[weatherId]
	if type(fromData) == "string" and #fromData > 0 then
		return fromData
	end
	local fallback = WEATHER_SUMMARIES[weatherId]
	if fallback ~= nil then
		return fallback
	end
	return WEATHER_SUMMARIES.cerah
end

local function sanitizeArticle(raw: any, fallbackCategory: string?): Types.NewspaperArticle?
	if type(raw) ~= "table" then
		return nil
	end
	local id = validateId(raw.id)
	if id == nil then
		return nil
	end
	if type(raw.headline) ~= "string" or #raw.headline == 0 then
		return nil
	end
	if type(raw.body) ~= "string" or #raw.body == 0 then
		return nil
	end
	local category = if type(raw.category) == "string" and #raw.category > 0
		then raw.category
		elseif type(fallbackCategory) == "string" and #fallbackCategory > 0
			then fallbackCategory
		else "kabar_dusun"
	local relatedNpcId: string? = if type(raw.relatedNpcId) == "string"
			and #raw.relatedNpcId > 0
		then raw.relatedNpcId
		else nil
	local secretClueId: string? = if type(raw.secretClueId) == "string"
			and #raw.secretClueId > 0
		then raw.secretClueId
		else nil
	return {
		id = id,
		category = category,
		headline = raw.headline,
		body = raw.body,
		relatedNpcId = relatedNpcId,
		secretClueId = secretClueId,
	}
end

local function decodeDataInstance(inst: Instance?): any?
	if inst == nil then
		return nil
	end
	if inst:IsA("ModuleScript") then
		local ok, loaded = pcall(require, inst)
		if ok and type(loaded) == "table" then
			return loaded
		end
	elseif inst:IsA("StringValue") and #inst.Value > 0 then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, inst.Value)
		if ok and type(decoded) == "table" then
			return decoded
		end
	end
	return nil
end

local function loadTemplates(): ()
	if templatesLoaded then
		return
	end
	templatesLoaded = true
	table.clear(templatePool)
	table.clear(marketNotesPool)
	table.clear(weatherSummariesPool)

	local folder = ServerStorage:FindFirstChild(DATA_FOLDER_NAME)
	local dataInst = if folder ~= nil then folder:FindFirstChild(DATA_MODULE_NAME) else nil
	local raw = decodeDataInstance(dataInst)

	local seenIds: { [string]: boolean } = {}
	local function addArticle(item: any, fallbackCategory: string?): ()
		local article = sanitizeArticle(item, fallbackCategory)
		if article ~= nil and not seenIds[article.id] then
			seenIds[article.id] = true
			table.insert(templatePool, article)
		end
	end

	if type(raw) == "table" then
		if type(raw.articles) == "table" then
			for _, item in ipairs(raw.articles) do
				addArticle(item, nil)
			end
		elseif type(raw.templates) == "table" then
			for _, item in ipairs(raw.templates) do
				addArticle(item, nil)
			end
		elseif type(raw.byCategory) == "table" then
			for category, list in pairs(raw.byCategory) do
				if type(category) == "string" and type(list) == "table" then
					for _, item in ipairs(list) do
						addArticle(item, category)
					end
				end
			end
		elseif type(raw.categories) == "table" then
			for category, list in pairs(raw.categories) do
				if type(category) == "string" and type(list) == "table" then
					for _, item in ipairs(list) do
						addArticle(item, category)
					end
				end
			end
		elseif #raw > 0 then
			for _, item in ipairs(raw) do
				addArticle(item, nil)
			end
		end

		if type(raw.marketNotes) == "table" then
			for _, note in ipairs(raw.marketNotes) do
				if type(note) == "string" and #note > 0 then
					table.insert(marketNotesPool, note)
				end
			end
		end
		if type(raw.weatherSummaries) == "table" then
			for wId, summary in pairs(raw.weatherSummaries) do
				if type(wId) == "string" and type(summary) == "string" and #summary > 0 then
					weatherSummariesPool[wId] = summary
				end
			end
		end
	end

	if #templatePool < ARTICLES_PER_EDITION then
		for _, fb in ipairs(FALLBACK_ARTICLES) do
			addArticle(fb, fb.category)
		end
	end

	local hasClue = false
	for _, article in ipairs(templatePool) do
		if type(article.secretClueId) == "string" and #article.secretClueId > 0 then
			hasClue = true
			break
		end
	end
	if not hasClue then
		for _, fb in ipairs(FALLBACK_ARTICLES) do
			if type(fb.secretClueId) == "string" and #fb.secretClueId > 0 then
				addArticle(fb, fb.category)
			end
		end
	end

	if #marketNotesPool == 0 then
		for _, note in ipairs(MARKET_NOTES) do
			table.insert(marketNotesPool, note)
		end
	end
end

local function pickDeterministicIndex(count: number, seed: number): number
	if count <= 1 then
		return 1
	end
	-- Simple LCG hash for stable, engine-independent daily picks.
	local mixed = (math.abs(seed) * 1103515245 + 12345) % 2147483648
	return (mixed % count) + 1
end

local function buildEdition(dayNumber: number, weatherId: string?): Types.NewspaperEdition
	loadTemplates()
	local safeDay = normalizeDayNumber(dayNumber)
	local activeWeatherId = if type(weatherId) == "string" and #weatherId > 0
		then weatherId
		else getCurrentWeatherId()

	local priorityClues: { Types.NewspaperArticle } = {}
	local otherClues: { Types.NewspaperArticle } = {}
	local generalArticles: { Types.NewspaperArticle } = {}
	for _, article in ipairs(templatePool) do
		local isClue = type(article.secretClueId) == "string" and #article.secretClueId > 0
		if isClue and article.category == CLUE_CATEGORY then
			table.insert(priorityClues, article)
		elseif isClue then
			table.insert(otherClues, article)
		else
			table.insert(generalArticles, article)
		end
	end

	local cluePool = if #priorityClues > 0 then priorityClues else otherClues
	local picked: { Types.NewspaperArticle } = {}
	local usedIds: { [string]: boolean } = {}
	local chosenClue: Types.NewspaperArticle? = nil

	-- Reserve one clue article (preferring "rahasia_petunjuk") so daily clue claiming works.
	if #cluePool > 0 then
		local clueIdx = pickDeterministicIndex(#cluePool, safeDay * 31 + 7)
		chosenClue = cluePool[clueIdx]
		usedIds[chosenClue.id] = true
	end

	local remainingPool: { Types.NewspaperArticle } = {}
	for _, article in ipairs(generalArticles) do
		if not usedIds[article.id] then
			table.insert(remainingPool, article)
		end
	end
	for _, article in ipairs(priorityClues) do
		if not usedIds[article.id] then
			table.insert(remainingPool, article)
		end
	end
	for _, article in ipairs(otherClues) do
		if not usedIds[article.id] then
			table.insert(remainingPool, article)
		end
	end

	local generalTarget = if chosenClue ~= nil
		then ARTICLES_PER_EDITION - 1
		else ARTICLES_PER_EDITION
	local offset = pickDeterministicIndex(#remainingPool, safeDay * 17 + 3)
	local poolCount = #remainingPool
	for step = 0, poolCount - 1 do
		if #picked >= generalTarget then
			break
		end
		local idx = ((offset - 1 + step) % poolCount) + 1
		local candidate = remainingPool[idx]
		if not usedIds[candidate.id] then
			usedIds[candidate.id] = true
			table.insert(picked, copyArticle(candidate))
		end
	end

	if chosenClue ~= nil then
		table.insert(picked, copyArticle(chosenClue))
	end

	local marketIdx = ((safeDay - 1) % #marketNotesPool) + 1
	return {
		dayNumber = safeDay,
		editionTitle = string.format("Warta Dusun Cimpon • Edisi Hari #%d", safeDay),
		weatherSummary = getWeatherSummary(activeWeatherId),
		marketNote = marketNotesPool[marketIdx],
		articles = picked,
		readToday = false,
		clueClaimedToday = false,
	}
end

local function ensureCachedEdition(dayNumber: number?): Types.NewspaperEdition
	local targetDay = if dayNumber ~= nil
		then normalizeDayNumber(dayNumber)
		else getCurrentDayNumber()
	if cachedEdition == nil or cachedEdition.dayNumber ~= targetDay then
		cachedEdition = buildEdition(targetDay, nil)
	end
	return cachedEdition :: Types.NewspaperEdition
end

local function findHeadlineLabel(): TextLabel?
	local mapRoot = depsRef.mapRoot or Workspace:FindFirstChild("SchoolMap")
	if mapRoot == nil then
		return nil
	end
	local villageHall = mapRoot:FindFirstChild("VillageHall")
	if villageHall == nil then
		return nil
	end
	local model = villageHall:FindFirstChild("BalaiDusunCimpon")
	if model == nil then
		return nil
	end
	local board = model:FindFirstChild("NewspaperBoard")
	if board == nil then
		return nil
	end
	local gui = board:FindFirstChild("NewspaperBoardGui")
	if gui == nil then
		return nil
	end
	local label = gui:FindFirstChild("HeadlineLabel", true)
	if label ~= nil and label:IsA("TextLabel") then
		return label
	end
	return nil
end

local function syncBoardHeadline(edition: Types.NewspaperEdition): ()
	local label = findHeadlineLabel()
	if label == nil then
		return
	end
	local topHeadline = if #edition.articles > 0
		then edition.articles[1].headline
		else edition.editionTitle
	label.Text = string.format(
		"%s\n%s\n%s",
		edition.editionTitle,
		topHeadline,
		edition.weatherSummary
	)
end

local function broadcastEdition(edition: Types.NewspaperEdition): ()
	local remotes = depsRef.remotes
	if type(remotes) ~= "table" and typeof(remotes) ~= "Instance" then
		return
	end
	local event = remotes.NewspaperUpdated
	if event ~= nil and typeof(event) == "Instance" and event:IsA("RemoteEvent") then
		local ok, err = pcall(
			event.FireAllClients,
			event,
			copyEdition(edition, false, false)
		)
		if not ok then
			warn(
				string.format(
					"[NewspaperService] FireAllClients NewspaperUpdated gagal: %s",
					tostring(err)
				)
			)
		end
	end
end

local function trimDayMap(dayMap: { [string]: boolean }): number
	local numericKeys: { { key: string, num: number } } = {}
	local count = 0
	for k, v in pairs(dayMap) do
		if v == true and type(k) == "string" then
			count += 1
			table.insert(numericKeys, { key = k, num = tonumber(k) or 0 })
		else
			dayMap[k] = nil
		end
	end
	if count > MAX_DAY_ENTRIES then
		table.sort(numericKeys, function(a, b)
			return a.num < b.num
		end)
		local removeCount = count - MAX_DAY_ENTRIES
		for i = 1, removeCount do
			dayMap[numericKeys[i].key] = nil
		end
		count = MAX_DAY_ENTRIES
	end
	return count
end

local function fetchProfileV5(userId: number): Types.ProfileV5?
	local dataService = getDataPersistence()
	if dataService == nil or type(dataService.getProfileV2) ~= "function" then
		return nil
	end
	local ok, profile = pcall(dataService.getProfileV2, userId)
	if ok and type(profile) == "table" then
		return profile :: Types.ProfileV5
	end
	return nil
end

local function getPlayerDayFlags(userId: number?, dayNumber: number): (boolean, boolean)
	if userId == nil then
		return false, false
	end
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return false, false
	end
	local profile = fetchProfileV5(safeUserId)
	if profile == nil then
		return false, false
	end
	local dayKey = tostring(dayNumber)
	local readToday = type(profile.newspaperReadDays) == "table"
		and profile.newspaperReadDays[dayKey] == true
	local clueClaimedToday = type(profile.newspaperClueDays) == "table"
		and profile.newspaperClueDays[dayKey] == true
	return readToday, clueClaimedToday
end

local function withUserLock(userId: number, action: () -> (boolean, any)): (boolean, any)
	if inFlightUsers[userId] then
		return false,
			{
				ok = false,
				reason = "in_flight",
				message = "Permintaan koran sebelumnya sedang diproses. Tunggu sebentar.",
			}
	end
	inFlightUsers[userId] = true
	local callOk, okStatus, payload = pcall(action)
	inFlightUsers[userId] = nil
	if not callOk then
		warn(string.format("[NewspaperService] Error userId=%d: %s", userId, tostring(okStatus)))
		return false,
			{
				ok = false,
				reason = "internal_error",
				message = "Terjadi kesalahan pada layanan koran. Coba sebentar lagi.",
			}
	end
	return okStatus, payload
end

local function grantRewards(
	userId: number,
	activityKey: string,
	coins: number,
	xp: number,
	xpReason: string
): (number, number)
	local coinsAdded = 0
	local economy = getEconomy()
	if coins > 0 and economy ~= nil and type(economy.awardActivity) == "function" then
		local ok, result = pcall(economy.awardActivity, userId, activityKey, coins, 0, nil)
		if ok and type(result) == "table" and result.ok == true then
			coinsAdded = if isFiniteNumber(result.coinsAdded)
				then math.floor(result.coinsAdded)
				else coins
		end
	end

	local xpAdded = 0
	local progression = getProgression()
	if xp > 0 and progression ~= nil and type(progression.addXp) == "function" then
		local ok, result = pcall(progression.addXp, userId, xp, xpReason)
		if ok and type(result) == "table" and result.ok == true then
			xpAdded = if isFiniteNumber(result.xpAdded)
				then math.floor(result.xpAdded)
				else xp
		end
	end

	return coinsAdded, xpAdded
end

local function emitQuestEvent(userId: number, filterValue: string): ()
	local quest = getQuest()
	if quest ~= nil and type(quest.recordEvent) == "function" then
		local ok, err = pcall(quest.recordEvent, userId, "newspaper_read", filterValue, 1)
		if not ok then
			warn(string.format("[NewspaperService] recordEvent gagal: %s", tostring(err)))
		end
	end
end

function NewspaperService.start(deps: Deps?): ()
	if type(deps) == "table" then
		depsRef = deps
		table.clear(serviceCache)
	end
	if started then
		return
	end
	started = true
	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			inFlightUsers[player.UserId] = nil
		end)
	end
	local edition = ensureCachedEdition(nil)
	syncBoardHeadline(edition)
end

function NewspaperService.stop(): ()
	started = false
	if removingConn ~= nil then
		removingConn:Disconnect()
		removingConn = nil
	end
	table.clear(inFlightUsers)
	table.clear(serviceCache)
	table.clear(templatePool)
	table.clear(marketNotesPool)
	table.clear(weatherSummariesPool)
	templatesLoaded = false
	cachedEdition = nil
	depsRef = {}
end

function NewspaperService.getCurrentEdition(userId: number?): Types.NewspaperEdition
	local edition = ensureCachedEdition(nil)
	local readToday, clueClaimedToday = getPlayerDayFlags(userId, edition.dayNumber)
	return copyEdition(edition, readToday, clueClaimedToday)
end

function NewspaperService.readEdition(player: Player): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end

	local dataService = getDataPersistence()
	if dataService == nil or type(dataService.updateProfileV5) ~= "function" then
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				message = "Layanan koran dusun belum siap. Coba sebentar lagi.",
			}
	end

	return withUserLock(userId, function(): (boolean, any)
		local edition = ensureCachedEdition(nil)
		local dayKey = tostring(edition.dayNumber)
		local alreadyRead = false
		local readDaysCount = 0
		local clueClaimedToday = false

		-- Mark read day BEFORE awarding rewards to prevent double-claim races.
		local callOk, savedOk = pcall(
			dataService.updateProfileV5,
			userId,
			function(profile: Types.ProfileV5): Types.ProfileV5
				alreadyRead = false
				readDaysCount = 0
				clueClaimedToday = false
				if type(profile.newspaperReadDays) ~= "table" then
					profile.newspaperReadDays = {}
				end
				if profile.newspaperReadDays[dayKey] == true then
					alreadyRead = true
				else
					profile.newspaperReadDays[dayKey] = true
				end
				readDaysCount = trimDayMap(profile.newspaperReadDays)
				clueClaimedToday = type(profile.newspaperClueDays) == "table"
					and profile.newspaperClueDays[dayKey] == true
				return profile
			end
		)

		if not callOk or savedOk ~= true then
			return false,
				{
					ok = false,
					reason = "save_failed",
					message = "Gagal menyimpan status baca koran hari ini.",
				}
		end

		local rewardCoins = 0
		local rewardXp = 0
		if not alreadyRead then
			rewardCoins, rewardXp = grantRewards(
				userId,
				"newspaper_read_" .. dayKey,
				READ_REWARD_COINS,
				READ_REWARD_XP,
				"newspaper_read"
			)
			emitQuestEvent(userId, dayKey)

			if readDaysCount >= BADGE_READ_DAYS_TARGET then
				local report = getReport()
				if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
					pcall(report.recordSchoolActivityBadge, userId, BADGE_PEMBACA_ID)
				end
			end
			if readDaysCount >= TITLE_READ_DAYS_TARGET then
				local progression = getProgression()
				if progression ~= nil and type(progression.unlockTitle) == "function" then
					pcall(progression.unlockTitle, userId, TITLE_PEWARTA_ID)
				end
			end
		end

		local editionView = copyEdition(edition, true, clueClaimedToday)
		local message = if alreadyRead
			then "Kamu sudah membaca koran edisi hari ini."
			else string.format(
				"Terima kasih sudah membaca %s! (+%d Koin, +%d XP)",
				edition.editionTitle,
				rewardCoins,
				rewardXp
			)

		return true,
			{
				ok = true,
				edition = editionView,
				alreadyRead = alreadyRead,
				rewardCoins = rewardCoins,
				rewardXp = rewardXp,
				readDaysCount = readDaysCount,
				message = message,
			}
	end)
end

function NewspaperService.claimClue(player: Player, articleId: string): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end

	local cleanArticleId = validateId(articleId)
	if cleanArticleId == nil then
		return false, { ok = false, reason = "invalid_article", message = "Artikel tidak valid." }
	end

	local dataService = getDataPersistence()
	if dataService == nil or type(dataService.updateProfileV5) ~= "function" then
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				message = "Layanan koran dusun belum siap. Coba sebentar lagi.",
			}
	end

	return withUserLock(userId, function(): (boolean, any)
		local edition = ensureCachedEdition(nil)
		local targetArticle: Types.NewspaperArticle? = nil
		for _, article in ipairs(edition.articles) do
			if article.id == cleanArticleId then
				targetArticle = article
				break
			end
		end

		if targetArticle == nil then
			return false,
				{
					ok = false,
					reason = "article_not_today",
					message = "Artikel tidak ditemukan pada edisi koran hari ini.",
				}
		end

		local clueId = targetArticle.secretClueId
		if type(clueId) ~= "string" or #clueId == 0 then
			return false,
				{
					ok = false,
					reason = "no_clue",
					message = "Artikel ini tidak memiliki petunjuk rahasia.",
				}
		end

		local dayKey = tostring(edition.dayNumber)
		local alreadyClaimed = false

		-- Mark clue claim BEFORE granting rewards to prevent double-claim races.
		local callOk, savedOk = pcall(
			dataService.updateProfileV5,
			userId,
			function(profile: Types.ProfileV5): Types.ProfileV5
				alreadyClaimed = false
				if type(profile.newspaperClueDays) ~= "table" then
					profile.newspaperClueDays = {}
				end
				if profile.newspaperClueDays[dayKey] == true then
					alreadyClaimed = true
					return profile
				end
				profile.newspaperClueDays[dayKey] = true
				trimDayMap(profile.newspaperClueDays)
				return profile
			end
		)

		if not callOk or savedOk ~= true then
			return false,
				{
					ok = false,
					reason = "save_failed",
					message = "Gagal menyimpan klaim petunjuk koran hari ini.",
				}
		end

		if alreadyClaimed then
			return false,
				{
					ok = false,
					reason = "already_claimed",
					message = "Petunjuk koran hari ini sudah kamu klaim.",
				}
		end

		local rewardCoins, rewardXp = grantRewards(
			userId,
			"newspaper_clue_" .. dayKey,
			CLUE_REWARD_COINS,
			CLUE_REWARD_XP,
			"newspaper_clue"
		)

		local secretService = getSecretMission()
		if secretService ~= nil and type(secretService.recordClue) == "function" then
			local ok, err = pcall(secretService.recordClue, userId, clueId)
			if not ok then
				warn(string.format("[NewspaperService] recordClue gagal: %s", tostring(err)))
			end
		end

		emitQuestEvent(userId, clueId)

		return true,
			{
				ok = true,
				clueId = clueId,
				articleId = cleanArticleId,
				rewardCoins = rewardCoins,
				rewardXp = rewardXp,
				message = string.format(
					"Petunjuk rahasia tercatat! (+%d Koin, +%d XP)",
					rewardCoins,
					rewardXp
				),
			}
	end)
end

function NewspaperService.refreshForDay(dayNumber: number): Types.NewspaperEdition
	local safeDay = normalizeDayNumber(dayNumber)
	local edition = buildEdition(safeDay, nil)
	cachedEdition = edition
	syncBoardHeadline(edition)
	broadcastEdition(edition)
	return copyEdition(edition, false, false)
end

function NewspaperService.onWeatherChanged(weatherId: string): ()
	if type(weatherId) ~= "string" or #weatherId == 0 then
		return
	end
	local edition = ensureCachedEdition(nil)
	edition.weatherSummary = getWeatherSummary(weatherId)
	syncBoardHeadline(edition)
end

function NewspaperService.getEditionSummary(): EditionSummary
	local edition = ensureCachedEdition(nil)
	local topHeadline = if #edition.articles > 0
		then edition.articles[1].headline
		else edition.editionTitle
	return {
		dayNumber = edition.dayNumber,
		editionTitle = edition.editionTitle,
		headline = topHeadline,
		weatherSummary = edition.weatherSummary,
		marketNote = edition.marketNote,
	}
end

return NewspaperService
