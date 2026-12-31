--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

export type Deps = {
	remotes: any?,
	mapRoot: Instance?,
	propParent: Instance?,
	dataPersistence: any?,
	dataPersistenceService: any?,
	npcLife: any?,
	npcLifeService: any?,
	npcMemory: any?,
	npcMemoryService: any?,
	economy: any?,
	economyService: any?,
	progression: any?,
	progressionService: any?,
	quest: any?,
	questService: any?,
	club: any?,
	clubService: any?,
	report: any?,
	reportService: any?,
	waypointGraph: any?,
	autoStart: boolean?,
}

export type DramaSummary = {
	active: boolean,
	scenarioId: string,
	title: string,
	nodeId: string,
	progress: number,
	goal: number,
	participants: number,
}

type PropTemplate = {
	label: string,
	actionText: string,
	size: Vector3,
	color: Color3,
	offset: Vector3,
}

type ScenarioDef = {
	id: string,
	title: string,
	description: string,
	nodeId: string,
	leadNpcId: string,
	focusNpcIds: { string },
	props: { PropTemplate },
}

type PropRecord = {
	id: string,
	part: BasePart,
	prompt: ProximityPrompt,
	conn: RBXScriptConnection,
}

type CompletionSnapshot = {
	eventId: string,
	scenarioId: string,
	leadNpcId: string,
	rewardCoins: number,
	rewardStars: number,
	rewardXp: number,
	rewardClubPoints: number,
	rewardAffinity: number,
}

local RANDOM_CFG = Config.RANDOM_EVENT_CONFIG
local MAX_PROPS = math.min(6, math.max(1, math.floor(RANDOM_CFG.maxProps)))
local DEFAULT_DURATION_SEC = math.max(30, math.floor(RANDOM_CFG.durationSec))
local DEFAULT_COOLDOWN_SEC = math.max(10, math.floor(RANDOM_CFG.cooldownSec))
local DEFAULT_GOAL_ACTIONS = math.max(1, math.floor(RANDOM_CFG.goalActions))
local DEFAULT_REWARD_COINS = math.max(0, math.floor(RANDOM_CFG.rewardCoins))
local DEFAULT_REWARD_STARS = math.max(0, math.floor(RANDOM_CFG.rewardStars))
local DEFAULT_REWARD_XP = math.max(0, math.floor(RANDOM_CFG.rewardXp))
local DEFAULT_REWARD_CLUB_POINTS = math.max(0, math.floor(RANDOM_CFG.rewardClubPoints))
local DEFAULT_REWARD_AFFINITY = math.max(0, math.floor(RANDOM_CFG.rewardAffinity))

local ACTION_COOLDOWN_SEC = 1.0
local HEARTBEAT_INTERVAL_SEC = 1.0
local PROMPT_MAX_DISTANCE_STUDS = 12
local PROXIMITY_MAX_STUDS = 18
local MODAL_PROXIMITY_MAX_STUDS = 14 * Config.STUDS_PER_METER
local TAG_INTERACTIVE = "CimponInteractive"
local PROPS_FOLDER_NAME = "VillageDramaProps"

local BADGE_ID = "pahlawan_dusun"
local BADGE_EVENTS_TARGET = 2
local BADGE_HELPED_TARGET = 5
local TITLE_ID = "penjaga_dusun_pro"
local TITLE_EVENTS_TARGET = 3

local function makeProp(
	label: string,
	actionText: string,
	size: Vector3,
	color: Color3,
	x: number,
	y: number,
	z: number
): PropTemplate
	return {
		label = label,
		actionText = actionText,
		size = size,
		color = color,
		offset = Vector3.new(x, y, z),
	}
end

-- All 6 scenarios are placed strictly outside Toko Mbak Sati WIP (x=64..82.8, z=67.4..95.5).
local SCENARIOS: { ScenarioDef } = {
	{
		id = "kucing_hilang",
		title = "Kucing Hilang di Taman",
		description = "Kucing kesayangan Rere bersembunyi di sekitar ayunan taman bermain.",
		nodeId = "taman_ayunan",
		leadNpcId = "rere_k3",
		focusNpcIds = { "pelatih_voli", "mbak_lilis", "rere_k3" },
		props = {
			makeProp(
				"Semak Taman",
				"Cari Kucing",
				Vector3.new(2.6, 1.8, 2.6),
				Color3.fromRGB(78, 134, 68),
				-6,
				0.9,
				-4
			),
			makeProp(
				"Keranjang Bekal",
				"Periksa Keranjang",
				Vector3.new(1.8, 1.4, 1.4),
				Color3.fromRGB(168, 122, 68),
				5,
				0.7,
				-5
			),
			makeProp(
				"Kotak Mainan",
				"Cek Kotak",
				Vector3.new(2.0, 1.5, 2.0),
				Color3.fromRGB(204, 152, 74),
				7,
				0.75,
				4
			),
			makeProp(
				"Bangku Kayu",
				"Intip Bawah Bangku",
				Vector3.new(3.2, 1.2, 1.4),
				Color3.fromRGB(122, 84, 52),
				-5,
				0.6,
				6
			),
			makeProp(
				"Mangkuk Susu",
				"Panggil Kucing",
				Vector3.new(1.2, 0.7, 1.2),
				Color3.fromRGB(238, 236, 228),
				1,
				0.35,
				-7
			),
			makeProp(
				"Jejak Kaki Kecil",
				"Ikuti Jejak",
				Vector3.new(1.6, 0.3, 1.6),
				Color3.fromRGB(192, 174, 142),
				0,
				0.15,
				7
			),
		},
	},
	{
		id = "gerobak_mogok",
		title = "Gerobak Mogok di Pertigaan",
		description = "Gerobak sayur Pak Joko miring di pertigaan Jl. Samas. Ayo bantu dorong!",
		nodeId = "j2_pertigaan",
		leadNpcId = "pak_joko",
		focusNpcIds = { "pak_joko", "pak_eko", "petani_senior" },
		props = {
			makeProp(
				"Gerobak Sayur",
				"Bantu Dorong",
				Vector3.new(4.2, 2.4, 2.6),
				Color3.fromRGB(132, 92, 54),
				0,
				1.2,
				-3
			),
			makeProp(
				"Karung Beras",
				"Angkat Karung",
				Vector3.new(2.0, 1.5, 1.6),
				Color3.fromRGB(218, 206, 178),
				-6,
				0.75,
				2
			),
			makeProp(
				"Keranjang Tomat",
				"Rapikan Keranjang",
				Vector3.new(1.8, 1.2, 1.8),
				Color3.fromRGB(204, 68, 52),
				6,
				0.6,
				2
			),
			makeProp(
				"Roda Cadangan",
				"Pasang Roda",
				Vector3.new(1.8, 1.8, 0.6),
				Color3.fromRGB(64, 64, 68),
				4,
				0.9,
				-6
			),
			makeProp(
				"Ganjal Kayu",
				"Tahan Roda",
				Vector3.new(1.6, 0.8, 1.2),
				Color3.fromRGB(156, 114, 66),
				-5,
				0.4,
				-5
			),
			makeProp(
				"Ikat Sayuran",
				"Kumpulkan Sayur",
				Vector3.new(1.8, 1.0, 1.4),
				Color3.fromRGB(82, 146, 70),
				0,
				0.5,
				6
			),
		},
	},
	{
		id = "pohon_tumbang_kecil",
		title = "Dahan Patah di Kebun",
		description = "Dahan kecil jatuh menghalangi jalur kebun sekolah. Yuk bersihkan bersama!",
		nodeId = "kebun_sekolah",
		leadNpcId = "penjaga_sekolah",
		focusNpcIds = { "penjaga_sekolah", "bu_marni", "pembina_pramuka" },
		props = {
			makeProp(
				"Dahan Utama",
				"Singkirkan Dahan",
				Vector3.new(4.8, 1.0, 1.2),
				Color3.fromRGB(108, 76, 48),
				0,
				0.5,
				-4
			),
			makeProp(
				"Ranting Daun",
				"Ikat Ranting",
				Vector3.new(2.4, 0.9, 1.8),
				Color3.fromRGB(86, 132, 64),
				-6,
				0.45,
				2
			),
			makeProp(
				"Tumpukan Daun",
				"Sapu Daun",
				Vector3.new(2.6, 0.6, 2.6),
				Color3.fromRGB(142, 134, 64),
				6,
				0.3,
				1
			),
			makeProp(
				"Pot Tanaman",
				"Tegakkan Pot",
				Vector3.new(1.5, 1.5, 1.5),
				Color3.fromRGB(168, 96, 62),
				-4,
				0.75,
				-6
			),
			makeProp(
				"Tali Rafia",
				"Ikat Dahan",
				Vector3.new(1.4, 0.7, 1.4),
				Color3.fromRGB(224, 178, 52),
				5,
				0.35,
				-5
			),
			makeProp(
				"Kayu Potongan",
				"Pindahkan Kayu",
				Vector3.new(2.2, 0.9, 1.2),
				Color3.fromRGB(122, 86, 54),
				1,
				0.45,
				6
			),
		},
	},
	{
		id = "lomba_layangan",
		title = "Lomba Layangan Sawah",
		description = "Angin timur bertiup kencang di jalan masuk sawah. Bantu siapkan layangan!",
		nodeId = "sawah_jalan_masuk",
		leadNpcId = "sinta_k4",
		focusNpcIds = { "sinta_k4", "dika_k2", "nando_k6" },
		props = {
			makeProp(
				"Layangan Merah",
				"Bantu Terbangkan",
				Vector3.new(2.4, 0.3, 2.4),
				Color3.fromRGB(214, 62, 58),
				-5,
				1.2,
				-4
			),
			makeProp(
				"Gulungan Benang",
				"Tarik Benang",
				Vector3.new(1.2, 1.4, 1.2),
				Color3.fromRGB(242, 238, 224),
				5,
				0.7,
				-3
			),
			makeProp(
				"Kerangka Bambu",
				"Rakit Rangka",
				Vector3.new(2.8, 0.4, 1.0),
				Color3.fromRGB(188, 162, 92),
				-6,
				0.5,
				5
			),
			makeProp(
				"Bendera Arah Angin",
				"Cek Angin",
				Vector3.new(0.6, 3.4, 0.6),
				Color3.fromRGB(48, 136, 204),
				6,
				1.7,
				4
			),
			makeProp(
				"Pita Ekor",
				"Pasang Ekor",
				Vector3.new(1.8, 0.3, 1.2),
				Color3.fromRGB(244, 198, 52),
				0,
				0.3,
				-7
			),
			makeProp(
				"Meja Skor Mini",
				"Catat Nilai",
				Vector3.new(2.6, 1.6, 1.6),
				Color3.fromRGB(142, 102, 62),
				0,
				0.8,
				6
			),
		},
	},
	{
		id = "arisan_balai",
		title = "Arisan di Balai Dusun",
		description = "Warga menyiapkan kursi, meja, dan kudapan arisan di Balai Dusun Cimpon.",
		nodeId = "balai_dusun_depan",
		leadNpcId = "kades_gunawan",
		focusNpcIds = { "kades_gunawan", "bu_wulan", "wartawan_raka", "mbak_dewi" },
		props = {
			makeProp(
				"Meja Arisan",
				"Rapikan Meja",
				Vector3.new(3.8, 1.8, 2.0),
				Color3.fromRGB(136, 94, 54),
				0,
				0.9,
				-4
			),
			makeProp(
				"Tumpukan Kursi",
				"Tata Kursi",
				Vector3.new(1.8, 2.0, 1.8),
				Color3.fromRGB(154, 114, 72),
				-6,
				1.0,
				-2
			),
			makeProp(
				"Nampan Jajanan",
				"Sajikan Jajanan",
				Vector3.new(1.8, 0.8, 1.4),
				Color3.fromRGB(224, 186, 98),
				6,
				0.8,
				-2
			),
			makeProp(
				"Kotak Kocokan",
				"Siapkan Kocokan",
				Vector3.new(1.4, 1.4, 1.4),
				Color3.fromRGB(36, 134, 128),
				-5,
				0.7,
				5
			),
			makeProp(
				"Tikar Anyaman",
				"Bentangkan Tikar",
				Vector3.new(3.4, 0.25, 2.4),
				Color3.fromRGB(196, 168, 108),
				5,
				0.15,
				5
			),
			makeProp(
				"Termos Teh Hangat",
				"Isi Gelas Teh",
				Vector3.new(1.2, 1.8, 1.2),
				Color3.fromRGB(198, 66, 56),
				0,
				0.9,
				6
			),
		},
	},
	{
		id = "hujan_dadakan",
		title = "Hujan Dadakan di Gerbang",
		description = "Gerimis turun tiba-tiba! Bantu bagikan payung dan "
			.. "amankan barang di gerbang SD.",
		nodeId = "sd_gate_road",
		leadNpcId = "penjaga_koperasi",
		focusNpcIds = { "penjaga_koperasi", "gilang_k5", "tio_k1" },
		props = {
			makeProp(
				"Rak Payung",
				"Bagikan Payung",
				Vector3.new(1.8, 2.2, 1.8),
				Color3.fromRGB(48, 128, 178),
				-5,
				1.1,
				-4
			),
			makeProp(
				"Kardus Buku",
				"Amankan Buku",
				Vector3.new(2.2, 1.5, 1.8),
				Color3.fromRGB(178, 138, 86),
				5,
				0.75,
				-3
			),
			makeProp(
				"Terpal Pelindung",
				"Bentang Terpal",
				Vector3.new(3.2, 0.4, 2.2),
				Color3.fromRGB(36, 98, 164),
				-4,
				0.3,
				5
			),
			makeProp(
				"Genangan Jalan",
				"Bersihkan Saluran",
				Vector3.new(2.8, 0.2, 2.0),
				Color3.fromRGB(92, 152, 198),
				4,
				0.12,
				5
			),
			makeProp(
				"Jas Hujan Siswa",
				"Rapikan Jas Hujan",
				Vector3.new(1.6, 1.4, 1.2),
				Color3.fromRGB(238, 196, 52),
				0,
				0.7,
				-6
			),
			makeProp(
				"Tanda Hati-Hati",
				"Pasang Rambu",
				Vector3.new(1.2, 2.2, 1.2),
				Color3.fromRGB(224, 136, 36),
				0,
				1.1,
				6
			),
		},
	},
}

local SCENARIO_BY_ID: { [string]: ScenarioDef } = {}
for _, scenario in ipairs(SCENARIOS) do
	SCENARIO_BY_ID[scenario.id] = scenario
end

local VillageDramaService = {}

local started = false
local autoStartEnabled = true
local depsRef: Deps = {}
local serviceCache: { [string]: any } = {}

local propsFolder: Folder? = nil
local heartbeatConn: RBXScriptConnection? = nil
local removingConn: RBXScriptConnection? = nil
local heartbeatAccum = 0

local eventActive = false
local eventSeq = 0
local currentEventId = ""
local currentScenario: ScenarioDef? = nil
local currentProgress = 0
local currentGoal = DEFAULT_GOAL_ACTIONS
local eventEndsAt = 0
local nextStartAt = 0
local rotateIndex = 0

local propsById: { [string]: PropRecord } = {}
local playerContributions: { [number]: number } = {}
local rewardClaimedByUser: { [number]: boolean } = {}
local inFlightUsers: { [number]: boolean } = {}
local lastActionAt: { [number]: number } = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function isValidPlayer(player: any): boolean
	return typeof(player) == "Instance"
		and player:IsA("Player")
		and isFiniteNumber(player.UserId)
		and player.UserId > 0
end

local function resolveService(name: string, overrideA: any?, overrideB: any?): any?
	if type(overrideA) == "table" then
		return overrideA
	end
	if type(overrideB) == "table" then
		return overrideB
	end
	local cached = serviceCache[name]
	if cached ~= nil then
		return if cached == false then nil else cached
	end
	local parent = script.Parent
	if parent == nil then
		return nil
	end
	local mod = parent:FindFirstChild(name)
	if mod == nil or not mod:IsA("ModuleScript") then
		return nil
	end
	local ok, loaded = pcall(require, mod)
	if ok and type(loaded) == "table" then
		serviceCache[name] = loaded
		return loaded
	end
	serviceCache[name] = false
	return nil
end

local function getDataPersistence(): any?
	return resolveService(
		"DataPersistenceService",
		depsRef.dataPersistenceService,
		depsRef.dataPersistence
	)
end

local function getNpcLife(): any?
	return resolveService("NpcLifeService", depsRef.npcLifeService, depsRef.npcLife)
end

local function getNpcMemory(): any?
	return resolveService("NpcMemoryService", depsRef.npcMemoryService, depsRef.npcMemory)
end

local function getEconomy(): any?
	return resolveService("EconomyService", depsRef.economyService, depsRef.economy)
end

local function getProgression(): any?
	return resolveService(
		"ProgressionService",
		depsRef.progressionService,
		depsRef.progression
	)
end

local function getQuest(): any?
	return resolveService("QuestService", depsRef.questService, depsRef.quest)
end

local function getClub(): any?
	return resolveService("ClubService", depsRef.clubService, depsRef.club)
end

local function getReport(): any?
	return resolveService("ReportService", depsRef.reportService, depsRef.report)
end

local function getWaypointGraph(): any?
	return resolveService("VillageWaypointGraph", depsRef.waypointGraph, nil)
end

local function getUpdatedRemote(): RemoteEvent?
	local remotes = depsRef.remotes
	if type(remotes) == "table" then
		local evt = remotes.VillageDramaUpdated
		if typeof(evt) == "Instance" and evt:IsA("RemoteEvent") then
			return evt
		end
	end
	local folder = ReplicatedStorage:FindFirstChild(Remotes.FOLDER_NAME)
	if folder == nil then
		return nil
	end
	local inst = folder:FindFirstChild(Remotes.NAMES.VillageDramaUpdated)
	if inst ~= nil and inst:IsA("RemoteEvent") then
		return inst
	end
	return nil
end

local function countParticipants(): number
	local count = 0
	for _, contrib in pairs(playerContributions) do
		if contrib >= 1 then
			count += 1
		end
	end
	return count
end

function VillageDramaService.getState(userId: number?): Types.VillageDramaEvent
	local contributed = 0
	if userId ~= nil and isFiniteNumber(userId) then
		contributed = playerContributions[math.floor(userId)] or 0
	end
	local scenario = currentScenario
	return {
		active = eventActive,
		scenarioId = if scenario ~= nil then scenario.id else "",
		title = if scenario ~= nil then scenario.title else "",
		description = if scenario ~= nil then scenario.description else "",
		nodeId = if scenario ~= nil then scenario.nodeId else "",
		progress = currentProgress,
		goal = currentGoal,
		participants = countParticipants(),
		playerContributed = contributed,
		endsAt = eventEndsAt,
	}
end

function VillageDramaService.getSummary(): DramaSummary
	local scenario = currentScenario
	return {
		active = eventActive,
		scenarioId = if scenario ~= nil then scenario.id else "",
		title = if scenario ~= nil then scenario.title else "",
		nodeId = if scenario ~= nil then scenario.nodeId else "",
		progress = currentProgress,
		goal = currentGoal,
		participants = countParticipants(),
	}
end

local function broadcastState(): ()
	local evt = getUpdatedRemote()
	if evt == nil then
		return
	end
	local snapshot = VillageDramaService.getState(nil)
	local ok, err = pcall(evt.FireAllClients, evt, snapshot)
	if not ok then
		warn(string.format("[VillageDramaService] FireAllClients gagal: %s", tostring(err)))
	end
end

local function setNpcFocus(npcIds: { string }): ()
	local npcLife = getNpcLife()
	if npcLife ~= nil and type(npcLife.setDramaFocusNpcIds) == "function" then
		local copy = table.clone(npcIds)
		local ok, err = pcall(npcLife.setDramaFocusNpcIds, copy)
		if not ok then
			warn(
				string.format(
					"[VillageDramaService] setDramaFocusNpcIds gagal: %s",
					tostring(err)
				)
			)
		end
	end
end

local function destroyAllProps(): ()
	for id, record in pairs(propsById) do
		propsById[id] = nil
		record.conn:Disconnect()
		if record.part.Parent ~= nil then
			record.part:Destroy()
		end
	end
	if propsFolder ~= nil then
		propsFolder:Destroy()
		propsFolder = nil
	end
end

local function ensurePropsFolder(): Folder
	if propsFolder ~= nil and propsFolder.Parent ~= nil then
		return propsFolder
	end
	local folder = Instance.new("Folder")
	folder.Name = PROPS_FOLDER_NAME
	folder.Parent = depsRef.propParent or Workspace
	propsFolder = folder
	return folder
end

local function getNodeWorldPosition(nodeId: string): Vector3?
	local graph = getWaypointGraph()
	if graph == nil then
		return nil
	end
	if type(graph.getPosition) == "function" then
		local ok, pos = pcall(graph.getPosition, nodeId)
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
	return nil
end

local function spawnScenarioProps(scenario: ScenarioDef): ()
	destroyAllProps()
	local basePos = getNodeWorldPosition(scenario.nodeId)
	if basePos == nil then
		warn(string.format("[VillageDramaService] Node tidak ditemukan: %s", scenario.nodeId))
		return
	end
	local folder = ensurePropsFolder()
	local count = math.min(MAX_PROPS, #scenario.props)
	for i = 1, count do
		local tpl = scenario.props[i]
		local propId = string.format("vd_%d_%d", eventSeq, i)

		local part = Instance.new("Part")
		part.Name = propId
		part.Size = tpl.size
		part.Position = basePos + tpl.offset
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.CastShadow = false
		part.Material = Enum.Material.SmoothPlastic
		part.Color = tpl.color
		part:SetAttribute("InteractiveKind", "village_drama")
		part:SetAttribute("DramaScenarioId", scenario.id)
		part:SetAttribute("PropId", propId)
		part:SetAttribute("NodeId", scenario.nodeId)
		CollectionService:AddTag(part, TAG_INTERACTIVE)

		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = tpl.actionText
		prompt.ObjectText = tpl.label
		prompt.MaxActivationDistance = PROMPT_MAX_DISTANCE_STUDS
		prompt.HoldDuration = 0.2
		prompt.RequiresLineOfSight = false
		CollectionService:AddTag(prompt, TAG_INTERACTIVE)
		prompt.Parent = part

		local conn = prompt.Triggered:Connect(function(triggerPlayer: Player)
			VillageDramaService.joinDrama(triggerPlayer, propId)
		end)

		part.Parent = folder
		propsById[propId] = {
			id = propId,
			part = part,
			prompt = prompt,
			conn = conn,
		}
	end
end

local function ensureDramaStats(profile: Types.ProfileV5): {
	helpedCount: number,
	eventsCompleted: number,
}
	if type(profile.dramaParticipation) ~= "table" then
		profile.dramaParticipation = {
			helpedCount = 0,
			eventsCompleted = 0,
		}
	end
	local stats = profile.dramaParticipation
	if not isFiniteNumber(stats.helpedCount) or stats.helpedCount < 0 then
		stats.helpedCount = 0
	end
	if not isFiniteNumber(stats.eventsCompleted) or stats.eventsCompleted < 0 then
		stats.eventsCompleted = 0
	end
	return stats
end

local function recordHelpInProfile(userId: number): (boolean, number, number)
	local dp = getDataPersistence()
	if dp == nil or type(dp.updateProfileV5) ~= "function" then
		warn(
			string.format(
				"[VillageDramaService] DataPersistence tidak tersedia userId=%d",
				userId
			)
		)
		return false, 0, 0
	end
	local helpedAfter = 0
	local completedAfter = 0
	local callOk, savedOk = pcall(
		dp.updateProfileV5,
		userId,
		function(profile: Types.ProfileV5): Types.ProfileV5
			helpedAfter = 0
			completedAfter = 0
			local stats = ensureDramaStats(profile)
			stats.helpedCount = math.floor(stats.helpedCount) + 1
			helpedAfter = stats.helpedCount
			completedAfter = math.floor(stats.eventsCompleted)
			return profile
		end
	)
	if not callOk or savedOk ~= true then
		warn(string.format("[VillageDramaService] Gagal catat bantuan userId=%d", userId))
		return false, 0, 0
	end
	return true, helpedAfter, completedAfter
end

local function awardParticipant(userId: number, snap: CompletionSnapshot): ()
	if rewardClaimedByUser[userId] then
		return
	end

	local dp = getDataPersistence()
	if dp == nil or type(dp.updateProfileV5) ~= "function" then
		warn(string.format("[VillageDramaService] Gagal simpan selesai userId=%d", userId))
		return
	end

	local helpedAfter = 0
	local completedAfter = 0
	local callOk, savedOk = pcall(
		dp.updateProfileV5,
		userId,
		function(profile: Types.ProfileV5): Types.ProfileV5
			helpedAfter = 0
			completedAfter = 0
			local stats = ensureDramaStats(profile)
			stats.eventsCompleted = math.floor(stats.eventsCompleted) + 1
			helpedAfter = math.floor(stats.helpedCount)
			completedAfter = stats.eventsCompleted
			return profile
		end
	)
	if not callOk or savedOk ~= true then
		warn(string.format("[VillageDramaService] Gagal simpan selesai userId=%d", userId))
		return
	end
	rewardClaimedByUser[userId] = true

	local activityKey = "drama_" .. snap.eventId
	local economy = getEconomy()
	if
		economy ~= nil
		and type(economy.awardActivity) == "function"
		and (snap.rewardCoins > 0 or snap.rewardStars > 0)
	then
		pcall(
			economy.awardActivity,
			userId,
			activityKey,
			snap.rewardCoins,
			snap.rewardStars,
			0
		)
	end

	local progression = getProgression()
	if progression ~= nil and type(progression.addXp) == "function" and snap.rewardXp > 0 then
		pcall(progression.addXp, userId, snap.rewardXp, activityKey)
	end

	local club = getClub()
	if club ~= nil and type(club.addPoints) == "function" and snap.rewardClubPoints > 0 then
		pcall(club.addPoints, userId, snap.rewardClubPoints, activityKey)
	end

	local npcMemory = getNpcMemory()
	if
		npcMemory ~= nil
		and type(npcMemory.addAffinityBonus) == "function"
		and snap.rewardAffinity > 0
	then
		pcall(npcMemory.addAffinityBonus, userId, snap.leadNpcId, snap.rewardAffinity)
	end

	if completedAfter >= BADGE_EVENTS_TARGET or helpedAfter >= BADGE_HELPED_TARGET then
		local report = getReport()
		if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
			pcall(report.recordSchoolActivityBadge, userId, BADGE_ID)
		end
	end

	if completedAfter >= TITLE_EVENTS_TARGET then
		if progression ~= nil and type(progression.unlockTitle) == "function" then
			pcall(progression.unlockTitle, userId, TITLE_ID)
		end
	end
end

local function finishEvent(goalReached: boolean, triggerUserId: number?): ()
	if not eventActive then
		return
	end
	local scenario = currentScenario
	local finishedEventId = currentEventId
	local participantIds: { number } = {}
	for uid, count in pairs(playerContributions) do
		if count >= 1 then
			table.insert(participantIds, uid)
		end
	end

	eventActive = false
	eventEndsAt = 0
	nextStartAt = os.time() + DEFAULT_COOLDOWN_SEC

	destroyAllProps()
	setNpcFocus({})
	broadcastState()

	if not goalReached or scenario == nil then
		return
	end

	local snap: CompletionSnapshot = {
		eventId = finishedEventId,
		scenarioId = scenario.id,
		leadNpcId = scenario.leadNpcId,
		rewardCoins = DEFAULT_REWARD_COINS,
		rewardStars = DEFAULT_REWARD_STARS,
		rewardXp = DEFAULT_REWARD_XP,
		rewardClubPoints = DEFAULT_REWARD_CLUB_POINTS,
		rewardAffinity = DEFAULT_REWARD_AFFINITY,
	}

	local triggerAwarded = false
	for _, uid in ipairs(participantIds) do
		if triggerUserId ~= nil and uid == triggerUserId then
			triggerAwarded = true
			awardParticipant(uid, snap)
		else
			task.spawn(awardParticipant, uid, snap)
		end
	end
	if triggerUserId ~= nil and not triggerAwarded then
		awardParticipant(triggerUserId, snap)
	end
end

local function getPlayerRootPosition(player: Player): Vector3?
	local character = player.Character
	if character == nil then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return nil
	end
	return root.Position
end

local function pickNextScenario(): ScenarioDef
	local configured = RANDOM_CFG.scenarios
	local count = if type(configured) == "table" and #configured > 0
		then #configured
		else #SCENARIOS
	for _ = 1, count do
		rotateIndex = (rotateIndex % count) + 1
		local candidateId = if type(configured) == "table" and #configured > 0
			then configured[rotateIndex]
			else SCENARIOS[rotateIndex].id
		local scenario = SCENARIO_BY_ID[candidateId]
		if scenario ~= nil then
			return scenario
		end
	end
	rotateIndex = (rotateIndex % #SCENARIOS) + 1
	return SCENARIOS[rotateIndex]
end

function VillageDramaService.startScenario(scenarioId: string?): boolean
	if eventActive then
		return false
	end

	local scenario: ScenarioDef? = nil
	if scenarioId ~= nil and scenarioId ~= "" then
		scenario = SCENARIO_BY_ID[scenarioId]
		if scenario == nil then
			return false
		end
	else
		scenario = pickNextScenario()
	end

	eventSeq += 1
	currentEventId = string.format("vd_%d_%d", os.time(), eventSeq)
	currentScenario = scenario
	currentProgress = 0
	currentGoal = DEFAULT_GOAL_ACTIONS
	eventActive = true
	eventEndsAt = os.time() + DEFAULT_DURATION_SEC
	nextStartAt = eventEndsAt + DEFAULT_COOLDOWN_SEC

	table.clear(playerContributions)
	table.clear(rewardClaimedByUser)
	spawnScenarioProps(scenario)
	setNpcFocus(scenario.focusNpcIds)
	broadcastState()
	return true
end

function VillageDramaService.onWeatherChanged(weatherId: string): ()
	if eventActive or os.time() < nextStartAt then
		return
	end
	if weatherId == "hujan_ringan" or weatherId == "gerimis" then
		VillageDramaService.startScenario("hujan_dadakan")
	end
end

function VillageDramaService.joinDrama(player: Player, propId: string?): (boolean, any)
	if not isValidPlayer(player) then
		return false,
			{
				ok = false,
				reason = "invalid_player",
				message = "Pemain tidak valid.",
			}
	end

	local userId = player.UserId
	if not eventActive or currentScenario == nil then
		return false,
			{
				ok = false,
				reason = "inactive",
				event = VillageDramaService.getState(userId),
				message = "Belum ada kegiatan warga aktif saat ini.",
			}
	end

	if os.time() >= eventEndsAt then
		finishEvent(currentProgress >= currentGoal, nil)
		return false,
			{
				ok = false,
				reason = "expired",
				event = VillageDramaService.getState(userId),
				message = "Kegiatan warga baru saja berakhir.",
			}
	end

	if inFlightUsers[userId] then
		return false,
			{
				ok = false,
				reason = "in_flight",
				event = VillageDramaService.getState(userId),
				message = "Aksimu sedang diproses. Tunggu sebentar.",
			}
	end

	local nowClock = os.clock()
	local prevAt = lastActionAt[userId]
	if prevAt ~= nil and (nowClock - prevAt) < ACTION_COOLDOWN_SEC then
		return false,
			{
				ok = false,
				reason = "cooldown",
				event = VillageDramaService.getState(userId),
				message = "Tunggu sebentar sebelum membantu lagi.",
			}
	end

	local activeScenario = currentScenario
	-- Fail-closed proximity validation for both world props and modal actions.
	if propId ~= nil and propId ~= "" then
		if type(propId) ~= "string" then
			return false,
				{
					ok = false,
					reason = "invalid_prop",
					event = VillageDramaService.getState(userId),
					message = "Objek kegiatan tidak valid.",
				}
		end
		local record = propsById[propId]
		if record == nil or record.part.Parent == nil then
			return false,
				{
					ok = false,
					reason = "prop_missing",
					event = VillageDramaService.getState(userId),
					message = "Objek kegiatan sudah tidak tersedia.",
				}
		end
		local rootPos = getPlayerRootPosition(player)
		if rootPos == nil or (record.part.Position - rootPos).Magnitude > PROXIMITY_MAX_STUDS then
			return false,
				{
					ok = false,
					reason = "too_far",
					event = VillageDramaService.getState(userId),
					message = "Dekati lokasi kegiatan warga terlebih dahulu.",
				}
		end
	else
		local nodePos = getNodeWorldPosition(activeScenario.nodeId)
		local rootPos = getPlayerRootPosition(player)
		if
			nodePos == nil
			or rootPos == nil
			or (nodePos - rootPos).Magnitude > MODAL_PROXIMITY_MAX_STUDS
		then
			return false,
				{
					ok = false,
					reason = "too_far",
					event = VillageDramaService.getState(userId),
					message = "Dekati lokasi kegiatan warga untuk membantu.",
				}
		end
	end

	lastActionAt[userId] = nowClock
	inFlightUsers[userId] = true

	local scenarioId = activeScenario.id
	local savedOk = false
	local callOk = pcall(function()
		savedOk = recordHelpInProfile(userId)
	end)
	inFlightUsers[userId] = nil

	if not callOk or not savedOk then
		return false,
			{
				ok = false,
				reason = "save_failed",
				event = VillageDramaService.getState(userId),
				message = "Gagal mencatat bantuan kegiatan warga.",
			}
	end

	if not eventActive or currentScenario == nil or currentScenario.id ~= scenarioId then
		return false,
			{
				ok = false,
				reason = "ended_during_action",
				event = VillageDramaService.getState(userId),
				message = "Kegiatan warga sudah berakhir sebelum aksimu selesai.",
			}
	end

	currentProgress = math.min(currentGoal, currentProgress + 1)
	playerContributions[userId] = (playerContributions[userId] or 0) + 1

	local quest = getQuest()
	if quest ~= nil and type(quest.recordEvent) == "function" then
		pcall(quest.recordEvent, userId, "drama_help", scenarioId, 1)
	end

	local completed = currentProgress >= currentGoal
	local rewardCoins = 0
	local rewardStars = 0
	local rewardXp = 0
	local message = "Terima kasih sudah membantu warga Dusun Cimpon!"

	if completed then
		rewardCoins = DEFAULT_REWARD_COINS
		rewardStars = DEFAULT_REWARD_STARS
		rewardXp = DEFAULT_REWARD_XP
		message = string.format(
			"%s selesai! (+%d Koin, +%d Bintang, +%d XP)",
			activeScenario.title,
			rewardCoins,
			rewardStars,
			rewardXp
		)
		finishEvent(true, userId)
	else
		broadcastState()
	end

	return true,
		{
			ok = true,
			event = VillageDramaService.getState(userId),
			completed = completed,
			rewardCoins = rewardCoins,
			rewardStars = rewardStars,
			rewardXp = rewardXp,
			message = message,
		}
end

local function onHeartbeat(dt: number): ()
	heartbeatAccum += dt
	if heartbeatAccum < HEARTBEAT_INTERVAL_SEC then
		return
	end
	heartbeatAccum = 0

	local now = os.time()
	if eventActive then
		if now >= eventEndsAt then
			finishEvent(currentProgress >= currentGoal, nil)
		end
	elseif autoStartEnabled and now >= nextStartAt then
		VillageDramaService.startScenario(nil)
	end
end

function VillageDramaService.start(deps: Deps?): ()
	if type(deps) == "table" then
		depsRef = deps
		table.clear(serviceCache)
		if deps.autoStart ~= nil then
			autoStartEnabled = deps.autoStart
		end
	end
	if started then
		return
	end
	started = true
	heartbeatAccum = 0
	if nextStartAt <= 0 then
		nextStartAt = os.time() + DEFAULT_COOLDOWN_SEC
	end

	if removingConn == nil then
		removingConn = Players.PlayerRemoving:Connect(function(player: Player)
			local userId = player.UserId
			inFlightUsers[userId] = nil
			lastActionAt[userId] = nil
			playerContributions[userId] = nil
			rewardClaimedByUser[userId] = nil
		end)
	end

	if heartbeatConn == nil then
		heartbeatConn = RunService.Heartbeat:Connect(onHeartbeat)
	end
end

function VillageDramaService.stop(): ()
	started = false
	heartbeatAccum = 0

	if heartbeatConn ~= nil then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
	if removingConn ~= nil then
		removingConn:Disconnect()
		removingConn = nil
	end

	destroyAllProps()
	setNpcFocus({})

	eventActive = false
	currentEventId = ""
	currentScenario = nil
	currentProgress = 0
	currentGoal = DEFAULT_GOAL_ACTIONS
	eventEndsAt = 0
	nextStartAt = 0

	table.clear(playerContributions)
	table.clear(rewardClaimedByUser)
	table.clear(inFlightUsers)
	table.clear(lastActionAt)
	table.clear(serviceCache)
	depsRef = {}
end

return VillageDramaService
