--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))

export type QuestStatesPayload = {
	defs: { Types.QuestDef },
	states: { [string]: Types.QuestState },
	dayKey: string,
	weekKey: string,
}

export type ClaimRewardResult = {
	ok: boolean,
	message: string,
	reward: Types.QuestReward?,
	state: Types.QuestState?,
}

type RawQuestEntry = {
	progress: number,
	completed: boolean,
	claimed: boolean,
}

type StoredQuestData = {
	dayKey: string,
	weekKey: string,
	states: { [string]: RawQuestEntry },
	completedSecrets: { [string]: boolean }?,
}

local PERSISTENCE_NAMESPACE = "quests_v4"
local MAX_EVENT_AMOUNT = 10

local VALID_KINDS: { [string]: boolean } = {
	daily = true,
	weekly = true,
	story = true,
}

local VALID_EVENT_TYPES: { [string]: boolean } = {
	exam_done = true,
	book_read = true,
	canteen_buy = true,
	worship = true,
	scout = true,
	sport = true,
	duel_win = true,
	tournament_join = true,
	npc_talk = true,
	landmark_visit = true,
	upacara = true,
	adaptive_done = true,
	fish_catch = true,
	farm_harvest = true,
	koperasi_buy = true,
	kitchen_cook = true,
	delivery_complete = true,
	playground_play = true,
	mail_sent = true,
	newspaper_read = true,
	drama_help = true,
	npc_gift = true,
}

-- Canonical fallback definitions (12 daily, 6 weekly, 14 story across chapters 1-5).
local DEFAULT_QUEST_DEFS: { Types.QuestDef } = {
	{
		id = "daily_upacara_pagi",
		title = "Disiplin Upacara Pagi",
		description = "Sugeng enjang! Ikuti upacara bendera di halaman SD Negeri Cimpon dengan "
			.. "tertib dan rapi.",
		kind = "daily",
		eventType = "upacara",
		target = 1,
		reward = { coins = 15, stars = 1, xp = 30 },
	},
	{
		id = "daily_ujian_kilat",
		title = "Latihan Ujian Harian",
		description = "Selesaikan 1 simulasi ujian mata pelajaran apa saja untuk mengasah "
			.. "kemampuan belajarmu hari ini.",
		kind = "daily",
		eventType = "exam_done",
		target = 1,
		reward = { coins = 25, stars = 1, xp = 40 },
	},
	{
		id = "daily_adaptif_cerdas",
		title = "Kuis Adaptif Tepat Sasaran",
		description = "Kerjakan 1 sesi latihan adaptif agar topik yang masih sulit jadi makin "
			.. "mudah dipahami.",
		kind = "daily",
		eventType = "adaptive_done",
		target = 1,
		reward = { coins = 30, stars = 1, xp = 45 },
	},
	{
		id = "daily_baca_perpustakaan",
		title = "Satu Buku Satu Ilmu",
		description = "Kunjungi perpustakaan sekolah lalu baca 1 buku sampai selesai. Ilmu itu "
			.. "cahayane urip!",
		kind = "daily",
		eventType = "book_read",
		target = 1,
		reward = { coins = 15, stars = 1, xp = 30 },
	},
	{
		id = "daily_jajan_kantin",
		title = "Istirahat Sehat di Kantin",
		description = "Monggo mampir kantin sekolah dan beli 1 jajanan sehat dengan koin "
			.. "belajarmu saat waktu istirahat.",
		kind = "daily",
		eventType = "canteen_buy",
		target = 1,
		reward = { coins = 10, stars = 0, xp = 25 },
	},
	{
		id = "daily_ibadah_dzuhur",
		title = "Tertib Wudhu & Shalat",
		description = "Laksanakan 1 kegiatan ibadah (wudhu atau shalat berjamaah) dengan khusyuk "
			.. "dan penuh kedisiplinan.",
		kind = "daily",
		eventType = "worship",
		target = 1,
		reward = { coins = 20, stars = 2, xp = 35 },
	},
	{
		id = "daily_latihan_pramuka",
		title = "Semangat Pramuka Cimpon",
		description = "Ikuti 1 kegiatan latihan Pramuka di halaman sekolah untuk melatih "
			.. "kekompakan dan kemandirian.",
		kind = "daily",
		eventType = "scout",
		target = 1,
		reward = { coins = 20, stars = 1, xp = 35 },
	},
	{
		id = "daily_olahraga_sehat",
		title = "Pemanasan & Olahraga Pagi",
		description = "Ikuti 1 aktivitas olahraga bersama teman-teman supaya badan segar dan "
			.. "pikiran tetap fokus belajar.",
		kind = "daily",
		eventType = "sport",
		target = 1,
		reward = { coins = 15, stars = 1, xp = 30 },
	},
	{
		id = "daily_menang_duel",
		title = "Duel Kuis Bersahabat",
		description = "Tantang teman sekelas dan menangkan 1 pertandingan Duel Kuis hari ini "
			.. "secara sportif!",
		kind = "daily",
		eventType = "duel_win",
		target = 1,
		reward = { coins = 30, stars = 1, xp = 45 },
	},
	{
		id = "daily_ikut_turnamen",
		title = "Berani Masuk Turnamen",
		description = "Daftar dan ikuti 1 turnamen kuis sekolah untuk menguji kecepatan dan "
			.. "ketelitian menjawab soal.",
		kind = "daily",
		eventType = "tournament_join",
		target = 1,
		reward = { coins = 35, stars = 2, xp = 50 },
	},
	{
		id = "daily_sapa_warga",
		title = "Sopan Menyapa Warga",
		description = "Terapkan unggah-ungguh Jawa: sapa dan mengobrol dengan 2 NPC di "
			.. "lingkungan sekolah atau Dusun Cimpon.",
		kind = "daily",
		eventType = "npc_talk",
		target = 2,
		reward = { coins = 15, stars = 0, xp = 25 },
	},
	{
		id = "daily_jelajah_cimpon",
		title = "Jalan Santai Sekitar Dusun",
		description = "Kunjungi 2 titik landmark di area SDN Cimpon dan Dusun Cimpon untuk "
			.. "mengenal lingkungan sekitar.",
		kind = "daily",
		eventType = "landmark_visit",
		target = 2,
		reward = { coins = 20, stars = 1, xp = 35 },
	},
	{
		id = "weekly_pejuang_ujian",
		title = "Pejuang Ujian Pekan Ini",
		description = "Selesaikan 5 simulasi ujian dalam minggu ini. Sregep sinau bakal ngundhuh "
			.. "wohing pakarti!",
		kind = "weekly",
		eventType = "exam_done",
		target = 5,
		reward = { coins = 90, stars = 3, xp = 140 },
	},
	{
		id = "weekly_rajin_literasi",
		title = "Duta Literasi Pekanan",
		description = "Baca 4 buku di Perpustakaan SDN Cimpon sepanjang minggu ini untuk "
			.. "memperkaya wawasanmu.",
		kind = "weekly",
		eventType = "book_read",
		target = 4,
		reward = { coins = 60, stars = 2, xp = 110 },
	},
	{
		id = "weekly_duelist_tangguh",
		title = "Bintang Duel Kuis",
		description = "Raih 3 kemenangan dalam mode Duel Kuis minggu ini dengan semangat "
			.. "sportivitas tinggi.",
		kind = "weekly",
		eventType = "duel_win",
		target = 3,
		reward = { coins = 80, stars = 2, xp = 130 },
	},
	{
		id = "weekly_peserta_turnamen",
		title = "Langganan Turnamen Cimpon",
		description = "Ikuti 3 turnamen kuis sekolah dalam satu pekan untuk terus melatih mental "
			.. "juara.",
		kind = "weekly",
		eventType = "tournament_join",
		target = 3,
		reward = { coins = 100, stars = 3, xp = 150 },
	},
	{
		id = "weekly_teladan_ibadah",
		title = "Teladan Ibadah & Akhlak",
		description = "Laksanakan 4 kali kegiatan wudhu atau shalat berjamaah selama pekan ini "
			.. "agar hati tenang.",
		kind = "weekly",
		eventType = "worship",
		target = 4,
		reward = { coins = 50, stars = 3, xp = 100 },
	},
	{
		id = "weekly_aktif_latihan",
		title = "Master Latihan Adaptif",
		description = "Tuntaskan 3 sesi kuis adaptif minggu ini supaya pemahaman setiap materi "
			.. "makin mantap.",
		kind = "weekly",
		eventType = "adaptive_done",
		target = 3,
		reward = { coins = 70, stars = 2, xp = 120 },
	},
	{
		id = "story_ch1_sapa_kepsek",
		title = "Bab 1: Sugeng Enjang, Pak/Bu Kepsek",
		description = "Temui Kepala Sekolah SDN Cimpon untuk menerima sambutan pagi dan petunjuk "
			.. "kegiatan belajar hari ini.",
		kind = "story",
		eventType = "npc_talk",
		target = 1,
		targetFilter = "kepala_sekolah",
		chapter = 1,
		reward = { coins = 20, stars = 1, xp = 45 },
	},
	{
		id = "story_ch1_upacara_bendera",
		title = "Bab 1: Baris Rapi di Upacara",
		description = "Ikuti upacara bendera di halaman depan SDN Cimpon dengan sikap tegap dan "
			.. "penuh hormat.",
		kind = "story",
		eventType = "upacara",
		target = 1,
		chapter = 1,
		prerequisiteIds = { "story_ch1_sapa_kepsek" },
		reward = { coins = 25, stars = 1, xp = 55 },
	},
	{
		id = "story_ch1_ujian_pertama",
		title = "Bab 1: Langkah Pertama Ujian",
		description = "Setelah upacara selesai, selesaikan 1 simulasi ujian di ruang kelasmu "
			.. "untuk memulai petualangan belajar.",
		kind = "story",
		eventType = "exam_done",
		target = 1,
		chapter = 1,
		prerequisiteIds = { "story_ch1_upacara_bendera" },
		reward = { coins = 40, stars = 2, xp = 80 },
	},
	{
		id = "story_ch2_kunjungi_perpustakaan",
		title = "Bab 2: Menuju Ruang Buku",
		description = "Kunjungi Perpustakaan SDN Cimpon untuk melihat koleksi cerita rakyat, "
			.. "buku pelajaran, dan bacaan seru.",
		kind = "story",
		eventType = "landmark_visit",
		target = 1,
		targetFilter = "perpustakaan",
		chapter = 2,
		prerequisiteIds = { "story_ch1_ujian_pertama" },
		reward = { coins = 25, stars = 1, xp = 55 },
	},
	{
		id = "story_ch2_baca_buku_pertama",
		title = "Bab 2: Lembar Pertama Literasi",
		description = "Pilih 1 buku menarik di perpustakaan lalu baca sampai halaman terakhir. "
			.. "Matur nuwun sudah gemar membaca!",
		kind = "story",
		eventType = "book_read",
		target = 1,
		chapter = 2,
		prerequisiteIds = { "story_ch2_kunjungi_perpustakaan" },
		reward = { coins = 35, stars = 2, xp = 75, titleId = "bintang_literasi" },
	},
	{
		id = "story_ch2_sapa_ibu_kantin",
		title = "Bab 2: Salam Hangat untuk Ibu Kantin",
		description = "Saat bel istirahat berbunyi, sapa Ibu Kantin dengan sopan: \"Sugeng "
			.. "siang, Bu, badhe tumbas jajanan.\"",
		kind = "story",
		eventType = "npc_talk",
		target = 1,
		targetFilter = "ibu_kantin",
		chapter = 2,
		prerequisiteIds = { "story_ch2_baca_buku_pertama" },
		reward = { coins = 20, stars = 1, xp = 50 },
	},
	{
		id = "story_ch2_jajan_sehat_kantin",
		title = "Bab 2: Mengisi Energi di Kantin",
		description = "Beli 1 jajanan sehat di kantin sekolah agar tenagamu kembali penuh untuk "
			.. "kegiatan berikutnya.",
		kind = "story",
		eventType = "canteen_buy",
		target = 1,
		chapter = 2,
		prerequisiteIds = { "story_ch2_sapa_ibu_kantin" },
		reward = { coins = 30, stars = 1, xp = 65 },
	},
	{
		id = "story_ch3_wudhu_shalat",
		title = "Bab 3: Menjaga Waktu Ibadah",
		description = "Laksanakan wudhu dan shalat dengan tertib sebagai wujud syukur serta "
			.. "latihan kedisiplinan siswa Cimpon.",
		kind = "story",
		eventType = "worship",
		target = 1,
		chapter = 3,
		prerequisiteIds = { "story_ch2_jajan_sehat_kantin" },
		reward = { coins = 35, stars = 2, xp = 80 },
	},
	{
		id = "story_ch3_kunjungi_masjid_darussalam",
		title = "Bab 3: Menyusuri Gang ke Masjid Darussalam",
		description = "Jalan pelan melewati Gang Masjid menuju Masjid Darussalam di Dusun Cimpon "
			.. "dan amati lingkungan sekitarnya.",
		kind = "story",
		eventType = "landmark_visit",
		target = 1,
		targetFilter = "masjid_darussalam",
		chapter = 3,
		prerequisiteIds = { "story_ch3_wudhu_shalat" },
		reward = { coins = 40, stars = 2, xp = 85 },
	},
	{
		id = "story_ch3_sapa_penjaga_masjid",
		title = "Bab 3: Sapa Penjaga Masjid",
		description = "Sapa Penjaga Masjid Darussalam dengan ramah dan dengarkan pesan menjaga "
			.. "kebersihan tempat ibadah.",
		kind = "story",
		eventType = "npc_talk",
		target = 1,
		targetFilter = "penjaga_masjid",
		chapter = 3,
		prerequisiteIds = { "story_ch3_kunjungi_masjid_darussalam" },
		reward = { coins = 45, stars = 2, xp = 95 },
	},
	{
		id = "story_ch4_tinjau_toko_mbak_sati",
		title = "Bab 4: Mengamati Proyek Toko Mbak Sati",
		description = "Kunjungi area Toko Mbak Sati di tepi Jl. Samas Kretek dari luar pagar "
			.. "seng proyek. Bangunan ini masih sedang dalam pembangunan (UNDER CONSTRUCTION) "
			.. "dengan fondasi dan kolom beton setengah jadi.",
		kind = "story",
		eventType = "landmark_visit",
		target = 1,
		targetFilter = "toko_mbak_sati",
		chapter = 4,
		prerequisiteIds = { "story_ch3_sapa_penjaga_masjid" },
		reward = { coins = 45, stars = 2, xp = 100 },
	},
	{
		id = "story_ch4_sapa_mandor_proyek",
		title = "Bab 4: Pesan Keselamatan Mandor Proyek",
		description = "Sapa Mandor Proyek di dekat pagar seng proyek Toko Mbak Sati. Ingat "
			.. "nggih, karena pembangunan masih berjalan, anak-anak wajib tetap di luar area "
			.. "proyek demi keselamatan!",
		kind = "story",
		eventType = "npc_talk",
		target = 1,
		targetFilter = "mandor_proyek",
		chapter = 4,
		prerequisiteIds = { "story_ch4_tinjau_toko_mbak_sati" },
		reward = { coins = 55, stars = 2, xp = 115 },
	},
	{
		id = "story_ch5_kunjungi_nana_pancing",
		title = "Bab 5: Mampir ke Nana Pancing",
		description = "Lanjutkan perjalanan ke timur melewati tepi utara Jl. Samas Kretek untuk "
			.. "mengunjungi landmark Nana Pancing di Dusun Cimpon.",
		kind = "story",
		eventType = "landmark_visit",
		target = 1,
		targetFilter = "nana_pancing",
		chapter = 5,
		prerequisiteIds = { "story_ch4_sapa_mandor_proyek" },
		reward = { coins = 60, stars = 2, xp = 125 },
	},
	{
		id = "story_ch5_pesta_prestasi_cimpon",
		title = "Bab 5: Pesta Prestasi Dusun Cimpon",
		description = "Tutup perjalanan ceritamu dengan bergabung dalam 1 Turnamen Kuis sekolah! "
			.. "Tunjukkan semangat belajar dan sportivitas sebagai Penjaga Dusun Cimpon. Matur "
			.. "nuwun!",
		kind = "story",
		eventType = "tournament_join",
		target = 1,
		chapter = 5,
		prerequisiteIds = { "story_ch5_kunjungi_nana_pancing" },
		reward = {
			coins = 150,
			stars = 5,
			xp = 250,
			badgeId = "penjaga_dusun_cimpon",
			titleId = "penjaga_dusun_cimpon",
		},
	},
}

local started = false
local remotesRef: any = nil
local removingConn: RBXScriptConnection? = nil

local questDefs: { Types.QuestDef } = {}
local questDefById: { [string]: Types.QuestDef } = {}
local serviceCache: { [string]: any } = {}
local serviceLookupFailed: { [string]: boolean } = {}

local loadedUsers: { [number]: boolean } = {}
local memoryCache: { [number]: StoredQuestData } = {}
local activeClaims: { [number]: boolean } = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function sanitizeUserId(userId: any): number?
	if not isFiniteNumber(userId) then
		return nil
	end
	local uid = math.floor(userId)
	if uid == 0 then
		return nil
	end
	return uid
end

local function sanitizeNonNegInt(value: any): number
	if not isFiniteNumber(value) or value <= 0 then
		return 0
	end
	return math.floor(value)
end

local function getUtcDayKey(nowTime: number?): string
	local timestamp = if nowTime ~= nil and isFiniteNumber(nowTime)
		then math.floor(nowTime)
		else os.time()
	return os.date("!%Y-%m-%d", timestamp) :: string
end

local function getUtcWeekKey(nowTime: number?): string
	local timestamp = if nowTime ~= nil and isFiniteNumber(nowTime)
		then math.floor(nowTime)
		else os.time()
	local yearStr = tostring(os.date("!%Y", timestamp))
	local weekNum = tonumber(tostring(os.date("!%W", timestamp))) or 0
	if weekNum < 1 then
		weekNum = 1
	elseif weekNum > 53 then
		weekNum = 53
	end
	return string.format("%s_W%02d", yearStr, weekNum)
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
	warn(string.format("[QuestService] Gagal memuat %s: %s", moduleName, tostring(mod)))
	return nil
end

local function cloneReward(reward: Types.QuestReward): Types.QuestReward
	return {
		coins = reward.coins,
		stars = reward.stars,
		xp = reward.xp,
		badgeId = reward.badgeId,
		titleId = reward.titleId,
	}
end

local function cloneQuestDef(def: Types.QuestDef): Types.QuestDef
	local prereqs: { string }? = nil
	if def.prerequisiteIds ~= nil then
		local copy: { string } = table.create(#def.prerequisiteIds)
		for i, prereqId in ipairs(def.prerequisiteIds) do
			copy[i] = prereqId
		end
		prereqs = copy
	end

	return {
		id = def.id,
		title = def.title,
		description = def.description,
		kind = def.kind,
		eventType = def.eventType,
		target = def.target,
		targetFilter = def.targetFilter,
		chapter = def.chapter,
		prerequisiteIds = prereqs,
		reward = cloneReward(def.reward),
	}
end

local function sanitizeQuestDef(raw: any): Types.QuestDef?
	if type(raw) ~= "table" then
		return nil
	end
	if
		type(raw.id) ~= "string"
		or #raw.id == 0
		or type(raw.title) ~= "string"
		or type(raw.description) ~= "string"
		or type(raw.kind) ~= "string"
		or not VALID_KINDS[raw.kind]
		or type(raw.eventType) ~= "string"
		or not VALID_EVENT_TYPES[raw.eventType]
		or not isFiniteNumber(raw.target)
		or raw.target < 1
		or type(raw.reward) ~= "table"
	then
		return nil
	end

	local prereqs: { string }? = nil
	if type(raw.prerequisiteIds) == "table" then
		local list: { string } = {}
		for _, item in ipairs(raw.prerequisiteIds) do
			if type(item) == "string" and #item > 0 then
				table.insert(list, item)
			end
		end
		if #list > 0 then
			prereqs = list
		end
	end

	local reward: Types.QuestReward = {
		coins = sanitizeNonNegInt(raw.reward.coins),
		stars = sanitizeNonNegInt(raw.reward.stars),
		xp = sanitizeNonNegInt(raw.reward.xp),
		badgeId = if type(raw.reward.badgeId) == "string" and #raw.reward.badgeId > 0
			then raw.reward.badgeId
			else nil,
		titleId = if type(raw.reward.titleId) == "string" and #raw.reward.titleId > 0
			then raw.reward.titleId
			else nil,
	}

	return {
		id = raw.id,
		title = raw.title,
		description = raw.description,
		kind = raw.kind :: Types.QuestKind,
		eventType = raw.eventType :: Types.QuestEventType,
		target = math.floor(raw.target),
		targetFilter = if type(raw.targetFilter) == "string" and #raw.targetFilter > 0
			then raw.targetFilter
			else nil,
		chapter = if isFiniteNumber(raw.chapter) then math.floor(raw.chapter) else nil,
		prerequisiteIds = prereqs,
		reward = reward,
	}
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

local function loadQuestDefinitions(): ()
	local candidateDefs: { Types.QuestDef }? = nil
	local questsData = ServerStorage:FindFirstChild("QuestsData")
	local target: Instance? = questsData
	if questsData ~= nil and questsData:IsA("Folder") then
		target = questsData:FindFirstChild("quests_v4")
	end

	local decoded = decodeDataInstance(target)
	if type(decoded) == "table" then
		local list = if type(decoded.quests) == "table" then decoded.quests else decoded
		local parsed: { Types.QuestDef } = {}
		local seen: { [string]: boolean } = {}
		for _, rawDef in ipairs(list) do
			local def = sanitizeQuestDef(rawDef)
			if def ~= nil and not seen[def.id] then
				seen[def.id] = true
				table.insert(parsed, def)
			end
		end
		if #parsed > 0 then
			candidateDefs = parsed
		end
	end

	local source = candidateDefs or DEFAULT_QUEST_DEFS
	table.clear(questDefs)
	table.clear(questDefById)
	for _, def in ipairs(source) do
		local clean = cloneQuestDef(def)
		table.insert(questDefs, clean)
		questDefById[clean.id] = clean
	end
end

local function createDefaultStoredData(): StoredQuestData
	local states: { [string]: RawQuestEntry } = {}
	for _, def in ipairs(questDefs) do
		states[def.id] = {
			progress = 0,
			completed = false,
			claimed = false,
		}
	end
	return {
		dayKey = getUtcDayKey(),
		weekKey = getUtcWeekKey(),
		states = states,
	}
end

local function normalizeStoredData(raw: any): (StoredQuestData, boolean)
	local nowDay = getUtcDayKey()
	local nowWeek = getUtcWeekKey()
	local resetDaily = false
	local resetWeekly = false
	local changed = false

	local storedDay = nowDay
	local storedWeek = nowWeek
	local rawStates: { [any]: any } = {}

	if type(raw) == "table" then
		if type(raw.dayKey) == "string" and #raw.dayKey > 0 then
			storedDay = raw.dayKey
		else
			changed = true
		end
		if type(raw.weekKey) == "string" and #raw.weekKey > 0 then
			storedWeek = raw.weekKey
		else
			changed = true
		end
		if type(raw.states) == "table" then
			rawStates = raw.states
		end
	else
		changed = true
	end

	if storedDay ~= nowDay then
		resetDaily = true
		changed = true
	end
	if storedWeek ~= nowWeek then
		resetWeekly = true
		changed = true
	end

	local states: { [string]: RawQuestEntry } = {}
	for _, def in ipairs(questDefs) do
		local shouldReset = (def.kind == "daily" and resetDaily)
			or (def.kind == "weekly" and resetWeekly)
		local rawEntry = rawStates[def.id]
		if not shouldReset and type(rawEntry) == "table" then
			local progress = math.clamp(sanitizeNonNegInt(rawEntry.progress), 0, def.target)
			local completed = rawEntry.completed == true or progress >= def.target
			if completed then
				progress = def.target
			end
			local claimed = completed and rawEntry.claimed == true
			states[def.id] = {
				progress = progress,
				completed = completed,
				claimed = claimed,
			}
		else
			states[def.id] = {
				progress = 0,
				completed = false,
				claimed = false,
			}
			if rawEntry ~= nil then
				changed = true
			end
		end
	end

	local completedSecrets: { [string]: boolean }? = nil
	if type(raw) == "table" and type(raw.completedSecrets) == "table" then
		local copy: { [string]: boolean } = {}
		local count = 0
		for missionId, done in pairs(raw.completedSecrets) do
			if type(missionId) == "string" and #missionId > 0 and done == true then
				copy[missionId] = true
				count += 1
			end
		end
		if count > 0 then
			completedSecrets = copy
		end
	end

	return {
		dayKey = nowDay,
		weekKey = nowWeek,
		states = states,
		completedSecrets = completedSecrets,
	},
		changed
end

local function cloneStoredData(data: StoredQuestData): StoredQuestData
	local statesCopy: { [string]: RawQuestEntry } = {}
	for questId, entry in pairs(data.states) do
		statesCopy[questId] = {
			progress = entry.progress,
			completed = entry.completed,
			claimed = entry.claimed,
		}
	end
	local secretsCopy: { [string]: boolean }? = nil
	if data.completedSecrets ~= nil then
		local map: { [string]: boolean } = {}
		for missionId, done in pairs(data.completedSecrets) do
			if done then
				map[missionId] = true
			end
		end
		secretsCopy = map
	end
	return {
		dayKey = data.dayKey,
		weekKey = data.weekKey,
		states = statesCopy,
		completedSecrets = secretsCopy,
	}
end

local function toClientState(def: Types.QuestDef, entry: RawQuestEntry?): Types.QuestState
	local progress = if entry ~= nil then math.clamp(entry.progress, 0, def.target) else 0
	local completed = entry ~= nil and (entry.completed == true or progress >= def.target)
	if completed then
		progress = def.target
	end
	return {
		questId = def.id,
		progress = progress,
		target = def.target,
		completed = completed,
		claimed = completed and entry ~= nil and entry.claimed == true,
	}
end

local function sanitizeForPersistence(raw: any): StoredQuestData
	local normalized = normalizeStoredData(raw)
	return normalized
end

local function ensureUserLoaded(userId: number): StoredQuestData
	local dp = getSiblingService("DataPersistenceService")
	if dp ~= nil and type(dp.load) == "function" then
		if not loadedUsers[userId] then
			loadedUsers[userId] = true
			local ok, raw = pcall(
				dp.load,
				PERSISTENCE_NAMESPACE,
				userId,
				createDefaultStoredData,
				sanitizeForPersistence
			)
			if ok and type(raw) == "table" then
				local normalized = normalizeStoredData(raw)
				memoryCache[userId] = cloneStoredData(normalized)
				return normalized
			end
		end
	end

	local existing = memoryCache[userId]
	local normalized, changed = normalizeStoredData(existing)
	memoryCache[userId] = cloneStoredData(normalized)
	if changed and dp ~= nil and type(dp.update) == "function" then
		pcall(dp.update, PERSISTENCE_NAMESPACE, userId, function(raw: any)
			local nextData = normalizeStoredData(raw)
			return nextData
		end)
	end
	return normalized
end

local function updateStoredData(
	userId: number,
	transformFn: (data: StoredQuestData) -> (boolean, StoredQuestData)
): (boolean, StoredQuestData, boolean)
	ensureUserLoaded(userId)

	local dp = getSiblingService("DataPersistenceService")
	if dp ~= nil and type(dp.update) == "function" then
		local evaluated = false
		local didMutate = false
		local pcallOk, updateOk, resultData = pcall(
			dp.update,
			PERSISTENCE_NAMESPACE,
			userId,
			function(raw: any)
				local normalized = normalizeStoredData(raw)
				evaluated = true
				local changed, nextData = transformFn(normalized)
				didMutate = changed
				return nextData
			end
		)

		if pcallOk and evaluated then
			local normalized = normalizeStoredData(resultData)
			if not didMutate then
				return false, normalized, true
			end
			if updateOk == true then
				memoryCache[userId] = cloneStoredData(normalized)
				return true, normalized, true
			end
			return false, normalized, false
		end
	end

	local normalized = normalizeStoredData(memoryCache[userId])
	local changed, nextData = transformFn(normalized)
	if not changed then
		return false, nextData, true
	end
	memoryCache[userId] = cloneStoredData(nextData)
	return true, nextData, true
end

local function matchesFilter(targetFilter: string?, filterValue: string?): boolean
	if targetFilter == nil or #targetFilter == 0 then
		return true
	end
	if type(filterValue) ~= "string" or #filterValue == 0 then
		return false
	end
	local expected = string.lower(targetFilter)
	local actual = string.lower(filterValue)
	return actual == expected or string.find(actual, expected, 1, true) ~= nil
end

local function arePrerequisitesMet(
	def: Types.QuestDef,
	snapshotStates: { [string]: RawQuestEntry }
): boolean
	local prereqs = def.prerequisiteIds
	if prereqs == nil or #prereqs == 0 then
		return true
	end
	for _, prereqId in ipairs(prereqs) do
		local entry = snapshotStates[prereqId]
		if entry == nil or entry.completed ~= true then
			return false
		end
	end
	return true
end

local function notifyStoryArc(userId: number): ()
	local storyService = getSiblingService("StoryArcService")
	if storyService ~= nil and type(storyService.onQuestProgressUpdated) == "function" then
		pcall(storyService.onQuestProgressUpdated, userId)
	end
end

local function grantQuestRewards(userId: number, def: Types.QuestDef): ()
	local reward = def.reward
	if reward.coins > 0 or reward.stars > 0 then
		local economy = getSiblingService("EconomyService")
		if economy ~= nil and type(economy.awardActivity) == "function" then
			local ok, err = pcall(
				economy.awardActivity,
				userId,
				"quest_" .. def.id,
				reward.coins,
				reward.stars,
				nil
			)
			if not ok then
				warn(
					string.format(
						"[QuestService] awardActivity gagal userId=%d quest=%s: %s",
						userId,
						def.id,
						tostring(err)
					)
				)
			end
		end
	end

	local progression = getSiblingService("ProgressionService")
	if progression ~= nil then
		if reward.xp > 0 and type(progression.addXp) == "function" then
			pcall(progression.addXp, userId, reward.xp, "quest_" .. def.id)
		end
		if
			reward.titleId ~= nil
			and #reward.titleId > 0
			and type(progression.unlockTitle) == "function"
		then
			pcall(progression.unlockTitle, userId, reward.titleId)
		end
	end

	if reward.badgeId ~= nil and #reward.badgeId > 0 then
		local report = getSiblingService("ReportService")
		if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
			pcall(report.recordSchoolActivityBadge, userId, reward.badgeId)
		end
	end
end

local QuestService = {}

function QuestService.start(remotes: any?): ()
	if remotes ~= nil then
		remotesRef = remotes
	end
	if started then
		return
	end
	started = true

	loadQuestDefinitions()

	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			local userId = player.UserId
			local dp = getSiblingService("DataPersistenceService")
			if dp ~= nil and type(dp.flushUser) == "function" then
				pcall(dp.flushUser, userId)
			end
			loadedUsers[userId] = nil
			memoryCache[userId] = nil
			activeClaims[userId] = nil
		end)
	end
end

function QuestService.getDefs(): { Types.QuestDef }
	if #questDefs == 0 then
		loadQuestDefinitions()
	end
	local copy: { Types.QuestDef } = table.create(#questDefs)
	for i, def in ipairs(questDefs) do
		copy[i] = cloneQuestDef(def)
	end
	return copy
end

function QuestService.getQuestStates(userId: number): QuestStatesPayload
	if #questDefs == 0 then
		loadQuestDefinitions()
	end

	local safeUserId = sanitizeUserId(userId)
	local defsCopy = QuestService.getDefs()
	if safeUserId == nil then
		local emptyStates: { [string]: Types.QuestState } = {}
		for _, def in ipairs(questDefs) do
			emptyStates[def.id] = toClientState(def, nil)
		end
		return {
			defs = defsCopy,
			states = emptyStates,
			dayKey = getUtcDayKey(),
			weekKey = getUtcWeekKey(),
		}
	end

	local data = ensureUserLoaded(safeUserId)
	local states: { [string]: Types.QuestState } = {}
	for _, def in ipairs(questDefs) do
		states[def.id] = toClientState(def, data.states[def.id])
	end
	return {
		defs = defsCopy,
		states = states,
		dayKey = data.dayKey,
		weekKey = data.weekKey,
	}
end

function QuestService.recordEvent(
	userId: number,
	eventType: Types.QuestEventType,
	filterValue: string?,
	amount: number?
): number
	if #questDefs == 0 then
		loadQuestDefinitions()
	end

	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil or type(eventType) ~= "string" or not VALID_EVENT_TYPES[eventType] then
		return 0
	end

	local clampedAmount = 1
	if amount ~= nil then
		if not isFiniteNumber(amount) or amount <= 0 then
			return 0
		end
		clampedAmount = math.clamp(math.floor(amount), 1, MAX_EVENT_AMOUNT)
	end

	local changedList: { { questId: string, state: Types.QuestState } } = {}
	local storyCompleted = false

	local updated, nextData = updateStoredData(safeUserId, function(data: StoredQuestData)
		local snapshot: { [string]: RawQuestEntry } = {}
		for qId, entry in pairs(data.states) do
			snapshot[qId] = {
				progress = entry.progress,
				completed = entry.completed,
				claimed = entry.claimed,
			}
		end

		table.clear(changedList)
		storyCompleted = false

		for _, def in ipairs(questDefs) do
			if
				def.eventType == eventType
				and matchesFilter(def.targetFilter, filterValue)
				and arePrerequisitesMet(def, snapshot)
			then
				local entry = data.states[def.id]
				if entry == nil then
					entry = { progress = 0, completed = false, claimed = false }
					data.states[def.id] = entry
				end
				if not entry.completed then
					local nextProgress = math.min(def.target, entry.progress + clampedAmount)
					if nextProgress > entry.progress then
						entry.progress = nextProgress
						if nextProgress >= def.target then
							entry.completed = true
							if def.kind == "story" then
								storyCompleted = true
							end
						end
						table.insert(changedList, {
							questId = def.id,
							state = toClientState(def, entry),
						})
					end
				end
			end
		end

		return #changedList > 0, data
	end)

	if not updated or #changedList == 0 then
		return 0
	end

	local player = Players:GetPlayerByUserId(safeUserId)
	if player ~= nil and remotesRef ~= nil and remotesRef.QuestUpdated ~= nil then
		for _, item in ipairs(changedList) do
			remotesRef.QuestUpdated:FireClient(player, {
				questId = item.questId,
				state = item.state,
				dayKey = nextData.dayKey,
				weekKey = nextData.weekKey,
			})
		end
	end

	if storyCompleted then
		notifyStoryArc(safeUserId)
	end

	return #changedList
end

function QuestService.claimReward(player: Player, questId: string): ClaimRewardResult
	if #questDefs == 0 then
		loadQuestDefinitions()
	end

	local safeUserId = if player ~= nil then sanitizeUserId(player.UserId) else nil
	if safeUserId == nil then
		return {
			ok = false,
			message = "Pemain tidak valid.",
			reward = nil,
			state = nil,
		}
	end

	if type(questId) ~= "string" or #questId == 0 then
		return {
			ok = false,
			message = "ID misi tidak valid.",
			reward = nil,
			state = nil,
		}
	end

	local def = questDefById[questId]
	if def == nil then
		return {
			ok = false,
			message = "Misi tidak ditemukan.",
			reward = nil,
			state = nil,
		}
	end

	if activeClaims[safeUserId] then
		return {
			ok = false,
			message = "Klaim hadiah sedang diproses. Tunggu sebentar ya.",
			reward = nil,
			state = nil,
		}
	end
	activeClaims[safeUserId] = true

	local failReason = ""
	-- Persist claimed = true before calling reward services to prevent double-claims.
	local claimedOk, nextData, persisted = updateStoredData(
		safeUserId,
		function(data: StoredQuestData)
			failReason = ""
			local entry = data.states[def.id]
			if entry == nil or entry.completed ~= true then
				failReason = "not_completed"
				return false, data
			end
			if entry.claimed == true then
				failReason = "already_claimed"
				return false, data
			end
			entry.claimed = true
			return true, data
		end
	)

	if not claimedOk then
		activeClaims[safeUserId] = nil
		local message = if not persisted
			then "Gagal menyimpan status klaim. Silakan coba lagi."
			elseif failReason == "already_claimed" then "Hadiah misi ini sudah diklaim."
			else "Misi belum selesai."
		return {
			ok = false,
			message = message,
			reward = nil,
			state = toClientState(def, nextData.states[def.id]),
		}
	end

	grantQuestRewards(safeUserId, def)
	if def.kind == "story" then
		notifyStoryArc(safeUserId)
	end

	activeClaims[safeUserId] = nil

	return {
		ok = true,
		message = string.format('Hadiah misi "%s" berhasil diklaim!', def.title),
		reward = cloneReward(def.reward),
		state = toClientState(def, nextData.states[def.id]),
	}
end

function QuestService.isQuestCompleted(userId: number, questId: string): boolean
	if #questDefs == 0 then
		loadQuestDefinitions()
	end

	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil or type(questId) ~= "string" or questDefById[questId] == nil then
		return false
	end

	local data = ensureUserLoaded(safeUserId)
	local entry = data.states[questId]
	return entry ~= nil and entry.completed == true
end

function QuestService.recordSecretCompleted(userId: number, missionId: string): boolean
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil or type(missionId) ~= "string" or #missionId == 0 then
		return false
	end

	local updated = updateStoredData(safeUserId, function(data: StoredQuestData)
		local secrets = data.completedSecrets
		if secrets == nil then
			secrets = {}
			data.completedSecrets = secrets
		end
		if secrets[missionId] == true then
			return false, data
		end
		secrets[missionId] = true
		return true, data
	end)

	if updated then
		notifyStoryArc(safeUserId)
	end
	return updated
end

return QuestService
