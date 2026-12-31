--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

type InviteResult = {
	ok: boolean,
	message: string,
	matchId: string?,
}

type SubmitAnswerResult = {
	ok: boolean,
	message: string,
	correct: boolean?,
	pointsAdded: number?,
	match: Types.DuelMatch?,
}

type PickedQuestion = {
	id: string,
	client: Types.DuelQuestionClient,
	correctIndex: number,
	explanation: string,
}

type InternalMatch = {
	matchId: string,
	status: Types.DuelStatus,
	grade: number,
	subject: string,
	roundIndex: number,
	totalRounds: number,
	players: { Types.DuelPlayerState },
	currentQuestion: Types.DuelQuestionClient?,
	currentCorrectIndex: number?,
	currentExplanation: string?,
	roundEndsAt: number,
	roundStartedClock: number,
	winnerUserId: number?,
	isSuddenDeath: boolean,
	suddenDeathRounds: number,
	inviterUserId: number,
	targetUserId: number,
	usedQuestionIds: { [string]: boolean },
	answeredThisRound: { [number]: boolean },
	timerGen: number,
	rewardsGranted: boolean,
	cleanedUp: boolean,
}

local DEFAULT_GRADE = 4
local DEFAULT_SUBJECT = "matematika"

local validSubjects: { [string]: boolean } = {}
for _, subjectDef in ipairs(Config.SUBJECTS) do
	validSubjects[subjectDef.code] = true
end

local started = false
local activeRemotes: any = nil
local removingConn: RBXScriptConnection? = nil
local matchCounter = 0

local matches: { [string]: InternalMatch } = {}
local activeMatchByUser: { [number]: string } = {}
local inviteCooldowns: { [number]: number } = {}
local loadedDeps: { [string]: any } = {}

local DuelService = {}

local function getDependency(name: string): any?
	local cached = loadedDeps[name]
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
		loadedDeps[name] = loaded
		return loaded
	end

	return nil
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function sanitizeGrade(grade: any): number
	if not isFiniteNumber(grade) then
		return DEFAULT_GRADE
	end
	return math.clamp(math.floor(grade), Config.MIN_GRADE, Config.MAX_GRADE)
end

local function sanitizeSubject(subject: any): string
	if type(subject) == "string" and validSubjects[subject] then
		return subject
	end
	return DEFAULT_SUBJECT
end

local function isValidAnswerIndex(value: any): boolean
	return isFiniteNumber(value) and math.floor(value) == value and value >= 1 and value <= 4
end

local function generateMatchId(): string
	matchCounter += 1
	local ok, guid = pcall(function()
		return HttpService:GenerateGUID(false)
	end)
	if ok and type(guid) == "string" and guid ~= "" then
		return string.format("duel_%d_%s", matchCounter, string.sub(guid, 1, 8))
	end
	return string.format("duel_%d_%d", matchCounter, os.time())
end

local function cloneClientQuestion(q: Types.DuelQuestionClient?): Types.DuelQuestionClient?
	if q == nil then
		return nil
	end
	local optionsCopy: { string } = {}
	for i, opt in ipairs(q.options) do
		optionsCopy[i] = opt
	end
	return {
		index = q.index,
		prompt = q.prompt,
		options = optionsCopy,
		topic = q.topic,
		grade = q.grade,
		subject = q.subject,
		difficulty = q.difficulty,
		timeLimitSeconds = q.timeLimitSeconds,
	}
end

local function toClientMatch(match: InternalMatch): Types.DuelMatch
	local playersCopy: { Types.DuelPlayerState } = {}
	for i, p in ipairs(match.players) do
		playersCopy[i] = {
			userId = p.userId,
			displayName = p.displayName,
			score = p.score,
			answeredCount = p.answeredCount,
			streak = p.streak,
			connected = p.connected,
		}
	end

	return {
		matchId = match.matchId,
		status = match.status,
		grade = match.grade,
		subject = match.subject,
		roundIndex = match.roundIndex,
		totalRounds = match.totalRounds,
		players = playersCopy,
		currentQuestion = cloneClientQuestion(match.currentQuestion),
		roundEndsAt = match.roundEndsAt,
		winnerUserId = match.winnerUserId,
		isSuddenDeath = match.isSuddenDeath,
	}
end

local function getDisplayName(player: Player): string
	if player.DisplayName ~= "" then
		return player.DisplayName
	end
	return player.Name
end

local function findPlayerState(match: InternalMatch, userId: number): Types.DuelPlayerState?
	for _, p in ipairs(match.players) do
		if p.userId == userId then
			return p
		end
	end
	return nil
end

local function getOpponentState(match: InternalMatch, userId: number): Types.DuelPlayerState?
	for _, p in ipairs(match.players) do
		if p.userId ~= userId then
			return p
		end
	end
	return nil
end

local function broadcastMatchState(match: InternalMatch, payloadOverride: Types.DuelMatch?): ()
	if activeRemotes == nil then
		return
	end
	local remote = activeRemotes.DuelStateChanged
	if remote == nil then
		return
	end

	local payload = payloadOverride or toClientMatch(match)
	for _, pState in ipairs(match.players) do
		if pState.connected then
			local player = Players:GetPlayerByUserId(pState.userId)
			if player ~= nil then
				pcall(function()
					remote:FireClient(player, payload)
				end)
			end
		end
	end
end

local function cleanupMatch(match: InternalMatch): ()
	if match.cleanedUp then
		return
	end
	match.cleanedUp = true
	match.timerGen += 1
	match.currentQuestion = nil
	match.currentCorrectIndex = nil
	match.currentExplanation = nil

	for _, pState in ipairs(match.players) do
		if activeMatchByUser[pState.userId] == match.matchId then
			activeMatchByUser[pState.userId] = nil
		end
	end

	if matches[match.matchId] == match then
		matches[match.matchId] = nil
	end
end

local function grantMatchRewards(
	match: InternalMatch,
	winnerUserId: number?,
	forfeitUserId: number?
): ()
	if match.rewardsGranted then
		return
	end
	match.rewardsGranted = true

	local economy = getDependency("EconomyService")
	local progression = getDependency("ProgressionService")
	local persistence = getDependency("DataPersistenceService")
	local report = getDependency("ReportService")
	local matchmaking = getDependency("DuelMatchmakingService")

	local duelCfg = Config.DUEL_CONFIG
	local xpCfg = Config.XP_LEVEL_CONFIG
	local isDraw = winnerUserId == nil
	local winnerProfileSaved = false

	for _, pState in ipairs(match.players) do
		local userId = pState.userId
		local isWinner = not isDraw and userId == winnerUserId
		local isForfeiter = forfeitUserId ~= nil and userId == forfeitUserId

		local currentStreak = 0
		local profileSaved = true
		if persistence ~= nil and type(persistence.updateProfileV2) == "function" then
			local callOk, savedOk, updated = pcall(function()
				return persistence.updateProfileV2(
					userId,
					function(profile: Types.ProfileV2): Types.ProfileV2
						if isWinner then
							profile.duelWins += 1
							profile.duelStreak += 1
						elseif not isDraw then
							profile.duelLosses += 1
							profile.duelStreak = 0
						end
						currentStreak = profile.duelStreak
						profile.updatedAt = os.time()
						return profile
					end
				)
			end)
			profileSaved = callOk and savedOk == true
			if profileSaved then
				if type(updated) == "table" and isFiniteNumber(updated.duelStreak) then
					currentStreak = updated.duelStreak
				end
			else
				warn(
					string.format(
						"[DuelService] Gagal simpan profil duel userId=%d: %s",
						userId,
						tostring(savedOk)
					)
				)
			end
		end

		if profileSaved and not isForfeiter then
			local coins = if isWinner then duelCfg.winCoins else duelCfg.loseCoins
			local stars = if isWinner then duelCfg.winStars else 0
			local xp = if isWinner then xpCfg.duelWinXp else xpCfg.duelLoseXp

			if economy ~= nil and type(economy.awardActivity) == "function" then
				pcall(function()
					economy.awardActivity(userId, "duel_" .. match.matchId, coins, stars, 0)
				end)
			end

			if progression ~= nil and type(progression.addXp) == "function" then
				pcall(function()
					progression.addXp(userId, xp, if isWinner then "duel_win" else "duel_lose")
				end)
			end
		end

		if profileSaved and isWinner then
			winnerProfileSaved = true
		end
		if profileSaved and not isDraw and report ~= nil then
			if type(report.recordDuelOutcome) == "function" then
				pcall(function()
					report.recordDuelOutcome(userId, isWinner, currentStreak)
				end)
			end
		end
	end

	if not isDraw and winnerUserId ~= nil and winnerProfileSaved then
		local quest = getDependency("QuestService")
		if quest ~= nil and type(quest.recordEvent) == "function" then
			pcall(quest.recordEvent, winnerUserId, "duel_win", "duel", 1)
		end
	end

	local p1 = match.players[1]
	local p2 = match.players[2]
	if
		p1 ~= nil
		and p2 ~= nil
		and matchmaking ~= nil
		and type(matchmaking.recordMatchFinished) == "function"
	then
		pcall(function()
			matchmaking.recordMatchFinished(
				winnerUserId,
				p1.userId,
				p1.score,
				p2.userId,
				p2.score
			)
		end)
	end
end

local function cancelInviteMatch(match: InternalMatch): Types.DuelMatch
	match.status = "finished"
	match.winnerUserId = nil
	match.roundEndsAt = os.time()
	match.currentQuestion = nil
	match.currentCorrectIndex = nil
	match.currentExplanation = nil
	local finalPayload = toClientMatch(match)
	broadcastMatchState(match, finalPayload)
	cleanupMatch(match)
	return finalPayload
end

local function finishMatch(
	match: InternalMatch,
	winnerUserId: number?,
	forfeitUserId: number?
): Types.DuelMatch
	if match.status == "finished" then
		return toClientMatch(match)
	end

	match.timerGen += 1
	match.status = "finished"
	match.winnerUserId = winnerUserId
	match.roundEndsAt = os.time()
	match.currentQuestion = nil
	match.currentCorrectIndex = nil
	match.currentExplanation = nil

	local finalPayload = toClientMatch(match)
	broadcastMatchState(match, finalPayload)
	cleanupMatch(match)
	grantMatchRewards(match, winnerUserId, forfeitUserId)
	return finalPayload
end

local function scheduleTimer(match: InternalMatch, delaySeconds: number, fn: () -> ()): ()
	match.timerGen += 1
	local expectedGen = match.timerGen
	local matchId = match.matchId
	task.delay(delaySeconds, function()
		local current = matches[matchId]
		if current == nil or current.cleanedUp or current.timerGen ~= expectedGen then
			return
		end
		fn()
	end)
end

local advanceAfterRound: (match: InternalMatch) -> Types.DuelMatch

local function beginRound(match: InternalMatch, isSuddenDeath: boolean): Types.DuelMatch
	local provider = getDependency("DuelQuestionProvider")
	if provider == nil or type(provider.pickRoundQuestion) ~= "function" then
		warn("[DuelService] DuelQuestionProvider tidak tersedia; membatalkan duel.")
		return cancelInviteMatch(match)
	end

	local roundSeconds = Config.DUEL_CONFIG.roundSeconds
	local nextIndex = match.roundIndex + 1

	local ok, pickedAny = pcall(function()
		return provider.pickRoundQuestion(
			match.grade,
			match.subject,
			match.usedQuestionIds,
			nextIndex,
			roundSeconds
		)
	end)

	local picked = if ok then (pickedAny :: PickedQuestion?) else nil
	if picked == nil or type(picked) ~= "table" or picked.client == nil then
		warn("[DuelService] Gagal memilih soal duel; menyelesaikan pertandingan.")
		local p1 = match.players[1]
		local p2 = match.players[2]
		local leaderId: number? = nil
		if p1 ~= nil and p2 ~= nil then
			if p1.score > p2.score then
				leaderId = p1.userId
			elseif p2.score > p1.score then
				leaderId = p2.userId
			end
		end
		return finishMatch(match, leaderId, nil)
	end

	match.usedQuestionIds[picked.id] = true
	match.answeredThisRound = {}
	match.roundIndex = nextIndex
	match.isSuddenDeath = isSuddenDeath
	match.status = if isSuddenDeath then "sudden_death" else "playing"
	match.currentQuestion = cloneClientQuestion(picked.client)
	match.currentCorrectIndex = picked.correctIndex
	match.currentExplanation = picked.explanation
	match.roundStartedClock = os.clock()
	match.roundEndsAt = os.time() + roundSeconds

	local payload = toClientMatch(match)
	broadcastMatchState(match, payload)

	scheduleTimer(match, roundSeconds, function()
		if match.status == "playing" or match.status == "sudden_death" then
			advanceAfterRound(match)
		end
	end)

	return payload
end

advanceAfterRound = function(match: InternalMatch): Types.DuelMatch
	if match.status ~= "playing" and match.status ~= "sudden_death" then
		return toClientMatch(match)
	end

	if not match.isSuddenDeath and match.roundIndex < match.totalRounds then
		return beginRound(match, false)
	end

	local p1 = match.players[1]
	local p2 = match.players[2]
	if p1 == nil or p2 == nil then
		return finishMatch(match, nil, nil)
	end

	if p1.score > p2.score then
		return finishMatch(match, p1.userId, nil)
	elseif p2.score > p1.score then
		return finishMatch(match, p2.userId, nil)
	end

	if match.suddenDeathRounds < Config.DUEL_CONFIG.suddenDeathMaxRounds then
		match.suddenDeathRounds += 1
		return beginRound(match, true)
	end

	return finishMatch(match, nil, nil)
end

local function createInternalMatch(
	playerA: Player,
	playerB: Player,
	grade: number,
	subject: string,
	initialStatus: Types.DuelStatus
): InternalMatch
	local matchId = generateMatchId()
	local match: InternalMatch = {
		matchId = matchId,
		status = initialStatus,
		grade = sanitizeGrade(grade),
		subject = sanitizeSubject(subject),
		roundIndex = 0,
		totalRounds = Config.DUEL_CONFIG.totalRounds,
		players = {
			{
				userId = playerA.UserId,
				displayName = getDisplayName(playerA),
				score = 0,
				answeredCount = 0,
				streak = 0,
				connected = true,
			},
			{
				userId = playerB.UserId,
				displayName = getDisplayName(playerB),
				score = 0,
				answeredCount = 0,
				streak = 0,
				connected = true,
			},
		},
		currentQuestion = nil,
		currentCorrectIndex = nil,
		currentExplanation = nil,
		roundEndsAt = os.time(),
		roundStartedClock = os.clock(),
		winnerUserId = nil,
		isSuddenDeath = false,
		suddenDeathRounds = 0,
		inviterUserId = playerA.UserId,
		targetUserId = playerB.UserId,
		usedQuestionIds = {},
		answeredThisRound = {},
		timerGen = 0,
		rewardsGranted = false,
		cleanedUp = false,
	}

	matches[matchId] = match
	activeMatchByUser[playerA.UserId] = matchId
	activeMatchByUser[playerB.UserId] = matchId
	return match
end

local function enterCountdown(match: InternalMatch): ()
	local countdownSeconds = Config.DUEL_CONFIG.countdownSeconds
	match.status = "countdown"
	match.roundEndsAt = os.time() + countdownSeconds
	match.currentQuestion = nil
	match.currentCorrectIndex = nil
	match.currentExplanation = nil

	broadcastMatchState(match, nil)

	scheduleTimer(match, countdownSeconds, function()
		if match.status == "countdown" then
			beginRound(match, false)
		end
	end)
end

local function bothConnectedPlayersAnswered(match: InternalMatch): boolean
	for _, pState in ipairs(match.players) do
		if pState.connected and not match.answeredThisRound[pState.userId] then
			return false
		end
	end
	return true
end

function DuelService.isPlayerBusy(userId: number): boolean
	if not isFiniteNumber(userId) then
		return false
	end
	local matchId = activeMatchByUser[math.floor(userId)]
	if matchId == nil then
		return false
	end
	local match = matches[matchId]
	if match == nil or match.cleanedUp or match.status == "finished" or match.status == "idle" then
		return false
	end
	return true
end

function DuelService.getPlayerMatch(userId: number): Types.DuelMatch?
	if not isFiniteNumber(userId) then
		return nil
	end
	local matchId = activeMatchByUser[math.floor(userId)]
	if matchId == nil then
		return nil
	end
	local match = matches[matchId]
	if match == nil or match.cleanedUp then
		return nil
	end
	return toClientMatch(match)
end

function DuelService.createInvite(
	inviter: Player,
	targetUserId: number,
	grade: number?,
	subject: string?
): InviteResult
	if typeof(inviter) ~= "Instance" or not inviter:IsA("Player") then
		return { ok = false, message = "Pengirim undangan tidak valid." }
	end
	if not isFiniteNumber(targetUserId) then
		return { ok = false, message = "Target pemain tidak valid." }
	end

	local inviterId = inviter.UserId
	local targetId = math.floor(targetUserId)
	if inviterId == targetId then
		return { ok = false, message = "Tidak dapat menantang diri sendiri." }
	end

	local nowClock = os.clock()
	local cooldownUntil = inviteCooldowns[inviterId] or 0
	if nowClock < cooldownUntil then
		local remaining = math.ceil(cooldownUntil - nowClock)
		return {
			ok = false,
			message = string.format("Tunggu %d detik sebelum mengundang lagi.", remaining),
		}
	end

	if DuelService.isPlayerBusy(inviterId) then
		return { ok = false, message = "Kamu sedang berada dalam duel atau undangan aktif." }
	end

	local target = Players:GetPlayerByUserId(targetId)
	if target == nil then
		return { ok = false, message = "Pemain tujuan tidak ditemukan di server ini." }
	end

	if DuelService.isPlayerBusy(targetId) then
		return { ok = false, message = "Pemain tujuan sedang sibuk dalam duel lain." }
	end

	inviteCooldowns[inviterId] = nowClock + Config.DUEL_CONFIG.inviteCooldownSeconds

	local safeGrade = sanitizeGrade(grade)
	local safeSubject = sanitizeSubject(subject)
	local match = createInternalMatch(inviter, target, safeGrade, safeSubject, "invited")
	local timeoutSeconds = Config.DUEL_CONFIG.inviteTimeoutSeconds
	match.roundEndsAt = os.time() + timeoutSeconds

	broadcastMatchState(match, nil)

	scheduleTimer(match, timeoutSeconds, function()
		if match.status == "invited" then
			cancelInviteMatch(match)
		end
	end)

	return {
		ok = true,
		message = "Undangan duel berhasil dikirim!",
		matchId = match.matchId,
	}
end

function DuelService.respondInvite(player: Player, matchId: string, accept: boolean): InviteResult
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return { ok = false, message = "Pemain tidak valid." }
	end
	if type(matchId) ~= "string" or matchId == "" then
		return { ok = false, message = "ID duel tidak valid." }
	end

	local match = matches[matchId]
	if match == nil or match.cleanedUp or match.status ~= "invited" then
		return { ok = false, message = "Undangan duel sudah tidak berlaku atau kedaluwarsa." }
	end

	if match.targetUserId ~= player.UserId then
		return { ok = false, message = "Hanya pemain yang diundang yang dapat merespons." }
	end

	if not accept then
		cancelInviteMatch(match)
		return { ok = true, message = "Undangan duel ditolak.", matchId = matchId }
	end

	local inviter = Players:GetPlayerByUserId(match.inviterUserId)
	if inviter == nil then
		cancelInviteMatch(match)
		return { ok = false, message = "Penantang sudah keluar dari server." }
	end

	enterCountdown(match)
	return { ok = true, message = "Duel dimulai! Bersiaplah.", matchId = matchId }
end

function DuelService.startMatch(
	playerA: Player,
	playerB: Player,
	grade: number,
	subject: string
): (boolean, string, string?)
	if
		typeof(playerA) ~= "Instance"
		or not playerA:IsA("Player")
		or typeof(playerB) ~= "Instance"
		or not playerB:IsA("Player")
	then
		return false, "Data pemain duel tidak valid.", nil
	end

	if playerA.UserId == playerB.UserId then
		return false, "Tidak dapat memulai duel dengan pemain yang sama.", nil
	end

	if DuelService.isPlayerBusy(playerA.UserId) or DuelService.isPlayerBusy(playerB.UserId) then
		return false, "Salah satu pemain sedang berada dalam duel aktif.", nil
	end

	local match = createInternalMatch(playerA, playerB, grade, subject, "countdown")
	enterCountdown(match)
	return true, "Duel dimulai!", match.matchId
end

function DuelService.submitAnswer(
	player: Player,
	matchId: string,
	roundIndex: number,
	answerIndex: number
): SubmitAnswerResult
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return { ok = false, message = "Pemain tidak valid." }
	end
	if type(matchId) ~= "string" or matchId == "" then
		return { ok = false, message = "ID duel tidak valid." }
	end

	local match = matches[matchId]
	if match == nil or match.cleanedUp then
		return { ok = false, message = "Duel tidak ditemukan atau sudah berakhir." }
	end

	if match.status ~= "playing" and match.status ~= "sudden_death" then
		return { ok = false, message = "Duel sedang tidak menerima jawaban saat ini." }
	end

	local pState = findPlayerState(match, player.UserId)
	if pState == nil then
		return { ok = false, message = "Kamu bukan peserta duel ini." }
	end

	if not isFiniteNumber(roundIndex) or math.floor(roundIndex) ~= match.roundIndex then
		return { ok = false, message = "Ronde soal sudah berpindah." }
	end

	if match.answeredThisRound[player.UserId] then
		return { ok = false, message = "Kamu sudah menjawab ronde ini." }
	end

	if not isValidAnswerIndex(answerIndex) then
		return { ok = false, message = "Pilihan jawaban tidak valid." }
	end

	local correctIndex = match.currentCorrectIndex
	local question = match.currentQuestion
	if correctIndex == nil or question == nil then
		return { ok = false, message = "Soal ronde ini belum siap." }
	end

	local timeLimitSeconds = question.timeLimitSeconds
	local elapsedSeconds = math.clamp(os.clock() - match.roundStartedClock, 0, timeLimitSeconds)

	local isCorrect = false
	local pointsAdded = 0
	local provider = getDependency("DuelQuestionProvider")
	if provider ~= nil and type(provider.scoreAnswer) == "function" then
		local ok, resCorrect, resPoints = pcall(function()
			return provider.scoreAnswer(correctIndex, answerIndex, elapsedSeconds, timeLimitSeconds)
		end)
		if ok then
			isCorrect = resCorrect == true
			pointsAdded = if isFiniteNumber(resPoints)
				then math.max(0, math.floor(resPoints))
				else 0
		else
			isCorrect = answerIndex == correctIndex
			pointsAdded = if isCorrect then 10 else 0
		end
	else
		isCorrect = answerIndex == correctIndex
		pointsAdded = if isCorrect then 10 else 0
	end

	match.answeredThisRound[player.UserId] = true
	pState.answeredCount += 1
	if isCorrect then
		pState.score += pointsAdded
		pState.streak += 1
	else
		pState.streak = 0
	end

	local responseMatch: Types.DuelMatch
	if bothConnectedPlayersAnswered(match) then
		responseMatch = advanceAfterRound(match)
	else
		responseMatch = toClientMatch(match)
		broadcastMatchState(match, responseMatch)
	end

	return {
		ok = true,
		message = if isCorrect then "Jawaban benar!" else "Jawaban kurang tepat.",
		correct = isCorrect,
		pointsAdded = pointsAdded,
		match = responseMatch,
	}
end

function DuelService.leaveOrForfeit(player: Player): ()
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return
	end

	local userId = player.UserId
	local matchId = activeMatchByUser[userId]
	if matchId == nil then
		return
	end

	local match = matches[matchId]
	if match == nil or match.cleanedUp then
		activeMatchByUser[userId] = nil
		return
	end

	local pState = findPlayerState(match, userId)
	if pState ~= nil then
		pState.connected = false
	end

	if match.status == "invited" then
		cancelInviteMatch(match)
		return
	end

	if
		match.status == "countdown"
		or match.status == "playing"
		or match.status == "sudden_death"
	then
		local opponent = getOpponentState(match, userId)
		local winnerUserId = if opponent ~= nil and opponent.connected then opponent.userId else nil
		finishMatch(match, winnerUserId, userId)
		return
	end

	cleanupMatch(match)
end

function DuelService.start(remotes: any?): ()
	if remotes ~= nil then
		activeRemotes = remotes
	end

	if started then
		return
	end
	started = true

	removingConn = Players.PlayerRemoving:Connect(function(player: Player)
		inviteCooldowns[player.UserId] = nil
		DuelService.leaveOrForfeit(player)
	end)
end

return DuelService
