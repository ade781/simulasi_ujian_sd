--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local AmbientNpcService = {}

local STUDS_PER_METER = Config.STUDS_PER_METER
local ROAD_Y = Config.ROAD_ELEVATION_M * STUDS_PER_METER
local FOLDER_NAME = "AmbientNPCs"

-- Static NPCs replaced by living NpcLifeService counterparts when v5 is enabled,
-- preventing exact-coordinate overlap, Z-fighting, and duplicate shadow glitches.
local V5_GATED_CITIZENS: { [string]: boolean } = table.freeze({
	Warga_SuroGarage = true,
	Warga_MieAyamMerapi = true,
	GuruPiket = true,
	Ibu_Kantin = true,
	Pekerja_Proyek_01 = true,
	Pekerja_Proyek_02 = true,
	Warga_NanaPancing = true,
	Marbot_MasjidDarussalam = true,
})

local SKIN_TONES = {
	Color3.fromRGB(224, 182, 146),
	Color3.fromRGB(209, 163, 125),
	Color3.fromRGB(194, 145, 108),
	Color3.fromRGB(232, 194, 160),
}

local HAIR_COLORS = {
	Color3.fromRGB(28, 24, 22),
	Color3.fromRGB(40, 32, 28),
	Color3.fromRGB(54, 40, 30),
}

local COLORS = table.freeze({
	ShirtWhite = Color3.fromRGB(246, 246, 244),
	UniformMaroon = Color3.fromRGB(132, 24, 34),
	ShoeBlack = Color3.fromRGB(36, 36, 38),
	EyeDark = Color3.fromRGB(28, 26, 28),
	SmileDark = Color3.fromRGB(128, 72, 66),
	KhakiShirt = Color3.fromRGB(178, 152, 108),
	KhakiPants = Color3.fromRGB(136, 114, 78),
	HijabKhaki = Color3.fromRGB(198, 176, 136),
	PeciBlack = Color3.fromRGB(28, 28, 30),
	BeltDark = Color3.fromRGB(46, 34, 26),
	BadgeGold = Color3.fromRGB(218, 178, 62),
	SarungBlue = Color3.fromRGB(44, 78, 118),
	WargaGreen = Color3.fromRGB(72, 116, 84),
	WargaBlue = Color3.fromRGB(64, 102, 146),
	WargaBatik = Color3.fromRGB(138, 86, 56),
	WargaCream = Color3.fromRGB(214, 198, 172),
	WargaDark = Color3.fromRGB(58, 56, 62),
	HijabMaroon = Color3.fromRGB(124, 48, 58),
	MechanicNavy = Color3.fromRGB(44, 62, 88),
	CapRed = Color3.fromRGB(168, 52, 46),
	HelmetYellow = Color3.fromRGB(238, 194, 38),
	VestOrange = Color3.fromRGB(224, 108, 36),
	BajuKokoWhite = Color3.fromRGB(242, 240, 234),
})

type NpcSpec = {
	name: string,
	role: string,
	xM: number,
	zM: number,
	yawDeg: number,
	scale: number,
	shirtColor: Color3,
	pantsColor: Color3,
	isFemale: boolean,
	hasHijab: boolean,
	hijabColor: Color3?,
	hasPeci: boolean,
	hasCap: boolean,
	hasHelmet: boolean?,
	capColor: Color3?,
	hasBadge: boolean,
	skinIndex: number,
	hairIndex: number,
	greeting: string?,
}

-- Coordinates match denah zones (dusun_cimpon_expanded.json & sdn_cimpon_denah.json)
local AMBIENT_NPCS: { NpcSpec } = {
	{
		name = "GuruPiket",
		role = "Guru Piket",
		xM = -1.5,
		zM = -0.3,
		yawDeg = -90,
		scale = 1.04,
		shirtColor = COLORS.KhakiShirt,
		pantsColor = COLORS.KhakiPants,
		isFemale = true,
		hasHijab = true,
		hijabColor = COLORS.HijabKhaki,
		hasPeci = false,
		hasCap = false,
		hasBadge = true,
		skinIndex = 1,
		hairIndex = 1,
		greeting = "Assalamu'alaikum! Selamat datang di SD Negeri Cimpon. Semangat belajar dan ujiannya ya!",
	},
	-- Ibu Kantin behind canteen counter inside kantin zone, facing East (+X)
	{
		name = "Ibu_Kantin",
		role = "Ibu Kantin",
		xM = -24.8,
		zM = -1.2,
		yawDeg = -90,
		scale = 0.99,
		shirtColor = COLORS.WargaGreen,
		pantsColor = COLORS.WargaDark,
		isFemale = true,
		hasHijab = true,
		hijabColor = COLORS.HijabMaroon,
		hasPeci = false,
		hasCap = false,
		hasBadge = false,
		skinIndex = 2,
		hairIndex = 1,
		greeting = "Monggo jajan nak! Ada es teh, cilok, bakwan hangat, sama soto ayam!",
	},
	-- Warga Desa near Suro Garage (x: 7.71..18.0, z: -44.0..-32.57)
	{
		name = "Warga_SuroGarage",
		role = "Warga Desa",
		xM = 6.6,
		zM = -37.8,
		yawDeg = 90,
		scale = 1.02,
		shirtColor = COLORS.MechanicNavy,
		pantsColor = COLORS.WargaDark,
		isFemale = false,
		hasHijab = false,
		hasPeci = false,
		hasCap = true,
		capColor = COLORS.CapRed,
		hasBadge = false,
		skinIndex = 3,
		hairIndex = 2,
	},
	-- Pekerja Proyek at Kios / Teh Idaman construction site (Map v6)
	{
		name = "Pekerja_Proyek_01",
		role = "Pekerja Proyek",
		xM = 71.0,
		zM = 95.8,
		yawDeg = -15,
		scale = 1.01,
		shirtColor = COLORS.VestOrange,
		pantsColor = COLORS.WargaDark,
		isFemale = false,
		hasHijab = false,
		hasPeci = false,
		hasCap = false,
		hasHelmet = true,
		hasBadge = false,
		skinIndex = 2,
		hairIndex = 1,
		greeting = "Sedang dibangun nih, nanti kalau jadi ada 6 kios & Teh Idaman!",
	},
	{
		name = "Pekerja_Proyek_02",
		role = "Pekerja Proyek",
		xM = 75.8,
		zM = 95.8,
		yawDeg = 15,
		scale = 1.03,
		shirtColor = COLORS.VestOrange,
		pantsColor = COLORS.MechanicNavy,
		isFemale = false,
		hasHijab = false,
		hasPeci = false,
		hasCap = false,
		hasHelmet = true,
		hasBadge = false,
		skinIndex = 3,
		hairIndex = 2,
		greeting = "Sedang dibangun nih, nanti kalau jadi ada 6 kios & Teh Idaman!",
	},
	-- Warga Desa near Nana Pancing at Jl. Samas Kretek (Map v6)
	{
		name = "Warga_NanaPancing",
		role = "Warga Desa",
		xM = 97.5,
		zM = 94.6,
		yawDeg = 0,
		scale = 1.01,
		shirtColor = COLORS.WargaGreen,
		pantsColor = COLORS.WargaCream,
		isFemale = false,
		hasHijab = false,
		hasPeci = false,
		hasCap = true,
		capColor = COLORS.MechanicNavy,
		hasBadge = false,
		skinIndex = 4,
		hairIndex = 3,
	},
	-- Marbot / Jemaah near Masjid Darussalam SE gate/veranda (Map v6)
	{
		name = "Marbot_MasjidDarussalam",
		role = "Marbot Masjid",
		xM = 61.5,
		zM = 53.5,
		yawDeg = 90,
		scale = 1.02,
		shirtColor = COLORS.BajuKokoWhite,
		pantsColor = COLORS.SarungBlue,
		isFemale = false,
		hasHijab = false,
		hasPeci = true,
		hasCap = false,
		hasBadge = false,
		skinIndex = 2,
		hairIndex = 1,
	},
	-- Penjual/Warga at Mie Ayam & Bakso Merapi 2 (Map v6)
	{
		name = "Warga_MieAyamMerapi",
		role = "Penjual",
		xM = 44.5,
		zM = 94.6,
		yawDeg = 0,
		scale = 0.98,
		shirtColor = COLORS.WargaBatik,
		pantsColor = COLORS.WargaDark,
		isFemale = true,
		hasHijab = true,
		hijabColor = COLORS.HijabMaroon,
		hasPeci = false,
		hasCap = false,
		hasBadge = false,
		skinIndex = 1,
		hairIndex = 1,
	},
}

local function makePart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material?,
	castShadow: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = if castShadow == nil then false else castShadow
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

local function makeHead(parent: Instance, size: Vector3, cframe: CFrame, color: Color3): Part
	local head = makePart(parent, "Head", size, cframe, color, Enum.Material.SmoothPlastic, true)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Head
	mesh.Scale = Vector3.new(1.12, 1.12, 1.12)
	mesh.Parent = head
	return head
end

local function resolveGroundY(mapRoot: Folder, xStuds: number, zStuds: number): number
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Include
	rayParams.FilterDescendantsInstances = { mapRoot }
	rayParams.IgnoreWater = true

	-- Sample from slightly above expected road/terrace level down to ground level
	local startY = ROAD_Y + 2.2 * STUDS_PER_METER
	local result = Workspace:Raycast(
		Vector3.new(xStuds, startY, zStuds),
		Vector3.new(0, -3.5 * STUDS_PER_METER, 0),
		rayParams
	)
	if result and result.Normal.Y > 0.7 then
		local minY = ROAD_Y - 0.5 * STUDS_PER_METER
		local maxY = ROAD_Y + 1.1 * STUDS_PER_METER
		if result.Position.Y >= minY and result.Position.Y <= maxY then
			return result.Position.Y
		end
	end
	return ROAD_Y
end

local function buildNpc(parent: Folder, mapRoot: Folder, spec: NpcSpec): Model
	local model = Instance.new("Model")
	model.Name = spec.name
	model:SetAttribute("Role", spec.role)

	local xStuds = spec.xM * STUDS_PER_METER
	local zStuds = spec.zM * STUDS_PER_METER
	local groundY = resolveGroundY(mapRoot, xStuds, zStuds)
	local rootCF = CFrame.new(xStuds, groundY, zStuds) * CFrame.Angles(0, math.rad(spec.yawDeg), 0)
	local s = spec.scale

	local skinColor = SKIN_TONES[spec.skinIndex] or SKIN_TONES[1]
	local hairColor = HAIR_COLORS[spec.hairIndex] or HAIR_COLORS[1]

	-- Legs / Skirt + shoes grounded cleanly on groundY
	if spec.isFemale then
		makePart(
			model,
			"Skirt",
			Vector3.new(1.26, 1.72, 0.64) * s,
			rootCF * CFrame.new(0, 1.10 * s, 0),
			spec.pantsColor,
			Enum.Material.Fabric,
			true
		)
	else
		for _, side in ipairs({ -1, 1 }) do
			makePart(
				model,
				if side < 0 then "LegL" else "LegR",
				Vector3.new(0.46, 1.72, 0.48) * s,
				rootCF * CFrame.new(side * 0.31 * s, 1.08 * s, 0),
				spec.pantsColor,
				Enum.Material.Fabric,
				true
			)
		end
	end

	for _, side in ipairs({ -1, 1 }) do
		makePart(
			model,
			if side < 0 then "ShoeL" else "ShoeR",
			Vector3.new(0.44, 0.22, 0.66) * s,
			rootCF * CFrame.new(side * 0.31 * s, 0.11 * s, -0.08 * s),
			COLORS.ShoeBlack
		)
	end

	-- Torso + belt
	local torso = makePart(
		model,
		"Torso",
		Vector3.new(1.26, 1.46, 0.62) * s,
		rootCF * CFrame.new(0, 2.70 * s, 0),
		spec.shirtColor,
		Enum.Material.Fabric,
		true
	)
	makePart(
		model,
		"Belt",
		Vector3.new(1.30, 0.13, 0.66) * s,
		rootCF * CFrame.new(0, 2.00 * s, 0),
		COLORS.BeltDark
	)

	if spec.hasBadge then
		makePart(
			model,
			"Badge",
			Vector3.new(0.14, 0.14, 0.04) * s,
			rootCF * CFrame.new(-0.32 * s, 3.00 * s, -0.32 * s),
			COLORS.BadgeGold
		)
	end

	-- Arms (relaxed greeting/idle pose)
	local leftArmPitch = if spec.name == "GuruPiket" then math.rad(18) else math.rad(8)
	local rightArmPitch = math.rad(6)

	for _, side in ipairs({ -1, 1 }) do
		local pitch = if side < 0 then leftArmPitch else rightArmPitch
		local armCF = rootCF
			* CFrame.new(side * 0.80 * s, 3.16 * s, 0)
			* CFrame.Angles(pitch, 0, side * math.rad(6))
		makePart(
			model,
			if side < 0 then "SleeveL" else "SleeveR",
			Vector3.new(0.36, 0.66, 0.36) * s,
			armCF * CFrame.new(0, -0.32 * s, 0),
			spec.shirtColor,
			Enum.Material.Fabric,
			true
		)
		makePart(
			model,
			if side < 0 then "ArmL" else "ArmR",
			Vector3.new(0.30, 0.60, 0.30) * s,
			armCF * CFrame.new(0, -0.90 * s, 0),
			skinColor
		)
	end

	-- Head & face
	local headSize = Vector3.new(0.86, 0.86, 0.86) * s
	local headCF = rootCF * CFrame.new(0, 3.90 * s, 0)
	makeHead(model, headSize, headCF, skinColor)

	local frontZ = -headSize.Z * 0.505
	local eyeY = headSize.Y * 0.08
	local eyeX = headSize.X * 0.21
	local eyeSize = Vector3.new(0.11, 0.13, 0.04) * s
	makePart(model, "EyeL", eyeSize, headCF * CFrame.new(-eyeX, eyeY, frontZ), COLORS.EyeDark)
	makePart(model, "EyeR", eyeSize, headCF * CFrame.new(eyeX, eyeY, frontZ), COLORS.EyeDark)
	makePart(
		model,
		"Smile",
		Vector3.new(0.24, 0.05, 0.04) * s,
		headCF * CFrame.new(0, -headSize.Y * 0.20, frontZ),
		COLORS.SmileDark
	)

	-- Headwear / hair
	if spec.hasHijab then
		local hColor = spec.hijabColor or COLORS.HijabKhaki
		makePart(
			model,
			"HijabCap",
			Vector3.new(0.96, 0.86, 0.92) * s,
			headCF * CFrame.new(0, 0.12 * s, 0.06 * s),
			hColor,
			Enum.Material.Fabric,
			true
		)
		makePart(
			model,
			"HijabBack",
			Vector3.new(0.98, 0.76, 0.62) * s,
			headCF * CFrame.new(0, -0.06 * s, 0.18 * s),
			hColor,
			Enum.Material.Fabric
		)
		makePart(
			model,
			"HijabDrape",
			Vector3.new(0.86, 0.34, 0.44) * s,
			headCF * CFrame.new(0, -0.44 * s, -0.14 * s),
			hColor,
			Enum.Material.Fabric
		)
	else
		makePart(
			model,
			"HairTop",
			Vector3.new(0.92, 0.34, 0.92) * s,
			headCF * CFrame.new(0, 0.32 * s, 0.02 * s),
			hairColor
		)
		makePart(
			model,
			"HairBack",
			Vector3.new(0.90, if spec.isFemale then 0.68 else 0.44, 0.28) * s,
			headCF * CFrame.new(0, 0.04 * s, 0.32 * s),
			hairColor
		)
		if spec.hasPeci then
			makePart(
				model,
				"Peci",
				Vector3.new(0.94, 0.34, 0.96) * s,
				headCF * CFrame.new(0, 0.44 * s, -0.02 * s),
				COLORS.PeciBlack,
				Enum.Material.Fabric
			)
		elseif spec.hasCap then
			local cColor = spec.capColor or COLORS.CapRed
			makePart(
				model,
				"CapCrown",
				Vector3.new(0.94, 0.32, 0.94) * s,
				headCF * CFrame.new(0, 0.42 * s, 0.02 * s),
				cColor,
				Enum.Material.Fabric
			)
			makePart(
				model,
				"CapBrim",
				Vector3.new(0.78, 0.08, 0.42) * s,
				headCF * CFrame.new(0, 0.30 * s, -0.58 * s),
				cColor,
				Enum.Material.Fabric
			)
		elseif spec.hasHelmet then
			makePart(
				model,
				"HelmetCrown",
				Vector3.new(1.02, 0.46, 1.04) * s,
				headCF * CFrame.new(0, 0.40 * s, 0.00 * s),
				COLORS.HelmetYellow,
				Enum.Material.SmoothPlastic,
				true
			)
			makePart(
				model,
				"HelmetBrim",
				Vector3.new(1.12, 0.08, 1.24) * s,
				headCF * CFrame.new(0, 0.22 * s, -0.10 * s),
				COLORS.HelmetYellow,
				Enum.Material.SmoothPlastic
			)
		end
	end

	-- Friendly greeting ProximityPrompt when greeting is defined
	if spec.greeting then
		model:SetAttribute("Greeting", spec.greeting)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "GreetingPrompt"
		prompt.ActionText = "Sapa"
		prompt.ObjectText = spec.role
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = Config.EXAM_PROMPT_MAX_DISTANCE
		prompt.RequiresLineOfSight = false
		prompt:SetAttribute("Greeting", spec.greeting)
		prompt.Parent = torso
	end

	model.PrimaryPart = torso
	model.Parent = parent
	return model
end

function AmbientNpcService.start(mapRoot: Folder): Folder
	local existing = mapRoot:FindFirstChild(FOLDER_NAME)
	if existing then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = mapRoot

	local skipCitizens = Config.NPC_LIFE_V5_ENABLED == true
	for _, spec in ipairs(AMBIENT_NPCS) do
		if not (skipCitizens and V5_GATED_CITIZENS[spec.name]) then
			buildNpc(folder, mapRoot, spec)
		end
	end

	return folder
end

return AmbientNpcService
