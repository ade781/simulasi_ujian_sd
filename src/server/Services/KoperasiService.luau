--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type KoperasiCatalogItem = {
	id: string,
	name: string,
	coinPrice: number,
	effectivePrice: number,
	xpBonus: number,
	coinBonus: number,
	category: string,
}

export type KoperasiServiceDeps = {
	remotes: any?,
	mapRoot: Instance?,
	dataPersistenceService: any?,
	economyService: any?,
	questService: any?,
	reportService: any?,
	npcMemoryService: any?,
}

local KOPERASI_CONFIG = Config.KOPERASI_CONFIG
local MAX_STUDY_XP_BONUS = math.max(0, KOPERASI_CONFIG.maxStudyXpBonus)
local MAX_DISCOUNT_RATE = 0.15
local MAX_ID_LENGTH = 48
local BADGE_KOLEKTOR_ID = "kolektor_koperasi"
local KOLEKTOR_UNLOCK_COUNT = 5

local ITEMS_BY_ID: { [string]: Types.KoperasiItemDef } = {}
for _, item in ipairs(KOPERASI_CONFIG.items) do
	ITEMS_BY_ID[item.id] = item
end

local started = false
local removingConn: RBXScriptConnection? = nil
local activePurchases: { [number]: boolean } = {}
local depsRef: KoperasiServiceDeps = {}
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

local function validateItemId(itemId: any): string?
	if type(itemId) ~= "string" or #itemId == 0 or #itemId > MAX_ID_LENGTH then
		return nil
	end
	local trimmed = string.gsub(itemId, "^%s*(.-)%s*$", "%1")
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

local function getQuest(): any?
	return resolveService("QuestService", depsRef.questService)
end

local function getReport(): any?
	return resolveService("ReportService", depsRef.reportService)
end

local function getNpcMemory(): any?
	return resolveService("NpcMemoryService", depsRef.npcMemoryService)
end

local function sanitizeOwnedIds(rawOwned: any): ({ string }, { [string]: boolean })
	local list: { string } = {}
	local seen: { [string]: boolean } = {}
	if type(rawOwned) == "table" then
		for _, id in ipairs(rawOwned) do
			if type(id) == "string" and ITEMS_BY_ID[id] ~= nil and not seen[id] then
				seen[id] = true
				table.insert(list, id)
			end
		end
	end
	return list, seen
end

local function ensureKoperasiTable(profile: Types.ProfileV4): any
	if type(profile.koperasi) ~= "table" then
		profile.koperasi = {
			ownedIds = {},
			equippedId = nil,
		}
	end
	local koperasi = profile.koperasi
	local ownedList, ownedSet = sanitizeOwnedIds(koperasi.ownedIds)
	koperasi.ownedIds = ownedList
	if
		type(koperasi.equippedId) ~= "string"
		or ITEMS_BY_ID[koperasi.equippedId] == nil
		or not ownedSet[koperasi.equippedId]
	then
		koperasi.equippedId = nil
	end
	return koperasi
end

local function computeEquippedBonus(
	equippedId: string?,
	ownedSet: { [string]: boolean }
): (number, number)
	if equippedId == nil or not ownedSet[equippedId] then
		return 0, 0
	end
	local item = ITEMS_BY_ID[equippedId]
	if item == nil then
		return 0, 0
	end
	local xp = if isFiniteNumber(item.xpBonus)
		then math.clamp(item.xpBonus, 0, MAX_STUDY_XP_BONUS)
		else 0
	local coin = if isFiniteNumber(item.coinBonus)
		then math.clamp(item.coinBonus, 0, MAX_STUDY_XP_BONUS)
		else 0
	return xp, coin
end

local function buildKoperasiState(profile: any): Types.KoperasiState
	if type(profile) ~= "table" or type(profile.koperasi) ~= "table" then
		return {
			ownedIds = {},
			equippedId = nil,
			xpBonus = 0,
			coinBonus = 0,
		}
	end
	local raw = profile.koperasi
	local ownedList, ownedSet = sanitizeOwnedIds(raw.ownedIds)
	local equippedId: string? = if type(raw.equippedId) == "string"
		and ITEMS_BY_ID[raw.equippedId] ~= nil
		and ownedSet[raw.equippedId]
		then raw.equippedId
		else nil
	local xpBonus, coinBonus = computeEquippedBonus(equippedId, ownedSet)
	return {
		ownedIds = ownedList,
		equippedId = equippedId,
		xpBonus = xpBonus,
		coinBonus = coinBonus,
	}
end

local function fetchProfileV4(dataService: any, userId: number): Types.ProfileV4?
	if dataService == nil or type(dataService.getProfileV2) ~= "function" then
		return nil
	end
	local ok, profile = pcall(dataService.getProfileV2, userId)
	if ok and type(profile) == "table" then
		return profile :: Types.ProfileV4
	end
	return nil
end

local function getNpcDiscount(userId: number): number
	local npcMemory = getNpcMemory()
	if npcMemory == nil or type(npcMemory.getDiscount) ~= "function" then
		return 0
	end
	-- v7 hook: expects a discount fraction in [0, 0.15] (e.g. 0.10 = 10% off).
	local ok, raw = pcall(npcMemory.getDiscount, userId, "koperasi")
	if not ok or not isFiniteNumber(raw) or raw <= 0 then
		return 0
	end
	return math.min(MAX_DISCOUNT_RATE, raw)
end

local function refundPurchase(
	economy: any,
	userId: number,
	item: Types.KoperasiItemDef,
	amount: number
): (boolean, any)
	if economy == nil or type(economy.awardActivity) ~= "function" or amount <= 0 then
		return false, nil
	end
	local ok, result = pcall(
		economy.awardActivity,
		userId,
		"refund_koperasi_" .. item.id,
		amount,
		0,
		nil
	)
	if ok and type(result) == "table" and result.ok then
		local ecoProfile = if type(economy.getProfile) == "function"
			then economy.getProfile(userId)
			else nil
		return true, ecoProfile
	end
	warn(
		string.format(
			"[KoperasiService] Gagal refund userId=%d item=%s (%d koin): %s",
			userId,
			item.id,
			amount,
			tostring(if ok then result and result.message else result)
		)
	)
	return false, nil
end

local function notifyPostBuyHooks(
	userId: number,
	item: Types.KoperasiItemDef,
	ownedCount: number
): boolean
	local quest = getQuest()
	if quest ~= nil and type(quest.recordEvent) == "function" then
		local ok, err = pcall(quest.recordEvent, userId, "koperasi_buy", item.id, 1)
		if not ok then
			warn(string.format("[KoperasiService] recordEvent gagal: %s", tostring(err)))
		end
	end

	local badgeAwarded = false
	if ownedCount >= KOLEKTOR_UNLOCK_COUNT then
		local report = getReport()
		if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
			local ok, awarded = pcall(report.recordSchoolActivityBadge, userId, BADGE_KOLEKTOR_ID)
			if ok then
				badgeAwarded = awarded == true
			else
				warn(string.format("[KoperasiService] recordBadge gagal: %s", tostring(awarded)))
			end
		end
	end

	return badgeAwarded
end

local function withPurchaseLock(userId: number, action: () -> (boolean, any)): (boolean, any)
	if activePurchases[userId] then
		return false,
			{
				ok = false,
				reason = "in_flight",
				message = "Pembelian koperasi sebelumnya sedang diproses. Tunggu sebentar.",
			}
	end
	activePurchases[userId] = true
	local callOk, okStatus, payload = pcall(action)
	activePurchases[userId] = nil
	if not callOk then
		warn(string.format("[KoperasiService] Error userId=%d: %s", userId, tostring(okStatus)))
		return false,
			{
				ok = false,
				reason = "internal_error",
				message = "Terjadi kesalahan di koperasi. Coba sebentar lagi.",
			}
	end
	return okStatus, payload
end

local KoperasiService = {}

function KoperasiService.start(deps: KoperasiServiceDeps?): ()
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
			activePurchases[player.UserId] = nil
		end)
	end
end

local function applyDiscountToPrice(basePrice: number, discount: number): number
	if basePrice <= 0 or discount <= 0 then
		return basePrice
	end
	local multiplier = math.clamp(1.0 - discount, 1.0 - MAX_DISCOUNT_RATE, 1.0)
	return math.max(1, math.floor(basePrice * multiplier + 0.5))
end

local function normalizeBasePrice(rawPrice: any): number
	if isFiniteNumber(rawPrice) and rawPrice > 0 then
		return math.floor(rawPrice)
	end
	return 0
end

function KoperasiService.getEffectivePrice(userId: number, item: Types.KoperasiItemDef): number
	local basePrice = normalizeBasePrice(item.coinPrice)
	if basePrice == 0 then
		return 0
	end
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return basePrice
	end
	return applyDiscountToPrice(basePrice, getNpcDiscount(safeUserId))
end

function KoperasiService.getCatalog(
	userId: number
): { items: { KoperasiCatalogItem }, state: Types.KoperasiState }
	local safeUserId = sanitizeUserId(userId)
	local discount = if safeUserId ~= nil then getNpcDiscount(safeUserId) else 0
	local items: { KoperasiCatalogItem } = {}
	for _, item in ipairs(KOPERASI_CONFIG.items) do
		local basePrice = normalizeBasePrice(item.coinPrice)
		table.insert(items, {
			id = item.id,
			name = item.name,
			coinPrice = item.coinPrice,
			effectivePrice = applyDiscountToPrice(basePrice, discount),
			xpBonus = item.xpBonus,
			coinBonus = item.coinBonus,
			category = item.category,
		})
	end
	local profile = if safeUserId ~= nil
		then fetchProfileV4(getDataPersistence(), safeUserId)
		else nil
	return {
		items = items,
		state = buildKoperasiState(profile),
	}
end

function KoperasiService.buy(player: Player, itemId: string): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end
	local cleanId = validateItemId(itemId)
	local item = if cleanId ~= nil then ITEMS_BY_ID[cleanId] else nil
	if item == nil then
		return false,
			{
				ok = false,
				reason = "unknown_item",
				message = "Barang tidak tersedia di Koperasi Sekolah.",
			}
	end

	local dataService = getDataPersistence()
	local economy = getEconomy()
	if
		dataService == nil
		or type(dataService.updateProfileV4) ~= "function"
		or economy == nil
		or type(economy.spendCurrency) ~= "function"
	then
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				message = "Layanan koperasi belum siap. Coba sebentar lagi.",
			}
	end

	return withPurchaseLock(userId, function(): (boolean, any)
		local currentProfile = fetchProfileV4(dataService, userId)
		if currentProfile ~= nil and type(currentProfile.koperasi) == "table" then
			local _, ownedSet = sanitizeOwnedIds(currentProfile.koperasi.ownedIds)
			if ownedSet[item.id] then
				return false,
					{
						ok = false,
						reason = "already_owned",
						itemId = item.id,
						message = string.format("Kamu sudah memiliki %s.", item.name),
					}
			end
		end

		local price = KoperasiService.getEffectivePrice(userId, item)
		local updatedEconomy: any = nil
		if price > 0 then
			local paidOk, payMessage, ecoAfter =
				economy.spendCurrency(userId, price, 0, "koperasi_buy_" .. item.id)
			updatedEconomy = ecoAfter
			if not paidOk then
				return false,
					{
						ok = false,
						reason = "insufficient_coins",
						itemId = item.id,
						price = price,
						economy = ecoAfter,
						message = if type(payMessage) == "string" and #payMessage > 0
							then payMessage
							else string.format("Koin belum cukup untuk membeli %s.", item.name),
					}
			end
		end

		local duplicateMidRace = false
		local ownedCount = 0

		local callOk, savedOk, updatedProfile = pcall(
			dataService.updateProfileV4,
			userId,
			function(profile: Types.ProfileV4): Types.ProfileV4
				duplicateMidRace = false
				ownedCount = 0
				local koperasi = ensureKoperasiTable(profile)
				for _, existingId in ipairs(koperasi.ownedIds) do
					if existingId == item.id then
						duplicateMidRace = true
						ownedCount = #koperasi.ownedIds
						return profile
					end
				end
				table.insert(koperasi.ownedIds, item.id)
				ownedCount = #koperasi.ownedIds
				return profile
			end
		)

		if not callOk or not savedOk or duplicateMidRace then
			local refunded = false
			local refundedEconomy: any = nil
			if price > 0 then
				refunded, refundedEconomy = refundPurchase(economy, userId, item, price)
			end
			return false,
				{
					ok = false,
					reason = if duplicateMidRace then "already_owned" else "save_failed",
					itemId = item.id,
					price = price,
					economy = refundedEconomy or updatedEconomy,
					message = if duplicateMidRace
						then string.format(
							"Kamu sudah memiliki %s.%s",
							item.name,
							if refunded then " Koin dikembalikan." else ""
						)
						elseif refunded then "Gagal menyimpan pembelian. Koin dikembalikan."
						else "Gagal menyimpan pembelian. Hubungi admin.",
				}
		end

		local badgeAwarded = notifyPostBuyHooks(userId, item, ownedCount)
		local state = buildKoperasiState(updatedProfile)

		return true,
			{
				ok = true,
				itemId = item.id,
				itemName = item.name,
				pricePaid = price,
				ownedCount = ownedCount,
				badgeAwarded = badgeAwarded,
				economy = updatedEconomy,
				state = state,
				message = string.format("Berhasil membeli %s seharga %d Koin!", item.name, price),
			}
	end)
end

function KoperasiService.equip(player: Player, itemId: string?): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end

	local targetId: string? = nil
	if itemId ~= nil then
		local cleanId = validateItemId(itemId)
		if cleanId == nil or ITEMS_BY_ID[cleanId] == nil then
			return false,
				{
					ok = false,
					reason = "unknown_item",
					message = "Barang tidak ditemukan di Koperasi Sekolah.",
				}
		end
		targetId = cleanId
	end

	local dataService = getDataPersistence()
	if dataService == nil or type(dataService.updateProfileV4) ~= "function" then
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				message = "Layanan koperasi belum siap. Coba sebentar lagi.",
			}
	end

	local notOwned = false
	local callOk, savedOk, updatedProfile = pcall(
		dataService.updateProfileV4,
		userId,
		function(profile: Types.ProfileV4): Types.ProfileV4
			notOwned = false
			local koperasi = ensureKoperasiTable(profile)
			if targetId == nil then
				koperasi.equippedId = nil
				return profile
			end
			local _, ownedSet = sanitizeOwnedIds(koperasi.ownedIds)
			if not ownedSet[targetId] then
				notOwned = true
				return profile
			end
			koperasi.equippedId = targetId
			return profile
		end
	)

	if not callOk or not savedOk then
		return false,
			{
				ok = false,
				reason = "save_failed",
				itemId = targetId,
				message = "Gagal memperbarui alat tulis yang dipakai.",
			}
	end

	if notOwned then
		return false,
			{
				ok = false,
				reason = "not_owned",
				itemId = targetId,
				message = "Kamu belum memiliki barang tersebut.",
			}
	end

	local state = buildKoperasiState(updatedProfile)
	local item = if targetId ~= nil then ITEMS_BY_ID[targetId] else nil
	local message = if item ~= nil
		then string.format("%s sekarang dipakai!", item.name)
		else "Alat tulis dilepas."

	return true,
		{
			ok = true,
			equippedId = targetId,
			state = state,
			message = message,
		}
end

function KoperasiService.getStudyBonus(userId: number): { xpBonus: number, coinBonus: number }
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return { xpBonus = 0, coinBonus = 0 }
	end
	local profile = fetchProfileV4(getDataPersistence(), safeUserId)
	local state = buildKoperasiState(profile)
	return {
		xpBonus = state.xpBonus,
		coinBonus = state.coinBonus,
	}
end

function KoperasiService.stop(): ()
	started = false
	if removingConn ~= nil then
		removingConn:Disconnect()
		removingConn = nil
	end
	table.clear(activePurchases)
	table.clear(serviceCache)
	depsRef = {}
end

return KoperasiService
