--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

export type WardrobeCanteenTab = "canteen" | "uniform"

local GUI_NAME = "WardrobeCanteenGui"
local TAB_HEIGHT = 46
local BUTTON_HEIGHT = 44

local Colors = {
	HeaderBg = Color3.fromRGB(34, 88, 60),
	HeaderSubtitle = Color3.fromRGB(208, 236, 216),
	PanelBg = Color3.fromRGB(246, 249, 246),
	CardBg = Color3.fromRGB(255, 255, 255),
	SurfaceMuted = Color3.fromRGB(232, 239, 234),
	Border = Color3.fromRGB(194, 212, 198),
	TextPrimary = Color3.fromRGB(30, 42, 36),
	TextSecondary = Color3.fromRGB(84, 102, 92),
	Primary = Color3.fromRGB(38, 118, 72),
	PrimarySoft = Color3.fromRGB(218, 242, 224),
	GoldBg = Color3.fromRGB(255, 244, 206),
	GoldText = Color3.fromRGB(146, 98, 12),
	StarBg = Color3.fromRGB(224, 238, 255),
	StarText = Color3.fromRGB(32, 86, 156),
	HudChipBg = Color3.fromRGB(26, 38, 32),
	HudChipBorder = Color3.fromRGB(116, 174, 136),
	CloseBg = Color3.fromRGB(255, 255, 255),
	CloseText = Color3.fromRGB(156, 46, 46),
	StatusOkBg = Color3.fromRGB(220, 244, 228),
	StatusOkText = Color3.fromRGB(28, 112, 62),
	StatusErrBg = Color3.fromRGB(252, 226, 226),
	StatusErrText = Color3.fromRGB(168, 42, 42),
	StatusInfoBg = Color3.fromRGB(232, 240, 235),
	StatusInfoText = Color3.fromRGB(58, 78, 66),
	Backdrop = Color3.fromRGB(14, 20, 18),
	White = Color3.fromRGB(255, 255, 255),
}

local WardrobeCanteenUI = {}

local initialized = false
local isOpen = false
local isBusy = false
local activeTab: WardrobeCanteenTab = "canteen"
local remotesRef: any = nil

local profile: Types.EconomyProfile = {
	coins = 0,
	disciplineStars = 0,
	ownedUniforms = {
		merah_putih = true,
	},
	equippedUniform = "merah_putih",
	snacksBought = 0,
}

local gui: ScreenGui? = nil
local backdrop: TextButton? = nil
local coinsLabel: TextLabel? = nil
local starsLabel: TextLabel? = nil
local canteenTabBtn: TextButton? = nil
local uniformTabBtn: TextButton? = nil
local statusBanner: TextLabel? = nil
local contentScroll: ScrollingFrame? = nil

local connections: { RBXScriptConnection } = {}
local itemConnections: { RBXScriptConnection } = {}

local function trackConn(conn: RBXScriptConnection): ()
	table.insert(connections, conn)
end

local function trackItemConn(conn: RBXScriptConnection): ()
	table.insert(itemConnections, conn)
end

local function clearItemConnections(): ()
	for _, conn in ipairs(itemConnections) do
		if conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(itemConnections)
end

local function clearAllConnections(): ()
	clearItemConnections()
	for _, conn in ipairs(connections) do
		if conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(connections)
end

local function addCorner(parent: Instance, radius: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

local function addStroke(
	parent: Instance,
	color: Color3,
	thickness: number,
	transparency: number?
): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

local function addPadding(
	parent: Instance,
	top: number,
	bottom: number,
	left: number,
	right: number
): UIPadding
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, top)
	padding.PaddingBottom = UDim.new(0, bottom)
	padding.PaddingLeft = UDim.new(0, left)
	padding.PaddingRight = UDim.new(0, right)
	padding.Parent = parent
	return padding
end

local function rgbToColor3(rgb: Config.RgbColor): Color3
	return Color3.fromRGB(rgb.r, rgb.g, rgb.b)
end

local function applyProfile(raw: any): boolean
	if type(raw) ~= "table" then
		return false
	end

	local owned: { [string]: boolean } = { merah_putih = true }
	if type(raw.ownedUniforms) == "table" then
		for id, isOwned in pairs(raw.ownedUniforms) do
			if type(id) == "string" and isOwned == true then
				owned[id] = true
			end
		end
	end

	local equipped: Types.UniformId = "merah_putih"
	if type(raw.equippedUniform) == "string" and owned[raw.equippedUniform] == true then
		equipped = raw.equippedUniform :: Types.UniformId
	end

	profile = {
		coins = if type(raw.coins) == "number"
			then math.max(0, math.floor(raw.coins))
			else profile.coins,
		disciplineStars = if type(raw.disciplineStars) == "number"
			then math.max(0, math.floor(raw.disciplineStars))
			else profile.disciplineStars,
		ownedUniforms = owned,
		equippedUniform = equipped,
		snacksBought = if type(raw.snacksBought) == "number"
			then math.max(0, math.floor(raw.snacksBought))
			else profile.snacksBought,
	}
	return true
end

local function updateBalanceHeader(): ()
	if coinsLabel then
		coinsLabel.Text = string.format("Koin: %d", profile.coins)
	end
	if starsLabel then
		starsLabel.Text = string.format("Bintang Disiplin: %d", profile.disciplineStars)
	end
end

local function setStatus(message: string, kind: "ok" | "err" | "info"): ()
	local banner = statusBanner
	if not banner then
		return
	end
	if message == "" then
		banner.Visible = false
		return
	end

	banner.Text = message
	banner.Visible = true
	if kind == "ok" then
		banner.BackgroundColor3 = Colors.StatusOkBg
		banner.TextColor3 = Colors.StatusOkText
	elseif kind == "err" then
		banner.BackgroundColor3 = Colors.StatusErrBg
		banner.TextColor3 = Colors.StatusErrText
	else
		banner.BackgroundColor3 = Colors.StatusInfoBg
		banner.TextColor3 = Colors.StatusInfoText
	end
end

local function updateTabStyles(): ()
	if canteenTabBtn then
		local active = activeTab == "canteen"
		canteenTabBtn.BackgroundColor3 = if active then Colors.Primary else Colors.SurfaceMuted
		canteenTabBtn.TextColor3 = if active then Colors.White else Colors.TextPrimary
	end
	if uniformTabBtn then
		local active = activeTab == "uniform"
		uniformTabBtn.BackgroundColor3 = if active then Colors.Primary else Colors.SurfaceMuted
		uniformTabBtn.TextColor3 = if active then Colors.White else Colors.TextPrimary
	end
end

local renderList: () -> ()

local function refreshProfile(): ()
	if remotesRef == nil or remotesRef.GetEconomyProfile == nil then
		return
	end
	local ok, result = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.GetEconomyProfile,
		10
	)
	if ok and applyProfile(result) then
		updateBalanceHeader()
		if isOpen then
			renderList()
		end
	end
end

local function handleBuyCanteen(item: Config.CanteenItemDef): ()
	if isBusy then
		return
	end
	if remotesRef == nil or remotesRef.BuyCanteenItem == nil then
		setStatus("Layanan kantin belum tersedia.", "err")
		return
	end

	isBusy = true
	setStatus(string.format("Membeli %s...", item.label), "info")

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.BuyCanteenItem,
		10,
		item.id
	)
	isBusy = false

	if not ok or type(res) ~= "table" then
		setStatus("Gagal terhubung ke kantin. Coba lagi.", "err")
		return
	end

	if res.profile ~= nil then
		applyProfile(res.profile)
		updateBalanceHeader()
		renderList()
	else
		refreshProfile()
	end

	local msg = if type(res.message) == "string" and res.message ~= ""
		then res.message
		else (if res.ok == true then "Pembelian berhasil!" else "Pembelian gagal.")
	setStatus(msg, if res.ok == true then "ok" else "err")
end

local function handleEquipUniform(uniform: Config.UniformDef): ()
	if isBusy then
		return
	end
	if profile.equippedUniform == uniform.id then
		setStatus(string.format("%s sedang dipakai.", uniform.label), "info")
		return
	end
	if remotesRef == nil or remotesRef.EquipUniform == nil then
		setStatus("Layanan seragam belum tersedia.", "err")
		return
	end

	isBusy = true
	setStatus(string.format("Memproses %s...", uniform.label), "info")

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.EquipUniform,
		10,
		uniform.id
	)
	isBusy = false

	if not ok or type(res) ~= "table" then
		setStatus("Gagal mengganti seragam. Coba lagi.", "err")
		return
	end

	if res.profile ~= nil then
		applyProfile(res.profile)
		updateBalanceHeader()
		renderList()
	else
		refreshProfile()
	end

	local msg = if type(res.message) == "string" and res.message ~= ""
		then res.message
		else (if res.ok == true
			then "Seragam berhasil diperbarui."
			else "Gagal memakai seragam.")
	setStatus(msg, if res.ok == true then "ok" else "err")
end

local function clearListChildren(): ()
	clearItemConnections()
	local scroll = contentScroll
	if not scroll then
		return
	end
	for _, child in ipairs(scroll:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function renderCanteenItems(scroll: ScrollingFrame): ()
	for idx, item in ipairs(Config.CANTEEN_MENU) do
		local card = Instance.new("Frame")
		card.Name = "Canteen_" .. item.id
		card.LayoutOrder = idx
		card.Size = UDim2.new(1, 0, 0, 76)
		card.BackgroundColor3 = Colors.CardBg
		card.BorderSizePixel = 0
		card.Parent = scroll
		addCorner(card, 10)
		addStroke(card, Colors.Border, 1, 0.25)
		addPadding(card, 10, 10, 12, 12)

		local infoCol = Instance.new("Frame")
		infoCol.Name = "Info"
		infoCol.Size = UDim2.new(1, -112, 1, 0)
		infoCol.BackgroundTransparency = 1
		infoCol.Parent = card

		local titleLabel = Instance.new("TextLabel")
		titleLabel.Name = "Title"
		titleLabel.Size = UDim2.new(1, 0, 0, 22)
		titleLabel.BackgroundTransparency = 1
		titleLabel.Font = Enum.Font.GothamBold
		titleLabel.TextSize = 15
		titleLabel.TextColor3 = Colors.TextPrimary
		titleLabel.TextXAlignment = Enum.TextXAlignment.Left
		titleLabel.Text = string.format("%s  •  %d Koin", item.label, item.price)
		titleLabel.Parent = infoCol

		local descLabel = Instance.new("TextLabel")
		descLabel.Name = "Description"
		descLabel.Position = UDim2.fromOffset(0, 24)
		descLabel.Size = UDim2.new(1, 0, 1, -24)
		descLabel.BackgroundTransparency = 1
		descLabel.Font = Enum.Font.Gotham
		descLabel.TextSize = 12
		descLabel.TextColor3 = Colors.TextSecondary
		descLabel.TextWrapped = true
		descLabel.TextXAlignment = Enum.TextXAlignment.Left
		descLabel.TextYAlignment = Enum.TextYAlignment.Top
		descLabel.Text = item.description
		descLabel.Parent = infoCol

		local buyBtn = Instance.new("TextButton")
		buyBtn.Name = "BuyButton"
		buyBtn.AnchorPoint = Vector2.new(1, 0.5)
		buyBtn.Position = UDim2.fromScale(1, 0.5)
		buyBtn.Size = UDim2.fromOffset(96, BUTTON_HEIGHT)
		buyBtn.BackgroundColor3 = Colors.Primary
		buyBtn.Font = Enum.Font.GothamBold
		buyBtn.TextSize = 14
		buyBtn.TextColor3 = Colors.White
		buyBtn.Text = "Beli"
		buyBtn.AutoButtonColor = true
		buyBtn.Parent = card
		addCorner(buyBtn, 8)

		trackItemConn(buyBtn.Activated:Connect(function()
			handleBuyCanteen(item)
		end))
	end
end

local function createSwatch(parent: Instance, uniform: Config.UniformDef): Frame
	local swatch = Instance.new("Frame")
	swatch.Name = "ColorSwatch"
	swatch.AnchorPoint = Vector2.new(0, 0.5)
	swatch.Position = UDim2.fromScale(0, 0.5)
	swatch.Size = UDim2.fromOffset(48, 56)
	swatch.BackgroundColor3 = Colors.SurfaceMuted
	swatch.BorderSizePixel = 0
	swatch.ClipsDescendants = true
	swatch.Parent = parent
	addCorner(swatch, 8)
	addStroke(swatch, Colors.Border, 1, 0.1)

	local topPart = Instance.new("Frame")
	topPart.Name = "Top"
	topPart.Size = UDim2.fromScale(1, 0.5)
	topPart.BackgroundColor3 = rgbToColor3(uniform.top)
	topPart.BorderSizePixel = 0
	topPart.Parent = swatch

	local bottomPart = Instance.new("Frame")
	bottomPart.Name = "Bottom"
	bottomPart.Position = UDim2.fromScale(0, 0.5)
	bottomPart.Size = UDim2.fromScale(1, 0.5)
	bottomPart.BackgroundColor3 = rgbToColor3(uniform.bottom)
	bottomPart.BorderSizePixel = 0
	bottomPart.Parent = swatch

	local accentBar = Instance.new("Frame")
	accentBar.Name = "Accent"
	accentBar.AnchorPoint = Vector2.new(0.5, 0)
	accentBar.Position = UDim2.new(0.5, 0, 0, 4)
	accentBar.Size = UDim2.fromOffset(10, 22)
	accentBar.BackgroundColor3 = rgbToColor3(uniform.accent)
	accentBar.BorderSizePixel = 0
	accentBar.Parent = swatch
	addCorner(accentBar, 3)

	return swatch
end

local function renderUniformItems(scroll: ScrollingFrame): ()
	for idx, uniform in ipairs(Config.UNIFORMS) do
		local isOwned = profile.ownedUniforms[uniform.id] == true or uniform.price == 0
		local isEquipped = profile.equippedUniform == uniform.id

		local card = Instance.new("Frame")
		card.Name = "Uniform_" .. uniform.id
		card.LayoutOrder = idx
		card.Size = UDim2.new(1, 0, 0, 80)
		card.BackgroundColor3 = Colors.CardBg
		card.BorderSizePixel = 0
		card.Parent = scroll
		addCorner(card, 10)
		addStroke(
			card,
			if isEquipped then Colors.Primary else Colors.Border,
			if isEquipped then 2 else 1,
			if isEquipped then 0 else 0.25
		)
		addPadding(card, 10, 10, 12, 12)

		createSwatch(card, uniform)

		local infoCol = Instance.new("Frame")
		infoCol.Name = "Info"
		infoCol.Position = UDim2.fromOffset(60, 0)
		infoCol.Size = UDim2.new(1, -172, 1, 0)
		infoCol.BackgroundTransparency = 1
		infoCol.Parent = card

		local titleLabel = Instance.new("TextLabel")
		titleLabel.Name = "Title"
		titleLabel.Size = UDim2.new(1, 0, 0, 24)
		titleLabel.BackgroundTransparency = 1
		titleLabel.Font = Enum.Font.GothamBold
		titleLabel.TextSize = 15
		titleLabel.TextColor3 = Colors.TextPrimary
		titleLabel.TextXAlignment = Enum.TextXAlignment.Left
		titleLabel.Text = uniform.label
		titleLabel.Parent = infoCol

		local statusText = if isEquipped
			then "Sedang Dipakai"
			elseif isOwned then "Dimiliki"
			else string.format("Belum Dimiliki • %d Koin", uniform.price)

		local statusLabel = Instance.new("TextLabel")
		statusLabel.Name = "Status"
		statusLabel.Position = UDim2.fromOffset(0, 26)
		statusLabel.Size = UDim2.new(1, 0, 0, 22)
		statusLabel.BackgroundTransparency = 1
		statusLabel.Font = Enum.Font.GothamMedium
		statusLabel.TextSize = 13
		statusLabel.TextColor3 = if isEquipped
			then Colors.StatusOkText
			elseif isOwned then Colors.TextSecondary
			else Colors.GoldText
		statusLabel.TextXAlignment = Enum.TextXAlignment.Left
		statusLabel.Text = statusText
		statusLabel.Parent = infoCol

		local actionBtn = Instance.new("TextButton")
		actionBtn.Name = "ActionButton"
		actionBtn.AnchorPoint = Vector2.new(1, 0.5)
		actionBtn.Position = UDim2.fromScale(1, 0.5)
		actionBtn.Size = UDim2.fromOffset(104, BUTTON_HEIGHT)
		actionBtn.Font = Enum.Font.GothamBold
		actionBtn.TextSize = 12
		actionBtn.AutoButtonColor = not isEquipped
		actionBtn.Parent = card
		addCorner(actionBtn, 8)

		if isEquipped then
			actionBtn.BackgroundColor3 = Colors.PrimarySoft
			actionBtn.TextColor3 = Colors.StatusOkText
			actionBtn.Text = "Dipakai"
		elseif isOwned then
			actionBtn.BackgroundColor3 = Colors.Primary
			actionBtn.TextColor3 = Colors.White
			actionBtn.Text = "Pakai"
		else
			actionBtn.BackgroundColor3 = Colors.GoldBg
			actionBtn.TextColor3 = Colors.GoldText
			actionBtn.Text = string.format("Beli %d Koin", uniform.price)
			addStroke(actionBtn, Colors.GoldText, 1, 0.55)
		end

		trackItemConn(actionBtn.Activated:Connect(function()
			handleEquipUniform(uniform)
		end))
	end
end

renderList = function()
	local scroll = contentScroll
	if not scroll then
		return
	end
	clearListChildren()
	if activeTab == "canteen" then
		renderCanteenItems(scroll)
	else
		renderUniformItems(scroll)
	end
	scroll.CanvasPosition = Vector2.zero
end

local function switchTab(tab: WardrobeCanteenTab): ()
	activeTab = tab
	updateTabStyles()
	setStatus("", "info")
	renderList()
end

local function buildGui(): ScreenGui
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing and existing:IsA("ScreenGui") then
		existing:Destroy()
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = GUI_NAME
	screenGui.ResetOnSpawn = false
	screenGui.DisplayOrder = 18
	screenGui.IgnoreGuiInset = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	-- Compact top-left toggle button (>= 44px height, below ReportUI.SchoolPill)
	local toggleBtn = Instance.new("TextButton")
	toggleBtn.Name = "ToggleButton"
	toggleBtn.Position = UDim2.fromOffset(12, 54)
	toggleBtn.Size = UDim2.fromOffset(168, BUTTON_HEIGHT)
	toggleBtn.BackgroundColor3 = Colors.HudChipBg
	toggleBtn.BackgroundTransparency = 0.08
	toggleBtn.Font = Enum.Font.GothamBold
	toggleBtn.TextSize = 14
	toggleBtn.TextColor3 = Colors.White
	toggleBtn.Text = "Kantin & Seragam"
	toggleBtn.AutoButtonColor = true
	toggleBtn.Parent = screenGui
	addCorner(toggleBtn, 10)
	addStroke(toggleBtn, Colors.HudChipBorder, 1.5, 0.25)

	trackConn(toggleBtn.Activated:Connect(function()
		if isOpen then
			WardrobeCanteenUI.close()
		else
			WardrobeCanteenUI.open(activeTab)
		end
	end))

	-- Dimmed backdrop
	local modalBackdrop = Instance.new("TextButton")
	modalBackdrop.Name = "Backdrop"
	modalBackdrop.Size = UDim2.fromScale(1, 1)
	modalBackdrop.BackgroundColor3 = Colors.Backdrop
	modalBackdrop.BackgroundTransparency = 0.45
	modalBackdrop.BorderSizePixel = 0
	modalBackdrop.Text = ""
	modalBackdrop.AutoButtonColor = false
	modalBackdrop.Visible = false
	modalBackdrop.Parent = screenGui

	trackConn(modalBackdrop.Activated:Connect(function()
		WardrobeCanteenUI.close()
	end))

	-- Main modal panel
	local panel = Instance.new("Frame")
	panel.Name = "ModalPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.92, 0.86)
	panel.BackgroundColor3 = Colors.PanelBg
	panel.BorderSizePixel = 0
	panel.ClipsDescendants = true
	panel.Active = true
	panel.Parent = modalBackdrop
	addCorner(panel, 14)
	addStroke(panel, Colors.Border, 1.5, 0.15)

	local panelConstraint = Instance.new("UISizeConstraint")
	panelConstraint.MaxSize = Vector2.new(620, 560)
	panelConstraint.MinSize = Vector2.new(300, 340)
	panelConstraint.Parent = panel

	-- Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 88)
	header.BackgroundColor3 = Colors.HeaderBg
	header.BorderSizePixel = 0
	header.Parent = panel
	addPadding(header, 10, 10, 16, 12)

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Name = "Title"
	headerTitle.Size = UDim2.new(1, -56, 0, 26)
	headerTitle.BackgroundTransparency = 1
	headerTitle.Font = Enum.Font.GothamBold
	headerTitle.TextSize = 18
	headerTitle.TextColor3 = Colors.White
	headerTitle.TextXAlignment = Enum.TextXAlignment.Left
	headerTitle.Text = "Kantin & Seragam SD"
	headerTitle.Parent = header

	local balanceRow = Instance.new("Frame")
	balanceRow.Name = "BalanceRow"
	balanceRow.Position = UDim2.fromOffset(0, 34)
	balanceRow.Size = UDim2.new(1, -56, 0, 30)
	balanceRow.BackgroundTransparency = 1
	balanceRow.Parent = header

	local balanceLayout = Instance.new("UIListLayout")
	balanceLayout.FillDirection = Enum.FillDirection.Horizontal
	balanceLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	balanceLayout.Padding = UDim.new(0, 8)
	balanceLayout.Parent = balanceRow

	local coinsPill = Instance.new("TextLabel")
	coinsPill.Name = "CoinsBalance"
	coinsPill.AutomaticSize = Enum.AutomaticSize.X
	coinsPill.Size = UDim2.fromOffset(0, 28)
	coinsPill.BackgroundColor3 = Colors.GoldBg
	coinsPill.Font = Enum.Font.GothamBold
	coinsPill.TextSize = 13
	coinsPill.TextColor3 = Colors.GoldText
	coinsPill.Text = "Koin: 0"
	coinsPill.Parent = balanceRow
	addCorner(coinsPill, 8)
	addPadding(coinsPill, 0, 0, 10, 10)

	local starsPill = Instance.new("TextLabel")
	starsPill.Name = "StarsBalance"
	starsPill.AutomaticSize = Enum.AutomaticSize.X
	starsPill.Size = UDim2.fromOffset(0, 28)
	starsPill.BackgroundColor3 = Colors.StarBg
	starsPill.Font = Enum.Font.GothamBold
	starsPill.TextSize = 13
	starsPill.TextColor3 = Colors.StarText
	starsPill.Text = "Bintang Disiplin: 0"
	starsPill.Parent = balanceRow
	addCorner(starsPill, 8)
	addPadding(starsPill, 0, 0, 10, 10)

	-- Close button (44x44px)
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0)
	closeBtn.Position = UDim2.fromScale(1, 0)
	closeBtn.Size = UDim2.fromOffset(BUTTON_HEIGHT, BUTTON_HEIGHT)
	closeBtn.BackgroundColor3 = Colors.CloseBg
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 20
	closeBtn.TextColor3 = Colors.CloseText
	closeBtn.Text = "X"
	closeBtn.AutoButtonColor = true
	closeBtn.Parent = header
	addCorner(closeBtn, 10)

	trackConn(closeBtn.Activated:Connect(function()
		WardrobeCanteenUI.close()
	end))

	-- Body container
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromOffset(0, 88)
	body.Size = UDim2.new(1, 0, 1, -88)
	body.BackgroundTransparency = 1
	body.Parent = panel
	addPadding(body, 12, 12, 14, 14)

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.FillDirection = Enum.FillDirection.Vertical
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Padding = UDim.new(0, 10)
	bodyLayout.Parent = body

	-- Tab bar (46px >= 44px)
	local tabBar = Instance.new("Frame")
	tabBar.Name = "TabBar"
	tabBar.LayoutOrder = 1
	tabBar.Size = UDim2.new(1, 0, 0, TAB_HEIGHT)
	tabBar.BackgroundTransparency = 1
	tabBar.Parent = body

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
	tabLayout.Padding = UDim.new(0, 8)
	tabLayout.Parent = tabBar

	local canteenBtn = Instance.new("TextButton")
	canteenBtn.Name = "CanteenTab"
	canteenBtn.Size = UDim2.new(0.5, -4, 0, TAB_HEIGHT)
	canteenBtn.Font = Enum.Font.GothamBold
	canteenBtn.TextSize = 14
	canteenBtn.Text = "Kantin Sekolah"
	canteenBtn.AutoButtonColor = true
	canteenBtn.Parent = tabBar
	addCorner(canteenBtn, 10)

	local uniformBtn = Instance.new("TextButton")
	uniformBtn.Name = "UniformTab"
	uniformBtn.Size = UDim2.new(0.5, -4, 0, TAB_HEIGHT)
	uniformBtn.Font = Enum.Font.GothamBold
	uniformBtn.TextSize = 14
	uniformBtn.Text = "Seragam SD"
	uniformBtn.AutoButtonColor = true
	uniformBtn.Parent = tabBar
	addCorner(uniformBtn, 10)

	trackConn(canteenBtn.Activated:Connect(function()
		switchTab("canteen")
	end))
	trackConn(uniformBtn.Activated:Connect(function()
		switchTab("uniform")
	end))

	-- Inline status message banner
	local banner = Instance.new("TextLabel")
	banner.Name = "StatusBanner"
	banner.LayoutOrder = 2
	banner.Size = UDim2.new(1, 0, 0, 34)
	banner.BackgroundColor3 = Colors.StatusInfoBg
	banner.Font = Enum.Font.GothamMedium
	banner.TextSize = 13
	banner.TextColor3 = Colors.StatusInfoText
	banner.TextWrapped = true
	banner.Visible = false
	banner.Parent = body
	addCorner(banner, 8)
	addPadding(banner, 4, 4, 10, 10)

	-- Scrollable content list
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ItemList"
	scroll.LayoutOrder = 3
	scroll.Size = UDim2.new(1, 0, 1, -(TAB_HEIGHT + 10))
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Colors.Border
	scroll.Parent = body
	addPadding(scroll, 2, 6, 2, 8)

	local flex = Instance.new("UIFlexItem")
	flex.FlexMode = Enum.UIFlexMode.Fill
	flex.Parent = scroll

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 8)
	listLayout.Parent = scroll

	-- Close on Escape key
	trackConn(
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed then
				return
			end
			if isOpen and input.KeyCode == Enum.KeyCode.Escape then
				WardrobeCanteenUI.close()
			end
		end)
	)

	-- Clean up all connections when ScreenGui is destroyed
	trackConn(screenGui.Destroying:Connect(function()
		clearAllConnections()
		gui = nil
		backdrop = nil
		coinsLabel = nil
		starsLabel = nil
		canteenTabBtn = nil
		uniformTabBtn = nil
		statusBanner = nil
		contentScroll = nil
		isOpen = false
		isBusy = false
		initialized = false
	end))

	backdrop = modalBackdrop
	coinsLabel = coinsPill
	starsLabel = starsPill
	canteenTabBtn = canteenBtn
	uniformTabBtn = uniformBtn
	statusBanner = banner
	contentScroll = scroll

	updateBalanceHeader()
	updateTabStyles()

	return screenGui
end

function WardrobeCanteenUI.init(remotes: any): ()
	remotesRef = remotes
	if initialized and gui and gui.Parent then
		return
	end
	initialized = true
	gui = buildGui()
	task.spawn(refreshProfile)
end

function WardrobeCanteenUI.open(tab: WardrobeCanteenTab?): ()
	if not initialized or not gui or not gui.Parent then
		WardrobeCanteenUI.init(remotesRef)
	end
	if tab == "canteen" or tab == "uniform" then
		activeTab = tab
	end

	isOpen = true
	if backdrop then
		backdrop.Visible = true
	end
	updateBalanceHeader()
	updateTabStyles()
	setStatus("", "info")
	renderList()
	task.spawn(refreshProfile)
end

function WardrobeCanteenUI.close(): ()
	isOpen = false
	if backdrop then
		backdrop.Visible = false
	end
	setStatus("", "info")
end

return WardrobeCanteenUI
