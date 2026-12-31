--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type FishingServiceDeps = {
	remotes: any?,
	mapRoot: Instance?,
	dataPersistenceService: any?,
	economyService: any?,
	progressionService: any?,
	weatherService: any?,
	reportService: any?,
	clubService: any?,
	questService: any?,
}

type CastState = {
	activeCast: boolean,
	biteReadyAt: number,
	biteExpiresAt: number,
	rolledSpeciesId: string?,
}

local FISHING_CONFIG = Config.FISHING_CONFIG
local STUDS_PER_METER = Config.STUDS_PER_METER
local SPOT_CENTER_M = FISHING_CONFIG.spotCenterM
local SPOT_CENTER_STUDS = Vector3.new(SPOT_CENTER_M.x, SPOT_CENTER_M.y, SPOT_CENTER_M.z)
	* STUDS_PER_METER
local SPOT_RADIUS_METERS = 14.0
local SPOT_RADIUS_STUDS = SPOT_RADIUS_METERS * STUDS_PER_METER
local SPOT_RADIUS_STUDS_SQ = SPOT_RADIUS_STUDS * SPOT_RADIUS_STUDS
local BUY_ROD_RADIUS_METERS = 16.0
local BUY_ROD_RADIUS_STUDS = BUY_ROD_RADIUS_METERS * STUDS_PER_METER
local BUY_ROD_RADIUS_STUDS_SQ = BUY_ROD_RADIUS_STUDS * BUY_ROD_RADIUS_STUDS

local BITE_WAIT_MIN_SEC = FISHING_CONFIG.biteWaitMinSec
local BITE_WAIT_MAX_SEC = FISHING_CONFIG.biteWaitMaxSec
local BITE_WINDOW_SEC = FISHING_CONFIG.biteWindowSec
local MAX_BAG_TOTAL = FISHING_CONFIG.maxBagTotal

local BADGE_PEMANCING_ID = "pemancing_cimpon"
local BADGE_MIN_CAUGHT = 5
local MAX_ROD_ID_LENGTH = 64
local CLUB_POINTS_PER_CATCH = 2
local RAIN_BOOST_BASE_MULT = 1.25

local RARITY_WEIGHTS: { [string]: number } = {
	common = 40,
	uncommon = 22,
	rare = 9,
	legendary = 3,
}

local RARITY_RANK: { [string]: number } = {
	common = 1,
	uncommon = 2,
	rare = 3,
	legendary = 4,
}

local RODS_BY_ID: { [string]: Types.FishingRodDef } = {}
local SPECIES_BY_ID: { [string]: Types.FishingSpeciesDef } = {}
local DEFAULT_ROD: Types.FishingRodDef = FISHING_CONFIG.rods[1]

for _, rod in ipairs(FISHING_CONFIG.rods) do
	RODS_BY_ID[rod.id] = rod
	if rod.coinPrice == 0 and rod.tier <= DEFAULT_ROD.tier then
		DEFAULT_ROD = rod
	end
end

for _, species in ipairs(FISHING_CONFIG.species) do
	SPECIES_BY_ID[species.id] = species
end

local started = false
local removingConn: RBXScriptConnection? = nil
local castStates: { [number]: CastState } = {}
local inFlightBuy: { [number]: boolean } = {}
local inFlightSell: { [number]: boolean } = {}
local depsRef: FishingServiceDeps = {}
local serviceCache: { [string]: any } = {}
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
	local t = typeof(player)
	if t ~= "Instance" and t ~= "table" then
		return nil
	end
	return sanitizeUserId(player.UserId)
end

local function validateRodId(rodId: any): string?
	if type(rodId) ~= "string" then
		return nil
	end
	if #rodId == 0 or #rodId > MAX_ROD_ID_LENGTH then
		return nil
	end
	local trimmed = string.gsub(rodId, "^%s*(.-)%s*$", "%1")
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

local function getWeatherService(): any?
	return resolveService("WeatherService", depsRef.weatherService)
end

local function getReportService(): any?
	return resolveService("ReportService", depsRef.reportService)
end

local function getClubService(): any?
	return resolveService("ClubService", depsRef.clubService)
end

local function getQuestService(): any?
	return resolveService("QuestService", depsRef.questService)
end

local function getWeatherInfo(): (string, number)
	local weather = getWeatherService()
	if weather == nil or type(weather.getState) ~= "function" then
		return "cerah", 0
	end

	local ok, state = pcall(weather.getState)
	if not ok or type(state) ~= "table" then
		return "cerah", 0
	end

	local weatherId = if type(state.id) == "string" then state.id else "cerah"
	local bonus = if isFiniteNumber(state.fishingRareBonus) and state.fishingRareBonus > 0
		then state.fishingRareBonus
		else 0
	return weatherId, bonus
end

local function cloneFishBag(fishBag: any): { [string]: number }
	local copy: { [string]: number } = {}
	if type(fishBag) ~= "table" then
		return copy
	end
	for speciesId, qty in pairs(fishBag) do
		if type(speciesId) == "string" and isFiniteNumber(qty) and qty > 0 then
			local floored = math.floor(qty)
			if floored > 0 then
				copy[speciesId] = floored
			end
		end
	end
	return copy
end

local function getBagTotal(fishBag: { [string]: number }): number
	local total = 0
	for _, qty in pairs(fishBag) do
		if isFiniteNumber(qty) and qty > 0 then
			total += math.floor(qty)
		end
	end
	return total
end

local function ensureOwnedRodsList(rawOwned: any): { string }
	local list: { string } = {}
	local seen: { [string]: boolean } = {}

	local function addRod(id: string): ()
		if not seen[id] and RODS_BY_ID[id] ~= nil then
			seen[id] = true
			table.insert(list, id)
		end
	end

	addRod(DEFAULT_ROD.id)
	if type(rawOwned) == "table" then
		for _, id in ipairs(rawOwned) do
			if type(id) == "string" then
				addRod(id)
			end
		end
	end
	return list
end

local function isRodOwned(fishing: any, rod: Types.FishingRodDef): boolean
	if rod.coinPrice == 0 then
		return true
	end
	if type(fishing) ~= "table" or type(fishing.ownedRods) ~= "table" then
		return false
	end
	for _, id in ipairs(fishing.ownedRods) do
		if id == rod.id then
			return true
		end
	end
	return false
end

local function getEffectiveRod(fishing: any): Types.FishingRodDef
	local best = DEFAULT_ROD
	if type(fishing) ~= "table" then
		return best
	end

	local rawTier = if isFiniteNumber(fishing.rodTier) then math.floor(fishing.rodTier) else 1
	local ownedList = ensureOwnedRodsList(fishing.ownedRods)
	for _, id in ipairs(ownedList) do
		local def = RODS_BY_ID[id]
		if def ~= nil and def.tier > best.tier then
			best = def
		end
	end

	if rawTier > best.tier then
		for _, rod in ipairs(FISHING_CONFIG.rods) do
			if rod.tier == rawTier and rod.tier > best.tier then
				best = rod
			end
		end
	end

	return best
end

local function ensureFishingTable(profile: Types.ProfileV3): any
	if type(profile.fishing) ~= "table" then
		profile.fishing = {
			rodTier = 1,
			ownedRods = { DEFAULT_ROD.id },
			totalCaught = 0,
			fishBag = {},
			bestSpeciesId = nil,
		}
	end
	local fishing = profile.fishing
	if not isFiniteNumber(fishing.rodTier) or fishing.rodTier < 1 then
		fishing.rodTier = 1
	else
		fishing.rodTier = math.floor(fishing.rodTier)
	end
	fishing.ownedRods = ensureOwnedRodsList(fishing.ownedRods)
	if not isFiniteNumber(fishing.totalCaught) or fishing.totalCaught < 0 then
		fishing.totalCaught = 0
	else
		fishing.totalCaught = math.floor(fishing.totalCaught)
	end
	if type(fishing.fishBag) ~= "table" then
		fishing.fishBag = {}
	end
	if type(fishing.bestSpeciesId) ~= "string" or #fishing.bestSpeciesId == 0 then
		fishing.bestSpeciesId = nil
	end
	return fishing
end

local function isWithinSpotProximity(player: Player, maxRadiusStudsSq: number?): boolean
	local character = player.Character
	if typeof(character) ~= "Instance" then
		return false
	end

	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil and character:IsA("Model") then
		root = character.PrimaryPart
	end
	if root == nil or not root:IsA("BasePart") then
		return false
	end

	local limitSq = if maxRadiusStudsSq ~= nil then maxRadiusStudsSq else SPOT_RADIUS_STUDS_SQ
	local pos = root.Position
	local dx = pos.X - SPOT_CENTER_STUDS.X
	local dz = pos.Z - SPOT_CENTER_STUDS.Z
	return (dx * dx + dz * dz) <= limitSq
end

local function pickSpecies(rod: Types.FishingRodDef): Types.FishingSpeciesDef
	local weatherId, weatherRareBonus = getWeatherInfo()
	local isRainState = weatherId == "gerimis" or weatherId == "hujan_ringan"
	local totalRareBonus = rod.rareBonus + weatherRareBonus

	local candidates: { Types.FishingSpeciesDef } = {}
	local weights: { number } = {}
	local totalWeight = 0

	for _, species in ipairs(FISHING_CONFIG.species) do
		if species.minRodTier <= rod.tier then
			local base = RARITY_WEIGHTS[species.rarity] or 10
			local weight = base
			if species.rarity == "uncommon" then
				weight = base * (1.0 + totalRareBonus * 0.5)
			elseif species.rarity == "rare" then
				weight = base * (1.0 + totalRareBonus)
			elseif species.rarity == "legendary" then
				weight = base * (1.0 + totalRareBonus * 1.5)
			end
			if isRainState and species.rainBoost then
				weight *= RAIN_BOOST_BASE_MULT + weatherRareBonus
			end
			if weight > 0 then
				table.insert(candidates, species)
				table.insert(weights, weight)
				totalWeight += weight
			end
		end
	end

	if #candidates == 0 or totalWeight <= 0 then
		return FISHING_CONFIG.species[1]
	end

	local roll = rng:NextNumber() * totalWeight
	local cumulative = 0
	for index, species in ipairs(candidates) do
		cumulative += weights[index]
		if roll <= cumulative then
			return species
		end
	end

	return candidates[#candidates]
end

local function isBetterSpecies(candidate: Types.FishingSpeciesDef, currentBestId: string?): boolean
	if currentBestId == nil then
		return true
	end
	local existing = SPECIES_BY_ID[currentBestId]
	if existing == nil then
		return true
	end
	if candidate.coinValue ~= existing.coinValue then
		return candidate.coinValue > existing.coinValue
	end
	local candidateRank = RARITY_RANK[candidate.rarity] or 0
	local existingRank = RARITY_RANK[existing.rarity] or 0
	return candidateRank > existingRank
end

local function clearUserTransient(userId: number): ()
	castStates[userId] = nil
	inFlightBuy[userId] = nil
	inFlightSell[userId] = nil
end

local function notifyPostCatchHooks(
	userId: number,
	species: Types.FishingSpeciesDef,
	newTotalCaught: number
): boolean
	local progression = getProgression()
	if progression ~= nil and type(progression.addXp) == "function" then
		local ok, err = pcall(progression.addXp, userId, species.xpValue, "fishing_" .. species.id)
		if not ok then
			warn(`[FishingService] ProgressionService.addXp failed: {tostring(err)}`)
		end
	end

	local club = getClubService()
	if club ~= nil then
		local clubFn = if type(club.addPoints) == "function"
			then club.addPoints
			elseif type(club.recordActivity) == "function" then club.recordActivity
			else nil
		if clubFn ~= nil then
			local ok, err = pcall(clubFn, userId, CLUB_POINTS_PER_CATCH, "fishing")
			if not ok then
				warn(`[FishingService] ClubService hook failed: {tostring(err)}`)
			end
		end
	end

	local quest = getQuestService()
	if quest ~= nil and type(quest.recordEvent) == "function" then
		pcall(quest.recordEvent, userId, "fish_catch", species.id, 1)
	end

	local badgeAwarded = false
	if newTotalCaught >= BADGE_MIN_CAUGHT then
		local report = getReportService()
		if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
			local ok, awarded = pcall(report.recordSchoolActivityBadge, userId, BADGE_PEMANCING_ID)
			if ok then
				badgeAwarded = awarded == true
			else
				warn(`[FishingService] recordSchoolActivityBadge failed: {tostring(awarded)}`)
			end
		end
	end

	return badgeAwarded
end

local function refundRodPurchase(
	economy: any,
	userId: number,
	rod: Types.FishingRodDef
): (boolean, any)
	if economy == nil or type(economy.awardActivity) ~= "function" then
		return false, nil
	end
	local ok, result =
		pcall(economy.awardActivity, userId, "refund_fishing_rod_" .. rod.id, rod.coinPrice, 0, nil)
	if ok and type(result) == "table" and result.ok then
		local profile = if type(economy.getProfile) == "function"
			then economy.getProfile(userId)
			else nil
		return true, profile
	end
	warn(
		string.format(
			"[FishingService] Gagal refund userId=%d rod=%s (%d koin): %s",
			userId,
			rod.id,
			rod.coinPrice,
			tostring(if ok then result and result.message else result)
		)
	)
	return false, nil
end

local function fetchProfileV3(dataService: any, userId: number): Types.ProfileV3?
	if dataService == nil or type(dataService.getProfileV2) ~= "function" then
		return nil
	end
	local ok, profile = pcall(dataService.getProfileV2, userId)
	if ok and type(profile) == "table" then
		return profile :: Types.ProfileV3
	end
	return nil
end

local FishingService = {}

function FishingService.start(deps: FishingServiceDeps?): ()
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
			clearUserTransient(player.UserId)
		end)
	end

	print(
		string.format(
			"[FishingService] Siap (%d joran, %d spesies) di Nana Pancing.",
			#FISHING_CONFIG.rods,
			#FISHING_CONFIG.species
		)
	)
end

function FishingService.getState(userId: number): any
	local safeUserId = sanitizeUserId(userId)
	local castState = if safeUserId ~= nil then castStates[safeUserId] else nil
	local now = os.clock()
	local isActiveCast = castState ~= nil and castState.activeCast

	local state: any = {
		rodTier = DEFAULT_ROD.tier,
		ownedRods = { DEFAULT_ROD.id },
		totalCaught = 0,
		fishBag = {},
		bestSpeciesId = nil,
		activeCast = isActiveCast,
		biteReadyInSec = if isActiveCast and castState ~= nil
			then math.max(0, castState.biteReadyAt - now)
			else nil,
		biteExpiresInSec = if isActiveCast and castState ~= nil
			then math.max(0, castState.biteExpiresAt - now)
			else nil,
	}

	if safeUserId == nil then
		return state
	end

	local dataService = getDataPersistence()
	local profile = fetchProfileV3(dataService, safeUserId)
	if profile == nil or type(profile.fishing) ~= "table" then
		return state
	end

	local fishing = profile.fishing
	local rod = getEffectiveRod(fishing)
	state.rodTier = rod.tier
	state.ownedRods = ensureOwnedRodsList(fishing.ownedRods)
	state.totalCaught = if isFiniteNumber(fishing.totalCaught) and fishing.totalCaught >= 0
		then math.floor(fishing.totalCaught)
		else 0
	state.fishBag = cloneFishBag(fishing.fishBag)
	state.bestSpeciesId = if type(fishing.bestSpeciesId) == "string"
			and #fishing.bestSpeciesId > 0
		then fishing.bestSpeciesId
		else nil

	return state
end

function FishingService.cast(player: Player): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false,
			{
				ok = false,
				reason = "invalid_player",
				message = "Pemain tidak valid.",
			}
	end

	local now = os.clock()
	local existing = castStates[userId]
	if existing ~= nil and existing.activeCast then
		if now <= existing.biteExpiresAt then
			return false,
				{
					ok = false,
					reason = "already_cast",
					message = "Kailmu masih terlempar di air! Tunggu ikan menggigit.",
				}
		end
		castStates[userId] = nil
	end

	if not isWithinSpotProximity(player) then
		return false,
			{
				ok = false,
				reason = "too_far",
				message = "Dekati spot memancing Nana Pancing terlebih dahulu.",
			}
	end

	local dataService = getDataPersistence()
	local profile = fetchProfileV3(dataService, userId)
	local rod = getEffectiveRod(if profile ~= nil then profile.fishing else nil)

	local baseWait = BITE_WAIT_MIN_SEC + rng:NextNumber() * (BITE_WAIT_MAX_SEC - BITE_WAIT_MIN_SEC)
	local biteWaitSec = baseWait / math.max(1.0, rod.biteSpeedMult)
	local biteReadyAt = now + biteWaitSec
	local biteExpiresAt = biteReadyAt + BITE_WINDOW_SEC

	castStates[userId] = {
		activeCast = true,
		biteReadyAt = biteReadyAt,
		biteExpiresAt = biteExpiresAt,
		rolledSpeciesId = nil,
	}

	return true,
		{
			ok = true,
			biteWaitSec = biteWaitSec,
			message = "Kail dilempar! Tunggu pelampung bergoyang lalu tarik.",
		}
end

function FishingService.reel(player: Player): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false,
			{
				ok = false,
				reason = "invalid_player",
				message = "Pemain tidak valid.",
			}
	end

	local castState = castStates[userId]
	if castState == nil or not castState.activeCast then
		return false,
			{
				ok = false,
				reason = "no_active_cast",
				message = "Lempar kail terlebih dahulu sebelum menarik.",
			}
	end

	local now = os.clock()
	if now < castState.biteReadyAt then
		castStates[userId] = nil
		return false,
			{
				ok = false,
				reason = "too_early",
				message = "Terlalu cepat! Ikan belum menggigit kail.",
			}
	end

	if now > castState.biteExpiresAt then
		castStates[userId] = nil
		return false,
			{
				ok = false,
				reason = "too_late",
				message = "Terlambat! Ikan sudah lepas dari kail.",
			}
	end

	local dataService = getDataPersistence()
	if dataService == nil or type(dataService.updateProfileV3) ~= "function" then
		castStates[userId] = nil
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				message = "Layanan data memancing belum siap. Coba sebentar lagi.",
			}
	end

	-- Consume the cast immediately before persistence to prevent double-reel.
	castStates[userId] = nil

	local currentProfile = fetchProfileV3(dataService, userId)
	local rod = getEffectiveRod(if currentProfile ~= nil then currentProfile.fishing else nil)
	local species = pickSpecies(rod)

	local bagFull = false
	local newTotalCaught = 0
	local newBagTotal = 0
	local isNewBest = false

	local savedOk, updatedProfile = dataService.updateProfileV3(
		userId,
		function(profile: Types.ProfileV3): Types.ProfileV3
			bagFull = false
			isNewBest = false
			local fishing = ensureFishingTable(profile)
			local bag = fishing.fishBag
			local currentTotal = getBagTotal(bag)
			if currentTotal >= MAX_BAG_TOTAL then
				bagFull = true
				newBagTotal = currentTotal
				newTotalCaught = fishing.totalCaught
				return profile
			end

			bag[species.id] = (
				if isFiniteNumber(bag[species.id]) then math.floor(bag[species.id]) else 0
			) + 1
			fishing.totalCaught += 1
			if isBetterSpecies(species, fishing.bestSpeciesId) then
				fishing.bestSpeciesId = species.id
				isNewBest = true
			end

			newBagTotal = currentTotal + 1
			newTotalCaught = fishing.totalCaught
			return profile
		end
	)

	if bagFull then
		return false,
			{
				ok = false,
				reason = "bag_full",
				message = string.format(
					"Tas ikan penuh (%d/%d). Jual ikanmu dulu!",
					MAX_BAG_TOTAL,
					MAX_BAG_TOTAL
				),
			}
	end

	if not savedOk then
		return false,
			{
				ok = false,
				reason = "save_failed",
				message = "Gagal menyimpan hasil tangkapan. Coba lempar ulang.",
			}
	end

	local badgeAwarded = notifyPostCatchHooks(userId, species, newTotalCaught)

	return true,
		{
			ok = true,
			speciesId = species.id,
			speciesName = species.name,
			rarity = species.rarity,
			coinValue = species.coinValue,
			xpAdded = species.xpValue,
			totalCaught = newTotalCaught,
			bagTotal = newBagTotal,
			isNewBest = isNewBest,
			badgeAwarded = badgeAwarded,
			bestSpeciesId = if type(updatedProfile) == "table"
					and type(updatedProfile.fishing) == "table"
				then updatedProfile.fishing.bestSpeciesId
				else nil,
			message = string.format(
				"Mantap! Kamu menangkap %s (+%d XP).",
				species.name,
				species.xpValue
			),
		}
end

function FishingService.sellAll(player: Player): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false,
			{
				ok = false,
				reason = "invalid_player",
				message = "Pemain tidak valid.",
			}
	end

	local dataService = getDataPersistence()
	local economy = getEconomy()
	if
		dataService == nil
		or type(dataService.updateProfileV3) ~= "function"
		or economy == nil
		or type(economy.awardActivity) ~= "function"
	then
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				message = "Layanan penjualan ikan belum siap. Coba sebentar lagi.",
			}
	end

	if inFlightSell[userId] then
		return false,
			{
				ok = false,
				reason = "in_flight",
				message = "Penjualan sebelumnya sedang diproses. Tunggu sebentar.",
			}
	end
	inFlightSell[userId] = true

	local flowOk, okStatus, payload = pcall(function(): (boolean, any)
		local soldCount = 0
		local coinsEarned = 0
		local soldBagSnapshot: { [string]: number } = {}

		-- Atomically clear fishBag before granting coins to prevent double-sell.
		local savedOk = dataService.updateProfileV3(
			userId,
			function(profile: Types.ProfileV3): Types.ProfileV3
				soldCount = 0
				coinsEarned = 0
				soldBagSnapshot = {}

				local fishing = ensureFishingTable(profile)
				local bag = fishing.fishBag
				for speciesId, qty in pairs(bag) do
					if type(speciesId) == "string" and isFiniteNumber(qty) and qty > 0 then
						local floored = math.floor(qty)
						local species = SPECIES_BY_ID[speciesId]
						if floored > 0 and species ~= nil then
							soldCount += floored
							coinsEarned += species.coinValue * floored
							soldBagSnapshot[speciesId] = floored
						end
					end
				end

				if soldCount > 0 then
					fishing.fishBag = {}
				end
				return profile
			end
		)

		if not savedOk then
			return false,
				{
					ok = false,
					reason = "save_failed",
					soldCount = 0,
					coinsEarned = 0,
					message = "Gagal memproses penjualan ikan. Coba ulangi sebentar lagi.",
				}
		end

		if soldCount == 0 then
			return false,
				{
					ok = false,
					reason = "empty_bag",
					soldCount = 0,
					coinsEarned = 0,
					message = "Tas ikan masih kosong. Pancing ikan dulu di Nana Pancing!",
				}
		end

		local rewardOk, rewardResult =
			pcall(economy.awardActivity, userId, "fishing_sell_all", coinsEarned, 0, nil)
		if not rewardOk or type(rewardResult) ~= "table" or not rewardResult.ok then
			local restoreOk = dataService.updateProfileV3(
				userId,
				function(profile: Types.ProfileV3): Types.ProfileV3
					local fishing = ensureFishingTable(profile)
					for speciesId, qty in pairs(soldBagSnapshot) do
						local current = if isFiniteNumber(fishing.fishBag[speciesId])
							then math.floor(fishing.fishBag[speciesId])
							else 0
						fishing.fishBag[speciesId] = math.min(MAX_BAG_TOTAL, current + qty)
					end
					return profile
				end
			)
			warn(
				string.format(
					"[FishingService] Gagal beri koin jual ikan userId=%d (%d ikan): restore=%s",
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
						then "Gagal menambahkan koin. Ikanmu dikembalikan ke tas."
						else "Gagal menambahkan koin hasil jual ikan. Hubungi admin.",
				}
		end

		return true,
			{
				ok = true,
				soldCount = soldCount,
				coinsEarned = coinsEarned,
				totalCoins = rewardResult.totalCoins,
				message = string.format(
					"Berhasil menjual %d ikan seharga %d Koin!",
					soldCount,
					coinsEarned
				),
			}
	end)
	inFlightSell[userId] = nil

	if not flowOk then
		warn(`[FishingService] Error sellAll userId={userId}: {tostring(okStatus)}`)
		return false,
			{
				ok = false,
				reason = "internal_error",
				soldCount = 0,
				coinsEarned = 0,
				message = "Terjadi kesalahan saat menjual ikan. Coba sebentar lagi.",
			}
	end

	return okStatus, payload
end

function FishingService.buyRod(player: Player, rodId: string): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false,
			{
				ok = false,
				reason = "invalid_player",
				message = "Pemain tidak valid.",
			}
	end

	local cleanId = validateRodId(rodId)
	if cleanId == nil then
		return false,
			{
				ok = false,
				reason = "invalid_rod",
				message = "ID joran tidak valid.",
			}
	end

	local rod = RODS_BY_ID[cleanId]
	if rod == nil then
		return false,
			{
				ok = false,
				reason = "unknown_rod",
				message = "Joran tidak ditemukan di toko Nana Pancing.",
			}
	end

	if not isWithinSpotProximity(player, BUY_ROD_RADIUS_STUDS_SQ) then
		return false,
			{
				ok = false,
				reason = "too_far",
				rodId = rod.id,
				message = "Dekati toko Nana Pancing terlebih dahulu untuk membeli joran.",
			}
	end

	if Config.LIVE_ROBUX_ENABLED ~= false or rod.coinPrice < 0 then
		return false,
			{
				ok = false,
				reason = "robux_disabled",
				rodId = rod.id,
				message = "Pembelian Robux tidak aktif. Semua joran hanya memakai Koin.",
			}
	end

	local dataService = getDataPersistence()
	local economy = getEconomy()
	if
		dataService == nil
		or type(dataService.updateProfileV3) ~= "function"
		or economy == nil
		or type(economy.spendCurrency) ~= "function"
	then
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				rodId = rod.id,
				message = "Layanan toko joran sedang disiapkan. Coba sebentar lagi.",
			}
	end

	if inFlightBuy[userId] then
		return false,
			{
				ok = false,
				reason = "in_flight",
				rodId = rod.id,
				message = "Pembelian sebelumnya sedang diproses. Tunggu sebentar.",
			}
	end
	inFlightBuy[userId] = true

	local flowOk, okStatus, payload = pcall(function(): (boolean, any)
		local currentProfile = fetchProfileV3(dataService, userId)
		local currentFishing = if currentProfile ~= nil then currentProfile.fishing else nil
		if isRodOwned(currentFishing, rod) then
			return true,
				{
					ok = true,
					alreadyOwned = true,
					rodId = rod.id,
					rodTier = getEffectiveRod(currentFishing).tier,
					message = string.format("%s sudah kamu miliki!", rod.name),
				}
		end

		if rod.coinPrice == 0 then
			local savedOk, updatedProfile = dataService.updateProfileV3(
				userId,
				function(profile: Types.ProfileV3): Types.ProfileV3
					local fishing = ensureFishingTable(profile)
					if not isRodOwned(fishing, rod) then
						table.insert(fishing.ownedRods, rod.id)
					end
					if rod.tier > fishing.rodTier then
						fishing.rodTier = rod.tier
					end
					return profile
				end
			)
			return savedOk,
				{
					ok = savedOk,
					rodId = rod.id,
					rodTier = if savedOk
						then getEffectiveRod(updatedProfile.fishing).tier
						else DEFAULT_ROD.tier,
					message = if savedOk
						then string.format("%s gratis dan sudah masuk ke tasmu!", rod.name)
						else "Gagal menyimpan joran gratis. Coba sebentar lagi.",
				}
		end

		local paidOk, payMessage, updatedEconomy =
			economy.spendCurrency(userId, rod.coinPrice, 0, "fishing_rod_" .. rod.id)
		if not paidOk then
			return false,
				{
					ok = false,
					reason = "insufficient_coins",
					rodId = rod.id,
					message = if type(payMessage) == "string" and #payMessage > 0
						then payMessage
						else string.format("Koin belum cukup untuk membeli %s.", rod.name),
					economy = updatedEconomy,
				}
		end

		local alreadyOwnedDuringUpdate = false
		local callOk, savedOk, updatedProfile = pcall(
			dataService.updateProfileV3,
			userId,
			function(profile: Types.ProfileV3): Types.ProfileV3
				alreadyOwnedDuringUpdate = false
				local fishing = ensureFishingTable(profile)
				if isRodOwned(fishing, rod) then
					alreadyOwnedDuringUpdate = true
					return profile
				end
				table.insert(fishing.ownedRods, rod.id)
				if rod.tier > fishing.rodTier then
					fishing.rodTier = rod.tier
				end
				return profile
			end
		)

		if not callOk or not savedOk then
			local refunded, refundedEconomy = refundRodPurchase(economy, userId, rod)
			return false,
				{
					ok = false,
					reason = "save_failed",
					rodId = rod.id,
					economy = refundedEconomy or updatedEconomy,
					message = if refunded
						then "Gagal menyimpan joran. Koinmu sudah dikembalikan."
						else "Pembayaran diterima, tetapi gagal menyimpan joran.",
				}
		end

		if alreadyOwnedDuringUpdate then
			local refunded, refundedEconomy = refundRodPurchase(economy, userId, rod)
			return refunded,
				{
					ok = refunded,
					alreadyOwned = true,
					rodId = rod.id,
					economy = refundedEconomy or updatedEconomy,
					message = if refunded
						then string.format(
							"%s sudah kamu miliki! Koin telah dikembalikan.",
							rod.name
						)
						else string.format(
							"%s sudah kamu miliki, tetapi pengembalian koin gagal.",
							rod.name
						),
				}
		end

		return true,
			{
				ok = true,
				rodId = rod.id,
				rodName = rod.name,
				rodTier = getEffectiveRod(updatedProfile.fishing).tier,
				ownedRods = ensureOwnedRodsList(updatedProfile.fishing.ownedRods),
				economy = updatedEconomy,
				message = string.format("Hore! Kamu berhasil membeli %s!", rod.name),
			}
	end)
	inFlightBuy[userId] = nil

	if not flowOk then
		warn(`[FishingService] Error buyRod userId={userId} rod={rod.id}: {tostring(okStatus)}`)
		return false,
			{
				ok = false,
				reason = "internal_error",
				rodId = rod.id,
				message = "Terjadi kesalahan saat membeli joran. Coba sebentar lagi.",
			}
	end

	return okStatus, payload
end

function FishingService.consumeFishForRecipe(
	userId: number,
	speciesId: string,
	qty: number
): (boolean, string?)
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return false, "invalid_user"
	end
	if type(speciesId) ~= "string" or #speciesId == 0 or #speciesId > MAX_ROD_ID_LENGTH then
		return false, "unknown_species"
	end
	local cleanSpeciesId = string.gsub(speciesId, "^%s*(.-)%s*$", "%1")
	if #cleanSpeciesId == 0 or SPECIES_BY_ID[cleanSpeciesId] == nil then
		return false, "unknown_species"
	end
	if not isFiniteNumber(qty) or qty < 1 or math.floor(qty) ~= qty then
		return false, "invalid_qty"
	end
	local needed = math.floor(qty)

	if inFlightSell[safeUserId] then
		return false, "in_flight"
	end

	local dataService = getDataPersistence()
	local updateFn: any? = nil
	if dataService ~= nil then
		if type(dataService.updateProfileV4) == "function" then
			updateFn = dataService.updateProfileV4
		elseif type(dataService.updateProfileV3) == "function" then
			updateFn = dataService.updateProfileV3
		end
	end
	if updateFn == nil then
		return false, "service_unavailable"
	end

	local insufficient = false
	local callOk, savedOk = pcall(
		updateFn,
		safeUserId,
		function(profile: Types.ProfileV3): Types.ProfileV3
			insufficient = false
			local fishing = ensureFishingTable(profile)
			local bag = fishing.fishBag
			local rawOwned = bag[cleanSpeciesId]
			local owned = if isFiniteNumber(rawOwned) and rawOwned > 0
				then math.floor(rawOwned)
				else 0
			if owned < needed then
				insufficient = true
				return profile
			end
			local left = owned - needed
			bag[cleanSpeciesId] = if left > 0 then left else nil
			return profile
		end
	)

	if not callOk or not savedOk then
		return false, "save_failed"
	end
	if insufficient then
		return false, "insufficient_fish"
	end
	return true, nil
end

function FishingService.stop(): ()
	started = false
	if removingConn ~= nil then
		removingConn:Disconnect()
		removingConn = nil
	end
	table.clear(castStates)
	table.clear(inFlightBuy)
	table.clear(inFlightSell)
	table.clear(serviceCache)
	depsRef = {}
end

return FishingService
