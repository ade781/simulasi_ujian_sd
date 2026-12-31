--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type DeliveryServiceDeps = {
	remotes: any?,
	mapRoot: Instance?,
	dataPersistenceService: any?,
	economyService: any?,
	progressionService: any?,
	questService: any?,
	clubService: any?,
	reportService: any?,
	villageWaypointGraph: any?,
}

export type DeliveryTemplate = {
	id: string,
	category: string?,
	itemLabel: string,
	description: string?,
	pickupNode: string,
	dropoffNode: string,
	recipientName: string,
	recipientNpcId: string?,
}

export type DeliveryJobPayload = {
	activeJob: Types.DeliveryJob?,
	offeredJob: Types.DeliveryJob?,
	completedCount: number,
	combo: number,
	cooldownRemainingSec: number,
}

type ActiveDeliveryRecord = {
	job: Types.DeliveryJob,
	acceptedAtClock: number,
	acceptedAtUnix: number,
	templateId: string,
}

type OfferedDeliveryRecord = {
	job: Types.DeliveryJob,
	templateId: string,
}

local DELIVERY_CONFIG = Config.DELIVERY_CONFIG
local JOB_COOLDOWN_SEC = math.max(0, DELIVERY_CONFIG.jobCooldownSec)
local BASE_REWARD_COINS = math.max(0, DELIVERY_CONFIG.baseRewardCoins)
local BASE_REWARD_XP = math.max(0, DELIVERY_CONFIG.baseRewardXp)
local COMBO_BONUS_CAP = math.max(0, DELIVERY_CONFIG.comboBonusCap)
local MAX_COMBO = math.max(1, DELIVERY_CONFIG.maxCombo)
local MIN_TRAVEL_SPEED_MPS = math.max(1.0, DELIVERY_CONFIG.minTravelSpeedMps)
local STUDS_PER_METER = Config.STUDS_PER_METER

local MAX_DROPOFF_DISTANCE_M = 16.0
local MAX_DISTANCE_BONUS = 15
local DISTANCE_BONUS_METERS_PER_COIN = 12
local COMBO_STEP_COINS = 3
local COMBO_RESET_WINDOW_SEC = 300
local JOB_EXPIRE_SEC = 300
local MAX_ID_LENGTH = 48
local CLUB_POINTS_PER_DELIVERY = 8
local BADGE_KURIR_ID = "kurir_teladan"
local TITLE_KURIR_ID = "kurir_cimpon"
local KURIR_UNLOCK_COUNT = 3
local DATA_FOLDER_NAME = "EconomyV6Data"
local DATA_ITEM_NAME = "v6_economy_data"

-- Embedded fallback (8 routes covering verified VillageWaypointGraph nodes).
local FALLBACK_TEMPLATES: { DeliveryTemplate } = table.freeze({
	table.freeze({
		id = "del_01",
		category = "bekal",
		itemLabel = "Bekal Nasi Pecel Pagi",
		description = "Antarkan bekal nasi pecel dari kantin ke teras tengah.",
		pickupNode = "kantin",
		dropoffNode = "teras_tengah",
		recipientName = "Pak Darmawan",
		recipientNpcId = "kepala_sekolah",
	}),
	table.freeze({
		id = "del_02",
		category = "bekal",
		itemLabel = "Rantang Mie Lethek Hangat",
		description = "Kirimkan rantang mie lethek dari Warung Merapi 2 ke Gang 3 selatan.",
		pickupNode = "j2_merapi_front",
		dropoffNode = "g3_south_end",
		recipientName = "Pak Slamet",
		recipientNpcId = "mandor_proyek",
	}),
	table.freeze({
		id = "del_03",
		category = "hasil_kebun",
		itemLabel = "Keranjang Kangkung & Bayam",
		description = "Bawakan sayur segar dari Gang 4 ke kantin SDN Cimpon.",
		pickupNode = "g4_east_end",
		dropoffNode = "kantin",
		recipientName = "Bu Sari",
		recipientNpcId = "ibu_kantin",
	}),
	table.freeze({
		id = "del_04",
		category = "buku",
		itemLabel = "Paket Buku Cerita Anak",
		description = "Antarkan buku cerita dari gerbang sekolah ke perpustakaan.",
		pickupNode = "gerbang",
		dropoffNode = "perpus_depan",
		recipientName = "Bu Lestari",
		recipientNpcId = "petugas_perpus",
	}),
	table.freeze({
		id = "del_05",
		category = "surat",
		itemLabel = "Surat Undangan Kerja Bakti",
		description = "Sampaikan surat gotong royong dari gerbang ke Masjid Darussalam.",
		pickupNode = "sd_gate_road",
		dropoffNode = "masjid_gate_out",
		recipientName = "H. Ahmad",
		recipientNpcId = "penjaga_masjid",
	}),
	table.freeze({
		id = "del_06",
		category = "parcel",
		itemLabel = "Paket Umpan & Senar Pancing",
		description = "Antarkan titipan perlengkapan kolam ke Nana Pancing.",
		pickupNode = "j2_putra_front",
		dropoffNode = "j2_nana_front",
		recipientName = "Pak Nana",
		recipientNpcId = "pemilik_nana_pancing",
	}),
	table.freeze({
		id = "del_07",
		category = "bekal",
		itemLabel = "Kotak Geplak Bantul",
		description = "Bawakan geplak manis dari Gang 3 selatan ke Rumah Messi.",
		pickupNode = "g3_south_end",
		dropoffNode = "j2_rumah_messi",
		recipientName = "Bu Maya",
		recipientNpcId = "bu_maya",
	}),
	table.freeze({
		id = "del_08",
		category = "hasil_kebun",
		itemLabel = "Ikat Cabai Rawit & Tomat",
		description = "Antarkan hasil kebun segar ke Warung Mie Ayam Merapi 2.",
		pickupNode = "g3_mid_tengah",
		dropoffNode = "j2_merapi_front",
		recipientName = "Bu Ratih",
		recipientNpcId = "bu_ratih",
	}),
}) :: { DeliveryTemplate }

-- Extra Batch v7 routes covering the 5 new Dusun Cimpon families.
local BATCH_V7_EXTRA_TEMPLATES: { DeliveryTemplate } = table.freeze({
	table.freeze({
		id = "del_v7_01",
		category = "bekal",
		itemLabel = "Rantang Makan Siang Sawah",
		description = "Antarkan bekal makan siang dari kantin ke gubuk sawah untuk Pak Kartono.",
		pickupNode = "kantin",
		dropoffNode = "sawah_gubuk",
		recipientName = "Pak Kartono",
		recipientNpcId = "petani_senior",
	}),
	table.freeze({
		id = "del_v7_02",
		category = "surat",
		itemLabel = "Map Laporan Kerja Bakti",
		description = "Kirimkan map laporan kerja bakti dari gerbang sekolah ke balai dusun.",
		pickupNode = "sd_gate_road",
		dropoffNode = "balai_dusun_depan",
		recipientName = "Pak Gunawan",
		recipientNpcId = "kades_gunawan",
	}),
	table.freeze({
		id = "del_v7_03",
		category = "parcel",
		itemLabel = "Tas Bola Voli & Peluit",
		description = "Bawakan tas bola voli dari lapangan tengah ke gerbang taman bermain.",
		pickupNode = "lapangan_tengah",
		dropoffNode = "taman_gerbang",
		recipientName = "Kak Danu",
		recipientNpcId = "pelatih_voli",
	}),
	table.freeze({
		id = "del_v7_04",
		category = "buku",
		itemLabel = "Paket Buku Tulis Koperasi",
		description = "Antarkan paket buku tulis dari Gang 4 menuju jalan koperasi sekolah.",
		pickupNode = "g4_east_end",
		dropoffNode = "jalan_koperasi",
		recipientName = "Bu Yanti",
		recipientNpcId = "penjaga_koperasi",
	}),
	table.freeze({
		id = "del_v7_05",
		category = "surat",
		itemLabel = "Poster Pengumuman Dusun",
		description = "Antarkan poster informasi dari papan turnamen ke papan balai dusun.",
		pickupNode = "papan_turnamen",
		dropoffNode = "balai_dusun_papan",
		recipientName = "Mas Raka",
		recipientNpcId = "wartawan_raka",
	}),
}) :: { DeliveryTemplate }

local started = false
local removingConn: RBXScriptConnection? = nil
local depsRef: DeliveryServiceDeps = {}
local serviceCache: { [string]: any } = {}
local baseTemplates: { DeliveryTemplate } = {}
local extraTemplates: { DeliveryTemplate } = {}
local templatesPool: { DeliveryTemplate } = {}
local templatesById: { [string]: DeliveryTemplate } = {}
local activeJobs: { [number]: ActiveDeliveryRecord } = {}
local offeredJobs: { [number]: OfferedDeliveryRecord } = {}
local lastTemplateByUser: { [number]: string } = {}
local cooldownUntilClock: { [number]: number } = {}
local inFlightUsers: { [number]: boolean } = {}
local jobSeq = 0
local rng = Random.new()

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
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

local function trimString(value: any): string?
	if type(value) ~= "string" then
		return nil
	end
	local trimmed = string.gsub(value, "^%s*(.-)%s*$", "%1")
	if #trimmed == 0 then
		return nil
	end
	return trimmed
end

local function resolveService(name: string, depOverride: any?): any?
	if type(depOverride) == "table" then
		return depOverride
	end
	local cached = serviceCache[name]
	if cached ~= nil then
		return cached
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
	return nil
end

local function getDataPersistence(): any?
	return resolveService("DataPersistenceService", depsRef.dataPersistenceService)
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

local function getClub(): any?
	return resolveService("ClubService", depsRef.clubService)
end

local function getReport(): any?
	return resolveService("ReportService", depsRef.reportService)
end

local function getWaypointGraph(): any?
	return resolveService("VillageWaypointGraph", depsRef.villageWaypointGraph)
end

local function getDeliveryUpdatedRemote(): any?
	if type(depsRef.remotes) == "table" and depsRef.remotes.DeliveryUpdated ~= nil then
		return depsRef.remotes.DeliveryUpdated
	end
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	if folder ~= nil then
		return folder:FindFirstChild("DeliveryUpdated")
	end
	return nil
end

local function getNodePosM(nodeId: string): Vector3?
	local graph = getWaypointGraph()
	if graph == nil then
		return nil
	end
	if type(graph.NODES_M) == "table" then
		local posM = graph.NODES_M[nodeId]
		if typeof(posM) == "Vector3" then
			return posM
		end
	end
	if type(graph.NODES) == "table" then
		local posStuds = graph.NODES[nodeId]
		if typeof(posStuds) == "Vector3" and STUDS_PER_METER > 0 then
			return posStuds / STUDS_PER_METER
		end
	end
	return nil
end

local function hasGraphNode(nodeId: string): boolean
	local graph = getWaypointGraph()
	if graph == nil then
		return true
	end
	if type(graph.hasNode) == "function" then
		local ok, exists = pcall(graph.hasNode, nodeId)
		if ok then
			return exists == true
		end
	end
	return getNodePosM(nodeId) ~= nil
end

local function computeDistanceM(pickupNode: string, dropoffNode: string): number
	local fromPos = getNodePosM(pickupNode)
	local toPos = getNodePosM(dropoffNode)
	if fromPos == nil or toPos == nil then
		return 24.0
	end
	local dist = (toPos - fromPos).Magnitude
	if not isFiniteNumber(dist) or dist < 1.0 then
		return 1.0
	end
	return math.floor(dist * 10 + 0.5) / 10
end

local function computeMinTravelSec(distanceM: number): number
	return math.max(0.5, distanceM / MIN_TRAVEL_SPEED_MPS)
end

local function computeDistanceBonus(distanceM: number): number
	local bonus = math.floor(distanceM / DISTANCE_BONUS_METERS_PER_COIN)
	return math.clamp(bonus, 0, MAX_DISTANCE_BONUS)
end

local function computeComboBonus(combo: number): number
	if combo <= 1 then
		return 0
	end
	return math.min(COMBO_BONUS_CAP, (combo - 1) * COMBO_STEP_COINS)
end

local function sanitizeTemplate(raw: any): DeliveryTemplate?
	if type(raw) ~= "table" then
		return nil
	end
	local id = trimString(raw.id)
	local itemLabel = trimString(raw.itemLabel)
	local pickupNode = trimString(raw.pickupNode)
	local dropoffNode = trimString(raw.dropoffNode)
	local recipientName = trimString(raw.recipientName)
	if
		id == nil
		or #id > MAX_ID_LENGTH
		or itemLabel == nil
		or pickupNode == nil
		or dropoffNode == nil
		or recipientName == nil
		or pickupNode == dropoffNode
	then
		return nil
	end
	if not hasGraphNode(pickupNode) or not hasGraphNode(dropoffNode) then
		return nil
	end
	return {
		id = id,
		category = trimString(raw.category),
		itemLabel = itemLabel,
		description = trimString(raw.description),
		pickupNode = pickupNode,
		dropoffNode = dropoffNode,
		recipientName = recipientName,
		recipientNpcId = trimString(raw.recipientNpcId),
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

local function rebuildTemplatePool(): ()
	local pool: { DeliveryTemplate } = {}
	local byId: { [string]: DeliveryTemplate } = {}
	local function addOrReplace(tpl: DeliveryTemplate): ()
		local existing = byId[tpl.id]
		if existing ~= nil then
			for i, item in ipairs(pool) do
				if item.id == tpl.id then
					pool[i] = tpl
					break
				end
			end
		else
			table.insert(pool, tpl)
		end
		byId[tpl.id] = tpl
	end
	for _, tpl in ipairs(baseTemplates) do
		addOrReplace(tpl)
	end
	for _, tpl in ipairs(extraTemplates) do
		addOrReplace(tpl)
	end
	templatesPool = pool
	templatesById = byId
end

local function loadBaseTemplates(): ()
	local loaded: { DeliveryTemplate } = {}
	local container = ServerStorage:FindFirstChild(DATA_FOLDER_NAME)
	local target: Instance? = nil
	if container ~= nil then
		target = container:FindFirstChild(DATA_ITEM_NAME)
		if target == nil then
			target = container
		end
	end
	local decoded = decodeDataInstance(target)
	if type(decoded) == "table" and type(decoded.deliveryTemplates) == "table" then
		for _, rawTpl in ipairs(decoded.deliveryTemplates) do
			local tpl = sanitizeTemplate(rawTpl)
			if tpl ~= nil then
				table.insert(loaded, tpl)
			end
		end
	end
	if #loaded > 0 then
		baseTemplates = loaded
	else
		local fallbackCopy: { DeliveryTemplate } = {}
		for _, rawTpl in ipairs(FALLBACK_TEMPLATES) do
			local tpl = sanitizeTemplate(rawTpl)
			if tpl ~= nil then
				table.insert(fallbackCopy, tpl)
			end
		end
		baseTemplates = if #fallbackCopy > 0 then fallbackCopy else FALLBACK_TEMPLATES
	end
	rebuildTemplatePool()
end

local function ensurePoolInitialized(): ()
	if #templatesPool == 0 then
		loadBaseTemplates()
	end
end

local function ensureDeliveryTable(profile: Types.ProfileV4): any
	if type(profile.delivery) ~= "table" then
		profile.delivery = {
			completedCount = 0,
			combo = 0,
			lastCompletedAt = 0,
		}
	end
	local delivery = profile.delivery
	if not isFiniteNumber(delivery.completedCount) or delivery.completedCount < 0 then
		delivery.completedCount = 0
	else
		delivery.completedCount = math.floor(delivery.completedCount)
	end
	if not isFiniteNumber(delivery.combo) or delivery.combo < 0 then
		delivery.combo = 0
	else
		delivery.combo = math.clamp(math.floor(delivery.combo), 0, MAX_COMBO)
	end
	if not isFiniteNumber(delivery.lastCompletedAt) or delivery.lastCompletedAt < 0 then
		delivery.lastCompletedAt = 0
	else
		delivery.lastCompletedAt = math.floor(delivery.lastCompletedAt)
	end
	return delivery
end

local function readPersistedStats(userId: number): (number, number, number)
	local dataService = getDataPersistence()
	if dataService == nil or type(dataService.getProfileV2) ~= "function" then
		return 0, 0, 0
	end
	local ok, profile = pcall(dataService.getProfileV2, userId)
	if not ok or type(profile) ~= "table" or type(profile.delivery) ~= "table" then
		return 0, 0, 0
	end
	local delivery = profile.delivery
	local completedCount = if isFiniteNumber(delivery.completedCount)
			and delivery.completedCount > 0
		then math.floor(delivery.completedCount)
		else 0
	local combo = if isFiniteNumber(delivery.combo) and delivery.combo > 0
		then math.clamp(math.floor(delivery.combo), 0, MAX_COMBO)
		else 0
	local lastCompletedAt = if isFiniteNumber(delivery.lastCompletedAt)
			and delivery.lastCompletedAt > 0
		then math.floor(delivery.lastCompletedAt)
		else 0
	return completedCount, combo, lastCompletedAt
end

local function computeNextCombo(prevCombo: number, lastCompletedAt: number, nowUnix: number): number
	if lastCompletedAt > 0 and (nowUnix - lastCompletedAt) <= COMBO_RESET_WINDOW_SEC then
		return math.clamp(prevCombo + 1, 1, MAX_COMBO)
	end
	return 1
end

local function cloneJob(job: Types.DeliveryJob): Types.DeliveryJob
	return {
		jobId = job.jobId,
		itemLabel = job.itemLabel,
		pickupNode = job.pickupNode,
		dropoffNode = job.dropoffNode,
		recipientName = job.recipientName,
		distanceM = job.distanceM,
		rewardCoins = job.rewardCoins,
		rewardXp = job.rewardXp,
		acceptedAt = job.acceptedAt,
		expiresAt = job.expiresAt,
		minTravelSec = job.minTravelSec,
	}
end

local function getCooldownRemainingSec(userId: number): number
	local untilClock = cooldownUntilClock[userId]
	if untilClock == nil then
		return 0
	end
	local remaining = untilClock - os.clock()
	if remaining <= 0 then
		cooldownUntilClock[userId] = nil
		return 0
	end
	return math.ceil(remaining)
end

local function clearIfExpired(userId: number): boolean
	local active = activeJobs[userId]
	if active == nil then
		return false
	end
	local expiresAt = active.job.expiresAt
	if expiresAt ~= nil and os.time() > expiresAt then
		activeJobs[userId] = nil
		return true
	end
	return false
end

local function buildState(userId: number): Types.DeliveryState
	clearIfExpired(userId)
	local completedCount, combo = readPersistedStats(userId)
	local active = activeJobs[userId]
	return {
		activeJob = if active ~= nil then cloneJob(active.job) else nil,
		completedCount = completedCount,
		combo = combo,
		cooldownRemainingSec = getCooldownRemainingSec(userId),
	}
end

local function emitDeliveryUpdated(player: any, state: Types.DeliveryState): ()
	local remote = getDeliveryUpdatedRemote()
	if remote == nil then
		return
	end
	if type(remote.FireClient) == "function" then
		local ok, err = pcall(remote.FireClient, remote, player, state)
		if not ok then
			warn(string.format("[DeliveryService] DeliveryUpdated gagal: %s", tostring(err)))
		end
	elseif typeof(remote) == "Instance" and remote:IsA("RemoteEvent") then
		local ok, err = pcall(function()
			remote:FireClient(player, state)
		end)
		if not ok then
			warn(string.format("[DeliveryService] DeliveryUpdated gagal: %s", tostring(err)))
		end
	end
end

local function buildJobFromTemplate(
	tpl: DeliveryTemplate,
	userId: number,
	acceptedAtUnix: number?
): Types.DeliveryJob
	jobSeq += 1
	local distanceM = computeDistanceM(tpl.pickupNode, tpl.dropoffNode)
	local minTravelSec = computeMinTravelSec(distanceM)
	local _, prevCombo, lastCompletedAt = readPersistedStats(userId)
	local nowUnix = acceptedAtUnix or os.time()
	local projectedCombo = computeComboBonus(computeNextCombo(prevCombo, lastCompletedAt, nowUnix))
	local distanceBonus = computeDistanceBonus(distanceM)
	local rewardCoins = BASE_REWARD_COINS + projectedCombo + distanceBonus
	return {
		jobId = string.format("%s_%d", tpl.id, jobSeq),
		itemLabel = tpl.itemLabel,
		pickupNode = tpl.pickupNode,
		dropoffNode = tpl.dropoffNode,
		recipientName = tpl.recipientName,
		distanceM = distanceM,
		rewardCoins = rewardCoins,
		rewardXp = BASE_REWARD_XP,
		acceptedAt = acceptedAtUnix,
		expiresAt = if acceptedAtUnix ~= nil then acceptedAtUnix + JOB_EXPIRE_SEC else nil,
		minTravelSec = minTravelSec,
	}
end

local function rollOfferedJob(userId: number): OfferedDeliveryRecord?
	ensurePoolInitialized()
	local count = #templatesPool
	if count == 0 then
		return nil
	end
	local lastId = lastTemplateByUser[userId]
	local candidates: { DeliveryTemplate } = templatesPool
	if count > 1 and lastId ~= nil then
		local filtered: { DeliveryTemplate } = {}
		for _, tpl in ipairs(templatesPool) do
			if tpl.id ~= lastId then
				table.insert(filtered, tpl)
			end
		end
		if #filtered > 0 then
			candidates = filtered
		end
	end
	local chosen = candidates[rng:NextInteger(1, #candidates)]
	local job = buildJobFromTemplate(chosen, userId, nil)
	local record: OfferedDeliveryRecord = {
		job = job,
		templateId = chosen.id,
	}
	offeredJobs[userId] = record
	return record
end

local function getPlayerPositionM(player: any): Vector3?
	if player == nil then
		return nil
	end
	local character = player.Character
	if character == nil then
		return nil
	end
	local rootPart: any = nil
	if typeof(character) == "Instance" then
		rootPart = character:FindFirstChild("HumanoidRootPart")
		if rootPart == nil and character:IsA("Model") then
			rootPart = character.PrimaryPart
		end
	elseif type(character) == "table" then
		rootPart = character.HumanoidRootPart or character.PrimaryPart
	end
	if rootPart == nil then
		return nil
	end
	local posStuds = rootPart.Position
	if typeof(posStuds) ~= "Vector3" or STUDS_PER_METER <= 0 then
		return nil
	end
	local posM = posStuds / STUDS_PER_METER
	if
		not isFiniteNumber(posM.X)
		or not isFiniteNumber(posM.Y)
		or not isFiniteNumber(posM.Z)
	then
		return nil
	end
	return posM
end

local function withUserLock(userId: number, action: () -> (boolean, any)): (boolean, any)
	if inFlightUsers[userId] then
		return false,
			{
				ok = false,
				reason = "in_flight",
				message = "Aksi pengantaran sebelumnya sedang diproses.",
			}
	end
	inFlightUsers[userId] = true
	local callOk, okStatus, payload = pcall(action)
	inFlightUsers[userId] = nil
	if not callOk then
		warn(string.format("[DeliveryService] Error userId=%d: %s", userId, tostring(okStatus)))
		return false,
			{
				ok = false,
				reason = "internal_error",
				message = "Terjadi kesalahan pada layanan antar paket.",
			}
	end
	return okStatus, payload
end

local function notifyPostDeliveryHooks(
	userId: number,
	dropoffNode: string,
	rewardXp: number,
	newCompletedCount: number
): (boolean, boolean)
	local progression = getProgression()
	if progression ~= nil and type(progression.addXp) == "function" then
		local ok, err = pcall(
			progression.addXp,
			userId,
			rewardXp,
			"delivery_complete_" .. dropoffNode
		)
		if not ok then
			warn(string.format("[DeliveryService] addXp gagal: %s", tostring(err)))
		end
	end

	local quest = getQuest()
	if quest ~= nil and type(quest.recordEvent) == "function" then
		local ok, err = pcall(quest.recordEvent, userId, "delivery_complete", dropoffNode, 1)
		if not ok then
			warn(string.format("[DeliveryService] recordEvent gagal: %s", tostring(err)))
		end
	end

	local club = getClub()
	if club ~= nil and type(club.addPoints) == "function" then
		local ok, err = pcall(
			club.addPoints,
			userId,
			CLUB_POINTS_PER_DELIVERY,
			"delivery_complete"
		)
		if not ok then
			warn(string.format("[DeliveryService] addPoints gagal: %s", tostring(err)))
		end
	end

	local badgeAwarded = false
	local titleUnlocked = false
	if newCompletedCount >= KURIR_UNLOCK_COUNT then
		local report = getReport()
		if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
			local ok, awarded = pcall(report.recordSchoolActivityBadge, userId, BADGE_KURIR_ID)
			if ok then
				badgeAwarded = awarded == true
			else
				warn(string.format("[DeliveryService] recordBadge gagal: %s", tostring(awarded)))
			end
		end
		if progression ~= nil and type(progression.unlockTitle) == "function" then
			local ok, unlocked = pcall(progression.unlockTitle, userId, TITLE_KURIR_ID)
			if ok then
				titleUnlocked = unlocked == true
			else
				warn(string.format("[DeliveryService] unlockTitle gagal: %s", tostring(unlocked)))
			end
		end
	end

	return badgeAwarded, titleUnlocked
end

local DeliveryService = {}

function DeliveryService.start(deps: DeliveryServiceDeps?): ()
	if type(deps) == "table" then
		depsRef = deps
		table.clear(serviceCache)
	end
	if started then
		return
	end
	started = true
	loadBaseTemplates()
	DeliveryService.registerExtraTemplates(BATCH_V7_EXTRA_TEMPLATES)
	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			local userId = player.UserId
			activeJobs[userId] = nil
			offeredJobs[userId] = nil
			lastTemplateByUser[userId] = nil
			cooldownUntilClock[userId] = nil
			inFlightUsers[userId] = nil
		end)
	end
end

function DeliveryService.registerExtraTemplates(templates: { any }): number
	if type(templates) ~= "table" then
		return 0
	end
	local added = 0
	for _, rawTpl in ipairs(templates) do
		local tpl = sanitizeTemplate(rawTpl)
		if tpl ~= nil then
			local replaced = false
			for i, existing in ipairs(extraTemplates) do
				if existing.id == tpl.id then
					extraTemplates[i] = tpl
					replaced = true
					break
				end
			end
			if not replaced then
				table.insert(extraTemplates, tpl)
			end
			added += 1
		end
	end
	if added > 0 then
		if #baseTemplates == 0 then
			loadBaseTemplates()
		else
			rebuildTemplatePool()
		end
	end
	return added
end

function DeliveryService.getState(userId: number): Types.DeliveryState
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return {
			activeJob = nil,
			completedCount = 0,
			combo = 0,
			cooldownRemainingSec = 0,
		}
	end
	return buildState(safeUserId)
end

function DeliveryService.getJob(userId: number): DeliveryJobPayload
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return {
			activeJob = nil,
			offeredJob = nil,
			completedCount = 0,
			combo = 0,
			cooldownRemainingSec = 0,
		}
	end
	local state = buildState(safeUserId)
	local offeredJob: Types.DeliveryJob? = nil
	if state.activeJob == nil and state.cooldownRemainingSec == 0 then
		local existing = offeredJobs[safeUserId]
		if existing ~= nil then
			offeredJob = cloneJob(existing.job)
		else
			local rolled = rollOfferedJob(safeUserId)
			if rolled ~= nil then
				offeredJob = cloneJob(rolled.job)
			end
		end
	end
	return {
		activeJob = state.activeJob,
		offeredJob = offeredJob,
		completedCount = state.completedCount,
		combo = state.combo,
		cooldownRemainingSec = state.cooldownRemainingSec,
	}
end

function DeliveryService.accept(player: Player, jobId: string?): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end

	local cleanJobId: string? = nil
	if jobId ~= nil then
		cleanJobId = trimString(jobId)
		if cleanJobId == nil or #cleanJobId > MAX_ID_LENGTH then
			return false,
				{
					ok = false,
					reason = "invalid_job_id",
					message = "ID pekerjaan antar tidak valid.",
				}
		end
	end

	return withUserLock(userId, function(): (boolean, any)
		clearIfExpired(userId)
		if activeJobs[userId] ~= nil then
			return false,
				{
					ok = false,
					reason = "already_active",
					state = buildState(userId),
					message = "Selesaikan atau batalkan pengantaran aktif terlebih dahulu.",
				}
		end

		local cooldownLeft = getCooldownRemainingSec(userId)
		if cooldownLeft > 0 then
			return false,
				{
					ok = false,
					reason = "cooldown",
					cooldownRemainingSec = cooldownLeft,
					state = buildState(userId),
					message = string.format(
						"Tunggu %d detik sebelum menerima pengantaran baru.",
						cooldownLeft
					),
				}
		end

		ensurePoolInitialized()
		local chosenTemplate: DeliveryTemplate? = nil
		local offered = offeredJobs[userId]
		if cleanJobId ~= nil then
			if offered ~= nil and offered.job.jobId == cleanJobId then
				chosenTemplate = templatesById[offered.templateId]
			elseif templatesById[cleanJobId] ~= nil then
				chosenTemplate = templatesById[cleanJobId]
			else
				return false,
					{
						ok = false,
						reason = "unknown_job",
						message = "Pekerjaan antar tidak ditemukan atau sudah berganti.",
					}
			end
		else
			if offered ~= nil then
				chosenTemplate = templatesById[offered.templateId]
			else
				local rolled = rollOfferedJob(userId)
				if rolled ~= nil then
					chosenTemplate = templatesById[rolled.templateId]
				end
			end
		end

		if chosenTemplate == nil then
			return false,
				{
					ok = false,
					reason = "no_templates",
					message = "Rute pengantaran belum tersedia saat ini.",
				}
		end

		local nowUnix = os.time()
		local nowClock = os.clock()
		local job = buildJobFromTemplate(chosenTemplate, userId, nowUnix)
		activeJobs[userId] = {
			job = job,
			acceptedAtClock = nowClock,
			acceptedAtUnix = nowUnix,
			templateId = chosenTemplate.id,
		}
		offeredJobs[userId] = nil
		lastTemplateByUser[userId] = chosenTemplate.id

		local state = buildState(userId)
		emitDeliveryUpdated(player, state)

		return true,
			{
				ok = true,
				job = cloneJob(job),
				state = state,
				message = string.format(
					"Ambil %s di %s, antar ke %s (%s)!",
					job.itemLabel,
					job.pickupNode,
					job.dropoffNode,
					job.recipientName
				),
			}
	end)
end

function DeliveryService.complete(player: Player): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end

	return withUserLock(userId, function(): (boolean, any)
		local expired = clearIfExpired(userId)
		local active = activeJobs[userId]
		if active == nil then
			local state = buildState(userId)
			if expired then
				emitDeliveryUpdated(player, state)
			end
			return false,
				{
					ok = false,
					reason = if expired then "job_expired" else "no_active_job",
					state = state,
					message = if expired
						then "Waktu pengantaran habis. Ambil pesanan baru."
						else "Belum ada pengantaran aktif.",
				}
		end

		local elapsedSec = os.clock() - active.acceptedAtClock
		local minTravelSec = active.job.minTravelSec
		if elapsedSec < minTravelSec then
			local waitSec = math.ceil(minTravelSec - elapsedSec)
			return false,
				{
					ok = false,
					reason = "too_fast",
					remainingSec = waitSec,
					minTravelSec = minTravelSec,
					message = string.format(
						"Perjalanan terlalu cepat! Tunggu minimal %d detik lagi.",
						waitSec
					),
				}
		end

		-- Fail closed when character or dropoff node position is missing.
		local playerPosM = getPlayerPositionM(player)
		if playerPosM == nil then
			return false,
				{
					ok = false,
					reason = "no_character",
					message = "Karakter tidak ditemukan. Tidak dapat memverifikasi lokasi.",
				}
		end
		local dropoffPosM = getNodePosM(active.job.dropoffNode)
		if dropoffPosM == nil then
			return false,
				{
					ok = false,
					reason = "invalid_dropoff",
					message = "Lokasi tujuan pengantaran tidak valid.",
				}
		end
		local distToDropoffM = (playerPosM - dropoffPosM).Magnitude
		if not isFiniteNumber(distToDropoffM) or distToDropoffM > MAX_DROPOFF_DISTANCE_M then
			return false,
				{
					ok = false,
					reason = "too_far",
					distanceM = math.floor(distToDropoffM * 10 + 0.5) / 10,
					maxDistanceM = MAX_DROPOFF_DISTANCE_M,
					message = string.format(
						"Masih terlalu jauh dari %s (%.1f m, maks %.0f m).",
						active.job.recipientName,
						distToDropoffM,
						MAX_DROPOFF_DISTANCE_M
					),
				}
		end

		-- Atomically clear activeJobs BEFORE granting any reward (anti-double-claim).
		local job = active.job
		local prevCooldown = cooldownUntilClock[userId]
		activeJobs[userId] = nil
		cooldownUntilClock[userId] = os.clock() + JOB_COOLDOWN_SEC

		local nowUnix = os.time()
		local newCompletedCount = 1
		local newCombo = 1
		local dataService = getDataPersistence()
		if dataService ~= nil and type(dataService.updateProfileV4) == "function" then
			local callOk, savedOk = pcall(
				dataService.updateProfileV4,
				userId,
				function(profile: Types.ProfileV4): Types.ProfileV4
					local delivery = ensureDeliveryTable(profile)
					newCombo = computeNextCombo(delivery.combo, delivery.lastCompletedAt, nowUnix)
					newCompletedCount = delivery.completedCount + 1
					delivery.completedCount = newCompletedCount
					delivery.combo = newCombo
					delivery.lastCompletedAt = nowUnix
					return profile
				end
			)
			if not callOk or savedOk ~= true then
				activeJobs[userId] = active
				cooldownUntilClock[userId] = prevCooldown
				warn(
					string.format(
						"[DeliveryService] Gagal simpan profil userId=%d",
						userId
					)
				)
				return false,
					{
						ok = false,
						reason = "save_failed",
						message = "Gagal menyimpan progres pengantaran. Silakan coba lagi.",
					}
			end
		end

		local comboBonus = computeComboBonus(newCombo)
		local distanceBonus = computeDistanceBonus(job.distanceM)
		local rewardCoins = BASE_REWARD_COINS + comboBonus + distanceBonus
		local rewardXp = BASE_REWARD_XP

		local totalCoins: number? = nil
		local economy = getEconomy()
		if economy ~= nil and type(economy.awardActivity) == "function" then
			local ok, result = pcall(
				economy.awardActivity,
				userId,
				"delivery_complete",
				rewardCoins,
				0,
				nil
			)
			if ok and type(result) == "table" and result.ok then
				totalCoins = result.totalCoins
			else
				warn(
					string.format(
						"[DeliveryService] awardActivity gagal userId=%d: %s",
						userId,
						tostring(if ok then result and result.message else result)
					)
				)
			end
		end

		local badgeAwarded, titleUnlocked =
			notifyPostDeliveryHooks(userId, job.dropoffNode, rewardXp, newCompletedCount)

		local state = buildState(userId)
		state.completedCount = math.max(state.completedCount, newCompletedCount)
		state.combo = newCombo
		emitDeliveryUpdated(player, state)

		return true,
			{
				ok = true,
				job = cloneJob(job),
				rewardCoins = rewardCoins,
				rewardXp = rewardXp,
				comboBonus = comboBonus,
				distanceBonus = distanceBonus,
				totalCoins = totalCoins,
				completedCount = state.completedCount,
				combo = newCombo,
				badgeAwarded = badgeAwarded,
				titleUnlocked = titleUnlocked,
				state = state,
				message = string.format(
					"Paket untuk %s terkirim! +%d Koin, +%d XP (Combo x%d).",
					job.recipientName,
					rewardCoins,
					rewardXp,
					newCombo
				),
			}
	end)
end

function DeliveryService.cancel(player: Player): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end

	return withUserLock(userId, function(): (boolean, any)
		clearIfExpired(userId)
		if activeJobs[userId] == nil then
			return false,
				{
					ok = false,
					reason = "no_active_job",
					state = buildState(userId),
					message = "Tidak ada pengantaran aktif untuk dibatalkan.",
				}
		end

		activeJobs[userId] = nil
		cooldownUntilClock[userId] = os.clock() + JOB_COOLDOWN_SEC

		local state = buildState(userId)
		emitDeliveryUpdated(player, state)

		return true,
			{
				ok = true,
				state = state,
				message = "Pengantaran dibatalkan.",
			}
	end)
end

function DeliveryService.stop(): ()
	started = false
	if removingConn ~= nil then
		removingConn:Disconnect()
		removingConn = nil
	end
	table.clear(activeJobs)
	table.clear(offeredJobs)
	table.clear(lastTemplateByUser)
	table.clear(cooldownUntilClock)
	table.clear(inFlightUsers)
	table.clear(extraTemplates)
	table.clear(serviceCache)
	rebuildTemplatePool()
	depsRef = {}
end

return DeliveryService
