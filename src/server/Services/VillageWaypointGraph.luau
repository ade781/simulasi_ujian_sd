--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local VillageWaypointGraph = {}

local STUDS_PER_METER = Config.STUDS_PER_METER

-- Walkable waypoints in meters: 11 school nodes verbatim from NpcWaypointGraph.luau,
-- 3 Batch v5 school POIs, 28 Map v6 village nodes, and 14 Batch v6 nodes (56 total).
local NODES_M: { [string]: Vector3 } = table.freeze({
	-- School interior & courtyard (11 aligned verbatim with NpcWaypointGraph.luau)
	gerbang = Vector3.new(-1.5, 0.0, -0.3),
	lapangan_tengah = Vector3.new(-6.2, 0.0, -4.5),
	lapangan_utara = Vector3.new(-6.2, 0.0, -14.0),
	lapangan_selatan = Vector3.new(-6.2, 0.0, 4.5),
	teras_utara = Vector3.new(-11.4, 0.65, -15.0),
	teras_tengah = Vector3.new(-11.4, 0.0, -1.3),
	teras_selatan = Vector3.new(-11.4, 0.65, 11.0),
	selasar_barat = Vector3.new(-19.5, 0.0, -1.3),
	kantin = Vector3.new(-23.2, 0.45, -1.2),
	mushola_depan = Vector3.new(-5.5, 0.0, -19.5),
	perpus_depan = Vector3.new(-6.2, 0.0, 9.5),
	-- School Batch v5 POIs (3)
	loker_depan = Vector3.new(-6.0, 0.0, 5.85),
	papan_turnamen = Vector3.new(-2.15, 0.0, -4.35),
	sudut_klub = Vector3.new(-2.6, 0.0, -15.7),
	-- Village roads, lanes, mosque, and fishing spots (28 verified Map v6)
	sd_gate_road = Vector3.new(2.85, 0.40, -0.30),
	j1_gang_utara = Vector3.new(2.85, 0.40, -31.14),
	j1_gang_timur = Vector3.new(2.85, 0.40, 25.10),
	j1_mid_south = Vector3.new(2.85, 0.40, 62.00),
	j2_pertigaan = Vector3.new(2.85, 0.40, 99.00),
	j2_rumah_messi = Vector3.new(-18.00, 0.40, 99.00),
	j2_merapi_front = Vector3.new(44.75, 0.40, 99.00),
	j2_gang_masjid_s = Vector3.new(61.95, 0.40, 99.00),
	j2_sati_gate_s = Vector3.new(73.40, 0.40, 99.00),
	j2_antara_front = Vector3.new(86.50, 0.40, 99.00),
	j2_nana_front = Vector3.new(98.00, 0.40, 99.00),
	j2_putra_front = Vector3.new(114.25, 0.40, 99.00),
	j2_east_end = Vector3.new(124.00, 0.40, 99.00),
	gang_masjid_s = Vector3.new(61.95, 0.15, 95.50),
	gang_masjid_mid = Vector3.new(63.30, 0.15, 77.30),
	gang_masjid_n = Vector3.new(64.55, 0.15, 61.50),
	masjid_gate_out = Vector3.new(62.80, 0.15, 60.50),
	putra_east_mid = Vector3.new(124.00, 0.37, 77.50),
	fishing_spot_e = Vector3.new(102.50, 0.37, 76.50),
	fishing_spot_s = Vector3.new(98.00, 0.37, 104.00),
	g2_g3_junction = Vector3.new(33.60, 0.35, -31.14),
	g2_bengkel_las = Vector3.new(42.50, 0.35, -31.14),
	g3_north_res = Vector3.new(33.60, 0.35, -49.00),
	g3_mid_tengah = Vector3.new(33.60, 0.35, -1.30),
	g3_south_end = Vector3.new(33.60, 0.35, 18.00),
	g4_east_end = Vector3.new(20.00, 0.35, 25.10),
	east_open_mid = Vector3.new(33.60, 0.15, 32.00),
	east_open_masjid = Vector3.new(47.00, 0.15, 62.00),
	-- Batch v6 expansion nodes (14)
	samas_selatan_barat = Vector3.new(2.85, 0.38, 114.00),
	samas_selatan_tengah = Vector3.new(48.00, 0.38, 114.00),
	samas_selatan_timur = Vector3.new(136.00, 0.38, 114.00),
	balai_dusun_depan = Vector3.new(48.00, 0.37, 116.50),
	balai_dusun_papan = Vector3.new(44.00, 0.37, 120.00),
	balai_dusun_pos = Vector3.new(52.50, 0.37, 119.50),
	taman_gerbang = Vector3.new(136.00, 0.37, 114.50),
	taman_voli = Vector3.new(132.00, 0.37, 122.00),
	taman_ayunan = Vector3.new(141.50, 0.37, 122.00),
	sawah_timur = Vector3.new(150.00, 0.40, 99.00),
	sawah_jalan_masuk = Vector3.new(150.00, 0.30, 92.50),
	sawah_gubuk = Vector3.new(150.00, 0.30, 76.00),
	kebun_sekolah = Vector3.new(12.50, 0.43, 28.00),
	jalan_koperasi = Vector3.new(-9.50, 0.0, 7.00),
})

local nodesStuds: { [string]: Vector3 } = {}
for id, posM in pairs(NODES_M) do
	nodesStuds[id] = Vector3.new(
		posM.X * STUDS_PER_METER,
		posM.Y * STUDS_PER_METER,
		posM.Z * STUDS_PER_METER
	)
end
local NODES: { [string]: Vector3 } = table.freeze(nodesStuds)

-- Undirected walkable adjacency list (no cuts across Toko Mbak Sati fence or Masjid Darussalam)
local EDGES: { [string]: { string } } = table.freeze({
	-- School interior & courtyard
	gerbang = table.freeze({
		"lapangan_tengah",
		"lapangan_selatan",
		"papan_turnamen",
		"sd_gate_road",
		"jalan_koperasi",
	}),
	lapangan_tengah = table.freeze({
		"gerbang",
		"lapangan_utara",
		"lapangan_selatan",
		"teras_tengah",
		"papan_turnamen",
	}),
	lapangan_utara = table.freeze({
		"lapangan_tengah",
		"mushola_depan",
		"teras_utara",
		"sudut_klub",
	}),
	lapangan_selatan = table.freeze({
		"gerbang",
		"lapangan_tengah",
		"perpus_depan",
		"teras_tengah",
		"teras_selatan",
		"loker_depan",
	}),
	teras_utara = table.freeze({ "lapangan_utara", "teras_tengah", "mushola_depan" }),
	teras_tengah = table.freeze({
		"lapangan_tengah",
		"lapangan_selatan",
		"teras_utara",
		"teras_selatan",
		"selasar_barat",
	}),
	teras_selatan = table.freeze({
		"teras_tengah",
		"lapangan_selatan",
		"perpus_depan",
	}),
	selasar_barat = table.freeze({ "teras_tengah", "kantin" }),
	kantin = table.freeze({ "selasar_barat" }),
	mushola_depan = table.freeze({ "lapangan_utara", "teras_utara", "sudut_klub" }),
	perpus_depan = table.freeze({ "lapangan_selatan", "teras_selatan", "loker_depan" }),
	loker_depan = table.freeze({ "lapangan_selatan", "perpus_depan", "jalan_koperasi" }),
	kebun_sekolah = table.freeze({ "j1_gang_timur", "g4_east_end" }),
	jalan_koperasi = table.freeze({ "loker_depan", "gerbang" }),
	papan_turnamen = table.freeze({ "gerbang", "lapangan_tengah", "sudut_klub" }),
	sudut_klub = table.freeze({ "lapangan_utara", "mushola_depan", "papan_turnamen" }),
	-- Jalan Depan SDN Cimpon (J1)
	sd_gate_road = table.freeze({ "gerbang", "j1_gang_utara", "j1_gang_timur" }),
	j1_gang_utara = table.freeze({ "sd_gate_road", "g2_g3_junction" }),
	j1_gang_timur = table.freeze({
		"sd_gate_road",
		"j1_mid_south",
		"g4_east_end",
		"kebun_sekolah",
	}),
	j1_mid_south = table.freeze({ "j1_gang_timur", "j2_pertigaan", "east_open_masjid" }),
	-- Jl. Samas Kretek (J2)
	j2_rumah_messi = table.freeze({ "j2_pertigaan" }),
	j2_pertigaan = table.freeze({
		"j1_mid_south",
		"j2_rumah_messi",
		"j2_merapi_front",
		"samas_selatan_barat",
	}),
	j2_merapi_front = table.freeze({
		"j2_pertigaan",
		"j2_gang_masjid_s",
		"samas_selatan_tengah",
	}),
	j2_gang_masjid_s = table.freeze({
		"j2_merapi_front",
		"j2_sati_gate_s",
		"gang_masjid_s",
	}),
	j2_sati_gate_s = table.freeze({ "j2_gang_masjid_s", "j2_antara_front" }),
	j2_antara_front = table.freeze({ "j2_sati_gate_s", "j2_nana_front" }),
	j2_nana_front = table.freeze({ "j2_antara_front", "j2_putra_front", "fishing_spot_s" }),
	j2_putra_front = table.freeze({ "j2_nana_front", "j2_east_end" }),
	j2_east_end = table.freeze({
		"j2_putra_front",
		"putra_east_mid",
		"samas_selatan_timur",
		"sawah_timur",
	}),
	-- Gang Masjid (G1) & Masjid Darussalam
	gang_masjid_s = table.freeze({ "j2_gang_masjid_s", "gang_masjid_mid" }),
	gang_masjid_mid = table.freeze({ "gang_masjid_s", "gang_masjid_n" }),
	gang_masjid_n = table.freeze({ "gang_masjid_mid", "masjid_gate_out" }),
	masjid_gate_out = table.freeze({ "gang_masjid_n", "east_open_masjid" }),
	-- Fishing spots & east lane past Toko Putra Cell
	putra_east_mid = table.freeze({ "j2_east_end", "fishing_spot_e", "sawah_gubuk" }),
	fishing_spot_e = table.freeze({ "putra_east_mid" }),
	fishing_spot_s = table.freeze({ "j2_nana_front" }),
	-- East residential alleys (G2, G3, G4) & open field
	g2_g3_junction = table.freeze({
		"j1_gang_utara",
		"g2_bengkel_las",
		"g3_north_res",
		"g3_mid_tengah",
	}),
	g2_bengkel_las = table.freeze({ "g2_g3_junction" }),
	g3_north_res = table.freeze({ "g2_g3_junction" }),
	g3_mid_tengah = table.freeze({ "g2_g3_junction", "g3_south_end" }),
	g3_south_end = table.freeze({ "g3_mid_tengah", "east_open_mid" }),
	g4_east_end = table.freeze({ "j1_gang_timur", "east_open_mid", "kebun_sekolah" }),
	east_open_mid = table.freeze({ "g3_south_end", "g4_east_end", "east_open_masjid" }),
	east_open_masjid = table.freeze({ "east_open_mid", "j1_mid_south", "masjid_gate_out" }),
	-- Batch v6: Jl. Samas selatan, Balai Dusun, Taman Bermain, Sawah Besar
	samas_selatan_barat = table.freeze({ "j2_pertigaan", "samas_selatan_tengah" }),
	samas_selatan_tengah = table.freeze({
		"j2_merapi_front",
		"samas_selatan_barat",
		"balai_dusun_depan",
		"samas_selatan_timur",
	}),
	samas_selatan_timur = table.freeze({
		"samas_selatan_tengah",
		"j2_east_end",
		"taman_gerbang",
	}),
	balai_dusun_depan = table.freeze({
		"samas_selatan_tengah",
		"balai_dusun_papan",
		"balai_dusun_pos",
	}),
	balai_dusun_papan = table.freeze({ "balai_dusun_depan" }),
	balai_dusun_pos = table.freeze({ "balai_dusun_depan" }),
	taman_gerbang = table.freeze({ "samas_selatan_timur", "taman_voli", "taman_ayunan" }),
	taman_voli = table.freeze({ "taman_gerbang" }),
	taman_ayunan = table.freeze({ "taman_gerbang" }),
	sawah_timur = table.freeze({ "j2_east_end", "sawah_jalan_masuk" }),
	sawah_jalan_masuk = table.freeze({ "sawah_timur", "sawah_gubuk" }),
	sawah_gubuk = table.freeze({ "sawah_jalan_masuk", "putra_east_mid" }),
})

VillageWaypointGraph.NODES = NODES
VillageWaypointGraph.NODES_M = NODES_M
VillageWaypointGraph.EDGES = EDGES

-- Memoized BFS node-ID path cache keyed by "fromId->toId"
local pathCache: { [string]: { string } } = {}

function VillageWaypointGraph.hasNode(id: string): boolean
	return NODES_M[id] ~= nil
end

function VillageWaypointGraph.getPosition(id: string): Vector3?
	return NODES[id]
end

local function computePathIds(fromId: string, toId: string): { string }
	if fromId == toId then
		return { fromId }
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
		local neighbors = EDGES[current]
		if neighbors then
			for _, nextId in ipairs(neighbors) do
				if not visited[nextId] and NODES_M[nextId] then
					visited[nextId] = true
					parent[nextId] = current
					tail += 1
					queue[tail] = nextId
				end
			end
		end
	end

	if not found then
		return {}
	end

	local reversedIds: { string } = {}
	local cursor: string? = toId
	while cursor do
		table.insert(reversedIds, cursor)
		if cursor == fromId then
			break
		end
		cursor = parent[cursor]
	end

	local pathIds: { string } = table.create(#reversedIds)
	for i = #reversedIds, 1, -1 do
		table.insert(pathIds, reversedIds[i])
	end
	return pathIds
end

function VillageWaypointGraph.findPathIds(fromId: string, toId: string): { string }
	if not NODES_M[fromId] or not NODES_M[toId] then
		return {}
	end

	local cacheKey = fromId .. "->" .. toId
	local cached = pathCache[cacheKey]
	if not cached then
		cached = computePathIds(fromId, toId)
		pathCache[cacheKey] = cached
	end
	return table.clone(cached)
end

function VillageWaypointGraph.findPath(fromId: string, toId: string): { Vector3 }
	local pathIds = VillageWaypointGraph.findPathIds(fromId, toId)
	local path: { Vector3 } = table.create(#pathIds)
	for _, nodeId in ipairs(pathIds) do
		local pos = NODES[nodeId]
		if pos then
			table.insert(path, pos)
		end
	end
	return path
end

return table.freeze(VillageWaypointGraph)
