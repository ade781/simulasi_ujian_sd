--!strict

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type WeeklyRankEntry = Types.WeeklyRankEntry

local DEFAULT_LIMIT = 10
local MIN_LIMIT = 1
local MAX_LIMIT = 50
local MIN_POINTS_ADD = 1
local MAX_POINTS_ADD = 5000
local MAX_DISPLAY_NAME_LENGTH = 64
local CACHE_TTL_SECONDS = 60
local MAX_RETRIES = 3
local RETRY_BASE_SECONDS = 0.25

local started = false
local useMemoryFallback = false
local warnedFallback = false

local activeWeekKey = ""
local orderedStore: OrderedDataStore? = nil
local orderedStoreWeekKey = ""

local displayNames: { [number]: string } = {}
local memoryPoints: { [number]: number } = {}
local memoryUpdatedAt: { [number]: number } = {}
local lastPlayerUpdateAt: { [number]: number } = {}

local cachedEntries: { WeeklyRankEntry }? = nil
local cachedAt = 0
local cachedWeekKey = ""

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
	orderedStore = nil
	orderedStoreWeekKey = ""
	if not warnedFallback then
		warnedFallback = true
		warn(
			string.format(
				"[WeeklyLeaderboardService] OrderedDataStore tidak tersedia (%s). "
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

local function clampLimit(limit: number?): number
	if limit == nil or not isFiniteNumber(limit) then
		return DEFAULT_LIMIT
	end
	return math.clamp(math.floor(limit), MIN_LIMIT, MAX_LIMIT)
end

local function cloneEntry(entry: WeeklyRankEntry): WeeklyRankEntry
	return {
		userId = entry.userId,
		displayName = entry.displayName,
		weekKey = entry.weekKey,
		points = entry.points,
		rank = entry.rank,
		updatedAt = entry.updatedAt,
	}
end

local function sliceEntries(entries: { WeeklyRankEntry }, limit: number): { WeeklyRankEntry }
	local count = math.min(#entries, limit)
	local result: { WeeklyRankEntry } = table.create(count)
	for i = 1, count do
		result[i] = cloneEntry(entries[i])
	end
	return result
end

local function invalidateCache(): ()
	cachedEntries = nil
	cachedAt = 0
	cachedWeekKey = ""
end

local WeeklyLeaderboardService = {}

function WeeklyLeaderboardService.getCurrentWeekKey(nowTime: number?): string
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

local function syncCurrentWeek(): string
	local weekKey = WeeklyLeaderboardService.getCurrentWeekKey()
	if weekKey ~= activeWeekKey then
		activeWeekKey = weekKey
		table.clear(memoryPoints)
		table.clear(memoryUpdatedAt)
		invalidateCache()
		orderedStore = nil
		orderedStoreWeekKey = ""
	end
	return weekKey
end

local function getStoreName(weekKey: string): string
	return Config.DATASTORE_NAME .. "_Weekly_" .. weekKey
end

local function getOrderedStore(weekKey: string): OrderedDataStore?
	if useMemoryFallback then
		return nil
	end

	if orderedStore ~= nil and orderedStoreWeekKey == weekKey then
		return orderedStore
	end

	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(getStoreName(weekKey))
	end)

	if ok and result ~= nil then
		orderedStore = result
		orderedStoreWeekKey = weekKey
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

local function buildSortedEntries(
	weekKey: string,
	remoteItems: { { key: any, value: any } }?
): { WeeklyRankEntry }
	local nowUnix = os.time()
	local mergedPoints: { [number]: number } = {}
	local mergedUpdatedAt: { [number]: number } = {}

	if remoteItems ~= nil then
		for _, item in ipairs(remoteItems) do
			local parsedUserId = tonumber(item.key)
			local parsedPoints = tonumber(item.value)
			if
				parsedUserId ~= nil
				and isFiniteNumber(parsedUserId)
				and parsedPoints ~= nil
				and isFiniteNumber(parsedPoints)
				and parsedPoints > 0
			then
				local uid = math.floor(parsedUserId)
				local pts = math.floor(parsedPoints)
				mergedPoints[uid] = pts
				mergedUpdatedAt[uid] = nowUnix
			end
		end
	end

	for uid, localPts in pairs(memoryPoints) do
		if localPts > 0 then
			local remotePts = mergedPoints[uid]
			if remotePts == nil or localPts >= remotePts then
				mergedPoints[uid] = localPts
				mergedUpdatedAt[uid] = memoryUpdatedAt[uid] or nowUnix
			end
		end
	end

	local entries: { WeeklyRankEntry } = {}
	for uid, pts in pairs(mergedPoints) do
		table.insert(entries, {
			userId = uid,
			displayName = resolveDisplayName(uid),
			weekKey = weekKey,
			points = pts,
			rank = 0,
			updatedAt = mergedUpdatedAt[uid] or nowUnix,
		})
	end

	table.sort(entries, function(a: WeeklyRankEntry, b: WeeklyRankEntry): boolean
		if a.points ~= b.points then
			return a.points > b.points
		end
		return a.userId < b.userId
	end)

	local maxCount = math.min(#entries, MAX_LIMIT)
	local ranked: { WeeklyRankEntry } = table.create(maxCount)
	for i = 1, maxCount do
		local entry = entries[i]
		entry.rank = i
		ranked[i] = entry
	end

	return ranked
end

local function fetchAndCacheTop(weekKey: string, bypassCache: boolean): { WeeklyRankEntry }
	local nowClock = os.clock()
	if
		not bypassCache
		and cachedEntries ~= nil
		and cachedWeekKey == weekKey
		and (nowClock - cachedAt) < CACHE_TTL_SECONDS
	then
		return cachedEntries
	end

	local remoteItems: { { key: any, value: any } }? = nil
	local store = getOrderedStore(weekKey)
	if store ~= nil then
		local ok, resultOrErr, apiDisabled = runWithRetry(function()
			local pages = store:GetSortedAsync(false, MAX_LIMIT)
			return pages:GetCurrentPage()
		end)

		if ok and type(resultOrErr) == "table" then
			remoteItems = resultOrErr
		elseif not apiDisabled then
			warn(
				string.format(
					"[WeeklyLeaderboardService] Gagal membaca peringkat minggu %s: %s",
					weekKey,
					tostring(resultOrErr)
				)
			)
			if cachedEntries ~= nil and cachedWeekKey == weekKey then
				return cachedEntries
			end
		end
	end

	local ranked = buildSortedEntries(weekKey, remoteItems)
	cachedEntries = ranked
	cachedAt = nowClock
	cachedWeekKey = weekKey
	return ranked
end

function WeeklyLeaderboardService.isUsingMemoryFallback(): boolean
	return useMemoryFallback
end

function WeeklyLeaderboardService.start(): ()
	if started then
		return
	end
	started = true

	local weekKey = syncCurrentWeek()
	if not useMemoryFallback then
		getOrderedStore(weekKey)
	end

	for _, player in ipairs(Players:GetPlayers()) do
		cacheDisplayName(player.UserId, player.DisplayName)
	end

	Players.PlayerAdded:Connect(function(player: Player)
		cacheDisplayName(player.UserId, player.DisplayName)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		-- Only clean transient bookkeeping; retain weekly points and display names.
		lastPlayerUpdateAt[player.UserId] = nil
	end)
end

function WeeklyLeaderboardService.addPoints(
	userId: number,
	displayName: string,
	pointsToAdd: number
): (boolean, number)
	local weekKey = syncCurrentWeek()

	if not isFiniteNumber(userId) then
		return false, 0
	end
	local uid = math.floor(userId)
	local currentLocal = memoryPoints[uid] or 0

	if not isFiniteNumber(pointsToAdd) or pointsToAdd < MIN_POINTS_ADD then
		return false, currentLocal
	end
	local delta = math.clamp(math.floor(pointsToAdd), MIN_POINTS_ADD, MAX_POINTS_ADD)

	cacheDisplayName(uid, displayName)
	local nowUnix = os.time()
	lastPlayerUpdateAt[uid] = nowUnix

	local store = getOrderedStore(weekKey)
	if store == nil then
		local nextTotal = currentLocal + delta
		memoryPoints[uid] = nextTotal
		memoryUpdatedAt[uid] = nowUnix
		invalidateCache()
		return true, nextTotal
	end

	local key = tostring(uid)
	local computedTotal = currentLocal + delta
	local ok, resultOrErr, apiDisabled = runWithRetry(function()
		local updated = store:UpdateAsync(key, function(oldValue: any)
			local base = if type(oldValue) == "number"
					and isFiniteNumber(oldValue)
					and oldValue > 0
				then math.floor(oldValue)
				else 0
			local nextValue = base + delta
			computedTotal = nextValue
			return nextValue
		end)
		return updated
	end)

	if ok then
		local authoritativeTotal = if type(resultOrErr) == "number"
				and isFiniteNumber(resultOrErr)
				and resultOrErr > 0
			then math.floor(resultOrErr)
			else computedTotal
		if activeWeekKey == weekKey then
			memoryPoints[uid] = math.max(memoryPoints[uid] or 0, authoritativeTotal)
			memoryUpdatedAt[uid] = nowUnix
			invalidateCache()
		end
		return true, authoritativeTotal
	end

	if apiDisabled then
		if activeWeekKey == weekKey then
			local nextTotal = (memoryPoints[uid] or 0) + delta
			memoryPoints[uid] = nextTotal
			memoryUpdatedAt[uid] = nowUnix
			invalidateCache()
			return true, nextTotal
		end
		return true, currentLocal + delta
	end

	local fallbackTotal = currentLocal + delta
	if activeWeekKey == weekKey then
		fallbackTotal = (memoryPoints[uid] or 0) + delta
		memoryPoints[uid] = fallbackTotal
		memoryUpdatedAt[uid] = nowUnix
		invalidateCache()
	end
	warn(
		string.format(
			"[WeeklyLeaderboardService] Gagal menambah poin userId=%d minggu %s: %s",
			uid,
			weekKey,
			tostring(resultOrErr)
		)
	)
	return false, fallbackTotal
end

function WeeklyLeaderboardService.getTopEntries(limit: number?): { WeeklyRankEntry }
	local weekKey = syncCurrentWeek()
	local maxResults = clampLimit(limit)
	local ranked = fetchAndCacheTop(weekKey, false)
	return sliceEntries(ranked, maxResults)
end

function WeeklyLeaderboardService.refreshNow(limit: number?): { WeeklyRankEntry }
	local weekKey = syncCurrentWeek()
	local maxResults = clampLimit(limit)
	local ranked = fetchAndCacheTop(weekKey, true)
	return sliceEntries(ranked, maxResults)
end

return WeeklyLeaderboardService
