--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local ExpansionConstructionProps = {}

local C = SchoolPalette.Construction

local COLORS = table.freeze({
	PalletWood = Color3.fromRGB(142, 106, 66),
	PlankWood = Color3.fromRGB(154, 118, 76),
	GravelGrey = Color3.fromRGB(124, 122, 118),
	ConeOrange = SchoolPalette.SportEquipment.ConeOrange,
	ConeStripeWhite = Color3.fromRGB(242, 242, 238),
	MixerYellow = Color3.fromRGB(228, 172, 34),
	DarkSteel = Color3.fromRGB(52, 56, 60),
	WheelbarrowRed = Color3.fromRGB(168, 56, 44),
	DitchConcrete = Color3.fromRGB(122, 124, 120),
	DitchWater = SchoolPalette.Surroundings.DitchWater,
	BridgeConcrete = Color3.fromRGB(158, 160, 156),
	LampWhite = Color3.fromRGB(252, 248, 232),
})

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	castShadow: boolean
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Material = material
	p.CanCollide = canCollide
	p.CastShadow = castShadow
	p.Parent = parent
	return p
end

local function makeBoxM(
	parent: Instance,
	name: string,
	S: number,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	baseY: number,
	heightM: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	castShadow: boolean
): Part
	local sx = math.max(0.05, math.abs(x2 - x1) * S)
	local sz = math.max(0.05, math.abs(z2 - z1) * S)
	local sy = math.max(0.05, heightM * S)
	local cx = ((x1 + x2) / 2) * S
	local cz = ((z1 + z2) / 2) * S
	local cy = (baseY + heightM / 2) * S
	return makePart(
		parent,
		name,
		Vector3.new(sx, sy, sz),
		CFrame.new(cx, cy, cz),
		color,
		material,
		canCollide,
		castShadow
	)
end

local function makeCylinder(
	parent: Instance,
	name: string,
	S: number,
	radiusM: number,
	lengthM: number,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	castShadow: boolean
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(lengthM * S, radiusM * 2 * S, radiusM * 2 * S)
	p.CFrame = cf
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Material = material
	p.CanCollide = canCollide
	p.CastShadow = castShadow
	p.Parent = parent
	return p
end

local function makeWedge(
	parent: Instance,
	name: string,
	S: number,
	sizeM: Vector3,
	centerM: Vector3,
	yawRad: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	castShadow: boolean
): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Anchored = true
	w.CanCollide = canCollide
	w.CastShadow = castShadow
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Size = sizeM * S
	w.CFrame = CFrame.new(centerM * S) * CFrame.Angles(0, yawRad, 0)
	w.Color = color
	w.Material = material
	w.Parent = parent
	return w
end

-- Bamboo scaffolding (steger) along the front concrete column line (Z = 81.5..83.5)
local function buildScaffolding(parent: Instance, S: number, baseY: number): ()
	local model = Instance.new("Model")
	model.Name = "BambooScaffolding"
	model.Parent = parent

	local xStart = 67.6
	local xEnd = 79.4
	local zBack = 81.9
	local zFront = 82.9
	local poleH = 4.6
	local r = 0.055
	local xs = { xStart, 70.55, 73.5, 76.45, xEnd }
	local uprightRot = CFrame.Angles(0, 0, math.pi / 2)

	for i, x in ipairs(xs) do
		makeCylinder(
			model,
			"StegerPostFront_" .. tostring(i),
			S,
			r,
			poleH,
			CFrame.new(x * S, (baseY + poleH / 2) * S, zFront * S) * uprightRot,
			C.BambooScaffold,
			Enum.Material.Wood,
			false,
			true
		)
		makeCylinder(
			model,
			"StegerPostBack_" .. tostring(i),
			S,
			r,
			poleH,
			CFrame.new(x * S, (baseY + poleH / 2) * S, zBack * S) * uprightRot,
			C.BambooScaffold,
			Enum.Material.Wood,
			false,
			false
		)
	end

	local spanLen = (xEnd - xStart) + 0.4
	local midX = (xStart + xEnd) / 2
	for _, yOff in ipairs({ 1.9, 3.6 }) do
		makeCylinder(
			model,
			"StegerLedgerFront_" .. tostring(yOff),
			S,
			0.045,
			spanLen,
			CFrame.new(midX * S, (baseY + yOff) * S, zFront * S),
			C.BambooScaffold,
			Enum.Material.Wood,
			false,
			false
		)
		makeCylinder(
			model,
			"StegerLedgerBack_" .. tostring(yOff),
			S,
			0.045,
			spanLen,
			CFrame.new(midX * S, (baseY + yOff) * S, zBack * S),
			C.BambooScaffold,
			Enum.Material.Wood,
			false,
			false
		)
		-- Working plank walkway resting on ledgers
		makeBoxM(
			model,
			"StegerPlank_" .. tostring(yOff),
			S,
			xStart - 0.1,
			zBack + 0.12,
			xEnd + 0.1,
			zFront - 0.12,
			baseY + yOff + 0.04,
			0.06,
			COLORS.PlankWood,
			Enum.Material.WoodPlanks,
			true,
			true
		)
	end

	-- Two diagonal wind braces across the front bays
	for i, cx in ipairs({ 70.55, 76.45 }) do
		local cf = CFrame.new(cx * S, (baseY + 1.9) * S, (zFront + 0.07) * S)
			* CFrame.Angles(0, 0, if i == 1 then 0.52 else -0.52)
		makeCylinder(
			model,
			"StegerBrace_" .. tostring(i),
			S,
			0.04,
			3.4,
			cf,
			C.BambooScaffold,
			Enum.Material.Wood,
			false,
			false
		)
	end

	-- Putlogs tying front and back posts together at upper deck
	local depthLen = (zFront - zBack) + 0.35
	local midZ = (zBack + zFront) / 2
	for i, x in ipairs(xs) do
		makeCylinder(
			model,
			"StegerPutlog_" .. tostring(i),
			S,
			0.04,
			depthLen,
			CFrame.new(x * S, (baseY + 3.55) * S, midZ * S) * CFrame.Angles(0, math.pi / 2, 0),
			C.BambooScaffold,
			Enum.Material.Wood,
			false,
			false
		)
	end
end

-- Red brick stack on a wooden pallet (BrickStackRed)
local function buildBrickStack(parent: Instance, S: number, baseY: number): ()
	local model = Instance.new("Model")
	model.Name = "BrickStack"
	model.Parent = parent

	local x1, z1 = 76.3, 86.2
	local x2, z2 = 78.5, 87.9

	-- Wooden pallet runners & deck
	for i, rx in ipairs({ x1 + 0.2, (x1 + x2) / 2, x2 - 0.2 }) do
		makeBoxM(
			model,
			"PalletRunner_" .. tostring(i),
			S,
			rx - 0.07,
			z1,
			rx + 0.07,
			z2,
			baseY,
			0.09,
			COLORS.PalletWood,
			Enum.Material.Wood,
			false,
			false
		)
	end
	makeBoxM(
		model,
		"PalletDeck",
		S,
		x1,
		z1,
		x2,
		z2,
		baseY + 0.09,
		0.05,
		COLORS.PalletWood,
		Enum.Material.WoodPlanks,
		true,
		false
	)

	local topY = baseY + 0.14
	makeBoxM(
		model,
		"BrickLayer_1",
		S,
		x1 + 0.08,
		z1 + 0.08,
		x2 - 0.08,
		z2 - 0.08,
		topY,
		0.46,
		C.BrickStackRed,
		Enum.Material.Brick,
		true,
		true
	)
	makeBoxM(
		model,
		"BrickLayer_2",
		S,
		x1 + 0.14,
		z1 + 0.12,
		x2 - 0.18,
		z2 - 0.12,
		topY + 0.46,
		0.42,
		C.BrickStackRed,
		Enum.Material.Brick,
		true,
		false
	)
	makeBoxM(
		model,
		"BrickLayer_3",
		S,
		x1 + 0.18,
		z1 + 0.16,
		x1 + 1.25,
		z2 - 0.2,
		topY + 0.88,
		0.32,
		C.BrickStackRed,
		Enum.Material.Brick,
		false,
		false
	)
	makeBoxM(
		model,
		"LooseBrick",
		S,
		x2 - 0.65,
		z1 + 0.45,
		x2 - 0.35,
		z1 + 0.62,
		topY + 0.88,
		0.12,
		C.BrickStackRed,
		Enum.Material.Brick,
		false,
		false
	)
end

-- Pyramid mound built from 4 WedgeParts meeting at a central peak
local function buildMound(
	parent: Instance,
	name: string,
	S: number,
	cx: number,
	cz: number,
	baseY: number,
	halfX: number,
	halfZ: number,
	heightM: number,
	color: Color3,
	material: Enum.Material
): ()
	local cy = baseY + heightM / 2
	makeWedge(
		parent,
		name .. "_N",
		S,
		Vector3.new(halfX * 2, heightM, halfZ),
		Vector3.new(cx, cy, cz - halfZ / 2),
		0,
		color,
		material,
		true,
		true
	)
	makeWedge(
		parent,
		name .. "_S",
		S,
		Vector3.new(halfX * 2, heightM, halfZ),
		Vector3.new(cx, cy, cz + halfZ / 2),
		math.pi,
		color,
		material,
		true,
		true
	)
	makeWedge(
		parent,
		name .. "_W",
		S,
		Vector3.new(halfZ * 2, heightM, halfX),
		Vector3.new(cx - halfX / 2, cy, cz),
		math.pi / 2,
		color,
		material,
		true,
		false
	)
	makeWedge(
		parent,
		name .. "_E",
		S,
		Vector3.new(halfZ * 2, heightM, halfX),
		Vector3.new(cx + halfX / 2, cy, cz),
		-math.pi / 2,
		color,
		material,
		true,
		false
	)
end

-- Grey cement bag stack on wooden skid (CementBagGrey)
local function buildCementStack(parent: Instance, S: number, baseY: number): ()
	local model = Instance.new("Model")
	model.Name = "CementBagStack"
	model.Parent = parent

	local x1, z1 = 79.3, 84.7
	local x2, z2 = 81.2, 86.1
	makeBoxM(
		model,
		"CementSkid",
		S,
		x1,
		z1,
		x2,
		z2,
		baseY,
		0.08,
		COLORS.PalletWood,
		Enum.Material.WoodPlanks,
		false,
		false
	)

	local idx = 0
	for layer = 0, 2 do
		local ly = baseY + 0.08 + layer * 0.19
		for col = 0, 1 do
			idx += 1
			local bx1 = x1 + 0.08 + col * 0.90
			local bx2 = bx1 + 0.80 - (if layer == 2 and col == 1 then 0.06 else 0)
			local bz1 = z1 + 0.10 + (if layer % 2 == 1 then 0.06 else 0)
			local bz2 = z2 - 0.10 - (if layer % 2 == 1 then 0.04 else 0)
			makeBoxM(
				model,
				"CementBag_" .. tostring(idx),
				S,
				bx1,
				bz1,
				bx2,
				bz2,
				ly,
				0.18,
				C.CementBagGrey,
				Enum.Material.Fabric,
				layer == 0,
				false
			)
		end
	end
end

-- Wheelbarrow (angkong) near the sand mound
local function buildWheelbarrow(parent: Instance, S: number, baseY: number): ()
	local model = Instance.new("Model")
	model.Name = "Wheelbarrow"
	model.Parent = parent

	local cx, cz = 70.5, 85.4
	local yaw = CFrame.new(cx * S, baseY * S, cz * S) * CFrame.Angles(0, -0.45, 0)

	makeCylinder(
		model,
		"Wheel",
		S,
		0.20,
		0.10,
		yaw * CFrame.new(0.62 * S, 0.20 * S, 0) * CFrame.Angles(0, math.pi / 2, 0),
		COLORS.DarkSteel,
		Enum.Material.Metal,
		false,
		false
	)
	makePart(
		model,
		"Tray",
		Vector3.new(0.92 * S, 0.28 * S, 0.62 * S),
		yaw * CFrame.new(0.08 * S, 0.48 * S, 0) * CFrame.Angles(0, 0, -0.08),
		COLORS.WheelbarrowRed,
		Enum.Material.Metal,
		false,
		true
	)
	for i, zOff in ipairs({ -0.24, 0.24 }) do
		makePart(
			model,
			"HandleRail_" .. tostring(i),
			Vector3.new(1.48 * S, 0.05 * S, 0.05 * S),
			yaw * CFrame.new(-0.08 * S, 0.42 * S, zOff * S) * CFrame.Angles(0, 0, 0.16),
			COLORS.DarkSteel,
			Enum.Material.Metal,
			false,
			false
		)
		makePart(
			model,
			"SupportLeg_" .. tostring(i),
			Vector3.new(0.05 * S, 0.34 * S, 0.05 * S),
			yaw * CFrame.new(-0.34 * S, 0.17 * S, zOff * S),
			COLORS.DarkSteel,
			Enum.Material.Metal,
			false,
			false
		)
	end
end

-- Small yellow concrete mixer (molen) near the sand & gravel piles
local function buildConcreteMixer(parent: Instance, S: number, baseY: number): ()
	local model = Instance.new("Model")
	model.Name = "ConcreteMixer"
	model.Parent = parent

	local cx, cz = 74.1, 89.2
	local cf = CFrame.new(cx * S, baseY * S, cz * S) * CFrame.Angles(0, 0.35, 0)

	makePart(
		model,
		"Chassis",
		Vector3.new(1.45 * S, 0.12 * S, 0.90 * S),
		cf * CFrame.new(0, 0.28 * S, 0),
		COLORS.DarkSteel,
		Enum.Material.Metal,
		true,
		false
	)
	for i, zOff in ipairs({ -0.50, 0.50 }) do
		makeCylinder(
			model,
			"Wheel_" .. tostring(i),
			S,
			0.24,
			0.11,
			cf * CFrame.new(0, 0.24 * S, zOff * S) * CFrame.Angles(0, math.pi / 2, 0),
			COLORS.DarkSteel,
			Enum.Material.Metal,
			false,
			false
		)
	end
	for i, xOff in ipairs({ -0.38, 0.38 }) do
		makePart(
			model,
			"Upright_" .. tostring(i),
			Vector3.new(0.10 * S, 0.88 * S, 0.10 * S),
			cf * CFrame.new(xOff * S, 0.72 * S, 0),
			COLORS.MixerYellow,
			Enum.Material.Metal,
			false,
			false
		)
	end
	makeCylinder(
		model,
		"MixerDrum",
		S,
		0.44,
		0.92,
		cf * CFrame.new(0, 1.05 * S, 0) * CFrame.Angles(0, 0, 0.42),
		COLORS.MixerYellow,
		Enum.Material.Metal,
		true,
		true
	)
	makeCylinder(
		model,
		"MixerDrumRim",
		S,
		0.46,
		0.10,
		cf * CFrame.new(0.28 * S, 1.18 * S, 0) * CFrame.Angles(0, 0, 0.42),
		COLORS.DarkSteel,
		Enum.Material.Metal,
		false,
		false
	)
	makePart(
		model,
		"EngineBox",
		Vector3.new(0.46 * S, 0.42 * S, 0.44 * S),
		cf * CFrame.new(-0.62 * S, 0.55 * S, 0),
		COLORS.DarkSteel,
		Enum.Material.Metal,
		false,
		false
	)
	makeCylinder(
		model,
		"TiltWheel",
		S,
		0.22,
		0.05,
		cf * CFrame.new(0.48 * S, 0.96 * S, 0.42 * S) * CFrame.Angles(0, math.pi / 2, 0),
		COLORS.DarkSteel,
		Enum.Material.Metal,
		false,
		false
	)
end

-- Orange traffic cone (CanCollide=false, CastShadow=false)
local function buildCone(
	parent: Instance,
	name: string,
	S: number,
	x: number,
	z: number,
	baseY: number
): ()
	makeBoxM(
		parent,
		name .. "_Base",
		S,
		x - 0.19,
		z - 0.19,
		x + 0.19,
		z + 0.19,
		baseY,
		0.05,
		C.HazardBlack,
		Enum.Material.SmoothPlastic,
		false,
		false
	)
	makeCylinder(
		parent,
		name .. "_Body",
		S,
		0.12,
		0.62,
		CFrame.new(x * S, (baseY + 0.36) * S, z * S) * CFrame.Angles(0, 0, math.pi / 2),
		COLORS.ConeOrange,
		Enum.Material.SmoothPlastic,
		false,
		false
	)
end

-- Hazard tape ribbon between two points, named "HazardTape_*" for Phase 7 sway
local function buildHazardTapeSpan(
	parent: Instance,
	namePrefix: string,
	S: number,
	p1: Vector3,
	p2: Vector3,
	segments: number
): ()
	for i = 1, segments do
		local t0 = (i - 1) / segments
		local t1 = i / segments
		local a = p1:Lerp(p2, t0)
		local b = p1:Lerp(p2, t1)
		local mid = (a + b) / 2
		local len = (b - a).Magnitude
		local color = if i % 2 == 1 then C.HazardYellow else C.HazardBlack
		local cf = CFrame.lookAt(mid * S, b * S)
		makePart(
			parent,
			namePrefix .. "_" .. tostring(i),
			Vector3.new(0.03 * S, 0.10 * S, len * S),
			cf,
			color,
			Enum.Material.SmoothPlastic,
			false,
			false
		)
	end
end

local DEFAULT_GANG_Z_SOUTH = 95.5
local DEFAULT_GANG_Z_NORTH = 55.0
local DEFAULT_GANG_EAST_SOUTH = 63.4
local DEFAULT_GANG_EAST_NORTH = 66.50
local DEFAULT_WEST_FENCE_OFFSET = 0.60

type WestEdge = {
	gangZSouth: number,
	gangZNorth: number,
	gangEastSouth: number,
	gangEastNorth: number,
	westFenceOffset: number,
	sideGapZ1: number,
	sideGapZ2: number,
}

local function makeWestEdge(ctx: any): WestEdge
	local lot = ctx and ctx.lot
	return {
		gangZSouth = (lot and lot.gangZSouth) or DEFAULT_GANG_Z_SOUTH,
		gangZNorth = (lot and lot.gangZNorth) or DEFAULT_GANG_Z_NORTH,
		gangEastSouth = (lot and lot.gangEastSouth) or DEFAULT_GANG_EAST_SOUTH,
		gangEastNorth = (lot and lot.gangEastNorth) or DEFAULT_GANG_EAST_NORTH,
		westFenceOffset = (lot and lot.westFenceOffset) or DEFAULT_WEST_FENCE_OFFSET,
		sideGapZ1 = (lot and lot.sideGapZ1) or 76.2,
		sideGapZ2 = (lot and lot.sideGapZ2) or 78.4,
	}
end

local function gangEastX(edge: WestEdge, z: number): number
	local t = (edge.gangZSouth - z) / (edge.gangZSouth - edge.gangZNorth)
	return edge.gangEastSouth + (edge.gangEastNorth - edge.gangEastSouth) * t
end

-- Traffic cones & yellow-black hazard tape along South (Jl. Samas Kretek) & West (Gang Masjid)
local function buildPerimeterSafety(
	parent: Instance,
	S: number,
	baseY: number,
	edge: WestEdge
): ()
	local model = Instance.new("Model")
	model.Name = "PerimeterSafety"
	model.Parent = parent

	local tapeY = baseY + 0.62
	local southZ = 94.8
	local southXs = { 65.5, 69.5, 73.5, 77.5, 81.5 }
	for i, x in ipairs(southXs) do
		buildCone(model, "Cone_S_" .. tostring(i), S, x, southZ, baseY)
	end
	for i = 1, #southXs - 1 do
		buildHazardTapeSpan(
			model,
			"HazardTape_S" .. tostring(i),
			S,
			Vector3.new(southXs[i], tapeY, southZ),
			Vector3.new(southXs[i + 1], tapeY, southZ),
			2
		)
	end

	-- Diagonal west edge inside zinc fence, leaving gap for side gate & plank bridge (76.2..78.4)
	local westOffset = edge.westFenceOffset + 0.30
	local westZs = { 71.0, 75.6, 80.5, 92.5 }
	local westPts: { Vector3 } = {}
	for i, z in ipairs(westZs) do
		local x = gangEastX(edge, z) + westOffset
		buildCone(model, "Cone_W_" .. tostring(i), S, x, z, baseY)
		table.insert(westPts, Vector3.new(x, tapeY, z))
	end
	buildHazardTapeSpan(model, "HazardTape_W1", S, westPts[1], westPts[2], 2)
	buildHazardTapeSpan(model, "HazardTape_W2", S, westPts[3], westPts[4], 2)
end

-- West drainage ditch (SL1 parallel to Gang Masjid) + temporary concrete plank bridge at side gap
local function buildWestDitchAndBridge(
	parent: Instance,
	S: number,
	baseY: number,
	edge: WestEdge
): ()
	local model = Instance.new("Model")
	model.Name = "WestDrainageDitch"
	model.Parent = parent

	-- Ditch sits strictly between gang_masjid east edge (+0.08) and fence outer post (+0.54)
	local ditchOffset = 0.28
	local ditchW = 0.40
	local wallT = 0.05
	local zMin, zMax = 71.8, 95.5
	local ditchFloorY = 0.02

	local p1 = Vector3.new(gangEastX(edge, zMin) + ditchOffset, 0, zMin)
	local p2 = Vector3.new(gangEastX(edge, zMax) + ditchOffset, 0, zMax)
	local ditchLen = (p2 - p1).Magnitude
	local mid = (p1 + p2) / 2
	local baseCf = CFrame.lookAt(
		Vector3.new(mid.X * S, 0, mid.Z * S),
		Vector3.new(p1.X * S, 0, p1.Z * S)
	)
	local wallOff = (ditchW - wallT) / 2
	local wallH = math.max(0.14, baseY - ditchFloorY + 0.16)

	makePart(
		model,
		"DitchFloor",
		Vector3.new(ditchW * S, 0.06 * S, ditchLen * S),
		baseCf * CFrame.new(0, (ditchFloorY + 0.03) * S, 0),
		COLORS.DitchConcrete,
		Enum.Material.Concrete,
		true,
		false
	)
	makePart(
		model,
		"DitchWallWest",
		Vector3.new(wallT * S, wallH * S, ditchLen * S),
		baseCf * CFrame.new(-wallOff * S, (ditchFloorY + wallH / 2) * S, 0),
		COLORS.DitchConcrete,
		Enum.Material.Concrete,
		true,
		false
	)
	makePart(
		model,
		"DitchWallEast",
		Vector3.new(wallT * S, wallH * S, ditchLen * S),
		baseCf * CFrame.new(wallOff * S, (ditchFloorY + wallH / 2) * S, 0),
		COLORS.DitchConcrete,
		Enum.Material.Concrete,
		true,
		false
	)
	makePart(
		model,
		"DitchWater",
		Vector3.new((ditchW - wallT * 2) * S, 0.05 * S, math.max(0.1, ditchLen - 0.1) * S),
		baseCf * CFrame.new(0, (ditchFloorY + 0.085) * S, 0),
		COLORS.DitchWater,
		Enum.Material.Water,
		false,
		false
	)

	-- Temporary concrete plank bridge aligned inside west fence side gap (76.2..78.4)
	local bridgeZ1 = edge.sideGapZ1
	local bridgeZ2 = edge.sideGapZ2
	local plankCount = 3
	local plankGap = 0.08
	local plankW = ((bridgeZ2 - bridgeZ1) - (plankCount - 1) * plankGap) / plankCount
	local spanM = 0.90 -- From gang east edge (-0.11) over ditch through fence gap (+0.79)
	local spanCenterOff = -0.11 + spanM / 2
	local dir = (p2 - p1).Unit
	local right = Vector3.new(-dir.Z, 0, dir.X) -- Points east perpendicular to gang edge
	if right.X < 0 then
		right = -right
	end

	for i = 0, plankCount - 1 do
		local pz = bridgeZ1 + plankW / 2 + i * (plankW + plankGap)
		local origin = Vector3.new(gangEastX(edge, pz), 0, pz) + right * spanCenterOff
		local cf = CFrame.lookAt(
			Vector3.new(origin.X * S, (baseY + 0.10) * S, origin.Z * S),
			Vector3.new((origin.X + dir.X) * S, (baseY + 0.10) * S, (origin.Z + dir.Z) * S)
		)
		makePart(
			model,
			"BridgePlank_" .. tostring(i + 1),
			Vector3.new(spanM * S, 0.12 * S, plankW * S),
			cf,
			COLORS.BridgeConcrete,
			Enum.Material.Concrete,
			true,
			true
		)
	end
	for i, bz in ipairs({ bridgeZ1 + 0.06, bridgeZ2 - 0.06 }) do
		local origin = Vector3.new(gangEastX(edge, bz), 0, bz) + right * spanCenterOff
		local cf = CFrame.lookAt(
			Vector3.new(origin.X * S, (baseY + 0.20) * S, origin.Z * S),
			Vector3.new((origin.X + dir.X) * S, (baseY + 0.20) * S, (origin.Z + dir.Z) * S)
		)
		makePart(
			model,
			"BridgeCurb_" .. tostring(i),
			Vector3.new((spanM - 0.04) * S, 0.08 * S, 0.12 * S),
			cf,
			COLORS.PalletWood,
			Enum.Material.Wood,
			false,
			false
		)
	end
end

-- Tall metal project floodlight pole + white lamp head named "ProjectFloodlight"
local function buildFloodlightPole(parent: Instance, S: number, baseY: number): ()
	local model = Instance.new("Model")
	model.Name = "ProjectFloodlightPole"
	model.Parent = parent

	local x, z = 65.8, 93.1
	makeBoxM(
		model,
		"Footing",
		S,
		x - 0.24,
		z - 0.24,
		x + 0.24,
		z + 0.24,
		baseY,
		0.25,
		COLORS.DitchConcrete,
		Enum.Material.Concrete,
		true,
		false
	)
	makeCylinder(
		model,
		"Pole",
		S,
		0.07,
		5.4,
		CFrame.new(x * S, (baseY + 0.25 + 2.7) * S, z * S) * CFrame.Angles(0, 0, math.pi / 2),
		COLORS.DarkSteel,
		Enum.Material.Metal,
		true,
		true
	)
	local topY = baseY + 5.65
	makePart(
		model,
		"ArmBracket",
		Vector3.new(0.85 * S, 0.08 * S, 0.08 * S),
		CFrame.new((x + 0.35) * S, topY * S, (z - 0.25) * S) * CFrame.Angles(0, 0.65, 0),
		COLORS.DarkSteel,
		Enum.Material.Metal,
		false,
		false
	)
	local headCf = CFrame.new((x + 0.65) * S, (topY - 0.05) * S, (z - 0.45) * S)
		* CFrame.Angles(-0.55, 0.65, 0)
	makePart(
		model,
		"LampHousing",
		Vector3.new(0.56 * S, 0.36 * S, 0.16 * S),
		headCf * CFrame.new(0, 0, 0.08 * S),
		COLORS.DarkSteel,
		Enum.Material.Metal,
		false,
		false
	)
	local lamp = makePart(
		model,
		"ProjectFloodlight",
		Vector3.new(0.48 * S, 0.28 * S, 0.06 * S),
		headCf * CFrame.new(0, 0, -0.02 * S),
		COLORS.LampWhite,
		Enum.Material.SmoothPlastic,
		false,
		false
	)
	local beam = Instance.new("SpotLight")
	beam.Name = "FloodlightBeam"
	beam.Face = Enum.NormalId.Front
	beam.Color = Color3.fromRGB(255, 224, 168)
	beam.Brightness = 2.0
	beam.Range = 55
	beam.Angle = 80
	beam.Enabled = false
	beam.Parent = lamp
end

function ExpansionConstructionProps.build(parent: Instance, ctx: any): Model
	local S: number = (ctx and ctx.S) or Config.STUDS_PER_METER
	local lot = ctx and ctx.lot
	local slabY: number = (lot and lot.floorY) or 0.55
	local ditchBaseY: number = (lot and lot.groundY) or 0.0

	local root = Instance.new("Model")
	root.Name = "TokoSatiConstructionProps"
	root:SetAttribute("ZoneId", "toko_mbak_sati")
	root:SetAttribute("UnderConstruction", true)
	root.Parent = parent

	buildScaffolding(root, S, slabY)
	buildBrickStack(root, S, slabY)
	buildMound(
		root,
		"SandMound",
		S,
		68.2,
		88.6,
		slabY,
		1.85,
		1.6,
		1.25,
		C.SandPileTan,
		Enum.Material.Sand
	)
	buildMound(
		root,
		"GravelMound",
		S,
		72.1,
		89.0,
		slabY,
		1.45,
		1.25,
		0.95,
		COLORS.GravelGrey,
		Enum.Material.Slate
	)
	buildCementStack(root, S, slabY)
	buildWheelbarrow(root, S, slabY)
	buildConcreteMixer(root, S, slabY)
	local westEdge = makeWestEdge(ctx)
	buildPerimeterSafety(root, S, ditchBaseY, westEdge)
	buildWestDitchAndBridge(root, S, ditchBaseY, westEdge)
	buildFloodlightPole(root, S, slabY)

	return root
end

return ExpansionConstructionProps
