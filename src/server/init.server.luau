--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local MapBuilder = require(script:WaitForChild("MapBuilder"))
local Services = script:WaitForChild("Services")
local ReportService = require(Services:WaitForChild("ReportService"))
local ExamService = require(Services:WaitForChild("ExamService"))
local NpcService = require(Services:WaitForChild("NpcService"))
local VehicleService = require(Services:WaitForChild("VehicleService"))
local LibraryService = require(Services:WaitForChild("LibraryService"))

-- 1. Ensure RemoteFunctions / RemoteEvents exist
local remotes = Remotes.ensureAll()

-- 2. Build 1:1 SD Negeri Cimpon map if not already baked into Workspace
local mapRoot = MapBuilder.buildAll(false)

-- 3. Initialize server services
ReportService.init(remotes)
ExamService.init(ReportService, remotes)
NpcService.init(mapRoot)
VehicleService.init(mapRoot)
LibraryService.init(remotes, mapRoot)

-- 4. Safely load and start Phase 8 ambient/environment services if present
local function startOptionalService(moduleName: string, ...: any): any
	local moduleInst = Services:FindFirstChild(moduleName)
	if not moduleInst or not moduleInst:IsA("ModuleScript") then
		return nil
	end
	local ok, mod = pcall(require, moduleInst)
	if not ok or type(mod) ~= "table" then
		warn(string.format("[Server] Failed to require %s: %s", moduleName, tostring(mod)))
		return nil
	end
	if type(mod.start) == "function" then
		local startOk, err = pcall(mod.start, ...)
		if not startOk then
			warn(string.format("[Server] Failed to start %s: %s", moduleName, tostring(err)))
		end
	end
	return mod
end

startOptionalService("AmbientNpcService", mapRoot)
startOptionalService("EnvironmentMotionService", mapRoot)
startOptionalService("AtmosphereService", mapRoot)
startOptionalService("TrafficService", mapRoot)
local dailyChallengeService = startOptionalService("DailyChallengeService")
local schoolScheduleService = startOptionalService("SchoolScheduleService", remotes)
startOptionalService("DynamicNpcScheduleService", mapRoot)
startOptionalService("DataPersistenceService")
local economyService = startOptionalService("EconomyService")
local progressionService = startOptionalService("ProgressionService")
local cosmeticCatalogService = startOptionalService("CosmeticCatalogService")
local uniformService = startOptionalService("UniformService")
local canteenService = startOptionalService("CanteenService")
local ceremonyService = startOptionalService("CeremonyService", mapRoot)
local worshipService = startOptionalService("WorshipService", mapRoot)
local libraryService = startOptionalService("LibraryService", mapRoot)
local scoutSportService = startOptionalService("ScoutSportService", mapRoot)
startOptionalService("DuelQuestionProvider")
local duelService = startOptionalService("DuelService", remotes)
local duelMatchmakingService = startOptionalService("DuelMatchmakingService")
local weeklyLeaderboardService = startOptionalService("WeeklyLeaderboardService")
local tournamentService = startOptionalService("TournamentService", remotes)
local socialInviteService = startOptionalService("SocialInviteService")
local questService = startOptionalService("QuestService", remotes)
local storyArcService = startOptionalService("StoryArcService")
local dialogService = startOptionalService("DialogService")
local lockerService = startOptionalService("LockerService", mapRoot)
local accessoryVisualService = startOptionalService("AccessoryVisualService")
local adaptivePracticeService = startOptionalService("AdaptivePracticeService")
startOptionalService("TextChatCommandService", remotes)
startOptionalService("InteractiveHighlightService", mapRoot)

-- 4b. Wire Batch v2 remotes (Daily Challenge & Exploration Badges)
local LANDMARK_VISIT_COOLDOWN = 0.5
local lastLandmarkVisitAt: { [number]: number } = {}

remotes.GetDailyChallenge.OnServerInvoke = function(player: Player)
	if dailyChallengeService ~= nil and type(dailyChallengeService.getState) == "function" then
		return dailyChallengeService.getState(player.UserId)
	end
	return {
		dayKey = "",
		completedToday = false,
		streak = 0,
		bestScore = 0,
		lastScore = nil,
	}
end

remotes.RecordLandmarkVisit.OnServerEvent:Connect(function(player: Player, landmarkId: any)
	if type(landmarkId) ~= "string" or #landmarkId == 0 or #landmarkId > 64 then
		return
	end
	local userId = player.UserId
	local now = os.clock()
	local lastAt = lastLandmarkVisitAt[userId]
	if lastAt ~= nil and (now - lastAt) < LANDMARK_VISIT_COOLDOWN then
		return
	end
	lastLandmarkVisitAt[userId] = now
	ReportService.recordLandmarkVisit(userId, landmarkId)
	if questService ~= nil and type(questService.recordEvent) == "function" then
		pcall(questService.recordEvent, userId, "landmark_visit", landmarkId, 1)
	end
end)

remotes.GetExplorationBadges.OnServerInvoke = function(player: Player)
	return ReportService.getExplorationBadges(player.UserId)
end

-- 4c. Wire Batch v3 remotes (School Schedule, Economy, Canteen, Uniforms)
local BATCH_V3_COOLDOWN = 0.4
local lastBatchV3InvokeAt: { [number]: { [string]: number } } = {}

local function allowBatchV3Invoke(userId: number, actionKey: string): boolean
	local now = os.clock()
	local userMap = lastBatchV3InvokeAt[userId]
	if userMap == nil then
		userMap = {}
		lastBatchV3InvokeAt[userId] = userMap
	end
	local lastAt = userMap[actionKey]
	if lastAt ~= nil and (now - lastAt) < BATCH_V3_COOLDOWN then
		return false
	end
	userMap[actionKey] = now
	return true
end

remotes.GetSchoolSchedule.OnServerInvoke = function(player: Player)
	if not allowBatchV3Invoke(player.UserId, "GetSchoolSchedule") then
		return nil
	end
	if schoolScheduleService ~= nil and type(schoolScheduleService.getState) == "function" then
		return schoolScheduleService.getState()
	end
	return nil
end

remotes.GetEconomyProfile.OnServerInvoke = function(player: Player)
	if not allowBatchV3Invoke(player.UserId, "GetEconomyProfile") then
		return nil
	end
	if economyService ~= nil and type(economyService.getProfile) == "function" then
		return economyService.getProfile(player.UserId)
	end
	return {
		coins = 0,
		disciplineStars = 0,
		ownedUniforms = { merah_putih = true },
		equippedUniform = "merah_putih",
		snacksBought = 0,
	}
end

remotes.BuyCanteenItem.OnServerInvoke = function(player: Player, itemId: any)
	if type(itemId) ~= "string" or #itemId == 0 or #itemId > 64 then
		return { ok = false, message = "Item tidak valid." }
	end
	if not allowBatchV3Invoke(player.UserId, "BuyCanteenItem") then
		return { ok = false, message = "Tunggu sebentar sebelum membeli lagi." }
	end
	if economyService == nil or type(economyService.purchaseCanteenItem) ~= "function" then
		return { ok = false, message = "Layanan kantin belum tersedia." }
	end
	local ok, message, profile, item = economyService.purchaseCanteenItem(player.UserId, itemId)
	if
		ok == true
		and canteenService ~= nil
		and type(canteenService.giveSnackTool) == "function"
	then
		pcall(canteenService.giveSnackTool, player, itemId)
	end
	return { ok = ok == true, message = message, profile = profile, item = item }
end

remotes.EquipUniform.OnServerInvoke = function(player: Player, uniformId: any)
	if type(uniformId) ~= "string" or #uniformId == 0 or #uniformId > 64 then
		return { ok = false, message = "Seragam tidak valid." }
	end
	if not allowBatchV3Invoke(player.UserId, "EquipUniform") then
		return { ok = false, message = "Tunggu sebentar sebelum mengganti seragam." }
	end
	if economyService == nil or type(economyService.unlockOrEquipUniform) ~= "function" then
		return { ok = false, message = "Layanan seragam belum tersedia." }
	end
	local ok, message, profile = economyService.unlockOrEquipUniform(player.UserId, uniformId)
	if ok == true and uniformService ~= nil and type(uniformService.applyUniform) == "function" then
		pcall(uniformService.applyUniform, player, uniformId)
	end
	return { ok = ok == true, message = message, profile = profile }
end

remotes.TriggerSchoolActivity.OnServerInvoke = function(player: Player, activityId: any, extra: any)
	if type(activityId) ~= "string" or #activityId == 0 or #activityId > 64 then
		return { ok = false, message = "Aktivitas tidak valid." }
	end
	if not allowBatchV3Invoke(player.UserId, "TriggerSchoolActivity") then
		return { ok = false, message = "Tunggu sebentar sebelum melakukan aktivitas lagi." }
	end

	if activityId == "upacara" then
		if ceremonyService == nil or type(ceremonyService.participate) ~= "function" then
			return { ok = false, message = "Layanan upacara belum tersedia." }
		end
		return ceremonyService.participate(player)
	elseif activityId == "wudhu" or activityId == "shalat" then
		if worshipService == nil or type(worshipService.perform) ~= "function" then
			return { ok = false, message = "Layanan ibadah belum tersedia." }
		end
		return worshipService.perform(player, activityId)
	elseif activityId == "perpustakaan" then
		if libraryService == nil or type(libraryService.borrowOrRead) ~= "function" then
			return { ok = false, message = "Layanan perpustakaan belum tersedia." }
		end
		return libraryService.borrowOrRead(player, extra)
	elseif activityId == "olahraga" or activityId == "pramuka" then
		if scoutSportService == nil or type(scoutSportService.participate) ~= "function" then
			return { ok = false, message = "Layanan olahraga & pramuka belum tersedia." }
		end
		return scoutSportService.participate(player, activityId, extra)
	elseif activityId == "advance_slot" then
		if
			schoolScheduleService == nil
			or type(schoolScheduleService.advanceSlot) ~= "function"
		then
			return { ok = false, message = "Layanan jadwal sekolah belum tersedia." }
		end
		local state = schoolScheduleService.advanceSlot()
		return { ok = true, message = "Slot jadwal dimajukan.", state = state }
	end

	return { ok = false, message = "Aktivitas sekolah tidak dikenal." }
end

-- 4d. Wire Batch v4 Phase 2 remotes (Progression, Daily Login, Cosmetics)
local BATCH_V4_COOLDOWN = 0.4
local lastBatchV4InvokeAt: { [number]: { [string]: number } } = {}

local function allowBatchV4Invoke(userId: number, actionKey: string): boolean
	local now = os.clock()
	local userMap = lastBatchV4InvokeAt[userId]
	if userMap == nil then
		userMap = {}
		lastBatchV4InvokeAt[userId] = userMap
	end
	local lastAt = userMap[actionKey]
	if lastAt ~= nil and (now - lastAt) < BATCH_V4_COOLDOWN then
		return false
	end
	userMap[actionKey] = now
	return true
end

remotes.GetProfileV2.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "GetProfileV2") then
		return nil
	end
	if progressionService ~= nil and type(progressionService.getProfile) == "function" then
		return progressionService.getProfile(player.UserId)
	end
	return nil
end

remotes.BuyCosmetic.OnServerInvoke = function(player: Player, cosmeticId: any)
	if type(cosmeticId) ~= "string" or #cosmeticId == 0 or #cosmeticId > 64 then
		return { ok = false, message = "Kosmetik tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "BuyCosmetic") then
		return { ok = false, message = "Tunggu sebentar sebelum membeli kosmetik lagi." }
	end
	if
		cosmeticCatalogService == nil
		or type(cosmeticCatalogService.buyCosmetic) ~= "function"
	then
		return { ok = false, message = "Layanan kosmetik belum tersedia." }
	end
	return cosmeticCatalogService.buyCosmetic(player.UserId, cosmeticId)
end

remotes.EquipCosmetic.OnServerInvoke = function(player: Player, cosmeticId: any)
	if type(cosmeticId) ~= "string" or #cosmeticId == 0 or #cosmeticId > 64 then
		return { ok = false, message = "Kosmetik tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "EquipCosmetic") then
		return { ok = false, message = "Tunggu sebentar sebelum mengganti kosmetik lagi." }
	end
	if
		cosmeticCatalogService == nil
		or type(cosmeticCatalogService.equipCosmetic) ~= "function"
	then
		return { ok = false, message = "Layanan kosmetik belum tersedia." }
	end
	local res = cosmeticCatalogService.equipCosmetic(player.UserId, cosmeticId)
	if
		type(res) == "table"
		and res.ok == true
		and accessoryVisualService ~= nil
		and type(accessoryVisualService.applyEquipped) == "function"
	then
		pcall(accessoryVisualService.applyEquipped, player)
	end
	return res
end

remotes.ClaimDailyLogin.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "ClaimDailyLogin") then
		return { ok = false, message = "Tunggu sebentar sebelum klaim lagi." }
	end
	if
		progressionService == nil
		or type(progressionService.claimDailyLogin) ~= "function"
	then
		return { ok = false, message = "Layanan progres belum tersedia." }
	end
	return progressionService.claimDailyLogin(player.UserId)
end

-- 4e. Wire Batch v4 Phase 3 remotes (Duel 1v1)
local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function validateOptionalGradeSubject(grade: any, subject: any): (boolean, string?)
	if grade ~= nil and not isFiniteNumber(grade) then
		return false, "Kelas tidak valid."
	end
	if subject ~= nil and (type(subject) ~= "string" or #subject > 32) then
		return false, "Mata pelajaran tidak valid."
	end
	return true, nil
end

remotes.DuelInvite.OnServerInvoke = function(
	player: Player,
	targetUserId: any,
	grade: any,
	subject: any
)
	if not isFiniteNumber(targetUserId) then
		return { ok = false, message = "Target pemain tidak valid." }
	end
	local valid, errMsg = validateOptionalGradeSubject(grade, subject)
	if not valid then
		return { ok = false, message = errMsg }
	end
	if not allowBatchV4Invoke(player.UserId, "DuelInvite") then
		return { ok = false, message = "Tunggu sebentar sebelum mengundang lagi." }
	end
	if
		duelMatchmakingService ~= nil
		and type(duelMatchmakingService.invitePlayer) == "function"
	then
		return duelMatchmakingService.invitePlayer(player, targetUserId, grade, subject)
	end
	if duelService ~= nil and type(duelService.createInvite) == "function" then
		return duelService.createInvite(player, targetUserId, grade, subject)
	end
	return { ok = false, message = "Layanan duel belum tersedia." }
end

remotes.DuelRespond.OnServerInvoke = function(player: Player, matchId: any, accept: any)
	if type(matchId) ~= "string" or #matchId < 1 or #matchId > 64 then
		return { ok = false, message = "ID pertandingan tidak valid." }
	end
	if type(accept) ~= "boolean" then
		return { ok = false, message = "Respons undangan tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "DuelRespond") then
		return { ok = false, message = "Tunggu sebentar sebelum merespons lagi." }
	end
	if
		duelMatchmakingService == nil
		or type(duelMatchmakingService.respondInvite) ~= "function"
	then
		return { ok = false, message = "Layanan duel belum tersedia." }
	end
	return duelMatchmakingService.respondInvite(player, matchId, accept)
end

remotes.DuelJoinQueue.OnServerInvoke = function(player: Player, grade: any, subject: any)
	local valid, errMsg = validateOptionalGradeSubject(grade, subject)
	if not valid then
		return { ok = false, message = errMsg }
	end
	if not allowBatchV4Invoke(player.UserId, "DuelJoinQueue") then
		return { ok = false, message = "Tunggu sebentar sebelum masuk antrean lagi." }
	end
	if duelMatchmakingService == nil or type(duelMatchmakingService.joinQueue) ~= "function" then
		return { ok = false, message = "Layanan antrean duel belum tersedia." }
	end
	return duelMatchmakingService.joinQueue(player, grade, subject)
end

remotes.DuelLeaveQueue.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "DuelLeaveQueue") then
		return { ok = false, message = "Tunggu sebentar sebelum keluar antrean lagi." }
	end
	if duelMatchmakingService == nil or type(duelMatchmakingService.leaveQueue) ~= "function" then
		return { ok = false, message = "Layanan antrean duel belum tersedia." }
	end
	return duelMatchmakingService.leaveQueue(player)
end

remotes.DuelSubmitAnswer.OnServerInvoke = function(
	player: Player,
	matchId: any,
	roundIndex: any,
	answerIndex: any
)
	if type(matchId) ~= "string" or #matchId < 1 or #matchId > 64 then
		return { ok = false, message = "ID pertandingan tidak valid." }
	end
	if not isFiniteNumber(roundIndex) or not isFiniteNumber(answerIndex) then
		return { ok = false, message = "Jawaban duel tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "DuelSubmitAnswer") then
		return { ok = false, message = "Tunggu sebentar sebelum mengirim jawaban lagi." }
	end
	if duelService == nil or type(duelService.submitAnswer) ~= "function" then
		return { ok = false, message = "Layanan duel belum tersedia." }
	end
	return duelService.submitAnswer(player, matchId, roundIndex, answerIndex)
end

-- 4f. Wire Batch v4 Phase 4 remotes (Tournament, Weekly Leaderboard, Social Invite)
remotes.TournamentJoin.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "TournamentJoin") then
		return { ok = false, message = "Tunggu sebentar sebelum bergabung lagi." }
	end
	if tournamentService == nil or type(tournamentService.join) ~= "function" then
		return { ok = false, message = "Layanan turnamen belum tersedia." }
	end
	return tournamentService.join(player)
end

remotes.TournamentSubmitAnswer.OnServerInvoke = function(
	player: Player,
	tournamentId: any,
	roundIndex: any,
	answerIndex: any
)
	if type(tournamentId) ~= "string" or #tournamentId < 1 or #tournamentId > 64 then
		return { ok = false, message = "ID turnamen tidak valid." }
	end
	if not isFiniteNumber(roundIndex) or not isFiniteNumber(answerIndex) then
		return { ok = false, message = "Jawaban turnamen tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "TournamentSubmitAnswer") then
		return { ok = false, message = "Tunggu sebentar sebelum mengirim jawaban lagi." }
	end
	if tournamentService == nil or type(tournamentService.submitAnswer) ~= "function" then
		return { ok = false, message = "Layanan turnamen belum tersedia." }
	end
	return tournamentService.submitAnswer(player, tournamentId, roundIndex, answerIndex)
end

remotes.TournamentGetState.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "TournamentGetState") then
		return nil
	end
	if tournamentService == nil or type(tournamentService.getState) ~= "function" then
		return nil
	end
	return tournamentService.getState()
end

remotes.GetWeeklyLeaderboard.OnServerInvoke = function(player: Player, limit: any)
	local clampedLimit: number? = nil
	if limit ~= nil then
		if not isFiniteNumber(limit) then
			return {}
		end
		clampedLimit = math.clamp(math.floor(limit), 1, 50)
	end
	if not allowBatchV4Invoke(player.UserId, "GetWeeklyLeaderboard") then
		return {}
	end
	if
		weeklyLeaderboardService == nil
		or type(weeklyLeaderboardService.getTopEntries) ~= "function"
	then
		return {}
	end
	return weeklyLeaderboardService.getTopEntries(clampedLimit)
end

remotes.RecordSocialInvite.OnServerEvent:Connect(function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "RecordSocialInvite") then
		return
	end
	if
		socialInviteService == nil
		or type(socialInviteService.recordInvitePrompt) ~= "function"
	then
		return
	end
	socialInviteService.recordInvitePrompt(player)
end)

-- 4g. Wire Batch v4 Phase 5 remotes (Quests, Story Arc)
remotes.GetQuests.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "GetQuests") then
		return {}
	end
	if questService == nil or type(questService.getQuestStates) ~= "function" then
		return {}
	end
	return questService.getQuestStates(player.UserId)
end

remotes.ClaimQuestReward.OnServerInvoke = function(player: Player, questId: any)
	if type(questId) ~= "string" or #questId == 0 or #questId > 64 then
		return { ok = false, message = "ID misi tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "ClaimQuestReward") then
		return { ok = false, message = "Tunggu sebentar sebelum mengklaim hadiah lagi." }
	end
	if questService == nil or type(questService.claimReward) ~= "function" then
		return { ok = false, message = "Layanan misi belum tersedia." }
	end
	return questService.claimReward(player, questId)
end

remotes.GetStoryState.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "GetStoryState") then
		return nil
	end
	if storyArcService == nil or type(storyArcService.getStoryState) ~= "function" then
		return nil
	end
	return storyArcService.getStoryState(player.UserId)
end

-- 4h. Wire Batch v4 Phase 6 remotes (Dialogs)
remotes.DialogStart.OnServerInvoke = function(player: Player, npcId: any)
	if type(npcId) ~= "string" or #npcId == 0 or #npcId > 64 then
		return { ok = false, message = "ID NPC tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "DialogStart") then
		return { ok = false, message = "Tunggu sebentar sebelum memulai dialog lagi." }
	end
	if dialogService == nil or type(dialogService.startDialog) ~= "function" then
		return { ok = false, message = "Layanan dialog belum tersedia." }
	end
	return dialogService.startDialog(player, npcId)
end

remotes.DialogChoose.OnServerInvoke = function(player: Player, nodeId: any, choiceId: any)
	if
		type(nodeId) ~= "string"
		or #nodeId == 0
		or #nodeId > 64
		or type(choiceId) ~= "string"
		or #choiceId == 0
		or #choiceId > 64
	then
		return { ok = false, message = "Pilihan dialog tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "DialogChoose") then
		return { ok = false, message = "Tunggu sebentar sebelum memilih dialog lagi." }
	end
	if dialogService == nil or type(dialogService.chooseOption) ~= "function" then
		return { ok = false, message = "Layanan dialog belum tersedia." }
	end
	return dialogService.chooseOption(player, nodeId, choiceId)
end

-- 4i. Wire Batch v4 Phase 7 remotes (Locker, Uniform Presets)
remotes.GetLockerState.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "GetLockerState") then
		return nil
	end
	if lockerService == nil or type(lockerService.getLockerState) ~= "function" then
		return nil
	end
	return lockerService.getLockerState(player)
end

remotes.SaveLockerConfig.OnServerInvoke = function(player: Player, themeId: any, decorMap: any)
	if themeId ~= nil and (type(themeId) ~= "string" or #themeId > 64) then
		return { ok = false, message = "Tema loker tidak valid." }
	end
	if decorMap ~= nil and type(decorMap) ~= "table" then
		return { ok = false, message = "Dekorasi loker tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "SaveLockerConfig") then
		return { ok = false, message = "Tunggu sebentar sebelum menyimpan loker lagi." }
	end
	if lockerService == nil or type(lockerService.saveLockerConfig) ~= "function" then
		return { ok = false, message = "Layanan loker belum tersedia." }
	end
	return lockerService.saveLockerConfig(player, themeId, decorMap)
end

remotes.SaveUniformPreset.OnServerInvoke = function(
	player: Player,
	presetName: any,
	uniformId: any,
	cosmeticsMap: any
)
	if type(presetName) ~= "string" or #presetName < 1 or #presetName > 24 then
		return { ok = false, message = "Nama preset seragam tidak valid." }
	end
	if type(uniformId) ~= "string" or #uniformId < 1 or #uniformId > 64 then
		return { ok = false, message = "Seragam tidak valid." }
	end
	if cosmeticsMap ~= nil and type(cosmeticsMap) ~= "table" then
		return { ok = false, message = "Kosmetik preset tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "SaveUniformPreset") then
		return { ok = false, message = "Tunggu sebentar sebelum menyimpan preset lagi." }
	end
	if lockerService == nil or type(lockerService.saveUniformPreset) ~= "function" then
		return { ok = false, message = "Layanan loker belum tersedia." }
	end
	return lockerService.saveUniformPreset(player, presetName, uniformId, cosmeticsMap)
end

-- 4j. Wire Batch v4 Phase 8 remotes (Adaptive Practice)
remotes.AdaptiveStartSession.OnServerInvoke = function(
	player: Player,
	grade: any,
	subject: any,
	mode: any,
	count: any
)
	if not isFiniteNumber(grade) then
		return { ok = false, message = "Kelas tidak valid." }
	end
	if type(subject) ~= "string" or #subject < 1 or #subject > 32 then
		return { ok = false, message = "Mata pelajaran tidak valid." }
	end
	if mode ~= nil and (type(mode) ~= "string" or #mode > 24) then
		return { ok = false, message = "Mode latihan tidak valid." }
	end
	if count ~= nil and not isFiniteNumber(count) then
		return { ok = false, message = "Jumlah soal tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "AdaptiveStartSession") then
		return { ok = false, message = "Tunggu sebentar sebelum memulai sesi lagi." }
	end
	if
		adaptivePracticeService == nil
		or type(adaptivePracticeService.startSession) ~= "function"
	then
		return { ok = false, message = "Layanan latihan adaptif belum tersedia." }
	end
	return adaptivePracticeService.startSession(player, grade, subject, mode, count)
end

remotes.AdaptiveSubmitAnswer.OnServerInvoke = function(
	player: Player,
	sessionId: any,
	questionId: any,
	answerIndex: any
)
	if type(sessionId) ~= "string" or #sessionId < 1 or #sessionId > 64 then
		return { ok = false, message = "ID sesi tidak valid." }
	end
	if type(questionId) ~= "string" or #questionId < 1 or #questionId > 64 then
		return { ok = false, message = "ID soal tidak valid." }
	end
	if not isFiniteNumber(answerIndex) then
		return { ok = false, message = "Jawaban tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "AdaptiveSubmitAnswer") then
		return { ok = false, message = "Tunggu sebentar sebelum mengirim jawaban lagi." }
	end
	if
		adaptivePracticeService == nil
		or type(adaptivePracticeService.submitAnswer) ~= "function"
	then
		return { ok = false, message = "Layanan latihan adaptif belum tersedia." }
	end
	return adaptivePracticeService.submitAnswer(player, sessionId, questionId, answerIndex)
end

remotes.AdaptiveGetStats.OnServerInvoke = function(player: Player, grade: any, subject: any)
	local valid, _ = validateOptionalGradeSubject(grade, subject)
	if not valid then
		return nil
	end
	if not allowBatchV4Invoke(player.UserId, "AdaptiveGetStats") then
		return nil
	end
	if
		adaptivePracticeService == nil
		or type(adaptivePracticeService.getStats) ~= "function"
	then
		return nil
	end
	return adaptivePracticeService.getStats(player, grade, subject)
end

Players.PlayerRemoving:Connect(function(player: Player)
	lastLandmarkVisitAt[player.UserId] = nil
	lastBatchV3InvokeAt[player.UserId] = nil
	lastBatchV4InvokeAt[player.UserId] = nil
end)

-- 5. Attach lightweight inspection prompts to landmarks carrying LandmarkInfo
local function getLandmarkLabel(info: string): string
	local beforeParen = string.match(info, "^([^%(]+)")
	if beforeParen then
		local trimmed = string.gsub(beforeParen, "^%s*(.-)%s*$", "%1")
		if trimmed ~= "" then
			return trimmed
		end
	end
	return "Info Lokasi"
end

local landmarkCount = 0
for _, desc in ipairs(mapRoot:GetDescendants()) do
	if desc:IsA("BasePart") or desc:IsA("Model") then
		local info = desc:GetAttribute("LandmarkInfo")
		if type(info) == "string" and info ~= "" then
			if not desc:FindFirstChild("LandmarkInfoPrompt") then
				local prompt = Instance.new("ProximityPrompt")
				prompt.Name = "LandmarkInfoPrompt"
				prompt.ActionText = "Baca Info"
				prompt.ObjectText = getLandmarkLabel(info)
				prompt.MaxActivationDistance = 12
				prompt.RequiresLineOfSight = false
				prompt.HoldDuration = 0
				prompt.Parent = desc
				landmarkCount += 1
			end
		end
	end
end

print(
	string.format(
		"[Server] %s — %s (NPSN %s) ready (Kelas %d-%d, %d landmark prompts)",
		Config.GAME_TITLE,
		Config.SCHOOL_NAME,
		Config.SCHOOL_NPSN,
		Config.MIN_GRADE,
		Config.MAX_GRADE,
		landmarkCount
	)
)
