--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local NpcWaypointGraph = {}

local STUDS_PER_METER = Config.STUDS_PER_METER
local YAW_WEST = math.pi * 0.5
local YAW_SOUTH = math.pi

-- Named walkable waypoints in meter coordinates verified against data/map/sdn_cimpon_denah.json
local NODES_METERS: { [string]: Vector3 } = table.freeze({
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
})

-- Bidirectional walkable adjacency list (single connected component, no wall crossings)
local EDGES: { [string]: { string } } = table.freeze({
	gerbang = table.freeze({ "lapangan_tengah", "lapangan_selatan" }),
	lapangan_tengah = table.freeze({
		"gerbang",
		"lapangan_utara",
		"lapangan_selatan",
		"teras_tengah",
	}),
	lapangan_utara = table.freeze({ "lapangan_tengah", "mushola_depan", "teras_utara" }),
	lapangan_selatan = table.freeze({
		"gerbang",
		"lapangan_tengah",
		"perpus_depan",
		"teras_tengah",
		"teras_selatan",
	}),
	teras_utara = table.freeze({ "lapangan_utara", "teras_tengah", "mushola_depan" }),
	teras_tengah = table.freeze({
		"lapangan_tengah",
		"lapangan_selatan",
		"teras_utara",
		"teras_selatan",
		"selasar_barat",
	}),
	teras_selatan = table.freeze({ "teras_tengah", "lapangan_selatan", "perpus_depan" }),
	selasar_barat = table.freeze({ "teras_tengah", "kantin" }),
	kantin = table.freeze({ "selasar_barat" }),
	mushola_depan = table.freeze({ "lapangan_utara", "teras_utara" }),
	perpus_depan = table.freeze({ "lapangan_selatan", "teras_selatan" }),
})

NpcWaypointGraph.NODES = NODES_METERS
NpcWaypointGraph.EDGES = EDGES

local function metersToStuds(posM: Vector3): Vector3
	return posM * STUDS_PER_METER
end

-- Roblox CFrame.Angles(0, yaw, 0) LookVector is (-sin(yaw), 0, -cos(yaw))
local function facingYaw(fromX: number, fromZ: number, targetX: number, targetZ: number): number
	local dx = targetX - fromX
	local dz = targetZ - fromZ
	if math.abs(dx) < 1e-4 and math.abs(dz) < 1e-4 then
		return YAW_WEST
	end
	return math.atan2(-dx, -dz)
end

-- BFS shortest path returning world stud positions
function NpcWaypointGraph.findPath(fromId: string, toId: string): { Vector3 }
	local startM = NODES_METERS[fromId]
	local goalM = NODES_METERS[toId]
	if not startM or not goalM then
		return {}
	end
	if fromId == toId then
		return { metersToStuds(startM) }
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
				if not visited[nextId] and NODES_METERS[nextId] then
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

	local path: { Vector3 } = table.create(#reversedIds)
	for i = #reversedIds, 1, -1 do
		local nodePosM = NODES_METERS[reversedIds[i]]
		table.insert(path, metersToStuds(nodePosM))
	end
	return path
end

local PRAMUKA_RING_CAPS = table.freeze({ 6, 9, 12 })
local PRAMUKA_HALF_ARC_RAD = math.rad(75)

-- Returns (nearestNodeId, worldStudPos, facingYawRad) with >= 1.4 m guaranteed spacing
function NpcWaypointGraph.getFormationTarget(
	slotId: Types.ScheduleSlotId,
	npcIndex: number,
	totalNpcs: number
): (string, Vector3, number)
	local count = math.max(1, totalNpcs)
	local idx = math.max(1, npcIndex) - 1

	if slotId == "upacara" then
		-- Neat 3x6 grid on courtyard facing flagpole (-X west)
		local cols = 3
		local col = idx % cols
		local row = math.floor(idx / cols)
		local totalRows = math.max(1, math.ceil(count / cols))
		local xM = -7.4 + col * 1.8
		local zM = -4.5 + (row - (totalRows - 1) * 0.5) * 1.8
		return "lapangan_tengah", metersToStuds(Vector3.new(xM, 0.0, zM)), YAW_WEST
	elseif slotId == "pelajaran_1" then
		-- Split across north class terrace, south class terrace, and library porch front
		local group = idx % 3
		local localIdx = math.floor(idx / 3)
		if group == 0 then
			local zM = -18.5 + localIdx * 2.2
			return "teras_utara", metersToStuds(Vector3.new(-11.2, 0.65, zM)), YAW_WEST
		elseif group == 1 then
			local zM = 7.0 + localIdx * 2.2
			return "teras_selatan", metersToStuds(Vector3.new(-11.2, 0.65, zM)), YAW_WEST
		else
			local col = localIdx % 3
			local row = math.floor(localIdx / 3)
			local xM = -8.0 + col * 1.8
			local zM = 8.8 - row * 1.6
			return "perpus_depan", metersToStuds(Vector3.new(xM, 0.0, zM)), YAW_SOUTH
		end
	elseif slotId == "istirahat" then
		-- Split across canteen tables/queue, library front, and casual courtyard clusters
		local group = idx % 3
		local localIdx = math.floor(idx / 3)
		if group == 0 then
			local col = localIdx % 2
			local row = math.floor(localIdx / 2)
			local xM = -23.0 - col * 1.6
			local zM = -2.8 + row * 1.6
			return "kantin", metersToStuds(Vector3.new(xM, 0.45, zM)), YAW_WEST
		elseif group == 1 then
			local col = localIdx % 3
			local row = math.floor(localIdx / 3)
			local xM = -8.0 + col * 1.8
			local zM = 8.8 - row * 1.6
			return "perpus_depan", metersToStuds(Vector3.new(xM, 0.0, zM)), YAW_SOUTH
		else
			local clusterIdx = math.floor(localIdx / 3)
			local memberIdx = localIdx % 3
			local cx = -5.5
			local cz = -6.0 - clusterIdx * 7.0
			local angle = memberIdx * (2 * math.pi / 3)
			local xM = cx + math.cos(angle) * 1.5
			local zM = cz + math.sin(angle) * 1.5
			local nodeId = if cz < -9.5 then "lapangan_utara" else "lapangan_tengah"
			return nodeId, metersToStuds(Vector3.new(xM, 0.0, zM)), facingYaw(xM, zM, cx, cz)
		end
	elseif slotId == "olahraga" then
		-- Two neat rows along courtyard facing instructor on the west side (-X)
		local row = idx % 2
		local posInRow = math.floor(idx / 2)
		local perRow = math.max(1, math.ceil(count / 2))
		local xM = -6.8 + row * 2.0
		local zM = -4.5 + (posInRow - (perRow - 1) * 0.5) * 1.8
		return "lapangan_tengah", metersToStuds(Vector3.new(xM, 0.0, zM)), YAW_WEST
	elseif slotId == "shalat_dzuhur" then
		-- Neat shaf rows near mushola_depan facing West (-X Kiblat)
		local perShaf = 6
		local shafIdx = math.floor(idx / perShaf)
		local posInShaf = idx % perShaf
		local xM = -8.2 + shafIdx * 1.8
		local zM = -19.0 + posInShaf * 1.5
		return "mushola_depan", metersToStuds(Vector3.new(xM, 0.0, zM)), YAW_WEST
	else
		-- "pramuka": concentric semi-circle squad formation around scout leader at (-8.8, -4.5)
		local leaderX = -8.8
		local leaderZ = -4.5
		local remaining = idx
		local ringIndex = 1
		local ringCap = PRAMUKA_RING_CAPS[1]
		local consumedBefore = 0

		while remaining >= (PRAMUKA_RING_CAPS[ringIndex] or 12) do
			ringCap = PRAMUKA_RING_CAPS[ringIndex] or 12
			remaining -= ringCap
			consumedBefore += ringCap
			ringIndex += 1
		end
		ringCap = PRAMUKA_RING_CAPS[ringIndex] or 12

		local ringCount = math.max(1, math.min(ringCap, count - consumedBefore))
		local radiusM = 3.6 + (ringIndex - 1) * 1.8
		local angle = if ringCount == 1
			then 0
			else -PRAMUKA_HALF_ARC_RAD
				+ (remaining / (ringCount - 1)) * (2 * PRAMUKA_HALF_ARC_RAD)
		local xM = leaderX + math.cos(angle) * radiusM
		local zM = leaderZ + math.sin(angle) * radiusM
		return "lapangan_tengah",
			metersToStuds(Vector3.new(xM, 0.0, zM)),
			facingYaw(xM, zM, leaderX, leaderZ)
	end
end

return table.freeze(NpcWaypointGraph)
