--!strict

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type LastChampion = {
	displayName: string,
	score: number,
	grade: number,
	finishedAt: number,
}

type ActionResult = {
	ok: boolean,
	message: string,
	state: Types.TournamentState,
}

type SubmitAnswerResult = {
	ok: boolean,
	message: string,
	correct: boolean?,
	pointsAdded: number?,
	state: Types.TournamentState,
}

type PickedQuestion = {
	id: string,
	client: Types.DuelQuestionClient,
	correctIndex: number,
	explanation: string,
}

type Participant = {
	userId: number,
	displayName: string,
	score: number,
	correctCount: number,
	answeredCount: number,
	connected: boolean,
}

local DEFAULT_GRADE = 4
local DEFAULT_SUBJECT = "matematika"
local COUNTDOWN_SECONDS = 3
local CHAMPION_TROPHY_ID = "trophy_tournament_champ"
local MIN_ANSWER_INDEX = 1
local MAX_ANSWER_INDEX = 4

local validSubjects: { [string]: boolean } = {}
for _, subjectDef in ipairs(Config.SUBJECTS) do
	validSubjects[subjectDef.code] = true
end

local started = false
local activeRemotes: any = nil
local removingConn: RBXScriptConnection? = nil
local tournamentCounter = 0
local loadedDeps: { [string]: any } = {}

local tournamentId = ""
local status: Types.TournamentStatus = "idle"
local currentGrade = DEFAULT_GRADE
local currentSubject = DEFAULT_SUBJECT
local roundIndex = 0
local totalRounds = Config.TOURNAMENT_CONFIG.totalRounds
local roundEndsAt = 0
local nextStartAt = 0
local roundStartedClock = 0

local currentQuestion: Types.DuelQuestionClient? = nil
local currentCorrectIndex: number? = nil

local participants: { [number]: Participant } = {}
local usedQuestionIds: { [string]: boolean } = {}
local answeredThisRound: { [number]: boolean } = {}
local timerGen = 0
local rewardsGranted = false
local lastChampion: LastChampion? = nil

local TournamentService = {}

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
	return isFiniteNumber(value)
		and math.floor(value) == value
		and value >= MIN_ANSWER_INDEX
		and value <= MAX_ANSWER_INDEX
end

local function getDisplayName(player: Player): string
	if player.DisplayName ~= "" then
		return player.DisplayName
	end
	return player.Name
end

local function generateTournamentId(): string
	tournamentCounter += 1
	local ok, guid = pcall(function()
		return HttpService:GenerateGUID(false)
	end)
	if ok and type(guid) == "string" and guid ~= "" then
		return string.format("tour_%d_%s", tournamentCounter, string.sub(guid, 1, 8))
	end
	return string.format("tour_%d_%d", tournamentCounter, os.time())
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

local function getParticipantCount(): number
	local count = 0
	for _ in pairs(participants) do
		count += 1
	end
	return count
end

local function getConnectedCount(): number
	local count = 0
	for _, p in pairs(participants) do
		if p.connected then
			count += 1
		end
	end
	return count
end

local function buildStandings(): { Types.TournamentStanding }
	local list: { Types.TournamentStanding } = {}
	for _, p in pairs(participants) do
		table.insert(list, {
			userId = p.userId,
			displayName = p.displayName,
			score = p.score,
			correctCount = p.correctCount,
			rank = 0,
		})
	end

	table.sort(list, function(a: Types.TournamentStanding, b: Types.TournamentStanding): boolean
		if a.score ~= b.score then
			return a.score > b.score
		end
		if a.correctCount ~= b.correctCount then
			return a.correctCount > b.correctCount
		end
		return string.lower(a.displayName) < string.lower(b.displayName)
	end)

	for i, entry in ipairs(list) do
		entry.rank = i
	end
	return list
end

local function toClientState(): Types.TournamentState
	return {
		tournamentId = tournamentId,
		status = status,
		grade = currentGrade,
		subject = currentSubject,
		roundIndex = roundIndex,
		totalRounds = totalRounds,
		standings = buildStandings(),
		participantCount = getParticipantCount(),
		currentQuestion = cloneClientQuestion(currentQuestion),
		roundEndsAt = roundEndsAt,
		nextStartAt = nextStartAt,
	}
end

local function broadcastState(payloadOverride: Types.TournamentState?): ()
	if activeRemotes == nil then
		return
	end
	local remote = activeRemotes.TournamentStateChanged
	if remote == nil then
		return
	end
	local payload = payloadOverride or toClientState()
	pcall(function()
		remote:FireAllClients(payload)
	end)
end

local function scheduleTimer(delaySeconds: number, fn: () -> ()): ()
	timerGen += 1
	local expectedGen = timerGen
	local expectedId = tournamentId
	task.delay(math.max(0, delaySeconds), function()
		if timerGen ~= expectedGen or tournamentId ~= expectedId then
			return
		end
		fn()
	end)
end

local function clearRoundQuestion(): ()
	currentQuestion = nil
	currentCorrectIndex = nil
end

local function resetToIdle(): Types.TournamentState
	timerGen += 1
	status = "idle"
	roundIndex = 0
	roundEndsAt = 0
	nextStartAt = 0
	participants = {}
	usedQuestionIds = {}
	answeredThisRound = {}
	clearRoundQuestion()
	local state = toClientState()
	broadcastState(state)
	return state
end

local function updateTournamentBoard(standings: { Types.TournamentStanding }): ()
	pcall(function()
		local board = Workspace:FindFirstChild("TournamentBoard", true)
		if board == nil then
			return
		end

		local champLabel = board:FindFirstChild("ChampionLabel", true)
		if champLabel ~= nil and champLabel:IsA("TextLabel") and lastChampion ~= nil then
			champLabel.Text = string.format(
				"Juara: %s (%d poin)",
				lastChampion.displayName,
				math.floor(lastChampion.score)
			)
		end

		local lines: { string } = {}
		local weeklyLb = getDependency("WeeklyLeaderboardService")
		if weeklyLb ~= nil and type(weeklyLb.getTopEntries) == "function" then
			local ok, topEntries = pcall(function()
				return weeklyLb.getTopEntries(5)
			end)
			if ok and type(topEntries) == "table" and #topEntries > 0 then
				for i = 1, math.min(5, #topEntries) do
					local entry = topEntries[i]
					local rankNum = if entry.rank > 0 then entry.rank else i
					table.insert(
						lines,
						string.format(
							"%d. %s — %d poin",
							rankNum,
							entry.displayName,
							math.floor(entry.points)
						)
					)
				end
			end
		end

		if #lines == 0 then
			for i = 1, math.min(5, #standings) do
				local entry = standings[i]
				table.insert(
					lines,
					string.format("%d. %s — %d poin", entry.rank, entry.displayName, entry.score)
				)
			end
		end

		local topLabel = board:FindFirstChild("TopPlayersLabel", true)
		if topLabel ~= nil and topLabel:IsA("TextLabel") and #lines > 0 then
			topLabel.Text = table.concat(lines, "\n")
		end

		local statusLabel = board:FindFirstChild("StatusLabel", true)
		if statusLabel ~= nil and statusLabel:IsA("TextLabel") then
			statusLabel.Text = if status == "finished" and lastChampion ~= nil
				then string.format("Turnamen Kelas %d selesai!", lastChampion.grade)
				else "Turnamen Kelas aktif tiap jam Istirahat"
		end
	end)
end

local function grantRewards(
	finishedId: string,
	standings: { Types.TournamentStanding },
	snapshotParticipants: { [number]: Participant }
): ()
	if rewardsGranted then
		return
	end
	rewardsGranted = true

	local economy = getDependency("EconomyService")
	local progression = getDependency("ProgressionService")
	local persistence = getDependency("DataPersistenceService")
	local weeklyLb = getDependency("WeeklyLeaderboardService")

	local cfg = Config.TOURNAMENT_CONFIG
	local xpCfg = Config.XP_LEVEL_CONFIG
	local eligibleRank = 0

	for _, entry in ipairs(standings) do
		local p = snapshotParticipants[entry.userId]
		if p == nil or p.answeredCount < 1 then
			continue
		end

		eligibleRank += 1
		local isChampion = eligibleRank == 1
		local coins = cfg.joinCoins
		if eligibleRank == 1 then
			coins = cfg.firstPlaceCoins
		elseif eligibleRank == 2 then
			coins = cfg.secondPlaceCoins
		elseif eligibleRank == 3 then
			coins = cfg.thirdPlaceCoins
		end
		local stars = if isChampion then cfg.firstPlaceStars else 0
		local xp = if isChampion then xpCfg.tournamentWinXp else xpCfg.tournamentJoinXp

		if economy ~= nil and type(economy.awardActivity) == "function" then
			pcall(function()
				economy.awardActivity(entry.userId, "tournament_" .. finishedId, coins, stars, 0)
			end)
		end

		if progression ~= nil and type(progression.addXp) == "function" then
			pcall(function()
				progression.addXp(
					entry.userId,
					xp,
					if isChampion then "tournament_win" else "tournament_join"
				)
			end)
		end

		if entry.score > 0 and weeklyLb ~= nil and type(weeklyLb.addPoints) == "function" then
			pcall(function()
				weeklyLb.addPoints(entry.userId, entry.displayName, entry.score)
			end)
		end

		if persistence ~= nil and type(persistence.updateProfileV2) == "function" then
			pcall(function()
				persistence.updateProfileV2(
					entry.userId,
					function(profile: Types.ProfileV2): Types.ProfileV2
						profile.totalTournaments += 1
						if isChampion then
							profile.tournamentWins += 1
							if type(profile.trophyIds) ~= "table" then
								profile.trophyIds = {}
							end
							local hasTrophy = false
							for _, trophyId in ipairs(profile.trophyIds) do
								if trophyId == CHAMPION_TROPHY_ID then
									hasTrophy = true
									break
								end
							end
							if not hasTrophy then
								table.insert(profile.trophyIds, CHAMPION_TROPHY_ID)
							end
						end
						profile.updatedAt = os.time()
						return profile
					end
				)
			end)
		end
	end
end

local function finishTournament(): Types.TournamentState
	if status == "finished" or status == "idle" then
		return toClientState()
	end

	timerGen += 1
	status = "finished"
	roundEndsAt = os.time()
	nextStartAt = 0
	clearRoundQuestion()

	local finalStandings = buildStandings()
	local topEntry = finalStandings[1]
	if topEntry ~= nil then
		local topParticipant = participants[topEntry.userId]
		if topParticipant ~= nil and topParticipant.answeredCount >= 1 then
			lastChampion = {
				displayName = topEntry.displayName,
				score = topEntry.score,
				grade = currentGrade,
				finishedAt = os.time(),
			}
		end
	end

	local finalState: Types.TournamentState = {
		tournamentId = tournamentId,
		status = status,
		grade = currentGrade,
		subject = currentSubject,
		roundIndex = roundIndex,
		totalRounds = totalRounds,
		standings = finalStandings,
		participantCount = getParticipantCount(),
		currentQuestion = nil,
		roundEndsAt = roundEndsAt,
		nextStartAt = nextStartAt,
	}

	local finishedId = tournamentId
	local snapshotParticipants: { [number]: Participant } = {}
	for userId, p in pairs(participants) do
		snapshotParticipants[userId] = {
			userId = p.userId,
			displayName = p.displayName,
			score = p.score,
			correctCount = p.correctCount,
			answeredCount = p.answeredCount,
			connected = p.connected,
		}
	end

	broadcastState(finalState)
	grantRewards(finishedId, finalStandings, snapshotParticipants)
	updateTournamentBoard(finalStandings)
	return finalState
end

local function allConnectedAnswered(): boolean
	local hasConnected = false
	for _, p in pairs(participants) do
		if p.connected then
			hasConnected = true
			if not answeredThisRound[p.userId] then
				return false
			end
		end
	end
	return hasConnected
end

local advanceAfterRound: () -> Types.TournamentState

local function beginRound(): Types.TournamentState
	local provider = getDependency("DuelQuestionProvider")
	if provider == nil or type(provider.pickRoundQuestion) ~= "function" then
		warn("[TournamentService] DuelQuestionProvider tidak tersedia; menyelesaikan turnamen.")
		return finishTournament()
	end

	local roundSeconds = Config.TOURNAMENT_CONFIG.roundSeconds
	local nextIndex = roundIndex + 1

	local ok, pickedAny = pcall(function()
		return provider.pickRoundQuestion(
			currentGrade,
			currentSubject,
			usedQuestionIds,
			nextIndex,
			roundSeconds
		)
	end)

	local picked = if ok then (pickedAny :: PickedQuestion?) else nil
	if picked == nil or type(picked) ~= "table" or picked.client == nil then
		warn("[TournamentService] Gagal memilih soal turnamen; menyelesaikan turnamen.")
		return finishTournament()
	end

	usedQuestionIds[picked.id] = true
	answeredThisRound = {}
	roundIndex = nextIndex
	status = "playing"
	currentQuestion = cloneClientQuestion(picked.client)
	currentCorrectIndex = picked.correctIndex
	roundStartedClock = os.clock()
	roundEndsAt = os.time() + roundSeconds
	nextStartAt = 0

	local state = toClientState()
	broadcastState(state)

	scheduleTimer(roundSeconds, function()
		if status == "playing" then
			advanceAfterRound()
		end
	end)

	return state
end

advanceAfterRound = function(): Types.TournamentState
	if status ~= "playing" then
		return toClientState()
	end

	if roundIndex < totalRounds and getConnectedCount() > 0 then
		return beginRound()
	end

	return finishTournament()
end

local function enterCountdown(): ()
	status = "countdown"
	roundEndsAt = os.time() + COUNTDOWN_SECONDS
	nextStartAt = roundEndsAt
	clearRoundQuestion()
	broadcastState(nil)

	scheduleTimer(COUNTDOWN_SECONDS, function()
		if status ~= "countdown" then
			return
		end
		if getConnectedCount() < Config.TOURNAMENT_CONFIG.minPlayers then
			resetToIdle()
			return
		end
		beginRound()
	end)
end

local function handlePlayerRemoving(player: Player): ()
	local p = participants[player.UserId]
	if p == nil then
		return
	end

	if status == "lobby" then
		participants[player.UserId] = nil
		broadcastState(nil)
		return
	end

	if status == "countdown" then
		participants[player.UserId] = nil
		if getConnectedCount() < Config.TOURNAMENT_CONFIG.minPlayers then
			resetToIdle()
		else
			broadcastState(nil)
		end
		return
	end

	if status == "playing" then
		p.connected = false
		if getConnectedCount() == 0 then
			finishTournament()
		elseif allConnectedAnswered() then
			advanceAfterRound()
		else
			broadcastState(nil)
		end
	end
end

function TournamentService.start(remotes: any?): ()
	if remotes ~= nil then
		activeRemotes = remotes
	end

	if started then
		return
	end
	started = true

	removingConn = Players.PlayerRemoving:Connect(handlePlayerRemoving)
end

function TournamentService.startLobby(grade: number?, subject: string?): ActionResult
	if status == "lobby" or status == "countdown" or status == "playing" then
		return {
			ok = false,
			message = "Turnamen sedang berlangsung atau lobi sudah dibuka.",
			state = toClientState(),
		}
	end

	local cfg = Config.TOURNAMENT_CONFIG
	tournamentId = generateTournamentId()
	status = "lobby"
	currentGrade = sanitizeGrade(grade)
	currentSubject = sanitizeSubject(subject)
	roundIndex = 0
	totalRounds = cfg.totalRounds
	roundEndsAt = os.time() + cfg.lobbySeconds
	nextStartAt = roundEndsAt
	roundStartedClock = os.clock()
	participants = {}
	usedQuestionIds = {}
	answeredThisRound = {}
	rewardsGranted = false
	clearRoundQuestion()

	local state = toClientState()
	broadcastState(state)

	scheduleTimer(cfg.lobbySeconds, function()
		if status ~= "lobby" then
			return
		end
		if getConnectedCount() >= cfg.minPlayers then
			enterCountdown()
		else
			resetToIdle()
		end
	end)

	return {
		ok = true,
		message = "Lobi turnamen kelas berhasil dibuka!",
		state = state,
	}
end

function TournamentService.join(player: Player): ActionResult
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return {
			ok = false,
			message = "Pemain tidak valid.",
			state = toClientState(),
		}
	end

	if status ~= "lobby" and status ~= "countdown" then
		return {
			ok = false,
			message = "Pendaftaran turnamen sedang ditutup.",
			state = toClientState(),
		}
	end

	local existing = participants[player.UserId]
	if existing ~= nil then
		existing.connected = true
		existing.displayName = getDisplayName(player)
		return {
			ok = true,
			message = "Kamu sudah terdaftar di turnamen ini.",
			state = toClientState(),
		}
	end

	if getParticipantCount() >= Config.TOURNAMENT_CONFIG.maxPlayers then
		return {
			ok = false,
			message = "Kuota peserta turnamen sudah penuh.",
			state = toClientState(),
		}
	end

	participants[player.UserId] = {
		userId = player.UserId,
		displayName = getDisplayName(player),
		score = 0,
		correctCount = 0,
		answeredCount = 0,
		connected = true,
	}

	local state = toClientState()
	broadcastState(state)

	local quest = getDependency("QuestService")
	if quest ~= nil and type(quest.recordEvent) == "function" then
		pcall(quest.recordEvent, player.UserId, "tournament_join", "tournament", 1)
	end

	return {
		ok = true,
		message = "Berhasil bergabung ke turnamen!",
		state = state,
	}
end

function TournamentService.submitAnswer(
	player: Player,
	targetTournamentId: string,
	targetRoundIndex: number,
	answerIndex: number
): SubmitAnswerResult
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return {
			ok = false,
			message = "Pemain tidak valid.",
			state = toClientState(),
		}
	end

	if status ~= "playing" then
		return {
			ok = false,
			message = "Turnamen sedang tidak menerima jawaban saat ini.",
			state = toClientState(),
		}
	end

	if type(targetTournamentId) ~= "string" or targetTournamentId ~= tournamentId then
		return {
			ok = false,
			message = "ID turnamen tidak cocok.",
			state = toClientState(),
		}
	end

	local participant = participants[player.UserId]
	if participant == nil then
		return {
			ok = false,
			message = "Kamu bukan peserta turnamen ini.",
			state = toClientState(),
		}
	end

	if not isFiniteNumber(targetRoundIndex) or math.floor(targetRoundIndex) ~= roundIndex then
		return {
			ok = false,
			message = "Ronde soal sudah berpindah.",
			state = toClientState(),
		}
	end

	if answeredThisRound[player.UserId] then
		return {
			ok = false,
			message = "Kamu sudah menjawab ronde ini.",
			state = toClientState(),
		}
	end

	if not isValidAnswerIndex(answerIndex) then
		return {
			ok = false,
			message = "Pilihan jawaban tidak valid.",
			state = toClientState(),
		}
	end

	local correctIndex = currentCorrectIndex
	local question = currentQuestion
	if correctIndex == nil or question == nil then
		return {
			ok = false,
			message = "Soal ronde ini belum siap.",
			state = toClientState(),
		}
	end

	local timeLimitSeconds = question.timeLimitSeconds
	local elapsedSeconds = math.clamp(os.clock() - roundStartedClock, 0, timeLimitSeconds)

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
			pointsAdded = if isCorrect then 100 else 0
		end
	else
		isCorrect = answerIndex == correctIndex
		pointsAdded = if isCorrect then 100 else 0
	end

	answeredThisRound[player.UserId] = true
	participant.answeredCount += 1
	if isCorrect then
		participant.score += pointsAdded
		participant.correctCount += 1
	end

	local responseState: Types.TournamentState
	if allConnectedAnswered() then
		responseState = advanceAfterRound()
	else
		responseState = toClientState()
		broadcastState(responseState)
	end

	return {
		ok = true,
		message = if isCorrect then "Jawaban benar!" else "Jawaban kurang tepat.",
		correct = isCorrect,
		pointsAdded = pointsAdded,
		state = responseState,
	}
end

function TournamentService.getState(): Types.TournamentState
	return toClientState()
end

function TournamentService.getLastChampion(): LastChampion?
	if lastChampion == nil then
		return nil
	end
	return {
		displayName = lastChampion.displayName,
		score = lastChampion.score,
		grade = lastChampion.grade,
		finishedAt = lastChampion.finishedAt,
	}
end

return TournamentService
