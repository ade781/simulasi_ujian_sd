--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local AssetIds = require(Shared:WaitForChild("AssetIds"))

local MapUtils = require(script.Parent.MapUtils)

local function applySignImage(
	part: BasePart,
	face: Enum.NormalId,
	assetId: string,
	bg: Color3?
): boolean
	if assetId == "" then
		return false
	end

	for _, child in ipairs(part:GetChildren()) do
		if child:IsA("SurfaceGui") and child.Face == face then
			child:Destroy()
		end
	end

	if bg ~= nil then
		part.Color = bg
	end

	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignImageGui_" .. face.Name
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 64
	gui.LightInfluence = 0.25
	gui.AlwaysOnTop = false
	gui.Parent = part

	local img = Instance.new("ImageLabel")
	img.Name = "SignImage"
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundTransparency = if bg ~= nil then 0 else 1
	if bg ~= nil then
		img.BackgroundColor3 = bg
	end
	img.BorderSizePixel = 0
	img.Image = assetId
	img.ScaleType = Enum.ScaleType.Fit
	img.Parent = gui

	return true
end

local HorizonBuilder = {}

local STUDS: number = Config.STUDS_PER_METER or 4.25
local ROAD_Y: number = Config.ROAD_ELEVATION_M or 0.40
local SKIRT_TOP_Y = -0.35 -- strictly below Y = 0.0 m courtyard and Y = -0.25 m sawah
local SKIRT_THICKNESS_M = 1.5
local CENTER_X_M = 20.0
local CENTER_Z_M = 10.0

local COLORS = table.freeze({
	SkirtGrass = Color3.fromRGB(98, 132, 74),
	NearHillOlive = Color3.fromRGB(108, 134, 112),
	NearHillOliveLight = Color3.fromRGB(118, 144, 118),
	FarRidgeMisty = Color3.fromRGB(132, 158, 158),
	FarRidgeMistyDeep = Color3.fromRGB(122, 148, 152),
	TreelineDeep = Color3.fromRGB(58, 98, 50),
	TreelineMid = Color3.fromRGB(74, 118, 58),
	TreelineLight = Color3.fromRGB(92, 134, 66),
	BambooOlive = Color3.fromRGB(102, 136, 72),
	CoconutTrunk = Color3.fromRGB(110, 88, 64),
	GateBamboo = Color3.fromRGB(146, 112, 68),
	GateWoodDark = Color3.fromRGB(108, 74, 44),
	GatePlinth = Color3.fromRGB(128, 130, 126),
	GateRoof = Color3.fromRGB(148, 78, 52),
	SignGreen = Color3.fromRGB(28, 108, 62),
	SignWhite = Color3.fromRGB(246, 250, 246),
})

local function makeDistantPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = cframe
	p.Anchored = true
	p.CanCollide = false
	p.CastShadow = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Material = material
	p.Parent = parent
	return p
end

local function makeDistantWedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Size = size
	w.CFrame = cframe
	w.Anchored = true
	w.CanCollide = false
	w.CastShadow = false
	w.CanQuery = false
	w.CanTouch = false
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Color = color
	w.Material = material
	w.Parent = parent
	return w
end

local function makeDistantEllipsoid(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material
): Part
	local p = makeDistantPart(parent, name, size, cframe, color, material, Enum.PartType.Block)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

-- 4 quadrants covering +/-400 m around map center (each 400 m = 1700 studs < 2048 max Part size).
local function buildExtendedGroundSkirt(parent: Folder): ()
	local folder = MapUtils.ensureFolder(parent, "GroundSkirt")
	local halfSpanM = 400.0
	local quadDefs = {
		{
			name = "Skirt_NW",
			x1 = CENTER_X_M - halfSpanM,
			z1 = CENTER_Z_M - halfSpanM,
			x2 = CENTER_X_M,
			z2 = CENTER_Z_M,
		},
		{
			name = "Skirt_NE",
			x1 = CENTER_X_M,
			z1 = CENTER_Z_M - halfSpanM,
			x2 = CENTER_X_M + halfSpanM,
			z2 = CENTER_Z_M,
		},
		{
			name = "Skirt_SW",
			x1 = CENTER_X_M - halfSpanM,
			z1 = CENTER_Z_M,
			x2 = CENTER_X_M,
			z2 = CENTER_Z_M + halfSpanM,
		},
		{
			name = "Skirt_SE",
			x1 = CENTER_X_M,
			z1 = CENTER_Z_M,
			x2 = CENTER_X_M + halfSpanM,
			z2 = CENTER_Z_M + halfSpanM,
		},
	}

	local baseY = SKIRT_TOP_Y - SKIRT_THICKNESS_M
	for _, q in ipairs(quadDefs) do
		local sx = (q.x2 - q.x1) * STUDS
		local sz = (q.z2 - q.z1) * STUDS
		local sy = SKIRT_THICKNESS_M * STUDS
		local cx = ((q.x1 + q.x2) * 0.5) * STUDS
		local cz = ((q.z1 + q.z2) * 0.5) * STUDS
		local cy = (baseY + SKIRT_THICKNESS_M * 0.5) * STUDS
		makeDistantPart(
			folder,
			q.name,
			Vector3.new(sx, sy, sz),
			CFrame.new(cx, cy, cz),
			COLORS.SkirtGrass,
			Enum.Material.Grass
		)
	end
end

-- Place a double-sloped low-poly hill/ridge tangent to the horizon ring.
local function placeRidgeSegment(
	parent: Instance,
	name: string,
	angleRad: number,
	radiusM: number,
	widthM: number,
	depthM: number,
	heightM: number,
	color: Color3,
	withRoundedCap: boolean
): ()
	local px = (CENTER_X_M + math.cos(angleRad) * radiusM) * STUDS
	local pz = (CENTER_Z_M + math.sin(angleRad) * radiusM) * STUDS
	local baseY = SKIRT_TOP_Y - 1.5
	local radialOut = Vector3.new(math.cos(angleRad), 0, math.sin(angleRad))
	local tangent = Vector3.new(-radialOut.Z, 0, radialOut.X)

	local halfW = widthM * 0.5
	local hStuds = heightM * STUDS
	local dStuds = depthM * STUDS
	local halfWStuds = halfW * STUDS
	local centerY = (baseY + heightM * 0.5) * STUDS

	-- Left slope rises along +tangent toward peak center
	local leftCenter = Vector3.new(px, centerY, pz) - tangent * (halfWStuds * 0.5)
	local leftCF = CFrame.fromMatrix(leftCenter, radialOut, Vector3.new(0, 1, 0), tangent)
	makeDistantWedge(
		parent,
		name .. "_L",
		Vector3.new(dStuds, hStuds, halfWStuds),
		leftCF,
		color,
		Enum.Material.SmoothPlastic
	)

	-- Right slope rises along -tangent toward peak center
	local rightCenter = Vector3.new(px, centerY, pz) + tangent * (halfWStuds * 0.5)
	local rightCF = CFrame.fromMatrix(rightCenter, -radialOut, Vector3.new(0, 1, 0), -tangent)
	makeDistantWedge(
		parent,
		name .. "_R",
		Vector3.new(dStuds, hStuds, halfWStuds),
		rightCF,
		color,
		Enum.Material.SmoothPlastic
	)

	if withRoundedCap then
		local capDiameterM = math.min(depthM * 0.72, heightM * 1.15)
		local capY = (baseY + heightM * 0.62) * STUDS
		makeDistantEllipsoid(
			parent,
			name .. "_Cap",
			Vector3.new(
				capDiameterM * 1.55 * STUDS,
				capDiameterM * 0.52 * STUDS,
				capDiameterM * 0.9 * STUDS
			),
			CFrame.fromMatrix(Vector3.new(px, capY, pz), tangent, Vector3.new(0, 1, 0), radialOut),
			color,
			Enum.Material.SmoothPlastic
		)
	end
end

-- 2-tier 360-degree silhouette of Perbukitan Kretek / Pegunungan Sewu-Parangtritis.
-- South-East and South-West sectors (+Z side) are slightly taller and denser.
local function buildHillRings(parent: Folder): ()
	local nearFolder = MapUtils.ensureFolder(parent, "HillsNearKretek")
	local farFolder = MapUtils.ensureFolder(parent, "HillsFarSewu")

	local nearCount = 14
	for i = 1, nearCount do
		local t = (i - 1) / nearCount
		local angle = t * math.pi * 2
		local southBias = math.max(0, math.sin(angle))
		local seSwBoost = southBias * (0.65 + 0.35 * math.abs(math.cos(angle * 2)))
		local wave = 0.5 + 0.5 * math.sin(i * 2.13 + 0.4)

		local radiusM = 204 + (1 - southBias) * 28 + wave * 20
		local heightM = 18 + wave * 12 + seSwBoost * 12 -- 18..42 m
		local widthM = 112 + wave * 28 + seSwBoost * 14
		local depthM = 58 + wave * 18
		local color = if i % 2 == 0 then COLORS.NearHillOlive else COLORS.NearHillOliveLight

		placeRidgeSegment(
			nearFolder,
			"NearHill_" .. tostring(i),
			angle,
			radiusM,
			widthM,
			depthM,
			heightM,
			color,
			true
		)
	end

	local farCount = 16
	for i = 1, farCount do
		local t = (i - 1) / farCount
		local angle = t * math.pi * 2 + (math.pi / farCount)
		local southBias = math.max(0, math.sin(angle))
		local seSwBoost = southBias * (0.7 + 0.3 * math.abs(math.sin(angle * 2)))
		local wave = 0.5 + 0.5 * math.cos(i * 1.87 + 0.9)

		local radiusM = 264 + (1 - southBias) * 44 + wave * 32 -- 260..340 m
		local heightM = 38 + wave * 20 + seSwBoost * 20 -- 38..78 m
		local widthM = 148 + wave * 34 + seSwBoost * 16
		local depthM = 74 + wave * 24
		local color = if i % 2 == 0 then COLORS.FarRidgeMisty else COLORS.FarRidgeMistyDeep

		placeRidgeSegment(
			farFolder,
			"FarRidge_" .. tostring(i),
			angle,
			radiusM,
			widthM,
			depthM,
			heightM,
			color,
			false
		)
	end
end

local function placeTreelineClump(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	variant: number
): ()
	local baseY = SKIRT_TOP_Y - 0.1
	local kind = variant % 4

	if kind == 0 then
		-- Tall Bantul coconut silhouette (trunk + wide frond crown)
		local trunkH = 12.5 + (variant % 3) * 1.6
		makeDistantPart(
			parent,
			name .. "_Trunk",
			Vector3.new(trunkH * STUDS, 0.72 * STUDS, 0.72 * STUDS),
			CFrame.new(xM * STUDS, (baseY + trunkH * 0.5) * STUDS, zM * STUDS)
				* CFrame.Angles(0, 0, math.pi / 2),
			COLORS.CoconutTrunk,
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
		makeDistantEllipsoid(
			parent,
			name .. "_Crown",
			Vector3.new(9.0 * STUDS, 5.2 * STUDS, 9.0 * STUDS),
			CFrame.new(xM * STUDS, (baseY + trunkH) * STUDS, zM * STUDS),
			COLORS.TreelineMid,
			Enum.Material.Grass
		)
	else
		-- Layered low-poly tree/bamboo clump hiding the terrain slab edge
		local lowerD = 12.5 + (variant % 3) * 2.2
		local upperD = 9.0 + (variant % 2) * 2.4
		local lowerColor = if kind == 1
			then COLORS.TreelineDeep
			elseif kind == 2 then COLORS.BambooOlive
			else COLORS.TreelineMid
		local upperColor = if kind == 2 then COLORS.TreelineLight else COLORS.TreelineMid
		local offsetX = if variant % 2 == 0 then 2.4 else -2.4
		local offsetZ = if variant % 3 == 0 then 1.8 else -1.8

		makeDistantEllipsoid(
			parent,
			name .. "_Base",
			Vector3.new(lowerD * STUDS, (lowerD * 0.68) * STUDS, lowerD * STUDS),
			CFrame.new(xM * STUDS, (baseY + lowerD * 0.24) * STUDS, zM * STUDS),
			lowerColor,
			Enum.Material.Grass
		)
		makeDistantEllipsoid(
			parent,
			name .. "_Top",
			Vector3.new(upperD * STUDS, (upperD * 0.78) * STUDS, upperD * STUDS),
			CFrame.new(
				(xM + offsetX) * STUDS,
				(baseY + lowerD * 0.56) * STUDS,
				(zM + offsetZ) * STUDS
			),
			upperColor,
			Enum.Material.Grass
		)
	end
end

-- Stylized treeline perimeter hiding the outer map slab edges on all 4 sides.
local function buildTreelinePerimeter(parent: Folder): ()
	local folder = MapUtils.ensureFolder(parent, "TreelinePerimeter")
	local idx = 0

	-- West outer sawah edge (x ~= -44..-52 m)
	for i = 0, 8 do
		idx += 1
		local z = -56 + i * 15.0
		local x = -47.0 - (i % 3) * 2.2
		placeTreelineClump(folder, "WestTree_" .. tostring(idx), x, z, idx)
	end

	-- North outer edge (z ~= -66..-78 m), leaving opening for jalan_depan (x ~= 0.57..5.14)
	local northXs = { -42, -28, -14, -6, 12, 27, 44, 62, 82 }
	for i, x in ipairs(northXs) do
		idx += 1
		local z = -70.0 - (i % 3) * 3.5
		placeTreelineClump(folder, "NorthTree_" .. tostring(idx), x, z, idx)
	end

	-- South outer edge (strictly south of Jl. Samas Kretek Z = 95.5..102.5 m and Gate_South Z = 108.0 m)
	local southPoints = {
		{ x = -40, z = 113 },
		{ x = -26, z = 116 },
		{ x = -12, z = 113 },
		{ x = 14, z = 114 },
		{ x = 31, z = 116 },
		{ x = 49, z = 113 },
		{ x = 67, z = 115 },
		{ x = 85, z = 114 },
		{ x = 104, z = 116 },
		{ x = 124, z = 114 },
		{ x = 140, z = 116 },
	}
	for _, pt in ipairs(southPoints) do
		idx += 1
		placeTreelineClump(folder, "SouthTree_" .. tostring(idx), pt.x, pt.z, idx)
	end

	-- East outer edge (strictly east of toko_putra_cell X <= 122.0 m and Jl. Samas Kretek X <= 132.0 m), opening at pertigaan (z ~= 36..41)
	local eastZs = { -58, -42, -26, -10, 6, 22, 52, 68, 84 }
	for i, z in ipairs(eastZs) do
		idx += 1
		local x = 142.0 + (i % 3) * 2.8
		placeTreelineClump(folder, "EastTree_" .. tostring(idx), x, z, idx)
	end
end

local function attachGateSignGui(board: Part, face: Enum.NormalId): ()
	if
		applySignImage(
			board,
			face,
			AssetIds.BannersDanPapan.papan_batas_dusun,
			Color3.fromRGB(101, 46, 20)
		)
	then
		return
	end

	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 32
	gui.AlwaysOnTop = false
	gui.Parent = board

	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(0.96, 0.88)
	frame.Position = UDim2.fromScale(0.02, 0.06)
	frame.BackgroundColor3 = COLORS.SignGreen
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local stroke = Instance.new("UIStroke")
	stroke.Color = COLORS.SignWhite
	stroke.Thickness = 4
	stroke.Parent = frame

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.94, 0.84)
	label.Position = UDim2.fromScale(0.03, 0.08)
	label.BackgroundTransparency = 1
	label.Text = "BATAS DUSUN CIMPON\nTerima Kasih • Hati-Hati di Jalan"
	label.TextColor3 = COLORS.SignWhite
	label.TextScaled = true
	label.TextWrapped = true
	label.Font = Enum.Font.GothamBold
	label.Parent = frame
end

-- Build a rustic bamboo/wood village arch with crisp signboard and invisible soft barrier behind it.
-- `inwardDir` points back toward the school/village so the sign front faces approaching players.
local function buildVillageGate(
	parent: Folder,
	name: string,
	centerXM: number,
	centerZM: number,
	inwardDir: Vector3,
	spanM: number
): ()
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local pos = Vector3.new(centerXM * STUDS, ROAD_Y * STUDS, centerZM * STUDS)
	local gateCF = CFrame.lookAt(pos, pos + inwardDir.Unit)
	local halfSpan = spanM * 0.5
	local postH = 4.6

	-- Left & right footings + bamboo posts + diagonal braces
	for _, side in ipairs({ -1, 1 }) do
		local sideTag = if side < 0 then "L" else "R"
		local xOff = side * halfSpan * STUDS

		MapUtils.makePart(
			model,
			"Plinth_" .. sideTag,
			Vector3.new(0.54 * STUDS, 0.52 * STUDS, 0.54 * STUDS),
			gateCF * CFrame.new(xOff, 0.22 * STUDS, 0),
			COLORS.GatePlinth,
			Enum.Material.Concrete,
			true
		)
		MapUtils.makePart(
			model,
			"Post_" .. sideTag,
			Vector3.new(postH * STUDS, 0.24 * STUDS, 0.24 * STUDS),
			gateCF * CFrame.new(xOff, (postH * 0.5) * STUDS, 0) * CFrame.Angles(0, 0, math.pi / 2),
			COLORS.GateBamboo,
			Enum.Material.Wood,
			true
		).Shape =
			Enum.PartType.Cylinder

		local brace = MapUtils.makePart(
			model,
			"Brace_" .. sideTag,
			Vector3.new(0.14 * STUDS, 1.35 * STUDS, 0.14 * STUDS),
			gateCF
				* CFrame.new(xOff - side * 0.45 * STUDS, 3.12 * STUDS, 0)
				* CFrame.Angles(0, 0, side * math.rad(42)),
			COLORS.GateWoodDark,
			Enum.Material.Wood,
			false
		)
		brace.CastShadow = false
	end

	-- Crossbeams + simple peaked wood/terracotta awning cap
	local beamW = (spanM + 0.9) * STUDS
	MapUtils.makePart(
		model,
		"MainCrossbeam",
		Vector3.new(beamW, 0.22 * STUDS, 0.26 * STUDS),
		gateCF * CFrame.new(0, 3.56 * STUDS, 0),
		COLORS.GateWoodDark,
		Enum.Material.Wood,
		false
	)
	MapUtils.makePart(
		model,
		"TopBeam",
		Vector3.new(beamW * 1.04, 0.18 * STUDS, 0.24 * STUDS),
		gateCF * CFrame.new(0, 4.62 * STUDS, 0),
		COLORS.GateBamboo,
		Enum.Material.Wood,
		false
	)

	local capSlopeLen = 0.98 * STUDS
	local capTilt = math.rad(22)
	MapUtils.makePart(
		model,
		"RoofFront",
		Vector3.new(beamW * 1.08, 0.12 * STUDS, capSlopeLen),
		gateCF * CFrame.new(0, 4.86 * STUDS, -0.40 * STUDS) * CFrame.Angles(-capTilt, 0, 0),
		COLORS.GateRoof,
		SchoolPalette.Materials.Roof,
		false
	)
	MapUtils.makePart(
		model,
		"RoofBack",
		Vector3.new(beamW * 1.08, 0.12 * STUDS, capSlopeLen),
		gateCF * CFrame.new(0, 4.86 * STUDS, 0.40 * STUDS) * CFrame.Angles(capTilt, 0, 0),
		COLORS.GateRoof,
		SchoolPalette.Materials.Roof,
		false
	)

	-- Double-sided signboard centered cleanly between lower and upper beams
	local signBoard = MapUtils.makePart(
		model,
		"VillageSign",
		Vector3.new(4.2 * STUDS, 0.86 * STUDS, 0.16 * STUDS),
		gateCF * CFrame.new(0, 4.09 * STUDS, 0),
		COLORS.SignGreen,
		Enum.Material.SmoothPlastic,
		false
	)
	attachGateSignGui(signBoard, Enum.NormalId.Front)
	attachGateSignGui(signBoard, Enum.NormalId.Back)

	-- Invisible soft barrier directly behind the arch (+Z in gateCF space)
	local barrier = MapUtils.makePart(
		model,
		"SoftBoundaryBarrier",
		Vector3.new(16.0 * STUDS, 5.5 * STUDS, 0.65 * STUDS),
		gateCF * CFrame.new(0, 2.75 * STUDS, 1.2 * STUDS),
		Color3.fromRGB(255, 255, 255),
		Enum.Material.SmoothPlastic,
		true,
		1
	)
	barrier.CastShadow = false
end

local function buildRoadEndGates(parent: Folder, denah: any): ()
	local folder = MapUtils.ensureFolder(parent, "RoadEndGates")
	local jalan = MapUtils.getZoneById(denah, "jalan_depan")
	local roadCenterX = if jalan then (jalan.meters.x_min + jalan.meters.x_max) * 0.5 else 2.855

	-- North road end (jalan_depan north end, sign faces South / +Z)
	buildVillageGate(folder, "Gate_North", roadCenterX, -72.0, Vector3.new(0, 0, 1), 5.6)

	-- South road end (south of Jl. Samas Kretek Z = 95.5..102.5 m, sign faces North / -Z)
	buildVillageGate(folder, "Gate_South", roadCenterX, 108.0, Vector3.new(0, 0, -1), 5.6)

	-- East road end (pertigaan_cimpon_selatan east end, sign faces West / -X)
	buildVillageGate(folder, "Gate_East", 92.0, 38.5, Vector3.new(-1, 0, 0), 6.0)
end

function HorizonBuilder.build(parent: Folder, denah: any): ()
	buildExtendedGroundSkirt(parent)
	buildHillRings(parent)
	buildTreelinePerimeter(parent)
	buildRoadEndGates(parent, denah)
end

return HorizonBuilder
