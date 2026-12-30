--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

type DataPersistenceServiceLike = {
	load: (
		namespace: string,
		userId: number,
		defaultFactory: () -> any,
		migrateFn: ((any) -> any)?
	) -> any,
	update: (namespace: string, userId: number, transformFn: (any) -> any) -> (boolean, any),
	save: ((namespace: string, userId: number, value: any) -> boolean)?,
	flushUser: ((userId: number) -> ())?,
	registerPreReleaseFlush: ((fn: (userId: number) -> ()) -> ())?,
}

type CanteenServiceLike = {
	getEffectivePrice: (userId: number, itemId: string) -> number?,
}

local PERSISTENCE_NAMESPACE = "economy"
local STARTING_COINS = 20
local DEFAULT_UNIFORM: Types.UniformId = "merah_putih"
local LOAD_WAIT_TIMEOUT_SECONDS = 5

local canteenById: { [string]: Config.CanteenItemDef } = {}
for _, item in ipairs(Config.CANTEEN_MENU) do
	canteenById[item.id] = item
end

local uniformById: { [string]: Config.UniformDef } = {}
for _, uniform in ipairs(Config.UNIFORMS) do
	uniformById[uniform.id] = uniform
end

local started = false
local bindToCloseRegistered = false
local preReleaseRegistered = false
local useMemoryFallback = false
local warnedFallback = false
local dataStore: DataStore? = nil
local persistenceService: DataPersistenceServiceLike? = nil
local persistenceLookupFailed = false
local canteenService: CanteenServiceLike? = nil
local canteenLookupFailed = false

local profiles: { [number]: Types.EconomyProfile } = {}
local loadedUsers: { [number]: boolean } = {}
local loadingUsers: { [number]: boolean } = {}
local dirtyUsers: { [number]: boolean } = {}
local activityCooldowns: { [number]: { [string]: number } } = {}
local removingConn: RBXScriptConnection? = nil

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function sanitizeUserId(userId: any): number?
	if not isFiniteNumber(userId) then
		return nil
	end
	return math.floor(userId)
end

local function sanitizeNonNegativeInt(value: any): number
	if not isFiniteNumber(value) or value <= 0 then
		return 0
	end
	return math.floor(value)
end

local function isNonNegativeInt(value: any): boolean
	return isFiniteNumber(value) and value >= 0 and math.floor(value) == value
end

local function getPersistenceService(): DataPersistenceServiceLike?
	if persistenceService ~= nil then
		return persistenceService
	end
	if persistenceLookupFailed then
		return nil
	end

	local parent = script.Parent
	if parent == nil then
		return nil
	end

	local moduleScript = parent:FindFirstChild("DataPersistenceService")
	if moduleScript == nil or not moduleScript:IsA("ModuleScript") then
		return nil
	end

	local ok, loaded = pcall(require, moduleScript)
	if
		ok
		and type(loaded) == "table"
		and type((loaded :: any).load) == "function"
		and type((loaded :: any).update) == "function"
	then
		persistenceService = loaded :: DataPersistenceServiceLike
		return persistenceService
	end

	persistenceLookupFailed = true
	return nil
end

local function getCanteenService(): CanteenServiceLike?
	if canteenService ~= nil then
		return canteenService
	end
	if canteenLookupFailed then
		return nil
	end

	local parent = script.Parent
	if parent == nil then
		return nil
	end

	local moduleScript = parent:FindFirstChild("CanteenService")
	if moduleScript == nil or not moduleScript:IsA("ModuleScript") then
		return nil
	end

	local ok, loaded = pcall(require, moduleScript)
	if
		ok
		and type(loaded) == "table"
		and type((loaded :: any).getEffectivePrice) == "function"
	then
		canteenService = loaded :: CanteenServiceLike
		return canteenService
	end

	canteenLookupFailed = true
	return nil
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
				"[EconomyService] DataStore tidak tersedia (%s). Menggunakan penyimpanan in-memory sementara.",
				reason
			)
		)
	end
end

local function getStoreName(): string
	return Config.DATASTORE_NAME .. "_Economy"
end

local function getStore(): DataStore?
	if useMemoryFallback then
		return nil
	end

	if dataStore ~= nil then
		return dataStore
	end

	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(getStoreName())
	end)

	if ok and result ~= nil then
		dataStore = result
		return dataStore
	end

	enableMemoryFallback(tostring(result))
	return nil
end

local function getProfileKey(userId: number): string
	return "economy_" .. tostring(userId)
end

local function createDefaultProfile(): Types.EconomyProfile
	return {
		coins = STARTING_COINS,
		disciplineStars = 0,
		ownedUniforms = {
			merah_putih = true,
		},
		equippedUniform = DEFAULT_UNIFORM,
		snacksBought = 0,
	}
end

local function cloneProfile(profile: Types.EconomyProfile): Types.EconomyProfile
	local ownedCopy: { [string]: boolean } = {}
	for uniformId, owned in pairs(profile.ownedUniforms) do
		if owned then
			ownedCopy[uniformId] = true
		end
	end
	ownedCopy[DEFAULT_UNIFORM] = true

	return {
		coins = profile.coins,
		disciplineStars = profile.disciplineStars,
		ownedUniforms = ownedCopy,
		equippedUniform = profile.equippedUniform,
		snacksBought = profile.snacksBought,
	}
end

local function sanitizeProfile(raw: any): Types.EconomyProfile
	local clean = createDefaultProfile()
	if type(raw) ~= "table" then
		return clean
	end

	if isFiniteNumber(raw.coins) and raw.coins >= 0 then
		clean.coins = math.floor(raw.coins)
	end

	if isFiniteNumber(raw.disciplineStars) and raw.disciplineStars >= 0 then
		clean.disciplineStars = math.floor(raw.disciplineStars)
	end

	if isFiniteNumber(raw.snacksBought) and raw.snacksBought >= 0 then
		clean.snacksBought = math.floor(raw.snacksBought)
	end

	if type(raw.ownedUniforms) == "table" then
		for uniformId, owned in pairs(raw.ownedUniforms) do
			if type(uniformId) == "string" and uniformById[uniformId] ~= nil and owned == true then
				clean.ownedUniforms[uniformId] = true
			end
		end
	end
	clean.ownedUniforms[DEFAULT_UNIFORM] = true

	if
		type(raw.equippedUniform) == "string"
		and uniformById[raw.equippedUniform] ~= nil
		and clean.ownedUniforms[raw.equippedUniform] == true
	then
		clean.equippedUniform = raw.equippedUniform :: Types.UniformId
	else
		clean.equippedUniform = DEFAULT_UNIFORM
	end

	return clean
end

local function ensureProfile(userId: number): Types.EconomyProfile
	local existing = profiles[userId]
	if existing ~= nil then
		return existing
	end

	local waitDeadline = os.clock() + LOAD_WAIT_TIMEOUT_SECONDS
	while loadingUsers[userId] == true and os.clock() < waitDeadline do
		task.wait(0.05)
		local loaded = profiles[userId]
		if loaded ~= nil then
			return loaded
		end
	end
	if loadingUsers[userId] == true then
		return createDefaultProfile()
	end

	local profile = createDefaultProfile()
	if not loadedUsers[userId] then
		loadingUsers[userId] = true
		local persistence = getPersistenceService()
		if persistence ~= nil then
			local ok, rawOrErr = pcall(
				persistence.load,
				PERSISTENCE_NAMESPACE,
				userId,
				createDefaultProfile,
				sanitizeProfile
			)
			if ok then
				profile = sanitizeProfile(rawOrErr)
			else
				warn(
					string.format(
						"[EconomyService] Gagal memuat via DataPersistenceService userId=%d: %s",
						userId,
						tostring(rawOrErr)
					)
				)
			end
		else
			local store = getStore()
			if store ~= nil then
				local ok, rawOrErr = pcall(function()
					return store:GetAsync(getProfileKey(userId))
				end)
				if ok then
					profile = sanitizeProfile(rawOrErr)
				else
					local errText = tostring(rawOrErr)
					if isApiAccessDisabledError(errText) then
						enableMemoryFallback(errText)
					else
						warn(
							string.format(
								"[EconomyService] Gagal memuat data userId=%d: %s",
								userId,
								errText
							)
						)
					end
				end
			end
		end
		loadedUsers[userId] = true
		profiles[userId] = profile
		loadingUsers[userId] = nil
		return profile
	end

	profiles[userId] = profile
	return profile
end

local function persistProfile(userId: number): boolean
	local profile = profiles[userId]
	if profile == nil then
		dirtyUsers[userId] = nil
		return true
	end

	local snapshot = cloneProfile(profile)
	local persistence = getPersistenceService()
	if persistence ~= nil then
		local saveFn = persistence.save
		if saveFn ~= nil then
			local ok, savedOrErr = pcall(saveFn, PERSISTENCE_NAMESPACE, userId, snapshot)
			if ok and savedOrErr ~= false then
				dirtyUsers[userId] = nil
				return true
			end
			warn(
				string.format(
					"[EconomyService] Gagal menyimpan via DataPersistenceService userId=%d: %s",
					userId,
					tostring(savedOrErr)
				)
			)
			return false
		end
		dirtyUsers[userId] = nil
		return true
	end

	local store = getStore()
	if store == nil then
		dirtyUsers[userId] = nil
		return true
	end

	local ok, err = pcall(function()
		store:SetAsync(getProfileKey(userId), snapshot)
	end)

	if ok then
		dirtyUsers[userId] = nil
		return true
	end

	local errText = tostring(err)
	if isApiAccessDisabledError(errText) then
		enableMemoryFallback(errText)
		dirtyUsers[userId] = nil
	else
		warn(string.format("[EconomyService] Gagal menyimpan data userId=%d: %s", userId, errText))
	end
	return false
end

local function markDirtyAndPersist(userId: number): ()
	dirtyUsers[userId] = true
	persistProfile(userId)
end

local function applyAtomicUpdate(
	userId: number,
	mutateFn: (profile: Types.EconomyProfile) -> boolean
): (boolean, Types.EconomyProfile)
	local current = ensureProfile(userId)
	local persistence = getPersistenceService()
	if persistence ~= nil then
		local evaluated = false
		local didMutate = false
		local pcallOk, updateOk, updatedVal = pcall(
			persistence.update,
			PERSISTENCE_NAMESPACE,
			userId,
			function(raw: any)
				local working = if raw ~= nil then sanitizeProfile(raw) else cloneProfile(current)
				evaluated = true
				didMutate = mutateFn(working)
				return working
			end
		)
		if pcallOk and evaluated then
			local sanitized = sanitizeProfile(updatedVal)
			if not didMutate then
				return false, current
			end
			if updateOk then
				profiles[userId] = sanitized
				dirtyUsers[userId] = nil
				return true, sanitized
			end
			warn(
				string.format(
					"[EconomyService] Gagal persist update userId=%d via DataPersistenceService.",
					userId
				)
			)
			return false, current
		end

		warn(
			string.format(
				"[EconomyService] Gagal update via DataPersistenceService userId=%d: %s",
				userId,
				tostring(if pcallOk then updatedVal else updateOk)
			)
		)
		if evaluated and not didMutate then
			return false, current
		end
		local fallback = cloneProfile(current)
		if not mutateFn(fallback) then
			return false, current
		end
		profiles[userId] = fallback
		dirtyUsers[userId] = true
		return true, fallback
	end

	local working = cloneProfile(current)
	if not mutateFn(working) then
		return false, current
	end
	profiles[userId] = working
	markDirtyAndPersist(userId)
	return true, working
end

local function flushDirtyProfiles(): ()
	for userId, isDirty in pairs(dirtyUsers) do
		if isDirty then
			persistProfile(userId)
		end
	end
end

local EconomyService = {}

function EconomyService.start(): ()
	if started then
		return
	end
	started = true

	local persistence = getPersistenceService()
	if persistence == nil then
		getStore()
	elseif not preReleaseRegistered and persistence.registerPreReleaseFlush ~= nil then
		preReleaseRegistered = true
		persistence.registerPreReleaseFlush(function(userId: number)
			if dirtyUsers[userId] then
				persistProfile(userId)
			end
		end)
	end

	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			local userId = player.UserId
			if preReleaseRegistered then
				-- Defer cleanup so DataPersistenceService's pre-release hook sees state
				-- regardless of PlayerRemoving listener order.
				task.defer(function()
					profiles[userId] = nil
					loadedUsers[userId] = nil
					loadingUsers[userId] = nil
					dirtyUsers[userId] = nil
					activityCooldowns[userId] = nil
				end)
				return
			end
			if dirtyUsers[userId] then
				persistProfile(userId)
			end
			local currentPersistence = getPersistenceService()
			if currentPersistence ~= nil then
				local flushFn = currentPersistence.flushUser
				if flushFn ~= nil then
					pcall(flushFn, userId)
				end
			end
			profiles[userId] = nil
			loadedUsers[userId] = nil
			loadingUsers[userId] = nil
			dirtyUsers[userId] = nil
			activityCooldowns[userId] = nil
		end)
	end

	if not bindToCloseRegistered then
		bindToCloseRegistered = true
		pcall(function()
			game:BindToClose(function()
				flushDirtyProfiles()
			end)
		end)
	end
end

function EconomyService.getProfile(userId: number): Types.EconomyProfile
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return createDefaultProfile()
	end

	return cloneProfile(ensureProfile(safeUserId))
end

function EconomyService.getV6EconomyStats(userId: number): { coins: number, stars: number }
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return {
			coins = 0,
			stars = 0,
		}
	end

	local profile = ensureProfile(safeUserId)
	return {
		coins = profile.coins,
		stars = profile.disciplineStars,
	}
end

function EconomyService.awardActivity(
	userId: number,
	activityId: string,
	coins: number,
	stars: number,
	cooldownSeconds: number?
): Types.ActivityRewardResult
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return {
			ok = false,
			message = "User ID tidak valid.",
			coinsAdded = 0,
			starsAdded = 0,
			totalCoins = 0,
			totalStars = 0,
		}
	end

	local profile = ensureProfile(safeUserId)

	local cleanActivityId = if type(activityId) == "string"
		then string.gsub(activityId, "^%s*(.-)%s*$", "%1")
		else ""
	if #cleanActivityId == 0 then
		return {
			ok = false,
			message = "ID aktivitas tidak valid.",
			coinsAdded = 0,
			starsAdded = 0,
			totalCoins = profile.coins,
			totalStars = profile.disciplineStars,
		}
	end

	local coinsAdded = sanitizeNonNegativeInt(coins)
	local starsAdded = sanitizeNonNegativeInt(stars)
	if coinsAdded == 0 and starsAdded == 0 then
		return {
			ok = false,
			message = "Hadiah aktivitas harus lebih dari nol.",
			coinsAdded = 0,
			starsAdded = 0,
			totalCoins = profile.coins,
			totalStars = profile.disciplineStars,
		}
	end

	local now = os.clock()
	local userCooldowns: { [string]: number }? = nil
	local previousCooldown: number? = nil
	if cooldownSeconds ~= nil and isFiniteNumber(cooldownSeconds) and cooldownSeconds > 0 then
		local bucket = activityCooldowns[safeUserId]
		if bucket == nil then
			bucket = {}
			activityCooldowns[safeUserId] = bucket
		end
		userCooldowns = bucket

		local lastAt = bucket[cleanActivityId]
		if lastAt ~= nil then
			local elapsed = now - lastAt
			if elapsed < cooldownSeconds then
				local remaining = math.max(1, math.ceil(cooldownSeconds - elapsed))
				return {
					ok = false,
					message = string.format(
						"Tunggu %d detik sebelum mengulangi aktivitas ini.",
						remaining
					),
					coinsAdded = 0,
					starsAdded = 0,
					totalCoins = profile.coins,
					totalStars = profile.disciplineStars,
				}
			end
		end
		previousCooldown = lastAt
		bucket[cleanActivityId] = now
	end

	local applied, updated = applyAtomicUpdate(safeUserId, function(working: Types.EconomyProfile)
		working.coins += coinsAdded
		working.disciplineStars += starsAdded
		return true
	end)
	if not applied then
		if userCooldowns ~= nil then
			userCooldowns[cleanActivityId] = previousCooldown
		end
		return {
			ok = false,
			message = "Gagal menyimpan hadiah aktivitas.",
			coinsAdded = 0,
			starsAdded = 0,
			totalCoins = updated.coins,
			totalStars = updated.disciplineStars,
		}
	end

	return {
		ok = true,
		message = string.format(
			"Berhasil menerima +%d koin dan +%d bintang.",
			coinsAdded,
			starsAdded
		),
		coinsAdded = coinsAdded,
		starsAdded = starsAdded,
		totalCoins = updated.coins,
		totalStars = updated.disciplineStars,
	}
end

function EconomyService.spendCurrency(
	userId: number,
	coins: number,
	stars: number,
	reason: string?
): (boolean, string, Types.EconomyProfile?)
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return false, "User ID tidak valid.", nil
	end

	local profile = ensureProfile(safeUserId)
	if not isNonNegativeInt(coins) or not isNonNegativeInt(stars) then
		return false, "Jumlah koin atau bintang tidak valid.", cloneProfile(profile)
	end

	local coinsNeeded = coins
	local starsNeeded = stars
	local shortageMessage: string? = nil

	local applied, updated = applyAtomicUpdate(safeUserId, function(working: Types.EconomyProfile)
		if working.coins < coinsNeeded then
			shortageMessage = string.format(
				"Koin tidak cukup (butuh %d koin, punya %d).",
				coinsNeeded,
				working.coins
			)
			return false
		end
		if working.disciplineStars < starsNeeded then
			shortageMessage = string.format(
				"Bintang disiplin tidak cukup (butuh %d bintang, punya %d).",
				starsNeeded,
				working.disciplineStars
			)
			return false
		end
		working.coins -= coinsNeeded
		working.disciplineStars -= starsNeeded
		return true
	end)

	if not applied then
		return false, shortageMessage or "Gagal memotong koin atau bintang.", cloneProfile(updated)
	end

	local cleanReason = if type(reason) == "string"
		then string.gsub(reason, "^%s*(.-)%s*$", "%1")
		else ""
	local message = if #cleanReason > 0
		then string.format(
			"Berhasil membayar %s (%d koin, %d bintang).",
			cleanReason,
			coinsNeeded,
			starsNeeded
		)
		else string.format(
			"Berhasil menggunakan %d koin dan %d bintang.",
			coinsNeeded,
			starsNeeded
		)

	return true, message, cloneProfile(updated)
end

function EconomyService.purchaseCanteenItem(
	userId: number,
	itemId: string
): (boolean, string, Types.EconomyProfile?, any?)
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return false, "User ID tidak valid.", nil, nil
	end

	local profile = ensureProfile(safeUserId)
	if type(itemId) ~= "string" then
		return false, "Menu kantin tidak valid.", cloneProfile(profile), nil
	end

	local item = canteenById[itemId]
	if item == nil then
		return false, "Menu kantin tidak ditemukan.", cloneProfile(profile), nil
	end

	local effectivePrice = item.price
	local canteen = getCanteenService()
	if canteen ~= nil then
		local ok, rawPrice = pcall(canteen.getEffectivePrice, safeUserId, itemId)
		if ok and type(rawPrice) == "number" and isFiniteNumber(rawPrice) and rawPrice >= 0 then
			effectivePrice = math.floor(rawPrice)
		end
	end

	local applied, updated = applyAtomicUpdate(safeUserId, function(working: Types.EconomyProfile)
		if working.coins < effectivePrice then
			return false
		end
		working.coins -= effectivePrice
		working.snacksBought += 1
		return true
	end)

	if not applied then
		return false,
			string.format(
				"Koin tidak cukup untuk membeli %s (butuh %d koin).",
				item.label,
				effectivePrice
			),
			cloneProfile(updated),
			nil
	end

	return true, string.format("Berhasil membeli %s!", item.label), cloneProfile(updated), item
end

function EconomyService.unlockOrEquipUniform(
	userId: number,
	uniformId: string
): (boolean, string, Types.EconomyProfile?)
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return false, "User ID tidak valid.", nil
	end

	local profile = ensureProfile(safeUserId)
	if type(uniformId) ~= "string" then
		return false, "Seragam tidak valid.", cloneProfile(profile)
	end

	local uniform = uniformById[uniformId]
	if uniform == nil then
		return false, "Seragam tidak ditemukan.", cloneProfile(profile)
	end

	local wasOwned = false
	local applied, updated = applyAtomicUpdate(safeUserId, function(working: Types.EconomyProfile)
		if working.ownedUniforms[uniform.id] == true then
			wasOwned = true
			working.equippedUniform = uniform.id :: Types.UniformId
			return true
		end
		if working.coins < uniform.price then
			wasOwned = false
			return false
		end
		wasOwned = false
		working.coins -= uniform.price
		working.ownedUniforms[uniform.id] = true
		working.equippedUniform = uniform.id :: Types.UniformId
		return true
	end)

	if not applied then
		return false,
			string.format(
				"Koin tidak cukup untuk membeli %s (butuh %d koin).",
				uniform.label,
				uniform.price
			),
			cloneProfile(updated)
	end

	local message = if wasOwned
		then string.format("%s berhasil dipakai.", uniform.label)
		else string.format("%s berhasil dibeli dan dipakai!", uniform.label)

	return true, message, cloneProfile(updated)
end

return EconomyService
