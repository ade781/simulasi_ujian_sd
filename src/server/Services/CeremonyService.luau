--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

type FlagPartEntry = {
	part: BasePart,
	topCF: CFrame,
}

type ScheduleServiceLike = {
	onSlotChanged: (callback: (state: Types.ScheduleState) -> ()) -> () -> (),
}

type EconomyServiceLike = {
	awardActivity: (
		userId: number,
		activityId: string,
		coins: number,
		stars: number,
		cooldownSeconds: number?
	) -> Types.ActivityRewardResult,
}

local ACTIVITY_ID = "upacara"
local REWARD_COINS = 15
local REWARD_STARS = 1
local REWARD_COOLDOWN_SECONDS = 60

local FLAG_RAISE_DURATION = 10.0
local FLAG_UPDATE_INTERVAL = 0.05 -- ~20 Hz single throttled Heartbeat
local FLAG_DROP_STUDS = 5.4 * Config.STUDS_PER_METER

local CeremonyService = {}

local flagParts: { FlagPartEntry } = {}
local tiangBenderaModel: Instance? = nil
local promptConns: { RBXScriptConnection } = {}
local raiseHeartbeatConn: RBXScriptConnection? = nil
local unsubscribeSchedule: (() -> ())? = nil
local cachedEconomyService: EconomyServiceLike? = nil

local isRaising = false
local raiseElapsed = 0
local raiseAccumulator = 0
local activeRaiseDuration = FLAG_RAISE_DURATION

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
			string.format(
				"[CeremonyService] Failed to require %s: %s",
				moduleName,
				tostring(loaded)
			)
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

local function isFlagSegmentName(name: string): boolean
	return string.sub(name, 1, 8) == "FlagRed_" or string.sub(name, 1, 10) == "FlagWhite_"
end

local function collectFlagParts(mapRoot: Folder): ()
	table.clear(flagParts)
	tiangBenderaModel = nil

	local flagpole = mapRoot:FindFirstChild("TiangBendera", true)
	if flagpole == nil then
		return
	end

	tiangBenderaModel = flagpole

	for _, desc in ipairs(flagpole:GetDescendants()) do
		if desc:IsA("BasePart") and isFlagSegmentName(desc.Name) then
			table.insert(flagParts, {
				part = desc,
				topCF = desc.CFrame,
			})
		end
	end
end

local function applyFlagProgress(alpha: number): ()
	local yOffset = -FLAG_DROP_STUDS * (1 - alpha)
	local offsetVec = Vector3.new(0, yOffset, 0)
	for _, entry in ipairs(flagParts) do
		if entry.part.Parent ~= nil then
			entry.part.CFrame = entry.topCF + offsetVec
		end
	end
end

local function stopRaiseAnimation(restoreToTop: boolean): ()
	if raiseHeartbeatConn ~= nil then
		raiseHeartbeatConn:Disconnect()
		raiseHeartbeatConn = nil
	end
	isRaising = false
	raiseElapsed = 0
	raiseAccumulator = 0
	activeRaiseDuration = FLAG_RAISE_DURATION

	if restoreToTop then
		applyFlagProgress(1)
	end

	if tiangBenderaModel ~= nil and tiangBenderaModel.Parent ~= nil then
		tiangBenderaModel:SetAttribute("IsFlagRaising", false)
	end
end

local function connectCeremonyPrompts(mapRoot: Folder): ()
	for _, desc in ipairs(mapRoot:GetDescendants()) do
		if desc.Name == "CeremonyPrompt" and desc:IsA("ProximityPrompt") then
			local conn = desc.Triggered:Connect(function(player: Player)
				CeremonyService.participate(player)
			end)
			table.insert(promptConns, conn)
		end
	end
end

function CeremonyService.triggerFlagRaise(durationSec: number?): ()
	if isRaising or #flagParts == 0 then
		return
	end

	local resolvedDuration = FLAG_RAISE_DURATION
	if
		type(durationSec) == "number"
		and durationSec == durationSec
		and math.abs(durationSec) < math.huge
		and durationSec > 0
	then
		resolvedDuration = math.clamp(durationSec, 2.0, 120.0)
	end

	isRaising = true
	raiseElapsed = 0
	raiseAccumulator = 0
	activeRaiseDuration = resolvedDuration
	if tiangBenderaModel ~= nil and tiangBenderaModel.Parent ~= nil then
		tiangBenderaModel:SetAttribute("IsFlagRaising", true)
	end
	applyFlagProgress(0)

	raiseHeartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		raiseElapsed += dt
		raiseAccumulator += dt

		if raiseAccumulator < FLAG_UPDATE_INTERVAL and raiseElapsed < activeRaiseDuration then
			return
		end
		raiseAccumulator = 0

		local t = math.clamp(raiseElapsed / activeRaiseDuration, 0, 1)
		local smoothAlpha = t * t * (3 - 2 * t)
		applyFlagProgress(smoothAlpha)

		if t >= 1 then
			stopRaiseAnimation(true)
		end
	end)
end

function CeremonyService.participate(
	player: Player,
	skipFlagRaise: boolean?
): Types.ActivityRewardResult
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return {
			ok = false,
			message = "Pemain tidak valid.",
			coinsAdded = 0,
			starsAdded = 0,
			totalCoins = 0,
			totalStars = 0,
		}
	end

	if not skipFlagRaise and not isRaising then
		CeremonyService.triggerFlagRaise()
	end

	local economy = getEconomyService()
	if economy == nil then
		return {
			ok = false,
			message = "Layanan ekonomi belum tersedia.",
			coinsAdded = 0,
			starsAdded = 0,
			totalCoins = 0,
			totalStars = 0,
		}
	end

	local ok, result = pcall(
		economy.awardActivity,
		player.UserId,
		ACTIVITY_ID,
		REWARD_COINS,
		REWARD_STARS,
		REWARD_COOLDOWN_SECONDS
	)
	if not ok or type(result) ~= "table" then
		warn(string.format("[CeremonyService] awardActivity failed: %s", tostring(result)))
		return {
			ok = false,
			message = "Gagal memberikan hadiah upacara.",
			coinsAdded = 0,
			starsAdded = 0,
			totalCoins = 0,
			totalStars = 0,
		}
	end

	local typedResult = result :: Types.ActivityRewardResult
	if typedResult.ok then
		local questService = safeRequireSibling("QuestService")
		if questService ~= nil and type(questService.recordEvent) == "function" then
			local qOk, qErr =
				pcall(questService.recordEvent, player.UserId, "upacara", "upacara", 1)
			if not qOk then
				warn(
					string.format(
						"[CeremonyService] recordEvent(upacara) failed: %s",
						tostring(qErr)
					)
				)
			end
		end
	end

	return typedResult
end

function CeremonyService.stop(): ()
	stopRaiseAnimation(true)

	for _, conn in ipairs(promptConns) do
		conn:Disconnect()
	end
	table.clear(promptConns)

	if unsubscribeSchedule ~= nil then
		local unsub = unsubscribeSchedule
		unsubscribeSchedule = nil
		pcall(unsub)
	end

	table.clear(flagParts)
	tiangBenderaModel = nil
end

function CeremonyService.start(mapRoot: Folder): ()
	CeremonyService.stop()

	collectFlagParts(mapRoot)
	connectCeremonyPrompts(mapRoot)

	local scheduleService = safeRequireSibling("SchoolScheduleService") :: ScheduleServiceLike?
	if scheduleService ~= nil and type(scheduleService.onSlotChanged) == "function" then
		local ok, unsub = pcall(scheduleService.onSlotChanged, function(state: Types.ScheduleState)
			if type(state) == "table" and state.slotId == ACTIVITY_ID then
				CeremonyService.triggerFlagRaise()
			end
		end)
		if ok and type(unsub) == "function" then
			unsubscribeSchedule = unsub
		else
			warn(
				string.format(
					"[CeremonyService] Failed to subscribe to SchoolScheduleService: %s",
					tostring(unsub)
				)
			)
		end
	end
end

return CeremonyService
