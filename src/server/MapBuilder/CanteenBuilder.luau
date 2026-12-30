--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local CanteenBuilder = {}

local STUDS = Config.STUDS_PER_METER

local MENU_BOARD_TEXT =
	"KANTIN SDN CIMPON\nEs Teh 5 | Bakwan 6 | Cilok 8\nSusu 10 | Nasi Kucing 12 | Soto 15"

local function makeVerticalCylinderM(
	parent: Instance,
	name: string,
	cxM: number,
	baseYM: number,
	czM: number,
	diameterM: number,
	heightM: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?,
	transparency: number?,
	castShadow: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(heightM * STUDS, diameterM * STUDS, diameterM * STUDS)
	p.CFrame = CFrame.new(cxM * STUDS, (baseYM + heightM / 2) * STUDS, czM * STUDS)
		* CFrame.Angles(0, 0, math.rad(90))
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Material = material
	p.CanCollide = if canCollide == nil then true else canCollide
	p.Transparency = transparency or 0
	if castShadow ~= nil then
		p.CastShadow = castShadow
	end
	p.Parent = parent
	return p
end

local function makeDetailBoxM(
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
	transparency: number?
): Part
	local p = MapUtils.makeBoxM(
		parent,
		name,
		x1,
		z1,
		x2,
		z2,
		baseY,
		heightM,
		color,
		material,
		false,
		transparency
	)
	p.CastShadow = false
	return p
end

-- Serving counter facing East (+X) with attached CanteenShopPrompt
local function buildServingCounter(
	parent: Folder,
	x1: number,
	x2: number,
	z1: number,
	z2: number,
	floorY: number
): (Model, number)
	local model = Instance.new("Model")
	model.Name = "CanteenServingCounter"
	model.Parent = parent

	local kickH = 0.08
	local bodyH = 0.75
	local topH = 0.05
	local topY = floorY + kickH + bodyH + topH

	-- Recessed dark plinth base
	MapUtils.makeBoxM(
		model,
		"CounterPlinth",
		x1 + 0.03,
		z1 + 0.03,
		x2 - 0.03,
		z2 - 0.03,
		floorY,
		kickH,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Main tiled counter body (hosts CanteenShopPrompt)
	local body = MapUtils.makeBoxM(
		model,
		"CounterBody",
		x1,
		z1,
		x2,
		z2,
		floorY + kickH,
		bodyH,
		SchoolPalette.Exterior.TerracePillarWhite,
		SchoolPalette.Materials.Ceramic,
		true
	)

	-- Mint/lime front accent fascia & wooden vertical slats facing East (+X)
	makeDetailBoxM(
		model,
		"FrontAccentBand",
		x2,
		z1 + 0.04,
		x2 + 0.025,
		z2 - 0.04,
		floorY + kickH + bodyH - 0.14,
		0.10,
		SchoolPalette.Exterior.VividLimeWall,
		SchoolPalette.Materials.Wall
	)
	local slatCount = 8
	local spanZ = (z2 - z1) - 0.16
	for i = 1, slatCount do
		local sz = z1 + 0.08 + ((i - 0.5) / slatCount) * spanZ
		makeDetailBoxM(
			model,
			"FrontSlat_" .. tostring(i),
			x2,
			sz - 0.035,
			x2 + 0.02,
			sz + 0.035,
			floorY + kickH + 0.06,
			bodyH - 0.24,
			SchoolPalette.Exterior.WoodDoor,
			SchoolPalette.Materials.Wood
		)
	end

	-- Warm teak overhanging countertop
	MapUtils.makeBoxM(
		model,
		"CounterTop",
		x1 - 0.04,
		z1 - 0.04,
		x2 + 0.06,
		z2 + 0.04,
		floorY + kickH + bodyH,
		topH,
		SchoolPalette.Interior.DeskDarkWood,
		SchoolPalette.Materials.Wood,
		true
	)

	-- Interactive CanteenShopPrompt on serving counter
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CanteenShopPrompt"
	prompt.ActionText = "Jajan Kantin"
	prompt.ObjectText = "Kantin Sekolah"
	prompt.MaxActivationDistance = 12
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OpenUI", "Canteen")
	prompt.Parent = body

	model.PrimaryPart = body
	return model, topY
end

-- Glass food display case (etalase kaca) stocked with miniature gorengan/bakwan & snack trays
local function buildEtalaseKaca(
	parent: Folder,
	cx: number,
	cz: number,
	topY: number
): Model
	local model = Instance.new("Model")
	model.Name = "EtalaseKaca"
	model.Parent = parent

	local halfX = 0.22
	local halfZ = 0.52
	local caseH = 0.46
	local frameT = 0.024
	local x1, x2 = cx - halfX, cx + halfX
	local z1, z2 = cz - halfZ, cz + halfZ

	local alumColor = SchoolPalette.Exterior.GalvalumSilver
	local alumMat = SchoolPalette.Materials.Aluminum
	local glassColor = SchoolPalette.Exterior.WindowGlass

	-- Aluminum base tray & top perimeter frame
	makeDetailBoxM(model, "BaseFrame", x1, z1, x2, z2, topY, 0.025, alumColor, alumMat)
	makeDetailBoxM(
		model,
		"TopRailFront",
		x2 - frameT,
		z1,
		x2,
		z2,
		topY + caseH - frameT,
		frameT,
		alumColor,
		alumMat
	)
	makeDetailBoxM(
		model,
		"TopRailBack",
		x1,
		z1,
		x1 + frameT,
		z2,
		topY + caseH - frameT,
		frameT,
		alumColor,
		alumMat
	)
	makeDetailBoxM(
		model,
		"TopRailNorth",
		x1,
		z1,
		x2,
		z1 + frameT,
		topY + caseH - frameT,
		frameT,
		alumColor,
		alumMat
	)
	makeDetailBoxM(
		model,
		"TopRailSouth",
		x1,
		z2 - frameT,
		x2,
		z2,
		topY + caseH - frameT,
		frameT,
		alumColor,
		alumMat
	)

	-- 4 vertical corner posts
	for idx, pos in ipairs({
		{ x1, z1 },
		{ x2 - frameT, z1 },
		{ x1, z2 - frameT },
		{ x2 - frameT, z2 - frameT },
	}) do
		makeDetailBoxM(
			model,
			"CornerPost_" .. tostring(idx),
			pos[1],
			pos[2],
			pos[1] + frameT,
			pos[2] + frameT,
			topY + 0.025,
			caseH - 0.025,
			alumColor,
			alumMat
		)
	end

	-- Clear glass enclosure panels (open on West server side) + middle shelf
	makeDetailBoxM(
		model,
		"GlassFrontEast",
		x2 - 0.012,
		z1 + frameT,
		x2,
		z2 - frameT,
		topY + 0.025,
		caseH - frameT - 0.025,
		glassColor,
		Enum.Material.Glass,
		0.68
	)
	makeDetailBoxM(
		model,
		"GlassNorth",
		x1 + frameT,
		z1,
		x2 - frameT,
		z1 + 0.012,
		topY + 0.025,
		caseH - frameT - 0.025,
		glassColor,
		Enum.Material.Glass,
		0.68
	)
	makeDetailBoxM(
		model,
		"GlassSouth",
		x1 + frameT,
		z2 - 0.012,
		x2 - frameT,
		z2,
		topY + 0.025,
		caseH - frameT - 0.025,
		glassColor,
		Enum.Material.Glass,
		0.68
	)
	makeDetailBoxM(
		model,
		"GlassTop",
		x1 + frameT,
		z1 + frameT,
		x2 - frameT,
		z2 - frameT,
		topY + caseH - 0.014,
		0.014,
		glassColor,
		Enum.Material.Glass,
		0.65
	)
	local midShelfY = topY + 0.23
	makeDetailBoxM(
		model,
		"GlassMidShelf",
		x1 + frameT,
		z1 + frameT,
		x2 - frameT,
		z2 - frameT,
		midShelfY,
		0.014,
		glassColor,
		Enum.Material.Glass,
		0.55
	)

	-- Food trays (CanCollide = false, CastShadow = false on all trays & food items)
	local trayColor = Color3.fromRGB(192, 198, 204)
	local traySpecs = {
		{ name = "TrayBakwan", z = cz - 0.25, y = topY + 0.03, kind = "bakwan" },
		{ name = "TrayGorengan", z = cz + 0.24, y = topY + 0.03, kind = "gorengan" },
		{ name = "TrayNasiKucing", z = cz - 0.25, y = midShelfY + 0.016, kind = "nasi_kucing" },
		{ name = "TrayRisoles", z = cz + 0.24, y = midShelfY + 0.016, kind = "risoles" },
	}

	for _, spec in ipairs(traySpecs) do
		makeDetailBoxM(
			model,
			spec.name,
			cx - 0.14,
			spec.z - 0.19,
			cx + 0.14,
			spec.z + 0.19,
			spec.y,
			0.02,
			trayColor,
			Enum.Material.Metal
		)

		local foodY = spec.y + 0.02
		if spec.kind == "bakwan" then
			-- Crispy golden-brown bakwan patties
			for row = -1, 1 do
				for col = -1, 1 do
					makeVerticalCylinderM(
						model,
						"Bakwan_" .. tostring(row + 2) .. "_" .. tostring(col + 2),
						cx + row * 0.075,
						foodY,
						spec.z + col * 0.095,
						0.068,
						0.024,
						Color3.fromRGB(198, 134, 48),
						Enum.Material.SmoothPlastic,
						false,
						0,
						false
					)
				end
			end
		elseif spec.kind == "gorengan" then
			-- Tahu isi & tempe goreng blocks
			for row = -1, 1 do
				for col = -1, 1 do
					local gx = cx + row * 0.075
					local gz = spec.z + col * 0.095
					local isTahu = (row + col) % 2 == 0
					makeDetailBoxM(
						model,
						"Gorengan_" .. tostring(row + 2) .. "_" .. tostring(col + 2),
						gx - 0.032,
						gz - 0.036,
						gx + 0.032,
						gz + 0.036,
						foodY,
						if isTahu then 0.042 else 0.026,
						if isTahu
							then Color3.fromRGB(214, 152, 62)
							else Color3.fromRGB(178, 112, 42),
						Enum.Material.SmoothPlastic
					)
				end
			end
		elseif spec.kind == "nasi_kucing" then
			-- Neat banana-leaf wrapped nasi kucing packets
			for i = -1, 1 do
				local pz = spec.z + i * 0.11
				makeDetailBoxM(
					model,
					"NasiKucing_" .. tostring(i + 2),
					cx - 0.09,
					pz - 0.045,
					cx + 0.09,
					pz + 0.045,
					foodY,
					0.055,
					Color3.fromRGB(82, 138, 62),
					Enum.Material.SmoothPlastic
				)
				makeDetailBoxM(
					model,
					"NasiKucingPaper_" .. tostring(i + 2),
					cx - 0.092,
					pz - 0.015,
					cx + 0.092,
					pz + 0.015,
					foodY + 0.052,
					0.008,
					Color3.fromRGB(196, 168, 122),
					Enum.Material.SmoothPlastic
				)
			end
		else
			-- Golden risoles & lemper rolls
			for i = -1, 1 do
				local rz = spec.z + i * 0.105
				makeDetailBoxM(
					model,
					"Risoles_" .. tostring(i + 2),
					cx - 0.095,
					rz - 0.032,
					cx + 0.095,
					rz + 0.032,
					foodY,
					0.036,
					Color3.fromRGB(224, 168, 72),
					Enum.Material.SmoothPlastic
				)
			end
		end
	end

	return model
end

-- Stainless cilok steamer pot (dandang cilok) + bamboo skewers cup
local function buildCilokStation(parent: Folder, cx: number, cz: number, topY: number): Model
	local model = Instance.new("Model")
	model.Name = "DandangCilokStation"
	model.Parent = parent

	local steel = SchoolPalette.Exterior.GalvalumSilver
	local steelDark = Color3.fromRGB(142, 148, 154)

	-- Small portable stove base ring
	makeVerticalCylinderM(
		model,
		"StoveBase",
		cx,
		topY,
		cz,
		0.30,
		0.05,
		Color3.fromRGB(68, 72, 76),
		Enum.Material.Metal,
		false,
		0,
		false
	)

	-- Main stainless dandang cylinder + mid-rib band
	local potBaseY = topY + 0.05
	local potH = 0.28
	makeVerticalCylinderM(
		model,
		"DandangBody",
		cx,
		potBaseY,
		cz,
		0.28,
		potH,
		steel,
		Enum.Material.Metal,
		true
	)
	makeVerticalCylinderM(
		model,
		"DandangBand",
		cx,
		potBaseY + 0.12,
		cz,
		0.292,
		0.025,
		steelDark,
		Enum.Material.Metal,
		false,
		0,
		false
	)

	-- Side handles (North & South)
	for idx, dz in ipairs({ -0.155, 0.155 }) do
		makeDetailBoxM(
			model,
			"DandangHandle_" .. tostring(idx),
			cx - 0.03,
			cz + dz - 0.015,
			cx + 0.03,
			cz + dz + 0.015,
			potBaseY + 0.19,
			0.025,
			steelDark,
			Enum.Material.Metal
		)
	end

	-- Lid & black handle knob
	makeVerticalCylinderM(
		model,
		"DandangLid",
		cx,
		potBaseY + potH,
		cz,
		0.296,
		0.03,
		steel,
		Enum.Material.Metal,
		false,
		0,
		false
	)
	makeVerticalCylinderM(
		model,
		"DandangKnob",
		cx,
		potBaseY + potH + 0.03,
		cz,
		0.048,
		0.035,
		Color3.fromRGB(36, 38, 40),
		Enum.Material.SmoothPlastic,
		false,
		0,
		false
	)

	-- Bamboo skewers cup (wadah tusuk cilok) beside the steamer
	local cupX = cx + 0.14
	local cupZ = cz + 0.20
	makeVerticalCylinderM(
		model,
		"WadahTusukCilok",
		cupX,
		topY,
		cupZ,
		0.085,
		0.11,
		Color3.fromRGB(224, 92, 58),
		Enum.Material.SmoothPlastic,
		false,
		0,
		false
	)
	local bambooColor = Color3.fromRGB(214, 186, 126)
	for i = 1, 6 do
		local angle = (i / 6) * math.pi * 2
		local sx = cupX + math.cos(angle) * 0.022
		local sz = cupZ + math.sin(angle) * 0.022
		local skewer = Instance.new("Part")
		skewer.Name = "TusukCilok_" .. tostring(i)
		skewer.Shape = Enum.PartType.Cylinder
		skewer.Size = Vector3.new(0.18 * STUDS, 0.008 * STUDS, 0.008 * STUDS)
		skewer.CFrame = CFrame.new(sx * STUDS, (topY + 0.105) * STUDS, sz * STUDS)
			* CFrame.Angles(math.sin(angle) * 0.16, 0, math.rad(90) + math.cos(angle) * 0.16)
		skewer.Anchored = true
		skewer.CanCollide = false
		skewer.CastShadow = false
		skewer.Color = bambooColor
		skewer.Material = Enum.Material.Wood
		skewer.Parent = model
	end

	-- Peanut sauce bowl next to skewers
	local sauceX = cx - 0.12
	local sauceZ = cz + 0.21
	makeVerticalCylinderM(
		model,
		"MangkokBumbuKacang",
		sauceX,
		topY,
		sauceZ,
		0.11,
		0.065,
		Color3.fromRGB(238, 240, 236),
		Enum.Material.SmoothPlastic,
		false,
		0,
		false
	)
	makeVerticalCylinderM(
		model,
		"BumbuKacangFill",
		sauceX,
		topY + 0.052,
		sauceZ,
		0.095,
		0.016,
		Color3.fromRGB(152, 84, 38),
		Enum.Material.SmoothPlastic,
		false,
		0,
		false
	)

	return model
end

-- Iced tea dispenser jar (toples es teh) + stacked plastic cups
local function buildEsTehStation(parent: Folder, cx: number, cz: number, topY: number): Model
	local model = Instance.new("Model")
	model.Name = "ToplesEsTehStation"
	model.Parent = parent

	-- Dispenser pedestal base
	makeVerticalCylinderM(
		model,
		"DispenserStand",
		cx,
		topY,
		cz,
		0.24,
		0.07,
		Color3.fromRGB(48, 134, 88),
		Enum.Material.SmoothPlastic,
		false,
		0,
		false
	)

	-- Clear cylindrical jar body + rich amber iced tea liquid inside
	local jarBaseY = topY + 0.07
	local jarH = 0.32
	makeVerticalCylinderM(
		model,
		"ToplesEsTehGlass",
		cx,
		jarBaseY,
		cz,
		0.25,
		jarH,
		Color3.fromRGB(224, 242, 246),
		Enum.Material.Glass,
		true,
		0.58,
		false
	)
	makeVerticalCylinderM(
		model,
		"EsTehLiquid",
		cx,
		jarBaseY + 0.015,
		cz,
		0.225,
		0.24,
		Color3.fromRGB(168, 86, 26),
		Enum.Material.SmoothPlastic,
		false,
		0.22,
		false
	)

	-- Floating translucent ice cubes on top of tea
	for idx, offset in ipairs({
		{ -0.05, -0.03 },
		{ 0.04, -0.04 },
		{ 0.01, 0.05 },
		{ -0.04, 0.04 },
	}) do
		makeDetailBoxM(
			model,
			"IceCube_" .. tostring(idx),
			cx + offset[1] - 0.022,
			cz + offset[2] - 0.022,
			cx + offset[1] + 0.022,
			cz + offset[2] + 0.022,
			jarBaseY + 0.23,
			0.032,
			Color3.fromRGB(228, 246, 252),
			Enum.Material.Glass,
			0.35
		)
	end

	-- Green plastic lid & top handle
	makeVerticalCylinderM(
		model,
		"ToplesLid",
		cx,
		jarBaseY + jarH,
		cz,
		0.262,
		0.035,
		Color3.fromRGB(48, 134, 88),
		Enum.Material.SmoothPlastic,
		false,
		0,
		false
	)
	makeVerticalCylinderM(
		model,
		"ToplesKnob",
		cx,
		jarBaseY + jarH + 0.035,
		cz,
		0.05,
		0.028,
		Color3.fromRGB(238, 240, 236),
		Enum.Material.SmoothPlastic,
		false,
		0,
		false
	)

	-- Front tap spigot facing East (+X)
	makeDetailBoxM(
		model,
		"DispenserSpigot",
		cx + 0.12,
		cz - 0.018,
		cx + 0.185,
		cz + 0.018,
		jarBaseY + 0.03,
		0.032,
		SchoolPalette.Exterior.GalvalumSilver,
		Enum.Material.Metal
	)

	-- 2 stacks of plastic cups beside the iced tea dispenser
	for stackIdx, pos in ipairs({
		{ cx + 0.14, cz - 0.22 },
		{ cx - 0.04, cz - 0.24 },
	}) do
		for cupIdx = 1, 5 do
			local cupY = topY + (cupIdx - 1) * 0.028
			makeVerticalCylinderM(
				model,
				"PlasticCup_" .. tostring(stackIdx) .. "_" .. tostring(cupIdx),
				pos[1],
				cupY,
				pos[2],
				0.078,
				0.085,
				Color3.fromRGB(236, 244, 248),
				Enum.Material.SmoothPlastic,
				false,
				0.35,
				false
			)
		end
	end

	return model
end

-- Hanging price menu board using MapUtils.makeSign facing East (+X)
local function buildMenuBoard(
	parent: Folder,
	cx: number,
	cz: number,
	floorY: number,
	ceilingY: number
): Model
	local model = Instance.new("Model")
	model.Name = "PapanMenuKantin"
	model.Parent = parent

	local boardW = 1.68
	local boardH = 0.62
	local boardT = 0.05
	local boardCenterY = floorY + 2.18

	-- Wooden border backing frame
	MapUtils.makeBoxM(
		model,
		"MenuBoardFrame",
		cx - 0.035,
		cz - boardW / 2 - 0.04,
		cx + 0.01,
		cz + boardW / 2 + 0.04,
		boardCenterY - boardH / 2 - 0.04,
		boardH + 0.08,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false
	)

	-- Crisp price menu sign via MapUtils.makeSign
	local signBoard = MapUtils.makeSign(
		model,
		"MenuHargaSign",
		Vector3.new(boardT * STUDS, boardH * STUDS, boardW * STUDS),
		CFrame.new((cx + 0.015) * STUDS, boardCenterY * STUDS, cz * STUDS),
		Color3.fromRGB(30, 74, 52),
		Color3.fromRGB(252, 246, 224),
		MENU_BOARD_TEXT,
		Enum.NormalId.Right,
		Enum.Font.GothamBold
	)
	signBoard.CastShadow = false

	-- Two slender metal ceiling suspension rods
	local rodBaseY = boardCenterY + boardH / 2 + 0.04
	local rodH = math.max(0.15, ceilingY - rodBaseY)
	for idx, dz in ipairs({ -boardW * 0.36, boardW * 0.36 }) do
		makeVerticalCylinderM(
			model,
			"HangRod_" .. tostring(idx),
			cx - 0.01,
			rodBaseY,
			cz + dz,
			0.022,
			rodH,
			SchoolPalette.Exterior.FenceBlackTrim,
			Enum.Material.Metal,
			false,
			0,
			false
		)
	end

	return model
end

-- Wooden dining table & 2 long benches along the south/east edge (clear of East walkway)
local function buildDiningSet(
	parent: Folder,
	x1: number,
	x2: number,
	centerZ: number,
	floorY: number
): Model
	local model = Instance.new("Model")
	model.Name = "CanteenDiningSet"
	model.Parent = parent

	local woodTable = SchoolPalette.Interior.DeskDarkWood
	local woodBench = SchoolPalette.Interior.ChairDarkWood
	local woodMat = SchoolPalette.Materials.Wood

	local tableHalfZ = 0.28
	local tableH = 0.70

	-- Dining tabletop
	MapUtils.makeBoxM(
		model,
		"DiningTableTop",
		x1,
		centerZ - tableHalfZ,
		x2,
		centerZ + tableHalfZ,
		floorY + tableH - 0.04,
		0.04,
		woodTable,
		woodMat,
		true
	)
	-- 4 table legs + lower horizontal stretcher bar
	for idx, lx in ipairs({ x1 + 0.08, x2 - 0.14 }) do
		for jdx, lz in ipairs({ centerZ - tableHalfZ + 0.05, centerZ + tableHalfZ - 0.11 }) do
			MapUtils.makeBoxM(
				model,
				"TableLeg_" .. tostring(idx) .. "_" .. tostring(jdx),
				lx,
				lz,
				lx + 0.06,
				lz + 0.06,
				floorY,
				tableH - 0.04,
				woodTable,
				woodMat,
				true
			)
		end
	end
	MapUtils.makeBoxM(
		model,
		"TableStretcher",
		x1 + 0.12,
		centerZ - 0.025,
		x2 - 0.12,
		centerZ + 0.025,
		floorY + 0.18,
		0.04,
		woodTable,
		woodMat,
		false
	)

	-- 2 long wooden benches flanking North & South of the dining table
	local benchH = 0.42
	for sideIdx, bz in ipairs({ centerZ - 0.48, centerZ + 0.48 }) do
		local bPrefix = if sideIdx == 1 then "LongBenchNorth" else "LongBenchSouth"
		MapUtils.makeBoxM(
			model,
			bPrefix .. "_Seat",
			x1 + 0.04,
			bz - 0.12,
			x2 - 0.04,
			bz + 0.12,
			floorY + benchH - 0.04,
			0.04,
			woodBench,
			woodMat,
			true
		)
		for legIdx, lx in ipairs({ x1 + 0.14, x2 - 0.20 }) do
			MapUtils.makeBoxM(
				model,
				bPrefix .. "_Leg_" .. tostring(legIdx),
				lx,
				bz - 0.09,
				lx + 0.055,
				bz + 0.09,
				floorY,
				benchH - 0.04,
				woodBench,
				woodMat,
				true
			)
		end
	end

	-- Small non-colliding tabletop details (tissue box & kecap/sambal bottles)
	local midX = (x1 + x2) / 2
	local surfaceY = floorY + tableH
	makeDetailBoxM(
		model,
		"TissueBox",
		midX - 0.08,
		centerZ - 0.05,
		midX + 0.08,
		centerZ + 0.05,
		surfaceY,
		0.065,
		Color3.fromRGB(242, 244, 240),
		Enum.Material.SmoothPlastic
	)
	makeVerticalCylinderM(
		model,
		"BotolKecap",
		midX + 0.16,
		surfaceY,
		centerZ - 0.04,
		0.048,
		0.14,
		Color3.fromRGB(48, 28, 18),
		Enum.Material.Glass,
		false,
		0.15,
		false
	)
	makeVerticalCylinderM(
		model,
		"BotolSambal",
		midX + 0.23,
		surfaceY,
		centerZ + 0.03,
		0.046,
		0.13,
		Color3.fromRGB(198, 44, 34),
		Enum.Material.Glass,
		false,
		0.15,
		false
	)

	return model
end

function CanteenBuilder.build(parent: Folder, denah: any): Folder
	local folder = MapUtils.ensureFolder(parent, "Canteen")
	local kantin = MapUtils.getZoneById(denah, "kantin")
	if kantin == nil then
		return folder
	end

	local zm = kantin.meters
	local floorY = kantin.floor_elevation_m or 0.45
	local ceilingY = floorY + kantin.height_m - 0.08

	-- Keep East walkway (X ≈ -22.2 .. -23.2, up to x_max = -21.71) completely clear for players & NPCs.
	-- Serving counter sits along the North-East interior facing East (+X), clear of the North Dapur doorway.
	local counterX1 = zm.x_max - 2.38 -- -24.09
	local counterX2 = zm.x_max - 1.68 -- -23.39
	local counterZ1 = zm.z_min + 0.35 -- -3.65
	local counterZ2 = zm.z_min + 2.55 -- -1.45
	local counterCX = (counterX1 + counterX2) / 2
	local counterCZ = (counterZ1 + counterZ2) / 2

	local _, topY = buildServingCounter(folder, counterX1, counterX2, counterZ1, counterZ2, floorY)

	-- Glass food display case (etalase kaca) on the South-Center half of the counter
	buildEtalaseKaca(folder, counterCX + 0.03, counterZ2 - 0.58, topY)

	-- Stainless cilok steamer pot + bamboo skewers cup at center-north of the counter
	buildCilokStation(folder, counterCX - 0.02, counterZ1 + 0.72, topY)

	-- Iced tea dispenser jar + stacked plastic cups at north end of the counter
	buildEsTehStation(folder, counterCX - 0.02, counterZ1 + 0.30, topY)

	-- Hanging price menu board facing East (+X) above the serving counter
	buildMenuBoard(folder, counterCX, counterCZ, floorY, ceilingY)

	-- Wooden dining table & 2 long benches along the south/east edge, leaving East walkway & South hallway open
	buildDiningSet(folder, zm.x_max - 3.60, zm.x_max - 2.15, zm.z_max - 0.72, floorY)

	return folder
end

return CanteenBuilder
