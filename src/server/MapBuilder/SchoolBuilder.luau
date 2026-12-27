--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local STUDS = Config.STUDS_PER_METER
local DEFAULT_ELEV = Config.FLOOR_ELEVATION_M
local DEFAULT_STEPS = Config.STEP_COUNT_DEFAULT

local WALL_T = 0.18
local HALF_WALL_T = WALL_T / 2
local BASEBOARD_H = 0.36
local BASEBOARD_OUT = 0.025
local SLAB_H = 0.08
local DOOR_W = 1.10
local DOOR_H = 2.15
local TERRACE_DEPTH_M = 1.20
local MUSHOLA_EAST_VERANDA_M = 1.30
local MUSHOLA_SOUTH_VERANDA_M = 0.45
local MUSHOLA_CANOPY_EAST_X = -0.35
local LIBRARY_PORCH_M = 1.40

local PLAQUE_TEXT: { [string]: string } = {
	ruang_alat_olahraga = "R. ALAT OLAHRAGA",
	kelas_3 = "KELAS 3",
	kelas_4 = "KELAS 4",
	kelas_5 = "KELAS 5",
	ruang_guru = "R. GURU / R. TAMU",
	kelas_6 = "KELAS 6",
	kelas_2 = "KELAS 2",
	kelas_1 = "KELAS 1",
}

local SchoolBuilder = {}

local function getZone(denah: any, id: string): MapUtils.ZoneDef
	local z = MapUtils.getZoneById(denah, id)
	assert(z ~= nil, "Missing zone in denah: " .. id)
	return z
end

local function makeZoneModel(parent: Instance, zone: MapUtils.ZoneDef): Model
	local model = Instance.new("Model")
	model.Name = zone.id
	model:SetAttribute("ZoneId", zone.id)
	model:SetAttribute("Category", zone.category)
	model:SetAttribute("FloorElevationM", zone.floor_elevation_m or 0)
	if zone.grade ~= nil then
		model:SetAttribute("Grade", zone.grade)
	end
	model.Parent = parent
	return model
end

-- Create a triangular WedgePart oriented with its high face pointing along `flatDir`
local function makeWedgeM(
	parent: Instance,
	name: string,
	centerX: number,
	centerZ: number,
	baseY: number,
	widthM: number,
	depthM: number,
	heightM: number,
	flatDir: Vector3,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): WedgePart
	local dir = Vector3.new(flatDir.X, 0, flatDir.Z).Unit
	local right = Vector3.new(dir.Z, 0, -dir.X)
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Anchored = true
	w.CanCollide = if canCollide == nil then false else canCollide
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Color = color
	w.Material = material
	w.Size = Vector3.new(widthM * STUDS, heightM * STUDS, depthM * STUDS)
	w.CFrame = CFrame.fromMatrix(
		Vector3.new(centerX * STUDS, (baseY + heightM / 2) * STUDS, centerZ * STUDS),
		right,
		Vector3.new(0, 1, 0),
		dir
	)
	w.Parent = parent
	return w
end

-- Create a cylinder Part positioned in meter coordinates
local function makeCylinderM(
	parent: Instance,
	name: string,
	posM: Vector3,
	lengthM: number,
	diameterM: number,
	rotAngles: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
): Part
	local p = MapUtils.makePart(
		parent,
		name,
		Vector3.new(lengthM * STUDS, diameterM * STUDS, diameterM * STUDS),
		CFrame.new(posM.X * STUDS, posM.Y * STUDS, posM.Z * STUDS) * rotAngles,
		color,
		material,
		canCollide
	)
	p.Shape = Enum.PartType.Cylinder
	return p
end

-- Concrete stairs with sloped side cheeks (matching June 2026 Sayap Barat photo 000858)
local function makeStairsWithCheeks(
	parent: Instance,
	name: string,
	bottomCenterM: Vector3,
	widthM: number,
	runDepthM: number,
	riseHeightM: number,
	steps: number,
	direction: Vector3
): Model
	local stairModel = MapUtils.makeStairs(
		parent,
		name,
		bottomCenterM,
		widthM,
		runDepthM,
		riseHeightM,
		steps,
		direction
	)

	local flatDir = Vector3.new(direction.X, 0, direction.Z).Unit
	local right = Vector3.new(flatDir.Z, 0, -flatDir.X)
	local cheekT = 0.12
	local baseH = 0.10
	local slopeH = math.max(0.08, riseHeightM - 0.02)
	local midM = bottomCenterM + flatDir * (runDepthM / 2)

	for _, side in ipairs({ -1, 1 }) do
		local sideTag = if side < 0 then "L" else "R"
		local cheekCenter = midM + right * (side * (widthM / 2 + cheekT / 2))
		-- Low flat curb at base of cheek
		local baseCF = CFrame.fromMatrix(
			Vector3.new(
				cheekCenter.X * STUDS,
				(bottomCenterM.Y + baseH / 2) * STUDS,
				cheekCenter.Z * STUDS
			),
			right,
			Vector3.new(0, 1, 0),
			flatDir
		)
		MapUtils.makePart(
			stairModel,
			"CheekBase_" .. sideTag,
			Vector3.new(cheekT * STUDS, baseH * STUDS, runDepthM * STUDS),
			baseCF,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Stair,
			true
		)
		-- Angled cheek wedge rising along the stairs
		makeWedgeM(
			stairModel,
			"CheekSlope_" .. sideTag,
			cheekCenter.X,
			cheekCenter.Z,
			bottomCenterM.Y + baseH,
			cheekT,
			runDepthM,
			slopeH,
			flatDir,
			SchoolPalette.Exterior.StairConcreteRiser,
			SchoolPalette.Materials.Stair,
			true
		)
	end

	return stairModel
end

-- Close both ends of a gable roof with triangular wall wedges
local function addGableEnds(
	parent: Instance,
	namePrefix: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	eaveY: number,
	pitchHeightM: number,
	ridgeAlongZ: boolean,
	color: Color3,
	material: Enum.Material,
	eastColorOverride: Color3?
)
	local t = WALL_T
	local cx = (x1 + x2) / 2
	local cz = (z1 + z2) / 2
	if ridgeAlongZ then
		local halfSpan = (x2 - x1) / 2
		for _, side in ipairs({
			{ tag = "North", z = z1 + t / 2 },
			{ tag = "South", z = z2 - t / 2 },
		}) do
			makeWedgeM(
				parent,
				namePrefix .. "_" .. side.tag .. "W",
				cx - halfSpan / 2,
				side.z,
				eaveY,
				t,
				halfSpan,
				pitchHeightM,
				Vector3.new(1, 0, 0),
				color,
				material
			)
			makeWedgeM(
				parent,
				namePrefix .. "_" .. side.tag .. "E",
				cx + halfSpan / 2,
				side.z,
				eaveY,
				t,
				halfSpan,
				pitchHeightM,
				Vector3.new(-1, 0, 0),
				color,
				material
			)
		end
	else
		local halfSpan = (z2 - z1) / 2
		for _, side in ipairs({
			{ tag = "West", x = x1 + t / 2, col = color },
			{ tag = "East", x = x2 - t / 2, col = eastColorOverride or color },
		}) do
			makeWedgeM(
				parent,
				namePrefix .. "_" .. side.tag .. "N",
				side.x,
				cz - halfSpan / 2,
				eaveY,
				t,
				halfSpan,
				pitchHeightM,
				Vector3.new(0, 0, 1),
				side.col,
				material
			)
			makeWedgeM(
				parent,
				namePrefix .. "_" .. side.tag .. "S",
				side.x,
				cz + halfSpan / 2,
				eaveY,
				t,
				halfSpan,
				pitchHeightM,
				Vector3.new(0, 0, -1),
				side.col,
				material
			)
		end
	end
end

-- Two-tone wall running along Z (constant X center = wallX)
-- `extPositiveX`: true if exterior faces +X (East), false if exterior faces -X (West)
local function makeWallAlongZ(
	parent: Instance,
	name: string,
	wallX: number,
	z1: number,
	z2: number,
	baseY: number,
	heightM: number,
	extPositiveX: boolean,
	extColor: Color3,
	intColor: Color3,
	withBaseboard: boolean?
)
	if z2 - z1 < 0.04 or heightM < 0.04 then
		return
	end
	local mat = SchoolPalette.Materials.Wall
	local extX1, extX2, intX1, intX2
	if extPositiveX then
		extX1, extX2 = wallX, wallX + HALF_WALL_T
		intX1, intX2 = wallX - HALF_WALL_T, wallX
	else
		extX1, extX2 = wallX - HALF_WALL_T, wallX
		intX1, intX2 = wallX, wallX + HALF_WALL_T
	end
	MapUtils.makeBoxM(
		parent,
		name .. "_Ext",
		extX1,
		z1,
		extX2,
		z2,
		baseY,
		heightM,
		extColor,
		mat,
		true
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_Int",
		intX1,
		z1,
		intX2,
		z2,
		baseY,
		heightM,
		intColor,
		mat,
		true
	)

	if withBaseboard and heightM > BASEBOARD_H + 0.1 then
		local bx1 = if extPositiveX then extX2 else extX1 - BASEBOARD_OUT
		local bx2 = if extPositiveX then extX2 + BASEBOARD_OUT else extX1
		MapUtils.makeBoxM(
			parent,
			name .. "_Base",
			bx1,
			z1,
			bx2,
			z2,
			baseY,
			BASEBOARD_H,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			false
		)
	end
end

-- Two-tone wall running along X (constant Z center = wallZ)
-- `extPositiveZ`: true if exterior faces +Z (South), false if exterior faces -Z (North)
local function makeWallAlongX(
	parent: Instance,
	name: string,
	wallZ: number,
	x1: number,
	x2: number,
	baseY: number,
	heightM: number,
	extPositiveZ: boolean,
	extColor: Color3,
	intColor: Color3,
	withBaseboard: boolean?
)
	if x2 - x1 < 0.04 or heightM < 0.04 then
		return
	end
	local mat = SchoolPalette.Materials.Wall
	local extZ1, extZ2, intZ1, intZ2
	if extPositiveZ then
		extZ1, extZ2 = wallZ, wallZ + HALF_WALL_T
		intZ1, intZ2 = wallZ - HALF_WALL_T, wallZ
	else
		extZ1, extZ2 = wallZ - HALF_WALL_T, wallZ
		intZ1, intZ2 = wallZ, wallZ + HALF_WALL_T
	end
	MapUtils.makeBoxM(
		parent,
		name .. "_Ext",
		x1,
		extZ1,
		x2,
		extZ2,
		baseY,
		heightM,
		extColor,
		mat,
		true
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_Int",
		x1,
		intZ1,
		x2,
		intZ2,
		baseY,
		heightM,
		intColor,
		mat,
		true
	)

	if withBaseboard and heightM > BASEBOARD_H + 0.1 then
		local bz1 = if extPositiveZ then extZ2 else extZ1 - BASEBOARD_OUT
		local bz2 = if extPositiveZ then extZ2 + BASEBOARD_OUT else extZ1
		MapUtils.makeBoxM(
			parent,
			name .. "_Base",
			x1,
			bz1,
			x2,
			bz2,
			baseY,
			BASEBOARD_H,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			false
		)
	end
end

-- Wall along Z with optional doorway and optional window openings
local function makeWallAlongZWithOpenings(
	parent: Instance,
	name: string,
	wallX: number,
	z1: number,
	z2: number,
	baseY: number,
	heightM: number,
	extPositiveX: boolean,
	extColor: Color3,
	intColor: Color3,
	doorCenterZ: number?,
	doorWidthM: number?,
	windows: {
		{
			centerZ: number,
			widthM: number,
			sillM: number,
			heightM: number,
		}
	}
)
	type Opening = { a: number, b: number, kind: string, sill: number, h: number }
	local openings: { Opening } = {}
	if doorCenterZ ~= nil then
		local dw = doorWidthM or DOOR_W
		table.insert(openings, {
			a = doorCenterZ - dw / 2,
			b = doorCenterZ + dw / 2,
			kind = "door",
			sill = 0,
			h = DOOR_H,
		})
	end
	for _, w in ipairs(windows) do
		table.insert(openings, {
			a = w.centerZ - w.widthM / 2,
			b = w.centerZ + w.widthM / 2,
			kind = "window",
			sill = w.sillM,
			h = w.heightM,
		})
	end
	table.sort(openings, function(o1, o2)
		return o1.a < o2.a
	end)

	local cursor = z1
	local idx = 0
	for _, op in ipairs(openings) do
		idx += 1
		local oa = math.max(z1, op.a)
		local ob = math.min(z2, op.b)
		if oa - cursor > 0.05 then
			makeWallAlongZ(
				parent,
				name .. "_Seg" .. tostring(idx),
				wallX,
				cursor,
				oa,
				baseY,
				heightM,
				extPositiveX,
				extColor,
				intColor,
				true
			)
		end
		if op.kind == "door" then
			local lintelY = baseY + op.h
			if baseY + heightM - lintelY > 0.05 then
				makeWallAlongZ(
					parent,
					name .. "_DoorLintel" .. tostring(idx),
					wallX,
					oa,
					ob,
					lintelY,
					baseY + heightM - lintelY,
					extPositiveX,
					extColor,
					intColor,
					false
				)
			end
			local frameT = 0.07
			local frameD = WALL_T + 0.06
			MapUtils.makeBoxM(
				parent,
				name .. "_DoorFrameL" .. tostring(idx),
				wallX - frameD / 2,
				oa,
				wallX + frameD / 2,
				oa + frameT,
				baseY,
				op.h,
				SchoolPalette.Exterior.WoodFrame,
				SchoolPalette.Materials.Wood,
				false
			)
			MapUtils.makeBoxM(
				parent,
				name .. "_DoorFrameR" .. tostring(idx),
				wallX - frameD / 2,
				ob - frameT,
				wallX + frameD / 2,
				ob,
				baseY,
				op.h,
				SchoolPalette.Exterior.WoodFrame,
				SchoolPalette.Materials.Wood,
				false
			)
			MapUtils.makeBoxM(
				parent,
				name .. "_DoorFrameT" .. tostring(idx),
				wallX - frameD / 2,
				oa,
				wallX + frameD / 2,
				ob,
				baseY + op.h - frameT,
				frameT,
				SchoolPalette.Exterior.WoodFrame,
				SchoolPalette.Materials.Wood,
				false
			)
		elseif op.kind == "window" then
			if op.sill > 0.05 then
				makeWallAlongZ(
					parent,
					name .. "_WinSill" .. tostring(idx),
					wallX,
					oa,
					ob,
					baseY,
					op.sill,
					extPositiveX,
					extColor,
					intColor,
					true
				)
			end
			local topY = baseY + op.sill + op.h
			if baseY + heightM - topY > 0.05 then
				makeWallAlongZ(
					parent,
					name .. "_WinHead" .. tostring(idx),
					wallX,
					oa,
					ob,
					topY,
					baseY + heightM - topY,
					extPositiveX,
					extColor,
					intColor,
					false
				)
			end
			local winCenterZ = (oa + ob) / 2
			local winCenterY = baseY + op.sill + op.h / 2
			local winCF = CFrame.new(wallX * STUDS, winCenterY * STUDS, winCenterZ * STUDS)
				* CFrame.Angles(0, math.rad(90), 0)
			MapUtils.makeWindow(parent, name .. "_Win" .. tostring(idx), winCF, ob - oa, op.h)
		end
		cursor = ob
	end

	if z2 - cursor > 0.05 then
		makeWallAlongZ(
			parent,
			name .. "_End",
			wallX,
			cursor,
			z2,
			baseY,
			heightM,
			extPositiveX,
			extColor,
			intColor,
			true
		)
	end
end

-- Wall along X with optional doorway and optional windows
local function makeWallAlongXWithOpenings(
	parent: Instance,
	name: string,
	wallZ: number,
	x1: number,
	x2: number,
	baseY: number,
	heightM: number,
	extPositiveZ: boolean,
	extColor: Color3,
	intColor: Color3,
	doorCenterX: number?,
	doorWidthM: number?,
	windows: {
		{
			centerX: number,
			widthM: number,
			sillM: number,
			heightM: number,
		}
	}
)
	type Opening = { a: number, b: number, kind: string, sill: number, h: number }
	local openings: { Opening } = {}
	if doorCenterX ~= nil then
		local dw = doorWidthM or DOOR_W
		table.insert(openings, {
			a = doorCenterX - dw / 2,
			b = doorCenterX + dw / 2,
			kind = "door",
			sill = 0,
			h = DOOR_H,
		})
	end
	for _, w in ipairs(windows) do
		table.insert(openings, {
			a = w.centerX - w.widthM / 2,
			b = w.centerX + w.widthM / 2,
			kind = "window",
			sill = w.sillM,
			h = w.heightM,
		})
	end
	table.sort(openings, function(o1, o2)
		return o1.a < o2.a
	end)

	local cursor = x1
	local idx = 0
	for _, op in ipairs(openings) do
		idx += 1
		local oa = math.max(x1, op.a)
		local ob = math.min(x2, op.b)
		if oa - cursor > 0.05 then
			makeWallAlongX(
				parent,
				name .. "_Seg" .. tostring(idx),
				wallZ,
				cursor,
				oa,
				baseY,
				heightM,
				extPositiveZ,
				extColor,
				intColor,
				true
			)
		end
		if op.kind == "door" then
			local lintelY = baseY + op.h
			if baseY + heightM - lintelY > 0.05 then
				makeWallAlongX(
					parent,
					name .. "_DoorLintel" .. tostring(idx),
					wallZ,
					oa,
					ob,
					lintelY,
					baseY + heightM - lintelY,
					extPositiveZ,
					extColor,
					intColor,
					false
				)
			end
			local frameT = 0.07
			local frameD = WALL_T + 0.06
			MapUtils.makeBoxM(
				parent,
				name .. "_DoorFrameL" .. tostring(idx),
				oa,
				wallZ - frameD / 2,
				oa + frameT,
				wallZ + frameD / 2,
				baseY,
				op.h,
				SchoolPalette.Exterior.WoodFrame,
				SchoolPalette.Materials.Wood,
				false
			)
			MapUtils.makeBoxM(
				parent,
				name .. "_DoorFrameR" .. tostring(idx),
				ob - frameT,
				wallZ - frameD / 2,
				ob,
				wallZ + frameD / 2,
				baseY,
				op.h,
				SchoolPalette.Exterior.WoodFrame,
				SchoolPalette.Materials.Wood,
				false
			)
			MapUtils.makeBoxM(
				parent,
				name .. "_DoorFrameT" .. tostring(idx),
				oa,
				wallZ - frameD / 2,
				ob,
				wallZ + frameD / 2,
				baseY + op.h - frameT,
				frameT,
				SchoolPalette.Exterior.WoodFrame,
				SchoolPalette.Materials.Wood,
				false
			)
		elseif op.kind == "window" then
			if op.sill > 0.05 then
				makeWallAlongX(
					parent,
					name .. "_WinSill" .. tostring(idx),
					wallZ,
					oa,
					ob,
					baseY,
					op.sill,
					extPositiveZ,
					extColor,
					intColor,
					true
				)
			end
			local topY = baseY + op.sill + op.h
			if baseY + heightM - topY > 0.05 then
				makeWallAlongX(
					parent,
					name .. "_WinHead" .. tostring(idx),
					wallZ,
					oa,
					ob,
					topY,
					baseY + heightM - topY,
					extPositiveZ,
					extColor,
					intColor,
					false
				)
			end
			local winCenterX = (oa + ob) / 2
			local winCenterY = baseY + op.sill + op.h / 2
			local winCF = CFrame.new(winCenterX * STUDS, winCenterY * STUDS, wallZ * STUDS)
			MapUtils.makeWindow(parent, name .. "_Win" .. tostring(idx), winCF, ob - oa, op.h)
		end
		cursor = ob
	end

	if x2 - cursor > 0.05 then
		makeWallAlongX(
			parent,
			name .. "_End",
			wallZ,
			cursor,
			x2,
			baseY,
			heightM,
			extPositiveZ,
			extColor,
			intColor,
			true
		)
	end
end

-- Swung-open wood door leaf placed inside doorway so players walk straight in
local function makeOpenDoorLeaf(
	parent: Instance,
	name: string,
	hingePosM: Vector3,
	widthM: number,
	heightM: number,
	yawDeg: number
)
	local leafT = 0.06
	local hingeCF = CFrame.new(
		hingePosM.X * STUDS,
		(hingePosM.Y + heightM / 2) * STUDS,
		hingePosM.Z * STUDS
	) * CFrame.Angles(0, math.rad(yawDeg), 0)
	MapUtils.makePart(
		parent,
		name,
		Vector3.new(leafT * STUDS, (heightM - 0.04) * STUDS, (widthM - 0.06) * STUDS),
		hingeCF * CFrame.new(0, 0, (widthM / 2) * STUDS),
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.Wood,
		false
	)
end

-- June 2026 vivid lime terrace column with black base collar and vertical decorative batik panel strip (photo 000858)
local function makeTerracePillar(
	parent: Instance,
	name: string,
	cxM: number,
	czM: number,
	baseYM: number,
	heightM: number,
	bodyColor: Color3?,
	withBatikPanel: boolean?
)
	local colSize = 0.28
	local half = colSize / 2
	local mainColor = bodyColor or SchoolPalette.Exterior.VividLimeWall
	MapUtils.makeBoxM(
		parent,
		name,
		cxM - half,
		czM - half,
		cxM + half,
		czM + half,
		baseYM,
		heightM,
		mainColor,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Black base collar
	local baseHalf = 0.165
	MapUtils.makeBoxM(
		parent,
		name .. "_Collar",
		cxM - baseHalf,
		czM - baseHalf,
		cxM + baseHalf,
		czM + baseHalf,
		baseYM,
		0.26,
		SchoolPalette.Exterior.FenceBlackTrim,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- Subtle top neck collar
	if heightM > 1.6 then
		MapUtils.makeBoxM(
			parent,
			name .. "_Cap",
			cxM - 0.16,
			czM - 0.16,
			cxM + 0.16,
			czM + 0.16,
			baseYM + heightM - 0.10,
			0.10,
			SchoolPalette.Exterior.VividLimeShade,
			SchoolPalette.Materials.Wall,
			false
		)
	end

	-- Vertical decorative batik mid-panel strip on pillar faces (strict offset layering, zero Z-fighting)
	local showBatik = if withBatikPanel == nil then true else withBatikPanel
	if showBatik and heightM > 1.8 then
		local panelBot = baseYM + 0.44
		local panelTop = baseYM + heightM - 0.34
		local panelH = panelTop - panelBot
		if panelH > 0.60 then
			-- Charcoal outer frame strip
			local frameOut = half + 0.008
			local frameHalfW = 0.075
			MapUtils.makeBoxM(
				parent,
				name .. "_BatikFrameEW",
				cxM - frameOut,
				czM - frameHalfW,
				cxM + frameOut,
				czM + frameHalfW,
				panelBot,
				panelH,
				SchoolPalette.Exterior.BatikCharcoal,
				SchoolPalette.Materials.Wall,
				false
			)
			MapUtils.makeBoxM(
				parent,
				name .. "_BatikFrameNS",
				cxM - frameHalfW,
				czM - frameOut,
				cxM + frameHalfW,
				czM + frameOut,
				panelBot,
				panelH,
				SchoolPalette.Exterior.BatikCharcoal,
				SchoolPalette.Materials.Wall,
				false
			)

			-- Cream inner batik backing strip
			local creamOut = half + 0.014
			local creamHalfW = 0.056
			MapUtils.makeBoxM(
				parent,
				name .. "_BatikCreamEW",
				cxM - creamOut,
				czM - creamHalfW,
				cxM + creamOut,
				czM + creamHalfW,
				panelBot + 0.04,
				panelH - 0.08,
				SchoolPalette.Exterior.BatikCream,
				SchoolPalette.Materials.Wall,
				false
			)
			MapUtils.makeBoxM(
				parent,
				name .. "_BatikCreamNS",
				cxM - creamHalfW,
				czM - creamOut,
				cxM + creamHalfW,
				czM + creamOut,
				panelBot + 0.04,
				panelH - 0.08,
				SchoolPalette.Exterior.BatikCream,
				SchoolPalette.Materials.Wall,
				false
			)

			-- Repeating patterned batik motif accents along vertical strip
			local motifOut = half + 0.019
			local motifHalfW = 0.042
			local motifColors = {
				SchoolPalette.Exterior.BatikCharcoal,
				SchoolPalette.Exterior.BatikPink,
				SchoolPalette.Exterior.BatikBlue,
			}
			local motifCount = math.max(4, math.floor(panelH / 0.34))
			local stepH = (panelH - 0.16) / motifCount
			for m = 1, motifCount do
				local my = panelBot + 0.08 + (m - 0.5) * stepH
				local mCol = motifColors[((m - 1) % #motifColors) + 1]
				MapUtils.makeBoxM(
					parent,
					name .. "_BatikMotifEW_" .. tostring(m),
					cxM - motifOut,
					czM - motifHalfW,
					cxM + motifOut,
					czM + motifHalfW,
					my - 0.055,
					0.11,
					mCol,
					SchoolPalette.Materials.Wall,
					false
				)
				MapUtils.makeBoxM(
					parent,
					name .. "_BatikMotifNS_" .. tostring(m),
					cxM - motifHalfW,
					czM - motifOut,
					cxM + motifHalfW,
					czM + motifOut,
					my - 0.055,
					0.11,
					mCol,
					SchoolPalette.Materials.Wall,
					false
				)
			end
		end
	end
end

-- Interior eternit ceiling slab with wooden batten grid lines
local function makeCeilingWithGrid(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	ceilingYM: number
)
	MapUtils.makeBoxM(
		parent,
		name,
		x1,
		z1,
		x2,
		z2,
		ceilingYM,
		0.10,
		SchoolPalette.Interior.CeilingEternitWhite,
		SchoolPalette.Materials.Ceiling,
		true
	)
	local gridStep = 1.6
	local x = x1 + gridStep
	while x < x2 - 0.3 do
		MapUtils.makeBoxM(
			parent,
			name .. "_GridX",
			x - 0.03,
			z1 + 0.1,
			x + 0.03,
			z2 - 0.1,
			ceilingYM - 0.03,
			0.03,
			SchoolPalette.Interior.CeilingEternitGrid,
			SchoolPalette.Materials.Wood,
			false
		)
		x += gridStep
	end
	local z = z1 + gridStep
	while z < z2 - 0.3 do
		MapUtils.makeBoxM(
			parent,
			name .. "_GridZ",
			x1 + 0.1,
			z - 0.03,
			x2 - 0.1,
			z + 0.03,
			ceilingYM - 0.03,
			0.03,
			SchoolPalette.Interior.CeilingEternitGrid,
			SchoolPalette.Materials.Wood,
			false
		)
		z += gridStep
	end
end

-- Hollow stepped 4-sided pyramid (tajug) tier so interior lamps/ceilings below remain clear
local function makeHollowTajugTier(
	parent: Instance,
	name: string,
	cxM: number,
	czM: number,
	widthM: number,
	depthM: number,
	baseYM: number,
	heightM: number,
	color: Color3,
	material: Enum.Material
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local layers = 6
	local bandT = 0.48
	for i = 1, layers do
		local t = (i - 1) / layers
		local shrink = 1 - t * 0.58
		local w = widthM * shrink
		local d = depthM * shrink
		local lh = heightM / layers
		local y = baseYM + (i - 1) * lh
		local h = lh + 0.06
		local x1 = cxM - w / 2
		local x2 = cxM + w / 2
		local z1 = czM - d / 2
		local z2 = czM + d / 2

		MapUtils.makeBoxM(
			model,
			"TierN_" .. tostring(i),
			x1,
			z1,
			x2,
			z1 + bandT,
			y,
			h,
			color,
			material,
			false
		)
		MapUtils.makeBoxM(
			model,
			"TierS_" .. tostring(i),
			x1,
			z2 - bandT,
			x2,
			z2,
			y,
			h,
			color,
			material,
			false
		)
		MapUtils.makeBoxM(
			model,
			"TierW_" .. tostring(i),
			x1,
			z1 + bandT,
			x1 + bandT,
			z2 - bandT,
			y,
			h,
			color,
			material,
			false
		)
		MapUtils.makeBoxM(
			model,
			"TierE_" .. tostring(i),
			x2 - bandT,
			z1 + bandT,
			x2,
			z2 - bandT,
			y,
			h,
			color,
			material,
			false
		)
	end
	return model
end

-- Build either Sayap Barat Utara or Sayap Barat Selatan
-- All North-South shared classroom partition walls are SOLID so South-wall whiteboards mount solidly.
local function buildWestWing(parent: Folder, wingName: string, denah: any, orderedIds: { string })
	local wingFolder = MapUtils.ensureFolder(parent, wingName)
	local firstZone = getZone(denah, orderedIds[1])
	local lastZone = getZone(denah, orderedIds[#orderedIds])

	local xMin = firstZone.meters.x_min
	local xMax = firstZone.meters.x_max
	local frontWallX = xMax - TERRACE_DEPTH_M
	local zStart = firstZone.meters.z_min
	local zEnd = lastZone.meters.z_max
	local elev = firstZone.floor_elevation_m or DEFAULT_ELEV
	local wallH = firstZone.height_m
	local extColor = SchoolPalette.Exterior.VividLimeWall

	for i, id in ipairs(orderedIds) do
		local z = getZone(denah, id)
		local zm = z.meters
		local roomElev = z.floor_elevation_m or DEFAULT_ELEV
		local model = makeZoneModel(wingFolder, z)
		local intColor = if id == "ruang_guru"
			then SchoolPalette.Interior.OfficeWallCream
			elseif i % 2 == 0 then SchoolPalette.Interior.ClassroomWallLeafGreen
			else SchoolPalette.Interior.ClassroomWallPaleMint

		-- Dark charcoal/brick-toned elevated plinth (0 .. roomElev - SLAB_H)
		MapUtils.makeBoxM(
			model,
			"Plinth",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			0,
			roomElev - SLAB_H,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			true
		)
		-- Subtle dark brick-toned lower facing strip along courtyard edge of plinth (photo 000858)
		MapUtils.makeBoxM(
			model,
			"PlinthBrickFace",
			zm.x_max - 0.01,
			zm.z_min,
			zm.x_max + 0.02,
			zm.z_max,
			0.04,
			roomElev - SLAB_H - 0.08,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Roof,
			false
		)

		-- Cream large-ceramic floor slab (both interior room and east terrace)
		MapUtils.makeBoxM(
			model,
			"FloorCeramic",
			zm.x_min,
			zm.z_min,
			zm.x_max - 0.14,
			zm.z_max,
			roomElev - SLAB_H,
			SLAB_H,
			SchoolPalette.Interior.FloorCreamCeramic,
			SchoolPalette.Materials.Ceramic,
			true
		)

		-- Terrace edge nosing stripe (flush beside ceramic slab)
		MapUtils.makeBoxM(
			model,
			"TerraceEdge",
			zm.x_max - 0.14,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			roomElev - SLAB_H,
			SLAB_H,
			SchoolPalette.Exterior.StairConcreteTread,
			SchoolPalette.Materials.Stair,
			true
		)

		-- Outer room shell: East front wall (doorway + 3-leaf wood windows) & West back wall (windows)
		local doorZ = zm.center_z_m
		local eastWindows = {}
		local westWindows = {}
		if zm.depth_m >= 4.2 then
			doorZ = zm.z_min + zm.depth_m * 0.34
			table.insert(eastWindows, {
				centerZ = zm.z_min + zm.depth_m * 0.72,
				widthM = 1.95,
				sillM = 0.92,
				heightM = 1.38,
			})
			table.insert(westWindows, {
				centerZ = zm.z_min + zm.depth_m * 0.32,
				widthM = 1.85,
				sillM = 0.92,
				heightM = 1.38,
			})
			table.insert(westWindows, {
				centerZ = zm.z_min + zm.depth_m * 0.70,
				widthM = 1.85,
				sillM = 0.92,
				heightM = 1.38,
			})
		elseif zm.depth_m >= 3.0 then
			doorZ = zm.z_min + zm.depth_m * 0.35
			table.insert(eastWindows, {
				centerZ = zm.z_min + zm.depth_m * 0.74,
				widthM = 1.35,
				sillM = 0.92,
				heightM = 1.35,
			})
			table.insert(westWindows, {
				centerZ = zm.center_z_m,
				widthM = 1.65,
				sillM = 0.92,
				heightM = 1.35,
			})
		else
			doorZ = zm.center_z_m
			table.insert(westWindows, {
				centerZ = zm.center_z_m,
				widthM = 1.20,
				sillM = 1.25,
				heightM = 0.85,
			})
		end

		local doorWidth = if id == "ruang_guru" then 1.30 else DOOR_W
		makeWallAlongZWithOpenings(
			model,
			"EastWall",
			frontWallX,
			zm.z_min,
			zm.z_max,
			roomElev,
			wallH,
			true,
			extColor,
			intColor,
			doorZ,
			doorWidth,
			eastWindows
		)
		makeOpenDoorLeaf(
			model,
			"DoorLeaf",
			Vector3.new(frontWallX - 0.14, roomElev, doorZ - doorWidth / 2 + 0.05),
			doorWidth,
			DOOR_H,
			-78
		)

		makeWallAlongZWithOpenings(
			model,
			"WestWall",
			zm.x_min + HALF_WALL_T,
			zm.z_min,
			zm.z_max,
			roomElev,
			wallH,
			false,
			extColor,
			intColor,
			nil,
			nil,
			westWindows
		)

		-- Solid outer end walls on the first and last room of the wing
		if i == 1 then
			makeWallAlongX(
				model,
				"NorthEndWall",
				zm.z_min + HALF_WALL_T,
				zm.x_min,
				frontWallX,
				roomElev,
				wallH,
				false,
				extColor,
				intColor,
				true
			)
		end
		if i == #orderedIds then
			makeWallAlongX(
				model,
				"SouthEndWall",
				zm.z_max - HALF_WALL_T,
				zm.x_min,
				frontWallX,
				roomElev,
				wallH,
				true,
				extColor,
				intColor,
				true
			)
		end

		-- Eternit ceiling + grid inside room & terrace soffit
		makeCeilingWithGrid(
			model,
			"Ceiling",
			zm.x_min,
			zm.z_min,
			frontWallX,
			zm.z_max,
			roomElev + wallH - 0.12
		)
		MapUtils.makeBoxM(
			model,
			"TerraceCeiling",
			frontWallX,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			roomElev + wallH - 0.12,
			0.12,
			SchoolPalette.Interior.CeilingEternitWhite,
			SchoolPalette.Materials.Ceiling,
			true
		)

		-- Vivid lime terrace pillars with vertical batik panel strips & black base collars
		local pillarX = zm.x_max - 0.16
		if i == 1 then
			makeTerracePillar(
				model,
				"Pillar_Start",
				pillarX,
				zm.z_min + 0.18,
				roomElev,
				wallH - 0.12,
				SchoolPalette.Exterior.VividLimeWall,
				true
			)
		end
		makeTerracePillar(
			model,
			"Pillar_End",
			pillarX,
			zm.z_max - 0.18,
			roomElev,
			wallH - 0.12,
			SchoolPalette.Exterior.VividLimeWall,
			true
		)

		-- 4-step concrete stairs with angled side cheeks rising West onto terrace
		local stairWidth = if id == "ruang_guru" then 2.30 else 1.50
		local stairRun = 1.15
		makeStairsWithCheeks(
			model,
			"Stairs",
			Vector3.new(zm.x_max + stairRun, 0, doorZ),
			stairWidth,
			stairRun,
			roomElev,
			DEFAULT_STEPS,
			Vector3.new(-1, 0, 0)
		)

		-- Room plaque above door facing East
		local plaqueLabel = PLAQUE_TEXT[id] or z.label
		MapUtils.makeSign(
			model,
			"DoorPlaque",
			Vector3.new(0.06 * STUDS, 0.34 * STUDS, 1.35 * STUDS),
			CFrame.new(
				(frontWallX + 0.13) * STUDS,
				(roomElev + DOOR_H + 0.30) * STUDS,
				doorZ * STUDS
			),
			SchoolPalette.Exterior.SignBackground,
			SchoolPalette.Exterior.SignTextBlue,
			plaqueLabel,
			Enum.NormalId.Right
		)

		-- SOLID North-South partition wall to next room (every South-wall whiteboard mounts solidly)
		if i < #orderedIds then
			local nextId = orderedIds[i + 1]
			local nextColor = if nextId == "ruang_guru"
				then SchoolPalette.Interior.OfficeWallCream
				elseif (i + 1) % 2 == 0 then SchoolPalette.Interior.ClassroomWallLeafGreen
				else SchoolPalette.Interior.ClassroomWallPaleMint
			makeWallAlongX(
				wingFolder,
				"Partition_" .. id .. "_" .. nextId,
				zm.z_max,
				zm.x_min + WALL_T,
				frontWallX - HALF_WALL_T,
				roomElev,
				wallH - 0.12,
				true,
				nextColor,
				intColor,
				false
			)
		end
	end

	-- Continuous terracotta gable roof spanning the wing
	local pitchH = 1.95
	local eaveY = elev + wallH
	MapUtils.makeGableRoof(
		wingFolder,
		wingName .. "_Roof",
		xMin,
		zStart,
		xMax,
		zEnd,
		eaveY,
		pitchH,
		0.45,
		true,
		SchoolPalette.Exterior.RoofTerracotta,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)
	addGableEnds(
		wingFolder,
		wingName .. "_Gable",
		xMin,
		zStart,
		xMax,
		zEnd,
		eaveY,
		pitchH,
		true,
		extColor,
		SchoolPalette.Materials.Wall
	)
	-- Continuous vivid lime header beam + dark wood eave fascia board (lisplang)
	MapUtils.makeBoxM(
		wingFolder,
		wingName .. "_HeaderEast",
		xMax - 0.24,
		zStart,
		xMax,
		zEnd,
		eaveY - 0.18,
		0.18,
		SchoolPalette.Exterior.VividLimeShade,
		SchoolPalette.Materials.Wall,
		false
	)
	MapUtils.makeBoxM(
		wingFolder,
		wingName .. "_WoodFasciaEast",
		xMax + 0.34,
		zStart - 0.45,
		xMax + 0.42,
		zEnd + 0.45,
		eaveY - 0.20,
		0.20,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)
end

-- Selasar Tengah: concrete floor + ramp west to kantin/dapur, vivid lime pillars,
-- canopy deck, and hanging East-facing "SELAMAT DATANG / SD CIMPON / BERCERMIN" board (photo 000848)
local function buildSelasarTengah(parent: Folder, denah: any)
	local z = getZone(denah, "selasar_tengah")
	local zm = z.meters
	local model = makeZoneModel(parent, z)
	local h = z.height_m

	-- Ground concrete slab
	MapUtils.makeBoxM(
		model,
		"FloorConcrete",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		0,
		0.05,
		SchoolPalette.Courtyard.ParkingConcrete,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Sloped ramp rising westward from y=0.0 up to back utility y=0.45m
	local rampRun = 2.20
	local rampWidth = zm.depth_m - 0.40
	MapUtils.makeRamp(
		model,
		"BackRamp",
		Vector3.new(zm.x_min + rampRun, 0.0, zm.center_z_m),
		rampWidth,
		rampRun,
		0.45,
		Vector3.new(-1, 0, 0),
		SchoolPalette.Exterior.StairConcreteTread,
		SchoolPalette.Materials.Stair
	)

	-- Vivid lime canopy support pillars with black base collars & batik strip
	local pxList = { zm.x_min + 0.18, zm.x_max - 0.18 }
	local pzList = { zm.z_min + 0.22, zm.z_max - 0.22 }
	for ix, px in ipairs(pxList) do
		for iz, pz in ipairs(pzList) do
			makeTerracePillar(
				model,
				"Pillar_" .. tostring(ix) .. "_" .. tostring(iz),
				px,
				pz,
				0,
				h,
				SchoolPalette.Exterior.VividLimeWall,
				ix == 2
			)
		end
	end

	-- Overhead canopy deck & vivid lime fascia trim
	local canopyThick = 0.16
	MapUtils.makeBoxM(
		model,
		"CanopyDeck",
		zm.x_min - 0.15,
		zm.z_min,
		zm.x_max + 0.40,
		zm.z_max,
		h,
		canopyThick,
		SchoolPalette.Exterior.VividLimeWall,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		model,
		"CanopyTrim",
		zm.x_max + 0.28,
		zm.z_min,
		zm.x_max + 0.44,
		zm.z_max,
		h - 0.14,
		0.32,
		SchoolPalette.Exterior.VividLimeShade,
		SchoolPalette.Materials.Wall,
		false
	)

	-- Hanging East-facing BERCERMIN board with blue & red horizontal accent bars (photo 000848)
	local boardX = zm.x_max + 0.34
	local boardW = 3.05
	local boardH = 0.88
	local boardCenterY = h - 0.62
	local boardT = 0.10

	local board = MapUtils.makePart(
		model,
		"WelcomeBoard",
		Vector3.new(boardT * STUDS, boardH * STUDS, boardW * STUDS),
		CFrame.new(boardX * STUDS, boardCenterY * STUDS, zm.center_z_m * STUDS),
		SchoolPalette.Exterior.SignBackground,
		Enum.Material.SmoothPlastic,
		false
	)

	-- Horizontal blue & red accent bars on East face (flush proud offsets, zero Z-fighting)
	local barX1 = boardX + boardT / 2
	local barX2 = barX1 + 0.018
	local barZ1 = zm.center_z_m - boardW / 2
	local barZ2 = zm.center_z_m + boardW / 2
	local boardTopY = boardCenterY + boardH / 2
	local boardBotY = boardCenterY - boardH / 2

	MapUtils.makeBoxM(
		model,
		"BoardTopBarBlue",
		barX1,
		barZ1,
		barX2,
		barZ2,
		boardTopY - 0.08,
		0.08,
		SchoolPalette.Exterior.SignTextBlue,
		SchoolPalette.Materials.Wall,
		false
	)
	MapUtils.makeBoxM(
		model,
		"BoardTopBarRed",
		barX1,
		barZ1,
		barX2,
		barZ2,
		boardTopY - 0.13,
		0.05,
		SchoolPalette.Courtyard.FlagRed,
		SchoolPalette.Materials.Wall,
		false
	)
	MapUtils.makeBoxM(
		model,
		"BoardBotBarRed",
		barX1,
		barZ1,
		barX2,
		barZ2,
		boardBotY + 0.08,
		0.05,
		SchoolPalette.Courtyard.FlagRed,
		SchoolPalette.Materials.Wall,
		false
	)
	MapUtils.makeBoxM(
		model,
		"BoardBotBarBlue",
		barX1,
		barZ1,
		barX2,
		barZ2,
		boardBotY,
		0.08,
		SchoolPalette.Exterior.SignTextBlue,
		SchoolPalette.Materials.Wall,
		false
	)

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Right
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 42
	gui.AlwaysOnTop = false
	gui.Parent = board

	local holder = Instance.new("Frame")
	holder.Size = UDim2.fromScale(0.92, 0.68)
	holder.Position = UDim2.fromScale(0.04, 0.16)
	holder.BackgroundTransparency = 1
	holder.Parent = gui

	local lines = {
		{
			text = "SELAMAT DATANG",
			posY = 0.0,
			sizeY = 0.28,
			color = SchoolPalette.Courtyard.FlagRed,
			font = Enum.Font.GothamBold,
		},
		{
			text = "SD CIMPON",
			posY = 0.27,
			sizeY = 0.28,
			color = SchoolPalette.Exterior.SignTextBlue,
			font = Enum.Font.GothamBold,
		},
		{
			text = "BERCERMIN",
			posY = 0.54,
			sizeY = 0.46,
			color = SchoolPalette.Exterior.SignTextBlue,
			font = Enum.Font.GothamBlack,
		},
	}
	for idx, line in ipairs(lines) do
		local lbl = Instance.new("TextLabel")
		lbl.Name = "Line_" .. tostring(idx)
		lbl.Size = UDim2.fromScale(1, line.sizeY)
		lbl.Position = UDim2.fromScale(0, line.posY)
		lbl.BackgroundTransparency = 1
		lbl.Text = line.text
		lbl.TextColor3 = line.color
		lbl.TextScaled = true
		lbl.Font = line.font
		lbl.Parent = holder
	end

	-- Two short steel hanger rods
	for _, dz in ipairs({ -1.15, 1.15 }) do
		MapUtils.makeBoxM(
			model,
			"BoardRod",
			boardX - 0.03,
			zm.center_z_m + dz - 0.03,
			boardX + 0.03,
			zm.center_z_m + dz + 0.03,
			boardTopY,
			h - boardTopY + 0.04,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Iron,
			false
		)
	end
end

-- Back utility row: dapur, kantin, toilet_belakang (elevated 0.45 m, vivid lime exterior walls)
local function buildBackArea(parent: Folder, denah: any)
	local backFolder = MapUtils.ensureFolder(parent, "AreaBelakang")
	local extColor = SchoolPalette.Exterior.VividLimeWall
	local intColor = SchoolPalette.Interior.ClassroomWallPaleMint

	-- DAPUR
	do
		local z = getZone(denah, "dapur")
		local zm = z.meters
		local elev = z.floor_elevation_m or 0.45
		local h = z.height_m
		local model = makeZoneModel(backFolder, z)

		MapUtils.makeBoxM(
			model,
			"Plinth",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			0,
			elev - SLAB_H,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			true
		)
		MapUtils.makeBoxM(
			model,
			"Floor",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			elev - SLAB_H,
			SLAB_H,
			SchoolPalette.Interior.FloorCreamCeramic,
			SchoolPalette.Materials.Ceramic,
			true
		)

		makeWallAlongZWithOpenings(
			model,
			"WestWall",
			zm.x_min + HALF_WALL_T,
			zm.z_min,
			zm.z_max,
			elev,
			h,
			false,
			extColor,
			intColor,
			nil,
			nil,
			{ { centerZ = zm.center_z_m, widthM = 1.25, sillM = 1.15, heightM = 0.90 } }
		)
		makeWallAlongXWithOpenings(
			model,
			"NorthWall",
			zm.z_min + HALF_WALL_T,
			zm.x_min,
			zm.x_max,
			elev,
			h,
			false,
			extColor,
			intColor,
			zm.center_x_m,
			0.95,
			{}
		)
		MapUtils.makeStairs(
			model,
			"NorthStairs",
			Vector3.new(zm.center_x_m, 0, zm.z_min - 0.90),
			1.20,
			0.90,
			elev,
			3,
			Vector3.new(0, 0, 1)
		)
		makeWallAlongZ(
			model,
			"EastWall",
			zm.x_max - HALF_WALL_T,
			zm.z_min,
			zm.z_max,
			elev,
			h,
			true,
			extColor,
			intColor,
			false
		)
		local slopeLen = zm.width_m + 0.55
		local rise = 0.55
		local angle = math.atan2(rise, zm.width_m + 0.4)
		MapUtils.makePart(
			model,
			"Roof",
			Vector3.new(slopeLen * STUDS, 0.14 * STUDS, (zm.depth_m + 0.40) * STUDS),
			CFrame.new(
				(zm.center_x_m - 0.10) * STUDS,
				(elev + h + rise / 2) * STUDS,
				zm.center_z_m * STUDS
			) * CFrame.Angles(0, 0, angle),
			SchoolPalette.Exterior.RoofTerracotta,
			SchoolPalette.Materials.Roof,
			true
		)
		MapUtils.makeSign(
			model,
			"Sign",
			Vector3.new(1.10 * STUDS, 0.34 * STUDS, 0.06 * STUDS),
			CFrame.new(
				zm.center_x_m * STUDS,
				(elev + DOOR_H + 0.30) * STUDS,
				(zm.z_min - 0.05) * STUDS
			),
			SchoolPalette.Exterior.SignBackground,
			SchoolPalette.Exterior.SignTextBlue,
			"DAPUR",
			Enum.NormalId.Front
		)
	end

	-- KANTIN
	do
		local z = getZone(denah, "kantin")
		local zm = z.meters
		local elev = z.floor_elevation_m or 0.45
		local h = z.height_m
		local model = makeZoneModel(backFolder, z)

		MapUtils.makeBoxM(
			model,
			"Plinth",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			0,
			elev - SLAB_H,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			true
		)
		MapUtils.makeBoxM(
			model,
			"Floor",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			elev - SLAB_H,
			SLAB_H,
			SchoolPalette.Interior.FloorCreamCeramic,
			SchoolPalette.Materials.Ceramic,
			true
		)
		makeWallAlongXWithOpenings(
			model,
			"NorthSharedWall",
			zm.z_min,
			zm.x_min,
			zm.x_max,
			elev,
			h,
			false,
			intColor,
			intColor,
			zm.center_x_m,
			0.95,
			{}
		)
		makeWallAlongZWithOpenings(
			model,
			"EastWall",
			zm.x_max - HALF_WALL_T,
			zm.z_min,
			zm.z_max,
			elev,
			h,
			true,
			extColor,
			intColor,
			zm.z_min + 0.95,
			1.00,
			{ { centerZ = zm.z_min + 2.80, widthM = 2.10, sillM = 0.95, heightM = 1.25 } }
		)
		MapUtils.makeBoxM(
			model,
			"ServingCounter",
			zm.x_max - 0.55,
			zm.z_min + 1.70,
			zm.x_max + 0.25,
			zm.z_min + 3.90,
			elev + 0.88,
			0.08,
			SchoolPalette.Exterior.WoodDoor,
			SchoolPalette.Materials.Wood,
			true
		)
		makeWallAlongZWithOpenings(
			model,
			"WestWall",
			zm.x_min + HALF_WALL_T,
			zm.z_min,
			zm.z_max,
			elev,
			h,
			false,
			extColor,
			intColor,
			zm.z_max - 0.95,
			0.95,
			{}
		)
		MapUtils.makeStairs(
			model,
			"WestStairs",
			Vector3.new(zm.x_min - 0.90, 0, zm.z_max - 0.95),
			1.15,
			0.90,
			elev,
			3,
			Vector3.new(1, 0, 0)
		)

		local slopeLen = zm.width_m + 0.55
		local rise = 0.55
		local angle = math.atan2(rise, zm.width_m + 0.4)
		MapUtils.makePart(
			model,
			"Roof",
			Vector3.new(slopeLen * STUDS, 0.14 * STUDS, (zm.depth_m + 0.40) * STUDS),
			CFrame.new(
				(zm.center_x_m - 0.10) * STUDS,
				(elev + h + rise / 2) * STUDS,
				zm.center_z_m * STUDS
			) * CFrame.Angles(0, 0, angle),
			SchoolPalette.Exterior.RoofTerracotta,
			SchoolPalette.Materials.Roof,
			true
		)

		MapUtils.makeSign(
			model,
			"SignEast",
			Vector3.new(0.06 * STUDS, 0.36 * STUDS, 1.90 * STUDS),
			CFrame.new((zm.x_max + 0.05) * STUDS, (elev + h - 0.30) * STUDS, zm.center_z_m * STUDS),
			SchoolPalette.Exterior.SignBackground,
			SchoolPalette.Exterior.SignTextBlue,
			"KANTIN SEKOLAH",
			Enum.NormalId.Right
		)
	end

	-- TOILET / WC (4 cubicles along a covered west-side walkway)
	do
		local z = getZone(denah, "toilet_belakang")
		local zm = z.meters
		local elev = z.floor_elevation_m or 0.45
		local h = z.height_m
		local model = makeZoneModel(backFolder, z)
		local corridorW = 0.95
		local frontWallX = zm.x_min + corridorW

		MapUtils.makeBoxM(
			model,
			"Plinth",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			0,
			elev - SLAB_H,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			true
		)
		MapUtils.makeBoxM(
			model,
			"Floor",
			zm.x_min,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			elev - SLAB_H,
			SLAB_H,
			SchoolPalette.Interior.FloorCreamCeramic,
			SchoolPalette.Materials.Ceramic,
			true
		)

		makeWallAlongZ(
			model,
			"EastWall",
			zm.x_max - HALF_WALL_T,
			zm.z_min,
			zm.z_max,
			elev,
			h,
			true,
			extColor,
			intColor,
			false
		)
		makeWallAlongX(
			model,
			"NorthWall",
			zm.z_min + HALF_WALL_T,
			frontWallX,
			zm.x_max,
			elev,
			h,
			false,
			extColor,
			intColor,
			false
		)
		makeWallAlongX(
			model,
			"SouthWall",
			zm.z_max - HALF_WALL_T,
			frontWallX,
			zm.x_max,
			elev,
			h,
			true,
			extColor,
			intColor,
			true
		)

		local cubicleCount = 4
		local cubLen = zm.depth_m / cubicleCount
		for c = 1, cubicleCount do
			local cz1 = zm.z_min + (c - 1) * cubLen
			local cz2 = cz1 + cubLen
			local doorZ = (cz1 + cz2) / 2
			local doorW = 0.85

			makeWallAlongZWithOpenings(
				model,
				"CubicleFront_" .. tostring(c),
				frontWallX,
				cz1,
				cz2,
				elev,
				h,
				false,
				extColor,
				intColor,
				doorZ,
				doorW,
				{}
			)
			makeOpenDoorLeaf(
				model,
				"CubicleDoor_" .. tostring(c),
				Vector3.new(frontWallX + 0.12, elev, doorZ - doorW / 2 + 0.04),
				doorW,
				DOOR_H - 0.10,
				72
			)
			if c < cubicleCount then
				makeWallAlongX(
					model,
					"CubicleDiv_" .. tostring(c),
					cz2,
					frontWallX + HALF_WALL_T,
					zm.x_max - WALL_T,
					elev,
					h,
					true,
					intColor,
					intColor,
					false
				)
			end
			MapUtils.makeBoxM(
				model,
				"WalkPost_" .. tostring(c),
				zm.x_min + 0.08,
				cz1 + 0.08,
				zm.x_min + 0.24,
				cz1 + 0.24,
				elev,
				h,
				SchoolPalette.Exterior.VividLimeWall,
				SchoolPalette.Materials.Wall,
				true
			)
		end
		MapUtils.makeBoxM(
			model,
			"WalkPost_End",
			zm.x_min + 0.08,
			zm.z_max - 0.24,
			zm.x_min + 0.24,
			zm.z_max - 0.08,
			elev,
			h,
			SchoolPalette.Exterior.VividLimeWall,
			SchoolPalette.Materials.Wall,
			true
		)

		MapUtils.makeStairs(
			model,
			"StairsNorth",
			Vector3.new(zm.x_min - 0.90, 0, zm.z_min + 1.15),
			1.35,
			0.90,
			elev,
			3,
			Vector3.new(1, 0, 0)
		)
		MapUtils.makeStairs(
			model,
			"StairsSouth",
			Vector3.new(zm.x_min - 0.90, 0, zm.z_max - 1.15),
			1.35,
			0.90,
			elev,
			3,
			Vector3.new(1, 0, 0)
		)

		local slopeLen = zm.width_m + 0.65
		local rise = 0.55
		local angle = math.atan2(rise, zm.width_m + 0.45)
		MapUtils.makePart(
			model,
			"Roof",
			Vector3.new(slopeLen * STUDS, 0.14 * STUDS, (zm.depth_m + 0.40) * STUDS),
			CFrame.new(
				(zm.center_x_m - 0.10) * STUDS,
				(elev + h + rise / 2) * STUDS,
				zm.center_z_m * STUDS
			) * CFrame.Angles(0, 0, angle),
			SchoolPalette.Exterior.RoofTerracotta,
			SchoolPalette.Materials.Roof,
			true
		)

		MapUtils.makeSign(
			model,
			"SignWest",
			Vector3.new(0.06 * STUDS, 0.36 * STUDS, 1.85 * STUDS),
			CFrame.new(
				(frontWallX - 0.12) * STUDS,
				(elev + DOOR_H + 0.30) * STUDS,
				zm.center_z_m * STUDS
			),
			SchoolPalette.Exterior.SignBackground,
			SchoolPalette.Exterior.SignTextBlue,
			"TOILET / WC",
			Enum.NormalId.Left
		)
		MapUtils.makeSign(
			model,
			"SignNorth",
			Vector3.new(1.25 * STUDS, 0.32 * STUDS, 0.06 * STUDS),
			CFrame.new(
				(zm.x_min + corridorW / 2) * STUDS,
				(elev + h - 0.25) * STUDS,
				(zm.z_min - 0.05) * STUDS
			),
			SchoolPalette.Exterior.SignBackground,
			SchoolPalette.Exterior.SignTextBlue,
			"TOILET / WC",
			Enum.NormalId.Front
		)
	end
end

-- Mushola (June 2026 photos 000905 & 000914):
-- Elevated 0.65 m, vivid lime walls & pillars, white ceramic floor across east veranda,
-- 2-tier terracotta tajug + spherical silver dome + crescent moon finial,
-- dark-grey asbestos eave apron, wide corrugated white-grey Galvalum canopy to east fence (-0.35),
-- thick white horizontal PVC gutter + SE downspout, and roofed water tank tower behind NW corner.
local function buildMushola(parent: Folder, denah: any)
	local z = getZone(denah, "mushola")
	local zm = z.meters
	local elev = z.floor_elevation_m or DEFAULT_ELEV
	local wallH = 3.55
	local model = makeZoneModel(parent, z)

	local extWallColor = SchoolPalette.Exterior.VividLimeWall
	local intWallColor = SchoolPalette.Mushola.BrightGreenWall
	local roomX1 = zm.x_min
	local roomX2 = zm.x_max - MUSHOLA_EAST_VERANDA_M
	local roomZ1 = zm.z_min
	local roomZ2 = zm.z_max - MUSHOLA_SOUTH_VERANDA_M
	local canopyEastX = MUSHOLA_CANOPY_EAST_X

	-- Elevated dark charcoal plinth under full mushola + wide east veranda to fence
	MapUtils.makeBoxM(
		model,
		"Plinth",
		zm.x_min,
		zm.z_min,
		canopyEastX,
		zm.z_max,
		0,
		elev - SLAB_H,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- White ceramic floor extending continuously across the prayer hall and wide east veranda
	MapUtils.makeBoxM(
		model,
		"FloorWhiteCeramic",
		zm.x_min,
		zm.z_min,
		canopyEastX,
		zm.z_max,
		elev - SLAB_H,
		SLAB_H,
		SchoolPalette.Mushola.WhiteCeramicFloor,
		SchoolPalette.Materials.Ceramic,
		true
	)

	-- Enclosed prayer hall walls
	local doorZ = (roomZ1 + roomZ2) / 2
	local southDoorX = (roomX1 + roomX2) / 2
	makeWallAlongZWithOpenings(
		model,
		"EastWall",
		roomX2,
		roomZ1,
		roomZ2,
		elev,
		wallH,
		true,
		extWallColor,
		intWallColor,
		doorZ,
		1.30,
		{
			{ centerZ = roomZ1 + 1.45, widthM = 1.25, sillM = 0.85, heightM = 1.35 },
			{ centerZ = roomZ2 - 1.45, widthM = 1.25, sillM = 0.85, heightM = 1.35 },
		}
	)
	makeOpenDoorLeaf(
		model,
		"DoorLeafEast",
		Vector3.new(roomX2 - 0.14, elev, doorZ - 0.60),
		1.30,
		DOOR_H,
		-80
	)

	makeWallAlongZWithOpenings(
		model,
		"WestWall",
		roomX1 + HALF_WALL_T,
		roomZ1,
		roomZ2,
		elev,
		wallH,
		false,
		extWallColor,
		intWallColor,
		nil,
		nil,
		{ { centerZ = doorZ, widthM = 1.65, sillM = 0.90, heightM = 1.30 } }
	)
	makeWallAlongXWithOpenings(
		model,
		"NorthWall",
		roomZ1 + HALF_WALL_T,
		roomX1,
		roomX2,
		elev,
		wallH,
		false,
		extWallColor,
		intWallColor,
		nil,
		nil,
		{ { centerX = southDoorX, widthM = 1.65, sillM = 0.90, heightM = 1.30 } }
	)
	makeWallAlongXWithOpenings(
		model,
		"SouthWall",
		roomZ2,
		roomX1,
		roomX2,
		elev,
		wallH,
		true,
		extWallColor,
		intWallColor,
		southDoorX,
		1.20,
		{
			{ centerX = roomX1 + 1.25, widthM = 1.15, sillM = 0.88, heightM = 1.32 },
			{ centerX = roomX2 - 1.25, widthM = 1.15, sillM = 0.88, heightM = 1.32 },
		}
	)
	makeOpenDoorLeaf(
		model,
		"DoorLeafSouth",
		Vector3.new(southDoorX - 0.55, elev, roomZ2 - 0.14),
		1.20,
		DOOR_H,
		168
	)

	-- Recessed coffered ceiling inside hollow lower tajug (sits cleanly above InteriorBuilder CeilingLamp at elev+3.95)
	makeCeilingWithGrid(
		model,
		"Ceiling",
		roomX1 + 0.65,
		roomZ1 + 0.65,
		roomX2 - 0.65,
		roomZ2 - 0.65,
		elev + z.height_m - 0.12
	)

	-- Inner row of vivid lime square veranda columns along Mushola east edge (x = zm.x_max - 0.16)
	local innerColX = zm.x_max - 0.16
	local innerColH = 2.86
	local innerColZs = {
		zm.z_min + 0.22,
		zm.z_min + zm.depth_m * 0.35,
		zm.z_min + zm.depth_m * 0.68,
		zm.z_max - 0.22,
	}
	for idx, pz in ipairs(innerColZs) do
		makeTerracePillar(
			model,
			"VerandaPillar_" .. tostring(idx),
			innerColX,
			pz,
			elev,
			innerColH,
			extWallColor,
			false
		)
	end

	-- Vivid lime veranda eave header beam over inner columns
	MapUtils.makeBoxM(
		model,
		"VerandaBeamEast",
		innerColX - 0.14,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		elev + innerColH - 0.18,
		0.18,
		SchoolPalette.Exterior.VividLimeShade,
		SchoolPalette.Materials.Wall,
		false
	)

	-- South courtyard 4-step staircases (clear of PlanterMusholaSW and PlanterMusholaSE)
	makeStairsWithCheeks(
		model,
		"StairsSouthMain",
		Vector3.new(southDoorX, 0, zm.z_max + 1.15),
		1.95,
		1.15,
		elev,
		DEFAULT_STEPS,
		Vector3.new(0, 0, -1)
	)
	makeStairsWithCheeks(
		model,
		"StairsSouthVeranda",
		Vector3.new(-0.94, 0, zm.z_max + 1.10),
		0.90,
		1.10,
		elev,
		DEFAULT_STEPS,
		Vector3.new(0, 0, -1)
	)

	-- Sign above East door
	MapUtils.makeSign(
		model,
		"DoorPlaque",
		Vector3.new(0.06 * STUDS, 0.34 * STUDS, 1.35 * STUDS),
		CFrame.new((roomX2 + 0.13) * STUDS, (elev + DOOR_H + 0.32) * STUDS, doorZ * STUDS),
		SchoolPalette.Exterior.SignBackground,
		SchoolPalette.Exterior.SignTextBlue,
		"MUSHOLA",
		Enum.NormalId.Right
	)

	-- Lower dark-grey corrugated asbestos eave apron wrapping around the tajug perimeter (photos 000905 & 000914)
	local tajugBaseY = elev + wallH
	local apronLowY = elev + innerColH + 0.06
	local apronRise = tajugBaseY - apronLowY
	local apronX1 = zm.x_min - 0.45
	local apronX2 = zm.x_max + 0.18
	local apronZ1 = zm.z_min - 0.45
	local apronZ2 = zm.z_max + 0.35
	local apronMat = SchoolPalette.Materials.Plinth
	local apronColor = SchoolPalette.Mushola.AsbestosEave

	-- East asbestos eave slope (over inner veranda)
	do
		local run = apronX2 - roomX2 + 0.25
		local slopeLen = math.sqrt(run * run + apronRise * apronRise)
		local angle = math.atan2(apronRise, run)
		MapUtils.makePart(
			model,
			"AsbestosEaveEast",
			Vector3.new(slopeLen * STUDS, 0.10 * STUDS, (apronZ2 - apronZ1) * STUDS),
			CFrame.new(
				((roomX2 - 0.25 + apronX2) / 2) * STUDS,
				((tajugBaseY + apronLowY) / 2) * STUDS,
				((apronZ1 + apronZ2) / 2) * STUDS
			) * CFrame.Angles(0, 0, -angle),
			apronColor,
			apronMat,
			false
		)
	end
	-- West asbestos eave slope
	do
		local run = 0.85
		local slopeLen = math.sqrt(run * run + apronRise * apronRise)
		local angle = math.atan2(apronRise, run)
		MapUtils.makePart(
			model,
			"AsbestosEaveWest",
			Vector3.new(slopeLen * STUDS, 0.10 * STUDS, (apronZ2 - apronZ1) * STUDS),
			CFrame.new(
				(apronX1 + run / 2) * STUDS,
				((tajugBaseY + apronLowY) / 2) * STUDS,
				((apronZ1 + apronZ2) / 2) * STUDS
			) * CFrame.Angles(0, 0, angle),
			apronColor,
			apronMat,
			false
		)
	end
	-- North asbestos eave slope
	do
		local run = 0.85
		local slopeLen = math.sqrt(run * run + apronRise * apronRise)
		local angle = math.atan2(apronRise, run)
		MapUtils.makePart(
			model,
			"AsbestosEaveNorth",
			Vector3.new((apronX2 - apronX1) * STUDS, 0.10 * STUDS, slopeLen * STUDS),
			CFrame.new(
				((apronX1 + apronX2) / 2) * STUDS,
				((tajugBaseY + apronLowY) / 2) * STUDS,
				(apronZ1 + run / 2) * STUDS
			) * CFrame.Angles(-angle, 0, 0),
			apronColor,
			apronMat,
			false
		)
	end
	-- South asbestos eave slope
	do
		local run = 1.05
		local slopeLen = math.sqrt(run * run + apronRise * apronRise)
		local angle = math.atan2(apronRise, run)
		MapUtils.makePart(
			model,
			"AsbestosEaveSouth",
			Vector3.new((apronX2 - apronX1) * STUDS, 0.10 * STUDS, slopeLen * STUDS),
			CFrame.new(
				((apronX1 + apronX2) / 2) * STUDS,
				((tajugBaseY + apronLowY) / 2) * STUDS,
				(apronZ2 - run / 2) * STUDS
			) * CFrame.Angles(angle, 0, 0),
			apronColor,
			apronMat,
			false
		)
	end
	-- Warm brown wood fascia trim around the asbestos eave edge (visible in photos 000905 & 000914)
	MapUtils.makeBoxM(
		model,
		"AsbestosFasciaEast",
		apronX2 - 0.06,
		apronZ1,
		apronX2 + 0.02,
		apronZ2,
		apronLowY - 0.14,
		0.18,
		SchoolPalette.Exterior.GateWoodFascia,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makeBoxM(
		model,
		"AsbestosFasciaSouth",
		apronX1,
		apronZ2 - 0.04,
		apronX2,
		apronZ2 + 0.04,
		apronLowY - 0.14,
		0.18,
		SchoolPalette.Exterior.GateWoodFascia,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makeBoxM(
		model,
		"AsbestosFasciaNorth",
		apronX1,
		apronZ1 - 0.04,
		apronX2,
		apronZ1 + 0.04,
		apronLowY - 0.14,
		0.18,
		SchoolPalette.Exterior.GateWoodFascia,
		SchoolPalette.Materials.Wood,
		false
	)

	-- Wide corrugated white-grey Galvalum Canopy extending EAST from mushola edge (-1.94) to fence (-0.35)
	local canopyModel = Instance.new("Model")
	canopyModel.Name = "GalvalumCanopy"
	canopyModel.Parent = model

	local canX1 = zm.x_max - 0.16
	local canX2 = canopyEastX + 0.05
	local canZ1 = zm.z_min - 0.25
	local canZ2 = zm.z_max + 0.22
	local canHighY = elev + innerColH - 0.04
	local canLowY = elev + 2.38
	local canSpanX = canX2 - canX1
	local canDropY = canHighY - canLowY
	local canSlopeLen = math.sqrt(canSpanX * canSpanX + canDropY * canDropY)
	local canAngle = math.atan2(canDropY, canSpanX)
	local canMidX = (canX1 + canX2) / 2
	local canMidY = (canHighY + canLowY) / 2
	local canMidZ = (canZ1 + canZ2) / 2

	-- Main galvalum sheet deck
	MapUtils.makePart(
		canopyModel,
		"CanopyDeck",
		Vector3.new(canSlopeLen * STUDS, 0.07 * STUDS, (canZ2 - canZ1) * STUDS),
		CFrame.new(canMidX * STUDS, canMidY * STUDS, canMidZ * STUDS)
			* CFrame.Angles(0, 0, -canAngle),
		SchoolPalette.Mushola.GalvalumCanopy,
		SchoolPalette.Materials.Aluminum,
		true
	)

	-- Subtle corrugated ribbing strips running East-West on top of the galvalum canopy
	local ribZ = canZ1 + 0.18
	local ribIdx = 0
	while ribZ < canZ2 - 0.12 do
		ribIdx += 1
		local ribColor = if ribIdx % 2 == 0
			then SchoolPalette.Exterior.PvcWhite
			else SchoolPalette.Mushola.MustakaSilver
		MapUtils.makePart(
			canopyModel,
			"GalvalumRib_" .. tostring(ribIdx),
			Vector3.new((canSlopeLen - 0.04) * STUDS, 0.032 * STUDS, 0.07 * STUDS),
			CFrame.new(canMidX * STUDS, (canMidY + 0.048) * STUDS, ribZ * STUDS)
				* CFrame.Angles(0, 0, -canAngle),
			ribColor,
			SchoolPalette.Materials.Aluminum,
			false
		)
		ribZ += 0.28
	end

	-- Slim silver steel posts near the east fence supporting the outer canopy edge + purlin
	local outerPostX = canopyEastX - 0.08
	local outerPostH = canLowY - elev - 0.04
	for idx, pz in ipairs(innerColZs) do
		MapUtils.makeBoxM(
			canopyModel,
			"SteelPost_" .. tostring(idx),
			outerPostX - 0.045,
			pz - 0.045,
			outerPostX + 0.045,
			pz + 0.045,
			elev,
			outerPostH,
			SchoolPalette.Mushola.MustakaSilver,
			SchoolPalette.Materials.Aluminum,
			true
		)
	end
	MapUtils.makeBoxM(
		canopyModel,
		"SteelPurlinEast",
		outerPostX - 0.05,
		canZ1 + 0.05,
		outerPostX + 0.05,
		canZ2 - 0.05,
		elev + outerPostH - 0.06,
		0.08,
		SchoolPalette.Mushola.MustakaSilver,
		SchoolPalette.Materials.Aluminum,
		false
	)
	-- Cross steel rafters connecting inner lime columns to outer steel posts
	for idx, pz in ipairs(innerColZs) do
		MapUtils.makePart(
			canopyModel,
			"SteelRafter_" .. tostring(idx),
			Vector3.new(canSlopeLen * STUDS, 0.07 * STUDS, 0.07 * STUDS),
			CFrame.new(canMidX * STUDS, (canMidY - 0.07) * STUDS, pz * STUDS)
				* CFrame.Angles(0, 0, -canAngle),
			SchoolPalette.Mushola.MustakaSilver,
			SchoolPalette.Materials.Aluminum,
			false
		)
	end

	-- Thick white horizontal PVC gutter pipe along East eave + South return + vertical SE downspout (photo 000905)
	local gutterX = canX2 + 0.04
	local gutterY = canLowY - 0.08
	local gutterD = 0.21
	-- East horizontal gutter (along Z)
	makeCylinderM(
		canopyModel,
		"PvcGutterEast",
		Vector3.new(gutterX, gutterY, canMidZ),
		(canZ2 - canZ1) + 0.14,
		gutterD,
		CFrame.Angles(0, math.rad(90), 0),
		SchoolPalette.Mushola.PvcGutter,
		SchoolPalette.Materials.Wall,
		false
	)
	-- Short horizontal PVC return along South canopy edge toward SE elbow
	local southGutterZ = canZ2 + 0.03
	makeCylinderM(
		canopyModel,
		"PvcGutterSouth",
		Vector3.new(canMidX, canMidY - 0.08, southGutterZ),
		canSlopeLen + 0.08,
		gutterD * 0.85,
		CFrame.Angles(0, 0, -canAngle),
		SchoolPalette.Mushola.PvcGutter,
		SchoolPalette.Materials.Wall,
		false
	)
	-- Rounded SE elbow sphere joint
	local elbowBall = MapUtils.makePart(
		canopyModel,
		"PvcElbowSE",
		Vector3.new((gutterD + 0.03) * STUDS, (gutterD + 0.03) * STUDS, (gutterD + 0.03) * STUDS),
		CFrame.new(gutterX * STUDS, gutterY * STUDS, southGutterZ * STUDS),
		SchoolPalette.Mushola.PvcGutter,
		SchoolPalette.Materials.Wall,
		false
	)
	elbowBall.Shape = Enum.PartType.Ball
	-- Vertical white PVC downspout pipe at SE corner
	local downH = gutterY - 0.08
	makeCylinderM(
		canopyModel,
		"PvcDownspoutSE",
		Vector3.new(gutterX, 0.08 + downH / 2, southGutterZ),
		downH,
		0.15,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Mushola.PvcGutter,
		SchoolPalette.Materials.Wall,
		false
	)

	-- Two-tier terracotta tajug roof centered over the prayer hall
	local tajugCX = (roomX1 + roomX2) / 2 + 0.25
	local tajugCZ = (roomZ1 + roomZ2) / 2
	makeHollowTajugTier(
		model,
		"TajugLower",
		tajugCX,
		tajugCZ,
		5.95,
		6.55,
		tajugBaseY - 0.04,
		1.55,
		SchoolPalette.Mushola.RoofTerracotta,
		SchoolPalette.Materials.Roof
	)
	-- Short clerestory neck between tiers
	MapUtils.makeBoxM(
		model,
		"TajugNeck",
		tajugCX - 1.25,
		tajugCZ - 1.38,
		tajugCX + 1.25,
		tajugCZ + 1.38,
		tajugBaseY + 1.44,
		0.34,
		SchoolPalette.Exterior.VividLimeShade,
		SchoolPalette.Materials.Wall,
		false
	)
	MapUtils.makeTajugTier(
		model,
		"TajugUpper",
		tajugCX,
		tajugCZ,
		3.10,
		3.35,
		tajugBaseY + 1.72,
		1.25,
		SchoolPalette.Mushola.RoofTerracotta,
		SchoolPalette.Materials.Roof
	)

	-- Spherical silver dome (kubah) + crescent moon (bulan-sabit) finial (photos 000905 & 000914)
	local peakY = tajugBaseY + 2.97
	local domeSilver = SchoolPalette.Mushola.MustakaSilver
	local silverMat = SchoolPalette.Materials.Silver

	-- Stepped dome drum base
	local domeBase = makeCylinderM(
		model,
		"MustakaDrum",
		Vector3.new(tajugCX, peakY + 0.14, tajugCZ),
		0.28,
		0.72,
		CFrame.Angles(0, 0, math.rad(90)),
		domeSilver,
		silverMat,
		false
	)
	domeBase.Reflectance = 0.25

	-- Spherical silver dome
	local domeR = 0.46
	local domeY = peakY + 0.24 + domeR * 0.82
	local domeOrb = MapUtils.makePart(
		model,
		"MustakaDome",
		Vector3.new((domeR * 2) * STUDS, (domeR * 1.85) * STUDS, (domeR * 2) * STUDS),
		CFrame.new(tajugCX * STUDS, domeY * STUDS, tajugCZ * STUDS),
		domeSilver,
		silverMat,
		false
	)
	domeOrb.Shape = Enum.PartType.Ball
	domeOrb.Reflectance = 0.35

	-- Top cap ring + spire shaft
	local spireBaseY = domeY + domeR * 0.86
	makeCylinderM(
		model,
		"MustakaCap",
		Vector3.new(tajugCX, spireBaseY + 0.06, tajugCZ),
		0.12,
		0.24,
		CFrame.Angles(0, 0, math.rad(90)),
		domeSilver,
		silverMat,
		false
	)
	local spireH = 0.38
	makeCylinderM(
		model,
		"MustakaSpire",
		Vector3.new(tajugCX, spireBaseY + 0.10 + spireH / 2, tajugCZ),
		spireH,
		0.055,
		CFrame.Angles(0, 0, math.rad(90)),
		domeSilver,
		silverMat,
		false
	)

	-- Crescent moon (bulan-sabit) finial curving upward in the Y-Z plane (clear profile from East road!)
	local crescentCenterY = spireBaseY + 0.10 + spireH + 0.22
	local crescentR = 0.24
	local crescentSegs = 7
	for s = 1, crescentSegs do
		local frac = (s - 0.5) / crescentSegs
		-- Angle from -120 deg to +120 deg centered at bottom (-pi/2)
		local theta = -math.pi / 2 + (frac - 0.5) * math.rad(230)
		local cz = tajugCZ + math.cos(theta) * crescentR
		local cy = crescentCenterY + math.sin(theta) * crescentR
		-- Thicker at bottom belly, tapering gracefully toward the two upper horns
		local distFromMid = math.abs(frac - 0.5) * 2
		local thickness = 0.085 - distFromMid * 0.05
		local segLen = 0.145
		local tangentAngle = theta + math.pi / 2
		local seg = MapUtils.makePart(
			model,
			"CrescentSeg_" .. tostring(s),
			Vector3.new(0.045 * STUDS, thickness * STUDS, segLen * STUDS),
			CFrame.new(tajugCX * STUDS, cy * STUDS, cz * STUDS) * CFrame.Angles(-tangentAngle, 0, 0),
			domeSilver,
			silverMat,
			false
		)
		seg.Reflectance = 0.35
	end

	-- Roofed Water Tank Tower (MenaraToren) behind NW corner of Mushola (photo 000914)
	local towerModel = Instance.new("Model")
	towerModel.Name = "MenaraToren"
	towerModel.Parent = model

	local tx = zm.x_min - 0.55
	local tz = zm.z_min - 0.45
	local halfSpan = 0.46
	local platY = 4.65
	local legT = 0.11
	local steel = SchoolPalette.Mushola.TowerSteel
	local steelMat = SchoolPalette.Materials.Iron

	-- 4 main support columns from ground to platform
	for lx = -1, 1, 2 do
		for lz = -1, 1, 2 do
			local legX = tx + lx * halfSpan
			local legZ = tz + lz * halfSpan
			MapUtils.makeBoxM(
				towerModel,
				"Leg",
				legX - legT / 2,
				legZ - legT / 2,
				legX + legT / 2,
				legZ + legT / 2,
				0,
				platY,
				steel,
				steelMat,
				true
			)
		end
	end

	-- Horizontal cross braces at 3 heights
	for _, by in ipairs({ 1.55, 3.05, platY - 0.12 }) do
		MapUtils.makeBoxM(
			towerModel,
			"BraceN",
			tx - halfSpan,
			tz - halfSpan - 0.03,
			tx + halfSpan,
			tz - halfSpan + 0.03,
			by,
			0.08,
			steel,
			steelMat,
			false
		)
		MapUtils.makeBoxM(
			towerModel,
			"BraceS",
			tx - halfSpan,
			tz + halfSpan - 0.03,
			tx + halfSpan,
			tz + halfSpan + 0.03,
			by,
			0.08,
			steel,
			steelMat,
			false
		)
		MapUtils.makeBoxM(
			towerModel,
			"BraceW",
			tx - halfSpan - 0.03,
			tz - halfSpan,
			tx - halfSpan + 0.03,
			tz + halfSpan,
			by,
			0.08,
			steel,
			steelMat,
			false
		)
		MapUtils.makeBoxM(
			towerModel,
			"BraceE",
			tx + halfSpan - 0.03,
			tz - halfSpan,
			tx + halfSpan + 0.03,
			tz + halfSpan,
			by,
			0.08,
			steel,
			steelMat,
			false
		)
	end

	-- Concrete/steel platform slab
	MapUtils.makeBoxM(
		towerModel,
		"Platform",
		tx - halfSpan - 0.14,
		tz - halfSpan - 0.14,
		tx + halfSpan + 0.14,
		tz + halfSpan + 0.14,
		platY,
		0.14,
		SchoolPalette.Exterior.WeatheredWallGrey,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Blue cylindrical water tank (Toren Biru)
	local tankH = 1.45
	local tankD = 1.12
	makeCylinderM(
		towerModel,
		"WaterTankBlue",
		Vector3.new(tx, platY + 0.14 + tankH / 2, tz),
		tankH,
		tankD,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Mushola.WaterTowerBlue,
		SchoolPalette.Materials.Wall,
		true
	)
	makeCylinderM(
		towerModel,
		"WaterTankCap",
		Vector3.new(tx, platY + 0.14 + tankH + 0.05, tz),
		0.14,
		tankD + 0.08,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Mushola.WaterTowerBlue,
		SchoolPalette.Materials.Wall,
		false
	)

	-- 4 upper shelter posts rising around the tank + small pitched limasan shelter roof (photo 000914)
	local shelterPostSpan = halfSpan + 0.08
	local shelterPostH = tankH + 0.44
	local roofBaseY = platY + 0.14 + shelterPostH
	for lx = -1, 1, 2 do
		for lz = -1, 1, 2 do
			local px = tx + lx * shelterPostSpan
			local pz = tz + lz * shelterPostSpan
			MapUtils.makeBoxM(
				towerModel,
				"ShelterPost",
				px - 0.045,
				pz - 0.045,
				px + 0.045,
				pz + 0.045,
				platY + 0.14,
				shelterPostH,
				SchoolPalette.Exterior.WeatheredWallGrey,
				SchoolPalette.Materials.Plinth,
				false
			)
		end
	end
	-- Top eave frame under shelter roof
	MapUtils.makeBoxM(
		towerModel,
		"ShelterBeam",
		tx - shelterPostSpan - 0.06,
		tz - shelterPostSpan - 0.06,
		tx + shelterPostSpan + 0.06,
		tz + shelterPostSpan + 0.06,
		roofBaseY - 0.08,
		0.09,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)
	-- Pitched limasan shelter roof protecting the blue water tank
	MapUtils.makeTajugTier(
		towerModel,
		"ShelterRoof",
		tx,
		tz,
		1.95,
		1.95,
		roofBaseY,
		0.68,
		SchoolPalette.Exterior.RoofNorthLightGrey,
		SchoolPalette.Materials.Plinth
	)
	MapUtils.makeBoxM(
		towerModel,
		"ShelterRidgeCap",
		tx - 0.24,
		tz - 0.12,
		tx + 0.24,
		tz + 0.12,
		roofBaseY + 0.66,
		0.09,
		SchoolPalette.Exterior.AsbestosGrey,
		SchoolPalette.Materials.Plinth,
		false
	)
end

-- Underwater Ocean Mural on the East exterior wall of Perpustakaan Tunas Ilmu (photos 000816 & 000822)
-- Uses strict strictly-increasing X offsets (CanCollide = false) so there is zero Z-fighting.
local function addOceanMuralOnEastWall(
	parent: Instance,
	wallOuterX: number,
	z1: number,
	z2: number,
	baseY: number,
	muralH: number
)
	local mural = Instance.new("Model")
	mural.Name = "OceanDolphinMural"
	mural.Parent = parent

	local spanZ = z2 - z1
	local mat = SchoolPalette.Materials.Wall

	-- Layer 1: Deep blue ocean lower body + light blue wavy upper ocean horizon
	local l1X1 = wallOuterX + 0.008
	local l1X2 = wallOuterX + 0.022
	MapUtils.makeBoxM(
		mural,
		"OceanDeepBase",
		l1X1,
		z1,
		l1X2,
		z2,
		baseY,
		muralH * 0.58,
		SchoolPalette.Exterior.OceanMuralDeep,
		mat,
		false
	)
	MapUtils.makeBoxM(
		mural,
		"OceanLightUpper",
		l1X1,
		z1,
		l1X2,
		z2,
		baseY + muralH * 0.56,
		muralH * 0.42,
		SchoolPalette.Exterior.OceanMuralLight,
		mat,
		false
	)

	-- Stepped wavy crest silhouette along top of ocean mural
	local waveSegs = 12
	local waveStepZ = spanZ / waveSegs
	for i = 1, waveSegs do
		local wz1 = z1 + (i - 1) * waveStepZ
		local wz2 = wz1 + waveStepZ
		local waveBump = 0.06 + 0.12 * (0.5 + 0.5 * math.sin(i * 1.15))
		MapUtils.makeBoxM(
			mural,
			"WaveCrest_" .. tostring(i),
			l1X1,
			wz1,
			l1X2,
			wz2,
			baseY + muralH * 0.96,
			waveBump,
			SchoolPalette.Exterior.OceanMuralLight,
			mat,
			false
		)
	end

	-- Mid-water lighter wave swirl band (Layer 1.5)
	local l15X1 = wallOuterX + 0.024
	local l15X2 = wallOuterX + 0.034
	for i = 1, 6 do
		local wz = z1 + ((i - 0.5) / 6) * spanZ
		local wh = 0.18 + (i % 2) * 0.08
		MapUtils.makeBoxM(
			mural,
			"MidWave_" .. tostring(i),
			l15X1,
			wz - spanZ * 0.09,
			l15X2,
			wz + spanZ * 0.09,
			baseY + muralH * 0.50 + ((i % 3) - 1) * 0.12,
			wh,
			SchoolPalette.Exterior.OceanMuralLight,
			mat,
			false
		)
	end

	-- Layer 2: Sandy seabed & coral rocks along bottom
	local l2X1 = wallOuterX + 0.036
	local l2X2 = wallOuterX + 0.048
	local sandHills = {
		{ frac = 0.10, w = 1.60, h = 0.48 },
		{ frac = 0.30, w = 1.90, h = 0.62 },
		{ frac = 0.52, w = 1.75, h = 0.44 },
		{ frac = 0.74, w = 1.85, h = 0.58 },
		{ frac = 0.90, w = 1.45, h = 0.42 },
	}
	for idx, hill in ipairs(sandHills) do
		local hz = z1 + spanZ * hill.frac
		MapUtils.makeBoxM(
			mural,
			"CoralSand_" .. tostring(idx),
			l2X1,
			math.max(z1, hz - hill.w / 2),
			l2X2,
			math.min(z2, hz + hill.w / 2),
			baseY,
			hill.h,
			SchoolPalette.Exterior.CoralSand,
			mat,
			false
		)
	end

	-- Layer 3: Branching coral fronds & spotted sea rocks
	local l3X1 = wallOuterX + 0.050
	local l3X2 = wallOuterX + 0.062
	local coralClusters = {
		{ frac = 0.18, y = 0.34, color = SchoolPalette.Exterior.MintWall, scale = 1.0 },
		{ frac = 0.42, y = 0.30, color = SchoolPalette.Exterior.BatikPink, scale = 0.85 },
		{ frac = 0.64, y = 0.36, color = SchoolPalette.Exterior.MintWall, scale = 0.95 },
		{ frac = 0.84, y = 0.28, color = SchoolPalette.SportEquipment.ConeOrange, scale = 0.80 },
	}
	for idx, c in ipairs(coralClusters) do
		local cz = z1 + spanZ * c.frac
		local cy = baseY + c.y
		for b = -2, 2 do
			local tiltDeg = b * 22
			local frondH = (0.58 - math.abs(b) * 0.08) * c.scale
			MapUtils.makePart(
				mural,
				"CoralFrond_" .. tostring(idx) .. "_" .. tostring(b + 3),
				Vector3.new(0.014 * STUDS, frondH * STUDS, 0.09 * STUDS),
				CFrame.new(
					((l3X1 + l3X2) / 2) * STUDS,
					(cy + frondH * 0.45) * STUDS,
					(cz + b * 0.14 * c.scale) * STUDS
				) * CFrame.Angles(math.rad(tiltDeg), 0, 0),
				c.color,
				mat,
				false
			)
		end
	end
	-- Dark coral rock spots on sandy mounds
	for s = 1, 10 do
		local sz = z1 + ((s - 0.5) / 10) * spanZ
		local sy = baseY + 0.14 + (s % 3) * 0.10
		MapUtils.makeBoxM(
			mural,
			"CoralSpot_" .. tostring(s),
			l3X1,
			sz - 0.07,
			l3X2,
			sz + 0.07,
			sy,
			0.09,
			SchoolPalette.Exterior.BatikCharcoal,
			mat,
			false
		)
	end

	-- Layer 4: 3 Stylized Leaping Dolphins (DolphinDark body + white belly stripe, photos 000816 & 000822)
	local dolphinX = wallOuterX + 0.072
	local bellyX = wallOuterX + 0.082
	local dolphins = {
		{ frac = 0.28, yOff = 1.24, pitchDeg = 14, dirZ = 1, scale = 1.05 },
		{ frac = 0.54, yOff = 1.18, pitchDeg = -28, dirZ = -1, scale = 0.92 },
		{ frac = 0.78, yOff = 1.32, pitchDeg = 10, dirZ = 1, scale = 0.86 },
	}
	for idx, d in ipairs(dolphins) do
		local dz = z1 + spanZ * d.frac
		local dy = baseY + d.yOff
		local sc = d.scale
		local pitch = math.rad(d.pitchDeg)
		local bodyCF = CFrame.new(dolphinX * STUDS, dy * STUDS, dz * STUDS)
			* CFrame.Angles(pitch, 0, 0)

		-- Main curved torso
		MapUtils.makePart(
			mural,
			"DolphinBody_" .. tostring(idx),
			Vector3.new(0.016 * STUDS, (0.34 * sc) * STUDS, (1.18 * sc) * STUDS),
			bodyCF,
			SchoolPalette.Exterior.DolphinDark,
			mat,
			false
		)
		-- Snout / nose
		MapUtils.makePart(
			mural,
			"DolphinSnout_" .. tostring(idx),
			Vector3.new(0.015 * STUDS, (0.16 * sc) * STUDS, (0.38 * sc) * STUDS),
			bodyCF * CFrame.new(0, (-0.04 * sc) * STUDS, (0.68 * d.dirZ * sc) * STUDS),
			SchoolPalette.Exterior.DolphinDark,
			mat,
			false
		)
		-- Tapered tail shaft + flukes
		MapUtils.makePart(
			mural,
			"DolphinTail_" .. tostring(idx),
			Vector3.new(0.015 * STUDS, (0.18 * sc) * STUDS, (0.48 * sc) * STUDS),
			bodyCF
				* CFrame.new(0, (-0.06 * sc) * STUDS, (-0.72 * d.dirZ * sc) * STUDS)
				* CFrame.Angles(math.rad(-14 * d.dirZ), 0, 0),
			SchoolPalette.Exterior.DolphinDark,
			mat,
			false
		)
		MapUtils.makePart(
			mural,
			"DolphinFluke_" .. tostring(idx),
			Vector3.new(0.014 * STUDS, (0.34 * sc) * STUDS, (0.14 * sc) * STUDS),
			bodyCF
				* CFrame.new(0, (-0.12 * sc) * STUDS, (-0.94 * d.dirZ * sc) * STUDS)
				* CFrame.Angles(math.rad(18 * d.dirZ), 0, 0),
			SchoolPalette.Exterior.DolphinDark,
			mat,
			false
		)
		-- Dorsal fin
		MapUtils.makePart(
			mural,
			"DolphinDorsal_" .. tostring(idx),
			Vector3.new(0.014 * STUDS, (0.24 * sc) * STUDS, (0.22 * sc) * STUDS),
			bodyCF
				* CFrame.new(0, (0.22 * sc) * STUDS, (-0.08 * d.dirZ * sc) * STUDS)
				* CFrame.Angles(math.rad(-25 * d.dirZ), 0, 0),
			SchoolPalette.Exterior.DolphinDark,
			mat,
			false
		)
		-- Pectoral flipper
		MapUtils.makePart(
			mural,
			"DolphinFlipper_" .. tostring(idx),
			Vector3.new(0.014 * STUDS, (0.22 * sc) * STUDS, (0.14 * sc) * STUDS),
			bodyCF
				* CFrame.new(0, (-0.22 * sc) * STUDS, (0.14 * d.dirZ * sc) * STUDS)
				* CFrame.Angles(math.rad(28 * d.dirZ), 0, 0),
			SchoolPalette.Exterior.DolphinDark,
			mat,
			false
		)
		-- White belly stripe (slightly prouder X so zero Z-fighting against dark body)
		MapUtils.makePart(
			mural,
			"DolphinBelly_" .. tostring(idx),
			Vector3.new(0.012 * STUDS, (0.13 * sc) * STUDS, (0.94 * sc) * STUDS),
			CFrame.new(bellyX * STUDS, dy * STUDS, dz * STUDS)
				* CFrame.Angles(pitch, 0, 0)
				* CFrame.new(0, (-0.10 * sc) * STUDS, (0.04 * d.dirZ * sc) * STUDS),
			SchoolPalette.Exterior.SignBackground,
			mat,
			false
		)
	end

	-- Tiny striped reef fish (black-and-white angelfish & orange clownfish, photos 000816 & 000822)
	local fishList = {
		{
			frac = 0.08,
			yOff = 0.88,
			body = SchoolPalette.Exterior.SignBackground,
			stripe = SchoolPalette.Exterior.DolphinDark,
		},
		{
			frac = 0.13,
			yOff = 0.72,
			body = SchoolPalette.Exterior.SignBackground,
			stripe = SchoolPalette.Exterior.DolphinDark,
		},
		{
			frac = 0.44,
			yOff = 0.74,
			body = SchoolPalette.SportEquipment.ConeOrange,
			stripe = SchoolPalette.Exterior.SignBackground,
		},
		{
			frac = 0.48,
			yOff = 0.60,
			body = SchoolPalette.SportEquipment.ConeOrange,
			stripe = SchoolPalette.Exterior.SignBackground,
		},
		{
			frac = 0.88,
			yOff = 0.84,
			body = SchoolPalette.Exterior.SignBackground,
			stripe = SchoolPalette.Exterior.DolphinDark,
		},
	}
	for idx, f in ipairs(fishList) do
		local fz = z1 + spanZ * f.frac
		local fy = baseY + f.yOff
		MapUtils.makeBoxM(
			mural,
			"FishBody_" .. tostring(idx),
			dolphinX - 0.006,
			fz - 0.13,
			dolphinX + 0.006,
			fz + 0.13,
			fy - 0.08,
			0.16,
			f.body,
			mat,
			false
		)
		MapUtils.makeBoxM(
			mural,
			"FishTail_" .. tostring(idx),
			dolphinX - 0.005,
			fz - 0.21,
			dolphinX + 0.005,
			fz - 0.13,
			fy - 0.10,
			0.20,
			f.stripe,
			mat,
			false
		)
		MapUtils.makeBoxM(
			mural,
			"FishStripe_" .. tostring(idx),
			bellyX - 0.004,
			fz - 0.03,
			bellyX + 0.004,
			fz + 0.03,
			fy - 0.08,
			0.16,
			f.stripe,
			mat,
			false
		)
	end
end

-- Perpustakaan Tunas Ilmu (sayap_selatan, photos 000809, 000816, 000822):
-- Elevated 0.65 m, vivid lime exterior + soft light-green East gable with bold "SD CIMPON",
-- underwater ocean dolphin mural on lower 2.2 m of East wall, arched canopy, 4 North steps, lime interior.
local function buildLibrary(parent: Folder, denah: any)
	local z = getZone(denah, "sayap_selatan")
	local zm = z.meters
	local elev = z.floor_elevation_m or DEFAULT_ELEV
	local h = z.height_m
	local model = makeZoneModel(parent, z)

	local extColor = SchoolPalette.Exterior.VividLimeWall
	local eastUpperColor = SchoolPalette.Exterior.MintWall
	local intColor = SchoolPalette.Interior.LibraryWallLimeGreen
	local frontWallZ = zm.z_min + LIBRARY_PORCH_M

	MapUtils.makeBoxM(
		model,
		"Plinth",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		0,
		elev - SLAB_H,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"FloorCeramic",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		elev - SLAB_H,
		SLAB_H,
		SchoolPalette.Interior.FloorCreamCeramic,
		SchoolPalette.Materials.Ceramic,
		true
	)

	-- North front wall (entrance faces -Z courtyard)
	local doorX = zm.center_x_m
	makeWallAlongXWithOpenings(
		model,
		"NorthWall",
		frontWallZ,
		zm.x_min,
		zm.x_max,
		elev,
		h,
		false,
		extColor,
		intColor,
		doorX,
		1.35,
		{
			{ centerX = zm.x_min + 2.00, widthM = 1.85, sillM = 0.90, heightM = 1.38 },
			{ centerX = zm.x_max - 2.00, widthM = 1.85, sillM = 0.90, heightM = 1.38 },
		}
	)
	makeOpenDoorLeaf(
		model,
		"DoorLeaf",
		Vector3.new(doorX - 0.62, elev, frontWallZ + 0.14),
		1.35,
		DOOR_H,
		12
	)

	-- South wall
	makeWallAlongXWithOpenings(
		model,
		"SouthWall",
		zm.z_max - HALF_WALL_T,
		zm.x_min,
		zm.x_max,
		elev,
		h,
		true,
		extColor,
		intColor,
		nil,
		nil,
		{
			{ centerX = zm.x_min + 2.40, widthM = 1.85, sillM = 0.95, heightM = 1.30 },
			{ centerX = zm.x_max - 2.40, widthM = 1.85, sillM = 0.95, heightM = 1.30 },
		}
	)
	-- West wall
	makeWallAlongZWithOpenings(
		model,
		"WestWall",
		zm.x_min + HALF_WALL_T,
		frontWallZ,
		zm.z_max,
		elev,
		h,
		false,
		extColor,
		intColor,
		nil,
		nil,
		{ { centerZ = (frontWallZ + zm.z_max) / 2, widthM = 2.00, sillM = 0.95, heightM = 1.32 } }
	)

	-- SOLID East wall facing road (soft light-green upper gable wall + underwater ocean dolphin mural)
	makeWallAlongZ(
		model,
		"EastWall",
		zm.x_max - HALF_WALL_T,
		frontWallZ,
		zm.z_max,
		elev,
		h,
		true,
		eastUpperColor,
		intColor,
		false
	)

	-- Underwater ocean dolphin mural covering lower 2.2 m of East exterior wall
	addOceanMuralOnEastWall(model, zm.x_max, frontWallZ + 0.08, zm.z_max - 0.08, elev, 2.20)

	-- Large bold "SD CIMPON" text painted on upper East wall facing the road (photos 000809 & 000816)
	MapUtils.makeSign(
		model,
		"RoadSignEast",
		Vector3.new(0.03 * STUDS, 0.85 * STUDS, 5.10 * STUDS),
		CFrame.new(
			(zm.x_max + 0.025) * STUDS,
			(elev + 2.86) * STUDS,
			((frontWallZ + zm.z_max) / 2) * STUDS
		),
		eastUpperColor,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		"SD CIMPON",
		Enum.NormalId.Right,
		Enum.Font.GothamBlack
	)

	makeCeilingWithGrid(model, "Ceiling", zm.x_min, frontWallZ, zm.x_max, zm.z_max, elev + h - 0.12)
	MapUtils.makeBoxM(
		model,
		"PorchCeiling",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		frontWallZ,
		elev + h - 0.12,
		0.12,
		SchoolPalette.Interior.CeilingEternitWhite,
		SchoolPalette.Materials.Ceiling,
		true
	)

	-- Vivid lime porch columns with batik strip
	makeTerracePillar(
		model,
		"PorchPillarW",
		zm.x_min + 0.22,
		zm.z_min + 0.20,
		elev,
		h - 0.12,
		extColor,
		true
	)
	makeTerracePillar(
		model,
		"PorchPillarMidW",
		doorX - 1.45,
		zm.z_min + 0.20,
		elev,
		h - 0.12,
		extColor,
		true
	)
	makeTerracePillar(
		model,
		"PorchPillarMidE",
		doorX + 1.45,
		zm.z_min + 0.20,
		elev,
		h - 0.12,
		extColor,
		true
	)
	makeTerracePillar(
		model,
		"PorchPillarE",
		zm.x_max - 0.22,
		zm.z_min + 0.20,
		elev,
		h - 0.12,
		extColor,
		true
	)

	-- Arched canopy over North entrance porch
	local canopyR = 1.65
	local canopyCenterY = elev + h - 0.35
	local archZ1 = zm.z_min - 0.65
	local archZ2 = zm.z_min + 0.65
	local segs = 9
	for s = 1, segs do
		local t1 = (s - 1) / segs
		local t2 = s / segs
		local tm = (t1 + t2) / 2
		local a1 = math.pi * (1 - t1)
		local a2 = math.pi * (1 - t2)
		local x1a = doorX + math.cos(a1) * canopyR
		local y1a = canopyCenterY + math.sin(a1) * (canopyR * 0.42)
		local x2a = doorX + math.cos(a2) * canopyR
		local y2a = canopyCenterY + math.sin(a2) * (canopyR * 0.42)
		local segLen = math.sqrt((x2a - x1a) ^ 2 + (y2a - y1a) ^ 2) + 0.08
		local tilt = math.atan2(y2a - y1a, x2a - x1a)
		MapUtils.makePart(
			model,
			"ArchCanopy_" .. tostring(s),
			Vector3.new(segLen * STUDS, 0.16 * STUDS, (archZ2 - archZ1) * STUDS),
			CFrame.new(
				(doorX + math.cos(math.pi * (1 - tm)) * canopyR) * STUDS,
				(canopyCenterY + math.sin(math.pi * (1 - tm)) * (canopyR * 0.42)) * STUDS,
				((archZ1 + archZ2) / 2) * STUDS
			) * CFrame.Angles(0, 0, tilt),
			SchoolPalette.Exterior.CanopyMint,
			SchoolPalette.Materials.Wall,
			true
		)
	end

	-- Sign facing North onto courtyard
	MapUtils.makeSign(
		model,
		"LibrarySignNorth",
		Vector3.new(2.90 * STUDS, 0.42 * STUDS, 0.08 * STUDS),
		CFrame.new(doorX * STUDS, (elev + DOOR_H + 0.42) * STUDS, (zm.z_min - 0.62) * STUDS),
		SchoolPalette.Exterior.SignBackground,
		SchoolPalette.Exterior.SignTextBlue,
		"PERPUSTAKAAN TUNAS ILMU",
		Enum.NormalId.Front
	)

	-- 4 dark grey concrete steps with side cheeks on North entrance
	makeStairsWithCheeks(
		model,
		"StairsNorth",
		Vector3.new(doorX, 0, zm.z_min - 1.15),
		2.55,
		1.15,
		elev,
		DEFAULT_STEPS,
		Vector3.new(0, 0, 1)
	)

	-- Terracotta gable roof (ridge East-West)
	local pitchH = 1.95
	local eaveY = elev + h
	MapUtils.makeGableRoof(
		model,
		"Roof",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		eaveY,
		pitchH,
		0.45,
		false,
		SchoolPalette.Exterior.RoofTerracotta,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)
	addGableEnds(
		model,
		"Gable",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		eaveY,
		pitchH,
		false,
		extColor,
		SchoolPalette.Materials.Wall,
		eastUpperColor
	)

	-- 3 dark attic louver vent slots high in East gable triangle (visible in photo 000809)
	for v = -1, 1 do
		local vz = zm.center_z_m + v * 0.48
		local vh = if v == 0 then 0.56 else 0.36
		MapUtils.makeBoxM(
			model,
			"EastGableVent_" .. tostring(v + 2),
			zm.x_max - 0.01,
			vz - 0.12,
			zm.x_max + 0.03,
			vz + 0.12,
			eaveY + 0.55,
			vh,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			false
		)
	end
end

-- Parkiran Sepeda Selatan (photos 000758 & 000809):
-- Ground-level concrete floor open to North/courtyard, solid Vivid Lime East road wall with
-- 4 horizontal dark ventilation slots, weathered light-grey cement South wall facing ditch with
-- 4 horizontal vents + faded vintage "SELAMAT DATANG / DI SDN CIMPON" text, sloped dark-grey asbestos roof.
local function buildBikeParking(parent: Folder, denah: any)
	local z = getZone(denah, "parkiran_sepeda")
	local zm = z.meters
	local h = z.height_m
	local model = makeZoneModel(parent, z)

	local northRoofY = h + 0.28
	local southRoofY = h - 0.22

	-- Ground-level concrete floor
	MapUtils.makeBoxM(
		model,
		"FloorConcrete",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		0,
		0.06,
		SchoolPalette.Courtyard.ParkingConcrete,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- East road-facing wall: SOLID Vivid Lime Green with 4 crisp horizontal dark ventilation slots (photo 000809)
	local eastWallX = zm.x_max - HALF_WALL_T
	local eastWallH = southRoofY
	local slotBotY = 1.72
	local slotTopY = 1.84
	local slotCount = 4

	-- Lower solid lime wall below slots
	MapUtils.makeBoxM(
		model,
		"EastWallLower",
		eastWallX - HALF_WALL_T,
		zm.z_min,
		eastWallX + HALF_WALL_T,
		zm.z_max,
		0.06,
		slotBotY - 0.06,
		SchoolPalette.Exterior.VividLimeWall,
		SchoolPalette.Materials.Wall,
		true
	)
	-- Upper solid lime wall above slots
	MapUtils.makeBoxM(
		model,
		"EastWallUpper",
		eastWallX - HALF_WALL_T,
		zm.z_min,
		eastWallX + HALF_WALL_T,
		zm.z_max,
		slotTopY,
		eastWallH - slotTopY,
		SchoolPalette.Exterior.VividLimeWall,
		SchoolPalette.Materials.Wall,
		true
	)
	-- Triangular lime infill closing the pitch gap under the sloped asbestos roof on the East wall
	makeWedgeM(
		model,
		"EastWallPitchFill",
		eastWallX,
		zm.center_z_m,
		eastWallH,
		WALL_T,
		zm.depth_m,
		northRoofY - southRoofY,
		Vector3.new(0, 0, -1),
		SchoolPalette.Exterior.VividLimeWall,
		SchoolPalette.Materials.Wall,
		true
	)
	-- 4 horizontal dark ventilation slots + lime piers between them
	local marginZ = 0.42
	local usableZ = zm.depth_m - marginZ * 2
	local slotLen = 0.48
	local pierGap = (usableZ - slotCount * slotLen) / (slotCount - 1)
	local cursorZ = zm.z_min
	for s = 1, slotCount do
		local sa = zm.z_min + marginZ + (s - 1) * (slotLen + pierGap)
		local sb = sa + slotLen
		if sa - cursorZ > 0.02 then
			MapUtils.makeBoxM(
				model,
				"EastWallPier_" .. tostring(s),
				eastWallX - HALF_WALL_T,
				cursorZ,
				eastWallX + HALF_WALL_T,
				sa,
				slotBotY,
				slotTopY - slotBotY,
				SchoolPalette.Exterior.VividLimeWall,
				SchoolPalette.Materials.Wall,
				true
			)
		end
		-- Dark recessed vent backing inside slot so the 4 horizontal slots read starkly from road
		MapUtils.makeBoxM(
			model,
			"EastVentShadow_" .. tostring(s),
			eastWallX - 0.03,
			sa,
			eastWallX + 0.03,
			sb,
			slotBotY,
			slotTopY - slotBotY,
			SchoolPalette.Exterior.FenceBlackTrim,
			SchoolPalette.Materials.Plinth,
			false
		)
		cursorZ = sb
	end
	if zm.z_max - cursorZ > 0.02 then
		MapUtils.makeBoxM(
			model,
			"EastWallPier_End",
			eastWallX - HALF_WALL_T,
			cursorZ,
			eastWallX + HALF_WALL_T,
			zm.z_max,
			slotBotY,
			slotTopY - slotBotY,
			SchoolPalette.Exterior.VividLimeWall,
			SchoolPalette.Materials.Wall,
			true
		)
	end

	-- South wall facing irrigation ditch: weathered light-grey cement + 4 top vents + faded welcome text (photo 000809)
	local southWallZ = zm.z_max - HALF_WALL_T
	local southSlotBot = 1.88
	local southSlotTop = 1.98
	local weatheredCol = SchoolPalette.Exterior.WeatheredWallGrey
	local weatheredMat = SchoolPalette.Materials.Plinth

	-- Lower weathered wall below vents
	MapUtils.makeBoxM(
		model,
		"SouthWallLower",
		zm.x_min,
		southWallZ - HALF_WALL_T,
		zm.x_max - WALL_T,
		southWallZ + HALF_WALL_T,
		0.06,
		southSlotBot - 0.06,
		weatheredCol,
		weatheredMat,
		true
	)
	-- Weathered dark moss/water-stain base band along bottom of south wall
	MapUtils.makeBoxM(
		model,
		"SouthWallWeatherBase",
		zm.x_min,
		zm.z_max,
		zm.x_max - WALL_T,
		zm.z_max + 0.018,
		0.06,
		0.46,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		weatheredMat,
		false
	)
	-- Upper weathered wall above vents
	MapUtils.makeBoxM(
		model,
		"SouthWallUpper",
		zm.x_min,
		southWallZ - HALF_WALL_T,
		zm.x_max - WALL_T,
		southWallZ + HALF_WALL_T,
		southSlotTop,
		southRoofY - southSlotTop,
		weatheredCol,
		weatheredMat,
		true
	)
	-- 4 small horizontal vents near top of South wall
	local sSpanX = zm.width_m - WALL_T
	local sMarginX = 1.15
	local sSlotW = 0.56
	local sGapX = (sSpanX - sMarginX * 2 - 4 * sSlotW) / 3
	local cursorX = zm.x_min
	for s = 1, 4 do
		local sa = zm.x_min + sMarginX + (s - 1) * (sSlotW + sGapX)
		local sb = sa + sSlotW
		if sa - cursorX > 0.02 then
			MapUtils.makeBoxM(
				model,
				"SouthWallPier_" .. tostring(s),
				cursorX,
				southWallZ - HALF_WALL_T,
				sa,
				southWallZ + HALF_WALL_T,
				southSlotBot,
				southSlotTop - southSlotBot,
				weatheredCol,
				weatheredMat,
				true
			)
		end
		MapUtils.makeBoxM(
			model,
			"SouthVentShadow_" .. tostring(s),
			sa,
			southWallZ - 0.03,
			sb,
			southWallZ + 0.03,
			southSlotBot,
			southSlotTop - southSlotBot,
			SchoolPalette.Exterior.FenceBlackTrim,
			weatheredMat,
			false
		)
		cursorX = sb
	end
	if (zm.x_max - WALL_T) - cursorX > 0.02 then
		MapUtils.makeBoxM(
			model,
			"SouthWallPier_End",
			cursorX,
			southWallZ - HALF_WALL_T,
			zm.x_max - WALL_T,
			southWallZ + HALF_WALL_T,
			southSlotBot,
			southSlotTop - southSlotBot,
			weatheredCol,
			weatheredMat,
			true
		)
	end

	-- Faded vintage "SELAMAT DATANG / DI SDN CIMPON" painted directly on South exterior wall (photo 000809)
	local signW = math.min(6.40, sSpanX - 0.90)
	local signH = 1.12
	local southSignBoard = MapUtils.makePart(
		model,
		"SouthWelcomeWallText",
		Vector3.new(signW * STUDS, signH * STUDS, 0.02 * STUDS),
		CFrame.new(
			((zm.x_min + zm.x_max - WALL_T) / 2) * STUDS,
			1.22 * STUDS,
			(zm.z_max + 0.016) * STUDS
		),
		weatheredCol,
		weatheredMat,
		false
	)
	local sGui = Instance.new("SurfaceGui")
	sGui.Face = Enum.NormalId.Back
	sGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sGui.PixelsPerStud = 35
	sGui.AlwaysOnTop = false
	sGui.Parent = southSignBoard

	local line1 = Instance.new("TextLabel")
	line1.Name = "Line1"
	line1.Size = UDim2.fromScale(0.94, 0.46)
	line1.Position = UDim2.fromScale(0.03, 0.04)
	line1.BackgroundTransparency = 1
	line1.Text = "SELAMAT DATANG"
	line1.TextColor3 = SchoolPalette.Exterior.FadedRedText
	line1.TextScaled = true
	line1.Font = Enum.Font.GothamBlack
	line1.Parent = sGui

	local line2 = Instance.new("TextLabel")
	line2.Name = "Line2"
	line2.Size = UDim2.fromScale(0.90, 0.44)
	line2.Position = UDim2.fromScale(0.05, 0.50)
	line2.BackgroundTransparency = 1
	line2.Text = "DI SDN CIMPON"
	line2.TextColor3 = Color3.fromRGB(72, 102, 130)
	line2.TextScaled = true
	line2.Font = Enum.Font.GothamBlack
	line2.Parent = sGui

	-- Low protective wheel curb on West end (North side stays fully open to roll bikes in!)
	MapUtils.makeBoxM(
		model,
		"CurbWest",
		zm.x_min,
		zm.z_min,
		zm.x_min + 0.16,
		zm.z_max - WALL_T,
		0.06,
		0.14,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Slim support posts along the open North edge & West corner holding up the roof
	local northPostXs =
		{ zm.x_min + 0.16, zm.x_min + zm.width_m * 0.35, zm.x_min + zm.width_m * 0.68 }
	for idx, px in ipairs(northPostXs) do
		MapUtils.makeBoxM(
			model,
			"NorthPost_" .. tostring(idx),
			px - 0.07,
			zm.z_min + 0.08,
			px + 0.07,
			zm.z_min + 0.22,
			0.06,
			northRoofY - 0.06,
			SchoolPalette.Mushola.TowerSteel,
			SchoolPalette.Materials.Iron,
			true
		)
	end
	MapUtils.makeBoxM(
		model,
		"BeamNorth",
		zm.x_min,
		zm.z_min + 0.10,
		zm.x_max,
		zm.z_min + 0.22,
		northRoofY - 0.10,
		0.11,
		SchoolPalette.Mushola.TowerSteel,
		SchoolPalette.Materials.Iron,
		false
	)

	-- Sloped dark-grey corrugated asbestos roof pitching softly southward (photo 000809)
	local roofRise = northRoofY - southRoofY
	local roofSpanZ = zm.depth_m + 0.55
	local roofSlopeLen = math.sqrt(roofSpanZ * roofSpanZ + roofRise * roofRise)
	local roofAngle = math.atan2(roofRise, roofSpanZ)
	local roofMidY = (northRoofY + southRoofY) / 2 + 0.06

	MapUtils.makePart(
		model,
		"AsbestosRoof",
		Vector3.new((zm.width_m + 0.45) * STUDS, 0.09 * STUDS, roofSlopeLen * STUDS),
		CFrame.new(zm.center_x_m * STUDS, roofMidY * STUDS, (zm.center_z_m + 0.04) * STUDS)
			* CFrame.Angles(roofAngle, 0, 0),
		SchoolPalette.Exterior.AsbestosGrey,
		SchoolPalette.Materials.Plinth,
		true
	)
	-- Subtle corrugated asbestos ribs running North-South along roof
	local ribX = zm.x_min - 0.10
	local ribIdx = 0
	while ribX < zm.x_max + 0.12 do
		ribIdx += 1
		MapUtils.makePart(
			model,
			"AsbestosRib_" .. tostring(ribIdx),
			Vector3.new(0.08 * STUDS, 0.032 * STUDS, (roofSlopeLen - 0.04) * STUDS),
			CFrame.new(ribX * STUDS, (roofMidY + 0.055) * STUDS, (zm.center_z_m + 0.04) * STUDS)
				* CFrame.Angles(roofAngle, 0, 0),
			SchoolPalette.Exterior.StairConcreteRiser,
			SchoolPalette.Materials.Plinth,
			false
		)
		ribX += 0.42
	end
end

function SchoolBuilder.build(parent: Folder, denah: any)
	local schoolFolder = MapUtils.ensureFolder(parent, "SchoolBuildings")

	buildWestWing(schoolFolder, "SayapBaratUtara", denah, {
		"ruang_alat_olahraga",
		"kelas_3",
		"kelas_4",
		"kelas_5",
	})

	buildWestWing(schoolFolder, "SayapBaratSelatan", denah, {
		"ruang_guru",
		"kelas_6",
		"kelas_2",
		"kelas_1",
	})

	buildSelasarTengah(schoolFolder, denah)
	buildBackArea(schoolFolder, denah)
	-- Note: bangunan_utara is Rumah Tetangga Utara (exterior_only), built by NeighborhoodBuilder
	buildMushola(schoolFolder, denah)
	buildLibrary(schoolFolder, denah)
	buildBikeParking(schoolFolder, denah)
end

return SchoolBuilder
