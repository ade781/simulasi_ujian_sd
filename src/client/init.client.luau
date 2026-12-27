--!strict

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

local AudioController = require(script:WaitForChild("AudioController"))
local ExamUI = require(script:WaitForChild("ExamUI"))
local ReportUI = require(script:WaitForChild("ReportUI"))

local player = Players.LocalPlayer
local remotes = Remotes.waitForAll()

local cachedCatalog: { Types.ExamCatalogEntry } = {}
local currentSeat: Seat? = nil
local isExamActive = false
local isOpeningExam = false

local function getHumanoid(): Humanoid?
	local char = player.Character
	if not char then
		return nil
	end
	return char:FindFirstChildOfClass("Humanoid")
end

local function standUpFromSeat()
	local hum = getHumanoid()
	if hum and hum.SeatPart ~= nil then
		hum.Sit = false
	end
	currentSeat = nil
end

local function fetchCatalog(gradeFilter: number?): { Types.ExamCatalogEntry }
	local ok, result = pcall(function()
		return remotes.GetExamCatalog:InvokeServer(gradeFilter)
	end)
	if ok and type(result) == "table" then
		cachedCatalog = result :: { Types.ExamCatalogEntry }
	else
		ExamUI.showToast("Gagal memuat daftar soal.", true)
	end
	return cachedCatalog
end

local function fetchReport(): Types.PlayerSaveData?
	local ok, result = pcall(function()
		return remotes.GetReport:InvokeServer()
	end)
	if ok and type(result) == "table" then
		return result :: Types.PlayerSaveData
	end
	return nil
end

local function openReportModal(initialTab: ("report" | "stickers" | "settings")?)
	local data = fetchReport()
	if not data then
		ExamUI.showToast("Gagal memuat data rapor.", true)
		return
	end
	if data.preferences then
		AudioController.setVolume(data.preferences.audioVolume)
		ExamUI.setTextScale(data.preferences.textScale)
	end
	ReportUI.open(data, initialTab)
end

-- Initialize Audio
AudioController.init(Config.DEFAULT_PREFERENCES.audioVolume)

-- Initialize ReportUI
ReportUI.init({
	onOpenReport = function()
		openReportModal(nil)
	end,
	onSavePreferences = function(prefs: Types.PlayerPreferences)
		local ok, savedOk, savedPrefs = pcall(function()
			return remotes.SavePreferences:InvokeServer(prefs)
		end)
		if ok and savedOk and type(savedPrefs) == "table" then
			local p = savedPrefs :: Types.PlayerPreferences
			AudioController.setVolume(p.audioVolume)
			ExamUI.setTextScale(p.textScale)
			ExamUI.showToast("Pengaturan tersimpan.", false)
		else
			ExamUI.showToast("Gagal menyimpan pengaturan.", true)
		end
	end,
})

-- Initialize ExamUI
ExamUI.init({
	onStartExam = function(req: Types.ExamRequest)
		if isOpeningExam then
			return
		end
		isOpeningExam = true
		local ok, success, payload = pcall(function()
			return remotes.StartExam:InvokeServer(req)
		end)
		isOpeningExam = false

		if not ok then
			ExamUI.showToast("Terjadi kesalahan koneksi saat memulai ujian.", true)
			return
		end
		if not success then
			ExamUI.showToast(tostring(payload or "Paket soal tidak tersedia."), true)
			return
		end

		isExamActive = true
		ReportUI.setHudVisible(false)
		AudioController.playBell("start")
		AudioController.setFanActive(true)
		ExamUI.openSession(payload :: Types.ExamSessionPayload)
	end,
	onSubmitExam = function(sessionId: string, answers: { [string]: number })
		local ok, success, result = pcall(function()
			return remotes.SubmitExam:InvokeServer(sessionId, answers)
		end)
		if not ok then
			ExamUI.showToast("Koneksi terputus saat mengumpulkan jawaban.", true)
			return
		end
		if not success then
			ExamUI.showToast(tostring(result or "Gagal mengumpulkan jawaban."), true)
			return
		end

		isExamActive = false
		AudioController.playBell("end")
		ExamUI.showResult(result :: Types.ExamResultPayload)
	end,
	onClose = function()
		isExamActive = false
		AudioController.setFanActive(false)
		ReportUI.setHudVisible(true)
		standUpFromSeat()
	end,
	onOpenReport = function()
		ExamUI.closeAll()
		isExamActive = false
		AudioController.setFanActive(false)
		ReportUI.setHudVisible(true)
		standUpFromSeat()
		openReportModal("report")
	end,
})

-- Sync saved preferences on join
task.spawn(function()
	local data = fetchReport()
	if data and data.preferences then
		AudioController.setVolume(data.preferences.audioVolume)
		ExamUI.setTextScale(data.preferences.textScale)
	end
end)

-- Proctor greetings & bell notifications from server
remotes.ExamNotice.OnClientEvent:Connect(function(payload: any)
	if type(payload) == "string" then
		ExamUI.showProctorNotice(payload)
	elseif type(payload) == "table" and type(payload.message) == "string" then
		ExamUI.showProctorNotice(payload.message)
	end
end)

-- Handle ProximityPrompts for Exam desks & Report boards
ProximityPromptService.PromptTriggered:Connect(
	function(prompt: ProximityPrompt, triggerPlayer: Player)
		if triggerPlayer ~= player then
			return
		end

		if prompt.Name == "ReportPrompt" then
			if not isExamActive then
				AudioController.playSfx("ui_click")
				openReportModal("report")
			end
			return
		end

		if prompt.Name == "ExamPrompt" then
			if ExamUI.isOpen() or isOpeningExam then
				return
			end
			local seat = prompt.Parent
			local grade = nil
			if seat and seat:IsA("Seat") then
				grade = seat:GetAttribute("Grade")
				local hum = getHumanoid()
				if hum then
					seat:Sit(hum)
					currentSeat = seat
				end
			end
			if type(grade) ~= "number" then
				grade = prompt:GetAttribute("Grade")
			end
			if type(grade) ~= "number" then
				grade = 1
			end

			AudioController.playSfx("ui_click")
			AudioController.setFanActive(true)
			ReportUI.close()
			ReportUI.setHudVisible(false)

			local catalog = fetchCatalog(grade)
			ExamUI.setCatalog(catalog)
			ExamUI.openPicker(grade, catalog)
		end
	end
)

-- Handle player standing up manually while picker is open
local function watchCharacter(char: Model)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	hum.Seated:Connect(function(isSeated: boolean, _seatPart: BasePart?)
		if not isSeated and currentSeat ~= nil and not isExamActive then
			currentSeat = nil
		end
	end)
end

if player.Character then
	task.spawn(watchCharacter, player.Character)
end
player.CharacterAdded:Connect(watchCharacter)

-- Gently spin classroom & library ceiling fans (single lightweight loop)
task.spawn(function()
	local mapRoot = Workspace:WaitForChild("SDNCimponMap", 30)
	if not mapRoot then
		return
	end
	local fans: { BasePart } = {}
	for _, desc in ipairs(mapRoot:GetDescendants()) do
		if desc:IsA("BasePart") and desc.Name == "CeilingFanBlade" then
			table.insert(fans, desc)
		end
	end
	if #fans == 0 then
		return
	end
	RunService.Heartbeat:Connect(function(dt: number)
		local delta = CFrame.Angles(0, dt * 3.2, 0)
		for _, blade in ipairs(fans) do
			if blade.Parent then
				blade.CFrame = blade.CFrame * delta
			end
		end
	end)
end)

print(string.format("[Client] %s — %s ready", Config.GAME_TITLE, Config.SCHOOL_NAME))
