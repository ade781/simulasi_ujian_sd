--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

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
local npcLifeService = if Config.NPC_LIFE_V5_ENABLED == true
	then startOptionalService("NpcLifeService", {
		parent = mapRoot,
		remotes = remotes,
	})
	else nil
local secretMissionService = startOptionalService("SecretMissionService", {
	remotes = remotes,
	clueParent = mapRoot,
	mapRoot = mapRoot,
})
local weatherService = startOptionalService("WeatherService", {
	remotes = remotes,
})
local fishingService = startOptionalService("FishingService", {
	remotes = remotes,
	mapRoot = mapRoot,
	weatherService = weatherService,
})
local gotongRoyongService = startOptionalService("GotongRoyongService", {
	remotes = remotes,
	propParent = mapRoot,
	mapRoot = mapRoot,
})
local clubService = startOptionalService("ClubService", {
	remotes = remotes,
	mapRoot = mapRoot,
})
local miniGameService = startOptionalService("MiniGameService", {
	remotes = remotes,
})
local farmService = startOptionalService("FarmService", {
	remotes = remotes,
	mapRoot = mapRoot,
})
local koperasiService = startOptionalService("KoperasiService", {
	remotes = remotes,
	mapRoot = mapRoot,
})
local kitchenService = startOptionalService("KitchenService", {
	remotes = remotes,
	mapRoot = mapRoot,
	weatherService = weatherService,
})
local deliveryService = startOptionalService("DeliveryService", {
	remotes = remotes,
	mapRoot = mapRoot,
})
local playgroundService = startOptionalService("PlaygroundService", {
	remotes = remotes,
	mapRoot = mapRoot,
})
local npcMemoryService = startOptionalService("NpcMemoryService", {
	remotes = remotes,
	mapRoot = mapRoot,
})
local newspaperService = startOptionalService("NewspaperService", {
	remotes = remotes,
	mapRoot = mapRoot,
})
local villageDramaService = startOptionalService("VillageDramaService", {
	remotes = remotes,
	mapRoot = mapRoot,
})
local villageMailService = startOptionalService("VillageMailService", {
	remotes = remotes,
	mapRoot = mapRoot,
})
startOptionalService("FarmVisualService", {
	mapRoot = mapRoot,
})
local activityDirectorService = startOptionalService("ActivityDirectorService", {
	remotes = remotes,
	mapRoot = mapRoot,
	ceremonyService = ceremonyService,
	scoutSportService = scoutSportService,
	npcLifeService = npcLifeService,
	economyService = economyService,
	schoolScheduleService = schoolScheduleService,
	questService = questService,
})

-- 4b. Wire Batch v2 remotes (Daily Challenge & Exploration Badges)
local LANDMARK_VISIT_COOLDOWN = 0.5
local lastLandmarkVisitAt: { [number]: number } = {}
local BATCH_V4_COOLDOWN = 0.4
local lastBatchV4InvokeAt: { [number]: { [string]: number } } = {}

local function allowBatchV4Invoke(
	userId: number,
	actionKey: string,
	cooldownSeconds: number?
): boolean
	local cooldown = cooldownSeconds or BATCH_V4_COOLDOWN
	local now = os.clock()
	local userMap = lastBatchV4InvokeAt[userId]
	if userMap == nil then
		userMap = {}
		lastBatchV4InvokeAt[userId] = userMap
	end
	local lastAt = userMap[actionKey]
	if lastAt ~= nil and (now - lastAt) < cooldown then
		return false
	end
	userMap[actionKey] = now
	return true
end

local function isAdminOrStudio(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then
		return true
	end
	local adminIds = (Config :: any).ADMIN_USER_IDS
	if type(adminIds) == "table" then
		if adminIds[player.UserId] == true or table.find(adminIds, player.UserId) ~= nil then
			return true
		end
	end
	return false
end

local CANONICAL_LANDMARK_IDS: { [string]: boolean } = {
	gerbang_sd = true,
	perpus = true,
	perpustakaan = true,
	kantin = true,
	mushola = true,
	masjid_darussalam = true,
	toko_mbak_sati = true,
	toko_mbak_sati_wip = true,
	jl_samas_kretek = true,
	nana_pancing = true,
	mie_ayam_merapi = true,
	toko_putra_cell = true,
	rumah_messi = true,
	lapangan = true,
	loker = true,
	papan_turnamen = true,
}
local landmarkAllowlist: { [string]: boolean }? = nil

local function getLandmarkAllowlist(): { [string]: boolean }
	if landmarkAllowlist ~= nil then
		return landmarkAllowlist
	end
	local allowlist: { [string]: boolean } = table.clone(CANONICAL_LANDMARK_IDS)
	for _, desc in ipairs(mapRoot:GetDescendants()) do
		if desc:IsA("BasePart") or desc:IsA("Model") then
			local info = desc:GetAttribute("LandmarkInfo")
			if type(info) == "string" and info ~= "" then
				allowlist[desc.Name] = true
				allowlist[string.lower(desc.Name)] = true
			end
		end
	end
	landmarkAllowlist = allowlist
	return allowlist
end

remotes.GetDailyChallenge.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "GetDailyChallenge") then
		return nil
	end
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
	if not allowBatchV4Invoke(userId, "RecordLandmarkVisit") then
		return
	end
	local now = os.clock()
	local lastAt = lastLandmarkVisitAt[userId]
	if lastAt ~= nil and (now - lastAt) < LANDMARK_VISIT_COOLDOWN then
		return
	end
	if not getLandmarkAllowlist()[landmarkId] then
		return
	end
	lastLandmarkVisitAt[userId] = now
	ReportService.recordLandmarkVisit(userId, landmarkId)
	if questService ~= nil and type(questService.recordEvent) == "function" then
		pcall(questService.recordEvent, userId, "landmark_visit", landmarkId, 1)
	end
end)

remotes.GetExplorationBadges.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "GetExplorationBadges") then
		return {}
	end
	return ReportService.getExplorationBadges(player.UserId)
end

-- 4c. Wire Batch v3 remotes (School Schedule, Economy, Canteen, Uniforms)
remotes.GetSchoolSchedule.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "GetSchoolSchedule") then
		return nil
	end
	if schoolScheduleService ~= nil and type(schoolScheduleService.getState) == "function" then
		return schoolScheduleService.getState()
	end
	return nil
end

remotes.GetEconomyProfile.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "GetEconomyProfile") then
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
	if not allowBatchV4Invoke(player.UserId, "BuyCanteenItem") then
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
	if not allowBatchV4Invoke(player.UserId, "EquipUniform") then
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

local function validatePramukaExtraTable(extra: { [any]: any }): (boolean, { [string]: string }?)
	local sanitized: { [string]: string } = {}
	local count = 0
	for k, v in pairs(extra) do
		count += 1
		if count > 3 then
			return false, nil
		end
		if
			(k ~= "answer" and k ~= "morseAnswer" and k ~= "code")
			or type(v) ~= "string"
			or #v > 64
		then
			return false, nil
		end
		sanitized[k] = v
	end
	return true, sanitized
end

remotes.TriggerSchoolActivity.OnServerInvoke = function(player: Player, activityId: any, extra: any)
	if type(activityId) ~= "string" or #activityId == 0 or #activityId > 64 then
		return { ok = false, message = "Aktivitas tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "TriggerSchoolActivity") then
		return { ok = false, message = "Tunggu sebentar sebelum melakukan aktivitas lagi." }
	end

	if activityId == "upacara" then
		local rundownStarted = false
		if
			activityDirectorService ~= nil
			and type(activityDirectorService.startActivity) == "function"
		then
			local requestedMode = "lengkap"
			if extra == "ringkas" or extra == "lengkap" then
				requestedMode = extra
			elseif type(extra) == "table" then
				if extra.mode == "ringkas" or extra.mode == "lengkap" then
					requestedMode = extra.mode
				end
			end
			local okStart, startRes =
				pcall(activityDirectorService.startActivity, player, "upacara", requestedMode)
			rundownStarted = okStart and type(startRes) == "table" and startRes.ok == true
		end
		if ceremonyService == nil or type(ceremonyService.participate) ~= "function" then
			return { ok = false, message = "Layanan upacara belum tersedia." }
		end
		return ceremonyService.participate(player, rundownStarted)
	elseif activityId == "wudhu" or activityId == "shalat" then
		if worshipService == nil or type(worshipService.perform) ~= "function" then
			return { ok = false, message = "Layanan ibadah belum tersedia." }
		end
		return worshipService.perform(player, activityId)
	elseif activityId == "perpustakaan" then
		if extra ~= nil and (type(extra) ~= "string" or #extra > 64) then
			return { ok = false, message = "Parameter aktivitas tidak valid." }
		end
		if libraryService == nil or type(libraryService.borrowOrRead) ~= "function" then
			return { ok = false, message = "Layanan perpustakaan belum tersedia." }
		end
		return libraryService.borrowOrRead(player, extra)
	elseif activityId == "olahraga" or activityId == "pramuka" then
		local validatedExtra: any = nil
		if extra ~= nil then
			if type(extra) == "string" then
				if #extra > 64 then
					return { ok = false, message = "Parameter aktivitas tidak valid." }
				end
				validatedExtra = extra
			elseif activityId == "pramuka" and type(extra) == "table" then
				local okExtra, sanitized = validatePramukaExtraTable(extra)
				if not okExtra then
					return { ok = false, message = "Parameter aktivitas tidak valid." }
				end
				validatedExtra = sanitized
			else
				return { ok = false, message = "Parameter aktivitas tidak valid." }
			end
		end
		if scoutSportService == nil or type(scoutSportService.participate) ~= "function" then
			return { ok = false, message = "Layanan olahraga & pramuka belum tersedia." }
		end
		return scoutSportService.participate(player, activityId, validatedExtra)
	elseif activityId == "advance_slot" then
		if not isAdminOrStudio(player) then
			return { ok = false, message = "Aksi ini hanya untuk pengujian/admin." }
		end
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

local ALLOWED_RUNDOWN_ACTIVITIES: { [string]: boolean } = table.freeze({
	upacara = true,
	olahraga = true,
	pramuka = true,
	kantin = true,
	istirahat = true,
	shalat = true,
	perpustakaan = true,
	gotong_royong = true,
})

local ALLOWED_RUNDOWN_MODES: { [string]: boolean } = table.freeze({
	lengkap = true,
	ringkas = true,
})

local ALLOWED_RUNDOWN_ACTIONS: { [string]: boolean } = table.freeze({
	next = true,
	speed = true,
	toggle_speed = true,
	skip = true,
	stop = true,
})

remotes.StartActivityRundown.OnServerInvoke = function(player: Player, activityId: any, mode: any)
	if type(activityId) ~= "string" or not ALLOWED_RUNDOWN_ACTIVITIES[activityId] then
		return { ok = false, message = "Kegiatan rundown tidak valid." }
	end
	local safeMode: string? = nil
	if mode ~= nil then
		if type(mode) ~= "string" or not ALLOWED_RUNDOWN_MODES[mode] then
			return { ok = false, message = "Mode rundown tidak valid." }
		end
		safeMode = mode
	end
	if not allowBatchV4Invoke(player.UserId, "StartActivityRundown", 0.6) then
		return { ok = false, message = "Tunggu sebentar sebelum memulai kegiatan lagi." }
	end
	if
		activityDirectorService == nil
		or type(activityDirectorService.startActivity) ~= "function"
	then
		return { ok = false, message = "Layanan rundown kegiatan belum tersedia." }
	end
	return activityDirectorService.startActivity(player, activityId, safeMode)
end

remotes.ControlActivityRundown.OnServerInvoke = function(player: Player, action: any)
	if type(action) ~= "string" or not ALLOWED_RUNDOWN_ACTIONS[action] then
		return { ok = false, message = "Kontrol rundown tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "ControlActivityRundown", 0.35) then
		return { ok = false, message = "Tunggu sebentar sebelum menekan kontrol lagi." }
	end
	if activityDirectorService == nil or type(activityDirectorService.control) ~= "function" then
		return { ok = false, message = "Layanan rundown kegiatan belum tersedia." }
	end
	return activityDirectorService.control(player, action)
end

-- 4d. Wire Batch v4 Phase 2 remotes (Progression, Daily Login, Cosmetics)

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
	if cosmeticCatalogService == nil or type(cosmeticCatalogService.buyCosmetic) ~= "function" then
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
	if progressionService == nil or type(progressionService.claimDailyLogin) ~= "function" then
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
	if socialInviteService == nil or type(socialInviteService.recordInvitePrompt) ~= "function" then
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
	if type(themeId) ~= "string" or #themeId == 0 or #themeId > 64 then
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
	if adaptivePracticeService == nil or type(adaptivePracticeService.getStats) ~= "function" then
		return nil
	end
	return adaptivePracticeService.getStats(player, grade, subject)
end

-- 4k. Wire Batch v5 remotes & schedule sync (Living NPCs)
if
	npcLifeService ~= nil
	and type(npcLifeService.setSchoolHour) == "function"
	and schoolScheduleService ~= nil
	and type(schoolScheduleService.getState) == "function"
then
	local lastSyncedNpcHour: number? = nil
	local function syncNpcLifeHour(hour: any)
		if
			isFiniteNumber(hour)
			and (lastSyncedNpcHour == nil or math.abs(hour - lastSyncedNpcHour) >= 0.05)
		then
			lastSyncedNpcHour = hour
			local ok, err = pcall(npcLifeService.setSchoolHour, hour)
			if not ok then
				warn(
					string.format("[Server] NpcLifeService.setSchoolHour failed: %s", tostring(err))
				)
			end
		end
	end

	local initOk, initialState = pcall(schoolScheduleService.getState)
	if initOk and type(initialState) == "table" then
		syncNpcLifeHour(initialState.clockHour)
	end

	if type(schoolScheduleService.onSlotChanged) == "function" then
		schoolScheduleService.onSlotChanged(function(state: any)
			if type(state) == "table" then
				syncNpcLifeHour(state.clockHour)
			end
		end)
	end

	task.spawn(function()
		while task.wait(3) do
			local ok, state = pcall(schoolScheduleService.getState)
			if ok and type(state) == "table" then
				syncNpcLifeHour(state.clockHour)
			end
		end
	end)
end

remotes.GetNpcLifeSnapshot.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "GetNpcLifeSnapshot", 1.0) then
		return nil
	end
	if npcLifeService == nil then
		return {
			npcs = {},
			families = {},
			activeRigs = 0,
			totalNpcs = 0,
		}
	end
	local npcs = if type(npcLifeService.getSnapshots) == "function"
		then npcLifeService.getSnapshots()
		else {}
	local families = if type(npcLifeService.getFamiliesSummary) == "function"
		then npcLifeService.getFamiliesSummary()
		else {}
	local activeRigs = if type(npcLifeService.getActiveRigCount) == "function"
		then npcLifeService.getActiveRigCount()
		else 0
	local totalNpcs = if type(npcLifeService.getTotalNpcCount) == "function"
		then npcLifeService.getTotalNpcCount()
		else 0
	return {
		npcs = npcs,
		families = families,
		activeRigs = activeRigs,
		totalNpcs = totalNpcs,
	}
end

-- 4l. Wire Batch v5 Phase 6 remotes (Secret Missions)
remotes.GetSecretMissions.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "GetSecretMissions", 0.5) then
		return nil
	end
	if
		secretMissionService == nil
		or type(secretMissionService.getClientMissions) ~= "function"
	then
		return {
			missions = {},
			undiscoveredCount = 0,
			totalCount = 0,
		}
	end
	return secretMissionService.getClientMissions(player.UserId)
end

remotes.InspectSecretClue.OnServerInvoke = function(player: Player, clueId: any)
	if type(clueId) ~= "string" or #clueId == 0 or #clueId > 64 then
		return { ok = false, message = "ID petunjuk tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "InspectSecretClue", 0.5) then
		return { ok = false, message = "Tunggu sebentar sebelum memeriksa petunjuk lagi." }
	end
	if secretMissionService == nil or type(secretMissionService.inspectClue) ~= "function" then
		return { ok = false, message = "Layanan misi rahasia belum tersedia." }
	end
	return secretMissionService.inspectClue(player, clueId)
end

-- 4m. Wire Batch v5 Phase 7 remotes (Weather, Fishing, Gotong Royong)
remotes.GetWeatherState.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "GetWeatherState", 0.5) then
		return nil
	end
	if weatherService == nil or type(weatherService.getState) ~= "function" then
		return nil
	end
	return weatherService.getState()
end

remotes.FishingGetState.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "FishingGetState", 0.5) then
		return nil
	end
	if fishingService == nil or type(fishingService.getState) ~= "function" then
		return nil
	end
	return fishingService.getState(player.UserId)
end

local function unwrapOkPayload(ok: any, payload: any): { [string]: any }
	local isOk = ok == true
	if type(payload) == "table" then
		if payload.ok == nil then
			payload.ok = isOk
		end
		return payload
	end
	return { ok = isOk, message = tostring(payload or "") }
end

remotes.FishingCast.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "FishingCast", 0.5) then
		return { ok = false, message = "Tunggu sebentar sebelum melempar kail lagi." }
	end
	if fishingService == nil or type(fishingService.cast) ~= "function" then
		return { ok = false, message = "Layanan memancing belum tersedia." }
	end
	local ok, payload = fishingService.cast(player)
	return unwrapOkPayload(ok, payload)
end

remotes.FishingReel.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "FishingReel", 0.3) then
		return { ok = false, message = "Tunggu sebentar sebelum menarik kail lagi." }
	end
	if fishingService == nil or type(fishingService.reel) ~= "function" then
		return { ok = false, message = "Layanan memancing belum tersedia." }
	end
	local ok, payload = fishingService.reel(player)
	return unwrapOkPayload(ok, payload)
end

remotes.FishingSellAll.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "FishingSellAll", 0.5) then
		return { ok = false, message = "Tunggu sebentar sebelum menjual ikan lagi." }
	end
	if fishingService == nil or type(fishingService.sellAll) ~= "function" then
		return { ok = false, message = "Layanan memancing belum tersedia." }
	end
	local ok, payload = fishingService.sellAll(player)
	return unwrapOkPayload(ok, payload)
end

remotes.FishingBuyRod.OnServerInvoke = function(player: Player, rodId: any)
	if not allowBatchV4Invoke(player.UserId, "FishingBuyRod", 0.6) then
		return { ok = false, message = "Tunggu sebentar sebelum membeli joran lagi." }
	end
	if type(rodId) ~= "string" or #rodId == 0 or #rodId > 32 then
		return { ok = false, message = "ID joran tidak valid." }
	end
	if fishingService == nil or type(fishingService.buyRod) ~= "function" then
		return { ok = false, message = "Layanan memancing belum tersedia." }
	end
	return unwrapOkPayload(fishingService.buyRod(player, rodId))
end

remotes.GotongRoyongAction.OnServerInvoke = function(player: Player, propId: any)
	if propId ~= nil and (type(propId) ~= "string" or #propId > 64) then
		return { ok = false, message = "Aksi gotong royong tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "GotongRoyongAction", 0.4) then
		return { ok = false, message = "Tunggu sebentar sebelum beraksi lagi." }
	end
	if gotongRoyongService == nil then
		return { ok = false, message = "Layanan gotong royong belum tersedia." }
	end
	if propId == nil or propId == "" or propId == "status" then
		if type(gotongRoyongService.getState) ~= "function" then
			return { ok = false, message = "Layanan gotong royong belum tersedia." }
		end
		return gotongRoyongService.getState(player.UserId)
	elseif propId == "start" then
		if not isAdminOrStudio(player) then
			return { ok = false, message = "Aksi ini hanya untuk pengujian/admin." }
		end
		if type(gotongRoyongService.startEvent) ~= "function" then
			return { ok = false, message = "Layanan gotong royong belum tersedia." }
		end
		local started = gotongRoyongService.startEvent(player.UserId) == true
		return { ok = started, state = gotongRoyongService.getState(player.UserId) }
	end
	if type(gotongRoyongService.performAction) ~= "function" then
		return { ok = false, message = "Layanan gotong royong belum tersedia." }
	end
	local ok, payload = gotongRoyongService.performAction(player, propId)
	return unwrapOkPayload(ok, payload)
end

-- 4n. Wire Batch v5 Phase 8 remotes (Clubs)
remotes.ClubGetState.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "ClubGetState", 0.5) then
		return nil
	end
	if clubService == nil or type(clubService.getState) ~= "function" then
		return nil
	end
	return clubService.getState(player.UserId)
end

remotes.ClubJoin.OnServerInvoke = function(player: Player, clubId: any)
	if type(clubId) ~= "string" or #clubId == 0 or #clubId > 32 then
		return { ok = false, message = "ID klub tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "ClubJoin", 1.0) then
		return { ok = false, message = "Tunggu sebentar sebelum bergabung klub lagi." }
	end
	if clubService == nil or type(clubService.joinClub) ~= "function" then
		return { ok = false, message = "Layanan klub belum tersedia." }
	end
	local ok, payload = clubService.joinClub(player, clubId)
	return unwrapOkPayload(ok, payload)
end

remotes.ClubGetLeaderboard.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "ClubGetLeaderboard", 1.0) then
		return {}
	end
	if clubService == nil or type(clubService.getLeaderboard) ~= "function" then
		return {}
	end
	return clubService.getLeaderboard()
end

-- 4o. Wire Batch v5 Phase 9 remotes (Mini-Games)
remotes.MiniGameStart.OnServerInvoke = function(player: Player, gameId: any, grade: any)
	if type(gameId) ~= "string" or #gameId == 0 or #gameId > 32 then
		return { ok = false, message = "ID mini-game tidak valid." }
	end
	if grade ~= nil and (not isFiniteNumber(grade) or grade < 1 or grade > 6) then
		return { ok = false, message = "Kelas harus antara 1 sampai 6." }
	end
	if not allowBatchV4Invoke(player.UserId, "MiniGameStart", 0.8) then
		return { ok = false, message = "Tunggu sebentar sebelum memulai mini-game lagi." }
	end
	if miniGameService == nil or type(miniGameService.startSession) ~= "function" then
		return { ok = false, message = "Layanan mini-game belum tersedia." }
	end
	local ok, payload = miniGameService.startSession(player, gameId, grade)
	return unwrapOkPayload(ok, payload)
end

remotes.MiniGameSubmit.OnServerInvoke = function(player: Player, sessionId: any, optionIndex: any)
	if type(sessionId) ~= "string" or #sessionId == 0 or #sessionId > 64 then
		return { ok = false, message = "ID sesi mini-game tidak valid." }
	end
	if not isFiniteNumber(optionIndex) or optionIndex < 0 or optionIndex > 3 then
		return { ok = false, message = "Pilihan jawaban tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "MiniGameSubmit", 0.4) then
		return { ok = false, message = "Tunggu sebentar sebelum mengirim jawaban lagi." }
	end
	if miniGameService == nil or type(miniGameService.submitAnswer) ~= "function" then
		return { ok = false, message = "Layanan mini-game belum tersedia." }
	end
	local ok, payload = miniGameService.submitAnswer(player, sessionId, optionIndex)
	return unwrapOkPayload(ok, payload)
end

remotes.MiniGameGetStats.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "MiniGameGetStats", 0.5) then
		return {}
	end
	if miniGameService == nil or type(miniGameService.getStats) ~= "function" then
		return {}
	end
	return miniGameService.getStats(player.UserId)
end

-- 4p. Wire Batch v6 Fase 5 remotes (Farm)
remotes.FarmGetState.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "FarmGetState", 0.5) then
		return nil
	end
	if farmService == nil or type(farmService.getState) ~= "function" then
		return nil
	end
	return farmService.getState(player.UserId)
end

remotes.FarmPlant.OnServerInvoke = function(player: Player, plotIndex: any, cropId: any)
	if
		not isFiniteNumber(plotIndex)
		or plotIndex < 1
		or plotIndex > 6
		or plotIndex ~= math.floor(plotIndex)
	then
		return { ok = false, message = "Nomor petak harus bilangan bulat antara 1 sampai 6." }
	end
	if type(cropId) ~= "string" or #cropId == 0 or #cropId > 32 then
		return { ok = false, message = "ID tanaman tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "FarmPlant", 0.5) then
		return { ok = false, message = "Tunggu sebentar sebelum menanam lagi." }
	end
	if farmService == nil or type(farmService.plant) ~= "function" then
		return { ok = false, message = "Layanan kebun belum tersedia." }
	end
	local ok, payload = farmService.plant(player, plotIndex, cropId)
	return unwrapOkPayload(ok, payload)
end

remotes.FarmWater.OnServerInvoke = function(player: Player, plotIndex: any)
	if
		not isFiniteNumber(plotIndex)
		or plotIndex < 1
		or plotIndex > 6
		or plotIndex ~= math.floor(plotIndex)
	then
		return { ok = false, message = "Nomor petak harus bilangan bulat antara 1 sampai 6." }
	end
	if not allowBatchV4Invoke(player.UserId, "FarmWater", 0.4) then
		return { ok = false, message = "Tunggu sebentar sebelum menyiram lagi." }
	end
	if farmService == nil or type(farmService.water) ~= "function" then
		return { ok = false, message = "Layanan kebun belum tersedia." }
	end
	local ok, payload = farmService.water(player, plotIndex)
	return unwrapOkPayload(ok, payload)
end

remotes.FarmHarvest.OnServerInvoke = function(player: Player, plotIndex: any)
	if
		not isFiniteNumber(plotIndex)
		or plotIndex < 1
		or plotIndex > 6
		or plotIndex ~= math.floor(plotIndex)
	then
		return { ok = false, message = "Nomor petak harus bilangan bulat antara 1 sampai 6." }
	end
	if not allowBatchV4Invoke(player.UserId, "FarmHarvest", 0.4) then
		return { ok = false, message = "Tunggu sebentar sebelum memanen lagi." }
	end
	if farmService == nil or type(farmService.harvest) ~= "function" then
		return { ok = false, message = "Layanan kebun belum tersedia." }
	end
	local ok, payload = farmService.harvest(player, plotIndex)
	return unwrapOkPayload(ok, payload)
end

remotes.FarmSell.OnServerInvoke = function(player: Player, cropId: any, qty: any)
	if cropId ~= nil and (type(cropId) ~= "string" or #cropId > 32) then
		return { ok = false, message = "ID tanaman tidak valid." }
	end
	if
		qty ~= nil and (not isFiniteNumber(qty) or qty < 1 or qty > 200 or qty ~= math.floor(qty))
	then
		return { ok = false, message = "Jumlah jual harus bilangan bulat antara 1 sampai 200." }
	end
	if not allowBatchV4Invoke(player.UserId, "FarmSell", 0.5) then
		return { ok = false, message = "Tunggu sebentar sebelum menjual hasil panen lagi." }
	end
	if farmService == nil or type(farmService.sell) ~= "function" then
		return { ok = false, message = "Layanan kebun belum tersedia." }
	end
	local ok, payload = farmService.sell(player, cropId, qty)
	return unwrapOkPayload(ok, payload)
end

-- 4q. Wire Batch v6 Fase 6 remotes (Koperasi)
remotes.KoperasiGetCatalog.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "KoperasiGetCatalog", 0.5) then
		return nil
	end
	if koperasiService == nil or type(koperasiService.getCatalog) ~= "function" then
		return nil
	end
	return koperasiService.getCatalog(player.UserId)
end

remotes.KoperasiBuy.OnServerInvoke = function(player: Player, itemId: any)
	if type(itemId) ~= "string" or #itemId == 0 or #itemId > 48 then
		return { ok = false, message = "ID barang tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "KoperasiBuy", 0.6) then
		return { ok = false, message = "Tunggu sebentar sebelum membeli barang lagi." }
	end
	if koperasiService == nil or type(koperasiService.buy) ~= "function" then
		return { ok = false, message = "Layanan koperasi belum tersedia." }
	end
	local ok, payload = koperasiService.buy(player, itemId)
	return unwrapOkPayload(ok, payload)
end

remotes.KoperasiEquip.OnServerInvoke = function(player: Player, itemId: any)
	if itemId ~= nil and (type(itemId) ~= "string" or #itemId > 48) then
		return { ok = false, message = "ID barang tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "KoperasiEquip", 0.4) then
		return { ok = false, message = "Tunggu sebentar sebelum memakai barang lagi." }
	end
	if koperasiService == nil or type(koperasiService.equip) ~= "function" then
		return { ok = false, message = "Layanan koperasi belum tersedia." }
	end
	local ok, payload = koperasiService.equip(player, itemId)
	return unwrapOkPayload(ok, payload)
end

-- 4r. Wire Batch v6 Fase 7 remotes (Kitchen)
remotes.KitchenGetRecipes.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "KitchenGetRecipes", 0.5) then
		return nil
	end
	if kitchenService == nil or type(kitchenService.getRecipes) ~= "function" then
		return nil
	end
	return kitchenService.getRecipes(player.UserId)
end

remotes.KitchenCook.OnServerInvoke = function(player: Player, recipeId: any)
	if type(recipeId) ~= "string" or #recipeId == 0 or #recipeId > 48 then
		return { ok = false, message = "ID resep tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "KitchenCook", 0.6) then
		return { ok = false, message = "Tunggu sebentar sebelum memasak lagi." }
	end
	if kitchenService == nil or type(kitchenService.cook) ~= "function" then
		return { ok = false, message = "Layanan dapur belum tersedia." }
	end
	local ok, payload = kitchenService.cook(player, recipeId)
	return unwrapOkPayload(ok, payload)
end

remotes.KitchenEatOrSell.OnServerInvoke = function(
	player: Player,
	recipeId: any,
	mode: any,
	qty: any
)
	if type(recipeId) ~= "string" or #recipeId == 0 or #recipeId > 48 then
		return { ok = false, message = "ID resep tidak valid." }
	end
	if mode ~= "eat" and mode ~= "sell" then
		return { ok = false, message = "Mode aksi tidak valid." }
	end
	if
		qty ~= nil and (not isFiniteNumber(qty) or qty < 1 or qty > 200 or qty ~= math.floor(qty))
	then
		return { ok = false, message = "Jumlah harus bilangan bulat antara 1 sampai 200." }
	end
	if not allowBatchV4Invoke(player.UserId, "KitchenEatOrSell", 0.5) then
		return { ok = false, message = "Tunggu sebentar sebelum mencoba lagi." }
	end
	if kitchenService == nil or type(kitchenService.eatOrSell) ~= "function" then
		return { ok = false, message = "Layanan dapur belum tersedia." }
	end
	local ok, payload = kitchenService.eatOrSell(player, recipeId, mode, qty)
	return unwrapOkPayload(ok, payload)
end

-- 4s. Wire Batch v6 Fase 8 remotes (Delivery, Village Hall, Playground)
remotes.DeliveryGetJob.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "DeliveryGetJob", 0.5) then
		return nil
	end
	if deliveryService == nil or type(deliveryService.getJob) ~= "function" then
		return nil
	end
	return deliveryService.getJob(player.UserId)
end

remotes.DeliveryAccept.OnServerInvoke = function(player: Player, jobId: any)
	if jobId ~= nil and (type(jobId) ~= "string" or #jobId > 48) then
		return { ok = false, message = "ID pekerjaan antar tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "DeliveryAccept", 0.5) then
		return { ok = false, message = "Tunggu sebentar sebelum menerima pekerjaan lagi." }
	end
	if deliveryService == nil or type(deliveryService.accept) ~= "function" then
		return { ok = false, message = "Layanan antar barang belum tersedia." }
	end
	local ok, payload = deliveryService.accept(player, jobId)
	return unwrapOkPayload(ok, payload)
end

remotes.DeliveryComplete.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "DeliveryComplete", 0.5) then
		return { ok = false, message = "Tunggu sebentar sebelum menyelesaikan antaran lagi." }
	end
	if deliveryService == nil or type(deliveryService.complete) ~= "function" then
		return { ok = false, message = "Layanan antar barang belum tersedia." }
	end
	local ok, payload = deliveryService.complete(player)
	return unwrapOkPayload(ok, payload)
end

remotes.DeliveryCancel.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "DeliveryCancel", 0.5) then
		return { ok = false, message = "Tunggu sebentar sebelum membatalkan antaran lagi." }
	end
	if deliveryService == nil or type(deliveryService.cancel) ~= "function" then
		return { ok = false, message = "Layanan antar barang belum tersedia." }
	end
	local ok, payload = deliveryService.cancel(player)
	return unwrapOkPayload(ok, payload)
end

remotes.VillageHallGetInfo.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "VillageHallGetInfo", 0.6) then
		return nil
	end
	local scheduleHint = ""
	if schoolScheduleService ~= nil and type(schoolScheduleService.getState) == "function" then
		local ok, sched = pcall(schoolScheduleService.getState)
		if ok and type(sched) == "table" and type(sched.slotLabel) == "string" then
			scheduleHint = if type(sched.clockText) == "string" and sched.clockText ~= ""
				then string.format("%s (%s)", sched.slotLabel, sched.clockText)
				else sched.slotLabel
		end
	end
	local activeWeather: any = nil
	if weatherService ~= nil and type(weatherService.getState) == "function" then
		local ok, weather = pcall(weatherService.getState)
		if ok then
			activeWeather = weather
		end
	end
	local totalNpcs = 0
	if npcLifeService ~= nil and type(npcLifeService.getTotalNpcCount) == "function" then
		local ok, count = pcall(npcLifeService.getTotalNpcCount)
		if ok and isFiniteNumber(count) then
			totalNpcs = count
		end
	end
	local deliveryState: any = nil
	if deliveryService ~= nil and type(deliveryService.getJob) == "function" then
		local ok, state = pcall(deliveryService.getJob, player.UserId)
		if ok then
			deliveryState = state
		end
	end
	return {
		title = "Balai Dusun Cimpon",
		scheduleHint = scheduleHint,
		activeWeather = activeWeather,
		totalNpcs = totalNpcs,
		deliveryState = deliveryState,
	}
end

remotes.PlaygroundAction.OnServerInvoke = function(
	player: Player,
	gameType: any,
	timingQuality: any
)
	if gameType ~= nil and (type(gameType) ~= "string" or #gameType > 32) then
		return { ok = false, message = "Jenis permainan tidak valid." }
	end
	if
		timingQuality ~= nil
		and (not isFiniteNumber(timingQuality) or timingQuality < 0 or timingQuality > 1)
	then
		return { ok = false, message = "Kualitas waktu harus antara 0 sampai 1." }
	end
	if not allowBatchV4Invoke(player.UserId, "PlaygroundAction", 0.5) then
		return { ok = false, message = "Tunggu sebentar sebelum bermain lagi." }
	end
	if playgroundService == nil or type(playgroundService.performAction) ~= "function" then
		return { ok = false, message = "Layanan taman bermain belum tersedia." }
	end
	local ok, payload = playgroundService.performAction(player, gameType, timingQuality)
	return unwrapOkPayload(ok, payload)
end

-- 4t. Wire Batch v7 Fase 4 remotes (NPC Memory)
remotes.GetNpcMemory.OnServerInvoke = function(player: Player, npcId: any)
	if npcId ~= nil and (type(npcId) ~= "string" or #npcId > 48) then
		return nil
	end
	if not allowBatchV4Invoke(player.UserId, "GetNpcMemory", 0.5) then
		return nil
	end
	if npcMemoryService == nil then
		return nil
	end
	if npcId ~= nil and npcId ~= "" then
		if type(npcMemoryService.getMemory) ~= "function" then
			return nil
		end
		return npcMemoryService.getMemory(player.UserId, npcId)
	end
	if type(npcMemoryService.getAllMemories) ~= "function" then
		return nil
	end
	return npcMemoryService.getAllMemories(player.UserId)
end

remotes.GiftNpcItem.OnServerInvoke = function(
	player: Player,
	npcId: any,
	itemType: any,
	itemId: any
)
	if type(npcId) ~= "string" or #npcId == 0 or #npcId > 48 then
		return { ok = false, message = "ID NPC tidak valid." }
	end
	if itemType ~= "crop" and itemType ~= "dish" and itemType ~= "fish" then
		return { ok = false, message = "Jenis barang hadiah tidak valid." }
	end
	if type(itemId) ~= "string" or #itemId == 0 or #itemId > 48 then
		return { ok = false, message = "ID barang hadiah tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "GiftNpcItem", 0.6) then
		return { ok = false, message = "Tunggu sebentar sebelum memberi hadiah lagi." }
	end
	if npcMemoryService == nil or type(npcMemoryService.giveGift) ~= "function" then
		return { ok = false, message = "Layanan memori NPC belum tersedia." }
	end
	local ok, payload = npcMemoryService.giveGift(player, npcId, itemType, itemId)
	return unwrapOkPayload(ok, payload)
end

remotes.NpcBirthdayClaim.OnServerInvoke = function(player: Player, npcId: any)
	if type(npcId) ~= "string" or #npcId == 0 or #npcId > 48 then
		return { ok = false, message = "ID NPC tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "NpcBirthdayClaim", 0.6) then
		return { ok = false, message = "Tunggu sebentar sebelum mengklaim ulang tahun lagi." }
	end
	if npcMemoryService == nil or type(npcMemoryService.claimBirthday) ~= "function" then
		return { ok = false, message = "Layanan memori NPC belum tersedia." }
	end
	local ok, payload = npcMemoryService.claimBirthday(player, npcId)
	return unwrapOkPayload(ok, payload)
end

-- 4u. Wire Batch v7 Fase 5 remotes (Village Newspaper)
remotes.GetNewspaper.OnServerInvoke = function(player: Player, markRead: any)
	if markRead ~= nil and type(markRead) ~= "boolean" then
		return { ok = false, message = "Parameter koran tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "GetNewspaper", 0.5) then
		return { ok = false, message = "Tunggu sebentar sebelum membuka koran lagi." }
	end
	if newspaperService == nil then
		return { ok = false, message = "Layanan koran dusun belum tersedia." }
	end
	if markRead == true and type(newspaperService.readEdition) == "function" then
		local ok, payload = newspaperService.readEdition(player)
		return unwrapOkPayload(ok, payload)
	end
	if type(newspaperService.getCurrentEdition) == "function" then
		return { ok = true, edition = newspaperService.getCurrentEdition(player.UserId) }
	end
	return { ok = false, message = "Layanan koran dusun belum tersedia." }
end

remotes.ClaimNewspaperClue.OnServerInvoke = function(player: Player, articleId: any)
	if type(articleId) ~= "string" or #articleId == 0 or #articleId > 64 then
		return { ok = false, message = "ID artikel tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "ClaimNewspaperClue", 0.6) then
		return { ok = false, message = "Tunggu sebentar sebelum mengklaim petunjuk lagi." }
	end
	if newspaperService == nil or type(newspaperService.claimClue) ~= "function" then
		return { ok = false, message = "Layanan koran dusun belum tersedia." }
	end
	local ok, payload = newspaperService.claimClue(player, articleId)
	return unwrapOkPayload(ok, payload)
end

-- 4v. Wire Batch v7 Fase 6 remotes (Village Drama)
remotes.GetVillageDrama.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "GetVillageDrama", 0.5) then
		return { ok = false, message = "Tunggu sebentar sebelum memuat kegiatan warga lagi." }
	end
	if villageDramaService == nil or type(villageDramaService.getState) ~= "function" then
		return { ok = false, message = "Layanan kegiatan warga belum tersedia." }
	end
	return { ok = true, event = villageDramaService.getState(player.UserId) }
end

remotes.JoinVillageDrama.OnServerInvoke = function(player: Player, propId: any)
	if propId ~= nil and (type(propId) ~= "string" or #propId > 48) then
		return { ok = false, message = "ID objek kegiatan tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "JoinVillageDrama", 0.8) then
		return { ok = false, message = "Tunggu sebentar sebelum bergabung kegiatan lagi." }
	end
	if villageDramaService == nil or type(villageDramaService.joinDrama) ~= "function" then
		return { ok = false, message = "Layanan kegiatan warga belum tersedia." }
	end
	local ok, payload = villageDramaService.joinDrama(player, propId)
	return unwrapOkPayload(ok, payload)
end

-- 4w. Wire Batch v7 Fase 7 remotes (Village Mail, Village Hall State, Secret v7 Sync)
remotes.GetVillageMail.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "GetVillageMail", 0.5) then
		return { ok = false, message = "Tunggu sebentar sebelum membuka kotak surat lagi." }
	end
	if villageMailService == nil or type(villageMailService.getInbox) ~= "function" then
		return { ok = false, message = "Layanan surat dusun belum tersedia." }
	end
	return { ok = true, data = villageMailService.getInbox(player.UserId) }
end

remotes.SendVillageMail.OnServerInvoke = function(
	player: Player,
	targetType: any,
	targetId: any,
	presetId: any
)
	if targetType ~= "npc" and targetType ~= "player" then
		return { ok = false, message = "Jenis penerima surat tidak valid." }
	end
	if type(targetId) ~= "string" or #targetId == 0 or #targetId > 48 then
		return { ok = false, message = "ID penerima surat tidak valid." }
	end
	if type(presetId) ~= "string" or #presetId == 0 or #presetId > 48 then
		return { ok = false, message = "Preset pesan surat tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "SendVillageMail", 1.0) then
		return { ok = false, message = "Tunggu sebentar sebelum mengirim surat lagi." }
	end
	if villageMailService == nil or type(villageMailService.sendMail) ~= "function" then
		return { ok = false, message = "Layanan surat dusun belum tersedia." }
	end
	local ok, payload = villageMailService.sendMail(player, targetType, targetId, presetId)
	return unwrapOkPayload(ok, payload)
end

remotes.ClaimMailReward.OnServerInvoke = function(player: Player, mailId: any)
	if type(mailId) ~= "string" or #mailId == 0 or #mailId > 64 then
		return { ok = false, message = "ID surat tidak valid." }
	end
	if not allowBatchV4Invoke(player.UserId, "ClaimMailReward", 0.6) then
		return { ok = false, message = "Tunggu sebentar sebelum mengklaim hadiah lagi." }
	end
	if villageMailService == nil or type(villageMailService.claimMailReward) ~= "function" then
		return { ok = false, message = "Layanan surat dusun belum tersedia." }
	end
	local ok, payload = villageMailService.claimMailReward(player, mailId)
	return unwrapOkPayload(ok, payload)
end

remotes.GetVillageHallState.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "GetVillageHallState", 0.5) then
		return { ok = false, message = "Tunggu sebentar sebelum memuat balai dusun lagi." }
	end
	local newspaper: any = nil
	if newspaperService ~= nil and type(newspaperService.getEditionSummary) == "function" then
		local ok, res = pcall(newspaperService.getEditionSummary)
		if ok then
			newspaper = res
		end
	end
	local drama: any = nil
	if villageDramaService ~= nil and type(villageDramaService.getSummary) == "function" then
		local ok, res = pcall(villageDramaService.getSummary)
		if ok then
			drama = res
		end
	end
	local mail: any = nil
	if villageMailService ~= nil and type(villageMailService.getSummary) == "function" then
		local ok, res = pcall(villageMailService.getSummary, player.UserId)
		if ok then
			mail = res
		end
	end
	local secret: any = nil
	if secretMissionService ~= nil and type(secretMissionService.syncV7Progress) == "function" then
		local ok, res = pcall(secretMissionService.syncV7Progress, player.UserId)
		if ok then
			secret = res
		end
	end
	return {
		ok = true,
		newspaper = newspaper,
		drama = drama,
		mail = mail,
		secret = secret,
	}
end

remotes.SecretV7Sync.OnServerInvoke = function(player: Player)
	if not allowBatchV4Invoke(player.UserId, "SecretV7Sync", 0.6) then
		return { ok = false, message = "Tunggu sebentar sebelum menyinkronkan misi lagi." }
	end
	local progress = if secretMissionService ~= nil
			and type(secretMissionService.syncV7Progress) == "function"
		then secretMissionService.syncV7Progress(player.UserId)
		else nil
	local missions = nil
	if secretMissionService ~= nil then
		if type(secretMissionService.getClientMissions) == "function" then
			missions = secretMissionService.getClientMissions(player.UserId)
		elseif type(secretMissionService.getMissions) == "function" then
			missions = secretMissionService.getMissions(player.UserId)
		end
	end
	return {
		ok = true,
		progress = progress,
		missions = missions,
	}
end

Players.PlayerRemoving:Connect(function(player: Player)
	lastLandmarkVisitAt[player.UserId] = nil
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
