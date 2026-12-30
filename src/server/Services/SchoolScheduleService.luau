--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

type SlotEntry = {
	id: Types.ScheduleSlotId,
	label: string,
	startHour: number,
	endHour: number,
	courtyardOwner: Types.CourtyardOwner,
}

type SlotChangedCallback = (state: Types.ScheduleState) -> ()

local DAY_CYCLE_SECONDS = Config.DAY_CYCLE_SECONDS
local START_HOUR = Config.SCHOOL_DAY_START_HOUR
local END_HOUR = Config.SCHOOL_DAY_END_HOUR
local DAY_SPAN_HOURS = END_HOUR - START_HOUR
local UPDATE_INTERVAL_SECONDS = 1.0
local BROADCAST_INTERVAL_SECONDS = 5.0

local VALID_COURTYARD_OWNERS: { [string]: boolean } = table.freeze({
	none = true,
	upacara = true,
	olahraga = true,
	pramuka = true,
})

local function buildSlots(): { SlotEntry }
	local slots: { SlotEntry } = {}
	for _, raw in ipairs(Config.SCHOOL_SCHEDULE_SLOTS) do
		assert(
			VALID_COURTYARD_OWNERS[raw.courtyardOwner],
			`Invalid courtyardOwner "{raw.courtyardOwner}" in schedule slot "{raw.id}"`
		)
		assert(
			raw.endHour > raw.startHour,
			`Schedule slot "{raw.id}" must have endHour > startHour`
		)
		table.insert(slots, {
			id = raw.id :: Types.ScheduleSlotId,
			label = raw.label,
			startHour = raw.startHour,
			endHour = raw.endHour,
			courtyardOwner = raw.courtyardOwner :: Types.CourtyardOwner,
		})
	end

	assert(#slots > 0, "Config.SCHOOL_SCHEDULE_SLOTS must contain at least one slot")

	-- Verify strict mutual exclusion across courtyard-owning slots
	for i = 1, #slots do
		local a = slots[i]
		if a.courtyardOwner == "none" then
			continue
		end
		for j = i + 1, #slots do
			local b = slots[j]
			if b.courtyardOwner == "none" then
				continue
			end
			local overlaps = a.startHour < b.endHour and b.startHour < a.endHour
			assert(not overlaps, `Courtyard conflict: "{a.id}" overlaps "{b.id}"`)
		end
	end

	return slots
end

local SLOTS: { SlotEntry } = buildSlots()

local TOURNAMENT_WINDOW: { slotId: string, startHour: number, endHour: number } = table.freeze({
	slotId = "istirahat",
	startHour = 9.55,
	endHour = 9.95,
})

local function validateTournamentWindow(): ()
	for _, slot in ipairs(SLOTS) do
		if slot.id == TOURNAMENT_WINDOW.slotId then
			assert(
				slot.courtyardOwner == "none",
				`Tournament window slot "{slot.id}" must not own the courtyard`
			)
			assert(
				TOURNAMENT_WINDOW.startHour >= slot.startHour
					and TOURNAMENT_WINDOW.endHour <= slot.endHour,
				`Tournament window must fit inside "{slot.id}"`
			)
			return
		end
	end
	error(`Tournament window slot "{TOURNAMENT_WINDOW.slotId}" not found`)
end

validateTournamentWindow()

-- Strict mutual-exclusion manager for the school courtyard (upacara / olahraga / pramuka)
local CourtyardSlotManager = {}
do
	local activeOwner: Types.CourtyardOwner = "none"

	function CourtyardSlotManager.getOwner(): Types.CourtyardOwner
		return activeOwner
	end

	function CourtyardSlotManager.transitionTo(
		nextOwner: Types.CourtyardOwner
	): Types.CourtyardOwner
		if not VALID_COURTYARD_OWNERS[nextOwner] then
			warn(`[SchoolScheduleService] Rejected invalid courtyard owner: {tostring(nextOwner)}`)
			return activeOwner
		end
		if activeOwner == nextOwner then
			return activeOwner
		end
		-- Explicitly release previous owner before acquiring next owner so activities never overlap
		activeOwner = "none"
		activeOwner = nextOwner
		return activeOwner
	end

	function CourtyardSlotManager.canUse(owner: Types.CourtyardOwner): boolean
		if not VALID_COURTYARD_OWNERS[owner] then
			return false
		end
		return activeOwner == owner
	end
end

local SchoolScheduleService = {}

local heartbeatConn: RBXScriptConnection? = nil
local elapsedInDay = 0
local dayNumber = 1
local updateAccumulator = 0
local broadcastAccumulator = 0
local currentSlotIndex = 1
local currentClockHour = START_HOUR
local currentSlotProgress = 0

local nextListenerId = 0
local slotListeners: { [number]: SlotChangedCallback } = {}

local cachedScheduleRemote: RemoteEvent? = nil
local cachedAtmosphereModule: any = nil
local atmosphereLookupDone = false
local cachedTournamentModule: any = nil
local tournamentLookupDone = false
local cachedNewspaperModule: any = nil

local function formatClockText(clockHour: number): string
	local totalMinutes = math.floor(clockHour * 60 + 0.0001)
	local hours = math.floor(totalMinutes / 60) % 24
	local minutes = totalMinutes % 60
	return string.format("%02d:%02d WIB", hours, minutes)
end

local function findSlotIndexForHour(clockHour: number): number
	for index, slot in ipairs(SLOTS) do
		if clockHour >= slot.startHour and clockHour < slot.endHour then
			return index
		end
	end
	if clockHour < SLOTS[1].startHour then
		return 1
	end
	return #SLOTS
end

local function computeSlotProgress(slot: SlotEntry, clockHour: number): number
	local span = math.max(slot.endHour - slot.startHour, 0.0001)
	return math.clamp((clockHour - slot.startHour) / span, 0, 1)
end

local function buildStateSnapshot(): Types.ScheduleState
	local slot = SLOTS[currentSlotIndex]
	return {
		slotId = slot.id,
		slotLabel = slot.label,
		courtyardOwner = CourtyardSlotManager.getOwner(),
		clockHour = currentClockHour,
		clockText = formatClockText(currentClockHour),
		slotProgress = currentSlotProgress,
		dayNumber = dayNumber,
	}
end

local function getScheduleRemote(): RemoteEvent?
	if cachedScheduleRemote ~= nil and cachedScheduleRemote.Parent ~= nil then
		return cachedScheduleRemote
	end

	local folder = ReplicatedStorage:FindFirstChild(Remotes.FOLDER_NAME)
	if folder ~= nil then
		local existing = folder:FindFirstChild(Remotes.NAMES.ScheduleChanged)
		if existing ~= nil and existing:IsA("RemoteEvent") then
			cachedScheduleRemote = existing
			return existing
		end
	end

	if RunService:IsServer() then
		local ok, remoteSet = pcall(Remotes.ensureAll)
		if ok and type(remoteSet) == "table" and remoteSet.ScheduleChanged ~= nil then
			cachedScheduleRemote = remoteSet.ScheduleChanged
			return cachedScheduleRemote
		end
	end

	return nil
end

local function syncAtmosphereClock(clockHour: number): ()
	if not atmosphereLookupDone then
		atmosphereLookupDone = true
		local servicesFolder = script.Parent
		local atmInst = if servicesFolder ~= nil
			then servicesFolder:FindFirstChild("AtmosphereService")
			else nil
		if atmInst ~= nil and atmInst:IsA("ModuleScript") then
			local ok, mod = pcall(require, atmInst)
			if ok and type(mod) == "table" then
				cachedAtmosphereModule = mod
			end
		end
	end

	if
		cachedAtmosphereModule ~= nil
		and type(cachedAtmosphereModule.syncSchoolClock) == "function"
	then
		local ok, err = pcall(cachedAtmosphereModule.syncSchoolClock, clockHour)
		if not ok then
			warn(
				`[SchoolScheduleService] AtmosphereService.syncSchoolClock failed: {tostring(err)}`
			)
		end
	end
end

local function broadcastState(state: Types.ScheduleState): ()
	local remote = getScheduleRemote()
	if remote ~= nil then
		remote:FireAllClients(state)
	end
end

local function notifySlotChanged(state: Types.ScheduleState): ()
	local snapshot: { SlotChangedCallback } = {}
	for _, callback in pairs(slotListeners) do
		table.insert(snapshot, callback)
	end
	for _, callback in ipairs(snapshot) do
		local ok, err = pcall(callback, state)
		if not ok then
			warn(`[SchoolScheduleService] SlotChanged listener error: {tostring(err)}`)
		end
	end
end

local function triggerTournamentLobbyIfIdle(): ()
	if not tournamentLookupDone then
		tournamentLookupDone = true
		local servicesFolder = script.Parent
		local modInst = if servicesFolder ~= nil
			then servicesFolder:FindFirstChild("TournamentService")
			else nil
		if modInst ~= nil and modInst:IsA("ModuleScript") then
			local ok, mod = pcall(require, modInst)
			if ok and type(mod) == "table" then
				cachedTournamentModule = mod
			end
		end
	end

	if
		cachedTournamentModule == nil
		or type(cachedTournamentModule.getState) ~= "function"
		or type(cachedTournamentModule.startLobby) ~= "function"
	then
		return
	end

	local stateOk, tState = pcall(cachedTournamentModule.getState)
	if not stateOk or type(tState) ~= "table" or tState.status ~= "idle" then
		return
	end

	local startOk, err = pcall(cachedTournamentModule.startLobby)
	if not startOk then
		warn(`[SchoolScheduleService] TournamentService.startLobby failed: {tostring(err)}`)
	end
end

local function notifyNewspaperDayChanged(newDay: number): ()
	if cachedNewspaperModule == nil then
		local servicesFolder = script.Parent
		local modInst = if servicesFolder ~= nil
			then servicesFolder:FindFirstChild("NewspaperService")
			else nil
		if modInst ~= nil and modInst:IsA("ModuleScript") then
			local ok, mod = pcall(require, modInst)
			if ok and type(mod) == "table" and type(mod.refreshForDay) == "function" then
				cachedNewspaperModule = mod
			end
		end
	end

	local svc = cachedNewspaperModule
	if svc ~= nil and type(svc.refreshForDay) == "function" then
		local ok, err = pcall(svc.refreshForDay, newDay)
		if not ok then
			warn(
				`[SchoolScheduleService] NewspaperService.refreshForDay failed: {tostring(err)}`
			)
		end
	end
end

local function applyClockState(forceSlotNotify: boolean): (Types.ScheduleState, boolean)
	local dayFraction = math.clamp(elapsedInDay / DAY_CYCLE_SECONDS, 0, 1)
	currentClockHour = START_HOUR + dayFraction * DAY_SPAN_HOURS

	local nextSlotIndex = findSlotIndexForHour(currentClockHour)
	local slotChanged = nextSlotIndex ~= currentSlotIndex
	currentSlotIndex = nextSlotIndex

	local slot = SLOTS[currentSlotIndex]
	currentSlotProgress = computeSlotProgress(slot, currentClockHour)
	CourtyardSlotManager.transitionTo(slot.courtyardOwner)
	syncAtmosphereClock(currentClockHour)

	local state = buildStateSnapshot()
	if slotChanged or forceSlotNotify then
		notifySlotChanged(state)
	end
	if slotChanged and slot.id == TOURNAMENT_WINDOW.slotId then
		triggerTournamentLobbyIfIdle()
	end
	return state, slotChanged
end

-- Initialize baseline courtyard ownership for slot 1 before start()
CourtyardSlotManager.transitionTo(SLOTS[currentSlotIndex].courtyardOwner)

function SchoolScheduleService.getState(): Types.ScheduleState
	return buildStateSnapshot()
end

function SchoolScheduleService.getCourtyardOwner(): Types.CourtyardOwner
	return CourtyardSlotManager.getOwner()
end

function SchoolScheduleService.canUseCourtyard(owner: Types.CourtyardOwner): boolean
	return CourtyardSlotManager.canUse(owner)
end

function SchoolScheduleService.isTournamentWindowOpen(): boolean
	local slot = SLOTS[currentSlotIndex]
	return slot.id == TOURNAMENT_WINDOW.slotId
		and currentClockHour >= TOURNAMENT_WINDOW.startHour
		and currentClockHour < TOURNAMENT_WINDOW.endHour
end

function SchoolScheduleService.getTournamentWindow(): {
	slotId: string,
	startHour: number,
	endHour: number,
}
	return TOURNAMENT_WINDOW
end

local VILLAGE_ACTIVITY_HINTS: { [string]: string } = table.freeze({
	upacara = "Pagi hari: warga & orang tua ramai mengantar siswa di gerbang sekolah.",
	pelajaran_1 = "Suasana desa tenang: warga berkebun dan memancing di sekitar kali.",
	istirahat = "Istirahat! Kantin, koperasi sekolah, dan warung desa sedang ramai.",
	olahraga = "Jam olahraga: lapangan dipakai olahraga, warga bersantai di gazebo.",
	shalat_dzuhur = "Dzuhur tiba: suasana teduh, warga beribadah dan beristirahat siang.",
	pramuka = "Sore pulang sekolah: waktunya antar paket dan main di taman bermain.",
})
local DEFAULT_VILLAGE_ACTIVITY_HINT = "Suasana desa SDN Cimpon nyaman untuk menjelajah."

function SchoolScheduleService.getVillageActivityHint(): string
	local slot = SLOTS[currentSlotIndex]
	return VILLAGE_ACTIVITY_HINTS[slot.id] or DEFAULT_VILLAGE_ACTIVITY_HINT
end

function SchoolScheduleService.onSlotChanged(callback: SlotChangedCallback): () -> ()
	nextListenerId += 1
	local listenerId = nextListenerId
	slotListeners[listenerId] = callback

	local disconnected = false
	return function()
		if disconnected then
			return
		end
		disconnected = true
		slotListeners[listenerId] = nil
	end
end

function SchoolScheduleService.advanceSlot(): Types.ScheduleState
	local nextIndex = currentSlotIndex + 1
	if nextIndex > #SLOTS then
		nextIndex = 1
		dayNumber += 1
		notifyNewspaperDayChanged(dayNumber)
	end

	local targetSlot = SLOTS[nextIndex]
	local targetFraction = math.clamp((targetSlot.startHour - START_HOUR) / DAY_SPAN_HOURS, 0, 1)
	elapsedInDay = targetFraction * DAY_CYCLE_SECONDS
	updateAccumulator = 0
	broadcastAccumulator = 0

	local state = applyClockState(true)
	broadcastState(state)
	return state
end

function SchoolScheduleService.start(remotesArg: Remotes.RemoteSet?): ()
	if remotesArg ~= nil and remotesArg.ScheduleChanged ~= nil then
		cachedScheduleRemote = remotesArg.ScheduleChanged
	end

	if heartbeatConn ~= nil then
		return
	end

	updateAccumulator = 0
	broadcastAccumulator = 0

	local initialState = applyClockState(false)
	broadcastState(initialState)

	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		updateAccumulator += dt
		if updateAccumulator < UPDATE_INTERVAL_SECONDS then
			return
		end

		local step = updateAccumulator
		updateAccumulator = 0
		broadcastAccumulator += step

		elapsedInDay += step
		if elapsedInDay >= DAY_CYCLE_SECONDS then
			local wrappedDays = math.floor(elapsedInDay / DAY_CYCLE_SECONDS)
			dayNumber += wrappedDays
			elapsedInDay = elapsedInDay % DAY_CYCLE_SECONDS
			if wrappedDays > 0 then
				notifyNewspaperDayChanged(dayNumber)
			end
		end

		local state, slotChanged = applyClockState(false)
		if slotChanged or broadcastAccumulator >= BROADCAST_INTERVAL_SECONDS then
			broadcastAccumulator = 0
			broadcastState(state)
		end
	end)
end

function SchoolScheduleService.stop(): ()
	if heartbeatConn ~= nil then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
	updateAccumulator = 0
	broadcastAccumulator = 0
end

return SchoolScheduleService
