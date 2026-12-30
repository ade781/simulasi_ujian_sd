--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))

type WorshipActionType = "wudhu" | "shalat"

type EconomyServiceLike = {
	awardActivity: (
		userId: number,
		activityId: string,
		coins: number,
		stars: number,
		cooldownSeconds: number?
	) -> Types.ActivityRewardResult,
}

type ReportServiceLike = {
	recordSchoolActivityBadge: ((userId: number, badgeId: string) -> boolean)?,
}

type QuestServiceLike = {
	recordEvent: (
		userId: number,
		eventType: string,
		filterValue: string?,
		amount: number?
	) -> number,
}

type ClubServiceLike = {
	addPoints: (userId: number, amount: number, reason: string) -> any,
}

local WUDHU_ACTIVITY_ID = "worship_wudhu"
local SHALAT_ACTIVITY_ID = "worship_shalat"
local WORSHIP_BADGE_ID = "rajin_ibadah"

local WUDHU_COINS = 5
local WUDHU_STARS = 0
local WUDHU_COOLDOWN_SECONDS = 30

local SHALAT_WUDHU_COINS = 15
local SHALAT_WUDHU_STARS = 2
local SHALAT_NO_WUDHU_COINS = 10
local SHALAT_NO_WUDHU_STARS = 1
local SHALAT_COOLDOWN_SECONDS = 60
local CLUB_POINTS_WORSHIP = 6

local PROMPT_ACTIVATION_DISTANCE = 12
local PROMPT_NAME_PREFIX = "WorshipPrompt_"

local WorshipService = {}

local wudhuState: { [number]: boolean } = {}
local promptConns: { RBXScriptConnection } = {}
local createdPrompts: { ProximityPrompt } = {}
local playerRemovingConn: RBXScriptConnection? = nil
local cachedEconomyService: EconomyServiceLike? = nil
local cachedReportService: ReportServiceLike? = nil
local cachedQuestService: QuestServiceLike? = nil
local cachedClubService: ClubServiceLike? = nil

local function makeErrorResult(message: string): Types.ActivityRewardResult
	return {
		ok = false,
		message = message,
		coinsAdded = 0,
		starsAdded = 0,
		totalCoins = 0,
		totalStars = 0,
	}
end

local function safeRequireSibling(moduleName: string): any
	local parent = script.Parent
	if parent == nil then
		return nil
	end

	local moduleInst = parent:FindFirstChild(moduleName)
	if moduleInst == nil or not moduleInst:IsA("ModuleScript") then
		return nil
	end

	local ok, loaded = pcall(require, moduleInst)
	if not ok or type(loaded) ~= "table" then
		warn(
			string.format("[WorshipService] Failed to require %s: %s", moduleName, tostring(loaded))
		)
		return nil
	end

	return loaded
end

local function getEconomyService(): EconomyServiceLike?
	if cachedEconomyService ~= nil then
		return cachedEconomyService
	end

	local loaded = safeRequireSibling("EconomyService")
	if loaded ~= nil and type(loaded.awardActivity) == "function" then
		cachedEconomyService = loaded :: EconomyServiceLike
		return cachedEconomyService
	end

	return nil
end

local function getReportService(): ReportServiceLike?
	if cachedReportService ~= nil then
		return cachedReportService
	end

	local loaded = safeRequireSibling("ReportService")
	if loaded ~= nil then
		cachedReportService = loaded :: ReportServiceLike
		return cachedReportService
	end

	return nil
end

local function recordQuestEvent(
	userId: number,
	eventType: string,
	filterValue: string?,
	amount: number?
): ()
	local questService = cachedQuestService
	if questService == nil then
		local loaded = safeRequireSibling("QuestService")
		if loaded == nil or type(loaded.recordEvent) ~= "function" then
			return
		end
		questService = loaded :: QuestServiceLike
		cachedQuestService = questService
	end

	local ok, err = pcall(questService.recordEvent, userId, eventType, filterValue, amount)
	if not ok then
		warn(string.format("[WorshipService] recordEvent failed: %s", tostring(err)))
	end
end

local function recordClubPoints(userId: number, amount: number, reason: string): ()
	local clubService = cachedClubService
	if clubService == nil then
		local loaded = safeRequireSibling("ClubService")
		if loaded == nil or type(loaded.addPoints) ~= "function" then
			return
		end
		clubService = loaded :: ClubServiceLike
		cachedClubService = clubService
	end

	local ok, err = pcall(clubService.addPoints, userId, amount, reason)
	if not ok then
		warn(string.format("[WorshipService] ClubService.addPoints failed: %s", tostring(err)))
	end
end

local function parseActionType(raw: any): WorshipActionType?
	if type(raw) ~= "string" then
		return nil
	end
	local lower = string.lower(raw)
	if lower == "wudhu" then
		return "wudhu"
	elseif lower == "shalat" then
		return "shalat"
	end
	return nil
end

local function resolvePromptHost(inst: Instance): BasePart?
	if inst:IsA("BasePart") then
		return inst
	end
	if inst:IsA("Model") then
		if inst.PrimaryPart ~= nil then
			return inst.PrimaryPart
		end
		return inst:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function getBuildingScope(inst: Instance, mapRoot: Folder): string
	local current: Instance? = inst
	while current ~= nil and current ~= mapRoot do
		local lower = string.lower(current.Name)
		if string.find(lower, "masjiddarussalam", 1, true) ~= nil then
			return "masjid"
		end
		if string.find(lower, "mushola", 1, true) ~= nil then
			return "mushola"
		end
		current = current.Parent
	end
	return "other"
end

local function matchFallbackAction(inst: Instance): WorshipActionType?
	local name = inst.Name
	if string.find(name, "W1_Wudhu", 1, true) ~= nil then
		return "wudhu"
	end
	if
		string.find(name, "PrayerCarpet", 1, true) ~= nil
		or string.find(name, "Mihrab", 1, true) ~= nil
		or string.find(name, "Mushola", 1, true) ~= nil
	then
		return "shalat"
	end
	return nil
end

local function attachWorshipPrompt(host: BasePart, actionType: WorshipActionType): ()
	local promptName = PROMPT_NAME_PREFIX .. actionType
	local existing = host:FindFirstChild(promptName)
	local prompt: ProximityPrompt

	if existing ~= nil and existing:IsA("ProximityPrompt") then
		prompt = existing
	else
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = promptName
		if actionType == "wudhu" then
			prompt.ActionText = "Ambil Wudhu"
			prompt.ObjectText = "Tempat Wudhu"
		else
			prompt.ActionText = "Shalat Berjamaah"
			prompt.ObjectText = "Mushola / Masjid"
		end
		prompt.MaxActivationDistance = PROMPT_ACTIVATION_DISTANCE
		prompt.HoldDuration = 0
		prompt.RequiresLineOfSight = false
		prompt:SetAttribute("WorshipAction", actionType)
		prompt.Parent = host
		table.insert(createdPrompts, prompt)
	end

	local conn = prompt.Triggered:Connect(function(player: Player)
		WorshipService.perform(player, actionType)
	end)
	table.insert(promptConns, conn)
end

local function recordWorshipBadge(userId: number): ()
	local reportService = getReportService()
	if reportService == nil then
		return
	end
	local recordFn = reportService.recordSchoolActivityBadge
	if type(recordFn) ~= "function" then
		return
	end
	local ok, err = pcall(recordFn, userId, WORSHIP_BADGE_ID)
	if not ok then
		warn(string.format("[WorshipService] recordSchoolActivityBadge failed: %s", tostring(err)))
	end
end

function WorshipService.hasWudhu(userId: number): boolean
	if type(userId) ~= "number" or userId ~= userId then
		return false
	end
	return wudhuState[userId] == true
end

function WorshipService.perform(player: Player, actionId: string): Types.ActivityRewardResult
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return makeErrorResult("Pemain tidak valid.")
	end

	local actionType = parseActionType(actionId)
	if actionType == nil then
		return makeErrorResult("Aksi ibadah tidak dikenali.")
	end

	local userId = player.UserId
	local economy = getEconomyService()

	if actionType == "wudhu" then
		wudhuState[userId] = true

		if economy == nil then
			return makeErrorResult("Layanan ekonomi belum tersedia.")
		end

		local ok, rawResult = pcall(
			economy.awardActivity,
			userId,
			WUDHU_ACTIVITY_ID,
			WUDHU_COINS,
			WUDHU_STARS,
			WUDHU_COOLDOWN_SECONDS
		)
		if not ok or type(rawResult) ~= "table" then
			warn(
				string.format(
					"[WorshipService] awardActivity(wudhu) failed: %s",
					tostring(rawResult)
				)
			)
			return makeErrorResult("Gagal memberikan hadiah wudhu.")
		end

		local result = rawResult :: Types.ActivityRewardResult
		if result.ok then
			recordQuestEvent(userId, "worship", actionType, 1)
			recordClubPoints(userId, CLUB_POINTS_WORSHIP, "worship_activity")
			return {
				ok = true,
				message = "Alhamdulillah, wudhu selesai! (+5 Koin). Yuk lanjut shalat berjamaah.",
				coinsAdded = result.coinsAdded,
				starsAdded = result.starsAdded,
				totalCoins = result.totalCoins,
				totalStars = result.totalStars,
			}
		end

		return result
	end

	-- Shalat berjamaah
	if economy == nil then
		return makeErrorResult("Layanan ekonomi belum tersedia.")
	end

	local hadWudhu = wudhuState[userId] == true
	local coins = if hadWudhu then SHALAT_WUDHU_COINS else SHALAT_NO_WUDHU_COINS
	local stars = if hadWudhu then SHALAT_WUDHU_STARS else SHALAT_NO_WUDHU_STARS

	local ok, rawResult = pcall(
		economy.awardActivity,
		userId,
		SHALAT_ACTIVITY_ID,
		coins,
		stars,
		SHALAT_COOLDOWN_SECONDS
	)
	if not ok or type(rawResult) ~= "table" then
		warn(
			string.format("[WorshipService] awardActivity(shalat) failed: %s", tostring(rawResult))
		)
		return makeErrorResult("Gagal memberikan hadiah shalat.")
	end

	local result = rawResult :: Types.ActivityRewardResult
	if result.ok then
		if hadWudhu then
			wudhuState[userId] = nil
		end
		recordWorshipBadge(userId)
		recordQuestEvent(userId, "worship", actionType, 1)
		recordClubPoints(userId, CLUB_POINTS_WORSHIP, "worship_activity")

		local warmMessage = if hadWudhu
			then "Alhamdulillah, shalat berjamaah dengan tertib setelah wudhu! (+15 Koin, +2 Bintang Disiplin)."
			else "Alhamdulillah, shalat berjamaah selesai! Jangan lupa ambil wudhu dulu ya lain kali. (+10 Koin, +1 Bintang Disiplin)."

		return {
			ok = true,
			message = warmMessage,
			coinsAdded = result.coinsAdded,
			starsAdded = result.starsAdded,
			totalCoins = result.totalCoins,
			totalStars = result.totalStars,
		}
	end

	return result
end

function WorshipService.stop(): ()
	for _, conn in ipairs(promptConns) do
		conn:Disconnect()
	end
	table.clear(promptConns)

	for _, prompt in ipairs(createdPrompts) do
		if prompt.Parent ~= nil then
			prompt:Destroy()
		end
	end
	table.clear(createdPrompts)

	if playerRemovingConn ~= nil then
		playerRemovingConn:Disconnect()
		playerRemovingConn = nil
	end

	table.clear(wudhuState)
end

function WorshipService.start(mapRoot: Folder): ()
	WorshipService.stop()

	playerRemovingConn = Players.PlayerRemoving:Connect(function(player: Player)
		wudhuState[player.UserId] = nil
	end)

	if typeof(mapRoot) ~= "Instance" then
		return
	end

	local attachedHosts: { [BasePart]: { [WorshipActionType]: boolean } } = {}
	local coveredScopes: { [string]: boolean } = {}
	local fallbackCandidates: { { inst: Instance, actionType: WorshipActionType } } = {}

	local function registerHost(host: BasePart, actionType: WorshipActionType, scope: string): ()
		local hostActions = attachedHosts[host]
		if hostActions == nil then
			hostActions = {}
			attachedHosts[host] = hostActions
		end
		if hostActions[actionType] then
			return
		end
		hostActions[actionType] = true
		coveredScopes[scope .. ":" .. actionType] = true
		attachWorshipPrompt(host, actionType)
	end

	-- Pass 1: explicit WorshipPromptType attribute targets
	for _, desc in ipairs(mapRoot:GetDescendants()) do
		local attrAction = parseActionType(desc:GetAttribute("WorshipPromptType"))
		if attrAction ~= nil then
			local host = resolvePromptHost(desc)
			if host ~= nil then
				local scope = getBuildingScope(desc, mapRoot)
				registerHost(host, attrAction, scope)
			end
		else
			local fallbackAction = matchFallbackAction(desc)
			if fallbackAction ~= nil then
				table.insert(fallbackCandidates, {
					inst = desc,
					actionType = fallbackAction,
				})
			end
		end
	end

	-- Pass 2: fallback name matching for any building scope lacking an explicit attribute target
	for _, candidate in ipairs(fallbackCandidates) do
		local scope = getBuildingScope(candidate.inst, mapRoot)
		local scopeKey = scope .. ":" .. candidate.actionType
		if not coveredScopes[scopeKey] then
			local host = resolvePromptHost(candidate.inst)
			if host ~= nil then
				registerHost(host, candidate.actionType, scope)
			end
		end
	end
end

return WorshipService
