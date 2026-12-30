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

Players.PlayerRemoving:Connect(function(player: Player)
	lastLandmarkVisitAt[player.UserId] = nil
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
