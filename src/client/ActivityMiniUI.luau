--!strict

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

type UpacaraMode = "ringkas" | "lengkap"

type ActivityItem = {
	id: string,
	label: string,
	summary: string,
	fallbackActivityId: string?,
	hasModePicker: boolean?,
	hasMorseInput: boolean?,
}

type ActivityResult = {
	ok: boolean?,
	message: string?,
	coinsAdded: number?,
	starsAdded: number?,
}

local GUI_NAME = "ActivityMiniGui"
local MIN_TOUCH_HEIGHT = 44
local CONTROL_HEIGHT = 38
local INVOKE_TIMEOUT_SEC = 10

local Colors = table.freeze({
	Backdrop = Color3.fromRGB(15, 23, 42),
	CardBg = Color3.fromRGB(248, 250, 252), -- #F8FAFC
	HeaderBg = Color3.fromRGB(30, 41, 59), -- #1E293B
	Surface = Color3.fromRGB(255, 255, 255),
	SurfaceMuted = Color3.fromRGB(241, 245, 249),
	Border = Color3.fromRGB(226, 232, 240),
	BorderStrong = Color3.fromRGB(203, 213, 225),
	Ink = Color3.fromRGB(30, 41, 59), -- #1E293B
	InkMuted = Color3.fromRGB(100, 116, 139),
	Accent = Color3.fromRGB(15, 118, 110), -- #0F766E
	AccentTint = Color3.fromRGB(240, 253, 250),
	AccentBorder = Color3.fromRGB(153, 246, 228),
	AccentText = Color3.fromRGB(17, 94, 89),
	CloseBg = Color3.fromRGB(51, 65, 85),
	CloseText = Color3.fromRGB(248, 250, 252),
	ErrBg = Color3.fromRGB(254, 242, 242),
	ErrBorder = Color3.fromRGB(254, 202, 202),
	ErrText = Color3.fromRGB(153, 27, 27),
	White = Color3.fromRGB(255, 255, 255),
})

local ACTIVITIES: { ActivityItem } = table.freeze({
	table.freeze({
		id = "upacara",
		label = "Upacara Bendera",
		summary = "10 tahap · Baris, Pengibaran, UUD, Amanat",
		fallbackActivityId = "upacara",
		hasModePicker = true,
	}),
	table.freeze({
		id = "olahraga",
		label = "Senam & Olahraga",
		summary = "5 tahap rundown · Pemanasan hingga pendinginan",
		fallbackActivityId = "olahraga",
	}),
	table.freeze({
		id = "pramuka",
		label = "Latihan Pramuka",
		summary = "5 tahap rundown · Apel, simpul & sandi Morse",
		fallbackActivityId = "pramuka",
		hasMorseInput = true,
	}),
	table.freeze({
		id = "istirahat",
		label = "Istirahat & Kantin",
		summary = "4 tahap rundown · Jajan tertib & ngobrol bersama",
	}),
	table.freeze({
		id = "shalat",
		label = "Wudhu & Shalat",
		summary = "5 tahap rundown · Wudhu, iqamah, shalat & doa",
		fallbackActivityId = "shalat",
	}),
	table.freeze({
		id = "perpustakaan",
		label = "Perpustakaan",
		summary = "4 tahap rundown · Cari buku, baca tenang & catat",
		fallbackActivityId = "perpustakaan",
	}),
	table.freeze({
		id = "gotong_royong",
		label = "Gotong Royong",
		summary = "4 tahap rundown · Sapu, pilah sampah & rapikan",
	}),
})

local ActivityMiniUI = {}

local initialized = false
local isOpenState = false
local isBusy = false
local selectedUpacaraMode: UpacaraMode = "ringkas"

local remotesRef: any = nil
local activeGui: ScreenGui? = nil
local modalBackdrop: Frame? = nil
local feedbackBanner: Frame? = nil
local feedbackStroke: UIStroke? = nil
local feedbackLabel: TextLabel? = nil
local feedbackRewardLabel: TextLabel? = nil
local morseInputBox: TextBox? = nil
local modeRingkasBtn: TextButton? = nil
local modeLengkapBtn: TextButton? = nil
local upacaraSummaryLabel: TextLabel? = nil

local connections: { RBXScriptConnection } = {}

local function trackConn(conn: RBXScriptConnection): ()
	table.insert(connections, conn)
end

local function disconnectAll(): ()
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
end

local function addCorner(parent: GuiObject, radiusPx: number): ()
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color
	stroke.Thickness = thickness or 1
	stroke.Parent = parent
	return stroke
end

local function addPadding(
	parent: GuiObject,
	top: number,
	right: number,
	bottom: number,
	left: number
): ()
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, top)
	padding.PaddingRight = UDim.new(0, right)
	padding.PaddingBottom = UDim.new(0, bottom)
	padding.PaddingLeft = UDim.new(0, left)
	padding.Parent = parent
end

local function trim(text: string): string
	local trimmed = string.gsub(text, "^%s*(.-)%s*$", "%1")
	return trimmed
end

local function setFeedback(message: string, rewardText: string?, isSuccess: boolean?): ()
	local banner = feedbackBanner
	local stroke = feedbackStroke
	local msgLabel = feedbackLabel
	local rewLabel = feedbackRewardLabel
	if not banner or not msgLabel or not rewLabel then
		return
	end

	if isSuccess == true then
		banner.BackgroundColor3 = Colors.AccentTint
		if stroke then
			stroke.Color = Colors.AccentBorder
		end
		msgLabel.TextColor3 = Colors.AccentText
		rewLabel.TextColor3 = Colors.AccentText
	elseif isSuccess == false then
		banner.BackgroundColor3 = Colors.ErrBg
		if stroke then
			stroke.Color = Colors.ErrBorder
		end
		msgLabel.TextColor3 = Colors.ErrText
		rewLabel.TextColor3 = Colors.ErrText
	else
		banner.BackgroundColor3 = Colors.SurfaceMuted
		if stroke then
			stroke.Color = Colors.Border
		end
		msgLabel.TextColor3 = Colors.Ink
		rewLabel.TextColor3 = Colors.InkMuted
	end

	msgLabel.Text = message
	if rewardText ~= nil and rewardText ~= "" then
		rewLabel.Text = rewardText
		rewLabel.Visible = true
	else
		rewLabel.Text = ""
		rewLabel.Visible = false
	end
end

local function updateModeButtons(): ()
	local isRingkas = selectedUpacaraMode == "ringkas"
	local ringkasBtn = modeRingkasBtn
	if ringkasBtn then
		ringkasBtn.BackgroundColor3 = if isRingkas then Colors.Accent else Colors.SurfaceMuted
		ringkasBtn.TextColor3 = if isRingkas then Colors.White else Colors.Ink
		local stroke = ringkasBtn:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if isRingkas then Colors.Accent else Colors.BorderStrong
		end
	end

	local lengkapBtn = modeLengkapBtn
	if lengkapBtn then
		lengkapBtn.BackgroundColor3 = if not isRingkas then Colors.Accent else Colors.SurfaceMuted
		lengkapBtn.TextColor3 = if not isRingkas then Colors.White else Colors.Ink
		local stroke = lengkapBtn:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if not isRingkas then Colors.Accent else Colors.BorderStrong
		end
	end

	if upacaraSummaryLabel then
		upacaraSummaryLabel.Text = if isRingkas
			then "10 tahap · Mode Ringkas (~2,3 mnt)"
			else "10 tahap · Mode Lengkap (~4,3 mnt)"
	end
end

local function extractRewardLine(result: ActivityResult): string?
	local coinsAdded = if type(result.coinsAdded) == "number" then result.coinsAdded else 0
	local starsAdded = if type(result.starsAdded) == "number" then result.starsAdded else 0
	if coinsAdded > 0 or starsAdded > 0 then
		return string.format("+%d Koin · +%d Bintang", coinsAdded, starsAdded)
	end
	return nil
end

local function startActivityRundown(item: ActivityItem, extra: any): ()
	if isBusy then
		return
	end

	local rundownRemote = if type(remotesRef) == "table"
		then remotesRef.StartActivityRundown
		else nil
	local triggerRemote = if type(remotesRef) == "table"
		then remotesRef.TriggerSchoolActivity
		else nil

	local isUpacara = item.hasModePicker == true
	local modeOrExtra: any = if isUpacara then selectedUpacaraMode else extra

	if rundownRemote ~= nil then
		isBusy = true
		setFeedback("Memulai rundown " .. item.label .. "...", nil, nil)

		task.spawn(function()
			local ok, rawResult = RemoteInvokeHelper.invokeWithTimeout(
				rundownRemote,
				INVOKE_TIMEOUT_SEC,
				item.id,
				modeOrExtra
			)
			isBusy = false

			if not activeGui or not activeGui.Parent then
				return
			end

			if not ok then
				setFeedback("Gagal menghubungi server rundown.", nil, false)
				return
			end

			if type(rawResult) ~= "table" then
				setFeedback("Respons rundown tidak valid.", nil, false)
				return
			end

			local result = rawResult :: ActivityResult
			local success = result.ok == true
			if success then
				local message = if type(result.message) == "string"
						and result.message ~= ""
					then result.message
					else "Rundown " .. item.label .. " dimulai."
				setFeedback(message, extractRewardLine(result), true)
				-- Automatically close modal so player can immediately watch the live rundown
				ActivityMiniUI.close()
			else
				local message = if type(result.message) == "string"
						and result.message ~= ""
					then result.message
					else "Rundown belum dapat dimulai."
				setFeedback(message, nil, false)
			end
		end)
		return
	end

	-- Fallback to TriggerSchoolActivity when StartActivityRundown remote is not yet available
	if triggerRemote == nil or item.fallbackActivityId == nil then
		setFeedback("Rundown " .. item.label .. " belum tersedia di server.", nil, false)
		return
	end

	isBusy = true
	setFeedback("Menjalankan " .. item.label .. "...", nil, nil)

	task.spawn(function()
		local ok, rawResult = RemoteInvokeHelper.invokeWithTimeout(
			triggerRemote,
			INVOKE_TIMEOUT_SEC,
			item.fallbackActivityId,
			modeOrExtra
		)
		isBusy = false

		if not activeGui or not activeGui.Parent then
			return
		end

		if not ok then
			setFeedback("Gagal menghubungi server kegiatan.", nil, false)
			return
		end

		if type(rawResult) ~= "table" then
			setFeedback("Respons kegiatan tidak valid.", nil, false)
			return
		end

		local result = rawResult :: ActivityResult
		local success = result.ok == true
		local message = if type(result.message) == "string" and result.message ~= ""
			then result.message
			elseif success then "Kegiatan berhasil dilaksanakan!"
			else "Kegiatan belum dapat dilakukan."

		setFeedback(message, extractRewardLine(result), success)
	end)
end

function ActivityMiniUI.open(): ()
	if not modalBackdrop then
		return
	end
	isOpenState = true
	modalBackdrop.Visible = true
end

function ActivityMiniUI.close(): ()
	isOpenState = false
	if modalBackdrop then
		modalBackdrop.Visible = false
	end
end

function ActivityMiniUI.isOpen(): boolean
	return isOpenState
end

function ActivityMiniUI.toggle(): ()
	if isOpenState then
		ActivityMiniUI.close()
	else
		ActivityMiniUI.open()
	end
end

function ActivityMiniUI.init(remotes: any): ()
	remotesRef = remotes
	if initialized and activeGui and activeGui.Parent then
		return
	end

	disconnectAll()
	initialized = true
	isOpenState = false
	isBusy = false
	selectedUpacaraMode = "ringkas"

	local localPlayer = Players.LocalPlayer
	if not localPlayer then
		return
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 17
	gui.IgnoreGuiInset = false
	gui.Parent = playerGui
	activeGui = gui

	-- Floating left-side toggle button removed; opened via unified bottom dock "Kegiatan".
	local backdrop = Instance.new("Frame")
	backdrop.Name = "ActivityModalBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Colors.Backdrop
	backdrop.BackgroundTransparency = 0.42
	backdrop.BorderSizePixel = 0
	backdrop.Visible = false
	backdrop.Parent = gui
	modalBackdrop = backdrop

	local modal = Instance.new("Frame")
	modal.Name = "ActivityModalCard"
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.Size = UDim2.fromScale(0.92, 0.86)
	modal.BackgroundColor3 = Colors.CardBg
	modal.BorderSizePixel = 0
	modal.ClipsDescendants = true
	modal.Parent = backdrop
	addCorner(modal, 14)
	addStroke(modal, Colors.BorderStrong, 1)

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MaxSize = Vector2.new(460, 620)
	sizeConstraint.Parent = modal

	-- Calm dark slate header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 62)
	header.BackgroundColor3 = Colors.HeaderBg
	header.BorderSizePixel = 0
	header.Parent = modal

	local accentRule = Instance.new("Frame")
	accentRule.Name = "HeaderAccent"
	accentRule.AnchorPoint = Vector2.new(0, 1)
	accentRule.Position = UDim2.fromScale(0, 1)
	accentRule.Size = UDim2.new(1, 0, 0, 2)
	accentRule.BackgroundColor3 = Colors.Accent
	accentRule.BorderSizePixel = 0
	accentRule.Parent = header

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.BackgroundTransparency = 1
	titleLabel.Position = UDim2.fromOffset(16, 10)
	titleLabel.Size = UDim2.new(1, -110, 0, 22)
	titleLabel.Text = "Kegiatan Harian"
	titleLabel.TextColor3 = Colors.White
	titleLabel.TextSize = 18
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.Parent = header

	local subtitleLabel = Instance.new("TextLabel")
	subtitleLabel.Name = "Subtitle"
	subtitleLabel.BackgroundTransparency = 1
	subtitleLabel.Position = UDim2.fromOffset(16, 33)
	subtitleLabel.Size = UDim2.new(1, -110, 0, 18)
	subtitleLabel.Text = "Mulai rundown untuk menonton kegiatan langsung"
	subtitleLabel.TextColor3 = Color3.fromRGB(203, 213, 225)
	subtitleLabel.TextSize = 12
	subtitleLabel.Font = Enum.Font.GothamMedium
	subtitleLabel.TextXAlignment = Enum.TextXAlignment.Left
	subtitleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	subtitleLabel.Parent = header

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.AutoButtonColor = true
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -10, 0.5, 0)
	closeBtn.Size = UDim2.fromOffset(74, MIN_TOUCH_HEIGHT)
	closeBtn.BackgroundColor3 = Colors.CloseBg
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = "Tutup"
	closeBtn.TextColor3 = Colors.CloseText
	closeBtn.TextSize = 13
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.Parent = header
	addCorner(closeBtn, 8)

	trackConn(closeBtn.Activated:Connect(function()
		ActivityMiniUI.close()
	end))

	-- Body container
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromOffset(0, 62)
	body.Size = UDim2.new(1, 0, 1, -62)
	body.BackgroundTransparency = 1
	body.Parent = modal
	addPadding(body, 12, 14, 12, 14)

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Padding = UDim.new(0, 10)
	bodyLayout.Parent = body

	-- Neutral status banner
	local banner = Instance.new("Frame")
	banner.Name = "FeedbackBanner"
	banner.LayoutOrder = 1
	banner.Size = UDim2.fromScale(1, 0)
	banner.AutomaticSize = Enum.AutomaticSize.Y
	banner.BackgroundColor3 = Colors.SurfaceMuted
	banner.BorderSizePixel = 0
	banner.Parent = body
	addCorner(banner, 10)
	local bStroke = addStroke(banner, Colors.Border, 1)
	addPadding(banner, 9, 12, 9, 12)
	feedbackBanner = banner
	feedbackStroke = bStroke

	local bannerLayout = Instance.new("UIListLayout")
	bannerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bannerLayout.Padding = UDim.new(0, 3)
	bannerLayout.Parent = banner

	local msgLabel = Instance.new("TextLabel")
	msgLabel.Name = "Message"
	msgLabel.LayoutOrder = 1
	msgLabel.BackgroundTransparency = 1
	msgLabel.Size = UDim2.fromScale(1, 0)
	msgLabel.AutomaticSize = Enum.AutomaticSize.Y
	msgLabel.Text = "Pilih kegiatan sekolah. Modal menutup otomatis saat rundown dimulai."
	msgLabel.TextColor3 = Colors.Ink
	msgLabel.TextSize = 13
	msgLabel.Font = Enum.Font.GothamMedium
	msgLabel.TextWrapped = true
	msgLabel.TextXAlignment = Enum.TextXAlignment.Left
	msgLabel.Parent = banner
	feedbackLabel = msgLabel

	local rewLabel = Instance.new("TextLabel")
	rewLabel.Name = "Reward"
	rewLabel.LayoutOrder = 2
	rewLabel.BackgroundTransparency = 1
	rewLabel.Size = UDim2.fromScale(1, 0)
	rewLabel.AutomaticSize = Enum.AutomaticSize.Y
	rewLabel.Text = ""
	rewLabel.TextColor3 = Colors.AccentText
	rewLabel.TextSize = 12
	rewLabel.Font = Enum.Font.GothamBold
	rewLabel.TextXAlignment = Enum.TextXAlignment.Left
	rewLabel.Visible = false
	rewLabel.Parent = banner
	feedbackRewardLabel = rewLabel

	-- Scrollable list of activities
	local listScroll = Instance.new("ScrollingFrame")
	listScroll.Name = "ActivityList"
	listScroll.LayoutOrder = 2
	listScroll.Size = UDim2.new(1, 0, 1, -76)
	listScroll.BackgroundTransparency = 1
	listScroll.BorderSizePixel = 0
	listScroll.ScrollBarThickness = 5
	listScroll.ScrollBarImageColor3 = Colors.BorderStrong
	listScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	listScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	listScroll.Parent = body

	local listFlex = Instance.new("UIFlexItem")
	listFlex.FlexMode = Enum.UIFlexMode.Fill
	listFlex.Parent = listScroll

	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 8)
	listLayout.Parent = listScroll

	local listPad = Instance.new("UIPadding")
	listPad.PaddingTop = UDim.new(0, 1)
	listPad.PaddingBottom = UDim.new(0, 4)
	listPad.PaddingLeft = UDim.new(0, 1)
	listPad.PaddingRight = UDim.new(0, 4)
	listPad.Parent = listScroll

	for index, item in ipairs(ACTIVITIES) do
		local card = Instance.new("Frame")
		card.Name = "Card_" .. item.id
		card.LayoutOrder = index
		card.Size = UDim2.fromScale(1, 0)
		card.AutomaticSize = Enum.AutomaticSize.Y
		card.BackgroundColor3 = Colors.Surface
		card.BorderSizePixel = 0
		card.Parent = listScroll
		addCorner(card, 10)
		addStroke(card, Colors.Border, 1)
		addPadding(card, 10, 12, 10, 12)

		local cardLayout = Instance.new("UIListLayout")
		cardLayout.SortOrder = Enum.SortOrder.LayoutOrder
		cardLayout.Padding = UDim.new(0, 8)
		cardLayout.Parent = card

		local headerRow = Instance.new("Frame")
		headerRow.Name = "InfoRow"
		headerRow.LayoutOrder = 1
		headerRow.Size = UDim2.new(1, 0, 0, MIN_TOUCH_HEIGHT)
		headerRow.BackgroundTransparency = 1
		headerRow.Parent = card

		local textGroup = Instance.new("Frame")
		textGroup.Name = "TextGroup"
		textGroup.Size = UDim2.new(1, -124, 1, 0)
		textGroup.BackgroundTransparency = 1
		textGroup.Parent = headerRow

		local nameLabel = Instance.new("TextLabel")
		nameLabel.Name = "Label"
		nameLabel.BackgroundTransparency = 1
		nameLabel.Position = UDim2.fromOffset(0, 2)
		nameLabel.Size = UDim2.new(1, 0, 0, 20)
		nameLabel.Text = item.label
		nameLabel.TextColor3 = Colors.Ink
		nameLabel.TextSize = 15
		nameLabel.Font = Enum.Font.GothamBold
		nameLabel.TextXAlignment = Enum.TextXAlignment.Left
		nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		nameLabel.Parent = textGroup

		local summaryLabel = Instance.new("TextLabel")
		summaryLabel.Name = "Summary"
		summaryLabel.BackgroundTransparency = 1
		summaryLabel.Position = UDim2.fromOffset(0, 23)
		summaryLabel.Size = UDim2.new(1, 0, 0, 17)
		summaryLabel.Text = item.summary
		summaryLabel.TextColor3 = Colors.InkMuted
		summaryLabel.TextSize = 12
		summaryLabel.Font = Enum.Font.GothamMedium
		summaryLabel.TextXAlignment = Enum.TextXAlignment.Left
		summaryLabel.TextTruncate = Enum.TextTruncate.AtEnd
		summaryLabel.Parent = textGroup
		if item.hasModePicker then
			upacaraSummaryLabel = summaryLabel
		end

		local startBtn = Instance.new("TextButton")
		startBtn.Name = "Btn_" .. item.id
		startBtn.AutoButtonColor = true
		startBtn.AnchorPoint = Vector2.new(1, 0.5)
		startBtn.Position = UDim2.fromScale(1, 0.5)
		startBtn.Size = UDim2.fromOffset(116, CONTROL_HEIGHT)
		startBtn.BackgroundColor3 = Colors.Accent
		startBtn.BorderSizePixel = 0
		startBtn.Text = "Mulai Rundown"
		startBtn.TextColor3 = Colors.White
		startBtn.TextSize = 12
		startBtn.Font = Enum.Font.GothamBold
		startBtn.Parent = headerRow
		addCorner(startBtn, 8)

		if item.hasModePicker then
			local modeRow = Instance.new("Frame")
			modeRow.Name = "UpacaraModeRow"
			modeRow.LayoutOrder = 2
			modeRow.Size = UDim2.new(1, 0, 0, CONTROL_HEIGHT)
			modeRow.BackgroundTransparency = 1
			modeRow.Parent = card

			local modeLayout = Instance.new("UIListLayout")
			modeLayout.FillDirection = Enum.FillDirection.Horizontal
			modeLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
			modeLayout.VerticalAlignment = Enum.VerticalAlignment.Center
			modeLayout.SortOrder = Enum.SortOrder.LayoutOrder
			modeLayout.Padding = UDim.new(0, 8)
			modeLayout.Parent = modeRow

			local ringkasBtn = Instance.new("TextButton")
			ringkasBtn.Name = "ModeRingkasButton"
			ringkasBtn.LayoutOrder = 1
			ringkasBtn.AutoButtonColor = true
			ringkasBtn.Size = UDim2.new(0.5, -4, 1, 0)
			ringkasBtn.BackgroundColor3 = Colors.Accent
			ringkasBtn.BorderSizePixel = 0
			ringkasBtn.Text = "Ringkas (~2,3 mnt)"
			ringkasBtn.TextColor3 = Colors.White
			ringkasBtn.TextSize = 12
			ringkasBtn.Font = Enum.Font.GothamBold
			ringkasBtn.Parent = modeRow
			addCorner(ringkasBtn, 8)
			addStroke(ringkasBtn, Colors.Accent, 1)
			modeRingkasBtn = ringkasBtn

			local lengkapBtn = Instance.new("TextButton")
			lengkapBtn.Name = "ModeLengkapButton"
			lengkapBtn.LayoutOrder = 2
			lengkapBtn.AutoButtonColor = true
			lengkapBtn.Size = UDim2.new(0.5, -4, 1, 0)
			lengkapBtn.BackgroundColor3 = Colors.SurfaceMuted
			lengkapBtn.BorderSizePixel = 0
			lengkapBtn.Text = "Lengkap (~4,3 mnt)"
			lengkapBtn.TextColor3 = Colors.Ink
			lengkapBtn.TextSize = 12
			lengkapBtn.Font = Enum.Font.GothamBold
			lengkapBtn.Parent = modeRow
			addCorner(lengkapBtn, 8)
			addStroke(lengkapBtn, Colors.BorderStrong, 1)
			modeLengkapBtn = lengkapBtn

			trackConn(ringkasBtn.Activated:Connect(function()
				selectedUpacaraMode = "ringkas"
				updateModeButtons()
			end))
			trackConn(lengkapBtn.Activated:Connect(function()
				selectedUpacaraMode = "lengkap"
				updateModeButtons()
			end))
		end

		if item.hasMorseInput then
			local box = Instance.new("TextBox")
			box.Name = "MorseAnswerInput"
			box.LayoutOrder = 2
			box.Size = UDim2.new(1, 0, 0, MIN_TOUCH_HEIGHT)
			box.BackgroundColor3 = Colors.SurfaceMuted
			box.BorderSizePixel = 0
			box.ClearTextOnFocus = false
			box.PlaceholderText = "Jawaban sandi Morse (opsional: SOS / SD / MAJU)"
			box.PlaceholderColor3 = Colors.InkMuted
			box.Text = ""
			box.TextColor3 = Colors.Ink
			box.TextSize = 13
			box.Font = Enum.Font.GothamMedium
			box.TextXAlignment = Enum.TextXAlignment.Left
			box.Parent = card
			addCorner(box, 8)
			addStroke(box, Colors.BorderStrong, 1)
			addPadding(box, 0, 10, 0, 10)
			morseInputBox = box
		end

		trackConn(startBtn.Activated:Connect(function()
			local extra: any = nil
			if item.hasMorseInput and morseInputBox then
				local answer = trim(morseInputBox.Text)
				if answer ~= "" then
					extra = answer
				end
			end
			startActivityRundown(item, extra)
		end))
	end

	updateModeButtons()

	trackConn(
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed or not isOpenState then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape then
				ActivityMiniUI.close()
			end
		end)
	)

	trackConn(gui.Destroying:Connect(function()
		disconnectAll()
		activeGui = nil
		modalBackdrop = nil
		feedbackBanner = nil
		feedbackStroke = nil
		feedbackLabel = nil
		feedbackRewardLabel = nil
		morseInputBox = nil
		modeRingkasBtn = nil
		modeLengkapBtn = nil
		upacaraSummaryLabel = nil
		initialized = false
		isOpenState = false
		isBusy = false
	end))
end

return ActivityMiniUI
