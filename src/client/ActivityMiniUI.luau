--!strict

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

type ActivityItem = {
	id: string,
	label: string,
	accent: Color3,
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

local Colors = table.freeze({
	ToggleBg = Color3.fromRGB(38, 114, 76),
	ToggleStroke = Color3.fromRGB(220, 242, 228),
	Backdrop = Color3.fromRGB(16, 22, 18),
	CardBg = Color3.fromRGB(248, 250, 248),
	HeaderBg = Color3.fromRGB(34, 96, 64),
	CloseBg = Color3.fromRGB(255, 255, 255),
	CloseText = Color3.fromRGB(156, 46, 46),
	RowBg = Color3.fromRGB(255, 255, 255),
	RowStroke = Color3.fromRGB(214, 224, 216),
	Ink = Color3.fromRGB(34, 42, 36),
	InkMuted = Color3.fromRGB(92, 104, 96),
	White = Color3.fromRGB(255, 255, 255),
	InputBg = Color3.fromRGB(242, 246, 243),
	InputStroke = Color3.fromRGB(178, 196, 184),
	BannerNeutralBg = Color3.fromRGB(236, 244, 238),
	BannerNeutralText = Color3.fromRGB(48, 76, 56),
	BannerOkBg = Color3.fromRGB(224, 246, 230),
	BannerOkText = Color3.fromRGB(24, 94, 52),
	BannerErrBg = Color3.fromRGB(254, 234, 232),
	BannerErrText = Color3.fromRGB(154, 42, 38),
})

local ACTIVITIES: { ActivityItem } = table.freeze({
	table.freeze({
		id = "upacara",
		label = "Upacara Bendera",
		accent = Color3.fromRGB(198, 48, 48),
	}),
	table.freeze({
		id = "wudhu",
		label = "Ambil Wudhu",
		accent = Color3.fromRGB(42, 132, 184),
	}),
	table.freeze({
		id = "shalat",
		label = "Shalat Berjamaah",
		accent = Color3.fromRGB(46, 138, 86),
	}),
	table.freeze({
		id = "perpustakaan",
		label = "Pinjam Buku Perpustakaan",
		accent = Color3.fromRGB(128, 84, 44),
	}),
	table.freeze({
		id = "olahraga",
		label = "Senam & Olahraga",
		accent = Color3.fromRGB(226, 112, 34),
	}),
	table.freeze({
		id = "pramuka",
		label = "Latihan Pramuka (Sandi)",
		accent = Color3.fromRGB(116, 82, 46),
		hasMorseInput = true,
	}),
})

local ActivityMiniUI = {}

local initialized = false
local isOpenState = false
local isBusy = false

local remotesRef: any = nil
local activeGui: ScreenGui? = nil
local modalBackdrop: Frame? = nil
local feedbackBanner: Frame? = nil
local feedbackLabel: TextLabel? = nil
local feedbackRewardLabel: TextLabel? = nil
local morseInputBox: TextBox? = nil

local connections: { RBXScriptConnection } = {}

local function trackConn(conn: RBXScriptConnection)
	table.insert(connections, conn)
end

local function disconnectAll()
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
end

local function addCorner(parent: GuiObject, radiusPx: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number?)
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color
	stroke.Thickness = thickness or 1
	stroke.Parent = parent
end

local function addPadding(
	parent: GuiObject,
	top: number,
	right: number,
	bottom: number,
	left: number
)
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

local function setFeedback(message: string, rewardText: string?, isSuccess: boolean?)
	local banner = feedbackBanner
	local msgLabel = feedbackLabel
	local rewLabel = feedbackRewardLabel
	if not banner or not msgLabel or not rewLabel then
		return
	end

	if isSuccess == true then
		banner.BackgroundColor3 = Colors.BannerOkBg
		msgLabel.TextColor3 = Colors.BannerOkText
		rewLabel.TextColor3 = Colors.BannerOkText
	elseif isSuccess == false then
		banner.BackgroundColor3 = Colors.BannerErrBg
		msgLabel.TextColor3 = Colors.BannerErrText
		rewLabel.TextColor3 = Colors.BannerErrText
	else
		banner.BackgroundColor3 = Colors.BannerNeutralBg
		msgLabel.TextColor3 = Colors.BannerNeutralText
		rewLabel.TextColor3 = Colors.BannerNeutralText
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

local function triggerActivity(activityId: string, extra: any)
	if isBusy then
		return
	end

	local triggerRemote = if type(remotesRef) == "table"
		then remotesRef.TriggerSchoolActivity
		else nil
	if not triggerRemote then
		setFeedback("Layanan kegiatan sekolah belum siap.", nil, false)
		return
	end

	isBusy = true
	setFeedback("Menjalankan kegiatan...", nil, nil)

	task.spawn(function()
		local ok, rawResult = RemoteInvokeHelper.invokeWithTimeout(
			triggerRemote,
			nil,
			activityId,
			extra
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

		local coinsAdded = if type(result.coinsAdded) == "number" then result.coinsAdded else 0
		local starsAdded = if type(result.starsAdded) == "number" then result.starsAdded else 0
		local rewardLine: string? = nil
		if coinsAdded > 0 or starsAdded > 0 then
			rewardLine = string.format("+%d Koin / +%d Bintang", coinsAdded, starsAdded)
		end

		setFeedback(message, rewardLine, success)
	end)
end

function ActivityMiniUI.open()
	if not modalBackdrop then
		return
	end
	isOpenState = true
	modalBackdrop.Visible = true
end

function ActivityMiniUI.close()
	isOpenState = false
	if modalBackdrop then
		modalBackdrop.Visible = false
	end
end

function ActivityMiniUI.init(remotes: any)
	remotesRef = remotes
	if initialized and activeGui and activeGui.Parent then
		return
	end

	disconnectAll()
	initialized = true
	isOpenState = false
	isBusy = false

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

	-- Compact top-left toggle button below WardrobeCanteenUI button (y = 54, h = 44)
	local toggleBtn = Instance.new("TextButton")
	toggleBtn.Name = "KegiatanToggleButton"
	toggleBtn.AutoButtonColor = true
	toggleBtn.Position = UDim2.fromOffset(12, 104)
	toggleBtn.Size = UDim2.fromOffset(112, MIN_TOUCH_HEIGHT)
	toggleBtn.BackgroundColor3 = Colors.ToggleBg
	toggleBtn.BorderSizePixel = 0
	toggleBtn.Text = "Kegiatan"
	toggleBtn.TextColor3 = Colors.White
	toggleBtn.TextSize = 15
	toggleBtn.Font = Enum.Font.GothamBold
	toggleBtn.Parent = gui
	addCorner(toggleBtn, 10)
	addStroke(toggleBtn, Colors.ToggleStroke, 1.5)

	trackConn(toggleBtn.Activated:Connect(function()
		if isOpenState then
			ActivityMiniUI.close()
		else
			ActivityMiniUI.open()
		end
	end))

	-- Modal backdrop (translucent dark overlay)
	local backdrop = Instance.new("Frame")
	backdrop.Name = "ActivityModalBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Colors.Backdrop
	backdrop.BackgroundTransparency = 0.45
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
	addStroke(modal, Colors.RowStroke, 1.5)

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MaxSize = Vector2.new(440, 580)
	sizeConstraint.Parent = modal

	-- Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 54)
	header.BackgroundColor3 = Colors.HeaderBg
	header.BorderSizePixel = 0
	header.Parent = modal

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.BackgroundTransparency = 1
	titleLabel.Position = UDim2.fromOffset(16, 0)
	titleLabel.Size = UDim2.new(1, -108, 1, 0)
	titleLabel.Text = "Kegiatan Sekolah"
	titleLabel.TextColor3 = Colors.White
	titleLabel.TextSize = 18
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextYAlignment = Enum.TextYAlignment.Center
	titleLabel.Parent = header

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.AutoButtonColor = true
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -8, 0.5, 0)
	closeBtn.Size = UDim2.fromOffset(78, MIN_TOUCH_HEIGHT)
	closeBtn.BackgroundColor3 = Colors.CloseBg
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = "Tutup"
	closeBtn.TextColor3 = Colors.CloseText
	closeBtn.TextSize = 14
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.Parent = header
	addCorner(closeBtn, 8)

	trackConn(closeBtn.Activated:Connect(function()
		ActivityMiniUI.close()
	end))

	-- Body container
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromOffset(0, 54)
	body.Size = UDim2.new(1, 0, 1, -54)
	body.BackgroundTransparency = 1
	body.Parent = modal
	addPadding(body, 12, 14, 12, 14)

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Padding = UDim.new(0, 10)
	bodyLayout.Parent = body

	-- Feedback banner
	local banner = Instance.new("Frame")
	banner.Name = "FeedbackBanner"
	banner.LayoutOrder = 1
	banner.Size = UDim2.fromScale(1, 0)
	banner.AutomaticSize = Enum.AutomaticSize.Y
	banner.BackgroundColor3 = Colors.BannerNeutralBg
	banner.BorderSizePixel = 0
	banner.Parent = body
	addCorner(banner, 10)
	addPadding(banner, 10, 12, 10, 12)
	feedbackBanner = banner

	local bannerLayout = Instance.new("UIListLayout")
	bannerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bannerLayout.Padding = UDim.new(0, 4)
	bannerLayout.Parent = banner

	local msgLabel = Instance.new("TextLabel")
	msgLabel.Name = "Message"
	msgLabel.LayoutOrder = 1
	msgLabel.BackgroundTransparency = 1
	msgLabel.Size = UDim2.fromScale(1, 0)
	msgLabel.AutomaticSize = Enum.AutomaticSize.Y
	msgLabel.Text = "Pilih kegiatan sekolah untuk mendapatkan Koin & Bintang Disiplin."
	msgLabel.TextColor3 = Colors.BannerNeutralText
	msgLabel.TextSize = 14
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
	rewLabel.TextColor3 = Colors.BannerOkText
	rewLabel.TextSize = 13
	rewLabel.Font = Enum.Font.GothamBold
	rewLabel.TextXAlignment = Enum.TextXAlignment.Left
	rewLabel.Visible = false
	rewLabel.Parent = banner
	feedbackRewardLabel = rewLabel

	-- Scrollable list of the 6 activities
	local listScroll = Instance.new("ScrollingFrame")
	listScroll.Name = "ActivityList"
	listScroll.LayoutOrder = 2
	listScroll.Size = UDim2.new(1, 0, 1, -84)
	listScroll.BackgroundTransparency = 1
	listScroll.BorderSizePixel = 0
	listScroll.ScrollBarThickness = 5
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

	for index, item in ipairs(ACTIVITIES) do
		local row = Instance.new("Frame")
		row.Name = "Row_" .. item.id
		row.LayoutOrder = index
		row.Size = UDim2.fromScale(1, 0)
		row.AutomaticSize = Enum.AutomaticSize.Y
		row.BackgroundTransparency = 1
		row.Parent = listScroll

		local rowLayout = Instance.new("UIListLayout")
		rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
		rowLayout.Padding = UDim.new(0, 6)
		rowLayout.Parent = row

		local btn = Instance.new("TextButton")
		btn.Name = "Btn_" .. item.id
		btn.LayoutOrder = 1
		btn.AutoButtonColor = true
		btn.Size = UDim2.new(1, 0, 0, 48)
		btn.BackgroundColor3 = Colors.RowBg
		btn.BorderSizePixel = 0
		btn.Text = ""
		btn.Parent = row
		addCorner(btn, 10)
		addStroke(btn, Colors.RowStroke, 1)

		local accentBar = Instance.new("Frame")
		accentBar.Name = "Accent"
		accentBar.Size = UDim2.new(0, 6, 1, -12)
		accentBar.Position = UDim2.fromOffset(6, 6)
		accentBar.BackgroundColor3 = item.accent
		accentBar.BorderSizePixel = 0
		accentBar.Parent = btn
		addCorner(accentBar, 3)

		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.BackgroundTransparency = 1
		label.Position = UDim2.fromOffset(22, 0)
		label.Size = UDim2.new(1, -96, 1, 0)
		label.Text = item.label
		label.TextColor3 = Colors.Ink
		label.TextSize = 15
		label.Font = Enum.Font.GothamBold
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextYAlignment = Enum.TextYAlignment.Center
		label.TextTruncate = Enum.TextTruncate.AtEnd
		label.Parent = btn

		local actionTag = Instance.new("TextLabel")
		actionTag.Name = "ActionTag"
		actionTag.AnchorPoint = Vector2.new(1, 0.5)
		actionTag.Position = UDim2.new(1, -12, 0.5, 0)
		actionTag.Size = UDim2.fromOffset(62, 28)
		actionTag.BackgroundColor3 = item.accent
		actionTag.BorderSizePixel = 0
		actionTag.Text = "Mulai"
		actionTag.TextColor3 = Colors.White
		actionTag.TextSize = 13
		actionTag.Font = Enum.Font.GothamBold
		actionTag.Parent = btn
		addCorner(actionTag, 6)

		if item.hasMorseInput then
			local box = Instance.new("TextBox")
			box.Name = "MorseAnswerInput"
			box.LayoutOrder = 2
			box.Size = UDim2.new(1, 0, 0, MIN_TOUCH_HEIGHT)
			box.BackgroundColor3 = Colors.InputBg
			box.BorderSizePixel = 0
			box.ClearTextOnFocus = false
			box.PlaceholderText = "Jawaban sandi Morse (opsional: SOS / SD / MAJU)"
			box.PlaceholderColor3 = Colors.InkMuted
			box.Text = ""
			box.TextColor3 = Colors.Ink
			box.TextSize = 14
			box.Font = Enum.Font.GothamMedium
			box.TextXAlignment = Enum.TextXAlignment.Left
			box.Parent = row
			addCorner(box, 8)
			addStroke(box, Colors.InputStroke, 1)
			addPadding(box, 0, 10, 0, 10)
			morseInputBox = box
		end

		trackConn(btn.Activated:Connect(function()
			local extra: any = nil
			if item.hasMorseInput and morseInputBox then
				local answer = trim(morseInputBox.Text)
				if answer ~= "" then
					extra = answer
				end
			end
			triggerActivity(item.id, extra)
		end))
	end

	-- Close modal on Escape key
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

	-- Clean up all connections if ScreenGui is destroyed
	trackConn(gui.Destroying:Connect(function()
		disconnectAll()
		activeGui = nil
		modalBackdrop = nil
		feedbackBanner = nil
		feedbackLabel = nil
		feedbackRewardLabel = nil
		morseInputBox = nil
		initialized = false
		isOpenState = false
		isBusy = false
	end))
end

return ActivityMiniUI
