--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type NpcMemoryDeps = {
	dataPersistenceService: any?,
	npcLifeService: any?,
	scheduleService: any?,
	economyService: any?,
	progressionService: any?,
	questService: any?,
	reportService: any?,
	farmService: any?,
	kitchenService: any?,
	fishingService: any?,
}

export type NpcMemoryView = Types.NpcMemoryEntry & {
	favoriteGiftId: string?,
	isBirthdayToday: boolean,
	birthdayClaimedToday: boolean,
}

local MEMORY_CONFIG = Config.NPC_MEMORY_CONFIG
local MAX_AFFINITY = MEMORY_CONFIG.maxAffinity
local FAVORITE_GIFT_GAIN = MEMORY_CONFIG.favoriteGiftGain
local NORMAL_GIFT_GAIN = MEMORY_CONFIG.normalGiftGain
local TALK_GAIN = MEMORY_CONFIG.talkGain
local BIRTHDAY_GIFT_COINS = MEMORY_CONFIG.birthdayGiftCoins
local BIRTHDAY_GIFT_XP = MEMORY_CONFIG.birthdayGiftXp
local BIRTHDAY_CYCLE_DAYS = math.max(1, math.floor(MEMORY_CONFIG.birthdayCycleDays))
local MAX_DISCOUNT_RATE = math.clamp(MEMORY_CONFIG.maxDiscountRate, 0, 1)

local MAX_ID_LENGTH = 64
local MAX_BAG_QTY = 200
local MAX_FISH_BAG_QTY = 100
local SOCIAL_MILESTONE_COUNT = 3
local BADGE_SAHABAT_ID = "sahabat_cimpon"
local TITLE_SAHABAT_ID = "sahabat_dusun"

local SHOP_VENDOR_MAP: { [string]: string } = table.freeze({
	koperasi = "penjaga_koperasi",
	canteen = "ibu_kantin",
	kitchen = "ibu_kantin",
})

local SCHOOL_VENDOR_NPC_IDS: { string } = table.freeze({
	"penjaga_koperasi",
	"ibu_kantin",
})

local AKRAB_MIN_AFFINITY = 25
for _, tierDef in ipairs(MEMORY_CONFIG.tiers) do
	if tierDef.id == "akrab" then
		AKRAB_MIN_AFFINITY = tierDef.minAffinity
		break
	end
end

local DISCOUNT_BY_TIER: { [string]: number } = {}
for _, tierDef in ipairs(MEMORY_CONFIG.tiers) do
	DISCOUNT_BY_TIER[tierDef.id] = math.clamp(tierDef.discountRate, 0, MAX_DISCOUNT_RATE)
end

local started = false
local removingConn: RBXScriptConnection? = nil
local inFlightUsers: { [number]: boolean } = {}
local depsRef: NpcMemoryDeps = {}
local serviceCache: { [string]: any } = {}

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

local function sanitizeTopic(rawTopic: any): string?
	if type(rawTopic) ~= "string" then
		return nil
	end
	local trimmed = string.gsub(rawTopic, "^%s*(.-)%s*$", "%1")
	if #trimmed == 0 then
		return nil
	end
	if #trimmed <= MAX_ID_LENGTH then
		return trimmed
	end
	local cut = MAX_ID_LENGTH
	-- Step back past UTF-8 continuation bytes (10xxxxxx) so truncation stays valid UTF-8.
	while cut > 0 and bit32.band(string.byte(trimmed, cut + 1), 0xC0) == 0x80 do
		cut -= 1
	end
	return string.sub(trimmed, 1, cut)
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

local function getNpcLife(): any?
	return resolveService("NpcLifeService", depsRef.npcLifeService)
end

local function getSchedule(): any?
	return resolveService("SchoolScheduleService", depsRef.scheduleService)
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

local function getFarm(): any?
	return resolveService("FarmService", depsRef.farmService)
end

local function getKitchen(): any?
	return resolveService("KitchenService", depsRef.kitchenService)
end

local function getFishing(): any?
	return resolveService("FishingService", depsRef.fishingService)
end

local function getSecretMission(): any?
	return resolveService("SecretMissionService", nil)
end

local function notifySecretAffinityTalk(userId: number, npcId: string, affinity: number): ()
	local secret = getSecretMission()
	if secret ~= nil and type(secret.recordAffinityTalk) == "function" then
		pcall(secret.recordAffinityTalk, userId, npcId, affinity)
	end
end

local function notifySecretCookGift(userId: number, npcId: string): ()
	local secret = getSecretMission()
	if secret ~= nil and type(secret.recordCookGift) == "function" then
		pcall(secret.recordCookGift, userId, npcId)
	end
end

local function resolveTier(affinity: number): Types.NpcAffinityTier
	local clamped = math.clamp(math.floor(affinity), 0, MAX_AFFINITY)
	local bestTier: Types.NpcAffinityTier = "kenal"
	local bestMin = -1
	for _, tierDef in ipairs(MEMORY_CONFIG.tiers) do
		if clamped >= tierDef.minAffinity and tierDef.minAffinity >= bestMin then
			bestTier = tierDef.id
			bestMin = tierDef.minAffinity
		end
	end
	return bestTier
end

local function getDiscountForAffinity(affinity: number): number
	local tier = resolveTier(affinity)
	local raw = DISCOUNT_BY_TIER[tier] or 0
	return math.clamp(raw, 0, MAX_DISCOUNT_RATE)
end

local function getCurrentDayInfo(): (number, number, number)
	local dayNumber = 1
	local schedule = getSchedule()
	if schedule ~= nil and type(schedule.getState) == "function" then
		local ok, state = pcall(schedule.getState)
		if ok and type(state) == "table" and isFiniteNumber(state.dayNumber) then
			dayNumber = math.max(1, math.floor(state.dayNumber))
		end
	end
	local dayInCycle = ((dayNumber - 1) % BIRTHDAY_CYCLE_DAYS) + 1
	local cycleIndex = math.floor((dayNumber - 1) / BIRTHDAY_CYCLE_DAYS) + 1
	return dayNumber, dayInCycle, cycleIndex
end

local function isBirthdayOnDay(birthdayDay: any, dayInCycle: number): boolean
	if not isFiniteNumber(birthdayDay) or birthdayDay < 1 then
		return false
	end
	local normalized = ((math.floor(birthdayDay) - 1) % BIRTHDAY_CYCLE_DAYS) + 1
	return normalized == dayInCycle
end

local function fetchNpcDef(npcId: string): any?
	local npcLife = getNpcLife()
	if npcLife == nil or type(npcLife.getNpcDef) ~= "function" then
		return nil
	end
	local ok, def = pcall(npcLife.getNpcDef, npcId)
	if ok and type(def) == "table" then
		return def
	end
	return nil
end

local function fetchProfileV5(dataService: any, userId: number): Types.ProfileV5?
	if dataService == nil or type(dataService.getProfileV2) ~= "function" then
		return nil
	end
	local ok, profile = pcall(dataService.getProfileV2, userId)
	if ok and type(profile) == "table" then
		return profile :: Types.ProfileV5
	end
	return nil
end

local function makeDefaultEntry(seedAffinity: number?): Types.NpcMemoryEntry
	local affinity = if seedAffinity ~= nil and isFiniteNumber(seedAffinity)
		then math.clamp(math.floor(seedAffinity), 0, MAX_AFFINITY)
		else 0
	return {
		affinity = affinity,
		tier = resolveTier(affinity),
		talkCount = 0,
		lastTalkDay = 0,
		lastTopic = "",
		lastGiftDay = 0,
		giftsGiven = 0,
		birthdayClaimedCycle = 0,
	}
end

local function ensureMemoryTables(profile: Types.ProfileV5): (
	{ [string]: Types.NpcMemoryEntry },
	{ [string]: number },
	{ [string]: number }
)
	if type(profile.npcMemory) ~= "table" then
		profile.npcMemory = {}
	end
	if type(profile.npcAffinity) ~= "table" then
		profile.npcAffinity = {}
	end
	if type(profile.birthdayClaims) ~= "table" then
		profile.birthdayClaims = {}
	end
	return profile.npcMemory, profile.npcAffinity, profile.birthdayClaims
end

local function normalizeEntry(
	rawEntry: any,
	fallbackAffinity: any,
	fallbackBirthdayCycle: any
): Types.NpcMemoryEntry
	if type(rawEntry) ~= "table" then
		local entry = makeDefaultEntry(
			if isFiniteNumber(fallbackAffinity) then fallbackAffinity else 0
		)
		if isFiniteNumber(fallbackBirthdayCycle) and fallbackBirthdayCycle > 0 then
			entry.birthdayClaimedCycle = math.floor(fallbackBirthdayCycle)
		end
		return entry
	end

	local affinity = if isFiniteNumber(rawEntry.affinity)
		then math.clamp(math.floor(rawEntry.affinity), 0, MAX_AFFINITY)
		elseif isFiniteNumber(fallbackAffinity)
			then math.clamp(math.floor(fallbackAffinity), 0, MAX_AFFINITY)
		else 0
	local talkCount = if isFiniteNumber(rawEntry.talkCount) and rawEntry.talkCount >= 0
		then math.floor(rawEntry.talkCount)
		else 0
	local lastTalkDay = if isFiniteNumber(rawEntry.lastTalkDay) and rawEntry.lastTalkDay >= 0
		then math.floor(rawEntry.lastTalkDay)
		else 0
	local lastTopic = if type(rawEntry.lastTopic) == "string" then rawEntry.lastTopic else ""
	local lastGiftDay = if isFiniteNumber(rawEntry.lastGiftDay) and rawEntry.lastGiftDay >= 0
		then math.floor(rawEntry.lastGiftDay)
		else 0
	local giftsGiven = if isFiniteNumber(rawEntry.giftsGiven) and rawEntry.giftsGiven >= 0
		then math.floor(rawEntry.giftsGiven)
		else 0
	local rawCycle = if isFiniteNumber(rawEntry.birthdayClaimedCycle)
			and rawEntry.birthdayClaimedCycle >= 0
		then math.floor(rawEntry.birthdayClaimedCycle)
		else 0
	local bdayCycle = if isFiniteNumber(fallbackBirthdayCycle)
			and math.floor(fallbackBirthdayCycle) > rawCycle
		then math.floor(fallbackBirthdayCycle)
		else rawCycle

	return {
		affinity = affinity,
		tier = resolveTier(affinity),
		talkCount = talkCount,
		lastTalkDay = lastTalkDay,
		lastTopic = lastTopic,
		lastGiftDay = lastGiftDay,
		giftsGiven = giftsGiven,
		birthdayClaimedCycle = bdayCycle,
	}
end

local function enrichMemoryView(
	npcId: string,
	entry: Types.NpcMemoryEntry,
	dayInCycle: number,
	cycleIndex: number
): NpcMemoryView
	local npcDef = fetchNpcDef(npcId)
	local favoriteGiftId: string? = if npcDef ~= nil
			and type(npcDef.favoriteGiftId) == "string"
			and #npcDef.favoriteGiftId > 0
		then npcDef.favoriteGiftId
		else nil
	local isBirthdayToday = if npcDef ~= nil
		then isBirthdayOnDay(npcDef.birthdayDay, dayInCycle)
		else false
	local birthdayClaimedToday = isBirthdayToday and entry.birthdayClaimedCycle == cycleIndex

	return {
		affinity = entry.affinity,
		tier = resolveTier(entry.affinity),
		talkCount = entry.talkCount,
		lastTalkDay = entry.lastTalkDay,
		lastTopic = entry.lastTopic,
		lastGiftDay = entry.lastGiftDay,
		giftsGiven = entry.giftsGiven,
		birthdayClaimedCycle = entry.birthdayClaimedCycle,
		favoriteGiftId = favoriteGiftId,
		isBirthdayToday = isBirthdayToday,
		birthdayClaimedToday = birthdayClaimedToday,
	}
end

local function countAkrabOrHigher(memories: { [string]: Types.NpcMemoryEntry }): number
	local count = 0
	for _, entry in pairs(memories) do
		if type(entry) == "table" and isFiniteNumber(entry.affinity) then
			if entry.affinity >= AKRAB_MIN_AFFINITY then
				count += 1
			end
		end
	end
	return count
end

local function unlockSocialMilestone(userId: number): (boolean, boolean)
	local badgeAwarded = false
	local titleUnlocked = false

	local report = getReport()
	if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
		local ok, awarded = pcall(report.recordSchoolActivityBadge, userId, BADGE_SAHABAT_ID)
		if ok then
			badgeAwarded = awarded == true
		else
			warn(
				string.format(
					"[NpcMemoryService] recordSchoolActivityBadge gagal: %s",
					tostring(awarded)
				)
			)
		end
	end

	local progression = getProgression()
	if progression ~= nil and type(progression.unlockTitle) == "function" then
		local ok, unlocked = pcall(progression.unlockTitle, userId, TITLE_SAHABAT_ID)
		if ok then
			titleUnlocked = unlocked == true
		else
			warn(
				string.format(
					"[NpcMemoryService] unlockTitle gagal: %s",
					tostring(unlocked)
				)
			)
		end
	end

	return badgeAwarded, titleUnlocked
end

local function restoreConsumedItem(
	dataService: any,
	userId: number,
	itemType: string,
	itemId: string
): boolean
	local callOk, savedOk = pcall(
		dataService.updateProfileV5,
		userId,
		function(profile: Types.ProfileV5): Types.ProfileV5
			if itemType == "crop" then
				if type(profile.farm) ~= "table" then
					return profile
				end
				if type(profile.farm.cropBag) ~= "table" then
					profile.farm.cropBag = {}
				end
				local cur = if isFiniteNumber(profile.farm.cropBag[itemId])
					then math.floor(profile.farm.cropBag[itemId])
					else 0
				profile.farm.cropBag[itemId] = math.min(MAX_BAG_QTY, cur + 1)
			elseif itemType == "dish" then
				if type(profile.kitchen) ~= "table" then
					return profile
				end
				if type(profile.kitchen.dishBag) ~= "table" then
					profile.kitchen.dishBag = {}
				end
				local cur = if isFiniteNumber(profile.kitchen.dishBag[itemId])
					then math.floor(profile.kitchen.dishBag[itemId])
					else 0
				profile.kitchen.dishBag[itemId] = math.min(MAX_BAG_QTY, cur + 1)
			elseif itemType == "fish" then
				if type(profile.fishing) ~= "table" then
					return profile
				end
				if type(profile.fishing.fishBag) ~= "table" then
					profile.fishing.fishBag = {}
				end
				local cur = if isFiniteNumber(profile.fishing.fishBag[itemId])
					then math.floor(profile.fishing.fishBag[itemId])
					else 0
				profile.fishing.fishBag[itemId] = math.min(MAX_FISH_BAG_QTY, cur + 1)
			end
			return profile
		end
	)
	return callOk and savedOk == true
end

local function withUserLock(userId: number, action: () -> (boolean, any)): (boolean, any)
	if inFlightUsers[userId] then
		return false,
			{
				ok = false,
				reason = "in_flight",
				message = "Interaksi NPC sebelumnya sedang diproses. Tunggu sebentar.",
			}
	end
	inFlightUsers[userId] = true
	local callOk, okStatus, payload = pcall(action)
	inFlightUsers[userId] = nil
	if not callOk then
		warn(string.format("[NpcMemoryService] Error userId=%d: %s", userId, tostring(okStatus)))
		return false,
			{
				ok = false,
				reason = "internal_error",
				message = "Terjadi kesalahan pada interaksi NPC. Coba sebentar lagi.",
			}
	end
	return okStatus, payload
end

local NpcMemoryService = {}

function NpcMemoryService.start(deps: NpcMemoryDeps?): ()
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
end

function NpcMemoryService.getMemory(userId: number, npcId: string): NpcMemoryView
	local safeUserId = sanitizeUserId(userId)
	local cleanNpcId = validateId(npcId) or ""
	local _, dayInCycle, cycleIndex = getCurrentDayInfo()
	if safeUserId == nil or cleanNpcId == "" then
		return enrichMemoryView(cleanNpcId, makeDefaultEntry(0), dayInCycle, cycleIndex)
	end

	local profile = fetchProfileV5(getDataPersistence(), safeUserId)
	local rawEntry = if profile ~= nil and type(profile.npcMemory) == "table"
		then profile.npcMemory[cleanNpcId]
		else nil
	local fallbackAffinity = if profile ~= nil and type(profile.npcAffinity) == "table"
		then profile.npcAffinity[cleanNpcId]
		else nil
	local fallbackCycle = if profile ~= nil and type(profile.birthdayClaims) == "table"
		then profile.birthdayClaims[cleanNpcId]
		else nil

	local entry = normalizeEntry(rawEntry, fallbackAffinity, fallbackCycle)
	return enrichMemoryView(cleanNpcId, entry, dayInCycle, cycleIndex)
end

function NpcMemoryService.getAllMemories(userId: number): { [string]: NpcMemoryView }
	local out: { [string]: NpcMemoryView } = {}
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return out
	end

	local profile = fetchProfileV5(getDataPersistence(), safeUserId)
	if profile == nil then
		return out
	end

	local _, dayInCycle, cycleIndex = getCurrentDayInfo()
	local seen: { [string]: boolean } = {}
	local npcMemory = if type(profile.npcMemory) == "table" then profile.npcMemory else {}
	local npcAffinity = if type(profile.npcAffinity) == "table" then profile.npcAffinity else {}
	local claims = if type(profile.birthdayClaims) == "table" then profile.birthdayClaims else {}

	for npcId, rawEntry in pairs(npcMemory) do
		if type(npcId) == "string" and #npcId > 0 then
			seen[npcId] = true
			local entry = normalizeEntry(rawEntry, npcAffinity[npcId], claims[npcId])
			out[npcId] = enrichMemoryView(npcId, entry, dayInCycle, cycleIndex)
		end
	end

	for npcId, rawAff in pairs(npcAffinity) do
		if type(npcId) == "string" and #npcId > 0 and not seen[npcId] then
			seen[npcId] = true
			local entry = normalizeEntry(nil, rawAff, claims[npcId])
			out[npcId] = enrichMemoryView(npcId, entry, dayInCycle, cycleIndex)
		end
	end

	return out
end

function NpcMemoryService.recordTalk(
	userId: number,
	npcId: string,
	topic: string?
): NpcMemoryView
	local safeUserId = sanitizeUserId(userId)
	local cleanNpcId = validateId(npcId)
	local dayNumber, dayInCycle, cycleIndex = getCurrentDayInfo()
	if safeUserId == nil or cleanNpcId == nil then
		return enrichMemoryView(cleanNpcId or "", makeDefaultEntry(0), dayInCycle, cycleIndex)
	end

	local cleanTopic = sanitizeTopic(topic)
	local dataService = getDataPersistence()
	if dataService == nil or type(dataService.updateProfileV5) ~= "function" then
		return NpcMemoryService.getMemory(safeUserId, cleanNpcId)
	end

	local gained = false
	local akrabCount = 0
	local savedEntry: Types.NpcMemoryEntry? = nil

	local callOk, savedOk = pcall(
		dataService.updateProfileV5,
		safeUserId,
		function(profile: Types.ProfileV5): Types.ProfileV5
			gained = false
			akrabCount = 0
			local memories, affinities, claims = ensureMemoryTables(profile)
			local entry =
				normalizeEntry(memories[cleanNpcId], affinities[cleanNpcId], claims[cleanNpcId])

			entry.talkCount += 1
			if cleanTopic ~= nil then
				entry.lastTopic = cleanTopic
			end
			if entry.lastTalkDay < dayNumber then
				entry.lastTalkDay = dayNumber
				local nextAffinity = math.clamp(entry.affinity + TALK_GAIN, 0, MAX_AFFINITY)
				if nextAffinity > entry.affinity then
					gained = true
				end
				entry.affinity = nextAffinity
				entry.tier = resolveTier(nextAffinity)
			end

			memories[cleanNpcId] = entry
			affinities[cleanNpcId] = entry.affinity
			savedEntry = entry
			akrabCount = countAkrabOrHigher(memories)
			return profile
		end
	)

	if not callOk or not savedOk or savedEntry == nil then
		return NpcMemoryService.getMemory(safeUserId, cleanNpcId)
	end

	-- Unlock milestone outside updateProfileV5 to avoid nested profile updates.
	if gained and akrabCount >= SOCIAL_MILESTONE_COUNT then
		unlockSocialMilestone(safeUserId)
	end
	notifySecretAffinityTalk(safeUserId, cleanNpcId, savedEntry.affinity)

	return enrichMemoryView(cleanNpcId, savedEntry, dayInCycle, cycleIndex)
end

function NpcMemoryService.addAffinityBonus(
	userId: number,
	npcId: string,
	delta: number
): boolean
	local safeUserId = sanitizeUserId(userId)
	local cleanNpcId = validateId(npcId)
	if safeUserId == nil or cleanNpcId == nil or #cleanNpcId > 48 then
		return false
	end
	if not isFiniteNumber(delta) then
		return false
	end
	local gain = math.min(math.floor(delta), 30)
	if gain <= 0 then
		return false
	end

	local dataService = getDataPersistence()
	if dataService == nil or type(dataService.updateProfileV5) ~= "function" then
		return false
	end

	local gained = false
	local akrabCount = 0
	local savedEntry: Types.NpcMemoryEntry? = nil

	local callOk, savedOk = pcall(
		dataService.updateProfileV5,
		safeUserId,
		function(profile: Types.ProfileV5): Types.ProfileV5
			gained = false
			akrabCount = 0
			local memories, affinities, claims = ensureMemoryTables(profile)
			local entry =
				normalizeEntry(memories[cleanNpcId], affinities[cleanNpcId], claims[cleanNpcId])

			local nextAffinity = math.clamp(entry.affinity + gain, 0, MAX_AFFINITY)
			if nextAffinity > entry.affinity then
				gained = true
			end
			entry.affinity = nextAffinity
			entry.tier = resolveTier(nextAffinity)

			memories[cleanNpcId] = entry
			affinities[cleanNpcId] = entry.affinity
			savedEntry = entry
			akrabCount = countAkrabOrHigher(memories)
			return profile
		end
	)

	if not callOk or savedOk ~= true then
		return false
	end

	-- Unlock milestone outside updateProfileV5 to avoid nested profile updates.
	if gained and akrabCount >= SOCIAL_MILESTONE_COUNT then
		unlockSocialMilestone(safeUserId)
	end
	if savedEntry ~= nil then
		notifySecretAffinityTalk(safeUserId, cleanNpcId, savedEntry.affinity)
	end

	return true
end

function NpcMemoryService.giveGift(
	player: Player,
	npcId: string,
	itemType: string,
	itemId: string
): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end

	local cleanNpcId = validateId(npcId)
	if cleanNpcId == nil then
		return false, { ok = false, reason = "invalid_npc", message = "NPC tidak valid." }
	end

	if itemType ~= "crop" and itemType ~= "dish" and itemType ~= "fish" then
		return false,
			{
				ok = false,
				reason = "invalid_item_type",
				message = "Jenis hadiah harus crop, dish, atau fish.",
			}
	end

	local cleanItemId = validateId(itemId)
	if cleanItemId == nil then
		return false, { ok = false, reason = "invalid_item", message = "Hadiah tidak valid." }
	end

	local dataService = getDataPersistence()
	if dataService == nil or type(dataService.updateProfileV5) ~= "function" then
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				message = "Layanan memori NPC belum siap. Coba sebentar lagi.",
			}
	end

	local npcLife = getNpcLife()
	local npcDef = fetchNpcDef(cleanNpcId)
	if npcLife ~= nil and npcDef == nil then
		return false,
			{
				ok = false,
				reason = "unknown_npc",
				npcId = cleanNpcId,
				message = "Warga tidak ditemukan di Dusun Cimpon.",
			}
	end

	return withUserLock(userId, function(): (boolean, any)
		local dayNumber, dayInCycle, cycleIndex = getCurrentDayInfo()
		local currentProfile = fetchProfileV5(dataService, userId)
		if currentProfile ~= nil and type(currentProfile.npcMemory) == "table" then
			local existing = currentProfile.npcMemory[cleanNpcId]
			if
				type(existing) == "table"
				and isFiniteNumber(existing.lastGiftDay)
				and math.floor(existing.lastGiftDay) >= dayNumber
			then
				return false,
					{
						ok = false,
						reason = "gift_cooldown",
						npcId = cleanNpcId,
						message = "Kamu sudah memberi hadiah kepada warga ini hari ini.",
					}
			end
		end

		local consumeOk = false
		local consumeErr: string? = nil
		if itemType == "crop" then
			local farm = getFarm()
			if farm == nil or type(farm.consumeCropForRecipe) ~= "function" then
				return false,
					{
						ok = false,
						reason = "service_unavailable",
						message = "Layanan kebun belum siap.",
					}
			end
			local ok, status, err = pcall(farm.consumeCropForRecipe, userId, cleanItemId, 1)
			consumeOk = ok and status == true
			consumeErr = if ok then err else tostring(status)
		elseif itemType == "dish" then
			local kitchen = getKitchen()
			if kitchen == nil or type(kitchen.consumeDishForGift) ~= "function" then
				return false,
					{
						ok = false,
						reason = "service_unavailable",
						message = "Layanan dapur belum siap.",
					}
			end
			local ok, status, err = pcall(kitchen.consumeDishForGift, userId, cleanItemId, 1)
			consumeOk = ok and status == true
			consumeErr = if ok then err else tostring(status)
		else
			local fishing = getFishing()
			if fishing == nil or type(fishing.consumeFishForRecipe) ~= "function" then
				return false,
					{
						ok = false,
						reason = "service_unavailable",
						message = "Layanan pancing belum siap.",
					}
			end
			local ok, status, err = pcall(fishing.consumeFishForRecipe, userId, cleanItemId, 1)
			consumeOk = ok and status == true
			consumeErr = if ok then err else tostring(status)
		end

		if not consumeOk then
			return false,
				{
					ok = false,
					reason = consumeErr or "consume_failed",
					npcId = cleanNpcId,
					itemType = itemType,
					itemId = cleanItemId,
					message = "Item hadiah tidak tersedia di tasmu.",
				}
		end

		local isFavorite = npcDef ~= nil
			and type(npcDef.favoriteGiftId) == "string"
			and npcDef.favoriteGiftId == cleanItemId
		local affinityGain = if isFavorite then FAVORITE_GIFT_GAIN else NORMAL_GIFT_GAIN

		local cooldownHit = false
		local akrabCount = 0
		local savedEntry: Types.NpcMemoryEntry? = nil

		local callOk, savedOk = pcall(
			dataService.updateProfileV5,
			userId,
			function(profile: Types.ProfileV5): Types.ProfileV5
				cooldownHit = false
				akrabCount = 0
				local memories, affinities, claims = ensureMemoryTables(profile)
				local entry =
					normalizeEntry(memories[cleanNpcId], affinities[cleanNpcId], claims[cleanNpcId])
				if entry.lastGiftDay >= dayNumber then
					cooldownHit = true
					return profile
				end

				entry.affinity = math.clamp(entry.affinity + affinityGain, 0, MAX_AFFINITY)
				entry.tier = resolveTier(entry.affinity)
				entry.lastGiftDay = dayNumber
				entry.giftsGiven += 1

				memories[cleanNpcId] = entry
				affinities[cleanNpcId] = entry.affinity
				savedEntry = entry
				akrabCount = countAkrabOrHigher(memories)
				return profile
			end
		)

		if not callOk or not savedOk or cooldownHit or savedEntry == nil then
			local restored = restoreConsumedItem(dataService, userId, itemType, cleanItemId)
			warn(
				string.format(
					"[NpcMemoryService] Gagal simpan hadiah userId=%d npc=%s: restore=%s",
					userId,
					cleanNpcId,
					tostring(restored)
				)
			)
			return false,
				{
					ok = false,
					reason = if cooldownHit then "gift_cooldown" else "save_failed",
					npcId = cleanNpcId,
					message = if cooldownHit
						then "Kamu sudah memberi hadiah hari ini. Item dikembalikan."
						elseif restored then "Gagal memberi hadiah. Item dikembalikan ke tas."
						else "Gagal memberi hadiah. Hubungi admin.",
				}
		end

		local quest = getQuest()
		if quest ~= nil and type(quest.recordEvent) == "function" then
			local ok, err = pcall(quest.recordEvent, userId, "npc_gift", cleanNpcId, 1)
			if not ok then
				warn(string.format("[NpcMemoryService] recordEvent gagal: %s", tostring(err)))
			end
		end

		local badgeAwarded = false
		local titleUnlocked = false
		if akrabCount >= SOCIAL_MILESTONE_COUNT then
			badgeAwarded, titleUnlocked = unlockSocialMilestone(userId)
		end

		notifySecretAffinityTalk(userId, cleanNpcId, savedEntry.affinity)
		if itemType == "dish" then
			notifySecretCookGift(userId, cleanNpcId)
		end

		local view = enrichMemoryView(cleanNpcId, savedEntry, dayInCycle, cycleIndex)
		local npcName = if npcDef ~= nil and type(npcDef.name) == "string"
			then npcDef.name
			else cleanNpcId
		return true,
			{
				ok = true,
				npcId = cleanNpcId,
				itemType = itemType,
				itemId = cleanItemId,
				isFavorite = isFavorite,
				affinityGain = affinityGain,
				badgeAwarded = badgeAwarded,
				titleUnlocked = titleUnlocked,
				memory = view,
				message = if isFavorite
					then string.format(
						"%s sangat suka hadiah favoritnya! (+%d kedekatan)",
						npcName,
						affinityGain
					)
					else string.format(
						"%s berterima kasih atas hadiahmu! (+%d kedekatan)",
						npcName,
						affinityGain
					),
			}
	end)
end

function NpcMemoryService.claimBirthday(player: Player, npcId: string): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end

	local cleanNpcId = validateId(npcId)
	if cleanNpcId == nil then
		return false, { ok = false, reason = "invalid_npc", message = "NPC tidak valid." }
	end

	local npcDef = fetchNpcDef(cleanNpcId)
	if npcDef == nil then
		return false,
			{
				ok = false,
				reason = "unknown_npc",
				npcId = cleanNpcId,
				message = "Warga tidak ditemukan di Dusun Cimpon.",
			}
	end

	local dataService = getDataPersistence()
	if dataService == nil or type(dataService.updateProfileV5) ~= "function" then
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				message = "Layanan memori NPC belum siap. Coba sebentar lagi.",
			}
	end

	return withUserLock(userId, function(): (boolean, any)
		local _, dayInCycle, cycleIndex = getCurrentDayInfo()
		if not isBirthdayOnDay(npcDef.birthdayDay, dayInCycle) then
			return false,
				{
					ok = false,
					reason = "not_birthday",
					npcId = cleanNpcId,
					message = "Hari ini bukan ulang tahun warga tersebut.",
				}
		end

		local alreadyClaimed = false
		local savedEntry: Types.NpcMemoryEntry? = nil

		-- Record birthday claim BEFORE granting coins/XP to prevent double-claims.
		local callOk, savedOk = pcall(
			dataService.updateProfileV5,
			userId,
			function(profile: Types.ProfileV5): Types.ProfileV5
				alreadyClaimed = false
				local memories, affinities, claims = ensureMemoryTables(profile)
				if claims[cleanNpcId] == cycleIndex then
					alreadyClaimed = true
					return profile
				end

				local entry =
					normalizeEntry(memories[cleanNpcId], affinities[cleanNpcId], claims[cleanNpcId])
				claims[cleanNpcId] = cycleIndex
				entry.birthdayClaimedCycle = cycleIndex
				memories[cleanNpcId] = entry
				savedEntry = entry
				return profile
			end
		)

		if not callOk or not savedOk then
			return false,
				{
					ok = false,
					reason = "save_failed",
					npcId = cleanNpcId,
					message = "Gagal menyimpan klaim hadiah ulang tahun.",
				}
		end

		if alreadyClaimed or savedEntry == nil then
			return false,
				{
					ok = false,
					reason = "already_claimed",
					npcId = cleanNpcId,
					cycleIndex = cycleIndex,
					message = "Hadiah ulang tahun warga ini sudah kamu klaim.",
				}
		end

		local coinsAdded = 0
		local economy = getEconomy()
		if economy ~= nil and type(economy.awardActivity) == "function" then
			local activityKey = string.format("npc_birthday_%s_%d", cleanNpcId, cycleIndex)
			local ecoOk, ecoResult = pcall(
				economy.awardActivity,
				userId,
				activityKey,
				BIRTHDAY_GIFT_COINS,
				0,
				nil
			)
			if ecoOk and type(ecoResult) == "table" and ecoResult.ok == true then
				coinsAdded = if isFiniteNumber(ecoResult.coinsAdded)
					then math.floor(ecoResult.coinsAdded)
					else BIRTHDAY_GIFT_COINS
			else
				warn(
					string.format(
						"[NpcMemoryService] awardActivity ultah gagal userId=%d npc=%s",
						userId,
						cleanNpcId
					)
				)
			end
		end

		local xpAdded = 0
		local progression = getProgression()
		if progression ~= nil and type(progression.addXp) == "function" then
			local xpOk, xpResult = pcall(
				progression.addXp,
				userId,
				BIRTHDAY_GIFT_XP,
				"npc_birthday_" .. cleanNpcId
			)
			if xpOk and type(xpResult) == "table" and xpResult.ok == true then
				xpAdded = if isFiniteNumber(xpResult.xpAdded)
					then math.floor(xpResult.xpAdded)
					else BIRTHDAY_GIFT_XP
			else
				warn(
					string.format(
						"[NpcMemoryService] addXp ultah gagal userId=%d npc=%s",
						userId,
						cleanNpcId
					)
				)
			end
		end

		local npcName = if type(npcDef.name) == "string" then npcDef.name else cleanNpcId
		return true,
			{
				ok = true,
				npcId = cleanNpcId,
				cycleIndex = cycleIndex,
				coinsAdded = coinsAdded,
				xpAdded = xpAdded,
				memory = enrichMemoryView(cleanNpcId, savedEntry, dayInCycle, cycleIndex),
				message = string.format(
					"Selamat ulang tahun, %s! (+%d Koin, +%d XP)",
					npcName,
					coinsAdded,
					xpAdded
				),
			}
	end)
end

function NpcMemoryService.getDiscount(userId: number, shopType: string?): number
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return 0
	end

	local profile = fetchProfileV5(getDataPersistence(), safeUserId)
	if profile == nil then
		return 0
	end

	local npcMemory = if type(profile.npcMemory) == "table" then profile.npcMemory else {}
	local npcAffinity = if type(profile.npcAffinity) == "table" then profile.npcAffinity else {}

	local function discountForNpc(npcId: string): number
		local rawMem = npcMemory[npcId]
		local affinity = if type(rawMem) == "table" and isFiniteNumber(rawMem.affinity)
			then rawMem.affinity
			elseif isFiniteNumber(npcAffinity[npcId]) then npcAffinity[npcId]
			else 0
		return getDiscountForAffinity(affinity)
	end

	local cleanShop = if type(shopType) == "string"
		then string.lower(string.gsub(shopType, "^%s*(.-)%s*$", "%1"))
		else ""
	local mappedNpcId = SHOP_VENDOR_MAP[cleanShop]
	if mappedNpcId ~= nil then
		return math.clamp(discountForNpc(mappedNpcId), 0, MAX_DISCOUNT_RATE)
	end

	local best = 0
	for _, vendorId in ipairs(SCHOOL_VENDOR_NPC_IDS) do
		local disc = discountForNpc(vendorId)
		if disc > best then
			best = disc
		end
	end
	return math.clamp(best, 0, MAX_DISCOUNT_RATE)
end

function NpcMemoryService.stop(): ()
	started = false
	if removingConn ~= nil then
		removingConn:Disconnect()
		removingConn = nil
	end
	table.clear(inFlightUsers)
	table.clear(serviceCache)
	depsRef = {}
end

return NpcMemoryService
