--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local VehicleService = {}

type VehicleState = {
	model: Model,
	chassis: BasePart,
	seat: VehicleSeat,
	driveVelocity: LinearVelocity,
	upright: AlignOrientation,
	prompt: ProximityPrompt?,
	headlight: BasePart?,
	headlightBeam: SpotLight?,
	taillight: BasePart?,
	spawnCFrame: CFrame,
	vehicleType: string,
	maxSpeed: number,
	turnSpeed: number,
	wheelOffsetY: number,
	yaw: number,
	currentSpeed: number,
	occupant: Humanoid?,
	rayParams: RaycastParams,
}

local RAY_ORIGIN_UP = 4.0
local RAY_LENGTH = 12.0
local FALL_RESET_Y = -30
local GROUND_DEADBAND = 0.03
local GROUND_DAMPING = 7.0
local MAX_VERTICAL_SPEED = 7.5

local HEADLIGHT_ON = Color3.fromRGB(255, 248, 222)
local HEADLIGHT_OFF = Color3.fromRGB(214, 206, 178)

local registeredModels: { [Model]: boolean } = {}
local activeVehicles: { [Model]: VehicleState } = {}
local heartbeatConn: RBXScriptConnection? = nil

local function setLightsActive(state: VehicleState, active: boolean)
	if state.headlightBeam then
		state.headlightBeam.Brightness = if active then 2.6 else 0.25
	end
	if state.headlight then
		state.headlight.Color = if active then HEADLIGHT_ON else HEADLIGHT_OFF
	end
	if state.taillight then
		state.taillight.Transparency = if active then 0 else 0.15
	end
end

local function stepVehicle(state: VehicleState, dt: number)
	local chassis = state.chassis
	local seat = state.seat
	if not chassis.Parent or not seat.Parent then
		activeVehicles[state.model] = nil
		return
	end

	-- Safety recovery if vehicle ever falls below the map
	if chassis.Position.Y < FALL_RESET_Y then
		state.currentSpeed = 0
		chassis.CFrame = state.spawnCFrame
		local _, sy, _ = state.spawnCFrame:ToOrientation()
		state.yaw = sy
		chassis.AssemblyLinearVelocity = Vector3.zero
		chassis.AssemblyAngularVelocity = Vector3.zero
		state.driveVelocity.VectorVelocity = Vector3.zero
		return
	end

	local throttle = seat.ThrottleFloat
	local steer = seat.SteerFloat

	-- Smooth acceleration / braking curve
	local targetSpeed = throttle * state.maxSpeed
	if throttle < -0.05 then
		-- Gentle reverse speed (half max speed feels natural on scooters & bicycles)
		targetSpeed = throttle * (state.maxSpeed * 0.5)
	end
	local accelRate = if math.abs(throttle) > 0.05 then 7.5 else 10.5
	local blend = math.clamp(dt * accelRate, 0, 1)
	state.currentSpeed += (targetSpeed - state.currentSpeed) * blend
	if math.abs(state.currentSpeed) < 0.08 and math.abs(throttle) < 0.05 then
		state.currentSpeed = 0
	end

	-- Responsive steering (inverted while reversing; gentle pivot allowed when nearly stopped)
	local steerSign = if state.currentSpeed < -0.5 then -1 else 1
	local speedFactor = if math.abs(state.currentSpeed) > 0.5 then 1.0 else 0.72
	state.yaw += -steer * steerSign * state.turnSpeed * speedFactor * dt

	-- Forward direction in Roblox (-Z local forward)
	local forward = Vector3.new(-math.sin(state.yaw), 0, -math.cos(state.yaw))

	-- Ground-hugging raycast (critically damped every frame to follow 0.40 m gate ramp smoothly without bouncing!)
	local origin = chassis.Position + Vector3.new(0, RAY_ORIGIN_UP, 0)
	local result = Workspace:Raycast(origin, Vector3.new(0, -RAY_LENGTH, 0), state.rayParams)
	local vy = 0
	if result then
		local targetY = result.Position.Y + state.wheelOffsetY
		local dy = targetY - chassis.Position.Y
		if math.abs(dy) > GROUND_DEADBAND then
			vy = math.clamp(dy * GROUND_DAMPING, -MAX_VERTICAL_SPEED, MAX_VERTICAL_SPEED)
		end
	else
		vy = -MAX_VERTICAL_SPEED
	end

	state.driveVelocity.VectorVelocity = forward * state.currentSpeed + Vector3.new(0, vy, 0)

	-- Keep upright with a subtle dynamic cornering lean on motorbikes/bicycles
	local speedNorm = math.clamp(math.abs(state.currentSpeed) / math.max(1, state.maxSpeed), 0, 1)
	local maxLeanRad = if state.vehicleType == "motor" then math.rad(7) else math.rad(9)
	local roll = -steer * speedNorm * maxLeanRad
	state.upright.CFrame = CFrame.Angles(0, state.yaw, 0) * CFrame.Angles(0, 0, roll)
end

local function snapToGround(state: VehicleState)
	local chassis = state.chassis
	local origin = chassis.Position + Vector3.new(0, RAY_ORIGIN_UP, 0)
	local result = Workspace:Raycast(origin, Vector3.new(0, -RAY_LENGTH, 0), state.rayParams)
	local targetY = if result then (result.Position.Y + state.wheelOffsetY) else chassis.Position.Y
	chassis.CFrame = CFrame.new(chassis.Position.X, targetY, chassis.Position.Z)
		* CFrame.Angles(0, state.yaw, 0)
end

local function ensureHeartbeat()
	if heartbeatConn ~= nil then
		return
	end
	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		local stepDt = math.min(dt, 0.05)

		if next(activeVehicles) == nil then
			if heartbeatConn then
				heartbeatConn:Disconnect()
				heartbeatConn = nil
			end
			return
		end

		for _, state in pairs(activeVehicles) do
			stepVehicle(state, stepDt)
		end
	end)
end

local function registerVehicle(model: Model)
	if registeredModels[model] then
		return
	end
	local chassisInst = model:FindFirstChild("Chassis")
	local seatInst = model:FindFirstChild("VehicleSeat")
	if not chassisInst or not chassisInst:IsA("BasePart") then
		return
	end
	if not seatInst or not seatInst:IsA("VehicleSeat") then
		return
	end

	local driveVelocity = chassisInst:FindFirstChild("DriveVelocity")
	local upright = chassisInst:FindFirstChild("UprightOrientation")
	if not driveVelocity or not driveVelocity:IsA("LinearVelocity") then
		return
	end
	if not upright or not upright:IsA("AlignOrientation") then
		return
	end

	registeredModels[model] = true

	local spawnAttr = model:GetAttribute("SpawnCFrame")
	local spawnCF = if typeof(spawnAttr) == "CFrame" then spawnAttr else chassisInst.CFrame
	local vTypeAttr = model:GetAttribute("VehicleType")
	local vehicleType = if type(vTypeAttr) == "string" then vTypeAttr else "motor"
	local maxSpeedAttr = model:GetAttribute("MaxSpeed")
	local maxSpeed = if type(maxSpeedAttr) == "number" then maxSpeedAttr else 24
	local turnSpeedAttr = model:GetAttribute("TurnSpeed")
	local turnSpeed = if type(turnSpeedAttr) == "number" then turnSpeedAttr else 2.2
	local wheelOffsetAttr = model:GetAttribute("WheelOffsetY")
	local wheelOffsetY = if type(wheelOffsetAttr) == "number" then wheelOffsetAttr else 1.15

	local promptInst = seatInst:FindFirstChild("MountPrompt")
	local prompt = if promptInst and promptInst:IsA("ProximityPrompt") then promptInst else nil

	local headlightInst = model:FindFirstChild("Headlight")
	local headlight = if headlightInst and headlightInst:IsA("BasePart") then headlightInst else nil
	local beamInst = if headlight then headlight:FindFirstChild("HeadlightBeam") else nil
	local headlightBeam = if beamInst and beamInst:IsA("SpotLight") then beamInst else nil
	local taillightInst = model:FindFirstChild("Taillight")
	local taillight = if taillightInst and taillightInst:IsA("BasePart") then taillightInst else nil

	local _, startYaw, _ = chassisInst.CFrame:ToOrientation()
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.RespectCanCollide = true
	rayParams.FilterDescendantsInstances = { model }

	local state: VehicleState = {
		model = model,
		chassis = chassisInst,
		seat = seatInst,
		driveVelocity = driveVelocity,
		upright = upright,
		prompt = prompt,
		headlight = headlight,
		headlightBeam = headlightBeam,
		taillight = taillight,
		spawnCFrame = spawnCF,
		vehicleType = vehicleType,
		maxSpeed = maxSpeed,
		turnSpeed = turnSpeed,
		wheelOffsetY = wheelOffsetY,
		yaw = startYaw,
		currentSpeed = 0,
		occupant = nil,
		rayParams = rayParams,
	}

	if prompt then
		prompt.Triggered:Connect(function(player: Player)
			if seatInst.Occupant ~= nil then
				return
			end
			local char = player.Character
			if not char then
				return
			end
			local hum = char:FindFirstChildOfClass("Humanoid")
			if not hum or hum.Health <= 0 or hum.Sit then
				return
			end
			seatInst:Sit(hum)
		end)
	end

	seatInst:GetPropertyChangedSignal("Occupant"):Connect(function()
		local occ = seatInst.Occupant
		if occ then
			state.occupant = occ
			local _, curYaw, _ = chassisInst.CFrame:ToOrientation()
			state.yaw = curYaw
			state.currentSpeed = 0

			local filterList: { Instance } = { model }
			if occ.Parent then
				table.insert(filterList, occ.Parent)
			end
			rayParams.FilterDescendantsInstances = filterList

			if prompt then
				prompt.Enabled = false
			end
			chassisInst.Anchored = false
			pcall(function()
				chassisInst:SetNetworkOwner(nil)
			end)
			driveVelocity.VectorVelocity = Vector3.zero
			driveVelocity.Enabled = true
			upright.CFrame = CFrame.Angles(0, state.yaw, 0)
			upright.Enabled = true
			setLightsActive(state, true)

			activeVehicles[model] = state
			ensureHeartbeat()
		else
			state.occupant = nil
			state.currentSpeed = 0
			activeVehicles[model] = nil

			driveVelocity.VectorVelocity = Vector3.zero
			driveVelocity.Enabled = false
			upright.Enabled = false
			chassisInst.AssemblyLinearVelocity = Vector3.zero
			chassisInst.AssemblyAngularVelocity = Vector3.zero

			-- Snap upright cleanly onto ground at current parked spot
			rayParams.FilterDescendantsInstances = { model }
			snapToGround(state)
			chassisInst.Anchored = true
			setLightsActive(state, false)
			if prompt then
				prompt.Enabled = true
			end
		end
	end)

	-- Keep parked vehicle safely grounded, anchored & lights dimmed on initial boot
	chassisInst.CanCollide = false
	snapToGround(state)
	setLightsActive(state, false)
	chassisInst.Anchored = true
end

local function bindVehiclesFolder(folder: Instance)
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("Model") then
			registerVehicle(child)
		end
	end
	folder.ChildAdded:Connect(function(child: Instance)
		if child:IsA("Model") then
			task.defer(registerVehicle, child)
		end
	end)
end

function VehicleService.init(mapRoot: Folder?)
	local root = mapRoot or Workspace:FindFirstChild("SDNCimponMap")
	if not root then
		task.spawn(function()
			local waited = Workspace:WaitForChild("SDNCimponMap", 30)
			if waited then
				local vf = waited:WaitForChild("Vehicles", 30)
				if vf then
					bindVehiclesFolder(vf)
				end
			end
		end)
		return
	end

	local vehiclesFolder = root:FindFirstChild("Vehicles")
	if vehiclesFolder then
		bindVehiclesFolder(vehiclesFolder)
	else
		task.spawn(function()
			local vf = root:WaitForChild("Vehicles", 15)
			if vf then
				bindVehiclesFolder(vf)
			end
		end)
	end

	-- Safety cleanup if a seated player leaves the game
	Players.PlayerRemoving:Connect(function(player: Player)
		local char = player.Character
		if not char then
			return
		end
		for _, state in pairs(activeVehicles) do
			if state.occupant and state.occupant.Parent == char then
				state.occupant = nil
			end
		end
	end)
end

export type ActiveVehicleInfo = {
	model: Model,
	vehicleType: string,
	speed: number,
	maxSpeed: number,
}

-- Safe read-only lookup for gameplay systems (e.g. DeliveryService); leaves physics untouched.
function VehicleService.getActiveVehicleInfo(userId: number): ActiveVehicleInfo?
	local player = Players:GetPlayerByUserId(userId)
	local char = if player then player.Character else nil
	if not char then
		return nil
	end
	for _, state in pairs(activeVehicles) do
		local occ = state.occupant
		if occ and occ.Parent == char and state.model.Parent then
			return {
				model = state.model,
				vehicleType = state.vehicleType,
				speed = math.abs(state.currentSpeed),
				maxSpeed = state.maxSpeed,
			}
		end
	end
	return nil
end

return VehicleService
