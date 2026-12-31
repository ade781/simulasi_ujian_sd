--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type FarmServiceDeps = {
	dataPersistenceService: any?,
	economyService: any?,
	progressionService: any?,
	questService: any?,
	clubService: any?,
	reportService: any?,
}

type RawFarmPlot = {
	cropId: string?,
	plantedAt: number?,
	watered: boolean,
	readyAt: number?,
}

local FARM_CONFIG = Config.FARM_CONFIG
local PLOT_COUNT = FARM_CONFIG.plotCount
local WATER_SPEED_MULT = math.max(1.0, FARM_CONFIG.waterSpeedMult)
local MAX_CROP_BAG_QTY = 200
local MAX_ID_LENGTH = 64
local CLUB_POINTS_PER_HARVEST = 6
local BADGE_PETANI_ID = "petani_cimpon"
local TITLE_PETANI_ID = "petani_handal"
local PETANI_UNLOCK_HARVESTS = 5

local CROPS_BY_ID: { [string]: Types.CropDef } = {}
for _, crop in ipairs(FARM_CONFIG.crops) do
	CROPS_BY_ID[crop.id] = crop
end

local started = false
local removingConn: RBXScriptConnection? = nil
local inFlightUsers: { [number]: boolean } = {}
local depsRef: FarmServiceDeps = {}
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

local function validatePlotIndex(plotIndex: any): number?
	if not isFiniteNumber(plotIndex) then
		return nil
	end
	local floored = math.floor(plotIndex)
	if floored ~= plotIndex or floored < 1 or floored > PLOT_COUNT then
		return nil
	end
	return floored
end

local function validateCropId(cropId: any): string?
	if type(cropId) ~= "string" or #cropId == 0 or #cropId > MAX_ID_LENGTH then
		return nil
	end
	local trimmed = string.gsub(cropId, "^%s*(.-)%s*$", "%1")
	if #trimmed == 0 then
		return nil
	end
	return trimmed
end

local function validatePositiveInt(value: any): number?
	if not isFiniteNumber(value) or value < 1 then
		return nil
	end
	local floored = math.floor(value)
	if floored ~= value then
		return nil
	end
	return floored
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

local function makeEmptyPlot(index: number): Types.FarmPlotState
	return {
		index = index,
		cropId = nil,
		plantedAt = nil,
		watered = false,
		readyAt = nil,
		remainingSec = nil,
	}
end

local function makeEmptyFarmState(): Types.FarmState
	local plots: { Types.FarmPlotState } = {}
	for i = 1, PLOT_COUNT do
		plots[i] = makeEmptyPlot(i)
	end
	return {
		plots = plots,
		cropBag = {},
		totalHarvested = 0,
	}
end

local function ensureFarmTable(profile: Types.ProfileV4): any
	if type(profile.farm) ~= "table" then
		profile.farm = {
			plots = {},
			cropBag = {},
			totalHarvested = 0,
		}
	end
	local farm = profile.farm
	if type(farm.plots) ~= "table" then
		farm.plots = {}
	end
	for i = 1, PLOT_COUNT do
		local plot = farm.plots[i]
		if type(plot) ~= "table" then
			farm.plots[i] = {
				cropId = nil,
				plantedAt = nil,
				watered = false,
				readyAt = nil,
			}
		else
			if type(plot.cropId) ~= "string" or #plot.cropId == 0 then
				plot.cropId = nil
			end
			if not isFiniteNumber(plot.plantedAt) or plot.plantedAt < 0 then
				plot.plantedAt = nil
			else
				plot.plantedAt = math.floor(plot.plantedAt)
			end
			plot.watered = plot.watered == true
			if not isFiniteNumber(plot.readyAt) or plot.readyAt < 0 then
				plot.readyAt = nil
			else
				plot.readyAt = math.floor(plot.readyAt)
			end
		end
	end
	if type(farm.cropBag) ~= "table" then
		farm.cropBag = {}
	end
	if not isFiniteNumber(farm.totalHarvested) or farm.totalHarvested < 0 then
		farm.totalHarvested = 0
	else
		farm.totalHarvested = math.floor(farm.totalHarvested)
	end
	return farm
end

local function cloneCropBag(rawBag: any): { [string]: number }
	local out: { [string]: number } = {}
	if type(rawBag) ~= "table" then
		return out
	end
	for cropId, qty in pairs(rawBag) do
		if type(cropId) == "string" and #cropId > 0 and isFiniteNumber(qty) and qty > 0 then
			local floored = math.min(MAX_CROP_BAG_QTY, math.floor(qty))
			if floored > 0 then
				out[cropId] = floored
			end
		end
	end
	return out
end

local function buildFarmState(profile: any, now: number): Types.FarmState
	local state = makeEmptyFarmState()
	if type(profile) ~= "table" or type(profile.farm) ~= "table" then
		return state
	end
	local farm = profile.farm
	local rawPlots = if type(farm.plots) == "table" then farm.plots else {}
	for i = 1, PLOT_COUNT do
		local rawPlot = rawPlots[i]
		if type(rawPlot) == "table" then
			local cropId = rawPlot.cropId
			local readyAt = rawPlot.readyAt
			if
				type(cropId) == "string"
				and CROPS_BY_ID[cropId] ~= nil
				and isFiniteNumber(readyAt)
				and readyAt >= 0
			then
				local readyInt = math.floor(readyAt)
				local plantedAt = if isFiniteNumber(rawPlot.plantedAt)
						and rawPlot.plantedAt >= 0
					then math.floor(rawPlot.plantedAt)
					else nil
				state.plots[i] = {
					index = i,
					cropId = cropId,
					plantedAt = plantedAt,
					watered = rawPlot.watered == true,
					readyAt = readyInt,
					remainingSec = math.max(0, readyInt - now),
				}
			end
		end
	end
	state.cropBag = cloneCropBag(farm.cropBag)
	state.totalHarvested = if isFiniteNumber(farm.totalHarvested)
			and farm.totalHarvested >= 0
		then math.floor(farm.totalHarvested)
		else 0
	return state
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

local function refundSeedCost(economy: any, userId: number, crop: Types.CropDef): (boolean, any)
	if economy == nil or type(economy.awardActivity) ~= "function" then
		return false, nil
	end
	local ok, result =
		pcall(economy.awardActivity, userId, "refund_farm_seed_" .. crop.id, crop.seedCost, 0, nil)
	if ok and type(result) == "table" and result.ok then
		local ecoProfile = if type(economy.getProfile) == "function"
			then economy.getProfile(userId)
			else nil
		return true, ecoProfile
	end
	warn(
		string.format(
			"[FarmService] Gagal refund benih userId=%d crop=%s (%d koin): %s",
			userId,
			crop.id,
			crop.seedCost,
			tostring(if ok then result and result.message else result)
		)
	)
	return false, nil
end

local function notifyPostHarvestHooks(
	userId: number,
	crop: Types.CropDef,
	newTotalHarvested: number
): (boolean, boolean)
	local progression = getProgression()
	if progression ~= nil and type(progression.addXp) == "function" then
		local ok, err = pcall(progression.addXp, userId, crop.xpValue, "farm_harvest_" .. crop.id)
		if not ok then
			warn(string.format("[FarmService] addXp gagal: %s", tostring(err)))
		end
	end

	local quest = getQuest()
	if quest ~= nil and type(quest.recordEvent) == "function" then
		local ok, err = pcall(quest.recordEvent, userId, "farm_harvest", crop.id, 1)
		if not ok then
			warn(string.format("[FarmService] recordEvent gagal: %s", tostring(err)))
		end
	end

	local club = getClub()
	if club ~= nil and type(club.addPoints) == "function" then
		local ok, err = pcall(club.addPoints, userId, CLUB_POINTS_PER_HARVEST, "farm_harvest")
		if not ok then
			warn(string.format("[FarmService] ClubService.addPoints gagal: %s", tostring(err)))
		end
	end

	local badgeAwarded = false
	local titleUnlocked = false
	if newTotalHarvested >= PETANI_UNLOCK_HARVESTS then
		local report = getReport()
		if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
			local ok, awarded = pcall(report.recordSchoolActivityBadge, userId, BADGE_PETANI_ID)
			if ok then
				badgeAwarded = awarded == true
			else
				warn(string.format("[FarmService] recordBadge gagal: %s", tostring(awarded)))
			end
		end
		if progression ~= nil and type(progression.unlockTitle) == "function" then
			local ok, unlocked = pcall(progression.unlockTitle, userId, TITLE_PETANI_ID)
			if ok then
				titleUnlocked = unlocked == true
			else
				warn(string.format("[FarmService] unlockTitle gagal: %s", tostring(unlocked)))
			end
		end
	end

	return badgeAwarded, titleUnlocked
end

local function clearPlot(plot: RawFarmPlot): ()
	plot.cropId = nil
	plot.plantedAt = nil
	plot.watered = false
	plot.readyAt = nil
end

local function withUserLock(userId: number, action: () -> (boolean, any)): (boolean, any)
	if inFlightUsers[userId] then
		return false,
			{
				ok = false,
				reason = "in_flight",
				message = "Aksi kebun sebelumnya sedang diproses. Tunggu sebentar.",
			}
	end
	inFlightUsers[userId] = true
	local callOk, okStatus, payload = pcall(action)
	inFlightUsers[userId] = nil
	if not callOk then
		warn(string.format("[FarmService] Error userId=%d: %s", userId, tostring(okStatus)))
		return false,
			{
				ok = false,
				reason = "internal_error",
				message = "Terjadi kesalahan di kebun. Coba sebentar lagi.",
			}
	end
	return okStatus, payload
end

local FarmService = {}

function FarmService.start(deps: FarmServiceDeps?): ()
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

function FarmService.getState(userId: number): Types.FarmState
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return makeEmptyFarmState()
	end
	local profile = fetchProfileV4(getDataPersistence(), safeUserId)
	return buildFarmState(profile, os.time())
end

function FarmService.plant(player: Player, plotIndex: number, cropId: string): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end
	local idx = validatePlotIndex(plotIndex)
	if idx == nil then
		return false,
			{
				ok = false,
				reason = "invalid_plot",
				message = string.format("Nomor petak harus antara 1 sampai %d.", PLOT_COUNT),
			}
	end
	local cleanCropId = validateCropId(cropId)
	local crop = if cleanCropId ~= nil then CROPS_BY_ID[cleanCropId] else nil
	if crop == nil then
		return false,
			{
				ok = false,
				reason = "unknown_crop",
				message = "Jenis tanaman tidak tersedia di Kebun Sekolah.",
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
				message = "Layanan kebun belum siap. Coba sebentar lagi.",
			}
	end

	return withUserLock(userId, function(): (boolean, any)
		local currentProfile = fetchProfileV4(dataService, userId)
		if currentProfile ~= nil and type(currentProfile.farm) == "table" then
			local plots = currentProfile.farm.plots
			local existing = if type(plots) == "table" then plots[idx] else nil
			if type(existing) == "table" and existing.cropId ~= nil then
				return false,
					{
						ok = false,
						reason = "plot_occupied",
						plotIndex = idx,
						message = string.format("Petak %d masih ditanami. Panen dulu!", idx),
					}
			end
		end

		local updatedEconomy: any = nil
		if crop.seedCost > 0 then
			local paidOk, payMessage, ecoAfter =
				economy.spendCurrency(userId, crop.seedCost, 0, "farm_seed_" .. crop.id)
			updatedEconomy = ecoAfter
			if not paidOk then
				return false,
					{
						ok = false,
						reason = "insufficient_coins",
						plotIndex = idx,
						cropId = crop.id,
						economy = ecoAfter,
						message = if type(payMessage) == "string" and #payMessage > 0
							then payMessage
							else string.format("Koin belum cukup untuk benih %s.", crop.name),
					}
			end
		end

		local now = os.time()
		local readyAt = now + crop.growSec
		local occupiedDuringUpdate = false

		local callOk, savedOk, updatedProfile = pcall(
			dataService.updateProfileV4,
			userId,
			function(profile: Types.ProfileV4): Types.ProfileV4
				occupiedDuringUpdate = false
				local farm = ensureFarmTable(profile)
				local plot = farm.plots[idx]
				if plot.cropId ~= nil then
					occupiedDuringUpdate = true
					return profile
				end
				plot.cropId = crop.id
				plot.plantedAt = now
				plot.watered = false
				plot.readyAt = readyAt
				return profile
			end
		)

		if not callOk or not savedOk or occupiedDuringUpdate then
			local refunded = false
			local refundedEconomy: any = nil
			if crop.seedCost > 0 then
				refunded, refundedEconomy = refundSeedCost(economy, userId, crop)
			end
			return false,
				{
					ok = false,
					reason = if occupiedDuringUpdate then "plot_occupied" else "save_failed",
					plotIndex = idx,
					cropId = crop.id,
					economy = refundedEconomy or updatedEconomy,
					message = if occupiedDuringUpdate
						then string.format(
							"Petak %d sudah terisi.%s",
							idx,
							if refunded then " Koin benih dikembalikan." else ""
						)
						elseif refunded then "Gagal menanam. Koin benih dikembalikan."
						else "Gagal menanam benih. Hubungi admin.",
				}
		end

		local state = buildFarmState(updatedProfile, now)
		return true,
			{
				ok = true,
				plotIndex = idx,
				cropId = crop.id,
				cropName = crop.name,
				plantedAt = now,
				readyAt = readyAt,
				remainingSec = math.max(0, readyAt - now),
				seedCost = crop.seedCost,
				economy = updatedEconomy,
				state = state,
				message = string.format("Berhasil menanam %s di petak %d!", crop.name, idx),
			}
	end)
end

function FarmService.water(player: Player, plotIndex: number): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end
	local idx = validatePlotIndex(plotIndex)
	if idx == nil then
		return false,
			{
				ok = false,
				reason = "invalid_plot",
				message = string.format("Nomor petak harus antara 1 sampai %d.", PLOT_COUNT),
			}
	end

	local dataService = getDataPersistence()
	if dataService == nil or type(dataService.updateProfileV4) ~= "function" then
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				message = "Layanan kebun belum siap. Coba sebentar lagi.",
			}
	end

	return withUserLock(userId, function(): (boolean, any)
		local now = os.time()
		local failReason: string? = nil
		local wateredCropId: string? = nil
		local prevRemaining = 0
		local newRemaining = 0
		local newReadyAt = 0

		local callOk, savedOk, updatedProfile = pcall(
			dataService.updateProfileV4,
			userId,
			function(profile: Types.ProfileV4): Types.ProfileV4
				failReason = nil
				wateredCropId = nil
				prevRemaining = 0
				newRemaining = 0
				newReadyAt = 0

				local farm = ensureFarmTable(profile)
				local plot = farm.plots[idx]
				if plot.cropId == nil or plot.readyAt == nil then
					failReason = "plot_empty"
					return profile
				end
				if plot.watered then
					failReason = "already_watered"
					return profile
				end
				local remaining = plot.readyAt - now
				if remaining <= 0 then
					failReason = "already_ready"
					return profile
				end

				prevRemaining = remaining
				newRemaining = math.max(1, math.floor(remaining / WATER_SPEED_MULT))
				newReadyAt = now + newRemaining
				wateredCropId = plot.cropId
				plot.watered = true
				plot.readyAt = newReadyAt
				return profile
			end
		)

		if not callOk or not savedOk then
			return false,
				{
					ok = false,
					reason = "save_failed",
					plotIndex = idx,
					message = "Gagal menyiram tanaman. Coba sebentar lagi.",
				}
		end

		if failReason ~= nil then
			local message = if failReason == "plot_empty"
				then string.format("Petak %d masih kosong.", idx)
				elseif failReason == "already_watered" then string.format(
					"Petak %d sudah disiram sebelumnya.",
					idx
				)
				else string.format("Tanaman di petak %d sudah siap panen!", idx)
			return false,
				{
					ok = false,
					reason = failReason,
					plotIndex = idx,
					message = message,
				}
		end

		local state = buildFarmState(updatedProfile, now)
		local crop = if wateredCropId ~= nil then CROPS_BY_ID[wateredCropId] else nil
		local label = if crop ~= nil then crop.name else tostring(wateredCropId)
		return true,
			{
				ok = true,
				plotIndex = idx,
				cropId = wateredCropId,
				readyAt = newReadyAt,
				remainingSec = newRemaining,
				previousRemainingSec = prevRemaining,
				state = state,
				message = string.format(
					"%s disiram! Waktu tumbuh jadi %d detik.",
					label,
					newRemaining
				),
			}
	end)
end

function FarmService.harvest(player: Player, plotIndex: number): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end
	local idx = validatePlotIndex(plotIndex)
	if idx == nil then
		return false,
			{
				ok = false,
				reason = "invalid_plot",
				message = string.format("Nomor petak harus antara 1 sampai %d.", PLOT_COUNT),
			}
	end

	local dataService = getDataPersistence()
	if dataService == nil or type(dataService.updateProfileV4) ~= "function" then
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				message = "Layanan kebun belum siap. Coba sebentar lagi.",
			}
	end

	return withUserLock(userId, function(): (boolean, any)
		local now = os.time()
		local failReason: string? = nil
		local harvestedCropId: string? = nil
		local remainingToReady = 0
		local newBagQty = 0
		local newTotalHarvested = 0

		local callOk, savedOk, updatedProfile = pcall(
			dataService.updateProfileV4,
			userId,
			function(profile: Types.ProfileV4): Types.ProfileV4
				failReason = nil
				harvestedCropId = nil
				remainingToReady = 0
				newBagQty = 0
				newTotalHarvested = 0

				local farm = ensureFarmTable(profile)
				local plot = farm.plots[idx]
				if plot.cropId == nil or plot.readyAt == nil then
					failReason = "plot_empty"
					return profile
				end
				local crop = CROPS_BY_ID[plot.cropId]
				if crop == nil then
					failReason = "unknown_crop"
					return profile
				end
				local remaining = plot.readyAt - now
				if remaining > 0 then
					failReason = "not_ready"
					remainingToReady = remaining
					return profile
				end

				local bag = farm.cropBag
				local currentQty = if isFiniteNumber(bag[crop.id])
					then math.floor(bag[crop.id])
					else 0
				if currentQty >= MAX_CROP_BAG_QTY then
					failReason = "bag_full"
					return profile
				end

				harvestedCropId = crop.id
				clearPlot(plot)
				newBagQty = math.min(MAX_CROP_BAG_QTY, currentQty + 1)
				bag[crop.id] = newBagQty
				farm.totalHarvested += 1
				newTotalHarvested = farm.totalHarvested
				return profile
			end
		)

		if not callOk or not savedOk then
			return false,
				{
					ok = false,
					reason = "save_failed",
					plotIndex = idx,
					message = "Gagal memanen tanaman. Coba sebentar lagi.",
				}
		end

		if failReason ~= nil or harvestedCropId == nil then
			local message = if failReason == "plot_empty"
				then string.format("Petak %d masih kosong.", idx)
				elseif failReason == "not_ready" then string.format(
					"Belum siap panen. Tunggu %d detik lagi.",
					remainingToReady
				)
				elseif failReason == "bag_full" then string.format(
					"Tas hasil panen penuh (%d).",
					MAX_CROP_BAG_QTY
				)
				else "Tanaman tidak dapat dipanen."
			return false,
				{
					ok = false,
					reason = failReason or "harvest_failed",
					plotIndex = idx,
					remainingSec = remainingToReady,
					message = message,
				}
		end

		local crop = CROPS_BY_ID[harvestedCropId]
		local badgeAwarded, titleUnlocked = notifyPostHarvestHooks(userId, crop, newTotalHarvested)
		local state = buildFarmState(updatedProfile, now)

		return true,
			{
				ok = true,
				plotIndex = idx,
				cropId = crop.id,
				cropName = crop.name,
				qtyInBag = newBagQty,
				totalHarvested = newTotalHarvested,
				xpAdded = crop.xpValue,
				badgeAwarded = badgeAwarded,
				titleUnlocked = titleUnlocked,
				state = state,
				message = string.format(
					"Mantap! Panen %s berhasil (+%d XP).",
					crop.name,
					crop.xpValue
				),
			}
	end)
end

function FarmService.sell(player: Player, cropId: string?, qty: number?): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end

	local cleanCropId: string? = nil
	if cropId ~= nil then
		cleanCropId = validateCropId(cropId)
		if cleanCropId == nil or CROPS_BY_ID[cleanCropId] == nil then
			return false,
				{
					ok = false,
					reason = "unknown_crop",
					message = "Jenis hasil panen tidak ditemukan.",
				}
		end
	end

	local reqQty: number? = nil
	if qty ~= nil then
		reqQty = validatePositiveInt(qty)
		if reqQty == nil then
			return false,
				{
					ok = false,
					reason = "invalid_qty",
					message = "Jumlah jual harus bilangan bulat positif.",
				}
		end
	end

	local dataService = getDataPersistence()
	local economy = getEconomy()
	if
		dataService == nil
		or type(dataService.updateProfileV4) ~= "function"
		or economy == nil
		or type(economy.awardActivity) ~= "function"
	then
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				message = "Layanan penjualan hasil panen belum siap.",
			}
	end

	return withUserLock(userId, function(): (boolean, any)
		local soldCount = 0
		local coinsEarned = 0
		local soldSnapshot: { [string]: number } = {}

		-- Atomically deduct cropBag BEFORE awarding coins to prevent double-sell.
		local callOk, savedOk, updatedProfile = pcall(
			dataService.updateProfileV4,
			userId,
			function(profile: Types.ProfileV4): Types.ProfileV4
				soldCount = 0
				coinsEarned = 0
				soldSnapshot = {}

				local farm = ensureFarmTable(profile)
				local bag = farm.cropBag
				if cleanCropId ~= nil then
					local crop = CROPS_BY_ID[cleanCropId]
					local owned = if isFiniteNumber(bag[cleanCropId])
						then math.floor(bag[cleanCropId])
						else 0
					if owned > 0 then
						local take = if reqQty ~= nil then math.min(owned, reqQty) else owned
						if take > 0 then
							soldCount = take
							coinsEarned = take * crop.sellValue
							soldSnapshot[cleanCropId] = take
							local left = owned - take
							bag[cleanCropId] = if left > 0 then left else nil
						end
					end
				else
					for id, amount in pairs(bag) do
						local crop = CROPS_BY_ID[id]
						if crop ~= nil and isFiniteNumber(amount) and amount > 0 then
							local floored = math.floor(amount)
							if floored > 0 then
								soldCount += floored
								coinsEarned += floored * crop.sellValue
								soldSnapshot[id] = floored
								bag[id] = nil
							end
						end
					end
				end
				return profile
			end
		)

		if not callOk or not savedOk then
			return false,
				{
					ok = false,
					reason = "save_failed",
					soldCount = 0,
					coinsEarned = 0,
					message = "Gagal memproses penjualan hasil panen.",
				}
		end

		if soldCount == 0 then
			return false,
				{
					ok = false,
					reason = "empty_bag",
					soldCount = 0,
					coinsEarned = 0,
					message = if cleanCropId ~= nil
						then "Stok tanaman tersebut masih kosong."
						else "Tas hasil panen masih kosong.",
				}
		end

		local rewardOk, rewardResult =
			pcall(economy.awardActivity, userId, "farm_sell", coinsEarned, 0, nil)
		if not rewardOk or type(rewardResult) ~= "table" or not rewardResult.ok then
			local restoreOk = false
			local restoreCallOk, restoreSaved = pcall(
				dataService.updateProfileV4,
				userId,
				function(profile: Types.ProfileV4): Types.ProfileV4
					local farm = ensureFarmTable(profile)
					for id, amount in pairs(soldSnapshot) do
						local cur = if isFiniteNumber(farm.cropBag[id])
							then math.floor(farm.cropBag[id])
							else 0
						farm.cropBag[id] = math.min(MAX_CROP_BAG_QTY, cur + amount)
					end
					return profile
				end
			)
			restoreOk = restoreCallOk and restoreSaved == true
			warn(
				string.format(
					"[FarmService] Gagal beri koin jual panen userId=%d (%d item): restore=%s",
					userId,
					soldCount,
					tostring(restoreOk)
				)
			)
			return false,
				{
					ok = false,
					reason = "reward_failed",
					soldCount = 0,
					coinsEarned = 0,
					message = if restoreOk
						then "Gagal menambahkan koin. Hasil panen dikembalikan."
						else "Gagal menambahkan koin hasil jual. Hubungi admin.",
				}
		end

		return true,
			{
				ok = true,
				cropId = cleanCropId,
				soldCount = soldCount,
				coinsEarned = coinsEarned,
				totalCoins = rewardResult.totalCoins,
				state = buildFarmState(updatedProfile, os.time()),
				message = string.format(
					"Berhasil menjual %d hasil panen seharga %d Koin!",
					soldCount,
					coinsEarned
				),
			}
	end)
end

function FarmService.consumeCropForRecipe(
	userId: number,
	cropId: string,
	qty: number
): (boolean, string?)
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return false, "invalid_user"
	end
	local cleanCropId = validateCropId(cropId)
	if cleanCropId == nil or CROPS_BY_ID[cleanCropId] == nil then
		return false, "unknown_crop"
	end
	local needed = validatePositiveInt(qty)
	if needed == nil then
		return false, "invalid_qty"
	end

	local dataService = getDataPersistence()
	if dataService == nil or type(dataService.updateProfileV4) ~= "function" then
		return false, "service_unavailable"
	end

	local insufficient = false
	local callOk, savedOk = pcall(
		dataService.updateProfileV4,
		safeUserId,
		function(profile: Types.ProfileV4): Types.ProfileV4
			insufficient = false
			local farm = ensureFarmTable(profile)
			local bag = farm.cropBag
			local owned = if isFiniteNumber(bag[cleanCropId])
				then math.floor(bag[cleanCropId])
				else 0
			if owned < needed then
				insufficient = true
				return profile
			end
			local left = owned - needed
			bag[cleanCropId] = if left > 0 then left else nil
			return profile
		end
	)

	if not callOk or not savedOk then
		return false, "save_failed"
	end
	if insufficient then
		return false, "insufficient_crop"
	end
	return true, nil
end

function FarmService.stop(): ()
	started = false
	if removingConn ~= nil then
		removingConn:Disconnect()
		removingConn = nil
	end
	table.clear(inFlightUsers)
	table.clear(serviceCache)
	depsRef = {}
end

return FarmService
