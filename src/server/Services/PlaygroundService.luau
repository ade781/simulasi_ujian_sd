--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type PlaygroundServiceDeps = {
	remotes: any?,
	mapRoot: Instance?,
	economyService: any?,
	progressionService: any?,
	questService: any?,
	clubService: any?,
	reportService: any?,
	checkProximity: boolean?,
}

type UserRecord = {
	playCount: number,
	lastPlayedAt: number,
	lastGameType: string,
	lastScore: number,
}

local PLAYGROUND_CONFIG = Config.PLAYGROUND_CONFIG
local COOLDOWN_SEC = math.max(0, PLAYGROUND_CONFIG.cooldownSec)
local REWARD_COINS = math.max(0, PLAYGROUND_CONFIG.rewardCoins)
local REWARD_XP = math.max(0, PLAYGROUND_CONFIG.rewardXp)
local CLUB_POINTS = math.max(0, PLAYGROUND_CONFIG.clubPoints)

local STUDS_PER_METER = Config.STUDS_PER_METER
local DEFAULT_LANDMARK_M = Vector3.new(136.0, 0.37, 122.0)
local PROXIMITY_RADIUS_METERS = 20.0
local PROXIMITY_RADIUS_STUDS = PROXIMITY_RADIUS_METERS * STUDS_PER_METER
local PROXIMITY_RADIUS_STUDS_SQ = PROXIMITY_RADIUS_STUDS * PROXIMITY_RADIUS_STUDS

local GAME_VOLI_RALLY = "voli_rally"
local GAME_AYUNAN_SANTAI = "ayunan_santai"
local DEFAULT_GAME_TYPE = GAME_VOLI_RALLY
local MAX_GAME_TYPE_LEN = 32
local DEFAULT_TIMING_QUALITY = 0.5
local MIN_RALLY_SCORE = 1
local MAX_RALLY_SCORE = 5

local BADGE_ATLET_ID = "atlet_taman"
local TITLE_JUARA_ID = "juara_taman"
local ATLET_UNLOCK_PLAYS = 3

local VALID_GAMES: { [string]: boolean } = {
	[GAME_VOLI_RALLY] = true,
	[GAME_AYUNAN_SANTAI] = true,
}

local started = false
local removingConn: RBXScriptConnection? = nil
local userRecords: { [number]: UserRecord } = {}
local inFlightUsers: { [number]: boolean } = {}
local depsRef: PlaygroundServiceDeps = {}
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

local function validateGameType(rawGameType: any): string?
	if rawGameType == nil then
		return DEFAULT_GAME_TYPE
	end
	if type(rawGameType) ~= "string" or #rawGameType == 0 or #rawGameType > MAX_GAME_TYPE_LEN then
		return nil
	end
	local trimmed = string.gsub(rawGameType, "^%s*(.-)%s*$", "%1")
	if not VALID_GAMES[trimmed] then
		return nil
	end
	return trimmed
end

local function resolveVoliScore(timingQuality: any): (boolean, number)
	if timingQuality == nil then
		return true, math.clamp(math.floor(DEFAULT_TIMING_QUALITY * 4 + 0.5) + 1, 1, 5)
	end
	if not isFiniteNumber(timingQuality) or timingQuality < 0 or timingQuality > 1 then
		return false, 0
	end
	local scaled = math.floor(timingQuality * (MAX_RALLY_SCORE - MIN_RALLY_SCORE) + 0.5)
	return true, math.clamp(MIN_RALLY_SCORE + scaled, MIN_RALLY_SCORE, MAX_RALLY_SCORE)
end

local function getPlaygroundCenterStuds(): Vector3
	local landmarks = Config.V6_LANDMARKS
	local lm = if landmarks then landmarks.taman_bermain else nil
	if lm ~= nil then
		return Vector3.new(lm.x, lm.y, lm.z) * STUDS_PER_METER
	end
	return DEFAULT_LANDMARK_M * STUDS_PER_METER
end

local function isWithinPlaygroundProximity(player: any): (boolean, string?)
	if depsRef.checkProximity == false then
		return true, nil
	end
	local character = player.Character
	if typeof(character) ~= "Instance" then
		return false, "character_missing"
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil and character:IsA("Model") then
		root = character.PrimaryPart
	end
	if root == nil or not root:IsA("BasePart") then
		return false, "character_missing"
	end
	local center = getPlaygroundCenterStuds()
	local pos = root.Position
	local dx = pos.X - center.X
	local dz = pos.Z - center.Z
	if (dx * dx + dz * dz) > PROXIMITY_RADIUS_STUDS_SQ then
		return false, "out_of_range"
	end
	return true, nil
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

local function getCooldownRemaining(record: UserRecord?, now: number): number
	if record == nil or record.lastPlayedAt <= 0 then
		return 0
	end
	return math.max(0, math.floor((record.lastPlayedAt + COOLDOWN_SEC) - now))
end

local function buildState(record: UserRecord?, now: number): Types.PlaygroundGameState
	return {
		active = false,
		gameType = if record ~= nil then record.lastGameType else DEFAULT_GAME_TYPE,
		score = if record ~= nil then record.lastScore else 0,
		cooldownRemainingSec = getCooldownRemaining(record, now),
	}
end

local function grantRewardsAndHooks(
	userId: number,
	activityId: string
): (number, number, number, boolean, boolean)
	local coinsEarned = 0
	local economy = getEconomy()
	if economy ~= nil and type(economy.awardActivity) == "function" then
		local ok, result = pcall(
			economy.awardActivity,
			userId,
			"playground_" .. activityId,
			REWARD_COINS,
			0,
			nil
		)
		if ok and type(result) == "table" and result.ok then
			coinsEarned = if isFiniteNumber(result.coinsAdded)
				then math.floor(result.coinsAdded)
				else REWARD_COINS
		else
			warn(
				string.format(
					"[PlaygroundService] awardActivity gagal userId=%d: %s",
					userId,
					tostring(if ok then result and result.message else result)
				)
			)
		end
	end

	local xpEarned = 0
	local progression = getProgression()
	if progression ~= nil and type(progression.addXp) == "function" then
		local ok, result = pcall(progression.addXp, userId, REWARD_XP, "playground_" .. activityId)
		if ok then
			xpEarned = REWARD_XP
			if type(result) == "table" and isFiniteNumber(result.xpAdded) then
				xpEarned = math.floor(result.xpAdded)
			end
		else
			warn(
				string.format(
					"[PlaygroundService] addXp gagal userId=%d: %s",
					userId,
					tostring(result)
				)
			)
		end
	end

	local clubPointsEarned = 0
	local club = getClub()
	if club ~= nil and type(club.addPoints) == "function" then
		local ok, err = pcall(club.addPoints, userId, CLUB_POINTS, "playground_play")
		if ok then
			clubPointsEarned = CLUB_POINTS
		else
			warn(
				string.format(
					"[PlaygroundService] ClubService.addPoints gagal userId=%d: %s",
					userId,
					tostring(err)
				)
			)
		end
	end

	local quest = getQuest()
	if quest ~= nil and type(quest.recordEvent) == "function" then
		local ok, err = pcall(quest.recordEvent, userId, "playground_play", activityId, 1)
		if not ok then
			warn(
				string.format(
					"[PlaygroundService] QuestService.recordEvent gagal userId=%d: %s",
					userId,
					tostring(err)
				)
			)
		end
	end

	local badgeAwarded = false
	local titleUnlocked = false
	local record = userRecords[userId]
	if record ~= nil and record.playCount >= ATLET_UNLOCK_PLAYS then
		local report = getReport()
		if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
			local ok, awarded = pcall(report.recordSchoolActivityBadge, userId, BADGE_ATLET_ID)
			if ok then
				badgeAwarded = awarded == true
			else
				warn(
					string.format(
						"[PlaygroundService] recordBadge gagal userId=%d: %s",
						userId,
						tostring(awarded)
					)
				)
			end
		end
		if progression ~= nil and type(progression.unlockTitle) == "function" then
			local ok, unlocked = pcall(progression.unlockTitle, userId, TITLE_JUARA_ID)
			if ok then
				titleUnlocked = unlocked == true
			else
				warn(
					string.format(
						"[PlaygroundService] unlockTitle gagal userId=%d: %s",
						userId,
						tostring(unlocked)
					)
				)
			end
		end
	end

	return coinsEarned, xpEarned, clubPointsEarned, badgeAwarded, titleUnlocked
end

local PlaygroundService = {}

function PlaygroundService.start(deps: PlaygroundServiceDeps?): ()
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
			userRecords[player.UserId] = nil
			inFlightUsers[player.UserId] = nil
		end)
	end
end

function PlaygroundService.getState(userId: number): Types.PlaygroundGameState
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return buildState(nil, os.time())
	end
	return buildState(userRecords[safeUserId], os.time())
end

function PlaygroundService.performAction(
	player: Player,
	gameType: string?,
	timingQuality: number?
): (boolean, any)
	local userId = validatePlayer(player)
	if userId == nil then
		return false,
			{
				ok = false,
				reason = "invalid_player",
				message = "Pemain tidak valid.",
			}
	end

	local activityId = validateGameType(gameType)
	if activityId == nil then
		return false,
			{
				ok = false,
				reason = "invalid_game_type",
				message = "Jenis permainan taman tidak valid.",
			}
	end

	local score = 1
	if activityId == GAME_VOLI_RALLY then
		local validTiming, computedScore = resolveVoliScore(timingQuality)
		if not validTiming then
			return false,
				{
					ok = false,
					reason = "invalid_timing",
					message = "Kualitas waktu harus antara 0 sampai 1.",
				}
		end
		score = computedScore
	end

	local inRange, rangeReason = isWithinPlaygroundProximity(player)
	if not inRange then
		return false,
			{
				ok = false,
				reason = rangeReason,
				message = "Dekati Taman Bermain Dusun Cimpon untuk bermain.",
			}
	end

	if inFlightUsers[userId] then
		return false,
			{
				ok = false,
				reason = "in_flight",
				message = "Aksi taman bermain sebelumnya sedang diproses.",
			}
	end

	inFlightUsers[userId] = true
	local callOk, okStatus, payload = pcall(function(): (boolean, any)
		local now = os.time()
		local record = userRecords[userId]
		local remaining = getCooldownRemaining(record, now)
		if remaining > 0 then
			return false,
				{
					ok = false,
					reason = "cooldown",
					cooldownRemainingSec = remaining,
					state = buildState(record, now),
					message = string.format(
						"Istirahat sebentar, coba lagi dalam %d detik.",
						remaining
					),
				}
		end

		if record == nil then
			record = {
				playCount = 0,
				lastPlayedAt = 0,
				lastGameType = activityId,
				lastScore = 0,
			}
			userRecords[userId] = record
		end

		record.playCount += 1
		record.lastPlayedAt = now
		record.lastGameType = activityId
		record.lastScore = score

		local coinsEarned, xpEarned, clubPointsEarned, badgeAwarded, titleUnlocked =
			grantRewardsAndHooks(userId, activityId)

		local message = if activityId == GAME_VOLI_RALLY
			then string.format(
				"Reli voli selesai! Skor %d/5 (+%d Koin, +%d XP).",
				score,
				coinsEarned,
				xpEarned
			)
			else string.format(
				"Ayunan santai menyegarkan pikiran! (+%d Koin, +%d XP).",
				coinsEarned,
				xpEarned
			)

		return true,
			{
				ok = true,
				gameType = activityId,
				score = score,
				playCount = record.playCount,
				coinsEarned = coinsEarned,
				xpEarned = xpEarned,
				clubPointsEarned = clubPointsEarned,
				relaxBoost = activityId == GAME_AYUNAN_SANTAI,
				badgeAwarded = badgeAwarded,
				titleUnlocked = titleUnlocked,
				state = buildState(record, now),
				message = message,
			}
	end)
	inFlightUsers[userId] = nil

	if not callOk then
		warn(string.format("[PlaygroundService] Error userId=%d: %s", userId, tostring(okStatus)))
		return false,
			{
				ok = false,
				reason = "internal_error",
				message = "Terjadi kesalahan di taman bermain. Coba sebentar lagi.",
			}
	end
	return okStatus, payload
end

function PlaygroundService.stop(): ()
	started = false
	if removingConn ~= nil then
		removingConn:Disconnect()
		removingConn = nil
	end
	table.clear(userRecords)
	table.clear(inFlightUsers)
	table.clear(serviceCache)
	depsRef = {}
end

return PlaygroundService
