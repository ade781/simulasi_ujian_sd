--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local DynamicNpcScheduleService = {}

local STUDS_PER_METER = Config.STUDS_PER_METER
local FOLDER_NAME = "DynamicScheduledNPCs"
local UPDATE_INTERVAL = 0.05 -- ~20 Hz single throttled Heartbeat update
local BASE_WALK_SPEED_MS = 2.6
local WAYPOINT_REACH_EPSILON = 0.35 * STUDS_PER_METER
local YAW_TURN_RATE = 8.0
local WALK_SWING_RATE = 7.5
local LEG_SWING_MAX_RAD = math.rad(28)
local ARM_SWING_MAX_RAD = math.rad(22)
local IDLE_BOB_SPEED = 2.2
local IDLE_BOB_AMP = 0.045
local STUDENT_COUNT = 16

local YAW_NORTH = 0
local YAW_EAST = -math.pi * 0.5
local YAW_WEST = math.pi * 0.5

local SKIN_TONES = {
	Color3.fromRGB(224, 182, 146),
	Color3.fromRGB(209, 163, 125),
	Color3.fromRGB(194, 145, 108),
	Color3.fromRGB(232, 194, 160),
}

local COLORS = table.freeze({
	StudentShirt = Color3.fromRGB(245, 245, 245),
	StudentMaroon = Color3.fromRGB(142, 28, 36),
	PramukaShirt = Color3.fromRGB(198, 162, 110),
	PramukaPants = Color3.fromRGB(92, 58, 33),
	SportShirt = Color3.fromRGB(34, 139, 200),
	SportPants = Color3.fromRGB(30, 46, 78),
})

type NpcSpec = {
	name: string,
	role: string,
	kind: "student" | "leader",
	studentIndex: number?,
	scale: number,
	shirtColor: Color3,
	pantsColor: Color3,
	skinColor: Color3,
	speedMultiplier: number,
	phaseOffset: number,
}

type LeaderTarget = {
	nodeId: string,
	posM: Vector3,
	yaw: number,
}

type DynamicNpcState = {
	spec: NpcSpec,
	model: Model,
	head: Part,
	torso: Part,
	leftLeg: Part,
	rightLeg: Part,
	leftArm: Part,
	rightArm: Part,
	pos: Vector3,
	yaw: number,
	currentNode: string,
	targetNode: string,
	targetPos: Vector3,
	targetYaw: number,
	waypoints: { Vector3 },
	waypointIndex: number,
	isWalking: boolean,
	walkPhase: number,
	walkSpeedStuds: number,
}

type WaypointGraphModule = {
	NODES: { [string]: Vector3 },
	findPath: (fromId: string, toId: string) -> { Vector3 },
	getFormationTarget: (
		slotId: Types.ScheduleSlotId,
		npcIndex: number,
		totalNpcs: number
	) -> (string, Vector3, number),
}

type ScheduleServiceModule = {
	getState: () -> Types.ScheduleState,
	onSlotChanged: (callback: (state: Types.ScheduleState) -> ()) -> () -> (),
}

local LEADER_TARGETS: { [string]: { [Types.ScheduleSlotId]: LeaderTarget } } = {
	Pembina_Upacara_Pramuka = {
		upacara = {
			nodeId = "lapangan_tengah",
			posM = Vector3.new(-9.4, 0.0, -4.5),
			yaw = YAW_EAST,
		},
		pelajaran_1 = {
			nodeId = "teras_selatan",
			posM = Vector3.new(-11.2, 0.65, 4.2),
			yaw = YAW_EAST,
		},
		istirahat = {
			nodeId = "kantin",
			posM = Vector3.new(-22.2, 0.45, -1.2),
			yaw = YAW_WEST,
		},
		olahraga = {
			nodeId = "teras_tengah",
			posM = Vector3.new(-11.0, 0.0, 0.5),
			yaw = YAW_EAST,
		},
		shalat_dzuhur = {
			nodeId = "mushola_depan",
			posM = Vector3.new(-9.8, 0.0, -17.0),
			yaw = YAW_WEST,
		},
		pramuka = {
			nodeId = "lapangan_tengah",
			posM = Vector3.new(-8.8, 0.0, -4.5),
			yaw = YAW_EAST,
		},
	},
	Guru_Olahraga = {
		upacara = {
			nodeId = "teras_tengah",
			posM = Vector3.new(-11.0, 0.0, -1.5),
			yaw = YAW_EAST,
		},
		pelajaran_1 = {
			nodeId = "teras_utara",
			posM = Vector3.new(-11.2, 0.65, -21.0),
			yaw = YAW_EAST,
		},
		istirahat = {
			nodeId = "lapangan_tengah",
			posM = Vector3.new(-8.5, 0.0, -4.5),
			yaw = YAW_EAST,
		},
		olahraga = {
			nodeId = "lapangan_tengah",
			posM = Vector3.new(-9.0, 0.0, -4.5),
			yaw = YAW_EAST,
		},
		shalat_dzuhur = {
			nodeId = "mushola_depan",
			posM = Vector3.new(-9.8, 0.0, -15.2),
			yaw = YAW_WEST,
		},
		pramuka = {
			nodeId = "perpus_depan",
			posM = Vector3.new(-8.8, 0.0, 8.8),
			yaw = YAW_NORTH,
		},
	},
}

local npcFolder: Folder? = nil
local heartbeatConn: RBXScriptConnection? = nil
local unsubscribeSchedule: (() -> ())? = nil
local waypointGraph: WaypointGraphModule? = nil
local npcs: { DynamicNpcState } = {}
local moveParts: { BasePart } = {}
local moveCFrames: { CFrame } = {}
local elapsed = 0
local accumulator = 0
local activeSlotId: Types.ScheduleSlotId = "upacara"

local function safeRequireSibling(moduleName: string): any
	local parent = script.Parent
	if parent == nil then
		return nil
	end
	local inst = parent:FindFirstChild(moduleName)
	if inst == nil or not inst:IsA("ModuleScript") then
		return nil
	end
	local ok, mod = pcall(require, inst)
	if not ok or type(mod) ~= "table" then
		warn(`[DynamicNpcScheduleService] Failed to require {moduleName}: {tostring(mod)}`)
		return nil
	end
	return mod
end

local function buildNpcSpecs(): { NpcSpec }
	local specs: { NpcSpec } = {}

	for i = 1, STUDENT_COUNT do
		local grade = ((i - 1) % 6) + 1
		local scale = 0.80 + (grade - 1) * 0.016
		table.insert(specs, {
			name = string.format("Siswa_Dinamis_%02d", i),
			role = string.format("Siswa Kelas %d", grade),
			kind = "student",
			studentIndex = i,
			scale = scale,
			shirtColor = COLORS.StudentShirt,
			pantsColor = COLORS.StudentMaroon,
			skinColor = SKIN_TONES[((i - 1) % #SKIN_TONES) + 1],
			speedMultiplier = 0.94 + ((i - 1) % 5) * 0.03,
			phaseOffset = i * 0.67,
		})
	end

	table.insert(specs, {
		name = "Pembina_Upacara_Pramuka",
		role = "Pembina Upacara & Pramuka",
		kind = "leader",
		studentIndex = nil,
		scale = 1.04,
		shirtColor = COLORS.PramukaShirt,
		pantsColor = COLORS.PramukaPants,
		skinColor = SKIN_TONES[2],
		speedMultiplier = 1.0,
		phaseOffset = 1.25,
	})

	table.insert(specs, {
		name = "Guru_Olahraga",
		role = "Guru Olahraga",
		kind = "leader",
		studentIndex = nil,
		scale = 1.04,
		shirtColor = COLORS.SportShirt,
		pantsColor = COLORS.SportPants,
		skinColor = SKIN_TONES[3],
		speedMultiplier = 1.04,
		phaseOffset = 2.4,
	})

	return specs
end

local NPC_SPECS: { NpcSpec } = buildNpcSpecs()

local function makeLimbPart(
	parent: Instance,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function createNpcRig(parent: Folder, spec: NpcSpec): DynamicNpcState
	local model = Instance.new("Model")
	model.Name = spec.name
	model:SetAttribute("Role", spec.role)
	model:SetAttribute("NpcKind", spec.kind)

	local s = spec.scale
	local head = makeLimbPart(
		model,
		"Head",
		Vector3.new(0.86, 0.86, 0.86) * s,
		spec.skinColor,
		Enum.Material.SmoothPlastic
	)
	local headMesh = Instance.new("SpecialMesh")
	headMesh.MeshType = Enum.MeshType.Head
	headMesh.Scale = Vector3.new(1.12, 1.12, 1.12)
	headMesh.Parent = head

	local torso = makeLimbPart(
		model,
		"Torso",
		Vector3.new(1.24, 1.50, 0.62) * s,
		spec.shirtColor,
		Enum.Material.Fabric
	)
	local leftLeg = makeLimbPart(
		model,
		"LeftLeg",
		Vector3.new(0.46, 1.80, 0.48) * s,
		spec.pantsColor,
		Enum.Material.Fabric
	)
	local rightLeg = makeLimbPart(
		model,
		"RightLeg",
		Vector3.new(0.46, 1.80, 0.48) * s,
		spec.pantsColor,
		Enum.Material.Fabric
	)
	local leftArm = makeLimbPart(
		model,
		"LeftArm",
		Vector3.new(0.36, 1.32, 0.36) * s,
		spec.shirtColor,
		Enum.Material.Fabric
	)
	local rightArm = makeLimbPart(
		model,
		"RightArm",
		Vector3.new(0.36, 1.32, 0.36) * s,
		spec.shirtColor,
		Enum.Material.Fabric
	)

	model.PrimaryPart = torso
	model.Parent = parent

	local defaultPos = Vector3.new(-6.2, 0.0, -4.5) * STUDS_PER_METER
	return {
		spec = spec,
		model = model,
		head = head,
		torso = torso,
		leftLeg = leftLeg,
		rightLeg = rightLeg,
		leftArm = leftArm,
		rightArm = rightArm,
		pos = defaultPos,
		yaw = YAW_WEST,
		currentNode = "lapangan_tengah",
		targetNode = "lapangan_tengah",
		targetPos = defaultPos,
		targetYaw = YAW_WEST,
		waypoints = {},
		waypointIndex = 1,
		isWalking = false,
		walkPhase = spec.phaseOffset,
		walkSpeedStuds = BASE_WALK_SPEED_MS * spec.speedMultiplier * STUDS_PER_METER,
	}
end

local function normalizeAngle(angle: number): number
	return math.atan2(math.sin(angle), math.cos(angle))
end

local function lerpAngle(current: number, target: number, alpha: number): number
	local diff = normalizeAngle(target - current)
	return current + diff * math.clamp(alpha, 0, 1)
end

local function resolveTargetForNpc(
	spec: NpcSpec,
	slotId: Types.ScheduleSlotId
): (string, Vector3, number)
	if spec.kind == "leader" then
		local leaderMap = LEADER_TARGETS[spec.name]
		local entry = if leaderMap ~= nil then (leaderMap[slotId] or leaderMap.upacara) else nil
		if entry ~= nil then
			return entry.nodeId, entry.posM * STUDS_PER_METER, entry.yaw
		end
	end

	local graph = waypointGraph
	if graph ~= nil and type(graph.getFormationTarget) == "function" then
		return graph.getFormationTarget(slotId, spec.studentIndex or 1, STUDENT_COUNT)
	end

	local idx = (spec.studentIndex or 1) - 1
	local fallbackPos = Vector3.new(-7.4 + (idx % 3) * 1.8, 0.0, -4.5 + math.floor(idx / 3) * 1.8)
		* STUDS_PER_METER
	return "lapangan_tengah", fallbackPos, YAW_WEST
end

local function assignSlotTarget(
	npc: DynamicNpcState,
	slotId: Types.ScheduleSlotId,
	snapImmediately: boolean
): ()
	local targetNode, targetPos, targetYaw = resolveTargetForNpc(npc.spec, slotId)
	npc.targetNode = targetNode
	npc.targetPos = targetPos
	npc.targetYaw = targetYaw

	if snapImmediately then
		npc.pos = targetPos
		npc.yaw = targetYaw
		npc.currentNode = targetNode
		table.clear(npc.waypoints)
		npc.waypointIndex = 1
		npc.isWalking = false
		return
	end

	local pathPoints: { Vector3 } = {}
	local graph = waypointGraph
	if graph ~= nil and type(graph.findPath) == "function" then
		local rawPath = graph.findPath(npc.currentNode, targetNode)
		for _, pt in ipairs(rawPath) do
			table.insert(pathPoints, pt)
		end
	end

	if #pathPoints > 0 and (pathPoints[1] - npc.pos).Magnitude <= WAYPOINT_REACH_EPSILON then
		table.remove(pathPoints, 1)
	end

	local lastPt = pathPoints[#pathPoints]
	if lastPt == nil or (targetPos - lastPt).Magnitude > 0.25 then
		table.insert(pathPoints, targetPos)
	end

	npc.waypoints = pathPoints
	npc.waypointIndex = 1
	npc.isWalking = #pathPoints > 0
end

local function applySlot(state: Types.ScheduleState): ()
	if state == nil or type(state.slotId) ~= "string" then
		return
	end
	activeSlotId = state.slotId
	for _, npc in ipairs(npcs) do
		assignSlotTarget(npc, activeSlotId, false)
	end
end

local function writeNpcPose(npc: DynamicNpcState, t: number, startIdx: number): number
	if npc.torso.Parent == nil then
		return startIdx
	end

	local s = npc.spec.scale
	local bobY: number
	local legSwing: number
	local armSwing: number

	if npc.isWalking then
		bobY = math.abs(math.sin(npc.walkPhase)) * 0.08 * s
		legSwing = math.sin(npc.walkPhase) * LEG_SWING_MAX_RAD
		armSwing = math.sin(npc.walkPhase) * ARM_SWING_MAX_RAD
	else
		bobY = math.sin(t * IDLE_BOB_SPEED + npc.spec.phaseOffset) * IDLE_BOB_AMP * s
		legSwing = 0
		armSwing = math.sin(t * 1.4 + npc.spec.phaseOffset) * math.rad(3)
	end

	local rootCF = CFrame.new(npc.pos.X, npc.pos.Y + bobY, npc.pos.Z) * CFrame.Angles(0, npc.yaw, 0)

	local hipY = 1.80 * s
	local halfLeg = 0.90 * s
	local shoulderY = 3.20 * s
	local halfArm = 0.66 * s

	local torsoCF = rootCF * CFrame.new(0, 2.55 * s, 0)
	local headCF = rootCF * CFrame.new(0, 3.78 * s, 0)
	local leftLegCF = rootCF
		* CFrame.new(-0.30 * s, hipY, 0)
		* CFrame.Angles(legSwing, 0, 0)
		* CFrame.new(0, -halfLeg, 0)
	local rightLegCF = rootCF
		* CFrame.new(0.30 * s, hipY, 0)
		* CFrame.Angles(-legSwing, 0, 0)
		* CFrame.new(0, -halfLeg, 0)
	local leftArmCF = rootCF
		* CFrame.new(-0.82 * s, shoulderY, 0)
		* CFrame.Angles(-armSwing, 0, math.rad(-4))
		* CFrame.new(0, -halfArm, 0)
	local rightArmCF = rootCF
		* CFrame.new(0.82 * s, shoulderY, 0)
		* CFrame.Angles(armSwing, 0, math.rad(4))
		* CFrame.new(0, -halfArm, 0)

	local idx = startIdx
	idx += 1
	moveParts[idx] = npc.head
	moveCFrames[idx] = headCF

	idx += 1
	moveParts[idx] = npc.torso
	moveCFrames[idx] = torsoCF

	idx += 1
	moveParts[idx] = npc.leftLeg
	moveCFrames[idx] = leftLegCF

	idx += 1
	moveParts[idx] = npc.rightLeg
	moveCFrames[idx] = rightLegCF

	idx += 1
	moveParts[idx] = npc.leftArm
	moveCFrames[idx] = leftArmCF

	idx += 1
	moveParts[idx] = npc.rightArm
	moveCFrames[idx] = rightArmCF

	return idx
end

local function stepNpcs(dt: number, t: number): ()
	local idx = 0

	for _, npc in ipairs(npcs) do
		if npc.isWalking then
			local remainingStep = npc.walkSpeedStuds * dt
			local wpCount = #npc.waypoints

			while remainingStep > 0 and npc.waypointIndex <= wpCount do
				local waypoint = npc.waypoints[npc.waypointIndex]
				local delta = waypoint - npc.pos
				local dist = delta.Magnitude

				if dist <= remainingStep or dist <= 0.05 then
					npc.pos = waypoint
					remainingStep -= dist
					npc.waypointIndex += 1
				else
					local dir = delta / dist
					npc.pos += dir * remainingStep
					remainingStep = 0
					local moveYaw = math.atan2(-dir.X, -dir.Z)
					npc.yaw = lerpAngle(npc.yaw, moveYaw, math.min(1, dt * YAW_TURN_RATE))
				end
			end

			if npc.waypointIndex > wpCount then
				npc.pos = npc.targetPos
				npc.currentNode = npc.targetNode
				npc.isWalking = false
				table.clear(npc.waypoints)
				npc.waypointIndex = 1
			else
				npc.walkPhase += dt * WALK_SWING_RATE
			end
		else
			npc.yaw = lerpAngle(npc.yaw, npc.targetYaw, math.min(1, dt * YAW_TURN_RATE))
		end

		idx = writeNpcPose(npc, t, idx)
	end

	-- Trim any stale trailing entries if a rig was externally removed
	for trim = #moveParts, idx + 1, -1 do
		moveParts[trim] = nil
		moveCFrames[trim] = nil
	end

	if idx > 0 then
		Workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

function DynamicNpcScheduleService.stop(): ()
	if heartbeatConn ~= nil then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
	if unsubscribeSchedule ~= nil then
		local unsub = unsubscribeSchedule
		unsubscribeSchedule = nil
		pcall(unsub)
	end
	if npcFolder ~= nil then
		npcFolder:Destroy()
		npcFolder = nil
	end
	table.clear(npcs)
	table.clear(moveParts)
	table.clear(moveCFrames)
	waypointGraph = nil
	elapsed = 0
	accumulator = 0
	activeSlotId = "upacara"
end

function DynamicNpcScheduleService.start(mapRoot: Folder): Folder
	DynamicNpcScheduleService.stop()

	local existing = mapRoot:FindFirstChild(FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = mapRoot
	npcFolder = folder

	if Config.NPC_LIFE_V5_ENABLED == true then
		-- Legacy 18 scheduled rigs are replaced by NpcLifeService when v5 is enabled.
		return folder
	end

	waypointGraph = safeRequireSibling("NpcWaypointGraph") :: WaypointGraphModule?
	local scheduleService = safeRequireSibling("SchoolScheduleService") :: ScheduleServiceModule?

	if scheduleService ~= nil and type(scheduleService.getState) == "function" then
		local ok, initialState = pcall(scheduleService.getState)
		if ok and type(initialState) == "table" and type(initialState.slotId) == "string" then
			activeSlotId = initialState.slotId :: Types.ScheduleSlotId
		end
	end

	for _, spec in ipairs(NPC_SPECS) do
		local npc = createNpcRig(folder, spec)
		assignSlotTarget(npc, activeSlotId, true)
		table.insert(npcs, npc)
	end

	-- Place all 18 NPCs at their initial slot positions immediately
	stepNpcs(0, 0)

	if scheduleService ~= nil and type(scheduleService.onSlotChanged) == "function" then
		local ok, unsub = pcall(scheduleService.onSlotChanged, applySlot)
		if ok and type(unsub) == "function" then
			unsubscribeSchedule = unsub
		else
			warn(
				string.format(
					"[DynamicNpcScheduleService] Failed to subscribe: %s",
					tostring(unsub)
				)
			)
		end
	end

	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		accumulator += dt
		if accumulator < UPDATE_INTERVAL then
			return
		end
		local stepDt = accumulator
		accumulator = 0
		stepNpcs(stepDt, elapsed)
	end)

	return folder
end

return DynamicNpcScheduleService
