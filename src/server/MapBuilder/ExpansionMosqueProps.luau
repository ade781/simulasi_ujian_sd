--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local MapUtils = require(script.Parent.MapUtils)

local ExpansionMosqueProps = {}

local COLORS = table.freeze({
	Teak = Color3.fromRGB(112, 66, 36),
	TeakDark = Color3.fromRGB(78, 46, 26),
	Glass = Color3.fromRGB(162, 204, 218),
	VentBg = Color3.fromRGB(48, 56, 52),
	MosqueGreen = Color3.fromRGB(40, 122, 78),
	Gold = Color3.fromRGB(218, 178, 64),
	WallWhite = Color3.fromRGB(240, 240, 236),
	FenceWhite = Color3.fromRGB(244, 244, 240),
	PillarCap = Color3.fromRGB(204, 206, 202),
	Concrete = Color3.fromRGB(154, 156, 152),
	ConcreteDark = Color3.fromRGB(116, 118, 114),
	TileLight = Color3.fromRGB(214, 224, 218),
	TileBlue = Color3.fromRGB(122, 168, 178),
	Chrome = Color3.fromRGB(196, 202, 208),
	SignBg = Color3.fromRGB(28, 92, 58),
	SignText = Color3.fromRGB(246, 228, 162),
	StripeWhite = Color3.fromRGB(238, 238, 232),
	HornGrey = Color3.fromRGB(218, 220, 216),
	CoconutTrunk = Color3.fromRGB(118, 94, 70),
	CoconutLeaf = Color3.fromRGB(64, 116, 48),
	BananaTrunk = Color3.fromRGB(116, 134, 78),
	BananaLeaf = Color3.fromRGB(82, 148, 56),
})

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	castShadow: boolean,
	transparency: number?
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
	p.Transparency = transparency or 0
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
	castShadow: boolean,
	transparency: number?
): Part
	local sx = math.max(0.04, math.abs(x2 - x1) * S)
	local sz = math.max(0.04, math.abs(z2 - z1) * S)
	local sy = math.max(0.04, heightM * S)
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
		castShadow,
		transparency
	)
end

-- Tall teak-framed exterior window trim + 3 vertical louver vents above it.
-- When hasWallOpening is true, ExpansionMosque already builds the recessed frame/glass/mullion,
-- so we only add proud exterior trim + vents offset cleanly outward (+0.06 m) with zero z-fighting.
local function buildWindowWithVents(
	parent: Instance,
	name: string,
	S: number,
	cf: CFrame,
	widthM: number,
	heightM: number,
	hasWallOpening: boolean
): ()
	local w = widthM * S
	local h = heightM * S
	local trimD = 0.06 * S

	if hasWallOpening then
		-- Exterior teak lintel & sill trim proud of wall (no duplicate glass/frame plane)
		makePart(
			parent,
			name .. "_TrimTop",
			Vector3.new(w + 0.14 * S, 0.08 * S, trimD),
			cf * CFrame.new(0, h / 2 + 0.04 * S, 0),
			COLORS.Teak,
			Enum.Material.Wood,
			false,
			false
		)
		makePart(
			parent,
			name .. "_TrimBot",
			Vector3.new(w + 0.14 * S, 0.08 * S, trimD),
			cf * CFrame.new(0, -h / 2 - 0.04 * S, 0),
			COLORS.Teak,
			Enum.Material.Wood,
			false,
			false
		)
	else
		-- Solid wall (West): layered faux exterior window cleanly offset outward
		makePart(
			parent,
			name .. "_Frame",
			Vector3.new(w, h, trimD),
			cf,
			COLORS.Teak,
			Enum.Material.Wood,
			false,
			false
		)
		makePart(
			parent,
			name .. "_Glass",
			Vector3.new(w - 0.18 * S, h - 0.22 * S, 0.02 * S),
			cf * CFrame.new(0, 0, -0.045 * S),
			COLORS.Glass,
			Enum.Material.Glass,
			false,
			false,
			0.32
		)
		makePart(
			parent,
			name .. "_Mullion",
			Vector3.new(0.07 * S, h - 0.16 * S, 0.03 * S),
			cf * CFrame.new(0, 0, -0.06 * S),
			COLORS.TeakDark,
			Enum.Material.Wood,
			false,
			false
		)
	end

	-- 3 vertical vents above each window panel
	local ventY = h / 2 + 0.30 * S
	local ventW = 0.14 * S
	local ventH = 0.38 * S
	for i = -1, 1 do
		local vx = i * (w * 0.3)
		makePart(
			parent,
			name .. "_Vent_" .. tostring(i + 2),
			Vector3.new(ventW, ventH, trimD),
			cf * CFrame.new(vx, ventY, 0),
			COLORS.VentBg,
			Enum.Material.SmoothPlastic,
			false,
			false
		)
	end
end

-- Exterior door header trim, gold handles (on ExpansionMosque leaves), and arched transom accent
local function buildMainDoor(parent: Instance, name: string, S: number, cf: CFrame): Part
	local doorW = 1.66 * S
	local doorH = 2.38 * S

	-- Exterior header jamb trim proud of wall (no duplicate leaves; ExpansionMosque builds them)
	local header = makePart(
		parent,
		name .. "_Header",
		Vector3.new(doorW + 0.24 * S, 0.14 * S, 0.08 * S),
		cf * CFrame.new(0, doorH / 2 + 0.07 * S, 0),
		COLORS.TeakDark,
		Enum.Material.Wood,
		false,
		false
	)
	-- Gold handles seated on exterior face of ExpansionMosque's recessed teak door leaves
	for _, side in ipairs({ -1, 1 }) do
		local suffix = if side < 0 then "L" else "R"
		makePart(
			parent,
			name .. "_Handle_" .. suffix,
			Vector3.new(0.05 * S, 0.22 * S, 0.04 * S),
			cf * CFrame.new(side * 0.12 * S, -0.05 * S, 0.11 * S),
			COLORS.Gold,
			Enum.Material.Metal,
			false,
			false
		)
	end
	-- Arched green-gold calligraphy/rooster transom accent (cleanly layered outward)
	local archY = doorH / 2 + 0.48 * S
	local archDisc = makePart(
		parent,
		name .. "_TransomGreen",
		Vector3.new(0.06 * S, doorW * 0.92, doorW * 0.56),
		cf * CFrame.new(0, archY, 0) * CFrame.Angles(0, math.rad(90), 0),
		COLORS.MosqueGreen,
		Enum.Material.SmoothPlastic,
		false,
		false
	)
	archDisc.Shape = Enum.PartType.Cylinder

	makePart(
		parent,
		name .. "_TransomGoldArch",
		Vector3.new(doorW * 0.96, 0.08 * S, 0.04 * S),
		cf * CFrame.new(0, archY - 0.16 * S, -0.055 * S),
		COLORS.Gold,
		Enum.Material.Metal,
		false,
		false
	)

	makePart(
		parent,
		name .. "_TransomCrest",
		Vector3.new(0.46 * S, 0.26 * S, 0.04 * S),
		cf * CFrame.new(0, archY + 0.06 * S, -0.06 * S),
		COLORS.Gold,
		Enum.Material.Metal,
		false,
		false
	)
	return header
end

-- White X-cross iron fence bay between two points (3 parts: top rail + 2 X-cross bars)
local function buildFenceBay(
	parent: Instance,
	name: string,
	S: number,
	p1: Vector2,
	p2: Vector2,
	baseY: number,
	railH: number
): ()
	local delta = p2 - p1
	local lenM = delta.Magnitude
	if lenM < 0.25 then
		return
	end
	local mid = (p1 + p2) * 0.5
	local yaw = math.atan2(delta.Y, delta.X)
	local botY = baseY + 0.22
	local topY = baseY + railH - 0.10
	local centerY = (botY + topY) * 0.5
	local bayH = topY - botY
	local diagLen = math.sqrt(lenM * lenM + bayH * bayH)
	local diagAngle = math.atan2(bayH, lenM)

	local baseCf = CFrame.new(mid.X * S, centerY * S, mid.Y * S) * CFrame.Angles(0, -yaw, 0)
	-- Top rail
	makePart(
		parent,
		name .. "_Rail",
		Vector3.new(lenM * S, 0.06 * S, 0.05 * S),
		CFrame.new(mid.X * S, topY * S, mid.Y * S) * CFrame.Angles(0, -yaw, 0),
		COLORS.FenceWhite,
		Enum.Material.Metal,
		true,
		false
	)
	-- X-cross iron diagonals (slightly different Z thickness avoids center-cross z-fighting)
	makePart(
		parent,
		name .. "_X1",
		Vector3.new(diagLen * S, 0.045 * S, 0.042 * S),
		baseCf * CFrame.Angles(0, 0, diagAngle),
		COLORS.FenceWhite,
		Enum.Material.Metal,
		false,
		false
	)
	makePart(
		parent,
		name .. "_X2",
		Vector3.new(diagLen * S, 0.045 * S, 0.036 * S),
		baseCf * CFrame.Angles(0, 0, -diagAngle),
		COLORS.FenceWhite,
		Enum.Material.Metal,
		false,
		false
	)
end

-- Capped concrete fence pillar (2 parts)
local function buildFencePillar(
	parent: Instance,
	name: string,
	S: number,
	pos: Vector2,
	baseY: number,
	heightM: number,
	widthM: number
): ()
	local half = widthM * 0.5
	makeBoxM(
		parent,
		name,
		S,
		pos.X - half,
		pos.Y - half,
		pos.X + half,
		pos.Y + half,
		baseY,
		heightM,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true,
		true
	)
	makeBoxM(
		parent,
		name .. "_Cap",
		S,
		pos.X - half - 0.04,
		pos.Y - half - 0.04,
		pos.X + half + 0.04,
		pos.Y + half + 0.04,
		baseY + heightM,
		0.08,
		COLORS.PillarCap,
		Enum.Material.Concrete,
		false,
		false
	)
end

-- Wudhu station (5 faucets) + 2 compact WC cubicles (W1: 3.2 x 5.8 x 2.45 m) (15 parts)
local function buildWudhuAndWC(
	parent: Instance,
	S: number,
	groundY: number,
	xMin: number,
	zMin: number
): ()
	local w = 3.2
	local d = 5.8
	local h = 2.45
	local xMax = xMin + w
	local zMax = zMin + d
	local wcEndZ = zMin + 3.3

	-- Slab base
	makeBoxM(
		parent,
		"W1_Slab",
		S,
		xMin,
		zMin,
		xMax,
		zMax,
		groundY,
		0.14,
		COLORS.Concrete,
		Enum.Material.Concrete,
		true,
		false
	)
	-- 2 compact WC cubicles block
	makeBoxM(
		parent,
		"W1_WCBody",
		S,
		xMin + 0.2,
		zMin + 0.05,
		xMax - 0.05,
		wcEndZ,
		groundY + 0.14,
		h - 0.14,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true,
		true
	)
	-- WC flat sloped roof
	makeBoxM(
		parent,
		"W1_WCRoof",
		S,
		xMin - 0.1,
		zMin - 0.05,
		xMax + 0.1,
		wcEndZ + 0.1,
		groundY + h,
		0.12,
		COLORS.ConcreteDark,
		Enum.Material.Concrete,
		true,
		true
	)
	-- 2 WC doors facing west (-X)
	for i = 1, 2 do
		local dz = zMin + 0.85 + (i - 1) * 1.45
		makeBoxM(
			parent,
			"W1_WCDoor_" .. tostring(i),
			S,
			xMin + 0.12,
			dz - 0.36,
			xMin + 0.21,
			dz + 0.36,
			groundY + 0.16,
			1.9,
			COLORS.MosqueGreen,
			Enum.Material.SmoothPlastic,
			false,
			false
		)
		makeBoxM(
			parent,
			"W1_WCVent_" .. tostring(i),
			S,
			xMin + 0.12,
			dz - 0.32,
			xMin + 0.21,
			dz + 0.32,
			groundY + 2.12,
			0.2,
			COLORS.VentBg,
			Enum.Material.SmoothPlastic,
			false,
			false
		)
	end

	-- Wudhu splash wall on east side
	makeBoxM(
		parent,
		"W1_WudhuWall",
		S,
		xMax - 0.24,
		wcEndZ,
		xMax - 0.05,
		zMax,
		groundY + 0.14,
		1.55,
		COLORS.TileLight,
		Enum.Material.CeramicTiles,
		true,
		false
	)
	-- Wudhu curb/drain trough
	local wudhuTrough = makeBoxM(
		parent,
		"W1_WudhuTrough",
		S,
		xMax - 1.1,
		wcEndZ + 0.05,
		xMax - 0.24,
		zMax - 0.05,
		groundY + 0.14,
		0.18,
		COLORS.TileBlue,
		Enum.Material.CeramicTiles,
		true,
		false
	)
	wudhuTrough:SetAttribute("WorshipPromptType", "wudhu")
	-- Wudhu light canopy
	makeBoxM(
		parent,
		"W1_WudhuCanopy",
		S,
		xMin + 0.4,
		wcEndZ + 0.05,
		xMax + 0.1,
		zMax + 0.1,
		groundY + 2.25,
		0.09,
		COLORS.MosqueGreen,
		Enum.Material.Metal,
		false,
		true
	)
	-- 5 chrome faucets spaced along east wall
	local wudhuSpan = (zMax - wcEndZ) - 0.4
	for i = 1, 5 do
		local fz = wcEndZ + 0.2 + ((i - 0.5) / 5) * wudhuSpan
		makeBoxM(
			parent,
			"W1_Faucet_" .. tostring(i),
			S,
			xMax - 0.44,
			fz - 0.035,
			xMax - 0.22,
			fz + 0.035,
			groundY + 0.88,
			0.08,
			COLORS.Chrome,
			Enum.Material.Metal,
			false,
			false
		)
	end
end

-- Slim white loudspeaker tower (MN1: 0.48 x 0.48 x 9.35 m) with 2 horn cones (7 parts)
local function buildMinaretTower(
	parent: Instance,
	S: number,
	pos: Vector2,
	groundY: number
): ()
	local half = 0.24
	local h = 9.35
	-- Pedestal base
	makeBoxM(
		parent,
		"MN1_Base",
		S,
		pos.X - 0.42,
		pos.Y - 0.42,
		pos.X + 0.42,
		pos.Y + 0.42,
		groundY,
		0.65,
		COLORS.Concrete,
		Enum.Material.Concrete,
		true,
		true
	)
	-- Slim white shaft (0.48 x 0.48 x 9.35 m)
	makeBoxM(
		parent,
		"MN1_Shaft",
		S,
		pos.X - half,
		pos.Y - half,
		pos.X + half,
		pos.Y + half,
		groundY,
		h,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true,
		true
	)
	-- Decorative green collar
	makeBoxM(
		parent,
		"MN1_Collar",
		S,
		pos.X - 0.30,
		pos.Y - 0.30,
		pos.X + 0.30,
		pos.Y + 0.30,
		groundY + h - 1.25,
		0.22,
		COLORS.MosqueGreen,
		Enum.Material.SmoothPlastic,
		false,
		false
	)
	-- Top cap & finial
	makeBoxM(
		parent,
		"MN1_Cap",
		S,
		pos.X - 0.32,
		pos.Y - 0.32,
		pos.X + 0.32,
		pos.Y + 0.32,
		groundY + h,
		0.16,
		COLORS.Gold,
		Enum.Material.Metal,
		false,
		false
	)
	makeBoxM(
		parent,
		"MN1_Finial",
		S,
		pos.X - 0.04,
		pos.Y - 0.04,
		pos.X + 0.04,
		pos.Y + 0.04,
		groundY + h + 0.16,
		0.75,
		COLORS.Gold,
		Enum.Material.Metal,
		false,
		false
	)
	-- 2 loudspeaker horn cones facing SE and SW
	local hornY = groundY + h - 0.55
	for i, yawDeg in ipairs({ 35, 135 }) do
		local yaw = math.rad(yawDeg)
		local dir = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
		local hornPos = Vector3.new(pos.X, hornY, pos.Y) + dir * 0.44
		local horn = makePart(
			parent,
			"MN1_Horn_" .. tostring(i),
			Vector3.new(0.46 * S, 0.34 * S, 0.34 * S),
			CFrame.new(hornPos * S) * CFrame.Angles(0, -yaw, math.rad(-14)),
			COLORS.HornGrey,
			Enum.Material.Metal,
			false,
			false
		)
		horn.Shape = Enum.PartType.Cylinder
	end
end

-- Coconut tree (6 parts: 2 trunk segments + 4 drooping fronds)
local function buildCoconutTree(
	parent: Instance,
	name: string,
	S: number,
	pos: Vector2,
	groundY: number,
	heightM: number,
	leanYawDeg: number
): ()
	local yaw = math.rad(leanYawDeg)
	local dx = math.cos(yaw)
	local dz = math.sin(yaw)
	local lowerH = heightM * 0.52
	local upperH = heightM * 0.50

	local p1 = Vector3.new(pos.X + dx * 0.25, groundY + lowerH * 0.5, pos.Y + dz * 0.25)
	local t1 = makePart(
		parent,
		name .. "_Trunk1",
		Vector3.new(lowerH * S, 0.34 * S, 0.34 * S),
		CFrame.new(p1 * S) * CFrame.Angles(0, -yaw, math.rad(82)),
		COLORS.CoconutTrunk,
		Enum.Material.Wood,
		true,
		true
	)
	t1.Shape = Enum.PartType.Cylinder

	local crown = Vector3.new(pos.X + dx * 0.85, groundY + heightM, pos.Y + dz * 0.85)
	local p2 = (
		Vector3.new(pos.X + dx * 0.48, groundY + lowerH, pos.Y + dz * 0.48) + crown
	) * 0.5
	local t2 = makePart(
		parent,
		name .. "_Trunk2",
		Vector3.new(upperH * S, 0.26 * S, 0.26 * S),
		CFrame.new(p2 * S) * CFrame.Angles(0, -yaw, math.rad(78)),
		COLORS.CoconutTrunk,
		Enum.Material.Wood,
		false,
		true
	)
	t2.Shape = Enum.PartType.Cylinder

	for i = 1, 4 do
		local fYaw = yaw + math.rad((i - 1) * 90 + 25)
		local fx = crown.X + math.cos(fYaw) * 1.35
		local fz = crown.Z + math.sin(fYaw) * 1.35
		makePart(
			parent,
			name .. "_Frond_" .. tostring(i),
			Vector3.new(2.7 * S, 0.09 * S, 0.58 * S),
			CFrame.new(fx * S, (crown.Y - 0.18) * S, fz * S)
				* CFrame.Angles(0, -fYaw, math.rad(-22)),
			COLORS.CoconutLeaf,
			Enum.Material.Grass,
			false,
			false
		)
	end
end

-- Banana tree (5 parts: 1 pseudostem + 4 broad leaves)
local function buildBananaTree(
	parent: Instance,
	name: string,
	S: number,
	pos: Vector2,
	groundY: number,
	heightM: number,
	rotOffsetDeg: number
): ()
	local stem = makePart(
		parent,
		name .. "_Stem",
		Vector3.new(heightM * S, 0.22 * S, 0.22 * S),
		CFrame.new(pos.X * S, (groundY + heightM * 0.5) * S, pos.Y * S)
			* CFrame.Angles(0, 0, math.rad(90)),
		COLORS.BananaTrunk,
		Enum.Material.Wood,
		true,
		false
	)
	stem.Shape = Enum.PartType.Cylinder

	for i = 1, 4 do
		local lYaw = math.rad(rotOffsetDeg + (i - 1) * 90)
		local lx = pos.X + math.cos(lYaw) * 0.92
		local lz = pos.Y + math.sin(lYaw) * 0.92
		makePart(
			parent,
			name .. "_Leaf_" .. tostring(i),
			Vector3.new(1.85 * S, 0.06 * S, 0.56 * S),
			CFrame.new(lx * S, (groundY + heightM + 0.08) * S, lz * S)
				* CFrame.Angles(0, -lYaw, math.rad(-18)),
			COLORS.BananaLeaf,
			Enum.Material.Grass,
			false,
			false
		)
	end
end

function ExpansionMosqueProps.build(parent: Instance, ctx: any): ()
	local S: number = (ctx and ctx.S) or Config.STUDS_PER_METER
	local groundY: number = (ctx and ctx.groundY) or 0.0
	local floorY: number = (ctx and ctx.floorY) or 0.60
	local hallW: number = (ctx and ctx.hallW) or 10.4
	local hallD: number = (ctx and ctx.hallD) or 10.0
	local yardW: number = (ctx and ctx.yardW) or 19.6
	local yardD: number = (ctx and ctx.yardD) or 21.0
	local domeLocalX: number = (ctx and ctx.domeLocalX) or 7.4
	local domeLocalZ: number = (ctx and ctx.domeLocalZ) or 6.8
	local eastVerandaD: number = (ctx and ctx.eastVerandaD) or 2.4

	local folder = MapUtils.ensureFolder(parent, "MosqueProps")

	local halfW = hallW * 0.5
	local halfD = hallD * 0.5
	local winY = floorY + 1.72
	local winW = 1.60
	local winH = 1.85

	-- 1. Window trims + 3 vertical vents along all 4 hall walls
	-- Offset cleanly outward by +0.06 m; N/S/E reuse ExpansionMosque's real openings & glass
	local trimOffsetM = 0.06
	buildWindowWithVents(
		folder,
		"Win_N1",
		S,
		CFrame.new(-2.5 * S, winY * S, (-halfD - trimOffsetM) * S),
		winW,
		winH,
		true
	)
	buildWindowWithVents(
		folder,
		"Win_N2",
		S,
		CFrame.new(2.5 * S, winY * S, (-halfD - trimOffsetM) * S),
		winW,
		winH,
		true
	)
	buildWindowWithVents(
		folder,
		"Win_S1",
		S,
		CFrame.new(-2.8 * S, winY * S, (halfD + trimOffsetM) * S)
			* CFrame.Angles(0, math.rad(180), 0),
		winW,
		winH,
		true
	)
	buildWindowWithVents(
		folder,
		"Win_S2",
		S,
		CFrame.new(2.8 * S, winY * S, (halfD + trimOffsetM) * S)
			* CFrame.Angles(0, math.rad(180), 0),
		winW,
		winH,
		true
	)
	buildWindowWithVents(
		folder,
		"Win_W1",
		S,
		CFrame.new((-halfW - trimOffsetM) * S, winY * S, -3.2 * S)
			* CFrame.Angles(0, math.rad(90), 0),
		winW,
		winH,
		false
	)
	buildWindowWithVents(
		folder,
		"Win_W2",
		S,
		CFrame.new((-halfW - trimOffsetM) * S, winY * S, 3.2 * S)
			* CFrame.Angles(0, math.rad(90), 0),
		winW,
		winH,
		false
	)
	buildWindowWithVents(
		folder,
		"Win_E1",
		S,
		CFrame.new((halfW + trimOffsetM) * S, winY * S, -2.9 * S)
			* CFrame.Angles(0, math.rad(-90), 0),
		winW,
		winH,
		true
	)
	buildWindowWithVents(
		folder,
		"Win_E2",
		S,
		CFrame.new((halfW + trimOffsetM) * S, winY * S, 2.9 * S)
			* CFrame.Angles(0, math.rad(-90), 0),
		winW,
		winH,
		true
	)

	-- 2. Main door exterior trim, handles & green-gold arch transom (east & south)
	local doorY = floorY + 1.19
	local eastDoorHeader = buildMainDoor(
		folder,
		"Door_East",
		S,
		CFrame.new((halfW + trimOffsetM) * S, doorY * S, 0) * CFrame.Angles(0, math.rad(-90), 0)
	)
	eastDoorHeader:SetAttribute("WorshipPromptType", "shalat")
	buildMainDoor(
		folder,
		"Door_South",
		S,
		CFrame.new(0, doorY * S, (halfD + trimOffsetM) * S) * CFrame.Angles(0, math.rad(180), 0)
	)

	-- 3. White X-cross iron perimeter fence + capped concrete pillars (72 parts)
	-- Courtyard edges aligned with ExpansionMosque (dome offset 7.4, 6.8), open gate facing SE
	local xMin = -domeLocalX
	local xMax = yardW - domeLocalX
	local zMin = -domeLocalZ
	local zMax = yardD - domeLocalZ
	local gateX1 = xMax - 5.6 -- +6.6
	local gateX2 = xMax - 1.8 -- +10.4

	local pillars: { { pos: Vector2, h: number, w: number } } = {
		-- North row (NW corner to NE corner)
		{ pos = Vector2.new(xMin, zMin), h = 1.52, w = 0.34 },
		{ pos = Vector2.new(xMin + yardW / 3, zMin), h = 1.28, w = 0.28 },
		{ pos = Vector2.new(xMin + (2 * yardW) / 3, zMin), h = 1.28, w = 0.28 },
		{ pos = Vector2.new(xMax, zMin), h = 1.52, w = 0.34 },
		-- West interior + SW corner
		{ pos = Vector2.new(xMin, zMin + yardD / 3), h = 1.28, w = 0.28 },
		{ pos = Vector2.new(xMin, zMin + (2 * yardD) / 3), h = 1.28, w = 0.28 },
		{ pos = Vector2.new(xMin, zMax), h = 1.52, w = 0.34 },
		-- East interior + SE corner
		{ pos = Vector2.new(xMax, zMin + yardD / 3), h = 1.28, w = 0.28 },
		{ pos = Vector2.new(xMax, zMin + (2 * yardD) / 3), h = 1.28, w = 0.28 },
		{ pos = Vector2.new(xMax, zMax), h = 1.52, w = 0.34 },
		-- South interior + open gate pillars
		{ pos = Vector2.new((xMin + gateX1) * 0.5, zMax), h = 1.32, w = 0.28 },
		{ pos = Vector2.new(gateX1, zMax), h = 1.76, w = 0.40 },
		{ pos = Vector2.new(gateX2, zMax), h = 1.76, w = 0.40 },
	}
	for i, pl in ipairs(pillars) do
		buildFencePillar(folder, "FencePillar_" .. tostring(i), S, pl.pos, groundY, pl.h, pl.w)
	end

	local bays: { { Vector2 } } = {
		-- North
		{ pillars[1].pos, pillars[2].pos },
		{ pillars[2].pos, pillars[3].pos },
		{ pillars[3].pos, pillars[4].pos },
		-- West
		{ pillars[1].pos, pillars[5].pos },
		{ pillars[5].pos, pillars[6].pos },
		{ pillars[6].pos, pillars[7].pos },
		-- East
		{ pillars[4].pos, pillars[8].pos },
		{ pillars[8].pos, pillars[9].pos },
		{ pillars[9].pos, pillars[10].pos },
		-- South (west of open gate & short bay east of open gate)
		{ pillars[7].pos, pillars[11].pos },
		{ pillars[11].pos, pillars[12].pos },
		{ pillars[13].pos, pillars[10].pos },
	}
	for i, bay in ipairs(bays) do
		buildFenceBay(folder, "FenceBay_" .. tostring(i), S, bay[1], bay[2], groundY, 1.24)
	end

	-- 4. Wudhu station (5 faucets) + 2 compact WC cubicles (W1: 3.2 x 5.8 x 2.45 m) (15 parts)
	buildWudhuAndWC(folder, S, groundY, xMax - 3.5, zMin + 0.4)

	-- 5. Sandal rack near east veranda steps (4 parts)
	local rackX = halfW + eastVerandaD + 0.35
	local rackZ = 2.0
	for _, zOff in ipairs({ -0.68, 0.68 }) do
		makeBoxM(
			folder,
			"SandalRack_Post_" .. (if zOff < 0 then "N" else "S"),
			S,
			rackX - 0.16,
			rackZ + zOff - 0.03,
			rackX + 0.16,
			rackZ + zOff + 0.03,
			groundY,
			0.62,
			COLORS.TeakDark,
			Enum.Material.Wood,
			true,
			false
		)
	end
	for i, shelfY in ipairs({ 0.18, 0.42 }) do
		makeBoxM(
			folder,
			"SandalRack_Shelf_" .. tostring(i),
			S,
			rackX - 0.15,
			rackZ - 0.66,
			rackX + 0.15,
			rackZ + 0.66,
			groundY + shelfY,
			0.035,
			COLORS.Teak,
			Enum.Material.Wood,
			false,
			false
		)
	end

	-- 6. Motorbike parking strip (P1) near SE courtyard gate (4 parts)
	local p1X1, p1X2 = 5.4, 11.0
	local p1Z1, p1Z2 = 9.9, 13.4
	makeBoxM(
		folder,
		"P1_Slab",
		S,
		p1X1,
		p1Z1,
		p1X2,
		p1Z2,
		groundY,
		0.04,
		COLORS.ConcreteDark,
		Enum.Material.Concrete,
		true,
		false
	)
	for i = 1, 3 do
		local sx = p1X1 + i * 1.4
		makeBoxM(
			folder,
			"P1_Stripe_" .. tostring(i),
			S,
			sx - 0.04,
			p1Z1 + 0.25,
			sx + 0.04,
			p1Z2 - 0.25,
			groundY + 0.042,
			0.015,
			COLORS.StripeWhite,
			Enum.Material.SmoothPlastic,
			false,
			false
		)
	end

	-- 7. Slim white loudspeaker tower (MN1: 0.48 x 0.48 x 9.35 m) at NW corner (7 parts)
	buildMinaretTower(folder, S, Vector2.new(xMin + 0.9, zMin + 0.9), groundY)

	-- 8. Signboard via MapUtils.makeSign facing SE (Gang Masjid) (3 parts)
	local signX = gateX1 - 0.85
	local signZ = zMax + 0.45
	local signCf = CFrame.new(signX * S, (groundY + 1.55) * S, signZ * S)
		* CFrame.Angles(0, math.rad(-18), 0)
	for _, xOff in ipairs({ -0.82, 0.82 }) do
		makePart(
			folder,
			"SignPost_" .. (if xOff < 0 then "L" else "R"),
			Vector3.new(0.08 * S, 1.9 * S, 0.06 * S),
			signCf * CFrame.new(xOff * S, -0.58 * S, 0),
			COLORS.ConcreteDark,
			Enum.Material.Metal,
			true,
			false
		)
	end
	local board = MapUtils.makeSign(
		folder,
		"MosqueSignboard",
		Vector3.new(2.3 * S, 0.92 * S, 0.08 * S),
		signCf,
		COLORS.SignBg,
		COLORS.SignText,
		"MASJID DARUSSALAM\nDusun Cimpon",
		Enum.NormalId.Back,
		Enum.Font.GothamBold
	)
	board.CastShadow = false

	-- 9. 3 coconut trees south + 3 banana trees west of pendopo (33 parts)
	buildCoconutTree(folder, "Coconut_1", S, Vector2.new(-3.8, zMax + 1.4), groundY, 7.6, -70)
	buildCoconutTree(folder, "Coconut_2", S, Vector2.new(0.4, zMax + 1.7), groundY, 8.4, 85)
	buildCoconutTree(folder, "Coconut_3", S, Vector2.new(4.1, zMax + 1.5), groundY, 7.2, 62)

	buildBananaTree(folder, "Banana_1", S, Vector2.new(-4.8, 6.4), groundY, 2.55, 18)
	buildBananaTree(folder, "Banana_2", S, Vector2.new(-3.6, 8.2), groundY, 2.35, 64)
	buildBananaTree(folder, "Banana_3", S, Vector2.new(-5.2, 10.0), groundY, 2.7, 112)
end

return ExpansionMosqueProps
