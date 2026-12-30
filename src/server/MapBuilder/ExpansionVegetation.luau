--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local ExpansionVegetation = {}

local STUDS: number = Config.STUDS_PER_METER
local MAX_PARTS = 450

-- Ground elevations matching dusun_cimpon_expanded.json
local GROUND_LAHAN_Y = 0.15
local GROUND_SAWAH_BUND_Y = 0.22
local GROUND_BUFFER_Y = 0.37

type Rect = {
	xMin: number,
	zMin: number,
	xMax: number,
	zMax: number,
}

type PlacedPos = {
	x: number,
	z: number,
	r: number,
}

local EXCLUSION_RECTS: { Rect } = table.freeze({
	-- Masjid Darussalam courtyard & building footprint
	{ xMin = 45.0, zMin = 36.0, xMax = 65.0, zMax = 58.0 },
	-- Gang Masjid concrete alley
	{ xMin = 60.0, zMin = 54.5, xMax = 67.2, zMax = 96.0 },
	-- Toko Mbak Sati zinc fence & backyard (X=63.6..83.2, Z=66.5..96.0)
	{ xMin = 63.0, zMin = 66.0, xMax = 84.0, zMax = 96.0 },
	-- Mie Ayam & Bakso Merapi 2 (front + rear wing; >=1.2m margin around 41.0..56.5, 68.5..76.5)
	{ xMin = 32.8, zMin = 67.0, xMax = 57.8, zMax = 95.0 },
	-- Bangunan antara Sati & Nana, Nana Pancing, Toko Putra Cell
	{ xMin = 82.5, zMin = 81.5, xMax = 90.5, zMax = 95.5 },
	{ xMin = 89.0, zMin = 79.5, xMax = 107.0, zMax = 95.5 },
	{ xMin = 105.5, zMin = 82.0, xMax = 123.0, zMax = 95.5 },
	-- Sawah kecil NW Nana Pancing (new bounds X=83.2..94.0, Z=56.0..75.5)
	{ xMin = 82.2, zMin = 55.0, xMax = 95.0, zMax = 76.5 },
	-- Rumah Messi
	{ xMin = -32.0, zMin = 75.5, xMax = -4.0, zMax = 94.5 },
	-- Jalan depan SDN Cimpon south extension
	{ xMin = -0.5, zMin = 30.0, xMax = 6.2, zMax = 95.5 },
	-- Keep Sawah Selatan SD rice paddy center open
	{ xMin = -35.5, zMin = 35.5, xMax = -6.5, zMax = 69.5 },
	-- Batch v6: Balai Dusun Cimpon (includes access road)
	{ xMin = 37.5, zMin = 102.5, xMax = 58.5, zMax = 129.5 },
	-- Batch v6: Taman Bermain Dusun (includes access road)
	{ xMin = 123.5, zMin = 102.5, xMax = 148.5, zMax = 131.5 },
	-- Batch v6: Hamparan Sawah Besar
	{ xMin = 130.5, zMin = 58.5, xMax = 169.5, zMax = 93.5 },
	-- Batch v6: Jalan Samas Timur extension
	{ xMin = 131.0, zMin = 94.0, xMax = 171.0, zMax = 104.0 },
	-- Batch v6: FishingSpot clearance
	{ xMin = 94.0, zMin = 103.5, xMax = 102.0, zMax = 109.5 },
})

local COLORS = table.freeze({
	CoconutTrunk = SchoolPalette.Surroundings.CoconutTrunk,
	CoconutFrond = SchoolPalette.Surroundings.CoconutFrond,
	CoconutFrondLight = Color3.fromRGB(84, 142, 62),
	BananaStem = Color3.fromRGB(118, 148, 72),
	BananaLeaf = SchoolPalette.Surroundings.BananaLeafGreen,
	BananaLeafDark = Color3.fromRGB(72, 126, 42),
	MangoTrunk = SchoolPalette.Courtyard.TreeTrunk,
	MangoCanopy = SchoolPalette.Courtyard.TreeFoliage,
	MangoCanopyDark = Color3.fromRGB(54, 102, 46),
	MangoCanopyLight = Color3.fromRGB(92, 150, 68),
	BushDark = Color3.fromRGB(58, 108, 48),
	BushLight = Color3.fromRGB(88, 142, 64),
})

-- Deterministic 32-bit LCG PRNG (zero math.random drift)
local function createRng(seed: number)
	local state = seed % 2147483647
	if state <= 0 then
		state = 1234567
	end
	local function nextFloat(): number
		state = (state * 16807) % 2147483647
		return (state - 1) / 2147483646
	end
	return {
		float = nextFloat,
		range = function(minVal: number, maxVal: number): number
			return minVal + nextFloat() * (maxVal - minVal)
		end,
		int = function(minVal: number, maxVal: number): number
			return minVal + math.floor(nextFloat() * (maxVal - minVal + 1))
		end,
	}
end

local function isBlocked(x: number, z: number, margin: number): boolean
	if z >= 93.0 - margin then
		return true
	end
	for _, rect in ipairs(EXCLUSION_RECTS) do
		if
			x >= rect.xMin - margin
			and x <= rect.xMax + margin
			and z >= rect.zMin - margin
			and z <= rect.zMax + margin
		then
			return true
		end
	end
	return false
end

local function isTooClose(placed: { PlacedPos }, x: number, z: number, radius: number): boolean
	for _, p in ipairs(placed) do
		local dx = x - p.x
		local dz = z - p.z
		local minDist = radius + p.r
		if dx * dx + dz * dz < minDist * minDist then
			return true
		end
	end
	return false
end

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	castShadow: boolean,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	if shape then
		p.Shape = shape
	end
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

-- 7 parts: 1 trunk + 6 radiating fronds
local function buildCoconutTree(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	baseYM: number,
	heightM: number,
	yawRad: number,
	leanRad: number
): number
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local trunkW = 0.34 * STUDS
	local trunkH = heightM * STUDS
	local basePos = Vector3.new(xM * STUDS, baseYM * STUDS, zM * STUDS)
	local leanCf = CFrame.new(basePos) * CFrame.Angles(0, yawRad, 0) * CFrame.Angles(leanRad, 0, 0)
	local trunkCf = leanCf * CFrame.new(0, trunkH * 0.5, 0)

	makePart(
		model,
		"Trunk",
		Vector3.new(trunkW, trunkH, trunkW),
		trunkCf,
		COLORS.CoconutTrunk,
		Enum.Material.Wood,
		true,
		true
	)

	local crownCf = leanCf * CFrame.new(0, trunkH, 0)
	local frondCount = 6
	for i = 1, frondCount do
		local angle = ((i - 1) / frondCount) * math.pi * 2
		local frondLen = (if i % 2 == 0 then 3.2 else 2.7) * STUDS
		local frondW = 0.85 * STUDS
		local droop = if i % 2 == 0 then -0.34 else -0.18
		local frondCf = crownCf
			* CFrame.Angles(0, angle, 0)
			* CFrame.Angles(droop, 0, 0)
			* CFrame.new(0, 0.12 * STUDS, frondLen * 0.45)

		makePart(
			model,
			"Frond_" .. tostring(i),
			Vector3.new(frondW, 0.12 * STUDS, frondLen),
			frondCf,
			if i % 2 == 0 then COLORS.CoconutFrond else COLORS.CoconutFrondLight,
			Enum.Material.Grass,
			false,
			false
		)
	end

	return 7
end

-- 6 parts: 1 pseudostem + 5 broad drooping banana leaves
local function buildBananaTree(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	baseYM: number,
	heightM: number,
	yawRad: number
): number
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local stemW = 0.28 * STUDS
	local stemH = heightM * STUDS
	local baseCf = CFrame.new(xM * STUDS, baseYM * STUDS, zM * STUDS) * CFrame.Angles(0, yawRad, 0)

	makePart(
		model,
		"Stem",
		Vector3.new(stemW, stemH, stemW),
		baseCf * CFrame.new(0, stemH * 0.5, 0),
		COLORS.BananaStem,
		Enum.Material.SmoothPlastic,
		false,
		false
	)

	local topCf = baseCf * CFrame.new(0, stemH * 0.92, 0)
	local leafCount = 5
	for i = 1, leafCount do
		local angle = ((i - 1) / leafCount) * math.pi * 2
		local leafLen = (if i % 2 == 0 then 2.3 else 1.95) * STUDS
		local leafW = 0.72 * STUDS
		local pitch = if i % 2 == 0 then -0.30 else -0.14
		local leafCf = topCf
			* CFrame.Angles(0, angle, 0)
			* CFrame.Angles(pitch, 0, 0)
			* CFrame.new(0, 0.1 * STUDS, leafLen * 0.48)

		makePart(
			model,
			"Leaf_" .. tostring(i),
			Vector3.new(leafW, 0.08 * STUDS, leafLen),
			leafCf,
			if i % 2 == 0 then COLORS.BananaLeaf else COLORS.BananaLeafDark,
			Enum.Material.Grass,
			false,
			false
		)
	end

	return 6
end

-- 5 parts: 1 trunk + 4 overlapping leafy canopy balls
local function buildMangoTree(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	baseYM: number,
	trunkHM: number,
	crownScale: number,
	yawRad: number
): number
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local trunkW = 0.42 * STUDS
	local trunkH = trunkHM * STUDS
	local baseCf = CFrame.new(xM * STUDS, baseYM * STUDS, zM * STUDS) * CFrame.Angles(0, yawRad, 0)

	makePart(
		model,
		"Trunk",
		Vector3.new(trunkW, trunkH, trunkW),
		baseCf * CFrame.new(0, trunkH * 0.5, 0),
		COLORS.MangoTrunk,
		Enum.Material.Wood,
		true,
		true
	)

	local s = crownScale * STUDS
	local crownCf = baseCf * CFrame.new(0, trunkH + 0.9 * s, 0)
	local puffs = {
		{
			name = "CanopyMain",
			offset = Vector3.new(0, 0, 0),
			size = 3.6,
			color = COLORS.MangoCanopy,
		},
		{
			name = "CanopyTop",
			offset = Vector3.new(0.25, 0.85, -0.15),
			size = 2.6,
			color = COLORS.MangoCanopyLight,
		},
		{
			name = "CanopySide1",
			offset = Vector3.new(-1.05, -0.2, 0.4),
			size = 2.5,
			color = COLORS.MangoCanopyDark,
		},
		{
			name = "CanopySide2",
			offset = Vector3.new(1.0, -0.1, -0.35),
			size = 2.4,
			color = COLORS.MangoCanopy,
		},
	}

	for _, puff in ipairs(puffs) do
		local d = puff.size * s
		makePart(
			model,
			puff.name,
			Vector3.new(d, d, d),
			crownCf * CFrame.new(puff.offset * s),
			puff.color,
			Enum.Material.Grass,
			false,
			false,
			Enum.PartType.Ball
		)
	end

	return 5
end

-- 2 parts: 2 overlapping shrub clusters (always CanCollide=false, CastShadow=false)
local function buildBush(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	baseYM: number,
	scale: number,
	yawRad: number
): number
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local s = scale * STUDS
	local baseCf = CFrame.new(xM * STUDS, baseYM * STUDS, zM * STUDS) * CFrame.Angles(0, yawRad, 0)

	makePart(
		model,
		"ClusterA",
		Vector3.new(1.35 * s, 1.35 * s, 1.35 * s),
		baseCf * CFrame.new(0, 0.45 * s, 0),
		COLORS.BushDark,
		Enum.Material.Grass,
		false,
		false,
		Enum.PartType.Ball
	)
	makePart(
		model,
		"ClusterB",
		Vector3.new(1.05 * s, 1.05 * s, 1.05 * s),
		baseCf * CFrame.new(0.55 * s, 0.36 * s, 0.25 * s),
		COLORS.BushLight,
		Enum.Material.Grass,
		false,
		false,
		Enum.PartType.Ball
	)

	return 2
end

type ZoneSpec = {
	name: string,
	rects: { Rect },
	baseY: number,
	coconut: number,
	banana: number,
	mango: number,
	bush: number,
}

local ZONE_SPECS: { ZoneSpec } = {
	{
		name = "LahanKosongTimur",
		rects = { { xMin = 7.5, zMin = 31.0, xMax = 44.0, zMax = 72.0 } },
		baseY = GROUND_LAHAN_Y,
		coconut = 10,
		banana = 9,
		mango = 9,
		bush = 18,
	},
	{
		name = "SawahSelatanEdges",
		rects = {
			-- North bund edge
			{ xMin = -40.0, zMin = 31.0, xMax = -2.0, zMax = 35.0 },
			-- South bund edge
			{ xMin = -40.0, zMin = 70.0, xMax = -2.0, zMax = 74.0 },
			-- West bund edge
			{ xMin = -40.0, zMin = 35.0, xMax = -36.0, zMax = 70.0 },
			-- East bund edge
			{ xMin = -6.0, zMin = 35.0, xMax = -2.0, zMax = 70.0 },
		},
		baseY = GROUND_SAWAH_BUND_Y,
		coconut = 6,
		banana = 5,
		mango = 3,
		bush = 12,
	},
	{
		name = "OuterEastNorthBuffer",
		rects = {
			-- North-East behind Masjid Darussalam
			{ xMin = 68.0, zMin = 34.0, xMax = 122.0, zMax = 52.0 },
			-- East of sawah kecil Nana & north of Toko Putra Cell
			{ xMin = 97.0, zMin = 56.0, xMax = 125.0, zMax = 78.0 },
		},
		baseY = GROUND_BUFFER_Y,
		coconut = 5,
		banana = 3,
		mango = 4,
		bush = 10,
	},
}

local function sampleInRects(rng: any, rects: { Rect }): (number, number)
	local idx = if #rects == 1 then 1 else rng.int(1, #rects)
	local r = rects[idx]
	return rng.range(r.xMin, r.xMax), rng.range(r.zMin, r.zMax)
end

function ExpansionVegetation.build(parent: Folder, _expandedDenah: any): number
	local existing = parent:FindFirstChild("ExpansionVegetation")
	if existing then
		existing:Destroy()
	end

	local root = Instance.new("Folder")
	root.Name = "ExpansionVegetation"
	root.Parent = parent

	local rng = createRng(20400659)
	local placed: { PlacedPos } = {}
	local partCount = 0

	for _, spec in ipairs(ZONE_SPECS) do
		local zoneFolder = Instance.new("Folder")
		zoneFolder.Name = spec.name
		zoneFolder.Parent = root

		local function tryPlace(kind: string, index: number, radius: number, cost: number): boolean
			if partCount + cost > MAX_PARTS then
				return false
			end
			for _ = 1, 40 do
				local x, z = sampleInRects(rng, spec.rects)
				if not isBlocked(x, z, 0.8) and not isTooClose(placed, x, z, radius) then
					local yaw = rng.range(0, math.pi * 2)
					local added = 0
					if kind == "Coconut" then
						added = buildCoconutTree(
							zoneFolder,
							"Coconut_" .. tostring(index),
							x,
							z,
							spec.baseY,
							rng.range(6.8, 9.6),
							yaw,
							rng.range(0.06, 0.16)
						)
					elseif kind == "Banana" then
						added = buildBananaTree(
							zoneFolder,
							"Banana_" .. tostring(index),
							x,
							z,
							spec.baseY,
							rng.range(2.6, 3.8),
							yaw
						)
					elseif kind == "Mango" then
						added = buildMangoTree(
							zoneFolder,
							"Mango_" .. tostring(index),
							x,
							z,
							spec.baseY,
							rng.range(2.6, 3.8),
							rng.range(0.85, 1.15),
							yaw
						)
					else
						added = buildBush(
							zoneFolder,
							"Bush_" .. tostring(index),
							x,
							z,
							spec.baseY,
							rng.range(0.75, 1.18),
							yaw
						)
					end
					partCount += added
					table.insert(placed, { x = x, z = z, r = radius })
					return true
				end
			end
			return false
		end

		for i = 1, spec.coconut do
			tryPlace("Coconut", i, 2.3, 7)
		end
		for i = 1, spec.mango do
			tryPlace("Mango", i, 2.6, 5)
		end
		for i = 1, spec.banana do
			tryPlace("Banana", i, 1.8, 6)
		end
		for i = 1, spec.bush do
			tryPlace("Bush", i, 1.1, 2)
		end
	end

	root:SetAttribute("PartCount", partCount)
	return partCount
end

return ExpansionVegetation
