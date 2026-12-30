--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local EnvironmentMotionService = {}

local UPDATE_INTERVAL = 0.05 -- ~20 Hz single throttled Heartbeat update
local STUDS_PER_METER = Config.STUDS_PER_METER
local BIRD_COUNT = 6
local BIRDS_FOLDER_NAME = "AmbientBirds"

-- Orbit center hovering over the school courtyard and adjacent rice paddies (meters)
local BIRD_ORBIT_CENTER_M = Vector3.new(38.0, 0.0, 24.0)
local BIRD_COLOR = Color3.fromRGB(54, 52, 58)
local BIRD_MATERIAL = Enum.Material.SmoothPlastic

type FanBladeState = {
	part: BasePart,
	baseCF: CFrame,
	speed: number,
	phase: number,
}

type FlagPartState = {
	part: BasePart,
	baseCF: CFrame,
	phaseOffset: number,
	amplitude: number,
	speed: number,
	swayShift: number,
}

type HazardTapeState = {
	part: BasePart,
	baseCF: CFrame,
	phaseOffset: number,
	amplitude: number,
	speed: number,
	swayShift: number,
}

type BirdState = {
	leftWing: Part,
	rightWing: Part,
	center: Vector3,
	radiusX: number,
	radiusZ: number,
	altitude: number,
	orbitSpeed: number,
	orbitPhase: number,
	flapSpeed: number,
	flapPhase: number,
	bobAmp: number,
	direction: number,
}

local heartbeatConn: RBXScriptConnection? = nil
local birdsFolder: Folder? = nil
local fans: { FanBladeState } = {}
local flags: { FlagPartState } = {}
local hazardTapes: { HazardTapeState } = {}
local birds: { BirdState } = {}
local elapsed = 0
local accumulator = 0

local function hasAnyKeyword(name: string, keywords: { string }): boolean
	for _, keyword in ipairs(keywords) do
		if string.find(name, keyword, 1, true) ~= nil then
			return true
		end
	end
	return false
end

local function isFanName(name: string): boolean
	return hasAnyKeyword(name, { "Fan", "Kipas" })
end

local function isBladeName(name: string): boolean
	return hasAnyKeyword(name, { "Blade", "Baling" })
end

local function isFlagName(name: string): boolean
	return hasAnyKeyword(name, { "Flag", "Bendera" })
end

local function collectFans(mapRoot: Folder)
	local trackedModels: { [Model]: boolean } = {}
	local trackedParts: { [BasePart]: boolean } = {}
	local fanIndex = 0

	for _, desc in ipairs(mapRoot:GetDescendants()) do
		if desc:IsA("Model") and isFanName(desc.Name) then
			trackedModels[desc] = true
			fanIndex += 1
			local speed = 3.6 + (fanIndex % 4) * 0.25
			local phase = fanIndex * 0.9

			local foundBlade = false
			for _, child in ipairs(desc:GetDescendants()) do
				if child:IsA("BasePart") and (isBladeName(child.Name) or isFanName(child.Name)) then
					foundBlade = true
					trackedParts[child] = true
					table.insert(fans, {
						part = child,
						baseCF = child.CFrame,
						speed = speed,
						phase = phase,
					})
				end
			end

			if not foundBlade then
				for _, child in ipairs(desc:GetDescendants()) do
					if
						child:IsA("BasePart")
						and child.Name ~= "Mount"
						and child.Name ~= "Downrod"
						and child.Name ~= "Hub"
					then
						trackedParts[child] = true
						table.insert(fans, {
							part = child,
							baseCF = child.CFrame,
							speed = speed,
							phase = phase,
						})
					end
				end
			end
		end
	end

	for _, desc in ipairs(mapRoot:GetDescendants()) do
		if desc:IsA("BasePart") and isFanName(desc.Name) and not trackedParts[desc] then
			local parentModel = desc:FindFirstAncestorOfClass("Model")
			if parentModel and trackedModels[parentModel] then
				continue
			end
			fanIndex += 1
			table.insert(fans, {
				part = desc,
				baseCF = desc.CFrame,
				speed = 3.6 + (fanIndex % 4) * 0.25,
				phase = fanIndex * 0.9,
			})
		end
	end
end

local function collectFlags(mapRoot: Folder)
	for _, desc in ipairs(mapRoot:GetDescendants()) do
		if desc:IsA("BasePart") and isFlagName(desc.Name) then
			local segNumStr = string.match(desc.Name, "_(%d+)$")
			local segIndex = if segNumStr then (tonumber(segNumStr) or 1) else 1
			local parent = desc.Parent
			local isIndoorCorner = parent ~= nil
				and parent:IsA("Model")
				and string.find(parent.Name, "BenderaSudut", 1, true) ~= nil

			if isIndoorCorner then
				table.insert(flags, {
					part = desc,
					baseCF = desc.CFrame,
					phaseOffset = (segIndex - 1) * 0.45,
					amplitude = 0.032,
					speed = 1.6,
					swayShift = 0.015,
				})
			else
				table.insert(flags, {
					part = desc,
					baseCF = desc.CFrame,
					phaseOffset = (segIndex - 1) * 0.72,
					amplitude = 0.06 + (segIndex - 1) * 0.025,
					speed = 2.6,
					swayShift = 0.04 * segIndex,
				})
			end
		end
	end
end

local function collectHazardTapes(mapRoot: Folder)
	local tapeIndex = 0
	for _, desc in ipairs(mapRoot:GetDescendants()) do
		if desc:IsA("BasePart") and string.find(desc.Name, "HazardTape_", 1, true) == 1 then
			tapeIndex += 1
			table.insert(hazardTapes, {
				part = desc,
				baseCF = desc.CFrame,
				phaseOffset = (tapeIndex - 1) * 0.65,
				amplitude = 0.022,
				speed = 1.9 + (tapeIndex % 3) * 0.18,
				swayShift = 0.035,
			})
		end
	end
end

local function makeWingPart(name: string, parent: Instance): Part
	local wing = Instance.new("Part")
	wing.Name = name
	wing.Size = Vector3.new(0.95, 0.05, 0.28)
	wing.Color = BIRD_COLOR
	wing.Material = BIRD_MATERIAL
	wing.Anchored = true
	wing.CanCollide = false
	wing.CanTouch = false
	wing.CanQuery = false
	wing.CastShadow = false
	wing.Parent = parent
	return wing
end

local function spawnAmbientBirds(mapRoot: Folder)
	local folder = Instance.new("Folder")
	folder.Name = BIRDS_FOLDER_NAME
	folder.Parent = mapRoot
	birdsFolder = folder

	local baseCenter = BIRD_ORBIT_CENTER_M * STUDS_PER_METER
	local configs = {
		{ rx = 22, rz = 18, alt = 25, speed = 0.22, phase = 0.0, dir = 1, flap = 6.2 },
		{ rx = 26, rz = 21, alt = 28, speed = 0.19, phase = 1.1, dir = 1, flap = 5.6 },
		{ rx = 31, rz = 24, alt = 31, speed = 0.16, phase = 2.3, dir = -1, flap = 5.1 },
		{ rx = 19, rz = 17, alt = 24, speed = 0.25, phase = 3.4, dir = 1, flap = 6.8 },
		{ rx = 35, rz = 28, alt = 34, speed = 0.15, phase = 4.5, dir = -1, flap = 4.8 },
		{ rx = 28, rz = 23, alt = 29, speed = 0.21, phase = 5.4, dir = 1, flap = 5.9 },
	}

	for i = 1, BIRD_COUNT do
		local cfg = configs[i]
		local model = Instance.new("Model")
		model.Name = "MorningBird_" .. tostring(i)
		model.Parent = folder

		local leftWing = makeWingPart("LeftWing", model)
		local rightWing = makeWingPart("RightWing", model)

		table.insert(birds, {
			leftWing = leftWing,
			rightWing = rightWing,
			center = baseCenter,
			radiusX = cfg.rx * STUDS_PER_METER,
			radiusZ = cfg.rz * STUDS_PER_METER,
			altitude = cfg.alt * STUDS_PER_METER,
			orbitSpeed = cfg.speed,
			orbitPhase = cfg.phase,
			flapSpeed = cfg.flap,
			flapPhase = i * 1.15,
			bobAmp = 0.45 * STUDS_PER_METER,
			direction = cfg.dir,
		})
	end
end

local function updateBirds(t: number)
	local halfSpan = 0.44
	for _, bird in ipairs(birds) do
		if bird.leftWing.Parent and bird.rightWing.Parent then
			local theta = bird.orbitPhase + bird.direction * t * bird.orbitSpeed
			local x = bird.center.X + math.cos(theta) * bird.radiusX
			local z = bird.center.Z + math.sin(theta) * bird.radiusZ
			local y = bird.altitude + math.sin(t * 0.9 + bird.flapPhase) * bird.bobAmp

			local vx = -math.sin(theta) * bird.radiusX * bird.direction
			local vz = math.cos(theta) * bird.radiusZ * bird.direction
			local pos = Vector3.new(x, y, z)
			local forward = Vector3.new(vx, 0, vz).Unit
			local rootCF = CFrame.lookAt(pos, pos + forward)

			-- Slight dihedral + gentle flap for V-shaped silhouette
			local flap = 0.28 + math.sin(t * bird.flapSpeed + bird.flapPhase) * 0.34
			bird.leftWing.CFrame = rootCF
				* CFrame.new(-halfSpan, 0, 0)
				* CFrame.Angles(0, math.rad(14), -flap)
			bird.rightWing.CFrame = rootCF
				* CFrame.new(halfSpan, 0, 0)
				* CFrame.Angles(0, math.rad(-14), flap)
		end
	end
end

local function stepMotion(t: number)
	for _, blade in ipairs(fans) do
		if blade.part.Parent then
			local angle = t * blade.speed + blade.phase
			blade.part.CFrame = blade.baseCF * CFrame.Angles(0, angle, 0)
		end
	end

	for _, flag in ipairs(flags) do
		local parent = flag.part.Parent
		if parent then
			if
				flag.part:GetAttribute("IsFlagRaising") == true
				or parent:GetAttribute("IsFlagRaising") == true
			then
				continue
			end
			local wave = math.sin(t * flag.speed - flag.phaseOffset)
			local flutter = math.cos(t * (flag.speed * 1.45) - flag.phaseOffset)
			local yaw = wave * flag.amplitude
			local roll = flutter * (flag.amplitude * 0.22)
			local shiftZ = wave * flag.swayShift
			flag.part.CFrame = flag.baseCF * CFrame.new(0, 0, shiftZ) * CFrame.Angles(0, yaw, roll)
		end
	end

	for _, tape in ipairs(hazardTapes) do
		if tape.part.Parent then
			local wave = math.sin(t * tape.speed - tape.phaseOffset)
			local flutter = math.cos(t * (tape.speed * 1.35) - tape.phaseOffset)
			local yaw = wave * tape.amplitude
			local pitch = flutter * (tape.amplitude * 0.35)
			local shiftZ = wave * tape.swayShift
			tape.part.CFrame = tape.baseCF
				* CFrame.new(0, 0, shiftZ)
				* CFrame.Angles(pitch, yaw, 0)
		end
	end

	updateBirds(t)
end

function EnvironmentMotionService.stop()
	if heartbeatConn then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
	if birdsFolder then
		birdsFolder:Destroy()
		birdsFolder = nil
	end
	table.clear(fans)
	table.clear(flags)
	table.clear(hazardTapes)
	table.clear(birds)
	elapsed = 0
	accumulator = 0
end

function EnvironmentMotionService.start(mapRoot: Folder)
	EnvironmentMotionService.stop()

	collectFans(mapRoot)
	collectFlags(mapRoot)
	collectHazardTapes(mapRoot)
	spawnAmbientBirds(mapRoot)

	-- Place birds and dynamic props at t = 0 immediately
	stepMotion(0)

	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		accumulator += dt
		if accumulator < UPDATE_INTERVAL then
			return
		end
		accumulator %= UPDATE_INTERVAL
		stepMotion(elapsed)
	end)
end

return EnvironmentMotionService
