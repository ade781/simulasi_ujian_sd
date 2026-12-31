--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local CeremonyBuilder = {}

local STUDS = Config.STUDS_PER_METER

local PANCASILA_TEXT = table.concat({
	"TEKS PANCASILA",
	"1. Ketuhanan Yang Maha Esa",
	"2. Kemanusiaan yang Adil dan Beradab",
	"3. Persatuan Indonesia",
	"4. Kerakyatan yang Dipimpin oleh Hikmat Kebijaksanaan dalam Permusyawaratan/Perwakilan",
	"5. Keadilan Sosial bagi Seluruh Rakyat Indonesia",
}, "\n")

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
	if castShadow ~= nil then
		p.CastShadow = castShadow
	end
	p.Parent = parent
	return p
end

local function makeBoxTrimM(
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
		canCollide,
		transparency
	)
	p.CastShadow = false
	return p
end

-- Wooden lectern (mimbar pembaca) with mic stand, Pancasila/UUD 1945 folder, and CeremonyPrompt
local function buildLectern(parent: Folder, podCX: number, podCZ: number, podTopY: number): Model
	local model = Instance.new("Model")
	model.Name = "MimbarPembaca"
	model.Parent = parent

	-- Position near east (+X) front of podium so speaker stands on west side facing students (+X)
	local lx = podCX + 0.36
	local lz = podCZ
	local woodDark = SchoolPalette.Interior.DeskDarkWood
	local woodMid = SchoolPalette.Exterior.WoodDoor
	local woodMat = SchoolPalette.Materials.Wood

	-- Stepped wooden base plinth
	MapUtils.makeBoxM(
		model,
		"LecternBase",
		lx - 0.25,
		lz - 0.31,
		lx + 0.25,
		lz + 0.31,
		podTopY,
		0.06,
		woodDark,
		woodMat,
		true
	)

	-- Main pedestal body (hosts CeremonyPrompt)
	local bodyH = 0.96
	local body = MapUtils.makeBoxM(
		model,
		"LecternBody",
		lx - 0.18,
		lz - 0.24,
		lx + 0.18,
		lz + 0.24,
		podTopY + 0.06,
		bodyH,
		woodDark,
		woodMat,
		true
	)

	-- Decorative front panel & Merah Putih ceremonial ribbon facing courtyard (+X)
	makeBoxTrimM(
		model,
		"FrontInsetPanel",
		lx + 0.18,
		lz - 0.19,
		lx + 0.20,
		lz + 0.19,
		podTopY + 0.14,
		0.78,
		woodMid,
		woodMat,
		false
	)
	makeBoxTrimM(
		model,
		"RibbonRed",
		lx + 0.20,
		lz - 0.15,
		lx + 0.212,
		lz + 0.15,
		podTopY + 0.72,
		0.055,
		SchoolPalette.Courtyard.FlagRed,
		Enum.Material.SmoothPlastic,
		false
	)
	makeBoxTrimM(
		model,
		"RibbonWhite",
		lx + 0.20,
		lz - 0.15,
		lx + 0.212,
		lz + 0.15,
		podTopY + 0.665,
		0.055,
		SchoolPalette.Courtyard.FlagWhite,
		Enum.Material.SmoothPlastic,
		false
	)

	-- Angled reading desk top (tilted toward speaker on -X side)
	local deskY = podTopY + 0.06 + bodyH + 0.025
	local deskTilt = math.rad(14)
	local deskCF = CFrame.new(lx * STUDS, deskY * STUDS, lz * STUDS) * CFrame.Angles(0, 0, deskTilt)
	MapUtils.makePart(
		model,
		"ReadingDeskTop",
		Vector3.new(0.46 * STUDS, 0.04 * STUDS, 0.64 * STUDS),
		deskCF,
		woodMid,
		woodMat,
		true
	)

	-- Bottom paper stopper lip on speaker (-X) edge of desk
	local lipCF = deskCF * CFrame.new(-0.215 * STUDS, 0.032 * STUDS, 0)
	local lip = MapUtils.makePart(
		model,
		"DeskStopperLip",
		Vector3.new(0.025 * STUDS, 0.032 * STUDS, 0.60 * STUDS),
		lipCF,
		woodDark,
		woodMat,
		false
	)
	lip.CastShadow = false

	-- Pancasila / UUD 1945 ceremonial folder prop (CanCollide = false)
	local folderCF = deskCF * CFrame.new(0.01 * STUDS, 0.028 * STUDS, 0.02 * STUDS)
	local folderCover = MapUtils.makePart(
		model,
		"PancasilaFolder",
		Vector3.new(0.24 * STUDS, 0.014 * STUDS, 0.32 * STUDS),
		folderCF,
		SchoolPalette.Mushola.CarpetRed,
		Enum.Material.SmoothPlastic,
		false
	)
	folderCover.CastShadow = false

	local paperSheet = MapUtils.makePart(
		model,
		"UUDPaperSheet",
		Vector3.new(0.21 * STUDS, 0.006 * STUDS, 0.28 * STUDS),
		folderCF * CFrame.new(0.005 * STUDS, 0.009 * STUDS, 0),
		SchoolPalette.Courtyard.FlagWhite,
		Enum.Material.SmoothPlastic,
		false
	)
	paperSheet.CastShadow = false

	local goldEmblem = MapUtils.makePart(
		model,
		"FolderGoldStripe",
		Vector3.new(0.03 * STUDS, 0.007 * STUDS, 0.24 * STUDS),
		folderCF * CFrame.new(-0.08 * STUDS, 0.010 * STUDS, 0),
		SchoolPalette.Mosque.MosqueCalligraphyGold,
		Enum.Material.SmoothPlastic,
		false
	)
	goldEmblem.CastShadow = false

	-- Gooseneck microphone stand on north-front corner of lectern (CanCollide = false)
	local micBaseX = lx + 0.10
	local micBaseZ = lz - 0.22
	local micBaseY = deskY + 0.045
	makeVerticalCylinderM(
		model,
		"MicBase",
		micBaseX,
		micBaseY,
		micBaseZ,
		0.075,
		0.018,
		SchoolPalette.Exterior.FenceBlackTrim,
		SchoolPalette.Materials.Iron,
		false,
		false
	)
	makeVerticalCylinderM(
		model,
		"MicStem",
		micBaseX,
		micBaseY + 0.018,
		micBaseZ,
		0.014,
		0.24,
		SchoolPalette.Exterior.GalvalumSilver,
		SchoolPalette.Materials.Silver,
		false,
		false
	)
	local armCF = CFrame.new(
		(micBaseX - 0.07) * STUDS,
		(micBaseY + 0.26) * STUDS,
		(micBaseZ + 0.05) * STUDS
	) * CFrame.Angles(math.rad(14), math.rad(28), math.rad(-58))
	local micArm = MapUtils.makePart(
		model,
		"MicGooseneckArm",
		Vector3.new(0.014 * STUDS, 0.18 * STUDS, 0.014 * STUDS),
		armCF,
		SchoolPalette.Exterior.GalvalumSilver,
		SchoolPalette.Materials.Silver,
		false
	)
	micArm.CastShadow = false

	local micHead = Instance.new("Part")
	micHead.Name = "MicCapsule"
	micHead.Shape = Enum.PartType.Ball
	micHead.Size = Vector3.new(0.05 * STUDS, 0.05 * STUDS, 0.05 * STUDS)
	micHead.CFrame = CFrame.new(
		(micBaseX - 0.14) * STUDS,
		(micBaseY + 0.295) * STUDS,
		(micBaseZ + 0.095) * STUDS
	)
	micHead.Anchored = true
	micHead.CanCollide = false
	micHead.CastShadow = false
	micHead.TopSurface = Enum.SurfaceType.Smooth
	micHead.BottomSurface = Enum.SurfaceType.Smooth
	micHead.Color = SchoolPalette.Exterior.FenceBlackTrim
	micHead.Material = SchoolPalette.Materials.Iron
	micHead.Parent = model

	-- Interactive CeremonyPrompt on lectern
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "CeremonyPrompt"
	prompt.ActionText = "Ikuti Upacara"
	prompt.ObjectText = "Upacara Bendera"
	prompt.MaxActivationDistance = 14
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("ActivityId", "upacara")
	prompt.Parent = body

	model.PrimaryPart = body
	return model
end

-- Compact outdoor PA horn speaker stand beside terrace (north of podium)
local function buildPASpeakerStand(parent: Folder, px: number, pz: number): Model
	local model = Instance.new("Model")
	model.Name = "OutdoorPASpeaker"
	model.Parent = parent

	local darkMetal = SchoolPalette.Exterior.FenceBlackTrim
	local steelCol = SchoolPalette.Mushola.TowerSteel
	local hornCol = SchoolPalette.Exterior.PvcWhite
	local metalMat = SchoolPalette.Materials.Iron

	-- Weighted center base collar & 3 tripod legs
	makeVerticalCylinderM(
		model,
		"TripodHub",
		px,
		0.36,
		pz,
		0.09,
		0.10,
		darkMetal,
		metalMat,
		true,
		false
	)
	for i = 0, 2 do
		local angle = math.rad(i * 120 + 30)
		local footX = px + math.cos(angle) * 0.38
		local footZ = pz + math.sin(angle) * 0.38
		local startM = Vector3.new(px, 0.40, pz)
		local endM = Vector3.new(footX, 0.02, footZ)
		local delta = endM - startM
		local midM = (startM + endM) / 2
		local leg = MapUtils.makePart(
			model,
			"TripodLeg_" .. tostring(i + 1),
			Vector3.new(0.03 * STUDS, 0.03 * STUDS, delta.Magnitude * STUDS),
			CFrame.lookAt(midM * STUDS, endM * STUDS),
			darkMetal,
			metalMat,
			true
		)
		leg.CastShadow = false
	end

	-- Main telescoping pole
	local poleH = 2.35
	makeVerticalCylinderM(
		model,
		"SpeakerPole",
		px,
		0.04,
		pz,
		0.055,
		poleH,
		steelCol,
		metalMat,
		true
	)
	makeVerticalCylinderM(
		model,
		"PoleLockCollar",
		px,
		1.32,
		pz,
		0.078,
		0.06,
		darkMetal,
		metalMat,
		false,
		false
	)

	-- Compact weatherproof PA amp/junction box clamped mid-pole
	local ampBox = MapUtils.makeBoxM(
		model,
		"PAJunctionBox",
		px - 0.14,
		pz - 0.11,
		px + 0.04,
		pz + 0.11,
		1.02,
		0.24,
		SchoolPalette.Exterior.WeatheredWallGrey,
		metalMat,
		true
	)
	ampBox.CastShadow = false
	makeBoxTrimM(
		model,
		"PAVentStrip",
		px + 0.04,
		pz - 0.08,
		px + 0.05,
		pz + 0.08,
		1.08,
		0.12,
		darkMetal,
		metalMat,
		false
	)

	-- Twin outdoor TOA-style PA horn speakers angled toward courtyard (+X, spread NE & SE)
	local hornOffsets = {
		{ name = "HornNorth", dz = -0.16, yawDeg = -18 },
		{ name = "HornSouth", dz = 0.16, yawDeg = 18 },
	}
	for _, spec in ipairs(hornOffsets) do
		local hornY = poleH - 0.08
		local hornCF = CFrame.new((px + 0.08) * STUDS, hornY * STUDS, (pz + spec.dz) * STUDS)
			* CFrame.Angles(0, math.rad(spec.yawDeg), math.rad(-10))

		local bracket = MapUtils.makePart(
			model,
			spec.name .. "_Bracket",
			Vector3.new(0.10 * STUDS, 0.03 * STUDS, 0.04 * STUDS),
			hornCF * CFrame.new(-0.08 * STUDS, 0, 0),
			darkMetal,
			metalMat,
			false
		)
		bracket.CastShadow = false

		-- Rear driver cylinder
		local driver = Instance.new("Part")
		driver.Name = spec.name .. "_Driver"
		driver.Shape = Enum.PartType.Cylinder
		driver.Size = Vector3.new(0.12 * STUDS, 0.11 * STUDS, 0.11 * STUDS)
		driver.CFrame = hornCF * CFrame.new(-0.04 * STUDS, 0, 0)
		driver.Anchored = true
		driver.CanCollide = false
		driver.CastShadow = false
		driver.TopSurface = Enum.SurfaceType.Smooth
		driver.BottomSurface = Enum.SurfaceType.Smooth
		driver.Color = SchoolPalette.Exterior.GalvalumSilver
		driver.Material = metalMat
		driver.Parent = model

		-- Flared rectangular outdoor horn bell
		local bell = MapUtils.makePart(
			model,
			spec.name .. "_Bell",
			Vector3.new(0.20 * STUDS, 0.19 * STUDS, 0.28 * STUDS),
			hornCF * CFrame.new(0.10 * STUDS, 0, 0),
			hornCol,
			Enum.Material.SmoothPlastic,
			false
		)
		bell.CastShadow = false

		-- Dark inner horn throat facing courtyard (+X)
		local throat = MapUtils.makePart(
			model,
			spec.name .. "_Throat",
			Vector3.new(0.02 * STUDS, 0.13 * STUDS, 0.22 * STUDS),
			hornCF * CFrame.new(0.195 * STUDS, 0, 0),
			darkMetal,
			metalMat,
			false
		)
		throat.CastShadow = false
	end

	return model
end

-- Framed freestanding Teks Pancasila board near podium (facing East +X toward courtyard)
local function buildPancasilaBoard(parent: Folder, bx: number, bz: number): Model
	local model = Instance.new("Model")
	model.Name = "PapanTeksPancasila"
	model.Parent = parent

	local frameCol = SchoolPalette.Interior.DeskDarkWood
	local postCol = SchoolPalette.Exterior.FenceBlackTrim
	local boardW = 1.24 -- Z span
	local boardH = 1.04 -- Y span
	local boardBottomY = 0.88
	local boardCenterY = boardBottomY + boardH / 2

	-- Twin grounded support posts
	for i, dz in ipairs({ -boardW / 2 - 0.04, boardW / 2 + 0.04 }) do
		MapUtils.makeBoxM(
			model,
			"BoardPost_" .. tostring(i),
			bx - 0.035,
			bz + dz - 0.035,
			bx + 0.035,
			bz + dz + 0.035,
			0,
			boardBottomY + boardH + 0.12,
			postCol,
			SchoolPalette.Materials.Iron,
			true
		)
		makeBoxTrimM(
			model,
			"PostFoot_" .. tostring(i),
			bx - 0.10,
			bz + dz - 0.08,
			bx + 0.10,
			bz + dz + 0.08,
			0,
			0.03,
			SchoolPalette.Exterior.DarkCharcoalPlinth,
			SchoolPalette.Materials.Plinth,
			true
		)
	end

	-- Outer wooden frame backing
	MapUtils.makeBoxM(
		model,
		"BoardFrame",
		bx - 0.045,
		bz - boardW / 2 - 0.05,
		bx + 0.015,
		bz + boardW / 2 + 0.05,
		boardBottomY - 0.05,
		boardH + 0.10,
		frameCol,
		SchoolPalette.Materials.Wood,
		true
	)

	-- Top Merah Putih ceremonial header strip
	makeBoxTrimM(
		model,
		"HeaderRed",
		bx - 0.05,
		bz - boardW / 2 - 0.05,
		bx + 0.03,
		bz + boardW / 2 + 0.05,
		boardBottomY + boardH + 0.05,
		0.055,
		SchoolPalette.Courtyard.FlagRed,
		Enum.Material.SmoothPlastic,
		false
	)
	makeBoxTrimM(
		model,
		"HeaderWhite",
		bx - 0.05,
		bz - boardW / 2 - 0.05,
		bx + 0.03,
		bz + boardW / 2 + 0.05,
		boardBottomY + boardH + 0.005,
		0.045,
		SchoolPalette.Courtyard.FlagWhite,
		Enum.Material.SmoothPlastic,
		false
	)

	-- SurfaceGui sign panel facing East (+X = Enum.NormalId.Right)
	local signPart = MapUtils.makeSign(
		model,
		"TeksPancasilaSign",
		Vector3.new(0.03 * STUDS, boardH * STUDS, boardW * STUDS),
		CFrame.new((bx + 0.025) * STUDS, boardCenterY * STUDS, bz * STUDS),
		SchoolPalette.Exterior.SignBackground,
		SchoolPalette.Exterior.SignTextBlue,
		PANCASILA_TEXT,
		Enum.NormalId.Right,
		Enum.Font.GothamBold
	)
	signPart.CastShadow = false

	return model
end

type RoleMarkerSpec = {
	name: string,
	role: string,
	xM: number,
	yM: number,
	zM: number,
	sizeM: number,
	color: Color3,
}

-- Clean, symmetric ceremony lineup & officer markers inside open courtyard
-- (X = -10.0..-2.2, Z = -14.0..4.5). All strips are flat, CanCollide=false, CastShadow=false.
local function buildLineupMarkers(
	parent: Folder,
	podCX: number,
	podCZ: number,
	podTopY: number
): Folder
	local folder = MapUtils.ensureFolder(parent, "LineupMarkers")

	local lineCol = SchoolPalette.Courtyard.CourtLineWhite
	local goldCol = SchoolPalette.UIv6.KoperasiGold
	local redCol = SchoolPalette.Courtyard.FlagRed
	local tealCol = SchoolPalette.UIv4.PrimaryTeal
	local indigoCol = SchoolPalette.UIv4.PrimaryIndigo
	local lineMat = Enum.Material.SmoothPlastic
	local lineY = 0.006
	local lineH = 0.008
	local lineTransp = 0.24

	-- 6 Kelas 1-6 row lines centered symmetrically on ceremony podium axis (Z = -5.55),
	-- completely clear of GateConcreteApron toe (X >= -4.09), PapanPengumuman (Z >= 3.56),
	-- ClubCorner (Z <= -14.10), and TournamentBoard (X >= -0.85).
	local xStart = -7.80
	local xEnd = -4.15
	local zMin = -12.80
	local zMax = 1.70

	-- Front leader alignment strip along X = -7.80
	makeBoxTrimM(
		folder,
		"FrontLeaderLine",
		xStart - 0.04,
		zMin - 0.25,
		xStart + 0.04,
		zMax + 0.25,
		lineY,
		lineH,
		lineCol,
		lineMat,
		false,
		lineTransp
	)

	local rowCount = 6
	local zStep = (zMax - zMin) / (rowCount - 1)
	for row = 1, rowCount do
		local rowZ = zMin + (row - 1) * zStep
		local rowStrip = makeBoxTrimM(
			folder,
			"KelasRow_" .. tostring(row),
			xStart,
			rowZ - 0.035,
			xEnd,
			rowZ + 0.035,
			lineY,
			lineH,
			lineCol,
			lineMat,
			false,
			lineTransp
		)
		rowStrip:SetAttribute("CeremonyRole", "Kelas" .. tostring(row))
	end

	-- Compact role pads: Pembina (on podium), Pemimpin (front center), 3 Pengibar Bendera
	-- (east side of TiangBendera -10.74, 1.58), and 5 Petugas Upacara flanking podium.
	local roleMarkers: { RoleMarkerSpec } = {
		{
			name = "PembinaUpacaraMark",
			role = "PembinaUpacara",
			xM = podCX - 0.30,
			yM = podTopY + 0.002,
			zM = podCZ,
			sizeM = 0.40,
			color = goldCol,
		},
		{
			name = "PemimpinUpacaraMark",
			role = "PemimpinUpacara",
			xM = -8.65,
			yM = lineY,
			zM = podCZ,
			sizeM = 0.40,
			color = redCol,
		},
		{
			name = "PengibarBendera_1",
			role = "PengibarBendera",
			xM = -9.75,
			yM = lineY,
			zM = 1.58,
			sizeM = 0.32,
			color = redCol,
		},
		{
			name = "PengibarBendera_2",
			role = "PengibarBendera",
			xM = -9.75,
			yM = lineY,
			zM = 0.90,
			sizeM = 0.32,
			color = lineCol,
		},
		{
			name = "PengibarBendera_3",
			role = "PengibarBendera",
			xM = -9.75,
			yM = lineY,
			zM = 2.26,
			sizeM = 0.32,
			color = lineCol,
		},
		{
			name = "Petugas_MC",
			role = "MC_Protokol",
			xM = -9.95,
			yM = lineY,
			zM = -3.70,
			sizeM = 0.32,
			color = tealCol,
		},
		{
			name = "Petugas_Dirigen",
			role = "Dirigen",
			xM = -9.95,
			yM = lineY,
			zM = -2.75,
			sizeM = 0.32,
			color = indigoCol,
		},
		{
			name = "Petugas_Pancasila",
			role = "PembacaPancasila",
			xM = -9.95,
			yM = lineY,
			zM = -7.40,
			sizeM = 0.32,
			color = tealCol,
		},
		{
			name = "Petugas_UUD1945",
			role = "PembacaUUD1945",
			xM = -9.95,
			yM = lineY,
			zM = -8.25,
			sizeM = 0.32,
			color = indigoCol,
		},
		{
			name = "Petugas_Doa",
			role = "PembacaDoa",
			xM = -9.95,
			yM = lineY,
			zM = -9.10,
			sizeM = 0.32,
			color = tealCol,
		},
	}

	for _, spec in ipairs(roleMarkers) do
		local hs = spec.sizeM / 2
		local pad = makeBoxTrimM(
			folder,
			spec.name,
			spec.xM - hs,
			spec.zM - hs,
			spec.xM + hs,
			spec.zM + hs,
			spec.yM,
			lineH,
			spec.color,
			lineMat,
			false,
			lineTransp
		)
		pad:SetAttribute("CeremonyRole", spec.role)
	end

	return folder
end

function CeremonyBuilder.build(parent: Folder, denah: any): Folder
	local halaman = MapUtils.getZoneById(denah, "halaman")
	local selasar = MapUtils.getZoneById(denah, "selasar_tengah")
	assert(halaman ~= nil, "Missing required zone in denah: halaman")
	assert(selasar ~= nil, "Missing required zone in denah: selasar_tengah")

	local folder = MapUtils.ensureFolder(parent, "CeremonyProps")

	-- Match ExteriorBuilder.luau CeremonyPodium coordinates 1:1
	local podCX = halaman.meters.x_min + 2.15
	local podCZ = selasar.meters.z_min - 1.55
	local podWidthZ = 2.00
	local podTopY = 0.30

	buildLectern(folder, podCX, podCZ, podTopY)

	-- Compact outdoor PA horn speaker stand beside terrace, just north of podium
	local paX = halaman.meters.x_min + 1.15
	local paZ = podCZ - podWidthZ / 2 - 0.90
	buildPASpeakerStand(folder, paX, paZ)

	-- Framed Teks Pancasila board near podium (north of PA stand, facing East +X)
	local boardX = halaman.meters.x_min + 1.20
	local boardZ = podCZ - podWidthZ / 2 - 2.35
	buildPancasilaBoard(folder, boardX, boardZ)

	-- Subtle painted white line-up strips & role pads for ceremony formation
	buildLineupMarkers(folder, podCX, podCZ, podTopY)

	return folder
end

return CeremonyBuilder
