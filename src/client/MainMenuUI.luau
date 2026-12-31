--!strict

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

export type MenuTab = "belajar" | "warga" | "dusun" | "sekolah"

export type MainMenuCallbacks = {
	onSelectAction: (actionId: string) -> (),
	onSfx: ((key: string) -> ())?,
	onClose: (() -> ())?,
}

type MenuActionItem = {
	id: string,
	title: string,
	description: string,
}

type MenuTabDef = {
	id: MenuTab,
	label: string,
	items: { MenuActionItem },
}

local GUI_NAME = "MainMenuGui"
local DISPLAY_ORDER = 21
local HEADER_HEIGHT = 56
local TAB_BAR_HEIGHT = 44
local MIN_TOUCH = 44

local Colors = table.freeze({
	Backdrop = Color3.fromRGB(15, 23, 42),
	CardBg = Color3.fromRGB(248, 250, 252),
	Surface = Color3.fromRGB(255, 255, 255),
	SurfaceMuted = Color3.fromRGB(241, 245, 249),
	Border = Color3.fromRGB(226, 232, 240),
	BorderStrong = Color3.fromRGB(203, 213, 225),
	HeaderBg = Color3.fromRGB(15, 23, 42),
	TextPrimary = Color3.fromRGB(15, 23, 42),
	TextSecondary = Color3.fromRGB(71, 85, 105),
	TextLight = Color3.fromRGB(248, 250, 252),
	TextHeaderMuted = Color3.fromRGB(148, 163, 184),
	Accent = Color3.fromRGB(15, 118, 110),
	AccentSoft = Color3.fromRGB(240, 253, 250),
	CloseBg = Color3.fromRGB(30, 41, 59),
	CloseText = Color3.fromRGB(241, 245, 249),
})

local TAB_DEFS: { MenuTabDef } = table.freeze({
	{
		id = "belajar",
		label = "Belajar & Lomba",
		items = {
			{
				id = "adaptive_practice",
				title = "Latihan Adaptif",
				description = "Soal sesuai tingkat kemampuan terakhirmu",
			},
			{
				id = "duel",
				title = "Duel 1v1",
				description = "Adu cepat jawab soal dengan teman atau bot",
			},
			{
				id = "tournament",
				title = "Turnamen Kelas",
				description = "Papan peringkat dan kompetisi antar kelas",
			},
			{
				id = "club",
				title = "Klub & Ekskul",
				description = "Gabung klub sains, seni, dan pramuka",
			},
			{
				id = "minigame",
				title = "Mini-Game",
				description = "Permainan ringan pengasah ketangkasan",
			},
		},
	},
	{
		id = "warga",
		label = "Warga & Info",
		items = {
			{
				id = "npc_routine",
				title = "Warga Dusun",
				description = "Daftar dan jadwal kegiatan warga Cimpon",
			},
			{
				id = "npc_memory",
				title = "Memori NPC",
				description = "Tingkat kedekatan dan catatan kenangan",
			},
			{
				id = "newspaper",
				title = "Koran Dusun",
				description = "Berita dan pengumuman Balai Dusun",
			},
			{
				id = "village_mail",
				title = "Surat Warga",
				description = "Pesan masuk dan permintaan dari tetangga",
			},
			{
				id = "village_drama",
				title = "Drama Warga",
				description = "Pantau acara dan gotong royong dusun",
			},
		},
	},
	{
		id = "dusun",
		label = "Dusun & Koleksi",
		items = {
			{
				id = "farm",
				title = "Kebun Sekolah",
				description = "Tanam, siram, dan panen kebun serta sawah",
			},
			{
				id = "koperasi",
				title = "Koperasi",
				description = "Belanja perlengkapan dan jual hasil panen",
			},
			{
				id = "kitchen",
				title = "Dapur DIY",
				description = "Olah bahan menjadi bekal dan makanan",
			},
			{
				id = "delivery",
				title = "Antar Paket",
				description = "Misi pengantaran barang ke warga dusun",
			},
			{
				id = "locker",
				title = "Loker Siswa",
				description = "Kelola barang bawaan dan koleksi pribadi",
			},
		},
	},
	{
		id = "sekolah",
		label = "Sekolah",
		items = {
			{
				id = "report",
				title = "Rapor & Lencana",
				description = "Nilai ujian, statistik, stiker, dan jelajah",
			},
			{
				id = "minimap",
				title = "Peta Dusun",
				description = "Buka atau tutup peta wilayah Cimpon",
			},
			{
				id = "canteen_uniform",
				title = "Kantin & Seragam",
				description = "Jajan kantin dan ganti seragam sekolah",
			},
			{
				id = "activity",
				title = "Kegiatan Harian",
				description = "Upacara, wudhu, shalat, senam, dan pramuka",
			},
			{
				id = "settings",
				title = "Pengaturan",
				description = "Atur volume audio dan ukuran teks soal",
			},
		},
	},
})

local MainMenuUI = {}

local initialized = false
local modalOpen = false
local activeTab: MenuTab = "belajar"
local callbacksRef: MainMenuCallbacks? = nil

local screenGui: ScreenGui? = nil
local rootFrame: Frame? = nil
local cardsScroll: ScrollingFrame? = nil
local cardsGrid: UIGridLayout? = nil
local tabButtons: { [MenuTab]: TextButton } = {}
local tabIndicators: { [MenuTab]: Frame } = {}

local connections: { RBXScriptConnection } = {}
local cardConnections: { RBXScriptConnection } = {}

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
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, top)
	pad.PaddingBottom = UDim.new(0, bottom)
	pad.PaddingLeft = UDim.new(0, left)
	pad.PaddingRight = UDim.new(0, right)
	pad.Parent = parent
	return pad
end

local function playSfx(key: string): ()
	if callbacksRef ~= nil and callbacksRef.onSfx ~= nil then
		pcall(callbacksRef.onSfx, key)
	end
end

local function clearCardConnections(): ()
	for _, conn in ipairs(cardConnections) do
		if conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(cardConnections)
end

local function clearAllConnections(): ()
	clearCardConnections()
	for _, conn in ipairs(connections) do
		if conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(connections)
end

local function getActiveTabDef(): MenuTabDef
	for _, def in ipairs(TAB_DEFS) do
		if def.id == activeTab then
			return def
		end
	end
	return TAB_DEFS[1]
end

local function updateGridColumns(): ()
	local scroll = cardsScroll
	local grid = cardsGrid
	if scroll == nil or grid == nil then
		return
	end
	local availableWidth = scroll.AbsoluteSize.X - 16
	if availableWidth <= 0 then
		return
	end
	local gap = 10
	local cols = if availableWidth >= 540 then 3 else 2
	local cellWidth = math.floor((availableWidth - gap * (cols - 1)) / cols)
	local minWidth = if cols == 3 then 160 else 128
	grid.CellSize = UDim2.fromOffset(math.max(cellWidth, minWidth), 86)
	grid.CellPadding = UDim2.fromOffset(gap, gap)
end

local function renderTabCards(): ()
	local scroll = cardsScroll
	if scroll == nil then
		return
	end
	clearCardConnections()
	for _, child in ipairs(scroll:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local tabDef = getActiveTabDef()
	for index, item in ipairs(tabDef.items) do
		local card = Instance.new("TextButton")
		card.Name = "ActionCard_" .. item.id
		card.LayoutOrder = index
		card.Size = UDim2.fromOffset(180, 86)
		card.BackgroundColor3 = Colors.Surface
		card.BorderSizePixel = 0
		card.Text = ""
		card.AutoButtonColor = true
		card.ClipsDescendants = true
		card.Parent = scroll
		addCorner(card, 10)
		addStroke(card, Colors.Border, 1)

		local accentStrip = Instance.new("Frame")
		accentStrip.Name = "AccentStrip"
		accentStrip.Size = UDim2.new(0, 3, 1, -20)
		accentStrip.Position = UDim2.fromOffset(0, 10)
		accentStrip.BackgroundColor3 = Colors.Accent
		accentStrip.BorderSizePixel = 0
		accentStrip.Parent = card
		addCorner(accentStrip, 2)

		local inner = Instance.new("Frame")
		inner.Name = "Content"
		inner.Size = UDim2.new(1, -20, 1, -16)
		inner.Position = UDim2.fromOffset(12, 8)
		inner.BackgroundTransparency = 1
		inner.Parent = card

		local innerLayout = Instance.new("UIListLayout")
		innerLayout.FillDirection = Enum.FillDirection.Vertical
		innerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		innerLayout.SortOrder = Enum.SortOrder.LayoutOrder
		innerLayout.Padding = UDim.new(0, 4)
		innerLayout.Parent = inner

		local titleLabel = Instance.new("TextLabel")
		titleLabel.Name = "Title"
		titleLabel.LayoutOrder = 1
		titleLabel.Size = UDim2.new(1, 0, 0, 20)
		titleLabel.BackgroundTransparency = 1
		titleLabel.Font = Enum.Font.GothamBold
		titleLabel.TextSize = 14
		titleLabel.TextColor3 = Colors.TextPrimary
		titleLabel.TextXAlignment = Enum.TextXAlignment.Left
		titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
		titleLabel.Text = item.title
		titleLabel.Parent = inner

		local descLabel = Instance.new("TextLabel")
		descLabel.Name = "Description"
		descLabel.LayoutOrder = 2
		descLabel.Size = UDim2.new(1, 0, 0, 32)
		descLabel.BackgroundTransparency = 1
		descLabel.Font = Enum.Font.Gotham
		descLabel.TextSize = 11
		descLabel.TextColor3 = Colors.TextSecondary
		descLabel.TextXAlignment = Enum.TextXAlignment.Left
		descLabel.TextYAlignment = Enum.TextYAlignment.Top
		descLabel.TextWrapped = true
		descLabel.TextTruncate = Enum.TextTruncate.AtEnd
		descLabel.Text = item.description
		descLabel.Parent = inner

		table.insert(
			cardConnections,
			card.Activated:Connect(function()
				playSfx("ui_click")
				MainMenuUI.close()
				if callbacksRef ~= nil and callbacksRef.onSelectAction ~= nil then
					callbacksRef.onSelectAction(item.id)
				end
			end)
		)
	end

	scroll.CanvasPosition = Vector2.zero
	updateGridColumns()
end

local function updateTabVisuals(): ()
	for _, def in ipairs(TAB_DEFS) do
		local btn = tabButtons[def.id]
		local indicator = tabIndicators[def.id]
		local isSelected = def.id == activeTab
		if btn ~= nil then
			btn.BackgroundColor3 = if isSelected then Colors.AccentSoft else Colors.SurfaceMuted
			btn.TextColor3 = if isSelected then Colors.Accent else Colors.TextSecondary
		end
		if indicator ~= nil then
			indicator.Visible = isSelected
		end
	end
end

local function setActiveTab(tab: MenuTab): ()
	activeTab = tab
	updateTabVisuals()
	renderTabCards()
	task.defer(updateGridColumns)
end

local function buildGui(): ()
	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		return
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	clearAllConnections()
	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing ~= nil then
		existing:Destroy()
	end
	table.clear(tabButtons)
	table.clear(tabIndicators)

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.DisplayOrder = DISPLAY_ORDER
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	screenGui = gui

	local root = Instance.new("Frame")
	root.Name = "MainMenuRoot"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.Parent = gui
	rootFrame = root

	local backdrop = Instance.new("TextButton")
	backdrop.Name = "Backdrop"
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Colors.Backdrop
	backdrop.BackgroundTransparency = 0.36
	backdrop.BorderSizePixel = 0
	backdrop.ZIndex = 1
	backdrop.Parent = root

	table.insert(
		connections,
		backdrop.Activated:Connect(function()
			playSfx("ui_click")
			MainMenuUI.close()
		end)
	)

	local card = Instance.new("Frame")
	card.Name = "MainMenuCard"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromScale(0.94, 0.82)
	card.BackgroundColor3 = Colors.CardBg
	card.BorderSizePixel = 0
	card.ClipsDescendants = true
	card.Active = true
	card.ZIndex = 2
	card.Parent = root
	addCorner(card, 14)
	addStroke(card, Colors.BorderStrong, 1.2)

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(288, 290)
	sizeConstraint.MaxSize = Vector2.new(720, 500)
	sizeConstraint.Parent = card

	-- Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, HEADER_HEIGHT)
	header.BackgroundColor3 = Colors.HeaderBg
	header.BorderSizePixel = 0
	header.Parent = card

	local headerAccent = Instance.new("Frame")
	headerAccent.Name = "HeaderAccent"
	headerAccent.AnchorPoint = Vector2.new(0, 1)
	headerAccent.Position = UDim2.fromScale(0, 1)
	headerAccent.Size = UDim2.new(1, 0, 0, 2)
	headerAccent.BackgroundColor3 = Colors.Accent
	headerAccent.BorderSizePixel = 0
	headerAccent.Parent = header

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Position = UDim2.fromOffset(16, 8)
	title.Size = UDim2.new(1, -76, 0, 22)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextSize = 16
	title.TextColor3 = Colors.TextLight
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Text = "SD Negeri Cimpon · Menu Sekolah"
	title.Parent = header

	local subtitle = Instance.new("TextLabel")
	subtitle.Name = "Subtitle"
	subtitle.Position = UDim2.fromOffset(16, 30)
	subtitle.Size = UDim2.new(1, -76, 0, 16)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.Gotham
	subtitle.TextSize = 11
	subtitle.TextColor3 = Colors.TextHeaderMuted
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.TextTruncate = Enum.TextTruncate.AtEnd
	subtitle.Text = "Kelas 1–6 · Pilih layanan, aktivitas, atau informasi dusun"
	subtitle.Parent = header

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -8, 0.5, 0)
	closeBtn.Size = UDim2.fromOffset(MIN_TOUCH, MIN_TOUCH)
	closeBtn.BackgroundColor3 = Colors.CloseBg
	closeBtn.BorderSizePixel = 0
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 20
	closeBtn.TextColor3 = Colors.CloseText
	closeBtn.Text = "×"
	closeBtn.AutoButtonColor = true
	closeBtn.Parent = header
	addCorner(closeBtn, 10)

	table.insert(
		connections,
		closeBtn.Activated:Connect(function()
			playSfx("ui_click")
			MainMenuUI.close()
		end)
	)

	-- Tab bar (4 tabs, scrollable horizontally on very narrow screens)
	local tabBar = Instance.new("ScrollingFrame")
	tabBar.Name = "TabBar"
	tabBar.Position = UDim2.fromOffset(0, HEADER_HEIGHT)
	tabBar.Size = UDim2.new(1, 0, 0, TAB_BAR_HEIGHT)
	tabBar.BackgroundColor3 = Colors.SurfaceMuted
	tabBar.BorderSizePixel = 0
	tabBar.ScrollingDirection = Enum.ScrollingDirection.X
	tabBar.AutomaticCanvasSize = Enum.AutomaticSize.X
	tabBar.CanvasSize = UDim2.fromOffset(0, 0)
	tabBar.ScrollBarThickness = 0
	tabBar.Parent = card

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabBar

	local tabDivider = Instance.new("Frame")
	tabDivider.Name = "TabDivider"
	tabDivider.Position = UDim2.fromOffset(0, HEADER_HEIGHT + TAB_BAR_HEIGHT)
	tabDivider.Size = UDim2.new(1, 0, 0, 1)
	tabDivider.BackgroundColor3 = Colors.Border
	tabDivider.BorderSizePixel = 0
	tabDivider.Parent = card

	for index, def in ipairs(TAB_DEFS) do
		local btn = Instance.new("TextButton")
		btn.Name = "Tab_" .. def.id
		btn.LayoutOrder = index
		btn.Size = UDim2.fromScale(0.25, 1)
		btn.BackgroundColor3 = Colors.SurfaceMuted
		btn.BorderSizePixel = 0
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 12
		btn.TextColor3 = Colors.TextSecondary
		btn.Text = def.label
		btn.TextTruncate = Enum.TextTruncate.AtEnd
		btn.AutoButtonColor = false
		btn.Parent = tabBar

		local tabConstraint = Instance.new("UISizeConstraint")
		tabConstraint.MinSize = Vector2.new(112, MIN_TOUCH)
		tabConstraint.Parent = btn

		local indicator = Instance.new("Frame")
		indicator.Name = "ActiveIndicator"
		indicator.AnchorPoint = Vector2.new(0, 1)
		indicator.Position = UDim2.fromScale(0, 1)
		indicator.Size = UDim2.new(1, 0, 0, 3)
		indicator.BackgroundColor3 = Colors.Accent
		indicator.BorderSizePixel = 0
		indicator.Visible = false
		indicator.Parent = btn

		tabButtons[def.id] = btn
		tabIndicators[def.id] = indicator

		table.insert(
			connections,
			btn.Activated:Connect(function()
				playSfx("ui_click")
				setActiveTab(def.id)
			end)
		)
	end

	-- Scrollable card grid
	local contentTop = HEADER_HEIGHT + TAB_BAR_HEIGHT + 1
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "CardsScroll"
	scroll.Position = UDim2.fromOffset(0, contentTop)
	scroll.Size = UDim2.new(1, 0, 1, -contentTop)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Colors.BorderStrong
	scroll.Parent = card
	addPadding(scroll, 12, 14, 12, 12)
	cardsScroll = scroll

	local grid = Instance.new("UIGridLayout")
	grid.FillDirection = Enum.FillDirection.Horizontal
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.CellSize = UDim2.fromOffset(180, 86)
	grid.CellPadding = UDim2.fromOffset(10, 10)
	grid.Parent = scroll
	cardsGrid = grid

	table.insert(
		connections,
		scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateGridColumns)
	)

	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if not gameProcessed and modalOpen and input.KeyCode == Enum.KeyCode.Escape then
				MainMenuUI.close()
			end
		end)
	)

	gui.Destroying:Connect(function()
		clearAllConnections()
		screenGui = nil
		rootFrame = nil
		cardsScroll = nil
		cardsGrid = nil
		table.clear(tabButtons)
		table.clear(tabIndicators)
		initialized = false
		modalOpen = false
	end)
end

function MainMenuUI.init(callbacks: MainMenuCallbacks): ()
	callbacksRef = callbacks
	if initialized and screenGui ~= nil and screenGui.Parent ~= nil then
		return
	end
	initialized = true
	buildGui()
	updateTabVisuals()
	renderTabCards()
end

function MainMenuUI.open(initialTab: MenuTab?): ()
	if not initialized or rootFrame == nil then
		if callbacksRef ~= nil then
			MainMenuUI.init(callbacksRef)
		else
			return
		end
	end
	if initialTab ~= nil then
		activeTab = initialTab
	end
	modalOpen = true
	if rootFrame ~= nil then
		rootFrame.Visible = true
	end
	setActiveTab(activeTab)
end

function MainMenuUI.close(): ()
	local wasOpen = modalOpen
	modalOpen = false
	if rootFrame ~= nil then
		rootFrame.Visible = false
	end
	if wasOpen and callbacksRef ~= nil and callbacksRef.onClose ~= nil then
		pcall(callbacksRef.onClose)
	end
end

function MainMenuUI.toggle(): ()
	if modalOpen then
		MainMenuUI.close()
	else
		MainMenuUI.open()
	end
end

function MainMenuUI.isOpen(): boolean
	return modalOpen
end

return MainMenuUI
