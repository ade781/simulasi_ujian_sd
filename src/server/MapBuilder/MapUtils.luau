--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = {}

export type ZoneMeters = {
	x_min: number,
	z_min: number,
	x_max: number,
	z_max: number,
	width_m: number,
	depth_m: number,
	center_x_m: number,
	center_z_m: number,
}

export type ZoneDef = {
	id: string,
	label: string,
	category: string,
	color: string?,
	height_m: number,
	floor_elevation_m: number?,
	access: string?,
	grade: number?,
	build_mode: string,
	note: string?,
	meters: ZoneMeters,
}

local STUDS = Config.STUDS_PER_METER

function MapUtils.m(meters: number): number
	return meters * STUDS
end

function MapUtils.getZoneById(denah: any, id: string): ZoneDef?
	for _, z in ipairs(denah.zones) do
		if z.id == id then
			return z :: ZoneDef
		end
	end
	return nil
end

function MapUtils.ensureFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

function MapUtils.makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?,
	transparency: number?,
	castShadow: boolean?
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
	p.CanCollide = if canCollide == nil then true else canCollide
	p.Transparency = transparency or 0
	p.CastShadow = if castShadow ~= nil then castShadow else true
	p.Parent = parent
	return p
end

-- Place a box defined in meter coordinates (x1..x2, z1..z2) and baseY..baseY+heightM
function MapUtils.makeBoxM(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	baseY: number,
	heightM: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?,
	transparency: number?,
	castShadow: boolean?
): Part
	local sx = math.max(0.05, math.abs(x2 - x1) * STUDS)
	local sz = math.max(0.05, math.abs(z2 - z1) * STUDS)
	local sy = math.max(0.05, heightM * STUDS)
	local cx = ((x1 + x2) / 2) * STUDS
	local cz = ((z1 + z2) / 2) * STUDS
	local cy = (baseY + heightM / 2) * STUDS
	return MapUtils.makePart(
		parent,
		name,
		Vector3.new(sx, sy, sz),
		CFrame.new(cx, cy, cz),
		color,
		material,
		canCollide,
		transparency,
		castShadow
	)
end

-- Create a concrete/ceramic staircase rising from groundY up to topY along +X or -X or +Z or -Z.
-- `direction` is the unit Vector3 pointing UP the stairs (towards the door/terrace).
function MapUtils.makeStairs(
	parent: Instance,
	name: string,
	bottomCenterM: Vector3,
	widthM: number,
	runDepthM: number,
	riseHeightM: number,
	steps: number,
	direction: Vector3
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local stepCount = math.max(2, steps)
	local stepRun = runDepthM / stepCount
	local stepRise = riseHeightM / stepCount
	local flatDir = Vector3.new(direction.X, 0, direction.Z).Unit
	local right = Vector3.new(-flatDir.Z, 0, flatDir.X)

	for i = 1, stepCount do
		local distFromBottom = (i - 0.5) * stepRun
		local topH = i * stepRise
		local posM = bottomCenterM + flatDir * distFromBottom
		local cf = CFrame.fromMatrix(
			Vector3.new(posM.X * STUDS, (bottomCenterM.Y + topH / 2) * STUDS, posM.Z * STUDS),
			right,
			Vector3.new(0, 1, 0),
			-flatDir
		)
		MapUtils.makePart(
			model,
			"Step_" .. tostring(i),
			Vector3.new(widthM * STUDS, topH * STUDS, stepRun * STUDS),
			cf,
			SchoolPalette.Exterior.StairConcreteRiser,
			SchoolPalette.Materials.Stair,
			true
		)
		-- Tread lip cap
		local treadH = 0.04
		local capCf = cf * CFrame.new(0, (topH - treadH) * STUDS / 2, 0)
		MapUtils.makePart(
			model,
			"Tread_" .. tostring(i),
			Vector3.new(widthM * STUDS, treadH * STUDS, (stepRun + 0.03) * STUDS),
			capCf,
			SchoolPalette.Exterior.StairConcreteTread,
			SchoolPalette.Materials.Stair,
			true
		)
	end

	return model
end

-- Create a smooth sloped ramp rising along `direction` from groundY to topY
function MapUtils.makeRamp(
	parent: Instance,
	name: string,
	bottomCenterM: Vector3,
	widthM: number,
	runDepthM: number,
	riseHeightM: number,
	direction: Vector3,
	color: Color3,
	material: Enum.Material
): WedgePart
	local wedge = Instance.new("WedgePart")
	wedge.Name = name
	wedge.Anchored = true
	wedge.CanCollide = true
	wedge.Color = color
	wedge.Material = material
	wedge.TopSurface = Enum.SurfaceType.Smooth
	wedge.BottomSurface = Enum.SurfaceType.Smooth
	wedge.Size = Vector3.new(widthM * STUDS, riseHeightM * STUDS, runDepthM * STUDS)

	-- WedgePart high face is at +Z (back) in Roblox local space; wait:
	-- in Roblox WedgePart, the slope rises from -Z (low) to +Z (high).
	-- So local +Z should point in `flatDir`.
	local flatDir = Vector3.new(direction.X, 0, direction.Z).Unit
	local right = Vector3.new(flatDir.Z, 0, -flatDir.X)
	local centerM = bottomCenterM + flatDir * (runDepthM / 2)
	wedge.CFrame = CFrame.fromMatrix(
		Vector3.new(
			centerM.X * STUDS,
			(bottomCenterM.Y + riseHeightM / 2) * STUDS,
			centerM.Z * STUDS
		),
		right,
		Vector3.new(0, 1, 0),
		flatDir
	)
	wedge.Parent = parent
	return wedge
end

-- Create a clean SurfaceGui sign facing `face`
function MapUtils.makeSign(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	bgColor: Color3,
	textColor: Color3,
	text: string,
	face: Enum.NormalId,
	font: Enum.Font?
): Part
	local board =
		MapUtils.makePart(parent, name, size, cframe, bgColor, Enum.Material.SmoothPlastic, false)
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 35
	gui.AlwaysOnTop = false
	gui.Parent = board

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextColor3 = textColor
	lbl.TextScaled = true
	lbl.TextWrapped = true
	lbl.Font = font or Enum.Font.GothamBold
	lbl.Parent = gui

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.06, 0)
	pad.PaddingRight = UDim.new(0.06, 0)
	pad.PaddingTop = UDim.new(0.08, 0)
	pad.PaddingBottom = UDim.new(0.08, 0)
	pad.Parent = lbl

	return board
end

-- Create a pitched gable roof over meter rectangle (x1..x2, z1..z2) at eaveY
-- `ridgeAlongZ`: true if ridge runs North-South (along Z), false if East-West (along X)
function MapUtils.makeGableRoof(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	eaveY: number,
	pitchHeightM: number,
	overhangM: number,
	ridgeAlongZ: boolean,
	color: Color3,
	ridgeColor: Color3,
	material: Enum.Material
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local ox1, ox2 = x1 - overhangM, x2 + overhangM
	local oz1, oz2 = z1 - overhangM, z2 + overhangM
	local cx = (ox1 + ox2) / 2
	local cz = (oz1 + oz2) / 2
	local spanX = ox2 - ox1
	local spanZ = oz2 - oz1
	local thickness = 0.16

	if ridgeAlongZ then
		local halfSpan = spanX / 2
		local slopeLen = math.sqrt(halfSpan * halfSpan + pitchHeightM * pitchHeightM)
		local angle = math.atan2(pitchHeightM, halfSpan)

		-- West slope
		local wx = cx - halfSpan / 2
		local wy = eaveY + pitchHeightM / 2
		MapUtils.makePart(
			model,
			"SlopeWest",
			Vector3.new(slopeLen * STUDS, thickness * STUDS, spanZ * STUDS),
			CFrame.new(wx * STUDS, wy * STUDS, cz * STUDS) * CFrame.Angles(0, 0, angle),
			color,
			material,
			true
		)
		-- East slope
		local ex = cx + halfSpan / 2
		MapUtils.makePart(
			model,
			"SlopeEast",
			Vector3.new(slopeLen * STUDS, thickness * STUDS, spanZ * STUDS),
			CFrame.new(ex * STUDS, wy * STUDS, cz * STUDS) * CFrame.Angles(0, 0, -angle),
			color,
			material,
			true
		)
		-- Ridge cap
		MapUtils.makePart(
			model,
			"RidgeCap",
			Vector3.new(0.28 * STUDS, 0.22 * STUDS, (spanZ + 0.08) * STUDS),
			CFrame.new(cx * STUDS, (eaveY + pitchHeightM + 0.05) * STUDS, cz * STUDS),
			ridgeColor,
			material,
			false
		)
	else
		local halfSpan = spanZ / 2
		local slopeLen = math.sqrt(halfSpan * halfSpan + pitchHeightM * pitchHeightM)
		local angle = math.atan2(pitchHeightM, halfSpan)

		local nz = cz - halfSpan / 2
		local wy = eaveY + pitchHeightM / 2
		MapUtils.makePart(
			model,
			"SlopeNorth",
			Vector3.new(spanX * STUDS, thickness * STUDS, slopeLen * STUDS),
			CFrame.new(cx * STUDS, wy * STUDS, nz * STUDS) * CFrame.Angles(-angle, 0, 0),
			color,
			material,
			true
		)
		local sz = cz + halfSpan / 2
		MapUtils.makePart(
			model,
			"SlopeSouth",
			Vector3.new(spanX * STUDS, thickness * STUDS, slopeLen * STUDS),
			CFrame.new(cx * STUDS, wy * STUDS, sz * STUDS) * CFrame.Angles(angle, 0, 0),
			color,
			material,
			true
		)
		MapUtils.makePart(
			model,
			"RidgeCap",
			Vector3.new((spanX + 0.08) * STUDS, 0.22 * STUDS, 0.28 * STUDS),
			CFrame.new(cx * STUDS, (eaveY + pitchHeightM + 0.05) * STUDS, cz * STUDS),
			ridgeColor,
			material,
			false
		)
	end

	return model
end

-- Create a 4-sided pyramid (tajug/limasan) roof tier
function MapUtils.makeTajugTier(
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

	local layers = 5
	for i = 1, layers do
		local t = (i - 1) / layers
		local shrink = 1 - t * 0.72
		local lh = heightM / layers
		MapUtils.makePart(
			model,
			"Tier_" .. tostring(i),
			Vector3.new(widthM * shrink * STUDS, (lh + 0.06) * STUDS, depthM * shrink * STUDS),
			CFrame.new(cxM * STUDS, (baseYM + (i - 0.5) * lh) * STUDS, czM * STUDS),
			color,
			material,
			false
		)
	end
	return model
end

-- Create a window assembly (brown wood frame, glass, top horizontal louver vent)
function MapUtils.makeWindow(
	parent: Instance,
	name: string,
	cframe: CFrame,
	widthM: number,
	heightM: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local w = widthM * STUDS
	local h = heightM * STUDS
	local d = 0.22 * STUDS
	local frameT = 0.08 * STUDS

	MapUtils.makePart(
		model,
		"Glass",
		Vector3.new(w - frameT * 2, h - frameT * 2, d * 0.35),
		cframe,
		SchoolPalette.Exterior.WindowGlass,
		SchoolPalette.Materials.Glass,
		false,
		0.45,
		false
	)
	-- Outer wood frame
	MapUtils.makePart(
		model,
		"Top",
		Vector3.new(w, frameT, d),
		cframe * CFrame.new(0, h / 2 - frameT / 2, 0),
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false,
		nil,
		false
	)
	MapUtils.makePart(
		model,
		"Bottom",
		Vector3.new(w, frameT, d),
		cframe * CFrame.new(0, -h / 2 + frameT / 2, 0),
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false,
		nil,
		false
	)
	MapUtils.makePart(
		model,
		"Left",
		Vector3.new(frameT, h, d),
		cframe * CFrame.new(-w / 2 + frameT / 2, 0, 0),
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false,
		nil,
		false
	)
	MapUtils.makePart(
		model,
		"Right",
		Vector3.new(frameT, h, d),
		cframe * CFrame.new(w / 2 - frameT / 2, 0, 0),
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false,
		nil,
		false
	)
	-- 3-leaf vertical mullions
	MapUtils.makePart(
		model,
		"Mullion1",
		Vector3.new(frameT * 0.75, h, d * 0.9),
		cframe * CFrame.new(-w / 6, 0, 0),
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false,
		nil,
		false
	)
	MapUtils.makePart(
		model,
		"Mullion2",
		Vector3.new(frameT * 0.75, h, d * 0.9),
		cframe * CFrame.new(w / 6, 0, 0),
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false,
		nil,
		false
	)
	-- Horizontal boven louver bar
	MapUtils.makePart(
		model,
		"BovenBar",
		Vector3.new(w, frameT * 0.85, d * 0.95),
		cframe * CFrame.new(0, h * 0.25, 0),
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false,
		nil,
		false
	)

	return model
end

return MapUtils
