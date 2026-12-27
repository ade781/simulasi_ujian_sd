--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local MapUtils = require(script.Parent.MapUtils)

type ZoneDef = MapUtils.ZoneDef

local InteriorBuilder = {}

local STUDS = Config.STUDS_PER_METER
local TERRACE_INSET_M = 1.45
local WALL_MARGIN_M = 0.22

local GOLD_COLOR = Color3.fromRGB(214, 178, 62)
local FRAME_DARK = Color3.fromRGB(64, 46, 32)
local PORTRAIT_BG = Color3.fromRGB(242, 238, 228)
local PORTRAIT_SUIT = Color3.fromRGB(38, 42, 48)
local PORTRAIT_SKIN = Color3.fromRGB(206, 168, 134)
local CLOCK_FACE = Color3.fromRGB(248, 248, 246)
local CALENDAR_RED = Color3.fromRGB(196, 46, 42)
local LAMP_WARM = Color3.fromRGB(255, 244, 214)
local LAMP_LIGHT = Color3.fromRGB(255, 246, 224)
local PORCELAIN_WHITE = Color3.fromRGB(242, 244, 246)
local WATER_COLOR = Color3.fromRGB(116, 188, 224)
local BAK_TILE = Color3.fromRGB(154, 206, 224)
local MIHRAB_GREEN = Color3.fromRGB(36, 118, 68)
local SHAF_GOLD = Color3.fromRGB(202, 176, 112)
local METAL_RACK = Color3.fromRGB(96, 102, 108)
local SOFA_FABRIC = Color3.fromRGB(76, 106, 92)
local BOOK_COLORS = {
	Color3.fromRGB(186, 58, 52),
	Color3.fromRGB(48, 108, 168),
	Color3.fromRGB(56, 146, 84),
	Color3.fromRGB(218, 168, 52),
	Color3.fromRGB(122, 86, 152),
	Color3.fromRGB(212, 108, 48),
	Color3.fromRGB(42, 138, 138),
}

local function getFloorY(z: ZoneDef): number
	return (z.floor_elevation_m or Config.FLOOR_ELEVATION_M) + 0.08
end

local function getCeilingY(z: ZoneDef): number
	return (z.floor_elevation_m or Config.FLOOR_ELEVATION_M) + z.height_m
end

local function makeRoomModel(parent: Folder, name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return model
end

local function makeCylinderM(
	parent: Instance,
	name: string,
	posM: Vector3,
	lengthM: number,
	diameterM: number,
	rotAngles: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?,
	transparency: number?
): Part
	local p = MapUtils.makePart(
		parent,
		name,
		Vector3.new(lengthM * STUDS, diameterM * STUDS, diameterM * STUDS),
		CFrame.new(posM.X * STUDS, posM.Y * STUDS, posM.Z * STUDS) * rotAngles,
		color,
		material,
		canCollide,
		transparency
	)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function addCeilingLamp(
	parent: Instance,
	name: string,
	cxM: number,
	czM: number,
	ceilingYM: number,
	brightness: number,
	rangeStuds: number
): Part
	local lamp = makeCylinderM(
		parent,
		name,
		Vector3.new(cxM, ceilingYM - 0.04, czM),
		0.08,
		0.38,
		CFrame.Angles(0, 0, math.rad(90)),
		LAMP_WARM,
		SchoolPalette.Materials.Lamp,
		false
	)
	local light = Instance.new("PointLight")
	light.Color = LAMP_LIGHT
	light.Brightness = brightness
	light.Range = rangeStuds
	light.Shadows = false
	light.Parent = lamp
	return lamp
end

local function addCeilingFan(parent: Instance, cxM: number, czM: number, ceilingYM: number)
	local fanModel = Instance.new("Model")
	fanModel.Name = "CeilingFan"
	fanModel.Parent = parent

	local rodLen = 0.42
	local fanY = ceilingYM - rodLen

	-- Ceiling canopy and downrod
	makeCylinderM(
		fanModel,
		"Mount",
		Vector3.new(cxM, ceilingYM - 0.04, czM),
		0.08,
		0.22,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Interior.WhiteboardAluminum,
		SchoolPalette.Materials.Aluminum,
		false
	)
	makeCylinderM(
		fanModel,
		"Downrod",
		Vector3.new(cxM, ceilingYM - rodLen / 2, czM),
		rodLen,
		0.045,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Interior.WhiteboardAluminum,
		SchoolPalette.Materials.Aluminum,
		false
	)
	makeCylinderM(
		fanModel,
		"Hub",
		Vector3.new(cxM, fanY, czM),
		0.08,
		0.26,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Exterior.TerracePillarWhite,
		SchoolPalette.Materials.Ceramic,
		false
	)

	-- Crossed blade bars sharing the exact center so spinning each BasePart named CeilingFanBlade works cleanly
	MapUtils.makePart(
		fanModel,
		"CeilingFanBlade",
		Vector3.new(1.52 * STUDS, 0.025 * STUDS, 0.14 * STUDS),
		CFrame.new(cxM * STUDS, fanY * STUDS, czM * STUDS),
		SchoolPalette.Exterior.TerracePillarWhite,
		SchoolPalette.Materials.Ceramic,
		false
	)
	MapUtils.makePart(
		fanModel,
		"CeilingFanBlade",
		Vector3.new(0.14 * STUDS, 0.025 * STUDS, 1.52 * STUDS),
		CFrame.new(cxM * STUDS, fanY * STUDS, czM * STUDS),
		SchoolPalette.Exterior.TerracePillarWhite,
		SchoolPalette.Materials.Ceramic,
		false
	)
end

local function makeWallCalendarSouthWall(
	parent: Instance,
	centerXM: number,
	centerYM: number,
	wallZM: number
)
	local calModel = Instance.new("Model")
	calModel.Name = "KalenderDinding"
	calModel.Parent = parent

	local calW = 0.44
	local calH = 0.58
	-- Top spiral / clamp hanger strip
	MapUtils.makePart(
		calModel,
		"Clamp",
		Vector3.new((calW + 0.02) * STUDS, 0.04 * STUDS, 0.03 * STUDS),
		CFrame.new(centerXM * STUDS, (centerYM + calH / 2 + 0.01) * STUDS, wallZM * STUDS),
		FRAME_DARK,
		SchoolPalette.Materials.Iron,
		false
	)
	-- Red header strip facing North (-Z)
	MapUtils.makePart(
		calModel,
		"HeaderBand",
		Vector3.new(calW * STUDS, 0.11 * STUDS, 0.02 * STUDS),
		CFrame.new(
			centerXM * STUDS,
			(centerYM + calH / 2 - 0.055) * STUDS,
			(wallZM - 0.012) * STUDS
		),
		CALENDAR_RED,
		SchoolPalette.Materials.Ceramic,
		false
	)
	-- Printed calendar sheet facing North (-Z)
	MapUtils.makeSign(
		calModel,
		"Sheet",
		Vector3.new(calW * STUDS, (calH - 0.11) * STUDS, 0.02 * STUDS),
		CFrame.new(centerXM * STUDS, (centerYM - 0.055) * STUDS, (wallZM - 0.012) * STUDS),
		CLOCK_FACE,
		Color3.fromRGB(44, 52, 64),
		"KALENDER\nS  S  R  K  J  S\n1  2  3  4  5  6\n8  9 10 11 12 13\n15 16 17 18 19 20",
		Enum.NormalId.Front,
		Enum.Font.GothamMedium
	)
end

local function makeCornerFlag(parent: Instance, cxM: number, czM: number, floorY: number)
	local flagModel = Instance.new("Model")
	flagModel.Name = "BenderaSudut"
	flagModel.Parent = parent

	local wood = SchoolPalette.Interior.DeskDarkWood
	local woodMat = SchoolPalette.Materials.Wood

	-- Stepped wooden pedestal base
	MapUtils.makeBoxM(
		flagModel,
		"BaseBottom",
		cxM - 0.18,
		czM - 0.18,
		cxM + 0.18,
		czM + 0.18,
		floorY,
		0.07,
		wood,
		woodMat,
		true
	)
	MapUtils.makeBoxM(
		flagModel,
		"BaseTop",
		cxM - 0.11,
		czM - 0.11,
		cxM + 0.11,
		czM + 0.11,
		floorY + 0.07,
		0.07,
		SchoolPalette.Interior.ChairDarkWood,
		woodMat,
		true
	)

	-- Wooden flag pole with gold finial
	local poleH = 2.02
	makeCylinderM(
		flagModel,
		"Pole",
		Vector3.new(cxM, floorY + 0.14 + poleH / 2, czM),
		poleH,
		0.036,
		CFrame.Angles(0, 0, math.rad(90)),
		wood,
		woodMat,
		false
	)
	local finial = MapUtils.makePart(
		flagModel,
		"Finial",
		Vector3.new(0.08 * STUDS, 0.08 * STUDS, 0.08 * STUDS),
		CFrame.new(cxM * STUDS, (floorY + 0.14 + poleH + 0.04) * STUDS, czM * STUDS),
		GOLD_COLOR,
		SchoolPalette.Materials.Silver,
		false
	)
	finial.Shape = Enum.PartType.Ball

	-- Draped Indonesian Red-White cloth panels angled slightly toward room center (-X, -Z)
	local flagTopY = floorY + 0.14 + poleH - 0.06
	local drapeH = 0.86
	local drapeCenterY = flagTopY - drapeH / 2
	local drapeCF = CFrame.new(cxM * STUDS, drapeCenterY * STUDS, czM * STUDS)
		* CFrame.Angles(0, math.rad(35), 0)

	MapUtils.makePart(
		flagModel,
		"FlagRed",
		Vector3.new(0.24 * STUDS, drapeH * STUDS, 0.03 * STUDS),
		drapeCF * CFrame.new(-0.14 * STUDS, 0, -0.02 * STUDS) * CFrame.Angles(0, 0, math.rad(6)),
		SchoolPalette.Courtyard.FlagRed,
		SchoolPalette.Materials.Carpet,
		false
	)
	MapUtils.makePart(
		flagModel,
		"FlagWhite",
		Vector3.new(0.24 * STUDS, (drapeH - 0.04) * STUDS, 0.03 * STUDS),
		drapeCF
			* CFrame.new(-0.32 * STUDS, -0.03 * STUDS, -0.04 * STUDS)
			* CFrame.Angles(0, 0, math.rad(10)),
		SchoolPalette.Courtyard.FlagWhite,
		SchoolPalette.Materials.Carpet,
		false
	)
end

local function makeFramedPortraitSouthWall(
	parent: Instance,
	name: string,
	centerXM: number,
	centerYM: number,
	wallZM: number,
	widthM: number,
	heightM: number,
	label: string,
	isEmblem: boolean
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	-- Outer dark frame mounted on South interior wall facing North (-Z)
	MapUtils.makePart(
		model,
		"Frame",
		Vector3.new(widthM * STUDS, heightM * STUDS, 0.04 * STUDS),
		CFrame.new(centerXM * STUDS, centerYM * STUDS, wallZM * STUDS),
		FRAME_DARK,
		SchoolPalette.Materials.Wood,
		false
	)
	-- Inner cream backing facing North (-Z)
	local innerZ = wallZM - 0.025
	MapUtils.makePart(
		model,
		"Canvas",
		Vector3.new((widthM - 0.06) * STUDS, (heightM - 0.06) * STUDS, 0.02 * STUDS),
		CFrame.new(centerXM * STUDS, centerYM * STUDS, innerZ * STUDS),
		if isEmblem then Color3.fromRGB(252, 246, 224) else PORTRAIT_BG,
		SchoolPalette.Materials.Ceramic,
		false
	)

	if isEmblem then
		-- Stylized Garuda Pancasila gold emblem
		MapUtils.makePart(
			model,
			"Wings",
			Vector3.new(0.30 * STUDS, 0.20 * STUDS, 0.02 * STUDS),
			CFrame.new(centerXM * STUDS, (centerYM + 0.04) * STUDS, (innerZ - 0.015) * STUDS),
			GOLD_COLOR,
			SchoolPalette.Materials.Silver,
			false
		)
		MapUtils.makePart(
			model,
			"Shield",
			Vector3.new(0.12 * STUDS, 0.14 * STUDS, 0.025 * STUDS),
			CFrame.new(centerXM * STUDS, (centerYM + 0.01) * STUDS, (innerZ - 0.02) * STUDS),
			Color3.fromRGB(186, 46, 42),
			SchoolPalette.Materials.Ceramic,
			false
		)
	else
		-- Clean minimalist portrait silhouette
		makeCylinderM(
			model,
			"Head",
			Vector3.new(centerXM, centerYM + 0.07, innerZ - 0.015),
			0.02,
			0.11,
			CFrame.Angles(0, math.rad(90), 0),
			PORTRAIT_SKIN,
			SchoolPalette.Materials.Ceramic,
			false
		)
		MapUtils.makePart(
			model,
			"Shoulders",
			Vector3.new(0.20 * STUDS, 0.14 * STUDS, 0.02 * STUDS),
			CFrame.new(centerXM * STUDS, (centerYM - 0.06) * STUDS, (innerZ - 0.015) * STUDS),
			PORTRAIT_SUIT,
			SchoolPalette.Materials.Ceramic,
			false
		)
	end

	-- Caption strip at bottom of frame facing North (-Z)
	MapUtils.makeSign(
		model,
		"Caption",
		Vector3.new((widthM - 0.08) * STUDS, 0.08 * STUDS, 0.02 * STUDS),
		CFrame.new(
			centerXM * STUDS,
			(centerYM - heightM / 2 + 0.07) * STUDS,
			(innerZ - 0.02) * STUDS
		),
		FRAME_DARK,
		Color3.fromRGB(246, 244, 236),
		label,
		Enum.NormalId.Front,
		Enum.Font.GothamBold
	)
end

local function makeWallClockSouthWall(
	parent: Instance,
	centerXM: number,
	centerYM: number,
	wallZM: number
)
	local clockModel = Instance.new("Model")
	clockModel.Name = "WallClock"
	clockModel.Parent = parent

	makeCylinderM(
		clockModel,
		"Rim",
		Vector3.new(centerXM, centerYM, wallZM),
		0.05,
		0.36,
		CFrame.Angles(0, math.rad(90), 0),
		FRAME_DARK,
		SchoolPalette.Materials.Wood,
		false
	)
	makeCylinderM(
		clockModel,
		"Face",
		Vector3.new(centerXM, centerYM, wallZM - 0.02),
		0.03,
		0.30,
		CFrame.Angles(0, math.rad(90), 0),
		CLOCK_FACE,
		SchoolPalette.Materials.Ceramic,
		false
	)
	-- Clock hands (set around 08:00 exam start time)
	MapUtils.makePart(
		clockModel,
		"HourHand",
		Vector3.new(0.02 * STUDS, 0.09 * STUDS, 0.02 * STUDS),
		CFrame.new((centerXM + 0.03) * STUDS, (centerYM - 0.02) * STUDS, (wallZM - 0.04) * STUDS)
			* CFrame.Angles(0, 0, math.rad(60)),
		FRAME_DARK,
		SchoolPalette.Materials.Iron,
		false
	)
	MapUtils.makePart(
		clockModel,
		"MinuteHand",
		Vector3.new(0.015 * STUDS, 0.12 * STUDS, 0.02 * STUDS),
		CFrame.new(centerXM * STUDS, (centerYM + 0.05) * STUDS, (wallZM - 0.045) * STUDS),
		FRAME_DARK,
		SchoolPalette.Materials.Iron,
		false
	)
end

local function makeCabinet(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorY: number,
	heightM: number,
	facing: "East" | "West" | "North" | "South"
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local wood = SchoolPalette.Interior.DeskDarkWood
	local mat = SchoolPalette.Materials.Wood

	MapUtils.makeBoxM(model, "Body", x1, z1, x2, z2, floorY, heightM, wood, mat, true)
	-- Crown trim lip
	MapUtils.makeBoxM(
		model,
		"TopTrim",
		x1 - 0.02,
		z1 - 0.02,
		x2 + 0.02,
		z2 + 0.02,
		floorY + heightM,
		0.05,
		SchoolPalette.Interior.ChairDarkWood,
		mat,
		false
	)

	-- Center door seam and handles
	if facing == "East" or facing == "West" then
		local midZ = (z1 + z2) / 2
		local faceX = if facing == "East" then x2 + 0.01 else x1 - 0.01
		MapUtils.makeBoxM(
			model,
			"DoorSeam",
			faceX - 0.01,
			midZ - 0.012,
			faceX + 0.01,
			midZ + 0.012,
			floorY + 0.08,
			heightM - 0.16,
			FRAME_DARK,
			mat,
			false
		)
		for _, offsetZ in ipairs({ -0.06, 0.06 }) do
			MapUtils.makeBoxM(
				model,
				"Handle",
				faceX - 0.02,
				midZ + offsetZ - 0.015,
				faceX + 0.02,
				midZ + offsetZ + 0.015,
				floorY + 0.92,
				0.12,
				GOLD_COLOR,
				SchoolPalette.Materials.Silver,
				false
			)
		end
	else
		local midX = (x1 + x2) / 2
		local faceZ = if facing == "South" then z2 + 0.01 else z1 - 0.01
		MapUtils.makeBoxM(
			model,
			"DoorSeam",
			midX - 0.012,
			faceZ - 0.01,
			midX + 0.012,
			faceZ + 0.01,
			floorY + 0.08,
			heightM - 0.16,
			FRAME_DARK,
			mat,
			false
		)
		for _, offsetX in ipairs({ -0.06, 0.06 }) do
			MapUtils.makeBoxM(
				model,
				"Handle",
				midX + offsetX - 0.015,
				faceZ - 0.02,
				midX + offsetX + 0.015,
				faceZ + 0.02,
				floorY + 0.92,
				0.12,
				GOLD_COLOR,
				SchoolPalette.Materials.Silver,
				false
			)
		end
	end
end

local function makeChair(
	parent: Instance,
	name: string,
	cxM: number,
	czM: number,
	floorY: number,
	faceDir: Vector3,
	seatHeightM: number
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local wood = SchoolPalette.Interior.ChairDarkWood
	local mat = SchoolPalette.Materials.Wood
	local w = 0.42
	local d = 0.40
	local flat = Vector3.new(faceDir.X, 0, faceDir.Z).Unit
	local right = Vector3.new(-flat.Z, 0, flat.X)
	local baseCF = CFrame.fromMatrix(
		Vector3.new(cxM * STUDS, floorY * STUDS, czM * STUDS),
		right,
		Vector3.new(0, 1, 0),
		-flat
	)

	-- Seat plank
	MapUtils.makePart(
		model,
		"SeatPlank",
		Vector3.new(w * STUDS, 0.035 * STUDS, d * STUDS),
		baseCF * CFrame.new(0, (seatHeightM - 0.018) * STUDS, 0),
		wood,
		mat,
		true
	)
	-- 4 legs
	local lx = (w / 2 - 0.035) * STUDS
	local lz = (d / 2 - 0.035) * STUDS
	for _, sx in ipairs({ -lx, lx }) do
		for _, sz in ipairs({ -lz, lz }) do
			MapUtils.makePart(
				model,
				"Leg",
				Vector3.new(0.04 * STUDS, (seatHeightM - 0.02) * STUDS, 0.04 * STUDS),
				baseCF * CFrame.new(sx, ((seatHeightM - 0.02) / 2) * STUDS, sz),
				wood,
				mat,
				true
			)
		end
	end
	-- Backrest posts and slat (at +Z local = rear of chair)
	local backH = 0.36
	for _, sx in ipairs({ -lx, lx }) do
		MapUtils.makePart(
			model,
			"BackPost",
			Vector3.new(0.04 * STUDS, backH * STUDS, 0.04 * STUDS),
			baseCF * CFrame.new(sx, (seatHeightM + backH / 2) * STUDS, lz),
			wood,
			mat,
			false
		)
	end
	MapUtils.makePart(
		model,
		"BackSlat",
		Vector3.new(w * STUDS, 0.14 * STUDS, 0.03 * STUDS),
		baseCF * CFrame.new(0, (seatHeightM + backH - 0.09) * STUDS, lz),
		wood,
		mat,
		false
	)
end

local function makeTeacherDesk(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorY: number,
	facing: "East" | "West" | "North" | "South"
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local wood = SchoolPalette.Interior.DeskDarkWood
	local mat = SchoolPalette.Materials.Wood
	local deskH = 0.74
	local midX = (x1 + x2) / 2
	local midZ = (z1 + z2) / 2

	-- Desktop
	MapUtils.makeBoxM(model, "Top", x1, z1, x2, z2, floorY + deskH - 0.04, 0.04, wood, mat, true)

	if facing == "East" or facing == "West" then
		-- Side panels (North & South)
		MapUtils.makeBoxM(
			model,
			"SideN",
			x1 + 0.02,
			z1 + 0.02,
			x2 - 0.02,
			z1 + 0.07,
			floorY,
			deskH - 0.04,
			wood,
			mat,
			true
		)
		MapUtils.makeBoxM(
			model,
			"SideS",
			x1 + 0.02,
			z2 - 0.07,
			x2 - 0.02,
			z2 - 0.02,
			floorY,
			deskH - 0.04,
			wood,
			mat,
			true
		)
		-- Modesty panel on student-facing side
		if facing == "East" then
			MapUtils.makeBoxM(
				model,
				"ModestyPanel",
				x2 - 0.08,
				z1 + 0.05,
				x2 - 0.03,
				z2 - 0.05,
				floorY + 0.06,
				deskH - 0.10,
				wood,
				mat,
				true
			)
		else
			MapUtils.makeBoxM(
				model,
				"ModestyPanel",
				x1 + 0.03,
				z1 + 0.05,
				x1 + 0.08,
				z2 - 0.05,
				floorY + 0.06,
				deskH - 0.10,
				wood,
				mat,
				true
			)
		end
		-- Small stack of books on desktop
		MapUtils.makeBoxM(
			model,
			"Ledger",
			midX - 0.14,
			midZ + 0.12,
			midX + 0.14,
			midZ + 0.34,
			floorY + deskH,
			0.035,
			Color3.fromRGB(48, 92, 146),
			SchoolPalette.Materials.Ceramic,
			false
		)
		MapUtils.makeBoxM(
			model,
			"Notebook",
			midX - 0.12,
			midZ + 0.15,
			midX + 0.12,
			midZ + 0.31,
			floorY + deskH + 0.035,
			0.025,
			Color3.fromRGB(224, 212, 178),
			SchoolPalette.Materials.Ceramic,
			false
		)

		-- Chair behind desk
		local chairX = if facing == "East" then x1 - 0.28 else x2 + 0.28
		local chairDir = if facing == "East" then Vector3.new(1, 0, 0) else Vector3.new(-1, 0, 0)
		makeChair(model, "TeacherChair", chairX, midZ, floorY, chairDir, 0.45)
	else
		-- Side panels (West & East)
		MapUtils.makeBoxM(
			model,
			"SideW",
			x1 + 0.02,
			z1 + 0.02,
			x1 + 0.07,
			z2 - 0.02,
			floorY,
			deskH - 0.04,
			wood,
			mat,
			true
		)
		MapUtils.makeBoxM(
			model,
			"SideE",
			x2 - 0.07,
			z1 + 0.02,
			x2 - 0.02,
			z2 - 0.02,
			floorY,
			deskH - 0.04,
			wood,
			mat,
			true
		)
		-- Modesty panel on student-facing side
		if facing == "North" then
			MapUtils.makeBoxM(
				model,
				"ModestyPanel",
				x1 + 0.05,
				z1 + 0.03,
				x2 - 0.05,
				z1 + 0.08,
				floorY + 0.06,
				deskH - 0.10,
				wood,
				mat,
				true
			)
		else
			MapUtils.makeBoxM(
				model,
				"ModestyPanel",
				x1 + 0.05,
				z2 - 0.08,
				x2 - 0.05,
				z2 - 0.03,
				floorY + 0.06,
				deskH - 0.10,
				wood,
				mat,
				true
			)
		end
		-- Small stack of books on desktop
		MapUtils.makeBoxM(
			model,
			"Ledger",
			x1 + 0.12,
			midZ - 0.14,
			x1 + 0.36,
			midZ + 0.14,
			floorY + deskH,
			0.035,
			Color3.fromRGB(48, 92, 146),
			SchoolPalette.Materials.Ceramic,
			false
		)
		MapUtils.makeBoxM(
			model,
			"Notebook",
			x1 + 0.15,
			midZ - 0.12,
			x1 + 0.33,
			midZ + 0.12,
			floorY + deskH + 0.035,
			0.025,
			Color3.fromRGB(224, 212, 178),
			SchoolPalette.Materials.Ceramic,
			false
		)

		-- Chair behind desk
		local chairZ = if facing == "North" then z2 + 0.28 else z1 - 0.28
		local chairDir = if facing == "North" then Vector3.new(0, 0, -1) else Vector3.new(0, 0, 1)
		makeChair(model, "TeacherChair", midX, chairZ, floorY, chairDir, 0.45)
	end
end

-- Build a double wooden student desk (facing South +Z toward the whiteboard) with 2 ExamSeats
local function makeStudentDoubleDesk(
	parent: Instance,
	deskName: string,
	centerXM: number,
	deskFrontZM: number,
	floorY: number,
	grade: number,
	roomId: string,
	seatIndexWest: number,
	seatIndexEast: number
)
	local model = Instance.new("Model")
	model.Name = deskName
	model.Parent = parent

	local wood = SchoolPalette.Interior.DeskDarkWood
	local chairWood = SchoolPalette.Interior.ChairDarkWood
	local mat = SchoolPalette.Materials.Wood

	local deskDepth = 0.44
	local deskWidth = 1.16
	local deskH = 0.68
	local gap = 0.06
	local benchDepth = 0.25
	local benchH = 0.40

	-- Desktop sits on the South (+Z) side of the desk-bench unit
	local x1 = centerXM - deskWidth / 2
	local x2 = centerXM + deskWidth / 2
	local z2 = deskFrontZM
	local z1 = deskFrontZM - deskDepth

	-- Desktop
	MapUtils.makeBoxM(
		model,
		"Desktop",
		x1,
		z1,
		x2,
		z2,
		floorY + deskH - 0.035,
		0.035,
		wood,
		mat,
		true
	)
	-- Front modesty panel (facing South +Z toward whiteboard)
	MapUtils.makeBoxM(
		model,
		"ModestyPanel",
		x1 + 0.04,
		z2 - 0.055,
		x2 - 0.04,
		z2 - 0.02,
		floorY + 0.22,
		deskH - 0.255,
		wood,
		mat,
		true
	)
	-- Under-desk shelf
	MapUtils.makeBoxM(
		model,
		"Shelf",
		x1 + 0.04,
		z1 + 0.04,
		x2 - 0.04,
		z2 - 0.05,
		floorY + 0.52,
		0.025,
		wood,
		mat,
		true
	)
	-- 4 desk legs
	for _, lx in ipairs({ x1 + 0.025, x2 - 0.065 }) do
		for _, lz in ipairs({ z1 + 0.025, z2 - 0.065 }) do
			MapUtils.makeBoxM(
				model,
				"Leg",
				lx,
				lz,
				lx + 0.04,
				lz + 0.04,
				floorY,
				deskH - 0.035,
				wood,
				mat,
				true
			)
		end
	end

	-- Wooden bench behind the desk (North -Z side)
	local bz2 = z1 - gap
	local bz1 = bz2 - benchDepth
	MapUtils.makeBoxM(
		model,
		"BenchTop",
		x1 + 0.02,
		bz1,
		x2 - 0.02,
		bz2,
		floorY + benchH - 0.035,
		0.035,
		chairWood,
		mat,
		true
	)
	-- Backrest on the North edge of the bench
	MapUtils.makeBoxM(
		model,
		"BenchBack",
		x1 + 0.04,
		bz1,
		x2 - 0.04,
		bz1 + 0.03,
		floorY + benchH + 0.16,
		0.14,
		chairWood,
		mat,
		false
	)
	for _, lx in ipairs({ x1 + 0.06, x2 - 0.10 }) do
		for _, lz in ipairs({ bz1 + 0.02, bz2 - 0.06 }) do
			MapUtils.makeBoxM(
				model,
				"BenchLeg",
				lx,
				lz,
				lx + 0.04,
				lz + 0.04,
				floorY,
				benchH - 0.035,
				chairWood,
				mat,
				true
			)
		end
	end
	-- Backrest support posts
	for _, lx in ipairs({ x1 + 0.06, x2 - 0.10 }) do
		MapUtils.makeBoxM(
			model,
			"BackPost",
			lx,
			bz1,
			lx + 0.035,
			bz1 + 0.035,
			floorY + benchH,
			0.28,
			chairWood,
			mat,
			false
		)
	end

	-- Two ExamSeats on the bench facing South (+Z) straight at the whiteboard
	local seatCenterZ = (bz1 + bz2) / 2
	local seatSpecs = {
		{ offsetX = -0.28, idx = seatIndexWest },
		{ offsetX = 0.28, idx = seatIndexEast },
	}
	for _, spec in ipairs(seatSpecs) do
		local seatPos = Vector3.new(
			(centerXM + spec.offsetX) * STUDS,
			(floorY + benchH + 0.04) * STUDS,
			seatCenterZ * STUDS
		)
		local seat = Instance.new("Seat")
		seat.Name = "ExamSeat"
		seat.Anchored = true
		seat.CanCollide = false
		seat.Transparency = 1
		seat.Size = Vector3.new(0.38 * STUDS, 0.08 * STUDS, 0.36 * STUDS)
		seat.CFrame = CFrame.lookAt(seatPos, seatPos + Vector3.new(0, 0, 1))
		seat:SetAttribute("IsExamDesk", true)
		seat:SetAttribute("Grade", grade)
		seat:SetAttribute("RoomId", roomId)
		seat:SetAttribute("SeatIndex", spec.idx)
		seat:SetAttribute("ForPlayer", spec.idx <= 4)
		seat.Parent = model

		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "ExamPrompt"
		prompt.ActionText = "Duduk & Mulai Ujian"
		prompt.ObjectText = "Kelas " .. tostring(grade)
		prompt.MaxActivationDistance = Config.EXAM_PROMPT_MAX_DISTANCE
		prompt.RequiresLineOfSight = false
		prompt.HoldDuration = 0
		prompt.Parent = seat
	end
end

local function buildClassroom(parent: Folder, z: ZoneDef)
	local grade = z.grade or 1
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)

	local xInnerMin = mt.x_min + WALL_MARGIN_M
	local xInnerMax = mt.x_max - TERRACE_INSET_M - 0.20
	local zInnerMin = mt.z_min + WALL_MARGIN_M
	local zInnerMax = mt.z_max - WALL_MARGIN_M
	local cz = (zInnerMin + zInnerMax) / 2
	local cx = (xInnerMin + xInnerMax) / 2

	-- Wide aluminum-framed whiteboard on SOUTH interior wall (zInnerMax) facing North (-Z)
	local wbZ = zInnerMax - 0.04
	local wbW = 2.80
	local wbH = 1.20
	local wbCenterY = floorY + 1.52

	-- Aluminum frame
	MapUtils.makePart(
		model,
		"WhiteboardFrame",
		Vector3.new((wbW + 0.08) * STUDS, (wbH + 0.08) * STUDS, 0.05 * STUDS),
		CFrame.new(cx * STUDS, wbCenterY * STUDS, wbZ * STUDS),
		SchoolPalette.Interior.WhiteboardAluminum,
		SchoolPalette.Materials.Aluminum,
		false
	)
	-- Whiteboard surface facing North (-Z)
	MapUtils.makeSign(
		model,
		"Whiteboard",
		Vector3.new(wbW * STUDS, wbH * STUDS, 0.03 * STUDS),
		CFrame.new(cx * STUDS, wbCenterY * STUDS, (wbZ - 0.025) * STUDS),
		SchoolPalette.Interior.WhiteboardSurface,
		Color3.fromRGB(54, 72, 92),
		"KELAS " .. tostring(grade) .. "\nSemangat Belajar & Ujian!",
		Enum.NormalId.Front,
		Enum.Font.GothamMedium
	)
	-- Marker tray along bottom of whiteboard
	local trayY = wbCenterY - wbH / 2 - 0.04
	local trayZ = wbZ - 0.06
	MapUtils.makePart(
		model,
		"MarkerTray",
		Vector3.new(wbW * STUDS, 0.035 * STUDS, 0.11 * STUDS),
		CFrame.new(cx * STUDS, trayY * STUDS, trayZ * STUDS),
		SchoolPalette.Interior.WhiteboardAluminum,
		SchoolPalette.Materials.Aluminum,
		false
	)
	-- Colorful board markers & felt eraser resting on the tray
	local trayTopY = trayY + 0.0175
	local markerSpecs = {
		{ name = "MarkerBlack", offsetX = -0.52, color = Color3.fromRGB(34, 36, 40) },
		{ name = "MarkerBlue", offsetX = -0.30, color = Color3.fromRGB(36, 98, 184) },
		{ name = "MarkerRed", offsetX = -0.08, color = Color3.fromRGB(198, 46, 46) },
	}
	for _, mSpec in ipairs(markerSpecs) do
		makeCylinderM(
			model,
			mSpec.name,
			Vector3.new(cx + mSpec.offsetX, trayTopY + 0.012, trayZ - 0.005),
			0.14,
			0.022,
			CFrame.new(),
			mSpec.color,
			SchoolPalette.Materials.Ceramic,
			false
		)
	end
	MapUtils.makePart(
		model,
		"WhiteboardEraserPad",
		Vector3.new(0.14 * STUDS, 0.016 * STUDS, 0.055 * STUDS),
		CFrame.new((cx + 0.36) * STUDS, (trayTopY + 0.008) * STUDS, (trayZ - 0.005) * STUDS),
		Color3.fromRGB(54, 58, 62),
		SchoolPalette.Materials.Carpet,
		false
	)
	MapUtils.makePart(
		model,
		"WhiteboardEraserBody",
		Vector3.new(0.14 * STUDS, 0.028 * STUDS, 0.055 * STUDS),
		CFrame.new((cx + 0.36) * STUDS, (trayTopY + 0.030) * STUDS, (trayZ - 0.005) * STUDS),
		Color3.fromRGB(48, 114, 178),
		SchoolPalette.Materials.Ceramic,
		false
	)

	-- Garuda Pancasila (center), Presiden (west/left), Wapres (east/right) above whiteboard on South wall
	local portraitY = floorY + 2.50
	makeFramedPortraitSouthWall(
		model,
		"GarudaFrame",
		cx,
		portraitY + 0.05,
		wbZ,
		0.46,
		0.50,
		"GARUDA",
		true
	)
	makeFramedPortraitSouthWall(
		model,
		"PresidenFrame",
		cx - 0.74,
		portraitY,
		wbZ,
		0.36,
		0.44,
		"PRESIDEN",
		false
	)
	makeFramedPortraitSouthWall(
		model,
		"WapresFrame",
		cx + 0.74,
		portraitY,
		wbZ,
		0.36,
		0.44,
		"WAPRES",
		false
	)

	-- Wall clock mounted east of whiteboard & wall calendar west of whiteboard on South wall
	makeWallClockSouthWall(model, cx + 1.95, floorY + 2.38, wbZ)
	makeWallCalendarSouthWall(model, cx - 2.05, floorY + 1.65, wbZ)

	-- Standing Indonesian Red-White flag tucked neatly in South-East front corner (clear of doorway)
	makeCornerFlag(model, xInnerMax - 0.36, zInnerMax - 0.36, floorY)

	-- Teacher desk & chair (MejaGuru) near South-West front corner facing North (-Z)
	makeTeacherDesk(
		model,
		"MejaGuru",
		xInnerMin + 0.28,
		zInnerMax - 1.10,
		xInnerMin + 1.32,
		zInnerMax - 0.56,
		floorY,
		"North"
	)

	-- Wooden class cabinet (LemariKelas) tucked neatly in NW corner facing South (+Z)
	makeCabinet(
		model,
		"LemariKelas",
		xInnerMin + 0.12,
		zInnerMin + 0.08,
		xInnerMin + 1.06,
		zInnerMin + 0.52,
		floorY,
		1.86,
		"South"
	)

	-- Educational posters (5S & 18 Karakter) on North interior wall facing South (+Z)
	MapUtils.makeSign(
		model,
		"EduPoster5S",
		Vector3.new(0.66 * STUDS, 0.80 * STUDS, 0.03 * STUDS),
		CFrame.new((cx - 0.85) * STUDS, (floorY + 1.64) * STUDS, (zInnerMin + 0.04) * STUDS),
		Color3.fromRGB(238, 248, 236),
		Color3.fromRGB(36, 98, 56),
		"5S & TATA TERTIB\nSenyum • Salam\nSapa • Sopan • Santun\nJaga Kebersihan Kelas",
		Enum.NormalId.Back,
		Enum.Font.GothamBold
	)
	MapUtils.makeSign(
		model,
		"EduPosterKarakter",
		Vector3.new(0.66 * STUDS, 0.80 * STUDS, 0.03 * STUDS),
		CFrame.new((cx + 1.95) * STUDS, (floorY + 1.64) * STUDS, (zInnerMin + 0.04) * STUDS),
		Color3.fromRGB(244, 246, 254),
		Color3.fromRGB(34, 64, 128),
		"18 KARAKTER\nReligius • Jujur\nDisiplin • Kerja Keras\nMandiri • Cinta Tanah Air",
		Enum.NormalId.Back,
		Enum.Font.GothamBold
	)

	-- Full true-1:1 SD classroom desk grid facing SOUTH (+Z): 3 columns E-W with ~1.0 m aisles
	-- kelas_3, 4, 5 (depth_m = 7.43 m): 4 rows = 12 double desks = 24 ExamSeats
	-- kelas_1, 2, 6 (depth_m = 6.57 m): 3 rows = 9 double desks = 18 ExamSeats
	local colCentersX = { cx - 2.15, cx, cx + 2.15 }
	local rowFrontZs: { number }
	if mt.depth_m >= 7.0 then
		rowFrontZs = { zInnerMax - 1.55, zInnerMax - 2.68, zInnerMax - 3.81, zInnerMax - 4.94 }
	else
		rowFrontZs = { zInnerMax - 1.55, zInnerMax - 2.75, zInnerMax - 3.95 }
	end

	-- Seat indices 1..4 are the 4 front-most easily accessible aisle seats (ForPlayer = true)
	local deskIdx = 0
	for rowIdx, frontZ in ipairs(rowFrontZs) do
		local rowSeatPairs: { { number } }
		if rowIdx == 1 then
			rowSeatPairs = { { 5, 1 }, { 2, 3 }, { 4, 6 } }
		else
			local base = (rowIdx - 1) * 6
			rowSeatPairs = {
				{ base + 1, base + 2 },
				{ base + 3, base + 4 },
				{ base + 5, base + 6 },
			}
		end

		for colIdx, colX in ipairs(colCentersX) do
			deskIdx += 1
			local pair = rowSeatPairs[colIdx]
			makeStudentDoubleDesk(
				model,
				"StudentDesk_" .. tostring(deskIdx),
				colX,
				frontZ,
				floorY,
				grade,
				z.id,
				pair[1],
				pair[2]
			)
		end
	end

	-- Proctor patrol waypoints along unobstructed front aisle (zInnerMax - 1.25) and East-center aisle (cx + 1.07)
	local wpFolder = Instance.new("Folder")
	wpFolder.Name = "PatrolWaypoints"
	wpFolder.Parent = model

	local waypointPositions = {
		Vector2.new(cx - 1.07, zInnerMax - 1.25),
		Vector2.new(cx + 1.07, zInnerMax - 1.25),
		Vector2.new(cx + 1.07, cz),
		Vector2.new(cx + 1.07, zInnerMin + 0.65),
	}
	for i, wpPos in ipairs(waypointPositions) do
		local wp = MapUtils.makePart(
			wpFolder,
			"WP_" .. tostring(i),
			Vector3.new(0.4, 0.2, 0.4),
			CFrame.new(wpPos.X * STUDS, (floorY + 0.12) * STUDS, wpPos.Y * STUDS),
			Color3.fromRGB(255, 255, 0),
			Enum.Material.SmoothPlastic,
			false,
			1
		)
		wp:SetAttribute("Order", i)
	end

	-- Ceiling fan (center) & 2 warm ceiling lamps scaled for the full-size classroom
	addCeilingFan(model, cx, cz, ceilingY - 0.08)
	addCeilingLamp(model, "CeilingLamp_W", cx - 1.95, cz, ceilingY - 0.08, 0.95, 28)
	addCeilingLamp(model, "CeilingLamp_E", cx + 1.95, cz, ceilingY - 0.08, 0.95, 28)
end

local function buildRuangGuru(parent: Folder, z: ZoneDef)
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)

	local xInnerMin = mt.x_min + WALL_MARGIN_M
	local xInnerMax = mt.x_max - TERRACE_INSET_M - 0.20
	local zInnerMin = mt.z_min + WALL_MARGIN_M
	local zInnerMax = mt.z_max - WALL_MARGIN_M
	local cz = (zInnerMin + zInnerMax) / 2
	local cx = (xInnerMin + xInnerMax) / 2

	-- Wall data boards on West wall facing East
	local boardX = xInnerMin + 0.05
	MapUtils.makeSign(
		model,
		"JadwalKegiatanBoard",
		Vector3.new(0.04 * STUDS, 0.80 * STUDS, 1.04 * STUDS),
		CFrame.new(boardX * STUDS, (floorY + 1.68) * STUDS, (zInnerMin + 0.72) * STUDS),
		SchoolPalette.Interior.WhiteboardSurface,
		Color3.fromRGB(28, 64, 118),
		"JADWAL KEGIATAN\n• Upacara Senin\n• Literasi Pagi\n• KBM & Ujian",
		Enum.NormalId.Right,
		Enum.Font.GothamBold
	)
	MapUtils.makeSign(
		model,
		"DataIndukBoard",
		Vector3.new(0.04 * STUDS, 0.80 * STUDS, 1.04 * STUDS),
		CFrame.new(boardX * STUDS, (floorY + 1.68) * STUDS, cz * STUDS),
		Color3.fromRGB(244, 248, 240),
		Color3.fromRGB(36, 92, 54),
		"DATA INDUK HIDUP\nNPSN: 20400659\nAkreditasi: A\n±124 Siswa • 9 Guru",
		Enum.NormalId.Right,
		Enum.Font.GothamBold
	)
	MapUtils.makeSign(
		model,
		"ProgramKepsekBoard",
		Vector3.new(0.04 * STUDS, 0.80 * STUDS, 1.04 * STUDS),
		CFrame.new(boardX * STUDS, (floorY + 1.68) * STUDS, (zInnerMax - 0.72) * STUDS),
		Color3.fromRGB(252, 248, 234),
		Color3.fromRGB(112, 68, 32),
		"PROGRAM KERJA\nKEPALA SEKOLAH\nKurikulum Merdeka\nRamah Anak",
		Enum.NormalId.Right,
		Enum.Font.GothamBold
	)

	-- Papan Rapor Sekolah on North wall with ReportPrompt
	local reportX = xInnerMin + 1.70
	local reportBoard = MapUtils.makeSign(
		model,
		"PapanRapor",
		Vector3.new(1.30 * STUDS, 0.88 * STUDS, 0.05 * STUDS),
		CFrame.new(reportX * STUDS, (floorY + 1.62) * STUDS, (zInnerMin + 0.06) * STUDS),
		SchoolPalette.Interior.WhiteboardSurface,
		Color3.fromRGB(28, 72, 134),
		"PAPAN RAPOR\nSD NEGERI CIMPON\n(Lihat Nilai & Lencana)",
		Enum.NormalId.Back,
		Enum.Font.GothamBold
	)
	-- Wood border behind Papan Rapor
	MapUtils.makePart(
		model,
		"PapanRaporFrame",
		Vector3.new(1.38 * STUDS, 0.96 * STUDS, 0.04 * STUDS),
		CFrame.new(reportX * STUDS, (floorY + 1.62) * STUDS, (zInnerMin + 0.04) * STUDS),
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		false
	)
	local reportPrompt = Instance.new("ProximityPrompt")
	reportPrompt.Name = "ReportPrompt"
	reportPrompt.ActionText = "Lihat Rapor"
	reportPrompt.ObjectText = "Papan Rapor Sekolah"
	reportPrompt.MaxActivationDistance = Config.EXAM_PROMPT_MAX_DISTANCE
	reportPrompt.RequiresLineOfSight = false
	reportPrompt.HoldDuration = 0
	reportPrompt.Parent = reportBoard

	-- Wooden trophy cabinet (R. TAMU) on North-East wall (clear of East doorway)
	local cabX1 = xInnerMax - 1.85
	local cabX2 = xInnerMax - 0.45
	local cabZ1 = zInnerMin + 0.06
	local cabZ2 = zInnerMin + 0.46
	local cabModel = Instance.new("Model")
	cabModel.Name = "TrophyCabinet"
	cabModel.Parent = model

	MapUtils.makeBoxM(
		cabModel,
		"Back",
		cabX1,
		cabZ1,
		cabX2,
		cabZ1 + 0.05,
		floorY,
		1.88,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		cabModel,
		"SideW",
		cabX1,
		cabZ1,
		cabX1 + 0.05,
		cabZ2,
		floorY,
		1.88,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		cabModel,
		"SideE",
		cabX2 - 0.05,
		cabZ1,
		cabX2,
		cabZ2,
		floorY,
		1.88,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		cabModel,
		"Base",
		cabX1,
		cabZ1,
		cabX2,
		cabZ2,
		floorY,
		0.55,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	for _, shelfY in ipairs({ floorY + 0.96, floorY + 1.40, floorY + 1.84 }) do
		MapUtils.makeBoxM(
			cabModel,
			"Shelf",
			cabX1,
			cabZ1,
			cabX2,
			cabZ2,
			shelfY,
			0.04,
			SchoolPalette.Interior.DeskDarkWood,
			SchoolPalette.Materials.Wood,
			true
		)
	end
	MapUtils.makeSign(
		cabModel,
		"CabinetSign",
		Vector3.new(0.96 * STUDS, 0.24 * STUDS, 0.04 * STUDS),
		CFrame.new(((cabX1 + cabX2) / 2) * STUDS, (floorY + 2.02) * STUDS, (cabZ2 - 0.02) * STUDS),
		SchoolPalette.Exterior.SignBackground,
		SchoolPalette.Exterior.SignTextBlue,
		"R. TAMU",
		Enum.NormalId.Back,
		Enum.Font.GothamBold
	)
	-- Golden trophy cups on shelves
	for _, shelfY in ipairs({ floorY + 0.59, floorY + 1.00, floorY + 1.44 }) do
		for i = 0, 2 do
			local tx = cabX1 + 0.28 + i * 0.42
			local tz = (cabZ1 + cabZ2) / 2 + 0.04
			makeCylinderM(
				cabModel,
				"TrophyBase",
				Vector3.new(tx, shelfY + 0.04, tz),
				0.08,
				0.11,
				CFrame.Angles(0, 0, math.rad(90)),
				FRAME_DARK,
				SchoolPalette.Materials.Wood,
				false
			)
			makeCylinderM(
				cabModel,
				"TrophyCup",
				Vector3.new(tx, shelfY + 0.18, tz),
				0.20,
				0.14,
				CFrame.Angles(0, 0, math.rad(90)),
				GOLD_COLOR,
				SchoolPalette.Materials.Silver,
				false
			)
		end
	end

	-- Two teacher work desks & chairs arranged neatly on West-Center half
	makeTeacherDesk(
		model,
		"GuruDesk_1",
		xInnerMin + 1.05,
		cz - 1.25,
		xInnerMin + 1.65,
		cz - 0.15,
		floorY,
		"East"
	)
	makeTeacherDesk(
		model,
		"GuruDesk_2",
		xInnerMin + 1.05,
		cz + 0.25,
		xInnerMin + 1.65,
		cz + 1.35,
		floorY,
		"East"
	)

	-- Guest sofa + coffee table (South-East area, clear of East doorway)
	local sofaX1 = xInnerMax - 2.25
	local sofaX2 = xInnerMax - 0.65
	local sofaZ1 = zInnerMax - 0.72
	local sofaZ2 = zInnerMax - 0.14
	MapUtils.makeBoxM(
		model,
		"SofaBase",
		sofaX1,
		sofaZ1,
		sofaX2,
		sofaZ2,
		floorY,
		0.38,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		model,
		"SofaCushion",
		sofaX1 + 0.04,
		sofaZ1 + 0.02,
		sofaX2 - 0.04,
		sofaZ2 - 0.08,
		floorY + 0.38,
		0.10,
		SOFA_FABRIC,
		SchoolPalette.Materials.Carpet,
		true
	)
	MapUtils.makeBoxM(
		model,
		"SofaBack",
		sofaX1 + 0.04,
		sofaZ2 - 0.14,
		sofaX2 - 0.04,
		sofaZ2 - 0.02,
		floorY + 0.38,
		0.44,
		SOFA_FABRIC,
		SchoolPalette.Materials.Carpet,
		true
	)
	-- Coffee table
	MapUtils.makeBoxM(
		model,
		"CoffeeTable",
		sofaX1 + 0.24,
		sofaZ1 - 0.72,
		sofaX2 - 0.24,
		sofaZ1 - 0.20,
		floorY,
		0.44,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)

	addCeilingFan(model, cx, cz, ceilingY - 0.08)
	addCeilingLamp(model, "CeilingLamp_W", cx - 1.85, cz, ceilingY - 0.08, 0.9, 26)
	addCeilingLamp(model, "CeilingLamp_E", cx + 1.85, cz, ceilingY - 0.08, 0.9, 26)
end

local function buildBookshelf(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorY: number,
	facing: "East" | "West" | "North" | "South"
)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local wood = SchoolPalette.Interior.DeskDarkWood
	local mat = SchoolPalette.Materials.Wood
	local h = 2.02

	MapUtils.makeBoxM(model, "Frame", x1, z1, x2, z2, floorY, h, wood, mat, true)
	-- Shelves & colorful book clusters protruding slightly toward the room interior
	local shelfLevels = { 0.14, 0.58, 1.02, 1.46 }
	local alongZ = facing == "East" or facing == "West"
	for sIdx, level in ipairs(shelfLevels) do
		local bookBaseY = floorY + level
		if alongZ then
			local len = z2 - z1 - 0.16
			local segs = 6
			local segLen = len / segs
			local bx1 = if facing == "East" then x1 + 0.06 else x1 - 0.02
			local bx2 = if facing == "East" then x2 + 0.02 else x2 - 0.06
			for i = 1, segs do
				local bz1 = z1 + 0.08 + (i - 1) * segLen + 0.015
				local bz2 = bz1 + segLen - 0.03
				local bh = 0.24 + ((i + sIdx) % 3) * 0.04
				local col = BOOK_COLORS[((i * 2 + sIdx) % #BOOK_COLORS) + 1]
				MapUtils.makeBoxM(
					model,
					"Books_" .. tostring(sIdx) .. "_" .. tostring(i),
					bx1,
					bz1,
					bx2,
					bz2,
					bookBaseY,
					bh,
					col,
					SchoolPalette.Materials.Ceramic,
					false
				)
			end
		else
			local len = x2 - x1 - 0.16
			local segs = 6
			local segLen = len / segs
			local bz1 = if facing == "North" then z1 - 0.02 else z1 + 0.06
			local bz2 = if facing == "North" then z2 - 0.06 else z2 + 0.02
			for i = 1, segs do
				local bx1 = x1 + 0.08 + (i - 1) * segLen + 0.015
				local bx2 = bx1 + segLen - 0.03
				local bh = 0.24 + ((i + sIdx) % 3) * 0.04
				local col = BOOK_COLORS[((i * 3 + sIdx) % #BOOK_COLORS) + 1]
				MapUtils.makeBoxM(
					model,
					"Books_" .. tostring(sIdx) .. "_" .. tostring(i),
					bx1,
					bz1,
					bx2,
					bz2,
					bookBaseY,
					bh,
					col,
					SchoolPalette.Materials.Ceramic,
					false
				)
			end
		end
	end
end

local function buildPerpustakaan(parent: Folder, z: ZoneDef)
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)

	-- Match SchoolBuilder LIBRARY_PORCH_M = 1.40 on North side so nothing clips the front wall
	local xInnerMin = mt.x_min + 0.25
	local xInnerMax = mt.x_max - 0.25
	local zInnerMin = mt.z_min + 1.40 + 0.22
	local zInnerMax = mt.z_max - 0.25
	local cx = (xInnerMin + xInnerMax) / 2
	local cz = (zInnerMin + zInnerMax) / 2

	-- 3 tall wooden bookshelves along West wall
	local shelfSpanZ = (zInnerMax - zInnerMin - 1.60) / 3
	for sIdx = 1, 3 do
		local sz1 = zInnerMin + 0.55 + (sIdx - 1) * (shelfSpanZ + 0.25)
		local sz2 = sz1 + math.min(2.40, shelfSpanZ)
		buildBookshelf(
			model,
			"Bookshelf_W" .. tostring(sIdx),
			xInnerMin + 0.06,
			sz1,
			xInnerMin + 0.48,
			sz2,
			floorY,
			"East"
		)
	end

	-- 2 tall wooden bookshelves along South wall
	buildBookshelf(
		model,
		"Bookshelf_S1",
		cx - 3.30,
		zInnerMax - 0.48,
		cx - 0.55,
		zInnerMax - 0.06,
		floorY,
		"North"
	)
	buildBookshelf(
		model,
		"Bookshelf_S2",
		cx + 0.55,
		zInnerMax - 0.48,
		cx + 3.30,
		zInnerMax - 0.06,
		floorY,
		"North"
	)

	-- 2 tall wooden bookshelves along East wall (south of circulation area)
	buildBookshelf(
		model,
		"Bookshelf_E1",
		xInnerMax - 0.48,
		zInnerMin + 2.80,
		xInnerMax - 0.06,
		zInnerMin + 5.20,
		floorY,
		"West"
	)
	buildBookshelf(
		model,
		"Bookshelf_E2",
		xInnerMax - 0.48,
		zInnerMin + 5.80,
		xInnerMax - 0.06,
		zInnerMin + 8.20,
		floorY,
		"West"
	)

	-- 4 low wooden reading tables arranged in a spacious 2x2 grid with central entrance aisle
	local tableSpecs = {
		{ x = cx - 1.90, z = zInnerMin + 3.55 },
		{ x = cx + 1.90, z = zInnerMin + 3.55 },
		{ x = cx - 1.90, z = zInnerMin + 6.45 },
		{ x = cx + 1.90, z = zInnerMin + 6.45 },
	}
	for tIdx, spec in ipairs(tableSpecs) do
		local tableCX = spec.x
		local tz = spec.z
		local tName = "ReadingTable_" .. tostring(tIdx)
		MapUtils.makeBoxM(
			model,
			tName,
			tableCX - 0.82,
			tz - 0.46,
			tableCX + 0.82,
			tz + 0.46,
			floorY + 0.54,
			0.04,
			SchoolPalette.Interior.DeskDarkWood,
			SchoolPalette.Materials.Wood,
			true
		)
		for _, lx in ipairs({ tableCX - 0.74, tableCX + 0.70 }) do
			for _, lz in ipairs({ tz - 0.38, tz + 0.34 }) do
				MapUtils.makeBoxM(
					model,
					tName .. "_Leg",
					lx,
					lz,
					lx + 0.05,
					lz + 0.05,
					floorY,
					0.54,
					SchoolPalette.Interior.DeskDarkWood,
					SchoolPalette.Materials.Wood,
					true
				)
			end
		end
		-- Small open book prop on table
		MapUtils.makeBoxM(
			model,
			tName .. "_Book",
			tableCX - 0.16,
			tz - 0.12,
			tableCX + 0.16,
			tz + 0.12,
			floorY + 0.58,
			0.03,
			BOOK_COLORS[(tIdx % #BOOK_COLORS) + 1],
			SchoolPalette.Materials.Ceramic,
			false
		)
		-- 4 low reading chairs around each table
		makeChair(
			model,
			tName .. "_ChairN1",
			tableCX - 0.42,
			tz - 0.72,
			floorY,
			Vector3.new(0, 0, 1),
			0.34
		)
		makeChair(
			model,
			tName .. "_ChairN2",
			tableCX + 0.42,
			tz - 0.72,
			floorY,
			Vector3.new(0, 0, 1),
			0.34
		)
		makeChair(
			model,
			tName .. "_ChairS1",
			tableCX - 0.42,
			tz + 0.72,
			floorY,
			Vector3.new(0, 0, -1),
			0.34
		)
		makeChair(
			model,
			tName .. "_ChairS2",
			tableCX + 0.42,
			tz + 0.72,
			floorY,
			Vector3.new(0, 0, -1),
			0.34
		)
	end

	-- Circulation desk cleanly inside North-East area (clear of North doorway)
	local deskX1 = xInnerMax - 2.95
	local deskX2 = xInnerMax - 1.05
	local deskZ1 = zInnerMin + 0.65
	local deskZ2 = zInnerMin + 1.25
	MapUtils.makeBoxM(
		model,
		"CirculationDesk",
		deskX1,
		deskZ1,
		deskX2,
		deskZ2,
		floorY,
		0.90,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeSign(
		model,
		"LibrarySign",
		Vector3.new(1.50 * STUDS, 0.36 * STUDS, 0.04 * STUDS),
		CFrame.new(
			((deskX1 + deskX2) / 2) * STUDS,
			(floorY + 0.56) * STUDS,
			(deskZ1 - 0.02) * STUDS
		),
		SchoolPalette.Interior.LibraryWallLimeGreen,
		Color3.fromRGB(248, 250, 246),
		"PERPUSTAKAAN\nTUNAS ILMU",
		Enum.NormalId.Front,
		Enum.Font.GothamBold
	)
	makeChair(
		model,
		"LibrarianChair",
		(deskX1 + deskX2) / 2,
		deskZ2 + 0.38,
		floorY,
		Vector3.new(0, 0, -1),
		0.45
	)

	addCeilingFan(model, cx - 2.20, cz, ceilingY - 0.08)
	addCeilingFan(model, cx + 2.20, cz, ceilingY - 0.08)
	addCeilingLamp(model, "CeilingLamp_NW", cx - 2.40, cz - 2.20, ceilingY - 0.08, 0.9, 28)
	addCeilingLamp(model, "CeilingLamp_NE", cx + 2.40, cz - 2.20, ceilingY - 0.08, 0.9, 28)
	addCeilingLamp(model, "CeilingLamp_SW", cx - 2.40, cz + 2.20, ceilingY - 0.08, 0.9, 28)
	addCeilingLamp(model, "CeilingLamp_SE", cx + 2.40, cz + 2.20, ceilingY - 0.08, 0.9, 28)
end

local function buildMushola(parent: Folder, z: ZoneDef)
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)

	-- Keep carpet cleanly inside the enclosed prayer hall (East veranda 1.30 m, South veranda 0.45 m)
	local x1 = mt.x_min + 0.25
	local x2 = mt.x_max - 1.30 - 0.20
	local z1 = mt.z_min + 0.25
	local z2 = mt.z_max - 0.45 - 0.20
	local cz = (z1 + z2) / 2
	local cx = (x1 + x2) / 2

	-- Full red prayer carpet
	MapUtils.makeBoxM(
		model,
		"PrayerCarpet",
		x1 + 0.18,
		z1 + 0.22,
		x2 - 0.14,
		z2 - 0.22,
		floorY,
		0.03,
		SchoolPalette.Mushola.CarpetRed,
		SchoolPalette.Materials.Carpet,
		false
	)

	-- Gold-cream shaf (prayer row) stripes running North-South facing West (Qibla)
	local rowX = x1 + 1.10
	while rowX < x2 - 0.42 do
		MapUtils.makeBoxM(
			model,
			"ShafLine",
			rowX,
			z1 + 0.22,
			rowX + 0.05,
			z2 - 0.22,
			floorY + 0.031,
			0.008,
			SHAF_GOLD,
			SchoolPalette.Materials.Carpet,
			false
		)
		rowX += 1.10
	end

	-- Green-and-gold mihrab arch trim on West (Qibla) wall
	local mihrabX = mt.x_min + 0.22
	MapUtils.makePart(
		model,
		"MihrabPanel",
		Vector3.new(0.06 * STUDS, 2.45 * STUDS, 1.72 * STUDS),
		CFrame.new(mihrabX * STUDS, (floorY + 1.22) * STUDS, cz * STUDS),
		MIHRAB_GREEN,
		SchoolPalette.Materials.Ceramic,
		false
	)
	for _, pz in ipairs({ cz - 0.88, cz + 0.88 }) do
		MapUtils.makePart(
			model,
			"MihrabPillar",
			Vector3.new(0.14 * STUDS, 2.18 * STUDS, 0.14 * STUDS),
			CFrame.new((mihrabX + 0.04) * STUDS, (floorY + 1.09) * STUDS, pz * STUDS),
			SchoolPalette.Mushola.BrightGreenWall,
			SchoolPalette.Materials.Ceramic,
			false
		)
		MapUtils.makePart(
			model,
			"MihrabCap",
			Vector3.new(0.16 * STUDS, 0.10 * STUDS, 0.16 * STUDS),
			CFrame.new((mihrabX + 0.04) * STUDS, (floorY + 2.20) * STUDS, pz * STUDS),
			GOLD_COLOR,
			SchoolPalette.Materials.Silver,
			false
		)
	end
	-- Stepped arch crown trim in gold
	MapUtils.makePart(
		model,
		"MihrabArchBase",
		Vector3.new(0.14 * STUDS, 0.14 * STUDS, 1.94 * STUDS),
		CFrame.new((mihrabX + 0.04) * STUDS, (floorY + 2.32) * STUDS, cz * STUDS),
		GOLD_COLOR,
		SchoolPalette.Materials.Silver,
		false
	)
	MapUtils.makePart(
		model,
		"MihrabArchPeak",
		Vector3.new(0.14 * STUDS, 0.22 * STUDS, 1.18 * STUDS),
		CFrame.new((mihrabX + 0.04) * STUDS, (floorY + 2.50) * STUDS, cz * STUDS),
		GOLD_COLOR,
		SchoolPalette.Materials.Silver,
		false
	)
	MapUtils.makePart(
		model,
		"MihrabFinial",
		Vector3.new(0.12 * STUDS, 0.22 * STUDS, 0.44 * STUDS),
		CFrame.new((mihrabX + 0.04) * STUDS, (floorY + 2.68) * STUDS, cz * STUDS),
		GOLD_COLOR,
		SchoolPalette.Materials.Silver,
		false
	)

	-- Stepped wooden mimbar (pulpit) beside mihrab on North-West side facing East
	local mimbarModel = Instance.new("Model")
	mimbarModel.Name = "Mimbar"
	mimbarModel.Parent = model
	local mx1 = x1 + 0.16
	local mx2 = x1 + 0.88
	local mz1 = cz - 2.05
	local mz2 = cz - 1.25
	MapUtils.makeBoxM(
		mimbarModel,
		"Platform",
		mx1,
		mz1,
		mx2,
		mz2,
		floorY + 0.03,
		0.22,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		mimbarModel,
		"FrontPodium",
		mx2 - 0.18,
		mz1 + 0.04,
		mx2,
		mz2 - 0.04,
		floorY + 0.25,
		0.92,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		mimbarModel,
		"TopDesk",
		mx2 - 0.28,
		mz1 + 0.02,
		mx2 + 0.04,
		mz2 - 0.02,
		floorY + 1.17,
		0.05,
		SchoolPalette.Interior.ChairDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	MapUtils.makeBoxM(
		mimbarModel,
		"GoldTrim",
		mx2 - 0.01,
		mz1 + 0.14,
		mx2 + 0.02,
		mz2 - 0.14,
		floorY + 0.66,
		0.14,
		GOLD_COLOR,
		SchoolPalette.Materials.Silver,
		false
	)

	-- Wooden mushaf shelf tucked neatly against North-West corner
	local shelfX1 = x1 + 0.06
	local shelfX2 = x1 + 0.46
	local shelfZ1 = z1 + 0.28
	local shelfZ2 = z1 + 1.65
	MapUtils.makeBoxM(
		model,
		"MushafShelf",
		shelfX1,
		shelfZ1,
		shelfX2,
		shelfZ2,
		floorY,
		1.20,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	for i = 0, 5 do
		MapUtils.makeBoxM(
			model,
			"Mushaf_" .. tostring(i),
			shelfX1 + 0.08,
			shelfZ1 + 0.14 + i * 0.19,
			shelfX2 + 0.02,
			shelfZ1 + 0.27 + i * 0.19,
			floorY + 0.90,
			0.22,
			if i % 2 == 0 then MIHRAB_GREEN else Color3.fromRGB(142, 46, 46),
			SchoolPalette.Materials.Ceramic,
			false
		)
	end
	-- Wooden lectern (rekal) on South side of mihrab
	MapUtils.makeBoxM(
		model,
		"LecternBase",
		x1 + 0.45,
		cz + 1.15,
		x1 + 0.85,
		cz + 1.55,
		floorY + 0.03,
		0.32,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)

	addCeilingFan(model, cx, cz, ceilingY - 0.30)
	addCeilingLamp(model, "CeilingLamp_N", cx, cz - 1.90, ceilingY - 0.25, 0.95, 30)
	addCeilingLamp(model, "CeilingLamp_S", cx, cz + 1.90, ceilingY - 0.25, 0.95, 30)
end

local function buildRuangAlatOlahraga(parent: Folder, z: ZoneDef)
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)

	local xInnerMin = mt.x_min + WALL_MARGIN_M
	local xInnerMax = mt.x_max - TERRACE_INSET_M - 0.20
	local zInnerMin = mt.z_min + WALL_MARGIN_M
	local zInnerMax = mt.z_max - WALL_MARGIN_M
	local cx = (xInnerMin + xInnerMax) / 2
	local cz = (zInnerMin + zInnerMax) / 2

	-- Wide metal storage rack against North wall
	local rx1 = xInnerMin + 0.40
	local rx2 = xInnerMin + 3.60
	local rz1 = zInnerMin + 0.08
	local rz2 = zInnerMin + 0.56
	for _, px in ipairs({ rx1, (rx1 + rx2) / 2 - 0.025, rx2 - 0.05 }) do
		for _, pz in ipairs({ rz1, rz2 - 0.05 }) do
			MapUtils.makeBoxM(
				model,
				"RackPost",
				px,
				pz,
				px + 0.05,
				pz + 0.05,
				floorY,
				1.88,
				METAL_RACK,
				SchoolPalette.Materials.Iron,
				true
			)
		end
	end
	for _, shY in ipairs({ floorY + 0.26, floorY + 0.86, floorY + 1.46 }) do
		MapUtils.makeBoxM(
			model,
			"RackShelf",
			rx1,
			rz1,
			rx2,
			rz2,
			shY,
			0.04,
			METAL_RACK,
			SchoolPalette.Materials.Iron,
			true
		)
	end

	-- Colorful sports balls on rack shelves
	local ballSpecs = {
		{
			x = rx1 + 0.38,
			y = floorY + 0.42,
			color = Color3.fromRGB(242, 242, 240),
			name = "SoccerBall_1",
		},
		{
			x = rx1 + 0.80,
			y = floorY + 0.42,
			color = Color3.fromRGB(242, 242, 240),
			name = "SoccerBall_2",
		},
		{
			x = rx1 + 1.25,
			y = floorY + 0.42,
			color = Color3.fromRGB(218, 102, 34),
			name = "BasketBall_1",
		},
		{
			x = rx1 + 1.95,
			y = floorY + 0.42,
			color = Color3.fromRGB(218, 102, 34),
			name = "BasketBall_2",
		},
		{
			x = rx1 + 2.40,
			y = floorY + 0.42,
			color = Color3.fromRGB(218, 102, 34),
			name = "BasketBall_3",
		},
		{
			x = rx1 + 0.50,
			y = floorY + 1.02,
			color = Color3.fromRGB(238, 206, 56),
			name = "VolleyBall_1",
		},
		{
			x = rx1 + 0.95,
			y = floorY + 1.02,
			color = Color3.fromRGB(52, 118, 194),
			name = "VolleyBall_2",
		},
		{
			x = rx1 + 1.95,
			y = floorY + 1.02,
			color = Color3.fromRGB(238, 206, 56),
			name = "VolleyBall_3",
		},
		{
			x = rx1 + 2.45,
			y = floorY + 1.02,
			color = Color3.fromRGB(52, 118, 194),
			name = "VolleyBall_4",
		},
	}
	for _, b in ipairs(ballSpecs) do
		local ball = MapUtils.makePart(
			model,
			b.name,
			Vector3.new(0.24 * STUDS, 0.24 * STUDS, 0.24 * STUDS),
			CFrame.new(b.x * STUDS, b.y * STUDS, ((rz1 + rz2) / 2) * STUDS),
			b.color,
			SchoolPalette.Materials.Ceramic,
			false
		)
		ball.Shape = Enum.PartType.Ball
	end

	-- Stacked orange cones on floor (clear of East doorway)
	for stackIdx, sx in ipairs({ rx2 + 0.45, rx2 + 0.90 }) do
		for i = 0, 3 do
			local coneY = floorY + 0.08 + i * 0.09
			makeCylinderM(
				model,
				"Cone_" .. tostring(stackIdx) .. "_" .. tostring(i),
				Vector3.new(sx, coneY, rz1 + 0.28),
				0.14,
				0.24 - i * 0.035,
				CFrame.Angles(0, 0, math.rad(90)),
				SchoolPalette.SportEquipment.ConeOrange,
				SchoolPalette.Materials.Ceramic,
				false
			)
		end
	end

	-- Rolled blue and green gym mats near South-West floor
	local matSpecs = {
		{
			x = xInnerMin + 1.25,
			z = zInnerMax - 0.30,
			y = floorY + 0.14,
			color = Color3.fromRGB(48, 108, 178),
			name = "GymMatBlue",
		},
		{
			x = xInnerMin + 1.25,
			z = zInnerMax - 0.64,
			y = floorY + 0.14,
			color = Color3.fromRGB(58, 148, 88),
			name = "GymMatGreen",
		},
		{
			x = xInnerMin + 3.05,
			z = zInnerMax - 0.30,
			y = floorY + 0.14,
			color = Color3.fromRGB(198, 68, 56),
			name = "GymMatRed",
		},
	}
	for _, mSpec in ipairs(matSpecs) do
		makeCylinderM(
			model,
			mSpec.name,
			Vector3.new(mSpec.x, mSpec.y, mSpec.z),
			1.50,
			0.26,
			CFrame.new(),
			mSpec.color,
			SchoolPalette.Materials.Carpet,
			true
		)
	end

	addCeilingLamp(model, "CeilingLamp_W", cx - 1.80, cz, ceilingY - 0.08, 0.85, 24)
	addCeilingLamp(model, "CeilingLamp_E", cx + 1.80, cz, ceilingY - 0.08, 0.85, 24)
end

local function buildKantin(parent: Folder, z: ZoneDef)
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)
	local cx = (mt.x_min + mt.x_max) / 2
	local cz = (mt.z_min + mt.z_max) / 2

	-- Interior serving counter aligned with SchoolBuilder's East serving window (z_min + 1.75 .. 3.85)
	local counterX1 = mt.x_max - 0.92
	local counterX2 = mt.x_max - 0.34
	local counterZ1 = mt.z_min + 1.75
	local counterZ2 = math.min(mt.z_max - 0.45, mt.z_min + 4.15)

	MapUtils.makeBoxM(
		model,
		"CounterBase",
		counterX1,
		counterZ1,
		counterX2,
		counterZ2,
		floorY,
		0.84,
		SchoolPalette.Exterior.TerracePillarWhite,
		SchoolPalette.Materials.Ceramic,
		true
	)
	MapUtils.makeBoxM(
		model,
		"CounterTop",
		counterX1 - 0.05,
		counterZ1 - 0.04,
		counterX2 + 0.05,
		counterZ2 + 0.04,
		floorY + 0.84,
		0.05,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)

	-- Snack jars on countertop
	local jarColors = {
		Color3.fromRGB(224, 154, 48),
		Color3.fromRGB(198, 68, 56),
		Color3.fromRGB(76, 158, 72),
		Color3.fromRGB(186, 128, 72),
	}
	local jarSpan = math.max(0.4, (counterZ2 - counterZ1 - 0.50) / math.max(1, #jarColors - 1))
	for i, jCol in ipairs(jarColors) do
		local jz = counterZ1 + 0.25 + (i - 1) * jarSpan
		local jx = (counterX1 + counterX2) / 2
		makeCylinderM(
			model,
			"SnackJar_" .. tostring(i),
			Vector3.new(jx, floorY + 1.00, jz),
			0.22,
			0.16,
			CFrame.Angles(0, 0, math.rad(90)),
			jCol,
			SchoolPalette.Materials.Glass,
			false,
			0.25
		)
		makeCylinderM(
			model,
			"JarLid_" .. tostring(i),
			Vector3.new(jx, floorY + 1.12, jz),
			0.03,
			0.17,
			CFrame.Angles(0, 0, math.rad(90)),
			Color3.fromRGB(218, 58, 52),
			SchoolPalette.Materials.Ceramic,
			false
		)
	end

	-- 2 neat wooden dining tables + benches along West side (clear of North & West doorways)
	local tableX1 = mt.x_min + 0.36
	local tableX2 = mt.x_min + 1.56
	local tableCentersZ = { mt.z_min + 1.45, mt.z_min + 3.25 }
	for tIdx, tz in ipairs(tableCentersZ) do
		local tName = "KantinTable_" .. tostring(tIdx)
		MapUtils.makeBoxM(
			model,
			tName,
			tableX1,
			tz - 0.36,
			tableX2,
			tz + 0.36,
			floorY + 0.68,
			0.04,
			SchoolPalette.Interior.DeskDarkWood,
			SchoolPalette.Materials.Wood,
			true
		)
		for _, lx in ipairs({ tableX1 + 0.06, tableX2 - 0.11 }) do
			for _, lz in ipairs({ tz - 0.30, tz + 0.25 }) do
				MapUtils.makeBoxM(
					model,
					tName .. "_Leg",
					lx,
					lz,
					lx + 0.05,
					lz + 0.05,
					floorY,
					0.68,
					SchoolPalette.Interior.DeskDarkWood,
					SchoolPalette.Materials.Wood,
					true
				)
			end
		end
		-- Two benches flanking North & South of each dining table
		for bSide, bz in ipairs({ tz - 0.62, tz + 0.62 }) do
			local bName = "KantinBench_" .. tostring(tIdx) .. "_" .. tostring(bSide)
			MapUtils.makeBoxM(
				model,
				bName,
				tableX1 + 0.08,
				bz - 0.14,
				tableX2 - 0.08,
				bz + 0.14,
				floorY + 0.40,
				0.04,
				SchoolPalette.Interior.ChairDarkWood,
				SchoolPalette.Materials.Wood,
				true
			)
			for _, lx in ipairs({ tableX1 + 0.16, tableX2 - 0.22 }) do
				MapUtils.makeBoxM(
					model,
					bName .. "_Leg",
					lx,
					bz - 0.10,
					lx + 0.05,
					bz + 0.10,
					floorY,
					0.40,
					SchoolPalette.Interior.ChairDarkWood,
					SchoolPalette.Materials.Wood,
					true
				)
			end
		end
	end

	MapUtils.makeSign(
		model,
		"KantinSign",
		Vector3.new(0.04 * STUDS, 0.34 * STUDS, 1.50 * STUDS),
		CFrame.new(
			(counterX1 - 0.02) * STUDS,
			(floorY + 2.02) * STUDS,
			((counterZ1 + counterZ2) / 2) * STUDS
		),
		Color3.fromRGB(246, 178, 52),
		Color3.fromRGB(72, 42, 16),
		"KANTIN SEKOLAH",
		Enum.NormalId.Left,
		Enum.Font.GothamBold
	)

	addCeilingLamp(model, "CeilingLamp", cx, cz, ceilingY - 0.08, 0.85, 24)
end

local function buildDapur(parent: Folder, z: ZoneDef)
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)
	local cx = (mt.x_min + mt.x_max) / 2
	local cz = (mt.z_min + mt.z_max) / 2

	-- Sink counter along West wall (keeping central N-S doorway path clear)
	local sx1 = mt.x_min + 0.24
	local sx2 = mt.x_min + 0.88
	local sz1 = mt.z_min + 0.42
	local sz2 = mt.z_max - 0.42
	MapUtils.makeBoxM(
		model,
		"SinkCounter",
		sx1,
		sz1,
		sx2,
		sz2,
		floorY,
		0.84,
		SchoolPalette.Exterior.TerracePillarWhite,
		SchoolPalette.Materials.Ceramic,
		true
	)
	MapUtils.makeBoxM(
		model,
		"SinkBasin",
		sx1 + 0.12,
		cz - 0.42,
		sx2 - 0.08,
		cz + 0.42,
		floorY + 0.80,
		0.06,
		METAL_RACK,
		SchoolPalette.Materials.Silver,
		false
	)
	makeCylinderM(
		model,
		"Faucet",
		Vector3.new(sx1 + 0.12, floorY + 0.98, cz),
		0.22,
		0.04,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Mushola.MustakaSilver,
		SchoolPalette.Materials.Silver,
		false
	)

	-- Prep table along East wall (keeping central N-S doorway path clear)
	local px1 = mt.x_max - 0.94
	local px2 = mt.x_max - 0.24
	local pz1 = mt.z_min + 0.42
	local pz2 = mt.z_max - 0.42
	MapUtils.makeBoxM(
		model,
		"PrepTable",
		px1,
		pz1,
		px2,
		pz2,
		floorY,
		0.84,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)
	makeCylinderM(
		model,
		"CookingPot_1",
		Vector3.new((px1 + px2) / 2, floorY + 0.94, cz - 0.55),
		0.18,
		0.28,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Mushola.MustakaSilver,
		SchoolPalette.Materials.Silver,
		false
	)
	makeCylinderM(
		model,
		"CookingPot_2",
		Vector3.new((px1 + px2) / 2, floorY + 0.92, cz + 0.45),
		0.14,
		0.24,
		CFrame.Angles(0, 0, math.rad(90)),
		SchoolPalette.Mushola.MustakaSilver,
		SchoolPalette.Materials.Silver,
		false
	)

	addCeilingLamp(model, "CeilingLamp", cx, cz, ceilingY - 0.08, 0.85, 22)
end

local function buildToilet(parent: Folder, z: ZoneDef)
	local model = makeRoomModel(parent, z.id)
	local mt = z.meters
	local floorY = getFloorY(z)
	local ceilingY = getCeilingY(z)

	-- Match SchoolBuilder: 4 cubicles on east side, covered 0.95 m corridor on west side
	local corridorW = 0.95
	local stallMaxX = mt.x_max - 0.22
	local cubicleCount = 4
	local stallDepth = mt.depth_m / cubicleCount
	local corridorMidX = mt.x_min + corridorW * 0.5

	for i = 1, cubicleCount do
		local sz1 = mt.z_min + (i - 1) * stallDepth
		local sz2 = sz1 + stallDepth
		local midZ = (sz1 + sz2) / 2

		-- Clean porcelain squat toilet base block (east side of stall, clear of doorway)
		MapUtils.makeBoxM(
			model,
			"SquatBase_" .. tostring(i),
			stallMaxX - 1.15,
			midZ - 0.30,
			stallMaxX - 0.30,
			midZ + 0.30,
			floorY,
			0.12,
			PORCELAIN_WHITE,
			SchoolPalette.Materials.Ceramic,
			true
		)
		MapUtils.makeBoxM(
			model,
			"SquatSlot_" .. tostring(i),
			stallMaxX - 1.00,
			midZ - 0.08,
			stallMaxX - 0.45,
			midZ + 0.08,
			floorY + 0.115,
			0.02,
			Color3.fromRGB(54, 58, 62),
			SchoolPalette.Materials.Ceramic,
			false
		)

		-- Water bak (bak mandi) tucked neatly in North-East corner of stall
		local bx1 = stallMaxX - 1.05
		local bx2 = stallMaxX - 0.20
		local bz1 = sz1 + 0.24
		local bz2 = sz1 + 1.04
		MapUtils.makeBoxM(
			model,
			"BakMandi_" .. tostring(i),
			bx1,
			bz1,
			bx2,
			bz2,
			floorY,
			0.64,
			BAK_TILE,
			SchoolPalette.Materials.Ceramic,
			true
		)
		MapUtils.makeBoxM(
			model,
			"BakWater_" .. tostring(i),
			bx1 + 0.06,
			bz1 + 0.06,
			bx2 - 0.06,
			bz2 - 0.06,
			floorY + 0.58,
			0.04,
			WATER_COLOR,
			SchoolPalette.Materials.Glass,
			false,
			0.35
		)

		-- One corridor ceiling lamp centered in front of each cubicle
		addCeilingLamp(
			model,
			"CeilingLamp_" .. tostring(i),
			corridorMidX,
			midZ,
			ceilingY - 0.08,
			0.75,
			22
		)
	end
end

function InteriorBuilder.build(parent: Folder, denah: any)
	for _, rawZone in ipairs(denah.zones) do
		local z = rawZone :: ZoneDef
		if z.category == "kelas" then
			buildClassroom(parent, z)
		elseif z.id == "ruang_guru" then
			buildRuangGuru(parent, z)
		elseif z.id == "sayap_selatan" then
			buildPerpustakaan(parent, z)
		elseif z.id == "mushola" then
			buildMushola(parent, z)
		elseif z.id == "ruang_alat_olahraga" then
			buildRuangAlatOlahraga(parent, z)
		elseif z.id == "kantin" then
			buildKantin(parent, z)
		elseif z.id == "dapur" then
			buildDapur(parent, z)
		elseif z.id == "toilet_belakang" then
			buildToilet(parent, z)
		end
	end
end

return InteriorBuilder
