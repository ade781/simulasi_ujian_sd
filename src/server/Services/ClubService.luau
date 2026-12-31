--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type ServiceDeps = {
	dataPersistence: any?,
	reportService: any?,
}

export type ClubLeaderboardSnapshot = {
	clubTotals: { [string]: number },
	entries: { Types.ClubRankEntry },
	weekId: string,
}

type CachedClubProfile = {
	clubId: Types.ClubId?,
	joinedAt: number,
	lastSwitchAt: number,
	totalPoints: number,
	weeklyPoints: number,
	weekId: string,
	rank: Types.ClubRankId,
	unlockedPins: { string },
}

local LEADERBOARD_LIMIT = 10
local MAX_FETCH_ENTRIES = 50
local MIN_POINTS_ADD = 1
local MAX_POINTS_ADD = 100
local MAX_CLUB_PINS = 16
local MAX_DISPLAY_NAME_LENGTH = 64
local CACHE_TTL_SECONDS = 60
local MAX_RETRIES = 3
local RETRY_BASE_SECONDS = 0.25
local KAPTEN_BADGE_ID = "kapten_klub"

local clubDefById: { [string]: Types.ClubDef } = {}
for _, clubDef in ipairs(Config.CLUB_CONFIG.clubs) do
	clubDefById[clubDef.id] = clubDef
end

local ClubService = {}

local started = false
local useMemoryFallback = false
local warnedFallback = false

local depsRef: ServiceDeps = {}
local serviceCache: { [string]: any } = {}
local addedConn: RBXScriptConnection? = nil
local removingConn: RBXScriptConnection? = nil

local activeWeekId = ""
local orderedStore: OrderedDataStore? = nil
local orderedStoreWeekId = ""

local displayNames: { [number]: string } = {}
local stateCache: { [number]: CachedClubProfile } = {}
local memoryEntries: { [string]: number } = {}

local cachedLeaderboard: ClubLeaderboardSnapshot? = nil
local cachedAt = 0
local cachedWeekId = ""

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function isValidPlayer(player: any): boolean
	return typeof(player) == "Instance"
		and player:IsA("Player")
		and isFiniteNumber(player.UserId)
		and player.UserId > 0
end

local function isValidClubId(value: any): boolean
	return type(value) == "string" and clubDefById[value] ~= nil
end

local function getCurrentWeekId(nowTime: number?): string
	local timestamp = if nowTime ~= nil and isFiniteNumber(nowTime)
		then math.floor(nowTime)
		else os.time()
	local rawYear = os.date("!%Y", timestamp)
	local rawWeek = os.date("!%W", timestamp)
	local yearStr = tostring(rawYear)
	local weekNum = tonumber(tostring(rawWeek)) or 0
	if weekNum < 1 then
		weekNum = 1
	elseif weekNum > 53 then
		weekNum = 53
	end
	return string.format("%s_W%02d", yearStr, weekNum)
end

local function getSiblingService(name: string, injected: any?): any?
	if type(injected) == "table" then
		return injected
	end
	local cached = serviceCache[name]
	if cached ~= nil then
		return if cached == false then nil else cached
	end
	local parent = script.Parent
	if parent == nil then
		return nil
	end
	local mod = parent:FindFirstChild(name)
	if mod == nil or not mod:IsA("ModuleScript") then
		return nil
	end
	local ok, loaded = pcall(require, mod)
	if ok and type(loaded) == "table" then
		serviceCache[name] = loaded
		return loaded
	end
	serviceCache[name] = false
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
	orderedStore = nil
	orderedStoreWeekId = ""
	if not warnedFallback then
		warnedFallback = true
		warn(
			string.format(
				"[ClubService] OrderedDataStore tidak tersedia (%s). "
					.. "Menggunakan penyimpanan in-memory.",
				reason
			)
		)
	end
end

local function fallbackDisplayName(userId: number): string
	return "Siswa #" .. tostring(userId)
end

local function sanitizeDisplayName(userId: number, rawName: any): string
	if type(rawName) ~= "string" then
		return fallbackDisplayName(userId)
	end
	local trimmed = string.gsub(rawName, "^%s*(.-)%s*$", "%1")
	if #trimmed == 0 then
		return fallbackDisplayName(userId)
	end
	if #trimmed > MAX_DISPLAY_NAME_LENGTH then
		return string.sub(trimmed, 1, MAX_DISPLAY_NAME_LENGTH)
	end
	return trimmed
end

local function cacheDisplayName(userId: number, rawName: any): ()
	if type(rawName) ~= "string" then
		return
	end
	local trimmed = string.gsub(rawName, "^%s*(.-)%s*$", "%1")
	if #trimmed == 0 then
		return
	end
	if #trimmed > MAX_DISPLAY_NAME_LENGTH then
		trimmed = string.sub(trimmed, 1, MAX_DISPLAY_NAME_LENGTH)
	end
	displayNames[userId] = trimmed
end

local function resolveDisplayName(userId: number): string
	local cached = displayNames[userId]
	if cached ~= nil and cached ~= "" then
		return cached
	end
	local player = Players:GetPlayerByUserId(userId)
	if player ~= nil then
		local safeName = sanitizeDisplayName(userId, player.DisplayName)
		displayNames[userId] = safeName
		return safeName
	end
	return fallbackDisplayName(userId)
end

local function computeRank(totalPoints: number): Types.ClubRankId
	local ranks = Config.CLUB_CONFIG.ranks
	if totalPoints >= ranks.kaptenPoints then
		return "kapten"
	end
	if totalPoints >= ranks.pengurusPoints then
		return "pengurus"
	end
	return "anggota"
end

local function cloneStringList(list: { string }?): { string }
	local out: { string } = {}
	if type(list) ~= "table" then
		return out
	end
	local seen: { [string]: boolean } = {}
	for _, item in ipairs(list) do
		if #out >= MAX_CLUB_PINS then
			break
		end
		if type(item) == "string" and item ~= "" and not seen[item] then
			seen[item] = true
			table.insert(out, item)
		end
	end
	return out
end

local function addPinIfMissing(pins: { string }, pinId: string): boolean
	if pinId == "" or #pins >= MAX_CLUB_PINS then
		return false
	end
	for _, existing in ipairs(pins) do
		if existing == pinId then
			return false
		end
	end
	table.insert(pins, pinId)
	return true
end

local function makeDefaultClubProfile(weekId: string): CachedClubProfile
	return {
		clubId = nil,
		joinedAt = 0,
		lastSwitchAt = 0,
		totalPoints = 0,
		weeklyPoints = 0,
		weekId = weekId,
		rank = "anggota",
		unlockedPins = {},
	}
end

local function normalizeClubProfile(raw: any, weekId: string): CachedClubProfile
	local club = makeDefaultClubProfile(weekId)
	if type(raw) ~= "table" then
		return club
	end
	if isValidClubId(raw.clubId) then
		club.clubId = raw.clubId :: Types.ClubId
	end
	if isFiniteNumber(raw.joinedAt) and raw.joinedAt >= 0 then
		club.joinedAt = math.floor(raw.joinedAt)
	end
	if isFiniteNumber(raw.lastSwitchAt) and raw.lastSwitchAt >= 0 then
		club.lastSwitchAt = math.floor(raw.lastSwitchAt)
	end
	if isFiniteNumber(raw.totalPoints) and raw.totalPoints >= 0 then
		club.totalPoints = math.floor(raw.totalPoints)
	end
	local rawWeekId = if type(raw.weekId) == "string" then raw.weekId else ""
	if rawWeekId == weekId and isFiniteNumber(raw.weeklyPoints) and raw.weeklyPoints >= 0 then
		club.weeklyPoints = math.floor(raw.weeklyPoints)
	else
		club.weeklyPoints = 0
	end
	club.weekId = weekId
	club.rank = computeRank(club.totalPoints)
	club.unlockedPins = cloneStringList(raw.unlockedPins)
	return club
end

local function toPublicClubState(club: CachedClubProfile): Types.ClubState
	return {
		clubId = club.clubId,
		joinedAt = club.joinedAt,
		lastSwitchAt = club.lastSwitchAt,
		totalPoints = club.totalPoints,
		weeklyPoints = club.weeklyPoints,
		rank = club.rank,
		unlockedPins = cloneStringList(club.unlockedPins),
	}
end

local function invalidateLeaderboardCache(): ()
	cachedLeaderboard = nil
	cachedAt = 0
	cachedWeekId = ""
end

local function syncCurrentWeek(): string
	local weekId = getCurrentWeekId()
	if weekId ~= activeWeekId then
		activeWeekId = weekId
		table.clear(memoryEntries)
		invalidateLeaderboardCache()
		orderedStore = nil
		orderedStoreWeekId = ""
		for _, club in pairs(stateCache) do
			if club.weekId ~= weekId then
				club.weeklyPoints = 0
				club.weekId = weekId
			end
		end
	end
	return weekId
end

local function makeEntryKey(clubId: Types.ClubId, userId: number): string
	return string.format("%s:%d", clubId, userId)
end

local function parseEntryKey(key: any): (Types.ClubId?, number?)
	if type(key) ~= "string" then
		return nil, nil
	end
	local rawClub, rawUid = string.match(key, "^([a-z_]+):(%d+)$")
	if rawClub == nil or rawUid == nil or not isValidClubId(rawClub) then
		return nil, nil
	end
	local uid = tonumber(rawUid)
	if uid == nil or not isFiniteNumber(uid) or uid <= 0 then
		return nil, nil
	end
	return rawClub :: Types.ClubId, math.floor(uid)
end

local function getStoreName(weekId: string): string
	return Config.CLUB_CONFIG.weeklyStorePrefix .. weekId
end

local function getOrderedStore(weekId: string): OrderedDataStore?
	if useMemoryFallback then
		return nil
	end
	if orderedStore ~= nil and orderedStoreWeekId == weekId then
		return orderedStore
	end
	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(getStoreName(weekId))
	end)
	if ok and result ~= nil then
		orderedStore = result
		orderedStoreWeekId = weekId
		return result
	end
	enableMemoryFallback(tostring(result))
	return nil
end

local function runWithRetry(fn: () -> any): (boolean, any, boolean)
	local lastErr: any = nil
	for attempt = 0, MAX_RETRIES - 1 do
		local ok, result = pcall(fn)
		if ok then
			return true, result, false
		end
		lastErr = result
		local errText = tostring(result)
		if isApiAccessDisabledError(errText) then
			enableMemoryFallback(errText)
			return false, result, true
		end
		if attempt < MAX_RETRIES - 1 then
			task.wait(RETRY_BASE_SECONDS * (2 ^ attempt))
		end
	end
	return false, lastErr, false
end

local function cloneLeaderboard(snapshot: ClubLeaderboardSnapshot): ClubLeaderboardSnapshot
	local totalsCopy: { [string]: number } = {}
	for clubId, total in pairs(snapshot.clubTotals) do
		totalsCopy[clubId] = total
	end
	local entriesCopy: { Types.ClubRankEntry } = table.create(#snapshot.entries)
	for i, entry in ipairs(snapshot.entries) do
		entriesCopy[i] = {
			rank = entry.rank,
			userId = entry.userId,
			displayName = entry.displayName,
			clubId = entry.clubId,
			points = entry.points,
			weekId = entry.weekId,
		}
	end
	return {
		clubTotals = totalsCopy,
		entries = entriesCopy,
		weekId = snapshot.weekId,
	}
end

local function buildLeaderboardSnapshot(
	weekId: string,
	remoteItems: { { key: any, value: any } }?
): ClubLeaderboardSnapshot
	local mergedPoints: { [string]: number } = {}
	if remoteItems ~= nil then
		for _, item in ipairs(remoteItems) do
			local clubId, uid = parseEntryKey(item.key)
			local rawPoints = tonumber(item.value)
			if
				clubId ~= nil
				and uid ~= nil
				and rawPoints ~= nil
				and isFiniteNumber(rawPoints)
				and rawPoints > 0
			then
				local entryKey = makeEntryKey(clubId, uid)
				mergedPoints[entryKey] = math.floor(rawPoints)
			end
		end
	end
	for entryKey, localPoints in pairs(memoryEntries) do
		if localPoints > 0 then
			local remotePoints = mergedPoints[entryKey]
			if remotePoints == nil or localPoints >= remotePoints then
				mergedPoints[entryKey] = localPoints
			end
		end
	end

	local clubTotals: { [string]: number } = {}
	for _, clubDef in ipairs(Config.CLUB_CONFIG.clubs) do
		clubTotals[clubDef.id] = 0
	end

	local allEntries: { Types.ClubRankEntry } = {}
	for entryKey, points in pairs(mergedPoints) do
		local clubId, uid = parseEntryKey(entryKey)
		if clubId ~= nil and uid ~= nil and points > 0 then
			clubTotals[clubId] = (clubTotals[clubId] or 0) + points
			table.insert(allEntries, {
				rank = 0,
				userId = uid,
				displayName = resolveDisplayName(uid),
				clubId = clubId,
				points = points,
				weekId = weekId,
			})
		end
	end

	table.sort(allEntries, function(a: Types.ClubRankEntry, b: Types.ClubRankEntry): boolean
		if a.points ~= b.points then
			return a.points > b.points
		end
		if a.userId ~= b.userId then
			return a.userId < b.userId
		end
		return a.clubId < b.clubId
	end)

	local topCount = math.min(#allEntries, LEADERBOARD_LIMIT)
	local topEntries: { Types.ClubRankEntry } = table.create(topCount)
	for i = 1, topCount do
		local entry = allEntries[i]
		entry.rank = i
		topEntries[i] = entry
	end

	return {
		clubTotals = clubTotals,
		entries = topEntries,
		weekId = weekId,
	}
end

local function updateOrderedScore(weekId: string, clubId: Types.ClubId, uid: number, delta: number)
	local entryKey = makeEntryKey(clubId, uid)
	local currentLocal = memoryEntries[entryKey] or 0
	local store = getOrderedStore(weekId)
	if store == nil then
		memoryEntries[entryKey] = currentLocal + delta
		invalidateLeaderboardCache()
		return
	end

	local computedTotal = currentLocal + delta
	local ok, resultOrErr, apiDisabled = runWithRetry(function()
		return store:UpdateAsync(entryKey, function(oldValue: any)
			local base = if type(oldValue) == "number"
					and isFiniteNumber(oldValue)
					and oldValue > 0
				then math.floor(oldValue)
				else 0
			local nextValue = base + delta
			computedTotal = nextValue
			return nextValue
		end)
	end)

	if ok then
		local authoritative = if type(resultOrErr) == "number"
				and isFiniteNumber(resultOrErr)
				and resultOrErr > 0
			then math.floor(resultOrErr)
			else computedTotal
		if activeWeekId == weekId then
			memoryEntries[entryKey] = math.max(memoryEntries[entryKey] or 0, authoritative)
			invalidateLeaderboardCache()
		end
		return
	end

	if activeWeekId == weekId then
		memoryEntries[entryKey] = (memoryEntries[entryKey] or 0) + delta
		invalidateLeaderboardCache()
	end
	if not apiDisabled then
		warn(
			string.format(
				"[ClubService] Gagal update poin OrderedDataStore (%s, %s): %s",
				weekId,
				entryKey,
				tostring(resultOrErr)
			)
		)
	end
end

local function loadCachedState(userId: number, weekId: string): CachedClubProfile
	local existing = stateCache[userId]
	if existing ~= nil then
		if existing.weekId ~= weekId then
			existing.weeklyPoints = 0
			existing.weekId = weekId
		end
		return existing
	end

	local dp = getSiblingService("DataPersistenceService", depsRef.dataPersistence)
	if dp ~= nil and type(dp.getProfileV2) == "function" then
		local ok, profile = pcall(dp.getProfileV2, userId)
		if ok and type(profile) == "table" then
			local normalized = normalizeClubProfile(profile.club, weekId)
			stateCache[userId] = normalized
			return normalized
		end
	end

	return makeDefaultClubProfile(weekId)
end

local function awardKaptenBadge(userId: number): ()
	local report = getSiblingService("ReportService", depsRef.reportService)
	if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
		pcall(report.recordSchoolActivityBadge, userId, KAPTEN_BADGE_ID)
	end
end

function ClubService.start(deps: ServiceDeps?): ()
	if deps ~= nil then
		depsRef = deps
	end
	if started then
		return
	end
	started = true

	local weekId = syncCurrentWeek()
	if not useMemoryFallback then
		getOrderedStore(weekId)
	end

	for _, player in ipairs(Players:GetPlayers()) do
		cacheDisplayName(player.UserId, player.DisplayName)
	end

	if addedConn == nil then
		addedConn = Players.PlayerAdded:Connect(function(player: Player)
			cacheDisplayName(player.UserId, player.DisplayName)
		end)
	end

	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			stateCache[player.UserId] = nil
			displayNames[player.UserId] = nil
		end)
	end
end

function ClubService.getState(userId: number): Types.ClubState
	local weekId = syncCurrentWeek()
	if not isFiniteNumber(userId) or userId <= 0 then
		return toPublicClubState(makeDefaultClubProfile(weekId))
	end
	local uid = math.floor(userId)
	return toPublicClubState(loadCachedState(uid, weekId))
end

function ClubService.joinClub(player: Player, clubId: string): (boolean, any)
	if not isValidPlayer(player) then
		return false,
			{
				ok = false,
				reason = "invalid_player",
				message = "Pemain tidak valid.",
			}
	end

	local uid = math.floor(player.UserId)
	local weekId = syncCurrentWeek()
	cacheDisplayName(uid, player.DisplayName)

	if not isValidClubId(clubId) then
		return false,
			{
				ok = false,
				reason = "invalid_club",
				message = "Klub tidak ditemukan.",
				state = ClubService.getState(uid),
			}
	end

	local targetClubId = clubId :: Types.ClubId
	local clubDef = clubDefById[targetClubId]
	local cooldownSec = math.max(0, math.floor(Config.CLUB_CONFIG.switchCooldownSec))
	local now = os.time()

	local dp = getSiblingService("DataPersistenceService", depsRef.dataPersistence)
	if dp == nil or type(dp.updateProfileV3) ~= "function" then
		return false,
			{
				ok = false,
				reason = "persistence_unavailable",
				message = "Penyimpanan profil belum siap.",
				state = ClubService.getState(uid),
			}
	end

	local rejectedReason: string? = nil
	local cooldownRemaining = 0
	local unlockedPin: string? = nil
	local updatedClub: CachedClubProfile? = nil

	local callOk, saveOk, updatedProfile = pcall(
		dp.updateProfileV3,
		uid,
		function(profile: Types.ProfileV3): Types.ProfileV3
			rejectedReason = nil
			cooldownRemaining = 0
			unlockedPin = nil
			updatedClub = nil
			local club = normalizeClubProfile(profile.club, weekId)
			if club.clubId == targetClubId then
				rejectedReason = "already_joined"
				updatedClub = club
				profile.club = club
				return profile
			end
			if club.clubId ~= nil then
				local lastRef = if club.lastSwitchAt > 0 then club.lastSwitchAt else club.joinedAt
				local elapsed = now - lastRef
				if lastRef > 0 and elapsed < cooldownSec then
					rejectedReason = "cooldown"
					cooldownRemaining = cooldownSec - elapsed
					updatedClub = club
					profile.club = club
					return profile
				end
			end

			club.clubId = targetClubId
			club.joinedAt = now
			club.lastSwitchAt = now
			club.rank = computeRank(club.totalPoints)
			if addPinIfMissing(club.unlockedPins, clubDef.pinId) then
				unlockedPin = clubDef.pinId
			end
			profile.club = club
			updatedClub = club
			return profile
		end
	)

	if not callOk then
		warn(string.format("[ClubService] joinClub gagal (userId=%d): %s", uid, tostring(saveOk)))
		return false,
			{
				ok = false,
				reason = "save_failed",
				message = "Gagal menyimpan pilihan klub.",
				state = ClubService.getState(uid),
			}
	end

	local finalClub = if type(updatedProfile) == "table" and type(updatedProfile.club) == "table"
		then normalizeClubProfile(updatedProfile.club, weekId)
		elseif updatedClub ~= nil then updatedClub
		else makeDefaultClubProfile(weekId)
	stateCache[uid] = finalClub

	if rejectedReason == "already_joined" then
		return false,
			{
				ok = false,
				reason = "already_joined",
				message = "Kamu sudah bergabung di " .. clubDef.name .. ".",
				state = toPublicClubState(finalClub),
			}
	end
	if rejectedReason == "cooldown" then
		return false,
			{
				ok = false,
				reason = "cooldown",
				cooldownRemaining = cooldownRemaining,
				message = string.format(
					"Tunggu %d detik sebelum pindah klub.",
					cooldownRemaining
				),
				state = toPublicClubState(finalClub),
			}
	end
	if saveOk ~= true then
		warn(string.format("[ClubService] updateProfileV3 failed (userId=%d)", uid))
		return false,
			{
				ok = false,
				reason = "save_failed",
				message = "Gagal menyimpan pilihan klub. Silakan coba lagi.",
			}
	end

	return true,
		{
			ok = true,
			clubId = targetClubId,
			unlockedPin = unlockedPin,
			message = "Berhasil bergabung ke " .. clubDef.name .. "!",
			state = toPublicClubState(finalClub),
		}
end

function ClubService.addPoints(userId: number, points: number, _reason: string?): (boolean, number)
	local weekId = syncCurrentWeek()
	if not isFiniteNumber(userId) or userId <= 0 then
		return false, 0
	end
	local uid = math.floor(userId)
	if not isFiniteNumber(points) or points <= 0 then
		local existing = loadCachedState(uid, weekId)
		return false, existing.weeklyPoints
	end
	local delta = math.clamp(math.floor(points), MIN_POINTS_ADD, MAX_POINTS_ADD)

	local dp = getSiblingService("DataPersistenceService", depsRef.dataPersistence)
	if dp == nil or type(dp.updateProfileV3) ~= "function" then
		return false, 0
	end

	local activeClubId: Types.ClubId? = nil
	local promotedToKapten = false
	local newWeeklyPoints = 0
	local updatedClub: CachedClubProfile? = nil

	local callOk, saveOk, updatedProfile = pcall(
		dp.updateProfileV3,
		uid,
		function(profile: Types.ProfileV3): Types.ProfileV3
			activeClubId = nil
			promotedToKapten = false
			newWeeklyPoints = 0
			updatedClub = nil
			local club = normalizeClubProfile(profile.club, weekId)
			if club.clubId == nil then
				updatedClub = club
				profile.club = club
				return profile
			end

			local prevRank = club.rank
			club.totalPoints += delta
			club.weeklyPoints += delta
			club.rank = computeRank(club.totalPoints)
			if club.rank == "kapten" then
				addPinIfMissing(club.unlockedPins, "pin_kapten_" .. club.clubId)
				if prevRank ~= "kapten" then
					promotedToKapten = true
				end
			end

			activeClubId = club.clubId
			newWeeklyPoints = club.weeklyPoints
			updatedClub = club
			profile.club = club
			return profile
		end
	)

	if not callOk or saveOk ~= true then
		warn(string.format("[ClubService] addPoints gagal (userId=%d): %s", uid, tostring(saveOk)))
		return false, 0
	end

	local finalClub = if type(updatedProfile) == "table" and type(updatedProfile.club) == "table"
		then normalizeClubProfile(updatedProfile.club, weekId)
		elseif updatedClub ~= nil then updatedClub
		else makeDefaultClubProfile(weekId)
	stateCache[uid] = finalClub

	if activeClubId == nil then
		return false, 0
	end

	updateOrderedScore(weekId, activeClubId, uid, delta)

	if promotedToKapten then
		awardKaptenBadge(uid)
	end

	return true, newWeeklyPoints
end

function ClubService.awardClubPoints(
	userId: number,
	clubIdOrPoints: any,
	pointsOrReason: any?
): (boolean, number)
	if type(clubIdOrPoints) == "number" then
		local reason = if type(pointsOrReason) == "string" then pointsOrReason else nil
		return ClubService.addPoints(userId, clubIdOrPoints, reason)
	end
	if type(clubIdOrPoints) == "string" and type(pointsOrReason) == "number" then
		return ClubService.addPoints(userId, pointsOrReason, clubIdOrPoints)
	end
	return false, 0
end

function ClubService.getLeaderboard(): ClubLeaderboardSnapshot
	local weekId = syncCurrentWeek()
	local nowClock = os.clock()
	if
		cachedLeaderboard ~= nil
		and cachedWeekId == weekId
		and (nowClock - cachedAt) < CACHE_TTL_SECONDS
	then
		return cloneLeaderboard(cachedLeaderboard)
	end

	local remoteItems: { { key: any, value: any } }? = nil
	local store = getOrderedStore(weekId)
	if store ~= nil then
		local ok, resultOrErr, apiDisabled = runWithRetry(function()
			local pages = store:GetSortedAsync(false, MAX_FETCH_ENTRIES)
			return pages:GetCurrentPage()
		end)
		if ok and type(resultOrErr) == "table" then
			remoteItems = resultOrErr
		elseif not apiDisabled then
			warn(
				string.format(
					"[ClubService] Gagal membaca peringkat klub minggu %s: %s",
					weekId,
					tostring(resultOrErr)
				)
			)
			if cachedLeaderboard ~= nil and cachedWeekId == weekId then
				return cloneLeaderboard(cachedLeaderboard)
			end
		end
	end

	local snapshot = buildLeaderboardSnapshot(weekId, remoteItems)
	cachedLeaderboard = snapshot
	cachedAt = nowClock
	cachedWeekId = weekId
	return cloneLeaderboard(snapshot)
end

function ClubService.stop(): ()
	started = false
	if addedConn ~= nil then
		addedConn:Disconnect()
		addedConn = nil
	end
	if removingConn ~= nil then
		removingConn:Disconnect()
		removingConn = nil
	end
	orderedStore = nil
	orderedStoreWeekId = ""
	invalidateLeaderboardCache()
	table.clear(stateCache)
	table.clear(memoryEntries)
	table.clear(serviceCache)
end

return ClubService
