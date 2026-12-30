--!strict

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local PROFILE_V2_NAMESPACE = "profile_v2"
local PROFILE_V2_SCHEMA_VERSION = 2
local DEFAULT_SCHEMA_VERSION = 1

local LOCK_TTL_SECONDS = 120
local MAX_RETRIES = 3
local RETRY_BASE_SECONDS = 0.25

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
		return data, version
	end

	local legacyData = deepClone(raw)
	if migrateFn ~= nil then
		local ok, migrated = pcall(migrateFn, legacyData)
		if ok and migrated ~= nil then
			return migrated, inferSchemaVersion(migrated, PROFILE_V2_SCHEMA_VERSION)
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
		true,
		function(existing: any, forceTakeover: boolean)
			local now = os.time()
			if
				not forceTakeover
				and isEnvelope(existing)
				and isLockHeldByOther(existing.lock, ownToken, now)
			then
				return false, nil, nil
			end

			local nextLock: LockInfo? = nil
			if not releaseLock then
				nextLock = makeLock(ownToken, now)
			elseif isEnvelope(existing) and isLockHeldByOther(existing.lock, ownToken, now) then
				nextLock = existing.lock
			end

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

	return result.ok
end

local function flushUserInternal(userId: number, releaseLock: boolean, clearCache: boolean): ()
	local uid = normalizeUserId(userId)
	if uid == 0 then
		return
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
		end
	end
end

local function flushAllInternal(releaseLock: boolean): ()
	local userIds: { [number]: boolean } = {}
	for _, cacheBucket in pairs(cachesByNamespace) do
		for uid in pairs(cacheBucket) do
			userIds[uid] = true
		end
	end

	for uid in pairs(userIds) do
		flushUserInternal(uid, releaseLock, false)
	end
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

	local ownToken = getOrCreateLockToken(namespace, uid)

	if useMemoryFallback or getStore(namespace) == nil then
		local existing = getMemoryEnvelope(namespace, uid)
		local loaded, schemaVersion = extractDataWithMigration(existing, defaultFactory, migrateFn)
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
		true,
		function(existing: any, forceTakeover: boolean)
			local now = os.time()
			if
				not forceTakeover
				and isEnvelope(existing)
				and isLockHeldByOther(existing.lock, ownToken, now)
			then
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
		setCachedInternal(namespace, uid, result.value, false)
		return deepClone(result.value)
	end

	if result.apiDisabled then
		local existing = getMemoryEnvelope(namespace, uid)
		local loaded, schemaVersion = extractDataWithMigration(existing, defaultFactory, migrateFn)
		setMemoryEnvelope(namespace, uid, {
			data = loaded,
			schemaVersion = schemaVersion,
			lock = makeLock(ownToken, os.time()),
		})
		setCachedInternal(namespace, uid, loaded, false)
		return deepClone(loaded)
	end

	local fallbackData = defaultFactory()
	setCachedInternal(namespace, uid, fallbackData, true)
	return deepClone(fallbackData)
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
		true,
		function(existing: any, forceTakeover: boolean)
			local now = os.time()
			if
				not forceTakeover
				and isEnvelope(existing)
				and isLockHeldByOther(existing.lock, ownToken, now)
			then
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
		setCachedInternal(namespace, uid, result.value, false)
		return true, deepClone(result.value)
	end

	local localBase = if cachedBucket[uid] ~= nil then cachedBucket[uid] else {}
	local nextValue = applyTransform(localBase)
	local schemaVersion = inferSchemaVersion(nextValue, DEFAULT_SCHEMA_VERSION)
	if result.apiDisabled then
		setMemoryEnvelope(namespace, uid, {
			data = nextValue,
			schemaVersion = schemaVersion,
			lock = makeLock(ownToken, os.time()),
		})
		setCachedInternal(namespace, uid, nextValue, false)
		return true, deepClone(nextValue)
	end

	setCachedInternal(namespace, uid, nextValue, true)
	return false, deepClone(nextValue)
end

function DataPersistenceService.save(namespace: string, userId: number, value: any): boolean
	local uid = normalizeUserId(userId)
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

function DataPersistenceService.createDefaultProfileV2(): Types.ProfileV2
	return {
		schemaVersion = PROFILE_V2_SCHEMA_VERSION,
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
	}
end

function DataPersistenceService.sanitizeProfileV2(raw: any): Types.ProfileV2
	local defaults = DataPersistenceService.createDefaultProfileV2()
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
	if type(raw.lockerDecor) == "table" then
		for slotKey, decorId in pairs(raw.lockerDecor) do
			if type(slotKey) == "string" and type(decorId) == "string" and slotKey ~= "" then
				lockerDecor[slotKey] = decorId
			end
		end
	end

	local trophyIds: { string } = {}
	local seenTrophies: { [string]: boolean } = {}
	if type(raw.trophyIds) == "table" then
		for _, trophyId in ipairs(raw.trophyIds) do
			if type(trophyId) == "string" and trophyId ~= "" and not seenTrophies[trophyId] then
				seenTrophies[trophyId] = true
				table.insert(trophyIds, trophyId)
			end
		end
	end

	local uniformPresets: { [string]: { uniformId: string, cosmetics: { [string]: string } } } = {}
	if type(raw.uniformPresets) == "table" then
		for presetId, preset in pairs(raw.uniformPresets) do
			if type(presetId) == "string" and presetId ~= "" and type(preset) == "table" then
				local uniformId = DEFAULT_UNIFORM_ID
				if type(preset.uniformId) == "string" and validUniformIds[preset.uniformId] then
					uniformId = preset.uniformId
				end

				local presetCosmetics: { [string]: string } = {}
				if type(preset.cosmetics) == "table" then
					for category, itemId in pairs(preset.cosmetics) do
						if type(category) == "string" and type(itemId) == "string" then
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
			end
		end
	end

	local completedQuests: { [string]: boolean } = {}
	if type(raw.completedQuests) == "table" then
		for questId, completed in pairs(raw.completedQuests) do
			if type(questId) == "string" and questId ~= "" and completed == true then
				completedQuests[questId] = true
			end
		end
	end

	return {
		schemaVersion = PROFILE_V2_SCHEMA_VERSION,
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
	}
end

function DataPersistenceService.getProfileV2(userId: number): Types.ProfileV2
	local raw = DataPersistenceService.load(
		PROFILE_V2_NAMESPACE,
		userId,
		function()
			return DataPersistenceService.createDefaultProfileV2()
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

return DataPersistenceService
