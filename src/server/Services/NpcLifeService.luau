--!strict

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

export type NpcLifeDef = {
	id: string,
	name: string,
	familyId: string,
	relation: string,
	role: string,
	homeNode: string,
	rainOverrideNode: string,
	walkSpeed: number,
	escortTargetId: string?,
	schedule: { Types.NpcRoutineSlot },
	shirtColor: string?,
	pantsColor: string?,
	skinColor: string?,
	isChild: boolean?,
	favoriteGiftId: string?,
	birthdayDay: number?,
}

export type NpcContext = {
	id: string,
	name: string,
	familyId: string,
	surname: string,
	relation: string,
	role: string,
	activity: string,
	currentNode: string,
	weatherId: Types.WeatherId,
	isRaining: boolean,
	isSheltering: boolean,
	hour: number,
	escortName: string?,
	favoriteGiftId: string?,
	birthdayDay: number?,
}

export type NpcLifeDeps = {
	waypointGraph: any?,
	scheduleService: any?,
	weatherService: any?,
	parent: Instance?,
	remotes: any?,
}

export type ActivityOverride = {
	pos: Vector3,
	yaw: number,
	pose: string?,
	label: string?,
	uniform: string?,
}

type SimState = {
	def: NpcLifeDef,
	pos: Vector3,
	yaw: number,
	renderPos: Vector3,
	renderYaw: number,
	boundAtClock: number,
	idleOffset: Vector3,
	currentNode: string,
	targetNode: string,
	activity: string,
	activeEscortTargetId: string?,
	isSheltering: boolean,
	isMoving: boolean,
	waypoints: { Vector3 },
	waypointNodes: { string },
	waypointIndex: number,
	walkPhase: number,
	posePhase: number,
	walkSpeedStuds: number,
	rigIndex: number?,
	shirtColor: Color3,
	pantsColor: Color3,
	skinColor: Color3,
	isFemale: boolean,
	hasHijab: boolean,
	hasPeci: boolean,
	hairColor: Color3,
	hijabColor: Color3,
	scale: number,
}

type RigSlot = {
	index: number,
	model: Model,
	torso: Part,
	head: Part,
	leftArm: Part,
	rightArm: Part,
	leftLeg: Part,
	rightLeg: Part,
	leftShoe: Part,
	rightShoe: Part,
	eyeL: Part,
	eyeR: Part,
	smile: Part,
	hairTop: Part,
	hairBack: Part,
	hijabCap: Part,
	hijabBack: Part,
	hijabDrape: Part,
	peci: Part,
	umbrellaHandle: Part,
	umbrellaCanopy: Part,
	prompt: ProximityPrompt,
	npcId: string?,
	dirty: boolean,
	lastPoseKey: string,
	lastShowUmbrella: boolean,
}

type WaypointGraphLike = {
	NODES: { [string]: Vector3 }?,
	findPath: ((fromId: string, toId: string) -> { any })?,
	getNodePosition: ((nodeId: string) -> Vector3?)?,
	getNodePosM: ((nodeId: string) -> Vector3?)?,
}

local NpcLifeService = {}

local FOLDER_NAME = "VillageLifeNPCs"
local DATA_FOLDER_NAME = "NpcLifeData"
local DATA_ITEM_NAME = "npc_families_v5"
local DIALOG_TAG = "CimponDialogNpc"

local STUDS_PER_METER = Config.STUDS_PER_METER
local DEFAULT_SIM_TICK_SEC = 0.50
local DEFAULT_RENDER_INTERVAL_SEC = 0.05
local DEFAULT_MAX_RIGS = 18
local MAX_ACTIVITY_RIGS = 30
local DEFAULT_SPAWN_RADIUS_M = 52
local DEFAULT_DESPAWN_RADIUS_M = 70
local DEFAULT_MIN_DWELL_SEC = 12.0
local DESPAWN_FORCE_MULTIPLIER = 1.35
local DEFAULT_WALK_SPEED_MS = 2.4
local ACTIVITY_MARCH_SPEED_MS = 2.4
local ESCORT_OFFSET_STUDS = 0.9 * STUDS_PER_METER
local ESCORT_DIRECT_RADIUS_STUDS = 6.0 * STUDS_PER_METER
local WAYPOINT_REACH_EPSILON = 0.35 * STUDS_PER_METER
local SNAP_TELEPORT_DIST_STUDS = 12.0 * STUDS_PER_METER
local ACTIVITY_WALK_DIST_STUDS = 45.0 * STUDS_PER_METER
local ROAD_Y_M = Config.ROAD_ELEVATION_M
local PARKED_CFRAME = CFrame.new(0, -500, 0)
local TWO_PI = math.pi * 2

local VALID_WEATHER: { [string]: boolean } = {
	cerah = true,
	berawan = true,
	gerimis = true,
	hujan_ringan = true,
	pelangi = true,
}

-- Sheltered community/school nodes (including Batch v6 pendopo & sawah gubuk).
local SHELTERED_NODES: { [string]: boolean } = table.freeze({
	teras_utara = true,
	teras_tengah = true,
	teras_selatan = true,
	kantin = true,
	perpus_depan = true,
	mushola_depan = true,
	masjid_depan = true,
	masjid_gate_out = true,
	mie_ayam_depan = true,
	nana_pancing_depan = true,
	balai_dusun_depan = true,
	sawah_gubuk = true,
})

local DEFAULT_SHIRT = Color3.fromRGB(240, 240, 238)
local DEFAULT_PANTS = Color3.fromRGB(64, 72, 86)
local DEFAULT_SKIN = Color3.fromRGB(216, 174, 138)
local SHOE_COLOR = Color3.fromRGB(36, 36, 38)
local EYE_COLOR = Color3.fromRGB(28, 26, 28)
local SMILE_COLOR = Color3.fromRGB(128, 72, 66)
local PECI_COLOR = Color3.fromRGB(28, 28, 30)
local UMBRELLA_HANDLE_COLOR = Color3.fromRGB(52, 54, 58)
local UMBRELLA_CANOPY_COLOR = Color3.fromRGB(28, 128, 168)

local HAIR_PALETTE: { Color3 } = table.freeze({
	Color3.fromRGB(28, 24, 22),
	Color3.fromRGB(40, 32, 28),
	Color3.fromRGB(54, 40, 30),
})

local HIJAB_PALETTE: { Color3 } = table.freeze({
	Color3.fromRGB(198, 176, 136), -- khaki
	Color3.fromRGB(124, 48, 58), -- maroon
	Color3.fromRGB(52, 74, 108), -- slate navy
	Color3.fromRGB(92, 118, 96), -- sage
	Color3.fromRGB(214, 198, 178), -- warm cream
})

local FEMALE_FIRST_NAMES: { [string]: boolean } = table.freeze({
	nadia = true,
	ratna = true,
	putri = true,
	alya = true,
	citra = true,
	kirana = true,
	nisa = true,
	tari = true,
	sinta = true,
	rere = true,
	dewi = true,
	sari = true,
	wati = true,
	endang = true,
	rini = true,
	sumi = true,
	lestari = true,
	ratih = true,
	maya = true,
	marni = true,
	wulan = true,
	lilis = true,
	yanti = true,
	hasanah = true,
})

local UNIFORM_PALETTES: { [string]: { shirt: Color3, pants: Color3 } } = table.freeze({
	merah_putih = table.freeze({
		shirt = Color3.fromRGB(246, 246, 244),
		pants = Color3.fromRGB(132, 24, 34),
	}),
	khaki_pns = table.freeze({
		shirt = Color3.fromRGB(178, 152, 108),
		pants = Color3.fromRGB(136, 114, 78),
	}),
	pramuka = table.freeze({
		shirt = Color3.fromRGB(198, 162, 110),
		pants = Color3.fromRGB(92, 58, 33),
	}),
	olahraga = table.freeze({
		shirt = Color3.fromRGB(34, 139, 200),
		pants = Color3.fromRGB(30, 46, 78),
	}),
})

local ANIMATED_POSES: { [string]: boolean } = table.freeze({
	stand = true,
	salute = true,
	bow = true,
	pray = true,
	conduct = true,
	speak = true,
	exercise = true,
	flag_pull = true,
	sweep = true,
})

local FALLBACK_NODES_M: { [string]: Vector3 } = table.freeze({
	gerbang = Vector3.new(-1.5, ROAD_Y_M, -0.3),
	lapangan_tengah = Vector3.new(-6.2, 0.0, -4.5),
	lapangan_utara = Vector3.new(-6.2, 0.0, -14.0),
	lapangan_selatan = Vector3.new(-6.2, 0.0, 4.5),
	teras_tengah = Vector3.new(-11.4, 0.0, -1.3),
	kantin = Vector3.new(-23.2, 0.45, -1.2),
	perpus_depan = Vector3.new(-6.2, 0.0, 9.5),
	mushola_depan = Vector3.new(-5.5, 0.0, -19.5),
	jalan_selatan = Vector3.new(2.8, ROAD_Y_M, 36.0),
	pertigaan_samas = Vector3.new(2.8, ROAD_Y_M, 97.5),
	mie_ayam_depan = Vector3.new(44.5, ROAD_Y_M, 96.5),
	gang_masjid_selatan = Vector3.new(61.8, ROAD_Y_M, 96.5),
	gang_masjid_utara = Vector3.new(64.8, 0.15, 55.0),
	masjid_depan = Vector3.new(62.5, 0.15, 52.0),
	samas_timur = Vector3.new(86.0, ROAD_Y_M, 97.5),
	nana_pancing_depan = Vector3.new(97.5, ROAD_Y_M, 96.5),
	balai_dusun_depan = Vector3.new(48.0, 0.37, 115.0),
	sawah_gubuk = Vector3.new(150.0, 0.74, 76.0),
})

-- Connected fallback graph keeping all paths strictly outside Toko Mbak Sati WIP.
local FALLBACK_EDGES: { [string]: { string } } = table.freeze({
	gerbang = table.freeze({
		"lapangan_tengah",
		"lapangan_selatan",
		"jalan_selatan",
	}),
	lapangan_tengah = table.freeze({
		"gerbang",
		"lapangan_utara",
		"lapangan_selatan",
		"teras_tengah",
	}),
	lapangan_utara = table.freeze({ "lapangan_tengah", "mushola_depan" }),
	lapangan_selatan = table.freeze({
		"gerbang",
		"lapangan_tengah",
		"perpus_depan",
	}),
	teras_tengah = table.freeze({ "lapangan_tengah", "kantin" }),
	kantin = table.freeze({ "teras_tengah" }),
	perpus_depan = table.freeze({ "lapangan_selatan" }),
	mushola_depan = table.freeze({ "lapangan_utara" }),
	jalan_selatan = table.freeze({ "gerbang", "pertigaan_samas" }),
	pertigaan_samas = table.freeze({ "jalan_selatan", "mie_ayam_depan" }),
	mie_ayam_depan = table.freeze({
		"pertigaan_samas",
		"gang_masjid_selatan",
		"balai_dusun_depan",
	}),
	balai_dusun_depan = table.freeze({ "mie_ayam_depan" }),
	gang_masjid_selatan = table.freeze({
		"mie_ayam_depan",
		"gang_masjid_utara",
		"samas_timur",
	}),
	gang_masjid_utara = table.freeze({ "gang_masjid_selatan", "masjid_depan" }),
	masjid_depan = table.freeze({ "gang_masjid_utara" }),
	samas_timur = table.freeze({ "gang_masjid_selatan", "nana_pancing_depan" }),
	nana_pancing_depan = table.freeze({ "samas_timur", "sawah_gubuk" }),
	sawah_gubuk = table.freeze({ "nana_pancing_depan" }),
})

local FALLBACK_FAMILIES: { Types.NpcFamilyDef } = {
	{
		id = "kel_hartono",
		surname = "Hartono",
		homeNode = "gerbang",
		memberIds = { "kepala_sekolah", "guru_kelas" },
		summary = "Keluarga pendidik utama SD Negeri Cimpon.",
	},
	{
		id = "kel_sari",
		surname = "Sari",
		homeNode = "kantin",
		memberIds = { "ibu_kantin", "petugas_perpus" },
		summary = "Pengelola kantin dan perpustakaan sekolah.",
	},
	{
		id = "kel_wijaya",
		surname = "Wijaya",
		homeNode = "lapangan_tengah",
		memberIds = { "pembina_pramuka", "guru_olahraga" },
		summary = "Pembina kegiatan Pramuka dan olahraga.",
	},
	{
		id = "kel_darussalam",
		surname = "Darussalam",
		homeNode = "masjid_depan",
		memberIds = { "penjaga_masjid", "penjaga_sekolah" },
		summary = "Penjaga ketertiban masjid dan gerbang sekolah.",
	},
	{
		id = "kel_santoso",
		surname = "Santoso",
		homeNode = "gang_masjid_selatan",
		memberIds = { "mandor_proyek", "pemilik_nana_pancing" },
		summary = "Pengawas proyek dan pengelola Nana Pancing.",
	},
}

local function makeSlot(
	startHour: number,
	endHour: number,
	activity: string,
	nodeId: string,
	escortTargetId: string?
): Types.NpcRoutineSlot
	return {
		startHour = startHour,
		endHour = endHour,
		activity = activity,
		nodeId = nodeId,
		escortTargetId = escortTargetId,
		dialogTag = nil,
	}
end

local FALLBACK_NPCS: { NpcLifeDef } = {
	{
		id = "kepala_sekolah",
		name = "Bapak Kepala Sekolah",
		familyId = "kel_hartono",
		relation = "Kepala Keluarga",
		role = "Kepala Sekolah",
		homeNode = "gerbang",
		rainOverrideNode = "teras_tengah",
		walkSpeed = 2.2,
		escortTargetId = nil,
		schedule = {
			makeSlot(6.5, 7.5, "Menyambut siswa di gerbang", "gerbang", nil),
			makeSlot(7.5, 11.5, "Memantau pembelajaran", "teras_tengah", nil),
			makeSlot(11.5, 13.5, "Shalat & evaluasi siang", "mushola_depan", nil),
		},
		shirtColor = "#B2986C",
		pantsColor = "#88724E",
		skinColor = "#E0B692",
		isChild = false,
		favoriteGiftId = nil,
		birthdayDay = nil,
	},
	{
		id = "guru_kelas",
		name = "Ibu Guru Kelas",
		familyId = "kel_hartono",
		relation = "Istri",
		role = "Guru Kelas",
		homeNode = "teras_tengah",
		rainOverrideNode = "teras_tengah",
		walkSpeed = 2.3,
		escortTargetId = nil,
		schedule = {
			makeSlot(6.5, 9.5, "Mengajar pagi", "teras_tengah", nil),
			makeSlot(9.5, 10.5, "Istirahat di kantin", "kantin", nil),
			makeSlot(10.5, 13.5, "Pendampingan siswa", "lapangan_selatan", nil),
		},
		shirtColor = "#B2986C",
		pantsColor = "#88724E",
		skinColor = "#D1A37D",
		isChild = false,
		favoriteGiftId = nil,
		birthdayDay = nil,
	},
	{
		id = "ibu_kantin",
		name = "Ibu Kantin",
		familyId = "kel_sari",
		relation = "Ibu",
		role = "Ibu Kantin",
		homeNode = "kantin",
		rainOverrideNode = "kantin",
		walkSpeed = 2.1,
		escortTargetId = nil,
		schedule = {
			makeSlot(6.5, 13.5, "Melayani kantin sekolah", "kantin", nil),
		},
		shirtColor = "#487454",
		pantsColor = "#3A383E",
		skinColor = "#D1A37D",
		isChild = false,
		favoriteGiftId = nil,
		birthdayDay = nil,
	},
	{
		id = "petugas_perpus",
		name = "Ibu Petugas Perpus",
		familyId = "kel_sari",
		relation = "Adik",
		role = "Petugas Perpustakaan",
		homeNode = "perpus_depan",
		rainOverrideNode = "perpus_depan",
		walkSpeed = 2.2,
		escortTargetId = nil,
		schedule = {
			makeSlot(6.5, 13.5, "Merapikan buku perpustakaan", "perpus_depan", nil),
		},
		shirtColor = "#406692",
		pantsColor = "#3A383E",
		skinColor = "#E8C2A0",
		isChild = false,
		favoriteGiftId = nil,
		birthdayDay = nil,
	},
	{
		id = "pembina_pramuka",
		name = "Kak Pembina Pramuka",
		familyId = "kel_wijaya",
		relation = "Kakak",
		role = "Pembina Pramuka",
		homeNode = "lapangan_tengah",
		rainOverrideNode = "teras_tengah",
		walkSpeed = 2.6,
		escortTargetId = nil,
		schedule = {
			makeSlot(6.5, 12.0, "Mempersiapkan kegiatan", "lapangan_tengah", nil),
			makeSlot(12.0, 14.0, "Latihan Pramuka", "lapangan_selatan", nil),
		},
		shirtColor = "#C6A26E",
		pantsColor = "#5C3A21",
		skinColor = "#C2916C",
		isChild = false,
		favoriteGiftId = nil,
		birthdayDay = nil,
	},
	{
		id = "guru_olahraga",
		name = "Pak Guru Olahraga",
		familyId = "kel_wijaya",
		relation = "Adik",
		role = "Guru Olahraga",
		homeNode = "lapangan_utara",
		rainOverrideNode = "teras_tengah",
		walkSpeed = 2.8,
		escortTargetId = nil,
		schedule = {
			makeSlot(6.5, 10.0, "Menyiapkan alat olahraga", "lapangan_utara", nil),
			makeSlot(10.0, 12.0, "Memimpin olahraga", "lapangan_tengah", nil),
			makeSlot(12.0, 13.5, "Evaluasi kebugaran", "perpus_depan", nil),
		},
		shirtColor = "#228BC8",
		pantsColor = "#1E2E4E",
		skinColor = "#D1A37D",
		isChild = false,
		favoriteGiftId = nil,
		birthdayDay = nil,
	},
	{
		id = "penjaga_masjid",
		name = "Pak Marbot Darussalam",
		familyId = "kel_darussalam",
		relation = "Ayah",
		role = "Penjaga Masjid",
		homeNode = "masjid_depan",
		rainOverrideNode = "masjid_depan",
		walkSpeed = 2.0,
		escortTargetId = nil,
		schedule = {
			makeSlot(6.5, 14.0, "Merawat Masjid Darussalam", "masjid_depan", nil),
		},
		shirtColor = "#F2F0EA",
		pantsColor = "#2C4E76",
		skinColor = "#D1A37D",
		isChild = false,
		favoriteGiftId = nil,
		birthdayDay = nil,
	},
	{
		id = "penjaga_sekolah",
		name = "Pak Penjaga Sekolah",
		familyId = "kel_darussalam",
		relation = "Paman",
		role = "Penjaga Sekolah",
		homeNode = "gerbang",
		rainOverrideNode = "teras_tengah",
		walkSpeed = 2.2,
		escortTargetId = nil,
		schedule = {
			makeSlot(6.5, 9.0, "Menjaga gerbang pagi", "gerbang", nil),
			makeSlot(9.0, 12.0, "Patroli halaman sekolah", "lapangan_selatan", nil),
			makeSlot(12.0, 14.0, "Membantu penyeberangan", "gerbang", nil),
		},
		shirtColor = "#2C3E58",
		pantsColor = "#3A383E",
		skinColor = "#C2916C",
		isChild = false,
		favoriteGiftId = nil,
		birthdayDay = nil,
	},
	{
		id = "mandor_proyek",
		name = "Pak Mandor Proyek",
		familyId = "kel_santoso",
		relation = "Ayah",
		role = "Mandor Proyek",
		homeNode = "gang_masjid_selatan",
		rainOverrideNode = "mie_ayam_depan",
		walkSpeed = 2.2,
		escortTargetId = nil,
		schedule = {
			makeSlot(6.5, 14.0, "Mengawasi pagar proyek", "gang_masjid_selatan", nil),
		},
		shirtColor = "#E06C24",
		pantsColor = "#3A383E",
		skinColor = "#C2916C",
		isChild = false,
		favoriteGiftId = nil,
		birthdayDay = nil,
	},
	{
		id = "pemilik_nana_pancing",
		name = "Pak Pemilik Nana Pancing",
		familyId = "kel_santoso",
		relation = "Paman",
		role = "Pemilik Nana Pancing",
		homeNode = "nana_pancing_depan",
		rainOverrideNode = "nana_pancing_depan",
		walkSpeed = 2.1,
		escortTargetId = nil,
		schedule = {
			makeSlot(6.5, 14.0, "Menjaga kios pancing", "nana_pancing_depan", nil),
		},
		shirtColor = "#487454",
		pantsColor = "#D6C6AC",
		skinColor = "#E8C2A0",
		isChild = false,
		favoriteGiftId = nil,
		birthdayDay = nil,
	},
}

local started = false
local npcFolder: Folder? = nil
local heartbeatConn: RBXScriptConnection? = nil
local destroyConn: RBXScriptConnection? = nil
local unsubscribeSchedule: (() -> ())? = nil
local unsubscribeWeather: (() -> ())? = nil
local waypointGraph: WaypointGraphLike? = nil

local simStates: { SimState } = {}
local simById: { [string]: SimState } = {}
local dramaFocusSet: { [string]: boolean } = {}
local activityOverrides: { [string]: ActivityOverride } = {}
local activityRigCapOverride: number? = nil
local families: { Types.NpcFamilyDef } = {}
local familyById: { [string]: Types.NpcFamilyDef } = {}

local rigPool: { RigSlot } = {}
local moveParts: { BasePart } = {}
local moveCFrames: { CFrame } = {}

local currentHour = Config.SCHOOL_DAY_START_HOUR
local currentWeatherId: Types.WeatherId = "cerah"
local isRaining = false
local simAccumulator = 0
local renderAccumulator = 0
local activeRigCount = 0
local remotesRef: any? = nil
local lastBroadcastAt = -math.huge
local NPC_LIFE_BROADCAST_INTERVAL_SEC = 2.0

local function computeStableHash(str: string): number
	local h = 5381
	for i = 1, #str do
		h = (h * 33 + string.byte(str, i)) % 2147483647
	end
	return h
end

local function computeIdleOffsetStuds(npcId: string): Vector3
	local h = computeStableHash(npcId)
	local angle = ((h % 360) / 360) * TWO_PI
	local radiusFrac = ((math.floor(h / 360)) % 1000) / 999
	local radiusM = 0.85 + radiusFrac * (1.9 - 0.85)
	local rStuds = radiusM * STUDS_PER_METER
	return Vector3.new(math.cos(angle) * rStuds, 0, math.sin(angle) * rStuds)
end

local function lerpAngle(fromYaw: number, toYaw: number, alpha: number): number
	local diff = ((toYaw - fromYaw + math.pi) % TWO_PI) - math.pi
	return fromYaw + diff * alpha
end

local function inferAppearance(def: NpcLifeDef): (boolean, boolean, boolean, Color3, Color3)
	local h = computeStableHash(def.id)
	local nameLower = string.lower(def.name)
	local roleLower = string.lower(def.role)
	local relLower = string.lower(def.relation)
	local firstWord = string.match(nameLower, "^(%a+)") or ""

	local isFemale = relLower == "ibu"
		or relLower == "istri"
		or relLower == "nenek"
		or firstWord == "bu"
		or firstWord == "ibu"
		or firstWord == "mbak"
		or firstWord == "nyai"
		or FEMALE_FIRST_NAMES[firstWord] == true
		or string.find(roleLower, "ibu ", 1, true) ~= nil
		or string.find(roleLower, "siswi", 1, true) ~= nil

	local isTeacherOrStaff = string.find(roleLower, "guru", 1, true) ~= nil
		or string.find(roleLower, "kepala sekolah", 1, true) ~= nil
		or string.find(roleLower, "pustakawan", 1, true) ~= nil
		or string.find(roleLower, "koperasi", 1, true) ~= nil

	local hasHijab = false
	if isFemale then
		if def.isChild then
			hasHijab = (h % 2) == 0
		else
			hasHijab = true
		end
	end

	local hasPeci = false
	if not isFemale then
		hasPeci = relLower == "kakek"
			or string.find(roleLower, "takmir", 1, true) ~= nil
			or string.find(roleLower, "marbot", 1, true) ~= nil
			or string.find(roleLower, "masjid", 1, true) ~= nil
			or string.find(roleLower, "kepala dusun", 1, true) ~= nil
			or string.find(roleLower, "ustadz", 1, true) ~= nil
	end

	local hairColor = HAIR_PALETTE[(h % #HAIR_PALETTE) + 1]
	local hijabColor = if isTeacherOrStaff
		then HIJAB_PALETTE[1]
		else HIJAB_PALETTE[((math.floor(h / 7)) % #HIJAB_PALETTE) + 1]

	return isFemale, hasHijab, hasPeci, hairColor, hijabColor
end

local function isNpcFocused(npcId: string): boolean
	return dramaFocusSet[npcId] == true or activityOverrides[npcId] ~= nil
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function parseHexColor(hex: any, fallback: Color3): Color3
	if type(hex) ~= "string" then
		return fallback
	end
	local clean = string.gsub(hex, "#", "")
	if #clean ~= 6 then
		return fallback
	end
	local r = tonumber(string.sub(clean, 1, 2), 16)
	local g = tonumber(string.sub(clean, 3, 4), 16)
	local b = tonumber(string.sub(clean, 5, 6), 16)
	if r == nil or g == nil or b == nil then
		return fallback
	end
	return Color3.fromRGB(r, g, b)
end

local function safeRequireSibling(moduleName: string): any?
	local parent = script.Parent
	if parent == nil then
		return nil
	end
	local inst = parent:FindFirstChild(moduleName)
	if inst == nil or not inst:IsA("ModuleScript") then
		return nil
	end
	local ok, mod = pcall(require, inst)
	if ok and type(mod) == "table" then
		return mod
	end
	return nil
end

local function decodeDataInstance(inst: Instance?): any?
	if inst == nil then
		return nil
	end
	if inst:IsA("ModuleScript") then
		local ok, decoded = pcall(require, inst)
		if ok and type(decoded) == "table" then
			return decoded
		end
	elseif inst:IsA("StringValue") and #inst.Value > 0 then
		local ok, decoded = pcall(HttpService.JSONDecode, HttpService, inst.Value)
		if ok and type(decoded) == "table" then
			return decoded
		end
	end
	return nil
end

local function getNodePosM(nodeId: string): Vector3?
	local graph = waypointGraph
	if graph ~= nil then
		if type(graph.getNodePosM) == "function" then
			local ok, pos = pcall(graph.getNodePosM, nodeId)
			if ok and typeof(pos) == "Vector3" then
				return pos
			end
		end
		if type(graph.NODES) == "table" then
			local pos = graph.NODES[nodeId]
			if typeof(pos) == "Vector3" then
				return pos
			end
		end
		if type(graph.getNodePosition) == "function" then
			local ok, pos = pcall(graph.getNodePosition, nodeId)
			if ok and typeof(pos) == "Vector3" then
				return pos / STUDS_PER_METER
			end
		end
	end
	return FALLBACK_NODES_M[nodeId]
end

local function getNodePosStuds(nodeId: string): Vector3
	local posM = getNodePosM(nodeId)
	if posM ~= nil then
		return posM * STUDS_PER_METER
	end
	return FALLBACK_NODES_M.gerbang * STUDS_PER_METER
end

local function fallbackBfsPath(fromId: string, toId: string): ({ Vector3 }, { string })
	if fromId == toId then
		return { getNodePosStuds(fromId) }, { fromId }
	end
	if FALLBACK_NODES_M[fromId] == nil or FALLBACK_NODES_M[toId] == nil then
		return { getNodePosStuds(toId) }, { toId }
	end

	local queue: { string } = { fromId }
	local head = 1
	local tail = 1
	local visited: { [string]: boolean } = { [fromId] = true }
	local parent: { [string]: string } = {}
	local found = false

	while head <= tail do
		local current = queue[head]
		head += 1
		if current == toId then
			found = true
			break
		end
		local neighbors = FALLBACK_EDGES[current]
		if neighbors ~= nil then
			for _, nextId in ipairs(neighbors) do
				if not visited[nextId] and FALLBACK_NODES_M[nextId] ~= nil then
					visited[nextId] = true
					parent[nextId] = current
					tail += 1
					queue[tail] = nextId
				end
			end
		end
	end

	if not found then
		return { getNodePosStuds(toId) }, { toId }
	end

	local rev: { string } = {}
	local cursor: string? = toId
	while cursor ~= nil do
		table.insert(rev, cursor)
		if cursor == fromId then
			break
		end
		cursor = parent[cursor]
	end

	local positions: { Vector3 } = table.create(#rev)
	local nodeIds: { string } = table.create(#rev)
	for i = #rev, 1, -1 do
		local nid = rev[i]
		table.insert(nodeIds, nid)
		table.insert(positions, getNodePosStuds(nid))
	end
	return positions, nodeIds
end

local function findGraphPath(fromId: string, toId: string): ({ Vector3 }, { string })
	local graph = waypointGraph
	if graph ~= nil and type(graph.findPath) == "function" then
		local ok, result = pcall(graph.findPath, fromId, toId)
		if ok and type(result) == "table" and #result > 0 then
			local positions: { Vector3 } = {}
			local nodeIds: { string } = {}
			for _, item in ipairs(result) do
				if typeof(item) == "Vector3" then
					table.insert(positions, item)
					table.insert(nodeIds, toId)
				elseif type(item) == "string" then
					table.insert(positions, getNodePosStuds(item))
					table.insert(nodeIds, item)
				end
			end
			if #positions > 0 then
				nodeIds[#nodeIds] = toId
				return positions, nodeIds
			end
		end
	end
	return fallbackBfsPath(fromId, toId)
end

local function sanitizeSlot(raw: any): Types.NpcRoutineSlot?
	if type(raw) ~= "table" then
		return nil
	end
	local startHour = if isFiniteNumber(raw.startHour)
		then raw.startHour
		elseif isFiniteNumber(raw.start_hour) then raw.start_hour
		else nil
	local endHour = if isFiniteNumber(raw.endHour)
		then raw.endHour
		elseif isFiniteNumber(raw.end_hour) then raw.end_hour
		else nil
	local nodeId = if type(raw.nodeId) == "string" and #raw.nodeId > 0
		then raw.nodeId
		elseif type(raw.node_id) == "string" and #raw.node_id > 0 then raw.node_id
		else nil
	if startHour == nil or endHour == nil or nodeId == nil then
		return nil
	end
	local activity = if type(raw.activity) == "string" and #raw.activity > 0
		then raw.activity
		else "Beraktivitas di desa"
	local escortTargetId = if type(raw.escortTargetId) == "string"
			and #raw.escortTargetId > 0
		then raw.escortTargetId
		elseif
			type(raw.escort_target_id) == "string" and #raw.escort_target_id > 0
		then raw.escort_target_id
		else nil
	local dialogTag = if type(raw.dialogTag) == "string" and #raw.dialogTag > 0
		then raw.dialogTag
		elseif type(raw.dialog_tag) == "string" and #raw.dialog_tag > 0 then raw.dialog_tag
		else nil
	return {
		startHour = startHour,
		endHour = endHour,
		activity = activity,
		nodeId = nodeId,
		escortTargetId = escortTargetId,
		dialogTag = dialogTag,
	}
end

local function sanitizeFamily(raw: any): Types.NpcFamilyDef?
	if type(raw) ~= "table" or type(raw.id) ~= "string" or #raw.id == 0 then
		return nil
	end
	local surname = if type(raw.surname) == "string" and #raw.surname > 0
		then raw.surname
		else raw.id
	local homeNode = if type(raw.homeNode) == "string" and #raw.homeNode > 0
		then raw.homeNode
		elseif type(raw.home_node) == "string" and #raw.home_node > 0 then raw.home_node
		else "gerbang"
	local rawMembers = if type(raw.memberIds) == "table"
		then raw.memberIds
		elseif type(raw.member_ids) == "table" then raw.member_ids
		else {}
	local members: { string } = {}
	for _, mid in ipairs(rawMembers) do
		if type(mid) == "string" and #mid > 0 then
			table.insert(members, mid)
		end
	end
	local summary = if type(raw.summary) == "string" then raw.summary else ""
	return {
		id = raw.id,
		surname = surname,
		homeNode = homeNode,
		memberIds = members,
		summary = summary,
	}
end

local function sanitizeNpc(raw: any): NpcLifeDef?
	if type(raw) ~= "table" or type(raw.id) ~= "string" or #raw.id == 0 then
		return nil
	end
	local homeNode = if type(raw.homeNode) == "string" and #raw.homeNode > 0
		then raw.homeNode
		elseif type(raw.home_node) == "string" and #raw.home_node > 0 then raw.home_node
		else "gerbang"
	local rainNode = if type(raw.rainOverrideNode) == "string"
			and #raw.rainOverrideNode > 0
		then raw.rainOverrideNode
		elseif
			type(raw.rain_override_node) == "string" and #raw.rain_override_node > 0
		then raw.rain_override_node
		else homeNode
	local walkSpeed = if isFiniteNumber(raw.walkSpeed) and raw.walkSpeed > 0
		then raw.walkSpeed
		elseif isFiniteNumber(raw.walk_speed) and raw.walk_speed > 0 then raw.walk_speed
		else DEFAULT_WALK_SPEED_MS
	local rawSchedule = if type(raw.schedule) == "table" then raw.schedule else {}
	local schedule: { Types.NpcRoutineSlot } = {}
	for _, rawSlot in ipairs(rawSchedule) do
		local slot = sanitizeSlot(rawSlot)
		if slot ~= nil then
			table.insert(schedule, slot)
		end
	end
	if #schedule == 0 then
		table.insert(schedule, makeSlot(0, 24, "Beraktivitas di rumah", homeNode, nil))
	end
	local familyId = if type(raw.familyId) == "string" and #raw.familyId > 0
		then raw.familyId
		elseif type(raw.family_id) == "string" and #raw.family_id > 0 then raw.family_id
		else "kel_cimpon"
	local escortTargetId = if type(raw.escortTargetId) == "string"
			and #raw.escortTargetId > 0
		then raw.escortTargetId
		elseif
			type(raw.escort_target_id) == "string" and #raw.escort_target_id > 0
		then raw.escort_target_id
		else nil
	local favoriteGiftId = if type(raw.favoriteGiftId) == "string"
			and #raw.favoriteGiftId > 0
		then raw.favoriteGiftId
		elseif
			type(raw.favorite_gift_id) == "string" and #raw.favorite_gift_id > 0
		then raw.favorite_gift_id
		else nil
	local rawBirthday = if isFiniteNumber(raw.birthdayDay)
		then raw.birthdayDay
		elseif isFiniteNumber(raw.birthday_day) then raw.birthday_day
		else nil
	local birthdayDay = if rawBirthday ~= nil and rawBirthday >= 1
		then math.floor(rawBirthday)
		else nil
	return {
		id = raw.id,
		name = if type(raw.name) == "string" and #raw.name > 0 then raw.name else raw.id,
		familyId = familyId,
		relation = if type(raw.relation) == "string" then raw.relation else "Warga",
		role = if type(raw.role) == "string" then raw.role else "Warga Desa",
		homeNode = homeNode,
		rainOverrideNode = rainNode,
		walkSpeed = math.clamp(walkSpeed, 0.8, 6.0),
		escortTargetId = escortTargetId,
		schedule = schedule,
		shirtColor = if type(raw.shirtColor) == "string"
			then raw.shirtColor
			elseif type(raw.shirt_color) == "string" then raw.shirt_color
			else nil,
		pantsColor = if type(raw.pantsColor) == "string"
			then raw.pantsColor
			elseif type(raw.pants_color) == "string" then raw.pants_color
			else nil,
		skinColor = if type(raw.skinColor) == "string"
			then raw.skinColor
			elseif type(raw.skin_color) == "string" then raw.skin_color
			else nil,
		isChild = raw.isChild == true or raw.is_child == true,
		favoriteGiftId = favoriteGiftId,
		birthdayDay = birthdayDay,
	}
end

local function loadNpcData(): ({ Types.NpcFamilyDef }, { NpcLifeDef })
	local container = ServerStorage:FindFirstChild(DATA_FOLDER_NAME)
	local target: Instance? = container
	if container ~= nil and container:IsA("Folder") then
		target = container:FindFirstChild(DATA_ITEM_NAME)
	end

	local decoded = decodeDataInstance(target)
	if type(decoded) == "table" then
		local loadedFamilies: { Types.NpcFamilyDef } = {}
		local loadedNpcs: { NpcLifeDef } = {}
		if type(decoded.families) == "table" then
			for _, rawFam in ipairs(decoded.families) do
				local fam = sanitizeFamily(rawFam)
				if fam ~= nil then
					table.insert(loadedFamilies, fam)
				end
			end
		end
		if type(decoded.npcs) == "table" then
			for _, rawNpc in ipairs(decoded.npcs) do
				local npc = sanitizeNpc(rawNpc)
				if npc ~= nil then
					table.insert(loadedNpcs, npc)
				end
			end
		end
		if #loadedNpcs > 0 then
			return loadedFamilies, loadedNpcs
		end
	end

	return FALLBACK_FAMILIES, FALLBACK_NPCS
end

local function getActiveSlot(def: NpcLifeDef, hour: number): Types.NpcRoutineSlot
	for _, slot in ipairs(def.schedule) do
		if slot.startHour <= slot.endHour then
			if hour >= slot.startHour and hour < slot.endHour then
				return slot
			end
		else
			if hour >= slot.startHour or hour < slot.endHour then
				return slot
			end
		end
	end
	return def.schedule[1]
end

local function assignTargetNode(state: SimState, targetNode: string, snap: boolean): ()
	state.targetNode = targetNode
	local targetPos = getNodePosStuds(targetNode) + state.idleOffset
	if snap then
		state.pos = targetPos
		state.renderPos = targetPos
		state.renderYaw = state.yaw
		state.currentNode = targetNode
		state.isMoving = false
		table.clear(state.waypoints)
		table.clear(state.waypointNodes)
		state.waypointIndex = 1
		return
	end
	if state.currentNode == targetNode and not state.isMoving then
		return
	end
	local path, nodeIds = findGraphPath(state.currentNode, targetNode)
	if #path > 0 then
		path[#path] = targetPos
	end
	state.waypoints = path
	state.waypointNodes = nodeIds
	state.waypointIndex = 1
	state.isMoving = #path > 0
end

local function refreshStateTarget(state: SimState, snap: boolean): ()
	local override = activityOverrides[state.def.id]
	if override ~= nil then
		state.isSheltering = false
		state.activeEscortTargetId = nil
		if override.label ~= nil and #override.label > 0 then
			state.activity = override.label
		end
		table.clear(state.waypoints)
		table.clear(state.waypointNodes)
		state.waypointIndex = 1
		local flatDist =
			Vector3.new(override.pos.X - state.pos.X, 0, override.pos.Z - state.pos.Z).Magnitude
		if snap or flatDist > ACTIVITY_WALK_DIST_STUDS then
			state.pos = override.pos
			state.yaw = override.yaw
			state.renderPos = override.pos
			state.renderYaw = override.yaw
			state.isMoving = false
		else
			state.isMoving = flatDist > WAYPOINT_REACH_EPSILON
		end
		return
	end
	if isRaining then
		state.isSheltering = true
		state.activity = "Berteduh dari hujan"
		state.activeEscortTargetId = nil
		assignTargetNode(state, state.def.rainOverrideNode, snap)
	else
		state.isSheltering = false
		local slot = getActiveSlot(state.def, currentHour)
		state.activity = slot.activity
		state.activeEscortTargetId = slot.escortTargetId
		assignTargetNode(state, slot.nodeId, snap)
	end
end

local function refreshAllTargets(snap: boolean): ()
	for _, state in ipairs(simStates) do
		refreshStateTarget(state, snap)
	end
end

local function makeRigPart(parent: Instance, name: string, size: Vector3, color: Color3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function createRigSlot(index: number): RigSlot
	local model = Instance.new("Model")
	model.Name = string.format("NpcRig_%02d", index)

	local torso = makeRigPart(model, "Torso", Vector3.new(1.28, 1.48, 0.64), DEFAULT_SHIRT)
	local head = makeRigPart(model, "Head", Vector3.new(0.88, 0.88, 0.88), DEFAULT_SKIN)
	local headMesh = Instance.new("SpecialMesh")
	headMesh.MeshType = Enum.MeshType.Head
	headMesh.Scale = Vector3.new(1.12, 1.12, 1.12)
	headMesh.Parent = head

	local leftArm = makeRigPart(model, "LeftArm", Vector3.new(0.42, 1.24, 0.42), DEFAULT_SHIRT)
	local rightArm = makeRigPart(model, "RightArm", Vector3.new(0.42, 1.24, 0.42), DEFAULT_SHIRT)
	local leftLeg = makeRigPart(model, "LeftLeg", Vector3.new(0.48, 1.48, 0.50), DEFAULT_PANTS)
	local rightLeg = makeRigPart(model, "RightLeg", Vector3.new(0.48, 1.48, 0.50), DEFAULT_PANTS)
	local leftShoe = makeRigPart(model, "LeftShoe", Vector3.new(0.46, 0.24, 0.66), SHOE_COLOR)
	local rightShoe = makeRigPart(model, "RightShoe", Vector3.new(0.46, 0.24, 0.66), SHOE_COLOR)

	-- Face details (eyes & smile, all CastShadow = false)
	local eyeL = makeRigPart(model, "EyeL", Vector3.new(0.11, 0.13, 0.04), EYE_COLOR)
	local eyeR = makeRigPart(model, "EyeR", Vector3.new(0.11, 0.13, 0.04), EYE_COLOR)
	local smile = makeRigPart(model, "Smile", Vector3.new(0.24, 0.05, 0.04), SMILE_COLOR)

	-- Reusable headwear/hair accessories (visibility toggled per NPC in bindRigToNpc)
	local hairTop = makeRigPart(model, "HairTop", Vector3.new(0.94, 0.34, 0.94), HAIR_PALETTE[1])
	local hairBack = makeRigPart(model, "HairBack", Vector3.new(0.92, 0.46, 0.28), HAIR_PALETTE[1])
	local hijabCap = makeRigPart(model, "HijabCap", Vector3.new(0.98, 0.88, 0.94), HIJAB_PALETTE[1])
	local hijabBack =
		makeRigPart(model, "HijabBack", Vector3.new(1.00, 0.78, 0.62), HIJAB_PALETTE[1])
	local hijabDrape =
		makeRigPart(model, "HijabDrape", Vector3.new(0.88, 0.34, 0.44), HIJAB_PALETTE[1])
	local peci = makeRigPart(model, "Peci", Vector3.new(0.94, 0.32, 0.96), PECI_COLOR)

	hijabCap.Transparency = 1
	hijabBack.Transparency = 1
	hijabDrape.Transparency = 1
	peci.Transparency = 1

	-- 2-part lightweight umbrella (hidden when dry)
	local umbrellaHandle =
		makeRigPart(model, "UmbrellaHandle", Vector3.new(0.12, 2.2, 0.12), UMBRELLA_HANDLE_COLOR)
	local umbrellaCanopy =
		makeRigPart(model, "UmbrellaCanopy", Vector3.new(3.0, 0.25, 3.0), UMBRELLA_CANOPY_COLOR)
	umbrellaHandle.Transparency = 1
	umbrellaCanopy.Transparency = 1

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DialogPrompt"
	prompt.ActionText = "Bicara"
	prompt.ObjectText = "Warga"
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = Config.EXAM_PROMPT_MAX_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = torso
	CollectionService:AddTag(prompt, DIALOG_TAG)

	model.PrimaryPart = torso

	return {
		index = index,
		model = model,
		torso = torso,
		head = head,
		leftArm = leftArm,
		rightArm = rightArm,
		leftLeg = leftLeg,
		rightLeg = rightLeg,
		leftShoe = leftShoe,
		rightShoe = rightShoe,
		eyeL = eyeL,
		eyeR = eyeR,
		smile = smile,
		hairTop = hairTop,
		hairBack = hairBack,
		hijabCap = hijabCap,
		hijabBack = hijabBack,
		hijabDrape = hijabDrape,
		peci = peci,
		umbrellaHandle = umbrellaHandle,
		umbrellaCanopy = umbrellaCanopy,
		prompt = prompt,
		npcId = nil,
		dirty = true,
		lastPoseKey = "stand",
		lastShowUmbrella = false,
	}
end

local function resolveUniformColors(state: SimState): (Color3, Color3)
	local override = activityOverrides[state.def.id]
	if override ~= nil and override.uniform ~= nil then
		local palette = UNIFORM_PALETTES[override.uniform]
		if palette ~= nil then
			return palette.shirt, palette.pants
		end
	end
	return state.shirtColor, state.pantsColor
end

local function applyOutfitColors(slot: RigSlot, state: SimState): ()
	local shirtColor, pantsColor = resolveUniformColors(state)
	slot.torso.Color = shirtColor
	slot.leftArm.Color = shirtColor
	slot.rightArm.Color = shirtColor
	slot.leftLeg.Color = pantsColor
	slot.rightLeg.Color = pantsColor
end

local function bindRigToNpc(slot: RigSlot, state: SimState): ()
	local folder = npcFolder
	if folder == nil then
		return
	end
	slot.npcId = state.def.id
	state.rigIndex = slot.index
	state.boundAtClock = os.clock()
	-- Snap render state immediately so spawning never slides across the map.
	state.renderPos = state.pos
	state.renderYaw = state.yaw
	slot.dirty = true

	local s = state.scale
	slot.torso.Size = Vector3.new(1.28, 1.48, 0.64) * s
	slot.head.Size = Vector3.new(0.88, 0.88, 0.88) * s
	slot.leftArm.Size = Vector3.new(0.42, 1.24, 0.42) * s
	slot.rightArm.Size = Vector3.new(0.42, 1.24, 0.42) * s
	slot.leftLeg.Size = Vector3.new(0.48, 1.48, 0.50) * s
	slot.rightLeg.Size = Vector3.new(0.48, 1.48, 0.50) * s
	slot.leftShoe.Size = Vector3.new(0.46, 0.24, 0.66) * s
	slot.rightShoe.Size = Vector3.new(0.46, 0.24, 0.66) * s
	slot.eyeL.Size = Vector3.new(0.11, 0.13, 0.04) * s
	slot.eyeR.Size = Vector3.new(0.11, 0.13, 0.04) * s
	slot.smile.Size = Vector3.new(0.24, 0.05, 0.04) * s
	slot.hairTop.Size = Vector3.new(0.94, 0.34, 0.94) * s
	slot.hairBack.Size = Vector3.new(0.92, if state.isFemale then 0.68 else 0.46, 0.28) * s
	slot.hijabCap.Size = Vector3.new(0.98, 0.88, 0.94) * s
	slot.hijabBack.Size = Vector3.new(1.00, 0.78, 0.62) * s
	slot.hijabDrape.Size = Vector3.new(0.88, 0.34, 0.44) * s
	slot.peci.Size = Vector3.new(0.94, 0.32, 0.96) * s

	applyOutfitColors(slot, state)
	slot.head.Color = state.skinColor
	slot.hairTop.Color = state.hairColor
	slot.hairBack.Color = state.hairColor
	slot.hijabCap.Color = state.hijabColor
	slot.hijabBack.Color = state.hijabColor
	slot.hijabDrape.Color = state.hijabColor

	local hijabTrans = if state.hasHijab then 0 else 1
	local hairTrans = if state.hasHijab then 1 else 0
	local peciTrans = if not state.hasHijab and state.hasPeci then 0 else 1
	slot.hijabCap.Transparency = hijabTrans
	slot.hijabBack.Transparency = hijabTrans
	slot.hijabDrape.Transparency = hijabTrans
	slot.hairTop.Transparency = hairTrans
	slot.hairBack.Transparency = hairTrans
	slot.peci.Transparency = peciTrans

	slot.model.Name = state.def.id
	slot.model:SetAttribute("NpcId", state.def.id)
	slot.model:SetAttribute("DisplayName", state.def.name)
	slot.model:SetAttribute("FamilyId", state.def.familyId)
	slot.model:SetAttribute("Role", state.def.role)
	slot.model:SetAttribute("IsSheltering", state.isSheltering)

	slot.prompt:SetAttribute("NpcId", state.def.id)
	slot.prompt.ObjectText = state.def.name
	slot.prompt.Enabled = true

	local showUmbrella = isRaining and state.isSheltering
	local umbrellaTrans = if showUmbrella then 0 else 1
	slot.umbrellaHandle.Transparency = umbrellaTrans
	slot.umbrellaCanopy.Transparency = umbrellaTrans
	slot.lastShowUmbrella = showUmbrella
	slot.lastPoseKey = "bind"

	slot.model.Parent = folder
end

local function unbindRig(slot: RigSlot): ()
	if slot.npcId ~= nil then
		local prev = simById[slot.npcId]
		if prev ~= nil and prev.rigIndex == slot.index then
			prev.rigIndex = nil
		end
		slot.npcId = nil
	end
	slot.prompt.Enabled = false
	slot.prompt:SetAttribute("NpcId", nil)
	slot.umbrellaHandle.Transparency = 1
	slot.umbrellaCanopy.Transparency = 1
	slot.lastShowUmbrella = false
	slot.dirty = false
	slot.torso.CFrame = PARKED_CFRAME
	slot.model.Parent = nil
end

local function getMaxActiveRigs(): number
	if activityRigCapOverride ~= nil then
		return activityRigCapOverride
	end
	local cfg = (Config :: any).MAX_ACTIVE_NPC_RIGS
	if isFiniteNumber(cfg) and cfg > 0 then
		return math.min(math.floor(cfg), DEFAULT_MAX_RIGS)
	end
	return DEFAULT_MAX_RIGS
end

local function getSimTickSec(): number
	local cfg = (Config :: any).NPC_SIM_TICK_SEC
	if isFiniteNumber(cfg) and cfg >= 0.05 then
		return cfg
	end
	return DEFAULT_SIM_TICK_SEC
end

local function getRenderIntervalSec(): number
	local cfg = (Config :: any).NPC_RENDER_INTERVAL_SEC
	if isFiniteNumber(cfg) and cfg >= 0.016 then
		return cfg
	end
	return DEFAULT_RENDER_INTERVAL_SEC
end

local function getLodMinDwellSec(): number
	local cfg = (Config :: any).NPC_LOD_MIN_DWELL_SEC
	if isFiniteNumber(cfg) and cfg >= 0 then
		return cfg
	end
	return DEFAULT_MIN_DWELL_SEC
end

local function getLodRadiiStuds(): (number, number)
	local spawnM = (Config :: any).NPC_LOD_SPAWN_RADIUS_M
	local despawnM = (Config :: any).NPC_LOD_DESPAWN_RADIUS_M
	local sM = if isFiniteNumber(spawnM) and spawnM > 0 then spawnM else DEFAULT_SPAWN_RADIUS_M
	local dM = if isFiniteNumber(despawnM) and despawnM > sM
		then despawnM
		else DEFAULT_DESPAWN_RADIUS_M
	return sM * STUDS_PER_METER, dM * STUDS_PER_METER
end

local function collectPlayerPositions(): { Vector3 }
	local positions: { Vector3 } = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local character = player.Character
		if character ~= nil then
			local hrp = character:FindFirstChild("HumanoidRootPart")
			if hrp ~= nil and hrp:IsA("BasePart") then
				table.insert(positions, hrp.Position)
			elseif character.PrimaryPart ~= nil then
				table.insert(positions, character.PrimaryPart.Position)
			end
		end
	end
	if #positions == 0 then
		table.insert(positions, getNodePosStuds("gerbang"))
	end
	return positions
end

local function nearestDistanceTo(pos: Vector3, playerPositions: { Vector3 }): number
	local best = math.huge
	for _, p in ipairs(playerPositions) do
		local d = (pos - p).Magnitude
		if d < best then
			best = d
		end
	end
	return best
end

local function updateLodPool(playerPositions: { Vector3 }): ()
	local now = os.clock()
	local maxRigs = getMaxActiveRigs()
	local spawnRadius, despawnRadius = getLodRadiiStuds()
	local forceEvictRadius = despawnRadius * DESPAWN_FORCE_MULTIPLIER
	local minDwellSec = getLodMinDwellSec()

	local activeCount = 0
	for _, slot in ipairs(rigPool) do
		local npcId = slot.npcId
		if npcId ~= nil then
			local state = simById[npcId]
			if state == nil then
				unbindRig(slot)
			else
				local isFocus = isNpcFocused(npcId)
				local dist = nearestDistanceTo(state.pos, playerPositions)
				local dwellElapsed = now - state.boundAtClock
				local shouldEvict = not isFocus
					and (
						dist > forceEvictRadius
						or (dist > despawnRadius and dwellElapsed >= minDwellSec)
					)
				if shouldEvict then
					unbindRig(slot)
				else
					activeCount += 1
				end
			end
		end
	end

	-- Trim extra rigs cleanly when the active cap is lowered (e.g. 30 -> 18).
	if activeCount > maxRigs then
		local boundSlots: { { slot: RigSlot, dist: number, isFocus: boolean } } = {}
		for _, slot in ipairs(rigPool) do
			local npcId = slot.npcId
			if npcId ~= nil then
				local state = simById[npcId]
				local dist = if state ~= nil
					then nearestDistanceTo(state.pos, playerPositions)
					else math.huge
				table.insert(boundSlots, {
					slot = slot,
					dist = dist,
					isFocus = isNpcFocused(npcId),
				})
			end
		end
		table.sort(boundSlots, function(a, b)
			if a.isFocus ~= b.isFocus then
				return not a.isFocus
			end
			if a.dist ~= b.dist then
				return a.dist > b.dist
			end
			return a.slot.index > b.slot.index
		end)
		local excess = activeCount - maxRigs
		for i = 1, excess do
			local entry = boundSlots[i]
			if entry == nil then
				break
			end
			unbindRig(entry.slot)
			activeCount -= 1
		end
	end

	local candidates: { { state: SimState, dist: number, isFocus: boolean } } = {}
	for _, state in ipairs(simStates) do
		if state.rigIndex == nil then
			local isFocus = isNpcFocused(state.def.id)
			local dist = nearestDistanceTo(state.pos, playerPositions)
			if isFocus or dist <= spawnRadius then
				table.insert(candidates, {
					state = state,
					dist = dist,
					isFocus = isFocus,
				})
			end
		end
	end

	if #candidates > 1 then
		table.sort(candidates, function(a, b)
			if a.isFocus ~= b.isFocus then
				return a.isFocus
			end
			return a.dist < b.dist
		end)
	end

	local candidateIdx = 1
	while activeCount < maxRigs and candidateIdx <= #candidates do
		local freeSlot: RigSlot? = nil
		for _, slot in ipairs(rigPool) do
			if slot.npcId == nil then
				freeSlot = slot
				break
			end
		end
		if freeSlot == nil then
			if #rigPool >= maxRigs then
				break
			end
			freeSlot = createRigSlot(#rigPool + 1)
			table.insert(rigPool, freeSlot)
		end
		bindRigToNpc(freeSlot, candidates[candidateIdx].state)
		activeCount += 1
		candidateIdx += 1
	end

	-- Evict farthest non-focus rigs (preferring those past minDwell) so focus/activity NPCs fit.
	while candidateIdx <= #candidates and candidates[candidateIdx].isFocus do
		local evictSlot: RigSlot? = nil
		local farthestDist = -1
		local evictPastDwell: RigSlot? = nil
		local farthestPastDwellDist = -1
		for _, slot in ipairs(rigPool) do
			local npcId = slot.npcId
			if npcId ~= nil and not isNpcFocused(npcId) then
				local state = simById[npcId]
				local dist = if state ~= nil
					then nearestDistanceTo(state.pos, playerPositions)
					else math.huge
				local dwellElapsed = if state ~= nil then (now - state.boundAtClock) else math.huge
				if dist > farthestDist then
					farthestDist = dist
					evictSlot = slot
				end
				if dwellElapsed >= minDwellSec and dist > farthestPastDwellDist then
					farthestPastDwellDist = dist
					evictPastDwell = slot
				end
			end
		end
		local chosen = evictPastDwell or evictSlot
		if chosen == nil then
			break
		end
		unbindRig(chosen)
		bindRigToNpc(chosen, candidates[candidateIdx].state)
		candidateIdx += 1
	end

	activeRigCount = activeCount
end

local function advanceToward(state: SimState, targetPos: Vector3, maxStep: number): boolean
	local delta = targetPos - state.pos
	local flatDelta = Vector3.new(delta.X, 0, delta.Z)
	local dist = flatDelta.Magnitude
	if dist <= maxStep or dist <= WAYPOINT_REACH_EPSILON then
		state.pos = targetPos
		return true
	end
	local dir = delta / math.max(delta.Magnitude, 1e-4)
	state.pos += dir * maxStep
	state.yaw = math.atan2(-flatDelta.X, -flatDelta.Z)
	return false
end

local function stepSimulation(dt: number): ()
	for _, state in ipairs(simStates) do
		local maxStep = state.walkSpeedStuds * dt
		local override = activityOverrides[state.def.id]
		if override ~= nil then
			state.isSheltering = false
			state.activeEscortTargetId = nil
			local marchStep = math.max(
				state.walkSpeedStuds,
				ACTIVITY_MARCH_SPEED_MS * STUDS_PER_METER
			) * dt
			local arrived = advanceToward(state, override.pos, marchStep)
			state.isMoving = not arrived
			if arrived then
				state.yaw = override.yaw
			end
			continue
		end

		local escortId = state.activeEscortTargetId
		if escortId ~= nil and not state.isSheltering then
			local child = simById[escortId]
			if child ~= nil then
				local rightVec = Vector3.new(math.cos(child.yaw), 0, -math.sin(child.yaw))
				local escortPos = child.pos + rightVec * ESCORT_OFFSET_STUDS
				local distToChild = (escortPos - state.pos).Magnitude
				if distToChild <= ESCORT_DIRECT_RADIUS_STUDS then
					local arrived = advanceToward(state, escortPos, maxStep)
					state.isMoving = not arrived
					state.currentNode = child.currentNode
					if arrived then
						state.yaw = child.yaw
					end
					continue
				elseif state.targetNode ~= child.currentNode then
					assignTargetNode(state, child.currentNode, false)
				end
			end
		end

		if state.isMoving then
			local wpCount = #state.waypoints
			if state.waypointIndex <= wpCount then
				local wp = state.waypoints[state.waypointIndex]
				local reached = advanceToward(state, wp, maxStep)
				if reached then
					local nid = state.waypointNodes[state.waypointIndex]
					if nid ~= nil then
						state.currentNode = nid
					end
					state.waypointIndex += 1
				end
			end
			if state.waypointIndex > wpCount then
				state.currentNode = state.targetNode
				state.isMoving = false
				table.clear(state.waypoints)
				table.clear(state.waypointNodes)
				state.waypointIndex = 1
			end
		end
	end
end

local function computePoseAngles(
	pose: string,
	isMoving: boolean,
	walkPhase: number,
	posePhase: number,
	showUmbrella: boolean
): (
	number,
	number,
	number,
	number,
	number,
	number,
	number,
	number,
	number
)
	-- Returns: torsoPitch, headPitch, leftArmX, leftArmZ, rightArmX, rightArmZ, leftLegX, rightLegX, bobY
	if isMoving then
		local swing = math.sin(walkPhase) * 0.42
		local walkBob = math.abs(math.sin(walkPhase)) * 0.04
		return 0,
			0,
			-swing,
			-0.08,
			if showUmbrella then 0.45 else swing,
			0.08,
			swing,
			-swing,
			walkBob
	end
	local breath = math.sin(posePhase * 0.55)
	local microHead = math.sin(posePhase * 0.35 + 1.1)
	if pose == "salute" then
		return breath * 0.015,
			microHead * 0.025,
			0.04 + breath * 0.02,
			-0.06,
			2.35 + breath * 0.025,
			-0.35,
			0,
			0,
			breath * 0.022
	elseif pose == "bow" then
		return -0.22 + breath * 0.02,
			-0.30 + microHead * 0.025,
			0.05 + breath * 0.02,
			-0.06,
			0.05 + breath * 0.02,
			0.06,
			0,
			0,
			breath * 0.02
	elseif pose == "pray" then
		return -0.05 + breath * 0.02,
			-0.08 + microHead * 0.03,
			1.05 + breath * 0.035,
			0.22,
			1.05 + breath * 0.035,
			-0.22,
			0,
			0,
			breath * 0.024
	elseif pose == "conduct" then
		local beat = posePhase * 0.9
		local downUp = math.sin(beat * 2.0) * 0.28
		local sway = math.sin(beat) * 0.26
		return math.sin(beat) * 0.045,
			-0.04 + math.sin(beat * 2.0) * 0.05,
			1.25 + downUp,
			-0.22 - sway,
			1.32 + downUp * 1.15,
			0.22 + sway,
			0,
			0,
			math.abs(math.sin(beat)) * 0.03
	elseif pose == "speak" then
		local cadence = posePhase * 0.85
		local gestureR = math.sin(cadence * 1.6) * 0.24 + math.sin(cadence * 0.7) * 0.14
		local gestureL = math.sin(cadence * 1.1 + 1.4) * 0.12
		return math.sin(cadence * 0.5) * 0.03,
			math.sin(cadence * 1.9) * 0.06,
			0.35 + gestureL,
			-0.10 - math.sin(cadence * 0.8) * 0.05,
			0.92 + gestureR,
			0.16 + math.sin(cadence * 1.3) * 0.08,
			0,
			0,
			breath * 0.024
	elseif pose == "exercise" then
		local lift = 1.65 + math.sin(posePhase * 2.2) * 0.85
		local sway = math.sin(posePhase * 1.1) * 0.22
		return 0,
			0,
			lift,
			-0.18 - sway,
			lift,
			0.18 - sway,
			0,
			0,
			math.abs(math.sin(posePhase * 2.2)) * 0.035
	elseif pose == "flag_pull" then
		local pull = math.sin(posePhase * 2.0) * 0.42
		return 0,
			0.16,
			1.55 + pull,
			0.08,
			1.55 - pull,
			-0.08,
			0,
			0,
			math.sin(posePhase * 2.0) * 0.02
	elseif pose == "sweep" then
		local sweep = math.sin(posePhase * 2.4) * 0.38
		return -0.08,
			-0.12,
			0.95 + sweep,
			0.18,
			0.72 - sweep,
			-0.12,
			0,
			0,
			math.abs(math.sin(posePhase * 2.4)) * 0.025
	end
	-- "stand" / idle (subtle breathing & micro head movement)
	return breath * 0.015,
		microHead * 0.03,
		0.06 + breath * 0.03,
		-0.08 - breath * 0.015,
		if showUmbrella then 0.45 + breath * 0.02 else 0.06 - breath * 0.025,
		0.08 + breath * 0.015,
		0,
		0,
		breath * 0.025
end

local function flushRigTransforms(renderDt: number): ()
	local alpha = if renderDt > 0 then (1 - math.exp(-renderDt * 8.0)) else 1
	local idx = 0

	for _, slot in ipairs(rigPool) do
		local npcId = slot.npcId
		if npcId ~= nil then
			local state = simById[npcId]
			if state ~= nil then
				local posDelta = state.pos - state.renderPos
				local posDist = posDelta.Magnitude
				local posChanged = false

				local override = activityOverrides[npcId]
				local snapThreshold = if override ~= nil
					then ACTIVITY_WALK_DIST_STUDS
					else SNAP_TELEPORT_DIST_STUDS

				if posDist > snapThreshold then
					state.renderPos = state.pos
					state.renderYaw = state.yaw
					posChanged = true
				elseif posDist > 0.005 then
					if posDist <= 0.02 and not state.isMoving then
						state.renderPos = state.pos
					else
						state.renderPos = state.renderPos:Lerp(state.pos, alpha)
					end
					posChanged = true
				end

				local yawDiff = ((state.yaw - state.renderYaw + math.pi) % TWO_PI) - math.pi
				local yawChanged = false
				if math.abs(yawDiff) > 0.005 then
					state.renderYaw = lerpAngle(state.renderYaw, state.yaw, alpha)
					yawChanged = true
				end

				local pose = if override ~= nil and override.pose ~= nil
					then override.pose
					else "stand"
				local showUmbrella = isRaining and state.isSheltering
				local isPoseAnimated = (not state.isMoving) and ANIMATED_POSES[pose] == true
				local poseKey = if state.isMoving then "walk" else pose

				if state.isMoving or posDist > 0.12 then
					state.walkPhase += renderDt * 6.5
				end
				if isPoseAnimated then
					state.posePhase += renderDt * 4.0
				end

				local umbrellaChanged = slot.lastShowUmbrella ~= showUmbrella
				if umbrellaChanged then
					local uTrans = if showUmbrella then 0 else 1
					slot.umbrellaHandle.Transparency = uTrans
					slot.umbrellaCanopy.Transparency = uTrans
					slot.model:SetAttribute("IsSheltering", state.isSheltering)
					slot.lastShowUmbrella = showUmbrella
				end

				local shouldMove = slot.dirty
					or posChanged
					or yawChanged
					or state.isMoving
					or isPoseAnimated
					or umbrellaChanged
					or slot.lastPoseKey ~= poseKey

				if not shouldMove then
					continue
				end
				slot.dirty = false
				slot.lastPoseKey = poseKey

				local s = state.scale
				local torsoPitch, headPitch, leftArmX, leftArmZ, rightArmX, rightArmZ, leftLegX, rightLegX, bobY =
					computePoseAngles(
						pose,
						state.isMoving or posDist > 0.12,
						state.walkPhase,
						state.posePhase,
						showUmbrella
					)

				local baseCF = CFrame.new(state.renderPos) * CFrame.Angles(0, state.renderYaw, 0)
				local torsoCF = baseCF
					* CFrame.new(0, (2.44 + bobY) * s, 0)
					* CFrame.Angles(torsoPitch, 0, 0)
				local headCF = torsoCF * CFrame.new(0, 1.24 * s, 0) * CFrame.Angles(headPitch, 0, 0)

				local frontZ = -0.45 * s
				local eyeY = 0.08 * s
				local eyeX = 0.19 * s

				local leftArmCF = torsoCF
					* CFrame.new(-0.85 * s, 0.60 * s, 0)
					* CFrame.Angles(leftArmX, 0, leftArmZ)
					* CFrame.new(0, -0.52 * s, 0)
				local rightArmCF = torsoCF
					* CFrame.new(0.85 * s, 0.60 * s, 0)
					* CFrame.Angles(rightArmX, 0, rightArmZ)
					* CFrame.new(0, -0.52 * s, 0)

				local leftLegCF = baseCF
					* CFrame.new(-0.28 * s, 1.70 * s, 0)
					* CFrame.Angles(leftLegX, 0, 0)
					* CFrame.new(0, -0.74 * s, 0)
				local rightLegCF = baseCF
					* CFrame.new(0.28 * s, 1.70 * s, 0)
					* CFrame.Angles(rightLegX, 0, 0)
					* CFrame.new(0, -0.74 * s, 0)
				local leftShoeCF = leftLegCF * CFrame.new(0, -0.84 * s, -0.08 * s)
				local rightShoeCF = rightLegCF * CFrame.new(0, -0.84 * s, -0.08 * s)

				local handleCF = torsoCF * CFrame.new(0.85 * s, 1.55 * s, -0.35 * s)
				local canopyCF = handleCF * CFrame.new(0, 1.15, 0)

				idx += 1
				moveParts[idx] = slot.torso
				moveCFrames[idx] = torsoCF

				idx += 1
				moveParts[idx] = slot.head
				moveCFrames[idx] = headCF

				idx += 1
				moveParts[idx] = slot.leftArm
				moveCFrames[idx] = leftArmCF

				idx += 1
				moveParts[idx] = slot.rightArm
				moveCFrames[idx] = rightArmCF

				idx += 1
				moveParts[idx] = slot.leftLeg
				moveCFrames[idx] = leftLegCF

				idx += 1
				moveParts[idx] = slot.rightLeg
				moveCFrames[idx] = rightLegCF

				idx += 1
				moveParts[idx] = slot.leftShoe
				moveCFrames[idx] = leftShoeCF

				idx += 1
				moveParts[idx] = slot.rightShoe
				moveCFrames[idx] = rightShoeCF

				idx += 1
				moveParts[idx] = slot.eyeL
				moveCFrames[idx] = headCF * CFrame.new(-eyeX, eyeY, frontZ)

				idx += 1
				moveParts[idx] = slot.eyeR
				moveCFrames[idx] = headCF * CFrame.new(eyeX, eyeY, frontZ)

				idx += 1
				moveParts[idx] = slot.smile
				moveCFrames[idx] = headCF * CFrame.new(0, -0.18 * s, frontZ)

				idx += 1
				moveParts[idx] = slot.hairTop
				moveCFrames[idx] = headCF * CFrame.new(0, 0.32 * s, 0.02 * s)

				idx += 1
				moveParts[idx] = slot.hairBack
				moveCFrames[idx] = headCF * CFrame.new(0, 0.04 * s, 0.32 * s)

				idx += 1
				moveParts[idx] = slot.hijabCap
				moveCFrames[idx] = headCF * CFrame.new(0, 0.12 * s, 0.06 * s)

				idx += 1
				moveParts[idx] = slot.hijabBack
				moveCFrames[idx] = headCF * CFrame.new(0, -0.06 * s, 0.18 * s)

				idx += 1
				moveParts[idx] = slot.hijabDrape
				moveCFrames[idx] = headCF * CFrame.new(0, -0.44 * s, -0.14 * s)

				idx += 1
				moveParts[idx] = slot.peci
				moveCFrames[idx] = headCF * CFrame.new(0, 0.44 * s, -0.02 * s)

				idx += 1
				moveParts[idx] = slot.umbrellaHandle
				moveCFrames[idx] = handleCF

				idx += 1
				moveParts[idx] = slot.umbrellaCanopy
				moveCFrames[idx] = canopyCF
			end
		end
	end

	for trim = #moveParts, idx + 1, -1 do
		moveParts[trim] = nil
		moveCFrames[trim] = nil
	end

	if idx > 0 then
		Workspace:BulkMoveTo(moveParts, moveCFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

local function broadcastNpcLife(): ()
	local remotes = remotesRef
	if type(remotes) ~= "table" then
		return
	end
	local evt = remotes.NpcLifeUpdated
	if typeof(evt) ~= "Instance" or not evt:IsA("RemoteEvent") then
		return
	end
	local now = os.clock()
	if (now - lastBroadcastAt) < NPC_LIFE_BROADCAST_INTERVAL_SEC then
		return
	end
	lastBroadcastAt = now
	evt:FireAllClients({
		npcs = NpcLifeService.getSnapshots(),
		families = NpcLifeService.getFamiliesSummary(),
		activeRigs = activeRigCount,
		totalNpcs = #simStates,
	})
end

function NpcLifeService.setSchoolHour(hour: number): ()
	if not isFiniteNumber(hour) then
		return
	end
	local nextHour = math.clamp(hour, 0, 24)
	if nextHour == currentHour then
		return
	end
	currentHour = nextHour
	if not isRaining then
		refreshAllTargets(false)
	end
	broadcastNpcLife()
end

function NpcLifeService.setWeather(weatherId: Types.WeatherId, raining: boolean): ()
	local nextWeather: Types.WeatherId = if VALID_WEATHER[weatherId] then weatherId else "cerah"
	local nextRaining = raining == true
	local changed = nextWeather ~= currentWeatherId or nextRaining ~= isRaining
	currentWeatherId = nextWeather
	isRaining = nextRaining
	refreshAllTargets(false)
	flushRigTransforms(0)
	if changed then
		broadcastNpcLife()
	end
end

function NpcLifeService.setDramaFocusNpcIds(npcIds: { string }): ()
	table.clear(dramaFocusSet)
	if type(npcIds) == "table" then
		for _, npcId in ipairs(npcIds) do
			if type(npcId) == "string" and #npcId > 0 then
				dramaFocusSet[npcId] = true
			end
		end
	end
	if started then
		updateLodPool(collectPlayerPositions())
		flushRigTransforms(0)
	end
end

function NpcLifeService.setActivityRigCap(cap: number?): ()
	if cap == nil then
		activityRigCapOverride = nil
	elseif isFiniteNumber(cap) then
		activityRigCapOverride = math.clamp(math.floor(cap), DEFAULT_MAX_RIGS, MAX_ACTIVITY_RIGS)
	else
		return
	end
	if started then
		updateLodPool(collectPlayerPositions())
		flushRigTransforms(0)
	end
end

function NpcLifeService.setActivityOverrides(overrides: { [string]: ActivityOverride }?): ()
	local prevIds: { [string]: boolean } = {}
	for npcId in pairs(activityOverrides) do
		prevIds[npcId] = true
	end
	table.clear(activityOverrides)

	if type(overrides) == "table" then
		for npcId, ov in pairs(overrides) do
			if
				type(npcId) == "string"
				and #npcId > 0
				and type(ov) == "table"
				and typeof(ov.pos) == "Vector3"
				and isFiniteNumber(ov.yaw)
			then
				activityOverrides[npcId] = {
					pos = ov.pos,
					yaw = ov.yaw,
					pose = if type(ov.pose) == "string" then ov.pose else "stand",
					label = if type(ov.label) == "string" then ov.label else nil,
					uniform = if type(ov.uniform) == "string"
							and UNIFORM_PALETTES[ov.uniform] ~= nil
						then ov.uniform
						else nil,
				}
				local state = simById[npcId]
				if state ~= nil then
					refreshStateTarget(state, false)
					if state.rigIndex ~= nil then
						local slot = rigPool[state.rigIndex]
						if slot ~= nil and slot.npcId == npcId then
							applyOutfitColors(slot, state)
						end
					end
				end
				prevIds[npcId] = nil
			end
		end
	end

	for removedId in pairs(prevIds) do
		local state = simById[removedId]
		if state ~= nil then
			refreshStateTarget(state, false)
			if state.rigIndex ~= nil then
				local slot = rigPool[state.rigIndex]
				if slot ~= nil and slot.npcId == removedId then
					applyOutfitColors(slot, state)
				end
			end
		end
	end

	if started then
		updateLodPool(collectPlayerPositions())
		flushRigTransforms(0)
	end
end

function NpcLifeService.clearActivityOverrides(): ()
	if next(activityOverrides) == nil then
		return
	end
	table.clear(activityOverrides)
	for _, slot in ipairs(rigPool) do
		local npcId = slot.npcId
		if npcId ~= nil then
			local state = simById[npcId]
			if state ~= nil then
				applyOutfitColors(slot, state)
			end
		end
	end
	refreshAllTargets(false)
	if started then
		updateLodPool(collectPlayerPositions())
		flushRigTransforms(0)
	end
end

function NpcLifeService.getRosterIds(): { string }
	local out: { string } = table.create(#simStates)
	for _, state in ipairs(simStates) do
		table.insert(out, state.def.id)
	end
	table.sort(out)
	return out
end

function NpcLifeService.getNpcDef(npcId: string): NpcLifeDef?
	local state = simById[npcId]
	if state == nil then
		return nil
	end
	return state.def
end

function NpcLifeService.getNpcContext(npcId: string): NpcContext?
	local state = simById[npcId]
	if state == nil then
		return nil
	end
	local fam = familyById[state.def.familyId]
	local escortName: string? = nil
	if state.activeEscortTargetId ~= nil then
		local escort = simById[state.activeEscortTargetId]
		if escort ~= nil then
			escortName = escort.def.name
		end
	end
	return {
		id = state.def.id,
		name = state.def.name,
		familyId = state.def.familyId,
		surname = if fam ~= nil then fam.surname else state.def.familyId,
		relation = state.def.relation,
		role = state.def.role,
		activity = state.activity,
		currentNode = state.currentNode,
		weatherId = currentWeatherId,
		isRaining = isRaining,
		isSheltering = state.isSheltering,
		hour = currentHour,
		escortName = escortName,
		favoriteGiftId = state.def.favoriteGiftId,
		birthdayDay = state.def.birthdayDay,
	}
end

function NpcLifeService.getFamilyMembers(familyId: string): { string }
	local fam = familyById[familyId]
	if fam ~= nil and #fam.memberIds > 0 then
		return table.clone(fam.memberIds)
	end
	local members: { string } = {}
	for _, state in ipairs(simStates) do
		if state.def.familyId == familyId then
			table.insert(members, state.def.id)
		end
	end
	return members
end

function NpcLifeService.getSnapshots(): { Types.NpcRuntimeSnapshot }
	local out: { Types.NpcRuntimeSnapshot } = table.create(#simStates)
	for _, state in ipairs(simStates) do
		table.insert(out, {
			id = state.def.id,
			name = state.def.name,
			familyId = state.def.familyId,
			relation = state.def.relation,
			role = state.def.role,
			activity = state.activity,
			currentNode = state.currentNode,
			targetNode = state.targetNode,
			isSheltering = state.isSheltering,
			isRigActive = state.rigIndex ~= nil,
			escortTargetId = state.activeEscortTargetId,
		})
	end
	return out
end

function NpcLifeService.getFamiliesSummary(): { Types.NpcFamilyDef }
	local out: { Types.NpcFamilyDef } = table.create(#families)
	for _, fam in ipairs(families) do
		table.insert(out, {
			id = fam.id,
			surname = fam.surname,
			homeNode = fam.homeNode,
			memberIds = table.clone(fam.memberIds),
			summary = fam.summary,
		})
	end
	return out
end

function NpcLifeService.isShelteredNode(nodeId: string): boolean
	return SHELTERED_NODES[nodeId] == true
end

function NpcLifeService.getActiveRigCount(): number
	return activeRigCount
end

function NpcLifeService.getTotalNpcCount(): number
	return #simStates
end

function NpcLifeService.stop(): ()
	started = false
	if heartbeatConn ~= nil then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
	if destroyConn ~= nil then
		destroyConn:Disconnect()
		destroyConn = nil
	end
	if unsubscribeSchedule ~= nil then
		local unsub = unsubscribeSchedule
		unsubscribeSchedule = nil
		pcall(unsub)
	end
	if unsubscribeWeather ~= nil then
		local unsub = unsubscribeWeather
		unsubscribeWeather = nil
		pcall(unsub)
	end
	for _, slot in ipairs(rigPool) do
		unbindRig(slot)
		slot.model:Destroy()
	end
	table.clear(rigPool)
	if npcFolder ~= nil then
		npcFolder:Destroy()
		npcFolder = nil
	end
	table.clear(simStates)
	table.clear(simById)
	table.clear(dramaFocusSet)
	table.clear(activityOverrides)
	activityRigCapOverride = nil
	table.clear(families)
	table.clear(familyById)
	table.clear(moveParts)
	table.clear(moveCFrames)
	waypointGraph = nil
	remotesRef = nil
	lastBroadcastAt = -math.huge
	activeRigCount = 0
	simAccumulator = 0
	renderAccumulator = 0
end

function NpcLifeService.start(deps: any?): Folder
	if started and npcFolder ~= nil and npcFolder.Parent ~= nil then
		return npcFolder
	end
	NpcLifeService.stop()
	started = true

	local opts: NpcLifeDeps = if type(deps) == "table" then deps else {}
	remotesRef = opts.remotes
	local folderParent: Instance = if typeof(opts.parent) == "Instance"
		then opts.parent
		else Workspace

	local existing = folderParent:FindFirstChild(FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = folderParent
	npcFolder = folder

	destroyConn = folder.Destroying:Connect(function()
		if npcFolder == folder then
			NpcLifeService.stop()
		end
	end)

	waypointGraph = if type(opts.waypointGraph) == "table"
		then opts.waypointGraph
		else safeRequireSibling("VillageWaypointGraph") :: WaypointGraphLike?

	local loadedFamilies, loadedNpcs = loadNpcData()
	families = loadedFamilies
	for _, fam in ipairs(families) do
		familyById[fam.id] = fam
	end

	for _, def in ipairs(loadedNpcs) do
		local slot = getActiveSlot(def, currentHour)
		local startNode = slot.nodeId
		local idleOffset = computeIdleOffsetStuds(def.id)
		local startPos = getNodePosStuds(startNode) + idleOffset
		local isFemale, hasHijab, hasPeci, hairColor, hijabColor = inferAppearance(def)
		local state: SimState = {
			def = def,
			pos = startPos,
			yaw = 0,
			renderPos = startPos,
			renderYaw = 0,
			boundAtClock = 0,
			idleOffset = idleOffset,
			currentNode = startNode,
			targetNode = startNode,
			activity = slot.activity,
			activeEscortTargetId = slot.escortTargetId,
			isSheltering = false,
			isMoving = false,
			waypoints = {},
			waypointNodes = {},
			waypointIndex = 1,
			walkPhase = 0,
			posePhase = (computeStableHash(def.id) % 628) / 100,
			walkSpeedStuds = def.walkSpeed * STUDS_PER_METER,
			rigIndex = nil,
			shirtColor = parseHexColor(def.shirtColor, DEFAULT_SHIRT),
			pantsColor = parseHexColor(def.pantsColor, DEFAULT_PANTS),
			skinColor = parseHexColor(def.skinColor, DEFAULT_SKIN),
			isFemale = isFemale,
			hasHijab = hasHijab,
			hasPeci = hasPeci,
			hairColor = hairColor,
			hijabColor = hijabColor,
			scale = if def.isChild then 0.80 else 1.0,
		}
		table.insert(simStates, state)
		simById[def.id] = state
	end

	local scheduleService = if type(opts.scheduleService) == "table"
		then opts.scheduleService
		else safeRequireSibling("SchoolScheduleService")
	if scheduleService ~= nil and type(scheduleService.getState) == "function" then
		local ok, schedState = pcall(scheduleService.getState)
		if ok and type(schedState) == "table" and isFiniteNumber(schedState.clockHour) then
			currentHour = math.clamp(schedState.clockHour, 0, 24)
		end
	end
	if scheduleService ~= nil and type(scheduleService.onSlotChanged) == "function" then
		local ok, unsub = pcall(scheduleService.onSlotChanged, function(schedState: any)
			if type(schedState) == "table" and isFiniteNumber(schedState.clockHour) then
				NpcLifeService.setSchoolHour(schedState.clockHour)
			end
		end)
		if ok and type(unsub) == "function" then
			unsubscribeSchedule = unsub
		end
	end

	local weatherService = if type(opts.weatherService) == "table"
		then opts.weatherService
		else safeRequireSibling("WeatherService")
	if weatherService ~= nil and type(weatherService.getState) == "function" then
		local ok, wState = pcall(weatherService.getState)
		if ok and type(wState) == "table" and type(wState.id) == "string" then
			currentWeatherId = if VALID_WEATHER[wState.id]
				then wState.id :: Types.WeatherId
				else "cerah"
			isRaining = wState.isRaining == true
		end
	end
	if weatherService ~= nil and type(weatherService.onWeatherChanged) == "function" then
		local ok, unsub = pcall(weatherService.onWeatherChanged, function(wState: any)
			if type(wState) == "table" and type(wState.id) == "string" then
				NpcLifeService.setWeather(wState.id :: Types.WeatherId, wState.isRaining == true)
			end
		end)
		if ok and type(unsub) == "function" then
			unsubscribeWeather = unsub
		end
	end

	refreshAllTargets(true)
	updateLodPool(collectPlayerPositions())
	flushRigTransforms(0)

	local tickSec = getSimTickSec()
	local renderIntervalSec = getRenderIntervalSec()
	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		local clampedDt = math.min(dt, 0.25)
		simAccumulator += clampedDt
		renderAccumulator += clampedDt

		local didSim = false
		if simAccumulator >= tickSec then
			local stepDt = simAccumulator
			simAccumulator = 0
			stepSimulation(stepDt)
			updateLodPool(collectPlayerPositions())
			didSim = true
		end

		if renderAccumulator >= renderIntervalSec or didSim then
			local renderDt = renderAccumulator
			renderAccumulator = 0
			flushRigTransforms(renderDt)
		end
	end)

	return folder
end

return NpcLifeService
