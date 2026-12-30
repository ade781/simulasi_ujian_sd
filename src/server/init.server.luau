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
local economyService = startOptionalService("EconomyService")
local uniformService = startOptionalService("UniformService")
local canteenService = startOptionalService("CanteenService")
local ceremonyService = startOptionalService("CeremonyService", mapRoot)
local worshipService = startOptionalService("WorshipService", mapRoot)
local libraryService = startOptionalService("LibraryService", mapRoot)
local scoutSportService = startOptionalService("ScoutSportService", mapRoot)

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
	if
		ok == true
		and uniformService ~= nil
		and type(uniformService.applyUniform) == "function"
	then
		pcall(uniformService.applyUniform, player, uniformId)
	end
	return { ok = ok == true, message = message, profile = profile }
end

remotes.TriggerSchoolActivity.OnServerInvoke = function(
	player: Player,
	activityId: any,
	extra: any
)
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

Players.PlayerRemoving:Connect(function(player: Player)
	lastLandmarkVisitAt[player.UserId] = nil
	lastBatchV3InvokeAt[player.UserId] = nil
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
