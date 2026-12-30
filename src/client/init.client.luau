--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))

local AudioController = require(script:WaitForChild("AudioController"))
local BookReaderUI = require(script:WaitForChild("BookReaderUI"))
local ExamUI = require(script:WaitForChild("ExamUI"))
local PosterViewerUI = require(script:WaitForChild("PosterViewerUI"))
local RemoteInvokeHelper = require(script:WaitForChild("RemoteInvokeHelper"))
local ReportUI = require(script:WaitForChild("ReportUI"))

-- shortcut: RemoteInvokeHelper.invokeWithTimeout only returns 1 value;
-- keep this small multi-return wrapper for 2-value exam/prefs remotes.
local function invokePairWithTimeout(
	rf: RemoteFunction,
	timeoutSec: number,
	...: any
): (boolean, any, any)
	local args = table.pack(...)
	local deadline = os.clock() + timeoutSec
	local completed = false
	local timedOut = false
	local callOk = false
	local first: any = nil
	local second: any = nil

	task.spawn(function()
		local ok, r1, r2 = pcall(function()
			return rf:InvokeServer(table.unpack(args, 1, args.n))
		end)
		if timedOut then
			return
		end
		callOk = ok
		first = r1
		second = r2
		completed = true
	end)

	while not completed and os.clock() < deadline do
		task.wait(0.05)
	end
	if not completed then
		timedOut = true
		return false, "timeout", nil
	end
	return callOk, first, second
end

local player = Players.LocalPlayer
local remotes = Remotes.waitForAll()

local cachedCatalog: { Types.ExamCatalogEntry } = {}
local currentSeat: Seat? = nil
local isExamActive = false
local isOpeningExam = false
local isLoadingExamCatalog = false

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
	local ok, result = RemoteInvokeHelper.invokeWithTimeout(
		remotes.GetExamCatalog,
		10,
		gradeFilter
	)
	if ok and type(result) == "table" then
		cachedCatalog = result :: { Types.ExamCatalogEntry }
	else
		ExamUI.showToast("Gagal memuat daftar soal.", true)
	end
	return cachedCatalog
end

local function fetchReport(): Types.PlayerSaveData?
	local ok, result = RemoteInvokeHelper.invokeWithTimeout(remotes.GetReport, 10)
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
		BookReaderUI.setTextScale(data.preferences.textScale)
	end
	ReportUI.open(data, initialTab)
end

-- Initialize Audio
AudioController.init(Config.DEFAULT_PREFERENCES.audioVolume)
local startVillageAmbience = (AudioController :: any).startVillageAmbience
if type(startVillageAmbience) == "function" then
	local ok, err = pcall(startVillageAmbience)
	if not ok then
		warn("[Client] Failed to start village ambience: " .. tostring(err))
	end
end

-- Lightweight auto-fading bottom toast for landmark/NPC inspection (no BlurEffect)
local infoToastLabel: TextLabel? = nil
local infoToastToken = 0
local activeFadeTween: Tween? = nil

local function getInfoToastLabel(): TextLabel
	if infoToastLabel and infoToastLabel.Parent then
		return infoToastLabel
	end
	local playerGui = player:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "InfoToastGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 15
	gui.IgnoreGuiInset = false
	gui.Parent = playerGui

	local label = Instance.new("TextLabel")
	label.Name = "InfoToastPill"
	label.AnchorPoint = Vector2.new(0.5, 1)
	label.Position = UDim2.new(0.5, 0, 1, -98)
	label.Size = UDim2.fromScale(0.92, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundColor3 = Color3.fromRGB(24, 30, 38)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.fromRGB(248, 250, 252)
	label.TextTransparency = 1
	label.TextSize = 16
	label.Font = Enum.Font.GothamMedium
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.Visible = false
	label.Parent = gui

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MaxSize = Vector2.new(460, 120)
	sizeConstraint.Parent = label

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = label

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 10)
	padding.PaddingBottom = UDim.new(0, 10)
	padding.PaddingLeft = UDim.new(0, 18)
	padding.PaddingRight = UDim.new(0, 18)
	padding.Parent = label

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(255, 255, 255)
	stroke.Transparency = 0.85
	stroke.Thickness = 1
	stroke.Parent = label

	infoToastLabel = label
	return label
end

local function showInfoToast(message: string)
	local label = getInfoToastLabel()
	infoToastToken += 1
	local token = infoToastToken

	if activeFadeTween then
		activeFadeTween:Cancel()
		activeFadeTween = nil
	end

	label.Text = message
	label.Visible = true
	label.BackgroundTransparency = 0.14
	label.TextTransparency = 0

	task.delay(4, function()
		if token ~= infoToastToken or not label.Parent then
			return
		end
		local fade = TweenService:Create(
			label,
			TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				BackgroundTransparency = 1,
				TextTransparency = 1,
			}
		)
		activeFadeTween = fade
		fade.Completed:Connect(function()
			if token == infoToastToken and label.Parent then
				label.Visible = false
			end
		end)
		fade:Play()
	end)
end

-- Initialize ReportUI, BookReaderUI & PosterViewerUI
BookReaderUI.init()
PosterViewerUI.init()

-- Safely require & initialize MinimapUI (optional module in Phase 9)
local minimapUiRef: any = nil
local batchV4HudGui: ScreenGui? = nil
local fishingUI: any = nil
local clubUI: any = nil
local miniGameUI: any = nil
local npcRoutineUI: any = nil
local farmUI: any = nil
local koperasiUI: any = nil
local kitchenUI: any = nil
local deliveryUI: any = nil
local playgroundUI: any = nil
local npcMemoryUI: any = nil
local newspaperUI: any = nil
local villageDramaUI: any = nil
local villageMailUI: any = nil

local function closeV5Modals(): ()
	for _, mod in ipairs({
		fishingUI,
		clubUI,
		miniGameUI,
		npcRoutineUI,
		farmUI,
		koperasiUI,
		kitchenUI,
		deliveryUI,
		playgroundUI,
		npcMemoryUI,
		newspaperUI,
		villageDramaUI,
		villageMailUI,
	}) do
		if type(mod) == "table" and type(mod.close) == "function" then
			pcall(mod.close)
		end
	end
end

local function setAllHudVisible(visible: boolean): ()
	ReportUI.setHudVisible(visible)
	if type(minimapUiRef) == "table" and type(minimapUiRef.setVisible) == "function" then
		pcall(minimapUiRef.setVisible, visible)
	end
	if batchV4HudGui and batchV4HudGui.Parent then
		batchV4HudGui.Enabled = visible
	end
	if not visible then
		closeV5Modals()
	end
end

local minimapModule = script:FindFirstChild("MinimapUI")
if minimapModule and minimapModule:IsA("ModuleScript") then
	local ok, minimapUi = pcall(require, minimapModule)
	if ok and type(minimapUi) == "table" and type((minimapUi :: any).init) == "function" then
		local initOk, initErr = pcall((minimapUi :: any).init)
		if initOk then
			minimapUiRef = minimapUi
		else
			warn("[Client] Failed to initialize MinimapUI: " .. tostring(initErr))
		end
	elseif not ok then
		warn("[Client] Failed to require MinimapUI: " .. tostring(minimapUi))
	end
end

-- Safely require & initialize Batch v3 UI modules (Phase 9)
local function initOptionalBatchV3UI(moduleName: string): any?
	local mod = script:FindFirstChild(moduleName)
	if not mod or not mod:IsA("ModuleScript") then
		return nil
	end
	local ok, loaded = pcall(require, mod)
	if not ok then
		warn("[Client] Failed to require " .. moduleName .. ": " .. tostring(loaded))
		return nil
	end
	if type(loaded) == "table" and type((loaded :: any).init) == "function" then
		local initOk, initErr = pcall((loaded :: any).init, remotes)
		if not initOk then
			warn("[Client] Failed to initialize " .. moduleName .. ": " .. tostring(initErr))
			return nil
		end
		return loaded
	end
	return nil
end

initOptionalBatchV3UI("SchoolScheduleUI")
local wardrobeCanteenUI: any = initOptionalBatchV3UI("WardrobeCanteenUI")
initOptionalBatchV3UI("ActivityMiniUI")

-- Safely require & initialize Batch v4 UI modules (Phase 9)
local function openOptionalModule(mod: any, ...: any): ()
	if type(mod) == "table" and type(mod.open) == "function" then
		local ok, err = pcall(mod.open, ...)
		if not ok then
			warn("[Client] Failed to open v4 UI module: " .. tostring(err))
		end
	end
end

local function closeOptionalModule(mod: any): ()
	if type(mod) == "table" and type(mod.close) == "function" then
		pcall(mod.close)
	end
end

local duelUI: any = nil
local tournamentUI: any = nil
local questTrackerUI: any = nil
local dialogUI: any = nil
local lockerUI: any = nil
local adaptivePracticeUI: any = nil

local function closeCompetingModals(): ()
	closeOptionalModule(dialogUI)
	closeOptionalModule(duelUI)
	closeOptionalModule(tournamentUI)
	closeOptionalModule(questTrackerUI)
	closeOptionalModule(lockerUI)
	closeOptionalModule(adaptivePracticeUI)
	closeOptionalModule(wardrobeCanteenUI)
	ReportUI.close()
	BookReaderUI.close()
	PosterViewerUI.close()
	closeV5Modals()
end

local v4UiOptions = {
	onSfx = AudioController.playSfx,
	playSfx = AudioController.playSfx,
	onOpenMemory = function(npcId: string?)
		closeCompetingModals()
		openOptionalModule(npcMemoryUI, npcId)
	end,
	onUiHint = function(hint: string, arg: any?)
		if hint == "duel" then
			openOptionalModule(duelUI)
		elseif hint == "tournament" then
			openOptionalModule(tournamentUI)
		elseif hint == "club" then
			closeCompetingModals()
			local clubId = if type(arg) == "string" and arg ~= "" then arg else nil
			openOptionalModule(clubUI, clubId)
		elseif hint == "npc_memory" then
			closeCompetingModals()
			local npcId = if type(arg) == "string" and arg ~= "" then arg else nil
			openOptionalModule(npcMemoryUI, npcId)
		elseif hint == "village_mail" then
			closeCompetingModals()
			local npcId = if type(arg) == "string" and arg ~= "" then arg else nil
			openOptionalModule(villageMailUI, npcId)
		elseif hint == "village_drama" then
			closeCompetingModals()
			openOptionalModule(villageDramaUI)
		elseif hint == "wardrobe" then
			closeOptionalModule(dialogUI)
			ReportUI.close()
			PosterViewerUI.close()
			openOptionalModule(wardrobeCanteenUI, "uniform")
		elseif hint == "locker" then
			closeOptionalModule(dialogUI)
			ReportUI.close()
			PosterViewerUI.close()
			openOptionalModule(lockerUI)
		elseif hint == "canteen" then
			closeOptionalModule(dialogUI)
			ReportUI.close()
			PosterViewerUI.close()
			openOptionalModule(wardrobeCanteenUI, "canteen")
		elseif hint == "library" then
			closeOptionalModule(dialogUI)
			ReportUI.close()
			PosterViewerUI.close()
			setAllHudVisible(false)
			BookReaderUI.open(nil)
		end
	end,
}

local function loadOptionalModule(moduleName: string, opts: any): any?
	local mod = script:FindFirstChild(moduleName)
	if not mod or not mod:IsA("ModuleScript") then
		return nil
	end
	local ok, loaded = pcall(require, mod)
	if not ok then
		warn("[Client] Failed to require " .. moduleName .. ": " .. tostring(loaded))
		return nil
	end
	if type(loaded) == "table" and type((loaded :: any).init) == "function" then
		local initOk, initErr = pcall((loaded :: any).init, remotes, opts)
		if not initOk then
			warn("[Client] Failed to initialize " .. moduleName .. ": " .. tostring(initErr))
			return nil
		end
		return loaded
	end
	return loaded
end

local function initOptionalBatchV4UI(moduleName: string): any?
	local mod = script:FindFirstChild(moduleName)
	if not mod or not mod:IsA("ModuleScript") then
		return nil
	end
	local ok, loaded = pcall(require, mod)
	if not ok then
		warn("[Client] Failed to require " .. moduleName .. ": " .. tostring(loaded))
		return nil
	end
	if type(loaded) == "table" and type((loaded :: any).init) == "function" then
		local initOk, initErr = pcall((loaded :: any).init, remotes, v4UiOptions)
		if not initOk then
			warn("[Client] Failed to initialize " .. moduleName .. ": " .. tostring(initErr))
			return nil
		end
		return loaded
	end
	return loaded
end

duelUI = initOptionalBatchV4UI("DuelUI")
tournamentUI = initOptionalBatchV4UI("TournamentUI")
questTrackerUI = initOptionalBatchV4UI("QuestTrackerUI")
dialogUI = initOptionalBatchV4UI("DialogUI")
lockerUI = initOptionalBatchV4UI("LockerUI")
adaptivePracticeUI = initOptionalBatchV4UI("AdaptivePracticeUI")

-- Batch v5 client modules (Phase 9)
local function applyWeatherToMinimap(state: any): ()
	if type(minimapUiRef) ~= "table" or type(minimapUiRef.setWeatherBadge) ~= "function" then
		return
	end
	if type(state) ~= "table" then
		return
	end
	local rawLabel = if type(state.label) == "string" and state.label ~= ""
		then state.label
		elseif type(state.id) == "string" and state.id ~= "" then state.id
		else "Cerah"
	pcall(minimapUiRef.setWeatherBadge, rawLabel, state.isRaining == true)
end

loadOptionalModule("WeatherClientFX", {
	onWeatherChanged = applyWeatherToMinimap,
})
fishingUI = loadOptionalModule("FishingUI", v4UiOptions)
clubUI = loadOptionalModule("ClubUI", v4UiOptions)
miniGameUI = loadOptionalModule("MiniGameUI", v4UiOptions)
npcRoutineUI = loadOptionalModule("NpcRoutineUI", v4UiOptions)

-- Batch v6 client modules (Phase 9)
farmUI = loadOptionalModule("FarmUI", v4UiOptions)
koperasiUI = loadOptionalModule("KoperasiUI", v4UiOptions)
kitchenUI = loadOptionalModule("KitchenUI", v4UiOptions)
deliveryUI = loadOptionalModule("DeliveryUI", v4UiOptions)
playgroundUI = loadOptionalModule("PlaygroundUI", v4UiOptions)

-- Batch v7 client modules (Phase 9)
npcMemoryUI = loadOptionalModule("NpcMemoryUI", v4UiOptions)
newspaperUI = loadOptionalModule("NewspaperUI", v4UiOptions)
villageDramaUI = loadOptionalModule("VillageDramaUI", v4UiOptions)
villageMailUI = loadOptionalModule("VillageMailUI", v4UiOptions)

-- Compact mobile-friendly bottom-center quick-action bar (Batch v4)
local function buildBatchV4HudBar(): ()
	local playerGui = player:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild("BatchV4HudGui")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "BatchV4HudGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 10
	gui.IgnoreGuiInset = false
	gui.Parent = playerGui
	batchV4HudGui = gui

	local bar = Instance.new("Frame")
	bar.Name = "QuickActionBar"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -10)
	bar.Size = UDim2.fromScale(0.92, 0.06)
	bar.BackgroundColor3 = SchoolPalette.UIv4.DarkBackdrop
	bar.BackgroundTransparency = 0.28
	bar.BorderSizePixel = 0
	bar.Parent = gui

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(280, 44)
	sizeConstraint.MaxSize = Vector2.new(440, 44)
	sizeConstraint.Parent = bar

	local barCorner = Instance.new("UICorner")
	barCorner.CornerRadius = UDim.new(1, 0)
	barCorner.Parent = bar

	local barStroke = Instance.new("UIStroke")
	barStroke.Color = SchoolPalette.UIv4.SlateMuted
	barStroke.Transparency = 0.55
	barStroke.Thickness = 1
	barStroke.Parent = bar

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0.08, 0)
	pad.PaddingBottom = UDim.new(0.08, 0)
	pad.PaddingLeft = UDim.new(0.015, 0)
	pad.PaddingRight = UDim.new(0.015, 0)
	pad.Parent = bar

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0.012, 0)
	layout.Parent = bar

	local actions: { { name: string, label: string, color: Color3, onClick: () -> () } } = {
		{
			name = "DuelBtn",
			label = "Duel",
			color = SchoolPalette.UIv4.PrimaryIndigo,
			onClick = function()
				openOptionalModule(duelUI)
			end,
		},
		{
			name = "TurnamenBtn",
			label = "Turnamen",
			color = SchoolPalette.UIv4.GoldTrophy,
			onClick = function()
				openOptionalModule(tournamentUI)
			end,
		},
		{
			name = "MisiBtn",
			label = "Misi",
			color = SchoolPalette.UIv4.QuestStory,
			onClick = function()
				openOptionalModule(questTrackerUI)
			end,
		},
		{
			name = "LokerBtn",
			label = "Loker",
			color = SchoolPalette.UIv4.PrimaryTeal,
			onClick = function()
				openOptionalModule(lockerUI)
			end,
		},
		{
			name = "AdaptifBtn",
			label = "Adaptif",
			color = SchoolPalette.UIv4.EmeraldSuccessDark,
			onClick = function()
				openOptionalModule(adaptivePracticeUI)
			end,
		},
	}

	for index, action in ipairs(actions) do
		local btn = Instance.new("TextButton")
		btn.Name = action.name
		btn.LayoutOrder = index
		btn.Size = UDim2.fromScale(0.188, 1)
		btn.BackgroundColor3 = action.color
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = true
		btn.Font = Enum.Font.GothamBold
		btn.Text = action.label
		btn.TextColor3 = if action.color == SchoolPalette.UIv4.GoldTrophy
			then SchoolPalette.UIv4.SlateText
			else Color3.fromRGB(255, 255, 255)
		btn.TextScaled = true
		btn.Parent = bar

		local btnCorner = Instance.new("UICorner")
		btnCorner.CornerRadius = UDim.new(1, 0)
		btnCorner.Parent = btn

		local textLimit = Instance.new("UITextSizeConstraint")
		textLimit.MinTextSize = 11
		textLimit.MaxTextSize = 13
		textLimit.Parent = btn

		btn.Activated:Connect(function()
			if isExamActive then
				return
			end
			AudioController.playSfx("ui_click")
			closeCompetingModals()
			action.onClick()
		end)
	end

	-- Slim secondary row above QuickActionBar for Batch v5/v6/v7 quick actions
	local v5Bar = Instance.new("Frame")
	v5Bar.Name = "QuickActionBarV5"
	v5Bar.AnchorPoint = Vector2.new(0.5, 1)
	v5Bar.Position = UDim2.new(0.5, 0, 1, -60)
	v5Bar.Size = UDim2.fromScale(0.94, 0.048)
	v5Bar.BackgroundColor3 = SchoolPalette.UIv4.DarkBackdrop
	v5Bar.BackgroundTransparency = 0.28
	v5Bar.BorderSizePixel = 0
	v5Bar.Parent = gui

	local v5SizeConstraint = Instance.new("UISizeConstraint")
	v5SizeConstraint.MinSize = Vector2.new(300, 44)
	v5SizeConstraint.MaxSize = Vector2.new(560, 44)
	v5SizeConstraint.Parent = v5Bar

	local v5Corner = Instance.new("UICorner")
	v5Corner.CornerRadius = UDim.new(1, 0)
	v5Corner.Parent = v5Bar

	local v5Stroke = Instance.new("UIStroke")
	v5Stroke.Color = SchoolPalette.UIv4.SlateMuted
	v5Stroke.Transparency = 0.55
	v5Stroke.Thickness = 1
	v5Stroke.Parent = v5Bar

	local v5Pad = Instance.new("UIPadding")
	v5Pad.PaddingTop = UDim.new(0, 4)
	v5Pad.PaddingBottom = UDim.new(0, 4)
	v5Pad.PaddingLeft = UDim.new(0, 12)
	v5Pad.PaddingRight = UDim.new(0, 12)
	v5Pad.Parent = v5Bar

	local v5Scroll = Instance.new("ScrollingFrame")
	v5Scroll.Name = "ActionsScroll"
	v5Scroll.Size = UDim2.fromScale(1, 1)
	v5Scroll.BackgroundTransparency = 1
	v5Scroll.BorderSizePixel = 0
	v5Scroll.ClipsDescendants = true
	v5Scroll.ScrollingDirection = Enum.ScrollingDirection.X
	v5Scroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	v5Scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	v5Scroll.ScrollBarThickness = 2
	v5Scroll.ScrollBarImageColor3 = SchoolPalette.UIv4.SlateMuted
	v5Scroll.ScrollBarImageTransparency = 0.4
	v5Scroll.Parent = v5Bar

	local v5Layout = Instance.new("UIListLayout")
	v5Layout.FillDirection = Enum.FillDirection.Horizontal
	v5Layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	v5Layout.VerticalAlignment = Enum.VerticalAlignment.Center
	v5Layout.SortOrder = Enum.SortOrder.LayoutOrder
	v5Layout.Padding = UDim.new(0, 6)
	v5Layout.Parent = v5Scroll

	local v5Actions: { { name: string, label: string, color: Color3, onClick: () -> () } } = {
		{
			name = "KlubBtn",
			label = "Klub",
			color = SchoolPalette.UIv5.ClubSains,
			onClick = function()
				openOptionalModule(clubUI)
			end,
		},
		{
			name = "GameBtn",
			label = "Game",
			color = SchoolPalette.UIv5.ClubSeni,
			onClick = function()
				openOptionalModule(miniGameUI)
			end,
		},
		{
			name = "WargaBtn",
			label = "Warga",
			color = SchoolPalette.UIv5.GotongGreen,
			onClick = function()
				openOptionalModule(npcRoutineUI)
			end,
		},
		{
			name = "KebunBtn",
			label = "Kebun",
			color = SchoolPalette.UIv6.CropGrow,
			onClick = function()
				openOptionalModule(farmUI)
			end,
		},
		{
			name = "KoperasiBtn",
			label = "Koperasi",
			color = SchoolPalette.UIv6.KoperasiTeal,
			onClick = function()
				openOptionalModule(koperasiUI)
			end,
		},
		{
			name = "DapurBtn",
			label = "Dapur",
			color = SchoolPalette.UIv6.KitchenWarm,
			onClick = function()
				openOptionalModule(kitchenUI)
			end,
		},
		{
			name = "AntarBtn",
			label = "Antar",
			color = SchoolPalette.UIv6.DeliveryBlue,
			onClick = function()
				openOptionalModule(deliveryUI)
			end,
		},
		{
			name = "KoranBtn",
			label = "Koran",
			color = SchoolPalette.UIv7.NewsAccent,
			onClick = function()
				openOptionalModule(newspaperUI)
			end,
		},
		{
			name = "SuratBtn",
			label = "Surat",
			color = SchoolPalette.UIv7.MailTeal,
			onClick = function()
				openOptionalModule(villageMailUI)
			end,
		},
		{
			name = "DramaBtn",
			label = "Drama",
			color = SchoolPalette.UIv7.DramaOrange,
			onClick = function()
				openOptionalModule(villageDramaUI)
			end,
		},
		{
			name = "MemoriBtn",
			label = "Memori",
			color = SchoolPalette.UIv7.BirthdayPink,
			onClick = function()
				openOptionalModule(npcMemoryUI)
			end,
		},
	}

	for index, action in ipairs(v5Actions) do
		local btn = Instance.new("TextButton")
		btn.Name = action.name
		btn.LayoutOrder = index
		btn.Size = UDim2.new(0, 64, 1, 0)
		btn.BackgroundColor3 = action.color
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = true
		btn.Font = Enum.Font.GothamBold
		btn.Text = action.label
		btn.TextColor3 = if action.color == SchoolPalette.UIv6.CropGrow
			then SchoolPalette.UIv4.SlateText
			else Color3.fromRGB(255, 255, 255)
		btn.TextScaled = true
		btn.Parent = v5Scroll

		local btnCorner = Instance.new("UICorner")
		btnCorner.CornerRadius = UDim.new(1, 0)
		btnCorner.Parent = btn

		local textLimit = Instance.new("UITextSizeConstraint")
		textLimit.MinTextSize = 10
		textLimit.MaxTextSize = 12
		textLimit.Parent = btn

		btn.Activated:Connect(function()
			if isExamActive then
				return
			end
			AudioController.playSfx("ui_click")
			closeCompetingModals()
			action.onClick()
		end)
	end

	-- Compact auto-hiding Gotong Royong progress pill (top-center, 0 BlurEffect)
	local grPill = Instance.new("Frame")
	grPill.Name = "GotongRoyongPill"
	grPill.AnchorPoint = Vector2.new(0.5, 0)
	grPill.Position = UDim2.new(0.5, 0, 0, 10)
	grPill.Size = UDim2.fromOffset(220, 34)
	grPill.BackgroundColor3 = SchoolPalette.UIv5.PanelDark
	grPill.BackgroundTransparency = 0.14
	grPill.BorderSizePixel = 0
	grPill.Visible = false
	grPill.Parent = gui

	local grSize = Instance.new("UISizeConstraint")
	grSize.MinSize = Vector2.new(180, 32)
	grSize.MaxSize = Vector2.new(280, 36)
	grSize.Parent = grPill

	local grCorner = Instance.new("UICorner")
	grCorner.CornerRadius = UDim.new(1, 0)
	grCorner.Parent = grPill

	local grStroke = Instance.new("UIStroke")
	grStroke.Color = SchoolPalette.UIv5.GotongGreen
	grStroke.Thickness = 1.5
	grStroke.Parent = grPill

	local grLabel = Instance.new("TextLabel")
	grLabel.Name = "Label"
	grLabel.Size = UDim2.fromScale(1, 1)
	grLabel.BackgroundTransparency = 1
	grLabel.Font = Enum.Font.GothamBold
	grLabel.TextSize = 13
	grLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	grLabel.Text = "Gotong Royong: 0/0"
	grLabel.Parent = grPill

	local grEvt = remotes.GotongRoyongUpdated
	if grEvt ~= nil and grEvt.OnClientEvent ~= nil then
		local grConn = grEvt.OnClientEvent:Connect(function(state: any)
			if grPill.Parent == nil then
				return
			end
			if type(state) ~= "table" or state.active ~= true then
				grPill.Visible = false
				return
			end
			local prog = if type(state.progress) == "number"
				then math.floor(state.progress)
				else 0
			local goal = if type(state.goal) == "number"
				then math.floor(state.goal)
				else 0
			grLabel.Text = string.format("Gotong Royong: %d/%d", prog, goal)
			grPill.Visible = true
		end)
		gui.Destroying:Connect(function()
			if grConn.Connected then
				grConn:Disconnect()
			end
		end)
	end
end

buildBatchV4HudBar()

-- Reactive pooled Highlight controller (max 2 Highlight instances total)
local MAX_POOLED_HIGHLIGHTS = 2
local HIGHLIGHT_TAGS: { { tag: string, color: Color3 } } = {
	{ tag = "CimponQuestTarget", color = SchoolPalette.UIv4.GoldTrophy },
	{ tag = "CimponDialogNpc", color = SchoolPalette.UIv4.PrimaryTeal },
	{ tag = "CimponInteractive", color = SchoolPalette.UIv4.PrimaryIndigo },
}

local highlightPool: { Highlight } = {}
for i = 1, MAX_POOLED_HIGHLIGHTS do
	local hl = Instance.new("Highlight")
	hl.Name = "CimponPoolHighlight" .. tostring(i)
	hl.FillTransparency = 0.85
	hl.OutlineTransparency = 0.15
	hl.Enabled = false
	hl.Adornee = nil
	hl.Parent = Workspace
	table.insert(highlightPool, hl)
end

local promptHighlights: { [ProximityPrompt]: Highlight } = {}
local promptDestroyConns: { [ProximityPrompt]: RBXScriptConnection } = {}
local activeHighlightOrder: { ProximityPrompt } = {}

local function resolveHighlightTarget(prompt: ProximityPrompt): (Instance?, Color3?)
	local parent = prompt.Parent
	if not parent then
		return nil, nil
	end
	local candidate: Instance? = parent
	if parent:IsA("BasePart") and parent.Parent and parent.Parent:IsA("Model") then
		candidate = parent.Parent
	end
	for _, entry in ipairs(HIGHLIGHT_TAGS) do
		if CollectionService:HasTag(parent, entry.tag) then
			return parent, entry.color
		end
		if candidate and candidate ~= parent and CollectionService:HasTag(candidate, entry.tag) then
			return candidate, entry.color
		end
	end
	return nil, nil
end

local function detachHighlight(prompt: ProximityPrompt): ()
	local destroyConn = promptDestroyConns[prompt]
	if destroyConn then
		destroyConn:Disconnect()
		promptDestroyConns[prompt] = nil
	end
	local hl = promptHighlights[prompt]
	if not hl then
		return
	end
	promptHighlights[prompt] = nil
	hl.Enabled = false
	hl.Adornee = nil
	for i = #activeHighlightOrder, 1, -1 do
		if activeHighlightOrder[i] == prompt then
			table.remove(activeHighlightOrder, i)
		end
	end
end

local function pruneDestroyedHighlights(): ()
	local stale: { ProximityPrompt } = {}
	for p in pairs(promptHighlights) do
		if not p.Parent then
			table.insert(stale, p)
		end
	end
	for _, p in ipairs(stale) do
		detachHighlight(p)
	end
end

local function attachHighlight(prompt: ProximityPrompt): ()
	pruneDestroyedHighlights()
	local adornee, color = resolveHighlightTarget(prompt)
	if not adornee or not color then
		return
	end

	local existing = promptHighlights[prompt]
	if existing then
		existing.Adornee = adornee
		existing.FillColor = color
		existing.OutlineColor = color
		existing.Enabled = true
		return
	end

	local chosen: Highlight? = nil
	for _, hl in ipairs(highlightPool) do
		if hl.Adornee == nil then
			chosen = hl
			break
		end
	end
	if not chosen then
		local oldest = table.remove(activeHighlightOrder, 1)
		if oldest then
			local oldestConn = promptDestroyConns[oldest]
			if oldestConn then
				oldestConn:Disconnect()
				promptDestroyConns[oldest] = nil
			end
			chosen = promptHighlights[oldest]
			promptHighlights[oldest] = nil
		end
	end
	if not chosen then
		chosen = highlightPool[1]
	end

	chosen.Adornee = adornee
	chosen.FillColor = color
	chosen.OutlineColor = color
	chosen.Enabled = true
	promptHighlights[prompt] = chosen
	if not promptDestroyConns[prompt] then
		promptDestroyConns[prompt] = prompt.Destroying:Connect(function()
			detachHighlight(prompt)
		end)
	end
	table.insert(activeHighlightOrder, prompt)
end

ProximityPromptService.PromptShown:Connect(function(prompt: ProximityPrompt)
	attachHighlight(prompt)
end)

ProximityPromptService.PromptHidden:Connect(function(prompt: ProximityPrompt)
	detachHighlight(prompt)
end)

BookReaderUI.setOnClose(function()
	if not isExamActive then
		setAllHudVisible(true)
	end
end)

PosterViewerUI.setOnClose(function()
	if not isExamActive then
		setAllHudVisible(true)
	end
end)

ReportUI.init({
	onOpenReport = function()
		openReportModal(nil)
	end,
	onSavePreferences = function(prefs: Types.PlayerPreferences)
		local ok, savedOk, savedPrefs = invokePairWithTimeout(
			remotes.SavePreferences,
			10,
			prefs
		)
		if ok and savedOk and type(savedPrefs) == "table" then
			local p = savedPrefs :: Types.PlayerPreferences
			AudioController.setVolume(p.audioVolume)
			ExamUI.setTextScale(p.textScale)
			BookReaderUI.setTextScale(p.textScale)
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
		local ok, success, payload = invokePairWithTimeout(remotes.StartExam, 10, req)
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
		setAllHudVisible(false)
		AudioController.playBell("start")
		AudioController.setFanActive(true)
		ExamUI.openSession(payload :: Types.ExamSessionPayload)
	end,
	onSubmitExam = function(sessionId: string, answers: { [string]: number })
		local ok, success, result = invokePairWithTimeout(
			remotes.SubmitExam,
			10,
			sessionId,
			answers
		)
		if not ok then
			ExamUI.resetSubmitState()
			ExamUI.showToast("Koneksi terputus saat mengumpulkan jawaban.", true)
			return
		end
		if not success then
			ExamUI.resetSubmitState()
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
		setAllHudVisible(true)
		standUpFromSeat()
	end,
	onOpenReport = function()
		ExamUI.closeAll()
		isExamActive = false
		AudioController.setFanActive(false)
		setAllHudVisible(true)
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
		BookReaderUI.setTextScale(data.preferences.textScale)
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

		if prompt.Name == "DialogPrompt" then
			if not isExamActive then
				AudioController.playSfx("dialog_blip")
				closeCompetingModals()
				local npcAttr = prompt:GetAttribute("NpcId")
				local npcId = if type(npcAttr) == "string" and npcAttr ~= "" then npcAttr else nil
				if npcId ~= nil then
					openOptionalModule(dialogUI, npcId)
				end
			end
			return
		end

		if prompt.Name == "LockerPrompt" then
			if not isExamActive then
				AudioController.playSfx("ui_click")
				closeCompetingModals()
				openOptionalModule(lockerUI)
			end
			return
		end

		if prompt.Name == "TournamentBoardPrompt" then
			if not isExamActive then
				AudioController.playSfx("ui_click")
				closeCompetingModals()
				openOptionalModule(tournamentUI)
			end
			return
		end

		if prompt.Name == "FishingPrompt" then
			if not isExamActive then
				AudioController.playSfx("ui_click")
				closeCompetingModals()
				openOptionalModule(fishingUI)
			end
			return
		end

		if prompt.Name == "ClubBoardPrompt" then
			if not isExamActive then
				AudioController.playSfx("ui_click")
				closeCompetingModals()
				openOptionalModule(clubUI)
			end
			return
		end

		if
			prompt.Name == "SchoolGardenPrompt"
			or prompt.Name == "BigRiceFieldPrompt"
			or prompt.Name == "SawahPlotPrompt"
		then
			if not isExamActive then
				AudioController.playSfx("ui_click")
				closeCompetingModals()
				openOptionalModule(farmUI)
			end
			return
		end

		if prompt.Name == "KoperasiPrompt" then
			if not isExamActive then
				AudioController.playSfx("ui_click")
				closeCompetingModals()
				openOptionalModule(koperasiUI)
			end
			return
		end

		if prompt.Name == "KitchenPrompt" then
			if not isExamActive then
				AudioController.playSfx("ui_click")
				closeCompetingModals()
				openOptionalModule(kitchenUI)
			end
			return
		end

		if prompt.Name == "VillageHallPrompt" then
			if not isExamActive then
				AudioController.playSfx("ui_click")
				closeCompetingModals()
				openOptionalModule(newspaperUI)
			end
			return
		end

		if prompt.Name == "MailboxPrompt" then
			if not isExamActive then
				AudioController.playSfx("ui_click")
				closeCompetingModals()
				openOptionalModule(villageMailUI)
			end
			return
		end

		if prompt.Name == "PlaygroundPrompt" then
			if not isExamActive then
				AudioController.playSfx("ui_click")
				closeCompetingModals()
				openOptionalModule(playgroundUI)
			end
			return
		end

		if prompt.Name == "ReportPrompt" then
			if not isExamActive then
				AudioController.playSfx("ui_click")
				BookReaderUI.close()
				PosterViewerUI.close()
				openReportModal("report")
			end
			return
		end

		if prompt.Name == "BookReaderPrompt" then
			if not isExamActive then
				AudioController.playSfx("ui_click")
				ReportUI.close()
				PosterViewerUI.close()
				setAllHudVisible(false)
				local shelfAttr = prompt:GetAttribute("ShelfCategory")
				local category = if type(shelfAttr) == "string" and shelfAttr ~= ""
					then shelfAttr
					else nil
				BookReaderUI.open(category)
			end
			return
		end

		if prompt.Name == "GuestbookPrompt" then
			if not isExamActive then
				AudioController.playSfx("ui_click")
				ReportUI.close()
				PosterViewerUI.close()
				setAllHudVisible(false)
				BookReaderUI.openGuestbook()
			end
			return
		end

		if prompt:GetAttribute("OpenUI") == "Canteen" then
			if not isExamActive then
				AudioController.playSfx("ui_click")
				ReportUI.close()
				BookReaderUI.close()
				PosterViewerUI.close()
				if
					type(wardrobeCanteenUI) == "table"
					and type(wardrobeCanteenUI.open) == "function"
				then
					local openOk, openErr = pcall(wardrobeCanteenUI.open, "canteen")
					if not openOk then
						warn("[Client] Failed to open WardrobeCanteenUI: " .. tostring(openErr))
					end
				end
			end
			return
		end

		local parent = prompt.Parent
		local madingId = prompt:GetAttribute("MadingId")
		if madingId == nil and parent ~= nil then
			madingId = parent:GetAttribute("MadingId")
		end
		if prompt.Name == "MadingPrompt" or madingId ~= nil then
			if not isExamActive then
				AudioController.playSfx("ui_click")
				ReportUI.close()
				BookReaderUI.close()
				setAllHudVisible(false)
				PosterViewerUI.open(if madingId ~= nil then tostring(madingId) else "mading_perpus")
			end
			return
		end

		if parent then
			local info = parent:GetAttribute("LandmarkInfo")
			if type(info) ~= "string" or info == "" then
				info = parent:GetAttribute("GreetingText")
			end
			if type(info) == "string" and info ~= "" then
				AudioController.playSfx("ui_click")
				showInfoToast(info)
				return
			end
		end

		if prompt.Name == "ExamPrompt" then
			if ExamUI.isOpen() or isOpeningExam or isLoadingExamCatalog then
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
			closeCompetingModals()
			setAllHudVisible(false)

			isLoadingExamCatalog = true
			local catalogOk, catalogResult = pcall(fetchCatalog, grade)
			isLoadingExamCatalog = false
			local catalog = if catalogOk and type(catalogResult) == "table"
				then catalogResult
				else {}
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
local fanHeartbeatConn: RBXScriptConnection? = nil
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
	if fanHeartbeatConn then
		fanHeartbeatConn:Disconnect()
		fanHeartbeatConn = nil
	end
	fanHeartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		local delta = CFrame.Angles(0, dt * 3.2, 0)
		local anyAlive = false
		for _, blade in ipairs(fans) do
			if blade.Parent then
				anyAlive = true
				blade.CFrame = blade.CFrame * delta
			end
		end
		if not anyAlive and fanHeartbeatConn then
			fanHeartbeatConn:Disconnect()
			fanHeartbeatConn = nil
		end
	end)
end)

-- Throttled landmark discovery check (~1.5 s interval via Heartbeat)
type LandmarkDef = {
	id: string,
	label: string,
	x: number?,
	z: number?,
	radius: number?,
	minZ: number?,
}

local LANDMARKS: { LandmarkDef } = {
	{
		id = "masjid_darussalam",
		label = "Masjid Darussalam",
		x = 55.55,
		z = 44.05,
		radius = 14,
	},
	{
		id = "toko_mbak_sati",
		label = "Toko Mbak Sati (Sedang Dibangun)",
		x = 73.4,
		z = 82.0,
		radius = 15,
	},
	{
		id = "jl_samas_kretek",
		label = "Jl. Samas Kretek",
		minZ = 93.0,
	},
	{
		id = "nana_pancing",
		label = "Nana Pancing",
		x = 98.0,
		z = 87.5,
		radius = 10,
	},
}

local discoveredLandmarks: { [string]: boolean } = {}
local discoveredCount = 0
local landmarkCheckElapsed = 0
local LANDMARK_CHECK_INTERVAL = 1.5
local landmarkHeartbeatConn: RBXScriptConnection? = nil

landmarkHeartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
	landmarkCheckElapsed += dt
	if landmarkCheckElapsed < LANDMARK_CHECK_INTERVAL then
		return
	end
	landmarkCheckElapsed = 0

	local char = player.Character
	if not char then
		return
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then
		return
	end
	local pos = hrp.Position

	for _, lm in ipairs(LANDMARKS) do
		if not discoveredLandmarks[lm.id] then
			local found = false
			if lm.minZ ~= nil then
				found = pos.Z >= lm.minZ
			elseif lm.x ~= nil and lm.z ~= nil and lm.radius ~= nil then
				local dx = pos.X - lm.x
				local dz = pos.Z - lm.z
				found = (dx * dx + dz * dz) <= (lm.radius * lm.radius)
			end
			if found then
				discoveredLandmarks[lm.id] = true
				discoveredCount += 1
				showInfoToast("Kamu menemukan: " .. lm.label)
				local playLandmarkPing = (AudioController :: any).playLandmarkPing
				if type(playLandmarkPing) == "function" then
					pcall(playLandmarkPing)
				end
				local recordLandmarkRemote = remotes.RecordLandmarkVisit
				if recordLandmarkRemote then
					pcall(function()
						recordLandmarkRemote:FireServer(lm.id)
					end)
				end
			end
		end
	end

	if discoveredCount >= #LANDMARKS and landmarkHeartbeatConn then
		landmarkHeartbeatConn:Disconnect()
		landmarkHeartbeatConn = nil
	end
end)

print(string.format("[Client] %s — %s ready", Config.GAME_TITLE, Config.SCHOOL_NAME))
