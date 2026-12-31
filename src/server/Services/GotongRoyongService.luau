--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

export type ServiceDeps = {
	remotes: any?,
	dataPersistence: any?,
	economyService: any?,
	progressionService: any?,
	reportService: any?,
	clubService: any?,
	propParent: Instance?,
	autoStart: boolean?,
}

type PropRecord = {
	id: string,
	nodeId: string,
	part: BasePart,
	prompt: ProximityPrompt,
	conn: RBXScriptConnection,
}

local STUDS_PER_METER = Config.STUDS_PER_METER
local TAG_INTERACTIVE = "CimponInteractive"
local PROPS_FOLDER_NAME = "GotongRoyongProps"

local ACTION_COOLDOWN_SEC = 0.4
local BROADCAST_MIN_INTERVAL_SEC = 0.25
local RESPAWN_DELAY_SEC = 4.0
local EMPTY_RESPAWN_DELAY_SEC = 0.5
local AUTO_START_INITIAL_DELAY_SEC = 10.0

local CLUSTER_FOOTPRINT_M = 0.45
local CLUSTER_HEIGHT_M = 0.09
local CLUSTER_SIZE = Vector3.new(
	CLUSTER_FOOTPRINT_M * STUDS_PER_METER,
	CLUSTER_HEIGHT_M * STUDS_PER_METER,
	CLUSTER_FOOTPRINT_M * STUDS_PER_METER
)
local CLUSTER_OFFSET_RADIUS_M = 0.75
local PROMPT_DISTANCE_STUDS = 10
local PROXIMITY_MAX_STUDS = 4.5 * STUDS_PER_METER

local BADGE_ID = "warga_teladan"
local BADGE_EVENTS_THRESHOLD = 3

local COLOR_LEAF = Color3.fromRGB(122, 148, 72)
local COLOR_PAPER = Color3.fromRGB(236, 230, 212)

local SAFE_NODES: { string } = table.freeze({
	"lapangan_tengah",
	"teras_selatan",
	"teras_tengah",
	"teras_utara",
	"kantin",
	"perpus_depan",
	"mushola_depan",
	"loker_depan",
	"gerbang",
	"sd_gate_road",
	"gang_masjid_s",
	"masjid_gate_out",
})

local GotongRoyongService = {}

local started = false
local lifecycleGen = 0
local eventGen = 0
local eventSeq = 0
local propSeq = 0
local autoStartEnabled = true

local depsRef: ServiceDeps = {}
local serviceCache: { [string]: any } = {}
local propsFolder: Folder? = nil
local removingConn: RBXScriptConnection? = nil

local eventActive = false
local eventId = ""
local eventProgress = 0
local eventGoal = Config.GOTONG_ROYONG_CONFIG.goalActions
local eventEndsAt = 0
local nextStartAt = 0

local propsById: { [string]: PropRecord } = {}
local activePropCount = 0
local playerContributions: { [number]: number } = {}
local rewardsClaimed: { [number]: boolean } = {}
local actionCooldowns: { [number]: number } = {}

local lastBroadcastAt = 0
local broadcastThread: thread? = nil
local durationThread: thread? = nil
local cycleThread: thread? = nil
local respawnThreads: { [thread]: boolean } = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function isValidPlayer(player: any): boolean
	return typeof(player) == "Instance"
		and player:IsA("Player")
		and isFiniteNumber(player.UserId)
		and player.UserId > 0
end

local function cancelThread(threadHandle: thread?): ()
	if threadHandle ~= nil then
		pcall(task.cancel, threadHandle)
	end
end

local function getSiblingService(name: string, injected: any?): any?
	if type(injected) == "table" then
		return injected
	end
	local cached = serviceCache[name]
	if cached ~= nil then
		return if cached == false then nil else cached
	end
	local parent = script.Parent
	if parent == nil then
		return nil
	end
	local mod = parent:FindFirstChild(name)
	if mod == nil or not mod:IsA("ModuleScript") then
		return nil
	end
	local ok, loaded = pcall(require, mod)
	if ok and type(loaded) == "table" then
		serviceCache[name] = loaded
		return loaded
	end
	serviceCache[name] = false
	return nil
end

local function getUpdatedRemote(): RemoteEvent?
	local remotes = depsRef.remotes
	if type(remotes) == "table" then
		local evt = remotes.GotongRoyongUpdated
		if typeof(evt) == "Instance" and evt:IsA("RemoteEvent") then
			return evt
		end
	end
	local folder = ReplicatedStorage:FindFirstChild(Remotes.FOLDER_NAME)
	if folder == nil then
		return nil
	end
	local inst = folder:FindFirstChild(Remotes.NAMES.GotongRoyongUpdated)
	if inst ~= nil and inst:IsA("RemoteEvent") then
		return inst
	end
	return nil
end

local function countParticipants(): number
	local count = 0
	for _, contrib in pairs(playerContributions) do
		if contrib >= 1 then
			count += 1
		end
	end
	return count
end

function GotongRoyongService.getState(userId: number?): Types.GotongRoyongState
	local contributed = 0
	if userId ~= nil and isFiniteNumber(userId) then
		contributed = playerContributions[math.floor(userId)] or 0
	end
	return {
		active = eventActive,
		eventId = eventId,
		progress = eventProgress,
		goal = eventGoal,
		remainingProps = activePropCount,
		participants = countParticipants(),
		playerContributed = contributed,
		endsAt = eventEndsAt,
	}
end

local function fireBroadcastNow(): ()
	lastBroadcastAt = os.clock()
	local evt = getUpdatedRemote()
	if evt == nil then
		return
	end
	local snapshot = GotongRoyongService.getState(nil)
	pcall(evt.FireAllClients, evt, snapshot)
end

local function scheduleBroadcast(force: boolean): ()
	if force then
		cancelThread(broadcastThread)
		broadcastThread = nil
		fireBroadcastNow()
		return
	end
	local now = os.clock()
	local elapsed = now - lastBroadcastAt
	if elapsed >= BROADCAST_MIN_INTERVAL_SEC then
		cancelThread(broadcastThread)
		broadcastThread = nil
		fireBroadcastNow()
		return
	end
	if broadcastThread ~= nil then
		return
	end
	local myGen = lifecycleGen
	local waitSec = math.max(0.05, BROADCAST_MIN_INTERVAL_SEC - elapsed)
	broadcastThread = task.delay(waitSec, function()
		broadcastThread = nil
		if myGen ~= lifecycleGen then
			return
		end
		fireBroadcastNow()
	end)
end

local function removeProp(propId: string): PropRecord?
	local record = propsById[propId]
	if record == nil then
		return nil
	end
	propsById[propId] = nil
	activePropCount = math.max(0, activePropCount - 1)
	record.conn:Disconnect()
	if record.part.Parent ~= nil then
		record.part:Destroy()
	end
	return record
end

local function clearRespawnThreads(): ()
	for threadHandle in pairs(respawnThreads) do
		cancelThread(threadHandle)
	end
	table.clear(respawnThreads)
end

local function clearAllProps(): ()
	clearRespawnThreads()
	local ids: { string } = {}
	for id in pairs(propsById) do
		table.insert(ids, id)
	end
	for _, id in ipairs(ids) do
		removeProp(id)
	end
	activePropCount = 0
	if propsFolder ~= nil then
		propsFolder:Destroy()
		propsFolder = nil
	end
end

local function ensurePropsFolder(): Folder
	if propsFolder ~= nil and propsFolder.Parent ~= nil then
		return propsFolder
	end
	local folder = Instance.new("Folder")
	folder.Name = PROPS_FOLDER_NAME
	folder.Parent = depsRef.propParent or Workspace
	propsFolder = folder
	return folder
end

local function pickSpawnNode(preferredNodeId: string?): string
	if preferredNodeId ~= nil then
		return preferredNodeId
	end
	local used: { [string]: boolean } = {}
	for _, record in pairs(propsById) do
		used[record.nodeId] = true
	end
	local freeNodes: { string } = {}
	for _, nodeId in ipairs(SAFE_NODES) do
		if not used[nodeId] then
			table.insert(freeNodes, nodeId)
		end
	end
	if #freeNodes > 0 then
		return freeNodes[math.random(1, #freeNodes)]
	end
	return SAFE_NODES[math.random(1, #SAFE_NODES)]
end

local function spawnPropAtNode(preferredNodeId: string?): boolean
	if not eventActive then
		return false
	end
	local maxProps = math.max(1, math.floor(Config.GOTONG_ROYONG_CONFIG.maxActiveProps))
	if activePropCount >= maxProps then
		return false
	end
	local graph = getSiblingService("VillageWaypointGraph", nil)
	if graph == nil or type(graph.getPosition) ~= "function" then
		return false
	end

	local nodeId = pickSpawnNode(preferredNodeId)
	local ok, basePos = pcall(graph.getPosition, nodeId)
	if not ok or typeof(basePos) ~= "Vector3" then
		return false
	end

	propSeq += 1
	local propId = string.format("gr_prop_%d_%d", eventSeq, propSeq)
	local isLeaf = (propSeq % 2) == 1
	local angle = (propSeq * 2.399963) % (math.pi * 2)
	local radius = CLUSTER_OFFSET_RADIUS_M * STUDS_PER_METER * (0.4 + 0.6 * ((propSeq % 3) / 2))
	local spawnPos = basePos
		+ Vector3.new(
			math.cos(angle) * radius,
			CLUSTER_SIZE.Y * 0.5 + 0.02,
			math.sin(angle) * radius
		)

	local part = Instance.new("Part")
	part.Name = propId
	part.Size = CLUSTER_SIZE
	part.CFrame = CFrame.new(spawnPos) * CFrame.Angles(0, angle, 0)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = if isLeaf then COLOR_LEAF else COLOR_PAPER
	part:SetAttribute("InteractiveKind", "gotong_royong")
	part:SetAttribute("PropId", propId)
	part:SetAttribute("NodeId", nodeId)
	CollectionService:AddTag(part, TAG_INTERACTIVE)

	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = if isLeaf then "Sapu Daun" else "Pungut Sampah"
	prompt.ObjectText = if isLeaf then "Daun Kering" else "Sampah Kertas"
	prompt.MaxActivationDistance = PROMPT_DISTANCE_STUDS
	prompt.HoldDuration = 0.15
	prompt.RequiresLineOfSight = false
	CollectionService:AddTag(prompt, TAG_INTERACTIVE)
	prompt.Parent = part

	local conn = prompt.Triggered:Connect(function(triggerPlayer: Player)
		GotongRoyongService.performAction(triggerPlayer, propId)
	end)

	part.Parent = ensurePropsFolder()
	propsById[propId] = {
		id = propId,
		nodeId = nodeId,
		part = part,
		prompt = prompt,
		conn = conn,
	}
	activePropCount += 1
	return true
end

local function spawnInitialProps(): ()
	local maxProps = math.max(1, math.floor(Config.GOTONG_ROYONG_CONFIG.maxActiveProps))
	local count = math.min(maxProps, #SAFE_NODES)
	for i = 1, count do
		spawnPropAtNode(SAFE_NODES[i])
	end
end

local function scheduleNextAutoStart(delaySec: number): ()
	cancelThread(cycleThread)
	cycleThread = nil
	if not autoStartEnabled or not started then
		return
	end
	local myGen = lifecycleGen
	local safeDelay = math.max(1, delaySec)
	cycleThread = task.delay(safeDelay, function()
		cycleThread = nil
		if myGen ~= lifecycleGen or not started or eventActive then
			return
		end
		GotongRoyongService.startEvent(nil)
	end)
end

local function scheduleRespawn(delaySec: number): ()
	local myEventGen = eventGen
	local myLifeGen = lifecycleGen
	local handle: thread? = nil
	handle = task.delay(delaySec, function()
		if handle ~= nil then
			respawnThreads[handle] = nil
		end
		if myLifeGen ~= lifecycleGen or myEventGen ~= eventGen or not eventActive then
			return
		end
		if eventProgress >= eventGoal then
			return
		end
		if spawnPropAtNode(nil) then
			scheduleBroadcast(false)
		end
	end)
	if handle ~= nil then
		respawnThreads[handle] = true
	end
end

local function awardParticipant(
	userId: number,
	contributions: number,
	goalReached: boolean,
	completedEventId: string
): ()
	if contributions < 1 or rewardsClaimed[userId] then
		return
	end
	rewardsClaimed[userId] = true

	local cfg = Config.GOTONG_ROYONG_CONFIG
	local eventsCompletedAfter = 0
	local dp = getSiblingService("DataPersistenceService", depsRef.dataPersistence)
	if dp ~= nil and type(dp.updateProfileV3) == "function" then
		local callOk, saveOk = pcall(
			dp.updateProfileV3,
			userId,
			function(profile: Types.ProfileV3): Types.ProfileV3
				if type(profile.gotongRoyong) ~= "table" then
					profile.gotongRoyong = {
						totalActions = 0,
						eventsCompleted = 0,
					}
				end
				profile.gotongRoyong.totalActions += contributions
				if goalReached then
					profile.gotongRoyong.eventsCompleted += 1
				end
				eventsCompletedAfter = profile.gotongRoyong.eventsCompleted
				return profile
			end
		)
		if not callOk or saveOk ~= true then
			warn(string.format("[GotongRoyongService] Gagal update profile userId=%d", userId))
			return
		end
	end

	if not goalReached then
		return
	end

	local economy = getSiblingService("EconomyService", depsRef.economyService)
	if
		economy ~= nil
		and type(economy.awardActivity) == "function"
		and (cfg.rewardCoins > 0 or cfg.rewardStars > 0)
	then
		pcall(
			economy.awardActivity,
			userId,
			"gotong_royong_" .. completedEventId,
			cfg.rewardCoins,
			cfg.rewardStars,
			0
		)
	end

	local progression = getSiblingService("ProgressionService", depsRef.progressionService)
	if progression ~= nil and type(progression.addXp) == "function" and cfg.rewardXp > 0 then
		pcall(progression.addXp, userId, cfg.rewardXp, "gotong_royong_" .. completedEventId)
	end

	local club = getSiblingService("ClubService", depsRef.clubService)
	if club ~= nil and type(club.addPoints) == "function" and cfg.rewardClubPoints > 0 then
		pcall(club.addPoints, userId, cfg.rewardClubPoints, "gotong_royong_" .. completedEventId)
	end

	if eventsCompletedAfter >= BADGE_EVENTS_THRESHOLD then
		local report = getSiblingService("ReportService", depsRef.reportService)
		if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
			pcall(report.recordSchoolActivityBadge, userId, BADGE_ID)
		end
	end
end

local function finishEvent(goalReached: boolean): ()
	if not eventActive then
		return
	end
	eventGen += 1
	eventActive = false
	eventEndsAt = 0

	cancelThread(durationThread)
	durationThread = nil
	clearAllProps()

	local completedEventId = eventId
	local snapshotContribs: { [number]: number } = {}
	for uid, count in pairs(playerContributions) do
		if count >= 1 then
			snapshotContribs[uid] = count
		end
	end

	local cooldownSec = math.max(0, math.floor(Config.GOTONG_ROYONG_CONFIG.cooldownSec))
	nextStartAt = os.time() + cooldownSec

	scheduleBroadcast(true)
	scheduleNextAutoStart(cooldownSec)

	for uid, count in pairs(snapshotContribs) do
		task.spawn(awardParticipant, uid, count, goalReached, completedEventId)
	end
end

local function getPlayerRootPosition(player: Player): Vector3?
	local character = player.Character
	if character == nil then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return nil
	end
	return root.Position
end

local function findNearestPropInRange(pos: Vector3): PropRecord?
	local best: PropRecord? = nil
	local bestDist = PROXIMITY_MAX_STUDS
	for _, record in pairs(propsById) do
		local dist = (record.part.Position - pos).Magnitude
		if dist <= bestDist then
			bestDist = dist
			best = record
		end
	end
	return best
end

function GotongRoyongService.startEvent(_triggeredByUserId: number?): boolean
	if eventActive then
		return false
	end
	if os.time() < nextStartAt then
		return false
	end

	local cfg = Config.GOTONG_ROYONG_CONFIG
	eventSeq += 1
	eventGen += 1
	local myEventGen = eventGen
	local myLifeGen = lifecycleGen

	eventId = string.format("gr_%d_%d", os.time(), eventSeq)
	eventActive = true
	eventProgress = 0
	eventGoal = math.max(1, math.floor(cfg.goalActions))
	local durationSec = math.max(10, math.floor(cfg.durationSec))
	eventEndsAt = os.time() + durationSec
	nextStartAt = eventEndsAt + math.max(0, math.floor(cfg.cooldownSec))

	table.clear(playerContributions)
	table.clear(rewardsClaimed)
	table.clear(actionCooldowns)
	clearAllProps()
	spawnInitialProps()

	cancelThread(durationThread)
	durationThread = task.delay(durationSec, function()
		durationThread = nil
		if myLifeGen ~= lifecycleGen or myEventGen ~= eventGen or not eventActive then
			return
		end
		finishEvent(eventProgress >= eventGoal)
	end)

	scheduleBroadcast(true)
	return true
end

function GotongRoyongService.performAction(player: Player, propId: string?): (boolean, any)
	if not isValidPlayer(player) then
		return false,
			{
				ok = false,
				reason = "invalid_player",
				message = "Pemain tidak valid.",
			}
	end

	local userId = player.UserId
	if not eventActive then
		return false,
			{
				ok = false,
				reason = "inactive",
				message = "Belum ada kegiatan Kerja Bakti aktif.",
				state = GotongRoyongService.getState(userId),
			}
	end

	if os.time() > eventEndsAt then
		finishEvent(eventProgress >= eventGoal)
		return false,
			{
				ok = false,
				reason = "expired",
				message = "Waktu Kerja Bakti sudah selesai.",
				state = GotongRoyongService.getState(userId),
			}
	end

	local nowClock = os.clock()
	local lastAction = actionCooldowns[userId]
	if lastAction ~= nil and (nowClock - lastAction) < ACTION_COOLDOWN_SEC then
		return false,
			{
				ok = false,
				reason = "cooldown",
				message = "Tunggu sebentar sebelum membersihkan lagi.",
				state = GotongRoyongService.getState(userId),
			}
	end

	local rootPos = getPlayerRootPosition(player)
	if rootPos == nil then
		return false,
			{
				ok = false,
				reason = "no_character",
				message = "Karakter belum siap.",
				state = GotongRoyongService.getState(userId),
			}
	end

	local targetProp: PropRecord? = nil
	if type(propId) == "string" and #propId > 0 then
		targetProp = propsById[propId]
		if targetProp == nil then
			return false,
				{
					ok = false,
					reason = "prop_missing",
					message = "Area ini sudah dibersihkan teman lain.",
					state = GotongRoyongService.getState(userId),
				}
		end
		if (targetProp.part.Position - rootPos).Magnitude > PROXIMITY_MAX_STUDS then
			return false,
				{
					ok = false,
					reason = "too_far",
					message = "Dekati daun atau sampah terlebih dahulu.",
					state = GotongRoyongService.getState(userId),
				}
		end
	else
		targetProp = findNearestPropInRange(rootPos)
		if targetProp == nil then
			return false,
				{
					ok = false,
					reason = "too_far",
					message = "Dekati daun atau sampah terlebih dahulu.",
					state = GotongRoyongService.getState(userId),
				}
		end
	end

	local resolvedPropId = targetProp.id
	actionCooldowns[userId] = nowClock
	removeProp(resolvedPropId)

	eventProgress += 1
	playerContributions[userId] = (playerContributions[userId] or 0) + 1

	if eventProgress >= eventGoal then
		finishEvent(true)
		return true,
			{
				ok = true,
				completed = true,
				propId = resolvedPropId,
				message = "Kerja Bakti selesai! Terima kasih sudah bergotong royong.",
				state = GotongRoyongService.getState(userId),
			}
	end

	local delaySec = if activePropCount == 0 then EMPTY_RESPAWN_DELAY_SEC else RESPAWN_DELAY_SEC
	scheduleRespawn(delaySec)
	scheduleBroadcast(false)

	return true,
		{
			ok = true,
			completed = false,
			propId = resolvedPropId,
			message = "Bagus! Lingkungan sekolah makin bersih.",
			state = GotongRoyongService.getState(userId),
		}
end

function GotongRoyongService.start(deps: ServiceDeps?): ()
	if deps ~= nil then
		depsRef = deps
		if deps.autoStart ~= nil then
			autoStartEnabled = deps.autoStart
		end
	end
	if started then
		return
	end
	started = true
	lifecycleGen += 1

	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			local userId = player.UserId
			actionCooldowns[userId] = nil
			playerContributions[userId] = nil
			rewardsClaimed[userId] = nil
		end)
	end

	if autoStartEnabled and not eventActive then
		scheduleNextAutoStart(AUTO_START_INITIAL_DELAY_SEC)
	end
end

function GotongRoyongService.stop(): ()
	started = false
	lifecycleGen += 1
	eventGen += 1

	cancelThread(broadcastThread)
	broadcastThread = nil
	cancelThread(durationThread)
	durationThread = nil
	cancelThread(cycleThread)
	cycleThread = nil

	if removingConn ~= nil then
		removingConn:Disconnect()
		removingConn = nil
	end

	clearAllProps()
	eventActive = false
	eventEndsAt = 0
	eventProgress = 0
	nextStartAt = 0

	table.clear(playerContributions)
	table.clear(rewardsClaimed)
	table.clear(actionCooldowns)
	table.clear(serviceCache)
end

return GotongRoyongService
