--!strict

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

type SecretMissionTriggerType =
	Types.SecretMissionTriggerType
	| "newspaper_clue"
	| "affinity_talk"
	| "cook_gift"

type SecretMissionDef = {
	id: string,
	title: string,
	hint: string,
	description: string,
	triggerType: SecretMissionTriggerType,
	npcId: string?,
	nodeId: string?,
	requiredWeather: Types.WeatherId?,
	requiredHourMin: number?,
	requiredHourMax: number?,
	clueId: string?,
	requiredAffinity: number?,
	recipeId: string?,
	rewardCoins: number,
	rewardStars: number,
	rewardXp: number,
	badgeId: string?,
}

export type V7ProgressSummary = {
	total: number,
	discovered: number,
	claimed: number,
	unlocked26Badge: boolean,
	unlocked26Title: boolean,
}

export type ServiceDeps = {
	remotes: any?,
	dataPersistence: any?,
	economyService: any?,
	progressionService: any?,
	reportService: any?,
	weatherService: any?,
	scheduleService: any?,
	clueParent: Instance?,
}

export type ClientMissionEntry = {
	id: string,
	status: Types.SecretMissionStatus,
	progress: number,
	target: number,
	discoveredAt: number?,
	completedAt: number?,
	title: string,
	description: string,
	hint: string,
}

export type ClientMissionsPayload = {
	missions: { ClientMissionEntry },
	undiscoveredCount: number,
	totalCount: number,
}

export type TriggerResult = {
	ok: boolean,
	reason: string?,
	missionId: string?,
	alreadyClaimed: boolean?,
	rewardCoins: number?,
	rewardStars: number?,
	rewardXp: number?,
	milestoneUnlocked: boolean?,
	badgeId: string?,
	title: string?,
	message: string,
}

local STUDS_PER_METER = Config.STUDS_PER_METER
local CLUE_PROXIMITY_METERS = 10
local CLUE_PROXIMITY_STUDS = CLUE_PROXIMITY_METERS * STUDS_PER_METER
local CLUE_PROMPT_DISTANCE_STUDS = 12
local CLUE_COOLDOWN_SEC = 0.5
local V7_CONFIG = Config.SECRET_V7_CONFIG
local V7_TOTAL_MISSIONS = V7_CONFIG.totalMissions
local V7_BADGE_ID = V7_CONFIG.badgeId
local V7_TITLE_ID = "detektif_legenda_cimpon"
local V7_TITLE_LABEL = V7_CONFIG.title

local MAX_CLUE_ALLOWLIST = V7_CONFIG.maxCluesActive
local MAX_CLUE_PARTS = V7_CONFIG.maxCluesActive
local CLUE_FOLDER_NAME = "SecretMissionClues"
local CLUE_TAG = "CimponQuestTarget"
local CLUE_MARKER_COLOR = Color3.fromRGB(238, 194, 68)
local CLUE_MARKER_SIZE = Vector3.new(0.85, 0.35, 0.85)
local CLUE_HEIGHT_OFFSET = 0.9

local MILESTONE_CLAIM_COUNT = 3
local MILESTONE_BADGE_ID = Config.SECRET_MISSION_CONFIG.badgeId
local MILESTONE_TITLE_ID = "detektif_dusun_cimpon"
local MILESTONE_TITLE_LABEL = Config.SECRET_MISSION_CONFIG.title
local FINALE_MISSION_ID = "sec_harta_waktu_hujan"

local VALID_TRIGGER_TYPES: { [string]: boolean } = {
	dialog_choice = true,
	clue_inspect = true,
	weather_talk = true,
	time_talk = true,
	newspaper_clue = true,
	affinity_talk = true,
	cook_gift = true,
}

local VALID_WEATHER_IDS: { [string]: boolean } = {
	cerah = true,
	berawan = true,
	gerimis = true,
	hujan_ringan = true,
	pelangi = true,
}

-- Canonical fallback definitions matching secret_missions_v5.json (12 IDs).
local DEFAULT_MISSIONS: { SecretMissionDef } = {
	{
		id = "sec_bekal_bu_sari",
		title = "Bekal Pagi Bu Sari",
		hint = "Ibu Kantin menyimpan resep bekal sehat untuk siswa rajin.",
		description = "Sapa Bu Sari di kantin dan dengarkan kisah bekal pagi Dusun Cimpon.",
		triggerType = "dialog_choice",
		npcId = "ibu_kantin",
		nodeId = "kantin",
		rewardCoins = 30,
		rewardStars = 1,
		rewardXp = 50,
	},
	{
		id = "sec_payung_kakek",
		title = "Payung Kakek Saat Gerimis",
		hint = "Kakek penjaga masjid senang ditemani saat langit mulai rintik.",
		description = "Temui penjaga Masjid Darussalam ketika hujan ringan turun.",
		triggerType = "weather_talk",
		npcId = "penjaga_masjid",
		nodeId = "masjid_gate_out",
		requiredWeather = "hujan_ringan",
		rewardCoins = 45,
		rewardStars = 3,
		rewardXp = 65,
	},
	{
		id = "sec_umpan_pak_nana",
		title = "Umpan Rahasia Pak Nana",
		hint = "Pemilik kolam Nana Pancing punya racikan umpan khusus.",
		description = "Ajak bicara Pak Nana tentang tips memancing ikan langka di dusun.",
		triggerType = "dialog_choice",
		npcId = "pemilik_nana_pancing",
		nodeId = "j2_nana_front",
		rewardCoins = 35,
		rewardStars = 1,
		rewardXp = 55,
	},
	{
		id = "sec_catatan_perpus",
		title = "Catatan Lama Perpustakaan",
		hint = "Ada secarik kertas berkilau di dekat pintu perpustakaan.",
		description = "Periksa catatan tua di depan Perpustakaan SDN Cimpon.",
		triggerType = "clue_inspect",
		nodeId = "perpus_depan",
		clueId = "clue_catatan_perpus",
		rewardCoins = 35,
		rewardStars = 1,
		rewardXp = 60,
	},
	{
		id = "sec_pesan_mandor_wip",
		title = "Pesan Keselamatan Mandor",
		hint = "Mandor proyek Toko Mbak Sati ingin berbagi pesan bagi pelajar.",
		description = "Temui mandor proyek di luar pagar dan simak pesan keselamatan kerja.",
		triggerType = "dialog_choice",
		npcId = "mandor_proyek",
		nodeId = "g3_south_end",
		rewardCoins = 35,
		rewardStars = 1,
		rewardXp = 55,
	},
	{
		id = "sec_bunga_pelangi",
		title = "Bunga Setelah Pelangi",
		hint = "Bu Endang mencari cerita hanya saat pelangi tampak.",
		description = "Temui Bu Endang ketika cuaca pelangi muncul di Cimpon.",
		triggerType = "weather_talk",
		npcId = "bu_endang",
		nodeId = "g3_north_res",
		requiredWeather = "pelangi",
		rewardCoins = 55,
		rewardStars = 4,
		rewardXp = 80,
	},
	{
		id = "sec_kucing_mushola",
		title = "Jejak Kucing Mushola",
		hint = "Sesuatu yang kecil berkilau di dekat serambi mushola sekolah.",
		description = "Amati jejak dan kalung kucing mungil di depan mushola SDN Cimpon.",
		triggerType = "clue_inspect",
		nodeId = "mushola_depan",
		clueId = "clue_kucing_mushola",
		rewardCoins = 30,
		rewardStars = 2,
		rewardXp = 55,
	},
	{
		id = "sec_teka_teki_aksara",
		title = "Teka-Teki Aksara Jawa",
		hint = "Guru kelas menyimpan satu teka-teki aksara untuk murid teliti.",
		description = "Pecahkan pesan aksara Jawa bersama guru kelas di SDN Cimpon.",
		triggerType = "dialog_choice",
		npcId = "guru_kelas",
		nodeId = "teras_tengah",
		rewardCoins = 40,
		rewardStars = 1,
		rewardXp = 70,
	},
	{
		id = "sec_surat_adik",
		title = "Surat Pagi untuk Adik",
		hint = "Dimas membawa titipan surat hanya saat siang hari.",
		description = "Temui Dimas antara pukul 12.30 hingga 13.30 WIB untuk menerima surat.",
		triggerType = "time_talk",
		npcId = "dimas_k6",
		nodeId = "gerbang",
		requiredHourMin = 12.5,
		requiredHourMax = 13.5,
		rewardCoins = 40,
		rewardStars = 1,
		rewardXp = 65,
	},
	{
		id = "sec_kunci_loker_tua",
		title = "Kunci Loker Tua",
		hint = "Kilau logam kecil tersembunyi di dekat deretan loker siswa.",
		description = "Temukan kunci tua di depan area loker SDN Cimpon.",
		triggerType = "clue_inspect",
		nodeId = "loker_depan",
		clueId = "clue_kunci_loker",
		rewardCoins = 45,
		rewardStars = 1,
		rewardXp = 70,
	},
	{
		id = "sec_resep_mie_merapi",
		title = "Rahasia Kuah Mie Merapi",
		hint = "Pak Budi di depan Jl. Samas Kretek menyimpan cerita bumbu dusun.",
		description = "Ngobrol santai dengan Pak Budi tentang sejarah Mie Ayam Merapi 2.",
		triggerType = "dialog_choice",
		npcId = "pak_budi",
		nodeId = "j2_merapi_front",
		rewardCoins = 35,
		rewardStars = 1,
		rewardXp = 55,
	},
	{
		id = "sec_harta_waktu_hujan",
		title = "Harta Waktu Hujan",
		hint = "Messi hanya menceritakan legenda lama saat hujan ringan.",
		description = "Temui Messi saat hujan ringan turun di Dusun Cimpon.",
		triggerType = "weather_talk",
		npcId = "messi_k6",
		nodeId = "j2_rumah_messi",
		requiredWeather = "hujan_ringan",
		rewardCoins = 50,
		rewardStars = 3,
		rewardXp = 75,
		badgeId = MILESTONE_BADGE_ID,
	},
}

local SecretMissionService = {}

local started = false
local definitionsLoaded = false
local missionDefs: { SecretMissionDef } = {}
local missionById: { [string]: SecretMissionDef } = {}
local clueMissionById: { [string]: SecretMissionDef } = {}
local cluePartsById: { [string]: BasePart } = {}

local depsRef: ServiceDeps = {}
local serviceCache: { [string]: any } = {}
local clueFolder: Folder? = nil
local removingConn: RBXScriptConnection? = nil
local promptConns: { RBXScriptConnection } = {}

local inFlightUsers: { [number]: boolean } = {}
local clueCooldowns: { [number]: number } = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function sanitizeNonEmptyString(value: any): string?
	if type(value) ~= "string" then
		return nil
	end
	local trimmed = string.gsub(value, "^%s*(.-)%s*$", "%1")
	if #trimmed == 0 then
		return nil
	end
	return trimmed
end

local function sanitizeNonNegativeInt(value: any, fallback: number): number
	if not isFiniteNumber(value) or value < 0 then
		return fallback
	end
	return math.floor(value)
end

local function isValidPlayer(player: any): boolean
	return typeof(player) == "Instance"
		and player:IsA("Player")
		and isFiniteNumber(player.UserId)
		and player.UserId > 0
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

local function getSecretMissionEvent(): RemoteEvent?
	local remotes = depsRef.remotes
	if type(remotes) == "table" then
		local evt = remotes.SecretMissionEvent
		if typeof(evt) == "Instance" and evt:IsA("RemoteEvent") then
			return evt
		end
	end
	local folder = ReplicatedStorage:FindFirstChild(Remotes.FOLDER_NAME)
	if folder == nil then
		return nil
	end
	local inst = folder:FindFirstChild(Remotes.NAMES.SecretMissionEvent)
	if inst ~= nil and inst:IsA("RemoteEvent") then
		return inst
	end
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

local function sanitizeMissionDef(raw: any): SecretMissionDef?
	if type(raw) ~= "table" then
		return nil
	end
	local id = sanitizeNonEmptyString(raw.id)
	local title = sanitizeNonEmptyString(raw.title)
	local description = sanitizeNonEmptyString(raw.description)
	local hint = sanitizeNonEmptyString(raw.hint) or ""
	local triggerType = sanitizeNonEmptyString(raw.triggerType)
	if
		id == nil
		or title == nil
		or description == nil
		or triggerType == nil
		or not VALID_TRIGGER_TYPES[triggerType]
	then
		return nil
	end

	local rawWeather = sanitizeNonEmptyString(raw.requiredWeather)
	local requiredWeather: Types.WeatherId? = nil
	if rawWeather ~= nil and VALID_WEATHER_IDS[rawWeather] then
		requiredWeather = rawWeather :: Types.WeatherId
	end

	local hourMin: number? = if isFiniteNumber(raw.requiredHourMin)
		then math.clamp(raw.requiredHourMin, 0, 24)
		else nil
	local hourMax: number? = if isFiniteNumber(raw.requiredHourMax)
		then math.clamp(raw.requiredHourMax, 0, 24)
		else nil

	local requiredAffinity: number? = if isFiniteNumber(raw.requiredAffinity)
		then math.max(0, math.floor(raw.requiredAffinity))
		else nil

	return {
		id = id,
		title = title,
		hint = hint,
		description = description,
		triggerType = triggerType :: SecretMissionTriggerType,
		npcId = sanitizeNonEmptyString(raw.npcId),
		nodeId = sanitizeNonEmptyString(raw.nodeId),
		requiredWeather = requiredWeather,
		requiredHourMin = hourMin,
		requiredHourMax = hourMax,
		clueId = sanitizeNonEmptyString(raw.clueId),
		requiredAffinity = requiredAffinity,
		recipeId = sanitizeNonEmptyString(raw.recipeId),
		rewardCoins = sanitizeNonNegativeInt(raw.rewardCoins, 0),
		rewardStars = sanitizeNonNegativeInt(raw.rewardStars, 0),
		rewardXp = sanitizeNonNegativeInt(raw.rewardXp, 0),
		badgeId = sanitizeNonEmptyString(raw.badgeId),
	}
end

local function cloneMissionDef(def: SecretMissionDef): SecretMissionDef
	return {
		id = def.id,
		title = def.title,
		hint = def.hint,
		description = def.description,
		triggerType = def.triggerType,
		npcId = def.npcId,
		nodeId = def.nodeId,
		requiredWeather = def.requiredWeather,
		requiredHourMin = def.requiredHourMin,
		requiredHourMax = def.requiredHourMax,
		clueId = def.clueId,
		requiredAffinity = def.requiredAffinity,
		recipeId = def.recipeId,
		rewardCoins = def.rewardCoins,
		rewardStars = def.rewardStars,
		rewardXp = def.rewardXp,
		badgeId = def.badgeId,
	}
end

local function loadMissionDefinitions(): ()
	local candidateDefs: { SecretMissionDef }? = nil
	local questsData = ServerStorage:FindFirstChild("QuestsData")
	local target: Instance? = nil
	if questsData ~= nil and questsData:IsA("Folder") then
		target = questsData:FindFirstChild("secret_missions_v7")
			or questsData:FindFirstChild("secret_missions_v5")
	elseif questsData ~= nil then
		target = questsData
	end

	local decoded = decodeDataInstance(target)
	if type(decoded) == "table" then
		local list = if type(decoded.missions) == "table" then decoded.missions else decoded
		local parsed: { SecretMissionDef } = {}
		local seen: { [string]: boolean } = {}
		for _, raw in ipairs(list) do
			local def = sanitizeMissionDef(raw)
			if def ~= nil and not seen[def.id] then
				seen[def.id] = true
				table.insert(parsed, def)
			end
		end
		if #parsed > 0 then
			candidateDefs = parsed
		end
	end

	local source = candidateDefs or DEFAULT_MISSIONS
	table.clear(missionDefs)
	table.clear(missionById)
	table.clear(clueMissionById)

	local clueCount = 0
	for _, rawDef in ipairs(source) do
		local def = cloneMissionDef(rawDef)
		table.insert(missionDefs, def)
		missionById[def.id] = def
		if def.triggerType == "clue_inspect" and clueCount < MAX_CLUE_ALLOWLIST then
			local clueKey = def.clueId or def.id
			if clueMissionById[clueKey] == nil then
				clueMissionById[clueKey] = def
				clueCount += 1
			end
		end
	end
	definitionsLoaded = true
end

local function ensureDefinitionsLoaded(): ()
	if not definitionsLoaded then
		loadMissionDefinitions()
	end
end

local function getCurrentWeatherId(): Types.WeatherId?
	local ws = getSiblingService("WeatherService", depsRef.weatherService)
	if ws == nil then
		return nil
	end
	local reader = if type(ws.getState) == "function"
		then ws.getState
		elseif type(ws.getWeatherState) == "function" then ws.getWeatherState
		else nil
	if reader == nil then
		return nil
	end
	local ok, state = pcall(reader)
	if not ok then
		return nil
	end
	if type(state) == "string" and VALID_WEATHER_IDS[state] then
		return state :: Types.WeatherId
	end
	if type(state) == "table" and type(state.id) == "string" and VALID_WEATHER_IDS[state.id] then
		return state.id :: Types.WeatherId
	end
	return nil
end

local function matchesWeather(required: Types.WeatherId?): boolean
	if required == nil then
		return true
	end
	local current = getCurrentWeatherId()
	if current == nil then
		return false
	end
	if required == "gerimis" then
		return current == "gerimis" or current == "hujan_ringan"
	end
	return current == required
end

local function getCurrentClockHour(): number?
	local sched = getSiblingService("SchoolScheduleService", depsRef.scheduleService)
	if sched == nil or type(sched.getState) ~= "function" then
		return nil
	end
	local ok, state = pcall(sched.getState)
	if ok and type(state) == "table" and isFiniteNumber(state.clockHour) then
		return state.clockHour
	end
	return nil
end

local function matchesTimeWindow(minHour: number?, maxHour: number?): boolean
	if minHour == nil and maxHour == nil then
		return true
	end
	local currentHour = getCurrentClockHour()
	if currentHour == nil then
		return false
	end
	if minHour ~= nil and maxHour ~= nil then
		if minHour <= maxHour then
			return currentHour >= minHour and currentHour <= maxHour
		end
		return currentHour >= minHour or currentHour <= maxHour
	end
	if minHour ~= nil then
		return currentHour >= minHour
	end
	return currentHour <= (maxHour :: number)
end

local function readStoredMissions(userId: number): { [string]: any }
	local dp = getSiblingService("DataPersistenceService", depsRef.dataPersistence)
	if dp == nil then
		return {}
	end
	local getter = if type(dp.getProfileV2) == "function" then dp.getProfileV2 else nil
	if getter == nil then
		return {}
	end
	local ok, profile = pcall(getter, userId)
	if ok and type(profile) == "table" and type(profile.secretMissions) == "table" then
		return profile.secretMissions
	end
	return {}
end

local function checkClueProximity(player: Player, clueId: string): boolean
	local part = cluePartsById[clueId]
	if part == nil or part.Parent == nil then
		return false
	end
	local character = player.Character
	if character == nil then
		return false
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	return (root.Position - part.Position).Magnitude <= CLUE_PROXIMITY_STUDS
end

local function clearClueProps(): ()
	for _, conn in ipairs(promptConns) do
		conn:Disconnect()
	end
	table.clear(promptConns)
	table.clear(cluePartsById)
	if clueFolder ~= nil then
		clueFolder:Destroy()
		clueFolder = nil
	end
end

local function spawnClueProps(): ()
	clearClueProps()
	local parent: Instance = depsRef.clueParent or Workspace
	local waypointGraph = getSiblingService("VillageWaypointGraph", nil)
	if waypointGraph == nil or type(waypointGraph.getPosition) ~= "function" then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = CLUE_FOLDER_NAME
	folder.Parent = parent
	clueFolder = folder

	local spawnedCount = 0
	for _, def in ipairs(missionDefs) do
		if spawnedCount >= MAX_CLUE_PARTS then
			break
		end
		if def.triggerType ~= "clue_inspect" or def.nodeId == nil then
			continue
		end
		local ok, pos = pcall(waypointGraph.getPosition, def.nodeId)
		if not ok or typeof(pos) ~= "Vector3" then
			continue
		end

		local clueId = def.clueId or def.id
		local marker = Instance.new("Part")
		marker.Name = clueId
		marker.Size = CLUE_MARKER_SIZE
		marker.Position = pos + Vector3.new(0, CLUE_HEIGHT_OFFSET, 0)
		marker.Anchored = true
		marker.CanCollide = false
		marker.CanQuery = false
		marker.CastShadow = false
		marker.Material = Enum.Material.SmoothPlastic
		marker.Color = CLUE_MARKER_COLOR
		marker.Transparency = 0.25
		marker:SetAttribute("ClueId", clueId)
		marker:SetAttribute("MissionId", def.id)
		CollectionService:AddTag(marker, CLUE_TAG)

		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Periksa"
		prompt.ObjectText = "Petunjuk Rahasia"
		prompt.MaxActivationDistance = CLUE_PROMPT_DISTANCE_STUDS
		prompt.HoldDuration = 0.2
		prompt.RequiresLineOfSight = false
		prompt.Parent = marker

		table.insert(
			promptConns,
			prompt.Triggered:Connect(function(triggerPlayer: Player)
				SecretMissionService.inspectClue(triggerPlayer, clueId)
			end)
		)

		marker.Parent = folder
		cluePartsById[clueId] = marker
		spawnedCount += 1
	end
end

local function unlockV7Milestone(userId: number): (boolean, boolean)
	local badgeAwarded = false
	local titleUnlocked = false
	local report = getSiblingService("ReportService", depsRef.reportService)
	if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
		local ok, awarded = pcall(report.recordSchoolActivityBadge, userId, V7_BADGE_ID)
		if ok then
			badgeAwarded = awarded == true
		end
	end
	local progression = getSiblingService("ProgressionService", depsRef.progressionService)
	if progression ~= nil and type(progression.unlockTitle) == "function" then
		local ok, unlocked = pcall(progression.unlockTitle, userId, V7_TITLE_ID)
		if ok then
			titleUnlocked = unlocked == true
		end
	end
	return badgeAwarded, titleUnlocked
end

local function claimMissionForUserId(
	userId: number,
	player: Player?,
	def: SecretMissionDef
): TriggerResult
	if inFlightUsers[userId] then
		return {
			ok = false,
			reason = "busy",
			missionId = def.id,
			message = "Sedang memproses misi rahasia. Coba sesaat lagi.",
		}
	end
	inFlightUsers[userId] = true

	local dp = getSiblingService("DataPersistenceService", depsRef.dataPersistence)
	if dp == nil or type(dp.updateProfileV3) ~= "function" then
		inFlightUsers[userId] = nil
		return {
			ok = false,
			reason = "persistence_unavailable",
			missionId = def.id,
			message = "Penyimpanan profil belum tersedia.",
		}
	end

	local now = os.time()
	local alreadyClaimed = false
	local claimedCount = 0

	-- Set status "claimed" BEFORE rewarding to guarantee idempotency across retries.
	local callOk, saveOk = pcall(
		dp.updateProfileV3,
		userId,
		function(profile: Types.ProfileV3): Types.ProfileV3
			alreadyClaimed = false
			claimedCount = 0
			if type(profile.secretMissions) ~= "table" then
				profile.secretMissions = {}
			end
			local existing = profile.secretMissions[def.id]
			if existing ~= nil and existing.status == "claimed" then
				alreadyClaimed = true
				return profile
			end
			local discoveredAt = if existing ~= nil and existing.discoveredAt ~= nil
				then existing.discoveredAt
				else now
			profile.secretMissions[def.id] = {
				status = "claimed",
				progress = 1,
				discoveredAt = discoveredAt,
				completedAt = now,
			}
			local count = 0
			for _, state in pairs(profile.secretMissions) do
				if type(state) == "table" and state.status == "claimed" then
					count += 1
				end
			end
			claimedCount = count
			return profile
		end
	)

	if not callOk or saveOk ~= true then
		inFlightUsers[userId] = nil
		return {
			ok = false,
			reason = "save_failed",
			missionId = def.id,
			message = "Gagal menyimpan progres misi rahasia.",
		}
	end

	if alreadyClaimed then
		inFlightUsers[userId] = nil
		return {
			ok = true,
			reason = "already_claimed",
			missionId = def.id,
			alreadyClaimed = true,
			message = "Misi rahasia ini sudah pernah kamu selesaikan.",
		}
	end

	local economy = getSiblingService("EconomyService", depsRef.economyService)
	if
		economy ~= nil
		and type(economy.awardActivity) == "function"
		and (def.rewardCoins > 0 or def.rewardStars > 0)
	then
		pcall(
			economy.awardActivity,
			userId,
			"secret_" .. def.id,
			def.rewardCoins,
			def.rewardStars,
			0
		)
	end

	local progression = getSiblingService("ProgressionService", depsRef.progressionService)
	if progression ~= nil and type(progression.addXp) == "function" and def.rewardXp > 0 then
		pcall(progression.addXp, userId, def.rewardXp, "secret_" .. def.id)
	end

	local report = getSiblingService("ReportService", depsRef.reportService)
	if
		def.badgeId ~= nil
		and report ~= nil
		and type(report.recordSchoolActivityBadge) == "function"
	then
		pcall(report.recordSchoolActivityBadge, userId, def.badgeId)
	end

	local milestoneUnlocked = claimedCount >= MILESTONE_CLAIM_COUNT
		or def.id == FINALE_MISSION_ID
		or claimedCount >= #missionDefs
	local awardedBadgeId: string? = def.badgeId
	local awardedTitle: string? = nil

	if milestoneUnlocked then
		awardedBadgeId = MILESTONE_BADGE_ID
		awardedTitle = MILESTONE_TITLE_LABEL
		if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
			pcall(report.recordSchoolActivityBadge, userId, MILESTONE_BADGE_ID)
		end
		if progression ~= nil and type(progression.unlockTitle) == "function" then
			pcall(progression.unlockTitle, userId, MILESTONE_TITLE_ID)
		end
	end

	if claimedCount >= V7_TOTAL_MISSIONS then
		local badge26, title26 = unlockV7Milestone(userId)
		if badge26 or title26 then
			milestoneUnlocked = true
		end
		if badge26 then
			awardedBadgeId = V7_BADGE_ID
		end
		if title26 then
			awardedTitle = V7_TITLE_LABEL
		end
	end

	inFlightUsers[userId] = nil

	local targetPlayer = player or Players:GetPlayerByUserId(userId)
	local evt = getSecretMissionEvent()
	if evt ~= nil and targetPlayer ~= nil and targetPlayer.Parent ~= nil then
		pcall(evt.FireClient, evt, targetPlayer, {
			id = def.id,
			status = "claimed",
			title = def.title,
			description = def.description,
			hint = def.hint,
			rewardCoins = def.rewardCoins,
			rewardStars = def.rewardStars,
			rewardXp = def.rewardXp,
			claimedCount = claimedCount,
			totalCount = #missionDefs,
			milestoneUnlocked = milestoneUnlocked,
			badgeId = awardedBadgeId,
			unlockedTitle = awardedTitle,
		})
	end

	return {
		ok = true,
		missionId = def.id,
		alreadyClaimed = false,
		rewardCoins = def.rewardCoins,
		rewardStars = def.rewardStars,
		rewardXp = def.rewardXp,
		milestoneUnlocked = milestoneUnlocked,
		badgeId = awardedBadgeId,
		title = awardedTitle,
		message = string.format('Misi rahasia "%s" selesai!', def.title),
	}
end

local function claimMissionAtomic(player: Player, def: SecretMissionDef): TriggerResult
	return claimMissionForUserId(player.UserId, player, def)
end

local function recordMatchingMissions(
	userId: number,
	predicate: (def: SecretMissionDef) -> boolean
): boolean
	ensureDefinitionsLoaded()
	if not isFiniteNumber(userId) or userId <= 0 then
		return false
	end
	local safeUserId = math.floor(userId)
	local stored = readStoredMissions(safeUserId)
	local progressed = false
	for _, def in ipairs(missionDefs) do
		if not predicate(def) then
			continue
		end
		local existing = stored[def.id]
		if type(existing) == "table" and existing.status == "claimed" then
			continue
		end
		if
			not matchesWeather(def.requiredWeather)
			or not matchesTimeWindow(def.requiredHourMin, def.requiredHourMax)
		then
			continue
		end
		local result = claimMissionForUserId(safeUserId, nil, def)
		if result.ok and result.alreadyClaimed ~= true then
			progressed = true
		end
	end
	return progressed
end

function SecretMissionService.start(deps: ServiceDeps?): ()
	if deps ~= nil then
		depsRef = deps
		table.clear(serviceCache)
	end
	if started then
		return
	end
	started = true

	loadMissionDefinitions()
	spawnClueProps()

	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			local userId = player.UserId
			inFlightUsers[userId] = nil
			clueCooldowns[userId] = nil
		end)
	end
end

function SecretMissionService.getMissionCount(): number
	ensureDefinitionsLoaded()
	return #missionDefs
end

function SecretMissionService.getClientMissions(userId: number): ClientMissionsPayload
	ensureDefinitionsLoaded()
	local totalCount = #missionDefs
	if not isFiniteNumber(userId) or userId <= 0 then
		return {
			missions = {},
			undiscoveredCount = totalCount,
			totalCount = totalCount,
		}
	end

	local stored = readStoredMissions(math.floor(userId))
	local visible: { ClientMissionEntry } = {}

	-- Anti-spoiler: omit undiscovered entries and never expose their title/description/hint.
	for _, def in ipairs(missionDefs) do
		local entry = stored[def.id]
		if type(entry) == "table" and entry.status ~= nil and entry.status ~= "undiscovered" then
			table.insert(visible, {
				id = def.id,
				status = entry.status :: Types.SecretMissionStatus,
				progress = sanitizeNonNegativeInt(entry.progress, 0),
				target = 1,
				discoveredAt = if isFiniteNumber(entry.discoveredAt)
					then math.floor(entry.discoveredAt)
					else nil,
				completedAt = if isFiniteNumber(entry.completedAt)
					then math.floor(entry.completedAt)
					else nil,
				title = def.title,
				description = def.description,
				hint = def.hint,
			})
		end
	end

	return {
		missions = visible,
		undiscoveredCount = math.max(0, totalCount - #visible),
		totalCount = totalCount,
	}
end

function SecretMissionService.tryTriggerByDialog(
	player: Player,
	npcId: string,
	missionId: string
): TriggerResult
	ensureDefinitionsLoaded()
	if not isValidPlayer(player) then
		return {
			ok = false,
			reason = "invalid_player",
			message = "Pemain tidak valid.",
		}
	end
	local cleanNpcId = sanitizeNonEmptyString(npcId)
	local cleanMissionId = sanitizeNonEmptyString(missionId)
	if cleanNpcId == nil or cleanMissionId == nil then
		return {
			ok = false,
			reason = "invalid_args",
			message = "Parameter dialog misi tidak valid.",
		}
	end

	local def = missionById[cleanMissionId]
	if def == nil then
		return {
			ok = false,
			reason = "mission_not_found",
			message = "Misi rahasia tidak ditemukan.",
		}
	end
	if
		def.triggerType == "clue_inspect"
		or def.triggerType == "newspaper_clue"
		or def.triggerType == "affinity_talk"
		or def.triggerType == "cook_gift"
	then
		return {
			ok = false,
			reason = "wrong_trigger_type",
			missionId = def.id,
			message = "Misi ini memiliki syarat penemuan khusus.",
		}
	end
	if def.npcId ~= nil and def.npcId ~= cleanNpcId then
		return {
			ok = false,
			reason = "wrong_npc",
			missionId = def.id,
			message = "NPC ini tidak terkait dengan misi tersebut.",
		}
	end
	if not matchesWeather(def.requiredWeather) then
		return {
			ok = false,
			reason = "weather_mismatch",
			missionId = def.id,
			message = "Cuaca saat ini belum cocok untuk misi rahasia ini.",
		}
	end
	if not matchesTimeWindow(def.requiredHourMin, def.requiredHourMax) then
		return {
			ok = false,
			reason = "time_mismatch",
			missionId = def.id,
			message = "Waktu saat ini belum tepat untuk misi rahasia ini.",
		}
	end

	return claimMissionAtomic(player, def)
end

function SecretMissionService.inspectClue(player: Player, clueId: string): TriggerResult
	ensureDefinitionsLoaded()
	if not isValidPlayer(player) then
		return {
			ok = false,
			reason = "invalid_player",
			message = "Pemain tidak valid.",
		}
	end
	local cleanClueId = sanitizeNonEmptyString(clueId)
	if cleanClueId == nil then
		return {
			ok = false,
			reason = "invalid_clue",
			message = "Petunjuk tidak valid.",
		}
	end

	local userId = player.UserId
	local nowClock = os.clock()
	local lastAt = clueCooldowns[userId]
	if lastAt ~= nil and (nowClock - lastAt) < CLUE_COOLDOWN_SEC then
		return {
			ok = false,
			reason = "cooldown",
			message = "Tunggu sebentar sebelum memeriksa petunjuk lagi.",
		}
	end
	clueCooldowns[userId] = nowClock

	local def = clueMissionById[cleanClueId]
	if def == nil then
		return {
			ok = false,
			reason = "clue_not_allowed",
			message = "Petunjuk ini tidak dikenal.",
		}
	end
	if not checkClueProximity(player, cleanClueId) then
		return {
			ok = false,
			reason = "too_far",
			missionId = def.id,
			message = "Dekati petunjuk terlebih dahulu untuk memeriksanya.",
		}
	end
	if not matchesWeather(def.requiredWeather) then
		return {
			ok = false,
			reason = "weather_mismatch",
			missionId = def.id,
			message = "Cuaca saat ini belum cocok untuk petunjuk ini.",
		}
	end
	if not matchesTimeWindow(def.requiredHourMin, def.requiredHourMax) then
		return {
			ok = false,
			reason = "time_mismatch",
			missionId = def.id,
			message = "Waktu saat ini belum tepat untuk petunjuk ini.",
		}
	end

	return claimMissionAtomic(player, def)
end

function SecretMissionService.recordClue(userId: number, clueId: string): boolean
	local cleanClueId = sanitizeNonEmptyString(clueId)
	if cleanClueId == nil then
		return false
	end
	return recordMatchingMissions(userId, function(def: SecretMissionDef): boolean
		return (def.triggerType == "clue_inspect" or def.triggerType == "newspaper_clue")
			and (def.clueId or def.id) == cleanClueId
	end)
end

function SecretMissionService.recordAffinityTalk(
	userId: number,
	npcId: string,
	affinity: number
): boolean
	local cleanNpcId = sanitizeNonEmptyString(npcId)
	if cleanNpcId == nil or not isFiniteNumber(affinity) then
		return false
	end
	return recordMatchingMissions(userId, function(def: SecretMissionDef): boolean
		return def.triggerType == "affinity_talk"
			and def.npcId == cleanNpcId
			and affinity >= (def.requiredAffinity or 0)
	end)
end

function SecretMissionService.recordCookGift(userId: number, npcId: string): boolean
	local cleanNpcId = sanitizeNonEmptyString(npcId)
	if cleanNpcId == nil then
		return false
	end
	return recordMatchingMissions(userId, function(def: SecretMissionDef): boolean
		return def.triggerType == "cook_gift" and def.npcId == cleanNpcId
	end)
end

function SecretMissionService.syncV7Progress(userId: number): V7ProgressSummary
	ensureDefinitionsLoaded()
	local total = #missionDefs
	if not isFiniteNumber(userId) or userId <= 0 then
		return {
			total = total,
			discovered = 0,
			claimed = 0,
			unlocked26Badge = false,
			unlocked26Title = false,
		}
	end

	local safeUserId = math.floor(userId)
	local stored = readStoredMissions(safeUserId)
	local discovered = 0
	local claimed = 0

	for _, def in ipairs(missionDefs) do
		local entry = stored[def.id]
		if type(entry) == "table" and entry.status ~= nil and entry.status ~= "undiscovered" then
			discovered += 1
			if entry.status == "claimed" then
				claimed += 1
			end
		end
	end

	local unlocked26Badge = false
	local unlocked26Title = false
	if claimed >= V7_TOTAL_MISSIONS then
		unlocked26Badge, unlocked26Title = unlockV7Milestone(safeUserId)
	end

	return {
		total = total,
		discovered = discovered,
		claimed = claimed,
		unlocked26Badge = unlocked26Badge,
		unlocked26Title = unlocked26Title,
	}
end

function SecretMissionService.stop(): ()
	started = false
	if removingConn ~= nil then
		removingConn:Disconnect()
		removingConn = nil
	end
	clearClueProps()
	table.clear(inFlightUsers)
	table.clear(clueCooldowns)
	table.clear(serviceCache)
	depsRef = {}
end

return SecretMissionService
