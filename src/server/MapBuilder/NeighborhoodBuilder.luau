--!strict

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local MapUtils = require(script.Parent.MapUtils)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SchoolPalette =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SchoolPalette"))

local NeighborhoodBuilder = {}

local STUDS = MapUtils.m(1)

local PALETTE_EXTRA = table.freeze({
	BaseGrass = Color3.fromRGB(98, 134, 72),
	RoadShoulder = Color3.fromRGB(134, 126, 110),
	DirtPath = Color3.fromRGB(132, 110, 84),
	BundEarth = Color3.fromRGB(106, 88, 62),
	PaddyWaterSheen = Color3.fromRGB(122, 152, 146),
	UtilityPole = Color3.fromRGB(116, 118, 116),
	PowerCable = Color3.fromRGB(36, 38, 40),
	InsulatorWhite = Color3.fromRGB(224, 226, 228),
	HouseWallWhite = Color3.fromRGB(240, 238, 230),
	HousePlinth = Color3.fromRGB(96, 98, 96),
	FenceCream = Color3.fromRGB(218, 214, 202),
	GarageWall = Color3.fromRGB(212, 210, 202),
	GarageBaseBand = Color3.fromRGB(88, 94, 98),
	GarageRoof = Color3.fromRGB(116, 96, 84),
	GarageSteel = Color3.fromRGB(64, 68, 72),
	MosqueWhite = Color3.fromRGB(246, 246, 242),
	MosqueTrimGreen = Color3.fromRGB(48, 132, 86),
	MosqueFinialGold = Color3.fromRGB(218, 188, 86),
	SignBlue = Color3.fromRGB(28, 84, 156),
	FoliageLight = Color3.fromRGB(86, 144, 68),
	FoliageDark = Color3.fromRGB(58, 108, 50),
	CoconutColor = Color3.fromRGB(102, 78, 46),
})

local function makeWedge(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean
): WedgePart
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Size = size
	w.CFrame = cframe
	w.Anchored = true
	w.CanCollide = canCollide
	w.Color = color
	w.Material = material
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	w.Parent = parent
	return w
end

local function makeCylinder(
	parent: Instance,
	name: string,
	heightStuds: number,
	diameterStuds: number,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	-- Roblox Cylinder axis is local X; rotate so axis aligns with local Y of `cframe`
	p.Size = Vector3.new(heightStuds, diameterStuds, diameterStuds)
	p.CFrame = cframe * CFrame.Angles(0, 0, math.pi / 2)
	p.Anchored = true
	p.CanCollide = canCollide
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function makeBall(
	parent: Instance,
	name: string,
	diameterStuds: number,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(diameterStuds, diameterStuds, diameterStuds)
	p.CFrame = cframe
	p.Anchored = true
	p.CanCollide = canCollide
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Create solid triangular gable wall infills so pitched roofs close cleanly
local function makeGableInfill(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	eaveY: number,
	pitchHeightM: number,
	ridgeAlongZ: boolean,
	color: Color3,
	material: Enum.Material
): ()
	local wallThick = 0.22

	if ridgeAlongZ then
		local halfSpan = (x2 - x1) / 2
		local ends =
			{ { z = z1 + wallThick / 2, suffix = "N" }, { z = z2 - wallThick / 2, suffix = "S" } }
		for _, e in ipairs(ends) do
			-- West half: rises from -X (low) to +X (ridge) -> local +Z = +X
			local wCenter = Vector3.new(
				(x1 + halfSpan / 2) * STUDS,
				(eaveY + pitchHeightM / 2) * STUDS,
				e.z * STUDS
			)
			local wCf = CFrame.fromMatrix(
				wCenter,
				Vector3.new(0, 0, -1),
				Vector3.new(0, 1, 0),
				Vector3.new(1, 0, 0)
			)
			makeWedge(
				parent,
				name .. "_" .. e.suffix .. "W",
				Vector3.new(wallThick * STUDS, pitchHeightM * STUDS, halfSpan * STUDS),
				wCf,
				color,
				material,
				false
			)
			-- East half: rises from +X (low) to -X (ridge) -> local +Z = -X
			local eCenter = Vector3.new(
				(x2 - halfSpan / 2) * STUDS,
				(eaveY + pitchHeightM / 2) * STUDS,
				e.z * STUDS
			)
			local eCf = CFrame.fromMatrix(
				eCenter,
				Vector3.new(0, 0, 1),
				Vector3.new(0, 1, 0),
				Vector3.new(-1, 0, 0)
			)
			makeWedge(
				parent,
				name .. "_" .. e.suffix .. "E",
				Vector3.new(wallThick * STUDS, pitchHeightM * STUDS, halfSpan * STUDS),
				eCf,
				color,
				material,
				false
			)
		end
	else
		local halfSpan = (z2 - z1) / 2
		local ends =
			{ { x = x1 + wallThick / 2, suffix = "W" }, { x = x2 - wallThick / 2, suffix = "E" } }
		for _, e in ipairs(ends) do
			-- North half: rises from -Z (low) to +Z (ridge) -> local +Z = +Z
			local nCenter = Vector3.new(
				e.x * STUDS,
				(eaveY + pitchHeightM / 2) * STUDS,
				(z1 + halfSpan / 2) * STUDS
			)
			local nCf = CFrame.fromMatrix(
				nCenter,
				Vector3.new(1, 0, 0),
				Vector3.new(0, 1, 0),
				Vector3.new(0, 0, 1)
			)
			makeWedge(
				parent,
				name .. "_" .. e.suffix .. "N",
				Vector3.new(wallThick * STUDS, pitchHeightM * STUDS, halfSpan * STUDS),
				nCf,
				color,
				material,
				false
			)
			-- South half: rises from +Z (low) to -Z (ridge) -> local +Z = -Z
			local sCenter = Vector3.new(
				e.x * STUDS,
				(eaveY + pitchHeightM / 2) * STUDS,
				(z2 - halfSpan / 2) * STUDS
			)
			local sCf = CFrame.fromMatrix(
				sCenter,
				Vector3.new(-1, 0, 0),
				Vector3.new(0, 1, 0),
				Vector3.new(0, 0, -1)
			)
			makeWedge(
				parent,
				name .. "_" .. e.suffix .. "S",
				Vector3.new(wallThick * STUDS, pitchHeightM * STUDS, halfSpan * STUDS),
				sCf,
				color,
				material,
				false
			)
		end
	end
end

local function makeCableSpan(
	parent: Instance,
	name: string,
	pA: Vector3,
	pB: Vector3,
	sagStuds: number,
	segments: number
): ()
	local prev = pA
	for i = 1, segments do
		local t = i / segments
		local nextPt = pA:Lerp(pB, t)
		local sag = 4 * t * (1 - t) * sagStuds
		nextPt = Vector3.new(nextPt.X, nextPt.Y - sag, nextPt.Z)
		local delta = nextPt - prev
		local len = delta.Magnitude
		local mid = (prev + nextPt) / 2
		MapUtils.makePart(
			parent,
			name .. "_" .. tostring(i),
			Vector3.new(0.036 * STUDS, 0.036 * STUDS, len),
			CFrame.lookAt(mid, nextPt),
			PALETTE_EXTRA.PowerCable,
			Enum.Material.Metal,
			false
		)
		prev = nextPt
	end
end

local function buildBaseGround(parent: Folder): ()
	local folder = MapUtils.ensureFolder(parent, "BaseGround")
	-- Top strictly at y = -0.05m so courtyard (0.0m) & road (0.02m) sit cleanly above
	MapUtils.makeBoxM(
		folder,
		"VillageGrassBase",
		-80,
		-80,
		80,
		80,
		-1.25,
		1.20,
		PALETTE_EXTRA.BaseGrass,
		SchoolPalette.Materials.Grass,
		true
	)
end

local function buildTrafficCone(parent: Instance, xM: number, zM: number): ()
	local cone = Instance.new("Model")
	cone.Name = "TrafficCone"
	cone.Parent = parent

	-- Rubber black square base
	MapUtils.makeBoxM(
		cone,
		"Base",
		xM - 0.22,
		zM - 0.22,
		xM + 0.22,
		zM + 0.22,
		0.02,
		0.06,
		SchoolPalette.Gate.WroughtIronBlack,
		Enum.Material.Rubber,
		false
	)
	-- Tapered orange body layers
	local tiers = {
		{ d = 0.28, h = 0.16, y = 0.08, col = SchoolPalette.SportEquipment.ConeOrange },
		{ d = 0.22, h = 0.14, y = 0.24, col = SchoolPalette.SportEquipment.ConeOrange },
		{ d = 0.17, h = 0.10, y = 0.38, col = SchoolPalette.Courtyard.FlagWhite },
		{ d = 0.13, h = 0.16, y = 0.48, col = SchoolPalette.SportEquipment.ConeOrange },
	}
	for i, tier in ipairs(tiers) do
		makeCylinder(
			cone,
			"Tier_" .. tostring(i),
			tier.h * STUDS,
			tier.d * STUDS,
			CFrame.new(xM * STUDS, (tier.y + tier.h / 2) * STUDS, zM * STUDS),
			tier.col,
			Enum.Material.SmoothPlastic,
			false
		)
	end
end

local function buildRoadSign(parent: Instance, xM: number, zM: number): ()
	local sign = Instance.new("Model")
	sign.Name = "RuralRoadSign"
	sign.Parent = parent

	-- Steel pole on east road shoulder
	makeCylinder(
		sign,
		"Pole",
		2.8 * STUDS,
		0.08 * STUDS,
		CFrame.new(xM * STUDS, 1.4 * STUDS, zM * STUDS),
		SchoolPalette.Mushola.TowerSteel,
		Enum.Material.Metal,
		true
	)
	-- White outer backing rim
	MapUtils.makePart(
		sign,
		"Frame",
		Vector3.new(0.08 * STUDS, 0.72 * STUDS, 1.68 * STUDS),
		CFrame.new((xM - 0.04) * STUDS, 2.55 * STUDS, zM * STUDS),
		SchoolPalette.Exterior.SignBackground,
		Enum.Material.SmoothPlastic,
		false
	)
	-- Blue face pointing West (-X = Enum.NormalId.Left) toward school gate & road
	MapUtils.makeSign(
		sign,
		"Board",
		Vector3.new(0.05 * STUDS, 0.62 * STUDS, 1.56 * STUDS),
		CFrame.new((xM - 0.075) * STUDS, 2.55 * STUDS, zM * STUDS),
		PALETTE_EXTRA.SignBlue,
		SchoolPalette.Exterior.SignBackground,
		"DUSUN CIMPON\nTIRTOSARI - KRETEK",
		Enum.NormalId.Left,
		Enum.Font.GothamBold
	)
end

local function buildFrontRoad(parent: Folder): ()
	local folder = MapUtils.ensureFolder(parent, "JalanDepan")

	-- Gravel shoulders flanking the asphalt
	MapUtils.makeBoxM(
		folder,
		"ShoulderWest",
		-0.25,
		-70,
		0.43,
		70,
		-0.095,
		0.10,
		PALETTE_EXTRA.RoadShoulder,
		SchoolPalette.Materials.Earth,
		true
	)
	MapUtils.makeBoxM(
		folder,
		"ShoulderEast",
		4.30,
		-70,
		5.28,
		70,
		-0.095,
		0.10,
		PALETTE_EXTRA.RoadShoulder,
		SchoolPalette.Materials.Earth,
		true
	)

	-- Main asphalt road: x = 0.43 .. 4.30 (~3.87m wide), z = -70 .. 70, top strictly at y = 0.02
	MapUtils.makeBoxM(
		folder,
		"AsphaltRoad",
		0.43,
		-70,
		4.30,
		70,
		-0.10,
		0.12,
		SchoolPalette.Surroundings.RoadAsphalt,
		SchoolPalette.Materials.Asphalt,
		true
	)

	-- Subtle dashed white center line
	local centerX = (0.43 + 4.30) / 2
	local dashesFolder = MapUtils.ensureFolder(folder, "CenterLineDashes")
	local z = -67.5
	local dashIdx = 1
	while z < 66.5 do
		MapUtils.makeBoxM(
			dashesFolder,
			"Dash_" .. tostring(dashIdx),
			centerX - 0.055,
			z,
			centerX + 0.055,
			z + 2.2,
			0.021,
			0.014,
			SchoolPalette.Surroundings.RoadMarkingWhite,
			Enum.Material.SmoothPlastic,
			false
		)
		z += 4.8
		dashIdx += 1
	end

	-- Utility poles along east shoulder + crossarms + overhead power cables
	local polesFolder = MapUtils.ensureFolder(folder, "UtilityPoles")
	local poleX = 4.78
	local poleZs = { -56, -40, -24, -8, 8, 24, 40, 56 }
	local wireOffsetsX = { -0.62, 0, 0.62 }
	local poleTopY = 7.4

	for i, pz in ipairs(poleZs) do
		local poleModel = Instance.new("Model")
		poleModel.Name = "Pole_" .. tostring(i)
		poleModel.Parent = polesFolder

		-- Base concrete collar
		MapUtils.makeBoxM(
			poleModel,
			"Base",
			poleX - 0.18,
			pz - 0.18,
			poleX + 0.18,
			pz + 0.18,
			-0.05,
			0.45,
			SchoolPalette.Exterior.StairConcreteRiser,
			SchoolPalette.Materials.Plinth,
			true
		)
		-- Main concrete utility pole
		makeCylinder(
			poleModel,
			"Shaft",
			8.0 * STUDS,
			0.24 * STUDS,
			CFrame.new(poleX * STUDS, 4.0 * STUDS, pz * STUDS),
			PALETTE_EXTRA.UtilityPole,
			SchoolPalette.Materials.Plinth,
			true
		)
		-- Horizontal crossarm
		MapUtils.makeBoxM(
			poleModel,
			"Crossarm",
			poleX - 0.78,
			pz - 0.06,
			poleX + 0.78,
			pz + 0.06,
			poleTopY - 0.1,
			0.12,
			SchoolPalette.Mushola.TowerSteel,
			Enum.Material.Metal,
			false
		)
		-- Ceramic insulators
		for j, ox in ipairs(wireOffsetsX) do
			makeCylinder(
				poleModel,
				"Insulator_" .. tostring(j),
				0.18 * STUDS,
				0.09 * STUDS,
				CFrame.new((poleX + ox) * STUDS, (poleTopY + 0.11) * STUDS, pz * STUDS),
				PALETTE_EXTRA.InsulatorWhite,
				Enum.Material.SmoothPlastic,
				false
			)
		end

		-- Overhead cables to next pole
		if i < #poleZs then
			local nextZ = poleZs[i + 1]
			for j, ox in ipairs(wireOffsetsX) do
				local a = Vector3.new((poleX + ox) * STUDS, (poleTopY + 0.18) * STUDS, pz * STUDS)
				local b =
					Vector3.new((poleX + ox) * STUDS, (poleTopY + 0.18) * STUDS, nextZ * STUDS)
				makeCableSpan(
					polesFolder,
					"Cable_" .. tostring(i) .. "_" .. tostring(j),
					a,
					b,
					1.35,
					4
				)
			end
		end
	end

	-- Gate-edge traffic cone and rural Bantul road signboard
	buildTrafficCone(folder, 0.62, 2.55)
	buildRoadSign(folder, 4.92, -5.6)
end

local function buildSawahBarat(parent: Folder): ()
	local folder = MapUtils.ensureFolder(parent, "SawahBarat")

	-- Narrow back dirt walkway between school back wall (x = -19.57) and sawah edge
	MapUtils.makeBoxM(
		folder,
		"BackDirtPath",
		-20.95,
		-32,
		-19.55,
		26,
		-0.08,
		0.09,
		PALETTE_EXTRA.DirtPath,
		SchoolPalette.Materials.Earth,
		true
	)

	-- Terraced paddy grid: x = -55 .. -20.85, z = -45 .. 45
	local cols = { -55.0, -46.5, -38.0, -29.5, -20.85 }
	local rows = { -45.0, -30.0, -15.0, 0.0, 15.0, 30.0, 45.0 }
	local bundWidth = 0.42
	local colors = {
		SchoolPalette.Surroundings.SawahGreenYoung,
		SchoolPalette.Surroundings.SawahGreenDeep,
		SchoolPalette.Surroundings.SawahEarthBrown,
	}

	local plotIdx = 1
	for c = 1, #cols - 1 do
		for r = 1, #rows - 1 do
			local x1, x2 = cols[c], cols[c + 1]
			local z1, z2 = rows[r], rows[r + 1]
			-- Gentle terrace stepping downward toward the west (-X)
			local plotTopY = 0.04 + (c - 1) * 0.035 + ((r % 2) * 0.02)
			local colorIndex = ((c * 2 + r) % 3) + 1
			local plotColor = colors[colorIndex]
			local isMuddy = colorIndex == 3
			local mat = if isMuddy
				then SchoolPalette.Materials.Earth
				else SchoolPalette.Materials.Grass

			MapUtils.makeBoxM(
				folder,
				"PaddyPlot_" .. tostring(plotIdx),
				x1 + bundWidth / 2,
				z1 + bundWidth / 2,
				x2 - bundWidth / 2,
				z2 - bundWidth / 2,
				-0.12,
				plotTopY + 0.12,
				plotColor,
				mat,
				true
			)

			-- Subtle shallow irrigation sheen on muddy/freshly planted plots
			if isMuddy then
				MapUtils.makeBoxM(
					folder,
					"PaddyWater_" .. tostring(plotIdx),
					x1 + bundWidth / 2 + 0.25,
					z1 + bundWidth / 2 + 0.25,
					x2 - bundWidth / 2 - 0.25,
					z2 - bundWidth / 2 - 0.25,
					plotTopY + 0.005,
					0.02,
					PALETTE_EXTRA.PaddyWaterSheen,
					Enum.Material.Glass,
					false,
					0.55
				)
			elseif c == #cols - 1 and r >= 2 and r <= 5 then
				-- Crisp low paddy row ridges on plots right behind the school
				local stripColor = if colorIndex == 1
					then SchoolPalette.Surroundings.SawahGreenDeep
					else SchoolPalette.Surroundings.SawahGreenYoung
				for s = 1, 3 do
					local sz = z1 + (z2 - z1) * (s / 4)
					MapUtils.makeBoxM(
						folder,
						"PaddyRow_" .. tostring(plotIdx) .. "_" .. tostring(s),
						x1 + 0.6,
						sz - 0.32,
						x2 - 0.6,
						sz + 0.32,
						plotTopY,
						0.12,
						stripColor,
						SchoolPalette.Materials.Grass,
						false
					)
				end
			end

			plotIdx += 1
		end
	end

	-- Raised narrow earthen bunds (pematang) along X and Z grid lines
	for i, bx in ipairs(cols) do
		MapUtils.makeBoxM(
			folder,
			"BundNS_" .. tostring(i),
			bx - bundWidth / 2,
			-45.2,
			bx + bundWidth / 2,
			45.2,
			-0.08,
			0.34,
			PALETTE_EXTRA.BundEarth,
			SchoolPalette.Materials.Earth,
			true
		)
	end
	for i, bz in ipairs(rows) do
		MapUtils.makeBoxM(
			folder,
			"BundEW_" .. tostring(i),
			-55.2,
			bz - bundWidth / 2,
			-20.65,
			bz + bundWidth / 2,
			-0.08,
			0.34,
			PALETTE_EXTRA.BundEarth,
			SchoolPalette.Materials.Earth,
			true
		)
	end
end

local function buildVillageHouse(
	parent: Instance,
	name: string,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorElev: number,
	wallHeight: number,
	frontFacingWest: boolean,
	wallColor: Color3,
	withFence: boolean
): ()
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local verandaDepth = 1.45
	local bodyX1 = if frontFacingWest then x1 + verandaDepth else x1
	local bodyX2 = if frontFacingWest then x2 else x2 - verandaDepth
	local frontX = if frontFacingWest then bodyX1 else bodyX2
	local verandaEdgeX = if frontFacingWest then x1 else x2
	local faceSign = if frontFacingWest then -1 else 1
	local midZ = (z1 + z2) / 2
	local roofEaveY = floorElev + wallHeight
	local roofPitch = 1.75

	-- Concrete foundation slab covering house + veranda
	MapUtils.makeBoxM(
		model,
		"Plinth",
		x1,
		z1,
		x2,
		z2,
		-0.08,
		floorElev + 0.08,
		PALETTE_EXTRA.HousePlinth,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Main exterior wall shell
	MapUtils.makeBoxM(
		model,
		"Body",
		bodyX1,
		z1,
		bodyX2,
		z2,
		floorElev,
		wallHeight,
		wallColor,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Subtle lower wall dado/plinth skirt band
	MapUtils.makeBoxM(
		model,
		"BaseSkirt",
		bodyX1 - 0.03,
		z1 - 0.03,
		bodyX2 + 0.03,
		z2 + 0.03,
		floorElev,
		0.45,
		SchoolPalette.Exterior.StairConcreteRiser,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- Veranda columns & front steps
	local colCount = 3
	for i = 0, colCount - 1 do
		local cz = z1 + 0.45 + (z2 - z1 - 0.9) * (i / (colCount - 1))
		MapUtils.makeBoxM(
			model,
			"VerandaCol_" .. tostring(i + 1),
			verandaEdgeX - 0.14,
			cz - 0.14,
			verandaEdgeX + 0.14,
			cz + 0.14,
			floorElev,
			wallHeight - 0.15,
			PALETTE_EXTRA.HouseWallWhite,
			SchoolPalette.Materials.Wall,
			true
		)
	end
	-- Veranda low edge beam under eaves
	MapUtils.makeBoxM(
		model,
		"VerandaBeam",
		verandaEdgeX - 0.16,
		z1,
		verandaEdgeX + 0.16,
		z2,
		roofEaveY - 0.25,
		0.25,
		PALETTE_EXTRA.HouseWallWhite,
		SchoolPalette.Materials.Wall,
		false
	)

	-- Entrance step centered on veranda edge
	MapUtils.makeBoxM(
		model,
		"EntryStep",
		verandaEdgeX + faceSign * 0.25 - 0.22,
		midZ - 0.85,
		verandaEdgeX + faceSign * 0.25 + 0.22,
		midZ + 0.85,
		-0.05,
		floorElev * 0.55 + 0.05,
		SchoolPalette.Exterior.StairConcreteTread,
		SchoolPalette.Materials.Stair,
		true
	)

	-- Front wood door & flanking windows facing the road
	local doorCf =
		CFrame.new((frontX + faceSign * 0.04) * STUDS, (floorElev + 1.05) * STUDS, midZ * STUDS)
	MapUtils.makePart(
		model,
		"FrontDoor",
		Vector3.new(0.14 * STUDS, 2.1 * STUDS, 1.05 * STUDS),
		doorCf,
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.Wood,
		false
	)
	local windowRot = if frontFacingWest then math.pi / 2 else -math.pi / 2
	if (z2 - z1) >= 6.5 then
		for _, offZ in ipairs({ -2.2, 2.2 }) do
			if midZ + offZ > z1 + 0.9 and midZ + offZ < z2 - 0.9 then
				MapUtils.makeWindow(
					model,
					"FrontWindow_" .. (if offZ < 0 then "N" else "S"),
					CFrame.new(
						(frontX + faceSign * 0.05) * STUDS,
						(floorElev + 1.55) * STUDS,
						(midZ + offZ) * STUDS
					) * CFrame.Angles(0, windowRot, 0),
					1.5,
					1.2
				)
			end
		end
	end

	-- Pitched terracotta gable roof spanning house + veranda with solid gable walls
	MapUtils.makeGableRoof(
		model,
		"Roof",
		x1,
		z1,
		x2,
		z2,
		roofEaveY,
		roofPitch,
		0.55,
		true,
		SchoolPalette.Surroundings.HouseRoofTerracotta,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof
	)
	makeGableInfill(
		model,
		"GableWall",
		x1,
		z1,
		x2,
		z2,
		roofEaveY,
		roofPitch,
		true,
		wallColor,
		SchoolPalette.Materials.Wall
	)

	-- Low roadside yard fence with gate opening
	if withFence then
		local fenceX = verandaEdgeX + faceSign * 0.45
		local openingHalf = 1.15
		if midZ - openingHalf > z1 + 0.2 then
			MapUtils.makeBoxM(
				model,
				"YardFenceNorth",
				fenceX - 0.1,
				z1,
				fenceX + 0.1,
				midZ - openingHalf,
				-0.05,
				0.95,
				PALETTE_EXTRA.FenceCream,
				SchoolPalette.Materials.Wall,
				true
			)
		end
		if z2 > midZ + openingHalf + 0.2 then
			MapUtils.makeBoxM(
				model,
				"YardFenceSouth",
				fenceX - 0.1,
				midZ + openingHalf,
				fenceX + 0.1,
				z2,
				-0.05,
				0.95,
				PALETTE_EXTRA.FenceCream,
				SchoolPalette.Materials.Wall,
				true
			)
		end
		-- Small gate pillars flanking the yard entry
		for _, pz in ipairs({ midZ - openingHalf, midZ + openingHalf }) do
			MapUtils.makeBoxM(
				model,
				"FencePillar",
				fenceX - 0.18,
				pz - 0.18,
				fenceX + 0.18,
				pz + 0.18,
				-0.05,
				1.25,
				PALETTE_EXTRA.HouseWallWhite,
				SchoolPalette.Materials.Wall,
				true
			)
		end
	end
end

local function buildSuroGarage(
	parent: Instance,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorElev: number,
	wallHeight: number
): ()
	local model = Instance.new("Model")
	model.Name = "SuroGarage"
	model.Parent = parent

	local midZ = (z1 + z2) / 2
	local roofEaveY = floorElev + wallHeight
	local wallT = 0.25

	-- Concrete workshop floor extending slightly west toward the road shoulder
	MapUtils.makeBoxM(
		model,
		"FloorPad",
		x1 - 0.8,
		z1,
		x2,
		z2,
		-0.08,
		floorElev + 0.08,
		SchoolPalette.Courtyard.ParkingConcrete,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Back wall (east) and side walls (north, south) forming open-bay shell
	MapUtils.makeBoxM(
		model,
		"BackWall",
		x2 - wallT,
		z1,
		x2,
		z2,
		floorElev,
		wallHeight,
		PALETTE_EXTRA.GarageWall,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		model,
		"NorthWall",
		x1,
		z1,
		x2,
		z1 + wallT,
		floorElev,
		wallHeight,
		PALETTE_EXTRA.GarageWall,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		model,
		"SouthWall",
		x1,
		z2 - wallT,
		x2,
		z2,
		floorElev,
		wallHeight,
		PALETTE_EXTRA.GarageWall,
		SchoolPalette.Materials.Wall,
		true
	)
	-- Darker lower dado band inside/outside
	MapUtils.makeBoxM(
		model,
		"BaseBandBack",
		x2 - wallT - 0.03,
		z1,
		x2 + 0.03,
		z2,
		floorElev,
		0.85,
		PALETTE_EXTRA.GarageBaseBand,
		SchoolPalette.Materials.Plinth,
		false
	)

	-- Open-bay front steel posts + header beam
	local postZs = { z1 + 0.16, midZ, z2 - 0.16 }
	for i, pz in ipairs(postZs) do
		MapUtils.makeBoxM(
			model,
			"BayPost_" .. tostring(i),
			x1 - 0.12,
			pz - 0.12,
			x1 + 0.12,
			pz + 0.12,
			floorElev,
			wallHeight,
			PALETTE_EXTRA.GarageSteel,
			Enum.Material.Metal,
			true
		)
	end
	MapUtils.makeBoxM(
		model,
		"HeaderFascia",
		x1 - 0.18,
		z1,
		x1 + 0.18,
		z2,
		roofEaveY - 0.65,
		0.65,
		PALETTE_EXTRA.GarageSteel,
		Enum.Material.Metal,
		false
	)

	-- Simple workshop workbench silhouette against back wall
	MapUtils.makeBoxM(
		model,
		"Workbench",
		x2 - 1.15,
		z1 + 1.1,
		x2 - 0.35,
		z1 + 3.8,
		floorElev,
		0.88,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true
	)

	-- Pitched gable roof + gable infill walls
	MapUtils.makeGableRoof(
		model,
		"Roof",
		x1,
		z1,
		x2,
		z2,
		roofEaveY,
		1.35,
		0.55,
		true,
		PALETTE_EXTRA.GarageRoof,
		PALETTE_EXTRA.GarageSteel,
		Enum.Material.Metal
	)
	makeGableInfill(
		model,
		"GableWall",
		x1,
		z1,
		x2,
		z2,
		roofEaveY,
		1.35,
		true,
		PALETTE_EXTRA.GarageWall,
		SchoolPalette.Materials.Wall
	)

	-- Prominent workshop sign facing West (-X = Enum.NormalId.Left)
	MapUtils.makeSign(
		model,
		"GarageSign",
		Vector3.new(0.12 * STUDS, 0.72 * STUDS, 4.2 * STUDS),
		CFrame.new((x1 - 0.24) * STUDS, (roofEaveY - 0.32) * STUDS, midZ * STUDS),
		Color3.fromRGB(224, 92, 34),
		SchoolPalette.Exterior.SignBackground,
		"SURO GARAGE",
		Enum.NormalId.Left,
		Enum.Font.GothamBlack
	)
end

local function buildMasjidDarussalam(
	parent: Instance,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	floorElev: number,
	wallHeight: number
): ()
	local model = Instance.new("Model")
	model.Name = "MasjidDarussalam"
	model.Parent = parent

	local midX = (x1 + x2) / 2
	local midZ = (z1 + z2) / 2
	local serambiDepth = 2.0
	local hallX1 = x1 + serambiDepth
	local roofY = floorElev + wallHeight

	-- Elevated white/cream podium
	MapUtils.makeBoxM(
		model,
		"Podium",
		x1,
		z1,
		x2,
		z2,
		-0.08,
		floorElev + 0.08,
		PALETTE_EXTRA.MosqueWhite,
		SchoolPalette.Materials.Plinth,
		true
	)

	-- Front entrance stairs on West edge facing road
	MapUtils.makeStairs(
		model,
		"FrontStairs",
		Vector3.new(x1 - 1.1, 0, midZ),
		3.6,
		1.1,
		floorElev,
		3,
		Vector3.new(1, 0, 0)
	)

	-- Main prayer hall white/cream shell
	MapUtils.makeBoxM(
		model,
		"MainHall",
		hallX1,
		z1 + 0.35,
		x2 - 0.2,
		z2 - 0.35,
		floorElev,
		wallHeight,
		PALETTE_EXTRA.MosqueWhite,
		SchoolPalette.Materials.Wall,
		true
	)

	-- Green lower plinth accent band
	MapUtils.makeBoxM(
		model,
		"BaseTrim",
		hallX1 - 0.04,
		z1 + 0.31,
		x2 - 0.16,
		z2 - 0.31,
		floorElev,
		0.55,
		PALETTE_EXTRA.MosqueTrimGreen,
		SchoolPalette.Materials.Wall,
		false
	)

	-- Front serambi columns
	for i = 0, 3 do
		local cz = z1 + 0.8 + (z2 - z1 - 1.6) * (i / 3)
		MapUtils.makeBoxM(
			model,
			"SerambiPillar_" .. tostring(i + 1),
			x1 + 0.25,
			cz - 0.18,
			x1 + 0.61,
			cz + 0.18,
			floorElev,
			wallHeight,
			PALETTE_EXTRA.MosqueTrimGreen,
			SchoolPalette.Materials.Wall,
			true
		)
	end

	-- Parapet flat roof slab + cornice trim
	MapUtils.makeBoxM(
		model,
		"RoofSlab",
		x1 - 0.2,
		z1 - 0.1,
		x2 + 0.2,
		z2 + 0.1,
		roofY,
		0.45,
		PALETTE_EXTRA.MosqueWhite,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		model,
		"RoofCornice",
		x1 - 0.26,
		z1 - 0.16,
		x2 + 0.26,
		z2 + 0.16,
		roofY + 0.42,
		0.32,
		PALETTE_EXTRA.MosqueTrimGreen,
		SchoolPalette.Materials.Wall,
		false
	)

	-- Large windows along west hall facade
	for _, offZ in ipairs({ -2.4, 2.4 }) do
		MapUtils.makeWindow(
			model,
			"HallWindow_" .. (if offZ < 0 then "N" else "S"),
			CFrame.new((hallX1 - 0.06) * STUDS, (floorElev + 2.2) * STUDS, (midZ + offZ) * STUDS)
				* CFrame.Angles(0, math.pi / 2, 0),
			1.6,
			2.1
		)
	end
	MapUtils.makePart(
		model,
		"MainDoor",
		Vector3.new(0.16 * STUDS, 2.4 * STUDS, 1.8 * STUDS),
		CFrame.new((hallX1 - 0.05) * STUDS, (floorElev + 1.2) * STUDS, midZ * STUDS),
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.Wood,
		false
	)

	-- Iconic green dome atop drum collar
	local domeX = (hallX1 + x2) / 2
	local domeBaseY = roofY + 0.72
	makeCylinder(
		model,
		"DomeDrum",
		1.15 * STUDS,
		5.2 * STUDS,
		CFrame.new(domeX * STUDS, (domeBaseY + 0.575) * STUDS, midZ * STUDS),
		PALETTE_EXTRA.MosqueWhite,
		SchoolPalette.Materials.Wall,
		false
	)
	makeCylinder(
		model,
		"DomeRing",
		0.25 * STUDS,
		5.45 * STUDS,
		CFrame.new(domeX * STUDS, (domeBaseY + 1.1) * STUDS, midZ * STUDS),
		PALETTE_EXTRA.MosqueTrimGreen,
		SchoolPalette.Materials.Wall,
		false
	)
	makeBall(
		model,
		"MainDome",
		5.1 * STUDS,
		CFrame.new(domeX * STUDS, (domeBaseY + 1.2) * STUDS, midZ * STUDS),
		SchoolPalette.Surroundings.MosqueDomeGreen,
		Enum.Material.SmoothPlastic,
		false
	)
	-- Dome finial spire
	makeCylinder(
		model,
		"DomeFinial",
		1.5 * STUDS,
		0.14 * STUDS,
		CFrame.new(domeX * STUDS, (domeBaseY + 4.35) * STUDS, midZ * STUDS),
		PALETTE_EXTRA.MosqueFinialGold,
		Enum.Material.Metal,
		false
	)
	makeBall(
		model,
		"DomeFinialOrb",
		0.36 * STUDS,
		CFrame.new(domeX * STUDS, (domeBaseY + 3.95) * STUDS, midZ * STUDS),
		PALETTE_EXTRA.MosqueFinialGold,
		Enum.Material.Metal,
		false
	)

	-- Slender minaret tower at NW corner
	local minX = x1 + 0.9
	local minZ = z1 + 0.9
	MapUtils.makeBoxM(
		model,
		"MinaretShaft",
		minX - 0.65,
		minZ - 0.65,
		minX + 0.65,
		minZ + 0.65,
		floorElev,
		10.2,
		PALETTE_EXTRA.MosqueWhite,
		SchoolPalette.Materials.Wall,
		true
	)
	MapUtils.makeBoxM(
		model,
		"MinaretBalcony",
		minX - 0.92,
		minZ - 0.92,
		minX + 0.92,
		minZ + 0.92,
		floorElev + 8.6,
		0.38,
		PALETTE_EXTRA.MosqueTrimGreen,
		SchoolPalette.Materials.Wall,
		false
	)
	makeBall(
		model,
		"MinaretDome",
		1.45 * STUDS,
		CFrame.new(minX * STUDS, (floorElev + 10.25) * STUDS, minZ * STUDS),
		SchoolPalette.Surroundings.MosqueDomeGreen,
		Enum.Material.SmoothPlastic,
		false
	)
	makeCylinder(
		model,
		"MinaretFinial",
		1.1 * STUDS,
		0.1 * STUDS,
		CFrame.new(minX * STUDS, (floorElev + 11.4) * STUDS, minZ * STUDS),
		PALETTE_EXTRA.MosqueFinialGold,
		Enum.Material.Metal,
		false
	)

	-- Signboard facing West (-X = Enum.NormalId.Left)
	MapUtils.makeSign(
		model,
		"MasjidSign",
		Vector3.new(0.14 * STUDS, 0.85 * STUDS, 5.2 * STUDS),
		CFrame.new((x1 - 0.30) * STUDS, (roofY + 0.3) * STUDS, midZ * STUDS),
		PALETTE_EXTRA.MosqueTrimGreen,
		SchoolPalette.Exterior.SignBackground,
		"MASJID DARUSSALAM",
		Enum.NormalId.Left,
		Enum.Font.GothamBold
	)

	-- Keep midX referenced gracefully if needed for subtle rear trim
	MapUtils.makeBoxM(
		model,
		"NorthEntryBand",
		midX - 1.5,
		z1 - 0.05,
		midX + 1.5,
		z1 + 0.35,
		floorElev + wallHeight - 0.5,
		0.35,
		PALETTE_EXTRA.MosqueTrimGreen,
		SchoolPalette.Materials.Wall,
		false
	)
end

local function buildEastNeighborhood(parent: Folder, denah: any): ()
	local folder = MapUtils.ensureFolder(parent, "NeighborhoodEast")

	local r1 = MapUtils.getZoneById(denah, "seberang_rumah_1")
	if r1 then
		buildVillageHouse(
			folder,
			"SeberangRumah1",
			r1.meters.x_min,
			r1.meters.z_min,
			r1.meters.x_max,
			r1.meters.z_max,
			r1.floor_elevation_m or 0.25,
			r1.height_m or 4.0,
			true,
			SchoolPalette.Surroundings.HouseWallCream,
			true
		)
	else
		buildVillageHouse(
			folder,
			"SeberangRumah1",
			5.38,
			-22.37,
			13.76,
			-9.46,
			0.25,
			4.0,
			true,
			SchoolPalette.Surroundings.HouseWallCream,
			true
		)
	end

	local r2 = MapUtils.getZoneById(denah, "seberang_rumah_2")
	if r2 then
		buildVillageHouse(
			folder,
			"SeberangRumah2",
			r2.meters.x_min,
			r2.meters.z_min,
			r2.meters.x_max,
			r2.meters.z_max,
			r2.floor_elevation_m or 0.25,
			r2.height_m or 4.0,
			true,
			PALETTE_EXTRA.HouseWallWhite,
			true
		)
	else
		buildVillageHouse(
			folder,
			"SeberangRumah2",
			5.38,
			-7.31,
			13.76,
			5.59,
			0.25,
			4.0,
			true,
			PALETTE_EXTRA.HouseWallWhite,
			true
		)
	end

	local sg = MapUtils.getZoneById(denah, "suro_garage")
	if sg then
		buildSuroGarage(
			folder,
			sg.meters.x_min,
			sg.meters.z_min,
			sg.meters.x_max,
			sg.meters.z_max,
			sg.floor_elevation_m or 0.2,
			sg.height_m or 3.8
		)
	else
		buildSuroGarage(folder, 5.81, -33.12, 13.55, -24.52, 0.2, 3.8)
	end

	local md = MapUtils.getZoneById(denah, "masjid_darussalam")
	if md then
		buildMasjidDarussalam(
			folder,
			md.meters.x_min,
			md.meters.z_min,
			md.meters.x_max,
			md.meters.z_max,
			md.floor_elevation_m or 0.5,
			md.height_m or 5.0
		)
	else
		buildMasjidDarussalam(folder, 8.39, 22.8, 19.14, 33.55, 0.5, 5.0)
	end

	-- 4 filler neighbor house shells north & south for natural skyline continuity
	buildVillageHouse(
		folder,
		"NeighborEastNorth",
		5.9,
		-46.5,
		13.4,
		-37.0,
		0.25,
		3.6,
		true,
		SchoolPalette.Surroundings.HouseWallCream,
		false
	)
	buildVillageHouse(
		folder,
		"NeighborEastSouth",
		5.9,
		9.5,
		13.5,
		19.2,
		0.25,
		3.7,
		true,
		PALETTE_EXTRA.HouseWallWhite,
		true
	)
	buildVillageHouse(
		folder,
		"NeighborWestNorth",
		-15.2,
		-43.5,
		-5.4,
		-34.5,
		0.25,
		3.6,
		false,
		SchoolPalette.Surroundings.HouseWallCream,
		false
	)
	buildVillageHouse(
		folder,
		"NeighborWestSouth",
		-14.2,
		26.5,
		-4.2,
		35.8,
		0.25,
		3.7,
		false,
		PALETTE_EXTRA.HouseWallWhite,
		false
	)
end

local function makeGlodokanTree(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	scale: number
): ()
	local tree = Instance.new("Model")
	tree.Name = name
	tree.Parent = parent

	-- Small concrete/brick curb ring
	MapUtils.makeBoxM(
		tree,
		"PlanterCurb",
		xM - 0.52,
		zM - 0.52,
		xM + 0.52,
		zM + 0.52,
		-0.02,
		0.22,
		SchoolPalette.Exterior.StairConcreteRiser,
		SchoolPalette.Materials.Plinth,
		true
	)
	MapUtils.makeBoxM(
		tree,
		"PlanterSoil",
		xM - 0.4,
		zM - 0.4,
		xM + 0.4,
		zM + 0.4,
		0.05,
		0.17,
		PALETTE_EXTRA.BundEarth,
		SchoolPalette.Materials.Earth,
		false
	)

	-- Tall slender trunk
	local trunkH = 3.2 * scale
	makeCylinder(
		tree,
		"Trunk",
		trunkH * STUDS,
		0.24 * scale * STUDS,
		CFrame.new(xM * STUDS, (trunkH / 2) * STUDS, zM * STUDS),
		SchoolPalette.Courtyard.TreeTrunk,
		SchoolPalette.Materials.Wood,
		true
	)

	-- Signature tall slender columnar glodokan foliage tiers
	local tiers = {
		{ y = 2.0, h = 1.65, w = 1.55, rot = 0, col = PALETTE_EXTRA.FoliageDark },
		{
			y = 3.15,
			h = 1.60,
			w = 1.42,
			rot = math.pi / 4,
			col = SchoolPalette.Courtyard.TreeFoliage,
		},
		{ y = 4.25, h = 1.50, w = 1.24, rot = math.pi / 8, col = PALETTE_EXTRA.FoliageLight },
		{
			y = 5.25,
			h = 1.35,
			w = 0.98,
			rot = math.pi / 3,
			col = SchoolPalette.Courtyard.TreeFoliage,
		},
		{ y = 6.15, h = 1.10, w = 0.68, rot = 0, col = PALETTE_EXTRA.FoliageLight },
	}
	for i, tier in ipairs(tiers) do
		local w = tier.w * scale * STUDS
		local h = tier.h * scale * STUDS
		MapUtils.makePart(
			tree,
			"Foliage_" .. tostring(i),
			Vector3.new(w, h, w),
			CFrame.new(xM * STUDS, tier.y * scale * STUDS, zM * STUDS)
				* CFrame.Angles(0, tier.rot, 0),
			tier.col,
			SchoolPalette.Materials.Grass,
			false
		)
	end
end

local function makeCoconutPalm(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	heightScale: number,
	leanYaw: number,
	leanAmount: number
): ()
	local palm = Instance.new("Model")
	palm.Name = name
	palm.Parent = parent

	local segments = 6
	local segLen = 1.55 * heightScale * STUDS
	local basePos = Vector3.new(xM * STUDS, 0, zM * STUDS)
	local leanDir = Vector3.new(math.cos(leanYaw), 0, math.sin(leanYaw))

	local curPos = basePos
	for i = 1, segments do
		local t = (i - 0.5) / segments
		local tilt = leanAmount * (0.4 + t * 0.9)
		local segDir = (Vector3.new(0, 1, 0) + leanDir * tilt).Unit
		local nextPos = curPos + segDir * segLen
		local mid = (curPos + nextPos) / 2
		local diam = (0.40 - (i - 1) * 0.032) * STUDS
		local up = segDir
		local ref = if math.abs(up.Y) < 0.99 then Vector3.new(0, 1, 0) else Vector3.new(1, 0, 0)
		local right = up:Cross(ref).Unit
		local back = right:Cross(up).Unit
		local cf = CFrame.fromMatrix(mid, right, up, back)

		makeCylinder(
			palm,
			"TrunkSeg_" .. tostring(i),
			segLen * 1.06,
			diam,
			cf,
			SchoolPalette.Surroundings.CoconutTrunk,
			SchoolPalette.Materials.Wood,
			i == 1
		)
		curPos = nextPos
	end

	-- Small coconut cluster beneath fronds
	for c = 1, 3 do
		local ang = (c - 1) * (math.pi * 2 / 3) + leanYaw
		local offset = Vector3.new(math.cos(ang), -0.35, math.sin(ang)) * (0.36 * STUDS)
		makeBall(
			palm,
			"Coconut_" .. tostring(c),
			0.32 * STUDS,
			CFrame.new(curPos + offset),
			PALETTE_EXTRA.CoconutColor,
			Enum.Material.SmoothPlastic,
			false
		)
	end

	-- 8 radiating arched coconut fronds
	local frondCount = 8
	for f = 1, frondCount do
		local yaw = (f - 1) * (math.pi * 2 / frondCount) + leanYaw * 0.5
		local dir = Vector3.new(math.cos(yaw), 0, math.sin(yaw))
		local frondPitch = if f % 2 == 0 then 0.34 else 0.16
		local innerLen = 2.0 * heightScale * STUDS
		local outerLen = 1.9 * heightScale * STUDS
		local col = if f % 2 == 0
			then SchoolPalette.Surroundings.CoconutFrond
			else PALETTE_EXTRA.FoliageLight

		-- Inner rising segment
		local innerEnd = curPos
			+ (dir * math.cos(frondPitch) + Vector3.new(0, math.sin(frondPitch), 0)) * innerLen
		local innerMid = (curPos + innerEnd) / 2
		MapUtils.makePart(
			palm,
			"FrondInner_" .. tostring(f),
			Vector3.new(0.68 * STUDS, 0.08 * STUDS, innerLen),
			CFrame.lookAt(innerMid, innerEnd),
			col,
			SchoolPalette.Materials.Grass,
			false
		)

		-- Outer drooping segment
		local droopPitch = -0.38
		local outerEnd = innerEnd
			+ (dir * math.cos(droopPitch) + Vector3.new(0, math.sin(droopPitch), 0)) * outerLen
		local outerMid = (innerEnd + outerEnd) / 2
		MapUtils.makePart(
			palm,
			"FrondOuter_" .. tostring(f),
			Vector3.new(0.46 * STUDS, 0.06 * STUDS, outerLen),
			CFrame.lookAt(outerMid, outerEnd),
			SchoolPalette.Surroundings.CoconutFrond,
			SchoolPalette.Materials.Grass,
			false
		)
	end
end

local function makeBushCluster(
	parent: Instance,
	name: string,
	xM: number,
	zM: number,
	scale: number
): ()
	local bush = Instance.new("Model")
	bush.Name = name
	bush.Parent = parent

	local blobs = {
		{ ox = 0, oz = 0, d = 1.15, col = SchoolPalette.Courtyard.TreeFoliage },
		{ ox = 0.55, oz = 0.25, d = 0.85, col = PALETTE_EXTRA.FoliageLight },
		{ ox = -0.5, oz = -0.22, d = 0.92, col = PALETTE_EXTRA.FoliageDark },
	}
	for i, b in ipairs(blobs) do
		local d = b.d * scale * STUDS
		makeBall(
			bush,
			"Leaf_" .. tostring(i),
			d,
			CFrame.new((xM + b.ox * scale) * STUDS, d * 0.34, (zM + b.oz * scale) * STUDS),
			b.col,
			SchoolPalette.Materials.Grass,
			false
		)
	end
end

local function buildVegetation(parent: Folder): ()
	local folder = MapUtils.ensureFolder(parent, "Vegetation")

	-- Glodokan trees neatly placed inside the courtyard near east fence & north/south edges
	-- (keeps all doors, stairs, flagpole, podium, and court center completely clear)
	local glodokanSpots = {
		{ x = -1.0, z = -13.2, s = 0.86 },
		{ x = -1.0, z = -8.6, s = 0.90 },
		{ x = -1.0, z = -4.6, s = 0.82 },
		{ x = -1.0, z = 4.8, s = 0.86 },
		{ x = -7.4, z = -14.2, s = 0.82 },
		{ x = -7.5, z = 7.25, s = 0.78 },
	}
	for i, sp in ipairs(glodokanSpots) do
		makeGlodokanTree(folder, "Glodokan_" .. tostring(i), sp.x, sp.z, sp.s)
	end

	-- Coconut palms behind east houses, west sawah edge/far bank, north of mushola, and masjid
	local palmSpots = {
		-- Behind houses across the road east
		{ x = 16.5, z = -30.5, s = 1.05, yaw = 2.6, lean = 0.22 },
		{ x = 17.8, z = -18.5, s = 1.15, yaw = 3.1, lean = 0.25 },
		{ x = 16.2, z = -10.5, s = 0.95, yaw = 2.2, lean = 0.18 },
		{ x = 17.4, z = -1.5, s = 1.10, yaw = 2.9, lean = 0.24 },
		{ x = 16.8, z = 14.5, s = 1.02, yaw = 2.5, lean = 0.20 },
		{ x = 22.4, z = 27.5, s = 1.12, yaw = 3.4, lean = 0.22 },
		-- North of mushola & north-west corner
		{ x = -3.2, z = -31.8, s = 1.08, yaw = 1.2, lean = 0.20 },
		{ x = -14.5, z = -31.5, s = 1.00, yaw = 0.7, lean = 0.22 },
		{ x = -18.2, z = -33.2, s = 0.92, yaw = 1.6, lean = 0.18 },
		-- Behind sawah west
		{ x = -47.5, z = -34.0, s = 1.12, yaw = 0.3, lean = 0.22 },
		{ x = -48.5, z = -18.0, s = 1.04, yaw = -0.2, lean = 0.24 },
		{ x = -49.0, z = -2.0, s = 1.18, yaw = 0.4, lean = 0.20 },
		{ x = -47.8, z = 16.0, s = 1.06, yaw = -0.5, lean = 0.22 },
		{ x = -46.5, z = 34.0, s = 1.00, yaw = 0.1, lean = 0.20 },
		{ x = -22.2, z = 24.5, s = 0.96, yaw = -0.8, lean = 0.18 },
	}
	for i, sp in ipairs(palmSpots) do
		makeCoconutPalm(folder, "CoconutPalm_" .. tostring(i), sp.x, sp.z, sp.s, sp.yaw, sp.lean)
	end

	-- Low bush clusters along perimeter walls & roadside hedges
	local bushSpots = {
		{ x = -0.15, z = -15.5, s = 0.95 },
		{ x = -0.15, z = -10.5, s = 0.85 },
		{ x = -0.15, z = 6.2, s = 0.90 },
		{ x = -17.5, z = -26.0, s = 1.05 },
		{ x = -16.8, z = 21.8, s = 1.00 },
		{ x = -11.5, z = 22.8, s = 0.95 },
		{ x = 5.5, z = -23.5, s = 0.85 },
		{ x = 5.5, z = 7.4, s = 0.92 },
		{ x = 7.6, z = 21.2, s = 1.05 },
		{ x = -21.2, z = -12.0, s = 0.85 },
		{ x = -21.2, z = 4.0, s = 0.90 },
		{ x = -21.2, z = 18.0, s = 0.85 },
	}
	for i, sp in ipairs(bushSpots) do
		makeBushCluster(folder, "Bush_" .. tostring(i), sp.x, sp.z, sp.s)
	end
end

local function configureLightingAndStreaming(): ()
	pcall(function()
		Lighting.ClockTime = 7.5
		Lighting.Brightness = 2.6
		Lighting.ColorShift_Top = Color3.fromRGB(255, 240, 210)
		Lighting.ColorShift_Bottom = Color3.fromRGB(165, 190, 215)
		Lighting.Ambient = Color3.fromRGB(122, 138, 152)
		Lighting.OutdoorAmbient = Color3.fromRGB(152, 174, 196)
		Lighting.GlobalShadows = true
		Lighting.ShadowSoftness = 0.25
		Lighting.GeographicLatitude = -8.0
	end)
	pcall(function()
		Lighting.EnvironmentDiffuseScale = 0.8
		Lighting.EnvironmentSpecularScale = 0.5
	end)

	-- Clean idempotent atmosphere & post-processing effects
	for _, name in ipairs({
		"NeighborhoodMorningAtmosphere",
		"NeighborhoodMorningColor",
		"NeighborhoodMorningBloom",
	}) do
		local old = Lighting:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end

	pcall(function()
		local atm = Instance.new("Atmosphere")
		atm.Name = "NeighborhoodMorningAtmosphere"
		atm.Density = 0.26
		atm.Offset = 0.15
		atm.Color = Color3.fromRGB(205, 224, 242)
		atm.Decay = Color3.fromRGB(190, 206, 220)
		atm.Glare = 0.15
		atm.Haze = 1.1
		atm.Parent = Lighting
	end)

	pcall(function()
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "NeighborhoodMorningColor"
		cc.Brightness = 0.02
		cc.Contrast = 0.08
		cc.Saturation = 0.08
		cc.TintColor = Color3.fromRGB(255, 250, 242)
		cc.Parent = Lighting
	end)

	pcall(function()
		local bloom = Instance.new("BloomEffect")
		bloom.Name = "NeighborhoodMorningBloom"
		bloom.Intensity = 0.22
		bloom.Size = 18
		bloom.Threshold = 1.8
		bloom.Parent = Lighting
	end)

	pcall(function()
		Workspace.StreamingEnabled = true
	end)
end

function NeighborhoodBuilder.build(parent: Folder, denah: any): ()
	local root = MapUtils.ensureFolder(parent, "Neighborhood")

	buildBaseGround(root)
	buildFrontRoad(root)
	buildSawahBarat(root)
	buildEastNeighborhood(root, denah)
	buildVegetation(root)
	configureLightingAndStreaming()
end

return NeighborhoodBuilder
