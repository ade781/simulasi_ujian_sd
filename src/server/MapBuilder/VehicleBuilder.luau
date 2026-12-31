--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local MapUtils = require(script.Parent.MapUtils)

local VehicleBuilder = {}

local STUDS = Config.STUDS_PER_METER

local TIRE_COLOR = Color3.fromRGB(32, 34, 38)
local TRIM_DARK = Color3.fromRGB(44, 46, 50)
local CHROME = Color3.fromRGB(210, 214, 218)
local ALLOY_SILVER = Color3.fromRGB(178, 184, 190)
local HEADLIGHT_WARM = Color3.fromRGB(252, 244, 212)
local HEADLIGHT_DIM = Color3.fromRGB(214, 206, 178)
local TAILLIGHT_RED = Color3.fromRGB(214, 38, 38)
local AMBER_BLINK = Color3.fromRGB(238, 154, 34)
local BROWN_LEATHER = Color3.fromRGB(108, 68, 44)
local BLACK_LEATHER = Color3.fromRGB(38, 38, 40)
local BASKET_WICKER = Color3.fromRGB(184, 142, 92)
local BASKET_RIM = Color3.fromRGB(142, 102, 58)
local PLATE_BG = Color3.fromRGB(26, 28, 30)
local PLATE_TEXT = Color3.fromRGB(244, 246, 244)
local DISC_STEEL = Color3.fromRGB(160, 166, 172)

type MotorStyle = "beat" | "scoopy" | "maxi" | "bebek"
type BikeStyle = "bmx" | "mini" | "mtb"

type MotorSpec = {
	name: string,
	label: string,
	style: MotorStyle,
	posX: number,
	posZ: number,
	baseY: number,
	yawRad: number,
	primary: Color3,
	secondary: Color3,
	accent: Color3,
	seatColor: Color3,
	plate: string,
}

type BikeSpec = {
	name: string,
	label: string,
	style: BikeStyle,
	posX: number,
	posZ: number,
	baseY: number,
	yawRad: number,
	frameColor: Color3,
	accentColor: Color3,
	seatColor: Color3,
}

local function requireZone(denah: any, id: string): MapUtils.ZoneDef
	local z = MapUtils.getZoneById(denah, id)
	assert(z ~= nil, "Missing required zone in denah: " .. id)
	return z
end

local function localCF(baseCF: CFrame, xM: number, yM: number, zM: number): CFrame
	return baseCF * CFrame.new(xM * STUDS, yM * STUDS, zM * STUDS)
end

local function weldTo(chassis: BasePart, part: BasePart): WeldConstraint
	local w = Instance.new("WeldConstraint")
	w.Part0 = chassis
	w.Part1 = part
	w.Parent = part
	return w
end

local function makeRigPart(
	model: Model,
	chassis: BasePart,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number?,
	castShadow: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = false
	p.Massless = true
	p.Anchored = false
	p.CastShadow = if castShadow ~= nil then castShadow else false
	p.Parent = model
	weldTo(chassis, p)
	return p
end

local function makeRigCylinder(
	model: Model,
	chassis: BasePart,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number?,
	castShadow: boolean?
): Part
	local p =
		makeRigPart(model, chassis, name, size, cframe, color, material, transparency, castShadow)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function makeRigBall(
	model: Model,
	chassis: BasePart,
	name: string,
	diameterStuds: number,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local p = makeRigPart(
		model,
		chassis,
		name,
		Vector3.new(diameterStuds, diameterStuds, diameterStuds),
		cframe,
		color,
		material
	)
	p.Shape = Enum.PartType.Ball
	return p
end

local function makeLicensePlate(
	model: Model,
	chassis: BasePart,
	name: string,
	cframe: CFrame,
	plateText: string,
	face: Enum.NormalId
): Part
	local board = makeRigPart(
		model,
		chassis,
		name,
		Vector3.new(0.18 * STUDS, 0.08 * STUDS, 0.015 * STUDS),
		cframe,
		PLATE_BG,
		Enum.Material.SmoothPlastic
	)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 120
	gui.AlwaysOnTop = false
	gui.Parent = board

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Text = plateText
	lbl.TextColor3 = PLATE_TEXT
	lbl.TextScaled = true
	lbl.Font = Enum.Font.GothamBold
	lbl.Parent = gui
	return board
end

-- Creates Chassis + VehicleSeat + ProximityPrompt + Physics Constraints
local function createVehicleCore(
	parent: Instance,
	name: string,
	label: string,
	vehicleType: string,
	styleName: string,
	origin: CFrame,
	wheelOffsetYM: number,
	chassisSizeM: Vector3,
	seatLocalM: Vector3,
	maxSpeed: number,
	turnSpeed: number,
	promptText: string
): (Model, Part, VehicleSeat)
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("VehicleType", vehicleType)
	model:SetAttribute("VehicleStyle", styleName)
	model:SetAttribute("VehicleLabel", label)
	model:SetAttribute("MaxSpeed", maxSpeed)
	model:SetAttribute("TurnSpeed", turnSpeed)
	model:SetAttribute("WheelOffsetY", wheelOffsetYM * STUDS)

	local chassisCF = localCF(origin, 0, wheelOffsetYM, 0)
	model:SetAttribute("SpawnCFrame", chassisCF)

	local chassis = Instance.new("Part")
	chassis.Name = "Chassis"
	chassis.Size = chassisSizeM * STUDS
	chassis.CFrame = chassisCF
	chassis.Transparency = 1
	chassis.CanCollide = false
	chassis.Anchored = true
	chassis.Massless = false
	chassis.TopSurface = Enum.SurfaceType.Smooth
	chassis.BottomSurface = Enum.SurfaceType.Smooth
	chassis.CustomPhysicalProperties = PhysicalProperties.new(1.5, 0.25, 0.0, 1.0, 1.0)
	chassis.Parent = model
	model.PrimaryPart = chassis

	local att = Instance.new("Attachment")
	att.Name = "CenterAttachment"
	att.Parent = chassis

	local linVel = Instance.new("LinearVelocity")
	linVel.Name = "DriveVelocity"
	linVel.Attachment0 = att
	linVel.RelativeTo = Enum.ActuatorRelativeTo.World
	linVel.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	linVel.ForceLimitMode = Enum.ForceLimitMode.PerAxis
	linVel.MaxAxesForce = Vector3.new(14000, 28000, 14000)
	linVel.VectorVelocity = Vector3.zero
	linVel.Enabled = false
	linVel.Parent = chassis

	local alignOri = Instance.new("AlignOrientation")
	alignOri.Name = "UprightOrientation"
	alignOri.Mode = Enum.OrientationAlignmentMode.OneAttachment
	alignOri.Attachment0 = att
	alignOri.RigidityEnabled = false
	alignOri.MaxTorque = 28000
	alignOri.Responsiveness = 30
	alignOri.CFrame = chassisCF.Rotation
	alignOri.Enabled = false
	alignOri.Parent = chassis

	local seat = Instance.new("VehicleSeat")
	seat.Name = "VehicleSeat"
	seat.Size = Vector3.new(0.32 * STUDS, 0.14 * STUDS, 0.42 * STUDS)
	seat.CFrame = localCF(origin, seatLocalM.X, seatLocalM.Y, seatLocalM.Z)
	seat.Transparency = 1
	seat.CanCollide = false
	seat.Massless = true
	seat.Anchored = false
	seat.HeadsUpDisplay = false
	seat.MaxSpeed = maxSpeed
	seat.TurnSpeed = turnSpeed
	seat.Torque = 10
	seat.Disabled = false
	seat.Parent = model
	weldTo(chassis, seat)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MountPrompt"
	prompt.ActionText = promptText
	prompt.ObjectText = label
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.HoldDuration = 0
	prompt.Parent = seat

	model.Parent = parent
	return model, chassis, seat
end

local function buildWheelAssembly(
	model: Model,
	chassis: BasePart,
	origin: CFrame,
	prefix: string,
	posZ: number,
	wheelR: number,
	tireW: number,
	rimColor: Color3,
	spoked: boolean,
	whiteWall: boolean,
	withDisc: boolean
)
	local wheelCF = localCF(origin, 0, wheelR, posZ)
	makeRigCylinder(
		model,
		chassis,
		prefix .. "Tire",
		Vector3.new(tireW * STUDS, wheelR * 2 * STUDS, wheelR * 2 * STUDS),
		wheelCF,
		TIRE_COLOR,
		Enum.Material.Plastic,
		nil,
		true
	)

	if whiteWall then
		makeRigCylinder(
			model,
			chassis,
			prefix .. "WhiteWall",
			Vector3.new((tireW + 0.008) * STUDS, wheelR * 1.66 * STUDS, wheelR * 1.66 * STUDS),
			wheelCF,
			Color3.fromRGB(232, 226, 212),
			Enum.Material.SmoothPlastic
		)
	end

	local rimD = wheelR * (if spoked then 1.56 else 1.24)
	makeRigCylinder(
		model,
		chassis,
		prefix .. "RimInner",
		Vector3.new((tireW + 0.014) * STUDS, rimD * STUDS, rimD * STUDS),
		wheelCF,
		Color3.fromRGB(24, 26, 30),
		Enum.Material.Metal
	)
	makeRigCylinder(
		model,
		chassis,
		prefix .. "RimRing",
		Vector3.new((tireW + 0.018) * STUDS, (rimD * 0.88) * STUDS, (rimD * 0.88) * STUDS),
		wheelCF,
		if spoked then Color3.fromRGB(48, 52, 56) else Color3.fromRGB(36, 38, 42),
		Enum.Material.Metal
	)
	makeRigCylinder(
		model,
		chassis,
		prefix .. "Hub",
		Vector3.new((tireW + 0.045) * STUDS, wheelR * 0.36 * STUDS, wheelR * 0.36 * STUDS),
		wheelCF,
		rimColor,
		Enum.Material.Metal
	)

	local spokeCount = if spoked then 6 else 5
	local spokeT = if spoked then 0.012 else 0.028
	for i = 0, spokeCount - 1 do
		local ang = (i / spokeCount) * math.pi
		makeRigPart(
			model,
			chassis,
			prefix .. "Spoke_" .. tostring(i + 1),
			Vector3.new((tireW + 0.022) * STUDS, (rimD * 0.96) * STUDS, spokeT * STUDS),
			wheelCF * CFrame.Angles(ang, 0, 0),
			rimColor,
			Enum.Material.Metal
		)
	end

	if withDisc then
		makeRigCylinder(
			model,
			chassis,
			prefix .. "BrakeDisc",
			Vector3.new(0.012 * STUDS, wheelR * 0.88 * STUDS, wheelR * 0.88 * STUDS),
			localCF(origin, -tireW * 0.62, wheelR, posZ),
			DISC_STEEL,
			Enum.Material.Metal
		)
	end
end

local function buildMotorbike(parent: Instance, spec: MotorSpec): Model
	local origin = CFrame.new(spec.posX * STUDS, spec.baseY * STUDS, spec.posZ * STUDS)
		* CFrame.Angles(0, spec.yawRad, 0)

	local isMaxi = spec.style == "maxi"
	local isScoopy = spec.style == "scoopy"
	local isBebek = spec.style == "bebek"

	local wheelR = if isBebek then 0.27 elseif isScoopy then 0.22 elseif isMaxi then 0.24 else 0.23
	local frontTireW = if isBebek then 0.075 elseif isMaxi then 0.125 else 0.105
	local rearTireW = if isBebek
		then 0.085
		elseif isMaxi then 0.15
		elseif isScoopy then 0.12
		else 0.115
	local frontZ = if isMaxi then -0.68 elseif isBebek then -0.62 else -0.60
	local rearZ = if isMaxi then 0.66 elseif isBebek then 0.62 else 0.58
	local chassisOffsetY = 0.28
	local chassisLen = if isMaxi then 1.38 else 1.24

	local model, chassis = createVehicleCore(
		parent,
		spec.name,
		spec.label,
		"motor",
		spec.style,
		origin,
		chassisOffsetY,
		Vector3.new(0.50, 0.36, chassisLen),
		Vector3.new(0, if isMaxi then 0.80 elseif isBebek then 0.78 else 0.76, 0.20),
		28,
		2.2,
		"Naik Motor"
	)

	-- Wheels (with cast alloy spokes or classic wire spokes)
	local rimColor = if isBebek then CHROME else ALLOY_SILVER
	buildWheelAssembly(
		model,
		chassis,
		origin,
		"FrontWheel_",
		frontZ,
		wheelR,
		frontTireW,
		rimColor,
		isBebek,
		isScoopy,
		true
	)
	buildWheelAssembly(
		model,
		chassis,
		origin,
		"RearWheel_",
		rearZ,
		wheelR,
		rearTireW,
		rimColor,
		isBebek,
		isScoopy,
		isMaxi
	)

	-- Front forks & steering column
	local forkSpread = 0.095
	for _, side in ipairs({ -1, 1 }) do
		makeRigPart(
			model,
			chassis,
			if side < 0 then "ForkL" else "ForkR",
			Vector3.new(0.042 * STUDS, 0.50 * STUDS, 0.042 * STUDS),
			localCF(origin, side * forkSpread, wheelR + 0.20, frontZ + 0.08)
				* CFrame.Angles(math.rad(18), 0, 0),
			if isScoopy or isBebek then CHROME else TRIM_DARK,
			Enum.Material.Metal
		)
	end

	-- Front fender
	makeRigPart(
		model,
		chassis,
		"FrontFender",
		Vector3.new((frontTireW + 0.06) * STUDS, 0.06 * STUDS, 0.34 * STUDS),
		localCF(origin, 0, wheelR + (if isBebek then 0.27 else 0.24), frontZ)
			* CFrame.Angles(math.rad(8), 0, 0),
		spec.primary,
		Enum.Material.SmoothPlastic
	)
	if isScoopy then
		makeRigPart(
			model,
			chassis,
			"FenderCrest",
			Vector3.new(0.03 * STUDS, 0.035 * STUDS, 0.16 * STUDS),
			localCF(origin, 0, wheelR + 0.28, frontZ - 0.06),
			CHROME,
			Enum.Material.Metal
		)
	end

	-- Rear swingarm & shock absorber(s)
	makeRigPart(
		model,
		chassis,
		"SwingArmL",
		Vector3.new(0.05 * STUDS, 0.08 * STUDS, 0.44 * STUDS),
		localCF(origin, -0.13, wheelR + 0.02, rearZ - 0.20),
		TRIM_DARK,
		Enum.Material.Metal
	)
	makeRigPart(
		model,
		chassis,
		"SwingArmR",
		Vector3.new(0.05 * STUDS, 0.08 * STUDS, 0.44 * STUDS),
		localCF(origin, 0.13, wheelR + 0.02, rearZ - 0.20),
		TRIM_DARK,
		Enum.Material.Metal
	)
	if isMaxi or isBebek then
		for _, side in ipairs({ -1, 1 }) do
			makeRigPart(
				model,
				chassis,
				if side < 0 then "ShockL" else "ShockR",
				Vector3.new(0.045 * STUDS, 0.28 * STUDS, 0.045 * STUDS),
				localCF(origin, side * 0.14, wheelR + 0.20, rearZ - 0.04)
					* CFrame.Angles(math.rad(-14), 0, 0),
				if isMaxi then Color3.fromRGB(218, 178, 52) else CHROME,
				Enum.Material.Metal
			)
		end
	else
		makeRigPart(
			model,
			chassis,
			"RearShock",
			Vector3.new(0.05 * STUDS, 0.28 * STUDS, 0.05 * STUDS),
			localCF(origin, -0.13, wheelR + 0.20, rearZ - 0.06)
				* CFrame.Angles(math.rad(-14), 0, 0),
			spec.accent,
			Enum.Material.Metal
		)
	end

	-- Deck / Underbone spine & Engine crankcase
	if isMaxi then
		makeRigPart(
			model,
			chassis,
			"Floorboard",
			Vector3.new(0.46 * STUDS, 0.09 * STUDS, 0.78 * STUDS),
			localCF(origin, 0, 0.26, -0.02),
			TRIM_DARK,
			Enum.Material.SmoothPlastic
		)
		makeRigPart(
			model,
			chassis,
			"CenterTunnel",
			Vector3.new(0.20 * STUDS, 0.28 * STUDS, 0.54 * STUDS),
			localCF(origin, 0, 0.42, -0.10),
			spec.secondary,
			Enum.Material.SmoothPlastic
		)
	elseif isBebek then
		makeRigPart(
			model,
			chassis,
			"UnderboneSpine",
			Vector3.new(0.14 * STUDS, 0.20 * STUDS, 0.76 * STUDS),
			localCF(origin, 0, 0.40, -0.06) * CFrame.Angles(math.rad(-16), 0, 0),
			spec.primary,
			Enum.Material.SmoothPlastic
		)
		makeRigPart(
			model,
			chassis,
			"EngineBlock",
			Vector3.new(0.24 * STUDS, 0.20 * STUDS, 0.30 * STUDS),
			localCF(origin, 0, 0.30, 0.08),
			ALLOY_SILVER,
			Enum.Material.Metal
		)
		makeRigPart(
			model,
			chassis,
			"FootPegBar",
			Vector3.new(0.56 * STUDS, 0.03 * STUDS, 0.03 * STUDS),
			localCF(origin, 0, 0.24, 0.05),
			CHROME,
			Enum.Material.Metal
		)
		makeRigPart(
			model,
			chassis,
			"ChainGuard",
			Vector3.new(0.05 * STUDS, 0.14 * STUDS, 0.50 * STUDS),
			localCF(origin, -0.14, 0.28, 0.38),
			TRIM_DARK,
			Enum.Material.Metal
		)
	else
		makeRigPart(
			model,
			chassis,
			"Deck",
			Vector3.new(0.40 * STUDS, 0.09 * STUDS, 0.70 * STUDS),
			localCF(origin, 0, 0.28, -0.02),
			TRIM_DARK,
			Enum.Material.SmoothPlastic
		)
		for _, gx in ipairs({ -0.14, 0.14 }) do
			makeRigPart(
				model,
				chassis,
				if gx < 0 then "FootGripL" else "FootGripR",
				Vector3.new(0.06 * STUDS, 0.015 * STUDS, 0.44 * STUDS),
				localCF(origin, gx, 0.33, -0.02),
				Color3.fromRGB(28, 30, 34),
				Enum.Material.Plastic
			)
		end
	end

	-- Body panels (tailored to each of the 4 iconic silhouettes)
	local bodyW = if isMaxi then 0.50 elseif isScoopy then 0.48 elseif isBebek then 0.34 else 0.42
	local bodyLen = if isMaxi then 0.78 elseif isBebek then 0.70 else 0.70
	makeRigPart(
		model,
		chassis,
		"RearBodyCore",
		Vector3.new(bodyW * STUDS, 0.30 * STUDS, bodyLen * STUDS),
		localCF(origin, 0, 0.52, rearZ - 0.20),
		spec.primary,
		Enum.Material.SmoothPlastic,
		nil,
		true
	)
	for _, side in ipairs({ -1, 1 }) do
		local tag = if side < 0 then "L" else "R"
		if isScoopy then
			-- Rounded vintage side pod bulges
			makeRigCylinder(
				model,
				chassis,
				"RetroPod_" .. tag,
				Vector3.new(0.14 * STUDS, 0.32 * STUDS, 0.62 * STUDS),
				localCF(origin, side * (bodyW * 0.44), 0.50, rearZ - 0.20)
					* CFrame.Angles(0, math.pi / 2, 0),
				spec.secondary,
				Enum.Material.SmoothPlastic
			)
		elseif isMaxi then
			makeRigPart(
				model,
				chassis,
				"MaxiFairing_" .. tag,
				Vector3.new(0.06 * STUDS, 0.22 * STUDS, 0.72 * STUDS),
				localCF(origin, side * (bodyW * 0.49), 0.54, rearZ - 0.24)
					* CFrame.Angles(math.rad(-8), 0, 0),
				spec.secondary,
				Enum.Material.SmoothPlastic
			)
		else
			-- Sporty stripe panels for Beat / Bebek
			makeRigPart(
				model,
				chassis,
				"StripePanel_" .. tag,
				Vector3.new(0.025 * STUDS, 0.11 * STUDS, 0.54 * STUDS),
				localCF(origin, side * (bodyW * 0.51), 0.54, rearZ - 0.20)
					* CFrame.Angles(math.rad(-10), 0, 0),
				spec.accent,
				Enum.Material.SmoothPlastic
			)
		end
	end

	-- Front shield / legshield / apron
	local shieldW = if isMaxi then 0.50 elseif isScoopy then 0.46 elseif isBebek then 0.44 else 0.40
	local shieldZ = if isMaxi then -0.44 elseif isBebek then -0.34 else -0.40
	makeRigPart(
		model,
		chassis,
		"FrontShield",
		Vector3.new(shieldW * STUDS, 0.58 * STUDS, 0.24 * STUDS),
		localCF(origin, 0, 0.58, shieldZ) * CFrame.Angles(math.rad(14), 0, 0),
		spec.primary,
		Enum.Material.SmoothPlastic,
		nil,
		true
	)
	if isBebek then
		for _, side in ipairs({ -1, 1 }) do
			makeRigPart(
				model,
				chassis,
				if side < 0 then "LegWingL" else "LegWingR",
				Vector3.new(0.08 * STUDS, 0.48 * STUDS, 0.24 * STUDS),
				localCF(origin, side * 0.22, 0.54, -0.30) * CFrame.Angles(math.rad(10), 0, 0),
				spec.secondary,
				Enum.Material.SmoothPlastic
			)
		end
	elseif isMaxi then
		-- Tall tinted touring windshield
		makeRigPart(
			model,
			chassis,
			"Windshield",
			Vector3.new(0.36 * STUDS, 0.34 * STUDS, 0.03 * STUDS),
			localCF(origin, 0, 1.06, -0.42) * CFrame.Angles(math.rad(28), 0, 0),
			Color3.fromRGB(36, 48, 62),
			Enum.Material.Glass,
			0.42
		)
		-- Dual aggressive maxi trim vents
		for _, side in ipairs({ -1, 1 }) do
			makeRigPart(
				model,
				chassis,
				if side < 0 then "FrontBoomerangL" else "FrontBoomerangR",
				Vector3.new(0.05 * STUDS, 0.36 * STUDS, 0.06 * STUDS),
				localCF(origin, side * 0.23, 0.62, -0.52) * CFrame.Angles(math.rad(16), 0, 0),
				spec.accent,
				Enum.Material.SmoothPlastic
			)
		end
	elseif isScoopy then
		makeRigPart(
			model,
			chassis,
			"FrontApronAccent",
			Vector3.new(0.32 * STUDS, 0.30 * STUDS, 0.06 * STUDS),
			localCF(origin, 0, 0.60, -0.51) * CFrame.Angles(math.rad(14), 0, 0),
			spec.secondary,
			Enum.Material.SmoothPlastic
		)
	else
		-- Sporty front V-bezel for Beat
		makeRigPart(
			model,
			chassis,
			"FrontSportBezel",
			Vector3.new(0.28 * STUDS, 0.26 * STUDS, 0.05 * STUDS),
			localCF(origin, 0, 0.60, -0.51) * CFrame.Angles(math.rad(14), 0, 0),
			spec.secondary,
			Enum.Material.SmoothPlastic
		)
	end

	-- Seat (sculpted dual-step for Maxi, stitched retro brown for Scoopy, sleek flat for Bebek/Beat)
	local seatW = if isMaxi then 0.38 elseif isScoopy then 0.36 else 0.32
	local seatLen = if isMaxi then 0.78 else 0.66
	makeRigPart(
		model,
		chassis,
		"SeatMain",
		Vector3.new(seatW * STUDS, 0.10 * STUDS, seatLen * STUDS),
		localCF(origin, 0, 0.70, rearZ - 0.24),
		spec.seatColor,
		Enum.Material.SmoothPlastic,
		nil,
		true
	)
	if isMaxi then
		makeRigPart(
			model,
			chassis,
			"SeatPillionStep",
			Vector3.new((seatW - 0.02) * STUDS, 0.09 * STUDS, 0.34 * STUDS),
			localCF(origin, 0, 0.77, rearZ - 0.04),
			spec.seatColor,
			Enum.Material.SmoothPlastic
		)
		makeRigPart(
			model,
			chassis,
			"SeatBolster",
			Vector3.new((seatW - 0.04) * STUDS, 0.06 * STUDS, 0.08 * STUDS),
			localCF(origin, 0, 0.76, rearZ - 0.22),
			spec.accent,
			Enum.Material.SmoothPlastic
		)
	elseif isBebek then
		-- Classic chrome rear cargo rack on Bebek!
		local rackZ = rearZ + 0.16
		local rackY = 0.74
		for _, sx in ipairs({ -0.14, 0.14 }) do
			makeRigPart(
				model,
				chassis,
				if sx < 0 then "CargoRailL" else "CargoRailR",
				Vector3.new(0.025 * STUDS, 0.025 * STUDS, 0.34 * STUDS),
				localCF(origin, sx, rackY, rackZ),
				CHROME,
				Enum.Material.Metal
			)
		end
		for _, rz in ipairs({ -0.14, 0.0, 0.14 }) do
			makeRigPart(
				model,
				chassis,
				"CargoCross",
				Vector3.new(0.30 * STUDS, 0.025 * STUDS, 0.025 * STUDS),
				localCF(origin, 0, rackY, rackZ + rz),
				CHROME,
				Enum.Material.Metal
			)
		end
		for _, sx in ipairs({ -0.14, 0.14 }) do
			makeRigPart(
				model,
				chassis,
				if sx < 0 then "CargoSupportL" else "CargoSupportR",
				Vector3.new(0.024 * STUDS, 0.20 * STUDS, 0.024 * STUDS),
				localCF(origin, sx, rackY - 0.10, rackZ - 0.12)
					* CFrame.Angles(math.rad(-20), 0, 0),
				CHROME,
				Enum.Material.Metal
			)
		end
	else
		-- Rear pillion grab rail
		makeRigPart(
			model,
			chassis,
			"GrabRail",
			Vector3.new(0.30 * STUDS, 0.035 * STUDS, 0.14 * STUDS),
			localCF(origin, 0, 0.71, rearZ + 0.14),
			if isScoopy then CHROME else TRIM_DARK,
			Enum.Material.Metal
		)
	end

	-- Rear fender + taillight + license plates
	local tailZ = rearZ + 0.18
	makeRigPart(
		model,
		chassis,
		"RearFender",
		Vector3.new(0.20 * STUDS, 0.26 * STUDS, 0.14 * STUDS),
		localCF(origin, 0, 0.42, tailZ + 0.04) * CFrame.Angles(math.rad(-26), 0, 0),
		TRIM_DARK,
		Enum.Material.SmoothPlastic
	)
	local taillight = makeRigPart(
		model,
		chassis,
		"Taillight",
		Vector3.new(if isMaxi then 0.28 * STUDS else 0.20 * STUDS, 0.075 * STUDS, 0.04 * STUDS),
		localCF(origin, 0, 0.62, tailZ - 0.02),
		TAILLIGHT_RED,
		Enum.Material.Neon
	)
	taillight.Transparency = 0.15

	makeLicensePlate(
		model,
		chassis,
		"RearPlate",
		localCF(origin, 0, 0.43, tailZ + 0.13) * CFrame.Angles(math.rad(-22), 0, 0),
		spec.plate,
		Enum.NormalId.Back
	)
	makeLicensePlate(
		model,
		chassis,
		"FrontPlate",
		localCF(origin, 0, 0.46, frontZ + 0.02) * CFrame.Angles(math.rad(14), 0, 0),
		spec.plate,
		Enum.NormalId.Front
	)

	-- Headlight(s) + SpotLight beam (dim while parked, bright when ridden!)
	local headlightPart: Part
	local spotFace: Enum.NormalId = Enum.NormalId.Front
	if isScoopy then
		spotFace = Enum.NormalId.Right
		makeRigCylinder(
			model,
			chassis,
			"HeadlightChromeBezel",
			Vector3.new(0.08 * STUDS, 0.22 * STUDS, 0.22 * STUDS),
			localCF(origin, 0, 0.78, -0.54) * CFrame.Angles(0, math.pi / 2, 0),
			CHROME,
			Enum.Material.Metal
		)
		headlightPart = makeRigCylinder(
			model,
			chassis,
			"Headlight",
			Vector3.new(0.09 * STUDS, 0.17 * STUDS, 0.17 * STUDS),
			localCF(origin, 0, 0.78, -0.55) * CFrame.Angles(0, math.pi / 2, 0),
			HEADLIGHT_DIM,
			Enum.Material.Neon
		)
		for _, side in ipairs({ -1, 1 }) do
			makeRigBall(
				model,
				chassis,
				if side < 0 then "TurnSignalL" else "TurnSignalR",
				0.06 * STUDS,
				localCF(origin, side * 0.18, 0.76, -0.52),
				AMBER_BLINK,
				Enum.Material.SmoothPlastic
			)
		end
	elseif isMaxi then
		headlightPart = makeRigPart(
			model,
			chassis,
			"Headlight",
			Vector3.new(0.32 * STUDS, 0.10 * STUDS, 0.05 * STUDS),
			localCF(origin, 0, 0.76, -0.58) * CFrame.Angles(math.rad(-10), 0, 0),
			HEADLIGHT_DIM,
			Enum.Material.Neon
		)
		makeRigPart(
			model,
			chassis,
			"HeadlightCenterDivider",
			Vector3.new(0.04 * STUDS, 0.11 * STUDS, 0.06 * STUDS),
			localCF(origin, 0, 0.76, -0.585) * CFrame.Angles(math.rad(-10), 0, 0),
			TRIM_DARK,
			Enum.Material.SmoothPlastic
		)
	else
		local hlY = if isBebek then 0.94 else 0.74
		local hlZ = if isBebek then -0.44 else -0.55
		headlightPart = makeRigPart(
			model,
			chassis,
			"Headlight",
			Vector3.new(0.22 * STUDS, 0.10 * STUDS, 0.05 * STUDS),
			localCF(origin, 0, hlY, hlZ) * CFrame.Angles(math.rad(-8), 0, 0),
			HEADLIGHT_DIM,
			Enum.Material.Neon
		)
	end

	local spot = Instance.new("SpotLight")
	spot.Name = "HeadlightBeam"
	spot.Face = spotFace
	spot.Color = HEADLIGHT_WARM
	spot.Range = 28
	spot.Angle = 55
	spot.Brightness = 0.25
	spot.Shadows = false
	spot.Parent = headlightPart

	-- Exhaust muffler (right side)
	local exY = 0.27
	makeRigCylinder(
		model,
		chassis,
		"ExhaustPipe",
		Vector3.new(if isBebek then 0.68 * STUDS else 0.48 * STUDS, 0.095 * STUDS, 0.095 * STUDS),
		localCF(origin, if isMaxi then 0.25 else 0.22, exY, rearZ - 0.14)
			* CFrame.Angles(0, math.pi / 2, math.rad(if isMaxi then -14 else -8)),
		if isBebek then CHROME else TRIM_DARK,
		Enum.Material.Metal
	)
	makeRigPart(
		model,
		chassis,
		"ExhaustHeatShield",
		Vector3.new(0.025 * STUDS, 0.075 * STUDS, 0.28 * STUDS),
		localCF(origin, if isMaxi then 0.30 else 0.27, exY + 0.02, rearZ - 0.12)
			* CFrame.Angles(math.rad(if isMaxi then 14 else 8), 0, 0),
		ALLOY_SILVER,
		Enum.Material.Metal
	)

	-- Steering cowl, handlebar, grips, brake levers, dash & mirrors
	local hbY = if isMaxi then 0.98 else 0.95
	local hbZ = if isMaxi then -0.32 else -0.34
	makeRigPart(
		model,
		chassis,
		"SteeringCowl",
		Vector3.new(0.28 * STUDS, 0.14 * STUDS, 0.16 * STUDS),
		localCF(origin, 0, hbY, hbZ - 0.03),
		if isScoopy then spec.secondary else spec.primary,
		Enum.Material.SmoothPlastic
	)
	makeRigPart(
		model,
		chassis,
		"DashGauge",
		Vector3.new(0.16 * STUDS, 0.03 * STUDS, 0.09 * STUDS),
		localCF(origin, 0, hbY + 0.07, hbZ - 0.02) * CFrame.Angles(math.rad(-20), 0, 0),
		Color3.fromRGB(28, 34, 42),
		Enum.Material.SmoothPlastic
	)
	local barW = if isMaxi then 0.72 else 0.64
	makeRigPart(
		model,
		chassis,
		"Handlebar",
		Vector3.new(barW * STUDS, 0.04 * STUDS, 0.04 * STUDS),
		localCF(origin, 0, hbY, hbZ),
		CHROME,
		Enum.Material.Metal
	)
	for _, side in ipairs({ -1, 1 }) do
		local tag = if side < 0 then "L" else "R"
		makeRigPart(
			model,
			chassis,
			"Grip" .. tag,
			Vector3.new(0.12 * STUDS, 0.056 * STUDS, 0.056 * STUDS),
			localCF(origin, side * (barW * 0.44), hbY, hbZ),
			if isScoopy then BROWN_LEATHER else TRIM_DARK,
			Enum.Material.Plastic
		)
		makeRigPart(
			model,
			chassis,
			"BrakeLever" .. tag,
			Vector3.new(0.11 * STUDS, 0.015 * STUDS, 0.02 * STUDS),
			localCF(origin, side * (barW * 0.40), hbY, hbZ - 0.05),
			ALLOY_SILVER,
			Enum.Material.Metal
		)
		makeRigPart(
			model,
			chassis,
			"MirrorStalk" .. tag,
			Vector3.new(0.02 * STUDS, 0.20 * STUDS, 0.02 * STUDS),
			localCF(origin, side * 0.24, hbY + 0.11, hbZ)
				* CFrame.Angles(0, 0, side * math.rad(-20)),
			CHROME,
			Enum.Material.Metal
		)
		if isScoopy then
			makeRigCylinder(
				model,
				chassis,
				"Mirror" .. tag,
				Vector3.new(0.03 * STUDS, 0.10 * STUDS, 0.10 * STUDS),
				localCF(origin, side * 0.31, hbY + 0.21, hbZ) * CFrame.Angles(0, math.pi / 2, 0),
				CHROME,
				Enum.Material.Metal
			)
		else
			makeRigPart(
				model,
				chassis,
				"Mirror" .. tag,
				Vector3.new(0.13 * STUDS, 0.075 * STUDS, 0.03 * STUDS),
				localCF(origin, side * 0.31, hbY + 0.20, hbZ),
				TRIM_DARK,
				Enum.Material.SmoothPlastic
			)
		end
	end

	-- Kickstand (tucked slightly on left side)
	makeRigPart(
		model,
		chassis,
		"Kickstand",
		Vector3.new(0.025 * STUDS, 0.28 * STUDS, 0.025 * STUDS),
		localCF(origin, -0.22, 0.13, 0.08) * CFrame.Angles(math.rad(10), 0, math.rad(-24)),
		TRIM_DARK,
		Enum.Material.Metal
	)

	return model
end

local function buildBicycle(parent: Instance, spec: BikeSpec): Model
	local origin = CFrame.new(spec.posX * STUDS, spec.baseY * STUDS, spec.posZ * STUDS)
		* CFrame.Angles(0, spec.yawRad, 0)

	local isBmx = spec.style == "bmx"
	local isMini = spec.style == "mini"
	local isMtb = spec.style == "mtb"

	local wheelR = if isBmx then 0.25 elseif isMtb then 0.31 else 0.28
	local tireW = if isMtb then 0.075 elseif isBmx then 0.068 else 0.048
	local frontZ = if isBmx then -0.45 elseif isMtb then -0.54 else -0.50
	local rearZ = if isBmx then 0.45 elseif isMtb then 0.54 else 0.50
	local chassisOffsetY = wheelR + 0.04

	local saddleY = if isBmx then 0.70 elseif isMtb then 0.84 else 0.76
	-- Align seat so avatar pelvis rests directly on top of the saddle (account for half VehicleSeat height + slightly back)
	local model, chassis = createVehicleCore(
		parent,
		spec.name,
		spec.label,
		"sepeda",
		spec.style,
		origin,
		chassisOffsetY,
		Vector3.new(0.42, 0.36, 1.06),
		Vector3.new(0, saddleY - 0.14, 0.24),
		18,
		2.5,
		"Naik Sepeda"
	)

	buildWheelAssembly(
		model,
		chassis,
		origin,
		"FrontWheel_",
		frontZ,
		wheelR,
		tireW,
		if isBmx then spec.accentColor else CHROME,
		true,
		isMini,
		isMtb
	)
	buildWheelAssembly(
		model,
		chassis,
		origin,
		"RearWheel_",
		rearZ,
		wheelR,
		tireW,
		if isBmx then spec.accentColor else CHROME,
		true,
		isMini,
		isMtb
	)

	local tube = 0.036 * STUDS
	-- Main diamond or step-through frame
	makeRigPart(
		model,
		chassis,
		"SeatTube",
		Vector3.new(tube, (if isBmx then 0.40 else 0.48) * STUDS, tube),
		localCF(origin, 0, wheelR + 0.22, 0.10) * CFrame.Angles(math.rad(14), 0, 0),
		spec.frameColor,
		Enum.Material.Metal
	)
	makeRigPart(
		model,
		chassis,
		"DownTube",
		Vector3.new(tube, 0.58 * STUDS, tube),
		localCF(origin, 0, wheelR + 0.18, -0.14) * CFrame.Angles(math.rad(-48), 0, 0),
		spec.frameColor,
		Enum.Material.Metal
	)
	if isMini then
		-- Graceful low step-through curved tube + rear fender & cargo carrier
		makeRigPart(
			model,
			chassis,
			"StepThroughTube",
			Vector3.new(tube, tube, 0.48 * STUDS),
			localCF(origin, 0, wheelR + 0.22, -0.12) * CFrame.Angles(math.rad(18), 0, 0),
			spec.frameColor,
			Enum.Material.Metal
		)
		makeRigPart(
			model,
			chassis,
			"RearFender",
			Vector3.new(0.068 * STUDS, 0.035 * STUDS, 0.42 * STUDS),
			localCF(origin, 0, wheelR * 2 + 0.03, rearZ),
			spec.frameColor,
			Enum.Material.SmoothPlastic
		)
		makeRigPart(
			model,
			chassis,
			"RearCarrier",
			Vector3.new(0.18 * STUDS, 0.025 * STUDS, 0.34 * STUDS),
			localCF(origin, 0, wheelR * 2 + 0.09, rearZ + 0.04),
			CHROME,
			Enum.Material.Metal
		)
	else
		-- High crossbar for BMX / MTB
		makeRigPart(
			model,
			chassis,
			"TopTube",
			Vector3.new(tube, tube, (frontZ * -1 + 0.14) * STUDS),
			localCF(origin, 0, if isBmx then 0.62 else 0.72, -0.10)
				* CFrame.Angles(math.rad(if isMtb then 6 else 0), 0, 0),
			spec.frameColor,
			Enum.Material.Metal
		)
	end

	-- Chainstays & seatstays
	for _, side in ipairs({ -1, 1 }) do
		local tag = if side < 0 then "L" else "R"
		makeRigPart(
			model,
			chassis,
			"ChainStay" .. tag,
			Vector3.new(0.022 * STUDS, 0.024 * STUDS, 0.46 * STUDS),
			localCF(origin, side * 0.055, wheelR, 0.28),
			spec.frameColor,
			Enum.Material.Metal
		)
		makeRigPart(
			model,
			chassis,
			"SeatStay" .. tag,
			Vector3.new(0.020 * STUDS, 0.022 * STUDS, 0.48 * STUDS),
			localCF(origin, side * 0.052, wheelR + 0.18, 0.30) * CFrame.Angles(math.rad(-34), 0, 0),
			spec.frameColor,
			Enum.Material.Metal
		)
	end

	-- Pedal crankset + pedals
	makeRigCylinder(
		model,
		chassis,
		"Chainring",
		Vector3.new(0.02 * STUDS, 0.16 * STUDS, 0.16 * STUDS),
		localCF(origin, 0.06, wheelR - 0.02, 0.05),
		ALLOY_SILVER,
		Enum.Material.Metal
	)
	for _, side in ipairs({ -1, 1 }) do
		makeRigPart(
			model,
			chassis,
			if side < 0 then "CrankL" else "CrankR",
			Vector3.new(0.02 * STUDS, 0.16 * STUDS, 0.025 * STUDS),
			localCF(origin, side * 0.09, wheelR - 0.02 + side * 0.04, 0.05),
			TRIM_DARK,
			Enum.Material.Metal
		)
		makeRigPart(
			model,
			chassis,
			if side < 0 then "PedalL" else "PedalR",
			Vector3.new(0.08 * STUDS, 0.02 * STUDS, 0.06 * STUDS),
			localCF(origin, side * 0.14, wheelR - 0.02 + side * 0.09, 0.05),
			TRIM_DARK,
			Enum.Material.Plastic
		)
	end

	-- BMX axle stunt pegs
	if isBmx then
		for _, pz in ipairs({ frontZ, rearZ }) do
			for _, side in ipairs({ -1, 1 }) do
				makeRigCylinder(
					model,
					chassis,
					"StuntPeg",
					Vector3.new(0.10 * STUDS, 0.038 * STUDS, 0.038 * STUDS),
					localCF(origin, side * 0.10, wheelR, pz),
					TRIM_DARK,
					Enum.Material.Metal
				)
			end
		end
	end

	-- MTB water bottle on downtube
	if isMtb then
		makeRigCylinder(
			model,
			chassis,
			"Bottle",
			Vector3.new(0.16 * STUDS, 0.065 * STUDS, 0.065 * STUDS),
			localCF(origin, 0, wheelR + 0.24, -0.14) * CFrame.Angles(math.rad(-48), 0, 0),
			spec.accentColor,
			Enum.Material.SmoothPlastic
		)
	end

	-- Front fork (dual stanchions for MTB)
	if isMtb then
		for _, side in ipairs({ -1, 1 }) do
			makeRigPart(
				model,
				chassis,
				if side < 0 then "SuspensionForkL" else "SuspensionForkR",
				Vector3.new(0.036 * STUDS, 0.56 * STUDS, 0.036 * STUDS),
				localCF(origin, side * 0.065, wheelR + 0.26, frontZ + 0.08)
					* CFrame.Angles(math.rad(16), 0, 0),
				TRIM_DARK,
				Enum.Material.Metal
			)
		end
	else
		makeRigPart(
			model,
			chassis,
			"FrontFork",
			Vector3.new(0.075 * STUDS, 0.54 * STUDS, 0.036 * STUDS),
			localCF(origin, 0, wheelR + 0.25, frontZ + 0.07) * CFrame.Angles(math.rad(16), 0, 0),
			spec.frameColor,
			Enum.Material.Metal
		)
	end

	-- Stem + Handlebar tailored by style
	local stemTopY = if isBmx then 0.86 elseif isMtb then 0.94 else 0.92
	local stemZ = frontZ + 0.14
	makeRigPart(
		model,
		chassis,
		"Stem",
		Vector3.new(0.034 * STUDS, 0.22 * STUDS, 0.034 * STUDS),
		localCF(origin, 0, stemTopY - 0.08, stemZ),
		CHROME,
		Enum.Material.Metal
	)

	local barW = if isMtb then 0.62 elseif isBmx then 0.56 else 0.52
	local barY = if isBmx then stemTopY + 0.14 else stemTopY + 0.02
	if isBmx then
		-- Tall U-riser BMX handlebar with crossbar
		for _, side in ipairs({ -1, 1 }) do
			makeRigPart(
				model,
				chassis,
				if side < 0 then "RiserL" else "RiserR",
				Vector3.new(0.03 * STUDS, 0.16 * STUDS, 0.03 * STUDS),
				localCF(origin, side * 0.12, stemTopY + 0.07, stemZ)
					* CFrame.Angles(0, 0, side * math.rad(-22)),
				CHROME,
				Enum.Material.Metal
			)
		end
		makeRigPart(
			model,
			chassis,
			"BMXCrossbar",
			Vector3.new(0.28 * STUDS, 0.025 * STUDS, 0.025 * STUDS),
			localCF(origin, 0, stemTopY + 0.09, stemZ),
			CHROME,
			Enum.Material.Metal
		)
	end
	makeRigPart(
		model,
		chassis,
		"Handlebars",
		Vector3.new(barW * STUDS, 0.03 * STUDS, 0.03 * STUDS),
		localCF(origin, 0, barY, stemZ),
		CHROME,
		Enum.Material.Metal
	)
	for _, side in ipairs({ -1, 1 }) do
		makeRigPart(
			model,
			chassis,
			if side < 0 then "GripL" else "GripR",
			Vector3.new(0.09 * STUDS, 0.044 * STUDS, 0.044 * STUDS),
			localCF(origin, side * (barW * 0.44), barY, stemZ),
			spec.seatColor,
			Enum.Material.Plastic
		)
		if isMtb then
			makeRigPart(
				model,
				chassis,
				if side < 0 then "BarEndL" else "BarEndR",
				Vector3.new(0.025 * STUDS, 0.09 * STUDS, 0.025 * STUDS),
				localCF(origin, side * (barW * 0.49), barY + 0.035, stemZ - 0.02)
					* CFrame.Angles(math.rad(-25), 0, 0),
				TRIM_DARK,
				Enum.Material.Metal
			)
		end
	end

	-- Front woven basket for MiniKeranjang!
	if isMini then
		local bxZ = stemZ - 0.16
		local bxY = barY - 0.14
		local bw, bh, bd = 0.28, 0.20, 0.20
		-- Bottom
		makeRigPart(
			model,
			chassis,
			"BasketBottom",
			Vector3.new(bw * STUDS, 0.02 * STUDS, bd * STUDS),
			localCF(origin, 0, bxY - bh / 2, bxZ),
			BASKET_WICKER,
			Enum.Material.Wood
		)
		-- 4 woven sides
		makeRigPart(
			model,
			chassis,
			"BasketFront",
			Vector3.new(bw * STUDS, bh * STUDS, 0.02 * STUDS),
			localCF(origin, 0, bxY, bxZ - bd / 2),
			BASKET_WICKER,
			Enum.Material.WoodPlanks
		)
		makeRigPart(
			model,
			chassis,
			"BasketBack",
			Vector3.new(bw * STUDS, bh * STUDS, 0.02 * STUDS),
			localCF(origin, 0, bxY, bxZ + bd / 2),
			BASKET_WICKER,
			Enum.Material.WoodPlanks
		)
		for _, side in ipairs({ -1, 1 }) do
			makeRigPart(
				model,
				chassis,
				if side < 0 then "BasketSideL" else "BasketSideR",
				Vector3.new(0.02 * STUDS, bh * STUDS, bd * STUDS),
				localCF(origin, side * (bw / 2), bxY, bxZ),
				BASKET_WICKER,
				Enum.Material.WoodPlanks
			)
		end
		-- Top rim border
		makeRigPart(
			model,
			chassis,
			"BasketRimFront",
			Vector3.new((bw + 0.025) * STUDS, 0.028 * STUDS, 0.028 * STUDS),
			localCF(origin, 0, bxY + bh / 2, bxZ - bd / 2),
			BASKET_RIM,
			Enum.Material.Wood
		)
		makeRigPart(
			model,
			chassis,
			"BasketRimBack",
			Vector3.new((bw + 0.025) * STUDS, 0.028 * STUDS, 0.028 * STUDS),
			localCF(origin, 0, bxY + bh / 2, bxZ + bd / 2),
			BASKET_RIM,
			Enum.Material.Wood
		)
		-- Brass handlebar bell
		makeRigCylinder(
			model,
			chassis,
			"BikeBell",
			Vector3.new(0.03 * STUDS, 0.055 * STUDS, 0.055 * STUDS),
			localCF(origin, -0.14, barY + 0.035, stemZ) * CFrame.Angles(0, 0, math.pi / 2),
			Color3.fromRGB(224, 184, 62),
			Enum.Material.Metal
		)
	end

	-- Seat post & saddle + rear red reflector
	makeRigPart(
		model,
		chassis,
		"SeatPost",
		Vector3.new(0.028 * STUDS, 0.14 * STUDS, 0.028 * STUDS),
		localCF(origin, 0, saddleY - 0.06, 0.16),
		CHROME,
		Enum.Material.Metal
	)
	makeRigPart(
		model,
		chassis,
		"Saddle",
		Vector3.new(
			(if isMini then 0.19 else 0.14) * STUDS,
			0.055 * STUDS,
			(if isMini then 0.24 else 0.26) * STUDS
		),
		localCF(origin, 0, saddleY, 0.17),
		spec.seatColor,
		Enum.Material.SmoothPlastic
	)
	makeRigPart(
		model,
		chassis,
		"RearReflector",
		Vector3.new(0.055 * STUDS, 0.035 * STUDS, 0.02 * STUDS),
		localCF(origin, 0, saddleY - 0.05, 0.24),
		TAILLIGHT_RED,
		Enum.Material.Neon
	)

	-- Kickstand
	makeRigPart(
		model,
		chassis,
		"Kickstand",
		Vector3.new(0.02 * STUDS, 0.28 * STUDS, 0.02 * STUDS),
		localCF(origin, -0.11, 0.14, 0.28) * CFrame.Angles(math.rad(12), 0, math.rad(-22)),
		CHROME,
		Enum.Material.Metal
	)

	return model
end

local function buildExpansionMotorbikes(vehiclesFolder: Folder)
	local specs: { MotorSpec } = {}

	if Config.MOSQUE_ENABLED then
		-- Matches ExpansionMosque anchor & Rotation so bikes sit squarely inside P1_Slab bays
		local mosqueCF = CFrame.new(55.55, 0, 44.05) * CFrame.Angles(0, -math.rad(7.5), 0)
		local mosqueBayY = 0.04 -- P1_Slab top surface (groundY 0.0 + 0.04 m)
		local bayYaw = -math.rad(7.5) + math.pi -- Facing south toward courtyard gate
		local bay1 = mosqueCF:PointToWorldSpace(Vector3.new(6.1, 0, 11.65))
		local bay2 = mosqueCF:PointToWorldSpace(Vector3.new(7.5, 0, 11.65))

		table.insert(specs, {
			name = "Masjid_Beat_PutihBiru",
			label = "Motor Jamaah Putih-Biru",
			style = "beat",
			posX = bay1.X,
			posZ = bay1.Z,
			baseY = mosqueBayY,
			yawRad = bayYaw,
			primary = Color3.fromRGB(232, 236, 240),
			secondary = Color3.fromRGB(36, 86, 152),
			accent = Color3.fromRGB(64, 148, 212),
			seatColor = BLACK_LEATHER,
			plate = "AB 5218 J",
		})
		table.insert(specs, {
			name = "Masjid_Bebek_Hitam",
			label = "Motor Jamaah Hitam-Perak",
			style = "bebek",
			posX = bay2.X,
			posZ = bay2.Z,
			baseY = mosqueBayY,
			yawRad = bayYaw,
			primary = Color3.fromRGB(34, 38, 42),
			secondary = Color3.fromRGB(182, 188, 194),
			accent = Color3.fromRGB(196, 162, 62),
			seatColor = BLACK_LEATHER,
			plate = "AB 3904 S",
		})
	end

	-- Jl. Samas Kretek north shoulder (Z = 95.05..95.50, SHOULDER_Y = ROAD_Y - 0.04)
	local shoulderY = (Config.ROAD_ELEVATION_M or 0.40) - 0.04
	table.insert(specs, {
		name = "NanaPancing_Scoopy_Krem",
		label = "Motor Pembeli Nana Pancing",
		style = "scoopy",
		posX = 97.0,
		posZ = 95.28,
		baseY = shoulderY,
		yawRad = -math.pi / 2,
		primary = Color3.fromRGB(232, 224, 206),
		secondary = Color3.fromRGB(72, 118, 156),
		accent = Color3.fromRGB(196, 156, 84),
		seatColor = BROWN_LEATHER,
		plate = "AB 4617 L",
	})
	table.insert(specs, {
		name = "MieAyam_Maxi_Merah",
		label = "Motor Pembeli Mie Ayam",
		style = "maxi",
		posX = 44.0,
		posZ = 95.28,
		baseY = shoulderY,
		yawRad = math.pi / 2,
		primary = Color3.fromRGB(154, 36, 40),
		secondary = Color3.fromRGB(38, 40, 44),
		accent = Color3.fromRGB(218, 178, 72),
		seatColor = BLACK_LEATHER,
		plate = "AB 6342 W",
	})

	for _, spec in ipairs(specs) do
		buildMotorbike(vehiclesFolder, spec)
	end
end

function VehicleBuilder.build(vehiclesFolder: Folder, denah: any)
	local selasar = requireZone(denah, "selasar_tengah")
	local parkiran = requireZone(denah, "parkiran_sepeda")
	local jalan = requireZone(denah, "jalan_depan")

	local kanopi = requireZone(denah, "seberang_kanopi_galvalum")
	local rumah2 = requireZone(denah, "seberang_rumah_2")
	local rumah1 = requireZone(denah, "seberang_rumah_1")
	local suroGarage = requireZone(denah, "suro_garage")
	local bangunanUtara = requireZone(denah, "bangunan_utara")

	-- 1. Four DISTINCT Indonesian Motorbike Types parked neatly in selasar_tengah
	--    Center lane (> 2.8 m) remains wide open for walking through to Kantin / Dapur!
	local selY = (selasar.floor_elevation_m or 0.0) + 0.05
	local selCX = selasar.meters.center_x_m
	local selNorthZ = selasar.meters.z_min + 0.90
	local selSouthZ = selasar.meters.z_max - 0.90

	local selasarMotorSpecs: { MotorSpec } = {
		{
			name = "Beat_MerahHitam",
			label = "Motor Skutik Merah-Hitam",
			style = "beat",
			posX = selCX + 1.80,
			posZ = selNorthZ,
			baseY = selY,
			yawRad = -math.pi / 2,
			primary = Color3.fromRGB(196, 36, 40),
			secondary = Color3.fromRGB(34, 36, 40),
			accent = Color3.fromRGB(238, 240, 242),
			seatColor = BLACK_LEATHER,
			plate = "AB 2041 C",
		},
		{
			name = "Scoopy_KremMint",
			label = "Motor Retro Krem-Mint",
			style = "scoopy",
			posX = selCX - 1.15,
			posZ = selNorthZ,
			baseY = selY,
			yawRad = -math.pi / 2,
			primary = Color3.fromRGB(233, 225, 207),
			secondary = Color3.fromRGB(114, 188, 168),
			accent = Color3.fromRGB(196, 152, 86),
			seatColor = BROWN_LEATHER,
			plate = "AB 3112 M",
		},
		{
			name = "Maxi_AbuBiru",
			label = "Motor Maxi Abu-Biru",
			style = "maxi",
			posX = selCX + 1.75,
			posZ = selSouthZ,
			baseY = selY,
			yawRad = -math.pi / 2,
			primary = Color3.fromRGB(68, 77, 88),
			secondary = Color3.fromRGB(38, 78, 138),
			accent = Color3.fromRGB(96, 158, 228),
			seatColor = BLACK_LEATHER,
			plate = "AB 5820 K",
		},
		{
			name = "Bebek_HitamPerak",
			label = "Motor Bebek Hitam-Perak",
			style = "bebek",
			posX = selCX - 1.20,
			posZ = selSouthZ,
			baseY = selY,
			yawRad = -math.pi / 2,
			primary = Color3.fromRGB(32, 34, 38),
			secondary = Color3.fromRGB(184, 190, 198),
			accent = Color3.fromRGB(204, 48, 44),
			seatColor = BLACK_LEATHER,
			plate = "AB 4409 R",
		},
	}

	for _, spec in ipairs(selasarMotorSpecs) do
		buildMotorbike(vehiclesFolder, spec)
	end

	-- 2. Five extra drivable village motorbikes along road shoulders (clear of poles, trees & fences!)
	-- Park neatly on the asphalt road edges (NOT on top of neighbor fences!)
	local roadShoulderY = (jalan.floor_elevation_m or Config.ROAD_ELEVATION_M) + 0.02
	local eastShoulderX = jalan.meters.x_max - 0.58
	local westShoulderX = jalan.meters.x_min + 0.58

	local villageMotorSpecs: { MotorSpec } = {
		{
			name = "Warga_KanopiGalvalum",
			label = "Motor Warga Hijau-Perak",
			style = "bebek",
			posX = eastShoulderX,
			posZ = kanopi.meters.center_z_m - 0.30,
			baseY = roadShoulderY,
			yawRad = math.rad(10),
			primary = Color3.fromRGB(38, 92, 58),
			secondary = Color3.fromRGB(186, 192, 196),
			accent = Color3.fromRGB(224, 186, 56),
			seatColor = BLACK_LEATHER,
			plate = "AB 6192 T",
		},
		{
			name = "Warga_RumahBaluster",
			label = "Motor Warga Merah Marun",
			style = "scoopy",
			posX = eastShoulderX,
			posZ = rumah2.meters.center_z_m - 0.20,
			baseY = roadShoulderY,
			yawRad = math.rad(-10),
			primary = Color3.fromRGB(132, 36, 46),
			secondary = Color3.fromRGB(236, 228, 212),
			accent = Color3.fromRGB(192, 154, 88),
			seatColor = BROWN_LEATHER,
			plate = "AB 3784 D",
		},
		{
			name = "Warga_KiosMarun",
			label = "Motor Kios Hitam-Perunggu",
			style = "maxi",
			posX = eastShoulderX,
			posZ = rumah1.meters.center_z_m - 0.80,
			baseY = roadShoulderY,
			yawRad = math.rad(14),
			primary = Color3.fromRGB(34, 36, 40),
			secondary = Color3.fromRGB(134, 102, 62),
			accent = Color3.fromRGB(206, 164, 78),
			seatColor = BLACK_LEATHER,
			plate = "AB 5017 P",
		},
		{
			name = "Warga_SuroGarage",
			label = "Motor Bengkel Biru-Hitam",
			style = "beat",
			posX = eastShoulderX,
			posZ = suroGarage.meters.center_z_m - 0.50,
			baseY = roadShoulderY,
			yawRad = math.rad(-8),
			primary = Color3.fromRGB(38, 102, 186),
			secondary = Color3.fromRGB(32, 34, 38),
			accent = Color3.fromRGB(242, 244, 246),
			seatColor = BLACK_LEATHER,
			plate = "AB 2935 N",
		},
		{
			name = "Warga_TetanggaUtara",
			label = "Motor Tetangga Marun-Perak",
			style = "bebek",
			posX = westShoulderX,
			posZ = bangunanUtara.meters.center_z_m - 0.20,
			baseY = roadShoulderY,
			yawRad = math.rad(172),
			primary = Color3.fromRGB(118, 36, 42),
			secondary = Color3.fromRGB(190, 194, 198),
			accent = Color3.fromRGB(232, 224, 206),
			seatColor = BLACK_LEATHER,
			plate = "AB 4812 B",
		},
	}

	for _, spec in ipairs(villageMotorSpecs) do
		buildMotorbike(vehiclesFolder, spec)
	end

	-- 3. Six Drivable Student Bicycles in parkiran_sepeda (3 distinct styles: BMX, MiniKeranjang, MTB)
	local zm = parkiran.meters
	local bikeBaseY = (parkiran.floor_elevation_m or 0.0) + 0.06
	local rackZ = zm.z_max - 1.15
	local rackX1 = zm.x_min + 1.40
	local rackX2 = zm.x_max - 1.50
	local bikeSpanStart = rackX1 + 0.85
	local bikeSpanEnd = rackX2 - 0.85
	local bikeZ = rackZ - 0.72 -- Slightly clear of the steel rack so riders roll right out North!

	local studentBikeSpecs: { BikeSpec } = {
		{
			name = "Sepeda_BMX_Merah",
			label = "Sepeda BMX Merah",
			style = "bmx",
			posX = 0,
			posZ = bikeZ,
			baseY = bikeBaseY,
			yawRad = 0,
			frameColor = Color3.fromRGB(198, 48, 44),
			accentColor = Color3.fromRGB(238, 240, 242),
			seatColor = BLACK_LEATHER,
		},
		{
			name = "Sepeda_Mini_Mint",
			label = "Sepeda Mini Keranjang Mint",
			style = "mini",
			posX = 0,
			posZ = bikeZ,
			baseY = bikeBaseY,
			yawRad = 0,
			frameColor = Color3.fromRGB(108, 192, 168),
			accentColor = Color3.fromRGB(238, 232, 218),
			seatColor = BROWN_LEATHER,
		},
		{
			name = "Sepeda_MTB_Biru",
			label = "Sepeda MTB Biru",
			style = "mtb",
			posX = 0,
			posZ = bikeZ,
			baseY = bikeBaseY,
			yawRad = 0,
			frameColor = Color3.fromRGB(42, 108, 194),
			accentColor = Color3.fromRGB(236, 206, 54),
			seatColor = BLACK_LEATHER,
		},
		{
			name = "Sepeda_BMX_Oranye",
			label = "Sepeda BMX Oranye",
			style = "bmx",
			posX = 0,
			posZ = bikeZ,
			baseY = bikeBaseY,
			yawRad = 0,
			frameColor = Color3.fromRGB(228, 112, 36),
			accentColor = Color3.fromRGB(36, 38, 42),
			seatColor = BLACK_LEATHER,
		},
		{
			name = "Sepeda_Mini_MerahMuda",
			label = "Sepeda Mini Keranjang Pink",
			style = "mini",
			posX = 0,
			posZ = bikeZ,
			baseY = bikeBaseY,
			yawRad = 0,
			frameColor = Color3.fromRGB(224, 148, 164),
			accentColor = Color3.fromRGB(244, 238, 226),
			seatColor = BROWN_LEATHER,
		},
		{
			name = "Sepeda_MTB_Hijau",
			label = "Sepeda MTB Hijau",
			style = "mtb",
			posX = 0,
			posZ = bikeZ,
			baseY = bikeBaseY,
			yawRad = 0,
			frameColor = Color3.fromRGB(48, 146, 76),
			accentColor = Color3.fromRGB(224, 228, 224),
			seatColor = BLACK_LEATHER,
		},
	}

	for i, spec in ipairs(studentBikeSpecs) do
		local t = if #studentBikeSpecs > 1 then (i - 1) / (#studentBikeSpecs - 1) else 0.5
		spec.posX = bikeSpanStart + (bikeSpanEnd - bikeSpanStart) * t
		buildBicycle(vehiclesFolder, spec)
	end

	-- 4. Parked motorbikes near Masjid Darussalam SE parking, Nana Pancing & Mie Ayam Merapi 2
	if Config.EXPANSION_ENABLED then
		buildExpansionMotorbikes(vehiclesFolder)
	end
end

return VehicleBuilder
