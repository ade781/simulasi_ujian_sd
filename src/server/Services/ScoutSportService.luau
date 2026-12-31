--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))

export type MorseChallenge = {
	code: string,
	hint: string,
	answer: string,
}

type ActivityId = "olahraga" | "pramuka"

type ScheduleServiceLike = {
	onSlotChanged: (callback: (state: Types.ScheduleState) -> ()) -> () -> (),
	getState: (() -> Types.ScheduleState)?,
	getCourtyardOwner: (() -> Types.CourtyardOwner)?,
}

type ActivityPropsBuilderLike = {
	setActiveOwner: (activityFolder: Instance, owner: Types.CourtyardOwner) -> (),
}

type EconomyServiceLike = {
	awardActivity: (
		userId: number,
		activityId: string,
		coins: number,
		stars: number,
		cooldownSeconds: number?
	) -> Types.ActivityRewardResult,
}

type ReportServiceLike = {
	recordSchoolActivityBadge: ((userId: number, badgeId: string) -> boolean)?,
}

local ACTIVITY_SLOT_PROPS_NAME = "ActivitySlotProps"
local ACTIVITY_PROPS_STASH_NAME = "ActivityPropsStash"
local SPORT_PROMPT_NAME = "SportPrompt"
local SCOUT_PROMPT_NAME = "ScoutPrompt"

local OLAHRAGA_COINS = 12
local OLAHRAGA_STARS = 1
local OLAHRAGA_COOLDOWN_SECONDS = 60
local OLAHRAGA_BADGE_ID = "bugar_olahraga"

local PRAMUKA_COINS = 15
local PRAMUKA_STARS = 2
local PRAMUKA_COOLDOWN_SECONDS = 60
local PRAMUKA_BADGE_ID = "pramuka_siaga"

local FITNESS_MESSAGES: { string } = table.freeze({
	"Mantap! Senam & olahraga bikin tubuh sehat, kuat, dan bugar! (+12 Koin, +1 Bintang Disiplin).",
	"Keren sekali! Tetap semangat berolahraga supaya makin gesit di lapangan! (+12 Koin, +1 Bintang Disiplin).",
	"Hebat! Pemanasan dan olahraga rutin membuat belajar di kelas makin fokus! (+12 Koin, +1 Bintang Disiplin).",
})

local MORSE_CHALLENGES: { MorseChallenge } = table.freeze({
	table.freeze({
		code = "... --- ...",
		hint = "Sinyal darurat internasional yang sering diajarkan di Pramuka.",
		answer = "SOS",
	}),
	table.freeze({
		code = ".-",
		hint = "Huruf pertama dalam alfabet (titik - garis).",
		answer = "A",
	}),
	table.freeze({
		code = "-.-.",
		hint = "Huruf awal kata Cimpon (garis - titik - garis - titik).",
		answer = "C",
	}),
	table.freeze({
		code = "... -..",
		hint = "Singkatan jenjang sekolah dasar kita tercinta!",
		answer = "SD",
	}),
	table.freeze({
		code = "-- .- .--- ..-",
		hint = "Kata semangat Pramuka untuk terus melangkah ke depan!",
		answer = "MAJU",
	}),
	table.freeze({
		code = "... .. .- .--.",
		hint = "Aba-aba siaga saat berbaris rapi di lapangan!",
		answer = "SIAP",
	}),
})

local ScoutSportService = {}

local promptConns: { RBXScriptConnection } = {}
local connectedPrompts: { [ProximityPrompt]: boolean } = {}
local unsubscribeSchedule: (() -> ())? = nil

local cachedEconomyService: EconomyServiceLike? = nil
local cachedReportService: ReportServiceLike? = nil
local cachedPropsBuilder: ActivityPropsBuilderLike? = nil
local cachedActivityFolder: Instance? = nil

local function makeErrorResult(message: string): Types.ActivityRewardResult
	return {
		ok = false,
		message = message,
		coinsAdded = 0,
		starsAdded = 0,
		totalCoins = 0,
		totalStars = 0,
	}
end

local function trimString(value: string): string
	local trimmed = string.gsub(value, "^%s*(.-)%s*$", "%1")
	return trimmed
end

local function safeRequireModule(moduleInst: Instance?, label: string): any
	if moduleInst == nil or not moduleInst:IsA("ModuleScript") then
		return nil
	end

	local ok, loaded = pcall(require, moduleInst)
	if not ok or type(loaded) ~= "table" then
		warn(string.format("[ScoutSportService] Failed to require %s: %s", label, tostring(loaded)))
		return nil
	end

	return loaded
end

local function safeRequireSibling(moduleName: string): any
	local parent = script.Parent
	if parent == nil then
		return nil
	end
	return safeRequireModule(parent:FindFirstChild(moduleName), moduleName)
end

local function getEconomyService(): EconomyServiceLike?
	if cachedEconomyService ~= nil then
		return cachedEconomyService
	end

	local loaded = safeRequireSibling("EconomyService")
	if loaded ~= nil and type(loaded.awardActivity) == "function" then
		cachedEconomyService = loaded :: EconomyServiceLike
		return cachedEconomyService
	end

	return nil
end

local function getReportService(): ReportServiceLike?
	if cachedReportService ~= nil then
		return cachedReportService
	end

	local loaded = safeRequireSibling("ReportService")
	if loaded ~= nil then
		cachedReportService = loaded :: ReportServiceLike
		return cachedReportService
	end

	return nil
end

local function getActivityPropsBuilder(): ActivityPropsBuilderLike?
	if cachedPropsBuilder ~= nil then
		return cachedPropsBuilder
	end

	local servicesFolder = script.Parent
	local serverFolder = if servicesFolder ~= nil then servicesFolder.Parent else nil
	local mapBuilderFolder = if serverFolder ~= nil
		then serverFolder:FindFirstChild("MapBuilder")
		else nil
	local builderInst = if mapBuilderFolder ~= nil
		then mapBuilderFolder:FindFirstChild("ActivityPropsBuilder")
		else nil

	local loaded = safeRequireModule(builderInst, "ActivityPropsBuilder")
	if loaded ~= nil and type(loaded.setActiveOwner) == "function" then
		cachedPropsBuilder = loaded :: ActivityPropsBuilderLike
		return cachedPropsBuilder
	end

	return nil
end

local function applyCourtyardOwner(activityFolder: Instance?, owner: Types.CourtyardOwner): ()
	if activityFolder == nil then
		return
	end

	local propsBuilder = getActivityPropsBuilder()
	if propsBuilder == nil then
		return
	end

	local ok, err = pcall(propsBuilder.setActiveOwner, activityFolder, owner)
	if not ok then
		warn(
			string.format(
				"[ScoutSportService] ActivityPropsBuilder.setActiveOwner failed: %s",
				tostring(err)
			)
		)
	end
end

local function connectPromptsInContainer(container: Instance?): ()
	if container == nil then
		return
	end

	for _, desc in ipairs(container:GetDescendants()) do
		if desc:IsA("ProximityPrompt") and not connectedPrompts[desc] then
			local activityId: ActivityId? = nil
			if desc.Name == SPORT_PROMPT_NAME then
				activityId = "olahraga"
			elseif desc.Name == SCOUT_PROMPT_NAME then
				activityId = "pramuka"
			end

			if activityId ~= nil then
				local boundActivityId = activityId
				connectedPrompts[desc] = true
				local conn = desc.Triggered:Connect(function(player: Player)
					ScoutSportService.participate(player, boundActivityId)
				end)
				table.insert(promptConns, conn)
			end
		end
	end
end

local function parseActivityId(raw: any): ActivityId?
	if type(raw) ~= "string" then
		return nil
	end
	local clean = string.lower(trimString(raw))
	if clean == "olahraga" then
		return "olahraga"
	elseif clean == "pramuka" then
		return "pramuka"
	end
	return nil
end

local function matchMorseAnswer(extra: any): string?
	local candidateAnswer: string? = nil
	local expectedCode: string? = nil

	if type(extra) == "string" then
		candidateAnswer = extra
	elseif type(extra) == "table" then
		if type(extra.answer) == "string" then
			candidateAnswer = extra.answer
		elseif type(extra.morseAnswer) == "string" then
			candidateAnswer = extra.morseAnswer
		end
		if type(extra.code) == "string" then
			expectedCode = trimString(extra.code)
		end
	end

	if candidateAnswer == nil then
		return nil
	end

	local normalized = string.upper(trimString(candidateAnswer))
	if #normalized == 0 then
		return nil
	end

	for _, entry in ipairs(MORSE_CHALLENGES) do
		if expectedCode ~= nil and #expectedCode > 0 then
			if entry.code == expectedCode and entry.answer == normalized then
				return entry.answer
			end
		elseif entry.answer == normalized then
			return entry.answer
		end
	end

	return nil
end

local function recordActivityBadge(userId: number, badgeId: string): ()
	local reportService = getReportService()
	if reportService == nil then
		return
	end
	local recordFn = reportService.recordSchoolActivityBadge
	if type(recordFn) ~= "function" then
		return
	end

	local ok, err = pcall(recordFn, userId, badgeId)
	if not ok then
		warn(
			string.format(
				"[ScoutSportService] recordSchoolActivityBadge(%s) failed: %s",
				badgeId,
				tostring(err)
			)
		)
	end
end

local function awardClubPoints(userId: number, points: number, reason: string): ()
	local clubService = safeRequireSibling("ClubService")
	if clubService ~= nil and type(clubService.addPoints) == "function" then
		local ok, err = pcall(clubService.addPoints, userId, points, reason)
		if not ok then
			warn(
				string.format(
					"[ScoutSportService] ClubService.addPoints(%s) failed: %s",
					reason,
					tostring(err)
				)
			)
		end
	end
end

local function recordQuestEvent(userId: number, eventType: string, filterValue: string): ()
	local questService = safeRequireSibling("QuestService")
	if questService ~= nil and type(questService.recordEvent) == "function" then
		local ok, err = pcall(questService.recordEvent, userId, eventType, filterValue, 1)
		if not ok then
			warn(
				string.format(
					"[ScoutSportService] QuestService.recordEvent(%s) failed: %s",
					eventType,
					tostring(err)
				)
			)
		end
	end
end

function ScoutSportService.getMorseChallenge(): MorseChallenge
	local index = math.random(1, #MORSE_CHALLENGES)
	local picked = MORSE_CHALLENGES[index]
	return {
		code = picked.code,
		hint = picked.hint,
		answer = picked.answer,
	}
end

function ScoutSportService.participate(
	player: Player,
	activityId: string,
	extra: any?
): Types.ActivityRewardResult
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return makeErrorResult("Pemain tidak valid.")
	end

	local parsedId = parseActivityId(activityId)
	if parsedId == nil then
		return makeErrorResult("Aktivitas olahraga/pramuka tidak dikenali.")
	end

	local economy = getEconomyService()
	if economy == nil then
		return makeErrorResult("Layanan ekonomi belum tersedia.")
	end

	local userId = player.UserId
	if parsedId == "olahraga" then
		local ok, rawResult = pcall(
			economy.awardActivity,
			userId,
			"olahraga",
			OLAHRAGA_COINS,
			OLAHRAGA_STARS,
			OLAHRAGA_COOLDOWN_SECONDS
		)
		if not ok or type(rawResult) ~= "table" then
			warn(
				string.format(
					"[ScoutSportService] awardActivity(olahraga) failed: %s",
					tostring(rawResult)
				)
			)
			return makeErrorResult("Gagal memberikan hadiah olahraga.")
		end

		local result = rawResult :: Types.ActivityRewardResult
		if result.ok then
			recordActivityBadge(userId, OLAHRAGA_BADGE_ID)
			awardClubPoints(userId, 12, "sport_activity")
			recordQuestEvent(userId, "sport", "olahraga")
			local msg = FITNESS_MESSAGES[math.random(1, #FITNESS_MESSAGES)]
			return {
				ok = true,
				message = msg,
				coinsAdded = result.coinsAdded,
				starsAdded = result.starsAdded,
				totalCoins = result.totalCoins,
				totalStars = result.totalStars,
			}
		end

		return result
	end

	-- Pramuka
	local ok, rawResult = pcall(
		economy.awardActivity,
		userId,
		"pramuka",
		PRAMUKA_COINS,
		PRAMUKA_STARS,
		PRAMUKA_COOLDOWN_SECONDS
	)
	if not ok or type(rawResult) ~= "table" then
		warn(
			string.format(
				"[ScoutSportService] awardActivity(pramuka) failed: %s",
				tostring(rawResult)
			)
		)
		return makeErrorResult("Gagal memberikan hadiah pramuka.")
	end

	local result = rawResult :: Types.ActivityRewardResult
	if result.ok then
		recordActivityBadge(userId, PRAMUKA_BADGE_ID)
		awardClubPoints(userId, 12, "scout_activity")
		recordQuestEvent(userId, "scout", "pramuka")
		local matchedAnswer = matchMorseAnswer(extra)
		local message = if matchedAnswer ~= nil
			then string.format(
				"Salam Pramuka! Hebat, jawaban sandi Morse '%s' kamu tepat sekali! (+15 Koin, +2 Bintang Disiplin).",
				matchedAnswer
			)
			else "Salam Pramuka! Latihan Pramuka Siaga berjalan tertib dan penuh semangat! (+15 Koin, +2 Bintang Disiplin)."

		return {
			ok = true,
			message = message,
			coinsAdded = result.coinsAdded,
			starsAdded = result.starsAdded,
			totalCoins = result.totalCoins,
			totalStars = result.totalStars,
		}
	end

	return result
end

function ScoutSportService.triggerPropsSwap(owner: Types.CourtyardOwner): ()
	if owner ~= "none" and owner ~= "upacara" and owner ~= "olahraga" and owner ~= "pramuka" then
		return
	end
	applyCourtyardOwner(cachedActivityFolder, owner)
end

function ScoutSportService.stop(): ()
	for _, conn in ipairs(promptConns) do
		conn:Disconnect()
	end
	table.clear(promptConns)
	table.clear(connectedPrompts)

	if unsubscribeSchedule ~= nil then
		local unsub = unsubscribeSchedule
		unsubscribeSchedule = nil
		pcall(unsub)
	end

	cachedActivityFolder = nil
end

function ScoutSportService.start(mapRoot: Folder): ()
	ScoutSportService.stop()

	if typeof(mapRoot) ~= "Instance" then
		return
	end

	local activityFolder = mapRoot:FindFirstChild(ACTIVITY_SLOT_PROPS_NAME)
	cachedActivityFolder = activityFolder
	local scheduleService = safeRequireSibling("SchoolScheduleService") :: ScheduleServiceLike?

	if scheduleService ~= nil then
		if type(scheduleService.getState) == "function" then
			local ok, state = pcall(scheduleService.getState)
			if ok and type(state) == "table" and type(state.courtyardOwner) == "string" then
				applyCourtyardOwner(activityFolder, state.courtyardOwner :: Types.CourtyardOwner)
			end
		elseif type(scheduleService.getCourtyardOwner) == "function" then
			local ok, owner = pcall(scheduleService.getCourtyardOwner)
			if ok and type(owner) == "string" then
				applyCourtyardOwner(activityFolder, owner :: Types.CourtyardOwner)
			end
		end

		if type(scheduleService.onSlotChanged) == "function" then
			local ok, unsub = pcall(
				scheduleService.onSlotChanged,
				function(state: Types.ScheduleState)
					if type(state) == "table" and type(state.courtyardOwner) == "string" then
						applyCourtyardOwner(
							activityFolder,
							state.courtyardOwner :: Types.CourtyardOwner
						)
					end
				end
			)
			if ok and type(unsub) == "function" then
				unsubscribeSchedule = unsub
			else
				warn(
					string.format(
						"[ScoutSportService] Failed to subscribe to SchoolScheduleService: %s",
						tostring(unsub)
					)
				)
			end
		end
	end

	connectPromptsInContainer(activityFolder)
	connectPromptsInContainer(ServerStorage:FindFirstChild(ACTIVITY_PROPS_STASH_NAME))
end

return ScoutSportService
