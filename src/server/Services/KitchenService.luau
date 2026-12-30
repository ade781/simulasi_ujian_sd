--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type KitchenServiceDeps = {
	dataPersistenceService: any?,
	economyService: any?,
	progressionService: any?,
	questService: any?,
	clubService: any?,
	reportService: any?,
	farmService: any?,
	fishingService: any?,
	weatherService: any?,
	npcMemoryService: any?,
}

export type RecipesPayload = {
	recipes: { Types.RecipeDef },
	state: Types.KitchenState,
	cropBag: { [string]: number },
	fishBag: { [string]: number },
	rainWarmBonusActive: boolean,
}

type ActiveBuff = {
	gen: number,
	recipeId: string,
	recipeName: string,
	expiresAt: number,
	baseWalkSpeed: number,
	humanoid: Humanoid?,
	timerThread: thread?,
}

local KITCHEN_CONFIG = Config.KITCHEN_CONFIG
local BUFF_DURATION_SEC = math.max(1, KITCHEN_CONFIG.buffDurationSec)
local RAIN_WARM_BONUS_MULT = math.max(1.0, KITCHEN_CONFIG.rainWarmBonusMult)
local MAX_DISH_BAG_QTY = 200
local MAX_ID_LENGTH = 64
local MAX_DISCOUNT_RATE = 0.15
local CLUB_POINTS_PER_COOK = 6
local BADGE_KOKI_ID = "koki_bantul"
local TITLE_KOKI_ID = "koki_cilik_bantul"
local KOKI_UNLOCK_COOKED = 3
local DEFAULT_WALK_SPEED = 16
local MAX_WALK_SPEED = 22

local RECIPES_BY_ID: { [string]: Types.RecipeDef } = {}
for _, recipe in ipairs(KITCHEN_CONFIG.recipes) do
	RECIPES_BY_ID[recipe.id] = recipe
end

local started = false
local removingConn: RBXScriptConnection? = nil
local activeCooking: { [number]: boolean } = {}
local activeBuffs: { [number]: ActiveBuff } = {}
local buffGenCounter = 0
local depsRef: KitchenServiceDeps = {}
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

local function getFarm(): any?
	return resolveService("FarmService", depsRef.farmService)
end

local function getFishing(): any?
	return resolveService("FishingService", depsRef.fishingService)
end

local function getWeather(): any?
	return resolveService("WeatherService", depsRef.weatherService)
end

local function getNpcMemory(): any?
	return resolveService("NpcMemoryService", depsRef.npcMemoryService)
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

local function cloneBag(rawBag: any, maxQty: number): { [string]: number }
	local out: { [string]: number } = {}
	if type(rawBag) ~= "table" then
		return out
	end
	for key, qty in pairs(rawBag) do
		if type(key) == "string" and #key > 0 and isFiniteNumber(qty) and qty > 0 then
			local floored = math.min(maxQty, math.floor(qty))
			if floored > 0 then
				out[key] = floored
			end
		end
	end
	return out
end

local function ensureKitchenTable(profile: Types.ProfileV4): any
	if type(profile.kitchen) ~= "table" then
		profile.kitchen = {
			dishBag = {},
			totalCooked = 0,
		}
	end
	local kitchen = profile.kitchen
	if type(kitchen.dishBag) ~= "table" then
		kitchen.dishBag = {}
	end
	if not isFiniteNumber(kitchen.totalCooked) or kitchen.totalCooked < 0 then
		kitchen.totalCooked = 0
	else
		kitchen.totalCooked = math.floor(kitchen.totalCooked)
	end
	return kitchen
end

local function getActiveBuffInfo(userId: number): (string?, number)
	local buff = activeBuffs[userId]
	if buff == nil then
		return nil, 0
	end
	local remaining = buff.expiresAt - os.clock()
	if remaining <= 0 then
		return nil, 0
	end
	return buff.recipeName, math.ceil(remaining)
end

local function buildKitchenState(userId: number, profile: any): Types.KitchenState
	local dishBag: { [string]: number } = {}
	local totalCooked = 0
	if type(profile) == "table" and type(profile.kitchen) == "table" then
		local kitchen = profile.kitchen
		dishBag = cloneBag(kitchen.dishBag, MAX_DISH_BAG_QTY)
		if isFiniteNumber(kitchen.totalCooked) and kitchen.totalCooked >= 0 then
			totalCooked = math.floor(kitchen.totalCooked)
		end
	end
	local activeBuffName, buffRemainingSec = getActiveBuffInfo(userId)
	return {
		dishBag = dishBag,
		totalCooked = totalCooked,
		activeBuffName = activeBuffName,
		buffRemainingSec = buffRemainingSec,
	}
end

local function readCropBag(userId: number, profile: any): { [string]: number }
	local farm = getFarm()
	if farm ~= nil and type(farm.getState) == "function" then
		local ok, state = pcall(farm.getState, userId)
		if ok and type(state) == "table" and type(state.cropBag) == "table" then
			return cloneBag(state.cropBag, 200)
		end
	end
	if type(profile) == "table" and type(profile.farm) == "table" then
		return cloneBag(profile.farm.cropBag, 200)
	end
	return {}
end

local function readFishBag(userId: number, profile: any): { [string]: number }
	local fishing = getFishing()
	if fishing ~= nil and type(fishing.getState) == "function" then
		local ok, state = pcall(fishing.getState, userId)
		if ok and type(state) == "table" and type(state.fishBag) == "table" then
			return cloneBag(state.fishBag, 100)
		end
	end
	if type(profile) == "table" and type(profile.fishing) == "table" then
		return cloneBag(profile.fishing.fishBag, 100)
	end
	return {}
end

local function isRainingNow(): boolean
	local weather = getWeather()
	if weather == nil then
		return false
	end
	if type(weather.isRaining) == "function" then
		local ok, val = pcall(weather.isRaining)
		if ok then
			return val == true
		end
	end
	if type(weather.getState) == "function" then
		local ok, state = pcall(weather.getState)
		if ok and type(state) == "table" then
			return state.isRaining == true
		end
	end
	return false
end

local function getNpcDiscount(userId: number): number
	local npcMemory = getNpcMemory()
	if npcMemory == nil or type(npcMemory.getDiscount) ~= "function" then
		return 0
	end
	-- v7 hook: expects a discount fraction in [0, 0.15] (e.g. 0.10 = 10% off).
	local ok, raw = pcall(npcMemory.getDiscount, userId, "kitchen")
	if not ok or not isFiniteNumber(raw) or raw <= 0 then
		return 0
	end
	return math.min(MAX_DISCOUNT_RATE, raw)
end

local function getEffectiveCoinCost(userId: number, recipe: Types.RecipeDef): number
	local baseCost = if isFiniteNumber(recipe.baseCoinCost) and recipe.baseCoinCost > 0
		then math.floor(recipe.baseCoinCost)
		else 0
	if baseCost == 0 then
		return 0
	end
	local discount = getNpcDiscount(userId)
	if discount <= 0 then
		return baseCost
	end
	local mult = math.clamp(1.0 - discount, 1.0 - MAX_DISCOUNT_RATE, 1.0)
	return math.max(1, math.floor(baseCost * mult + 0.5))
end

local function checkIngredientsInBag(
	required: { [string]: number }?,
	ownedBag: { [string]: number }
): (string?, number, number)
	if type(required) ~= "table" then
		return nil, 0, 0
	end
	for itemId, rawNeed in pairs(required) do
		local need = if isFiniteNumber(rawNeed) and rawNeed > 0 then math.floor(rawNeed) else 0
		if need > 0 then
			local rawOwned = ownedBag[itemId]
			local owned = if isFiniteNumber(rawOwned) and rawOwned > 0
				then math.floor(rawOwned)
				else 0
			if owned < need then
				return itemId, need, owned
			end
		end
	end
	return nil, 0, 0
end

local function deductIngredientsFromBag(
	required: { [string]: number }?,
	bag: { [string]: number }
): ()
	if type(required) ~= "table" then
		return
	end
	for itemId, rawNeed in pairs(required) do
		local need = if isFiniteNumber(rawNeed) and rawNeed > 0 then math.floor(rawNeed) else 0
		if need > 0 then
			local owned = if isFiniteNumber(bag[itemId]) then math.floor(bag[itemId]) else 0
			local left = owned - need
			bag[itemId] = if left > 0 then left else nil
		end
	end
end

local function refundCookCoins(
	economy: any,
	userId: number,
	recipe: Types.RecipeDef,
	amount: number
): (boolean, any)
	if economy == nil or type(economy.awardActivity) ~= "function" or amount <= 0 then
		return false, nil
	end
	local ok, result = pcall(
		economy.awardActivity,
		userId,
		"refund_kitchen_cook_" .. recipe.id,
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
			"[KitchenService] Gagal refund masak userId=%d recipe=%s (%d koin): %s",
			userId,
			recipe.id,
			amount,
			tostring(if ok then result and result.message else result)
		)
	)
	return false, nil
end

local function restoreDishBag(
	dataService: any,
	userId: number,
	recipeId: string,
	qty: number
): boolean
	local callOk, savedOk = pcall(
		dataService.updateProfileV4,
		userId,
		function(profile: Types.ProfileV4): Types.ProfileV4
			local kitchen = ensureKitchenTable(profile)
			local cur = if isFiniteNumber(kitchen.dishBag[recipeId])
				then math.floor(kitchen.dishBag[recipeId])
				else 0
			kitchen.dishBag[recipeId] = math.min(MAX_DISH_BAG_QTY, cur + qty)
			return profile
		end
	)
	return callOk and savedOk == true
end

local function getPlayerHumanoid(player: any): Humanoid?
	if typeof(player) ~= "Instance" then
		return nil
	end
	local character = player.Character
	if typeof(character) ~= "Instance" then
		return nil
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	if hum ~= nil and hum:IsA("Humanoid") then
		return hum
	end
	return nil
end

local function clearBuff(userId: number, restoreSpeed: boolean): ()
	local existing = activeBuffs[userId]
	if existing == nil then
		return
	end
	activeBuffs[userId] = nil
	if existing.timerThread ~= nil then
		pcall(task.cancel, existing.timerThread)
	end
	if restoreSpeed and existing.humanoid ~= nil and existing.humanoid.Parent ~= nil then
		existing.humanoid.WalkSpeed = existing.baseWalkSpeed
	end
end

local function applySpeedBuff(player: any, userId: number, recipe: Types.RecipeDef): number?
	local humanoid = getPlayerHumanoid(player)
	local existing = activeBuffs[userId]
	local baseWalkSpeed = DEFAULT_WALK_SPEED

	if existing ~= nil then
		if existing.timerThread ~= nil then
			pcall(task.cancel, existing.timerThread)
		end
		if existing.humanoid ~= nil and existing.humanoid == humanoid then
			baseWalkSpeed = existing.baseWalkSpeed
		else
			if existing.humanoid ~= nil and existing.humanoid.Parent ~= nil then
				existing.humanoid.WalkSpeed = existing.baseWalkSpeed
			end
			if
				humanoid ~= nil
				and isFiniteNumber(humanoid.WalkSpeed)
				and humanoid.WalkSpeed > 0
			then
				baseWalkSpeed = humanoid.WalkSpeed
			end
		end
	elseif humanoid ~= nil and isFiniteNumber(humanoid.WalkSpeed) and humanoid.WalkSpeed > 0 then
		baseWalkSpeed = humanoid.WalkSpeed
	end

	-- speedBuff in Config is a fractional bonus (e.g. 0.18 = +18%), capped at 22.
	local bonus = if isFiniteNumber(recipe.speedBuff) and recipe.speedBuff > 0
		then recipe.speedBuff
		else 0
	local targetSpeed = math.min(MAX_WALK_SPEED, baseWalkSpeed * (1.0 + bonus))
	if humanoid ~= nil then
		humanoid.WalkSpeed = targetSpeed
	end

	buffGenCounter += 1
	local myGen = buffGenCounter
	local buff: ActiveBuff = {
		gen = myGen,
		recipeId = recipe.id,
		recipeName = recipe.name,
		expiresAt = os.clock() + BUFF_DURATION_SEC,
		baseWalkSpeed = baseWalkSpeed,
		humanoid = humanoid,
		timerThread = nil,
	}
	activeBuffs[userId] = buff
	buff.timerThread = task.delay(BUFF_DURATION_SEC, function()
		local current = activeBuffs[userId]
		if current == nil or current.gen ~= myGen then
			return
		end
		activeBuffs[userId] = nil
		if current.humanoid ~= nil and current.humanoid.Parent ~= nil then
			current.humanoid.WalkSpeed = current.baseWalkSpeed
		end
	end)

	return if humanoid ~= nil then targetSpeed else nil
end

local function notifyPostCookHooks(
	userId: number,
	recipe: Types.RecipeDef,
	newTotalCooked: number
): (boolean, boolean)
	local progression = getProgression()
	if progression ~= nil and type(progression.addXp) == "function" then
		local ok, err = pcall(
			progression.addXp,
			userId,
			recipe.xpValue,
			"kitchen_cook_" .. recipe.id
		)
		if not ok then
			warn(string.format("[KitchenService] addXp gagal: %s", tostring(err)))
		end
	end

	local quest = getQuest()
	if quest ~= nil and type(quest.recordEvent) == "function" then
		local ok, err = pcall(quest.recordEvent, userId, "kitchen_cook", recipe.id, 1)
		if not ok then
			warn(string.format("[KitchenService] recordEvent gagal: %s", tostring(err)))
		end
	end

	local club = getClub()
	if club ~= nil and type(club.addPoints) == "function" then
		local ok, err = pcall(club.addPoints, userId, CLUB_POINTS_PER_COOK, "kitchen_cook")
		if not ok then
			warn(string.format("[KitchenService] ClubService.addPoints gagal: %s", tostring(err)))
		end
	end

	local badgeAwarded = false
	local titleUnlocked = false
	if newTotalCooked >= KOKI_UNLOCK_COOKED then
		local report = getReport()
		if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
			local ok, awarded = pcall(report.recordSchoolActivityBadge, userId, BADGE_KOKI_ID)
			if ok then
				badgeAwarded = awarded == true
			else
				warn(string.format("[KitchenService] recordBadge gagal: %s", tostring(awarded)))
			end
		end
		if progression ~= nil and type(progression.unlockTitle) == "function" then
			local ok, unlocked = pcall(progression.unlockTitle, userId, TITLE_KOKI_ID)
			if ok then
				titleUnlocked = unlocked == true
			else
				warn(string.format("[KitchenService] unlockTitle gagal: %s", tostring(unlocked)))
			end
		end
	end

	return badgeAwarded, titleUnlocked
end

local function withCookLock(userId: number, action: () -> (boolean, any)): (boolean, any)
	if activeCooking[userId] then
		return false,
			{
				ok = false,
				reason = "in_flight",
				message = "Aksi dapur sebelumnya sedang diproses. Tunggu sebentar.",
			}
	end
	activeCooking[userId] = true
	local callOk, okStatus, payload = pcall(action)
	activeCooking[userId] = nil
	if not callOk then
		warn(string.format("[KitchenService] Error userId=%d: %s", userId, tostring(okStatus)))
		return false,
			{
				ok = false,
				reason = "internal_error",
				message = "Terjadi kesalahan di dapur. Coba sebentar lagi.",
			}
	end
	return okStatus, payload
end

local KitchenService = {}

function KitchenService.start(deps: KitchenServiceDeps?): ()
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
			local userId = player.UserId
			activeCooking[userId] = nil
			clearBuff(userId, true)
		end)
	end
end

function KitchenService.getRecipes(userId: number): RecipesPayload
	local recipes: { Types.RecipeDef } = {}
	for _, recipe in ipairs(KITCHEN_CONFIG.recipes) do
		table.insert(recipes, recipe)
	end

	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return {
			recipes = recipes,
			state = {
				dishBag = {},
				totalCooked = 0,
				activeBuffName = nil,
				buffRemainingSec = 0,
			},
			cropBag = {},
			fishBag = {},
			rainWarmBonusActive = isRainingNow(),
		}
	end

	local profile = fetchProfileV4(getDataPersistence(), safeUserId)
	return {
		recipes = recipes,
		state = buildKitchenState(safeUserId, profile),
		cropBag = readCropBag(safeUserId, profile),
		fishBag = readFishBag(safeUserId, profile),
		rainWarmBonusActive = isRainingNow(),
	}
end

function KitchenService.cook(player: Player, recipeId: string): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end

	local cleanId = validateId(recipeId)
	local recipe = if cleanId ~= nil then RECIPES_BY_ID[cleanId] else nil
	if recipe == nil then
		return false,
			{
				ok = false,
				reason = "unknown_recipe",
				message = "Resep tidak ditemukan di Dapur Bantul.",
			}
	end

	local dataService = getDataPersistence()
	local economy = getEconomy()
	if dataService == nil or type(dataService.updateProfileV4) ~= "function" then
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				message = "Layanan dapur belum siap. Coba sebentar lagi.",
			}
	end

	return withCookLock(userId, function(): (boolean, any)
		local currentProfile = fetchProfileV4(dataService, userId)
		if currentProfile ~= nil and type(currentProfile.kitchen) == "table" then
			local dishBag = currentProfile.kitchen.dishBag
			local ownedDish = if type(dishBag) == "table" and isFiniteNumber(dishBag[recipe.id])
				then math.floor(dishBag[recipe.id])
				else 0
			if ownedDish >= MAX_DISH_BAG_QTY then
				return false,
					{
						ok = false,
						reason = "bag_full",
						recipeId = recipe.id,
						message = string.format(
							"Stok %s di tas penuh (%d).",
							recipe.name,
							MAX_DISH_BAG_QTY
						),
					}
			end
		end

		local cropBag = readCropBag(userId, currentProfile)
		local missCropId, missCropNeed, missCropOwned =
			checkIngredientsInBag(recipe.cropIngredients, cropBag)
		if missCropId ~= nil then
			return false,
				{
					ok = false,
					reason = "missing_crop",
					recipeId = recipe.id,
					ingredientId = missCropId,
					needed = missCropNeed,
					owned = missCropOwned,
					message = string.format(
						"Bahan kebun kurang: butuh %d %s (punya %d).",
						missCropNeed,
						missCropId,
						missCropOwned
					),
				}
		end

		local fishBag = readFishBag(userId, currentProfile)
		local missFishId, missFishNeed, missFishOwned =
			checkIngredientsInBag(recipe.fishIngredients, fishBag)
		if missFishId ~= nil then
			return false,
				{
					ok = false,
					reason = "missing_fish",
					recipeId = recipe.id,
					ingredientId = missFishId,
					needed = missFishNeed,
					owned = missFishOwned,
					message = string.format(
						"Bahan ikan kurang: butuh %d %s (punya %d).",
						missFishNeed,
						missFishId,
						missFishOwned
					),
				}
		end

		local coinCost = getEffectiveCoinCost(userId, recipe)
		if coinCost > 0 and (economy == nil or type(economy.spendCurrency) ~= "function") then
			return false,
				{
					ok = false,
					reason = "service_unavailable",
					recipeId = recipe.id,
					message = "Layanan pembayaran dapur belum siap.",
				}
		end

		local updatedEconomy: any = nil
		if coinCost > 0 then
			local paidOk, payMessage, ecoAfter =
				economy.spendCurrency(userId, coinCost, 0, "kitchen_cook_" .. recipe.id)
			updatedEconomy = ecoAfter
			if not paidOk then
				return false,
					{
						ok = false,
						reason = "insufficient_coins",
						recipeId = recipe.id,
						coinCost = coinCost,
						economy = ecoAfter,
						message = if type(payMessage) == "string" and #payMessage > 0
							then payMessage
							else string.format("Koin belum cukup untuk memasak %s.", recipe.name),
					}
			end
		end

		-- Single atomic ProfileV4 check+commit for crops, fish, dishBag, and totalCooked.
		local failReason: string? = nil
		local failIngredientId: string? = nil
		local failNeeded = 0
		local failOwned = 0
		local newDishQty = 0
		local newTotalCooked = 0

		local callOk, savedOk, updatedProfile = pcall(
			dataService.updateProfileV4,
			userId,
			function(profile: Types.ProfileV4): Types.ProfileV4
				failReason = nil
				failIngredientId = nil
				failNeeded = 0
				failOwned = 0
				newDishQty = 0
				newTotalCooked = 0

				local kitchen = ensureKitchenTable(profile)
				local curDish = if isFiniteNumber(kitchen.dishBag[recipe.id])
					then math.floor(kitchen.dishBag[recipe.id])
					else 0
				if curDish >= MAX_DISH_BAG_QTY then
					failReason = "bag_full"
					return profile
				end

				local farmBag = if type(profile.farm) == "table"
					and type(profile.farm.cropBag) == "table"
					then profile.farm.cropBag
					else {}
				local badCrop, badCropNeed, badCropOwned =
					checkIngredientsInBag(recipe.cropIngredients, farmBag)
				if badCrop ~= nil then
					failReason = "missing_crop"
					failIngredientId = badCrop
					failNeeded = badCropNeed
					failOwned = badCropOwned
					return profile
				end

				local fishingBag = if type(profile.fishing) == "table"
					and type(profile.fishing.fishBag) == "table"
					then profile.fishing.fishBag
					else {}
				local badFish, badFishNeed, badFishOwned =
					checkIngredientsInBag(recipe.fishIngredients, fishingBag)
				if badFish ~= nil then
					failReason = "missing_fish"
					failIngredientId = badFish
					failNeeded = badFishNeed
					failOwned = badFishOwned
					return profile
				end

				deductIngredientsFromBag(recipe.cropIngredients, farmBag)
				deductIngredientsFromBag(recipe.fishIngredients, fishingBag)
				newDishQty = math.min(MAX_DISH_BAG_QTY, curDish + 1)
				kitchen.dishBag[recipe.id] = newDishQty
				kitchen.totalCooked += 1
				newTotalCooked = kitchen.totalCooked
				return profile
			end
		)

		if not callOk or not savedOk or failReason ~= nil then
			local refunded = false
			local refundedEconomy: any = nil
			if coinCost > 0 then
				refunded, refundedEconomy = refundCookCoins(economy, userId, recipe, coinCost)
			end
			local reason = failReason or "save_failed"
			local msg = if reason == "bag_full"
				then string.format("Stok %s penuh.", recipe.name)
				elseif reason == "missing_crop" or reason == "missing_fish"
					then string.format(
						"Bahan %s tidak cukup (%d/%d).",
						tostring(failIngredientId),
						failOwned,
						failNeeded
					)
				else "Gagal memasak hidangan."
			if refunded then
				msg = msg .. " Koin dikembalikan."
			end
			return false,
				{
					ok = false,
					reason = reason,
					recipeId = recipe.id,
					ingredientId = failIngredientId,
					needed = failNeeded,
					owned = failOwned,
					economy = refundedEconomy or updatedEconomy,
					message = msg,
				}
		end

		local badgeAwarded, titleUnlocked =
			notifyPostCookHooks(userId, recipe, newTotalCooked)
		return true,
			{
				ok = true,
				recipeId = recipe.id,
				recipeName = recipe.name,
				coinCost = coinCost,
				qtyInBag = newDishQty,
				totalCooked = newTotalCooked,
				xpAdded = recipe.xpValue,
				badgeAwarded = badgeAwarded,
				titleUnlocked = titleUnlocked,
				economy = updatedEconomy,
				state = buildKitchenState(userId, updatedProfile),
				message = string.format(
					"Berhasil memasak %s! (+%d XP)",
					recipe.name,
					recipe.xpValue
				),
			}
	end)
end

function KitchenService.eatOrSell(
	player: Player,
	recipeId: string,
	mode: string,
	qty: number?
): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false, { ok = false, reason = "invalid_player", message = "Pemain tidak valid." }
	end

	local cleanId = validateId(recipeId)
	local recipe = if cleanId ~= nil then RECIPES_BY_ID[cleanId] else nil
	if recipe == nil then
		return false,
			{
				ok = false,
				reason = "unknown_recipe",
				message = "Hidangan tidak ditemukan di Dapur Bantul.",
			}
	end

	if mode ~= "eat" and mode ~= "sell" then
		return false,
			{
				ok = false,
				reason = "invalid_mode",
				message = "Mode harus \"eat\" atau \"sell\".",
			}
	end

	local reqQty: number? = nil
	if mode == "sell" and qty ~= nil then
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
	if dataService == nil or type(dataService.updateProfileV4) ~= "function" then
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				message = "Layanan dapur belum siap. Coba sebentar lagi.",
			}
	end
	if mode == "sell" and (economy == nil or type(economy.awardActivity) ~= "function") then
		return false,
			{
				ok = false,
				reason = "service_unavailable",
				message = "Layanan penjualan hidangan belum siap.",
			}
	end

	return withCookLock(userId, function(): (boolean, any)
		if mode == "eat" then
			local empty = false
			local remainingQty = 0
			local callOk, savedOk, updatedProfile = pcall(
				dataService.updateProfileV4,
				userId,
				function(profile: Types.ProfileV4): Types.ProfileV4
					empty = false
					local kitchen = ensureKitchenTable(profile)
					local owned = if isFiniteNumber(kitchen.dishBag[recipe.id])
						then math.floor(kitchen.dishBag[recipe.id])
						else 0
					if owned < 1 then
						empty = true
						return profile
					end
					remainingQty = owned - 1
					kitchen.dishBag[recipe.id] = if remainingQty > 0 then remainingQty else nil
					return profile
				end
			)

			if not callOk or not savedOk then
				return false,
					{
						ok = false,
						reason = "save_failed",
						recipeId = recipe.id,
						message = "Gagal memakan hidangan. Coba sebentar lagi.",
					}
			end
			if empty then
				return false,
					{
						ok = false,
						reason = "empty_dish",
						recipeId = recipe.id,
						message = string.format("Stok %s di tas masih kosong.", recipe.name),
					}
			end

			local walkSpeed = applySpeedBuff(player, userId, recipe)
			return true,
				{
					ok = true,
					mode = "eat",
					recipeId = recipe.id,
					recipeName = recipe.name,
					qtyConsumed = 1,
					qtyInBag = remainingQty,
					activeBuffName = recipe.name,
					buffDurationSec = BUFF_DURATION_SEC,
					walkSpeed = walkSpeed,
					state = buildKitchenState(userId, updatedProfile),
					message = string.format(
						"Nyam! %s dimakan (+kecepatan %d detik).",
						recipe.name,
						BUFF_DURATION_SEC
					),
				}
		end

		-- mode == "sell": atomically deduct dishBag BEFORE granting coins.
		local soldCount = 0
		local remainingQty = 0
		local callOk, savedOk, updatedProfile = pcall(
			dataService.updateProfileV4,
			userId,
			function(profile: Types.ProfileV4): Types.ProfileV4
				soldCount = 0
				remainingQty = 0
				local kitchen = ensureKitchenTable(profile)
				local owned = if isFiniteNumber(kitchen.dishBag[recipe.id])
					then math.floor(kitchen.dishBag[recipe.id])
					else 0
				if owned > 0 then
					local take = if reqQty ~= nil then math.min(owned, reqQty) else owned
					if take > 0 then
						soldCount = take
						remainingQty = owned - take
						kitchen.dishBag[recipe.id] = if remainingQty > 0
							then remainingQty
							else nil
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
					recipeId = recipe.id,
					message = "Gagal memproses penjualan hidangan.",
				}
		end
		if soldCount == 0 then
			return false,
				{
					ok = false,
					reason = "empty_dish",
					recipeId = recipe.id,
					message = string.format("Stok %s di tas masih kosong.", recipe.name),
				}
		end

		local warmBonusApplied = recipe.isWarm and isRainingNow()
		local unitSellValue = if warmBonusApplied
			then math.floor(recipe.sellValue * RAIN_WARM_BONUS_MULT + 0.5)
			else recipe.sellValue
		local coinsEarned = soldCount * unitSellValue

		local rewardOk, rewardResult =
			pcall(economy.awardActivity, userId, "kitchen_sell", coinsEarned, 0, nil)
		if not rewardOk or type(rewardResult) ~= "table" or not rewardResult.ok then
			local restored = restoreDishBag(dataService, userId, recipe.id, soldCount)
			warn(
				string.format(
					"[KitchenService] Gagal beri koin jual userId=%d recipe=%s (%d): restore=%s",
					userId,
					recipe.id,
					soldCount,
					tostring(restored)
				)
			)
			return false,
				{
					ok = false,
					reason = "reward_failed",
					recipeId = recipe.id,
					soldCount = 0,
					coinsEarned = 0,
					message = if restored
						then "Gagal menambahkan koin. Hidangan dikembalikan ke tas."
						else "Gagal menambahkan koin hasil jual. Hubungi admin.",
				}
		end

		return true,
			{
				ok = true,
				mode = "sell",
				recipeId = recipe.id,
				recipeName = recipe.name,
				soldCount = soldCount,
				unitSellValue = unitSellValue,
				coinsEarned = coinsEarned,
				rainWarmBonusApplied = warmBonusApplied,
				totalCoins = rewardResult.totalCoins,
				qtyInBag = remainingQty,
				state = buildKitchenState(userId, updatedProfile),
				message = string.format(
					"Berhasil menjual %d %s seharga %d Koin!%s",
					soldCount,
					recipe.name,
					coinsEarned,
					if warmBonusApplied then " (Bonus hujan hangat!)" else ""
				),
			}
	end)
end

function KitchenService.consumeDishForGift(
	userId: number,
	recipeId: string,
	qty: number
): (boolean, string?)
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return false, "invalid_user"
	end
	local cleanId = validateId(recipeId)
	if cleanId == nil or RECIPES_BY_ID[cleanId] == nil then
		return false, "unknown_recipe"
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
			local kitchen = ensureKitchenTable(profile)
			local owned = if isFiniteNumber(kitchen.dishBag[cleanId])
				then math.floor(kitchen.dishBag[cleanId])
				else 0
			if owned < needed then
				insufficient = true
				return profile
			end
			local left = owned - needed
			kitchen.dishBag[cleanId] = if left > 0 then left else nil
			return profile
		end
	)

	if not callOk or not savedOk then
		return false, "save_failed"
	end
	if insufficient then
		return false, "insufficient_dish"
	end
	return true, nil
end

function KitchenService.stop(): ()
	started = false
	if removingConn ~= nil then
		removingConn:Disconnect()
		removingConn = nil
	end
	local userIds: { number } = {}
	for userId in pairs(activeBuffs) do
		table.insert(userIds, userId)
	end
	for _, userId in ipairs(userIds) do
		clearBuff(userId, true)
	end
	table.clear(activeCooking)
	table.clear(activeBuffs)
	table.clear(serviceCache)
	depsRef = {}
end

return KitchenService
