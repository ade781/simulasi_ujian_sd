--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local NpcService = {}

local UPDATE_INTERVAL = 0.05 -- 20 Hz single loop for smooth, lightweight animation
local TEACHER_SPEED = 2.1 -- studs/sec calm proctor stroll at 4.25 studs/m
local TEACHER_SCALE = 1.20 -- realistic adult height (~5.3 studs) calibrated for 4.25 studs/m
local TEACHER_WALK_PHASE_RATE = 3.8 -- stride cadence matched to 2.1 studs/sec
local TEACHER_TURN_RATE = 4.5 -- rad/sec smooth turn toward movement direction
local TEACHER_PAUSE_MIN = 1.2
local TEACHER_PAUSE_MAX = 2.2
local FLOOR_SLAB_OFFSET_M = 0.08 -- InteriorBuilder floor surface is floor_elevation_m + 0.08
local SEED = 20400659 -- SD Negeri Cimpon NPSN for consistent atmospheric placement

local SKIN_TONES = {
	Color3.fromRGB(224, 182, 146),
	Color3.fromRGB(209, 163, 125),
	Color3.fromRGB(194, 145, 108),
	Color3.fromRGB(232, 194, 160),
}

local HAIR_COLORS = {
	Color3.fromRGB(28, 24, 22),
	Color3.fromRGB(40, 32, 28),
	Color3.fromRGB(54, 40, 30),
}

local SD_COLORS = table.freeze({
	ShirtWhite = Color3.fromRGB(246, 246, 244),
	UniformMaroon = Color3.fromRGB(132, 24, 34),
	UniformMaroonDark = Color3.fromRGB(108, 18, 28),
	ShoeBlack = Color3.fromRGB(36, 36, 38),
	PaperWhite = Color3.fromRGB(250, 250, 246),
	PaperLine = Color3.fromRGB(142, 152, 168),
	PencilYellow = Color3.fromRGB(238, 186, 46),
	PencilWood = Color3.fromRGB(218, 178, 130),
	EyeDark = Color3.fromRGB(28, 26, 28),
	SmileDark = Color3.fromRGB(128, 72, 66),
	GlassesFrame = Color3.fromRGB(42, 42, 46),
})

local PNS_COLORS = table.freeze({
	KhakiShirt = Color3.fromRGB(178, 152, 108),
	KhakiPants = Color3.fromRGB(136, 114, 78),
	HijabKhaki = Color3.fromRGB(198, 176, 136),
	PeciBlack = Color3.fromRGB(28, 28, 30),
	BeltDark = Color3.fromRGB(46, 34, 26),
	BadgeGold = Color3.fromRGB(218, 178, 62),
	ClipboardWood = Color3.fromRGB(116, 78, 46),
	ClipSilver = Color3.fromRGB(196, 202, 208),
})

type PartOffset = {
	part: Part,
	offset: CFrame,
}

type StudentAnim = {
	headPivotCF: CFrame,
	headParts: { PartOffset },
	armPivotCF: CFrame,
	armParts: { PartOffset },
	phase: number,
	headSpeed: number,
	writeSpeed: number,
}

type TeacherPartOffset = {
	part: Part,
	offset: CFrame,
}

type TeacherState = {
	waypoints: { Vector3 },
	currentIndex: number,
	direction: number,
	position: Vector3,
	yaw: number,
	pauseTimer: number,
	walkPhase: number,
	walkBlend: number,
	bodyParts: { TeacherPartOffset },
	headPivot: CFrame,
	headParts: { TeacherPartOffset },
	legLPivot: CFrame,
	legLParts: { TeacherPartOffset },
	legRPivot: CFrame,
	legRParts: { TeacherPartOffset },
	armRPivot: CFrame,
	armRParts: { TeacherPartOffset },
	scanPhase: number,
}

type TeacherProfile = {
	isFemale: boolean,
	hasHijab: boolean,
	hasPeci: boolean,
	hasGlasses: boolean,
}

local TEACHER_PROFILES: { [number]: TeacherProfile } = {
	[1] = { isFemale = true, hasHijab = true, hasPeci = false, hasGlasses = false },
	[2] = { isFemale = false, hasHijab = false, hasPeci = true, hasGlasses = false },
	[3] = { isFemale = true, hasHijab = false, hasPeci = false, hasGlasses = true },
	[4] = { isFemale = false, hasHijab = false, hasPeci = false, hasGlasses = true },
	[5] = { isFemale = true, hasHijab = true, hasPeci = false, hasGlasses = true },
	[6] = { isFemale = false, hasHijab = false, hasPeci = true, hasGlasses = false },
}

type DeskSurface = {
	part: BasePart,
	topY: number,
}

local activeNpcFolder: Folder? = nil
local isRunning = false
local runId = 0
local loopThread: thread? = nil
local studentAnims: { StudentAnim } = {}
local teacherStates: { TeacherState } = {}
local moveParts: { BasePart } = {}
local moveCFrames: { CFrame } = {}

local function makeNpcPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	castShadow: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = if castShadow == nil then false else castShadow
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

local function makeHeadPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3
): Part
	local head = makeNpcPart(parent, name, size, cframe, color, Enum.Material.SmoothPlastic, true)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.12, 1.12, 1.12)
	mesh.Parent = head
	return head
end

local function addFaceParts(
	model: Model,
	headCF: CFrame,
	baseOffset: CFrame,
	headSize: Vector3,
	scale: number,
	targetList: { PartOffset },
	hasGlasses: boolean
)
	local frontZ = -headSize.Z * 0.505
	local eyeY = headSize.Y * 0.08
	local eyeX = headSize.X * 0.21
	local eyeSize = Vector3.new(0.11, 0.13, 0.04) * scale

	local eyeLOff = CFrame.new(-eyeX, eyeY, frontZ)
	local eyeROff = CFrame.new(eyeX, eyeY, frontZ)
	local smileOff = CFrame.new(0, -headSize.Y * 0.20, frontZ)

	local eyeL = makeNpcPart(model, "EyeL", eyeSize, headCF * eyeLOff, SD_COLORS.EyeDark)
	local eyeR = makeNpcPart(model, "EyeR", eyeSize, headCF * eyeROff, SD_COLORS.EyeDark)
	local smile = makeNpcPart(
		model,
		"Smile",
		Vector3.new(0.24, 0.05, 0.04) * scale,
		headCF * smileOff,
		SD_COLORS.SmileDark
	)

	table.insert(targetList, { part = eyeL, offset = baseOffset * eyeLOff })
	table.insert(targetList, { part = eyeR, offset = baseOffset * eyeROff })
	table.insert(targetList, { part = smile, offset = baseOffset * smileOff })

	if hasGlasses then
		local barZ = frontZ - 0.03 * scale
		local rimThickness = 0.045 * scale
		local rimW = 0.26 * scale
		local rimH = 0.18 * scale
		local bridgeOff = CFrame.new(0, eyeY + 0.01 * scale, barZ)
		local bridge = makeNpcPart(
			model,
			"GlassesBridge",
			Vector3.new(eyeX * 1.1, rimThickness, 0.04 * scale),
			headCF * bridgeOff,
			SD_COLORS.GlassesFrame
		)
		table.insert(targetList, { part = bridge, offset = baseOffset * bridgeOff })

		for _, side in ipairs({ -1, 1 }) do
			local cx = side * eyeX
			local topOff = CFrame.new(cx, eyeY + rimH / 2, barZ)
			local botOff = CFrame.new(cx, eyeY - rimH / 2, barZ)
			local outOff = CFrame.new(cx + side * (rimW / 2), eyeY, barZ)
			local inOff = CFrame.new(cx - side * (rimW / 2), eyeY, barZ)
			local top = makeNpcPart(
				model,
				"GlassesTop",
				Vector3.new(rimW, rimThickness, 0.04 * scale),
				headCF * topOff,
				SD_COLORS.GlassesFrame
			)
			local bot = makeNpcPart(
				model,
				"GlassesBot",
				Vector3.new(rimW, rimThickness, 0.04 * scale),
				headCF * botOff,
				SD_COLORS.GlassesFrame
			)
			local out = makeNpcPart(
				model,
				"GlassesSide",
				Vector3.new(rimThickness, rimH + rimThickness, 0.04 * scale),
				headCF * outOff,
				SD_COLORS.GlassesFrame
			)
			local inn = makeNpcPart(
				model,
				"GlassesInner",
				Vector3.new(rimThickness, rimH + rimThickness, 0.04 * scale),
				headCF * inOff,
				SD_COLORS.GlassesFrame
			)
			table.insert(targetList, { part = top, offset = baseOffset * topOff })
			table.insert(targetList, { part = bot, offset = baseOffset * botOff })
			table.insert(targetList, { part = out, offset = baseOffset * outOff })
			table.insert(targetList, { part = inn, offset = baseOffset * inOff })
		end
	end
end

local function collectDeskSurfaces(room: Instance): { DeskSurface }
	local surfaces: { DeskSurface } = {}
	for _, desc in ipairs(room:GetDescendants()) do
		if desc:IsA("BasePart") then
			local lower = string.lower(desc.Name)
			local isDeskLike = string.find(lower, "desk") ~= nil
				or string.find(lower, "table") ~= nil
				or string.find(lower, "meja") ~= nil
				or lower == "top"
			local maxHoriz = math.max(desc.Size.X, desc.Size.Z)
			local minHoriz = math.min(desc.Size.X, desc.Size.Z)
			if isDeskLike and maxHoriz >= 1.2 and minHoriz >= 0.8 and desc.Size.Y <= 0.55 then
				table.insert(surfaces, {
					part = desc,
					topY = desc.Position.Y + desc.Size.Y / 2,
				})
			end
		end
	end
	return surfaces
end

local function clampPointOnPartTop(part: BasePart, worldPos: Vector3, topY: number): Vector3
	local localPos = part.CFrame:PointToObjectSpace(worldPos)
	local halfX = part.Size.X / 2
	local halfZ = part.Size.Z / 2
	local marginX = math.min(0.48, math.max(0.05, halfX - 0.1))
	local marginZ = math.min(0.58, math.max(0.05, halfZ - 0.1))
	local clampedX = if halfX > marginX
		then math.clamp(localPos.X, -(halfX - marginX), halfX - marginX)
		else 0
	local clampedZ = if halfZ > marginZ
		then math.clamp(localPos.Z, -(halfZ - marginZ), halfZ - marginZ)
		else 0
	local adjusted = part.CFrame:PointToWorldSpace(Vector3.new(clampedX, localPos.Y, clampedZ))
	return Vector3.new(adjusted.X, topY, adjusted.Z)
end

local function findPaperCFrame(
	room: Instance,
	seatTopCF: CFrame,
	deskSurfaces: { DeskSurface },
	rng: Random
): (CFrame, number)
	local studs = Config.STUDS_PER_METER
	local flatLook = Vector3.new(seatTopCF.LookVector.X, 0, seatTopCF.LookVector.Z)
	if flatLook.Magnitude < 0.01 then
		flatLook = Vector3.new(0, 0, 1) -- South default (+Z)
	else
		flatLook = flatLook.Unit
	end
	local flatRight = flatLook:Cross(Vector3.yAxis).Unit

	local jitterX = rng:NextNumber(-0.07, 0.07)
	local yaw = math.rad(rng:NextNumber(-7, 7))
	local minDeskDy = 0.08 * studs
	local maxDeskDy = 0.40 * studs

	-- Primary: raycast straight down onto the wooden desk surface in front of the ExamSeat
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Include
	rayParams.FilterDescendantsInstances = { room }
	rayParams.IgnoreWater = true

	local probeDistancesM = { 0.38, 0.44, 0.32, 0.50 }
	local hitPos: Vector3? = nil
	local hitTopY: number? = nil

	for _, distM in ipairs(probeDistancesM) do
		local probeXZ = seatTopCF.Position + flatRight * jitterX + flatLook * (distM * studs)
		local rayOrigin = Vector3.new(probeXZ.X, seatTopCF.Position.Y + 0.45 * studs, probeXZ.Z)
		local result = Workspace:Raycast(rayOrigin, Vector3.new(0, -0.55 * studs, 0), rayParams)
		if result and result.Normal.Y > 0.7 and not result.Instance:IsA("Seat") then
			local lowerName = string.lower(result.Instance.Name)
			local dy = result.Position.Y - seatTopCF.Position.Y
			if string.find(lowerName, "bench") == nil and dy >= minDeskDy and dy <= maxDeskDy then
				local topY = result.Position.Y
				hitTopY = topY
				hitPos = clampPointOnPartTop(
					result.Instance,
					Vector3.new(probeXZ.X, topY, probeXZ.Z),
					topY
				)
				break
			end
		end
	end

	-- Secondary: orientation-independent part-bounds lookup across collected desk surfaces
	if hitPos == nil or hitTopY == nil then
		local probeWorld = seatTopCF.Position + flatRight * jitterX + flatLook * (0.38 * studs)
		local bestDist = math.huge
		local bestSurf: DeskSurface? = nil

		for _, surf in ipairs(deskSurfaces) do
			local dy = surf.topY - seatTopCF.Position.Y
			if dy >= minDeskDy and dy <= maxDeskDy then
				local inPart = surf.part.CFrame:PointToObjectSpace(probeWorld)
				local halfX = surf.part.Size.X / 2
				local halfZ = surf.part.Size.Z / 2
				if math.abs(inPart.X) <= halfX + 0.35 and math.abs(inPart.Z) <= halfZ + 0.35 then
					local overX = math.max(0, math.abs(inPart.X) - halfX)
					local overZ = math.max(0, math.abs(inPart.Z) - halfZ)
					local score = overX + overZ + math.abs(dy - 0.21 * studs)
					if score < bestDist then
						bestDist = score
						bestSurf = surf
					end
				end
			end
		end

		if bestSurf then
			hitTopY = bestSurf.topY
			hitPos = clampPointOnPartTop(bestSurf.part, probeWorld, bestSurf.topY)
		end
	end

	-- Tertiary: scale-aware geometric fallback directly in front of the ExamSeat
	local finalTopY = hitTopY or (seatTopCF.Position.Y + 0.21 * studs)
	local finalPos = hitPos
		or (
			Vector3.new(seatTopCF.Position.X, finalTopY, seatTopCF.Position.Z)
			+ flatRight * jitterX
			+ flatLook * (0.38 * studs)
		)

	local paperCenter = Vector3.new(finalPos.X, finalTopY + 0.015, finalPos.Z)
	local paperCF = CFrame.lookAt(paperCenter, paperCenter + flatLook) * CFrame.Angles(0, yaw, 0)
	return paperCF, finalTopY
end

local function spawnStudent(
	parent: Folder,
	room: Instance,
	seat: Seat,
	grade: number,
	index: number,
	deskSurfaces: { DeskSurface },
	expectedFloorY: number,
	rng: Random
): StudentAnim
	local model = Instance.new("Model")
	model.Name = string.format("Student_K%d_%02d", grade, index)

	local scale = 0.92 + (math.clamp(grade, 1, 6) - 1) * 0.032
	local isGirl = rng:NextNumber() < 0.5
	local hasHijab = isGirl and rng:NextNumber() < 0.45
	local skinColor = SKIN_TONES[rng:NextInteger(1, #SKIN_TONES)]
	local hairColor = HAIR_COLORS[rng:NextInteger(1, #HAIR_COLORS)]

	local seatTopCF = seat.CFrame * CFrame.new(0, seat.Size.Y / 2, 0)
	local floorDrop = seatTopCF.Position.Y - expectedFloorY
	local useFloorDrop = floorDrop > 0.7 and floorDrop < 3.0
	local shoeBottomY = if useFloorDrop then -floorDrop else -0.48 * Config.STUDS_PER_METER

	-- Hips & lower uniform (Indonesian SD red-maroon)
	makeNpcPart(
		model,
		"Pelvis",
		Vector3.new(1.10, 0.36, 0.70) * scale,
		seatTopCF * CFrame.new(0, 0.18 * scale, 0.04 * scale),
		SD_COLORS.UniformMaroon,
		Enum.Material.Fabric,
		true
	)
	makeNpcPart(
		model,
		"Belt",
		Vector3.new(1.13, 0.09, 0.73) * scale,
		seatTopCF * CFrame.new(0, 0.35 * scale, 0.04 * scale),
		SD_COLORS.ShoeBlack
	)

	local legZ = -0.72 * scale
	local shoeH = 0.20 * scale
	local sockH = 0.26 * scale
	local shoeCenterY = shoeBottomY + shoeH / 2
	local sockCenterY = shoeBottomY + shoeH + sockH / 2
	local shinTopY = 0.08 * scale
	local shinBottomY = sockCenterY + sockH / 2
	local shinH = math.max(0.18 * scale, shinTopY - shinBottomY)
	local shinCenterY = (shinTopY + shinBottomY) / 2

	if isGirl then
		makeNpcPart(
			model,
			"Skirt",
			Vector3.new(1.20, 0.38, 0.94) * scale,
			seatTopCF * CFrame.new(0, 0.17 * scale, -0.26 * scale),
			SD_COLORS.UniformMaroon,
			Enum.Material.Fabric,
			true
		)
		makeNpcPart(
			model,
			"SkirtFront",
			Vector3.new(1.16, 0.34, 0.32) * scale,
			seatTopCF * CFrame.new(0, 0.02 * scale, -0.68 * scale),
			SD_COLORS.UniformMaroonDark,
			Enum.Material.Fabric
		)
	else
		for _, side in ipairs({ -1, 1 }) do
			makeNpcPart(
				model,
				if side < 0 then "ThighL" else "ThighR",
				Vector3.new(0.45, 0.34, 0.76) * scale,
				seatTopCF * CFrame.new(side * 0.28 * scale, 0.17 * scale, -0.40 * scale),
				SD_COLORS.UniformMaroon,
				Enum.Material.Fabric,
				true
			)
		end
	end

	for _, side in ipairs({ -1, 1 }) do
		local x = side * 0.27 * scale
		makeNpcPart(
			model,
			if side < 0 then "ShinL" else "ShinR",
			Vector3.new(0.36, shinH, 0.36) * scale,
			seatTopCF * CFrame.new(x, shinCenterY, legZ),
			skinColor
		)
		makeNpcPart(
			model,
			if side < 0 then "SockL" else "SockR",
			Vector3.new(0.38, sockH, 0.38) * scale,
			seatTopCF * CFrame.new(x, sockCenterY, legZ),
			SD_COLORS.ShirtWhite
		)
		makeNpcPart(
			model,
			if side < 0 then "ShoeL" else "ShoeR",
			Vector3.new(0.40, shoeH, 0.60) * scale,
			seatTopCF * CFrame.new(x, shoeCenterY, legZ - 0.09 * scale),
			SD_COLORS.ShoeBlack
		)
	end

	-- Upper body leaning subtly forward over the exam sheet
	local waistCF = seatTopCF * CFrame.new(0, 0.36 * scale, 0.04 * scale)
	local torsoCF = waistCF * CFrame.Angles(-math.rad(11), 0, 0) * CFrame.new(0, 0.56 * scale, 0)

	makeNpcPart(
		model,
		"Torso",
		Vector3.new(1.10, 1.14, 0.54) * scale,
		torsoCF,
		SD_COLORS.ShirtWhite,
		Enum.Material.Fabric,
		true
	)
	makeNpcPart(
		model,
		"Tie",
		Vector3.new(0.13, 0.52, 0.05) * scale,
		torsoCF * CFrame.new(0, 0.14 * scale, -0.29 * scale),
		SD_COLORS.UniformMaroon
	)
	makeNpcPart(
		model,
		"PocketBadge",
		Vector3.new(0.18, 0.14, 0.05) * scale,
		torsoCF * CFrame.new(0.27 * scale, 0.22 * scale, -0.28 * scale),
		SD_COLORS.UniformMaroon
	)

	-- Short sleeves (white)
	makeNpcPart(
		model,
		"SleeveL",
		Vector3.new(0.34, 0.44, 0.36) * scale,
		torsoCF
			* CFrame.new(-0.70 * scale, 0.28 * scale, -0.06 * scale)
			* CFrame.Angles(math.rad(28), 0, 0),
		SD_COLORS.ShirtWhite,
		Enum.Material.Fabric
	)
	makeNpcPart(
		model,
		"SleeveR",
		Vector3.new(0.34, 0.44, 0.36) * scale,
		torsoCF
			* CFrame.new(0.70 * scale, 0.28 * scale, -0.06 * scale)
			* CFrame.Angles(math.rad(28), 0, 0),
		SD_COLORS.ShirtWhite,
		Enum.Material.Fabric
	)

	-- Exam sheet & subtle printed header line grounded cleanly on the wooden desk
	local paperCF, paperTopY = findPaperCFrame(room, seatTopCF, deskSurfaces, rng)
	makeNpcPart(
		model,
		"ExamPaper",
		Vector3.new(0.88, 0.022, 1.12),
		paperCF,
		SD_COLORS.PaperWhite,
		Enum.Material.SmoothPlastic
	)
	makeNpcPart(
		model,
		"PaperHeader",
		Vector3.new(0.68, 0.025, 0.12),
		paperCF * CFrame.new(0, 0.004, -0.37),
		SD_COLORS.PaperLine,
		Enum.Material.SmoothPlastic
	)

	-- Left forearm resting calmly on top of the desk beside the exam paper
	local elbowLWorld = (torsoCF * CFrame.new(-0.68 * scale, 0.10 * scale, -0.14 * scale)).Position
	local rawHandL = (paperCF * CFrame.new(-0.28, 0.10 * scale, 0.22)).Position
	local handLDelta = rawHandL - elbowLWorld
	local handLDist = handLDelta.Magnitude
	local clampedLDist = math.clamp(handLDist, 0.55 * scale, 1.48 * scale)
	local handLWorld = if handLDist > 0.01
		then elbowLWorld + (handLDelta / handLDist) * clampedLDist
		else elbowLWorld + seatTopCF.LookVector * (0.72 * scale)
	handLWorld =
		Vector3.new(handLWorld.X, math.max(handLWorld.Y, paperTopY + 0.10 * scale), handLWorld.Z)
	local forearmLLen = math.clamp((handLWorld - elbowLWorld).Magnitude, 0.55 * scale, 1.45 * scale)
	makeNpcPart(
		model,
		"ForearmL",
		Vector3.new(0.24 * scale, 0.22 * scale, forearmLLen),
		CFrame.lookAt((elbowLWorld + handLWorld) / 2, handLWorld),
		skinColor
	)

	-- Animated head group
	local headPivotCF = torsoCF
		* CFrame.new(0, 0.58 * scale, 0)
		* CFrame.Angles(-math.rad(14), 0, 0)
	local headSize = Vector3.new(0.84, 0.84, 0.84) * scale
	local headLocalOffset = CFrame.new(0, 0.44 * scale, 0)
	local headCF = headPivotCF * headLocalOffset
	local headParts: { PartOffset } = {}

	local head = makeHeadPart(model, "Head", headSize, headCF, skinColor)
	table.insert(headParts, { part = head, offset = headLocalOffset })
	addFaceParts(model, headCF, headLocalOffset, headSize, scale, headParts, false)

	if hasHijab then
		local capOff = headLocalOffset * CFrame.new(0, 0.10 * scale, 0.06 * scale)
		local backOff = headLocalOffset * CFrame.new(0, -0.06 * scale, 0.18 * scale)
		local drapeOff = headLocalOffset * CFrame.new(0, -0.44 * scale, -0.14 * scale)
		table.insert(headParts, {
			part = makeNpcPart(
				model,
				"HijabCap",
				Vector3.new(0.94, 0.84, 0.90) * scale,
				headPivotCF * capOff,
				SD_COLORS.ShirtWhite,
				Enum.Material.Fabric,
				true
			),
			offset = capOff,
		})
		table.insert(headParts, {
			part = makeNpcPart(
				model,
				"HijabBack",
				Vector3.new(0.96, 0.72, 0.62) * scale,
				headPivotCF * backOff,
				SD_COLORS.ShirtWhite,
				Enum.Material.Fabric
			),
			offset = backOff,
		})
		table.insert(headParts, {
			part = makeNpcPart(
				model,
				"HijabDrape",
				Vector3.new(0.86, 0.34, 0.46) * scale,
				headPivotCF * drapeOff,
				SD_COLORS.ShirtWhite,
				Enum.Material.Fabric
			),
			offset = drapeOff,
		})
	else
		local capOff = headLocalOffset * CFrame.new(0, 0.32 * scale, 0.02 * scale)
		local backOff = headLocalOffset * CFrame.new(0, 0.04 * scale, 0.32 * scale)
		table.insert(headParts, {
			part = makeNpcPart(
				model,
				"HairTop",
				Vector3.new(0.90, 0.34, 0.90) * scale,
				headPivotCF * capOff,
				hairColor
			),
			offset = capOff,
		})
		table.insert(headParts, {
			part = makeNpcPart(
				model,
				"HairBack",
				Vector3.new(0.88, if isGirl then 0.68 else 0.42, 0.28) * scale,
				headPivotCF * backOff,
				hairColor
			),
			offset = backOff,
		})
		if isGirl then
			local puffOff = headLocalOffset * CFrame.new(0, -0.02 * scale, 0.48 * scale)
			table.insert(headParts, {
				part = makeNpcPart(
					model,
					"HairTail",
					Vector3.new(0.32, 0.44, 0.28) * scale,
					headPivotCF * puffOff,
					hairColor
				),
				offset = puffOff,
			})
		end
	end

	-- Animated right writing arm + yellow wooden pencil aligned directly onto the exam paper
	local elbowRWorld = (torsoCF * CFrame.new(0.68 * scale, 0.10 * scale, -0.14 * scale)).Position
	local rawHandR = (paperCF * CFrame.new(0.20, 0.11 * scale, 0.24)).Position
	local handRDelta = rawHandR - elbowRWorld
	local handRDist = handRDelta.Magnitude
	local clampedRDist = math.clamp(handRDist, 0.55 * scale, 1.48 * scale)
	local handRWorld = if handRDist > 0.01
		then elbowRWorld + (handRDelta / handRDist) * clampedRDist
		else elbowRWorld + seatTopCF.LookVector * (0.72 * scale)
	handRWorld =
		Vector3.new(handRWorld.X, math.max(handRWorld.Y, paperTopY + 0.10 * scale), handRWorld.Z)

	local armPivotCF = CFrame.lookAt(elbowRWorld, handRWorld)
	local forearmRLen = math.clamp((handRWorld - elbowRWorld).Magnitude, 0.55 * scale, 1.45 * scale)
	local forearmOff = CFrame.new(0, 0, -forearmRLen * 0.5)

	local paperLook = Vector3.new(paperCF.LookVector.X, 0, paperCF.LookVector.Z)
	if paperLook.Magnitude < 0.01 then
		paperLook = Vector3.new(0, 0, 1)
	else
		paperLook = paperLook.Unit
	end
	local paperRight = paperLook:Cross(Vector3.yAxis).Unit

	local writeSpotWorld = (paperCF * CFrame.new(0.11, 0.03, 0.11)).Position
	local pencilTopWorld = writeSpotWorld
		+ paperRight * (0.16 * scale)
		+ Vector3.new(0, 0.38 * scale, 0)
		- paperLook * (0.28 * scale)
	local pencilDir = (writeSpotWorld - pencilTopWorld).Unit
	local pencilShaftLen = 0.46 * scale
	local pencilTipLen = 0.10 * scale
	local pencilShaftCenter = writeSpotWorld - pencilDir * (pencilTipLen + pencilShaftLen * 0.5)
	local pencilTipCenter = writeSpotWorld - pencilDir * (pencilTipLen * 0.5)
	local pencilShaftOff =
		armPivotCF:ToObjectSpace(CFrame.lookAt(pencilShaftCenter, writeSpotWorld))
	local pencilTipOff = armPivotCF:ToObjectSpace(CFrame.lookAt(pencilTipCenter, writeSpotWorld))

	local armParts: { PartOffset } = {}
	table.insert(armParts, {
		part = makeNpcPart(
			model,
			"ForearmR",
			Vector3.new(0.24 * scale, 0.22 * scale, forearmRLen),
			armPivotCF * forearmOff,
			skinColor
		),
		offset = forearmOff,
	})
	table.insert(armParts, {
		part = makeNpcPart(
			model,
			"Pencil",
			Vector3.new(0.06, 0.06, pencilShaftLen),
			armPivotCF * pencilShaftOff,
			SD_COLORS.PencilYellow
		),
		offset = pencilShaftOff,
	})
	table.insert(armParts, {
		part = makeNpcPart(
			model,
			"PencilTip",
			Vector3.new(0.045, 0.045, pencilTipLen),
			armPivotCF * pencilTipOff,
			SD_COLORS.PencilWood
		),
		offset = pencilTipOff,
	})

	model.Parent = parent

	return {
		headPivotCF = headPivotCF,
		headParts = headParts,
		armPivotCF = armPivotCF,
		armParts = armParts,
		phase = rng:NextNumber(0, math.pi * 2),
		headSpeed = rng:NextNumber(0.65, 1.15),
		writeSpeed = rng:NextNumber(2.8, 4.4),
	}
end

local function extractSortedWaypoints(room: Instance, expectedFloorY: number): { Vector3 }
	local wpFolder = room:FindFirstChild("PatrolWaypoints", true)
	if not wpFolder then
		return {}
	end

	type Entry = {
		order: number,
		name: string,
		pos: Vector3,
	}
	local entries: { Entry } = {}
	local snapTolerance = 0.5 * Config.STUDS_PER_METER

	for _, child in ipairs(wpFolder:GetChildren()) do
		local rawPos: Vector3? = nil
		if child:IsA("BasePart") then
			rawPos = child.Position
		elseif child:IsA("Attachment") then
			rawPos = child.WorldPosition
		end

		if rawPos then
			local attrOrder = child:GetAttribute("Order")
			local order: number
			if typeof(attrOrder) == "number" then
				order = attrOrder
			else
				local numStr = string.match(child.Name, "%d+")
				order = if numStr then (tonumber(numStr) or 999) else 999
			end

			local y = if math.abs(rawPos.Y - expectedFloorY) <= snapTolerance
				then expectedFloorY
				else rawPos.Y
			table.insert(entries, {
				order = order,
				name = child.Name,
				pos = Vector3.new(rawPos.X, y, rawPos.Z),
			})
		end
	end

	table.sort(entries, function(a, b)
		if a.order ~= b.order then
			return a.order < b.order
		end
		return a.name < b.name
	end)

	local result: { Vector3 } = {}
	for _, entry in ipairs(entries) do
		table.insert(result, entry.pos)
	end

	-- Guard endpoints against clipping into the classroom whiteboard / marker tray
	local whiteboard = room:FindFirstChild("Whiteboard", true)
	if whiteboard and whiteboard:IsA("BasePart") and #result >= 2 then
		local minClearance = 0.45 * Config.STUDS_PER_METER
		for _, endpointIdx in ipairs({ 1, #result }) do
			local wp = result[endpointIdx]
			local neighbor = result[if endpointIdx == 1 then 2 else #result - 1]
			local inWb = whiteboard.CFrame:PointToObjectSpace(wp)
			local halfX = whiteboard.Size.X / 2
			local halfZ = whiteboard.Size.Z / 2
			local nearX = math.abs(inWb.X) <= halfX + minClearance
			local nearZ = math.abs(inWb.Z) <= halfZ + minClearance
			if nearX and nearZ then
				local toNeighbor = Vector3.new(neighbor.X - wp.X, 0, neighbor.Z - wp.Z)
				if toNeighbor.Magnitude > 0.5 then
					local pushDist = math.min(minClearance * 0.65, toNeighbor.Magnitude * 0.35)
					result[endpointIdx] = wp + toNeighbor.Unit * pushDist
				end
			end
		end
	end

	return result
end

local function spawnTeacher(
	parent: Folder,
	grade: number,
	waypoints: { Vector3 },
	rng: Random
): TeacherState
	local profile = TEACHER_PROFILES[grade] or TEACHER_PROFILES[1]
	local skinColor = SKIN_TONES[rng:NextInteger(1, #SKIN_TONES)]
	local hairColor = HAIR_COLORS[rng:NextInteger(1, #HAIR_COLORS)]

	local model = Instance.new("Model")
	model.Name = string.format("Teacher_K%d", grade)

	local startPos = waypoints[1]
	local initialYaw = 0
	if #waypoints >= 2 then
		local delta = waypoints[2] - startPos
		initialYaw = math.atan2(-delta.X, -delta.Z)
	end

	local rootCF = CFrame.new(startPos) * CFrame.Angles(0, initialYaw, 0)
	local s = TEACHER_SCALE

	local bodyParts: { TeacherPartOffset } = {}
	local headParts: { TeacherPartOffset } = {}
	local legLParts: { TeacherPartOffset } = {}
	local legRParts: { TeacherPartOffset } = {}
	local armRParts: { TeacherPartOffset } = {}

	local function addBody(
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material?,
		castShadow: boolean?
	)
		local p = makeNpcPart(model, name, size, rootCF * offset, color, material, castShadow)
		table.insert(bodyParts, { part = p, offset = offset })
	end

	-- Torso & PNS khaki uniform details
	addBody(
		"Torso",
		Vector3.new(1.30, 1.48, 0.64) * s,
		CFrame.new(0, 2.74 * s, 0),
		PNS_COLORS.KhakiShirt,
		Enum.Material.Fabric,
		true
	)
	addBody(
		"Belt",
		Vector3.new(1.34, 0.14, 0.68) * s,
		CFrame.new(0, 2.02 * s, 0),
		PNS_COLORS.BeltDark
	)
	addBody(
		"NameTag",
		Vector3.new(0.28, 0.11, 0.04) * s,
		CFrame.new(0.34 * s, 3.04 * s, -0.33 * s),
		SD_COLORS.ShoeBlack
	)
	addBody(
		"KorpriBadge",
		Vector3.new(0.13, 0.13, 0.04) * s,
		CFrame.new(-0.34 * s, 3.06 * s, -0.33 * s),
		PNS_COLORS.BadgeGold
	)

	-- Left arm holding clipboard across chest
	addBody(
		"ArmLUpper",
		Vector3.new(0.38, 0.68, 0.38) * s,
		CFrame.new(-0.82 * s, 3.06 * s, -0.10 * s) * CFrame.Angles(math.rad(22), 0, math.rad(-8)),
		PNS_COLORS.KhakiShirt,
		Enum.Material.Fabric,
		true
	)
	addBody(
		"ArmLForearm",
		Vector3.new(0.30, 0.30, 0.72) * s,
		CFrame.new(-0.62 * s, 2.66 * s, -0.44 * s) * CFrame.Angles(math.rad(-8), math.rad(-26), 0),
		skinColor
	)
	-- Clipboard tilted slightly upward so the white attendance sheet is clearly visible
	local boardCF = CFrame.new(-0.32 * s, 2.72 * s, -0.68 * s)
		* CFrame.Angles(math.rad(32), math.rad(-14), math.rad(6))
	addBody("Clipboard", Vector3.new(0.62, 0.80, 0.05) * s, boardCF, PNS_COLORS.ClipboardWood)
	addBody(
		"ClipboardPaper",
		Vector3.new(0.52, 0.66, 0.03) * s,
		boardCF * CFrame.new(0, -0.02 * s, -0.035 * s),
		SD_COLORS.PaperWhite
	)
	addBody(
		"ClipboardClip",
		Vector3.new(0.22, 0.08, 0.07) * s,
		boardCF * CFrame.new(0, 0.34 * s, -0.04 * s),
		PNS_COLORS.ClipSilver,
		Enum.Material.Metal
	)

	-- Legs / Skirt
	local legLPivot = CFrame.new(-0.32 * s, 1.96 * s, 0)
	local legRPivot = CFrame.new(0.32 * s, 1.96 * s, 0)
	local shoeOffset = CFrame.new(0, -1.85 * s, -0.08 * s)
	local shoeSize = Vector3.new(0.46, 0.22, 0.68) * s

	if profile.isFemale then
		-- Long modest khaki skirt stays attached to body; shoes gently step underneath
		addBody(
			"Skirt",
			Vector3.new(1.30, 1.72, 0.66) * s,
			CFrame.new(0, 1.12 * s, 0),
			PNS_COLORS.KhakiPants,
			Enum.Material.Fabric,
			true
		)
	else
		local pantSize = Vector3.new(0.48, 1.72, 0.50) * s
		local pantOff = CFrame.new(0, -0.88 * s, 0)
		local legL = makeNpcPart(
			model,
			"LegL",
			pantSize,
			rootCF * legLPivot * pantOff,
			PNS_COLORS.KhakiPants,
			Enum.Material.Fabric,
			true
		)
		local legR = makeNpcPart(
			model,
			"LegR",
			pantSize,
			rootCF * legRPivot * pantOff,
			PNS_COLORS.KhakiPants,
			Enum.Material.Fabric,
			true
		)
		table.insert(legLParts, { part = legL, offset = pantOff })
		table.insert(legRParts, { part = legR, offset = pantOff })
	end

	local shoeL =
		makeNpcPart(model, "ShoeL", shoeSize, rootCF * legLPivot * shoeOffset, SD_COLORS.ShoeBlack)
	local shoeR =
		makeNpcPart(model, "ShoeR", shoeSize, rootCF * legRPivot * shoeOffset, SD_COLORS.ShoeBlack)
	table.insert(legLParts, { part = shoeL, offset = shoeOffset })
	table.insert(legRParts, { part = shoeR, offset = shoeOffset })

	-- Right arm (gentle walking swing)
	local armRPivot = CFrame.new(0.84 * s, 3.30 * s, 0)
	local sleeveROff = CFrame.new(0, -0.34 * s, 0)
	local forearmROff = CFrame.new(0, -0.94 * s, 0)
	local sleeveR = makeNpcPart(
		model,
		"SleeveR",
		Vector3.new(0.38, 0.68, 0.38) * s,
		rootCF * armRPivot * sleeveROff,
		PNS_COLORS.KhakiShirt,
		Enum.Material.Fabric,
		true
	)
	local forearmR = makeNpcPart(
		model,
		"ArmR",
		Vector3.new(0.32, 0.62, 0.32) * s,
		rootCF * armRPivot * forearmROff,
		skinColor
	)
	table.insert(armRParts, { part = sleeveR, offset = sleeveROff })
	table.insert(armRParts, { part = forearmR, offset = forearmROff })

	-- Head & subtle room-varied headwear
	local headSize = Vector3.new(0.88, 0.88, 0.88) * s
	local headBaseOff = CFrame.new(0, 3.96 * s, 0)
	local headCF = rootCF * headBaseOff
	local head = makeHeadPart(model, "Head", headSize, headCF, skinColor)
	table.insert(headParts, { part = head, offset = CFrame.identity })
	addFaceParts(model, headCF, CFrame.identity, headSize, s, headParts, profile.hasGlasses)

	if profile.hasHijab then
		local hCapOff = CFrame.new(0, 0.12 * s, 0.06 * s)
		local hBackOff = CFrame.new(0, -0.06 * s, 0.18 * s)
		local hDrapeOff = CFrame.new(0, -0.46 * s, -0.14 * s)
		table.insert(headParts, {
			part = makeNpcPart(
				model,
				"HijabCap",
				Vector3.new(0.98, 0.88, 0.94) * s,
				headCF * hCapOff,
				PNS_COLORS.HijabKhaki,
				Enum.Material.Fabric,
				true
			),
			offset = hCapOff,
		})
		table.insert(headParts, {
			part = makeNpcPart(
				model,
				"HijabBack",
				Vector3.new(1.00, 0.78, 0.64) * s,
				headCF * hBackOff,
				PNS_COLORS.HijabKhaki,
				Enum.Material.Fabric
			),
			offset = hBackOff,
		})
		table.insert(headParts, {
			part = makeNpcPart(
				model,
				"HijabDrape",
				Vector3.new(0.94, 0.40, 0.50) * s,
				headCF * hDrapeOff,
				PNS_COLORS.HijabKhaki,
				Enum.Material.Fabric
			),
			offset = hDrapeOff,
		})
	else
		local hairTopOff = CFrame.new(0, 0.34 * s, 0.02 * s)
		local hairBackOff = CFrame.new(0, 0.06 * s, 0.34 * s)
		table.insert(headParts, {
			part = makeNpcPart(
				model,
				"HairTop",
				Vector3.new(0.92, 0.34, 0.92) * s,
				headCF * hairTopOff,
				hairColor
			),
			offset = hairTopOff,
		})
		table.insert(headParts, {
			part = makeNpcPart(
				model,
				"HairBack",
				Vector3.new(0.90, if profile.isFemale then 0.64 else 0.42, 0.28) * s,
				headCF * hairBackOff,
				hairColor
			),
			offset = hairBackOff,
		})
		if profile.isFemale then
			local bunOff = CFrame.new(0, 0.02 * s, 0.52 * s)
			table.insert(headParts, {
				part = makeNpcPart(
					model,
					"HairBun",
					Vector3.new(0.42, 0.40, 0.32) * s,
					headCF * bunOff,
					hairColor
				),
				offset = bunOff,
			})
		elseif profile.hasPeci then
			local peciOff = CFrame.new(0, 0.46 * s, 0)
			table.insert(headParts, {
				part = makeNpcPart(
					model,
					"Peci",
					Vector3.new(0.90, 0.36, 0.94) * s,
					headCF * peciOff,
					PNS_COLORS.PeciBlack,
					Enum.Material.Fabric,
					true
				),
				offset = peciOff,
			})
		end
	end

	model.Parent = parent

	return {
		waypoints = waypoints,
		currentIndex = if #waypoints >= 2 then 2 else 1,
		direction = 1,
		position = startPos,
		yaw = initialYaw,
		pauseTimer = rng:NextNumber(0.2, 1.0),
		walkPhase = rng:NextNumber(0, math.pi * 2),
		walkBlend = 0,
		bodyParts = bodyParts,
		headPivot = headBaseOff,
		headParts = headParts,
		legLPivot = legLPivot,
		legLParts = legLParts,
		legRPivot = legRPivot,
		legRParts = legRParts,
		armRPivot = armRPivot,
		armRParts = armRParts,
		scanPhase = rng:NextNumber(0, math.pi * 2),
	}
end

local function shortestAngleDiff(from: number, to: number): number
	local diff = (to - from + math.pi) % (math.pi * 2) - math.pi
	return diff
end

local function updateLoop(myRunId: number)
	local lastClock = os.clock()
	local elapsed = 0

	while isRunning and runId == myRunId do
		task.wait(UPDATE_INTERVAL)
		if not isRunning or runId ~= myRunId then
			break
		end

		local now = os.clock()
		local dt = math.clamp(now - lastClock, 0, 0.25)
		lastClock = now
		elapsed += dt

		local idx = 0

		-- Update students: gentle writing bob & subtle head tilt
		for _, st in ipairs(studentAnims) do
			local pitch = math.sin(elapsed * st.headSpeed + st.phase) * 0.045
			local yaw = math.sin(elapsed * st.headSpeed * 0.55 + st.phase * 1.3) * 0.06
			local headCF = st.headPivotCF * CFrame.Angles(pitch, yaw, 0)
			for _, item in ipairs(st.headParts) do
				idx += 1
				moveParts[idx] = item.part
				moveCFrames[idx] = headCF * item.offset
			end

			local writeYaw = math.sin(elapsed * st.writeSpeed + st.phase) * 0.042
			local writePitch = math.cos(elapsed * st.writeSpeed * 1.4 + st.phase) * 0.016
			local armCF = st.armPivotCF * CFrame.Angles(writePitch, writeYaw, 0)
			for _, item in ipairs(st.armParts) do
				idx += 1
				moveParts[idx] = item.part
				moveCFrames[idx] = armCF * item.offset
			end
		end

		-- Update teachers: smooth ping-pong stroll along classroom patrol waypoints
		for _, t in ipairs(teacherStates) do
			local isMoving = false
			if #t.waypoints >= 2 then
				if t.pauseTimer > 0 then
					t.pauseTimer = math.max(0, t.pauseTimer - dt)
					-- Smoothly turn back toward the next aisle waypoint so proctor faces students
					local nextTarget = t.waypoints[t.currentIndex]
					local turnDelta = nextTarget - t.position
					local turnFlat = Vector3.new(turnDelta.X, 0, turnDelta.Z)
					if turnFlat.Magnitude > 0.05 then
						local turnDir = turnFlat.Unit
						local targetYaw = math.atan2(-turnDir.X, -turnDir.Z)
						local diff = shortestAngleDiff(t.yaw, targetYaw)
						local maxTurn = TEACHER_TURN_RATE * 0.75 * dt
						t.yaw += math.clamp(diff, -maxTurn, maxTurn)
					end
				else
					isMoving = true
					local target = t.waypoints[t.currentIndex]
					local delta = target - t.position
					local flat = Vector3.new(delta.X, 0, delta.Z)
					local dist = flat.Magnitude
					local step = TEACHER_SPEED * dt

					if dist <= step + 0.05 then
						t.position = Vector3.new(target.X, target.Y, target.Z)
						-- Bounce back and forth at corridor/aisle endpoints
						local nextIdx = t.currentIndex + t.direction
						if nextIdx > #t.waypoints then
							t.direction = -1
							t.currentIndex = #t.waypoints - 1
							t.pauseTimer = TEACHER_PAUSE_MIN
								+ (math.sin(elapsed + t.scanPhase) * 0.5 + 0.5)
									* (TEACHER_PAUSE_MAX - TEACHER_PAUSE_MIN)
						elseif nextIdx < 1 then
							t.direction = 1
							t.currentIndex = 2
							t.pauseTimer = TEACHER_PAUSE_MIN
								+ (math.cos(elapsed + t.scanPhase) * 0.5 + 0.5)
									* (TEACHER_PAUSE_MAX - TEACHER_PAUSE_MIN)
						else
							t.currentIndex = nextIdx
						end
					else
						local dir = flat / dist
						t.position += dir * step
						local targetYaw = math.atan2(-dir.X, -dir.Z)
						local diff = shortestAngleDiff(t.yaw, targetYaw)
						local maxTurn = TEACHER_TURN_RATE * dt
						t.yaw += math.clamp(diff, -maxTurn, maxTurn)
					end
				end
			end

			local blendTarget = if isMoving then 1 else 0
			t.walkBlend += (blendTarget - t.walkBlend) * math.min(1, dt * 6)
			if isMoving then
				t.walkPhase += dt * TEACHER_WALK_PHASE_RATE
			end

			local swing = math.sin(t.walkPhase) * 0.22 * t.walkBlend
			local bob = math.abs(math.sin(t.walkPhase)) * 0.06 * t.walkBlend
			local rootCF = CFrame.new(t.position.X, t.position.Y + bob, t.position.Z)
				* CFrame.Angles(0, t.yaw, 0)

			for _, item in ipairs(t.bodyParts) do
				idx += 1
				moveParts[idx] = item.part
				moveCFrames[idx] = rootCF * item.offset
			end

			local scanYaw = math.sin(elapsed * 0.75 + t.scanPhase)
				* (if isMoving then 0.08 else 0.24)
			local headCF = rootCF * t.headPivot * CFrame.Angles(-0.04, scanYaw, 0)
			for _, item in ipairs(t.headParts) do
				idx += 1
				moveParts[idx] = item.part
				moveCFrames[idx] = headCF * item.offset
			end

			local legLCF = rootCF * t.legLPivot * CFrame.Angles(swing, 0, 0)
			for _, item in ipairs(t.legLParts) do
				idx += 1
				moveParts[idx] = item.part
				moveCFrames[idx] = legLCF * item.offset
			end

			local legRCF = rootCF * t.legRPivot * CFrame.Angles(-swing, 0, 0)
			for _, item in ipairs(t.legRParts) do
				idx += 1
				moveParts[idx] = item.part
				moveCFrames[idx] = legRCF * item.offset
			end

			local armRCF = rootCF * t.armRPivot * CFrame.Angles(swing * 0.8, 0, 0)
			for _, item in ipairs(t.armRParts) do
				idx += 1
				moveParts[idx] = item.part
				moveCFrames[idx] = armRCF * item.offset
			end
		end

		if idx > 0 and activeNpcFolder and activeNpcFolder.Parent ~= nil then
			Workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end
end

function NpcService.cleanup(): ()
	isRunning = false
	runId += 1

	if loopThread and coroutine.running() ~= loopThread then
		pcall(task.cancel, loopThread)
	end
	loopThread = nil

	if activeNpcFolder then
		if activeNpcFolder.Parent ~= nil then
			activeNpcFolder:Destroy()
		end
		activeNpcFolder = nil
	end

	table.clear(studentAnims)
	table.clear(teacherStates)
	table.clear(moveParts)
	table.clear(moveCFrames)
end

function NpcService.init(mapRoot: Folder?): ()
	NpcService.cleanup()

	local resolvedRoot: Instance? = mapRoot or Workspace:FindFirstChild("SDNCimponMap")
	if not resolvedRoot then
		warn("[NpcService] SDNCimponMap not found; skipping NPC spawn")
		return
	end

	local interiors = resolvedRoot:FindFirstChild("Interiors")
	if not interiors then
		warn("[NpcService] Interiors folder not found; skipping NPC spawn")
		return
	end

	local existing = resolvedRoot:FindFirstChild("NPCs")
	if existing then
		existing:Destroy()
	end

	local npcFolder = Instance.new("Folder")
	npcFolder.Name = "NPCs"
	local studentsFolder = Instance.new("Folder")
	studentsFolder.Name = "Students"
	studentsFolder.Parent = npcFolder
	local teachersFolder = Instance.new("Folder")
	teachersFolder.Name = "Teachers"
	teachersFolder.Parent = npcFolder
	npcFolder.Parent = resolvedRoot
	activeNpcFolder = npcFolder

	local expectedFloorY = (Config.FLOOR_ELEVATION_M + FLOOR_SLAB_OFFSET_M) * Config.STUDS_PER_METER
	local rng = Random.new(SEED)

	local sortedRoomIds: { string } = {}
	for roomId in pairs(Config.ROOM_GRADE_MAP) do
		table.insert(sortedRoomIds, roomId)
	end
	table.sort(sortedRoomIds)

	for _, roomId in ipairs(sortedRoomIds) do
		local grade = Config.ROOM_GRADE_MAP[roomId]
		local room = interiors:FindFirstChild(roomId)
		if not room then
			continue
		end

		-- Collect non-player ExamSeats (never occupy ForPlayer == true seats)
		local nonPlayerSeats: { Seat } = {}
		local totalExamSeats = 0
		for _, desc in ipairs(room:GetDescendants()) do
			if desc:IsA("Seat") and desc.Name == "ExamSeat" then
				totalExamSeats += 1
				if desc:GetAttribute("ForPlayer") == false then
					table.insert(nonPlayerSeats, desc)
				end
			end
		end

		-- Sort deterministically by SeatIndex so selection is reproducible across server runs
		table.sort(nonPlayerSeats, function(a, b)
			local idxA = a:GetAttribute("SeatIndex")
			local idxB = b:GetAttribute("SeatIndex")
			local numA = if typeof(idxA) == "number" then idxA else 999
			local numB = if typeof(idxB) == "number" then idxB else 999
			if numA ~= numB then
				return numA < numB
			end
			return a.Position.Z > b.Position.Z
		end)

		local availableCount = #nonPlayerSeats
		if availableCount > 0 then
			-- 7 students in 18-seat rooms (kelas 1, 2, 6) and 9 students in 24-seat rooms (kelas 3, 4, 5)
			-- = 48 seated students total across all 6 classrooms
			local targetCount = if totalExamSeats >= 22 then 9 else 7
			targetCount = math.min(targetCount, availableCount)

			-- Group non-player seats by desk so we spread students evenly across all 3 columns & rows
			-- (at most 1 student per double desk first, like an authentic exam seating arrangement)
			local deskOrder: { Instance } = {}
			local deskSeats: { [Instance]: { Seat } } = {}
			for _, seat in ipairs(nonPlayerSeats) do
				local deskKey: Instance = seat.Parent or seat
				local bucket = deskSeats[deskKey]
				if not bucket then
					bucket = {}
					deskSeats[deskKey] = bucket
					table.insert(deskOrder, deskKey)
				end
				table.insert(bucket, seat)
			end

			-- Deterministically shuffle desk order so every column & row gets organic exam coverage
			for i = #deskOrder, 2, -1 do
				local j = rng:NextInteger(1, i)
				deskOrder[i], deskOrder[j] = deskOrder[j], deskOrder[i]
			end

			local chosenSeats: { Seat } = {}
			local remainingSeats: { Seat } = {}
			for _, deskKey in ipairs(deskOrder) do
				local bucket = deskSeats[deskKey]
				local pickIdx = rng:NextInteger(1, #bucket)
				if #chosenSeats < targetCount then
					table.insert(chosenSeats, bucket[pickIdx])
				end
				for bIdx, s in ipairs(bucket) do
					if bIdx ~= pickIdx then
						table.insert(remainingSeats, s)
					end
				end
			end

			-- Fallback if room has fewer desks than targetCount
			local extraIdx = 1
			while #chosenSeats < targetCount and extraIdx <= #remainingSeats do
				table.insert(chosenSeats, remainingSeats[extraIdx])
				extraIdx += 1
			end

			local deskSurfaces = collectDeskSurfaces(room)
			for i, seat in ipairs(chosenSeats) do
				local anim = spawnStudent(
					studentsFolder,
					room,
					seat,
					grade,
					i,
					deskSurfaces,
					expectedFloorY,
					rng
				)
				table.insert(studentAnims, anim)
			end
		end

		-- Spawn patrolling khaki PNS teacher proctor
		local waypoints = extractSortedWaypoints(room, expectedFloorY)
		if #waypoints >= 1 then
			local teacher = spawnTeacher(teachersFolder, grade, waypoints, rng)
			table.insert(teacherStates, teacher)
		end
	end

	-- Pre-size BulkMoveTo arrays once to avoid per-frame allocations
	local totalAnimatedParts = 0
	for _, st in ipairs(studentAnims) do
		totalAnimatedParts += #st.headParts + #st.armParts
	end
	for _, t in ipairs(teacherStates) do
		totalAnimatedParts += #t.bodyParts
			+ #t.headParts
			+ #t.legLParts
			+ #t.legRParts
			+ #t.armRParts
	end

	if totalAnimatedParts > 0 then
		moveParts = table.create(totalAnimatedParts)
		moveCFrames = table.create(totalAnimatedParts)
		isRunning = true
		local myRunId = runId
		loopThread = task.spawn(updateLoop, myRunId)
	end

	print(
		string.format(
			"[NpcService] Spawned %d students and %d teachers",
			#studentAnims,
			#teacherStates
		)
	)
end

return NpcService
