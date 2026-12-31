--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local ExpansionMosque = {}

local S: number = Config.STUDS_PER_METER
local ANCHOR_X_M = 55.55
local ANCHOR_Z_M = 44.05
local ROTATION_RAD = -math.rad(7.5) -- Clockwise around world +Y axis

local DOME_LOCAL_X_M = 7.4
local DOME_LOCAL_Z_M = 6.8
local YARD_W_M = 19.6
local YARD_D_M = 21.0

local HALL_W_M = 10.4
local HALL_D_M = 10.0
local HALL_H_M = 3.65
local FLOOR_Y_M = 0.60
local VERANDA_Y_M = 0.45
local WALL_T_M = 0.24

local MIHRAB_D_M = 1.4
local MIHRAB_W_M = 3.6
local MIHRAB_H_M = 3.05

local SR1_W_M = 2.4
local SR2_D_M = 3.6
local SR2_W_M = 9.0

local COLORS = table.freeze({
	CourtyardGravel = Color3.fromRGB(168, 162, 150),
	CourtyardCurb = Color3.fromRGB(205, 202, 194),
	WallWhite = Color3.fromRGB(242, 240, 232),
	WallDadoGreenGrey = Color3.fromRGB(150, 166, 156),
	PlinthConcrete = Color3.fromRGB(186, 184, 178),
	FloorCreamCeramic = Color3.fromRGB(238, 232, 214),
	VerandaTile = Color3.fromRGB(230, 228, 220),
	CarpetGreen = Color3.fromRGB(34, 122, 74),
	CarpetImam = Color3.fromRGB(24, 96, 58),
	TeakWood = Color3.fromRGB(108, 66, 36),
	TeakDark = Color3.fromRGB(78, 48, 26),
	GoldAccent = Color3.fromRGB(196, 164, 72),
	OrnamenGreen = Color3.fromRGB(28, 108, 66),
	GlassTint = Color3.fromRGB(162, 196, 204),
	StepConcrete = Color3.fromRGB(196, 194, 186),
})

local function makeBox(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	y1: number,
	y2: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?,
	transparency: number?,
	castShadow: boolean?
): Part
	local sx = math.max(0.05, math.abs(x2 - x1) * S)
	local sy = math.max(0.05, math.abs(y2 - y1) * S)
	local sz = math.max(0.05, math.abs(z2 - z1) * S)
	local cx = ((x1 + x2) / 2) * S
	local cy = ((y1 + y2) / 2) * S
	local cz = ((z1 + z2) / 2) * S

	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.new(sx, sy, sz)
	p.CFrame = CFrame.new(cx, cy, cz)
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

local function makeWindow(
	parent: Instance,
	name: string,
	cx: number,
	cz: number,
	yBot: number,
	yTop: number,
	widthM: number,
	alongZ: boolean
)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent

	local halfW = widthM / 2
	local frameT = 0.08
	local ventH = 0.42
	local glassTop = yTop - ventH
	local depth = WALL_T_M * 0.65
	local halfD = depth / 2

	local function spanBox(
		partName: string,
		u1: number,
		u2: number,
		y1: number,
		y2: number,
		dHalf: number,
		color: Color3,
		material: Enum.Material,
		canCollide: boolean,
		transparency: number?
	)
		if alongZ then
			makeBox(
				m,
				partName,
				cx - dHalf,
				cz + u1,
				cx + dHalf,
				cz + u2,
				y1,
				y2,
				color,
				material,
				canCollide,
				transparency,
				false
			)
		else
			makeBox(
				m,
				partName,
				cx + u1,
				cz - dHalf,
				cx + u2,
				cz + dHalf,
				y1,
				y2,
				color,
				material,
				canCollide,
				transparency,
				false
			)
		end
	end

	-- Tall teak outer frame (left/right jambs + sill + lintel + transom separating 3 vertical vents)
	spanBox(
		"FrameL",
		-halfW,
		-halfW + frameT,
		yBot,
		yTop,
		halfD,
		COLORS.TeakWood,
		Enum.Material.Wood,
		false
	)
	spanBox(
		"FrameR",
		halfW - frameT,
		halfW,
		yBot,
		yTop,
		halfD,
		COLORS.TeakWood,
		Enum.Material.Wood,
		false
	)
	spanBox(
		"FrameBot",
		-halfW,
		halfW,
		yBot,
		yBot + frameT,
		halfD,
		COLORS.TeakWood,
		Enum.Material.Wood,
		false
	)
	spanBox(
		"FrameTop",
		-halfW,
		halfW,
		yTop - frameT,
		yTop,
		halfD,
		COLORS.TeakWood,
		Enum.Material.Wood,
		false
	)
	spanBox(
		"Transom",
		-halfW,
		halfW,
		glassTop - frameT / 2,
		glassTop + frameT / 2,
		halfD,
		COLORS.TeakWood,
		Enum.Material.Wood,
		false
	)
	-- Glass pane + center mullion + 2 vertical vent dividers creating 3 ventilation openings
	spanBox(
		"Glass",
		-halfW + frameT,
		halfW - frameT,
		yBot + frameT,
		glassTop,
		0.03,
		COLORS.GlassTint,
		Enum.Material.Glass,
		false,
		0.42
	)
	spanBox(
		"CenterMullion",
		-0.035,
		0.035,
		yBot + frameT,
		glassTop,
		halfD * 0.75,
		COLORS.TeakWood,
		Enum.Material.Wood,
		false
	)
	local third = (widthM - frameT * 2) / 3
	spanBox(
		"VentDiv1",
		-halfW + frameT + third - 0.035,
		-halfW + frameT + third + 0.035,
		glassTop,
		yTop - frameT,
		halfD * 0.75,
		COLORS.TeakWood,
		Enum.Material.Wood,
		false
	)
	spanBox(
		"VentDiv2",
		halfW - frameT - third - 0.035,
		halfW - frameT - third + 0.035,
		glassTop,
		yTop - frameT,
		halfD * 0.75,
		COLORS.TeakWood,
		Enum.Material.Wood,
		false
	)
end

local function makeDoubleDoor(
	parent: Instance,
	name: string,
	cx: number,
	cz: number,
	yBot: number,
	yTop: number,
	widthM: number,
	alongZ: boolean
)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent

	local halfW = widthM / 2
	local frameT = 0.09
	local leafTop = yTop - 0.42
	local halfD = WALL_T_M * 0.45

	local function spanBox(
		partName: string,
		u1: number,
		u2: number,
		y1: number,
		y2: number,
		dHalf: number,
		color: Color3,
		material: Enum.Material,
		canCollide: boolean,
		castShadow: boolean?
	)
		if alongZ then
			makeBox(
				m,
				partName,
				cx - dHalf,
				cz + u1,
				cx + dHalf,
				cz + u2,
				y1,
				y2,
				color,
				material,
				canCollide,
				nil,
				castShadow
			)
		else
			makeBox(
				m,
				partName,
				cx + u1,
				cz - dHalf,
				cx + u2,
				cz + dHalf,
				y1,
				y2,
				color,
				material,
				canCollide,
				nil,
				castShadow
			)
		end
	end

	-- Jambs & lintel
	spanBox(
		"JambL",
		-halfW,
		-halfW + frameT,
		yBot,
		yTop,
		halfD,
		COLORS.TeakDark,
		Enum.Material.Wood,
		true
	)
	spanBox(
		"JambR",
		halfW - frameT,
		halfW,
		yBot,
		yTop,
		halfD,
		COLORS.TeakDark,
		Enum.Material.Wood,
		true
	)
	spanBox(
		"Head",
		-halfW,
		halfW,
		yTop - frameT,
		yTop,
		halfD,
		COLORS.TeakDark,
		Enum.Material.Wood,
		false,
		false
	)
	-- Green-gold decorative header panel (ornamen kaligrafi/rooster)
	spanBox(
		"OrnamenPanel",
		-halfW + frameT,
		halfW - frameT,
		leafTop,
		yTop - frameT,
		halfD * 0.65,
		COLORS.OrnamenGreen,
		Enum.Material.SmoothPlastic,
		false,
		false
	)
	spanBox(
		"OrnamenTrim",
		-halfW + frameT + 0.14,
		halfW - frameT - 0.14,
		leafTop + 0.08,
		yTop - frameT - 0.08,
		halfD * 0.72,
		COLORS.GoldAccent,
		Enum.Material.Metal,
		false,
		false
	)
	-- Open-ish double teak door leaves
	spanBox(
		"LeafL",
		-halfW + frameT,
		-0.02,
		yBot,
		leafTop,
		0.05,
		COLORS.TeakWood,
		Enum.Material.Wood,
		false
	)
	spanBox(
		"LeafR",
		0.02,
		halfW - frameT,
		yBot,
		leafTop,
		0.05,
		COLORS.TeakWood,
		Enum.Material.Wood,
		false
	)
end

local function makeSimpleSteps(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	topY: number,
	stepCount: number,
	dir: string
)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent

	local rise = topY / stepCount
	if dir == "+X" then
		local run = (x2 - x1) / stepCount
		for i = 1, stepCount do
			makeBox(
				m,
				"Step_" .. tostring(i),
				x1 + (i - 1) * run,
				z1,
				x1 + i * run,
				z2,
				0,
				topY - (i - 1) * rise,
				COLORS.StepConcrete,
				Enum.Material.Concrete,
				true
			)
		end
	elseif dir == "+Z" then
		local run = (z2 - z1) / stepCount
		for i = 1, stepCount do
			makeBox(
				m,
				"Step_" .. tostring(i),
				x1,
				z1 + (i - 1) * run,
				x2,
				z1 + i * run,
				0,
				topY - (i - 1) * rise,
				COLORS.StepConcrete,
				Enum.Material.Concrete,
				true
			)
		end
	end
end

local function tryCallSubmodule(parentModel: Model, moduleName: string, ctx: any)
	local modScript = script.Parent:FindFirstChild(moduleName)
	if not modScript or not modScript:IsA("ModuleScript") then
		return
	end
	local okReq, mod = pcall(require, modScript)
	if not okReq then
		warn("[ExpansionMosque] Failed to require " .. moduleName .. ": " .. tostring(mod))
		return
	end
	if type(mod) == "table" and type(mod.build) == "function" then
		local okBuild, err = pcall(mod.build, parentModel, ctx)
		if not okBuild then
			warn("[ExpansionMosque] " .. moduleName .. ".build error: " .. tostring(err))
		end
	end
end

function ExpansionMosque.build(parent: Folder, _expandedDenah: any): Model?
	if Config.MOSQUE_ENABLED == false then
		return nil
	end

	local existing = parent:FindFirstChild("MasjidDarussalam")
	if existing then
		existing:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = "MasjidDarussalam"
	model:SetAttribute(
		"LandmarkInfo",
		"Masjid Darussalam (Dusun Cimpon - sesuai Street View, kiblat Barat)"
	)
	model.Parent = parent

	-- Invisible anchor at local (0, 0, 0) so PivotTo rotates strictly around the dome center.
	local anchor = makeBox(
		model,
		"DomeAnchor",
		-0.1,
		-0.1,
		0.1,
		0.1,
		-0.1,
		0.1,
		COLORS.WallWhite,
		Enum.Material.SmoothPlastic,
		false,
		1
	)
	anchor.CastShadow = false
	model.PrimaryPart = anchor

	local hw = HALL_W_M / 2 -- 5.2
	local hd = HALL_D_M / 2 -- 5.0
	local wallTop = FLOOR_Y_M + HALL_H_M -- 4.25
	local yWinBot = FLOOR_Y_M + 0.80 -- 1.40
	local yWinTop = FLOOR_Y_M + 2.65 -- 3.25
	local yDoorTop = FLOOR_Y_M + 2.45 -- 3.05

	-- 1. Gravel/concrete courtyard (19.6 x 21.0 m, dome anchor at local (7.4, 6.8) inside yard)
	local yardX1 = -DOME_LOCAL_X_M
	local yardX2 = YARD_W_M - DOME_LOCAL_X_M
	local yardZ1 = -DOME_LOCAL_Z_M
	local yardZ2 = YARD_D_M - DOME_LOCAL_Z_M
	local yard = makeBox(
		model,
		"Courtyard",
		yardX1,
		yardZ1,
		yardX2,
		yardZ2,
		-0.20,
		0.00,
		COLORS.CourtyardGravel,
		Enum.Material.Slate,
		true
	)
	yard.CastShadow = false

	-- Subtle perimeter concrete apron curb
	makeBox(
		model,
		"YardCurbN",
		yardX1,
		yardZ1,
		yardX2,
		yardZ1 + 0.25,
		-0.05,
		0.06,
		COLORS.CourtyardCurb,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		model,
		"YardCurbS",
		yardX1,
		yardZ2 - 0.25,
		yardX2,
		yardZ2,
		-0.05,
		0.06,
		COLORS.CourtyardCurb,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		model,
		"YardCurbW",
		yardX1,
		yardZ1,
		yardX1 + 0.25,
		yardZ2,
		-0.05,
		0.06,
		COLORS.CourtyardCurb,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		model,
		"YardCurbE",
		yardX2 - 0.25,
		yardZ1,
		yardX2,
		yardZ2,
		-0.05,
		0.06,
		COLORS.CourtyardCurb,
		Enum.Material.Concrete,
		true
	)

	-- 2. Main prayer hall M1 (10.4 x 10.0 x 3.65 m, floorY = +0.60)
	local hallFolder = Instance.new("Folder")
	hallFolder.Name = "MainHall_M1"
	hallFolder.Parent = model

	makeBox(
		hallFolder,
		"Plinth",
		-hw,
		-hd,
		hw,
		hd,
		0.00,
		FLOOR_Y_M - 0.05,
		COLORS.PlinthConcrete,
		Enum.Material.Concrete,
		true
	)
	local hallFloor = makeBox(
		hallFolder,
		"FloorCeramic",
		-hw,
		-hd,
		hw,
		hd,
		FLOOR_Y_M - 0.05,
		FLOOR_Y_M,
		COLORS.FloorCreamCeramic,
		Enum.Material.SmoothPlastic,
		true
	)
	hallFloor.Reflectance = 0.08

	-- 8 green carpet shaf facing West (-X Kiblat) + 1 imam sajadah near mihrab
	for i = 1, 8 do
		local sx = -4.25 + (i - 1) * 1.12
		makeBox(
			hallFolder,
			"ShafCarpet_" .. tostring(i),
			sx,
			-4.2,
			sx + 0.86,
			4.2,
			FLOOR_Y_M,
			FLOOR_Y_M + 0.025,
			COLORS.CarpetGreen,
			Enum.Material.Fabric,
			false,
			nil,
			false
		)
	end
	makeBox(
		hallFolder,
		"ImamSajadah",
		-5.15,
		-0.65,
		-4.42,
		0.65,
		FLOOR_Y_M,
		FLOOR_Y_M + 0.03,
		COLORS.CarpetImam,
		Enum.Material.Fabric,
		false,
		nil,
		false
	)

	-- 4 Soko Guru columns
	local sokoOffsets = {
		Vector2.new(-2.2, -2.2),
		Vector2.new(2.2, -2.2),
		Vector2.new(-2.2, 2.2),
		Vector2.new(2.2, 2.2),
	}
	for i, off in ipairs(sokoOffsets) do
		makeBox(
			hallFolder,
			"SokoGuru_" .. tostring(i),
			off.X - 0.18,
			off.Y - 0.18,
			off.X + 0.18,
			off.Y + 0.18,
			FLOOR_Y_M,
			wallTop,
			COLORS.WallWhite,
			Enum.Material.SmoothPlastic,
			true
		)
		makeBox(
			hallFolder,
			"SokoBase_" .. tostring(i),
			off.X - 0.24,
			off.Y - 0.24,
			off.X + 0.24,
			off.Y + 0.24,
			FLOOR_Y_M,
			FLOOR_Y_M + 0.32,
			COLORS.TeakDark,
			Enum.Material.Wood,
			true
		)
		makeBox(
			hallFolder,
			"SokoCap_" .. tostring(i),
			off.X - 0.24,
			off.Y - 0.24,
			off.X + 0.24,
			off.Y + 0.24,
			wallTop - 0.22,
			wallTop,
			COLORS.GoldAccent,
			Enum.Material.Metal,
			false,
			nil,
			false
		)
	end

	-- Hollow walls:
	-- West wall (Kiblat, open for Mihrab MH1 z = -1.8..1.8)
	local mhHalfW = MIHRAB_W_M / 2
	makeBox(
		hallFolder,
		"WallW_N",
		-hw,
		-hd,
		-hw + WALL_T_M,
		-mhHalfW,
		FLOOR_Y_M,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallW_S",
		-hw,
		mhHalfW,
		-hw + WALL_T_M,
		hd,
		FLOOR_Y_M,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallW_Head",
		-hw,
		-mhHalfW,
		-hw + WALL_T_M,
		mhHalfW,
		FLOOR_Y_M + MIHRAB_H_M,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)

	-- East wall (front entrance from SR1: double door z=-1.1..1.1, windows z=-3.7..-2.1 and 2.1..3.7)
	makeBox(
		hallFolder,
		"WallE_P1",
		hw - WALL_T_M,
		-hd,
		hw,
		-3.7,
		FLOOR_Y_M,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallE_P2",
		hw - WALL_T_M,
		-2.1,
		hw,
		-1.1,
		FLOOR_Y_M,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallE_P3",
		hw - WALL_T_M,
		1.1,
		hw,
		2.1,
		FLOOR_Y_M,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallE_P4",
		hw - WALL_T_M,
		3.7,
		hw,
		hd,
		FLOOR_Y_M,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallE_SillN",
		hw - WALL_T_M,
		-3.7,
		hw,
		-2.1,
		FLOOR_Y_M,
		yWinBot,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallE_SillS",
		hw - WALL_T_M,
		2.1,
		hw,
		3.7,
		FLOOR_Y_M,
		yWinBot,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallE_Head",
		hw - WALL_T_M,
		-hd,
		hw,
		hd,
		yWinTop,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallE_DoorHead",
		hw - WALL_T_M,
		-1.1,
		hw,
		1.1,
		yDoorTop,
		yWinTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)

	makeDoubleDoor(hallFolder, "DoorEast", hw - WALL_T_M / 2, 0, FLOOR_Y_M, yDoorTop, 2.2, true)
	makeWindow(hallFolder, "WinE_N", hw - WALL_T_M / 2, -2.9, yWinBot, yWinTop, 1.6, true)
	makeWindow(hallFolder, "WinE_S", hw - WALL_T_M / 2, 2.9, yWinBot, yWinTop, 1.6, true)

	-- North wall (2 tall windows at x=-3.3..-1.7 and 1.7..3.3)
	makeBox(
		hallFolder,
		"WallN_P1",
		-hw,
		-hd,
		-3.3,
		-hd + WALL_T_M,
		FLOOR_Y_M,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallN_P2",
		-1.7,
		-hd,
		1.7,
		-hd + WALL_T_M,
		FLOOR_Y_M,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallN_P3",
		3.3,
		-hd,
		hw,
		-hd + WALL_T_M,
		FLOOR_Y_M,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallN_SillW",
		-3.3,
		-hd,
		-1.7,
		-hd + WALL_T_M,
		FLOOR_Y_M,
		yWinBot,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallN_SillE",
		1.7,
		-hd,
		3.3,
		-hd + WALL_T_M,
		FLOOR_Y_M,
		yWinBot,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallN_Head",
		-hw,
		-hd,
		hw,
		-hd + WALL_T_M,
		yWinTop,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)

	makeWindow(hallFolder, "WinN_W", -2.5, -hd + WALL_T_M / 2, yWinBot, yWinTop, 1.6, false)
	makeWindow(hallFolder, "WinN_E", 2.5, -hd + WALL_T_M / 2, yWinBot, yWinTop, 1.6, false)

	-- South wall (front entrance from SR2: double door x=-1.0..1.0, windows x=-3.6..-2.0 and 2.0..3.6)
	makeBox(
		hallFolder,
		"WallS_P1",
		-hw,
		hd - WALL_T_M,
		-3.6,
		hd,
		FLOOR_Y_M,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallS_P2",
		-2.0,
		hd - WALL_T_M,
		-1.0,
		hd,
		FLOOR_Y_M,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallS_P3",
		1.0,
		hd - WALL_T_M,
		2.0,
		hd,
		FLOOR_Y_M,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallS_P4",
		3.6,
		hd - WALL_T_M,
		hw,
		hd,
		FLOOR_Y_M,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallS_SillW",
		-3.6,
		hd - WALL_T_M,
		-2.0,
		hd,
		FLOOR_Y_M,
		yWinBot,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallS_SillE",
		2.0,
		hd - WALL_T_M,
		3.6,
		hd,
		FLOOR_Y_M,
		yWinBot,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallS_Head",
		-hw,
		hd - WALL_T_M,
		hw,
		hd,
		yWinTop,
		wallTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		hallFolder,
		"WallS_DoorHead",
		-1.0,
		hd - WALL_T_M,
		1.0,
		hd,
		yDoorTop,
		yWinTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)

	makeDoubleDoor(hallFolder, "DoorSouth", 0, hd - WALL_T_M / 2, FLOOR_Y_M, yDoorTop, 2.0, false)
	makeWindow(hallFolder, "WinS_W", -2.8, hd - WALL_T_M / 2, yWinBot, yWinTop, 1.6, false)
	makeWindow(hallFolder, "WinS_E", 2.8, hd - WALL_T_M / 2, yWinBot, yWinTop, 1.6, false)

	-- Exterior low dado accent strip around base of main hall
	makeBox(
		hallFolder,
		"DadoN",
		-hw - 0.02,
		-hd - 0.02,
		hw + 0.02,
		-hd + 0.02,
		FLOOR_Y_M,
		FLOOR_Y_M + 0.72,
		COLORS.WallDadoGreenGrey,
		Enum.Material.Concrete,
		false,
		nil,
		false
	)
	makeBox(
		hallFolder,
		"DadoW_N",
		-hw - 0.02,
		-hd,
		-hw + 0.02,
		-mhHalfW,
		FLOOR_Y_M,
		FLOOR_Y_M + 0.72,
		COLORS.WallDadoGreenGrey,
		Enum.Material.Concrete,
		false,
		nil,
		false
	)
	makeBox(
		hallFolder,
		"DadoW_S",
		-hw - 0.02,
		mhHalfW,
		-hw + 0.02,
		hd,
		FLOOR_Y_M,
		FLOOR_Y_M + 0.72,
		COLORS.WallDadoGreenGrey,
		Enum.Material.Concrete,
		false,
		nil,
		false
	)

	-- 3. Mihrab & teak mimbar MH1 (1.4 x 3.6 x 3.05 m protruding West)
	local mhFolder = Instance.new("Folder")
	mhFolder.Name = "Mihrab_MH1"
	mhFolder.Parent = model

	local mhX1 = -hw - MIHRAB_D_M -- -6.6
	local mhTop = FLOOR_Y_M + MIHRAB_H_M -- 3.65
	makeBox(
		mhFolder,
		"Plinth",
		mhX1,
		-mhHalfW,
		-hw,
		mhHalfW,
		0.00,
		FLOOR_Y_M,
		COLORS.PlinthConcrete,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		mhFolder,
		"WallWest",
		mhX1,
		-mhHalfW,
		mhX1 + WALL_T_M,
		mhHalfW,
		FLOOR_Y_M,
		mhTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		mhFolder,
		"WallNorth",
		mhX1,
		-mhHalfW,
		-hw,
		-mhHalfW + WALL_T_M,
		FLOOR_Y_M,
		mhTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		mhFolder,
		"WallSouth",
		mhX1,
		mhHalfW - WALL_T_M,
		-hw,
		mhHalfW,
		FLOOR_Y_M,
		mhTop,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		mhFolder,
		"Roof",
		mhX1 - 0.14,
		-mhHalfW - 0.14,
		-hw,
		mhHalfW + 0.14,
		mhTop,
		mhTop + 0.20,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		true
	)
	makeBox(
		mhFolder,
		"ArchTrim",
		-hw - 0.04,
		-mhHalfW + 0.22,
		-hw + 0.18,
		mhHalfW - 0.22,
		mhTop - 0.22,
		mhTop + 0.02,
		COLORS.OrnamenGreen,
		Enum.Material.SmoothPlastic,
		false,
		nil,
		false
	)
	makeBox(
		mhFolder,
		"GoldLine",
		-hw - 0.02,
		-mhHalfW + 0.22,
		-hw + 0.20,
		mhHalfW - 0.22,
		mhTop - 0.26,
		mhTop - 0.20,
		COLORS.GoldAccent,
		Enum.Material.Metal,
		false,
		nil,
		false
	)

	-- Teak mimbar (inside mihrab, slightly to the North side)
	makeBox(
		mhFolder,
		"MimbarStep",
		-6.15,
		-1.35,
		-5.35,
		-0.55,
		FLOOR_Y_M,
		FLOOR_Y_M + 0.25,
		COLORS.TeakDark,
		Enum.Material.Wood,
		true
	)
	makeBox(
		mhFolder,
		"MimbarBase",
		-6.28,
		-1.35,
		-5.65,
		-0.55,
		FLOOR_Y_M + 0.25,
		FLOOR_Y_M + 0.55,
		COLORS.TeakWood,
		Enum.Material.Wood,
		true
	)
	makeBox(
		mhFolder,
		"MimbarLectern",
		-5.85,
		-1.32,
		-5.58,
		-0.58,
		FLOOR_Y_M + 0.55,
		FLOOR_Y_M + 1.25,
		COLORS.TeakWood,
		Enum.Material.Wood,
		true
	)
	makeBox(
		mhFolder,
		"MimbarTopRail",
		-6.30,
		-1.38,
		-5.55,
		-0.52,
		FLOOR_Y_M + 1.25,
		FLOOR_Y_M + 1.33,
		COLORS.GoldAccent,
		Enum.Material.Wood,
		false,
		nil,
		false
	)

	-- 4. Classic white verandas: SR1 (east 2.4 x 10.0 m) & SR2 (south 9.0 x 3.6 m), floorY = +0.45
	local srFolder = Instance.new("Folder")
	srFolder.Name = "Verandas_SR1_SR2"
	srFolder.Parent = model

	local sr1X2 = hw + SR1_W_M -- 7.6
	local sr2Z2 = hd + SR2_D_M -- 8.6
	local sr2X1 = sr1X2 - SR2_W_M -- -1.4

	makeBox(
		srFolder,
		"SR1_Base",
		hw,
		-hd,
		sr1X2,
		hd,
		0.00,
		VERANDA_Y_M - 0.04,
		COLORS.PlinthConcrete,
		Enum.Material.Concrete,
		true
	)
	local sr1Top = makeBox(
		srFolder,
		"SR1_Floor",
		hw,
		-hd,
		sr1X2,
		hd,
		VERANDA_Y_M - 0.04,
		VERANDA_Y_M,
		COLORS.VerandaTile,
		Enum.Material.SmoothPlastic,
		true
	)
	sr1Top.Reflectance = 0.05

	makeBox(
		srFolder,
		"SR2_Base",
		sr2X1,
		hd,
		sr1X2,
		sr2Z2,
		0.00,
		VERANDA_Y_M - 0.04,
		COLORS.PlinthConcrete,
		Enum.Material.Concrete,
		true
	)
	local sr2Top = makeBox(
		srFolder,
		"SR2_Floor",
		sr2X1,
		hd,
		sr1X2,
		sr2Z2,
		VERANDA_Y_M - 0.04,
		VERANDA_Y_M,
		COLORS.VerandaTile,
		Enum.Material.SmoothPlastic,
		true
	)
	sr2Top.Reflectance = 0.05

	-- Classic square white veranda columns + fascia ring beam
	local srColTop = VERANDA_Y_M + 3.00
	for i, cz in ipairs({ -4.8, -1.6, 1.6, 4.8 }) do
		makeBox(
			srFolder,
			"SR1_Col_" .. tostring(i),
			sr1X2 - 0.30,
			cz - 0.14,
			sr1X2 - 0.02,
			cz + 0.14,
			VERANDA_Y_M,
			srColTop,
			COLORS.WallWhite,
			Enum.Material.Concrete,
			true
		)
	end
	makeBox(
		srFolder,
		"SR1_Beam",
		sr1X2 - 0.30,
		-hd,
		sr1X2,
		hd,
		srColTop,
		srColTop + 0.28,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		false
	)

	for i, cx in ipairs({ sr2X1 + 0.16, sr2X1 + 3.0, sr1X2 - 3.0, sr1X2 - 0.16 }) do
		makeBox(
			srFolder,
			"SR2_Col_" .. tostring(i),
			cx - 0.14,
			sr2Z2 - 0.30,
			cx + 0.14,
			sr2Z2 - 0.02,
			VERANDA_Y_M,
			srColTop,
			COLORS.WallWhite,
			Enum.Material.Concrete,
			true
		)
	end
	makeBox(
		srFolder,
		"SR2_BeamS",
		sr2X1,
		sr2Z2 - 0.30,
		sr1X2,
		sr2Z2,
		srColTop,
		srColTop + 0.28,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		false
	)
	makeBox(
		srFolder,
		"SR2_BeamE",
		sr1X2 - 0.30,
		hd,
		sr1X2,
		sr2Z2,
		srColTop,
		srColTop + 0.28,
		COLORS.WallWhite,
		Enum.Material.Concrete,
		false
	)

	-- Simple steps down to courtyard from SR1 (East) and SR2 (South)
	makeSimpleSteps(srFolder, "StepsEast", sr1X2, -1.3, sr1X2 + 0.90, 1.3, VERANDA_Y_M, 3, "+X")
	makeSimpleSteps(srFolder, "StepsSouth", 1.8, sr2Z2, 4.4, sr2Z2 + 0.90, VERANDA_Y_M, 3, "+Z")

	-- 5. Invoke optional sibling roof & props builders BEFORE rotating to world anchor
	local ctx = {
		S = S,
		-- Keep domeX/domeZ: ExpansionMosqueProps expects domeLocalX/Z fallback (7.4, 6.8) for fence
		domeX = 0,
		domeZ = 0,
		floorY = FLOOR_Y_M,
		verandaY = VERANDA_Y_M,
		hallW = HALL_W_M,
		hallD = HALL_D_M,
		hallH = HALL_H_M,
		yardW = YARD_W_M,
		yardD = YARD_D_M,
	}
	tryCallSubmodule(model, "ExpansionMosqueRoof", ctx)
	tryCallSubmodule(model, "ExpansionMosqueProps", ctx)

	-- 6. Place at world dome anchor (55.55, 44.05) m and rotate clockwise by 7.5 deg
	model:PivotTo(CFrame.new(ANCHOR_X_M * S, 0, ANCHOR_Z_M * S) * CFrame.Angles(0, ROTATION_RAD, 0))

	return model
end

return ExpansionMosque
