--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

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
	spendCurrency: (
		userId: number,
		coins: number,
		stars: number,
		reason: string?
	) -> (boolean, string, Types.EconomyProfile?),
	awardActivity: ((
		userId: number,
		activityId: string,
		coins: number,
		stars: number,
		cooldownSeconds: number?
	) -> Types.ActivityRewardResult)?,
}

export type BuyCosmeticResult = {
	ok: boolean,
	message: string,
	cosmeticId: string?,
	profile: Types.ProfileV2?,
	economy: Types.EconomyProfile?,
}

export type EquipCosmeticResult = {
	ok: boolean,
	message: string,
	cosmeticId: string?,
	category: string?,
	profile: Types.ProfileV2?,
}

local MAX_COSMETIC_ID_LENGTH = 64

local CATALOG_BY_ID: { [string]: Config.CosmeticItemDef } = {}
local DEFAULT_BY_CATEGORY: { [string]: string } = {}
local CATALOG_COUNT = 0

for _, item in ipairs(Config.COSMETIC_CATALOG) do
	CATALOG_BY_ID[item.id] = item
	CATALOG_COUNT += 1
	if
		item.coinPrice == 0
		and item.starPrice == 0
		and DEFAULT_BY_CATEGORY[item.category] == nil
	then
		DEFAULT_BY_CATEGORY[item.category] = item.id
	end
end

local started = false
local dataPersistenceService: DataPersistenceServiceLike? = nil
local economyService: EconomyServiceLike? = nil
local activePurchases: { [number]: boolean } = {}
local removingConn: RBXScriptConnection? = nil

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

local function validateCosmeticId(cosmeticId: any): string?
	if type(cosmeticId) ~= "string" then
		return nil
	end
	if #cosmeticId == 0 or #cosmeticId > MAX_COSMETIC_ID_LENGTH then
		return nil
	end
	local trimmed = string.gsub(cosmeticId, "^%s*(.-)%s*$", "%1")
	if #trimmed == 0 then
		return nil
	end
	return trimmed
end

local function isFreeItem(item: Config.CosmeticItemDef): boolean
	return item.coinPrice == 0 and item.starPrice == 0
end

local function getDataPersistenceService(): DataPersistenceServiceLike?
	if dataPersistenceService ~= nil then
		return dataPersistenceService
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

	local moduleScript = parent:FindFirstChild("EconomyService")
	if moduleScript == nil or not moduleScript:IsA("ModuleScript") then
		return nil
	end

	local ok, loaded = pcall(require, moduleScript)
	if
		ok
		and type(loaded) == "table"
		and type((loaded :: any).getProfile) == "function"
		and type((loaded :: any).spendCurrency) == "function"
	then
		economyService = loaded :: EconomyServiceLike
		return economyService
	end

	return nil
end

local function ensureProfileTables(profile: Types.ProfileV2): ()
	if type(profile.ownedCosmetics) ~= "table" then
		profile.ownedCosmetics = {}
	end
	if type(profile.equippedCosmetics) ~= "table" then
		profile.equippedCosmetics = {}
	end
end

local function refundCosmeticPurchase(
	economy: EconomyServiceLike,
	userId: number,
	item: Config.CosmeticItemDef
): (boolean, Types.EconomyProfile?)
	local awardFn = economy.awardActivity
	if awardFn == nil then
		return false, nil
	end
	local ok, refundResult = pcall(
		awardFn,
		userId,
		"refund_cosmetic_" .. item.id,
		item.coinPrice,
		item.starPrice,
		nil
	)
	if ok and type(refundResult) == "table" and refundResult.ok then
		return true, economy.getProfile(userId)
	end
	warn(
		string.format(
			"[CosmeticCatalogService] Gagal refund userId=%d item=%s (%d koin, %d bintang): %s",
			userId,
			item.id,
			item.coinPrice,
			item.starPrice,
			tostring(if ok then refundResult and refundResult.message else refundResult)
		)
	)
	return false, nil
end

local CosmeticCatalogService = {}

function CosmeticCatalogService.start(): ()
	if started then
		return
	end
	started = true

	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			activePurchases[player.UserId] = nil
		end)
	end

	if Config.LIVE_ROBUX_ENABLED ~= false then
		warn(
			"[CosmeticCatalogService] LIVE_ROBUX_ENABLED harus false; transaksi Robux ditolak."
		)
	end

	print(
		string.format(
			"[CosmeticCatalogService] Siap dengan %d item kosmetik (Koin & Bintang Disiplin).",
			CATALOG_COUNT
		)
	)
end

function CosmeticCatalogService.getCatalog(): { Config.CosmeticItemDef }
	local copy: { Config.CosmeticItemDef } = table.create(CATALOG_COUNT)
	for index, item in ipairs(Config.COSMETIC_CATALOG) do
		copy[index] = item
	end
	return copy
end

function CosmeticCatalogService.getItem(cosmeticId: string): Config.CosmeticItemDef?
	local cleanId = validateCosmeticId(cosmeticId)
	if cleanId == nil then
		return nil
	end
	return CATALOG_BY_ID[cleanId]
end

function CosmeticCatalogService.buyCosmetic(
	userId: number,
	cosmeticId: string
): BuyCosmeticResult
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return {
			ok = false,
			message = "Data pemain tidak valid. Coba ulangi beberapa saat lagi.",
		}
	end

	local cleanId = validateCosmeticId(cosmeticId)
	if cleanId == nil then
		return {
			ok = false,
			message = "ID kosmetik tidak valid.",
		}
	end

	local item = CATALOG_BY_ID[cleanId]
	if item == nil then
		return {
			ok = false,
			message = "Item kosmetik tidak ditemukan di katalog sekolah.",
		}
	end

	if Config.LIVE_ROBUX_ENABLED ~= false or item.coinPrice < 0 or item.starPrice < 0 then
		return {
			ok = false,
			message = "Pembelian Robux tidak aktif. Semua kosmetik memakai Koin & Bintang.",
			cosmeticId = item.id,
		}
	end

	local dataService = getDataPersistenceService()
	local economy = getEconomyService()
	if dataService == nil or economy == nil then
		return {
			ok = false,
			message = "Layanan toko kosmetik sedang disiapkan. Coba sebentar lagi.",
			cosmeticId = item.id,
		}
	end

	if activePurchases[safeUserId] then
		return {
			ok = false,
			message = "Pembelian sebelumnya sedang diproses. Tunggu sebentar.",
			cosmeticId = item.id,
		}
	end
	activePurchases[safeUserId] = true

	local flowOk, flowResult = pcall(function(): BuyCosmeticResult
		local currentProfile = dataService.getProfileV2(safeUserId)
		local currentEconomy = economy.getProfile(safeUserId)
		local ownedMap = if type(currentProfile.ownedCosmetics) == "table"
			then currentProfile.ownedCosmetics
			else {}

		if ownedMap[item.id] == true then
			return {
				ok = true,
				message = string.format(
					"%s sudah kamu miliki! Kamu bisa langsung memakainya.",
					item.label
				),
				cosmeticId = item.id,
				profile = currentProfile,
				economy = currentEconomy,
			}
		end

		if isFreeItem(item) then
			if item.placeholder.futureRobuxPrice > 0 then
				return {
					ok = false,
					message = "Pembelian Robux tidak aktif. Item ini belum tersedia untuk dibeli.",
					cosmeticId = item.id,
					profile = currentProfile,
					economy = currentEconomy,
				}
			end

			local savedOk, updatedProfile = dataService.updateProfileV2(
				safeUserId,
				function(profile: Types.ProfileV2): Types.ProfileV2
					ensureProfileTables(profile)
					if profile.ownedCosmetics[item.id] == true then
						return profile
					end
					profile.ownedCosmetics[item.id] = true
					return profile
				end
			)

			return {
				ok = savedOk,
				message = if savedOk
					then string.format("%s gratis dan sudah masuk ke koleksimu!", item.label)
					else "Gagal menyimpan item gratis. Coba ulangi sebentar lagi.",
				cosmeticId = item.id,
				profile = updatedProfile,
				economy = currentEconomy,
			}
		end

		local paidOk, payMessage, updatedEconomy = economy.spendCurrency(
			safeUserId,
			item.coinPrice,
			item.starPrice,
			"cosmetic_" .. item.id
		)
		if not paidOk then
			return {
				ok = false,
				message = if type(payMessage) == "string" and #payMessage > 0
					then payMessage
					else string.format(
						"Koin atau Bintang Disiplin belum cukup untuk %s.",
						item.label
					),
				cosmeticId = item.id,
				profile = currentProfile,
				economy = updatedEconomy or currentEconomy,
			}
		end

		local alreadyOwnedDuringUpdate = false
		local savedOk, updatedProfile = dataService.updateProfileV2(
			safeUserId,
			function(profile: Types.ProfileV2): Types.ProfileV2
				ensureProfileTables(profile)
				if profile.ownedCosmetics[item.id] == true then
					alreadyOwnedDuringUpdate = true
					return profile
				end
				alreadyOwnedDuringUpdate = false
				profile.ownedCosmetics[item.id] = true
				profile.equippedCosmetics[item.category] = item.id
				if item.category == "theme" then
					profile.lockerTheme = item.id
				end
				return profile
			end
		)
		if not savedOk then
			local refunded, refundedEconomy = refundCosmeticPurchase(economy, safeUserId, item)
			return {
				ok = false,
				message = if refunded
					then "Gagal menyimpan kosmetik. Koin dan bintangmu sudah dikembalikan."
					else "Pembayaran diterima, tetapi gagal menyimpan kosmetik. Coba buka ulang.",
				cosmeticId = item.id,
				profile = updatedProfile,
				economy = refundedEconomy or updatedEconomy,
			}
		end
		if alreadyOwnedDuringUpdate then
			local refunded, refundedEconomy = refundCosmeticPurchase(economy, safeUserId, item)
			return {
				ok = refunded,
				message = if refunded
					then string.format(
						"%s sudah kamu miliki! Pembayaran telah dikembalikan.",
						item.label
					)
					else string.format(
						"%s sudah kamu miliki, tetapi pengembalian dana gagal.",
						item.label
					),
				cosmeticId = item.id,
				profile = updatedProfile,
				economy = refundedEconomy or updatedEconomy,
			}
		end

		return {
			ok = true,
			message = string.format("Hore! %s berhasil dibeli dan langsung dipakai.", item.label),
			cosmeticId = item.id,
			profile = updatedProfile,
			economy = updatedEconomy,
		}
	end)
	activePurchases[safeUserId] = nil

	if not flowOk then
		warn(
			string.format(
				"[CosmeticCatalogService] Error buyCosmetic userId=%d item=%s: %s",
				safeUserId,
				item.id,
				tostring(flowResult)
			)
		)
		return {
			ok = false,
			message = "Terjadi kesalahan saat membeli kosmetik. Coba ulangi sebentar lagi.",
			cosmeticId = item.id,
		}
	end

	return flowResult
end

function CosmeticCatalogService.equipCosmetic(
	userId: number,
	cosmeticId: string
): EquipCosmeticResult
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return {
			ok = false,
			message = "Data pemain tidak valid. Coba ulangi beberapa saat lagi.",
		}
	end

	local cleanId = validateCosmeticId(cosmeticId)
	if cleanId == nil then
		return {
			ok = false,
			message = "ID kosmetik tidak valid.",
		}
	end

	local item = CATALOG_BY_ID[cleanId]
	if item == nil then
		return {
			ok = false,
			message = "Item kosmetik tidak ditemukan di katalog sekolah.",
		}
	end

	local dataService = getDataPersistenceService()
	if dataService == nil then
		return {
			ok = false,
			message = "Layanan toko kosmetik sedang disiapkan. Coba sebentar lagi.",
			cosmeticId = item.id,
			category = item.category,
		}
	end

	local currentProfile = dataService.getProfileV2(safeUserId)
	local ownedMap = if type(currentProfile.ownedCosmetics) == "table"
		then currentProfile.ownedCosmetics
		else {}

	if ownedMap[item.id] ~= true and not isFreeItem(item) then
		return {
			ok = false,
			message = string.format(
				"Kamu belum memiliki %s. Beli dulu memakai Koin atau Bintang Disiplin.",
				item.label
			),
			cosmeticId = item.id,
			category = item.category,
			profile = currentProfile,
		}
	end

	local savedOk, updatedProfile = dataService.updateProfileV2(
		safeUserId,
		function(profile: Types.ProfileV2): Types.ProfileV2
			ensureProfileTables(profile)
			if isFreeItem(item) then
				profile.ownedCosmetics[item.id] = true
			end
			profile.equippedCosmetics[item.category] = item.id
			if item.category == "theme" then
				profile.lockerTheme = item.id
			end
			return profile
		end
	)

	if not savedOk then
		return {
			ok = false,
			message = string.format("Gagal memakai %s. Coba ulangi sebentar lagi.", item.label),
			cosmeticId = item.id,
			category = item.category,
			profile = updatedProfile,
		}
	end

	return {
		ok = true,
		message = string.format("%s sekarang terpasang!", item.label),
		cosmeticId = item.id,
		category = item.category,
		profile = updatedProfile,
	}
end

function CosmeticCatalogService.getEquippedCosmetics(userId: number): { [string]: string }
	local result: { [string]: string } = {}
	for category, defaultId in pairs(DEFAULT_BY_CATEGORY) do
		result[category] = defaultId
	end

	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return result
	end

	local dataService = getDataPersistenceService()
	if dataService == nil then
		return result
	end

	local profile = dataService.getProfileV2(safeUserId)
	if type(profile.equippedCosmetics) == "table" then
		for category, cosmeticId in pairs(profile.equippedCosmetics) do
			if type(category) == "string" and type(cosmeticId) == "string" then
				local item = CATALOG_BY_ID[cosmeticId]
				if item ~= nil and item.category == category then
					result[category] = cosmeticId
				end
			end
		end
	end

	return result
end

return CosmeticCatalogService
