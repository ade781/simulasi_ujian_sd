--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local TrafficService = {}

local STUDS_PER_METER = Config.STUDS_PER_METER
local ROAD_Y = Config.ROAD_ELEVATION_M * STUDS_PER_METER
local ROAD_X_MIN = -50.0 * STUDS_PER_METER
local ROAD_X_MAX = 130.0 * STUDS_PER_METER
local ROAD_SPAN = ROAD_X_MAX - ROAD_X_MIN
local LANE_EAST_Z = 100.6 * STUDS_PER_METER
local LANE_WEST_Z = 97.4 * STUDS_PER_METER

local FOLDER_NAME = "AmbientTraffic"
local UPDATE_INTERVAL = 0.05 -- ~20 Hz single throttled Heartbeat update

local WHEEL_COLOR = Color3.fromRGB(36, 36, 40)
local METAL_COLOR = Color3.fromRGB(168, 174, 182)

type PartEntry = {
	part: BasePart,
	localOffset: CFrame,
}

type BikeState = {
	x: number,
	z: number,
	dir: number,
	speed: number,
	parts: { PartEntry },
}

local trafficFolder: Folder? = nil
local heartbeatConn: RBXScriptConnection? = nil
local activeMapRoot: Folder? = nil
local bikes: { BikeState } = {}
local moveParts: { BasePart } = {}
local moveCFrames: { CFrame } = {}
local accumulator = 0

local BIKE_SPECS = {
	{
		name = "Motor_East_01",
		startXM = -30.0,
		laneZ = LANE_EAST_Z,
		dir = 1,
		speedMS = 6.2,
		bodyColor = Color3.fromRGB(164, 38, 36),
		riderColor = Color3.fromRGB(48, 76, 118),
	},
	{
		name = "Motor_East_02",
		startXM = 55.0,
		laneZ = LANE_EAST_Z,
		dir = 1,
		speedMS = 5.4,
		bodyColor = Color3.fromRGB(38, 86, 132),
		riderColor = Color3.fromRGB(76, 108, 72),
	},
	{
		name = "Motor_West_01",
		startXM = 90.0,
		laneZ = LANE_WEST_Z,
		dir = -1,
		speedMS = 5.8,
		bodyColor = Color3.fromRGB(46, 50, 56),
		riderColor = Color3.fromRGB(136, 88, 54),
	},
}

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	castShadow: boolean,
	shape: Enum.PartType?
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
	part.CastShadow = castShadow
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		part.Shape = shape
	end
	part.Parent = parent
	return part
end

local function buildBike(parent: Folder, spec: typeof(BIKE_SPECS[1])): BikeState
	local model = Instance.new("Model")
	model.Name = spec.name
	model.Parent = parent

	local s = STUDS_PER_METER
	local wheelR = 0.28 * s
	local wheelW = 0.14 * s

	local body = makePart(
		model,
		"Body",
		Vector3.new(0.42, 0.44, 1.48) * s,
		spec.bodyColor,
		Enum.Material.SmoothPlastic,
		true
	)
	local frontWheel = makePart(
		model,
		"FrontWheel",
		Vector3.new(wheelW, wheelR * 2, wheelR * 2),
		WHEEL_COLOR,
		Enum.Material.SmoothPlastic,
		false,
		Enum.PartType.Cylinder
	)
	local rearWheel = makePart(
		model,
		"RearWheel",
		Vector3.new(wheelW, wheelR * 2, wheelR * 2),
		WHEEL_COLOR,
		Enum.Material.SmoothPlastic,
		false,
		Enum.PartType.Cylinder
	)
	local handlebar = makePart(
		model,
		"Handlebar",
		Vector3.new(0.68, 0.10, 0.12) * s,
		METAL_COLOR,
		Enum.Material.Metal,
		false
	)
	local rider = makePart(
		model,
		"Rider",
		Vector3.new(0.40, 0.88, 0.44) * s,
		spec.riderColor,
		Enum.Material.Fabric,
		false
	)

	-- Local -Z is forward
	local entries: { PartEntry } = {
		{ part = body, localOffset = CFrame.new(0, 0.60 * s, 0) },
		{ part = frontWheel, localOffset = CFrame.new(0, wheelR, -0.62 * s) },
		{ part = rearWheel, localOffset = CFrame.new(0, wheelR, 0.62 * s) },
		{ part = handlebar, localOffset = CFrame.new(0, 1.00 * s, -0.46 * s) },
		{ part = rider, localOffset = CFrame.new(0, 1.24 * s, 0.10 * s) },
	}

	model.PrimaryPart = body

	return {
		x = spec.startXM * s,
		z = spec.laneZ,
		dir = spec.dir,
		speed = spec.speedMS * s,
		parts = entries,
	}
end

local function isTrafficEnabled(): boolean
	local root = activeMapRoot
	if not root then
		return false
	end
	local attr = root:GetAttribute("TrafficEnabled")
	if attr == nil then
		return true
	end
	return attr == true
end

local function syncBulkMoveBuffers()
	local idx = 0
	for _, bike in ipairs(bikes) do
		local yaw = if bike.dir > 0 then -math.pi * 0.5 else math.pi * 0.5
		local rootCF = CFrame.new(bike.x, ROAD_Y, bike.z) * CFrame.Angles(0, yaw, 0)
		for _, entry in ipairs(bike.parts) do
			idx += 1
			moveParts[idx] = entry.part
			moveCFrames[idx] = rootCF * entry.localOffset
		end
	end
	if idx > 0 then
		Workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function stepTraffic(dt: number)
	if not isTrafficEnabled() then
		return
	end

	for _, bike in ipairs(bikes) do
		bike.x += bike.dir * bike.speed * dt
		if bike.dir > 0 and bike.x > ROAD_X_MAX then
			bike.x -= ROAD_SPAN
		elseif bike.dir < 0 and bike.x < ROAD_X_MIN then
			bike.x += ROAD_SPAN
		end
	end

	syncBulkMoveBuffers()
end

function TrafficService.stop()
	if heartbeatConn then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
	if trafficFolder then
		trafficFolder:Destroy()
		trafficFolder = nil
	end
	activeMapRoot = nil
	table.clear(bikes)
	table.clear(moveParts)
	table.clear(moveCFrames)
	accumulator = 0
end

function TrafficService.start(mapRoot: Folder)
	TrafficService.stop()

	local existing = mapRoot:FindFirstChild(FOLDER_NAME)
	if existing then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = mapRoot
	trafficFolder = folder
	activeMapRoot = mapRoot

	for _, spec in ipairs(BIKE_SPECS) do
		table.insert(bikes, buildBike(folder, spec))
	end

	-- Place motorbikes at initial positions immediately
	syncBulkMoveBuffers()

	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		accumulator += dt
		if accumulator < UPDATE_INTERVAL then
			return
		end
		local stepDt = accumulator
		accumulator = 0
		stepTraffic(stepDt)
	end)
end

return TrafficService
