--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local STUDS = Config.STUDS_PER_METER
local WALL_T = 0.18
local HALF_WALL_T = WALL_T / 2
local BASEBOARD_H = 0.40
local BASEBOARD_OUT = 0.025
local SLAB_H = 0.08
local DOOR_W = 1.10
local DOOR_H = 2.15
local TERRACE_DEPTH_M = 1.20
local MUSHOLA_EAST_VERANDA_M = 1.40
local MUSHOLA_SOUTH_VERANDA_M = 1.00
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
	material: Enum.Material
): WedgePart
	local dir = Vector3.new(flatDir.X, 0, flatDir.Z).Unit
	local right = Vector3.new(dir.Z, 0, -dir.X)
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Anchored = true
	w.CanCollide = false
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
	material: Enum.Material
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
		for _, side in ipairs({ { tag = "West", x = x1 + t / 2 }, { tag = "East", x = x2 - t / 2 } }) do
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
				color,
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
				color,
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
	-- Build sorted list of openings along Z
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
			-- Door wood frame (non-colliding thin trim)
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
			-- Sill wall below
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
			-- Header wall above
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

-- Terrace column with dark charcoal collar and green patterned mid-bands (photo 10)
local function makeTerracePillar(
	parent: Instance,
	name: string,
	cxM: number,
	czM: number,
	baseYM: number,
	heightM: number,
	bodyColor: Color3?
)
	local colSize = 0.28
	local half = colSize / 2
	MapUtils.makeBoxM(
		parent,
		name,
		cxM - half,
		czM - half,
		cxM + half,
		czM + half,
		baseYM,
		heightM,
		bodyColor or SchoolPalette.Exterior.TerracePillarWhite,
		SchoolPalette.Materials.Wall,
		true
	)
	-- Plinth base collar
	local baseHalf = 0.17
	MapUtils.makeBoxM(
		parent,
		name .. "_Collar",
		cxM - baseHalf,
		czM - baseHalf,
		cxM + baseHalf,
		czM + baseHalf,
		baseYM,
		0.24,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		false
	)
	-- Patterned dark green accent bands
	local bandHalf = 0.155
	if heightM > 1.8 then
		MapUtils.makeBoxM(
			parent,
			name .. "_Band1",
			cxM - bandHalf,
			czM - bandHalf,
			cxM + bandHalf,
			czM + bandHalf,
			baseYM + 0.92,
			0.16,
			SchoolPalette.Exterior.PillarPatternStripe,
			SchoolPalette.Materials.Wall,
			false
		)
		MapUtils.makeBoxM(
			parent,
			name .. "_Band2",
			cxM - bandHalf,
			czM - bandHalf,
			cxM + bandHalf,
			czM + bandHalf,
			baseYM + 1.20,
			0.16,
			SchoolPalette.Exterior.PillarPatternStripe,
			SchoolPalette.Materials.Wall,
			false
		)
	end
end

-- Interior eternit ceiling slab with simple wooden batten grid lines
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

-- Shared interior partition wall along X between two adjacent wing rooms
-- `hasWoodOpening`: builds iconic wood-framed rectangular opening (photo 07)
local function makeWingPartitionWall(
	parent: Instance,
	name: string,
	wallZ: number,
	x1: number,
	x2: number,
	baseY: number,
	heightM: number,
	colorNorth: Color3,
	colorSouth: Color3,
	hasWoodOpening: boolean
)
	if not hasWoodOpening then
		makeWallAlongX(
			parent,
			name,
			wallZ,
			x1,
			x2,
			baseY,
			heightM,
			true,
			colorSouth,
			colorNorth,
			false
		)
		return
	end

	local openW = math.min(2.60, (x2 - x1) - 1.60)
	local openH = 2.15
	local cx = (x1 + x2) / 2
	local oa = cx - openW / 2
	local ob = cx + openW / 2

	makeWallAlongX(
		parent,
		name .. "_W",
		wallZ,
		x1,
		oa,
		baseY,
		heightM,
		true,
		colorSouth,
		colorNorth,
		false
	)
	makeWallAlongX(
		parent,
		name .. "_E",
		wallZ,
		ob,
		x2,
		baseY,
		heightM,
		true,
		colorSouth,
		colorNorth,
		false
	)
	makeWallAlongX(
		parent,
		name .. "_Top",
		wallZ,
		oa,
		ob,
		baseY + openH,
		heightM - openH,
		true,
		colorSouth,
		colorNorth,
		false
	)

	-- Thick brown wood frame around partition opening
	local trim = 0.09
	local frameD = WALL_T + 0.08
	local wood = SchoolPalette.Interior.PartitionWoodFrame
	MapUtils.makeBoxM(
		parent,
		name .. "_FrameW",
		oa,
		wallZ - frameD / 2,
		oa + trim,
		wallZ + frameD / 2,
		baseY,
		openH,
		wood,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_FrameE",
		ob - trim,
		wallZ - frameD / 2,
		ob,
		wallZ + frameD / 2,
		baseY,
		openH,
		wood,
		SchoolPalette.Materials.Wood,
		false
	)
	MapUtils.makeBoxM(
		parent,
		name .. "_FrameTop",
		oa,
		wallZ - frameD / 2,
		ob,
		wallZ + frameD / 2,
		baseY + openH - trim,
		trim,
		wood,
		SchoolPalette.Materials.Wood,
		false
	)
end

-- Build either Sayap Barat Utara or Sayap Barat Selatan
local function buildWestWing(
	parent: Folder,
	wingName: string,
	denah: any,
	orderedIds: { string },
	partitionOpenAfter: { [string]: boolean }
)
	local wingFolder = MapUtils.ensureFolder(parent, wingName)
	local firstZone = getZone(denah, orderedIds[1])
	local lastZone = getZone(denah, orderedIds[#orderedIds])

	local xMin = firstZone.meters.x_min
	local xMax = firstZone.meters.x_max
	local frontWallX = xMax - TERRACE_DEPTH_M
	local zStart = firstZone.meters.z_min
	local zEnd = lastZone.meters.z_max
	local elev = firstZone.floor_elevation_m or 0.75
	local wallH = firstZone.height_m
	local extColor = SchoolPalette.Exterior.MintWall

	for i, id in ipairs(orderedIds) do
		local z = getZone(denah, id)
		local zm = z.meters
		local model = makeZoneModel(wingFolder, z)
		local intColor = if id == "ruang_guru"
			then SchoolPalette.Interior.OfficeWallCream
			elseif i % 2 == 0 then SchoolPalette.Interior.ClassroomWallLeafGreen
			else SchoolPalette.Interior.ClassroomWallPaleMint

		-- Dark charcoal elevated concrete plinth (0 .. elev - SLAB_H)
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
		-- Cream large-ceramic floor slab (both interior room and east terrace)
		MapUtils.makeBoxM(
			model,
			"FloorCeramic",
			zm.x_min,
			zm.z_min,
			zm.x_max - 0.14,
			zm.z_max,
			elev - SLAB_H,
			SLAB_H,
			SchoolPalette.Interior.FloorCreamCeramic,
			SchoolPalette.Materials.Ceramic,
			true
		)

		-- Subtle terrace edge nosing stripe (flush beside ceramic slab)
		MapUtils.makeBoxM(
			model,
			"TerraceEdge",
			zm.x_max - 0.14,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			elev - SLAB_H,
			SLAB_H,
			SchoolPalette.Exterior.StairConcreteTread,
			SchoolPalette.Materials.Stair,
			true
		)

		-- Outer room shell: East front wall (with doorway + windows) and West back wall (with windows)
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
			-- Small storage room (ruang_alat_olahraga)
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
			elev,
			wallH,
			true,
			extColor,
			intColor,
			doorZ,
			doorWidth,
			eastWindows
		)
		-- Swung-open wood door leaf (swings inward toward west/north so doorway stays clear)
		makeOpenDoorLeaf(
			model,
			"DoorLeaf",
			Vector3.new(frontWallX - 0.14, elev, doorZ - doorWidth / 2 + 0.05),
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
			elev,
			wallH,
			false,
			extColor,
			intColor,
			nil,
			nil,
			westWindows
		)

		-- End exterior walls on the very first and last room of the wing
		if i == 1 then
			makeWallAlongX(
				model,
				"NorthEndWall",
				zm.z_min + HALF_WALL_T,
				zm.x_min,
				frontWallX,
				elev,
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
				elev,
				wallH,
				true,
				extColor,
				intColor,
				true
			)
		end

		-- Eternit ceiling + grid inside the room (and smooth underside over terrace)
		makeCeilingWithGrid(
			model,
			"Ceiling",
			zm.x_min,
			zm.z_min,
			frontWallX,
			zm.z_max,
			elev + wallH - 0.12
		)
		MapUtils.makeBoxM(
			model,
			"TerraceCeiling",
			frontWallX,
			zm.z_min,
			zm.x_max,
			zm.z_max,
			elev + wallH - 0.12,
			0.12,
			SchoolPalette.Interior.CeilingEternitWhite,
			SchoolPalette.Materials.Ceiling,
			true
		)

		-- Terrace pillar(s) along East courtyard edge with patterned stripe accents
		local pillarX = zm.x_max - 0.16
		local pillarColor = if i % 2 == 0
			then SchoolPalette.Exterior.TerracePillarMint
			else SchoolPalette.Exterior.TerracePillarWhite
		if i == 1 then
			makeTerracePillar(
				model,
				"Pillar_Start",
				pillarX,
				zm.z_min + 0.18,
				elev,
				wallH - 0.12,
				pillarColor
			)
		end
		makeTerracePillar(
			model,
			"Pillar_End",
			pillarX,
			zm.z_max - 0.18,
			elev,
			wallH - 0.12,
			pillarColor
		)

		-- Concrete/ceramic stairs rising West from courtyard (y=0) onto elevated terrace (y=elev)
		local stairWidth = if id == "ruang_guru" then 2.40 else 1.55
		local stairRun = 1.25
		MapUtils.makeStairs(
			model,
			"Stairs",
			Vector3.new(zm.x_max + stairRun, 0, doorZ),
			stairWidth,
			stairRun,
			elev,
			5,
			Vector3.new(-1, 0, 0)
		)

		-- Room plaque above door facing East
		local plaqueLabel = PLAQUE_TEXT[id] or z.label
		MapUtils.makeSign(
			model,
			"DoorPlaque",
			Vector3.new(0.06 * STUDS, 0.34 * STUDS, 1.35 * STUDS),
			CFrame.new((frontWallX + 0.13) * STUDS, (elev + DOOR_H + 0.30) * STUDS, doorZ * STUDS),
			SchoolPalette.Exterior.SignBackground,
			SchoolPalette.Exterior.SignTextBlue,
			plaqueLabel,
			Enum.NormalId.Right
		)

		-- Shared partition wall to next room in the wing
		if i < #orderedIds then
			local nextId = orderedIds[i + 1]
			local nextColor = if nextId == "ruang_guru"
				then SchoolPalette.Interior.OfficeWallCream
				elseif (i + 1) % 2 == 0 then SchoolPalette.Interior.ClassroomWallLeafGreen
				else SchoolPalette.Interior.ClassroomWallPaleMint
			local hasOpen = partitionOpenAfter[id] == true
			makeWingPartitionWall(
				wingFolder,
				"Partition_" .. id .. "_" .. nextId,
				zm.z_max,
				zm.x_min + WALL_T,
				frontWallX - HALF_WALL_T,
				elev,
				wallH - 0.12,
				intColor,
				nextColor,
				hasOpen
			)
		end
	end

	-- Continuous terracotta gable roof spanning the entire wing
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
	-- Continuous front eave fascia beam over pillars
	MapUtils.makeBoxM(
		wingFolder,
		wingName .. "_FasciaEast",
		xMax - 0.24,
		zStart,
		xMax,
		zEnd,
		eaveY - 0.18,
		0.18,
		SchoolPalette.Exterior.MintWallShade,
		SchoolPalette.Materials.Wall,
		false
	)
end

-- Selasar Tengah (level at y=0, ramp west to kantin/dapur, overhead canopy + welcome board)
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

	-- Sloped ramp rising westward from y=0.0 up to back utility y=0.45m (covers kantin door + counter)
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

	-- Corner canopy support pillars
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
				SchoolPalette.Exterior.TerracePillarMint
			)
		end
	end

	-- Lower flat/mono-pitched overhead canopy roof (keeps selasar distinct below wing gables)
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
		SchoolPalette.Exterior.CanopyMint,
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
		SchoolPalette.Exterior.MintWallShade,
		SchoolPalette.Materials.Wall,
		false
	)

	-- Hanging welcome board facing East
	local signSize = Vector3.new(0.10 * STUDS, 0.72 * STUDS, 3.00 * STUDS)
	MapUtils.makeSign(
		model,
		"WelcomeBoard",
		signSize,
		CFrame.new((zm.x_max + 0.34) * STUDS, (h - 0.56) * STUDS, zm.center_z_m * STUDS),
		SchoolPalette.Exterior.SignBackground,
		SchoolPalette.Exterior.SignTextBlue,
		"SELAMAT DATANG\nSD CIMPON BERCERMIN",
		Enum.NormalId.Right
	)
	-- Two short hanger rods
	for _, dz in ipairs({ -1.10, 1.10 }) do
		MapUtils.makeBoxM(
			model,
			"BoardRod",
			zm.x_max + 0.31,
			zm.center_z_m + dz - 0.03,
			zm.x_max + 0.37,
			zm.center_z_m + dz + 0.03,
			h - 0.24,
			0.26,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Iron,
			false
		)
	end
end

-- Back utility row: dapur, kantin, toilet_belakang (elevated 0.45 m)
local function buildBackArea(parent: Folder, denah: any)
	local backFolder = MapUtils.ensureFolder(parent, "AreaBelakang")
	local extColor = SchoolPalette.Exterior.MintWall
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

		-- West exterior wall with vent window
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
		-- North exterior wall with service door + small step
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
		-- East wall backs against kelas_5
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
		-- Sloped mono-pitch roof tilting westward
		local slopeLen = (zm.width_m + 0.55)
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
		-- Sign on North wall facing North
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
		-- North wall shared with dapur (with doorway so staff can pass through)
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
		-- East wall facing selasar_tengah: serving window + open doorway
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
		-- Serving counter shelf protruding slightly eastward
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
		-- West exterior wall with rear doorway/stairs toward sawah path / toilet walkway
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

		-- Sloped mono-pitch roof tilting westward
		local slopeLen = (zm.width_m + 0.55)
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

		-- Sign facing East towards selasar_tengah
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

		-- East back wall against sayap barat selatan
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
		-- North wall shared with kantin (closed side) and South end wall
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

		-- Split into 4 cubicles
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
			-- Simple cubicle door swung slightly inward (east)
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
			-- Walkway support post along west edge
			MapUtils.makeBoxM(
				model,
				"WalkPost_" .. tostring(c),
				zm.x_min + 0.08,
				cz1 + 0.08,
				zm.x_min + 0.24,
				cz1 + 0.24,
				elev,
				h,
				SchoolPalette.Exterior.TerracePillarMint,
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
			SchoolPalette.Exterior.TerracePillarMint,
			SchoolPalette.Materials.Wall,
			true
		)

		-- Access stairs onto the west corridor (North near kantin and South end)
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

		-- Sloped roof over cubicles & west corridor
		local slopeLen = (zm.width_m + 0.65)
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

		-- Sign facing West along corridor + small sign near North entrance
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

-- Bangunan Utara (Gudang / Ruang Pendukung, elevated 0.45 m, light grey roof)
local function buildNorthBuilding(parent: Folder, denah: any)
	local z = getZone(denah, "bangunan_utara")
	local zm = z.meters
	local elev = z.floor_elevation_m or 0.45
	local h = z.height_m
	local model = makeZoneModel(parent, z)
	local extColor = SchoolPalette.Exterior.MintWall
	local intColor = SchoolPalette.Interior.ClassroomWallPaleMint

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

	local doorX = zm.x_min + zm.width_m * 0.34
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
		doorX,
		DOOR_W,
		{ { centerX = zm.x_min + zm.width_m * 0.72, widthM = 1.65, sillM = 1.00, heightM = 1.25 } }
	)
	makeOpenDoorLeaf(
		model,
		"DoorLeaf",
		Vector3.new(doorX - DOOR_W / 2 + 0.05, elev, zm.z_max - 0.14),
		DOOR_W,
		DOOR_H,
		168
	)
	makeWallAlongX(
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
		true
	)
	makeWallAlongZ(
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
		true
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
		nil,
		nil,
		{ { centerZ = zm.center_z_m, widthM = 1.55, sillM = 1.05, heightM = 1.20 } }
	)
	makeCeilingWithGrid(model, "Ceiling", zm.x_min, zm.z_min, zm.x_max, zm.z_max, elev + h - 0.12)

	-- Light grey gable roof
	local pitchH = 1.15
	MapUtils.makeGableRoof(
		model,
		"Roof",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		elev + h,
		pitchH,
		0.40,
		false,
		SchoolPalette.Exterior.RoofNorthLightGrey,
		SchoolPalette.Exterior.StairConcreteTread,
		SchoolPalette.Materials.Roof
	)
	addGableEnds(
		model,
		"Gable",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		elev + h,
		pitchH,
		false,
		extColor,
		SchoolPalette.Materials.Wall
	)

	-- Compact south stairs (3 steps, fits neatly in gap north of ruang_alat_olahraga)
	MapUtils.makeStairs(
		model,
		"StairsSouth",
		Vector3.new(doorX, 0, zm.z_max + 0.84),
		1.50,
		0.84,
		elev,
		3,
		Vector3.new(0, 0, -1)
	)

	MapUtils.makeSign(
		model,
		"DoorPlaque",
		Vector3.new(2.00 * STUDS, 0.34 * STUDS, 0.06 * STUDS),
		CFrame.new(doorX * STUDS, (elev + DOOR_H + 0.30) * STUDS, (zm.z_max + 0.05) * STUDS),
		SchoolPalette.Exterior.SignBackground,
		SchoolPalette.Exterior.SignTextBlue,
		"GUDANG / R. PENDUKUNG",
		Enum.NormalId.Back
	)
end

-- Mushola with bright green walls, open east & south veranda, 2-tier tajug roof + mustaka, water tower
local function buildMushola(parent: Folder, denah: any)
	local z = getZone(denah, "mushola")
	local zm = z.meters
	local elev = z.floor_elevation_m or 0.75
	local h = z.height_m
	local model = makeZoneModel(parent, z)

	local wallColor = SchoolPalette.Mushola.BrightGreenWall
	local roomX1 = zm.x_min
	local roomX2 = zm.x_max - MUSHOLA_EAST_VERANDA_M
	local roomZ1 = zm.z_min
	local roomZ2 = zm.z_max - MUSHOLA_SOUTH_VERANDA_M

	-- Elevated dark charcoal plinth under full mushola + verandas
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

	-- Bright green prayer room walls
	local doorZ = (roomZ1 + roomZ2) / 2
	makeWallAlongZWithOpenings(
		model,
		"EastWall",
		roomX2,
		roomZ1,
		roomZ2,
		elev,
		h,
		true,
		wallColor,
		wallColor,
		doorZ,
		1.25,
		{
			{ centerZ = roomZ1 + 1.35, widthM = 1.25, sillM = 0.85, heightM = 1.35 },
			{ centerZ = roomZ2 - 1.35, widthM = 1.25, sillM = 0.85, heightM = 1.35 },
		}
	)
	makeOpenDoorLeaf(
		model,
		"DoorLeaf",
		Vector3.new(roomX2 - 0.14, elev, doorZ - 0.58),
		1.25,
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
		h,
		false,
		wallColor,
		wallColor,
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
		h,
		false,
		wallColor,
		wallColor,
		nil,
		nil,
		{ { centerX = (roomX1 + roomX2) / 2, widthM = 1.65, sillM = 0.90, heightM = 1.30 } }
	)
	makeWallAlongXWithOpenings(
		model,
		"SouthWall",
		roomZ2,
		roomX1,
		roomX2,
		elev,
		h,
		true,
		wallColor,
		wallColor,
		nil,
		nil,
		{ { centerX = (roomX1 + roomX2) / 2, widthM = 1.85, sillM = 0.85, heightM = 1.35 } }
	)

	makeCeilingWithGrid(model, "Ceiling", roomX1, roomZ1, roomX2, roomZ2, elev + h - 0.12)

	-- Veranda pillars along East and South outer edges
	local eastPX = zm.x_max - 0.18
	local southPZ = zm.z_max - 0.18
	local verandaPositions = {
		{ x = eastPX, z = zm.z_min + 0.18 },
		{ x = eastPX, z = zm.center_z_m },
		{ x = eastPX, z = southPZ },
		{ x = (roomX1 + eastPX) / 2, z = southPZ },
		{ x = zm.x_min + 0.18, z = southPZ },
	}
	for idx, p in ipairs(verandaPositions) do
		makeTerracePillar(model, "VerandaPillar_" .. tostring(idx), p.x, p.z, elev, h, wallColor)
	end

	-- Veranda eave beam
	MapUtils.makeBoxM(
		model,
		"VerandaBeamEast",
		eastPX - 0.14,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		elev + h - 0.20,
		0.20,
		wallColor,
		SchoolPalette.Materials.Wall,
		false
	)
	MapUtils.makeBoxM(
		model,
		"VerandaBeamSouth",
		zm.x_min,
		southPZ - 0.14,
		zm.x_max,
		zm.z_max,
		elev + h - 0.20,
		0.20,
		wallColor,
		SchoolPalette.Materials.Wall,
		false
	)

	-- Stairs facing East (onto east veranda) and South (from courtyard)
	MapUtils.makeStairs(
		model,
		"StairsEast",
		Vector3.new(zm.x_max + 1.25, 0, doorZ),
		1.95,
		1.25,
		elev,
		5,
		Vector3.new(-1, 0, 0)
	)
	MapUtils.makeStairs(
		model,
		"StairsSouth",
		Vector3.new((roomX1 + roomX2) / 2, 0, zm.z_max + 1.25),
		2.15,
		1.25,
		elev,
		5,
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

	-- Two-tier tajug pyramid roof + clerestory gap + silver mustaka spire
	local eaveY = elev + h
	MapUtils.makeTajugTier(
		model,
		"TajugLower",
		zm.center_x_m,
		zm.center_z_m,
		zm.width_m + 0.90,
		zm.depth_m + 0.90,
		eaveY,
		1.55,
		SchoolPalette.Mushola.RoofTerracotta,
		SchoolPalette.Materials.Roof
	)
	-- Clerestory neck between tiers
	MapUtils.makeBoxM(
		model,
		"TajugNeck",
		zm.center_x_m - 1.45,
		zm.center_z_m - 1.60,
		zm.center_x_m + 1.45,
		zm.center_z_m + 1.60,
		eaveY + 1.45,
		0.42,
		SchoolPalette.Mushola.BrightGreenWall,
		SchoolPalette.Materials.Wall,
		false
	)
	MapUtils.makeTajugTier(
		model,
		"TajugUpper",
		zm.center_x_m,
		zm.center_z_m,
		3.85,
		4.20,
		eaveY + 1.80,
		1.85,
		SchoolPalette.Mushola.RoofTerracotta,
		SchoolPalette.Materials.Roof
	)

	-- Silver mustaka finial on peak
	local topY = eaveY + 3.65
	local mustakaBase = MapUtils.makePart(
		model,
		"MustakaBase",
		Vector3.new(0.45 * STUDS, 0.20 * STUDS, 0.45 * STUDS),
		CFrame.new(zm.center_x_m * STUDS, (topY + 0.10) * STUDS, zm.center_z_m * STUDS),
		SchoolPalette.Mushola.MustakaSilver,
		SchoolPalette.Materials.Silver,
		false
	)
	mustakaBase.Shape = Enum.PartType.Cylinder
	mustakaBase.CFrame = CFrame.new(
		zm.center_x_m * STUDS,
		(topY + 0.10) * STUDS,
		zm.center_z_m * STUDS
	) * CFrame.Angles(0, 0, math.rad(90))
	mustakaBase.Size = Vector3.new(0.20 * STUDS, 0.42 * STUDS, 0.42 * STUDS)

	local mustakaOrb = MapUtils.makePart(
		model,
		"MustakaOrb",
		Vector3.new(0.36 * STUDS, 0.36 * STUDS, 0.36 * STUDS),
		CFrame.new(zm.center_x_m * STUDS, (topY + 0.34) * STUDS, zm.center_z_m * STUDS),
		SchoolPalette.Mushola.MustakaSilver,
		SchoolPalette.Materials.Silver,
		false
	)
	mustakaOrb.Shape = Enum.PartType.Ball

	local mustakaSpire = MapUtils.makePart(
		model,
		"MustakaSpire",
		Vector3.new(0.48 * STUDS, 0.10 * STUDS, 0.10 * STUDS),
		CFrame.new(zm.center_x_m * STUDS, (topY + 0.68) * STUDS, zm.center_z_m * STUDS)
			* CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Mushola.MustakaSilver,
		SchoolPalette.Materials.Silver,
		false
	)
	mustakaSpire.Shape = Enum.PartType.Cylinder

	-- Steel frame water tower + blue cylindrical water tank behind NW corner (photo 10)
	local towerFolder = Instance.new("Model")
	towerFolder.Name = "MenaraToren"
	towerFolder.Parent = model

	local tx = zm.x_min - 0.56
	local tz = zm.z_min - 0.48
	local halfSpan = 0.48
	local platY = 4.60
	local legT = 0.10
	local steel = SchoolPalette.Mushola.TowerSteel
	local steelMat = SchoolPalette.Materials.Iron

	for lx = -1, 1, 2 do
		for lz = -1, 1, 2 do
			local legX = tx + lx * halfSpan
			local legZ = tz + lz * halfSpan
			MapUtils.makeBoxM(
				towerFolder,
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
			towerFolder,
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
			towerFolder,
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
			towerFolder,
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
			towerFolder,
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
	-- Platform slab
	MapUtils.makeBoxM(
		towerFolder,
		"Platform",
		tx - halfSpan - 0.10,
		tz - halfSpan - 0.10,
		tx + halfSpan + 0.10,
		tz + halfSpan + 0.10,
		platY,
		0.12,
		steel,
		steelMat,
		true
	)
	-- Blue cylindrical water tank
	local tankH = 1.45
	local tankD = 1.12
	local tank = MapUtils.makePart(
		towerFolder,
		"WaterTankBlue",
		Vector3.new(tankH * STUDS, tankD * STUDS, tankD * STUDS),
		CFrame.new(tx * STUDS, (platY + 0.12 + tankH / 2) * STUDS, tz * STUDS)
			* CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Mushola.WaterTowerBlue,
		SchoolPalette.Materials.Wall,
		true
	)
	tank.Shape = Enum.PartType.Cylinder
	local tankCap = MapUtils.makePart(
		towerFolder,
		"WaterTankCap",
		Vector3.new(0.14 * STUDS, (tankD + 0.08) * STUDS, (tankD + 0.08) * STUDS),
		CFrame.new(tx * STUDS, (platY + 0.12 + tankH + 0.05) * STUDS, tz * STUDS)
			* CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Mushola.WaterTowerBlue,
		SchoolPalette.Materials.Wall,
		false
	)
	tankCap.Shape = Enum.PartType.Cylinder
end

-- Perpustakaan Tunas Ilmu (sayap_selatan): elevated 0.75 m, arched mint canopy north entrance,
-- lime-green interior, blue east mural strip facing road
local function buildLibrary(parent: Folder, denah: any)
	local z = getZone(denah, "sayap_selatan")
	local zm = z.meters
	local elev = z.floor_elevation_m or 0.75
	local h = z.height_m
	local model = makeZoneModel(parent, z)

	local extColor = SchoolPalette.Exterior.MintWall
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
	-- East wall facing main road (with blue mural strip + SD CIMPON signage)
	makeWallAlongZWithOpenings(
		model,
		"EastWall",
		zm.x_max - HALF_WALL_T,
		frontWallZ,
		zm.z_max,
		elev,
		h,
		true,
		extColor,
		intColor,
		nil,
		nil,
		{ { centerZ = (frontWallZ + zm.z_max) / 2, widthM = 2.00, sillM = 1.20, heightM = 1.15 } }
	)
	-- Iconic blue mural strip along East exterior wall facing road
	MapUtils.makeBoxM(
		model,
		"EastMuralBlue",
		zm.x_max - 0.01,
		frontWallZ + 0.15,
		zm.x_max + 0.04,
		zm.z_max - 0.15,
		elev + 0.40,
		0.78,
		SchoolPalette.Exterior.MuralBlue,
		SchoolPalette.Materials.Wall,
		false
	)
	MapUtils.makeSign(
		model,
		"RoadSignEast",
		Vector3.new(0.08 * STUDS, 0.72 * STUDS, 3.60 * STUDS),
		CFrame.new((zm.x_max + 0.06) * STUDS, (elev + 2.55) * STUDS, zm.center_z_m * STUDS),
		SchoolPalette.Exterior.MuralBlue,
		SchoolPalette.Exterior.SignBackground,
		"SD CIMPON",
		Enum.NormalId.Right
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

	-- Porch columns
	makeTerracePillar(model, "PorchPillarW", zm.x_min + 0.22, zm.z_min + 0.20, elev, h - 0.12)
	makeTerracePillar(model, "PorchPillarMidW", doorX - 1.45, zm.z_min + 0.20, elev, h - 0.12)
	makeTerracePillar(model, "PorchPillarMidE", doorX + 1.45, zm.z_min + 0.20, elev, h - 0.12)
	makeTerracePillar(model, "PorchPillarE", zm.x_max - 0.22, zm.z_min + 0.20, elev, h - 0.12)

	-- Arched mint concrete canopy over North entrance porch (photo 04)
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

	-- Wide dark grey ceramic steps facing North (from courtyard y=0 up to elev)
	MapUtils.makeStairs(
		model,
		"StairsNorth",
		Vector3.new(doorX, 0, zm.z_min - 1.25),
		2.65,
		1.25,
		elev,
		4,
		Vector3.new(0, 0, 1)
	)

	-- Terracotta gable roof (ridge East-West)
	local pitchH = 1.95
	MapUtils.makeGableRoof(
		model,
		"Roof",
		zm.x_min,
		zm.z_min,
		zm.x_max,
		zm.z_max,
		elev + h,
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
		elev + h,
		pitchH,
		false,
		extColor,
		SchoolPalette.Materials.Wall
	)
end

-- Parkiran Sepeda (concrete floor at y=0, open East/North, steel posts + light corrugated roof)
local function buildBikeParking(parent: Folder, denah: any)
	local z = getZone(denah, "parkiran_sepeda")
	local zm = z.meters
	local h = z.height_m
	local model = makeZoneModel(parent, z)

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

	-- Low protective wheel curb on West & South sides only (open East & North)
	MapUtils.makeBoxM(
		model,
		"CurbSouth",
		zm.x_min,
		zm.z_max - 0.16,
		zm.x_max,
		zm.z_max,
		0.06,
		0.14,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"CurbWest",
		zm.x_min,
		zm.z_min,
		zm.x_min + 0.16,
		zm.z_max,
		0.06,
		0.14,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Steel frame posts
	local postXs = { zm.x_min + 0.22, zm.center_x_m, zm.x_max - 0.22 }
	local postZs = { zm.z_min + 0.22, zm.z_max - 0.22 }
	for ix, px in ipairs(postXs) do
		for iz, pz in ipairs(postZs) do
			local postH = if iz == 1 then h + 0.30 else h
			MapUtils.makeBoxM(
				model,
				"Post_" .. tostring(ix) .. "_" .. tostring(iz),
				px - 0.08,
				pz - 0.08,
				px + 0.08,
				pz + 0.08,
				0,
				postH,
				SchoolPalette.Mushola.TowerSteel,
				SchoolPalette.Materials.Iron,
				true
			)
		end
	end

	-- Top steel purlins
	MapUtils.makeBoxM(
		model,
		"BeamNorth",
		zm.x_min,
		zm.z_min + 0.15,
		zm.x_max,
		zm.z_min + 0.29,
		h + 0.20,
		0.12,
		SchoolPalette.Mushola.TowerSteel,
		SchoolPalette.Materials.Iron,
		false
	)
	MapUtils.makeBoxM(
		model,
		"BeamSouth",
		zm.x_min,
		zm.z_max - 0.29,
		zm.x_max,
		zm.z_max - 0.15,
		h - 0.10,
		0.12,
		SchoolPalette.Mushola.TowerSteel,
		SchoolPalette.Materials.Iron,
		false
	)

	-- Light sloped corrugated canopy tilting slightly southward
	local rise = 0.32
	local spanZ = zm.depth_m + 0.50
	local slopeLen = math.sqrt(spanZ * spanZ + rise * rise)
	local angle = math.atan2(rise, spanZ)
	MapUtils.makePart(
		model,
		"CanopyRoof",
		Vector3.new((zm.width_m + 0.40) * STUDS, 0.10 * STUDS, slopeLen * STUDS),
		CFrame.new(zm.center_x_m * STUDS, (h + 0.18) * STUDS, zm.center_z_m * STUDS)
			* CFrame.Angles(angle, 0, 0),
		SchoolPalette.Exterior.RoofNorthLightGrey,
		SchoolPalette.Materials.Iron,
		true
	)

	-- Sign facing East road
	MapUtils.makeSign(
		model,
		"SignEast",
		Vector3.new(0.06 * STUDS, 0.36 * STUDS, 2.20 * STUDS),
		CFrame.new((zm.x_max + 0.08) * STUDS, (h + 0.12) * STUDS, zm.center_z_m * STUDS),
		SchoolPalette.Exterior.SignBackground,
		SchoolPalette.Exterior.SignTextBlue,
		"PARKIRAN SEPEDA",
		Enum.NormalId.Right
	)
end

function SchoolBuilder.build(parent: Folder, denah: any)
	local schoolFolder = MapUtils.ensureFolder(parent, "SchoolBuildings")

	buildWestWing(schoolFolder, "SayapBaratUtara", denah, {
		"ruang_alat_olahraga",
		"kelas_3",
		"kelas_4",
		"kelas_5",
	}, {
		kelas_3 = true,
		kelas_4 = true,
	})

	buildWestWing(schoolFolder, "SayapBaratSelatan", denah, {
		"ruang_guru",
		"kelas_6",
		"kelas_2",
		"kelas_1",
	}, {
		kelas_6 = true,
		kelas_2 = true,
	})

	buildSelasarTengah(schoolFolder, denah)
	buildBackArea(schoolFolder, denah)
	buildNorthBuilding(schoolFolder, denah)
	buildMushola(schoolFolder, denah)
	buildLibrary(schoolFolder, denah)
	buildBikeParking(schoolFolder, denah)
end

return SchoolBuilder
