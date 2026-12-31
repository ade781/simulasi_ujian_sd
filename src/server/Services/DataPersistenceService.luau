--!strict

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local PROFILE_V2_NAMESPACE = "profile_v2"
local PROFILE_V3_SCHEMA_VERSION = 3
local PROFILE_V4_SCHEMA_VERSION = 4
local PROFILE_V5_SCHEMA_VERSION = 5
local DEFAULT_SCHEMA_VERSION = 1

local LOCK_TTL_SECONDS = 120
local MIN_SAVE_INTERVAL_SEC = 6
local BIND_TO_CLOSE_TIMEOUT_SECONDS = 25
local LOAD_WAIT_TIMEOUT_SECONDS = 5
local MAX_RETRIES = 3
local RETRY_BASE_SECONDS = 0.25

local MAX_PROFILE_STRING_LENGTH = 64
local MAX_LOCKER_DECOR_ENTRIES = 6
local MAX_TROPHY_IDS = 24
local MAX_UNIFORM_PRESETS = 4
local MAX_COMPLETED_QUESTS = 128
local MAX_SECRET_MISSIONS = 32
local MAX_OWNED_RODS = 8
local MAX_FISH_BAG_ENTRIES = 24
local MAX_FISH_BAG_QTY = 100
local MAX_ROD_TIER = 3
local MAX_CLUB_PINS = 16
local MAX_MINI_GAMES = 16
local MAX_NPC_AFFINITY = 60
local MAX_NPC_AFFINITY_VALUE = 100
local MAX_FARM_PLOTS = 6
local MAX_CROP_BAG_ENTRIES = 16
local MAX_CROP_BAG_QTY = 200
local MAX_KOPERASI_OWNED = 32
local MAX_DISH_BAG_ENTRIES = 20
local MAX_DISH_BAG_QTY = 200
local MAX_DELIVERY_COMBO = 5
local MAX_NPC_MEMORY_ENTRIES = 60
local MAX_NEWSPAPER_DAY_KEYS = 30
local MAX_MAIL_INBOX_ENTRIES = 20
local MAX_MAIL_STRING_LENGTH = 160
local MAX_BIRTHDAY_CLAIMS = 60

local DEFAULT_TITLE_ID = "siswa_baru"
local DEFAULT_UNIFORM_ID = "merah_putih"
local DEFAULT_BAG_ID = "bag_kanvas_cimpon"
local DEFAULT_SHOES_ID = "shoes_hitam_sekolah"
local DEFAULT_THEME_ID = "theme_cimpon_klasik"

local FREE_DEFAULT_COSMETICS: { [string]: string } = {
	bag = DEFAULT_BAG_ID,
	shoes = DEFAULT_SHOES_ID,
	theme = DEFAULT_THEME_ID,
}

local CURRENT_JOB_ID = game.JobId

type LockInfo = {
	jobId: string,
	token: string,
	expiresAt: number,
}

type StoredEnvelope = {
	data: any,
	schemaVersion: number,
	lock: LockInfo?,
}

type StoreUpdateResult = {
	ok: boolean,
	value: any,
	conflict: boolean,
	apiDisabled: boolean,
	err: string?,
}

local cosmeticById: { [string]: Config.CosmeticItemDef } = {}
for _, item in ipairs(Config.COSMETIC_CATALOG) do
	cosmeticById[item.id] = item
end

local validTitleIds: { [string]: boolean } = {}
for _, titleDef in ipairs(Config.STUDENT_TITLES) do
	validTitleIds[titleDef.id] = true
end

local validUniformIds: { [string]: boolean } = {}
for _, uniformDef in ipairs(Config.UNIFORMS) do
	validUniformIds[uniformDef.id] = true
end

local started = false
local bindToCloseRegistered = false
local useMemoryFallback = false
local warnedFallback = false
local tokenCounter = 0

local removingConn: RBXScriptConnection? = nil
local storesByNamespace: { [string]: DataStore } = {}
local cachesByNamespace: { [string]: { [number]: any } } = {}
local dirtyByNamespace: { [string]: { [number]: boolean } } = {}
local lockTokensByNamespace: { [string]: { [number]: string } } = {}
local lastSaveAtByNamespace: { [string]: { [number]: number } } = {}
local scheduledFlushByNamespace: { [string]: { [number]: boolean } } = {}
local loadingByNamespace: { [string]: { [number]: boolean } } = {}
local releasingUsers: { [number]: boolean } = {}
local preReleaseFlushHooks: { (userId: number) -> () } = {}
local memoryEnvelopesByNamespace: { [string]: { [number]: StoredEnvelope } } = {}

local DataPersistenceService = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function normalizeUserId(userId: number): number
	if not isFiniteNumber(userId) then
		return 0
	end
	return math.floor(userId)
end

local function sanitizeNonNegativeInt(value: any, fallback: number?): number
	local defaultValue = fallback or 0
	if not isFiniteNumber(value) or value < 0 then
		return defaultValue
	end
	return math.floor(value)
end

local function sanitizePositiveInt(value: any, fallback: number): number
	if not isFiniteNumber(value) or value < 1 then
		return fallback
	end
	return math.floor(value)
end

local function sanitizeOptionalNonNegativeInt(value: any): number?
	if not isFiniteNumber(value) or value < 0 then
		return nil
	end
	return math.floor(value)
end

local function sanitizeClampedInt(
	value: any,
	minValue: number,
	maxValue: number,
	fallback: number
): number
	if not isFiniteNumber(value) then
		return fallback
	end
	local floored = math.floor(value)
	if floored < minValue then
		return minValue
	end
	if floored > maxValue then
		return maxValue
	end
	return floored
end

local function isValidProfileKey(value: any): boolean
	return type(value) == "string" and value ~= "" and #value <= MAX_PROFILE_STRING_LENGTH
end

local function sanitizeQuantityBag(
	raw: any,
	maxEntries: number,
	maxQty: number
): { [string]: number }
	local out: { [string]: number } = {}
	if type(raw) ~= "table" then
		return out
	end
	local count = 0
	for key, qty in pairs(raw) do
		if count >= maxEntries then
			break
		end
		if isValidProfileKey(key) then
			out[key] = sanitizeClampedInt(qty, 0, maxQty, 0)
			count += 1
		end
	end
	return out
end

local function makeDefaultFarmPlots(): {
	{
		cropId: string?,
		plantedAt: number?,
		watered: boolean,
		readyAt: number?,
	}
}
	local plots: {
		{
			cropId: string?,
			plantedAt: number?,
			watered: boolean,
			readyAt: number?,
		}
	} = {}
	for i = 1, MAX_FARM_PLOTS do
		plots[i] = {
			cropId = nil,
			plantedAt = nil,
			watered = false,
			readyAt = nil,
		}
	end
	return plots
end

local function sanitizeStringList(raw: any, maxEntries: number): { string }
	local out: { string } = {}
	local seen: { [string]: boolean } = {}
	if type(raw) ~= "table" then
		return out
	end
	for _, entry in ipairs(raw) do
		if #out >= maxEntries then
			break
		end
		if isValidProfileKey(entry) and not seen[entry] then
			seen[entry] = true
			table.insert(out, entry)
		end
	end
	return out
end

local function sanitizeMissionStatus(value: any): Types.SecretMissionStatus
	if
		value == "undiscovered"
		or value == "active"
		or value == "completed"
		or value == "claimed"
	then
		return value
	end
	return "undiscovered"
end

local function sanitizeClubId(value: any): Types.ClubId?
	if
		value == "pramuka"
		or value == "sains_mipa"
		or value == "seni_karawitan"
		or value == "olahraga"
	then
		return value
	end
	return nil
end

local function sanitizeClubRank(value: any): Types.ClubRankId
	if value == "anggota" or value == "pengurus" or value == "kapten" then
		return value
	end
	return "anggota"
end

local function sanitizeNpcAffinityTier(value: any): Types.NpcAffinityTier
	if value == "kenal" or value == "akrab" or value == "sahabat" or value == "keluarga" then
		return value
	end
	return "kenal"
end

local function sanitizeBoundedString(value: any, maxLength: number): string
	if type(value) ~= "string" then
		return ""
	end
	if #value <= maxLength then
		return value
	end
	local cut = maxLength
	-- Step back past UTF-8 continuation bytes (10xxxxxx) so truncation stays valid UTF-8.
	while cut > 0 and bit32.band(string.byte(value, cut + 1), 0xC0) == 0x80 do
		cut -= 1
	end
	return string.sub(value, 1, cut)
end

local function sanitizeDayFlagMap(raw: any, maxEntries: number): { [string]: boolean }
	local out: { [string]: boolean } = {}
	if type(raw) ~= "table" then
		return out
	end
	local count = 0
	for dayKey, flag in pairs(raw) do
		if count >= maxEntries then
			break
		end
		if isValidProfileKey(dayKey) and flag == true then
			out[dayKey] = true
			count += 1
		end
	end
	return out
end

local function deepClone(value: any, seen: { [any]: any }?): any
	if type(value) ~= "table" then
		return value
	end

	local visited = seen or {}
	if visited[value] ~= nil then
		return visited[value]
	end

	local copy: { [any]: any } = {}
	visited[value] = copy
	for k, v in pairs(value) do
		local clonedKey = if type(k) == "table" then deepClone(k, visited) else k
		copy[clonedKey] = deepClone(v, visited)
	end
	return copy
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

local function enableMemoryFallback(reason: string): ()
	useMemoryFallback = true
	if not warnedFallback then
		warnedFallback = true
		warn(
			string.format(
				"[DataPersistenceService] DataStore tidak tersedia (%s). "
					.. "Beralih ke penyimpanan in-memory.",
				reason
			)
		)
	end
end

local function getNamespaceMap<T>(
	container: { [string]: { [number]: T } },
	namespace: string
): { [number]: T }
	local bucket = container[namespace]
	if bucket == nil then
		bucket = {}
		container[namespace] = bucket
	end
	return bucket
end

local function getStore(namespace: string): DataStore?
	if useMemoryFallback then
		return nil
	end

	local cachedStore = storesByNamespace[namespace]
	if cachedStore ~= nil then
		return cachedStore
	end

	local storeName = Config.DATASTORE_NAME .. "_V2_" .. namespace
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(storeName)
	end)

	if ok and result ~= nil then
		storesByNamespace[namespace] = result
		return result
	end

	enableMemoryFallback(tostring(result))
	return nil
end

local function getRecordKey(namespace: string, userId: number): string
	return string.format("%s_%d", namespace, userId)
end

local function generateLockToken(): string
	tokenCounter += 1
	local ok, guid = pcall(function()
		return HttpService:GenerateGUID(false)
	end)
	if ok and type(guid) == "string" and guid ~= "" then
		return guid
	end
	return string.format("%s_%d_%d", CURRENT_JOB_ID, os.time(), tokenCounter)
end

local function getOrCreateLockToken(namespace: string, userId: number): string
	local tokens = getNamespaceMap(lockTokensByNamespace, namespace)
	local existing = tokens[userId]
	if existing ~= nil and existing ~= "" then
		return existing
	end
	local token = generateLockToken()
	tokens[userId] = token
	return token
end

local function isEnvelope(raw: any): boolean
	return type(raw) == "table" and raw.data ~= nil and type(raw.schemaVersion) == "number"
end

local function isLockHeldByOther(lock: any, ownToken: string, now: number): boolean
	if type(lock) ~= "table" then
		return false
	end
	local expiresAt = lock.expiresAt
	if not isFiniteNumber(expiresAt) or expiresAt <= now then
		return false
	end
	local lockToken = lock.token
	if type(lockToken) == "string" and lockToken == ownToken then
		return false
	end
	local lockJobId = lock.jobId
	if CURRENT_JOB_ID ~= "" and type(lockJobId) == "string" and lockJobId == CURRENT_JOB_ID then
		return false
	end
	return true
end

local function makeLock(ownToken: string, now: number): LockInfo
	return {
		jobId = CURRENT_JOB_ID,
		token = ownToken,
		expiresAt = now + LOCK_TTL_SECONDS,
	}
end

local function inferSchemaVersion(value: any, fallbackVersion: number): number
	if
		type(value) == "table"
		and isFiniteNumber(value.schemaVersion)
		and value.schemaVersion >= 1
	then
		return math.floor(value.schemaVersion)
	end
	return fallbackVersion
end

local function getMemoryEnvelope(namespace: string, userId: number): StoredEnvelope?
	local bucket = memoryEnvelopesByNamespace[namespace]
	if bucket == nil then
		return nil
	end
	return bucket[userId]
end

local function setMemoryEnvelope(namespace: string, userId: number, envelope: StoredEnvelope): ()
	local bucket = getNamespaceMap(memoryEnvelopesByNamespace, namespace)
	bucket[userId] = deepClone(envelope)
end

local function runUpdateAsyncWithRetry(
	namespace: string,
	userId: number,
	ownToken: string,
	allowLockTakeoverOnLast: boolean,
	transformEnvelope: (raw: any, forceTakeover: boolean) -> (boolean, StoredEnvelope?, any)
): StoreUpdateResult
	local store = getStore(namespace)
	if store == nil then
		return {
			ok = false,
			value = nil,
			conflict = false,
			apiDisabled = true,
			err = "memory fallback active",
		}
	end

	local key = getRecordKey(namespace, userId)
	local lastErr: string? = nil
	local lastConflict = false

	for attempt = 0, MAX_RETRIES do
		local forceTakeover = allowLockTakeoverOnLast and attempt == MAX_RETRIES
		local capturedValue: any = nil
		local sawConflict = false

		local ok, err = pcall(function()
			store:UpdateAsync(key, function(existing: any)
				local shouldWrite, nextEnvelope, resultValue =
					transformEnvelope(existing, forceTakeover)
				capturedValue = resultValue
				if not shouldWrite or nextEnvelope == nil then
					sawConflict = true
					return nil
				end
				return nextEnvelope
			end)
		end)

		if ok and not sawConflict then
			return {
				ok = true,
				value = capturedValue,
				conflict = false,
				apiDisabled = false,
				err = nil,
			}
		end

		if not ok then
			local errText = tostring(err)
			lastErr = errText
			lastConflict = false
			if isApiAccessDisabledError(errText) then
				enableMemoryFallback(errText)
				return {
					ok = false,
					value = nil,
					conflict = false,
					apiDisabled = true,
					err = errText,
				}
			end
		else
			lastConflict = true
			lastErr = "session lock conflict"
		end

		if attempt < MAX_RETRIES then
			task.wait(RETRY_BASE_SECONDS * (2 ^ attempt))
		end
	end

	if lastConflict then
		warn(
			string.format(
				"[DataPersistenceService] Konflik kunci sesi (%s/%d, token=%s).",
				namespace,
				userId,
				ownToken
			)
		)
	end

	return {
		ok = false,
		value = nil,
		conflict = lastConflict,
		apiDisabled = false,
		err = lastErr,
	}
end

local function extractDataWithMigration(
	raw: any,
	defaultFactory: () -> any,
	migrateFn: ((any) -> any)?
): (any, number)
	if raw == nil then
		local initial = defaultFactory()
		return initial, inferSchemaVersion(initial, DEFAULT_SCHEMA_VERSION)
	end

	if isEnvelope(raw) then
		local data = deepClone(raw.data)
		local version = sanitizePositiveInt(raw.schemaVersion, DEFAULT_SCHEMA_VERSION)
		-- Upgrade v1-v4 envelopes to v5 on load so cache & DataStore share the new schema.
		if migrateFn ~= nil and version < PROFILE_V5_SCHEMA_VERSION then
			local ok, migrated = pcall(migrateFn, data)
			if ok and migrated ~= nil then
				return migrated, inferSchemaVersion(migrated, version)
			end
			warn(
				string.format(
					"[DataPersistenceService] Migrasi v%d gagal (%s). "
						.. "Menggunakan data apa adanya.",
					version,
					tostring(migrated)
				)
			)
		end
		return data, version
	end

	local legacyData = deepClone(raw)
	if migrateFn ~= nil then
		local ok, migrated = pcall(migrateFn, legacyData)
		if ok and migrated ~= nil then
			return migrated, inferSchemaVersion(migrated, PROFILE_V5_SCHEMA_VERSION)
		end
		warn(
			string.format(
				"[DataPersistenceService] Migrasi v1 gagal (%s). Menggunakan default.",
				tostring(migrated)
			)
		)
		local fallbackData = defaultFactory()
		return fallbackData, inferSchemaVersion(fallbackData, DEFAULT_SCHEMA_VERSION)
	end

	return legacyData, inferSchemaVersion(legacyData, DEFAULT_SCHEMA_VERSION)
end

local function setCachedInternal(
	namespace: string,
	userId: number,
	value: any,
	isDirty: boolean
): ()
	local cacheBucket = getNamespaceMap(cachesByNamespace, namespace)
	cacheBucket[userId] = deepClone(value)
	local dirtyBucket = getNamespaceMap(dirtyByNamespace, namespace)
	dirtyBucket[userId] = isDirty
end

local function persistRecord(
	namespace: string,
	userId: number,
	value: any,
	releaseLock: boolean
): boolean
	local ownToken = getOrCreateLockToken(namespace, userId)
	local schemaVersion = inferSchemaVersion(value, DEFAULT_SCHEMA_VERSION)
	local clonedValue = deepClone(value)

	if useMemoryFallback or getStore(namespace) == nil then
		local envelope: StoredEnvelope = {
			data = clonedValue,
			schemaVersion = schemaVersion,
			lock = if releaseLock then nil else makeLock(ownToken, os.time()),
		}
		setMemoryEnvelope(namespace, userId, envelope)
		return true
	end

	local result = runUpdateAsyncWithRetry(
		namespace,
		userId,
		ownToken,
		false,
		function(existing: any, _forceTakeover: boolean)
			local now = os.time()
			if isEnvelope(existing) and isLockHeldByOther(existing.lock, ownToken, now) then
				return false, nil, nil
			end

			local nextLock: LockInfo? = if releaseLock then nil else makeLock(ownToken, now)
			local envelope: StoredEnvelope = {
				data = clonedValue,
				schemaVersion = schemaVersion,
				lock = nextLock,
			}
			return true, envelope, clonedValue
		end
	)

	if result.apiDisabled then
		local envelope: StoredEnvelope = {
			data = clonedValue,
			schemaVersion = schemaVersion,
			lock = if releaseLock then nil else makeLock(ownToken, os.time()),
		}
		setMemoryEnvelope(namespace, userId, envelope)
		return true
	end

	if result.ok then
		getNamespaceMap(lastSaveAtByNamespace, namespace)[userId] = os.clock()
	end
	return result.ok
end

local function scheduleLazyFlush(namespace: string, uid: number, delaySeconds: number): ()
	local scheduledBucket = getNamespaceMap(scheduledFlushByNamespace, namespace)
	if scheduledBucket[uid] then
		return
	end
	scheduledBucket[uid] = true
	task.delay(math.max(0.05, delaySeconds), function()
		scheduledBucket[uid] = nil
		local dirtyBucket = dirtyByNamespace[namespace]
		local cacheBucket = cachesByNamespace[namespace]
		if
			dirtyBucket == nil
			or cacheBucket == nil
			or dirtyBucket[uid] ~= true
			or cacheBucket[uid] == nil
		then
			return
		end
		local ok = persistRecord(namespace, uid, cacheBucket[uid], false)
		if ok then
			dirtyBucket[uid] = false
		end
	end)
end

local function flushUserInternal(userId: number, releaseLock: boolean, clearCache: boolean): ()
	local uid = normalizeUserId(userId)
	if uid == 0 then
		return
	end

	if releaseLock then
		releasingUsers[uid] = true
		for _, hook in ipairs(preReleaseFlushHooks) do
			local hookOk, hookErr = pcall(hook, uid)
			if not hookOk then
				warn(
					string.format(
						"[DataPersistenceService] Pre-release flush hook gagal (userId=%d): %s",
						uid,
						tostring(hookErr)
					)
				)
			end
		end
		releasingUsers[uid] = nil
	end

	for namespace, cacheBucket in pairs(cachesByNamespace) do
		local cached = cacheBucket[uid]
		local dirtyBucket = dirtyByNamespace[namespace]
		local isDirty = dirtyBucket ~= nil and dirtyBucket[uid] == true
		local tokenBucket = lockTokensByNamespace[namespace]
		local hasLock = tokenBucket ~= nil and tokenBucket[uid] ~= nil

		if cached ~= nil and (isDirty or (releaseLock and hasLock)) then
			local ok = persistRecord(namespace, uid, cached, releaseLock)
			if ok and dirtyBucket ~= nil then
				dirtyBucket[uid] = false
			end
		end

		if clearCache then
			cacheBucket[uid] = nil
			if dirtyBucket ~= nil then
				dirtyBucket[uid] = nil
			end
			if tokenBucket ~= nil then
				tokenBucket[uid] = nil
			end
			local lastSaveBucket = lastSaveAtByNamespace[namespace]
			if lastSaveBucket ~= nil then
				lastSaveBucket[uid] = nil
			end
			local scheduledBucket = scheduledFlushByNamespace[namespace]
			if scheduledBucket ~= nil then
				scheduledBucket[uid] = nil
			end
		end
	end
end

local function flushAllInternal(releaseLock: boolean): ()
	local userIdList: { number } = {}
	local seen: { [number]: boolean } = {}
	for _, cacheBucket in pairs(cachesByNamespace) do
		for uid in pairs(cacheBucket) do
			if not seen[uid] then
				seen[uid] = true
				table.insert(userIdList, uid)
			end
		end
	end

	local total = #userIdList
	if total == 0 then
		return
	end

	local remaining = total
	local deadline = os.clock() + BIND_TO_CLOSE_TIMEOUT_SECONDS
	local allDone = false

	for _, uid in ipairs(userIdList) do
		task.spawn(function()
			pcall(flushUserInternal, uid, releaseLock, false)
			remaining -= 1
			if remaining <= 0 then
				allDone = true
			end
		end)
	end

	while not allDone and os.clock() < deadline do
		task.wait(0.05)
	end

	if not allDone then
		warn(
			string.format(
				"[DataPersistenceService] flushAll melewati batas waktu (%ds), %d pemain tersisa.",
				BIND_TO_CLOSE_TIMEOUT_SECONDS,
				remaining
			)
		)
	end
end

function DataPersistenceService.registerPreReleaseFlush(fn: (userId: number) -> ()): ()
	if type(fn) ~= "function" then
		return
	end
	for _, existing in ipairs(preReleaseFlushHooks) do
		if existing == fn then
			return
		end
	end
	table.insert(preReleaseFlushHooks, fn)
end

function DataPersistenceService.isUsingMemoryFallback(): boolean
	return useMemoryFallback
end

function DataPersistenceService.start(): ()
	if started then
		return
	end
	started = true

	removingConn = Players.PlayerRemoving:Connect(function(player: Player)
		flushUserInternal(player.UserId, true, true)
	end)

	if not bindToCloseRegistered then
		bindToCloseRegistered = true
		game:BindToClose(function()
			flushAllInternal(true)
			if removingConn ~= nil then
				removingConn:Disconnect()
				removingConn = nil
			end
		end)
	end
end

function DataPersistenceService.load(
	namespace: string,
	userId: number,
	defaultFactory: () -> any,
	migrateFn: ((any) -> any)?
): any
	local uid = normalizeUserId(userId)
	local cachedBucket = getNamespaceMap(cachesByNamespace, namespace)
	if cachedBucket[uid] ~= nil then
		return deepClone(cachedBucket[uid])
	end

	local loadingBucket = getNamespaceMap(loadingByNamespace, namespace)
	local waitDeadline = os.clock() + LOAD_WAIT_TIMEOUT_SECONDS
	while loadingBucket[uid] == true and os.clock() < waitDeadline do
		task.wait(0.05)
		if cachedBucket[uid] ~= nil then
			return deepClone(cachedBucket[uid])
		end
	end
	if loadingBucket[uid] == true then
		return deepClone(defaultFactory())
	end

	loadingBucket[uid] = true
	local ok, loadedResult = pcall(function(): any
		if cachedBucket[uid] ~= nil then
			return deepClone(cachedBucket[uid])
		end

		local ownToken = getOrCreateLockToken(namespace, uid)

		if useMemoryFallback or getStore(namespace) == nil then
			local existing = getMemoryEnvelope(namespace, uid)
			local loaded, schemaVersion =
				extractDataWithMigration(existing, defaultFactory, migrateFn)
			setMemoryEnvelope(namespace, uid, {
				data = loaded,
				schemaVersion = schemaVersion,
				lock = makeLock(ownToken, os.time()),
			})
			setCachedInternal(namespace, uid, loaded, false)
			return deepClone(loaded)
		end

		local result = runUpdateAsyncWithRetry(
			namespace,
			uid,
			ownToken,
			false,
			function(existing: any, _forceTakeover: boolean)
				local now = os.time()
				if isEnvelope(existing) and isLockHeldByOther(existing.lock, ownToken, now) then
					return false, nil, nil
				end

				local loaded, schemaVersion =
					extractDataWithMigration(existing, defaultFactory, migrateFn)
				local nextEnvelope: StoredEnvelope = {
					data = deepClone(loaded),
					schemaVersion = schemaVersion,
					lock = makeLock(ownToken, now),
				}
				return true, nextEnvelope, loaded
			end
		)

		if result.ok then
			getNamespaceMap(lastSaveAtByNamespace, namespace)[uid] = os.clock()
			setCachedInternal(namespace, uid, result.value, false)
			return deepClone(result.value)
		end

		if result.apiDisabled then
			local existing = getMemoryEnvelope(namespace, uid)
			local loaded, schemaVersion =
				extractDataWithMigration(existing, defaultFactory, migrateFn)
			setMemoryEnvelope(namespace, uid, {
				data = loaded,
				schemaVersion = schemaVersion,
				lock = makeLock(ownToken, os.time()),
			})
			setCachedInternal(namespace, uid, loaded, false)
			return deepClone(loaded)
		end

		local fallbackData = defaultFactory()
		setCachedInternal(namespace, uid, fallbackData, false)
		return deepClone(fallbackData)
	end)
	loadingBucket[uid] = nil

	if not ok then
		error(loadedResult, 0)
	end
	return loadedResult
end

function DataPersistenceService.update(
	namespace: string,
	userId: number,
	transformFn: (any) -> any
): (boolean, any)
	local uid = normalizeUserId(userId)
	local ownToken = getOrCreateLockToken(namespace, uid)
	local cachedBucket = getNamespaceMap(cachesByNamespace, namespace)

	local function applyTransform(baseValue: any): any
		local draft = deepClone(baseValue)
		local updated = transformFn(draft)
		if updated == nil then
			return draft
		end
		return updated
	end

	if useMemoryFallback or getStore(namespace) == nil then
		local existing = getMemoryEnvelope(namespace, uid)
		local baseValue = if existing ~= nil
			then existing.data
			elseif cachedBucket[uid] ~= nil then cachedBucket[uid]
			else {}
		local nextValue = applyTransform(baseValue)
		local schemaVersion = inferSchemaVersion(nextValue, DEFAULT_SCHEMA_VERSION)
		setMemoryEnvelope(namespace, uid, {
			data = nextValue,
			schemaVersion = schemaVersion,
			lock = makeLock(ownToken, os.time()),
		})
		setCachedInternal(namespace, uid, nextValue, false)
		return true, deepClone(nextValue)
	end

	local result = runUpdateAsyncWithRetry(
		namespace,
		uid,
		ownToken,
		false,
		function(existing: any, _forceTakeover: boolean)
			local now = os.time()
			if isEnvelope(existing) and isLockHeldByOther(existing.lock, ownToken, now) then
				return false, nil, nil
			end

			local baseValue: any = nil
			if isEnvelope(existing) then
				baseValue = existing.data
			elseif existing ~= nil then
				baseValue = existing
			elseif cachedBucket[uid] ~= nil then
				baseValue = cachedBucket[uid]
			else
				baseValue = {}
			end

			local nextValue = applyTransform(baseValue)
			local schemaVersion = inferSchemaVersion(nextValue, DEFAULT_SCHEMA_VERSION)
			local nextEnvelope: StoredEnvelope = {
				data = deepClone(nextValue),
				schemaVersion = schemaVersion,
				lock = makeLock(ownToken, now),
			}
			return true, nextEnvelope, nextValue
		end
	)

	if result.ok then
		getNamespaceMap(lastSaveAtByNamespace, namespace)[uid] = os.clock()
		setCachedInternal(namespace, uid, result.value, false)
		return true, deepClone(result.value)
	end

	local localBase = if cachedBucket[uid] ~= nil then cachedBucket[uid] else {}
	if not result.apiDisabled then
		return false, deepClone(localBase)
	end

	local nextValue = applyTransform(localBase)
	local schemaVersion = inferSchemaVersion(nextValue, DEFAULT_SCHEMA_VERSION)
	setMemoryEnvelope(namespace, uid, {
		data = nextValue,
		schemaVersion = schemaVersion,
		lock = makeLock(ownToken, os.time()),
	})
	setCachedInternal(namespace, uid, nextValue, false)
	return true, deepClone(nextValue)
end

function DataPersistenceService.save(namespace: string, userId: number, value: any): boolean
	local uid = normalizeUserId(userId)
	if releasingUsers[uid] then
		setCachedInternal(namespace, uid, value, true)
		return true
	end

	local lastSaveBucket = getNamespaceMap(lastSaveAtByNamespace, namespace)
	local lastSaveAt = lastSaveBucket[uid]
	local now = os.clock()
	if
		not useMemoryFallback
		and getStore(namespace) ~= nil
		and lastSaveAt ~= nil
		and (now - lastSaveAt) < MIN_SAVE_INTERVAL_SEC
	then
		setCachedInternal(namespace, uid, value, true)
		scheduleLazyFlush(namespace, uid, MIN_SAVE_INTERVAL_SEC - (now - lastSaveAt))
		return true
	end

	local ok = persistRecord(namespace, uid, value, false)
	setCachedInternal(namespace, uid, value, not ok)
	return ok
end

function DataPersistenceService.getCached(namespace: string, userId: number): any?
	local uid = normalizeUserId(userId)
	local cacheBucket = cachesByNamespace[namespace]
	if cacheBucket == nil or cacheBucket[uid] == nil then
		return nil
	end
	return deepClone(cacheBucket[uid])
end

function DataPersistenceService.flushUser(userId: number): ()
	flushUserInternal(userId, false, false)
end

function DataPersistenceService.flushAll(): ()
	flushAllInternal(false)
end

function DataPersistenceService.getDefaultProfileV3(): Types.ProfileV3
	return {
		schemaVersion = PROFILE_V3_SCHEMA_VERSION,
		xp = 0,
		level = 1,
		title = DEFAULT_TITLE_ID,
		loginStreak = 0,
		lastLoginDay = "",
		ownedCosmetics = {
			[DEFAULT_BAG_ID] = true,
			[DEFAULT_SHOES_ID] = true,
			[DEFAULT_THEME_ID] = true,
		},
		equippedCosmetics = {
			bag = DEFAULT_BAG_ID,
			shoes = DEFAULT_SHOES_ID,
			theme = DEFAULT_THEME_ID,
		},
		duelWins = 0,
		duelLosses = 0,
		duelStreak = 0,
		tournamentWins = 0,
		totalTournaments = 0,
		unlockedTitles = {
			[DEFAULT_TITLE_ID] = true,
		},
		trophyIds = {},
		lockerTheme = DEFAULT_THEME_ID,
		lockerDecor = {},
		uniformPresets = {},
		storyChapter = 1,
		completedQuests = {},
		updatedAt = os.time(),
		secretMissions = {},
		fishing = {
			rodTier = 1,
			ownedRods = {},
			totalCaught = 0,
			fishBag = {},
			bestSpeciesId = nil,
		},
		club = {
			clubId = nil,
			joinedAt = 0,
			lastSwitchAt = 0,
			totalPoints = 0,
			weeklyPoints = 0,
			weekId = "",
			rank = "anggota",
			unlockedPins = {},
		},
		miniGames = {},
		gotongRoyong = {
			totalActions = 0,
			eventsCompleted = 0,
		},
		npcAffinity = {},
	}
end

function DataPersistenceService.getDefaultProfileV4(): Types.ProfileV4
	return {
		schemaVersion = PROFILE_V4_SCHEMA_VERSION,
		xp = 0,
		level = 1,
		title = DEFAULT_TITLE_ID,
		loginStreak = 0,
		lastLoginDay = "",
		ownedCosmetics = {
			[DEFAULT_BAG_ID] = true,
			[DEFAULT_SHOES_ID] = true,
			[DEFAULT_THEME_ID] = true,
		},
		equippedCosmetics = {
			bag = DEFAULT_BAG_ID,
			shoes = DEFAULT_SHOES_ID,
			theme = DEFAULT_THEME_ID,
		},
		duelWins = 0,
		duelLosses = 0,
		duelStreak = 0,
		tournamentWins = 0,
		totalTournaments = 0,
		unlockedTitles = {
			[DEFAULT_TITLE_ID] = true,
		},
		trophyIds = {},
		lockerTheme = DEFAULT_THEME_ID,
		lockerDecor = {},
		uniformPresets = {},
		storyChapter = 1,
		completedQuests = {},
		updatedAt = os.time(),
		secretMissions = {},
		fishing = {
			rodTier = 1,
			ownedRods = {},
			totalCaught = 0,
			fishBag = {},
			bestSpeciesId = nil,
		},
		club = {
			clubId = nil,
			joinedAt = 0,
			lastSwitchAt = 0,
			totalPoints = 0,
			weeklyPoints = 0,
			weekId = "",
			rank = "anggota",
			unlockedPins = {},
		},
		miniGames = {},
		gotongRoyong = {
			totalActions = 0,
			eventsCompleted = 0,
		},
		npcAffinity = {},
		farm = {
			plots = makeDefaultFarmPlots(),
			cropBag = {},
			totalHarvested = 0,
		},
		koperasi = {
			ownedIds = {},
			equippedId = nil,
		},
		kitchen = {
			dishBag = {},
			totalCooked = 0,
		},
		delivery = {
			completedCount = 0,
			combo = 0,
			lastCompletedAt = 0,
		},
	}
end

function DataPersistenceService.getDefaultProfileV5(): Types.ProfileV5
	return {
		schemaVersion = PROFILE_V5_SCHEMA_VERSION,
		xp = 0,
		level = 1,
		title = DEFAULT_TITLE_ID,
		loginStreak = 0,
		lastLoginDay = "",
		ownedCosmetics = {
			[DEFAULT_BAG_ID] = true,
			[DEFAULT_SHOES_ID] = true,
			[DEFAULT_THEME_ID] = true,
		},
		equippedCosmetics = {
			bag = DEFAULT_BAG_ID,
			shoes = DEFAULT_SHOES_ID,
			theme = DEFAULT_THEME_ID,
		},
		duelWins = 0,
		duelLosses = 0,
		duelStreak = 0,
		tournamentWins = 0,
		totalTournaments = 0,
		unlockedTitles = {
			[DEFAULT_TITLE_ID] = true,
		},
		trophyIds = {},
		lockerTheme = DEFAULT_THEME_ID,
		lockerDecor = {},
		uniformPresets = {},
		storyChapter = 1,
		completedQuests = {},
		updatedAt = os.time(),
		secretMissions = {},
		fishing = {
			rodTier = 1,
			ownedRods = {},
			totalCaught = 0,
			fishBag = {},
			bestSpeciesId = nil,
		},
		club = {
			clubId = nil,
			joinedAt = 0,
			lastSwitchAt = 0,
			totalPoints = 0,
			weeklyPoints = 0,
			weekId = "",
			rank = "anggota",
			unlockedPins = {},
		},
		miniGames = {},
		gotongRoyong = {
			totalActions = 0,
			eventsCompleted = 0,
		},
		npcAffinity = {},
		farm = {
			plots = makeDefaultFarmPlots(),
			cropBag = {},
			totalHarvested = 0,
		},
		koperasi = {
			ownedIds = {},
			equippedId = nil,
		},
		kitchen = {
			dishBag = {},
			totalCooked = 0,
		},
		delivery = {
			completedCount = 0,
			combo = 0,
			lastCompletedAt = 0,
		},
		npcMemory = {},
		newspaperReadDays = {},
		newspaperClueDays = {},
		dramaParticipation = {
			helpedCount = 0,
			eventsCompleted = 0,
		},
		mailInbox = {},
		birthdayClaims = {},
	}
end

function DataPersistenceService.createDefaultProfileV2(): Types.ProfileV2
	return DataPersistenceService.getDefaultProfileV5()
end

function DataPersistenceService.sanitizeProfileV2(raw: any): Types.ProfileV5
	local defaults = DataPersistenceService.getDefaultProfileV5()
	if type(raw) ~= "table" then
		return defaults
	end

	local maxLevel = Config.XP_LEVEL_CONFIG.maxLevel
	local level = sanitizePositiveInt(raw.level, 1)
	if level > maxLevel then
		level = maxLevel
	end

	local unlockedTitles: { [string]: boolean } = {
		[DEFAULT_TITLE_ID] = true,
	}
	if type(raw.unlockedTitles) == "table" then
		for titleId, owned in pairs(raw.unlockedTitles) do
			if type(titleId) == "string" and owned == true and validTitleIds[titleId] then
				unlockedTitles[titleId] = true
			end
		end
	end

	local title = DEFAULT_TITLE_ID
	if
		type(raw.title) == "string"
		and validTitleIds[raw.title]
		and unlockedTitles[raw.title] == true
	then
		title = raw.title
	end

	local ownedCosmetics: { [string]: boolean } = {
		[DEFAULT_BAG_ID] = true,
		[DEFAULT_SHOES_ID] = true,
		[DEFAULT_THEME_ID] = true,
	}
	if type(raw.ownedCosmetics) == "table" then
		for itemId, owned in pairs(raw.ownedCosmetics) do
			if type(itemId) == "string" and owned == true and cosmeticById[itemId] ~= nil then
				ownedCosmetics[itemId] = true
			end
		end
	end

	local equippedCosmetics: { [string]: string } = {}
	for category, defaultId in pairs(FREE_DEFAULT_COSMETICS) do
		equippedCosmetics[category] = defaultId
	end
	if type(raw.equippedCosmetics) == "table" then
		for category, itemId in pairs(raw.equippedCosmetics) do
			if type(category) == "string" and type(itemId) == "string" then
				local def = cosmeticById[itemId]
				if def ~= nil and def.category == category and ownedCosmetics[itemId] == true then
					equippedCosmetics[category] = itemId
				end
			end
		end
	end

	local lockerTheme = DEFAULT_THEME_ID
	if type(raw.lockerTheme) == "string" then
		local themeDef = cosmeticById[raw.lockerTheme]
		if
			themeDef ~= nil
			and themeDef.category == "theme"
			and ownedCosmetics[raw.lockerTheme] == true
		then
			lockerTheme = raw.lockerTheme
		end
	end

	local lockerDecor: { [string]: string } = {}
	local decorCount = 0
	if type(raw.lockerDecor) == "table" then
		for slotKey, decorId in pairs(raw.lockerDecor) do
			if decorCount >= MAX_LOCKER_DECOR_ENTRIES then
				break
			end
			if
				type(slotKey) == "string"
				and type(decorId) == "string"
				and slotKey ~= ""
				and #slotKey <= MAX_PROFILE_STRING_LENGTH
				and #decorId <= MAX_PROFILE_STRING_LENGTH
			then
				lockerDecor[slotKey] = decorId
				decorCount += 1
			end
		end
	end

	local trophyIds: { string } = {}
	local seenTrophies: { [string]: boolean } = {}
	if type(raw.trophyIds) == "table" then
		for _, trophyId in ipairs(raw.trophyIds) do
			if #trophyIds >= MAX_TROPHY_IDS then
				break
			end
			if
				type(trophyId) == "string"
				and trophyId ~= ""
				and #trophyId <= MAX_PROFILE_STRING_LENGTH
				and not seenTrophies[trophyId]
			then
				seenTrophies[trophyId] = true
				table.insert(trophyIds, trophyId)
			end
		end
	end

	local uniformPresets: { [string]: { uniformId: string, cosmetics: { [string]: string } } } = {}
	local presetCount = 0
	if type(raw.uniformPresets) == "table" then
		for presetId, preset in pairs(raw.uniformPresets) do
			if presetCount >= MAX_UNIFORM_PRESETS then
				break
			end
			if
				type(presetId) == "string"
				and presetId ~= ""
				and #presetId <= MAX_PROFILE_STRING_LENGTH
				and type(preset) == "table"
			then
				local uniformId = DEFAULT_UNIFORM_ID
				if
					type(preset.uniformId) == "string"
					and #preset.uniformId <= MAX_PROFILE_STRING_LENGTH
					and validUniformIds[preset.uniformId]
				then
					uniformId = preset.uniformId
				end

				local presetCosmetics: { [string]: string } = {}
				if type(preset.cosmetics) == "table" then
					for category, itemId in pairs(preset.cosmetics) do
						if
							type(category) == "string"
							and type(itemId) == "string"
							and #category <= MAX_PROFILE_STRING_LENGTH
							and #itemId <= MAX_PROFILE_STRING_LENGTH
						then
							local def = cosmeticById[itemId]
							if
								def ~= nil
								and def.category == category
								and ownedCosmetics[itemId] == true
							then
								presetCosmetics[category] = itemId
							end
						end
					end
				end

				uniformPresets[presetId] = {
					uniformId = uniformId,
					cosmetics = presetCosmetics,
				}
				presetCount += 1
			end
		end
	end

	local completedQuests: { [string]: boolean } = {}
	local completedQuestCount = 0
	if type(raw.completedQuests) == "table" then
		for questId, completed in pairs(raw.completedQuests) do
			if completedQuestCount >= MAX_COMPLETED_QUESTS then
				break
			end
			if type(questId) == "string" and questId ~= "" and completed == true then
				completedQuests[questId] = true
				completedQuestCount += 1
			end
		end
	end

	local secretMissions: {
		[string]: {
			status: Types.SecretMissionStatus,
			progress: number,
			discoveredAt: number?,
			completedAt: number?,
		},
	} = {}
	local missionCount = 0
	if type(raw.secretMissions) == "table" then
		for missionId, entry in pairs(raw.secretMissions) do
			if missionCount >= MAX_SECRET_MISSIONS then
				break
			end
			if isValidProfileKey(missionId) and type(entry) == "table" then
				secretMissions[missionId] = {
					status = sanitizeMissionStatus(entry.status),
					progress = sanitizeNonNegativeInt(entry.progress, 0),
					discoveredAt = sanitizeOptionalNonNegativeInt(entry.discoveredAt),
					completedAt = sanitizeOptionalNonNegativeInt(entry.completedAt),
				}
				missionCount += 1
			end
		end
	end

	local rawFishing = if type(raw.fishing) == "table" then raw.fishing else {}
	local fishBag =
		sanitizeQuantityBag(rawFishing.fishBag, MAX_FISH_BAG_ENTRIES, MAX_FISH_BAG_QTY)
	local bestSpeciesId: string? = if isValidProfileKey(rawFishing.bestSpeciesId)
		then rawFishing.bestSpeciesId
		else nil

	local rawClub = if type(raw.club) == "table" then raw.club else {}
	local clubWeekId = if isValidProfileKey(rawClub.weekId) then rawClub.weekId else ""

	local miniGames: { [string]: Types.MiniGameStatsEntry } = {}
	local miniGameCount = 0
	if type(raw.miniGames) == "table" then
		for gameId, stats in pairs(raw.miniGames) do
			if miniGameCount >= MAX_MINI_GAMES then
				break
			end
			if isValidProfileKey(gameId) and type(stats) == "table" then
				local lastPlayedDay = if isValidProfileKey(stats.lastPlayedDay)
					then stats.lastPlayedDay
					else ""
				miniGames[gameId] = {
					bestScore = sanitizeNonNegativeInt(stats.bestScore, 0),
					plays = sanitizeNonNegativeInt(stats.plays, 0),
					lastPlayedDay = lastPlayedDay,
					rewardsToday = sanitizeNonNegativeInt(stats.rewardsToday, 0),
				}
				miniGameCount += 1
			end
		end
	end

	local rawGotong = if type(raw.gotongRoyong) == "table" then raw.gotongRoyong else {}

	local npcAffinity: { [string]: number } = {}
	local affinityCount = 0
	if type(raw.npcAffinity) == "table" then
		for npcId, value in pairs(raw.npcAffinity) do
			if affinityCount >= MAX_NPC_AFFINITY then
				break
			end
			if isValidProfileKey(npcId) then
				npcAffinity[npcId] = sanitizeClampedInt(value, 0, MAX_NPC_AFFINITY_VALUE, 0)
				affinityCount += 1
			end
		end
	end

	local rawFarm = if type(raw.farm) == "table" then raw.farm else {}
	local rawPlots = if type(rawFarm.plots) == "table" then rawFarm.plots else {}
	local farmPlots = makeDefaultFarmPlots()
	for i = 1, MAX_FARM_PLOTS do
		local rawPlot = rawPlots[i]
		if type(rawPlot) == "table" then
			farmPlots[i] = {
				cropId = if isValidProfileKey(rawPlot.cropId) then rawPlot.cropId else nil,
				plantedAt = sanitizeOptionalNonNegativeInt(rawPlot.plantedAt),
				watered = rawPlot.watered == true,
				readyAt = sanitizeOptionalNonNegativeInt(rawPlot.readyAt),
			}
		end
	end
	local cropBag = sanitizeQuantityBag(rawFarm.cropBag, MAX_CROP_BAG_ENTRIES, MAX_CROP_BAG_QTY)

	local rawKoperasi = if type(raw.koperasi) == "table" then raw.koperasi else {}
	local koperasiEquippedId: string? = if isValidProfileKey(rawKoperasi.equippedId)
		then rawKoperasi.equippedId
		else nil

	local rawKitchen = if type(raw.kitchen) == "table" then raw.kitchen else {}
	local dishBag = sanitizeQuantityBag(rawKitchen.dishBag, MAX_DISH_BAG_ENTRIES, MAX_DISH_BAG_QTY)

	local rawDelivery = if type(raw.delivery) == "table" then raw.delivery else {}

	local npcMemory: { [string]: Types.NpcMemoryEntry } = {}
	local npcMemoryCount = 0
	if type(raw.npcMemory) == "table" then
		for npcId, entry in pairs(raw.npcMemory) do
			if npcMemoryCount >= MAX_NPC_MEMORY_ENTRIES then
				break
			end
			if isValidProfileKey(npcId) and type(entry) == "table" then
				npcMemory[npcId] = {
					affinity = sanitizeClampedInt(entry.affinity, 0, MAX_NPC_AFFINITY_VALUE, 0),
					tier = sanitizeNpcAffinityTier(entry.tier),
					talkCount = sanitizeNonNegativeInt(entry.talkCount, 0),
					lastTalkDay = sanitizeNonNegativeInt(entry.lastTalkDay, 0),
					lastTopic = sanitizeBoundedString(entry.lastTopic, MAX_PROFILE_STRING_LENGTH),
					lastGiftDay = sanitizeNonNegativeInt(entry.lastGiftDay, 0),
					giftsGiven = sanitizeNonNegativeInt(entry.giftsGiven, 0),
					birthdayClaimedCycle = sanitizeNonNegativeInt(entry.birthdayClaimedCycle, 0),
				}
				npcMemoryCount += 1
			end
		end
	end

	local newspaperReadDays = sanitizeDayFlagMap(raw.newspaperReadDays, MAX_NEWSPAPER_DAY_KEYS)
	local newspaperClueDays = sanitizeDayFlagMap(raw.newspaperClueDays, MAX_NEWSPAPER_DAY_KEYS)

	local rawDrama = if type(raw.dramaParticipation) == "table"
		then raw.dramaParticipation
		else {}

	local mailInbox: { Types.MailMessage } = {}
	local seenMailIds: { [string]: boolean } = {}
	if type(raw.mailInbox) == "table" then
		for _, entry in ipairs(raw.mailInbox) do
			if #mailInbox >= MAX_MAIL_INBOX_ENTRIES then
				break
			end
			if type(entry) == "table" then
				local msgId = entry.id
				if
					type(msgId) == "string"
					and msgId ~= ""
					and #msgId <= MAX_MAIL_STRING_LENGTH
					and not seenMailIds[msgId]
				then
					seenMailIds[msgId] = true
					local fromNpcId: string? = if type(entry.fromNpcId) == "string"
							and entry.fromNpcId ~= ""
							and #entry.fromNpcId <= MAX_MAIL_STRING_LENGTH
						then entry.fromNpcId
						else nil
					table.insert(mailInbox, {
						id = msgId,
						fromName = sanitizeBoundedString(entry.fromName, MAX_MAIL_STRING_LENGTH),
						fromNpcId = fromNpcId,
						presetId = sanitizeBoundedString(entry.presetId, MAX_MAIL_STRING_LENGTH),
						body = sanitizeBoundedString(entry.body, MAX_MAIL_STRING_LENGTH),
						rewardCoins = sanitizeNonNegativeInt(entry.rewardCoins, 0),
						rewardXp = sanitizeNonNegativeInt(entry.rewardXp, 0),
						sentAt = sanitizeNonNegativeInt(entry.sentAt, 0),
						claimed = entry.claimed == true,
					})
				end
			end
		end
	end

	local birthdayClaims: { [string]: number } = {}
	local birthdayClaimCount = 0
	if type(raw.birthdayClaims) == "table" then
		for npcId, cycle in pairs(raw.birthdayClaims) do
			if birthdayClaimCount >= MAX_BIRTHDAY_CLAIMS then
				break
			end
			if isValidProfileKey(npcId) then
				birthdayClaims[npcId] = sanitizeNonNegativeInt(cycle, 0)
				birthdayClaimCount += 1
			end
		end
	end

	return {
		schemaVersion = PROFILE_V5_SCHEMA_VERSION,
		xp = sanitizeNonNegativeInt(raw.xp, 0),
		level = level,
		title = title,
		loginStreak = sanitizeNonNegativeInt(raw.loginStreak, 0),
		lastLoginDay = if type(raw.lastLoginDay) == "string" then raw.lastLoginDay else "",
		ownedCosmetics = ownedCosmetics,
		equippedCosmetics = equippedCosmetics,
		duelWins = sanitizeNonNegativeInt(raw.duelWins, 0),
		duelLosses = sanitizeNonNegativeInt(raw.duelLosses, 0),
		duelStreak = sanitizeNonNegativeInt(raw.duelStreak, 0),
		tournamentWins = sanitizeNonNegativeInt(raw.tournamentWins, 0),
		totalTournaments = sanitizeNonNegativeInt(raw.totalTournaments, 0),
		unlockedTitles = unlockedTitles,
		trophyIds = trophyIds,
		lockerTheme = lockerTheme,
		lockerDecor = lockerDecor,
		uniformPresets = uniformPresets,
		storyChapter = sanitizePositiveInt(raw.storyChapter, 1),
		completedQuests = completedQuests,
		updatedAt = sanitizeNonNegativeInt(raw.updatedAt, os.time()),
		secretMissions = secretMissions,
		fishing = {
			rodTier = sanitizeClampedInt(rawFishing.rodTier, 1, MAX_ROD_TIER, 1),
			ownedRods = sanitizeStringList(rawFishing.ownedRods, MAX_OWNED_RODS),
			totalCaught = sanitizeNonNegativeInt(rawFishing.totalCaught, 0),
			fishBag = fishBag,
			bestSpeciesId = bestSpeciesId,
		},
		club = {
			clubId = sanitizeClubId(rawClub.clubId),
			joinedAt = sanitizeNonNegativeInt(rawClub.joinedAt, 0),
			lastSwitchAt = sanitizeNonNegativeInt(rawClub.lastSwitchAt, 0),
			totalPoints = sanitizeNonNegativeInt(rawClub.totalPoints, 0),
			weeklyPoints = sanitizeNonNegativeInt(rawClub.weeklyPoints, 0),
			weekId = clubWeekId,
			rank = sanitizeClubRank(rawClub.rank),
			unlockedPins = sanitizeStringList(rawClub.unlockedPins, MAX_CLUB_PINS),
		},
		miniGames = miniGames,
		gotongRoyong = {
			totalActions = sanitizeNonNegativeInt(rawGotong.totalActions, 0),
			eventsCompleted = sanitizeNonNegativeInt(rawGotong.eventsCompleted, 0),
		},
		npcAffinity = npcAffinity,
		farm = {
			plots = farmPlots,
			cropBag = cropBag,
			totalHarvested = sanitizeNonNegativeInt(rawFarm.totalHarvested, 0),
		},
		koperasi = {
			ownedIds = sanitizeStringList(rawKoperasi.ownedIds, MAX_KOPERASI_OWNED),
			equippedId = koperasiEquippedId,
		},
		kitchen = {
			dishBag = dishBag,
			totalCooked = sanitizeNonNegativeInt(rawKitchen.totalCooked, 0),
		},
		delivery = {
			completedCount = sanitizeNonNegativeInt(rawDelivery.completedCount, 0),
			combo = sanitizeClampedInt(rawDelivery.combo, 0, MAX_DELIVERY_COMBO, 0),
			lastCompletedAt = sanitizeNonNegativeInt(rawDelivery.lastCompletedAt, 0),
		},
		npcMemory = npcMemory,
		newspaperReadDays = newspaperReadDays,
		newspaperClueDays = newspaperClueDays,
		dramaParticipation = {
			helpedCount = sanitizeNonNegativeInt(rawDrama.helpedCount, 0),
			eventsCompleted = sanitizeNonNegativeInt(rawDrama.eventsCompleted, 0),
		},
		mailInbox = mailInbox,
		birthdayClaims = birthdayClaims,
	}
end

local function updateProfileRecord(
	userId: number,
	transformFn: (Types.ProfileV5) -> any
): (boolean, Types.ProfileV5)
	local ok, updated = DataPersistenceService.update(
		PROFILE_V2_NAMESPACE,
		userId,
		function(current: any)
			local draft = DataPersistenceService.sanitizeProfileV2(current)
			local transformed = transformFn(deepClone(draft))
			local sanitized = DataPersistenceService.sanitizeProfileV2(transformed)
			sanitized.updatedAt = os.time()
			return sanitized
		end
	)
	return ok, DataPersistenceService.sanitizeProfileV2(updated)
end

function DataPersistenceService.getProfileV2(userId: number): Types.ProfileV2
	local raw = DataPersistenceService.load(
		PROFILE_V2_NAMESPACE,
		userId,
		function()
			return DataPersistenceService.getDefaultProfileV5()
		end,
		function(legacy: any)
			return DataPersistenceService.sanitizeProfileV2(legacy)
		end
	)
	return DataPersistenceService.sanitizeProfileV2(raw)
end

function DataPersistenceService.updateProfileV2(
	userId: number,
	transformFn: (Types.ProfileV2) -> Types.ProfileV2
): (boolean, Types.ProfileV2)
	return updateProfileRecord(userId, function(draft: Types.ProfileV5)
		return transformFn(draft)
	end)
end

function DataPersistenceService.updateProfileV3(
	userId: number,
	transformFn: (Types.ProfileV3) -> Types.ProfileV3
): (boolean, Types.ProfileV3)
	return updateProfileRecord(userId, function(draft: Types.ProfileV5)
		return transformFn(draft)
	end)
end

function DataPersistenceService.updateProfileV4(
	userId: number,
	transformFn: (Types.ProfileV4) -> Types.ProfileV4
): (boolean, Types.ProfileV4)
	return updateProfileRecord(userId, function(draft: Types.ProfileV5)
		return transformFn(draft)
	end)
end

function DataPersistenceService.updateProfileV5(
	userId: number,
	transformFn: (Types.ProfileV5) -> Types.ProfileV5
): (boolean, Types.ProfileV5)
	return updateProfileRecord(userId, transformFn)
end

return DataPersistenceService
