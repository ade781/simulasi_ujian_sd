--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local ExpansionMosqueRoof = {}

local PALETTE = table.freeze({
	ConcreteWhite = Color3.fromRGB(240, 243, 242),
	CeramicWhite = Color3.fromRGB(244, 248, 246),
	CeramicEmerald = Color3.fromRGB(22, 118, 78),
	CeramicEmeraldDark = Color3.fromRGB(16, 86, 58),
	CeramicEmeraldLight = Color3.fromRGB(48, 152, 102),
	DrumWindow = Color3.fromRGB(24, 52, 42),
	Gold = Color3.fromRGB(228, 184, 62),
	Terracotta = Color3.fromRGB(156, 78, 48),
	TerracottaRidge = Color3.fromRGB(118, 56, 34),
	Teak = Color3.fromRGB(98, 62, 36),
	GreenGreyRail = Color3.fromRGB(82, 102, 94),
})

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	castShadow: boolean
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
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

local function makeBox(
	parent: Instance,
	S: number,
	name: string,
	cx: number,
	baseY: number,
	cz: number,
	w: number,
	h: number,
	d: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	castShadow: boolean
): Part
	return makePart(
		parent,
		name,
		Vector3.new(w * S, h * S, d * S),
		CFrame.new(cx * S, (baseY + h * 0.5) * S, cz * S),
		color,
		material,
		canCollide,
		castShadow
	)
end

local function makeCylinder(
	parent: Instance,
	S: number,
	name: string,
	cx: number,
	baseY: number,
	cz: number,
	diameter: number,
	height: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	castShadow: boolean
): Part
	local p = makePart(
		parent,
		name,
		Vector3.new(height * S, diameter * S, diameter * S),
		CFrame.new(cx * S, (baseY + height * 0.5) * S, cz * S) * CFrame.Angles(0, 0, math.pi / 2),
		color,
		material,
		canCollide,
		castShadow
	)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function makeOctagonPrism(
	parent: Instance,
	S: number,
	prefix: string,
	baseY: number,
	height: number,
	flatDiameter: number,
	color: Color3,
	material: Enum.Material,
	castShadow: boolean
)
	local sideW = flatDiameter * math.tan(math.pi / 8)
	for i = 0, 3 do
		local yaw = math.rad(i * 45)
		makePart(
			parent,
			prefix .. "_" .. tostring(i + 1),
			Vector3.new(flatDiameter * S, height * S, sideW * S),
			CFrame.new(0, (baseY + height * 0.5) * S, 0) * CFrame.Angles(0, yaw, 0),
			color,
			material,
			false,
			castShadow
		)
	end
end

-- AT1: Stepped white concrete cornice + glazed green-white ceramic limas roof (12.2 x 11.8 m, Y = 4.10..6.42 m)
local function buildLimasRoof(parent: Instance, S: number)
	local at1 = Instance.new("Model")
	at1.Name = "AT1_LimasRoof"
	at1.Parent = parent

	-- Stepped white concrete cornice
	makeBox(
		at1,
		S,
		"CorniceLower",
		0,
		4.10,
		0,
		12.2,
		0.14,
		11.8,
		PALETTE.ConcreteWhite,
		Enum.Material.Concrete,
		false,
		true
	)
	makeBox(
		at1,
		S,
		"CorniceTrim",
		0,
		4.18,
		0,
		12.26,
		0.06,
		11.86,
		PALETTE.CeramicEmeraldDark,
		Enum.Material.SmoothPlastic,
		false,
		false
	)
	makeBox(
		at1,
		S,
		"CorniceUpper",
		0,
		4.24,
		0,
		11.85,
		0.14,
		11.45,
		PALETTE.ConcreteWhite,
		Enum.Material.Concrete,
		false,
		false
	)

	-- Glazed ceramic stepped pyramid layers (Y = 4.38..6.42 m)
	local layers = 9
	local baseY = 4.38
	local totalH = 2.04
	local lh = totalH / layers
	local startW, endW = 11.95, 4.52
	local startD, endD = 11.55, 4.52

	for i = 1, layers do
		local t = (i - 1) / (layers - 1)
		local w = startW + (endW - startW) * t
		local d = startD + (endD - startD) * t
		local color = if i == 1 or i == layers
			then PALETTE.CeramicEmeraldDark
			elseif i % 2 == 0 then PALETTE.CeramicWhite
			else PALETTE.CeramicEmerald
		local p = makeBox(
			at1,
			S,
			"LimasTier_" .. tostring(i),
			0,
			baseY + (i - 1) * lh,
			0,
			w,
			lh + 0.04,
			d,
			color,
			Enum.Material.SmoothPlastic,
			false,
			i == 1 or i == layers
		)
		p.Reflectance = 0.12
	end

	-- 4 diagonal corner hip ribs
	local corners = {
		{ -1, -1 },
		{ 1, -1 },
		{ 1, 1 },
		{ -1, 1 },
	}
	for idx, c in ipairs(corners) do
		local p0 = Vector3.new(c[1] * 5.88 * S, 4.38 * S, c[2] * 5.68 * S)
		local p1 = Vector3.new(c[1] * 2.22 * S, 6.40 * S, c[2] * 2.22 * S)
		local mid = (p0 + p1) * 0.5
		local len = (p1 - p0).Magnitude
		local cf = CFrame.lookAt(mid, p1)
		makePart(
			at1,
			"HipRib_" .. tostring(idx),
			Vector3.new(0.16 * S, 0.16 * S, len),
			cf,
			PALETTE.CeramicEmeraldDark,
			Enum.Material.SmoothPlastic,
			false,
			false
		)
	end
end

-- DR1: Octagonal white dome neck drum (Ø4.3 x 1.30 m, Y = 6.28..7.58 m)
local function buildDomeDrum(parent: Instance, S: number)
	local dr1 = Instance.new("Model")
	dr1.Name = "DR1_DomeDrum"
	dr1.Parent = parent

	makeOctagonPrism(
		dr1,
		S,
		"DrumBase",
		6.28,
		0.14,
		4.52,
		PALETTE.CeramicEmeraldDark,
		Enum.Material.SmoothPlastic,
		false
	)
	makeOctagonPrism(
		dr1,
		S,
		"DrumWall",
		6.42,
		1.02,
		4.30,
		PALETTE.ConcreteWhite,
		Enum.Material.Concrete,
		true
	)
	makeOctagonPrism(
		dr1,
		S,
		"DrumCornice",
		7.44,
		0.14,
		4.50,
		PALETTE.CeramicWhite,
		Enum.Material.SmoothPlastic,
		false
	)

	local apothem = 2.15 + 0.03
	for i = 0, 7 do
		local angle = math.rad(i * 45)
		local wx = math.sin(angle) * apothem * S
		local wz = math.cos(angle) * apothem * S
		local cf = CFrame.new(wx, 6.91 * S, wz) * CFrame.Angles(0, angle, 0)
		makePart(
			dr1,
			"DrumWindow_" .. tostring(i + 1),
			Vector3.new(0.56 * S, 0.70 * S, 0.08 * S),
			cf,
			PALETTE.DrumWindow,
			Enum.Material.SmoothPlastic,
			false,
			false
		)
	end
end

-- KB1: Onion dome with ceramic emerald green & white diamond segments (Ø4.56 x 2.72 m, Y = 7.58..10.30 m)
-- plus slender golden finial & crescent peaking at Y = 11.50 m
local function buildOnionDome(parent: Instance, S: number)
	local kb1 = Instance.new("Model")
	kb1.Name = "KB1_OnionDome"
	kb1.Parent = parent

	-- White ceramic base collar
	local collar = makeCylinder(
		kb1,
		S,
		"DomeCollar",
		0,
		7.52,
		0,
		4.32,
		0.14,
		PALETTE.CeramicWhite,
		Enum.Material.SmoothPlastic,
		false,
		false
	)
	collar.Reflectance = 0.1

	-- Inner core cylinders prevent hairline gaps between diamond facet plates
	local coreProfile = {
		{ y0 = 7.58, h = 0.56, d = 4.18 },
		{ y0 = 8.10, h = 0.72, d = 4.30 },
		{ y0 = 8.76, h = 0.72, d = 3.50 },
		{ y0 = 9.42, h = 0.86, d = 2.02 },
	}
	for i, c in ipairs(coreProfile) do
		makeCylinder(
			kb1,
			S,
			"DomeCore_" .. tostring(i),
			0,
			c.y0,
			0,
			c.d,
			c.h,
			PALETTE.CeramicEmeraldDark,
			Enum.Material.SmoothPlastic,
			false,
			true
		)
	end

	-- Outer diamond facet profile (6 bands x 8 sectors = 48 plates)
	local baseY = 7.58
	local totalH = 2.72
	local radii = { 1.98, 2.26, 2.28, 2.02, 1.48, 0.84, 0.18 }
	local tVals = { 0.00, 0.16, 0.34, 0.52, 0.70, 0.86, 1.00 }
	local sectors = 8

	for j = 1, #radii - 1 do
		local r0, r1 = radii[j], radii[j + 1]
		local y0 = baseY + tVals[j] * totalH
		local y1 = baseY + tVals[j + 1] * totalH
		local rMid = (r0 + r1) * 0.5
		local yMid = (y0 + y1) * 0.5
		local dr = r1 - r0
		local dy = y1 - y0
		local segLen = math.sqrt(dr * dr + dy * dy) + 0.08
		local tilt = math.atan2(-dr, dy)
		local chordW = 2 * math.max(r0, r1) * math.sin(math.pi / sectors) + 0.18
		local yawOffset = if j % 2 == 0 then math.pi / sectors else 0

		for i = 0, sectors - 1 do
			local yaw = i * (2 * math.pi / sectors) + yawOffset
			local px = math.sin(yaw) * rMid * S
			local pz = math.cos(yaw) * rMid * S
			local cf = CFrame.new(px, yMid * S, pz)
				* CFrame.Angles(0, yaw, 0)
				* CFrame.Angles(-tilt, 0, 0)
			local isGreen = ((i + j) % 2 == 0)
			local color = if isGreen then PALETTE.CeramicEmerald else PALETTE.CeramicWhite
			if j == 1 and isGreen then
				color = PALETTE.CeramicEmeraldDark
			elseif j >= 5 and isGreen then
				color = PALETTE.CeramicEmeraldLight
			end
			local facet = makePart(
				kb1,
				string.format("Facet_%d_%d", j, i + 1),
				Vector3.new(chordW * S, segLen * S, 0.10 * S),
				cf,
				color,
				Enum.Material.SmoothPlastic,
				false,
				false
			)
			facet.Reflectance = 0.16
		end
	end

	-- Golden finial & crescent (peaking at Y = 11.50 m)
	makeCylinder(
		kb1,
		S,
		"FinialBase",
		0,
		10.22,
		0,
		0.46,
		0.16,
		PALETTE.Gold,
		Enum.Material.Metal,
		false,
		false
	)
	makeCylinder(
		kb1,
		S,
		"FinialShaft",
		0,
		10.38,
		0,
		0.10,
		0.72,
		PALETTE.Gold,
		Enum.Material.Metal,
		false,
		false
	)

	local lowerOrb = makePart(
		kb1,
		"FinialOrbLower",
		Vector3.new(0.30 * S, 0.30 * S, 0.30 * S),
		CFrame.new(0, 10.50 * S, 0),
		PALETTE.Gold,
		Enum.Material.Metal,
		false,
		false
	)
	lowerOrb.Shape = Enum.PartType.Ball

	local upperOrb = makePart(
		kb1,
		"FinialOrbUpper",
		Vector3.new(0.20 * S, 0.20 * S, 0.20 * S),
		CFrame.new(0, 10.86 * S, 0),
		PALETTE.Gold,
		Enum.Material.Metal,
		false,
		false
	)
	upperOrb.Shape = Enum.PartType.Ball

	-- Crescent arc centered at Y = 11.29 m, horn tips reaching Y = 11.46..11.50 m
	local crescentAngles = { -68, -34, 0, 34, 68 }
	local crescentR = 0.19
	local crescentCY = 11.29
	for idx, deg in ipairs(crescentAngles) do
		local rad = math.rad(deg)
		local cx = math.sin(rad) * crescentR
		local cy = crescentCY - math.cos(rad) * crescentR
		makePart(
			kb1,
			"Crescent_" .. tostring(idx),
			Vector3.new(0.13 * S, 0.055 * S, 0.055 * S),
			CFrame.new(cx * S, cy * S, 0) * CFrame.Angles(0, 0, rad),
			PALETTE.Gold,
			Enum.Material.Metal,
			false,
			false
		)
	end

	-- Small star/diamond peaking strictly at Y = 11.50 m
	makePart(
		kb1,
		"FinialStar",
		Vector3.new(0.08 * S, 0.08 * S, 0.04 * S),
		CFrame.new(0, 11.443 * S, 0) * CFrame.Angles(0, 0, math.pi / 4),
		PALETTE.Gold,
		Enum.Material.Metal,
		false,
		false
	)
end

-- PD1: Pendopo gable roof (4.1 x 5.1 m, cx = -4.2, cz = 7.4, Y = 2.60..4.18 m)
local function buildPendopoRoof(parent: Instance, S: number)
	local pd1 = Instance.new("Model")
	pd1.Name = "PD1_PendopoRoof"
	pd1.Parent = parent

	local cx, cz = -4.2, 7.4
	local width, depth = 4.1, 5.1
	local eaveY = 2.86
	local ridgeY = 4.12
	local halfSpan = width * 0.5
	local pitchH = ridgeY - eaveY
	local slopeLen = math.sqrt(halfSpan * halfSpan + pitchH * pitchH) + 0.08
	local angle = math.atan2(pitchH, halfSpan)
	local midY = eaveY + pitchH * 0.5

	-- Clay-brown terracotta roof slopes
	makePart(
		pd1,
		"SlopeWest",
		Vector3.new(slopeLen * S, 0.14 * S, depth * S),
		CFrame.new((cx - halfSpan * 0.5) * S, midY * S, cz * S) * CFrame.Angles(0, 0, angle),
		PALETTE.Terracotta,
		Enum.Material.Slate,
		true,
		true
	)
	makePart(
		pd1,
		"SlopeEast",
		Vector3.new(slopeLen * S, 0.14 * S, depth * S),
		CFrame.new((cx + halfSpan * 0.5) * S, midY * S, cz * S) * CFrame.Angles(0, 0, -angle),
		PALETTE.Terracotta,
		Enum.Material.Slate,
		true,
		true
	)
	-- Ridge cap (top at Y = 4.18 m)
	makeBox(
		pd1,
		S,
		"RidgeCap",
		cx,
		ridgeY - 0.06,
		cz,
		0.26,
		0.12,
		depth + 0.06,
		PALETTE.TerracottaRidge,
		Enum.Material.Slate,
		false,
		false
	)

	-- South front gable triangular infill
	local gableZ = cz + depth * 0.5 - 0.18
	for _, side in ipairs({ -1, 1 }) do
		local wedge = Instance.new("WedgePart")
		wedge.Name = if side == -1 then "GableWest" else "GableEast"
		wedge.Anchored = true
		wedge.CanCollide = false
		wedge.CastShadow = false
		wedge.Color = PALETTE.ConcreteWhite
		wedge.Material = Enum.Material.Concrete
		wedge.TopSurface = Enum.SurfaceType.Smooth
		wedge.BottomSurface = Enum.SurfaceType.Smooth
		wedge.Size = Vector3.new(0.16 * S, pitchH * S, (halfSpan - 0.10) * S)
		local yaw = if side == -1 then math.pi / 2 else -math.pi / 2
		wedge.CFrame = CFrame.new((cx + side * (halfSpan - 0.10) * 0.5) * S, midY * S, gableZ * S)
			* CFrame.Angles(0, yaw, 0)
		wedge.Parent = pd1
	end

	-- Exposed teak rafters, tie-beams, wall-plates & ridge beam
	makeBox(
		pd1,
		S,
		"TeakRidgeBeam",
		cx,
		ridgeY - 0.22,
		cz,
		0.12,
		0.14,
		depth - 0.14,
		PALETTE.Teak,
		Enum.Material.Wood,
		false,
		false
	)
	for _, side in ipairs({ -1, 1 }) do
		makeBox(
			pd1,
			S,
			if side == -1 then "TeakPlateWest" else "TeakPlateEast",
			cx + side * 1.88,
			2.68,
			cz,
			0.14,
			0.14,
			depth - 0.10,
			PALETTE.Teak,
			Enum.Material.Wood,
			false,
			false
		)
	end
	for i = 0, 4 do
		local rz = cz - 2.1 + i * 1.05
		makeBox(
			pd1,
			S,
			"TeakTieBeam_" .. tostring(i + 1),
			cx,
			2.76,
			rz,
			3.86,
			0.11,
			0.12,
			PALETTE.Teak,
			Enum.Material.Wood,
			false,
			false
		)
	end
	for i = 0, 2 do
		local rz = cz - 1.8 + i * 1.8
		local rafterLen = slopeLen - 0.26
		for _, side in ipairs({ -1, 1 }) do
			makePart(
				pd1,
				string.format("TeakRafter_%s_%d", if side == -1 then "W" else "E", i + 1),
				Vector3.new(rafterLen * S, 0.10 * S, 0.10 * S),
				CFrame.new((cx + side * halfSpan * 0.48) * S, (midY - 0.11) * S, rz * S)
					* CFrame.Angles(0, 0, -side * angle),
				PALETTE.Teak,
				Enum.Material.Wood,
				false,
				false
			)
		end
	end

	-- Low green-grey side rails & front bargeboards
	for _, side in ipairs({ -1, 1 }) do
		makeBox(
			pd1,
			S,
			if side == -1 then "SideRailWest" else "SideRailEast",
			cx + side * 1.94,
			2.60,
			cz,
			0.10,
			0.22,
			depth - 0.04,
			PALETTE.GreenGreyRail,
			Enum.Material.SmoothPlastic,
			false,
			false
		)
		makePart(
			pd1,
			if side == -1 then "BargeboardWest" else "BargeboardEast",
			Vector3.new(slopeLen * S, 0.18 * S, 0.08 * S),
			CFrame.new(
				(cx + side * halfSpan * 0.5) * S,
				(midY - 0.03) * S,
				(cz + depth * 0.5 - 0.02) * S
			) * CFrame.Angles(0, 0, -side * angle),
			PALETTE.GreenGreyRail,
			Enum.Material.SmoothPlastic,
			false,
			false
		)
	end
end

function ExpansionMosqueRoof.build(parent: Instance, ctx: any)
	local S: number = (ctx and ctx.S) or Config.STUDS_PER_METER
	buildLimasRoof(parent, S)
	buildDomeDrum(parent, S)
	buildOnionDome(parent, S)
	buildPendopoRoof(parent, S)
end

return ExpansionMosqueRoof
