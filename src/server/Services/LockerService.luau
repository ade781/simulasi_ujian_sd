--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

type DataPersistenceServiceLike = {
	getProfileV2: (userId: number) -> Types.ProfileV2,
	updateProfileV2: (
		userId: number,
		transformFn: (Types.ProfileV2) -> Types.ProfileV2
	) -> (boolean, Types.ProfileV2),
}

type EconomyServiceLike = {
	getProfile: (userId: number) -> Types.EconomyProfile,
}

type CosmeticCatalogServiceLike = {
	getItem: (cosmeticId: string) -> Config.CosmeticItemDef?,
}

type LockerRoomBuilderLike = {
	updateLockerDisplay: ((
		parent: Instance,
		slotIndex: number,
		ownerName: string?,
		trophyCount: number,
		themeColor: Color3?
	) -> ())?,
}

export type SaveLockerResult = {
	ok: boolean,
	message: string,
	locker: Types.LockerConfig?,
}

export type SavePresetResult = {
	ok: boolean,
	message: string,
	presets: { [string]: { uniformId: string, cosmetics: { [string]: string } } }?,
}

local MAX_LOCKER_SLOTS = 6
local MAX_DECOR_ENTRIES = 6
local MAX_DECOR_VALUE_LEN = 32
local MAX_PRESETS = 4
local MAX_PRESET_NAME_LEN = 24
local MAX_ID_LEN = 64

local DEFAULT_UNIFORM_ID = "merah_putih"
local DEFAULT_THEME_ID = "theme_cimpon_klasik"
local EMPTY_OWNER_NAME = "Kosong"
local LOCKERS_MODEL_NAME = "StudentLockers"

local FREE_DEFAULT_COSMETICS: { [string]: boolean } = {
	bag_kanvas_cimpon = true,
	shoes_hitam_sekolah = true,
	[DEFAULT_THEME_ID] = true,
}

local ALLOWED_DECOR_KEYS: { [string]: boolean } = {
	stiker = true,
	foto = true,
	bendera = true,
	tanaman = true,
	poster = true,
	nama = true,
}

local validUniformIds: { [string]: boolean } = {}
for _, def in ipairs(Config.UNIFORMS) do
	validUniformIds[def.id] = true
end

local started = false
local activeMapRoot: Instance? = nil
local playerAddedConn: RBXScriptConnection? = nil
local playerRemovingConn: RBXScriptConnection? = nil

local slotByUserId: { [number]: number } = {}
local userIdBySlot: { [number]: number } = {}

local dataPersistenceService: DataPersistenceServiceLike? = nil
local economyService: EconomyServiceLike? = nil
local cosmeticCatalogService: CosmeticCatalogServiceLike? = nil
local lockerRoomBuilder: LockerRoomBuilderLike? = nil
local lockerBuilderChecked = false

local LockerService = {}

local function trimString(value: string): string
	return (string.gsub(value, "^%s*(.-)%s*$", "%1"))
end

local function isValidUserId(userId: any): boolean
	return type(userId) == "number"
		and userId == userId
		and math.abs(userId) < math.huge
		and math.floor(userId) > 0
end

local function getDataPersistenceService(): DataPersistenceServiceLike?
	if dataPersistenceService ~= nil then
		return dataPersistenceService
	end
	local parent = script.Parent
	if parent == nil then
		return nil
	end
	local mod = parent:FindFirstChild("DataPersistenceService")
	if mod == nil or not mod:IsA("ModuleScript") then
		return nil
	end
	local ok, loaded = pcall(require, mod)
	if
		ok
		and type(loaded) == "table"
		and type((loaded :: any).getProfileV2) == "function"
		and type((loaded :: any).updateProfileV2) == "function"
	then
		dataPersistenceService = loaded :: DataPersistenceServiceLike
		return dataPersistenceService
	end
	return nil
end

local function getEconomyService(): EconomyServiceLike?
	if economyService ~= nil then
		return economyService
	end
	local parent = script.Parent
	if parent == nil then
		return nil
	end
	local mod = parent:FindFirstChild("EconomyService")
	if mod == nil or not mod:IsA("ModuleScript") then
		return nil
	end
	local ok, loaded = pcall(require, mod)
	if ok and type(loaded) == "table" and type((loaded :: any).getProfile) == "function" then
		economyService = loaded :: EconomyServiceLike
		return economyService
	end
	return nil
end

local function getCosmeticCatalogService(): CosmeticCatalogServiceLike?
	if cosmeticCatalogService ~= nil then
		return cosmeticCatalogService
	end
	local parent = script.Parent
	if parent == nil then
		return nil
	end
	local mod = parent:FindFirstChild("CosmeticCatalogService")
	if mod == nil or not mod:IsA("ModuleScript") then
		return nil
	end
	local ok, loaded = pcall(require, mod)
	if ok and type(loaded) == "table" and type((loaded :: any).getItem) == "function" then
		cosmeticCatalogService = loaded :: CosmeticCatalogServiceLike
		return cosmeticCatalogService
	end
	return nil
end

local function getLockerRoomBuilder(): LockerRoomBuilderLike?
	if lockerBuilderChecked then
		return lockerRoomBuilder
	end
	lockerBuilderChecked = true

	local servicesFolder = script.Parent
	local serverFolder = if servicesFolder ~= nil then servicesFolder.Parent else nil
	local mapBuilderFolder = if serverFolder ~= nil
		then serverFolder:FindFirstChild("MapBuilder")
		else nil
	local mod = if mapBuilderFolder ~= nil
		then mapBuilderFolder:FindFirstChild("LockerRoomBuilder")
		else nil
	if mod == nil or not mod:IsA("ModuleScript") then
		return nil
	end
	local ok, loaded = pcall(require, mod)
	if ok and type(loaded) == "table" then
		lockerRoomBuilder = loaded :: LockerRoomBuilderLike
		return lockerRoomBuilder
	end
	return nil
end

local function isCosmeticFree(item: Config.CosmeticItemDef): boolean
	return FREE_DEFAULT_COSMETICS[item.id] == true
		or (item.coinPrice == 0 and item.starPrice == 0)
end

local function copyStringMap(source: any): { [string]: string }
	local out: { [string]: string } = {}
	if type(source) ~= "table" then
		return out
	end
	for key, val in pairs(source) do
		if type(key) == "string" and type(val) == "string" then
			out[key] = val
		end
	end
	return out
end

local function copyStringArray(source: any): { string }
	local out: { string } = {}
	if type(source) ~= "table" then
		return out
	end
	for _, val in ipairs(source) do
		if type(val) == "string" then
			table.insert(out, val)
		end
	end
	return out
end

local function countMapEntries(map: { [string]: any }): number
	local count = 0
	for _ in pairs(map) do
		count += 1
	end
	return count
end

local function buildEmptyLockerState(slotIndex: number): Types.LockerConfig
	return {
		slotIndex = slotIndex,
		ownerUserId = nil,
		ownerName = EMPTY_OWNER_NAME,
		theme = DEFAULT_THEME_ID,
		decor = {},
		trophyIds = {},
		equippedUniform = DEFAULT_UNIFORM_ID,
		equippedCosmetics = {},
	}
end

local function buildLockerStateForPlayer(
	player: Player,
	profileOverride: Types.ProfileV2?
): Types.LockerConfig
	local slotIndex = slotByUserId[player.UserId] or 0
	local dataService = getDataPersistenceService()
	local profile: Types.ProfileV2? = profileOverride
	if profile == nil and dataService ~= nil then
		local ok, loaded = pcall(dataService.getProfileV2, player.UserId)
		if ok and type(loaded) == "table" then
			profile = loaded :: Types.ProfileV2
		end
	end

	local equippedUniform = DEFAULT_UNIFORM_ID
	local economy = getEconomyService()
	if economy ~= nil then
		local ok, ecoProfile = pcall(economy.getProfile, player.UserId)
		if ok and type(ecoProfile) == "table" then
			local uniformId = (ecoProfile :: Types.EconomyProfile).equippedUniform
			if type(uniformId) == "string" and validUniformIds[uniformId] then
				equippedUniform = uniformId
			end
		end
	end

	local theme = DEFAULT_THEME_ID
	local decor: { [string]: string } = {}
	local trophyIds: { string } = {}
	local equippedCosmetics: { [string]: string } = {}
	if profile ~= nil then
		if type(profile.lockerTheme) == "string" and profile.lockerTheme ~= "" then
			theme = profile.lockerTheme
		end
		decor = copyStringMap(profile.lockerDecor)
		trophyIds = copyStringArray(profile.trophyIds)
		equippedCosmetics = copyStringMap(profile.equippedCosmetics)
	end

	local ownerName = if player.DisplayName ~= "" then player.DisplayName else player.Name

	return {
		slotIndex = slotIndex,
		ownerUserId = player.UserId,
		ownerName = ownerName,
		theme = theme,
		decor = decor,
		trophyIds = trophyIds,
		equippedUniform = equippedUniform,
		equippedCosmetics = equippedCosmetics,
	}
end

local function findLockersContainer(): Instance?
	if activeMapRoot ~= nil and activeMapRoot.Parent ~= nil then
		local found = activeMapRoot:FindFirstChild(LOCKERS_MODEL_NAME, true)
		if found ~= nil then
			return found
		end
	end
	return Workspace:FindFirstChild(LOCKERS_MODEL_NAME, true)
end

local function findSlotModel(container: Instance, slotIndex: number): Instance?
	local byName = container:FindFirstChild("Locker_" .. tostring(slotIndex))
		or container:FindFirstChild("Slot_" .. tostring(slotIndex))
		or container:FindFirstChild("Locker" .. tostring(slotIndex))
	if byName ~= nil then
		return byName
	end

	for _, child in ipairs(container:GetChildren()) do
		if child:GetAttribute("SlotIndex") == slotIndex then
			return child
		end
	end
	return nil
end

local function resolveThemeItem(themeId: string): Config.CosmeticItemDef?
	local catalog = getCosmeticCatalogService()
	if catalog == nil then
		return nil
	end
	local ok, item = pcall(catalog.getItem, themeId)
	if ok and item ~= nil and item.category == "theme" then
		return item
	end
	return nil
end

local function formatDecorSummary(decor: { [string]: string }): string
	local parts: { string } = {}
	for key, value in pairs(decor) do
		if value ~= "" then
			table.insert(parts, string.format("%s: %s", key, value))
		end
	end
	table.sort(parts)
	if #parts == 0 then
		return "-"
	end
	return table.concat(parts, " | ")
end

local function updatePhysicalLocker(slotIndex: number, state: Types.LockerConfig): ()
	if slotIndex < 1 or slotIndex > MAX_LOCKER_SLOTS then
		return
	end

	local container = findLockersContainer()
	if container == nil then
		return
	end

	local trophyCount = #state.trophyIds
	local themeItem = resolveThemeItem(state.theme)
	local themeColor: Color3? = nil
	if themeItem ~= nil then
		themeColor = Color3.fromRGB(themeItem.color.r, themeItem.color.g, themeItem.color.b)
	end

	local builder = getLockerRoomBuilder()
	if builder ~= nil and type(builder.updateLockerDisplay) == "function" then
		local displayOwner: string? = if state.ownerUserId ~= nil then state.ownerName else nil
		local ok = pcall(
			builder.updateLockerDisplay,
			container,
			slotIndex,
			displayOwner,
			trophyCount,
			themeColor
		)
		if ok then
			return
		end
	end

	local slotModel = findSlotModel(container, slotIndex)
	if slotModel == nil then
		return
	end

	slotModel:SetAttribute("OwnerUserId", state.ownerUserId or 0)
	slotModel:SetAttribute("OwnerName", state.ownerName)
	slotModel:SetAttribute("Theme", state.theme)
	slotModel:SetAttribute("TrophyCount", trophyCount)

	local doorPart = slotModel:FindFirstChild("Door", true)
		or slotModel:FindFirstChild("LockerDoor", true)
	if doorPart ~= nil and doorPart:IsA("BasePart") and themeColor ~= nil then
		doorPart.Color = themeColor
	end

	local ownerLabel = slotModel:FindFirstChild("OwnerLabel", true)
		or slotModel:FindFirstChild("NameLabel", true)
	if ownerLabel ~= nil and ownerLabel:IsA("TextLabel") then
		ownerLabel.Text = state.ownerName
	end

	local trophyLabel = slotModel:FindFirstChild("TrophyLabel", true)
	if trophyLabel ~= nil and trophyLabel:IsA("TextLabel") then
		trophyLabel.Text = string.format("Piala: %d", trophyCount)
	end

	local decorLabel = slotModel:FindFirstChild("DecorLabel", true)
	if decorLabel ~= nil and decorLabel:IsA("TextLabel") then
		decorLabel.Text = formatDecorSummary(state.decor)
	end

	local themeLabel = slotModel:FindFirstChild("ThemeLabel", true)
	if themeLabel ~= nil and themeLabel:IsA("TextLabel") then
		themeLabel.Text = if themeItem ~= nil then themeItem.label else state.theme
	end
end

local function claimSlot(player: Player): number?
	local userId = player.UserId
	if not isValidUserId(userId) then
		return nil
	end

	local existingSlot = slotByUserId[userId]
	if existingSlot ~= nil then
		updatePhysicalLocker(existingSlot, buildLockerStateForPlayer(player, nil))
		return existingSlot
	end

	for slotIndex = 1, MAX_LOCKER_SLOTS do
		if userIdBySlot[slotIndex] == nil then
			slotByUserId[userId] = slotIndex
			userIdBySlot[slotIndex] = userId
			updatePhysicalLocker(slotIndex, buildLockerStateForPlayer(player, nil))
			return slotIndex
		end
	end

	return nil
end

local function releaseSlot(userId: number): ()
	local slotIndex = slotByUserId[userId]
	if slotIndex == nil then
		return
	end
	slotByUserId[userId] = nil
	if userIdBySlot[slotIndex] == userId then
		userIdBySlot[slotIndex] = nil
		updatePhysicalLocker(slotIndex, buildEmptyLockerState(slotIndex))
	end
end

local function validateDecorMap(
	rawDecor: any
): (boolean, string, { [string]: string }?)
	if rawDecor == nil then
		return true, "", {}
	end
	if type(rawDecor) ~= "table" then
		return false, "Data dekorasi loker tidak valid.", nil
	end

	local clean: { [string]: string } = {}
	local count = 0
	for rawKey, rawValue in pairs(rawDecor) do
		if type(rawKey) ~= "string" or type(rawValue) ~= "string" then
			return false, "Kunci dan nilai dekorasi harus berupa teks.", nil
		end

		local key = trimString(rawKey)
		local value = trimString(rawValue)
		if key == "" or not ALLOWED_DECOR_KEYS[key] then
			return false, string.format("Jenis dekorasi '%s' tidak diizinkan.", key), nil
		end
		if #value > MAX_DECOR_VALUE_LEN then
			return false,
				string.format("Teks dekorasi '%s' maksimal %d karakter.", key, MAX_DECOR_VALUE_LEN),
				nil
		end
		if value ~= "" then
			count += 1
			if count > MAX_DECOR_ENTRIES then
				return false,
					string.format("Maksimal %d dekorasi loker.", MAX_DECOR_ENTRIES),
					nil
			end
			clean[key] = value
		end
	end

	return true, "", clean
end

local function validateCosmeticsMap(
	rawCosmetics: any,
	ownedCosmetics: { [string]: boolean }
): (boolean, string, { [string]: string }?)
	if rawCosmetics == nil then
		return true, "", {}
	end
	if type(rawCosmetics) ~= "table" then
		return false, "Data kosmetik preset tidak valid.", nil
	end

	local catalog = getCosmeticCatalogService()
	if catalog == nil then
		return false, "Layanan katalog kosmetik sedang disiapkan.", nil
	end

	local clean: { [string]: string } = {}
	for rawCategory, rawCosmeticId in pairs(rawCosmetics) do
		if type(rawCategory) ~= "string" or type(rawCosmeticId) ~= "string" then
			return false, "Kategori dan ID kosmetik harus berupa teks.", nil
		end

		local category = trimString(rawCategory)
		local cosmeticId = trimString(rawCosmeticId)
		if category == "" or cosmeticId == "" or #cosmeticId > MAX_ID_LEN then
			return false, "ID kosmetik pada preset tidak valid.", nil
		end

		local ok, item = pcall(catalog.getItem, cosmeticId)
		if not ok or item == nil then
			return false, string.format("Kosmetik '%s' tidak ditemukan.", cosmeticId), nil
		end
		if item.category ~= category then
			return false,
				string.format("Kosmetik '%s' tidak sesuai kategori '%s'.", item.label, category),
				nil
		end
		if ownedCosmetics[cosmeticId] ~= true and not isCosmeticFree(item) then
			return false, string.format("Kamu belum memiliki %s.", item.label), nil
		end

		clean[category] = cosmeticId
	end

	return true, "", clean
end

function LockerService.start(mapRoot: Instance?): ()
	if mapRoot ~= nil then
		activeMapRoot = mapRoot
	end

	if not started then
		started = true

		playerAddedConn = Players.PlayerAdded:Connect(function(player: Player)
			claimSlot(player)
		end)

		playerRemovingConn = Players.PlayerRemoving:Connect(function(player: Player)
			releaseSlot(player.UserId)
		end)
	end

	for slotIndex = 1, MAX_LOCKER_SLOTS do
		if userIdBySlot[slotIndex] == nil then
			updatePhysicalLocker(slotIndex, buildEmptyLockerState(slotIndex))
		end
	end

	for _, player in ipairs(Players:GetPlayers()) do
		claimSlot(player)
	end
end

function LockerService.getAssignedSlot(userId: number): number?
	if not isValidUserId(userId) then
		return nil
	end
	return slotByUserId[math.floor(userId)]
end

function LockerService.getLockerState(player: Player): Types.LockerConfig
	return buildLockerStateForPlayer(player, nil)
end

function LockerService.saveLockerConfig(
	player: Player,
	themeId: any,
	decorMap: any
): SaveLockerResult
	if player == nil or not isValidUserId(player.UserId) then
		return {
			ok = false,
			message = "Data pemain tidak valid.",
			locker = nil,
		}
	end

	if type(themeId) ~= "string" then
		return {
			ok = false,
			message = "Tema loker tidak valid.",
			locker = nil,
		}
	end

	local cleanThemeId = trimString(themeId)
	if cleanThemeId == "" or #cleanThemeId > MAX_ID_LEN then
		return {
			ok = false,
			message = "ID tema loker tidak valid.",
			locker = nil,
		}
	end

	local themeItem = resolveThemeItem(cleanThemeId)
	if themeItem == nil then
		return {
			ok = false,
			message = "Tema loker tidak ditemukan di katalog.",
			locker = nil,
		}
	end

	local decorOk, decorErr, cleanDecor = validateDecorMap(decorMap)
	if not decorOk or cleanDecor == nil then
		return {
			ok = false,
			message = decorErr,
			locker = nil,
		}
	end

	local dataService = getDataPersistenceService()
	if dataService == nil then
		return {
			ok = false,
			message = "Layanan penyimpanan profil sedang disiapkan.",
			locker = nil,
		}
	end

	local userId = player.UserId
	local currentProfile = dataService.getProfileV2(userId)
	local ownedMap = if type(currentProfile.ownedCosmetics) == "table"
		then currentProfile.ownedCosmetics
		else {}
	local isFreeTheme = cleanThemeId == DEFAULT_THEME_ID or isCosmeticFree(themeItem)
	if ownedMap[cleanThemeId] ~= true and not isFreeTheme then
		return {
			ok = false,
			message = string.format("Kamu belum memiliki tema %s.", themeItem.label),
			locker = nil,
		}
	end

	local savedOk, updatedProfile = dataService.updateProfileV2(
		userId,
		function(profile: Types.ProfileV2): Types.ProfileV2
			if type(profile.ownedCosmetics) ~= "table" then
				profile.ownedCosmetics = {}
			end
			if type(profile.equippedCosmetics) ~= "table" then
				profile.equippedCosmetics = {}
			end
			if isFreeTheme then
				profile.ownedCosmetics[cleanThemeId] = true
			end
			if profile.ownedCosmetics[cleanThemeId] == true then
				profile.lockerTheme = cleanThemeId
				profile.equippedCosmetics.theme = cleanThemeId
			end
			profile.lockerDecor = copyStringMap(cleanDecor)
			return profile
		end
	)

	local lockerState = buildLockerStateForPlayer(player, updatedProfile)
	if not savedOk then
		return {
			ok = false,
			message = "Gagal menyimpan pengaturan loker. Coba ulangi sebentar lagi.",
			locker = lockerState,
		}
	end

	local slotIndex = slotByUserId[userId]
	if slotIndex ~= nil then
		updatePhysicalLocker(slotIndex, lockerState)
	end

	return {
		ok = true,
		message = "Pengaturan loker berhasil disimpan!",
		locker = lockerState,
	}
end

function LockerService.saveUniformPreset(
	player: Player,
	presetName: any,
	uniformId: any,
	cosmeticsMap: any
): SavePresetResult
	if player == nil or not isValidUserId(player.UserId) then
		return {
			ok = false,
			message = "Data pemain tidak valid.",
			presets = nil,
		}
	end

	if type(presetName) ~= "string" then
		return {
			ok = false,
			message = "Nama preset seragam tidak valid.",
			presets = nil,
		}
	end

	local cleanPresetName = trimString(presetName)
	if #cleanPresetName < 1 or #cleanPresetName > MAX_PRESET_NAME_LEN then
		return {
			ok = false,
			message = string.format(
				"Nama preset harus 1 sampai %d karakter.",
				MAX_PRESET_NAME_LEN
			),
			presets = nil,
		}
	end

	if type(uniformId) ~= "string" then
		return {
			ok = false,
			message = "ID seragam tidak valid.",
			presets = nil,
		}
	end

	local cleanUniformId = trimString(uniformId)
	if cleanUniformId == "" or not validUniformIds[cleanUniformId] then
		return {
			ok = false,
			message = "Seragam tidak ditemukan.",
			presets = nil,
		}
	end

	local economy = getEconomyService()
	if economy == nil then
		return {
			ok = false,
			message = "Layanan ekonomi sedang disiapkan.",
			presets = nil,
		}
	end

	local ecoOk, ecoProfile = pcall(economy.getProfile, player.UserId)
	if not ecoOk or type(ecoProfile) ~= "table" then
		return {
			ok = false,
			message = "Gagal memeriksa kepemilikan seragam.",
			presets = nil,
		}
	end

	local ownedUniforms = (ecoProfile :: Types.EconomyProfile).ownedUniforms
	local uniformOwned = cleanUniformId == DEFAULT_UNIFORM_ID
		or (type(ownedUniforms) == "table" and ownedUniforms[cleanUniformId] == true)
	if not uniformOwned then
		return {
			ok = false,
			message = "Kamu belum memiliki seragam tersebut.",
			presets = nil,
		}
	end

	local dataService = getDataPersistenceService()
	if dataService == nil then
		return {
			ok = false,
			message = "Layanan penyimpanan profil sedang disiapkan.",
			presets = nil,
		}
	end

	local userId = player.UserId
	local currentProfile = dataService.getProfileV2(userId)
	local existingPresets = if type(currentProfile.uniformPresets) == "table"
		then currentProfile.uniformPresets
		else {}
	if
		existingPresets[cleanPresetName] == nil
		and countMapEntries(existingPresets) >= MAX_PRESETS
	then
		return {
			ok = false,
			message = string.format("Maksimal %d preset seragam per pemain.", MAX_PRESETS),
			presets = existingPresets,
		}
	end

	local ownedCosmetics = if type(currentProfile.ownedCosmetics) == "table"
		then currentProfile.ownedCosmetics
		else {}
	local cosOk, cosErr, cleanCosmetics = validateCosmeticsMap(cosmeticsMap, ownedCosmetics)
	if not cosOk or cleanCosmetics == nil then
		return {
			ok = false,
			message = cosErr,
			presets = existingPresets,
		}
	end

	local limitExceeded = false
	local savedOk, updatedProfile = dataService.updateProfileV2(
		userId,
		function(profile: Types.ProfileV2): Types.ProfileV2
			limitExceeded = false
			if type(profile.uniformPresets) ~= "table" then
				profile.uniformPresets = {}
			end
			if type(profile.ownedCosmetics) ~= "table" then
				profile.ownedCosmetics = {}
			end
			if
				profile.uniformPresets[cleanPresetName] == nil
				and countMapEntries(profile.uniformPresets) >= MAX_PRESETS
			then
				limitExceeded = true
				return profile
			end
			for _, cosId in pairs(cleanCosmetics) do
				if FREE_DEFAULT_COSMETICS[cosId] == true then
					profile.ownedCosmetics[cosId] = true
				end
			end
			profile.uniformPresets[cleanPresetName] = {
				uniformId = cleanUniformId,
				cosmetics = copyStringMap(cleanCosmetics),
			}
			return profile
		end
	)

	if limitExceeded then
		return {
			ok = false,
			message = string.format("Maksimal %d preset seragam per pemain.", MAX_PRESETS),
			presets = updatedProfile.uniformPresets,
		}
	end

	if not savedOk then
		return {
			ok = false,
			message = "Gagal menyimpan preset seragam. Coba ulangi sebentar lagi.",
			presets = updatedProfile.uniformPresets,
		}
	end

	return {
		ok = true,
		message = string.format("Preset '%s' berhasil disimpan!", cleanPresetName),
		presets = updatedProfile.uniformPresets,
	}
end

return LockerService
