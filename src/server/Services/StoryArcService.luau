--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))

export type Vec3M = {
	x: number,
	y: number,
	z: number,
}

export type CameraHint = {
	posM: Vec3M,
	lookAtM: Vec3M,
	durationSec: number,
}

export type ChapterDef = {
	chapter: number,
	title: string,
	focus: string,
	summary: string,
	cameraHint: CameraHint?,
}

export type ChapterProgress = {
	chapter: number,
	title: string,
	focus: string,
	summary: string,
	cameraHint: CameraHint?,
	questIds: { string },
	completedQuests: number,
	totalQuests: number,
	unlocked: boolean,
	completed: boolean,
}

export type StoryStatePayload = {
	arcTitle: string,
	currentChapter: number,
	totalChapters: number,
	completedQuests: number,
	totalQuests: number,
	allCompleted: boolean,
	finaleBadgeId: string,
	finaleTitleId: string,
	chapters: { ChapterProgress },
}

local ARC_TITLE = "Main Story Arc Dusun Cimpon"
local FINALE_ID = "penjaga_dusun_cimpon"

-- Data-only camera hints; client keeps player controls unlocked during optional pan.
local CHAPTER_DEFS: { ChapterDef } = {
	{
		chapter = 1,
		title = "Pagi Ceria di SDN Cimpon",
		focus = "gerbang_sd",
		summary = "Menyambut pagi di gerbang utama, menyapa guru, dan ujian perdana.",
		cameraHint = {
			posM = { x = 10.0, y = 4.2, z = -0.3 },
			lookAtM = { x = -0.28, y = 2.0, z = -0.29 },
			durationSec = 2.5,
		},
	},
	{
		chapter = 2,
		title = "Perpustakaan & Kantin Tunas Ilmu",
		focus = "perpustakaan",
		summary = "Membaca buku di Perpustakaan Tunas Ilmu dan istirahat sehat di kantin.",
		cameraHint = {
			posM = { x = 3.5, y = 4.0, z = 16.43 },
			lookAtM = { x = -6.29, y = 2.2, z = 16.43 },
			durationSec = 2.5,
		},
	},
	{
		chapter = 3,
		title = "Ibadah & Masjid Darussalam",
		focus = "masjid_darussalam",
		summary = "Mengikuti upacara, olahraga sportif, dan ibadah di Masjid Darussalam.",
		cameraHint = {
			posM = { x = 72.0, y = 7.5, z = 44.05 },
			lookAtM = { x = 55.55, y = 4.8, z = 44.05 },
			durationSec = 2.5,
		},
	},
	{
		chapter = 4,
		title = "Proyek Toko Mbak Sati",
		focus = "toko_mbak_sati",
		summary = "Toko Mbak Sati sedang dalam pembangunan (pagar seng proyek utuh).",
		cameraHint = {
			posM = { x = 73.4, y = 5.5, z = 101.0 },
			lookAtM = { x = 73.4, y = 2.2, z = 85.65 },
			durationSec = 2.5,
		},
	},
	{
		chapter = 5,
		title = "Nana Pancing & Penjaga Cimpon",
		focus = "nana_pancing",
		summary = "Menyambangi Nana Pancing dan menuntaskan peran sebagai Penjaga Dusun Cimpon.",
		cameraHint = {
			posM = { x = 98.0, y = 4.8, z = 101.0 },
			lookAtM = { x = 98.0, y = 2.1, z = 87.5 },
			durationSec = 2.5,
		},
	},
}

local TOTAL_CHAPTERS = #CHAPTER_DEFS

local started = false

local serviceCache: { [string]: any } = {}
local serviceLoadWarned: { [string]: boolean } = {}
local lastSavedChapterByUser: { [number]: number } = {}
local finaleGrantedByUser: { [number]: boolean } = {}

local StoryArcService = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) < math.huge
end

local function sanitizeUserId(userId: any): number?
	if not isFiniteNumber(userId) then
		return nil
	end
	local uid = math.floor(userId)
	if uid == 0 then
		return nil
	end
	return uid
end

local function getSiblingService(name: string): any?
	local cached = serviceCache[name]
	if cached ~= nil then
		return cached
	end

	local parent = script.Parent
	if parent == nil then
		return nil
	end

	local module = parent:FindFirstChild(name)
	if module == nil or not module:IsA("ModuleScript") then
		return nil
	end

	local ok, result = pcall(require, module)
	if ok and type(result) == "table" then
		serviceCache[name] = result
		return result
	end

	if not serviceLoadWarned[name] then
		serviceLoadWarned[name] = true
		warn(string.format("[StoryArcService] Gagal memuat %s: %s", name, tostring(result)))
	end
	return nil
end

local function cloneCameraHint(hint: CameraHint?): CameraHint?
	if hint == nil then
		return nil
	end
	return {
		posM = {
			x = hint.posM.x,
			y = hint.posM.y,
			z = hint.posM.z,
		},
		lookAtM = {
			x = hint.lookAtM.x,
			y = hint.lookAtM.y,
			z = hint.lookAtM.z,
		},
		durationSec = hint.durationSec,
	}
end

local function fetchStoryQuestData(
	userId: number
): ({ Types.QuestDef }, { [string]: Types.QuestState })
	local questService = getSiblingService("QuestService")
	if questService == nil or type(questService.getQuestStates) ~= "function" then
		return {}, {}
	end

	local ok, payload = pcall(questService.getQuestStates, userId)
	if not ok or type(payload) ~= "table" then
		warn(
			string.format(
				"[StoryArcService] getQuestStates gagal userId=%d: %s",
				userId,
				tostring(payload)
			)
		)
		return {}, {}
	end

	local defs = if type(payload.defs) == "table" then payload.defs else {}
	local states = if type(payload.states) == "table" then payload.states else {}
	return defs, states
end

local function computeStoryState(userId: number): StoryStatePayload
	local defs, states = fetchStoryQuestData(userId)

	local questIdsByChapter: { [number]: { string } } = {}
	local completedByChapter: { [number]: number } = {}
	for i = 1, TOTAL_CHAPTERS do
		questIdsByChapter[i] = {}
		completedByChapter[i] = 0
	end

	local totalStoryQuests = 0
	local completedStoryQuests = 0

	for _, def in ipairs(defs) do
		if type(def) == "table" and def.kind == "story" and type(def.id) == "string" then
			local rawChapter = if isFiniteNumber(def.chapter)
				then math.floor(def.chapter :: number)
				else 1
			local chapterIndex = math.clamp(rawChapter, 1, TOTAL_CHAPTERS)
			table.insert(questIdsByChapter[chapterIndex], def.id)
			totalStoryQuests += 1

			local st = states[def.id]
			if type(st) == "table" and st.completed == true then
				completedByChapter[chapterIndex] += 1
				completedStoryQuests += 1
			end
		end
	end

	local chapters: { ChapterProgress } = {}
	local currentChapter = 1
	local foundIncomplete = false

	for i, def in ipairs(CHAPTER_DEFS) do
		local qIds = questIdsByChapter[i]
		local totalInChapter = #qIds
		local completedInChapter = completedByChapter[i]
		local chapterCompleted = totalInChapter > 0 and completedInChapter >= totalInChapter
		local prevCompleted = if i == 1 then true else chapters[i - 1].completed

		if not foundIncomplete and not chapterCompleted and totalStoryQuests > 0 then
			currentChapter = i
			foundIncomplete = true
		end

		table.insert(chapters, {
			chapter = def.chapter,
			title = def.title,
			focus = def.focus,
			summary = def.summary,
			cameraHint = cloneCameraHint(def.cameraHint),
			questIds = qIds,
			completedQuests = completedInChapter,
			totalQuests = totalInChapter,
			unlocked = prevCompleted,
			completed = chapterCompleted,
		})
	end

	local allCompleted = totalStoryQuests > 0 and completedStoryQuests >= totalStoryQuests
	if allCompleted then
		currentChapter = TOTAL_CHAPTERS
	end

	return {
		arcTitle = ARC_TITLE,
		currentChapter = currentChapter,
		totalChapters = TOTAL_CHAPTERS,
		completedQuests = completedStoryQuests,
		totalQuests = totalStoryQuests,
		allCompleted = allCompleted,
		finaleBadgeId = FINALE_ID,
		finaleTitleId = FINALE_ID,
		chapters = chapters,
	}
end

local function grantFinaleRewards(userId: number): ()
	if finaleGrantedByUser[userId] == true then
		return
	end

	local titleDone = false
	local progression = getSiblingService("ProgressionService")
	if progression ~= nil and type(progression.unlockTitle) == "function" then
		local ok, err = pcall(progression.unlockTitle, userId, FINALE_ID)
		if ok then
			titleDone = true
		else
			warn(
				string.format(
					"[StoryArcService] unlockTitle gagal userId=%d: %s",
					userId,
					tostring(err)
				)
			)
		end
	end

	local badgeDone = false
	local report = getSiblingService("ReportService")
	if report ~= nil and type(report.recordSchoolActivityBadge) == "function" then
		local ok, err = pcall(report.recordSchoolActivityBadge, userId, FINALE_ID)
		if ok then
			badgeDone = true
		else
			warn(
				string.format(
					"[StoryArcService] recordSchoolActivityBadge gagal userId=%d: %s",
					userId,
					tostring(err)
				)
			)
		end
	end

	-- Only cache idempotency when both sibling services succeeded; allows retry if loaded late.
	if titleDone and badgeDone then
		finaleGrantedByUser[userId] = true
	end
end

local function persistStoryChapter(userId: number, chapter: number): ()
	local safeChapter = math.clamp(math.floor(chapter), 1, TOTAL_CHAPTERS)
	local cached = lastSavedChapterByUser[userId]
	if cached ~= nil and cached >= safeChapter then
		return
	end

	local dp = getSiblingService("DataPersistenceService")
	if dp == nil or type(dp.updateProfileV2) ~= "function" then
		return
	end

	local ok, updatedOk, result = pcall(
		dp.updateProfileV2,
		userId,
		function(profile: Types.ProfileV2): Types.ProfileV2
			local existing = if isFiniteNumber(profile.storyChapter)
				then math.floor(profile.storyChapter)
				else 1
			if existing >= safeChapter then
				return profile
			end
			profile.storyChapter = safeChapter
			profile.updatedAt = os.time()
			return profile
		end
	)

	if ok and updatedOk == true then
		lastSavedChapterByUser[userId] = safeChapter
	elseif not ok then
		warn(
			string.format(
				"[StoryArcService] updateProfileV2 gagal userId=%d: %s",
				userId,
				tostring(updatedOk)
			)
		)
	elseif result == nil then
		warn(string.format("[StoryArcService] updateProfileV2 kosong userId=%d", userId))
	end
end

function StoryArcService.start(): ()
	if started then
		return
	end
	started = true

	Players.PlayerRemoving:Connect(function(player: Player)
		local uid = player.UserId
		lastSavedChapterByUser[uid] = nil
		finaleGrantedByUser[uid] = nil
	end)
end

function StoryArcService.getStoryState(userId: number): StoryStatePayload
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return computeStoryState(0)
	end
	return computeStoryState(safeUserId)
end

function StoryArcService.onQuestProgressUpdated(userId: number): ()
	local safeUserId = sanitizeUserId(userId)
	if safeUserId == nil then
		return
	end

	local state = computeStoryState(safeUserId)
	if state.totalQuests == 0 then
		return
	end

	persistStoryChapter(safeUserId, state.currentChapter)

	if state.allCompleted then
		grantFinaleRewards(safeUserId)
	end
end

return StoryArcService
