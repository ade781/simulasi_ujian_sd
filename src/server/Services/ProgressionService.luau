--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type AddXpResult = {
	ok: boolean,
	xpAdded: number,
	newXp: number,
	level: number,
	leveledUp: boolean,
	previousLevel: number,
	profile: Types.ProfileV2,
}

export type DailyLoginResult = {
	ok: boolean,
	message: string,
	streakDay: number,
	coinsAdded: number,
	starsAdded: number,
	xpAdded: number,
	profile: Types.ProfileV2,
}

local MAX_XP_PER_CALL = 5000
local SECONDS_PER_DAY = 86400
local DEFAULT_TITLE_ID = "siswa_baru"
local DEFAULT_LOCKER_THEME = "theme_cimpon_klasik"
local JUARA_KELAS_TITLE_ID = "juara_kelas"
local JUARA_KELAS_MIN_SCORE = 80
local EXAM_SCORE_XP_FACTOR = 0.5

local titleById: { [string]: Config.StudentTitleDef } = {}
for _, titleDef in ipairs(Config.STUDENT_TITLES) do
	titleById[titleDef.id] = titleDef
end

local rewardByDay: { [number]: Config.LoginStreakRewardDef } = {}
for _, reward in ipairs(Config.LOGIN_STREAK_REWARDS) do
	rewardByDay[reward.day] = reward
end

local started = false
local removingConn: RBXScriptConnection? = nil
local activeDailyClaims: { [number]: boolean } = {}
local dataPersistenceRef: any = nil
local economyServiceRef: any = nil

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

local function sanitizePositiveXp(value: any): number
	if not isFiniteNumber(value) or value <= 0 then
		return 0
	end
	return math.min(math.floor(value), MAX_XP_PER_CALL)
end

local function createFallbackProfile(): Types.ProfileV2
	return {
		schemaVersion = 2,
		xp = 0,
		level = 1,
		title = DEFAULT_TITLE_ID,
		loginStreak = 0,
		lastLoginDay = "",
		ownedCosmetics = {},
		equippedCosmetics = {},
		duelWins = 0,
		duelLosses = 0,
		duelStreak = 0,
		tournamentWins = 0,
		totalTournaments = 0,
		unlockedTitles = {
			[DEFAULT_TITLE_ID] = true,
		},
		trophyIds = {},
		lockerTheme = DEFAULT_LOCKER_THEME,
		lockerDecor = {},
		uniformPresets = {},
		storyChapter = 1,
		completedQuests = {},
		updatedAt = os.time(),
	}
end

local function getDataPersistenceService(): any?
	if dataPersistenceRef ~= nil then
		return dataPersistenceRef
	end

	local parent = script.Parent
	if parent == nil then
		return nil
	end

	local module = parent:FindFirstChild("DataPersistenceService")
	if module == nil or not module:IsA("ModuleScript") then
		return nil
	end

	local ok, result = pcall(require, module)
	if ok and type(result) == "table" then
		dataPersistenceRef = result
		return dataPersistenceRef
	end

	warn(
		string.format(
			"[ProgressionService] Gagal memuat DataPersistenceService: %s",
			tostring(result)
		)
	)
	return nil
end

local function getEconomyService(): any?
	if economyServiceRef ~= nil then
		return economyServiceRef
	end

	local parent = script.Parent
	if parent == nil then
		return nil
	end

	local module = parent:FindFirstChild("EconomyService")
	if module == nil or not module:IsA("ModuleScript") then
		return nil
	end

	local ok, result = pcall(require, module)
	if ok and type(result) == "table" then
		economyServiceRef = result
		return economyServiceRef
	end

	warn(string.format("[ProgressionService] Gagal memuat EconomyService: %s", tostring(result)))
	return nil
end

local function fetchProfileV2(userId: number): Types.ProfileV2
	local dp = getDataPersistenceService()
	if dp ~= nil and type(dp.getProfileV2) == "function" then
		local ok, result = pcall(dp.getProfileV2, userId)
		if ok and type(result) == "table" then
			return result :: Types.ProfileV2
		end
		warn(
			string.format(
				"[ProgressionService] getProfileV2 gagal userId=%d: %s",
				userId,
				tostring(result)
			)
		)
	end
	return createFallbackProfile()
end

local function updateProfileV2(
	userId: number,
	transformFn: (Types.ProfileV2) -> Types.ProfileV2
): (boolean, Types.ProfileV2)
	local dp = getDataPersistenceService()
	if dp ~= nil and type(dp.updateProfileV2) == "function" then
		local ok, updatedOk, result = pcall(dp.updateProfileV2, userId, transformFn)
		if ok and type(result) == "table" then
			return updatedOk == true, result :: Types.ProfileV2
		end
		warn(
			string.format(
				"[ProgressionService] updateProfileV2 gagal userId=%d: %s",
				userId,
				tostring(if ok then result else updatedOk)
			)
		)
	end
	return false, fetchProfileV2(userId)
end

local ProgressionService = {}

function ProgressionService.getXpForNextLevel(level: number): number
	local cfg = Config.XP_LEVEL_CONFIG
	if not isFiniteNumber(level) then
		return cfg.baseXp
	end
	local safeLevel = math.max(1, math.floor(level))
	if safeLevel >= cfg.maxLevel then
		return 0
	end
	return cfg.baseXp + (safeLevel - 1) * cfg.stepXp
end

function ProgressionService.getLevelFromXp(totalXp: number): (number, number, number)
	local cfg = Config.XP_LEVEL_CONFIG
	local remaining = sanitizeNonNegativeInt(totalXp)

	for level = 1, cfg.maxLevel do
		if level >= cfg.maxLevel then
			return cfg.maxLevel, 0, 0
		end
		local needed = ProgressionService.getXpForNextLevel(level)
		if remaining < needed then
			return level, remaining, needed
		end
		remaining -= needed
	end

	return cfg.maxLevel, 0, 0
end

function ProgressionService.getUtcDayKey(nowTime: number?): string
	local timestamp = if nowTime ~= nil and isFiniteNumber(nowTime)
		then math.floor(nowTime)
		else os.time()
	return os.date("!%Y-%m-%d", timestamp) :: string
end

function ProgressionService.start(): ()
	if started then
		return
	end
	started = true

	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			activeDailyClaims[player.UserId] = nil
		end)
	end
end

function ProgressionService.getProfile(userId: number): Types.ProfileV2
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return createFallbackProfile()
	end

	local profile = fetchProfileV2(safeUserId)
	local safeXp = sanitizeNonNegativeInt(profile.xp)
	local computedLevel = ProgressionService.getLevelFromXp(safeXp)
	profile.xp = safeXp
	profile.level = computedLevel
	return profile
end

function ProgressionService.addXp(userId: number, amount: number, reason: string?): AddXpResult
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		local fallback = createFallbackProfile()
		return {
			ok = false,
			xpAdded = 0,
			newXp = fallback.xp,
			level = fallback.level,
			leveledUp = false,
			previousLevel = fallback.level,
			profile = fallback,
		}
	end

	local _reason = if type(reason) == "string" then reason else ""
	local safeAmount = sanitizePositiveXp(amount)
	if safeAmount <= 0 then
		local current = ProgressionService.getProfile(safeUserId)
		return {
			ok = false,
			xpAdded = 0,
			newXp = current.xp,
			level = current.level,
			leveledUp = false,
			previousLevel = current.level,
			profile = current,
		}
	end

	local previousLevel = 1
	local newXp = 0
	local newLevel = 1

	local ok, updatedProfile = updateProfileV2(
		safeUserId,
		function(profile: Types.ProfileV2): Types.ProfileV2
			local currentXp = sanitizeNonNegativeInt(profile.xp)
			previousLevel = ProgressionService.getLevelFromXp(currentXp)
			newXp = currentXp + safeAmount
			newLevel = ProgressionService.getLevelFromXp(newXp)
			profile.xp = newXp
			profile.level = newLevel
			profile.updatedAt = os.time()
			return profile
		end
	)

	if not ok then
		local safeXp = sanitizeNonNegativeInt(updatedProfile.xp)
		local currentLevel = ProgressionService.getLevelFromXp(safeXp)
		updatedProfile.xp = safeXp
		updatedProfile.level = currentLevel
		return {
			ok = false,
			xpAdded = 0,
			newXp = safeXp,
			level = currentLevel,
			leveledUp = false,
			previousLevel = currentLevel,
			profile = updatedProfile,
		}
	end

	return {
		ok = true,
		xpAdded = safeAmount,
		newXp = newXp,
		level = newLevel,
		leveledUp = newLevel > previousLevel,
		previousLevel = previousLevel,
		profile = updatedProfile,
	}
end

function ProgressionService.claimDailyLogin(userId: number): DailyLoginResult
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return {
			ok = false,
			message = "User ID tidak valid.",
			streakDay = 0,
			coinsAdded = 0,
			starsAdded = 0,
			xpAdded = 0,
			profile = createFallbackProfile(),
		}
	end

	if activeDailyClaims[safeUserId] then
		local current = ProgressionService.getProfile(safeUserId)
		return {
			ok = false,
			message = "Klaim login harian sedang diproses. Tunggu sebentar ya.",
			streakDay = current.loginStreak,
			coinsAdded = 0,
			starsAdded = 0,
			xpAdded = 0,
			profile = current,
		}
	end

	activeDailyClaims[safeUserId] = true

	local now = os.time()
	local todayKey = ProgressionService.getUtcDayKey(now)
	local yesterdayKey = ProgressionService.getUtcDayKey(now - SECONDS_PER_DAY)
	local maxStreakDays = math.max(1, #Config.LOGIN_STREAK_REWARDS)

	local alreadyClaimed = false
	local nextStreak = 1
	local selectedReward = Config.LOGIN_STREAK_REWARDS[1]

	-- Record lastLoginDay before granting economy rewards so concurrent calls stay idempotent.
	local updateOk, updatedProfile = updateProfileV2(
		safeUserId,
		function(profile: Types.ProfileV2): Types.ProfileV2
			alreadyClaimed = false
			nextStreak = 1
			selectedReward = Config.LOGIN_STREAK_REWARDS[1]
			if profile.lastLoginDay == todayKey then
				alreadyClaimed = true
				nextStreak = sanitizeNonNegativeInt(profile.loginStreak)
				return profile
			end

			local currentStreak = sanitizeNonNegativeInt(profile.loginStreak)
			if profile.lastLoginDay == yesterdayKey then
				nextStreak = (currentStreak % maxStreakDays) + 1
			else
				nextStreak = 1
			end

			selectedReward = rewardByDay[nextStreak] or Config.LOGIN_STREAK_REWARDS[1]

			local nextXp = sanitizeNonNegativeInt(profile.xp) + selectedReward.xp
			profile.lastLoginDay = todayKey
			profile.loginStreak = nextStreak
			profile.xp = nextXp
			profile.level = ProgressionService.getLevelFromXp(nextXp)
			profile.updatedAt = now
			return profile
		end
	)

	if alreadyClaimed then
		activeDailyClaims[safeUserId] = nil
		return {
			ok = false,
			message = "Hadiah login harian hari ini sudah diklaim. Kembali lagi besok ya!",
			streakDay = nextStreak,
			coinsAdded = 0,
			starsAdded = 0,
			xpAdded = 0,
			profile = updatedProfile,
		}
	end

	if not updateOk then
		activeDailyClaims[safeUserId] = nil
		return {
			ok = false,
			message = "Gagal menyimpan klaim login harian. Silakan coba lagi.",
			streakDay = sanitizeNonNegativeInt(updatedProfile.loginStreak),
			coinsAdded = 0,
			starsAdded = 0,
			xpAdded = 0,
			profile = updatedProfile,
		}
	end

	local coinsAdded = 0
	local starsAdded = 0
	local economy = getEconomyService()
	if
		economy ~= nil
		and type(economy.awardActivity) == "function"
		and (selectedReward.coins > 0 or selectedReward.stars > 0)
	then
		local ok, awardResult = pcall(
			economy.awardActivity,
			safeUserId,
			"daily_login_" .. todayKey,
			selectedReward.coins,
			selectedReward.stars,
			nil
		)
		if ok and type(awardResult) == "table" and awardResult.ok == true then
			coinsAdded = sanitizeNonNegativeInt(awardResult.coinsAdded)
			starsAdded = sanitizeNonNegativeInt(awardResult.starsAdded)
		elseif not ok then
			warn(
				string.format(
					"[ProgressionService] awardActivity gagal userId=%d: %s",
					safeUserId,
					tostring(awardResult)
				)
			)
		end
	end

	activeDailyClaims[safeUserId] = nil

	return {
		ok = true,
		message = string.format(
			"Login hari ke-%d! +%d koin, +%d bintang, +%d XP.",
			nextStreak,
			coinsAdded,
			starsAdded,
			selectedReward.xp
		),
		streakDay = nextStreak,
		coinsAdded = coinsAdded,
		starsAdded = starsAdded,
		xpAdded = selectedReward.xp,
		profile = updatedProfile,
	}
end

function ProgressionService.unlockTitle(
	userId: number,
	titleId: string
): (boolean, string, Types.ProfileV2?)
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return false, "User ID tidak valid.", nil
	end

	if type(titleId) ~= "string" then
		return false, "Gelar tidak valid.", ProgressionService.getProfile(safeUserId)
	end

	local titleDef = titleById[titleId]
	if titleDef == nil then
		return false, "Gelar tidak ditemukan.", ProgressionService.getProfile(safeUserId)
	end

	local alreadyUnlocked = false
	local ok, updatedProfile = updateProfileV2(
		safeUserId,
		function(profile: Types.ProfileV2): Types.ProfileV2
			alreadyUnlocked = false
			if type(profile.unlockedTitles) ~= "table" then
				profile.unlockedTitles = {}
			end
			if profile.unlockedTitles[titleDef.id] == true then
				alreadyUnlocked = true
				return profile
			end
			profile.unlockedTitles[titleDef.id] = true
			profile.updatedAt = os.time()
			return profile
		end
	)

	if not ok then
		return false, "Gagal menyimpan gelar baru.", updatedProfile
	end

	if alreadyUnlocked then
		return true, string.format('Gelar "%s" sudah terbuka.', titleDef.label), updatedProfile
	end

	return true, string.format('Gelar "%s" berhasil dibuka!', titleDef.label), updatedProfile
end

function ProgressionService.equipTitle(
	userId: number,
	titleId: string
): (boolean, string, Types.ProfileV2?)
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return false, "User ID tidak valid.", nil
	end

	if type(titleId) ~= "string" then
		return false, "Gelar tidak valid.", ProgressionService.getProfile(safeUserId)
	end

	local titleDef = titleById[titleId]
	if titleDef == nil then
		return false, "Gelar tidak ditemukan.", ProgressionService.getProfile(safeUserId)
	end

	local owned = false
	local ok, updatedProfile = updateProfileV2(
		safeUserId,
		function(profile: Types.ProfileV2): Types.ProfileV2
			if
				type(profile.unlockedTitles) ~= "table"
				or profile.unlockedTitles[titleDef.id] ~= true
			then
				owned = false
				return profile
			end
			owned = true
			profile.title = titleDef.id
			profile.updatedAt = os.time()
			return profile
		end
	)

	if not ok then
		return false, "Gagal mengganti gelar.", updatedProfile
	end

	if not owned then
		return false, string.format('Gelar "%s" belum terbuka.', titleDef.label), updatedProfile
	end

	return true, string.format('Gelar "%s" berhasil dipakai.', titleDef.label), updatedProfile
end

function ProgressionService.recordExamOutcome(
	userId: number,
	score: number,
	grade: number,
	examType: string
): ()
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return
	end

	local safeScore = if isFiniteNumber(score) then math.clamp(math.floor(score), 0, 100) else 0
	local _safeGrade = if isFiniteNumber(grade) then math.floor(grade) else 0
	local cleanExamType = if type(examType) == "string" then examType else "exam"

	local baseXp = Config.XP_LEVEL_CONFIG.examBaseXp
	local scoreBonus = math.floor(safeScore * EXAM_SCORE_XP_FACTOR)
	ProgressionService.addXp(safeUserId, baseXp + scoreBonus, "exam_" .. cleanExamType)

	if safeScore >= JUARA_KELAS_MIN_SCORE then
		ProgressionService.unlockTitle(safeUserId, JUARA_KELAS_TITLE_ID)
	end
end

return ProgressionService
