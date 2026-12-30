--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type LeaderboardEntry = Types.LeaderboardEntry

local MIN_SCORE = 0
local MAX_SCORE = 100
local DEFAULT_LIMIT = 10
local MAX_LIMIT = 100
local MAX_DISPLAY_NAME_LENGTH = 64
local DATASTORE_WRITE_COOLDOWN_SECONDS = 5
local DATASTORE_READ_CACHE_TTL_SECONDS = 15

local started = false
local playerRemovingConnected = false
local useMemoryFallback = false
local warnedFallback = false

local orderedStores: { [number]: OrderedDataStore } = {}
local memoryEntries: { [number]: { [number]: LeaderboardEntry } } = {}
local lastWriteAt: { [string]: number } = {}
local remoteCache: { [number]: { fetchedAt: number, entries: { LeaderboardEntry } } } = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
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
				"[LeaderboardService] OrderedDataStore tidak tersedia (%s). Menggunakan leaderboard in-memory sementara.",
				reason
			)
		)
	end
end

local function validateGrade(grade: any): number?
	if not isFiniteNumber(grade) then
		return nil
	end
	local gradeInt = math.floor(grade)
	if gradeInt < Config.MIN_GRADE or gradeInt > Config.MAX_GRADE then
		return nil
	end
	return gradeInt
end

local function sanitizeDisplayName(userId: number, displayName: any): string
	if type(displayName) ~= "string" then
		return "Siswa " .. tostring(userId)
	end
	local trimmed = string.gsub(displayName, "^%s*(.-)%s*$", "%1")
	if #trimmed == 0 then
		return "Siswa " .. tostring(userId)
	end
	if #trimmed > MAX_DISPLAY_NAME_LENGTH then
		return string.sub(trimmed, 1, MAX_DISPLAY_NAME_LENGTH)
	end
	return trimmed
end

local function cloneEntry(entry: LeaderboardEntry): LeaderboardEntry
	return {
		userId = entry.userId,
		displayName = entry.displayName,
		grade = entry.grade,
		bestScore = entry.bestScore,
		updatedAt = entry.updatedAt,
	}
end

local function ensureGradeBucket(grade: number): { [number]: LeaderboardEntry }
	local bucket = memoryEntries[grade]
	if bucket == nil then
		bucket = {}
		memoryEntries[grade] = bucket
	end
	return bucket
end

local function getStoreName(grade: number): string
	return string.format("%s_Leaderboard_G%d", Config.DATASTORE_NAME, grade)
end

local function getOrderedStore(grade: number): OrderedDataStore?
	if useMemoryFallback then
		return nil
	end

	local existing = orderedStores[grade]
	if existing ~= nil then
		return existing
	end

	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(getStoreName(grade))
	end)

	if ok and result ~= nil then
		orderedStores[grade] = result
		return result
	end

	enableMemoryFallback(tostring(result))
	return nil
end

local function resolveDisplayName(grade: number, userId: number): string
	local bucket = memoryEntries[grade]
	if bucket ~= nil and bucket[userId] ~= nil then
		return bucket[userId].displayName
	end

	local player = Players:GetPlayerByUserId(userId)
	if player ~= nil then
		return sanitizeDisplayName(userId, player.DisplayName)
	end

	return "Siswa " .. tostring(userId)
end

local function fetchRemoteTop(grade: number, limit: number): { LeaderboardEntry }
	local store = getOrderedStore(grade)
	if store == nil then
		return {}
	end

	local now = os.clock()
	local cached = remoteCache[grade]
	if cached ~= nil and (now - cached.fetchedAt) < DATASTORE_READ_CACHE_TTL_SECONDS then
		return cached.entries
	end

	local ok, pagesOrErr = pcall(function()
		return store:GetSortedAsync(false, math.max(limit, DEFAULT_LIMIT))
	end)

	if not ok or pagesOrErr == nil then
		local errText = tostring(pagesOrErr)
		if isApiAccessDisabledError(errText) then
			enableMemoryFallback(errText)
		end
		return if cached ~= nil then cached.entries else {}
	end

	local pageOk, pageItems = pcall(function()
		return pagesOrErr:GetCurrentPage()
	end)

	if not pageOk or type(pageItems) ~= "table" then
		return if cached ~= nil then cached.entries else {}
	end

	local entries: { LeaderboardEntry } = {}
	local fetchedTimestamp = os.time()

	for _, item in ipairs(pageItems) do
		local userId = tonumber(item.key)
		local score = tonumber(item.value)
		if userId ~= nil and score ~= nil and isFiniteNumber(score) then
			table.insert(entries, {
				userId = math.floor(userId),
				displayName = resolveDisplayName(grade, math.floor(userId)),
				grade = grade,
				bestScore = math.clamp(score, MIN_SCORE, MAX_SCORE),
				updatedAt = fetchedTimestamp,
			})
		end
	end

	remoteCache[grade] = {
		fetchedAt = now,
		entries = entries,
	}

	return entries
end

local LeaderboardService = {}

function LeaderboardService.start(): ()
	if started then
		return
	end
	started = true

	if not playerRemovingConnected then
		playerRemovingConnected = true
		Players.PlayerRemoving:Connect(function(player: Player)
			local userPrefix = tostring(player.UserId) .. ":"
			for grade = Config.MIN_GRADE, Config.MAX_GRADE do
				lastWriteAt[userPrefix .. tostring(grade)] = nil
			end
		end)
	end

	for grade = Config.MIN_GRADE, Config.MAX_GRADE do
		ensureGradeBucket(grade)
		if not useMemoryFallback then
			getOrderedStore(grade)
		end
	end
end

function LeaderboardService.submitScore(
	userId: number,
	displayName: string,
	grade: number,
	score: number
): ()
	if not isFiniteNumber(userId) or not isFiniteNumber(score) then
		return
	end

	local gradeInt = validateGrade(grade)
	if gradeInt == nil then
		return
	end

	local userIdInt = math.floor(userId)
	local clampedScore = math.clamp(score, MIN_SCORE, MAX_SCORE)
	local safeName = sanitizeDisplayName(userIdInt, displayName)
	local nowUnix = os.time()

	local bucket = ensureGradeBucket(gradeInt)
	local existing = bucket[userIdInt]
	local isNewBest = existing == nil or clampedScore > existing.bestScore

	if isNewBest then
		bucket[userIdInt] = {
			userId = userIdInt,
			displayName = safeName,
			grade = gradeInt,
			bestScore = clampedScore,
			updatedAt = nowUnix,
		}
		remoteCache[gradeInt] = nil
	elseif existing ~= nil then
		existing.displayName = safeName
	end

	if not isNewBest then
		return
	end

	local store = getOrderedStore(gradeInt)
	if store == nil then
		return
	end

	local writeKey = tostring(userIdInt) .. ":" .. tostring(gradeInt)
	local nowClock = os.clock()
	local previousWrite = lastWriteAt[writeKey]
	if previousWrite ~= nil and (nowClock - previousWrite) < DATASTORE_WRITE_COOLDOWN_SECONDS then
		return
	end
	lastWriteAt[writeKey] = nowClock

	-- OrderedDataStore only accepts integer values.
	local integerScore = math.clamp(math.floor(clampedScore + 0.5), MIN_SCORE, MAX_SCORE)
	local ok, err = pcall(function()
		store:UpdateAsync(tostring(userIdInt), function(oldValue: any)
			if
				type(oldValue) == "number"
				and isFiniteNumber(oldValue)
				and oldValue >= integerScore
			then
				return nil
			end
			return integerScore
		end)
	end)

	if not ok then
		local errText = tostring(err)
		if isApiAccessDisabledError(errText) then
			enableMemoryFallback(errText)
		else
			warn(
				string.format(
					"[LeaderboardService] Gagal memperbarui skor userId=%d grade=%d: %s",
					userIdInt,
					gradeInt,
					errText
				)
			)
		end
	end
end

function LeaderboardService.getTopByGrade(grade: number, limit: number?): { LeaderboardEntry }
	local gradeInt = validateGrade(grade)
	if gradeInt == nil then
		return {}
	end

	local maxResults = DEFAULT_LIMIT
	if limit ~= nil and isFiniteNumber(limit) then
		maxResults = math.clamp(math.floor(limit), 0, MAX_LIMIT)
	end
	if maxResults == 0 then
		return {}
	end

	local mergedByUser: { [number]: LeaderboardEntry } = {}

	local remoteEntries = fetchRemoteTop(gradeInt, maxResults)
	for _, entry in ipairs(remoteEntries) do
		mergedByUser[entry.userId] = cloneEntry(entry)
	end

	local bucket = ensureGradeBucket(gradeInt)
	for userId, localEntry in pairs(bucket) do
		local current = mergedByUser[userId]
		if current == nil or localEntry.bestScore >= current.bestScore then
			mergedByUser[userId] = cloneEntry(localEntry)
		end
	end

	local results: { LeaderboardEntry } = {}
	for _, entry in pairs(mergedByUser) do
		table.insert(results, entry)
	end

	table.sort(results, function(a: LeaderboardEntry, b: LeaderboardEntry): boolean
		if a.bestScore ~= b.bestScore then
			return a.bestScore > b.bestScore
		end
		if a.updatedAt ~= b.updatedAt then
			return a.updatedAt < b.updatedAt
		end
		return a.userId < b.userId
	end)

	if #results > maxResults then
		local trimmed: { LeaderboardEntry } = {}
		for i = 1, maxResults do
			table.insert(trimmed, results[i])
		end
		return trimmed
	end

	return results
end

return LeaderboardService
