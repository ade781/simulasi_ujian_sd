--!strict

local Players = game:GetService("Players")

export type InviteResult = {
	ok: boolean,
	message: string,
	matchId: string?,
}

export type QueueJoinResult = {
	ok: boolean,
	message: string,
	queued: boolean,
	matched: boolean,
	matchId: string?,
}

export type QueueLeaveResult = {
	ok: boolean,
	message: string,
}

export type RematchResult = {
	ok: boolean,
	message: string,
	matched: boolean,
	matchId: string?,
}

export type DuelResultKind = "win" | "loss" | "draw"

export type DuelHistoryEntry = {
	opponentUserId: number,
	result: DuelResultKind,
	myScore: number,
	opponentScore: number,
	timestamp: number,
}

export type DuelStats = {
	wins: number,
	losses: number,
	streak: number,
	recent: { any },
}

type DuelServiceLike = {
	createInvite: (
		inviter: Player,
		targetUserId: number,
		grade: number?,
		subject: string?
	) -> InviteResult,
	respondInvite: (player: Player, matchId: string, accept: boolean) -> InviteResult,
	startMatch: (
		playerA: Player,
		playerB: Player,
		grade: number,
		subject: string
	) -> (boolean, string, string?),
	isPlayerBusy: (userId: number) -> boolean,
}

type QueueEntry = {
	userId: number,
	grade: number,
	subject: string,
	joinedAt: number,
}

type RematchEntry = {
	requesterUserId: number,
	expiresAt: number,
}

type PlayerStats = {
	wins: number,
	losses: number,
	streak: number,
	recent: { DuelHistoryEntry },
}

local MIN_GRADE = 1
local MAX_GRADE = 6
local DEFAULT_GRADE = 3
local DEFAULT_SUBJECT = "all"
local REMATCH_EXPIRY_SECONDS = 30
local MAX_HISTORY_ENTRIES = 10

local started = false
local removingConn: RBXScriptConnection? = nil
local cachedDuelService: DuelServiceLike? = nil

local queue: { QueueEntry } = {}
local rematchRequests: { [string]: RematchEntry } = {}
local statsByUser: { [number]: PlayerStats } = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function sanitizeUserId(value: any): number?
	if not isFiniteNumber(value) then
		return nil
	end
	return math.floor(value)
end

local function sanitizeGrade(value: any): number
	if not isFiniteNumber(value) then
		return DEFAULT_GRADE
	end
	return math.clamp(math.floor(value), MIN_GRADE, MAX_GRADE)
end

local function sanitizeOptionalGrade(value: any): number?
	if value == nil then
		return nil
	end
	if not isFiniteNumber(value) then
		return nil
	end
	return math.clamp(math.floor(value), MIN_GRADE, MAX_GRADE)
end

local function sanitizeSubject(value: any): string
	if type(value) ~= "string" then
		return DEFAULT_SUBJECT
	end
	local trimmed = string.lower(string.gsub(value, "^%s*(.-)%s*$", "%1"))
	if #trimmed == 0 then
		return DEFAULT_SUBJECT
	end
	return trimmed
end

local function sanitizeOptionalSubject(value: any): string?
	if value == nil then
		return nil
	end
	if type(value) ~= "string" then
		return nil
	end
	local trimmed = string.lower(string.gsub(value, "^%s*(.-)%s*$", "%1"))
	if #trimmed == 0 then
		return nil
	end
	return trimmed
end

local function sanitizeScore(value: any): number
	if not isFiniteNumber(value) then
		return 0
	end
	return math.max(0, math.floor(value))
end

local function getPairKey(userIdA: number, userIdB: number): string
	if userIdA < userIdB then
		return string.format("%d:%d", userIdA, userIdB)
	end
	return string.format("%d:%d", userIdB, userIdA)
end

local function getDuelService(): DuelServiceLike?
	if cachedDuelService ~= nil then
		return cachedDuelService
	end

	local parent = script.Parent
	if parent == nil then
		return nil
	end

	local moduleInst = parent:FindFirstChild("DuelService")
	if moduleInst == nil or not moduleInst:IsA("ModuleScript") then
		return nil
	end

	local ok, loaded = pcall(require, moduleInst)
	if
		ok
		and type(loaded) == "table"
		and type((loaded :: any).createInvite) == "function"
		and type((loaded :: any).respondInvite) == "function"
		and type((loaded :: any).startMatch) == "function"
		and type((loaded :: any).isPlayerBusy) == "function"
	then
		cachedDuelService = loaded :: DuelServiceLike
		return cachedDuelService
	end

	return nil
end

local function subjectsCompatible(subjectA: string, subjectB: string): boolean
	return subjectA == DEFAULT_SUBJECT or subjectB == DEFAULT_SUBJECT or subjectA == subjectB
end

local function resolveMatchedSubject(subjectA: string, subjectB: string): string
	if subjectA == DEFAULT_SUBJECT then
		return subjectB
	end
	return subjectA
end

local function findQueueIndex(userId: number): number?
	for index, entry in queue do
		if entry.userId == userId then
			return index
		end
	end
	return nil
end

local function removeFromQueue(userId: number): boolean
	local index = findQueueIndex(userId)
	if index == nil then
		return false
	end
	table.remove(queue, index)
	return true
end

local function pruneQueue(duelService: DuelServiceLike): ()
	for index = #queue, 1, -1 do
		local entry = queue[index]
		local player = Players:GetPlayerByUserId(entry.userId)
		if player == nil or duelService.isPlayerBusy(entry.userId) then
			table.remove(queue, index)
		end
	end
end

local function findBestOpponent(
	userId: number,
	grade: number,
	subject: string
): (number?, Player?)
	local nearIndex: number? = nil
	local nearPlayer: Player? = nil

	for index, entry in queue do
		if entry.userId ~= userId and subjectsCompatible(entry.subject, subject) then
			local opponent = Players:GetPlayerByUserId(entry.userId)
			if opponent ~= nil then
				if entry.grade == grade then
					return index, opponent
				end
				if nearIndex == nil and math.abs(entry.grade - grade) == 1 then
					nearIndex = index
					nearPlayer = opponent
				end
			end
		end
	end

	return nearIndex, nearPlayer
end

local function pruneExpiredRematches(now: number): ()
	for key, entry in rematchRequests do
		if entry.expiresAt <= now then
			rematchRequests[key] = nil
		end
	end
end

local function clearPlayerRematches(userId: number): ()
	local prefix = tostring(userId) .. ":"
	local suffix = ":" .. tostring(userId)
	for key in rematchRequests do
		if string.sub(key, 1, #prefix) == prefix or string.sub(key, -#suffix) == suffix then
			rematchRequests[key] = nil
		end
	end
end

local function getOrCreateStats(userId: number): PlayerStats
	local stats = statsByUser[userId]
	if stats == nil then
		stats = {
			wins = 0,
			losses = 0,
			streak = 0,
			recent = {},
		}
		statsByUser[userId] = stats
	end
	return stats
end

local function appendResult(
	userId: number,
	opponentUserId: number,
	result: DuelResultKind,
	myScore: number,
	opponentScore: number,
	timestamp: number
): ()
	local stats = getOrCreateStats(userId)
	if result == "win" then
		stats.wins += 1
		stats.streak += 1
	elseif result == "loss" then
		stats.losses += 1
		stats.streak = 0
	end

	table.insert(stats.recent, {
		opponentUserId = opponentUserId,
		result = result,
		myScore = myScore,
		opponentScore = opponentScore,
		timestamp = timestamp,
	})

	while #stats.recent > MAX_HISTORY_ENTRIES do
		table.remove(stats.recent, 1)
	end
end

local function onPlayerRemoving(player: Player): ()
	local userId = player.UserId
	removeFromQueue(userId)
	clearPlayerRematches(userId)
	statsByUser[userId] = nil
end

local DuelMatchmakingService = {}

function DuelMatchmakingService.start(): ()
	if started then
		return
	end
	started = true

	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(onPlayerRemoving)
	end
end

function DuelMatchmakingService.invitePlayer(
	inviter: Player,
	targetUserId: number,
	grade: number?,
	subject: string?
): InviteResult
	local cleanTargetId = sanitizeUserId(targetUserId)
	if cleanTargetId == nil then
		return {
			ok = false,
			message = "Target pemain tidak valid.",
		}
	end

	if cleanTargetId == inviter.UserId then
		return {
			ok = false,
			message = "Tidak bisa menantang diri sendiri.",
		}
	end

	local targetPlayer = Players:GetPlayerByUserId(cleanTargetId)
	if targetPlayer == nil then
		return {
			ok = false,
			message = "Pemain target tidak berada di server ini.",
		}
	end

	local duelService = getDuelService()
	if duelService == nil then
		return {
			ok = false,
			message = "Layanan duel belum tersedia.",
		}
	end

	local cleanGrade = sanitizeOptionalGrade(grade)
	local cleanSubject = sanitizeOptionalSubject(subject)
	return duelService.createInvite(inviter, cleanTargetId, cleanGrade, cleanSubject)
end

function DuelMatchmakingService.respondInvite(
	player: Player,
	matchId: string,
	accept: boolean
): InviteResult
	if type(matchId) ~= "string" then
		return {
			ok = false,
			message = "ID undangan duel tidak valid.",
		}
	end

	local cleanMatchId = string.gsub(matchId, "^%s*(.-)%s*$", "%1")
	if #cleanMatchId == 0 then
		return {
			ok = false,
			message = "ID undangan duel tidak valid.",
		}
	end

	if type(accept) ~= "boolean" then
		return {
			ok = false,
			message = "Respon undangan tidak valid.",
		}
	end

	local duelService = getDuelService()
	if duelService == nil then
		return {
			ok = false,
			message = "Layanan duel belum tersedia.",
		}
	end

	return duelService.respondInvite(player, cleanMatchId, accept)
end

function DuelMatchmakingService.joinQueue(
	player: Player,
	grade: number?,
	subject: string?
): QueueJoinResult
	local duelService = getDuelService()
	if duelService == nil then
		return {
			ok = false,
			message = "Layanan duel belum tersedia.",
			queued = false,
			matched = false,
		}
	end

	local userId = player.UserId
	if duelService.isPlayerBusy(userId) then
		return {
			ok = false,
			message = "Kamu sedang berada dalam duel.",
			queued = false,
			matched = false,
		}
	end

	if findQueueIndex(userId) ~= nil then
		return {
			ok = false,
			message = "Kamu sudah berada dalam antrean duel.",
			queued = true,
			matched = false,
		}
	end

	local cleanGrade = sanitizeGrade(grade)
	local cleanSubject = sanitizeSubject(subject)

	pruneQueue(duelService)

	local opponentIndex, opponentPlayer = findBestOpponent(userId, cleanGrade, cleanSubject)
	if opponentIndex ~= nil and opponentPlayer ~= nil then
		local opponentEntry = table.remove(queue, opponentIndex)
		removeFromQueue(userId)
		if opponentEntry ~= nil then
			local matchedGrade = math.min(opponentEntry.grade, cleanGrade)
			local matchedSubject = resolveMatchedSubject(opponentEntry.subject, cleanSubject)
			local ok, message, matchId =
				duelService.startMatch(opponentPlayer, player, matchedGrade, matchedSubject)
			return {
				ok = ok,
				message = message,
				queued = false,
				matched = ok,
				matchId = matchId,
			}
		end
	end

	table.insert(queue, {
		userId = userId,
		grade = cleanGrade,
		subject = cleanSubject,
		joinedAt = os.clock(),
	})

	return {
		ok = true,
		message = "Masuk antrean duel. Mencari lawan...",
		queued = true,
		matched = false,
	}
end

function DuelMatchmakingService.leaveQueue(player: Player): QueueLeaveResult
	if removeFromQueue(player.UserId) then
		return {
			ok = true,
			message = "Keluar dari antrean duel.",
		}
	end

	return {
		ok = false,
		message = "Kamu tidak sedang dalam antrean duel.",
	}
end

function DuelMatchmakingService.requestRematch(
	player: Player,
	opponentUserId: number
): RematchResult
	local cleanOpponentId = sanitizeUserId(opponentUserId)
	if cleanOpponentId == nil then
		return {
			ok = false,
			message = "Target rematch tidak valid.",
			matched = false,
		}
	end

	local userId = player.UserId
	if cleanOpponentId == userId then
		return {
			ok = false,
			message = "Tidak bisa meminta rematch ke diri sendiri.",
			matched = false,
		}
	end

	local opponent = Players:GetPlayerByUserId(cleanOpponentId)
	if opponent == nil then
		return {
			ok = false,
			message = "Lawan sudah tidak berada di server ini.",
			matched = false,
		}
	end

	local duelService = getDuelService()
	if duelService == nil then
		return {
			ok = false,
			message = "Layanan duel belum tersedia.",
			matched = false,
		}
	end

	if duelService.isPlayerBusy(userId) or duelService.isPlayerBusy(cleanOpponentId) then
		return {
			ok = false,
			message = "Salah satu pemain sedang berada dalam duel.",
			matched = false,
		}
	end

	local now = os.clock()
	pruneExpiredRematches(now)

	local key = getPairKey(userId, cleanOpponentId)
	local existing = rematchRequests[key]
	if existing ~= nil and existing.requesterUserId == cleanOpponentId then
		rematchRequests[key] = nil
		removeFromQueue(userId)
		removeFromQueue(cleanOpponentId)
		local ok, message, matchId =
			duelService.startMatch(opponent, player, DEFAULT_GRADE, DEFAULT_SUBJECT)
		return {
			ok = ok,
			message = message,
			matched = ok,
			matchId = matchId,
		}
	end

	rematchRequests[key] = {
		requesterUserId = userId,
		expiresAt = now + REMATCH_EXPIRY_SECONDS,
	}

	return {
		ok = true,
		message = "Permintaan rematch dikirim. Menunggu persetujuan lawan.",
		matched = false,
	}
end

function DuelMatchmakingService.recordMatchFinished(
	winnerUserId: number?,
	p1UserId: number,
	p1Score: number,
	p2UserId: number,
	p2Score: number
): ()
	local cleanP1Id = sanitizeUserId(p1UserId)
	local cleanP2Id = sanitizeUserId(p2UserId)
	if cleanP1Id == nil or cleanP2Id == nil or cleanP1Id == cleanP2Id then
		return
	end

	local cleanP1Score = sanitizeScore(p1Score)
	local cleanP2Score = sanitizeScore(p2Score)
	local cleanWinnerId = sanitizeUserId(winnerUserId)
	local timestamp = os.time()

	local p1Result: DuelResultKind = "draw"
	local p2Result: DuelResultKind = "draw"
	if cleanWinnerId == cleanP1Id then
		p1Result = "win"
		p2Result = "loss"
	elseif cleanWinnerId == cleanP2Id then
		p1Result = "loss"
		p2Result = "win"
	end

	appendResult(cleanP1Id, cleanP2Id, p1Result, cleanP1Score, cleanP2Score, timestamp)
	appendResult(cleanP2Id, cleanP1Id, p2Result, cleanP2Score, cleanP1Score, timestamp)
end

function DuelMatchmakingService.getStats(userId: number): DuelStats
	local cleanUserId = sanitizeUserId(userId)
	if cleanUserId == nil then
		return {
			wins = 0,
			losses = 0,
			streak = 0,
			recent = {},
		}
	end

	local stats = statsByUser[cleanUserId]
	if stats == nil then
		return {
			wins = 0,
			losses = 0,
			streak = 0,
			recent = {},
		}
	end

	local recentCopy: { any } = table.create(#stats.recent)
	for index, entry in stats.recent do
		recentCopy[index] = {
			opponentUserId = entry.opponentUserId,
			result = entry.result,
			myScore = entry.myScore,
			opponentScore = entry.opponentScore,
			timestamp = entry.timestamp,
		}
	end

	return {
		wins = stats.wins,
		losses = stats.losses,
		streak = stats.streak,
		recent = recentCopy,
	}
end

return DuelMatchmakingService
