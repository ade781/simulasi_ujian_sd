--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local STARTING_COINS = 20
local DEFAULT_UNIFORM: Types.UniformId = "merah_putih"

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
local useMemoryFallback = false
local warnedFallback = false
local dataStore: DataStore? = nil

local profiles: { [number]: Types.EconomyProfile } = {}
local loadedUsers: { [number]: boolean } = {}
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

	local profile = createDefaultProfile()
	if not loadedUsers[userId] then
		loadedUsers[userId] = true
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

	profiles[userId] = profile
	return profile
end

local function persistProfile(userId: number): boolean
	local profile = profiles[userId]
	if profile == nil then
		dirtyUsers[userId] = nil
		return true
	end

	local store = getStore()
	if store == nil then
		dirtyUsers[userId] = nil
		return true
	end

	local snapshot = cloneProfile(profile)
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
		warn(
			string.format(
				"[EconomyService] Gagal menyimpan data userId=%d: %s",
				userId,
				errText
			)
		)
	end
	return false
end

local function markDirtyAndPersist(userId: number): ()
	dirtyUsers[userId] = true
	persistProfile(userId)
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

	getStore()

	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			local userId = player.UserId
			if dirtyUsers[userId] then
				persistProfile(userId)
			end
			profiles[userId] = nil
			loadedUsers[userId] = nil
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
	if
		cooldownSeconds ~= nil
		and isFiniteNumber(cooldownSeconds)
		and cooldownSeconds > 0
	then
		local userCooldowns = activityCooldowns[safeUserId]
		if userCooldowns == nil then
			userCooldowns = {}
			activityCooldowns[safeUserId] = userCooldowns
		end

		local lastAt = userCooldowns[cleanActivityId]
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

		userCooldowns[cleanActivityId] = now
	end

	profile.coins += coinsAdded
	profile.disciplineStars += starsAdded
	markDirtyAndPersist(safeUserId)

	return {
		ok = true,
		message = string.format(
			"Berhasil menerima +%d koin dan +%d bintang.",
			coinsAdded,
			starsAdded
		),
		coinsAdded = coinsAdded,
		starsAdded = starsAdded,
		totalCoins = profile.coins,
		totalStars = profile.disciplineStars,
	}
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

	if profile.coins < item.price then
		return false,
			string.format(
				"Koin tidak cukup untuk membeli %s (butuh %d koin).",
				item.label,
				item.price
			),
			cloneProfile(profile),
			nil
	end

	profile.coins -= item.price
	profile.snacksBought += 1
	markDirtyAndPersist(safeUserId)

	return true,
		string.format("Berhasil membeli %s!", item.label),
		cloneProfile(profile),
		item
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

	if profile.ownedUniforms[uniform.id] == true then
		profile.equippedUniform = uniform.id :: Types.UniformId
		markDirtyAndPersist(safeUserId)
		return true,
			string.format("%s berhasil dipakai.", uniform.label),
			cloneProfile(profile)
	end

	if profile.coins < uniform.price then
		return false,
			string.format(
				"Koin tidak cukup untuk membeli %s (butuh %d koin).",
				uniform.label,
				uniform.price
			),
			cloneProfile(profile)
	end

	profile.coins -= uniform.price
	profile.ownedUniforms[uniform.id] = true
	profile.equippedUniform = uniform.id :: Types.UniformId
	markDirtyAndPersist(safeUserId)

	return true,
		string.format("%s berhasil dibeli dan dipakai!", uniform.label),
		cloneProfile(profile)
end

return EconomyService
